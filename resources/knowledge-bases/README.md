# 知識庫開發資源

這裡管理 Revit MCP 開發時使用的外部知識參考。來源登記在 [resources.json](resources.json)，本機下載的 repo 保留獨立 Git 歷史，並由主專案的 `.gitignore` 排除。重新 clone 主專案時，請依本頁下載資源。

## 台灣建築師知識庫

| 項目 | 設定 |
|---|---|
| 使用者 fork / `origin` | [hb5138111/HJPLUS_Taiwan_Architect_KB](https://github.com/hb5138111/HJPLUS_Taiwan_Architect_KB) |
| 原始來源 / `upstream` | [h30190/HJPLUS_Taiwan_Architect_KB](https://github.com/h30190/HJPLUS_Taiwan_Architect_KB) |
| 本機位置 | `resources/knowledge-bases/HJPLUS_Taiwan_Architect_KB` |
| 穩定分支 | `main`，追蹤 `origin/main` |
| AI 查閱入口 | clone 內的 `AGENTS.md`、`raw/index.md` |
| 開發參考 | `raw/`、`知識樣板/`、`scripts/`、`mcp/` |
| 本機索引 | clone 內的 `docs/kb.json`，由既有 `scripts/kb_index.py` 產生 |
| 授權 | 文件 CC BY-SA 4.0；程式 Apache 2.0，保留來源 repo 的 LICENSE |

## 分支管理

### 每天使用前檢查

依 Asia/Taipei 日期，每天第一次使用本機知識資源或知識庫 MCP 前，先確認 fork 與上游是否有更新。另安排每天台灣時間 08:00 背景檢查；排程未執行時，由使用前檢查補上。

沿用下方 `Status`、`Fetch`、`Update`，不另開知識庫 server。只有完整成功的 `Fetch` 回報，且日期、來源 URL、本機 HEAD 與分支均符合目前狀態，才可記錄為當天已檢查；`Status` 回報或網路失敗不算。紀錄放在 gitignored 的 `state.local.json`。

自己的 fork 有新版本時，只在乾淨、可 fast-forward 的 `main` 上更新；更新後重跑 OKF 驗證、重建索引並讀回 HEAD。若只是上游有新版本，先下載 Git objects 並回報差異，保留自己的 fork 歷史。遇到本機修改、主題分支、歷史分歧或驗證失敗時，保留現況並明確說明。

沒有更新時保持安靜；有更新、檢查失敗或需要處理時才通知。若當天無法連網，明示無法確認最新版本，不能把舊紀錄當成今日檢查成功。此規則涵蓋資源版本，法規條文的時效仍需依知識庫查證流程核對。

### 手動管理入口

在 Revit MCP 專案根目錄，以 PowerShell 7（`pwsh`）執行。Windows 內建的 PowerShell 5.1 不能用：腳本開頭要求 7.0，而且 5.1 會把 git 的進度訊息當成錯誤，讓 `Fetch` / `Update` 中斷。沒有 `pwsh` 時先安裝：

```powershell
winget install --id Microsoft.PowerShell --source winget
```

```powershell
# 讀取分支、版本與目前 remote refs 的差異；不連網、不更動 checkout。
./scripts/manage-architect-kb.ps1 -Action Status -AsJson

# 下載 fork 與上游的新 refs；不合併、不改工作檔。
./scripts/manage-architect-kb.ps1 -Action Fetch -AsJson

# 只在乾淨 main 上，從自己的 origin/main 做 fast-forward 更新。
./scripts/manage-architect-kb.ps1 -Action Update -AsJson
```

有未提交修改、位於主題分支、或本機與 fork 無法 fast-forward 時，`Update` 會停止並說明原因。`Status` 比較的是最後一次抓取的 refs；需要最新遠端狀態時先執行 `Fetch`。

`Update` 只刷新 `origin`；上游比較仍使用上次抓取的 refs。知識內容更新後，需重跑下方的 OKF 驗證與索引產生步驟。

主題開發在知識庫 clone 中另建 `codex/<topic>` 分支。預設 push 目的地是自己的 `origin`；`upstream` 保留抓取 URL，其 push URL 已停用。要吸收上游變更，先看 `origin/main` 與 `upstream/main` 的差異，再依該次任務授權安排合併、驗證與送回 fork。

## 初次下載或重建

```powershell
git clone --origin origin --branch main https://github.com/hb5138111/HJPLUS_Taiwan_Architect_KB.git resources/knowledge-bases/HJPLUS_Taiwan_Architect_KB
git -C resources/knowledge-bases/HJPLUS_Taiwan_Architect_KB remote add upstream https://github.com/h30190/HJPLUS_Taiwan_Architect_KB.git
git -C resources/knowledge-bases/HJPLUS_Taiwan_Architect_KB remote set-url --push upstream https://example.invalid/upstream-push-disabled
git -C resources/knowledge-bases/HJPLUS_Taiwan_Architect_KB config remote.pushDefault origin
git -C resources/knowledge-bases/HJPLUS_Taiwan_Architect_KB config branch.main.pushRemote origin
git -C resources/knowledge-bases/HJPLUS_Taiwan_Architect_KB config pull.ff only
git -C resources/knowledge-bases/HJPLUS_Taiwan_Architect_KB config push.default simple
./scripts/manage-architect-kb.ps1 -Action Fetch
```

## 查閱與驗證

先用 `raw/index.md` 或現有知識庫 MCP 縮小主題，再在本機 clone 用 `rg` 找段落，讀取需要的 `domain.md` / `SKILL.md`。檢索來源與本機分支可能不同，引用時記錄本機 commit、相對路徑、條目查證狀態與資料日期。

在知識庫 clone 中，使用可執行的 Python 3 與 Node.js：

```powershell
python scripts/validate_okf.py
python scripts/kb_index.py --pretty
node mcp/test/smoke.js docs/kb.json
```

需要逐段完整讀過整個知識庫時，在 Revit MCP 專案根目錄用 `scripts/read-architect-kb.py`（`prepare` → `next` → 讀完後 `ack --chunk N`，可隨時 `status`）。讀取紀錄依知識庫 commit 存在 gitignored 的 `test-artifacts/architect-kb-review/<commit>/`；知識庫內容在讀取途中變動時會停止，不混用不同版本。

`validate_okf.py` 是知識結構驗證；它通過不代表條文、工程數值已查證。`smoke.js` 列出固定查詢的排序結果，供檢視；它不是法規正確性的判定。

現有 `tw-architect-kb` MCP 的預設索引與全文網址仍指向上游，下載 fork 不會自動切換它。本次加入的是本機開發資源；fork 尚未啟用 GitHub Pages。若後續要讓 MCP 搜尋自己的新增條目，需要一起指定可用的 fork 索引與全文來源。索引產生器目前的來源連結也固定指向上游，本機內容請依相對路徑與 commit 追溯。

Revit 專案的 `CLAUDE.md` 與 `domain/` SOP 維持本專案的方法權威；此資源供參考與貢獻使用。引用或移植文件時保留來源、授權及查證狀態。
