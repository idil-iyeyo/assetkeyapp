// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #6.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/org_member.dart';

/// Action classification for immutable maintenance audit entries.
enum MaintenanceActionType {
  commissioning('commissioning', 'COMMISSIONED'),
  inspection('inspection', 'INSPECTION'),
  metadataUpdate('metadata_update', 'UPDATED'),
  offlineNote('offline_note', 'OFFLINE NOTE'),
  deletionRequested('deletion_requested', 'DELETION REQUESTED'),
  deletionDenied('deletion_denied', 'DELETION DENIED'),
  deleted('deleted', 'DELETED');

  const MaintenanceActionType(this.value, this.badgeLabel);

  final String value;
  final String badgeLabel;

  static MaintenanceActionType fromString(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    return switch (normalized) {
      'commissioning' => MaintenanceActionType.commissioning,
      'metadata_update' => MaintenanceActionType.metadataUpdate,
      'offline_note' => MaintenanceActionType.offlineNote,
      'deletion_requested' => MaintenanceActionType.deletionRequested,
      'deletion_denied' => MaintenanceActionType.deletionDenied,
      'deleted' => MaintenanceActionType.deleted,
      _ => MaintenanceActionType.inspection,
    };
  }
}

/// Immutable, append-only audit entry stored at
/// `organizations/{orgId}/maintenance_logs/{logId}`.
class MaintenanceLog {
  MaintenanceLog({
    required this.logId,
    this.orgId = AppConfig.defaultOrgId,
    required String assetId,
    required String equipmentName,
    this.actionType = MaintenanceActionType.inspection,
    required this.previousStatus,
    required this.newStatus,
    required String note,
    required String performedByUid,
    required String performedByName,
    required String performedByStaffId,
    required this.performedByRole,
    required this.createdAt,
    this.offlineRecordedAt,
    this.isPendingSync = false,
    this.hasSyncConflict = false,
    this.schemaVersion = AppConfig.schemaVersion,
  }) : assetId = Equipment.normalizeAssetId(assetId),
       equipmentName = equipmentName.trim(),
       note = note.trim(),
       performedByUid = performedByUid.trim(),
       performedByName = performedByName.trim(),
       performedByStaffId = performedByStaffId.trim().toUpperCase();

  final String logId;
  final String orgId;
  final String assetId;
  final String equipmentName;
  final MaintenanceActionType actionType;
  final EquipmentStatus previousStatus;
  final EquipmentStatus newStatus;
  final String note;
  final String performedByUid;
  final String performedByName;
  final String performedByStaffId;
  final MemberRole performedByRole;
  final DateTime createdAt;
  final DateTime? offlineRecordedAt;

  /// Transient local UI state (never serialized to Cloud Firestore).
  final bool isPendingSync;

  /// Transient local UI state (never serialized to Cloud Firestore).
  final bool hasSyncConflict;

  final int schemaVersion;

  DateTime get effectiveRecordedAt => offlineRecordedAt ?? createdAt;

  bool get wasRecordedOffline => offlineRecordedAt != null || isPendingSync;

  ActorSnapshot get performedBy => ActorSnapshot(
    uid: performedByUid,
    fullName: performedByName,
    staffId: performedByStaffId,
    role: performedByRole,
  );

  /// Display attribution matching `Full Name · STAFF-ID`.
  String get technicianName => performedBy.displayLabel;

  String get transitionLabel => '${previousStatus.label} -> ${newStatus.label}';

  MaintenanceLog copyWith({
    String? logId,
    String? orgId,
    String? assetId,
    String? equipmentName,
    MaintenanceActionType? actionType,
    EquipmentStatus? previousStatus,
    EquipmentStatus? newStatus,
    String? note,
    String? performedByUid,
    String? performedByName,
    String? performedByStaffId,
    MemberRole? performedByRole,
    DateTime? createdAt,
    DateTime? offlineRecordedAt,
    bool clearOfflineRecordedAt = false,
    bool? isPendingSync,
    bool? hasSyncConflict,
    int? schemaVersion,
  }) {
    return MaintenanceLog(
      logId: logId ?? this.logId,
      orgId: orgId ?? this.orgId,
      assetId: assetId ?? this.assetId,
      equipmentName: equipmentName ?? this.equipmentName,
      actionType: actionType ?? this.actionType,
      previousStatus: previousStatus ?? this.previousStatus,
      newStatus: newStatus ?? this.newStatus,
      note: note ?? this.note,
      performedByUid: performedByUid ?? this.performedByUid,
      performedByName: performedByName ?? this.performedByName,
      performedByStaffId: performedByStaffId ?? this.performedByStaffId,
      performedByRole: performedByRole ?? this.performedByRole,
      createdAt: createdAt ?? this.createdAt,
      offlineRecordedAt: clearOfflineRecordedAt
          ? null
          : (offlineRecordedAt ?? this.offlineRecordedAt),
      isPendingSync: isPendingSync ?? this.isPendingSync,
      hasSyncConflict: hasSyncConflict ?? this.hasSyncConflict,
      schemaVersion: schemaVersion ?? this.schemaVersion,
    );
  }

