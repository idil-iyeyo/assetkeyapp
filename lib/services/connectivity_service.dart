// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #4.
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/utils/network_probe.dart';

/// Cross-platform connectivity and active internet reachability monitor.
///
/// Combines interface changes from `connectivity_plus` with a lightweight
/// reachability probe so captive portals or routers without WAN access are
/// treated accurately as offline.
class ConnectivityService {
  ConnectivityService({
    bool initialOnline = true,
    bool enableLiveMonitoring = true,
    Future<bool> Function()? reachabilityProbe,
  }) : _isOnline = initialOnline,
       _enableLiveMonitoring = enableLiveMonitoring, // ignore: prefer_initializing_formals
       _reachabilityProbe =
           reachabilityProbe ??
           (() => probeInternetReachability(
             AppConfig.reachabilityProbeTimeout,
           )) {
    if (_enableLiveMonitoring) {
      _startMonitoring();
    }
  }

  /// Deterministic always-online instance for unit/widget tests that do not
  /// simulate connectivity transitions.
  factory ConnectivityService.staticOnline() => ConnectivityService(
    initialOnline: true,
    enableLiveMonitoring: false,
  );

  final bool _enableLiveMonitoring;
  final Future<bool> Function() _reachabilityProbe;
  final StreamController<bool> _onlineController =
      StreamController<bool>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Future<bool>? _inFlightCheck;

  bool _isOnline;
  bool get isOnline => _isOnline;

  /// Emits whenever online/offline reachability changes.
  Stream<bool> get onOnlineChanged => _onlineController.stream;

  void _startMonitoring() {
    try {
      _connectivitySub = Connectivity().onConnectivityChanged.listen(
        (results) {
          unawaited(_evaluateResults(results));
        },
        onError: (_) {
          // On restricted web/desktop runtimes, fall back to manual/probe check.
        },
      );
    } catch (_) {
      // Ignore plugin startup errors in headless/test environments.
    }
  }

  Future<bool> _evaluateResults(List<ConnectivityResult> results) async {
    final hasTransport =
        results.isNotEmpty &&
        results.any((r) => r != ConnectivityResult.none);
    if (!hasTransport) {
      _setOnline(false);
      return false;
    }

    final reachable = await _safeProbe();
    _setOnline(reachable);
    return reachable;
  }

  Future<bool> _safeProbe() async {
    try {
      return await _reachabilityProbe();
    } catch (_) {
      return false;
    }
  }

  /// Actively checks network transport and internet reachability right now.
  Future<bool> checkConnectivityNow() {
    final existing = _inFlightCheck;
    if (existing != null) return existing;

    if (!_enableLiveMonitoring) {
      return Future<bool>.value(_isOnline);
    }

    final future = _performCheck().whenComplete(() {
      _inFlightCheck = null;
    });
    _inFlightCheck = future;
    return future;
  }

  Future<bool> _performCheck() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return await _evaluateResults(results);
    } catch (_) {
      if (kIsWeb) {
        final reachable = await _safeProbe();
        _setOnline(reachable);
        return reachable;
      }
      final reachable = await _safeProbe();
      _setOnline(reachable);
      return reachable;
    }
  }

  /// Deterministic test helper simulating online/offline transitions.
  void setSimulatedOnline(bool online) {
    _setOnline(online);
  }

  void _setOnline(bool nextOnline) {
    if (_isOnline == nextOnline) return;
    _isOnline = nextOnline;
    if (!_onlineController.isClosed) {
      _onlineController.add(nextOnline);
    }
  }

  void dispose() {
    _connectivitySub?.cancel();
    _onlineController.close();
  }
}
