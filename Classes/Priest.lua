-- ClassHelper: Priest base module (WotLK 3.3.5a).
-- Mode (Shadow rotation bar or none), the secure button set, the buff bar (Shadowform, Inner Fire,
-- Fortitude, flask, food), the mode option and the slash commands for the mode. The recommendation
-- itself, the options of the rotation and the other slash commands live in PriestShadow.lua
-- (M.PriShadowReco); this file calls it every 0.1 s with a state snapshot.
-- Only the Shadow rotation exists. Discipline and Holy get no bar (flask and food stay in the buff bar).
--
-- Spell IDs: max ranks for the buttons' names, lower ranks only to tell whether a spell is known.
-- Rank IDs come from the Trinity DB (spell_ranks); the names always come from GetSpellInfo(id) (client
-- language), a /cast by name uses the highest known rank. Fade (25429 = rank 7) and the Shadow Weaving
-- debuff (15258) are from memory and not checked against a client yet.
local M = select(2, ...).M
if not M then return end
local L, E = M.L, M.L_EN
M.LF = M.LF or function(s) return function() return L(s) end end
local LF = M.LF

local P = { ICON_SPELL = 15407, BUFF_ICON_SPELL = 48161 } -- minimap icons: Mind Flay, Power Word: Fortitude
M.CLASS_MODULES.PRIEST = P
M.Pri = P

-- -----------------------------------------------------------------------------------------------
-- Constants
-- -----------------------------------------------------------------------------------------------
M.PRI_ID = {
    form = 15473,      -- Shadowform
    ifire = 48168,     -- Inner Fire rank 9
    fort = 48161,      -- Power Word: Fortitude rank 8
    pof = 48162,       -- Prayer of Fortitude rank 4
    ve = 15286,        -- Vampiric Embrace
    fiend = 34433,     -- Shadowfiend
    vt = 48160,        -- Vampiric Touch rank 5
    swp = 48125,       -- Shadow Word: Pain rank 12
    dp = 48300,        -- Devouring Plague rank 9
    mb = 48127,        -- Mind Blast rank 13
    swd = 48158,       -- Shadow Word: Death rank 4
    mf = 48156,        -- Mind Flay rank 9
    ms = 53023,        -- Mind Sear rank 2
    disp = 47585,      -- Dispersion
    pws = 48066,       -- Power Word: Shield rank 14
    fade = 25429,      -- Fade rank 7
    silence = 15487,   -- Silence (talent)
    hymn = 64901,      -- Hymn of Hope
    weakened = 6788,   -- Weakened Soul (debuff)
    weaving = 15258,   -- Shadow Weaving (debuff on the target, up to 5 stacks)
}
-- Every rank of the spells whose rank changes with the level (highest first): "known" = any rank known.
M.PRI_RANKS = {
    ifire = { 48168, 48040, 25431, 10952, 10951, 1006, 602, 7128, 588 },
    fort = { 48161, 25389, 10938, 10937, 2791, 1245, 1244, 1243 },
    pof = { 48162, 25392, 21564, 21562 },
    vt = { 48160, 48159, 34917, 34916, 34914 },
    swp = { 48125, 48124, 25368, 25367, 10894, 10893, 10892, 2767, 992, 970, 594, 589 },
    dp = { 48300, 48299, 25467, 19280, 19279, 19278, 19277, 19276, 2944 },
    mb = { 48127, 48126, 25375, 25372, 10947, 10946, 10945, 8106, 8105, 8104, 8103, 8102, 8092 },
    swd = { 48158, 48157, 32996, 32379 },
    mf = { 48156, 48155, 25387, 18807, 17314, 17313, 17312, 17311, 15407 },
    ms = { 53023, 48045 },
    pws = { 48066, 48065, 25218, 25217, 10901, 10900, 10899, 10898, 6066, 6065, 3747, 600, 592, 17 },
    fade = { 25429, 10942, 10941, 9592, 9579, 9578, 586 },
}
-- Shadow is the third tree in the talent frame
M.PRI_SHADOW_TREE = 3
-- Worn set pieces by item ID (item_template.itemset): T9 Velen's (847, Alliance) and Zabra's (848, Horde)
-- Regalia, T10 Crimson Acolyte Regalia (885, all versions). The 4-piece T10 bonus shortens Mind Flay.
M.PRI_T9_IDS, M.PRI_T10_IDS = {}, {}
for _, id in ipairs({ 47914, 47936, 47980, 47981, 47982, 47983, 47984, 47985, 47986, 47987, 48029, 48031, 48033, 48035, 48037, 48745, 48746, 48747, 48748, 48749,
    48057, 48058, 48059, 48060, 48061, 48062, 48063, 48064, 48065, 48066, 48067, 48068, 48069, 48070, 48071, 48750, 48751, 48752, 48753, 48754 }) do M.PRI_T9_IDS[id] = true end
