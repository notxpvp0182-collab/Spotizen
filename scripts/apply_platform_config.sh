#!/usr/bin/env bash
set -euo pipefail

PLATFORM="${1:-android}"

if [ "$PLATFORM" = "android" ]; then
  mkdir -p android/app/src/main/kotlin/com/spitizen/spitizen
  cp android/overrides/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
  cp android/overrides/MainActivity.kt android/app/src/main/kotlin/com/spitizen/spitizen/MainActivity.kt

  # Ensure minSdk >= 24 for ExoPlayer + modern foreground mediaPlayback service
  if [ -f android/app/build.gradle.kts ]; then
    sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/g' android/app/build.gradle.kts
    if ! grep -q "key.properties" android/app/build.gradle.kts; then
      cat >> android/app/build.gradle.kts <<'GRADLEEOF'

// Optional Spitizen Release Signing (reads local/CI key.properties only — never committed)
val spitizenKeyPropsFile = rootProject.file("key.properties")
if (spitizenKeyPropsFile.exists()) {
    val props = java.util.Properties().apply {
        spitizenKeyPropsFile.inputStream().use { load(it) }
    }
    android {
        signingConfigs {
            create("spitizenRelease") {
                storeFile = file(props.getProperty("storeFile"))
                storePassword = props.getProperty("storePassword")
                keyAlias = props.getProperty("keyAlias")
                keyPassword = props.getProperty("keyPassword")
            }
        }
        buildTypes {
            getByName("release") {
                signingConfig = signingConfigs.getByName("spitizenRelease")
            }
        }
    }
}
GRADLEEOF
    fi
  elif [ -f android/app/build.gradle ]; then
    sed -i 's/minSdkVersion flutter.minSdkVersion/minSdkVersion 24/g' android/app/build.gradle
    sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/g' android/app/build.gradle
  fi

  echo "Applied Spitizen Android manifest, MainActivity & Gradle overrides."
fi
