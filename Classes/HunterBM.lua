-- ClassHelper: Beast Mastery Hunter (Tierherrschaft, talent tree 1) - spec file (WotLK 3.3.5a).
-- Contract: "Spec interface" at the top of Classes\Hunter.lua; state fields and helpers: the header of
-- Classes\HunterCommon.lua. This file only fills M.HunSpec.bm, its own buttons (keys "bm_..."), its buff
-- entry ("hun_bm_..."), options (M.CLASS_OPTIONS.hunter_bm.args), settings (M.DEFAULTS.profile.hunBm...)
-- and texts (E["German"] = "English").
--
-- Priority (SimulationCraft WotLK sc_hunter.cpp 21094a5, Patch 3.3.3, Beast Mastery list; cooldown pairing
-- from the Elitist Jerks guide "Raiding as Beast Master in 3.3.3"):
--   on the GCD
--   1. Bestial Wrath when the pet attacks my target (else the 10 s rage is spent on the way), target worth it
--      (elite / boss / player, or it lives >= 10 s; unknown = long); ready within 0.4 s: shown blue (wait)
--   2. Kill Shot (target <= 20 %)
--   3. Serpent Sting when MY sting is not on the target (no early refresh, SimC) and the target lives > 6 s
--   4. AoE (option): Multi-Shot first
--   5. Aimed Shot when talented, else Multi-Shot (SimC)
--   6. Arcane Shot unless Glyph of Steady Shot AND armor penetration rating >= 800 (SimC generator rule)
--   7. AoE (option): Volley as the filler
--   8. Steady Shot (filler)
--   In Aspect of the Viper 4-6 are skipped (EJ, option); moving: no Steady / Multi-Shot / Volley.
--   off the GCD (shown as the main key with the GCD shot glowing next to it)
--   a. Kill Command (pet at the target): SimC "sync=bestial_wrath" and "if=cooldown.bestial_wrath.remains >= KC
--      cooldown": during Bestial Wrath, or when the next Bestial Wrath is at least one KC cooldown away
--      (the KC cooldown is read from the client after its first use: Catlike Reflexes; 60 s before that)
--   b. Call of the Wild (pet bar, autocast off): with Bestial Wrath, or right away when it is > 10 s away
--   c. Rapid Fire + on-use trinkets (shared "rf" button): with Bestial Wrath (Rapid Fire at most 15 s, trinkets
--      20 s of waiting), under Bloodlust/Heroism at once; option: on cooldown or Bloodlust only (SimC)
-- Pet hints (note and buff entry): pet not at the target, autocast differs from the wanted setup (Bite/Claw/
-- Smack, the special - Furious Howl, Monstrous Bite, Lava Breath -, Rabid, Dash/Dive on; Call of the Wild off
-- while it is cast by hand; Growl on alone, off in a group; Cower off).
local M = select(2, ...).M
if not M or not M.HunSpec then return end
local L, E, LF = M.L, M.L_EN, M.LF
local SN = M.SN

-- -----------------------------------------------------------------------------------------------
-- Constants (IDs: db.rising-gods.de, research of 2026-11-18)
-- -----------------------------------------------------------------------------------------------
M.HUN_ID.bw = 19574             -- Bestial Wrath (pet buff with the same ID)
M.HUN_ID.cotw = 53434           -- Call of the Wild (pet ability; buff on hunter and pet)
M.HUN_BM = {
    TBW = 34471,                -- The Beast Within (buff on the hunter while Bestial Wrath runs)
    GLYPH_STEADY = 56826,       -- Glyph of Steady Shot (glyph spell, GetGlyphSocketInfo)
    GROWL = 2649, COWER = 1742,
    -- pet abilities with autocast ON: Bite, Claw, Smack, Furious Howl, Monstrous Bite, Lava Breath, Spirit Strike,
    -- Acid Spit, Rabid, Dash, Dive
    AUTO_ON = { 52474, 52472, 52476, 64495, 55499, 58611, 61198, 55754, 53401, 61684, 23145 },
    BW_MIN_TTD = 10,            -- Bestial Wrath only on targets that live this long (elite/boss/player always)
    BW_WAIT = 0.4,              -- Bestial Wrath ready this soon: wait for it (blue)
    KC_DEFAULT = 60,            -- Kill Command cooldown until the client showed it (Catlike Reflexes: 50/40/30)
    COTW_MAX_WAIT = 10, COTW_MIN_TTD = 15,
    RF_MAX_WAIT = 15, RF_MIN_TTD = 15, TRINKET_MAX_WAIT = 20,
    SERPENT_MIN_TTD = 6,        -- wowsims
    SERPENT_REFRESH = 0.3,      -- my sting with less left counts as gone (the new one lands after it ran out)
    ARP_RATING = 25,            -- GetCombatRating index of armor penetration
}
local C = M.HUN_BM

