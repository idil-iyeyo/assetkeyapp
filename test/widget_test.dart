import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nfc_manager/ndef_record.dart';

import 'package:assetkeyapp/main.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/screens/add_edit_equipment_screen.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/screens/login_screen.dart';
import 'package:assetkeyapp/screens/main_shell_screen.dart';
import 'package:assetkeyapp/screens/profile_screen.dart';
import 'package:assetkeyapp/screens/register_screen.dart';
import 'package:assetkeyapp/screens/update_status_screen.dart';
import 'package:assetkeyapp/widgets/kpi_counter_tile.dart';
import 'package:assetkeyapp/widgets/nfc_scan_sheet.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/services/deep_link_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';
import 'package:assetkeyapp/services/nfc_service.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Domain models & NDEF encoding', () {
    test('Equipment, MaintenanceLog, and AppUser round-trip and normalize IDs', () {
      final now = DateTime(2026, 6, 15, 10, 30);

      final user = AppUser(
        uid: 'u-104',
        fullName: 'Facility Duty Technician',
        staffId: 'tech-104',
        email: 'tech104@facility.local',
        createdAt: now,
      );
      final userDecoded = AppUser.fromMap(user.toMap(), uid: 'u-104');
      expect(userDecoded.staffId, 'TECH-104');
      expect(userDecoded.role, 'technician');

      final eq = Equipment(
        assetId: '  pc-01  ',
        name: 'Digital Storage Oscilloscope',
        roomLocation: 'Lab Room B-204',
        status: EquipmentStatus.needsService,
        lastInspectedAt: now,
        updatedBy: 'TECH-104',
      );
      expect(eq.assetId, 'PC-01');
      final eqDecoded = Equipment.fromMap(eq.toMap(), docId: 'PC-01');
      expect(eqDecoded.assetId, 'PC-01');
      expect(eqDecoded.status, EquipmentStatus.needsService);

      final log = MaintenanceLog(
        logId: 'LOG-100',
        previousStatus: EquipmentStatus.working,
        newStatus: EquipmentStatus.broken,
        note: 'Isolation breaker tripped.',
        technicianName: 'TECH-104',
        createdAt: now,
      );
      final logDecoded = MaintenanceLog.fromMap(log.toMap(), docId: 'LOG-100');
      expect(logDecoded.previousStatus, EquipmentStatus.working);
      expect(logDecoded.newStatus, EquipmentStatus.broken);
      expect(logDecoded.transitionLabel, 'Working -> Broken');
    });

    test('NfcService encodes and decodes NDEF RTD-Text records in uppercase', () {
      final nfcService = NfcService();
      final record = nfcService.encodeNdefTextRecord(' pc-01 ');
      final message = NdefMessage(records: <NdefRecord>[record]);

      final decoded = nfcService.decodeAssetIdFromMessage(message);
      expect(decoded, 'PC-01');
    });

    test('NfcService and DeepLinkService extract Asset IDs from RTD-URI and URLs', () {
      final nfcService = NfcService();
      final uriRecord = nfcService.encodeNdefUriRecord(
        baseUrl: 'https://assetkey.web.app',
        assetId: ' hv-04 ',
      );
      final message = NdefMessage(records: <NdefRecord>[uriRecord]);
      expect(nfcService.decodeAssetIdFromMessage(message), 'HV-04');

      expect(
        DeepLinkService.extractAssetIdFromUri(
          Uri.parse('https://assetkey.web.app/?asset=pc-01'),
        ),
        'PC-01',
      );
      expect(
        DeepLinkService.extractAssetIdFromUri(
          Uri.parse('https://assetkey.web.app/#/?asset=hv-04'),
        ),
        'HV-04',
      );
      expect(
        DeepLinkService.extractAssetIdFromUri(
          Uri.parse('https://assetkey.web.app/asset/sc-03'),
        ),
        'SC-03',
      );
    });
  });

  group('AssetKey End-to-End Field Inspection Flow', () {
    testWidgets(
      'Splash -> Login -> Dashboard KPIs -> HID lookup -> UpdateStatus validation & atomic log',
      (WidgetTester tester) async {
        final firestoreService = FirestoreService(useLocalFallback: true);
        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
        );
        final nfcService = NfcService();

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: nfcService,
            firebaseConfigured: false,
          ),
        );

        // Screen 01: Splash Screen resolves auth check and pushes LoginScreen
        expect(find.text('ASSETKEY'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);

        // Screen 02: Sign in with sandbox credential
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email Address'),
          'tech104@facility.local',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'),
          'assetkey123',
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        // Screen 04: Dashboard renders live KPI counts (2 Working, 1 Needs Service, 2 Broken)
        // plus bottom Scan button and top-right Profile icon
        expect(find.byType(MainShellScreen), findsOneWidget);
        expect(find.text('AssetKey Dashboard'), findsOneWidget);
        expect(find.text('02'), findsNWidgets(2));
        expect(find.text('01'), findsOneWidget);
        expect(find.text('Scan'), findsOneWidget);
        expect(find.byTooltip('Technician Profile'), findsOneWidget);
        expect(find.text('HV-04'), findsOneWidget);
        expect(find.text('SC-03'), findsOneWidget);
        await tester.drag(find.text('HV-04'), const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(find.text('PC-01'), findsOneWidget);

        // Switch to Screen 05: Equipment Directory via BottomNavigationBar
        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        expect(find.text('Equipment Directory'), findsOneWidget);

        // HID Auto-Type onSubmitted lookup for 'pc-01' navigates to Screen 07
        final directorySearchField = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              (w.decoration?.hintText?.contains('Scan HID') ?? false),
        );
        await tester.enterText(directorySearchField, 'pc-01');
        await tester.pump();
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();

        // Screen 07: EquipmentDetailsScreen for PC-01
        expect(find.byType(EquipmentDetailsScreen), findsOneWidget);
        expect(find.text('Digital Storage Oscilloscope'), findsOneWidget);
        expect(find.text('Working -> Needs Service'), findsOneWidget);

        // Navigate to Screen 08: UpdateStatusScreen
        await tester.tap(find.text('Update Status / Log Issue'));
        await tester.pumpAndSettle();
        expect(find.byType(UpdateStatusScreen), findsOneWidget);

        // Select Broken and verify empty note triggers Form validation error
        await tester.ensureVisible(find.text('Broken'));
        await tester.tap(find.text('Broken'));
        await tester.pump();
        await tester.ensureVisible(find.text('Save Log Entry'));
        await tester.tap(find.text('Save Log Entry'));
        await tester.pump();

        expect(
          find.text('Descriptive notes are required for Broken status.'),
          findsOneWidget,
        );

        // Enter descriptive repair note and commit atomic WriteBatch
        await tester.enterText(
          find.byType(TextFormField),
          'Power supply rail shorted during sweep test; unit tagged out.',
        );
        await tester.ensureVisible(find.text('Save Log Entry'));
        await tester.tap(find.text('Save Log Entry'));
        await tester.pumpAndSettle();

        // Returned to Screen 07 with updated Broken status and new transition log
        expect(find.byType(EquipmentDetailsScreen), findsOneWidget);
        expect(find.text('Needs Service -> Broken'), findsOneWidget);
        expect(
          find.text(
            'Power supply rail shorted during sweep test; unit tagged out.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Register -> NfcScanSheet -> AddEditEquipment uniqueness -> Profile SDG 9 -> Sign Out',
      (WidgetTester tester) async {
        final firestoreService = FirestoreService(useLocalFallback: true);
        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
        );
        final nfcService = NfcService();

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: nfcService,
            firebaseConfigured: false,
          ),
        );

        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);

        // Navigate to Screen 03: RegisterScreen
        await tester.tap(find.text('Register Technician Account'));
        await tester.pumpAndSettle();
        expect(find.byType(RegisterScreen), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Full Name'),
          'Shift Reliability Engineer',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Staff / Technician ID'),
          'tech-205',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Email Address'),
          'tech205@facility.local',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Password'),
          'secure99',
        );
        await tester.ensureVisible(find.text('Create Account'));
        await tester.tap(find.text('Create Account'));
        await tester.pumpAndSettle();

        expect(find.byType(MainShellScreen), findsOneWidget);

        // Open Screen 06: NfcScanSheet from center bottom Scan button -> tap Add New Asset
        await tester.tap(find.text('Scan'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(NfcScanSheet), findsOneWidget);
        expect(find.text('Scan NFC'), findsOneWidget);
        expect(find.text('Key In ID'), findsOneWidget);

        await tester.ensureVisible(find.text('Add New Asset'));
        await tester.tap(find.text('Add New Asset'));
        await tester.pumpAndSettle();
        expect(find.byType(AddEditEquipmentScreen), findsOneWidget);

        // Verify duplicate Asset ID PC-01 is rejected
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Asset ID'),
          'pc-01',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Equipment Name'),
          'Benchtop Oscilloscope',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Room Location'),
          'Lab Room B-204',
        );
        await tester.ensureVisible(find.text('Save Equipment'));
        await tester.tap(find.text('Save Equipment'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('DUPLICATE_ASSET_ID: "PC-01"'),
          findsOneWidget,
        );

        // Register new asset OSC-09
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Asset ID'),
          'osc-09',
        );
        await tester.ensureVisible(find.text('Save Equipment'));
        await tester.tap(find.text('Save Equipment'));
        await tester.pumpAndSettle();

        // Switch to Directory to verify newly registered Working asset OSC-09
        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        expect(find.text('OSC-09'), findsOneWidget);

        // Switch to Screen 10: ProfileScreen via top-right Profile icon -> verify TECH-205, SDG 9, and Sign Out
        await tester.pump(const Duration(seconds: 5));
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(find.text('TECH-205'), findsOneWidget);
        expect(find.text('SDG 9 Infrastructure Alignment'), findsOneWidget);
        expect(find.textContaining('TARGET 9.1'), findsOneWidget);
        expect(find.textContaining('TARGET 9.4'), findsOneWidget);

        await tester.drag(find.byType(ProfileScreen), const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        expect(find.text('Sign Out?'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Sign Out'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );
  });

  group('UX & Responsive Layout Regressions', () {
    testWidgets(
      'Narrow 360x640 viewport with 1.35x text scale renders key screens without overflow',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 1.35;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final firestoreService = FirestoreService(useLocalFallback: true);
        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
        );
        final nfcService = NfcService();

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: nfcService,
            firebaseConfigured: false,
          ),
        );

        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(LoginScreen), findsOneWidget);

        // Autofill demo credential & sign in
        await tester.ensureVisible(find.text('AUTOFILL'));
        await tester.tap(find.text('AUTOFILL'));
        await tester.pump();
        await tester.ensureVisible(
          find.widgetWithText(ElevatedButton, 'Sign In'),
        );
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Dashboard with scaled KPI tiles, bottom bar & top-right Profile icon
        expect(find.text('NEEDS SERVICE'), findsOneWidget);
        expect(find.text('Scan'), findsOneWidget);
        expect(find.byTooltip('Technician Profile'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Open Scan popup on narrow viewport & verify both Scan NFC and Key In ID modes
        await tester.tap(find.text('Scan'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(NfcScanSheet), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Key In ID'));
        await tester.pumpAndSettle();
        expect(find.text('Look Up Asset'), findsOneWidget);
        expect(find.text('Add New Asset'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Close sheet via Close icon
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();

        // Navigate to Details -> Edit -> verify Operational Status label
        await tester.ensureVisible(find.text('HV-04'));
        await tester.tap(find.text('HV-04'));
        await tester.pumpAndSettle();
        expect(find.byType(EquipmentDetailsScreen), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Edit Equipment'));
        await tester.pumpAndSettle();
        expect(find.byType(AddEditEquipmentScreen), findsOneWidget);
        expect(find.text('Operational Status'), findsOneWidget);
        expect(find.text('Initial Status'), findsNothing);
        expect(tester.takeException(), isNull);

        // Back to Details -> Update Status
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Update Status / Log Issue'));
        await tester.tap(find.text('Update Status / Log Issue'));
        await tester.pumpAndSettle();
        expect(find.byType(UpdateStatusScreen), findsOneWidget);
        expect(find.text('Save Log Entry'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'KPI tap filters Directory without focusing search, while Scan popup Key In ID looks up assets',
      (WidgetTester tester) async {
        final firestoreService = FirestoreService(useLocalFallback: true);
        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
        );
        final nfcService = NfcService();

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: nfcService,
            firebaseConfigured: false,
          ),
        );

        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        await tester.tap(find.text('AUTOFILL'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        // Tap Broken KPI tile -> opens filtered Directory without focusing search
        await tester.tap(
          find.descendant(
            of: find.byType(KpiCounterTile),
            matching: find.text('BROKEN'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Equipment Directory'), findsOneWidget);
        expect(find.text('All (5)'), findsOneWidget);
        expect(find.text('Broken (2)'), findsOneWidget);
        expect(find.text('SHOWING 2 OF 5 ASSETS'), findsOneWidget);

        final directorySearchFinder = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              (w.decoration?.hintText?.contains('Scan HID') ?? false),
        );
        final searchFieldAfterKpi = tester.widget<TextField>(
          directorySearchFinder,
        );
        expect(searchFieldAfterKpi.focusNode?.hasFocus, isFalse);

        // Clear active filter from summary bar
        await tester.tap(find.text('Clear'));
        await tester.pumpAndSettle();
        expect(find.text('SHOWING 2 OF 5 ASSETS'), findsNothing);

        // Verify top-right Profile icon works from Directory tab too
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileScreen), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Equipment Directory'), findsOneWidget);

        // Open Scan popup from center bottom Scan button -> Key In ID -> direct asset lookup
        await tester.tap(find.text('Scan'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.text('Key In ID'));
        await tester.pumpAndSettle();

        final manualIdFinder = find.descendant(
          of: find.byType(NfcScanSheet),
          matching: find.byType(TextField),
        );
        expect(tester.widget<TextField>(manualIdFinder).focusNode?.hasFocus, isTrue);

        await tester.enterText(manualIdFinder, 'pc-01');
        await tester.pump();
        await tester.ensureVisible(find.text('Look Up Asset'));
        await tester.tap(find.text('Look Up Asset'));
        await tester.pumpAndSettle();

        expect(find.byType(EquipmentDetailsScreen), findsOneWidget);
        expect(find.text('Digital Storage Oscilloscope'), findsOneWidget);
      },
    );

    testWidgets(
      'Desktop 1280x800 uses NavigationRail and routes deep-link ?asset=PC-01 after login',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final firestoreService = FirestoreService(useLocalFallback: true);
        final authService = AuthService(
          firestoreService: firestoreService,
          useLocalFallback: true,
        );
        final nfcService = NfcService();
        final deepLinkService = DeepLinkService(
          initialUri: Uri.parse('https://assetkey.web.app/?asset=pc-01'),
        );

        await tester.pumpWidget(
          AssetKeyApp(
            firestoreService: firestoreService,
            authService: authService,
            nfcService: nfcService,
            firebaseConfigured: false,
            deepLinkService: deepLinkService,
          ),
        );

        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);

        await tester.tap(find.text('AUTOFILL'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        // Deep-link should automatically open PC-01 details after login
        expect(find.byType(EquipmentDetailsScreen), findsOneWidget);
        expect(find.text('Digital Storage Oscilloscope'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Navigate back to MainShellScreen and verify desktop NavigationRail
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(NavigationRail), findsOneWidget);
        expect(find.text('AssetKey Dashboard'), findsOneWidget);

        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        expect(find.text('Equipment Directory'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
