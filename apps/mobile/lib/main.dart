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
      staffData: FirestoreStaffData(),
      staffActions: FirebaseStaffActions(),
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
///   /vikar/preferanser   når jeg vil jobbe, full screen (step 9B2)
///   /vikar/utilgjengelig sett meg utilgjengelig, full screen (step 9B2)
///   /vikar/mine-data     alt som er lagret om meg, full screen (step 9B2)
///
/// The staff part (step 10B):
///   /ansatt                  mine fravær, and «Meld fravær»
///   /ansatt/meld             meld fravær
///   /ansatt/fravaer/:id      one absence. ?forste= is the first dispatch
///                            time, right after reporting: the receipt.
class MobileApp extends StatefulWidget {
  const MobileApp({
    super.key,
    required this.authService,
    required this.substituteData,
    required this.substituteActions,
    required this.staffData,
    required this.staffActions,
    this.pushFor,
    this.clock,
  });

  final AuthService authService;
  final SubstituteData substituteData;
  final SubstituteActions substituteActions;
  final StaffData staffData;
  final StaffActions staffActions;

  /// Push for whoever is logged in. Null means no push, as in most tests.
  final PushService Function(Session session)? pushFor;

  /// Now, for tests. The phone's clock otherwise.
  final DateTime Function()? clock;

  @override
  State<MobileApp> createState() => _MobileAppState();
}

class _MobileAppState extends State<MobileApp> {
  late final AuthCubit _auth = AuthCubit(widget.authService)..start();
  final _rootKey = GlobalKey<NavigatorState>();

  /// Who is logged in: `substitute:<id>` or `staff:<id>`, so a new login
  /// starts over and the same one does nothing.
  String? _sessionKey;

  /// While a substitute is logged in: who she is, her day and shifts, and
  /// her profile.
  String? _substituteId;
  DayCubit? _day;
  ProfileCubit? _profile;

  /// While a staff member is logged in (step 10B): who, and her absences.
  StaffClaims? _staff;
  StaffHomeCubit? _staffHome;

  /// Push, for both.
  PushService? _push;
  StreamSubscription<PushTap>? _taps;
  late final StreamSubscription<AuthState> _authListener;

  @override
  void initState() {
    super.initState();
    _authListener = _auth.stream.listen(_onAuthChanged);
    _onAuthChanged(_auth.state);
  }

  /// Starts and stops what belongs to a login. The cubits are made before
  /// anything awaits, so they are there when the router builds the start
  /// page for the same change.
  void _onAuthChanged(AuthState state) {
    final claims = state is SignedIn ? state.session.claims : null;
    final key = switch (claims) {
      SubstituteClaims(:final substituteId) => 'substitute:$substituteId',
      StaffClaims(:final staffId) => 'staff:$staffId',
      _ => null,
    };
    if (key == _sessionKey) return;
    unawaited(_endSession());
    if (state is! SignedIn || key == null) return;
    _sessionKey = key;

    switch (claims) {
      case SubstituteClaims(:final substituteId):
        _substituteId = substituteId;
        _day = DayCubit(
          data: widget.substituteData,
          substituteId: substituteId,
          clock: widget.clock,
        )..start();
        _profile = ProfileCubit(
          data: widget.substituteData,
          substituteId: substituteId,
          clock: widget.clock,
        )..start();
      case final StaffClaims staff:
        _staff = staff;
        _staffHome = StaffHomeCubit(
          data: widget.staffData,
          staffId: staff.staffId,
          clock: widget.clock,
        )..start();
      default:
        return;
    }

    final pushFor = widget.pushFor;
    if (pushFor != null) {
      final push = pushFor(state.session);
      _push = push;
      _taps = push.taps.listen(_openFromPush);
      unawaited(
        push.start().catchError((Object _) {
          // No push on this device: substitutes get SMS instead.
        }),
      );
    }
  }

  Future<void> _endSession() async {
    final day = _day;
    final profile = _profile;
    final staffHome = _staffHome;
    final push = _push;
    final taps = _taps;
    _sessionKey = null;
    _substituteId = null;
    _day = null;
    _profile = null;
    _staff = null;
    _staffHome = null;
    _push = null;
    _taps = null;
    // All asked for at once, so the timers stop right away.
    await Future.wait([
      if (day != null) day.close(),
      if (profile != null) profile.close(),
      if (staffHome != null) staffHome.close(),
      if (taps != null) taps.cancel(),
      if (push != null) push.stop(),
    ]);
  }

