# Reusable Android QA lab boundary (isolated synthetic fixture)

This lab branch is a capability baseline, not a production Android release.
It runs only on a standard public GitHub-hosted Ubuntu runner. No private
checkout, production environment, deployment credentials, artifact upload,
or app signing key. Official SDK packages are provisioned in the disposable
runner; the emulator fixture uses an ephemeral development identity only.

The host emulator and ADB server run in a new network namespace with only
loopback and no IPv4/IPv6 default route, as the unprivileged runner with
no-new-privs and temporary supplemental KVM device group only. No global
runner permissions, laptop, or actual mobile device are modified. A failure
of isolation, KVM, boot, explicit test result or completion receipt fails the
job. A green check without the instrumented acceptance receipt is not a pass.

Current IQ synthetic fixture: API34 boot, application without INTERNET
permission, visible platform consent in a disposable emulator, establish a
no-route descriptor, and explicitly close the descriptor at synthetic stop.
It has no gateway, traffic forwarding, data-plane logic, or public endpoint.
Results cannot prove actual IQ profile interoperability, HTTPS reachability,
carrier behavior, sharing, routing, server capability, or phone compatibility.
No such claims should be made based solely on this fixture.

## Future reusable per-application procedure (separate review per repository)

1. Define the exact source revision and app-specific acceptance criteria.
2. Keep QA fixtures independent, fictional data and no production credentials;
   authorize only a narrow public test workflow and a standard free runner.
3. Build test-only artifacts from an independently reviewed source/manifest.
   Do not use or export production keys. Keep artifacts inside the runner.
4. Before running any app, verify the host namespace isolation and no external
   route. Use an ephemeral emulator, local mock dependencies, no production
   account, sensor or data access. For tests requiring sockets, explicitly
   authorize an isolated loopback-only fake endpoint, never a live server.
5. Require explicit receipt and exact test outcomes; record SDK/runtime and
   source hashes. A successful build alone does not prove functionality.
6. Tear down the fixture and emulator; no production update or publication
   follows automatically. Actual app-specific native tests and device
   acceptance still need separately reviewed scope.

Do not copy this branch into other projects until the synthetic acceptance
itself is proven and independently reviewed. Windows gets a separate sandbox
baseline; Android emulator tests are not evidence for Windows runtime behavior.
