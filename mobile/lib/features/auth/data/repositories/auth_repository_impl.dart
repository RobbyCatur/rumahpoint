import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/failures.dart';
import '../../../../core/storage_keys.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/session_access.dart';
import '../datasources/auth_remote_datasource.dart';
import '../models/auth_session_model.dart';
import '../services/google_sign_in_service.dart';

class AuthRepositoryImpl implements AuthRepository, SessionAccess {
  AuthRepositoryImpl(this._remote, this._storage, this._google);

  final AuthRemoteDatasource _remote;
  final FlutterSecureStorage _storage;
  final GoogleSignInService _google;

  AuthSessionModel? _current;
  Future<AuthSession?>? _refreshing;
  int _generation = 0;
  bool _loaded = false;

  @override
  Future<AuthSession?> sessionForRequest({bool forceRefresh = false}) async {
    final readingGeneration = _generation;
    if (!_loaded) {
      final saved = await _bacaTersimpan();
      if (readingGeneration != _generation) throw const SessionExpired();
      _current = saved;
      _loaded = true;
    }
    final session = _current;
    if (!forceRefresh) return session;
    if (_refreshing != null) return _refreshing!;
    if (session == null) return null;
    final generation = _generation;
    final pending = () async {
      try {
        final data = await _remote.refresh(session.refreshToken);
        if (generation != _generation) throw const SessionExpired();
        final next = AuthSessionModel.fromApiJson(data);
        await _simpan(next);
        return next;
      } on AuthApiException catch (e) {
        if (generation == _generation &&
            (e.statusCode == 401 || e.statusCode == 403)) {
          await _hapus();
          throw const SessionExpired();
        }
        rethrow;
      }
    }();
    _refreshing = pending;
    try {
      return await pending;
    } finally {
      if (identical(_refreshing, pending)) _refreshing = null;
    }
  }

  @override
  Future<void> invalidateSession({String? expectedAccessToken}) async {
    final current = await sessionForRequest();
    if (current != null &&
        (expectedAccessToken == null ||
            current.accessToken == expectedAccessToken)) {
      await _hapus();
    }
  }

  @override
  Future<({AuthSession? session, Failure? failure})> login({
    required String email,
    required String password,
  }) {
    return _jalankan(() => _remote.login(email: email, password: password));
  }

  @override
  Future<({AuthSession? session, String? emailVerifikasi, Failure? failure})>
  register({
    required String username,
    required String email,
    required String password,
  }) async {
    final generation = ++_generation;
    try {
      final data = await _remote.register(
        username: username,
        email: email,
        password: password,
      );
      if (generation != _generation) {
        return (
          session: null,
          emailVerifikasi: null,
          failure: const LocalFailure('Sesi akun sudah berubah.'),
        );
      }
      if (data['status']?.toString() == 'verifikasi_dikirim') {
        return (
          session: null,
          emailVerifikasi: data['email']?.toString() ?? email,
          failure: null,
        );
      }
      final sesi = AuthSessionModel.fromApiJson(data);
      await _simpan(sesi);
      return (session: sesi, emailVerifikasi: null, failure: null);
    } on AuthApiException catch (e) {
      return (
        session: null,
        emailVerifikasi: null,
        failure: NetworkFailure(e.message, code: e.code),
      );
    } on FormatException {
      return (
        session: null,
        emailVerifikasi: null,
        failure: const NetworkFailure(
          'RumahPoint menerima data masuk yang tidak dapat diproses. Coba lagi.',
        ),
      );
    } catch (_) {
      return (
        session: null,
        emailVerifikasi: null,
        failure: const NetworkFailure(
          'Pendaftaran belum berhasil diproses. Coba lagi beberapa saat lagi.',
        ),
      );
    }
  }

  @override
  Future<({AuthSession? session, Failure? failure})> verifyEmail({
    required String email,
    required String code,
  }) {
    return _jalankan(() => _remote.verifyEmail(email: email, code: code));
  }

