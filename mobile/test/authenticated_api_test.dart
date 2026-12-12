import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rumahpoint/features/auth/data/services/authenticated_api.dart';
import 'package:rumahpoint/features/auth/domain/entities/auth_session.dart';
import 'package:rumahpoint/features/auth/domain/repositories/session_access.dart';
import 'package:rumahpoint/features/user/domain/entities/user.dart';

import 'support/stub_http_adapter.dart';

AuthSession _session(String token) => AuthSession(
  user: const User(id: '7', nama: 'Ayu', email: 'ayu@example.id'),
  accessToken: token,
  refreshToken: 'refresh-$token',
  familyId: 'family-7',
  accessExpiresAt: DateTime.utc(2030),
);

class _Sessions implements SessionAccess {
  AuthSession value = _session('old');
  int refreshes = 0;
  String? invalidatedToken;

  @override
  Future<AuthSession?> sessionForRequest({bool forceRefresh = false}) async {
    if (forceRefresh) {
      refreshes++;
      value = _session('fresh');
    }
    return value;
  }

  @override
  Future<void> invalidateSession({String? expectedAccessToken}) async {
    invalidatedToken = expectedAccessToken;
  }
}

void main() {
  test('401 refreshes once and retries with the new access token', () async {
    final sessions = _Sessions();
    final seen = <String?>[];
    var calls = 0;
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
      ..httpClientAdapter = StubHttpAdapter((options) {
        calls++;
        seen.add(options.headers['Authorization'] as String?);
        if (calls == 1) {
          throw DioException(
            requestOptions: options,
            response: Response(requestOptions: options, statusCode: 401),
          );
        }
        return ResponseBody.fromString('{"ok":true}', 200, headers: {Headers.contentTypeHeader: ['application/json']});
      });

    final result = await AuthenticatedApi(sessions, dio: dio).post(
      '/account/sync',
      const {},
      owner: 'id:7',
    );

    expect(result['ok'], true);
    expect(calls, 2);
    expect(sessions.refreshes, 1);
    expect(seen, ['Bearer old', 'Bearer fresh']);
    expect(sessions.invalidatedToken, isNull);
  });

  test('final 401 expires only the access token used by the retry', () async {
    final sessions = _Sessions();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
      ..httpClientAdapter = StubHttpAdapter((options) {
        throw DioException(
          requestOptions: options,
          response: Response(requestOptions: options, statusCode: 401),
        );
      });

    await expectLater(
      AuthenticatedApi(sessions, dio: dio).post(
        '/account/sync',
        const {},
        owner: 'id:7',
      ),
      throwsA(isA<SessionExpired>()),
    );
    expect(sessions.refreshes, 1);
    expect(sessions.invalidatedToken, 'fresh');
  });

  test('refuses to send a request for a different account owner', () async {
    final sessions = _Sessions();
    var calls = 0;
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
      ..httpClientAdapter = StubHttpAdapter((options) {
        calls++;
        return ResponseBody.fromString('{}', 200);
      });

    await expectLater(
      AuthenticatedApi(sessions, dio: dio).post(
        '/account/sync',
        const {},
        owner: 'id:8',
      ),
      throwsA(isA<SessionExpired>()),
    );
    expect(calls, 0);
  });
}
