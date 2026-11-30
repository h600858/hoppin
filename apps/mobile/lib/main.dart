import 'package:data/data.dart';
import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:ui/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await InnhoppBackend.init(BackendConfig.fromEnvironment());
  runApp(MobileApp(authService: FirebaseAuthService()));
}

/// The mobile app for substitutes and staff. Who you are decides where you
/// land: substitutes on /vikar, staff on /ansatt. Steps 9 and 10 fill them
/// with the real screens.
class MobileApp extends StatefulWidget {
  const MobileApp({super.key, required this.authService});

  final AuthService authService;

  @override
  State<MobileApp> createState() => _MobileAppState();
}

class _MobileAppState extends State<MobileApp> {
  late final AuthCubit _auth = AuthCubit(widget.authService)..start();

  /// Runs the redirect again every time the login changes.
  late final StreamListenable _authChanges = StreamListenable(_auth.stream);

  late final GoRouter _router = GoRouter(
    initialLocation: '/logg-inn',
    refreshListenable: _authChanges,
    redirect:
        (context, state) => mobileRedirect(_auth.state, state.matchedLocation),
    routes: [
      GoRoute(
        path: '/logg-inn',
        builder: (context, state) => const SignInView(),
      ),
      GoRoute(path: '/vikar', builder: (context, state) => _startPage()),
      GoRoute(path: '/ansatt', builder: (context, state) => _startPage()),
    ],
  );

  Widget _startPage() {
    final auth = _auth.state;
    return auth is SignedIn
        ? SignedInView(session: auth.session, appName: 'Innhopp')
        : const SizedBox.shrink();
  }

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
        title: 'Innhopp',
        theme: innhoppTheme(),
        routerConfig: _router,
      ),
    );
  }
}

/// Where the mobile app should be for a login state. Null means stay.
String? mobileRedirect(AuthState auth, String location) {
  final target = switch (auth) {
    SignedIn(:final session) => session.isSubstitute ? '/vikar' : '/ansatt',
    _ => '/logg-inn',
  };
  return location == target ? null : target;
}
