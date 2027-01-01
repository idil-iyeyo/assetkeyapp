// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #6, #9.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/services/connectivity_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';
import 'package:assetkeyapp/services/local_cache_store.dart';

/// Deterministic security gate state controlling root navigation and live revocation.
enum AuthGateState {
  initializing,
  signedOut,
  emailUnverified,
  pendingApproval,
  rejected,
  suspended,
  approved,
}

/// Authentication & organization membership state container bridging
/// [AuthService] and live `organizations/{orgId}/members/{uid}` snapshots to UI.
class AuthProvider extends ChangeNotifier {
  AuthProvider({
    required AuthService authService,
    required bool firebaseConfigured,
    required FirestoreService firestoreService,
    ConnectivityService? connectivityService,
    LocalCacheStore? localCacheStore,
  }) : _authService = authService, // ignore: prefer_initializing_formals
       _firebaseConfigured = firebaseConfigured, // ignore: prefer_initializing_formals
       _firestoreService = firestoreService, // ignore: prefer_initializing_formals
       _connectivityService =
           connectivityService ?? ConnectivityService.staticOnline(),
       _localCacheStore = localCacheStore ?? LocalCacheStore.inMemory() {
    _isOnline = _connectivityService.isOnline;
    _connectivitySubscription = _connectivityService.onOnlineChanged.listen(
      _handleOnlineChanged,
    );
    _authSubscription = _authService.sessionChanges().listen(
      _handleSessionChanged,
      onError: (Object error) {
        _errorMessage = error.toString();
        _isInitializing = false;
        _updateGateState();
      },
    );
  }

  final AuthService _authService;
  final bool _firebaseConfigured;
  final FirestoreService _firestoreService;
  final ConnectivityService _connectivityService;
  final LocalCacheStore _localCacheStore;

  StreamSubscription<AuthSession?>? _authSubscription;
  StreamSubscription<OrgMember?>? _memberSubscription;
  StreamSubscription<bool>? _connectivitySubscription;
  String? _subscribedMemberKey;
  bool _isEnsuringMembership = false;
  bool _isOnline = true;
  bool get isOnline => _isOnline;

  AuthSession? _session;
  AuthSession? get session => _session;

  AppUser? get currentUser => _session?.profile;

  OrgMember? _currentMembership;
  OrgMember? get currentMembership => _currentMembership;

  String get activeOrgId => _session?.activeOrgId ?? AppConfig.defaultOrgId;

  ActorSnapshot? get currentActor =>
      isApprovedAccess ? _currentMembership?.toActorSnapshot() : null;

  AuthGateState _gateState = AuthGateState.initializing;
  AuthGateState get gateState => _gateState;

  bool _isInitializing = true;
  bool get isInitializing => _isInitializing;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  String? _infoMessage;
  String? get infoMessage => _infoMessage;

  bool get isLocalFallbackMode => _authService.isLocalFallbackMode;
  bool get allowSandboxUi => !kReleaseMode && isLocalFallbackMode;
  bool get firebaseConfigured => _firebaseConfigured;

  bool get isSignedIn => _session != null;
  bool get isEmailVerified => _session?.emailVerified ?? false;
  bool get isApprovedAccess => _gateState == AuthGateState.approved;

  /// Backwards-compatible alias meaning the user has full approved org access.
  bool get isAuthenticated => isApprovedAccess;

  // RBAC convenience getters (always false unless approved)
  bool get isAdmin =>
      isApprovedAccess && (_currentMembership?.role == MemberRole.admin);
  bool get canManageEquipment =>
      isApprovedAccess &&
      (_currentMembership?.role.canManageEquipment ?? false);
  bool get canLogMaintenance =>
      isApprovedAccess && (_currentMembership?.role.canLogMaintenance ?? false);
  bool get canArchiveEquipment =>
      isApprovedAccess &&
      (_currentMembership?.role.canArchiveEquipment ?? false);
  bool get canDeleteEquipmentDirectly =>
      isApprovedAccess &&
      (_currentMembership?.role.canDeleteEquipmentDirectly ?? false);
  bool get canRequestEquipmentDeletion =>
      isApprovedAccess &&
      (_currentMembership?.role.canRequestEquipmentDeletion ?? false);
  bool get isViewer =>
      isApprovedAccess && (_currentMembership?.role == MemberRole.viewer);

