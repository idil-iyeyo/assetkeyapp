import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:assetkeyapp/firebase_options.dart';
import 'package:assetkeyapp/providers/admin_members_provider.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/auth_gate_router.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/services/connectivity_service.dart';
import 'package:assetkeyapp/services/deep_link_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';
import 'package:assetkeyapp/services/local_cache_store.dart';
import 'package:assetkeyapp/services/nfc_service.dart';
import 'package:assetkeyapp/services/offline_sync_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  LocalCacheStore localCacheStore;
  try {
    final prefs = await SharedPreferences.getInstance();
    localCacheStore = LocalCacheStore.fromPreferences(prefs);
  } catch (_) {
    localCacheStore = LocalCacheStore.inMemory();
  }

  final connectivityService = ConnectivityService();
  await connectivityService.checkConnectivityNow();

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
    localCacheStore: localCacheStore,
    connectivityService: connectivityService,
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
      connectivityService: connectivityService,
      localCacheStore: localCacheStore,
    ),
  );
}

/// Root AssetKey application configuring MultiProvider, AuthGateRouter, and theme.
class AssetKeyApp extends StatelessWidget {
  const AssetKeyApp({
    super.key,
    required this.firestoreService,
    required this.authService,
    required this.nfcService,
    required this.firebaseConfigured,
    this.deepLinkService,
    this.connectivityService,
    this.localCacheStore,
  });

  final FirestoreService firestoreService;
  final AuthService authService;
  final NfcService nfcService;
  final bool firebaseConfigured;
  final DeepLinkService? deepLinkService;
  final ConnectivityService? connectivityService;
  final LocalCacheStore? localCacheStore;

  @override
  Widget build(BuildContext context) {
    final resolvedDeepLinkService = deepLinkService ?? DeepLinkService();
    final resolvedConnectivity =
        connectivityService ?? ConnectivityService.staticOnline();
    final resolvedCache = localCacheStore ?? LocalCacheStore.inMemory();

    return MultiProvider(
      providers: [
        Provider<FirestoreService>.value(value: firestoreService),
        Provider<AuthService>.value(value: authService),
        Provider<NfcService>.value(value: nfcService),
        Provider<DeepLinkService>.value(value: resolvedDeepLinkService),
        Provider<ConnectivityService>.value(value: resolvedConnectivity),
        Provider<LocalCacheStore>.value(value: resolvedCache),
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(
            authService: authService,
            firebaseConfigured: firebaseConfigured,
            firestoreService: firestoreService,
            connectivityService: resolvedConnectivity,
            localCacheStore: resolvedCache,
          ),
        ),
        ChangeNotifierProxyProvider<AuthProvider, OfflineSyncService>(
          create: (_) => OfflineSyncService(
            firestoreService: firestoreService,
            localCacheStore: resolvedCache,
            connectivityService: resolvedConnectivity,
          ),
          update: (_, auth, syncService) {
            final service =
                syncService ??
                OfflineSyncService(
                  firestoreService: firestoreService,
                  localCacheStore: resolvedCache,
                  connectivityService: resolvedConnectivity,
                );
            service.syncAuthContext(
              isApproved: auth.isApprovedAccess,
              orgId: auth.activeOrgId,
              uid: auth.session?.uid,
              actor: auth.currentActor,
            );
            return service;
          },
        ),
        ChangeNotifierProxyProvider2<
          AuthProvider,
          OfflineSyncService,
          EquipmentProvider
        >(
          create: (ctx) => EquipmentProvider(
            firestoreService: firestoreService,
            localCacheStore: resolvedCache,
            connectivityService: resolvedConnectivity,
            offlineSyncService: ctx.read<OfflineSyncService>(),
          ),
          update: (_, auth, syncService, equipment) {
            final provider =
                equipment ??
                EquipmentProvider(
                  firestoreService: firestoreService,
                  localCacheStore: resolvedCache,
                  connectivityService: resolvedConnectivity,
                  offlineSyncService: syncService,
                );
            provider.syncDependencies(
              localCacheStore: resolvedCache,
              connectivityService: resolvedConnectivity,
              offlineSyncService: syncService,
            );
            provider.syncAuthState(
              isApproved: auth.isApprovedAccess,
              orgId: auth.activeOrgId,
            );
            return provider;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, AdminMembersProvider>(
          create: (_) => AdminMembersProvider(
            firestoreService: firestoreService,
          ),
          update: (_, auth, adminMembers) {
            final provider =
                adminMembers ??
                AdminMembersProvider(firestoreService: firestoreService);
            provider.syncAdminAccess(
              isAdmin: auth.isAdmin,
              orgId: auth.activeOrgId,
            );
            return provider;
          },
        ),
      ],
      child: MaterialApp(
        title: 'AssetKey',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: const AuthGateRouter(),
      ),
    );
  }
}
