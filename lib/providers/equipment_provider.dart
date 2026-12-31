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
      }
      notifyListeners();
    });
  }

  void _attachSyncListener() {
    _offlineSyncService?.addListener(_handleOutboxChanged);
  }

  void _handleOutboxChanged() {
    notifyListeners();
  }

  /// Effective equipment list merging the cached/live server snapshot with
  /// optimistic overlays from the local offline outbox.
  List<Equipment> get allEquipment =>
      List.unmodifiable(_computeMergedEquipment());

  /// Effective facility activity feed merging cached/live logs with pending
  /// offline mutation entries (newest first).
  List<MaintenanceLog> get allActivityLogs =>
      List.unmodifiable(_computeMergedActivityLogs());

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
            _isLoading = false;
            _errorMessage = null;
            if (isOnline) {
              final now = DateTime.now();
              _lastSyncedAt = now;
              unawaited(
                _localCacheStore.saveEquipmentSnapshot(orgId, items, now),
              );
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
            if (isOnline || _baseActivityLogs.isEmpty) {
              unawaited(
                _localCacheStore.mergeMaintenanceLogs(orgId, logs).then((
                  merged,
                ) {
                  if (_activeOrgId != orgId) return;
                  _baseActivityLogs = merged;
                  notifyListeners();
                }),
              );
            } else {
              // Merge offline stream updates with hydrated cache instead of overwriting.
              final byId = <String, MaintenanceLog>{
                for (final l in _baseActivityLogs) l.logId: l,
                for (final l in logs) l.logId: l,
              };
              _baseActivityLogs = byId.values.toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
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
      _baseEquipment = <Equipment>[];
      _baseActivityLogs = <MaintenanceLog>[];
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

  // ---------------------------------------------------------------------------
  // Active vs Archived Partitions & Live KPI Counters (Dashboard)
  // ---------------------------------------------------------------------------

  List<Equipment> get activeEquipment =>
      allEquipment.where((e) => !e.isArchived).toList();

  List<Equipment> get archivedEquipment =>
      allEquipment.where((e) => e.isArchived).toList();

  List<Equipment> get pendingDeletionEquipment =>
      allEquipment.where((e) => e.hasPendingDeletionRequest).toList();

  int get totalCount => activeEquipment.length;

  int get archivedCount => archivedEquipment.length;

  int get pendingDeletionCount => pendingDeletionEquipment.length;

  int get workingCount => activeEquipment
      .where((e) => e.status == EquipmentStatus.working)
      .length;

  int get needsServiceCount => activeEquipment
      .where((e) => e.status == EquipmentStatus.needsService)
      .length;

  int get brokenCount =>
      activeEquipment.where((e) => e.status == EquipmentStatus.broken).length;

  /// Broken items first, then Needs Service, ordered by most recently inspected.
  List<Equipment> get recentAlerts {
    final alerts = activeEquipment.where((e) => e.status.isAlert).toList();
    alerts.sort((a, b) {
      if (a.status != b.status) {
        if (a.status == EquipmentStatus.broken) return -1;
        if (b.status == EquipmentStatus.broken) return 1;
      }
      return b.lastInspectedAt.compareTo(a.lastInspectedAt);
    });
    return alerts;
  }

  // ---------------------------------------------------------------------------
  // Facility Activity Feed (Cross-User Maintenance Visibility)
  // ---------------------------------------------------------------------------

  List<MaintenanceLog> get recentActivityPreview {
    final logs = allActivityLogs;
    return logs.length > 5
        ? List.unmodifiable(logs.sublist(0, 5))
        : List.unmodifiable(logs);
  }

  /// Distinct verified actors present in recent maintenance logs (for filter chips).
  List<ActorSnapshot> get distinctActivityTechnicians {
    final seen = <String, ActorSnapshot>{};
    for (final log in allActivityLogs) {
      final key = log.performedByUid.isNotEmpty
          ? log.performedByUid
          : log.performedByStaffId;
      seen.putIfAbsent(key, () => log.performedBy);
    }
    final list = seen.values.toList()
      ..sort((a, b) => a.fullName.compareTo(b.fullName));
    return list;
  }

  List<MaintenanceLog> get filteredActivityLogs {
    final query = _activitySearchQuery.trim().toLowerCase();
    return allActivityLogs.where((log) {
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
  }

  void setActivitySearchQuery(String value) {
    if (_activitySearchQuery == value) return;
    _activitySearchQuery = value;
    notifyListeners();
  }

  void setActivityStatusFilter(EquipmentStatus? status) {
    if (_activityStatusFilter == status) return;
    _activityStatusFilter = status;
    notifyListeners();
  }

  void setActivityTechnicianUidFilter(String? uidOrStaffId) {
    if (_activityTechnicianUidFilter == uidOrStaffId) return;
    _activityTechnicianUidFilter = uidOrStaffId;
    notifyListeners();
  }

  void clearActivityFilters() {
    _activitySearchQuery = '';
    _activityStatusFilter = null;
    _activityTechnicianUidFilter = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Equipment Directory Filtering & HID Lookup
  // ---------------------------------------------------------------------------

  List<Equipment> get filteredEquipment {
    final query = _searchQuery.trim().toLowerCase();
    final source = _showArchived ? archivedEquipment : activeEquipment;
    return source.where((item) {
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
  }

  void setSearchQuery(String value) {
    if (_searchQuery == value) return;
    _searchQuery = value;
    notifyListeners();
  }

  void setStatusFilter(EquipmentStatus? status) {
    if (!_showArchived && _statusFilter == status) return;
    _showArchived = false;
    _statusFilter = status;
    notifyListeners();
  }

  void setShowArchived(bool value) {
    if (_showArchived == value) return;
    _showArchived = value;
    if (value) {
      _statusFilter = null;
    }
    notifyListeners();
  }

  void clearFilters() {
    _searchQuery = '';
    _statusFilter = null;
    _showArchived = false;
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
    _activeTabIndex = 1;
    notifyListeners();
  }

  /// Switches shell to Directory tab and signals search input to request focus.
  void switchToDirectoryAndFocusSearch({EquipmentStatus? filter}) {
    _showArchived = false;
    _statusFilter = filter;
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

  Stream<List<MaintenanceLog>> watchMaintenanceLogs(String assetId) =>
      _firestoreService.watchMaintenanceLogs(_activeOrgId, assetId);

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
    _connectivitySubscription?.cancel();
    _offlineSyncService?.removeListener(_handleOutboxChanged);
    _cancelSubscriptions();
    super.dispose();
  }
}
