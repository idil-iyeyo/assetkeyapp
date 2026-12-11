import 'package:cloud_firestore/cloud_firestore.dart';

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

/// Facility equipment document stored at `equipment/{assetId}`.
class Equipment {
  Equipment({
    required String assetId,
    required String name,
    required String roomLocation,
    required this.status,
    required this.lastInspectedAt,
    required String updatedBy,
  }) : assetId = normalizeAssetId(assetId),
       name = name.trim(),
       roomLocation = roomLocation.trim(),
       updatedBy = updatedBy.trim();

  final String assetId;
  final String name;
  final String roomLocation;
  final EquipmentStatus status;
  final DateTime lastInspectedAt;
  final String updatedBy;

  static String normalizeAssetId(String raw) => raw.trim().toUpperCase();

  Equipment copyWith({
    String? assetId,
    String? name,
    String? roomLocation,
    EquipmentStatus? status,
    DateTime? lastInspectedAt,
    String? updatedBy,
  }) {
    return Equipment(
      assetId: assetId ?? this.assetId,
      name: name ?? this.name,
      roomLocation: roomLocation ?? this.roomLocation,
      status: status ?? this.status,
      lastInspectedAt: lastInspectedAt ?? this.lastInspectedAt,
      updatedBy: updatedBy ?? this.updatedBy,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'assetId': assetId,
      'name': name,
      'roomLocation': roomLocation,
      'status': status.label,
      'lastInspectedAt': Timestamp.fromDate(lastInspectedAt),
      'updatedBy': updatedBy,
    };
  }

  factory Equipment.fromMap(Map<String, dynamic> map, {String? docId}) {
    final rawAssetId = (map['assetId'] as String?) ?? docId ?? '';
    return Equipment(
      assetId: normalizeAssetId(rawAssetId),
      name: (map['name'] as String?) ?? 'Unnamed Equipment',
      roomLocation: (map['roomLocation'] as String?) ?? 'Unassigned Bay',
      status: EquipmentStatus.fromString(map['status'] as String?),
      lastInspectedAt: _parseTimestamp(map['lastInspectedAt']),
      updatedBy: (map['updatedBy'] as String?) ?? 'SYSTEM',
    );
  }

  static DateTime _parseTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }
}
