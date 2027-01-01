// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #6, #9.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/models/offline_queue_item.dart';
import 'package:assetkeyapp/models/org_member.dart';

/// Outcome of attempting to sync a single [OfflineQueueItem] against Firestore.
class SyncItemOutcome {
  const SyncItemOutcome._({
    required this.synced,
    required this.isConflict,
    this.conflictReason,
    this.serverEquipment,
    this.committedTimestamp,
    this.errorMessage,
  });

  factory SyncItemOutcome.synced({DateTime? committedTimestamp}) =>
      SyncItemOutcome._(
        synced: true,
        isConflict: false,
        committedTimestamp: committedTimestamp,
      );

  factory SyncItemOutcome.conflict(
    OfflineConflictReason reason, {
    Equipment? serverEquipment,
    String? errorMessage,
  }) => SyncItemOutcome._(
    synced: false,
    isConflict: true,
    conflictReason: reason,
    serverEquipment: serverEquipment,
    errorMessage: errorMessage,
  );

  factory SyncItemOutcome.failed(String errorMessage) => SyncItemOutcome._(
    synced: false,
    isConflict: false,
    errorMessage: errorMessage,
  );

  final bool synced;
  final bool isConflict;
  final OfflineConflictReason? conflictReason;
  final Equipment? serverEquipment;
  final DateTime? committedTimestamp;
  final String? errorMessage;
}

/// Multi-tenant Cloud Firestore data layer managing:
/// - `users/{uid}` (private owner-only PII profile)
/// - `organizations/{orgId}`
/// - `organizations/{orgId}/members/{uid}` (RBAC role + approval lifecycle)
/// - `organizations/{orgId}/equipment/{assetId}` (tenant-scoped assets)
/// - `organizations/{orgId}/maintenance_logs/{logId}` (immutable audit trail)
///
/// Includes atomic `WriteBatch` commits and a realistic local sandbox fallback
/// for development previews and automated widget tests.
class FirestoreService {
  FirestoreService({
    bool useLocalFallback = false,
    @visibleForTesting bool? allowLocalFallback,
  }) : _allowLocalFallback = allowLocalFallback ?? !kReleaseMode,
       _useLocalFallback =
           useLocalFallback && (allowLocalFallback ?? !kReleaseMode) {
    if (_useLocalFallback) {
      _initLocalSeedData();
    }
  }

  final bool _allowLocalFallback;
  bool _useLocalFallback;
  bool get isLocalFallbackMode => _useLocalFallback;
  bool get allowLocalFallback => _allowLocalFallback;

  final StreamController<void> _localChangeController =
      StreamController<void>.broadcast();

  final Map<String, AppUser> _localUsers = <String, AppUser>{};
  final Map<String, Map<String, OrgMember>> _localMembersByOrg =
      <String, Map<String, OrgMember>>{};
  final Map<String, Map<String, Equipment>> _localEquipmentByOrg =
      <String, Map<String, Equipment>>{};
  final Map<String, List<MaintenanceLog>> _localLogsByOrg =
      <String, List<MaintenanceLog>>{};
  int _localLogSequence = 100;

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _firestore.collection('users');

  DocumentReference<Map<String, dynamic>> _orgRef(String orgId) =>
      _firestore.collection('organizations').doc(orgId);

  CollectionReference<Map<String, dynamic>> _membersRef(String orgId) =>
      _orgRef(orgId).collection('members');

  CollectionReference<Map<String, dynamic>> _equipmentRef(String orgId) =>
      _orgRef(orgId).collection('equipment');

  CollectionReference<Map<String, dynamic>> _logsRef(String orgId) =>
      _orgRef(orgId).collection('maintenance_logs');

  /// Runtime toggle between local seeded preview mode and live Cloud Firestore.
  void setLocalFallbackMode(bool enabled) {
    final effective = enabled && _allowLocalFallback;
    if (_useLocalFallback == effective) return;
    _useLocalFallback = effective;
    if (effective) {
      _initLocalSeedData();
    }
    _notifyLocalListeners();
  }

  void _notifyLocalListeners() {
    if (!_localChangeController.isClosed) {
      _localChangeController.add(null);
    }
  }

  Stream<T> _localStream<T>(T Function() readSnapshot) {
    return Stream<T>.multi((controller) {
      controller.add(readSnapshot());
      final subscription = _localChangeController.stream.listen((_) {
        if (!controller.isClosed) {
          controller.add(readSnapshot());
        }
      });
      controller.onCancel = () => subscription.cancel();
    });
  }

  Map<String, OrgMember> _localOrgMembers(String orgId) =>
      _localMembersByOrg.putIfAbsent(orgId, () => <String, OrgMember>{});

  Map<String, Equipment> _localOrgEquipment(String orgId) =>
      _localEquipmentByOrg.putIfAbsent(orgId, () => <String, Equipment>{});

  List<MaintenanceLog> _localOrgLogs(String orgId) =>
      _localLogsByOrg.putIfAbsent(orgId, () => <MaintenanceLog>[]);