  Map<String, dynamic> toMap({bool useServerTimestamp = false}) {
    final map = <String, dynamic>{
      'logId': logId,
      'orgId': orgId,
      'assetId': assetId,
      'equipmentName': equipmentName,
      'actionType': actionType.value,
      'previousStatus': previousStatus.label,
      'newStatus': newStatus.label,
      'note': note,
      'performedByUid': performedByUid,
      'performedByName': performedByName,
      'performedByStaffId': performedByStaffId,
      'performedByRole': performedByRole.value,
      'createdAt': useServerTimestamp
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(createdAt),
      'schemaVersion': schemaVersion,
    };
    if (offlineRecordedAt != null) {
      map['offlineRecordedAt'] = Timestamp.fromDate(offlineRecordedAt!);
    }
    return map;
  }

  /// JSON-serializable map for local device caching (excludes transient UI flags).
  Map<String, dynamic> toCacheMap() {
    final map = <String, dynamic>{
      'logId': logId,
      'orgId': orgId,
      'assetId': assetId,
      'equipmentName': equipmentName,
      'actionType': actionType.value,
      'previousStatus': previousStatus.label,
      'newStatus': newStatus.label,
      'note': note,
      'performedByUid': performedByUid,
      'performedByName': performedByName,
      'performedByStaffId': performedByStaffId,
      'performedByRole': performedByRole.value,
      'createdAt': createdAt.toIso8601String(),
      'schemaVersion': schemaVersion,
    };
    if (offlineRecordedAt != null) {
      map['offlineRecordedAt'] = offlineRecordedAt!.toIso8601String();
    }
    return map;
  }

  factory MaintenanceLog.fromMap(
    Map<String, dynamic> map, {
    String? docId,
    String? orgId,
  }) {
    final legacyTech = (map['technicianName'] as String?)?.trim() ?? '';
    final resolvedStaffId =
        (map['performedByStaffId'] as String?)?.trim().isNotEmpty == true
        ? (map['performedByStaffId'] as String).trim()
        : (legacyTech.isNotEmpty ? legacyTech : 'SYSTEM');
    final resolvedName =
        (map['performedByName'] as String?)?.trim().isNotEmpty == true
        ? (map['performedByName'] as String).trim()
        : (legacyTech.isNotEmpty ? legacyTech : 'System');

    return MaintenanceLog(
      logId: (map['logId'] as String?) ?? docId ?? '',
      orgId: (map['orgId'] as String?) ?? orgId ?? AppConfig.defaultOrgId,
      assetId: (map['assetId'] as String?) ?? '',
      equipmentName: (map['equipmentName'] as String?) ?? 'Facility Equipment',
      actionType: MaintenanceActionType.fromString(
        map['actionType'] as String?,
      ),
      previousStatus: EquipmentStatus.fromString(
        map['previousStatus'] as String?,
      ),
      newStatus: EquipmentStatus.fromString(map['newStatus'] as String?),
      note: (map['note'] as String?) ?? '',
      performedByUid: (map['performedByUid'] as String?) ?? '',
      performedByName: resolvedName,
      performedByStaffId: resolvedStaffId,
      performedByRole: MemberRole.fromString(map['performedByRole'] as String?),
      createdAt: _parseTimestamp(map['createdAt']),
      offlineRecordedAt: map['offlineRecordedAt'] != null
          ? _parseTimestamp(map['offlineRecordedAt'])
          : null,
      schemaVersion:
          (map['schemaVersion'] as num?)?.toInt() ?? AppConfig.schemaVersion,
    );
  }

  static DateTime _parseTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }
}
