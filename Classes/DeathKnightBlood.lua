-- ClassHelper: Blood Death Knight (tank) rotation (see the spec's "Blood" part).
--
-- Contract (called every 0.1 s while the Blood bar is shown, from M.DkBloodChain in DeathKnight.lua,
-- after the defensive slot M.DkBloodDefensiveReco and the TankCore taunt):
--   M.DkBloodReco(S) -> key, urgent, note, prep, side
--     S     = M.DkState() (fields listed above M.DkState in DeathKnight.lua) plus the TankCore boss
--             fields (boss, bossRule, bossTarget, bossTargetIsMe, bossTargetStable, bossOnTarget, isTanking)
--             and what M.DkBloodDefensiveReco left there (dkRpReserve, dkDefSide, dkDefNote)
--     key   = a button key of M.ROTA_SETS.blood or nil; side = { { key, state }, ... } extra highlights
--             (Rune Strike "glow", Rune Tap / Death Pact "urgent": all off the GCD)
--
-- Order: defensive slot > taunt (DeathKnight.lua) > aggro opener > rotation. Rune Strike is never the
-- main recommendation, only the side highlight (off the GCD, next swing).
--
-- Aggro opener (the owner's design, option dkOpener): Icy Touch, Icy Touch, Plague Strike, Blood Tap,
-- Icy Touch (Death rune), Empower Rune Weapon, Icy Touch x3, then the rotation. The step list is built
-- at the pull from what is ready then (no Blood Tap: without it and the Icy Touch on its Death rune,
-- and the last Icy Touch after Empower Rune Weapon; no Empower Rune Weapon: without it and the Icy
-- Touches after it). Steps advance by the own casts (UNIT_SPELLCAST_SUCCEEDED, M.DkBloodOnCast), in
-- any order (a step cast early is taken off the list). It starts only at the pull: on the first own
-- Icy Touch / Plague Strike on a hostile target at >= M.DK_OPENER_MIN_HP % out of combat or in the
-- first M.DK_OPENER_START s of combat, or when combat starts with only opener casts, taunts or off-GCD
-- spells so far. It never restarts in the same fight (state "done" until out of combat; a fight whose
-- start is unknown, e.g. after /reload in combat, gets none). A step whose runes / cooldown are not
-- there in time is skipped (after M.DK_OPENER_GRACE s, rune events may lag the cast); one GCD spell
-- outside the opener is tolerated (the next steps follow, impossible ones are skipped), the second
-- one ends it; out of combat (pull aborted) or after M.DK_OPENER_MAX s it ends too.
--
-- Rotation (single target, first match):
--   Frost Fever missing -> Icy Touch; Blood Plague missing -> Plague Strike (without Glyph of Disease
--   also when below M.DK_BLOOD_DISEASE_LOW s); Glyph of Disease: both up and one below
--   M.DK_BLOOD_PEST_REFRESH s -> Pestilence (refreshes both); health below dkDsHpPct -> Death Strike
--   (red); Frost + Unholy rune pair -> Death Strike; Blade Barrier (talented): one Blood slot recharging
--   and the other ready -> spend it now (the effect needs both Blood slots on cooldown); Death rune ->
--   Icy Touch (threat); Blood rune -> Heart Strike (Blood Strike without the talent); lone Frost (no
--   Unholy within M.DK_BLOOD_PAIR_SOON s) -> Icy Touch; lone Unholy -> Plague Strike only when Blood
--   Plague needs it (no glyph, below M.DK_BLOOD_BP_NEED s); Horn of Winter (missing / below 10 s / all
--   runes down); Blood Tap (both Blood runes recharging); Death Coil at >= 80 runic power; Empower Rune
--   Weapon (option dkBloodErw "empty": all runes empty, or hurt and Death Strike far away); else the
--   next of Death Strike / Heart Strike, blue.
-- AoE mode (/ch aoe): Death and Decay > Icy Touch / Plague Strike when missing > Pestilence (spread:
-- after a new disease or every M.DK_BLOOD_PEST_SPREAD s) > Blood Boil > Death Strike when hurt >
-- Death Strike pair > Icy Touch; the same tail (Horn, Blood Tap, Death Coil, ERW).
--
-- Defensive slot (replaces the default of DeathKnight.lua): one at a time, never stacked.
--   Boss moments (TankCore): magic hits -> Anti-Magic Shell, else Icebound Fortitude (Festergut's
--   Pungent Blight is nature damage, Sindragosa's Frost Breath, the Lich King's Soul Reaper shadow hit);
--   physical ones -> Icebound Fortitude, else Vampiric Blood (Saurfang's Frenzy, Gormok's Stomp default
--   off); Mystic Buffet -> Icebound Fortitude, else Anti-Magic Shell. Nothing when a defensive that
--   covers that kind of hit is already up.
--   Health (dkDefHp): <= dkIbfPct Icebound Fortitude, <= dkVbPct Vampiric Blood, neither while
--   Icebound Fortitude or Vampiric Blood runs (staggered: IBF, then VB + Rune Tap after it ends, or the
--   other way round); Mark of Blood (option) when Vampiric Blood is not available. Rune Tap (<= dkRtPct)
--   and Death Pact (option, <= dkIbfPct, with a ghoul) are heals off the GCD, not damage reduction:
--   red side highlights next to whatever is recommended (IBF / VB included). Mark of Blood and Death
--   Pact get their buttons only while their option is on (bar laid out again out of combat).
--   Runic power: while an Anti-Magic Shell / Icebound Fortitude moment is near (Pungent Blight expected
--   within M.DK_BLOOD_RESERVE_EARLY s, a moment whose defensive can't be paid) or health is within
--   10 % of the IBF threshold, Rune Strike keeps 20 runic power for it.
local M = select(2, ...).M
if not M then return end
local L, E, LF = M.L, M.L_EN, M.LF
local SN = M.SN
local ID = M.DK_ID

M.DK_ID.bladeBarrier = 49182        -- Blade Barrier talent (rank 1 spell = talent name)
M.DK_OPENER_STEPS = { "it", "it", "ps", "bt", "it", "erw", "it", "it", "it" }
M.DK_OPENER_START = 3               -- s of combat in which the opener may still start
M.DK_OPENER_PULL = 3                -- an opener cast before combat: combat must follow within this
M.DK_OPENER_MIN_HP = 95             -- a fresh pull: target health at least this (%), never mid-fight
M.DK_OPENER_MAX = 20                -- safety: the opener ends after this long
M.DK_OPENER_WAIT = 1.6              -- a rune step whose runes come later than this is skipped ...
M.DK_OPENER_GRACE = 0.3             -- ... once it was blocked this long (rune events may lag the cast)
M.DK_OPENER_STRAY = 2               -- this many GCD casts outside the opener end it
M.DK_BLOOD_DISEASE_LOW = 1          -- no Glyph of Disease: reapply a disease this close to expiry
M.DK_BLOOD_PEST_REFRESH = 3         -- Glyph of Disease: Pestilence when a disease is below this
M.DK_BLOOD_BP_NEED = 4              -- lone Unholy rune: Plague Strike when Blood Plague is below this
M.DK_BLOOD_PAIR_SOON = 2            -- lone Frost/Unholy rune: kept for Death Strike if the partner is this close
M.DK_BLOOD_HORN_LOW = 10            -- Horn of Winter below this
M.DK_BLOOD_DC_RP = 80               -- Death Coil from this much runic power
M.DK_BLOOD_RP_RESERVE = 20          -- runic power kept for Icebound Fortitude / Anti-Magic Shell
M.DK_BLOOD_RESERVE_EARLY = 8        -- expected Pungent Blight: keep runic power this early
M.DK_BLOOD_PEST_SPREAD = 12         -- AoE: Pestilence again after this long
M.DK_BLOOD_ERW_EMPTY = 1.5          -- "all runes empty": none back within this

-- Boss moment -> defensives in order of preference; COVER = what already covers that kind of hit.
M.DK_BLOOD_MOMENT_DEF = {
    frenzy = { "ibf", "vb" }, stomp = { "ibf", "vb" },                      -- physical
    pungent = { "ams", "ibf" }, breath = { "ams", "ibf" }, reaper = { "ams", "ibf" }, -- nature / frost / shadow
    buffet = { "ibf", "ams" },                                               -- Mystic Buffet: lasting frost damage
}
M.DK_BLOOD_PHYSICAL = { frenzy = true, stomp = true }
M.DK_BLOOD_COVER = { phys = { "ibf", "vb" }, magic = { "ams", "ibf" } }

-- -----------------------------------------------------------------------------------------------
-- Texts
-- -----------------------------------------------------------------------------------------------
E["Opener %d/%d: %s"] = "Opener %d/%d: %s"
E["%s fehlt"] = "%s missing"
E["Krankheiten auffrischen: %s"] = "Refresh diseases: %s"
E["Leben %d%%: %s"] = "Health %d%%: %s"
E["Rota: %s"] = "Rotation: %s"
E["AoE: %s"] = "AoE: %s"
E["Nächste: %s"] = "Next: %s"
E["Todesrune: %s"] = "Death rune: %s"
E["Klingenbarriere: %s"] = "Blade Barrier: %s"
E["Krankheiten verbreiten: %s"] = "Spread diseases: %s"
E["Runenmacht %d: %s"] = "Runic power %d: %s"
E["Alle Runen leer: %s"] = "All runes empty: %s"
E["Notfall: %s"] = "Emergency: %s"
E["Antimagische Hülle (sonst Eisige Gegenwehr) bei magischem Schaden: Fauldarms Stechende Seuche (Natur, auch kurz vor der erwarteten nach dem 3. Einatmen), Sindragosas Frostatem (wenn du sie tankst), Seelenernter auf dir. Eisige Gegenwehr (sonst Vampirblut) bei körperlichen Treffern: Saurfangs Raserei (wenn du ihn tankst), Gormoks Stampfen (Standard aus). Mystischer Puffer ab den eingestellten Stapeln: Eisige Gegenwehr, sonst Antimagische Hülle. Immer nur eine Verteidigung, nie zwei gleichzeitig, und nur wenn bereit."] =
    "Anti-Magic Shell (else Icebound Fortitude) on magic damage: Festergut's Pungent Blight (nature, also shortly before the expected one after the 3rd inhale), Sindragosa's Frost Breath (when you tank her), Soul Reaper on you. Icebound Fortitude (else Vampiric Blood) on physical hits: Saurfang's Frenzy (when you tank him), Gormok's Stomp (off by default). Mystic Buffet at the set stacks: Icebound Fortitude, else Anti-Magic Shell. Only one defensive at a time, never two together, and only when ready."
E["Lebens-Schwellen: Eisige Gegenwehr, dann Vampirblut mit Runenzapfer (nie gleichzeitig); Runenzapfer ist eine Heilung außerhalb der globalen Abklingzeit und leuchtet rot neben der Rota."] =
    "Health thresholds: Icebound Fortitude, then Vampiric Blood with Rune Tap (never both at once); Rune Tap is a heal off the global cooldown and lights up red next to the rotation."

-- The defensive moments option describes the Blood mapping (AMS first on magic hits).
if M.CLASS_OPTIONS.dkBloodDef and M.CLASS_OPTIONS.dkBloodDef.args.dkDef then
    M.CLASS_OPTIONS.dkBloodDef.args.dkDef.desc = LF("Antimagische Hülle (sonst Eisige Gegenwehr) bei magischem Schaden: Fauldarms Stechende Seuche (Natur, auch kurz vor der erwarteten nach dem 3. Einatmen), Sindragosas Frostatem (wenn du sie tankst), Seelenernter auf dir. Eisige Gegenwehr (sonst Vampirblut) bei körperlichen Treffern: Saurfangs Raserei (wenn du ihn tankst), Gormoks Stampfen (Standard aus). Mystischer Puffer ab den eingestellten Stapeln: Eisige Gegenwehr, sonst Antimagische Hülle. Immer nur eine Verteidigung, nie zwei gleichzeitig, und nur wenn bereit.")
end
if M.CLASS_OPTIONS.dkBlood and M.CLASS_OPTIONS.dkBlood.args.dkDefHp then
    M.CLASS_OPTIONS.dkBlood.args.dkDefHp.desc = LF("Lebens-Schwellen: Eisige Gegenwehr, dann Vampirblut mit Runenzapfer (nie gleichzeitig); Runenzapfer ist eine Heilung außerhalb der globalen Abklingzeit und leuchtet rot neben der Rota.")
end

-- -----------------------------------------------------------------------------------------------
-- Helpers
-- -----------------------------------------------------------------------------------------------
local LA = M.DK_LOOKAHEAD
local function Ready(S, id, unit) return M.DkReady(S, id, unit, LA) end
local function Up(key) return (M.HasAura(ID[key])) end
local function Name(key) return SN(ID[key]) or "?" end

-- Soonest rune of a current type (1 Blood, 2 Unholy, 3 Frost, 4 Death): seconds (999 = none).
local function TypeETA(R, t)
    local best = 999
    for i = 1, 6 do if R[i].type == t and R[i].remain < best then best = R[i].remain end end
    return best
end

-- Own cast name -> button key (Blood Strike counts as the "hs" button). Built on first use.
local castKeys
local CAST_KEYS = { "it", "ps", "ds", "hs", "pest", "bb", "dnd", "how", "dc", "bt", "erw", "rs", "rt", "ibf",
    "ams", "vb", "dcmd", "grip", "mob", "pact", "bpres", "fpres", "upres", "ss", "army", "raise", "bone", "gfrenzy" }
local function CastKey(name)
    if not castKeys then
        castKeys = {}
        for _, k in ipairs(CAST_KEYS) do local n = SN(ID[k]); if n then castKeys[n] = k end end
        local bs = SN(ID.bs); if bs then castKeys[bs] = "hs" end
    end
    return name and castKeys[name]
end
-- Own casts on the GCD that are not part of the opener (a third one ends it). Taunts (Dark Command,
-- Death Grip) and off-GCD spells (Rune Strike, Rune Tap, defensives, items, racials) don't count.
local GCD_KEYS = { ds = true, hs = true, pest = true, bb = true, dnd = true, how = true, dc = true, mob = true,
    pact = true, bpres = true, fpres = true, upres = true, ss = true, army = true, raise = true, bone = true, gfrenzy = true }
local OPENER_KEYS = { it = true, ps = true, bt = true, erw = true }

-- -----------------------------------------------------------------------------------------------
-- Aggro opener
-- -----------------------------------------------------------------------------------------------
-- M.dkOpener: state nil (armed) | "run" | "done" (this fight); steps = remaining keys, total = length
-- at the start, fight = M.dkCombat.start of its fight (nil while the pull cast waits for combat),
-- startedAt, stray (GCD casts outside it), blockedSince (first step not possible since).
local O = { state = nil }
M.dkOpener = O

-- Steps possible at the pull: the full opener needs Blood Tap and Empower Rune Weapon ready.
function M.DkOpenerSteps(S)
    local function ok(id) local cd = M.DkAvail(S, id); return cd ~= nil and cd <= LA end
    local bt, erw = ok(ID.bt), ok(ID.erw)
    local steps = { "it", "it", "ps" }
    if bt then steps[#steps + 1] = "bt"; steps[#steps + 1] = "it" end           -- Icy Touch on the Death rune
    if erw then
        steps[#steps + 1] = "erw"; steps[#steps + 1] = "it"; steps[#steps + 1] = "it"
        if bt then steps[#steps + 1] = "it" end                                  -- the remaining Death rune
    end
    return steps, bt and erw
end

local function CanStart(S)
    if not M.cfg.dkOpener or M.activeRota ~= "blood" then return false end
    if not S.targetOK or S.targetHpPct < M.DK_OPENER_MIN_HP then return false end
    if S.inCombat and (not M.dkCombat.start or S.combatTime > M.DK_OPENER_START) then return false end
    return true
end

local function Start(S)
    O.state, O.startedAt, O.stray, O.blockedSince = "run", S.now, 0, nil
    O.steps, O.full = M.DkOpenerSteps(S)
    O.total = #O.steps
    O.fight = S.inCombat and M.dkCombat.start or nil
end

-- An own cast while the opener runs: the step it fulfils comes off the list (in any order).
local function OpenerCast(key)
    if O.state ~= "run" or not key then return end
    for i, k in ipairs(O.steps) do
        if k == key then
            table.remove(O.steps, i)
            O.blockedSince = nil
            if #O.steps == 0 then O.state = "done" end
            return
        end
    end
    if GCD_KEYS[key] then
        O.stray = O.stray + 1
        if O.stray >= M.DK_OPENER_STRAY then O.state = "done" end
    end
end

-- Casts so far in this fight fit an opener: only opener spells, taunts and off-GCD spells.
local function CleanStart(casts)
    for _, c in ipairs(casts or {}) do
        if GCD_KEYS[CastKey(c.name) or ""] then return false end
    end
    return true
end

function M.DkBloodOnCast(spell, now)
    local key = CastKey(spell)
    if not key then return end
    if O.state == nil and (key == "it" or key == "ps") then
        local S = M.DkState(now)
        if not CanStart(S) then return end
        Start(S)
    end
    OpenerCast(key)
end

-- Every update: start at combat begin, end on combat end / pull abort / time-out, skip impossible steps.
function M.DkOpenerUpdate(S)
    local now, C = S.now, M.dkCombat
    if not M.cfg.dkOpener then O.state = nil; return end
    if not S.inCombat then
        -- the pull cast lands before the combat flag: wait for it a moment, otherwise re-arm
        if O.state == "run" and not O.fight and now - O.startedAt <= M.DK_OPENER_PULL then return end
        O.state = nil
        return
    end
    if O.state and O.fight and O.fight ~= C.start then O.state = nil end -- another fight (no idle tick in between)
    if O.state == nil then
        local clean = CleanStart(S.casts)
        if clean and CanStart(S) then
            Start(S)
            for _, c in ipairs(S.casts or {}) do OpenerCast(CastKey(c.name)) end
        elseif S.targetOK or not clean or not C.start or S.combatTime > M.DK_OPENER_START then
            O.state, O.fight = "done", C.start -- no opener in this fight (e.g. a hurt target: mid-fight)
        else
            return -- still armed: no target yet in the first seconds
        end
    end
    if O.state == "run" and not O.fight then O.fight = C.start end
    if O.state ~= "run" then return end
    if now - O.startedAt > M.DK_OPENER_MAX then O.state = "done"; return end
    while O.steps[1] do
        local k = O.steps[1]
        local cd = M.DkAvail(S, ID[k])
        local limit = (k == "bt" or k == "erw") and LA or M.DK_OPENER_WAIT
        if cd and cd <= limit then O.blockedSince = nil; break end
        O.blockedSince = O.blockedSince or now
        if now - O.blockedSince < M.DK_OPENER_GRACE then break end
        table.remove(O.steps, 1)
        O.blockedSince = nil
    end
    if not O.steps[1] then O.state = "done" end
end

-- The opener's recommendation: the current step while it runs; out of combat with a fresh hostile
-- target the first step as the pull.
local function OpenerReco(S)
    if O.state == "run" and O.steps[1] then
        if not S.targetOK then return nil end
        local k = O.steps[1]
        return k, false, string.format(L("Opener %d/%d: %s"), O.total - #O.steps + 1, O.total, Name(k))
    end
    if O.state == nil and not S.inCombat and M.cfg.dkOpener and S.targetOK and S.targetHpPct >= M.DK_OPENER_MIN_HP then
        local steps = M.DkOpenerSteps(S)
        return steps[1], false, string.format(L("Opener %d/%d: %s"), 1, #steps, Name(steps[1]))
    end
end

-- -----------------------------------------------------------------------------------------------
-- Rotation
-- -----------------------------------------------------------------------------------------------
-- Common tail: Horn of Winter, Blood Tap, Death Coil, Empower Rune Weapon.
local function Tail(S, fmt)
    local R, cfg = S.runes, M.cfg
    if (not S.horn or S.hornRemain < M.DK_BLOOD_HORN_LOW or S.allRunesDown) and Ready(S, ID.how) then
        return "how", false, S.horn and string.format(fmt, Name("how")) or string.format(L("%s fehlt"), Name("how"))
    end
    if not S.inCombat or not S.targetOK then return nil end
    -- Blood Tap: both Blood runes recharging (the Death rune goes into Icy Touch / Death Strike)
    if TypeETA(R, 1) > LA and R[1].type == 1 and R[2].type == 1 and Ready(S, ID.bt) then
        return "bt", false, string.format(fmt, Name("bt"))
    end
    local reserve = S.dkRpReserve and M.DK_BLOOD_RP_RESERVE or 0
    local rsCost = M.DkReady(S, ID.rs, "target") and M.DK_RP_COST[ID.rs] or 0
    if S.rp >= M.DK_BLOOD_DC_RP and S.rp - rsCost - reserve >= M.DK_RP_COST[ID.dc] and Ready(S, ID.dc, "target") then
        return "dc", false, string.format(L("Runenmacht %d: %s"), S.rp, Name("dc"))
    end
    if cfg.dkBloodErw ~= "off" and Ready(S, ID.erw) then
        local soonest = 999
        for i = 1, 6 do soonest = math.min(soonest, R[i].remain) end
        if soonest > M.DK_BLOOD_ERW_EMPTY then return "erw", false, string.format(L("Alle Runen leer: %s"), Name("erw")) end
        local ds = M.DkAvail(S, ID.ds, "target")
        if S.hpPct < (tonumber(cfg.dkDsHpPct) or 70) and (not ds or ds > M.DK_BLOOD_ERW_EMPTY) then
            return "erw", true, string.format(L("Notfall: %s"), Name("erw"))
        end
    end
end

-- Nothing to press: the next of Death Strike / Heart Strike, blue.
local function Next(S)
    local best, bestKey, bestId = 999, nil, nil
    for _, e in ipairs({ { "ds", ID.ds }, { "hs", M.DkHeartStrikeId() } }) do
        local cd = M.DkAvail(S, e[2], "target")
        if cd and cd < best then best, bestKey, bestId = cd, e[1], e[2] end
    end
    if bestKey then return bestKey, false, string.format(L("Nächste: %s"), SN(bestId) or "?"), true end
end

local function DiseaseKeys(S)
    local low = M.DK_BLOOD_DISEASE_LOW
    local pest = S.glyphDisease and Ready(S, ID.pest, "target")
    -- missing, or (no glyph / no Pestilence possible) about to expire
    local needFF = not S.ff or (S.ffRemain <= low and not pest)
    local needBP = not S.bp or (S.bpRemain <= low and not pest)
    return needFF, needBP, pest
end

function M.DkBloodRotation(S)
    if not S.targetOK then return Tail(S, L("Rota: %s")) end
    local R, cfg = S.runes, M.cfg
    local fmt = L("Rota: %s")
    local hsId = M.DkHeartStrikeId()
    local hurt = S.hpPct < (tonumber(cfg.dkDsHpPct) or 70)
    local needFF, needBP, pest = DiseaseKeys(S)
    local F, U, B, D = TypeETA(R, 3), TypeETA(R, 2), TypeETA(R, 1), TypeETA(R, 4)

    if S.aoe then
        fmt = L("AoE: %s")
        if Ready(S, ID.dnd) then return "dnd", false, string.format(fmt, Name("dnd")) end
        if needFF and Ready(S, ID.it, "target") then return "it", false, string.format(L("%s fehlt"), SN(ID.ff) or "?") end
        if needBP and Ready(S, ID.ps, "target") then return "ps", false, string.format(L("%s fehlt"), SN(ID.bp) or "?") end
        if S.diseases and Ready(S, ID.pest, "target") then
            local last = M.lastCastAt[Name("pest")] or -100
            local applied = math.max(M.lastCastAt[Name("it")] or -100, M.lastCastAt[Name("ps")] or -100)
            if last < applied or S.now - last > M.DK_BLOOD_PEST_SPREAD then
                return "pest", false, string.format(L("Krankheiten verbreiten: %s"), Name("pest"))
            end
        end
        if Ready(S, ID.bb) then return "bb", false, string.format(fmt, Name("bb")) end
        if hurt and Ready(S, ID.ds, "target") then
            return "ds", true, string.format(L("Leben %d%%: %s"), math.floor(S.hpPct + 0.5), Name("ds"))
        end
        if F <= LA and U <= LA and Ready(S, ID.ds, "target") then return "ds", false, string.format(fmt, Name("ds")) end
        if Ready(S, ID.it, "target") then return "it", false, string.format(fmt, Name("it")) end
        local key, urgent, note, prep = Tail(S, fmt)
        if key then return key, urgent, note, prep end
        return Next(S)
    end

    -- 1-3) diseases
    if needFF and Ready(S, ID.it, "target") then return "it", false, string.format(L("%s fehlt"), SN(ID.ff) or "?") end
    if needBP and Ready(S, ID.ps, "target") then return "ps", false, string.format(L("%s fehlt"), SN(ID.bp) or "?") end
    if pest and S.ff and S.bp and math.min(S.ffRemain, S.bpRemain) <= M.DK_BLOOD_PEST_REFRESH then
        return "pest", false, string.format(L("Krankheiten auffrischen: %s"), Name("pest"))
    end
    -- 4) hurt: Death Strike with any runes (Death runes too)
    if hurt and Ready(S, ID.ds, "target") then
        return "ds", true, string.format(L("Leben %d%%: %s"), math.floor(S.hpPct + 0.5), Name("ds"))
    end
    -- 5) Frost + Unholy pair
    if F <= LA and U <= LA and Ready(S, ID.ds, "target") then return "ds", false, string.format(fmt, Name("ds")) end
    -- Blade Barrier: spending the last ready Blood slot puts both on cooldown (that is what triggers it)
    if M.DkTalentRank(ID.bladeBarrier) > 0 then
        local r1, r2 = R[1].remain <= LA, R[2].remain <= LA
        if r1 ~= r2 then
            local slot = r1 and R[1] or R[2]
            if slot.type == 1 and Ready(S, hsId, "target") then return "hs", false, string.format(L("Klingenbarriere: %s"), SN(hsId) or "?") end
        end
    end
    -- 6) Death runes -> Icy Touch (threat)
    if D <= LA and Ready(S, ID.it, "target") then return "it", false, string.format(L("Todesrune: %s"), Name("it")) end
    -- 7) Blood rune -> Heart Strike / Blood Strike
    if B <= LA and Ready(S, hsId, "target") then return "hs", false, string.format(fmt, SN(hsId) or "?") end
    -- 8) lone Frost -> Icy Touch; lone Unholy -> Plague Strike only when Blood Plague needs it
    if F <= LA and U > M.DK_BLOOD_PAIR_SOON and Ready(S, ID.it, "target") then return "it", false, string.format(fmt, Name("it")) end
    if U <= LA and F > M.DK_BLOOD_PAIR_SOON and not S.glyphDisease and S.bpRemain <= M.DK_BLOOD_BP_NEED and Ready(S, ID.ps, "target") then
        return "ps", false, string.format(fmt, Name("ps"))
    end
    -- 9-12) Horn, Blood Tap, Death Coil, Empower Rune Weapon
    local key, urgent, note, prep = Tail(S, fmt)
    if key then return key, urgent, note, prep end
    return Next(S)
end

-- -----------------------------------------------------------------------------------------------
-- Defensive slot
-- -----------------------------------------------------------------------------------------------
local function Pct(v, d) return tonumber(v) or d end

function M.DkBloodDefensiveReco(S)
    S.dkRpReserve, S.dkDefSide, S.dkDefNote = false, nil, nil
    if not S.inCombat then return nil end
    local cfg, now = M.cfg, S.now
    local up = { ibf = Up("ibf"), vb = Up("vb"), ams = Up("ams") }
    local function hpNote(key) return string.format(L("Leben %d%%: %s"), math.floor(S.hpPct + 0.5), Name(key)) end

    -- runic power for an expected Pungent Blight
    local T = M.dkTank.state
    if cfg.dkDef and cfg.dkD_pungent and T.pungentAt and now >= T.pungentAt - M.DK_BLOOD_RESERVE_EARLY
        and now <= T.pungentAt + M.TANK_MOMENTS.pungent.window then
        S.dkRpReserve = true
    end

    -- 1) boss moment
    local why, name = M.TankMoment(M.dkTank, S)
    local prefs = name and M.DK_BLOOD_MOMENT_DEF[name]
    if prefs then
        local covered = false
        for _, k in ipairs(M.DK_BLOOD_PHYSICAL[name] and M.DK_BLOOD_COVER.phys or M.DK_BLOOD_COVER.magic) do
            if up[k] then covered = true end
        end
        if not covered then
            for _, key in ipairs(prefs) do
                if Ready(S, ID[key]) then return key, true, string.format(L("Verteidigung: %s"), why) end
            end
            S.dkRpReserve = true -- none castable (runic power?): keep what comes in
        end
    end

    -- 2) health thresholds
    if not cfg.dkDefHp then return nil end
    local hp = S.hpPct
    local big = up.ibf or up.vb
    local ibfPct, vbPct, rtPct = Pct(cfg.dkIbfPct, 30), Pct(cfg.dkVbPct, 40), Pct(cfg.dkRtPct, 50)
    local rt = hp <= rtPct and Ready(S, ID.rt)
    -- the optional buttons only once they are on the bar (added out of combat, see SyncOptional)
    local mobOn, pactOn = M.dkBloodOptSet % 2 == 1, M.dkBloodOptSet >= 2
    local pact = cfg.dkUsePact and pactOn and hp <= ibfPct and S.ghoul and Ready(S, ID.pact)
    -- heals off the GCD (no damage reduction, so not "stacking"): red next to whatever is recommended
    local side = {}
    if rt then side[#side + 1] = { "rt", "urgent" } end
    if pact then side[#side + 1] = { "pact", "urgent" } end
    if not big and hp <= ibfPct + 10 then S.dkRpReserve = true end
    if not big and hp <= ibfPct and Ready(S, ID.ibf) then return "ibf", true, hpNote("ibf"), nil, side end
    if not big and hp <= vbPct and Ready(S, ID.vb) then return "vb", true, hpNote("vb"), nil, side end
    if cfg.dkUseMoB and mobOn and not big and hp <= vbPct and not M.DkMyDebuff(ID.mob, now) and Ready(S, ID.mob, "target") then
        return "mob", true, hpNote("mob"), nil, side
    end
    if #side > 0 then
        S.dkDefSide = side
        S.dkDefNote = hpNote(side[1][1])
    end
    return nil
end

-- -----------------------------------------------------------------------------------------------
-- Optional buttons (Mark of Blood, Death Pact): in the Blood set only while their option is on;
-- the bar is laid out again out of combat when that changes.
-- -----------------------------------------------------------------------------------------------
M.dkBloodOptSet = 0
local function SyncOptional()
    if InCombatLockdown() then return end
    local cfg = M.cfg
    local want = (cfg.dkUseMoB and 1 or 0) + (cfg.dkUsePact and 2 or 0)
    if want == M.dkBloodOptSet then return end
    M.dkBloodOptSet = want
    local set = M.ROTA_SETS.blood
    for i = #set, 1, -1 do if set[i] == "mob" or set[i] == "pact" then table.remove(set, i) end end
    local at = 1
    for i, k in ipairs(set) do if k == "ams" then at = i + 1 end end
    if cfg.dkUsePact then table.insert(set, at, "pact") end
    if cfg.dkUseMoB then table.insert(set, at, "mob") end
    if M.activeRota == "blood" then M.LayoutRota("blood") end
end
M.DkBloodSyncOptional = SyncOptional

-- -----------------------------------------------------------------------------------------------
-- Entry
-- -----------------------------------------------------------------------------------------------
function M.DkBloodReco(S)
    SyncOptional()
    M.DkOpenerUpdate(S)
    local key, urgent, note, prep = OpenerReco(S)
    if not key then key, urgent, note, prep = M.DkBloodRotation(S) end
    if S.dkDefNote then note = note and (S.dkDefNote .. " | " .. note) or S.dkDefNote end
    -- side highlights: defensive heals, Rune Strike (keeps runic power for IBF / AMS when needed)
    local side = {}
    for _, e in ipairs(S.dkDefSide or {}) do side[#side + 1] = e end
    if S.targetOK then
        local need = M.DK_RP_COST[ID.rs] + (S.dkRpReserve and M.DK_BLOOD_RP_RESERVE or 0)
        if S.rp >= need and M.DkReady(S, ID.rs, "target") then side[#side + 1] = { "rs", "glow" } end
    end
    return key, urgent, note, prep, (#side > 0) and side or nil
end
