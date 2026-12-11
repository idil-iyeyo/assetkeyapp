import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';

/// Data layer managing Cloud Firestore (`users`, `equipment`, `maintenance_logs`)
/// with atomic `WriteBatch` commits and a seamless local fallback/seed mode.
class FirestoreService {
  FirestoreService({bool useLocalFallback = false})
    : _useLocalFallback = useLocalFallback { // ignore: prefer_initializing_formals
    _initLocalSeedData();
  }

  bool _useLocalFallback;
  bool get isLocalFallbackMode => _useLocalFallback;

  final StreamController<void> _localChangeController =
      StreamController<void>.broadcast();

  final Map<String, AppUser> _localUsers = <String, AppUser>{};
  final Map<String, Equipment> _localEquipment = <String, Equipment>{};
  final Map<String, List<MaintenanceLog>> _localLogs =
      <String, List<MaintenanceLog>>{};
  int _localLogSequence = 100;

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _firestore.collection('users');

  CollectionReference<Map<String, dynamic>> get _equipmentRef =>
      _firestore.collection('equipment');

  CollectionReference<Map<String, dynamic>> _logsRef(String assetId) =>
      _equipmentRef.doc(assetId).collection('maintenance_logs');

  /// Runtime toggle between local seeded preview mode and live Cloud Firestore.
  void setLocalFallbackMode(bool enabled) {
    if (_useLocalFallback == enabled) return;
    _useLocalFallback = enabled;
    _notifyLocalListeners();
  }

  void _notifyLocalListeners() {
    if (!_localChangeController.isClosed) {
      _localChangeController.add(null);
    }
  }

  Stream<T> _localStream<T>(T Function() readSnapshot) {
    return Stream<T>.multi((controller) {
      controller.add(readSnapshot());
      final subscription = _localChangeController.stream.listen((_) {
        if (!controller.isClosed) {
          controller.add(readSnapshot());
        }
      });
      controller.onCancel = () => subscription.cancel();
    });
  }

