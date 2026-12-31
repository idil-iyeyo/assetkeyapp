import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/org_member.dart';

/// Operational status enum mapped strictly to Firestore string values.
enum EquipmentStatus {
  working('Working'),
  needsService('Needs Service'),
  broken('Broken');

  const EquipmentStatus(this.label);

  final String label;

  /// Descriptive maintenance notes are mandatory for degraded or faulted equipment.
  bool get requiresNote =>
      this == EquipmentStatus.needsService || this == EquipmentStatus.broken;

  /// Alert-level states surfaced on the Dashboard Recent Alerts feed.
  bool get isAlert =>
      this == EquipmentStatus.broken || this == EquipmentStatus.needsService;

  static EquipmentStatus fromString(String? value) {
    final normalized = value?.trim().toLowerCase() ?? '';
    return switch (normalized) {
      'working' => EquipmentStatus.working,
      'needs service' || 'needs_service' => EquipmentStatus.needsService,
      'broken' => EquipmentStatus.broken,
      _ => EquipmentStatus.working,
    };
  }
}

/// Tenant-scoped facility equipment document stored at
/// `organizations/{orgId}/equipment/{assetId}`.
class Equipment {
  Equipment({
    required String assetId,
    this.orgId = AppConfig.defaultOrgId,
    required String name,
    required String roomLocation,
    required this.status,
    required this.lastInspectedAt,
    required String updatedByUid,
    required String updatedByName,
    required String updatedByStaffId,
    required this.updatedByRole,
    DateTime? createdAt,
    String? createdByUid,
    this.isArchived = false,
    this.isPendingSync = false,
    this.hasSyncConflict = false,
    this.schemaVersion = AppConfig.schemaVersion,
  }) : assetId = normalizeAssetId(assetId),
       name = name.trim(),
       roomLocation = roomLocation.trim(),
       updatedByUid = updatedByUid.trim(),
       updatedByName = updatedByName.trim(),
       updatedByStaffId = updatedByStaffId.trim().toUpperCase(),
       createdAt = createdAt ?? lastInspectedAt,
       createdByUid = (createdByUid ?? updatedByUid).trim();

  final String assetId;
  final String orgId;
  final String name;
  final String roomLocation;
  final EquipmentStatus status;
  final DateTime lastInspectedAt;
  final String updatedByUid;
  final String updatedByName;
  final String updatedByStaffId;
  final MemberRole updatedByRole;
  final DateTime createdAt;
  final String createdByUid;
  final bool isArchived;

  /// Transient local UI flag indicating queued offline changes (not stored in Firestore).
  final bool isPendingSync;

  /// Transient local UI flag indicating an unresolved sync conflict (not stored in Firestore).
  final bool hasSyncConflict;

  final int schemaVersion;

  static String normalizeAssetId(String raw) => raw.trim().toUpperCase();

  /// Verified actor snapshot of the worker who last updated this asset.
  ActorSnapshot get lastUpdatedBy => ActorSnapshot(
    uid: updatedByUid,
    fullName: updatedByName,
    staffId: updatedByStaffId,
    role: updatedByRole,
  );

  /// Human-readable audit label (e.g., `Ali Rahman · TECH-104`).
  String get updatedBy => lastUpdatedBy.displayLabel;

  /// Compact audit label (e.g., `Ali Rahman (TECH-104)`).
  String get updatedByCompact => lastUpdatedBy.compactLabel;

