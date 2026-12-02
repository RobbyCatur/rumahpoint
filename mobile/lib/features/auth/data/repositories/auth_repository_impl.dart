import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/failures.dart';
import '../../../../core/storage_keys.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_datasource.dart';
import '../models/auth_session_model.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(this._remote, this._storage);

  final AuthRemoteDatasource _remote;
  final FlutterSecureStorage _storage;

  @override
  Future<({AuthSession? session, Failure? failure})> login({
    required String email,
    required String password,
  }) {
    return _jalankan(() => _remote.login(email: email, password: password));
  }

  @override
  Future<({AuthSession? session, Failure? failure})> register({
    required String username,
    required String email,
    required String password,
  }) {
    return _jalankan(
      () => _remote.register(
        username: username,
        email: email,
        password: password,
      ),
    );
  }

  @override
  Future<({AuthSession? session, Failure? failure})> restore() async {
    final tersimpan = await _bacaTersimpan();
    if (tersimpan == null || tersimpan.refreshToken.isEmpty) {
      return (session: null, failure: null);
    }

    try {
      final data = await _remote.refresh(tersimpan.refreshToken);
      final segar = AuthSessionModel.fromApiJson(data);
      await _simpan(segar);
      return (session: segar, failure: null);
    } on AuthApiException catch (e) {
      // Token ditolak: sesi memang sudah tidak sah. Gangguan jaringan atau
      // server 5xx tidak boleh memaksa user login ulang saat offline.
      if (e.statusCode == 401 || e.statusCode == 403) {
        await _hapus();
        return (
          session: null,
          failure: NetworkFailure(e.message),
        );
      }
      return (session: tersimpan, failure: null);
    } on FormatException {
      await _hapus();
      return (
        session: null,
        failure: const NetworkFailure('Respons sesi dari server tidak dikenal.'),
      );
    } catch (_) {
      return (session: tersimpan, failure: null);
    }
  }

  @override
  Future<Failure?> logout() async {
    final tersimpan = await _bacaTersimpan();
    if (tersimpan != null && tersimpan.refreshToken.isNotEmpty) {
      await _remote.logout(tersimpan.refreshToken);
    }
    try {
      await _storage.delete(key: StorageKeys.authSession);
      return null;
    } catch (e) {
      return LocalFailure('Gagal membersihkan sesi: $e');
    }
  }

  Future<({AuthSession? session, Failure? failure})> _jalankan(
    Future<Map<String, dynamic>> Function() aksi,
  ) async {
    try {
      final data = await aksi();
      final sesi = AuthSessionModel.fromApiJson(data);
      await _simpan(sesi);
      return (session: sesi, failure: null);
    } on AuthApiException catch (e) {
      return (
        session: null,
        failure: NetworkFailure(e.message),
      );
    } on FormatException {
      return (
        session: null,
        failure: const NetworkFailure('Respons sesi dari server tidak dikenal.'),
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
    try {
      await _storage.delete(key: StorageKeys.authSession);
    } catch (_) {
      // Abaikan: keadaan di memori tetap dikosongkan oleh controller.
    }
  }
}
