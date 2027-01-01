// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #4, #6, #9, #11.
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/models/offline_queue_item.dart';
import 'package:assetkeyapp/models/org_member.dart';

/// Persistent local cache and durable outbox storage backed by
/// [SharedPreferences] (or an in-memory map for isolated tests).
class LocalCacheStore {
  LocalCacheStore._({SharedPreferences? prefs})
    : _prefs = prefs, // ignore: prefer_initializing_formals
      _memory = <String, String>{};

  factory LocalCacheStore.fromPreferences(SharedPreferences prefs) =>
      LocalCacheStore._(prefs: prefs);

  factory LocalCacheStore.inMemory() => LocalCacheStore._();

  final SharedPreferences? _prefs;
  final Map<String, String> _memory;

  static const String _themeModeKey = 'ak_v1_theme_mode';

  String _userKey(String uid) => 'ak_v1_user_$uid';
  String _memberKey(String orgId, String uid) => 'ak_v1_member_${orgId}_$uid';
  String _equipmentKey(String orgId) => 'ak_v1_equipment_$orgId';
  String _equipmentSyncedAtKey(String orgId) => 'ak_v1_equipment_sync_$orgId';
  String _logsKey(String orgId) => 'ak_v1_logs_$orgId';
  String _outboxKey(String orgId, String uid) => 'ak_v1_outbox_${orgId}_$uid';

  String? _readRaw(String key) {
    final prefs = _prefs;
    if (prefs != null) {
      return prefs.getString(key);
    }
    return _memory[key];
  }

  Future<void> _writeRaw(String key, String value) async {
    final prefs = _prefs;
    if (prefs != null) {
      await prefs.setString(key, value);
      return;
    }
    _memory[key] = value;
  }

  Future<void> _removeRaw(String key) async {
    final prefs = _prefs;
    if (prefs != null) {
      await prefs.remove(key);
      return;
    }
    _memory.remove(key);
  }

  // ---------------------------------------------------------------------------
  // Private User Profile (`users/{uid}`)
  // ---------------------------------------------------------------------------

  Future<void> saveUserProfile(AppUser user) async {
    if (user.uid.trim().isEmpty) return;
    await _writeRaw(_userKey(user.uid), jsonEncode(user.toCacheMap()));
  }

