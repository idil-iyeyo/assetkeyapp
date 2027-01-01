// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #4.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/offline_queue_item.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/services/connectivity_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';
import 'package:assetkeyapp/services/local_cache_store.dart';

/// Durable offline mutation outbox & smart conflict-resolution sync engine.
///
/// - Stores offline `createEquipment` and `logInspection` mutations in
///   [LocalCacheStore] scoped by `(orgId, uid)`.
/// - Replays pending entries sequentially (FIFO) whenever connectivity returns.
/// - Clean items auto-sync via Firestore transactions; conflicting items pause
///   with their live server snapshot for on-device resolution in
///   `SyncCenterScreen`.
class OfflineSyncService extends ChangeNotifier {
  OfflineSyncService({
    required FirestoreService firestoreService,
    required LocalCacheStore localCacheStore,
    required ConnectivityService connectivityService,
  }) : _firestoreService = firestoreService, // ignore: prefer_initializing_formals
       _localCacheStore = localCacheStore, // ignore: prefer_initializing_formals
       _connectivityService = connectivityService { // ignore: prefer_initializing_formals
    _connectivitySub = _connectivityService.onOnlineChanged.listen((online) {
      if (online && _isApproved && hasPending) {
        unawaited(syncPendingQueue());
      } else {
        notifyListeners();
      }
    });
  }

  final FirestoreService _firestoreService;
  final LocalCacheStore _localCacheStore;
  final ConnectivityService _connectivityService;
  StreamSubscription<bool>? _connectivitySub;

  String _orgId = AppConfig.defaultOrgId;
  String? _uid;
  bool _isApproved = false;
  ActorSnapshot? _currentActor;
  int _queueSequence = 0;

  List<OfflineQueueItem> _items = <OfflineQueueItem>[];
  bool _isSyncing = false;
  String? _lastErrorMessage;

  List<OfflineQueueItem> get items => List.unmodifiable(_items);

  List<OfflineQueueItem> get pendingItems =>
      _items.where((i) => i.status == OfflineSyncStatus.pending).toList();

  List<OfflineQueueItem> get conflictItems =>
      _items.where((i) => i.status == OfflineSyncStatus.conflict).toList();

  List<OfflineQueueItem> get failedItems =>
      _items.where((i) => i.status == OfflineSyncStatus.failed).toList();

  int get pendingCount => pendingItems.length;
  int get conflictCount => conflictItems.length;
  int get totalUnsyncedCount => _items.length;
  bool get hasConflicts => conflictItems.isNotEmpty;
  bool get hasPending => pendingItems.isNotEmpty;
  bool get isSyncing => _isSyncing;
  bool get isOnline => _connectivityService.isOnline;
  String? get lastErrorMessage => _lastErrorMessage;

  /// Synchronizes the outbox scope with the authenticated & approved user.
  /// On sign-out, clears in-memory state WITHOUT erasing persisted outbox data.
  void syncAuthContext({
    required bool isApproved,
    required String orgId,
    required String? uid,
    required ActorSnapshot? actor,
  }) {
    final scopeChanged = _orgId != orgId || _uid != uid;
    _isApproved = isApproved;
    _currentActor = actor;

    if (!isApproved || uid == null || uid.trim().isEmpty) {
      if (_items.isNotEmpty || _uid != null) {
        _uid = null;
        _orgId = orgId;
        _items = <OfflineQueueItem>[];
        _lastErrorMessage = null;
        notifyListeners();
      }
      return;
    }

    if (scopeChanged) {
      _orgId = orgId;
      _uid = uid;
      _items = _localCacheStore.readOutbox(orgId, uid);
      _lastErrorMessage = null;
      notifyListeners();
    }

    if (_connectivityService.isOnline && hasPending && !_isSyncing) {
      unawaited(syncPendingQueue());
    }
  }

  /// Returns `true` if any unsynced outbox entry currently targets [assetId].
  bool hasUnsyncedItemsForAsset(String assetId) {
    final normalized = Equipment.normalizeAssetId(assetId);
    return _items.any((item) => item.assetId == normalized);
  }

