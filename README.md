# Mac Resource Monitor

Mac 變慢時，看得出 CPU 與 RAM 被誰用掉：哪個 App，或哪個 Claude Code session。RAM 快被某個程式用完時，先暫停它，再問你要怎麼辦。

**[下載最新版](https://github.com/MacHelpdesk/mac-resource-monitor/releases/latest)**　·　[所有版本](https://github.com/MacHelpdesk/mac-resource-monitor/releases)

需要 Apple 晶片的 Mac。解壓縮後拖進「應用程式」再打開；要每次登入時啟動，在「設定…」裡勾選。

> **早期版本。** 在 macOS 27.4、18 核、128 GB 的 Mac 上測過。0.2.5 也在 macOS 27.0.1、Apple M4、24 GB 的 Mac 上執行過。其他版本沒有測過。

## 它顯示什麼

選單列平常是「C 44%　G 12%　R 36.4」：C 是 CPU、G 是 GPU，都是佔整台 Mac 的比例；R 是 RAM 還剩幾 GB，越小越吃緊。在「設定…」裡可以改成顯示用了幾 GB 或百分比，也可以選 CPU 與 RAM 誰在左邊。點開之後：

- **最近 6 小時**（設定裡可以改成 1、12、24 小時或不刪除）：藍線是 CPU，綠線是 GPU，刻度是百分比；後面的淡橘色是 RAM，刻度是 GB。到頂就是滿載或用完。游標移到圖上，旁邊的小框會寫那一分鐘的用量，以及誰用最多 CPU。Mac 睡眠或 App 沒開的時段是空白。
- **誰在用**：依 App 分組，Claude Code 再依 session 的資料夾分開。CPU、GPU 與 RAM 各有一條長條，都是佔整台 Mac 的比例。
- **排序**：平常是綜合排序，CPU、GPU 或 RAM 其中一種用得多，就排在前面。點其中一個欄位的名稱，就只照那一種排，再點一次回到綜合。
- **其他**：點「其他」看裡面用量前 10 項，再點「再列 10 項」就繼續往下列，旁邊寫著還有幾項、共多少。想知道哪個程式佔了最多 RAM，點 RAM，清單就由大到小排；想看「其他」裡誰佔最多，再點開「其他」。Claude Code 的「其他」也能點開看資料夾。
- **可能殘留**：開它的程式已經不在、自己還在用 CPU 的。
- **開了不只一份**：同一個 session 內，相同副本在 30 秒內接連啟動且都已跑滿 10 分鐘，才列為可能重複，並顯示合計 CPU 和 RAM。session 結束後還在跑的副本，如果別的 session 正在用同一支程式，也會列出。這是推估，仍可能漏列或誤判。

### 選單列上看不到圖示

macOS 27 的選單列只放得下一部分圖示，新的 App 排在最後，圖示太多時就完全不會出現，按雙箭頭展開也找不到。App 發現這種情況時會跳出視窗說明一次。

- 結束幾個用不到的選單列 App，空出位置。圖示出現後，按住 ⌘ 往右拖，比較不會再被擠掉。
- 在那之前，再開一次 App，就會用一般視窗顯示同樣的內容。
- App 要放在「應用程式」。放在暫存資料夾裡時，圖示可能不會出現。

## RAM 保護

某個程式快速增加、RAM 快用完時，App 會**暫停**它並跳出視窗，由你選「繼續執行」或「結束」。

同一個指令開出很多程式、一起用完 RAM 時（例如一次編譯），會暫停其中正在增加的，問你一次「全部繼續」或「全部結束」。

- 對所有程式有效，不只 Claude Code。macOS 的背景程式與其他使用者的程式不暫停，只通知。
- 暫停不會釋放 RAM，結束才會。
- 互不相干的程式一起用完 RAM 時，不暫停任何一個，只跳出視窗說明誰佔得最多。
- Claude Code 開出的程式會暫停，session 本身不會跟著一起停。
- 不想要的話，在「設定…」裡取消勾選。

CPU 的部分只顯示，不停止任何程式。

## 已實測與未驗證

| | |
|---|---|
| 已實測 | App 自己平均用一個核心的 0.7%、RAM 22 MB，視窗開著時約 3%、36 MB；分組與總量一致；真的會暴增的程式被暫停後不再增加（以 8 GB 的門檻模擬）；兩顆按鈕；重新開啟後會再問一次暫停中的程式；選單列放不下圖示時的說明；一個指令開出的六個程式一起增加時被找到並暫停（以 8 GB 的門檻模擬），「全部繼續」與「全部結束」 |
| 未驗證 | 真的把整台 Mac 的 RAM 用到只剩 10%；通知上的按鈕；結束其他選單列 App 之後，圖示是否一定會出現；macOS 15 到 26（程式允許安裝，但沒有試過） |

## 建置

需要 Xcode 26 以上。

```bash
swift test
scripts/build-app.sh          # 產生 .build/MacResourceMonitor.app
```

在終端機看一次：`.build/debug/MacResourceMonitor --print`。第一行的「登入時啟動」說的是這個執行檔，不是已安裝的那一份。

判斷的條件與理由寫在 [`docs/design.md`](docs/design.md)。用量紀錄只留在你的 Mac：`~/.config/mac-resource-monitor/`。這個 repo 只放工具。

圖上 RAM 的平滑使用 [StatSwiftNonparametricRegression](https://github.com/StatSwift/StatSwiftNonparametricRegression)（MIT 授權）。
