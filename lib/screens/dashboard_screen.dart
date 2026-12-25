import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/screens/profile_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/equipment_card.dart';
import 'package:assetkeyapp/widgets/kpi_counter_tile.dart';

/// Screen 04: Dashboard (Tab 0) — Live KPI grid, NFC scan CTA, and Recent Alerts.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<EquipmentProvider>();
    final alerts = provider.recentAlerts;

    return Scaffold(
      backgroundColor: AppColors.appBackground,
      appBar: AppBar(
        title: const Text('AssetKey Dashboard'),
        actions: [
          IconButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ProfileScreen(),
                ),
              );
            },
            tooltip: 'Technician Profile',
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final useTwoColumns = constraints.maxWidth >= 760;
              const spacing = 10.0;
              final contentWidth = constraints.maxWidth - 32;
              final cardWidth = (contentWidth - spacing) / 2;

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'FACILITY STATUS TELEMETRY',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sectionHeader(),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${provider.totalCount} ASSETS',
                style: AppTypography.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.secondaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: KpiCounterTile(
                  label: 'Working',
                  count: provider.workingCount,
                  accentColor: AppColors.workingText,
                  badgeFill: AppColors.workingFill,
                  onTap: () => provider.switchToDirectory(
                    filter: EquipmentStatus.working,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: KpiCounterTile(
                  label: 'Needs Service',
                  count: provider.needsServiceCount,
                  accentColor: AppColors.needsServiceText,
                  badgeFill: AppColors.needsServiceFill,
                  onTap: () => provider.switchToDirectory(
                    filter: EquipmentStatus.needsService,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: KpiCounterTile(
                  label: 'Broken',
                  count: provider.brokenCount,
                  accentColor: AppColors.brokenText,
                  badgeFill: AppColors.brokenFill,
                  onTap: () => provider.switchToDirectory(
                    filter: EquipmentStatus.broken,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  'RECENT ALERTS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.sectionHeader(),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${alerts.length} FLAGGED',
                style: AppTypography.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: alerts.isEmpty
                      ? AppColors.workingText
                      : AppColors.brokenText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (provider.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: CircularProgressIndicator(
                  color: AppColors.primarySlate,
                ),
              ),
            )
          else if (alerts.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.workingFill,
                borderRadius: AppDimensions.borderRadius,
                border: Border.all(
                  color: AppColors.workingText.withValues(alpha: 0.25),
                  width: AppDimensions.borderWidth,
                ),
              ),
              child: Text(
                'ALL REGISTERED ASSETS OPERATIONAL // ZERO ACTIVE ALERTS',
                style: AppTypography.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.workingText,
                ),
              ),
            )
          else if (useTwoColumns)
            Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: alerts.map((equipment) {
                return SizedBox(
                  width: cardWidth,
                  child: EquipmentCard(
                    equipment: equipment,
                    highlightBorder: true,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => EquipmentDetailsScreen(
                            assetId: equipment.assetId,
                          ),
                        ),
                      );
                    },
                  ),
                );
              }).toList(),
            )
          else
            ...alerts.map(
              (equipment) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: EquipmentCard(
                  equipment: equipment,
                  highlightBorder: true,
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EquipmentDetailsScreen(
                          assetId: equipment.assetId,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
              );
            },
          ),
        ),
      ),
    );
  }
}
