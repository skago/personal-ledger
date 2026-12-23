---
layout: default
title: 支援
description: 帳頁 / Ledger 支援：本地優先的 iPhone 個人帳本。
lang: zh-Hant
---

# 支援

<p class="small"><a href="{{ '/support/zh-Hans/' | relative_url }}" lang="zh-Hans">簡體中文</a> · <a href="{{ '/support/' | relative_url }}" lang="en">English</a> · <a href="{{ '/privacy/zh-Hant/' | relative_url }}">隱私權政策</a></p>

帳頁 / Ledger 是由一個人利用業餘時間維護的項目。歡迎中文或英文回饋。下面先給出最快的聯絡方式，以及大家最常問的問題。

目前版本：**帳頁 / Ledger 1.8.8 (Build 21)** · 更新於 **2026-12-23**。

## 聯絡

- **報告問題或提需求：**[開 Issue](https://github.com/skago/personal-ledger/issues/new/choose)。模板會詢問 App 版本和復現步驟。
- **一般問題或想法：**[GitHub Discussions](https://github.com/skago/personal-ledger/discussions)。
- **安全問題：**請使用[私有安全公告流程](https://github.com/skago/personal-ledger/security/advisories/new)，不要開公開 Issue。

請附 App 版本（我的 → 關於帳頁）、iOS 版本、操作步驟、預期和實際結果。請**不要**貼出真實帳本、備份、匯出檔案、Apple 帳戶資訊、設備標識或簽名憑據；用合成的簡單示例即可。回復不保證時限。

## 常見問題

### 需要帳號或登錄嗎？

不需要。App 直接打開本地帳本，不要求註冊。沒有開發者服務器或雲端帳號需要登錄。

### 會在設備之間同步嗎？

不會。**沒有雲同步。** 你可以選擇把自動備份寫到 iCloud Drive 或其他雲盤的檔案夾中，但那是檔案快照：沒有基於帳號的跨設備合併、衝突處理或實時同步。複製或還原備份需要你手動操作。

### 怎樣備份和還原？

我的 → 資料管理：

- **匯出完整 JSON 備份：** 通過系統檔案匯出器生成可讀的完整備份。這個功能免費。
- **從備份檔案還原：** 接受 JSON 和 `.plbackup`；完整備份的完整替換免費。
- **自定義備份**（按日期、收支類型或分類生成範圍備份）、**選擇性合併**和**自動備份**也免費。
- **自動備份：** 開啓後，把壓縮的 `.plbackup` 快照寫入本機或你選擇的檔案夾；按設置保留最近 5、10 或 20 份。

備份是明文（壓縮不等於加密），請妥善保管。

### 怎樣刪除全部資料？

要刪除 App 存在這台 iPhone 上的所有資料，請刪除 App。這會移除本地帳本資料庫、設置、本機自動備份和儲存的分類圖標。JSON 匯出檔案以及 iCloud Drive、Mac 或其他檔案夾中的備份不會隨之刪除，需要你在“檔案”App 或相應服務中自行刪除。邊界說明見[隱私政策]({{ '/privacy/zh-Hant/' | relative_url }})。

### 帳本有加密嗎？

App 依賴 iOS 的 App 沙盒和設備資料保護，沒有額外實現資料庫加密。**應用鎖是本機介面門禁，不是資料庫加密。** 備份也沒有加密。詳見[安全策略](https://github.com/skago/personal-ledger/blob/main/SECURITY.zh-CN.md)和隱私政策。

### 多幣種怎麼工作？

基準貨幣在“我的 → 貨幣與匯率”設置。匯率需要**手動維護**，App 不會聯網抓取。記一筆時的交易貨幣輸入預設關閉；可在“我的 → 貨幣與匯率 → 記一筆時顯示交易貨幣”開啓。關閉該開關不會改寫已有的外幣帳單。

### 應用鎖怎麼工作？

“我的 → 應用鎖”可以讓 App 再次打開時要求面容 ID、觸控 ID 或設備密碼。它使用 iOS 的 LocalAuthentication，只是介面門禁，不加密資料庫。

### App 免費嗎？帳頁 Pro 是什麼？

App 免費下載，**現有功能全部免費**：單頁記一筆、明細、搜尋、收支趨勢與分類統計、月度回顧、手動多幣種、完整 JSON 備份與還原、範圍備份與選擇性合併、自動備份、CSV 匯入與匯出、自定義分類圖標和頂部指標、應用鎖、語言與外觀。**帳頁 Pro** 保留一次買斷、非訂閱的商業模式；當前沒有已批准並完成驗收的 Pro 專屬權益，因此**暫未開放購買**，不展示可購買商品。未來若推出付費 Pro，購買與還原由 Apple 處理，可查看 [Apple 的“報告問題”頁面](https://reportaproblem.apple.com/)。

### App Store 或 TestFlight 能下載嗎？

截至 2026-12-23，**還沒有公開的 App Store 或 TestFlight 版本**。在上架前分享的構建都屬於預發布測試。有商店頁面後會更新這裡。源碼和開發文檔在 [GitHub 倉庫](https://github.com/skago/personal-ledger)。

### 有哪些已知限制？

沒有雲同步或帳號，匯率手動維護，不會自動下載匯率；自動備份是快照，不是同步引擎。**我的 → 資料管理支援匯出全部帳單為 CSV 和匯入 CSV 帳單。** CSV 適合閱讀、整理和遷移，**不是完整應用備份**，不包含所有設定、常用配置等；完整備份與還原請使用 JSON / `.plbackup`。同一個匯入入口也接受 TSV 和舊版 XLSX 表格（讀取第一個工作表）用於遷移，XLSX 沒有單獨的使用者入口。完整列表見項目的 [README](https://github.com/skago/personal-ledger/blob/main/README.zh-CN.md)。
