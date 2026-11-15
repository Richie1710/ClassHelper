-- ClassHelper: Druid base module (WotLK 3.3.5a).
-- Mode dispatcher (bear | owl | none), the secure button sets, the buff bar (Mark / Gift of the Wild,
-- form, flask, food), the options and the slash commands. The recommendations live in DruidBear.lua
-- (M.DruBearReco) and DruidMoonkin.lua (M.DruOwlReco); this file calls the one of the active mode every
-- 0.1 s with a state snapshot. Shared helpers and the event dispatcher are in DruidCommon.lua.
-- Rotations: bear (Feral Combat, tank) and owl (Balance, Moonkin Form). Cat and Restoration get no bar.
--
-- Spell IDs: max ranks for the buttons' names, lower ranks only to tell whether a spell is known.
-- The names always come from GetSpellInfo(id) (client language), a /cast by name uses the highest
-- known rank. All IDs below were read from a level 80 druid in the 3.3.5 client (2026-11-15).
local M = select(2, ...).M
if not M then return end
local L, E = M.L, M.L_EN
M.LF = M.LF or function(s) return function() return L(s) end end
local LF = M.LF

local D = { ICON_SPELL = 9634, BUFF_ICON_SPELL = 48469, EVENTS = { "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS" } }
M.CLASS_MODULES.DRUID = D
M.Dru = D

