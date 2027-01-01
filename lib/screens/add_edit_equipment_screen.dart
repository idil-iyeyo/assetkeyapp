// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #4, #6, #9.
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/services/nfc_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

/// Reusable modal dialog encoding an uppercase [assetId] onto an NTAG213 NFC tag.
Future<void> showNfcWriteDialog(
  BuildContext context, {
  required String assetId,
}) {
  final nfcService = context.read<NfcService>();
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _NfcWriteDialog(
      assetId: Equipment.normalizeAssetId(assetId),
      nfcService: nfcService,
    ),
  );
}

/// Screen 09: Add / Edit Equipment with Asset ID uniqueness guard and NTAG213 NFC writer.
class AddEditEquipmentScreen extends StatefulWidget {
  const AddEditEquipmentScreen({
    super.key,
    this.existingEquipment,
    this.prefilledAssetId,
  });

  final Equipment? existingEquipment;
  final String? prefilledAssetId;

  bool get isEditMode => existingEquipment != null;

  @override
  State<AddEditEquipmentScreen> createState() => _AddEditEquipmentScreenState();
}

class _AddEditEquipmentScreenState extends State<AddEditEquipmentScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _assetIdController;
  late final TextEditingController _nameController;
  late final TextEditingController _roomController;
  final TextEditingController _editNoteController = TextEditingController();
  late EquipmentStatus _selectedStatus;

  String? _duplicateError;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingEquipment;
    _assetIdController = TextEditingController(
      text:
          existing?.assetId ??
          (widget.prefilledAssetId != null
              ? Equipment.normalizeAssetId(widget.prefilledAssetId!)
              : ''),
    );
    _nameController = TextEditingController(text: existing?.name ?? '');
    _roomController = TextEditingController(text: existing?.roomLocation ?? '');
    _selectedStatus = existing?.status ?? EquipmentStatus.working;
  }

  @override
  void dispose() {
    _assetIdController.dispose();
    _nameController.dispose();
    _roomController.dispose();
    _editNoteController.dispose();
    super.dispose();
  }

  Future<void> _saveEquipment() async {
    setState(() => _duplicateError = null);

    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    final palette = context.palette;
    final equipmentProvider = context.read<EquipmentProvider>();
    final auth = context.read<AuthProvider>();
    final actor = auth.currentActor;
    if (!auth.canManageEquipment || actor == null) {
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
    final normalizedId = Equipment.normalizeAssetId(_assetIdController.text);

    try {
      if (widget.isEditMode) {
        if (!auth.isOnline) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: palette.destructiveFill,
              content: Text(
                'OFFLINE: Editing existing asset details requires internet.',
                style: AppTypography.body(
                  fontSize: 13,
                  color: palette.onDestructiveFill,
                ),
              ),
            ),
          );
          return;
        }
        final existing = widget.existingEquipment!;
        final updated = existing.copyWith(
          name: _nameController.text.trim(),
          roomLocation: _roomController.text.trim(),
          status: _selectedStatus,
          updatedByUid: actor.uid,
          updatedByName: actor.fullName,
          updatedByStaffId: actor.staffId,
          updatedByRole: actor.role,
        );
        await equipmentProvider.updateEquipment(
          updated: updated,
          previousStatus: existing.status,
          actor: actor,
          note: _editNoteController.text.trim(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('UPDATED // $normalizedId')),
        );
        Navigator.of(context).pop();
        return;
      }

      final exists = await equipmentProvider.assetExists(normalizedId);
      if (!mounted) return;
      if (exists) {
        final isReservedDeleted = equipmentProvider.isAssetSoftDeleted(
          normalizedId,
        );
        setState(() {
          _duplicateError = isReservedDeleted
              ? 'RESERVED_ASSET_ID: "$normalizedId" was previously deleted and remains reserved in the audit registry.'
              : 'DUPLICATE_ASSET_ID: "$normalizedId" already exists in registry.';
        });
        return;
      }

      final queuedOffline = await equipmentProvider.addEquipment(
        assetId: normalizedId,
        name: _nameController.text.trim(),
        roomLocation: _roomController.text.trim(),
        initialStatus: _selectedStatus,
        actor: actor,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            queuedOffline
                ? 'QUEUED OFFLINE // $normalizedId'
                : 'REGISTERED // $normalizedId',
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
            'SAVE FAILED: $e',
            style: AppTypography.body(
              fontSize: 13,
              color: p.onDestructiveFill,
            ),
          ),
        ),
      );
    }
  }

  Future<void> _openNfcWriteDialog() async {
    final normalizedId = Equipment.normalizeAssetId(_assetIdController.text);
    if (normalizedId.isEmpty) {
      final p = context.palette;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: p.destructiveFill,
          content: Text(
            'Enter an Asset ID before writing to an NTAG213 tag.',
            style: AppTypography.body(
              fontSize: 13,
              color: p.onDestructiveFill,
            ),
          ),
        ),
      );
      return;
    }

    await showNfcWriteDialog(context, assetId: normalizedId);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isSaving = context.select<EquipmentProvider, bool>(
      (p) => p.isMutating,
    );
    final isOnline = context.select<AuthProvider, bool>((p) => p.isOnline);
    final saveBlockedOffline = widget.isEditMode && !isOnline;

    return Scaffold(
      backgroundColor: palette.appBackground,
      appBar: AppBar(
        title: Text(widget.isEditMode ? 'Edit Equipment' : 'Add Equipment'),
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
                          color: widget.isEditMode
                              ? palette.brokenFill
                              : palette.accentSoftFill,
                          borderRadius: AppDimensions.borderRadius,
                          border: Border.all(
                            color: (widget.isEditMode
                                    ? palette.brokenText
                                    : palette.accentOrange)
                                .withValues(alpha: 0.32),
                            width: AppDimensions.borderWidth,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.cloud_off_outlined,
                              size: 16,
                              color: widget.isEditMode
                                  ? palette.brokenText
                                  : palette.accentOrangeText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.isEditMode
                                    ? 'OFFLINE MODE · Editing existing asset metadata requires an internet connection.'
                                    : 'OFFLINE MODE · Asset will be saved locally and auto-synced when online. NFC tag writing works offline.',
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: widget.isEditMode
                                      ? palette.brokenText
                                      : palette.accentOrangeText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (_duplicateError != null) ...[
                      Semantics(
                        container: true,
                        liveRegion: true,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: palette.brokenFill,
                            borderRadius: AppDimensions.borderRadius,
                            border: Border.all(
                              color: palette.brokenText.withValues(alpha: 0.3),
                              width: AppDimensions.borderWidth,
                            ),
                          ),
                          child: Text(
                            _duplicateError!,
                            style: AppTypography.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: palette.brokenText,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: palette.cardSurface,
                        borderRadius: AppDimensions.borderRadius,
                        border: Border.all(
                          color: palette.hairlineBorder,
                          width: AppDimensions.borderWidth,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'ASSET SPECIFICATION',
                              style: AppTypography.sectionHeader(
                                color: palette.secondaryText,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _assetIdController,
                            enabled: !widget.isEditMode,
                            textInputAction: TextInputAction.next,
                            inputFormatters: [UpperCaseTextFormatter()],
                            style: AppTypography.mono(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: widget.isEditMode
                                  ? palette.secondaryText
                                  : palette.primaryText,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Asset ID',
                              hintText: 'e.g., PC-01',
                              prefixIcon: const Icon(Icons.tag),
                              helperText: widget.isEditMode
                                  ? 'Primary asset identifier is locked.'
                                  : 'Trimmed uppercase document key (encoded onto NFC tags).',
                            ),
                            validator: (value) {
                              final normalized = Equipment.normalizeAssetId(
                                value ?? '',
                              );
                              if (normalized.isEmpty) {
                                return 'Asset ID is required.';
                              }
                              if (!AppConfig.assetIdPattern.hasMatch(
                                normalized,
                              )) {
                                return 'Use 1–${AppConfig.maxAssetIdLength} chars (A-Z, 0-9, ".", "_", "-").';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _nameController,
                            textInputAction: TextInputAction.next,
                            style: AppTypography.body(
                              fontSize: 16,
                              color: palette.primaryText,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Equipment Name',
                              hintText: 'e.g., Digital Storage Oscilloscope',
                              prefixIcon: Icon(
                                Icons.precision_manufacturing_outlined,
                              ),
                            ),
                            validator: (value) {
                              final trimmed = value?.trim() ?? '';
                              if (trimmed.isEmpty) {
                                return 'Equipment name is required.';
                              }
                              if (trimmed.length >
                                  AppConfig.maxEquipmentNameLength) {
                                return 'Max ${AppConfig.maxEquipmentNameLength} characters.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _roomController,
                            textInputAction: TextInputAction.done,
                            style: AppTypography.body(
                              fontSize: 16,
                              color: palette.primaryText,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Room Location',
                              hintText: 'e.g., Lab Room B-204',
                              prefixIcon: Icon(Icons.location_on_outlined),
                            ),
                            validator: (value) {
                              final trimmed = value?.trim() ?? '';
                              if (trimmed.isEmpty) {
                                return 'Room location is required.';
                              }
                              if (trimmed.length >
                                  AppConfig.maxRoomLocationLength) {
                                return 'Max ${AppConfig.maxRoomLocationLength} characters.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          DropdownButtonFormField<EquipmentStatus>(
                            initialValue: _selectedStatus,
                            isExpanded: true,
                            dropdownColor: palette.cardSurface,
                            decoration: InputDecoration(
                              labelText: widget.isEditMode
                                  ? 'Operational Status'
                                  : 'Initial Status',
                              prefixIcon: const Icon(Icons.flag_outlined),
                            ),
                            items: EquipmentStatus.values.map((status) {
                              return DropdownMenuItem<EquipmentStatus>(
                                value: status,
                                child: Text(
                                  status.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.label(
                                    fontSize: 14,
                                    color: palette.primaryText,
                                  ),
                                ),
                              );
                            }).toList(),
                            onChanged: (value) {
                              if (value != null) {
                                setState(() => _selectedStatus = value);
                              }
                            },
                          ),
                          if (widget.isEditMode) ...[
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _editNoteController,
                              maxLength: AppConfig.maxNoteLength,
                              minLines: 2,
                              maxLines: 4,
                              style: AppTypography.body(
                                fontSize: 16,
                                color: palette.primaryText,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Edit / Audit Note (Optional)',
                                hintText:
                                    'Summarize what changed (recorded in maintenance history)...',
                                alignLabelWithHint: true,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: isSaving ? null : _openNfcWriteDialog,
                      icon: Icon(
                        Icons.nfc_sharp,
                        color: palette.accentOrange,
                      ),
                      label: const Text('Write ID to NFC Tag'),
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
                  onPressed: isSaving || saveBlockedOffline
                      ? null
                      : _saveEquipment,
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
                    isSaving
                        ? 'Saving...'
                        : (!isOnline && !widget.isEditMode
                              ? 'Save Offline'
                              : 'Save Equipment'),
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

class _NfcWriteDialog extends StatefulWidget {
  const _NfcWriteDialog({
    required this.assetId,
    required this.nfcService,
  });

  final String assetId;
  final NfcService nfcService;

  @override
  State<_NfcWriteDialog> createState() => _NfcWriteDialogState();
}

class _NfcWriteDialogState extends State<_NfcWriteDialog>
    with WidgetsBindingObserver {
  NfcHardwareState? _hardwareState;
  String _status = 'INITIALIZING NFC WRITER...';
  bool _completed = false;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _beginWrite();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_completed) {
      _beginWrite();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.nfcService.stopSession();
    super.dispose();
  }

  Future<void> _beginWrite() async {
    final availability = await widget.nfcService.checkAvailability();
    if (!mounted) return;
    if (availability != NfcHardwareState.enabled) {
      setState(() {
        _hardwareState = availability;
        _isError = true;
        _status = availability == NfcHardwareState.disabled
            ? 'NFC_DISABLED: Enable NFC radio in device settings.'
            : 'NO_NFC_HARDWARE: NTAG213 encoding requires physical NFC hardware.';
      });
      await widget.nfcService.stopSession();
      return;
    }

    setState(() {
      _hardwareState = availability;
      _isError = false;
      _status =
          'HOLD NTAG213 TAG STEADY AGAINST THE BACK CENTER OF YOUR PHONE TO ENCODE "${widget.assetId}"';
    });

    await widget.nfcService.startWriteSession(
      assetId: widget.assetId,
      onWriteSuccess: (encodedId) {
        if (!mounted) return;
        setState(() {
          _completed = true;
          _isError = false;
          _status = 'WRITE_OK // NDEF TEXT "$encodedId" ENCODED';
        });
      },
      onError: (message) {
        if (!mounted) return;
        setState(() {
          _isError = true;
          _status = message;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.nfc_sharp, color: palette.accentOrange),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Encode NTAG213 Tag',
              style: AppTypography.heading(
                fontSize: 18,
                color: palette.primaryText,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _completed
                  ? palette.workingFill
                  : (_isError ? palette.brokenFill : palette.subtleSurface),
              borderRadius: AppDimensions.borderRadius,
              border: Border.all(
                color: _completed
                    ? palette.workingText.withValues(alpha: 0.3)
                    : (_isError
                          ? palette.brokenText.withValues(alpha: 0.3)
                          : palette.hairlineBorder),
                width: AppDimensions.borderWidth,
              ),
            ),
            child: Text(
              _status,
              style: AppTypography.mono(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _completed
                    ? palette.workingText
                    : (_isError ? palette.brokenText : palette.primaryText),
              ),
            ),
          ),
        ],
      ),
      actions: [
        if (!_completed && _hardwareState == NfcHardwareState.disabled)
          TextButton(
            onPressed: widget.nfcService.openNfcSettings,
            child: const Text('Open NFC Settings'),
          )
        else if (!_completed &&
            _isError &&
            _hardwareState == NfcHardwareState.enabled)
          TextButton(
            onPressed: _beginWrite,
            child: const Text('Retry'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_completed ? 'Done' : 'Cancel'),
        ),
      ],
    );
  }
}
