#!/usr/bin/env bash
# flutter create ile üretilen ios/ klasörünü uygulamaya göre yamalar.
set -euo pipefail

PLIST="ios/Runner/Info.plist"
add_key() {
  /usr/libexec/PlistBuddy -c "Add :$1 string $2" "$PLIST" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Set :$1 $2" "$PLIST"
}

add_key NSCameraUsageDescription "Sıçrama ve çeviklik testlerini kaydetmek ve postür fotoğrafı çekmek için kamera kullanılır."
add_key NSPhotoLibraryUsageDescription "Postür analizi için galeriden fotoğraf veya video seçmenizi sağlar."
add_key NSPhotoLibraryAddUsageDescription "Analiz görüntülerini kaydetmek için kullanılır."
add_key NSMicrophoneUsageDescription "Video seçme ve çekme bileşeni mikrofon izni isteyebilir; ses kaydedilmez."
add_key CFBundleDisplayName "Bilge Analiz"

# Vision gövde iskeleti için en az iOS 15.
perl -pi -e 's/IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;/IPHONEOS_DEPLOYMENT_TARGET = 15.0;/g' ios/Runner.xcodeproj/project.pbxproj

# Yeni Flutter sürümleri Podfile'ı ilk derlemeye kadar üretmez; yoksa şablondan oluştur.
if [ ! -f ios/Podfile ]; then
  FLUTTER_BIN="$(command -v flutter || true)"
  if [ -n "$FLUTTER_BIN" ]; then
    FLUTTER_ROOT_DIR="$(cd "$(dirname "$FLUTTER_BIN")/.." && pwd -P)"
    for t in Podfile-ios-swift Podfile-ios-objc; do
      TEMPLATE="$FLUTTER_ROOT_DIR/packages/flutter_tools/templates/cocoapods/$t"
      if [ -f "$TEMPLATE" ]; then
        cp "$TEMPLATE" ios/Podfile
        break
      fi
    done
  fi
fi

if [ -f ios/Podfile ]; then
  if grep -qE "^#?[[:space:]]*platform :ios" ios/Podfile; then
    perl -pi -e "s/^#?\\s*platform :ios.*\$/platform :ios, '15.0'/" ios/Podfile
  else
    { echo "platform :ios, '15.0'"; cat ios/Podfile; } > ios/Podfile.new && mv ios/Podfile.new ios/Podfile
  fi
  echo "Podfile yamalandı."
else
  echo "UYARI: Podfile üretilemedi; derleme sırasında Flutter oluşturacak."
fi
echo "iOS yamaları uygulandı."
