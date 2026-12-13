import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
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
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.cardSurface,
      builder: (_) => const NfcScanSheet(),
    );
  }

  @override
  State<NfcScanSheet> createState() => _NfcScanSheetState();
}

class _NfcScanSheetState extends State<NfcScanSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final NfcService _nfcService;
  final TextEditingController _manualIdController = TextEditingController();
  final FocusNode _manualIdFocusNode = FocusNode();

  _ScanSheetMode _mode = _ScanSheetMode.scanNfc;
  NfcHardwareState? _hardwareState;
  String _statusLine = 'INITIALIZING NFC RADIO...';
  String? _unregisteredAssetId;
  String? _manualValidationError;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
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
      _pulseController.repeat();
      _startNfcListener();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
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
        NfcHardwareState.enabled => 'LISTENING // NTAG213 NDEF READER READY',
        NfcHardwareState.disabled =>
          'NFC_DISABLED // ENABLE NFC RADIO IN SETTINGS',
        NfcHardwareState.unsupported =>
          'NO_NFC_HARDWARE // USE KEY IN ID OR SIMULATED READ',
      };
    });

    if (availability != NfcHardwareState.enabled) return;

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
    final provider = context.read<EquipmentProvider>();
    final match = provider.findByAssetId(rawAssetId);
    final normalizedId = Equipment.normalizeAssetId(rawAssetId);

    if (match != null) {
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
      _pulseController.stop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _manualIdFocusNode.requestFocus();
        }
      });
    } else {
      _manualIdFocusNode.unfocus();
      _pulseController.repeat();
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
    final isFirebaseConfigured = context.select<AuthProvider, bool>(
      (p) => p.firebaseConfigured,
    );
    final showDiagnosticEmulator =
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
                    color: AppColors.hairlineBorder,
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
                      color: AppColors.calibrationOrangeFill,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'NFC NDEF',
                      style: AppTypography.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.cardSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Scan or Lookup Asset',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.heading(fontSize: 18),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                    icon: const Icon(Icons.close, color: AppColors.primarySlate),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _SheetModeToggle(
                selectedMode: _mode,
                onSelect: _switchMode,
              ),
              const SizedBox(height: 18),
              if (_mode == _ScanSheetMode.scanNfc) ...[
                Center(
                  child: SizedBox(
                    width: 152,
                    height: 152,
                    child: AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, child) {
                        return CustomPaint(
                          painter: _ConcentricPulsePainter(
                            progress: _pulseController.value,
                            ringColor: _hasError
                                ? AppColors.brokenText
                                : AppColors.calibrationOrange,
                          ),
                          child: child,
                        );
                      },
                      child: Center(
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.primarySlate,
                              width: 2,
                            ),
                          ),
                          child: const Icon(
                            Icons.nfc_sharp,
                            size: 32,
                            color: AppColors.primarySlate,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Hold device near equipment NTAG213 tag',
                  textAlign: TextAlign.center,
                  style: AppTypography.heading(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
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
                        ? AppColors.needsServiceFill
                        : AppColors.appBackground,
                    borderRadius: AppDimensions.borderRadius,
                    border: Border.all(
                      color: _hasError
                          ? AppColors.needsServiceText
                          : AppColors.hairlineBorder,
                      width: AppDimensions.borderWidth,
                    ),
                  ),
                  child: Text(
                    _statusLine,
                    textAlign: TextAlign.center,
                    style: AppTypography.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _hasError
                          ? AppColors.needsServiceText
                          : AppColors.primarySlate,
                    ),
                  ),
                ),
                if (_unregisteredAssetId != null) ...[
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
                      color: AppColors.appBackground,
                      borderRadius: AppDimensions.borderRadius,
                      border: Border.all(
                        color: AppColors.hairlineBorder,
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
                            fontWeight: FontWeight.w700,
                            color: AppColors.secondaryText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: ['PC-01', 'HV-04', 'SC-03'].map((id) {
                            return Material(
                              color: AppColors.cardSurface,
                              borderRadius: AppDimensions.borderRadius,
                              child: InkWell(
                                onTap: () => _simulateTagRead(id),
                                borderRadius: AppDimensions.borderRadius,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: 44,
                                    minWidth: 68,
                                  ),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: AppDimensions.borderRadius,
                                    border: Border.all(
                                      color: AppColors.primarySlate,
                                      width: AppDimensions.borderWidth,
                                    ),
                                  ),
                                  child: Text(
                                    id,
                                    style: AppTypography.mono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primarySlate,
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
                  style: AppTypography.sectionHeader(),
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
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Asset ID',
                    hintText: 'Enter Asset ID (e.g., PC-01)',
                    errorText: _manualValidationError,
                    prefixIcon: const Icon(
                      Icons.tag,
                      color: AppColors.calibrationOrange,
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
                      color: AppColors.needsServiceFill,
                      borderRadius: AppDimensions.borderRadius,
                      border: Border.all(
                        color: AppColors.needsServiceText,
                        width: AppDimensions.borderWidth,
                      ),
                    ),
                    child: Text(
                      'ASSET "$_unregisteredAssetId" NOT FOUND IN REGISTRY',
                      textAlign: TextAlign.center,
                      style: AppTypography.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.needsServiceText,
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => _openAddNewAsset(),
                icon: const Icon(
                  Icons.add_box_outlined,
                  color: AppColors.calibrationOrange,
                ),
                label: Text(
                  _unregisteredAssetId != null
                      ? 'Register Asset $_unregisteredAssetId'
                      : 'Add New Asset',
                ),
              ),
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
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.appBackground,
        borderRadius: AppDimensions.borderRadius,
        border: Border.all(
          color: AppColors.hairlineBorder,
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
    return Material(
      color: selected ? AppColors.calibrationOrangeFill : Colors.transparent,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected
                    ? AppColors.cardSurface
                    : AppColors.secondaryText,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.label(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? AppColors.cardSurface
                        : AppColors.primaryText,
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

class _ConcentricPulsePainter extends CustomPainter {
  const _ConcentricPulsePainter({
    required this.progress,
    required this.ringColor,
  });

  final double progress;
  final Color ringColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.width / 2 - 4;
    const minRadius = 34.0;

    for (var i = 0; i < 3; i++) {
      final phase = (progress + i / 3) % 1.0;
      final radius = minRadius + (maxRadius - minRadius) * phase;
      final opacity = (1.0 - phase).clamp(0.0, 1.0);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = ringColor.withValues(alpha: opacity * 0.85);
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ConcentricPulsePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.ringColor != ringColor;
  }
}
