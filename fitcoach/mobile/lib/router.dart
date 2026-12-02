import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'features/account/account_page.dart';
import 'features/account/sync_page.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/login_page.dart';
import 'features/auth/password_reset_page.dart';
import 'features/auth/register_page.dart';
import 'features/dashboard/dashboard_page.dart';
import 'features/exercises/detail_page.dart';
import 'features/exercises/library_page.dart';
import 'features/onboarding/onboarding_page.dart';
import 'features/progress/progress_page.dart';
import 'features/session/session_page.dart';
import 'features/session/summary_page.dart';
import 'features/workouts/editor_page.dart';
import 'features/workouts/workouts_page.dart';
import 'providers.dart';

const Set<String> _publicPaths = {'/login', '/register', '/reset'};

/// Para onde ir conforme a sessão, ou null para ficar.
String? redirectFor(AuthState auth, String path) {
  switch (auth.status) {
    case AuthStatus.loading:
      return path == '/splash' ? null : '/splash';
    case AuthStatus.signedOut:
      return _publicPaths.contains(path) ? null : '/login';
    case AuthStatus.signedIn:
      if (!auth.onboarded) return path == '/onboarding' ? null : '/onboarding';
      final leaving =
          _publicPaths.contains(path) || path == '/splash' || path == '/onboarding';
      return leaving ? '/' : null;
  }
}

class _SplashPage extends StatelessWidget {
  const _SplashPage();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _Shell extends StatelessWidget {
  const _Shell(this.shell);

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (index) =>
            shell.goBranch(index, initialLocation: index == shell.currentIndex),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home), label: 'Início'),
          NavigationDestination(icon: Icon(Icons.menu_book), label: 'Exercícios'),
          NavigationDestination(icon: Icon(Icons.fitness_center), label: 'Treinos'),
          NavigationDestination(icon: Icon(Icons.show_chart), label: 'Evolução'),
          NavigationDestination(icon: Icon(Icons.person), label: 'Conta'),
        ],
      ),
    );
  }
}

StatefulShellBranch _branch(String path, Widget page) => StatefulShellBranch(
      routes: [GoRoute(path: path, builder: (context, state) => page)],
    );

final routerProvider = Provider<GoRouter>((ref) {
  final changes = ValueNotifier<int>(0);
  ref.listen(authProvider, (previous, next) => changes.value++);
  final router = GoRouter(
    initialLocation: '/splash',
    refreshListenable: changes,
    redirect: (context, state) => redirectFor(ref.read(authProvider), state.matchedLocation),
    routes: [
      GoRoute(path: '/splash', builder: (context, state) => const _SplashPage()),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(path: '/register', builder: (context, state) => const RegisterPage()),
      GoRoute(path: '/reset', builder: (context, state) => const PasswordResetPage()),
      GoRoute(path: '/onboarding', builder: (context, state) => const OnboardingPage()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _Shell(shell),
        branches: [
          _branch('/', const DashboardPage()),
          _branch('/exercises', const ExerciseLibraryPage()),
          _branch('/workouts', const WorkoutsPage()),
          _branch('/progress', const ProgressPage()),
          _branch('/account', const AccountPage()),
        ],
      ),
      GoRoute(
        path: '/exercises/:id',
        builder: (context, state) =>
            ExerciseDetailPage(exerciseId: state.pathParameters['id']!),
      ),
      GoRoute(path: '/workouts/new', builder: (context, state) => const WorkoutEditorPage()),
      GoRoute(
        path: '/workouts/:id',
        builder: (context, state) =>
            WorkoutEditorPage(workoutId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/session/:id',
        builder: (context, state) => SessionPage(sessionId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/session/:id/summary',
        builder: (context, state) =>
            SessionSummaryPage(sessionId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/profile/edit',
        builder: (context, state) => const OnboardingPage(editing: true),
      ),
      GoRoute(path: '/sync', builder: (context, state) => const SyncPage()),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    changes.dispose();
  });
  return router;
});
