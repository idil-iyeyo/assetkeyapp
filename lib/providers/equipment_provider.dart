// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #6, #9, #11.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/models/offline_queue_item.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/services/connectivity_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';
import 'package:assetkeyapp/services/local_cache_store.dart';
import 'package:assetkeyapp/services/offline_sync_service.dart';

/// Live tenant-scoped facility inventory, KPI counters, alerts, Facility
/// Activity Feed, search/filter, optimistic offline overlays, and atomic
/// maintenance logging state.
class EquipmentProvider extends ChangeNotifier {
  EquipmentProvider({
    required FirestoreService firestoreService,
    String initialOrgId = AppConfig.defaultOrgId,
    LocalCacheStore? localCacheStore,
    ConnectivityService? connectivityService,
    OfflineSyncService? offlineSyncService,
  }) : _firestoreService = firestoreService, // ignore: prefer_initializing_formals
       _activeOrgId = initialOrgId, // ignore: prefer_initializing_formals
       _localCacheStore = localCacheStore ?? LocalCacheStore.inMemory(),
       _connectivityService =
           connectivityService ?? ConnectivityService.staticOnline(),
       _offlineSyncService = offlineSyncService { // ignore: prefer_initializing_formals
    _attachConnectivityListener();
    _attachSyncListener();
  }

  final FirestoreService _firestoreService;
  LocalCacheStore _localCacheStore;
  ConnectivityService _connectivityService;
  OfflineSyncService? _offlineSyncService;

  StreamSubscription<List<Equipment>>? _equipmentSubscription;
  StreamSubscription<List<MaintenanceLog>>? _activitySubscription;
  StreamSubscription<bool>? _connectivitySubscription;
  String _activeOrgId;
  bool _isSubscribed = false;

  String get activeOrgId => _activeOrgId;
  bool get isOnline => _connectivityService.isOnline;

  DateTime? _lastSyncedAt;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  List<Equipment> _baseEquipment = <Equipment>[];
  List<MaintenanceLog> _baseActivityLogs = <MaintenanceLog>[];

  // Memoized derived state & dirty flags to avoid 12x merges/sorts per rebuild.
  bool _inventoryDirty = true;
  bool _directoryFilterDirty = true;
  bool _activityDirty = true;
  bool _activityFilterDirty = true;

  List<Equipment> _cachedMergedEquipment = const <Equipment>[];
  List<Equipment> _cachedActiveEquipment = const <Equipment>[];
  List<Equipment> _cachedArchivedEquipment = const <Equipment>[];
  List<Equipment> _cachedPendingDeletionEquipment = const <Equipment>[];
  List<Equipment> _cachedRecentAlerts = const <Equipment>[];
  List<Equipment> _cachedFilteredEquipment = const <Equipment>[];
  int _cachedWorkingCount = 0;
  int _cachedNeedsServiceCount = 0;
  int _cachedBrokenCount = 0;

  List<MaintenanceLog> _cachedMergedActivityLogs = const <MaintenanceLog>[];
  List<MaintenanceLog> _cachedRecentActivityPreview = const <MaintenanceLog>[];
  List<ActorSnapshot> _cachedDistinctTechnicians = const <ActorSnapshot>[];
  List<MaintenanceLog> _cachedFilteredActivityLogs = const <MaintenanceLog>[];

  // Debounced background cache persistence timers.
  Timer? _equipmentCacheTimer;
  Timer? _logsCacheTimer;
  List<Equipment>? _pendingEquipmentCacheItems;
  DateTime? _pendingEquipmentCacheSyncedAt;
  String? _pendingEquipmentCacheOrgId;
  final List<MaintenanceLog> _pendingLogsCacheBuffer = <MaintenanceLog>[];
  List<MaintenanceLog>? _pendingLogsReplaceSnapshot;
  String? _pendingLogsCacheOrgId;

  void _invalidateInventory({bool includeActivity = false}) {
    _inventoryDirty = true;
    _directoryFilterDirty = true;
    if (includeActivity) {
      _activityDirty = true;
      _activityFilterDirty = true;
    }
  }

