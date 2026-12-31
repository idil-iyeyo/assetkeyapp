import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/add_edit_equipment_screen.dart';
import 'package:assetkeyapp/screens/update_status_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/actor_attribution_badge.dart';
import 'package:assetkeyapp/widgets/status_badge.dart';

/// Screen 07: Equipment Details & Chronological Immutable Maintenance Logbook.
class EquipmentDetailsScreen extends StatefulWidget {
  const EquipmentDetailsScreen({
    super.key,
    required this.assetId,
  });

  final String assetId;

  @override
  State<EquipmentDetailsScreen> createState() => _EquipmentDetailsScreenState();
}

class _EquipmentDetailsScreenState extends State<EquipmentDetailsScreen> {
  static final DateFormat _timestampFormat = DateFormat('yyyy-MM-dd HH:mm');

  String? _streamKey;
  Stream<Equipment?>? _equipmentStream;
  Stream<List<MaintenanceLog>>? _logsStream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.read<EquipmentProvider>();
    final normalizedId = Equipment.normalizeAssetId(widget.assetId);
    final nextKey = '${provider.activeOrgId}/$normalizedId';
    if (_streamKey != nextKey) {
      _streamKey = nextKey;
      _equipmentStream = provider.watchEquipment(normalizedId);
      _logsStream = provider.watchMaintenanceLogs(normalizedId);
    }
  }

  Future<void> _confirmArchive(
    BuildContext context,
    Equipment equipment,
  ) async {
    final auth = context.read<AuthProvider>();
    final actor = auth.currentActor;
    if (!auth.canArchiveEquipment || actor == null) return;

    final nextArchived = !equipment.isArchived;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            nextArchived ? 'Archive Equipment?' : 'Restore Equipment?',
            style: AppTypography.heading(fontSize: 18),
          ),
          content: Text(
            nextArchived
                ? '${equipment.assetId} will be hidden from the active directory while preserving all audit logs.'
                : '${equipment.assetId} will return to the active equipment directory.',
            style: AppTypography.body(color: AppColors.secondaryText),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: nextArchived
                    ? AppColors.brokenText
                    : AppColors.primarySlate,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(nextArchived ? 'Archive' : 'Restore'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;
    await context.read<EquipmentProvider>().setEquipmentArchived(
      assetId: equipment.assetId,
      archived: nextArchived,
      actor: actor,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextArchived
              ? 'ARCHIVED // ${equipment.assetId}'
              : 'RESTORED // ${equipment.assetId}',
        ),
      ),
    );
    if (nextArchived) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final provider = context.watch<EquipmentProvider>();
    final isOnline = auth.isOnline;
    final assetId = widget.assetId;

    return StreamBuilder<Equipment?>(
      stream: _equipmentStream,
      builder: (context, equipmentSnapshot) {
        final localMatch = provider.findByAssetId(assetId);
        final equipment =
            (localMatch != null && localMatch.isPendingSync)
            ? localMatch
            : (equipmentSnapshot.data ?? localMatch);

        if (equipmentSnapshot.connectionState == ConnectionState.waiting &&
            equipment == null &&
            isOnline) {
          return Scaffold(
            appBar: AppBar(title: Text(assetId)),
            body: const Center(
              child: CircularProgressIndicator(color: AppColors.primarySlate),
            ),
          );
        }

        if (equipment == null) {
          return Scaffold(
            appBar: AppBar(title: Text(assetId)),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'EQUIPMENT "$assetId" NOT FOUND',
                        textAlign: TextAlign.center,
                        style: AppTypography.mono(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brokenText,
                        ),
                      ),
                      if (auth.canManageEquipment) ...[
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pushReplacement(
                              MaterialPageRoute<void>(
                                builder: (_) => AddEditEquipmentScreen(
                                  prefilledAssetId: assetId,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.add_box_outlined),
                          label: Text('Register Asset $assetId'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.appBackground,
          appBar: AppBar(
            title: Text(
              equipment.assetId,
              style: AppTypography.mono(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryText,
              ),
            ),
            actions: [
              if (auth.canManageEquipment)
                IconButton(
                  onPressed: !isOnline || equipment.isPendingSync
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AddEditEquipmentScreen(
                                existingEquipment: equipment,
                              ),
                            ),
                          );
                        },
                  tooltip: 'Edit Equipment',
                  icon: const Icon(Icons.edit_outlined),
                ),
              if (auth.canArchiveEquipment)
                IconButton(
                  onPressed: !isOnline || equipment.isPendingSync
                      ? null
                      : () => _confirmArchive(context, equipment),
                  tooltip: equipment.isArchived
                      ? 'Restore Equipment'
                      : 'Archive Equipment',
                  icon: Icon(
                    equipment.isArchived
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined,
                  ),
                ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _EquipmentHeaderCard(
                    equipment: equipment,
                    timestampText: _timestampFormat.format(
                      equipment.lastInspectedAt,
                    ),
                  ),
                  if (equipment.isArchived) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.subtleSurface,
                        borderRadius: AppDimensions.borderRadius,
                        border: Border.all(
                          color: AppColors.hairlineBorder,
                          width: AppDimensions.borderWidth,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.archive_outlined,
                            size: 18,
                            color: AppColors.secondaryText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ARCHIVED ASSET — Hidden from active KPIs and directory. Audit history is preserved.',
                              style: AppTypography.mono(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.secondaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (equipment.isArchived && auth.canArchiveEquipment) ...[
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: isOnline
                          ? () => _confirmArchive(context, equipment)
                          : null,
                      icon: const Icon(Icons.unarchive_outlined),
                      label: const Text('Restore Equipment'),
                    ),
                  ],
                  if (!equipment.isArchived && auth.canLogMaintenance) ...[
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                UpdateStatusScreen(equipment: equipment),
                          ),
                        );
                      },
                      icon: const Icon(Icons.assignment_turned_in_outlined),
                      label: const Text('Update Status / Log Issue'),
                    ),
                  ],
                  if (auth.canManageEquipment) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: !isOnline || equipment.isPendingSync
                          ? null
                          : () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => AddEditEquipmentScreen(
                                    existingEquipment: equipment,
                                  ),
                                ),
                              );
                            },
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit Equipment Details'),
                    ),
                    if (!isOnline) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Editing asset details & archiving require an internet connection.',
                        style: AppTypography.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppColors.secondaryText,
                        ),
                      ),
                    ],
                  ],
                  if (!auth.canLogMaintenance && !auth.canManageEquipment) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.subtleSurface,
                        borderRadius: AppDimensions.borderRadius,
                        border: Border.all(
                          color: AppColors.hairlineBorder,
                          width: AppDimensions.borderWidth,
                        ),
                      ),
                      child: Text(
                        'READ-ONLY ACCESS // VIEWER ROLE',
                        style: AppTypography.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.secondaryText,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  StreamBuilder<List<MaintenanceLog>>(
                    stream: _logsStream,
                    builder: (context, logSnapshot) {
                      final logs = provider.mergeLogsForAsset(
                        equipment.assetId,
                        logSnapshot.data,
                      );
                      final entryWord = logs.length == 1 ? 'ENTRY' : 'ENTRIES';

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'MAINTENANCE HISTORY',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.sectionHeader(),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${logs.length} $entryWord',
                                style: AppTypography.mono(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.secondaryText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (logSnapshot.connectionState ==
                                  ConnectionState.waiting &&
                              !logSnapshot.hasData &&
                              logs.isEmpty &&
                              isOnline)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Center(
                                child: CircularProgressIndicator(
                                  color: AppColors.primarySlate,
                                ),
                              ),
                            )
                          else if (logs.isEmpty)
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
                              child: Text(
                                'NO MAINTENANCE LOGS RECORDED',
                                style: AppTypography.mono(
                                  fontSize: 12,
                                  color: AppColors.secondaryText,
                                ),
                              ),
                            )
                          else
                            ...logs.map(
                              (log) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _MaintenanceLogTile(
                                  log: log,
                                  timestampText: _timestampFormat.format(
                                    log.createdAt,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EquipmentHeaderCard extends StatelessWidget {
  const _EquipmentHeaderCard({
    required this.equipment,
    required this.timestampText,
  });

  final Equipment equipment;
  final String timestampText;

  @override
  Widget build(BuildContext context) {
    return Container(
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.subtleSurface,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    equipment.assetId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.mono(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primarySlate,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(status: equipment.status),
            ],
          ),
          if (equipment.hasSyncConflict || equipment.isPendingSync) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: equipment.hasSyncConflict
                    ? AppColors.brokenFill
                    : AppColors.accentSoftFill,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: (equipment.hasSyncConflict
                          ? AppColors.brokenText
                          : AppColors.calibrationOrange)
                      .withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                equipment.hasSyncConflict
                    ? 'SYNC CONFLICT · REVIEW IN SYNC QUEUE'
                    : 'PENDING SYNC · SAVED ON THIS DEVICE',
                style: AppTypography.mono(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: equipment.hasSyncConflict
                      ? AppColors.brokenText
                      : AppColors.calibrationOrangeText,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            equipment.name,
            style: AppTypography.heading(fontSize: 20),
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 12),
          _MetadataRow(
            label: 'LOCATION',
            value: equipment.roomLocation,
            isMonospace: false,
          ),
          const SizedBox(height: 8),
          _MetadataRow(
            label: 'LAST INSPECTED',
            value: timestampText,
            isMonospace: true,
          ),
          const SizedBox(height: 10),
          Text(
            'UPDATED BY',
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          ActorAttributionBadge(actor: equipment.lastUpdatedBy),
        ],
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
    required this.label,
    required this.value,
    required this.isMonospace,
  });

  final String label;
  final String value;
  final bool isMonospace;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 126,
          child: Text(
            label,
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.secondaryText,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: isMonospace
                ? AppTypography.mono(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryText,
                  )
                : AppTypography.label(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryText,
                  ),
          ),
        ),
      ],
    );
  }
}

