-- ClassHelper: Survival Hunter (Überleben, talent tree 3) - spec file (WotLK 3.3.5a).
-- Priority (SimC WotLK APL of April 2010, plus the wait windows of wowsims "sv_advanced"):
--   Kill Shot (target <= 20 %) > Explosive Shot (also under Lock and Load) > Black Arrow > Serpent Sting (only when
--   missing) > Aimed Shot or Multi-Shot > Arcane Shot (only without Explosive Shot: shared cooldown) > Steady Shot.
-- Explosive Shot is a 2 s dot (ticks at 0, 1 and 2 s); a second one before it ends replaces it and the last tick is
-- lost. Under Lock and Load (2 charges, 12 s, no cooldown) the next Explosive Shot therefore waits until my own dot
-- is gone; the gap is filled with an instant that is due (Kill Shot, Black Arrow, Serpent Sting, Aimed Shot), else
-- the Explosive Shot button shows "prep". Steady Shot is not started when it would push a coming Explosive Shot back
-- by more than 0.5 s. Off the GCD: Rapid Fire and Kill Command glow next to the recommendation.
-- AoE (toggle, /ch aoe an|aus): Multi-Shot before Black Arrow, Volley instead of Steady Shot.
-- Contract: "Spec interface" in Classes\Hunter.lua, helpers in Classes\HunterCommon.lua. Names via GetSpellInfo.
local M = select(2, ...).M
if not M or not M.HunSpec then return end
local L, E, LF = M.L, M.L_EN, M.LF
local SN = M.SN

-- Spell IDs (max ranks checked against db.rising-gods.de; lower ranks from the Trinity spell_ranks table)
M.HUN_ID.sv_es = 60053      -- Explosive Shot rank 4 (dot aura has the same ID; damage in the combat log as 53352)
M.HUN_ID.sv_ba = 63672      -- Black Arrow rank 6 (shares the cooldown with the traps)
M.HUN_ID.sv_lnl = 56453     -- Lock and Load (buff: 2 charges, 12 s)
M.HUN_RANKS.sv_es = { 60053, 60052, 60051, 53301 }
M.HUN_RANKS.sv_ba = { 63672, 63671, 63670, 63669, 63668, 3674 }
if M.HunRanksChanged then M.HunRanksChanged() end

M.HUN_SV_DOT = 2.0            -- Explosive Shot dot length (s)
M.HUN_SV_GCD = 1.5            -- hunter GCD (haste does not shorten it)
M.HUN_SV_KS_WAIT = 0.25       -- wait for Kill Shot / Black Arrow / Aimed Shot when ready within this many seconds
M.HUN_SV_MULTI_WAIT = 0.2
M.HUN_SV_STEADY_GUARD = 0.5   -- Steady Shot may push Explosive Shot back by at most this much
M.HUN_SV_GAP_SLACK = 0.3      -- in the Lock and Load gap a cast may end at most this long after the dot ended
M.HUN_SV_MIN_TTD = 6          -- Black Arrow / Serpent Sting only on targets that live longer (s)
M.HUN_SV_LNL_GUARD = 0.3      -- Lock and Load ends before the dot: shoot anyway (a lost charge is worse)

local DEF = M.DEFAULTS.profile
DEF.hunSvBuild = "auto"       -- "auto" (Aimed Shot when talented, else Multi-Shot), "aimed", "multi", "none"
DEF.hunSvEsWait = 0.5         -- Explosive Shot ready within this many seconds: wait instead of another GCD shot
DEF.hunSvAntiClip = true      -- no Explosive Shot while my own Explosive Shot dot is still ticking
DEF.hunSvAoe = false          -- AoE: Multi-Shot before Black Arrow, Volley as filler

