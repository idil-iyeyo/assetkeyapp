// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #2, #4, #6, #9.
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/services/connectivity_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';
import 'package:assetkeyapp/services/local_cache_store.dart';

/// User-facing authentication exception with terse technical diagnostics.
class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Authenticated session snapshot carrying Firebase email-verification state
/// and the user's private `users/{uid}` profile.
class AuthSession {
  const AuthSession({
    required this.uid,
    required this.email,
    required this.emailVerified,
    required this.profile,
    required this.activeOrgId,
  });

  final String uid;
  final String email;
  final bool emailVerified;
  final AppUser profile;
  final String activeOrgId;
}

/// Manages Firebase Auth (Email/Password + mandatory Email Verification link)
/// and private `users/{uid}` profiles, with local sandbox accounts for dev/tests.
class AuthService {
  AuthService({
    required FirestoreService firestoreService,
    bool useLocalFallback = false,
    LocalCacheStore? localCacheStore,
    ConnectivityService? connectivityService,
    @visibleForTesting bool? allowLocalFallback,
  }) : _firestoreService = firestoreService, // ignore: prefer_initializing_formals
       _allowLocalFallback = allowLocalFallback ?? !kReleaseMode,
       _useLocalFallback =
           useLocalFallback && (allowLocalFallback ?? !kReleaseMode),
       _localCacheStore = localCacheStore ?? LocalCacheStore.inMemory(),
       _connectivityService =
           connectivityService ?? ConnectivityService.staticOnline() {
    if (_useLocalFallback) {
      _seedDefaultLocalCredentials();
    }
  }

  final FirestoreService _firestoreService;
  final LocalCacheStore _localCacheStore;
  final ConnectivityService _connectivityService;
  final bool _allowLocalFallback;
  bool _useLocalFallback;
  bool get isLocalFallbackMode => _useLocalFallback;
  bool get allowLocalFallback => _allowLocalFallback;

  final StreamController<AuthSession?> _localAuthController =
      StreamController<AuthSession?>.broadcast();
  final Map<String, _LocalCredentialRecord> _localAccounts =
      <String, _LocalCredentialRecord>{};
  AuthSession? _currentLocalSession;
  Completer<void>? _registrationGate;
  Completer<void>? _signInGate;
  int _verificationEmailsSentCount = 0;
  int _passwordResetEmailsSentCount = 0;

  /// Number of verification emails sent in this session (used by sandbox tests).
  int get verificationEmailsSentCount => _verificationEmailsSentCount;

  /// Number of password reset emails sent in this session (used by sandbox tests).
  int get passwordResetEmailsSentCount => _passwordResetEmailsSentCount;

  void _seedDefaultLocalCredentials() {
    const orgId = AppConfig.defaultOrgId;
    const seeds = <({
      String uid,
      String email,
      String fullName,
      String staffId,
      bool emailVerified,
      int month,
      int day,
    })>[
      (
        uid: 'local-admin-001',
        email: 'admin@facility.local',
        fullName: 'Dr. Maya Lin',
        staffId: 'ADMIN-001',
        emailVerified: true,
        month: 1,
        day: 5,
      ),
      (
        uid: 'local-tech-104',
        email: 'tech104@facility.local',
        fullName: 'Ali Rahman',
        staffId: 'TECH-104',
        emailVerified: true,
        month: 1,
        day: 15,
      ),
      (
        uid: 'local-tech-208',
        email: 'tech208@facility.local',
        fullName: 'Siti Nurhaliza',
        staffId: 'TECH-208',
        emailVerified: true,
        month: 1,
        day: 20,
      ),
      (
        uid: 'local-viewer-001',
        email: 'viewer@facility.local',
        fullName: 'Hana Tan',
        staffId: 'AUD-001',
        emailVerified: true,
        month: 2,
        day: 1,
      ),
      (
        uid: 'local-tech-310',
        email: 'newtech@facility.local',
        fullName: 'Rizal Hakim',
        staffId: 'TECH-310',
        emailVerified: true,
        month: 2,
        day: 10,
      ),
    ];

    for (final seed in seeds) {
      _localAccounts[seed.email] = _LocalCredentialRecord(
        password: 'assetkey123',
        emailVerified: seed.emailVerified,
        user: AppUser(
          uid: seed.uid,
          fullName: seed.fullName,
          staffId: seed.staffId,
          email: seed.email,
          activeOrgId: orgId,
          orgIds: const <String>[orgId],
          createdAt: DateTime(2026, seed.month, seed.day, 8, 0),
        ),
      );
    }
  }

