import 'dart:convert';

import 'package:veoflights/screens/forms.dart';
import 'package:veoflights/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'fakes.dart';

const _settings = {
  'flights': {'enabled': true, 'scanMinutes': 180},
  'travelpayoutsSaved': true,
  'firebaseProject': 'my-project',
  'email': {
    'smtpHost': 'smtp.example.test', 'smtpPort': 587, 'useStartTls': true, 'fromAddress': 'a@example.test',
    'userName': '', 'passwordSaved': true
  },
  'limits': {'maxAlertsPerUser': 3, 'maxFlexibleAlertsPerUser': 0, 'maxSpecificAlertsPerUser': 0},
};

void main() {
  Future<http.Response> server(http.Request request, List<http.Request> seen, {bool admin = true}) async {
    seen.add(request);
    Object? body;
    switch (request.url.path.replaceFirst('/api/mobile', '')) {
      case '/auth/refresh' || '/auth/register' || '/me/password':
        body = tokens;
      case '/me':
        body = {'email': 'a@example.test', 'displayName': 'Ada', 'isAdmin': admin, 'twoFactorEnabled': true};
      case '/admin/settings':
        body = _settings;
      case '/admin/flights/keys' when request.method == 'GET':
        body = [
          {'id': 'K1', 'maskedKey': '0123...cdef', 'searchesLeft': 212}
        ];
      case '/admin/users' when request.method == 'GET':
        body = [
          {'id': '1', 'email': 'a@example.test', 'displayName': 'Ada', 'isAdmin': true, 'isLocked': false, 'isSelf': true},
          {'id': '2', 'email': 'someone.with.a.long.address@example.test', 'displayName': null, 'isAdmin': false,
            'isLocked': true, 'isSelf': false},
        ];
    }
    return body == null
        ? http.Response('', 204)
        : http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
  }

  for (final language in ['en', 'fr', 'ar']) {
    testWidgets('an administrator can open every settings page ($language)', (tester) async {
      final s = S(language);
      await openApp(tester, {'language': language, 'refreshToken': 'old'}, (request) => server(request, []));
      await tester.tap(find.text(s('settings')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s('admin')));
      await tester.pumpAndSettle();
      for (final page in ['flightData', 'notifications', 'users', 'limits', 'mail']) {
        await tester.ensureVisible(find.text(s(page)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(s(page)));
        await tester.pumpAndSettle();
        expect(find.byType(Section).evaluate().isNotEmpty || page == 'users', isTrue, reason: page);
        await tester.drag(find.byType(ListView).last, const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: page);
        await tester.tap(find.byType(BackButton).last);
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('other users do not see the administration', (tester) async {
    await openApp(tester, {'language': 'en', 'refreshToken': 'old'}, (request) => server(request, [], admin: false));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Administration'), findsNothing);
  });

  testWidgets('a user can be unlocked, and nobody can change their own access', (tester) async {
    final seen = <http.Request>[];
    await openApp(tester, {'language': 'en', 'refreshToken': 'old'}, (request) => server(request, seen));
    for (final text in ['Settings', 'Administration', 'Users']) {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }
    expect(find.byIcon(Icons.more_vert), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unlock the account'));
    await tester.pumpAndSettle();
    final change = seen.singleWhere((request) => request.method == 'PUT' && request.url.path.endsWith('/users/2'));
    expect(jsonDecode(change.body), {'isAdmin': null, 'isLocked': false});
  });

  testWidgets('creating an account signs in', (tester) async {
    final seen = <http.Request>[];
    await openApp(tester, {'language': 'en'}, (request) => server(request, seen));
    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    for (final (index, text) in ['Ada', ' a@example.test ', 'Secret-word-1'].indexed) {
      await tester.enterText(find.byType(TextFormField).at(index), text);
    }
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Search the month'), findsOneWidget);
    expect(jsonDecode(seen.first.body), {'displayName': 'Ada', 'email': 'a@example.test', 'password': 'Secret-word-1'});
  });

  testWidgets('a wrong reset code keeps the form open', (tester) async {
    await openApp(tester, {'language': 'en'}, (request) async => request.url.path.endsWith('/reset')
        ? http.Response('{"error":"ResetCodeInvalid","message":"Wrong code"}', 400)
        : http.Response('', 204));
    await tester.enterText(find.byType(TextFormField).first, 'a@example.test');
    await tester.ensureVisible(find.text('Forgot your password?'));
    await tester.tap(find.text('Forgot your password?'));
    await tester.pumpAndSettle();
    expect(find.text('a@example.test'), findsOneWidget);
    await tester.tap(find.text('Send the code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '12345678');
    await tester.enterText(find.byType(TextFormField).at(1), 'Secret-word-2');
    await tester.tap(find.text('Save the password'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong code'), findsOneWidget);
  });
}
