import 'package:flutter/material.dart';

import '../main.dart';
import '../models.dart';
import '../push.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'account.dart';
import 'admin.dart';
import 'forms.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _try(BuildContext context, Future<void> Function() action, {String? success}) async {
    try {
      await action();
      if (success != null && context.mounted) showMessage(context, success);
    } catch (error) {
      if (context.mounted) showMessage(context, errorText(context, error));
    }
  }

  static Widget _link(IconData icon, String text, VoidCallback onTap) =>
      ListTile(leading: Icon(icon), title: Text(text), trailing: const Icon(Icons.chevron_right), onTap: onTap);

  static Widget _deleteAccount(AppState app, S s) => ConfirmPasswordScreen(
        title: s('deleteAccount'),
        text: s('deleteAccountText'),
        danger: true,
        onConfirm: (password) async {
          await app.api.deleteAccount(password);
          await app.logout();
        },
      );

  static Widget _twoStepOff(S s) => Builder(
        builder: (context) => ConfirmPasswordScreen(
          title: s('twoStepOff'),
          text: s('twoStepOffText'),
          onConfirm: (password) async {
            final app = AppState.of(context);
            await app.api.turnOffTwoStep(password);
            app.reloadProfile();
            if (!context.mounted) return;
            showMessage(context, s('saved'));
            Navigator.pop(context);
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final app = AppState.of(context);
    final s = S.of(context);
    Widget heading(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 24, 0, 8),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)));
    return Scaffold(
      appBar: AppBar(title: Text(s('settings'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
        FutureBuilder<Profile>(
          future: app.profile,
          builder: (context, snapshot) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(
                backgroundColor: Palette.ink, foregroundColor: Colors.white, child: Icon(Icons.person_outline)),
            title: Text(snapshot.data?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(snapshot.data?.email ?? ''),
          ),
        ),
        FutureBuilder<Profile>(
          future: app.profile,
          builder: (context, snapshot) => snapshot.data?.isAdmin != true
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Panel(
                    padding: EdgeInsets.zero,
                    child: _link(Icons.admin_panel_settings_outlined, s('admin'),
                        () => openPage(context, const AdminScreen())),
                  ),
                ),
        ),
        heading(s('language')),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            for (final language in S.languages.entries) ButtonSegment(value: language.key, label: Text(language.value))
          ],
          selected: {s.language},
          onSelectionChanged: (value) => _try(context, () => app.setLanguage(value.first)),
        ),
        heading(s('notifications')),
        ValueListenableBuilder(
          valueListenable: app.push.state,
          builder: (context, state, _) => Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(s(switch (state) {
                PushState.on => 'pushOn',
                PushState.off => 'pushOff',
                PushState.denied => 'pushDenied',
                PushState.notConfigured => 'pushNotConfigured',
              })),
              if (state == PushState.on) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                    onPressed: () => _try(context, app.api.sendTestPush, success: s('testSent')),
                    child: Text(s('sendTest'))),
              ],
              if (state == PushState.off || state == PushState.denied) ...[
                const SizedBox(height: 12),
                OutlinedButton(onPressed: app.push.enable, child: Text(s('turnOn'))),
              ],
            ]),
          ),
        ),
        heading(s('account')),
        FutureBuilder<Profile>(
          future: app.profile,
          builder: (context, snapshot) => Panel(
            padding: EdgeInsets.zero,
            child: Column(children: [
              _link(Icons.key_outlined, s('changePassword'), () => openPage(context, const ChangePasswordScreen())),
              if (snapshot.data?.twoStep == true) ...[
                const Divider(height: 1),
                _link(Icons.phonelink_lock, s('twoStepOff'), () => openPage(context, _twoStepOff(s))),
              ],
              const Divider(height: 1),
              _link(Icons.delete_outline, s('deleteAccount'), () => openPage(context, _deleteAccount(app, s))),
            ]),
          ),
        ),
        const SizedBox(height: 32),
        OutlinedButton.icon(onPressed: app.logout, icon: const Icon(Icons.logout), label: Text(s('logout'))),
      ]),
    );
  }
}
