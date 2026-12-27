import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/services/firestore_service.dart';

/// Live tenant-scoped facility inventory, KPI counters, alerts, Facility
/// Activity Feed, search/filter, and atomic maintenance logging state.
class EquipmentProvider extends ChangeNotifier {
  EquipmentProvider({
    required FirestoreService firestoreService,
    String initialOrgId = AppConfig.defaultOrgId,
  }) : _firestoreService = firestoreService, // ignore: prefer_initializing_formals
       _activeOrgId = initialOrgId; // ignore: prefer_initializing_formals

  final FirestoreService _firestoreService;
  StreamSubscription<List<Equipment>>? _equipmentSubscription;
  StreamSubscription<List<MaintenanceLog>>? _activitySubscription;
  String _activeOrgId;
  bool _isSubscribed = false;

  String get activeOrgId => _activeOrgId;

  List<Equipment> _allEquipment = <Equipment>[];
  List<Equipment> get allEquipment => List.unmodifiable(_allEquipment);

  List<MaintenanceLog> _allActivityLogs = <MaintenanceLog>[];
  List<MaintenanceLog> get allActivityLogs =>
      List.unmodifiable(_allActivityLogs);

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
    _isLoading = true;
    _isActivityLoading = true;

    _equipmentSubscription = _firestoreService
        .watchAllEquipment(orgId, includeArchived: true)
        .listen(
          (items) {
            _allEquipment = items;
            _isLoading = false;
            _errorMessage = null;
            notifyListeners();
          },
          onError: (Object error) {
            _isLoading = false;
            _errorMessage = 'SYNC_ERROR: $error';
            notifyListeners();
          },
        );

    _activitySubscription = _firestoreService
        .watchFacilityActivityLogs(orgId, limit: 100)
        .listen(
          (logs) {
            _allActivityLogs = logs;
            _isActivityLoading = false;
            notifyListeners();
          },
          onError: (Object error) {
            _isActivityLoading = false;
            _errorMessage = 'ACTIVITY_SYNC_ERROR: $error';
            notifyListeners();
          },
        );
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
            _allEquipment.isNotEmpty ||
            _allActivityLogs.isNotEmpty)) {
      _cancelSubscriptions();
      _allEquipment = <Equipment>[];
      _allActivityLogs = <MaintenanceLog>[];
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
      _allEquipment.where((e) => !e.isArchived).toList();

  List<Equipment> get archivedEquipment =>
      _allEquipment.where((e) => e.isArchived).toList();

  int get totalCount => activeEquipment.length;

  int get archivedCount => archivedEquipment.length;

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

  List<MaintenanceLog> get recentActivityPreview =>
      _allActivityLogs.length > 5
      ? List.unmodifiable(_allActivityLogs.sublist(0, 5))
      : List.unmodifiable(_allActivityLogs);

  /// Distinct verified actors present in recent maintenance logs (for filter chips).
  List<ActorSnapshot> get distinctActivityTechnicians {
    final seen = <String, ActorSnapshot>{};
    for (final log in _allActivityLogs) {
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
    return _allActivityLogs.where((log) {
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
    for (final item in _allEquipment) {
      if (item.assetId == normalized) {
        if (!item.isArchived) return item;
        archivedMatch ??= item;
      }
    }
    return archivedMatch;
  }

  Future<bool> assetExists(String assetId) =>
      _firestoreService.assetExists(_activeOrgId, assetId);

  Stream<Equipment?> watchEquipment(String assetId) =>
      _firestoreService.watchEquipmentById(_activeOrgId, assetId);

  Stream<List<MaintenanceLog>> watchMaintenanceLogs(String assetId) =>
      _firestoreService.watchMaintenanceLogs(_activeOrgId, assetId);

  // ---------------------------------------------------------------------------
  // Mutations (Atomic WriteBatch with Verified Actor Snapshot)
  // ---------------------------------------------------------------------------

  Future<void> logInspection({
    required String assetId,
    required String equipmentName,
    required EquipmentStatus previousStatus,
    required EquipmentStatus newStatus,
    required String note,
    required ActorSnapshot actor,
  }) async {
    _isMutating = true;
    notifyListeners();
    try {
      await _firestoreService.logInspectionAtomic(
        orgId: _activeOrgId,
        assetId: assetId,
        equipmentName: equipmentName,
        previousStatus: previousStatus,
        newStatus: newStatus,
        note: note,
        actor: actor,
      );
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<void> addEquipment({
    required String assetId,
    required String name,
    required String roomLocation,
    required EquipmentStatus initialStatus,
    required ActorSnapshot actor,
    String initialNote = '',
  }) async {
    _isMutating = true;
    notifyListeners();
    try {
      final equipment = Equipment(
        assetId: assetId,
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

  Future<void> seedSampleLabData({required ActorSnapshot adminActor}) async {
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
    _cancelSubscriptions();
    super.dispose();
  }
}
