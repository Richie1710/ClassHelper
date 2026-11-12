-- ClassHelper: shared tank core (taunt rules, boss tracking, defensive moments) for every tank class.
-- Moved out of PaladinProt.lua; the Protection Paladin and the Blood Death Knight each create one
-- tank instance with M.NewTank{...}:
--   prefix   settings prefix: <prefix>Taunt, <prefix>T_<rule>, <prefix>T_<rule>N/H, <prefix>Def,
--            <prefix>D_<moment>, <prefix>D_buffetN ("pal" keeps the Paladin keys palTaunt, palT_dw, ...)
--   taunts   ordered taunt spells { { key = button key, id = spell ID, unit = "target" | "bossTarget" } };
--            the first one ready (within the look-ahead) wins, the others are the fallback
--   moments  ordered defensive moments this class reacts to (names of M.TANK_MOMENTS)
--   lookahead  readiness look-ahead of the taunts (s)
-- Instance fields: tk.rules (copies of M.TANK_RULES with `opt` set), tk.ruleByNpc, tk.ruleBySpell,
-- tk.state (combat-log tracking: marks, moments, pungentAt, lastRule, bossNpc, tgtGuid, tgtSince).
-- Functions take the instance first: M.TankBossState(tk, S), M.TankTauntReco(tk, S),
-- M.TankMoment(tk, S), M.TankCombatLog(tk, ...), option generators M.TankTauntArgs / M.TankMomentArgs.
--
-- All boss spell and NPC IDs were checked against the local DBM-Icecrown / DBM-Coliseum modules
-- (2026-11-11, Frost Breath 2026-11-12); names only ever come from GetSpellInfo(id).
local M = select(2, ...).M
if not M then return end
local L, E, LF = M.L, M.L_EN, M.LF
local SN = M.SN

M.TANK_TAUNT_SETTLE = 1.5     -- after a taunt cast: no further taunt this long (boss target updates)
M.TANK_OWN_FADE = 1.5         -- my own swap debuff about to fall off: taunt shown blue (prep), not red
M.TANK_TAUNT_SOON = 2.0       -- taunt wanted but all taunts on cooldown: show the soonest up to this long
M.TANK_TARGET_STABLE = 0.5    -- the boss's target must be the same this long before a taunt (cast flips)
M.TANK_FESTER_EMERGENCY = 9   -- Gastric Bloat on the other tank: one below the explosion at 10 -> taunt regardless
M.TANK_PUNGENT_AFTER = 33.5   -- Pungent Blight about this long after the 3rd Inhaled Blight (DBM timer)
M.TANK_PUNGENT_EARLY = 2      -- ... the moment starts this early and ends with the window after it
M.TANK_BUFFET_IDS = { 70127, 72528, 72529, 72530 }

