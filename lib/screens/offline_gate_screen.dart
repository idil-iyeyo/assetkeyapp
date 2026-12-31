import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

/// Full-screen unauthenticated offline gate shown when a signed-out device
/// has no active internet connection.
///
/// Matches the clean centered offline-phone layout using AssetKey's white
/// canvas and flat typography, and auto-redirects to Login once online.
class OfflineGateScreen extends StatefulWidget {
  const OfflineGateScreen({super.key});

  @override
  State<OfflineGateScreen> createState() => _OfflineGateScreenState();
}

class _OfflineGateScreenState extends State<OfflineGateScreen> {
  bool _checking = false;
  bool _stillOffline = false;

  Future<void> _handleRetry() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _stillOffline = false;
    });

    final online = await context.read<AuthProvider>().retryConnectivity();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _stillOffline = !online;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.appBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: SizedBox(
                      width: 180,
                      height: 180,
                      child: const CustomPaint(
                        painter: _OfflinePhoneIllustrationPainter(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Semantics(
                    header: true,
                    child: Text(
                      "You're offline",
                      textAlign: TextAlign.center,
                      style: AppTypography.heading(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryText,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Please connect to the internet\nand try again.',
                    textAlign: TextAlign.center,
                    style: AppTypography.body(
                      fontSize: 15,
                      color: AppColors.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 28),
                  ElevatedButton.icon(
                    onPressed: _checking ? null : _handleRetry,
                    icon: const Icon(Icons.refresh),
                    label: Text(_checking ? 'Checking...' : 'Try Again'),
                  ),
                  if (_stillOffline) ...[
                    const SizedBox(height: 14),
                    Semantics(
                      container: true,
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.subtleSurface,
                          borderRadius: AppDimensions.borderRadius,
                          border: Border.all(
                            color: AppColors.hairlineBorder,
                            width: AppDimensions.borderWidth,
                          ),
                        ),
                        child: Text(
                          'Still offline — check Wi-Fi or mobile data.',
                          textAlign: TextAlign.center,
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.secondaryText,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    'ASSETKEY · SIGN-IN REQUIRES CONNECTIVITY',
                    textAlign: TextAlign.center,
                    style: AppTypography.mono(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: AppColors.secondaryText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Crisp vector illustration of a smartphone displaying a crossed-out Wi-Fi
/// signal over a soft warm organic backdrop in AssetKey's palette.
class _OfflinePhoneIllustrationPainter extends CustomPainter {
  const _OfflinePhoneIllustrationPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft organic blob backdrop
    final blobPaint = Paint()
      ..color = AppColors.accentSoftFill
      ..style = PaintingStyle.fill;
    final blobPath = Path()
      ..moveTo(w * 0.24, h * 0.24)
      ..cubicTo(w * 0.42, h * 0.08, w * 0.80, h * 0.12, w * 0.84, h * 0.36)
      ..cubicTo(w * 0.89, h * 0.62, w * 0.72, h * 0.86, w * 0.44, h * 0.85)
      ..cubicTo(w * 0.18, h * 0.84, w * 0.10, h * 0.60, w * 0.16, h * 0.38)
      ..cubicTo(w * 0.19, h * 0.30, w * 0.20, h * 0.28, w * 0.24, h * 0.24)
      ..close();
    canvas.drawPath(blobPath, blobPaint);

    // Subtle decorative sparkles / dots
    final dotOrange = Paint()..color = AppColors.calibrationOrange;
    final dotSlate = Paint()
      ..color = AppColors.primarySlate.withValues(alpha: 0.45);
    canvas.drawCircle(Offset(w * 0.20, h * 0.46), 2.5, dotOrange);
    canvas.drawCircle(Offset(w * 0.23, h * 0.40), 1.6, dotSlate);
    canvas.drawCircle(Offset(w * 0.79, h * 0.34), 2.6, dotOrange);
    canvas.drawCircle(Offset(w * 0.82, h * 0.42), 1.8, dotSlate);

    final plusPaint = Paint()
      ..color = AppColors.calibrationOrange.withValues(alpha: 0.85)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final plusCenter = Offset(w * 0.75, h * 0.26);
    canvas.drawLine(
      Offset(plusCenter.dx - 5, plusCenter.dy),
      Offset(plusCenter.dx + 5, plusCenter.dy),
      plusPaint,
    );
    canvas.drawLine(
      Offset(plusCenter.dx, plusCenter.dy - 5),
      Offset(plusCenter.dx, plusCenter.dy + 5),
      plusPaint,
    );

    // Smartphone body
    final phoneRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.53),
        width: w * 0.38,
        height: h * 0.58,
      ),
      const Radius.circular(14),
    );
    final phoneFill = Paint()..color = AppColors.cardSurface;
    final phoneBorder = Paint()
      ..color = AppColors.primarySlate
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;
    canvas.drawRRect(phoneRect, phoneFill);
    canvas.drawRRect(phoneRect, phoneBorder);

    // Inner screen
    final screenRect = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        phoneRect.left + 7,
        phoneRect.top + 11,
        phoneRect.right - 7,
        phoneRect.bottom - 18,
      ),
      const Radius.circular(5),
    );
    final screenFill = Paint()..color = AppColors.subtleSurface;
    final screenBorder = Paint()
      ..color = AppColors.primarySlate.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawRRect(screenRect, screenFill);
    canvas.drawRRect(screenRect, screenBorder);

    // Home button ring
    canvas.drawCircle(
      Offset(phoneRect.center.dx, phoneRect.bottom - 9.5),
      4.2,
      Paint()
        ..color = AppColors.primarySlate
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Wi-Fi arcs centered inside the screen
    final wifiOrigin = Offset(screenRect.center.dx, screenRect.center.dy + 13);
    final arcPaint = Paint()
      ..color = AppColors.calibrationOrange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 3; i++) {
      final radius = 10.0 + (i * 8.5);
      canvas.drawArc(
        Rect.fromCircle(center: wifiOrigin, radius: radius),
        -math.pi * 0.78,
        math.pi * 0.56,
        false,
        arcPaint,
      );
    }
    canvas.drawCircle(wifiOrigin, 3.0, dotOrange);

    // Crossed "X" badge overlapping upper-right of the Wi-Fi icon
    final xCenter = Offset(screenRect.center.dx + 12, screenRect.center.dy - 9);
    final xHalo = Paint()
      ..color = AppColors.cardSurface
      ..strokeWidth = 7.5
      ..strokeCap = StrokeCap.round;
    final xStroke = Paint()
      ..color = AppColors.brokenText
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    const r = 8.0;
    final p1 = Offset(xCenter.dx - r, xCenter.dy - r);
    final p2 = Offset(xCenter.dx + r, xCenter.dy + r);
    final p3 = Offset(xCenter.dx + r, xCenter.dy - r);
    final p4 = Offset(xCenter.dx - r, xCenter.dy + r);

    canvas.drawLine(p1, p2, xHalo);
    canvas.drawLine(p3, p4, xHalo);
    canvas.drawLine(p1, p2, xStroke);
    canvas.drawLine(p3, p4, xStroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
