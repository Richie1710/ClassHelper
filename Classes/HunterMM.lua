-- ClassHelper: Marksmanship Hunter (Treffsicherheit, talent tree 2) recommendation (WotLK 3.3.5a).
-- Contract: "Spec interface" at the top of Classes\Hunter.lua; state fields and helpers: the header of
-- Classes\HunterCommon.lua (M.HunState, M.HunReady, M.HunTargetAura, ...). This file only fills
-- M.HunSpec.mm, its own buttons (keys "mm_..."), buff entries (keys "hun_mm_..."), options
-- (M.CLASS_OPTIONS.hunter_mm.args), settings (M.DEFAULTS.profile.hunMm...) and texts (E["German"] = "English").
--
-- Priority (SimulationCraft WotLK, sc_hunter.cpp commit 21094a5 of 2010-04-17, TREE_MARKSMANSHIP; where SimC is
-- silent: wowsims "MM (Advanced)" and the guides of the time):
--   0. Kick (Silencing Shot, off the GCD, urgent): the target casts or channels something interruptible -> the
--      Kick replaces the GCD shot. Else, in combat only, the focus does (hostile, alive, Silencing Shot in range
--      of it; the note says "Shift-click" because the button's macro hits the focus only with Shift) -> the Kick
--      glows red NEXT to the rotation, which stays the main recommendation (Silencing Shot is off the GCD, and a
--      focus the player does not want to interrupt, or one immune to it, must not hide the rotation for the whole
--      cast); without a usable target (none, too close, out of range) it is the main recommendation.
--      Option hunMmSilencing: damage | interrupt | off.
--   1. AoE (option, or automatically with hunMmVolleyCount hostile units hit within 4 s), standing: Kill Shot below
--      20 %, Multi-Shot, Volley. This block always returns (Volley is nearly always usable), so Readiness is never
--      recommended at the Volley threshold; SimC has no AoE list, the reset is for single-target burst.
--   2. Hunter's Mark when no mark is on the target (shared rule M.HunMarkWanted)
--   3. Serpent Sting only while my own sting is missing (Chimera Shot renews it) and the target lives >= 8 s
--   4. Kill Shot at <= 20 % target health
--   5. Chimera Shot (ready within the look-ahead, which covers SimC's "wait < 0.25 s for Chimera")
--   6. Multi-Shot instead of Aimed Shot with hunMmMultiCount hostile units (they share the cooldown)
--   7. Aimed Shot (without the talent: Multi-Shot)
--   8. Readiness (SimC "readiness,wait_for_rapid_fire=1": only while the Rapid Fire buff is up) when Rapid Fire
--      was used (buff up AND its cooldown running, i.e. not already reset), the target lives long enough for the
--      second Rapid Fire (same rule as Rapid Fire itself: >= 12 s or a boss), and Chimera and Aimed are spent
--      (> 5 s cooldown left, or not learned), or at the latest when Rapid Fire ends within 3 s. It sits right
--      after the big shots, ahead of Arcane and Steady Shot: the reset is worth most right after Chimera and
--      Aimed were fired, and a ready Kill Shot / Chimera / Aimed still goes first. Up to 4.4 it stood behind
--      Arcane Shot and needed both big shots > 5 s at the same time, a window of about one GCD that Arcane
--      Shot (6 s cooldown, cast right after Aimed) took nearly every time, so Readiness practically never showed.
--   9. Arcane Shot: SimC condition (Improved Arcane Shot, or no Glyph of Steady Shot, or armor penetration rating
--      below 600), or while moving, or before Steady Shot is learned
--  10. Steady Shot (not while moving)
-- Off the GCD, shown next to it (side glow): Rapid Fire (with the on-use trinkets of its button) when the target
-- lives long enough and its buff is not up; ready again while the buff is still up (Readiness reset it) it is
-- painted blue = "next": SimC never casts Rapid Fire over its own buff (sequence Rapid Fire, Readiness, Rapid
-- Fire for uptime), so the second one glows when the first buff ends. Kill Command while the pet fights,
-- Silencing Shot as damage, Potion of Speed under Heroism.
local M = select(2, ...).M
if not M or not M.HunSpec then return end
local L, E, LF = M.L, M.L_EN, M.LF
local SN = M.SN
local DEF = M.DEFAULTS.profile

-- -----------------------------------------------------------------------------------------------
-- Constants (db.rising-gods.de, research of 2026-11-18)
-- -----------------------------------------------------------------------------------------------
M.HUN_MM_ID = {
    chim = 53209,       -- Chimera Shot (10 s cooldown, renews Serpent Sting)
    sil = 34490,        -- Silencing Shot (20 s, off the GCD)
    ready = 23989,      -- Readiness (3 min, 1 s GCD)
    tsa = 19506,        -- Trueshot Aura (talent; also the buff)
}
local MID = M.HUN_MM_ID
M.HUN_MM_STEADY_GLYPH = { 56826, 56886 }   -- Glyph of Steady Shot: glyph aura, learn spell of item 42914 (unchecked)
M.HUN_MM_IMP_ARCANE = 19454                -- Improved Arcane Shot rank 1 (name source only, unchecked)
M.HUN_MM_ARPEN = 600                       -- SimC: Arcane Shot only below this armor penetration rating
M.HUN_MM_CR_ARPEN = 25                     -- GetCombatRating index of armor penetration
M.HUN_MM_SERPENT_TTD = 8                   -- Serpent Sting only on targets living this long
M.HUN_MM_CD_TTD = 12                       -- Rapid Fire only on targets living this long (bosses always)
M.HUN_MM_READY_SPENT = 5                   -- Readiness when Chimera / Aimed have at least this cooldown left ...
M.HUN_MM_READY_RF_END = 3                  -- ... or Rapid Fire ends within this time
M.HUN_MM_TRACK_WINDOW = 4                  -- a hostile unit counts for AoE this long after the last hit
M.HUN_HOSTILE = 0x40

-- Settings (profile)
DEF.hunMmAoeMode = "auto"     -- "auto" (count of hostile units), "on", "off"
DEF.hunMmMultiCount = 2       -- Multi-Shot instead of Aimed Shot from this many units
DEF.hunMmVolleyCount = 4      -- Volley from this many units
DEF.hunMmArcane = "auto"      -- "auto" (SimC), "always", "moving", "never"
DEF.hunMmSilencing = "damage" -- "damage" (SimC: on cooldown), "interrupt", "off"
DEF.hunMmTrueshot = true      -- Trueshot Aura in the buff bar

-- -----------------------------------------------------------------------------------------------
-- Texts
-- -----------------------------------------------------------------------------------------------
E["Treffsicherheit: AoE-Modus"] = "Marksmanship: AoE mode"
E["Automatisch: AoE, wenn mindestens so viele Gegner in den letzten 4 s von dir getroffen wurden oder dich getroffen haben."] =
    "Automatic: AoE when at least this many enemies were hit by you or hit you within the last 4 s."
E["%s statt %s ab Gegnern"] = "%s instead of %s from enemies"
E["%s ab Gegnern"] = "%s from enemies"
E["Arkaner Schuss"] = "Arcane Shot"
E["Automatisch (simc): mit Verbessertem Arkanen Schuss, ohne Glyphe des Zuverlässigen Schusses oder unter 600 Rüstungsdurchschlag-Wertung; in der Bewegung immer."] =
    "Automatic (SimC): with Improved Arcane Shot, without the Glyph of Steady Shot or below 600 armor penetration rating; always while moving."
E["immer"] = "always"
E["nur in Bewegung"] = "only while moving"
E["nie"] = "never"
E["automatisch"] = "automatic"
E["Schaden (auf Abklingzeit)"] = "damage (on cooldown)"
E["nur Unterbrechen"] = "interrupt only"
E["Aura in der Buffleiste"] = "Aura in the buff bar"
E["Ziel wirkt %s: %s"] = "Target casts %s: %s"
E["Fokus %s wirkt %s: %s (Shift-Klick)"] = "Focus %s casts %s: %s (Shift-click)"
E["Kick-Knopf: wirkt das Ziel oder der Fokus (Shift-Klick) etwas Unterbrechbares, leuchtet er rot. Schaden: zusätzlich auf Abklingzeit als Nebenleuchten."] =
    "Kick button: glows red when the target or the focus (Shift-click) casts something interruptible. Damage: also glows on cooldown next to the rotation."
E["AoE: %s"] = "AoE: %s"
E["Biss fehlt: %s"] = "Sting missing: %s"
E["Ziel unter 20%%: %s"] = "Target below 20%%: %s"
E["Bereit: %s"] = "Ready: %s"
E["%d Gegner: %s"] = "%d enemies: %s"
E["Bewegung: %s"] = "Moving: %s"
E["Schnellfeuer läuft: %s"] = "Rapid Fire up: %s"
E["Füller: %s"] = "Filler: %s"
E["Bewegung - nichts bereit"] = "Moving - nothing ready"
E["Mal fehlt: %s"] = "Mark missing: %s"
E["Treffsicherheit: AoE %s (%d Gegner)   %s ab %d   %s ab %d   %s: %s   %s: %s   ArP %d"] =
    "Marksmanship: AoE %s (%d enemies)   %s from %d   %s from %d   %s: %s   %s: %s   ArP %d"
E["/ch treff - Status der Treffsicherheit"] = "/ch mm - Marksmanship status"
E["/ch aoe auto|an|aus - AoE-Modus (Treffsicherheit)"] = "/ch aoe auto|on|off - AoE mode (Marksmanship)"
E["ClassHelper: AoE-Modus: %s"] = "ClassHelper: AoE mode: %s"
E["AN"] = "ON"
E["AUS"] = "OFF"

-- -----------------------------------------------------------------------------------------------
-- Hostile units I hit or that hit me (AoE count), from the combat log while the spec is active
-- -----------------------------------------------------------------------------------------------
M.hunMm = { units = {}, arcAt = nil, arc = true, arp = 0 }
local T = M.hunMm

local function Flag(flags, bit) return flags ~= nil and math.floor(flags / bit) % 2 == 1 end
local HIT = { SWING_DAMAGE = true, SWING_MISSED = true, SPELL_DAMAGE = true, SPELL_MISSED = true, RANGE_DAMAGE = true,
    RANGE_MISSED = true, SPELL_PERIODIC_DAMAGE = true }

-- 3.3.5: timestamp, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, ...
local function CombatLogLine(_, event, srcGUID, _, srcFlags, dstGUID, _, dstFlags)
    if type(event) ~= "string" then return end
    if event == "UNIT_DIED" then
        if dstGUID then T.units[dstGUID] = nil end
        return
    end
    if not HIT[event] then return end
    local me = UnitGUID("player")
    if srcGUID == me and dstGUID and dstGUID ~= me and Flag(dstFlags, M.HUN_HOSTILE) then
        T.units[dstGUID] = GetTime()
    elseif dstGUID == me and srcGUID and Flag(srcFlags, M.HUN_HOSTILE) and event ~= "SPELL_PERIODIC_DAMAGE" then
        T.units[srcGUID] = GetTime()
    end
end

function M.HunMmEnemies(now)
    local n = 0
    for guid, at in pairs(T.units) do
        if now - at <= M.HUN_MM_TRACK_WINDOW then n = n + 1 else T.units[guid] = nil end
    end
    return n
end

-- Arcane Shot by the SimC condition (read every 10 s: rating, glyphs, talents).
function M.HunMmArcaneSimc(now)
    if T.arcAt and now - T.arcAt < 10 and now >= T.arcAt then return T.arc, T.arp end
    T.arcAt = now
    local arp = GetCombatRating and GetCombatRating(M.HUN_MM_CR_ARPEN) or 0
    local glyph = false
    if GetGlyphSocketInfo then
        for i = 1, 6 do
            local enabled, _, gid = GetGlyphSocketInfo(i)
            if enabled and gid then
                for _, g in ipairs(M.HUN_MM_STEADY_GLYPH) do if gid == g then glyph = true end end
            end
        end
    end
    local imp = false
    local impName = SN(M.HUN_MM_IMP_ARCANE)
    for i = 1, (GetNumTalents and GetNumTalents(2) or 0) do
        local name, _, _, _, rank = GetTalentInfo(2, i)
        if name and rank and rank > 0 and (name == impName or name == "Improved Arcane Shot" or name == "Verbesserter Arkaner Schuss") then imp = true end
    end
    T.arc, T.arp = (imp or not glyph or arp < M.HUN_MM_ARPEN) and true or false, arp
    return T.arc, T.arp
end

-- -----------------------------------------------------------------------------------------------
-- State
-- -----------------------------------------------------------------------------------------------
local function AoeOn(S)
    local mode = M.cfg.hunMmAoeMode
    if mode == "on" then return true end
    if mode == "off" then return false end
    return S.enemies >= 2
end

-- Name of the interruptible spell the unit casts or channels (hostile, alive), nil otherwise. 3.3.5:
-- UnitCastingInfo returns notInterruptible as its 9th value, UnitChannelInfo as its 8th; only a boolean or
-- a non-zero number counts as "not interruptible" (as in the priest module).
local function Interruptible(u)
    if not UnitExists(u) or UnitIsDead(u) or not UnitCanAttack("player", u) then return nil end
    local name, _, _, _, _, _, _, _, ni = UnitCastingInfo(u)
    if not name then name, _, _, _, _, _, _, ni = UnitChannelInfo(u) end
    if not name then return nil end
    if (type(ni) == "boolean" and ni) or (type(ni) == "number" and ni ~= 0) then return nil end
    return name
end

local function State(S, now)
    S.enemies = M.HunMmEnemies(now)
    if M.cfg.hunMmAoeMode == "on" then S.enemies = math.max(S.enemies, tonumber(M.cfg.hunMmVolleyCount) or 4) end
    if M.cfg.hunMmAoeMode == "off" then S.enemies = math.min(S.enemies, 1) end
    S.aoe = AoeOn(S)
    S.serpentRemain = S.targetOK and M.HunMyDebuff("serpent", now) or 0
    S.chimCd = M.HunCD(MID.chim, now, true)
    S.aimedCd = M.HunCD("aimed", now, true)
    S.rfCd = M.HunCD("rf", now, true)
    S.rfRemain = select(2, M.HasAura({ M.HUN_ID.rf })) or 0
    if type(S.rfRemain) ~= "number" then S.rfRemain = 0 end
    S.arcaneSimc, S.arp = M.HunMmArcaneSimc(now)
    S.boss = S.targetOK and (UnitClassification("target") == "worldboss" or UnitLevel("target") == -1) or false
    S.tsaUp = M.HasAura({ MID.tsa }) and true or false
    S.targetCast = S.targetOK and Interruptible("target") or nil
    S.targetCasting = S.targetCast ~= nil
    -- the focus only matters in combat and with the Kick on; it equals the target -> the target's rule decides
    S.focusCast = M.cfg.hunMmSilencing ~= "off" and S.inCombat and not (UnitExists("target") and UnitIsUnit("focus", "target"))
        and Interruptible("focus") or nil
end

-- -----------------------------------------------------------------------------------------------
-- Recommendation
-- -----------------------------------------------------------------------------------------------
local function Ready(S, spell, noLock) return M.HunReady(S, spell, "target", nil, noLock) end
local function Note(fmt, spell) return string.format(L(fmt), M.HunName(spell) or "?") end
local function LivesLong(S, sec) return S.boss or S.ttd == nil or S.ttd >= sec end

local function ArcaneAllowed(S)
    local mode = M.cfg.hunMmArcane
    if mode == "never" then return false end
    if mode == "always" or S.moving or not M.HunKnows("steady") then return true end
    if mode == "moving" then return false end
    return S.arcaneSimc
end

-- See priority 8 in the header: Rapid Fire used (buff up, cooldown running), big shots spent or RF ending.
local function ReadinessWanted(S)
    if not S.rfUp or not LivesLong(S, M.HUN_MM_CD_TTD) or not M.HunKnows(MID.ready) or not Ready(S, MID.ready) then return false end
    if S.rfCd <= M.HUN_LOOKAHEAD then return false end
    local spent = (not M.HunKnows(MID.chim) or S.chimCd > M.HUN_MM_READY_SPENT) and (not M.HunKnows("aimed") or S.aimedCd > M.HUN_MM_READY_SPENT)
    return spent or S.rfRemain < M.HUN_MM_READY_RF_END
end

-- The GCD shot: key, urgent, note.
local function Main(S)
    local cfg = M.cfg
    if S.aoe and S.enemies >= (tonumber(cfg.hunMmVolleyCount) or 4) and not S.moving and M.HunKnows("volley") then
        if S.targetHpPct <= 20 and Ready(S, "kill") then return "kill", false, Note("Ziel unter 20%%: %s", "kill") end
        if Ready(S, "multi") then return "multi", false, string.format(L("AoE: %s"), M.HunName("multi") or "?") end
        if M.HunUsable("volley") then return "volley", false, string.format(L("AoE: %s"), M.HunName("volley") or "?") end
    end
    if S.markWanted then return "mark", false, Note("Mal fehlt: %s", "mark") end
    if S.serpentRemain <= 0 and M.HunKnows("serpent") and LivesLong(S, M.HUN_MM_SERPENT_TTD) and Ready(S, "serpent", true) then
        return "serpent", false, Note("Biss fehlt: %s", "serpent")
    end
    if S.targetHpPct <= 20 and Ready(S, "kill") then return "kill", false, Note("Ziel unter 20%%: %s", "kill") end
    if Ready(S, MID.chim) then return "mm_chim", false, Note("Bereit: %s", MID.chim) end
    local multiOk = not S.moving and Ready(S, "multi")
    if multiOk and S.aoe and S.enemies >= (tonumber(cfg.hunMmMultiCount) or 2) then
        return "multi", false, string.format(L("%d Gegner: %s"), S.enemies, M.HunName("multi") or "?")
    end
    if Ready(S, "aimed") then return "aimed", false, Note("Bereit: %s", "aimed") end
    if not M.HunKnows("aimed") and multiOk then return "multi", false, Note("Bereit: %s", "multi") end
    if ReadinessWanted(S) then return "mm_ready", false, Note("Schnellfeuer läuft: %s", MID.ready) end
    if ArcaneAllowed(S) and Ready(S, "arcane") then
        return "arcane", false, Note(S.moving and "Bewegung: %s" or "Bereit: %s", "arcane")
    end
    if S.moving then return nil, false, L("Bewegung - nichts bereit") end
    if M.HunKnows("steady") and M.HunAvail(S, "steady", "target", true) then return "steady", false, Note("Füller: %s", "steady") end
end

-- Off the GCD, painted next to the main key.
local function Side(S)
    local side = {}
    if not S.inCombat then return side end
    local worthy = LivesLong(S, M.HUN_MM_CD_TTD)
    if worthy and Ready(S, "rf") then side[#side + 1] = { "rf", S.rfUp and "prep" or "glow" } end
    if S.pet and (S.petOnTarget or S.inCombat) and Ready(S, "kc") then side[#side + 1] = { "kc", "glow" } end
    if M.cfg.hunMmSilencing == "damage" and Ready(S, MID.sil) then side[#side + 1] = { "mm_sil", "glow" } end
    if S.boss and S.lust and M.HunPotionReady(S.now) then side[#side + 1] = { "pot", "glow" } end
    return side
end

-- Kick: the target first (plain click), else the focus (Shift-click; Silencing Shot in range of the focus).
-- Returns the note and whether it is the focus.
local function Kick(S)
    if M.cfg.hunMmSilencing == "off" then return nil end
    local name = SN(MID.sil) or "?"
    if S.targetCast and Ready(S, MID.sil) then
        return string.format(L("Ziel wirkt %s: %s"), S.targetCast, name), false
    end
    if S.focusCast and M.HunReady(S, MID.sil, "focus") then
        return string.format(L("Fokus %s wirkt %s: %s (Shift-Klick)"), UnitName("focus") or "?", S.focusCast, name), true
    end
end

local function Reco(S, now)
    local targetOK = S.targetOK and not S.tooClose and S.inRange
    local side = targetOK and Side(S) or nil
    local kick, onFocus = Kick(S)
    if kick and not onFocus then return "mm_sil", true, kick, nil, side end
    local key, urgent, note
    if targetOK then key, urgent, note = Main(S) end
    if not kick then return key, urgent, note, nil, side end
    -- focus Kick: urgent side glow next to the rotation (replacing a damage glow), main key only without one
    if not key then return "mm_sil", true, kick, nil, side end
    local out = { { "mm_sil", "urgent" } }
    for _, e in ipairs(side or {}) do if e[1] ~= "mm_sil" then out[#out + 1] = e end end
    return key, urgent, note and (note .. " | " .. kick) or kick, nil, out
end

-- -----------------------------------------------------------------------------------------------
-- Info line, debug line, status
-- -----------------------------------------------------------------------------------------------
-- Timer by spell icon: "-" red = missing / not ready, number = seconds left.
local function Timer(id, remain, isDebuff)
    local icon = select(3, GetSpellInfo(id))
    local t
    if isDebuff and remain <= 0 then t = "|cffff5555-|r"
    elseif remain >= 999 then t = "+"
    elseif remain <= 0 then t = "|cff33ff33*|r"
    elseif remain < 3 then t = string.format("|cffffaa00%.0f|r", remain)
    else t = string.format("%.0f", remain) end
    return (icon and ("|T" .. icon .. ":14|t") or "?") .. t
end

local function Info(S)
    if not S.targetOK then return "" end
    local aoe = S.aoe and string.format("  |cffffaa00AoE %d|r", S.enemies) or ""
    return string.format("%s %s%s", Timer(M.HUN_ID.serpent, S.serpentRemain, true), Timer(MID.chim, S.chimCd >= 999 and 999 or S.chimCd), aoe)
end

local function Debug(S)
    return string.format("mm: chim=%.1f aimed=%.1f serp=%.1f rf=%s/%.1f/%.0f aoe=%s/%d arc=%s arp=%d boss=%s cast=%s tsa=%s",
        S.chimCd or 0, S.aimedCd or 0, S.serpentRemain or 0, tostring(S.rfUp), S.rfRemain or 0, S.rfCd or 0, tostring(S.aoe), S.enemies or 0,
        tostring(S.arcaneSimc), S.arp or 0, tostring(S.boss), tostring(S.targetCasting), tostring(S.tsaUp))
end

local function ModeText(v)
    if v == "auto" then return L("automatisch") end
    return v == "on" and L("AN") or L("AUS")
end
local ARCANE_TEXT = { auto = "automatisch", always = "immer", moving = "nur in Bewegung", never = "nie" }
local SIL_TEXT = { damage = "Schaden (auf Abklingzeit)", interrupt = "nur Unterbrechen", off = "AUS" }

local function Status(S)
    local c = M.cfg
    S = S or {}
    local now = GetTime()
    local _, arp = M.HunMmArcaneSimc(now)
    return { string.format(L("Treffsicherheit: AoE %s (%d Gegner)   %s ab %d   %s ab %d   %s: %s   %s: %s   ArP %d"),
        ModeText(c.hunMmAoeMode), M.HunMmEnemies(now), M.HunName("multi") or "?", tonumber(c.hunMmMultiCount) or 2,
        M.HunName("volley") or "?", tonumber(c.hunMmVolleyCount) or 4, L("Arkaner Schuss"), L(ARCANE_TEXT[c.hunMmArcane] or "automatisch"),
        SN(MID.sil) or "?", L(SIL_TEXT[c.hunMmSilencing] or "AUS"), arp or 0) }
end

-- -----------------------------------------------------------------------------------------------
-- Buff bar: Trueshot Aura
-- -----------------------------------------------------------------------------------------------
local function CheckTrueshot()
    if not M.HunKnows(MID.tsa) then return false, 0, nil, true end
    if M.HasAura({ MID.tsa }) then return true, 999 end
    return false, 0
end

-- Shown only in the mm rota and while the option is on (the entry list is built once; the rotas set asks the option).
local TSA_ROTAS = setmetatable({}, { __index = function(_, rota) return rota == "mm" and M.cfg and M.cfg.hunMmTrueshot or nil end })
local function BuffList()
    return { { key = "hun_mm_tsa", label = "TSA", rotas = TSA_ROTAS, macro = "/cast " .. (SN(MID.tsa) or ""), iconSpellId = MID.tsa, required = true,
        check = CheckTrueshot, tooltip = M.Tip(function() return { SN(MID.tsa) or "?", L("Klick: Buff wirken") } end) } }
end

-- -----------------------------------------------------------------------------------------------
-- Options, slash commands
-- -----------------------------------------------------------------------------------------------
local args = M.CLASS_OPTIONS.hunter_mm.args
args.hunMmAoeMode = { type = "select", name = LF("Treffsicherheit: AoE-Modus"), order = 1,
    desc = LF("Automatisch: AoE, wenn mindestens so viele Gegner in den letzten 4 s von dir getroffen wurden oder dich getroffen haben."),
    values = function() return { auto = L("automatisch"), on = L("AN"), off = L("AUS") } end }
args.hunMmMultiCount = { type = "range", order = 2, min = 2, max = 8, step = 1,
    name = function() return string.format(L("%s statt %s ab Gegnern"), M.HunName("multi") or "?", M.HunName("aimed") or "?") end }
args.hunMmVolleyCount = { type = "range", order = 3, min = 2, max = 10, step = 1,
    name = function() return string.format(L("%s ab Gegnern"), M.HunName("volley") or "?") end }
args.hunMmArcane = { type = "select", order = 4, name = LF("Arkaner Schuss"),
    desc = LF("Automatisch (simc): mit Verbessertem Arkanen Schuss, ohne Glyphe des Zuverlässigen Schusses oder unter 600 Rüstungsdurchschlag-Wertung; in der Bewegung immer."),
    values = function() return { auto = L("automatisch"), always = L("immer"), moving = L("nur in Bewegung"), never = L("nie") } end }
args.hunMmSilencing = { type = "select", order = 5, name = function() return SN(MID.sil) or "?" end,
    desc = LF("Kick-Knopf: wirkt das Ziel oder der Fokus (Shift-Klick) etwas Unterbrechbares, leuchtet er rot. Schaden: zusätzlich auf Abklingzeit als Nebenleuchten."),
    values = function() return { damage = L("Schaden (auf Abklingzeit)"), interrupt = L("nur Unterbrechen"), off = L("AUS") } end }
args.hunMmTrueshot = { type = "toggle", order = 6, width = "full",
    name = function() return (SN(MID.tsa) or "?") .. ": " .. L("Aura in der Buffleiste") end,
    set = function(_, v) M.cfg.hunMmTrueshot = v; if M.Hun.LayoutBuffs then M.Hun.LayoutBuffs(M.activeRota) end end }
args.mmStatus = { type = "description", order = 99, fontSize = "medium", name = function() return table.concat(Status(), "\n") end }

local function Slash(cmd, a)
    local cfg = M.cfg
    if cmd == "aoe" and M.activeRota == "mm" then
        local v = M.OnOff(a)
        local unknown = false
        if v == true then cfg.hunMmAoeMode = "on" elseif v == false then cfg.hunMmAoeMode = "off"
        elseif a == "auto" then cfg.hunMmAoeMode = "auto"
        elseif a == "" then cfg.hunMmAoeMode = (cfg.hunMmAoeMode == "on") and "off" or "on"
        else unknown = true end
        print(string.format(L("ClassHelper: AoE-Modus: %s"), ModeText(cfg.hunMmAoeMode)))
        if unknown then print(L("/ch aoe auto|an|aus - AoE-Modus (Treffsicherheit)")) end
        return true
    elseif cmd == "treff" or cmd == "mm" or cmd == "marks" then
        for _, l in ipairs(M.HunStatusLines()) do print(l) end
        if M.activeRota ~= "mm" then for _, l in ipairs(Status()) do print(l) end end
        return true
    end
end

local function SlashHelp()
    print(L("/ch treff - Status der Treffsicherheit"))
    print(L("/ch aoe auto|an|aus - AoE-Modus (Treffsicherheit)"))
end

-- -----------------------------------------------------------------------------------------------
-- Spec table
-- -----------------------------------------------------------------------------------------------
local spec = {
    key = "mm",
    buttons = {
        { "mm_chim", "Chim", MID.chim, "[@target,harm,nodead]" },
        { "mm_sil", "Kick", MID.sil, "[mod:shift,@focus,harm,nodead][@target,harm,nodead]" },
        { "mm_ready", "Ready", MID.ready },
    },
    set = { "auto", "mark", "serpent", "kill", "mm_chim", "aimed", "multi", "arcane", "steady", "mm_sil", "kc", "rf", "mm_ready", "volley", "pot", "md", "fd" },
    State = State,
    Reco = Reco,
    OnEvent = function(event, ...)
        if event == "COMBAT_LOG_EVENT_UNFILTERED" then CombatLogLine(...)
        elseif event == "PLAYER_REGEN_ENABLED" then T.units = {} end
    end,
    BuffList = BuffList,
    Slash = Slash,
    SlashHelp = SlashHelp,
    Info = function(S) return Info(S) end,
    Debug = function(S) return Debug(S) end,
    Status = Status,
}
M.HunSpec.mm = spec
