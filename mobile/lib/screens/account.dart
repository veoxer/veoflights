import 'package:flutter/material.dart';

import '../main.dart';
import '../strings.dart';
import '../widgets.dart';
import 'forms.dart';

Field _email(S s, [String initial = '']) => Field('email', s('email'),
    initial: initial, keyboard: TextInputType.emailAddress, autofill: AutofillHints.email, ltr: true);

Field _newPassword(S s) =>
    Field('password', s('newPassword'), secret: true, autofill: AutofillHints.newPassword, help: s('passwordRule'));

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SectionsPage(title: s('createAccount'), children: [
      Section(
        child: SubmitForm(
          fields: [Field('name', s('name'), autofill: AutofillHints.name), _email(s), _newPassword(s)],
          button: s('createAccount'),
          onSubmit: (values) =>
              AppState.of(context).register(values['name']!, values['email']!.trim(), values['password']!),
        ),
      ),
    ]);
  }
}

/// Asks for the email, then for the code that was sent to it.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});
  final String email;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  String? _sentTo;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), api = AppState.of(context).api;
    final sentTo = _sentTo;
    return SectionsPage(title: s('forgotPassword'), children: [
      if (sentTo == null)
        Section(
          text: s('forgotLead'),
          child: SubmitForm(
            key: const ValueKey('email'),
            fields: [_email(s, widget.email)],
            button: s('sendCode'),
            onSubmit: (values) async {
              final email = values['email']!.trim();
              await api.forgotPassword(email);
              if (mounted) setState(() => _sentTo = email);
            },
          ),
        )
      else
        Section(
          text: s('resetLead', '\u2066$sentTo\u2069'),
          child: SubmitForm(
            key: const ValueKey('code'),
            fields: [
              Field('code', s('resetCode'),
                  keyboard: TextInputType.number, autofill: AutofillHints.oneTimeCode, ltr: true),
              _newPassword(s),
            ],
            button: s('savePassword'),
            onSubmit: (values) async {
              await api.resetPassword(sentTo, values['code']!.trim(), values['password']!);
              if (!context.mounted) return;
              showMessage(context, s('passwordChanged'));
              Navigator.pop(context);
            },
          ),
        ),
    ]);
  }
}

class ChangePasswordScreen extends StatelessWidget {
  const ChangePasswordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SectionsPage(title: s('changePassword'), children: [
      Section(
        text: s('changePasswordLead'),
        child: SubmitForm(
          fields: [
            Field('current', s('currentPassword'), secret: true, autofill: AutofillHints.password),
            _newPassword(s),
          ],
          button: s('savePassword'),
          onSubmit: (values) async {
            await AppState.of(context).api.changePassword(values['current']!, values['password']!);
            if (!context.mounted) return;
            showMessage(context, s('passwordChanged'));
            Navigator.pop(context);
          },
        ),
      ),
    ]);
  }
}

/// An action that needs the password again.
class ConfirmPasswordScreen extends StatelessWidget {
  const ConfirmPasswordScreen(
      {super.key, required this.title, required this.text, required this.onConfirm, this.danger = false});
  final String title, text;
  final bool danger;
  final Future<void> Function(String password) onConfirm;

  @override
  Widget build(BuildContext context) => SectionsPage(title: title, children: [
        Section(
          text: text,
          child: SubmitForm(
            fields: [Field('password', S.of(context)('password'), secret: true, autofill: AutofillHints.password)],
            button: title,
            danger: danger,
            onSubmit: (values) => onConfirm(values['password']!),
          ),
        ),
      ]);
}
