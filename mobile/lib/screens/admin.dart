import 'package:flutter/material.dart';

import '../api.dart';
import '../main.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'forms.dart';

/// Server settings, for administrators.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    Widget item(IconData icon, String title, String text, Widget page) => ListTile(
          leading: Icon(icon, color: Palette.ink),
          title: Text(s(title), style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(s(text)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openPage(context, page),
        );
    return SectionsPage(title: s('admin'), children: [
      Panel(
        padding: EdgeInsets.zero,
        child: Column(children: [
          item(Icons.flight, 'flightData', 'flightDataText', const FlightDataScreen()),
          const Divider(height: 1),
          item(Icons.notifications_outlined, 'notifications', 'firebaseText', const FirebaseScreen()),
          const Divider(height: 1),
          item(Icons.group_outlined, 'users', 'usersText', const UsersScreen()),
          const Divider(height: 1),
          item(Icons.tune, 'limits', 'limitsText', const LimitsScreen()),
          const Divider(height: 1),
          item(Icons.mail_outline, 'mail', 'mailText', const MailScreen()),
        ]),
      ),
    ]);
  }
}

/// Loads the settings, and again after each change.
class _SettingsPage extends StatefulWidget {
  const _SettingsPage(this.title, this.build);
  final String title;
  final List<Widget> Function(BuildContext context, AdminSettings settings, Save save) build;

  @override
  State<_SettingsPage> createState() => _SettingsPageState();
}

/// Runs a change, says that it was saved, and reloads the page.
typedef Save = Future<void> Function(Future<void> Function() change);

class _SettingsPageState extends State<_SettingsPage> {
  int _version = 0;

  Future<void> _save(Future<void> Function() change) async {
    await change();
    if (!mounted) return;
    showMessage(context, S.of(context)('saved'));
    setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) => Loader(
        key: ValueKey(_version),
        load: AppState.of(context).api.adminSettings,
        frame: (child) => Scaffold(appBar: AppBar(title: Text(widget.title)), body: child),
        builder: (context, settings) =>
            SectionsPage(title: widget.title, children: widget.build(context, settings, _save)),
      );
}

class FlightDataScreen extends StatelessWidget {
  const FlightDataScreen({super.key});

  static const _intervals = [30, 60, 180, 360, 720, 1440];

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), api = AppState.of(context).api;
    return _SettingsPage(s('flightData'), (context, settings, save) {
      Future<void> change(Future<void> Function() action) async {
        try {
          await save(action);
        } catch (error) {
          if (context.mounted) showMessage(context, errorText(context, error));
        }
      }

      return [
        Section(
          title: 'SerpApi',
          text: s('serpApiText'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s('searchOn')),
              activeTrackColor: Palette.low,
              value: settings.searchEnabled,
              onChanged: (on) => change(() => api.saveFlights(enabled: on, scanMinutes: settings.scanMinutes)),
            ),
            Loader(
              load: api.apiKeys,
              builder: (context, keys) => Column(children: [
                if (keys.isEmpty)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(s('noKeys'), style: const TextStyle(color: Palette.danger))),
                for (final key in keys)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(key.masked, textDirection: TextDirection.ltr, textAlign: TextAlign.start),
                    subtitle: Text(key.searchesLeft == null
                        ? s('quotaUnknown')
                        : s('searchesLeft', s.amount(key.searchesLeft!.toDouble()))),
                    trailing: IconButton(
                      tooltip: s('remove'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (await confirm(context,
                            title: s('removeKey'), text: '\u2066${key.masked}\u2069', action: s('remove'))) {
                          await change(() => api.deleteApiKey(key.id));
                        }
                      },
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
            SubmitForm(
              fields: [Field('key', s('newKey'), secret: true, ltr: true)],
              button: s('addKey'),
              outlined: true,
              onSubmit: (values) => save(() => api.addApiKey(values['key']!)),
            ),
          ]),
        ),
        Section(
          title: s('checkEvery'),
          text: s('checkEveryText'),
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            for (final minutes in {..._intervals, settings.scanMinutes}.toList()..sort())
              ChoiceChip(
                label: Text(s.interval(minutes)),
                selected: minutes == settings.scanMinutes,
                onSelected: (_) => change(() => api.saveFlights(enabled: settings.searchEnabled, scanMinutes: minutes)),
              ),
          ]),
        ),
        Section(
          title: 'Travelpayouts',
          text: s('travelpayoutsText'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (settings.travelpayoutsSaved)
              _Saved(text: s('tokenSaved'), onRemove: () => change(() => api.saveTravelpayouts(''))),
            SubmitForm(
              fields: [Field('token', s('token'), secret: true, ltr: true)],
              button: s('save'),
              outlined: true,
              onSubmit: (values) => save(() => api.saveTravelpayouts(values['token']!)),
            ),
          ]),
        ),
      ];
    });
  }
}

class _Saved extends StatelessWidget {
  const _Saved({required this.text, required this.onRemove});
  final String text;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(children: [
          const Icon(Icons.check_circle, color: Palette.low),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
          TextButton(onPressed: onRemove, child: Text(S.of(context)('remove'))),
        ]),
      );
}

