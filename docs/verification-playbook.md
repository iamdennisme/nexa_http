# Verification Playbook

`scripts/workspace_tools.dart` is the single entry point for the Verification Catalog across local development, CI (`.github/workflows/ci.yml`), and release verification (`.github/workflows/release-native-assets.yml`).

All live integration suites and clean-host runtime smokes target `https://httpbin.org` by default (overridable via `--fixture-url <url>` or `NEXA_HTTP_TEST_BASE_URL=<url>`). There are zero local HTTP test servers in this repository.

## Suites & Commands

### 1. Static Verification (`verify-static`)

Runs Rust formatting, Clippy (`-D warnings`), Rust workspace tests (including live `httpbin.org` smoke tests), Dart/Flutter static analysis and tests across root `.`, `packages/nexa_http_dio`, and `app/demo`, root contract/live tests, and `ffigen` freshness verification:

```bash
dart run scripts/workspace_tools.dart verify-static --execution static-linux
```

### 2. Integration Verification (`verify-integration`)

Builds native artifacts for each execution row, verifies exact 7-symbol public ABI exports, builds and tests `app/demo`, runs multi-scenario clean-host consumer runtime smokes against `https://httpbin.org`, and proves packaged native payload uniqueness and digest identity.

Canonical CI matrix (`dart run scripts/workspace_tools.dart matrix --suite verify-integration`):

| Execution ID | Runner | Platforms / Targets | Runtime Proof |
| --- | --- | --- | --- |
| `linux-x64` | `ubuntu-latest` | `linux/x64` | `xvfb-run` Linux Flutter debug host |
| `apple-android-macos` | `macos-14` | `android/arm64`, `ios/arm64` (device + sim), `macos/arm64` | Android `arm64-v8a` emulator (`google_apis`), iOS simulator, macOS host |
| `windows-x64` | `windows-latest` | `windows/x64` | Windows Flutter debug host |

Example local macOS run:

```bash
dart run scripts/workspace_tools.dart verify-integration \
  --execution apple-android-macos \
  --device android=emulator-5554 \
  --device ios=<IOS_SIMULATOR_UDID> \
  --device macos=macos \
  --report-out reports/apple-android-macos.json
```

### 3. Release Candidate Verification (`verify-release-candidate`)

Consumes one immutable assembled candidate artifact (containing all 6 native binaries, `nexa_http_native_assets_manifest.json`, and `SHA256SUMS`) and verifies it across 5 independent blocking rows (`dart run scripts/workspace_tools.dart matrix --suite verify-release-candidate`):

| Execution ID | Runner | Platform |
| --- | --- | --- |
| `candidate-android` | `macos-14` | Android (`arm64-v8a` emulator) |
| `candidate-ios` | `macos-14` | iOS (`arm64` simulator + device ABI) |
| `candidate-macos` | `macos-14` | macOS (`arm64`) |
| `candidate-windows` | `windows-latest` | Windows (`x64`) |
| `candidate-linux` | `ubuntu-latest` | Linux (`x64` via `xvfb-run`) |

### 4. Individual Diagnostics (`check`)

Run a single check with its dependencies:

```bash
dart run scripts/workspace_tools.dart check rust-format --execution static-linux
dart run scripts/workspace_tools.dart check rust-clippy --execution static-linux
dart run scripts/workspace_tools.dart check generated-bindings-freshness --execution static-linux
dart run scripts/workspace_tools.dart check released-consumer \
  --execution linux-x64 \
  --repo-url https://github.com/iamdennisme/nexa_http.git \
  --ref v3.0.0 \
  --device linux=linux
```

## Release Transaction Workflow

`.github/workflows/release-native-assets.yml` enforces an immutable 6-job DAG:

1. `transaction-input`: Authorizes dispatch commit on the default branch (or PR head for rehearsal) and validates version parity across root `nexa_http` and `packages/nexa_http_dio`.
2. `build-fragment`: Builds release native binaries per execution row via `scripts/release_transaction.dart build-fragment`.
3. `assemble-candidate`: Merges all 6 binaries, generates `nexa_http_native_assets_manifest.json` and `SHA256SUMS` once, computes `candidate_digest`, and uploads one immutable candidate artifact.
4. `verify-candidate`: Downloads that exact candidate artifact by ID on all 5 blocking platform rows and runs `verify-release-candidate`.
5. `aggregate-candidate`: Report-only gate validating all 5 v2 coverage reports share identical `candidate_id` and `candidate_digest`.
6. `publisher`: Sole job with `contents: write`. Runs only on `workflow_dispatch` with `publish: true` after `aggregate-candidate` succeeds, re-verifies the candidate without mutating it, creates tag + GitHub Release + uploads exact files, verifies remote digests, and performs compensating cleanup on partial failure.