for _, id in ipairs({ 50765, 50766, 50767, 50768, 50769, 51175, 51176, 51177, 51178, 51179, 51260, 51261, 51262, 51263, 51264, 51732, 51733, 51734, 51735, 51736 }) do M.PRI_T10_IDS[id] = true end
M.PRI_SET_SLOTS = { 1, 3, 5, 7, 10 } -- head, shoulders, chest, legs, hands

M.ROTA_SETS.shadow = { "form", "ifire", "fort", "ve", "fiend", "vt", "swp", "dp", "mb", "swd", "mf", "ms", "cd", "disp", "pws", "fade", "silence", "hymn" }

-- Settings (profile)
M.DEFAULTS.profile.priRotationMode = "auto"   -- "auto" (Shadow most points or Shadowform up) or "shadow"
M.POTION_BY_ROTA.shadow = "wildmagic"         -- SimC: Wild Magic potion before the pull

-- -----------------------------------------------------------------------------------------------
-- Texts (German keys, English in L_EN)
-- -----------------------------------------------------------------------------------------------
E["Priester"] = "Priest"
E["Schatten"] = "Shadow"
E["Schatten-Modus"] = "Shadow mode"
E["Schatten-Modus: %s   %s"] = "Shadow mode: %s   %s"
E["Automatisch: die Leiste erscheint, wenn Schatten der Talentbaum mit den meisten Punkten ist (oder die Schattengestalt aktiv ist). Fest: Schattenleiste immer. Die Buttons wechseln nur außerhalb des Kampfes."] =
    "Automatic: the bar appears when Shadow is the tree with the most points (or Shadowform is up). Fixed: Shadow bar always. The buttons change only out of combat."
E["Automatisch (%s)"] = "Automatic (%s)"
E["Schattenleiste"] = "Shadow bar"
E["Keine Leiste (kein Schatten)"] = "No bar (not Shadow)"
E["Gestalt"] = "Form"
E["Feuer"] = "Fire"
E["Seele"] = "Fort"
E["Gewünscht: %s"] = "Wanted: %s"
E["Allein: Machtwort: Seelenstärke auf dich, in der Gruppe: Gebet der Seelenstärke (braucht Reagenz)"] = "Alone: Power Word: Fortitude on yourself, in a group: Prayer of Fortitude (needs a reagent)"
E["Schattengestalt aktiv"] = "Shadowform active"
E["Keine Schattengestalt - Klick wirkt sie (bricht sie nie ab)"] = "No Shadowform - click casts it (never cancels it)"
E["Klick: Buff wirken"] = "Click: cast buff"
E["Rota folgt"] = "Rotation follows"
E["ClassHelper: Schatten-Modus = %s"] = "ClassHelper: Shadow mode = %s"
E["/ch rota auto|schatten - Schatten-Modus (auto = nach Talenten oder Schattengestalt)"] = "/ch rota auto|shadow - Shadow mode (auto = by talents or Shadowform)"
E["Mana"] = "Mana"
E["Stapel"] = "Stacks"
E["AN"] = "ON"
E["AUS"] = "OFF"

-- -----------------------------------------------------------------------------------------------
-- Helpers
-- -----------------------------------------------------------------------------------------------
local nameCache = {}
local function SN(id)
    local n = nameCache[id]
    if n == nil then n = GetSpellInfo(id) or false; nameCache[id] = n end
    return n or nil
end
M.PriSN = SN

-- Any rank known (a level 70 priest knows Mind Blast rank 11, not rank 13).
function M.PriKnows(key)
    for _, id in ipairs(M.PRI_RANKS[key] or { M.PRI_ID[key] }) do
        if M.KnowsSpell(id) then return true end
    end
    return false
end

-- Name of the highest rank's spell: the same for every rank.
local function Name(key) return SN(M.PRI_ID[key]) end

-- Cast time (s) of a spell from GetSpellInfo (7th value, milliseconds), 0 for instants / unknown.
function M.PriCastTime(key)
    local ms = select(7, GetSpellInfo(M.PRI_ID[key]))
    return (tonumber(ms) or 0) / 1000
