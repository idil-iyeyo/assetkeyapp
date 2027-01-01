// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #6, #9.
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/status_badge.dart';

/// Industrial flat equipment list card with monospace asset ID tag and semantic status badge.
class EquipmentCard extends StatelessWidget {
  const EquipmentCard({
    super.key,
    required this.equipment,
    required this.onTap,
    this.highlightBorder = false,
  });

  final Equipment equipment;
  final VoidCallback onTap;
  final bool highlightBorder;

  static final DateFormat _timestampFormat = DateFormat('yyyy-MM-dd HH:mm');

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final style = EquipmentStatusStyle.of(equipment.status, palette: palette);

    return Material(
      color: palette.cardSurface,
      borderRadius: AppDimensions.borderRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppDimensions.borderRadius,
        child: Container(
          constraints: const BoxConstraints(minHeight: 84),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: AppDimensions.borderRadius,
            border: Border.all(
              color: highlightBorder
                  ? style.textColor.withValues(alpha: 0.38)
                  : palette.hairlineBorder,
              width: AppDimensions.borderWidth,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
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
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: palette.primaryBrandText,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (equipment.isArchived)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.subtleSurface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: palette.hairlineBorder,
                          width: AppDimensions.borderWidth,
                        ),
                      ),
                      child: Text(
                        'ARCHIVED',
                        style: AppTypography.mono(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: palette.secondaryText,
                        ),
                      ),
                    )
                  else
                    StatusBadge(status: equipment.status, compact: true),
                ],
              ),
              if (equipment.hasPendingDeletionRequest) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: palette.brokenFill,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: palette.brokenText.withValues(alpha: 0.35),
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
              if (equipment.hasSyncConflict || equipment.isPendingSync) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: equipment.hasSyncConflict
                        ? palette.brokenFill
                        : palette.accentSoftFill,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: (equipment.hasSyncConflict
                              ? palette.brokenText
                              : palette.accentOrange)
                          .withValues(alpha: 0.32),
                    ),
                  ),
                  child: Text(
                    equipment.hasSyncConflict
                        ? 'SYNC CONFLICT'
                        : 'PENDING SYNC',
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
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      equipment.name,
                      style: AppTypography.heading(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: palette.primaryText,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: palette.secondaryText,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 15,
                    color: palette.secondaryText,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      equipment.roomLocation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: palette.secondaryText,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.schedule,
                    size: 14,
                    color: palette.secondaryText,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '${_timestampFormat.format(equipment.lastInspectedAt)} · ${equipment.updatedByCompact}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: palette.secondaryText,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
