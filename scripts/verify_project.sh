#!/usr/bin/env bash
set -euo pipefail

SKIP_NPM_INSTALL=false
if [ "${1:-}" = "--skip-npm-install" ]; then
  SKIP_NPM_INSTALL=true
fi

echo "=== [1/4] Verifying Spotizen project structure ==="
REQUIRED_FILES=(
  "pubspec.yaml"
  "lib/main.dart"
  "lib/core/services/api_client.dart"
  "lib/core/services/audio_handler.dart"
  "lib/core/services/player_controller.dart"
  "lib/core/services/storage_service.dart"
  "lib/ui/pages/home_page.dart"
  "lib/ui/pages/search_page.dart"
  "lib/ui/pages/library_page.dart"
  "lib/ui/pages/now_playing_page.dart"
  "lib/ui/pages/queue_sheet.dart"
  "lib/ui/pages/settings_page.dart"
  "lib/ui/shell/spotizen_shell.dart"
  "backend/src/index.js"
  "backend/src/lavalink.js"
  "backend/src/streamResolver.js"
  "backend/test/backend.test.js"
  "android/overrides/AndroidManifest.xml"
  "android/overrides/MainActivity.kt"
  "windows/overrides/branding.ps1"
  ".github/workflows/android-build.yml"
  ".github/workflows/windows-build.yml"
  ".github/workflows/backend-ci.yml"
  "test/spotizen_test.dart"
)

for f in "${REQUIRED_FILES[@]}"; do
  if [ ! -f "$f" ]; then
    echo "FAIL: Missing required file: $f"
    exit 1
  fi
done
echo "PASS: All ${#REQUIRED_FILES[@]} core files present."

echo "=== [2/4] Auditing Android manifest permissions ==="
FORBIDDEN_PERMS="READ_CONTACTS|READ_SMS|SEND_SMS|READ_CALL_LOG|ACCESS_FINE_LOCATION|CAMERA|RECORD_AUDIO|REQUEST_INSTALL_PACKAGES|QUERY_ALL_PACKAGES"
if grep -Eq "$FORBIDDEN_PERMS" android/overrides/AndroidManifest.xml; then
  echo "FAIL: Unnecessary sensitive Android permission detected!"
  exit 1
fi
echo "PASS: Android permissions are minimal and legitimate."

echo "=== [3/4] Auditing repository for accidental secret leaks ==="
SECRET_PATTERNS="ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY"
if grep -rnE --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=.dart_tool --exclude-dir=build "$SECRET_PATTERNS" . ; then
  echo "FAIL: Possible token or private key found in source files!"
  exit 1
fi
if [ -f backend/.env ]; then
  echo "NOTE: backend/.env exists locally (ignored by .gitignore — verify never committed)."
fi
echo "PASS: No secrets, tokens, or signing keys found in source files."

echo "=== [4/4] Running backend tests ==="
pushd backend >/dev/null
if [ "$SKIP_NPM_INSTALL" = false ] && [ ! -d node_modules ]; then
  npm install
fi
npm test
popd >/dev/null

echo ""
echo "ALL LOCAL SPOTIZEN CHECKS PASSED!"
