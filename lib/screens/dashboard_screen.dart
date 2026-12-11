import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/equipment_card.dart';
import 'package:assetkeyapp/widgets/kpi_counter_tile.dart';
import 'package:assetkeyapp/widgets/nfc_scan_sheet.dart';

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
            onPressed: () => NfcScanSheet.show(context),
            tooltip: 'Scan NFC Tag',
            icon: const Icon(Icons.nfc_sharp),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Text(
                'FACILITY STATUS TELEMETRY',
                style: AppTypography.sectionHeader(),
              ),
              const Spacer(),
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
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: KpiCounterTile(
                  label: 'Working',
                  count: provider.workingCount,
                  accentColor: AppColors.workingText,
                  badgeFill: AppColors.workingFill,
                  onTap: () => provider.switchToDirectoryAndFocusSearch(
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
                  onTap: () => provider.switchToDirectoryAndFocusSearch(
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
                  onTap: () => provider.switchToDirectoryAndFocusSearch(
                    filter: EquipmentStatus.broken,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 56,
            child: ElevatedButton.icon(
              onPressed: () => NfcScanSheet.show(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.calibrationOrange,
                foregroundColor: AppColors.cardSurface,
                minimumSize: const Size(double.infinity, 56),
                shape: const RoundedRectangleBorder(
                  borderRadius: AppDimensions.borderRadius,
                  side: BorderSide(
                    color: AppColors.primarySlate,
                    width: AppDimensions.borderWidth,
                  ),
                ),
              ),
              icon: const Icon(Icons.nfc_sharp, size: 24),
              label: Text(
                'SCAN NFC TAG',
                style: AppTypography.label(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.cardSurface,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Text(
                'RECENT ALERTS',
                style: AppTypography.sectionHeader(),
              ),
              const Spacer(),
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
          const SizedBox(height: 10),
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
                  color: AppColors.workingText,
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
                        builder: (_) =>
                            EquipmentDetailsScreen(assetId: equipment.assetId),
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}