  void _ensureInventoryCache() {
    if (!_inventoryDirty) return;
    _inventoryDirty = false;
    final merged = _computeMergedEquipment();
    _cachedMergedEquipment = List<Equipment>.unmodifiable(merged);

    final active = <Equipment>[];
    final archived = <Equipment>[];
    final pendingDeletion = <Equipment>[];
    final alerts = <Equipment>[];
    var working = 0;
    var needsService = 0;
    var broken = 0;

    for (final item in merged) {
      if (item.hasPendingDeletionRequest) {
        pendingDeletion.add(item);
      }
      if (item.isArchived) {
        archived.add(item);
      } else {
        active.add(item);
        switch (item.status) {
          case EquipmentStatus.working:
            working++;
          case EquipmentStatus.needsService:
            needsService++;
            alerts.add(item);
          case EquipmentStatus.broken:
            broken++;
            alerts.add(item);
        }
      }
    }

    alerts.sort((a, b) {
      if (a.status != b.status) {
        if (a.status == EquipmentStatus.broken) return -1;
        if (b.status == EquipmentStatus.broken) return 1;
      }
      return b.lastInspectedAt.compareTo(a.lastInspectedAt);
    });

    _cachedActiveEquipment = List<Equipment>.unmodifiable(active);
    _cachedArchivedEquipment = List<Equipment>.unmodifiable(archived);
    _cachedPendingDeletionEquipment = List<Equipment>.unmodifiable(
      pendingDeletion,
    );
    _cachedRecentAlerts = List<Equipment>.unmodifiable(alerts);
    _cachedWorkingCount = working;
    _cachedNeedsServiceCount = needsService;
    _cachedBrokenCount = broken;
    _directoryFilterDirty = true;
  }