class _MaintenanceLogTile extends StatelessWidget {
  const _MaintenanceLogTile({
    required this.log,
    required this.timestampText,
  });

  final MaintenanceLog log;
  final String timestampText;

  @override
  Widget build(BuildContext context) {
    final newStyle = EquipmentStatusStyle.of(log.newStatus);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: AppDimensions.borderRadius,
        border: Border.all(
          color: AppColors.hairlineBorder,
          width: AppDimensions.borderWidth,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppDimensions.radiusValue - 1),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 3,
                color: newStyle.textColor.withValues(alpha: 0.7),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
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
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accentSoftFill,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              log.actionType.badgeLabel,
                              style: AppTypography.mono(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppColors.calibrationOrangeText,
                              ),
                            ),
                          ),
                          Text(
                            log.offlineRecordedAt != null && !log.isPendingSync
                                ? 'Recorded ${DateFormat('yyyy-MM-dd HH:mm').format(log.offlineRecordedAt!)} · Synced ${DateFormat('HH:mm').format(log.createdAt)}'
                                : timestampText,
                            style: AppTypography.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.secondaryText,
                            ),
                          ),
                          if (log.hasSyncConflict)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.brokenFill,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'CONFLICT',
                                style: AppTypography.mono(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.brokenText,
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
                                color: AppColors.accentSoftFill,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'PENDING SYNC',
                                style: AppTypography.mono(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.calibrationOrangeText,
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
                                color: AppColors.subtleSurface,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: AppColors.hairlineBorder,
                                ),
                              ),
                              child: Text(
                                'OFFLINE',
                                style: AppTypography.mono(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primarySlate,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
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
                            width: AppDimensions.borderWidth,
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
                      if (log.note.isEmpty)
                        Text(
                          'No remarks recorded.',
                          style: AppTypography.body(
                            fontSize: 13,
                            color: AppColors.secondaryText,
                          ).copyWith(fontStyle: FontStyle.italic),
                        )
                      else
                        Text(
                          log.note,
                          style: AppTypography.body(
                            fontSize: 14,
                            color: AppColors.primaryText,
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
            ],
          ),
        ),
      ),
    );
  }
}
