import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rumahpoint/features/auth/data/datasources/auth_remote_datasource.dart';

import 'support/stub_http_adapter.dart';

/// Adapter yang selalu gagal di level koneksi, meniru salah alamat/port mati.
class _GagalKoneksi implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    throw DioException.connectionError(
      requestOptions: options,
      reason: 'uji koneksi',
    );
  }
}

void main() {
  test('galat koneksi memberi petunjuk memeriksa internet', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://10.0.2.2:8085'))
      ..httpClientAdapter = _GagalKoneksi();
    final datasource = AuthRemoteDatasource(dio: dio);

    await expectLater(
      datasource.login(email: 'a@b.co', password: 'salahsalah'),
      throwsA(
        isA<AuthApiException>().having(
          (e) => e.message,
          'message',
          contains('Periksa koneksi internetmu'),
        ),
      ),
    );
  });

  for (final status in [404, 405]) {
    test(
      'HTTP $status pada Google dijelaskan sebagai fitur belum tersedia',
      () async {
        final dio = Dio(BaseOptions(baseUrl: 'https://rumahpoint.example.com'))
          ..httpClientAdapter = StubHttpAdapter((options) {
            expect(options.path, '/auth/google');
            return ResponseBody.fromString(
              '<html><h1>Not Found</h1></html>',
              status,
              headers: {
                Headers.contentTypeHeader: ['text/html'],
              },
            );
          });
        final datasource = AuthRemoteDatasource(dio: dio);

        await expectLater(
          datasource.loginWithGoogle(idToken: 'token-uji'),
          throwsA(
            isA<AuthApiException>()
                .having((e) => e.statusCode, 'statusCode', status)
                .having(
                  (e) => e.message,
                  'message',
                  'Fitur ini belum tersedia sementara. Coba lagi nanti.',
                ),
          ),
        );
      },
    );
  }

  test('HTTP 503 dijelaskan sebagai masalah layanan akun', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://rumahpoint.example.com'))
      ..httpClientAdapter = StubHttpAdapter((_) {
        return ResponseBody.fromString(
          '<html>Service Unavailable</html>',
          503,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          },
        );
      });
    final datasource = AuthRemoteDatasource(dio: dio);

    await expectLater(
      datasource.loginWithGoogle(idToken: 'token-uji'),
      throwsA(
        isA<AuthApiException>().having(
          (e) => e.message,
          'message',
          'Layanan akun sedang bermasalah. Coba lagi nanti.',
        ),
      ),
    );
  });

  test('pesan validasi dan kode dari server tetap terbaca', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://rumahpoint.example.com'))
      ..httpClientAdapter = StubHttpAdapter((_) {
        return ResponseBody.fromString(
          jsonEncode({'error': 'Kode verifikasi salah.', 'code': 'kode_salah'}),
          400,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
    final datasource = AuthRemoteDatasource(dio: dio);

    await expectLater(
      datasource.verifyEmail(email: 'akun@example.com', code: '123456'),
      throwsA(
        isA<AuthApiException>()
            .having((e) => e.message, 'message', 'Kode verifikasi salah.')
            .having((e) => e.code, 'code', 'kode_salah'),
      ),
    );
  });

  test('batas percobaan tetap membawa waktu tunggu dari server', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://rumahpoint.example.com'))
      ..httpClientAdapter = StubHttpAdapter((_) {
        return ResponseBody.fromString(
          jsonEncode({'error': 'Terlalu banyak percobaan.'}),
          429,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
            'retry-after': ['60'],
          },
        );
      });
    final datasource = AuthRemoteDatasource(dio: dio);

    await expectLater(
      datasource.login(email: 'akun@example.com', password: 'salahsalah'),
      throwsA(
        isA<AuthApiException>().having(
          (e) => e.message,
          'message',
          'Terlalu banyak percobaan. (coba lagi dalam 60 detik)',
        ),
      ),
    );
  });

  for (final type in [
    DioExceptionType.connectionTimeout,
    DioExceptionType.receiveTimeout,
    DioExceptionType.sendTimeout,
  ]) {
    test('$type dijelaskan sebagai respons lambat', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://rumahpoint.example.com'))
        ..httpClientAdapter = StubHttpAdapter((options) {
          throw DioException(requestOptions: options, type: type);
        });
      final datasource = AuthRemoteDatasource(dio: dio);

      await expectLater(
        datasource.login(email: 'a@b.co', password: 'salahsalah'),
        throwsA(
          isA<AuthApiException>().having(
            (e) => e.message,
            'message',
            'RumahPoint terlalu lama merespons. Coba lagi.',
          ),
        ),
      );
    });
  }
}
