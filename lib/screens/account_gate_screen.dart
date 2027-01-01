// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #2, #9.
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/widgets/theme_mode_selector.dart';

/// 2-Stage Verified-Worker Gate Screen displaying:
/// - Stage 1: Mandatory Email Verification (`emailUnverified`)
/// - Stage 2: Waiting for Admin Approval (`pendingApproval`)
/// - Terminal states: `rejected` and `suspended` (with optional admin reason)
class AccountGateScreen extends StatelessWidget {
  const AccountGateScreen({super.key});

  Future<void> _handleCheckVerified(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final verified = await auth.checkEmailVerification();
    if (!context.mounted || !verified) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('EMAIL VERIFIED // SUBMITTED TO ADMIN APPROVAL QUEUE'),
      ),
    );
  }

  Future<void> _handleResend(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final ok = await auth.resendVerificationEmail();
    if (!context.mounted || !ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          auth.allowSandboxUi
              ? 'SANDBOX // Verification email step is simulated locally.'
              : 'Verification link sent to ${auth.currentUser?.email ?? 'your email'}.',
        ),
      ),
    );
  }

  Future<void> _handleSandboxVerify(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final ok = await auth.simulateSandboxEmailVerification();
    if (!context.mounted || !ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'SANDBOX // Email marked verified. Awaiting Admin approval.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = context.watch<AuthProvider>();
    final gate = auth.gateState;
    final user = auth.currentUser;
    final member = auth.currentMembership;

    final (
      String statusBadge,
      Color badgeFill,
      Color badgeText,
      String title,
      String subtitle,
      IconData icon,
    ) = switch (gate) {
      AuthGateState.emailUnverified => (
        'STAGE 1 OF 2 · EMAIL REQUIRED',
        palette.needsServiceFill,
        palette.needsServiceText,
        'Verify Your Email Address',
        'Open the verification link sent to your email before your account can enter the Admin approval queue.',
        Icons.mark_email_unread_outlined,
      ),
      AuthGateState.pendingApproval => (
        'STAGE 2 OF 2 · ADMIN REVIEW',
        palette.accentSoftFill,
        palette.accentOrangeText,
        'Awaiting Admin Approval',
        'Your email is verified. An organization administrator must approve your account before facility data unlocks.',
        Icons.hourglass_top_rounded,
      ),
      AuthGateState.rejected => (
        'ACCESS DENIED',
        palette.brokenFill,
        palette.brokenText,
        'Registration Not Approved',
        'An administrator declined this access request. Contact your facility supervisor if you believe this is an error.',
        Icons.block_outlined,
      ),
      _ => (
        'ACCESS SUSPENDED',
        palette.brokenFill,
        palette.brokenText,
        'Account Access Revoked',
        'Your access to facility logs has been suspended by an administrator. Contact your supervisor for assistance.',
        Icons.gpp_bad_outlined,
      ),
    };

    return Scaffold(
      backgroundColor: palette.appBackground,
      appBar: AppBar(
        title: const Text('Account Verification'),
        automaticallyImplyLeading: false,
        actions: const [ThemeModeIconButton()],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: palette.cardSurface,
                      borderRadius: AppDimensions.borderRadius,
                      border: Border.all(
                        color: badgeText.withValues(alpha: 0.3),
                        width: AppDimensions.borderWidth,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: badgeFill,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(icon, color: badgeText, size: 24),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeFill,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  statusBadge,
                                  style: AppTypography.mono(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: badgeText,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: AppTypography.heading(
                              fontSize: 22,
                              color: palette.primaryText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          subtitle,
                          style: AppTypography.body(
                            color: palette.secondaryText,
                          ),
                        ),
                        if (member?.statusReason != null &&
                            member!.statusReason!.trim().isNotEmpty &&
                            (gate == AuthGateState.rejected ||
                                gate == AuthGateState.suspended)) ...[
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: palette.brokenFill,
                              borderRadius: AppDimensions.borderRadius,
                              border: Border.all(
                                color: palette.brokenText.withValues(
                                  alpha: 0.25,
                                ),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'ADMIN REASON',
                                  style: AppTypography.mono(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: palette.brokenText,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  member.statusReason!,
                                  style: AppTypography.body(
                                    fontSize: 13,
                                    color: palette.brokenText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(16),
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
                        Semantics(
                          header: true,
                          child: Text(
                            'SECURITY CHECKLIST',
                            style: AppTypography.sectionHeader(
                              color: palette.secondaryText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _ChecklistRow(
                          step: '1',
                          title: 'Email Ownership Verification',
                          subtitle: user?.email ?? 'Registered email',
                          completed: auth.isEmailVerified,
                          active: gate == AuthGateState.emailUnverified,
                        ),
                        const SizedBox(height: 10),
                        _ChecklistRow(
                          step: '2',
                          title: 'Administrator Approval',
                          subtitle:
                              '${AppConfig.defaultOrgName} (${auth.activeOrgId})',
                          completed: gate == AuthGateState.approved,
                          active: gate == AuthGateState.pendingApproval,
                          failed:
                              gate == AuthGateState.rejected ||
                              gate == AuthGateState.suspended,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.cardSurface,
                      borderRadius: AppDimensions.borderRadius,
                      border: Border.all(
                        color: palette.hairlineBorder,
                        width: AppDimensions.borderWidth,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'SUBMITTED PROFILE',
                            style: AppTypography.sectionHeader(
                              color: palette.secondaryText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _InfoLine(
                          label: 'FULL NAME',
                          value: user?.fullName ?? 'Facility Worker',
                        ),
                        const SizedBox(height: 6),
                        _InfoLine(
                          label: 'STAFF ID',
                          value: user?.staffId ?? 'PENDING',
                          mono: true,
                        ),
                        const SizedBox(height: 6),
                        _InfoLine(
                          label: 'ORGANIZATION',
                          value: auth.activeOrgId,
                          mono: true,
                        ),
                      ],
                    ),
                  ),
                  if (auth.errorMessage != null) ...[
                    const SizedBox(height: 14),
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
                          ),
                        ),
                        child: Text(
                          auth.errorMessage!,
                          style: AppTypography.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: palette.brokenText,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (gate == AuthGateState.emailUnverified) ...[
                    ElevatedButton.icon(
                      onPressed: auth.isLoading
                          ? null
                          : () => _handleCheckVerified(context),
                      icon: const Icon(Icons.verified_outlined),
                      label: const Text("I've Verified My Email"),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: auth.isLoading
                          ? null
                          : () => _handleResend(context),
                      icon: const Icon(Icons.send_outlined),
                      label: const Text('Resend Verification Email'),
                    ),
                    if (auth.allowSandboxUi) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: auth.isLoading
                            ? null
                            : () => _handleSandboxVerify(context),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: palette.accentOrangeText,
                          side: BorderSide(
                            color: palette.accentOrange.withValues(alpha: 0.45),
                          ),
                        ),
                        icon: const Icon(Icons.science_outlined),
                        label: const Text('Verify Email (Sandbox)'),
                      ),
                    ],
                    const SizedBox(height: 10),
                  ],
                  if (gate == AuthGateState.pendingApproval) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: palette.workingFill,
                        borderRadius: AppDimensions.borderRadius,
                        border: Border.all(
                          color: palette.workingText.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.sync,
                            size: 16,
                            color: palette.workingText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'LIVE STATUS: This screen unlocks automatically once an Admin approves your account.',
                              style: AppTypography.body(
                                fontSize: 12,
                                color: palette.workingText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  OutlinedButton.icon(
                    onPressed: auth.isLoading ? null : () => auth.signOut(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.brokenText,
                      side: BorderSide(
                        color: palette.brokenText.withValues(alpha: 0.35),
                      ),
                    ),
                    icon: const Icon(Icons.logout),
                    label: const Text('Sign Out'),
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

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({
    required this.step,
    required this.title,
    required this.subtitle,
    required this.completed,
    required this.active,
    this.failed = false,
  });

  final String step;
  final String title;
  final String subtitle;
  final bool completed;
  final bool active;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final (Color bg, Color fg, String stateLabel) = failed
        ? (palette.brokenFill, palette.brokenText, 'Failed')
        : completed
        ? (palette.workingFill, palette.workingText, 'Completed')
        : active
        ? (
            palette.accentSoftFill,
            palette.accentOrangeText,
            'Current step',
          )
        : (palette.cardSurface, palette.secondaryText, 'Pending');

    return MergeSemantics(
      child: Semantics(
        label: 'Step $step of 2: $title. $stateLabel. $subtitle',
        child: ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: fg.withValues(alpha: 0.35)),
                ),
                alignment: Alignment.center,
                child: completed
                    ? Icon(Icons.check, size: 16, color: fg)
                    : failed
                    ? Icon(Icons.close, size: 16, color: fg)
                    : Text(
                        step,
                        style: AppTypography.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.label(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: failed
                            ? palette.brokenText
                            : palette.primaryText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTypography.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: palette.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.label,
    required this.value,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final stackVertically = MediaQuery.textScalerOf(context).scale(1.0) >= 1.3;
    final labelWidget = Text(
      label,
      style: AppTypography.mono(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: palette.secondaryText,
      ),
    );
    final valueWidget = Text(
      value,
      style: mono
          ? AppTypography.mono(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.primaryText,
            )
          : AppTypography.label(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.primaryText,
            ),
    );

    if (stackVertically) {
      return MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [labelWidget, const SizedBox(height: 2), valueWidget],
        ),
      );
    }

    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 116, child: labelWidget),
          Expanded(child: valueWidget),
        ],
      ),
    );
  }
}