  void _ensureDirectoryFilterCache() {
    _ensureInventoryCache();
    if (!_directoryFilterDirty) return;
    _directoryFilterDirty = false;

    final query = _searchQuery.trim().toLowerCase();
    final source = _showArchived
        ? _cachedArchivedEquipment
        : _cachedActiveEquipment;
    final filtered = source.where((item) {
      if (!_showArchived &&
          _statusFilter != null &&
          item.status != _statusFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      return item.assetId.toLowerCase().contains(query) ||
          item.name.toLowerCase().contains(query) ||
          item.roomLocation.toLowerCase().contains(query) ||
          item.updatedByName.toLowerCase().contains(query) ||
          item.updatedByStaffId.toLowerCase().contains(query);
    }).toList();
    _cachedFilteredEquipment = List<Equipment>.unmodifiable(filtered);
  }

  void _ensureActivityCache() {
    if (!_activityDirty) return;
    _activityDirty = false;
    final merged = _computeMergedActivityLogs();
    _cachedMergedActivityLogs = List<MaintenanceLog>.unmodifiable(merged);
    _cachedRecentActivityPreview = merged.length > 5
        ? List<MaintenanceLog>.unmodifiable(merged.sublist(0, 5))
        : _cachedMergedActivityLogs;

    final seen = <String, ActorSnapshot>{};
    for (final log in merged) {
      final key = log.performedByUid.isNotEmpty
          ? log.performedByUid
          : log.performedByStaffId;
      seen.putIfAbsent(key, () => log.performedBy);
    }
    final techList = seen.values.toList()
      ..sort((a, b) => a.fullName.compareTo(b.fullName));
    _cachedDistinctTechnicians = List<ActorSnapshot>.unmodifiable(techList);
    _activityFilterDirty = true;
  }

  void _ensureActivityFilterCache() {
    _ensureActivityCache();
    if (!_activityFilterDirty) return;
    _activityFilterDirty = false;

    final query = _activitySearchQuery.trim().toLowerCase();
    final filtered = _cachedMergedActivityLogs.where((log) {
      if (_activityStatusFilter != null &&
          log.newStatus != _activityStatusFilter) {
        return false;
      }
      if (_activityTechnicianUidFilter != null &&
          _activityTechnicianUidFilter!.isNotEmpty) {
        final logKey = log.performedByUid.isNotEmpty
            ? log.performedByUid
            : log.performedByStaffId;
        if (logKey != _activityTechnicianUidFilter) {
          return false;
        }
      }
      if (query.isEmpty) return true;
      return log.assetId.toLowerCase().contains(query) ||
          log.equipmentName.toLowerCase().contains(query) ||
          log.performedByName.toLowerCase().contains(query) ||
          log.performedByStaffId.toLowerCase().contains(query) ||
          log.note.toLowerCase().contains(query);
    }).toList();
    _cachedFilteredActivityLogs = List<MaintenanceLog>.unmodifiable(filtered);
  }

  void _scheduleEquipmentCacheSave(
    String orgId,
    List<Equipment> items,
    DateTime syncedAt,
  ) {
    _pendingEquipmentCacheOrgId = orgId;
    _pendingEquipmentCacheItems = items;
    _pendingEquipmentCacheSyncedAt = syncedAt;
    _equipmentCacheTimer?.cancel();
    _equipmentCacheTimer = Timer(
      AppConfig.cachePersistDebounce,
      _flushEquipmentCacheSave,
    );
  }

  void _flushEquipmentCacheSave() {
    _equipmentCacheTimer?.cancel();
    _equipmentCacheTimer = null;
    final orgId = _pendingEquipmentCacheOrgId;
    final items = _pendingEquipmentCacheItems;
    final syncedAt = _pendingEquipmentCacheSyncedAt;
    _pendingEquipmentCacheOrgId = null;
    _pendingEquipmentCacheItems = null;
    _pendingEquipmentCacheSyncedAt = null;
    if (orgId == null || items == null || syncedAt == null) return;
    unawaited(_localCacheStore.saveEquipmentSnapshot(orgId, items, syncedAt));
  }

  void _scheduleLogsCacheReplace(String orgId, List<MaintenanceLog> logs) {
    _pendingLogsCacheOrgId = orgId;
    _pendingLogsCacheBuffer.clear();
    _pendingLogsReplaceSnapshot = List<MaintenanceLog>.from(logs);
    _logsCacheTimer?.cancel();
    _logsCacheTimer = Timer(
      AppConfig.cachePersistDebounce,
      _flushLogsCacheWrite,
    );
  }

  void _flushLogsCacheWrite() {
    _logsCacheTimer?.cancel();
    _logsCacheTimer = null;
    final orgId = _pendingLogsCacheOrgId;
    if (orgId == null) return;
    final replaceSnapshot = _pendingLogsReplaceSnapshot;
    if (replaceSnapshot != null) {
      _pendingLogsReplaceSnapshot = null;
      _pendingLogsCacheBuffer.clear();
      _pendingLogsCacheOrgId = null;
      unawaited(
        _localCacheStore
            .replaceMaintenanceLogsWindow(
              orgId,
              replaceSnapshot,
              windowLimit: AppConfig.initialCachedLogsLimit,
            )
            .then((reconciled) {
              if (_activeOrgId != orgId) return;
              _baseActivityLogs = reconciled;
              _activityDirty = true;
              _activityFilterDirty = true;
              notifyListeners();
            }),
      );
      return;
    }
    if (_pendingLogsCacheBuffer.isEmpty) {
      _pendingLogsCacheOrgId = null;
      return;
    }
    final batch = List<MaintenanceLog>.from(_pendingLogsCacheBuffer);
    _pendingLogsCacheBuffer.clear();
    _pendingLogsCacheOrgId = null;
    unawaited(
      _localCacheStore.mergeMaintenanceLogs(orgId, batch).then((merged) {
        if (_activeOrgId != orgId) return;
        _baseActivityLogs = merged;
        _activityDirty = true;
        _activityFilterDirty = true;
        notifyListeners();
      }),
    );
  }

  void _cancelCacheTimers() {
    _equipmentCacheTimer?.cancel();
    _equipmentCacheTimer = null;
    _logsCacheTimer?.cancel();
    _logsCacheTimer = null;
    _pendingEquipmentCacheOrgId = null;
    _pendingEquipmentCacheItems = null;
    _pendingEquipmentCacheSyncedAt = null;
    _pendingLogsCacheOrgId = null;
    _pendingLogsCacheBuffer.clear();
    _pendingLogsReplaceSnapshot = null;
  }

  void syncDependencies({
    required LocalCacheStore localCacheStore,
    required ConnectivityService connectivityService,
    required OfflineSyncService offlineSyncService,
  }) {
    final connectivityChanged = !identical(
      _connectivityService,
      connectivityService,
    );
    final syncChanged = !identical(_offlineSyncService, offlineSyncService);
    _localCacheStore = localCacheStore;
    if (connectivityChanged) {
      _connectivitySubscription?.cancel();
      _connectivityService = connectivityService;
      _attachConnectivityListener();
    }
    if (syncChanged) {
      _offlineSyncService?.removeListener(_handleOutboxChanged);
      _offlineSyncService = offlineSyncService;
      _attachSyncListener();
    }
  }

  void _attachConnectivityListener() {
    _connectivitySubscription = _connectivityService.onOnlineChanged.listen((
      online,
    ) {
      if (online && _isSubscribed) {
        unawaited(_fetchIncrementalLogsDelta());
      } else if (!online) {
        _flushEquipmentCacheSave();
        _flushLogsCacheWrite();
      }
      notifyListeners();
    });
  }

  void _attachSyncListener() {
    _offlineSyncService?.addListener(_handleOutboxChanged);
  }

  void _handleOutboxChanged() {
    _invalidateInventory(includeActivity: true);
    notifyListeners();
  }

  /// Effective equipment list merging the cached/live server snapshot with
  /// optimistic overlays from the local offline outbox.
  List<Equipment> get allEquipment {
    _ensureInventoryCache();
    return _cachedMergedEquipment;
  }

  /// Effective facility activity feed merging cached/live logs with pending
  /// offline mutation entries (newest first).
  List<MaintenanceLog> get allActivityLogs {
    _ensureActivityCache();
    return _cachedMergedActivityLogs;
  }

  List<Equipment> _computeMergedEquipment() {
    final visibleBase = _baseEquipment
        .where((item) => !item.isDeleted)
        .toList();
    final outbox = _offlineSyncService?.items ?? const <OfflineQueueItem>[];
    if (outbox.isEmpty) return visibleBase;

    final byId = <String, Equipment>{
      for (final item in visibleBase) item.assetId: item,
    };

    final sorted = List<OfflineQueueItem>.from(outbox)
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));

