// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #6, #9.
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/models/org_member.dart';
import 'package:assetkeyapp/providers/admin_members_provider.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/activity_feed_screen.dart';
import 'package:assetkeyapp/screens/admin_members_screen.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/screens/profile_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/equipment_card.dart';
import 'package:assetkeyapp/widgets/kpi_counter_tile.dart';

/// Screen 04: Dashboard (Tab 0) — Live KPI grid, Recent Alerts, and
/// live Recent Maintenance Activity feed with verified actor attribution.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  static final DateFormat _timestampFormat = DateFormat('yyyy-MM-dd HH:mm');

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isAdmin = context.select<AuthProvider, bool>((p) => p.isAdmin);
    final currentActor = context.select<AuthProvider, ActorSnapshot?>(
      (p) => p.currentActor,
    );
    final totalCount = context.select<EquipmentProvider, int>(
      (p) => p.totalCount,
    );
    final workingCount = context.select<EquipmentProvider, int>(
      (p) => p.workingCount,
    );
    final needsServiceCount = context.select<EquipmentProvider, int>(
      (p) => p.needsServiceCount,
    );
    final brokenCount = context.select<EquipmentProvider, int>(
      (p) => p.brokenCount,
    );
    final pendingDeletionCount = context.select<EquipmentProvider, int>(
      (p) => p.pendingDeletionCount,
    );
    final isLoading = context.select<EquipmentProvider, bool>(
      (p) => p.isLoading,
    );
    final isActivityLoading = context.select<EquipmentProvider, bool>(
      (p) => p.isActivityLoading,
    );
    final isMutating = context.select<EquipmentProvider, bool>(
      (p) => p.isMutating,
    );
    final alerts = context.select<EquipmentProvider, List<Equipment>>(
      (p) => p.recentAlerts,
    );
    final recentActivity =
        context.select<EquipmentProvider, List<MaintenanceLog>>(
          (p) => p.recentActivityPreview,
        );
    final pendingCount = isAdmin
        ? context.select<AdminMembersProvider, int>(
              (p) => p.totalMemberPendingCount,
            ) +
            pendingDeletionCount
        : 0;

    final equipmentProvider = context.read<EquipmentProvider>();

    return Scaffold(
      backgroundColor: palette.appBackground,
      appBar: AppBar(
        title: const Text('AssetKey Dashboard'),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ActivityFeedScreen(),
                ),
              );
            },
            tooltip: 'Facility Activity Feed',
            icon: const Icon(Icons.history),
          ),
          if (isAdmin)
            IconButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AdminMembersScreen(),
                  ),
                );
              },
              tooltip: 'Team & Approvals',
              icon: Badge(
                isLabelVisible: pendingCount > 0,
                backgroundColor: palette.accentOrangeFill,
                textColor: palette.onAccentOrangeFill,
                label: Text('$pendingCount'),
                child: const Icon(Icons.admin_panel_settings_outlined),
              ),
            ),
          IconButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ProfileScreen(),
                ),
              );
            },
            tooltip: 'Technician Profile',
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final useTwoColumns = constraints.maxWidth >= 760;
              const spacing = 10.0;
              final contentWidth = constraints.maxWidth - 32;
              final cardWidth = (contentWidth - spacing) / 2;

              return RefreshIndicator(
                onRefresh: equipmentProvider.refreshAndSync,
                color: palette.primaryBrandText,
                backgroundColor: palette.cardSurface,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              'FACILITY STATUS TELEMETRY',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.sectionHeader(
                                color: palette.secondaryText,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$totalCount ASSETS',
                          style: AppTypography.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: palette.secondaryText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: KpiCounterTile(
                            label: 'Working',
                            count: workingCount,
                            accentColor: palette.workingText,
                            badgeFill: palette.workingFill,
                            onTap: () => equipmentProvider.switchToDirectory(
                              filter: EquipmentStatus.working,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: KpiCounterTile(
                            label: 'Needs Service',
                            count: needsServiceCount,
                            accentColor: palette.needsServiceText,
                            badgeFill: palette.needsServiceFill,
                            onTap: () => equipmentProvider.switchToDirectory(
                              filter: EquipmentStatus.needsService,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: KpiCounterTile(
                            label: 'Broken',
                            count: brokenCount,
                            accentColor: palette.brokenText,
                            badgeFill: palette.brokenFill,
                            onTap: () => equipmentProvider.switchToDirectory(
                              filter: EquipmentStatus.broken,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (totalCount == 0 && isAdmin && !isLoading) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: palette.subtleSurface,
                          borderRadius: AppDimensions.borderRadius,
                          border: Border.all(
                            color: palette.hairlineBorder,
                            width: AppDimensions.borderWidth,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'INVENTORY EMPTY · ADMIN SETUP',
                              style: AppTypography.sectionHeader(
                                color: palette.secondaryText,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Load 5 sample laboratory assets attributed to your admin account to explore tracking workflows.',
                              style: AppTypography.body(
                                fontSize: 13,
                                color: palette.secondaryText,
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: isMutating || currentActor == null
                                  ? null
                                  : () async {
                                      await equipmentProvider.seedSampleLabData(
                                        adminActor: currentActor,
                                      );
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'SAMPLE DATA LOADED // 5 ASSETS REGISTERED',
                                          ),
                                        ),
                                      );
                                    },
                              icon: const Icon(Icons.dataset_outlined),
                              label: const Text('Load Sample Facility Data'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              'RECENT ALERTS',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.sectionHeader(
                                color: palette.secondaryText,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${alerts.length} FLAGGED',
                          style: AppTypography.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: alerts.isEmpty
                                ? palette.workingText
                                : palette.brokenText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (isLoading)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: palette.primaryBrandText,
                          ),
                        ),
                      )
                    else if (alerts.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: palette.workingFill,
                          borderRadius: AppDimensions.borderRadius,
                          border: Border.all(
                            color: palette.workingText.withValues(alpha: 0.25),
                            width: AppDimensions.borderWidth,
                          ),
                        ),
                        child: Text(
                          'ALL REGISTERED ASSETS OPERATIONAL // ZERO ACTIVE ALERTS',
                          style: AppTypography.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: palette.workingText,
                          ),
                        ),
                      )
                    else if (useTwoColumns)
                      Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: alerts.map((equipment) {
                          return SizedBox(
                            width: cardWidth,
                            child: EquipmentCard(
                              equipment: equipment,
                              highlightBorder: true,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => EquipmentDetailsScreen(
                                      assetId: equipment.assetId,
                                    ),
                                  ),
                                );
                              },
                            ),
                          );
                        }).toList(),
                      )
                    else
                      ...alerts.map(
                        (equipment) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: EquipmentCard(
                            equipment: equipment,
                            highlightBorder: true,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => EquipmentDetailsScreen(
                                    assetId: equipment.assetId,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              'RECENT MAINTENANCE ACTIVITY',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.sectionHeader(
                                color: palette.secondaryText,
                              ),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const ActivityFeedScreen(),
                              ),
                            );
                          },
                          style: TextButton.styleFrom(
                            minimumSize: const Size(
                              AppDimensions.minIconTarget,
                              AppDimensions.minIconTarget,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: const Text('View All'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (isActivityLoading)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: palette.primaryBrandText,
                          ),
                        ),
                      )
                    else if (recentActivity.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: palette.cardSurface,
                          borderRadius: AppDimensions.borderRadius,
                          border: Border.all(
                            color: palette.hairlineBorder,
                            width: AppDimensions.borderWidth,
                          ),
                        ),
                        child: Text(
                          'NO MAINTENANCE UPDATES LOGGED YET',
                          style: AppTypography.mono(
                            fontSize: 12,
                            color: palette.secondaryText,
                          ),
                        ),
                      )
                    else
                      ...recentActivity.map(
                        (log) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: ActivityLogCard(
                            log: log,
                            timestampText: _timestampFormat.format(
                              log.createdAt,
                            ),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => EquipmentDetailsScreen(
                                    assetId: log.assetId,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