-- Settings (profile)
local DEF = M.DEFAULTS.profile
DEF.hunBmCotwMode = "bw"        -- "bw" (by hand with Bestial Wrath, EJ), "auto" (pet autocast, SimC), "off"
DEF.hunBmRfMode = "bw"          -- "bw" (with Bestial Wrath), "cd" (on cooldown), "lust" (Bloodlust only, SimC)
DEF.hunBmArcane = "simc"        -- "simc", "always", "never"
DEF.hunBmArpLimit = 800         -- SimC: no Arcane Shot with the Steady glyph from this armor penetration rating
DEF.hunBmViperSkip = true       -- in Aspect of the Viper: no Multi-Shot / Aimed / Arcane (EJ)
DEF.hunBmAoe = false            -- AoE: Multi-Shot first, Volley as the filler
DEF.hunBmPetHints = true        -- pet hints (autocast, not at the target)

-- -----------------------------------------------------------------------------------------------
-- Texts
-- -----------------------------------------------------------------------------------------------
E["Zorn: Tier am Ziel"] = "Bestial Wrath: pet at the target"
E["Zorn gleich bereit (%.1fs)"] = "Bestial Wrath almost ready (%.1fs)"
E["Tier nicht am Ziel: Zorn wartet"] = "Pet not at the target: Bestial Wrath waits"
E["Zorn läuft: %s"] = "Bestial Wrath up: %s"
E["Zorn in %ds: %s"] = "Bestial Wrath in %ds: %s"
E["Ziel unter 20 %%: %s"] = "Target below 20 %%: %s"
E["Biss fehlt: %s"] = "Sting missing: %s"
E["AoE: %s"] = "AoE: %s"
E["Fueller: %s"] = "Filler: %s"
E["Mana fehlt: %s"] = "Mana short: %s"
E["Laufen: nur Sofortschüsse"] = "Moving: instant shots only"
E["Kampfrausch: %s"] = "Bloodlust: %s"
E["Autocast an: %s"] = "Autocast on: %s"
E["Autocast aus: %s"] = "Autocast off: %s"
E["Tier-Autocast"] = "Pet autocast"
E["Autocast passt"] = "Autocast fine"
E["Grün: Autocast wie empfohlen, gelb: abweichend (Rechtsklick auf die Fähigkeit der Tierleiste)"] =
    "Green: autocast as recommended, yellow: differs (right-click the ability on the pet bar)"
E["Tierherrschaft: %s bereit, %s"] = "Beast Mastery: %s ready, %s"
E["Zorn %s"] = "Bestial Wrath %s"
E["bereit"] = "ready"
E["Befehl zum Töten: Abklingzeit %ds (gelesen: %s)"] = "Kill Command: cooldown %ds (read: %s)"
E["ja"] = "yes"
E["nein"] = "no"
E["%s: %s, Autocast %s"] = "%s: %s, autocast %s"
E["nicht auf der Tierleiste"] = "not on the pet bar"
E["Ruf der Wildnis"] = "Call of the Wild"
E["Mit Zorn (von Hand, Autocast aus)"] = "With Bestial Wrath (by hand, autocast off)"
E["Autocast des Tiers (SimC)"] = "Pet autocast (SimC)"
E["Nicht anzeigen"] = "Don't show"
E["%s: Zorn des Wildtiers bündeln (Elitist Jerks) oder dem Tier überlassen (SimC)."] =
    "%s: pair it with Bestial Wrath (Elitist Jerks) or leave it to the pet (SimC)."
