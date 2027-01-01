// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #3, #4, #6, #9.
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/providers/admin_members_provider.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/actor_attribution_badge.dart';
import 'package:assetkeyapp/widgets/status_badge.dart';

/// Shared validated dialog allowing Admins to edit a member's Full Name and Staff ID.
Future<({String fullName, String staffId})?> showEditMemberDetailsDialog({
  required BuildContext context,
  required String initialFullName,
  required String initialStaffId,
  String title = 'Edit Member Details',
}) {
  return showDialog<({String fullName, String staffId})>(
    context: context,
    builder: (_) => _EditMemberDetailsDialog(
      title: title,
      initialFullName: initialFullName,
      initialStaffId: initialStaffId,
    ),
  );
}

enum _MemberSegment {
  pending,
  accountDeletions,
  assetDeletions,
  active,
  inactive,
}

/// Admin-only Team & Registration Approval console enforcing the 2-stage
/// verified-worker onboarding flow, role assignment, and live revocation.
class AdminMembersScreen extends StatefulWidget {
  const AdminMembersScreen({super.key});

  @override
  State<AdminMembersScreen> createState() => _AdminMembersScreenState();
}

class _AdminMembersScreenState extends State<AdminMembersScreen> {
  static final DateFormat _timestampFormat = DateFormat('yyyy-MM-dd HH:mm');
  _MemberSegment _segment = _MemberSegment.pending;

