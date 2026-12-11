import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/dashboard_screen.dart';
import 'package:assetkeyapp/screens/equipment_directory_screen.dart';
import 'package:assetkeyapp/screens/profile_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

/// Persistent 3-tab shell (`Dashboard`, `Directory`, `Profile`) with crisp 1.5px top divider.
class MainShellScreen extends StatelessWidget {
  const MainShellScreen({super.key});

  static const List<Widget> _tabs = <Widget>[
    DashboardScreen(),
    EquipmentDirectoryScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final activeIndex = context.select<EquipmentProvider, int>(
      (p) => p.activeTabIndex,
    );

    return Scaffold(
      body: IndexedStack(
        index: activeIndex,
        children: _tabs,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.cardSurface,
          border: Border(
            top: BorderSide(
              color: AppColors.hairlineBorder,
              width: AppDimensions.borderWidth,
            ),
          ),
        ),
        child: BottomNavigationBar(
          currentIndex: activeIndex,
          onTap: (index) => context.read<EquipmentProvider>().setActiveTab(index),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.dashboard_outlined),
              activeIcon: Icon(Icons.dashboard),
              label: 'Dashboard',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.precision_manufacturing_outlined),
              activeIcon: Icon(Icons.precision_manufacturing),
              label: 'Directory',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.badge_outlined),
              activeIcon: Icon(Icons.badge),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
