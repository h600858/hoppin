import 'package:domain/domain.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

sealed class MyDataState {
  const MyDataState();
}

final class MyDataLoading extends MyDataState {
  const MyDataLoading();
}

final class MyDataReady extends MyDataState {
  const MyDataReady(this.data);

  final MyData data;
}

final class MyDataFailed extends MyDataState {
  const MyDataFailed();
}

/// «Alt som er lagret om meg» (step 9B2, plan 10): one call to myData, which
/// gathers everything the system stores about her on the server. Read once
/// when the screen opens, not as a stream: it is a copy for her to read.
class MyDataCubit extends Cubit<MyDataState> {
  MyDataCubit({required SubstituteActions actions})
    : _actions = actions,
      super(const MyDataLoading());

  final SubstituteActions _actions;

  Future<void> load() async {
    emit(const MyDataLoading());
    try {
      final data = await _actions.myData();
      if (!isClosed) emit(MyDataReady(data));
    } on Exception {
      // No network (ActionFailure), or an answer that does not match the
      // schema (FormatException).
      if (!isClosed) emit(const MyDataFailed());
    }
  }
}
