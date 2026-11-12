-- ClassHelper: Protection Paladin rotation (see the spec's "Protection" part).
--
-- Contract (called by M.Pal.Update every 0.1 s while the Prot bar is shown):
--   M.PalProtReco(S) -> key, urgent, note, prep
--     S     = M.PalState(): now, rota, aoe, usingPP, targetOK, targetHpPct, hpPct, manaPct, moving,
--             inCombat, sealWantedId, sealId, sealRemain, sealOK, rfWanted, rfActive, judgementId,
--             forbearance; this file adds boss, bossRule, bossTarget, bossTargetIsMe, bossOnTarget,
--             bossTargetStable, isTanking (see M.PalProtBossState)
--     key   = a button key of M.ROTA_SETS.prot (hor, rd, dprot, loh, dshield, rf, seal, sealaoe, hs,
--             judge, hotr, cons, sor, how, avs, plea) or nil (no glow, one-button idle)
--     urgent = red glow instead of green; note = text for the info line (German key through M.L)
--     prep  = show the button blue ("not yet") even when it is clickable
--   M.PalProtCombatLog(...) gets every combat log event (3.3.5 layout) while in Prot mode.
--
-- Priority: defensive slot (M.PalProtDefensiveReco) > taunt (M.PalProtTauntReco) > Righteous Fury >
-- seal > Avenger's Shield on the pull > Holy Shield > 969 (Judgement > Hammer of the Righteous >
-- Consecration > Shield of Righteousness; AoE mode: Hammer, Consecration first) > Hammer of Wrath
-- (target <= 20 %) > Avenger's Shield > Divine Plea > the ability that comes off cooldown next.
-- Readiness = known, usable (IsUsableSpell), in range where the spell has one, and its cooldown
-- (the GCD ignored, like M.KnownReady for the Mage) ends within LOOKAHEAD s; the button shows blue
-- ("prep") until it is really clickable, so the glow doesn't jump to a lower spell for 0.3 s.
--
-- Boss rules, boss tracking, taunt and defensive moments live in Classes\TankCore.lua (shared with
-- the Blood Death Knight); this file creates the Paladin's tank instance M.palTank (settings prefix
-- "pal": palTaunt, palT_<rule>, palDef, palD_<moment>, ...) and keeps the old names as aliases.
local M = select(2, ...).M
if not M then return end
local L, E, LF = M.L, M.L_EN, M.LF
local ID = M.PAL_ID

M.PAL_PROT_LOOKAHEAD = 0.3   -- a spell ready within this many seconds still counts as "next"
-- shared tank constants (Classes\TankCore.lua; the code reads the M.TANK_* values)
M.PAL_TAUNT_SETTLE, M.PAL_OWN_FADE, M.PAL_TAUNT_SOON = M.TANK_TAUNT_SETTLE, M.TANK_OWN_FADE, M.TANK_TAUNT_SOON
M.PAL_TARGET_STABLE, M.PAL_FESTER_EMERGENCY = M.TANK_TARGET_STABLE, M.TANK_FESTER_EMERGENCY
M.PAL_PUNGENT_AFTER, M.PAL_PUNGENT_EARLY, M.PAL_BUFFET_IDS = M.TANK_PUNGENT_AFTER, M.TANK_PUNGENT_EARLY, M.TANK_BUFFET_IDS
M.PAL_DEF = M.TANK_MOMENTS

-- The Paladin's tank instance: Hand of Reckoning on the boss, else Righteous Defense on the boss's
-- target; Divine Protection for every boss moment (order as before the move).
M.palTank = M.NewTank({ prefix = "pal", lookahead = M.PAL_PROT_LOOKAHEAD,
    taunts = { { key = "hor", id = ID.hor, unit = "target" }, { key = "rd", id = ID.rd, unit = "bossTarget" } },
    moments = { "reaper", "pungent", "frenzy", "stomp", "buffet" } })
local TK = M.palTank
M.PAL_TAUNT_RULES, M.PAL_RULE_BY_NPC, M.PAL_RULE_BY_SPELL = TK.rules, TK.ruleByNpc, TK.ruleBySpell

-- Settings (profile); palTaunt, palT_*, palDef, palD_* come from M.NewTank
local D = M.DEFAULTS.profile
D.palDefHp = true
D.palDefDPPct, D.palDefLoHPct = 35, 15
D.palDefDS, D.palDefDSPct = false, 10

