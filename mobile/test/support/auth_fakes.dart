import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:rumahpoint/core/failures.dart';
import 'package:rumahpoint/features/auth/domain/entities/auth_session.dart';
import 'package:rumahpoint/features/auth/domain/repositories/auth_repository.dart';
import 'package:rumahpoint/features/auth/presentation/providers/auth_providers.dart';
import 'package:rumahpoint/features/user/domain/entities/user.dart';
import 'package:rumahpoint/main.dart';
import 'package:rumahpoint/router.dart';

AuthSession sesiUji({
  String nama = 'Budi Santoso',
  String email = 'budi@rumahpoint.id',
}) {
  return AuthSession(
    user: User(nama: nama, email: email),
    accessToken: 'access-uji',
    refreshToken: 'refresh-uji',
    familyId: 'family-uji',
    accessExpiresAt: DateTime.now().toUtc().add(const Duration(minutes: 15)),
  );
}

/// Auth repository palsu: tidak menyentuh Dio maupun secure storage.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({
    this.session,
    this.loginFailure,
    this.registerFailure,
    this.verifyFailure,
    this.resendFailure,
    this.resetRequestFailure,
    this.resetPasswordFailure,
    this.changePasswordFailure,
    this.updateUsernameFailure,
    this.googleFailure,
    this.perluVerifikasiSaatDaftar = true,
  });

  factory FakeAuthRepository.masuk({
    String nama = 'Budi Santoso',
    String email = 'budi@rumahpoint.id',
  }) {
    return FakeAuthRepository(session: sesiUji(nama: nama, email: email));
  }

  AuthSession? session;
  Failure? loginFailure;
  Failure? registerFailure;
  Failure? verifyFailure;
  Failure? resendFailure;
  Failure? resetRequestFailure;
  Failure? resetPasswordFailure;
  Failure? changePasswordFailure;
  Failure? updateUsernameFailure;
  Failure? googleFailure;

  /// true = meniru backend baru (daftar mengembalikan tantangan verifikasi).
  bool perluVerifikasiSaatDaftar;

  int loginCalls = 0;
  int registerCalls = 0;
  int verifyCalls = 0;
  int resendCalls = 0;
  int resetRequestCalls = 0;
  int resetPasswordCalls = 0;
  int changePasswordCalls = 0;
  int updateUsernameCalls = 0;
  int googleCalls = 0;
  int logoutCalls = 0;
  String? lastEmail;
  String? lastUsername;
  String? lastPassword;
  String? lastNewPassword;
  String? lastCode;
  String? lastPurpose;

  @override
  Future<({AuthSession? session, Failure? failure})> login({
    required String email,
    required String password,
  }) async {
    loginCalls++;
    lastEmail = email;
    lastPassword = password;
    if (loginFailure != null) {
      return (session: null, failure: loginFailure);
    }
    session = sesiUji(nama: email.split('@').first, email: email);
    return (session: session, failure: null);
  }

  @override
  Future<({
    AuthSession? session,
    String? emailVerifikasi,
    Failure? failure,
  })> register({
    required String username,
    required String email,
    required String password,
  }) async {
    registerCalls++;
    lastUsername = username;
    lastEmail = email;
    lastPassword = password;
    if (registerFailure != null) {
      return (
        session: null,
        emailVerifikasi: null,
        failure: registerFailure,
      );
    }
    if (perluVerifikasiSaatDaftar) {
      return (session: null, emailVerifikasi: email, failure: null);
    }
    session = sesiUji(nama: username, email: email);
    return (session: session, emailVerifikasi: null, failure: null);
  }

  @override
  Future<({AuthSession? session, Failure? failure})> verifyEmail({
    required String email,
    required String code,
  }) async {
    verifyCalls++;
    lastEmail = email;
    lastCode = code;
    if (verifyFailure != null) {
      return (session: null, failure: verifyFailure);
    }
    session = sesiUji(email: email);
    return (session: session, failure: null);
  }

  @override
  Future<Failure?> resendCode({
    required String email,
    required String purpose,
  }) async {
    resendCalls++;
    lastEmail = email;
    lastPurpose = purpose;
    return resendFailure;
  }

  @override
  Future<Failure?> requestPasswordReset({required String email}) async {
    resetRequestCalls++;
    lastEmail = email;
    return resetRequestFailure;
  }

  @override
  Future<Failure?> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    resetPasswordCalls++;
    lastEmail = email;
    lastCode = code;
    return resetPasswordFailure;
  }

  @override
  Future<Failure?> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    changePasswordCalls++;
    lastPassword = oldPassword;
    lastNewPassword = newPassword;
    return changePasswordFailure;
  }

  @override
  Future<({AuthSession? session, Failure? failure})> updateUsername({
    required String username,
  }) async {
    updateUsernameCalls++;
    lastUsername = username;
    if (updateUsernameFailure != null) {
      return (session: null, failure: updateUsernameFailure);
    }
    final current = session;
    if (current == null) {
      return (
        session: null,
        failure: const LocalFailure(
          'Sesi masuk sudah berakhir. Masuk kembali.',
          code: 'session_expired',
        ),
      );
    }
    final updated = current.copyWith(
      user: User(
        id: current.user.id,
        nama: username,
        email: current.user.email,
        avatarBase64: current.user.avatarBase64,
      ),
    );
    session = updated;
    return (session: updated, failure: null);
  }

  @override
  Future<({AuthSession? session, Failure? failure})> loginWithGoogle() async {
    googleCalls++;
    if (googleFailure != null) {
      return (session: null, failure: googleFailure);
    }
    session = sesiUji();
    return (session: session, failure: null);
  }

  @override
  Future<({AuthSession? session, Failure? failure})> restore() async {
    return (session: session, failure: null);
  }

  @override
  Future<Failure?> logout() async {
    logoutCalls++;
    session = null;
    return null;
  }
}

Future<FakeAuthRepository> pumpAplikasi(
  WidgetTester tester, {
  FakeAuthRepository? auth,
  List<Override> overrides = const [],
}) async {
  final fake = auth ?? FakeAuthRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(fake),
        ...overrides,
      ],
      child: const RumahPointApp(),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

extension RouterUji on WidgetTester {
  GoRouter get appRouter {
    final container = ProviderScope.containerOf(
      element(find.byType(RumahPointApp)),
      listen: false,
    );
    return container.read(routerProvider);
  }
}
