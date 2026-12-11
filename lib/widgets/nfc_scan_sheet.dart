import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/providers/equipment_provider.dart';
import 'package:assetkeyapp/screens/add_edit_equipment_screen.dart';
import 'package:assetkeyapp/screens/equipment_details_screen.dart';
import 'package:assetkeyapp/services/nfc_service.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

/// Screen 06: Modal NFC scan sheet starting an NDEF listener immediately on open.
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

  NfcHardwareState? _hardwareState;
  String _statusLine = 'INITIALIZING NFC RADIO...';
  String? _unregisteredAssetId;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _nfcService = context.read<NfcService>();
    _startNfcListener();
  }

  @override
  void dispose() {
    _pulseController.dispose();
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
          'NO_NFC_HARDWARE // USE MANUAL OR SIMULATED READ',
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
    final normalizedId = rawAssetId.trim().toUpperCase();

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

  void _enterIdManually() {
    final equipmentProvider = context.read<EquipmentProvider>();
    Navigator.of(context).pop();
    equipmentProvider.switchToDirectoryAndFocusSearch();
  }

  @override
  Widget build(BuildContext context) {
    final showDiagnosticEmulator =
        _hardwareState != null && _hardwareState != NfcHardwareState.enabled;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.calibrationOrange,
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
                  'Contactless Tag Lookup',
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
          const SizedBox(height: 20),
          Center(
            child: SizedBox(
              width: 164,
              height: 164,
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
                    width: 68,
                    height: 68,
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
                      size: 34,
                      color: AppColors.primarySlate,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
              onPressed: () {
                final id = _unregisteredAssetId!;
                final navigator = Navigator.of(context);
                navigator.pop();
                navigator.push(
                  MaterialPageRoute<void>(
                    builder: (_) => AddEditEquipmentScreen(prefilledAssetId: id),
                  ),
                );
              },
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
                      return InkWell(
                        onTap: () => _simulateTagRead(id),
                        borderRadius: AppDimensions.borderRadius,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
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
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _enterIdManually,
            icon: const Icon(Icons.keyboard_alt_outlined),
            label: const Text('Enter ID Manually'),
          ),
        ],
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
    const minRadius = 36.0;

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
