import 'package:flutter_bloc/flutter_bloc.dart';

class AutoScrollCubit extends Cubit<bool> {
  AutoScrollCubit() : super(false);

  void toggle() {
    if (!isClosed) emit(!state);
  }

  void start() {
    if (!isClosed) emit(true);
  }

  void stop() {
    if (!isClosed) emit(false);
  }
} 