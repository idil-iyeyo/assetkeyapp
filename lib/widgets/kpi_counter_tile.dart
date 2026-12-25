import 'package:material_ui/material_ui.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

/// Minimalist KPI tile displaying a live equipment status count in JetBrains Mono.
class KpiCounterTile extends StatelessWidget {
  const KpiCounterTile({
    super.key,
    required this.label,
    required this.count,
    required this.accentColor,
    required this.badgeFill,
    this.onTap,
  });

  final String label;
  final int count;
  final Color accentColor;
  final Color badgeFill;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: '$label: $count assets',
      child: Material(
        color: AppColors.subtleSurface,
        borderRadius: AppDimensions.borderRadius,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppDimensions.borderRadius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 96),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: AppDimensions.borderRadius,
              border: Border.all(
                color: AppColors.hairlineBorder,
                width: AppDimensions.borderWidth,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: accentColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                label.toUpperCase(),
                                maxLines: 1,
                                style: AppTypography.label(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.secondaryText,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.arrow_outward,
                        size: 13,
                        color: AppColors.secondaryText,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  count.toString().padLeft(2, '0'),
                  style: AppTypography.kpiNumeral(
                    color: AppColors.primaryText,
                    fontSize: 28,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
