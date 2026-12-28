import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'account.dart';
import 'forms.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _password = TextEditingController(), _code = TextEditingController();
  bool _needsCode = false, _busy = false, _hidden = true;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_email, _password, _code]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppState.of(context).login(_email.text.trim(), _password.text, _needsCode ? _code.text : null);
      return;
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        if (error.code == 'TwoFactorRequired') {
          _needsCode = true;
        } else {
          _error = errorText(context, error);
        }
      });
    }
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    String? required(String? value) => value == null || value.trim().isEmpty ? s('required') : null;
    return Scaffold(
      backgroundColor: Palette.ink,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Align(alignment: AlignmentDirectional.centerStart, child: BrandMark(size: 56)),
                    const SizedBox(height: 20),
                    const Text('VeoFlights',
                        style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(s('loginLead'), style: const TextStyle(color: Color(0xFFB9BEC9), fontSize: 16)),
                    const SizedBox(height: 24),
                    Panel(
                      padding: const EdgeInsets.all(20),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        TextFormField(
                          controller: _email,
                          decoration: InputDecoration(labelText: s('email')),
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username, AutofillHints.email],
                          autocorrect: false,
                          validator: required,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _password,
                          decoration: InputDecoration(
                            labelText: s('password'),
                            suffixIcon: IconButton(
                              tooltip: s(_hidden ? 'showPassword' : 'hidePassword'),
                              icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                              onPressed: () => setState(() => _hidden = !_hidden),
                            ),
                          ),
                          obscureText: _hidden,
                          autofillHints: const [AutofillHints.password],
                          validator: required,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        if (_needsCode) ...[
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _code,
                            autofocus: true,
                            decoration:
                                InputDecoration(labelText: s('code'), helperText: s('codeHelp'), helperMaxLines: 2),
                            autofillHints: const [AutofillHints.oneTimeCode],
                            validator: required,
                            onFieldSubmitted: (_) => _submit(),
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          Text(_error!, style: const TextStyle(color: Palette.danger)),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                              : Text(s('login')),
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                            onPressed: () => openPage(context, ForgotPasswordScreen(email: _email.text.trim())),
                            child: Text(s('forgotPassword'))),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                        style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(64, 48)),
                        onPressed: () => openPage(context, const RegisterScreen()),
                        child: Text(s('createAccount'))),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: Palette.yellow, borderRadius: BorderRadius.circular(size * .2)),
        child: Transform.rotate(angle: .785, child: Icon(Icons.flight, color: Palette.ink, size: size * .72)),
      );
}