class FirebaseScreen extends StatelessWidget {
  const FirebaseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), api = AppState.of(context).api;
    return _SettingsPage(s('notifications'), (context, settings, save) {
      final project = settings.firebaseProject;
      return [
        Section(
          title: 'Firebase',
          text: s('firebaseHelp'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(project == null ? Icons.error_outline : Icons.check_circle,
                  color: project == null ? Palette.danger : Palette.low),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(project == null ? s('firebaseMissing') : s('firebaseReady', '\u2066$project\u2069'))),
            ]),
            const SizedBox(height: 16),
            SubmitForm(
              fields: [Field('key', s('firebaseKey'), lines: 5, ltr: true)],
              button: s('save'),
              onSubmit: (values) => save(() => api.saveFirebase(values['key']!)),
            ),
          ]),
        ),
      ];
    });
  }
}

class LimitsScreen extends StatelessWidget {
  const LimitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), api = AppState.of(context).api;
    Field number(String key, int value) =>
        Field(key, s(key), initial: '$value', keyboard: TextInputType.number, optional: true, ltr: true);
    return _SettingsPage(
        s('limits'),
        (context, settings, save) => [
              Section(
                text: s('limitsHelp'),
                child: SubmitForm(
                  fields: [
                    number('limitAll', settings.maxAlerts),
                    number('limitMonth', settings.maxMonthAlerts),
                    number('limitDates', settings.maxDateAlerts),
                  ],
                  button: s('save'),
                  onSubmit: (values) {
                    int read(String key) => int.tryParse(values[key]!.trim()) ?? 0;
                    return save(() =>
                        api.saveLimits(all: read('limitAll'), month: read('limitMonth'), dates: read('limitDates')));
                  },
                ),
              ),
            ]);
  }
}

class MailScreen extends StatelessWidget {
  const MailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), api = AppState.of(context).api;
    return _SettingsPage(
        s('mail'),
        (context, settings, save) => [
              Section(
                text: s('mailHelp'),
                child: SubmitForm(
                  fields: [
                    Field('host', s('mailHost'), initial: settings.mailHost, keyboard: TextInputType.url, ltr: true),
                    Field('port', s('mailPort'),
                        initial: '${settings.mailPort}', keyboard: TextInputType.number, ltr: true),
                    Field('from', s('mailFrom'),
                        initial: settings.mailFrom, keyboard: TextInputType.emailAddress, ltr: true),
                    Field('user', s('mailUser'), initial: settings.mailUser, optional: true, ltr: true),
                    Field('password', s('password'),
                        secret: true, optional: true, help: settings.mailPasswordSaved ? s('mailPasswordSaved') : null),
                    Field.toggle('tls', s('mailTls'), on: settings.mailTls),
                  ],
                  button: s('save'),
                  onSubmit: (values) => save(() => api.saveMail(
                      host: values['host']!,
                      port: int.tryParse(values['port']!.trim()) ?? 0,
                      from: values['from']!.trim(),
                      user: values['user']!,
                      password: values['password']!,
                      tls: values['tls'] == 'true')),
                ),
              ),
            ]);
  }
}

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  int _version = 0;

  Future<void> _change(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) setState(() => _version++);
    } on ApiException catch (error) {
      if (mounted) showMessage(context, errorText(context, error));
    }
  }

  Future<void> _add() async {
    final s = S.of(context), api = AppState.of(context).api;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => SectionsPage(title: s('addUser'), children: [
        Section(
          child: SubmitForm(
            fields: [
              Field('name', s('name')),
              Field('email', s('email'), keyboard: TextInputType.emailAddress, ltr: true),
              Field('password', s('temporaryPassword'), secret: true, help: s('passwordRule')),
              Field.toggle('admin', s('administrator')),
            ],
            button: s('addUser'),
            onSubmit: (values) async {
              await api.createUser(
                  values['name']!, values['email']!.trim(), values['password']!, values['admin'] == 'true');
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ),
      ]),
    ));
    if (mounted) setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), api = AppState.of(context).api;
    final add = FloatingActionButton.extended(
        backgroundColor: Palette.yellow,
        foregroundColor: Palette.ink,
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt),
        label: Text(s('addUser')));
    return Loader(
      key: ValueKey(_version),
      load: api.users,
      frame: (child) => Scaffold(appBar: AppBar(title: Text(s('users'))), body: child),
      builder: (context, users) => SectionsPage(title: s('users'), floatingButton: add, children: [
        Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (final user in users)
              ListTile(
                title: Text(user.name.isEmpty ? user.email : user.name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text([
                  '\u2066${user.email}\u2069',
                  if (user.isSelf) s('you'),
                  if (user.isAdmin) s('administrator'),
                  if (user.isLocked) s('locked'),
                ].join(' · ')),
                trailing: user.isSelf
                    ? null
                    : PopupMenuButton<Future<void> Function()>(
                        onSelected: _change,
                        itemBuilder: (_) => [
                          PopupMenuItem(
                              value: () => api.updateUser(user.id, admin: !user.isAdmin),
                              child: Text(s(user.isAdmin ? 'removeAdmin' : 'makeAdmin'))),
                          PopupMenuItem(
                              value: () => api.updateUser(user.id, locked: !user.isLocked),
                              child: Text(s(user.isLocked ? 'unlock' : 'lock'))),
                        ],
                      ),
              ),
          ]),
        ),
      ]),
    );
  }
}
