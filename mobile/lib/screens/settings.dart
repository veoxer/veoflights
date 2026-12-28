import 'package:flutter/material.dart';

import '../main.dart';
import '../models.dart';
import '../push.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';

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
        const SizedBox(height: 32),
        OutlinedButton.icon(onPressed: app.logout, icon: const Icon(Icons.logout), label: Text(s('logout'))),
      ]),
    );
  }
}
