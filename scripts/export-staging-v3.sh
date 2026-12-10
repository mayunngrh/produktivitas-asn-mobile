#!/usr/bin/env bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_dir"
# Refuse to export an APK aimed at production.
rg -q 'environment = Environment.staging;' lib/core/config/app_config.dart
rg -q "stagingBaseUrl = 'https://kinerja-asn-staging.netlify.app/api'" lib/core/config/app_config.dart
flutter build apk --release --build-name=1.0.3 --build-number=3
artifact_path="$HOME/Desktop/KinerjaAsnStagingV3.apk"
cp build/app/outputs/flutter-apk/app-release.apk "$artifact_path"
printf 'Staging APK exported to %s\n' "$artifact_path"