  /// Returns all queued entries targeting [assetId] in chronological order.
  List<OfflineQueueItem> itemsForAsset(String assetId) {
    final normalized = Equipment.normalizeAssetId(assetId);
    return _items.where((item) => item.assetId == normalized).toList();
  }

  String _nextQueueId() {
    _queueSequence++;
    return 'OFF-${DateTime.now().microsecondsSinceEpoch}-$_queueSequence';
  }

  Future<void> _persist() async {
    final uid = _uid;
    if (uid == null || uid.isEmpty) return;
    await _localCacheStore.saveOutbox(_orgId, uid, _items);
  }

  /// Enqueues an offline `createEquipment` operation for auto-sync on reconnect.
  Future<OfflineQueueItem> enqueueCreateEquipment({
    required String assetId,
    required String name,
    required String roomLocation,
    required EquipmentStatus initialStatus,
    required ActorSnapshot actor,
    String initialNote = '',
  }) async {
    final uid = _uid ?? actor.uid;
    final item = OfflineQueueItem(
      queueId: _nextQueueId(),
      orgId: _orgId,
      uid: uid,
      type: OfflineMutationType.createEquipment,
      assetId: assetId,
      equipmentName: name,
      roomLocation: roomLocation,
      previousStatus: initialStatus,
      newStatus: initialStatus,
      note: initialNote,
      actor: actor,
      recordedAt: DateTime.now(),
      status: OfflineSyncStatus.pending,
    );
    _items = <OfflineQueueItem>[..._items, item]
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    await _persist();
    notifyListeners();
    return item;
  }

  /// Enqueues an offline `logInspection` operation carrying the baseline server
  /// `lastInspectedAt` timestamp for concurrent-edit conflict detection.
  Future<OfflineQueueItem> enqueueInspection({
    required String assetId,
    required String equipmentName,
    required String roomLocation,
    required EquipmentStatus previousStatus,
    required EquipmentStatus newStatus,
    required String note,
    required ActorSnapshot actor,
    DateTime? baselineLastInspectedAt,
  }) async {
    final uid = _uid ?? actor.uid;
    final item = OfflineQueueItem(
      queueId: _nextQueueId(),
      orgId: _orgId,
      uid: uid,
      type: OfflineMutationType.logInspection,
      assetId: assetId,
      equipmentName: equipmentName,
      roomLocation: roomLocation,
      previousStatus: previousStatus,
      newStatus: newStatus,
      note: note,
      actor: actor,
      recordedAt: DateTime.now(),
      baselineLastInspectedAt: baselineLastInspectedAt,
      status: OfflineSyncStatus.pending,
    );
    _items = <OfflineQueueItem>[..._items, item]
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
    await _persist();
    notifyListeners();
    return item;
  }

