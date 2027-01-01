// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #9.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/add_edit_equipment_screen.dart';
import 'package:assetkeyapp/screens/dashboard_screen.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/screens/equipment_directory_screen.dart';
import 'package:assetkeyapp/services/deep_link_service.dart';
import 'package:assetkeyapp/services/nfc_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/nfc_scan_sheet.dart';
import 'package:assetkeyapp/widgets/offline_sync_banner.dart';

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

  StreamSubscription<String>? _ambientNfcSubscription;

  @override
  void initState() {
    super.initState();
    final nfcService = context.read<NfcService>();
    _ambientNfcSubscription = nfcService.onAmbientAssetIdRead.listen(
      _handleExternalAssetId,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final deepLinkService = context.read<DeepLinkService>();
      final pendingAssetId = deepLinkService.consumePendingAssetId();
      if (pendingAssetId != null && pendingAssetId.isNotEmpty) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => EquipmentDetailsScreen(assetId: pendingAssetId),
          ),
        );
        return;
      }

      final launchNfcAssetId = await nfcService.consumeInitialAssetId();
      if (!mounted || launchNfcAssetId == null || launchNfcAssetId.isEmpty) {
        return;
      }
      _handleExternalAssetId(launchNfcAssetId);
    });
  }

  @override
  void dispose() {
    _ambientNfcSubscription?.cancel();
    super.dispose();
  }

  void _handleExternalAssetId(String rawAssetId) {
    if (!mounted) return;
    final normalizedId = Equipment.normalizeAssetId(rawAssetId);
    if (normalizedId.isEmpty) return;

    final match = context.read<EquipmentProvider>().findByAssetId(normalizedId);
    final navigator = Navigator.of(context);
    if (match != null) {
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => EquipmentDetailsScreen(assetId: match.assetId),
        ),
      );
      return;
    }

    final canManage = context.read<AuthProvider>().canManageEquipment;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('NFC tag "$normalizedId" not found in registry.'),
        action: canManage
            ? SnackBarAction(
                label: 'Register',
                onPressed: () {
                  navigator.push(
                    MaterialPageRoute<void>(
                      builder: (_) => AddEditEquipmentScreen(
                        prefilledAssetId: normalizedId,
                      ),
                    ),
                  );
                },
              )
            : null,
      ),
    );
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
                  child: Column(
                    children: [
                      const SafeArea(
                        bottom: false,
                        child: OfflineSyncBanner(),
                      ),
                      Expanded(
                        child: IndexedStack(
                          index: activeIndex,
                          children: _tabs,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          body: Column(
            children: [
              const SafeArea(
                bottom: false,
                child: OfflineSyncBanner(),
              ),
              Expanded(
                child: IndexedStack(
                  index: activeIndex,
                  children: _tabs,
                ),
              ),
            ],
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
    final palette = context.palette;

    return Container(
      width: 96,
      decoration: BoxDecoration(
        color: palette.cardSurface,
        border: Border(
          right: BorderSide(
            color: palette.hairlineBorder,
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
              container: true,
              button: true,
              label: 'Scan NFC Tag',
              excludeSemantics: true,
              onTap: onTapScan,
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: onTapScan,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: palette.accentOrangeFill,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: palette.hairlineBorder,
                              width: AppDimensions.borderWidth,
                            ),
                          ),
                          child: Icon(
                            Icons.nfc_sharp,
                            size: 26,
                            color: palette.onAccentOrangeFill,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Scan',
                          style: AppTypography.label(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: palette.primaryBrandText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Expanded(
              child: NavigationRail(
                backgroundColor: palette.cardSurface,
                selectedIndex: activeIndex,
                onDestinationSelected: onSelectTab,
                labelType: NavigationRailLabelType.all,
                indicatorColor: palette.subtleSurface,
                selectedIconTheme: IconThemeData(
                  color: palette.primaryBrandText,
                ),
                unselectedIconTheme: IconThemeData(
                  color: palette.secondaryText,
                ),
                selectedLabelTextStyle: AppTypography.label(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: palette.primaryBrandText,
                ),
                unselectedLabelTextStyle: AppTypography.label(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: palette.secondaryText,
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
  static const double _barHeight = 68.0;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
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
              decoration: BoxDecoration(
                color: palette.cardSurface,
                border: Border(
                  top: BorderSide(
                    color: palette.hairlineBorder,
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
              container: true,
              button: true,
              label: 'Scan NFC Tag',
              excludeSemantics: true,
              onTap: onTapScan,
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: onTapScan,
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: palette.cardSurface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: palette.hairlineBorder,
                              width: AppDimensions.borderWidth,
                            ),
                          ),
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: palette.accentOrangeFill,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.nfc_sharp,
                              size: 24,
                              color: palette.onAccentOrangeFill,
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
                            color: palette.primaryBrandText,
                          ),
                        ),
                      ],
                    ),
                  ),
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
    final palette = context.palette;
    final color = selected ? palette.primaryBrandText : palette.secondaryText;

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
