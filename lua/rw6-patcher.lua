-- RW6 글꼴 패처 (Hug-Double-K) — 워치 화면에서 저장소의 패치 묶음(RW6PATCH 1)을 받아 씀.
-- 흐름: 켜면 기기 확인 → [패치] 목록에서 고르기 → [시작] → 칸마다 받기·쓰기·확인 → 재시작
--       → 다시 켜면 [이어서]. 처음 패치 전에 원본 세 칸을 폰(Mi Manager)에 백업하고, [되돌리기] 는 그 백업을 씀.
-- 쓰기는 칸 하나씩만 하고, 칸마다 워치를 다시 켬(바뀐 글꼴을 읽게).
local lvgl = require("lvgl")

local REPO = "https://raw.githubusercontent.com/Hug-Double-K/rw6-font-patcher/main/"
local env = os.getenv or function() return nil end
local TMP = env("RW6P_TMP") or "/tmp/rw6p"            -- 작은 임시 파일
local DL = env("RW6P_DL") or "/data/rw6p-dl"          -- 받은 조각(재시작해도 남게 /data)
local STATE = env("RW6P_STATE") or "/data/rw6p.state" -- 이어서 할 일
local MIN_FREE = 15 * 1024 * 1024
-- 원본 백업: 처음 패치하기 전에 지금 글꼴 세 칸을 조각으로 읽어 폰(Mi Manager)에 올려 둠. 되돌리기는 그 조각을 받아 씀.
-- 저장소에는 원본 글꼴이 없고, 조각의 위치와 해시만 restore-info/ 에 있음.
local PHONE = env("RW6P_PHONE") or "http://10.1.10.1/"
local BACKUP = env("RW6P_BACKUP") or "/data/rw6p.backup"  -- "<버전> ok"(폰에 백업 있음) / "<버전> skip"(백업 없이 쓰기로 함)
local RESTORE_SLOTS = { "Medium", "Demibold", "Regular" }

local W, H = lvgl.HOR_RES(), lvgl.VER_RES()
local F18 = lvgl.Font("MiSans-Medium", 18)

local S = {}            -- 상태 한곳에
S.busy = false

----------------------------------------------------------------- 화면
local root = lvgl.Object(nil, {
    w = W, h = H, align = lvgl.ALIGN.CENTER,
    bg_color = "#0e1116", border_width = 0, pad_all = 0,
})
root:clear_flag(lvgl.FLAG.SCROLLABLE)
root:add_flag(lvgl.FLAG.EVENT_BUBBLE)   -- 길게 누르기 → 워치페이스 바꾸기

lvgl.Label(root, {
    x = 24, y = 40, text = "RW6 글꼴 패처", text_color = "#8fd3ff", text_font = F18,
})
local stepLabel = lvgl.Label(root, {
    x = 24, y = 66, w = W - 48, text = "", text_color = "#ffd166", text_font = F18,
})

local box = lvgl.Textarea(root, {
    x = 20, y = 96, w = W - 40, h = H - 96 - 116,
    text = "", radius = 12, border_width = 1, border_color = "#2f3542",
    bg_color = "#171b22", text_color = "#dfe4ec", text_font = F18,
    pad_all = 12, pad_bottom = 40,
})
box:add_flag(lvgl.FLAG.SCROLLABLE)
box:add_flag(lvgl.FLAG.EVENT_BUBBLE)

