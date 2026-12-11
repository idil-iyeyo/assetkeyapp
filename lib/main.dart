import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/splash_screen.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';
import 'package:assetkeyapp/services/nfc_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool firebaseAvailable = false;
  try {
    await Firebase.initializeApp();
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
    );
    firebaseAvailable = true;
  } catch (_) {
    // Runs cleanly in local seeded fallback mode when Firebase config files
    // (google-services.json / GoogleService-Info.plist) are not yet attached.
    firebaseAvailable = false;
  }

  final firestoreService = FirestoreService(
    useLocalFallback: !firebaseAvailable,
  );
  if (firebaseAvailable) {
    firestoreService.seedLabDataIfEmpty().catchError((_) {});
  }

  final authService = AuthService(
    firestoreService: firestoreService,
    useLocalFallback: !firebaseAvailable,
  );
  final nfcService = NfcService();

  runApp(
    AssetKeyApp(
      firestoreService: firestoreService,
      authService: authService,
      nfcService: nfcService,
      firebaseConfigured: firebaseAvailable,
    ),
  );
}

/// Root AssetKey application configuring MultiProvider and industrial theme.
class AssetKeyApp extends StatelessWidget {
  const AssetKeyApp({
    super.key,
    required this.firestoreService,
    required this.authService,
    required this.nfcService,
    required this.firebaseConfigured,
  });

  final FirestoreService firestoreService;
  final AuthService authService;
  final NfcService nfcService;
  final bool firebaseConfigured;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<FirestoreService>.value(value: firestoreService),
        Provider<AuthService>.value(value: authService),
        Provider<NfcService>.value(value: nfcService),
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(
            authService: authService,
            firebaseConfigured: firebaseConfigured,
          ),
        ),
        ChangeNotifierProvider<EquipmentProvider>(
          create: (_) => EquipmentProvider(firestoreService: firestoreService),
        ),
      ],
      child: MaterialApp(
        title: 'AssetKey',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: const SplashScreen(),
      ),
    );
  }
}
