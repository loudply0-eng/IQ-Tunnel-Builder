# Automated development readiness — IQ Tunnel

This checklist is a non-production guardrail for unattended development. It does not authorize deployment.

## Verified repository boundaries

- Private application source: `loudply0-eng/IQ-Tunnel`.
- Public CI/build mirror: `loudply0-eng/IQ-Tunnel-Builder`.
- Routine PR CI must run without production signing, SSH, Oracle, or update-manifest private keys.
- Keep release publishing behind the existing protected production Environment; do not enable the private dispatcher until protection and reviewer settings are verified.

## Required evidence before automated promotion

1. Link the exact source commit and CI run to the build artifact.
2. Require Flutter static analysis and tests, native engine checks, and debug APK build to succeed.
3. Confirm the Android application ID and the original release-signing certificate fingerprint remain unchanged.
4. Validate the signed update manifest and APK SHA-256 before any OTA promotion.
5. Record an immutable rollback artifact and an approved deployment scope.
6. Do not treat an emulator-only or build-only check as proof that VPN packets pass on a physical device.

## Outstanding functional verification

- Reproduce the connected-but-zero-download condition using a sanitized profile and device-side logs.
- Confirm VPN interface routes, DNS, UDP handling, Xray outbound errors, and actual upload/download counters.
- Keep any production rollout blocked until a real-device connectivity regression test passes.

## Automation operating rule

If CI or permission checks are unavailable, record the blocker and move to another independently testable development task. Never claim an unrun test passed.
