// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #3, #4, #6, #9.
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/config/app_config.dart';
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
/// Uses lazy [CustomScrollView] + [SliverList] pagination and zero-intrinsic tiles.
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
  int _logLimit = AppConfig.perAssetLogsPageSize;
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
      _logLimit = AppConfig.perAssetLogsPageSize;
      _equipmentStream = provider.watchEquipment(normalizedId);
      _logsStream = provider.watchMaintenanceLogs(
        normalizedId,
        limit: _logLimit,
      );
    }
  }

  void _loadOlderLogs() {
    final provider = context.read<EquipmentProvider>();
    final normalizedId = Equipment.normalizeAssetId(widget.assetId);
    setState(() {
      _logLimit += AppConfig.perAssetLogsPageSize;
      _logsStream = provider.watchMaintenanceLogs(
        normalizedId,
        limit: _logLimit,
      );
    });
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
        final palette = dialogContext.palette;
        return AlertDialog(
          title: Text(
            nextArchived ? 'Archive Equipment?' : 'Restore Equipment?',
            style: AppTypography.heading(
              fontSize: 18,
              color: palette.primaryText,
            ),
          ),
          content: Text(
            nextArchived
                ? '${equipment.assetId} will be hidden from the active directory while preserving all audit logs.'
                : '${equipment.assetId} will return to the active equipment directory.',
            style: AppTypography.body(color: palette.secondaryText),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: nextArchived
                    ? palette.brokenText
                    : palette.primaryBrandText,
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

  Future<void> _confirmAdminDelete(
    BuildContext context,
    Equipment equipment,
  ) async {
    final auth = context.read<AuthProvider>();
    final actor = auth.currentActor;
    if (!auth.canDeleteEquipmentDirectly || actor == null) return;

    final result = await showDialog<({bool confirmed, String reason})>(
      context: context,
      builder: (_) => _AdminDeleteEquipmentDialog(equipment: equipment),
    );
    if (result == null || !result.confirmed || !context.mounted) return;

    try {
      await context.read<EquipmentProvider>().deleteEquipment(
        assetId: equipment.assetId,
        adminActor: actor,
        reason: result.reason.trim().isEmpty ? null : result.reason.trim(),
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('DELETED // ${equipment.assetId}')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!context.mounted) return;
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

  Future<void> _confirmDenyDeletion(
    BuildContext context,
    Equipment equipment,
  ) async {
    final auth = context.read<AuthProvider>();
    final actor = auth.currentActor;
    if (!auth.canDeleteEquipmentDirectly || actor == null) return;

    final result = await showDialog<({bool confirmed, String reason})>(
      context: context,
      builder: (_) => _DenyDeletionRequestDialog(assetId: equipment.assetId),
    );
    if (result == null || !result.confirmed || !context.mounted) return;

    try {
      await context.read<EquipmentProvider>().denyEquipmentDeletion(
        assetId: equipment.assetId,
        adminActor: actor,
        reason: result.reason.trim().isEmpty ? null : result.reason.trim(),
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('DELETION DENIED // ${equipment.assetId}')),
      );
    } catch (e) {
      if (!context.mounted) return;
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

  Future<void> _confirmTechnicianRequestDeletion(
    BuildContext context,
    Equipment equipment,
  ) async {
    final auth = context.read<AuthProvider>();
    final actor = auth.currentActor;
    if (!auth.canRequestEquipmentDeletion || actor == null) return;

    final description = await showDialog<String>(
      context: context,
      builder: (_) => _RequestAssetDeletionDialog(equipment: equipment),
    );
    if (description == null || !context.mounted) return;

    try {
      await context.read<EquipmentProvider>().requestEquipmentDeletion(
        assetId: equipment.assetId,
        reason: description,
        actor: actor,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('DELETION REQUESTED // ${equipment.assetId}')),
      );
    } catch (e) {
      if (!context.mounted) return;
      final palette = context.palette;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: palette.destructiveFill,
          content: Text(
            'REQUEST FAILED: $e',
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
            backgroundColor: palette.appBackground,
            appBar: AppBar(title: Text(assetId)),
            body: Center(
              child: CircularProgressIndicator(
                color: palette.primaryBrandText,
              ),
            ),
          );
        }

        if (equipment == null || equipment.isDeleted) {
          final isRemoved =
              (equipment?.isDeleted ?? false) ||
              provider.isAssetSoftDeleted(assetId);
          return Scaffold(
            backgroundColor: palette.appBackground,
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
                        isRemoved
                            ? 'ASSET "$assetId" HAS BEEN REMOVED'
                            : 'EQUIPMENT "$assetId" NOT FOUND',
                        textAlign: TextAlign.center,
                        style: AppTypography.mono(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: palette.brokenText,
                        ),
                      ),
                      if (isRemoved) ...[
                        const SizedBox(height: 10),
                        Text(
                          'This asset was deleted by an administrator. Its record and audit history remain preserved in Cloud Firestore.',
                          textAlign: TextAlign.center,
                          style: AppTypography.body(
                            fontSize: 13,
                            color: palette.secondaryText,
                          ),
                        ),
                      ] else if (auth.canManageEquipment) ...[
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
          backgroundColor: palette.appBackground,
          appBar: AppBar(
            title: Text(
              equipment.assetId,
              style: AppTypography.mono(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: palette.primaryText,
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
              if (auth.canDeleteEquipmentDirectly)
                IconButton(
                  onPressed:
                      !isOnline ||
                          equipment.isPendingSync ||
                          provider.isMutating
                      ? null
                      : () => _confirmAdminDelete(context, equipment),
                  tooltip: 'Delete Equipment',
                  icon: const Icon(Icons.delete_outline),
                )
              else if (auth.canRequestEquipmentDeletion)
                IconButton(
                  onPressed:
                      !isOnline ||
                          equipment.isPendingSync ||
                          provider.isMutating ||
                          equipment.hasPendingDeletionRequest
                      ? null
                      : () => _confirmTechnicianRequestDeletion(
                          context,
                          equipment,
                        ),
                  tooltip: 'Request Asset Deletion',
                  icon: const Icon(Icons.delete_outline),
                ),
            ],
          ),
          body: StreamBuilder<List<MaintenanceLog>>(
            stream: _logsStream,
            builder: (context, logSnapshot) {
              final logs = provider.mergeLogsForAsset(
                equipment.assetId,
                logSnapshot.data,
              );
              final entryWord = logs.length == 1 ? 'ENTRY' : 'ENTRIES';
              final logsWaiting =
                  logSnapshot.connectionState == ConnectionState.waiting &&
                  !logSnapshot.hasData &&
                  logs.isEmpty &&
                  isOnline;
              final canLoadOlder = logs.length >= _logLimit;

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _EquipmentHeaderCard(
                                equipment: equipment,
                                timestampText: _timestampFormat.format(
                                  equipment.lastInspectedAt,
                                ),
                              ),
                              if (equipment.hasPendingDeletionRequest) ...[
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: palette.brokenFill,
                                    borderRadius: AppDimensions.borderRadius,
                                    border: Border.all(
                                      color: palette.brokenText.withValues(
                                        alpha: 0.4,
                                      ),
                                      width: AppDimensions.borderWidth,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        'DELETION REQUESTED',
                                        style: AppTypography.mono(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: palette.brokenText,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Requested by ${equipment.deletionRequestedByName ?? 'Technician'}'
                                        ' (${equipment.deletionRequestedByStaffId ?? 'UNASSIGNED'})'
                                        '${equipment.deletionRequestedAt != null ? ' · ${_timestampFormat.format(equipment.deletionRequestedAt!)}' : ''}',
                                        style: AppTypography.mono(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: palette.brokenText,
                                        ),
                                      ),
                                      if (equipment.deletionRequestReason !=
                                              null &&
                                          equipment.deletionRequestReason!
                                              .trim()
                                              .isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          equipment.deletionRequestReason!,
                                          style: AppTypography.body(
                                            fontSize: 13,
                                            color: palette.primaryText,
                                          ),
                                        ),
                                      ],
                                      if (auth.canDeleteEquipmentDirectly) ...[
                                        const SizedBox(height: 12),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            ElevatedButton.icon(
                                              onPressed:
                                                  !isOnline ||
                                                      provider.isMutating
                                                  ? null
                                                  : () => _confirmAdminDelete(
                                                      context,
                                                      equipment,
                                                    ),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    palette.destructiveFill,
                                                foregroundColor:
                                                    palette.onDestructiveFill,
                                                minimumSize: const Size(
                                                  150,
                                                  AppDimensions.minIconTarget,
                                                ),
                                              ),
                                              icon: const Icon(
                                                Icons.delete_outline,
                                                size: 18,
                                              ),
                                              label: const Text(
                                                'Approve & Delete',
                                              ),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed:
                                                  !isOnline ||
                                                      provider.isMutating
                                                  ? null
                                                  : () => _confirmDenyDeletion(
                                                      context,
                                                      equipment,
                                                    ),
                                              style: OutlinedButton.styleFrom(
                                                minimumSize: const Size(
                                                  130,
                                                  AppDimensions.minIconTarget,
                                                ),
                                              ),
                                              icon: const Icon(
                                                Icons.close,
                                                size: 18,
                                              ),
                                              label: const Text('Deny Request'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                              if (equipment.isArchived) ...[
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: palette.subtleSurface,
                                    borderRadius: AppDimensions.borderRadius,
                                    border: Border.all(
                                      color: palette.hairlineBorder,
                                      width: AppDimensions.borderWidth,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.archive_outlined,
                                        size: 18,
                                        color: palette.secondaryText,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'ARCHIVED ASSET — Hidden from active KPIs and directory. Audit history is preserved.',
                                          style: AppTypography.mono(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: palette.secondaryText,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              if (equipment.isArchived &&
                                  auth.canArchiveEquipment) ...[
                                const SizedBox(height: 12),
                                ElevatedButton.icon(
                                  onPressed: isOnline
                                      ? () =>
                                            _confirmArchive(context, equipment)
                                      : null,
                                  icon: const Icon(Icons.unarchive_outlined),
                                  label: const Text('Restore Equipment'),
                                ),
                              ],
                              if (!equipment.isArchived &&
                                  auth.canLogMaintenance) ...[
                                const SizedBox(height: 14),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => UpdateStatusScreen(
                                          equipment: equipment,
                                        ),
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.assignment_turned_in_outlined,
                                  ),
                                  label: const Text(
                                    'Update Status / Log Issue',
                                  ),
                                ),
                              ],
                              if (auth.canManageEquipment) ...[
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  onPressed: !isOnline ||
                                          equipment.isPendingSync
                                      ? null
                                      : () {
                                          Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  AddEditEquipmentScreen(
                                                    existingEquipment:
                                                        equipment,
                                                  ),
                                            ),
                                          );
                                        },
                                  icon: const Icon(Icons.edit_outlined),
                                  label: const Text('Edit Equipment Details'),
                                ),
                                if (auth.canDeleteEquipmentDirectly) ...[
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    onPressed:
                                        !isOnline ||
                                            equipment.isPendingSync ||
                                            provider.isMutating
                                        ? null
                                        : () => _confirmAdminDelete(
                                            context,
                                            equipment,
                                          ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: palette.brokenText,
                                      side: BorderSide(
                                        color: palette.brokenText.withValues(
                                          alpha: 0.45,
                                        ),
                                        width: AppDimensions.borderWidth,
                                      ),
                                    ),
                                    icon: const Icon(Icons.delete_outline),
                                    label: const Text('Delete Equipment'),
                                  ),
                                ] else if (auth
                                    .canRequestEquipmentDeletion) ...[
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    onPressed:
                                        !isOnline ||
                                            equipment.isPendingSync ||
                                            provider.isMutating ||
                                            equipment.hasPendingDeletionRequest
                                        ? null
                                        : () =>
                                              _confirmTechnicianRequestDeletion(
                                                context,
                                                equipment,
                                              ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: palette.brokenText,
                                      side: BorderSide(
                                        color: palette.brokenText.withValues(
                                          alpha: 0.45,
                                        ),
                                        width: AppDimensions.borderWidth,
                                      ),
                                    ),
                                    icon: const Icon(Icons.delete_outline),
                                    label: Text(
                                      equipment.hasPendingDeletionRequest
                                          ? 'Deletion Request Pending'
                                          : 'Request Asset Deletion',
                                    ),
                                  ),
                                ],
                                if (!isOnline) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'Editing, archiving, and deletion actions require an internet connection.',
                                    style: AppTypography.mono(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: palette.secondaryText,
                                    ),
                                  ),
                                ],
                              ],
                              if (!auth.canLogMaintenance &&
                                  !auth.canManageEquipment) ...[
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: palette.subtleSurface,
                                    borderRadius: AppDimensions.borderRadius,
                                    border: Border.all(
                                      color: palette.hairlineBorder,
                                      width: AppDimensions.borderWidth,
                                    ),
                                  ),
                                  child: Text(
                                    'READ-ONLY ACCESS // VIEWER ROLE',
                                    style: AppTypography.mono(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: palette.secondaryText,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 22),
                              Row(
                                children: [
                                  Expanded(
                                    child: Semantics(
                                      header: true,
                                      child: Text(
                                        'MAINTENANCE HISTORY',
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
                                    '${logs.length} $entryWord',
                                    style: AppTypography.mono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: palette.secondaryText,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (logsWaiting)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: palette.primaryBrandText,
                              ),
                            ),
                          ),
                        )
                      else if (logs.isEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          sliver: SliverToBoxAdapter(
                            child: Container(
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
                                'NO MAINTENANCE LOGS RECORDED',
                                style: AppTypography.mono(
                                  fontSize: 12,
                                  color: palette.secondaryText,
                                ),
                              ),
                            ),
                          ),
                        )
                      else ...[
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          sliver: SliverList.separated(
                            itemCount: logs.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final log = logs[index];
                              return _MaintenanceLogTile(
                                log: log,
                                timestampText: _timestampFormat.format(
                                  log.createdAt,
                                ),
                              );
                            },
                          ),
                        ),
                        if (canLoadOlder)
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                            sliver: SliverToBoxAdapter(
                              child: OutlinedButton.icon(
                                onPressed: _loadOlderLogs,
                                icon: const Icon(Icons.expand_more),
                                label: const Text('Load Older Logs'),
                              ),
                            ),
                          )
                        else
                          const SliverToBoxAdapter(
                            child: SizedBox(height: 12),
                          ),
                      ],
                    ],
                  ),
                ),
              );
            },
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
                    color: palette.subtleSurface,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    equipment.assetId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.mono(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: palette.primaryBrandText,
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
                    ? palette.brokenFill
                    : palette.accentSoftFill,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: (equipment.hasSyncConflict
                          ? palette.brokenText
                          : palette.accentOrange)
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
                      ? palette.brokenText
                      : palette.accentOrangeText,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            equipment.name,
            style: AppTypography.heading(
              fontSize: 20,
              color: palette.primaryText,
            ),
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
              color: palette.secondaryText,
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
    final palette = context.palette;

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
              color: palette.secondaryText,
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
                    color: palette.primaryText,
                  )
                : AppTypography.label(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: palette.primaryText,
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
    final palette = context.palette;
    final newStyle = EquipmentStatusStyle.of(log.newStatus, palette: palette);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.cardSurface,
        borderRadius: AppDimensions.borderRadius,
        border: Border.all(
          color: palette.hairlineBorder,
          width: AppDimensions.borderWidth,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppDimensions.radiusValue - 1),
        child: Container(
          margin: const EdgeInsets.all(AppDimensions.borderWidth),
          decoration: BoxDecoration(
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
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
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
                    color: palette.secondaryText,
                  ).copyWith(fontStyle: FontStyle.italic),
                )
              else
                Text(
                  log.note,
                  style: AppTypography.body(
                    fontSize: 14,
                    color: palette.primaryText,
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
    );
  }
}

class _AdminDeleteEquipmentDialog extends StatefulWidget {
  const _AdminDeleteEquipmentDialog({required this.equipment});

  final Equipment equipment;

  @override
  State<_AdminDeleteEquipmentDialog> createState() =>
      _AdminDeleteEquipmentDialogState();
}

class _AdminDeleteEquipmentDialogState
    extends State<_AdminDeleteEquipmentDialog> {
  final TextEditingController _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final eq = widget.equipment;

    return AlertDialog(
      title: Text(
        eq.hasPendingDeletionRequest
            ? 'Approve & Delete ${eq.assetId}?'
            : 'Delete ${eq.assetId}?',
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
              '${eq.name} will be removed from Dashboard, Directory, Archived, and NFC/HID search. Its record and audit history will remain preserved in Firestore to prevent insider sabotage.',
              style: AppTypography.body(color: palette.secondaryText),
            ),
            if (eq.hasPendingDeletionRequest &&
                eq.deletionRequestReason?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: palette.brokenFill,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Technician request: ${eq.deletionRequestReason}',
                  style: AppTypography.body(
                    fontSize: 12,
                    color: palette.brokenText,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _reasonController,
              maxLength: AppConfig.maxDeletionReasonLength,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: eq.hasPendingDeletionRequest
                    ? 'Admin Note (Optional)'
                    : 'Reason (Optional)',
                hintText: eq.hasPendingDeletionRequest
                    ? 'Leave blank to keep technician description...'
                    : 'Reason for deleting this asset...',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop((
            confirmed: true,
            reason: _reasonController.text.trim(),
          )),
          style: TextButton.styleFrom(foregroundColor: palette.brokenText),
          child: Text(
            eq.hasPendingDeletionRequest ? 'Approve & Delete' : 'Delete',
          ),
        ),
      ],
    );
  }
}

