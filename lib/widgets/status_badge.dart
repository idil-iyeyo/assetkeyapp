import 'package:material_ui/material_ui.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

/// Semantic color and code mapping shared by status badges, KPI tiles, and forms.
class EquipmentStatusStyle {
  const EquipmentStatusStyle({
    required this.textColor,
    required this.fillColor,
    required this.shortCode,
    required this.icon,
  });

  final Color textColor;
  final Color fillColor;
  final String shortCode;
  final IconData icon;

  static EquipmentStatusStyle of(EquipmentStatus status) {
    return switch (status) {
      EquipmentStatus.working => const EquipmentStatusStyle(
        textColor: AppColors.workingText,
        fillColor: AppColors.workingFill,
        shortCode: 'OK',
        icon: Icons.check_box_outlined,
      ),
      EquipmentStatus.needsService => const EquipmentStatusStyle(
        textColor: AppColors.needsServiceText,
        fillColor: AppColors.needsServiceFill,
        shortCode: 'SVC',
        icon: Icons.build_outlined,
      ),
      EquipmentStatus.broken => const EquipmentStatusStyle(
        textColor: AppColors.brokenText,
        fillColor: AppColors.brokenFill,
        shortCode: 'FLT',
        icon: Icons.warning_amber_sharp,
      ),
    };
  }
}

/// Crisp, high-contrast status badge with `1.5px` semantic border and `6px` radius.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.status,
    this.compact = false,
  });

  final EquipmentStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final style = EquipmentStatusStyle.of(status);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: style.fillColor,
        borderRadius: AppDimensions.borderRadius,
        border: Border.all(
          color: style.textColor,
          width: AppDimensions.borderWidth,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: style.textColor,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            status.label.toUpperCase(),
            style: AppTypography.label(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
              color: style.textColor,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}
