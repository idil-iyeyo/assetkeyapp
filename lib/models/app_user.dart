// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:assetkeyapp/config/app_config.dart';

/// Private account profile stored at `users/{uid}`.
/// Strictly owner-readable; holds NO authorization authority fields (`role`/`status`).
class AppUser {
  const AppUser({
    required this.uid,
    required this.fullName,
    required this.staffId,
    required this.email,
    this.activeOrgId = AppConfig.defaultOrgId,
    this.orgIds = const <String>[AppConfig.defaultOrgId],
    this.schemaVersion = AppConfig.schemaVersion,
    required this.createdAt,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  final String uid;
  final String fullName;
  final String staffId;
  final String email;
  final String activeOrgId;
  final List<String> orgIds;
  final int schemaVersion;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Label used in display contexts showing name and staff ID.
  String get auditLabel =>
      staffId.trim().isNotEmpty ? '$fullName ($staffId)' : fullName;

  AppUser copyWith({
    String? uid,
    String? fullName,
    String? staffId,
    String? email,
    String? activeOrgId,
    List<String>? orgIds,
    int? schemaVersion,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return AppUser(
      uid: uid ?? this.uid,
      fullName: fullName ?? this.fullName,
      staffId: staffId ?? this.staffId,
      email: email ?? this.email,
      activeOrgId: activeOrgId ?? this.activeOrgId,
      orgIds: orgIds ?? this.orgIds,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap({bool useServerTimestamps = false}) {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedStaffId = staffId.trim().toUpperCase();
    final cleanOrgIds = orgIds.isEmpty
        ? <String>[activeOrgId]
        : List<String>.unmodifiable(orgIds);

    return <String, dynamic>{
      'uid': uid,
      'fullName': fullName.trim(),
      'staffId': normalizedStaffId,
      'email': normalizedEmail,
      'activeOrgId': activeOrgId,
      'orgIds': cleanOrgIds,
      'schemaVersion': schemaVersion,
      'createdAt': useServerTimestamps
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(createdAt),
      'updatedAt': useServerTimestamps
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(updatedAt),
    };
  }

  /// JSON-serializable map for local device caching.
  Map<String, dynamic> toCacheMap() {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedStaffId = staffId.trim().toUpperCase();
    final cleanOrgIds = orgIds.isEmpty
        ? <String>[activeOrgId]
        : List<String>.unmodifiable(orgIds);

    return <String, dynamic>{
      'uid': uid,
      'fullName': fullName.trim(),
      'staffId': normalizedStaffId,
      'email': normalizedEmail,
      'activeOrgId': activeOrgId,
      'orgIds': cleanOrgIds,
      'schemaVersion': schemaVersion,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory AppUser.fromMap(Map<String, dynamic> map, {String? uid}) {
    final activeOrg =
        (map['activeOrgId'] as String?)?.trim().isNotEmpty == true
        ? (map['activeOrgId'] as String).trim()
        : AppConfig.defaultOrgId;
    final rawOrgs = map['orgIds'];
    final parsedOrgs = rawOrgs is List
        ? rawOrgs.whereType<String>().where((e) => e.trim().isNotEmpty).toList()
        : <String>[activeOrg];
    final created = _parseTimestamp(map['createdAt']);

    return AppUser(
      uid: (map['uid'] as String?) ?? uid ?? '',
      fullName: ((map['fullName'] as String?) ?? 'Facility Technician').trim(),
      staffId: ((map['staffId'] as String?) ?? 'TECH-000').trim().toUpperCase(),
      email: ((map['email'] as String?) ?? '').trim().toLowerCase(),
      activeOrgId: activeOrg,
      orgIds: parsedOrgs.isEmpty ? <String>[activeOrg] : parsedOrgs,
      schemaVersion:
          (map['schemaVersion'] as num?)?.toInt() ?? AppConfig.schemaVersion,
      createdAt: created,
      updatedAt: map['updatedAt'] != null
          ? _parseTimestamp(map['updatedAt'])
          : created,
    );
  }

  static DateTime _parseTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw) ?? DateTime.now();
    return DateTime.now();
  }
}
