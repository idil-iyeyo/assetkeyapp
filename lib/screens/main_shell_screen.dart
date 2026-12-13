import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/dashboard_screen.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/screens/equipment_directory_screen.dart';
import 'package:assetkeyapp/services/deep_link_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/nfc_scan_sheet.dart';

/// Persistent 2-tab shell (`Dashboard`, `Directory`) with a Calibration Orange
/// `Scan` action button, adapting from a mobile bottom bar to a desktop side rail.
class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  static const List<Widget> _tabs = <Widget>[
    DashboardScreen(),
    EquipmentDirectoryScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pendingAssetId =
          context.read<DeepLinkService>().consumePendingAssetId();
      if (pendingAssetId != null && pendingAssetId.isNotEmpty) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => EquipmentDetailsScreen(assetId: pendingAssetId),
          ),
        );
      }
    });
  }

  void _selectTab(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    context.read<EquipmentProvider>().setActiveTab(index);
  }

  void _openScanSheet() {
    FocusManager.instance.primaryFocus?.unfocus();
    NfcScanSheet.show(context);
  }

  @override
  Widget build(BuildContext context) {
    final activeIndex = context
        .select<EquipmentProvider, int>((p) => p.activeTabIndex)
        .clamp(0, 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;

        if (isWide) {
          return Scaffold(
            body: Row(
              children: [
                _IndustrialNavigationRail(
                  activeIndex: activeIndex,
                  onSelectTab: _selectTab,
                  onTapScan: _openScanSheet,
                ),
                Expanded(
                  child: IndexedStack(
                    index: activeIndex,
                    children: _tabs,
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          body: IndexedStack(
            index: activeIndex,
            children: _tabs,
          ),
          bottomNavigationBar: _IndustrialBottomNavBar(
            activeIndex: activeIndex,
            onSelectTab: _selectTab,
            onTapScan: _openScanSheet,
          ),
        );
      },
    );
  }
}

class _IndustrialNavigationRail extends StatelessWidget {
  const _IndustrialNavigationRail({
    required this.activeIndex,
    required this.onSelectTab,
    required this.onTapScan,
  });

  final int activeIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onTapScan;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 96,
      decoration: const BoxDecoration(
        color: AppColors.cardSurface,
        border: Border(
          right: BorderSide(
            color: AppColors.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            const SizedBox(height: 16),
            Semantics(
              button: true,
              label: 'Scan NFC Tag',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTapScan,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Material(
                      color: AppColors.calibrationOrangeFill,
                      borderRadius: AppDimensions.borderRadius,
                      child: InkWell(
                        onTap: onTapScan,
                        borderRadius: AppDimensions.borderRadius,
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            borderRadius: AppDimensions.borderRadius,
                            border: Border.all(
                              color: AppColors.primarySlate,
                              width: AppDimensions.borderWidth,
                            ),
                          ),
                          child: const Icon(
                            Icons.nfc_sharp,
                            size: 26,
                            color: AppColors.cardSurface,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Scan',
                      style: AppTypography.label(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primarySlate,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Expanded(
              child: NavigationRail(
                backgroundColor: AppColors.cardSurface,
                selectedIndex: activeIndex,
                onDestinationSelected: onSelectTab,
                labelType: NavigationRailLabelType.all,
                indicatorColor: AppColors.appBackground,
                selectedIconTheme: const IconThemeData(
                  color: AppColors.primarySlate,
                ),
                unselectedIconTheme: const IconThemeData(
                  color: AppColors.secondaryText,
                ),
                selectedLabelTextStyle: AppTypography.label(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primarySlate,
                ),
                unselectedLabelTextStyle: AppTypography.label(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.secondaryText,
                ),
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.dashboard_outlined),
                    selectedIcon: Icon(Icons.dashboard),
                    label: Text('Dashboard'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.precision_manufacturing_outlined),
                    selectedIcon: Icon(Icons.precision_manufacturing),
                    label: Text('Directory'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IndustrialBottomNavBar extends StatelessWidget {
  const _IndustrialBottomNavBar({
    required this.activeIndex,
    required this.onSelectTab,
    required this.onTapScan,
  });

  final int activeIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onTapScan;

  static const double _protrusion = 14.0;
  static const double _barHeight = 64.0;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final totalHeight = _protrusion + _barHeight + bottomInset;

    return SizedBox(
      height: totalHeight,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          Positioned(
            top: _protrusion,
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.only(bottom: bottomInset),
              decoration: const BoxDecoration(
                color: AppColors.cardSurface,
                border: Border(
                  top: BorderSide(
                    color: AppColors.hairlineBorder,
                    width: AppDimensions.borderWidth,
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _NavTabButton(
                      icon: Icons.dashboard_outlined,
                      activeIcon: Icons.dashboard,
                      label: 'Dashboard',
                      selected: activeIndex == 0,
                      onTap: () => onSelectTab(0),
                    ),
                  ),
                  const Expanded(child: SizedBox.shrink()),
                  Expanded(
                    child: _NavTabButton(
                      icon: Icons.precision_manufacturing_outlined,
                      activeIcon: Icons.precision_manufacturing,
                      label: 'Directory',
                      selected: activeIndex == 1,
                      onTap: () => onSelectTab(1),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 0,
            bottom: bottomInset,
            child: Semantics(
              button: true,
              label: 'Scan NFC Tag',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTapScan,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Material(
                      color: AppColors.calibrationOrangeFill,
                      borderRadius: AppDimensions.borderRadius,
                      child: InkWell(
                        onTap: onTapScan,
                        borderRadius: AppDimensions.borderRadius,
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            borderRadius: AppDimensions.borderRadius,
                            border: Border.all(
                              color: AppColors.primarySlate,
                              width: AppDimensions.borderWidth,
                            ),
                          ),
                          child: const Icon(
                            Icons.nfc_sharp,
                            size: 24,
                            color: AppColors.cardSurface,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Scan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.label(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primarySlate,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavTabButton extends StatelessWidget {
  const _NavTabButton({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primarySlate : AppColors.secondaryText;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? activeIcon : icon,
                  size: 22,
                  color: color,
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.label(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: color,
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
