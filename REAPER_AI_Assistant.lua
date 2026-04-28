-- @description REAPER AI Assistant - 自然言語でREAPERを操作
-- @version 1.1.0
-- @about
--   日本語や英語でコマンドを入力すると、AIがREAPERを操作してくれるスクリプトです。
--   必要なもの: ReaImGui拡張プラグイン(推奨), curl
--   対応プロバイダ: GitHub Copilot (GitHub Models) / OpenAI

local r = reaper

-- ============================================================
-- 定数・パス設定
-- ============================================================

local SCRIPT_NAME   = "REAPER AI Assistant"
local RESOURCE      = r.GetResourcePath()
local CONFIG_FILE   = RESOURCE .. "/Scripts/REAPER_AI_config.ini"
local TEMP_PAYLOAD  = RESOURCE .. "/Scripts/reaper_ai_payload.json"
local TEMP_RESPONSE = RESOURCE .. "/Scripts/reaper_ai_response.json"
local IS_WINDOWS    = r.GetOS():find("Win") ~= nil

-- ============================================================
-- 設定の読み書き
-- ============================================================

local cfg = {
    provider = "github",   -- "github" または "openai"
    api_key  = "",
    model    = "gpt-4o-mini",
    confirm  = "true",  -- 実行前に確認するか
}

-- プロバイダ別エンドポイント定義
local ENDPOINTS = {
    github = "https://models.inference.ai.azure.com/chat/completions",
    openai = "https://api.openai.com/v1/chat/completions",
}

local function loadConfig()
    local f = io.open(CONFIG_FILE, "r")
    if not f then return end
    for line in f:lines() do
        local k, v = line:match("^([%w_]+)=(.*)$")
        if k and cfg[k] ~= nil then cfg[k] = v end
    end
    f:close()
end

local function saveConfig()
    local f = io.open(CONFIG_FILE, "w")
    if not f then return end
    for k, v in pairs(cfg) do
        f:write(k .. "=" .. tostring(v) .. "\n")
    end
    f:close()
end

loadConfig()

-- ============================================================
-- AIへのシステムプロンプト (REAPER API リファレンス付き)
-- ============================================================

