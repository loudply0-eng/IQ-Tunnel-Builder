#!/usr/bin/env bash
# Synthetic public QA. No production source, signer, credentials, or traffic.
set -euo pipefail
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}"
export ANDROID_HOME="$ANDROID_SDK_ROOT"
SDK="$ANDROID_SDK_ROOT"
TOOLS="$SDK/build-tools/35.0.0"
PLATFORM="$SDK/platforms/android-34/android.jar"
CMDLINE="$SDK/cmdline-tools/12.0"
if ! test -x "$CMDLINE/bin/sdkmanager"; then CMDLINE="$SDK/cmdline-tools/latest"; fi
MANAGER="$CMDLINE/bin/sdkmanager"
AVDMANAGER="$CMDLINE/bin/avdmanager"
grep -Fxq 'Pkg.Revision=12.0' "$CMDLINE/source.properties"
echo 'Pinned command-line tools 12.0'
for p in "$MANAGER" "$AVDMANAGER" "$TOOLS/aapt2" "$TOOLS/d8" "$TOOLS/apksigner"; do
  test -x "$p" || { echo "Missing required official SDK tool: $(basename "$p")"; exit 1; }
done
test -f "$PLATFORM"
test -c /dev/kvm || { echo 'No /dev/kvm device'; exit 1; }
IMAGE='system-images;android-34;google_apis;x86_64'
# Only official SDK setup before isolation; no new license acceptance.
"$MANAGER" --install emulator "$IMAGE" </dev/null
test -x "$SDK/emulator/emulator"
test -x "$SDK/platform-tools/adb"
if ! ldconfig -p | grep 'libpulse.so.0' >/dev/null; then
  sudo -n apt-get update -qq
  pulse_version="$(apt-cache policy libpulse0 | awk '/Candidate:/ {print $2; exit}')"
  test -n "$pulse_version"
  test "$pulse_version" != '(none)'
  sudo -n apt-get install -y --no-install-recommends "libpulse0=$pulse_version"
fi
"$SDK/emulator/emulator" -version
"$SDK/platform-tools/adb" version
LAB="$(mktemp -d "$RUNNER_TEMP/iqt-lab.XXXXXX")"
trap 'rm -rf -- "$LAB"' EXIT
export ANDROID_AVD_HOME="$LAB/avd"
mkdir -p "$ANDROID_AVD_HOME" "$LAB/classes" "$LAB/dex"
printf 'no\n' | "$AVDMANAGER" create avd --name iqt_lifecycle_lab --package "$IMAGE" --force
SRC="$GITHUB_WORKSPACE/qa/android-lifecycle-lab"
"$TOOLS/aapt2" link -I "$PLATFORM" --manifest "$SRC/AndroidManifest.xml" -o "$LAB/unsigned.apk"
javac -source 8 -target 8 -classpath "$PLATFORM" -d "$LAB/classes" "$SRC"/src/org/example/iqtunnellab/*.java
"$TOOLS/d8" --min-api 29 --lib "$PLATFORM" --output "$LAB/dex" $(find "$LAB/classes" -name '*.class')
(cd "$LAB/dex" && zip -q "$LAB/unsigned.apk" classes.dex)
keytool -genkeypair -alias synthetic-test -keystore "$LAB/test.jks" -storepass changeit -keypass changeit -dname 'CN=Synthetic QA only' -keyalg RSA -keysize 2048 -validity 1 >/dev/null 2>&1
"$TOOLS/zipalign" -f 4 "$LAB/unsigned.apk" "$LAB/aligned.apk"
"$TOOLS/apksigner" sign --ks "$LAB/test.jks" --ks-pass pass:changeit --key-pass pass:changeit --out "$LAB/test.apk" "$LAB/aligned.apk"
"$TOOLS/apksigner" verify "$LAB/test.apk"
# All tested emulator/ADB operations inherit a namespace with loopback only.
sudo -n unshare --net -- bash -s -- "$(id -u)" "$(id -g)" "$HOME" "$SDK" "$ANDROID_AVD_HOME" "$LAB" <<'ISOLATED_NS'
set -euo pipefail
ip link set dev lo up
test "$(ip -o link show | wc -l)" -eq 1
test -z "$(ip -4 route show default)"
test -z "$(ip -6 route show default)"
echo "PASS: host network namespace has only loopback, no default routes"
uid="$1"; gid="$2"; home="$3"; sdk="$4"; avd="$5"; lab="$6"
kvm_gid="$(getent group kvm | cut -d: -f3)"
test -n "$kvm_gid"
test "$(stat -c %g /dev/kvm)" = "$kvm_gid"
# Grant only the isolated emulator process the device's existing group.
# No usermod, chmod, persistent permission or global runner policy changes.
setpriv --reuid="$uid" --regid="$gid" --groups "$kvm_gid" --no-new-privs \
  env HOME="$home" PATH="$sdk/platform-tools:$sdk/emulator:/usr/bin:/bin" \
  ANDROID_HOME="$sdk" ANDROID_SDK_ROOT="$sdk" ANDROID_AVD_HOME="$avd" \
  bash -s -- "$lab" <<'GUEST_SCRIPT'
set -euo pipefail
test -r /dev/kvm
test -w /dev/kvm
emulator -accel-check
adb start-server >/dev/null
emulator -avd iqt_lifecycle_lab -no-window -no-audio -no-snapshot -wipe-data \
  -no-boot-anim -gpu swiftshader_indirect -accel on >"$1/emulator.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; adb kill-server >/dev/null 2>&1 || true' EXIT
if ! timeout 180 adb wait-for-device; then tail -n 40 "$1/emulator.log"; exit 1; fi
for i in $(seq 1 90); do
  test "$(adb shell getprop sys.boot_completed | tr -d "\r")" = 1 && break
  sleep 2
done
test "$(adb shell getprop sys.boot_completed | tr -d "\r")" = 1
test "$(adb shell getprop ro.build.version.sdk | tr -d "\r")" = 34
test "$(adb devices | awk 'NR>1 && $2=="device" {n++} END {print n+0}')" -eq 1
adb install "$1/test.apk" >/dev/null
timeout 90 adb shell am instrument -w org.example.iqtunnellab/.LabInstrumentation >"$1/test.log"
cat "$1/test.log"
grep -F "INSTRUMENTATION_RESULT: no_network_permission=PASS" "$1/test.log"
grep -F "INSTRUMENTATION_RESULT: synthetic_android_consent=PASS" "$1/test.log"
grep -F "INSTRUMENTATION_RESULT: no_route_tun_established=PASS" "$1/test.log"
grep -F "INSTRUMENTATION_RESULT: synthetic_service_stop=PASS" "$1/test.log"
grep -F "INSTRUMENTATION_CODE: -1" "$1/test.log"
echo "PASS: actual Android service lifecycle only; no VPN data path, gateway or HTTPS claim."
GUEST_SCRIPT
ISOLATED_NS
