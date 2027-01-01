// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #9.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:assetkeyapp/firebase_options.dart';
import 'package:assetkeyapp/providers/admin_members_provider.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/providers/theme_provider.dart';
import 'package:assetkeyapp/screens/auth_gate_router.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/services/connectivity_service.dart';
import 'package:assetkeyapp/services/deep_link_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';
import 'package:assetkeyapp/services/local_cache_store.dart';
import 'package:assetkeyapp/services/nfc_service.dart';
import 'package:assetkeyapp/services/offline_sync_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/theme_mode_selector.dart';

/// Detects unconfigured placeholder values copied from `firebase_options.dart.example`.
bool hasPlaceholderFirebaseOptions(FirebaseOptions options) {
  return options.projectId.startsWith('YOUR_') ||
      options.apiKey.startsWith('YOUR_') ||
      options.appId.startsWith('YOUR_');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  LocalCacheStore localCacheStore;
  try {
    final prefs = await SharedPreferences.getInstance();
    localCacheStore = LocalCacheStore.fromPreferences(prefs);
  } catch (_) {
    localCacheStore = LocalCacheStore.inMemory();
  }

  final themeProvider = ThemeProvider(localCacheStore: localCacheStore);
  final connectivityService = ConnectivityService();
  await connectivityService.checkConnectivityNow();

  await _bootstrapAndRun(
    localCacheStore: localCacheStore,
    themeProvider: themeProvider,
    connectivityService: connectivityService,
  );
}

Future<void> _bootstrapAndRun({
  required LocalCacheStore localCacheStore,
  required ThemeProvider themeProvider,
  required ConnectivityService connectivityService,
}) async {
  bool firebaseAvailable = false;
  String? startupError;

  try {
    final options = DefaultFirebaseOptions.currentPlatform;
    if (hasPlaceholderFirebaseOptions(options)) {
      throw StateError(
        'FIREBASE_CONFIG_MISSING: Replace placeholder values in lib/firebase_options.dart.',
      );
    }
    await Firebase.initializeApp(options: options);
    try {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
      );
    } catch (_) {
      // Persistence can throw on multi-tab or private browser windows;
      // Cloud Firestore remains online without local IndexedDB cache.
    }
    firebaseAvailable = true;
  } catch (e) {
    firebaseAvailable = false;
    startupError = e.toString();
  }

  // Release builds strictly fail closed rather than booting into seeded demo mode.
  if (kReleaseMode && !firebaseAvailable) {
    runApp(
      StartupFailureApp(
        themeProvider: themeProvider,
        errorDetails:
            startupError ??
            'Unable to initialize Cloud Firebase configuration.',
        onRetry: () {
          _bootstrapAndRun(
            localCacheStore: localCacheStore,
            themeProvider: themeProvider,
            connectivityService: connectivityService,
          );
        },
      ),
    );
    return;
  }

  final useLocalFallback = !firebaseAvailable && !kReleaseMode;
  final firestoreService = FirestoreService(useLocalFallback: useLocalFallback);
  final authService = AuthService(
    firestoreService: firestoreService,
    useLocalFallback: useLocalFallback,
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
      themeProvider: themeProvider,
    ),
  );
}

/// Fail-closed startup screen rendered in release builds when Firebase fails
/// to initialize or contains placeholder configuration.
class StartupFailureApp extends StatelessWidget {
  const StartupFailureApp({
    super.key,
    required this.themeProvider,
    required this.errorDetails,
    required this.onRetry,
  });

  final ThemeProvider themeProvider;
  final String errorDetails;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ThemeProvider>.value(
      value: themeProvider,
      child: Builder(
        builder: (context) {
          final themeMode = context.watch<ThemeProvider>().themeMode;
          return MaterialApp(
            title: 'AssetKey',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            home: _StartupFailureScreen(
              errorDetails: errorDetails,
              onRetry: onRetry,
            ),
          );
        },
      ),
    );
  }
}

class _StartupFailureScreen extends StatelessWidget {
  const _StartupFailureScreen({
    required this.errorDetails,
    required this.onRetry,
  });

  final String errorDetails;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Scaffold(
      backgroundColor: palette.appBackground,
      appBar: AppBar(
        title: const Text('AssetKey'),
        actions: const [ThemeModeIconButton()],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: palette.cardSurface,
                  borderRadius: AppDimensions.borderRadius,
                  border: Border.all(
                    color: palette.brokenText.withValues(alpha: 0.35),
                    width: AppDimensions.borderWidth,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 36,
                      color: palette.brokenText,
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      header: true,
                      child: Text(
                        'Unable to Start AssetKey',
                        textAlign: TextAlign.center,
                        style: AppTypography.heading(
                          fontSize: 20,
                          color: palette.primaryText,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Cloud authentication and database services could not be initialized. Demo mode is disabled in production builds.',
                      textAlign: TextAlign.center,
                      style: AppTypography.body(
                        fontSize: 13,
                        color: palette.secondaryText,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.brokenFill,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: palette.brokenText.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        errorDetails,
                        style: AppTypography.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: palette.brokenText,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry Connection'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Root AssetKey application configuring MultiProvider, AuthGateRouter, and Light/Dark themes.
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
    this.themeProvider,
  });

  final FirestoreService firestoreService;
  final AuthService authService;
  final NfcService nfcService;
  final bool firebaseConfigured;
  final DeepLinkService? deepLinkService;
  final ConnectivityService? connectivityService;
  final LocalCacheStore? localCacheStore;
  final ThemeProvider? themeProvider;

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
        if (themeProvider != null)
          ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider!)
        else
          ChangeNotifierProvider<ThemeProvider>(
            create: (_) => ThemeProvider(localCacheStore: resolvedCache),
          ),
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
      child: Builder(
        builder: (context) {
          final themeMode = context.select<ThemeProvider, ThemeMode>(
            (p) => p.themeMode,
          );
          return MaterialApp(
            title: 'AssetKey',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            home: const AuthGateRouter(),
          );
        },
      ),
    );
  }
}