-- -----------------------------------------------------------------------------------------------
-- Texts
-- -----------------------------------------------------------------------------------------------
E["Schutz: Spott"] = "Protection: taunt"
E["Schutz: Verteidigung"] = "Protection: defensives"
E["Hand der Abrechnung (rot), bei Abklingzeit Rechtschaffene Verteidigung auf das Ziel des Bosses: wenn der Boss einen anderen Spieler angreift, der die Wechsel-Schwächung ab der Schwelle trägt, und deine eigenen Stapel weg sind (Seuchenmord: wenn du weniger Stapel hast). Nie, solange du den Boss tankst. Der Boss muss dein Ziel sein."] =
    "Hand of Reckoning (red), Righteous Defense on the boss's target while it is on cooldown: when the boss attacks another player who carries the swap debuff at the threshold or more and your own stacks are gone (Putricide: when you have fewer stacks). Never while you tank the boss. The boss must be your target."
E["Göttlicher Schutz (rot) bei: Saurfangs Raserei (wenn du ihn tankst), Fauldarms Stechender Seuche (auch kurz vor der erwarteten nach dem 3. Einatmen), Seelenernter auf dir, Gormoks Stampfen (Standard aus), Sindragosas Mystischem Puffer auf dir ab den eingestellten Stapeln. Nur wenn bereit und ohne Vorahnung."] =
    "Divine Protection (red) on: Saurfang's Frenzy (when you tank him), Festergut's Pungent Blight (also shortly before the expected one after the 3rd inhale), Soul Reaper on you, Gormok's Stomp (off by default), Sindragosa's Mystic Buffet on you at the set stacks. Only when ready and without Forbearance."
E["Lebens-Schwellen"] = "Health thresholds"
E["%s bei Leben unter (%%)"] = "%s below health (%%)"
E["Gottesschild als letzte Rettung"] = "Divine Shield as last resort"
E["Standard aus: für Tanks nur als letzte Rettung gedacht."] = "Off by default: for tanks only meant as a last resort."
E["Leben %d%%: %s"] = "Health %d%%: %s"
E["%s fehlt"] = "%s missing"
E["Kein Siegel: %s"] = "No seal: %s"
E["Falsches Siegel: %s"] = "Wrong seal: %s"
E["Pull: %s"] = "Pull: %s"
E["Rota: %s"] = "Rotation: %s"
E["AoE: %s"] = "AoE: %s"
E["Ziel unter 20%%: %s"] = "Target below 20%%: %s"
E["Nächste: %s"] = "Next: %s"
E["%s (%s ausgelöst)"] = "%s (%s triggered)"

-- -----------------------------------------------------------------------------------------------
-- Spell helpers (Classes\Common.lua) and the tank core (Classes\TankCore.lua) under the old names
-- -----------------------------------------------------------------------------------------------
local SN = M.SN
M.PalSN = SN
M.PalCD = M.SpellCD
M.PalAvail = M.Avail
local InRange, Avail = M.InRange, M.Avail
local function Ready(S, id, unit) return M.Ready(S, id, unit, M.PAL_PROT_LOOKAHEAD) end

M.PalUnitStacks, M.PalHeroic = M.TankUnitStacks, M.TankHeroic
M.palProt = TK.state
function M.PalProtReset() M.TankReset(TK) end
function M.PalProtKeepOnly(key) M.TankKeepOnly(TK, key) end
function M.PalProtCombatLog(...) M.TankCombatLog(TK, ...) end
function M.PalProtFindBoss() return M.TankFindBoss(TK) end
function M.PalProtBossState(S) M.TankBossState(TK, S) end
M.PalTauntThreshold = M.TankTauntThreshold
function M.PalTauntReason(S, rule, unit) return M.TankTauntReason(TK, S, rule, unit) end

-- -----------------------------------------------------------------------------------------------
-- Defensive slot
-- -----------------------------------------------------------------------------------------------
local function BuffUp(id) return (M.PalHasAura(id)) end

-- Divine Protection / Divine Shield / Lay on Hands castable now (not under Forbearance).
local function DefReady(S, id)
    if S.forbearance then return false end
    return Ready(S, id)
end

-- Text of the current boss moment for Divine Protection (and its name), nil when none.
function M.PalProtMoment(S) return M.TankMoment(TK, S) end