  void _initLocalSeedData() {
    if (_localEquipment.isNotEmpty) return;
    final now = DateTime.now();

    final seeds = <({Equipment equipment, MaintenanceLog log})>[
      (
        equipment: Equipment(
          assetId: 'PC-01',
          name: 'Digital Storage Oscilloscope',
          roomLocation: 'Lab Room B-204',
          status: EquipmentStatus.needsService,
          lastInspectedAt: now.subtract(const Duration(hours: 2)),
          updatedBy: 'TECH-104',
        ),
        log: MaintenanceLog(
          logId: 'LOG-001',
          previousStatus: EquipmentStatus.working,
          newStatus: EquipmentStatus.needsService,
          note:
              'Channel 2 trigger drifts above 50 MHz. Flagged for probe recalibration and BNC jack inspection.',
          technicianName: 'TECH-104',
          createdAt: now.subtract(const Duration(hours: 2)),
        ),
      ),
      (
        equipment: Equipment(
          assetId: 'HV-04',
          name: 'High-Voltage Test Bench',
          roomLocation: 'Lab Room A-102',
          status: EquipmentStatus.broken,
          lastInspectedAt: now.subtract(const Duration(hours: 5)),
          updatedBy: 'TECH-208',
        ),
        log: MaintenanceLog(
          logId: 'LOG-002',
          previousStatus: EquipmentStatus.working,
          newStatus: EquipmentStatus.broken,
          note:
              'Main isolation breaker trips under 240V load; tagged out pending relay replacement.',
          technicianName: 'TECH-208',
          createdAt: now.subtract(const Duration(hours: 5)),
        ),
      ),
      (
        equipment: Equipment(
          assetId: 'SC-03',
          name: 'Chemical Fume Hood Exhaust',
          roomLocation: 'Chem Lab B-208',
          status: EquipmentStatus.broken,
          lastInspectedAt: now.subtract(const Duration(hours: 8)),
          updatedBy: 'TECH-115',
        ),
        log: MaintenanceLog(
          logId: 'LOG-003',
          previousStatus: EquipmentStatus.needsService,
          newStatus: EquipmentStatus.broken,
          note: 'Airflow sensor alarm triggered; exhaust blower belt worn.',
          technicianName: 'TECH-115',
          createdAt: now.subtract(const Duration(hours: 8)),
        ),
      ),
      (
        equipment: Equipment(
          assetId: 'AC-01',
          name: 'HVAC Chiller Unit',
          roomLocation: 'Mechanical Bay 1',
          status: EquipmentStatus.working,
          lastInspectedAt: now.subtract(const Duration(days: 1)),
          updatedBy: 'TECH-302',
        ),
        log: MaintenanceLog(
          logId: 'LOG-004',
          previousStatus: EquipmentStatus.working,
          newStatus: EquipmentStatus.working,
          note: 'Coolant pressure and compressor amperage within nominal range.',
          technicianName: 'TECH-302',
          createdAt: now.subtract(const Duration(days: 1)),
        ),
      ),
      (
        equipment: Equipment(
          assetId: 'PR-02',
          name: 'Industrial 3D Resin Printer',
          roomLocation: 'Fab Lab C-110',
          status: EquipmentStatus.working,
          lastInspectedAt: now.subtract(const Duration(days: 2)),
          updatedBy: 'TECH-104',
        ),
        log: MaintenanceLog(
          logId: 'LOG-005',
          previousStatus: EquipmentStatus.needsService,
          newStatus: EquipmentStatus.working,
          note: 'UV matrix calibrated and FEP film inspected.',
          technicianName: 'TECH-104',
          createdAt: now.subtract(const Duration(days: 2)),
        ),
      ),
    ];

    for (final seed in seeds) {
      _localEquipment[seed.equipment.assetId] = seed.equipment;
      _localLogs[seed.equipment.assetId] = <MaintenanceLog>[seed.log];
    }
  }

  /// Seeds the 5 lab records into live Cloud Firestore if `equipment` is empty.
  Future<void> seedLabDataIfEmpty() async {
    if (_useLocalFallback) {
      _initLocalSeedData();
      _notifyLocalListeners();
      return;
    }

    final existing = await _equipmentRef.limit(1).get();
    if (existing.docs.isNotEmpty) return;

    _initLocalSeedData();
    final batch = _firestore.batch();
    for (final entry in _localEquipment.entries) {
      final eq = entry.value;
      batch.set(_equipmentRef.doc(eq.assetId), eq.toMap());
      final logs = _localLogs[eq.assetId] ?? const <MaintenanceLog>[];
      for (final log in logs) {
        batch.set(_logsRef(eq.assetId).doc(log.logId), log.toMap());
      }
    }
    await batch.commit();
  }

  // ---------------------------------------------------------------------------
  // User Profile Operations (`users/{uid}`)
  // ---------------------------------------------------------------------------

  Future<void> saveUserProfile(AppUser user) async {
    if (_useLocalFallback) {
      _localUsers[user.uid] = user;
      return;
    }
    await _usersRef.doc(user.uid).set(user.toMap(), SetOptions(merge: true));
  }

  Future<AppUser?> getUserProfile(String uid) async {
    if (_useLocalFallback) {
      return _localUsers[uid];
    }
    final doc = await _usersRef.doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return AppUser.fromMap(doc.data()!, uid: doc.id);
  }

  // ---------------------------------------------------------------------------
  // Equipment & Maintenance Log Streams / Queries
  // ---------------------------------------------------------------------------