class _DenyDeletionRequestDialog extends StatefulWidget {
  const _DenyDeletionRequestDialog({required this.assetId});

  final String assetId;

  @override
  State<_DenyDeletionRequestDialog> createState() =>
      _DenyDeletionRequestDialogState();
}

class _DenyDeletionRequestDialogState
    extends State<_DenyDeletionRequestDialog> {
  final TextEditingController _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AlertDialog(
      title: Text(
        'Deny Deletion Request?',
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
              '${widget.assetId} will stay active and the pending deletion request flag will be cleared.',
              style: AppTypography.body(color: palette.secondaryText),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reasonController,
              maxLength: AppConfig.maxDeletionReasonLength,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Denial Note (Optional)',
                hintText: 'Explain why this asset is being kept...',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop((
            confirmed: true,
            reason: _reasonController.text.trim(),
          )),
          child: const Text('Deny Request'),
        ),
      ],
    );
  }
}

class _RequestAssetDeletionDialog extends StatefulWidget {
  const _RequestAssetDeletionDialog({required this.equipment});

  final Equipment equipment;

  @override
  State<_RequestAssetDeletionDialog> createState() =>
      _RequestAssetDeletionDialogState();
}

class _RequestAssetDeletionDialogState
    extends State<_RequestAssetDeletionDialog> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _descriptionController = TextEditingController();

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  void _submit() {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    Navigator.of(context).pop(_descriptionController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AlertDialog(
      title: Text(
        'Request Deletion of ${widget.equipment.assetId}?',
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
              Text(
                'Provide a brief description explaining why ${widget.equipment.name} should be deleted. An administrator will approve or deny your request.',
                style: AppTypography.body(color: palette.secondaryText),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionController,
                maxLength: AppConfig.maxDeletionReasonLength,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Brief Description *',
                  hintText: 'e.g., Decommissioned and replaced by new unit...',
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) {
                    return 'Please provide a brief description.';
                  }
                  if (trimmed.length > AppConfig.maxDeletionReasonLength) {
                    return 'Max ${AppConfig.maxDeletionReasonLength} characters.';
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
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _submit,
          style: TextButton.styleFrom(foregroundColor: palette.brokenText),
          child: const Text('Submit Request'),
        ),
      ],
    );
  }
}
