-- ClassHelper: Druid base module (WotLK 3.3.5a).
-- Mode (bear rotation or none), the secure button set of the bear bar, the buff bar (Mark / Gift of the
-- Wild, form, flask, food), the options and the slash commands. The recommendation itself lives in
-- DruidBear.lua (M.DruBearReco); this file calls it every 0.1 s with a state snapshot.
-- Only the bear rotation exists (Feral Combat, tank). Cat, Balance and Restoration get no bar.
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
}
M.DRU_FEATURE_TREE = 2 -- Feral Combat is the second tree in the talent frame

-- Button set of the bear bar (keys of M.buttons, in bar order): taunts and defensives first, then
-- the rotation. Without bear form (or with another spec) the set is empty and the bar stays hidden.
M.ROTA_SETS.bear = { "croar", "growl", "sinst", "bark", "frenz", "enrage", "ff", "mangle", "lacerate", "berserk", "maul", "swipe", "bash" }

-- Settings (profile)
M.DEFAULTS.profile.druRotationMode = "auto"   -- "auto" (Feral Combat most points + bear form) or "bear" (bear form is enough)

-- -----------------------------------------------------------------------------------------------
-- Texts (German keys, English in L_EN)
-- -----------------------------------------------------------------------------------------------
E["Bär"] = "Bear"
E["Druide"] = "Druid"
E["Bär-Modus"] = "Bear mode"
E["Bär-Modus: %s   %s"] = "Bear mode: %s   %s"
E["Automatisch: die Leiste erscheint in Bärengestalt, wenn Wilder Kampf der Talentbaum mit den meisten Punkten ist. Fest: Bärenleiste in jeder Bärengestalt. Die Buttons wechseln nur außerhalb des Kampfes."] =
    "Automatic: the bar appears in bear form when Feral Combat is the tree with the most points. Fixed: bear bar in every bear form. The buttons change only out of combat."
E["Automatisch (%s)"] = "Automatic (%s)"
E["Bärenleiste in Bärengestalt"] = "Bear bar in bear form"
E["Keine Leiste (nicht in Bärengestalt)"] = "No bar (not in bear form)"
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
E["ClassHelper: Bär-Modus = %s"] = "ClassHelper: Bear mode = %s"
E["/ch rota auto|baer - Bär-Modus (auto = Wilder Kampf und Bärengestalt)"] = "/ch rota auto|bear - bear mode (auto = Feral Combat and bear form)"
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

-- Feral Combat has more points than both other trees (no talents: false).
function D.FeralMain()
    local group = GetActiveTalentGroup and GetActiveTalentGroup(false, false) or nil
    local pts = {}
    for tab = 1, 3 do
        local _, _, points = GetTalentTabInfo(tab, false, false, group)
        pts[tab] = points or 0
    end
    local f = M.DRU_FEATURE_TREE
    for tab = 1, 3 do
        if tab ~= f and pts[tab] >= pts[f] then return false end
    end
    return pts[f] > 0
end

-- "bear" (the bar) or "none" (hidden): auto = Feral Combat main tree and bear form, bear = bear form.
function D.DesiredRota()
    if not D.InBear() then return "none" end
    local mode = M.cfg and M.cfg.druRotationMode or "auto"
    if mode == "bear" or D.FeralMain() then return "bear" end
    return "none"
end

function D.RotaName(rota)
    if rota == "bear" then return L("Bär") end
    return "-"
end

function M.DruModeText()
    local mode = M.cfg.druRotationMode or "auto"
    if mode == "auto" then
        return string.format(L("Automatisch (%s)"), D.DesiredRota() == "bear" and L("Bärenleiste in Bärengestalt") or L("Keine Leiste (nicht in Bärengestalt)"))
    end
    return L("Bär")
end

-- A shapeshift changes the wanted mode: the bar follows (out of combat; in combat the switch is applied
-- after the fight by KR:PLAYER_REGEN_ENABLED, so a form change in combat shows the bar only afterwards).
function D.UPDATE_SHAPESHIFT_FORM() M.autoFlaskCache = nil; M.ApplyRotaMode() end
D.UPDATE_SHAPESHIFT_FORMS = D.UPDATE_SHAPESHIFT_FORM

