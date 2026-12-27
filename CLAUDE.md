# CLAUDE.md

- `Sources/ResourceMonitorCore/`：量測與判斷。判斷是純函式，用假資料測。
- `Sources/MacResourceMonitor/`：選單列 App。只有 `Signals` 會動到別的程式。
- 改判斷的條件時，`docs/design.md` 與測試一起改。
- 命令列參數可能有密碼：只在記憶體裡比對，不顯示、不寫檔。
- 測試時用 `defaults write org.machelpdesk.ResourceMonitor guards -bool NO` 關掉暫停。
- `Machine.swift`、`Gains.swift`、`Residents.swift` 來自 resource-allocation，兩邊目前是各自的副本。
- 共用規則見 [mac-helpdesk](https://github.com/MacHelpdesk/mac-helpdesk/blob/main/CLAUDE.md)。