  void _initLocalSeedData() {
    const orgId = AppConfig.defaultOrgId;
    final orgEquipment = _localOrgEquipment(orgId);
    final orgMembers = _localOrgMembers(orgId);
    if (orgEquipment.isNotEmpty || orgMembers.isNotEmpty) return;

    final now = DateTime.now();

    final seededMembers = <OrgMember>[
      OrgMember(
        uid: 'local-admin-001',
        orgId: orgId,
        fullName: 'Dr. Maya Lin',
        staffId: 'ADMIN-001',
        email: 'admin@facility.local',
        role: MemberRole.admin,
        status: MembershipStatus.approved,
        requestedAt: DateTime(2026, 1, 5, 8, 0),
        reviewedAt: DateTime(2026, 1, 5, 8, 5),
        reviewedByUid: 'local-admin-001',
        reviewedByName: 'Dr. Maya Lin',
      ),
      OrgMember(
        uid: 'local-tech-104',
        orgId: orgId,
        fullName: 'Ali Rahman',
        staffId: 'TECH-104',
        email: 'tech104@facility.local',
        role: MemberRole.technician,
        status: MembershipStatus.approved,
        requestedAt: DateTime(2026, 1, 15, 8, 0),
        reviewedAt: DateTime(2026, 1, 15, 9, 0),
        reviewedByUid: 'local-admin-001',
        reviewedByName: 'Dr. Maya Lin',
      ),
      OrgMember(
        uid: 'local-tech-208',
        orgId: orgId,
        fullName: 'Siti Nurhaliza',
        staffId: 'TECH-208',
        email: 'tech208@facility.local',
        role: MemberRole.technician,
        status: MembershipStatus.approved,
        requestedAt: DateTime(2026, 1, 20, 8, 30),
        reviewedAt: DateTime(2026, 1, 20, 10, 0),
        reviewedByUid: 'local-admin-001',
        reviewedByName: 'Dr. Maya Lin',
      ),
      OrgMember(
        uid: 'local-viewer-001',
        orgId: orgId,
        fullName: 'Hana Tan',
        staffId: 'AUD-001',
        email: 'viewer@facility.local',
        role: MemberRole.viewer,
        status: MembershipStatus.approved,
        requestedAt: DateTime(2026, 2, 1, 9, 0),
        reviewedAt: DateTime(2026, 2, 1, 9, 45),
        reviewedByUid: 'local-admin-001',
        reviewedByName: 'Dr. Maya Lin',
      ),
      OrgMember(
        uid: 'local-tech-310',
        orgId: orgId,
        fullName: 'Rizal Hakim',
        staffId: 'TECH-310',
        email: 'newtech@facility.local',
        role: MemberRole.technician,
        status: MembershipStatus.pending,
        requestedAt: now.subtract(const Duration(minutes: 45)),
      ),
    ];

    for (final member in seededMembers) {
      orgMembers[member.uid] = member;
      _localUsers[member.uid] = AppUser(
        uid: member.uid,
        fullName: member.fullName,
        staffId: member.staffId,
        email: member.email,
        activeOrgId: orgId,
        orgIds: const <String>[orgId],
        createdAt: member.requestedAt,
        updatedAt: member.reviewedAt ?? member.requestedAt,
      );
    }

    final aliActor = orgMembers['local-tech-104']!.toActorSnapshot();
    final sitiActor = orgMembers['local-tech-208']!.toActorSnapshot();

    final seeds = <({Equipment equipment, MaintenanceLog log})>[
      (
        equipment: Equipment(
          assetId: 'PC-01',
          orgId: orgId,
          name: 'Digital Storage Oscilloscope',
          roomLocation: 'Lab Room B-204',
          status: EquipmentStatus.needsService,
          lastInspectedAt: now.subtract(const Duration(hours: 2)),
          updatedByUid: aliActor.uid,
          updatedByName: aliActor.fullName,
          updatedByStaffId: aliActor.staffId,
          updatedByRole: aliActor.role,
          createdByUid: aliActor.uid,
        ),
        log: MaintenanceLog(
          logId: 'LOG-001',
          orgId: orgId,
          assetId: 'PC-01',
          equipmentName: 'Digital Storage Oscilloscope',
          actionType: MaintenanceActionType.inspection,
          previousStatus: EquipmentStatus.working,
          newStatus: EquipmentStatus.needsService,
          note:
              'Channel 2 trigger drifts above 50 MHz. Flagged for probe recalibration and BNC jack inspection.',
          performedByUid: aliActor.uid,
          performedByName: aliActor.fullName,
          performedByStaffId: aliActor.staffId,
          performedByRole: aliActor.role,
          createdAt: now.subtract(const Duration(hours: 2)),
        ),
      ),
      (
        equipment: Equipment(
          assetId: 'HV-04',
          orgId: orgId,
          name: 'High-Voltage Test Bench',
          roomLocation: 'Lab Room A-102',
          status: EquipmentStatus.broken,
          lastInspectedAt: now.subtract(const Duration(hours: 5)),
          updatedByUid: sitiActor.uid,
          updatedByName: sitiActor.fullName,
          updatedByStaffId: sitiActor.staffId,
          updatedByRole: sitiActor.role,
          createdByUid: sitiActor.uid,
        ),
        log: MaintenanceLog(
          logId: 'LOG-002',
          orgId: orgId,
          assetId: 'HV-04',
          equipmentName: 'High-Voltage Test Bench',
          actionType: MaintenanceActionType.inspection,
          previousStatus: EquipmentStatus.working,
          newStatus: EquipmentStatus.broken,
          note:
              'Main isolation breaker trips under 240V load; tagged out pending relay replacement.',
          performedByUid: sitiActor.uid,
          performedByName: sitiActor.fullName,
          performedByStaffId: sitiActor.staffId,
          performedByRole: sitiActor.role,
          createdAt: now.subtract(const Duration(hours: 5)),
        ),
      ),
      (
        equipment: Equipment(
          assetId: 'SC-03',
          orgId: orgId,
          name: 'Chemical Fume Hood Exhaust',
          roomLocation: 'Chem Lab B-208',
          status: EquipmentStatus.broken,
          lastInspectedAt: now.subtract(const Duration(hours: 8)),
          updatedByUid: sitiActor.uid,
          updatedByName: sitiActor.fullName,
          updatedByStaffId: sitiActor.staffId,
          updatedByRole: sitiActor.role,
          createdByUid: aliActor.uid,
        ),
        log: MaintenanceLog(
          logId: 'LOG-003',
          orgId: orgId,
          assetId: 'SC-03',
          equipmentName: 'Chemical Fume Hood Exhaust',
          actionType: MaintenanceActionType.inspection,
          previousStatus: EquipmentStatus.needsService,
          newStatus: EquipmentStatus.broken,
          note: 'Airflow sensor alarm triggered; exhaust blower belt worn.',
          performedByUid: sitiActor.uid,
          performedByName: sitiActor.fullName,
          performedByStaffId: sitiActor.staffId,
          performedByRole: sitiActor.role,
          createdAt: now.subtract(const Duration(hours: 8)),
        ),
      ),
      (
        equipment: Equipment(
          assetId: 'AC-01',
          orgId: orgId,
          name: 'HVAC Chiller Unit',
          roomLocation: 'Mechanical Bay 1',
          status: EquipmentStatus.working,
          lastInspectedAt: now.subtract(const Duration(days: 1)),
          updatedByUid: aliActor.uid,
          updatedByName: aliActor.fullName,
          updatedByStaffId: aliActor.staffId,
          updatedByRole: aliActor.role,
          createdByUid: aliActor.uid,
        ),
        log: MaintenanceLog(
          logId: 'LOG-004',
          orgId: orgId,
          assetId: 'AC-01',
          equipmentName: 'HVAC Chiller Unit',
          actionType: MaintenanceActionType.inspection,
          previousStatus: EquipmentStatus.working,
          newStatus: EquipmentStatus.working,
          note: 'Coolant pressure and compressor amperage within nominal range.',
          performedByUid: aliActor.uid,
          performedByName: aliActor.fullName,
          performedByStaffId: aliActor.staffId,
          performedByRole: aliActor.role,
          createdAt: now.subtract(const Duration(days: 1)),
        ),
      ),
      (
        equipment: Equipment(
          assetId: 'PR-02',
          orgId: orgId,
          name: 'Industrial 3D Resin Printer',
          roomLocation: 'Fab Lab C-110',
          status: EquipmentStatus.working,
          lastInspectedAt: now.subtract(const Duration(days: 2)),
          updatedByUid: sitiActor.uid,
          updatedByName: sitiActor.fullName,
          updatedByStaffId: sitiActor.staffId,
          updatedByRole: sitiActor.role,
          createdByUid: aliActor.uid,
        ),
        log: MaintenanceLog(
          logId: 'LOG-005',
          orgId: orgId,
          assetId: 'PR-02',
          equipmentName: 'Industrial 3D Resin Printer',
          actionType: MaintenanceActionType.inspection,
          previousStatus: EquipmentStatus.needsService,
          newStatus: EquipmentStatus.working,
          note: 'UV matrix calibrated and FEP film inspected.',
          performedByUid: sitiActor.uid,
          performedByName: sitiActor.fullName,
          performedByStaffId: sitiActor.staffId,
          performedByRole: sitiActor.role,
          createdAt: now.subtract(const Duration(days: 2)),
        ),
      ),
    ];

    final orgLogs = _localOrgLogs(orgId);
    for (final seed in seeds) {
      orgEquipment[seed.equipment.assetId] = seed.equipment;
      orgLogs.add(seed.log);
    }
    orgLogs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  // ---------------------------------------------------------------------------
  // Private User Profile Operations (`users/{uid}`)
  // ---------------------------------------------------------------------------

  Future<void> createUserProfile(AppUser user) async {
    if (_useLocalFallback) {
      _localUsers[user.uid] = user;
      return;
    }
    final docRef = _usersRef.doc(user.uid);
    final existing = await docRef.get();
    if (!existing.exists) {
      await docRef.set(user.toMap(useServerTimestamps: true));
      return;
    }
    final cleanOrgIds = user.orgIds.isEmpty
        ? <String>[user.activeOrgId]
        : List<String>.unmodifiable(user.orgIds);
    await docRef.update(<String, dynamic>{
      'fullName': user.fullName.trim(),
      'staffId': user.staffId.trim().toUpperCase(),
      'activeOrgId': user.activeOrgId,
      'orgIds': cleanOrgIds,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<AppUser?> getUserProfile(String uid, {bool cacheOnly = false}) async {
    if (_useLocalFallback) {
      return _localUsers[uid];
    }
    final docRef = _usersRef.doc(uid);
    if (cacheOnly) {
      try {
        final cached = await docRef.get(const GetOptions(source: Source.cache));
        if (!cached.exists || cached.data() == null) return null;
        return AppUser.fromMap(cached.data()!, uid: cached.id);
      } catch (_) {
        return null;
      }
    }
    try {
      final doc = await docRef.get();
      if (!doc.exists || doc.data() == null) return null;
      return AppUser.fromMap(doc.data()!, uid: doc.id);
    } on FirebaseException catch (e) {
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
        try {
          final cached = await docRef.get(
            const GetOptions(source: Source.cache),
          );
          if (!cached.exists || cached.data() == null) return null;
          return AppUser.fromMap(cached.data()!, uid: cached.id);
        } catch (_) {
          return null;
        }
      }
      rethrow;
    }
  }

  Future<void> updateUserActiveOrg(String uid, String orgId) async {
    if (_useLocalFallback) {
      final existing = _localUsers[uid];
      if (existing != null) {
        final nextOrgs = existing.orgIds.contains(orgId)
            ? existing.orgIds
            : <String>[...existing.orgIds, orgId];
        _localUsers[uid] = existing.copyWith(
          activeOrgId: orgId,
          orgIds: nextOrgs,
          updatedAt: DateTime.now(),
        );
      }
      return;
    }
    await _usersRef.doc(uid).update(<String, dynamic>{
      'activeOrgId': orgId,
      'orgIds': FieldValue.arrayUnion(<String>[orgId]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ---------------------------------------------------------------------------
  // Organization Membership & Approval Queue (`organizations/{orgId}/members/{uid}`)
  // ---------------------------------------------------------------------------

  /// Idempotently submits a pending membership request for a verified user.
  /// Never overwrites an existing member document (rules also forbid self-update).
  Future<OrgMember> submitPendingMembership({
    required String orgId,
    required AppUser user,
    required String verifiedEmail,
  }) async {
    final normalizedEmail = verifiedEmail.trim().toLowerCase();

    if (_useLocalFallback) {
      final members = _localOrgMembers(orgId);
      final existing = members[user.uid];
      if (existing != null) return existing;

      final pending = OrgMember(
        uid: user.uid,
        orgId: orgId,
        fullName: user.fullName,
        staffId: user.staffId,
        email: normalizedEmail,
        role: MemberRole.technician,
        status: MembershipStatus.pending,
        requestedAt: DateTime.now(),
      );
      members[user.uid] = pending;
      _notifyLocalListeners();
      return pending;
    }

    final docRef = _membersRef(orgId).doc(user.uid);
    final existingSnap = await docRef.get();
    if (existingSnap.exists && existingSnap.data() != null) {
      return OrgMember.fromMap(
        existingSnap.data()!,
        uid: existingSnap.id,
        orgId: orgId,
      );
    }

    final pending = OrgMember(
      uid: user.uid,
      orgId: orgId,
      fullName: user.fullName,
      staffId: user.staffId,
      email: normalizedEmail,
      role: MemberRole.technician,
      status: MembershipStatus.pending,
      requestedAt: DateTime.now(),
    );

    await docRef.set(pending.toCreatePendingMap(useServerTimestamp: true));
    return pending;
  }

  Stream<OrgMember?> watchMember(String orgId, String uid) {
    if (_useLocalFallback) {
      return _localStream(() => _localOrgMembers(orgId)[uid]);
    }

    return _membersRef(orgId).doc(uid).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return OrgMember.fromMap(doc.data()!, uid: doc.id, orgId: orgId);
    });
  }

  /// Admin-only stream of all organization members ordered by newest request.
  Stream<List<OrgMember>> watchOrgMembers(String orgId) {
    if (_useLocalFallback) {
      return _localStream(() {
        final members = _localOrgMembers(orgId).values.toList()
          ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));
        return members;
      });
    }

    return _membersRef(orgId)
        .orderBy('requestedAt', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map(
                (doc) =>
                    OrgMember.fromMap(doc.data(), uid: doc.id, orgId: orgId),
              )
              .toList();
        });
  }

  Future<OrgMember?> getMember(String orgId, String uid) async {
    if (_useLocalFallback) {
      return _localOrgMembers(orgId)[uid];
    }
    final doc = await _membersRef(orgId).doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return OrgMember.fromMap(doc.data()!, uid: doc.id, orgId: orgId);
  }

  Future<int> countApprovedAdmins(String orgId) async {
    if (_useLocalFallback) {
      return _localOrgMembers(orgId).values
          .where(
            (m) =>
                m.status == MembershipStatus.approved &&
                m.role == MemberRole.admin,
          )
          .length;
    }
    final snapshot = await _membersRef(orgId)
        .where('status', isEqualTo: MembershipStatus.approved.value)
        .get();
    return snapshot.docs
        .where((doc) => doc.data()['role'] == MemberRole.admin.value)
        .length;
  }

  /// Self-initiated account deletion request transitioning `approved` ->
  /// `pending_deletion` (suspended). Blocks sole-admin lockout.
  Future<void> requestAccountDeletion({
    required String orgId,
    required String uid,
    String? reason,
  }) async {
    final cleanReason = reason?.trim();
    final reasonValue =
        cleanReason != null && cleanReason.isNotEmpty ? cleanReason : null;
    if (reasonValue != null &&
        reasonValue.length > AppConfig.maxDeletionReasonLength) {
      throw ArgumentError(
        'Reason must be at most ${AppConfig.maxDeletionReasonLength} characters.',
      );
    }

    final member = await getMember(orgId, uid);
    if (member == null) {
      throw StateError('Member "$uid" not found.');
    }
    if (member.status != MembershipStatus.approved) {
      throw StateError('Only approved accounts can request deletion.');
    }
    if (member.role == MemberRole.admin) {
      String? peerAdminUid;
      if (_useLocalFallback) {
        final peers = _localOrgMembers(orgId).values.where(
          (m) =>
              m.uid != uid &&
              m.status == MembershipStatus.approved &&
              m.role == MemberRole.admin,
        );
        if (peers.isNotEmpty) {
          peerAdminUid = peers.first.uid;
        }
        if (peerAdminUid == null) {
          throw StateError(
            'SOLE_ADMIN_BLOCKED: Promote another administrator before requesting account deletion.',
          );
        }
        _localOrgMembers(orgId)[uid] = member.copyWith(
          status: MembershipStatus.pendingDeletion,
          deletionRequestedAt: DateTime.now(),
          deletionRequestReason: reasonValue,
          peerAdminUid: peerAdminUid,
        );
        _notifyLocalListeners();
        return;
      }

      final approvedAdminsSnap = await _membersRef(orgId)
          .where('status', isEqualTo: MembershipStatus.approved.value)
          .get();
      for (final doc in approvedAdminsSnap.docs) {
        if (doc.id != uid && doc.data()['role'] == MemberRole.admin.value) {
          peerAdminUid = doc.id;
          break;
        }
      }
      if (peerAdminUid == null) {
        throw StateError(
          'SOLE_ADMIN_BLOCKED: Promote another administrator before requesting account deletion.',
        );
      }

      final verifiedPeerUid = peerAdminUid;
      final selfRef = _membersRef(orgId).doc(uid);
      final peerRef = _membersRef(orgId).doc(verifiedPeerUid);
      await _firestore.runTransaction<void>((tx) async {
        final peerSnap = await tx.get(peerRef);
        final peerData = peerSnap.data();
        if (!peerSnap.exists ||
            peerData == null ||
            peerData['status'] != MembershipStatus.approved.value ||
            peerData['role'] != MemberRole.admin.value) {
          throw StateError(
            'SOLE_ADMIN_BLOCKED: Promote another administrator before requesting account deletion.',
          );
        }
        tx.update(selfRef, <String, dynamic>{
          'status': MembershipStatus.pendingDeletion.value,
          'deletionRequestedAt': FieldValue.serverTimestamp(),
          'deletionRequestReason': reasonValue,
          'peerAdminUid': verifiedPeerUid,
        });
      });
      return;
    }

    if (_useLocalFallback) {
      _localOrgMembers(orgId)[uid] = member.copyWith(
        status: MembershipStatus.pendingDeletion,
        deletionRequestedAt: DateTime.now(),
        deletionRequestReason: reasonValue,
      );
      _notifyLocalListeners();
      return;
    }

    await _membersRef(orgId).doc(uid).update(<String, dynamic>{
      'status': MembershipStatus.pendingDeletion.value,
      'deletionRequestedAt': FieldValue.serverTimestamp(),
      'deletionRequestReason': reasonValue,
    });
  }

  /// Admin-only approval of a pending deletion request. Permanently marks the
  /// account `deleted` while retaining the full record and audit metadata.
  Future<void> approveAccountDeletion({
    required String orgId,
    required String targetUid,
    required OrgMember adminActor,
    String? statusReason,
  }) async {
    if (!adminActor.isAdmin) {
      throw StateError('Only approved organization admins can delete members.');
    }
    if (targetUid == adminActor.uid) {
      throw StateError('Admins cannot self-delete their own account.');
    }

    final cleanReason = statusReason?.trim();
    final reasonValue =
        cleanReason != null && cleanReason.isNotEmpty ? cleanReason : null;
    if (reasonValue != null &&
        reasonValue.length > AppConfig.maxStatusReasonLength) {
      throw ArgumentError(
        'Reason must be at most ${AppConfig.maxStatusReasonLength} characters.',
      );
    }

    final target = await getMember(orgId, targetUid);
    if (target == null) {
      throw StateError('Member "$targetUid" not found.');
    }
    if (target.status != MembershipStatus.pendingDeletion) {
      throw StateError(
        'Only accounts pending deletion can be approved for deletion.',
      );
    }

    if (_useLocalFallback) {
      final now = DateTime.now();
      _localOrgMembers(orgId)[targetUid] = target.copyWith(
        status: MembershipStatus.deleted,
        deletedAt: now,
        deletedByUid: adminActor.uid,
        deletedByName: adminActor.fullName,
        reviewedAt: now,
        reviewedByUid: adminActor.uid,
        reviewedByName: adminActor.fullName,
        statusReason: reasonValue,
        clearStatusReason: reasonValue == null,
      );
      _notifyLocalListeners();
      return;
    }

    await _membersRef(orgId).doc(targetUid).update(<String, dynamic>{
      'status': MembershipStatus.deleted.value,
      'deletedAt': FieldValue.serverTimestamp(),
      'deletedByUid': adminActor.uid,
      'deletedByName': adminActor.fullName,
      'reviewedAt': FieldValue.serverTimestamp(),
      'reviewedByUid': adminActor.uid,
      'reviewedByName': adminActor.fullName,
      'statusReason': reasonValue,
    });
  }

  /// Admin-only decline of a pending deletion request. Cleanly restores the
  /// member to `approved` with their exact original role.
  Future<void> declineAccountDeletion({
    required String orgId,
    required String targetUid,
    required OrgMember adminActor,
    String? statusReason,
  }) async {
    if (!adminActor.isAdmin) {
      throw StateError('Only approved organization admins can review members.');
    }
    if (targetUid == adminActor.uid) {
      throw StateError('Admins cannot review their own deletion request.');
    }

    final cleanReason = statusReason?.trim();
    final reasonValue =
        cleanReason != null && cleanReason.isNotEmpty ? cleanReason : null;
    if (reasonValue != null &&
        reasonValue.length > AppConfig.maxStatusReasonLength) {
      throw ArgumentError(
        'Reason must be at most ${AppConfig.maxStatusReasonLength} characters.',
      );
    }

    final target = await getMember(orgId, targetUid);
    if (target == null) {
      throw StateError('Member "$targetUid" not found.');
    }
    if (target.status != MembershipStatus.pendingDeletion) {
      throw StateError(
        'Only accounts pending deletion can be declined and restored.',
      );
    }

    if (_useLocalFallback) {
      _localOrgMembers(orgId)[targetUid] = target.copyWith(
        status: MembershipStatus.approved,
        clearDeletionRequest: true,
        reviewedAt: DateTime.now(),
        reviewedByUid: adminActor.uid,
        reviewedByName: adminActor.fullName,
        statusReason: reasonValue,
        clearStatusReason: reasonValue == null,
      );
      _notifyLocalListeners();
      return;
    }

    await _membersRef(orgId).doc(targetUid).update(<String, dynamic>{
      'status': MembershipStatus.approved.value,
      'deletionRequestedAt': null,
      'deletionRequestReason': null,
      'peerAdminUid': null,
      'reviewedAt': FieldValue.serverTimestamp(),
      'reviewedByUid': adminActor.uid,
      'reviewedByName': adminActor.fullName,
      'statusReason': reasonValue,
    });
  }

  /// Admin-only update approving, rejecting, suspending, reactivating, or
  /// changing a worker's role. Guards against admin self-demotion/self-lockout.
  Future<void> reviewMember({
    required String orgId,
    required String targetUid,
    required OrgMember adminActor,
    required MembershipStatus newStatus,
    required MemberRole newRole,
    String? statusReason,
  }) async {
    if (!adminActor.isAdmin) {
      throw StateError('Only approved organization admins can review members.');
    }
    if (newStatus == MembershipStatus.pendingDeletion ||
        newStatus == MembershipStatus.deleted) {
      throw StateError(
        'Use requestAccountDeletion/approveAccountDeletion for deletion transitions.',
      );
    }
    if (targetUid == adminActor.uid &&
        (newRole != MemberRole.admin ||
            newStatus != MembershipStatus.approved)) {
      throw StateError('Admins cannot demote or suspend their own account.');
    }

    final cleanReason = statusReason?.trim();
    final reasonValue =
        cleanReason != null && cleanReason.isNotEmpty ? cleanReason : null;
    if (reasonValue != null &&
        reasonValue.length > AppConfig.maxStatusReasonLength) {
      throw ArgumentError(
        'Reason must be at most ${AppConfig.maxStatusReasonLength} characters.',
      );
    }

    if (_useLocalFallback) {
      final members = _localOrgMembers(orgId);
      final target = members[targetUid];
      if (target == null) {
        throw StateError('Member "$targetUid" not found.');
      }
      if (target.status == MembershipStatus.deleted) {
        throw StateError('Deleted accounts cannot be modified.');
      }
      if (target.status == MembershipStatus.pendingDeletion) {
        throw StateError(
          'Use approveAccountDeletion or declineAccountDeletion for pending deletion requests.',
        );
      }
      members[targetUid] = target.copyWith(
        role: newRole,
        status: newStatus,
        reviewedAt: DateTime.now(),
        reviewedByUid: adminActor.uid,
        reviewedByName: adminActor.fullName,
        statusReason: reasonValue,
        clearStatusReason: reasonValue == null,
      );
      _notifyLocalListeners();
      return;
    }

    await _membersRef(orgId).doc(targetUid).update(<String, dynamic>{
      'role': newRole.value,
      'status': newStatus.value,
      'reviewedAt': FieldValue.serverTimestamp(),
      'reviewedByUid': adminActor.uid,
      'reviewedByName': adminActor.fullName,
      'statusReason': reasonValue,
    });
  }

  /// Admin-only update of a member's `fullName` and `staffId`.
  /// IMPORTANT: `reviewedByName` intentionally keeps `adminActor.fullName`
  /// (pre-update) so it satisfies `firestore.rules` even on admin self-edits.
  Future<void> updateMemberDetails({
    required String orgId,
    required String targetUid,
    required OrgMember adminActor,
    required String fullName,
    required String staffId,
    bool alsoSyncPrivateUserProfile = false,
  }) async {
    if (!adminActor.isAdmin) {
      throw StateError('Only approved organization admins can edit members.');
    }
    final cleanName = fullName.trim();
    final normalizedStaffId = staffId.trim().toUpperCase();
    if (cleanName.isEmpty || cleanName.length > AppConfig.maxNameLength) {
      throw ArgumentError(
        'Full name must be 1–${AppConfig.maxNameLength} characters.',
      );
    }
    if (!AppConfig.staffIdPattern.hasMatch(normalizedStaffId)) {
      throw ArgumentError(
        'Staff ID must be 2–${AppConfig.maxStaffIdLength} chars (A-Z, 0-9, "-", "_").',
      );
    }

    if (_useLocalFallback) {
      final members = _localOrgMembers(orgId);
      final target = members[targetUid];
      if (target == null) {
        throw StateError('Member "$targetUid" not found.');
      }
      members[targetUid] = target.copyWith(
        fullName: cleanName,
        staffId: normalizedStaffId,
        reviewedAt: DateTime.now(),
        reviewedByUid: adminActor.uid,
        reviewedByName: adminActor.fullName,
      );
      if (alsoSyncPrivateUserProfile) {
        final existingUser = _localUsers[targetUid];
        if (existingUser != null) {
          _localUsers[targetUid] = existingUser.copyWith(
            fullName: cleanName,
            staffId: normalizedStaffId,
            updatedAt: DateTime.now(),
          );
        }
      }
      _notifyLocalListeners();
      return;
    }

    await _membersRef(orgId).doc(targetUid).update(<String, dynamic>{
      'fullName': cleanName,
      'staffId': normalizedStaffId,
      'reviewedAt': FieldValue.serverTimestamp(),
      'reviewedByUid': adminActor.uid,
      'reviewedByName': adminActor.fullName,
    });

    if (alsoSyncPrivateUserProfile) {
      await _usersRef.doc(targetUid).update(<String, dynamic>{
        'fullName': cleanName,
        'staffId': normalizedStaffId,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Equipment & Immutable Maintenance Log Streams
  // ---------------------------------------------------------------------------

  Stream<List<Equipment>> watchAllEquipment(
    String orgId, {
    bool includeArchived = false,
  }) {
    if (_useLocalFallback) {
      return _localStream(() {
        final items = _localOrgEquipment(orgId).values
            .where((item) => includeArchived || !item.isArchived)
            .toList()
          ..sort((a, b) => a.assetId.compareTo(b.assetId));
        return items;
      });
    }

    final Query<Map<String, dynamic>> query = includeArchived
        ? _equipmentRef(orgId).orderBy('assetId')
        : _equipmentRef(orgId)
              .where('isArchived', isEqualTo: false)
              .orderBy('assetId');

    return query.snapshots().map((snapshot) {
      return snapshot.docs
          .map(
            (doc) => Equipment.fromMap(doc.data(), docId: doc.id, orgId: orgId),
          )
          .toList();
    });
  }

  Stream<Equipment?> watchEquipmentById(String orgId, String assetId) {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    if (_useLocalFallback) {
      return _localStream(() => _localOrgEquipment(orgId)[normalizedId]);
    }

    return _equipmentRef(orgId).doc(normalizedId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return Equipment.fromMap(doc.data()!, docId: doc.id, orgId: orgId);
    });
  }

  Future<Equipment?> getEquipmentById(String orgId, String assetId) async {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    if (normalizedId.isEmpty) return null;
    if (_useLocalFallback) {
      return _localOrgEquipment(orgId)[normalizedId];
    }
    final doc = await _equipmentRef(orgId).doc(normalizedId).get();
    if (!doc.exists || doc.data() == null) return null;
    return Equipment.fromMap(doc.data()!, docId: doc.id, orgId: orgId);
  }

  Future<bool> assetExists(String orgId, String assetId) async {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    if (normalizedId.isEmpty) return false;
    if (_useLocalFallback) {
      return _localOrgEquipment(orgId).containsKey(normalizedId);
    }
    final doc = await _equipmentRef(orgId).doc(normalizedId).get();
    return doc.exists;
  }

  Stream<List<MaintenanceLog>> watchMaintenanceLogs(
    String orgId,
    String assetId, {
    int limit = AppConfig.perAssetLogsPageSize,
  }) {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    if (_useLocalFallback) {
      return _localStream(() {
        final logs = _localOrgLogs(orgId)
            .where((log) => log.assetId == normalizedId)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return logs.length > limit ? logs.sublist(0, limit) : logs;
      });
    }

    return _logsRef(orgId)
        .where('assetId', isEqualTo: normalizedId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .where((doc) => !doc.metadata.hasPendingWrites)
              .map(
                (doc) => MaintenanceLog.fromMap(
                  doc.data(),
                  docId: doc.id,
                  orgId: orgId,
                ),
              )
              .toList();
        });
  }

  /// Fetches maintenance logs incrementally (`createdAt > after`) so online
  /// sessions keep the local device cache topped up without burning quota.
  Future<List<MaintenanceLog>> fetchMaintenanceLogsDelta(
    String orgId, {
    DateTime? after,
    int limit = AppConfig.initialCachedLogsLimit,
  }) async {
    if (_useLocalFallback) {
      final filtered = _localOrgLogs(orgId).where((log) {
        if (after == null) return true;
        return log.createdAt.isAfter(after);
      }).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return filtered.length > limit ? filtered.sublist(0, limit) : filtered;
    }

    Query<Map<String, dynamic>> query = _logsRef(orgId);
    if (after != null) {
      query = query.where(
        'createdAt',
        isGreaterThan: Timestamp.fromDate(after),
      );
    }
    final snapshot = await query
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .get();
    return snapshot.docs
        .map(
          (doc) =>
              MaintenanceLog.fromMap(doc.data(), docId: doc.id, orgId: orgId),
        )
        .toList();
  }

  /// Organization-wide live feed of immutable maintenance logs so every
  /// approved worker can see updates logged by teammates in real time.
  Stream<List<MaintenanceLog>> watchFacilityActivityLogs(
    String orgId, {
    int limit = AppConfig.initialCachedLogsLimit,
  }) {
    if (_useLocalFallback) {
      return _localStream(() {
        final logs = List<MaintenanceLog>.from(_localOrgLogs(orgId))
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        if (logs.length > limit) {
          return logs.sublist(0, limit);
        }
        return logs;
      });
    }

    return _logsRef(orgId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .where((doc) => !doc.metadata.hasPendingWrites)
              .map(
                (doc) => MaintenanceLog.fromMap(
                  doc.data(),
                  docId: doc.id,
                  orgId: orgId,
                ),
              )
              .toList();
        });
  }

  // ---------------------------------------------------------------------------
  // Atomic WriteBatch Operations (Rules-Verified Actor Snapshots)
  // ---------------------------------------------------------------------------

  /// Creates a new equipment asset and an initial commissioning audit log atomically.
  Future<void> createEquipment({
    required String orgId,
    required Equipment equipment,
    required ActorSnapshot actor,
    required String initialNote,
  }) async {
    final normalizedId = Equipment.normalizeAssetId(equipment.assetId);
    if (normalizedId.isEmpty || !AppConfig.assetIdPattern.hasMatch(normalizedId)) {
      throw ArgumentError(
        'Asset ID must match A-Z, 0-9, ".", "_", or "-" (max ${AppConfig.maxAssetIdLength} chars).',
      );
    }

    final exists = await assetExists(orgId, normalizedId);
    if (exists) {
      throw StateError('Asset ID "$normalizedId" already exists.');
    }

    final noteText = initialNote.trim().isEmpty
        ? 'Asset registered in facility logbook.'
        : initialNote.trim();
    final now = DateTime.now();

    final cleanEquipment = equipment.copyWith(
      assetId: normalizedId,
      orgId: orgId,
      lastInspectedAt: now,
      createdAt: now,
      createdByUid: actor.uid,
      updatedByUid: actor.uid,
      updatedByName: actor.fullName,
      updatedByStaffId: actor.staffId,
      updatedByRole: actor.role,
      isArchived: false,
      schemaVersion: AppConfig.schemaVersion,
    );

    if (_useLocalFallback) {
      _localLogSequence++;
      final logId = 'LOG-$_localLogSequence';
      final log = MaintenanceLog(
        logId: logId,
        orgId: orgId,
        assetId: normalizedId,
        equipmentName: cleanEquipment.name,
        actionType: MaintenanceActionType.commissioning,
        previousStatus: cleanEquipment.status,
        newStatus: cleanEquipment.status,
        note: noteText,
        performedByUid: actor.uid,
        performedByName: actor.fullName,
        performedByStaffId: actor.staffId,
        performedByRole: actor.role,
        createdAt: now,
      );
      _localOrgEquipment(orgId)[normalizedId] = cleanEquipment.copyWith(
        lastLogId: logId,
      );
      _localOrgLogs(orgId).insert(0, log);
      _notifyLocalListeners();
      return;
    }

    final batch = _firestore.batch();
    final equipmentDoc = _equipmentRef(orgId).doc(normalizedId);
    final logDoc = _logsRef(orgId).doc();

    batch.set(
      equipmentDoc,
      cleanEquipment.copyWith(lastLogId: logDoc.id).toMap(
        useServerTimestamps: true,
      ),
    );
    batch.set(
      logDoc,
      MaintenanceLog(
        logId: logDoc.id,
        orgId: orgId,
        assetId: normalizedId,
        equipmentName: cleanEquipment.name,
        actionType: MaintenanceActionType.commissioning,
        previousStatus: cleanEquipment.status,
        newStatus: cleanEquipment.status,
        note: noteText,
        performedByUid: actor.uid,
        performedByName: actor.fullName,
        performedByStaffId: actor.staffId,
        performedByRole: actor.role,
        createdAt: now,
      ).toMap(useServerTimestamp: true),
    );

    await batch.commit();
  }

  /// Updates equipment metadata and appends an immutable `metadata_update` log entry atomically.
  Future<void> updateEquipmentMetadata({
    required String orgId,
    required Equipment updated,
    required EquipmentStatus previousStatus,
    required ActorSnapshot actor,
    String? note,
  }) async {
    final normalizedId = Equipment.normalizeAssetId(updated.assetId);
    final now = DateTime.now();
    final statusChanged = previousStatus != updated.status;
    final cleanNote = (note?.trim().isNotEmpty == true)
        ? note!.trim()
        : (statusChanged
              ? 'Status and equipment metadata updated.'
              : 'Equipment metadata updated (${updated.name}, ${updated.roomLocation}).');

    if (_useLocalFallback) {
      final orgEq = _localOrgEquipment(orgId);
      final existing = orgEq[normalizedId];
      if (existing == null) {
        throw StateError('Asset "$normalizedId" not found.');
      }
      _localLogSequence++;
      final logId = 'LOG-$_localLogSequence';
      orgEq[normalizedId] = existing.copyWith(
        name: updated.name,
        roomLocation: updated.roomLocation,
        status: updated.status,
        lastInspectedAt: now,
        updatedByUid: actor.uid,
        updatedByName: actor.fullName,
        updatedByStaffId: actor.staffId,
        updatedByRole: actor.role,
        lastLogId: logId,
      );
      _localOrgLogs(orgId).insert(
        0,
        MaintenanceLog(
          logId: logId,
          orgId: orgId,
          assetId: normalizedId,
          equipmentName: updated.name,
          actionType: MaintenanceActionType.metadataUpdate,
          previousStatus: previousStatus,
          newStatus: updated.status,
          note: cleanNote,
          performedByUid: actor.uid,
          performedByName: actor.fullName,
          performedByStaffId: actor.staffId,
          performedByRole: actor.role,
          createdAt: now,
        ),
      );
      _notifyLocalListeners();
      return;
    }

    final batch = _firestore.batch();
    final equipmentDoc = _equipmentRef(orgId).doc(normalizedId);
    final logDoc = _logsRef(orgId).doc();

    batch.update(equipmentDoc, <String, dynamic>{
      'name': updated.name.trim(),
      'roomLocation': updated.roomLocation.trim(),
      'status': updated.status.label,
      'lastInspectedAt': FieldValue.serverTimestamp(),
      'updatedByUid': actor.uid,
      'updatedByName': actor.fullName,
      'updatedByStaffId': actor.staffId,
      'updatedByRole': actor.role.value,
      'lastLogId': logDoc.id,
    });

    batch.set(
      logDoc,
      MaintenanceLog(
        logId: logDoc.id,
        orgId: orgId,
        assetId: normalizedId,
        equipmentName: updated.name,
        actionType: MaintenanceActionType.metadataUpdate,
        previousStatus: previousStatus,
        newStatus: updated.status,
        note: cleanNote,
        performedByUid: actor.uid,
        performedByName: actor.fullName,
        performedByStaffId: actor.staffId,
        performedByRole: actor.role,
        createdAt: now,
      ).toMap(useServerTimestamp: true),
    );

    await batch.commit();
  }

  /// Admin-only soft archive or restore of an equipment record with an audit log entry.
  Future<void> setEquipmentArchived({
    required String orgId,
    required String assetId,
    required bool archived,
    required ActorSnapshot actor,
  }) async {
    if (!actor.role.canArchiveEquipment) {
      throw StateError('Only admins can archive or restore equipment.');
    }

    final normalizedId = Equipment.normalizeAssetId(assetId);
    final existing = await getEquipmentById(orgId, normalizedId);
    if (existing == null) {
      throw StateError('Asset "$normalizedId" not found.');
    }

    final now = DateTime.now();
    final note = archived
        ? 'Asset archived by administrator.'
        : 'Asset restored from archive by administrator.';

    if (_useLocalFallback) {
      _localLogSequence++;
      final logId = 'LOG-$_localLogSequence';
      _localOrgEquipment(orgId)[normalizedId] = existing.copyWith(
        isArchived: archived,
        lastInspectedAt: now,
        updatedByUid: actor.uid,
        updatedByName: actor.fullName,
        updatedByStaffId: actor.staffId,
        updatedByRole: actor.role,
        lastLogId: logId,
      );
      _localOrgLogs(orgId).insert(
        0,
        MaintenanceLog(
          logId: logId,
          orgId: orgId,
          assetId: normalizedId,
          equipmentName: existing.name,
          actionType: MaintenanceActionType.metadataUpdate,
          previousStatus: existing.status,
          newStatus: existing.status,
          note: note,
          performedByUid: actor.uid,
          performedByName: actor.fullName,
          performedByStaffId: actor.staffId,
          performedByRole: actor.role,
          createdAt: now,
        ),
      );
      _notifyLocalListeners();
      return;
    }

    final batch = _firestore.batch();
    final equipmentDoc = _equipmentRef(orgId).doc(normalizedId);
    final logDoc = _logsRef(orgId).doc();

    batch.update(equipmentDoc, <String, dynamic>{
      'isArchived': archived,
      'lastInspectedAt': FieldValue.serverTimestamp(),
      'updatedByUid': actor.uid,
      'updatedByName': actor.fullName,
      'updatedByStaffId': actor.staffId,
      'updatedByRole': actor.role.value,
      'lastLogId': logDoc.id,
    });

    batch.set(
      logDoc,
      MaintenanceLog(
        logId: logDoc.id,
        orgId: orgId,
        assetId: normalizedId,
        equipmentName: existing.name,
        actionType: MaintenanceActionType.metadataUpdate,
        previousStatus: existing.status,
        newStatus: existing.status,
        note: note,
        performedByUid: actor.uid,
        performedByName: actor.fullName,
        performedByStaffId: actor.staffId,
        performedByRole: actor.role,
        createdAt: now,
      ).toMap(useServerTimestamp: true),
    );

    await batch.commit();
  }

  /// Technician-only request flagging an asset for deletion with a mandatory
  /// brief description. Asset remains active and inspectable until reviewed.
  Future<void> requestEquipmentDeletion({
    required String orgId,
    required String assetId,
    required String reason,
    required ActorSnapshot actor,
  }) async {
    if (!actor.role.canRequestEquipmentDeletion) {
      throw StateError(
        'Only technicians can submit asset deletion requests.',
      );
    }
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty ||
        cleanReason.length > AppConfig.maxDeletionReasonLength) {
      throw ArgumentError(
        'Deletion description must be 1–${AppConfig.maxDeletionReasonLength} characters.',
      );
    }

    final normalizedId = Equipment.normalizeAssetId(assetId);
    final existing = await getEquipmentById(orgId, normalizedId);
    if (existing == null) {
      throw StateError('Asset "$normalizedId" not found.');
    }
    if (existing.isDeleted) {
      throw StateError('Asset "$normalizedId" has already been deleted.');
    }
    if (existing.hasPendingDeletionRequest) {
      throw StateError(
        'A deletion request is already pending for "$normalizedId".',
      );
    }

    final now = DateTime.now();
    final logNote = 'Deletion requested: $cleanReason';

    if (_useLocalFallback) {
      _localLogSequence++;
      final logId = 'LOG-$_localLogSequence';
      _localOrgEquipment(orgId)[normalizedId] = existing.copyWith(
        deletionRequestStatus: 'pending',
        deletionRequestedAt: now,
        deletionRequestedByUid: actor.uid,
        deletionRequestedByName: actor.fullName,
        deletionRequestedByStaffId: actor.staffId,
        deletionRequestReason: cleanReason,
        lastInspectedAt: now,
        updatedByUid: actor.uid,
        updatedByName: actor.fullName,
        updatedByStaffId: actor.staffId,
        updatedByRole: actor.role,
        lastLogId: logId,
      );
      _localOrgLogs(orgId).insert(
        0,
        MaintenanceLog(
          logId: logId,
          orgId: orgId,
          assetId: normalizedId,
          equipmentName: existing.name,
          actionType: MaintenanceActionType.deletionRequested,
          previousStatus: existing.status,
          newStatus: existing.status,
          note: logNote,
          performedByUid: actor.uid,
          performedByName: actor.fullName,
          performedByStaffId: actor.staffId,
          performedByRole: actor.role,
          createdAt: now,
        ),
      );
      _notifyLocalListeners();
      return;
    }

    final batch = _firestore.batch();
    final equipmentDoc = _equipmentRef(orgId).doc(normalizedId);
    final logDoc = _logsRef(orgId).doc();

    batch.update(equipmentDoc, <String, dynamic>{
      'deletionRequestStatus': 'pending',
      'deletionRequestedAt': FieldValue.serverTimestamp(),
      'deletionRequestedByUid': actor.uid,
      'deletionRequestedByName': actor.fullName,
      'deletionRequestedByStaffId': actor.staffId,
      'deletionRequestReason': cleanReason,
      'lastInspectedAt': FieldValue.serverTimestamp(),
      'updatedByUid': actor.uid,
      'updatedByName': actor.fullName,
      'updatedByStaffId': actor.staffId,
      'updatedByRole': actor.role.value,
      'lastLogId': logDoc.id,
    });

    batch.set(
      logDoc,
      MaintenanceLog(
        logId: logDoc.id,
        orgId: orgId,
        assetId: normalizedId,
        equipmentName: existing.name,
        actionType: MaintenanceActionType.deletionRequested,
        previousStatus: existing.status,
        newStatus: existing.status,
        note: logNote,
        performedByUid: actor.uid,
        performedByName: actor.fullName,
        performedByStaffId: actor.staffId,
        performedByRole: actor.role,
        createdAt: now,
      ).toMap(useServerTimestamp: true),
    );

    await batch.commit();
  }

  /// Admin-only denial of a technician's pending asset deletion request.
  /// Clears request fields and logs an immutable `deletion_denied` entry.
  Future<void> denyEquipmentDeletion({
    required String orgId,
    required String assetId,
    required ActorSnapshot adminActor,
    String? reason,
  }) async {
    if (!adminActor.role.canDeleteEquipmentDirectly) {
      throw StateError('Only admins can deny asset deletion requests.');
    }
    final cleanReason = reason?.trim();
    if (cleanReason != null &&
        cleanReason.length > AppConfig.maxDeletionReasonLength) {
      throw ArgumentError(
        'Reason must be at most ${AppConfig.maxDeletionReasonLength} characters.',
      );
    }

    final normalizedId = Equipment.normalizeAssetId(assetId);
    final existing = await getEquipmentById(orgId, normalizedId);
    if (existing == null) {
      throw StateError('Asset "$normalizedId" not found.');
    }
    if (existing.isDeleted) {
      throw StateError('Asset "$normalizedId" has already been deleted.');
    }
    if (!existing.hasPendingDeletionRequest) {
      throw StateError('No pending deletion request exists for "$normalizedId".');
    }

    final now = DateTime.now();
    final logNote = (cleanReason != null && cleanReason.isNotEmpty)
        ? 'Deletion request denied by administrator: $cleanReason'
        : 'Deletion request denied by administrator.';

    if (_useLocalFallback) {
      _localLogSequence++;
      final logId = 'LOG-$_localLogSequence';
      _localOrgEquipment(orgId)[normalizedId] = existing.copyWith(
        clearDeletionRequest: true,
        lastInspectedAt: now,
        updatedByUid: adminActor.uid,
        updatedByName: adminActor.fullName,
        updatedByStaffId: adminActor.staffId,
        updatedByRole: adminActor.role,
        lastLogId: logId,
      );
      _localOrgLogs(orgId).insert(
        0,
        MaintenanceLog(
          logId: logId,
          orgId: orgId,
          assetId: normalizedId,
          equipmentName: existing.name,
          actionType: MaintenanceActionType.deletionDenied,
          previousStatus: existing.status,
          newStatus: existing.status,
          note: logNote,
          performedByUid: adminActor.uid,
          performedByName: adminActor.fullName,
          performedByStaffId: adminActor.staffId,
          performedByRole: adminActor.role,
          createdAt: now,
        ),
      );
      _notifyLocalListeners();
      return;
    }

    final batch = _firestore.batch();
    final equipmentDoc = _equipmentRef(orgId).doc(normalizedId);
    final logDoc = _logsRef(orgId).doc();

    batch.update(equipmentDoc, <String, dynamic>{
      'deletionRequestStatus': null,
      'deletionRequestedAt': null,
      'deletionRequestedByUid': null,
      'deletionRequestedByName': null,
      'deletionRequestedByStaffId': null,
      'deletionRequestReason': null,
      'lastInspectedAt': FieldValue.serverTimestamp(),
      'updatedByUid': adminActor.uid,
      'updatedByName': adminActor.fullName,
      'updatedByStaffId': adminActor.staffId,
      'updatedByRole': adminActor.role.value,
      'lastLogId': logDoc.id,
    });

    batch.set(
      logDoc,
      MaintenanceLog(
        logId: logDoc.id,
        orgId: orgId,
        assetId: normalizedId,
        equipmentName: existing.name,
        actionType: MaintenanceActionType.deletionDenied,
        previousStatus: existing.status,
        newStatus: existing.status,
        note: logNote,
        performedByUid: adminActor.uid,
        performedByName: adminActor.fullName,
        performedByStaffId: adminActor.staffId,
        performedByRole: adminActor.role,
        createdAt: now,
      ).toMap(useServerTimestamp: true),
    );

    await batch.commit();
  }

  /// Admin-only soft delete (direct or approving a pending technician request).
  /// Hides the asset from the app while permanently retaining the document and
  /// immutable audit trail in Firestore to prevent insider sabotage.
  Future<void> deleteEquipment({
    required String orgId,
    required String assetId,
    required ActorSnapshot adminActor,
    String? reason,
  }) async {
    if (!adminActor.role.canDeleteEquipmentDirectly) {
      throw StateError('Only admins can delete equipment.');
    }
    final cleanReason = reason?.trim();
    if (cleanReason != null &&
        cleanReason.length > AppConfig.maxDeletionReasonLength) {
      throw ArgumentError(
        'Reason must be at most ${AppConfig.maxDeletionReasonLength} characters.',
      );
    }

    final normalizedId = Equipment.normalizeAssetId(assetId);
    final existing = await getEquipmentById(orgId, normalizedId);
    if (existing == null) {
      throw StateError('Asset "$normalizedId" not found.');
    }
    if (existing.isDeleted) {
      throw StateError('Asset "$normalizedId" has already been deleted.');
    }

    final wasRequested = existing.hasPendingDeletionRequest;
    final effectiveReason = (cleanReason != null && cleanReason.isNotEmpty)
        ? cleanReason
        : (wasRequested &&
                  existing.deletionRequestReason?.trim().isNotEmpty == true
              ? existing.deletionRequestReason!.trim()
              : 'Deleted by administrator.');
    final logNote = wasRequested
        ? 'Deletion approved (requested by ${existing.deletionRequestedByName ?? 'Technician'} · ${existing.deletionRequestedByStaffId ?? 'UNASSIGNED'}): $effectiveReason'
        : 'Deleted by administrator: $effectiveReason';

    final now = DateTime.now();

    if (_useLocalFallback) {
      _localLogSequence++;
      final logId = 'LOG-$_localLogSequence';
      _localOrgEquipment(orgId)[normalizedId] = existing.copyWith(
        isDeleted: true,
        deletedAt: now,
        deletedByUid: adminActor.uid,
        deletedByName: adminActor.fullName,
        deletedByStaffId: adminActor.staffId,
        deletionReason: effectiveReason,
        deletionRequestStatus: wasRequested ? 'approved' : null,
        lastInspectedAt: now,
        updatedByUid: adminActor.uid,
        updatedByName: adminActor.fullName,
        updatedByStaffId: adminActor.staffId,
        updatedByRole: adminActor.role,
        lastLogId: logId,
      );
      _localOrgLogs(orgId).insert(
        0,
        MaintenanceLog(
          logId: logId,
          orgId: orgId,
          assetId: normalizedId,
          equipmentName: existing.name,
          actionType: MaintenanceActionType.deleted,
          previousStatus: existing.status,
          newStatus: existing.status,
          note: logNote,
          performedByUid: adminActor.uid,
          performedByName: adminActor.fullName,
          performedByStaffId: adminActor.staffId,
          performedByRole: adminActor.role,
          createdAt: now,
        ),
      );
      _notifyLocalListeners();
      return;
    }

    final batch = _firestore.batch();
    final equipmentDoc = _equipmentRef(orgId).doc(normalizedId);
    final logDoc = _logsRef(orgId).doc();

    final updateData = <String, dynamic>{
      'isDeleted': true,
      'deletedAt': FieldValue.serverTimestamp(),
      'deletedByUid': adminActor.uid,
      'deletedByName': adminActor.fullName,
      'deletedByStaffId': adminActor.staffId,
      'deletionReason': effectiveReason,
      if (wasRequested) 'deletionRequestStatus': 'approved',
      'lastInspectedAt': FieldValue.serverTimestamp(),
      'updatedByUid': adminActor.uid,
      'updatedByName': adminActor.fullName,
      'updatedByStaffId': adminActor.staffId,
      'updatedByRole': adminActor.role.value,
      'lastLogId': logDoc.id,
    };
    batch.update(equipmentDoc, updateData);

    batch.set(
      logDoc,
      MaintenanceLog(
        logId: logDoc.id,
        orgId: orgId,
        assetId: normalizedId,
        equipmentName: existing.name,
        actionType: MaintenanceActionType.deleted,
        previousStatus: existing.status,
        newStatus: existing.status,
        note: logNote,
        performedByUid: adminActor.uid,
        performedByName: adminActor.fullName,
        performedByStaffId: adminActor.staffId,
        performedByRole: adminActor.role,
        createdAt: now,
      ).toMap(useServerTimestamp: true),
    );

    await batch.commit();
  }

  /// Atomically updates `organizations/{orgId}/equipment/{assetId}` and inserts
  /// an immutable document in `organizations/{orgId}/maintenance_logs/{logId}`.
  Future<void> logInspectionAtomic({
    required String orgId,
    required String assetId,
    required String equipmentName,
    required EquipmentStatus previousStatus,
    required EquipmentStatus newStatus,
    required String note,
    required ActorSnapshot actor,
  }) async {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    final cleanNote = note.trim();
    if (newStatus.requiresNote && cleanNote.isEmpty) {
      throw ArgumentError(
        'Descriptive notes are required for ${newStatus.label} status.',
      );
    }
    final resolvedNote = cleanNote.isEmpty
        ? 'Routine inspection completed; status confirmed ${newStatus.label}.'
        : cleanNote;
    final now = DateTime.now();

    if (_useLocalFallback) {
      final orgEq = _localOrgEquipment(orgId);
      final current = orgEq[normalizedId];
      if (current == null) {
        throw StateError('Asset "$normalizedId" not found.');
      }
      _localLogSequence++;
      final logId = 'LOG-$_localLogSequence';
      final logEntry = MaintenanceLog(
        logId: logId,
        orgId: orgId,
        assetId: normalizedId,
        equipmentName: equipmentName,
        actionType: MaintenanceActionType.inspection,
        previousStatus: previousStatus,
        newStatus: newStatus,
        note: resolvedNote,
        performedByUid: actor.uid,
        performedByName: actor.fullName,
        performedByStaffId: actor.staffId,
        performedByRole: actor.role,
        createdAt: now,
      );

      orgEq[normalizedId] = current.copyWith(
        status: newStatus,
        lastInspectedAt: now,
        updatedByUid: actor.uid,
        updatedByName: actor.fullName,
        updatedByStaffId: actor.staffId,
        updatedByRole: actor.role,
        lastLogId: logId,
      );
      _localOrgLogs(orgId).insert(0, logEntry);
      _notifyLocalListeners();
      return;
    }

    final WriteBatch batch = _firestore.batch();
    final equipmentDoc = _equipmentRef(orgId).doc(normalizedId);
    final logDoc = _logsRef(orgId).doc();

    batch.update(equipmentDoc, <String, dynamic>{
      'status': newStatus.label,
      'lastInspectedAt': FieldValue.serverTimestamp(),
      'updatedByUid': actor.uid,
      'updatedByName': actor.fullName,
      'updatedByStaffId': actor.staffId,
      'updatedByRole': actor.role.value,
      'lastLogId': logDoc.id,
    });

    batch.set(
      logDoc,
      MaintenanceLog(
        logId: logDoc.id,
        orgId: orgId,
        assetId: normalizedId,
        equipmentName: equipmentName,
        actionType: MaintenanceActionType.inspection,
        previousStatus: previousStatus,
        newStatus: newStatus,
        note: resolvedNote,
        performedByUid: actor.uid,
        performedByName: actor.fullName,
        performedByStaffId: actor.staffId,
        performedByRole: actor.role,
        createdAt: now,
      ).toMap(useServerTimestamp: true),
    );

    await batch.commit();
  }

  // ---------------------------------------------------------------------------
  // Transactional Offline Outbox Sync & Conflict Detection
  // ---------------------------------------------------------------------------

  /// 1-second tolerance avoids false concurrent-update conflicts caused by
  /// microsecond vs millisecond truncation during JSON cache round-tripping.
  static bool _isSameBaselineTimestamp(
    DateTime serverTime,
    DateTime baselineTime,
  ) {
    return (serverTime.millisecondsSinceEpoch -
                baselineTime.millisecondsSinceEpoch)
            .abs() <=
        1000;
  }

  Future<SyncItemOutcome> syncQueuedCreateEquipment({
    required OfflineQueueItem item,
  }) async {
    final normalizedId = Equipment.normalizeAssetId(item.assetId);
    if (normalizedId.isEmpty ||
        !AppConfig.assetIdPattern.hasMatch(normalizedId)) {
      return SyncItemOutcome.failed(
        'Invalid Asset ID "$normalizedId". Use A-Z, 0-9, ".", "_", "-".',
      );
    }

    final noteText = item.note.trim().isEmpty
        ? 'Asset registered offline and synced to facility logbook.'
        : item.note.trim();
    final now = DateTime.now();

    final equipment = Equipment(
      assetId: normalizedId,
      orgId: item.orgId,
      name: item.equipmentName,
      roomLocation: item.roomLocation,
      status: item.newStatus,
      lastInspectedAt: now,
      createdAt: now,
      createdByUid: item.actor.uid,
      updatedByUid: item.actor.uid,
      updatedByName: item.actor.fullName,
      updatedByStaffId: item.actor.staffId,
      updatedByRole: item.actor.role,
      isArchived: false,
      schemaVersion: AppConfig.schemaVersion,
    );

    if (_useLocalFallback) {
      final orgEq = _localOrgEquipment(item.orgId);
      final existing = orgEq[normalizedId];
      if (existing != null) {
        if (existing.isDeleted) {
          return SyncItemOutcome.conflict(
            OfflineConflictReason.duplicateAssetId,
            errorMessage:
                'Asset ID "$normalizedId" was previously deleted and is reserved in the audit registry.',
          );
        }
        return SyncItemOutcome.conflict(
          OfflineConflictReason.duplicateAssetId,
          serverEquipment: existing,
          errorMessage:
              'Asset "$normalizedId" was already registered on the server.',
        );
      }

      _localLogSequence++;
      final logId = 'LOG-$_localLogSequence';
      final log = MaintenanceLog(
        logId: logId,
        orgId: item.orgId,
        assetId: normalizedId,
        equipmentName: equipment.name,
        actionType: MaintenanceActionType.commissioning,
        previousStatus: equipment.status,
        newStatus: equipment.status,
        note: noteText,
        performedByUid: item.actor.uid,
        performedByName: item.actor.fullName,
        performedByStaffId: item.actor.staffId,
        performedByRole: item.actor.role,
        createdAt: now,
        offlineRecordedAt: item.recordedAt,
      );
      orgEq[normalizedId] = equipment.copyWith(lastLogId: logId);
      _localOrgLogs(item.orgId).insert(0, log);
      _notifyLocalListeners();
      return SyncItemOutcome.synced(committedTimestamp: now);
    }

    final equipmentDoc = _equipmentRef(item.orgId).doc(normalizedId);
    final logDoc = _logsRef(item.orgId).doc();

    try {
      final outcome = await _firestore.runTransaction<SyncItemOutcome>((
        tx,
      ) async {
        final snap = await tx.get(equipmentDoc);
        if (snap.exists && snap.data() != null) {
          final existingEq = Equipment.fromMap(
            snap.data()!,
            docId: snap.id,
            orgId: item.orgId,
          );
          if (existingEq.isDeleted) {
            return SyncItemOutcome.conflict(
              OfflineConflictReason.duplicateAssetId,
              errorMessage:
                  'Asset ID "$normalizedId" was previously deleted and is reserved in the audit registry.',
            );
          }
          return SyncItemOutcome.conflict(
            OfflineConflictReason.duplicateAssetId,
            serverEquipment: existingEq,
            errorMessage:
                'Asset "$normalizedId" was already registered on the server.',
          );
        }

        tx.set(
          equipmentDoc,
          equipment.copyWith(lastLogId: logDoc.id).toMap(
            useServerTimestamps: true,
          ),
        );
        tx.set(
          logDoc,
          MaintenanceLog(
            logId: logDoc.id,
            orgId: item.orgId,
            assetId: normalizedId,
            equipmentName: equipment.name,
            actionType: MaintenanceActionType.commissioning,
            previousStatus: equipment.status,
            newStatus: equipment.status,
            note: noteText,
            performedByUid: item.actor.uid,
            performedByName: item.actor.fullName,
            performedByStaffId: item.actor.staffId,
            performedByRole: item.actor.role,
            createdAt: now,
            offlineRecordedAt: item.recordedAt,
          ).toMap(useServerTimestamp: true),
        );
        return SyncItemOutcome.synced(committedTimestamp: now);
      });

      if (!outcome.synced) return outcome;
      DateTime committedTime = now;
      try {
        final committed = await equipmentDoc.get();
        if (committed.exists && committed.data() != null) {
          committedTime = Equipment.fromMap(
            committed.data()!,
            docId: committed.id,
            orgId: item.orgId,
          ).lastInspectedAt;
        }
      } catch (_) {
        // Fallback to local clock if post-commit timestamp read fails.
      }
      return SyncItemOutcome.synced(committedTimestamp: committedTime);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        return SyncItemOutcome.conflict(
          OfflineConflictReason.permissionDenied,
          errorMessage: e.message ?? 'Permission denied by security rules.',
        );
      }
      return SyncItemOutcome.failed(e.message ?? e.code);
    } catch (e) {
      return SyncItemOutcome.failed(e.toString());
    }
  }

  Future<SyncItemOutcome> syncQueuedInspection({
    required OfflineQueueItem item,
    bool forceOverride = false,
  }) async {
    final normalizedId = Equipment.normalizeAssetId(item.assetId);
    final cleanNote = item.note.trim();
    if (item.newStatus.requiresNote && cleanNote.isEmpty) {
      return SyncItemOutcome.failed(
        'Descriptive notes are required for ${item.newStatus.label} status.',
      );
    }
    final resolvedNote = cleanNote.isEmpty
        ? 'Offline inspection completed; status confirmed ${item.newStatus.label}.'
        : cleanNote;
    final now = DateTime.now();

    if (_useLocalFallback) {
      final orgEq = _localOrgEquipment(item.orgId);
      final serverEq = orgEq[normalizedId];
      if (serverEq == null) {
        return SyncItemOutcome.conflict(
          OfflineConflictReason.targetMissing,
          errorMessage: 'Asset "$normalizedId" no longer exists on the server.',
        );
      }
      if (serverEq.isDeleted) {
        return SyncItemOutcome.conflict(
          OfflineConflictReason.targetMissing,
          errorMessage: 'Asset "$normalizedId" was deleted by an administrator.',
        );
      }
      if (serverEq.isArchived && !forceOverride) {
        return SyncItemOutcome.conflict(
          OfflineConflictReason.assetArchived,
          serverEquipment: serverEq,
          errorMessage:
              'Asset "$normalizedId" was archived while you were offline.',
        );
      }
      if (!forceOverride &&
          item.baselineLastInspectedAt != null &&
          !_isSameBaselineTimestamp(
            serverEq.lastInspectedAt,
            item.baselineLastInspectedAt!,
          )) {
        return SyncItemOutcome.conflict(
          OfflineConflictReason.concurrentUpdate,
          serverEquipment: serverEq,
          errorMessage:
              '${serverEq.updatedByCompact} updated "$normalizedId" while you were offline.',
        );
      }

      _localLogSequence++;
      final logId = 'LOG-$_localLogSequence';
      final logEntry = MaintenanceLog(
        logId: logId,
        orgId: item.orgId,
        assetId: normalizedId,
        equipmentName: serverEq.name,
        actionType: MaintenanceActionType.inspection,
        previousStatus: serverEq.status,
        newStatus: item.newStatus,
        note: resolvedNote,
        performedByUid: item.actor.uid,
        performedByName: item.actor.fullName,
        performedByStaffId: item.actor.staffId,
        performedByRole: item.actor.role,
        createdAt: now,
        offlineRecordedAt: item.recordedAt,
      );
      orgEq[normalizedId] = serverEq.copyWith(
        status: item.newStatus,
        lastInspectedAt: now,
        updatedByUid: item.actor.uid,
        updatedByName: item.actor.fullName,
        updatedByStaffId: item.actor.staffId,
        updatedByRole: item.actor.role,
        lastLogId: logId,
      );
      _localOrgLogs(item.orgId).insert(0, logEntry);
      _notifyLocalListeners();
      return SyncItemOutcome.synced(committedTimestamp: now);
    }

    final equipmentDoc = _equipmentRef(item.orgId).doc(normalizedId);
    final logDoc = _logsRef(item.orgId).doc();

    try {
      final outcome = await _firestore.runTransaction<SyncItemOutcome>((
        tx,
      ) async {
        final snap = await tx.get(equipmentDoc);
        if (!snap.exists || snap.data() == null) {
          return SyncItemOutcome.conflict(
            OfflineConflictReason.targetMissing,
            errorMessage:
                'Asset "$normalizedId" no longer exists on the server.',
          );
        }

        final serverEq = Equipment.fromMap(
          snap.data()!,
          docId: snap.id,
          orgId: item.orgId,
        );
        if (serverEq.isDeleted) {
          return SyncItemOutcome.conflict(
            OfflineConflictReason.targetMissing,
            errorMessage:
                'Asset "$normalizedId" was deleted by an administrator.',
          );
        }
        if (serverEq.isArchived && !forceOverride) {
          return SyncItemOutcome.conflict(
            OfflineConflictReason.assetArchived,
            serverEquipment: serverEq,
            errorMessage:
                'Asset "$normalizedId" was archived while you were offline.',
          );
        }
        if (!forceOverride &&
            item.baselineLastInspectedAt != null &&
            !_isSameBaselineTimestamp(
              serverEq.lastInspectedAt,
              item.baselineLastInspectedAt!,
            )) {
          return SyncItemOutcome.conflict(
            OfflineConflictReason.concurrentUpdate,
            serverEquipment: serverEq,
            errorMessage:
                '${serverEq.updatedByCompact} updated "$normalizedId" while you were offline.',
          );
        }

        tx.update(equipmentDoc, <String, dynamic>{
          'status': item.newStatus.label,
          'lastInspectedAt': FieldValue.serverTimestamp(),
          'updatedByUid': item.actor.uid,
          'updatedByName': item.actor.fullName,
          'updatedByStaffId': item.actor.staffId,
          'updatedByRole': item.actor.role.value,
          'lastLogId': logDoc.id,
        });
        tx.set(
          logDoc,
          MaintenanceLog(
            logId: logDoc.id,
            orgId: item.orgId,
            assetId: normalizedId,
            equipmentName: serverEq.name,
            actionType: MaintenanceActionType.inspection,
            previousStatus: serverEq.status,
            newStatus: item.newStatus,
            note: resolvedNote,
            performedByUid: item.actor.uid,
            performedByName: item.actor.fullName,
            performedByStaffId: item.actor.staffId,
            performedByRole: item.actor.role,
            createdAt: now,
            offlineRecordedAt: item.recordedAt,
          ).toMap(useServerTimestamp: true),
        );
        return SyncItemOutcome.synced(committedTimestamp: now);
      });

      if (!outcome.synced) return outcome;
      DateTime committedTime = now;
      try {
        final committed = await equipmentDoc.get();
        if (committed.exists && committed.data() != null) {
          committedTime = Equipment.fromMap(
            committed.data()!,
            docId: committed.id,
            orgId: item.orgId,
          ).lastInspectedAt;
        }
      } catch (_) {
        // Fallback to local clock if post-commit timestamp read fails.
      }
      return SyncItemOutcome.synced(committedTimestamp: committedTime);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        return SyncItemOutcome.conflict(
          OfflineConflictReason.permissionDenied,
          errorMessage: e.message ?? 'Permission denied by security rules.',
        );
      }
      return SyncItemOutcome.failed(e.message ?? e.code);
    } catch (e) {
      return SyncItemOutcome.failed(e.toString());
    }
  }

