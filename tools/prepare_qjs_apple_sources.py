"""Materialize/check pinned QuickJS Apple sources for local CocoaPods plugins.

CocoaPods does not run prepare_command for :path development dependencies.
Commit these deterministic files so device builds do not depend on that hook.
"""
import argparse
from pathlib import Path
import hashlib
import json

root = Path(__file__).resolve().parents[1] / 'third_party/flutter_qjs'
parser = argparse.ArgumentParser()
parser.add_argument('--write', action='store_true')
args = parser.parse_args()
source = root / 'cxx'
version = (source / 'quickjs-ng/VERSION').read_text().strip()
files = {p.name: p.read_bytes() for p in (source / 'quickjs-ng').iterdir() if p.is_file()}
files['ffi.cpp'] = (source / 'ffi.cpp').read_bytes()
files['ffi.h'] = (source / 'ffi.h').read_bytes().replace(b'"quickjs-ng/quickjs.h"', b'"quickjs.h"')
files['quickjs.c'] = f'#define CONFIG_VERSION "{version}"\n#define DUMP_LEAKS 1\n'.encode() + files['quickjs.c']
manifest = {}
for platform in ('ios', 'macos'):
    folder = root / platform / 'cxx'
    if args.write:
        folder.mkdir(parents=True, exist_ok=True)
    for name, content in sorted(files.items()):
        target = folder / name
        if args.write:
            target.write_bytes(content)
        if not target.exists() or target.read_bytes() != content:
            raise SystemExit(f'Apple QuickJS source out of sync: {target}')
        manifest[f'{platform}/cxx/{name}'] = hashlib.sha256(content).hexdigest()
if args.write:
    (root / 'APPLE_SOURCES.json').write_text(json.dumps(manifest, indent=2)+'\n', encoding='utf-8')
print(f'QuickJS Apple sources verified: {len(manifest)} files')
