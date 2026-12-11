import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/services/firestore_service.dart';

/// User-facing authentication exception with terse technical diagnostics.
class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Manages FirebaseAuth and `users/{uid}` profile creation, with a clean
/// local fallback account (`tech104@facility.local` / `assetkey123`) when
/// Firebase configuration files are not yet attached.
class AuthService {
  AuthService({
    required FirestoreService firestoreService,
    bool useLocalFallback = false,
  }) : _firestoreService = firestoreService, // ignore: prefer_initializing_formals
       _useLocalFallback = useLocalFallback { // ignore: prefer_initializing_formals
    _seedDefaultLocalCredential();
  }

  final FirestoreService _firestoreService;
  bool _useLocalFallback;
  bool get isLocalFallbackMode => _useLocalFallback;

  final StreamController<AppUser?> _localAuthController =
      StreamController<AppUser?>.broadcast();
  final Map<String, ({String password, AppUser user})> _localAccounts =
      <String, ({String password, AppUser user})>{};
  AppUser? _currentLocalUser;

  void _seedDefaultLocalCredential() {
    const email = 'tech104@facility.local';
    _localAccounts[email] = (
      password: 'assetkey123',
      user: AppUser(
        uid: 'local-tech-104',
        fullName: 'Facility Duty Technician',
        staffId: 'TECH-104',
        email: email,
        role: 'technician',
        createdAt: DateTime(2026, 1, 15, 8, 0),
      ),
    );
  }

  void setLocalFallbackMode(bool enabled) {
    if (_useLocalFallback == enabled) return;
    _useLocalFallback = enabled;
    _firestoreService.setLocalFallbackMode(enabled);
    if (!enabled) {
      _currentLocalUser = null;
    }
    _localAuthController.add(_currentLocalUser);
  }

  /// Emits the authenticated [AppUser] (or `null` when signed out).
  Stream<AppUser?> authStateChanges() {
    if (_useLocalFallback) {
      return Stream<AppUser?>.multi((controller) {
        controller.add(_currentLocalUser);
        final sub = _localAuthController.stream.listen((user) {
          if (!controller.isClosed) {
            controller.add(user);
          }
        });
        controller.onCancel = () => sub.cancel();
      });
    }

    return FirebaseAuth.instance.authStateChanges().asyncMap((firebaseUser) async {
      if (firebaseUser == null) return null;
      final profile = await _firestoreService.getUserProfile(firebaseUser.uid);
      if (profile != null) return profile;

      final fallbackProfile = AppUser(
        uid: firebaseUser.uid,
        fullName: firebaseUser.displayName?.trim().isNotEmpty == true
            ? firebaseUser.displayName!.trim()
            : 'Facility Technician',
        staffId: 'TECH-001',
        email: firebaseUser.email ?? '',
        role: 'technician',
        createdAt: DateTime.now(),
      );
      await _firestoreService.saveUserProfile(fallbackProfile);
      return fallbackProfile;
    });
  }

  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();

    if (_useLocalFallback) {
      final record = _localAccounts[normalizedEmail];
      if (record == null || record.password != password) {
        throw const AuthException(
          'AUTH_FAILED: Invalid email or password credential.',
        );
      }
      _currentLocalUser = record.user;
      _localAuthController.add(_currentLocalUser);
      return record.user;
    }

    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthException('AUTH_FAILED: Empty user session returned.');
      }
      final profile = await _firestoreService.getUserProfile(user.uid);
      if (profile != null) return profile;

      final created = AppUser(
        uid: user.uid,
        fullName: user.displayName?.trim().isNotEmpty == true
            ? user.displayName!.trim()
            : 'Facility Technician',
        staffId: 'TECH-001',
        email: user.email ?? normalizedEmail,
        role: 'technician',
        createdAt: DateTime.now(),
      );
      await _firestoreService.saveUserProfile(created);
      return created;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseAuthError(e));
    }
  }

  Future<AppUser> register({
    required String fullName,
    required String staffId,
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedStaffId = staffId.trim().toUpperCase();
    final cleanName = fullName.trim();

    if (_useLocalFallback) {
      if (_localAccounts.containsKey(normalizedEmail)) {
        throw const AuthException(
          'AUTH_CONFLICT: Email address is already registered.',
        );
      }
      final newUser = AppUser(
        uid: 'local-${DateTime.now().millisecondsSinceEpoch}',
        fullName: cleanName,
        staffId: normalizedStaffId,
        email: normalizedEmail,
        role: 'technician',
        createdAt: DateTime.now(),
      );
      _localAccounts[normalizedEmail] = (password: password, user: newUser);
      await _firestoreService.saveUserProfile(newUser);
      _currentLocalUser = newUser;
      _localAuthController.add(newUser);
      return newUser;
    }

    try {
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
            email: normalizedEmail,
            password: password,
          );
      final firebaseUser = credential.user;
      if (firebaseUser == null) {
        throw const AuthException('AUTH_FAILED: Account creation failed.');
      }
      await firebaseUser.updateDisplayName(cleanName);

      final appUser = AppUser(
        uid: firebaseUser.uid,
        fullName: cleanName,
        staffId: normalizedStaffId,
        email: normalizedEmail,
        role: 'technician',
        createdAt: DateTime.now(),
      );
      await _firestoreService.saveUserProfile(appUser);
      return appUser;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseAuthError(e));
    }
  }

  Future<void> signOut() async {
    if (_useLocalFallback) {
      _currentLocalUser = null;
      _localAuthController.add(null);
      return;
    }
    await FirebaseAuth.instance.signOut();
  }

  String _mapFirebaseAuthError(FirebaseAuthException e) {
    return switch (e.code) {
      'user-not-found' || 'wrong-password' || 'invalid-credential' =>
        'AUTH_FAILED: Invalid email or password credential.',
      'invalid-email' => 'AUTH_INPUT: Malformed email address format.',
      'email-already-in-use' =>
        'AUTH_CONFLICT: Email address is already registered.',
      'weak-password' =>
        'AUTH_POLICY: Password must contain at least 6 characters.',
      'network-request-failed' =>
        'NET_OFFLINE: Unable to reach authentication server.',
      'too-many-requests' =>
        'AUTH_RATE_LIMIT: Too many attempts. Retry shortly.',
      _ => 'AUTH_ERROR (${e.code}): ${e.message ?? 'Authentication error.'}',
    };
  }

  void dispose() {
    _localAuthController.close();
  }
}
