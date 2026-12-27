#!/bin/sh
# Builds the stem mode's player for the simulator: what main.m says it is.
set -e
SRC=$(cd "$(dirname "$0")/../../tweak/Sources" && pwd)
OUT=$(dirname "$0")/build
ARCH=$(uname -m)
rm -rf "$OUT"; mkdir -p "$OUT/StemDeck.app"
P="$SRC"/Redesigned/Player
xcrun -sdk iphonesimulator clang -target "$ARCH"-apple-ios17.0-simulator -fobjc-arc -g -O2 -DSG_HARNESS=1 -DSG_VERSION='"x"' \
    -I"$SRC" -I"$P" -isysroot "$(xcrun --sdk iphonesimulator --show-sdk-path)" -Wno-deprecated-declarations \
    "$(dirname "$0")/main.m" "$(dirname "$0")/../scene.m" \
    "$P"/PlayerStems.m "$P"/PlayerStemBar.m "$P"/PlayerStemRing.m "$P"/PlayerStemOptions.m "$P"/PlayerStemStrategy.m "$P"/PlayerMashup.m \
    "$SRC"/Redesigned/Kit/SGRTokens.m "$SRC"/Redesigned/Kit/SGRGlass.m "$SRC"/Redesigned/Kit/SGRGlyph.m "$SRC"/Redesigned/Kit/SGRPalette.m "$SRC"/Redesigned/Kit/SGRRestyle.m \
    "$SRC"/Settings/SGMarquee.m "$SRC"/Settings/SGPage.m "$SRC"/Settings/SGPageStyle.m "$SRC"/Settings/SGRestartBar.m "$SRC"/Settings/SGModPage.m "$SRC"/Settings/SGPictureCell.m "$SRC"/Settings/SGGlowSwitch.m \
    "$SRC"/Core/SGLanguage.m "$SRC"/Core/Languages/*.m "$SRC"/Core/SGLog.m "$SRC"/Core/SGPrefs.m "$SRC"/Core/SGViewTree.m "$SRC"/Core/SGFlagForce.m "$SRC"/Core/SGUIMode.m "$SRC"/Core/SGBackdrop.m "$SRC"/Core/SGBackdropLuma.m "$SRC"/Core/SGVitrineMark.m "$SRC"/Core/SGLRU.m \
    "$SRC"/Core/SGGlass.m "$SRC"/Core/SGLegacyGlass.m "$SRC"/Core/SGGlassTouch.m "$SRC"/Shared/Sing/SGSingBeat.m \
    -framework UIKit -framework QuartzCore -framework CoreGraphics -framework CoreText -framework CoreImage -framework Foundation -framework Symbols -framework Accelerate -framework Metal -framework AVFoundation -lz \
    -o "$OUT/StemDeck.app/StemDeck"
cat > "$OUT/StemDeck.app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>StemDeck</string>
<key>CFBundleIdentifier</key><string>com.stemfy.stemdeck</string>
<key>CFBundleName</key><string>StemDeck</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>UIUserInterfaceStyle</key><string>Dark</string>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict>
  <key>UIApplicationSupportsMultipleScenes</key><false/>
  <key>UISceneConfigurations</key><dict>
    <key>UIWindowSceneSessionRoleApplication</key><array><dict>
      <key>UISceneConfigurationName</key><string>Default</string>
      <key>UISceneDelegateClassName</key><string>SGRHarnessScene</string>
    </dict></array>
  </dict>
</dict>
</dict></plist>
PLIST
echo "built $OUT/StemDeck.app"
