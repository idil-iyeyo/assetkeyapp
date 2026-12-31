import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/providers/admin_members_provider.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/admin_members_screen.dart';
import 'package:assetkeyapp/screens/sync_center_screen.dart';
import 'package:assetkeyapp/services/auth_service.dart';
import 'package:assetkeyapp/services/offline_sync_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/utils/apk_download.dart';
import 'package:assetkeyapp/widgets/actor_attribution_badge.dart';

/// Screen 10: Verified Worker Profile, Organization RBAC status, Admin Team
/// Management entry point, Data Sync Mode, and SDG 9 Infrastructure Alignment.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  static final DateFormat _syncTimeFormat = DateFormat('yyyy-MM-dd HH:mm');

  Future<void> _handleSignOut(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final syncService = context.read<OfflineSyncService>();
    final unsynced = syncService.totalUnsyncedCount;
    final warningParts = <String>[
      if (!auth.isOnline)
        'You are offline: signing out will show the offline screen until internet returns.',
      if (unsynced > 0)
        '$unsynced unsynced offline change${unsynced == 1 ? '' : 's'} will stay saved on this device for your account.',
    ];
    final bodyText = warningParts.isEmpty
        ? 'You will need to sign in again to access facility inspection logs.'
        : warningParts.join(' ');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            'Sign Out?',
            style: AppTypography.heading(fontSize: 18),
          ),
          content: Text(
            bodyText,
            style: AppTypography.body(
              fontSize: 14,
              color: AppColors.secondaryText,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.brokenText,
              ),
              child: const Text('Sign Out'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;

    await context.read<AuthProvider>().signOut();
    // AuthGateRouter pops back to root and displays LoginScreen automatically.
  }

  Future<void> _editAdminProfile(
    BuildContext context,
    OrgMember member,
  ) async {
    final result = await showEditMemberDetailsDialog(
      context: context,
      initialFullName: member.fullName,
      initialStaffId: member.staffId,
      title: 'Edit Your Profile',
    );
    if (result == null || !context.mounted) return;

    final adminMembers = context.read<AdminMembersProvider>();
    final authService = context.read<AuthService>();
    final ok = await adminMembers.updateMemberDetails(
      targetUid: member.uid,
      adminActor: member,
      fullName: result.fullName,
      staffId: result.staffId,
      alsoSyncPrivateUserProfile: true,
    );
    if (!context.mounted) return;
    if (ok) {
      await authService.updateCurrentDisplayName(
        result.fullName,
        staffId: result.staffId,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'PROFILE UPDATED // ${result.fullName} · ${result.staffId}',
          ),
        ),
      );
    } else if (adminMembers.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.brokenText,
          content: Text(adminMembers.errorMessage!),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final syncService = context.watch<OfflineSyncService>();
    final lastSyncedAt = context.select<EquipmentProvider, DateTime?>(
      (p) => p.lastSyncedAt,
    );
    final isOnline = auth.isOnline;
    final user = auth.currentUser;
    final member = auth.currentMembership;
    final pendingCount = auth.isAdmin
        ? context.select<AdminMembersProvider, int>((p) => p.pendingCount)
        : 0;
    final displayName =
        member?.fullName ?? user?.fullName ?? 'Facility Technician';
    final displayStaffId = member?.staffId ?? user?.staffId ?? 'UNASSIGNED';
    final hasPlaceholderProfile =
        displayStaffId == 'PENDING' ||
        displayStaffId == 'UNASSIGNED' ||
        displayName == 'Facility Worker';

    return Scaffold(
      backgroundColor: AppColors.appBackground,
      appBar: AppBar(
        title: const Text('Technician Profile'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.cardSurface,
                  borderRadius: AppDimensions.borderRadius,
                  border: Border.all(
                    color: AppColors.hairlineBorder,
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.subtleSurface,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            displayStaffId,
                            style: AppTypography.mono(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primarySlate,
                            ),
                          ),
                        ),
                        RoleBadge(role: member?.role ?? MemberRole.technician),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.workingFill,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: AppColors.workingText.withValues(
                                alpha: 0.25,
                              ),
                              width: AppDimensions.borderWidth,
                            ),
                          ),
                          child: Text(
                            (member?.status.value ?? 'pending').toUpperCase(),
                            style: AppTypography.mono(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.workingText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      displayName,
                      style: AppTypography.heading(fontSize: 20),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user?.email ?? 'unassigned@facility.local',
                      style: AppTypography.mono(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.secondaryText,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _MetaTag(
                          icon: Icons.business_outlined,
                          label:
                              '${AppConfig.defaultOrgName} · ${auth.activeOrgId}',
                        ),
                        if (auth.isEmailVerified)
                          const _MetaTag(
                            icon: Icons.verified_outlined,
                            label: 'EMAIL VERIFIED',
                            color: AppColors.workingText,
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Divider(),
                    const SizedBox(height: 12),
                    Text(
                      !isOnline
                          ? 'DATA MODE: OFFLINE MODE (CACHED DATA)'
                          : (auth.isLocalFallbackMode
                                ? 'DATA MODE: LOCAL SEEDED FALLBACK'
                                : 'DATA MODE: CLOUD FIRESTORE (LIVE SYNC ACTIVE)'),
                      style: AppTypography.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: !isOnline
                            ? AppColors.calibrationOrangeText
                            : (auth.isLocalFallbackMode
                                  ? AppColors.secondaryText
                                  : AppColors.workingText),
                      ),
                    ),
                    if (auth.isAdmin && member != null) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: isOnline
                            ? () => _editAdminProfile(context, member)
                            : null,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit Profile'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Material(
                color: AppColors.cardSurface,
                borderRadius: AppDimensions.borderRadius,
                child: InkWell(
                  borderRadius: AppDimensions.borderRadius,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SyncCenterScreen(),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: AppDimensions.borderRadius,
                      border: Border.all(
                        color: syncService.hasConflicts
                            ? AppColors.brokenText.withValues(alpha: 0.45)
                            : (syncService.hasPending
                                  ? AppColors.calibrationOrange.withValues(
                                      alpha: 0.45,
                                    )
                                  : AppColors.hairlineBorder),
                        width: AppDimensions.borderWidth,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: syncService.hasConflicts
                                ? AppColors.brokenFill
                                : (syncService.hasPending || !isOnline
                                      ? AppColors.accentSoftFill
                                      : AppColors.workingFill),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            syncService.hasConflicts
                                ? Icons.warning_amber_rounded
                                : (!isOnline
                                      ? Icons.cloud_off_outlined
                                      : Icons.cloud_done_outlined),
                            color: syncService.hasConflicts
                                ? AppColors.brokenText
                                : (syncService.hasPending || !isOnline
                                      ? AppColors.calibrationOrangeText
                                      : AppColors.workingText),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Offline Sync & Queue',
                                style: AppTypography.label(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                syncService.hasConflicts
                                    ? '${syncService.conflictCount} conflict${syncService.conflictCount == 1 ? '' : 's'} need review'
                                    : (syncService.hasPending
                                          ? '${syncService.pendingCount} offline change${syncService.pendingCount == 1 ? '' : 's'} queued'
                                          : (lastSyncedAt != null
                                                ? 'All synced · Last sync ${_syncTimeFormat.format(lastSyncedAt)}'
                                                : 'All offline entries synced')),
                                style: AppTypography.body(
                                  fontSize: 12,
                                  color: syncService.hasConflicts
                                      ? AppColors.brokenText
                                      : AppColors.secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: AppColors.secondaryText,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (auth.isAdmin && member != null && hasPlaceholderProfile) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.needsServiceFill,
                    borderRadius: AppDimensions.borderRadius,
                    border: Border.all(
                      color: AppColors.needsServiceText.withValues(alpha: 0.3),
                      width: AppDimensions.borderWidth,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'PLACEHOLDER PROFILE DETECTED',
                        style: AppTypography.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.needsServiceText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Your account currently logs updates as "$displayName · $displayStaffId". Update your real name and Staff ID so logs show accurate accountability.',
                        style: AppTypography.body(
                          fontSize: 12,
                          color: AppColors.primaryText,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        onPressed: isOnline
                            ? () => _editAdminProfile(context, member)
                            : null,
                        icon: const Icon(Icons.badge_outlined, size: 18),
                        label: const Text('Update Name & Staff ID'),
                      ),
                    ],
                  ),
                ),
              ],
              if (auth.isAdmin) ...[
                const SizedBox(height: 14),
                Material(
                  color: AppColors.cardSurface,
                  borderRadius: AppDimensions.borderRadius,
                  child: InkWell(
                    borderRadius: AppDimensions.borderRadius,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AdminMembersScreen(),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        borderRadius: AppDimensions.borderRadius,
                        border: Border.all(
                          color: pendingCount > 0
                              ? AppColors.calibrationOrange.withValues(
                                  alpha: 0.45,
                                )
                              : AppColors.hairlineBorder,
                          width: AppDimensions.borderWidth,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.accentSoftFill,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.admin_panel_settings_outlined,
                              color: AppColors.calibrationOrangeFill,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Team & Pending Approvals',
                                  style: AppTypography.label(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  pendingCount > 0
                                      ? '$pendingCount verified worker request${pendingCount == 1 ? '' : 's'} waiting for review'
                                      : 'Approve new workers, manage roles, or revoke access',
                                  style: AppTypography.body(
                                    fontSize: 12,
                                    color: pendingCount > 0
                                        ? AppColors.calibrationOrangeFill
                                        : AppColors.secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            color: AppColors.secondaryText,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.cardSurface,
                  borderRadius: AppDimensions.borderRadius,
                  border: Border.all(
                    color: AppColors.hairlineBorder,
                    width: AppDimensions.borderWidth,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accentSoftFill,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'UN SDG 9',
                            style: AppTypography.mono(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.calibrationOrangeFill,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'SDG 9 Infrastructure Alignment',
                            style: AppTypography.heading(fontSize: 17),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const _SdgTargetBlock(
                      targetCode: 'TARGET 9.1',
                      title: 'Resilient Campus Facilities',
                      description:
                          'Rapid NFC/HID fault isolation and real-time status telemetry keep laboratory test benches, fume hoods, and HVAC systems reliable and safe.',
                    ),
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 12),
                    const _SdgTargetBlock(
                      targetCode: 'TARGET 9.4',
                      title: 'Preventive Upkeep & Paperless Logs',
                      description:
                          'Offline-capable digital inspection logbooks eliminate paper clipboards, enforce preventive calibration notes, and extend asset service lifecycles.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              if (kIsWeb) ...[
                OutlinedButton.icon(
                  onPressed: downloadAndroidApk,
                  icon: const Icon(
                    Icons.android_outlined,
                    color: AppColors.calibrationOrangeFill,
                  ),
                  label: const Text('Download Android NFC App (.apk)'),
                ),
                const SizedBox(height: 12),
              ],
              OutlinedButton.icon(
                onPressed: auth.isLoading ? null : () => _handleSignOut(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.brokenText,
                  side: BorderSide(
                    color: AppColors.brokenText.withValues(alpha: 0.35),
                    width: AppDimensions.borderWidth,
                  ),
                ),
                icon: const Icon(Icons.logout),
                label: const Text('Sign Out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaTag extends StatelessWidget {
  const _MetaTag({
    required this.icon,
    required this.label,
    this.color = AppColors.secondaryText,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _SdgTargetBlock extends StatelessWidget {
  const _SdgTargetBlock({
    required this.targetCode,
    required this.title,
    required this.description,
  });

  final String targetCode;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$targetCode · $title',
          style: AppTypography.label(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.primarySlate,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          description,
          style: AppTypography.body(
            fontSize: 13,
            color: AppColors.secondaryText,
          ),
        ),
      ],
    );
  }
}
