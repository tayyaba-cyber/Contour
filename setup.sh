#!/usr/bin/env bash
# Generates the Android/iOS folders and applies required patches. Needs Flutter SDK.
set -e
flutter create . --org com.tayyaba --project-name contour --platforms android,ios
M=android/app/src/main/AndroidManifest.xml
sed -i 's/android:label="[^"]*"/android:label="Contour"/' $M
# Network access (Firebase + AI), notifications, camera.
grep -q 'android.permission.INTERNET' "$M" || sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <application#' $M
sed -i 's#<application#<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <uses-permission android:name="android.permission.CAMERA"/>\n    <uses-permission android:name="android.permission.VIBRATE"/>\n    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>\n    <application#' $M
G=android/app/build.gradle.kts
if [ -f "$G" ]; then
  sed -i '0,/compileOptions {/s//compileOptions {\n        isCoreLibraryDesugaringEnabled = true/' $G
  printf '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")\n}\n' >> $G
  # Firebase needs minSdk 23 or higher.
  sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 23/' $G
else
  G=android/app/build.gradle
  sed -i '0,/compileOptions {/s//compileOptions {\n        coreLibraryDesugaringEnabled true/' $G
  sed -i '0,/^dependencies {/s//dependencies {\n    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.0.4"/' $G
  grep -q '^dependencies {' $G || printf '\ndependencies {\n    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.0.4"\n}\n' >> $G
  sed -i 's/minSdkVersion flutter.minSdkVersion/minSdkVersion 23/' $G
fi
# "Soft chime" notification sound (and make sure release shrinking keeps it).
mkdir -p android/app/src/main/res/raw
cp assets/sounds/soft_chime.wav android/app/src/main/res/raw/soft_chime.wav
printf '<?xml version="1.0" encoding="utf-8"?>\n<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@raw/soft_chime" />\n' > android/app/src/main/res/raw/keep.xml
flutter pub get
