import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/screens/login_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/utils/apk_download.dart';

/// Screen 10: Technician Profile, Data Sync Mode, and SDG 9 Infrastructure Alignment.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _handleSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            'Sign Out?',
            style: AppTypography.heading(fontSize: 18),
          ),
          content: Text(
            'You will need to sign in again to access facility inspection logs.',
            style: AppTypography.body(
              fontSize: 14,
              color: AppColors.secondaryText,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.brokenText,
              ),
              child: const Text('Sign Out'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;

    final authProvider = context.read<AuthProvider>();
    await authProvider.signOut();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;

    return Scaffold(
      backgroundColor: AppColors.appBackground,
      appBar: AppBar(
        title: const Text('Technician Profile'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.cardSurface,
              borderRadius: AppDimensions.borderRadius,
              border: Border.all(
                color: AppColors.hairlineBorder,
                width: AppDimensions.borderWidth,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.subtleSurface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          user?.staffId ?? 'TECH-000',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.mono(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primarySlate,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.workingFill,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppColors.workingText.withValues(
                              alpha: 0.25,
                            ),
                            width: AppDimensions.borderWidth,
                          ),
                        ),
                        child: Text(
                          (user?.role ?? 'technician').toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.workingText,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  user?.fullName ?? 'Facility Technician',
                  style: AppTypography.heading(fontSize: 20),
                ),
                const SizedBox(height: 4),
                Text(
                  user?.email ?? 'unassigned@facility.local',
                  style: AppTypography.mono(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.secondaryText,
                  ),
                ),
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        auth.isLocalFallbackMode
                            ? 'DATA MODE: LOCAL SEEDED FALLBACK'
                            : 'DATA MODE: CLOUD FIRESTORE (LIVE SYNC ACTIVE)',
                        style: AppTypography.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: auth.isLocalFallbackMode
                              ? AppColors.secondaryText
                              : AppColors.workingText,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.cardSurface,
              borderRadius: AppDimensions.borderRadius,
              border: Border.all(
                color: AppColors.hairlineBorder,
                width: AppDimensions.borderWidth,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accentSoftFill,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'UN SDG 9',
                        style: AppTypography.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.calibrationOrangeFill,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'SDG 9 Infrastructure Alignment',
                        style: AppTypography.heading(fontSize: 17),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const _SdgTargetBlock(
                  targetCode: 'TARGET 9.1',
                  title: 'Resilient Campus Facilities',
                  description:
                      'Rapid NFC/HID fault isolation and real-time status telemetry keep laboratory test benches, fume hoods, and HVAC systems reliable and safe.',
                ),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 12),
                const _SdgTargetBlock(
                  targetCode: 'TARGET 9.4',
                  title: 'Preventive Upkeep & Paperless Logs',
                  description:
                      'Offline-capable digital inspection logbooks eliminate paper clipboards, enforce preventive calibration notes, and extend asset service lifecycles.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (kIsWeb) ...[
            OutlinedButton.icon(
              onPressed: downloadAndroidApk,
              icon: const Icon(
                Icons.android_outlined,
                color: AppColors.calibrationOrangeFill,
              ),
              label: const Text('Download Android NFC App (.apk)'),
            ),
            const SizedBox(height: 12),
          ],
          OutlinedButton.icon(
            onPressed: auth.isLoading ? null : () => _handleSignOut(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.brokenText,
              side: BorderSide(
                color: AppColors.brokenText.withValues(alpha: 0.35),
                width: AppDimensions.borderWidth,
              ),
            ),
            icon: const Icon(Icons.logout),
            label: const Text('Sign Out'),
          ),
        ],
          ),
        ),
      ),
    );
  }
}

class _SdgTargetBlock extends StatelessWidget {
  const _SdgTargetBlock({
    required this.targetCode,
    required this.title,
    required this.description,
  });

  final String targetCode;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$targetCode · $title',
          style: AppTypography.label(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.primarySlate,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          description,
          style: AppTypography.body(
            fontSize: 13,
            color: AppColors.secondaryText,
          ),
        ),
      ],
    );
  }
}
