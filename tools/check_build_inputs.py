#!/usr/bin/env python3
"""Fail early if a required source or platform file is absent from checkout."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent


def main() -> int:
    manifest = (ROOT / 'pubspec.yaml').read_text(encoding='utf-8')
    match = re.search(r'^  assets:\s*\n(?P<items>(?:    - [^\n]+\n)+)', manifest, re.M)
    if not match:
        print('No Flutter asset list found in pubspec.yaml', file=sys.stderr)
        return 1
    assets = [line.removeprefix('    - ').strip() for line in match.group('items').splitlines()]
    required = assets + [
        'android/app/build.gradle.kts',
        'android/app/src/main/AndroidManifest.xml',
        'android/app/src/main/kotlin/com/techtouchai/chemistry/MainActivity.kt',
        'android/gradle/wrapper/gradle-wrapper.properties',
        'windows/CMakeLists.txt',
        'windows/runner/CMakeLists.txt',
        'windows/runner/resources/app_icon.ico',
        'lib/main.dart',
    ]
    missing = [name for name in required if not (ROOT / name).exists()]
    if missing:
        for name in missing:
            print(f'Missing required input: {name}', file=sys.stderr)
        return 1
    print(f'Validated {len(required)} Flutter assets and platform inputs.')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
