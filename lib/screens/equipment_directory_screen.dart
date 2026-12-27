import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/add_edit_equipment_screen.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/screens/profile_screen.dart';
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

    final canManage = context.read<AuthProvider>().canManageEquipment;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('ASSET "$normalized" NOT FOUND IN REGISTRY'),
        action: canManage
            ? SnackBarAction(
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
              )
            : null,
      ),
    );
  }

  int _countForStatus(EquipmentProvider provider, EquipmentStatus status) {
    return switch (status) {
      EquipmentStatus.working => provider.workingCount,
      EquipmentStatus.needsService => provider.needsServiceCount,
      EquipmentStatus.broken => provider.brokenCount,
    };
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<EquipmentProvider>();
    final items = provider.filteredEquipment;
    final hasActiveFilter =
        provider.showArchived ||
        provider.statusFilter != null ||
        provider.searchQuery.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.appBackground,
      appBar: AppBar(
        title: const Text('Equipment Directory'),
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
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                TextField(
                  controller: _searchController,
                  focusNode: _searchFocusNode,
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
                        : Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.cardSurface,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: AppColors.hairlineBorder,
                                      width: AppDimensions.borderWidth,
                                    ),
                                  ),
                                  child: Text(
                                    'HID',
                                    style: AppTypography.mono(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.secondaryText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChipButton(
                        label: 'All (${provider.totalCount})',
                        selected:
                            !provider.showArchived &&
                            provider.statusFilter == null,
                        onTap: () {
                          provider.setShowArchived(false);
                          provider.setStatusFilter(null);
                        },
                      ),
                      const SizedBox(width: 8),
                      ...EquipmentStatus.values.map((status) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _FilterChipButton(
                            label:
                                '${status.label} (${_countForStatus(provider, status)})',
                            selected:
                                !provider.showArchived &&
                                provider.statusFilter == status,
                            onTap: () => provider.setStatusFilter(status),
                          ),
                        );
                      }),
                      _FilterChipButton(
                        label: 'Archived (${provider.archivedCount})',
                        selected: provider.showArchived,
                        onTap: () => provider.setShowArchived(true),
                      ),
                    ],
                  ),
                ),
              ],
            ),
              ),
            ),
          ),
          if (hasActiveFilter)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: const BoxDecoration(
                color: AppColors.subtleSurface,
                border: Border(
                  bottom: BorderSide(
                    color: AppColors.hairlineBorder,
                    width: AppDimensions.borderWidth,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      provider.showArchived
                          ? 'SHOWING ${items.length} ARCHIVED ASSETS'
                          : 'SHOWING ${items.length} OF ${provider.totalCount} ASSETS',
                      style: AppTypography.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.secondaryText,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _searchController.clear();
                      provider.clearFilters();
                    },
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: AppColors.primarySlate,
                    ),
                    child: const Text('Clear'),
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
                              provider.showArchived
                                  ? 'NO ARCHIVED EQUIPMENT RECORDS'
                                  : 'NO MATCHING EQUIPMENT RECORDS',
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
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1080),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth >= 760) {
                            const spacing = 10.0;
                            final cardWidth =
                                (constraints.maxWidth - 32 - spacing) / 2;
                            return SingleChildScrollView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                14,
                                16,
                                88,
                              ),
                              child: Wrap(
                                spacing: spacing,
                                runSpacing: spacing,
                                children: items.map((item) {
                                  return SizedBox(
                                    width: cardWidth,
                                    child: EquipmentCard(
                                      equipment: item,
                                      onTap: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) =>
                                                EquipmentDetailsScreen(
                                                  assetId: item.assetId,
                                                ),
                                          ),
                                        );
                                      },
                                    ),
                                  );
                                }).toList(),
                              ),
                            );
                          }

                          return ListView.separated(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final item = items[index];
                              return EquipmentCard(
                                equipment: item,
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => EquipmentDetailsScreen(
                                        assetId: item.assetId,
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: context.watch<AuthProvider>().canManageEquipment
          ? FloatingActionButton.extended(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AddEditEquipmentScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.add),
              label: const Text('Add Asset'),
            )
          : null,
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
    return Material(
      color: selected
          ? AppColors.primarySlate
          : AppColors.subtleSurface,
      borderRadius: AppDimensions.borderRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppDimensions.borderRadius,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: AppDimensions.borderRadius,
            border: Border.all(
              color: selected
                  ? AppColors.primarySlate
                  : AppColors.hairlineBorder,
              width: AppDimensions.borderWidth,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTypography.label(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? AppColors.cardSurface : AppColors.primaryText,
            ),
          ),
        ),
      ),
    );
  }
}