  AppUser? readUserProfile(String uid) {
    final raw = _readRaw(_userKey(uid));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return AppUser.fromMap(Map<String, dynamic>.from(decoded), uid: uid);
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Organization Member Snapshot (`organizations/{orgId}/members/{uid}`)
  // ---------------------------------------------------------------------------

  Future<void> saveOrgMember(OrgMember member) async {
    if (member.orgId.trim().isEmpty || member.uid.trim().isEmpty) return;
    await _writeRaw(
      _memberKey(member.orgId, member.uid),
      jsonEncode(member.toCacheMap()),
    );
  }

  OrgMember? readOrgMember(String orgId, String uid) {
    final raw = _readRaw(_memberKey(orgId, uid));
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return OrgMember.fromMap(
        Map<String, dynamic>.from(decoded),
        uid: uid,
        orgId: orgId,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clearOrgMember(String orgId, String uid) async {
    if (orgId.trim().isEmpty || uid.trim().isEmpty) return;
    await _removeRaw(_memberKey(orgId, uid));
  }

  // ---------------------------------------------------------------------------
  // Full Equipment Inventory Cache
  // ---------------------------------------------------------------------------

  Future<void> saveEquipmentSnapshot(
    String orgId,
    List<Equipment> items,
    DateTime syncedAt,
  ) async {
    final encoded = jsonEncode(
      items
          .where((item) => !item.isPendingSync)
          .map((item) => item.toCacheMap())
          .toList(),
    );
    await _writeRaw(_equipmentKey(orgId), encoded);
    await _writeRaw(_equipmentSyncedAtKey(orgId), syncedAt.toIso8601String());
  }

  ({List<Equipment> items, DateTime? lastSyncedAt}) readEquipmentSnapshot(
    String orgId,
  ) {
    final syncedRaw = _readRaw(_equipmentSyncedAtKey(orgId));
    final lastSyncedAt = syncedRaw != null ? DateTime.tryParse(syncedRaw) : null;
    final raw = _readRaw(_equipmentKey(orgId));
    if (raw == null || raw.isEmpty) {
      return (items: <Equipment>[], lastSyncedAt: lastSyncedAt);
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return (items: <Equipment>[], lastSyncedAt: lastSyncedAt);
      }
      final items = <Equipment>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        items.add(
          Equipment.fromMap(
            Map<String, dynamic>.from(entry),
            orgId: orgId,
          ),
        );
      }
      items.sort((a, b) => a.assetId.compareTo(b.assetId));
      return (items: items, lastSyncedAt: lastSyncedAt);
    } catch (_) {
      return (items: <Equipment>[], lastSyncedAt: lastSyncedAt);
    }
  }

  // ---------------------------------------------------------------------------
  // Smart Incremental Maintenance Log Cache (deduped, capped at maxCachedLogsPerOrg)
  // ---------------------------------------------------------------------------

  Future<List<MaintenanceLog>> mergeMaintenanceLogs(
    String orgId,
    List<MaintenanceLog> incoming,
  ) async {
    final existing = readMaintenanceLogs(orgId).logs;
    final byId = <String, MaintenanceLog>{};

    for (final log in existing) {
      if (log.logId.isEmpty || log.isPendingSync) continue;
      byId[log.logId] = log;
    }
    for (final log in incoming) {
      if (log.logId.isEmpty || log.isPendingSync) continue;
      byId[log.logId] = log;
    }

    final merged = byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final capped = merged.length > AppConfig.maxCachedLogsPerOrg
        ? merged.sublist(0, AppConfig.maxCachedLogsPerOrg)
        : merged;

    await _writeRaw(
      _logsKey(orgId),
      jsonEncode(capped.map((l) => l.toCacheMap()).toList()),
    );
    return capped;
  }

  /// Replaces the authoritative latest log window while preserving older
  /// cached entries outside a full page. Evicts any previously cached ghost
  /// logs (e.g. rolled-back optimistic writes) inside the server window.
  Future<List<MaintenanceLog>> replaceMaintenanceLogsWindow(
    String orgId,
    List<MaintenanceLog> authoritativeLatest, {
    int windowLimit = AppConfig.initialCachedLogsLimit,
  }) async {
    final existing = readMaintenanceLogs(orgId).logs;
    final cleanIncoming = authoritativeLatest
        .where((l) => l.logId.isNotEmpty && !l.isPendingSync)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (cleanIncoming.isEmpty) {
      return existing;
    }

    final List<MaintenanceLog> reconciled;
    if (cleanIncoming.length < windowLimit) {
      reconciled = cleanIncoming;
    } else {
      final oldestInWindow = cleanIncoming.last.createdAt;
      final byId = <String, MaintenanceLog>{};
      for (final log in existing) {
        if (log.logId.isEmpty || log.isPendingSync) continue;
        if (log.createdAt.isBefore(oldestInWindow)) {
          byId[log.logId] = log;
        }
      }
      for (final log in cleanIncoming) {
        byId[log.logId] = log;
      }
      reconciled = byId.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }

    final capped = reconciled.length > AppConfig.maxCachedLogsPerOrg
        ? reconciled.sublist(0, AppConfig.maxCachedLogsPerOrg)
        : reconciled;

    await _writeRaw(
      _logsKey(orgId),
      jsonEncode(capped.map((l) => l.toCacheMap()).toList()),
    );
    return capped;
  }

  ({List<MaintenanceLog> logs, DateTime? latestLogAt}) readMaintenanceLogs(
    String orgId,
  ) {
    final raw = _readRaw(_logsKey(orgId));
    if (raw == null || raw.isEmpty) {
      return (logs: <MaintenanceLog>[], latestLogAt: null);
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return (logs: <MaintenanceLog>[], latestLogAt: null);
      }
      final logs = <MaintenanceLog>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        logs.add(
          MaintenanceLog.fromMap(
            Map<String, dynamic>.from(entry),
            orgId: orgId,
          ),
        );
      }
      logs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return (
        logs: logs,
        latestLogAt: logs.isNotEmpty ? logs.first.createdAt : null,
      );
    } catch (_) {
      return (logs: <MaintenanceLog>[], latestLogAt: null);
    }
  }

  // ---------------------------------------------------------------------------
  // Durable Offline Mutation Outbox (`orgId` + `uid` scoped)
  // ---------------------------------------------------------------------------

  List<OfflineQueueItem> readOutbox(String orgId, String uid) {
    if (orgId.trim().isEmpty || uid.trim().isEmpty) return <OfflineQueueItem>[];
    final raw = _readRaw(_outboxKey(orgId, uid));
    if (raw == null || raw.isEmpty) return <OfflineQueueItem>[];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <OfflineQueueItem>[];
      final items = <OfflineQueueItem>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        items.add(OfflineQueueItem.fromJson(Map<String, dynamic>.from(entry)));
      }
      items.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
      return items;
    } catch (_) {
      return <OfflineQueueItem>[];
    }
  }

  Future<void> saveOutbox(
    String orgId,
    String uid,
    List<OfflineQueueItem> items,
  ) async {
    if (orgId.trim().isEmpty || uid.trim().isEmpty) return;
    if (items.isEmpty) {
      await _removeRaw(_outboxKey(orgId, uid));
      return;
    }
    final sorted = List<OfflineQueueItem>.from(items)
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    await _writeRaw(
      _outboxKey(orgId, uid),
      jsonEncode(sorted.map((item) => item.toJson()).toList()),
    );
  }

  // ---------------------------------------------------------------------------
  // Theme Preference (persisted per device across sign-outs)
  // ---------------------------------------------------------------------------

  ThemeMode readThemeMode() {
    final raw = _readRaw(_themeModeKey)?.trim().toLowerCase();
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _writeRaw(_themeModeKey, value);
  }

  // ---------------------------------------------------------------------------
  // Shared-Device Session & Operational Cache Cleanup
  // ---------------------------------------------------------------------------

  /// Removes cached PII and org operational snapshots on sign-out or lockout
  /// while preserving unsynced offline outbox entries and theme preference.
  Future<void> clearSessionCaches({
    required String uid,
    required String orgId,
  }) async {
    if (uid.trim().isNotEmpty) {
      await _removeRaw(_userKey(uid));
      if (orgId.trim().isNotEmpty) {
        await _removeRaw(_memberKey(orgId, uid));
      }
    }
    if (orgId.trim().isNotEmpty) {
      await clearOrgOperationalCaches(orgId);
    }
  }

  /// Removes cached equipment inventory and maintenance logs for [orgId].
  Future<void> clearOrgOperationalCaches(String orgId) async {
    if (orgId.trim().isEmpty) return;
    await _removeRaw(_equipmentKey(orgId));
    await _removeRaw(_equipmentSyncedAtKey(orgId));
    await _removeRaw(_logsKey(orgId));
  }
}