  void setLocalFallbackMode(bool enabled) {
    final effective = enabled && _allowLocalFallback;
    if (_useLocalFallback == effective) return;
    _useLocalFallback = effective;
    _firestoreService.setLocalFallbackMode(effective);
    if (effective && _localAccounts.isEmpty) {
      _seedDefaultLocalCredentials();
    }
    if (!effective) {
      _currentLocalSession = null;
    }
    _localAuthController.add(_currentLocalSession);
  }

  AuthSession _buildLocalSession(_LocalCredentialRecord record) {
    return AuthSession(
      uid: record.user.uid,
      email: record.user.email,
      emailVerified: record.emailVerified,
      profile: record.user,
      activeOrgId: record.user.activeOrgId,
    );
  }

  /// Sandbox/test helper restoring a previously authenticated local session
  /// (e.g., to simulate cold-starting the app while already signed in offline).
  void restoreLocalSession(AuthSession? session) {
    if (!_allowLocalFallback || !_useLocalFallback) return;
    _currentLocalSession = session;
    _localAuthController.add(session);
  }

  AppUser _fallbackUserFromFirebase(User firebaseUser) {
    return AppUser(
      uid: firebaseUser.uid,
      fullName: firebaseUser.displayName?.trim().isNotEmpty == true
          ? firebaseUser.displayName!.trim()
          : 'Facility Worker',
      staffId: 'UNASSIGNED',
      email: (firebaseUser.email ?? '').trim().toLowerCase(),
      activeOrgId: AppConfig.defaultOrgId,
      orgIds: const <String>[AppConfig.defaultOrgId],
      createdAt: DateTime.now(),
    );
  }

  Future<AppUser> _ensureCloudProfile(User firebaseUser) async {
    if (!_connectivityService.isOnline) {
      final cachedLocal = _localCacheStore.readUserProfile(firebaseUser.uid);
      if (cachedLocal != null) return cachedLocal;
      final cachedFirestore = await _firestoreService.getUserProfile(
        firebaseUser.uid,
        cacheOnly: true,
      );
      if (cachedFirestore != null) {
        await _localCacheStore.saveUserProfile(cachedFirestore);
        return cachedFirestore;
      }
      return _fallbackUserFromFirebase(firebaseUser);
    }

    final existing = await _firestoreService.getUserProfile(firebaseUser.uid);
    if (existing != null) {
      await _localCacheStore.saveUserProfile(existing);
      return existing;
    }

    final created = _fallbackUserFromFirebase(firebaseUser);
    try {
      await _firestoreService.createUserProfile(created);
    } catch (_) {
      final cachedLocal = _localCacheStore.readUserProfile(firebaseUser.uid);
      if (cachedLocal != null) return cachedLocal;
      rethrow;
    }
    await _localCacheStore.saveUserProfile(created);
    return created;
  }

  /// Emits the active [AuthSession] (or `null` when signed out). Uses
  /// `userChanges()` in cloud mode so `reload()` / email verification propagates.
  Stream<AuthSession?> sessionChanges() {
    if (_useLocalFallback) {
      return Stream<AuthSession?>.multi((controller) {
        controller.add(_currentLocalSession);
        final sub = _localAuthController.stream.listen((session) {
          if (!controller.isClosed) {
            controller.add(session);
          }
        });
        controller.onCancel = () => sub.cancel();
      });
    }

    return FirebaseAuth.instance.userChanges().asyncMap((firebaseUser) async {
      if (firebaseUser == null) return null;
      final regGate = _registrationGate;
      if (regGate != null) {
        await regGate.future;
      }
      final signInGate = _signInGate;
      if (signInGate != null) {
        await signInGate.future;
      }
      final current = FirebaseAuth.instance.currentUser;
      if (current == null) return null;
      final profile = await _ensureCloudProfile(current);
      return AuthSession(
        uid: current.uid,
        email: (current.email ?? profile.email).trim().toLowerCase(),
        emailVerified: current.emailVerified,
        profile: profile,
        activeOrgId: profile.activeOrgId,
      );
    });
  }

