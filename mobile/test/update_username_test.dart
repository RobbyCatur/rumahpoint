import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rumahpoint/core/failures.dart';
import 'package:rumahpoint/core/storage_keys.dart';
import 'package:rumahpoint/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:rumahpoint/features/auth/data/models/auth_session_model.dart';
import 'package:rumahpoint/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:rumahpoint/features/auth/data/services/google_sign_in_service.dart';

import 'support/stub_http_adapter.dart';

class _InMemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> data = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => data[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      data.remove(key);
    } else {
      data[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => data.remove(key);
}

ResponseBody _jsonResponse(Map<String, dynamic> body, int status) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  test(
    'updateUsername mengirim PATCH /auth/profile, menyimpan ke storage, dan menjaga refreshToken',
    () async {
      final storage = _InMemorySecureStorage();
      final awal = AuthSessionModel.fromApiJson({
        'user': {'id': 7, 'username': 'ratna', 'email': 'ratna@example.com'},
        'access_token': 'akses-1',
        'expires_in': 900,
        'refresh_token': 'refresh-1',
        'family_id': 'fam-1',
      });
      storage.data[StorageKeys.authSession] = jsonEncode(awal.toStorageJson());

      String? method;
      String? path;
      String? authHeader;
      dynamic body;

      final dio = Dio(BaseOptions(baseUrl: 'https://rumahpoint.example.com'))
        ..httpClientAdapter = StubHttpAdapter((options) {
          method = options.method;
          path = options.path;
          authHeader = options.headers['Authorization'] as String?;
          body = options.data;
          return _jsonResponse({
            'user': {
              'id': 7,
              'username': 'ratna.baru',
              'email': 'ratna@example.com',
            },
            'token_type': 'Bearer',
            'access_token': 'akses-2',
            'expires_in': 900,
            'access_kedaluarsa': '2026-12-17 03:00:00',
          }, 200);
        });

      final repo = AuthRepositoryImpl(
        AuthRemoteDatasource(dio: dio),
        storage,
        GoogleSignInService(),
      );

      final result = await repo.updateUsername(username: 'ratna.baru');

      expect(result.failure, isNull);
      expect(method, 'PATCH');
      expect(path, '/auth/profile');
      expect(authHeader, 'Bearer akses-1');
      expect(body, {'username': 'ratna.baru'});
      expect(result.session!.user.nama, 'ratna.baru');
      expect(result.session!.accessToken, 'akses-2');
      expect(result.session!.refreshToken, 'refresh-1');
      expect(result.session!.familyId, 'fam-1');

      final saved = AuthSessionModel.fromStorageJson(
        jsonDecode(storage.data[StorageKeys.authSession]!)
            as Map<String, dynamic>,
      );
      expect(saved.user.nama, 'ratna.baru');
      expect(saved.accessToken, 'akses-2');
      expect(saved.refreshToken, 'refresh-1');
      expect(saved.familyId, 'fam-1');
    },
  );

  test(
    'updateUsername melakukan retry 1x via /auth/refresh saat menerima 401',
    () async {
      final storage = _InMemorySecureStorage();
      final awal = AuthSessionModel.fromApiJson({
        'user': {'id': 7, 'username': 'ratna', 'email': 'ratna@example.com'},
        'access_token': 'akses-kedaluarsa',
        'expires_in': 60,
        'refresh_token': 'refresh-1',
        'family_id': 'fam-1',
      });
      storage.data[StorageKeys.authSession] = jsonEncode(awal.toStorageJson());

      final calls = <String>[];
      var patchAttempt = 0;

      final dio = Dio(BaseOptions(baseUrl: 'https://rumahpoint.example.com'))
        ..httpClientAdapter = StubHttpAdapter((options) {
          calls.add('${options.method} ${options.path}');
          if (options.path == '/auth/profile') {
            patchAttempt++;
            if (patchAttempt == 1) {
              expect(
                options.headers['Authorization'],
                'Bearer akses-kedaluarsa',
              );
              throw DioException(
                requestOptions: options,
                response: Response(
                  requestOptions: options,
                  statusCode: 401,
                  data: {'error': 'token kedaluarsa'},
                ),
              );
            }
            expect(options.headers['Authorization'], 'Bearer akses-segar');
            return _jsonResponse({
              'user': {
                'id': 7,
                'username': 'Ratna',
                'email': 'ratna@example.com',
              },
              'token_type': 'Bearer',
              'access_token': 'akses-pasca-ubah',
              'expires_in': 900,
            }, 200);
          }
          if (options.path == '/auth/refresh') {
            expect(options.data, {'refresh_token': 'refresh-1'});
            return _jsonResponse({
              'user': {
                'id': 7,
                'username': 'ratna',
                'email': 'ratna@example.com',
              },
              'token_type': 'Bearer',
              'access_token': 'akses-segar',
              'expires_in': 900,
              'refresh_token': 'refresh-2',
              'family_id': 'fam-1',
            }, 200);
          }
          throw StateError('Path tak terduga: ${options.path}');
        });

      final repo = AuthRepositoryImpl(
        AuthRemoteDatasource(dio: dio),
        storage,
        GoogleSignInService(),
      );

      final result = await repo.updateUsername(username: 'Ratna');

      expect(result.failure, isNull);
      expect(calls, [
        'PATCH /auth/profile',
        'POST /auth/refresh',
        'PATCH /auth/profile',
      ]);
      expect(result.session!.user.nama, 'Ratna');
      expect(result.session!.accessToken, 'akses-pasca-ubah');
      expect(result.session!.refreshToken, 'refresh-2');

      final saved = AuthSessionModel.fromStorageJson(
        jsonDecode(storage.data[StorageKeys.authSession]!)
            as Map<String, dynamic>,
      );
      expect(saved.user.nama, 'Ratna');
      expect(saved.refreshToken, 'refresh-2');
    },
  );

  for (final kasus in [
    (status: 400, error: 'username 3-30 karakter: huruf, angka, titik, garis bawah, dasbor'),
    (status: 409, error: 'username sudah terdaftar'),
  ]) {
    test(
      'updateUsername memetakan HTTP ${kasus.status} menjadi NetworkFailure dengan pesan server',
      () async {
        final storage = _InMemorySecureStorage();
        final awal = AuthSessionModel.fromApiJson({
          'user': {'id': 7, 'username': 'ratna', 'email': 'ratna@example.com'},
          'access_token': 'akses-1',
          'expires_in': 900,
          'refresh_token': 'refresh-1',
          'family_id': 'fam-1',
        });
        storage.data[StorageKeys.authSession] = jsonEncode(awal.toStorageJson());

        final dio = Dio(BaseOptions(baseUrl: 'https://rumahpoint.example.com'))
          ..httpClientAdapter = StubHttpAdapter((options) {
            throw DioException(
              requestOptions: options,
              response: Response(
                requestOptions: options,
                statusCode: kasus.status,
                data: {'error': kasus.error},
              ),
            );
          });

        final repo = AuthRepositoryImpl(
          AuthRemoteDatasource(dio: dio),
          storage,
          GoogleSignInService(),
        );

        final result = await repo.updateUsername(username: 'budi');

        expect(result.session, isNull);
        expect(
          result.failure,
          isA<NetworkFailure>().having(
            (f) => f.message,
            'message',
            kasus.error,
          ),
        );
        final saved = AuthSessionModel.fromStorageJson(
          jsonDecode(storage.data[StorageKeys.authSession]!)
              as Map<String, dynamic>,
        );
        expect(saved.user.nama, 'ratna');
      },
    );
  }

  test(
    'updateUsername tanpa sesi aktif mengembalikan session_expired',
    () async {
      final storage = _InMemorySecureStorage();
      final dio = Dio(BaseOptions(baseUrl: 'https://rumahpoint.example.com'))
        ..httpClientAdapter = StubHttpAdapter((options) {
          throw StateError('Tidak boleh mengirim request tanpa sesi');
        });

      final repo = AuthRepositoryImpl(
        AuthRemoteDatasource(dio: dio),
        storage,
        GoogleSignInService(),
      );

      final result = await repo.updateUsername(username: 'ratna_baru');
      expect(result.session, isNull);
      expect(
        result.failure,
        isA<LocalFailure>().having((f) => f.code, 'code', 'session_expired'),
      );
    },
  );
}
