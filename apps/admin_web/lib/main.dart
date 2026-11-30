import 'package:data/data.dart';
import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:ui/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await InnhoppBackend.init(BackendConfig.fromEnvironment());
  runApp(AdminApp(authService: FirebaseAuthService()));
}

/// Admin web, for the school's administrators only. Same login as the
/// mobile app (decisions/0011). Step 11 fills / with the real screens.
class AdminApp extends StatefulWidget {
  const AdminApp({super.key, required this.authService});

  final AuthService authService;

  @override
  State<AdminApp> createState() => _AdminAppState();
}

class _AdminAppState extends State<AdminApp> {
  late final AuthCubit _auth = AuthCubit(widget.authService)..start();
  late final StreamListenable _authChanges = StreamListenable(_auth.stream);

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
      GoRoute(
        path: '/',
        builder: (context, state) {
          final auth = _auth.state;
          return auth is SignedIn
              ? SignedInView(session: auth.session, appName: 'Innhopp admin')
              : const SizedBox.shrink();
        },
      ),
    ],
  );

  @override
  void dispose() {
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

/// Where admin web should be for a login state. Null means stay.
/// Logged in but not admin: /ingen-tilgang. The Firestore rules stop
/// non-admins anyway; this is so they understand why.
String? adminRedirect(AuthState auth, String location) {
  final target = switch (auth) {
    SignedIn(:final session) => session.isAdmin ? '/' : '/ingen-tilgang',
    _ => '/logg-inn',
  };
  return location == target ? null : target;
}
