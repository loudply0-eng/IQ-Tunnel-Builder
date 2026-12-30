#!/usr/bin/env bash
# Synthetic public QA. No production source, signer, credentials, or traffic.
set -euo pipefail
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}"
export ANDROID_HOME="$ANDROID_SDK_ROOT"
SDK="$ANDROID_SDK_ROOT"
TOOLS="$SDK/build-tools/35.0.0"
PLATFORM="$SDK/platforms/android-34/android.jar"
CMDLINE="$SDK/cmdline-tools/12.0"
if ! test -x "$CMDLINE/bin/sdkmanager"; then
  CMDLINE="$SDK/cmdline-tools/latest"
fi
MANAGER="$CMDLINE/bin/sdkmanager"
AVDMANAGER="$CMDLINE/bin/avdmanager"
test -f "$CMDLINE/source.properties" || { echo 'Missing command-line tool metadata'; exit 1; }
grep -E '^Pkg.Revision[[:space:]]*=' "$CMDLINE/source.properties"
grep -Fxq 'Pkg.Revision=12.0' "$CMDLINE/source.properties" || { echo 'Unexpected command-line tools revision'; exit 1; }
IMAGE='system-images;android-34;google_apis;x86_64'
test -x "$MANAGER" || { echo 'Missing SDK manager'; exit 1; }
test -x "$AVDMANAGER" || { echo 'Missing AVD manager'; exit 1; }
test -x "$TOOLS/aapt2" || { echo 'Missing pinned aapt2'; exit 1; }
test -x "$TOOLS/d8" || { echo 'Missing pinned d8'; exit 1; }
test -x "$TOOLS/apksigner" || { echo 'Missing pinned apksigner'; exit 1; }
test -f "$PLATFORM" || { echo 'Missing pinned platform android-34'; exit 1; }
test -c /dev/kvm || { echo 'No /dev/kvm device; cannot safely qualify actual Android emulator on this runner'; exit 1; }
# Only official SDK setup before isolation. Do not accept new agreements.
"$MANAGER" --install emulator "$IMAGE" </dev/null
test -x "$SDK/emulator/emulator"
test -x "$SDK/platform-tools/adb"
"$SDK/emulator/emulator" -version
"$SDK/platform-tools/adb" version
LAB="$(mktemp -d "$RUNNER_TEMP/iqt-lab.XXXXXX")"
trap 'rm -rf -- "$LAB"' EXIT
export ANDROID_AVD_HOME="$LAB/avd"
mkdir -p "$ANDROID_AVD_HOME" "$LAB/classes" "$LAB/dex"
printf 'no\n' | "$AVDMANAGER" create avd --name iqt_lifecycle_lab --package "$IMAGE" --force
# Build the original synthetic fixture only; ephemeral debug test identity.
SRC="$GITHUB_WORKSPACE/qa/android-lifecycle-lab"
"$TOOLS/aapt2" link -I "$PLATFORM" --manifest "$SRC/AndroidManifest.xml" -o "$LAB/unsigned.apk"
javac -source 8 -target 8 -classpath "$PLATFORM" -d "$LAB/classes" "$SRC"/src/org/example/iqtunnellab/*.java
"$TOOLS/d8" --min-api 29 --lib "$PLATFORM" --output "$LAB/dex" $(find "$LAB/classes" -name '*.class')
(cd "$LAB/dex" && zip -q "$LAB/unsigned.apk" classes.dex)
keytool -genkeypair -alias synthetic-test -keystore "$LAB/test.jks" -storepass changeit -keypass changeit -dname 'CN=Synthetic QA only' -keyalg RSA -keysize 2048 -validity 1 >/dev/null 2>&1
"$TOOLS/zipalign" -f 4 "$LAB/unsigned.apk" "$LAB/aligned.apk"
"$TOOLS/apksigner" sign --ks "$LAB/test.jks" --ks-pass pass:changeit --key-pass pass:changeit --out "$LAB/test.apk" "$LAB/aligned.apk"
"$TOOLS/apksigner" verify "$LAB/test.apk"
# All emulator and adb operations run in a new namespace with loopback only.
# Fail closed on missing isolation or KVM access. No application Internet permission.
sudo -n unshare --net -- bash -c '
 set -euo pipefail
 ip link set dev lo up
 test "$(ip -o link show | wc -l)" -eq 1
 test -z "$(ip -4 route show default)"
 test -z "$(ip -6 route show default)"
 uid="$1"; gid="$2"; home="$3"; sdk="$4"; avd="$5"; lab="$6"
 exec setpriv --reuid="$uid" --regid="$gid" --init-groups --no-new-privs   env HOME="$home" PATH="$sdk/platform-tools:$sdk/emulator:/usr/bin:/bin"   ANDROID_HOME="$sdk" ANDROID_SDK_ROOT="$sdk" ANDROID_AVD_HOME="$avd"   bash -c '"'"'
   set -euo pipefail
   test -r /dev/kvm && test -w /dev/kvm
   adb start-server >/dev/null
   emulator -avd iqt_lifecycle_lab -no-window -no-audio -no-snapshot -wipe-data     -no-boot-anim -gpu swiftshader_indirect -accel on >"$1/emulator.log" 2>&1 &
   pid=$!
   trap "kill $pid 2>/dev/null || true; adb kill-server >/dev/null 2>&1 || true" EXIT
   timeout 180 adb wait-for-device
   for i in $(seq 1 90); do
     test "$(adb shell getprop sys.boot_completed | tr -d "\r")" = 1 && break
     sleep 2
   done
   test "$(adb shell getprop sys.boot_completed | tr -d "\r")" = 1
   test "$(adb shell getprop ro.build.version.sdk | tr -d "\r")" = 34
   test "$(adb devices | awk '"'"'"'"'"'"'"'"'NR>1 && $2=="device" {n++} END {print n+0}'"'"'"'"'"'"'"'"')" -eq 1
   adb install "$1/test.apk" >/dev/null
   timeout 90 adb shell am instrument -w org.example.iqtunnellab/.LabInstrumentation >"$1/test.log"
   grep -F "INSTRUMENTATION_RESULT: no_network_permission=PASS" "$1/test.log"
   grep -F "INSTRUMENTATION_RESULT: synthetic_android_consent=PASS" "$1/test.log"
   grep -F "INSTRUMENTATION_RESULT: no_route_tun_established=PASS" "$1/test.log"
   grep -F "INSTRUMENTATION_RESULT: synthetic_service_stop=PASS" "$1/test.log"
   grep -F "INSTRUMENTATION_CODE: -1" "$1/test.log"
   echo "PASS: actual Android service lifecycle only; no VPN data path, gateway or HTTPS claim."
  '"'"' _ "$lab"
' _ "$(id -u)" "$(id -g)" "$HOME" "$SDK" "$ANDROID_AVD_HOME" "$LAB"
 "$CMDLINE/source.properties"
IMAGE='system-images;android-34;google_apis;x86_64'
test -x "$MANAGER" && test -x "$AVDMANAGER"
test -x "$TOOLS/aapt2" && test -x "$TOOLS/d8" && test -x "$TOOLS/apksigner"
test -f "$PLATFORM"
test -c /dev/kvm
# Only official SDK setup before isolation. Do not accept new agreements.
"$MANAGER" --install emulator "$IMAGE" </dev/null
test -x "$SDK/emulator/emulator"
test -x "$SDK/platform-tools/adb"
"$SDK/emulator/emulator" -version | head -n 3
"$SDK/platform-tools/adb" version
LAB="$(mktemp -d "$RUNNER_TEMP/iqt-lab.XXXXXX")"
trap 'rm -rf -- "$LAB"' EXIT
export ANDROID_AVD_HOME="$LAB/avd"
mkdir -p "$ANDROID_AVD_HOME" "$LAB/classes" "$LAB/dex"
printf 'no\n' | "$AVDMANAGER" create avd --name iqt_lifecycle_lab --package "$IMAGE" --force
# Build the original synthetic fixture only; ephemeral debug test identity.
SRC="$GITHUB_WORKSPACE/qa/android-lifecycle-lab"
"$TOOLS/aapt2" link -I "$PLATFORM" --manifest "$SRC/AndroidManifest.xml" -o "$LAB/unsigned.apk"
javac -source 8 -target 8 -classpath "$PLATFORM" -d "$LAB/classes" "$SRC"/src/org/example/iqtunnellab/*.java
"$TOOLS/d8" --min-api 29 --lib "$PLATFORM" --output "$LAB/dex" $(find "$LAB/classes" -name '*.class')
(cd "$LAB/dex" && zip -q "$LAB/unsigned.apk" classes.dex)
keytool -genkeypair -alias synthetic-test -keystore "$LAB/test.jks" -storepass changeit -keypass changeit -dname 'CN=Synthetic QA only' -keyalg RSA -keysize 2048 -validity 1 >/dev/null 2>&1
"$TOOLS/zipalign" -f 4 "$LAB/unsigned.apk" "$LAB/aligned.apk"
"$TOOLS/apksigner" sign --ks "$LAB/test.jks" --ks-pass pass:changeit --key-pass pass:changeit --out "$LAB/test.apk" "$LAB/aligned.apk"
"$TOOLS/apksigner" verify "$LAB/test.apk"
# All emulator and adb operations run in a new namespace with loopback only.
# Fail closed on missing isolation or KVM access. No application Internet permission.
sudo -n unshare --net -- bash -c '
 set -euo pipefail
 ip link set dev lo up
 test "$(ip -o link show | wc -l)" -eq 1
 test -z "$(ip -4 route show default)"
 test -z "$(ip -6 route show default)"
 uid="$1"; gid="$2"; home="$3"; sdk="$4"; avd="$5"; lab="$6"
 exec setpriv --reuid="$uid" --regid="$gid" --init-groups --no-new-privs   env HOME="$home" PATH="$sdk/platform-tools:$sdk/emulator:/usr/bin:/bin"   ANDROID_HOME="$sdk" ANDROID_SDK_ROOT="$sdk" ANDROID_AVD_HOME="$avd"   bash -c '"'"'
   set -euo pipefail
   test -r /dev/kvm && test -w /dev/kvm
   adb start-server >/dev/null
   emulator -avd iqt_lifecycle_lab -no-window -no-audio -no-snapshot -wipe-data     -no-boot-anim -gpu swiftshader_indirect -accel on >"$1/emulator.log" 2>&1 &
   pid=$!
   trap "kill $pid 2>/dev/null || true; adb kill-server >/dev/null 2>&1 || true" EXIT
   timeout 180 adb wait-for-device
   for i in $(seq 1 90); do
     test "$(adb shell getprop sys.boot_completed | tr -d "\r")" = 1 && break
     sleep 2
   done
   test "$(adb shell getprop sys.boot_completed | tr -d "\r")" = 1
   test "$(adb shell getprop ro.build.version.sdk | tr -d "\r")" = 34
   test "$(adb devices | awk '"'"'"'"'"'"'"'"'NR>1 && $2=="device" {n++} END {print n+0}'"'"'"'"'"'"'"'"')" -eq 1
   adb install "$1/test.apk" >/dev/null
   timeout 90 adb shell am instrument -w org.example.iqtunnellab/.LabInstrumentation >"$1/test.log"
   grep -F "INSTRUMENTATION_RESULT: no_network_permission=PASS" "$1/test.log"
   grep -F "INSTRUMENTATION_RESULT: synthetic_android_consent=PASS" "$1/test.log"
   grep -F "INSTRUMENTATION_RESULT: no_route_tun_established=PASS" "$1/test.log"
   grep -F "INSTRUMENTATION_RESULT: synthetic_service_stop=PASS" "$1/test.log"
   grep -F "INSTRUMENTATION_CODE: -1" "$1/test.log"
   echo "PASS: actual Android service lifecycle only; no VPN data path, gateway or HTTPS claim."
  '"'"' _ "$lab"
' _ "$(id -u)" "$(id -g)" "$HOME" "$SDK" "$ANDROID_AVD_HOME" "$LAB"