  @override
  Future<Failure?> resendCode({
    required String email,
    required String purpose,
  }) {
    return _tanpaSesi(() => _remote.resendCode(email: email, purpose: purpose));
  }

  @override
  Future<Failure?> requestPasswordReset({required String email}) {
    return _tanpaSesi(() => _remote.requestPasswordReset(email: email));
  }

  @override
  Future<Failure?> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return _tanpaSesi(
      () => _remote.resetPassword(
        email: email,
        code: code,
        newPassword: newPassword,
      ),
    );
  }

  @override
  Future<Failure?> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    var sesi = await sessionForRequest();
    if (sesi == null || sesi.accessToken.isEmpty) {
      return const LocalFailure(
        'Informasi masuk tidak ditemukan. Keluar lalu masuk kembali sebelum mengganti sandi.',
      );
    }
    try {
      try {
        await _remote.changePassword(
          accessToken: sesi.accessToken,
          oldPassword: oldPassword,
          newPassword: newPassword,
        );
      } on AuthApiException catch (e) {
        if (e.statusCode != 401) rethrow;
        sesi = await sessionForRequest(forceRefresh: true);
        if (sesi == null) throw const SessionExpired();
        await _remote.changePassword(
          accessToken: sesi.accessToken,
          oldPassword: oldPassword,
          newPassword: newPassword,
        );
      }
      await _hapus();
      return null;
    } on SessionExpired {
      return const LocalFailure(
        'Sesi masuk sudah berakhir. Masuk kembali.',
        code: 'session_expired',
      );
    } on AuthApiException catch (e) {
      return NetworkFailure(e.message, code: e.code);
    } catch (_) {
      return const NetworkFailure(
        'Sandi belum berhasil diganti. Coba lagi beberapa saat lagi.',
      );
    }
  }

  @override
  Future<({AuthSession? session, Failure? failure})> updateUsername({
    required String username,
  }) async {
    final generation = _generation;
    try {
      var sesi = await sessionForRequest();
      if (sesi == null || sesi.accessToken.isEmpty) {
        return (
          session: null,
          failure: const LocalFailure(
            'Sesi masuk sudah berakhir. Masuk kembali.',
            code: 'session_expired',
          ),
        );
      }
      Map<String, dynamic> data;
      try {
        data = await _remote.updateUsername(
          accessToken: sesi.accessToken,
          username: username,
        );
      } on AuthApiException catch (e) {
        if (e.statusCode != 401) rethrow;
        sesi = await sessionForRequest(forceRefresh: true);
        if (sesi == null || sesi.accessToken.isEmpty) {
          throw const SessionExpired();
        }
        data = await _remote.updateUsername(
          accessToken: sesi.accessToken,
          username: username,
        );
      }
      if (generation != _generation) throw const SessionExpired();
      final model = sesi is AuthSessionModel
          ? sesi
          : AuthSessionModel(
              user: sesi.user,
              accessToken: sesi.accessToken,
              refreshToken: sesi.refreshToken,
              familyId: sesi.familyId,
              accessExpiresAt: sesi.accessExpiresAt,
            );
      final next = model.withUpdatedProfile(data);
      await _simpan(next);
      return (session: next, failure: null);
    } on SessionExpired {
      return (
        session: null,
        failure: const LocalFailure(
          'Sesi masuk sudah berakhir. Masuk kembali.',
          code: 'session_expired',
        ),
      );
    } on AuthApiException catch (e) {
      return (session: null, failure: NetworkFailure(e.message, code: e.code));
    } on FormatException {
      return (
        session: null,
        failure: const NetworkFailure(
          'RumahPoint menerima data akun yang tidak dapat diproses. Coba lagi.',
        ),
      );
    } catch (_) {
      return (
        session: null,
        failure: const NetworkFailure(
          'Nama belum berhasil diperbarui. Coba lagi beberapa saat lagi.',
        ),
      );
    }
  }

  @override
  Future<({AuthSession? session, Failure? failure})> loginWithGoogle() async {
    try {
      final token = await _google.idToken();
      if (token == null) {
        return (session: null, failure: null);
      }
      return await _jalankan(() => _remote.loginWithGoogle(idToken: token));
    } on GoogleAuthException catch (e) {
      return (session: null, failure: LocalFailure(e.message));
    } catch (_) {
      return (
        session: null,
        failure: const LocalFailure(
          'Masuk dengan Google gagal di perangkat ini. Coba lagi atau masuk '
          'dengan email.',
        ),
      );
    }
  }

  @override
  Future<({AuthSession? session, Failure? failure})> restore() async {
    try {
      final session = await sessionForRequest(forceRefresh: true);
      return (session: session, failure: null);
    } on SessionExpired {
      return (
        session: null,
        failure: const LocalFailure(
          'Sesi masuk sudah berakhir.',
          code: 'session_expired',
        ),
      );
    } catch (_) {
      // Offline/5xx tidak mencabut sesi; cache akun tetap tersedia.
      return (session: _current, failure: null);
    }
  }

  @override
  Future<Failure?> logout() async {
    final saved = _current ?? (_loaded ? null : await _bacaTersimpan());
    await _hapus();
    try {
      if (saved != null) await _remote.logout(saved.refreshToken);
    } catch (_) {
      // Logout lokal selesai meskipun server tidak dapat dihubungi.
    }
    return null;
  }

  Future<({AuthSession? session, Failure? failure})> _jalankan(
    Future<Map<String, dynamic>> Function() aksi,
  ) async {
    final generation = ++_generation;
    try {
      final data = await aksi();
      if (generation != _generation) {
        return (
          session: null,
          failure: const LocalFailure('Sesi akun sudah berubah.'),
        );
      }
      final sesi = AuthSessionModel.fromApiJson(data);
      await _simpan(sesi);
      return (session: sesi, failure: null);
    } on AuthApiException catch (e) {
      return (session: null, failure: NetworkFailure(e.message, code: e.code));
    } on FormatException {
      return (
        session: null,
        failure: const NetworkFailure(
          'RumahPoint menerima data masuk yang tidak dapat diproses. Coba lagi.',
        ),
      );
    } catch (_) {
      return (
        session: null,
        failure: const NetworkFailure(
          'Login belum berhasil diproses. Coba lagi beberapa saat lagi.',
        ),
      );
    }
  }

  Future<Failure?> _tanpaSesi(
    Future<Map<String, dynamic>> Function() aksi,
  ) async {
    try {
      await aksi();
      return null;
    } on AuthApiException catch (e) {
      return NetworkFailure(e.message, code: e.code);
    } catch (_) {
      return const NetworkFailure(
        'Permintaan belum berhasil diproses. Coba lagi beberapa saat lagi.',
      );
    }
  }

  Future<AuthSessionModel?> _bacaTersimpan() async {
    try {
      final raw = await _storage.read(key: StorageKeys.authSession);
      if (raw == null || raw.isEmpty) return null;
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final sesi = AuthSessionModel.fromStorageJson(
        Map<String, dynamic>.from(json),
      );
      if (sesi.accessToken.isEmpty || sesi.refreshToken.isEmpty) return null;
      return sesi;
    } catch (_) {
      return null;
    }
  }

  Future<void> _simpan(AuthSessionModel sesi) async {
    _loaded = true;
    _current = sesi;
    try {
      await _storage.write(
        key: StorageKeys.authSession,
        value: jsonEncode(sesi.toStorageJson()),
      );
    } catch (_) {
      // Sesi tetap hidup di memori; penyimpanan aman dicoba lagi saat login
      // berikutnya. Jangan menggagalkan login hanya karena storage perangkat.
    }
  }

  Future<void> _hapus() async {
    _generation++;
    _loaded = true;
    _current = null;
    try {
      await _storage.delete(key: StorageKeys.authSession);
    } catch (_) {
      // Abaikan: keadaan di memori tetap dikosongkan oleh controller.
    }
  }
}