  /// A tap on a push. An offer opens with the button's answer, and the
  /// offer screen tells the server it was opened, so no SMS follows. «Timene
  /// dine er dekket» opens her absences.
  void _openFromPush(PushTap tap) {
    switch (tap.target) {
      case PushTarget.offer:
        _router.go(offerLocation(tap.offerId, tap.action));
      case PushTarget.myAbsences:
        _router.go(staffHomeLocation);
    }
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
          final profile = _profile;
          if (day == null || profile == null) return const SizedBox.shrink();
          return MultiBlocProvider(
            providers: [
              BlocProvider.value(value: day),
              BlocProvider.value(value: profile),
            ],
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
              GoRoute(
                path: 'preferanser',
                parentNavigatorKey: _rootKey,
                builder: _preferencesPage,
              ),
              GoRoute(
                path: 'utilgjengelig',
                parentNavigatorKey: _rootKey,
                builder: _unavailablePage,
              ),
              GoRoute(
                path: 'mine-data',
                parentNavigatorKey: _rootKey,
                builder: _myDataPage,
              ),
            ],
          ),
          GoRoute(
            path: '/vikar/oppdrag',
            builder:
                (context, state) => MyShiftsView(
                  onOpenOffer:
                      (offerId) =>
                          context.push(offerLocation(offerId, PushAction.open)),
                  onSetUnavailable: () => context.push(unavailableLocation),
                ),
          ),
          GoRoute(
            path: '/vikar/profil',
            builder:
                (context, state) => ProfileView(
                  onEditPreferences: () => context.push(preferencesLocation),
                  onSetUnavailable: () => context.push(unavailableLocation),
                  onOpenMyData: () => context.push(myDataLocation),
                ),
          ),
        ],
      ),
      GoRoute(
        path: staffHomeLocation,
        builder: _staffHomePage,
        routes: [
          GoRoute(path: 'meld', builder: _reportPage),
          GoRoute(path: 'fravaer/:absenceId', builder: _absencePage),
        ],
      ),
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
      child: OfferView(onClose: () => _close(context)),
    );
  }

  /// Closes a full screen page: back to where she came from, or the day.
  void _close(BuildContext context) =>
      context.canPop() ? context.pop() : context.go('/vikar');

  /// The draft starts from the preferences she has now.
  Widget _preferencesPage(BuildContext context, GoRouterState state) {
    final preferences = _profile?.state.profile?.preferences;
    if (preferences == null) return const SizedBox.shrink();
    return BlocProvider(
      create:
          (_) => PreferencesCubit(
            actions: widget.substituteActions,
            current: preferences,
          ),
      child: PreferencesView(
        onClose: () => _close(context),
        onSaved: () => _close(context),
      ),
    );
  }

  /// The list of periods comes from the profile, which follows Firestore.
  Widget _unavailablePage(BuildContext context, GoRouterState state) {
    final profile = _profile;
    if (profile == null) return const SizedBox.shrink();
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: profile),
        BlocProvider(
          create:
              (_) => UnavailableCubit(
                actions: widget.substituteActions,
                clock: widget.clock,
              ),
        ),
      ],
      child: UnavailableView(onClose: () => _close(context)),
    );
  }

  Widget _myDataPage(BuildContext context, GoRouterState state) {
    if (_substituteId == null) return const SizedBox.shrink();
    return BlocProvider(
      create: (_) => MyDataCubit(actions: widget.substituteActions)..load(),
      child: MyDataView(onClose: () => _close(context)),
    );
  }

  // -------------------------------------------------------------------------
  // Staff (step 10B)

  Widget _staffHomePage(BuildContext context, GoRouterState state) {
    final home = _staffHome;
    if (home == null) return const SizedBox.shrink();
    return BlocProvider.value(
      value: home,
      child: StaffHomeView(
        onReport: () => context.push(reportLocation),
        onOpenAbsence: (id) => context.push(absenceLocation(id)),
      ),
    );
  }

  /// Back to the start page.
  void _closeStaff(BuildContext context) =>
      context.canPop() ? context.pop() : context.go(staffHomeLocation);

  Widget _reportPage(BuildContext context, GoRouterState state) {
    final staff = _staff;
    if (staff == null) return const SizedBox.shrink();
    return BlocProvider(
      create:
          (_) => ReportAbsenceCubit(
            data: widget.staffData,
            actions: widget.staffActions,
            tenantId: staff.tenantId,
            // Staff belong to one school.
            schoolId: staff.schoolIds.first,
            staffId: staff.staffId,
            clock: widget.clock,
          )..start(),
      child: ReportAbsenceView(
        onClose: () => _closeStaff(context),
        // The receipt replaces the form, so Ferdig goes to the start page.
        onSent:
            (receipt) => context.go(
              absenceLocation(
                receipt.absenceId!,
                firstDispatchAt: receipt.firstDispatchAt,
              ),
            ),
      ),
    );
  }

  Widget _absencePage(BuildContext context, GoRouterState state) {
    final staff = _staff;
    if (staff == null) return const SizedBox.shrink();
    final absenceId = state.pathParameters['absenceId']!;
    final first = state.uri.queryParameters['forste'];
    return BlocProvider(
      create:
          (_) => AbsenceCubit(
            data: widget.staffData,
            actions: widget.staffActions,
            staffId: staff.staffId,
            absenceId: absenceId,
          )..start(),
      child: AbsenceView(
        onDone: () => _closeStaff(context),
        firstDispatchAt: first == null ? null : DateTime.tryParse(first),
        now: (widget.clock ?? DateTime.now)(),
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_authListener.cancel());
    unawaited(_endSession());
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

const preferencesLocation = '/vikar/preferanser';
const unavailableLocation = '/vikar/utilgjengelig';
const myDataLocation = '/vikar/mine-data';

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

const staffHomeLocation = '/ansatt';
const reportLocation = '/ansatt/meld';

/// One absence. With [firstDispatchAt], right after reporting: the receipt.
String absenceLocation(String absenceId, {DateTime? firstDispatchAt}) {
  final path = '/ansatt/fravaer/${Uri.encodeComponent(absenceId)}';
  return firstDispatchAt == null
      ? path
      : '$path?forste=${Uri.encodeComponent(firstDispatchAt.toUtc().toIso8601String())}';
}
