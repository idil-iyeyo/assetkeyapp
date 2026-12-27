import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/services/firestore_service.dart';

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
  }) : _authService = authService, // ignore: prefer_initializing_formals
       _firebaseConfigured = firebaseConfigured, // ignore: prefer_initializing_formals
       _firestoreService = firestoreService { // ignore: prefer_initializing_formals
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

  StreamSubscription<AuthSession?>? _authSubscription;
  StreamSubscription<OrgMember?>? _memberSubscription;
  String? _subscribedMemberKey;
  bool _isEnsuringMembership = false;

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

  bool get isLocalFallbackMode => _authService.isLocalFallbackMode;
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

  void _subscribeToMembership(AuthSession session) {
    _cancelMemberSubscription();
    _subscribedMemberKey = '${session.activeOrgId}/${session.uid}';
    _gateState = AuthGateState.pendingApproval;
    notifyListeners();

    _memberSubscription = _firestoreService
        .watchMember(session.activeOrgId, session.uid)
        .listen(
          (member) {
            if (member == null && !_isEnsuringMembership) {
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

  /// Sandbox-only helper advancing Stage 1 -> Stage 2 during dev/tests.
  Future<bool> simulateSandboxEmailVerification() async {
    if (!isLocalFallbackMode) return false;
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

  Future<void> signOut() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _cancelMemberSubscription();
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
    _authSubscription?.cancel();
    _memberSubscription?.cancel();
    super.dispose();
  }
}
