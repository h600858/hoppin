import 'dart:async';

import 'package:data/data.dart';
import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:ui/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = BackendConfig.fromEnvironment();
  await InnhoppBackend.init(config);
  if (!config.isEmulator) {
    // Offers with buttons also while the app is closed (step 9B).
    FirebasePushService.registerBackgroundHandler();
  }
  runApp(
    MobileApp(
      authService: FirebaseAuthService(),
      substituteData: FirestoreSubstituteData(),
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
/// land: substitutes on /vikar, staff on /ansatt (step 10).
///
/// The substitute part (step 9B):
///   /vikar               Dagen min
///   /vikar/oppdrag       Mine oppdrag (step 9B2)
///   /vikar/profil        Profil (step 9B2), with the logout
///   /vikar/tilbud/:id    the offer, full screen. ?svar=ja or ?svar=nei
///                        gives the answer from a button in the push.
class MobileApp extends StatefulWidget {
  const MobileApp({
    super.key,
    required this.authService,
    required this.substituteData,
    required this.substituteActions,
    this.pushFor,
    this.clock,
  });

  final AuthService authService;
  final SubstituteData substituteData;
  final SubstituteActions substituteActions;

  /// Push for a logged in substitute. Null means no push, as in most tests.
  final PushService Function(Session session)? pushFor;

  /// Now, for tests. The phone's clock otherwise.
  final DateTime Function()? clock;

  @override
  State<MobileApp> createState() => _MobileAppState();
}

class _MobileAppState extends State<MobileApp> {
  late final AuthCubit _auth = AuthCubit(widget.authService)..start();
  final _rootKey = GlobalKey<NavigatorState>();

  /// While a substitute is logged in: who she is, her day, and push.
  String? _substituteId;
  DayCubit? _day;
  PushService? _push;
  StreamSubscription<PushTap>? _taps;
  late final StreamSubscription<AuthState> _authListener;

  @override
  void initState() {
    super.initState();
    _authListener = _auth.stream.listen(_onAuthChanged);
    _onAuthChanged(_auth.state);
  }

  /// Starts and stops what belongs to a substitute's login. The DayCubit is
  /// made before anything awaits, so it is there when the router builds
  /// /vikar for the same change.
  void _onAuthChanged(AuthState state) {
    final claims =
        state is SignedIn && state.session.isSubstitute
            ? state.session.claims
            : null;
    if (state is! SignedIn || claims is! SubstituteClaims) {
      unawaited(_endSubstitute());
      return;
    }
    if (_substituteId == claims.substituteId) return;
    unawaited(_endSubstitute());
    _substituteId = claims.substituteId;
    _day = DayCubit(
      data: widget.substituteData,
      substituteId: claims.substituteId,
      clock: widget.clock,
    )..start();
    final pushFor = widget.pushFor;
    if (pushFor != null) {
      final push = pushFor(state.session);
      _push = push;
      _taps = push.taps.listen(_openFromPush);
      unawaited(
        push.start().catchError((Object _) {
          // No push on this device: she gets SMS instead.
        }),
      );
    }
  }

  Future<void> _endSubstitute() async {
    final day = _day;
    final push = _push;
    final taps = _taps;
    _substituteId = null;
    _day = null;
    _push = null;
    _taps = null;
    // All asked for at once, so the timers stop right away.
    await Future.wait([
      if (day != null) day.close(),
      if (taps != null) taps.cancel(),
      if (push != null) push.stop(),
    ]);
  }

  /// A tap on a push opens the offer, with the button's answer. The offer
  /// screen tells the server it was opened, so no SMS follows.
  void _openFromPush(PushTap tap) {
    _router.go(offerLocation(tap.offerId, tap.action));
  }

  /// Runs the redirect again every time the login changes.
  late final StreamListenable _authChanges = StreamListenable(_auth.stream);

  late final GoRouter _router = GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/logg-inn',
    refreshListenable: _authChanges,
    redirect:
        (context, state) => mobileRedirect(_auth.state, state.matchedLocation),
    routes: [
      GoRoute(
        path: '/logg-inn',
        builder: (context, state) => const SignInView(),
      ),
      ShellRoute(
        builder: (context, state, child) {
          final day = _day;
          if (day == null) return const SizedBox.shrink();
          return BlocProvider.value(
            value: day,
            child: SubstituteShell(
              tab: tabOf(state.matchedLocation),
              onSelect: (tab) => context.go(tabLocation(tab)),
              child: child,
            ),
          );
        },
        routes: [
          GoRoute(
            path: '/vikar',
            builder:
                (context, state) => DayView(
                  onOpenOffer:
                      (offerId) =>
                          context.go(offerLocation(offerId, PushAction.open)),
                ),
            routes: [
              GoRoute(
                path: 'tilbud/:offerId',
                parentNavigatorKey: _rootKey,
                builder: _offerPage,
              ),
            ],
          ),
          GoRoute(
            path: '/vikar/oppdrag',
            builder:
                (context, state) =>
                    const SubstitutePlaceholder(tab: SubstituteTab.shifts),
          ),
          GoRoute(
            path: '/vikar/profil',
            builder:
                (context, state) =>
                    const SubstitutePlaceholder(tab: SubstituteTab.profile),
          ),
        ],
      ),
      GoRoute(path: '/ansatt', builder: (context, state) => _staffStart()),
    ],
  );

  /// One OfferAnswerCubit per visit to the page. An answer from the push is
  /// given once, when the offer has been read.
  Widget _offerPage(BuildContext context, GoRouterState state) {
    final substituteId = _substituteId;
    if (substituteId == null) return const SizedBox.shrink();
    final offerId = state.pathParameters['offerId']!;
    final answer = answerOf(state.uri.queryParameters['svar']);
    return BlocProvider(
      create:
          (_) => OfferAnswerCubit(
            data: widget.substituteData,
            actions: widget.substituteActions,
            substituteId: substituteId,
            offerId: offerId,
            clock: widget.clock,
          )..start(answer: answer),
      child: OfferView(
        onClose: () => context.canPop() ? context.pop() : context.go('/vikar'),
      ),
    );
  }

  /// Until the staff screens in step 10.
  Widget _staffStart() {
    final auth = _auth.state;
    return auth is SignedIn
        ? SignedInView(session: auth.session, appName: 'Innhopp')
        : const SizedBox.shrink();
  }

  @override
  void dispose() {
    unawaited(_authListener.cancel());
    unawaited(_endSubstitute());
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
        // Norwegian in Flutter's own widgets: dates, tooltips and screen
        // reader texts (step 9B).
        locale: const Locale('nb'),
        supportedLocales: const [Locale('nb'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    );
  }
}

/// Where the mobile app should be for a login state. Null means stay.
/// Anywhere under your own start page is fine, such as an offer.
String? mobileRedirect(AuthState auth, String location) {
  final home = switch (auth) {
    SignedIn(:final session) => session.isSubstitute ? '/vikar' : '/ansatt',
    _ => '/logg-inn',
  };
  final inside = location == home || location.startsWith('$home/');
  return inside ? null : home;
}

/// The offer screen, with the answer from a button in the push.
String offerLocation(String offerId, PushAction action) {
  final path = '/vikar/tilbud/${Uri.encodeComponent(offerId)}';
  return switch (action) {
    PushAction.open => path,
    PushAction.yes => '$path?svar=ja',
    PushAction.no => '$path?svar=nei',
  };
}

/// The answer in ?svar=, or null for none.
PushAnswer? answerOf(String? svar) => switch (svar) {
  'ja' => PushAnswer.yes,
  'nei' => PushAnswer.no,
  _ => null,
};

SubstituteTab tabOf(String location) {
  if (location.startsWith('/vikar/oppdrag')) return SubstituteTab.shifts;
  if (location.startsWith('/vikar/profil')) return SubstituteTab.profile;
  return SubstituteTab.day;
}

String tabLocation(SubstituteTab tab) => switch (tab) {
  SubstituteTab.day => '/vikar',
  SubstituteTab.shifts => '/vikar/oppdrag',
  SubstituteTab.profile => '/vikar/profil',
};