  Equipment copyWith({
    String? assetId,
    String? orgId,
    String? name,
    String? roomLocation,
    EquipmentStatus? status,
    DateTime? lastInspectedAt,
    String? updatedByUid,
    String? updatedByName,
    String? updatedByStaffId,
    MemberRole? updatedByRole,
    DateTime? createdAt,
    String? createdByUid,
    bool? isArchived,
    bool? isPendingSync,
    bool? hasSyncConflict,
    int? schemaVersion,
  }) {
    return Equipment(
      assetId: assetId ?? this.assetId,
      orgId: orgId ?? this.orgId,
      name: name ?? this.name,
      roomLocation: roomLocation ?? this.roomLocation,
      status: status ?? this.status,
      lastInspectedAt: lastInspectedAt ?? this.lastInspectedAt,
      updatedByUid: updatedByUid ?? this.updatedByUid,
      updatedByName: updatedByName ?? this.updatedByName,
      updatedByStaffId: updatedByStaffId ?? this.updatedByStaffId,
      updatedByRole: updatedByRole ?? this.updatedByRole,
      createdAt: createdAt ?? this.createdAt,
      createdByUid: createdByUid ?? this.createdByUid,
      isArchived: isArchived ?? this.isArchived,
      isPendingSync: isPendingSync ?? this.isPendingSync,
      hasSyncConflict: hasSyncConflict ?? this.hasSyncConflict,
      schemaVersion: schemaVersion ?? this.schemaVersion,
    );
  }

  /// JSON-serializable map for local device caching (excludes transient UI flags).
  Map<String, dynamic> toCacheMap() {
    return <String, dynamic>{
      'assetId': assetId,
      'orgId': orgId,
      'name': name,
      'roomLocation': roomLocation,
      'status': status.label,
      'lastInspectedAt': lastInspectedAt.toIso8601String(),
      'updatedByUid': updatedByUid,
      'updatedByName': updatedByName,
      'updatedByStaffId': updatedByStaffId,
      'updatedByRole': updatedByRole.value,
      'createdAt': createdAt.toIso8601String(),
      'createdByUid': createdByUid,
      'isArchived': isArchived,
      'schemaVersion': schemaVersion,
    };
  }

  Map<String, dynamic> toMap({bool useServerTimestamps = false}) {
    return <String, dynamic>{
      'assetId': assetId,
      'orgId': orgId,
      'name': name,
      'roomLocation': roomLocation,
      'status': status.label,
      'lastInspectedAt': useServerTimestamps
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(lastInspectedAt),
      'updatedByUid': updatedByUid,
      'updatedByName': updatedByName,
      'updatedByStaffId': updatedByStaffId,
      'updatedByRole': updatedByRole.value,
      'createdAt': useServerTimestamps
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(createdAt),
      'createdByUid': createdByUid,
      'isArchived': isArchived,
      'schemaVersion': schemaVersion,
    };
  }

  factory Equipment.fromMap(
    Map<String, dynamic> map, {
    String? docId,
    String? orgId,
  }) {
    final rawAssetId = (map['assetId'] as String?) ?? docId ?? '';
    final legacyUpdatedBy = (map['updatedBy'] as String?)?.trim() ?? '';
    final resolvedStaffId =
        (map['updatedByStaffId'] as String?)?.trim().isNotEmpty == true
        ? (map['updatedByStaffId'] as String).trim()
        : (legacyUpdatedBy.isNotEmpty ? legacyUpdatedBy : 'SYSTEM');
    final resolvedName =
        (map['updatedByName'] as String?)?.trim().isNotEmpty == true
        ? (map['updatedByName'] as String).trim()
        : (legacyUpdatedBy.isNotEmpty ? legacyUpdatedBy : 'System');
    final inspectedAt = _parseTimestamp(map['lastInspectedAt']);

    return Equipment(
      assetId: normalizeAssetId(rawAssetId),
      orgId: (map['orgId'] as String?) ?? orgId ?? AppConfig.defaultOrgId,
      name: (map['name'] as String?) ?? 'Unnamed Equipment',
      roomLocation: (map['roomLocation'] as String?) ?? 'Unassigned Bay',
      status: EquipmentStatus.fromString(map['status'] as String?),
      lastInspectedAt: inspectedAt,
      updatedByUid: (map['updatedByUid'] as String?) ?? '',
      updatedByName: resolvedName,
      updatedByStaffId: resolvedStaffId,
      updatedByRole: MemberRole.fromString(map['updatedByRole'] as String?),
      createdAt: map['createdAt'] != null
          ? _parseTimestamp(map['createdAt'])
          : inspectedAt,
      createdByUid:
          (map['createdByUid'] as String?) ??
          (map['updatedByUid'] as String?) ??
          '',
      isArchived: (map['isArchived'] as bool?) ?? false,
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