  Future<void> _showRoleAndApproveDialog({
    required OrgMember target,
    required OrgMember adminActor,
    required String title,
    required String confirmLabel,
    required MemberRole initialRole,
    required Future<bool> Function(MemberRole role) onConfirm,
  }) async {
    var selectedRole = initialRole;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final palette = context.palette;
            return AlertDialog(
              title: Text(
                title,
                style: AppTypography.heading(
                  fontSize: 18,
                  color: palette.primaryText,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${target.fullName} (${target.staffId})',
                      style: AppTypography.label(
                        fontWeight: FontWeight.w700,
                        color: palette.primaryText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      target.email,
                      style: AppTypography.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: palette.secondaryText,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Semantics(
                      header: true,
                      child: Text(
                        'ASSIGN ROLE',
                        style: AppTypography.sectionHeader(
                          color: palette.secondaryText,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...MemberRole.values.map((role) {
                      final isSelected = selectedRole == role;
                      final desc = switch (role) {
                        MemberRole.technician =>
                          'Inspect equipment, log maintenance, and manage assets',
                        MemberRole.viewer =>
                          'Read-only access to equipment and maintenance logs',
                        MemberRole.admin =>
                          'Full access including approving/suspending workers',
                      };
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Semantics(
                          inMutuallyExclusiveGroup: true,
                          checked: isSelected,
                          button: true,
                          child: Material(
                            color: isSelected
                                ? palette.subtleSurface
                                : palette.cardSurface,
                            borderRadius: AppDimensions.borderRadius,
                            child: InkWell(
                              borderRadius: AppDimensions.borderRadius,
                              onTap: () =>
                                  setDialogState(() => selectedRole = role),
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: AppDimensions.minIconTarget,
                                ),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  borderRadius: AppDimensions.borderRadius,
                                  border: Border.all(
                                    color: isSelected
                                        ? palette.primaryBrandText
                                        : palette.hairlineBorder,
                                    width: isSelected ? 1.5 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      isSelected
                                          ? Icons.radio_button_checked
                                          : Icons.radio_button_unchecked,
                                      size: 20,
                                      color: isSelected
                                          ? palette.primaryBrandText
                                          : palette.secondaryText,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          RoleBadge(role: role, compact: true),
                                          const SizedBox(height: 4),
                                          Text(
                                            desc,
                                            style: AppTypography.body(
                                              fontSize: 12,
                                              color: palette.secondaryText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(confirmLabel),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;
    final ok = await onConfirm(selectedRole);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${target.staffId} -> ${selectedRole.label.toUpperCase()} (APPROVED)',
          ),
        ),
      );
    }
  }

  Future<void> _showReasonDialog({
    required OrgMember target,
    required String title,
    required String description,
    required String confirmLabel,
    required Future<bool> Function(String? reason) onConfirm,
  }) async {
    final result = await showDialog<({bool confirmed, String reason})>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: title,
        description: description,
        confirmLabel: confirmLabel,
      ),
    );

    if (result == null || !result.confirmed || !mounted) return;
    final cleanReason = result.reason.trim();
    final ok = await onConfirm(cleanReason.isEmpty ? null : cleanReason);
    if (!mounted || !ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('UPDATED // ${target.staffId}')),
    );
  }

  Future<void> _showEditDetailsDialog({
    required OrgMember target,
    required OrgMember adminActor,
    required bool isSelf,
  }) async {
    final result = await showEditMemberDetailsDialog(
      context: context,
      initialFullName: target.fullName,
      initialStaffId: target.staffId,
      title: isSelf ? 'Edit Your Admin Profile' : 'Edit Member Details',
    );
    if (result == null || !mounted) return;

    final membersProvider = context.read<AdminMembersProvider>();
    final authService = context.read<AuthService>();
    final ok = await membersProvider.updateMemberDetails(
      targetUid: target.uid,
      adminActor: adminActor,
      fullName: result.fullName,
      staffId: result.staffId,
      alsoSyncPrivateUserProfile: isSelf,
    );
    if (!mounted || !ok) return;
    if (isSelf) {
      await authService.updateCurrentDisplayName(
        result.fullName,
        staffId: result.staffId,
      );
      if (!mounted) return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('UPDATED // ${result.fullName} · ${result.staffId}'),
      ),
    );
  }

  Future<void> _handleApproveAccountDeletion({
    required OrgMember target,
    required OrgMember adminActor,
  }) async {
    final result = await showDialog<({bool confirmed, String reason})>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: 'Approve Account Deletion?',
        description:
            '${target.fullName} (${target.staffId}) will be permanently deleted and blocked from logging in. Their record and maintenance logs will remain retained for audit accountability.',
        confirmLabel: 'Approve Deletion',
      ),
    );
    if (result == null || !result.confirmed || !mounted) return;
    final cleanReason = result.reason.trim();
    final ok = await context.read<AdminMembersProvider>().approveAccountDeletion(
      targetUid: target.uid,
      adminActor: adminActor,
      reason: cleanReason.isEmpty ? null : cleanReason,
    );
    if (!mounted || !ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('DELETED // ${target.staffId}')),
    );
  }

  Future<void> _handleDeclineAccountDeletion({
    required OrgMember target,
    required OrgMember adminActor,
  }) async {
    final result = await showDialog<({bool confirmed, String reason})>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: 'Decline & Restore Account?',
        description:
            '${target.fullName} (${target.staffId}) will be restored to Approved status with their original ${target.role.label} role and can log back in cleanly.',
        confirmLabel: 'Decline & Restore',
        destructive: false,
      ),
    );
    if (result == null || !result.confirmed || !mounted) return;
    final cleanReason = result.reason.trim();
    final ok = await context.read<AdminMembersProvider>().declineAccountDeletion(
      targetUid: target.uid,
      adminActor: adminActor,
      reason: cleanReason.isEmpty ? null : cleanReason,
    );
    if (!mounted || !ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'RESTORED // ${target.staffId} (${target.role.label.toUpperCase()})',
        ),
      ),
    );
  }

  Future<void> _handleApproveAssetDeletion({
    required Equipment equipment,
    required OrgMember adminActor,
  }) async {
    final result = await showDialog<({bool confirmed, String reason})>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: 'Approve & Delete ${equipment.assetId}?',
        description:
            '${equipment.name} will be removed from all app views while retaining its document and audit logs in Firestore.',
        confirmLabel: 'Approve & Delete',
        labelText: 'Admin Note (Optional)',
        hintText: 'Leave blank to keep the technician description...',
      ),
    );
    if (result == null || !result.confirmed || !mounted) return;
    try {
      await context.read<EquipmentProvider>().deleteEquipment(
        assetId: equipment.assetId,
        adminActor: adminActor.toActorSnapshot(),
        reason: result.reason.trim().isEmpty ? null : result.reason.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('DELETED // ${equipment.assetId}')),
      );
    } catch (e) {
      if (!mounted) return;
      final palette = context.palette;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: palette.destructiveFill,
          content: Text(
            'DELETE FAILED: $e',
            style: AppTypography.body(
              fontSize: 13,
              color: palette.onDestructiveFill,
            ),
          ),
        ),
      );
    }
  }

  Future<void> _handleDenyAssetDeletion({
    required Equipment equipment,
    required OrgMember adminActor,
  }) async {
    final result = await showDialog<({bool confirmed, String reason})>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: 'Deny Deletion Request?',
        description:
            '${equipment.assetId} (${equipment.name}) will stay active and the pending deletion request flag will be cleared.',
        confirmLabel: 'Deny Request',
        destructive: false,
        labelText: 'Denial Note (Optional)',
        hintText: 'Explain why this asset is being kept...',
      ),
    );
    if (result == null || !result.confirmed || !mounted) return;
    try {
      await context.read<EquipmentProvider>().denyEquipmentDeletion(
        assetId: equipment.assetId,
        adminActor: adminActor.toActorSnapshot(),
        reason: result.reason.trim().isEmpty ? null : result.reason.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('DELETION DENIED // ${equipment.assetId}')),
      );
    } catch (e) {
      if (!mounted) return;
      final palette = context.palette;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: palette.destructiveFill,
          content: Text(
            'DENY FAILED: $e',
            style: AppTypography.body(
              fontSize: 13,
              color: palette.onDestructiveFill,
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = context.watch<AuthProvider>();
    final isOnline = auth.isOnline;
    final adminActor = auth.currentMembership;
    final membersProvider = context.watch<AdminMembersProvider>();
    final equipmentProvider = context.watch<EquipmentProvider>();

    if (!auth.isAdmin || adminActor == null) {
      return Scaffold(
        backgroundColor: palette.appBackground,
        appBar: AppBar(title: const Text('Team & Approvals')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'ADMIN_REQUIRED: Only approved organization administrators can manage team access.',
              textAlign: TextAlign.center,
              style: AppTypography.mono(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: palette.brokenText,
              ),
            ),
          ),
        ),
      );
    }

    final pending = membersProvider.pendingMembers;
    final accountDeletions = membersProvider.pendingDeletionMembers;
    final assetDeletions = equipmentProvider.pendingDeletionEquipment;
    final active = membersProvider.approvedMembers;
    final inactive = membersProvider.inactiveMembers;

    final displayed = switch (_segment) {
      _MemberSegment.pending => pending,
      _MemberSegment.accountDeletions => accountDeletions,
      _MemberSegment.assetDeletions => const <OrgMember>[],
      _MemberSegment.active => active,
      _MemberSegment.inactive => inactive,
    };

    return Scaffold(
      backgroundColor: palette.appBackground,
      appBar: AppBar(
        title: const Text('Team & Approvals'),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: palette.cardSurface,
              border: Border(
                bottom: BorderSide(
                  color: palette.hairlineBorder,
                  width: AppDimensions.borderWidth,
                ),
              ),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _SegmentChip(
                        label: 'Pending (${pending.length})',
                        selected: _segment == _MemberSegment.pending,
                        onTap: () =>
                            setState(() => _segment = _MemberSegment.pending),
                      ),
                      const SizedBox(width: 8),
                      _SegmentChip(
                        label: 'Account Deletions (${accountDeletions.length})',
                        selected: _segment == _MemberSegment.accountDeletions,
                        onTap: () => setState(
                          () => _segment = _MemberSegment.accountDeletions,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _SegmentChip(
                        label: 'Asset Deletions (${assetDeletions.length})',
                        selected: _segment == _MemberSegment.assetDeletions,
                        onTap: () => setState(
                          () => _segment = _MemberSegment.assetDeletions,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _SegmentChip(
                        label: 'Active (${active.length})',
                        selected: _segment == _MemberSegment.active,
                        onTap: () =>
                            setState(() => _segment = _MemberSegment.active),
                      ),
                      const SizedBox(width: 8),
                      _SegmentChip(
                        label: 'Inactive (${inactive.length})',
                        selected: _segment == _MemberSegment.inactive,
                        onTap: () =>
                            setState(() => _segment = _MemberSegment.inactive),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (!isOnline)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: palette.accentSoftFill,
                border: Border(
                  bottom: BorderSide(
                    color: palette.accentOrange.withValues(alpha: 0.32),
                    width: AppDimensions.borderWidth,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.cloud_off_outlined,
                    size: 16,
                    color: palette.accentOrangeText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'OFFLINE MODE · Team approvals and role changes require an internet connection.',
                      style: AppTypography.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: palette.accentOrangeText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (membersProvider.errorMessage != null)
            Semantics(
              container: true,
              liveRegion: true,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: palette.brokenFill,
                child: Text(
                  membersProvider.errorMessage!,
                  style: AppTypography.mono(
                    fontSize: 12,
                    color: palette.brokenText,
                  ),
                ),
              ),
            ),
          Expanded(
            child: _segment == _MemberSegment.assetDeletions
                ? (assetDeletions.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: palette.cardSurface,
                                borderRadius: AppDimensions.borderRadius,
                                border: Border.all(
                                  color: palette.hairlineBorder,
                                  width: AppDimensions.borderWidth,
                                ),
                              ),
                              child: Text(
                                'NO PENDING ASSET DELETION REQUESTS',
                                textAlign: TextAlign.center,
                                style: AppTypography.mono(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: palette.secondaryText,
                                ),
                              ),
                            ),
                          ),
                        )
                      : Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 760),
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: assetDeletions.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final eq = assetDeletions[index];
                                return _AssetDeletionRequestCard(
                                  equipment: eq,
                                  isMutating:
                                      equipmentProvider.isMutating || !isOnline,
                                  timestampText: eq.deletionRequestedAt != null
                                      ? _timestampFormat.format(
                                          eq.deletionRequestedAt!,
                                        )
                                      : _timestampFormat.format(
                                          eq.lastInspectedAt,
                                        ),
                                  onView: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => EquipmentDetailsScreen(
                                          assetId: eq.assetId,
                                        ),
                                      ),
                                    );
                                  },
                                  onApprove: () => _handleApproveAssetDeletion(
                                    equipment: eq,
                                    adminActor: adminActor,
                                  ),
                                  onDeny: () => _handleDenyAssetDeletion(
                                    equipment: eq,
                                    adminActor: adminActor,
                                  ),
                                );
                              },
                            ),
                          ),
                        ))
                : membersProvider.isLoading
                ? Center(
                    child: CircularProgressIndicator(
                      color: palette.primaryBrandText,
                    ),
                  )
                : displayed.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: palette.cardSurface,
                          borderRadius: AppDimensions.borderRadius,
                          border: Border.all(
                            color: palette.hairlineBorder,
                            width: AppDimensions.borderWidth,
                          ),
                        ),
                        child: Text(
                          switch (_segment) {
                            _MemberSegment.pending =>
                              'NO PENDING REGISTRATION REQUESTS',
                            _MemberSegment.accountDeletions =>
                              'NO PENDING ACCOUNT DELETION REQUESTS',
                            _MemberSegment.assetDeletions =>
                              'NO PENDING ASSET DELETION REQUESTS',
                            _MemberSegment.active => 'NO ACTIVE STAFF FOUND',
                            _MemberSegment.inactive =>
                              'NO REJECTED, SUSPENDED, OR DELETED ACCOUNTS',
                          },
                          textAlign: TextAlign.center,
                          style: AppTypography.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: palette.secondaryText,
                          ),
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: displayed.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final member = displayed[index];
                          final isSelf = member.uid == adminActor.uid;

                          if (_segment == _MemberSegment.accountDeletions) {
                            return _AccountDeletionCard(
                              member: member,
                              isMutating:
                                  membersProvider.isMutating || !isOnline,
                              timestampText: member.deletionRequestedAt != null
                                  ? _timestampFormat.format(
                                      member.deletionRequestedAt!,
                                    )
                                  : _timestampFormat.format(member.requestedAt),
                              onApproveDelete: () =>
                                  _handleApproveAccountDeletion(
                                    target: member,
                                    adminActor: adminActor,
                                  ),
                              onDeclineRestore: () =>
                                  _handleDeclineAccountDeletion(
                                    target: member,
                                    adminActor: adminActor,
                                  ),
                            );
                          }

                          return _MemberCard(
                            member: member,
                            isSelf: isSelf,
                            isMutating: membersProvider.isMutating || !isOnline,
                            timestampText: _timestampFormat.format(
                              member.requestedAt,
                            ),
                            deletedTimestampText: member.deletedAt != null
                                ? _timestampFormat.format(member.deletedAt!)
                                : null,
                            onApprove: () => _showRoleAndApproveDialog(
                              target: member,
                              adminActor: adminActor,
                              title: 'Approve Worker',
                              confirmLabel: 'Approve',
                              initialRole: MemberRole.technician,
                              onConfirm: (role) => membersProvider.approveMember(
                                targetUid: member.uid,
                                role: role,
                                adminActor: adminActor,
                              ),
                            ),
                            onReject: () => _showReasonDialog(
                              target: member,
                              title: 'Reject Registration?',
                              description:
                                  '${member.fullName} (${member.staffId}) will not be granted access to facility records.',
                              confirmLabel: 'Reject',
                              onConfirm: (reason) =>
                                  membersProvider.rejectMember(
                                    targetUid: member.uid,
                                    adminActor: adminActor,
                                    reason: reason,
                                  ),
                            ),
                            onChangeRole: () => _showRoleAndApproveDialog(
                              target: member,
                              adminActor: adminActor,
                              title: 'Change Staff Role',
                              confirmLabel: 'Save Role',
                              initialRole: member.role,
                              onConfirm: (role) =>
                                  membersProvider.updateMemberRole(
                                    targetUid: member.uid,
                                    role: role,
                                    adminActor: adminActor,
                                  ),
                            ),
                            onSuspend: () => _showReasonDialog(
                              target: member,
                              title: 'Suspend Access?',
                              description:
                                  '${member.fullName} (${member.staffId}) will immediately lose access to facility equipment and logs.',
                              confirmLabel: 'Suspend',
                              onConfirm: (reason) =>
                                  membersProvider.suspendMember(
                                    targetUid: member.uid,
                                    currentRole: member.role,
                                    adminActor: adminActor,
                                    reason: reason,
                                  ),
                            ),
                            onReactivate: () => _showRoleAndApproveDialog(
                              target: member,
                              adminActor: adminActor,
                              title: 'Reactivate Account',
                              confirmLabel: 'Reactivate',
                              initialRole: member.role,
                              onConfirm: (role) =>
                                  membersProvider.reactivateMember(
                                    targetUid: member.uid,
                                    role: role,
                                    adminActor: adminActor,
                                  ),
                            ),
                            onEditDetails: () => _showEditDetailsDialog(
                              target: member,
                              adminActor: adminActor,
                              isSelf: isSelf,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SegmentChip extends StatelessWidget {
  const _SegmentChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? palette.primaryBrandFill : palette.subtleSurface,
        borderRadius: AppDimensions.borderRadius,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppDimensions.borderRadius,
          child: Container(
            constraints: const BoxConstraints(
              minWidth: AppDimensions.minIconTarget,
              minHeight: AppDimensions.minIconTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: AppDimensions.borderRadius,
              border: Border.all(
                color: selected
                    ? palette.primaryBrandFill
                    : palette.hairlineBorder,
                width: AppDimensions.borderWidth,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: AppTypography.label(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? palette.onPrimaryBrand : palette.primaryText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({
    required this.member,
    required this.isSelf,
    required this.isMutating,
    required this.timestampText,
    this.deletedTimestampText,
    required this.onApprove,
    required this.onReject,
    required this.onChangeRole,
    required this.onSuspend,
    required this.onReactivate,
    required this.onEditDetails,
  });

  final OrgMember member;
  final bool isSelf;
  final bool isMutating;
  final String timestampText;
  final String? deletedTimestampText;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onChangeRole;
  final VoidCallback onSuspend;
  final VoidCallback onReactivate;
  final VoidCallback onEditDetails;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.cardSurface,
        borderRadius: AppDimensions.borderRadius,
        border: Border.all(
          color: palette.hairlineBorder,
          width: AppDimensions.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: palette.subtleSurface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  member.staffId,
                  style: AppTypography.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.primaryBrandText,
                  ),
                ),
              ),
              if (member.status == MembershipStatus.approved)
                RoleBadge(role: member.role, compact: true)
              else
                _StatusPill(status: member.status),
              if (isSelf)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: palette.subtleSurface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: palette.hairlineBorder),
                  ),
                  child: Text(
                    'CURRENT ADMIN',
                    style: AppTypography.mono(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: palette.secondaryText,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            member.fullName,
            style: AppTypography.heading(
              fontSize: 17,
              color: palette.primaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            member.email,
            style: AppTypography.mono(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: palette.secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            member.status == MembershipStatus.deleted
                ? 'Deleted ${deletedTimestampText ?? timestampText}'
                      '${member.deletedByName != null ? ' · By ${member.deletedByName}' : ''}'
                : 'Requested $timestampText'
                      '${member.reviewedByName != null ? ' · Reviewed by ${member.reviewedByName}' : ''}',
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: palette.secondaryText,
            ),
          ),
          if (member.status == MembershipStatus.deleted &&
              member.deletionRequestReason != null &&
              member.deletionRequestReason!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.subtleSurface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'User request reason: ${member.deletionRequestReason}',
                style: AppTypography.body(
                  fontSize: 12,
                  color: palette.secondaryText,
                ),
              ),
            ),
          ],
          if (member.statusReason != null &&
              member.statusReason!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.brokenFill,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Reason: ${member.statusReason}',
                style: AppTypography.body(
                  fontSize: 12,
                  color: palette.brokenText,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 10),
          if (member.status == MembershipStatus.deleted)
            Text(
              'PERMANENTLY DELETED · AUDIT RECORD RETAINED',
              style: AppTypography.mono(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: palette.secondaryText,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: isMutating ? null : onEditDetails,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(124, AppDimensions.minIconTarget),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit Details'),
                ),
                if (!isSelf && member.status == MembershipStatus.pending) ...[
                  ElevatedButton.icon(
                    onPressed: isMutating ? null : onApprove,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(120, AppDimensions.minIconTarget),
                    ),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Approve'),
                  ),
                  OutlinedButton.icon(
                    onPressed: isMutating ? null : onReject,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(110, AppDimensions.minIconTarget),
                      foregroundColor: palette.brokenText,
                      side: BorderSide(
                        color: palette.brokenText.withValues(alpha: 0.35),
                      ),
                    ),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Reject'),
                  ),
                ] else if (!isSelf &&
                    member.status == MembershipStatus.approved) ...[
                  OutlinedButton.icon(
                    onPressed: isMutating ? null : onChangeRole,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(130, AppDimensions.minIconTarget),
                    ),
                    icon: const Icon(Icons.badge_outlined, size: 18),
                    label: const Text('Change Role'),
                  ),
                  OutlinedButton.icon(
                    onPressed: isMutating ? null : onSuspend,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(120, AppDimensions.minIconTarget),
                      foregroundColor: palette.brokenText,
                      side: BorderSide(
                        color: palette.brokenText.withValues(alpha: 0.35),
                      ),
                    ),
                    icon: const Icon(Icons.block, size: 18),
                    label: const Text('Suspend'),
                  ),
                ] else if (!isSelf) ...[
                  ElevatedButton.icon(
                    onPressed: isMutating ? null : onReactivate,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(140, AppDimensions.minIconTarget),
                    ),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Reactivate'),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _AccountDeletionCard extends StatelessWidget {
  const _AccountDeletionCard({
    required this.member,
    required this.isMutating,
    required this.timestampText,
    required this.onApproveDelete,
    required this.onDeclineRestore,
  });

  final OrgMember member;
  final bool isMutating;
  final String timestampText;
  final VoidCallback onApproveDelete;
  final VoidCallback onDeclineRestore;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.cardSurface,
        borderRadius: AppDimensions.borderRadius,
        border: Border.all(
          color: palette.accentOrange.withValues(alpha: 0.45),
          width: AppDimensions.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: palette.subtleSurface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  member.staffId,
                  style: AppTypography.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.primaryBrandText,
                  ),
                ),
              ),
              RoleBadge(role: member.role, compact: true),
              const _StatusPill(status: MembershipStatus.pendingDeletion),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            member.fullName,
            style: AppTypography.heading(
              fontSize: 17,
              color: palette.primaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            member.email,
            style: AppTypography.mono(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: palette.secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Deletion requested $timestampText',
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: palette.secondaryText,
            ),
          ),
          if (member.deletionRequestReason != null &&
              member.deletionRequestReason!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.accentSoftFill,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Reason: ${member.deletionRequestReason}',
                style: AppTypography.body(
                  fontSize: 12,
                  color: palette.accentOrangeText,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: isMutating ? null : onDeclineRestore,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(150, AppDimensions.minIconTarget),
                ),
                icon: const Icon(Icons.restore, size: 18),
                label: const Text('Decline & Restore'),
              ),
              OutlinedButton.icon(
                onPressed: isMutating ? null : onApproveDelete,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(150, AppDimensions.minIconTarget),
                  foregroundColor: palette.brokenText,
                  side: BorderSide(
                    color: palette.brokenText.withValues(alpha: 0.45),
                  ),
                ),
                icon: const Icon(Icons.delete_forever_outlined, size: 18),
                label: const Text('Approve Deletion'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AssetDeletionRequestCard extends StatelessWidget {
  const _AssetDeletionRequestCard({
    required this.equipment,
    required this.isMutating,
    required this.timestampText,
    required this.onView,
    required this.onApprove,
    required this.onDeny,
  });

  final Equipment equipment;
  final bool isMutating;
  final String timestampText;
  final VoidCallback onView;
  final VoidCallback onApprove;
  final VoidCallback onDeny;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.cardSurface,
        borderRadius: AppDimensions.borderRadius,
        border: Border.all(
          color: palette.brokenText.withValues(alpha: 0.35),
          width: AppDimensions.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: palette.subtleSurface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  equipment.assetId,
                  style: AppTypography.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.primaryBrandText,
                  ),
                ),
              ),
              StatusBadge(status: equipment.status, compact: true),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.brokenFill,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: palette.brokenText.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  'DELETION REQUESTED',
                  style: AppTypography.mono(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: palette.brokenText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            equipment.name,
            style: AppTypography.heading(
              fontSize: 17,
              color: palette.primaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            equipment.roomLocation,
            style: AppTypography.body(
              fontSize: 13,
              color: palette.secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Requested by ${equipment.deletionRequestedByName ?? 'Technician'}'
            ' (${equipment.deletionRequestedByStaffId ?? 'UNASSIGNED'}) · $timestampText',
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: palette.secondaryText,
            ),
          ),
          if (equipment.deletionRequestReason != null &&
              equipment.deletionRequestReason!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.brokenFill,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Description: ${equipment.deletionRequestReason}',
                style: AppTypography.body(
                  fontSize: 12,
                  color: palette.brokenText,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onView,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(116, AppDimensions.minIconTarget),
                ),
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('View Asset'),
              ),
              OutlinedButton.icon(
                onPressed: isMutating ? null : onDeny,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(130, AppDimensions.minIconTarget),
                ),
                icon: const Icon(Icons.close, size: 18),
                label: const Text('Deny Request'),
              ),
              ElevatedButton.icon(
                onPressed: isMutating ? null : onApprove,
                style: ElevatedButton.styleFrom(
                  backgroundColor: palette.destructiveFill,
                  foregroundColor: palette.onDestructiveFill,
                  minimumSize: const Size(150, AppDimensions.minIconTarget),
                ),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Approve & Delete'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final MembershipStatus status;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final (Color fill, Color text) = switch (status) {
      MembershipStatus.pending => (
        palette.needsServiceFill,
        palette.needsServiceText,
      ),
      MembershipStatus.pendingDeletion => (
        palette.accentSoftFill,
        palette.accentOrangeText,
      ),
      MembershipStatus.approved => (
        palette.workingFill,
        palette.workingText,
      ),
      MembershipStatus.rejected ||
      MembershipStatus.suspended ||
      MembershipStatus.deleted => (
        palette.brokenFill,
        palette.brokenText,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: text.withValues(alpha: 0.25)),
      ),
      child: Text(
        status == MembershipStatus.pendingDeletion
            ? 'DELETION PENDING'
            : status.value.toUpperCase(),
        style: AppTypography.mono(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: text,
        ),
      ),
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.description,
    required this.confirmLabel,
    this.destructive = true,
    this.labelText = 'Reason (Optional)',
    this.hintText = 'Add context shown to the worker...',
  });

  final String title;
  final String description;
  final String confirmLabel;
  final bool destructive;
  final String labelText;
  final String hintText;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AlertDialog(
      title: Text(
        widget.title,
        style: AppTypography.heading(
          fontSize: 18,
          color: palette.primaryText,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.description,
              style: AppTypography.body(color: palette.secondaryText),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLength: AppConfig.maxStatusReasonLength,
              maxLines: 3,
              style: AppTypography.body(
                fontSize: 16,
                color: palette.primaryText,
              ),
              decoration: InputDecoration(
                labelText: widget.labelText,
                hintText: widget.hintText,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.of(context).pop((confirmed: false, reason: '')),
          child: const Text('Cancel'),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: widget.destructive
                ? palette.brokenText
                : palette.primaryBrandText,
          ),
          onPressed: () => Navigator.of(
            context,
          ).pop((confirmed: true, reason: _controller.text)),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _EditMemberDetailsDialog extends StatefulWidget {
  const _EditMemberDetailsDialog({
    required this.title,
    required this.initialFullName,
    required this.initialStaffId,
  });

  final String title;
  final String initialFullName;
  final String initialStaffId;

  @override
  State<_EditMemberDetailsDialog> createState() =>
      _EditMemberDetailsDialogState();
}

class _EditMemberDetailsDialogState extends State<_EditMemberDetailsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _staffIdController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialFullName);
    _staffIdController = TextEditingController(text: widget.initialStaffId);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _staffIdController.dispose();
    super.dispose();
  }

  void _submit() {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    Navigator.of(context).pop((
      fullName: _nameController.text.trim(),
      staffId: _staffIdController.text.trim().toUpperCase(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AlertDialog(
      title: Text(
        widget.title,
        style: AppTypography.heading(
          fontSize: 18,
          color: palette.primaryText,
        ),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nameController,
                textInputAction: TextInputAction.next,
                textCapitalization: TextCapitalization.words,
                style: AppTypography.body(
                  fontSize: 16,
                  color: palette.primaryText,
                ),
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  hintText: 'e.g., Ali Rahman',
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) return 'Full name is required.';
                  if (trimmed.length > AppConfig.maxNameLength) {
                    return 'Max ${AppConfig.maxNameLength} characters.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _staffIdController,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                inputFormatters: [UpperCaseTextFormatter()],
                style: AppTypography.mono(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: palette.primaryText,
                ),
                decoration: const InputDecoration(
                  labelText: 'Staff / Admin ID',
                  hintText: 'e.g., ADMIN-001',
                ),
                validator: (value) {
                  final normalized = value?.trim().toUpperCase() ?? '';
                  if (!AppConfig.staffIdPattern.hasMatch(normalized)) {
                    return 'Use 2–32 chars (A-Z, 0-9, "-", "_").';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
