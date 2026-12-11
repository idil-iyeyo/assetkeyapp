import 'package:cloud_firestore/cloud_firestore.dart';

/// Authenticated facility technician profile stored at `users/{uid}`.
class AppUser {
  const AppUser({
    required this.uid,
    required this.fullName,
    required this.staffId,
    required this.email,
    this.role = 'technician',
    required this.createdAt,
  });

  final String uid;
  final String fullName;
  final String staffId;
  final String email;
  final String role;
  final DateTime createdAt;

  /// Label used in maintenance logs and equipment audit trails.
  String get auditLabel => staffId.trim().isNotEmpty
      ? '$fullName ($staffId)'
      : fullName;

  AppUser copyWith({
    String? uid,
    String? fullName,
    String? staffId,
    String? email,
    String? role,
    DateTime? createdAt,
  }) {
    return AppUser(
      uid: uid ?? this.uid,
      fullName: fullName ?? this.fullName,
      staffId: staffId ?? this.staffId,
      email: email ?? this.email,
      role: role ?? this.role,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'uid': uid,
      'fullName': fullName.trim(),
      'staffId': staffId.trim().toUpperCase(),
      'email': email.trim(),
      'role': role.trim().isEmpty ? 'technician' : role.trim(),
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory AppUser.fromMap(Map<String, dynamic> map, {String? uid}) {
    return AppUser(
      uid: (map['uid'] as String?) ?? uid ?? '',
      fullName: (map['fullName'] as String?) ?? 'Facility Technician',
      staffId: ((map['staffId'] as String?) ?? 'TECH-000').trim().toUpperCase(),
      email: (map['email'] as String?) ?? '',
      role: (map['role'] as String?) ?? 'technician',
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