-- -----------------------------------------------------------------------------------------------
-- Boss rules
-- -----------------------------------------------------------------------------------------------
-- Taunt rules. kind "stacks": the swap debuff is read from the auras (UnitDebuff on the boss's
-- target and on me: stacks 4th, spell ID 11th value), so death, a battle res or a missed combat log
-- event never leaves stale counts. Two modes:
--   mode "clear" (default): taunt when the other tank has >= the threshold and my own stacks are 0
--     (a new stack on top of old ones adds up); while mine fall off within TANK_OWN_FADE s the button
--     is shown blue only.
--   mode "leapfrog": taunt when the other tank has >= the threshold and my stacks are below theirs,
--     or equal and theirs are newer (later expiry = the more recent stack); used where the debuff
--     never falls off before the swap and carrying stacks over is the intended tactic.
-- kind "cast": the boss's cast (or its aura) marks its target for `window` s (combat log); taunt
-- when the boss targets that player.
-- Settings per instance: <prefix>T_<key> = on/off, .. "N" = threshold, .. "H" = heroic threshold.
--
-- Per boss (durations from the local DBM timers and Wowhead WotLK, tactics from warcraft.wiki.gg):
--   Lady Deathwhisper, Touch of Insignificance: 30 s, a stack about every 9-15 s -> "clear".
--   Festergut, Gastric Bloat: 100 s (DBM timerGastricBloat, Wowhead 1.667 min), a stack about every
--     13 s, 10 stacks explode -> "clear" (own == 0): carrying stacks over would be lethal. With the
--     100 s duration the taunt usually comes at 7-8 stacks on the other tank (own stacks gone).
--     Safety: at M.TANK_FESTER_EMERGENCY (9) stacks on the other tank, one below the explosion, the
--     taunt is red anyway, own stacks or not (rule field `emergency`).
--   Professor Putricide, Mutated Plague (phase 3): a stack every 10 s on the tank; it lasts 60 s+
--     (Wowhead lists 3 min) and heals Putricide for every stack when it expires or is removed, so it
--     is never left to fall off: the tanks alternate A2/B2/A3/B3/... (warcraft.wiki.gg) -> "leapfrog".
--   Sindragosa, Mystic Buffet (phase 3): 8 s (DBM), refreshed every 6 s -> "clear".
--   Gormok, Impale: 40 s (Wowhead), every 8-10 s -> "clear".
M.TANK_RULES = {
    { key = "dw", label = "Lady Todeswisper", npc = { 36855 }, kind = "stacks",
      ids = { 71204 }, n = 3, min = 2, max = 5 },                                  -- Touch of Insignificance
    { key = "saurfang", label = "Todesbringer Saurfang", npc = { 37813 }, kind = "cast",
      ids = { 72410 }, window = 20 },                                               -- Rune of Blood
    { key = "fester", label = "Fauldarm", npc = { 36626 }, kind = "stacks",
      ids = { 72219, 72551, 72552, 72553 }, n = 6, min = 6, max = 9,                -- Gastric Bloat
      emergency = M.TANK_FESTER_EMERGENCY },
    { key = "putri", label = "Professor Seuchenmord", npc = { 36678 }, kind = "stacks", mode = "leapfrog",
      ids = { 72451, 72463, 72671, 72672 }, n = 2, min = 1, max = 4 },             -- Mutated Plague (P3)
    { key = "sindra", label = "Sindragosa", npc = { 36853 }, kind = "stacks",
      ids = { 70127, 72528, 72529, 72530 }, n = 3, min = 2, max = 6 },             -- Mystic Buffet (P3)
    { key = "gormok", label = "Gormok der Pfähler", npc = { 34796 }, kind = "stacks",
      ids = { 66331, 67477, 67478, 67479 }, n = 3, min = 1, max = 5, h = 2 },      -- Impale (heroic 2)
    { key = "lk", label = "Der Lichkönig (heroisch)", npc = { 36597 }, kind = "cast",
      ids = { 69409, 73797, 73798, 73799 }, window = 5, heroicOnly = true, off = true }, -- Soul Reaper
}

-- Defensive moments from the combat log. window = seconds the moment lasts; tanking = only while I am
-- the boss's tank (threat API); off = default off; spell = ID whose name labels it; order = option order.
--   frenzy  Saurfang Frenzy (aura on the boss)
--   pungent Festergut Pungent Blight cast, also predicted M.TANK_PUNGENT_AFTER s after the 3rd inhale
--   reaper  The Lich King's Soul Reaper on me
--   stomp   Gormok's Staggering Stomp: a short raid-wide knock-down a tank usually doesn't need a
--           defensive for, so off by default
--   buffet  Sindragosa's Mystic Buffet on me at <prefix>D_buffetN stacks (from my debuffs)
--   breath  Sindragosa's Frost Breath cast (DBM-Icecrown SPELL_CAST_START, normal/heroic 10/25) while I
--           tank her: a frontal frost (magic) hit; only instances that list it use it (Death Knight: AMS)
M.TANK_MOMENTS = {
    frenzy = { ids = { [72737] = true }, window = 8, tanking = true, spell = 72737, order = 2 },
    inhale = { ids = { [69166] = true, [71912] = true } },                                  -- Festergut Inhaled Blight (on the boss)
    pungent = { ids = { [69195] = true, [71219] = true, [73031] = true, [73032] = true }, window = 4, spell = 69195, order = 3 },
    reaper = { ids = { [69409] = true, [73797] = true, [73798] = true, [73799] = true }, window = 6, spell = 69409, order = 4 },
    stomp = { ids = { [66330] = true, [67647] = true, [67648] = true, [67649] = true }, window = 3, off = true, spell = 66330, order = 5 },
    buffet = { spell = 70127, order = 6 },
    breath = { ids = { [69649] = true, [71056] = true, [71057] = true, [71058] = true, [73061] = true, [73062] = true, [73063] = true, [73064] = true },
               window = 3, tanking = true, spell = 69649, order = 8 },
}