end

-- Shadow has more points than both other trees (no talents: false).
function P.ShadowMain()
    local group = GetActiveTalentGroup and GetActiveTalentGroup(false, false) or nil
    local pts = {}
    for tab = 1, 3 do
        local _, _, points = GetTalentTabInfo(tab, false, false, group)
        pts[tab] = points or 0
    end
    local f = M.PRI_SHADOW_TREE
    for tab = 1, 3 do
        if tab ~= f and pts[tab] >= pts[f] then return false end
    end
    return pts[f] > 0
end

function P.InShadowform()
    local up = M.HasBuff("player", { SN(M.PRI_ID.form) }, { [M.PRI_ID.form] = true })
    return up and true or false
end

-- "shadow" (the bar) or "none" (hidden): auto = Shadow main tree or Shadowform up, shadow = always.
function P.DesiredRota()
    local mode = M.cfg and M.cfg.priRotationMode or "auto"
    if mode == "shadow" or P.ShadowMain() or P.InShadowform() then return "shadow" end
    return "none"
end

function P.RotaName(rota)
    if rota == "shadow" then return L("Schatten") end
    return "-"
end

function M.PriModeText()
    local mode = M.cfg.priRotationMode or "auto"
    if mode == "auto" then
        return string.format(L("Automatisch (%s)"), P.DesiredRota() == "shadow" and L("Schattenleiste") or L("Keine Leiste (kein Schatten)"))
    end
    return L("Schatten")
end

-- Talent change: the automatic flask follows the new tree at once (its cache holds 5 s otherwise).
function P.PLAYER_TALENT_UPDATE() M.autoFlaskCache = nil end
P.ACTIVE_TALENT_GROUP_CHANGED = P.PLAYER_TALENT_UPDATE

-- Shadowform gained or lost (only matters for the automatic mode without the Shadow tree on top).
local lastForm
function P.UNIT_AURA(unit)
    if unit ~= "player" then return end
    M.PriScanDirty()
    if (M.cfg.priRotationMode or "auto") == "auto" then
        local f = P.InShadowform()
        if f ~= lastForm then lastForm = f; M.ApplyRotaMode() end
    end
end

-- Worn set pieces (cache; UNIT_INVENTORY_CHANGED clears it): T9 and T10 Regalia.
local setCount
local function CountSets()
    if setCount then return setCount end
    local t9, t10 = 0, 0
    for _, slot in ipairs(M.PRI_SET_SLOTS) do
        local link = GetInventoryItemLink("player", slot)
        local id = link and tonumber(tostring(link):match("item:(%d+)"))
        if id and M.PRI_T9_IDS[id] then t9 = t9 + 1 end
        if id and M.PRI_T10_IDS[id] then t10 = t10 + 1 end
    end
    setCount = { t9 = t9, t10 = t10 }
    return setCount
end
function M.PriSets() return CountSets() end
function P.UNIT_INVENTORY_CHANGED(unit)
    if unit == nil or unit == "player" then setCount = nil end
end

-- -----------------------------------------------------------------------------------------------
-- Buttons (secure, fixed macros; only the glow follows the recommendation)
-- -----------------------------------------------------------------------------------------------
-- { key, label, spell key, macro condition, "!" = no restart of a running channel / no toggle off }.
M.PRI_BUTTONS = {
    { "form", "Form", "form", nil, true },
    { "ifire", "Fire", "ifire" },
    { "fort", "Fort", "fort" },
    { "ve", "VE", "ve" },
    { "fiend", "Fiend", "fiend", "[@target,harm,nodead]" },
    { "vt", "VT", "vt", "[@target,harm,nodead]" },
    { "swp", "SWP", "swp", "[@target,harm,nodead]" },
    { "dp", "DP", "dp", "[@target,harm,nodead]" },
    { "mb", "MB", "mb", "[@target,harm,nodead]" },
    { "swd", "SWD", "swd", "[@target,harm,nodead]" },
    { "mf", "MF", "mf", "[@target,harm,nodead]", true },
    { "ms", "Sear", "ms", "[@target,harm,nodead]", true },
    { "disp", "Disp", "disp" },
    { "pws", "PWS", "pws", "[@player]" },
    { "fade", "Fade", "fade" },
    { "silence", "Kick", "silence", "[mod:shift,@focus,harm,nodead][@target,harm,nodead]" },
    { "hymn", "Hymn", "hymn" },
}