  /// Replays pending outbox items sequentially (FIFO), preserving causal order
  /// per `assetId` and updating baselines across sequential self-edits.
  Future<void> syncPendingQueue() async {
    if (_isSyncing || !_connectivityService.isOnline || !_isApproved) return;
    if (_items.isEmpty) return;

    _isSyncing = true;
    _lastErrorMessage = null;
    notifyListeners();

    try {
      final sorted = List<OfflineQueueItem>.from(_items)
        ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
      final blockedAssetIds = <String>{};

      // Pre-mark assets whose earlier entries are already paused in conflict/failed.
      for (final item in sorted) {
        if (item.status == OfflineSyncStatus.conflict ||
            item.status == OfflineSyncStatus.failed) {
          blockedAssetIds.add(item.assetId);
        }
      }

      for (final snapshotItem in sorted) {
        if (!_connectivityService.isOnline) break;

        final index = _items.indexWhere(
          (entry) => entry.queueId == snapshotItem.queueId,
        );
        if (index == -1) continue;
        final current = _items[index];

        if (current.status != OfflineSyncStatus.pending) continue;
        if (blockedAssetIds.contains(current.assetId)) continue;

        final activeItem = _currentActor != null
            ? current.copyWith(actor: _currentActor)
            : current;

        _items[index] = activeItem.copyWith(status: OfflineSyncStatus.syncing);
        notifyListeners();

        final outcome = switch (activeItem.type) {
          OfflineMutationType.createEquipment =>
            await _firestoreService.syncQueuedCreateEquipment(item: activeItem),
          OfflineMutationType.logInspection =>
            await _firestoreService.syncQueuedInspection(item: activeItem),
        };

        final latestIndex = _items.indexWhere(
          (entry) => entry.queueId == activeItem.queueId,
        );
        if (latestIndex == -1) continue;

        if (outcome.synced) {
          final committedAssetId = activeItem.assetId;
          _items.removeAt(latestIndex);
          _updateSubsequentBaselines(
            assetId: committedAssetId,
            committedTimestamp: outcome.committedTimestamp,
          );
          await _persist();
          notifyListeners();
          continue;
        }

        if (outcome.isConflict && outcome.conflictReason != null) {
          blockedAssetIds.add(activeItem.assetId);
          _items[latestIndex] = activeItem.copyWith(
            status: OfflineSyncStatus.conflict,
            conflict: OfflineConflictSnapshot(
              reason: outcome.conflictReason!,
              detectedAt: DateTime.now(),
              serverEquipment: outcome.serverEquipment,
              message: outcome.errorMessage,
            ),
          );
          await _persist();
          notifyListeners();
          continue;
        }

        blockedAssetIds.add(activeItem.assetId);
        _lastErrorMessage = outcome.errorMessage;
        _items[latestIndex] = activeItem.copyWith(
          status: OfflineSyncStatus.pending,
          clearConflict: true,
        );
        await _persist();
        notifyListeners();
      }
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Propagates the server-assigned `lastInspectedAt` from a just-committed
  /// item to any later queued inspection targeting the same `assetId` so a
  /// user's own sequential offline edits never self-conflict.
  void _updateSubsequentBaselines({
    required String assetId,
    required DateTime? committedTimestamp,
  }) {
    if (committedTimestamp == null) return;
    final normalized = Equipment.normalizeAssetId(assetId);
    for (var i = 0; i < _items.length; i++) {
      final candidate = _items[i];
      if (candidate.assetId == normalized &&
          candidate.type == OfflineMutationType.logInspection &&
          candidate.status == OfflineSyncStatus.pending) {
        _items[i] = candidate.copyWith(
          baselineLastInspectedAt: committedTimestamp,
        );
        break;
      }
    }
  }

  Future<SyncItemOutcome> resolveApplyMyStatus(String queueId) async {
    final index = _items.indexWhere((i) => i.queueId == queueId);
    if (index == -1) return SyncItemOutcome.failed('Queue item not found.');
    if (!_connectivityService.isOnline) {
      return SyncItemOutcome.failed('Internet connection required.');
    }

    final item = _currentActor != null
        ? _items[index].copyWith(actor: _currentActor)
        : _items[index];

    _items[index] = item.copyWith(status: OfflineSyncStatus.syncing);
    notifyListeners();

    final outcome = await _firestoreService.syncQueuedInspection(
      item: item,
      forceOverride: true,
    );

    final latestIndex = _items.indexWhere((i) => i.queueId == queueId);
    if (latestIndex == -1) return outcome;

    if (outcome.synced) {
      _items.removeAt(latestIndex);
      _updateSubsequentBaselines(
        assetId: item.assetId,
        committedTimestamp: outcome.committedTimestamp,
      );
      await _persist();
      notifyListeners();
      unawaited(syncPendingQueue());
      return outcome;
    }

    _items[latestIndex] = item.copyWith(
      status: outcome.isConflict
          ? OfflineSyncStatus.conflict
          : OfflineSyncStatus.pending,
      conflict: outcome.isConflict && outcome.conflictReason != null
          ? OfflineConflictSnapshot(
              reason: outcome.conflictReason!,
              detectedAt: DateTime.now(),
              serverEquipment: outcome.serverEquipment,
              message: outcome.errorMessage,
            )
          : item.conflict,
    );
    await _persist();
    notifyListeners();
    return outcome;
  }

  Future<SyncItemOutcome> resolveKeepServerAndLogNote(String queueId) async {
    final index = _items.indexWhere((i) => i.queueId == queueId);
    if (index == -1) return SyncItemOutcome.failed('Queue item not found.');
    if (!_connectivityService.isOnline) {
      return SyncItemOutcome.failed('Internet connection required.');
    }

    final item = _currentActor != null
        ? _items[index].copyWith(actor: _currentActor)
        : _items[index];

    _items[index] = item.copyWith(status: OfflineSyncStatus.syncing);
    notifyListeners();

    final outcome = await _firestoreService.appendConflictNoteOnly(item: item);
    final latestIndex = _items.indexWhere((i) => i.queueId == queueId);
    if (latestIndex == -1) return outcome;

    if (outcome.synced) {
      _items.removeAt(latestIndex);
      await _persist();
      notifyListeners();
      unawaited(syncPendingQueue());
      return outcome;
    }

    _items[latestIndex] = item.copyWith(
      status: outcome.isConflict
          ? OfflineSyncStatus.conflict
          : OfflineSyncStatus.pending,
      conflict: outcome.isConflict && outcome.conflictReason != null
          ? OfflineConflictSnapshot(
              reason: outcome.conflictReason!,
              detectedAt: DateTime.now(),
              serverEquipment: outcome.serverEquipment,
              message: outcome.errorMessage,
            )
          : item.conflict,
    );
    await _persist();
    notifyListeners();
    return outcome;
  }

  Future<SyncItemOutcome> resolveRenameDuplicateAsset({
    required String queueId,
    required String newAssetId,
  }) async {
    final index = _items.indexWhere((i) => i.queueId == queueId);
    if (index == -1) return SyncItemOutcome.failed('Queue item not found.');
    if (!_connectivityService.isOnline) {
      return SyncItemOutcome.failed('Internet connection required.');
    }

    final normalizedNewId = Equipment.normalizeAssetId(newAssetId);
    if (normalizedNewId.isEmpty ||
        !AppConfig.assetIdPattern.hasMatch(normalizedNewId)) {
      return SyncItemOutcome.failed(
        'Use 1–${AppConfig.maxAssetIdLength} chars (A-Z, 0-9, ".", "_", "-").',
      );
    }

    final original = _items[index];
    final oldAssetId = original.assetId;
    final renamed = (_currentActor != null
            ? original.copyWith(actor: _currentActor)
            : original)
        .copyWith(
          assetId: normalizedNewId,
          status: OfflineSyncStatus.syncing,
          clearConflict: true,
        );

    _items[index] = renamed;
    notifyListeners();

    final outcome = await _firestoreService.syncQueuedCreateEquipment(
      item: renamed,
    );
    final latestIndex = _items.indexWhere((i) => i.queueId == queueId);
    if (latestIndex == -1) return outcome;

    if (outcome.synced) {
      _items.removeAt(latestIndex);
      // Re-target dependent offline inspections that referenced the old ID.
      var updatedFirstBaseline = false;
      for (var i = 0; i < _items.length; i++) {
        final candidate = _items[i];
        if (candidate.assetId == oldAssetId &&
            candidate.type == OfflineMutationType.logInspection) {
          _items[i] = candidate.copyWith(
            assetId: normalizedNewId,
            baselineLastInspectedAt:
                !updatedFirstBaseline && outcome.committedTimestamp != null
                ? outcome.committedTimestamp
                : candidate.baselineLastInspectedAt,
          );
          updatedFirstBaseline = true;
        }
      }
      await _persist();
      notifyListeners();
      unawaited(syncPendingQueue());
      return outcome;
    }

    _items[latestIndex] = renamed.copyWith(
      assetId: outcome.conflictReason == OfflineConflictReason.duplicateAssetId
          ? oldAssetId
          : normalizedNewId,
      status: outcome.isConflict
          ? OfflineSyncStatus.conflict
          : OfflineSyncStatus.pending,
      conflict: outcome.isConflict && outcome.conflictReason != null
          ? OfflineConflictSnapshot(
              reason: outcome.conflictReason!,
              detectedAt: DateTime.now(),
              serverEquipment: outcome.serverEquipment,
              message: outcome.errorMessage,
            )
          : null,
    );
    await _persist();
    notifyListeners();
    return outcome;
  }

  Future<SyncItemOutcome> resolveConvertDuplicateToInspection({
    required String queueId,
    required bool applyStatus,
  }) async {
    final index = _items.indexWhere((i) => i.queueId == queueId);
    if (index == -1) return SyncItemOutcome.failed('Queue item not found.');
    if (!_connectivityService.isOnline) {
      return SyncItemOutcome.failed('Internet connection required.');
    }

    final original = _items[index];
    final convertedNote = original.note.trim().isNotEmpty
        ? original.note.trim()
        : 'Offline draft for "${original.equipmentName}" (${original.roomLocation}) merged onto existing asset.';
    final item = (_currentActor != null
            ? original.copyWith(actor: _currentActor)
            : original)
        .copyWith(
          type: OfflineMutationType.logInspection,
          previousStatus:
              original.conflict?.serverEquipment?.status ??
              original.previousStatus,
          note: convertedNote,
          status: OfflineSyncStatus.syncing,
        );

    _items[index] = item;
    notifyListeners();

    final outcome = applyStatus
        ? await _firestoreService.syncQueuedInspection(
            item: item,
            forceOverride: true,
          )
        : await _firestoreService.appendConflictNoteOnly(item: item);

    final latestIndex = _items.indexWhere((i) => i.queueId == queueId);
    if (latestIndex == -1) return outcome;

    if (outcome.synced) {
      _items.removeAt(latestIndex);
      if (applyStatus) {
        _updateSubsequentBaselines(
          assetId: item.assetId,
          committedTimestamp: outcome.committedTimestamp,
        );
      }
      await _persist();
      notifyListeners();
      unawaited(syncPendingQueue());
      return outcome;
    }

    _items[latestIndex] = original.copyWith(
      status: outcome.isConflict
          ? OfflineSyncStatus.conflict
          : OfflineSyncStatus.pending,
      conflict: outcome.isConflict && outcome.conflictReason != null
          ? OfflineConflictSnapshot(
              reason: outcome.conflictReason!,
              detectedAt: DateTime.now(),
              serverEquipment: outcome.serverEquipment,
              message: outcome.errorMessage,
            )
          : original.conflict,
    );
    await _persist();
    notifyListeners();
    return outcome;
  }

  /// Retries a single conflict/pending item using normal conflict checks.
  Future<void> retryItem(String queueId) async {
    final index = _items.indexWhere((i) => i.queueId == queueId);
    if (index == -1) return;
    _items[index] = _items[index].copyWith(
      status: OfflineSyncStatus.pending,
      clearConflict: true,
    );
    await _persist();
    notifyListeners();
    await syncPendingQueue();
  }

  /// Discards an outbox entry. When discarding a `createEquipment` entry,
  /// dependent queued inspections targeting the unsynced asset are also removed.
  Future<void> discardItem(String queueId) async {
    final index = _items.indexWhere((i) => i.queueId == queueId);
    if (index == -1) return;
    final target = _items[index];
    _items.removeAt(index);

    if (target.type == OfflineMutationType.createEquipment) {
      _items.removeWhere(
        (entry) =>
            entry.assetId == target.assetId &&
            entry.type == OfflineMutationType.logInspection &&
            entry.baselineLastInspectedAt == null &&
            entry.recordedAt.isAfter(target.recordedAt),
      );
    }

    await _persist();
    notifyListeners();
    if (_connectivityService.isOnline && hasPending) {
      unawaited(syncPendingQueue());
    }
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }
}
