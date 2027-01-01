// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #9.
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

    final palette = context.palette;
    final auth = context.read<AuthProvider>();
    final actor = auth.currentActor;
    if (!auth.canLogMaintenance || actor == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: palette.destructiveFill,
          content: Text(
            'PERMISSION DENIED: Verified writer role required.',
            style: AppTypography.body(
              fontSize: 13,
              color: palette.onDestructiveFill,
            ),
          ),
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
      final p = context.palette;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: p.destructiveFill,
          content: Text(
            'COMMIT FAILED: $e',
            style: AppTypography.body(
              fontSize: 13,
              color: p.onDestructiveFill,
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isSaving = context.select<EquipmentProvider, bool>(
      (p) => p.isMutating,
    );
    final isOnline = context.select<AuthProvider, bool>((p) => p.isOnline);
    final noteRequired = _selectedStatus.requiresNote;

    return Scaffold(
      backgroundColor: palette.appBackground,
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
                          color: palette.accentSoftFill,
                          borderRadius: AppDimensions.borderRadius,
                          border: Border.all(
                            color: palette.accentOrange.withValues(alpha: 0.32),
                            width: AppDimensions.borderWidth,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.cloud_off_outlined,
                              size: 16,
                              color: palette.accentOrangeText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'OFFLINE MODE · Inspection will be saved locally and auto-synced when online.',
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: palette.accentOrangeText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    Container(
                      padding: const EdgeInsets.all(14),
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
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: palette.cardSurface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: palette.hairlineBorder,
                                width: AppDimensions.borderWidth,
                              ),
                            ),
                            child: Text(
                              widget.equipment.assetId,
                              style: AppTypography.mono(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: palette.primaryBrandText,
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
                                    color: palette.primaryText,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.equipment.roomLocation,
                                  style: AppTypography.body(
                                    fontSize: 12,
                                    color: palette.secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.lock_outline,
                            size: 18,
                            color: palette.secondaryText,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Semantics(
                      header: true,
                      child: Text(
                        'SELECT OPERATIONAL CONDITION',
                        style: AppTypography.sectionHeader(
                          color: palette.secondaryText,
                        ),
                      ),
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
                            ? palette.brokenText
                            : palette.secondaryText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _noteController,
                      minLines: 4,
                      maxLines: 6,
                      textInputAction: TextInputAction.newline,
                      style: AppTypography.body(
                        fontSize: 16,
                        color: palette.primaryText,
                      ),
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
        decoration: BoxDecoration(
          color: palette.cardSurface,
          border: Border(
            top: BorderSide(
              color: palette.hairlineBorder,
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
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: palette.onPrimaryBrand,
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
    final palette = context.palette;
    final style = EquipmentStatusStyle.of(status, palette: palette);

    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      child: Material(
        color: selected ? style.fillColor : palette.cardSurface,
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
                    : palette.hairlineBorder,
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
                    color: palette.cardSurface,
                    border: Border.all(
                      color: selected ? style.textColor : palette.secondaryText,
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
                              : palette.primaryText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _subtitle,
                        style: AppTypography.body(
                          fontSize: 12,
                          color: palette.secondaryText,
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
                    color: selected ? style.textColor : palette.secondaryText,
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
