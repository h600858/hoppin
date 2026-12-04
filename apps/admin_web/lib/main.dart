import 'dart:async';

import 'package:data/data.dart';
import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:ui/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await InnhoppBackend.init(BackendConfig.fromEnvironment());
  runApp(
    AdminApp(
      authService: FirebaseAuthService(),
      adminData: FirestoreAdminData(),
      adminActions: FirebaseAdminActions(),
    ),
  );
}

/// Admin web, for the school's administrators only. Same login as the
/// mobile app (decisions/0011).
///
///   /                        dagens oversikt (step 11B)
///   /eskaleringer            the open escalations
///   /eskalering/:id          one escalation
///
/// The admin works at the first school in her claims. Admins at several
/// schools come later (open-questions 38).
class AdminApp extends StatefulWidget {
  const AdminApp({
    super.key,
    required this.authService,
    required this.adminData,
    required this.adminActions,
    this.clock,
    this.ticks,
    this.newKey,
  });

  final AuthService authService;
  final AdminData adminData;
  final AdminActions adminActions;

  /// For tests: the time, the ticks that move the countdowns, and the keys.
  final DateTime Function()? clock;
  final Stream<void>? ticks;
  final String Function()? newKey;

  @override
  State<AdminApp> createState() => _AdminAppState();
}

class _AdminAppState extends State<AdminApp> {
  late final AuthCubit _auth = AuthCubit(widget.authService)..start();
  late final StreamListenable _authChanges = StreamListenable(_auth.stream);

  /// While an admin is logged in.
  String? _sessionKey;
  StaffClaims? _admin;
  OverviewCubit? _overview;
  late final StreamSubscription<AuthState> _authListener;

  late final GoRouter _router = GoRouter(
    initialLocation: '/logg-inn',
    refreshListenable: _authChanges,
    redirect:
        (context, state) => adminRedirect(_auth.state, state.matchedLocation),
    routes: [
      GoRoute(
        path: '/logg-inn',
        builder: (context, state) => const SignInView(),
      ),
      GoRoute(
        path: '/ingen-tilgang',
        builder: (context, state) => const NoAdminAccessView(),
      ),
      ShellRoute(
        builder: (context, state, child) {
          final overview = _overview;
          if (overview == null) return const SizedBox.shrink();
          return BlocProvider.value(
            value: overview,
            child: BlocBuilder<OverviewCubit, OverviewState>(
              builder:
                  (context, overviewState) => AdminShell(
                    section: sectionOf(state.matchedLocation),
                    schoolName: overviewState.schoolName,
                    adminName: overviewState.adminName,
                    escalationCount: overviewState.escalations.length,
                    onNavigate:
                        (section) => context.go(sectionLocation(section)),
                    onSignOut: () => context.read<AuthCubit>().signOut(),
                    child: child,
                  ),
            ),
          );
        },
        routes: [
          GoRoute(
            path: '/',
            builder:
                (context, state) => OverviewView(
                  actions: widget.adminActions,
                  clock: widget.clock,
                  newKey: widget.newKey,
                  onOpenEscalation: (id) => context.go(escalationLocation(id)),
                ),
          ),
          GoRoute(
            path: '/eskaleringer',
            builder:
                (context, state) => EscalationsView(
                  onOpen: (id) => context.go(escalationLocation(id)),
                ),
          ),
          GoRoute(
            path: '/eskalering/:escalationId',
            builder: (context, state) {
              final admin = _admin;
              if (admin == null) return const SizedBox.shrink();
              final id = state.pathParameters['escalationId']!;
              return BlocProvider(
                key: ValueKey(id),
                create:
                    (_) => EscalationCubit(
                      data: widget.adminData,
                      actions: widget.adminActions,
                      tenantId: admin.tenantId,
                      schoolId: admin.schoolIds.first,
                      escalationId: id,
                      clock: widget.clock,
                      ticks: widget.ticks,
                    )..start(),
                child: EscalationView(onBack: () => context.go('/')),
              );
            },
          ),
        ],
      ),
    ],
  );

  @override
  void initState() {
    super.initState();
    _authListener = _auth.stream.listen(_onAuthChanged);
    _onAuthChanged(_auth.state);
  }

  /// Starts the day for an admin, and stops it at logout. The cubit is made
  /// before anything awaits, so it is there when the router builds the page
  /// for the same change.
  void _onAuthChanged(AuthState state) {
    final claims = state is SignedIn ? state.session.claims : null;
    final admin =
        claims is StaffClaims && claims.admin && claims.schoolIds.isNotEmpty
            ? claims
            : null;
    final key =
        admin == null ? null : '${admin.staffId}@${admin.schoolIds.first}';
    if (key == _sessionKey) return;
    final old = _overview;
    _sessionKey = key;
    _admin = admin;
    _overview = null;
    if (old != null) unawaited(old.close());
    if (admin == null) return;
    _overview = OverviewCubit(
      data: widget.adminData,
      actions: widget.adminActions,
      tenantId: admin.tenantId,
      schoolId: admin.schoolIds.first,
      staffId: admin.staffId,
      clock: widget.clock,
      ticks: widget.ticks,
    )..start();
  }

  @override
  void dispose() {
    unawaited(_authListener.cancel());
    unawaited(_overview?.close());
    _router.dispose();
    _authChanges.dispose();
    _auth.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _auth,
      child: MaterialApp.router(
        title: 'Innhopp admin',
        theme: innhoppTheme(),
        routerConfig: _router,
      ),
    );
  }
}

/// Where admin web should be for a login state. Null means stay. Logged in
/// but not admin: /ingen-tilgang. The Firestore rules stop non-admins
/// anyway; this is so they understand why.
String? adminRedirect(AuthState auth, String location) {
  const outside = {'/logg-inn', '/ingen-tilgang'};
  final target = switch (auth) {
    SignedIn(:final session) when session.isAdmin =>
      outside.contains(location) ? '/' : null,
    SignedIn() => '/ingen-tilgang',
    _ => '/logg-inn',
  };
  return location == target ? null : target;
}

String escalationLocation(String escalationId) =>
    '/eskalering/${Uri.encodeComponent(escalationId)}';

String sectionLocation(AdminSection section) => switch (section) {
  AdminSection.today => '/',
  AdminSection.escalations => '/eskaleringer',
};

/// The menu item for a page. An escalation is under Eskaleringer.
AdminSection? sectionOf(String location) {
  if (location == '/') return AdminSection.today;
  if (location.startsWith('/eskalering')) return AdminSection.escalations;
  return null;
}