E["Schnellfeuer und Schmuck"] = "Rapid Fire and trinkets"
E["Mit Zorn (höchstens 15 s warten)"] = "With Bestial Wrath (wait at most 15 s)"
E["Bei Bereitschaft"] = "On cooldown"
E["Nur unter Kampfrausch/Heldentum (SimC)"] = "Only under Bloodlust/Heroism (SimC)"
E["Arkaner Schuss"] = "Arcane Shot"
E["SimC: außer mit Glyphe des zuverlässigen Schusses und hohem Rüstungsdurchschlag"] =
    "SimC: unless Glyph of Steady Shot and high armor penetration"
E["Immer"] = "Always"
E["Nie"] = "Never"
E["Rüstungsdurchschlag-Wertung für den Verzicht auf Arkanen Schuss"] = "Armor penetration rating to drop Arcane Shot"
E["Im Aspekt der Viper teure Schüsse weglassen"] = "Skip expensive shots in Aspect of the Viper"
E["AoE: Mehrfachschuss zuerst, Salve als Füller"] = "AoE: Multi-Shot first, Volley as the filler"
E["Tier-Hinweise (Autocast, nicht am Ziel)"] = "Pet hints (autocast, not at the target)"
E["/ch aoe an|aus - Tierherrschaft: AoE (Mehrfachschuss, Salve)"] = "/ch aoe on|off - Beast Mastery: AoE (Multi-Shot, Volley)"
E["/ch tier - Status Tierherrschaft (Zorn, Befehl zum Töten, Tier-Autocast)"] = "/ch bm - Beast Mastery status (Bestial Wrath, Kill Command, pet autocast)"
E["ClassHelper: Tierherrschaft-AoE %s"] = "ClassHelper: Beast Mastery AoE %s"
E["Zorn: %s"] = "BW: %s"
E["Tier am Ziel"] = "pet at target"
E["Tier nicht am Ziel"] = "pet not at target"

-- -----------------------------------------------------------------------------------------------
-- State helpers
-- -----------------------------------------------------------------------------------------------
M.hunBm = M.hunBm or { kcDur = nil, glyphAt = -100, glyph = false }
local bm = M.hunBm

-- Buff on the pet by spell ID or name.
local function PetAura(id)
    if not UnitExists("pet") then return false end
    local name = SN(id)
    for i = 1, 40 do
        local n, _, _, _, _, _, _, _, _, _, sid = UnitBuff("pet", i)
        if not n then break end
        if sid == id or n == name then return true end
    end
    return false
end

local function GlyphSteady(now)
    if now - bm.glyphAt >= 5 or now < bm.glyphAt then
        bm.glyphAt, bm.glyph = now, false
        if GetGlyphSocketInfo then
            for i = 1, 6 do
                local enabled, _, gid = GetGlyphSocketInfo(i)
                if enabled and gid == C.GLYPH_STEADY then bm.glyph = true end
            end
        end
    end
    return bm.glyph
end

-- Wanted pet autocast by ability name: true on, false off (nil = not touched).
local function WantedAutocast(S)
    local want = {}
    for _, id in ipairs(C.AUTO_ON) do local n = SN(id); if n then want[n] = true end end
    local mode = M.cfg.hunBmCotwMode
    local cotw = SN(M.HUN_ID.cotw)
    if cotw and mode == "bw" then want[cotw] = false elseif cotw and mode == "auto" then want[cotw] = true end
    local growl, cower = SN(C.GROWL), SN(C.COWER)
    local group = (GetNumRaidMembers() or 0) > 0 or (GetNumPartyMembers() or 0) > 0
    if growl then want[growl] = not group end
    if cower then want[cower] = false end
    return want