-- Talent change: the automatic flask follows the new tree at once (its cache holds 5 s otherwise).
function D.PLAYER_TALENT_UPDATE() M.autoFlaskCache = nil end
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
    for _, d in ipairs(M.DRU_BUTTONS) do
        M.CreateSpellButton(M.KR, d[1], d[2], Name(d[3]) or ("spell:" .. M.DRU_ID[d[3]]), M.DruMacro(d[3], d[4]))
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
    }
    for _, data in ipairs(M.SHARED_BUFFS) do list[#list + 1] = data end -- flask, food
    return list
end

-- -----------------------------------------------------------------------------------------------
-- Recommendation (every 0.1 s while the bar is shown)
-- -----------------------------------------------------------------------------------------------
function D.Update(now)
    local S = M.DruState(now)
    local reco, urgent, note, prep
    if S.rota == "bear" and S.inBear and M.DruBearReco then reco, urgent, note, prep = M.DruBearReco(S) end
    M.MarkRecommended(reco, urgent, prep)
    if not reco then M.OneButtonIdle(L("Rota folgt")) end
    M.NoteRecommendation(reco, note)
    M.druReco, M.druNote = reco, note
    M.KR.info:SetText(M.DruInfoText(S, note))
    if M.KR.debugInfo then
        if M.cfg.debugMode then
            M.KR.debugInfo:SetText(string.format("DBG reco=%s reason=%s | rota=%s bear=%s rage=%d lac=%d/%.1f aoe=%s",
                tostring(reco), tostring(note), tostring(S.rota), tostring(S.inBear), S.rage or 0, S.lacStacks or 0, S.lacRemain or 0, tostring(S.aoe)))
        else
            M.KR.debugInfo:SetText("")
        end
    end
end

-- -----------------------------------------------------------------------------------------------
-- Options and slash commands
-- -----------------------------------------------------------------------------------------------
function M.DruSetMode(mode)
    M.cfg.druRotationMode = mode
    if not M.ApplyRotaMode() then print(L("ClassHelper: Im Kampf - die Buttons wechseln nach dem Kampf.")) end
end

function M.DruStatusLines()
    return {
        string.format(L("Bär-Modus: %s   %s"), M.DruModeText(), D.InBear() and L("Bärengestalt aktiv") or L("Nicht in Bärengestalt - Klick wechselt (bricht sie nie ab)")),
    }
end

M.CLASS_OPTIONS.druid = { type = "group", name = LF("Druide"), order = 2, hidden = function() return M.CLASS ~= "DRUID" end,
    get = function(info) return M.cfg[info[#info]] end, set = function(info, v) M.cfg[info[#info]] = v end, args = {
    druRotationMode = { type = "select", name = LF("Bär-Modus"), order = 1,
        desc = LF("Automatisch: die Leiste erscheint in Bärengestalt, wenn Wilder Kampf der Talentbaum mit den meisten Punkten ist. Fest: Bärenleiste in jeder Bärengestalt. Die Buttons wechseln nur außerhalb des Kampfes."),
        values = function()
            return { auto = string.format(L("Automatisch (%s)"), D.DesiredRota() == "bear" and L("Bärenleiste in Bärengestalt") or L("Keine Leiste (nicht in Bärengestalt)")),
                bear = L("Bärenleiste in Bärengestalt") }
        end,
        set = function(_, v) M.DruSetMode(v) end },
    status = { type = "description", order = 99, fontSize = "medium", name = function() return table.concat(M.DruStatusLines(), "\n") end },
} }

function D.Slash(cmd, arg)
    local a = string.lower(arg or "")
    if cmd == "rota" or cmd == "rotation" then
        local mode = ({ auto = "auto", bear = "bear", baer = "bear", ["bär"] = "bear" })[a]
        if mode then M.DruSetMode(mode) end
        print(string.format(L("ClassHelper: Bär-Modus = %s"), M.DruModeText()))
        if not mode then print(L("/ch rota auto|baer - Bär-Modus (auto = Wilder Kampf und Bärengestalt)")) end
        return true
    elseif M.DruBearSlash then
        return M.DruBearSlash(cmd, a)
    end
end

function D.SlashHelp()
    print(L("/ch rota auto|baer - Bär-Modus (auto = Wilder Kampf und Bärengestalt)"))
    if M.DruBearSlashHelp then M.DruBearSlashHelp() end
end
