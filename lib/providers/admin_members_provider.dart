// AI-assisted: Antigravity (Gemini Neon), see AI Log #1, #6.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/services/firestore_service.dart';

/// Admin-only state container managing the organization's pending registration
/// queue, active staff directory, role changes, and instant suspension/revocation.
class AdminMembersProvider extends ChangeNotifier {
  AdminMembersProvider({
    required FirestoreService firestoreService,
    String initialOrgId = AppConfig.defaultOrgId,
  }) : _firestoreService = firestoreService, // ignore: prefer_initializing_formals
       _activeOrgId = initialOrgId; // ignore: prefer_initializing_formals

  final FirestoreService _firestoreService;
  StreamSubscription<List<OrgMember>>? _membersSubscription;
  String _activeOrgId;
  bool _isSubscribed = false;

  List<OrgMember> _allMembers = <OrgMember>[];
  List<OrgMember> get allMembers => List.unmodifiable(_allMembers);

  List<OrgMember> get pendingMembers => _allMembers
      .where((m) => m.status == MembershipStatus.pending)
      .toList();

  List<OrgMember> get pendingDeletionMembers => _allMembers
      .where((m) => m.status == MembershipStatus.pendingDeletion)
      .toList();

  List<OrgMember> get deletedMembers => _allMembers
      .where((m) => m.status == MembershipStatus.deleted)
      .toList();

  List<OrgMember> get approvedMembers => _allMembers
      .where((m) => m.status == MembershipStatus.approved)
      .toList();

  List<OrgMember> get inactiveMembers => _allMembers
      .where(
        (m) =>
            m.status == MembershipStatus.rejected ||
            m.status == MembershipStatus.suspended ||
            m.status == MembershipStatus.deleted,
      )
      .toList();

  int get pendingCount => pendingMembers.length;
  int get pendingDeletionCount => pendingDeletionMembers.length;
  int get approvedAdminCount =>
      approvedMembers.where((m) => m.role == MemberRole.admin).length;
  int get totalMemberPendingCount => pendingCount + pendingDeletionCount;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isMutating = false;
  bool get isMutating => _isMutating;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  void syncAdminAccess({required bool isAdmin, required String orgId}) {
    if (isAdmin && (!_isSubscribed || _activeOrgId != orgId)) {
      _cancelSubscription();
      _activeOrgId = orgId;
      _isSubscribed = true;
      _isLoading = true;
      _errorMessage = null;
      _membersSubscription = _firestoreService
          .watchOrgMembers(orgId)
          .listen(
            (members) {
              _allMembers = members;
              _isLoading = false;
              _errorMessage = null;
              notifyListeners();
            },
            onError: (Object error) {
              _isLoading = false;
              _errorMessage = 'MEMBERS_SYNC_ERROR: $error';
              notifyListeners();
            },
          );
      notifyListeners();
    } else if (!isAdmin && (_isSubscribed || _allMembers.isNotEmpty)) {
      _cancelSubscription();
      _allMembers = <OrgMember>[];
      _isLoading = false;
      _errorMessage = null;
      notifyListeners();
    }
  }

  void _cancelSubscription() {
    _membersSubscription?.cancel();
    _membersSubscription = null;
    _isSubscribed = false;
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  Future<bool> approveMember({
    required String targetUid,
    required MemberRole role,
    required OrgMember adminActor,
  }) {
    return _runReview(
      targetUid: targetUid,
      adminActor: adminActor,
      newStatus: MembershipStatus.approved,
      newRole: role,
    );
  }

  Future<bool> rejectMember({
    required String targetUid,
    required OrgMember adminActor,
    String? reason,
  }) {
    return _runReview(
      targetUid: targetUid,
      adminActor: adminActor,
      newStatus: MembershipStatus.rejected,
      newRole: MemberRole.technician,
      statusReason: reason,
    );
  }

  Future<bool> suspendMember({
    required String targetUid,
    required MemberRole currentRole,
    required OrgMember adminActor,
    String? reason,
  }) {
    return _runReview(
      targetUid: targetUid,
      adminActor: adminActor,
      newStatus: MembershipStatus.suspended,
      newRole: currentRole,
      statusReason: reason,
    );
  }

  Future<bool> reactivateMember({
    required String targetUid,
    required MemberRole role,
    required OrgMember adminActor,
  }) {
    return _runReview(
      targetUid: targetUid,
      adminActor: adminActor,
      newStatus: MembershipStatus.approved,
      newRole: role,
    );
  }

  Future<bool> updateMemberRole({
    required String targetUid,
    required MemberRole role,
    required OrgMember adminActor,
  }) {
    return _runReview(
      targetUid: targetUid,
      adminActor: adminActor,
      newStatus: MembershipStatus.approved,
      newRole: role,
    );
  }

  Future<bool> updateMemberDetails({
    required String targetUid,
    required OrgMember adminActor,
    required String fullName,
    required String staffId,
    bool alsoSyncPrivateUserProfile = false,
  }) async {
    _isMutating = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _firestoreService.updateMemberDetails(
        orgId: _activeOrgId,
        targetUid: targetUid,
        adminActor: adminActor,
        fullName: fullName,
        staffId: staffId,
        alsoSyncPrivateUserProfile: alsoSyncPrivateUserProfile,
      );
      return true;
    } catch (e) {
      _errorMessage = 'MEMBER_UPDATE_FAILED: $e';
      return false;
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<bool> approveAccountDeletion({
    required String targetUid,
    required OrgMember adminActor,
    String? reason,
  }) async {
    _isMutating = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _firestoreService.approveAccountDeletion(
        orgId: _activeOrgId,
        targetUid: targetUid,
        adminActor: adminActor,
        statusReason: reason,
      );
      return true;
    } catch (e) {
      _errorMessage = 'MEMBER_DELETE_FAILED: $e';
      return false;
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<bool> declineAccountDeletion({
    required String targetUid,
    required OrgMember adminActor,
    String? reason,
  }) async {
    _isMutating = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _firestoreService.declineAccountDeletion(
        orgId: _activeOrgId,
        targetUid: targetUid,
        adminActor: adminActor,
        statusReason: reason,
      );
      return true;
    } catch (e) {
      _errorMessage = 'MEMBER_RESTORE_FAILED: $e';
      return false;
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<bool> _runReview({
    required String targetUid,
    required OrgMember adminActor,
    required MembershipStatus newStatus,
    required MemberRole newRole,
    String? statusReason,
  }) async {
    _isMutating = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _firestoreService.reviewMember(
        orgId: _activeOrgId,
        targetUid: targetUid,
        adminActor: adminActor,
        newStatus: newStatus,
        newRole: newRole,
        statusReason: statusReason,
      );
      return true;
    } catch (e) {
      _errorMessage = 'MEMBER_UPDATE_FAILED: $e';
      return false;
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _cancelSubscription();
    super.dispose();
  }
}
