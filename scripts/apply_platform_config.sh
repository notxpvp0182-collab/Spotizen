#!/usr/bin/env bash
set -euo pipefail

PLATFORM="${1:-android}"

if [ "$PLATFORM" = "android" ]; then
  mkdir -p android/app/src/main/kotlin/com/spitizen/spitizen
  mkdir -p android/app/src/main/res/drawable
  cp android/overrides/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
  cp android/overrides/MainActivity.kt android/app/src/main/kotlin/com/spitizen/spitizen/MainActivity.kt
  cp android/overrides/ic_notification.xml android/app/src/main/res/drawable/ic_notification.xml

  if [ -f android/app/build.gradle.kts ]; then
    sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/g' android/app/build.gradle.kts
  elif [ -f android/app/build.gradle ]; then
    sed -i 's/minSdkVersion flutter.minSdkVersion/minSdkVersion 24/g' android/app/build.gradle
    sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/g' android/app/build.gradle
  fi

  node scripts/generate_icons.js
  echo "Applied Spotizen Android manifest, MainActivity, notification vector & red launcher icons."
fi
