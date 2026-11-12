-- ClassHelper: Death Knight base module (WotLK 3.3.5a).
-- Mode by talent tree (1 Blood = tank "blood", 3 Unholy = DPS "unholy", 2 Frost = buff bar only
-- "dkfrost"; the rota key "frost" belongs to the Mage), the rune engine, the state snapshot
-- M.DkState(now), the secure button sets, the buff bar, the options skeleton and the wiring of the
-- Blood tank to Classes\TankCore.lua. The rotations live in DeathKnightBlood.lua (M.DkBloodReco) and
-- DeathKnightUnholy.lua (M.DkUnholyReco); DK.Update calls them every 0.1 s with a fresh state.
--
-- Hooks for the rotation files (all on M, loaded after this file, so they may replace the defaults):
--   M.DkBloodReco(S)   -> key, urgent, note, prep, side   rotation part of Blood (after defensive + taunt)
--   M.DkBloodDefensiveReco(S) -> key, urgent, note, prep  default here: TankCore moment -> mapped defensive
--   M.DkBloodChain(S)  defensive > taunt > M.DkBloodReco, notes merged like the Paladin's Prot
--   M.DkUnholyReco(S)  -> key, urgent, note, prep, side
--   M.DkBloodCombatLog(...) / M.DkUnholyCombatLog(...)   optional, raw 3.3.5 combat log arguments
--   M.DkBloodOnCast(spellName, now) / M.DkUnholyOnCast(spellName, now)   optional, own UNIT_SPELLCAST_SUCCEEDED
--   key  = a button key of the mode's M.ROTA_SETS entry; side = list of { key, state } painted after
--          the main recommendation (state "glow"/"urgent"/"prep"), e.g. { { "rs", "glow" } } for Rune Strike.
-- Readiness: M.DkAvail(S, id, unit) -> seconds until castable (nil = not castable), M.DkReady(S, id,
-- unit, lookahead). Rune spells are judged by the rune engine (M.DkRuneETA), never by GetSpellCooldown,
-- which reports the rune recharge as the spell's cooldown.
--
-- Spell IDs below were checked on Wowhead WotLK (2026-11-12): all casts are the max rank; costs as
-- in M.DK_RUNE_COST / M.DK_RP_COST. Rune slots and GetRuneType values from the local ElvUI oUF
-- runes element (1-2 Blood, 3-4 Unholy, 5-6 Frost; types 1 Blood, 2 Unholy, 3 Frost, 4 Death).
local M = select(2, ...).M
if not M then return end
local L, E, LF = M.L, M.L_EN, M.LF
local SN = M.SN

local DK = { ICON_SPELL = 49206, BUFF_ICON_SPELL = 57623 } -- minimap icons: Summon Gargoyle, Horn of Winter
DK.EVENTS = { "RUNE_POWER_UPDATE", "RUNE_TYPE_UPDATE" }
M.CLASS_MODULES.DEATHKNIGHT = DK
M.Dk = DK

-- -----------------------------------------------------------------------------------------------
-- Constants
-- -----------------------------------------------------------------------------------------------
-- Keys equal the button keys where there is a button.
M.DK_ID = {
    it = 49909, ps = 49921, ds = 49924, hs = 55262, bs = 49930, pest = 50842, bb = 49941, dnd = 49938,
    ss = 55271, army = 42650, vb = 55233, rt = 48982, mob = 49005, dc = 49895, rs = 56815, ibf = 48792,
    ams = 48707, drw = 49028, garg = 49206, how = 57623, bt = 45529, erw = 47568, dcmd = 56222,
    grip = 49576, bone = 49222, raise = 46584, gfrenzy = 63560, pact = 48743,
    bpres = 48266, fpres = 48263, upres = 48265,      -- Blood / Frost / Unholy Presence
    ff = 55095, bp = 55078,                           -- Frost Fever, Blood Plague (debuffs)
    soe = 58646,                                      -- Strength of Earth (the totem's buff, max rank)
    glyphDisease = 63334,                             -- Glyph of Disease (glyph spell, GetGlyphSocketInfo)
    reaping = 49208, desolation = 66799,              -- talents (rank 1 spell = talent name)
    berserking = 26297, bloodFury = 20572,            -- racials for the Gargoyle macro (Troll, Orc)
}
local ID = M.DK_ID
M.DK_DESOLATION_BUFFS = { 63583, 66800, 66801, 66802, 66803 } -- Desolation buff, rank 1-5
M.DK_LUST_IDS = { 2825, 32182 }                               -- Bloodlust, Heroism
M.DK_HORN_IDS = { 57623, 58646 }                              -- Horn of Winter, Strength of Earth (same buff value)
-- Proc buffs the Gargoyle goes with (never waited for): Deathbringer's Will (Strength, ArP, crit,
-- normal/heroic), Icy Rage, Piercing Twilight, Greatness (DMC), Paragon.
M.DK_GARG_PROCS = { 71484, 71487, 71491, 71561, 71557, 71559, 71401, 71541, 75458, 75456, 60229, 67708, 67773 }

-- Rune costs (B Blood, U Unholy, F Frost; a Death rune pays any) and runic power costs.
M.DK_RUNE_COST = {
    [ID.it] = { F = 1 }, [ID.ps] = { U = 1 }, [ID.ds] = { F = 1, U = 1 }, [ID.hs] = { B = 1 },
    [ID.bs] = { B = 1 }, [ID.pest] = { B = 1 }, [ID.bb] = { B = 1 }, [ID.dnd] = { B = 1, F = 1, U = 1 },
    [ID.ss] = { F = 1, U = 1 }, [ID.army] = { B = 1, F = 1, U = 1 }, [ID.vb] = { B = 1 }, [ID.rt] = { B = 1 },
    [ID.mob] = { B = 1 }, [ID.bone] = { U = 1 }, [ID.gfrenzy] = { U = 1 },
    [ID.bpres] = { B = 1 }, [ID.fpres] = { F = 1 }, [ID.upres] = { U = 1 },
}
M.DK_RP_COST = { [ID.dc] = 40, [ID.rs] = 20, [ID.ibf] = 20, [ID.ams] = 20, [ID.drw] = 60, [ID.garg] = 60, [ID.pact] = 40 }
-- A cooldown longer than this on a rune spell is a real one (DnD 30 s, VB/RT/Bone Shield 1 min, ...);
-- up to this long it is the rune recharge the client reports as the spell's cooldown (10 s, less with haste).
M.DK_RUNE_CD_MAX = 10.5
-- Real cooldowns too short to tell from a rune recharge: taken from the own cast time instead.
M.DK_SHORT_CD = { [ID.gfrenzy] = 10 }
M.DK_LOOKAHEAD = 0.3
M.DK_RUNE_BASE = { 1, 1, 2, 2, 3, 3 } -- slot -> base type (1 Blood, 2 Unholy, 3 Frost)
M.DK_TYPE_KEY = { "B", "U", "F", "D" }