local SYS_PROMPT = [[You are an expert REAPER DAW automation assistant.
When given a user request in Japanese or English, output ONLY valid Lua ReaScript code.

STRICT RULES:
1. Output ONLY Lua code. No markdown code blocks (no ```), no explanations.
2. Code is executed directly via load() inside REAPER.
3. Wrap all operations in reaper.Undo_BeginBlock() / reaper.Undo_EndBlock("desc", -1).
4. Use reaper.MB(message, title, 0) to show the result to the user.
5. Indices are 0-based for tracks and items.
6. For volume: 1.0 = 0 dB. Use reaper.DB2SLIDER(db) to convert from dB.

REAPER API REFERENCE:

-- Tracks --
reaper.GetNumTracks()                              -- トラック数取得
reaper.GetTrack(0, idx)                            -- トラック取得 (0-based)
reaper.GetTrackName(track)                         -- bool, name
reaper.SetTrackName(track, name)                   -- トラック名変更
reaper.InsertTrackAtIndex(idx, true)               -- トラック挿入
reaper.DeleteTrack(track)                          -- トラック削除
reaper.SetMediaTrackInfo_Value(track, param, val)  -- トラックパラメータ設定
reaper.GetMediaTrackInfo_Value(track, param)       -- トラックパラメータ取得
  Params: "D_VOL"(volume,1.0=0dB), "D_PAN"(-1to1), "B_MUTE"(0/1),
          "I_SOLO"(0/1), "B_RECARM"(0/1), "I_NCHAN"(channels)

-- FX / エフェクト --
reaper.TrackFX_AddByName(track, fxname, recFX, instantiate)  -- FX追加 (instantiate=-1)
reaper.TrackFX_GetCount(track)                               -- FX数取得
reaper.TrackFX_GetFXName(track, fxidx)                       -- bool,name
reaper.TrackFX_SetEnabled(track, fxidx, enabled)             -- FX有効/無効
reaper.TrackFX_Delete(track, fxidx)                          -- FX削除
reaper.TrackFX_SetParamNormalized(track, fxidx, param, val)  -- パラメータ設定

-- トランスポート --
reaper.OnPlayButton()          -- 再生
reaper.OnStopButton()          -- 停止
reaper.OnRecordButton()        -- 録音
reaper.CSurf_OnPlay()
reaper.CSurf_OnStop()
reaper.GetPlayState()          -- 0=停止,1=再生,2=一時停止,4=録音
reaper.GetCursorPosition()     -- カーソル位置(秒)
reaper.SetEditCurPos(pos, true, false)  -- カーソル移動

-- アイテム --
reaper.CountMediaItems(0)              -- アイテム数
reaper.GetMediaItem(0, idx)            -- アイテム取得
reaper.GetActiveTake(item)             -- アクティブテイク取得
reaper.GetTakeName(take)               -- テイク名
reaper.SetMediaItemPosition(item, pos, true)    -- アイテム位置変更
reaper.SetMediaItemLength(item, len, true)      -- アイテム長変更
reaper.DeleteTrackMediaItem(track, item)        -- アイテム削除
reaper.GetMediaItemInfo_Value(item, "D_POSITION") -- アイテム位置取得
reaper.GetMediaItemInfo_Value(item, "D_LENGTH")   -- アイテム長取得
reaper.GetMediaItem_Track(item)                -- アイテムのトラック取得

-- プロジェクト --
reaper.Main_SaveProject(0, false)      -- 保存
reaper.GetProjectName(0)               -- bool, name
reaper.GetProjectLength(0)             -- プロジェクト長(秒)
reaper.UpdateArrange()                 -- アレンジビュー更新
reaper.UpdateTimeline()

-- ユーティリティ --
reaper.MB(msg, title, type)            -- ダイアログ表示 (type: 0=OK)
reaper.ShowMessageBox(msg, title, type)
reaper.DB2SLIDER(db)                   -- dB → 線形ゲイン変換
reaper.SLIDER2DB(val)                  -- 線形ゲイン → dB 変換
reaper.Undo_BeginBlock()
reaper.Undo_EndBlock(desc, -1)
reaper.PreventUIRefresh(1) / reaper.PreventUIRefresh(-1)  -- UI更新抑制

EXAMPLE (全トラックをミュート):
reaper.Undo_BeginBlock()
for i = 0, reaper.GetNumTracks() - 1 do
  local tr = reaper.GetTrack(0, i)
  reaper.SetMediaTrackInfo_Value(tr, "B_MUTE", 1)
end
reaper.Undo_EndBlock("全トラックをミュート", -1)
reaper.UpdateArrange()
reaper.MB("全トラックをミュートにしました", "完了", 0)
]]

-- ============================================================
-- JSON / テキスト ユーティリティ
-- ============================================================

local function jsonEscape(s)
    return (s
        :gsub('\\', '\\\\')
        :gsub('"',  '\\"')
        :gsub('\n', '\\n')
        :gsub('\r', '\\r')
        :gsub('\t', '\\t'))
end

-- OpenAI レスポンスから content フィールドを安全に抽出する
local function extractContent(json)
    local s, e = json:find('"content"%s*:%s*"')
    if not s then return nil end
    local pos = e + 1
    local buf = {}
    local escaped = false
    while pos <= #json do
        local c = json:sub(pos, pos)
        if escaped then
            if     c == 'n'  then buf[#buf+1] = '\n'
            elseif c == 'r'  then buf[#buf+1] = '\r'
            elseif c == 't'  then buf[#buf+1] = '\t'
            elseif c == '"'  then buf[#buf+1] = '"'
            elseif c == '\\' then buf[#buf+1] = '\\'
            else                   buf[#buf+1] = c
            end
            escaped = false
        elseif c == '\\' then
            escaped = true
        elseif c == '"' then
            break
        else
            buf[#buf+1] = c
        end
        pos = pos + 1
    end
    return table.concat(buf)
end

-- AIが誤ってMarkdownコードブロックを返した場合に除去する
local function stripCodeBlock(s)
    local inner = s:match('^%s*```lua%s*\n?(.-)\n?%s*```%s*$')
              or  s:match('^%s*```%s*\n?(.-)\n?%s*```%s*$')
    return (inner or s):match('^%s*(.-)%s*$')
end

-- ============================================================
-- AI API 呼び出し (curl 経由・同期) ※ GitHub Models / OpenAI 両対応
-- ============================================================

local function callAI(userMsg)
    if cfg.api_key == "" then
        local hint = cfg.provider == "github"
            and "[設定]ボタンからGitHub Personal Access Token (models:read スコープ) を入力してください。"
            or  "[設定]ボタンからOpenAI APIキーを入力してください。"
        return nil, "APIキー/トークンが設定されていません。\n" .. hint
    end

    local endpoint = ENDPOINTS[cfg.provider] or ENDPOINTS.openai

    -- ペイロードをファイルに書き出す (コマンドライン長の問題を回避)
    local payload = string.format(
        '{"model":"%s","messages":[{"role":"system","content":"%s"},{"role":"user","content":"%s"}],"temperature":0.1,"max_tokens":2000}',
        cfg.model,
        jsonEscape(SYS_PROMPT),
        jsonEscape(userMsg)
    )
    local pf = io.open(TEMP_PAYLOAD, "w")
    if not pf then
        return nil, "一時ファイルの作成に失敗しました:\n" .. TEMP_PAYLOAD
    end
    pf:write(payload)
    pf:close()

    -- 古いレスポンスファイルを削除
    os.remove(TEMP_RESPONSE)

    -- curl コマンド構築 (OS別)
    local cmd
    if IS_WINDOWS then
        cmd = string.format(
            'curl -s -X POST "%s"'
            .. ' -H "Content-Type: application/json"'
            .. ' -H "Authorization: Bearer %s"'
            .. ' --data-binary "@%s"'
            .. ' -o "%s"',
            endpoint,
            cfg.api_key,
            TEMP_PAYLOAD:gsub("/", "\\"),
            TEMP_RESPONSE:gsub("/", "\\")
        )
    else
        cmd = string.format(
            "curl -s -X POST '%s'"
            .. " -H 'Content-Type: application/json'"
            .. " -H 'Authorization: Bearer %s'"
            .. " --data-binary '@%s'"
            .. " -o '%s'",
            endpoint,
            cfg.api_key,
            TEMP_PAYLOAD,
            TEMP_RESPONSE
        )
    end

    -- 実行 (30秒タイムアウト・同期実行)
    -- ※ API呼び出し中はREAPERのUIが一時停止します (通常2〜10秒)
    r.ExecProcess(cmd, 30000)

    -- レスポンスを読み込む
    local rf = io.open(TEMP_RESPONSE, "r")
    if not rf then
        return nil, "APIレスポンスの読み取りに失敗しました。\ncurlがインストールされているか確認してください。"
    end
    local resp = rf:read("*a")
    rf:close()

    if resp == "" then
        return nil, "空のレスポンスが返りました。ネットワーク接続やAPIキーを確認してください。"
    end

    if resp:find('"error"') then
        local msg = resp:match('"message"%s*:%s*"([^"]+)"') or resp:sub(1, 300)
        return nil, "APIエラー: " .. msg
    end

    local content = extractContent(resp)
    if not content or content == "" then
        return nil, "レスポンスの解析に失敗しました:\n" .. resp:sub(1, 300)
    end

    return stripCodeBlock(content), nil
end

-- ============================================================
-- コード実行 (安全に pcall でラップ)
-- ============================================================

local function execCode(code)
    local fn, compileErr = load(code)
    if not fn then
        return false, "コンパイルエラー:\n" .. compileErr
    end
    local ok, runErr = pcall(fn)
    if not ok then
        return false, "実行エラー:\n" .. tostring(runErr)
    end
    return true, nil
end

-- ============================================================
-- ReaImGui が使えない場合のフォールバック (シンプルダイアログ)
-- ============================================================

if not r.APIExists("ImGui_CreateContext") then
    local function fallbackLoop()
        -- APIキー/トークンが未設定なら先に入力を促す
        if cfg.api_key == "" then
            local label = cfg.provider == "github"
                and "GitHub PAT (models:read スコープ) を入力:"
                or  "OpenAI APIキーを入力:"
            local ok, key = r.GetUserInputs(SCRIPT_NAME, 1, label, "")
            if ok and key ~= "" then
                cfg.api_key = key
                saveConfig()
            else
                r.MB("APIキー/トークンが必要です。スクリプトを終了します。", SCRIPT_NAME, 0)
                return
            end
        end

        while true do
            local ok, cmd = r.GetUserInputs(SCRIPT_NAME, 1, "コマンドを入力 (Cancelで終了):", "")
            if not ok or cmd == "" then break end

            -- ロード中メッセージ (ノンブロッキングダイアログがないため表示のみ)
            local code, err = callAI(cmd)

            if err then
                r.MB(err, "エラー", 0)
            else
                local preview = code:len() > 500 and (code:sub(1, 500) .. "\n... (省略)") or code
                local res = r.MB(
                    "コマンド: " .. cmd .. "\n\n"
                    .. "生成されたコード:\n" .. preview
                    .. "\n\n実行しますか？",
                    "確認", 4  -- 4 = YesNo
                )
                if res == 6 then  -- Yes
                    local success, execErr = execCode(code)
                    if not success then
                        r.MB(execErr, "実行エラー", 0)
                    end
                end
            end
        end
    end

    fallbackLoop()
    return  -- フォールバックモード終了
end

-- ============================================================
-- ReaImGui 本格 UI
-- ============================================================

local ctx = r.ImGui_CreateContext(SCRIPT_NAME)

-- UI ステート
local ui = {
    input        = "",
    last_code    = "",
    status       = "コマンドを入力してEnterキーか [送信] を押してください",
    status_ok    = true,
    loading      = false,
    show_settings = false,
    show_preview  = false,
    pending_code  = "",
    pending_cmd   = "",
    history       = {},
    -- 設定パネル用
    s_provider = cfg.provider,
    s_key      = cfg.api_key,
    s_model    = cfg.model,
    s_confirm  = cfg.confirm == "true",
}

-- カラー定数 (RGBA 0xRRGGBBAA)
local C = {
    ok   = 0x44FF88FF,
    err  = 0xFF5555FF,
    warn = 0xFFCC44FF,
    dim  = 0x888888FF,
    info = 0x55AAFFFF,
}

local win_open = true

local function setStatus(msg, ok)
    ui.status    = msg
    ui.status_ok = ok ~= false
end

local function addHistory(cmd, code, ok)
    table.insert(ui.history, 1, {
        cmd  = cmd,
        code = code,
        ok   = ok,
        time = os.date("%H:%M:%S"),
    })
    if #ui.history > 30 then table.remove(ui.history) end
end

-- コマンド処理 (同期)
local function processCommand(cmd)
    ui.loading   = true
    ui.last_code = ""
    setStatus("AIが考えています... (しばらくお待ちください)", true)

    local code, err = callAI(cmd)
    ui.loading = false

    if err then
        setStatus(err, false)
        addHistory(cmd, "", false)
        return
    end

    ui.last_code = code

    if cfg.confirm == "true" then
        ui.pending_code = code
        ui.pending_cmd  = cmd
        ui.show_preview = true
        setStatus("コードを確認して実行してください", true)
    else
        local ok, execErr = execCode(code)
        if ok then
            setStatus("実行完了!", true)
            addHistory(cmd, code, true)
        else
            setStatus(execErr, false)
            addHistory(cmd, code, false)
        end
    end
end

-- ============================================================
-- ウィンドウ描画: メインウィンドウ
-- ============================================================

local function drawMain()
    r.ImGui_SetNextWindowSize(ctx, 640, 500, r.ImGui_Cond_FirstUseEver())
    local vis, open = r.ImGui_Begin(ctx, SCRIPT_NAME .. "  ", true)
    win_open = open
    if not vis then r.ImGui_End(ctx); return end

    -- ---- ツールバー ----
    if r.ImGui_Button(ctx, "[設定]") then
        ui.show_settings = not ui.show_settings
    end
    r.ImGui_SameLine(ctx)
    local provLabel = cfg.provider == "github" and "GitHub Copilot" or "OpenAI"
    r.ImGui_TextDisabled(ctx, provLabel .. " / " .. cfg.model)
    r.ImGui_SameLine(ctx)
    if #ui.history > 0 and r.ImGui_SmallButton(ctx, "履歴クリア") then
        ui.history = {}
    end
    r.ImGui_Separator(ctx)

    -- ---- コマンド入力 ----
    r.ImGui_Text(ctx, "コマンド:")
    r.ImGui_PushItemWidth(ctx, -90)
    local enter, newInput = r.ImGui_InputText(
        ctx, "##cmd", ui.input,
        r.ImGui_InputTextFlags_EnterReturnsTrue()
    )
    ui.input = newInput
    r.ImGui_PopItemWidth(ctx)
    r.ImGui_SameLine(ctx)

    local canSend = not ui.loading and ui.input ~= ""
    if not canSend then r.ImGui_BeginDisabled(ctx) end
    local send = r.ImGui_Button(ctx, "送信", 80, 0)
    if not canSend then r.ImGui_EndDisabled(ctx) end

    if (send or enter) and canSend then
        local cmd = ui.input
        ui.input  = ""
        processCommand(cmd)
    end

    r.ImGui_Separator(ctx)

    -- ---- ステータス ----
    if ui.loading then
        r.ImGui_TextColored(ctx, C.warn, "AIが応答を生成中... REAPERは一時的に応答しない場合があります")
    elseif ui.status ~= "" then
        r.ImGui_TextColored(ctx, ui.status_ok and C.ok or C.err, ui.status)
    end

    -- ---- 最後に生成されたコード ----
    if ui.last_code ~= "" then
        r.ImGui_Separator(ctx)
        r.ImGui_TextColored(ctx, C.dim, "最後に生成されたコード:")
        r.ImGui_InputTextMultiline(ctx, "##lcode", ui.last_code, -1, 110,
            r.ImGui_InputTextFlags_ReadOnly())
    end

    -- ---- 履歴 ----
    if #ui.history > 0 then
        r.ImGui_Separator(ctx)
        r.ImGui_TextColored(ctx, C.dim, "履歴 (行にカーソルを合わせるとコードを表示):")
        if r.ImGui_BeginChild(ctx, "##hist", 0, -1) then
            for _, h in ipairs(ui.history) do
                local label = string.format("[%s] %s", h.time,
                    h.cmd:sub(1, 70) .. (h.cmd:len() > 70 and "..." or ""))
                r.ImGui_TextColored(ctx, h.ok and C.ok or C.err, label)
                if r.ImGui_IsItemHovered(ctx) and h.code ~= "" then
                    if r.ImGui_BeginTooltip(ctx) then
                        r.ImGui_TextWrapped(ctx, h.code:sub(1, 600))
                        r.ImGui_EndTooltip(ctx)
                    end
                end
            end
        end
        r.ImGui_EndChild(ctx)
    end

    r.ImGui_End(ctx)
end

-- ============================================================
-- ウィンドウ描画: 設定パネル
-- ============================================================

local function drawSettings()
    if not ui.show_settings then return end
    r.ImGui_SetNextWindowSize(ctx, 440, 310, r.ImGui_Cond_Appearing())
    local vis, open = r.ImGui_Begin(ctx, "設定##cfg", true)
    if not vis then
        if not open then ui.show_settings = false end
        r.ImGui_End(ctx)
        return
    end

    -- ---- プロバイダ選択 ----
    r.ImGui_Text(ctx, "AIプロバイダ:")
    local ghSelected = ui.s_provider == "github"
    local oaSelected = ui.s_provider == "openai"
    if r.ImGui_RadioButton(ctx, "GitHub Copilot (推奨・無料枠あり)##gh", ghSelected) then
        ui.s_provider = "github"
        if ui.s_model == "gpt-4o-mini" or ui.s_model == "gpt-4o" then
            -- モデルはそのまま使えるので変更不要
        end
    end
    if r.ImGui_RadioButton(ctx, "OpenAI API##oa", oaSelected) then
        ui.s_provider = "openai"
    end

    r.ImGui_Separator(ctx)

    -- プロバイダ別のAPIキーラベルとヒント
    if ui.s_provider == "github" then
        r.ImGui_Text(ctx, "GitHub Personal Access Token (PAT):")
        r.ImGui_TextColored(ctx, C.dim, "github.com → Settings → Developer settings → Personal access tokens")
        r.ImGui_TextColored(ctx, C.dim, "スコープ: models:read  (Fine-grained tokens 推奨)")
    else
        r.ImGui_Text(ctx, "OpenAI API Key:")
        r.ImGui_TextColored(ctx, C.dim, "platform.openai.com → API keys から取得")
    end
    r.ImGui_SetNextItemWidth(ctx, -1)
    local _, k = r.ImGui_InputText(ctx, "##apikey", ui.s_key,
        r.ImGui_InputTextFlags_Password())
    ui.s_key = k

    r.ImGui_Spacing(ctx)
    r.ImGui_Text(ctx, "モデル:")
    r.ImGui_SetNextItemWidth(ctx, -1)
    local _, m = r.ImGui_InputText(ctx, "##model", ui.s_model)
    ui.s_model = m
    if ui.s_provider == "github" then
        r.ImGui_TextColored(ctx, C.dim, "GitHub Models: gpt-4o-mini / gpt-4o / Meta-Llama-3.1-70B-Instruct")
    else
        r.ImGui_TextColored(ctx, C.dim, "OpenAI: gpt-4o-mini (安価) / gpt-4o (高精度)")
    end

    r.ImGui_Spacing(ctx)
    local _, sc = r.ImGui_Checkbox(ctx, "実行前にコードを確認する (推奨)", ui.s_confirm)
    ui.s_confirm = sc

    r.ImGui_Spacing(ctx)
    r.ImGui_Separator(ctx)

    if r.ImGui_Button(ctx, "保存", 100, 0) then
        cfg.provider = ui.s_provider
        cfg.api_key  = ui.s_key
        cfg.model    = ui.s_model
        cfg.confirm  = ui.s_confirm and "true" or "false"
        saveConfig()
        ui.show_settings = false
        setStatus("設定を保存しました", true)
    end
    r.ImGui_SameLine(ctx)
    if r.ImGui_Button(ctx, "キャンセル") then
        ui.s_provider = cfg.provider
        ui.s_key      = cfg.api_key
        ui.s_model    = cfg.model
        ui.s_confirm  = cfg.confirm == "true"
        ui.show_settings = false
    end

    r.ImGui_End(ctx)
    if not open then ui.show_settings = false end
end

-- ============================================================
-- ウィンドウ描画: コード確認 (実行前プレビュー)
-- ============================================================

local function drawPreview()
    if not ui.show_preview then return end
    r.ImGui_SetNextWindowSize(ctx, 600, 400, r.ImGui_Cond_Appearing())
    local vis, open = r.ImGui_Begin(ctx, "コード確認・実行##prev", true)
    if not vis then
        if not open then ui.show_preview = false end
        r.ImGui_End(ctx)
        return
    end

    r.ImGui_TextColored(ctx, C.info, "コマンド: " .. ui.pending_cmd)
    r.ImGui_Separator(ctx)
    r.ImGui_Text(ctx, "AIが生成したコード (読み取り専用):")
    r.ImGui_InputTextMultiline(ctx, "##pcode", ui.pending_code, -1, -44,
        r.ImGui_InputTextFlags_ReadOnly())

    if r.ImGui_Button(ctx, "実行する", 120, 0) then
        local ok, err = execCode(ui.pending_code)
        addHistory(ui.pending_cmd, ui.pending_code, ok)
        setStatus(ok and "実行完了!" or err, ok)
        ui.show_preview = false
    end
    r.ImGui_SameLine(ctx)
    if r.ImGui_Button(ctx, "キャンセル", 100, 0) then
        ui.show_preview = false
        setStatus("キャンセルしました", true)
    end
    r.ImGui_SameLine(ctx)
    r.ImGui_TextColored(ctx, C.dim, "※ コードを確認してから実行してください")

    r.ImGui_End(ctx)
    if not open then ui.show_preview = false end
end

-- ============================================================
-- メインループ
-- ============================================================

local function loop()
    drawMain()
    drawSettings()
    drawPreview()
    if win_open then r.defer(loop) end
end

loop()
