import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'config.dart';
import 'models.dart';
import 'push.dart';
import 'screens/home.dart';
import 'screens/login.dart';
import 'strings.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  DateFormat.useNativeDigitsByDefaultFor('ar', false);
  final app = AppState(Api(baseUrl: Config.apiBaseUrl));
  await app.start();
  runApp(VeoFlightsApp(app));
}

/// The session, the language and the open tab.
class AppState extends ChangeNotifier {
  AppState(this.api) : push = Push(api) {
    api.onSignedOut = () {
      _profile = null;
      _sessionChanged();
    };
    push.onOpened = openAlert;
  }

  final Api api;
  final Push push;
  var navigator = GlobalKey<NavigatorState>();
  final messenger = GlobalKey<ScaffoldMessengerState>();
  Locale? locale;
  int tab = 0;
  int? _matchedAlert;
  Future<Profile>? _profile;

  /// Loaded once per session.
  Future<Profile> get profile => _profile ??= api.profile().onError<Object>((error, stack) {
        _profile = null;
        return Future.error(error, stack);
      });

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_AppScope>()!.notifier!;

  Future<void> start() async {
    final phoneLanguage = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    final saved = await api.store.read('language');
    if (saved != null) locale = Locale(saved);
    api.language = saved ?? (S.languages.containsKey(phoneLanguage) ? phoneLanguage : 'en');
    push.onForeground = (title, body, alertId) => messenger.currentState?.showSnackBar(SnackBar(
          content: Text([title, body].where((text) => text.isNotEmpty).join('\n')),
          action: alertId == null
              ? null
              : SnackBarAction(label: S(api.language)('view'), textColor: Palette.yellow, onPressed: () => openAlert(alertId)),
        ));
    await api.restore();
    await push.start();
    if (api.isSignedIn) unawaited(_afterSignIn());
  }

  Future<void> login(String email, String password, String? code) async {
    await api.login(email, password, code);
    _signedIn();
  }

  Future<void> register(String name, String email, String password) async {
    await api.register(name, email, password);
    _signedIn();
  }

  void _signedIn() {
    tab = 0;
    _sessionChanged();
    unawaited(_afterSignIn());
  }

  /// After a change to the account.
  void reloadProfile() {
    _profile = null;
    notifyListeners();
  }

  /// The server writes emails and notifications in this language.
  Future<void> _afterSignIn() async {
    try {
      await api.setLanguage(api.language);
    } on ApiException catch (_) {
      // Sent again at the next start.
    }
    await push.enable();
  }

  /// A new navigator drops the open screens, so nothing of one account stays visible in another.
  void _sessionChanged() {
    navigator = GlobalKey<NavigatorState>();
    _matchedAlert = null;
    notifyListeners();
  }

  Future<void> logout() async {
    await push.disable();
    await api.logout();
  }

  Future<void> setLanguage(String language) async {
    locale = Locale(language);
    api.language = language;
    notifyListeners();
    await api.store.write('language', language);
    await api.setLanguage(language);
  }

  /// Opens the alerts and, for one whose price was found, asks whether to keep it.
  void openAlert(int? alertId) {
    _matchedAlert = alertId;
    showTab(1);
  }

  /// The alert to ask about, given only once.
  int? takeMatchedAlert() {
    final id = _matchedAlert;
    _matchedAlert = null;
    return id;
  }

  void showTab(int value) {
    tab = value;
    navigator.currentState?.popUntil((route) => route.isFirst);
    notifyListeners();
  }
}

class _AppScope extends InheritedNotifier<AppState> {
  const _AppScope({required super.notifier, required super.child});
}

class VeoFlightsApp extends StatelessWidget {
  const VeoFlightsApp(this.app, {super.key});
  final AppState app;

  @override
  Widget build(BuildContext context) => _AppScope(
        notifier: app,
        child: Builder(builder: (context) {
          final app = AppState.of(context);
          return MaterialApp(
            title: 'VeoFlights',
            debugShowCheckedModeBanner: false,
            navigatorKey: app.navigator,
            scaffoldMessengerKey: app.messenger,
            theme: buildTheme(),
            locale: app.locale,
            supportedLocales: [for (final language in S.languages.keys) Locale(language)],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: app.api.isSignedIn ? const HomeScreen() : const LoginScreen(),
          );
        }),
      );
}
