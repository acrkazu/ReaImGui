# REAPER AI Assistant

日本語や英語でコマンドを入力するだけで、AIがREAPERを自動操作してくれるスクリプトです。
**GitHub Copilot サブスクリプションがあれば追加課金不要**で利用できます。

---

## 必要なもの

| 必要なもの | 説明 |
|---|---|
| **REAPER** | v6.0 以上推奨 |
| **ReaImGui 拡張** | モダンUIに必要。[ReaPack](https://reapack.com/) からインストール可能。なくても動作するが UI が簡易版になる |
| **curl** | HTTP通信に使用。Windows 10 1803以降は標準搭載。macOS/Linux は標準搭載 |
| **GitHub PAT** | GitHub Copilotを利用する場合に必要 (無料枠あり) |
| **OpenAI APIキー** | OpenAIを利用する場合に必要 (有料) |

### ReaImGui のインストール方法
1. REAPER メニュー → Extensions → ReaPack → Browse packages
2. 検索欄に `ReaImGui` と入力
3. `ReaImGui: ReaScript binding for Dear ImGui` を右クリック → Install
4. REAPER を再起動

---

## インストール

1. `REAPER_AI_Assistant.lua` を REAPER の Scripts フォルダにコピーする
   - Windows: `C:\Users\<ユーザー名>\AppData\Roaming\REAPER\Scripts\`
   - macOS: `~/Library/Application Support/REAPER/Scripts/`
   - Linux: `~/.config/REAPER/Scripts/`

2. REAPER メニュー → Actions → Show action list → Load
3. `REAPER_AI_Assistant.lua` を選択して実行

---

## 初回設定: GitHub Copilotを使う場合 (推奨)

### 1. GitHub Personal Access Token (PAT) を発行する

1. GitHub → 右上のプロフィールアイコン → **Settings**
2. 左サイドバー最下部 → **Developer settings**
3. **Personal access tokens** → **Fine-grained tokens** → **Generate new token**
4. アクセス許可で **`models:read`** にチェックを入れる
5. 生成されたトークン (`github_pat_...`) をコピーしておく

> ⚠️ GitHub Copilot サブスクリプションが必要です。GitHub Models の無料枠はレート制限がありますが、一般的な用途には十分です。

### 2. スクリプトで設定する

1. スクリプトを起動
2. **[設定]** ボタンをクリック
3. `GitHub Copilot (推奨)` を選択 (デフォルト)
4. 発行した PAT を貼り付け
5. **保存** をクリック

---

## 初回設定: OpenAI API を使う場合

1. [platform.openai.com](https://platform.openai.com/) → API keys からキーを取得
2. [設定] → `OpenAI API` を選択 → APIキーを入力 → 保存

---

## 使い方

コマンド入力欄に日本語または英語でやりたいことを書いて **Enter** または **[送信]** を押すだけ！

### コマンド例

```
1番目のトラックをミュートにして
全トラックのボリュームを0dBにリセット
新しいオーディオトラックを3つ追加して
ギタートラックのパンを左に振って
プロジェクトを保存して
再生を開始して
全トラックのソロを解除して
トラック2にReaCompを追加して
カーソルを最初に戻して
```

英語でも動きます：
```
Mute all tracks
Set track 1 volume to -6dB
Add a reverb plugin to track 3
Start playback
Save the project
```

---

## 動作の流れ

```
テキスト入力
    ↓
GitHub Models / OpenAI API に送信 (curl)
    ↓
AIが REAPER 用の Lua コードを生成
    ↓
(確認モードON) → コードプレビュー表示 → [実行する] ボタン
(確認モードOFF) → 自動実行
    ↓
REAPER 上で実行 → 完了メッセージ
```

> ⚠️ **注意**: API 呼び出し中 (通常 2【10 秒) は REAPER が一時的に応答しない場合があります。

---

## 設定項目

| 項目 | 説明 | デフォルト |
|---|---|---|
| AIプロバイダ | GitHub Copilot / OpenAI | GitHub Copilot |
| API Key/Token | GitHub PAT または OpenAI キー | (未設定) |
| モデル | 使用するモデル | `gpt-4o-mini` |
| 実行前に確認 | コード実行前にプレビューを表示 | ON (推奨) |

### GitHub Models で使えるモデル例

| モデル | 特徴 |
|---|---|
| `gpt-4o-mini` | 速い・安価・十分な精度 ← **推奨** |
| `gpt-4o` | 高精度 |
| `Meta-Llama-3.1-70B-Instruct` | Metaオープンソースモデル |

---

## トラブルシューティング

### `curlが見つかりません`エラーが出る
- Windows の場合: PowerShell から `curl --version` で確認。古い Windows は curl が入っていないので [curl のサイト](https://curl.se/windows/) からダウンロード

### APIエラーが出る
- GitHub PAT の `models:read` スコープが有効か確認
- PAT の有効期限が切れていないか確認
- GitHub Copilot サブスクリプションが有効か確認

### 生成されたコードが動かない
- コードプレビューに表示されたコードを確認
- REAPER のコンソール (`Actions → ReaScript console`) にエラーが出ていないか確認
- コマンドをより具体的に書き直す（例:「ミュートして」→「1番目のトラックのミュートをONにして」）

---

## ファイル構成

```
REAPER/Scripts/
├── REAPER_AI_Assistant.lua     ← メインスクリプト
├── REAPER_AI_config.ini        ← 設定ファイル (自動生成)
├── reaper_ai_payload.json      ← 一時ファイル (自動生成・削除可)
└── reaper_ai_response.json     ← 一時ファイル (自動生成・削除可)
```

---

## セキュリティについて

- AIが生成したコードは REAPER 内の Lua 環境で実行されます
- **「実行前に確認する」オプションをONにしておくことを強く推奨します**
- GitHub PAT または APIキーは `config.ini` に保存されます。このファイルを他人と共有しないでください
- 生成されたコードは `pcall` でラップされており、エラーが発生しても REAPER がクラッシュすることはありません

---

## ライセンス

MIT License

---

## 必要なもの

| 必要なもの | 説明 |
|---|---|
| **REAPER** | v6.0 以上推奨 |
| **ReaImGui 拡張** | モダンUIに必要。[ReaPack](https://reapack.com/) からインストール可能。なくても動作するが UI が簡易版になる |
| **curl** | HTTP通信に使用。Windows 10 1803以降は標準搭載。macOS/Linux は標準搭載 |
| **OpenAI APIキー** | [platform.openai.com](https://platform.openai.com/) から取得 |

### ReaImGui のインストール方法
1. REAPER メニュー → Extensions → ReaPack → Browse packages
2. 検索欄に `ReaImGui` と入力
3. `ReaImGui: ReaScript binding for Dear ImGui` を右クリック → Install
4. REAPER を再起動

---

## インストール

1. `REAPER_AI_Assistant.lua` を REAPER の Scripts フォルダにコピーする
   - Windows: `C:\Users\<ユーザー名>\AppData\Roaming\REAPER\Scripts\`
   - macOS: `~/Library/Application Support/REAPER/Scripts/`
   - Linux: `~/.config/REAPER/Scripts/`

2. REAPER メニュー → Actions → Show action list → Load
3. `REAPER_AI_Assistant.lua` を選択して実行

---

## 初回設定

1. スクリプトを実行すると UI が開く
2. **[設定]** ボタンをクリック
3. OpenAI API Key を入力
4. モデルを選択（推奨: `gpt-4o-mini`）
5. **保存** をクリック

設定は自動的に `REAPER/Scripts/REAPER_AI_config.ini` に保存されます。

---

## 使い方

コマンド入力欄に日本語または英語でやりたいことを書いて **Enter** または **[送信]** を押すだけ！

### コマンド例

```
1番目のトラックをミュートにして
全トラックのボリュームを0dBにリセット
新しいオーディオトラックを3つ追加して
ギタートラックのパンを左に振って
プロジェクトを保存して
再生を開始して
全トラックのソロを解除して
トラック2にReaCompを追加して
カーソルを最初に戻して
```

英語でも動きます：
```
Mute all tracks
Set track 1 volume to -6dB
Add a reverb plugin to track 3
Start playback
Save the project
```

---

## 動作の流れ

```
コマンド入力
    ↓
OpenAI API に送信 (gpt-4o-mini など)
    ↓
AIが REAPER 用の Lua コードを生成
    ↓
(確認モードON) → コードプレビュー表示 → [実行する] ボタン
(確認モードOFF) → 自動実行
    ↓
REAPER 上で実行 → 完了メッセージ
```

> ⚠️ **注意**: API 呼び出し中 (通常 2〜10 秒) は REAPER が一時的に応答しない場合があります。

---

## 設定項目

| 項目 | 説明 | デフォルト |
|---|---|---|
| API Key | OpenAI API キー | (未設定) |
| モデル | 使用する GPT モデル | `gpt-4o-mini` |
| 実行前に確認する | コード実行前にプレビューを表示 | ON (推奨) |

### モデルの選び方

| モデル | 速度 | 精度 | コスト |
|---|---|---|---|
| `gpt-4o-mini` | 速い | 良い | 安い ← **推奨** |
| `gpt-4o` | 普通 | 非常に良い | 普通 |
| `gpt-4-turbo` | 普通 | 非常に良い | 高い |

---

## トラブルシューティング

### 「curlが見つかりません」エラーが出る
- Windows の場合: PowerShell から `curl --version` で確認。古い Windows は curl が入っていないので [curl のサイト](https://curl.se/windows/) からダウンロード
- macOS/Linux: `curl --version` で確認

### APIエラーが出る
- API キーが正しいか確認
- OpenAI のアカウントにクレジットが残っているか確認
- インターネット接続を確認

### 生成されたコードが動かない
- コードプレビューに表示されたコードを確認
- REAPER のコンソール (`Actions → ReaScript console`) にエラーが出ていないか確認
- コマンドをより具体的に書き直す（例:「ミュートして」→「1番目のトラックのミュートをONにして」）

### ReaImGui がない場合
ReaImGui がインストールされていない場合は、シンプルなダイアログモードで動作します。機能は同じですが見た目がシンプルになります。

---

## ファイル構成

```
REAPER/Scripts/
├── REAPER_AI_Assistant.lua     ← メインスクリプト
├── REAPER_AI_config.ini        ← 設定ファイル (自動生成)
├── reaper_ai_payload.json      ← 一時ファイル (自動生成・削除可)
└── reaper_ai_response.json     ← 一時ファイル (自動生成・削除可)
```

---

## セキュリティについて

- AIが生成したコードは REAPER 内の Lua 環境で実行されます
- **「実行前に確認する」オプションをONにしておくことを強く推奨します**
- APIキーは `config.ini` に平文で保存されます。このファイルを他人と共有しないでください
- 生成されたコードは `pcall` でラップされており、エラーが発生しても REAPER がクラッシュすることはありません

---

## ライセンス

MIT License
#   R e a I m G u i  
 