function M.PriMacro(key, cond, bang)
    local n = Name(key) or tostring(key)
    return "#showtooltip " .. n .. "\n/cast " .. (cond and (cond .. " ") or "") .. (bang and "!" or "") .. n
end

-- Cooldown button: gloves (if the option is on), on-use trinkets and the chosen potion, all off the GCD.
-- The slots the current macro uses are remembered (rebuilt out of combat only), so a glow never asks
-- for a click whose macro doesn't use that item.
M.priCdSlots = {}
function M.PriCdMacro()
    local t = { "#showtooltip" }
    local slots = {}
    local list = {}
    if M.cfg and M.cfg.useGloves then list[#list + 1] = 10 end
    for _, slot in ipairs(M.TRINKET_SLOTS) do list[#list + 1] = slot end
    for _, slot in ipairs(list) do
        if M.OnUseTrinket(slot) then t[#t + 1] = "/use " .. slot; slots[#slots + 1] = slot end
    end
    for _, line in ipairs(M.PotionMacroLines()) do t[#t + 1] = line end
    M.priCdSlots = slots
    return table.concat(t, "\n")
end

-- On-use items of the macro: ready, shortest remaining cooldown (999 = none in the macro).
function M.PriCdItems()
    local ready, best = false, 999
    for _, slot in ipairs(M.priCdSlots) do
        if M.OnUseTrinket(slot) then
            local r, remain = M.ItemSlotReady(slot)
            ready = ready or r
            best = math.min(best, r and 0 or remain)
        end
    end
    return ready, best
end

local function PotionIcon()
    local key = M.ChosenPotion()
    local id = key and M.POTIONS[key].item
    return (id and GetItemIcon and GetItemIcon(id)) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function P.CreateButtons()
    for _, d in ipairs(M.PRI_BUTTONS) do
        M.CreateSpellButton(M.KR, d[1], d[2], Name(d[3]) or ("spell:" .. M.PRI_ID[d[3]]), M.PriMacro(d[3], d[4], d[5]))
    end
    -- cooldown button (trinkets, gloves, potion): no spell, so its clickability comes from the items
    local btn = M.CreateSpellButton(M.KR, "cd", "CD", "cd", M.PriCdMacro())
    btn.macroBuilder = M.PriCdMacro
    btn.cooldownRemaining = function() local _, remain = M.PriCdItems(); return remain end
    btn.icon:SetTexture(PotionIcon())
    M.SetMacro(btn, M.PriCdMacro())
end

-- -----------------------------------------------------------------------------------------------
-- Buff bar: Shadowform, Inner Fire, Fortitude, flask, food
-- -----------------------------------------------------------------------------------------------
local function Tip(lines)
    return function(self)
        for _, l in ipairs(lines(self)) do GameTooltip:AddLine(l, 0.7, 0.9, 1, true) end
    end
end

local buffKeys = {}
local function Keys(key)
    local k = buffKeys[key]
    if not k then
        k = { ids = {}, names = {} }
        local list = key == "fort" and { "fort", "pof" } or { key }
        for _, kk in ipairs(list) do
            for _, id in ipairs(M.PRI_RANKS[kk] or { M.PRI_ID[kk] }) do
                k.ids[id] = true
                local n = SN(id)
                if n then k.names[#k.names + 1] = n end
            end
        end
        buffKeys[key] = k
    end
    return k
end
local function CheckBuff(key)
    return function()
        local k = Keys(key)
        local up, remain, name = M.HasBuff("player", k.names, k.ids)
        return up, remain, name
    end
end
function M.PriHasBuff(key) return (CheckBuff(key)()) end

function P.BuffList()
    local macroFort = "/cast [@player,nogroup] " .. (Name("fort") or "") .. "; [@player] " .. (Name("pof") or "")
    local list = {
        { key = "pri_form", label = "Gestalt", macro = "/cast !" .. (Name("form") or ""), iconSpellId = M.PRI_ID.form, required = true,
          check = CheckBuff("form"), tooltip = Tip(function()
              return { Name("form") or "?", P.InShadowform() and L("Schattengestalt aktiv") or L("Keine Schattengestalt - Klick wirkt sie (bricht sie nie ab)") }
          end) },
        { key = "pri_ifire", label = "Feuer", cast = Name("ifire"), iconSpellId = M.PRI_ID.ifire, required = true,
          check = CheckBuff("ifire"), tooltip = Tip(function() return { Name("ifire") or "?", L("Klick: Buff wirken") } end) },
        { key = "pri_fort", label = "Seele", macro = macroFort, iconSpellId = M.PRI_ID.fort, required = true,
          check = CheckBuff("fort"), tooltip = Tip(function()
              return { (Name("fort") or "?") .. " / " .. (Name("pof") or "?"),
                  L("Allein: Machtwort: Seelenstärke auf dich, in der Gruppe: Gebet der Seelenstärke (braucht Reagenz)"), L("Klick: Buff wirken") }
          end) },
    }
    for _, data in ipairs(M.SHARED_BUFFS) do list[#list + 1] = data end -- flask, food
    return list
end

-- -----------------------------------------------------------------------------------------------
-- Recommendation (every 0.1 s while the bar is shown)
-- -----------------------------------------------------------------------------------------------
function P.Update(now)
    local S = M.PriState(now)
    local reco, urgent, note, prep
    if S.rota == "shadow" and M.PriShadowReco then reco, urgent, note, prep = M.PriShadowReco(S) end
    M.MarkRecommended(reco, urgent, prep)
    if not reco then M.OneButtonIdle(L("Rota folgt")) end
    M.NoteRecommendation(reco, note)
    M.priReco, M.priNote = reco, note
    M.KR.info:SetText(M.PriInfoText(S, note))
    if M.KR.debugInfo then
        if M.cfg.debugMode then
            M.KR.debugInfo:SetText(string.format("DBG reco=%s reason=%s | rota=%s mana=%d%% weave=%d vt=%.1f swp=%.1f dp=%.1f aoe=%s mb=%s",
                tostring(reco), tostring(note), tostring(S.rota), S.manaPct or 0, S.weaving or 0, S.vtRemain or 0, S.swpRemain or 0, S.dpRemain or 0,
                tostring(S.aoe), tostring(S.mbUse)))
        else
            M.KR.debugInfo:SetText("")
        end
    end
end

-- -----------------------------------------------------------------------------------------------
-- Options and slash commands (the rotation's own are in PriestShadow.lua)
-- -----------------------------------------------------------------------------------------------
function M.PriSetMode(mode)
    M.cfg.priRotationMode = mode
    if not M.ApplyRotaMode() then print(L("ClassHelper: Im Kampf - die Buttons wechseln nach dem Kampf.")) end
end

function M.PriStatusLines()
    return {
        string.format(L("Schatten-Modus: %s   %s"), M.PriModeText(), P.InShadowform() and L("Schattengestalt aktiv") or L("Keine Schattengestalt - Klick wirkt sie (bricht sie nie ab)")),
    }
end

M.CLASS_OPTIONS.priest = { type = "group", name = LF("Priester"), order = 2, hidden = function() return M.CLASS ~= "PRIEST" end,
    get = function(info) return M.cfg[info[#info]] end, set = function(info, v) M.cfg[info[#info]] = v end, args = {
    priRotationMode = { type = "select", name = LF("Schatten-Modus"), order = 1,
        desc = LF("Automatisch: die Leiste erscheint, wenn Schatten der Talentbaum mit den meisten Punkten ist (oder die Schattengestalt aktiv ist). Fest: Schattenleiste immer. Die Buttons wechseln nur außerhalb des Kampfes."),
        values = function()
            return { auto = string.format(L("Automatisch (%s)"), P.DesiredRota() == "shadow" and L("Schattenleiste") or L("Keine Leiste (kein Schatten)")),
                shadow = L("Schattenleiste") }
        end,
        set = function(_, v) M.PriSetMode(v) end },
    status = { type = "description", order = 99, fontSize = "medium", name = function() return table.concat(M.PriStatusLines(), "\n") end },
} }

function P.Slash(cmd, arg)
    local a = string.lower(arg or "")
    if cmd == "rota" or cmd == "rotation" then
        local mode = ({ auto = "auto", shadow = "shadow", schatten = "shadow" })[a]
        if mode then M.PriSetMode(mode) end
        print(string.format(L("ClassHelper: Schatten-Modus = %s"), M.PriModeText()))
        if not mode then print(L("/ch rota auto|schatten - Schatten-Modus (auto = nach Talenten oder Schattengestalt)")) end
        return true
    elseif M.PriShadowSlash then
        return M.PriShadowSlash(cmd, a)
    end
end

function P.SlashHelp()
    print(L("/ch rota auto|schatten - Schatten-Modus (auto = nach Talenten oder Schattengestalt)"))
    if M.PriShadowSlashHelp then M.PriShadowSlashHelp() end
end
