-- ClassHelper: Shadow Priest recommendation (single target and AoE), defensives, aggro, interrupt.
--
-- Contract (called by M.Pri.Update every 0.1 s while the Shadow bar is shown):
--   M.PriShadowReco(S) -> key, urgent, note, prep
--     S    = M.PriState(now): now, rota, inCombat, combatTime, targetOK, targetHpPct, hpPct, mana, manaPct,
--            moving, group, boss (target is a boss), formUp / ifireUp / fortUp / veUp, shieldUp, weakened,
--            weaving (Shadow Weaving stacks on the target), vtUp/vtRemain, swpUp/swpRemain, dpUp/dpRemain
--            (own DoTs), casting / channel (own), latency, engaged, aoe, threat, mbUse
--     key  = a button key of M.ROTA_SETS.shadow (form, ifire, fort, ve, fiend, vt, swp, dp, mb, swd, mf,
--            ms, cd, disp, pws, fade, silence, hymn) or nil (no glow, one-button idle)
--     urgent = red glow instead of green; note = text for the info line; prep = show blue "not yet"
--   M.PriCombatLog(...) gets every combat log event (3.3.5 layout) while the Shadow bar is active.
--
-- Order (SimulationCraft 3.3 shadow list, simc commit 906944d, plus the guides of that time):
--   emergencies first (Dispersion below the health threshold, Fade at the aggro threshold, Silence on an
--   interruptible cast, Power Word: Shield after damage) > buffs before the pull (Shadowform, Inner Fire,
--   Fortitude; Vampiric Embrace only on a boss) > Shadowfiend (15 s into the fight or below the mana
--   threshold) > Vampiric Touch (not up, or less left than its cast time plus latency) > Shadow Word: Pain
--   (from 5 Shadow Weaving stacks, then only while not up) > Devouring Plague (while not up) > Mind Blast
--   (rule below) > Shadow Word: Death (only while moving, or as a filler by setting) > Dispersion (low
--   mana, no Shadowfiend) > Mind Flay (AoE mode: Mind Sear). While moving only instants.
-- Differences to SimC, on purpose: Dispersion sits before the filler (the filler is always ready, so
--   SimC's last place would never be reached); Mind Flay is held until its 2nd tick when something else
--   becomes ready; Shadow Weaving is waited for at most PRI_SWP_WAIT s per target; SimC's spell_haste
--   gate for Mind Blast / Shadow Word: Death (global cooldown at its floor) is not implemented.
-- Mind Blast rule (setting priMindBlast): "immer" / "nie", or "auto": with T9 always; with the T10
--   4-piece normally without, unless there is no other mana recovery in the group (setting priManaReg
--   off = nobody else, so Mind Blast stays). Mind Blast is what triggers Vampiric Touch's Replenishment.
--   This rule is the owner's; SimC does not contain it (it casts Mind Blast with T9 and T10 alike).
-- Readiness = known, usable (mana), in range where the spell has one, and its cooldown (the GCD ignored)
-- ends within the wait tolerance (priWait, default 0.3 s); the button stays blue until it is really
-- clickable, so the glow doesn't jump to a lower spell for 0.3 s.
local M = select(2, ...).M
if not M then return end
local L, E, LF = M.L, M.L_EN, M.LF
local ID = M.PRI_ID
local P = M.Pri
local SN = M.PriSN
local DEF = M.DEFAULTS.profile

-- -----------------------------------------------------------------------------------------------
-- Constants (everything a threshold; the user-facing ones are settings below)
-- -----------------------------------------------------------------------------------------------
M.PRI_FIEND_TIME = 15        -- Shadowfiend after this many seconds of combat (SimC: current_time > 15)
M.PRI_SWP_WAIT = 12          -- Shadow Weaving not at 5 stacks after this long on one target: SW:P anyway
M.PRI_WEAVE_MAX = 5
M.PRI_FADE_URGENT = 95       -- aggro percent from which Fade is urgent (also status 2/3)
M.PRI_HYMN_MANA = 10         -- Hymn of Hope below this mana percent when Dispersion and Shadowfiend are not available
M.PRI_SWD_MIN_HP = 40        -- no Shadow Word: Death (backlash) below this health percent
M.PRI_DISP_HP_FIEND = 15     -- Fiend counts as active this many seconds after its cast
M.PRI_LAT_MAX = 0.4          -- latency allowance for the Vampiric Touch refresh never exceeds this
M.PRI_JUST_APPLIED = 0.5     -- a DoT cast this recently counts as up (its aura arrives a moment later)
M.PRI_TRACK_WINDOW = 4       -- a hostile hit counts as "engaged" for this many seconds
M.PRI_DMG_WINDOW = 4         -- incoming damage window for the Power Word: Shield burst rule (seconds)
M.PRI_KICK_MIN = 0.3         -- interrupt only when at least this much cast is left
M.PRI_HOSTILE, M.PRI_FRIENDLY = 0x40, 0x10 -- combat log flags: reaction hostile / friendly

-- Settings (profile)
DEF.priAoeMode = "auto"      -- "auto" (priAoeCount enemies engaged), "on", "off"
DEF.priAoeCount = 3
DEF.priMindBlast = "auto"    -- "auto", "always", "never"
DEF.priManaReg = false       -- another mana recovery source in the group (then T10 4-piece skips Mind Blast)
DEF.priSwdMode = "moving"    -- "moving" (only while moving), "filler" (also instead of Mind Flay), "off"
DEF.priFiendMode = "both"    -- "both" (15 s or mana), "time", "mana"
DEF.priFiendMana = 60
DEF.priDispMana = 25         -- Dispersion below this mana percent (no Shadowfiend available)
DEF.priWait = 0.3
DEF.priDef = true            -- defensive hints (Dispersion, Power Word: Shield)
DEF.priDispHP = 30           -- Dispersion below this health (%)
DEF.priShieldHP = 75         -- Power Word: Shield below this health (%) while taking damage
DEF.priShieldBurst = 15      -- ... or when this share of max health arrived within the window
DEF.priFade = true           -- Fade hint
DEF.priFadePct = 85          -- Fade from this threat percentage (scaled)
DEF.priKick = false          -- Silence on interruptible casts

-- -----------------------------------------------------------------------------------------------
-- Texts
-- -----------------------------------------------------------------------------------------------
E["Schatten: Rotation"] = "Shadow: rotation"
E["Schatten: Verteidigung und Aggro"] = "Shadow: defensives and aggro"
E["AoE-Modus"] = "AoE mode"
E["Automatisch: Gedankenexplosion statt Gedankenschinden, wenn mindestens so viele Gegner im Kampf sind (gezählt über das Kampflog: Gegner, die einen Spieler treffen)."] =
    "Automatic: Mind Sear instead of Mind Flay when at least this many enemies are fighting (counted from the combat log: enemies hitting a player)."
E["automatisch"] = "automatic"
E["Gegner für den automatischen AoE-Modus"] = "Enemies for automatic AoE mode"
E["Gedankenschlag"] = "Mind Blast"
E["Automatisch: mit T9 immer; mit dem T10-4-Set normalerweise ohne, außer niemand sonst gibt Mana zurück (Option unten). Mind Blast löst bei Vampirberührung das Auffüllen (Replenishment) aus."] =
    "Automatic: always with T9; with the T10 4-piece normally without, unless nobody else returns mana (option below). Mind Blast triggers Replenishment through Vampiric Touch."
E["immer"] = "always"
E["nie"] = "never"
E["Anderer Mana-Rückgewinner in der Gruppe"] = "Other mana recovery in the group"
E["An: jemand anderes sorgt für Replenishment/Mana (z. B. Vergeltungs-Paladin, Frost-Magier, Wiederherstellungs-Druide). Dann lässt das T10-4-Set Gedankenschlag weg. Aus: niemand sonst, Gedankenschlag bleibt."] =
    "On: someone else provides Replenishment/mana (e.g. Retribution paladin, Frost mage, Restoration druid). The T10 4-piece then skips Mind Blast. Off: nobody else, Mind Blast stays."
E["Schattenwort: Tod"] = "Shadow Word: Death"
E["nur beim Laufen"] = "only while moving"
E["auch als Füller"] = "also as a filler"
E["aus"] = "off"
E["Schattengeist"] = "Shadowfiend"
E["15 s Kampfzeit oder Mana"] = "15 s of combat or mana"
E["nur nach 15 s Kampfzeit"] = "only after 15 s of combat"
E["nur nach Mana"] = "only by mana"
E["Schattengeist ab Mana unter (%)"] = "Shadowfiend below mana (%)"
E["Dispersion ab Mana unter (%)"] = "Dispersion below mana (%)"
E["Wartetoleranz (s)"] = "Wait tolerance (s)"
E["Ist ein höher priorisierter Zauber innerhalb dieser Zeit bereit, bleibt er die Empfehlung statt eines niedrigeren (gegen Flackern). 0 = nur was jetzt bereit ist."] =
    "If a higher-priority spell is ready within this time, it stays the recommendation instead of a lower one (against flicker). 0 = only what is ready now."
E["Verteidigungs-Hinweise"] = "Defensive hints"
E["%s bei Leben unter (%%)"] = "%s below health (%%)"
E["%s bei Schaden bis Leben (%%)"] = "%s on damage below health (%%)"
E["%s bei Schadensstoß (%% Leben in 4 s)"] = "%s on a damage burst (%% health in 4 s)"
E["Verblassen-Hinweis (Aggro)"] = "Fade hint (aggro)"
E["Nur in einer Gruppe: Verblassen leuchtet rot, wenn dein Bedrohungsanteil (skaliert) am Ziel oder an einem Boss die Schwelle erreicht oder du schon Aggro hast. Ab 95 % dringend."] =
    "Group only: Fade glows red when your scaled threat on the target or a boss reaches the threshold or you already have aggro. Urgent from 95%."
E["Verblassen ab Bedrohung (%%)"] = "Fade from threat (%%)"
E["Stille auf unterbrechbare Zauber"] = "Silence on interruptible casts"
E["Ziel oder Fokus wirkt einen unterbrechbaren Zauber: Stille leuchtet rot (Fokus: Shift-Klick). Bosse gelten als immun. Braucht das Talent. Ob der Client \"nicht unterbrechbar\" meldet, ist ungeprüft."] =
    "Target or focus casts an interruptible spell: Silence glows red (focus: Shift-click). Bosses count as immune. Needs the talent. Whether the client reports \"not interruptible\" is unchecked."
E["Pull: %s"] = "Pull: %s"
E["Rota: %s"] = "Rotation: %s"
E["AoE: %s"] = "AoE: %s"
E["Bewegung: %s"] = "Moving: %s"
E["Bewegung: nichts Sofortiges bereit"] = "Moving: no instant ready"
E["Fehlt: %s"] = "Missing: %s"
E["Boss: %s"] = "Boss: %s"
E["Erneuern: %s (%.1fs)"] = "Renew: %s (%.1fs)"
E["%s: Schattenwebung %d/5"] = "%s: Shadow Weaving %d/5"
E["%s: Schattenwebung wartet zu lange"] = "%s: not waiting for Shadow Weaving any longer"
E["%s: Mana %d%%"] = "%s: mana %d%%"
E["%s: %ds Kampfzeit"] = "%s: %ds of combat"
E["%s: Gedankenschinden bis zum 2. Tick"] = "%s: Mind Flay until its 2nd tick"
E["Gedankenschinden: 2. Tick abwarten"] = "Mind Flay: wait for the 2nd tick"
E["%s: Gedankenschlag (%s)"] = "%s: Mind Blast (%s)"
E["Schmuckstück bereit"] = "Trinket ready"
E["Leben %d%%: %s"] = "Health %d%%: %s"
E["Schaden %d%% in %ds: %s"] = "Damage %d%% in %ds: %s"
E["Aggro %d%% (%s): %s"] = "Aggro %d%% (%s): %s"
E["Aggro: %s"] = "Aggro: %s"
E["%s wirkt %s - %s"] = "%s casts %s - %s"
E["Mana %d%%: %s"] = "Mana %d%%: %s"
E["Notfall, Mana %d%%: %s"] = "Emergency, mana %d%%: %s"
E["Kein Ziel"] = "No target"
E["MB: immer"] = "MB: always"
E["MB: nie"] = "MB: never"
E["MB: ohne (T10, anderer Rückgewinner)"] = "MB: without (T10, other recovery)"
E["MB: mit (T10, kein Rückgewinner)"] = "MB: with (T10, no other recovery)"
E["MB: mit (T9)"] = "MB: with (T9)"
E["MB: mit"] = "MB: with"
E["Webung"] = "Weave"
E["Aggro"] = "Aggro"
E["Schattengeist-Abklingzeit %ds"] = "Shadowfiend cooldown %ds"
E["Dispersion-Abklingzeit %ds"] = "Dispersion cooldown %ds"
E["ClassHelper: AoE-Modus: %s"] = "ClassHelper: AoE mode: %s"
E["ClassHelper: Gedankenschlag = %s"] = "ClassHelper: Mind Blast = %s"
E["ClassHelper: Anderer Mana-Rückgewinner %s"] = "ClassHelper: Other mana recovery %s"
E["ClassHelper: Verblassen ab %d%% Bedrohung"] = "ClassHelper: Fade from %d%% threat"
E["ClassHelper: Stille-Hinweis %s"] = "ClassHelper: Silence hint %s"
E["/ch aoe auto|an|aus - AoE-Modus der Schattenrota (Gedankenexplosion)"] = "/ch aoe auto|on|off - AoE mode of the shadow rotation (Mind Sear)"
E["/ch mindblast auto|immer|nie - Gedankenschlag (auto: T9 immer, T10 ohne außer kein anderer Mana-Rückgewinner)"] =
    "/ch mindblast auto|always|never - Mind Blast (auto: T9 always, T10 without unless nobody else recovers mana)"
E["/ch manareg an|aus - ein anderer Mana-Rückgewinner ist in der Gruppe"] = "/ch manareg on|off - another mana recovery source is in the group"
E["/ch fade 50-100 - Verblassen ab dieser Bedrohung (%)"] = "/ch fade 50-100 - Fade from this threat (%)"
E["/ch kick an|aus - Stille auf unterbrechbare Zauber"] = "/ch kick on|off - Silence on interruptible casts"
E["/ch schatten - Status der Schattenrota"] = "/ch shadow - status of the shadow rotation"
E["AoE-Modus: %s (%d Gegner im Kampf)   Wartetoleranz %.2f s   Verblassen ab %d%%"] = "AoE mode: %s (%d enemies fighting)   Wait tolerance %.2f s   Fade from %d%%"
E["Gedankenschlag: %s   Anderer Rückgewinner: %s   Stille-Hinweis: %s   Verteidigung: %s"] = "Mind Blast: %s   Other recovery: %s   Silence hint: %s   Defensives: %s"
E["T9-Teile: %d   T10-Teile: %d"] = "T9 pieces: %d   T10 pieces: %d"

-- -----------------------------------------------------------------------------------------------
-- Cooldowns, readiness
-- -----------------------------------------------------------------------------------------------
local function Name(key) return SN(ID[key]) end

-- Spells without a cooldown of their own (only the GCD): known = ready, no just-cast guard (a channel
-- or a DoT is recast on purpose; the aura / channel checks prevent doubles).
local NOCD = { form = true, ifire = true, fort = true, ve = true, vt = true, swp = true, dp = true, mf = true, ms = true }

-- Cooldown left (s), the GCD ignored; 999 = unknown / not castable. Right after its own cast a spell
-- with a cooldown is not ready for M.JUST_CAST s (the client briefly reports only the GCD then).
local function CD(key, now)
    local name = Name(key)
    if not name or not M.PriKnows(key) then return 999 end
    if NOCD[key] then return 0 end
    local start, duration, enabled = GetSpellCooldown(name)
    if not start or enabled == 0 then return 999 end
    local remain = 0
    if start > 0 and duration > M.GCD_MAX then remain = math.max(start + duration - now, 0) end
    local since = now - (M.lastCastAt[name] or -100)
    if since >= 0 and since < M.JUST_CAST then remain = math.max(remain, M.JUST_CAST - since) end
    return remain
end
M.PriCD = CD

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
    return cd ~= nil and cd <= (S.wait or 0.3)
end

-- -----------------------------------------------------------------------------------------------
-- Auras: one scan per update of the target's debuffs and my own buffs / debuffs, by spell ID and name
-- -----------------------------------------------------------------------------------------------
M.PRI_LIST = {
    vt = M.PRI_RANKS.vt, swp = M.PRI_RANKS.swp, dp = M.PRI_RANKS.dp, weaving = { ID.weaving },
    form = { ID.form }, ifire = M.PRI_RANKS.ifire, ve = { ID.ve }, pws = M.PRI_RANKS.pws, weakened = { ID.weakened },
}

local scan = { at = nil, t = { byId = {}, byName = {} }, p = { byId = {}, byName = {} }, d = { byId = {}, byName = {} } }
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
function M.PriScan(now)
    now = now or GetTime()
    if scan.at ~= now then
        scan.at = now
        ScanUnit("target", UnitDebuff, scan.t, now)
        ScanUnit("player", UnitBuff, scan.p, now)
        ScanUnit("player", UnitDebuff, scan.d, now)
    end
    return scan
end
function M.PriScanDirty() scan.at = nil end

-- Target change: the Shadow Weaving wait starts over.
local tgt = { guid = nil, since = 0 }
function P.PLAYER_TARGET_CHANGED() scan.at = nil end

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
-- Combat log tracking: enemies engaged, incoming damage
-- -----------------------------------------------------------------------------------------------
-- T.hostile[guid] = last hostile hit on a friendly unit, T.dmg = { { at, amount } } of the damage I took,
-- T.start = combat start. Reset on combat end and death.
M.priTrack = { hostile = {}, dmg = {} }
function M.PriTrackReset()
    local T = M.priTrack
    T.hostile, T.dmg, T.start = {}, {}, nil
end

local function Flag(flags, bit) return flags ~= nil and math.floor(flags / bit) % 2 == 1 end
local HIT = { SWING_DAMAGE = 1, SWING_MISSED = 1, SPELL_DAMAGE = 2, SPELL_MISSED = 2, RANGE_DAMAGE = 2, RANGE_MISSED = 2 }

-- 3.3.5: timestamp, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, then the event's own
-- parameters (SWING_DAMAGE: amount; SPELL_DAMAGE / RANGE_DAMAGE / SPELL_PERIODIC_DAMAGE: spellId, spellName, school, amount).
function M.PriCombatLog(_, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, a1, a2, a3, a4)
    if type(event) ~= "string" then return end
    local T = M.priTrack
    if event == "UNIT_DIED" then
        if dstGUID then T.hostile[dstGUID] = nil end
        return
    end
    local kind = HIT[event]
    local periodic = event == "SPELL_PERIODIC_DAMAGE"
    if not kind and not periodic then return end
    if not Flag(srcFlags, M.PRI_HOSTILE) then return end
    local now = GetTime()
    if dstGUID == UnitGUID("player") then
        local amount
        if event == "SWING_DAMAGE" then amount = a1
        elseif event == "SPELL_DAMAGE" or event == "RANGE_DAMAGE" or periodic then amount = a4 end
        if tonumber(amount) and amount > 0 then
            local d = T.dmg
            d[#d + 1] = { at = now, amount = amount }
            while #d > 60 or (d[1] and now - d[1].at > M.PRI_DMG_WINDOW) do table.remove(d, 1) end
        end
    end
    if kind and srcGUID and (dstGUID == UnitGUID("player") or Flag(dstFlags, M.PRI_FRIENDLY)) then T.hostile[srcGUID] = now end
end

function M.PriEngaged(now)
    local n = 0
    for guid, at in pairs(M.priTrack.hostile) do
        if now - at <= M.PRI_TRACK_WINDOW then n = n + 1 else M.priTrack.hostile[guid] = nil end
    end
    return n
end

-- Damage taken in the window as a share of max health, and whether any came in.
function M.PriIncoming(now)
    local sum, any = 0, false
    for _, e in ipairs(M.priTrack.dmg) do
        if now - e.at <= M.PRI_DMG_WINDOW then sum = sum + e.amount; any = true end
    end
    local max = math.max(UnitHealthMax("player") or 1, 1)
    return sum / max * 100, any
end

function P.COMBAT_LOG_EVENT_UNFILTERED(...)
    if M.activeRota == "shadow" then M.PriCombatLog(...) end
end
function P.PLAYER_REGEN_DISABLED() M.priTrack.start = GetTime() end
function P.PLAYER_REGEN_ENABLED() M.PriTrackReset() end
P.PLAYER_DEAD = P.PLAYER_REGEN_ENABLED

-- -----------------------------------------------------------------------------------------------
-- State
-- -----------------------------------------------------------------------------------------------
-- Boss: one of boss1-4 is the unit, or the client says world boss / level ??.
local function IsBoss(unit)
    if not UnitExists(unit) then return false end
    local g = UnitGUID(unit)
    for i = 1, 4 do
        local b = "boss" .. i
        if UnitExists(b) and g ~= nil and UnitGUID(b) == g then return true end
    end
    if UnitClassification and UnitClassification(unit) == "worldboss" then return true end
    if UnitLevel and UnitLevel(unit) == -1 then return true end
    return false
end
M.PriIsBoss = IsBoss

function M.PriAoeOn(now)
    local mode = M.cfg.priAoeMode
    local n = M.PriEngaged(now)
    if mode == "on" then return true, n end
    if mode == "off" then return false, n end
    return n >= (tonumber(M.cfg.priAoeCount) or 3), n
end

-- Mind Blast rule: use, label key.
function M.PriMindBlastUse()
    local mode = M.cfg.priMindBlast
    if mode == "always" then return true, "MB: immer" end
    if mode == "never" then return false, "MB: nie" end
    local sets = M.PriSets()
    if sets.t10 >= 4 then
        if M.cfg.priManaReg then return false, "MB: ohne (T10, anderer Rückgewinner)" end
        return true, "MB: mit (T10, kein Rückgewinner)"
    end
    if sets.t9 >= 2 then return true, "MB: mit (T9)" end
    return true, "MB: mit"
end

-- Aggro on the target and boss1-4 (group only): best entry { name, pct, status } or nil.
function M.PriThreat(group)
    if not group or not UnitDetailedThreatSituation then return nil end
    local best
    for _, u in ipairs({ "target", "boss1", "boss2", "boss3", "boss4" }) do
        if UnitExists(u) and not UnitIsDead(u) and UnitCanAttack("player", u) then
            local isTanking, status, pct = UnitDetailedThreatSituation("player", u)
            if status ~= nil or isTanking ~= nil then
                local e = { name = UnitName(u) or "?", pct = tonumber(pct) or 0, status = tonumber(status) or 0 }
                if not best or e.pct > best.pct or (e.status >= 2 and best.status < 2) then best = e end
            end
        end
    end
    return best
end

-- Target or focus casting something interruptible: unit, spell name, seconds left. Bosses never.
-- 3.3.5: UnitCastingInfo returns notInterruptible as its 9th value, UnitChannelInfo as its 8th (not
-- verified in the client): only a boolean (or 1/nil as the client's numeric form) is trusted.
function M.PriKickTarget(now)
    for _, u in ipairs({ "target", "focus" }) do
        if UnitExists(u) and not UnitIsDead(u) and UnitCanAttack("player", u) and not IsBoss(u) then
            local name, _, _, _, _, endMs, _, _, ni = UnitCastingInfo(u)
            if not name then
                local cn, _, _, _, _, cEnd, _, cni = UnitChannelInfo(u)
                name, endMs, ni = cn, cEnd, cni
            end
            if name and endMs then
                local blocked = (type(ni) == "boolean" and ni) or (type(ni) == "number" and ni ~= 0)
                local left = endMs / 1000 - now
                if not blocked and left >= M.PRI_KICK_MIN then return u, name, left end
            end
        end
    end
end

function M.PriState(now)
    now = now or GetTime()
    local cfg = M.cfg
    local S = { now = now, rota = M.activeRota }
    S.inCombat = UnitAffectingCombat("player") and true or false
    local T = M.priTrack
    if S.inCombat and not T.start then T.start = now end
    S.combatTime = (S.inCombat and T.start) and (now - T.start) or 0
    S.targetOK = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target") and true or false
    S.targetHpPct = S.targetOK and (UnitHealth("target") / math.max(UnitHealthMax("target") or 1, 1) * 100) or 100
    S.hpPct = UnitHealth("player") / math.max(UnitHealthMax("player") or 1, 1) * 100
    S.mana = UnitPower("player") or 0
    S.manaPct = (UnitPowerMax("player") or 0) > 0 and (S.mana / UnitPowerMax("player") * 100) or 100
    S.moving = M.PlayerMoving() and true or false
    S.group = (GetNumRaidMembers and GetNumRaidMembers() or 0) > 0 or (GetNumPartyMembers and GetNumPartyMembers() or 0) > 0
    S.wait = math.max(0, math.min(tonumber(cfg.priWait) or 0.3, 1))
    local lat = GetNetStats and select(3, GetNetStats()) or 100
    S.latency = math.min((tonumber(lat) or 100) / 1000, M.PRI_LAT_MAX)

    local sc = M.PriScan(now)
    S.formUp = Find(M.PRI_LIST.form, sc.p) ~= nil
    S.ifireUp = Find(M.PRI_LIST.ifire, sc.p) ~= nil
    S.fortUp = M.PriHasBuff("fort")
    S.veUp = Find(M.PRI_LIST.ve, sc.p) ~= nil
    S.shieldUp = Find(M.PRI_LIST.pws, sc.p) ~= nil
    S.weakened = Find(M.PRI_LIST.weakened, sc.d) ~= nil
    S.boss = S.targetOK and IsBoss("target") or false

    S.casting = UnitCastingInfo("player")
    local cn, _, _, _, cStart, cEnd = UnitChannelInfo("player")
    S.channel = cn and { name = cn, start = (cStart or 0) / 1000, ends = (cEnd or 0) / 1000 } or nil

    if S.targetOK then
        local g = UnitGUID("target")
        if g ~= tgt.guid then tgt.guid, tgt.since = g, now end
        local w = Find(M.PRI_LIST.weaving, sc.t)
        S.weaving = w and math.max(w.count, 1) or 0
        for _, key in ipairs({ "vt", "swp", "dp" }) do
            local e = Find(M.PRI_LIST[key], sc.t, true)
            local up, remain = e ~= nil, e and e.remain or 0
            local n = Name(key)
            if not up and n and now - (M.lastCastAt[n] or -100) < M.PRI_JUST_APPLIED then up, remain = true, 99 end
            S[key .. "Up"], S[key .. "Remain"] = up, remain
        end
        -- Vampiric Touch being cast right now counts as up (its aura arrives with the cast end)
        if S.casting and S.casting == Name("vt") and not S.vtUp then S.vtUp, S.vtRemain = true, 99 end
        S.targetTime = now - tgt.since
    else
        tgt.guid = nil
        S.weaving, S.vtUp, S.vtRemain, S.swpUp, S.swpRemain, S.dpUp, S.dpRemain, S.targetTime = 0, false, 0, false, 0, false, 0, 0
    end
    S.aoe, S.engaged = M.PriAoeOn(now)
    S.threat = M.PriThreat(S.group and S.inCombat)
    S.mbUse, S.mbLabel = M.PriMindBlastUse()
    return S
end

-- -----------------------------------------------------------------------------------------------
-- Emergency slots: Dispersion, Fade, Silence, Power Word: Shield
-- -----------------------------------------------------------------------------------------------
local function Note(fmt, key) return string.format(L(fmt), Name(key) or "?") end

local function FadeTier(S)
    local th = S.threat
    if not M.cfg.priFade or not th or not S.inCombat then return nil end
    local pctLimit = tonumber(M.cfg.priFadePct) or 85
    local hard = th.status >= 2 or th.pct >= math.max(M.PRI_FADE_URGENT, pctLimit)
    local soft = th.pct >= pctLimit
    if not (hard or soft) then return nil end
    if not Ready(S, "fade") then return nil end
    return hard and "hard" or "soft", string.format(L("Aggro %d%% (%s): %s"), math.floor(th.pct + 0.5), th.name, Name("fade") or "?")
end

local function DispersionHp(S)
    local cfg = M.cfg
    if not cfg.priDef or not S.inCombat then return nil end
    if S.hpPct <= (tonumber(cfg.priDispHP) or 30) and Ready(S, "disp") then
        return "disp", true, string.format(L("Leben %d%%: %s"), math.floor(S.hpPct + 0.5), Name("disp") or "?")
    end
end

local function Kick(S)
    if not M.cfg.priKick or not S.inCombat or not M.PriKnows("silence") then return nil end
    local u, spell, left = M.PriKickTarget(S.now)
    if u and Ready(S, "silence", u) then
        return "silence", true, string.format(L("%s wirkt %s - %s"), UnitName(u) or "?", spell, Name("silence") or "?")
    end
end

local function Shield(S)
    local cfg = M.cfg
    if not cfg.priDef or not S.inCombat or S.shieldUp or S.weakened then return nil end
    if not Ready(S, "pws") then return nil end
    local burst, took = M.PriIncoming(S.now)
    if burst >= (tonumber(cfg.priShieldBurst) or 15) then
        return "pws", false, string.format(L("Schaden %d%% in %ds: %s"), math.floor(burst + 0.5), M.PRI_DMG_WINDOW, Name("pws") or "?")
    end
    if took and S.hpPct <= (tonumber(cfg.priShieldHP) or 75) then
        return "pws", false, string.format(L("Leben %d%%: %s"), math.floor(S.hpPct + 0.5), Name("pws") or "?")
    end
end

-- -----------------------------------------------------------------------------------------------
-- Buffs before the pull
-- -----------------------------------------------------------------------------------------------
local function Buffs(S)
    if not S.formUp and M.PriKnows("form") and Usable("form") then
        return "form", S.inCombat, Note("Fehlt: %s", "form")
    end
    if not S.inCombat then
        if not S.ifireUp and M.PriKnows("ifire") then return "ifire", false, Note("Fehlt: %s", "ifire") end
        if not S.fortUp and M.PriKnows("fort") then return "fort", false, Note("Fehlt: %s", "fort") end
    end
    if S.boss and not S.veUp and M.PriKnows("ve") and Ready(S, "ve") then
        return "ve", false, Note("Boss: %s", "ve")
    end
end

-- -----------------------------------------------------------------------------------------------
-- Rotation
-- -----------------------------------------------------------------------------------------------
local function Fiend(S)
    if not S.inCombat or not Ready(S, "fiend", "target") then return nil end
    local mode, cfg = M.cfg.priFiendMode, M.cfg
    local byTime = S.combatTime >= M.PRI_FIEND_TIME
    local byMana = S.manaPct < (tonumber(cfg.priFiendMana) or 60)
    local ok = (mode == "time" and byTime) or (mode == "mana" and byMana) or (mode ~= "time" and mode ~= "mana" and (byTime or byMana))
    if not ok then return nil end
    if byMana then return "fiend", false, string.format(L("%s: Mana %d%%"), Name("fiend") or "?", math.floor(S.manaPct + 0.5)) end
    return "fiend", false, string.format(L("%s: %ds Kampfzeit"), Name("fiend") or "?", math.floor(S.combatTime))
end

local function Vt(S)
    if S.moving then return nil end
    local need = (M.PriCastTime("vt") > 0 and M.PriCastTime("vt") or 1.5) + S.latency
    if S.vtUp and S.vtRemain >= need then return nil end
    if not Ready(S, "vt", "target") then return nil end
    if S.vtUp then return "vt", false, string.format(L("Erneuern: %s (%.1fs)"), Name("vt") or "?", S.vtRemain) end
    return "vt", false, Note(S.inCombat and "Rota: %s" or "Pull: %s", "vt")
end

local WEAVE_IDS = { 15257, 15331, 15332 } -- Shadow Weaving talent ranks (from memory)
local function WeaveKnown()
    for _, id in ipairs(WEAVE_IDS) do if M.KnowsSpell(id) then return true end end
    return false
end

local function Swp(S)
    if S.swpUp or not Ready(S, "swp", "target") then return nil end
    if S.weaving >= M.PRI_WEAVE_MAX or not WeaveKnown() then return "swp", false, Note("Rota: %s", "swp") end
    if S.targetTime >= M.PRI_SWP_WAIT then
        return "swp", false, string.format(L("%s: Schattenwebung wartet zu lange"), Name("swp") or "?")
    end
    return nil -- waiting for 5 stacks: the next entries (Devouring Plague, Mind Blast, Mind Flay) build them
end

local function Dp(S)
    if S.dpUp or not Ready(S, "dp", "target") then return nil end
    return "dp", false, Note("Rota: %s", "dp")
end

local function Mb(S)
    if S.moving or not S.mbUse then return nil end
    if Ready(S, "mb", "target") then return "mb", false, string.format(L("%s: Gedankenschlag (%s)"), Name("mb") or "?", L(S.mbLabel)) end
end

local function Swd(S)
    local mode = M.cfg.priSwdMode
    if mode == "off" then return nil end
    if mode ~= "filler" and not S.moving then return nil end
    if S.hpPct < M.PRI_SWD_MIN_HP then return nil end -- the backlash would hurt
    if Ready(S, "swd", "target") then return "swd", false, Note(S.moving and "Bewegung: %s" or "Rota: %s", "swd") end
end

-- Dispersion for mana: low mana, no Shadowfiend about to help or running.
local function DispersionMana(S)
    if not S.inCombat then return nil end
    local th = tonumber(M.cfg.priDispMana) or 25
    if S.manaPct >= th or not Ready(S, "disp") then return nil end
    if M.PriKnows("fiend") then
        local fcd = CD("fiend", S.now)
        local since = S.now - (M.lastCastAt[Name("fiend") or ""] or -100)
        if fcd <= 5 or (since >= 0 and since < M.PRI_DISP_HP_FIEND) then return nil end
    end
    return "disp", false, string.format(L("Mana %d%%: %s"), math.floor(S.manaPct + 0.5), Name("disp") or "?")
end

local function Filler(S)
    if S.moving then return nil end
    if S.aoe and Ready(S, "ms", "target") then return "ms", false, Note("AoE: %s", "ms") end
    if Ready(S, "mf", "target") then return "mf", false, Note("Rota: %s", "mf") end
end

local function Cd(S)
    if not S.inCombat then return nil end
    local ready = M.PriCdItems()
    if ready then return "cd", false, L("Schmuckstück bereit") end
end

local function Hymn(S)
    if not S.inCombat or not M.cfg.priDef or S.manaPct >= M.PRI_HYMN_MANA then return nil end
    if not M.PriKnows("hymn") or not Ready(S, "hymn") then return nil end
    if Avail(S, "disp") and CD("disp", S.now) <= 5 then return nil end
    return "hymn", false, string.format(L("Notfall, Mana %d%%: %s"), math.floor(S.manaPct + 0.5), Name("hymn") or "?")
end

M.PRI_ORDER = { Fiend, Vt, Swp, Dp, Mb, Swd, DispersionMana, Filler }

-- Mind Flay's 2nd tick: a channel recommendation is kept until two ticks are done, unless Vampiric
-- Touch would fall off before that.
local function MindFlayHold(S)
    local ch = S.channel
    if not ch or ch.name ~= Name("mf") then return nil end
    local total = ch.ends - ch.start
    if total <= 0 then return nil end
    local tick = total / 3
    local done = math.floor((S.now - ch.start) / tick + 0.0001)
    if done >= 2 then return nil end
    local untilSecond = ch.start + 2 * tick - S.now
    if S.vtUp and S.vtRemain < untilSecond + (M.PriCastTime("vt") > 0 and M.PriCastTime("vt") or 1.5) then return nil end
    return true
end

function M.PriShadowRotation(S)
    if not S.targetOK then return nil, false, L("Kein Ziel") end
    local k, u, n
    k, u, n = Cd(S)
    if k then return k, u, n end
    if MindFlayHold(S) then return "mf", false, L("Gedankenschinden: 2. Tick abwarten") end
    for _, f in ipairs(M.PRI_ORDER) do
        k, u, n = f(S)
        if k then return k, u, n end
    end
    if S.moving then return nil, false, L("Bewegung: nichts Sofortiges bereit") end
end

-- emergencies > interrupt > shield > Fade > buffs > rotation > Hymn of Hope (last resort)
function M.PriShadowReco(S)
    local k, u, n = DispersionHp(S)
    if k then return k, u, n end
    local tier, fnote = FadeTier(S)
    if tier == "hard" then return "fade", true, fnote end
    k, u, n = Kick(S)
    if k then return k, u, n end
    k, u, n = Shield(S)
    if k then return k, u, n end
    if tier == "soft" then return "fade", true, fnote end
    k, u, n = Buffs(S)
    if k then return k, u, n end
    k, u, n = M.PriShadowRotation(S)
    if k then return k, u, n end
    local hk, hu, hn = Hymn(S)
    if hk then return hk, hu, hn end
    return nil, false, n
end

function M.PriInfoText(S, note)
    local parts = { P.RotaName(S.rota), string.format("%s %d%%", L("Mana"), math.floor((S.manaPct or 0) + 0.5)) }
    if S.targetOK then
        parts[#parts + 1] = string.format("%s %d/%d", L("Webung"), S.weaving or 0, M.PRI_WEAVE_MAX)
        local function dot(key, up, remain)
            local label = key == "vt" and "VT" or (key == "swp" and "SWP" or "DP")
            if not M.PriKnows(key) then return end
            parts[#parts + 1] = up and string.format("%s %.0fs", label, math.min(remain, 99)) or ("|cffff3333" .. label .. " -|r")
        end
        dot("vt", S.vtUp, S.vtRemain); dot("swp", S.swpUp, S.swpRemain); dot("dp", S.dpUp, S.dpRemain)
    end
    if S.aoe then parts[#parts + 1] = "|cffffaa00AoE|r" end
    parts[#parts + 1] = L(S.mbLabel or "MB: mit")
    local f = CD("fiend", S.now)
    if f < 999 and f > 0.5 then parts[#parts + 1] = string.format(L("Schattengeist-Abklingzeit %ds"), math.ceil(f)) end
    local d = CD("disp", S.now)
    if d < 999 and d > 0.5 then parts[#parts + 1] = string.format(L("Dispersion-Abklingzeit %ds"), math.ceil(d)) end
    if S.threat then
        local c = S.threat.pct >= (tonumber(M.cfg.priFadePct) or 85) and "|cffff3333" or "|cff33ff33"
        parts[#parts + 1] = string.format("%s: %s%d%%|r %s", L("Aggro"), c, math.floor(S.threat.pct + 0.5), S.threat.name)
    end
    if note and note ~= "" then parts[#parts + 1] = note end
    return table.concat(parts, "  ")
end

-- -----------------------------------------------------------------------------------------------
-- Options
-- -----------------------------------------------------------------------------------------------
local function hidden() return M.CLASS ~= "PRIEST" end
local function pct(order, minV, maxV, step, name, disabled)
    return { type = "range", order = order, min = minV, max = maxV, step = step or 1, name = name, disabled = disabled }
end

M.CLASS_OPTIONS.priestShadow = { type = "group", name = LF("Schatten: Rotation"), order = 2.1, hidden = hidden,
    get = function(info) return M.cfg[info[#info]] end, set = function(info, v) M.cfg[info[#info]] = v end, args = {
    priAoeMode = { type = "select", name = LF("AoE-Modus"), order = 1,
        desc = LF("Automatisch: Gedankenexplosion statt Gedankenschinden, wenn mindestens so viele Gegner im Kampf sind (gezählt über das Kampflog: Gegner, die einen Spieler treffen)."),
        values = function() return { auto = L("automatisch"), on = L("AN"), off = L("AUS") } end },
    priAoeCount = { type = "range", name = LF("Gegner für den automatischen AoE-Modus"), order = 2, min = 2, max = 8, step = 1,
        disabled = function() return M.cfg.priAoeMode ~= "auto" end },
    priMindBlast = { type = "select", name = LF("Gedankenschlag"), order = 3,
        desc = LF("Automatisch: mit T9 immer; mit dem T10-4-Set normalerweise ohne, außer niemand sonst gibt Mana zurück (Option unten). Mind Blast löst bei Vampirberührung das Auffüllen (Replenishment) aus."),
        values = function() return { auto = L("automatisch"), always = L("immer"), never = L("nie") } end },
    priManaReg = { type = "toggle", name = LF("Anderer Mana-Rückgewinner in der Gruppe"), order = 4, width = "full",
        desc = LF("An: jemand anderes sorgt für Replenishment/Mana (z. B. Vergeltungs-Paladin, Frost-Magier, Wiederherstellungs-Druide). Dann lässt das T10-4-Set Gedankenschlag weg. Aus: niemand sonst, Gedankenschlag bleibt.") },
    priSwdMode = { type = "select", name = function() return Name("swd") or L("Schattenwort: Tod") end, order = 5,
        values = function() return { moving = L("nur beim Laufen"), filler = L("auch als Füller"), off = L("aus") } end },
    priFiendMode = { type = "select", name = function() return Name("fiend") or L("Schattengeist") end, order = 6,
        values = function() return { both = L("15 s Kampfzeit oder Mana"), time = L("nur nach 15 s Kampfzeit"), mana = L("nur nach Mana") } end },
    priFiendMana = pct(7, 10, 100, 5, LF("Schattengeist ab Mana unter (%)")),
    priDispMana = pct(8, 5, 60, 1, LF("Dispersion ab Mana unter (%)")),
    priWait = { type = "range", name = LF("Wartetoleranz (s)"), order = 9, min = 0, max = 1, step = 0.05, width = "full",
        desc = LF("Ist ein höher priorisierter Zauber innerhalb dieser Zeit bereit, bleibt er die Empfehlung statt eines niedrigeren (gegen Flackern). 0 = nur was jetzt bereit ist.") },
} }

M.CLASS_OPTIONS.priestShadowDef = { type = "group", name = LF("Schatten: Verteidigung und Aggro"), order = 2.2, hidden = hidden,
    get = function(info) return M.cfg[info[#info]] end, set = function(info, v) M.cfg[info[#info]] = v end, args = {
    priDef = { type = "toggle", name = LF("Verteidigungs-Hinweise"), order = 1, width = "full" },
    priDispHP = { type = "range", order = 2, min = 5, max = 60, step = 1, disabled = function() return not M.cfg.priDef end,
        name = function() return string.format(L("%s bei Leben unter (%%)"), Name("disp") or "?") end },
    priShieldHP = { type = "range", order = 3, min = 20, max = 100, step = 1, disabled = function() return not M.cfg.priDef end,
        name = function() return string.format(L("%s bei Schaden bis Leben (%%)"), Name("pws") or "?") end },
    priShieldBurst = { type = "range", order = 4, min = 5, max = 60, step = 1, disabled = function() return not M.cfg.priDef end,
        name = function() return string.format(L("%s bei Schadensstoß (%% Leben in 4 s)"), Name("pws") or "?") end },
    priFade = { type = "toggle", name = LF("Verblassen-Hinweis (Aggro)"), order = 10, width = "full",
        desc = LF("Nur in einer Gruppe: Verblassen leuchtet rot, wenn dein Bedrohungsanteil (skaliert) am Ziel oder an einem Boss die Schwelle erreicht oder du schon Aggro hast. Ab 95 % dringend.") },
    priFadePct = { type = "range", order = 11, min = 50, max = 100, step = 1, disabled = function() return not M.cfg.priFade end,
        name = function() return string.format(L("Verblassen ab Bedrohung (%%)")) end },
    priKick = { type = "toggle", name = LF("Stille auf unterbrechbare Zauber"), order = 20, width = "full",
        desc = LF("Ziel oder Fokus wirkt einen unterbrechbaren Zauber: Stille leuchtet rot (Fokus: Shift-Klick). Bosse gelten als immun. Braucht das Talent. Ob der Client \"nicht unterbrechbar\" meldet, ist ungeprüft.") },
} }

-- -----------------------------------------------------------------------------------------------
-- Slash commands (called by M.Pri.Slash for everything but /ch rota)
-- -----------------------------------------------------------------------------------------------
local function OnOff(a)
    if a == "an" or a == "on" then return true elseif a == "aus" or a == "off" then return false end
end

local function AoeText()
    local m = M.cfg.priAoeMode
    return m == "auto" and L("automatisch") or (m == "on" and L("AN") or L("AUS"))
end

function M.PriShadowStatusLines()
    local cfg = M.cfg
    local on, n = M.PriAoeOn(GetTime())
    local _, mbLabel = M.PriMindBlastUse()
    local sets = M.PriSets()
    return {
        string.format(L("AoE-Modus: %s (%d Gegner im Kampf)   Wartetoleranz %.2f s   Verblassen ab %d%%"), AoeText() .. (on and " *" or ""), n,
            tonumber(cfg.priWait) or 0.3, tonumber(cfg.priFadePct) or 85),
        string.format(L("Gedankenschlag: %s   Anderer Rückgewinner: %s   Stille-Hinweis: %s   Verteidigung: %s"), L(mbLabel),
            cfg.priManaReg and L("AN") or L("AUS"), cfg.priKick and L("AN") or L("AUS"), cfg.priDef and L("AN") or L("AUS")),
        string.format(L("T9-Teile: %d   T10-Teile: %d"), sets.t9, sets.t10),
    }
end

function M.PriShadowSlash(cmd, a)
    local cfg = M.cfg
    if cmd == "aoe" then
        local v = OnOff(a)
        local unknown = false
        if v == true then cfg.priAoeMode = "on" elseif v == false then cfg.priAoeMode = "off"
        elseif a == "auto" then cfg.priAoeMode = "auto"
        elseif a == "" then cfg.priAoeMode = (cfg.priAoeMode == "on") and "off" or "on"
        else unknown = true end
        print(string.format(L("ClassHelper: AoE-Modus: %s"), AoeText()))
        if unknown then print(L("/ch aoe auto|an|aus - AoE-Modus der Schattenrota (Gedankenexplosion)")) end
        return true
    elseif cmd == "mindblast" or cmd == "gedankenschlag" or cmd == "mb" then
        local v = ({ auto = "auto", immer = "always", always = "always", nie = "never", never = "never" })[a]
        if v then cfg.priMindBlast = v end
        local _, label = M.PriMindBlastUse()
        print(string.format(L("ClassHelper: Gedankenschlag = %s"), L(label)))
        if not v then print(L("/ch mindblast auto|immer|nie - Gedankenschlag (auto: T9 immer, T10 ohne außer kein anderer Mana-Rückgewinner)")) end
        return true
    elseif cmd == "manareg" then
        local v = OnOff(a)
        if v ~= nil then cfg.priManaReg = v end
        print(string.format(L("ClassHelper: Anderer Mana-Rückgewinner %s"), cfg.priManaReg and L("AN") or L("AUS")))
        if v == nil then print(L("/ch manareg an|aus - ein anderer Mana-Rückgewinner ist in der Gruppe")) end
        return true
    elseif cmd == "fade" or cmd == "verblassen" then
        local n = tonumber(a)
        if n then cfg.priFadePct = math.max(50, math.min(100, math.floor(n))) end
        print(string.format(L("ClassHelper: Verblassen ab %d%% Bedrohung"), tonumber(cfg.priFadePct) or 85))
        if not n then print(L("/ch fade 50-100 - Verblassen ab dieser Bedrohung (%)")) end
        return true
    elseif cmd == "kick" or cmd == "stille" then
        local v = OnOff(a)
        if v == nil then v = not cfg.priKick end
        cfg.priKick = v
        print(string.format(L("ClassHelper: Stille-Hinweis %s"), v and L("AN") or L("AUS")))
        return true
    elseif cmd == "schatten" or cmd == "shadow" or cmd == "priest" or cmd == "priester" then
        for _, l in ipairs(M.PriStatusLines()) do print(l) end
        for _, l in ipairs(M.PriShadowStatusLines()) do print(l) end
        return true
    end
end

function M.PriShadowSlashHelp()
    print(L("/ch aoe auto|an|aus - AoE-Modus der Schattenrota (Gedankenexplosion)"))
    print(L("/ch mindblast auto|immer|nie - Gedankenschlag (auto: T9 immer, T10 ohne außer kein anderer Mana-Rückgewinner)"))
    print(L("/ch manareg an|aus - ein anderer Mana-Rückgewinner ist in der Gruppe"))
    print(L("/ch fade 50-100 - Verblassen ab dieser Bedrohung (%)"))
    print(L("/ch kick an|aus - Stille auf unterbrechbare Zauber"))
    print(L("/ch schatten - Status der Schattenrota"))
end
