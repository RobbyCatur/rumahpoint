import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rumahpoint/features/auth/data/datasources/auth_remote_datasource.dart';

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
  test('galat koneksi menyebut alamat backend yang dituju', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://10.0.2.2:8085'))
      ..httpClientAdapter = _GagalKoneksi();
    final datasource = AuthRemoteDatasource(dio: dio);

    await expectLater(
      datasource.login(email: 'a@b.co', password: 'salahsalah'),
      throwsA(
        isA<AuthApiException>().having(
          (e) => e.message,
          'message',
          contains('http://10.0.2.2:8085'),
        ),
      ),
    );
  });
}
