-- ClassHelper: shared helpers for the class modules (loaded after ClassHelper.lua, before the class files).
-- Class-agnostic parts that used to live in the Paladin files: the per-update player aura scan,
-- spell name cache and macro text, talent tree, readiness helpers for spells WITHOUT a rune cost
-- (cooldown ignoring the GCD, usable, in range, look-ahead), the target's time to die, the base
-- state snapshot, the cooldown + on-use trinket button, tooltip/on-off/in-combat helpers and the
-- buff-bar row layout. The Paladin names (M.PalAuraScan, M.PalCD, ...) stay as aliases.
local M = select(2, ...).M
if not M then return end
local L = M.L

-- Option names/descriptions are functions: built at file load (before the language setting is read),
-- they follow /ch lang at display time (AceConfig r960 accepts functions for name and desc).
function M.LF(s) return function() return L(s) end end

M.LOOKAHEAD = 0.3 -- default look-ahead: a spell ready within this many seconds still counts as "next"

-- -----------------------------------------------------------------------------------------------
-- Spell names and macros
-- -----------------------------------------------------------------------------------------------
-- Spell name by ID (client language), cached; nil when the client doesn't know the ID.
local nameCache = {}
function M.SN(id)
    local n = nameCache[id]
    if n == nil then n = GetSpellInfo(id) or false; nameCache[id] = n end
    return n or nil
end
local SN = M.SN

-- "#showtooltip <name>\n/cast [cond] <name>": a /cast by name picks the highest known rank.
function M.SpellMacro(id, cond)
    local n = GetSpellInfo(id) or tostring(id)
    return "#showtooltip " .. n .. "\n/cast " .. (cond and (cond .. " ") or "") .. n
end

-- Talent tree with the most points (ties: the first tree); `default` when no tree has points.
function M.TalentTree(default)
    local group = GetActiveTalentGroup and GetActiveTalentGroup(false, false) or nil
    local best, most = default, 0
    for tab = 1, 3 do
        local _, _, points = GetTalentTabInfo(tab, false, false, group)
        if (points or 0) > most then best, most = tab, points end
    end
    return best
end

-- -----------------------------------------------------------------------------------------------
-- Player auras: one scan per update
-- -----------------------------------------------------------------------------------------------
-- One scan of buffs and debuffs per update into maps by spell ID and by name (the first aura of a
-- kind wins, as in the aura order). Rescanned when GetTime() moved on or after UNIT_AURA on the
-- player (M.AuraUnitEvent), so the many checks of one tick share a single pass.
-- Entry: { name, remain, count, spellId, caster, expires } (remain 999 = no expiry).
-- M.palAuraScans counts the scans (the smoke test checks <= 1 per update; historic name).
local scan = { buffId = {}, buffName = {}, debuffId = {}, debuffName = {} }
local function ScanList(func, byId, byName, now)
    wipe(byId); wipe(byName)
    for i = 1, 40 do
        local n, _, _, count, _, _, expires, caster, _, _, spellId = func("player", i)
        if not n then break end
        local e = { name = n, count = count or 0, spellId = spellId, caster = caster, expires = expires,
            remain = (expires and expires > 0) and math.max(expires - now, 0) or 999 }
        if spellId and not byId[spellId] then byId[spellId] = e end
        if not byName[n] then byName[n] = e end
    end
end
function M.AuraScan()
    local now = GetTime()
    if scan.at ~= now then
        scan.at = now
        ScanList(UnitBuff, scan.buffId, scan.buffName, now)
        ScanList(UnitDebuff, scan.debuffId, scan.debuffName, now)
        M.palAuraScans = (M.palAuraScans or 0) + 1
    end
    return scan
end
function M.AuraDirty() scan.at = nil end
-- UNIT_AURA handler for the class modules (module.UNIT_AURA = M.AuraUnitEvent).
function M.AuraUnitEvent(unit) if unit == "player" then scan.at = nil end end

-- Aura entry by spell ID only (e.g. a hidden marker that carries the name of a real spell).
function M.BuffById(id) return M.AuraScan().buffId[id] end
function M.DebuffById(id) return M.AuraScan().debuffId[id] end

