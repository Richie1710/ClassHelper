-- ClassHelper: Druid cat (Feral Combat, Cat Form, melee damage) recommendation, single target and AoE.
--
-- Contract (called by M.Dru.Update every 0.1 s while the cat bar is shown):
--   M.DruCatReco(S) -> key, urgent, note, prep
--     S    = M.DruCatState(now): now, rota, inCat, inCombat, targetOK, energy, cp (combo points on the target),
--            ttd (target time to die, nil = unknown), cc (Clearcasting), berserk, tfUp, srUp / srRemain,
--            ripUp / ripRemain and rakeUp / rakeRemain (own bleeds only), mangleUp / mangleRemain (Mangle Bear/Cat
--            or Trauma, any source), ffUp (Faerie Fire, any source), behind (Shred possible), casting, aoe, enemies
--     key  = a button key of M.ROTA_SETS.cat (c_ff, c_tf, c_berserk, c_sr, c_rip, c_fb, c_mangle, c_rake, c_shred,
--            c_swipe, c_maim) or nil (no glow, one-button idle)
--     prep = the spell is the right one but the energy is still missing: blue (pooling)
--   M.DruCatCombatLog(...) gets every combat log event (3.3.5 layout) while the cat bar is active.
--
-- Priority (SimulationCraft 3.3.3 default Feral cat list, commit 29592e4c88, druid_t::init_actions; the
-- guides of the time where SimC is silent):
--   0. Maim on a casting target (SimC: /maim, which only runs while the target casts; option, off by default)
--   1. Faerie Fire (Feral) while the armor debuff is missing (SimC: debuff_only=1; any source counts)
--   2. Tiger's Fury at energy <= 30 and not in Berserk (SimC; the server refuses it in Berserk anyway; off the GCD)
--   3. Berserk at energy >= 80 without the Tiger's Fury buff (SimC: 80-90; the upper limit is left out because
--      the energy can jump past it in 20-point server ticks; option)
--   4. Savage Roar with >= 1 combo point when it runs out within 1 s or is missing
--   5. Rip with 5 combo points when my Rip is not on the target and the target lives >= 6 s (never clipped)
--   6. Savage Roar early (SR/Rip desync): >= 3 combo points, target lives >= 9 s, Roar <= 8 s and Rip ends no
--      more than 3 s before Roar (rip - roar >= -3)
--   7. Ferocious Bite at the end: 5 combo points and the target dies within 6 s, or 4 and within 1 s
--   8. Ferocious Bite with 5 combo points while Rip has >= 8 s and Roar >= 11 s left
--   9. Mangle (Cat) while no Mangle / Trauma debuff (any source, 60 s since 3.3.3) or it ends within 1 s
--  10. Rake when my Rake is not on the target and the target lives >= 9 s (never clipped)
--  11. Shred (energy pooling): (combo points <= 4 or Rip >= 0.8 s) and Rake >= 0.4 s and (energy >= 80 or
--      Clearcasting or Rip <= 2 s or Berserk or Tiger's Fury ready within 3 s)
--  12. Shred when the target dies within 9 s; Shred with 0 combo points while Roar has <= 2 s
--  13. Faerie Fire (Feral) as a filler while the energy is short (guides: Warcraft Tavern / wowsims; not in SimC
--      3.3): no Clearcasting, no Berserk, energy < 87 and the spell wanted next (its cost, or the 80 energy Shred
--      pools for) is more than one second of regeneration away
--  14. Nothing to do: pool energy, the next spell is shown blue with the energy it needs
-- Shred needs the caster behind the target. The addon can't see the facing: Shred counts as possible unless
-- the target attacks me (it faces me, option) or the client said "You must be behind your target" within the
-- last 2 s (UI_ERROR_MESSAGE, SPELL_FAILED_NOT_BEHIND). Then Mangle (Cat) is the builder instead.
-- AoE (option, or automatically with 3 or more hostile units I hit or that hit me within 4 s): Maim, the
-- missing Faerie Fire debuff, Tiger's Fury,
-- Berserk, Savage Roar with >= 1 combo point (it boosts Swipe too), one builder when Roar is about to end
-- without combo points, then Swipe (Cat). Rip is skipped (the combo points go into Roar).
-- Unknown time to die (too few samples, a training dummy) counts as a long fight.
local M = select(2, ...).M
if not M then return end
local L, E, LF = M.L, M.L_EN, M.LF
local ID = M.DRU_ID
local D = M.Dru
local SN = M.DruSN
local DEF = M.DEFAULTS.profile
local Name, CD, Find = M.DruName, M.DruCD, M.DruFind

-- -----------------------------------------------------------------------------------------------
-- Constants
-- -----------------------------------------------------------------------------------------------
M.DRU_CAT_TF_ENERGY = 30           -- SimC: Tiger's Fury at this energy or less (default of the setting)
M.DRU_CAT_BERSERK_ENERGY = 80      -- SimC: Berserk from 80 energy
M.DRU_CAT_SR_REFRESH = 1           -- Savage Roar left: renew with any combo points
M.DRU_CAT_RIP_TTD = 6              -- Rip only when the target lives this long
M.DRU_CAT_SR_EARLY = 8             -- early Roar: Roar left at most this long ...
M.DRU_CAT_SR_EARLY_TTD = 9         -- ... the target lives this long ...
M.DRU_CAT_SR_EARLY_CP = 3          -- ... with this many combo points ...
M.DRU_CAT_SR_RIP_GAP = -3          -- ... and Rip left - Roar left >= this
M.DRU_CAT_FB_RIP, M.DRU_CAT_FB_SR = 8, 11 -- Bite only while Rip / Roar have this much left
M.DRU_CAT_FB_TTD5, M.DRU_CAT_FB_TTD4 = 6, 1 -- Bite at the end of the fight: 5 CP within 6 s, 4 CP within 1 s
M.DRU_CAT_MANGLE_REFRESH = 1       -- Mangle debuff left: renew
M.DRU_CAT_RAKE_TTD = 9             -- Rake only when the target lives this long
M.DRU_CAT_SHRED_ENERGY = 80        -- pooling: Shred from this energy without a reason to spend earlier
M.DRU_CAT_SHRED_RIP = 0.8          -- Shred at 5 CP only while Rip has this much left
M.DRU_CAT_SHRED_RAKE = 0.4         -- Shred only while Rake has this much left (else Rake first)
M.DRU_CAT_SHRED_RIPLOW = 2         -- Shred while Rip ends within 2 s (build the combo points for it)
M.DRU_CAT_SHRED_TF = 3             -- Shred while Tiger's Fury is ready within 3 s (spend before its energy)
M.DRU_CAT_SHRED_TTD = 9            -- Shred freely when the target dies within 9 s
M.DRU_CAT_SHRED_SR = 2             -- Shred with 0 CP while Roar ends within 2 s
M.DRU_CAT_FF_ENERGY = 87           -- Faerie Fire filler only below this energy (wowsims)
M.DRU_CAT_REGEN = 10               -- energy per second (base regeneration, haste doesn't change it in 3.3.5)
M.DRU_CAT_BEHIND_LOCK = 2          -- after "You must be behind your target": Mangle instead of Shred this long
M.DRU_CAT_TRACK_WINDOW = 4         -- a hostile unit counts for AoE this long after the last hit
M.DRU_HOSTILE = M.DRU_HOSTILE or 0x40
-- Energy with the usual talents (Ferocity 5/5, Shredding Attacks 2/2, Improved Mangle 3/3; research of
-- 2026-11-18, db.rising-gods.de base costs). Only for the "energy needed" text and the Faerie Fire filler; whether
-- a spell is affordable right now comes from IsUsableSpell. Berserk halves the costs, Clearcasting makes them 0.
M.DRU_CAT_COST = { shred = 42, mcat = 34, rake = 35, rip = 30, fb = 35, sr = 25, cswipe = 45, maim = 35 }
M.DRU_CAT_BUFF = {
    cc = { 16870 },                                          -- Clearcasting (Omen of Clarity)
    berserk = { 50334 },
    tf = { 50213, 50212, 9846, 9845, 6793, 5217 },           -- Tiger's Fury, every rank
    sr = { 52610 },                                          -- Savage Roar (the visible buff; 62071 is the hidden one)
}
M.DRU_CAT_DEBUFF = {
    mangle = M.DRU_DEBUFF and M.DRU_DEBUFF.mangle or { 48564, 48566, 46857, 46856 }, -- Mangle (Bear/Cat), Trauma
    ff = { 16857, 770 },
    rip = M.DRU_RANKS.rip,
    rake = M.DRU_RANKS.rake,
}

-- Settings (profile)
DEF.druCatAoeMode = "auto"         -- "auto" (druCatAoeCount hostile units), "on", "off"
DEF.druCatAoeCount = 3
DEF.druCatTFEnergy = 30            -- Tiger's Fury at this energy or less
DEF.druCatBerserk = true           -- Berserk as a hint
DEF.druCatFFFiller = true          -- Faerie Fire (Feral) while the energy is short
DEF.druCatFrontCheck = true        -- the target attacks me: Mangle instead of Shred
DEF.druCatMaim = false             -- Maim on a casting target (interrupt)

-- Button set of the cat bar (keys of M.buttons, in bar order). Keys start with "c_": the bear bar owns "ff",
-- "mangle", "berserk" and "swipe".
M.DRU_CAT_BUTTONS = {
    { "c_ff", "FF", "ff", "[@target,harm,nodead]" },
    { "c_tf", "TF", "tf" },
    { "c_berserk", "Bers", "berserk" },
    { "c_sr", "SR", "sr" },
    { "c_rip", "Rip", "rip", "[@target,harm,nodead]" },
    { "c_fb", "FB", "fb", "[@target,harm,nodead]" },
    { "c_mangle", "Mangle", "mcat", "[@target,harm,nodead]" },
    { "c_rake", "Rake", "rake", "[@target,harm,nodead]" },
    { "c_shred", "Shred", "shred", "[@target,harm,nodead]" },
    { "c_swipe", "Swipe", "cswipe" },
    { "c_maim", "Maim", "maim", "[@target,harm,nodead]" },
}
M.ROTA_SETS.cat = {}
for i, d in ipairs(M.DRU_CAT_BUTTONS) do M.ROTA_SETS.cat[i] = d[1] end
local KEY = {}
for _, d in ipairs(M.DRU_CAT_BUTTONS) do KEY[d[3]] = d[1] end

-- -----------------------------------------------------------------------------------------------
-- Texts
-- -----------------------------------------------------------------------------------------------
E["Katze: Rotation"] = "Cat: rotation"
E["Energie"] = "Energy"
E["KP"] = "CP"
E["Automatisch: AoE, wenn mindestens so viele Gegner in den letzten 4 s von dir getroffen wurden oder dich getroffen haben (Prankenhieb statt Zerfetzen, Brüllen mit wenigen Punkten)."] =
    "Automatic: AoE when at least this many enemies were hit by you or hit you within the last 4 s (Swipe instead of Rip, Roar with few points)."
E["%s bei Energie bis"] = "%s at energy up to"
E["Feenfeuer (Tiergestalt) bei Energiemangel"] = "Faerie Fire (Feral) while the energy is short"
E["Ziel greift dich an: Zerfleischen statt Schreddern"] = "Target attacks you: Mangle instead of Shred"
E["Schreddern geht nur hinter dem Ziel. Greift das Ziel dich an, steht es dir zugewandt: dann Zerfleischen als Aufbau. Unabhängig davon sperrt die Fehlermeldung \"nicht hinter dem Ziel\" Schreddern für 2 s."] =
    "Shred only works from behind. When the target attacks you it faces you: then Mangle builds the points. The \"must be behind\" error blocks Shred for 2 s either way."
E["Verstümmeln auf wirkendes Ziel (Unterbrechung)"] = "Maim on a casting target (interrupt)"
E["Gebrüll fehlt: %s (%d KP)"] = "Roar missing: %s (%d CP)"
E["Gebrüll läuft aus (%.1fs): %s"] = "Roar ending (%.1fs): %s"
E["5 KP, Blutung fehlt: %s"] = "5 CP, bleed missing: %s"
E["Gebrüll früh erneuern (%.0fs, Blutung %.0fs): %s"] = "Renew Roar early (%.0fs, bleed %.0fs): %s"
E["Ziel stirbt gleich: %s"] = "Target about to die: %s"
E["5 KP, Blutung %.0fs, Gebrüll %.0fs: %s"] = "5 CP, bleed %.0fs, Roar %.0fs: %s"
E["Energie %d: %s"] = "Energy %d: %s"
E["Freizaubern: %s"] = "Clearcasting: %s"
E["Aufbau: %s"] = "Builder: %s"
E["Nicht hinter dem Ziel: %s statt %s"] = "Not behind the target: %s instead of %s"
E["Energie sammeln: %s (%d/%d)"] = "Pool energy: %s (%d/%d)"
E["Energiemangel: %s, danach %s"] = "Energy short: %s, then %s"
E["AoE: %s"] = "AoE: %s"
E["Unterbrechen: %s"] = "Interrupt: %s"
E["Debuff fehlt: %s"] = "Debuff missing: %s"
E["Cooldown bereit: %s"] = "Cooldown ready: %s"
E["Pull: %s"] = "Pull: %s"
E["Katze-Hinweise: AoE %s (%d Gegner)   %s bis Energie %d   Berserker %s   Feenfeuer-Füller %s   Frontprüfung %s   Verstümmeln %s"] =
    "Cat hints: AoE %s (%d enemies)   %s up to energy %d   Berserk %s   Faerie Fire filler %s   front check %s   Maim %s"
E["/ch katze - Status der Katzenrota"] = "/ch cat - status of the cat rotation"
E["/ch aoe auto|an|aus - AoE-Modus (Bär oder Katze, je nach Leiste)"] = "/ch aoe auto|on|off - AoE mode (bear or cat, by the bar)"

-- -----------------------------------------------------------------------------------------------
-- Combat log: hostile units I hit or that hit me (AoE count), Shred "not behind" from the error frame
-- -----------------------------------------------------------------------------------------------
M.druCat = { units = {} }
function M.DruCatReset()
    local T = M.druCat
    T.units = {}
end

local function Flag(flags, bit) return flags ~= nil and math.floor(flags / bit) % 2 == 1 end
local HIT = { SWING_DAMAGE = true, SWING_MISSED = true, SPELL_DAMAGE = true, SPELL_MISSED = true, RANGE_DAMAGE = true,
    RANGE_MISSED = true, SPELL_PERIODIC_DAMAGE = true }

-- 3.3.5: timestamp, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, ...
function M.DruCatCombatLog(_, event, srcGUID, _, srcFlags, dstGUID, _, dstFlags)
    if type(event) ~= "string" then return end
    local T = M.druCat
    if event == "UNIT_DIED" then
        if dstGUID then T.units[dstGUID] = nil end
        return
    end
    if not HIT[event] then return end
    local me = UnitGUID("player")
    if srcGUID == me and dstGUID and dstGUID ~= me and Flag(dstFlags, M.DRU_HOSTILE) then
        T.units[dstGUID] = GetTime()
    elseif dstGUID == me and srcGUID and Flag(srcFlags, M.DRU_HOSTILE) and event ~= "SPELL_PERIODIC_DAMAGE" then
        T.units[srcGUID] = GetTime()
    end
end

-- Hostile units within the window (pruned as it counts).
function M.DruCatEnemies(now)
    local n = 0
    for guid, at in pairs(M.druCat.units) do
        if now - at <= M.DRU_CAT_TRACK_WINDOW then n = n + 1 else M.druCat.units[guid] = nil end
    end
    return n
end

function M.DruCatAoeOn(now)
    local mode = M.cfg.druCatAoeMode
    local n = M.DruCatEnemies(now)
    if mode == "on" then return true, n end
    if mode == "off" then return false, n end
    return n >= (tonumber(M.cfg.druCatAoeCount) or 3), n
end

-- "You must be behind your target." (global string, client language): Shred is blocked for a moment.
function M.DruCatUiError(msg)
    local behind = SPELL_FAILED_NOT_BEHIND
    if msg and behind and msg == behind then M.druCat.notBehindAt = GetTime() end
end

-- -----------------------------------------------------------------------------------------------
-- State
-- -----------------------------------------------------------------------------------------------
function M.DruCatState(now)
    now = now or GetTime()
    local cfg = M.cfg
    local S = { now = now, rota = M.activeRota, inCat = D.InCat() }
    S.inCombat = UnitAffectingCombat("player") and true or false
    S.targetOK = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target") and true or false
    S.energy = UnitPower("player", 3) or 0
    S.cp = S.targetOK and GetComboPoints and (GetComboPoints("player", "target") or 0) or 0
    S.ttd = M.TargetTTD and M.TargetTTD(now, S.targetOK) or nil
    local sc = M.DruScan(now)
    local B = M.DRU_CAT_BUFF
    S.cc = Find(B.cc, sc.p) ~= nil
    S.berserk = Find(B.berserk, sc.p) ~= nil
    S.tfUp = Find(B.tf, sc.p) ~= nil
    local sr = Find(B.sr, sc.p)
    S.srUp, S.srRemain = sr ~= nil, sr and sr.remain or 0
    if S.targetOK then
        local DB = M.DRU_CAT_DEBUFF
        local m = Find(DB.mangle, sc.t)
        S.mangleUp, S.mangleRemain = m ~= nil, m and m.remain or 0
        S.ffUp = Find(DB.ff, sc.t) ~= nil
        local rip, rake = Find(DB.rip, sc.t, true), Find(DB.rake, sc.t, true)
        S.ripUp, S.ripRemain = rip ~= nil, rip and rip.remain or 0
        S.rakeUp, S.rakeRemain = rake ~= nil, rake and rake.remain or 0
        local name, _, _, _, _, _, _, _, notInterruptible = UnitCastingInfo("target")
        S.casting = name ~= nil and not notInterruptible
    else
        S.mangleUp, S.mangleRemain, S.ffUp, S.ripUp, S.ripRemain, S.rakeUp, S.rakeRemain = false, 0, false, false, 0, false, 0
        S.casting = false
    end
    -- Shred possible: not right after the "not behind" error, and (option) the target doesn't attack me
    local errAt = M.druCat.notBehindAt
    S.behindErr = errAt ~= nil and now - errAt < M.DRU_CAT_BEHIND_LOCK
    S.facesMe = S.targetOK and cfg.druCatFrontCheck and UnitExists("targettarget") and UnitIsUnit("targettarget", "player") and true or false
    S.behind = not S.behindErr and not S.facesMe
    S.aoe, S.enemies = M.DruCatAoeOn(now)
    return S
end

-- -----------------------------------------------------------------------------------------------
-- Readiness: known, cooldown within the look-ahead, in range of the target, and either usable or only
-- short of energy (then the recommendation is shown blue: pool). Spells without a cooldown skip the
-- "just cast" lock where they are spammed (Shred, Mangle as a builder, Swipe, Bite).
-- -----------------------------------------------------------------------------------------------
local function Can(S, key, noLock, noRange)
    if CD(key, S.now, noLock) > M.DRU_LOOKAHEAD then return false end
    local name = Name(key)
    if not noRange and IsSpellInRange and IsSpellInRange(name, "target") == 0 then return false end
    if IsUsableSpell then
        local usable, noPower = IsUsableSpell(name)
        if not usable and not noPower then return false end
    end
    return true
end

-- Not affordable right now (IsUsableSpell: not enough energy).
local function Short(key)
    if not IsUsableSpell then return false end
    local usable, noPower = IsUsableSpell(Name(key))
    return (not usable and noPower) and true or false
end

-- Energy the spell costs right now (talented table value; Berserk halves, Clearcasting = 0).
local function Cost(S, key)
    if S.cc then return 0 end
    local c = M.DRU_CAT_COST[key] or 0
    return S.berserk and c / 2 or c
end

local function Note(fmt, key) return string.format(L(fmt), Name(key) or "?") end
local function Ret(key, urgent, note) return KEY[key], urgent, note, Short(key) end

-- The builder: Shred from behind, else Mangle (Cat).
local function Builder(S, note)
    if S.behind then
        if Can(S, "shred", true) then return KEY.shred, false, note or Note("Aufbau: %s", "shred"), Short("shred") end
        return nil
    end
    if Can(S, "mcat", true) then
        return KEY.mcat, false, string.format(L("Nicht hinter dem Ziel: %s statt %s"), Name("mcat") or "?", Name("shred") or "?"), Short("mcat")
    end
end

local function TtdAtLeast(S, sec) return S.ttd == nil or S.ttd >= sec end
local function TtdBelow(S, sec) return S.ttd ~= nil and S.ttd <= sec end

-- -----------------------------------------------------------------------------------------------
-- Rules (each returns key, urgent, note, prep or nothing)
-- -----------------------------------------------------------------------------------------------
local function Maim(S)
    if not M.cfg.druCatMaim or not S.casting or S.cp < 1 then return nil end
    if Can(S, "maim") then return KEY.maim, true, Note("Unterbrechen: %s", "maim"), Short("maim") end
end

local function FaerieMissing(S)
    if S.ffUp or not Can(S, "ff") then return nil end
    return KEY.ff, false, Note(S.inCombat and "Debuff fehlt: %s" or "Pull: %s", "ff")
end

local function TigersFury(S)
    if not S.inCombat or S.berserk or S.tfUp then return nil end
    if S.energy > (tonumber(M.cfg.druCatTFEnergy) or M.DRU_CAT_TF_ENERGY) then return nil end
    if Can(S, "tf", false, true) then return KEY.tf, false, string.format(L("Energie %d: %s"), S.energy, Name("tf") or "?") end
end

local function Berserk(S)
    if not M.cfg.druCatBerserk or not S.inCombat or S.berserk or S.tfUp then return nil end
    if S.energy < M.DRU_CAT_BERSERK_ENERGY then return nil end
    if Can(S, "berserk", false, true) then return KEY.berserk, false, Note("Cooldown bereit: %s", "berserk") end
end

local function RoarExpiring(S)
    if S.cp < 1 or (S.srUp and S.srRemain > M.DRU_CAT_SR_REFRESH) then return nil end
    if not Can(S, "sr", false, true) then return nil end
    if not S.srUp then return Ret("sr", false, string.format(L("Gebrüll fehlt: %s (%d KP)"), Name("sr") or "?", S.cp)) end
    return Ret("sr", false, string.format(L("Gebrüll läuft aus (%.1fs): %s"), S.srRemain, Name("sr") or "?"))
end

local function Rip(S)
    if S.cp < 5 or S.ripUp or not TtdAtLeast(S, M.DRU_CAT_RIP_TTD) then return nil end
    if Can(S, "rip") then return Ret("rip", false, Note("5 KP, Blutung fehlt: %s", "rip")) end
end

local function RoarEarly(S)
    if S.cp < M.DRU_CAT_SR_EARLY_CP or not TtdAtLeast(S, M.DRU_CAT_SR_EARLY_TTD) then return nil end
    if S.srRemain > M.DRU_CAT_SR_EARLY or S.ripRemain - S.srRemain < M.DRU_CAT_SR_RIP_GAP then return nil end
    if Can(S, "sr", false, true) then
        return Ret("sr", false, string.format(L("Gebrüll früh erneuern (%.0fs, Blutung %.0fs): %s"), S.srRemain, S.ripRemain, Name("sr") or "?"))
    end
end

local function BiteExecute(S)
    if not ((S.cp >= 5 and TtdBelow(S, M.DRU_CAT_FB_TTD5)) or (S.cp >= 4 and TtdBelow(S, M.DRU_CAT_FB_TTD4))) then return nil end
    if Can(S, "fb", true) then return Ret("fb", false, Note("Ziel stirbt gleich: %s", "fb")) end
end

local function Bite(S)
    if S.cp < 5 or S.ripRemain < M.DRU_CAT_FB_RIP or S.srRemain < M.DRU_CAT_FB_SR then return nil end
    if Can(S, "fb", true) then
        return Ret("fb", false, string.format(L("5 KP, Blutung %.0fs, Gebrüll %.0fs: %s"), S.ripRemain, S.srRemain, Name("fb") or "?"))
    end
end

local function Mangle(S)
    if S.mangleUp and S.mangleRemain > M.DRU_CAT_MANGLE_REFRESH then return nil end
    if Can(S, "mcat") then return Ret("mcat", false, Note("Debuff fehlt: %s", "mcat")) end
end

local function Rake(S)
    if S.rakeUp or not TtdAtLeast(S, M.DRU_CAT_RAKE_TTD) then return nil end
    if Can(S, "rake") then return Ret("rake", false, Note("Debuff fehlt: %s", "rake")) end
end

-- The Shred conditions of SimC (pooling built in); Clearcasting gets its own text.
local function ShredPool(S)
    if not (S.cp <= 4 or S.ripRemain >= M.DRU_CAT_SHRED_RIP) then return nil end
    if S.rakeRemain < M.DRU_CAT_SHRED_RAKE then return nil end
    local tfSoon = CD("tf", S.now) <= M.DRU_CAT_SHRED_TF
    if S.cc then return Builder(S, Note("Freizaubern: %s", "shred")) end
    if S.energy >= M.DRU_CAT_SHRED_ENERGY or S.ripRemain <= M.DRU_CAT_SHRED_RIPLOW or S.berserk or tfSoon then
        return Builder(S)
    end
end

local function ShredEnd(S)
    if TtdBelow(S, M.DRU_CAT_SHRED_TTD) or (S.cp == 0 and S.srRemain <= M.DRU_CAT_SHRED_SR) then return Builder(S) end
end

M.DRU_CAT_ORDER = { Maim, FaerieMissing, TigersFury, Berserk, RoarExpiring, Rip, RoarEarly, BiteExecute, Bite, Mangle, Rake, ShredPool, ShredEnd }

-- AoE: Swipe (Cat) after the cooldowns and Roar; one builder when Roar is about to end without combo points.
local function Swipe(S)
    if Can(S, "cswipe", true, true) then return Ret("cswipe", false, Note("AoE: %s", "cswipe")) end
end
local function AoeBuilder(S)
    if S.cp == 0 and S.srRemain <= M.DRU_CAT_SHRED_SR then return Builder(S) end
end
M.DRU_CAT_ORDER_AOE = { Maim, FaerieMissing, TigersFury, Berserk, RoarExpiring, AoeBuilder, Swipe }

-- What the pooling waits for: the builder (blue), with the energy it needs.
local function Pool(S)
    local k, u, n = Builder(S)
    if not k then return nil end
    local key = S.behind and "shred" or "mcat"
    return k, u, string.format(L("Energie sammeln: %s (%d/%d)"), Name(key) or "?", S.energy, Cost(S, key)), true
end

local REVERSE = {}
for spell, key in pairs(KEY) do REVERSE[key] = spell end

-- 13. Faerie Fire (Feral) in an energy gap: the wanted spell (or the pooling target) needs more than one
-- second of energy regeneration.
local function FaerieFiller(S, key, need)
    if not M.cfg.druCatFFFiller or not S.inCombat or S.cc or S.berserk or S.energy >= M.DRU_CAT_FF_ENERGY then return nil end
    local spell = REVERSE[key]
    if not spell or spell == "ff" or spell == "tf" or spell == "berserk" then return nil end
    if need - S.energy <= M.DRU_CAT_REGEN then return nil end -- there within ~1 s
    if not Can(S, "ff") or Short("ff") then return nil end
    return KEY.ff, false, string.format(L("Energiemangel: %s, danach %s"), Name("ff") or "?", Name(spell) or "?")
end

function M.DruCatRotation(S)
    if not S.targetOK then return nil end
    local key, urgent, note, prep, need
    for _, f in ipairs(S.aoe and M.DRU_CAT_ORDER_AOE or M.DRU_CAT_ORDER) do
        key, urgent, note, prep = f(S)
        if key then break end
    end
    if key then
        need = REVERSE[key] and Cost(S, REVERSE[key]) or 0
    else
        key, urgent, note, prep = Pool(S)
        need = M.DRU_CAT_SHRED_ENERGY -- SimC pools up to 80 energy before Shred
    end
    -- the chosen spell waits for energy: Faerie Fire (Feral) fills the gap (it can proc Clearcasting)
    if key and prep then
        local fk, fu, fn = FaerieFiller(S, key, need)
        if fk then return fk, fu, fn end
    end
    return key, urgent, note, prep
end

function M.DruCatReco(S) return M.DruCatRotation(S) end

-- -----------------------------------------------------------------------------------------------
-- Info line, debug line
-- -----------------------------------------------------------------------------------------------
-- Timer by spell icon (no spell names in the line: language-independent and short); red "-" = missing.
local function Timer(id, up, remain)
    local icon = select(3, GetSpellInfo(id))
    local t
    if not up then t = "|cffff5555-|r"
    elseif remain >= 999 then t = "+"
    elseif remain < 3 then t = string.format("|cffffaa00%.0f|r", remain)
    else t = string.format("%.0f", remain) end
    return (icon and ("|T" .. icon .. ":14|t") or "?") .. t
end

function M.DruCatInfoText(S, note)
    local timers = ""
    if S.targetOK then
        timers = string.format("  %s %s %s %s", Timer(ID.sr, S.srUp, S.srRemain), Timer(ID.rip, S.ripUp, S.ripRemain),
            Timer(ID.rake, S.rakeUp, S.rakeRemain), Timer(ID.mcat, S.mangleUp, S.mangleRemain))
    end
    local aoe = S.aoe and "  |cffffaa00AoE|r" or ""
    return string.format("%s  %s: %d  %s: %d%s%s  %s", D.RotaName(S.rota), L("Energie"), S.energy or 0, L("KP"), S.cp or 0, timers, aoe, note or "")
end

function M.DruCatDebugText(S, reco, note)
    return string.format("DBG cat reco=%s reason=%s | e=%d cp=%d ttd=%s cc=%s bers=%s tf=%s sr=%.1f rip=%.1f rake=%.1f mgl=%s/%.1f ff=%s behind=%s aoe=%s/%d",
        tostring(reco), tostring(note), S.energy or 0, S.cp or 0, S.ttd and string.format("%.0f", S.ttd) or "?", tostring(S.cc), tostring(S.berserk),
        tostring(S.tfUp), S.srRemain or 0, S.ripRemain or 0, S.rakeRemain or 0, tostring(S.mangleUp), S.mangleRemain or 0, tostring(S.ffUp),
        tostring(S.behind), tostring(S.aoe), S.enemies or 0)
end

-- -----------------------------------------------------------------------------------------------
-- Options
-- -----------------------------------------------------------------------------------------------
local function hidden() return M.CLASS ~= "DRUID" end
M.CLASS_OPTIONS.druidCat = { type = "group", name = LF("Katze: Rotation"), order = 2.25, hidden = hidden,
    get = function(info) return M.cfg[info[#info]] end, set = function(info, v) M.cfg[info[#info]] = v end, args = {
    druCatAoeMode = { type = "select", name = LF("AoE-Modus"), order = 1,
        desc = LF("Automatisch: AoE, wenn mindestens so viele Gegner in den letzten 4 s von dir getroffen wurden oder dich getroffen haben (Prankenhieb statt Zerfetzen, Brüllen mit wenigen Punkten)."),
        values = function() return { auto = L("automatisch"), on = L("AN"), off = L("AUS") } end },
    druCatAoeCount = { type = "range", name = LF("Gegner für den automatischen AoE-Modus"), order = 2, min = 2, max = 8, step = 1,
        disabled = function() return M.cfg.druCatAoeMode ~= "auto" end },
    druCatTFEnergy = { type = "range", order = 3, min = 10, max = 60, step = 5,
        name = function() return string.format(L("%s bei Energie bis"), SN(ID.tf) or "?") end },
    druCatBerserk = { type = "toggle", name = LF("Berserker als Hinweis"), order = 4, width = "full" },
    druCatFFFiller = { type = "toggle", name = LF("Feenfeuer (Tiergestalt) bei Energiemangel"), order = 5, width = "full" },
    druCatFrontCheck = { type = "toggle", name = LF("Ziel greift dich an: Zerfleischen statt Schreddern"), order = 6, width = "full",
        desc = LF("Schreddern geht nur hinter dem Ziel. Greift das Ziel dich an, steht es dir zugewandt: dann Zerfleischen als Aufbau. Unabhängig davon sperrt die Fehlermeldung \"nicht hinter dem Ziel\" Schreddern für 2 s.") },
    druCatMaim = { type = "toggle", name = LF("Verstümmeln auf wirkendes Ziel (Unterbrechung)"), order = 7, width = "full" },
    status = { type = "description", order = 99, fontSize = "medium", name = function() return table.concat(M.DruCatStatusLines(), "\n") end },
} }

-- -----------------------------------------------------------------------------------------------
-- Slash commands (called by M.Dru.Slash for everything but /ch rota)
-- -----------------------------------------------------------------------------------------------
function M.DruCatStatusLines()
    local c = M.cfg
    local on, n = M.DruCatAoeOn(GetTime())
    local mode = c.druCatAoeMode
    local function onoff(v) return v and L("AN") or L("AUS") end
    return { string.format(L("Katze-Hinweise: AoE %s (%d Gegner)   %s bis Energie %d   Berserker %s   Feenfeuer-Füller %s   Frontprüfung %s   Verstümmeln %s"),
        (mode == "auto" and L("automatisch") or onoff(mode == "on")) .. (on and " *" or ""), n, SN(ID.tf) or "?",
        tonumber(c.druCatTFEnergy) or M.DRU_CAT_TF_ENERGY, onoff(c.druCatBerserk), onoff(c.druCatFFFiller), onoff(c.druCatFrontCheck), onoff(c.druCatMaim)) }
end

function M.DruCatSlash(cmd, a)
    local cfg = M.cfg
    if cmd == "aoe" and M.activeRota == "cat" then
        local v = M.OnOff(a)
        local unknown = false
        if v == true then cfg.druCatAoeMode = "on" elseif v == false then cfg.druCatAoeMode = "off"
        elseif a == "auto" then cfg.druCatAoeMode = "auto"
        elseif a == "" then cfg.druCatAoeMode = (cfg.druCatAoeMode == "on") and "off" or "on"
        else unknown = true end
        local m = cfg.druCatAoeMode
        print(string.format(L("ClassHelper: AoE-Modus: %s"), m == "auto" and L("automatisch") or (m == "on" and L("AN") or L("AUS"))))
        if unknown then print(L("/ch aoe auto|an|aus - AoE-Modus (Bär oder Katze, je nach Leiste)")) end
        return true
    elseif cmd == "katze" or cmd == "cat" then
        for _, l in ipairs(M.DruStatusLines()) do print(l) end
        for _, l in ipairs(M.DruCatStatusLines()) do print(l) end
        return true
    end
end

function M.DruCatSlashHelp()
    print(L("/ch katze - Status der Katzenrota"))
    print(L("/ch aoe auto|an|aus - AoE-Modus (Bär oder Katze, je nach Leiste)"))
end
