<!-- SPECTRA:START v1.5.0 -->

# Spectra Instructions

This project uses Spectra for Spec-Driven Development(SDD). Specs live in `docs/spectra/specs/`, change proposals in `docs/spectra/changes/`.

## Skills

Each `/spectra-*` skill carries its own trigger description; these are the groups:

- Shape and plan → `/spectra-discuss`, `/spectra-propose`
- Continue tasks for an identified change → `/spectra-apply`
- Update requirements or plans for an identified change → `/spectra-ingest`
- Quality gate → `/spectra-verify`, `/spectra-review`, `/spectra-analyze`, `/spectra-audit`, `/spectra-drift`, `/spectra-debug`
- Finish → `/spectra-archive`, `/spectra-commit`

Explicit skill invocation takes precedence. Apply existing authorization within its unchanged scope.

## Workflow

discuss? → propose → apply ⇄ ingest → verify / review → archive

- `discuss` is optional — skip if requirements are clear
- Requirements change mid-work? `ingest` → resume `apply`. When the user drafted the change in plan mode, that plan is the `ingest` source.

## Parked Changes

Changes can be parked（暫存）— temporarily moved out of `docs/spectra/changes/`. Parked changes won't appear in `spectra list` but can be found with `spectra list --parked`. To restore: `spectra unpark <name>`. The `/spectra-apply` and `/spectra-ingest` skills disclose parking and restore when the named operation is already explicitly requested; respect a known refusal, otherwise ask for missing authorization.

<!-- SPECTRA:END -->

# CLAUDE.md

- `Sources/ResourceMonitorCore/`：量測與判斷。判斷是純函式，用假資料測。
- `Sources/MacResourceMonitor/`：選單列 App。只有 `Signals` 會動到別的程式。
- 改判斷的條件時，`docs/design.md` 與測試一起改。
- 命令列參數可能有密碼：只在記憶體裡比對，不顯示、不寫檔。
- 測試時用 `defaults write org.machelpdesk.ResourceMonitor guards -bool NO` 關掉暫停。
- `Machine.swift`、`Gains.swift`、`Residents.swift` 來自 resource-allocation，兩邊目前是各自的副本。
- 共用規則見 [mac-helpdesk](https://github.com/MacHelpdesk/mac-helpdesk/blob/main/CLAUDE.md)。
