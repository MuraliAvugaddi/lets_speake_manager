#!/bin/bash
# Build the Flutter web admin app on Vercel (uses STABLE Flutter, not master)
set -e

if [ ! -d flutter ]; then
  git clone https://github.com/flutter/flutter.git -b stable --depth 1
fi

export PATH="$PWD/flutter/bin:$PATH"

flutter --version
flutter config --enable-web
flutter pub get
flutter build web --release --no-wasm-dry-run