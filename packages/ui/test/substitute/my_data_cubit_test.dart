import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui/testing.dart';
import 'package:ui/ui.dart';

void main() {
  test('loads everything once, and can try again after a failure', () async {
    final actions =
        FakeSubstituteActions()..failure = const ActionFailure('unavailable');
    final cubit = MyDataCubit(actions: actions);
    await cubit.load();
    expect(cubit.state, isA<MyDataFailed>());

    actions
      ..failure = null
      ..myDataResult = testMyData();
    await cubit.load();
    final state = cubit.state as MyDataReady;
    expect(state.data.profile.name, 'Kari Nes');
    expect(actions.calls, ['myData', 'myData']);
  });
}
