import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/services/firestore_service.dart';

/// Live facility inventory, KPI counters, alerts, search/filter, and atomic logging state.
class EquipmentProvider extends ChangeNotifier {
  EquipmentProvider({
    required FirestoreService firestoreService,
    bool requireAuth = false,
  }) : _firestoreService = firestoreService, // ignore: prefer_initializing_formals
       _requireAuth = requireAuth { // ignore: prefer_initializing_formals
    if (!_requireAuth) {
      _subscribeToEquipment();
    }
  }

  final FirestoreService _firestoreService;
  final bool _requireAuth;
  StreamSubscription<List<Equipment>>? _equipmentSubscription;
  bool _isSubscribed = false;

  List<Equipment> _allEquipment = <Equipment>[];
  List<Equipment> get allEquipment => List.unmodifiable(_allEquipment);

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  bool _isMutating = false;
  bool get isMutating => _isMutating;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String _searchQuery = '';
  String get searchQuery => _searchQuery;

  EquipmentStatus? _statusFilter;
  EquipmentStatus? get statusFilter => _statusFilter;

  int _activeTabIndex = 0;
  int get activeTabIndex => _activeTabIndex;

  int _directoryFocusTick = 0;
  int get directoryFocusTick => _directoryFocusTick;

  bool get isLocalFallbackMode => _firestoreService.isLocalFallbackMode;

  void _subscribeToEquipment() {
    _equipmentSubscription?.cancel();
    _isSubscribed = true;
    _isLoading = true;
    _equipmentSubscription = _firestoreService.watchAllEquipment().listen(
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
  }

  /// Connects or tears down the live Firestore listener based on auth state.
  void syncAuthState({required bool isAuthenticated}) {
    if (!_requireAuth) {
      if (!_isSubscribed) {
        _subscribeToEquipment();
      }
      return;
    }
    if (isAuthenticated && !_isSubscribed) {
      _subscribeToEquipment();
      notifyListeners();
    } else if (!isAuthenticated && _isSubscribed) {
      _equipmentSubscription?.cancel();
      _equipmentSubscription = null;
      _isSubscribed = false;
      _allEquipment = <Equipment>[];
      _isLoading = false;
      _errorMessage = null;
      notifyListeners();
    }
  }

  void refreshSubscription() {
    if (_requireAuth && !_isSubscribed) return;
    _subscribeToEquipment();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Live KPI Counters (Dashboard Screen 04)
  // ---------------------------------------------------------------------------

  int get totalCount => _allEquipment.length;

  int get workingCount => _allEquipment
      .where((e) => e.status == EquipmentStatus.working)
      .length;

  int get needsServiceCount => _allEquipment
      .where((e) => e.status == EquipmentStatus.needsService)
      .length;

  int get brokenCount =>
      _allEquipment.where((e) => e.status == EquipmentStatus.broken).length;

  /// Broken items first, then Needs Service, ordered by most recently inspected.
  List<Equipment> get recentAlerts {
    final alerts = _allEquipment.where((e) => e.status.isAlert).toList();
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
  // Equipment Directory Filtering & HID Lookup (Screen 05)
  // ---------------------------------------------------------------------------

  List<Equipment> get filteredEquipment {
    final query = _searchQuery.trim().toLowerCase();
    return _allEquipment.where((item) {
      if (_statusFilter != null && item.status != _statusFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      return item.assetId.toLowerCase().contains(query) ||
          item.name.toLowerCase().contains(query) ||
          item.roomLocation.toLowerCase().contains(query);
    }).toList();
  }

  void setSearchQuery(String value) {
    if (_searchQuery == value) return;
    _searchQuery = value;
    notifyListeners();
  }

  void setStatusFilter(EquipmentStatus? status) {
    if (_statusFilter == status) return;
    _statusFilter = status;
    notifyListeners();
  }

  void clearFilters() {
    _searchQuery = '';
    _statusFilter = null;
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
    _statusFilter = filter;
    _activeTabIndex = 1;
    notifyListeners();
  }

  /// Switches shell to Directory tab and signals search input to request focus.
  void switchToDirectoryAndFocusSearch({EquipmentStatus? filter}) {
    _statusFilter = filter;
    _activeTabIndex = 1;
    _directoryFocusTick++;
    notifyListeners();
  }

  /// Exact trimmed uppercase lookup used by NDEF NFC reads and HID barcode/auto-type scans.
  Equipment? findByAssetId(String rawCode) {
    final normalized = Equipment.normalizeAssetId(rawCode);
    if (normalized.isEmpty) return null;
    for (final item in _allEquipment) {
      if (item.assetId == normalized) return item;
    }
    return null;
  }

  Future<bool> assetExists(String assetId) =>
      _firestoreService.assetExists(assetId);

  Stream<Equipment?> watchEquipment(String assetId) =>
      _firestoreService.watchEquipmentById(assetId);

  Stream<List<MaintenanceLog>> watchMaintenanceLogs(String assetId) =>
      _firestoreService.watchMaintenanceLogs(assetId);

  // ---------------------------------------------------------------------------
  // Mutations (Atomic WriteBatch)
  // ---------------------------------------------------------------------------

  Future<void> logInspection({
    required String assetId,
    required EquipmentStatus previousStatus,
    required EquipmentStatus newStatus,
    required String note,
    required String technicianName,
  }) async {
    _isMutating = true;
    notifyListeners();
    try {
      await _firestoreService.logInspectionAtomic(
        assetId: assetId,
        previousStatus: previousStatus,
        newStatus: newStatus,
        note: note,
        technicianName: technicianName,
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
    required String technicianName,
    String initialNote = '',
  }) async {
    _isMutating = true;
    notifyListeners();
    try {
      final equipment = Equipment(
        assetId: assetId,
        name: name,
        roomLocation: roomLocation,
        status: initialStatus,
        lastInspectedAt: DateTime.now(),
        updatedBy: technicianName,
      );
      await _firestoreService.createEquipment(
        equipment: equipment,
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
    required String technicianName,
  }) async {
    _isMutating = true;
    notifyListeners();
    try {
      await _firestoreService.updateEquipmentMetadata(
        updated: updated,
        previousStatus: previousStatus,
        technicianName: technicianName,
      );
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _equipmentSubscription?.cancel();
    super.dispose();
  }
}
