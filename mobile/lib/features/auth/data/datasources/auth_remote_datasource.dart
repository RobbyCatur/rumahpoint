import 'package:dio/dio.dart';

import '../../../../core/api_config.dart';

/// Kegagalan yang membawa pesan siap tampil dari backend.
class AuthApiException implements Exception {
  const AuthApiException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;
  final String? code;
}

/// Akses HTTP ke endpoint auth backend web. Hanya layer data yang menyentuh
/// Dio; token tidak pernah dicetak ke log.
class AuthRemoteDatasource {
  AuthRemoteDatasource({Dio? dio, String? baseUrl})
    : _dio =
          dio ??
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
  }) => _post('/auth/login', {'email': email, 'password': password});

  Future<Map<String, dynamic>> register({
    required String username,
    required String email,
    required String password,
  }) => _post('/auth/register', {
    'username': username,
    'email': email,
    'password': password,
  });

  Future<Map<String, dynamic>> verifyEmail({
    required String email,
    required String code,
  }) => _post('/auth/verify-email', {'email': email, 'kode': code});

  Future<Map<String, dynamic>> resendCode({
    required String email,
    required String purpose,
  }) => _post('/auth/resend-code', {'email': email, 'purpose': purpose});

  Future<Map<String, dynamic>> requestPasswordReset({required String email}) =>
      _post('/auth/forgot-password', {'email': email});

  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) => _post('/auth/reset-password', {
    'email': email,
    'kode': code,
    'password_baru': newPassword,
  });

  Future<Map<String, dynamic>> loginWithGoogle({required String idToken}) =>
      _post('/auth/google', {'id_token': idToken});

  Future<void> changePassword({
    required String accessToken,
    required String oldPassword,
    required String newPassword,
  }) async {
    try {
      await _dio.post(
        '/auth/change-password',
        data: {'password_lama': oldPassword, 'password_baru': newPassword},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
    } on DioException catch (e) {
      throw AuthApiException(_pesan(e), statusCode: e.response?.statusCode);
    }
  }

  Future<Map<String, dynamic>> updateUsername({
    required String accessToken,
    required String username,
  }) async {
    try {
      final resp = await _dio.patch(
        '/auth/profile',
        data: {'username': username},
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
      return _asMap(resp.data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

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
      return _asMap(resp.data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Map<String, dynamic> _asMap(dynamic body) {
    if (body is Map) return Map<String, dynamic>.from(body);
    throw const AuthApiException(
      'RumahPoint menerima data yang tidak dapat diproses. Coba lagi.',
    );
  }

  AuthApiException _toApiException(DioException e) {
    final body = e.response?.data;
    final kode = body is Map && body['code'] is String
        ? body['code'] as String
        : null;
    return AuthApiException(
      _pesan(e),
      statusCode: e.response?.statusCode,
      code: kode,
    );
  }

  String _pesan(DioException e) {
    final status = e.response?.statusCode;
    if (status == 404 || status == 405) {
      return 'Fitur ini belum tersedia sementara. Coba lagi nanti.';
    }
    if (status != null && status >= 500) {
      return 'Layanan akun sedang bermasalah. Coba lagi nanti.';
    }
    final body = e.response?.data;
    if (body is Map && body['error'] is String) {
      final pesan = body['error'] as String;
      final retry = e.response?.headers.value('retry-after');
      return retry == null ? pesan : '$pesan (coba lagi dalam $retry detik)';
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return 'RumahPoint terlalu lama merespons. Coba lagi.';
    }
    if (e.type == DioExceptionType.connectionError) {
      return 'Tidak bisa terhubung ke RumahPoint. '
          'Periksa koneksi internetmu, lalu coba lagi.';
    }
    return 'RumahPoint sedang bermasalah. Coba lagi beberapa saat lagi.';
  }
}