-- Texts (German keys, English in L_EN)
E["Sichern und Laden: %d Ladungen, %.0f s"] = "Lock and Load: %d charges, %.0f s"
E["%s gleich bereit (%.1f s)"] = "%s ready soon (%.1f s)"
E["DoT läuft noch %.1f s: erst %s"] = "Dot still ticking %.1f s: %s first"
E["DoT läuft noch %.1f s: kurz warten"] = "Dot still ticking %.1f s: wait a moment"
E["Warten auf %s (%.1f s)"] = "Waiting for %s (%.1f s)"
E["Beim Laufen: nur Sofortschüsse"] = "While moving: instant shots only"
E["Überleben: AoE an"] = "Survival: AoE on"
E["Überleben: AoE aus"] = "Survival: AoE off"
E["/ch aoe an|aus - Überleben: AoE (Mehrfachschuss vor Schwarzer Pfeil, Salve als Füller)"] = "/ch aoe on|off - Survival: AoE (Multi-Shot before Black Arrow, Volley as filler)"
E["Gezielter oder Mehrfachschuss"] = "Aimed Shot or Multi-Shot"
E["Automatisch: Gezielter Schuss, wenn geskillt, sonst Mehrfachschuss"] = "Automatic: Aimed Shot when talented, else Multi-Shot"
E["Gezielter Schuss"] = "Aimed Shot"
E["Mehrfachschuss"] = "Multi-Shot"
E["Keiner"] = "None"
E["Geteilter Cooldown von 10 s. Mehrfachschuss hat 0,5 s Zauberzeit und geht nur im Stehen."] = "Shared 10 s cooldown. Multi-Shot has a 0.5 s cast and works only while standing."
E["Explosivschuss: warten, wenn bereit in (s)"] = "Explosive Shot: wait when ready within (s)"
E["Ist Explosivschuss in höchstens so vielen Sekunden bereit, wird kein anderer Schuss empfohlen (0 = nie warten)."] = "When Explosive Shot is ready within this many seconds, no other shot is recommended (0 = never wait)."
E["Kein DoT-Clipping"] = "No dot clipping"
E["Unter Sichern und Laden den nächsten Explosivschuss erst, wenn der eigene DoT ausgelaufen ist (die Lücke füllt ein fälliger Sofortschuss)."] = "Under Lock and Load the next Explosive Shot only after the own dot has ended (a due instant shot fills the gap)."
E["AoE (Mehrfachschuss, Salve)"] = "AoE (Multi-Shot, Volley)"
E["Mehrere Gegner: Mehrfachschuss vor Schwarzer Pfeil, Salve statt Zuverlässiger Schuss. Auch /ch aoe an|aus."] = "Several enemies: Multi-Shot before Black Arrow, Volley instead of Steady Shot. Also /ch aoe on|off."
E["Explosivschuss: Cooldown %.1f s, eigener DoT %.1f s"] = "Explosive Shot: cooldown %.1f s, own dot %.1f s"
E["Sichern und Laden: aus"] = "Lock and Load: off"
E["AoE: %s"] = "AoE: %s"

-- -----------------------------------------------------------------------------------------------
-- State
-- -----------------------------------------------------------------------------------------------
-- Lock and Load on me: up, remain, charges (0 = the client shows no count).
local function LockAndLoad(now)
    local name = SN(M.HUN_ID.sv_lnl)
    for i = 1, 40 do
        local n, _, _, count, _, _, expires, _, _, _, id = UnitBuff("player", i)
        if not n then break end
        if id == M.HUN_ID.sv_lnl or (name and n == name) then
            return true, (expires and expires > 0) and math.max(expires - now, 0) or 999, count or 0
        end
    end
    return false, 0, 0
end

-- Cast time of Steady Shot in s (highest known rank, haste included); 2.0 when unknown.
local function SteadyCast()
    for _, id in ipairs(M.HunRanks("steady")) do
        if M.KnowsSpell(id) then
            local ms = select(7, GetSpellInfo(id))
            if ms and ms > 0 then return ms / 1000 end
            break
        end
    end
    return 2.0
end

