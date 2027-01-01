// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #6, #9.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:assetkeyapp/config/app_config.dart';

/// Organization-scoped RBAC role stored at `organizations/{orgId}/members/{uid}`.
enum MemberRole {
  admin('admin', 'Admin'),
  technician('technician', 'Technician'),
  viewer('viewer', 'Viewer');

  const MemberRole(this.value, this.label);

  final String value;
  final String label;

  bool get canManageMembers => this == MemberRole.admin;
  bool get canArchiveEquipment => this == MemberRole.admin;
  bool get canDeleteEquipmentDirectly => this == MemberRole.admin;
  bool get canRequestEquipmentDeletion => this == MemberRole.technician;
  bool get canManageEquipment =>
      this == MemberRole.admin || this == MemberRole.technician;
  bool get canLogMaintenance =>
      this == MemberRole.admin || this == MemberRole.technician;
  bool get isReadOnly => this == MemberRole.viewer;

  /// Defaults to least-privileged write role (`technician`), never `admin`.
  static MemberRole fromString(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    return switch (normalized) {
      'admin' => MemberRole.admin,
      'viewer' => MemberRole.viewer,
      _ => MemberRole.technician,
    };
  }
}

/// Organization membership approval lifecycle state.
enum MembershipStatus {
  pending('pending', 'Pending Approval'),
  approved('approved', 'Approved'),
  rejected('rejected', 'Not Approved'),
  suspended('suspended', 'Suspended'),
  pendingDeletion('pending_deletion', 'Deletion Pending'),
  deleted('deleted', 'Deleted');

  const MembershipStatus(this.value, this.label);

  final String value;
  final String label;

  bool get isActiveAccess => this == MembershipStatus.approved;
  bool get blocksLogin =>
      this == MembershipStatus.pendingDeletion ||
      this == MembershipStatus.deleted;
  bool get isPendingDeletion => this == MembershipStatus.pendingDeletion;
  bool get isDeleted => this == MembershipStatus.deleted;

  /// Defaults to `pending` so unknown/missing values never grant access.
  static MembershipStatus fromString(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    return switch (normalized) {
      'approved' => MembershipStatus.approved,
      'rejected' => MembershipStatus.rejected,
      'suspended' => MembershipStatus.suspended,
      'pending_deletion' => MembershipStatus.pendingDeletion,
      'deleted' => MembershipStatus.deleted,
      _ => MembershipStatus.pending,
    };
  }
}

/// Verified non-PII identity snapshot stamped onto equipment updates and
/// immutable maintenance logs (verified server-side against `members/{uid}`).
class ActorSnapshot {
  const ActorSnapshot({
    required this.uid,
    required this.fullName,
    required this.staffId,
    required this.role,
  });

  final String uid;
  final String fullName;
  final String staffId;
  final MemberRole role;

  /// Human-readable audit attribution without exposing email PII.
  String get displayLabel =>
      staffId.trim().isNotEmpty ? '$fullName · $staffId' : fullName;

  /// Compact single-line attribution suitable for dense cards.
  String get compactLabel =>
      staffId.trim().isNotEmpty ? '$fullName ($staffId)' : fullName;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'uid': uid,
      'fullName': fullName,
      'staffId': staffId,
      'role': role.value,
    };
  }

  factory ActorSnapshot.fromMap(Map<String, dynamic> map) {
    return ActorSnapshot(
      uid: (map['uid'] as String?) ?? '',
      fullName: ((map['fullName'] as String?) ?? 'Facility Technician').trim(),
      staffId: ((map['staffId'] as String?) ?? 'UNASSIGNED')
          .trim()
          .toUpperCase(),
      role: MemberRole.fromString(map['role'] as String?),
    );
  }
}

/// Organization membership record stored at `organizations/{orgId}/members/{uid}`.
/// Readable only by the owner (`uid`) or an approved Admin of `orgId`.
class OrgMember {
  const OrgMember({
    required this.uid,
    required this.orgId,
    required this.fullName,
    required this.staffId,
    required this.email,
    required this.role,
    required this.status,
    required this.requestedAt,
    this.reviewedAt,
    this.reviewedByUid,
    this.reviewedByName,
    this.statusReason,
    this.deletionRequestedAt,
    this.deletionRequestReason,
    this.peerAdminUid,
    this.deletedAt,
    this.deletedByUid,
    this.deletedByName,
    this.schemaVersion = AppConfig.schemaVersion,
  });

  final String uid;
  final String orgId;
  final String fullName;
  final String staffId;
  final String email;
  final MemberRole role;
  final MembershipStatus status;
  final DateTime requestedAt;
  final DateTime? reviewedAt;
  final String? reviewedByUid;
  final String? reviewedByName;
  final String? statusReason;
  final DateTime? deletionRequestedAt;
  final String? deletionRequestReason;
  final String? peerAdminUid;
  final DateTime? deletedAt;
  final String? deletedByUid;
  final String? deletedByName;
  final int schemaVersion;

  bool get isApproved => status == MembershipStatus.approved;
  bool get isAdmin => isApproved && role == MemberRole.admin;

  ActorSnapshot toActorSnapshot() {
    return ActorSnapshot(
      uid: uid,
      fullName: fullName.trim(),
      staffId: staffId.trim().toUpperCase(),
      role: role,
    );
  }

