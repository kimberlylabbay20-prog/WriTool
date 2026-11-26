import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/brand_splash.dart';
import 'state/auth_controller.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _register = false;
  bool _showAccountForm = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    if (auth.status == AuthStatus.unknown ||
        auth.status == AuthStatus.checking) {
      return const BrandSplash(message: 'Checking your session...');
    }

    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Image.asset(
                          'assets/branding/writool_logo.png',
                          width: 64,
                          height: 64,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          AppConstants.appName,
                          style: theme.textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          _showAccountForm
                              ? (_register ? 'Create your account' : 'Welcome back')
                              : 'Start writing your way',
                          style: theme.textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          _showAccountForm
                              ? (_register
                                  ? 'Save your rewriting results in your own account.'
                                  : 'Sign in to continue your writing.')
                              : 'Continue as a guest, or sign in to keep your history on this account.',
                          style: theme.textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        if (!_showAccountForm) ...<Widget>[
                          const SizedBox(height: AppSpacing.lg),
                          FilledButton.icon(
                            key: const Key('auth-guest-button'),
                            onPressed: auth.isBusy ? null : _continueAsGuest,
                            icon: const Icon(Icons.person_outline),
                            label: const Text('Continue as Guest'),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          OutlinedButton.icon(
                            key: const Key('auth-sign-in-button'),
                            onPressed: auth.isBusy
                                ? null
                                : () => _openAccountForm(register: false),
                            icon: const Icon(Icons.login),
                            label: const Text('Sign In'),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          OutlinedButton.icon(
                            key: const Key('auth-register-button'),
                            onPressed: auth.isBusy
                                ? null
                                : () => _openAccountForm(register: true),
                            icon: const Icon(Icons.person_add_outlined),
                            label: const Text('Create Account'),
                          ),
                        ],
                        if (_showAccountForm) ...<Widget>[
                          const SizedBox(height: AppSpacing.lg),
                          TextFormField(
                            key: const Key('auth-email-field'),
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const <String>[AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                            validator: (value) => value != null &&
                                    value.trim().contains('@')
                                ? null
                                : 'Enter a valid email address.',
                            onChanged: (_) => auth.clearError(),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextFormField(
                            key: const Key('auth-password-field'),
                            controller: _passwordController,
                            obscureText: true,
                            autofillHints: const <String>[AutofillHints.password],
                            decoration: const InputDecoration(
                              labelText: 'Password',
                              prefixIcon: Icon(Icons.lock_outline),
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return 'Enter your password.';
                              }
                              if (_register && value.length < 8) {
                                return 'Use at least 8 characters.';
                              }
                              return null;
                            },
                            onChanged: (_) => auth.clearError(),
                          ),
                        ],
                        if (auth.error != null) ...<Widget>[
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            auth.error!,
                            key: const Key('auth-error'),
                            style: TextStyle(color: theme.colorScheme.error),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        if (_showAccountForm) ...<Widget>[
                          const SizedBox(height: AppSpacing.lg),
                          FilledButton(
                            key: const Key('auth-submit'),
                            onPressed: auth.isBusy ? null : _submit,
                            child: Text(auth.isBusy
                                ? 'Please wait...'
                                : _register
                                    ? 'Create account'
                                    : 'Sign in'),
                          ),
                          TextButton(
                            key: const Key('auth-mode-toggle'),
                            onPressed: auth.isBusy
                                ? null
                                : () => setState(() => _register = !_register),
                            child: Text(_register
                                ? 'Already have an account? Sign in'
                                : 'Need an account? Register'),
                          ),
                          TextButton(
                            key: const Key('auth-back-button'),
                            onPressed: auth.isBusy
                                ? null
                                : () => setState(() {
                                      _showAccountForm = false;
                                      auth.clearError();
                                    }),
                            child: const Text('Back'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openAccountForm({required bool register}) {
    setState(() {
      _register = register;
      _showAccountForm = true;
    });
    context.read<AuthController>().clearError();
  }

  Future<void> _continueAsGuest() async {
    await context.read<AuthController>().continueAsGuest();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthController>();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final success = _register
        ? await auth.register(email: email, password: password)
        : await auth.login(email: email, password: password);
    if (success && mounted) {
      _passwordController.clear();
    }
  }
}
