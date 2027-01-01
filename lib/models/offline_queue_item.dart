// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #4.
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/org_member.dart';

/// Operation type stored in the durable offline outbox.
enum OfflineMutationType {
  createEquipment('create_equipment', 'NEW ASSET'),
  logInspection('log_inspection', 'INSPECTION');

  const OfflineMutationType(this.value, this.badgeLabel);

  final String value;
  final String badgeLabel;

  static OfflineMutationType fromString(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'create_equipment' => OfflineMutationType.createEquipment,
      _ => OfflineMutationType.logInspection,
    };
  }
}

/// Sync lifecycle state of an [OfflineQueueItem].
enum OfflineSyncStatus {
  pending('pending', 'PENDING SYNC'),
  syncing('syncing', 'SYNCING'),
  conflict('conflict', 'CONFLICT'),
  failed('failed', 'FAILED');

  const OfflineSyncStatus(this.value, this.badgeLabel);

  final String value;
  final String badgeLabel;

  static OfflineSyncStatus fromString(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'syncing' => OfflineSyncStatus.syncing,
      'conflict' => OfflineSyncStatus.conflict,
      'failed' => OfflineSyncStatus.failed,
      _ => OfflineSyncStatus.pending,
    };
  }
}

/// Root cause when an offline mutation cannot auto-sync cleanly.
enum OfflineConflictReason {
  duplicateAssetId('duplicate_asset_id', 'Asset ID already exists'),
  concurrentUpdate('concurrent_update', 'Updated by teammate'),
  assetArchived('asset_archived', 'Asset was archived'),
  targetMissing('target_missing', 'Asset not found on server'),
  permissionDenied('permission_denied', 'Permission denied');

  const OfflineConflictReason(this.value, this.label);

  final String value;
  final String label;

  static OfflineConflictReason fromString(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'duplicate_asset_id' => OfflineConflictReason.duplicateAssetId,
      'asset_archived' => OfflineConflictReason.assetArchived,
      'target_missing' => OfflineConflictReason.targetMissing,
      'permission_denied' => OfflineConflictReason.permissionDenied,
      _ => OfflineConflictReason.concurrentUpdate,
    };
  }
}

/// Live server snapshot captured when a sync conflict is detected.
class OfflineConflictSnapshot {
  const OfflineConflictSnapshot({
    required this.reason,
    required this.detectedAt,
    this.serverEquipment,
    this.message,
  });

  final OfflineConflictReason reason;
  final DateTime detectedAt;
  final Equipment? serverEquipment;
  final String? message;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'reason': reason.value,
      'detectedAt': detectedAt.toIso8601String(),
      if (serverEquipment != null)
        'serverEquipment': serverEquipment!.toCacheMap(),
      if (message != null) 'message': message,
    };
  }

  factory OfflineConflictSnapshot.fromJson(Map<String, dynamic> json) {
    final rawEq = json['serverEquipment'];
    return OfflineConflictSnapshot(
      reason: OfflineConflictReason.fromString(json['reason'] as String?),
      detectedAt:
          DateTime.tryParse((json['detectedAt'] as String?) ?? '') ??
          DateTime.now(),
      serverEquipment: rawEq is Map
          ? Equipment.fromMap(Map<String, dynamic>.from(rawEq))
          : null,
      message: json['message'] as String?,
    );
  }
}

/// Persistent outbox entry representing one offline field mutation awaiting sync
/// or on-device conflict resolution.
class OfflineQueueItem {
  OfflineQueueItem({
    required this.queueId,
    required this.orgId,
    required this.uid,
    required this.type,
    required String assetId,
    required String equipmentName,
    required String roomLocation,
    required this.previousStatus,
    required this.newStatus,
    required String note,
    required this.actor,
    required this.recordedAt,
    this.baselineLastInspectedAt,
    this.status = OfflineSyncStatus.pending,
    this.conflict,
  }) : assetId = Equipment.normalizeAssetId(assetId),
       equipmentName = equipmentName.trim(),
       roomLocation = roomLocation.trim(),
       note = note.trim();

  final String queueId;
  final String orgId;
  final String uid;
  final OfflineMutationType type;
  final String assetId;
  final String equipmentName;
  final String roomLocation;
  final EquipmentStatus previousStatus;
  final EquipmentStatus newStatus;
  final String note;
  final ActorSnapshot actor;
  final DateTime recordedAt;

