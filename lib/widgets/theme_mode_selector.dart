// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #9.
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/providers/theme_provider.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

/// Compact 48×48 icon button cycling through `System -> Light -> Dark` for
/// pre-auth screens ([LoginScreen] and [AccountGateScreen]).
class ThemeModeIconButton extends StatelessWidget {
  const ThemeModeIconButton({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<ThemeProvider, ThemeMode>(
      (p) => p.themeMode,
    );
    final palette = context.palette;

    final (IconData icon, String modeName) = switch (themeMode) {
      ThemeMode.system => (Icons.brightness_auto_outlined, 'System'),
      ThemeMode.light => (Icons.light_mode_outlined, 'Light'),
      ThemeMode.dark => (Icons.dark_mode_outlined, 'Dark'),
    };

    return IconButton(
      tooltip: 'Theme: $modeName (tap to switch)',
      onPressed: () async {
        final next = await context.read<ThemeProvider>().cycleThemeMode();
        if (!context.mounted) return;
        final nextLabel = switch (next) {
          ThemeMode.system => 'System',
          ThemeMode.light => 'Light',
          ThemeMode.dark => 'Dark',
        };
        final messenger = ScaffoldMessenger.maybeOf(context);
        if (messenger != null) {
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                duration: const Duration(seconds: 2),
                content: Text('THEME // $nextLabel'.toUpperCase()),
              ),
            );
        }
      },
      icon: Icon(icon, color: palette.primaryBrandText),
    );
  }
}

/// Industrial flat 3-way segmented control (`System` / `Light` / `Dark`)
/// displayed in [ProfileScreen].
class ThemeModeSegmentedCard extends StatelessWidget {
  const ThemeModeSegmentedCard({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final themeMode = context.select<ThemeProvider, ThemeMode>(
      (p) => p.themeMode,
    );
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    final effectiveSystemLabel =
        platformBrightness == Brightness.dark ? 'Dark' : 'Light';

    final subtitle = switch (themeMode) {
      ThemeMode.system =>
        'Following device setting (currently $effectiveSystemLabel)',
      ThemeMode.light => 'Always use Light theme on this device',
      ThemeMode.dark => 'Always use Dark theme on this device',
    };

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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.contrast_outlined,
                size: 18,
                color: palette.primaryBrandText,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Appearance',
                    style: AppTypography.label(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: palette.primaryText,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: AppTypography.body(
              fontSize: 12,
              color: palette.secondaryText,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(3),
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
                Expanded(
                  child: _ThemeOptionButton(
                    icon: Icons.brightness_auto_outlined,
                    label: 'System',
                    selected: themeMode == ThemeMode.system,
                    onTap: () => context.read<ThemeProvider>().setThemeMode(
                      ThemeMode.system,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _ThemeOptionButton(
                    icon: Icons.light_mode_outlined,
                    label: 'Light',
                    selected: themeMode == ThemeMode.light,
                    onTap: () => context.read<ThemeProvider>().setThemeMode(
                      ThemeMode.light,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _ThemeOptionButton(
                    icon: Icons.dark_mode_outlined,
                    label: 'Dark',
                    selected: themeMode == ThemeMode.dark,
                    onTap: () => context.read<ThemeProvider>().setThemeMode(
                      ThemeMode.dark,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeOptionButton extends StatelessWidget {
  const _ThemeOptionButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      button: true,
      selected: selected,
      child: Material(
        color: selected ? palette.cardSurface : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppDimensions.minIconTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: selected
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: palette.hairlineBorder,
                      width: AppDimensions.borderWidth,
                    ),
                  )
                : null,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? palette.primaryBrandText
                      : palette.secondaryText,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: AppTypography.label(
                        fontSize: 13,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected
                            ? palette.primaryText
                            : palette.secondaryText,
                      ),
                    ),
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
