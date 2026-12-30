# IQ Tunnel exact diagnostic artifact promotion — INERT REVIEW DRAFT

This file is not a workflow and cannot deploy. No application rebuild or Android
signing may occur. Do not rename it to an Actions workflow or dispatch it until
the owner reviews the separate activation proposal and an independent review
has qualified the deployment adapter. No catalog, premium or sharing features.

## Immutable candidate contract

- Builder: loudply0-eng/IQ-Tunnel-Builder
- Builder workflow commit: b3350e503352a593b5f2f222781b4c19c6940d49
- Signed run: 52735768313; job: 163216429495; successful completed attempt
- Source: a9c6040b71d51de99631640e8908cebcc9ecf6e9
- Artifact ID: 18235208843; name: iq-tunnel-signed-release-apk
- Backup policy evidence ID: 18236080699; SHA256: 1aceaba74e821fc7a10811a0ffe3dc0180b4fd4d458a2cb2f74f094c2a287f2e (ZIP CRC and evidence verified; both cloud/device exclusions recorded).
- ZIP bytes: 64516027
- ZIP SHA256: dfda156035006aab6e9cd1d5f0d124fdc2484dae6ff1e8e5e35246cdf6c20d19
- APK entry: IQ-Tunnel-1.0.15-18.apk
- APK bytes: 158260747
- APK SHA256: 169d9ac4b2eaeb33946a4e269698632d4cdbda9a50f683a13837f561a2002b6f
- Android certificate SHA256: cc96499ac23bf3a9101b2a7cc7d19feef852e61a5902860abe15218a8968b017
- Package: com.iqtunnel.iq_tunnel; version: 1.0.15; build: 18
- Source archive xray-core-v26.11.9-source.tar.gz SHA256:
  8c8eb15f8fe741a5b10d735c8c04cbde53d89b3e3c812618be7e584580f62fc9
- Original live channel: https://mahmoudaljuorany.store/updates/iq-tunnel/manifest.json
- Last verified release known: 1.0.14+17; exact old manifest bytes must be
  authenticated at runtime, never inferred from history. Independently attempted
  cloud manifest read was HTTP 403. Do not allow 403, 404, redirect or missing
  signature to be interpreted as a first install.

## Proposed manual workflow (NOT REGISTERED)

The future workflow should be manual-only, default false, main-only.
Serialize with the existing iq-tunnel-public-production-release concurrency
group (cancel-in-progress: false). No automatic triggers. Separate read-only
preflight verifies the exact prior job/run identity and artifact metadata and
downloads the archive via the authenticated GitHub Actions service. Require
read-only Actions/contents access, no additional static token or secret.
Check the pinned ZIP bytes/hash before opening. Reject extra or duplicate
members, absolute paths, traversal, links, unexpected sizes; extract only explicit
entries. Check SHA256SUMS, independently hash APK and archive, validate APK v2+
signature with installed Android tooling, original signer, package, version,
build, allowBackup=false, both packaged backup rule formats, no debug or broad
media permission, normal installer handoff permission. Verify the actual APK
content digest and source archive. Recheck provenance of the exact successful
signed job, not merely the artifact filename. No logging of credentials,
private source, signed URLs or decrypted keys.

Only after preflight succeeds may a distinct gated job request the existing
iq-tunnel-production environment. Required owner reviewer, no admin bypass,
main-only. Revalidate all hashes in the gated job: do not trust an unverified
inter-job file. Existing approved OTA signing identity and SFTP-only identity
may be referenced only for this gate, never copied/exported. There is no
Android keystore input and no APK signing operation.

## Proposed publication transaction and required safeguards

1. Obtain the current manifest via the original HTTPS channel with strict
   status 200, expected authority/path, bounded body, schema, and signature
   verification using the existing pinned Ed25519 public key. Exact version
   must be 1.0.14 and build 17; otherwise fail closed for review, including
   already published build 18. Verify the old APK URL is on the original
   authority and old bytes match its signed digest. This signed baseline is
   the rollback journal; retain exact old raw manifest bytes securely.
2. Validate the existing OTA private key matches that same public key inside
   the protected job. Never emit key material. Generate and verify the new
   signed manifest with the original canonical field order, exact candidate
   version/build/hash and standard immutable candidate APK filename. Release
   notes describe diagnostic categories only; do not claim connectivity fixed.
3. Detect an existing immutable versioned APK at the final path. If present,
   accept only if exact hash and bytes match; never replace different bytes.
   Stage candidate APK in the restricted SFTP directory under a unique run
   temporary name, then promote only with a proven no-clobber operation.
   Never replace the stable APK or source archive with differing content.
   For the pinned Xray archive and its sidecar, verify existing published bytes
   or stage/publish only under a proven immutable compatible operation. If
   server ACL/receiver cannot guarantee uniqueness, stop before activation.
4. Verify the original HTTPS APK endpoint serves the exact candidate bytes,
   expected length and SHA256; independently verify the pinned source archive
   and sidecar. Verify again the old manifest is unchanged byte-for-byte from
   step 1. Do not activate if any mismatch, redirect, missing file, stale
   cached response or HTTP failure.
5. Atomically publish the signed manifest as the sole activation step using
   the existing restricted SFTP route, strict host-key check, proven atomic
   rename semantics. Require an exclusive release lock that also prevents
   competing writers; existing GitHub concurrency covers only workflows using
   that group, so don't assume it blocks server-side writers.
6. Read back the public manifest, compare exact bytes and verify signature and
   the candidate APK digest. On failure, rollback only if exclusive lock is
   still held and authoritative current manifest is exactly the just-written
   candidate, never clobber a third-party update. Restore old exact signed raw
   bytes via atomic rename, then verify old live signature and digest. If
   authoritative state or rollback preconditions cannot be proven, stop for
   owner review without overwriting uncertain state. Keep old/new APKs; never
   delete user data or downgrade installed phones.
7. Report exact postcondition and in-app update availability only when observed.
   No manual APK distribution or installation.

## Blocking qualifications before any actual activation

- Confirm exact signed-artifact service name and successful run metadata
  against authenticated API, and that artifact has not expired.
- Independently review installed verification tooling/exact archive checks;
  no production credentials need to be added.
- Test the transaction state machine using mock local state, including
  stale/invalid baseline, mismatched digest, pre-existing destination,
  concurrent writer, publication readback failure, rollback refusal and
  successful rollback. No real services.
- Prove the current restricted SFTP endpoint supports exclusive/no-clobber
  publication and authoritative rollback with the existing approved access.
  Existing release workflow probes overwrite-style POSIX rename, which is
  not proof of immutable no-clobber promotion or compare-and-swap.
- Verify original signed stable manifest in the approved release path.
- Independent review plus separate owner authorization for registration and
  protected environment approval for actual promotion. This document itself
  changes no workflow, settings, environment, permissions, secret or OTA.
