import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/status_badge.dart';

/// Screen 08: Log Inspection & Status with locked header, 3 tactile status cards,
/// strict conditional note validation, and atomic Firestore `WriteBatch` commit.
class UpdateStatusScreen extends StatefulWidget {
  const UpdateStatusScreen({
    super.key,
    required this.equipment,
  });

  final Equipment equipment;

  @override
  State<UpdateStatusScreen> createState() => _UpdateStatusScreenState();
}

class _UpdateStatusScreenState extends State<UpdateStatusScreen> {
  final _formKey = GlobalKey<FormState>();
  final _noteController = TextEditingController();
  late EquipmentStatus _selectedStatus;

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.equipment.status;
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _saveLogEntry() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    final auth = context.read<AuthProvider>();
    final actor = auth.currentActor;
    if (!auth.canLogMaintenance || actor == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppColors.brokenText,
          content: Text('PERMISSION DENIED: Verified writer role required.'),
        ),
      );
      return;
    }
    final equipmentProvider = context.read<EquipmentProvider>();

    try {
      final queuedOffline = await equipmentProvider.logInspection(
        assetId: widget.equipment.assetId,
        equipmentName: widget.equipment.name,
        previousStatus: widget.equipment.status,
        newStatus: _selectedStatus,
        note: _noteController.text.trim(),
        actor: actor,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            queuedOffline
                ? 'QUEUED OFFLINE // ${widget.equipment.assetId} -> ${_selectedStatus.label.toUpperCase()}'
                : 'LOG COMMITTED // ${widget.equipment.assetId} -> ${_selectedStatus.label.toUpperCase()}',
          ),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.brokenText,
          content: Text('COMMIT FAILED: $e'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSaving = context.select<EquipmentProvider, bool>(
      (p) => p.isMutating,
    );
    final isOnline = context.select<AuthProvider, bool>((p) => p.isOnline);
    final noteRequired = _selectedStatus.requiresNote;

    return Scaffold(
      backgroundColor: AppColors.appBackground,
      appBar: AppBar(
        title: const Text('Log Inspection'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(16),
              child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isOnline) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoftFill,
                      borderRadius: AppDimensions.borderRadius,
                      border: Border.all(
                        color: AppColors.calibrationOrange.withValues(
                          alpha: 0.3,
                        ),
                        width: AppDimensions.borderWidth,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.cloud_off_outlined,
                          size: 16,
                          color: AppColors.calibrationOrangeText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'OFFLINE MODE · Inspection will be saved locally and auto-synced when online.',
                            style: AppTypography.mono(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.calibrationOrangeText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                // Locked Read-Only Equipment Header Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.subtleSurface,
                    borderRadius: AppDimensions.borderRadius,
                    border: Border.all(
                      color: AppColors.hairlineBorder,
                      width: AppDimensions.borderWidth,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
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
                          widget.equipment.assetId,
                          style: AppTypography.mono(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primarySlate,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.equipment.name,
                              style: AppTypography.label(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.equipment.roomLocation,
                              style: AppTypography.body(
                                fontSize: 12,
                                color: AppColors.secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.lock_outline,
                        size: 18,
                        color: AppColors.secondaryText,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'SELECT OPERATIONAL CONDITION',
                  style: AppTypography.sectionHeader(),
                ),
                const SizedBox(height: 10),
                ...EquipmentStatus.values.map((status) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _StatusRadioCard(
                      status: status,
                      selected: _selectedStatus == status,
                      onTap: () {
                        setState(() {
                          _selectedStatus = status;
                        });
                      },
                    ),
                  );
                }),
                const SizedBox(height: 10),
                Text(
                  noteRequired
                      ? 'INSPECTION / REPAIR NOTES (REQUIRED)'
                      : 'INSPECTION / REPAIR NOTES (OPTIONAL)',
                  style: AppTypography.sectionHeader(
                    color: noteRequired
                        ? AppColors.brokenText
                        : AppColors.secondaryText,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _noteController,
                  minLines: 4,
                  maxLines: 6,
                  textInputAction: TextInputAction.newline,
                  style: AppTypography.body(fontSize: 16),
                  decoration: InputDecoration(
                    alignLabelWithHint: true,
                    hintText: noteRequired
                        ? 'Describe observed fault, error code, or required service action...'
                        : 'Optional verification readings or calibration remarks...',
                  ),
                  validator: (value) {
                    if (_selectedStatus.requiresNote &&
                        (value == null || value.trim().isEmpty)) {
                      return 'Descriptive notes are required for ${_selectedStatus.label} status.';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
        ),
        ),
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
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: ElevatedButton.icon(
                  onPressed: isSaving ? null : _saveLogEntry,
                  icon: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.cardSurface,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    isSaving ? 'Committing Batch...' : 'Save Log Entry',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusRadioCard extends StatelessWidget {
  const _StatusRadioCard({
    required this.status,
    required this.selected,
    required this.onTap,
  });

  final EquipmentStatus status;
  final bool selected;
  final VoidCallback onTap;

  String get _subtitle => switch (status) {
    EquipmentStatus.working => 'Operating within nominal calibration parameters',
    EquipmentStatus.needsService => 'Degraded performance; schedule maintenance',
    EquipmentStatus.broken => 'Faulted / tagged out of service immediately',
  };

  @override
  Widget build(BuildContext context) {
    final style = EquipmentStatusStyle.of(status);

    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      child: Material(
        color: selected ? style.fillColor : AppColors.cardSurface,
        borderRadius: AppDimensions.borderRadius,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppDimensions.borderRadius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 68),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: AppDimensions.borderRadius,
              border: Border.all(
                color: selected
                    ? style.textColor.withValues(alpha: 0.45)
                    : AppColors.hairlineBorder,
                width: selected
                    ? AppDimensions.focusBorderWidth
                    : AppDimensions.borderWidth,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.cardSurface,
                    border: Border.all(
                      color: selected
                          ? style.textColor
                          : AppColors.secondaryText,
                      width: 2,
                    ),
                  ),
                  child: selected
                      ? Center(
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: style.textColor,
                            ),
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status.label,
                        style: AppTypography.label(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? style.textColor
                              : AppColors.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _subtitle,
                        style: AppTypography.body(
                          fontSize: 12,
                          color: AppColors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  style.shortCode,
                  style: AppTypography.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected ? style.textColor : AppColors.secondaryText,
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