end

-- One walk over the pet bar: Call of the Wild (slot cooldown, autocast) and the autocast differences.
local function PetBar(S, now)
    local P = { cotwCd = nil, cotwAuto = nil, on = {}, off = {} }
    if not S.pet or not GetPetActionInfo then return P end
    local want = WantedAutocast(S)
    local cotw = SN(M.HUN_ID.cotw)
    for i = 1, (NUM_PET_ACTION_SLOTS or 10) do
        local name, _, _, isToken, _, allowed, enabled = GetPetActionInfo(i)
        if name and not isToken then
            if name == cotw then
                local s, d = GetPetActionCooldown(i)
                P.cotwCd = (s and s > 0 and d and d > 1.5) and math.max(s + d - now, 0) or 0
                P.cotwAuto = enabled and true or false
            end
            local w = want[name]
            if allowed and w ~= nil and (enabled and true or false) ~= w then
                local list = w and P.on or P.off
                list[#list + 1] = name
            end
        end
    end
    return P
end

-- Target worth the long cooldowns: elite, boss, player, or it lives long enough (unknown = long).
local function Worthy(S, minTtd)
    local cl = UnitClassification("target")
    if cl == "elite" or cl == "rareelite" or cl == "worldboss" or UnitIsPlayer("target") then return true end
    return S.ttd == nil or S.ttd >= minTtd
end

-- -----------------------------------------------------------------------------------------------
-- Spec
-- -----------------------------------------------------------------------------------------------
local spec = {
    key = "bm",
    buttons = {
        { "bm_bw", "BW", M.HUN_ID.bw },
        { "bm_cotw", "CotW", M.HUN_ID.cotw },
    },
    set = { "auto", "mark", "bm_bw", "kc", "kill", "serpent", "aimed", "multi", "arcane", "steady", "bm_cotw", "rf", "volley", "pot", "md", "fd" },
}
M.HunSpec.bm = spec

function spec.State(S, now)
    local K = { known = {} }
    S.bm = K
    -- Bestial Wrath
    K.bwKnown = M.HunKnows("bw")
    K.bwCd = K.bwKnown and M.HunCD("bw", now) or 999
    K.bwUp = PetAura(M.HUN_ID.bw) or (M.HasAura({ C.TBW })) and true or false
    K.petAtTarget = S.pet and S.petOnTarget and UnitAffectingCombat("pet") and true or false
    K.worthy = S.targetOK and Worthy(S, C.BW_MIN_TTD)
    K.bwInPlay = K.bwKnown and K.worthy
    local bwUsable = M.HunUsable("bw")
    K.bwReady = K.bwInPlay and not K.bwUp and K.bwCd <= 0 and bwUsable and K.petAtTarget
    K.bwSoon = K.bwInPlay and not K.bwUp and K.bwCd > 0 and K.bwCd <= C.BW_WAIT and bwUsable and K.petAtTarget
    -- Kill Command (learn its full cooldown from the client: Catlike Reflexes)
    local kcName = M.HunName("kc")
    if kcName and M.HunKnows("kc") then
        local _, d = GetSpellCooldown(kcName)
        if d and d > M.GCD_MAX then bm.kcDur = d end
    end
    K.kcDur = bm.kcDur or C.KC_DEFAULT
    K.kcReady = K.petAtTarget and M.HunReady(S, "kc")
    K.kcWanted = K.kcReady and (not K.bwInPlay or K.bwUp or K.bwCd >= K.kcDur)
    -- Call of the Wild, autocast
    local P = PetBar(S, now)
    K.bar = P
    K.cotwUp = (M.HasAura({ M.HUN_ID.cotw })) and true or false
    K.cotwWanted = M.cfg.hunBmCotwMode == "bw" and P.cotwCd ~= nil and P.cotwCd <= M.HUN_LOOKAHEAD and not P.cotwAuto
        and not K.cotwUp and S.inCombat and K.petAtTarget and Worthy(S, C.COTW_MIN_TTD)
        and (K.bwUp or not K.bwInPlay or K.bwCd > C.COTW_MAX_WAIT)
    -- Rapid Fire and on-use trinkets (one button)
    local rfMode = M.cfg.hunBmRfMode
    local rfReady = S.inCombat and S.inRange and not S.rfUp and M.HunReady(S, "rf")
    if rfMode == "lust" then K.rfWanted = rfReady and S.lust
    elseif rfMode == "cd" then K.rfWanted = rfReady and (S.lust or Worthy(S, C.RF_MIN_TTD))
    else K.rfWanted = rfReady and (S.lust or (Worthy(S, C.RF_MIN_TTD) and (K.bwUp or not K.bwInPlay or K.bwCd > C.RF_MAX_WAIT))) end
    local trinketReady = M.hunRfButton and (M.hunRfButton.Trinkets()) or false
    K.trinketWanted = trinketReady and S.inCombat and S.inRange and (rfMode == "cd" or K.bwUp or not K.bwInPlay or K.bwCd > C.TRINKET_MAX_WAIT)
    -- shots
    K.serpentRemain = M.HunMyDebuff("serpent", now)
    K.glyph = GlyphSteady(now)
    K.arp = GetCombatRating and GetCombatRating(C.ARP_RATING) or 0
    K.viper = S.aspect == "viper"
end

-- The next shot on the GCD: key, note, prep.
local function GcdShot(S, now)
    local K, cfg = S.bm, M.cfg
    local function ready(k) return M.HunReady(S, k, "target") end
    if S.targetHpPct <= 20 and M.HunKnows("kill") and ready("kill") then
        return "kill", string.format(L("Ziel unter 20 %%: %s"), M.HunName("kill"))
    end
    if M.HunKnows("serpent") and K.serpentRemain <= C.SERPENT_REFRESH and (S.ttd == nil or S.ttd > C.SERPENT_MIN_TTD) and ready("serpent") then
        return "serpent", string.format(L("Biss fehlt: %s"), M.HunName("serpent"))
    end
    local expensive = not (cfg.hunBmViperSkip and K.viper)
    local multiOk = M.HunKnows("multi") and not S.moving and expensive and ready("multi")
    if cfg.hunBmAoe and multiOk then return "multi", string.format(L("AoE: %s"), M.HunName("multi")) end
    if M.HunKnows("aimed") then
        if expensive and ready("aimed") then return "aimed", M.HunName("aimed") end
    elseif multiOk then
        return "multi", M.HunName("multi")
    end
    local steadyKnown = M.HunKnows("steady")
    local arcaneRule = not steadyKnown or cfg.hunBmArcane == "always"
        or (cfg.hunBmArcane == "simc" and (not K.glyph or K.arp < (cfg.hunBmArpLimit or 800)))
    if M.HunKnows("arcane") and arcaneRule and (expensive or not steadyKnown) and ready("arcane") then
        return "arcane", M.HunName("arcane")
    end
    if S.moving then return nil, L("Laufen: nur Sofortschüsse") end
    if cfg.hunBmAoe and M.HunKnows("volley") and ready("volley") then return "volley", string.format(L("AoE: %s"), M.HunName("volley")) end
    if steadyKnown then
        local usable, noMana = M.HunUsable("steady")
        if not usable and noMana then return "steady", string.format(L("Mana fehlt: %s"), M.HunName("steady")), true end
        return "steady", string.format(L("Fueller: %s"), M.HunName("steady"))
    end
    return nil, nil
end

function spec.Reco(S, now)
    if not S.targetOK or not S.bm then return nil end
    local K = S.bm
    local side = {}
    local petNote = (M.cfg.hunBmPetHints and S.pet and not K.petAtTarget and S.inCombat) and L("Tier nicht am Ziel: Zorn wartet") or nil
    -- 1. Bestial Wrath (on the GCD); Kill Command and the other cooldowns follow it
    if K.bwReady or K.bwSoon then
        if K.kcReady then side[#side + 1] = { "kc", "prep" } end
        if M.cfg.hunBmCotwMode == "bw" and K.bar.cotwCd ~= nil and K.bar.cotwCd <= M.HUN_LOOKAHEAD then side[#side + 1] = { "bm_cotw", "prep" } end
        if K.bwSoon then return "bm_bw", false, string.format(L("Zorn gleich bereit (%.1fs)"), K.bwCd), true, side end
        return "bm_bw", true, L("Zorn: Tier am Ziel"), nil, side
    end
    local key, note, prep = GcdShot(S, now)
    -- 2. cooldowns off the GCD: the main key, the GCD shot glows next to it
    local off = (K.kcWanted and "kc") or (K.cotwWanted and "bm_cotw") or ((K.rfWanted or K.trinketWanted) and "rf") or nil
    if off then
        if K.cotwWanted and off ~= "bm_cotw" then side[#side + 1] = { "bm_cotw", "glow" } end
        if (K.rfWanted or K.trinketWanted) and off ~= "rf" then side[#side + 1] = { "rf", "glow" } end
        if key then side[#side + 1] = { key, prep and "prep" or "glow" } end
        local what = M.HunName(off == "kc" and "kc" or off == "bm_cotw" and "cotw" or "rf") or off
        local text
        if S.lust and off == "rf" then text = string.format(L("Kampfrausch: %s"), what)
        elseif K.bwUp then text = string.format(L("Zorn läuft: %s"), what)
        elseif K.bwInPlay then text = string.format(L("Zorn in %ds: %s"), K.bwCd, what)
        else text = what end
        return off, true, text, nil, side
    end
    if petNote then note = note and (petNote .. " | " .. note) or petNote end
    return key, false, note, prep, side
end

-- -----------------------------------------------------------------------------------------------
-- Buff entry (pet autocast), info / debug / status, options, slash
-- -----------------------------------------------------------------------------------------------
local function AutocastLines(S)
    local P = S.bm and S.bm.bar
    local t = {}
    if not P then return t end
    if #P.on > 0 then t[#t + 1] = string.format(L("Autocast an: %s"), table.concat(P.on, ", ")) end
    if #P.off > 0 then t[#t + 1] = string.format(L("Autocast aus: %s"), table.concat(P.off, ", ")) end
    return t
end

local function CheckAutocast()
    local S = M.hunState
    if not S or not S.bm or not S.pet then return false, 0, nil, true end
    local P = S.bm.bar
    if #P.on + #P.off > 0 then return true, 999, nil, false, true end
    return true, 999
end

function spec.BuffList()
    return {
        { key = "hun_bm_autocast", label = "Tier-Autocast", iconSpellId = M.HUN_ID.cotw, statusOnly = true,
          check = CheckAutocast, tooltip = M.Tip(function()
              local t = M.hunState and AutocastLines(M.hunState) or {}
              if #t == 0 then t[1] = L("Autocast passt") end
              t[#t + 1] = L("Grün: Autocast wie empfohlen, gelb: abweichend (Rechtsklick auf die Fähigkeit der Tierleiste)")
              return t
          end) },
    }
end

function spec.Info(S, reco, note)
    local K = S.bm
    if not K or not K.bwKnown then return nil end
    local bw = K.bwUp and "|cff33ff33!|r" or (K.bwCd <= 0 and L("bereit") or string.format("%ds", K.bwCd))
    return string.format(L("Zorn: %s"), bw) .. "  " .. (K.petAtTarget and L("Tier am Ziel") or L("Tier nicht am Ziel"))
end

function spec.Debug(S, reco, note)
    local K = S.bm
    if not K then return nil end
    return string.format("bw=%s/%.1f up=%s pet@=%s kc=%s/%s dur=%d cotw=%s/%s rf=%s tr=%s serp=%.1f glyph=%s arp=%d",
        tostring(K.bwReady), K.bwCd, tostring(K.bwUp), tostring(K.petAtTarget), tostring(K.kcReady), tostring(K.kcWanted), K.kcDur,
        tostring(K.bar.cotwCd), tostring(K.bar.cotwAuto), tostring(K.rfWanted), tostring(K.trinketWanted), K.serpentRemain,
        tostring(K.glyph), K.arp)
end

function spec.Status(S)
    local K = S.bm
    if not K then return {} end
    local t = {
        string.format(L("Zorn %s"), K.bwKnown and (K.bwCd <= 0 and L("bereit") or string.format("%ds", K.bwCd)) or "-"),
        string.format(L("Befehl zum Töten: Abklingzeit %ds (gelesen: %s)"), K.kcDur, bm.kcDur and L("ja") or L("nein")),
        string.format(L("%s: %s, Autocast %s"), SN(M.HUN_ID.cotw) or L("Ruf der Wildnis"), K.bar.cotwCd == nil and L("nicht auf der Tierleiste")
            or (K.bar.cotwCd <= 0 and L("bereit") or string.format("%ds", K.bar.cotwCd)), K.bar.cotwAuto and L("an") or L("aus")),
    }
    for _, l in ipairs(AutocastLines(S)) do t[#t + 1] = l end
    return t
end

local A = M.CLASS_OPTIONS.hunter_bm.args
A.hunBmCotwMode = { type = "select", order = 1, name = LF("Ruf der Wildnis"),
    desc = function() return string.format(L("%s: Zorn des Wildtiers bündeln (Elitist Jerks) oder dem Tier überlassen (SimC)."), SN(M.HUN_ID.cotw) or "?") end,
    values = function() return { bw = L("Mit Zorn (von Hand, Autocast aus)"), auto = L("Autocast des Tiers (SimC)"), off = L("Nicht anzeigen") } end }
A.hunBmRfMode = { type = "select", order = 2, name = LF("Schnellfeuer und Schmuck"),
    values = function() return { bw = L("Mit Zorn (höchstens 15 s warten)"), cd = L("Bei Bereitschaft"), lust = L("Nur unter Kampfrausch/Heldentum (SimC)") } end }
A.hunBmArcane = { type = "select", order = 3, name = LF("Arkaner Schuss"),
    desc = LF("SimC: außer mit Glyphe des zuverlässigen Schusses und hohem Rüstungsdurchschlag"),
    values = function() return { simc = "SimC", always = L("Immer"), never = L("Nie") } end }
A.hunBmArpLimit = { type = "range", order = 4, min = 0, max = 1500, step = 5, name = LF("Rüstungsdurchschlag-Wertung für den Verzicht auf Arkanen Schuss") }
A.hunBmViperSkip = { type = "toggle", order = 5, width = "full", name = LF("Im Aspekt der Viper teure Schüsse weglassen") }
A.hunBmAoe = { type = "toggle", order = 6, width = "full", name = LF("AoE: Mehrfachschuss zuerst, Salve als Füller") }
A.hunBmPetHints = { type = "toggle", order = 7, width = "full", name = LF("Tier-Hinweise (Autocast, nicht am Ziel)") }

local STATUS = { bm = true, tier = true, tierherrschaft = true, beast = true }
function spec.Slash(cmd, arg)
    if cmd == "aoe" then
        local v = M.OnOff(arg)
        if v ~= nil then M.cfg.hunBmAoe = v end
        print(string.format(L("ClassHelper: Tierherrschaft-AoE %s"), M.cfg.hunBmAoe and L("an") or L("aus")))
        return true
    elseif STATUS[cmd] then
        local S = M.HunState()
        spec.State(S, S.now)
        print(string.format(L("Tierherrschaft: %s bereit, %s"), SN(M.HUN_ID.bw) or "?", S.bm.bwCd <= 0 and L("ja") or L("nein")))
        for _, l in ipairs(spec.Status(S)) do print(l) end
        return true
    end
end

function spec.SlashHelp()
    print(L("/ch aoe an|aus - Tierherrschaft: AoE (Mehrfachschuss, Salve)"))
    print(L("/ch tier - Status Tierherrschaft (Zorn, Befehl zum Töten, Tier-Autocast)"))
end