function M.PalProtDefensiveReco(S)
    if not S.inCombat then return nil end
    local cfg = M.cfg
    local hp = S.hpPct
    local shielded = BuffUp(ID.dprot) or BuffUp(ID.dshield)
    local ad = M.PalHasDebuff(ID.ardent) and SN(ID.ardent) or nil -- Ardent Defender's lockout is a debuff
    local function hpNote(id)
        local n = string.format(L("Leben %d%%: %s"), math.floor(hp + 0.5), SN(id) or "?")
        if ad then n = string.format(L("%s (%s ausgelöst)"), n, ad) end
        return n
    end
    if cfg.palDefHp then
        if hp <= (tonumber(cfg.palDefLoHPct) or 15) and DefReady(S, ID.loh) then return "loh", true, hpNote(ID.loh) end
        if cfg.palDefDS and not shielded and hp <= (tonumber(cfg.palDefDSPct) or 10) and DefReady(S, ID.dshield) then
            return "dshield", true, hpNote(ID.dshield)
        end
    end
    if shielded or not DefReady(S, ID.dprot) then return nil end
    local why = M.PalProtMoment(S)
    if why then return "dprot", true, string.format(L("Verteidigung: %s"), why) end
    if cfg.palDefHp and hp <= (tonumber(cfg.palDefDPPct) or 35) then return "dprot", true, hpNote(ID.dprot) end
end

-- -----------------------------------------------------------------------------------------------
-- Taunt slot: Hand of Reckoning (red), Righteous Defense on the boss's target while it cools down
-- -----------------------------------------------------------------------------------------------
-- -> key, urgent, note, prep
function M.PalProtTauntReco(S) return M.TankTauntReco(TK, S) end

-- -----------------------------------------------------------------------------------------------
-- Rotation
-- -----------------------------------------------------------------------------------------------
-- { key, spell ID (function: from the state), range unit, melee only }
local function Judge(S) return S.judgementId end
M.PAL_PROT_ORDER = {
    { "judge", Judge, "target" }, { "hotr", ID.hotr, "target" }, { "cons", ID.cons, nil, true }, { "sor", ID.sor, "target" },
}
M.PAL_PROT_ORDER_AOE = {
    { "hotr", ID.hotr, "target" }, { "cons", ID.cons, nil, true }, { "judge", Judge, "target" }, { "sor", ID.sor, "target" },
}

function M.PalProtRotation(S)
    local LA = M.PAL_PROT_LOOKAHEAD
    -- 1) Righteous Fury (always wanted in Protection)
    if S.rfWanted and not S.rfActive and Ready(S, ID.rf) then
        return "rf", S.inCombat, string.format(L("%s fehlt"), SN(ID.rf) or "?")
    end
    -- 2) seal (AoE mode: Seal of Command via its own button)
    if not S.sealOK and S.sealWantedId and Ready(S, S.sealWantedId) then
        local key = S.aoe and "sealaoe" or "seal"
        if S.sealId then return key, false, string.format(L("Falsches Siegel: %s"), SN(S.sealId) or "?") end
        return key, S.inCombat, string.format(L("Kein Siegel: %s"), SN(S.sealWantedId) or "?")
    end
    if not S.targetOK then return nil end
    local melee = InRange(ID.hotr, "target")
    -- 3) Avenger's Shield on the pull (out of combat or not in melee range yet)
    if (not S.inCombat or not melee) and Ready(S, ID.avs, "target") then
        return "avs", false, string.format(L("Pull: %s"), SN(ID.avs) or "?")
    end
    -- 4) Holy Shield
    local hsUp = BuffUp(ID.hs)
    if not hsUp and (S.inCombat or melee) and Ready(S, ID.hs) then
        return "hs", false, string.format(L("%s fehlt"), SN(ID.hs) or "?")
    end
    -- 5) 969: the first one ready within the look-ahead
    local order = S.aoe and M.PAL_PROT_ORDER_AOE or M.PAL_PROT_ORDER
    local fmt = S.aoe and L("AoE: %s") or L("Rota: %s")
    local soonKey, soonId, soonCd = nil, nil, 999
    for _, e in ipairs(order) do
        local id = type(e[2]) == "function" and e[2](S) or e[2]
        local cd = (not e[4] or melee) and Avail(S, id, e[3]) or nil
        if cd and cd <= LA then return e[1], false, string.format(fmt, SN(id) or "?") end
        if cd and cd < soonCd then soonKey, soonId, soonCd = e[1], id, cd end
    end
    -- 6) Hammer of Wrath (target <= 20 %), 7) Avenger's Shield, 8) Divine Plea
    if S.targetHpPct <= 20 and Ready(S, ID.how, "target") then
        return "how", false, string.format(L("Ziel unter 20%%: %s"), SN(ID.how) or "?")
    end
    if Ready(S, ID.avs, "target") then return "avs", false, string.format(fmt, SN(ID.avs) or "?") end
    if S.inCombat and not BuffUp(ID.plea) and Ready(S, ID.plea) then
        return "plea", false, string.format(L("%s fehlt"), SN(ID.plea) or "?")
    end
    -- nothing ready: the one that comes off cooldown next (blue until it is)
    if not hsUp and (S.inCombat or melee) then
        local cd = Avail(S, ID.hs)
        if cd and cd < soonCd then soonKey, soonId, soonCd = "hs", ID.hs, cd end
    end
    if soonKey then return soonKey, false, string.format(L("Nächste: %s"), SN(soonId) or "?") end
