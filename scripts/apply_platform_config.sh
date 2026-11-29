#!/usr/bin/env bash
set -euo pipefail

PLATFORM="${1:-android}"

if [ "$PLATFORM" = "android" ]; then
  mkdir -p android/app/src/main/kotlin/com/spitizen/spitizen
  cp android/overrides/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
  cp android/overrides/MainActivity.kt android/app/src/main/kotlin/com/spitizen/spitizen/MainActivity.kt

  if [ -f android/app/build.gradle.kts ]; then
    sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/g' android/app/build.gradle.kts
    if [ -f android/key.properties ] && ! grep -q "spitizenRelease" android/app/build.gradle.kts; then
      sed -i '1i import java.util.Properties' android/app/build.gradle.kts
      cat >> android/app/build.gradle.kts <<'GRADLEEOF'

val spitizenKeyProps = Properties().apply {
    rootProject.file("key.properties").inputStream().use { load(it) }
}
android {
    signingConfigs {
        create("spitizenRelease") {
            storeFile = file(spitizenKeyProps.getProperty("storeFile"))
            storePassword = spitizenKeyProps.getProperty("storePassword")
            keyAlias = spitizenKeyProps.getProperty("keyAlias")
            keyPassword = spitizenKeyProps.getProperty("keyPassword")
        }
    }
    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("spitizenRelease")
        }
    }
}
GRADLEEOF
    fi
  elif [ -f android/app/build.gradle ]; then
    sed -i 's/minSdkVersion flutter.minSdkVersion/minSdkVersion 24/g' android/app/build.gradle
    sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/g' android/app/build.gradle
  fi

  node scripts/generate_icons.js
  echo "Applied Spotizen Android manifest, MainActivity & Gradle overrides."
fi
