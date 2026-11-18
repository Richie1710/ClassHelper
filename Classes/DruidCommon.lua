-- ClassHelper: Druid shared helpers (WotLK 3.3.5a), used by the bear, the cat and the owl (Moonkin) rotation.
-- Cooldown / readiness helpers, the aura scan (target debuffs and own buffs by ID and name) and the
-- one dispatcher for the events both rotations need (a second assignment to D.<EVENT> would silently
-- replace the first, so every shared event lives here and calls the optional hooks of the active mode).
local M = select(2, ...).M
if not M then return end
local D = M.Dru
local SN = M.DruSN
local ID = M.DRU_ID

M.DRU_LOOKAHEAD = 0.3          -- a spell ready within this many seconds still counts as "next"

local function Name(key) return SN(ID[key]) end
M.DruName = Name

-- Cooldown left (s), the GCD ignored; 999 = unknown / not castable. Right after its own cast a spell
-- is not ready for M.JUST_CAST s (the client briefly reports only the GCD then); noLock skips that for
-- spells without a cooldown (Wrath, Starfire, the DoTs), which must be recommendable again at once.
local function CD(key, now, noLock)
    local name = Name(key)
    if not name or not M.DruKnows(key) then return 999 end
    local start, duration, enabled = GetSpellCooldown(name)
    if not start or enabled == 0 then return 999 end
    local remain = 0
    if start > 0 and duration > M.GCD_MAX then remain = math.max(start + duration - now, 0) end
    if not noLock then
        local since = now - (M.lastCastAt[name] or -100)
        if since >= 0 and since < M.JUST_CAST then remain = math.max(remain, M.JUST_CAST - since) end
    end
    return remain
end
M.DruCD = CD

local function Usable(key)
    if not IsUsableSpell then return true end
    return IsUsableSpell(Name(key)) and true or false
end

-- In range of the unit (spells without a range or an unknown answer count as in range).
local function InRange(key, unit)
    if not unit or not IsSpellInRange then return true end
    return IsSpellInRange(Name(key), unit) ~= 0
end

-- Cooldown left when the spell is otherwise castable now (known, usable, in range), else nil.
local function Avail(S, key, unit, noLock)
    local cd = CD(key, S.now, noLock)
    if cd >= 999 or not Usable(key) or not InRange(key, unit) then return nil end
    return cd
end

local function Ready(S, key, unit, noLock)
    local cd = Avail(S, key, unit, noLock)
    return cd ~= nil and cd <= M.DRU_LOOKAHEAD
end
M.DruAvail, M.DruReady = Avail, Ready

-- -----------------------------------------------------------------------------------------------
-- Auras: one scan per update of the target's debuffs and my own buffs, by spell ID and by name
-- -----------------------------------------------------------------------------------------------
local scan = { at = nil, t = { byId = {}, byName = {} }, p = { byId = {}, byName = {} } }
local function ScanUnit(unit, func, st, now)
    wipe(st.byId); wipe(st.byName)
    for i = 1, 40 do
        local n, _, _, count, _, duration, expires, caster, _, _, spellId = func(unit, i)
        if not n then break end
        local e = { name = n, count = count or 0, caster = caster, spellId = spellId, duration = duration,
            remain = (expires and expires > 0) and math.max(expires - now, 0) or 999 }
        local old = spellId and st.byId[spellId]
        if spellId and (not old or (caster == "player" and old.caster ~= "player")) then st.byId[spellId] = e end
        old = st.byName[n]
        if not old or (caster == "player" and old.caster ~= "player") then st.byName[n] = e end
    end
end
function M.DruScan(now)
    now = now or GetTime()
    if scan.at ~= now then
        scan.at = now
        ScanUnit("target", UnitDebuff, scan.t, now)
        ScanUnit("player", UnitBuff, scan.p, now)
    end
    return scan
end

local keyCache = {}
local function Keys(list)
    local k = keyCache[list]
    if not k then
        k = { names = {} }
        for _, id in ipairs(list) do local n = SN(id); if n then k.names[#k.names + 1] = n end end
        keyCache[list] = k
    end
    return k
end
-- Aura entry from the scan by any of the IDs or their names; mine = only my own (caster "player").
local function Find(list, st, mine)
    for _, id in ipairs(list) do
        local e = st.byId[id]
        if e and (not mine or e.caster == "player") then return e end
    end
    for _, n in ipairs(Keys(list).names) do
        local e = st.byName[n]
        if e and (not mine or e.caster == "player") then return e end
    end
end
M.DruFind = Find

-- -----------------------------------------------------------------------------------------------
-- Talents (by the name of the talent's spell, any language)
-- -----------------------------------------------------------------------------------------------
local talentCache
-- Points in the talent whose spell ID is given (any rank's ID has the same name), 0 when not found.
function M.DruTalentRank(id)
    local name = SN(id)
    if not name or not GetTalentInfo or not GetNumTalents then return 0 end
    local cache = talentCache
    if not cache then
        -- read all three trees; only a result with at least one talent is kept (right after login the
        -- client may answer with no talents at all, which must not be frozen as "no points anywhere")
        cache = {}
        local group = GetActiveTalentGroup and GetActiveTalentGroup(false, false) or nil
        for tab = 1, 3 do
            for i = 1, GetNumTalents(tab) or 0 do
                local n, _, _, _, rank = GetTalentInfo(tab, i, false, false, group)
                if n then cache[n] = rank or 0 end
            end
        end
        if next(cache) ~= nil then talentCache = cache end
    end
    return cache[name] or 0
end
function M.DruTalentsChanged() talentCache = nil end

-- -----------------------------------------------------------------------------------------------
-- Events: one handler per event, calling the hooks of whichever mode is active
-- -----------------------------------------------------------------------------------------------
function D.UNIT_AURA(unit) if unit == "target" or unit == "player" then scan.at = nil end end
function D.PLAYER_TARGET_CHANGED() scan.at = nil end

function D.COMBAT_LOG_EVENT_UNFILTERED(...)
    if M.activeRota == "bear" and M.DruCombatLog then M.DruCombatLog(...)
    elseif M.activeRota == "cat" and M.DruCatCombatLog then M.DruCatCombatLog(...) end
end

function D.PLAYER_REGEN_ENABLED()
    if M.DruTrackReset then M.DruTrackReset() end
    if M.DruCatReset then M.DruCatReset() end
    if M.DruOwlReset then M.DruOwlReset() end
    if M.druLayoutPending and D.LayoutBuffs then D.LayoutBuffs(M.activeRota) end
end
-- death: the buffs vanish, which must not look like an Eclipse that just ended
function D.PLAYER_DEAD()
    D.PLAYER_REGEN_ENABLED()
    if M.DruOwlReset then M.DruOwlReset(true) end
end
