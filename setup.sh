#!/bin/sh
set -e
cd "$(dirname "$0")/app"
flutter create . --project-name transparent_welfare --org com.transparentwelfare --platforms android,web
dart run tool/after_create.dart
flutter pub get
echo "Setup complete. Now run:  cd app && flutter run"
