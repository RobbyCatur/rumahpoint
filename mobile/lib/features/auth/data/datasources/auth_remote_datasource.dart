import 'package:dio/dio.dart';

import '../../../../core/api_config.dart';

/// Kegagalan yang membawa pesan siap tampil dari backend.
class AuthApiException implements Exception {
  const AuthApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;
}

/// Akses HTTP ke endpoint auth backend web. Hanya layer data yang menyentuh
/// Dio; token tidak pernah dicetak ke log.
class AuthRemoteDatasource {
  AuthRemoteDatasource({Dio? dio, String? baseUrl})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl ?? apiBaseUrl,
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 20),
                contentType: Headers.jsonContentType,
              ),
            );

  final Dio _dio;

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) =>
      _post('/auth/login', {
        'email': email,
        'password': password,
      });

  Future<Map<String, dynamic>> register({
    required String username,
    required String email,
    required String password,
  }) =>
      _post('/auth/register', {
        'username': username,
        'email': email,
        'password': password,
      });

  Future<Map<String, dynamic>> refresh(String refreshToken) =>
      _post('/auth/refresh', {'refresh_token': refreshToken});

  /// Logout idempoten; kegagalan jaringan tidak boleh menahan user di aplikasi.
  Future<void> logout(String refreshToken) async {
    try {
      await _dio.post('/auth/logout', data: {'refresh_token': refreshToken});
    } on DioException {
      // Sesi lokal tetap dibersihkan oleh repository.
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> data,
  ) async {
    try {
      final resp = await _dio.post(path, data: data);
      final body = resp.data;
      if (body is Map) return Map<String, dynamic>.from(body);
      throw const AuthApiException('Respons server tidak dikenal.');
    } on DioException catch (e) {
      throw AuthApiException(
        _pesan(e),
        statusCode: e.response?.statusCode,
      );
    }
  }

  String _pesan(DioException e) {
    final body = e.response?.data;
    if (body is Map && body['error'] is String) {
      final pesan = body['error'] as String;
      final retry = e.response?.headers.value('retry-after');
      return retry == null ? pesan : '$pesan (coba lagi dalam $retry detik)';
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.connectionError) {
      // Alamat ikut ditampilkan: kasus paling sering di dev adalah salah
      // alamat (lupa `--dart-define=API_URL` di emulator, atau port backend
      // sudah dipakai layanan lain), bukan internet yang mati.
      return 'Tidak bisa menghubungi server ${_dio.options.baseUrl}. '
          'Periksa koneksi internetmu, lalu coba lagi.';
    }
    return 'Server sedang bermasalah. Coba lagi beberapa saat lagi.';
  }
}
