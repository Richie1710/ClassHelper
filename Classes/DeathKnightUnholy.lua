-- ClassHelper: Unholy Death Knight rotation (spec "Unholy" part; SimulationCraft trunk 46a72f29,
-- 2010-05-04, plus the owner's Gargoyle decisions).
--
-- Contract (called by M.Dk.Update every 0.1 s while the Unholy bar is shown):
--   M.DkUnholyReco(S) -> key, urgent, note, prep, side
--     S     = M.DkState() (fields listed above M.DkState in DeathKnight.lua)
--     key   = a button key of M.ROTA_SETS.unholy or nil; side = { { key, state }, ... } extra highlights
--
-- Priority model (first match; "ready" = castable within the wait tolerance cfg.dkUnholyWait, default
-- 0.4 s, like the Retribution rotation: a higher entry about to become castable keeps the glow, blue
-- until clickable, so the glow doesn't flicker between runes):
--  0) Pre-pull / always: Bone Shield missing (out of combat only), Raise Dead when no ghoul (red in
--     combat), Army of the Dead only as an out-of-combat side hint on a boss target (with the pre-pot
--     hint). Without an attackable target nothing else.
--  1) Presence swap, step 3 (option dkGargPresence): in Unholy Presence while the Gargoyle isn't being
--     summoned -> Blood Presence (as soon as a Blood/Death rune is there; until then a blue side hint).
--  2) Diseases: with Glyph of Disease Pestilence when both are up and one has <= 5 s left (refreshes
--     both); Icy Touch when Frost Fever <= 2 s; Plague Strike when Blood Plague <= 2 s.
--  3) Gargoyle with a proc buff up (Deathbringer's Will incl. the haste procs, Icy Rage, Piercing
--     Twilight, Greatness, Paragon, Potion of Speed): at once, no buff gate (never waits for procs).
--  4) Ghoul Frenzy (talented, ghoul out) when its buff on the ghoul is missing or <= 10 s.
--  5) Without Reaping: Blood Strike when Desolation (talented) is missing. With Reaping: Blood Tap when
--     Frost 0, Unholy 0, Blood 1 and no ready Death rune; Blood Strike when no Death rune is ready;
--     Blood Strike when 1 Death + 1 plain Blood rune are ready; else the Death runes go into SS.
--     (Ready counts; "blood" counts the Death runes of the Blood slots too, as SimC's expression.)
--  6) Scourge Strike; then (without Reaping) Blood Strike.
--  7) Summon Gargoyle (see below).
--  8) Empower Rune Weapon: no rune ready (none within the wait tolerance either) and the Gargoyle is
--     not known or was used (its cooldown has more than 20 s left; never before it).
--  9) Death Coil; holds 60 runic power while the Gargoyle is due within 10 s (only at 100 RP then).
-- 10) Horn of Winter: buff missing, or a free GCD while waiting for runes with RP < 40.
-- AoE mode (cfg.dkAoe): diseases (IT, PS), Pestilence to spread (both up, not cast within 12 s),
--     Death and Decay (diseases + Desolation up), Blood Strike for Desolation, Blood Boil, Scourge
--     Strike, Gargoyle, ERW, Death Coil, Horn of Winter.
--
-- Gargoyle (snapshots haste and attack power at the summon in 3.3), in combat with a target:
--  - Mode "buffs" (default): ready, RP >= 60, both diseases and Desolation (if talented) up.
--  - Mode "lust": as "buffs", and after the first Gargoyle of the fight only while fight time <= 60 s,
--    Bloodlust/Heroism is up or the target dies within 35 s (SimC: time<=60|buff.bloodlust.react).
--  - First the Potion of Speed (button "pot", own secure button with a fixed /use): only in the
--    pre-pot window (first 20 s of the fight, i.e. the opening Gargoyle), with Bloodlust/Heroism up or
--    a target time-to-die below 60 s; only with a potion in the bags and its cooldown ready; not
--    waited for longer than 3 s (then the Gargoyle goes without it). On-use trinkets, gloves (tinker /
--    use effect, option dkGargGloves) and Berserking/Blood Fury are in the Gargoyle macro itself
--    (M.DkGargMacro, Common cooldown+trinket helper) and fire with the summon.
--  - Presence swap (option dkGargPresence, WotLK Classic source, default off): Unholy Presence first
--    (button "upres"; waits up to 3 s for an Unholy/Death rune, else the Gargoyle goes without swap),
--    then the Gargoyle, then Blood Presence (step 1). The presence buttons are in the bar only while
--    the option is on (the set changes out of combat only; macros never change in combat).
local M = select(2, ...).M
if not M then return end
local L, E, LF = M.L, M.L_EN, M.LF
local SN = M.SN
local ID = M.DK_ID

