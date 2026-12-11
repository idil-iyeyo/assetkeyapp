import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:assetkeyapp/models/equipment.dart';

/// Immutable inspection log stored at `equipment/{assetId}/maintenance_logs/{logId}`.
class MaintenanceLog {
  MaintenanceLog({
    required this.logId,
    required this.previousStatus,
    required this.newStatus,
    required String note,
    required String technicianName,
    required this.createdAt,
  }) : note = note.trim(),
       technicianName = technicianName.trim();

  final String logId;
  final EquipmentStatus previousStatus;
  final EquipmentStatus newStatus;
  final String note;
  final String technicianName;
  final DateTime createdAt;

  String get transitionLabel => '${previousStatus.label} -> ${newStatus.label}';

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'logId': logId,
      'previousStatus': previousStatus.label,
      'newStatus': newStatus.label,
      'note': note,
      'technicianName': technicianName,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory MaintenanceLog.fromMap(Map<String, dynamic> map, {String? docId}) {
    return MaintenanceLog(
      logId: (map['logId'] as String?) ?? docId ?? '',
      previousStatus: EquipmentStatus.fromString(
        map['previousStatus'] as String?,
      ),
      newStatus: EquipmentStatus.fromString(map['newStatus'] as String?),
      note: (map['note'] as String?) ?? '',
      technicianName: (map['technicianName'] as String?) ?? 'SYSTEM',
      createdAt: _parseTimestamp(map['createdAt']),
    );
  }

  static DateTime _parseTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }
}
