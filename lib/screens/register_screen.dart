import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:assetkeyapp/config/app_config.dart';
import 'package:assetkeyapp/providers/auth_provider.dart';
import 'package:assetkeyapp/theme/app_theme.dart';

/// Screen 03: Verified-Worker Registration creating a Firebase Auth account,
/// sending a mandatory verification link, and creating the private `users/{uid}` doc.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _staffIdController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  static final RegExp _emailRegex = RegExp(
    r'^[\w\.-]+@[\w\.-]+\.\w{2,}$',
  );

  @override
  void dispose() {
    _fullNameController.dispose();
    _staffIdController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitRegister() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    final authProvider = context.read<AuthProvider>();
    final ok = await authProvider.register(
      fullName: _fullNameController.text.trim(),
      staffId: _staffIdController.text.trim().toUpperCase(),
      email: _emailController.text.trim(),
      password: _passwordController.text,
    );

    if (!mounted || !ok) return;
    // AuthGateRouter pops back to root and displays AccountGateScreen (Stage 1: Email Verification).
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: AppColors.appBackground,
      appBar: AppBar(
        title: const Text('Technician Registration'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoftFill,
                      borderRadius: AppDimensions.borderRadius,
                      border: Border.all(
                        color: AppColors.calibrationOrange.withValues(
                          alpha: 0.3,
                        ),
                        width: AppDimensions.borderWidth,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.verified_user_outlined,
                          size: 18,
                          color: AppColors.calibrationOrangeFill,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Verified workers only: after signup you must verify your email link and wait for Admin approval before accessing facility records.',
                            style: AppTypography.body(
                              fontSize: 12,
                              color: AppColors.primaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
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
                      child: Text(
                        auth.errorMessage!,
                        style: AppTypography.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.brokenText,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Container(
                    padding: const EdgeInsets.all(18),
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
                            Text(
                              'PROVISION TECHNICIAN PROFILE',
                              style: AppTypography.sectionHeader(),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _fullNameController,
                              textInputAction: TextInputAction.next,
                              textCapitalization: TextCapitalization.words,
                              autofillHints: const [AutofillHints.name],
                              onChanged: (_) =>
                                  context.read<AuthProvider>().clearError(),
                              style: AppTypography.body(fontSize: 15),
                              decoration: const InputDecoration(
                                labelText: 'Full Name',
                                hintText: 'e.g., Facility Duty Engineer',
                                prefixIcon: Icon(Icons.badge_outlined),
                              ),
                              validator: (value) {
                                final trimmed = value?.trim() ?? '';
                                if (trimmed.isEmpty) {
                                  return 'Full name is required.';
                                }
                                if (trimmed.length > AppConfig.maxNameLength) {
                                  return 'Full name must be at most ${AppConfig.maxNameLength} characters.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _staffIdController,
                              textInputAction: TextInputAction.next,
                              inputFormatters: [UpperCaseTextFormatter()],
                              onChanged: (_) =>
                                  context.read<AuthProvider>().clearError(),
                              style: AppTypography.mono(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Staff / Technician ID',
                                hintText: 'TECH-104',
                                prefixIcon: Icon(Icons.qr_code_2),
                              ),
                              validator: (value) {
                                final normalized =
                                    value?.trim().toUpperCase() ?? '';
                                if (normalized.isEmpty) {
                                  return 'Staff ID is required (e.g., TECH-104).';
                                }
                                if (!AppConfig.staffIdPattern.hasMatch(
                                  normalized,
                                )) {
                                  return 'Use 2–32 chars (A-Z, 0-9, "-", "_").';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              autofillHints: const [AutofillHints.email],
                              onChanged: (_) =>
                                  context.read<AuthProvider>().clearError(),
                              style: AppTypography.body(fontSize: 15),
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
                              autofillHints: const [AutofillHints.newPassword],
                              onChanged: (_) =>
                                  context.read<AuthProvider>().clearError(),
                              onFieldSubmitted: (_) => _submitRegister(),
                              style: AppTypography.body(fontSize: 15),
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
                              onPressed:
                                  auth.isLoading ? null : _submitRegister,
                              child: auth.isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: AppColors.cardSurface,
                                      ),
                                    )
                                  : const Text('Create Account'),
                            ),
                          ],
                        ),
                      ),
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