M.DK_UH = {
    WAIT = 0.4,               -- default wait tolerance (s)
    DISEASE_REFRESH = 2,      -- IT/PS when the disease has this little left
    PEST_GLYPH = 5,           -- Glyph of Disease: Pestilence when a disease has this little left
    GF_REFRESH = 10,          -- Ghoul Frenzy when its buff on the ghoul has this little left
    GARG_POOL = 10,           -- keep 60 RP when the Gargoyle is due within this many seconds
    ERW_AFTER_GARG = 20,      -- ERW only while the Gargoyle's cooldown has more than this left (= used)
    LUST_FREE_TIME = 60,      -- mode "lust": no waiting in the first 60 s of the fight
    LUST_TTD = 35,            -- mode "lust": no waiting when the target dies within this (Gargoyle lasts 30 s)
    PREPOT_WINDOW = 20,       -- potion with the Gargoyle in the first 20 s of the fight
    POT_TTD = 60,             -- potion when the target dies within this
    POT_HOLD = 3,             -- the potion is lit at most this long before the Gargoyle goes without it
    PRES_HOLD = 3,            -- presence swap: wait at most this long for an Unholy/Death rune
    AOE_PEST_EVERY = 12,      -- AoE: Pestilence to spread at most every 12 s
    POTION_ITEM = 40211,      -- Potion of Speed
    POTION_BUFF = 53908,      -- its buff "Speed" (+500 haste rating, 15 s)
}
local U = M.DK_UH
-- Proc buffs the Gargoyle goes with at once: the shared list (DeathKnight.lua) plus the Deathbringer's
-- Will haste procs Speed of the Vrykul 71492 / 71560 (normal / heroic, checked on Wowhead WotLK) and
-- the Potion of Speed buff. Desolation buff IDs 63583, 66800-66803 checked on Wowhead WotLK too.
M.DK_UH_PROCS = {}
for _, id in ipairs(M.DK_GARG_PROCS) do M.DK_UH_PROCS[#M.DK_UH_PROCS + 1] = id end
for _, id in ipairs({ 71492, 71560, U.POTION_BUFF }) do M.DK_UH_PROCS[#M.DK_UH_PROCS + 1] = id end
M.DK_GHOUL_FRENZY_BUFF = 63560 -- the buff on the ghoul has the spell's ID

M.DEFAULTS.profile.dkUnholyWait = U.WAIT

-- Texts (German keys, English in L_EN). "%s bereit" and "Nicht in Nahkampfreichweite" are shared.
E["Vor dem Pull: %s"] = "Pre-pull: %s"
E["Ghul fehlt: %s"] = "Ghoul missing: %s"
E["%s fehlt"] = "%s missing"
E["%s läuft aus"] = "%s running out"
E["%s: beide Krankheiten auffrischen"] = "%s: refresh both diseases"
E["%s mit %s"] = "%s with %s"
E["%s: Krankheiten und Verwüstung aktiv"] = "%s: diseases and Desolation up"
E["%s wartet auf Krankheiten/Verwüstung"] = "%s waits for diseases/Desolation"
E["%s wartet auf Kampfrausch/Heldentum"] = "%s waits for Bloodlust/Heroism"
E["%s vor dem Gargoyle"] = "%s before the Gargoyle"
E["Präsenzwechsel: %s, dann Gargoyle"] = "Presence swap: %s, then Gargoyle"
E["Zurück in die %s"] = "Back to %s"
E["Alle Runen leer: %s"] = "All runes empty: %s"
E["Runenmacht für %s sparen"] = "Saving runic power for %s"
E["Warten auf Runen"] = "Waiting for runes"
E["Verbreiten: %s"] = "Spreading: %s"
E["Ernte: %s"] = "Reaping: %s"
E["Unheilig: Wartetoleranz (s)"] = "Unholy: wait tolerance (s)"
E["Trank des Tempos: nur im Vorab-Fenster (die ersten 20 s), mit Kampfrausch/Heldentum oder wenn das Ziel in unter 60 s stirbt; eigene Taste, leuchtet vor dem Gargoyle."] =
    "Potion of Speed: only in the pre-pot window (the first 20 s), with Bloodlust/Heroism or when the target dies within 60 s; its own button, lit before the Gargoyle."

-- -----------------------------------------------------------------------------------------------
-- Buttons: Potion of Speed; presence buttons in the set only with the presence swap option
-- -----------------------------------------------------------------------------------------------
local BASE_SET = {}
for _, k in ipairs(M.ROTA_SETS.unholy) do
    BASE_SET[#BASE_SET + 1] = k
    if k == "garg" then BASE_SET[#BASE_SET + 1] = "pot" end
end
M.DK_UNHOLY_BASE_SET = BASE_SET

-- Rebuild M.ROTA_SETS.unholy from the option (out of combat; re-lays the bar when Unholy is active).
-- In combat (profile switch) it waits for PLAYER_REGEN_ENABLED.
function M.DkUnholySyncSet()
    if InCombatLockdown() then M.dkUhSetPending = true; return false end
    M.dkUhSetPending = nil
    local t = {}
    for _, k in ipairs(BASE_SET) do
        t[#t + 1] = k
        if k == "pot" and M.cfg and M.cfg.dkGargPresence then t[#t + 1] = "upres"; t[#t + 1] = "bpres" end
    end
    M.ROTA_SETS.unholy = t
    if M.activeRota == "unholy" and M.buttons.garg then M.LayoutRota("unholy") end
    return true
end
M.ROTA_SETS.unholy = { unpack(BASE_SET) }

local function PotionMacro() return "#showtooltip\n/use " .. M.ItemName(U.POTION_ITEM) end

local createButtons = M.Dk.CreateButtons
M.Dk.CreateButtons = function(...)
    createButtons(...)
    local btn = M.CreateSpellButton(M.KR, "pot", "Pot", SN(U.POTION_BUFF) or "spell:" .. U.POTION_BUFF, PotionMacro())
    btn.itemId, btn.spellName = U.POTION_ITEM, nil -- cooldown from the item
    btn.icon:SetTexture(GetItemIcon and GetItemIcon(U.POTION_ITEM) or "Interface\\Icons\\INV_Misc_QuestionMark")
    btn.macroBuilder = PotionMacro -- the item name once cached (out of combat only)
    M.DkUnholySyncSet()
end

local applyProfile = M.Dk.ApplyProfile
M.Dk.ApplyProfile = function(...)
    if applyProfile then applyProfile(...) end
    M.DkUnholySyncSet()
end

-- -----------------------------------------------------------------------------------------------
-- State helpers
-- -----------------------------------------------------------------------------------------------
-- Ghoul Frenzy on the ghoul: up, remaining.
local function GhoulFrenzy()
    local name = SN(M.DK_GHOUL_FRENZY_BUFF)
    for i = 1, 40 do
        local n, _, _, _, _, _, expires, _, _, _, spellId = UnitBuff("pet", i)
        if not n then break end
        if spellId == M.DK_GHOUL_FRENZY_BUFF or n == name then
            return true, (expires and expires > 0) and math.max(expires - GetTime(), 0) or 999
        end
    end
    return false, 0
end

-- Boss target (pre-pull hints): a boss frame exists or the target is skull level.
local function BossTarget(S)
    if not S.targetOK then return false end
    if UnitExists("boss1") then return true end
    return UnitLevel ~= nil and UnitLevel("target") == -1
end

-- Own casts of this fight by spell: count, time of the last one.
local function Casts(S, id)
    local name, n, last = SN(id), 0, nil
    for _, c in ipairs(S.casts or {}) do
        if c.name == name then n = n + 1; last = c.at end
    end
    return n, last
end

-- Per-fight memory of the Gargoyle window (potion hold).
M.dkUh = { potSince = nil, potSkip = false }
function M.DkUnholyOnCast(spell, now)
    if spell == SN(ID.garg) then M.dkUh.potSince, M.dkUh.potSkip = nil, false end
end
local regenEnabled = M.Dk.PLAYER_REGEN_ENABLED
M.Dk.PLAYER_REGEN_ENABLED = function(...)
    if regenEnabled then regenEnabled(...) end
    M.dkUh.potSince, M.dkUh.potSkip = nil, false
    if M.dkUhSetPending then M.DkUnholySyncSet() end
end

-- Potion of Speed wanted with this Gargoyle (bags, cooldown, buff, window).
local function PotionWanted(S)
    if (GetItemCount and GetItemCount(U.POTION_ITEM) or 0) <= 0 then return false end
    if M.ItemCooldownRemaining(U.POTION_ITEM) > S.wait then return false end
    if M.HasAura(U.POTION_BUFF) then return false end
    if not S.inCombat then return true end -- pre-pull (only asked for the boss hint)
    return S.combatTime <= U.PREPOT_WINDOW or S.lust or (S.ttd ~= nil and S.ttd < U.POT_TTD)
end

-- Gargoyle state: nil (not ready / not in combat), "proc", "go", "buffs" (waits for the gate),
-- "lust" (mode lust waits).
local function GargState(S)
    if not (S.inCombat and S.targetOK and S.gargoyleKnown) then return nil end
    local a = M.DkAvail(S, ID.garg, "target")
    if not a or a > S.wait then return nil end
    if S.gargProc then return "proc" end
    if M.cfg.dkGargMode == "lust" and S.gargCasts >= 1 and S.combatTime > U.LUST_FREE_TIME and not S.lust
        and not (S.ttd ~= nil and S.ttd <= U.LUST_TTD) then return "lust" end
    if S.diseases and (S.desolation or (S.desolationTalent or 0) == 0) then return "go" end
    return "buffs"
end

-- The Gargoyle step: potion first, presence swap, then the summon.
local function GargStep(S, why)
    local garg = SN(ID.garg) or "?"
    local U2 = M.dkUh
    if PotionWanted(S) and not U2.potSkip then
        U2.potSince = U2.potSince or S.now
        if S.now - U2.potSince <= U.POT_HOLD then
            return "pot", true, string.format(L("%s vor dem Gargoyle"), M.ItemName(U.POTION_ITEM)), nil, { { "garg", "prep" } }
        end
        U2.potSkip = true
    end
    if S.swap and S.presence ~= "unholy" then
        local a = M.DkAvail(S, ID.upres)
        if a and a <= S.wait then
            return "upres", true, string.format(L("Präsenzwechsel: %s, dann Gargoyle"), SN(ID.upres) or "?"), nil, { { "garg", "prep" } }
        elseif a and a <= U.PRES_HOLD then
            return "wait_upres"
        end
    end
    return "garg", true, why or string.format(L("%s bereit"), garg)
end

-- -----------------------------------------------------------------------------------------------
-- Priority
-- -----------------------------------------------------------------------------------------------
-- Presence swap active: option on and the presence buttons really in the bar (the set changes out of
-- combat only, e.g. a profile switch in combat waits).
local function SwapActive()
    if not M.cfg.dkGargPresence then return false end
    local up, bp = false, false
    for _, k in ipairs(M.ROTA_SETS.unholy) do up = up or k == "upres"; bp = bp or k == "bpres" end
    return up and bp
end

local function ready(S, id, unit)
    local a = M.DkAvail(S, id, unit)
    return a ~= nil and a <= S.wait, a
end

function M.DkUnholyReco(S)
    local now = S.now
    S.wait = math.max(0, math.min(tonumber(M.cfg.dkUnholyWait) or U.WAIT, 1))
    local side

    -- 0) pre-pull / ghoul
    if not S.inCombat and not S.boneShield and M.KnowsSpell(ID.bone) and ready(S, ID.bone) then
        return "bone", false, string.format(L("Vor dem Pull: %s"), SN(ID.bone) or "?")
    end
    if not S.ghoul and ready(S, ID.raise) then
        return "raise", S.inCombat, string.format(L("Ghul fehlt: %s"), SN(ID.raise) or "?")
    end
    if not S.targetOK then return nil end
    if not S.inCombat and BossTarget(S) then
        side = {}
        if ready(S, ID.army) then side[#side + 1] = { "army", "glow" } end
        if S.gargoyleKnown and M.DkCD(ID.garg, now) <= S.wait and PotionWanted(S) then side[#side + 1] = { "pot", "glow" } end
    end

    -- state for the conditions
    local proc, _, procName = M.HasAura(M.DK_UH_PROCS)
    S.gargProc, S.gargProcName = proc, procName
    S.gargCasts = Casts(S, ID.garg)
    S.ttd = S.inCombat and M.TargetTTD(now, true) or nil
    S.gargCD = S.gargoyleKnown and M.DkCD(ID.garg, now) or 999
    local R = S.runes.ready
    local bloodCount, deathReady = R.B + R.D, R.D
    S.swap = SwapActive()
    local garg = S.inCombat and GargState(S) or nil
    local skippedRange, tail = false, nil -- tail: the waiting Gargoyle's reason, added to later notes

    local function try(key, id, unit, note, urgent)
        local a = M.DkAvail(S, id, unit)
        if a and a <= S.wait then return key, urgent or false, note or SN(id) end
        if a == nil and unit and M.KnowsSpell(id) and M.DkCD(id, now) < 999 and not M.InRange(id, unit) then skippedRange = true end
    end
    local function out(key, urgent, note, prep, extra)
        if extra then side = side or {}; for _, e in ipairs(extra) do side[#side + 1] = e end end
        if tail and note then note = note .. " | " .. tail end
        return key, urgent, note, prep, side
    end

    -- 1) presence swap, back to Blood Presence after the Gargoyle
    if S.swap and S.inCombat and S.presence == "unholy" and garg ~= "go" and garg ~= "proc" then
        local a = M.DkAvail(S, ID.bpres)
        if a and a <= S.wait then return out("bpres", false, string.format(L("Zurück in die %s"), SN(ID.bpres) or "?")) end
        side = side or {}; side[#side + 1] = { "bpres", "prep" }
    end

    -- 2) diseases
    local k, u, n, side2
    if S.glyphDisease and S.ff and S.bp and math.min(S.ffRemain, S.bpRemain) <= U.PEST_GLYPH then
        k, u, n = try("pest", ID.pest, "target", string.format(L("%s: beide Krankheiten auffrischen"), SN(ID.pest) or "?"))
        if k then return out(k, u, n) end
    end
    if not S.ff or S.ffRemain <= U.DISEASE_REFRESH then
        k, u, n = try("it", ID.it, "target", string.format(L(S.ff and "%s läuft aus" or "%s fehlt"), SN(ID.ff) or "?"))
        if k then return out(k, u, n) end
    end
    if not S.bp or S.bpRemain <= U.DISEASE_REFRESH then
        k, u, n = try("ps", ID.ps, "target", string.format(L(S.bp and "%s läuft aus" or "%s fehlt"), SN(ID.bp) or "?"))
        if k then return out(k, u, n) end
    end

    -- 3) Gargoyle with a proc: at once
    local gargWhy
    if garg == "proc" then
        gargWhy = string.format(L("%s mit %s"), SN(ID.garg) or "?", procName or "?")
        k, u, n, _, side2 = GargStep(S, gargWhy)
        if k ~= "wait_upres" then return out(k, u, n, nil, side2) end
        side = side or {}; side[#side + 1] = { "upres", "prep" }
    end

    -- 4) Ghoul Frenzy
    if S.ghoulFrenzyKnown and S.ghoul and S.inCombat then
        local up, remain = GhoulFrenzy()
        if not up or remain <= U.GF_REFRESH then
            k, u, n = try("gfrenzy", ID.gfrenzy, nil)
            if k then return out(k, u, n) end
        end
    end

    local desoMissing = (S.desolationTalent or 0) > 0 and not S.desolation
    if S.aoe then
        -- AoE: Pestilence to spread, Death and Decay, Blood Strike for Desolation, Blood Boil
        local _, lastPest = Casts(S, ID.pest)
        if S.ff and S.bp and (not lastPest or now - lastPest >= U.AOE_PEST_EVERY) then
            k, u, n = try("pest", ID.pest, "target", string.format(L("Verbreiten: %s"), SN(ID.pest) or "?"))
            if k then return out(k, u, n) end
        end
        if S.diseases and not desoMissing then
            k, u, n = try("dnd", ID.dnd, nil)
            if k then return out(k, u, n) end
        end
        if desoMissing then
            k, u, n = try("bs", ID.bs, "target", string.format(L("%s fehlt"), SN(M.DK_DESOLATION_BUFFS[1]) or "?"))
            if k then return out(k, u, n) end
        end
        k, u, n = try("bb", ID.bb, nil)
        if k then return out(k, u, n) end
        k, u, n = try("ss", ID.ss, "target")
        if k then return out(k, u, n) end
    elseif (S.reaping or 0) > 0 then
        -- 5) Reaping: Blood runes become Death runes, the Death runes go into Scourge Strike
        if R.F == 0 and R.U == 0 and bloodCount == 1 and deathReady == 0 and S.inCombat then
            k, u, n = try("bt", ID.bt, nil, string.format(L("Ernte: %s"), SN(ID.bt) or "?"))
            if k then return out(k, u, n) end
        end
        if deathReady == 0 or (deathReady == 1 and bloodCount == 2) then
            k, u, n = try("bs", ID.bs, "target", string.format(L("Ernte: %s"), SN(ID.bs) or "?"))
            if k then return out(k, u, n) end
        end
        k, u, n = try("ss", ID.ss, "target")
        if k then return out(k, u, n) end
    else
        -- 5) Desolation, 6) Scourge Strike, Blood Strike
        if desoMissing then
            k, u, n = try("bs", ID.bs, "target", string.format(L("%s fehlt"), SN(M.DK_DESOLATION_BUFFS[1]) or "?"))
            if k then return out(k, u, n) end
        end
        k, u, n = try("ss", ID.ss, "target")
        if k then return out(k, u, n) end
        k, u, n = try("bs", ID.bs, "target")
        if k then return out(k, u, n) end
    end

    -- 7) Gargoyle
    if garg == "go" then
        k, u, n, _, side2 = GargStep(S, string.format(L("%s: Krankheiten und Verwüstung aktiv"), SN(ID.garg) or "?"))
        if k ~= "wait_upres" then return out(k, u, n, nil, side2) end
        side = side or {}; side[#side + 1] = { "upres", "prep" }
    elseif garg == "buffs" then
        gargWhy = string.format(L("%s wartet auf Krankheiten/Verwüstung"), SN(ID.garg) or "?"); tail = gargWhy
    elseif garg == "lust" then
        gargWhy = string.format(L("%s wartet auf Kampfrausch/Heldentum"), SN(ID.garg) or "?"); tail = gargWhy
    end

    -- 8) Empower Rune Weapon: all runes empty, never before the Gargoyle
    local soonest = 999
    for i = 1, 6 do soonest = math.min(soonest, S.runes[i].remain) end
    if S.inCombat and soonest > S.wait and (not S.gargoyleKnown or S.gargCD > U.ERW_AFTER_GARG) then
        k, u, n = try("erw", ID.erw, nil, string.format(L("Alle Runen leer: %s"), SN(ID.erw) or "?"))
        if k then return out(k, u, n) end
    end

    -- 9) Death Coil, keeping 60 runic power for a due Gargoyle
    local pool = S.inCombat and S.gargoyleKnown and garg ~= "lust" and S.gargCD <= U.GARG_POOL
    if not pool or S.rp - (M.DK_RP_COST[ID.dc] or 40) >= (M.DK_RP_COST[ID.garg] or 60) then
        k, u, n = try("dc", ID.dc, "target")
        if k then return out(k, u, n) end
    end

    -- 10) Horn of Winter
    if not S.horn or S.rp < 40 then
        k, u, n = try("how", ID.how, nil, not S.horn and string.format(L("%s fehlt"), SN(ID.how) or "?") or nil)
        if k then return out(k, u, n) end
    end

    if skippedRange then return out(nil, false, L("Nicht in Nahkampfreichweite")) end
    tail = nil
    local note = gargWhy or (pool and string.format(L("Runenmacht für %s sparen"), SN(ID.garg) or "?")) or L("Warten auf Runen")
    return out(nil, false, note)
end

-- -----------------------------------------------------------------------------------------------
-- Options (added to the Unholy group of DeathKnight.lua)
-- -----------------------------------------------------------------------------------------------
local args = M.CLASS_OPTIONS.dkUnholy.args
args.dkUnholyWait = { type = "range", name = LF("Unheilig: Wartetoleranz (s)"), order = 4, min = 0, max = 1, step = 0.05, width = "full",
    desc = LF("Ist eine höher priorisierte Fähigkeit innerhalb dieser Zeit bereit, bleibt sie die Empfehlung statt einer niedrigeren (gegen Flackern). 0 = nur was jetzt bereit ist.") }
args.potion = { type = "description", order = 5, fontSize = "medium",
    name = LF("Trank des Tempos: nur im Vorab-Fenster (die ersten 20 s), mit Kampfrausch/Heldentum oder wenn das Ziel in unter 60 s stirbt; eigene Taste, leuchtet vor dem Gargoyle.") }
-- The presence buttons join the bar with the option: out of combat only.
args.dkGargPresence.set = function(_, v)
    if M.InCombatRefuse() then return end
    M.cfg.dkGargPresence = v
    M.DkUnholySyncSet()
end