local function State(S, now)
    S.svEs = M.HunKnows("sv_es")
    S.svEsCd = S.svEs and M.HunCD("sv_es", now, true) or 999
    S.svEsUsable = S.svEs and M.HunUsable("sv_es")
    S.svDot = M.HunMyDebuff("sv_es", now)
    local esName = M.HunName("sv_es")
    S.svSinceEs = esName and (now - (M.lastCastAt[esName] or -100)) or 999
    S.svLnl, S.svLnlRemain, S.svLnlStacks = LockAndLoad(now)
    S.svBa = M.HunKnows("sv_ba")
    S.svBaCd = S.svBa and M.HunCD("sv_ba", now) or 999
    S.svSerpent = M.HunMyDebuff("serpent", now)
    S.svSteadyCast = SteadyCast()
    S.svLead = math.max(S.gcd or 0, S.castLeft or 0)
    S.svAoe = M.cfg and M.cfg.hunSvAoe and true or false
end

-- -----------------------------------------------------------------------------------------------
-- Recommendation
-- -----------------------------------------------------------------------------------------------
-- seconds until the spell is ready, counted from the end of the GCD/cast (nil = not available)
local function In(S, spell, noLock)
    if not M.HunKnows(spell) or not M.HunUsable(spell) then return nil end
    local cd = M.HunCD(spell, S.now, noLock)
    if cd >= 999 then return nil end
    return math.max(cd - S.svLead, 0)
end

-- Explosive Shot: seconds until allowed (cooldown and own dot) and whether only the dot blocks it.
function M.HunSvEsTiming(S)
    if not S.svEs or not S.svEsUsable or S.svEsCd >= 999 then return nil, false end
    local cdIn = math.max(S.svEsCd - S.svLead, 0)
    local block = 0
    if not M.cfg or M.cfg.hunSvAntiClip ~= false then
        local dot = S.svDot
        if dot <= 0 and S.svSinceEs < M.HUN_SV_DOT then dot = M.HUN_SV_DOT - S.svSinceEs end -- aura not shown yet
        block = math.max(dot - S.svLead, 0)
        if block > 0 and S.svLnl and S.svLnlRemain - S.svLead <= math.max(block, cdIn) + M.HUN_SV_LNL_GUARD then block = 0 end
    end
    return math.max(cdIn, block), block > cdIn
end

local function Build(S)
    local b = M.cfg and M.cfg.hunSvBuild or "auto"
    if S.svAoe and M.HunKnows("multi") then return "multi" end
    if b == "aimed" or b == "multi" then return b end
    if b == "none" then return nil end
    return M.HunKnows("aimed") and "aimed" or "multi"
end

-- "ready in a moment": the button turns blue (prep) with the time left in the note
local function Soon(key, left, side)
    return key, false, string.format(L("%s gleich bereit (%.1f s)"), M.HunName(key) or "?", left), true, side
end

