import 'dart:convert';

import 'package:flight_scanner/api.dart';
import 'package:flight_scanner/models.dart';
import 'package:flight_scanner/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'fakes.dart';

void main() {
  test('requests that start together share one token refresh', () async {
    var refreshes = 0;
    final api = Api(
        baseUrl: 'https://example.test',
        store: MemoryStore({'refreshToken': 'old'}),
        client: MockClient((request) async {
          if (request.url.path.endsWith('/refresh')) {
            refreshes++;
            return http.Response(jsonEncode(tokens), 200);
          }
          expect(request.headers['Authorization'], 'Bearer access');
          return http.Response('[]', 200);
        }));
    await api.restore();
    await Future.wait([api.alerts(), api.alerts(), api.places('cas')]);
    expect(refreshes, 1);
    expect(await api.store.read('refreshToken'), 'refresh');
  });

  test('a refused refresh signs out, being offline does not', () async {
    var offline = true;
    var signedOut = 0;
    final api = Api(
        baseUrl: 'https://example.test',
        store: MemoryStore({'refreshToken': 'old'}),
        client: MockClient((request) async => offline
            ? throw http.ClientException('offline')
            : http.Response('{"error":"LoginExpired","message":"Expired"}', 401)))
      ..onSignedOut = () => signedOut++;
    await api.restore();
    await expectLater(api.alerts(), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'network')));
    expect(api.isSignedIn, isTrue);
    offline = false;
    await expectLater(api.alerts(), throwsA(isA<ApiException>()));
    expect(api.isSignedIn, isFalse);
    expect(signedOut, 1);
    expect(await api.store.read('refreshToken'), isNull);
  });

  test('a rejected access token is renewed once and the request repeated', () async {
    var calls = 0;
    final api = Api(
        baseUrl: 'https://example.test',
        store: MemoryStore({'refreshToken': 'old'}),
        client: MockClient((request) async {
          if (request.url.path.endsWith('/refresh')) return http.Response(jsonEncode(tokens), 200);
          return ++calls == 1 ? http.Response('', 401) : http.Response('[]', 200);
        }));
    await api.restore();
    expect(await api.alerts(), isEmpty);
    expect(calls, 2);
  });

  test('a month search sends the month and no dates', () {
    const cmn = Place(type: 'Airport', code: 'CMN', name: 'Casablanca');
    const par = Place(type: 'City', code: 'PAR', name: 'Paris');
    final query = SearchQuery(origin: cmn, destination: par, month: DateTime(2027, 3), cabin: Cabin.premiumEconomy);
    final json = query.toJson();
    expect(json, containsPair('month', 3));
    expect(json, containsPair('stayDays', 7));
    expect(json, containsPair('cabin', 'PremiumEconomy'));
    expect(json.containsKey('departDate'), isFalse);

    final day = query.withMaxStops(0).forDay(march.fares.first).toJson();
    expect(day, containsPair('departDate', '2027-03-01'));
    expect(day, containsPair('returnDate', '2027-03-08'));
    expect(day, containsPair('maxStops', 0));
    expect(day.containsKey('month'), isFalse);
  });

  test('durations over a day are read', () {
    expect(parseDuration('02:30:00'), const Duration(hours: 2, minutes: 30));
    expect(parseDuration('1.02:05:00'), const Duration(days: 1, hours: 2, minutes: 5));
  });

  test('only https booking links are kept', () {
    Offer offer(String url) =>
        Offer.fromJson({'departDate': '2027-03-01', 'price': 10, 'currency': 'MAD', 'bookingUrl': url});
    expect(offer('https://www.google.com/travel').bookingUri, isNotNull);
    expect(offer('#').bookingUri, isNull);
    expect(offer('javascript:alert(1)').bookingUri, isNull);
  });

  test('every language has every text', () {
    for (final language in S.languages.keys) {
      expect(S.keysOf(language), S.keysOf('en'), reason: language);
    }
  });
}
