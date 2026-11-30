import 'dart:async';

import 'package:flutter/foundation.dart';

/// Turns a stream into a [Listenable], so go_router can run its redirect
/// again every time the AuthCubit changes state:
///   GoRouter(refreshListenable: StreamListenable(cubit.stream), ...)
class StreamListenable extends ChangeNotifier {
  StreamListenable(Stream<Object?> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