-- -----------------------------------------------------------------------------------------------
-- Constants
-- -----------------------------------------------------------------------------------------------
M.DRU_ID = {
    dire = 9634,        -- Dire Bear Form
    bear = 5487,        -- Bear Form
    mangle = 48564,     -- Mangle (Bear) rank 5
    lacerate = 48568,   -- Lacerate rank 3
    maul = 48480,       -- Maul rank 10
    swipe = 48562,      -- Swipe (Bear) rank 8
    ff = 16857,         -- Faerie Fire (Feral), single rank
    growl = 6795,
    croar = 5209,       -- Challenging Roar
    berserk = 50334,
    bark = 22812,       -- Barkskin
    sinst = 61336,      -- Survival Instincts
    frenz = 22842,      -- Frenzied Regeneration
    enrage = 5229,
    bash = 8983,        -- Bash rank 3
    motw = 48469,       -- Mark of the Wild rank 9
    gotw = 48470,       -- Gift of the Wild rank 4
    -- Balance (owl), read from the same level 80 druid (Balance 58/0/13)
    moonkin = 24858,    -- Moonkin Form (talent)
    wrath = 48461,      -- Wrath rank 12
    starfire = 48465,   -- Starfire rank 10
    moonfire = 48463,   -- Moonfire rank 14
    isw = 48468,        -- Insect Swarm rank 7
    starfall = 53201,   -- Starfall rank 4
    fon = 33831,        -- Force of Nature (ground target)
    typhoon = 61384,    -- Typhoon rank 5
    hurr = 48467,       -- Hurricane rank 5 (channel on the ground)
    inn = 29166,        -- Innervate
    ffb = 770,          -- Faerie Fire, the caster version (the client has only this rank; 26993 / 9907 / 9749 / 778 don't exist)
    solar = 48517,      -- buff "Eclipse (Solar)": a proc, never "known"
    lunar = 48518,      -- buff "Eclipse (Lunar)"
}
-- Every rank of the spells whose rank changes with the level (highest first): "known" = any rank known.
M.DRU_RANKS = {
    mangle = { 48564, 33987, 33986, 33878 },
    lacerate = { 48568, 48567, 33745 },
    maul = { 48480, 48479, 26996, 9881, 9880, 9745, 6809, 6808, 6807 },
    swipe = { 48562, 48561, 26997, 9908, 779 },
    bash = { 8983, 6798, 5211 },
    motw = { 48469, 26990, 9885, 8907, 5234, 6756, 5232, 1126 },
    gotw = { 48470, 26991, 21850, 21849 },
    wrath = { 48461, 48459, 26985, 26984, 9912, 8905, 6780, 5180, 5179, 5178, 5177, 5176 },
    starfire = { 48465, 48464, 26986, 25298, 9876, 9875, 8951, 8950, 8949, 2912 },
    moonfire = { 48463, 48462, 26988, 26987, 9835, 9834, 9833, 8929, 8928, 8927, 8926, 8925, 8924, 8921 },
    isw = { 48468, 27013, 24977, 24976, 24975, 24974, 5570 },
    starfall = { 53201, 53200, 53199, 48505 },
    typhoon = { 61384, 53226, 53225, 53223, 50516 },
    hurr = { 48467, 27012, 17402, 17401, 16914 },
}
M.DRU_FEATURE_TREE = 2 -- Feral Combat is the second tree in the talent frame
M.DRU_BALANCE_TREE = 1 -- Balance is the first

-- Button set of the bear bar (keys of M.buttons, in bar order): taunts and defensives first, then
-- the rotation. Without bear form (or with another spec) the set is empty and the bar stays hidden.
M.ROTA_SETS.bear = { "croar", "growl", "sinst", "bark", "frenz", "enrage", "ff", "mangle", "lacerate", "berserk", "maul", "swipe", "bash" }

-- Settings (profile)
-- "auto" (Feral Combat most points + bear form, or Balance most points + Moonkin Form), "bear" (bear form is
-- enough) or "owl" (Moonkin Form is enough)
M.DEFAULTS.profile.druRotationMode = "auto"

-- -----------------------------------------------------------------------------------------------
-- Texts (German keys, English in L_EN)
-- -----------------------------------------------------------------------------------------------
E["Bär"] = "Bear"
E["Druide"] = "Druid"
E["Eule"] = "Owl"
E["Modus"] = "Mode"
E["Modus: %s   %s"] = "Mode: %s   %s"
E["Automatisch: Bärenleiste in Bärengestalt, wenn Wilder Kampf der Talentbaum mit den meisten Punkten ist; Eulenleiste in Moonkingestalt, wenn Gleichgewicht der Baum mit den meisten Punkten ist. Fest: Bärenleiste in jeder Bärengestalt bzw. Eulenleiste in jeder Moonkingestalt. Die Buttons wechseln nur außerhalb des Kampfes."] =
    "Automatic: bear bar in bear form when Feral Combat is the tree with the most points; owl bar in Moonkin Form when Balance is the tree with the most points. Fixed: bear bar in every bear form, or owl bar in every Moonkin Form. The buttons change only out of combat."
E["Automatisch (%s)"] = "Automatic (%s)"
E["Bärenleiste in Bärengestalt"] = "Bear bar in bear form"
E["Eulenleiste in Moonkingestalt"] = "Owl bar in Moonkin Form"
E["Keine Leiste (nicht in Bären- oder Moonkingestalt)"] = "No bar (not in bear or Moonkin Form)"
E["Moonkingestalt aktiv"] = "Moonkin Form active"
E["Nicht in Moonkingestalt - Klick wechselt (bricht sie nie ab)"] = "Not in Moonkin Form - click shifts (never cancels it)"
E["Mal"] = "Mark"
E["Gestalt"] = "Form"
E["Mal der Wildnis"] = "Mark of the Wild"
E["Gabe der Wildnis"] = "Gift of the Wild"
E["Gewünscht: %s"] = "Wanted: %s"
E["Allein: Mal der Wildnis auf dich, in der Gruppe: Gabe der Wildnis (braucht Reagenz)"] = "Alone: Mark of the Wild on yourself, in a group: Gift of the Wild (needs a reagent)"
E["Bärengestalt aktiv"] = "Bear form active"
E["Nicht in Bärengestalt - Klick wechselt (bricht sie nie ab)"] = "Not in bear form - click shifts (never cancels it)"
E["Klick: Buff wirken"] = "Click: cast buff"
E["Statusanzeige: rot fehlt, grün aktiv"] = "Status display: red missing, green active"
E["keine"] = "none"
E["Rota folgt"] = "Rotation follows"
E["Kein Ziel"] = "No target"
E["ClassHelper: Modus = %s"] = "ClassHelper: Mode = %s"
E["/ch rota auto|baer|eule - Modus (auto = Talentbaum und Gestalt: Wilder Kampf + Bär, Gleichgewicht + Moonkin)"] = "/ch rota auto|bear|owl - mode (auto = talent tree and form: Feral Combat + bear, Balance + Moonkin)"
E["Wut"] = "Rage"
E["Stapel"] = "Stacks"

-- -----------------------------------------------------------------------------------------------
-- Helpers
-- -----------------------------------------------------------------------------------------------
local nameCache = {}
local function SN(id)
    local n = nameCache[id]
    if n == nil then n = GetSpellInfo(id) or false; nameCache[id] = n end
    return n or nil
end
M.DruSN = SN

-- Any rank known (a level 70 druid knows Mangle rank 3, not rank 5).
function M.DruKnows(key)
    for _, id in ipairs(M.DRU_RANKS[key] or { M.DRU_ID[key] }) do
        if M.KnowsSpell(id) then return true end
    end
    return false
end

-- Name of the spell with the highest rank known: the name is the same for every rank, so it is the max-rank ID's.
local function Name(key) return SN(M.DRU_ID[key]) end

-- Bear Form or Dire Bear Form active (compared by spell name from the ID, any language).
function D.InBear()
    local form = GetShapeshiftForm and GetShapeshiftForm() or 0
    if form == 0 then return false end
    local _, name = GetShapeshiftFormInfo(form)
    if not name then return false end
    return name == SN(M.DRU_ID.dire) or name == SN(M.DRU_ID.bear)
end

-- Moonkin Form active (compared by spell name from the ID, any language).
function D.InMoonkin()
    local form = GetShapeshiftForm and GetShapeshiftForm() or 0
    if form == 0 then return false end
    local _, name = GetShapeshiftFormInfo(form)
    return name ~= nil and name == SN(M.DRU_ID.moonkin)
end

-- The tree has more points than both other trees (no talents: false).
function D.TreeMain(tree)
    local group = GetActiveTalentGroup and GetActiveTalentGroup(false, false) or nil
    local pts = {}
    for tab = 1, 3 do
        local _, _, points = GetTalentTabInfo(tab, false, false, group)
        pts[tab] = points or 0
    end
    for tab = 1, 3 do
        if tab ~= tree and pts[tab] >= pts[tree] then return false end
    end
    return pts[tree] > 0
end
function D.FeralMain() return D.TreeMain(M.DRU_FEATURE_TREE) end
function D.BalanceMain() return D.TreeMain(M.DRU_BALANCE_TREE) end

-- "bear" / "owl" (the bars) or "none" (hidden). auto = Feral Combat main tree and bear form, or Balance
-- main tree and Moonkin Form; bear / owl = that form is enough. Cat, Tree of Life, travel forms: none.
function D.DesiredRota()
    local mode = M.cfg and M.cfg.druRotationMode or "auto"
    if D.InBear() then
        if mode == "bear" or (mode == "auto" and D.FeralMain()) then return "bear" end
    elseif D.InMoonkin() then
        if mode == "owl" or (mode == "auto" and D.BalanceMain()) then return "owl" end
    end
    return "none"
end

function D.RotaName(rota)
    if rota == "bear" then return L("Bär") elseif rota == "owl" then return L("Eule") end
    return "-"
end

function M.DruModeText()
    local mode = M.cfg.druRotationMode or "auto"
    if mode == "auto" then
        local want = D.DesiredRota()
        return string.format(L("Automatisch (%s)"), want == "bear" and L("Bärenleiste in Bärengestalt")
            or (want == "owl" and L("Eulenleiste in Moonkingestalt") or L("Keine Leiste (nicht in Bären- oder Moonkingestalt)")))
    end
    return mode == "owl" and L("Eule") or L("Bär")
end

-- A shapeshift changes the wanted mode: the bar follows (out of combat; in combat the switch is applied
-- after the fight by KR:PLAYER_REGEN_ENABLED, so a form change in combat shows the bar only afterwards).
function D.UPDATE_SHAPESHIFT_FORM() M.autoFlaskCache = nil; M.ApplyRotaMode(); D.LayoutBuffs(M.activeRota) end
D.UPDATE_SHAPESHIFT_FORMS = D.UPDATE_SHAPESHIFT_FORM

-- Talent change: the automatic flask follows the new tree at once (its cache holds 5 s otherwise), the
-- talent lookup is read again and the form entry of the buff bar follows the main tree.
function D.PLAYER_TALENT_UPDATE() M.autoFlaskCache = nil; M.DruTalentsChanged(); D.LayoutBuffs(M.activeRota) end
D.ACTIVE_TALENT_GROUP_CHANGED = D.PLAYER_TALENT_UPDATE

-- -----------------------------------------------------------------------------------------------
-- Buttons (secure, fixed macros; only the glow follows the recommendation)
-- -----------------------------------------------------------------------------------------------
-- { key, label, spell key, macro condition }. Spells are cast by name: the highest known rank.
M.DRU_BUTTONS = {
    { "croar", "CRoar", "croar" },
    { "growl", "Growl", "growl", "[@target,harm,nodead]" },
    { "sinst", "SI", "sinst" },
    { "bark", "Bark", "bark" },
    { "frenz", "FR", "frenz" },
    { "enrage", "Enrage", "enrage" },
    { "ff", "FF", "ff", "[@target,harm,nodead]" },
    { "mangle", "Mangle", "mangle" },
    { "lacerate", "Lac", "lacerate" },
    { "berserk", "Bers", "berserk" },
    { "maul", "Maul", "maul" },
    { "swipe", "Swipe", "swipe" },
    { "bash", "Bash", "bash", "[@target,harm,nodead]" },
}

function M.DruMacro(key, cond)
    local n = Name(key) or tostring(key)
    return "#showtooltip " .. n .. "\n/cast " .. (cond and (cond .. " ") or "") .. n
end

function D.CreateButtons()
    for _, set in ipairs({ M.DRU_BUTTONS, M.DRU_OWL_BUTTONS or {} }) do
        for _, d in ipairs(set) do
            M.CreateSpellButton(M.KR, d[1], d[2], Name(d[3]) or ("spell:" .. M.DRU_ID[d[3]]), M.DruMacro(d[3], d[4]))
        end
    end
end

-- -----------------------------------------------------------------------------------------------
-- Buff bar: Mark / Gift of the Wild, form, flask, food
-- -----------------------------------------------------------------------------------------------
local function Tip(lines)
    return function(self)
        for _, l in ipairs(lines(self)) do GameTooltip:AddLine(l, 0.7, 0.9, 1, true) end
    end
end

local motwIds, motwNames
local function MotwKeys()
    if not motwIds then
        motwIds, motwNames = {}, {}
        for _, key in ipairs({ "motw", "gotw" }) do
            for _, id in ipairs(M.DRU_RANKS[key]) do
                motwIds[id] = true
                local n = SN(id)
                if n then motwNames[#motwNames + 1] = n end
            end
        end
    end
    return motwIds, motwNames
end

local function CheckMotw()
    local ids, names = MotwKeys()
    local up, remain, name = M.HasBuff("player", names, ids)
    return up, remain, name
end

local function CheckForm()
    return D.InBear(), 999
end

local function CheckMoonkin()
    return D.InMoonkin(), 999
end

-- Which of the two form entries the buff bar shows: the one of the active mode; without a bar (cat, no
-- form) the one of the main tree (Balance: Moonkin, otherwise bear), a fixed mode decides for itself.
function D.WantOwlEntry(rota)
    if rota == "owl" then return true elseif rota == "bear" then return false end
    local mode = M.cfg and M.cfg.druRotationMode or "auto"
    if mode == "owl" then return true elseif mode == "bear" then return false end
    return D.BalanceMain()
end

function D.BuffList()
    local macroMotw = "/cast [@player,nogroup] " .. (Name("motw") or "") .. "; [@player] " .. (Name("gotw") or "")
    local bearId = M.KnowsSpell(M.DRU_ID.dire) and M.DRU_ID.dire or M.DRU_ID.bear
    local list = {
        { key = "dru_motw", label = "Mal", macro = macroMotw, iconSpellId = M.DRU_ID.motw, required = true,
          check = CheckMotw, tooltip = Tip(function()
              return { (Name("motw") or "?") .. " / " .. (Name("gotw") or "?"),
                  L("Allein: Mal der Wildnis auf dich, in der Gruppe: Gabe der Wildnis (braucht Reagenz)"), L("Klick: Buff wirken") }
          end) },
        -- "!" never cancels the form: a click in bear form does nothing
        { key = "dru_form", label = "Gestalt", macro = "/cast !" .. (SN(bearId) or ""), iconSpellId = bearId, required = true,
          check = CheckForm, tooltip = Tip(function()
              return { SN(bearId) or "?", D.InBear() and L("Bärengestalt aktiv") or L("Nicht in Bärengestalt - Klick wechselt (bricht sie nie ab)") }
          end) },
        { key = "dru_form_owl", label = "Gestalt", macro = "/cast !" .. (SN(M.DRU_ID.moonkin) or ""), iconSpellId = M.DRU_ID.moonkin, required = true,
          check = CheckMoonkin, tooltip = Tip(function()
              return { SN(M.DRU_ID.moonkin) or "?", D.InMoonkin() and L("Moonkingestalt aktiv") or L("Nicht in Moonkingestalt - Klick wechselt (bricht sie nie ab)") }
          end) },
    }
    for _, data in ipairs(M.SHARED_BUFFS) do list[#list + 1] = data end -- flask, food
    return list
end

-- Shows the form entry of the active mode (bear or Moonkin) and closes the gap. Secure buttons: out of
-- combat only, otherwise redone by D.PLAYER_REGEN_ENABLED (DruidCommon.lua).
function D.LayoutBuffs(rota)
    if not M.buffBar or not M.buffButtons or not M.buffList then return end
    if InCombatLockdown() then M.druLayoutPending = true; return end
    M.druLayoutPending = nil
    local owl = D.WantOwlEntry(rota)
    local x = 8
    for _, data in ipairs(M.buffList) do
        local btn = M.buffButtons[data.key]
        if btn then
            local show = true
            if data.key == "dru_form" then show = not owl elseif data.key == "dru_form_owl" then show = owl end
            if show then
                btn:ClearAllPoints(); btn:SetPoint("TOPLEFT", M.buffBar, "TOPLEFT", x, -8); btn:Show()
                x = x + 43
            else
                btn:Hide()
            end
        end
    end
    M.buffBar:SetWidth(x + 8)
end

-- -----------------------------------------------------------------------------------------------
-- Recommendation (every 0.1 s while the bar is shown)
-- -----------------------------------------------------------------------------------------------
function D.Update(now)
    local S = (M.activeRota == "owl" and M.DruOwlState) and M.DruOwlState(now) or M.DruState(now)
    local reco, urgent, note, prep
    local debugText
    if S.rota == "owl" then
        -- a form change in combat leaves the owl bar up until the fight ends: no advice outside Moonkin Form
        if S.inOwl and M.DruOwlReco then reco, urgent, note, prep = M.DruOwlReco(S)
        elseif not S.inOwl then note = L("Nicht in Moonkingestalt - Klick wechselt (bricht sie nie ab)") end
        M.KR.info:SetText(M.DruOwlInfoText(S, note))
        debugText = M.DruOwlDebugText and M.DruOwlDebugText(S, reco, note)
    else
        if S.rota == "bear" and S.inBear and M.DruBearReco then reco, urgent, note, prep = M.DruBearReco(S) end
        M.KR.info:SetText(M.DruInfoText(S, note))
        debugText = string.format("DBG reco=%s reason=%s | rota=%s bear=%s rage=%d lac=%d/%.1f aoe=%s",
            tostring(reco), tostring(note), tostring(S.rota), tostring(S.inBear), S.rage or 0, S.lacStacks or 0, S.lacRemain or 0, tostring(S.aoe))
    end
    M.MarkRecommended(reco, urgent, prep)
    if not reco then
        M.OneButtonIdle((S.rota == "owl" and not S.targetOK) and L("Kein Ziel") or L("Rota folgt"))
    end
    M.NoteRecommendation(reco, note)
    M.druReco, M.druNote = reco, note
    if M.KR.debugInfo then
        M.KR.debugInfo:SetText(M.cfg.debugMode and debugText or "")
    end
end

-- -----------------------------------------------------------------------------------------------
-- Options and slash commands
-- -----------------------------------------------------------------------------------------------
function M.DruSetMode(mode)
    M.cfg.druRotationMode = mode
    if not M.ApplyRotaMode() then print(L("ClassHelper: Im Kampf - die Buttons wechseln nach dem Kampf.")) end
    D.LayoutBuffs(M.activeRota)
end

function M.DruStatusLines()
    local form
    if D.InBear() then form = L("Bärengestalt aktiv") elseif D.InMoonkin() then form = L("Moonkingestalt aktiv")
    else form = L("Nicht in Bärengestalt - Klick wechselt (bricht sie nie ab)") end
    return { string.format(L("Modus: %s   %s"), M.DruModeText(), form) }
end

M.CLASS_OPTIONS.druid = { type = "group", name = LF("Druide"), order = 2, hidden = function() return M.CLASS ~= "DRUID" end,
    get = function(info) return M.cfg[info[#info]] end, set = function(info, v) M.cfg[info[#info]] = v end, args = {
    druRotationMode = { type = "select", name = LF("Modus"), order = 1,
        desc = LF("Automatisch: Bärenleiste in Bärengestalt, wenn Wilder Kampf der Talentbaum mit den meisten Punkten ist; Eulenleiste in Moonkingestalt, wenn Gleichgewicht der Baum mit den meisten Punkten ist. Fest: Bärenleiste in jeder Bärengestalt bzw. Eulenleiste in jeder Moonkingestalt. Die Buttons wechseln nur außerhalb des Kampfes."),
        values = function()
            local want = D.DesiredRota()
            return { auto = string.format(L("Automatisch (%s)"), want == "bear" and L("Bärenleiste in Bärengestalt")
                    or (want == "owl" and L("Eulenleiste in Moonkingestalt") or L("Keine Leiste (nicht in Bären- oder Moonkingestalt)"))),
                bear = L("Bärenleiste in Bärengestalt"), owl = L("Eulenleiste in Moonkingestalt") }
        end,
        set = function(_, v) M.DruSetMode(v) end },
    status = { type = "description", order = 99, fontSize = "medium", name = function() return table.concat(M.DruStatusLines(), "\n") end },
} }

function D.Slash(cmd, arg)
    local a = string.lower(arg or "")
    if cmd == "rota" or cmd == "rotation" then
        local mode = ({ auto = "auto", bear = "bear", baer = "bear", ["bär"] = "bear", owl = "owl", eule = "owl",
            moonkin = "owl", mondkin = "owl" })[a]
        if mode then M.DruSetMode(mode) end
        print(string.format(L("ClassHelper: Modus = %s"), M.DruModeText()))
        if not mode then print(L("/ch rota auto|baer|eule - Modus (auto = Talentbaum und Gestalt: Wilder Kampf + Bär, Gleichgewicht + Moonkin)")) end
        return true
    end
    return (M.DruBearSlash and M.DruBearSlash(cmd, a)) or (M.DruOwlSlash and M.DruOwlSlash(cmd, a)) or nil
end

function D.SlashHelp()
    print(L("/ch rota auto|baer|eule - Modus (auto = Talentbaum und Gestalt: Wilder Kampf + Bär, Gleichgewicht + Moonkin)"))
    if M.DruBearSlashHelp then M.DruBearSlashHelp() end
    if M.DruOwlSlashHelp then M.DruOwlSlashHelp() end
end
