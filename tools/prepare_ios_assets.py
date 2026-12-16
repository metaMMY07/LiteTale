"""Select assets for the iOS build checkout before Flutter builds its bundle."""

import sys
from pathlib import Path


pubspec = Path(sys.argv[1])
# The iOS reader now needs the same pagination engine and license as Android.
text = pubspec.read_text(encoding="utf-8")
for name in ("artwork_probe.js", "foliate_paginator.js", "foliate_LICENSE.txt", "page_engine.js"):
    asset = f"lib/assets/epub_{name}"
    if f"- {asset}" not in text or not (pubspec.parent / asset).is_file():
        raise SystemExit(f"Missing iOS EPUB asset: {asset}")
