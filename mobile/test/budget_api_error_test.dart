import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rumahpoint/features/budget/data/datasources/budget_remote_datasource.dart';
import 'package:rumahpoint/features/budget/data/repositories/budget_repository_impl.dart';

import 'support/stub_http_adapter.dart';

BudgetRepositoryImpl _repository(StubHttpAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'https://ml.example.com'))
    ..httpClientAdapter = adapter;
  return BudgetRepositoryImpl(BudgetRemoteDatasource(dio: dio));
}

void main() {
  for (final status in [404, 405]) {
    test('HTTP $status tidak keliru dianggap koneksi internet putus', () async {
      final repository = _repository(
        StubHttpAdapter((_) {
          return ResponseBody.fromString(
            '<html><h1>Not Found</h1></html>',
            status,
            headers: {
              Headers.contentTypeHeader: ['text/html'],
            },
          );
        }),
      );

      final response = await repository.recommend(
        budget: 500000000,
        lokasi: 'Bekasi',
      );

      expect(response.result, isNull);
      expect(
        response.failure?.message,
        'Fitur pencarian budget belum tersedia sementara. Coba lagi nanti.',
      );
    });
  }

  test('HTTP 503 dijelaskan sebagai masalah layanan rekomendasi', () async {
    final repository = _repository(
      StubHttpAdapter((_) {
        return ResponseBody.fromString(
          '<html>Service Unavailable</html>',
          503,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          },
        );
      }),
    );

    final response = await repository.recommend(
      budget: 500000000,
      lokasi: 'Bekasi',
    );

    expect(
      response.failure?.message,
      'Layanan rekomendasi sedang bermasalah. Coba lagi nanti.',
    );
  });

  test('pesan validasi JSON tetap ditampilkan', () async {
    final repository = _repository(
      StubHttpAdapter((_) {
        return ResponseBody.fromString(
          jsonEncode({'error': 'Luas tanah harus lebih dari nol.'}),
          400,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }),
    );

    final response = await repository.recommend(
      budget: 500000000,
      lokasi: 'Bekasi',
    );

    expect(response.failure?.message, 'Luas tanah harus lebih dari nol.');
  });

  test('galat koneksi meminta pengguna memeriksa koneksi', () async {
    final repository = _repository(
      StubHttpAdapter((options) {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'uji koneksi',
        );
      }),
    );

    final response = await repository.recommend(
      budget: 500000000,
      lokasi: 'Bekasi',
    );

    expect(
      response.failure?.message,
      'Tidak bisa menghubungi layanan rekomendasi. Periksa koneksi lalu coba lagi.',
    );
  });

  for (final type in [
    DioExceptionType.connectionTimeout,
    DioExceptionType.receiveTimeout,
    DioExceptionType.sendTimeout,
  ]) {
    test('$type dijelaskan sebagai respons lambat', () async {
      final repository = _repository(
        StubHttpAdapter((options) {
          throw DioException(requestOptions: options, type: type);
        }),
      );

      final response = await repository.recommend(
        budget: 500000000,
        lokasi: 'Bekasi',
      );

      expect(
        response.failure?.message,
        'Layanan rekomendasi terlalu lama merespons. Coba lagi.',
      );
    });
  }

  test(
    'permintaan budget meneruskan detail dan membaca hasil JSON server',
    () async {
      final repository = _repository(
        StubHttpAdapter((options) {
          expect(
            options.uri,
            Uri.parse('https://ml.example.com/recommend-budget'),
          );
          expect(options.method, 'POST');
          expect(options.data, {
            'budget': 500000000,
            'lokasi': 'Bekasi',
            'luas_m2': 100.5,
            'luas_bangunan': 80.0,
            'jumlah_kamar': 3,
            'jumlah_kamar_mandi': 2,
            'usia_bangunan': 10,
          });
          return ResponseBody.fromString(
            jsonEncode({
              'mode': 'tepat',
              'budget': 500000000,
              'lokasi': 'Bekasi',
              'provinsi': 'Jawa Barat',
              'cukup_data': true,
              'profil': {'n': 200},
              'prediksi': {
                'estimasi_harga_rupiah': 550000000,
                'estimasi_harga_string': 'Rp 550 Juta',
                'selisih': 50000000,
                'selisih_persen': 10.0,
                'posisi': 'di_atas',
                'spesifikasi': {
                  'luas_m2': 100.5,
                  'luas_bangunan': 80.0,
                  'jumlah_kamar': 3,
                  'jumlah_kamar_mandi': 2,
                  'usia_bangunan': 10,
                },
              },
            }),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }),
      );

      final response = await repository.recommend(
        budget: 500000000,
        lokasi: 'Bekasi',
        luasM2: 100.5,
        luasBangunan: 80,
        jumlahKamar: 3,
        jumlahKamarMandi: 2,
        usiaBangunan: 10,
      );

      expect(response.failure, isNull);
      expect(response.result?.modeTepat, isTrue);
      expect(response.result?.prediksi?.estimasiHarga, 550000000);
      expect(response.result?.prediksi?.selisih, 50000000);
      expect(response.result?.prediksi?.spesifikasi.luasM2, 100.5);
    },
  );
}
