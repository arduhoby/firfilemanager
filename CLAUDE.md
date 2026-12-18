# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Binding rules live in AGENTS.md

`AGENTS.md` is the repository's assistant contract (in Turkish) and applies to every task. Read it before changing code. Its key points:

- Rules are either 🔒 absolute (never broken, even if the user insists) or 🔧 architectural discipline (can be bent only after warning the user; the exception is then marked in code with `// ARCH-EXCEPTION: <rule> — <user approval/date> — <reason>`).
- 🔒 Never log, print or persist passwords, tokens or auth headers, not even "for debugging".
- 🔒 Raw protocol errors (`SocketException`, `FTPReplyException`, …) never leave the adapter. They are converted to `StorageException` (`notFound`, `accessDenied`, `networkError`, `timeout`, `alreadyExists`). No silent `catch (e) {}`.
- 🔒 Every `read()`/`write()` stream closes its socket as soon as `CancelToken.isCancelled` is set.
- 🔒 `OperationScheduler` is the only queue and the only source of operation state. States `queued`, `waitingForResources`, `running`, `cancelling`, `cancelled`, `completed`, `failed` stay distinct. Cancelling one job and cancelling all are separate commands.
- 🔒 **Single operation engine (AGENTS.md §3A).** Every file operation (copy, move, delete, rename, mkdir, paste, sync, zip/unzip, split/merge, secure wipe) runs through `FileOperationsService` + `OperationScheduler`. Code outside the engine never calls provider mutations (`copy`/`write`/`delete`/`move`/`rename`/`mkdir`/`createFile`), the archive engine or the chunk engine directly. Each sub-step (plan, prepare target, leaf transfer, verify, publish/rollback, cleanup, cancel, progress) has one implementation. Fix a bug in that shared step, never in one operation's copy of it. `test/quality/single_operation_engine_guard_test.dart` enforces this. Its known-debt list may only shrink.
- 🔒 Never delete, weaken or skip tests without a reason. The only allowed skip is capability-based and must state its reason in the test.
- 🔒 Mandatory order: read code and tests → add a reproduction test for bug fixes → make the smallest change → run tests/analyze/format → review the diff. Compiling is not verification. Report anything not run against a real server or device as **not verified** ("verified with mocks, not with a real server").
- 🔧 Keep each task small and in scope. Before touching `lib/core/storage/`, `lib/features/file_operations/` or any provider, read `workflow.md`. Say explicitly whether a change affects one adapter or the shared contract (`StorageProvider`, `FileEntry`, `TransferProgress`, `StorageException`). If it is the contract, list the affected adapters.
- 🔧 No path handling in shared code (`split('\\')`, drive-letter checks). Use `provider.normalizePath()` / `joinPath()`. Keep `Platform.is…` checks and `if (provider is FtpProvider)` style branches out of layers 1–3. All sync entry points go through the existing `syncPanels(...)` flow.
- The active delivery plan is whichever plan document the user names. Confirm its name and location with the user instead of assuming.

Note: AGENTS.md describes a `FakeStorageProvider` and a `StorageCapabilities` class. Those names don't exist in the code. The test double is `MockStorageProvider` (`test/core/storage/mock_storage_provider.dart`). Optional capabilities are modelled as interfaces/mixins such as `ParallelTransferCapable` and `SecureEraseCapable` in `lib/core/storage/`.

## Editing: minimal and non-breaking

Every code change follows the `minimal-safe-edit` skill (`.claude/skills/minimal-safe-edit/SKILL.md`). Load it before editing. In this repository that means:

- **Smallest diff that solves the request.** No speculative abstractions, extra settings or unrequested features. A fix goes into the one shared step that has the bug (AGENTS.md §3A), not around it.
- **Keep existing behaviour.** Don't refactor working code or change the shared contract (`StorageProvider`, `FileEntry`, `TransferProgress`, `StorageException`) unless asked. If a fix has to change it, say so and list the affected adapters first.
- **Reformat only your own lines.** Run `dart format` only on files you created or that were already formatted at `HEAD`. Never format a whole folder. If the formatter touches lines you didn't change, restore them before committing.
- **Stay in scope.** Unrelated bugs, dead code or debt found on the way are reported to the user, not fixed in the same change.
- **Ask when unclear.** Ask a short question before editing when an edge case could break existing behaviour.
- **Prove the fix, then prove nothing broke.**
  - A bug fix starts with a test that fails for the same reason the user saw. Check that it fails without the fix.
  - Then run the whole suite (`flutter test`) and `flutter analyze`. The analyzer issue count must not grow.
  - A passing test only covers the conditions it sets up. Slow disks (FAT USB), real servers and other platforms are reported as **not verified** unless they were actually run.

## Commands

```bash
flutter pub get
cp lib/env.dart.example lib/env.dart      # first-time setup: OAuth client IDs (Drive/OneDrive)
flutter run -d macos                       # macOS is the primary dev target
dart run build_runner build --delete-conflicting-outputs   # regenerate Riverpod *.g.dart after editing @riverpod code
flutter gen-l10n                           # regenerate lib/l10n/generated from l10n/app_en.arb + app_tr.arb
flutter analyze
dart format lib test
flutter test                               # whole suite
flutter test test/core/storage/smb_provider_test.dart              # single file
flutter test test/core/storage/smb_provider_test.dart --plain-name "part of test name"   # single test
```