-- Lookup keys per idList (one spell ID or a list): the IDs and their names (every rank, any
-- language), built once per key; the names come from GetSpellInfo and are cached with the key.
local auraKeys = {}
local function Keys(idList)
    local k = auraKeys[idList]
    if not k then
        k = { ids = {}, names = {} }
        for _, id in ipairs(type(idList) == "table" and idList or { idList }) do
            k.ids[#k.ids + 1] = id
            local n = GetSpellInfo(id)
            if n then k.names[#k.names + 1] = n end
        end
        auraKeys[idList] = k
    end
    return k
end
local function Find(idList, byId, byName)
    local k = Keys(idList)
    for _, id in ipairs(k.ids) do
        local e = byId[id]
        if e then return true, e.remain, e.name, e.spellId, e.count, e end
    end
    for _, n in ipairs(k.names) do
        local e = byName[n]
        if e then return true, e.remain, e.name, e.spellId, e.count, e end
    end
    return false, 0, nil, nil, 0
end

-- Buff / debuff on the player by any of the IDs or their names: up, remain, name, spellId, count, entry.
function M.HasAura(idList) local s = M.AuraScan(); return Find(idList, s.buffId, s.buffName) end
function M.HasDebuff(idList) local s = M.AuraScan(); return Find(idList, s.debuffId, s.debuffName) end

-- -----------------------------------------------------------------------------------------------
-- Readiness of spells without a rune cost (rune spells: Classes\DeathKnight.lua, M.DkRuneETA)
-- -----------------------------------------------------------------------------------------------
-- Cooldown left (s), the GCD ignored; 999 = not known / not castable. Right after its own cast a
-- spell is not ready for M.JUST_CAST s (the client briefly reports only the GCD then).
function M.SpellCD(id, now)
    now = now or GetTime()
    local name = SN(id)
    if not name or not M.KnowsSpell(id) then return 999 end
    local start, duration, enabled = GetSpellCooldown(name)
    if not start or enabled == 0 then return 999 end
    local remain = 0
    if start > 0 and duration > M.GCD_MAX then remain = math.max(start + duration - now, 0) end
    local since = now - (M.lastCastAt[name] or -100)
    if since >= 0 and since < M.JUST_CAST then remain = math.max(remain, M.JUST_CAST - since) end
    return remain
end

-- Remaining real cooldown, 999 when unknown or not available. A cooldown no longer than the GCD
-- counts as 0, but right after the spell's own cast (M.JUST_CAST) while the client still shows only
-- the GCD it is 999 (the Retribution wait-tolerance variant of M.SpellCD).
function M.SpellRemain(id, now)
    if not M.KnowsSpell(id) then return 999 end
    local name = GetSpellInfo(id)
    local start, duration, enabled = GetSpellCooldown(name)
    if not start or enabled == 0 then return 999 end
    local gcdOnly = start == 0 or duration == 0 or duration <= M.GCD_MAX
    if gcdOnly then
        if now - (M.lastCastAt[name] or -100) < M.JUST_CAST then return 999 end
        return 0
    end
    return math.max(start + duration - now, 0)
end

-- Usable right now as far as the client says (mana, runic power, a proc like Rune Strike).
function M.Usable(id)
    local n = SN(id)
    if not n or not IsUsableSpell then return true end
    return IsUsableSpell(n) and true or false
end

-- In range of the unit (spells without a range or an unknown answer count as in range).
function M.InRange(id, unit)
    if not unit or not IsSpellInRange then return true end
    local n = SN(id)
    if not n then return true end
    return IsSpellInRange(n, unit) ~= 0
end

-- Cooldown left when the spell is otherwise castable now (known, usable, in range), else nil.
function M.Avail(S, id, unit)
    local cd = M.SpellCD(id, S.now)
    if cd >= 999 or not M.Usable(id) or not M.InRange(id, unit) then return nil end
    return cd
end

-- Ready within the look-ahead (default M.LOOKAHEAD).
function M.Ready(S, id, unit, lookahead)
    local cd = M.Avail(S, id, unit)
    return cd ~= nil and cd <= (lookahead or M.LOOKAHEAD)
end

-- -----------------------------------------------------------------------------------------------
-- State
-- -----------------------------------------------------------------------------------------------
-- Time to die of the target itself (its own health samples, not the boss unit the Mage's Arcane
-- burn model prefers). nil = unknown.
function M.TargetTTD(now, targetOK)
    M.SampleTargetHealth(now, targetOK)
    if not targetOK then return nil end
    local guid = UnitGUID("target")
    M.ttdGuid, M.ttdSamples = guid, (guid and M.ttdByGuid[guid]) or {}
    return (M.TimeToDie())
end

-- Base of every class state snapshot (a new table each tick): now, rota, targetOK, targetHpPct,
-- hpPct, moving, inCombat.
function M.BaseState(now)
    local S = { now = now or GetTime(), rota = M.activeRota }
    S.targetOK = UnitExists("target") and not UnitIsDead("target") and UnitCanAttack("player", "target") and true or false
    S.targetHpPct = S.targetOK and (UnitHealth("target") / math.max(UnitHealthMax("target") or 1, 1) * 100) or 100
    S.hpPct = UnitHealth("player") / math.max(UnitHealthMax("player") or 1, 1) * 100
    S.moving = M.PlayerMoving() and true or false
    S.inCombat = UnitAffectingCombat("player") and true or false
    return S
end

-- -----------------------------------------------------------------------------------------------
-- Cooldown button with the on-use trinkets (Avenging Wrath, Summon Gargoyle)
-- -----------------------------------------------------------------------------------------------
-- M.CdTrinket(spellId, opts) -> ct with
--   ct.Macro()     macro text: the spell + "/use <slot>" for every on-use trinket (M.TRINKET_SLOTS);
--                  records the slots it holds in ct.slots (rebuilt out of combat only)
--   ct.Trinkets()  ready, shortest remaining cooldown of the trinkets IN THE MACRO (999 = none), so a
--                  glow never asks for a click whose macro doesn't use that trinket (e.g. swapped in combat)
--   ct.Remaining() the button is clickable as soon as the spell or one of its trinkets is
--   ct.Attach(btn) macroBuilder + cooldownRemaining on a button created by the class module
-- opts.before = true: the /use lines come before the /cast (snapshotting spells like Gargoyle);
-- opts.extraSlots = function() -> { slot, ... } (e.g. gloves with a tinker), checked like trinkets;
-- opts.extraLines = function() -> { "/cast ...", ... } (racials), placed with the /use lines.
function M.CdTrinket(id, opts)
    opts = opts or {}
    local ct = { id = id, slots = {} }
    function ct.Macro()
        local n = GetSpellInfo(id) or tostring(id)
        local uses, slots = {}, {}
        for _, slot in ipairs(opts.extraSlots and opts.extraSlots() or {}) do
            uses[#uses + 1] = "/use " .. slot; slots[#slots + 1] = slot
        end
        for _, slot in ipairs(M.TRINKET_SLOTS) do
            if M.OnUseTrinket(slot) then uses[#uses + 1] = "/use " .. slot; slots[#slots + 1] = slot end
        end
        for _, line in ipairs(opts.extraLines and opts.extraLines() or {}) do uses[#uses + 1] = line end
        local t = { "#showtooltip " .. n }
        if not opts.before then t[#t + 1] = "/cast " .. n end
        for _, line in ipairs(uses) do t[#t + 1] = line end
        if opts.before then t[#t + 1] = "/cast " .. n end
        ct.slots = slots
        return table.concat(t, "\n")
    end
    function ct.Trinkets()
        local ready, best = false, 999
        for _, slot in ipairs(ct.slots) do
            -- still a usable item in that slot (trinkets: the same kind of on-use trinket)
            if slot == 10 or M.OnUseTrinket(slot) then
                local r, remain = M.ItemSlotReady(slot)
                ready = ready or r
                best = math.min(best, r and 0 or remain)
            end
        end
        return ready, best
    end
    function ct.Remaining()
        local r = M.SpellCooldownRemaining(GetSpellInfo(id))
        local _, trinket = ct.Trinkets()
        return math.min(r, trinket)
    end
    function ct.Attach(btn)
        if not btn then return end
        btn.macroBuilder = ct.Macro
        btn.cooldownRemaining = ct.Remaining
        M.SetMacro(btn, ct.Macro())
    end
    return ct
end

-- -----------------------------------------------------------------------------------------------
-- UI helpers
-- -----------------------------------------------------------------------------------------------
-- Buff-bar tooltip from a function returning lines.
function M.Tip(lines)
    return function(self)
        for _, l in ipairs(lines(self)) do GameTooltip:AddLine(l, 0.7, 0.9, 1, true) end
    end
end

-- "an"/"on" -> true, "aus"/"off" -> false, else nil.
function M.OnOff(a)
    if a == "an" or a == "on" then return true elseif a == "aus" or a == "off" then return false end
end

-- Settings that change secure attributes: refused in combat (with a chat note).
function M.InCombatRefuse()
    if InCombatLockdown() then print(L("ClassHelper: Einstellungen sind im Kampf gesperrt.")); return true end
end

-- Buff bar: show the entries of the mode in a row (data.rotas = set of modes, nil = all), entries
-- for which isLast(data) is true at the end (shown/hidden by their own check). Secure buttons:
-- the caller makes sure this runs out of combat.
function M.LayoutBuffRow(rota, isLast)
    local x = 8
    for _, data in ipairs(M.buffList) do
        local btn = M.buffButtons[data.key]
        if btn and not (isLast and isLast(data)) then
            if not data.rotas or data.rotas[rota] then
                btn:ClearAllPoints(); btn:SetPoint("TOPLEFT", M.buffBar, "TOPLEFT", x, -8); btn:Show()
                x = x + 43
            else
                btn:Hide()
            end
        end
    end
    if isLast then
        for _, data in ipairs(M.buffList) do
            local btn = M.buffButtons[data.key]
            if btn and isLast(data) then
                btn:ClearAllPoints(); btn:SetPoint("TOPLEFT", M.buffBar, "TOPLEFT", x, -8)
                x = x + 43
            end
        end
    end
    M.buffBar:SetWidth(x + 8)
end
