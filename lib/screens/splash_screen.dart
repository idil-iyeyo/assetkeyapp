import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/models/app_user.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/screens/login_screen.dart';
import 'package:assetkeyapp/screens/main_shell_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

/// Screen 01: Industrial Splash Screen with custom geometric Key + NFC logo and auth check.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  StreamSubscription<AppUser?>? _authSub;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _resolveInitialRoute();
  }

  Future<void> _resolveInitialRoute() async {
    final authProvider = context.read<AuthProvider>();
    final completer = Completer<AppUser?>();

    _authSub = authProvider.authStateChanges().listen(
      (user) {
        if (!completer.isCompleted) {
          completer.complete(user);
        }
      },
      onError: (_) {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      },
    );

    final results = await Future.wait<Object?>([
      completer.future,
      Future<void>.delayed(const Duration(milliseconds: 350)),
    ]);

    if (!mounted || _navigated) return;
    _navigated = true;
    unawaited(_authSub?.cancel());

    final signedInUser = results.first as AppUser?;
    final destination = signedInUser != null
        ? const MainShellScreen()
        : const LoginScreen();

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => destination),
    );
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.appBackground,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Spacer(),
                        const SizedBox(height: 24),
                        Center(
                          child: Container(
                            width: 108,
                            height: 108,
                            decoration: BoxDecoration(
                              color: AppColors.cardSurface,
                              borderRadius: AppDimensions.borderRadius,
                              border: Border.all(
                                color: AppColors.primarySlate,
                                width: 2,
                              ),
                            ),
                            child: const CustomPaint(
                              painter: _AssetKeyLogoPainter(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'ASSETKEY',
                          textAlign: TextAlign.center,
                          style: AppTypography.heading(
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primarySlate,
                            letterSpacing: 2.2,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'FACILITY EQUIPMENT & MAINTENANCE TRACKER',
                          textAlign: TextAlign.center,
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.secondaryText,
                            letterSpacing: 0.9,
                          ),
                        ),
                        const SizedBox(height: 36),
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            borderRadius: AppDimensions.borderRadius,
                            border: Border.all(
                              color: AppColors.hairlineBorder,
                              width: AppDimensions.borderWidth,
                            ),
                          ),
                          child: const LinearProgressIndicator(
                            minHeight: 6,
                            backgroundColor: AppColors.appBackground,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              AppColors.calibrationOrange,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'SYS_BOOT // VERIFYING AUTHENTICATION SESSION',
                          textAlign: TextAlign.center,
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: AppColors.secondaryText,
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Spacer(),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 20),
                          child: Text(
                            'UN SDG 9 · TARGETS 9.1 & 9.4 COMPLIANT LOGBOOK',
                            textAlign: TextAlign.center,
                            style: AppTypography.mono(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.secondaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Geometric machined key + 3 concentric NFC wave arcs drawn with crisp vector strokes.
class _AssetKeyLogoPainter extends CustomPainter {
  const _AssetKeyLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final slateStroke = Paint()
      ..color = AppColors.primarySlate
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.miter;

    final orangeStroke = Paint()
      ..color = AppColors.calibrationOrange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.butt;

    // Octagonal / squared key bow on left
    final bowRect = Rect.fromLTWH(
      size.width * 0.16,
      size.height * 0.36,
      size.width * 0.24,
      size.height * 0.28,
    );
    canvas.drawRect(bowRect, slateStroke);

    // Keyhole inner cutout
    final innerRect = Rect.fromLTWH(
      size.width * 0.23,
      size.height * 0.45,
      size.width * 0.10,
      size.height * 0.10,
    );
    canvas.drawRect(innerRect, slateStroke);

    // Horizontal key shaft + bitting teeth
    final shaftY = size.height * 0.50;
    final shaftStartX = size.width * 0.40;
    final shaftEndX = size.width * 0.72;
    canvas.drawLine(
      Offset(shaftStartX, shaftY),
      Offset(shaftEndX, shaftY),
      slateStroke,
    );
    canvas.drawLine(
      Offset(size.width * 0.56, shaftY),
      Offset(size.width * 0.56, size.height * 0.61),
      slateStroke,
    );
    canvas.drawLine(
      Offset(size.width * 0.67, shaftY),
      Offset(size.width * 0.67, size.height * 0.63),
      slateStroke,
    );

    // 3 sharp NFC wave arcs radiating from the key tip
    final waveOrigin = Offset(size.width * 0.62, size.height * 0.36);
    for (var i = 0; i < 3; i++) {
      final radius = 10.0 + (i * 8.0);
      canvas.drawArc(
        Rect.fromCircle(center: waveOrigin, radius: radius),
        -math.pi / 3,
        math.pi * 0.58,
        false,
        orangeStroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
