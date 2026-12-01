import 'dart:async';

import 'package:data/data.dart';
import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:ui/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = BackendConfig.fromEnvironment();
  await InnhoppBackend.init(config);
  runApp(
    MobileApp(
      authService: FirebaseAuthService(),
      substituteActions: FirebaseSubstituteActions(),
      // No FCM in the emulator: a stand-in device instead (step 9).
      pushFor:
          (session) =>
              config.isEmulator
                  ? EmulatorPushService(uid: session.uid)
                  : FirebasePushService(),
    ),
  );
}

/// The mobile app for substitutes and staff. Who you are decides where you
/// land: substitutes on /vikar, staff on /ansatt. Steps 9 and 10 fill them
/// with the real screens.
class MobileApp extends StatefulWidget {
  const MobileApp({
    super.key,
    required this.authService,
    this.substituteActions,
    this.pushFor,
  });

  final AuthService authService;

  /// The substitute's callables. Null in tests that do not need them.
  final SubstituteActions? substituteActions;

  /// Push for a logged in substitute. Null means no push, as in most tests.
  final PushService Function(Session session)? pushFor;

  @override
  State<MobileApp> createState() => _MobileAppState();
}

class _MobileAppState extends State<MobileApp> {
  late final AuthCubit _auth = AuthCubit(widget.authService)..start();

  /// Push runs while a substitute is logged in (step 9).
  PushService? _push;
  StreamSubscription<String>? _opened;
  late final StreamSubscription<AuthState> _authListener;

  @override
  void initState() {
    super.initState();
    _authListener = _auth.stream.listen(_onAuthChanged);
    unawaited(_onAuthChanged(_auth.state));
  }

  Future<void> _onAuthChanged(AuthState state) async {
    final substitute =
        state is SignedIn && state.session.isSubstitute ? state.session : null;
    if (substitute == null) {
      await _stopPush();
      return;
    }
    final pushFor = widget.pushFor;
    if (_push != null || pushFor == null) {
      return;
    }
    final push = pushFor(substitute);
    _push = push;
    // A tap on a push: she has seen the offer, so no SMS follows. Opening the
    // offer itself comes with the screens in step 9B.
    _opened = push.openedOffers.listen((offerId) {
      unawaited(
        widget.substituteActions?.markOpened(offerId).catchError((_) {}),
      );
    });
    try {
      await push.start();
    } on Object {
      // No push on this device: she gets SMS instead.
    }
  }

  Future<void> _stopPush() async {
    await _opened?.cancel();
    _opened = null;
    await _push?.stop();
    _push = null;
  }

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
    unawaited(_authListener.cancel());
    unawaited(_stopPush());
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
