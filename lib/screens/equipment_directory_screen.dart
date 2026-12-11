import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/add_edit_equipment_screen.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/equipment_card.dart';

/// Screen 05: Equipment Directory (Tab 1) with HID Auto-Type `onSubmitted`
/// lookup, real-time filtering, semantic filter chips, and sharp `+ Add Asset` FAB.
class EquipmentDirectoryScreen extends StatefulWidget {
  const EquipmentDirectoryScreen({super.key});

  @override
  State<EquipmentDirectoryScreen> createState() =>
      _EquipmentDirectoryScreenState();
}

class _EquipmentDirectoryScreenState extends State<EquipmentDirectoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  int _lastHandledFocusTick = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.watch<EquipmentProvider>();
    if (_searchController.text != provider.searchQuery) {
      _searchController.value = TextEditingValue(
        text: provider.searchQuery,
        selection: TextSelection.collapsed(offset: provider.searchQuery.length),
      );
    }
    if (provider.directoryFocusTick != _lastHandledFocusTick) {
      _lastHandledFocusTick = provider.directoryFocusTick;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _searchFocusNode.requestFocus();
        }
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _handleHidSubmit(String rawInput) {
    final normalized = Equipment.normalizeAssetId(rawInput);
    if (normalized.isEmpty) return;

    final provider = context.read<EquipmentProvider>();
    final matched = provider.findByAssetId(normalized);

    if (matched != null) {
      HapticFeedback.heavyImpact().ignore();
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EquipmentDetailsScreen(assetId: matched.assetId),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('ASSET "$normalized" NOT FOUND IN REGISTRY'),
        action: SnackBarAction(
          label: 'ADD ASSET',
          textColor: AppColors.calibrationOrange,
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    AddEditEquipmentScreen(prefilledAssetId: normalized),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<EquipmentProvider>();
    final items = provider.filteredEquipment;

    return Scaffold(
      backgroundColor: AppColors.appBackground,
      appBar: AppBar(
        title: const Text('Equipment Directory'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.calibrationOrange,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.qr_code_scanner,
                      size: 14,
                      color: AppColors.cardSurface,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'HID READY',
                      style: AppTypography.mono(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.cardSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              color: AppColors.cardSurface,
              border: Border(
                bottom: BorderSide(
                  color: AppColors.hairlineBorder,
                  width: AppDimensions.borderWidth,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _searchController,
                  focusNode: _searchFocusNode,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: provider.setSearchQuery,
                  onSubmitted: _handleHidSubmit,
                  style: AppTypography.mono(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Scan HID / Enter Asset ID or Name (e.g., PC-01)',
                    prefixIcon: const Icon(
                      Icons.keyboard_alt_outlined,
                      color: AppColors.calibrationOrange,
                    ),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              provider.setSearchQuery('');
                              _searchFocusNode.requestFocus();
                            },
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChipButton(
                        label: 'All',
                        selected: provider.statusFilter == null,
                        onTap: () => provider.setStatusFilter(null),
                      ),
                      const SizedBox(width: 8),
                      ...EquipmentStatus.values.map((status) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _FilterChipButton(
                            label: status.label,
                            selected: provider.statusFilter == status,
                            onTap: () => provider.setStatusFilter(status),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: provider.isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AppColors.primarySlate,
                    ),
                  )
                : items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AppColors.cardSurface,
                          borderRadius: AppDimensions.borderRadius,
                          border: Border.all(
                            color: AppColors.hairlineBorder,
                            width: AppDimensions.borderWidth,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'NO MATCHING EQUIPMENT RECORDS',
                              style: AppTypography.mono(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primarySlate,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Adjust search query or clear status filter.',
                              style: AppTypography.body(
                                color: AppColors.secondaryText,
                              ),
                            ),
                            const SizedBox(height: 14),
                            OutlinedButton(
                              onPressed: () {
                                _searchController.clear();
                                provider.clearFilters();
                              },
                              child: const Text('Reset Filters'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return EquipmentCard(
                        equipment: item,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  EquipmentDetailsScreen(assetId: item.assetId),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const AddEditEquipmentScreen(),
            ),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Asset'),
      ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppDimensions.borderRadius,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.calibrationOrange
              : AppColors.appBackground,
          borderRadius: AppDimensions.borderRadius,
          border: Border.all(
            color: selected
                ? AppColors.calibrationOrange
                : AppColors.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: AppTypography.label(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.cardSurface : AppColors.primaryText,
          ),
        ),
      ),
    );
  }
}
