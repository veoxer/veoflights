import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'models.dart';

/// [message] comes from the server in the user's language; [code] is 'network' when it was not reached.
class ApiException implements Exception {
  const ApiException(this.code, [this.message]);
  final String code;
  final String? message;

  @override
  String toString() => 'ApiException($code)';
}

/// Keeps values in the iOS Keychain and in Android encrypted storage.
class SecureStore {
  const SecureStore();
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      // The Android key can be lost after a restore to another phone; the user signs in again.
      await _storage.deleteAll();
      return null;
    }
  }

  Future<void> write(String key, String? value) =>
      value == null ? _storage.delete(key: key) : _storage.write(key: key, value: value);
}

class Api {
  Api({required String baseUrl, http.Client? client, this.store = const SecureStore()})
      : _base = Uri.parse(baseUrl),
        _client = client ?? http.Client();

  final Uri _base;
  final http.Client _client;
  final SecureStore store;

  String language = 'en';
  void Function()? onSignedOut;

  String? _accessToken, _refreshToken;
  DateTime _expiresAt = DateTime(0);
  Future<void>? _refreshing;

  bool get isSignedIn => _refreshToken != null;

  Future<void> restore() async => _refreshToken = await store.read('refreshToken');

  Future<void> login(String email, String password, [String? code]) async {
    final json = await _send('POST', '/api/mobile/auth/login',
        body: {'email': email, 'password': password, if (code != null) 'twoFactorCode': code});
    await _saveTokens(json as Map<String, dynamic>);
  }

  Future<void> logout() async {
    _accessToken = _refreshToken = null;
    await store.write('refreshToken', null);
    onSignedOut?.call();
  }

  Future<Profile> profile() async => Profile.fromJson(await _get('/api/mobile/me'));
  Future<void> setLanguage(String value) => _authorized('PUT', '/api/mobile/me/culture', body: {'culture': value});

  Future<List<Place>> places(String text) async => [
        for (final item in await _authorized('GET', '/api/locations/suggest', query: {'q': text}) as List)
          Place.fromJson(item as Map<String, dynamic>)
      ];

  Future<FareCalendar> calendar(SearchQuery query) async =>
      FareCalendar.fromJson(await _post('/api/mobile/flights/calendar', query.toJson()) as Map<String, dynamic>);

  Future<List<Offer>> search(SearchQuery query) async =>
      _offers(await _post('/api/mobile/flights/search', query.toJson()));

  Future<List<Offer>> returnFlights(Offer outbound) async =>
      _offers(await _authorized('GET', '/api/flights/return-options', query: {
        'departureToken': outbound.departureToken!,
        'currency': outbound.currency,
        'departureId': outbound.origin,
        'arrivalId': outbound.destination,
        'outboundDate': isoDate(outbound.departDate),
        if (outbound.returnDate != null) 'returnDate': isoDate(outbound.returnDate!),
      }));

  Future<List<PriceAlert>> alerts() async => [
        for (final item in await _authorized('GET', '/api/mobile/alerts') as List)
          PriceAlert.fromJson(item as Map<String, dynamic>)
      ];

  Future<void> createAlert(SearchQuery query, {double? maxPrice, double? minPrice}) =>
      _post('/api/mobile/alerts', {'search': query.toJson(), 'maxPrice': maxPrice, 'minPrice': minPrice});

  Future<PriceAlert> toggleAlert(int id) async =>
      PriceAlert.fromJson(await _post('/api/mobile/alerts/$id/toggle') as Map<String, dynamic>);

  Future<void> deleteAlert(int id) => _authorized('DELETE', '/api/mobile/alerts/$id');

  Future<void> registerDevice(String token, String platform) =>
      _post('/api/mobile/devices', {'token': token, 'platform': platform});
  Future<void> unregisterDevice(String token, String platform) =>
      _post('/api/mobile/devices/unregister', {'token': token, 'platform': platform});
  Future<void> sendTestPush() => _post('/api/mobile/devices/test');

  static List<Offer> _offers(Object? json) =>
      [for (final item in json as List) Offer.fromJson(item as Map<String, dynamic>)];

  Future<Map<String, dynamic>> _get(String path) async => await _authorized('GET', path) as Map<String, dynamic>;
  Future<Object?> _post(String path, [Object? body]) => _authorized('POST', path, body: body);

  Future<Object?> _authorized(String method, String path, {Map<String, String>? query, Object? body}) async {
    if (_accessToken == null || DateTime.now().isAfter(_expiresAt)) await _refresh();
    try {
      return await _send(method, path, query: query, body: body, token: _accessToken);
    } on ApiException catch (error) {
      if (error.code != 'unauthorized') rethrow;
      await _refresh();
      return _send(method, path, query: query, body: body, token: _accessToken);
    }
  }

  /// Requests that need a new token at the same time share one refresh.
  Future<void> _refresh() => _refreshing ??= _refreshTokens().whenComplete(() => _refreshing = null);

  Future<void> _refreshTokens() async {
    final token = _refreshToken;
    if (token == null) throw const ApiException('unauthorized');
    try {
      final json = await _send('POST', '/api/mobile/auth/refresh', body: {'refreshToken': token});
      await _saveTokens(json as Map<String, dynamic>);
    } on ApiException catch (error) {
      // Only a refusal ends the session; being offline does not.
      if (error.code == 'LoginExpired' && token == _refreshToken) await logout();
      rethrow;
    }
  }

  Future<void> _saveTokens(Map<String, dynamic> json) async {
    _accessToken = json['accessToken'] as String;
    _refreshToken = json['refreshToken'] as String;
    _expiresAt = DateTime.now().add(Duration(seconds: (json['expiresIn'] as num).toInt() - 60));
    await store.write('refreshToken', _refreshToken);
  }

  Future<Object?> _send(String method, String path, {Map<String, String>? query, Object? body, String? token}) async {
    final request = http.Request(method, _base.replace(path: path, queryParameters: query))
      ..headers['Accept'] = 'application/json'
      ..headers['Accept-Language'] = language;
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      // A live fare search can take a while.
      response = await _client.send(request).then(http.Response.fromStream).timeout(const Duration(seconds: 60));
    } on Exception {
      throw const ApiException('network');
    }

    Object? json;
    try {
      json = response.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ApiException('server');
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return json;
    if (json is Map && json['error'] is String) throw ApiException(json['error'] as String, json['message'] as String?);
    throw ApiException(response.statusCode == 401 ? 'unauthorized' : 'server');
  }
}