  void _handleSessionChanged(AuthSession? nextSession) {
    _session = nextSession;
    _isInitializing = false;

    if (nextSession == null) {
      _cancelMemberSubscription();
      _currentMembership = null;
      _updateGateState();
      return;
    }

    if (!nextSession.emailVerified) {
      _cancelMemberSubscription();
      _currentMembership = null;
      _updateGateState();
      return;
    }

    final targetKey = '${nextSession.activeOrgId}/${nextSession.uid}';
    if (_subscribedMemberKey != targetKey) {
      _subscribeToMembership(nextSession);
    } else {
      _updateGateState();
    }
  }

  void _handleOnlineChanged(bool online) {
    final wasOffline = !_isOnline;
    if (_isOnline == online) return;
    _isOnline = online;
    notifyListeners();

    final session = _session;
    if (online && wasOffline && session != null && session.emailVerified) {
      if (_currentMembership == null && !_isEnsuringMembership) {
        _subscribeToMembership(session);
      }
    }
  }

  Future<bool> retryConnectivity() async {
    final online = await _connectivityService.checkConnectivityNow();
    if (_isOnline != online) {
      _isOnline = online;
      notifyListeners();
    }
    return online;
  }

  void _enforceLoginBlockedLogout(OrgMember member) {
    _cancelMemberSubscription();
    unawaited(
      _localCacheStore.clearSessionCaches(
        uid: member.uid,
        orgId: member.orgId,
      ),
    );
    _infoMessage = null;
    _errorMessage = member.status == MembershipStatus.pendingDeletion
        ? 'ACCOUNT_SUSPENDED: Your account is suspended pending administrator deletion approval.'
        : 'ACCOUNT_DELETED: This account has been permanently deleted by an administrator.';
    _session = null;
    _currentMembership = null;
    _gateState = AuthGateState.signedOut;
    notifyListeners();
    unawaited(_authService.signOut());
  }

  void _subscribeToMembership(AuthSession session) {
    _cancelMemberSubscription();
    _subscribedMemberKey = '${session.activeOrgId}/${session.uid}';

    // Immediately hydrate cached member state so previously approved users
    // open straight into the app offline without flashing pendingApproval.
    final cachedMember = _localCacheStore.readOrgMember(
      session.activeOrgId,
      session.uid,
    );
    if (cachedMember != null) {
      if (cachedMember.status.blocksLogin) {
        _enforceLoginBlockedLogout(cachedMember);
        return;
      }
      _currentMembership = cachedMember;
      _updateGateState();
    } else {
      _gateState = AuthGateState.pendingApproval;
      notifyListeners();
    }

    _memberSubscription = _firestoreService
        .watchMember(session.activeOrgId, session.uid)
        .listen(
          (member) {
            if (member != null) {
              if (member.status.blocksLogin) {
                _enforceLoginBlockedLogout(member);
                return;
              }
              if (member.status == MembershipStatus.rejected ||
                  member.status == MembershipStatus.suspended) {
                unawaited(
                  _localCacheStore.clearOrgOperationalCaches(
                    session.activeOrgId,
                  ),
                );
              }
              unawaited(_localCacheStore.saveOrgMember(member));
              _currentMembership = member;
              _updateGateState();
              return;
            }

            if (!_isOnline && _currentMembership != null) {
              // Preserve cached membership status while offline.
              return;
            }

            if (_isOnline && !_isEnsuringMembership) {
              // Ensure verified user always lands in the pending approval queue.
              _isEnsuringMembership = true;
              unawaited(
                _firestoreService
                    .submitPendingMembership(
                      orgId: session.activeOrgId,
                      user: session.profile,
                      verifiedEmail: session.email,
                    )
                    .catchError((Object e) {
                      _errorMessage = 'MEMBERSHIP_SYNC_ERROR: $e';
                      notifyListeners();
                      return OrgMember(
                        uid: session.uid,
                        orgId: session.activeOrgId,
                        fullName: session.profile.fullName,
                        staffId: session.profile.staffId,
                        email: session.email,
                        role: MemberRole.technician,
                        status: MembershipStatus.pending,
                        requestedAt: DateTime.now(),
                      );
                    })
                    .whenComplete(() => _isEnsuringMembership = false),
              );
            }
            _currentMembership = member;
            _updateGateState();
          },
          onError: (Object error) {
            if (!_isOnline && _currentMembership != null) {
              // Keep cached approved/gated state intact during offline errors.
              return;
            }
            _errorMessage = 'MEMBERSHIP_ERROR: $error';
            _currentMembership = null;
            _updateGateState();
          },
        );
  }

  void _cancelMemberSubscription() {
    _memberSubscription?.cancel();
    _memberSubscription = null;
    _subscribedMemberKey = null;
  }

