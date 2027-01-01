// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #9.
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/equipment.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/add_edit_equipment_screen.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/services/nfc_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

enum _ScanSheetMode { scanNfc, keyInId }

/// Screen 06: Multi-action Asset Scan & Quick Lookup sheet (`Scan NFC`, `Key In ID`, `Add New Asset`).
class NfcScanSheet extends StatefulWidget {
  const NfcScanSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.4),
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final palette = dialogContext.palette;
        return Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            color: palette.cardSurface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(16),
            ),
            clipBehavior: Clip.antiAlias,
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxWidth: 560),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: palette.hairlineBorder,
                    width: AppDimensions.borderWidth,
                  ),
                ),
              ),
              child: const NfcScanSheet(),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(opacity: curved, child: child);
      },
    );
  }

  @override
  State<NfcScanSheet> createState() => _NfcScanSheetState();
}

class _NfcScanSheetState extends State<NfcScanSheet>
    with WidgetsBindingObserver {
  late final NfcService _nfcService;
  final TextEditingController _manualIdController = TextEditingController();
  final FocusNode _manualIdFocusNode = FocusNode();

  _ScanSheetMode _mode = _ScanSheetMode.scanNfc;
  NfcHardwareState? _hardwareState;
  String _statusLine = 'INITIALIZING NFC RADIO...';
  String? _unregisteredAssetId;
  String? _manualValidationError;
  bool _hasError = false;
  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _nfcService = context.read<NfcService>();
    if (kIsWeb) {
      _mode = _ScanSheetMode.keyInId;
      _hardwareState = NfcHardwareState.unsupported;
      _hasError = true;
      _statusLine = 'WEB BROWSER // USE KEY IN ID OR ?ASSET= LINK';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _manualIdFocusNode.requestFocus();
        }
      });
    } else {
      _startNfcListener();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        !kIsWeb &&
        _mode == _ScanSheetMode.scanNfc &&
        !_isNavigating) {
      _startNfcListener();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _manualIdController.dispose();
    _manualIdFocusNode.dispose();
    _nfcService.stopSession();
    super.dispose();
  }

  Future<void> _startNfcListener() async {
    final availability = await _nfcService.checkAvailability();
    if (!mounted) return;

    setState(() {
      _hardwareState = availability;
      _hasError = availability != NfcHardwareState.enabled;
      _unregisteredAssetId = null;
      _statusLine = switch (availability) {
        NfcHardwareState.enabled =>
          'LISTENING // HOLD TAG NEAR BACK CENTER ANTENNA',
        NfcHardwareState.disabled =>
          'NFC_DISABLED // ENABLE NFC RADIO IN SETTINGS',
        NfcHardwareState.unsupported =>
          'NO_NFC_HARDWARE // USE KEY IN ID OR SIMULATED READ',
      };
    });

    if (availability != NfcHardwareState.enabled) {
      await _nfcService.stopSession();
      return;
    }

    await _nfcService.startReadSession(
      onStatusUpdate: (status) {
        if (!mounted) return;
        setState(() {
          _statusLine = status;
          _hasError = false;
        });
      },
      onAssetIdRead: (assetId) {
        if (!mounted) return;
        _handleResolvedAssetId(assetId);
      },
      onError: (message) {
        if (!mounted) return;
        setState(() {
          _hasError = true;
          _statusLine = message;
        });
      },
    );
  }

  Future<void> _handleResolvedAssetId(String rawAssetId) async {
    if (_isNavigating || !mounted) return;
    final provider = context.read<EquipmentProvider>();
    final match = provider.findByAssetId(rawAssetId);
    final normalizedId = Equipment.normalizeAssetId(rawAssetId);

    if (match != null) {
      _isNavigating = true;
      _nfcService.stopSession();
      final navigator = Navigator.of(context);
      navigator.pop();
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => EquipmentDetailsScreen(assetId: match.assetId),
        ),
      );
      return;
    }

    setState(() {
      _hasError = true;
      _unregisteredAssetId = normalizedId;
      _statusLine = 'TAG "$normalizedId" NOT FOUND IN REGISTRY';
    });
  }

  void _simulateTagRead(String assetId) {
    HapticFeedback.heavyImpact().ignore();
    _handleResolvedAssetId(assetId);
  }

  void _switchMode(_ScanSheetMode nextMode) {
    if (_mode == nextMode) return;
    setState(() {
      _mode = nextMode;
      _unregisteredAssetId = null;
      _manualValidationError = null;
    });

    if (nextMode == _ScanSheetMode.keyInId) {
      _nfcService.stopSession();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _manualIdFocusNode.requestFocus();
        }
      });
    } else {
      _manualIdFocusNode.unfocus();
      _startNfcListener();
    }
  }

  void _submitManualLookup() {
    final normalized = Equipment.normalizeAssetId(_manualIdController.text);
    if (normalized.isEmpty) {
      setState(() {
        _manualValidationError = 'Enter an Asset ID to look up (e.g., PC-01).';
        _unregisteredAssetId = null;
      });
      return;
    }

    setState(() => _manualValidationError = null);
    _handleResolvedAssetId(normalized);
  }

  void _openAddNewAsset([String? explicitId]) {
    final normalized = Equipment.normalizeAssetId(
      explicitId ?? _manualIdController.text,
    );
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => AddEditEquipmentScreen(
          prefilledAssetId: normalized.isNotEmpty ? normalized : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isFirebaseConfigured = context.select<AuthProvider, bool>(
      (p) => p.firebaseConfigured,
    );
    final canManageEquipment = context.select<AuthProvider, bool>(
      (p) => p.canManageEquipment,
    );
    final showDiagnosticEmulator =
        !kReleaseMode &&
        !isFirebaseConfigured &&
        _hardwareState != null &&
        _hardwareState != NfcHardwareState.enabled;
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(20, 14, 20, 24 + viewInsetsBottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.hairlineBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: palette.accentSoftFill,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'NFC NDEF',
                      style: AppTypography.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: palette.accentOrangeText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Scan or Lookup Asset',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.heading(
                        fontSize: 18,
                        color: palette.primaryText,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                    icon: Icon(Icons.close, color: palette.primaryText),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _SheetModeToggle(
                selectedMode: _mode,
                onSelect: _switchMode,
              ),
              const SizedBox(height: 20),
              if (_mode == _ScanSheetMode.scanNfc) ...[
                Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: _hasError
                          ? palette.brokenFill
                          : palette.accentSoftFill,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: (_hasError
                                ? palette.brokenText
                                : palette.accentOrange)
                            .withValues(alpha: 0.28),
                        width: AppDimensions.borderWidth,
                      ),
                    ),
                    child: Icon(
                      Icons.nfc_sharp,
                      size: 30,
                      color: _hasError
                          ? palette.brokenText
                          : palette.accentOrangeText,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Hold equipment tag flat against the back center of your phone',
                  textAlign: TextAlign.center,
                  style: AppTypography.heading(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: palette.primaryText,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _hasError
                        ? palette.needsServiceFill
                        : palette.subtleSurface,
                    borderRadius: AppDimensions.borderRadius,
                    border: Border.all(
                      color: _hasError
                          ? palette.needsServiceText.withValues(alpha: 0.3)
                          : palette.hairlineBorder,
                      width: AppDimensions.borderWidth,
                    ),
                  ),
                  child: Text(
                    _statusLine,
                    textAlign: TextAlign.center,
                    style: AppTypography.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: _hasError
                          ? palette.needsServiceText
                          : palette.primaryBrandText,
                    ),
                  ),
                ),
                if (_hardwareState == NfcHardwareState.disabled) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _nfcService.openNfcSettings,
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Open NFC Settings'),
                  ),
                ] else if (_hasError &&
                    _hardwareState == NfcHardwareState.enabled) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.center,
                    child: TextButton.icon(
                      onPressed: _startNfcListener,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry NFC Scan'),
                    ),
                  ),
                ],
                if (_unregisteredAssetId != null && canManageEquipment) ...[
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () => _openAddNewAsset(_unregisteredAssetId),
                    icon: const Icon(Icons.add_box_outlined),
                    label: Text('Register Asset $_unregisteredAssetId'),
                  ),
                ],
                if (showDiagnosticEmulator) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.subtleSurface,
                      borderRadius: AppDimensions.borderRadius,
                      border: Border.all(
                        color: palette.hairlineBorder,
                        width: AppDimensions.borderWidth,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'LAB BENCH EMULATOR // SIMULATE NDEF READ',
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: palette.secondaryText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: ['PC-01', 'HV-04', 'SC-03'].map((id) {
                            return Material(
                              color: palette.cardSurface,
                              borderRadius: BorderRadius.circular(8),
                              child: InkWell(
                                onTap: () => _simulateTagRead(id),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: AppDimensions.minIconTarget,
                                    minWidth: 68,
                                  ),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: palette.hairlineBorder,
                                      width: AppDimensions.borderWidth,
                                    ),
                                  ),
                                  child: Text(
                                    id,
                                    style: AppTypography.mono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: palette.primaryBrandText,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ],
              ] else ...[
                Text(
                  'MANUAL ASSET ID LOOKUP',
                  style: AppTypography.sectionHeader(
                    color: palette.secondaryText,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _manualIdController,
                  focusNode: _manualIdFocusNode,
                  textInputAction: TextInputAction.search,
                  inputFormatters: [UpperCaseTextFormatter()],
                  onChanged: (_) {
                    if (_manualValidationError != null ||
                        _unregisteredAssetId != null) {
                      setState(() {
                        _manualValidationError = null;
                        _unregisteredAssetId = null;
                      });
                    }
                  },
                  onSubmitted: (_) => _submitManualLookup(),
                  style: AppTypography.mono(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: palette.primaryText,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Asset ID',
                    hintText: 'Enter Asset ID (e.g., PC-01)',
                    errorText: _manualValidationError,
                    prefixIcon: Icon(
                      Icons.tag,
                      color: palette.accentOrange,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _submitManualLookup,
                  icon: const Icon(Icons.search),
                  label: const Text('Look Up Asset'),
                ),
                if (_unregisteredAssetId != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: palette.needsServiceFill,
                      borderRadius: AppDimensions.borderRadius,
                      border: Border.all(
                        color: palette.needsServiceText.withValues(alpha: 0.3),
                        width: AppDimensions.borderWidth,
                      ),
                    ),
                    child: Text(
                      'ASSET "$_unregisteredAssetId" NOT FOUND IN REGISTRY',
                      textAlign: TextAlign.center,
                      style: AppTypography.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: palette.needsServiceText,
                      ),
                    ),
                  ),
                ],
              ],
              if (canManageEquipment) ...[
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => _openAddNewAsset(),
                  icon: Icon(
                    Icons.add_box_outlined,
                    color: palette.accentOrange,
                  ),
                  label: Text(
                    _unregisteredAssetId != null
                        ? 'Register Asset $_unregisteredAssetId'
                        : 'Add New Asset',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetModeToggle extends StatelessWidget {
  const _SheetModeToggle({
    required this.selectedMode,
    required this.onSelect,
  });

  final _ScanSheetMode selectedMode;
  final ValueChanged<_ScanSheetMode> onSelect;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.all(3),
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
          Expanded(
            child: _SegmentButton(
              icon: Icons.nfc_sharp,
              label: 'Scan NFC',
              selected: selectedMode == _ScanSheetMode.scanNfc,
              onTap: () => onSelect(_ScanSheetMode.scanNfc),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _SegmentButton(
              icon: Icons.keyboard_alt_outlined,
              label: 'Key In ID',
              selected: selectedMode == _ScanSheetMode.keyInId,
              onTap: () => onSelect(_ScanSheetMode.keyInId),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      button: true,
      selected: selected,
      child: Material(
        color: selected ? palette.cardSurface : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppDimensions.minIconTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: selected
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: palette.hairlineBorder,
                      width: AppDimensions.borderWidth,
                    ),
                  )
                : null,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? palette.primaryBrandText
                      : palette.secondaryText,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.label(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? palette.primaryText
                          : palette.secondaryText,
                    ),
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
