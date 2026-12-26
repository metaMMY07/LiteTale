import 'package:flutter_bloc/flutter_bloc.dart';

enum AutoScrollState {
  stopped,
  scrolling,
}

class AutoScrollCubit extends Cubit<AutoScrollState> {
  AutoScrollCubit() : super(AutoScrollState.stopped);

  void startScrolling() {
    emit(AutoScrollState.scrolling);
  }

  void stopScrolling() {
    emit(AutoScrollState.stopped);
  }
} 