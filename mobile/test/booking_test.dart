import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:veoflights/models.dart';
import 'package:veoflights/screens/results.dart';
import 'package:veoflights/strings.dart';

import 'fakes.dart';

Map<String, dynamic> _flight(String from, String to, String date, {bool isReturn = false, String? airline}) => {
      'airline': airline ?? 'Royal Air Maroc',
      'flightNumber': 'AT 780',
      'origin': from,
      'destination': to,
      'departDate': date,
      'returnDate': isReturn ? null : '2027-04-16',
      'price': 1480,
      'currency': 'MAD',
      'stops': 0,
      'duration': '03:05:00',
      'departureToken': isReturn ? null : 'departure',
      'bookingToken': isReturn ? 'booking' : null,
      'resultKind': isReturn ? 'Return' : 'Departure',
      'itineraryLegs': <Object>[],
      'bookingUrl': 'https://www.google.com/travel/flights',
    };

class _Browser extends UrlLauncherPlatform {
  _Browser(this.opened);
  final List<String> opened;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

void main() {
  final query = SearchQuery(month: DateTime(2027, 4), adults: 2, children: 1, cabin: Cabin.business);

  for (final language in ['en', 'fr', 'ar']) {
    testWidgets('a round trip is booked on the airline website ($language)', (tester) async {
      final s = S(language);
      final opened = <String>[];
      final bodies = <Map<String, dynamic>>[];
      Uri? returnsUrl;
      var links = <Map<String, dynamic>>[
        {'id': 'abc', 'airline': 'Royal Air Maroc', 'price': 1480, 'currency': 'MAD', 'part': null}
      ];
      UrlLauncherPlatform.instance = _Browser(opened);

      final app = await openApp(tester, {'language': language, 'refreshToken': 'old'}, (request) async {
        switch (request.url.path) {
          case '/api/mobile/auth/refresh':
            return http.Response(jsonEncode(tokens), 200);
          case '/api/flights/return-options':
            returnsUrl = request.url;
            return http.Response(jsonEncode([_flight('CDG', 'CMN', '2027-04-16', isReturn: true)]), 200);
          case '/api/mobile/flights/booking':
            bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
            return http.Response(jsonEncode(links), 200);
        }
        return http.Response('', 204);
      });
      app.navigator.currentState!.push(MaterialPageRoute<void>(
          builder: (_) => OfferScreen(Offer.fromJson(_flight('CMN', 'CDG', '2027-04-10')), query)));
      await tester.pumpAndSettle();
      final book = find.text(s('bookWith', 'Royal Air Maroc'));
      expect(book, findsNothing); // The airline needs both flights.

      await tester.tap(find.text(s('showReturns')));
      await tester.pumpAndSettle();
      expect(returnsUrl!.queryParameters, containsPair('adults', '2'));
      expect(returnsUrl!.queryParameters, containsPair('cabin', 'Business'));
      await tester.ensureVisible(find.byType(OfferCard).last);
      await tester.tap(find.byType(OfferCard).last);
      await tester.pumpAndSettle();

      expect(bodies, isEmpty); // Nothing is spent before the tap.
      await tester.tap(book);
      await tester.pumpAndSettle();
      expect(bodies.single, {
        'bookingToken': 'booking', 'origin': 'CMN', 'destination': 'CDG', 'departDate': '2027-04-10',
        'returnDate': '2027-04-16', 'adults': 2, 'children': 1, 'cabin': 'Business', 'currency': 'MAD',
      });
      expect(opened, ['https://example.test/book/abc']);

      links = [
        {'id': 'one', 'airline': 'Air France', 'price': 800, 'currency': 'MAD', 'part': 'Departing'},
        {'id': 'two', 'airline': 'Iberia', 'price': 700, 'currency': 'MAD', 'part': 'Returning'},
      ];
      await tester.tap(book);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Iberia'));
      await tester.pumpAndSettle();
      expect(opened.last, 'https://example.test/book/two');

      links = [];
      await tester.tap(book);
      await tester.pumpAndSettle();
      expect(find.text(s('noAirlineLink')), findsOneWidget);
      expect(opened, hasLength(2));
      expect(tester.takeException(), isNull);
    });
  }
}
