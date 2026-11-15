-- ClassHelper: Druid bear (Feral Combat tank) recommendation, single target and AoE.
--
-- Contract (called by M.Dru.Update every 0.1 s while the bear bar is shown):
--   M.DruBearReco(S) -> key, urgent, note, prep
--     S    = M.DruState(now): now, rota, inBear, inCombat, targetOK, targetHpPct, hpPct, hpMax, rage, buffs
--            (berserk, sinst, bark, frenz, enrage: true while up), mangleUp / mangleRemain, ffUp, lacStacks /
--            lacRemain (own Lacerate), maulQueued, attackers, aoe
--     key  = a button key of M.ROTA_SETS.bear (croar, growl, sinst, bark, frenz, enrage, ff, mangle, lacerate,
--            berserk, maul, swipe, bash) or nil (no glow, one-button idle)
--     urgent = red glow instead of green; note = text for the info line; prep = show blue "not yet"
--   M.DruCombatLog(...) gets every combat log event (3.3.5 layout) while the bear bar is active.
--
-- Priority: defensives (M.DruDefensiveReco) > Challenging Roar / Growl (M.DruTauntReco) > rotation.
-- Rotation (single target, SimulationCraft 2010 bear list and the guides of that time):
--   Enrage before the pull (out of combat) > Faerie Fire (Feral) while its debuff is missing >
--   Mangle (Bear) while the Mangle debuff is missing or ends within 0.5 s > Lacerate below 5 stacks or
--   with 6.9 s or less left > Berserk (hint, optional) > Mangle on cooldown > Faerie Fire (Feral) on
--   cooldown > Maul at rage excess (not while Mangle is due within the next GCD) > Swipe at rage excess
--   with 5 Lacerate stacks > the ability that comes off cooldown next (blue).
-- AoE (option, or automatically with 3 or more enemies hitting you): the same start, then Berserk >
--   Mangle on cooldown > Maul at rage excess (it hits a second target; off the GCD, so Swipe follows
--   while it is queued) > Swipe (rage threshold, before the Lacerate upkeep) > Lacerate upkeep >
--   Faerie Fire on cooldown.
-- Readiness = known, usable (IsUsableSpell: rage), in range where the spell has one, and its cooldown
-- (the GCD ignored, like M.KnownReady for the Mage) ends within M.DRU_LOOKAHEAD s; the button stays
-- blue until it is really clickable, so the glow doesn't jump to a lower spell for 0.3 s.
-- Debuffs: Mangle counts from any source (also Trauma), Faerie Fire (Feral) from any source (also the
-- Balance version), Lacerate only my own. Names only ever come from GetSpellInfo(id).
local M = select(2, ...).M
if not M then return end
local L, E, LF = M.L, M.L_EN, M.LF
local ID = M.DRU_ID
local D = M.Dru
local SN = M.DruSN
local DEF = M.DEFAULTS.profile