local lines = {}
local function say(text)
    lines[#lines + 1] = text
    if #lines > 60 then table.remove(lines, 1) end
    box:set { text = table.concat(lines, "\n") }
end
local function step(text) stepLabel:set { text = text or "" } end

local function button(x, w, text, color)
    local b = lvgl.Object(root, {
        x = x, y = H - 108, w = w, h = 58, radius = 14,
        bg_color = "#1d222b", border_width = 2, border_color = color, pad_all = 0,
    })
    b:clear_flag(lvgl.FLAG.SCROLLABLE)
    b:add_flag(lvgl.FLAG.CLICKABLE)
    b:add_flag(lvgl.FLAG.EVENT_BUBBLE)
    local l = lvgl.Label(b, { text = text, align = lvgl.ALIGN.CENTER, text_color = color, text_font = F18 })
    return { obj = b, label = l, color = color }
end
local half = (W - 40 - 10) // 2
local btnA = button(20, half, "패치", "#7ee0a1")
local btnB = button(30 + half, half, "되돌리기", "#ff9f95")

local function show(b, on) if on then b.obj:clear_flag(lvgl.FLAG.HIDDEN) else b.obj:add_flag(lvgl.FLAG.HIDDEN) end end
local function setButtons(aText, bText)
    show(btnA, aText ~= nil); show(btnB, bText ~= nil)
    if aText then btnA.label:set { text = aText } end
    if bText then btnB.label:set { text = bText } end
end

----------------------------------------------------------------- 도움 함수
local function run(cmd)
    local a, _, c = os.execute(cmd)
    return a == 0 or (a == true and (c == nil or c == 0))
end
local function slurp(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end
local function spit(path, s)
    local f = io.open(path, "wb")
    if not f then return false end
    f:write(s)
    f:close()
    return true
end
local function fsize(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local n = f:seek("end")
    f:close()
    return n
end
local function firstLine(path)
    local s = slurp(path)
    return s and s:match("^[^\r\n]*") or nil
end
-- 워치의 curl 은 옵션을 적게 씀(주소와 -o 만). 받은 내용은 부르는 쪽이 크기·모양으로 확인.
local function fetch(url, path)
    os.remove(path)
    run("curl " .. url .. " -o " .. path)
    return fsize(path) ~= nil
end
local function mkdir(path)
    if not run("test -d " .. path) then run("mkdir " .. path) end
    return run("test -d " .. path)
end
local function after(ms, fn)
    S.timer = lvgl.Timer { period = ms, repeat_count = 1, cb = function()
        S.timer = nil
        local ok, err = pcall(fn)
        if not ok then
            S.busy = false
            say("오류: " .. tostring(err))
            say("버튼을 다시 누르면 이어서 해요.")
        end
    end }
end
local function freeBytes()
    local out = TMP .. "/df.txt"
    if not run("df > " .. out) then return nil end
    for l in (slurp(out) or ""):gmatch("[^\r\n]+") do
        local bs, avail = l:match("^%s*(%d+)%s+%d+%s+%d+%s+(%d+)%s+/data%s*$")
        if bs then return tonumber(bs) * tonumber(avail) end
    end
    return nil
end

----------------------------------------------------------------- 묶음 설명서
-- info.txt → { slot, target, device, start, stop, pieces = { {name, at, len, bs} … } }
local function parseInfo(text)
    if not text or not text:match("^RW6PATCH 1\n") or not text:match("\nend\n?$") then return nil end
    local t = { pieces = {} }
    for l in text:gmatch("[^\n]+") do
        local k, rest = l:match("^(%S+)%s*(.*)$")
        if k == "slot" or k == "target" or k == "device" then t[k] = rest
        elseif k == "range" then
            local a, b = rest:match("^(%d+) (%d+)$")
            t.start, t.stop = tonumber(a), tonumber(b)
        elseif k == "pieces" then t.count = tonumber(rest)
        elseif k == "piece" then
            local n, at, len, bs, sha = rest:match("^(%w+) (%d+) (%d+) (%d+) (%x+)$")
            if not n then return nil end
            t.pieces[#t.pieces + 1] = { name = n, at = tonumber(at), len = tonumber(len), bs = tonumber(bs), sha = sha:lower() }
        end
    end
    if t.device ~= "/dev/resource" or not t.start or t.count ~= #t.pieces or t.count == 0 then return nil end
    local total = 0
    for _, p in ipairs(t.pieces) do
        if (p.bs ~= 16 and p.bs ~= 65536) or p.at % p.bs ~= 0 or p.len % p.bs ~= 0
            or p.at < t.start or p.at + p.len > t.stop then return nil end
        total = total + p.len
    end
    if total ~= t.stop - t.start or t.pieces[#t.pieces].at ~= t.start then return nil end
    t.total = total
    return t
end

----------------------------------------------------------------- 이어서 할 일
-- 한 줄씩: 묶음 이름, 칸 목록(쉼표), 끝낸 칸 수, 기기, 버전
local function saveState(done)
    return spit(STATE, table.concat({ S.item, table.concat(S.slots, ","), tostring(done), S.product, S.version }, "\n") .. "\n")
end
local function loadState()
    local s = slurp(STATE)
    if not s then return nil end
    local item, slots, done, product, version = s:match("^([^\n]+)\n([^\n]+)\n(%d+)\n([^\n]+)\n([^\n]+)\n")
    if not item then return nil end
    local list = {}
    for x in slots:gmatch("[^,]+") do list[#list + 1] = x end
    return { item = item, slots = list, done = tonumber(done), product = product, version = version }
end

----------------------------------------------------------------- 기기 확인
local function checkDevice()
    mkdir(TMP)
    run("uname -n > " .. TMP .. "/dev.txt")
    run("getprop ro.build.version > " .. TMP .. "/ver.txt")
    local dev = firstLine(TMP .. "/dev.txt") or ""
    local ver = firstLine(TMP .. "/ver.txt") or ""
    say("기기: " .. dev)
    say("버전: " .. ver)
    if not dev:find("REDMI Watch 6", 1, true) or ver == "" then
        say("이 기기는 지원하지 않아요.")
        return false
    end
    S.product, S.version = "miwear.watch.p65", ver
    S.base = REPO .. "pack/" .. S.product .. "/" .. S.version .. "/"
    return true
end

----------------------------------------------------------------- 목록
local listBox
local function closeList()
    if listBox then listBox:add_flag(lvgl.FLAG.HIDDEN) end
    box:clear_flag(lvgl.FLAG.HIDDEN)
end
local idle, chooseItem, runTest, prepare

local function openList()
    say("목록을 받는 중…")
    local path = TMP .. "/list.txt"
    if not fetch(S.base .. "list.txt", path) then
        say("목록을 못 받았어요. 폰 연결(Mi Manager)을 확인하고 다시 눌러 주세요.")
        return
    end
    local items = {}
    for l in (slurp(path) or ""):gmatch("[^\r\n]+") do
        local name, slots = l:match("^%s*([%w_%-]+)%s*([%w,]*)%s*$")
        if name and name:sub(1, 1) ~= "_" then items[#items + 1] = { name = name, slots = slots } end
    end
    if #items == 0 then
        say("목록을 못 받았어요. 폰 연결(Mi Manager)을 확인하고 다시 눌러 주세요.")
        return
    end
    box:add_flag(lvgl.FLAG.HIDDEN)
    setButtons(nil, nil)
    step("고르세요")
    if listBox then listBox:add_flag(lvgl.FLAG.HIDDEN) end
    listBox = lvgl.Object(root, { x = 20, y = 96, w = W - 40, h = H - 130, pad_all = 0, border_width = 0, bg_opa = 0 })
    listBox:add_flag(lvgl.FLAG.SCROLLABLE)
    listBox:add_flag(lvgl.FLAG.EVENT_BUBBLE)
    table.insert(items, 1, { name = "취소" })
    for i, it in ipairs(items) do
        local row = lvgl.Object(listBox, {
            x = 0, y = (i - 1) * 66, w = W - 48, h = 58, radius = 12,
            bg_color = "#1d222b", border_width = 1, border_color = i == 1 and "#5c6370" or "#8fd3ff", pad_all = 0,
        })
        row:clear_flag(lvgl.FLAG.SCROLLABLE)
        row:add_flag(lvgl.FLAG.CLICKABLE)
        row:add_flag(lvgl.FLAG.EVENT_BUBBLE)
        lvgl.Label(row, { text = it.name, align = lvgl.ALIGN.CENTER, text_color = "#dfe4ec", text_font = F18 })
        row:onevent(lvgl.EVENT.CLICKED, function()
            if S.busy then return end
            closeList()
            if i == 1 then idle() else chooseItem(it) end
        end)
    end
end

----------------------------------------------------------------- 조사용 스크립트(Test-…)
function runTest(name)
    say(name .. " 받는 중…")
    S.busy = true
    after(100, function()
        local path = "/tmp/rw6-test.lua"
        os.remove(path)
        run("curl " .. REPO .. "lua/" .. name .. ".lua -o " .. path)
        local chunk, err = loadfile(path)
        if not chunk then
            S.busy = false
            say("받지 못했거나 읽기 오류: " .. tostring(err))
            return
        end
        box:add_flag(lvgl.FLAG.HIDDEN)
        stepLabel:set { text = "" }
        setButtons(nil, nil)
        local ok, e = pcall(chunk, lvgl, root, say)
        if not ok then
            box:clear_flag(lvgl.FLAG.HIDDEN)
            say("실행 오류: " .. tostring(e))
        end
        S.busy = false
    end)
end

----------------------------------------------------------------- 받는 곳
-- 되돌리기(_restore): 설명서는 저장소 restore-info/, 조각은 폰에 올려 둔 백업. 그 밖의 묶음은 저장소 pack/.
local function restoreInfoUrl(slot) return REPO .. "restore-info/" .. S.product .. "/" .. S.version .. "/" .. slot .. "/info.txt" end
local function backupUrl(slot, name) return PHONE .. "b/" .. S.version .. "/" .. slot .. "/" .. name end
local function infoUrl()
    local slot = S.slots[S.done + 1]
    if S.item == "_restore" then return restoreInfoUrl(slot) end
    return S.base .. S.item .. "/" .. slot .. "/info.txt"
end
local function pieceUrl(name)
    local slot = S.slots[S.done + 1]
    if S.item == "_restore" then return backupUrl(slot, name) end
    return S.base .. S.item .. "/" .. slot .. "/" .. name
end
local function backupState()
    local s = firstLine(BACKUP) or ""
    if s == S.version .. " ok" then return "ok" end
    if s == S.version .. " skip" then return "skip" end
    return nil
end

----------------------------------------------------------------- 원본 백업 (처음 패치하기 전 한 번)
-- 칸마다 restore-info 설명서를 받아, 조각 자리를 장치에서 읽어 폰에 올림(curl -T). 폰은 받은 조각의 sha256 을
-- "ok <sha>" 로 돌려주고, 설명서의 해시와 같아야 다음 조각으로 감. 다르면 이미 바뀐 글꼴이라 백업을 멈춤.
function S.backupStart()
    step("원본 백업")
    say("")
    say("처음 패치하기 전에 지금 글꼴(원본)을 폰의 Mi Manager 에 백업해요.")
    say("[되돌리기] 는 이 백업으로 해요. 28MB 쯤이라 시간이 걸려요.")
    setButtons("백업 시작", "그만두기")
    S.next = function() S.bk = { si = 1, pi = 0, infos = {} }; S.backupRun() end
end

function S.backupRun()
    if not mkdir(DL) then say("임시 폴더를 만들지 못했어요.") setButtons("다시", "그만두기") S.next = S.backupRun return end
    S.busy = true
    setButtons(nil, nil)
    local tmp, ans = DL .. "/bk.bin", TMP .. "/bk.ans"
    local function fail(msg)
        os.remove(tmp)
        S.busy = false
        say(msg)
        setButtons("다시", "그만두기")
        S.next = S.backupRun
    end
    local function one()
        local slot = RESTORE_SLOTS[S.bk.si]
        if not slot then
            S.busy = false
            if not spit(BACKUP, S.version .. " ok\n") then return fail("백업 기록을 저장하지 못했어요.") end
            say("원본 백업 끝.")
            local it = S.pending
            S.pending, S.bk = nil, nil
            return chooseItem(it)
        end
        local info = S.bk.infos[slot]
        if not info then
            local path = TMP .. "/bkinfo.txt"
            info = fetch(restoreInfoUrl(slot), path) and parseInfo(slurp(path))
            if not info then return fail(slot .. " 설명서를 못 받았어요. 다시 눌러 주세요.") end
            S.bk.infos[slot] = info
        end
        local p = info.pieces[S.bk.pi + 1]
        if not p then
            S.bk.si, S.bk.pi = S.bk.si + 1, 0
            return after(50, one)
        end
        os.remove(tmp)
        run(string.format("dd if=%s of=%s bs=%d skip=%d count=%d", info.device, tmp, p.bs, p.at // p.bs, p.len // p.bs))
        if fsize(tmp) ~= p.len then return fail("원본을 읽지 못했어요. 다시 눌러 주세요.") end
        os.remove(ans)
        run("curl -T " .. tmp .. " " .. backupUrl(slot, p.name) .. " -o " .. ans)
        local got = (firstLine(ans) or ""):match("^ok (%x+)$")
        if not got then return fail("폰에 올리지 못했어요. 폰의 Mi Manager(새 판) 연결을 확인하고 [다시] 를 누르세요.") end
        if got:lower() ~= p.sha and not S.bk.again then
            S.bk.again = true             -- 옮기다 깨졌을 수도 있으니 같은 조각을 한 번 더 읽어 올려 봄
            return after(50, one)
        end
        S.bk.again = nil
        if got:lower() ~= p.sha then
            os.remove(tmp)
            S.busy = false
            say("이 워치의 " .. slot .. " 글꼴은 원래 글꼴과 달라요(이미 바뀐 것 같아요).")
            say("원본을 백업할 수 없어서, 패치하면 [되돌리기] 로 돌아갈 수 없어요.")
            setButtons("그래도 패치", "그만두기")
            S.next = function()
                if not spit(BACKUP, S.version .. " skip\n") then say("기록을 저장하지 못했어요.") end
                local it = S.pending
                S.pending, S.bk = nil, nil
                chooseItem(it)
            end
            return
        end
        os.remove(tmp)
        S.bk.pi = S.bk.pi + 1
        step("원본 백업  " .. slot .. "  " .. S.bk.pi .. "/" .. #info.pieces .. "  (" .. S.bk.si .. "/" .. #RESTORE_SLOTS .. " 칸)")
        after(50, one)
    end
    after(80, one)
end

----------------------------------------------------------------- 준비 → 받기 → 쓰기 → 확인
function chooseItem(it)
    if it.name:match("^Test") then return runTest(it.name) end
    local slots = {}
    for x in (it.slots or ""):gmatch("[^,]+") do slots[#slots + 1] = x end
    if #slots == 0 then say("이 항목은 칸 정보가 없어요.") idle() return end
    if not backupState() then
        closeList()
        S.pending = it
        return S.backupStart()
    end
    S.item, S.slots, S.done = it.name, slots, 0
    if not saveState(0) then say("진행 상태를 저장하지 못했어요.") return end
    prepare()
end

function prepare()
    local slot = S.slots[S.done + 1]
    step(S.item .. "  " .. (S.done + 1) .. "/" .. #S.slots .. "  " .. slot)
    say("")
    say(slot .. " 설명서를 받는 중…")
    local path = TMP .. "/info.txt"
    if not fetch(infoUrl(), path) then
        say("설명서를 못 받았어요. 다시 눌러 주세요.")
        setButtons("다시", "그만두기")
        S.next = prepare
        return
    end
    local info = parseInfo(slurp(path))
    if not info then
        say("설명서를 제대로 못 받았어요. 다시 눌러 주세요.")
        setButtons("다시", "그만두기")
        S.next = prepare
        return
    end
    S.info = info
    say(info.target .. "  " .. #info.pieces .. "조각 · " .. (info.total // 1024) .. " KB")
    setButtons("받기 시작", "그만두기")
    S.next = function() S.got = 0; S.download() end
end

function S.download()
    if not mkdir(DL) then say("임시 폴더를 만들지 못했어요.") setButtons("다시", "그만두기") S.next = S.download return end
    if S.got == 0 then
        local free = freeBytes()
        if not free then say("저장 공간을 확인하지 못했어요. 다시 눌러 주세요.") setButtons("다시", "그만두기") S.next = S.download return end
        if free < MIN_FREE then say("저장 공간이 부족해요. 워치페이스·녹음을 지우고 다시 해 주세요.") setButtons("다시", "그만두기") S.next = S.download return end
    end
    S.busy = true
    setButtons(nil, nil)
    local function one()
        local p = S.info.pieces[S.got + 1]
        if not p then
            S.busy = false
            say("받기 끝. 쓰기를 시작하면 끝날 때까지 그대로 두세요.")
            setButtons("쓰기 시작", "그만두기")
            S.next = S.write
            return
        end
        local dest = DL .. "/" .. p.name
        if fsize(dest) ~= p.len then
            if not fetch(pieceUrl(p.name), dest) or fsize(dest) ~= p.len then
                os.remove(dest)
                S.busy = false
                say(p.name .. " 받기 실패. 다시 누르면 이어 받아요.")
                if S.item == "_restore" then say("(원본 조각은 폰의 Mi Manager 에서 받아요. 앱이 켜져 있는지 확인하세요.)") end
                setButtons("이어 받기", "그만두기")
                S.next = S.download
                return
            end
        end
        S.got = S.got + 1
        step(S.item .. "  " .. (S.done + 1) .. "/" .. #S.slots .. "  받기 " .. S.got .. "/" .. #S.info.pieces)
        after(80, one)
    end
    after(80, one)
end

-- 쓰기 스크립트: 조각마다 dd, 성공하면 표시 한 줄. 머리 조각이 설명서 맨 끝이라 마지막에 써짐.
local function script(kind)
    local out = { "set +e" }
    local status = DL .. "/" .. kind .. ".status"
    os.remove(status)
    local rb = DL .. "/rb.tmp"
    for i, p in ipairs(S.info.pieces) do
        local f = DL .. "/" .. p.name
        if kind == "write" then
            out[#out + 1] = string.format("if dd if=%s of=%s bs=%d seek=%d count=%d conv=notrunc; then echo W%d >> %s; fi",
                f, S.info.device, p.bs, p.at // p.bs, p.len // p.bs, i, status)
        else
            out[#out + 1] = "rm " .. rb
            out[#out + 1] = string.format("dd if=%s of=%s bs=%d skip=%d count=%d", S.info.device, rb, p.bs, p.at // p.bs, p.len // p.bs)
            out[#out + 1] = string.format("if cmp %s %s; then echo V%d >> %s; fi", f, rb, i, status)
        end
    end
    if kind ~= "write" then out[#out + 1] = "rm " .. rb end
    local path = DL .. "/" .. kind .. ".sh"
    if not spit(path, table.concat(out, "\n") .. "\n") then return nil end
    return path, status
end

local function allMarked(status, letter)
    local s = slurp(status) or ""
    for i = 1, #S.info.pieces do
        if not s:find("\n" .. letter .. i .. "\n", 1, true) and not s:find("^" .. letter .. i .. "\n") then return false end
    end
    return true
end

local function clearDownloads()
    for _, p in ipairs(S.info and S.info.pieces or {}) do os.remove(DL .. "/" .. p.name) end
    for _, n in ipairs({ "write.sh", "check.sh", "write.status", "check.status", "rb.tmp" }) do os.remove(DL .. "/" .. n) end
end

function S.write()
    for _, p in ipairs(S.info.pieces) do
        if fsize(DL .. "/" .. p.name) ~= p.len then
            say("받은 조각이 모자라요. 다시 받아요.")
            S.got = 0
            return S.download()
        end
    end
    S.busy = true
    setButtons(nil, nil)
    say("쓰는 중… (화면을 끄지 마세요)")
    after(150, function()
        local sh, status = script("write")
        if not sh then error("쓰기 스크립트를 만들지 못했어요") end
        run("sh " .. sh)
        if not allMarked(status, "W") then
            S.busy = false
            say("쓰기가 끝까지 안 됐어요. 다시 눌러 주세요(같은 조각을 다시 써요).")
            setButtons("다시 쓰기", nil)
            S.next = S.write
            return
        end
        say("쓰기 끝. 확인하는 중…")
        after(150, function()
            local sh2, status2 = script("check")
            run("sh " .. sh2)
            if not allMarked(status2, "V") then
                S.busy = false
                say("확인에서 다른 곳이 있어요. 다시 써요.")
                setButtons("다시 쓰기", nil)
                S.next = S.write
                return
            end
            clearDownloads()
            S.done = S.done + 1
            if not saveState(S.done) then say("진행 상태를 저장하지 못했어요.") end
            local last = S.done >= #S.slots
            if last then os.remove(STATE) end
            say(last and "모두 끝났어요. 5초 뒤 워치를 다시 켭니다."
                or ("O " .. S.info.slot .. " 끝. 5초 뒤 워치를 다시 켭니다.\n켜지면 패처를 다시 열고 [이어서] 를 누르세요."))
            step(last and "완료" or ("다음: " .. S.slots[S.done + 1]))
            after(5000, function() run("reboot") end)
        end)
    end)
end

----------------------------------------------------------------- 처음 화면
function idle()
    S.next = nil
    closeList()
    local st = loadState()
    if st and st.product == S.product and st.version == S.version and st.done < #st.slots then
        S.item, S.slots, S.done = st.item, st.slots, st.done
        step("이어서 할 일이 있어요")
        say("")
        say((S.item == "_restore" and "되돌리기" or S.item) .. " : " .. S.done .. "/" .. #S.slots .. " 칸 끝남")
        setButtons("이어서", "그만두기")
        S.next = prepare
        return
    end
    step("")
    setButtons("패치", "되돌리기")
end

local function stopAll()
    os.remove(STATE)
    clearDownloads()
    S.item, S.info = nil, nil
    say("그만뒀어요. (이미 쓴 칸은 그대로예요.)")
    idle()
end

btnA.obj:onevent(lvgl.EVENT.CLICKED, function()
    if S.busy then return end
    if S.next then local f = S.next; S.next = nil; return f() end
    if not S.product then return end
    openList()
end)
btnB.obj:onevent(lvgl.EVENT.CLICKED, function()
    if S.busy then return end
    if S.item then return stopAll() end
    if S.pending then   -- 원본 백업 단계에서 그만두기
        S.pending, S.bk, S.next = nil, nil, nil
        os.remove(DL .. "/bk.bin")
        say("그만뒀어요. (패치는 하지 않았어요.)")
        return idle()
    end
    if not S.product then return end
    -- 되돌리기는 처음 패치할 때 폰에 만들어 둔 원본 백업으로만 함
    if backupState() ~= "ok" then
        say("되돌리기에 쓸 원본 백업이 이 워치에 기록돼 있지 않아요.")
        say("백업은 처음 패치할 때 폰(Mi Manager)에 만들어져요.")
        return
    end
    S.item, S.slots, S.done = "_restore", { "Medium", "Demibold", "Regular" }, 0
    if not saveState(0) then say("진행 상태를 저장하지 못했어요.") return end
    say("원래 글꼴로 되돌립니다.")
    prepare()
end)

say("저장소에서 글꼴 묶음을 받아 워치에 씁니다.")
say("쓰는 동안 화면을 켜 두고, 폰과 가까이 두세요.")
say("")
if checkDevice() then idle() else setButtons(nil, nil) end

-- 시험용으로 안을 들여다볼 수 있게
return S
