# APS リニューアル デザインシステム

PRM (`/Users/2ka3kidera/Desktop/pal-recruit-manager/app/src/app/globals.css`) のトークン v2 を採用。

## カラートークン

### ブランド
- `--prm-red: #E60012` — 重要操作・緊急・期限超過**のみ**
- `--prm-red-dark: #B8000E`
- `--prm-red-ink: #B42332` — 赤い「文字」（白地 6.51:1）
- `--prm-red-bg: #FCEDEE`
- `--prm-red-line: #F2CDD1`
- `--prm-navy: #1F3A5F` — ブランド表現・見出し（白地 9.8:1）
- `--prm-navy-bg: #E9EFF6`

### 文字・面（ウォーム）
- `--prm-ink: #2A2721` — 本文（白地 14.6:1）
- `--prm-ink-mid: #555046` — 補助本文（白地 7.9:1）
- `--prm-ink-weak: #6B6458` — 注記（白地 5.6:1）
- `--prm-bg: #F7F5F0` — 画面背景：ウォームホワイト
- `--prm-white: #FFFFFF` — カード背景
- `--prm-sub-bg: #F4F1EA` — 表の見出し行・ホバー
- `--prm-line: #E3DED2` — 境界線
- `--prm-line-strong: #D2CBBB`
- `--prm-sel: #EDF3F9` — 選択中の行
- `--prm-sand-bg: #EDE5D7` — サンドベージュ

### サイドバー
- `--prm-side-bg: #F1EDE3` — メニューの地
- `--prm-side-bg2: #1F3A5F` — ロゴ面（ブランドの濃紺）
- `--prm-side-ink: #2E2A22` — メニュー文字
- `--prm-side-weak: #6B6354` — グループ見出し
- `--prm-side-line: #DFD8C8`
- `--prm-side-on: #FFFFFF` — 選択中：白く抜き＋左に赤いライン

### 意味別（ink / accent / bg / line の4段）
- blue: `#2F6485` / `#529AC2` / `#EAF4FA` / `#C5DEEE`
- teal: `#136E73` / `#168B91` / `#E5F3F2` / `#B5DCDA`
- indigo: `#565B8C` / `#797EAD` / `#EFEEF8` / `#CFCEE6`
- green: `#2F6A55` / `#397D65` / `#E8F2EC` / `#BFDCCD`
- amber: `#8A5E16` / `#C58B32` / `#FCF2DF` / `#EDD8AE`
- gray: `#5A5648` / `#6B6658` / `#F1EEE7` / `#DCD6C9`

## タイポグラフィ

- `--prm-fs-page: 28px` — ページタイトル
- `--prm-fs-lead: 14px` — ページ説明
- `--prm-fs-sec: 19px` — セクション見出し
- `--prm-fs-kpi: 34px` — KPI数値
- `--prm-fs-th: 13px` — 表見出し
- `--prm-fs-td: 14px` — 表本文
- `--prm-fs-label: 14px` — 入力ラベル
- `--prm-fs-note: 13px` — 補助情報

## スペーシング

- `--prm-gap: 12px`
- `--prm-pad: 16px`

## 原則

1. **色は装飾ではなく意味を運ぶ**。同じ意味は全画面で同じ色
2. **濃い色で塗りつぶさない**。薄い面＋アクセント線＋濃い文字で読ませる
3. **色だけで意味を伝えない**。必ずラベルを添える
4. **PALレッドは緊急のみ**。選択中のメニューや通常見出しには使わない
5. 文字サイズは **12px 以上**（補助表示も）
6. 画面に収めるために文字を小さくするのではなく、余白と並べ方で直す

## コンポーネント（APS で用意する最小セット）

- App Shell: Sidebar（固定、折畳み対応）＋ Topbar ＋ Main
- Card: `background: var(--prm-white); border: 1px solid var(--prm-line); border-radius: 12px;`
- Section Head: 左タイトル＋右に「◯◯へ →」導線
- KPI Tile: 上ラベル小・下数値大・右上チップ可
- Status Chip: 選考ステータス別、薄面＋濃インク
- Data Table: 縞なし、見出しグレー、ホバー sub-bg、金額右寄せ nowrap tabular-nums
- Filter Row: 検索＋セレクタ横並び、ヘッダ下に配置
- Drawer: 右から 480-720px 展開、タブで情報分類
- Button: primary (navy) / danger (red) / ghost (border only) / link

## 金額表示（既存 formatMoney / money-value 等を踏襲）

- `.money-value`: 1行表示・tabular-nums・ellipsisなし
- `.money-kpi`: KPI用。font-size clamp(22px, 2vw, 34px)
- `.money-cell`: 表セル用。右寄せ・tabular-nums