    for (final item in sorted) {
      final hasConflict = item.isConflict;
      switch (item.type) {
        case OfflineMutationType.createEquipment:
          byId[item.assetId] = Equipment(
            assetId: item.assetId,
            orgId: item.orgId,
            name: item.equipmentName,
            roomLocation: item.roomLocation,
            status: item.newStatus,
            lastInspectedAt: item.recordedAt,
            updatedByUid: item.actor.uid,
            updatedByName: item.actor.fullName,
            updatedByStaffId: item.actor.staffId,
            updatedByRole: item.actor.role,
            createdAt: item.recordedAt,
            createdByUid: item.actor.uid,
            isArchived: false,
            isPendingSync: true,
            hasSyncConflict: hasConflict,
          );
        case OfflineMutationType.logInspection:
          final existing = byId[item.assetId];
          if (existing != null) {
            byId[item.assetId] = existing.copyWith(
              status: item.newStatus,
              lastInspectedAt: item.recordedAt,
              updatedByUid: item.actor.uid,
              updatedByName: item.actor.fullName,
              updatedByStaffId: item.actor.staffId,
              updatedByRole: item.actor.role,
              isPendingSync: true,
              hasSyncConflict: existing.hasSyncConflict || hasConflict,
            );
          }
      }
    }

    final merged = byId.values.toList()
      ..sort((a, b) => a.assetId.compareTo(b.assetId));
    return merged;
  }

  List<MaintenanceLog> _computeMergedActivityLogs() {
    final outbox = _offlineSyncService?.items ?? const <OfflineQueueItem>[];
    if (outbox.isEmpty) return _baseActivityLogs;

    final optimisticLogs = outbox.map((item) {
      final fallbackNote = item.type == OfflineMutationType.createEquipment
          ? 'Asset registered offline (pending sync).'
          : 'Routine inspection logged offline; status ${item.newStatus.label}.';
      return MaintenanceLog(
        logId: item.queueId,
        orgId: item.orgId,
        assetId: item.assetId,
        equipmentName: item.equipmentName,
        actionType: item.type == OfflineMutationType.createEquipment
            ? MaintenanceActionType.commissioning
            : MaintenanceActionType.inspection,
        previousStatus: item.previousStatus,
        newStatus: item.newStatus,
        note: item.note.isEmpty ? fallbackNote : item.note,
        performedByUid: item.actor.uid,
        performedByName: item.actor.fullName,
        performedByStaffId: item.actor.staffId,
        performedByRole: item.actor.role,
        createdAt: item.recordedAt,
        offlineRecordedAt: item.recordedAt,
        isPendingSync: true,
        hasSyncConflict: item.isConflict,
      );
    });

    final merged = <MaintenanceLog>[...optimisticLogs, ..._baseActivityLogs]
      ..sort((a, b) => b.effectiveRecordedAt.compareTo(a.effectiveRecordedAt));
    return merged;
  }

  /// Merges live/cached stream logs for [assetId] with cached facility logs and
  /// optimistic offline outbox entries (deduped by `logId`, newest first).
  List<MaintenanceLog> mergeLogsForAsset(
    String assetId,
    List<MaintenanceLog>? streamLogs,
  ) {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    final byId = <String, MaintenanceLog>{};

    if (streamLogs != null) {
      for (final log in streamLogs) {
        if (log.logId.isEmpty) continue;
        byId[log.logId] = log;
      }
    }

    for (final log in _computeMergedActivityLogs()) {
      if (log.assetId != normalizedId || log.logId.isEmpty) continue;
      byId.putIfAbsent(log.logId, () => log);
    }

    final merged = byId.values.toList()
      ..sort((a, b) => b.effectiveRecordedAt.compareTo(a.effectiveRecordedAt));
    return merged;
  }

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isActivityLoading = false;
  bool get isActivityLoading => _isActivityLoading;

  bool _isMutating = false;
  bool get isMutating => _isMutating;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String _searchQuery = '';
  String get searchQuery => _searchQuery;

  EquipmentStatus? _statusFilter;
  EquipmentStatus? get statusFilter => _statusFilter;

  bool _showArchived = false;
  bool get showArchived => _showArchived;

  String _activitySearchQuery = '';
  String get activitySearchQuery => _activitySearchQuery;

  EquipmentStatus? _activityStatusFilter;
  EquipmentStatus? get activityStatusFilter => _activityStatusFilter;

  String? _activityTechnicianUidFilter;
  String? get activityTechnicianUidFilter => _activityTechnicianUidFilter;

  int _activeTabIndex = 0;
  int get activeTabIndex => _activeTabIndex;

  int _directoryFocusTick = 0;
  int get directoryFocusTick => _directoryFocusTick;

  bool get isLocalFallbackMode => _firestoreService.isLocalFallbackMode;

  void _subscribeToOrg(String orgId) {
    _cancelSubscriptions();
    _activeOrgId = orgId;
    _isSubscribed = true;

    // Immediately hydrate cached equipment & maintenance logs before network streams.
    final cachedEq = _localCacheStore.readEquipmentSnapshot(orgId);
    final cachedLogs = _localCacheStore.readMaintenanceLogs(orgId);
    _baseEquipment = cachedEq.items;
    _lastSyncedAt = cachedEq.lastSyncedAt;
    _baseActivityLogs = cachedLogs.logs;
    _invalidateInventory(includeActivity: true);

    _isLoading = _baseEquipment.isEmpty;
    _isActivityLoading = _baseActivityLogs.isEmpty;

    _equipmentSubscription = _firestoreService
        .watchAllEquipment(orgId, includeArchived: true)
        .listen(
          (items) {
            if (!isOnline && items.isEmpty && _baseEquipment.isNotEmpty) {
              _isLoading = false;
              notifyListeners();
              return;
            }
            _baseEquipment = items;
            _invalidateInventory();
            _isLoading = false;
            _errorMessage = null;
            if (isOnline) {
              final now = DateTime.now();
              _lastSyncedAt = now;
              _scheduleEquipmentCacheSave(orgId, items, now);
            }
            notifyListeners();
          },
          onError: (Object error) {
            _isLoading = false;
            if (isOnline || _baseEquipment.isEmpty) {
              _errorMessage = 'SYNC_ERROR: $error';
            }
            notifyListeners();
          },
        );

    _activitySubscription = _firestoreService
        .watchFacilityActivityLogs(
          orgId,
          limit: AppConfig.initialCachedLogsLimit,
        )
        .listen(
          (logs) {
            _isActivityLoading = false;
            if (!isOnline && logs.isEmpty && _baseActivityLogs.isNotEmpty) {
              notifyListeners();
              return;
            }
            if (logs.isEmpty && _baseActivityLogs.isEmpty) {
              notifyListeners();
              return;
            }
            if (isOnline && logs.isNotEmpty) {
              final sortedIncoming = List<MaintenanceLog>.from(logs)
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
              if (sortedIncoming.length < AppConfig.initialCachedLogsLimit) {
                _baseActivityLogs = sortedIncoming;
              } else {
                final oldestInWindow = sortedIncoming.last.createdAt;
                final byId = <String, MaintenanceLog>{
                  for (final l in _baseActivityLogs)
                    if (l.createdAt.isBefore(oldestInWindow)) l.logId: l,
                  for (final l in sortedIncoming) l.logId: l,
                };
                final merged = byId.values.toList()
                  ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
                _baseActivityLogs =
                    merged.length > AppConfig.maxCachedLogsPerOrg
                    ? merged.sublist(0, AppConfig.maxCachedLogsPerOrg)
                    : merged;
              }
              _activityDirty = true;
              _activityFilterDirty = true;
              _scheduleLogsCacheReplace(orgId, sortedIncoming);
              notifyListeners();
            } else {
              // Merge offline/initial empty stream updates with hydrated cache.
              final byId = <String, MaintenanceLog>{
                for (final l in _baseActivityLogs) l.logId: l,
                for (final l in logs) l.logId: l,
              };
              _baseActivityLogs = byId.values.toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
              _activityDirty = true;
              _activityFilterDirty = true;
              notifyListeners();
            }
          },
          onError: (Object error) {
            _isActivityLoading = false;
            if (isOnline || _baseActivityLogs.isEmpty) {
              _errorMessage = 'ACTIVITY_SYNC_ERROR: $error';
            }
            notifyListeners();
          },
        );

    if (isOnline && cachedLogs.latestLogAt != null) {
      unawaited(_fetchIncrementalLogsDelta());
    }
  }

  Future<void> _fetchIncrementalLogsDelta() async {
    if (!isOnline || !_isSubscribed) return;
    final orgId = _activeOrgId;
    try {
      final cached = _localCacheStore.readMaintenanceLogs(orgId);
      final delta = await _firestoreService.fetchMaintenanceLogsDelta(
        orgId,
        after: cached.latestLogAt,
        limit: AppConfig.initialCachedLogsLimit,
      );
      if (delta.isEmpty || _activeOrgId != orgId) return;
      final merged = await _localCacheStore.mergeMaintenanceLogs(orgId, delta);
      if (_activeOrgId != orgId) return;
      _baseActivityLogs = merged;
      _activityDirty = true;
      _activityFilterDirty = true;
      notifyListeners();
    } catch (_) {
      // Best-effort incremental catch-up; live stream remains authoritative.
    }
  }

  void _cancelSubscriptions() {
    _equipmentSubscription?.cancel();
    _equipmentSubscription = null;
    _activitySubscription?.cancel();
    _activitySubscription = null;
    _isSubscribed = false;
  }

  /// Connects or immediately tears down tenant Firestore listeners based on
  /// verified + admin-approved membership state.
  void syncAuthState({required bool isApproved, required String orgId}) {
    if (isApproved && (!_isSubscribed || _activeOrgId != orgId)) {
      _subscribeToOrg(orgId);
      notifyListeners();
    } else if (!isApproved &&
        (_isSubscribed ||
            _baseEquipment.isNotEmpty ||
            _baseActivityLogs.isNotEmpty)) {
      _cancelSubscriptions();
      _cancelCacheTimers();
      _baseEquipment = <Equipment>[];
      _baseActivityLogs = <MaintenanceLog>[];
      _invalidateInventory(includeActivity: true);
      _lastSyncedAt = null;
      _searchQuery = '';
      _statusFilter = null;
      _showArchived = false;
      _activitySearchQuery = '';
      _activityStatusFilter = null;
      _activityTechnicianUidFilter = null;
      _activeTabIndex = 0;
      _isLoading = false;
      _isActivityLoading = false;
      _errorMessage = null;
      notifyListeners();
    }
  }

  void refreshSubscription() {
    if (!_isSubscribed) return;
    _subscribeToOrg(_activeOrgId);
    notifyListeners();
  }

  /// Pull-to-refresh action re-probing network reachability, flushing queued
  /// offline mutations, and fetching incremental log deltas when online.
  Future<void> refreshAndSync() async {
    final online = await _connectivityService.checkConnectivityNow();
    if (online && _isSubscribed) {
      await _offlineSyncService?.syncPendingQueue();
      await _fetchIncrementalLogsDelta();
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Active vs Archived Partitions & Live KPI Counters (Dashboard)
  // ---------------------------------------------------------------------------

  List<Equipment> get activeEquipment {
    _ensureInventoryCache();
    return _cachedActiveEquipment;
  }

  List<Equipment> get archivedEquipment {
    _ensureInventoryCache();
    return _cachedArchivedEquipment;
  }

  List<Equipment> get pendingDeletionEquipment {
    _ensureInventoryCache();
    return _cachedPendingDeletionEquipment;
  }

  int get totalCount {
    _ensureInventoryCache();
    return _cachedActiveEquipment.length;
  }

  int get archivedCount {
    _ensureInventoryCache();
    return _cachedArchivedEquipment.length;
  }

  int get pendingDeletionCount {
    _ensureInventoryCache();
    return _cachedPendingDeletionEquipment.length;
  }

  int get workingCount {
    _ensureInventoryCache();
    return _cachedWorkingCount;
  }

  int get needsServiceCount {
    _ensureInventoryCache();
    return _cachedNeedsServiceCount;
  }

  int get brokenCount {
    _ensureInventoryCache();
    return _cachedBrokenCount;
  }

  /// Broken items first, then Needs Service, ordered by most recently inspected.
  List<Equipment> get recentAlerts {
    _ensureInventoryCache();
    return _cachedRecentAlerts;
  }

  // ---------------------------------------------------------------------------
  // Facility Activity Feed (Cross-User Maintenance Visibility)
  // ---------------------------------------------------------------------------

  List<MaintenanceLog> get recentActivityPreview {
    _ensureActivityCache();
    return _cachedRecentActivityPreview;
  }

  /// Distinct verified actors present in recent maintenance logs (for filter chips).
  List<ActorSnapshot> get distinctActivityTechnicians {
    _ensureActivityCache();
    return _cachedDistinctTechnicians;
  }

  List<MaintenanceLog> get filteredActivityLogs {
    _ensureActivityFilterCache();
    return _cachedFilteredActivityLogs;
  }

  void setActivitySearchQuery(String value) {
    if (_activitySearchQuery == value) return;
    _activitySearchQuery = value;
    _activityFilterDirty = true;
    notifyListeners();
  }

  void setActivityStatusFilter(EquipmentStatus? status) {
    if (_activityStatusFilter == status) return;
    _activityStatusFilter = status;
    _activityFilterDirty = true;
    notifyListeners();
  }

  void setActivityTechnicianUidFilter(String? uidOrStaffId) {
    if (_activityTechnicianUidFilter == uidOrStaffId) return;
    _activityTechnicianUidFilter = uidOrStaffId;
    _activityFilterDirty = true;
    notifyListeners();
  }

  void clearActivityFilters() {
    _activitySearchQuery = '';
    _activityStatusFilter = null;
    _activityTechnicianUidFilter = null;
    _activityFilterDirty = true;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Equipment Directory Filtering & HID Lookup
  // ---------------------------------------------------------------------------

  List<Equipment> get filteredEquipment {
    _ensureDirectoryFilterCache();
    return _cachedFilteredEquipment;
  }

  void setSearchQuery(String value) {
    if (_searchQuery == value) return;
    _searchQuery = value;
    _directoryFilterDirty = true;
    notifyListeners();
  }

  void setStatusFilter(EquipmentStatus? status) {
    if (!_showArchived && _statusFilter == status) return;
    _showArchived = false;
    _statusFilter = status;
    _directoryFilterDirty = true;
    notifyListeners();
  }

  void setShowArchived(bool value) {
    if (_showArchived == value) return;
    _showArchived = value;
    if (value) {
      _statusFilter = null;
    }
    _directoryFilterDirty = true;
    notifyListeners();
  }

  void clearFilters() {
    _searchQuery = '';
    _statusFilter = null;
    _showArchived = false;
    _directoryFilterDirty = true;
    notifyListeners();
  }

  void setActiveTab(int index) {
    final clamped = index.clamp(0, 1);
    if (_activeTabIndex == clamped) return;
    _activeTabIndex = clamped;
    notifyListeners();
  }

  /// Switches shell to Directory tab with an optional status filter without opening the keyboard.
  void switchToDirectory({EquipmentStatus? filter}) {
    _showArchived = false;
    _statusFilter = filter;
    _directoryFilterDirty = true;
    _activeTabIndex = 1;
    notifyListeners();
  }

  /// Switches shell to Directory tab and signals search input to request focus.
  void switchToDirectoryAndFocusSearch({EquipmentStatus? filter}) {
    _showArchived = false;
    _statusFilter = filter;
    _directoryFilterDirty = true;
    _activeTabIndex = 1;
    _directoryFocusTick++;
    notifyListeners();
  }

  /// Exact trimmed uppercase lookup used by NDEF NFC reads and HID barcode/auto-type scans.
  /// Prefers active equipment first, falling back to archived items so history remains accessible.
  Equipment? findByAssetId(String rawCode) {
    final normalized = Equipment.normalizeAssetId(rawCode);
    if (normalized.isEmpty) return null;
    Equipment? archivedMatch;
    for (final item in allEquipment) {
      if (item.assetId == normalized) {
        if (!item.isArchived) return item;
        archivedMatch ??= item;
      }
    }
    return archivedMatch;
  }

  Equipment? _findBaseEquipmentById(String rawCode) {
    final normalized = Equipment.normalizeAssetId(rawCode);
    if (normalized.isEmpty) return null;
    for (final item in _baseEquipment) {
      if (item.assetId == normalized) return item;
    }
    return null;
  }

  bool isAssetSoftDeleted(String rawCode) {
    final normalized = Equipment.normalizeAssetId(rawCode);
    if (normalized.isEmpty) return false;
    for (final item in _baseEquipment) {
      if (item.assetId == normalized && item.isDeleted) return true;
    }
    return false;
  }

  Future<bool> assetExists(String assetId) async {
    if (findByAssetId(assetId) != null || isAssetSoftDeleted(assetId)) {
      return true;
    }
    if (!isOnline) return false;
    return _firestoreService.assetExists(_activeOrgId, assetId);
  }

  Stream<Equipment?> watchEquipment(String assetId) =>
      _firestoreService.watchEquipmentById(_activeOrgId, assetId);

  Stream<List<MaintenanceLog>> watchMaintenanceLogs(
    String assetId, {
    int limit = AppConfig.perAssetLogsPageSize,
  }) => _firestoreService.watchMaintenanceLogs(
    _activeOrgId,
    assetId,
    limit: limit,
  );

  // ---------------------------------------------------------------------------
  // Mutations (Atomic WriteBatch with Verified Actor Snapshot)
  // ---------------------------------------------------------------------------

  /// Returns `true` when queued offline in the outbox, `false` when committed live.
  Future<bool> logInspection({
    required String assetId,
    required String equipmentName,
    required EquipmentStatus previousStatus,
    required EquipmentStatus newStatus,
    required String note,
    required ActorSnapshot actor,
  }) async {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    final syncService = _offlineSyncService;
    final mustQueueOffline =
        syncService != null &&
        (!isOnline || syncService.hasUnsyncedItemsForAsset(normalizedId));

    if (mustQueueOffline) {
      final base = _findBaseEquipmentById(normalizedId);
      await syncService.enqueueInspection(
        assetId: normalizedId,
        equipmentName: equipmentName,
        roomLocation: base?.roomLocation ?? 'Unassigned Bay',
        previousStatus: previousStatus,
        newStatus: newStatus,
        note: note,
        actor: actor,
        baselineLastInspectedAt: base?.lastInspectedAt,
      );
      return true;
    }

    _isMutating = true;
    notifyListeners();
    try {
      await _firestoreService.logInspectionAtomic(
        orgId: _activeOrgId,
        assetId: normalizedId,
        equipmentName: equipmentName,
        previousStatus: previousStatus,
        newStatus: newStatus,
        note: note,
        actor: actor,
      );
      return false;
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  /// Returns `true` when queued offline in the outbox, `false` when committed live.
  Future<bool> addEquipment({
    required String assetId,
    required String name,
    required String roomLocation,
    required EquipmentStatus initialStatus,
    required ActorSnapshot actor,
    String initialNote = '',
  }) async {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    final syncService = _offlineSyncService;
    final mustQueueOffline =
        syncService != null &&
        (!isOnline || syncService.hasUnsyncedItemsForAsset(normalizedId));

    if (mustQueueOffline) {
      await syncService.enqueueCreateEquipment(
        assetId: normalizedId,
        name: name,
        roomLocation: roomLocation,
        initialStatus: initialStatus,
        actor: actor,
        initialNote: initialNote,
      );
      return true;
    }

    _isMutating = true;
    notifyListeners();
    try {
      final equipment = Equipment(
        assetId: normalizedId,
        orgId: _activeOrgId,
        name: name,
        roomLocation: roomLocation,
        status: initialStatus,
        lastInspectedAt: DateTime.now(),
        updatedByUid: actor.uid,
        updatedByName: actor.fullName,
        updatedByStaffId: actor.staffId,
        updatedByRole: actor.role,
        createdByUid: actor.uid,
      );
      await _firestoreService.createEquipment(
        orgId: _activeOrgId,
        equipment: equipment,
        actor: actor,
        initialNote: initialNote,
      );
      return false;
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<void> updateEquipment({
    required Equipment updated,
    required EquipmentStatus previousStatus,
    required ActorSnapshot actor,
    String? note,
  }) async {
    if (!isOnline) {
      throw StateError(
        'Internet connection required to edit existing equipment details.',
      );
    }
    _isMutating = true;
    notifyListeners();
    try {
      await _firestoreService.updateEquipmentMetadata(
        orgId: _activeOrgId,
        updated: updated,
        previousStatus: previousStatus,
        actor: actor,
        note: note,
      );
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<void> setEquipmentArchived({
    required String assetId,
    required bool archived,
    required ActorSnapshot actor,
  }) async {
    if (!isOnline) {
      throw StateError(
        'Internet connection required to archive or restore equipment.',
      );
    }
    _isMutating = true;
    notifyListeners();
    try {
      await _firestoreService.setEquipmentArchived(
        orgId: _activeOrgId,
        assetId: assetId,
        archived: archived,
        actor: actor,
      );
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<void> requestEquipmentDeletion({
    required String assetId,
    required String reason,
    required ActorSnapshot actor,
  }) async {
    if (!isOnline) {
      throw StateError(
        'Internet connection required to request asset deletion.',
      );
    }
    _isMutating = true;
    notifyListeners();
    try {
      await _firestoreService.requestEquipmentDeletion(
        orgId: _activeOrgId,
        assetId: assetId,
        reason: reason,
        actor: actor,
      );
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<void> denyEquipmentDeletion({
    required String assetId,
    required ActorSnapshot adminActor,
    String? reason,
  }) async {
    if (!isOnline) {
      throw StateError(
        'Internet connection required to deny asset deletion requests.',
      );
    }
    _isMutating = true;
    notifyListeners();
    try {
      await _firestoreService.denyEquipmentDeletion(
        orgId: _activeOrgId,
        assetId: assetId,
        adminActor: adminActor,
        reason: reason,
      );
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<void> deleteEquipment({
    required String assetId,
    required ActorSnapshot adminActor,
    String? reason,
  }) async {
    if (!isOnline) {
      throw StateError(
        'Internet connection required to delete equipment.',
      );
    }
    _isMutating = true;
    notifyListeners();
    try {
      await _firestoreService.deleteEquipment(
        orgId: _activeOrgId,
        assetId: assetId,
        adminActor: adminActor,
        reason: reason,
      );
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<void> seedSampleLabData({required ActorSnapshot adminActor}) async {
    if (!isOnline) {
      throw StateError(
        'Internet connection required to load sample facility data.',
      );
    }
    _isMutating = true;
    notifyListeners();
    try {
      await _firestoreService.seedSampleLabData(
        orgId: _activeOrgId,
        adminActor: adminActor,
      );
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _cancelCacheTimers();
    _connectivitySubscription?.cancel();
    _offlineSyncService?.removeListener(_handleOutboxChanged);
    _cancelSubscriptions();
    super.dispose();
  }
}
