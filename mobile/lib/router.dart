import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/auth/presentation/controllers/auth_controller.dart';
import 'features/auth/presentation/providers/auth_providers.dart';
import 'features/budget/presentation/screens/budget_form_screen.dart';
import 'features/budget/presentation/screens/budget_result_screen.dart';
import 'features/tutorial/domain/tutorial_page.dart';
import 'features/tutorial/presentation/tutorial_gate.dart';
import 'features/user/presentation/screens/profile_screen.dart';
import 'screens/email_verification_screen.dart';
import 'screens/forgot_password_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'screens/prediction_form_screen.dart';
import 'screens/result_screen.dart';
import 'screens/splash_screen.dart';

const _rutePublik = {
  '/',
  '/login',
  '/forgot-password',
  '/verifikasi-email',
  '/memuat',
};
const _ruteTerproteksi = {
  '/beranda',
  '/riwayat',
  '/profil',
  '/hasil',
  '/prediksi',
  '/budget',
  '/hasil-budget',
};

/// Router dibangun ulang saat status sesi berubah. Redirect adalah satu-satunya
/// penentu akses; layar tidak perlu memanggil `go('/login')` sendiri.
final routerProvider = Provider<GoRouter>((ref) {
  final nav = ref.watch(
    authControllerProvider.select(
      (s) => (status: s.status, sudahMasuk: s.sudahMasuk, keLogin: s.keLogin),
    ),
  );

  final awal = switch (nav.status) {
    AuthStatus.memuat => '/memuat',
    AuthStatus.masuk => '/beranda',
    AuthStatus.keluar => nav.keLogin ? '/login' : '/',
  };

  final router = GoRouter(
    initialLocation: awal,
    redirect: (context, state) {
      final lokasi = state.matchedLocation;

      if (nav.status == AuthStatus.memuat) {
        return lokasi == '/memuat' ? null : '/memuat';
      }

      if (nav.sudahMasuk) {
        return _rutePublik.contains(lokasi) ? '/beranda' : null;
      }

      return _ruteTerproteksi.contains(lokasi) ? '/login' : null;
    },
    routes: [
      GoRoute(path: '/', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/verifikasi-email',
        builder: (_, state) => EmailVerificationScreen(
          email: state.uri.queryParameters['email'] ?? '',
        ),
      ),
      GoRoute(path: '/memuat', builder: (_, _) => const SplashScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/beranda',
                builder: (_, _) => const TutorialGate(
                  page: TutorialPage.beranda,
                  child: HomeScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/riwayat',
                builder: (_, _) => const TutorialGate(
                  page: TutorialPage.riwayat,
                  child: HistoryScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profil',
                builder: (_, _) => const TutorialGate(
                  page: TutorialPage.profil,
                  child: ProfileScreen(),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/prediksi',
        builder: (_, _) => const PredictionFormScreen(),
      ),
      GoRoute(
        path: '/budget',
        builder: (_, _) => const BudgetFormScreen(),
      ),
      GoRoute(
        path: '/hasil-budget',
        builder: (_, _) => const BudgetResultScreen(),
      ),
      GoRoute(path: '/hasil', builder: (_, _) => const ResultScreen()),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});
