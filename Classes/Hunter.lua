-- ClassHelper: Hunter base module (WotLK 3.3.5a).
-- Mode by talent tree (1 Beast Mastery = "bm", 2 Marksmanship = "mm", 3 Survival = "sv"; setting
-- hunRotationMode auto|bm|mm|sv, switched only out of combat), the shared secure buttons, the buff bar
-- (aspect, pet, ammo, then the spec's entries, flask, food), the options skeleton, the slash commands
-- and the ONE event dispatcher of the class. Shared state and helpers (aspect, Hunter's Mark, pet, Auto
-- Shot clock, range, ammo, readiness) live in HunterCommon.lua (M.HunState); every spec has its own
-- file (HunterBM.lua, HunterMM.lua, HunterSV.lua) that only fills its table M.HunSpec.<key>.
--
-- Spec interface (each spec file sets M.HunSpec.bm / .mm / .sv = spec; every field but key is optional):
--   spec.key        "bm" | "mm" | "sv" (= the rota key, M.ROTA_SETS[key], M.POTION_BY_ROTA[key])
--   spec.buttons    { { key, label, spell ID, macro condition, bang }, ... } own secure buttons; keys MUST
--                   start with "<key>_" (e.g. "mm_chim"), created by H.CreateButtons with the macro
--                   "#showtooltip <name>\n/cast <cond> [!]<name>" (name = GetSpellInfo(id), highest rank)
--   spec.set        ordered list of the bar's button keys (shared keys of M.HUN_BUTTONS and own keys);
--                   nil = M.HUN_SET_HEAD + own buttons + M.HUN_SET_TAIL. Unknown keys are dropped.
--   spec.State(S, now)        adds own fields to the snapshot before Reco
--   spec.Reco(S, now)         -> key, urgent, note, prep, side   (key = a button key of the set or nil;
--                             side = { { key, "glow"|"urgent"|"prep" }, ... } painted next to it)
--   spec.OnEvent(event, ...)  every dispatched event while this spec is the active rota (raw 3.3.5 args)
--   spec.BuffList()           -> buff entries (keys "hun_<key>_..."), shown only while the spec is active
--   spec.Slash(cmd, arg, rawArg) -> handled; spec.SlashHelp() prints its lines
--   spec.Info(S, reco, note)  -> extra text for the info line; spec.Debug(S, reco, note) -> debug text
--   spec.Status(S)            -> extra lines for /ch jaeger and the options' status text
-- Options: entries go into M.CLASS_OPTIONS.hunter_<key>.args (the group exists, hidden while empty);
-- settings into M.DEFAULTS.profile.hun<Key>... (e.g. hunMmFoo). New events: M.HunAddEvent("EVENT")
-- at file load. Spell IDs/ranks of the spec: own table, or new keys in M.HUN_ID / M.HUN_RANKS.
--
-- Spell IDs: max ranks (db.rising-gods.de, research of 2026-11-18); lower ranks only tell whether a spell
-- is known. The rank lists marked below are from the Trinity spell_ranks table as remembered, not read
-- from a client yet. Names always come from GetSpellInfo(id) (client language).
local M = select(2, ...).M
if not M then return end
local L, E, LF = M.L, M.L_EN, M.LF
local SN = M.SN

local H = { ICON_SPELL = 75, BUFF_ICON_SPELL = 61847 } -- minimap icons: Auto Shot, Aspect of the Dragonhawk
H.EVENTS = { "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL", "UNIT_PET", "UNIT_HAPPINESS", "UI_ERROR_MESSAGE",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP" }
M.CLASS_MODULES.HUNTER = H
M.Hun = H
M.HunSpec = M.HunSpec or {}

-- -----------------------------------------------------------------------------------------------
-- Constants
-- -----------------------------------------------------------------------------------------------
M.HUN_SPECS = { "bm", "mm", "sv" }                    -- rota keys in talent tree order
M.HUN_TREE_ROTA = { "bm", "mm", "sv" }                -- talent tree with the most points -> rota
M.HUN_SPEC_NAMES = { bm = "Tierherrschaft", mm = "Treffsicherheit", sv = "Überleben" }
M.HUN_ID = {
    auto = 75,          -- Auto Shot
    steady = 49052,     -- Steady Shot rank 4 (2 s cast)
    mark = 53338,       -- Hunter's Mark rank 5 (debuff has the same ID)
    serpent = 49001,    -- Serpent Sting rank 12
    arcane = 49045,     -- Arcane Shot rank 11
    multi = 49048,      -- Multi-Shot rank 8 (0.5 s cast)
    aimed = 49050,      -- Aimed Shot rank 9 (talent)
    kill = 61006,       -- Kill Shot rank 3 (target <= 20 %)
    kc = 34026,         -- Kill Command
    volley = 58434,     -- Volley rank 6 (channel, ground target)
    etrap = 49067,      -- Explosive Trap rank 6
    rf = 3045,          -- Rapid Fire (also the buff)
    md = 34477,         -- Misdirection (redirect buff 35079)
    fd = 5384,          -- Feign Death
    raptor = 48996,     -- Raptor Strike rank 11 (melee; "too close" test)
    dragonhawk = 61847, -- Aspect of the Dragonhawk rank 2
    hawk = 27044,       -- Aspect of the Hawk rank 8
    viper = 34074,      -- Aspect of the Viper
    cheetah = 5118,     -- Aspect of the Cheetah
    pack = 13159,       -- Aspect of the Pack
    monkey = 13163,     -- Aspect of the Monkey
    beast = 13161,      -- Aspect of the Beast
    wild = 49071,       -- Aspect of the Wild rank 4
    trueshot = 19506,   -- Trueshot Aura (MM talent)
    callpet = 883,      -- Call Pet
    revive = 982,       -- Revive Pet
    mend = 48990,       -- Mend Pet rank 10
    feed = 6991,        -- Feed Pet
    dismiss = 2641,     -- Dismiss Pet
}
-- Every rank (highest first) of the shared spells whose rank changes with the level: "known" = any rank.
-- From memory of the Trinity spell_ranks table, not read from a client.
M.HUN_RANKS = {
    mark = { 53338, 14325, 14324, 14323, 1130 },
    steady = { 49052, 49051, 34120, 56641 },
    serpent = { 49001, 49000, 27016, 25295, 13555, 13554, 13553, 13552, 13551, 13550, 13549, 1978 },
    arcane = { 49045, 49044, 27019, 14287, 14286, 14285, 14284, 14283, 14282, 14281, 3044 },
    multi = { 49048, 49047, 27021, 25294, 14290, 14289, 14288, 2643 },
    aimed = { 49050, 49049, 27065, 20904, 20903, 20902, 20901, 20900, 19434 },
    kill = { 61006, 61005, 53351 },
    volley = { 58434, 58431, 27022, 14295, 14294, 1510 },
    etrap = { 49067, 49066, 27025, 14317, 14316, 13813 },
    raptor = { 48996, 48995, 27014, 14266, 14265, 14264, 14263, 14262, 14261, 14260, 2973 },
    dragonhawk = { 61847, 61846 },
    hawk = { 27044, 25296, 14322, 14321, 14320, 14319, 14318, 13165 },
    wild = { 49071, 27045, 20190, 20043 },
    mend = { 48990, 48989, 27046, 13544, 13543, 13542, 3662, 3661, 3111, 136 },
}
-- Aspects in the order they are looked for on the player (one is active at a time).
M.HUN_ASPECT_ORDER = { "dragonhawk", "hawk", "viper", "cheetah", "pack", "monkey", "beast", "wild" }

M.HUN_SET_HEAD = { "auto", "mark" }      -- default bar of a spec without its own set: head + own + tail
M.HUN_SET_TAIL = { "rf", "md", "fd" }
for _, k in ipairs(M.HUN_SPECS) do M.ROTA_SETS[k] = M.ROTA_SETS[k] or {} end -- filled by M.HunBuildSets (Init)

M.POTION_BY_ROTA.bm, M.POTION_BY_ROTA.mm, M.POTION_BY_ROTA.sv = "speed", "speed", "speed" -- SimC: Potion of Speed

-- Settings (profile)
local DEF = M.DEFAULTS.profile
DEF.hunRotationMode = "auto"  -- "auto" (talent tree), "bm", "mm", "sv"
DEF.hunViperStart = 10        -- Aspect of the Viper below this mana (%) ...
DEF.hunViperStop = 30         -- ... and back to Dragonhawk/Hawk from this mana (%) (wowsims 10/30, SimC 5/25)
DEF.hunAmmoLow = 300          -- ammo below this count: buff bar yellow

-- -----------------------------------------------------------------------------------------------
-- Texts (German keys, English in L_EN)
-- -----------------------------------------------------------------------------------------------
E["Jäger"] = "Hunter"
E["Tierherrschaft"] = "Beast Mastery"
E["Treffsicherheit"] = "Marksmanship"
E["Überleben"] = "Survival"
E["Jäger: %s"] = "Hunter: %s"
E["Jäger-Modus"] = "Hunter mode"
E["Jäger-Modus: %s"] = "Hunter mode: %s"
E["ClassHelper: Jäger-Modus = %s"] = "ClassHelper: Hunter mode = %s"
E["Automatisch (%s)"] = "Automatic (%s)"
E["Automatisch: der Talentbaum mit den meisten Punkten entscheidet (Tierherrschaft, Treffsicherheit, Überleben). Die Buttons wechseln nur außerhalb des Kampfes."] =
    "Automatic: the talent tree with the most points decides (Beast Mastery, Marksmanship, Survival). The buttons change only out of combat."
E["/ch rota auto|tier|treff|ueberleben - Jäger-Modus (auto = nach Talenten)"] = "/ch rota auto|bm|mm|sv - Hunter mode (auto = by talents)"
E["/ch jaeger - Jäger-Status (Aspekt, Tier, Automatischer Schuss, Munition)"] = "/ch hunter - Hunter status (aspect, pet, Auto Shot, ammo)"
E["Aspekt"] = "Aspect"
E["Tier"] = "Pet"
E["Munition"] = "Ammo"
E["kein Aspekt"] = "no aspect"
E["Aspekt: %s (gewünscht: %s)"] = "Aspect: %s (wanted: %s)"
E["Gewünscht: %s"] = "Wanted: %s"
E["Klick: gewünschter Aspekt, Shift-Klick: %s (bricht nie ab)"] = "Click: wanted aspect, Shift-click: %s (never cancels)"
E["%s im Kampf: Benommenheit droht"] = "%s in combat: risk of being dazed"
E["%s unter Mana (%%)"] = "%s below mana (%%)"
E["Zurück zum Schadensaspekt ab Mana (%)"] = "Back to the damage aspect from mana (%)"
E["Munition gelb unter"] = "Ammo yellow below"
E["Tier: %s, Leben %d%%, Zufriedenheit %s, Fokus %d"] = "Pet: %s, health %d%%, happiness %s, focus %d"
E["Tier: keins"] = "Pet: none"
E["Tier: tot"] = "Pet: dead"
E["Kein Tier - Klick ruft es"] = "No pet - click calls it"
E["Tier tot - Klick belebt es wieder"] = "Pet dead - click revives it"
E["Klick: tot = wiederbeleben, keins = rufen, sonst heilen"] = "Click: dead = revive, none = call, else mend"
E["Unglücklich: füttern (außerhalb des Kampfes)"] = "Unhappy: feed it (out of combat)"
E["glücklich"] = "happy"
E["zufrieden"] = "content"
E["unglücklich"] = "unhappy"
E["Munition: %d"] = "Ammo: %d"
E["Munition: ?"] = "Ammo: ?"
E["Keine Munition"] = "No ammo"
E["Munition knapp: %d"] = "Ammo low: %d"
E["Statusanzeige: rot leer, gelb knapp, grün genug"] = "Status only: red empty, yellow low, green enough"
E["Automatischer Schuss: %s, Tempo %.2f s, nächster in %s"] = "Auto Shot: %s, speed %.2f s, next in %s"
E["an"] = "on"
E["aus"] = "off"
E["Zu nah - Abstand nehmen"] = "Too close - move away"
E["Außer Reichweite"] = "Out of range"
E["Tier tot - wiederbeleben"] = "Pet dead - revive it"
E["Kein Tier - rufen"] = "No pet - call it"
E["Rota folgt"] = "Rotation follows"
E["Kein Ziel"] = "No target"
E["Klick: Buff wirken"] = "Click: cast buff"

-- -----------------------------------------------------------------------------------------------
-- Mode
-- -----------------------------------------------------------------------------------------------
function H.DesiredRota()
    local mode = M.cfg and M.cfg.hunRotationMode or "auto"
    if M.HUN_SPEC_NAMES[mode] then return mode end
    return M.HUN_TREE_ROTA[M.TalentTree(1)] or "bm"
end

function H.RotaName(rota)
    local n = M.HUN_SPEC_NAMES[rota]
    return n and L(n) or "-"
end

function M.HunModeText()
    local mode = M.cfg.hunRotationMode or "auto"
    if mode == "auto" then return string.format(L("Automatisch (%s)"), H.RotaName(H.DesiredRota())) end
    return H.RotaName(mode)
end

function M.HunSetMode(mode)
    M.cfg.hunRotationMode = mode
    if not M.ApplyRotaMode() then print(L("ClassHelper: Im Kampf - die Buttons wechseln nach dem Kampf.")) end
end

-- -----------------------------------------------------------------------------------------------
-- Events: ONE handler per event for the whole class. Order: shared state (M.HunCommonEvent in
-- HunterCommon.lua), the base handlers below, then the active spec's OnEvent. A spec never assigns
-- H.<EVENT> itself (a second assignment would silently replace this one).
-- -----------------------------------------------------------------------------------------------
local base = {}
local function Dispatch(event, ...)
    if M.HunCommonEvent then M.HunCommonEvent(event, ...) end
    if base[event] then base[event](...) end
    local spec = M.HunSpec[M.activeRota or ""]
    if spec and spec.OnEvent then spec.OnEvent(event, ...) end
end
M.HunDispatch = Dispatch

-- A dispatcher H.<event>; extra = also register it (events the core's EVENTS list doesn't have).
-- Spec files call M.HunAddEvent("EVENT") at load for an event that is neither here nor in the core.
local CORE_EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "COMBAT_LOG_EVENT_UNFILTERED", "PLAYER_DEAD",
    "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED",
    "PLAYER_TALENT_UPDATE", "UNIT_INVENTORY_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "CHARACTER_POINTS_CHANGED",
    "UNIT_AURA", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED" }
local isCore = {}
for _, e in ipairs(CORE_EVENTS) do isCore[e] = true end
function M.HunAddEvent(event)
    if not H[event] then H[event] = function(...) Dispatch(event, ...) end end
    if isCore[event] then return end
    for _, e in ipairs(H.EVENTS) do if e == event then return end end
    H.EVENTS[#H.EVENTS + 1] = event
end
for _, e in ipairs(CORE_EVENTS) do M.HunAddEvent(e) end
for _, e in ipairs({ unpack(H.EVENTS) }) do M.HunAddEvent(e) end

-- Talent change: the automatic flask follows the new tree at once (the core re-picks the mode).
function base.PLAYER_TALENT_UPDATE() M.autoFlaskCache = nil end
base.ACTIVE_TALENT_GROUP_CHANGED = base.PLAYER_TALENT_UPDATE
base.CHARACTER_POINTS_CHANGED = base.PLAYER_TALENT_UPDATE
function base.PLAYER_REGEN_ENABLED() if M.hunLayoutPending then H.LayoutBuffs(M.activeRota) end end

-- -----------------------------------------------------------------------------------------------
-- Buttons (secure, fixed macros; only the glow follows the recommendation)
-- -----------------------------------------------------------------------------------------------
-- Shared buttons, created for every spec: { key, label, M.HUN_ID key, macro condition, "!" = never toggles off }.
-- "rf" (Rapid Fire + on-use trinkets) and "pot" (the chosen potion) are built below.
M.HUN_BUTTONS = {
    { "auto", "Auto", "auto", "[@target,harm,nodead]", true },
    { "mark", "Mark", "mark", "[@target,harm,nodead]" },
    { "steady", "Steady", "steady", "[@target,harm,nodead]" },
    { "serpent", "Sting", "serpent", "[@target,harm,nodead]" },
    { "arcane", "Arcane", "arcane", "[@target,harm,nodead]" },
    { "multi", "Multi", "multi", "[@target,harm,nodead]" },
    { "aimed", "Aimed", "aimed", "[@target,harm,nodead]" },
    { "kill", "Kill", "kill", "[@target,harm,nodead]" },
    { "kc", "KC", "kc" },
    { "volley", "Volley", "volley" },
    { "etrap", "Trap", "etrap" },
    { "md", "MD", "md", "[@focus,help,nodead][@pet,exists,nodead]" },
    { "fd", "FD", "fd" },
    { "raptor", "Raptor", "raptor", "[@target,harm,nodead]" },
}
local SHARED_EXTRA = { rf = true, pot = true }

function M.HunMacro(id, cond, bang)
    local n = SN(id) or tostring(id)
    return "#showtooltip " .. n .. "\n/cast " .. (cond and (cond .. " ") or "") .. (bang and "!" or "") .. n
end

-- Rapid Fire with the on-use trinkets (off the GCD).
M.hunRfButton = M.CdTrinket(M.HUN_ID.rf)

-- Potion button: the chosen potion (/ch flask-like choice of the core, auto = M.POTION_BY_ROTA).
local function PotionItem() local key = M.ChosenPotion() or "speed"; return M.POTIONS[key].item end
function M.HunPotionMacro()
    local item = PotionItem()
    local btn = M.buttons.pot
    if btn then
        btn.itemId = item
        btn.icon:SetTexture(GetItemIcon and GetItemIcon(item) or "Interface\\Icons\\INV_Misc_QuestionMark")
    end
    return "#showtooltip\n/use " .. M.ItemName(item)
end

-- Every button key the bar may show: shared ones and the specs' own.
local function KnownKeys()
    local t = { rf = true, pot = true }
    for _, d in ipairs(M.HUN_BUTTONS) do t[d[1]] = true end
    for _, k in ipairs(M.HUN_SPECS) do
        local spec = M.HunSpec[k]
        for _, d in ipairs(spec and spec.buttons or {}) do t[d[1]] = true end
    end
    return t
end

-- M.ROTA_SETS.bm/mm/sv from the spec tables (in place, so references stay valid). Called in H.Init,
-- after every file is loaded and before the bar is built.
function M.HunBuildSets()
    local known = KnownKeys()
    for _, k in ipairs(M.HUN_SPECS) do
        local spec = M.HunSpec[k]
        local src = spec and spec.set
        if not src then
            src = {}
            for _, key in ipairs(M.HUN_SET_HEAD) do src[#src + 1] = key end
            for _, d in ipairs(spec and spec.buttons or {}) do src[#src + 1] = d[1] end
            for _, key in ipairs(M.HUN_SET_TAIL) do src[#src + 1] = key end
        end
        local set, seen = M.ROTA_SETS[k], {}
        wipe(set)
        for _, key in ipairs(src) do
            if known[key] and not seen[key] then set[#set + 1] = key; seen[key] = true end
        end
    end
end

function H.Init() M.HunBuildSets() end

function H.CreateButtons()
    for _, d in ipairs(M.HUN_BUTTONS) do
        local id = M.HUN_ID[d[3]]
        M.CreateSpellButton(M.KR, d[1], d[2], SN(id) or ("spell:" .. id), M.HunMacro(id, d[4], d[5]))
    end
    local rf = M.CreateSpellButton(M.KR, "rf", "RF", SN(M.HUN_ID.rf) or "spell:3045", M.hunRfButton.Macro())
    M.hunRfButton.Attach(rf)
    local pot = M.CreateSpellButton(M.KR, "pot", "Pot", "pot", "#showtooltip")
    pot.spellName = nil -- cooldown from the item (btn.itemId)
    pot.macroBuilder = M.HunPotionMacro
    M.SetMacro(pot, M.HunPotionMacro())
    -- the specs' own buttons (a key already taken is skipped; the smoke test checks the "<spec>_" prefix)
    for _, k in ipairs(M.HUN_SPECS) do
        local spec = M.HunSpec[k]
        for _, d in ipairs(spec and spec.buttons or {}) do
            if not M.buttons[d[1]] and not SHARED_EXTRA[d[1]] then
                M.CreateSpellButton(M.KR, d[1], d[2], SN(d[3]) or ("spell:" .. tostring(d[3])), M.HunMacro(d[3], d[4], d[5]))
            end
        end
    end
end

-- -----------------------------------------------------------------------------------------------
-- Buff bar: aspect, pet, ammo, the active spec's entries, flask, food
-- -----------------------------------------------------------------------------------------------
local Tip = M.Tip

-- Out of combat: point a secure macro buff button at a new macro text.
local function SyncMacro(btn, text)
    if not btn or InCombatLockdown() or btn.hunMacro == text then return end
    btn.hunMacro = text
    btn:SetAttribute("type", "macro")
    btn:SetAttribute("macrotext", text)
end

local function ManaPct()
    return (UnitPower("player", 0) or 0) / math.max(UnitPowerMax("player", 0) or 1, 1) * 100
end

-- Aspect entry macro: the wanted aspect, Shift = the other one (Viper <-> damage aspect).
function M.HunAspectMacro(want)
    local main = M.HunKnows("dragonhawk") and "dragonhawk" or "hawk"
    local viper = M.HunKnows("viper") and "viper" or nil
    want = want or main
    local other = (want == "viper") and main or viper
    local w = SN(M.HUN_ID[want]) or ""
    if other and other ~= want then return "/cast [mod:shift] !" .. (SN(M.HUN_ID[other]) or "") .. "; !" .. w end
    return "/cast !" .. w
end

local function CheckAspect(data, btn)
    local cur = M.HunAspect()
    local want = M.HunWantedAspect(ManaPct(), cur)
    SyncMacro(btn, M.HunAspectMacro(want))
    if not want then return false, 0, nil, true end -- no aspect learned yet: grey
    if not cur then return false, 0 end
    local name = SN(M.HUN_ID[cur])
    if UnitAffectingCombat("player") and (cur == "cheetah" or cur == "pack") then return false, 0, name end
    if cur == want then return true, 999, name end
    return true, 999, name, false, true -- another aspect: yellow
end

local HAPPY = { "unglücklich", "zufrieden", "glücklich" }
function M.HunHappyText(h) return h and HAPPY[h] and L(HAPPY[h]) or "?" end

function M.HunPetMacro(P)
    if P and P.dead and not P.exists then return "/cast " .. (SN(M.HUN_ID.revive) or "") end
    return "/cast [@pet,dead] " .. (SN(M.HUN_ID.revive) or "") .. "; [nopet] " .. (SN(M.HUN_ID.callpet) or "")
        .. "; [@pet] " .. (SN(M.HUN_ID.mend) or "")
end

local function CheckPet(data, btn)
    local P = M.HunPet()
    SyncMacro(btn, M.HunPetMacro(P))
    if not M.HunKnows("callpet") then return false, 0, nil, true end
    if P.dead or not P.exists then return false, 0, P.name end
    if P.happiness == 1 then return false, 0, P.name end
    if P.happiness == 2 or P.hpPct < M.HUN_PET_LOW_HP then return true, 999, P.name, false, true end
    return true, 999, P.name
end

local function CheckAmmo()
    local n = M.HunAmmo()
    if not n then return false, 0, nil, true end
    if n <= 0 then return false, 0 end
    if n < (M.cfg.hunAmmoLow or 0) then return true, 999, nil, false, true end
    return true, 999
end

function H.BuffList()
    local list = {
        { key = "hun_aspect", label = "Aspekt", macro = M.HunAspectMacro(), iconSpellId = M.HUN_ID.dragonhawk, required = true,
          check = CheckAspect, tooltip = Tip(function()
              local cur = M.HunAspect()
              local want = M.HunWantedAspect(ManaPct(), cur)
              local t = { string.format(L("Aspekt: %s (gewünscht: %s)"), cur and SN(M.HUN_ID[cur]) or L("kein Aspekt"),
                  want and SN(M.HUN_ID[want]) or "-") }
              if cur == "cheetah" or cur == "pack" then t[#t + 1] = string.format(L("%s im Kampf: Benommenheit droht"), SN(M.HUN_ID[cur]) or "?") end
              local other = want == "viper" and (M.HunKnows("dragonhawk") and "dragonhawk" or "hawk") or "viper"
              t[#t + 1] = string.format(L("Klick: gewünschter Aspekt, Shift-Klick: %s (bricht nie ab)"), SN(M.HUN_ID[other]) or "?")
              return t
          end) },
        { key = "hun_pet", label = "Tier", macro = M.HunPetMacro(), iconSpellId = M.HUN_ID.callpet, required = true,
          check = CheckPet, tooltip = Tip(function()
              local t = M.HunPetLines()
              t[#t + 1] = L("Klick: tot = wiederbeleben, keins = rufen, sonst heilen")
              return t
          end) },
        { key = "hun_ammo", label = "Munition", iconSpellId = M.HUN_ID.auto, required = true, statusOnly = true,
          check = CheckAmmo, tooltip = Tip(function()
              local n = M.HunAmmo()
              return { n and string.format(L("Munition: %d"), n) or L("Munition: ?"), L("Statusanzeige: rot leer, gelb knapp, grün genug") }
          end) },
    }
    for _, k in ipairs(M.HUN_SPECS) do
        local spec = M.HunSpec[k]
        if spec and spec.BuffList then
            for _, data in ipairs(spec.BuffList() or {}) do
                data.rotas = data.rotas or { [k] = true }
                list[#list + 1] = data
            end
        end
    end
    for _, data in ipairs(M.SHARED_BUFFS) do list[#list + 1] = data end -- flask, food
    return list
end

-- Show the entries of the mode in a row (out of combat: secure buttons); in combat it waits.
function H.LayoutBuffs(rota)
    if not M.buffBar then return end
    if InCombatLockdown() then M.hunLayoutPending = true; return end
    M.hunLayoutPending = nil
    M.LayoutBuffRow(rota)
end

-- -----------------------------------------------------------------------------------------------
-- Recommendation (every 0.1 s while the bar is shown)
-- -----------------------------------------------------------------------------------------------
-- Shared notes (no glow; the spec decides what to press): no ammo, too close, pet dead/missing, out of range.
function M.HunCommonNote(S)
    if S.ammoEmpty then return L("Keine Munition") end
    if S.targetOK and S.tooClose then return L("Zu nah - Abstand nehmen") end
    if S.petDead then return L("Tier tot - wiederbeleben") end
    if S.targetOK and not S.inRange then return L("Außer Reichweite") end
end

local function Colored(ok, warn, text)
    return (ok and "|cff33ff33" or (warn and "|cffffcc00" or "|cffff3333")) .. text .. "|r"
end

function M.HunInfoText(S, note, extra)
    local asp = S.aspect and SN(M.HUN_ID[S.aspect]) or L("kein Aspekt")
    local pet
    if S.petDead then pet = Colored(false, false, L("Tier: tot"))
    elseif not S.pet then pet = Colored(false, true, L("Tier: keins"))
    else pet = Colored(S.petHappy == 3, S.petHappy == 2, string.format("%s %d%%", L("Tier"), S.petHpPct or 0)) end
    local auto = "Auto " .. (S.autoOn and (S.autoNext and string.format("%.1f", S.autoNext) or "?") or L("aus"))
    local ammo = ""
    if S.ammoEmpty then ammo = "  " .. Colored(false, false, L("Keine Munition"))
    elseif S.ammoLow then ammo = "  " .. Colored(false, true, string.format(L("Munition knapp: %d"), S.ammo or 0)) end
    return string.format("%s  %s  %s  %s%s%s%s", H.RotaName(S.rota), Colored(S.aspectOK, S.aspect ~= nil and not S.aspectWarn, asp),
        pet, auto, ammo, extra and extra ~= "" and ("  " .. extra) or "", note and ("  " .. note) or "")
end

function M.HunDebugText(S, reco, note)
    return string.format("DBG reco=%s reason=%s | rota=%s mana=%d%% aspect=%s/%s mark=%s pet=%s/%s hp=%d hap=%s auto=%s next=%s spd=%s range=%s close=%s ammo=%s gcd=%.1f",
        tostring(reco), tostring(note), tostring(S.rota), S.manaPct or 0, tostring(S.aspect), tostring(S.aspectWanted), tostring(S.markUp),
        tostring(S.pet), tostring(S.petDead), S.petHpPct or 0, tostring(S.petHappy), tostring(S.autoOn),
        S.autoNext and string.format("%.2f", S.autoNext) or "-", S.autoSpeed and string.format("%.2f", S.autoSpeed) or "-",
        tostring(S.inRange), tostring(S.tooClose), tostring(S.ammo), S.gcd or 0)
end

function H.Update(now)
    local S = M.HunState(now)
    local spec = S.spec
    if spec and spec.State then spec.State(S, S.now) end
    local reco, urgent, note, prep, side
    if spec and spec.Reco then reco, urgent, note, prep, side = spec.Reco(S, S.now) end
    local common = M.HunCommonNote(S)
    if common and note then note = common .. " | " .. note elseif common then note = common end
    M.MarkRecommended(reco, urgent, prep)
    for _, e in ipairs(side or {}) do
        local b = M.buttons[e[1]]
        if b and e[1] ~= reco then M.ButtonSetState(b, e[2] or "glow", e[2] == "prep" and 0.80 or 1) end
    end
    if not reco then M.OneButtonIdle(S.targetOK and L("Rota folgt") or L("Kein Ziel")) end
    M.NoteRecommendation(reco, note)
    M.hunReco, M.hunNote, M.hunSide, M.hunState = reco, note, side, S
    M.KR.info:SetText(M.HunInfoText(S, note, spec and spec.Info and spec.Info(S, reco, note)))
    if M.KR.debugInfo then
        if M.cfg.debugMode then
            local extra = spec and spec.Debug and spec.Debug(S, reco, note)
            M.KR.debugInfo:SetText(M.HunDebugText(S, reco, note) .. (extra and (" | " .. extra) or ""))
        else
            M.KR.debugInfo:SetText("")
        end
    end
end

-- -----------------------------------------------------------------------------------------------
-- Status, options, slash commands
-- -----------------------------------------------------------------------------------------------
function M.HunStatusLines()
    local S = M.HunState()
    local t = {
        string.format(L("Jäger-Modus: %s"), M.HunModeText()),
        string.format(L("Aspekt: %s (gewünscht: %s)"), S.aspect and SN(M.HUN_ID[S.aspect]) or L("kein Aspekt"),
            S.aspectWanted and SN(M.HUN_ID[S.aspectWanted]) or "-"),
    }
    for _, l in ipairs(M.HunPetLines()) do t[#t + 1] = l end
    t[#t + 1] = string.format(L("Automatischer Schuss: %s, Tempo %.2f s, nächster in %s"), S.autoOn and L("an") or L("aus"),
        S.autoSpeed or 0, S.autoNext and string.format("%.1f s", S.autoNext) or "-")
    t[#t + 1] = S.ammo and string.format(L("Munition: %d"), S.ammo) or L("Munition: ?")
    local spec = S.spec
    if spec and spec.Status then
        if spec.State then spec.State(S, S.now) end
        for _, l in ipairs(spec.Status(S) or {}) do t[#t + 1] = l end
    end
    return t
end

local function hidden() return M.CLASS ~= "HUNTER" end
local function getter(info) return M.cfg[info[#info]] end
local function setter(info, v) M.cfg[info[#info]] = v end

M.CLASS_OPTIONS.hunter = { type = "group", name = LF("Jäger"), order = 2, hidden = hidden, get = getter, set = setter, args = {
    hunRotationMode = { type = "select", name = LF("Jäger-Modus"), order = 1,
        desc = LF("Automatisch: der Talentbaum mit den meisten Punkten entscheidet (Tierherrschaft, Treffsicherheit, Überleben). Die Buttons wechseln nur außerhalb des Kampfes."),
        values = function()
            return { auto = string.format(L("Automatisch (%s)"), H.RotaName(H.DesiredRota())), bm = L("Tierherrschaft"),
                mm = L("Treffsicherheit"), sv = L("Überleben") }
        end,
        set = function(_, v) M.HunSetMode(v) end },
    hunViperStart = { type = "range", order = 2, min = 1, max = 50, step = 1,
        name = function() return string.format(L("%s unter Mana (%%)"), SN(M.HUN_ID.viper) or "?") end },
    hunViperStop = { type = "range", order = 3, min = 5, max = 100, step = 1, name = LF("Zurück zum Schadensaspekt ab Mana (%)") },
    hunAmmoLow = { type = "range", order = 4, min = 0, max = 2000, step = 50, name = LF("Munition gelb unter") },
    status = { type = "description", order = 99, fontSize = "medium", name = function() return table.concat(M.HunStatusLines(), "\n") end },
} }

-- One group per spec; the spec files put their entries into .args (hidden while empty).
for i, k in ipairs(M.HUN_SPECS) do
    local g = { type = "group", order = 2 + i / 10, get = getter, set = setter, args = {},
        name = function() return string.format(L("Jäger: %s"), L(M.HUN_SPEC_NAMES[k])) end }
    g.hidden = function() return hidden() or next(g.args) == nil end
    M.CLASS_OPTIONS["hunter_" .. k] = g
end

-- Keys go through string.lower like the typed command (it may touch the bytes of umlauts, depending on
-- the C locale), so "jäger" / "überleben" match either way.
local function Lowered(t) local r = {}; for k, v in pairs(t) do r[string.lower(k)] = v end; return r end
local MODES = Lowered({ auto = "auto", bm = "bm", tier = "bm", tierherrschaft = "bm", beast = "bm", mm = "mm", treff = "mm",
    treffsicherheit = "mm", marks = "mm", marksmanship = "mm", sv = "sv", ueberleben = "sv", ["überleben"] = "sv", survival = "sv" })
local STATUS_CMDS = Lowered({ jaeger = true, ["jäger"] = true, hunter = true })

function H.Slash(cmd, arg)
    local a = string.lower(arg or "")
    if cmd == "rota" or cmd == "rotation" then
        local mode = MODES[a]
        if mode then M.HunSetMode(mode) end
        print(string.format(L("ClassHelper: Jäger-Modus = %s"), M.HunModeText()))
        if not mode then print(L("/ch rota auto|tier|treff|ueberleben - Jäger-Modus (auto = nach Talenten)")) end
        return true
    elseif STATUS_CMDS[cmd] then
        for _, l in ipairs(M.HunStatusLines()) do print(l) end
        return true
    end
    -- spec commands: the active spec first, then the others (bm, mm, sv)
    local active = M.HunSpec[M.activeRota or ""]
    if active and active.Slash and active.Slash(cmd, a, arg) then return true end
    for _, k in ipairs(M.HUN_SPECS) do
        local spec = M.HunSpec[k]
        if spec and spec ~= active and spec.Slash and spec.Slash(cmd, a, arg) then return true end
    end
end

function H.SlashHelp()
    print(L("/ch rota auto|tier|treff|ueberleben - Jäger-Modus (auto = nach Talenten)"))
    print(L("/ch jaeger - Jäger-Status (Aspekt, Tier, Automatischer Schuss, Munition)"))
    for _, k in ipairs(M.HUN_SPECS) do
        local spec = M.HunSpec[k]
        if spec and spec.SlashHelp then spec.SlashHelp() end
    end
end