- `dart tool/function_report.dart [--quick|--all|--fail-fast]` runs the tests and prints a functional coverage report in Turkish, driven by `tool/operation_coverage.json`.
- `dart tool/architecture_guard.dart begin|verify --plan <file> [--skip-commands]` takes a snapshot before a planned migration and checks against it afterwards.
- Live protocol tests are opt-in: `FIR_TEST_TARGETS=<json> flutter test test/integration/storage_targets_test.dart`. See `tool/storage_targets.example.json` for the format. Credentials come from the env vars named in the JSON (`passwordEnv`). Without the variable, the test reports itself as skipped.
- macOS DMG: `./scripts/package_macos_dmg.sh`. It **bumps the build number in `pubspec.yaml`** unless you pass `ARTIRMA=0`. `UNIVERSAL=1` builds for both architectures; `CODESIGN_IDENTITY` and `NOTARIZE=1` sign and notarize. See `docs/macos-dmg-paketleme.md`.
- Headless SmartSync: `main.dart` takes `--run-sync-id <id>` / `--run-sync <name>`. OS schedulers (systemd timers, Task Scheduler, Android alarms) call this to run saved sync jobs.

Analyzer settings: `strict-casts`, `strict-raw-types`, `unawaited_futures`, `discarded_futures`, `avoid_print`, `require_trailing_commas`, `prefer_single_quotes`. Generated files, `third_party/`, `tool/`, `scratch/` and the platform folders are excluded from analysis.

## Architecture

The authoritative description is `workflow.md` (layers, the `StorageProvider` contract, and the Navigation/Copy/Cancel/Backgrounding sequences). The six layers:

1. **Presentation**: `lib/features/shell_adaptive/` (`DualPaneShell`, `MobileShell`, `FilePanel`, path/drive/tab bars), plus `context_menu/`, `preview/`, `settings/`. Uses `StorageProvider` only, through `panelStorageProviderProvider(side)`. It never imports protocol packages (`ftpconnect`, `dartssh2`, `webdav_client`, `smb_connect`, `dio`, cloud SDKs).
2. **Controllers/workspace**: `panel_controller.dart` (navigate, load directory, local file-system watcher) and `file_operations_state.dart`. These are Riverpod notifiers using code generation (`riverpod_annotation`).
3. **Transfer/operation engine**: `lib/features/file_operations/`. `MultiPanelTransferCoordinator` and `MultiPanelSyncCoordinator` orchestrate operations. `FileOperationsService` handles copy/move/delete, chunking and verification. `operation_manager/` (`OperationScheduler`, `ResourceLockManager`) owns the single FIFO queue and the source/target locks. `CancelToken`/`PauseToken` live in `core/storage/models/transfer_progress.dart` and `pause_token.dart`. SmartSync (`sync_*` files) also belongs here.
4. **Storage contract**: `lib/core/storage/storage_provider.dart` (`StorageProvider`, `StorageException`) and `models/`. Inventory and verification services (`inventory/`) do tree scans and batched post-copy checks.
5. **Registry/factory**: `storage_provider_service.dart` (`StorageProviderRegistry.getOrCreate` builds pooled providers from a `ConnectionProfile`). `features/connections/connection_repository.dart` stores profiles in SQLite (`core/database`, `sqflite_common_ffi`) and secrets in `flutter_secure_storage` (`core/security`).
6. **Adapters**: `core/storage/providers/` (Local, FTP, SFTP, WebDAV, SMB) and `providers/cloud/` (Google Drive, OneDrive, Dropbox, Nextcloud). FTP's working directory and other protocol state stay inside the adapter. Cloud listings must collect all pages with `paged_fetch.dart`. SMB uses the vendored fork in `third_party/smb_connect`, which adds bounded SMB2 write pipelining. Platform-specific code goes in `core/platform/` or the adapter, never in shared layers.

Other pieces:

- `core/commands/` + `features/context_menu/commands/`: a command registry, so each context-menu and keyboard action is a `FileCommand` with availability rules.
- `core/server/`: the built-in WebDAV/HTTP server mode (`shelf`).
- `core/router/`: `go_router`.
- Parallel per-file copy runs only for providers that implement `ParallelTransferCapable` (Local and WebDAV, 4 leaves each). FTP, SFTP, SMB, full-buffer clouds and the multipart wrapper deliberately stay serial.
- The stall timeout in `_transferLeaf` (a file with no progress for `leafStallTimeout` fails with a timeout) applies only when both providers implement `ContinuousProgressReporting` (Local, SFTP, SMB). Never add it to a provider that has a silent phase (FTP upload, WebDAV PUT/MOVE, whole-file cloud upload).

## Tests

- `test/support/storage_contract_suite.dart` is the shared behavioural contract suite. It runs against local targets and against live targets from `storage_targets_test.dart`.
- `test/core/storage/operation_contract_matrix_test.dart` and the per-adapter tests under `test/core/storage/` cover the adapters with `MockStorageProvider` and in-process fakes.
- `test/quality/utf8_source_guard_test.dart` checks the encoding of source files. Turkish text in sources and ARB files must stay valid UTF-8.
- Test files whose names start with `_diag_*` are diagnostic tests.

## Repo notes

- The UI is bilingual (`en`, `tr`). Add new strings to both `l10n/app_en.arb` and `l10n/app_tr.arb`.
- `version.md` is the release log. Its convention is that each session bumps the patch number. The visible version comes from `pubspec.yaml` and is shown under Settings → Version.
- The `fix*.py` scripts at the root, `scratch/`, `.codex-backups/` and `.mimocode/` are leftovers from earlier sessions. They are not part of the build.
