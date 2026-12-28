import 'package:veoflights/api.dart';
import 'package:veoflights/main.dart';
import 'package:veoflights/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

const tokens = {'tokenType': 'Bearer', 'accessToken': 'access', 'expiresIn': 3600, 'refreshToken': 'refresh'};

class MemoryStore implements SecureStore {
  MemoryStore([Map<String, String>? values]) : _values = {...?values};
  final Map<String, String> _values;

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String? value) async =>
      value == null ? _values.remove(key) : _values[key] = value;
}

/// March 2027 with day 23 the cheapest.
final marchJson = {
  'year': 2027,
  'month': 3,
  'indicative': false,
  'fares': [
    for (var day = 1; day <= 31; day++)
      {
        'departDate': '2027-03-${'$day'.padLeft(2, '0')}',
        'returnDate': isoDate(DateTime(2027, 3, day + 7)),
        'price': day == 23 ? 1231 : 13170 + day,
        'currency': 'MAD',
        'isLow': day == 23,
      }
  ],
};

final march = FareCalendar.fromJson(marchJson);

/// Starts the app on a small phone.
Future<AppState> openApp(WidgetTester tester, Map<String, String> stored, MockClientHandler handler) async {
  tester.view
    ..physicalSize = const Size(360, 740)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = AppState(Api(baseUrl: 'https://example.test', store: MemoryStore(stored), client: MockClient(handler)));
  await app.start();
  await tester.pumpWidget(VeoFlightsApp(app));
  await tester.pumpAndSettle();
  return app;
}