  void _updateGateState() {
    final AuthGateState next;
    if (_isInitializing) {
      next = AuthGateState.initializing;
    } else if (_session == null) {
      next = AuthGateState.signedOut;
    } else if (!_session!.emailVerified) {
      next = AuthGateState.emailUnverified;
    } else {
      final member = _currentMembership;
      if (member == null) {
        next = AuthGateState.pendingApproval;
      } else {
        next = switch (member.status) {
          MembershipStatus.approved => AuthGateState.approved,
          MembershipStatus.rejected => AuthGateState.rejected,
          MembershipStatus.suspended => AuthGateState.suspended,
          MembershipStatus.pending => AuthGateState.pendingApproval,
          MembershipStatus.pendingDeletion ||
          MembershipStatus.deleted => AuthGateState.signedOut,
        };
      }
    }

    _gateState = next;
    notifyListeners();
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  void clearInfo() {
    if (_infoMessage != null) {
      _infoMessage = null;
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
    _infoMessage = null;
    notifyListeners();

    try {
      final nextSession = await _authService.signIn(
        email: email,
        password: password,
      );
      _handleSessionChanged(nextSession);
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
    _infoMessage = null;
    notifyListeners();

    try {
      final nextSession = await _authService.register(
        fullName: fullName,
        staffId: staffId,
        email: email,
        password: password,
      );
      _handleSessionChanged(nextSession);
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

  /// Reloads Firebase user & ID token to confirm email verification, then
  /// submits the pending membership request if verified.
  Future<bool> checkEmailVerification() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final refreshed =
          await _authService.refreshEmailVerificationAndSubmitMembership();
      if (refreshed == null) {
        _errorMessage = 'AUTH_REQUIRED: Session expired. Please sign in again.';
        return false;
      }
      _handleSessionChanged(refreshed);
      if (!refreshed.emailVerified) {
        _errorMessage =
            'EMAIL_NOT_VERIFIED: Open the verification link sent to ${refreshed.email}, then tap again.';
        return false;
      }
      return true;
    } on AuthException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'VERIFY_ERROR: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> resendVerificationEmail() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authService.resendVerificationEmail();
      return true;
    } on AuthException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'RESEND_ERROR: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sends a password reset email via Firebase Auth (simulated in sandbox).
  Future<bool> sendPasswordResetEmail(String email) async {
    final normalized = email.trim().toLowerCase();
    _isLoading = true;
    _errorMessage = null;
    _infoMessage = null;
    notifyListeners();

    try {
      await _authService.sendPasswordResetEmail(email: normalized);
      _infoMessage =
          'PASSWORD_RESET_SENT: If an account exists for $normalized, a reset link has been sent.';
      return true;
    } on AuthException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'RESET_ERROR: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sandbox-only helper advancing Stage 1 -> Stage 2 during dev/tests.
  Future<bool> simulateSandboxEmailVerification() async {
    if (!allowSandboxUi) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final updated = await _authService.simulateSandboxEmailVerification();
      if (updated != null) {
        _handleSessionChanged(updated);
        return true;
      }
      return false;
    } catch (e) {
      _errorMessage = 'VERIFY_ERROR: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Suspends the current user's account pending admin deletion approval,
  /// clears cached membership, and signs out immediately.
  Future<bool> requestAccountDeletion({String? reason}) async {
    final session = _session;
    final membership = _currentMembership;
    if (!_isOnline) {
      _errorMessage =
          'OFFLINE: Internet connection required to request account deletion.';
      notifyListeners();
      return false;
    }
    if (session == null || membership == null || !membership.isApproved) {
      _errorMessage =
          'AUTH_REQUIRED: An approved active session is required.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    _infoMessage = null;
    notifyListeners();

    try {
      await _firestoreService.requestAccountDeletion(
        orgId: session.activeOrgId,
        uid: session.uid,
        reason: reason,
      );
      _cancelMemberSubscription();
      await _localCacheStore.clearSessionCaches(
        uid: session.uid,
        orgId: session.activeOrgId,
      );
      await _authService.signOut();
      _session = null;
      _currentMembership = null;
      _gateState = AuthGateState.signedOut;
      _infoMessage =
          'ACCOUNT_DELETION_REQUESTED: Your account is now suspended and signed out pending administrator review.';
      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Bad state: ', '');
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
      final session = _session;
      _cancelMemberSubscription();
      if (session != null) {
        await _localCacheStore.clearSessionCaches(
          uid: session.uid,
          orgId: session.activeOrgId,
        );
      }
      await _authService.signOut();
      _session = null;
      _currentMembership = null;
      _gateState = AuthGateState.signedOut;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _authSubscription?.cancel();
    _memberSubscription?.cancel();
    super.dispose();
  }
}
