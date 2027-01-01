// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #9.
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/actor_attribution_badge.dart';
import 'package:assetkeyapp/widgets/status_badge.dart';

/// Live organization-wide Facility Activity Feed displaying every maintenance
/// update across all equipment with verified technician attribution.
class ActivityFeedScreen extends StatefulWidget {
  const ActivityFeedScreen({super.key});

  @override
  State<ActivityFeedScreen> createState() => _ActivityFeedScreenState();
}

class _ActivityFeedScreenState extends State<ActivityFeedScreen> {
  final TextEditingController _searchController = TextEditingController();
  static final DateFormat _timestampFormat = DateFormat('yyyy-MM-dd HH:mm');

  @override
  void initState() {
    super.initState();
    _searchController.text = context
        .read<EquipmentProvider>()
        .activitySearchQuery;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final provider = context.watch<EquipmentProvider>();
    final logs = provider.filteredActivityLogs;
    final technicians = provider.distinctActivityTechnicians;
    final hasActiveFilters =
        provider.activitySearchQuery.trim().isNotEmpty ||
        provider.activityStatusFilter != null ||
        provider.activityTechnicianUidFilter != null;

    return Scaffold(
      backgroundColor: palette.appBackground,
      appBar: AppBar(
        title: const Text('Facility Activity Feed'),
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
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _searchController,
                      onChanged: provider.setActivitySearchQuery,
                      style: AppTypography.body(
                        fontSize: 16,
                        color: palette.primaryText,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Search activity logs',
                        hintText: 'Asset ID, equipment, technician, or note',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _searchController.clear();
                                  provider.setActivitySearchQuery('');
                                },
                                icon: const Icon(Icons.close),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Semantics(
                      label: 'Filter by status',
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _FilterPill(
                              label: 'All Status',
                              selected: provider.activityStatusFilter == null,
                              onTap: () =>
                                  provider.setActivityStatusFilter(null),
                            ),
                            const SizedBox(width: 8),
                            ...EquipmentStatus.values.map((status) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _FilterPill(
                                  label: status.label,
                                  selected:
                                      provider.activityStatusFilter == status,
                                  onTap: () =>
                                      provider.setActivityStatusFilter(status),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                    if (technicians.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Semantics(
                        label: 'Filter by staff',
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _FilterPill(
                                label: 'All Staff',
                                selected:
                                    provider.activityTechnicianUidFilter ==
                                    null,
                                onTap: () => provider
                                    .setActivityTechnicianUidFilter(null),
                              ),
                              const SizedBox(width: 8),
                              ...technicians.map((actor) {
                                final key = actor.uid.isNotEmpty
                                    ? actor.uid
                                    : actor.staffId;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: _FilterPill(
                                    label: actor.compactLabel,
                                    selected:
                                        provider.activityTechnicianUidFilter ==
                                        key,
                                    onTap: () => provider
                                        .setActivityTechnicianUidFilter(key),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (hasActiveFilters)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: palette.subtleSurface,
                border: Border(
                  bottom: BorderSide(
                    color: palette.hairlineBorder,
                    width: AppDimensions.borderWidth,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      container: true,
                      liveRegion: true,
                      child: Text(
                        'SHOWING ${logs.length} OF ${provider.allActivityLogs.length} LOGS',
                        style: AppTypography.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: palette.secondaryText,
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _searchController.clear();
                      provider.clearActivityFilters();
                    },
                    child: const Text('Clear'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: provider.isActivityLoading
                ? Center(
                    child: CircularProgressIndicator(
                      color: palette.primaryBrandText,
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: provider.refreshAndSync,
                    color: palette.primaryBrandText,
                    backgroundColor: palette.cardSurface,
                    child: logs.isEmpty
                        ? LayoutBuilder(
                            builder: (context, constraints) {
                              return SingleChildScrollView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: constraints.maxHeight,
                                  ),
                                  child: Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Container(
                                        padding: const EdgeInsets.all(18),
                                        decoration: BoxDecoration(
                                          color: palette.cardSurface,
                                          borderRadius:
                                              AppDimensions.borderRadius,
                                          border: Border.all(
                                            color: palette.hairlineBorder,
                                            width: AppDimensions.borderWidth,
                                          ),
                                        ),
                                        child: Text(
                                          'NO MAINTENANCE ACTIVITY MATCHES FILTERS',
                                          textAlign: TextAlign.center,
                                          style: AppTypography.mono(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: palette.secondaryText,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          )
                        : Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 900),
                              child: ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(16),
                                itemCount: logs.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final log = logs[index];
                                  return ActivityLogCard(
                                    log: log,
                                    timestampText: _timestampFormat.format(
                                      log.createdAt,
                                    ),
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              EquipmentDetailsScreen(
                                                assetId: log.assetId,
                                              ),
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                            ),
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Reusable audit log card used on both [ActivityFeedScreen] and [DashboardScreen].
/// Uses a zero-intrinsic left border accent instead of [IntrinsicHeight].
class ActivityLogCard extends StatelessWidget {
  const ActivityLogCard({
    super.key,
    required this.log,
    required this.timestampText,
    required this.onTap,
  });

  final MaintenanceLog log;
  final String timestampText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final newStyle = EquipmentStatusStyle.of(log.newStatus, palette: palette);

    return Semantics(
      button: true,
      hint: 'View equipment details',
      child: MergeSemantics(
        child: Material(
          color: palette.cardSurface,
          borderRadius: AppDimensions.borderRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppDimensions.borderRadius,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: AppDimensions.borderRadius,
                border: Border.all(
                  color: palette.hairlineBorder,
                  width: AppDimensions.borderWidth,
                ),
              ),
              child: Container(
                margin: const EdgeInsets.all(AppDimensions.borderWidth),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    AppDimensions.radiusValue - 1,
                  ),
                  border: Border(
                    left: BorderSide(
                      color: newStyle.textColor.withValues(alpha: 0.75),
                      width: 3,
                    ),
                  ),
                ),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: palette.subtleSurface,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            log.assetId,
                            style: AppTypography.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: palette.primaryBrandText,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: palette.accentSoftFill,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            log.actionType.badgeLabel,
                            style: AppTypography.mono(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: palette.accentOrangeText,
                            ),
                          ),
                        ),
                        Text(
                          log.offlineRecordedAt != null && !log.isPendingSync
                              ? 'Recorded ${DateFormat('yyyy-MM-dd HH:mm').format(log.offlineRecordedAt!)} · Synced ${DateFormat('HH:mm').format(log.createdAt)}'
                              : timestampText,
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: palette.secondaryText,
                          ),
                        ),
                        if (log.hasSyncConflict)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: palette.brokenFill,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'CONFLICT',
                              style: AppTypography.mono(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: palette.brokenText,
                              ),
                            ),
                          )
                        else if (log.isPendingSync)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: palette.accentSoftFill,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'PENDING SYNC',
                              style: AppTypography.mono(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: palette.accentOrangeText,
                              ),
                            ),
                          )
                        else if (log.offlineRecordedAt != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: palette.subtleSurface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: palette.hairlineBorder,
                              ),
                            ),
                            child: Text(
                              'OFFLINE',
                              style: AppTypography.mono(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: palette.primaryBrandText,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      log.equipmentName,
                      style: AppTypography.label(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.primaryText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: newStyle.fillColor,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: newStyle.textColor.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Text(
                        log.transitionLabel,
                        style: AppTypography.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: newStyle.textColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      log.note.isEmpty ? 'No remarks recorded.' : log.note,
                      style: AppTypography.body(
                        fontSize: 13,
                        color: log.note.isEmpty
                            ? palette.secondaryText
                            : palette.primaryText,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Divider(),
                    const SizedBox(height: 8),
                    ActorAttributionBadge(
                      actor: log.performedBy,
                      compact: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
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
                fontSize: 12,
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
