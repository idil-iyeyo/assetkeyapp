import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';

/// Authentication state container bridging [AuthService] to the UI layer.
class AuthProvider extends ChangeNotifier {
  AuthProvider({
    required AuthService authService,
    required bool firebaseConfigured,
    FirestoreService? firestoreService,
  }) : _authService = authService, // ignore: prefer_initializing_formals
       _firebaseConfigured = firebaseConfigured, // ignore: prefer_initializing_formals
       _firestoreService = firestoreService { // ignore: prefer_initializing_formals
    _authSubscription = _authService.authStateChanges().listen(
      (user) {
        _currentUser = user;
        _isInitializing = false;
        if (user != null) {
          _triggerPostAuthSeed();
        }
        notifyListeners();
      },
      onError: (Object error) {
        _errorMessage = error.toString();
        _isInitializing = false;
        notifyListeners();
      },
    );
  }

  final AuthService _authService;
  final bool _firebaseConfigured;
  final FirestoreService? _firestoreService;
  StreamSubscription<AppUser?>? _authSubscription;
  bool _hasSeededCloud = false;

  void _triggerPostAuthSeed() {
    if (_hasSeededCloud || !_firebaseConfigured || isLocalFallbackMode) return;
    final service = _firestoreService;
    if (service == null) return;
    _hasSeededCloud = true;
    unawaited(service.seedLabDataIfEmpty().catchError((_) {}));
  }

  AppUser? _currentUser;
  AppUser? get currentUser => _currentUser;

  bool get isAuthenticated => _currentUser != null;

  bool _isInitializing = true;
  bool get isInitializing => _isInitializing;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  bool get isLocalFallbackMode => _authService.isLocalFallbackMode;
  bool get firebaseConfigured => _firebaseConfigured;

  Stream<AppUser?> authStateChanges() => _authService.authStateChanges();

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  void toggleDataMode(bool useLocalFallback) {
    if (!_firebaseConfigured && !useLocalFallback) return;
    _authService.setLocalFallbackMode(useLocalFallback);
    notifyListeners();
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _currentUser = await _authService.signIn(
        email: email,
        password: password,
      );
      _triggerPostAuthSeed();
      return true;
    } on AuthException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'AUTH_ERROR: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> register({
    required String fullName,
    required String staffId,
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _currentUser = await _authService.register(
        fullName: fullName,
        staffId: staffId,
        email: email,
        password: password,
      );
      _triggerPostAuthSeed();
      return true;
    } on AuthException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'REGISTER_ERROR: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authService.signOut();
      _currentUser = null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
