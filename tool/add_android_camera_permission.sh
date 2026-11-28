#!/usr/bin/env bash
# Adds the camera permission to the Android manifest created by `flutter create`.
# Safe to run more than once. Run it from the project folder.
set -euo pipefail

MANIFEST="android/app/src/main/AndroidManifest.xml"

if [ ! -f "$MANIFEST" ]; then
  echo "Cannot find $MANIFEST. Run 'flutter create --platforms=android ...' first." >&2
  exit 1
fi

if grep -q 'android.permission.CAMERA' "$MANIFEST"; then
  echo "Camera permission already present."
  exit 0
fi

# Insert right after the opening <manifest ...> tag (GNU sed).
sed -i '0,/<manifest[^>]*>/s//&\
    <uses-permission android:name="android.permission.CAMERA"\/>\
    <uses-feature android:name="android.hardware.camera" android:required="false"\/>/' "$MANIFEST"

echo "Added the camera permission to $MANIFEST."
