import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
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
    final style = EquipmentStatusStyle.of(equipment.status);

    return Material(
      color: AppColors.cardSurface,
      borderRadius: AppDimensions.borderRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppDimensions.borderRadius,
        child: Container(
          constraints: const BoxConstraints(minHeight: 84),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: AppDimensions.borderRadius,
            border: Border.all(
              color: highlightBorder
                  ? style.textColor
                  : AppColors.hairlineBorder,
              width: AppDimensions.borderWidth,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.appBackground,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: AppColors.primarySlate,
                        width: 1.2,
                      ),
                    ),
                    child: Text(
                      equipment.assetId,
                      style: AppTypography.mono(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primarySlate,
                      ),
                    ),
                  ),
                  const Spacer(),
                  StatusBadge(status: equipment.status, compact: true),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                equipment.name,
                style: AppTypography.heading(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryText,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 15,
                    color: AppColors.secondaryText,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      equipment.roomLocation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.secondaryText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${_timestampFormat.format(equipment.lastInspectedAt)} · ${equipment.updatedBy}',
                    style: AppTypography.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: AppColors.secondaryText,
                      letterSpacing: 0.2,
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