-- -----------------------------------------------------------------------------------------------
-- Texts
-- -----------------------------------------------------------------------------------------------
E["Lady Todeswisper"] = "Lady Deathwhisper"
E["Todesbringer Saurfang"] = "Deathbringer Saurfang"
E["Fauldarm"] = "Festergut"
E["Professor Seuchenmord"] = "Professor Putricide"
E["Sindragosa"] = "Sindragosa"
E["Gormok der Pfähler"] = "Gormok the Impaler"
E["Der Lichkönig (heroisch)"] = "The Lich King (heroic)"
E["Spott-Empfehlung"] = "Taunt recommendation"
E["Stapel"] = "Stacks"
E["Stapel (heroisch)"] = "Stacks (heroic)"
E["Verteidigung bei Boss-Mechaniken"] = "Defensives on boss mechanics"
E["Mystischer Puffer: Stapel auf dir"] = "Mystic Buffet: stacks on you"
E["Spott: %s hat %d Stapel %s (du: %d)"] = "Taunt: %s has %d stacks of %s (you: %d)"
E["Spott: %s auf %s"] = "Taunt: %s on %s"
E["Notfall: %s hat %d Stapel"] = "Emergency: %s has %d stacks"
E["%s nicht bereit - %s"] = "%s not ready - %s"
E["Spott nötig - Boss ins Ziel nehmen: %s"] = "Taunt needed - target the boss: %s"
E["Verteidigung: %s"] = "Defensive: %s"

