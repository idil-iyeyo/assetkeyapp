import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/firebase_options.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/splash_screen.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/services/deep_link_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';
import 'package:assetkeyapp/services/nfc_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool firebaseAvailable = false;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    try {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
      );
    } catch (_) {
      // Persistence can throw on multi-tab or private browser windows;
      // Cloud Firestore remains online without local IndexedDB cache.
    }
    firebaseAvailable = true;
  } catch (_) {
    // Runs cleanly in local seeded fallback mode when Firebase config files
    // (firebase_options.dart / google-services.json) are not yet attached.
    firebaseAvailable = false;
  }

  final firestoreService = FirestoreService(
    useLocalFallback: !firebaseAvailable,
  );
  final authService = AuthService(
    firestoreService: firestoreService,
    useLocalFallback: !firebaseAvailable,
  );
  final nfcService = NfcService();
  final deepLinkService = DeepLinkService();

  runApp(
    AssetKeyApp(
      firestoreService: firestoreService,
      authService: authService,
      nfcService: nfcService,
      firebaseConfigured: firebaseAvailable,
      deepLinkService: deepLinkService,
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
    this.deepLinkService,
  });

  final FirestoreService firestoreService;
  final AuthService authService;
  final NfcService nfcService;
  final bool firebaseConfigured;
  final DeepLinkService? deepLinkService;

  @override
  Widget build(BuildContext context) {
    final resolvedDeepLinkService = deepLinkService ?? DeepLinkService();

    return MultiProvider(
      providers: [
        Provider<FirestoreService>.value(value: firestoreService),
        Provider<AuthService>.value(value: authService),
        Provider<NfcService>.value(value: nfcService),
        Provider<DeepLinkService>.value(value: resolvedDeepLinkService),
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(
            authService: authService,
            firebaseConfigured: firebaseConfigured,
            firestoreService: firestoreService,
          ),
        ),
        ChangeNotifierProxyProvider<AuthProvider, EquipmentProvider>(
          create: (_) => EquipmentProvider(
            firestoreService: firestoreService,
            requireAuth: firebaseConfigured,
          ),
          update: (_, auth, equipment) {
            final provider = equipment ??
                EquipmentProvider(
                  firestoreService: firestoreService,
                  requireAuth: firebaseConfigured,
                );
            provider.syncAuthState(isAuthenticated: auth.isAuthenticated);
            return provider;
          },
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
