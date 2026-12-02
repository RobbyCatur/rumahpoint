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
  FakeAuthRepository({this.session, this.loginFailure, this.registerFailure});

  factory FakeAuthRepository.masuk({
    String nama = 'Budi Santoso',
    String email = 'budi@rumahpoint.id',
  }) {
    return FakeAuthRepository(session: sesiUji(nama: nama, email: email));
  }

  AuthSession? session;
  Failure? loginFailure;
  Failure? registerFailure;

  int loginCalls = 0;
  int registerCalls = 0;
  int logoutCalls = 0;
  String? lastEmail;
  String? lastUsername;
  String? lastPassword;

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
  Future<({AuthSession? session, Failure? failure})> register({
    required String username,
    required String email,
    required String password,
  }) async {
    registerCalls++;
    lastUsername = username;
    lastEmail = email;
    lastPassword = password;
    if (registerFailure != null) {
      return (session: null, failure: registerFailure);
    }
    session = sesiUji(nama: username, email: email);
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