-- -----------------------------------------------------------------------------------------------
-- Instances
-- -----------------------------------------------------------------------------------------------
function M.NewTank(def)
    local tk = { prefix = def.prefix, taunts = def.taunts, moments = def.moments or {},
        lookahead = def.lookahead or M.LOOKAHEAD, state = { marks = {}, moments = {} },
        rules = {}, ruleByNpc = {}, ruleBySpell = {}, momentSet = {} }
    local p = def.prefix
    tk.optTaunt, tk.optDef = p .. "Taunt", p .. "Def"
    for _, base in ipairs(M.TANK_RULES) do
        local r = {}
        for k, v in pairs(base) do r[k] = v end
        r.opt = p .. "T_" .. base.key
        r.idSet = {}
        for _, id in ipairs(r.ids) do tk.ruleBySpell[id] = r; r.idSet[id] = true end
        for _, npc in ipairs(r.npc) do tk.ruleByNpc[npc] = r end
        tk.rules[#tk.rules + 1] = r
    end
    for _, name in ipairs(tk.moments) do tk.momentSet[name] = true end
    -- settings (profile)
    local D = M.DEFAULTS.profile
    D[tk.optTaunt] = true
    for _, r in ipairs(tk.rules) do
        D[r.opt] = not r.off
        if r.n then D[r.opt .. "N"] = r.n end
        if r.h then D[r.opt .. "H"] = r.h end
    end
    D[tk.optDef] = true
    for _, name in ipairs(tk.moments) do D[p .. "D_" .. name] = not M.TANK_MOMENTS[name].off end
    if tk.momentSet.buffet then D[p .. "D_buffetN"] = 5 end
    return tk
end

-- -----------------------------------------------------------------------------------------------
-- Stacks, heroic
-- -----------------------------------------------------------------------------------------------
-- My own debuff from a list of IDs (the per-update aura scan): stacks (0 = none), remaining, expiry.
local function OwnDebuff(ids)
    local up, remain, _, _, count, e = M.HasDebuff(ids)
    if not up then return 0, 0, 0 end
    return math.max(count or 0, 1), remain, (e and e.expires) or 0
end
M.TankOwnDebuff = OwnDebuff

-- Stacks of a rule's debuff on a unit, read from its auras: stacks (0 = none) and expiry (0 = unknown).
-- Matched by spell ID, by name as a fallback (cores with other difficulty IDs).
function M.TankUnitStacks(unit, rule)
    if not unit or not UnitExists(unit) then return 0, 0 end
    if UnitIsUnit(unit, "player") then
        local n, _, exp = OwnDebuff(rule.ids)
        return n, exp
    end
    if not rule.nameSet then
        rule.nameSet = {}
        for _, id in ipairs(rule.ids) do local n = SN(id); if n then rule.nameSet[n] = true end end
    end
    for i = 1, 40 do
        local n, _, _, count, _, _, expires, _, _, _, spellId = UnitDebuff(unit, i)
        if not n then break end
        if (spellId and rule.idSet[spellId]) or rule.nameSet[n] then return math.max(count or 0, 1), expires or 0 end
    end
    return 0, 0
end

-- Heroic: 3/4 (10/25 heroic), or ICC on cores that report 1/2 with the dynamic flag (as DBM-Core).
function M.TankHeroic()
    local _, instType, diff, _, _, dynDiff, isDynamic = GetInstanceInfo()
    if instType ~= "raid" then return false end
    if isDynamic and dynDiff == 1 then return true end
    if GetInstanceDifficulty and (GetInstanceDifficulty() == 3 or GetInstanceDifficulty() == 4) then return true end
    return diff == 3 or diff == 4
end

-- -----------------------------------------------------------------------------------------------
-- Combat log tracking (cast marks, defensive moments)
-- -----------------------------------------------------------------------------------------------
-- T.marks[guid][rule key] = time of the boss cast on that player, T.moments[name] = { at, untilT },
-- T.pungentAt = expected Pungent Blight, T.lastRule = last rule whose spell was seen in a SPELL_*
-- event, T.bossNpc = boss of the current rules, T.tgtGuid / T.tgtSince = the boss's target and since
-- when. Reset on combat end and boss change. Swap-debuff stacks are not tracked here: they come
-- from the auras (M.TankUnitStacks).
function M.TankReset(tk)
    local T = tk.state
    T.marks, T.moments = {}, {}
    T.pungentAt, T.lastRule, T.bossNpc, T.tgtGuid, T.tgtSince = nil, nil, nil, nil, nil
end

-- Boss change: drop what other bosses' rules collected (the new boss's own events may arrive
-- before its unit is seen, so they stay).
function M.TankKeepOnly(tk, key)
    local T = tk.state
    for _, perRule in pairs(T.marks) do
        for k in pairs(perRule) do if k ~= key then perRule[k] = nil end end
    end
    if key ~= "fester" then T.pungentAt = nil end
end

local function Moment(T, name, window, now)
    T.moments[name] = { at = now, untilT = now + window }
end

