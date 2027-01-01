// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #4, #9.
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/offline_queue_item.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/screens/add_edit_equipment_screen.dart';
import 'package:assetkeyapp/services/offline_sync_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/status_badge.dart';

/// Queue & on-device conflict resolution screen displaying paused offline
/// mutations side-by-side against the live server record.
class SyncCenterScreen extends StatelessWidget {
  const SyncCenterScreen({super.key});

  static final DateFormat _timestampFormat = DateFormat('yyyy-MM-dd HH:mm');

  Future<void> _confirmDiscard(
    BuildContext context,
    OfflineQueueItem item,
  ) async {
    final isCreate = item.type == OfflineMutationType.createEquipment;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final palette = dialogContext.palette;
        return AlertDialog(
          title: Text(
            'Discard Offline Entry?',
            style: AppTypography.heading(
              fontSize: 18,
              color: palette.primaryText,
            ),
          ),
          content: Text(
            isCreate
                ? 'This will remove the unsynced draft for ${item.assetId} (and any follow-up offline inspections tied only to it) from this device.'
                : 'This will permanently remove your unsynced inspection for ${item.assetId} from this device.',
            style: AppTypography.body(color: palette.secondaryText),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: palette.brokenText,
              ),
              child: const Text('Discard'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;
    await context.read<OfflineSyncService>().discardItem(item.queueId);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('DISCARDED // ${item.assetId}')),
    );
  }