-- Runeforges by enchant ID (the item link's 2nd field): display spell, kind.
M.DK_RUNEFORGES = {
    [3368] = { spell = 53344, kind = "dps" },  -- Fallen Crusader
    [3369] = { spell = 53341, kind = "dps" },  -- Cinderglacier
    [3370] = { spell = 53343, kind = "dps" },  -- Razorice
    [3366] = { spell = 53331, kind = "pvp" },  -- Lichbane
    [3365] = { spell = 53323, kind = "tank" }, -- Swordshattering (2H)
    [3594] = { spell = 54446, kind = "tank" }, -- Swordbreaking (1H)
    [3847] = { spell = 62158, kind = "tank" }, -- Stoneskin Gargoyle (2H)
    [3883] = { spell = 70164, kind = "tank" }, -- Nerubian Carapace (1H)
    [3367] = { spell = 53342, kind = "tank" }, -- Spellshattering (2H)
    [3595] = { spell = 54447, kind = "tank" }, -- Spellbreaking (1H)
}
-- Glove tinkers with a use effect (enchant IDs from TopFit's enchant list): Hand-Mounted Pyro
-- Rocket, Hyperspeed Accelerators, Reticulated Armor Webbing.
M.DK_GLOVE_TINKERS = { [3603] = true, [3604] = true, [3860] = true }

-- Button sets. Blood starts with the reserved taunt (dcmd, grip) and defensive (ibf, vb, rt, ams)
-- slots and the Rune Strike button. Created but in no set (for the rotation agents): mob, drw, pact,
-- bpres, fpres, upres.
M.ROTA_SETS.blood = { "dcmd", "grip", "ibf", "vb", "rt", "ams", "rs", "it", "ps", "pest", "ds", "hs", "bb", "dnd", "how", "bt", "dc", "erw" }
M.ROTA_SETS.unholy = { "garg", "bone", "raise", "army", "it", "ps", "pest", "bs", "ss", "dc", "how", "erw", "bt", "dnd", "bb", "gfrenzy" }
M.ROTA_SETS.dkfrost = {} -- buff bar only

-- Wanted presence per mode: Blood tank Frost Presence, DPS Blood Presence.
M.DK_PRESENCE_WANTED = { blood = ID.fpres, unholy = ID.bpres, dkfrost = ID.bpres }

-- Flask: Blood (tank mode) Stoneblood, Frost/Unholy Endless Rage (Frost Presence = Stoneblood anyway).
M.FLASK_BY_SPEC.DEATHKNIGHT = { "stoneblood", "endlessrage", "endlessrage" }

-- Settings (profile). Values the rotation files read are listed here so the options exist from the start.
local D = M.DEFAULTS.profile
D.dkRotationMode = "auto"   -- "auto" (talent tree), "blood", "unholy", "frost"
D.dkAoe = false             -- AoE mode (Death and Decay, Blood Boil, Pestilence spread)
D.dkOpener = true           -- Blood: aggro opener at the pull
D.dkDsHpPct = 70            -- Blood: Death Strike first below this health (%)
D.dkBloodErw = "empty"      -- Blood: Empower Rune Weapon outside the opener: "empty" (emergency / all runes empty) or "off"
D.dkDefHp = true            -- Blood: health thresholds for the defensives
D.dkRtPct, D.dkVbPct, D.dkIbfPct = 50, 40, 30
D.dkUseMoB, D.dkUsePact = false, false -- Mark of Blood / Death Pact (optional)
D.dkGargMode = "buffs"      -- Unholy: "buffs" = on cooldown with buffs, "lust" = after the first, wait for Bloodlust/Heroism
D.dkGargPresence = false    -- Unholy: Unholy Presence for the Gargoyle, then back (WotLK Classic source)
D.dkGargGloves = true       -- Gargoyle macro: /use 10 when the gloves have a use effect / tinker

-- -----------------------------------------------------------------------------------------------
-- Texts (German keys, English in L_EN)
-- -----------------------------------------------------------------------------------------------
E["Todesritter"] = "Death Knight"
E["Blut"] = "Blood"
E["Unheilig"] = "Unholy"
E["Frost: nur Buff-Leiste"] = "Frost: buff bar only"
E["Todesritter-Modus"] = "Death Knight mode"
E["Todesritter-Modus: %s"] = "Death Knight mode: %s"
E["ClassHelper: Todesritter-Modus = %s"] = "ClassHelper: Death Knight mode = %s"
E["Automatisch: der Talentbaum mit den meisten Punkten entscheidet (Blut = Tank, Unheilig, Frost = nur Buff-Leiste). Die Buttons wechseln nur außerhalb des Kampfes."] =
    "Automatic: the talent tree with the most points decides (Blood = tank, Unholy, Frost = buff bar only). The buttons change only out of combat."
E["AoE-Modus (Tod und Verfall, Blutsieden, Pestilenz)"] = "AoE mode (Death and Decay, Blood Boil, Pestilence)"
E["/ch rota auto|blut|unheilig|frost - Todesritter-Modus (auto = nach Talenten)"] = "/ch rota auto|blood|unholy|frost - Death Knight mode (auto = by talents)"
E["/ch aoe an|aus - AoE-Modus (Tod und Verfall, Blutsieden)"] = "/ch aoe on|off - AoE mode (Death and Decay, Blood Boil)"
E["/ch dk - Todesritter-Status (Runen, Runenmacht, Präsenz, Runenschmiede)"] = "/ch dk - Death Knight status (runes, runic power, presence, runeforge)"
E["Präsenz: %s (gewünscht: %s)   Runenmacht: %d"] = "Presence: %s (wanted: %s)   Runic power: %d"
E["Runen: %s"] = "Runes: %s"
E["Runenschmiede: %s / %s"] = "Runeforge: %s / %s"
E["Seuchenglyphe: %s   Ghul: %s"] = "Glyph of Disease: %s   Ghoul: %s"
E["ja"] = "yes"
E["nein"] = "no"
E["keine"] = "none"
E["Rota folgt"] = "Rotation follows"
E["ClassHelper: AoE-Modus %s"] = "ClassHelper: AoE mode %s"
E["AN"] = "ON"
E["AUS"] = "OFF"
E["Präsenz"] = "Presence"
E["Horn"] = "Horn"
E["Knochen"] = "Bone"
E["Ghul"] = "Ghoul"
E["Rune"] = "Rune"
E["Seuchen"] = "Diseases"
E["Verwüstung"] = "Desolation"
E["Gewünscht: %s"] = "Wanted: %s"
E["Andere Präsenz aktiv - Klick wirkt die gewünschte"] = "Another presence is active - click casts the wanted one"
E["Klick: Buff wirken"] = "Click: cast buff"
E["Statusanzeige: rot fehlt, grün aktiv"] = "Status only: red = missing, green = active"
E["Waffe: %s"] = "Main hand: %s"
E["Nebenhand: %s"] = "Off hand: %s"
E["Gewünscht (Tank): Steinhautgargoyle, Nerubischer Panzer, Schwert- oder Zauberbrecher"] = "Wanted (tank): Stoneskin Gargoyle, Nerubian Carapace, Sword- or Spellbreaking/-shattering"
E["Gewünscht: Gefallener Kreuzfahrer (Cinderglacier gelb)"] = "Wanted: Fallen Crusader (Cinderglacier yellow)"
E["Gewünscht: Gefallener Kreuzfahrer oder Razorice (Cinderglacier gelb)"] = "Wanted: Fallen Crusader or Razorice (Cinderglacier yellow)"
E["Ghul fehlt - Klick ruft ihn"] = "Ghoul missing - click raises it"
E["Krankheiten auf dem Ziel (von dir)"] = "Diseases on the target (yours)"
E["Talent fehlt"] = "Talent missing"
E["Todesritter: Blut"] = "Death Knight: Blood"
E["Todesritter: Blut - Spott"] = "Death Knight: Blood - taunt"
E["Todesritter: Blut - Verteidigung"] = "Death Knight: Blood - defensives"
E["Todesritter: Unheilig"] = "Death Knight: Unholy"
E["Aggro-Opener"] = "Aggro opener"
E["Beim Pull: Eisige Berührung x2, Seuchenstoß, Blutzapfer, Eisige Berührung, Runenwaffe ermächtigen, Eisige Berührung x3; danach die normale Rota. Nur die möglichen Schritte."] =
    "At the pull: Icy Touch x2, Plague Strike, Blood Tap, Icy Touch, Empower Rune Weapon, Icy Touch x3; then the normal rotation. Only the possible steps."
E["%s bei Leben unter (%%)"] = "%s below health (%%)"
E["Lebens-Schwellen"] = "Health thresholds"
E["%s außerhalb des Openers"] = "%s outside the opener"
E["Nur im Notfall oder wenn alle Runen leer sind"] = "Only in an emergency or when all runes are empty"
E["Nie"] = "Never"
E["%s nutzen (optional)"] = "Use %s (optional)"
E["Gargoyle-Modus"] = "Gargoyle mode"
E["Bei Abklingzeit mit Buffs (Krankheiten, Verwüstung)"] = "On cooldown with buffs (diseases, Desolation)"
E["Nach dem ersten auf Kampfrausch/Heldentum warten"] = "After the first, wait for Bloodlust/Heroism"
E["Präsenzwechsel für den Gargoyle"] = "Presence swap for the Gargoyle"
E["Unheilige Präsenz für die Beschwörung, danach zurück in die Blutpräsenz (kostet eine Unheilig- und eine Blutrune). Quelle: WotLK-Classic-Guides, für 3.3 nicht belegt."] =
    "Unholy Presence for the summon, then back to Blood Presence (costs an Unholy and a Blood rune). Source: WotLK Classic guides, not confirmed for 3.3."
E["Handschuhe (/use 10) im Gargoyle-Makro"] = "Gloves (/use 10) in the Gargoyle macro"
E["Nur wenn die Handschuhe einen Benutzen-Effekt oder eine Ingenieurs-Verbesserung haben. Die Gargoyle-Taste nutzt auch die Schmuckstücke (13/14) mit Benutzen-Effekt, vor der Beschwörung (der Gargoyle übernimmt Tempo und Angriffskraft beim Beschwören)."] =
    "Only when the gloves have a use effect or an engineering tinker. The Gargoyle button also uses the trinkets (13/14) with a use effect, before the summon (the Gargoyle takes haste and attack power at the summon)."
E["Dunkler Befehl (rot), bei Abklingzeit Todesgriff: wenn der Boss einen anderen Spieler angreift, der die Wechsel-Schwächung ab der Schwelle trägt, und deine eigenen Stapel weg sind (Seuchenmord: wenn du weniger Stapel hast). Nie, solange du den Boss tankst. Der Boss muss dein Ziel sein."] =
    "Dark Command (red), Death Grip while it is on cooldown: when the boss attacks another player who carries the swap debuff at the threshold or more and your own stacks are gone (Putricide: when you have fewer stacks). Never while you tank the boss. The boss must be your target."
E["Eisige Gegenwehr bei Saurfangs Raserei (wenn du ihn tankst), Fauldarms Stechender Seuche, Gormoks Stampfen (Standard aus) und Sindragosas Mystischem Puffer; Antimagische Hülle bei Seelenernter auf dir und Sindragosas Frostatem (wenn du sie tankst). Nur wenn bereit."] =
    "Icebound Fortitude on Saurfang's Frenzy (when you tank him), Festergut's Pungent Blight, Gormok's Stomp (off by default) and Sindragosa's Mystic Buffet; Anti-Magic Shell on Soul Reaper on you and Sindragosa's Frost Breath (when you tank her). Only when ready."

-- -----------------------------------------------------------------------------------------------
-- Mode
-- -----------------------------------------------------------------------------------------------
local MODE_TO_ROTA = { blood = "blood", unholy = "unholy", frost = "dkfrost" }

-- Talent tree with the most points: 1 Blood (tank), 2 Frost (buff bar only), 3 Unholy (no talents: Unholy).
function DK.DesiredRota()
    local mode = M.cfg and M.cfg.dkRotationMode or "auto"
    if MODE_TO_ROTA[mode] then return MODE_TO_ROTA[mode] end
    local best = M.TalentTree(3)
    if best == 1 then return "blood" elseif best == 2 then return "dkfrost" end
    return "unholy"
end

function DK.RotaName(rota)
    if rota == "blood" then return L("Blut") elseif rota == "dkfrost" then return L("Frost") end
    return L("Unheilig")
end

function M.DkModeText()
    local mode = M.cfg.dkRotationMode or "auto"
    if mode == "auto" then return string.format(L("Automatisch (%s)"), DK.RotaName(DK.DesiredRota())) end
    return DK.RotaName(MODE_TO_ROTA[mode] or "unholy")
end

function M.DkSetMode(mode)
    M.cfg.dkRotationMode = mode
    if not M.ApplyRotaMode() then print(L("ClassHelper: Im Kampf - die Buttons wechseln nach dem Kampf.")) end
end

-- -----------------------------------------------------------------------------------------------
-- Rune engine
-- -----------------------------------------------------------------------------------------------
-- M.DkRunes(now) -> R with R[i] = { type = 1 Blood | 2 Unholy | 3 Frost | 4 Death, remain = s (0 = ready),
-- base = slot base type }, R.ready = { B, U, F, D } (runes ready now by their current type) and
-- R.total = { B, U, F, D } (all runes by current type). In 3.3 every depleted rune recharges on its
-- own, at the same time as its partner (one at a time per pair came with Cataclysm). Right after
-- login GetRuneType may not know a Death rune yet (until RUNE_TYPE_UPDATE): then the slot's base type.
-- Cached per GetTime(); RUNE_POWER_UPDATE / RUNE_TYPE_UPDATE invalidate it.
local runeCache = { at = nil }
function M.DkRunes(now)
    now = now or GetTime()
    if runeCache.at == now and runeCache.R then return runeCache.R end
    local R = { ready = { B = 0, U = 0, F = 0, D = 0 }, total = { B = 0, U = 0, F = 0, D = 0 } }
    for i = 1, 6 do
        local base = M.DK_RUNE_BASE[i]
        local t = GetRuneType and GetRuneType(i) or nil
        if t ~= 1 and t ~= 2 and t ~= 3 and t ~= 4 then t = base end
        local remain = 0
        if GetRuneCooldown then
            local start, duration, ready = GetRuneCooldown(i)
            if not ready and start and start > 0 and duration and duration > 0 then remain = math.max(start + duration - now, 0) end
        end
        R[i] = { type = t, remain = remain, base = base }
        local k = M.DK_TYPE_KEY[t]
        R.total[k] = R.total[k] + 1
        if remain <= 0 then R.ready[k] = R.ready[k] + 1 end
    end
    runeCache.at, runeCache.R = now, R
    return R
end
function M.DkRunesDirty() runeCache.at = nil end
DK.RUNE_POWER_UPDATE = M.DkRunesDirty
DK.RUNE_TYPE_UPDATE = M.DkRunesDirty

-- Time until a rune cost can be paid: every required rune gets its own slot (never one rune twice),
-- a slot of the required type or a Death rune; the assignment with the smallest "last rune ready"
-- wins, on a tie the one with fewer Death runes (they are worth keeping). -> eta (s, 0 = now),
-- death runes used, the slots used; nil when the cost can't be paid at all.
local TYPE_INDEX = { B = 1, U = 2, F = 3 }
function M.DkRuneETA(cost, R)
    if not cost then return 0, 0, {} end
    local need = {}
    for _, k in ipairs({ "B", "U", "F" }) do
        for _ = 1, (cost[k] or 0) do need[#need + 1] = TYPE_INDEX[k] end
    end
    if #need == 0 then return 0, 0, {} end
    local bestEta, bestDeath, bestSlots
    local used, slots = {}, {}
    local function assign(idx, eta, deaths)
        if bestEta and (eta > bestEta or (eta == bestEta and deaths >= bestDeath)) then return end
        if idx > #need then
            bestEta, bestDeath, bestSlots = eta, deaths, { unpack(slots) }
            return
        end
        for i = 1, 6 do
            local r = R[i]
            if not used[i] and (r.type == need[idx] or r.type == 4) then
                used[i] = true; slots[idx] = i
                assign(idx + 1, math.max(eta, r.remain), deaths + (r.type == 4 and 1 or 0))
                used[i] = nil; slots[idx] = nil
            end
        end
    end
    assign(1, 0, 0)
    return bestEta, bestDeath, bestSlots
end

-- Real cooldown of a spell (s, the GCD ignored; 999 = unknown/not castable). For rune spells a
-- cooldown up to M.DK_RUNE_CD_MAX is the rune recharge the client reports and is ignored (the rune
-- engine judges the runes); the short real ones (Ghoul Frenzy) come from the own cast time. The
-- just-cast guard (M.JUST_CAST) applies to spells without a rune cost and to rune spells with a
-- real cooldown, not to plain rune spells: their runes are gone the moment the cast lands.
M.DK_REAL_CD = { [ID.dnd] = true, [ID.vb] = true, [ID.rt] = true, [ID.mob] = true, [ID.bone] = true,
    [ID.army] = true, [ID.gfrenzy] = true }
function M.DkCD(id, now)
    now = now or GetTime()
    local name = SN(id)
    if not name or not M.KnowsSpell(id) then return 999 end
    local start, duration, enabled = GetSpellCooldown(name)
    if not start or enabled == 0 then return 999 end
    local rune = M.DK_RUNE_COST[id] ~= nil
    local limit = rune and M.DK_RUNE_CD_MAX or M.GCD_MAX
    local remain = 0
    if start > 0 and duration > limit then remain = math.max(start + duration - now, 0) end
    local last = M.lastCastAt[name] or -100
    if M.DK_SHORT_CD[id] then remain = math.max(remain, last + M.DK_SHORT_CD[id] - now) end
    if not rune or M.DK_REAL_CD[id] then
        local since = now - last
        if since >= 0 and since < M.JUST_CAST then remain = math.max(remain, M.JUST_CAST - since) end
    end
    return remain
end

-- Seconds until the spell is castable (cooldown, runes), nil when it can't be cast at all now
-- (unknown, not enough runic power, not usable, out of range). Rune spells skip IsUsableSpell (it
-- says "no" while the runes recharge, which would break the look-ahead).
function M.DkAvail(S, id, unit)
    if not M.KnowsSpell(id) then return nil end
    local cd = M.DkCD(id, S.now)
    if cd >= 999 then return nil end
    local cost = M.DK_RUNE_COST[id]
    if cost then
        local eta = M.DkRuneETA(cost, S.runes or M.DkRunes(S.now))
        if not eta then return nil end
        cd = math.max(cd, eta)
    elseif not M.Usable(id) then
        return nil
    end
    local rp = M.DK_RP_COST[id]
    if rp and (S.rp or 0) < rp then return nil end
    if not M.InRange(id, unit) then return nil end
    return cd
end

function M.DkReady(S, id, unit, lookahead)
    local cd = M.DkAvail(S, id, unit)
    return cd ~= nil and cd <= (lookahead or M.DK_LOOKAHEAD)
end

-- Button visuals of a rune spell: rune ETA, real cooldown and the running GCD (the client's own
-- cooldown for these spells is the rune recharge, see M.DkCD).
local function GcdRemain(name, now)
    local start, duration = GetSpellCooldown(name)
    if start and start > 0 and duration and duration > 0 and duration <= M.GCD_MAX then return math.max(start + duration - now, 0) end
    return 0
end
function M.DkButtonRemain(id)
    local now = GetTime()
    local name = SN(id)
    if not name then return 999 end
    local cd = M.DkCD(id, now)
    if cd >= 999 then return 999 end
    local eta = M.DkRuneETA(M.DK_RUNE_COST[id], M.DkRunes(now)) or 999
    return math.max(cd, eta, GcdRemain(name, now))
end

function M.DkRuneText(R)
    return string.format("B%d U%d F%d D%d", R.ready.B, R.ready.U, R.ready.F, R.ready.D)
end

-- -----------------------------------------------------------------------------------------------
-- Other state helpers
-- -----------------------------------------------------------------------------------------------
-- My diseases on the target (caster "player"): one scan per GetTime(). -> map spellId/name -> remain.
local tdCache = { at = nil }
function M.DkTargetDebuffs(now)
    now = now or GetTime()
    if tdCache.at == now then return tdCache end
    tdCache.at, tdCache.byId, tdCache.byName = now, {}, {}
    if UnitExists("target") then
        for i = 1, 40 do
            local n, _, _, count, _, _, expires, caster, _, _, spellId = UnitDebuff("target", i)
            if not n then break end
            if caster == "player" then
                local remain = (expires and expires > 0) and math.max(expires - now, 0) or 999
                if spellId and not tdCache.byId[spellId] then tdCache.byId[spellId] = remain end
                if not tdCache.byName[n] then tdCache.byName[n] = remain end
            end
        end
    end
    return tdCache
end
-- My disease on the target: up, remaining.
function M.DkMyDebuff(id, now)
    local c = M.DkTargetDebuffs(now)
    local r = c.byId[id] or c.byName[SN(id) or ""]
    if r then return true, r end
    return false, 0
end

-- Active presence: "blood" / "frost" / "unholy" (by name from the stance bar), nil = none.
local PRESENCES = { blood = ID.bpres, frost = ID.fpres, unholy = ID.upres }
function M.DkPresence()
    local n = GetNumShapeshiftForms and GetNumShapeshiftForms() or 3
    for i = 1, n do
        local _, name, active = GetShapeshiftFormInfo(i)
        if name and active then
            for key, id in pairs(PRESENCES) do if name == SN(id) then return key, id end end
        end
    end
end

-- Glyph by glyph spell ID (cached 5 s; talent events reset it).
local glyphCache, glyphAt = {}, -10
function M.DkHasGlyph(id)
    local now = GetTime()
    if now - glyphAt >= 5 or now < glyphAt then
        glyphCache, glyphAt = {}, now
        if GetGlyphSocketInfo then
            for i = 1, 6 do
                local enabled, _, spellId = GetGlyphSocketInfo(i)
                if enabled and spellId then glyphCache[spellId] = true end
            end
        end
    end
    return glyphCache[id] == true
end

-- Talent rank by the talent's name (= the name of its rank 1 spell); passive talents are not in the
-- spellbook, so IsSpellKnown can't tell. Cached until the talents change.
local talentCache
function M.DkTalentRank(id)
    if not talentCache then
        talentCache = {}
        if GetNumTalents and GetTalentInfo then
            for tab = 1, 3 do
                for i = 1, (GetNumTalents(tab) or 0) do
                    local name, _, _, _, rank = GetTalentInfo(tab, i)
                    if name then talentCache[name] = rank or 0 end
                end
            end
        end
    end
    return talentCache[SN(id) or ""] or 0
end
function M.DkTalentsChanged() talentCache = nil; glyphAt = -10 end

-- Runeforge enchant ID of a weapon slot (16 main hand, 17 off hand), 0 = none, nil = no weapon.
function M.DkRuneforge(slot)
    local link = GetInventoryItemLink("player", slot)
    if not link then return nil end
    return tonumber(tostring(link):match("item:%d+:(%d+)")) or 0
end
function M.DkRuneforgeName(enchant)
    if enchant == nil then return "-" end
    local f = M.DK_RUNEFORGES[enchant]
    return f and (SN(f.spell) or tostring(enchant)) or L("keine")
end

-- State snapshot handed to the rotations (a new table each tick; they may add fields):
--   base: now, rota, targetOK, targetHpPct, hpPct, moving, inCombat (M.BaseState)
--   aoe, rp, rpMax, runes (M.DkRunes: runes[i].type/remain, runes.ready.B/U/F/D, runes.total.B/U/F/D),
--   deathRunes (Death runes now, ready or not), allRunesDown (no rune ready),
--   ff, ffRemain, bp, bpRemain (my Frost Fever / Blood Plague on the target), diseases (both up),
--   presence ("blood"/"frost"/"unholy"/nil), presenceWanted (spell ID), ghoul (pet alive),
--   glyphDisease, reaping (talent rank), desolationTalent (rank), heartStrike, drw, gargoyleKnown,
--   ghoulFrenzyKnown, desolation, desolationRemain, boneShield, boneShieldRemain, boneShieldCharges,
--   horn, hornRemain (Horn of Winter or Strength of Earth), lust, procUp, procName,
--   combatTime (s since PLAYER_REGEN_DISABLED, 0 out of combat), casts (own casts of this fight:
--   { { name, at }, ... }, incl. the 2 s before the combat flag), runeforge (main hand enchant ID)
-- Blood also gets the TankCore fields (boss, bossRule, bossTarget, isTanking, ...) in M.DkBloodChain.
function M.DkState(now)
    local S = M.BaseState(now)
    now = S.now
    S.aoe = M.cfg.dkAoe and true or false
    S.rp, S.rpMax = UnitPower("player", 6) or 0, UnitPowerMax("player", 6) or 100
    S.runes = M.DkRunes(now)
    S.deathRunes = S.runes.total.D
    S.allRunesDown = (S.runes.ready.B + S.runes.ready.U + S.runes.ready.F + S.runes.ready.D) == 0
    S.ff, S.ffRemain = M.DkMyDebuff(ID.ff, now)
    S.bp, S.bpRemain = M.DkMyDebuff(ID.bp, now)
    S.diseases = S.ff and S.bp
    S.presence = M.DkPresence()
    S.presenceWanted = M.DK_PRESENCE_WANTED[S.rota]
    S.ghoul = UnitExists("pet") and not UnitIsDead("pet") and true or false
    S.glyphDisease = M.DkHasGlyph(ID.glyphDisease)
    S.reaping, S.desolationTalent = M.DkTalentRank(ID.reaping), M.DkTalentRank(ID.desolation)
    S.heartStrike, S.drw = M.KnowsSpell(ID.hs), M.KnowsSpell(ID.drw)
    S.gargoyleKnown, S.ghoulFrenzyKnown = M.KnowsSpell(ID.garg), M.KnowsSpell(ID.gfrenzy)
    S.desolation, S.desolationRemain = M.HasAura(M.DK_DESOLATION_BUFFS)
    local bone, boneRemain, _, _, boneCount = M.HasAura(ID.bone)
    S.boneShield, S.boneShieldRemain, S.boneShieldCharges = bone, boneRemain, boneCount
    S.horn, S.hornRemain = M.HasAura(M.DK_HORN_IDS)
    S.lust = (M.HasAura(M.DK_LUST_IDS)) and true or false
    local proc, _, procName = M.HasAura(M.DK_GARG_PROCS)
    S.procUp, S.procName = proc, procName
    local C = M.dkCombat
    S.combatTime = (S.inCombat and C.start) and (now - C.start) or 0
    S.casts = C.casts
    S.runeforge = M.DkRuneforge(16)
    return S
end

-- -----------------------------------------------------------------------------------------------
-- Own casts per fight (for the opener and similar sequences)
-- -----------------------------------------------------------------------------------------------
M.dkCombat = { start = nil, casts = {} }
M.dkRecentCasts = {} -- last casts, also out of combat (a pull starts with a cast before the combat flag)
function DK.UNIT_SPELLCAST_SUCCEEDED(unit, spell)
    if unit ~= "player" or not spell then return end
    local now = GetTime()
    local rec = { name = spell, at = now }
    table.insert(M.dkRecentCasts, rec)
    while #M.dkRecentCasts > 10 do table.remove(M.dkRecentCasts, 1) end
    if M.dkCombat.start then table.insert(M.dkCombat.casts, rec) end
    if M.activeRota == "blood" and M.DkBloodOnCast then M.DkBloodOnCast(spell, now)
    elseif M.activeRota == "unholy" and M.DkUnholyOnCast then M.DkUnholyOnCast(spell, now) end
end
function DK.PLAYER_REGEN_DISABLED()
    local now = GetTime()
    local casts = {}
    for _, c in ipairs(M.dkRecentCasts) do if now - c.at <= 2 then casts[#casts + 1] = c end end
    M.dkCombat = { start = now, casts = casts }
end

-- -----------------------------------------------------------------------------------------------
-- Buttons (secure, fixed macros; only the glow follows the recommendation)
-- -----------------------------------------------------------------------------------------------
-- { key, label, spell ID, macro condition }
M.DK_BUTTONS = {
    { "dcmd", "DC", ID.dcmd, "[@target,harm,nodead]" }, { "grip", "Grip", ID.grip, "[@target,harm,nodead]" },
    { "ibf", "IBF", ID.ibf }, { "vb", "VB", ID.vb }, { "rt", "RT", ID.rt }, { "ams", "AMS", ID.ams },
    { "rs", "RS", ID.rs }, { "it", "IT", ID.it }, { "ps", "PS", ID.ps }, { "pest", "Pest", ID.pest },
    { "ds", "DS", ID.ds }, { "hs", "HS", ID.hs }, { "bs", "BS", ID.bs }, { "bb", "BB", ID.bb },
    { "dnd", "DnD", ID.dnd }, { "how", "HoW", ID.how }, { "bt", "BT", ID.bt }, { "dc", "Coil", ID.dc },
    { "erw", "ERW", ID.erw }, { "ss", "SS", ID.ss }, { "garg", "Garg", ID.garg }, { "bone", "Bone", ID.bone },
    { "raise", "Ghoul", ID.raise }, { "army", "Army", ID.army }, { "gfrenzy", "GF", ID.gfrenzy },
    { "mob", "MoB", ID.mob, "[@target,harm,nodead]" }, -- Mark of Blood goes on the enemy
    { "drw", "DRW", ID.drw }, { "pact", "Pact", ID.pact },
    { "bpres", "BP", ID.bpres }, { "fpres", "FP", ID.fpres }, { "upres", "UP", ID.upres },
}

-- Heart Strike when known, else Blood Strike (the "hs" button of the Blood set).
function M.DkHeartStrikeId() return M.KnowsSpell(ID.hs) and ID.hs or ID.bs end

-- Gargoyle button: on-use gloves (item use effect or engineering tinker), on-use trinkets and the
-- racials before the summon (the Gargoyle snapshots haste and attack power), all off the GCD.
local function GargGloves()
    if M.cfg and M.cfg.dkGargGloves == false then return {} end
    local link = GetInventoryItemLink("player", 10)
    if not link then return {} end
    local enchant = tonumber(tostring(link):match("item:%d+:(%d+)")) or 0
    if M.DK_GLOVE_TINKERS[enchant] or M.OnUseTrinket(10) then return { 10 } end
    return {}
end
local function GargRacials()
    local t = {}
    for _, id in ipairs({ ID.berserking, ID.bloodFury }) do
        local n = SN(id)
        if n and M.KnowsSpell(id) then t[#t + 1] = "/cast " .. n end
    end
    return t
end
local gargButton = M.CdTrinket(ID.garg, { before = true, extraSlots = GargGloves, extraLines = GargRacials })
M.dkGargButton = gargButton
M.dkGargSlots = gargButton.slots
function M.DkGargMacro()
    local macro = gargButton.Macro()
    M.dkGargSlots = gargButton.slots
    return macro
end
-- Items of the Gargoyle macro: ready, shortest remaining cooldown (999 = none in the macro).
M.DkGargItems = gargButton.Trinkets

function DK.CreateButtons()
    for _, d in ipairs(M.DK_BUTTONS) do
        local btn = M.CreateSpellButton(M.KR, d[1], d[2], SN(d[3]) or ("spell:" .. d[3]), M.SpellMacro(d[3], d[4]))
        btn.dkSpellId = d[3]
        if M.DK_RUNE_COST[d[3]] then
            local id = d[3]
            btn.cooldownRemaining = function() return M.DkButtonRemain(id) end
        end
    end
    -- Heart Strike / Blood Strike follows the talents (rebuilt out of combat by RebuildSpellMacros)
    local hs = M.buttons.hs
    hs.macroBuilder = function()
        local id = M.DkHeartStrikeId()
        hs.dkSpellId, hs.spellName = id, SN(id)
        hs.icon:SetTexture(select(3, GetSpellInfo(id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
        hs.cooldownRemaining = function() return M.DkButtonRemain(hs.dkSpellId) end
        return M.SpellMacro(id)
    end
    M.SetMacro(hs, hs.macroBuilder())
    local garg = M.buttons.garg
    garg.macroBuilder, garg.cooldownRemaining = M.DkGargMacro, gargButton.Remaining
    M.SetMacro(garg, M.DkGargMacro())
end

-- -----------------------------------------------------------------------------------------------
-- Buff bar
-- -----------------------------------------------------------------------------------------------
local ALL = { blood = true, unholy = true, dkfrost = true }
local DPS = { unholy = true, dkfrost = true }
local UNHOLY = { unholy = true }
local Tip = M.Tip

-- Out of combat: point a secure buff button at another spell.
local function SyncSpell(btn, id)
    if InCombatLockdown() or btn.dkSpellId == id then return end
    btn.dkSpellId = id
    btn:SetAttribute("type", "spell")
    btn:SetAttribute("spell", SN(id))
    btn.icon:SetTexture(select(3, GetSpellInfo(id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
end

local function CheckPresence(data, btn)
    local want = M.DK_PRESENCE_WANTED[M.activeRota] or ID.bpres
    SyncSpell(btn, want)
    local key, id = M.DkPresence()
    if not key then return false, 0 end
    if id == want then return true, 999, SN(id) end
    return false, 0, SN(id) -- the wrong presence is as bad as none (red)
end

-- Buff-bar check of a buff: active, remain, name only (M.HasAura's 4th/5th values would read as
-- neutral/warn in the check contract).
local function AuraCheck(ids)
    local up, remain, name = M.HasAura(ids)
    return up, remain, name
end

local function CheckGhoul()
    if UnitExists("pet") and not UnitIsDead("pet") then return true, 999, UnitName("pet") end
    return false, 0
end

local function CheckBone()
    if not M.KnowsSpell(ID.bone) then return false, 0, nil, true end
    return AuraCheck(ID.bone)
end

-- Runeforge: Blood tank forges; Unholy Fallen Crusader (Cinderglacier yellow); Frost Fallen Crusader
-- or Razorice (Cinderglacier yellow). No weapon: grey. Any other forge: red.
function M.DkRuneforgeStatus(rota)
    local mh, oh = M.DkRuneforge(16), M.DkRuneforge(17)
    if mh == nil then return false, 0, nil, true end
    local function ok(e)
        local f = e and M.DK_RUNEFORGES[e]
        if not f then return nil end
        if rota == "blood" then return f.kind == "tank" and "ok" or "warn" end
        if e == 3368 then return "ok" end
        if rota == "dkfrost" and e == 3370 then return "ok" end
        if e == 3369 then return "warn" end
        return nil
    end
    local a, b = ok(mh), oh and oh > 0 and ok(oh) or nil
    local best = (a == "ok" or b == "ok") and "ok" or ((a == "warn" or b == "warn") and "warn" or nil)
    local name = M.DkRuneforgeName(mh)
    if best == "ok" then return true, 999, name end
    if best == "warn" then return true, 999, name, false, true end
    return false, 0, name
end
local function CheckRuneforge() return M.DkRuneforgeStatus(M.activeRota) end

local function CheckDiseases()
    if not (UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target")) then return false, 0, nil, true end
    local ff, ffr = M.DkMyDebuff(ID.ff)
    local bp, bpr = M.DkMyDebuff(ID.bp)
    if ff and bp then return true, math.min(ffr, bpr) end
    return false, 0
end

local function CheckDesolation()
    if M.DkTalentRank(ID.desolation) == 0 then return false, 0, nil, true end
    return AuraCheck(M.DK_DESOLATION_BUFFS)
end

function DK.BuffList()
    local list = {
        { key = "dk_presence", label = "Präsenz", cast = SN(ID.bpres), iconSpellId = ID.bpres, required = true, rotas = ALL,
          check = CheckPresence, tooltip = Tip(function()
              local want = M.DK_PRESENCE_WANTED[M.activeRota] or ID.bpres
              local t = { string.format(L("Gewünscht: %s"), SN(want) or "?") }
              local key, id = M.DkPresence()
              if key and id ~= want then t[#t + 1] = L("Andere Präsenz aktiv - Klick wirkt die gewünschte") end
              t[#t + 1] = L("Klick: Buff wirken")
              return t
          end) },
        -- Horn of Winter; Strength of Earth Totem gives the same buff value, so it counts too
        { key = "dk_horn", label = "Horn", cast = SN(ID.how), iconSpellId = ID.how, required = true, rotas = ALL,
          check = function() return AuraCheck(M.DK_HORN_IDS) end },
        { key = "dk_bone", label = "Knochen", cast = SN(ID.bone), iconSpellId = ID.bone, required = true, rotas = UNHOLY,
          check = CheckBone },
        { key = "dk_ghoul", label = "Ghul", cast = SN(ID.raise), iconSpellId = ID.raise, required = true, rotas = UNHOLY,
          check = CheckGhoul, tooltip = Tip(function() return { L("Ghul fehlt - Klick ruft ihn") } end) },
    }
    for _, data in ipairs(M.SHARED_BUFFS) do list[#list + 1] = data end -- flask, food
    list[#list + 1] = { key = "dk_forge", label = "Rune", iconSpellId = 53344, required = true, statusOnly = true, rotas = ALL,
        check = CheckRuneforge, tooltip = Tip(function()
            local t = { string.format(L("Waffe: %s"), M.DkRuneforgeName(M.DkRuneforge(16))) }
            if M.DkRuneforge(17) then t[#t + 1] = string.format(L("Nebenhand: %s"), M.DkRuneforgeName(M.DkRuneforge(17))) end
            if M.activeRota == "blood" then t[#t + 1] = L("Gewünscht (Tank): Steinhautgargoyle, Nerubischer Panzer, Schwert- oder Zauberbrecher")
            elseif M.activeRota == "dkfrost" then t[#t + 1] = L("Gewünscht: Gefallener Kreuzfahrer oder Razorice (Cinderglacier gelb)")
            else t[#t + 1] = L("Gewünscht: Gefallener Kreuzfahrer (Cinderglacier gelb)") end
            t[#t + 1] = L("Statusanzeige: rot fehlt, grün aktiv")
            return t
        end) }
    list[#list + 1] = { key = "dk_diseases", label = "Seuchen", iconSpellId = ID.ff, required = true, statusOnly = true, rotas = UNHOLY,
        check = CheckDiseases, tooltip = Tip(function() return { L("Krankheiten auf dem Ziel (von dir)"), L("Statusanzeige: rot fehlt, grün aktiv") } end) }
    list[#list + 1] = { key = "dk_desolation", label = "Verwüstung", iconSpellId = M.DK_DESOLATION_BUFFS[1], required = true, statusOnly = true,
        rotas = UNHOLY, check = CheckDesolation, tooltip = Tip(function()
            return { M.DkTalentRank(ID.desolation) == 0 and L("Talent fehlt") or L("Statusanzeige: rot fehlt, grün aktiv") }
        end) }
    return list
end

-- Show the entries of the mode in a row (out of combat: secure buttons); in combat it waits.
function DK.LayoutBuffs(rota)
    if not M.buffBar then return end
    if InCombatLockdown() then M.dkLayoutPending = true; return end
    M.dkLayoutPending = nil
    M.LayoutBuffRow(rota)
end

-- -----------------------------------------------------------------------------------------------
-- Blood tank: TankCore
-- -----------------------------------------------------------------------------------------------
-- Dark Command on the boss, Death Grip (also a taunt) while it is on cooldown; both on my target.
M.dkTank = M.NewTank({ prefix = "dk", lookahead = M.DK_LOOKAHEAD,
    taunts = { { key = "dcmd", id = ID.dcmd, unit = "target" }, { key = "grip", id = ID.grip, unit = "target" } },
    moments = { "reaper", "breath", "pungent", "frenzy", "stomp", "buffet" } })
-- Boss moment -> defensive button: big physical hits -> Icebound Fortitude, magic -> Anti-Magic Shell.
M.DK_MOMENT_DEFENSIVE = { frenzy = "ibf", pungent = "ibf", stomp = "ibf", buffet = "ibf", reaper = "ams", breath = "ams" }

-- Default defensive slot (the Blood rotation file may replace it: staggering, health thresholds):
-- the current TankCore moment's defensive when it is ready and not already up.
function M.DkBloodDefensiveReco(S)
    if not S.inCombat then return nil end
    local why, name = M.TankMoment(M.dkTank, S)
    local key = name and M.DK_MOMENT_DEFENSIVE[name]
    if not key then return nil end
    local id = ID[key]
    if M.HasAura(id) or not M.DkReady(S, id) then return nil end
    return key, true, string.format(L("Verteidigung: %s"), why)
end

-- Blood chain: boss state, defensive > taunt > rotation (the taunt note carries the rotation note).
function M.DkBloodChain(S)
    M.TankBossState(M.dkTank, S)
    local key, urgent, note, prep, side = M.DkBloodDefensiveReco(S)
    if key then return key, urgent, note, prep, side end
    local tkey, turgent, tnote, tprep = M.TankTauntReco(M.dkTank, S)
    key, urgent, note, prep, side = M.DkBloodReco(S)
    if tkey then
        if note then tnote = tnote .. " | " .. note end
        return tkey, turgent, tnote, tprep, side
    end
    if S.tauntHint then
        local hint = string.format(L("Spott nötig - Boss ins Ziel nehmen: %s"), S.tauntHint)
        note = note and (hint .. " | " .. note) or hint
    end
    return key, urgent, note, prep, side
end

-- Rotation hooks; DeathKnightBlood.lua / DeathKnightUnholy.lua define the real ones.
M.DkBloodReco = M.DkBloodReco or function() return nil end
M.DkUnholyReco = M.DkUnholyReco or function() return nil end

-- -----------------------------------------------------------------------------------------------
-- Recommendation (every 0.1 s while the bar is shown)
-- -----------------------------------------------------------------------------------------------
function DK.Update(now)
    local S = M.DkState(now)
    local reco, urgent, note, prep, side
    if S.rota == "blood" then reco, urgent, note, prep, side = M.DkBloodChain(S)
    elseif S.rota == "unholy" then reco, urgent, note, prep, side = M.DkUnholyReco(S) end
    M.MarkRecommended(reco, urgent, prep)
    -- side highlights (e.g. Rune Strike, off the GCD) next to the main recommendation
    for _, e in ipairs(side or {}) do
        local b = M.buttons[e[1]]
        if b and e[1] ~= reco then M.ButtonSetState(b, e[2] or "glow", e[2] == "prep" and 0.80 or 1) end
    end
    if not reco then M.OneButtonIdle(L("Rota folgt")) end
    M.NoteRecommendation(reco, note)
    M.dkReco, M.dkNote, M.dkSide, M.dkState = reco, note, side, S

    local pres = "|cffff3333" .. L("keine") .. "|r"
    if S.presence then
        local id = PRESENCES[S.presence]
        pres = (id == S.presenceWanted and "|cff33ff33" or "|cffff3333") .. (SN(id) or "?") .. "|r"
    end
    M.KR.info:SetText(string.format("%s  %s  %s  RP %d%s  %s", DK.RotaName(S.rota), pres, M.DkRuneText(S.runes), S.rp,
        S.aoe and "  |cffffaa00AoE|r" or "", note or ""))
    if M.KR.debugInfo then
        if M.cfg.debugMode then
            M.KR.debugInfo:SetText(string.format("DBG reco=%s reason=%s | rota=%s runes=%s RP=%d FF=%.1f BP=%.1f pres=%s", tostring(reco), tostring(note),
                tostring(S.rota), M.DkRuneText(S.runes), S.rp, S.ff and S.ffRemain or 0, S.bp and S.bpRemain or 0, tostring(S.presence)))
        else
            M.KR.debugInfo:SetText("")
        end
    end
end

function DK.COMBAT_LOG_EVENT_UNFILTERED(...)
    if M.activeRota == "blood" then
        M.TankCombatLog(M.dkTank, ...)
        if M.DkBloodCombatLog then M.DkBloodCombatLog(...) end
    elseif M.activeRota == "unholy" and M.DkUnholyCombatLog then
        M.DkUnholyCombatLog(...)
    end
end

DK.UNIT_AURA = M.AuraUnitEvent

function DK.PLAYER_REGEN_ENABLED()
    if M.dkLayoutPending then DK.LayoutBuffs(M.activeRota) end
    M.dkCombat = { start = nil, casts = {} }
end

-- Talent change: the automatic flask follows the new tree at once; talent/glyph caches.
function DK.PLAYER_TALENT_UPDATE() M.autoFlaskCache = nil; M.DkTalentsChanged() end
DK.ACTIVE_TALENT_GROUP_CHANGED = DK.PLAYER_TALENT_UPDATE
DK.CHARACTER_POINTS_CHANGED = DK.PLAYER_TALENT_UPDATE

-- -----------------------------------------------------------------------------------------------
-- Status, options, slash commands
-- -----------------------------------------------------------------------------------------------
function M.DkStatusLines()
    local S = M.DkState()
    local key, id = M.DkPresence()
    local want = M.DK_PRESENCE_WANTED[M.activeRota] or ID.bpres
    return {
        string.format(L("Todesritter-Modus: %s"), M.DkModeText()),
        string.format(L("Präsenz: %s (gewünscht: %s)   Runenmacht: %d"), key and (SN(id) or "?") or L("keine"), SN(want) or "?", S.rp),
        string.format(L("Runen: %s"), M.DkRuneText(S.runes)),
        string.format(L("Runenschmiede: %s / %s"), M.DkRuneforgeName(M.DkRuneforge(16)), M.DkRuneforgeName(M.DkRuneforge(17))),
        string.format(L("Seuchenglyphe: %s   Ghul: %s"), S.glyphDisease and L("ja") or L("nein"), S.ghoul and L("ja") or L("nein")),
    }
end

local function hidden() return M.CLASS ~= "DEATHKNIGHT" end
local function getter(info) return M.cfg[info[#info]] end
local function setter(info, v) M.cfg[info[#info]] = v end
local function pct(id, order, maxV, disabled)
    return { type = "range", order = order, min = 5, max = maxV or 90, step = 1, disabled = disabled,
        name = function() return string.format(L("%s bei Leben unter (%%)"), SN(id) or "?") end }
end
local function noHp() return not M.cfg.dkDefHp end

M.CLASS_OPTIONS.deathknight = { type = "group", name = LF("Todesritter"), order = 2, hidden = hidden, get = getter, set = setter, args = {
    dkRotationMode = { type = "select", name = LF("Todesritter-Modus"), order = 1,
        desc = LF("Automatisch: der Talentbaum mit den meisten Punkten entscheidet (Blut = Tank, Unheilig, Frost = nur Buff-Leiste). Die Buttons wechseln nur außerhalb des Kampfes."),
        values = function()
            return { auto = string.format(L("Automatisch (%s)"), DK.RotaName(DK.DesiredRota())), blood = L("Blut"), unholy = L("Unheilig"), frost = L("Frost: nur Buff-Leiste") }
        end,
        set = function(_, v) M.DkSetMode(v) end },
    dkAoe = { type = "toggle", name = LF("AoE-Modus (Tod und Verfall, Blutsieden, Pestilenz)"), order = 2, width = "full" },
    status = { type = "description", order = 3, fontSize = "medium", name = function() return table.concat(M.DkStatusLines(), "\n") end },
} }

M.CLASS_OPTIONS.dkBlood = { type = "group", name = LF("Todesritter: Blut"), order = 2.3, hidden = hidden, get = getter, set = setter, args = {
    dkOpener = { type = "toggle", name = LF("Aggro-Opener"), order = 1, width = "full",
        desc = LF("Beim Pull: Eisige Berührung x2, Seuchenstoß, Blutzapfer, Eisige Berührung, Runenwaffe ermächtigen, Eisige Berührung x3; danach die normale Rota. Nur die möglichen Schritte.") },
    dkDsHpPct = pct(ID.ds, 2, 95),
    dkBloodErw = { type = "select", order = 3, name = function() return string.format(L("%s außerhalb des Openers"), SN(ID.erw) or "?") end,
        values = function() return { empty = L("Nur im Notfall oder wenn alle Runen leer sind"), off = L("Nie") } end },
    dkDefHp = { type = "toggle", name = LF("Lebens-Schwellen"), order = 10, width = "full" },
    dkRtPct = pct(ID.rt, 11, 90, noHp),
    dkVbPct = pct(ID.vb, 12, 90, noHp),
    dkIbfPct = pct(ID.ibf, 13, 90, noHp),
    dkUseMoB = { type = "toggle", order = 14, width = "full", name = function() return string.format(L("%s nutzen (optional)"), SN(ID.mob) or "?") end },
    dkUsePact = { type = "toggle", order = 15, width = "full", name = function() return string.format(L("%s nutzen (optional)"), SN(ID.pact) or "?") end },
} }

M.CLASS_OPTIONS.dkBloodTaunt = { type = "group", name = LF("Todesritter: Blut - Spott"), order = 2.4, hidden = hidden, get = getter, set = setter,
    args = M.TankTauntArgs(M.dkTank, "Dunkler Befehl (rot), bei Abklingzeit Todesgriff: wenn der Boss einen anderen Spieler angreift, der die Wechsel-Schwächung ab der Schwelle trägt, und deine eigenen Stapel weg sind (Seuchenmord: wenn du weniger Stapel hast). Nie, solange du den Boss tankst. Der Boss muss dein Ziel sein.") }

M.CLASS_OPTIONS.dkBloodDef = { type = "group", name = LF("Todesritter: Blut - Verteidigung"), order = 2.5, hidden = hidden, get = getter, set = setter, args = {
    dkDef = { type = "toggle", name = LF("Verteidigung bei Boss-Mechaniken"), order = 1, width = "full",
        desc = LF("Eisige Gegenwehr bei Saurfangs Raserei (wenn du ihn tankst), Fauldarms Stechender Seuche, Gormoks Stampfen (Standard aus) und Sindragosas Mystischem Puffer; Antimagische Hülle bei Seelenernter auf dir und Sindragosas Frostatem (wenn du sie tankst). Nur wenn bereit.") },
} }
M.TankMomentArgs(M.dkTank, M.CLASS_OPTIONS.dkBloodDef.args)

M.CLASS_OPTIONS.dkUnholy = { type = "group", name = LF("Todesritter: Unheilig"), order = 2.6, hidden = hidden, get = getter, set = setter, args = {
    dkGargMode = { type = "select", name = LF("Gargoyle-Modus"), order = 1, width = "double",
        values = function() return { buffs = L("Bei Abklingzeit mit Buffs (Krankheiten, Verwüstung)"), lust = L("Nach dem ersten auf Kampfrausch/Heldentum warten") } end },
    dkGargPresence = { type = "toggle", name = LF("Präsenzwechsel für den Gargoyle"), order = 2, width = "full",
        desc = LF("Unheilige Präsenz für die Beschwörung, danach zurück in die Blutpräsenz (kostet eine Unheilig- und eine Blutrune). Quelle: WotLK-Classic-Guides, für 3.3 nicht belegt.") },
    dkGargGloves = { type = "toggle", name = LF("Handschuhe (/use 10) im Gargoyle-Makro"), order = 3, width = "full",
        desc = LF("Nur wenn die Handschuhe einen Benutzen-Effekt oder eine Ingenieurs-Verbesserung haben. Die Gargoyle-Taste nutzt auch die Schmuckstücke (13/14) mit Benutzen-Effekt, vor der Beschwörung (der Gargoyle übernimmt Tempo und Angriffskraft beim Beschwören)."),
        set = function(_, v)
            if M.InCombatRefuse() then return end
            M.cfg.dkGargGloves = v
            M.RebuildSpellMacros()
        end },
} }

-- /ch commands of the Death Knight module; true = handled.
function DK.Slash(cmd, arg)
    local a = string.lower(arg or "")
    if cmd == "rota" or cmd == "rotation" then
        local mode = ({ auto = "auto", blood = "blood", blut = "blood", unholy = "unholy", unheilig = "unholy", frost = "frost" })[a]
        if mode then M.DkSetMode(mode) end
        print(string.format(L("ClassHelper: Todesritter-Modus = %s"), M.DkModeText()))
        if not mode then print(L("/ch rota auto|blut|unheilig|frost - Todesritter-Modus (auto = nach Talenten)")) end
        return true
    elseif cmd == "aoe" then
        local v = M.OnOff(a)
        if v == nil then v = not M.cfg.dkAoe end
        M.cfg.dkAoe = v
        print(string.format(L("ClassHelper: AoE-Modus %s"), v and L("AN") or L("AUS")))
        return true
    elseif cmd == "dk" or cmd == "todesritter" or cmd == "deathknight" then
        for _, l in ipairs(M.DkStatusLines()) do print(l) end
        return true
    end
end

function DK.SlashHelp()
    print(L("/ch rota auto|blut|unheilig|frost - Todesritter-Modus (auto = nach Talenten)"))
    print(L("/ch aoe an|aus - AoE-Modus (Tod und Verfall, Blutsieden)"))
    print(L("/ch dk - Todesritter-Status (Runen, Runenmacht, Präsenz, Runenschmiede)"))
end
