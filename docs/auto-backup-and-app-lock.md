# Automatic Backup and App Lock (v1.4.0)

> **English** · [简体中文](auto-backup-and-app-lock.zh-CN.md)

This note describes the user-visible rules and implementation boundaries of the
two features added in 1.4.0. The database schema remains v7.

## Automatic Backup

### Destinations

| Destination | Where files go | Notes |
| --- | --- | --- |
| This Device | App `Documents/AutoBackups/` | Visible in Files → On My iPhone → Personal Ledger. Deleted with the app. |
| Chosen Folder | `<chosen folder>/PersonalLedger Backups/` | Pick any folder offered by the system Files picker: iCloud Drive, Google Drive, OneDrive, etc. |

The app never asks for a cloud-provider login and has no CloudKit container or
developer server. It writes to the selected folder through a security-scoped
bookmark stored in device-local preferences (not in the exported ledger
backup). The system and provider handle sync. If a bookmark becomes invalid or
the provider denies access, the app shows an error and the user selects the
folder again.

### File format and restore

- Automatic backups use the `.plbackup` extension. The file is a four-byte
  `PLB1` header followed by zlib-compressed JSON from
  `BackupService.encode`.
- Manual export remains readable JSON. Compression is **not encryption**.
- The Data Management restore picker accepts both `.json` and `.plbackup`.
  Both are decoded to the same validated backup DTO before the existing
  atomic `BackupService.restore` path is used.
- The automatic backup DTO is the same full `LedgerBackup` (records, settings,
  custom icons, exchange rates and rate history); no schema change.

### Triggers and retention

- Data changes are coalesced: a 30-second idle debounce writes one snapshot
  rather than one file per transaction.
- Pending changes are flushed when the app enters the background.
- On return to the foreground the app retries when there is no success yet,
  the last attempt failed, or the last success is 24 hours old.
- A registered `BGAppRefreshTask` is requested opportunistically (identifier
  `com.personalledger.ios.autobackup.refresh`); iOS decides when or whether to
  run it. The app does not promise an exact schedule.
- The manual “Back Up Now” button is available after enabling automatic
  backup.
- Keep the latest 5, 10 or 20 snapshots (default 10). Pruning only considers
  files whose name begins with `PersonalLedger-Auto-`; other files in the
  folder are never removed.
- This is snapshot backup, **not cloud sync**. Restoring still overwrites the
  current ledger and requires explicit confirmation.

### Practical properties

- Backup work runs in a detached utility task; file output is flushed to the
  main actor only as status.
- Files are written atomically with `NSFileCoordinator`; a failed write keeps
  the previous successful status and records the error for the next retry.
- The UI shows last success time, last size, whether a backup is running, and
  the latest error.
- With 10,000 transactions, a Debug simulator probe measured 83–95 ms for
  `makeBackup + encode`, 3.52 MB of JSON, and about 141 KB compressed
  `.plbackup`. These numbers should be re-measured after changing the backup
  DTO.
- Automatic backup settings, bookmarks and status are device-local
  (`UserDefaults`, key `ledger.autoBackup.preferences`). They are intentionally
  omitted from `LedgerBackup`.

## App Lock

- Enabling it asks for device authentication with
  `LocalAuthentication`'s `.deviceOwnerAuthentication`: Face ID or Touch ID,
  falling back to the iPhone passcode. The same verification is required to
  turn App Lock off.
- There is no app-specific password and no biometric data is stored by the
  app. The only persisted state is the enabled flag and grace-period choice
  (`ledger.appLock.enabled`, `ledger.appLock.graceSeconds`).
- The lock screen appears on cold launch when enabled and when returning after
  the chosen grace period. The grace options are Immediately, After 1 minute
  and After 5 minutes; default is Immediately.
- Automatic Face ID/Touch ID prompting happens only while the scene is active,
  once per lock. Cancelling leaves an explicit “Unlock” button; it does not
  loop prompts.
- The app disables and accessibility-hides the main TabView while locked.
  `PrivacyShieldView` covers the app whenever it is inactive, hiding account
  amounts from App Switcher snapshots.
- App Lock is a UI gate. It does **not** encrypt `ledger.sqlite`; a
  jailbroken device or extracted backup is outside its protection. Backups
  remain plaintext compressed JSON. See [SECURITY](../SECURITY.md).

## Verification

As of 1.4.0: 93 unit tests + 36 UI Simulator tests. Unit coverage includes
compressed round-trip, local/folder destinations, retention of app-created
files, debounced coalescing, enable/disable authentication, grace period and
persisted lock state. UI tests cover the automatic-backup settings page,
app-lock settings page, and a background → lock screen → unlock flow.