  Future<void> _handleApplyMyStatus(
    BuildContext context,
    OfflineQueueItem item,
  ) async {
    final outcome = await context
        .read<OfflineSyncService>()
        .resolveApplyMyStatus(item.queueId);
    if (!context.mounted) return;
    if (outcome.synced) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'RESOLVED // Applied ${item.newStatus.label} to ${item.assetId}',
          ),
        ),
      );
      return;
    }
    final palette = context.palette;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: palette.destructiveFill,
        content: Text(
          'SYNC FAILED: ${outcome.errorMessage ?? 'Unable to apply update.'}',
          style: AppTypography.body(
            fontSize: 13,
            color: palette.onDestructiveFill,
          ),
        ),
      ),
    );
  }

  Future<void> _handleKeepServerLogNote(
    BuildContext context,
    OfflineQueueItem item,
  ) async {
    final outcome = await context
        .read<OfflineSyncService>()
        .resolveKeepServerAndLogNote(item.queueId);
    if (!context.mounted) return;
    if (outcome.synced) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'RESOLVED // Kept server status & saved offline note on ${item.assetId}',
          ),
        ),
      );
      return;
    }
    final palette = context.palette;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: palette.destructiveFill,
        content: Text(
          'SYNC FAILED: ${outcome.errorMessage ?? 'Unable to save note.'}',
          style: AppTypography.body(
            fontSize: 13,
            color: palette.onDestructiveFill,
          ),
        ),
      ),
    );
  }

  Future<void> _handleRenameDuplicate(
    BuildContext context,
    OfflineQueueItem item,
  ) async {
    final newAssetId = await showDialog<String>(
      context: context,
      builder: (_) => _RenameAssetIdDialog(currentAssetId: item.assetId),
    );
    if (newAssetId == null || !context.mounted) return;

    final outcome = await context
        .read<OfflineSyncService>()
        .resolveRenameDuplicateAsset(
          queueId: item.queueId,
          newAssetId: newAssetId,
        );
    if (!context.mounted) return;
    final palette = context.palette;
    if (outcome.synced) {
      final normalized = Equipment.normalizeAssetId(newAssetId);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('REGISTERED AS $normalized // Re-write NFC if tagged'),
          action: SnackBarAction(
            label: 'Write NFC',
            textColor: palette.accentOrangeText,
            onPressed: () {
              showNfcWriteDialog(context, assetId: normalized);
            },
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: palette.destructiveFill,
        content: Text(
          outcome.errorMessage ?? 'Could not register under "$newAssetId".',
          style: AppTypography.body(
            fontSize: 13,
            color: palette.onDestructiveFill,
          ),
        ),
      ),
    );
  }

  Future<void> _handleConvertDuplicate(
    BuildContext context,
    OfflineQueueItem item,
  ) async {
    final choice = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final palette = dialogContext.palette;
        return AlertDialog(
          title: Text(
            'Log on Existing ${item.assetId}?',
            style: AppTypography.heading(
              fontSize: 18,
              color: palette.primaryText,
            ),
          ),
          content: Text(
            'Instead of creating a duplicate asset, merge your offline entry onto the existing ${item.assetId} record on the server.',
            style: AppTypography.body(color: palette.secondaryText),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Save Note Only'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Update Status & Log'),
            ),
          ],
        );
      },
    );
    if (choice == null || !context.mounted) return;

    final outcome = await context
        .read<OfflineSyncService>()
        .resolveConvertDuplicateToInspection(
          queueId: item.queueId,
          applyStatus: choice,
        );
    if (!context.mounted) return;
    if (outcome.synced) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            choice
                ? 'RESOLVED // Updated ${item.assetId} on server'
                : 'RESOLVED // Saved offline note on ${item.assetId}',
          ),
        ),
      );
      return;
    }
    final palette = context.palette;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: palette.destructiveFill,
        content: Text(
          outcome.errorMessage ?? 'Unable to merge entry.',
          style: AppTypography.body(
            fontSize: 13,
            color: palette.onDestructiveFill,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isOnline = context.select<AuthProvider, bool>((p) => p.isOnline);
    final syncService = context.watch<OfflineSyncService>();
    final conflicts = syncService.conflictItems;
    final pending = syncService.pendingItems;

    return Scaffold(
      backgroundColor: palette.appBackground,
      appBar: AppBar(
        title: const Text('Offline Sync & Conflicts'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isOnline
                                ? palette.workingFill
                                : palette.accentSoftFill,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            isOnline ? 'ONLINE' : 'OFFLINE',
                            style: AppTypography.mono(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isOnline
                                  ? palette.workingText
                                  : palette.accentOrangeText,
                            ),
                          ),
                        ),
                        Text(
                          '${conflicts.length} CONFLICTS · ${pending.length} QUEUED',
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: palette.secondaryText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isOnline
                          ? (conflicts.isNotEmpty
                                ? 'Review conflicts below to finish syncing. Clean items auto-sync in order.'
                                : (pending.isNotEmpty
                                      ? 'Pending items are ready to sync to Cloud Firestore.'
                                      : 'All offline entries are synced with the facility logbook.'))
                          : 'Changes saved offline stay safely queued on this device and auto-sync when connectivity returns.',
                      style: AppTypography.body(
                        fontSize: 13,
                        color: palette.secondaryText,
                      ),
                    ),
                    if (isOnline && pending.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: syncService.isSyncing
                            ? null
                            : syncService.syncPendingQueue,
                        icon: const Icon(Icons.sync),
                        label: Text(
                          syncService.isSyncing ? 'Syncing...' : 'Sync Now',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (conflicts.isNotEmpty) ...[
                const SizedBox(height: 22),
                Text(
                  'CONFLICTS REQUIRING REVIEW',
                  style: AppTypography.sectionHeader(
                    color: palette.brokenText,
                  ),
                ),
                const SizedBox(height: 10),
                ...conflicts.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _ConflictCard(
                      item: item,
                      isOnline: isOnline,
                      isSyncing: syncService.isSyncing,
                      timestampFormat: _timestampFormat,
                      onApplyMine: () => _handleApplyMyStatus(context, item),
                      onKeepServerLogNote: () =>
                          _handleKeepServerLogNote(context, item),
                      onRenameId: () => _handleRenameDuplicate(context, item),
                      onConvertToInspection: () =>
                          _handleConvertDuplicate(context, item),
                      onRetry: () => syncService.retryItem(item.queueId),
                      onDiscard: () => _confirmDiscard(context, item),
                    ),
                  ),
                ),
              ],
              if (pending.isNotEmpty) ...[
                const SizedBox(height: 22),
                Text(
                  'QUEUED FOR AUTO-SYNC',
                  style: AppTypography.sectionHeader(
                    color: palette.secondaryText,
                  ),
                ),
                const SizedBox(height: 10),
                ...pending.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _PendingQueueCard(
                      item: item,
                      timestampFormat: _timestampFormat,
                      onDiscard: () => _confirmDiscard(context, item),
                    ),
                  ),
                ),
              ],
              if (conflicts.isEmpty && pending.isEmpty) ...[
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: palette.workingFill,
                    borderRadius: AppDimensions.borderRadius,
                    border: Border.all(
                      color: palette.workingText.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    'ALL CAUGHT UP // ZERO PENDING OR CONFLICTING ENTRIES',
                    textAlign: TextAlign.center,
                    style: AppTypography.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: palette.workingText,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ConflictCard extends StatelessWidget {
  const _ConflictCard({
    required this.item,
    required this.isOnline,
    required this.isSyncing,
    required this.timestampFormat,
    required this.onApplyMine,
    required this.onKeepServerLogNote,
    required this.onRenameId,
    required this.onConvertToInspection,
    required this.onRetry,
    required this.onDiscard,
  });

  final OfflineQueueItem item;
  final bool isOnline;
  final bool isSyncing;
  final DateFormat timestampFormat;
  final VoidCallback onApplyMine;
  final VoidCallback onKeepServerLogNote;
  final VoidCallback onRenameId;
  final VoidCallback onConvertToInspection;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final conflict = item.conflict;
    final reason = conflict?.reason ?? OfflineConflictReason.concurrentUpdate;
    final serverEq = conflict?.serverEquipment;
    final disabled = !isOnline || isSyncing;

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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: palette.brokenFill,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  reason.label.toUpperCase(),
                  style: AppTypography.mono(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: palette.brokenText,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: palette.subtleSurface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  item.assetId,
                  style: AppTypography.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.primaryBrandText,
                  ),
                ),
              ),
            ],
          ),
          if (conflict?.message != null && conflict!.message!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              conflict.message!,
              style: AppTypography.body(
                fontSize: 13,
                color: palette.primaryText,
              ),
            ),
          ],
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final sideBySide =
                  constraints.maxWidth >= 560 && serverEq != null;
              final offlinePane = _ComparisonPane(
                title: 'YOUR OFFLINE ENTRY',
                accentColor: palette.accentOrangeText,
                fillColor: palette.accentSoftFill,
                status: item.newStatus,
                timestamp: timestampFormat.format(item.recordedAt),
                subtitle: item.type == OfflineMutationType.createEquipment
                    ? '${item.equipmentName} · ${item.roomLocation}'
                    : item.equipmentName,
                detail: item.note.isNotEmpty
                    ? item.note
                    : 'No remarks recorded.',
              );
              final serverPane = serverEq != null
                  ? _ComparisonPane(
                      title: 'LIVE SERVER RECORD',
                      accentColor: palette.primaryBrandText,
                      fillColor: palette.subtleSurface,
                      status: serverEq.status,
                      timestamp: timestampFormat.format(
                        serverEq.lastInspectedAt,
                      ),
                      subtitle: '${serverEq.name} · ${serverEq.roomLocation}',
                      detail:
                          'Updated by ${serverEq.updatedByCompact}'
                          '${serverEq.isArchived ? ' (ARCHIVED)' : ''}',
                    )
                  : null;

              if (sideBySide && serverPane != null) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: offlinePane),
                    const SizedBox(width: 10),
                    Expanded(child: serverPane),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  offlinePane,
                  if (serverPane != null) ...[
                    const SizedBox(height: 10),
                    serverPane,
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 12),
          if (reason == OfflineConflictReason.concurrentUpdate) ...[
            ElevatedButton.icon(
              onPressed: disabled ? null : onApplyMine,
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Apply My Status'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: disabled ? null : onKeepServerLogNote,
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('Keep Server & Log Note'),
            ),
          ] else if (reason == OfflineConflictReason.duplicateAssetId) ...[
            ElevatedButton.icon(
              onPressed: disabled ? null : onRenameId,
              icon: const Icon(Icons.drive_file_rename_outline),
              label: const Text('Change Asset ID'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: disabled ? null : onConvertToInspection,
              icon: const Icon(Icons.merge_type),
              label: const Text('Log on Existing Asset'),
            ),
          ] else if (reason == OfflineConflictReason.assetArchived) ...[
            ElevatedButton.icon(
              onPressed: disabled ? null : onKeepServerLogNote,
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('Save Note to History'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: disabled ? null : onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ] else ...[
            OutlinedButton.icon(
              onPressed: disabled ? null : onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: isSyncing ? null : onDiscard,
              style: TextButton.styleFrom(
                foregroundColor: palette.brokenText,
              ),
              child: const Text('Discard'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ComparisonPane extends StatelessWidget {
  const _ComparisonPane({
    required this.title,
    required this.accentColor,
    required this.fillColor,
    required this.status,
    required this.timestamp,
    required this.subtitle,
    required this.detail,
  });

  final String title;
  final Color accentColor;
  final Color fillColor;
  final EquipmentStatus status;
  final String timestamp;
  final String subtitle;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: AppDimensions.borderRadius,
        border: Border.all(
          color: accentColor.withValues(alpha: 0.25),
          width: AppDimensions.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTypography.mono(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 6),
          StatusBadge(status: status, compact: true),
          const SizedBox(height: 6),
          Text(
            timestamp,
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: palette.secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: AppTypography.label(
              fontSize: 13,
              color: palette.primaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            detail,
            style: AppTypography.body(
              fontSize: 12,
              color: palette.secondaryText,
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingQueueCard extends StatelessWidget {
  const _PendingQueueCard({
    required this.item,
    required this.timestampFormat,
    required this.onDiscard,
  });

  final OfflineQueueItem item;
  final DateFormat timestampFormat;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.all(14),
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
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.subtleSurface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  item.assetId,
                  style: AppTypography.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: palette.primaryBrandText,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.accentSoftFill,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  item.type.badgeLabel,
                  style: AppTypography.mono(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: palette.accentOrangeText,
                  ),
                ),
              ),
              Text(
                timestampFormat.format(item.recordedAt),
                style: AppTypography.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: palette.secondaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.equipmentName,
            style: AppTypography.label(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: palette.primaryText,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: StatusBadge(status: item.newStatus, compact: true),
                ),
              ),
              TextButton(
                onPressed: onDiscard,
                style: TextButton.styleFrom(
                  foregroundColor: palette.brokenText,
                  minimumSize: const Size(
                    AppDimensions.minIconTarget,
                    AppDimensions.minIconTarget,
                  ),
                ),
                child: const Text('Discard'),
              ),
            ],
          ),
          if (item.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              item.note,
              style: AppTypography.body(
                fontSize: 12,
                color: palette.secondaryText,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RenameAssetIdDialog extends StatefulWidget {
  const _RenameAssetIdDialog({required this.currentAssetId});

  final String currentAssetId;

  @override
  State<_RenameAssetIdDialog> createState() => _RenameAssetIdDialogState();
}

class _RenameAssetIdDialogState extends State<_RenameAssetIdDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.currentAssetId}-2');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    Navigator.of(context).pop(Equipment.normalizeAssetId(_controller.text));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AlertDialog(
      title: Text(
        'Change Asset ID',
        style: AppTypography.heading(
          fontSize: 18,
          color: palette.primaryText,
        ),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '"${widget.currentAssetId}" already exists on the server. Enter a new unique Asset ID to register this draft.',
              style: AppTypography.body(
                fontSize: 13,
                color: palette.secondaryText,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _controller,
              autofocus: true,
              inputFormatters: [UpperCaseTextFormatter()],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              style: AppTypography.mono(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: palette.primaryText,
              ),
              decoration: const InputDecoration(
                labelText: 'New Asset ID',
                hintText: 'e.g., OSC-12',
              ),
              validator: (value) {
                final normalized = Equipment.normalizeAssetId(value ?? '');
                if (normalized.isEmpty) {
                  return 'Asset ID is required.';
                }
                if (normalized == widget.currentAssetId) {
                  return 'Choose a different Asset ID.';
                }
                if (!AppConfig.assetIdPattern.hasMatch(normalized)) {
                  return 'Use 1–${AppConfig.maxAssetIdLength} chars (A-Z, 0-9, ".", "_", "-").';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _submit,
          child: const Text('Save & Sync'),
        ),
      ],
    );
  }
}