  /// Appends an immutable `offline_note` log without modifying the live
  /// equipment document (used when keeping the teammate's newer server status).
  Future<SyncItemOutcome> appendConflictNoteOnly({
    required OfflineQueueItem item,
  }) async {
    final normalizedId = Equipment.normalizeAssetId(item.assetId);
    final resolvedNote = item.note.trim().isEmpty
        ? 'Offline check recorded as ${item.newStatus.label} (server status kept).'
        : item.note.trim();
    final now = DateTime.now();

    if (_useLocalFallback) {
      final serverEq = _localOrgEquipment(item.orgId)[normalizedId];
      if (serverEq == null) {
        return SyncItemOutcome.conflict(
          OfflineConflictReason.targetMissing,
          errorMessage: 'Asset "$normalizedId" no longer exists on the server.',
        );
      }
      if (serverEq.isDeleted) {
        return SyncItemOutcome.conflict(
          OfflineConflictReason.targetMissing,
          errorMessage: 'Asset "$normalizedId" was deleted by an administrator.',
        );
      }

      _localLogSequence++;
      _localOrgLogs(item.orgId).insert(
        0,
        MaintenanceLog(
          logId: 'LOG-$_localLogSequence',
          orgId: item.orgId,
          assetId: normalizedId,
          equipmentName: serverEq.name,
          actionType: MaintenanceActionType.offlineNote,
          previousStatus: item.previousStatus,
          newStatus: item.newStatus,
          note: resolvedNote,
          performedByUid: item.actor.uid,
          performedByName: item.actor.fullName,
          performedByStaffId: item.actor.staffId,
          performedByRole: item.actor.role,
          createdAt: now,
          offlineRecordedAt: item.recordedAt,
        ),
      );
      _notifyLocalListeners();
      return SyncItemOutcome.synced(committedTimestamp: now);
    }

    final equipmentDoc = _equipmentRef(item.orgId).doc(normalizedId);
    final logDoc = _logsRef(item.orgId).doc();

    try {
      return await _firestore.runTransaction<SyncItemOutcome>((tx) async {
        final snap = await tx.get(equipmentDoc);
        if (!snap.exists || snap.data() == null) {
          return SyncItemOutcome.conflict(
            OfflineConflictReason.targetMissing,
            errorMessage:
                'Asset "$normalizedId" no longer exists on the server.',
          );
        }
        final serverEq = Equipment.fromMap(
          snap.data()!,
          docId: snap.id,
          orgId: item.orgId,
        );
        if (serverEq.isDeleted) {
          return SyncItemOutcome.conflict(
            OfflineConflictReason.targetMissing,
            errorMessage:
                'Asset "$normalizedId" was deleted by an administrator.',
          );
        }
        tx.set(
          logDoc,
          MaintenanceLog(
            logId: logDoc.id,
            orgId: item.orgId,
            assetId: normalizedId,
            equipmentName: serverEq.name,
            actionType: MaintenanceActionType.offlineNote,
            previousStatus: item.previousStatus,
            newStatus: item.newStatus,
            note: resolvedNote,
            performedByUid: item.actor.uid,
            performedByName: item.actor.fullName,
            performedByStaffId: item.actor.staffId,
            performedByRole: item.actor.role,
            createdAt: now,
            offlineRecordedAt: item.recordedAt,
          ).toMap(useServerTimestamp: true),
        );
        return SyncItemOutcome.synced(committedTimestamp: now);
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        return SyncItemOutcome.conflict(
          OfflineConflictReason.permissionDenied,
          errorMessage: e.message ?? 'Permission denied by security rules.',
        );
      }
      return SyncItemOutcome.failed(e.message ?? e.code);
    } catch (e) {
      return SyncItemOutcome.failed(e.toString());
    }
  }

  /// Explicit Admin-only helper that loads 5 sample lab records into an empty
  /// organization inventory. Stamped with the calling admin's verified identity
  /// so it satisfies all Firestore Security Rules.
  Future<void> seedSampleLabData({
    required String orgId,
    required ActorSnapshot adminActor,
  }) async {
    if (!adminActor.role.canManageMembers) {
      throw StateError('Only admins can load sample facility data.');
    }

    if (_useLocalFallback) {
      _initLocalSeedData();
      _notifyLocalListeners();
      return;
    }

    final existing = await _equipmentRef(orgId).limit(1).get();
    if (existing.docs.isNotEmpty) return;

    final sampleAssets = <({
      String assetId,
      String name,
      String room,
      EquipmentStatus status,
      String note,
    })>[
      (
        assetId: 'PC-01',
        name: 'Digital Storage Oscilloscope',
        room: 'Lab Room B-204',
        status: EquipmentStatus.needsService,
        note:
            'Channel 2 trigger drifts above 50 MHz. Flagged for probe recalibration.',
      ),
      (
        assetId: 'HV-04',
        name: 'High-Voltage Test Bench',
        room: 'Lab Room A-102',
        status: EquipmentStatus.broken,
        note: 'Main isolation breaker trips under 240V load; tagged out.',
      ),
      (
        assetId: 'SC-03',
        name: 'Chemical Fume Hood Exhaust',
        room: 'Chem Lab B-208',
        status: EquipmentStatus.broken,
        note: 'Airflow sensor alarm triggered; exhaust blower belt worn.',
      ),
      (
        assetId: 'AC-01',
        name: 'HVAC Chiller Unit',
        room: 'Mechanical Bay 1',
        status: EquipmentStatus.working,
        note: 'Coolant pressure and compressor amperage within nominal range.',
      ),
      (
        assetId: 'PR-02',
        name: 'Industrial 3D Resin Printer',
        room: 'Fab Lab C-110',
        status: EquipmentStatus.working,
        note: 'UV matrix calibrated and FEP film inspected.',
      ),
    ];

    final now = DateTime.now();
    final batch = _firestore.batch();
    for (final item in sampleAssets) {
      final equipmentDoc = _equipmentRef(orgId).doc(item.assetId);
      final logDoc = _logsRef(orgId).doc();
      batch.set(
        equipmentDoc,
        Equipment(
          assetId: item.assetId,
          orgId: orgId,
          name: item.name,
          roomLocation: item.room,
          status: item.status,
          lastInspectedAt: now,
          updatedByUid: adminActor.uid,
          updatedByName: adminActor.fullName,
          updatedByStaffId: adminActor.staffId,
          updatedByRole: adminActor.role,
          createdAt: now,
          createdByUid: adminActor.uid,
          lastLogId: logDoc.id,
        ).toMap(useServerTimestamps: true),
      );
      batch.set(
        logDoc,
        MaintenanceLog(
          logId: logDoc.id,
          orgId: orgId,
          assetId: item.assetId,
          equipmentName: item.name,
          actionType: MaintenanceActionType.commissioning,
          previousStatus: item.status,
          newStatus: item.status,
          note: item.note,
          performedByUid: adminActor.uid,
          performedByName: adminActor.fullName,
          performedByStaffId: adminActor.staffId,
          performedByRole: adminActor.role,
          createdAt: now,
        ).toMap(useServerTimestamp: true),
      );
    }
    await batch.commit();
  }

  void dispose() {
    _localChangeController.close();
  }
}
