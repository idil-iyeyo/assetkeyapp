// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #4, #9.
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/sync_center_screen.dart';
import 'package:assetkeyapp/services/offline_sync_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

/// Persistent, compact connectivity & outbox status banner displayed above the
/// main shell tabs whenever the device is offline, syncing, or has conflicts.
class OfflineSyncBanner extends StatelessWidget {
  const OfflineSyncBanner({super.key});

  static final DateFormat _timeFormat = DateFormat('HH:mm');

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isOnline = context.select<AuthProvider, bool>((p) => p.isOnline);
    final syncService = context.watch<OfflineSyncService>();
    final lastSyncedAt = context.select<EquipmentProvider, DateTime?>(
      (p) => p.lastSyncedAt,
    );

    final conflictCount = syncService.conflictCount;
    final pendingCount = syncService.pendingCount;
    final isSyncing = syncService.isSyncing;

    if (isOnline && conflictCount == 0 && pendingCount == 0 && !isSyncing) {
      return const SizedBox.shrink();
    }

    final (
      Color bg,
      Color fg,
      Color borderColor,
      IconData icon,
      String message,
      String? actionLabel,
    ) = _resolveState(
      palette: palette,
      isOnline: isOnline,
      conflictCount: conflictCount,
      pendingCount: pendingCount,
      isSyncing: isSyncing,
      lastSyncedAt: lastSyncedAt,
    );

    return Semantics(
      container: true,
      liveRegion: true,
      child: Material(
        color: bg,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: borderColor,
                width: AppDimensions.borderWidth,
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: AppTypography.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: fg,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
              if (actionLabel != null) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SyncCenterScreen(),
                      ),
                    );
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: fg,
                    minimumSize: const Size(
                      AppDimensions.minIconTarget,
                      AppDimensions.minIconTarget,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: BorderSide(color: fg.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    actionLabel,
                    style: AppTypography.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: fg,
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

  (Color, Color, Color, IconData, String, String?) _resolveState({
    required AppPalette palette,
    required bool isOnline,
    required int conflictCount,
    required int pendingCount,
    required bool isSyncing,
    required DateTime? lastSyncedAt,
  }) {
    if (conflictCount > 0) {
      final word = conflictCount == 1 ? 'conflict needs' : 'conflicts need';
      return (
        palette.brokenFill,
        palette.brokenText,
        palette.brokenText.withValues(alpha: 0.28),
        Icons.warning_amber_rounded,
        'SYNC PAUSED · $conflictCount $word review',
        'Resolve',
      );
    }

    if (isOnline && (isSyncing || pendingCount > 0)) {
      final count = pendingCount > 0 ? pendingCount : 1;
      final word = count == 1 ? 'change' : 'changes';
      return (
        palette.workingFill,
        palette.workingText,
        palette.workingText.withValues(alpha: 0.28),
        Icons.cloud_upload_outlined,
        'BACK ONLINE · Syncing $count offline $word...',
        'Queue',
      );
    }

    if (pendingCount > 0) {
      final word = pendingCount == 1 ? 'change' : 'changes';
      return (
        palette.accentSoftFill,
        palette.accentOrangeText,
        palette.accentOrange.withValues(alpha: 0.32),
        Icons.cloud_off_outlined,
        'OFFLINE MODE · $pendingCount $word queued for auto-sync',
        'Queue',
      );
    }

    final syncSuffix = lastSyncedAt != null
        ? ' · Synced ${_timeFormat.format(lastSyncedAt)}'
        : '';
    return (
      palette.subtleSurface,
      palette.primaryBrandText,
      palette.hairlineBorder,
      Icons.cloud_off_outlined,
      'OFFLINE MODE · Cached data$syncSuffix',
      null,
    );
  }
}
