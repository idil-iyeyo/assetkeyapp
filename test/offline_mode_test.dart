// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #4, #6.
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/main.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/models/offline_queue_item.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/screens/account_gate_screen.dart';
import 'package:assetkeyapp/screens/add_edit_equipment_screen.dart';
import 'package:assetkeyapp/screens/admin_members_screen.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/screens/login_screen.dart';
import 'package:assetkeyapp/screens/main_shell_screen.dart';
import 'package:assetkeyapp/screens/offline_gate_screen.dart';
import 'package:assetkeyapp/screens/sync_center_screen.dart';
import 'package:assetkeyapp/screens/update_status_screen.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/services/connectivity_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';
import 'package:assetkeyapp/services/local_cache_store.dart';
import 'package:assetkeyapp/services/nfc_service.dart';
import 'package:assetkeyapp/services/offline_sync_service.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  const orgId = AppConfig.defaultOrgId;
  const techActor = ActorSnapshot(
    uid: 'local-tech-104',
    fullName: 'Ali Rahman',
    staffId: 'TECH-104',
    role: MemberRole.technician,
  );
  const peerActor = ActorSnapshot(
    uid: 'local-tech-208',
    fullName: 'Siti Nurhaliza',
    staffId: 'TECH-208',
    role: MemberRole.technician,
  );

  AppUser buildTechUser() => AppUser(
    uid: 'local-tech-104',
    fullName: 'Ali Rahman',
    staffId: 'TECH-104',
    email: 'tech104@facility.local',
    activeOrgId: orgId,
    orgIds: const <String>[orgId],
    createdAt: DateTime(2026, 1, 15, 8, 0),
  );

  OrgMember buildMember({
    MembershipStatus status = MembershipStatus.approved,
    MemberRole role = MemberRole.technician,
  }) => OrgMember(
    uid: 'local-tech-104',
    orgId: orgId,
    fullName: 'Ali Rahman',
    staffId: 'TECH-104',
    email: 'tech104@facility.local',
    role: role,
    status: status,
    requestedAt: DateTime(2026, 1, 15, 8, 0),
    reviewedAt: status == MembershipStatus.pending
        ? null
        : DateTime(2026, 1, 15, 9, 0),
    reviewedByUid: status == MembershipStatus.pending
        ? null
        : 'local-admin-001',
    reviewedByName: status == MembershipStatus.pending ? null : 'Dr. Maya Lin',
  );

  AuthSession buildSession(AppUser user) => AuthSession(
    uid: user.uid,
    email: user.email,
    emailVerified: true,
    profile: user,
    activeOrgId: orgId,
  );

  group('Offline domain models & LocalCacheStore unit tests', () {
    test('MaintenanceLog keeps 14 keys normally and adds offlineRecordedAt as optional 15th key', () {
      final syncedTime = DateTime(2026, 6, 15, 16, 30);
      final recordedTime = DateTime(2026, 6, 15, 10, 15);

      final onlineLog = MaintenanceLog(
        logId: 'LOG-1',
        assetId: 'PC-01',
        equipmentName: 'Scope',
        actionType: MaintenanceActionType.inspection,
        previousStatus: EquipmentStatus.working,
        newStatus: EquipmentStatus.working,
        note: 'Nominal',
        performedByUid: techActor.uid,
        performedByName: techActor.fullName,
        performedByStaffId: techActor.staffId,
        performedByRole: techActor.role,
        createdAt: syncedTime,
      );
      final onlineMap = onlineLog.toMap();
      expect(onlineMap.length, 14);
      expect(onlineMap.containsKey('offlineRecordedAt'), isFalse);
      expect(onlineMap.containsKey('isPendingSync'), isFalse);
      expect(onlineMap.containsKey('hasSyncConflict'), isFalse);

      final offlineLog = onlineLog.copyWith(
        actionType: MaintenanceActionType.offlineNote,
        offlineRecordedAt: recordedTime,
        isPendingSync: true,
        hasSyncConflict: true,
      );
      final offlineMap = offlineLog.toMap();
      expect(offlineMap.length, 15);
      expect(offlineMap['actionType'], 'offline_note');
      expect(offlineMap.containsKey('offlineRecordedAt'), isTrue);
      expect(offlineMap.containsKey('isPendingSync'), isFalse);
      expect(offlineMap.containsKey('hasSyncConflict'), isFalse);

      final decoded = MaintenanceLog.fromMap(
        offlineLog.toCacheMap(),
        docId: 'LOG-1',
      );
      expect(decoded.actionType, MaintenanceActionType.offlineNote);
      expect(decoded.offlineRecordedAt, recordedTime);
      expect(decoded.createdAt, syncedTime);
      expect(decoded.isPendingSync, isFalse);
    });

    test('OfflineQueueItem and OfflineConflictSnapshot round-trip JSON cleanly', () {
      final now = DateTime(2026, 6, 15, 11, 0);
      final baseline = DateTime(2026, 6, 15, 9, 0);
      final serverEq = Equipment(
        assetId: 'PC-01',
        orgId: orgId,
        name: 'Digital Storage Oscilloscope',
        roomLocation: 'Lab B-204',
        status: EquipmentStatus.broken,
        lastInspectedAt: DateTime(2026, 6, 15, 10, 30),
        updatedByUid: peerActor.uid,
        updatedByName: peerActor.fullName,
        updatedByStaffId: peerActor.staffId,
        updatedByRole: peerActor.role,
      );

      final item = OfflineQueueItem(
        queueId: 'OFF-1',
        orgId: orgId,
        uid: techActor.uid,
        type: OfflineMutationType.logInspection,
        assetId: 'pc-01',
        equipmentName: 'Digital Storage Oscilloscope',
        roomLocation: 'Lab B-204',
        previousStatus: EquipmentStatus.working,
        newStatus: EquipmentStatus.needsService,
        note: 'Probe drift noticed offline.',
        actor: techActor,
        recordedAt: now,
        baselineLastInspectedAt: baseline,
        status: OfflineSyncStatus.conflict,
        conflict: OfflineConflictSnapshot(
          reason: OfflineConflictReason.concurrentUpdate,
          detectedAt: now,
          serverEquipment: serverEq,
          message: 'Peer updated first.',
        ),
      );

      final decoded = OfflineQueueItem.fromJson(item.toJson());
      expect(decoded.queueId, 'OFF-1');
      expect(decoded.assetId, 'PC-01');
      expect(decoded.type, OfflineMutationType.logInspection);
      expect(decoded.status, OfflineSyncStatus.conflict);
      expect(decoded.baselineLastInspectedAt, baseline);
      expect(decoded.conflict?.reason, OfflineConflictReason.concurrentUpdate);
      expect(decoded.conflict?.serverEquipment?.status, EquipmentStatus.broken);
      expect(decoded.actor.displayLabel, 'Ali Rahman · TECH-104');
    });

    test('LocalCacheStore caches entities, deduplicates logs, caps at maxCachedLogsPerOrg, and stores outbox', () async {
      final cache = LocalCacheStore.inMemory();
      final user = buildTechUser();
      final member = buildMember();
      await cache.saveUserProfile(user);
      await cache.saveOrgMember(member);
      expect(cache.readUserProfile(user.uid)?.staffId, 'TECH-104');
      expect(cache.readOrgMember(orgId, user.uid)?.status, MembershipStatus.approved);

      final syncTime = DateTime(2026, 6, 15, 12, 0);
      await cache.saveEquipmentSnapshot(
        orgId,
        <Equipment>[
          Equipment(
            assetId: 'PC-01',
            orgId: orgId,
            name: 'Scope',
            roomLocation: 'Lab 1',
            status: EquipmentStatus.working,
            lastInspectedAt: syncTime,
            updatedByUid: techActor.uid,
            updatedByName: techActor.fullName,
            updatedByStaffId: techActor.staffId,
            updatedByRole: techActor.role,
          ),
        ],
        syncTime,
      );
      final eqSnap = cache.readEquipmentSnapshot(orgId);
      expect(eqSnap.items, hasLength(1));
      expect(eqSnap.lastSyncedAt, syncTime);

      // Generate > maxCachedLogsPerOrg logs with duplicates
      final baseTime = DateTime(2026, 1, 1);
      final batch1 = List<MaintenanceLog>.generate(
        AppConfig.maxCachedLogsPerOrg + 20,
        (i) => MaintenanceLog(
          logId: 'LOG-$i',
          orgId: orgId,
          assetId: 'PC-01',
          equipmentName: 'Scope',
          previousStatus: EquipmentStatus.working,
          newStatus: EquipmentStatus.working,
          note: 'Entry $i',
          performedByUid: techActor.uid,
          performedByName: techActor.fullName,
          performedByStaffId: techActor.staffId,
          performedByRole: techActor.role,
          createdAt: baseTime.add(Duration(minutes: i)),
        ),
      );
      await cache.mergeMaintenanceLogs(orgId, batch1);
      final duplicate = batch1.last;
      final merged = await cache.mergeMaintenanceLogs(orgId, <MaintenanceLog>[
        duplicate,
      ]);
      expect(merged.length, AppConfig.maxCachedLogsPerOrg);
      expect(merged.first.logId, duplicate.logId);

      // Outbox round-trip and clearing
      final queueItem = OfflineQueueItem(
        queueId: 'OFF-99',
        orgId: orgId,
        uid: techActor.uid,
        type: OfflineMutationType.createEquipment,
        assetId: 'OSC-99',
        equipmentName: 'Bench Meter',
        roomLocation: 'Lab 3',
        previousStatus: EquipmentStatus.working,
        newStatus: EquipmentStatus.working,
        note: '',
        actor: techActor,
        recordedAt: syncTime,
      );
      await cache.saveOutbox(orgId, techActor.uid, <OfflineQueueItem>[queueItem]);
      expect(cache.readOutbox(orgId, techActor.uid), hasLength(1));
      await cache.saveOutbox(orgId, techActor.uid, <OfflineQueueItem>[]);
      expect(cache.readOutbox(orgId, techActor.uid), isEmpty);
    });
  });

  group('Offline mode widget & sync flows', () {
    testWidgets(
      'Signed-out offline shows OfflineGateScreen and auto-redirects to LoginScreen on reconnect',
      (WidgetTester tester) async {
        final firestoreService = FirestoreService(useLocalFallback: true);
        final connectivity = ConnectivityService(
          initialOnline: false,
          enableLiveMonitoring: false,
        );
        final cache = LocalCacheStore.inMemory();
        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
          localCacheStore: cache,
          connectivityService: connectivity,
        );

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: NfcService(),
            firebaseConfigured: false,
            connectivityService: connectivity,
            localCacheStore: cache,
          ),
        );

        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();

        expect(find.byType(OfflineGateScreen), findsOneWidget);
        expect(find.text("You're offline"), findsOneWidget);
        expect(
          find.text('Please connect to the internet\nand try again.'),
          findsOneWidget,
        );

        // Retry while still offline gives feedback and stays on OfflineGateScreen
        await tester.tap(find.widgetWithText(ElevatedButton, 'Try Again'));
        await tester.pumpAndSettle();
        expect(
          find.text('Still offline — check Wi-Fi or mobile data.'),
          findsOneWidget,
        );
        expect(find.byType(OfflineGateScreen), findsOneWidget);

        // Reconnect auto-redirects to LoginScreen
        connectivity.setSimulatedOnline(true);
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(OfflineGateScreen), findsNothing);
      },
    );

    testWidgets(
      'Approved cached user enters MainShellScreen offline; pending/suspended cached users stay gated',
      (WidgetTester tester) async {
        final firestoreService = FirestoreService(useLocalFallback: true);
        final connectivity = ConnectivityService(
          initialOnline: false,
          enableLiveMonitoring: false,
        );
        final cache = LocalCacheStore.inMemory();
        final user = buildTechUser();
        await cache.saveUserProfile(user);
        await cache.saveOrgMember(buildMember(status: MembershipStatus.approved));

        final cachedTime = DateTime.now().subtract(const Duration(minutes: 15));
        await cache.saveEquipmentSnapshot(
          orgId,
          <Equipment>[
            Equipment(
              assetId: 'PC-01',
              orgId: orgId,
              name: 'Cached Oscilloscope',
              roomLocation: 'Lab Room B-204',
              status: EquipmentStatus.needsService,
              lastInspectedAt: cachedTime,
              updatedByUid: techActor.uid,
              updatedByName: techActor.fullName,
              updatedByStaffId: techActor.staffId,
              updatedByRole: techActor.role,
            ),
          ],
          cachedTime,
        );
        await cache.mergeMaintenanceLogs(orgId, <MaintenanceLog>[
          MaintenanceLog(
            logId: 'CACHE-LOG-1',
            orgId: orgId,
            assetId: 'PC-01',
            equipmentName: 'Cached Oscilloscope',
            previousStatus: EquipmentStatus.working,
            newStatus: EquipmentStatus.needsService,
            note: 'Cached inspection note visible offline.',
            performedByUid: techActor.uid,
            performedByName: techActor.fullName,
            performedByStaffId: techActor.staffId,
            performedByRole: techActor.role,
            createdAt: cachedTime,
          ),
        ]);

        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
          localCacheStore: cache,
          connectivityService: connectivity,
        );
        authService.restoreLocalSession(buildSession(user));

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: NfcService(),
            firebaseConfigured: false,
            connectivityService: connectivity,
            localCacheStore: cache,
          ),
        );

        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();

        expect(find.byType(MainShellScreen), findsOneWidget);
        expect(find.textContaining('OFFLINE MODE · Cached data'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Cached inspection note visible offline.'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text('Cached inspection note visible offline.'),
          findsOneWidget,
        );

        // Now verify a suspended cached member remains locked on AccountGateScreen
        final suspendedFirestore = FirestoreService(useLocalFallback: true);
        final suspendedCache = LocalCacheStore.inMemory();
        final suspendedUser = AppUser(
          uid: 'offline-suspended-999',
          fullName: 'Suspended Tech',
          staffId: 'TECH-999',
          email: 'suspended999@facility.local',
          activeOrgId: orgId,
          orgIds: const <String>[orgId],
          createdAt: DateTime(2026, 1, 15, 8, 0),
        );
        await suspendedCache.saveUserProfile(suspendedUser);
        await suspendedCache.saveOrgMember(
          OrgMember(
            uid: suspendedUser.uid,
            orgId: orgId,
            fullName: suspendedUser.fullName,
            staffId: suspendedUser.staffId,
            email: suspendedUser.email,
            role: MemberRole.technician,
            status: MembershipStatus.suspended,
            requestedAt: DateTime(2026, 1, 15, 8, 0),
            statusReason: 'Badge expired.',
          ),
        );
        final suspendedAuth = AuthService(
          firestoreService: suspendedFirestore,
          useLocalFallback: true,
          localCacheStore: suspendedCache,
          connectivityService: connectivity,
        );
        suspendedAuth.restoreLocalSession(buildSession(suspendedUser));

        await tester.pumpWidget(
          AssetKeyApp(
            key: const ValueKey('suspended-offline-app'),
            firestoreService: suspendedFirestore,
            authService: suspendedAuth,
            nfcService: NfcService(),
            firebaseConfigured: false,
            connectivityService: connectivity,
            localCacheStore: suspendedCache,
          ),
        );
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(find.byType(AccountGateScreen), findsOneWidget);
        expect(find.text('Account Access Revoked'), findsOneWidget);
        expect(find.byType(MainShellScreen), findsNothing);
      },
    );

    testWidgets(
      'Offline Add New Asset + follow-up inspection coalesce and auto-sync cleanly on reconnect',
      (WidgetTester tester) async {
        final firestoreService = FirestoreService(useLocalFallback: true);
        final connectivity = ConnectivityService(
          initialOnline: false,
          enableLiveMonitoring: false,
        );
        final cache = LocalCacheStore.inMemory();
        final user = buildTechUser();
        await cache.saveUserProfile(user);
        await cache.saveOrgMember(buildMember());

        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
          localCacheStore: cache,
          connectivityService: connectivity,
        );
        authService.restoreLocalSession(buildSession(user));

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: NfcService(),
            firebaseConfigured: false,
            connectivityService: connectivity,
            localCacheStore: cache,
          ),
        );

        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();

        // Go to Directory -> Add Asset offline
        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add Asset'));
        await tester.pumpAndSettle();
        expect(find.byType(AddEditEquipmentScreen), findsOneWidget);
        expect(
          find.textContaining('NFC tag writing works offline'),
          findsOneWidget,
        );
        expect(find.text('Write ID to NFC Tag'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Asset ID'),
          'osc-77',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Equipment Name'),
          'Field Spectrum Analyzer',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Room Location'),
          'RF Lab D-101',
        );
        await tester.ensureVisible(find.text('Save Offline'));
        await tester.tap(find.text('Save Offline'));
        await tester.pumpAndSettle();

        // Optimistically visible in Directory with PENDING SYNC badge
        expect(find.text('OSC-77'), findsOneWidget);
        expect(find.text('PENDING SYNC'), findsWidgets);
        expect(
          find.textContaining('1 change queued for auto-sync'),
          findsOneWidget,
        );

        // Open OSC-77 offline & log a follow-up inspection
        ScaffoldMessenger.of(
          tester.element(find.byType(MainShellScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('OSC-77'));
        await tester.tap(find.text('OSC-77'));
        await tester.pumpAndSettle();
        expect(find.byType(EquipmentDetailsScreen), findsOneWidget);
        expect(
          find.text('PENDING SYNC · SAVED ON THIS DEVICE'),
          findsOneWidget,
        );

        await tester.tap(find.text('Update Status / Log Issue'));
        await tester.pumpAndSettle();
        expect(find.byType(UpdateStatusScreen), findsOneWidget);
        await tester.ensureVisible(find.text('Needs Service'));
        await tester.tap(find.text('Needs Service'));
        await tester.pump();
        await tester.enterText(
          find.byType(TextFormField),
          'Battery pack holds only 45 minutes.',
        );
        await tester.ensureVisible(find.text('Save Log Entry'));
        await tester.tap(find.text('Save Log Entry'));
        await tester.pumpAndSettle();

        // Both entries queued in outbox
        expect(cache.readOutbox(orgId, user.uid), hasLength(2));

        // Reconnect -> FIFO auto-sync commits both cleanly with offlineRecordedAt
        connectivity.setSimulatedOnline(true);
        await tester.pump();
        await tester.pumpAndSettle();

        expect(cache.readOutbox(orgId, user.uid), isEmpty);
        final syncedAsset = await firestoreService.getEquipmentById(
          orgId,
          'OSC-77',
        );
        expect(syncedAsset, isNotNull);
        expect(syncedAsset!.status, EquipmentStatus.needsService);

        final allLogs = await firestoreService.fetchMaintenanceLogsDelta(orgId);
        final logs = allLogs.where((l) => l.assetId == 'OSC-77').toList();
        expect(logs, hasLength(2));
        expect(logs.every((l) => l.offlineRecordedAt != null), isTrue);
      },
    );

    test('OfflineSyncService resolves concurrentUpdate via Keep Server & Log Note and Apply My Status', () async {
      final firestoreService = FirestoreService(useLocalFallback: true);
      final cache = LocalCacheStore.inMemory();
      final connectivity = ConnectivityService(
        initialOnline: false,
        enableLiveMonitoring: false,
      );
      final syncService = OfflineSyncService(
        firestoreService: firestoreService,
        localCacheStore: cache,
        connectivityService: connectivity,
      );
      syncService.syncAuthContext(
        isApproved: true,
        orgId: orgId,
        uid: techActor.uid,
        actor: techActor,
      );

      // Enqueue offline inspection with a baseline older than the server's newer update
      final staleBaseline = DateTime.now().subtract(const Duration(minutes: 15));
      await syncService.enqueueInspection(
        assetId: 'PC-01',
        equipmentName: 'Digital Storage Oscilloscope',
        roomLocation: 'Lab Room B-204',
        previousStatus: EquipmentStatus.needsService,
        newStatus: EquipmentStatus.working,
        note: 'Recalibrated locally offline.',
        actor: techActor,
        baselineLastInspectedAt: staleBaseline,
      );

      // Teammate updates PC-01 to Broken on server while user was offline
      await firestoreService.logInspectionAtomic(
        orgId: orgId,
        assetId: 'PC-01',
        equipmentName: 'Digital Storage Oscilloscope',
        previousStatus: EquipmentStatus.needsService,
        newStatus: EquipmentStatus.broken,
        note: 'Power rail shorted on bench.',
        actor: peerActor,
      );

      // Reconnect triggers conflict pause (does NOT overwrite server Broken status)
      connectivity.setSimulatedOnline(true);
      await syncService.syncPendingQueue();
      expect(syncService.hasConflicts, isTrue);
      expect(
        syncService.conflictItems.first.conflict?.reason,
        OfflineConflictReason.concurrentUpdate,
      );
      final stillBroken = await firestoreService.getEquipmentById(orgId, 'PC-01');
      expect(stillBroken!.status, EquipmentStatus.broken);

      // Resolution A: Keep Server & Log Note creates immutable offline_note without changing status
      final conflictId = syncService.conflictItems.first.queueId;
      final noteOutcome = await syncService.resolveKeepServerAndLogNote(conflictId);
      expect(noteOutcome.synced, isTrue);
      expect(syncService.totalUnsyncedCount, 0);

      final afterNoteEq = await firestoreService.getEquipmentById(orgId, 'PC-01');
      expect(afterNoteEq!.status, EquipmentStatus.broken);
      final pcLogs = await firestoreService.watchMaintenanceLogs(orgId, 'PC-01').first;
      expect(
        pcLogs.any(
          (l) =>
              l.actionType == MaintenanceActionType.offlineNote &&
              l.note == 'Recalibrated locally offline.' &&
              l.offlineRecordedAt != null,
        ),
        isTrue,
      );

      // Resolution B: Apply My Status overrides server status
      connectivity.setSimulatedOnline(false);
      await syncService.enqueueInspection(
        assetId: 'PC-01',
        equipmentName: 'Digital Storage Oscilloscope',
        roomLocation: 'Lab Room B-204',
        previousStatus: EquipmentStatus.broken,
        newStatus: EquipmentStatus.working,
        note: 'Replaced power rail module offline.',
        actor: techActor,
        baselineLastInspectedAt: staleBaseline,
      );
      connectivity.setSimulatedOnline(true);
      await syncService.syncPendingQueue();
      expect(syncService.hasConflicts, isTrue);

      final secondConflictId = syncService.conflictItems.first.queueId;
      final overrideOutcome = await syncService.resolveApplyMyStatus(
        secondConflictId,
      );
      expect(overrideOutcome.synced, isTrue);
      final afterOverrideEq = await firestoreService.getEquipmentById(
        orgId,
        'PC-01',
      );
      expect(afterOverrideEq!.status, EquipmentStatus.working);
      syncService.dispose();
    });

    test('Duplicate Asset ID conflict renames asset and re-targets dependent offline inspection', () async {
      final firestoreService = FirestoreService(useLocalFallback: true);
      final cache = LocalCacheStore.inMemory();
      final connectivity = ConnectivityService(
        initialOnline: false,
        enableLiveMonitoring: false,
      );
      final syncService = OfflineSyncService(
        firestoreService: firestoreService,
        localCacheStore: cache,
        connectivityService: connectivity,
      );
      syncService.syncAuthContext(
        isApproved: true,
        orgId: orgId,
        uid: techActor.uid,
        actor: techActor,
      );

      // User adds OSC-11 offline and logs a follow-up inspection on OSC-11
      await syncService.enqueueCreateEquipment(
        assetId: 'OSC-11',
        name: 'Portable Scope',
        roomLocation: 'Bay 5',
        initialStatus: EquipmentStatus.working,
        actor: techActor,
      );
      await syncService.enqueueInspection(
        assetId: 'OSC-11',
        equipmentName: 'Portable Scope',
        roomLocation: 'Bay 5',
        previousStatus: EquipmentStatus.working,
        newStatus: EquipmentStatus.needsService,
        note: 'Needs BNC adapter.',
        actor: techActor,
      );

      // Meanwhile teammate registers OSC-11 on server
      await firestoreService.createEquipment(
        orgId: orgId,
        equipment: Equipment(
          assetId: 'OSC-11',
          orgId: orgId,
          name: 'Server Existing Scope',
          roomLocation: 'Bay 2',
          status: EquipmentStatus.working,
          lastInspectedAt: DateTime.now(),
          updatedByUid: peerActor.uid,
          updatedByName: peerActor.fullName,
          updatedByStaffId: peerActor.staffId,
          updatedByRole: peerActor.role,
        ),
        actor: peerActor,
        initialNote: 'Registered online first.',
      );

      connectivity.setSimulatedOnline(true);
      await syncService.syncPendingQueue();
      expect(syncService.conflictCount, 1);
      expect(syncService.pendingCount, 1);
      expect(
        syncService.conflictItems.first.conflict?.reason,
        OfflineConflictReason.duplicateAssetId,
      );

      final conflictId = syncService.conflictItems.first.queueId;
      final renamedOutcome = await syncService.resolveRenameDuplicateAsset(
        queueId: conflictId,
        newAssetId: 'OSC-12',
      );
      expect(renamedOutcome.synced, isTrue);

      // Allow follow-up auto-sync of re-targeted inspection to complete
      await Future<void>.delayed(Duration.zero);
      await syncService.syncPendingQueue();

      expect(syncService.totalUnsyncedCount, 0);
      final server11 = await firestoreService.getEquipmentById(orgId, 'OSC-11');
      final server12 = await firestoreService.getEquipmentById(orgId, 'OSC-12');
      expect(server11!.name, 'Server Existing Scope');
      expect(server12, isNotNull);
      expect(server12!.name, 'Portable Scope');
      expect(server12.status, EquipmentStatus.needsService);
      syncService.dispose();
    });

    testWidgets(
      'Online-only guardrails disable Edit, Archive, and Admin Member actions while offline',
      (WidgetTester tester) async {
        final firestoreService = FirestoreService(useLocalFallback: true);
        final connectivity = ConnectivityService(
          initialOnline: false,
          enableLiveMonitoring: false,
        );
        final cache = LocalCacheStore.inMemory();
        final adminUser = AppUser(
          uid: 'local-admin-001',
          fullName: 'Dr. Maya Lin',
          staffId: 'ADMIN-001',
          email: 'admin@facility.local',
          activeOrgId: orgId,
          orgIds: const <String>[orgId],
          createdAt: DateTime(2026, 1, 5, 8, 0),
        );
        await cache.saveUserProfile(adminUser);
        await cache.saveOrgMember(
          OrgMember(
            uid: 'local-admin-001',
            orgId: orgId,
            fullName: 'Dr. Maya Lin',
            staffId: 'ADMIN-001',
            email: 'admin@facility.local',
            role: MemberRole.admin,
            status: MembershipStatus.approved,
            requestedAt: DateTime(2026, 1, 5, 8, 0),
          ),
        );

        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
          localCacheStore: cache,
          connectivityService: connectivity,
        );
        authService.restoreLocalSession(buildSession(adminUser));

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: NfcService(),
            firebaseConfigured: false,
            connectivityService: connectivity,
            localCacheStore: cache,
          ),
        );

        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();

        // AdminMembersScreen shows offline banner and disables Approve button
        await tester.tap(find.byTooltip('Team & Approvals'));
        await tester.pumpAndSettle();
        expect(find.byType(AdminMembersScreen), findsOneWidget);
        expect(
          find.textContaining('Team approvals and role changes require'),
          findsOneWidget,
        );
        final approveBtn = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Approve').first,
        );
        expect(approveBtn.onPressed, isNull);

        // EquipmentDetailsScreen disables Edit & Archive buttons offline
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('PC-01'));
        await tester.tap(find.text('PC-01'));
        await tester.pumpAndSettle();
        final editButton = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Edit Equipment Details'),
        );
        expect(editButton.onPressed, isNull);
        final archiveIcon = tester.widget<IconButton>(
          find.ancestor(
            of: find.byIcon(Icons.archive_outlined),
            matching: find.byType(IconButton),
          ),
        );
        expect(archiveIcon.onPressed, isNull);
        expect(
          find.text(
            'Editing, archiving, and deletion actions require an internet connection.',
          ),
          findsOneWidget,
        );
        final deleteButton = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Delete Equipment'),
        );
        expect(deleteButton.onPressed, isNull);

        // ProfileScreen disables Delete Account offline
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Delete Account'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        final deleteAccountBtn = tester.widget<OutlinedButton>(
          find.widgetWithText(OutlinedButton, 'Delete Account'),
        );
        expect(deleteAccountBtn.onPressed, isNull);
      },
    );

    test(
      'Offline sync returns targetMissing conflict when asset was soft-deleted on server',
      () async {
        final firestoreService = FirestoreService(useLocalFallback: true);
        final cache = LocalCacheStore.inMemory();
        final connectivity = ConnectivityService(
          initialOnline: false,
          enableLiveMonitoring: false,
        );
        final syncService = OfflineSyncService(
          firestoreService: firestoreService,
          localCacheStore: cache,
          connectivityService: connectivity,
        );
        final admin = (await firestoreService.getMember(
          orgId,
          'local-admin-001',
        ))!;
        final tech = (await firestoreService.getMember(
          orgId,
          'local-tech-104',
        ))!;
        final baseline = (await firestoreService.getEquipmentById(
          orgId,
          'AC-01',
        ))!;

        syncService.syncAuthContext(
          isApproved: true,
          orgId: orgId,
          uid: tech.uid,
          actor: tech.toActorSnapshot(),
        );

        await syncService.enqueueInspection(
          assetId: 'AC-01',
          equipmentName: baseline.name,
          roomLocation: baseline.roomLocation,
          previousStatus: baseline.status,
          newStatus: EquipmentStatus.needsService,
          note: 'Belt squeal heard offline',
          actor: tech.toActorSnapshot(),
          baselineLastInspectedAt: baseline.lastInspectedAt,
        );

        // Admin deletes AC-01 on the server while tech is offline
        await firestoreService.deleteEquipment(
          orgId: orgId,
          assetId: 'AC-01',
          adminActor: admin.toActorSnapshot(),
          reason: 'Decommissioned unit',
        );

        // Tech reconnects -> item pauses as targetMissing conflict
        connectivity.setSimulatedOnline(true);
        await syncService.syncPendingQueue();
        expect(syncService.conflictItems, hasLength(1));
        expect(
          syncService.conflictItems.first.conflict?.reason,
          OfflineConflictReason.targetMissing,
        );

        // Force-applying status must still NOT mutate the deleted asset
        final outcome = await syncService.resolveApplyMyStatus(
          syncService.conflictItems.first.queueId,
        );
        expect(outcome.synced, isFalse);
        expect(outcome.conflictReason, OfflineConflictReason.targetMissing);

        final stillDeleted = await firestoreService.getEquipmentById(
          orgId,
          'AC-01',
        );
        expect(stillDeleted!.isDeleted, isTrue);
        expect(stillDeleted.status, baseline.status);
      },
    );

    testWidgets(
      'Narrow 360x640 @ 1.35x text scale renders OfflineGateScreen, OfflineSyncBanner, and SyncCenterScreen without overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 1.35;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final firestoreService = FirestoreService(useLocalFallback: true);
        final connectivity = ConnectivityService(
          initialOnline: false,
          enableLiveMonitoring: false,
        );
        final cache = LocalCacheStore.inMemory();
        final user = buildTechUser();
        await cache.saveUserProfile(user);
        await cache.saveOrgMember(buildMember());

        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
          localCacheStore: cache,
          connectivityService: connectivity,
        );

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: NfcService(),
            firebaseConfigured: false,
            connectivityService: connectivity,
            localCacheStore: cache,
          ),
        );

        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(find.byType(OfflineGateScreen), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Seed a pre-existing conflict in outbox & restore session
        final serverEq = Equipment(
          assetId: 'PC-01',
          orgId: orgId,
          name: 'Digital Storage Oscilloscope',
          roomLocation: 'Lab Room B-204',
          status: EquipmentStatus.broken,
          lastInspectedAt: DateTime.now(),
          updatedByUid: peerActor.uid,
          updatedByName: peerActor.fullName,
          updatedByStaffId: peerActor.staffId,
          updatedByRole: peerActor.role,
        );
        await cache.saveOutbox(orgId, user.uid, <OfflineQueueItem>[
          OfflineQueueItem(
            queueId: 'OFF-CONFLICT-1',
            orgId: orgId,
            uid: user.uid,
            type: OfflineMutationType.logInspection,
            assetId: 'PC-01',
            equipmentName: 'Digital Storage Oscilloscope',
            roomLocation: 'Lab Room B-204',
            previousStatus: EquipmentStatus.needsService,
            newStatus: EquipmentStatus.working,
            note: 'Checked probe calibration offline.',
            actor: techActor,
            recordedAt: DateTime.now().subtract(const Duration(minutes: 20)),
            status: OfflineSyncStatus.conflict,
            conflict: OfflineConflictSnapshot(
              reason: OfflineConflictReason.concurrentUpdate,
              detectedAt: DateTime.now(),
              serverEquipment: serverEq,
              message: 'Updated by Siti Nurhaliza (TECH-208).',
            ),
          ),
        ]);

        authService.restoreLocalSession(buildSession(user));
        await tester.pumpAndSettle();
        expect(find.byType(MainShellScreen), findsOneWidget);
        expect(find.textContaining('SYNC PAUSED'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Open SyncCenterScreen from banner Resolve button
        await tester.tap(find.text('Resolve'));
        await tester.pumpAndSettle();
        expect(find.byType(SyncCenterScreen), findsOneWidget);
        expect(find.text('YOUR OFFLINE ENTRY'), findsOneWidget);
        expect(find.text('LIVE SERVER RECORD'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
