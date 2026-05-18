import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../screens/splash_screen.dart';
import '../screens/auth_screen.dart';
import '../screens/main_shell.dart';
import '../screens/home_screen.dart';
import '../screens/create_listing_screen.dart';
import '../screens/listing_detail_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/wallet_screen.dart';
import '../screens/admin_withdrawals_screen.dart';
import '../screens/admin_reviews_screen.dart';

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen(
          (dynamic _) => notifyListeners(),
        );
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _shellNavigatorKey =
    GlobalKey<NavigatorState>();

final router = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/splash',
  refreshListenable: GoRouterRefreshStream(
    FirebaseAuth.instance.authStateChanges(),
  ),
  redirect: (context, state) {
    final user = FirebaseAuth.instance.currentUser;
    final isAuth = state.uri.path == '/auth';
    final isSplash = state.uri.path == '/splash';

    if (isSplash) return null;

    if (user == null && !isAuth) return '/auth';
    if (user != null && isAuth) return '/';

    return null;
  },
  routes: [
    GoRoute(path: '/splash', builder: (context, state) => const SplashScreen()),
    GoRoute(path: '/auth', builder: (context, state) => const AuthScreen()),
    ShellRoute(
      navigatorKey: _shellNavigatorKey,
      builder: (context, state, child) => MainShell(child: child),
      routes: [
        GoRoute(
          path: '/',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: HomeScreen()),
        ),
        GoRoute(
          path: '/dashboard',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: DashboardScreen()),
        ),
        GoRoute(
          path: '/wallet',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: WalletScreen()),
        ),
        GoRoute(
          path: '/admin',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: AdminWithdrawalsScreen()),
        ),
        GoRoute(
          path: '/admin/reviews',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: AdminReviewsScreen()),
        ),
      ],
    ),
    GoRoute(
      path: '/create-listing',
      builder: (context, state) => const CreateListingScreen(),
    ),
    GoRoute(
      path: '/listing/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return ListingDetailScreen(listingId: id);
      },
    ),
  ],
);