-- -----------------------------------------------------------------------------------------------
-- Constants (everything a threshold; the user-facing ones are settings below)
-- -----------------------------------------------------------------------------------------------
M.DRU_LOOKAHEAD = 0.3          -- a spell ready within this many seconds still counts as "next"
M.DRU_MANGLE_REFRESH = 0.5     -- Mangle debuff left: renew (SimC: <= 0.5 s)
M.DRU_LACERATE_MAX = 5         -- stacks to keep
M.DRU_LACERATE_REFRESH = 6.9   -- Lacerate left: renew before it falls off (SimC: <= 6.9 s)
M.DRU_MANGLE_GUARD = 1.5       -- no Maul while Mangle comes off cooldown within this long (one GCD)
M.DRU_TARGET_STABLE = 0.5      -- the mob's target must be the same this long before Growl
M.DRU_TAUNT_SETTLE = 1.5       -- after a Growl cast: no further Growl this long (the mob's target updates)
M.DRU_TAUNT_SOON = 2.0         -- Growl wanted but on cooldown: shown blue when it is ready within this long
M.DRU_TRACK_WINDOW = 4         -- a hostile hit counts as "attacking" for this many seconds
M.DRU_DMG_WINDOW = 4           -- incoming damage window for the Barkskin burst rule (seconds)
M.DRU_BURST_PCT = 25           -- Barkskin when this share of max health arrived within the window
M.DRU_HOSTILE, M.DRU_FRIENDLY = 0x40, 0x10 -- combat log flags: reaction hostile / friendly

-- Settings (profile)
DEF.druAoeMode = "auto"        -- "auto" (druAoeCount enemies hit me), "on", "off"
DEF.druAoeCount = 3
DEF.druMaulRage = 40           -- Maul at this rage or more
DEF.druSwipeRage = 30          -- Swipe at this rage or more
DEF.druBerserk = true          -- Berserk as a hint
DEF.druEnrage = true           -- Enrage before the pull
DEF.druBash = false            -- Bash on a casting target (off: needs attention to be useful)
DEF.druDef = true              -- defensive hints
DEF.druDefSIPct = 35           -- Survival Instincts below this health (%)
DEF.druDefFRPct = 45           -- Frenzied Regeneration below this health (%) with enough rage
DEF.druDefFRRage = 30
DEF.druDefBarkPct = 70         -- Barkskin below this health (%) while taking damage
DEF.druTaunt = true            -- Growl / Challenging Roar hints
DEF.druRoarCount = 2           -- Challenging Roar when this many enemies attack someone else

-- -----------------------------------------------------------------------------------------------
-- Texts
-- -----------------------------------------------------------------------------------------------
E["Bär: Rotation"] = "Bear: rotation"
E["Bär: Verteidigung und Spott"] = "Bear: defensives and taunt"
E["AoE-Modus"] = "AoE mode"
E["Automatisch: AoE, wenn mindestens so viele Gegner dich angreifen (Prankenhieb vor der Aufschlitzen-Pflege, Zermalmen auf mehrere Ziele)."] =
    "Automatic: AoE when at least this many enemies attack you (Swipe before the Lacerate upkeep, Maul on several targets)."
E["automatisch"] = "automatic"
E["Gegner für den automatischen AoE-Modus"] = "Enemies for automatic AoE mode"
E["%s ab Wut"] = "%s from rage"
E["Berserker als Hinweis"] = "Berserk as a hint"
E["Wutanfall vor dem Pull (nicht im Kampf)"] = "Enrage before the pull (not in combat)"
E["Hieb auf wirkendes Ziel (Unterbrechung)"] = "Bash on a casting target (interrupt)"
E["Verteidigungs-Hinweise"] = "Defensive hints"
E["%s bei Leben unter (%%)"] = "%s below health (%%)"
E["%s: Wut mindestens"] = "%s: rage at least"
E["Spott-Hinweise"] = "Taunt hints"
E["Knurren, wenn das Ziel jemand anderen angreift und du es nicht tankst; Herausforderndes Gebrüll, wenn mehrere Gegner andere angreifen. Bei einem Off-Tank-Einsatz ausschalten."] =
    "Growl when the target attacks someone else and you aren't tanking it; Challenging Roar when several enemies attack others. Turn it off when you off-tank."
E["Herausforderndes Gebrüll ab Gegnern"] = "Challenging Roar from enemies"
E["Pull: %s"] = "Pull: %s"
E["Rota: %s"] = "Rotation: %s"
E["AoE: %s"] = "AoE: %s"
E["Nächste: %s"] = "Next: %s"
E["Debuff fehlt: %s"] = "Debuff missing: %s"
E["Erneuern: %s (%.1fs)"] = "Renew: %s (%.1fs)"
E["Stapel aufbauen: %s (%d/5)"] = "Build stacks: %s (%d/5)"
E["Aufschlitzen erneuern: %s (%.1fs)"] = "Refresh Lacerate: %s (%.1fs)"
E["Cooldown bereit: %s"] = "Cooldown ready: %s"
E["Wut %d: %s"] = "Rage %d: %s"
E["Wutanfall vor dem Pull: %s (senkt die Rüstung)"] = "Enrage before the pull: %s (lowers armor)"
E["Leben %d%%: %s"] = "Health %d%%: %s"
E["Schaden %d%% in %ds: %s"] = "Damage %d%% in %ds: %s"
E["Aggro verloren: %s greift %s an"] = "Aggro lost: %s attacks %s"
E["Aggro verloren an %d Zielen: %s"] = "Aggro lost on %d targets: %s"
E["Unterbrechen: %s"] = "Interrupt: %s"
E["ClassHelper: AoE-Modus: %s"] = "ClassHelper: AoE mode: %s"
E["ClassHelper: Spott-Hinweise %s"] = "ClassHelper: taunt hints %s"
E["ClassHelper: Zermalmen ab Wut %d"] = "ClassHelper: Maul from rage %d"
E["AN"] = "ON"
E["AUS"] = "OFF"
E["/ch aoe auto|an|aus - AoE-Modus der Bärenrota"] = "/ch aoe auto|on|off - AoE mode of the bear rotation"
E["/ch spott an|aus - Spott-Hinweise (Knurren, Herausforderndes Gebrüll)"] = "/ch taunt on|off - taunt hints (Growl, Challenging Roar)"
E["/ch zermalmen 20-100 - Zermalmen ab dieser Wut"] = "/ch maul 20-100 - Maul from this rage"
E["/ch baer - Status der Bärenrota"] = "/ch bear - status of the bear rotation"
E["AoE-Modus: %s (%d Gegner greifen dich an)   Zermalmen ab Wut %d   Prankenhieb ab Wut %d"] =
    "AoE mode: %s (%d enemies attack you)   Maul from rage %d   Swipe from rage %d"
E["Spott-Hinweise: %s   Verteidigung: %s"] = "Taunt hints: %s   Defensives: %s"

-- -----------------------------------------------------------------------------------------------
-- Cooldowns, readiness
-- -----------------------------------------------------------------------------------------------
local function Name(key) return SN(ID[key]) end

-- Cooldown left (s), the GCD ignored; 999 = unknown / not castable. Right after its own cast a spell
-- is not ready for M.JUST_CAST s (the client briefly reports only the GCD then).
local function CD(key, now)
    local name = Name(key)
    if not name or not M.DruKnows(key) then return 999 end
    local start, duration, enabled = GetSpellCooldown(name)
    if not start or enabled == 0 then return 999 end
    local remain = 0
    if start > 0 and duration > M.GCD_MAX then remain = math.max(start + duration - now, 0) end
    local since = now - (M.lastCastAt[name] or -100)
    if since >= 0 and since < M.JUST_CAST then remain = math.max(remain, M.JUST_CAST - since) end
    return remain
end
M.DruCD = CD

local function Usable(key)
    if not IsUsableSpell then return true end
    return IsUsableSpell(Name(key)) and true or false
end

-- In range of the unit (spells without a range or an unknown answer count as in range).
local function InRange(key, unit)
    if not unit or not IsSpellInRange then return true end
    return IsSpellInRange(Name(key), unit) ~= 0
end

-- Cooldown left when the spell is otherwise castable now (known, usable, in range), else nil.
local function Avail(S, key, unit)
    local cd = CD(key, S.now)
    if cd >= 999 or not Usable(key) or not InRange(key, unit) then return nil end
    return cd
end

local function Ready(S, key, unit)
    local cd = Avail(S, key, unit)
    return cd ~= nil and cd <= M.DRU_LOOKAHEAD
end

-- -----------------------------------------------------------------------------------------------
-- Auras: one scan per update of the target's debuffs and my own buffs, by spell ID and by name
-- -----------------------------------------------------------------------------------------------
M.DRU_DEBUFF = {
    mangle = { 33878, 33986, 33987, 48564, 33876, 33982, 33983, 48565, 48566, 33917, 46856, 46857 }, -- Mangle (Bear/Cat), Trauma
    ff = { 16857, 770 },                                                                              -- Faerie Fire (Feral), Faerie Fire
    lacerate = { 48568, 48567, 33745 },
}
M.DRU_BUFF = { berserk = { 50334 }, sinst = { 61336 }, bark = { 22812 }, frenz = { 22842 }, enrage = { 5229 } }

local scan = { at = nil, t = { byId = {}, byName = {} }, p = { byId = {}, byName = {} } }
local function ScanUnit(unit, func, st, now)
    wipe(st.byId); wipe(st.byName)
    for i = 1, 40 do
        local n, _, _, count, _, _, expires, caster, _, _, spellId = func(unit, i)
        if not n then break end
        local e = { name = n, count = count or 0, caster = caster, spellId = spellId,
            remain = (expires and expires > 0) and math.max(expires - now, 0) or 999 }
        local old = spellId and st.byId[spellId]
        if spellId and (not old or (caster == "player" and old.caster ~= "player")) then st.byId[spellId] = e end
        old = st.byName[n]
        if not old or (caster == "player" and old.caster ~= "player") then st.byName[n] = e end
    end
end
function M.DruScan(now)
    now = now or GetTime()
    if scan.at ~= now then
        scan.at = now
        ScanUnit("target", UnitDebuff, scan.t, now)
        ScanUnit("player", UnitBuff, scan.p, now)
    end
    return scan
end
function D.UNIT_AURA(unit) if unit == "target" or unit == "player" then scan.at = nil end end
function D.PLAYER_TARGET_CHANGED() scan.at = nil end

local keyCache = {}
local function Keys(list)
    local k = keyCache[list]
    if not k then
        k = { names = {} }
        for _, id in ipairs(list) do local n = SN(id); if n then k.names[#k.names + 1] = n end end
        keyCache[list] = k
    end
    return k
end
-- Aura entry from the scan by any of the IDs or their names; mine = only my own (caster "player").
local function Find(list, st, mine)
    for _, id in ipairs(list) do
        local e = st.byId[id]
        if e and (not mine or e.caster == "player") then return e end
    end
    for _, n in ipairs(Keys(list).names) do
        local e = st.byName[n]
        if e and (not mine or e.caster == "player") then return e end
    end
end

-- -----------------------------------------------------------------------------------------------
-- Combat log tracking: who attacks me, who attacks someone else, incoming damage
-- -----------------------------------------------------------------------------------------------
-- T.me[guid] = last hostile hit on me, T.loose[guid] = last hostile hit on another friendly unit,
-- T.dmg = { { at, amount } } of the damage I took. Reset on combat end and death.
M.druTrack = { me = {}, loose = {}, dmg = {} }
function M.DruTrackReset()
    local T = M.druTrack
    T.me, T.loose, T.dmg = {}, {}, {}
    T.tgtGuid, T.tgtSince = nil, nil
end

local function Flag(flags, bit) return flags ~= nil and math.floor(flags / bit) % 2 == 1 end
local HIT = { SWING_DAMAGE = 1, SWING_MISSED = 1, SPELL_DAMAGE = 2, SPELL_MISSED = 2, RANGE_DAMAGE = 2, RANGE_MISSED = 2 }

-- 3.3.5: timestamp, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, then the event's own
-- parameters (SWING_DAMAGE: amount; SPELL_DAMAGE / RANGE_DAMAGE: spellId, spellName, school, amount).
function M.DruCombatLog(_, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, a1, a2, a3, a4)
    if type(event) ~= "string" then return end
    local T = M.druTrack
    if event == "UNIT_DIED" then
        if dstGUID then T.me[dstGUID] = nil; T.loose[dstGUID] = nil end
        return
    end
    local kind = HIT[event]
    local periodic = event == "SPELL_PERIODIC_DAMAGE"
    if not kind and not periodic then return end
    if not Flag(srcFlags, M.DRU_HOSTILE) then return end
    local me = UnitGUID("player")
    local now = GetTime()
    if dstGUID == me then
        if kind then T.me[srcGUID] = now end
        local amount
        if event == "SWING_DAMAGE" then amount = a1
        elseif event == "SPELL_DAMAGE" or event == "RANGE_DAMAGE" or periodic then amount = a4 end
        if tonumber(amount) and amount > 0 then
            local d = T.dmg
            d[#d + 1] = { at = now, amount = amount }
            while #d > 60 or (d[1] and now - d[1].at > M.DRU_DMG_WINDOW) do table.remove(d, 1) end
        end
    elseif kind and Flag(dstFlags, M.DRU_FRIENDLY) then
        T.loose[srcGUID] = now
    end
end

-- Hostile units that hit me within the window (pruned as it counts).
function M.DruAttackers(now)
    local n = 0
    for guid, at in pairs(M.druTrack.me) do
        if now - at <= M.DRU_TRACK_WINDOW then n = n + 1 else M.druTrack.me[guid] = nil end
    end
    return n
end

-- Hostile units that hit another friendly unit within the window and have not hit me since.
function M.DruLoose(now)
    local T, n = M.druTrack, 0
    for guid, at in pairs(T.loose) do
        if now - at > M.DRU_TRACK_WINDOW then T.loose[guid] = nil
        elseif (T.me[guid] or -1e9) < at then n = n + 1 end
    end
    return n
end

-- Damage taken in the window as a share of max health, and whether any came in.
function M.DruIncoming(now)
    local sum, any = 0, false
    for _, e in ipairs(M.druTrack.dmg) do
        if now - e.at <= M.DRU_DMG_WINDOW then sum = sum + e.amount; any = true end
    end
    local max = math.max(UnitHealthMax("player") or 1, 1)
    return sum / max * 100, any
end

function D.COMBAT_LOG_EVENT_UNFILTERED(...)
    if M.activeRota == "bear" then M.DruCombatLog(...) end
end
function D.PLAYER_REGEN_ENABLED() M.DruTrackReset() end
D.PLAYER_DEAD = D.PLAYER_REGEN_ENABLED

-- -----------------------------------------------------------------------------------------------
-- State
-- -----------------------------------------------------------------------------------------------
function M.DruAoeOn(now)
    local mode = M.cfg.druAoeMode
    local n = M.DruAttackers(now)
    if mode == "on" then return true, n end
    if mode == "off" then return false, n end
    return n >= (tonumber(M.cfg.druAoeCount) or 3), n
end

function M.DruState(now)
    now = now or GetTime()
    local cfg = M.cfg
    local S = { now = now, rota = M.activeRota, inBear = D.InBear() }
    S.inCombat = UnitAffectingCombat("player") and true or false
    S.targetOK = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target") and true or false
    S.targetHpPct = S.targetOK and (UnitHealth("target") / math.max(UnitHealthMax("target") or 1, 1) * 100) or 100
    S.hpMax = math.max(UnitHealthMax("player") or 1, 1)
    S.hpPct = UnitHealth("player") / S.hpMax * 100
    S.rage = UnitPower("player", 1) or 0
    local sc = M.DruScan(now)
    S.buffs = {}
    for key, list in pairs(M.DRU_BUFF) do S.buffs[key] = Find(list, sc.p) ~= nil end
    if S.targetOK then
        local m = Find(M.DRU_DEBUFF.mangle, sc.t)
        S.mangleUp, S.mangleRemain = m ~= nil, m and m.remain or 0
        S.ffUp = Find(M.DRU_DEBUFF.ff, sc.t) ~= nil
        local lac = Find(M.DRU_DEBUFF.lacerate, sc.t, true)
        S.lacStacks, S.lacRemain = lac and math.max(lac.count, 1) or 0, lac and lac.remain or 0
    else
        S.mangleUp, S.mangleRemain, S.ffUp, S.lacStacks, S.lacRemain = false, 0, false, 0, 0
    end
    S.maulQueued = IsCurrentSpell and Name("maul") and IsCurrentSpell(Name("maul")) and true or false
    S.aoe, S.attackers = M.DruAoeOn(now)
    return S
end

-- -----------------------------------------------------------------------------------------------
-- Defensive slot
-- -----------------------------------------------------------------------------------------------
function M.DruDefensiveReco(S)
    local cfg = M.cfg
    if not cfg.druDef or not S.inCombat then return nil end
    local hp = math.floor(S.hpPct + 0.5)
    local function hpNote(key) return string.format(L("Leben %d%%: %s"), hp, Name(key) or "?") end
    if S.hpPct <= (tonumber(cfg.druDefSIPct) or 35) and not S.buffs.sinst and Ready(S, "sinst") then
        return "sinst", true, hpNote("sinst")
    end
    if S.hpPct <= (tonumber(cfg.druDefFRPct) or 45) and S.rage >= (tonumber(cfg.druDefFRRage) or 30)
        and not S.buffs.frenz and Ready(S, "frenz") then
        return "frenz", true, hpNote("frenz")
    end
    if not S.buffs.bark and Ready(S, "bark") then
        local burst, took = M.DruIncoming(S.now)
        if burst >= M.DRU_BURST_PCT then
            return "bark", false, string.format(L("Schaden %d%% in %ds: %s"), math.floor(burst + 0.5), M.DRU_DMG_WINDOW, Name("bark") or "?")
        end
        if took and S.hpPct <= (tonumber(cfg.druDefBarkPct) or 70) then return "bark", false, hpNote("bark") end
    end
end

-- -----------------------------------------------------------------------------------------------
-- Taunt slot: Challenging Roar (several enemies on others), Growl (the target on someone else)
-- -----------------------------------------------------------------------------------------------
function M.DruTauntReco(S)
    local cfg = M.cfg
    if not cfg.druTaunt or not S.inCombat then return nil end
    local T = M.druTrack
    local loose = M.DruLoose(S.now)
    if loose >= (tonumber(cfg.druRoarCount) or 2) and Ready(S, "croar")
        and S.now - (M.lastCastAt[Name("croar") or ""] or -100) >= M.DRU_TAUNT_SETTLE then
        return "croar", true, string.format(L("Aggro verloren an %d Zielen: %s"), loose, Name("croar") or "?")
    end
    if not S.targetOK or not UnitAffectingCombat("target") then T.tgtGuid = nil; return nil end
    local tt = "targettarget"
    if not UnitExists(tt) or UnitIsUnit(tt, "player") or not UnitIsPlayer(tt) then T.tgtGuid = nil; return nil end
    if UnitDetailedThreatSituation and UnitDetailedThreatSituation("player", "target") then return nil end
    local g = UnitGUID(tt)
    if g ~= T.tgtGuid then T.tgtGuid, T.tgtSince = g, S.now end
    if S.now - (T.tgtSince or S.now) < M.DRU_TARGET_STABLE then return nil end -- a brief target flip
    if S.now - (M.lastCastAt[Name("growl") or ""] or -100) < M.DRU_TAUNT_SETTLE then return nil end -- the mob is turning
    local cd = Avail(S, "growl", "target")
    if not cd then return nil end
    local note = string.format(L("Aggro verloren: %s greift %s an"), UnitName("target") or "?", UnitName(tt) or "?")
    if cd <= M.DRU_LOOKAHEAD then return "growl", true, note end
    if cd <= M.DRU_TAUNT_SOON then return "growl", false, note, true end
end

-- -----------------------------------------------------------------------------------------------
-- Rotation
-- -----------------------------------------------------------------------------------------------
local function Note(fmt, key) return string.format(L(fmt), Name(key) or "?") end

local function Lacerate(S)
    if S.lacStacks >= M.DRU_LACERATE_MAX and S.lacRemain > M.DRU_LACERATE_REFRESH then return nil end
    if not Ready(S, "lacerate", "target") then return nil end
    if S.lacStacks < M.DRU_LACERATE_MAX then
        return "lacerate", false, string.format(L("Stapel aufbauen: %s (%d/5)"), Name("lacerate") or "?", S.lacStacks)
    end
    return "lacerate", false, string.format(L("Aufschlitzen erneuern: %s (%.1fs)"), Name("lacerate") or "?", S.lacRemain)
end

local function Berserk(S)
    if M.cfg.druBerserk and S.inCombat and not S.buffs.berserk and Ready(S, "berserk") then
        return "berserk", false, Note("Cooldown bereit: %s", "berserk")
    end
end

local function MangleCd(S)
    if Ready(S, "mangle", "target") then return "mangle", false, Note(S.aoe and "AoE: %s" or "Rota: %s", "mangle") end
end

local function FFCd(S)
    if Ready(S, "ff", "target") then return "ff", false, Note(S.aoe and "AoE: %s" or "Rota: %s", "ff") end
end

local function Maul(S)
    if S.rage < (tonumber(M.cfg.druMaulRage) or 40) or S.maulQueued then return nil end
    if CD("mangle", S.now) <= M.DRU_MANGLE_GUARD then return nil end -- Mangle is due: it gets the rage
    if Ready(S, "maul", "target") then return "maul", false, string.format(L("Wut %d: %s"), S.rage, Name("maul") or "?") end
end

-- Swipe: single target only at full Lacerate stacks (the upkeep comes first), AoE at the rage threshold.
local function Swipe(S)
    if S.rage < (tonumber(M.cfg.druSwipeRage) or 30) then return nil end
    if not S.aoe and S.lacStacks < M.DRU_LACERATE_MAX then return nil end
    if Ready(S, "swipe") then return "swipe", false, Note(S.aoe and "AoE: %s" or "Rota: %s", "swipe") end
end

M.DRU_ORDER = { Lacerate, Berserk, MangleCd, FFCd, Maul, Swipe }
M.DRU_ORDER_AOE = { Berserk, MangleCd, Maul, Swipe, Lacerate, FFCd }

-- Bash on a casting target (3.3.5: UnitCastingInfo returns no spell ID; the 9th value is "not interruptible").
local function BashReco(S)
    if not M.cfg.druBash or not S.targetOK then return nil end
    local name, _, _, _, _, _, _, _, notInterruptible = UnitCastingInfo("target")
    if not name or notInterruptible then return nil end
    if Ready(S, "bash", "target") then return "bash", false, Note("Unterbrechen: %s", "bash") end
end

function M.DruBearRotation(S)
    local cfg = M.cfg
    -- Enrage before the pull: out of combat, with a hostile target
    if not S.inCombat and cfg.druEnrage and S.targetOK and not S.buffs.enrage and Ready(S, "enrage") then
        return "enrage", false, Note("Wutanfall vor dem Pull: %s (senkt die Rüstung)", "enrage")
    end
    if not S.targetOK then return nil end
    -- 1) Faerie Fire (Feral) while its debuff is missing
    if not S.ffUp and Ready(S, "ff", "target") then
        return "ff", false, Note(S.inCombat and "Debuff fehlt: %s" or "Pull: %s", "ff")
    end
    -- 2) Mangle while its debuff is missing or about to fall off
    if (not S.mangleUp or S.mangleRemain <= M.DRU_MANGLE_REFRESH) and Ready(S, "mangle", "target") then
        if S.mangleUp then
            return "mangle", false, string.format(L("Erneuern: %s (%.1fs)"), Name("mangle") or "?", S.mangleRemain)
        end
        return "mangle", false, Note("Debuff fehlt: %s", "mangle")
    end
    -- 3) interrupt (optional), then the priority list
    local k, u, n = BashReco(S)
    if k then return k, u, n end
    for _, f in ipairs(S.aoe and M.DRU_ORDER_AOE or M.DRU_ORDER) do
        k, u, n = f(S)
        if k then return k, u, n end
    end
    -- nothing ready: the one that comes off cooldown next (blue until it is)
    local soonKey, soonCd = nil, 999
    for _, key in ipairs({ "mangle", "ff" }) do
        local cd = Avail(S, key, "target")
        if cd and cd < soonCd then soonKey, soonCd = key, cd end
    end
    if soonKey then return soonKey, false, Note("Nächste: %s", soonKey) end