  /// Server `lastInspectedAt` timestamp observed before the offline inspection
  /// was recorded. Used to detect concurrent updates upon reconnect.
  final DateTime? baselineLastInspectedAt;

  final OfflineSyncStatus status;
  final OfflineConflictSnapshot? conflict;

  bool get isConflict => status == OfflineSyncStatus.conflict;
  bool get isPending => status == OfflineSyncStatus.pending;
  bool get isFailed => status == OfflineSyncStatus.failed;

  OfflineQueueItem copyWith({
    String? queueId,
    String? orgId,
    String? uid,
    OfflineMutationType? type,
    String? assetId,
    String? equipmentName,
    String? roomLocation,
    EquipmentStatus? previousStatus,
    EquipmentStatus? newStatus,
    String? note,
    ActorSnapshot? actor,
    DateTime? recordedAt,
    DateTime? baselineLastInspectedAt,
    bool clearBaseline = false,
    OfflineSyncStatus? status,
    OfflineConflictSnapshot? conflict,
    bool clearConflict = false,
  }) {
    return OfflineQueueItem(
      queueId: queueId ?? this.queueId,
      orgId: orgId ?? this.orgId,
      uid: uid ?? this.uid,
      type: type ?? this.type,
      assetId: assetId ?? this.assetId,
      equipmentName: equipmentName ?? this.equipmentName,
      roomLocation: roomLocation ?? this.roomLocation,
      previousStatus: previousStatus ?? this.previousStatus,
      newStatus: newStatus ?? this.newStatus,
      note: note ?? this.note,
      actor: actor ?? this.actor,
      recordedAt: recordedAt ?? this.recordedAt,
      baselineLastInspectedAt: clearBaseline
          ? null
          : (baselineLastInspectedAt ?? this.baselineLastInspectedAt),
      status: status ?? this.status,
      conflict: clearConflict ? null : (conflict ?? this.conflict),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'queueId': queueId,
      'orgId': orgId,
      'uid': uid,
      'type': type.value,
      'assetId': assetId,
      'equipmentName': equipmentName,
      'roomLocation': roomLocation,
      'previousStatus': previousStatus.label,
      'newStatus': newStatus.label,
      'note': note,
      'actor': actor.toMap(),
      'recordedAt': recordedAt.toIso8601String(),
      if (baselineLastInspectedAt != null)
        'baselineLastInspectedAt': baselineLastInspectedAt!.toIso8601String(),
      'status': status.value,
      if (conflict != null) 'conflict': conflict!.toJson(),
    };
  }

  factory OfflineQueueItem.fromJson(Map<String, dynamic> json) {
    final rawActor = json['actor'];
    final rawConflict = json['conflict'];
    final rawBaseline = json['baselineLastInspectedAt'] as String?;

    return OfflineQueueItem(
      queueId: (json['queueId'] as String?) ?? '',
      orgId: (json['orgId'] as String?) ?? '',
      uid: (json['uid'] as String?) ?? '',
      type: OfflineMutationType.fromString(json['type'] as String?),
      assetId: (json['assetId'] as String?) ?? '',
      equipmentName: (json['equipmentName'] as String?) ?? 'Facility Equipment',
      roomLocation: (json['roomLocation'] as String?) ?? 'Unassigned Bay',
      previousStatus: EquipmentStatus.fromString(
        json['previousStatus'] as String?,
      ),
      newStatus: EquipmentStatus.fromString(json['newStatus'] as String?),
      note: (json['note'] as String?) ?? '',
      actor: rawActor is Map
          ? ActorSnapshot.fromMap(Map<String, dynamic>.from(rawActor))
          : const ActorSnapshot(
              uid: '',
              fullName: 'Facility Technician',
              staffId: 'UNASSIGNED',
              role: MemberRole.technician,
            ),
      recordedAt:
          DateTime.tryParse((json['recordedAt'] as String?) ?? '') ??
          DateTime.now(),
      baselineLastInspectedAt: rawBaseline != null
          ? DateTime.tryParse(rawBaseline)
          : null,
      status: OfflineSyncStatus.fromString(json['status'] as String?),
      conflict: rawConflict is Map
          ? OfflineConflictSnapshot.fromJson(
              Map<String, dynamic>.from(rawConflict),
            )
          : null,
    );
  }
}
