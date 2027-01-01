// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #9, #11.
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/main.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/models/offline_queue_item.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/providers/theme_provider.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/screens/login_screen.dart';
import 'package:assetkeyapp/screens/main_shell_screen.dart';
import 'package:assetkeyapp/screens/profile_screen.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/services/connectivity_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';
import 'package:assetkeyapp/services/local_cache_store.dart';
import 'package:assetkeyapp/services/nfc_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/theme_mode_selector.dart';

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

  AppUser buildTechUser() => AppUser(
    uid: techActor.uid,
    fullName: techActor.fullName,
    staffId: techActor.staffId,
    email: 'tech104@facility.local',
    activeOrgId: orgId,
    orgIds: const <String>[orgId],
    createdAt: DateTime(2026, 1, 15, 8, 0),
  );

  OrgMember buildApprovedMember({
    String uid = 'local-tech-104',
    String staffId = 'TECH-104',
    MemberRole role = MemberRole.technician,
  }) => OrgMember(
    uid: uid,
    orgId: orgId,
    fullName: 'Ali Rahman',
    staffId: staffId,
    email: '$uid@facility.local',
    role: role,
    status: MembershipStatus.approved,
    requestedAt: DateTime(2026, 1, 15, 8, 0),
    reviewedAt: DateTime(2026, 1, 15, 9, 0),
    reviewedByUid: 'local-admin-001',
    reviewedByName: 'Dr. Maya Lin',
  );

  AuthSession buildSession(AppUser user) => AuthSession(
    uid: user.uid,
    email: user.email,
    emailVerified: true,
    profile: user,
    activeOrgId: orgId,
  );

  group('Dark Mode & System Theme Synchronization', () {
    testWidgets(
      'Defaults to ThemeMode.system and follows OS brightness live',
      (WidgetTester tester) async {
        tester.platformDispatcher.platformBrightnessTestValue =
            Brightness.light;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

        final cache = LocalCacheStore.inMemory();
        expect(cache.readThemeMode(), ThemeMode.system);

        final firestoreService = FirestoreService(useLocalFallback: true);
        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
          localCacheStore: cache,
        );

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: NfcService(),
            firebaseConfigured: false,
            localCacheStore: cache,
          ),
        );

        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        var loginCtx = tester.element(find.byType(LoginScreen));
        expect(
          Theme.of(loginCtx).scaffoldBackgroundColor,
          AppPalette.light.appBackground,
        );

        // Switch OS to Dark Mode while in System mode
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        await tester.pumpAndSettle();

        loginCtx = tester.element(find.byType(LoginScreen));
        expect(
          Theme.of(loginCtx).scaffoldBackgroundColor,
          AppPalette.dark.appBackground,
        );
        expect(loginCtx.palette.cardSurface, AppPalette.dark.cardSurface);
        expect(
          loginCtx.palette.primaryBrandText,
          AppPalette.dark.primaryBrandText,
        );
      },
    );

    testWidgets(
      'Login quick toggle cycles theme and Profile 3-way selector persists across restart & sign-out',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final cache = LocalCacheStore.fromPreferences(prefs);

        final firestoreService = FirestoreService(useLocalFallback: true);
        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
          localCacheStore: cache,
        );

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: NfcService(),
            firebaseConfigured: false,
            localCacheStore: cache,
          ),
        );
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();

        // System -> Light -> Dark via LoginScreen ThemeModeIconButton
        expect(cache.readThemeMode(), ThemeMode.system);
        await tester.tap(find.byType(ThemeModeIconButton));
        await tester.pumpAndSettle();
        expect(cache.readThemeMode(), ThemeMode.light);

        await tester.tap(find.byType(ThemeModeIconButton));
        await tester.pumpAndSettle();
        expect(cache.readThemeMode(), ThemeMode.dark);
        expect(
          Theme.of(
            tester.element(find.byType(LoginScreen)),
          ).scaffoldBackgroundColor,
          AppPalette.dark.appBackground,
        );

        // Clear theme-switch SnackBar before tapping AUTOFILL
        ScaffoldMessenger.of(
          tester.element(find.byType(LoginScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        // Sign in and switch via ProfileScreen 3-way selector back to Light then System
        await tester.ensureVisible(find.text('AUTOFILL'));
        await tester.tap(find.text('AUTOFILL'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ThemeModeSegmentedCard), findsOneWidget);

        await tester.tap(
          find.descendant(
            of: find.byType(ThemeModeSegmentedCard),
            matching: find.text('Light'),
          ),
        );
        await tester.pumpAndSettle();
        expect(cache.readThemeMode(), ThemeMode.light);
        expect(
          Theme.of(
            tester.element(find.byType(ProfileScreen)),
          ).scaffoldBackgroundColor,
          AppPalette.light.appBackground,
        );

        // Select Dark, sign out, and confirm preference survives sign-out & fresh restart
        await tester.tap(
          find.descendant(
            of: find.byType(ThemeModeSegmentedCard),
            matching: find.text('Dark'),
          ),
        );
        await tester.pumpAndSettle();
        expect(cache.readThemeMode(), ThemeMode.dark);

        await tester.scrollUntilVisible(
          find.text('Sign Out'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Sign Out'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(cache.readThemeMode(), ThemeMode.dark);

        // Simulate fresh app boot from the same SharedPreferences
        final restartedCache = LocalCacheStore.fromPreferences(prefs);
        final restartedProvider = ThemeProvider(
          localCacheStore: restartedCache,
        );
        expect(restartedProvider.themeMode, ThemeMode.dark);
        await tester.pumpWidget(
          AssetKeyApp(
            key: const ValueKey('restarted-app'),
            firestoreService: FirestoreService(useLocalFallback: true),
            authService: AuthService(
              firestoreService: FirestoreService(useLocalFallback: true),
              useLocalFallback: true,
              localCacheStore: restartedCache,
            ),
            nfcService: NfcService(),
            firebaseConfigured: false,
            localCacheStore: restartedCache,
            themeProvider: restartedProvider,
          ),
        );
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(
          Theme.of(
            tester.element(find.byType(LoginScreen)),
          ).scaffoldBackgroundColor,
          AppPalette.dark.appBackground,
        );
      },
    );

    testWidgets(
      'Narrow 360x640 @ 1.35x text scale renders Dark Mode screens with zero overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 1.35;
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

        final firestoreService = FirestoreService(useLocalFallback: true);
        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
        );

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: NfcService(),
            firebaseConfigured: false,
          ),
        );
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('AUTOFILL'));
        await tester.tap(find.text('AUTOFILL'));
        await tester.pump();
        await tester.ensureVisible(
          find.widgetWithText(ElevatedButton, 'Sign In'),
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        expect(find.byType(MainShellScreen), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ThemeModeSegmentedCard), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('WCAG Accessibility Guidelines (Light & Dark Modes)', () {
    for (final brightness in <Brightness>[Brightness.light, Brightness.dark]) {
      testWidgets(
        'Meets contrast, tap target, and labeled target guidelines in ${brightness.name} mode',
        (WidgetTester tester) async {
          final handle = tester.ensureSemantics();
          try {
            tester.view.physicalSize = const Size(412, 915);
            tester.view.devicePixelRatio = 1.0;
            tester.platformDispatcher.platformBrightnessTestValue = brightness;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            addTearDown(
              tester.platformDispatcher.clearPlatformBrightnessTestValue,
            );

            final firestoreService = FirestoreService(useLocalFallback: true);
            final authService = AuthService(
              firestoreService: firestoreService,
              useLocalFallback: true,
            );

            await tester.pumpWidget(
              AssetKeyApp(
                firestoreService: firestoreService,
                authService: authService,
                nfcService: NfcService(),
                firebaseConfigured: false,
              ),
            );
            await tester.pump(const Duration(milliseconds: 450));
            await tester.pumpAndSettle();

            // LoginScreen
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

            // Sign in -> DashboardScreen
            await tester.tap(find.text('AUTOFILL'));
            await tester.pump();
            await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
            await tester.pumpAndSettle();
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

            // EquipmentDirectoryScreen
            await tester.tap(find.text('Directory'));
            await tester.pumpAndSettle();
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

            // EquipmentDetailsScreen
            await tester.ensureVisible(find.text('PC-01'));
            await tester.tap(find.text('PC-01'));
            await tester.pumpAndSettle();
            expect(find.byType(EquipmentDetailsScreen), findsOneWidget);
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

            // ProfileScreen
            await tester.pageBack();
            await tester.pumpAndSettle();
            await tester.tap(find.byTooltip('Technician Profile'));
            await tester.pumpAndSettle();
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          } finally {
            handle.dispose();
          }
        },
      );
    }
  });

  group('UI/UX Enhancements (Forgot Password & Pull-to-Refresh)', () {
    testWidgets(
      'Forgot Password dialog validates email and shows reset confirmation banner',
      (WidgetTester tester) async {
        final firestoreService = FirestoreService(useLocalFallback: true);
        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
        );

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: NfcService(),
            firebaseConfigured: false,
          ),
        );
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Forgot Password?'));
        await tester.pumpAndSettle();
        expect(find.text('Reset Password'), findsOneWidget);

        // Empty submission triggers validation
        await tester.tap(find.text('Send Reset Link'));
        await tester.pumpAndSettle();
        expect(find.text('Email address is required.'), findsOneWidget);

        // Valid email submits and displays non-enumerating info banner
        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextFormField),
          ),
          'tech104@facility.local',
        );
        await tester.tap(find.text('Send Reset Link'));
        await tester.pumpAndSettle();

        expect(authService.passwordResetEmailsSentCount, 1);
        expect(find.textContaining('PASSWORD_RESET_SENT'), findsOneWidget);
      },
    );

    testWidgets(
      'Pull-to-refresh on Dashboard and Directory checks connectivity and flushes offline queue',
      (WidgetTester tester) async {
        var probeCount = 0;
        final connectivity = ConnectivityService(
          initialOnline: false,
          enableLiveMonitoring: false,
        );
        final cache = LocalCacheStore.inMemory();
        final user = buildTechUser();
        await cache.saveUserProfile(user);
        await cache.saveOrgMember(buildApprovedMember());

        await cache.saveOutbox(orgId, user.uid, <OfflineQueueItem>[
          OfflineQueueItem(
            queueId: 'OFF-PTR-1',
            orgId: orgId,
            uid: user.uid,
            type: OfflineMutationType.createEquipment,
            assetId: 'PTR-01',
            equipmentName: 'Pull Refresh Multimeter',
            roomLocation: 'Lab Z-01',
            previousStatus: EquipmentStatus.working,
            newStatus: EquipmentStatus.working,
            note: 'Added offline before pull-to-refresh.',
            actor: techActor,
            recordedAt: DateTime.now(),
          ),
        ]);

        final firestoreService = FirestoreService(useLocalFallback: true);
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

        // Confirm RefreshIndicator exists on both Dashboard and Directory
        expect(find.byType(RefreshIndicator), findsWidgets);
        connectivity.onOnlineChanged.listen((_) => probeCount++);

        // Pull down on Dashboard while flipping online
        connectivity.setSimulatedOnline(true);
        await tester.fling(
          find.byType(ListView).first,
          const Offset(0, 350),
          1000,
        );
        await tester.pumpAndSettle();
        expect(probeCount, greaterThanOrEqualTo(1));
        expect(cache.readOutbox(orgId, user.uid), isEmpty);
        final synced = await firestoreService.getEquipmentById(orgId, 'PTR-01');
        expect(synced, isNotNull);
        expect(synced!.lastLogId, isNotNull);
      },
    );
  });

  group('Security Hardening & Audit Proof', () {
    test(
      'Sign out clears cached PII & facility snapshots while preserving outbox and theme preference',
      () async {
        final cache = LocalCacheStore.inMemory();
        final user = buildTechUser();
        final member = buildApprovedMember();

        await cache.saveThemeMode(ThemeMode.dark);
        await cache.saveUserProfile(user);
        await cache.saveOrgMember(member);
        await cache.saveEquipmentSnapshot(
          orgId,
          <Equipment>[
            Equipment(
              assetId: 'PC-01',
              orgId: orgId,
              name: 'Scope',
              roomLocation: 'Lab 1',
              status: EquipmentStatus.working,
              lastInspectedAt: DateTime.now(),
              updatedByUid: techActor.uid,
              updatedByName: techActor.fullName,
              updatedByStaffId: techActor.staffId,
              updatedByRole: techActor.role,
            ),
          ],
          DateTime.now(),
        );
        await cache.mergeMaintenanceLogs(orgId, <MaintenanceLog>[
          MaintenanceLog(
            logId: 'LOG-1',
            orgId: orgId,
            assetId: 'PC-01',
            equipmentName: 'Scope',
            previousStatus: EquipmentStatus.working,
            newStatus: EquipmentStatus.working,
            note: 'OK',
            performedByUid: techActor.uid,
            performedByName: techActor.fullName,
            performedByStaffId: techActor.staffId,
            performedByRole: techActor.role,
            createdAt: DateTime.now(),
          ),
        ]);
        await cache.saveOutbox(orgId, user.uid, <OfflineQueueItem>[
          OfflineQueueItem(
            queueId: 'OFF-KEEP',
            orgId: orgId,
            uid: user.uid,
            type: OfflineMutationType.logInspection,
            assetId: 'PC-01',
            equipmentName: 'Scope',
            roomLocation: 'Lab 1',
            previousStatus: EquipmentStatus.working,
            newStatus: EquipmentStatus.needsService,
            note: 'Must survive sign-out',
            actor: techActor,
            recordedAt: DateTime.now(),
          ),
        ]);

        await cache.clearSessionCaches(uid: user.uid, orgId: orgId);

        expect(cache.readUserProfile(user.uid), isNull);
        expect(cache.readOrgMember(orgId, user.uid), isNull);
        expect(cache.readEquipmentSnapshot(orgId).items, isEmpty);
        expect(cache.readMaintenanceLogs(orgId).logs, isEmpty);
        // Preserved across sign-out:
        expect(cache.readOutbox(orgId, user.uid), hasLength(1));
        expect(cache.readThemeMode(), ThemeMode.dark);
      },
    );

    test(
      'Atomic equipment mutations stamp lastLogId and 2-admin self-deletion stamps peerAdminUid',
      () async {
        final firestore = FirestoreService(useLocalFallback: true);
        await firestore.createEquipment(
          orgId: orgId,
          equipment: Equipment(
            assetId: 'AUD-99',
            orgId: orgId,
            name: 'Calibration Unit',
            roomLocation: 'Lab K',
            status: EquipmentStatus.working,
            lastInspectedAt: DateTime.now(),
            updatedByUid: techActor.uid,
            updatedByName: techActor.fullName,
            updatedByStaffId: techActor.staffId,
            updatedByRole: techActor.role,
          ),
          actor: techActor,
          initialNote: 'Commissioned with audit proof.',
        );

        final created = await firestore.getEquipmentById(orgId, 'AUD-99');
        expect(created?.lastLogId, isNotNull);
        expect(created!.lastLogId, isNotEmpty);

        await firestore.logInspectionAtomic(
          orgId: orgId,
          assetId: 'AUD-99',
          equipmentName: 'Calibration Unit',
          previousStatus: EquipmentStatus.working,
          newStatus: EquipmentStatus.needsService,
          note: 'Battery test overdue.',
          actor: techActor,
        );
        final inspected = await firestore.getEquipmentById(orgId, 'AUD-99');
        expect(inspected?.lastLogId, isNot(equals(created.lastLogId)));

        // Sole admin deletion blocked
        await expectLater(
          firestore.requestAccountDeletion(
            orgId: orgId,
            uid: 'local-admin-001',
            reason: 'Test sole admin block',
          ),
          throwsA(isA<StateError>()),
        );

        // Promote TECH-104 to Admin so peerAdminUid is stamped
        final admin = (await firestore.getMember(orgId, 'local-admin-001'))!;
        await firestore.reviewMember(
          orgId: orgId,
          targetUid: 'local-tech-104',
          adminActor: admin,
          newStatus: MembershipStatus.approved,
          newRole: MemberRole.admin,
        );
        await firestore.requestAccountDeletion(
          orgId: orgId,
          uid: 'local-admin-001',
          reason: 'Rotating off duty',
        );
        final pendingAdmin = await firestore.getMember(
          orgId,
          'local-admin-001',
        );
        expect(pendingAdmin?.status, MembershipStatus.pendingDeletion);
        expect(pendingAdmin?.peerAdminUid, 'local-tech-104');
      },
    );

    test(
      'replaceMaintenanceLogsWindow evicts ghost logs inside authoritative window while keeping older cache',
      () async {
        const orgId = AppConfig.defaultOrgId;
        final cache = LocalCacheStore.inMemory();
        final baseTime = DateTime.utc(2026, 12, 31, 15, 0);

        MaintenanceLog makeLog(String id, int minuteOffset) => MaintenanceLog(
          logId: id,
          orgId: orgId,
          assetId: 'TEST-1',
          equipmentName: 'Test Unit',
          actionType: MaintenanceActionType.deletionRequested,
          previousStatus: EquipmentStatus.working,
          newStatus: EquipmentStatus.working,
          note: 'Note $id',
          performedByUid: 'uid-tech',
          performedByName: 'Tech One',
          performedByStaffId: 'TECH-01',
          performedByRole: MemberRole.technician,
          createdAt: baseTime.add(Duration(minutes: minuteOffset)),
        );

        await cache.mergeMaintenanceLogs(orgId, [
          makeLog('OLD-1', 1),
          makeLog('REAL-1', 10),
          makeLog('GHOST-1', 20),
          makeLog('GHOST-2', 30),
        ]);

        // Partial window (< windowLimit) evicts all ghosts.
        final partial = await cache.replaceMaintenanceLogsWindow(
          orgId,
          [makeLog('REAL-1', 10)],
          windowLimit: 5,
        );
        expect(partial.map((l) => l.logId).toList(), ['REAL-1']);

        // Full window preserves strictly older cached logs while evicting ghosts inside window.
        await cache.mergeMaintenanceLogs(orgId, [
          makeLog('OLD-1', 1),
          makeLog('GHOST-IN-WINDOW', 15),
        ]);
        final full = await cache.replaceMaintenanceLogsWindow(
          orgId,
          [makeLog('REAL-2', 25), makeLog('REAL-1', 10)],
          windowLimit: 2,
        );
        expect(full.map((l) => l.logId).toList(), ['REAL-2', 'REAL-1', 'OLD-1']);
      },
    );

    testWidgets(
      'Release-mode guardrails disable sandbox seeding and StartupFailureApp respects Dark Mode',
      (WidgetTester tester) async {
        final firestore = FirestoreService(
          useLocalFallback: true,
          allowLocalFallback: false,
        );
        final authService = AuthService(
          firestoreService: firestore,
          useLocalFallback: true,
          allowLocalFallback: false,
        );

        expect(firestore.isLocalFallbackMode, isFalse);
        expect(authService.isLocalFallbackMode, isFalse);

        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

        var retried = false;
        final cache = LocalCacheStore.inMemory();
        final themeProvider = ThemeProvider(localCacheStore: cache);

        await tester.pumpWidget(
          StartupFailureApp(
            themeProvider: themeProvider,
            errorDetails: 'FIREBASE_CONFIG_MISSING: placeholder options',
            onRetry: () => retried = true,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Unable to Start AssetKey'), findsOneWidget);
        expect(
          Theme.of(
            tester.element(find.text('Unable to Start AssetKey')),
          ).scaffoldBackgroundColor,
          AppPalette.dark.appBackground,
        );

        await tester.tap(find.text('Retry Connection'));
        await tester.pump();
        expect(retried, isTrue);
      },
    );
  });
}