end

-- defensive slot > taunt slot > rotation; the info line shows the taunt reason next to the rotation note
function M.DruBearReco(S)
    local key, urgent, note, prep = M.DruDefensiveReco(S)
    if key then return key, urgent, note end
    local tkey, turgent, tnote, tprep = M.DruTauntReco(S)
    key, urgent, note, prep = M.DruBearRotation(S)
    if tkey then
        if note then tnote = tnote .. " | " .. note end
        return tkey, turgent, tnote, tprep
    end
    return key, urgent, note, prep
end

function M.DruInfoText(S, note)
    local aoe = S.aoe and "  |cffffaa00AoE|r" or ""
    local lac = S.targetOK and string.format("  %s: %d/%d", L("Stapel"), S.lacStacks or 0, M.DRU_LACERATE_MAX) or ""
    return string.format("%s  %s: %d%s%s  %s", D.RotaName(S.rota), L("Wut"), S.rage or 0, lac, aoe, note or "")
end

-- -----------------------------------------------------------------------------------------------
-- Options
-- -----------------------------------------------------------------------------------------------
local function hidden() return M.CLASS ~= "DRUID" end
local function rage(order, minV, maxV)
    return { type = "range", order = order, min = minV, max = maxV, step = 5 }
end

M.CLASS_OPTIONS.druidBear = { type = "group", name = LF("Bär: Rotation"), order = 2.1, hidden = hidden,
    get = function(info) return M.cfg[info[#info]] end, set = function(info, v) M.cfg[info[#info]] = v end, args = {
    druAoeMode = { type = "select", name = LF("AoE-Modus"), order = 1,
        desc = LF("Automatisch: AoE, wenn mindestens so viele Gegner dich angreifen (Prankenhieb vor der Aufschlitzen-Pflege, Zermalmen auf mehrere Ziele)."),
        values = function() return { auto = L("automatisch"), on = L("AN"), off = L("AUS") } end },
    druAoeCount = { type = "range", name = LF("Gegner für den automatischen AoE-Modus"), order = 2, min = 2, max = 8, step = 1,
        disabled = function() return M.cfg.druAoeMode ~= "auto" end },
    druMaulRage = rage(3, 20, 100),
    druSwipeRage = rage(4, 15, 80),
    druBerserk = { type = "toggle", name = LF("Berserker als Hinweis"), order = 5, width = "full" },
    druEnrage = { type = "toggle", name = LF("Wutanfall vor dem Pull (nicht im Kampf)"), order = 6, width = "full" },
    druBash = { type = "toggle", name = LF("Hieb auf wirkendes Ziel (Unterbrechung)"), order = 7, width = "full" },
} }
M.CLASS_OPTIONS.druidBear.args.druMaulRage.name = function() return string.format(L("%s ab Wut"), SN(ID.maul) or "?") end
M.CLASS_OPTIONS.druidBear.args.druSwipeRage.name = function() return string.format(L("%s ab Wut"), SN(ID.swipe) or "?") end

M.CLASS_OPTIONS.druidBearDef = { type = "group", name = LF("Bär: Verteidigung und Spott"), order = 2.2, hidden = hidden,
    get = function(info) return M.cfg[info[#info]] end, set = function(info, v) M.cfg[info[#info]] = v end, args = {
    druDef = { type = "toggle", name = LF("Verteidigungs-Hinweise"), order = 1, width = "full" },
    druDefSIPct = { type = "range", order = 2, min = 5, max = 60, step = 1, disabled = function() return not M.cfg.druDef end,
        name = function() return string.format(L("%s bei Leben unter (%%)"), SN(ID.sinst) or "?") end },
    druDefFRPct = { type = "range", order = 3, min = 5, max = 70, step = 1, disabled = function() return not M.cfg.druDef end,
        name = function() return string.format(L("%s bei Leben unter (%%)"), SN(ID.frenz) or "?") end },
    druDefFRRage = { type = "range", order = 4, min = 10, max = 100, step = 5, disabled = function() return not M.cfg.druDef end,
        name = function() return string.format(L("%s: Wut mindestens"), SN(ID.frenz) or "?") end },
    druDefBarkPct = { type = "range", order = 5, min = 20, max = 100, step = 1, disabled = function() return not M.cfg.druDef end,
        name = function() return string.format(L("%s bei Leben unter (%%)"), SN(ID.bark) or "?") end },
    druTaunt = { type = "toggle", name = LF("Spott-Hinweise"), order = 10, width = "full",
        desc = LF("Knurren, wenn das Ziel jemand anderen angreift und du es nicht tankst; Herausforderndes Gebrüll, wenn mehrere Gegner andere angreifen. Bei einem Off-Tank-Einsatz ausschalten.") },
    druRoarCount = { type = "range", name = LF("Herausforderndes Gebrüll ab Gegnern"), order = 11, min = 2, max = 8, step = 1,
        disabled = function() return not M.cfg.druTaunt end },
} }

-- -----------------------------------------------------------------------------------------------
-- Slash commands (called by M.Dru.Slash for everything but /ch rota)
-- -----------------------------------------------------------------------------------------------
local function OnOff(a)
    if a == "an" or a == "on" then return true elseif a == "aus" or a == "off" then return false end
end

function M.DruBearStatusLines()
    local on, n = M.DruAoeOn(GetTime())
    local mode = M.cfg.druAoeMode
    local cfg = M.cfg
    return {
        string.format(L("AoE-Modus: %s (%d Gegner greifen dich an)   Zermalmen ab Wut %d   Prankenhieb ab Wut %d"),
            (mode == "auto" and L("automatisch") or (mode == "on" and L("AN") or L("AUS"))) .. (on and " *" or ""), n,
            tonumber(cfg.druMaulRage) or 40, tonumber(cfg.druSwipeRage) or 30),
        string.format(L("Spott-Hinweise: %s   Verteidigung: %s"), cfg.druTaunt and L("AN") or L("AUS"), cfg.druDef and L("AN") or L("AUS")),
    }
end

function M.DruBearSlash(cmd, a)
    local cfg = M.cfg
    if cmd == "aoe" then
        local v = OnOff(a)
        local unknown = false
        if v == true then cfg.druAoeMode = "on" elseif v == false then cfg.druAoeMode = "off"
        elseif a == "auto" then cfg.druAoeMode = "auto"
        elseif a == "" then cfg.druAoeMode = (cfg.druAoeMode == "on") and "off" or "on"
        else unknown = true end
        local m = cfg.druAoeMode
        print(string.format(L("ClassHelper: AoE-Modus: %s"), m == "auto" and L("automatisch") or (m == "on" and L("AN") or L("AUS"))))
        if unknown then print(L("/ch aoe auto|an|aus - AoE-Modus der Bärenrota")) end
        return true
    elseif cmd == "spott" or cmd == "taunt" then
        local v = OnOff(a)
        if v == nil then v = not cfg.druTaunt end
        cfg.druTaunt = v
        print(string.format(L("ClassHelper: Spott-Hinweise %s"), v and L("AN") or L("AUS")))
        return true
    elseif cmd == "zermalmen" or cmd == "maul" then
        local n = tonumber(a)
        if n then cfg.druMaulRage = math.max(20, math.min(100, math.floor(n))) end
        print(string.format(L("ClassHelper: Zermalmen ab Wut %d"), tonumber(cfg.druMaulRage) or 40))
        if not n then print(L("/ch zermalmen 20-100 - Zermalmen ab dieser Wut")) end
        return true
    elseif cmd == "baer" or cmd == "bear" or cmd == "druid" or cmd == "druide" then
        for _, l in ipairs(M.DruStatusLines()) do print(l) end
        for _, l in ipairs(M.DruBearStatusLines()) do print(l) end
        return true
    end
end

function M.DruBearSlashHelp()
    print(L("/ch aoe auto|an|aus - AoE-Modus der Bärenrota"))
    print(L("/ch spott an|aus - Spott-Hinweise (Knurren, Herausforderndes Gebrüll)"))
    print(L("/ch zermalmen 20-100 - Zermalmen ab dieser Wut"))
    print(L("/ch baer - Status der Bärenrota"))
end
