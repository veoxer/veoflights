import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:veoflights/strings.dart';

import 'fakes.dart';

void main() {
  for (final language in ['en', 'fr', 'ar']) {
    testWidgets('a price notification asks whether to turn the alert off ($language)', (tester) async {
      final s = S(language);
      var active = true;
      var toggles = 0;
      Map<String, dynamic> alert() => {
            'id': 7, 'origin': 'CMN', 'destination': 'CDG', 'departFrom': '2027-04-01', 'flexibleDates': true,
            'flexibleYear': 2027, 'flexibleMonth': 4, 'flexibleStayDays': 6, 'currency': 'MAD', 'maxPrice': 1500,
            'isActive': active, 'lastObservedPrice': 1231,
          };
      final app = await openApp(tester, {'language': language, 'refreshToken': 'old'}, (request) async {
        switch (request.url.path) {
          case '/api/mobile/auth/refresh':
            return http.Response(jsonEncode(tokens), 200);
          case '/api/mobile/alerts':
            return http.Response(jsonEncode([alert()]), 200);
          case '/api/mobile/alerts/7/toggle':
            toggles++;
            active = !active;
            return http.Response(jsonEncode(alert()), 200);
        }
        return http.Response('', 204);
      });

      app.openAlert(7);
      await tester.pumpAndSettle();
      expect(find.text(s('priceFound')), findsOneWidget);
      await tester.ensureVisible(find.text(s('keepAlert')));
      await tester.tap(find.text(s('keepAlert')));
      await tester.pumpAndSettle();
      expect(toggles, 0);

      // Again, with the alerts already open.
      app.openAlert(7);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(s('turnOffAlert')));
      await tester.tap(find.text(s('turnOffAlert')));
      await tester.pumpAndSettle();
      expect(toggles, 1);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

      // Already off, or not an alert: nothing to ask, and it must never be turned on again.
      app.openAlert(7);
      await tester.pumpAndSettle();
      app.openAlert(null);
      await tester.pumpAndSettle();
      expect(find.text(s('priceFound')), findsNothing);
      expect(toggles, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('stops and currency are chosen in sheets ($language)', (tester) async {
      final s = S(language);
      await openApp(tester, {'language': language, 'refreshToken': 'old'}, (request) async =>
          request.url.path.endsWith('/refresh') ? http.Response(jsonEncode(tokens), 200) : http.Response('', 204));
      Future<void> choose(IconData field, String option) async {
        await tester.ensureVisible(find.byIcon(field));
        await tester.tap(find.byIcon(field));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(option).last);
        await tester.tap(find.text(option).last);
        await tester.pumpAndSettle();
      }

      await choose(Icons.connecting_airports, s('direct'));
      expect(find.text(s('direct')), findsOneWidget);
      await choose(Icons.connecting_airports, s('anyStops'));
      expect(find.text(s('anyStops')), findsOneWidget);
      await choose(Icons.payments_outlined, s('currencySAR'));
      expect(find.text('SAR'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
