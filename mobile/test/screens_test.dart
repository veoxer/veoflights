import 'dart:convert';

import 'package:flight_scanner/api.dart';
import 'package:flight_scanner/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

const _headers = {'content-type': 'application/json; charset=utf-8'};

Future<void> _open(WidgetTester tester, Map<String, String> stored, MockClientHandler handler) async {
  tester.view
    ..physicalSize = const Size(360, 740)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = AppState(Api(baseUrl: 'https://example.test', store: MemoryStore(stored), client: MockClient(handler)));
  await app.start();
  await tester.pumpWidget(FlightScannerApp(app));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sign-in asks for the authenticator code only when needed', (tester) async {
    final sent = <Map<String, dynamic>>[];
    await _open(tester, {'language': 'en'}, (request) async {
      if (!request.url.path.endsWith('/login')) return http.Response('', 204);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      sent.add(body);
      return body['twoFactorCode'] == null
          ? http.Response('{"error":"TwoFactorRequired","message":"Code needed"}', 401)
          : http.Response(jsonEncode(tokens), 200);
    });
    expect(find.byType(TextFormField), findsNWidgets(2));
    await tester.enterText(find.byType(TextFormField).at(0), ' a@example.test ');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNWidgets(3));
    await tester.enterText(find.byType(TextFormField).at(2), '123456');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Search the month'), findsOneWidget);
    expect(sent.last, {'email': 'a@example.test', 'password': 'secret', 'twoFactorCode': '123456'});
  });

  for (final language in ['en', 'fr', 'ar']) {
    testWidgets('month search from form to calendar on a small phone ($language)', (tester) async {
      final paths = <String>[];
      await _open(tester, {'language': language, 'refreshToken': 'old'}, (request) async {
        paths.add(request.url.path);
        return switch (request.url.path) {
          '/api/mobile/auth/refresh' => http.Response(jsonEncode(tokens), 200),
          '/api/locations/suggest' => http.Response(
              jsonEncode([
                {'type': 'Airport', 'code': request.url.queryParameters['q'], 'primary': 'Somewhere with a long name',
                  'secondary': 'Country', 'typeLabel': 'Airport'}
              ]),
              200,
              headers: _headers),
          '/api/mobile/flights/calendar' => http.Response(
              jsonEncode({
                ...marchJson,
                'fares': [
                  for (final fare in marchJson['fares'] as List)
                    // The form opens on next month, so the fares move there.
                    {...fare as Map<String, dynamic>, 'departDate': _inNextMonth(fare['departDate'] as String)}
                ]
              }),
              200),
          _ => http.Response('', 204),
        };
      });

      for (final icon in [Icons.flight_takeoff, Icons.flight_land]) {
        await tester.tap(find.byIcon(icon));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'CMN');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(ListTile));
        await tester.pumpAndSettle();
      }
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(paths.where((path) => path.endsWith('/calendar')), hasLength(1));
      expect(find.textContaining(RegExp(r'1.?231')), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}

String _inNextMonth(String date) {
  final now = DateTime.now();
  final next = DateTime(now.year, now.month + 1);
  final last = DateTime(now.year, now.month + 2, 0).day;
  final day = int.parse(date.substring(8)).clamp(1, last);
  return '${next.year}-${'${next.month}'.padLeft(2, '0')}-${'$day'.padLeft(2, '0')}';
}
