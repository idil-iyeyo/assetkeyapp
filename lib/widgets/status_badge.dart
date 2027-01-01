// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #9.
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

  static EquipmentStatusStyle of(
    EquipmentStatus status, {
    AppPalette? palette,
  }) {
    final p = palette ?? AppPalette.light;
    return switch (status) {
      EquipmentStatus.working => EquipmentStatusStyle(
        textColor: p.workingText,
        fillColor: p.workingFill,
        shortCode: 'OK',
        icon: Icons.check_box_outlined,
      ),
      EquipmentStatus.needsService => EquipmentStatusStyle(
        textColor: p.needsServiceText,
        fillColor: p.needsServiceFill,
        shortCode: 'SVC',
        icon: Icons.build_outlined,
      ),
      EquipmentStatus.broken => EquipmentStatusStyle(
        textColor: p.brokenText,
        fillColor: p.brokenFill,
        shortCode: 'FLT',
        icon: Icons.warning_amber_sharp,
      ),
    };
  }
}

/// Soft, high-contrast status badge with subtle semantic border and dot indicator.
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
    final style = EquipmentStatusStyle.of(status, palette: context.palette);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: style.fillColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: style.textColor.withValues(alpha: 0.25),
          width: AppDimensions.borderWidth,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: style.textColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            status.label.toUpperCase(),
            style: AppTypography.label(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w600,
              color: style.textColor,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}
