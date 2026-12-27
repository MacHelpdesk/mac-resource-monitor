# Changelog

## [Unreleased]

## [0.1.1] - 2026-12-28

### Added

- 選單列的數字前面有圖示，看得出是 CPU。

### Fixed

- 選單列放不下圖示時，App 會說明原因與處理方式，不再什麼都沒有（#1）。
- 收起 Claude Code 的清單後，視窗上下不再空出一截。
- Mac 睡眠或 App 沒開的時段，圖上是空白，不再畫成一條線。
- 過了午夜，圖上的時間不再被日期擠掉。

## [0.1.0] - 2026-12-27

### Added

- 選單列顯示 CPU 用量；視窗依 App 與 Claude Code session 分組，列出可能殘留與重複的程式，以及最近 6 小時（MacHelpdesk/mac-helpdesk#39）。
- 記憶體快用完時暫停正在暴增的程式，並詢問要繼續還是結束（MacHelpdesk/mac-helpdesk#34）。
