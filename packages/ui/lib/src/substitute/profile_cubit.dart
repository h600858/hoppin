import 'dart:async';

import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum ProfileStatus { loading, ready, failed }

class ProfileState {
  const ProfileState({
    required this.status,
    required this.profile,
    required this.stats,
    required this.schoolNames,
    required this.periods,
  });

  static const loading = ProfileState(
    status: ProfileStatus.loading,
    profile: null,
    stats: null,
    schoolNames: [],
    periods: [],
  );

  final ProfileStatus status;

  /// Set when [status] is ready.
  final Substitute? profile;

  /// Null for a new substitute without history.
  final SubstituteStats? stats;

  /// The schools she works for, in the order of the profile.
  final List<String> schoolNames;

  /// Her periods of unavailability that are not over, the first one first.
  final List<Doc<Availability>> periods;

  ProfileState copyWith({
    ProfileStatus? status,
    Substitute? profile,
    SubstituteStats? stats,
    bool clearStats = false,
    List<String>? schoolNames,
    List<Doc<Availability>>? periods,
  }) => ProfileState(
    status: status ?? this.status,
    profile: profile ?? this.profile,
    stats: clearStats ? null : (stats ?? this.stats),
    schoolNames: schoolNames ?? this.schoolNames,
    periods: periods ?? this.periods,
  );
}

/// The profile tab (step 9B2, sketch 04): her profile, her stats, the schools
/// and her periods of unavailability, all as live streams. When she saves new
/// preferences or a period, the screen changes as soon as Firestore has it.
class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit({
    required SubstituteData data,
    required this.substituteId,
    DateTime Function()? clock,
  }) : _data = data,
       _clock = clock ?? DateTime.now,
       super(ProfileState.loading);

  final SubstituteData _data;
  final String substituteId;
  final DateTime Function() _clock;

  final List<StreamSubscription<Object?>> _main = [];
  final Map<String, StreamSubscription<Object?>> _schoolSubs = {};
  final Map<String, String> _schoolNames = {};
  List<Doc<Availability>> _periods = const [];

  /// Starts listening. Call once.
  void start() {
    _main
      ..add(
        _data.watchProfile(substituteId).listen((profile) {
          if (profile == null) {
            _fail();
            return;
          }
          for (final id in profile.schoolIds) {
            _followSchool(id);
          }
          _emit(profile: profile);
        }, onError: (Object _) => _fail()),
      )
      ..add(
        _data.watchStats(substituteId).listen((stats) {
          if (isClosed) return;
          emit(
            stats == null
                ? state.copyWith(clearStats: true)
                : state.copyWith(stats: stats),
          );
        }, onError: (Object _) {}),
      )
      ..add(
        _data.watchAvailability(substituteId).listen((periods) {
          _periods = periods;
          _emit();
        }, onError: (Object _) {}),
      );
  }

  /// After a failure: starts over.
  Future<void> retry() async {
    await _stop();
    _schoolNames.clear();
    _periods = const [];
    emit(ProfileState.loading);
    start();
  }

  void _followSchool(String schoolId) {
    _schoolSubs[schoolId] ??= _data.watchSchool(schoolId).listen((school) {
      if (school != null) {
        _schoolNames[schoolId] = school.name;
        _emit();
      }
    }, onError: (Object _) {});
  }

  void _emit({Substitute? profile}) {
    if (isClosed) return;
    final current = profile ?? state.profile;
    if (current == null) {
      // Periods may come before the profile: keep them for later.
      return;
    }
    final now = _clock();
    final periods =
        _periods
            .where(
              (p) =>
                  p.data.kind == AvailabilityKind.unavailable &&
                  p.data.endsAt.isAfter(now),
            )
            .toList()
          ..sort((a, b) => a.data.startsAt.compareTo(b.data.startsAt));
    emit(
      state.copyWith(
        status: ProfileStatus.ready,
        profile: current,
        schoolNames: [
          for (final id in current.schoolIds)
            if (_schoolNames[id] case final name?) name,
        ],
        periods: periods,
      ),
    );
  }

  void _fail() {
    if (!isClosed) emit(state.copyWith(status: ProfileStatus.failed));
  }

  Future<void> _stop() async {
    // Every cancel is asked for at once.
    final cancels = [
      for (final sub in [..._main, ..._schoolSubs.values]) sub.cancel(),
    ];
    _main.clear();
    _schoolSubs.clear();
    await Future.wait(cancels);
  }

  @override
  Future<void> close() async {
    await _stop();
    return super.close();
  }
}
