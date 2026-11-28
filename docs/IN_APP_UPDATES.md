# IQ Tunnel In-App Update System

## Client implementation

The Flutter client includes:
- Manual update check from Settings. Release builds also perform one signed update check after the first frame at startup; Debug and test builds do not contact the production update service automatically unless the test override explicitly enables it.
- HTTPS-only manifest and APK URLs. Redirects are followed manually and only while the destination remains HTTPS; requests are abortable on header or body timeout, and rejected response bodies are cancelled.
- Ed25519 signature verification of the manifest using a pinned public key.
- Version and Android build-number comparison; the manifest `build_number` must be a non-negative JSON integer (fractional, negative, string, and boolean values are rejected).
- APK download with progress display and a 500 MiB upper bound.
- SHA-256 verification before opening the downloaded APK.
- Android package-installer handoff through the platform APK-opening flow.

Android still requires the user to approve installation. The app cannot silently replace itself on an ordinary consumer device. Android may also ask the user to allow IQ Tunnel as an install source.

## Manifest format

The manifest is JSON with these fields:

```json
{
  "version": "0.1.2",
  "build_number": 3,
  "download_url": "https://mahmoudaljuorany.store/updates/iq-tunnel/iq-tunnel-0.1.2-3.apk",
  "sha256": "64-character-lowercase-hex-digest",
  "notes": "Bug fixes and improvements",
  "signature": "base64-encoded-Ed25519-signature"
}
```

The Ed25519 signature covers the UTF-8 bytes of compact JSON containing exactly these fields in this order: `version`, `build_number`, `download_url`, `sha256`, `notes`. The `signature` field is excluded from the signed payload.

The app pins the public key in `lib/main.dart`. The release workflow verifies that the configured private key matches that public key before publishing.

## Build and release workflows

- Build orchestration and workflows are maintained in the intentionally public `loudply0-eng/IQ-Tunnel-Builder` repository. Its routine CI validates the mirrored source and builds a Debug APK; production workflows check out an exact selected commit from this private repository, verify that it belongs to private `main` history, copy that source into the isolated build workspace, and run the fail-closed vault gate before compiling.
The production workflow is manual-only, restricted to Builder `main`, requires explicit confirmation and the `iq-tunnel-production` Environment, signs with the permanent Android keystore, verifies the final APK identity/signature/Release manifest policy, validates the published APK and Xray source archive over HTTPS, then publishes the signed update manifest last.

See [RELEASE_SETUP.md](RELEASE_SETUP.md) for exact secret names, key handling, Oracle destination requirements, and first-install instructions.

## Production acceptance test

The system is not considered production-ready until:
1. A permanent Android signing keystore is configured and backed up securely.
2. The Ed25519 private key matching the app's pinned public key is configured as a GitHub Actions secret.
3. Oracle SSH deployment is configured with verified host-key pinning and correct web-root permissions.
4. A signed production APK is built and published successfully.
5. The public manifest and APK URLs are verified over HTTPS.
6. A physical Android device installs the first signed release and successfully updates to a higher build number from inside the app.
7. The test confirms Android installer handoff, cancellation/failure handling, signature continuity, and app-data preservation.

Debug builds are signed differently from production builds. The first signed production release must be installed once as the baseline; uninstall the debug build first if its signing certificate differs. All later releases must keep the same application ID and Android signing certificate.


## Android install permission

On Android 8.0 and newer, the first in-app update may open the system
"Install unknown apps" page for IQ Tunnel. The updater checks the permission
before downloading and resumes only after the user grants it. Android's
package installer still displays its own final confirmation. This is expected;
the app cannot silently install an APK.

## Update availability notifications

- On Android 13 and newer, IQ Tunnel asks for notification permission once. The
  Settings screen also has an **Update notifications** entry so permission can
  be enabled later or reopened in Android settings.
- When a foreground signed update check finds a new build, the app can post a
  local Android notification immediately. This reuses the manifest result that
  has already passed the Dart Ed25519 verification.
- After notification permission is enabled, WorkManager schedules a unique
  background check approximately every six hours. Android may defer this
  deferrable work according to battery, idle, and system scheduling policies;
  six hours is the requested interval, not an exact delivery deadline.
- Background verification uses Android's platform Ed25519 provider, available
  from API 33. Devices below Android 13 keep the existing signed check when
  IQ Tunnel is opened and can still receive its foreground notification, but
  they do not use this background worker.
- The background worker follows HTTPS redirects only, caps the manifest at
  64 KiB, verifies the pinned Ed25519 signature, compares the build number
  against the installed application, and records the last notified build to
  avoid repeating the same notification.
- The notification opens IQ Tunnel. When returning to the foreground, the app
  rechecks the signed manifest even when its Flutter screen was already alive.
  It then downloads the APK, validates SHA-256, and hands it to Android's
  package installer. The user must approve installation; notifications never
  install an APK silently.
