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
import 'package:assetkeyapp/widgets/nfc_scan_sheet.dart';
import 'package:assetkeyapp/services/auth_service.dart';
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
        expect(find.byType(MainShellScreen), findsOneWidget);
        expect(find.text('AssetKey Dashboard'), findsOneWidget);
        expect(find.text('02'), findsNWidgets(2));
        expect(find.text('01'), findsOneWidget);
        expect(find.text('SCAN NFC TAG'), findsOneWidget);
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

        // Open Screen 06: NfcScanSheet and tap Enter ID Manually
        await tester.tap(find.text('SCAN NFC TAG'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(NfcScanSheet), findsOneWidget);

        await tester.ensureVisible(find.text('Enter ID Manually'));
        await tester.tap(find.text('Enter ID Manually'));
        await tester.pumpAndSettle();
        expect(find.text('Equipment Directory'), findsOneWidget);

        // Open Screen 09: AddEditEquipmentScreen via + Add Asset FAB
        await tester.tap(find.text('Add Asset'));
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

        expect(find.text('OSC-09'), findsOneWidget);

        // Switch to Screen 10: ProfileScreen -> verify TECH-205, SDG 9, and Sign Out
        await tester.pump(const Duration(seconds: 5));
        await tester.tap(find.text('Profile'));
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
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );
  });
}
