import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/screens/register_screen.dart';
import 'package:assetkeyapp/theme/app_theme.dart';
import 'package:assetkeyapp/utils/apk_download.dart';

/// Screen 02: Technician Sign-In Form with strict validation and error banner.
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

  static final RegExp _emailRegex = RegExp(
    r'^[\w\.-]+@[\w\.-]+\.\w{2,}$',
  );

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
    // Navigation is driven declaratively by AuthGateRouter based on gateState
    // (approved -> MainShellScreen, unverified/pending/suspended -> AccountGateScreen).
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
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: AppColors.appBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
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
                                color: AppColors.accentSoftFill,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'ASSETKEY',
                                style: AppTypography.mono(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.calibrationOrangeFill,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                auth.isLocalFallbackMode
                                    ? 'LOCAL_SANDBOX'
                                    : 'CLOUD_AUTH',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.secondaryText,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Technician Authentication',
                          style: AppTypography.heading(
                            fontSize: 24,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryText,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Sign in with registered facility credentials to access inspection logs.',
                          style: AppTypography.body(
                            fontSize: 14,
                            color: AppColors.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (auth.infoMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.accentSoftFill,
                        borderRadius: AppDimensions.borderRadius,
                        border: Border.all(
                          color: AppColors.calibrationOrange.withValues(
                            alpha: 0.45,
                          ),
                          width: AppDimensions.borderWidth,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline,
                            size: 18,
                            color: AppColors.calibrationOrangeText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              auth.infoMessage!,
                              style: AppTypography.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.calibrationOrangeText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (auth.errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.brokenFill,
                        borderRadius: AppDimensions.borderRadius,
                        border: Border.all(
                          color: AppColors.brokenText.withValues(alpha: 0.3),
                          width: AppDimensions.borderWidth,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            size: 18,
                            color: AppColors.brokenText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              auth.errorMessage!,
                              style: AppTypography.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.brokenText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurface,
                      borderRadius: AppDimensions.borderRadius,
                      border: Border.all(
                        color: AppColors.hairlineBorder,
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
                              style: AppTypography.body(fontSize: 16),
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
                                if (!_emailRegex.hasMatch(trimmed)) {
                                  return 'Enter a valid email address.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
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
                              style: AppTypography.body(fontSize: 16),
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
                            const SizedBox(height: 20),
                            ElevatedButton(
                              onPressed: auth.isLoading ? null : _submitSignIn,
                              child: auth.isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: AppColors.cardSurface,
                                      ),
                                    )
                                  : const Text('Sign In'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (auth.isLocalFallbackMode) ...[
                    const SizedBox(height: 12),
                    Material(
                      color: AppColors.subtleSurface,
                      borderRadius: AppDimensions.borderRadius,
                      child: InkWell(
                        onTap: () => _fillDemoCredential(),
                        borderRadius: AppDimensions.borderRadius,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: AppDimensions.borderRadius,
                            border: Border.all(
                              color: AppColors.hairlineBorder,
                              width: AppDimensions.borderWidth,
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.terminal,
                                size: 16,
                                color: AppColors.calibrationOrange,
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
                                    color: AppColors.primarySlate,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'AUTOFILL',
                                style: AppTypography.mono(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.calibrationOrangeFill,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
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
                      icon: const Icon(
                        Icons.android_outlined,
                        color: AppColors.calibrationOrangeFill,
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
    return Material(
      color: AppColors.subtleSurface,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AppColors.hairlineBorder,
              width: AppDimensions.borderWidth,
            ),
          ),
          child: Text(
            label,
            style: AppTypography.mono(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.primarySlate,
            ),
          ),
        ),
      ),
    );
  }
}
