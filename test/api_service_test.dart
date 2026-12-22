import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:digital_society/api_service.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ApiService.logout();
    await ApiService.resetServerUrl();
    ApiService.onSessionExpired = null;
    ApiService.resetClient();
  });

  test('login persists token and restoreSession validates via /me', () async {
    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/login' && req.method == 'POST') {
          return http.Response(
            jsonEncode({
              'access_token': 'jwt-token-123',
              'token_type': 'bearer',
              'user': {
                'houseno': 'A101',
                'familyname': 'Sharma',
                'role': 'member',
                'must_change_password': false,
              },
            }),
            200,
          );
        }
        if (req.url.path == '/me' && req.method == 'GET') {
          expect(req.headers['Authorization'], 'Bearer jwt-token-123');
          return http.Response(
            jsonEncode({
              'houseno': 'A101',
              'familyname': 'Sharma Updated',
              'role': 'member',
              'must_change_password': false,
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      }),
    );

    final loggedIn = await ApiService.login('a101', 'pass123');
    expect(loggedIn.houseno, 'A101');
    expect(ApiService.authToken, 'jwt-token-123');

    final restored = await ApiService.restoreSession();
    expect(restored, isNotNull);
    expect(restored!.familyname, 'Sharma Updated');
  });

  test('401 on authenticated request clears session and calls onSessionExpired',
      () async {
    bool expiredTriggered = false;
    ApiService.onSessionExpired = () => expiredTriggered = true;

    ApiService.setClientForTesting(
      MockClient((req) async {
        if (req.url.path == '/login') {
          return http.Response(
            jsonEncode({
              'access_token': 'expired-token',
              'user': {
                'houseno': 'C001',
                'familyname': 'Chairman',
                'role': 'chairman',
                'must_change_password': true,
              },
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({'detail': 'Session expired. Please sign in again.'}),
          401,
        );
      }),
    );

    await ApiService.login('C001', 'chairman123');
    expect(ApiService.authToken, 'expired-token');

    await expectLater(
      ApiService.getNotices(),
      throwsA(isA<ApiException>().having((e) => e.isUnauthorized, 'unauth', true)),
    );
    expect(expiredTriggered, isTrue);
    expect(ApiService.authToken, isNull);
  });

  test('setServerUrl validates scheme and strips trailing slash', () async {
    await expectLater(
      ApiService.setServerUrl('not-a-url'),
      throwsA(isA<ApiException>()),
    );

    await ApiService.setServerUrl('http://192.168.1.50:8000/');
    expect(ApiService.baseUrl, 'http://192.168.1.50:8000');
  });

  test('delete checks non-2xx error responses', () async {
    ApiService.setClientForTesting(
      MockClient(
        (_) async => http.Response(
          jsonEncode({'detail': 'Notice not found'}),
          404,
        ),
      ),
    );

    await expectLater(
      ApiService.deleteNotice(999),
      throwsA(
        isA<ApiException>().having((e) => e.message, 'message', 'Notice not found'),
      ),
    );
  });
}
