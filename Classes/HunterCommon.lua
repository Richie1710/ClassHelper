-- ClassHelper: Hunter shared state and helpers (WotLK 3.3.5a), used by all three specs.
-- Spell lookup by key or ID with every rank, readiness (cooldown without the GCD, usable, in range),
-- the GCD, one scan of the target's debuffs per update (caster filter), the active aspect and the Viper
-- hysteresis, Hunter's Mark, the pet, the Auto Shot clock, range ("too close"), ammo, and the snapshot
-- M.HunState(now). The shared event handling is M.HunCommonEvent, called first by the dispatcher in
-- Hunter.lua (never assign H.<EVENT> here or in a spec file).
--
-- M.HunState(now) -> S, a new table every tick (M.BaseState fields plus):
--   now, rota, targetOK, targetHpPct, hpPct, moving, inCombat         (M.BaseState)
--   spec          M.HunSpec[rota] (nil when no spec file is loaded)
--   mana, manaMax, manaPct
--   aspect        active aspect key ("dragonhawk", "hawk", "viper", "cheetah", "pack", "monkey", "beast",
--                 "wild") or nil; aspectWanted (Viper hysteresis: hunViperStart / hunViperStop, else
--                 Dragonhawk, Hawk without it; nil = none learned); aspectOK (aspect == wanted);
--                 aspectWarn (Cheetah or Pack in combat)
--   markUp, markRemain, markMine (Hunter's Mark on the target, any hunter / mine), markWanted
--                 (M.HunMarkWanted: target, no mark, not cast in the last 1.5 s, target lives > 4 s)
--   pet (alive and out), petExists, petDead, petHpPct, petHappy (1 unhappy, 2 content, 3 happy, nil),
--   petFocus, petFocusMax, petOnTarget (the pet's target is my target), petName
--   autoOn (Auto Shot repeating), autoLast (GetTime() of the last shot seen, nil), autoSpeed (s, from
--   UnitRangedDamage), autoNext (s until the next shot, 0 = due, nil = unknown), autoSince (s since it)
--   inRange (Auto Shot in range or unknown), tooClose (inside the minimum range: out of Auto Shot range
--   and Raptor Strike in range / within 10 yd, or "Target too close" in the last 2 s)
--   ammo (count in the ammo slot, nil unknown), ammoLow (< hunAmmoLow), ammoEmpty
--   gcd (s left of the global cooldown), castName / castLeft (own cast bar, e.g. Steady Shot)
--   combatTime (s since PLAYER_REGEN_DISABLED, 0 out of combat), lust (Bloodlust/Heroism up),
--   rfUp (Rapid Fire up), ttd (target time to die, nil unknown)
--
-- Helpers for the spec files ("spell" = a key of M.HUN_ID / M.HUN_RANKS or a spell ID):
--   M.HunId(spell), M.HunName(spell), M.HunKnows(spell)          any rank known
--   M.HunCD(spell, now, noLock)    cooldown left without the GCD (999 = unknown / not castable); right
--                                  after the own cast M.JUST_CAST unless noLock (spells without a cooldown)
--   M.HunUsable(spell)             usable (mana, procs), second value: only mana is missing
--   M.HunInRange(spell, unit)      in range (no range / unknown = true)
--   M.HunAvail(S, spell, unit, noLock) -> cd or nil;  M.HunReady(S, spell, unit, lookahead, noLock) -> bool
--   M.HunGCD(now)                  GCD left
--   M.HunTargetAura(spell, mine, now) -> up, remain, count, entry   debuff on the target (mine = caster "player")
--   M.HunMyDebuff(spell, now)      -> remain of my own debuff on the target (0 = none)
--   M.HunAspect(), M.HunWantedAspect(manaPct, current), M.HunPet(), M.HunAmmo(), M.HunNextAutoIn(now),
--   M.HunAutoSpeed(), M.HunPotionReady(now) (chosen potion in the bags, off cooldown, its buff not up)
local M = select(2, ...).M
if not M or not M.Hun then return end
local L = M.L
local SN = M.SN
local ID = M.HUN_ID

M.HUN_LOOKAHEAD = 0.3      -- a spell ready within this many seconds still counts as ready
M.HUN_AUTO_DEDUP = 0.3     -- the same Auto Shot seen twice (cast event and combat log) within this time
M.HUN_TOO_CLOSE_HOLD = 2   -- "Target too close" error counts this long
M.HUN_PET_LOW_HP = 50      -- pet health below this (%): buff bar yellow
M.HUN_MARK_MIN_TTD = 4     -- no Hunter's Mark on a target that dies sooner (s)
M.HUN_CLOSE_INTERACT = 3   -- CheckInteractDistance index for "close" (3 = duel range, about 10 yd)
M.HUN_LUST = { 2825, 32182 } -- Bloodlust, Heroism
M.HUN_RF_BUFF = { 3045 }

-- -----------------------------------------------------------------------------------------------
-- Spells: key or ID, every rank
-- -----------------------------------------------------------------------------------------------
local single, rankOf = {}, nil
-- Rank list (highest first) for a key or an ID; one table per spell, so it can key caches.
local function Ranks(spell)
    if type(spell) == "string" then
        local r = M.HUN_RANKS[spell]
        if r then return r end
        local id = ID[spell]
        if not id then return {} end
        single[id] = single[id] or { id }
        return single[id]
    end
    if not rankOf then
        rankOf = {}
        for _, list in pairs(M.HUN_RANKS) do for _, id in ipairs(list) do rankOf[id] = list end end
    end
    if rankOf[spell] then return rankOf[spell] end
    single[spell] = single[spell] or { spell }
    return single[spell]
end
M.HunRanks = Ranks
-- Spec files that add rank lists after the first lookup call this (normally not needed: lookups only
-- start after login, when every file is loaded).
function M.HunRanksChanged() rankOf = nil end

function M.HunId(spell) if type(spell) == "string" then return ID[spell] end return spell end
function M.HunName(spell) local id = M.HunId(spell); return id and SN(id) or nil end

function M.HunKnows(spell)
    for _, id in ipairs(Ranks(spell)) do
        if M.KnowsSpell(id) then return true end
    end
    return false
end

function M.HunCD(spell, now, noLock)
    now = now or GetTime()
    local name = M.HunName(spell)
    if not name or not M.HunKnows(spell) then return 999 end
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

function M.HunUsable(spell)
    local name = M.HunName(spell)
    if not name or not IsUsableSpell then return true, false end
    local usable, noMana = IsUsableSpell(name)
    return usable and true or false, noMana and true or false
end

function M.HunInRange(spell, unit)
    if not unit or not IsSpellInRange then return true end
    local name = M.HunName(spell)
    if not name then return true end
    return IsSpellInRange(name, unit) ~= 0
end

function M.HunAvail(S, spell, unit, noLock)
    local cd = M.HunCD(spell, S.now, noLock)
    if cd >= 999 or not M.HunUsable(spell) or not M.HunInRange(spell, unit) then return nil end
    return cd
end

function M.HunReady(S, spell, unit, lookahead, noLock)
    local cd = M.HunAvail(S, spell, unit, noLock)
    return cd ~= nil and cd <= (lookahead or M.HUN_LOOKAHEAD)
end

-- GCD left: the cooldown of a known spell without its own cooldown (Hunter's Mark, Serpent Sting, ...).
local GCD_PROBES = { "mark", "serpent", "steady", "raptor" }
function M.HunGCD(now)
    now = now or GetTime()
    for _, key in ipairs(GCD_PROBES) do
        if M.HunKnows(key) then
            local start, duration = GetSpellCooldown(M.HunName(key))
            if start and start > 0 and duration and duration > 0 and duration <= M.GCD_MAX then
                return math.max(start + duration - now, 0)
            end
            return 0
        end
    end
    return 0
end

-- -----------------------------------------------------------------------------------------------
-- Target debuffs: one scan per update, by ID and name (the own aura wins over another hunter's)
-- -----------------------------------------------------------------------------------------------
local scan = { at = nil, byId = {}, byName = {} }
local function ScanTarget(now)
    if scan.at == now then return scan end
    scan.at = now
    wipe(scan.byId); wipe(scan.byName)
    if not UnitExists("target") then return scan end
    for i = 1, 40 do
        local n, _, _, count, _, duration, expires, caster, _, _, spellId = UnitDebuff("target", i)
        if not n then break end
        local e = { name = n, count = count or 0, caster = caster, spellId = spellId, duration = duration,
            remain = (expires and expires > 0) and math.max(expires - now, 0) or 999 }
        local old = spellId and scan.byId[spellId]
        if spellId and (not old or (caster == "player" and old.caster ~= "player")) then scan.byId[spellId] = e end
        old = scan.byName[n]
        if not old or (caster == "player" and old.caster ~= "player") then scan.byName[n] = e end
    end
    return scan
end
function M.HunTargetDirty() scan.at = nil end

function M.HunTargetAura(spell, mine, now)
    local st = ScanTarget(now or GetTime())
    local list = Ranks(spell)
    for _, id in ipairs(list) do
        local e = st.byId[id]
        if e and (not mine or e.caster == "player") then return true, e.remain, e.count, e end
    end
    for _, id in ipairs(list) do
        local n = SN(id)
        local e = n and st.byName[n]
        if e and (not mine or e.caster == "player") then return true, e.remain, e.count, e end
    end
    return false, 0, 0, nil
end

function M.HunMyDebuff(spell, now)
    local up, remain = M.HunTargetAura(spell, true, now)
    return up and remain or 0
end

-- -----------------------------------------------------------------------------------------------
-- Aspects
-- -----------------------------------------------------------------------------------------------
function M.HunAspect()
    for _, key in ipairs(M.HUN_ASPECT_ORDER) do
        if (M.HasAura(Ranks(key))) then return key end
    end
    return nil
end

-- Wanted aspect: Viper below hunViperStart % mana and, once active, until hunViperStop %; otherwise
-- Dragonhawk (Hawk before it is learned). nil = no damage aspect learned.
function M.HunWantedAspect(manaPct, current)
    local cfg = M.cfg or {}
    local start = cfg.hunViperStart or 10
    local stop = math.max(cfg.hunViperStop or 30, start)
    if M.HunKnows("viper") then
        if current == "viper" and manaPct < stop then return "viper" end
        if current ~= "viper" and manaPct < start then return "viper" end
    end
    if M.HunKnows("dragonhawk") then return "dragonhawk" end
    if M.HunKnows("hawk") then return "hawk" end
    return nil
end

-- -----------------------------------------------------------------------------------------------
-- Pet
-- -----------------------------------------------------------------------------------------------
-- A dead pet disappears after a moment (UnitExists("pet") false); the flag remembers it until a pet is
-- out alive again or Revive Pet went through.
M.hun = M.hun or { petDead = false, petGUID = nil, tooCloseAt = -100, combatStart = nil }
local hun = M.hun

-- P = { exists, alive, dead, hpPct, happiness, focus, focusMax, onTarget, name }
function M.HunPet()
    local P = { exists = UnitExists("pet") and true or false }
    if P.exists then
        if UnitIsDead("pet") then
            hun.petDead = true
        else
            hun.petDead = false
            hun.petGUID = UnitGUID("pet")
        end
    end
    P.dead = hun.petDead and true or false
    P.alive = P.exists and not P.dead
    P.name = P.exists and UnitName("pet") or nil
    if P.alive then
        P.hpPct = (UnitHealth("pet") or 0) / math.max(UnitHealthMax("pet") or 1, 1) * 100
        P.happiness = GetPetHappiness and (GetPetHappiness()) or nil
        P.focus, P.focusMax = UnitPower("pet") or 0, UnitPowerMax("pet") or 100
        P.onTarget = (UnitExists("pettarget") and UnitExists("target") and UnitIsUnit("pettarget", "target")) and true or false
    else
        P.hpPct, P.focus, P.focusMax, P.onTarget = 0, 0, 100, false
    end
    return P
end

function M.HunPetLines()
    local P = M.HunPet()
    if P.dead then return { L("Tier: tot"), L("Tier tot - Klick belebt es wieder") } end
    if not P.exists then return { L("Tier: keins"), L("Kein Tier - Klick ruft es") } end
    local t = { string.format(L("Tier: %s, Leben %d%%, Zufriedenheit %s, Fokus %d"), P.name or "?", P.hpPct, M.HunHappyText(P.happiness), P.focus) }
    if P.happiness == 1 then t[#t + 1] = L("Unglücklich: füttern (außerhalb des Kampfes)") end
    return t
end

-- -----------------------------------------------------------------------------------------------
-- Auto Shot clock. Active: IsAutoRepeatSpell (fallback START/STOP_AUTOREPEAT_SPELL). A shot is seen as
-- UNIT_SPELLCAST_SUCCEEDED (player, Auto Shot) or in the combat log as RANGE_DAMAGE / RANGE_MISSED of the
-- player with spell 75 (on Rising-Gods Auto Shot shows up in the combat log only as RANGE_DAMAGE, and
-- Steady Shot only as SPELL_CAST_START). Speed = UnitRangedDamage("player") (first value, haste included).
-- -----------------------------------------------------------------------------------------------
M.hunAuto = M.hunAuto or { on = false, last = nil, src = nil, count = 0, startAt = nil }
local auto = M.hunAuto

local function AutoName() return SN(ID.auto) end

function M.HunAutoFired(now, src)
    now = now or GetTime()
    if auto.last and now - auto.last < M.HUN_AUTO_DEDUP then return end
    auto.last, auto.src, auto.count = now, src, (auto.count or 0) + 1
end

function M.HunAutoOn()
    local name = AutoName()
    if IsAutoRepeatSpell and name then return IsAutoRepeatSpell(name) and true or false end
    return auto.on and true or false
end

function M.HunAutoSpeed()
    local speed = UnitRangedDamage and (UnitRangedDamage("player")) or nil
    if not speed or speed <= 0 then return nil end
    return speed
end

-- Seconds until the next Auto Shot: 0 = due (or overdue: not seen, out of range, moving), nil = unknown
-- (Auto Shot off, no shot seen yet, no ranged weapon).
function M.HunNextAutoIn(now)
    now = now or GetTime()
    if not M.HunAutoOn() or not auto.last then return nil end
    local speed = M.HunAutoSpeed()
    if not speed then return nil end
    return math.max(auto.last + speed - now, 0)
end

-- -----------------------------------------------------------------------------------------------
-- Range, ammo, potion
-- -----------------------------------------------------------------------------------------------
-- inRange (Auto Shot in range; unknown = true), tooClose (inside the minimum range).
function M.HunRange(targetOK, now)
    now = now or GetTime()
    if not targetOK then return true, false end
    local name = AutoName()
    local r = name and IsSpellInRange and IsSpellInRange(name, "target") or nil
    local inRange = r ~= 0
    local tooClose = now - (hun.tooCloseAt or -100) < M.HUN_TOO_CLOSE_HOLD
    if r == 0 and not tooClose then
        local melee = M.HunKnows("raptor") and IsSpellInRange and IsSpellInRange(M.HunName("raptor"), "target") == 1
        if melee or (CheckInteractDistance and CheckInteractDistance("target", M.HUN_CLOSE_INTERACT)) then tooClose = true end
    end
    if tooClose then inRange = false end
    return inRange, tooClose and true or false
end

-- Ammo in the ammo slot (0), nil when the client does not tell.
function M.HunAmmo()
    if not GetInventoryItemCount then return nil end
    return GetInventoryItemCount("player", 0)
end

function M.HunPotionReady(now)
    local key = M.ChosenPotion()
    local p = key and M.POTIONS[key]
    if not p then return false end
    if (GetItemCount and GetItemCount(p.item) or 0) <= 0 then return false end
    if M.ItemCooldownRemaining(p.item) > M.HUN_LOOKAHEAD then return false end
    if p.buff and M.HasAura(p.buff) then return false end
    return true
end

-- -----------------------------------------------------------------------------------------------
-- Hunter's Mark
-- -----------------------------------------------------------------------------------------------
function M.HunMarkWanted(S)
    if not S.targetOK or S.markUp or not M.HunKnows("mark") then return false end
    local name = M.HunName("mark")
    if name and S.now - (M.lastCastAt[name] or -100) < M.JUST_CAST then return false end
    if S.ttd and S.ttd < M.HUN_MARK_MIN_TTD then return false end
    return true
end

-- -----------------------------------------------------------------------------------------------
-- Snapshot
-- -----------------------------------------------------------------------------------------------
function M.HunState(now)
    local S = M.BaseState(now)
    now = S.now
    S.spec = M.HunSpec[S.rota or ""]
    S.mana, S.manaMax = UnitPower("player", 0) or 0, UnitPowerMax("player", 0) or 1
    S.manaPct = S.mana / math.max(S.manaMax, 1) * 100
    S.aspect = M.HunAspect()
    S.aspectWanted = M.HunWantedAspect(S.manaPct, S.aspect)
    S.aspectOK = S.aspect ~= nil and S.aspect == S.aspectWanted
    S.aspectWarn = S.inCombat and (S.aspect == "cheetah" or S.aspect == "pack") or false
    local markUp, markRemain, _, markEntry = M.HunTargetAura("mark", false, now)
    S.markUp, S.markRemain = S.targetOK and markUp or false, markRemain
    S.markMine = S.markUp and markEntry ~= nil and markEntry.caster == "player" or false
    local P = M.HunPet()
    S.pet, S.petExists, S.petDead, S.petName = P.alive, P.exists, P.dead, P.name
    S.petHpPct, S.petHappy, S.petFocus, S.petFocusMax, S.petOnTarget = P.hpPct, P.happiness, P.focus, P.focusMax, P.onTarget
    S.autoOn = M.HunAutoOn()
    S.autoLast, S.autoSpeed = auto.last, M.HunAutoSpeed()
    S.autoNext = M.HunNextAutoIn(now)
    S.autoSince = auto.last and (now - auto.last) or nil
    S.inRange, S.tooClose = M.HunRange(S.targetOK, now)
    S.ammo = M.HunAmmo()
    S.ammoEmpty = S.ammo ~= nil and S.ammo <= 0
    S.ammoLow = S.ammo ~= nil and S.ammo < (M.cfg and M.cfg.hunAmmoLow or 0)
    S.gcd = M.HunGCD(now)
    local castName, _, _, _, _, endMs = UnitCastingInfo("player")
    S.castName = castName
    S.castLeft = (castName and endMs) and math.max(endMs / 1000 - now, 0) or 0
    S.combatTime = (S.inCombat and hun.combatStart) and (now - hun.combatStart) or 0
    S.lust = (M.HasAura(M.HUN_LUST)) and true or false
    S.rfUp = (M.HasAura(M.HUN_RF_BUFF)) and true or false
    S.ttd = M.TargetTTD(now, S.targetOK)
    S.markWanted = M.HunMarkWanted(S)
    return S
end

-- -----------------------------------------------------------------------------------------------
-- Shared event handling (called first by the dispatcher in Hunter.lua)
-- -----------------------------------------------------------------------------------------------
local handlers = {}

function handlers.UNIT_AURA(unit)
    if unit == "target" then scan.at = nil elseif unit == "player" then M.AuraDirty() end
end
function handlers.PLAYER_TARGET_CHANGED() scan.at = nil; hun.tooCloseAt = -100 end
function handlers.START_AUTOREPEAT_SPELL() auto.on = true; auto.startAt = GetTime() end
function handlers.STOP_AUTOREPEAT_SPELL() auto.on = false end
function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, spell)
    if unit ~= "player" or not spell then return end
    if spell == AutoName() then M.HunAutoFired(GetTime(), "cast")
    elseif spell == SN(ID.revive) then hun.petDead = false end
end
function handlers.COMBAT_LOG_EVENT_UNFILTERED(...)
    local _, event, sourceGUID, _, _, destGUID = ...
    if event == "RANGE_DAMAGE" or event == "RANGE_MISSED" then
        if sourceGUID ~= UnitGUID("player") then return end
        local spellId, spellName = select(9, ...)
        if spellId == ID.auto or (spellId == nil and spellName == AutoName()) then M.HunAutoFired(GetTime(), "log") end
    elseif event == "UNIT_DIED" and destGUID and hun.petGUID and destGUID == hun.petGUID then
        hun.petDead = true
    end
end
function handlers.UNIT_PET(unit)
    if unit ~= "player" then return end
    if UnitExists("pet") then
        if UnitIsDead("pet") then hun.petDead = true else hun.petDead = false; hun.petGUID = UnitGUID("pet") end
    end
end
function handlers.UI_ERROR_MESSAGE(msg)
    if not msg then return end
    if SPELL_FAILED_TOO_CLOSE and msg == SPELL_FAILED_TOO_CLOSE then hun.tooCloseAt = GetTime()
    elseif ERR_PET_SPELL_DEAD and msg == ERR_PET_SPELL_DEAD then hun.petDead = true end
end
function handlers.PLAYER_REGEN_DISABLED() hun.combatStart = GetTime() end
function handlers.PLAYER_REGEN_ENABLED() hun.combatStart = nil end

function M.HunCommonEvent(event, ...)
    local f = handlers[event]
    if f then f(...) end
end
