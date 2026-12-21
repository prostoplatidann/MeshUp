#!/usr/bin/env python3
"""Offline preflight when the Flutter SDK isn't installed (CI still analyzes/tests)."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
pub = (root / 'pubspec.yaml').read_text()
version, build = re.search(r'^version: ([\d.]+(?:-beta\.\d+)?)\+(\d+)$', pub, re.M).groups()
updater = (root / 'lib/core/services/app_updater_service.dart').read_text()
assert f"currentVersion = '{version}'" in updater and f'currentBuildNumber = {build};' in updater
package = re.search(r'^name: (.+)$', pub, re.M)[1]
for folder in ['lib', 'test']:
    for file in (root / folder).rglob('*.dart'):
        for uri in re.findall(r"^(?:import|part|part of) ['\"]([^'\"]+)", file.read_text(), re.M):
            if uri.startswith('dart:'):
                continue
            if uri.startswith('package:'):
                pkg, rel = uri[8:].split('/', 1)
                if pkg != package:
                    assert re.search(rf'^  {re.escape(pkg)}:', pub, re.M), (file, uri)
                    continue
                path = root / 'lib' / rel
            else:
                path = file.parent / uri
            assert path.is_file(), (file, uri)
print(f'OK: {version}+{build}, Dart imports, parts and declared packages')