  Future<void> _rejectIfDeletionBlocked({
    required String orgId,
    required String uid,
    required bool signOutFirebase,
  }) async {
    OrgMember? member;
    if (_useLocalFallback || _connectivityService.isOnline) {
      try {
        member = await _firestoreService.getMember(orgId, uid);
      } catch (_) {
        member = _localCacheStore.readOrgMember(orgId, uid);
      }
    } else {
      member = _localCacheStore.readOrgMember(orgId, uid);
    }

    if (member == null || !member.status.blocksLogin) return;

    await _localCacheStore.clearOrgMember(orgId, uid);
    if (signOutFirebase) {
      await FirebaseAuth.instance.signOut();
    }
    if (member.status == MembershipStatus.pendingDeletion) {
      throw const AuthException(
        'ACCOUNT_SUSPENDED: Your account is suspended pending administrator deletion approval.',
      );
    }
    throw const AuthException(
      'ACCOUNT_DELETED: This account has been permanently deleted by an administrator.',
    );
  }

  Future<AuthSession> signIn({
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
      await _rejectIfDeletionBlocked(
        orgId: record.user.activeOrgId,
        uid: record.user.uid,
        signOutFirebase: false,
      );
      final session = _buildLocalSession(record);
      _currentLocalSession = session;
      await _localCacheStore.saveUserProfile(record.user);
      _localAuthController.add(session);
      return session;
    }

    final gate = Completer<void>();
    _signInGate = gate;
    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthException('AUTH_FAILED: Empty user session returned.');
      }
      final profile = await _ensureCloudProfile(user);
      await _rejectIfDeletionBlocked(
        orgId: profile.activeOrgId,
        uid: user.uid,
        signOutFirebase: true,
      );
      if (user.emailVerified && _connectivityService.isOnline) {
        await _firestoreService.submitPendingMembership(
          orgId: profile.activeOrgId,
          user: profile,
          verifiedEmail: user.email ?? normalizedEmail,
        );
      }
      return AuthSession(
        uid: user.uid,
        email: (user.email ?? normalizedEmail).trim().toLowerCase(),
        emailVerified: user.emailVerified,
        profile: profile,
        activeOrgId: profile.activeOrgId,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseAuthError(e));
    } finally {
      if (!gate.isCompleted) {
        gate.complete();
      }
      if (identical(_signInGate, gate)) {
        _signInGate = null;
      }
    }
  }

  /// Stage 1 of the verified-worker onboarding flow:
  /// Creates the Firebase Auth account, sends a verification email, and writes
  /// ONLY the private `users/{uid}` profile. Organization membership is NOT
  /// submitted until the email address is cryptographically verified.
  Future<AuthSession> register({
    required String fullName,
    required String staffId,
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedStaffId = staffId.trim().toUpperCase();
    final cleanName = fullName.trim();

    if (!AppConfig.staffIdPattern.hasMatch(normalizedStaffId)) {
      throw const AuthException(
        'AUTH_INPUT: Staff ID must be 2–32 chars (A-Z, 0-9, "-", "_").',
      );
    }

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
        activeOrgId: AppConfig.defaultOrgId,
        orgIds: const <String>[AppConfig.defaultOrgId],
        createdAt: DateTime.now(),
      );
      final record = _LocalCredentialRecord(
        password: password,
        emailVerified: false,
        user: newUser,
      );
      _localAccounts[normalizedEmail] = record;
      await _firestoreService.createUserProfile(newUser);
      await _localCacheStore.saveUserProfile(newUser);
      _verificationEmailsSentCount++;
      final session = _buildLocalSession(record);
      _currentLocalSession = session;
      _localAuthController.add(session);
      return session;
    }

    final gate = Completer<void>();
    _registrationGate = gate;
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
      await firebaseUser.getIdToken(true);
      await firebaseUser.updateDisplayName(cleanName);

      final resolvedEmail =
          (firebaseUser.email ?? normalizedEmail).trim().toLowerCase();
      final appUser = AppUser(
        uid: firebaseUser.uid,
        fullName: cleanName,
        staffId: normalizedStaffId,
        email: resolvedEmail,
        activeOrgId: AppConfig.defaultOrgId,
        orgIds: const <String>[AppConfig.defaultOrgId],
        createdAt: DateTime.now(),
      );
      await _firestoreService.createUserProfile(appUser);
      await _localCacheStore.saveUserProfile(appUser);
      await firebaseUser.sendEmailVerification();
      _verificationEmailsSentCount++;

      return AuthSession(
        uid: firebaseUser.uid,
        email: resolvedEmail,
        emailVerified: firebaseUser.emailVerified,
        profile: appUser,
        activeOrgId: appUser.activeOrgId,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseAuthError(e));
    } finally {
      if (!gate.isCompleted) {
        gate.complete();
      }
      if (identical(_registrationGate, gate)) {
        _registrationGate = null;
      }
    }
  }

  /// Reloads the Firebase user and forces an ID token refresh so
  /// `request.auth.token.email_verified` updates immediately in Firestore Rules.
  /// When verified, idempotently creates the pending org membership request.
  Future<AuthSession?> refreshEmailVerificationAndSubmitMembership() async {
    if (_useLocalFallback) {
      final current = _currentLocalSession;
      if (current == null) return null;
      if (current.emailVerified) {
        await _firestoreService.submitPendingMembership(
          orgId: current.activeOrgId,
          user: current.profile,
          verifiedEmail: current.email,
        );
      }
      return current;
    }

    final firebaseUser = FirebaseAuth.instance.currentUser;
    if (firebaseUser == null) return null;

    try {
      await firebaseUser.reload();
      await firebaseUser.getIdToken(true);
      final refreshed = FirebaseAuth.instance.currentUser;
      if (refreshed == null) return null;

      final profile = await _ensureCloudProfile(refreshed);
      if (refreshed.emailVerified) {
        await _firestoreService.submitPendingMembership(
          orgId: profile.activeOrgId,
          user: profile,
          verifiedEmail: refreshed.email ?? profile.email,
        );
      }

      return AuthSession(
        uid: refreshed.uid,
        email: (refreshed.email ?? profile.email).trim().toLowerCase(),
        emailVerified: refreshed.emailVerified,
        profile: profile,
        activeOrgId: profile.activeOrgId,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseAuthError(e));
    }
  }

  Future<void> resendVerificationEmail() async {
    if (_useLocalFallback) {
      _verificationEmailsSentCount++;
      return;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const AuthException('AUTH_REQUIRED: No active user session.');
    }
    try {
      await user.sendEmailVerification();
      _verificationEmailsSentCount++;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_mapFirebaseAuthError(e));
    }
  }

  /// Sends a password reset link without revealing whether the email exists.
  Future<void> sendPasswordResetEmail({required String email}) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty || !AppConfig.emailPattern.hasMatch(normalizedEmail)) {
      throw const AuthException(
        'AUTH_INPUT: Enter a valid email address.',
      );
    }

    if (_useLocalFallback) {
      _passwordResetEmailsSentCount++;
      return;
    }

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: normalizedEmail,
      );
      _passwordResetEmailsSentCount++;
    } on FirebaseAuthException catch (e) {
      // Avoid account-enumeration leaks by treating missing users as success.
      if (e.code == 'user-not-found') return;
      throw AuthException(_mapFirebaseAuthError(e));
    }
  }

  /// Sandbox-only helper for testing Stage 1 -> Stage 2 without SMTP mail.
  /// Strictly a no-op outside local fallback mode and release builds.
  Future<AuthSession?> simulateSandboxEmailVerification() async {
    if (!_allowLocalFallback || !_useLocalFallback) return null;
    final current = _currentLocalSession;
    if (current == null) return null;
    final record = _localAccounts[current.email];
    if (record == null) return null;

    record.emailVerified = true;
    final updated = _buildLocalSession(record);
    _currentLocalSession = updated;

    await _firestoreService.submitPendingMembership(
      orgId: updated.activeOrgId,
      user: updated.profile,
      verifiedEmail: updated.email,
    );
    _localAuthController.add(updated);
    return updated;
  }

  Future<void> updateCurrentDisplayName(String fullName, {String? staffId}) async {
    final cleanName = fullName.trim();
    if (cleanName.isEmpty) return;

    if (_useLocalFallback) {
      final current = _currentLocalSession;
      if (current == null) return;
      final record = _localAccounts[current.email];
      if (record == null) return;
      final updatedUser = record.user.copyWith(
        fullName: cleanName,
        staffId: staffId?.trim().toUpperCase(),
        updatedAt: DateTime.now(),
      );
      _localAccounts[current.email] = _LocalCredentialRecord(
        password: record.password,
        emailVerified: record.emailVerified,
        user: updatedUser,
      );
      final updatedSession = _buildLocalSession(_localAccounts[current.email]!);
      _currentLocalSession = updatedSession;
      await _localCacheStore.saveUserProfile(updatedUser);
      _localAuthController.add(updatedSession);
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await user.updateDisplayName(cleanName);
    await user.reload();
  }

  Future<void> signOut() async {
    if (_useLocalFallback) {
      _currentLocalSession = null;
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

class _LocalCredentialRecord {
  _LocalCredentialRecord({
    required this.password,
    required this.emailVerified,
    required this.user,
  });

  final String password;
  bool emailVerified;
  final AppUser user;
}
