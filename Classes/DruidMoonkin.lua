-- ClassHelper: Druid owl (Balance, Moonkin Form) recommendation.
--
-- Contract (called by M.Dru.Update every 0.1 s while the owl bar is shown):
--   M.DruOwlReco(S) -> key, urgent, note, prep
--     S    = M.DruOwlState(now): now, rota, inOwl, inCombat, combatTime, targetOK, moving, mana, manaPct,
--            eclipse ("lunar" / "solar" / nil), eclipseRemain, eclipseAge, endedKind / endedAge (the Eclipse that
--            ran out last), lunarReadyIn, triggerLunar, ffUp, mfUp / mfRemain, iswUp / iswRemain (own DoTs only)
--     key  = a button key of M.ROTA_SETS.owl (o_ff, o_isw, o_mf, o_wrath, o_sf, o_starfall, o_fon, o_typhoon,
--            o_hurr, o_inn) or nil (no glow, one-button idle)
--
-- Priority list (SimulationCraft 2010, commit a4fdcb6, druid_t::init_actions Balance branch, plus the
-- Balance guides of the time: Naxxcraft 3.3.5, legacy-wow, Warcraft Tavern):
--   1. buff bar: Moonkin Form missing (red entry; the info line says it when the bar is up outside the form)
--   2. Faerie Fire while its debuff is missing (SimC: /faerie_fire, only with Improved Faerie Fire)
--   3. while moving: Moonfire, then Insect Swarm, each if not on the target (SimC: moving=1, !ticking);
--      Typhoon (SimC: /typhoon,moving=1) only with the option, because it knocks the target back
--   4. Innervate at low mana (SimC: /innervate,trigger=-2000; the threshold is not in the sim, option, default 20 %)
--   5. Force of Nature on cooldown from 5 s of combat (SimC: /treants,time>=5)
--   6. Starfall on cooldown while no Eclipse is active (SimC: /starfall,if=!eclipse)
--   7. DoTs only while no Eclipse is active (SimC: /moonfire,if=!ticking&!eclipse), Insect Swarm before
--      Moonfire, never clipped (only renewed when gone; the guides: a DoT with 3 s or more left is not
--      refreshed). Guides, Eclipse edges: Eclipse just started and a DoT is missing: Insect Swarm for Solar,
--      Moonfire for Lunar; Eclipse just ended and the DoTs are missing: Insect Swarm if Lunar ended, Moonfire
--      if Solar ended.
--   8. Wrath while the Lunar Eclipse is to be triggered (SimC trigger_lunar: no Lunar Eclipse up and its
--      cooldown ready within 1.5 s); Starfire in Lunar Eclipse with more time left than its cast time; Wrath in
--      Solar Eclipse with more time left than its cast time; else Starfire as the filler.
--   (Not taken over: SimC's Starfire with the T8 4pc buff, the Insect Swarm glyph rule, trinkets, potion.)
-- Eclipse in 3.3.5 (checked on the client, Rising-Gods, 2026-11-15): no Eclipse bar. UnitPower(unit, 8)
-- answers 0 for every state and GetEclipseDirection does not exist (both are Cataclysm), so nothing here uses
-- them. Eclipse is a proc buff ("Eclipse (Solar)" 48517, "Eclipse (Lunar)" 48518): Wrath crits trigger Lunar
-- (Starfire +40 % crit), Starfire crits trigger Solar (Wrath +40 % damage); 15 s each, 30 s internal
-- cooldown each, never both, and while one runs the other can't trigger. There is no aura for the cooldown,
-- so M.druOwl keeps the start of each Eclipse (read from the buff's expiry) and counts 30 s / 15 s from it.
local M = select(2, ...).M
if not M then return end
local L, E, LF = M.L, M.L_EN, M.LF
local ID = M.DRU_ID
local D = M.Dru
local SN = M.DruSN
local DEF = M.DEFAULTS.profile
local Name, Ready, Find = M.DruName, M.DruReady, M.DruFind

-- -----------------------------------------------------------------------------------------------
-- Constants
-- -----------------------------------------------------------------------------------------------
M.DRU_OWL_ECLIPSE_DURATION = 15    -- guides / SimC: each Eclipse lasts 15 s (the buff's own duration is used when it has one)
M.DRU_OWL_ECLIPSE_CD = 30          -- internal cooldown of each Eclipse, from its start
M.DRU_OWL_ECLIPSE_LOCK = 15        -- while one Eclipse runs the other can't trigger: its cooldown is at least 15 s from the start
M.DRU_OWL_ECLIPSE_SOON = 1.5       -- SimC trigger_lunar: the Lunar cooldown is ready within 1.5 s
M.DRU_OWL_GAP = 2                  -- no state update for this long: the Eclipse history of the last update is dropped
M.DRU_OWL_FON_DELAY = 5            -- SimC: treants from 5 s of combat
M.DRU_OWL_DOT_KEEP = 3             -- guides: a DoT with at least this many seconds left is not refreshed at an Eclipse edge
M.DRU_OWL_EDGE_WINDOW = 5          -- seconds after an Eclipse starts / ends in which the edge rules apply
-- Hit and haste (guides.md of the research: wowtbc.gg, Warcraft Tavern, Naxxcraft; Engadget 2010-05-07)
M.DRU_OWL_HIT_PER_PCT = 26.23      -- spell hit rating per 1 % at level 80
M.DRU_OWL_HASTE_PER_PCT = 32.79    -- spell haste rating per 1 % at level 80
M.DRU_OWL_HIT_NEED = 17            -- % spell hit against a boss (level 83)
M.DRU_OWL_BOP_PER_RANK = 2         -- Balance of Power: 2 % hit per rank (2 ranks = 4 %)
M.DRU_OWL_FF_HIT = 3               -- Improved Faerie Fire / Misery on the target: 3 % hit
M.DRU_OWL_DRAENEI_HIT = 1          -- Heroic Presence (Draenei in the group): 1 % hit
M.DRU_OWL_CR_HIT, M.DRU_OWL_CR_HASTE = 8, 20 -- GetCombatRating indexes: spell hit, spell haste
M.DRU_OWL_NG_HASTE = 1.2           -- Nature's Grace proc: +20 % haste (Warcraft Tavern / Engadget; one wiki snippet said 15 %)
M.DRU_OWL_GCD_MIN = 1.0            -- the global cooldown floor: a cast can't get shorter than this
M.DRU_OWL_TALENT = { eclipse = 48516, bop = 33592, iff = 33600 } -- talent spell IDs (rank 1), looked up by name
M.DRU_OWL_BUFF = { inn = { 29166 }, lunar = { 48518 }, solar = { 48517 } }
M.DRU_OWL_DEBUFF = {
    -- Faerie Fire (Feral) and Faerie Fire: any source counts. Misery (Shadow Priest, same 3 % hit) is NOT read: no
    -- spell ID of it was verified on the client, so the hit cap only counts as confirmed with a Faerie Fire debuff.
    ff = { 16857, 770 },
    moonfire = M.DRU_RANKS.moonfire,
    isw = M.DRU_RANKS.isw,
}
M.DRU_OWL_HEROIC_PRESENCE = 6562       -- the Draenei group aura (also their own racial passive)
M.DRU_OWL_NATURES_GRACE = 16880        -- talent spell, for the name in texts

-- Settings (profile)
DEF.druOwlInnervate = true         -- Innervate hint at low mana
DEF.druOwlInnervateMana = 20       -- ... below this mana (%)
DEF.druOwlStarfall = true          -- Starfall hint
DEF.druOwlFon = true               -- Force of Nature hint
DEF.druOwlTyphoon = false          -- Typhoon while moving (it knocks the target back, so off by default)

-- Button set of the owl bar (keys of M.buttons, in bar order). Keys start with "o_": the bear bar owns "ff".
-- Force of Nature and Hurricane are ground-targeted: the click opens the targeting circle, click the ground.
M.DRU_OWL_BUTTONS = {
    { "o_ff", "FF", "ffb", "[@target,harm,nodead]" },
    { "o_isw", "IS", "isw", "[@target,harm,nodead]" },
    { "o_mf", "MF", "moonfire", "[@target,harm,nodead]" },
    { "o_wrath", "Wrath", "wrath", "[@target,harm,nodead]" },
    { "o_sf", "SF", "starfire", "[@target,harm,nodead]" },
    { "o_starfall", "Starfall", "starfall" },
    { "o_fon", "FoN", "fon" },
    { "o_typhoon", "Typh", "typhoon" },
    { "o_hurr", "Hurr", "hurr" },
    { "o_inn", "Inn", "inn", "[@player]" },
}
M.ROTA_SETS.owl = {}
for i, d in ipairs(M.DRU_OWL_BUTTONS) do M.ROTA_SETS.owl[i] = d[1] end

-- -----------------------------------------------------------------------------------------------
-- Texts
-- -----------------------------------------------------------------------------------------------
E["Eule: Rotation"] = "Owl: rotation"
E["Innervieren-Hinweis bei wenig Mana"] = "Innervate hint at low mana"
E["Innervieren unter Mana (%)"] = "Innervate below mana (%)"
E["Starfall als Hinweis"] = "Starfall as a hint"
E["Naturgewalt als Hinweis"] = "Force of Nature as a hint"
E["Taifun beim Laufen (stößt das Ziel zurück)"] = "Typhoon while moving (knocks the target back)"
E["Debuff fehlt: %s"] = "Debuff missing: %s"
E["Beim Laufen: %s"] = "While moving: %s"
E["Cooldown bereit: %s"] = "Cooldown ready: %s"
E["Mana %d%%: %s"] = "Mana %d%%: %s"
E["Finsternis auslösen: %s"] = "Trigger eclipse: %s"
E["Finsternis läuft (%.1fs): %s"] = "Eclipse up (%.1fs): %s"
E["Füllzauber: %s"] = "Filler: %s"
E["DoT fehlt: %s"] = "DoT missing: %s"
E["DoT erneuern: %s (%.1fs)"] = "Renew DoT: %s (%.1fs)"
E["Finsternis-Start: %s fehlt"] = "Eclipse started: %s missing"
E["Finsternis-Ende: %s fehlt"] = "Eclipse ended: %s missing"
E["Mana"] = "Mana"
E["Laufen: kein Zauber mit Castzeit möglich"] = "Moving: no spell with a cast time possible"
E["Haste: %d Wertung (%.1f%%). Zauberzeiten gerade durch %s verfälscht, ohne Proc / Bloodlust prüfen."] =
    "Haste: %d rating (%.1f%%). Cast times currently distorted by %s, check without the proc / Bloodlust."
E["%s: %.0fs"] = "%s: %.0fs"
E["%s bereit in %.0fs"] = "%s ready in %.0fs"
E["%s bereit"] = "%s ready"
E["Treffer: %d Wertung (%.1f%%). Cap %d mit dem Feenfeuer-Debuff am Ziel, %d ohne."] =
    "Hit: %d rating (%.1f%%). Cap %d with the Faerie Fire debuff on the target, %d without."
E["Cap erreicht (%d über dem Cap, Debuff am Ziel)."] = "Cap reached (%d above the cap, debuff on the target)."
E["Cap nicht erreicht: es fehlen %d Wertung (Debuff am Ziel)."] = "Cap not reached: %d rating missing (debuff on the target)."
E["Feenfeuer-Debuff am Ziel fehlt: Cap nicht prüfbar, ohne Debuff fehlen %d Wertung."] =
    "Faerie Fire debuff missing on the target: cap can't be confirmed, without the debuff %d rating are missing."
E["Feenfeuer-Debuff am Ziel fehlt: Cap nicht prüfbar (ohne Debuff wäre er erreicht)."] =
    "Faerie Fire debuff missing on the target: cap can't be confirmed (it would be reached without the debuff)."
E["Kein Ziel: Cap gilt mit dem Feenfeuer-Debuff am Ziel (%d Wertung)."] = "No target: the cap applies with the Faerie Fire debuff on the target (%d rating)."
E["Haste: %d Wertung (%.1f%%). %s %.2fs, %s %.2fs."] = "Haste: %d rating (%.1f%%). %s %.2fs, %s %.2fs."
E["%s: %s erreicht den Boden von %.1fs, mehr Haste bringt dem Zauber nichts (Starfire profitiert weiter)."] =
    "%s: %s reaches the %.1fs floor, more haste does nothing for that spell (Starfire still gains)."
E["%s: bis %s auf %.1fs fehlen noch %d Wertung."] = "%s: until %s reaches %.1fs, %d haste rating are still missing."
E["Eule-Hinweise: Innervieren %s (unter %d%% Mana)   Starfall %s   Naturgewalt %s   Taifun %s"] =
    "Owl hints: Innervate %s (below %d%% mana)   Starfall %s   Force of Nature %s   Typhoon %s"
E["/ch eule - Status der Eulenrota, Treffer- und Haste-Hinweise"] = "/ch owl - status of the owl rotation, hit and haste hints"

-- -----------------------------------------------------------------------------------------------
-- State: Eclipse tracking, DoTs, mana
-- -----------------------------------------------------------------------------------------------
-- M.druOwl keeps what the buffs alone can't tell: when each Eclipse started (internal cooldowns) and which
-- one ended last. Updated from the aura scan on every state build (the owl bar is shown while it matters).
M.druOwl = {}
-- full = also forget the Eclipse that ran last (death, or the owl bar was not updated for a while: the buffs
-- changed unseen, which must not be reported as an Eclipse that ended just now). The start times stay.
function M.DruOwlReset(full)
    local T = M.druOwl
    T.combatStart = nil
    if full then T.kind, T.endedKind, T.endedAt = nil, nil, nil end
end

local function CastTime(key)
    local id = ID[key]
    local ms = id and select(7, GetSpellInfo(id))
    return (tonumber(ms) or 0) / 1000
end
M.DruOwlCastTime = CastTime

local function TrackEclipse(S, sc)
    local T = M.druOwl
    local now = S.now
    local lunar, solar = Find(M.DRU_OWL_BUFF.lunar, sc.p), Find(M.DRU_OWL_BUFF.solar, sc.p)
    local e = lunar or solar
    local kind = lunar and "lunar" or (solar and "solar") or nil
    if e then
        local dur = (e.duration and e.duration > 0) and e.duration or M.DRU_OWL_ECLIPSE_DURATION
        local started = e.remain < 999 and (now - (dur - e.remain)) or now
        if started > now then started = now end
        T[kind .. "Start"] = started
        S.eclipseRemain, S.eclipseAge = e.remain, now - started
    end
    if T.kind and not kind then T.endedKind, T.endedAt = T.kind, now end
    T.kind = kind
    S.eclipse = kind
    if T.endedAt then S.endedKind, S.endedAge = T.endedKind, now - T.endedAt end
    -- Lunar can trigger again 30 s after its own start and 15 s after a Solar start (never both at once)
    local at = 0
    if T.lunarStart then at = math.max(at, T.lunarStart + M.DRU_OWL_ECLIPSE_CD) end
    if T.solarStart then at = math.max(at, T.solarStart + M.DRU_OWL_ECLIPSE_LOCK) end
    S.lunarReadyIn = math.max(at - now, 0)
    local hasEclipse = M.DruTalentRank(M.DRU_OWL_TALENT.eclipse) > 0
    S.hasEclipse = hasEclipse
    -- SimC trigger_lunar: talent, no Lunar Eclipse up, its cooldown ready within 1.5 s
    S.triggerLunar = hasEclipse and kind ~= "lunar" and S.lunarReadyIn <= M.DRU_OWL_ECLIPSE_SOON
end

function M.DruOwlState(now)
    now = now or GetTime()
    local T = M.druOwl
    if T.lastAt and now - T.lastAt > M.DRU_OWL_GAP then M.DruOwlReset(true) end -- bar hidden / not updated for a while
    T.lastAt = now
    local S = { now = now, rota = M.activeRota, inOwl = D.InMoonkin() }
    S.inCombat = UnitAffectingCombat("player") and true or false
    if S.inCombat then
        if not T.combatStart then T.combatStart = now end
        S.combatTime = now - T.combatStart
    else
        T.combatStart, S.combatTime = nil, 0
    end
    S.targetOK = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target") and true or false
    S.moving = M.PlayerMoving() and true or false
    S.mana = UnitPower("player", 0) or 0
    S.manaPct = S.mana / math.max(UnitPowerMax("player", 0) or 1, 1) * 100
    local sc = M.DruScan(now)
    S.innUp = Find(M.DRU_OWL_BUFF.inn, sc.p) ~= nil
    TrackEclipse(S, sc)
    if S.targetOK then
        S.ffUp = Find(M.DRU_OWL_DEBUFF.ff, sc.t) ~= nil
        local mf = Find(M.DRU_OWL_DEBUFF.moonfire, sc.t, true)
        local isw = Find(M.DRU_OWL_DEBUFF.isw, sc.t, true)
        S.mfUp, S.mfRemain = mf ~= nil, mf and mf.remain or 0
        S.iswUp, S.iswRemain = isw ~= nil, isw and isw.remain or 0
    else
        S.ffUp, S.mfUp, S.mfRemain, S.iswUp, S.iswRemain = false, false, 0, false, 0
    end
    return S
end

-- -----------------------------------------------------------------------------------------------
-- Rotation
-- -----------------------------------------------------------------------------------------------
local KEY = { ffb = "o_ff", isw = "o_isw", moonfire = "o_mf", wrath = "o_wrath", starfire = "o_sf",
    starfall = "o_starfall", fon = "o_fon", typhoon = "o_typhoon", hurr = "o_hurr", inn = "o_inn" }
local function Note(fmt, spell) return string.format(L(fmt), Name(spell) or "?") end
-- Spells without a cooldown (casts, DoTs) skip the "just cast" lock: Starfire must be recommendable again right after it
local function CastReady(S, spell) return Ready(S, spell, "target", true) end

-- 2. Faerie Fire while its debuff is missing (SimC: only with Improved Faerie Fire)
local function Faerie(S)
    if not S.targetOK or S.ffUp or M.DruTalentRank(M.DRU_OWL_TALENT.iff) == 0 then return nil end
    if CastReady(S, "ffb") then return KEY.ffb, false, Note("Debuff fehlt: %s", "ffb") end
end

-- 3. while moving: instants first (SimC moving=1: Moonfire, Insect Swarm if not ticking, Typhoon). SimC has no
-- Eclipse condition here, so this also recommends a DoT while an Eclipse runs; the guides say no DoTs in an
-- Eclipse. Kept like SimC (a DoT missing while moving costs more than one cast of Wrath / Starfire would add).
local function Moving(S)
    if not S.moving or not S.targetOK then return nil end
    if not S.mfUp and CastReady(S, "moonfire") then return KEY.moonfire, false, Note("Beim Laufen: %s", "moonfire") end
    if not S.iswUp and CastReady(S, "isw") then return KEY.isw, false, Note("Beim Laufen: %s", "isw") end
    if M.cfg.druOwlTyphoon and Ready(S, "typhoon") then return KEY.typhoon, false, Note("Beim Laufen: %s", "typhoon") end
end

-- 4. Innervate at low mana
local function Innervate(S)
    if not M.cfg.druOwlInnervate or not S.inCombat or S.innUp then return nil end
    if S.manaPct > (tonumber(M.cfg.druOwlInnervateMana) or 20) then return nil end
    if Ready(S, "inn") then
        return KEY.inn, false, string.format(L("Mana %d%%: %s"), math.floor(S.manaPct + 0.5), Name("inn") or "?")
    end
end

-- 5. Force of Nature on cooldown from 5 s of combat
local function ForceOfNature(S)
    if not M.cfg.druOwlFon or not S.inCombat or S.combatTime < M.DRU_OWL_FON_DELAY then return nil end
    if Ready(S, "fon") then return KEY.fon, false, Note("Cooldown bereit: %s", "fon") end
end

-- 6. Starfall on cooldown, but not while an Eclipse runs (it keeps its window for Wrath / Starfire)
local function Starfall(S)
    if not M.cfg.druOwlStarfall or not S.inCombat or not S.targetOK or S.eclipse then return nil end
    if Ready(S, "starfall") then return KEY.starfall, false, Note("Cooldown bereit: %s", "starfall") end
end

-- 7. DoTs: only without an Eclipse, Insect Swarm before Moonfire, never clipped (renewed once gone). Edges
-- (guides): Eclipse just started: Insect Swarm for Solar / Moonfire for Lunar, also with less than 3 s left;
-- Eclipse just ended: the DoT of the other half first (Lunar ended: Insect Swarm, Solar ended: Moonfire).
local function Dots(S)
    if not S.targetOK then return nil end
    local keep = M.DRU_OWL_DOT_KEEP
    local function low(spell)
        if spell == "isw" then return not S.iswUp or S.iswRemain < keep end
        return not S.mfUp or S.mfRemain < keep
    end
    if S.eclipse then
        if S.eclipseAge and S.eclipseAge <= M.DRU_OWL_EDGE_WINDOW then
            local spell = S.eclipse == "solar" and "isw" or "moonfire"
            if low(spell) and CastReady(S, spell) then return KEY[spell], false, Note("Finsternis-Start: %s fehlt", spell) end
        end
        return nil
    end
    local first, second = "isw", "moonfire"
    local edge
    if S.endedKind and S.endedAge and S.endedAge <= M.DRU_OWL_EDGE_WINDOW then
        edge = S.endedKind == "solar" and "moonfire" or "isw"
        if edge == "moonfire" then first, second = "moonfire", "isw" end
    end
    for _, spell in ipairs({ first, second }) do
        local up = spell == "isw" and S.iswUp or (spell == "moonfire" and S.mfUp)
        local remain = spell == "isw" and S.iswRemain or S.mfRemain
        if CastReady(S, spell) then
            if not up then
                return KEY[spell], false, Note(edge == spell and "Finsternis-Ende: %s fehlt" or "DoT fehlt: %s", spell)
            elseif edge == spell and remain < keep then
                return KEY[spell], false, string.format(L("DoT erneuern: %s (%.1fs)"), Name(spell) or "?", remain)
            end
        end
    end
end

-- 8. Wrath / Starfire around the Eclipse
local function Nuke(S)
    if not S.targetOK then return nil end
    -- Wrath and Starfire have a cast time: not while moving (nothing is recommended, the info line says why)
    if S.moving then return nil, false, L("Laufen: kein Zauber mit Castzeit möglich") end
    if S.triggerLunar and CastReady(S, "wrath") then return KEY.wrath, false, Note("Finsternis auslösen: %s", "wrath") end
    if S.eclipse == "lunar" and S.eclipseRemain > CastTime("starfire") and CastReady(S, "starfire") then
        return KEY.starfire, false, string.format(L("Finsternis läuft (%.1fs): %s"), S.eclipseRemain, Name("starfire") or "?")
    end
    if S.eclipse == "solar" and S.eclipseRemain > CastTime("wrath") and CastReady(S, "wrath") then
        return KEY.wrath, false, string.format(L("Finsternis läuft (%.1fs): %s"), S.eclipseRemain, Name("wrath") or "?")
    end
    if CastReady(S, "starfire") then return KEY.starfire, false, Note("Füllzauber: %s", "starfire") end
    if CastReady(S, "wrath") then return KEY.wrath, false, Note("Füllzauber: %s", "wrath") end
end

M.DRU_OWL_ORDER = { Faerie, Moving, Innervate, ForceOfNature, Starfall, Dots, Nuke }

function M.DruOwlRotation(S)
    local hint
    for _, f in ipairs(M.DRU_OWL_ORDER) do
        local k, u, n, p = f(S)
        if k then return k, u, n, p end
        hint = hint or n -- a rule without a key may still explain why nothing is recommended
    end
    return nil, false, hint
end

function M.DruOwlReco(S) return M.DruOwlRotation(S) end

-- -----------------------------------------------------------------------------------------------
-- Info line, debug line
-- -----------------------------------------------------------------------------------------------
local function EclipseText(S)
    if S.eclipse then return string.format(L("%s: %.0fs"), SN(ID[S.eclipse]) or "?", S.eclipseRemain or 0) end
    if not S.hasEclipse then return "" end
    local lunar = SN(ID.lunar) or "?"
    if S.lunarReadyIn > 0 then return string.format(L("%s bereit in %.0fs"), lunar, S.lunarReadyIn) end
    return string.format(L("%s bereit"), lunar)
end

function M.DruOwlInfoText(S, note)
    return string.format("%s  %s: %d%%  %s  %s", D.RotaName(S.rota), L("Mana"), math.floor((S.manaPct or 0) + 0.5), EclipseText(S), note or "")
end

function M.DruOwlDebugText(S, reco, note)
    return string.format("DBG owl reco=%s reason=%s | mana=%d%% ecl=%s rem=%.1f age=%.1f ended=%s lunarIn=%.1f trig=%s mf=%s/%.1f is=%s/%.1f mv=%s ff=%s",
        tostring(reco), tostring(note), S.manaPct or 0, tostring(S.eclipse), S.eclipseRemain or 0, S.eclipseAge or 0, tostring(S.endedKind),
        S.lunarReadyIn or 0, tostring(S.triggerLunar), tostring(S.mfUp), S.mfRemain or 0, tostring(S.iswUp), S.iswRemain or 0, tostring(S.moving), tostring(S.ffUp))
end

-- -----------------------------------------------------------------------------------------------
-- Hit and haste hints (display only)
-- -----------------------------------------------------------------------------------------------
local function IsDraenei()
    if UnitRace then
        local _, token = UnitRace("player")
        if token == "Draenei" then return true end
    end
    local sc = M.DruScan(GetTime())
    return Find({ M.DRU_OWL_HEROIC_PRESENCE }, sc.p) ~= nil
end

-- Hit cap in rating without / with the Faerie Fire (Misery) debuff on the target.
-- 17 % - Balance of Power (2 % per rank) - Draenei group buff 1 % [- 3 % debuff], rating = 26.23 per 1 % rounded up.
function M.DruOwlHitCaps()
    local bop = M.DruTalentRank(M.DRU_OWL_TALENT.bop) * M.DRU_OWL_BOP_PER_RANK
    local pct = M.DRU_OWL_HIT_NEED - bop - (IsDraenei() and M.DRU_OWL_DRAENEI_HIT or 0)
    local per = M.DRU_OWL_HIT_PER_PCT
    local function rating(p) return math.max(math.ceil(p * per - 1e-9), 0) end
    return rating(pct), rating(pct - M.DRU_OWL_FF_HIT)
end

function M.DruOwlStatLines()
    local lines = {}
    local hit = GetCombatRating and GetCombatRating(M.DRU_OWL_CR_HIT) or 0
    local capNo, capWith = M.DruOwlHitCaps()
    lines[#lines + 1] = string.format(L("Treffer: %d Wertung (%.1f%%). Cap %d mit dem Feenfeuer-Debuff am Ziel, %d ohne."),
        hit, hit / M.DRU_OWL_HIT_PER_PCT, capWith, capNo)
    local sc = M.DruScan(GetTime())
    local targetOK = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target")
    if not targetOK then
        lines[#lines + 1] = string.format(L("Kein Ziel: Cap gilt mit dem Feenfeuer-Debuff am Ziel (%d Wertung)."), capWith)
    elseif Find(M.DRU_OWL_DEBUFF.ff, sc.t) then
        if hit >= capWith then lines[#lines + 1] = string.format(L("Cap erreicht (%d über dem Cap, Debuff am Ziel)."), hit - capWith)
        else lines[#lines + 1] = string.format(L("Cap nicht erreicht: es fehlen %d Wertung (Debuff am Ziel)."), capWith - hit) end
    else
        -- without the debuff the cap is never reported as reached
        if hit >= capNo then lines[#lines + 1] = L("Feenfeuer-Debuff am Ziel fehlt: Cap nicht prüfbar (ohne Debuff wäre er erreicht).")
        else lines[#lines + 1] = string.format(L("Feenfeuer-Debuff am Ziel fehlt: Cap nicht prüfbar, ohne Debuff fehlen %d Wertung."), capNo - hit) end
    end
    local haste = GetCombatRating and GetCombatRating(M.DRU_OWL_CR_HASTE) or 0
    local wrath, sfire = CastTime("wrath"), CastTime("starfire")
    -- A Nature's Grace proc or Bloodlust / Heroism shortens the cast times shown by the client: no numbers then.
    -- Found by name (the buff IDs of Nature's Grace are not verified).
    local distort = Find({ M.DRU_OWL_NATURES_GRACE, 2825, 32182 }, sc.p)
    if distort then
        lines[#lines + 1] = string.format(L("Haste: %d Wertung (%.1f%%). Zauberzeiten gerade durch %s verfälscht, ohne Proc / Bloodlust prüfen."),
            haste, haste / M.DRU_OWL_HASTE_PER_PCT, distort.name)
    elseif wrath > 0 then
        lines[#lines + 1] = string.format(L("Haste: %d Wertung (%.1f%%). %s %.2fs, %s %.2fs."), haste, haste / M.DRU_OWL_HASTE_PER_PCT,
            Name("wrath") or "?", wrath, Name("starfire") or "?", sfire)
        -- Nature's Grace (+20 % haste proc): Wrath reaches the 1.0 s global cooldown floor when its cast time is 1.2 s or less
        local ng = SN(M.DRU_OWL_NATURES_GRACE) or "?"
        local target = M.DRU_OWL_GCD_MIN * M.DRU_OWL_NG_HASTE
        if wrath <= target + 0.005 then
            lines[#lines + 1] = string.format(L("%s: %s erreicht den Boden von %.1fs, mehr Haste bringt dem Zauber nichts (Starfire profitiert weiter)."), ng, Name("wrath") or "?", M.DRU_OWL_GCD_MIN)
        else
            local missing = math.ceil((wrath / target - 1) * (M.DRU_OWL_HASTE_PER_PCT * 100 + haste))
            lines[#lines + 1] = string.format(L("%s: bis %s auf %.1fs fehlen noch %d Wertung."), ng, Name("wrath") or "?", M.DRU_OWL_GCD_MIN, missing)
        end
    end
    return lines
end

function M.DruOwlStatusLines()
    local c = M.cfg
    return { string.format(L("Eule-Hinweise: Innervieren %s (unter %d%% Mana)   Starfall %s   Naturgewalt %s   Taifun %s"),
        c.druOwlInnervate and L("AN") or L("AUS"), tonumber(c.druOwlInnervateMana) or 20, c.druOwlStarfall and L("AN") or L("AUS"),
        c.druOwlFon and L("AN") or L("AUS"), c.druOwlTyphoon and L("AN") or L("AUS")) }
end

-- -----------------------------------------------------------------------------------------------
-- Options
-- -----------------------------------------------------------------------------------------------
M.CLASS_OPTIONS.druidOwl = { type = "group", name = LF("Eule: Rotation"), order = 2.3, hidden = function() return M.CLASS ~= "DRUID" end,
    get = function(info) return M.cfg[info[#info]] end, set = function(info, v) M.cfg[info[#info]] = v end, args = {
    druOwlInnervate = { type = "toggle", name = LF("Innervieren-Hinweis bei wenig Mana"), order = 1, width = "full" },
    druOwlInnervateMana = { type = "range", name = LF("Innervieren unter Mana (%)"), order = 2, min = 5, max = 60, step = 5,
        disabled = function() return not M.cfg.druOwlInnervate end },
    druOwlStarfall = { type = "toggle", name = LF("Starfall als Hinweis"), order = 3, width = "full" },
    druOwlFon = { type = "toggle", name = LF("Naturgewalt als Hinweis"), order = 4, width = "full" },
    druOwlTyphoon = { type = "toggle", name = LF("Taifun beim Laufen (stößt das Ziel zurück)"), order = 5, width = "full" },
    status = { type = "description", order = 99, fontSize = "medium", name = function()
        local lines = M.DruOwlStatusLines()
        for _, l in ipairs(M.DruOwlStatLines()) do lines[#lines + 1] = l end
        return table.concat(lines, "\n")
    end },
} }

-- -----------------------------------------------------------------------------------------------
-- Slash commands (called by M.Dru.Slash for everything but /ch rota)
-- -----------------------------------------------------------------------------------------------
function M.DruOwlSlash(cmd, a)
    if cmd == "eule" or cmd == "owl" or cmd == "mondkin" or cmd == "moonkin" then
        for _, l in ipairs(M.DruStatusLines()) do print(l) end
        for _, l in ipairs(M.DruOwlStatusLines()) do print(l) end
        for _, l in ipairs(M.DruOwlStatLines()) do print(l) end
        return true
    end
end

function M.DruOwlSlashHelp()
    print(L("/ch eule - Status der Eulenrota, Treffer- und Haste-Hinweise"))
end