  Stream<List<Equipment>> watchAllEquipment() {
    if (_useLocalFallback) {
      return _localStream(() {
        final items = _localEquipment.values.toList()
          ..sort((a, b) => a.assetId.compareTo(b.assetId));
        return items;
      });
    }

    return _equipmentRef.orderBy('assetId').snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => Equipment.fromMap(doc.data(), docId: doc.id))
          .toList();
    });
  }

  Stream<Equipment?> watchEquipmentById(String assetId) {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    if (_useLocalFallback) {
      return _localStream(() => _localEquipment[normalizedId]);
    }

    return _equipmentRef.doc(normalizedId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return Equipment.fromMap(doc.data()!, docId: doc.id);
    });
  }

  Future<Equipment?> getEquipmentById(String assetId) async {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    if (normalizedId.isEmpty) return null;
    if (_useLocalFallback) {
      return _localEquipment[normalizedId];
    }
    final doc = await _equipmentRef.doc(normalizedId).get();
    if (!doc.exists || doc.data() == null) return null;
    return Equipment.fromMap(doc.data()!, docId: doc.id);
  }

  Future<bool> assetExists(String assetId) async {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    if (normalizedId.isEmpty) return false;
    if (_useLocalFallback) {
      return _localEquipment.containsKey(normalizedId);
    }
    final doc = await _equipmentRef.doc(normalizedId).get();
    return doc.exists;
  }

  Stream<List<MaintenanceLog>> watchMaintenanceLogs(String assetId) {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    if (_useLocalFallback) {
      return _localStream(() {
        final logs = List<MaintenanceLog>.from(
          _localLogs[normalizedId] ?? const <MaintenanceLog>[],
        );
        logs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return logs;
      });
    }

    return _logsRef(normalizedId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) => MaintenanceLog.fromMap(doc.data(), docId: doc.id))
              .toList();
        });
  }

  // ---------------------------------------------------------------------------
  // Atomic WriteBatch Operations
  // ---------------------------------------------------------------------------

  /// Creates a new equipment asset and an initial commissioning log atomically.
  Future<void> createEquipment({
    required Equipment equipment,
    required String initialNote,
  }) async {
    final normalizedId = Equipment.normalizeAssetId(equipment.assetId);
    if (normalizedId.isEmpty) {
      throw ArgumentError('Asset ID cannot be empty.');
    }

    final exists = await assetExists(normalizedId);
    if (exists) {
      throw StateError('Asset ID "$normalizedId" already exists.');
    }

    final cleanEquipment = equipment.copyWith(assetId: normalizedId);
    final noteText = initialNote.trim().isEmpty
        ? 'Asset registered in facility logbook.'
        : initialNote.trim();

    if (_useLocalFallback) {
      _localLogSequence++;
      final log = MaintenanceLog(
        logId: 'LOG-$_localLogSequence',
        previousStatus: cleanEquipment.status,
        newStatus: cleanEquipment.status,
        note: noteText,
        technicianName: cleanEquipment.updatedBy,
        createdAt: cleanEquipment.lastInspectedAt,
      );
      _localEquipment[normalizedId] = cleanEquipment;
      _localLogs[normalizedId] = <MaintenanceLog>[log];
      _notifyLocalListeners();
      return;
    }

    final batch = _firestore.batch();
    final equipmentDoc = _equipmentRef.doc(normalizedId);
    final logDoc = _logsRef(normalizedId).doc();

    batch.set(equipmentDoc, <String, dynamic>{
      'assetId': normalizedId,
      'name': cleanEquipment.name,
      'roomLocation': cleanEquipment.roomLocation,
      'status': cleanEquipment.status.label,
      'lastInspectedAt': FieldValue.serverTimestamp(),
      'updatedBy': cleanEquipment.updatedBy,
    });

    batch.set(logDoc, <String, dynamic>{
      'logId': logDoc.id,
      'previousStatus': cleanEquipment.status.label,
      'newStatus': cleanEquipment.status.label,
      'note': noteText,
      'technicianName': cleanEquipment.updatedBy,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  /// Updates equipment metadata and appends a log entry if the status changed.
  Future<void> updateEquipmentMetadata({
    required Equipment updated,
    required EquipmentStatus previousStatus,
    required String technicianName,
  }) async {
    final normalizedId = Equipment.normalizeAssetId(updated.assetId);
    final now = DateTime.now();
    final statusChanged = previousStatus != updated.status;

    if (_useLocalFallback) {
      _localEquipment[normalizedId] = updated.copyWith(
        assetId: normalizedId,
        lastInspectedAt: now,
        updatedBy: technicianName,
      );
      if (statusChanged) {
        _localLogSequence++;
        final list = _localLogs.putIfAbsent(
          normalizedId,
          () => <MaintenanceLog>[],
        );
        list.insert(
          0,
          MaintenanceLog(
            logId: 'LOG-$_localLogSequence',
            previousStatus: previousStatus,
            newStatus: updated.status,
            note: 'Status updated from equipment configuration.',
            technicianName: technicianName,
            createdAt: now,
          ),
        );
      }
      _notifyLocalListeners();
      return;
    }

    final batch = _firestore.batch();
    final equipmentDoc = _equipmentRef.doc(normalizedId);
    batch.update(equipmentDoc, <String, dynamic>{
      'name': updated.name,
      'roomLocation': updated.roomLocation,
      'status': updated.status.label,
      'lastInspectedAt': FieldValue.serverTimestamp(),
      'updatedBy': technicianName,
    });

    if (statusChanged) {
      final logDoc = _logsRef(normalizedId).doc();
      batch.set(logDoc, <String, dynamic>{
        'logId': logDoc.id,
        'previousStatus': previousStatus.label,
        'newStatus': updated.status.label,
        'note': 'Status updated from equipment configuration.',
        'technicianName': technicianName,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    await batch.commit();
  }

  /// Atomically updates `equipment/{assetId}` and inserts a new document in
  /// `equipment/{assetId}/maintenance_logs/{logId}` in a single `WriteBatch`.
  Future<void> logInspectionAtomic({
    required String assetId,
    required EquipmentStatus previousStatus,
    required EquipmentStatus newStatus,
    required String note,
    required String technicianName,
  }) async {
    final normalizedId = Equipment.normalizeAssetId(assetId);
    final cleanNote = note.trim();
    final cleanTech = technicianName.trim();

    if (_useLocalFallback) {
      final current = _localEquipment[normalizedId];
      if (current == null) {
        throw StateError('Asset "$normalizedId" not found.');
      }
      final now = DateTime.now();
      _localLogSequence++;
      final logEntry = MaintenanceLog(
        logId: 'LOG-$_localLogSequence',
        previousStatus: previousStatus,
        newStatus: newStatus,
        note: cleanNote.isEmpty
            ? 'Routine inspection completed; status confirmed ${newStatus.label}.'
            : cleanNote,
        technicianName: cleanTech,
        createdAt: now,
      );

      _localEquipment[normalizedId] = current.copyWith(
        status: newStatus,
        lastInspectedAt: now,
        updatedBy: cleanTech,
      );
      final logs = _localLogs.putIfAbsent(
        normalizedId,
        () => <MaintenanceLog>[],
      );
      logs.insert(0, logEntry);
      _notifyLocalListeners();
      return;
    }

    final WriteBatch batch = _firestore.batch();
    final equipmentDoc = _equipmentRef.doc(normalizedId);
    final logDoc = _logsRef(normalizedId).doc();

    batch.update(equipmentDoc, <String, dynamic>{
      'status': newStatus.label,
      'lastInspectedAt': FieldValue.serverTimestamp(),
      'updatedBy': cleanTech,
    });

    batch.set(logDoc, <String, dynamic>{
      'logId': logDoc.id,
      'previousStatus': previousStatus.label,
      'newStatus': newStatus.label,
      'note': cleanNote.isEmpty
          ? 'Routine inspection completed; status confirmed ${newStatus.label}.'
          : cleanNote,
      'technicianName': cleanTech,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  void dispose() {
    _localChangeController.close();
  }
}
