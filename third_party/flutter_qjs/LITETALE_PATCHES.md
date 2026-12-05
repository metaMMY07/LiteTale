Upstream: https://github.com/Kyosee/flutter_qjs
Revision: 8feae95df7fb00455df129ad7a0dfec1d0e8d8e4
License: MIT (LICENSE); QuickJS retains its bundled license.

LiteTale changes:
- Android uses the project's installed NDK 27.0.12077973.
- qjs links with max-page-size=16384 for Android 16 KiB pages.
- iOS/macOS prebuild reads the bundled quickjs-ng/VERSION rather than the
  absent quickjs/VERSION directory, failing explicitly if it cannot be read.
- Apple cxx sources are materialized and checked by
  tools/prepare_qjs_apple_sources.py. Local CocoaPods :path dependencies skip
  prepare_command, so the podspec uses these committed, reproducible files.
- No runtime API changes. Source is vendored so CI and local builds use the
  same source and Android patch without changing the global package cache.
