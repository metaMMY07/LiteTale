import 'dart:io';

import 'package:wild/methods.dart';

import 'screen_up_on_reading_property.dart';
import 'screen_up_on_scroll_property.dart';

bool _screenKeepOn = false;

Future _setKeepScreenOn(bool keepScreenOn) async {
  if (!(Platform.isAndroid || Platform.isIOS)) {
    return;
  }
  if (_screenKeepOn == keepScreenOn) {
    return;
  }
  _screenKeepOn = keepScreenOn;
  return setKeepScreenOn(keepScreenOn);
}

bool _keepScreenUpOnReading = false;
bool _keepScreenUpOnScroll = false;
bool _keepScreenUpOnComics = false;

bool get _shouldKeepScreenOn =>
    (_keepScreenUpOnReading && currentScreenUpOnReading) ||
    (_keepScreenUpOnScroll && currentScreenUpOnScroll) ||
    _keepScreenUpOnComics;

/// A comic reader owns this request only until it exits. Keep novel/scroll
/// requests independent so leaving comics cannot clear another active owner.
Future<void> setKeepScreenUpOnComics(bool enabled) async {
  if (_keepScreenUpOnComics == enabled) return;
  _keepScreenUpOnComics = enabled;
  await _setKeepScreenOn(_shouldKeepScreenOn);
}

Future setKeepScreenUpOnReading(bool keepScreenUpOnReading) async {
  if (_keepScreenUpOnReading == keepScreenUpOnReading) {
    return;
  }
  _keepScreenUpOnReading = keepScreenUpOnReading;
  await _setKeepScreenOn(_shouldKeepScreenOn);
}

Future setKeepScreenUpOnScroll(bool keepScreenUpOnScroll) async {
  if (_keepScreenUpOnScroll == keepScreenUpOnScroll) {
    return;
  }
  _keepScreenUpOnScroll = keepScreenUpOnScroll;
  await _setKeepScreenOn(_shouldKeepScreenOn);
}
