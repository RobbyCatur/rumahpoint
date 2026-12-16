import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rumahpoint/features/prediction/data/datasources/prediction_remote_datasource.dart';

import 'support/stub_http_adapter.dart';

void main() {
  test('payload /predict tidak mengirim usia bangunan', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://ml.example.com'))
      ..httpClientAdapter = StubHttpAdapter((options) {
        expect(options.path, '/predict');
        expect(options.method, 'POST');
        final payload = Map<String, dynamic>.from(options.data as Map);
        expect(payload, {
          'luas_m2': 100.0,
          'luas_bangunan': 80.0,
          'jumlah_kamar': 3,
          'jumlah_kamar_mandi': 2,
          'lokasi': 'Bekasi',
        });
        return ResponseBody.fromString(
          jsonEncode({'ok': true}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
    final datasource = PredictionRemoteDatasource(dio: dio);

    final response = await datasource.predict(
      luasM2: 100,
      luasBangunan: 80,
      jumlahKamar: 3,
      jumlahKamarMandi: 2,
      lokasi: 'Bekasi',
    );

    expect(response, {'ok': true});
  });
}
