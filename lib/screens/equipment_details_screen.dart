import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/models/maintenance_log.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/add_edit_equipment_screen.dart';
import 'package:assetkeyapp/screens/update_status_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/status_badge.dart';

/// Screen 07: Equipment Details & Chronological Maintenance Logbook.
class EquipmentDetailsScreen extends StatelessWidget {
  const EquipmentDetailsScreen({
    super.key,
    required this.assetId,
  });

  final String assetId;

  static final DateFormat _timestampFormat = DateFormat('yyyy-MM-dd HH:mm');

  @override
  Widget build(BuildContext context) {
    final provider = context.read<EquipmentProvider>();

    return StreamBuilder<Equipment?>(
      stream: provider.watchEquipment(assetId),
      builder: (context, equipmentSnapshot) {
        final equipment =
            equipmentSnapshot.data ?? provider.findByAssetId(assetId);

        if (equipmentSnapshot.connectionState == ConnectionState.waiting &&
            equipment == null) {
          return Scaffold(
            appBar: AppBar(title: Text(assetId)),
            body: const Center(
              child: CircularProgressIndicator(color: AppColors.primarySlate),
            ),
          );
        }

        if (equipment == null) {
          return Scaffold(
            appBar: AppBar(title: Text(assetId)),
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'EQUIPMENT "$assetId" NOT FOUND',
                        textAlign: TextAlign.center,
                        style: AppTypography.mono(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brokenText,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute<void>(
                              builder: (_) => AddEditEquipmentScreen(
                                prefilledAssetId: assetId,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.add_box_outlined),
                        label: Text('Register Asset $assetId'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.appBackground,
          appBar: AppBar(
            title: Text(
              equipment.assetId,
              style: AppTypography.mono(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryText,
              ),
            ),
            actions: [
              IconButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          AddEditEquipmentScreen(existingEquipment: equipment),
                    ),
                  );
                },
                tooltip: 'Edit Equipment',
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
              _EquipmentHeaderCard(
                equipment: equipment,
                timestampText: _timestampFormat.format(
                  equipment.lastInspectedAt,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => UpdateStatusScreen(equipment: equipment),
                    ),
                  );
                },
                icon: const Icon(Icons.assignment_turned_in_outlined),
                label: const Text('Update Status / Log Issue'),
              ),
              const SizedBox(height: 22),
              StreamBuilder<List<MaintenanceLog>>(
                stream: provider.watchMaintenanceLogs(equipment.assetId),
                builder: (context, logSnapshot) {
                  final logs = logSnapshot.data ?? const <MaintenanceLog>[];
                  final entryWord = logs.length == 1 ? 'ENTRY' : 'ENTRIES';

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'MAINTENANCE HISTORY',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.sectionHeader(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${logs.length} $entryWord',
                            style: AppTypography.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.secondaryText,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (logSnapshot.connectionState ==
                              ConnectionState.waiting &&
                          !logSnapshot.hasData)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: AppColors.primarySlate,
                            ),
                          ),
                        )
                      else if (logs.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            borderRadius: AppDimensions.borderRadius,
                            border: Border.all(
                              color: AppColors.hairlineBorder,
                              width: AppDimensions.borderWidth,
                            ),
                          ),
                          child: Text(
                            'NO MAINTENANCE LOGS RECORDED',
                            style: AppTypography.mono(
                              fontSize: 12,
                              color: AppColors.secondaryText,
                            ),
                          ),
                        )
                      else
                        ...logs.map(
                          (log) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _MaintenanceLogTile(
                              log: log,
                              timestampText: _timestampFormat.format(
                                log.createdAt,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EquipmentHeaderCard extends StatelessWidget {
  const _EquipmentHeaderCard({
    required this.equipment,
    required this.timestampText,
  });

  final Equipment equipment;
  final String timestampText;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: AppDimensions.borderRadius,
        border: Border.all(
          color: AppColors.hairlineBorder,
          width: AppDimensions.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.subtleSurface,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    equipment.assetId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.mono(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primarySlate,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(status: equipment.status),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            equipment.name,
            style: AppTypography.heading(fontSize: 20),
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 12),
          _MetadataRow(
            label: 'LOCATION',
            value: equipment.roomLocation,
            isMonospace: false,
          ),
          const SizedBox(height: 8),
          _MetadataRow(
            label: 'LAST INSPECTED',
            value: timestampText,
            isMonospace: true,
          ),
          const SizedBox(height: 8),
          _MetadataRow(
            label: 'UPDATED BY',
            value: equipment.updatedBy,
            isMonospace: true,
          ),
        ],
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
    required this.label,
    required this.value,
    required this.isMonospace,
  });

  final String label;
  final String value;
  final bool isMonospace;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 126,
          child: Text(
            label,
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.secondaryText,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: isMonospace
                ? AppTypography.mono(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryText,
                  )
                : AppTypography.label(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryText,
                  ),
          ),
        ),
      ],
    );
  }
}

class _MaintenanceLogTile extends StatelessWidget {
  const _MaintenanceLogTile({
    required this.log,
    required this.timestampText,
  });

  final MaintenanceLog log;
  final String timestampText;

  @override
  Widget build(BuildContext context) {
    final newStyle = EquipmentStatusStyle.of(log.newStatus);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: AppDimensions.borderRadius,
        border: Border.all(
          color: AppColors.hairlineBorder,
          width: AppDimensions.borderWidth,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppDimensions.radiusValue - 1),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 3,
                color: newStyle.textColor.withValues(alpha: 0.7),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              timestampText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.secondaryText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              log.technicianName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primarySlate,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: newStyle.fillColor,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: newStyle.textColor.withValues(alpha: 0.22),
                            width: AppDimensions.borderWidth,
                          ),
                        ),
                        child: Text(
                          log.transitionLabel,
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: newStyle.textColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (log.note.isEmpty)
                        Text(
                          'No remarks recorded.',
                          style: AppTypography.body(
                            fontSize: 13,
                            color: AppColors.secondaryText,
                          ).copyWith(fontStyle: FontStyle.italic),
                        )
                      else
                        Text(
                          log.note,
                          style: AppTypography.body(
                            fontSize: 14,
                            color: AppColors.primaryText,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
