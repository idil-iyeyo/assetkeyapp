// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #6, #9.
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/screens/register_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/utils/apk_download.dart';
import 'package:assetkeyapp/widgets/theme_mode_selector.dart';

/// Screen 02: Technician Sign-In Form with strict validation, Forgot Password,
/// pre-auth theme cycling, and release-safe error banner.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitSignIn() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    final authProvider = context.read<AuthProvider>();
    await authProvider.signIn(
      email: _emailController.text.trim(),
      password: _passwordController.text,
    );
  }

  Future<void> _openPasswordResetDialog() async {
    final email = await showDialog<String>(
      context: context,
      builder: (_) => _PasswordResetDialog(
        initialEmail: _emailController.text.trim(),
      ),
    );
    if (email == null || !mounted) return;
    await context.read<AuthProvider>().sendPasswordResetEmail(email);
  }

  void _fillDemoCredential([String email = 'tech104@facility.local']) {
    _emailController.text = email;
    _passwordController.text = 'assetkey123';
    final auth = context.read<AuthProvider>();
    auth.clearError();
    auth.clearInfo();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: palette.appBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                                'ASSETKEY',
                                style: AppTypography.mono(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: palette.accentOrangeText,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      auth.allowSandboxUi
                                          ? 'LOCAL_SANDBOX'
                                          : 'CLOUD_AUTH',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.mono(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: palette.secondaryText,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const ThemeModeIconButton(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Technician Authentication',
                          style: AppTypography.heading(
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            color: palette.primaryText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Sign in with registered facility credentials to access inspection logs.',
                          style: AppTypography.body(
                            fontSize: 13,
                            color: palette.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (auth.infoMessage != null) ...[
                    Semantics(
                      container: true,
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: palette.accentSoftFill,
                          borderRadius: AppDimensions.borderRadius,
                          border: Border.all(
                            color: palette.accentOrange.withValues(alpha: 0.45),
                            width: AppDimensions.borderWidth,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 18,
                              color: palette.accentOrangeText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                auth.infoMessage!,
                                style: AppTypography.mono(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: palette.accentOrangeText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (auth.errorMessage != null) ...[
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
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 18,
                              color: palette.brokenText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                auth.errorMessage!,
                                style: AppTypography.mono(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: palette.brokenText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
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
                    child: Form(
                      key: _formKey,
                      child: AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              autofillHints: const [AutofillHints.email],
                              onChanged: (_) {
                                final a = context.read<AuthProvider>();
                                a.clearError();
                                a.clearInfo();
                              },
                              style: AppTypography.body(
                                fontSize: 16,
                                color: palette.primaryText,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Email Address',
                                hintText: 'tech104@facility.local',
                                prefixIcon: Icon(Icons.alternate_email),
                              ),
                              validator: (value) {
                                final trimmed = value?.trim() ?? '';
                                if (trimmed.isEmpty) {
                                  return 'Email address is required.';
                                }
                                if (!AppConfig.emailPattern.hasMatch(trimmed)) {
                                  return 'Enter a valid email address.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 10),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.password],
                              onChanged: (_) {
                                final a = context.read<AuthProvider>();
                                a.clearError();
                                a.clearInfo();
                              },
                              onFieldSubmitted: (_) => _submitSignIn(),
                              style: AppTypography.body(
                                fontSize: 16,
                                color: palette.primaryText,
                              ),
                              decoration: InputDecoration(
                                labelText: 'Password',
                                hintText: 'Minimum 6 characters',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  onPressed: () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
                                  },
                                  tooltip: _obscurePassword
                                      ? 'Show password'
                                      : 'Hide password',
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              validator: (value) {
                                if (value == null || value.length < 6) {
                                  return 'Password must be at least 6 characters.';
                                }
                                return null;
                              },
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: auth.isLoading
                                    ? null
                                    : _openPasswordResetDialog,
                                style: TextButton.styleFrom(
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text('Forgot Password?'),
                              ),
                            ),
                            const SizedBox(height: 2),
                            ElevatedButton(
                              onPressed: auth.isLoading ? null : _submitSignIn,
                              child: auth.isLoading
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: palette.onPrimaryBrand,
                                      ),
                                    )
                                  : const Text('Sign In'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (auth.allowSandboxUi) ...[
                    const SizedBox(height: 8),
                    Material(
                      color: palette.subtleSurface,
                      borderRadius: AppDimensions.borderRadius,
                      child: InkWell(
                        onTap: () => _fillDemoCredential(),
                        borderRadius: AppDimensions.borderRadius,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: AppDimensions.borderRadius,
                            border: Border.all(
                              color: palette.hairlineBorder,
                              width: AppDimensions.borderWidth,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.terminal,
                                size: 16,
                                color: palette.accentOrange,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'FILL SANDBOX CREDENTIAL · TECH-104',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.mono(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: palette.primaryBrandText,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'AUTOFILL',
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: palette.accentOrangeText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _SandboxRoleChip(
                          label: 'ADMIN-001',
                          onTap: () =>
                              _fillDemoCredential('admin@facility.local'),
                        ),
                        _SandboxRoleChip(
                          label: 'TECH-208',
                          onTap: () =>
                              _fillDemoCredential('tech208@facility.local'),
                        ),
                        _SandboxRoleChip(
                          label: 'AUD-001 (Viewer)',
                          onTap: () =>
                              _fillDemoCredential('viewer@facility.local'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: auth.isLoading
                        ? null
                        : () {
                            auth.clearError();
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const RegisterScreen(),
                              ),
                            );
                          },
                    child: const Text('Register Technician Account'),
                  ),
                  if (kIsWeb) ...[
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: downloadAndroidApk,
                      icon: Icon(
                        Icons.android_outlined,
                        color: palette.accentOrangeText,
                      ),
                      label: const Text('Download Android NFC App (.apk)'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SandboxRoleChip extends StatelessWidget {
  const _SandboxRoleChip({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Semantics(
      button: true,
      child: Material(
        color: palette.subtleSurface,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppDimensions.minIconTarget,
              minWidth: AppDimensions.minIconTarget,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: palette.hairlineBorder,
                width: AppDimensions.borderWidth,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: AppTypography.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: palette.primaryBrandText,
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

class _PasswordResetDialog extends StatefulWidget {
  const _PasswordResetDialog({required this.initialEmail});

  final String initialEmail;

  @override
  State<_PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<_PasswordResetDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  void _submit() {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    Navigator.of(context).pop(_emailController.text.trim().toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return AlertDialog(
      title: Text(
        'Reset Password',
        style: AppTypography.heading(
          fontSize: 18,
          color: palette.primaryText,
        ),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Enter your registered facility email address to receive a password reset link.',
              style: AppTypography.body(
                fontSize: 13,
                color: palette.secondaryText,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _emailController,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              onFieldSubmitted: (_) => _submit(),
              style: AppTypography.body(
                fontSize: 16,
                color: palette.primaryText,
              ),
              decoration: const InputDecoration(
                labelText: 'Email Address',
                hintText: 'technician@facility.edu',
                prefixIcon: Icon(Icons.alternate_email),
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty) {
                  return 'Email address is required.';
                }
                if (!AppConfig.emailPattern.hasMatch(trimmed)) {
                  return 'Enter a valid email address.';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _submit,
          child: const Text('Send Reset Link'),
        ),
      ],
    );
  }
}