local function Side(S)
    local side = {}
    if M.HunReady(S, "rf") and not S.rfUp then side[#side + 1] = { "rf", "glow" } end
    if S.pet and M.HunReady(S, "kc") then side[#side + 1] = { "kc", "glow" } end
    return side
end

local function Reco(S, now)
    if not S.targetOK or not S.inRange or S.tooClose then return nil end
    local side = Side(S)
    local long = not S.ttd or S.ttd >= M.HUN_SV_MIN_TTD
    local esWait = M.cfg and M.cfg.hunSvEsWait or 0.5

    -- 1. Kill Shot
    if S.targetHpPct <= 20 then
        local ks = In(S, "kill")
        if ks and ks <= 0 then return "kill", true, nil, nil, side end
        if ks and ks <= M.HUN_SV_KS_WAIT then return Soon("kill", ks, side) end
    end

    -- 2. Explosive Shot (Lock and Load or cooldown), never clip the own dot
    local esIn, gap = M.HunSvEsTiming(S)
    local lnlNote = S.svLnl and string.format(L("Sichern und Laden: %d Ladungen, %.0f s"), S.svLnlStacks, S.svLnlRemain) or nil
    if esIn and esIn <= 0 then return "sv_es", S.svLnl, lnlNote, nil, side end
    if esIn and not gap and esIn <= esWait then return Soon("sv_es", esIn, side) end
    local function gapNote(key)
        if not gap then return lnlNote end
        if key then return string.format(L("DoT läuft noch %.1f s: erst %s"), esIn, M.HunName(key) or "?") end
        return string.format(L("DoT läuft noch %.1f s: kurz warten"), esIn)
    end
    local function withEs(t) if gap then t[#t + 1] = { "sv_es", "prep" } end return t end

    -- AoE: Multi-Shot before Black Arrow
    if S.svAoe and not S.moving then
        local m = In(S, "multi")
        if m and m <= 0 then return "multi", false, gapNote("multi"), nil, withEs(side) end
        if m and m <= M.HUN_SV_MULTI_WAIT then return Soon("multi", m, side) end
    end

    -- 3. Black Arrow
    if long then
        local ba = In(S, "sv_ba")
        if ba and ba <= 0 then return "sv_ba", false, gapNote("sv_ba"), nil, withEs(side) end
        if ba and ba <= M.HUN_SV_KS_WAIT then return Soon("sv_ba", ba, side) end
    end

    -- 4. Serpent Sting, only when none of mine is on the target
    if long and S.svSerpent <= S.svLead and M.HunKnows("serpent") and M.HunUsable("serpent") then
        return "serpent", false, gapNote("serpent"), nil, withEs(side)
    end

    -- 5. Aimed Shot or Multi-Shot
    local shot = Build(S)
    if shot == "aimed" or (shot == "multi" and not S.moving) then
        local a = In(S, shot)
        local wait = shot == "aimed" and M.HUN_SV_KS_WAIT or M.HUN_SV_MULTI_WAIT
        if a and a <= 0 then return shot, false, gapNote(shot), nil, withEs(side) end
        if a and a <= wait then return Soon(shot, a, side) end
    end

    -- 6. Arcane Shot only without Explosive Shot (shared cooldown)
    if not S.svEs then
        local ar = In(S, "arcane")
        if ar and ar <= 0 then return "arcane", S.svLnl, lnlNote, nil, side end
    end

    if S.moving then
        if gap then return "sv_es", false, gapNote(nil), true, side end
        return nil, false, L("Beim Laufen: nur Sofortschüsse"), nil, side
    end

    -- 7. Filler: Volley (AoE) or Steady Shot, not when it pushes Explosive Shot back too far
    local busy = math.max(M.HUN_SV_GCD, S.svSteadyCast)
    local fits = not esIn or (gap and busy <= esIn + M.HUN_SV_GAP_SLACK) or (not gap and esIn >= busy - M.HUN_SV_STEADY_GUARD)
    if S.svAoe and not gap and M.HunKnows("volley") and M.HunUsable("volley") then return "volley", false, nil, nil, side end
    if M.HunKnows("steady") and M.HunUsable("steady") then
        if fits then return "steady", false, gapNote("steady"), nil, withEs(side) end
        if gap then return "sv_es", false, gapNote(nil), true, side end
        return "sv_es", false, string.format(L("Warten auf %s (%.1f s)"), M.HunName("sv_es") or "?", esIn), true, side
    end
    if gap then return "sv_es", false, gapNote(nil), true, side end
    return nil, false, nil, nil, side
end

-- -----------------------------------------------------------------------------------------------
-- Options, slash command, info and status lines
-- -----------------------------------------------------------------------------------------------
local args = M.CLASS_OPTIONS.hunter_sv and M.CLASS_OPTIONS.hunter_sv.args
if args then
    args.hunSvBuild = { type = "select", order = 1, name = LF("Gezielter oder Mehrfachschuss"),
        desc = LF("Geteilter Cooldown von 10 s. Mehrfachschuss hat 0,5 s Zauberzeit und geht nur im Stehen."),
        values = function()
            return { auto = L("Automatisch: Gezielter Schuss, wenn geskillt, sonst Mehrfachschuss"), aimed = L("Gezielter Schuss"),
                multi = L("Mehrfachschuss"), none = L("Keiner") }
        end }
    args.hunSvEsWait = { type = "range", order = 2, min = 0, max = 1.5, step = 0.05, name = LF("Explosivschuss: warten, wenn bereit in (s)"),
        desc = LF("Ist Explosivschuss in höchstens so vielen Sekunden bereit, wird kein anderer Schuss empfohlen (0 = nie warten).") }
    args.hunSvAntiClip = { type = "toggle", order = 3, name = LF("Kein DoT-Clipping"),
        desc = LF("Unter Sichern und Laden den nächsten Explosivschuss erst, wenn der eigene DoT ausgelaufen ist (die Lücke füllt ein fälliger Sofortschuss).") }
    args.hunSvAoe = { type = "toggle", order = 4, name = LF("AoE (Mehrfachschuss, Salve)"),
        desc = LF("Mehrere Gegner: Mehrfachschuss vor Schwarzer Pfeil, Salve statt Zuverlässiger Schuss. Auch /ch aoe an|aus.") }
end

local ON = { an = true, on = true, ein = true, ["1"] = true }
local OFF = { aus = true, off = true, ["0"] = true }
local function Slash(cmd, arg)
    if cmd ~= "aoe" or M.activeRota ~= "sv" then return false end
    if ON[arg or ""] then M.cfg.hunSvAoe = true
    elseif OFF[arg or ""] then M.cfg.hunSvAoe = false
    else M.cfg.hunSvAoe = not M.cfg.hunSvAoe end
    print(M.cfg.hunSvAoe and L("Überleben: AoE an") or L("Überleben: AoE aus"))
    return true
end

local function SlashHelp() print(L("/ch aoe an|aus - Überleben: AoE (Mehrfachschuss vor Schwarzer Pfeil, Salve als Füller)")) end

local function Info(S)
    local t = {}
    if S.svLnl then t[#t + 1] = "|cff33ff33LnL " .. (S.svLnlStacks > 0 and S.svLnlStacks or "?") .. "|r" end
    if S.svAoe then t[#t + 1] = "AoE" end
    return table.concat(t, " ")
end

local function Debug(S)
    return string.format("sv es=%s cd=%.1f dot=%.1f since=%.1f lnl=%s/%d/%.1f ba=%.1f serp=%.1f steady=%.2f lead=%.2f aoe=%s",
        tostring(S.svEs), math.min(S.svEsCd or 0, 99), S.svDot or 0, math.min(S.svSinceEs or 0, 99), tostring(S.svLnl), S.svLnlStacks or 0,
        S.svLnlRemain or 0, math.min(S.svBaCd or 0, 99), S.svSerpent or 0, S.svSteadyCast or 0, S.svLead or 0, tostring(S.svAoe))
end

local function Status(S)
    return {
        string.format(L("Explosivschuss: Cooldown %.1f s, eigener DoT %.1f s"), math.min(S.svEsCd or 0, 999), S.svDot or 0),
        S.svLnl and string.format(L("Sichern und Laden: %d Ladungen, %.0f s"), S.svLnlStacks, S.svLnlRemain) or L("Sichern und Laden: aus"),
        string.format(L("AoE: %s"), S.svAoe and L("an") or L("aus")),
    }
end

local spec = {
    key = "sv",
    buttons = {
        { "sv_es", "ES", M.HUN_ID.sv_es, "[@target,harm,nodead]" },
        { "sv_ba", "BA", M.HUN_ID.sv_ba, "[@target,harm,nodead]" },
    },
    set = { "auto", "mark", "kill", "sv_es", "sv_ba", "serpent", "aimed", "multi", "steady", "arcane", "volley", "kc", "rf", "md", "fd" },
    State = State,
    Reco = Reco,
    Slash = Slash,
    SlashHelp = SlashHelp,
    Info = Info,
    Debug = Debug,
    Status = Status,
}
M.HunSpec.sv = spec
