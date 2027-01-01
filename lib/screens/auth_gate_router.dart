// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/screens/account_gate_screen.dart';
import 'package:assetkeyapp/screens/login_screen.dart';
import 'package:assetkeyapp/screens/main_shell_screen.dart';
import 'package:assetkeyapp/screens/offline_gate_screen.dart';
import 'package:assetkeyapp/screens/splash_screen.dart';

/// Declarative root router driven by [AuthProvider.gateState].
/// Ensures instant unlock on Admin approval and instant lockout (popping any
/// pushed routes) on mid-session suspension or sign-out.
class AuthGateRouter extends StatefulWidget {
  const AuthGateRouter({super.key});

  @override
  State<AuthGateRouter> createState() => _AuthGateRouterState();
}

class _AuthGateRouterState extends State<AuthGateRouter> {
  bool _minSplashElapsed = false;
  Timer? _splashTimer;
  AuthGateState? _lastGateState;
  bool? _lastShowingOfflineGate;

  @override
  void initState() {
    super.initState();
    _splashTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _minSplashElapsed = true);
    });
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gateState = context.select<AuthProvider, AuthGateState>(
      (p) => p.gateState,
    );
    final isInitializing = context.select<AuthProvider, bool>(
      (p) => p.isInitializing,
    );
    final isOnline = context.select<AuthProvider, bool>(
      (p) => p.isOnline,
    );

    final effectiveGate =
        (!_minSplashElapsed || isInitializing)
        ? AuthGateState.initializing
        : gateState;

    final showingOfflineGate =
        effectiveGate == AuthGateState.signedOut && !isOnline;

    final gateChanged =
        _lastGateState != null &&
        _lastGateState != effectiveGate &&
        effectiveGate != AuthGateState.initializing;
    final offlineGateChanged =
        _lastShowingOfflineGate != null &&
        _lastShowingOfflineGate != showingOfflineGate &&
        effectiveGate != AuthGateState.initializing;

    if (gateChanged || offlineGateChanged) {
      final previousGate = _lastGateState;
      _lastGateState = effectiveGate;
      _lastShowingOfflineGate = showingOfflineGate;
      if (previousGate != AuthGateState.initializing) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.of(context).popUntil((route) => route.isFirst);
        });
      }
    } else {
      _lastGateState = effectiveGate;
      _lastShowingOfflineGate = showingOfflineGate;
    }

    if (showingOfflineGate) {
      return const OfflineGateScreen();
    }

    return switch (effectiveGate) {
      AuthGateState.initializing => const SplashScreen(),
      AuthGateState.signedOut => const LoginScreen(),
      AuthGateState.emailUnverified ||
      AuthGateState.pendingApproval ||
      AuthGateState.rejected ||
      AuthGateState.suspended => const AccountGateScreen(),
      AuthGateState.approved => const MainShellScreen(),
    };
  }
}