-- 3.3.5: timestamp, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId,
-- spellName, school, then auraType and amount for the aura events (APPLIED has no amount).
-- Only SPELL_* events carry a spell ID in the 9th place (SWING_DAMAGE has the damage there).
function M.TankCombatLog(tk, _, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, spellId, spellName, school, auraType, amount)
    if not spellId or type(event) ~= "string" or event:sub(1, 6) ~= "SPELL_" then return end
    local T, now = tk.state, GetTime()
    local rule = tk.ruleBySpell[spellId]
    if rule then
        T.lastRule = rule
        if rule.kind == "cast" then
            if dstGUID and (event == "SPELL_CAST_SUCCESS" or event == "SPELL_AURA_APPLIED") then
                T.marks[dstGUID] = T.marks[dstGUID] or {}
                T.marks[dstGUID][rule.key] = now
            elseif dstGUID and event == "SPELL_AURA_REMOVED" and T.marks[dstGUID] then
                T.marks[dstGUID][rule.key] = nil
            end
        end
    end
    local DF = M.TANK_MOMENTS
    if DF.frenzy.ids[spellId] and event == "SPELL_AURA_APPLIED" then
        Moment(T, "frenzy", DF.frenzy.window, now)
    elseif DF.inhale.ids[spellId] and (event == "SPELL_AURA_APPLIED" or event == "SPELL_AURA_APPLIED_DOSE") then
        if (tonumber(amount) or 1) >= 3 then T.pungentAt = now + M.TANK_PUNGENT_AFTER end
    elseif DF.pungent.ids[spellId] and event == "SPELL_CAST_START" then
        Moment(T, "pungent", DF.pungent.window, now)
        T.pungentAt = nil
    elseif DF.reaper.ids[spellId] and (event == "SPELL_CAST_SUCCESS" or event == "SPELL_AURA_APPLIED") and dstGUID and dstGUID == UnitGUID("player") then
        Moment(T, "reaper", DF.reaper.window, now)
    elseif DF.stomp.ids[spellId] and event == "SPELL_CAST_START" then
        Moment(T, "stomp", DF.stomp.window, now)
    elseif DF.breath.ids[spellId] and event == "SPELL_CAST_START" then
        Moment(T, "breath", DF.breath.window, now)
    end
end

-- -----------------------------------------------------------------------------------------------
-- The boss and its target
-- -----------------------------------------------------------------------------------------------
local BOSS_UNITS = { "target", "boss1", "boss2", "boss3", "boss4", "focus" }
local function Hostile(u) return UnitExists(u) and not UnitIsDead(u) and UnitCanAttack("player", u) end

-- Boss unit and its rule: a unit whose NPC ID belongs to a rule (target first); otherwise the target
-- when its GUID gives no NPC ID at all (unusual GUIDs) with the rule last seen in the combat log.
function M.TankFindBoss(tk)
    for _, u in ipairs(BOSS_UNITS) do
        if Hostile(u) then
            local rule = tk.ruleByNpc[M.NpcIdFromGUID(UnitGUID(u)) or 0]
            if rule then return u, rule, M.NpcIdFromGUID(UnitGUID(u)) end
        end
    end
    if Hostile("target") and not M.NpcIdFromGUID(UnitGUID("target")) and tk.state.lastRule then
        return "target", tk.state.lastRule, nil
    end
end

