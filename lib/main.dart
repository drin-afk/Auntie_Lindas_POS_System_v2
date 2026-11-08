import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/backend/pos_sync_controller.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/phone_emulator_shell.dart';
import 'features/admin/presentation/products_management_page.dart';
import 'features/admin/presentation/stocks_management_page.dart';
import 'features/admin/presentation/transactions_management_page.dart';
import 'features/admin/presentation/users_management_page.dart';
import 'features/auth/domain/auth.dart';
import 'features/auth/presentation/auth_controller.dart';
import 'features/auth/presentation/login_page.dart';
import 'features/cashier/presentation/cashier_menu_page.dart';
import 'features/custom_orders/presentation/custom_orders_page.dart';
import 'features/reports/presentation/sales_report_page.dart';

CustomTransitionPage<void> _buildPosPageTransition({
  required GoRouterState state,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 180),
    reverseTransitionDuration: const Duration(milliseconds: 150),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.98, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Reactive bridge between Riverpod authentication providers and GoRouter.
/// Whenever a staff member logs in, logs out, or their session expires,
/// this notifier triggers GoRouter to re-evaluate its RBAC route guards.
class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(this._ref) {
    _lastAuthKey = _computeAuthKey();
    _ref.listen<AsyncValue<AppUser?>>(
      authControllerProvider,
      (_, __) => _checkAndNotify(),
    );
    _ref.listen<AuthSecurityStatus>(
      authSecurityProvider,
      (_, __) => _checkAndNotify(),
    );
  }

  final Ref _ref;
  late String _lastAuthKey;

  String _computeAuthKey() {
    final user = _ref.read(authControllerProvider).valueOrNull;
    final session = _ref.read(authSecurityProvider).activeSession;
    final isAuthenticated =
        user != null && session != null && !session.isExpired();
    return '$isAuthenticated::${user?.id ?? ''}::${user?.role.name ?? ''}';
  }

  void _checkAndNotify() {
    final nextKey = _computeAuthKey();
    if (nextKey != _lastAuthKey) {
      _lastAuthKey = nextKey;
      notifyListeners();
    }
  }
}

final rootNavigatorKeyProvider = Provider<GlobalKey<NavigatorState>>((_) {
  return GlobalKey<NavigatorState>(debugLabel: 'rootNav');
});

/// Declarative Navigation & Role-Based Access Control (RBAC) Router.
/// Automatically redirects unauthenticated users to Login (`/`) and prevents
/// Cashiers from accessing Manager/Administrator back-office routes (`/admin/*`).
final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  final navKey = ref.watch(rootNavigatorKeyProvider);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    navigatorKey: navKey,
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      final secState = ref.read(authSecurityProvider);
      final user = authState.valueOrNull;
      final session = secState.activeSession;
      final isAuthenticated =
          user != null && session != null && !session.isExpired();
      final path = state.uri.path;

      // 1. Block unauthenticated access to protected routes
      if (!isAuthenticated) {
        return path == '/' ? null : '/';
      }

      // 2. Authenticated user visiting Login ('/') is sent to their role home
      //    Cashiers go to '/cashier'; Managers and Admins go to '/admin'.
      if (path == '/' || path == '/home') {
        return user.role.defaultHomeRoute;
      }

      // 3. Enforce Role-Based Access Control (RBAC) on /admin routes
      if (path.startsWith('/admin') && !user.can(Permission.viewSalesReports)) {
        return '/cashier';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (context, state) => _buildPosPageTransition(
          state: state,
          child: const LoginPage(),
        ),
      ),
      GoRoute(
        path: '/cashier',
        pageBuilder: (context, state) => _buildPosPageTransition(
          state: state,
          child: const CashierMenuPage(),
        ),
      ),
      GoRoute(
        path: '/cashier/custom',
        pageBuilder: (context, state) => _buildPosPageTransition(
          state: state,
          child: const CustomOrdersPage(),
        ),
      ),
      GoRoute(
        path: '/admin',
        pageBuilder: (context, state) => _buildPosPageTransition(
          state: state,
          child: const SalesReportPage(),
        ),
      ),
      GoRoute(
        path: '/admin/products',
        pageBuilder: (context, state) => _buildPosPageTransition(
          state: state,
          child: const ProductsManagementPage(),
        ),
      ),
      GoRoute(
        path: '/admin/stocks',
        pageBuilder: (context, state) => _buildPosPageTransition(
          state: state,
          child: const StocksManagementPage(),
        ),
      ),
      GoRoute(
        path: '/admin/transactions',
        pageBuilder: (context, state) => _buildPosPageTransition(
          state: state,
          child: const TransactionsManagementPage(),
        ),
      ),
      GoRoute(
        path: '/admin/users',
        pageBuilder: (context, state) => _buildPosPageTransition(
          state: state,
          child: const UsersManagementPage(),
        ),
      ),
      GoRoute(
        path: '/home',
        redirect: (_, __) => '/admin',
      ),
    ],
  );
});

void main() => runApp(const ProviderScope(child: App()));

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(posSyncProvider);
    final router = ref.watch(routerProvider);
    final navKey = ref.watch(rootNavigatorKeyProvider);

    ref.listen<AsyncValue<AppUser?>>(authControllerProvider, (prev, next) {
      final prevUser = prev?.valueOrNull;
      final nextUser = next.valueOrNull;
      if (prevUser == null && nextUser != null) {
        final session = ref.read(authSecurityProvider).activeSession;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final navContext = navKey.currentContext;
          if (navContext == null || !navContext.mounted) return;
          showDialog<void>(
            context: navContext,
            barrierColor: Colors.black54,
            builder: (_) => _WelcomeLoginDialog(
              user: nextUser,
              session: session,
            ),
          );
        });
      }
    });

    return MaterialApp.router(
      title: "Auntie Linda's POS",
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: router,
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return PhoneEmulatorShell(child: child);
      },
    );
  }
}

class _WelcomeLoginDialog extends StatelessWidget {
  const _WelcomeLoginDialog({
    required this.user,
    this.session,
  });

  final AppUser user;
  final AuthSession? session;

  @override
  Widget build(BuildContext context) {
    final destinationLabel =
        user.role == UserRole.cashier ? 'Cashier POS' : 'Admin Dashboard';

    return Dialog(
      backgroundColor: const Color(0xFFFAF6F2),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: const Color(0xFF2E7D32).withValues(alpha: .14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.verified_user_rounded,
                  color: Color(0xFF2E7D32),
                  size: 40,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'SUCCESSFULLY LOGGED IN',
                  style: TextStyle(
                    color: Color(0xFF1B5E20),
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Welcome, ${user.displayName}!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${user.role.label} • ${user.employeeCode}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.brown,
                ),
              ),
              if (session != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.black12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'Terminal: ${session!.terminalId}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Authenticated via ${session!.loginMode.label}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.maroon,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                label: Text(
                  'Continue to $destinationLabel',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