  /// Strict 13-key payload for initial self-submitted pending membership create.
  /// Always enforces `role: 'technician'`, `status: 'pending'`, and null review fields.
  Map<String, dynamic> toCreatePendingMap({bool useServerTimestamp = false}) {
    return <String, dynamic>{
      'uid': uid,
      'orgId': orgId,
      'fullName': fullName.trim(),
      'staffId': staffId.trim().toUpperCase(),
      'email': email.trim().toLowerCase(),
      'role': MemberRole.technician.value,
      'status': MembershipStatus.pending.value,
      'requestedAt': useServerTimestamp
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(requestedAt),
      'reviewedAt': null,
      'reviewedByUid': null,
      'reviewedByName': null,
      'statusReason': null,
      'schemaVersion': schemaVersion,
    };
  }

  /// JSON-serializable map for local device caching.
  Map<String, dynamic> toCacheMap() {
    return <String, dynamic>{
      'uid': uid,
      'orgId': orgId,
      'fullName': fullName.trim(),
      'staffId': staffId.trim().toUpperCase(),
      'email': email.trim().toLowerCase(),
      'role': role.value,
      'status': status.value,
      'requestedAt': requestedAt.toIso8601String(),
      'reviewedAt': reviewedAt?.toIso8601String(),
      'reviewedByUid': reviewedByUid,
      'reviewedByName': reviewedByName,
      'statusReason': statusReason,
      if (deletionRequestedAt != null)
        'deletionRequestedAt': deletionRequestedAt!.toIso8601String(),
      if (deletionRequestReason != null)
        'deletionRequestReason': deletionRequestReason,
      if (peerAdminUid != null) 'peerAdminUid': peerAdminUid,
      if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
      if (deletedByUid != null) 'deletedByUid': deletedByUid,
      if (deletedByName != null) 'deletedByName': deletedByName,
      'schemaVersion': schemaVersion,
    };
  }

  OrgMember copyWith({
    String? uid,
    String? orgId,
    String? fullName,
    String? staffId,
    String? email,
    MemberRole? role,
    MembershipStatus? status,
    DateTime? requestedAt,
    DateTime? reviewedAt,
    String? reviewedByUid,
    String? reviewedByName,
    String? statusReason,
    bool clearStatusReason = false,
    DateTime? deletionRequestedAt,
    String? deletionRequestReason,
    String? peerAdminUid,
    bool clearDeletionRequest = false,
    DateTime? deletedAt,
    String? deletedByUid,
    String? deletedByName,
    int? schemaVersion,
  }) {
    return OrgMember(
      uid: uid ?? this.uid,
      orgId: orgId ?? this.orgId,
      fullName: fullName ?? this.fullName,
      staffId: staffId ?? this.staffId,
      email: email ?? this.email,
      role: role ?? this.role,
      status: status ?? this.status,
      requestedAt: requestedAt ?? this.requestedAt,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      reviewedByUid: reviewedByUid ?? this.reviewedByUid,
      reviewedByName: reviewedByName ?? this.reviewedByName,
      statusReason: clearStatusReason
          ? null
          : (statusReason ?? this.statusReason),
      deletionRequestedAt: clearDeletionRequest
          ? null
          : (deletionRequestedAt ?? this.deletionRequestedAt),
      deletionRequestReason: clearDeletionRequest
          ? null
          : (deletionRequestReason ?? this.deletionRequestReason),
      peerAdminUid: clearDeletionRequest
          ? null
          : (peerAdminUid ?? this.peerAdminUid),
      deletedAt: deletedAt ?? this.deletedAt,
      deletedByUid: deletedByUid ?? this.deletedByUid,
      deletedByName: deletedByName ?? this.deletedByName,
      schemaVersion: schemaVersion ?? this.schemaVersion,
    );
  }

  factory OrgMember.fromMap(
    Map<String, dynamic> map, {
    String? uid,
    String? orgId,
  }) {
    return OrgMember(
      uid: (map['uid'] as String?) ?? uid ?? '',
      orgId: (map['orgId'] as String?) ?? orgId ?? AppConfig.defaultOrgId,
      fullName: ((map['fullName'] as String?) ?? 'Facility Worker').trim(),
      staffId: ((map['staffId'] as String?) ?? 'UNASSIGNED')
          .trim()
          .toUpperCase(),
      email: ((map['email'] as String?) ?? '').trim().toLowerCase(),
      role: MemberRole.fromString(map['role'] as String?),
      status: MembershipStatus.fromString(map['status'] as String?),
      requestedAt: _parseTimestamp(map['requestedAt']) ?? DateTime.now(),
      reviewedAt: _parseTimestamp(map['reviewedAt']),
      reviewedByUid: map['reviewedByUid'] as String?,
      reviewedByName: map['reviewedByName'] as String?,
      statusReason: map['statusReason'] as String?,
      deletionRequestedAt: _parseTimestamp(map['deletionRequestedAt']),
      deletionRequestReason: map['deletionRequestReason'] as String?,
      peerAdminUid: map['peerAdminUid'] as String?,
      deletedAt: _parseTimestamp(map['deletedAt']),
      deletedByUid: map['deletedByUid'] as String?,
      deletedByName: map['deletedByName'] as String?,
      schemaVersion:
          (map['schemaVersion'] as num?)?.toInt() ?? AppConfig.schemaVersion,
    );
  }

  static DateTime? _parseTimestamp(dynamic raw) {
    if (raw == null) return null;
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }
}