end

-- The info line shows the taunt reason (who, how many stacks, mine) together with the rotation note.
function M.PalProtReco(S)
    M.PalProtBossState(S)
    local key, urgent, note = M.PalProtDefensiveReco(S)
    if key then return key, urgent, note end
    local tkey, turgent, tnote, tprep = M.PalProtTauntReco(S)
    key, urgent, note = M.PalProtRotation(S)
    if tkey then
        if note then tnote = tnote .. " | " .. note end
        return tkey, turgent, tnote, tprep
    end
    if S.tauntHint then
        local hint = string.format(L("Spott nötig - Boss ins Ziel nehmen: %s"), S.tauntHint)
        note = note and (hint .. " | " .. note) or hint
    end
    return key, urgent, note
end

-- -----------------------------------------------------------------------------------------------
-- Options
-- -----------------------------------------------------------------------------------------------
local function hidden() return M.CLASS ~= "PALADIN" end
local tauntArgs = M.TankTauntArgs(TK, "Hand der Abrechnung (rot), bei Abklingzeit Rechtschaffene Verteidigung auf das Ziel des Bosses: wenn der Boss einen anderen Spieler angreift, der die Wechsel-Schwächung ab der Schwelle trägt, und deine eigenen Stapel weg sind (Seuchenmord: wenn du weniger Stapel hast). Nie, solange du den Boss tankst. Der Boss muss dein Ziel sein.")

local function pct(id, key, order, maxV)
    return { type = "range", order = order, min = 5, max = maxV or 60, step = 1, disabled = function() return not M.cfg.palDefHp end,
        name = function() return string.format(L("%s bei Leben unter (%%)"), SN(id) or "?") end }
end

M.CLASS_OPTIONS.paladinProtTaunt = { type = "group", name = LF("Schutz: Spott"), order = 2.1, hidden = hidden,
    get = function(info) return M.cfg[info[#info]] end, set = function(info, v) M.cfg[info[#info]] = v end, args = tauntArgs }

M.CLASS_OPTIONS.paladinProtDef = { type = "group", name = LF("Schutz: Verteidigung"), order = 2.2, hidden = hidden,
    get = function(info) return M.cfg[info[#info]] end, set = function(info, v) M.cfg[info[#info]] = v end, args = {
    palDef = { type = "toggle", name = LF("Verteidigung bei Boss-Mechaniken"), order = 1, width = "full",
        desc = LF("Göttlicher Schutz (rot) bei: Saurfangs Raserei (wenn du ihn tankst), Fauldarms Stechender Seuche (auch kurz vor der erwarteten nach dem 3. Einatmen), Seelenernter auf dir, Gormoks Stampfen (Standard aus), Sindragosas Mystischem Puffer auf dir ab den eingestellten Stapeln. Nur wenn bereit und ohne Vorahnung.") },
    palDefHp = { type = "toggle", name = LF("Lebens-Schwellen"), order = 10, width = "full" },
    palDefDPPct = pct(ID.dprot, "palDefDPPct", 11),
    palDefLoHPct = pct(ID.loh, "palDefLoHPct", 12, 40),
    palDefDS = { type = "toggle", name = LF("Gottesschild als letzte Rettung"), order = 13, width = "full",
        desc = LF("Standard aus: für Tanks nur als letzte Rettung gedacht."),
        disabled = function() return not M.cfg.palDefHp end },
    palDefDSPct = pct(ID.dshield, "palDefDSPct", 14, 40),
} }
M.TankMomentArgs(TK, M.CLASS_OPTIONS.paladinProtDef.args)
M.CLASS_OPTIONS.paladinProtDef.args.palDefDSPct.disabled = function() return not M.cfg.palDefHp or not M.cfg.palDefDS end
