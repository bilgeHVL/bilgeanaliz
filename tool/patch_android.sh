#!/usr/bin/env bash
# flutter create ile üretilen android/ klasörünü uygulamaya göre yamalar.
set -euo pipefail

MANIFEST="android/app/src/main/AndroidManifest.xml"
if [ -f "$MANIFEST" ]; then
  # Uygulama adı
  perl -pi -e 's/android:label="[^"]*"/android:label="Atlas Perform"/' "$MANIFEST"
  # Kamera izni eklenti manifestinde de var; burada açıkça belirtmek zararsızdır.
  if ! grep -q "android.permission.CAMERA" "$MANIFEST"; then
    perl -0pi -e 's/<manifest([^>]*)>/<manifest$1>\n    <uses-permission android:name="android.permission.CAMERA"\/>\n    <uses-feature android:name="android.hardware.camera" android:required="false"\/>/' "$MANIFEST"
  fi
fi

# CameraX ve ML Kit için en az API 24 kullan (Flutter varsayılanı daha düşük olabilir).
for f in android/app/build.gradle android/app/build.gradle.kts; do
  if [ -f "$f" ]; then
    perl -pi -e 's/minSdk(Version)?\s*=?\s*flutter\.minSdkVersion/minSdk = 24/' "$f"
    perl -pi -e 's/minSdkVersion\s+flutter\.minSdkVersion/minSdkVersion 24/' "$f"
  fi
done
# Uygulama simgesi (klasik + uyarlanabilir)
RES="android/app/src/main/res"
if [ -d "$RES" ]; then
  cp -R tool/icons/android/. "$RES"/
  echo "Simge kopyalandı."
fi
echo "Android yamaları uygulandı."
