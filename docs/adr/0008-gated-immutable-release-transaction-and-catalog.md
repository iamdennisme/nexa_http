# ADR 0008: Gated Immutable Release Transaction, Verification Catalog & Live `httpbin.org` Testing

- Status: Accepted
- Date: 2026-11-29

## Context

Shipping prebuilt native binaries across five platforms requires guarantees that every published binary matches the exact verified commit, exports the canonical ABI, runs end-to-end inside a clean consumer app, and cannot be mutated between verification and release publication. Meanwhile, maintaining a custom local HTTP fixture server (`fixture_server/`, Docker/nginx, `adb reverse`, Rust `TcpListener` mocks) added maintenance overhead and diverged from real HTTPS network conditions.

## Decision

1. **Verification Catalog (`scripts/verification/`)**: Own all static, integration, and release-candidate suite definitions, runner matrices, check dependencies, and v2 coverage reports. CI workflows (`.github/workflows/ci.yml` and `.github/workflows/release-native-assets.yml`) consume Catalog matrices and commands directly rather than duplicating build/test logic in YAML.
2. **Gated Immutable Release Transaction (`scripts/release/`)**:
   - Single workflow entry (`pull_request` rehearsal + `workflow_dispatch` with explicit `version`, `commit_sha`, `publish`).
   - Assemble all 6 platform binaries + `nexa_http_native_assets_manifest.json` + `SHA256SUMS` once into one immutable candidate artifact with a canonical SHA-256 digest.
   - Verify all 5 blocking platforms (`candidate-android`, `candidate-ios`, `candidate-macos`, `candidate-windows`, `candidate-linux`) against that exact candidate artifact before `aggregate-candidate` enables `publisher`.
   - `publisher` is the sole job with `contents: write` and validates digests/ownership with compensating cleanup on partial publication failure.
3. **Zero Local HTTP Test Servers**: Remove `fixture_server/`, Dart `HttpFixtureServer`, and Rust `TcpListener` test servers. Target `https://httpbin.org` (overridable via `NEXA_HTTP_TEST_BASE_URL` or `--fixture-url`) across Rust `runtime_smoke`, root Dart Native Assets tests, `nexa_http_dio` tests, clean-host consumer smokes, and `app/demo`. Transient `502`/`503`/`504` retries exist exclusively in test harnesses.

## Consequences

- Every release candidate is cryptographically pinned end-to-end from fragment build through five-platform runtime proof to GitHub Release upload.
- Integration suites exercise real TLS/HTTPS transport across Android (`macos-14` `arm64-v8a` emulator), iOS, macOS, Windows, and Linux (`xvfb-run`) with zero loopback/port-forwarding plumbing.
