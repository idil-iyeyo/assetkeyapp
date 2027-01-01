// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #6, #9.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nfc_manager/ndef_record.dart';

import 'package:assetkeyapp/main.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/screens/account_gate_screen.dart';
import 'package:assetkeyapp/screens/activity_feed_screen.dart';
import 'package:assetkeyapp/screens/add_edit_equipment_screen.dart';
import 'package:assetkeyapp/screens/admin_members_screen.dart';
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
    test('Equipment, MaintenanceLog, AppUser, and OrgMember round-trip and normalize IDs', () {
      final now = DateTime(2026, 6, 15, 10, 30);

      final user = AppUser(
        uid: 'u-104',
        fullName: 'Ali Rahman',
        staffId: 'tech-104',
        email: 'TECH104@facility.local',
        createdAt: now,
      );
      final userMap = user.toMap();
      expect(userMap.containsKey('role'), isFalse);
      expect(userMap.containsKey('status'), isFalse);
      final userDecoded = AppUser.fromMap(userMap, uid: 'u-104');
      expect(userDecoded.staffId, 'TECH-104');
      expect(userDecoded.email, 'tech104@facility.local');
      expect(userDecoded.activeOrgId, AppConfig.defaultOrgId);

      final member = OrgMember(
        uid: 'u-104',
        orgId: AppConfig.defaultOrgId,
        fullName: 'Ali Rahman',
        staffId: 'tech-104',
        email: 'tech104@facility.local',
        role: MemberRole.admin,
        status: MembershipStatus.approved,
        requestedAt: now,
      );
      final pendingMap = member.toCreatePendingMap();
      expect(pendingMap.length, 13);
      expect(pendingMap['role'], 'technician');
      expect(pendingMap['status'], 'pending');
      expect(pendingMap['reviewedAt'], isNull);

      final actor = member.toActorSnapshot();
      expect(actor.displayLabel, 'Ali Rahman · TECH-104');

      final eq = Equipment(
        assetId: '  pc-01  ',
        name: 'Digital Storage Oscilloscope',
        roomLocation: 'Lab Room B-204',
        status: EquipmentStatus.needsService,
        lastInspectedAt: now,
        updatedByUid: 'u-104',
        updatedByName: 'Ali Rahman',
        updatedByStaffId: 'tech-104',
        updatedByRole: MemberRole.technician,
      );
      expect(eq.assetId, 'PC-01');
      final eqDecoded = Equipment.fromMap(eq.toMap(), docId: 'PC-01');
      expect(eqDecoded.assetId, 'PC-01');
      expect(eqDecoded.status, EquipmentStatus.needsService);
      expect(eqDecoded.updatedByStaffId, 'TECH-104');
      expect(eqDecoded.updatedByName, 'Ali Rahman');
      expect(eqDecoded.updatedByRole, MemberRole.technician);
      expect(eqDecoded.isArchived, isFalse);

      final log = MaintenanceLog(
        logId: 'LOG-100',
        assetId: 'pc-01',
        equipmentName: 'Digital Storage Oscilloscope',
        actionType: MaintenanceActionType.inspection,
        previousStatus: EquipmentStatus.working,
        newStatus: EquipmentStatus.broken,
        note: 'Isolation breaker tripped.',
        performedByUid: 'u-104',
        performedByName: 'Ali Rahman',
        performedByStaffId: 'tech-104',
        performedByRole: MemberRole.technician,
        createdAt: now,
      );
      final logDecoded = MaintenanceLog.fromMap(log.toMap(), docId: 'LOG-100');
      expect(logDecoded.assetId, 'PC-01');
      expect(logDecoded.previousStatus, EquipmentStatus.working);
      expect(logDecoded.newStatus, EquipmentStatus.broken);
      expect(logDecoded.performedByStaffId, 'TECH-104');
      expect(logDecoded.performedByRole, MemberRole.technician);
      expect(logDecoded.transitionLabel, 'Working -> Broken');
    });

    test('AppConfig defines valid HTTPS GitHub Releases APK download URL', () {
      expect(AppConfig.androidApkFileName, 'assetkey-release.apk');
      expect(
        AppConfig.androidApkDownloadUrl,
        'https://github.com/idil-iyeyo/assetkeyapp/releases/latest/download/assetkey-release.apk',
      );
      final uri = Uri.parse(AppConfig.androidApkDownloadUrl);
      expect(uri.scheme, 'https');
      expect(uri.host, 'github.com');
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
      expect(
        DeepLinkService.extractOrgIdFromUri(
          Uri.parse('https://assetkey.web.app/?org=ACME-LAB&asset=PC-01'),
        ),
        'acme-lab',
      );
    });

    test('NfcService decodes UTF-16BE, UTF-16LE, and cleans NUL/newline bytes', () {
      final nfcService = NfcService();

      NdefRecord buildUtf16Record(List<int> textBytes) {
        final lang = utf8.encode('en');
        final status = 0x80 | lang.length; // bit 7 = UTF-16
        return NdefRecord(
          typeNameFormat: TypeNameFormat.wellKnown,
          type: Uint8List.fromList(<int>[0x54]),
          identifier: Uint8List(0),
          payload: Uint8List.fromList(<int>[status, ...lang, ...textBytes]),
        );
      }

      // UTF-16BE with BOM for "pc-01\n\0"
      final beBomBytes = <int>[
        0xFE, 0xFF,
        0x00, 0x70, 0x00, 0x63, 0x00, 0x2D, 0x00, 0x30, 0x00, 0x31,
        0x00, 0x0A, 0x00, 0x00,
      ];
      expect(
        nfcService.decodeAssetIdFromMessage(
          NdefMessage(records: <NdefRecord>[buildUtf16Record(beBomBytes)]),
        ),
        'PC-01',
      );

      // UTF-16BE without BOM (spec default) for "HV-04"
      final beNoBomBytes = <int>[
        0x00, 0x48, 0x00, 0x56, 0x00, 0x2D, 0x00, 0x30, 0x00, 0x34,
      ];
      expect(
        nfcService.decodeAssetIdFromMessage(
          NdefMessage(records: <NdefRecord>[buildUtf16Record(beNoBomBytes)]),
        ),
        'HV-04',
      );

      // UTF-16LE with BOM for "sc-03\0"
      final leBomBytes = <int>[
        0xFF, 0xFE,
        0x73, 0x00, 0x63, 0x00, 0x2D, 0x00, 0x30, 0x00, 0x33, 0x00,
        0x00, 0x00,
      ];
      expect(
        nfcService.decodeAssetIdFromMessage(
          NdefMessage(records: <NdefRecord>[buildUtf16Record(leBomBytes)]),
        ),
        'SC-03',
      );
    });

    test('NfcService decodes TypeNameFormat.absoluteUri records', () {
      final nfcService = NfcService();
      final record = NdefRecord(
        typeNameFormat: TypeNameFormat.absoluteUri,
        type: Uint8List.fromList(
          utf8.encode('https://assetkey.web.app/?asset=HV-04'),
        ),
        identifier: Uint8List(0),
        payload: Uint8List(0),
      );
      expect(
        nfcService.decodeAssetIdFromMessage(
          NdefMessage(records: <NdefRecord>[record]),
        ),
        'HV-04',
      );
    });

    test('NfcService prioritizes RTD-Text over Android Application Record', () {
      final nfcService = NfcService();
      final aarRecord = NdefRecord(
        typeNameFormat: TypeNameFormat.external,
        type: Uint8List.fromList(utf8.encode('android.com:pkg')),
        identifier: Uint8List(0),
        payload: Uint8List.fromList(utf8.encode('com.assetkey.facility')),
      );
      final textRecord = nfcService.encodeNdefTextRecord('pc-01');
      final message = NdefMessage(records: <NdefRecord>[aarRecord, textRecord]);

      expect(nfcService.decodeAssetIdFromMessage(message), 'PC-01');
    });

    test('NfcService Android MethodChannel availability, read retry, and write flow', () async {
      const channel = MethodChannel('com.assetkey.facility/nfc');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var availabilityReply = 'enabled';
      final recordedCalls = <MethodCall>[];

      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        recordedCalls.add(call);
        return switch (call.method) {
          'checkAvailability' => availabilityReply,
          'startReadSession' => true,
          'startWriteSession' => true,
          'stopSession' => true,
          _ => null,
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final nfcService = NfcService();

      availabilityReply = 'enabled';
      expect(await nfcService.checkAvailability(), NfcHardwareState.enabled);
      availabilityReply = 'disabled';
      expect(await nfcService.checkAvailability(), NfcHardwareState.disabled);
      availabilityReply = 'unsupported';
      expect(await nfcService.checkAvailability(), NfcHardwareState.unsupported);

      // Re-enable for read session tests
      availabilityReply = 'enabled';
      String? readAssetId;
      String? lastError;
      await nfcService.startReadSession(
        onAssetIdRead: (id) => readAssetId = id,
        onStatusUpdate: (_) {},
        onError: (err) => lastError = err,
      );

      Future<void> sendNativeCallback(String method, Map<String, dynamic> args) async {
        final data = const StandardMethodCodec().encodeMethodCall(
          MethodCall(method, args),
        );
        await messenger.handlePlatformMessage(
          channel.name,
          data,
          (_) {},
        );
      }

      // First tap: blank/non-NDEF tag reports UID error without stopping session
      final stopCallsBeforeError =
          recordedCalls.where((c) => c.method == 'stopSession').length;
      await sendNativeCallback('onTagRead', <String, dynamic>{
        'isNdef': false,
        'isFormatable': true,
        'isWritable': true,
        'uid': '04:AA:BB:CC',
        'techList': <String>['NfcA', 'NdefFormatable'],
        'records': <Map<String, dynamic>>[],
        'readError': null,
        'source': 'readerMode',
      });
      expect(lastError, contains('04:AA:BB:CC'));
      expect(readAssetId, isNull);
      expect(
        recordedCalls.where((c) => c.method == 'stopSession').length,
        stopCallsBeforeError,
      );

      // Second tap on same active session: valid RTD-Text succeeds
      final pc01Record = nfcService.encodeNdefTextRecord('pc-01');
      await sendNativeCallback('onTagRead', <String, dynamic>{
        'isNdef': true,
        'isFormatable': false,
        'isWritable': true,
        'uid': '04:11:22:33',
        'techList': <String>['NfcA', 'Ndef'],
        'records': <Map<String, dynamic>>[
          <String, dynamic>{
            'tnf': 1,
            'type': pc01Record.type,
            'id': pc01Record.identifier,
            'payload': pc01Record.payload,
          },
        ],
        'readError': null,
        'source': 'readerMode',
      });
      expect(readAssetId, 'PC-01');

      // Write session: failure stays retryable, then success stops session
      String? writtenId;
      String? writeError;
      await nfcService.startWriteSession(
        assetId: 'hv-04',
        onWriteSuccess: (id) => writtenId = id,
        onError: (err) => writeError = err,
      );
      final writeCall = recordedCalls.lastWhere(
        (c) => c.method == 'startWriteSession',
      );
      final sentRecords = (writeCall.arguments as Map)['records'] as List;
      expect(sentRecords, hasLength(1));
      expect((sentRecords.first as Map)['tnf'], 1);

      final stopCallsBeforeWriteFail =
          recordedCalls.where((c) => c.method == 'stopSession').length;
      await sendNativeCallback('onWriteResult', <String, dynamic>{
        'success': false,
        'formatted': false,
        'error': 'Tag moved too quickly.',
      });
      expect(writeError, 'Tag moved too quickly.');
      expect(writtenId, isNull);
      expect(
        recordedCalls.where((c) => c.method == 'stopSession').length,
        stopCallsBeforeWriteFail,
      );

      await sendNativeCallback('onWriteResult', <String, dynamic>{
        'success': true,
        'formatted': true,
        'error': null,
      });
      expect(writtenId, 'HV-04');
      expect(
        recordedCalls.where((c) => c.method == 'stopSession').length,
        stopCallsBeforeWriteFail + 1,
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
        expect(find.text('PC-01'), findsWidgets);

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

        // Screen 03: RegisterScreen enforces 2-stage gate before MainShellScreen
        await tester.ensureVisible(find.text('Register Technician Account'));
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

        // Stage 1: blocked on AccountGateScreen (Email Verification required)
        // Verify initial verification email was sent and exact profile preserved.
        expect(authService.verificationEmailsSentCount, 1);
        expect(find.byType(AccountGateScreen), findsOneWidget);
        expect(find.byType(MainShellScreen), findsNothing);
        expect(find.text('Verify Your Email Address'), findsOneWidget);
        expect(find.text('Shift Reliability Engineer'), findsOneWidget);
        expect(find.text('TECH-205'), findsOneWidget);
        expect(find.text('Facility Worker'), findsNothing);
        expect(find.text('PENDING'), findsNothing);

        // Simulate Stage 1 email verification -> moves to Stage 2 Pending Approval
        await tester.ensureVisible(find.text('Verify Email (Sandbox)'));
        await tester.tap(find.text('Verify Email (Sandbox)'));
        await tester.pumpAndSettle();
        expect(find.text('Awaiting Admin Approval'), findsOneWidget);
        expect(find.byType(MainShellScreen), findsNothing);

        // Sign out and sign in as Admin to approve TECH-205
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sign Out'));
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);

        await tester.tap(find.text('ADMIN-001'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        expect(find.byType(MainShellScreen), findsOneWidget);

        // Open Team & Approvals and approve Shift Reliability Engineer (TECH-205)
        await tester.tap(find.byTooltip('Team & Approvals'));
        await tester.pumpAndSettle();
        expect(find.byType(AdminMembersScreen), findsOneWidget);
        expect(find.text('TECH-205'), findsOneWidget);
        final approveBtnFor205 = find.widgetWithText(ElevatedButton, 'Approve').first;
        await tester.tap(approveBtnFor205);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Approve'),
          ),
        );
        await tester.pumpAndSettle();

        // Return to dashboard and open Screen 06: NfcScanSheet -> Add New Asset
        await tester.pageBack();
        await tester.pumpAndSettle();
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

        // Switch to Screen 10: ProfileScreen via top-right Profile icon -> verify ADMIN-001, SDG 9, and Sign Out
        await tester.pump(const Duration(seconds: 5));
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileScreen), findsOneWidget);
        expect(find.text('ADMIN-001'), findsOneWidget);
        expect(find.text('Team & Pending Approvals'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('SDG 9 Infrastructure Alignment'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('SDG 9 Infrastructure Alignment'), findsOneWidget);
        expect(find.textContaining('TARGET 9.1'), findsOneWidget);
        expect(find.textContaining('TARGET 9.4'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Sign Out'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Sign Out'));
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

        // Verify pure white scaffold canvas
        final dashboardContext = tester.element(find.text('AssetKey Dashboard'));
        expect(
          Theme.of(dashboardContext).scaffoldBackgroundColor,
          const Color(0xFFFFFFFF),
        );

        // Open Scan popup on narrow viewport & verify both Scan NFC and Key In ID modes
        // pumpAndSettle confirms there are no repeating/fancy pulse animations left ticking
        await tester.tap(find.text('Scan'));
        await tester.pumpAndSettle();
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

    testWidgets(
      'Cross-user accountability: User A update is visible to User B with verified actor details',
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

        // Sign in as User A (Ali Rahman · TECH-104)
        await tester.tap(find.text('AUTOFILL'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        // Update AC-01 from Working -> Needs Service
        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('AC-01'));
        await tester.tap(find.text('AC-01'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Update Status / Log Issue'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Needs Service'));
        await tester.tap(find.text('Needs Service'));
        await tester.pump();
        await tester.enterText(
          find.byType(TextFormField),
          'Chiller bearing vibration detected during night check.',
        );
        await tester.ensureVisible(find.text('Save Log Entry'));
        await tester.tap(find.text('Save Log Entry'));
        await tester.pumpAndSettle();

        // Sign out User A
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));
        await tester.drag(find.byType(ProfileScreen), const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sign Out'));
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

        // Sign in as User B (Siti Nurhaliza · TECH-208)
        await tester.tap(find.text('TECH-208'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        // Verify User B sees User A's update in the live Facility Activity Feed
        await tester.tap(find.byTooltip('Facility Activity Feed'));
        await tester.pumpAndSettle();
        expect(find.byType(ActivityFeedScreen), findsOneWidget);
        expect(
          find.text('Chiller bearing vibration detected during night check.'),
          findsOneWidget,
        );
        expect(find.text('Ali Rahman · TECH-104'), findsWidgets);
        expect(find.text('TECHNICIAN'), findsWidgets);

        // Tapping the log opens AC-01 Details showing User A's attribution
        await tester.tap(
          find.text('Chiller bearing vibration detected during night check.'),
        );
        await tester.pumpAndSettle();
        expect(find.byType(EquipmentDetailsScreen), findsOneWidget);
        expect(find.text('Ali Rahman · TECH-104'), findsWidgets);
      },
    );

    testWidgets(
      'RBAC: Viewer role is read-only and Admin suspension blocks access with reason',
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

        // Sign in as Viewer (Hana Tan · AUD-001)
        await tester.tap(find.text('AUD-001 (Viewer)'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        // Directory has no "+ Add Asset" FAB
        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        expect(find.text('Add Asset'), findsNothing);

        // Equipment Details hides Edit/Update actions and displays READ-ONLY badge
        await tester.ensureVisible(find.text('PC-01'));
        await tester.tap(find.text('PC-01'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Edit Equipment'), findsNothing);
        expect(find.text('Update Status / Log Issue'), findsNothing);
        expect(find.text('READ-ONLY ACCESS // VIEWER ROLE'), findsOneWidget);

        // Sign out Viewer -> Admin suspends TECH-208 -> TECH-208 is locked out
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ProfileScreen), const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sign Out'));
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Sign Out'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('ADMIN-001'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Team & Approvals'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.textContaining('Active ('));
        await tester.tap(find.textContaining('Active ('));
        await tester.pumpAndSettle();

        // Suspend first active non-admin card (TECH-208 / TECH-104)
        final suspendBtn = find.widgetWithText(OutlinedButton, 'Suspend').first;
        await tester.ensureVisible(suspendBtn);
        await tester.tap(suspendBtn);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          'Badge expired pending safety renewal.',
        );
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Suspend'),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Check Inactive tab shows suspended account with reason
        await tester.ensureVisible(find.textContaining('Inactive ('));
        await tester.tap(find.textContaining('Inactive ('));
        await tester.pumpAndSettle();
        expect(find.text('SUSPENDED'), findsOneWidget);
        expect(
          find.textContaining('Badge expired pending safety renewal.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Archive & Restore tab + Admin/Technician equipment details editing + Admin profile edit',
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

        // Sign in as Admin and edit own profile (Full Name & Staff ID)
        await tester.tap(find.text('ADMIN-001'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit Profile'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.widgetWithText(TextFormField, 'Full Name'),
          ),
          'Lead Admin Engineer',
        );
        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.widgetWithText(TextFormField, 'Staff / Admin ID'),
          ),
          'LEAD-01',
        );
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Save'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Lead Admin Engineer'), findsOneWidget);
        expect(find.text('LEAD-01'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Edit PC-01 details as Admin using the prominent "Edit Equipment Details" button
        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('PC-01'));
        await tester.tap(find.text('PC-01'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit Equipment Details'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Equipment Name'),
          'Digital Oscilloscope Gen 2',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Edit / Audit Note (Optional)'),
          'Updated model label after bench audit.',
        );
        await tester.ensureVisible(find.text('Save Equipment'));
        await tester.tap(find.text('Save Equipment'));
        await tester.pumpAndSettle();
        expect(find.text('Digital Oscilloscope Gen 2'), findsOneWidget);
        expect(
          find.text('Updated model label after bench audit.'),
          findsOneWidget,
        );
        expect(find.text('Lead Admin Engineer · LEAD-01'), findsWidgets);

        // Archive PC-01 as Admin -> disappears from active, appears in Archived (1)
        await tester.tap(find.byTooltip('Archive Equipment'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Archive'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Archived (1)'), findsOneWidget);
        expect(find.text('PC-01'), findsNothing);

        // Sign out Admin and verify Technician can see Archived (1) AND edit equipment details
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        ScaffoldMessenger.of(
          tester.element(find.byType(ProfileScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Sign Out'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Sign Out'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('AUTOFILL'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        expect(find.text('Archived (1)'), findsOneWidget);
        await tester.ensureVisible(find.text('Archived (1)'));
        await tester.tap(find.text('Archived (1)'));
        await tester.pumpAndSettle();
        expect(find.text('PC-01'), findsOneWidget);
        expect(find.text('ARCHIVED'), findsOneWidget);

        // Open archived PC-01 as Technician: sees Edit Equipment Details but NOT Restore Equipment
        await tester.tap(find.text('PC-01'));
        await tester.pumpAndSettle();
        expect(find.text('Edit Equipment Details'), findsOneWidget);
        expect(find.text('Restore Equipment'), findsNothing);

        // Technician edits room location on PC-01
        await tester.tap(find.text('Edit Equipment Details'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Room Location'),
          'Storage Vault S-02',
        );
        await tester.ensureVisible(find.text('Save Equipment'));
        await tester.tap(find.text('Save Equipment'));
        await tester.pumpAndSettle();
        expect(find.text('Storage Vault S-02'), findsOneWidget);

        // Sign out Technician -> Admin restores PC-01
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        ScaffoldMessenger.of(
          tester.element(find.byType(ProfileScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Sign Out'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Sign Out'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('ADMIN-001'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Archived (1)'));
        await tester.tap(find.text('Archived (1)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('PC-01'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Restore Equipment'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Restore'),
          ),
        );
        await tester.pumpAndSettle();
        // Verify restored PC-01 is active again and Archived count returns to 0
        expect(find.text('Update Status / Log Issue'), findsOneWidget);
        expect(find.text('Restore Equipment'), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Archived (0)'), findsOneWidget);
      },
    );

    testWidgets(
      'Edit Profile dialog inputs enforce >= 16px font size on mobile viewport (prevents iOS auto-zoom)',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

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
        await tester.tap(find.text('ADMIN-001'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileScreen), findsOneWidget);

        await tester.tap(find.text('Edit Profile'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final editableTexts = tester
            .widgetList<EditableText>(
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.byType(EditableText),
              ),
            )
            .toList();
        expect(editableTexts, hasLength(2));
        for (final field in editableTexts) {
          expect(
            field.style.fontSize,
            greaterThanOrEqualTo(16.0),
          );
        }
      },
    );
  });

  group('Audited Account Deletion & Asset Deletion', () {
    test('Models round-trip deletion fields and action types cleanly', () {
      final now = DateTime(2026, 7, 1, 14, 0);

      final member = OrgMember(
        uid: 'u-del',
        orgId: AppConfig.defaultOrgId,
        fullName: 'Test Tech',
        staffId: 'TECH-999',
        email: 'del@facility.local',
        role: MemberRole.technician,
        status: MembershipStatus.pendingDeletion,
        requestedAt: now,
        deletionRequestedAt: now,
        deletionRequestReason: 'Transferring department',
      );
      expect(member.status.blocksLogin, isTrue);
      expect(member.status.isPendingDeletion, isTrue);
      final cachedMember = OrgMember.fromMap(
        member.toCacheMap(),
        uid: 'u-del',
        orgId: AppConfig.defaultOrgId,
      );
      expect(cachedMember.status, MembershipStatus.pendingDeletion);
      expect(cachedMember.deletionRequestReason, 'Transferring department');

      final deletedMember = member.copyWith(
        status: MembershipStatus.deleted,
        deletedAt: now,
        deletedByUid: 'local-admin-001',
        deletedByName: 'Dr. Maya Lin',
      );
      expect(deletedMember.status.blocksLogin, isTrue);
      expect(deletedMember.status.isDeleted, isTrue);
      expect(
        OrgMember.fromMap(deletedMember.toCacheMap()).deletedByName,
        'Dr. Maya Lin',
      );

      final requestedEq = Equipment(
        assetId: 'eq-del',
        name: 'Old Scope',
        roomLocation: 'Lab A',
        status: EquipmentStatus.broken,
        lastInspectedAt: now,
        updatedByUid: 'u-1',
        updatedByName: 'Ali Rahman',
        updatedByStaffId: 'TECH-104',
        updatedByRole: MemberRole.technician,
        deletionRequestStatus: 'pending',
        deletionRequestedAt: now,
        deletionRequestedByUid: 'u-1',
        deletionRequestedByName: 'Ali Rahman',
        deletionRequestedByStaffId: 'TECH-104',
        deletionRequestReason: 'Decommissioned unit',
      );
      expect(requestedEq.hasPendingDeletionRequest, isTrue);
      final eqRoundTrip = Equipment.fromMap(
        requestedEq.toCacheMap(),
        docId: 'EQ-DEL',
      );
      expect(eqRoundTrip.hasPendingDeletionRequest, isTrue);
      expect(eqRoundTrip.deletionRequestReason, 'Decommissioned unit');

      final deletedEq = requestedEq.copyWith(
        isDeleted: true,
        deletedAt: now,
        deletedByUid: 'local-admin-001',
        deletedByName: 'Dr. Maya Lin',
        deletedByStaffId: 'ADMIN-001',
        deletionReason: 'Approved removal',
        deletionRequestStatus: 'approved',
      );
      expect(deletedEq.isDeleted, isTrue);
      expect(deletedEq.hasPendingDeletionRequest, isFalse);
      final delEqRoundTrip = Equipment.fromMap(
        deletedEq.toMap(),
        docId: 'EQ-DEL',
      );
      expect(delEqRoundTrip.isDeleted, isTrue);
      expect(delEqRoundTrip.deletionReason, 'Approved removal');
      expect(delEqRoundTrip.deletionRequestStatus, 'approved');

      expect(
        MaintenanceActionType.fromString('deletion_requested'),
        MaintenanceActionType.deletionRequested,
      );
      expect(
        MaintenanceActionType.fromString('deletion_denied'),
        MaintenanceActionType.deletionDenied,
      );
      expect(
        MaintenanceActionType.fromString('deleted'),
        MaintenanceActionType.deleted,
      );
    });

    testWidgets(
      'Technician account deletion: suspend, block login, decline & restore, then approve & retain read-only',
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

        // Sign in as TECH-104 and request account deletion
        await tester.tap(find.text('TECH-208'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Delete Account'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Delete Account'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          'Leaving facility team.',
        );
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Confirm & Suspend'),
          ),
        );
        await tester.pumpAndSettle();

        // Signed out immediately with info banner on LoginScreen
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.textContaining('ACCOUNT_DELETION_REQUESTED'), findsOneWidget);

        // Login blocked while pending deletion
        await tester.ensureVisible(find.text('TECH-208'));
        await tester.tap(find.text('TECH-208'));
        await tester.pump();
        await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.textContaining('ACCOUNT_SUSPENDED'), findsOneWidget);

        // Admin declines deletion -> TECH-208 restored cleanly
        await tester.ensureVisible(find.text('ADMIN-001'));
        await tester.tap(find.text('ADMIN-001'));
        await tester.pump();
        await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Team & Approvals'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.textContaining('Account Deletions (1)'));
        await tester.tap(find.textContaining('Account Deletions (1)'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Leaving facility team.'), findsOneWidget);
        await tester.tap(find.text('Decline & Restore'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Decline & Restore'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Account Deletions (0)'), findsOneWidget);

        // Admin signs out -> TECH-208 signs back in cleanly
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Sign Out'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Sign Out'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('TECH-208'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        expect(find.byType(MainShellScreen), findsOneWidget);

        // TECH-208 requests deletion again -> Admin approves
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        ScaffoldMessenger.of(
          tester.element(find.byType(ProfileScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Delete Account'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Delete Account'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Confirm & Suspend'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('ADMIN-001'));
        await tester.tap(find.text('ADMIN-001'));
        await tester.pump();
        await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Team & Approvals'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.textContaining('Account Deletions (1)'));
        await tester.tap(find.textContaining('Account Deletions (1)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Approve Deletion'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Approve Deletion'),
          ),
        );
        await tester.pumpAndSettle();

        // Inactive tab shows read-only DELETED record with no Reactivate/Edit
        await tester.ensureVisible(find.textContaining('Inactive ('));
        await tester.tap(find.textContaining('Inactive ('));
        await tester.pumpAndSettle();
        expect(find.text('DELETED'), findsOneWidget);
        expect(
          find.text('PERMANENTLY DELETED · AUDIT RECORD RETAINED'),
          findsOneWidget,
        );
        expect(find.text('Reactivate'), findsNothing);
        expect(find.text('Edit Details'), findsNothing);

        // Past maintenance logs for TECH-208 remain retained in Firestore
        final logs = await firestoreService.fetchMaintenanceLogsDelta(
          AppConfig.defaultOrgId,
        );
        expect(
          logs.any((l) => l.performedByUid == 'local-tech-208'),
          isTrue,
        );

        // Login attempt by permanently deleted account fails
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Sign Out'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Sign Out'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('TECH-208'));
        await tester.tap(find.text('TECH-208'));
        await tester.pump();
        await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.textContaining('ACCOUNT_DELETED'), findsOneWidget);
      },
    );

    testWidgets(
      'Sole admin deletion blocked; with 2 admins, admin self-deletion suspends for peer review and preserves role on decline',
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

        // Sole admin is blocked from requesting account deletion
        await tester.tap(find.text('ADMIN-001'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Delete Account'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Delete Account'));
        await tester.pumpAndSettle();
        expect(find.text('Promote Another Admin First'), findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        // Promote TECH-104 to Admin so there are 2 admins
        final adminActor = (await firestoreService.getMember(
          AppConfig.defaultOrgId,
          'local-admin-001',
        ))!;
        await firestoreService.reviewMember(
          orgId: AppConfig.defaultOrgId,
          targetUid: 'local-tech-104',
          adminActor: adminActor,
          newStatus: MembershipStatus.approved,
          newRole: MemberRole.admin,
        );
        await tester.pumpAndSettle();

        // ADMIN-001 requests deletion -> suspended (not self-deleted!)
        await tester.scrollUntilVisible(
          find.text('Delete Account'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Delete Account'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Admins cannot self-delete'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Confirm & Suspend'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);

        // Verify status is pending_deletion, NOT deleted
        final suspendedAdmin = await firestoreService.getMember(
          AppConfig.defaultOrgId,
          'local-admin-001',
        );
        expect(suspendedAdmin?.status, MembershipStatus.pendingDeletion);

        // Second admin (TECH-104) signs in and declines -> ADMIN-001 restored as Admin
        await tester.tap(find.widgetWithText(InkWell, 'AUTOFILL').first);
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Team & Approvals'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.textContaining('Account Deletions (1)'));
        await tester.tap(find.textContaining('Account Deletions (1)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Decline & Restore'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Decline & Restore'),
          ),
        );
        await tester.pumpAndSettle();

        final restoredAdmin = await firestoreService.getMember(
          AppConfig.defaultOrgId,
          'local-admin-001',
        );
        expect(restoredAdmin?.status, MembershipStatus.approved);
        expect(restoredAdmin?.role, MemberRole.admin);
      },
    );

    testWidgets(
      'Asset deletion: technician requests with description, admin denies/approves, admin direct delete, viewer read-only',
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

        // Viewer cannot see Delete or Request Asset Deletion
        await tester.tap(find.text('AUD-001 (Viewer)'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('PC-01'));
        await tester.tap(find.text('PC-01'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Equipment'), findsNothing);
        expect(find.text('Request Asset Deletion'), findsNothing);
        expect(find.byTooltip('Delete Equipment'), findsNothing);
        expect(find.byTooltip('Request Asset Deletion'), findsNothing);

        // Sign out Viewer -> Sign in as Technician
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Sign Out'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign Out'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Sign Out'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('TECH-208'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('PC-01'));
        await tester.tap(find.text('PC-01'));
        await tester.pumpAndSettle();

        // Request deletion requires brief description
        await tester.scrollUntilVisible(
          find.text('Request Asset Deletion'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Request Asset Deletion'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Submit Request'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Please provide a brief description.'),
          findsOneWidget,
        );

        // Enter brief description and submit
        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextFormField),
          ),
          'Obsolete oscilloscope replaced by new model.',
        );
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Submit Request'),
          ),
        );
        await tester.pumpAndSettle();

        // Banner AND immutable log badge visible, duplicate disabled, still inspectable
        expect(find.text('DELETION REQUESTED'), findsNWidgets(2));
        expect(find.text('Deletion Request Pending'), findsOneWidget);
        expect(find.text('Update Status / Log Issue'), findsOneWidget);

        // Sign out Technician -> Admin denies request from EquipmentDetailsScreen
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Technician Profile'));
        await tester.pumpAndSettle();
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

        await tester.tap(find.text('ADMIN-001'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Sign In'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Team & Approvals'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.textContaining('Asset Deletions (1)'));
        await tester.tap(find.textContaining('Asset Deletions (1)'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Obsolete oscilloscope replaced by new model.'),
          findsOneWidget,
        );
        await tester.tap(find.text('View Asset'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Deny Request'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Deny Request'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Deny Request'), findsNothing);
        expect(find.text('DELETION DENIED'), findsOneWidget);

        // Admin directly deletes PC-01 -> hidden from app, retained in Firestore
        await tester.scrollUntilVisible(
          find.text('Delete Equipment'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Delete Equipment'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          'Confirmed decommissioned by admin.',
        );
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Delete'),
          ),
        );
        await tester.pumpAndSettle();

        // Check retained in Firestore with isDeleted == true
        final retained = await firestoreService.getEquipmentById(
          AppConfig.defaultOrgId,
          'PC-01',
        );
        expect(retained, isNotNull);
        expect(retained!.isDeleted, isTrue);
        expect(retained.deletionReason, 'Confirmed decommissioned by admin.');

        // Hidden from Directory and Archived tab
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Directory'));
        await tester.pumpAndSettle();
        expect(find.text('PC-01'), findsNothing);
        await tester.ensureVisible(find.text('Archived (0)'));
        await tester.tap(find.text('Archived (0)'));
        await tester.pumpAndSettle();
        expect(find.text('PC-01'), findsNothing);

        // Re-registering deleted Asset ID is rejected as reserved
        ScaffoldMessenger.of(
          tester.element(find.byType(Scaffold).first),
        ).clearSnackBars();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add Asset'));
        await tester.pumpAndSettle();
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'PC-01');
        await tester.enterText(fields.at(1), 'Replacement Unit');
        await tester.enterText(fields.at(2), 'Lab B');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Save Equipment'));
        await tester.pumpAndSettle();
        expect(find.textContaining('RESERVED_ASSET_ID'), findsOneWidget);
      },
    );
  });
}
