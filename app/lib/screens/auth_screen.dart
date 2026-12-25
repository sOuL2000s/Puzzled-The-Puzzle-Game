import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../models/models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import 'splash_screen.dart';

enum _Mode { login, signup }

final _emailPattern = RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$');

String? _checkEmail(String? value) {
  final e = (value ?? '').trim();
  if (e.isEmpty) return 'Please enter your email address.';
  if (e.length > 254 || !_emailPattern.hasMatch(e)) {
    return "Hmm, that doesn't look like an email. Check for typos, e.g. name@example.com.";
  }
  return null;
}

String? _checkNewPassword(String? value) {
  final p = value ?? '';
  if (p.isEmpty) return 'Please choose a password.';
  if (p.length < 8) return 'Your password needs at least 8 characters.';
  if (p.length > 72) return 'Your password can be at most 72 characters.';
  if (!RegExp('[A-Za-z]').hasMatch(p) || !RegExp('[0-9]').hasMatch(p)) {
    return 'Your password needs at least one letter and one number.';
  }
  return null;
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.startInSignup = false});

  final bool startInSignup;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();

  late _Mode _mode = widget.startInSignup ? _Mode.signup : _Mode.login;
  bool _busy = false;
  bool _hidePassword = true;
  String? _serverError;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _serverError = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _busy = true);
    try {
      final api = ApiClient();
      final email = _email.text.trim();
      final password = _password.text;
      final AuthResult result = _mode == _Mode.signup
          ? await api.signup(email: email, password: password, name: _name.text.trim())
          : await api.login(email: email, password: password);

      await Session.current.saveAccount(
        token: result.token,
        email: result.account.email,
        name: result.account.name,
      );
      if (!mounted) return;
      // Start again from the top, so this device loads the account's data.
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const SplashScreen()),
        (route) => false,
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _serverError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _serverError = 'Could not reach Puzzled. Check your internet connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final signup = _mode == _Mode.signup;

    return BrandScaffold(
      appBar: AppBar(title: Text(signup ? 'Create account' : 'Welcome back')),
      body: BrandBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: SoftCard(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(child: AppLogo(size: 72)),
                        const SizedBox(height: 16),
                        Text(
                          signup ? 'Keep your puzzles safe' : 'Good to see you again',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          height: MediaQuery.textScalerOf(context).scale(44),
                          child: WittyLine(
                            lines: signup
                                ? const [
                                    'One account, every device, zero lost levels.',
                                    'Your level is too impressive to lose.',
                                    'Phone, laptop, browser. Same you, same progress.',
                                  ]
                                : const [
                                    'Your tiles missed you.',
                                    'Pick up right where you left off.',
                                    'Welcome back, puzzle legend.',
                                  ],
                            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                          ),
                        ),
                        const SizedBox(height: 22),
                        SegmentedButton<_Mode>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: _Mode.login, label: Text('Log in'), icon: Icon(Icons.login_rounded)),
                            ButtonSegment(
                              value: _Mode.signup,
                              label: Text('Sign up'),
                              icon: Icon(Icons.person_add_alt_1_rounded),
                            ),
                          ],
                          selected: {_mode},
                          onSelectionChanged: _busy
                              ? null
                              : (selection) => setState(() {
                                    _mode = selection.first;
                                    _serverError = null;
                                  }),
                        ),
                        const SizedBox(height: 20),
                        if (_serverError != null) ...[
                          _ErrorBox(message: _serverError!),
                          const SizedBox(height: 14),
                        ],
                        if (signup) ...[
                          TextFormField(
                            controller: _name,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Name (optional)',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                            validator: (v) => (v ?? '').trim().length > 40
                                ? 'Please keep your name under 40 characters.'
                                : null,
                          ),
                          const SizedBox(height: 14),
                        ],
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(Icons.alternate_email_rounded),
                          ),
                          validator: _checkEmail,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _password,
                          obscureText: _hidePassword,
                          autofillHints: [signup ? AutofillHints.newPassword : AutofillHints.password],
                          textInputAction: TextInputAction.done,
                          onChanged: (_) => setState(() {}),
                          onFieldSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              tooltip: _hidePassword ? 'Show password' : 'Hide password',
                              icon: Icon(
                                _hidePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                              ),
                              onPressed: () => setState(() => _hidePassword = !_hidePassword),
                            ),
                          ),
                          validator: signup
                              ? _checkNewPassword
                              : (v) => (v ?? '').isEmpty ? 'Please enter your password.' : null,
                        ),
                        if (signup) ...[
                          const SizedBox(height: 12),
                          _PasswordChecklist(password: _password.text),
                        ],
                        const SizedBox(height: 22),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(strokeWidth: 2.5),
                                )
                              : Text(signup ? 'Create my account' : 'Log in'),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          signup
                              ? 'Any progress you made as a guest moves into your new account, so nothing is lost.'
                              : 'Logging in also brings in any progress made on this device as a guest, so nothing is lost.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(color: muted),
                        ),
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
}

class _PasswordChecklist extends StatelessWidget {
  const _PasswordChecklist({required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _Rule(label: '8+ characters', ok: password.length >= 8),
        _Rule(label: 'a letter', ok: RegExp('[A-Za-z]').hasMatch(password)),
        _Rule(label: 'a number', ok: RegExp('[0-9]').hasMatch(password)),
      ],
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.label, required this.ok});

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: ok ? kMint.withValues(alpha: 0.22) : scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
            size: 16,
            color: ok ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: TextStyle(color: scheme.onErrorContainer))),
        ],
      ),
    );
  }
}