-- Adds S.boss (unit), S.bossRule, S.bossTarget (unit of the boss's target), S.bossTargetIsMe,
-- S.bossTargetStable (the same target for TANK_TARGET_STABLE s), S.isTanking (threat API: I am the
-- boss's tank; a brief target flip during a cast doesn't change it), S.bossOnTarget (the boss is my
-- target, so the fixed taunt macros hit it). Resets the tracking on combat end and when another boss
-- with rules shows up.
function M.TankBossState(tk, S)
    local T = tk.state
    -- UnitAffectingCombat is false while dead: a tank death mid-fight must not drop the tracking
    -- (Rune of Blood marks, pungentAt); it resets once the player is alive and out of combat.
    if S.inCombat then T.inCombat = true
    elseif T.inCombat and not UnitIsDeadOrGhost("player") then T.inCombat = false; M.TankReset(tk) end
    local u, rule, npc = M.TankFindBoss(tk)
    if npc then
        if T.bossNpc and T.bossNpc ~= npc then M.TankKeepOnly(tk, rule.key) end
        T.bossNpc = npc
    end
    S.boss, S.bossRule, S.isTanking = u, rule, false
    if u then
        S.isTanking = UnitDetailedThreatSituation and UnitDetailedThreatSituation("player", u) and true or false
        local tu = (u == "target") and "targettarget" or (u .. "target")
        if UnitExists(tu) then
            S.bossTarget = tu
            S.bossTargetIsMe = UnitIsUnit(tu, "player") and true or false
            local g = UnitGUID(tu)
            if g ~= T.tgtGuid then T.tgtGuid, T.tgtSince = g, S.now end
            S.bossTargetStable = S.now - (T.tgtSince or S.now) >= M.TANK_TARGET_STABLE
        else
            T.tgtGuid = nil
        end
        S.bossOnTarget = (u == "target") or (UnitExists("target") and UnitIsUnit("target", u)) or false
    end
end

-- -----------------------------------------------------------------------------------------------
-- Defensive moments
-- -----------------------------------------------------------------------------------------------
-- The current boss moment: text (for the note) and moment name, nil when none. Checked in the order
-- of tk.moments, each only when its setting is on (and <prefix>Def). The class maps the name to its
-- defensive (Paladin: Divine Protection for all; Death Knight: M.DK_MOMENT_DEFENSIVE).
function M.TankMoment(tk, S)
    local cfg, T, now, p = M.cfg, tk.state, S.now, tk.prefix
    if not cfg[tk.optDef] then return nil end
    local function active(name)
        local m = T.moments[name]
        return m and now <= m.untilT and now >= m.at
    end
    for _, name in ipairs(tk.moments) do
        if cfg[p .. "D_" .. name] then
            if name == "pungent" then
                if active("pungent") or (T.pungentAt and now >= T.pungentAt - M.TANK_PUNGENT_EARLY and now <= T.pungentAt + M.TANK_MOMENTS.pungent.window) then
                    return SN(69195), name
                end
            elseif name == "buffet" then
                local n = OwnDebuff(M.TANK_BUFFET_IDS)
                if n >= (tonumber(cfg[p .. "D_buffetN"]) or 5) then return string.format("%s %d", SN(70127) or "?", n), name end
            elseif active(name) then
                -- the boss must be found and I its tank (threat API) for the tanking moments
                local m = M.TANK_MOMENTS[name]
                if not m.tanking or (S.boss and S.isTanking) then return SN(m.spell), name end
            end
        end
    end
end

-- -----------------------------------------------------------------------------------------------
-- Taunt slot
-- -----------------------------------------------------------------------------------------------
function M.TankTauntThreshold(rule)
    local cfg = M.cfg
    if rule.h and M.TankHeroic() then return tonumber(cfg[rule.opt .. "H"]) or rule.h end
    return tonumber(cfg[rule.opt .. "N"]) or rule.n
end

-- Why the other player needs to be taunted off: note text and prep (true = not yet, show blue), nil
-- when not. See the rule modes above.
function M.TankTauntReason(tk, S, rule, unit)
    local name = UnitName(unit) or "?"
    if rule.kind == "stacks" then
        local n, theirExp = M.TankUnitStacks(unit, rule)
        -- "clear" safety (Festergut): one stack below the explosion -> red, whatever my own stacks are
        if rule.emergency and rule.mode ~= "leapfrog" and n >= rule.emergency then
            return string.format(L("Notfall: %s hat %d Stapel"), name, n)
        end
        if n < M.TankTauntThreshold(rule) then return nil end
        local mine, remain, myExp = OwnDebuff(rule.ids)
        local why = string.format(L("Spott: %s hat %d Stapel %s (du: %d)"), name, n, SN(rule.ids[1]) or "?", mine)
        if rule.mode == "leapfrog" then
            if mine < n or (mine == n and theirExp > myExp) then return why end
            return nil
        end
        if mine == 0 then return why end
        if remain <= M.TANK_OWN_FADE then return why, true end -- mine are about to fall off: blue only
        return nil
    end
    local guid = UnitGUID(unit)
    local marks = tk.state.marks[guid]
    local at = marks and marks[rule.key]
    if not at or S.now - at > rule.window then return nil end
    local mine = tk.state.marks[UnitGUID("player")]
    if mine and mine[rule.key] and S.now - mine[rule.key] <= rule.window then return nil end
    return string.format(L("Spott: %s auf %s"), SN(rule.ids[1]) or "?", name)
end

-- Needs M.TankBossState(tk, S) first. -> key, urgent, note, prep (S.tauntHint when a taunt is wanted
-- but not possible: boss not my target, all taunts on cooldown).
function M.TankTauntReco(tk, S)
    local cfg = M.cfg
    local rule, tu = S.bossRule, S.bossTarget
    if not cfg[tk.optTaunt] or not S.inCombat or not rule or not tu or S.bossTargetIsMe or S.isTanking then return nil end
    if not cfg[rule.opt] or (rule.heroicOnly and not M.TankHeroic()) then return nil end
    if not UnitIsPlayer(tu) then return nil end
    if not S.bossTargetStable then return nil end -- a brief target flip during a cast
    local reason, prep = M.TankTauntReason(tk, S, rule, tu)
    if not reason then return nil end
    if not S.bossOnTarget then S.tauntHint = reason; return nil end -- the macros work on my target only
    for _, t in ipairs(tk.taunts) do -- a taunt just cast: wait for the boss to turn
        if S.now - (M.lastCastAt[SN(t.id) or ""] or -100) < M.TANK_TAUNT_SETTLE then return nil end
    end
    local LA = tk.lookahead
    local fallback = string.format(L("%s nicht bereit - %s"), SN(tk.taunts[1].id) or "?", reason)
    local soonI, soonCd
    for i, t in ipairs(tk.taunts) do
        local cd = M.Avail(S, t.id, t.unit == "bossTarget" and tu or "target")
        local note = i == 1 and reason or fallback
        if cd and cd <= LA then return t.key, not prep, note, prep end
        if cd and (not soonCd or cd < soonCd) then soonI, soonCd = i, cd end
    end
    -- all cooling down: the sooner one (blue until ready)
    if soonI and soonCd <= M.TANK_TAUNT_SOON then
        return tk.taunts[soonI].key, not prep, soonI == 1 and reason or fallback, prep
    end
    S.tauntHint = reason
end

-- -----------------------------------------------------------------------------------------------
-- Option generators
-- -----------------------------------------------------------------------------------------------
-- Taunt group args: the master toggle (desc = German key of the class's explanation) and per rule
-- an on/off toggle, the threshold and the heroic threshold.
function M.TankTauntArgs(tk, descKey)
    local cfg = function() return M.cfg end
    local args = {
        [tk.optTaunt] = { type = "toggle", name = LF("Spott-Empfehlung"), order = 1, width = "full", desc = LF(descKey) },
    }
    for i, r in ipairs(tk.rules) do
        local base = 10 * i
        local off = function() return not cfg()[tk.optTaunt] or not cfg()[r.opt] end
        args[r.opt] = { type = "toggle", order = base, width = r.n and "double" or "full", disabled = function() return not cfg()[tk.optTaunt] end,
            name = function() return L(r.label) .. " - " .. (SN(r.ids[1]) or "?") end }
        if r.n then
            args[r.opt .. "N"] = { type = "range", name = LF("Stapel"), order = base + 1, min = r.min, max = r.max, step = 1, disabled = off }
        end
        if r.h then
            args[r.opt .. "H"] = { type = "range", name = LF("Stapel (heroisch)"), order = base + 2, min = r.min, max = r.max, step = 1, disabled = off }
        end
    end
    return args
end

-- Defensive-moment toggles into `args` (order from M.TANK_MOMENTS; the buffet threshold right after it),
-- disabled while <prefix>Def is off.
function M.TankMomentArgs(tk, args)
    local p = tk.prefix
    for _, name in ipairs(tk.moments) do
        local m = M.TANK_MOMENTS[name]
        args[p .. "D_" .. name] = { type = "toggle", order = m.order, width = "full", disabled = function() return not M.cfg[tk.optDef] end,
            name = function() return SN(m.spell) or "?" end }
    end
    if tk.momentSet.buffet then
        args[p .. "D_buffetN"] = { type = "range", name = LF("Mystischer Puffer: Stapel auf dir"), order = M.TANK_MOMENTS.buffet.order + 1, min = 2, max = 10, step = 1,
            disabled = function() return not M.cfg[tk.optDef] or not M.cfg[p .. "D_buffet"] end }
    end
    return args
end
