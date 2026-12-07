# Smoke test: loads ClassHelper (TOC order, incl. embedded Ace3) in Lua 5.1 against tools/wowstub.lua,
# once as deDE and once as enUS client, and runs scenarios with check() assertions.
# Usage (from the addon folder, with lupa installed):
#   python -I tools/smoke.py [-v]
import os, re, sys
from lupa import lua51

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
STUB = open(os.path.join(HERE, "wowstub.lua"), encoding="utf-8").read()


def toc_files():
    """Files in load order: TOC entries, XML <Script>/<Include> expanded recursively."""
    version, files = "?", []
    def add(rel, base):
        p = os.path.normpath(os.path.join(base, rel.replace("\\", "/")))
        if p.lower().endswith(".xml"):
            xml = open(p, encoding="utf-8").read()
            xml = re.sub(r"<!--.*?-->", "", xml, flags=re.S)
            for m in re.finditer(r'<(Script|Include)\s+file="([^"]+)"', xml):
                add(m.group(2), os.path.dirname(p))
        else:
            files.append(p)
    for line in open(os.path.join(ROOT, "ClassHelper.toc"), encoding="utf-8"):
        line = line.strip()
        if line.startswith("## Version:"): version = line.split(":", 1)[1].strip()
        elif line and not line.startswith("#"): add(line, ROOT)
    return version, files


# Old (<= 2.3) flat per-character settings, as the update leaves them in the character's file.
LEGACY = r'''
return { shown = true, combustionLB = 7, x = 50, y = -100, focusMagicTarget = "Anya",
         moltenT9Legs = "Meine T9", moltenMainLegs = "Meine T10", moltenStep = 2, iceBlockLead = 1.5,
         analyzer = { bossFights = { { name = "Lord Mark'gar", duration = 100 } }, deathRecaps = {} } }
'''

COMMON = r'''
MH = LibStub("AceAddon-3.0"):GetAddon("ClassHelper")
function check(cond, msg) if not cond then error("CHECK FAILED: " .. msg, 2) end end
function Slash(cmd) SlashCmdList.ACECONSOLE_CH(cmd) end
'''

# Legacy settings were taken over (variant: ClassHelperLegacyDB for deDE, flat ClassHelperDB for enUS).
MIGRATION = r'''
local p, c = MH.db.profile, MH.db.char
check(ClassHelperLegacyDB == nil, "legacy table dropped")
check(ClassHelperDB.profiles ~= nil, "ClassHelperDB is an AceDB database")
check(p.combustionLB == 7 and p.x == 50 and p.iceBlockLead == 1.5, "profile settings taken over")
check(c.focusMagicTarget == "Anya" and c.focusMagicPartner == "Anya", "FM target taken over and used as partner")
check(c.moltenT9Legs == nil and c.moltenStep == nil and p.moltenT9Legs == nil, "old leg-name settings are dropped")
check(type(c.moltenSwap) == "table" and p.moltenT9 == true, "T9 swap defaults")
check(c.analyzer.bossFights[1].name == "Lord Mark'gar", "analyzer data per character")
check(MH.db:GetCurrentProfile() == "Kahuchan - Rising-Gods", "own profile per character: " .. MH.db:GetCurrentProfile())
check(SlashCmdList.ACECONSOLE_CH and SlashCmdList.ACECONSOLE_CLASSHELPER and SlashCmdList.ACECONSOLE_MH and SlashCmdList.ACECONSOLE_MAGEHELPER, "/ch, /classhelper and the old /mh, /magehelper are registered")
OUT[#OUT + 1] = "MIGRATION OK"
'''

SCRIPT = r'''
local function upd(n) for i = 1, (n or 3) do Tick(0.15) end end
upd()
INCOMBAT = true
FireEvent("PLAYER_REGEN_DISABLED"); upd()
AURAS.player = { {"Hot Streak", 0, nil, 48108} }; upd()
-- 3.3.5 layout: timestamp, event, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags, ...
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_CAST_SUCCESS", "GUID-player", "Kahuchan", 0x511, "GUID-target", "Dummy", 0xa48, 42833, GetSpellInfo(42833), 4)
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_DAMAGE", "GUID-target", "Dummy", 0xa48, "GUID-player", "Kahuchan", 0x511, 1, "Hit", 1, 500, 0)
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE", "GUID-target", "Dummy", 0xa48, "GUID-player", "Kahuchan", 0x511, 300, 0)
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", GetSpellInfo(11129)); AURAS.player = {}; upd()
AURAS.player = { {GetSpellInfo(66), 0, nil, 32612} }; upd(); AURAS.player = {}
upd(200)
INCOMBAT = false
FireEvent("PLAYER_REGEN_ENABLED")
FireEvent("PLAYER_DEAD")
for _, cmd in ipairs({"", "help", "lock", "unlock", "buffs lock", "comb 9", "skips off", "skips on", "utility off", "icelead 1.5", "icecancel off", "buffet 4", "instability 6", "debug", "debug on", "debug off", "analyse start", "analyse stop", "analyse a", "analyse b", "analyse compare", "analyse boss", "analyse death", "report", "autoreport off", "gloves off", "gloves on", "fm Partner", "fm clear", "fm", "molten", "molten reset", "lang", "analyse", "config"}) do
  Slash(cmd)
end
check(OPTIONS_OPENED ~= nil, "/ch config opens the options panel")
for _, n in ipairs({"ClassHelperOneButton", "ClassHelperMinimapButton", "ClassHelperBuffMinimapButton", "ClassHelperAnalyzerMinimapButton", "ClassHelperBuff_FMSet", "ClassHelperBuff_armor", "ClassHelperBuff_brilliance", "ClassHelperBuff_fmin", "ClassHelperBuff_fmout", "ClassHelperBuff_flask", "ClassHelperBuff_potion"}) do
  local f = FRAMES[n]; if f and f.__scripts.OnEnter then f.__scripts.OnEnter(f) end
end
FRAMES.ClassHelperOneButton.__scripts.OnClick(FRAMES.ClassHelperOneButton)
FRAMES.ClassHelperAnalyzerMinimapButton.__scripts.OnClick(FRAMES.ClassHelperAnalyzerMinimapButton, "RightButton")
upd()
check(MH.db.profile.combustionLB == 9, "slash commands write into the profile")
'''

# Combat log in the 3.3.5 layout (no hideCaster, no raid flags):
#   timestamp, event, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags, <event params>
COMBATLOG = r'''
local KR = ClassHelperFrame
local function CL(...) FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, ...) end
local ME, BOSS, OTHER = "GUID-player", "GUID-boss", "GUID-Anya"
local MEF, BOSSF, OTHERF = 0x511, 0xa48, 0x514
local FB, PYRO, LB, CS = GetSpellInfo(42833), GetSpellInfo(42891), GetSpellInfo(55360), GetSpellInfo(2139)
local BLIGHT = GetSpellInfo(69195)
INCOMBAT = true
FireEvent("PLAYER_REGEN_DISABLED"); Tick(0.15)
Slash("analyse start")
-- own casts: three max-rank Fireballs, one lower rank; another mage's Fireball must not count
for i = 1, 3 do CL("SPELL_CAST_SUCCESS", ME, "Kahuchan", MEF, BOSS, "Boss", BOSSF, 42833, FB, 4) end
CL("SPELL_CAST_SUCCESS", ME, "Kahuchan", MEF, BOSS, "Boss", BOSSF, 42832, FB, 4)
CL("SPELL_CAST_SUCCESS", OTHER, "Anya", OTHERF, BOSS, "Boss", BOSSF, 42833, FB, 4)
CL("SPELL_CAST_SUCCESS", ME, "Kahuchan", MEF, BOSS, "Boss", BOSSF, 42891, PYRO, 4)
CL("SPELL_CAST_SUCCESS", OTHER, "Anya", OTHERF, BOSS, "Boss", BOSSF, 42891, PYRO, 4)
CL("SPELL_CAST_SUCCESS", ME, "Kahuchan", MEF, BOSS, "Boss", BOSSF, 55360, LB, 4)
-- matching is by ID: a Fireball rank with an unexpected name still counts, a triggered spell that only
-- shares the name (Living Bomb explosion 55362) does not
CL("SPELL_CAST_SUCCESS", ME, "Kahuchan", MEF, BOSS, "Boss", BOSSF, 42832, "Some Other Name", 4)
CL("SPELL_CAST_SUCCESS", ME, "Kahuchan", MEF, BOSS, "Boss", BOSSF, 55362, LB, 4)
-- own damage: spell hit, LB tick, LB explosion; other player's damage is ignored
CL("SPELL_DAMAGE", ME, "Kahuchan", MEF, BOSS, "Boss", BOSSF, 42833, FB, 4, 1000, 0, 4, 0, 0, 0, nil, nil, nil)
CL("SPELL_PERIODIC_DAMAGE", ME, "Kahuchan", MEF, BOSS, "Boss", BOSSF, 55360, "Other Name", 4, 200, 0, 4, 0, 0, 0, nil, nil, nil)
CL("SPELL_DAMAGE", ME, "Kahuchan", MEF, BOSS, "Boss", BOSSF, 55362, LB, 4, 30, 0, 4, 0, 0, 0, nil, nil, nil)
CL("SPELL_DAMAGE", OTHER, "Anya", OTHERF, BOSS, "Boss", BOSSF, 42833, FB, 4, 99999, 0, 4, 0, 0, 0, nil, nil, nil)
CL("SPELL_PERIODIC_DAMAGE", OTHER, "Anya", OTHERF, BOSS, "Boss", BOSSF, 55360, LB, 4, 99999, 0, 4, 0, 0, 0, nil, nil, nil)
-- interrupts: mine counts, another player's does not; Counterspell cast is counted
CL("SPELL_CAST_SUCCESS", ME, "Kahuchan", MEF, BOSS, "Boss", BOSSF, 2139, CS, 64)
CL("SPELL_INTERRUPT", ME, "Kahuchan", MEF, BOSS, "Boss", BOSSF, 2139, CS, 64, 69397, "Frostbolt", 16)
CL("SPELL_INTERRUPT", OTHER, "Anya", OTHERF, BOSS, "Boss", BOSSF, 2139, CS, 64, 69397, "Frostbolt", 16)
-- incoming: boss spell and melee on me; boss hits on another player are not mine
CL("SPELL_DAMAGE", BOSS, "Boss", BOSSF, ME, "Kahuchan", MEF, 69195, BLIGHT, 32, 7000, 0, 32, 0, 0, 0, nil, nil, nil)
CL("SWING_DAMAGE", BOSS, "Boss", BOSSF, ME, "Kahuchan", MEF, 3000, 250, 1, 0, 0, 0, nil, nil, nil)
CL("SPELL_DAMAGE", BOSS, "Boss", BOSSF, OTHER, "Anya", OTHERF, 69195, BLIGHT, 32, 88888, 0, 32, 0, 0, 0, nil, nil, nil)
CL("SWING_DAMAGE", BOSS, "Boss", BOSSF, OTHER, "Anya", OTHERF, 77777, 0, 1, 0, 0, 0, nil, nil, nil)
Tick(0.15); Tick(0.15)

local fbpm = tonumber(KR.info.__text:match("FB/min: |c%x%x%x%x%x%x%x%x(%d+)"))
check(fbpm == 5, "FB/min counts own Fireballs (all ranks, by ID), got " .. tostring(fbpm) .. " in " .. KR.info.__text)
local before = #OUT
Slash("report")
local fbs, pyros, lbs
for i = before + 1, #OUT do
  local a, b = OUT[i]:match(": (%d+)%s+Pyros: (%d+)$"); if a then fbs, pyros = tonumber(a), tonumber(b) end
  local c = OUT[i]:match("^LB[%- ]%a+: (%d+)"); if c then lbs = tonumber(c) end
end
check(fbs == 5 and pyros == 1 and lbs == 1, string.format("fight report counts own casts: FB %s Pyro %s LB %s", tostring(fbs), tostring(pyros), tostring(lbs)))

Slash("analyse stop")
local r = MH.db.char.analyzer.lastTraining
check(r and r.damageDone == 1230, "analyzer damage = own SPELL_DAMAGE + SPELL_PERIODIC_DAMAGE, got " .. tostring(r and r.damageDone))
check(r.lbTicks == 1 and r.pyroCasts == 1 and r.lbApplications == 1, "analyzer LB ticks / Pyro / LB casts")
check(r.interrupts == 1 and r.counterspellUses == 1, "own interrupt counted once, got " .. tostring(r.interrupts))
check(r.damageTaken == 10000 and r.incomingDamage == 10000, "damage taken only from hits on me, got " .. tostring(r.damageTaken))

FireEvent("PLAYER_DEAD")
local hits = MH.db.char.analyzer.deathRecaps[1].hits
local blight, melee, foreign = false, false, false
for _, h in ipairs(hits) do
  if h.source == "Boss" and h.spell == BLIGHT and h.amount == 7000 then blight = true end
  if h.source == "Boss" and h.amount == 3000 and h.overkill == 250 then melee = true end
  if h.amount == 88888 or h.amount == 77777 or h.source == "Kahuchan" then foreign = true end
end
check(blight and melee, "death recap shows the boss spell and melee hit on me")
check(not foreign, "death recap ignores hits on others and my own damage")
before = #OUT
Slash("analyse death")
local shown = table.concat(OUT, "\n", before + 1)
check(shown:find(BLIGHT, 1, true) and shown:find("7000", 1, true) and shown:find("3000", 1, true), "death recap printout lists the hits")
INCOMBAT = false
FireEvent("PLAYER_REGEN_ENABLED")
OUT[#OUT + 1] = "COMBATLOG OK"
'''

# Options window (AceConfig validates the table) and profile switching.
OPTIONS = r'''
-- With a uiType, AceConfigRegistry validates the table and errors on a malformed option.
local o = LibStub("AceConfigRegistry-3.0"):GetOptionsTable("ClassHelper", "dialog", "MyLib-1.0")
check(type(o) == "table", "options table registered and valid")
local KR = ClassHelperFrame
o.args.rotation.set({ "rotation", "combustionLB" }, 8)
check(MH.db.profile.combustionLB == 8, "range option writes profile")
o.args.general.args.shown.set({ "general", "shown" }, false)
check(not KR.__shown and MH.db.profile.shown == false, "hide bar via options")
o.args.general.args.shown.set({ "general", "shown" }, true)
check(KR.__shown, "show bar via options")
o.args.rotation.args.useGloves.set({ "rotation", "useGloves" }, false)
check(not FRAMES.ClassHelperButton_fireball.__attr.macrotext:find("/use 10", 1, true), "gloves off rebuilds macros")
o.args.rotation.args.useGloves.set({ "rotation", "useGloves" }, true)
check(FRAMES.ClassHelperButton_fireball.__attr.macrotext:find("/use 10", 1, true), "gloves on rebuilds macros")
o.args.focusMagic.args.partner.set({ "focusMagic", "partner" }, " Anya ")
check(MH.db.char.focusMagicPartner == "Anya", "FM partner via options")
check(type(o.args.focusMagic.args.status.name()) == "string", "FM status text")
check(o.args.profiles ~= nil, "profiles page")

local own = MH.db:GetCurrentProfile()
MH.db:SetProfile("Raid")
check(MH.db.profile.combustionLB == 10, "new profile starts with defaults")
Slash("comb 4")
check(MH.db.profile.combustionLB == 4 and MH.db.profiles[own].combustionLB == 8, "addon follows the active profile")
MH.db:SetProfile(own)
check(MH.db.profile.combustionLB == 8, "back to own profile")
MH.db:CopyProfile("Raid")
check(MH.db.profile.combustionLB == 4, "copy profile")
check(MH.db.char.focusMagicPartner == "Anya", "character data unaffected by profiles")
OUT[#OUT + 1] = "OPTIONS OK"
'''

# Focus Magic picker: raid of 8, inspect, filters, target/partner/back, change in combat.
PICKER = r'''
RAID = {
  { name = "Kahuchan", class = "MAGE" },
  { name = "Anya", class = "MAGE" },
  { name = "Bheal", class = "PRIEST", talents = { 5, 51, 15 } },     -- holy
  { name = "Cshadow", class = "PRIEST", talents = { 13, 0, 58 } },   -- shadow
  { name = "Dresto", class = "DRUID", talents = { 0, 15, 56 } },     -- resto, already has FM from Anya
  { name = "Ehpala", class = "PALADIN", talents = { 51, 5, 15 }, range = false }, -- holy but out of range
  { name = "Fwar", class = "WARRIOR" },
  { name = "Gsham", class = "SHAMAN", talents = { 0, 0, 57 }, online = false },
}
AURAS.raid5 = { { "Focus Magic", 0, nil, 54646, "raid2" } }
INCOMBAT = false
if FRAMES.ClassHelperFMPicker then FRAMES.ClassHelperFMPicker:Hide() end -- the main scenario may have opened it
Slash("fm")
local P = FRAMES.ClassHelperFMPicker
check(P and P.__shown, "picker opens with /ch fm")
for i = 1, 40 do
  Tick(0.4)
  if INSPECT_PENDING then INSPECT_PENDING = false; FireEvent("INSPECT_TALENT_READY") end
end
local function rows()
  local t = {}
  for _, r in ipairs(P.rows) do if r.__shown then t[#t + 1] = r.name.__text .. " [" .. r.info.__text .. "]" end end
  return t
end
local function dump(label) OUT[#OUT + 1] = "ROWS " .. label .. ": " .. table.concat(rows(), " | ") end
local function shownNames() local t = {}; for _, r in ipairs(P.rows) do if r.__shown then t[#t + 1] = r.name.__text end end; return table.concat(t, ",") end
dump("all")
check(shownNames() == "Anya,Bheal,Cshadow,Dresto,Ehpala,Fwar,Gsham", "all members except me, alphabetical: " .. shownNames())
-- healing classes that are online and in range: Bheal, Cshadow, Dresto
check(INSPECT_COUNT == 3, "inspected healing classes in range, got " .. INSPECT_COUNT)

local function setFilter(name, on)
  local cb = FRAMES[name]; cb:SetChecked(on); cb.__scripts.OnClick(cb)
end
setFilter("ClassHelperFMFilterHealers", true); dump("healers")
-- Bheal healer; Ehpala/Gsham unknown (shown as Healer?); Cshadow is shadow; Dresto already has FM
check(shownNames() == "Bheal,Ehpala,Gsham", "healers without FM: " .. shownNames())
setFilter("ClassHelperFMFilterHealers", false); setFilter("ClassHelperFMFilterMages", true); dump("mages")
check(shownNames() == "Anya", "only mages: " .. shownNames())
setFilter("ClassHelperFMFilterMages", false)

local C = MH.db.char
local function rowFor(name) for _, r in ipairs(P.rows) do if r.__shown and r.entryName == name then return r end end end
local function fmMacro() return FRAMES.ClassHelperBuff_fmout.__attr.macrotext end
rowFor("Anya").partnerButton.__scripts.OnClick()
check(C.focusMagicPartner == "Anya" and fmMacro():find("/targetexact Anya", 1, true), "partner Anya set and used by FM OUT")
rowFor("Bheal").targetButton.__scripts.OnClick()
check(C.focusMagicTarget == "Bheal" and C.focusMagicPartner == "Anya", "temporary target keeps partner")
check(fmMacro():find("/targetexact Bheal", 1, true), "FM OUT now targets Bheal")
OUT[#OUT + 1] = "LABEL " .. FRAMES.ClassHelperBuffBar.fmTargetText.__text
OUT[#OUT + 1] = "STATUS " .. P.status.__text
P.backButton.__scripts.OnClick()
check(C.focusMagicTarget == "Anya" and fmMacro():find("/targetexact Anya", 1, true), "back to partner")

-- in combat: secure button keeps the old target until combat ends
INCOMBAT = true
rowFor("Bheal").targetButton.__scripts.OnClick()
check(fmMacro():find("/targetexact Anya", 1, true), "macro unchanged in combat")
OUT[#OUT + 1] = "STATUS-COMBAT " .. P.status.__text
INCOMBAT = false
FireEvent("PLAYER_REGEN_ENABLED")
check(fmMacro():find("/targetexact Bheal", 1, true), "macro applied after combat")
OUT[#OUT + 1] = "PICKER OK"
'''

# Molten Armor with the T9 2-piece bonus: equip from bags by ID, cast, swap back, colors.
T9 = r'''
local B = FRAMES.ClassHelperBuff_armor
local de = GetLocale() == "deDE"
local L_T9_ON, L_T9_CAST, L_ARMOR = de and "T9 an" or "T9 on", de and "Casten" or "Cast", de and "Rüstung" or "Armor"
local MOLTEN = GetSpellInfo(43046)
local T10 = { [1] = "|cffa335ee|Hitem:51281:0:0:0:0:0:0:0|h[T10 Head]|h|r", [3] = "|Hitem:51284|h[T10 Shoulders]|h",
              [5] = "|Hitem:51283|h[T10 Robe]|h", [7] = "|Hitem:51282:3719:0:0:0|h[T10 Legs heroic]|h", [10] = "|Hitem:51280|h[T10 Gloves]|h" }
local function reset()
  INCOMBAT = false; AURAS.player = {}; CASTS = {}
  EQUIPPED = {}; for s, l in pairs(T10) do EQUIPPED[s] = l end
  BAGS = { [0] = { "|Hitem:47760|h[Khadgar's Leggings of Triumph]|h", "|Hitem:12345|h[Junk]|h", "|Hitem:47753|h[Khadgar's Gauntlets of Triumph]|h" } }
  wipe(MH.db.char.moltenSwap); MH.db.char.moltenBonus = nil; MH.db.char.moltenRestorePending = false
  Tick(0.6)
end
-- a secure click: PreClick, the action the attributes describe, PostClick
local function click()
  if B.__scripts.PreClick then B.__scripts.PreClick(B, "LeftButton") end
  if B.__attr.type == "spell" then CASTS[#CASTS + 1] = B.__attr.spell end
  if B.__scripts.PostClick then B.__scripts.PostClick(B, "LeftButton") end
  Tick(0.6); Tick(0.6); Tick(0.6)
end
local function state() return B.text.__text .. " " .. B.timer.__text end
local function itemAt(slot) return tonumber((EQUIPPED[slot] or ""):match("item:(%d+)")) end

reset()
check(B.text.__text == L_T9_ON, "blue state before the swap: " .. state())
OUT[#OUT + 1] = "T9 start: " .. state()
click()
check(#CASTS == 0, "click 1 does not cast")
check(itemAt(7) == 47760 and itemAt(10) == 47753 and itemAt(1) == 51281, "click 1 equips T9 legs + hands only")
check(B.text.__text == L_T9_CAST and B.__attr.type == "spell", "orange state, cast action restored: " .. state())
OUT[#OUT + 1] = "T9 after click 1: " .. state()
click()
check(#CASTS == 1 and CASTS[1] == MOLTEN, "click 2 casts Molten Armor")
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", MOLTEN)
check(EQUIPPED[7] == T10[7] and EQUIPPED[10] == T10[10], "exact original items back (heroic legs with enchant)")
Tick(0.6); Tick(0.6) -- VerifyRestore checks the slots one second after the restore
check(next(MH.db.char.moltenSwap) == nil and MH.db.char.moltenBonus == true, "swap cleared after verification, bonus remembered")
AURAS.player = { { MOLTEN, 0, GetTime() + 1800, 43046 } }; Tick(0.6)
check(B.text.__text == L_ARMOR, "green state with bonus: " .. state())
OUT[#OUT + 1] = "T9 with bonus: " .. state()

-- buff without bonus: cast while wearing no T9
reset(); MH.db.profile.moltenT9 = false; click()
check(#CASTS == 1 and itemAt(7) == 51282, "option off: casts without swapping")
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", MOLTEN)
check(MH.db.char.moltenBonus == false, "cast without T9 is remembered as no bonus")
MH.db.profile.moltenT9 = true

-- in combat the button only casts
reset(); INCOMBAT = true; click()
check(#CASTS == 1 and itemAt(7) == 51282, "in combat: cast only, no swap")
INCOMBAT = false

-- fewer than 2 T9: grey, click casts without bonus
reset(); BAGS = { [0] = { "|Hitem:47760|h[Khadgar's Leggings of Triumph]|h" } }; Tick(0.6)
check(B.timer.__text == "1/2", "missing state shows 1/2: " .. state())
click()
check(#CASTS == 1, "not enough T9: plain cast")

-- one T9 piece already worn: only one more is swapped in
reset(); EQUIPPED[1] = "|Hitem:47761|h[Khadgar's Hood of Triumph]|h"; click()
check(#CASTS == 0 and itemAt(7) == 47760 and itemAt(10) == 51280, "only the missing second piece is equipped")
check(MH.db.char.moltenSwap[1] == nil and MH.db.char.moltenSwap[7].orig == T10[7], "worn T9 is not part of the swap")
-- review fixes ---------------------------------------------------------------
local function fill() return B.status.__vc end
local function isRed(c) return c and c[1] > 0.9 and c[2] < 0.1 and c[3] < 0.1 end
-- missing buff is red (fill) whatever the T9 step
reset()
check(isRed(fill()) and B.timer.__text == "!", "missing buff: red fill, '!' (" .. state() .. ")")
check(B.border.__vc[3] > 0.9, "border shows the T9 step (blue)")

-- fast double click: the second click inside the settle time does neither equip nor cast
reset()
B.__scripts.PreClick(B); if B.__attr.type == "spell" then CASTS[#CASTS + 1] = 1 end; B.__scripts.PostClick(B)
local equips = EQUIP_COUNT
B.__scripts.PreClick(B); if B.__attr.type == "spell" then CASTS[#CASTS + 1] = 1 end; B.__scripts.PostClick(B)
check(#CASTS == 0 and EQUIP_COUNT == equips, "double click is ignored while the server equips")
Tick(0.6); Tick(0.6); Tick(0.6)
check(B.text.__text == L_T9_CAST, "after the settle time the button says cast")

-- aborted click 1 + manual swap back + much later cast from the action bar: nothing old comes back
reset(); click()
EquipItemByName(T10[7], 7); EquipItemByName(T10[10], 10)                     -- player swaps back by hand
BAGS[0][5] = "|Hitem:51999|h[New Legs]|h"; EquipItemByName("|Hitem:51999|h", 7) -- and upgrades the legs
SetNow(GetTime() + 900); Tick(0.6)
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", MOLTEN)                       -- cast from the action bar, 15 min later
Tick(0.6); Tick(0.6)
check(itemAt(7) == 51999 and next(MH.db.char.moltenSwap) == nil, "stale swap forgotten, new legs stay on")

-- click 1 while the buff is up (rebuff): the button must show the step
reset(); AURAS.player = { { MOLTEN, 0, GetTime() + 600, 43046 } }; Tick(0.6)
check(B.text.__text == L_ARMOR, "buff up without T9: armor label")
click()
check(B.text.__text == L_T9_CAST, "rebuff: after click 1 the button says cast (" .. state() .. ")")

-- option off + buff up: plain green, no promise of a swap
reset(); MH.db.profile.moltenT9 = false; AURAS.player = { { MOLTEN, 0, GetTime() + 600, 43046 } }; Tick(0.6)
check(B.status.__vc[2] > 0.9 and B.status.__vc[1] < 0.2, "option off: active armor is green")
MH.db.profile.moltenT9 = true

-- cast in combat with T9 on: gear comes back after combat (flag saved for reloads)
reset(); click(); INCOMBAT = true
click()
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", MOLTEN)
check(itemAt(7) == 47760 and MH.db.char.moltenRestorePending == true, "in combat the T9 stays on, restore pending (saved)")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); Tick(0.6); Tick(0.6)
check(EQUIPPED[7] == T10[7] and EQUIPPED[10] == T10[10] and not MH.db.char.moltenRestorePending, "restored after combat")

-- original item sold in the meantime: message, T9 stays, no endless retries
reset(); click()
for i = 1, 16 do if BAGS[0][i] == T10[7] then BAGS[0][i] = nil end end
local before = #OUT
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", MOLTEN); Tick(0.6); Tick(0.6); Tick(0.6)
check(itemAt(7) == 47760 and EQUIPPED[10] == T10[10], "sold legs: T9 legs stay, gloves come back")
check(#OUT > before and next(MH.db.char.moltenSwap) == nil, "sold item reported, swap cleared")

-- a restore the server ignores is retried and then reported
reset(); click()
local realEquip = EquipItemByName
EquipItemByName = function() EQUIP_COUNT = (EQUIP_COUNT or 0) + 1 end -- server drops every request
before = #OUT
local tries = EQUIP_COUNT
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", MOLTEN)
for i = 1, 10 do Tick(0.6) end
EquipItemByName = realEquip
check(EQUIP_COUNT - tries == 6 and #OUT > before and next(MH.db.char.moltenSwap) == nil, "failed restore tried 3x, then reported")

-- click 1 before the pull, cast in combat, fight longer than 10 minutes: gear still comes back
reset(); click(); INCOMBAT = true; click()
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", MOLTEN)
SetNow(GetTime() + 900); Tick(0.6)
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); Tick(0.6); Tick(0.6)
check(EQUIPPED[7] == T10[7] and EQUIPPED[10] == T10[10], "long fight: restored after combat")

-- new click 1 right after a cast: the old restore check must not take the new T9 off again
reset(); click(); click()
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", MOLTEN)               -- restore sent, check scheduled
AURAS.player = { { MOLTEN, 0, GetTime() + 1800, 43046 } }
B.__scripts.PreClick(B); B.__scripts.PostClick(B)                      -- immediate new click 1
for i = 1, 5 do Tick(0.6) end
check(itemAt(7) == 47760 and itemAt(10) == 47753, "new swap survives the old restore check")

Slash("t9")
OUT[#OUT + 1] = "T9 OK"
'''

# Color themes: panels, titles, labels and MF SET follow the theme; signal colors stay.
THEMES = r'''
local KR = ClassHelperFrame
local function rgb(t) return string.format("%.2f,%.2f,%.2f", t[1], t[2], t[3]) end
check(MH.db.profile.theme == "standard" and rgb(KR.bg.__rgba) == "0.00,0.00,0.00" and KR.bg.__rgba[4] == 0.35, "standard look unchanged")
check(not KR.themeStripe.__shown, "no stripe in standard")
Slash("theme rosa")
check(MH.db.profile.theme == "pink", "/ch theme rosa")
check(rgb(KR.bg.__rgba) == "0.13,0.03,0.10" and KR.bg.__rgba[4] == 0.55, "bar background pink, more opaque")
check(KR.themeStripe.__shown and rgb(KR.themeStripe.__vc) == "1.00,0.42,0.74", "pink accent stripe")
check(rgb(FRAMES.ClassHelperBuffBar.title.__tc) == "1.00,0.62,0.86", "buff bar title pink")
check(rgb(FRAMES.ClassHelperBuff_FMSet.bg.__vc) == "0.58,0.10,0.40", "MF SET button pink")
check(rgb(FRAMES.ClassHelperAnalyzerWindow.bg.__rgba) == "0.13,0.03,0.10" and FRAMES.ClassHelperAnalyzerWindow.bg.__rgba[4] == 0.78, "analyzer window keeps its alpha")
Tick(0.15)
check(rgb(FRAMES.ClassHelperButton_pyro.text.__tc) == "1.00,0.84,0.94", "button labels use theme text color")
-- signal colors are independent of the theme
local s = FRAMES.ClassHelperBuff_flask.status.__vc
Slash("theme red"); Tick(0.15)
check(rgb(FRAMES.ClassHelperBuff_flask.status.__vc) == rgb(s), "signal color unchanged by theme")
check(rgb(KR.themeStripe.__vc) == "0.80,0.24,0.38", "red theme uses the wine accent")
local o = LibStub("AceConfigRegistry-3.0"):GetOptionsTable("ClassHelper", "dialog", "MyLib-1.0")
o.args.general.args.theme.set({ "general", "theme" }, "blue")
check(rgb(KR.bg.__rgba) == "0.02,0.06,0.16", "theme via options")
Slash("fm"); local P = FRAMES.ClassHelperFMPicker
check(rgb(P.bg.__rgba) == "0.02,0.06,0.16" and rgb(P.title.__tc) == "0.55,0.80,1.00", "picker created later gets the theme")
P:Hide()
MH.db:SetProfile("Themes"); check(rgb(KR.bg.__rgba) == "0.00,0.00,0.00", "profile switch applies its theme")
Slash("theme bogus")
OUT[#OUT + 1] = "THEMES OK"
'''

# Flask choice: auto by class/spec, fixed flask, any flask; matched by buff ID.
FLASK = r'''
local F = FRAMES.ClassHelperBuff_flask
local C = MH.db.char
local function active() Tick(0.15); return F.timer.__text ~= "!" end
local function useFlask(buffId) AURAS.player = { { GetSpellInfo(buffId) or "Flask", 0, GetTime() + 3600, buffId } } end
check(C.flask == "auto", "default flask choice is auto")
useFlask(53755)
check(active(), "mage: Frost Wyrm counts in auto")
useFlask(53760)
check(not active(), "mage: Endless Rage does not count")
Slash("flask rage")
check(C.flask == "endlessrage" and active(), "fixed choice Endless Rage")
Slash("flask any"); useFlask(62380)
check(active(), "any flask counts (resistance)")
Slash("flask auto")
PLAYER_CLASS, PLAYER_TALENTS = "WARRIOR", { 0, 5, 56 }; Slash("flask auto")
useFlask(53758)
check(active(), "protection warrior: Stoneblood in auto")
PLAYER_CLASS, PLAYER_TALENTS = "PALADIN", { 51, 5, 15 }; Slash("flask auto"); useFlask(53755)
check(active(), "holy paladin: Frost Wyrm in auto")
check(tostring(F.icon.__tex):find("item46376", 1, true), "icon follows the expected flask: " .. tostring(F.icon.__tex))
local o = LibStub("AceConfigRegistry-3.0"):GetOptionsTable("ClassHelper", "dialog", "MyLib-1.0")
check(o.args.general.args.flask.values().stoneblood ~= nil, "options list the flasks")
o.args.general.args.flask.set({ "general", "flask" }, "stoneblood")
check(C.flask == "stoneblood", "flask via options")
Slash("flask"); Slash("flask auto")
-- tanks by form: death knight in Frost Presence, druid in Bear Form -> Stoneblood
PLAYER_CLASS, PLAYER_TALENTS, PLAYER_FORM = "DEATHKNIGHT", { 0, 51, 20 }, 48263; Slash("flask auto"); useFlask(53758)
check(active(), "death knight in Frost Presence: Stoneblood")
PLAYER_FORM = nil; Slash("flask auto"); useFlask(53760)
check(active(), "death knight without Frost Presence: Endless Rage")
PLAYER_CLASS, PLAYER_TALENTS, PLAYER_FORM = "DRUID", { 0, 56, 15 }, 9634; Slash("flask auto"); useFlask(53758)
check(active(), "druid in Dire Bear Form: Stoneblood")
-- an invalid saved value falls back to auto in the options
C.flask = "bogus"
check(o.args.general.args.flask.get() == "auto", "invalid flask value shows as auto")
C.flask = "auto"
PLAYER_CLASS, PLAYER_TALENTS, PLAYER_FORM, AURAS.player = nil, nil, nil, {}
OUT[#OUT + 1] = "FLASK OK"
'''

# T10 links not readable at login: the count cached as 0 is dropped once 5 s after login.
T10LOGIN = r'''
local function reco() return FRAMES.ClassHelperOneButton.currentKey end
PLAYER_TALENTS = { 57, 3, 11 }; FireEvent("PLAYER_TALENT_UPDATE")
INCOMBAT, TARGETNAME, EQUIPPED = true, "Dummy", {}
Tick(0.15); Tick(0.15)
check(reco() == "pom", "login: no T10 pieces readable yet (" .. tostring(reco()) .. ")")
EQUIPPED = { [1] = "|Hitem:51281|h[x]|h", [3] = "|Hitem:51155|h[x]|h", [5] = "|Hitem:50278|h[x]|h", [7] = "|Hitem:51282|h[x]|h" }
for i = 1, 34 do Tick(0.15) end   -- links arrive without UNIT_INVENTORY_CHANGED; past the 5 s timer
check(reco() == "mirror", "T10 recounted 5 s after login (" .. tostring(reco()) .. ")")
INCOMBAT, TARGETNAME, EQUIPPED, PLAYER_TALENTS = false, nil, {}, nil
FireEvent("UNIT_INVENTORY_CHANGED", "player"); FireEvent("PLAYER_TALENT_UPDATE"); Tick(0.15)
check(FRAMES.ClassHelperButton_lb.__shown, "back to Fire after the login check")
OUT[#OUT + 1] = "T10LOGIN OK"
'''

# Arcane rotation: auto mode by talents, button set, cooldowns, gem/Evocation, Missile Barrage,
# burn vs conserve (mana threshold and time-to-die estimate), movement, switching back to Fire.
ARCANE = r'''
local KR = ClassHelperFrame
local de = GetLocale() == "deDE"
local function upd(n) for i = 1, (n or 8) do Tick(0.15) end end   -- 1.2 s: burn/conserve is re-decided every second
local function reco() return FRAMES.ClassHelperOneButton.currentKey end
local function shown(k) return FRAMES["ClassHelperButton_" .. k].__shown end
local function macro(k) return FRAMES["ClassHelperButton_" .. k].__attr.macrotext end
local function S(id) return (GetSpellInfo(id)) end
local AP, POM, MI, IV, EVO, BARR = S(12042), S(12043), S(55342), S(12472), S(12051), S(44781)
local function state(mana, stacks)
  PLAYER_MANA = mana
  DEBUFFS.player = stacks > 0 and { { S(36032), stacks, nil, 36032 } } or {}
end
local function drain(hpPerSec, seconds, o)   -- o: boss = boss1-4 %/s, mana = mana/s lost,
  o = o or {}                                 -- gains = { { mana, every s }, ... } external mana
  local recos = {}
  for i = 1, seconds / 0.15 do
    TARGET_HP = TARGET_HP - hpPerSec * 0.15
    if o.boss then for _, b in pairs(BOSSES) do b.hp = b.hp - o.boss * 0.15 end end
    if o.mana then PLAYER_MANA = PLAYER_MANA - o.mana * 0.15 end
    for _, g in ipairs(o.gains or {}) do
      if i % math.floor(g[2] / 0.15 + 0.5) == 0 then PLAYER_MANA = math.min(PLAYER_MANA + g[1], PLAYER_MANA_MAX) end
    end
    Tick(0.15)
    if recos[#recos] ~= reco() then recos[#recos + 1] = reco() end
  end
  return #recos - 1   -- number of recommendation changes
end
local function debug() return KR.debugInfo.__text end
local function btnState(k) return FRAMES["ClassHelperButton_" .. k].state end
local function newFight()
  INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd(1)
  INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
end
local UNSURE = de and "unsicher" or "unreliable"

INCOMBAT, MOVING, AURAS.player, TARGETNAME, TARGET_HP = false, false, {}, "Dummy", 100
PLAYER_CLASS, PLAYER_FORM, EQUIPPED, BAGS = nil, nil, {}, { [0] = { "|Hitem:33312|h[Mana Sapphire]|h" } }
KNOWN[12472] = false
check(MH.db.profile.rotationMode == "auto" and shown("lb") and not shown("ab"), "no talents: Fire")
PLAYER_TALENTS = { 57, 3, 11 }
FireEvent("PLAYER_TALENT_UPDATE"); upd()
for _, k in ipairs({ "ab", "am", "abarr", "ap", "pom", "mirror", "evo", "gem", "fb_move", "ice", "invis", "stop" }) do check(shown(k), "Arcane button shown: " .. k) end
for _, k in ipairs({ "lb", "pyro", "fireball", "comb", "cd" }) do check(not shown(k), "Fire button hidden: " .. k) end
check(not macro("ap"):find(IV, 1, true), "no Icy Veins in the AP macro while unknown")
check(macro("gem"):find("/use item:33312", 1, true), "gem button uses the Mana Sapphire")
KNOWN[12472] = nil; FireEvent("PLAYER_TALENT_UPDATE")
check(macro("ap"):find("/cast " .. IV, 1, true), "Icy Veins joins the AP macro once known")

-- cooldowns as soon as ready (in combat with a target)
local holder, anchor = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
local sec = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
sec:SetParent(holder); sec:SetPoint("LEFT", anchor, "RIGHT")
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); state(30000, 0); upd()
-- the stub blocks protected frames in combat like the client (every scenario must avoid it)
check(not pcall(FRAMES.ClassHelperButton_ab.Hide, FRAMES.ClassHelperButton_ab), "stub: secure button Hide() blocked in combat")
check(not pcall(KR.SetWidth, KR, 100), "stub: main bar SetWidth() blocked in combat")
check(not pcall(KR.SetHeight, KR, 50), "stub: main bar SetHeight() blocked in combat")
check(not pcall(KR.SetScale, KR, 1.2), "stub: main bar SetScale() blocked in combat")
check(not pcall(holder.Hide, holder), "stub: a frame a secure button was parented to later is protected")
check(not pcall(anchor.SetPoint, anchor, "CENTER"), "stub: a frame a secure button is anchored to is protected")
check(reco() == "pom", "Presence of Mind first: " .. tostring(reco()))
COOLDOWNS[POM] = 100; upd(); check(reco() == "ap", "then Arcane Power")
COOLDOWNS[AP] = 100; upd(); check(reco() == "ap", "AP on CD, Icy Veins ready: AP button (macro casts both)")
check(btnState("ap") == "urgent", "AP on CD, Icy Veins ready: the button shows usable, not blue: " .. tostring(btnState("ap")))
COOLDOWNS[IV] = 100; upd(); check(reco() == "mirror", "then Mirror Image")
COOLDOWNS[MI] = 1.2; upd()   -- only the GCD runs on Mirror Image
check(reco() == "mirror", "Mirror Image stays recommended during the GCD: " .. tostring(reco()))
check(btnState("mirror") == "prep", "... but the button is not shown as clickable during the GCD")
COOLDOWNS[MI] = nil
-- right after the cast the client briefly reports only the GCD: no re-recommendation
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", MI); COOLDOWNS[MI] = 1.4; upd(3)
check(reco() ~= "mirror", "Mirror Image not re-recommended right after its cast (" .. tostring(reco()) .. ")")
COOLDOWNS[MI] = 180; upd(); check(reco() ~= "mirror", "Mirror Image on its real cooldown")
COOLDOWNS[MI] = nil; upd(); check(reco() == "mirror", "Mirror Image again once ready")
COOLDOWNS[POM], COOLDOWNS[AP] = nil, nil
EQUIPPED = { [1] = "|Hitem:51281|h[x]|h", [3] = "|Hitem:51155|h[x]|h", [5] = "|Hitem:50278|h[x]|h", [7] = "|Hitem:51282|h[x]|h" }
upd(); check(reco() == "pom", "T10 count is cached until UNIT_INVENTORY_CHANGED")
FireEvent("UNIT_INVENTORY_CHANGED", "player"); upd()
check(reco() == "mirror", "T10 4-piece: Mirror Image before PoM/AP")
EQUIPPED = { [1] = "|Hitem:51715|h[x]|h", [3] = "|Hitem:51712|h[x]|h", [5] = "|Hitem:51713|h[x]|h", [7] = "|Hitem:51714|h[x]|h" }
FireEvent("UNIT_INVENTORY_CHANGED", "player"); upd()
check(reco() == "mirror", "T10 4-piece from the 51712-51716 Bloodmage set")
EQUIPPED = {}; FireEvent("UNIT_INVENTORY_CHANGED", "player")
for _, n in ipairs({ AP, POM, MI, IV, EVO }) do COOLDOWNS[n] = 100 end

-- burn/conserve by mana threshold
Slash("burn mana 35")
check(MH.db.profile.arcaneBurnMode == "mana" and MH.db.profile.arcaneBurnMana == 35, "/ch burn mana 35")
state(30000, 0); upd(); check(reco() == "ab", "full mana: Arcane Blast")
state(30000, 4); upd(); check(reco() == "ab", "burn: Arcane Blast also at 4 stacks")
AURAS.player = { { S(44401), 0, nil, 44401 } }; upd()
check(reco() == "am", "Missile Barrage: Arcane Missiles"); AURAS.player = {}
ITEM_COOLDOWNS[33312] = 60
state(9900, 3); upd(); check(reco() == "am", "conserve (33% < 35%): 3 stacks -> Arcane Missiles")
state(9900, 2); upd(); check(reco() == "ab", "conserve: Arcane Blast up to 3 stacks")
state(11100, 3); upd(); check(reco() == "am", "hysteresis: 37% is not enough to burn again")
state(12000, 3); upd(); check(reco() == "ab", "40%: burn again")

-- Presence of Mind only while burning; burst buffs always burn (in mana mode too)
COOLDOWNS[POM] = nil
state(9900, 2); upd(); check(reco() == "ab", "conserve: no Presence of Mind (" .. tostring(reco()) .. ")")
state(9900, 3); upd(); check(reco() == "am", "conserve: still no PoM")
state(12000, 3); upd(); check(reco() == "pom", "burn: Presence of Mind")
COOLDOWNS[POM] = 100
for _, buff in ipairs({ { S(12042), 12042 }, { S(32182), 32182 }, { "Kampfrausch", 2825 }, { "Quad Core", 70747 } }) do
  AURAS.player = { { buff[1], 0, nil, buff[2] } }
  state(6000, 3); upd(); check(reco() == "ab", "burst buff " .. buff[2] .. ": burn at 20% mana")
end
AURAS.player = {}; state(9900, 3); upd(); check(reco() == "am", "burst buff gone: conserve again")

-- Mana Gem only when the missing mana >= its yield; Evocation below 30% without stacks
ITEM_COOLDOWNS[33312] = nil
state(27000, 0); upd(); check(reco() == "ab", "3000 missing: no gem yet")
state(26000, 0); upd(); check(reco() == "gem", "4000 missing: Mana Gem")
ITEM_CHARGES[33312] = 0; upd(); check(reco() ~= "gem", "gem with 0 charges left: not recommended (" .. tostring(reco()) .. ")")
ITEM_CHARGES[33312] = nil
ITEM_COOLDOWNS[33312] = 60; COOLDOWNS[EVO] = nil
state(6000, 2); upd(); check(reco() == "abarr", "20% with stacks: drop them with Arcane Barrage first")
state(6000, 0); upd(); check(reco() == "evo", "20% without stacks: Evocation")
COOLDOWNS[EVO] = 1.0; upd(); check(reco() == "evo", "Evocation stays recommended during the GCD")
COOLDOWNS[EVO] = nil; ITEM_COOLDOWNS[33312] = nil
INCOMBAT = false; state(6000, 0); upd()
check(reco() ~= "evo" and reco() ~= "gem", "out of combat: no Evocation or Mana Gem (" .. tostring(reco()) .. ")")
INCOMBAT = true; ITEM_COOLDOWNS[33312] = 60
COOLDOWNS[EVO] = 100

-- moving
local FB = S(42873)
MOVING = true; state(20000, 0); upd(); check(reco() == "abarr", "moving: Arcane Barrage")
COOLDOWNS[BARR] = 2; upd(); check(reco() == "fb_move", "moving, Barrage on CD: Fire Blast")
COOLDOWNS[FB] = 5; upd(); check(reco() == "abarr" and KR.info.__text:find("CD 2", 1, true), "moving, both on CD: Barrage CD")
KNOWN[44781] = false; upd()
check(reco() ~= "abarr" and not KR.info.__text:find("999", 1, true), "moving without Arcane Barrage, Fire Blast on CD: no move hint (" .. KR.info.__text .. ")")
COOLDOWNS[FB] = nil; upd(); check(reco() == "fb_move", "moving without Arcane Barrage: Fire Blast")
KNOWN[44781], COOLDOWNS[BARR], NOTARGET = nil, nil, true; COOLDOWNS[FB] = 5; upd()
check(reco() ~= "abarr", "moving without a target: no Arcane Barrage (" .. tostring(reco()) .. ")")
-- moving without any instant: no cast at all (never Evocation, Missiles or Blast), only a hint
KNOWN[44781], NOTARGET, COOLDOWNS[EVO] = false, nil, nil
AURAS.player = { { S(44401), 0, nil, 44401 } }; state(6000, 0); upd()
check(reco() == nil and FRAMES.ClassHelperOneButton.dynamicMacroText == nil, "moving without instants: no cast recommendation (" .. tostring(reco()) .. ")")
check(btnState("evo") == "normal" and btnState("am") == "normal" and btnState("ab") == "normal", "moving without instants: no cast button lit")
check(KR.info.__text:find(de and "Bewegung" or "Moving", 1, true), "moving without instants: move hint (" .. KR.info.__text .. ")")
AURAS.player = { { S(12043), 0, nil, 12043 } }; upd()
check(reco() == "ab", "moving with Presence of Mind up: instant Arcane Blast (" .. tostring(reco()) .. ")")
AURAS.player, KNOWN[44781], COOLDOWNS[EVO] = {}, nil, 100
MOVING = false; state(20000, 0); upd()
check(reco() == "ab" and FRAMES.ClassHelperOneButton.dynamicMacroText ~= nil, "standing again: one-button back")
MOVING, COOLDOWNS[FB], NOTARGET = false, nil, nil
OUT[#OUT + 1] = "ARCANE INFO " .. KR.info.__text

-- fight report in the Arcane rotation: no Fireball rating
local mark = #OUT
Slash("report")
local report = table.concat(OUT, "\n", mark + 1)
check(report:find(de and "keine Feuerball-Wertung" or "no Fireball rating", 1, true), "Arcane fight report: " .. report)
check(not report:find("FB/min", 1, true) and not report:find(de and "Feuerbälle/min" or "Fireballs/min", 1, true), "Arcane fight report has no Fireball rating")
check(not report:find("LB", 1, true) and not report:find("Combustion", 1, true), "Arcane fight report has no Fire LB/Combustion line")
check(report:find(de and "Spiegelbilder" or "Mirror Images", 1, true), "Arcane fight report: Mirror Image/Ice Block line")

-- burn auto (owner's rule): burst buff, or mana >= threshold, or a reliable estimate says the
-- mana lasts until the boss dies. Every case starts a fresh fight (the drain is measured per fight).
-- Evocation 4 min, gem in the bags: restore spread ~75 + ~29 mana/s; model drain ~215 mana/s.
Slash("burn auto"); Slash("debug on")
check(MH.db.profile.arcaneBurnMode == "auto" and MH.db.profile.arcaneBurnMana == 35, "/ch burn auto keeps the threshold")
COOLDOWNS[EVO] = 240

newFight(); TARGETNAME, TARGET_HP = "Long boss", 100; state(30000, 3); upd(4)
check(reco() == "ab" and debug():find(UNSURE, 1, true), "new target, estimate unreliable, full mana: burn (" .. debug() .. ")")
drain(0.1, 8)   -- ~1000 s to live: the mana can't last, but it is above the threshold
check(reco() == "ab" and debug():find("TTD", 1, true), "full mana on a very long fight: burn (" .. debug() .. ")")
OUT[#OUT + 1] = "ARCANE DEBUG " .. debug()

newFight(); TARGETNAME, TARGET_HP = "Fast boss", 60; state(9000, 3); upd(8)   -- 30% < 35%
check(reco() == "am", "below the threshold, estimate unreliable: conserve")
drain(5, 6)     -- dies in ~6 s, 9000 mana last ~80 s
check(reco() == "ab" and debug():find("TTD", 1, true), "below the threshold, short reliable TTD: burn (" .. debug() .. ")")
OUT[#OUT + 1] = "ARCANE DEBUG " .. debug()
-- immune phase: the estimate becomes unreliable; the last decision holds (no flip-flop), then
-- after BURN_HOLD (15 s) the mana rule alone decides
local changes = drain(0, 12)
check(changes == 0 and reco() == "ab" and debug():find(UNSURE, 1, true), "unreliable: keeps burning, no flip (" .. changes .. " changes, " .. debug() .. ")")
changes = drain(0, 10)
check(changes == 1 and reco() == "am", "after the hold: the mana rule, one single switch (" .. changes .. ", " .. debug() .. ")")

newFight(); TARGETNAME, TARGET_HP = "Slow boss", 60; state(9000, 3); upd(2)
drain(0.2, 8)   -- ~290 s to live, the mana lasts ~80 s
check(reco() == "am", "below the threshold, long TTD: conserve (" .. debug() .. ")")
OUT[#OUT + 1] = "ARCANE DEBUG " .. debug()
changes = drain(0, 8)
check(changes == 0 and reco() == "am" and debug():find(UNSURE, 1, true), "below the threshold, unreliable: keeps conserving (" .. debug() .. ")")

-- realistic projection: 50% mana, 2-minute kill, threshold 60%: the old "every Arcane Blast at
-- 4 stacks" model (~730 mana/s, 20 s) conserved; the Missile Barrage cycle (~110 mana/s net) burns
Slash("burn auto 60")
newFight(); TARGETNAME, TARGET_HP = "Two-minute boss", 60; state(15000, 3); upd(2)
check(reco() == "am", "50% < 60%, no estimate yet: conserve")
drain(0.5, 8)   -- ~110 s to live
check(reco() == "ab" and debug():find(de and "Modell" or "model", 1, true), "2-min kill at 50% mana: burn on the model (" .. debug() .. ")")
OUT[#OUT + 1] = "ARCANE DEBUG " .. debug()
-- measured drain replaces the model after 20 s of burning (here 600 mana/s, much more than the model)
Slash("burn auto 35")
newFight(); TARGETNAME, TARGET_HP = "Measured boss", 100; state(30000, 0); upd(2)
drain(0.1, 24, { mana = 600 })
local rate = tonumber(debug():match("(%d+) [Mm]ana/s"))
check(debug():find(de and "gemessen" or "measured", 1, true) and rate and rate > 550 and rate < 650, "measured drain ~600 mana/s: " .. debug())
-- Arcane Power does not distort the measurement
AURAS.player = { { S(12042), 0, nil, 12042 } }
drain(0.1, 6, { mana = 2000 })
rate = tonumber(debug():match("(%d+) [Mm]ana/s"))
check(rate and rate < 650, "Arcane Power time is not measured: " .. debug())
AURAS.player = {}
-- external mana (Mana Tide ~1800 every 3 s, Hymn of Hope ~900 every 2 s) during the burn: gains
-- are not negative drain, so below the threshold the mana doesn't "last forever" (burn until OOM)
local MEASURED = de and "gemessen" or "measured"
newFight(); TARGETNAME, TARGET_HP = "Tide boss", 100; state(15000, 0); upd(2)
drain(0.1, 24, { mana = 300, gains = { { 1800, 3 }, { 900, 2 } } })
rate = tonumber(debug():match("(%d+) [Mm]ana/s"))
check(debug():find(MEASURED, 1, true) and rate and rate > 250, "Mana Tide/Hymn during the burn: drain stays ~300 mana/s: " .. debug())
state(9000, 3); drain(0.1, 3)
check(reco() == "am", "below the threshold after Mana Tide/Hymn: conserve, no burn until OOM (" .. debug() .. ")")
-- a measured drain far below the model is floored at half the gross model (~107 mana/s)
newFight(); TARGETNAME, TARGET_HP = "Floor boss", 100; state(30000, 0); upd(2)
drain(0.1, 24, { mana = 20 })
rate = tonumber(debug():match("(%d+) [Mm]ana/s"))
check(debug():find(MEASURED, 1, true) and rate and rate >= 100, "measured drain floored at half the model: " .. debug())

-- Blood Prince Council: switching the target among boss1-3 keeps the samples and the decision
newFight(); BOSSES = { boss1 = { name = "Valanar", hp = 60 }, boss2 = { name = "Keleseth", hp = 60 }, boss3 = { name = "Taldaram", hp = 60 } }
TARGETNAME, TARGET_HP = "Valanar", 60; state(9000, 3); upd(2)
drain(1, 8, { boss = 1 })   -- shared health, ~50 s to live, the mana lasts ~80 s
check(reco() == "ab" and debug():find("TTD", 1, true), "Council: burn on the estimate (" .. debug() .. ")")
TARGETNAME = "Keleseth"; local changes = drain(1, 4, { boss = 1 })
check(changes == 0 and reco() == "ab" and debug():find("TTD", 1, true), "target swap boss1 -> boss2: estimate and decision kept (" .. changes .. ", " .. debug() .. ")")
drain(0, 4)   -- invulnerable phase: the estimate becomes unreliable, the decision holds
TARGETNAME = "Taldaram"; changes = drain(0, 4)
check(changes == 0 and reco() == "ab" and debug():find(UNSURE, 1, true), "target swap during the hold: still burning (" .. changes .. ", " .. debug() .. ")")
-- no boss units: a different target doesn't inherit the held decision of the old one
BOSSES = {}
newFight(); TARGETNAME, TARGET_HP = "Trash A", 60; state(9000, 3); upd(2)
drain(5, 6)
check(reco() == "ab", "trash A: burn on the estimate (" .. debug() .. ")")
TARGETNAME, TARGET_HP = "Trash B", 100; drain(0, 2)
check(reco() == "am", "new trash target without data: the mana rule, not trash A's decision (" .. debug() .. ")")

-- boss units: the estimate follows boss1, not the add in the target; Evocation is never skipped
-- because of an add
newFight(); BOSSES.boss1 = { name = "Deathwhisper", hp = 60 }
TARGETNAME, TARGET_HP = "Adherent", 60; COOLDOWNS[EVO] = nil; state(6000, 0); upd(2)
drain(5, 6, { boss = 0.2 })  -- the add dies in seconds, the boss in ~5 min
check(debug():find("Boss", 1, true), "estimate from boss1: " .. debug())
check(reco() == "evo", "add dying fast: Evocation is not skipped (" .. tostring(reco()) .. ", " .. debug() .. ")")
TARGET_HP = 60; BOSSES.boss1.hp = 20; drain(0, 1); drain(3, 6, { boss = 3 })  -- the boss itself dies in ~1 s
check(reco() ~= "evo", "boss dying before the mana runs out: Evocation skipped (" .. debug() .. ")")
BOSSES.boss1 = { name = "Valithria", hp = 50, attackable = false }; TARGET_HP = 60
drain(5, 6)   -- friendly boss: the add's health must not be used
check(debug():find(de and "Boss nicht angreifbar" or "boss not attackable", 1, true), "friendly boss: no estimate (" .. debug() .. ")")
check(reco() == "evo", "friendly boss, low mana: Evocation")
BOSSES = {}; COOLDOWNS[EVO] = 100
Slash("burn mana"); TARGET_HP = 60; state(18000, 3); drain(0.5, 2)
check(reco() == "ab", "mana mode ignores the estimate")

-- switching the rotation: in combat only after the fight; Fire unchanged
Slash("rota feuer")
check(MH.db.profile.rotationMode == "fire" and shown("ab") and not shown("lb"), "in combat the buttons stay")
check(reco() == "ab" or reco() == "am", "Arcane recommendations until the switch")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(shown("lb") and shown("fireball") and not shown("ab") and not shown("gem"), "after combat: Fire buttons")
AURAS.player = { { "Hot Streak", 0, nil, 48108 } }; upd()
check(reco() == "pyro", "Fire rotation: Hot Streak -> Pyroblast"); AURAS.player = {}
check(KR.info.__text:find("FB/min", 1, true), "Fire info line")
Slash("rota arkan"); check(shown("ab") and not shown("lb"), "/ch rota arkan")
Slash("rota auto"); check(shown("ab"), "auto with Arcane talents")
PLAYER_TALENTS = { 0, 55, 16 }; FireEvent("ACTIVE_TALENT_GROUP_CHANGED"); check(shown("lb") and not shown("ab"), "spec switch to Fire")
PLAYER_TALENTS = { 0, 17, 54 }; FireEvent("PLAYER_TALENT_UPDATE"); check(shown("fbolt") and not shown("lb") and not shown("ab"), "Frost talents: Frost")
Slash("rota"); Slash("burn"); Slash("rota bogus")

-- options
local o = LibStub("AceConfigRegistry-3.0"):GetOptionsTable("ClassHelper", "dialog", "MyLib-1.0")
local a = o.args.arcane.args
check(a.arcaneBurnMana.min == 10 and a.arcaneBurnMana.max == 90 and a.arcaneBurnMode.values.auto ~= nil, "Arcane options group")
o.args.arcane.set({ "arcane", "arcaneBurnMana" }, 50); check(MH.db.profile.arcaneBurnMana == 50, "threshold via options")
o.args.arcane.set({ "arcane", "arcaneBurnMode" }, "auto"); check(MH.db.profile.arcaneBurnMode == "auto", "burn mode via options")
check(o.args.rotation.args.rotationMode.values().auto ~= nil, "rotation mode values")
o.args.rotation.args.rotationMode.set({ "rotation", "rotationMode" }, "arcane"); check(shown("ab"), "rotation mode via options")
Slash("help")
Slash("debug off"); Slash("rota auto")
PLAYER_TALENTS, DEBUFFS.player = nil, {}
OUT[#OUT + 1] = "ARCANE OK"
'''

# Spellsteal: worth list by ID, isStealable decides, range, focus hint, setting, cache, indicator,
# Fire and Arcane, emergencies first, nothing protected changes in combat.
SPELLSTEAL = r'''
local KR = ClassHelperFrame
local de = GetLocale() == "deDE"
local function upd(n) for i = 1, (n or 2) do Tick(0.15) end end
local function reco() return FRAMES.ClassHelperOneButton.currentKey end
local function st(k) return FRAMES["ClassHelperButton_" .. k].state end
local function shown(k) return FRAMES["ClassHelperButton_" .. k].__shown end
local function info() return KR.info.__text end
local IND = FRAMES.ClassHelperStealIndicator
local STEAL = GetSpellInfo(30449)
local NP = de and "Netherkraft" or "Nether Power"
local VM = de and "Vampirmacht" or "Vampiric Might"
local OTHER = de and "Irgendein Buff" or "Some buff"
-- aura with an explicit expiry: { name, count, expires, spellId, caster, isStealable }
local function aura(name, id, stealable, count) return { name, count or 0, GetTime() + 600, id, nil, stealable and 1 or nil } end
local function setTarget(list) AURAS.target = list; FireEvent("UNIT_AURA", "target") end
local errors = #ERRORS

INCOMBAT, MOVING, NOTARGET, TARGETNAME, FOCUS, TARGET_HP = false, false, nil, "Lord Jaraxxus", nil, 100
AURAS.player, DEBUFFS.player, COOLDOWNS, ITEM_COOLDOWNS, BOSSES = {}, {}, {}, {}, {}
check(MH.db.profile.spellsteal == true and MH.db.profile.spellstealAll == false, "Spellsteal defaults: on, worth list only")
Slash("rota feuer"); upd()
local m = FRAMES.ClassHelperButton_steal.__attr.macrotext
check(m:find("/cast [mod:shift,@mouseover,harm,nodead][@target,harm,nodead] " .. STEAL, 1, true) and m:find("#showtooltip " .. STEAL, 1, true), "Spellsteal macro: target, Shift = mouseover: " .. m)
check(not m:find("[@mouseover,harm,nodead][]", 1, true), "Spellsteal macro: no plain mouseover first")
check(shown("steal") and shown("lb") and KR.__w == 8 + 10 * 53 + 95, "Fire set has the steal button, bar width " .. tostring(KR.__w))
check(not IND.__shown, "indicator hidden without stealable buffs")

-- Fire: listed stealable buff on the target -> urgent Spellsteal, above Hot Streak
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
setTarget({ aura(OTHER, 12345, true), aura(NP, 67108, true, 2) }); upd()
check(reco() == "steal" and st("steal") == "urgent", "Fire: listed buff -> urgent steal (" .. tostring(reco()) .. ", " .. tostring(st("steal")) .. ")")
check(info():find(NP, 1, true), "info line names the buff: " .. info())
AURAS.player = { { "Hot Streak", 0, nil, 48108 } }; upd()
check(reco() == "steal", "Spellsteal before Hot Streak"); AURAS.player = {}
check(IND.__shown and IND.icon.__tex == "aura67108" and IND.count.__text == "2" and IND.worth and IND.timer.__text ~= "", "indicator: worth buff first, icon, stacks, time")
check(IND.border.__vc[1] == 1 and IND.border.__vc[4] == 1, "indicator: strong border for the worth list")
local mark = #OUT
IND.__scripts.OnEnter(IND)
local tip = table.concat(OUT, "\n", mark + 1)
check(tip:find(NP, 1, true) and tip:find(OTHER, 1, true), "tooltip lists every stealable buff: " .. tip)
OUT[#OUT + 1] = "STEAL TIP " .. tip:gsub("\n", " | ")

-- emergencies still win
AURAS.player = { { GetSpellInfo(45438), 0, nil, 45438 } }; upd()
check(reco() == "ice", "Ice Block cancel beats Spellsteal (" .. tostring(reco()) .. ")"); AURAS.player = {}
upd(); check(reco() == "steal", "steal again after the emergency")

-- out of range: no recommendation, blue button, note in the info line
RANGE.target = 0; upd()
check(reco() ~= "steal" and st("steal") == "prep", "out of range: rotation goes on, steal button blue (" .. tostring(reco()) .. ", " .. tostring(st("steal")) .. ")")
check(info():find(de and "außer Reichweite" or "out of range", 1, true), "out of range note: " .. info())
OUT[#OUT + 1] = "STEAL INFO " .. info()
RANGE.target = nil
-- not usable (e.g. no mana): no recommendation
USABLE[STEAL] = false; upd(); check(reco() ~= "steal", "not usable: no recommendation"); USABLE[STEAL] = nil

-- listed but not stealable (isStealable nil): nothing
setTarget({ aura(NP, 67108, false) }); upd()
check(reco() ~= "steal" and not IND.__shown and st("steal") == "normal", "listed buff without isStealable: nothing")

-- unlisted stealable buff: indicator (weak border) but only recommended with spellstealAll
setTarget({ aura(OTHER, 12345, true) }); upd()
check(reco() ~= "steal" and IND.__shown and not IND.worth and IND.border.__vc[4] < 1, "unlisted stealable: indicator only")
Slash("raub alle"); upd()
check(MH.db.profile.spellstealAll and reco() == "steal" and st("steal") == "glow", "/ch raub alle: unlisted -> steal, not urgent (" .. tostring(st("steal")) .. ")")
Slash("steal worth"); upd()
check(not MH.db.profile.spellstealAll and reco() ~= "steal", "/ch steal worth: unlisted ignored again")

-- the cache: no scan per update, rescan on UNIT_AURA / target change only
local calls = AURA_CALLS
upd(10)
check(AURA_CALLS == calls, "no aura scan on display updates")
AURAS.target = { aura(NP, 66228, true) }; upd()
check(reco() ~= "steal", "cache unchanged without an event")
FireEvent("UNIT_AURA", "raid3"); check(AURA_CALLS == calls, "UNIT_AURA of other units ignored")
FireEvent("UNIT_AURA", "target"); upd()
check(reco() == "steal" and AURA_CALLS > calls, "UNIT_AURA on the target rescans")
AURAS.target = {}; TARGETNAME = "Add"; FireEvent("PLAYER_TARGET_CHANGED"); upd()
check(reco() ~= "steal" and not IND.__shown, "target change rescans (buff gone, indicator hidden)")
TARGET_FRIENDLY = true; AURAS.target = { aura(NP, 66228, true) }; FireEvent("PLAYER_TARGET_CHANGED"); upd()
check(reco() ~= "steal" and not IND.__shown, "friendly target is not scanned")
TARGET_FRIENDLY = nil; FireEvent("PLAYER_TARGET_CHANGED"); upd()
check(reco() == "steal", "hostile again: steal")
TARGET_DEAD = true; upd()   -- died without UNIT_AURA: the cache still has the buff
check(reco() ~= "steal" and st("steal") ~= "prep", "dead target (stale cache): no steal (" .. tostring(reco()) .. ")")
TARGET_DEAD = nil; upd(); check(reco() == "steal", "alive again: steal")
TARGET_FRIENDLY = true; upd()   -- turned friendly (mind control ended etc.) without an event
check(reco() ~= "steal", "friendly target (stale cache): no steal (" .. tostring(reco()) .. ")")
TARGET_FRIENDLY = nil; AURAS.target = {}; FireEvent("PLAYER_TARGET_CHANGED")
-- expired buff in the cache is ignored
AURAS.target = { { NP, 0, GetTime() + 1, 66228, nil, 1 } }; FireEvent("UNIT_AURA", "target"); upd(10)
check(reco() ~= "steal" and not IND.__shown, "expired cached buff ignored")
AURAS.target = {}; FireEvent("UNIT_AURA", "target")

-- focus only: hint in the info line, no recommendation
FOCUS = { name = "Cult Fanatic" }; AURAS.focus = { aura(VM, 70674, true) }; FireEvent("PLAYER_FOCUS_CHANGED"); upd()
check(reco() ~= "steal" and info():find(VM, 1, true) and info():find(de and "Fokus" or "Focus", 1, true), "focus only: hint (" .. info() .. ")")
check(info():find("Shift", 1, true), "focus hint names Shift + mouseover: " .. info())
OUT[#OUT + 1] = "STEAL FOCUS " .. info()
mark = #OUT; IND.__scripts.OnEnter(IND)
check(table.concat(OUT, "\n", mark + 1):find(VM, 1, true), "tooltip lists the focus buff")
-- target and focus both: the target wins
setTarget({ aura(NP, 66228, true) }); upd()
check(reco() == "steal" and info():find(NP, 1, true), "target buff before the focus hint")
setTarget({})
FOCUS = nil; AURAS.focus = nil; FireEvent("PLAYER_FOCUS_CHANGED"); upd()
check(not info():find(VM, 1, true), "focus cleared: hint gone")

-- feature off: nothing at all
Slash("raub aus")
setTarget({ aura(NP, 66228, true) }); upd()
check(not MH.db.profile.spellsteal and reco() ~= "steal" and not IND.__shown and st("steal") == "normal", "/ch raub aus: nothing")
RANGE.target = 0; upd(); check(st("steal") == "normal" and not info():find(NP, 1, true), "off: no out-of-range hint either"); RANGE.target = nil
Slash("steal on"); upd()
check(MH.db.profile.spellsteal and reco() == "steal", "/ch steal on: rescans at once")

-- Arcane: same hook (switch out of combat), emergencies first
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED")
Slash("rota arkan"); upd()
check(shown("steal") and shown("ab") and KR.__w == 8 + 13 * 53 + 95, "Arcane set has the steal button, bar width " .. tostring(KR.__w))
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
for _, n in ipairs({ GetSpellInfo(12042), GetSpellInfo(12043), GetSpellInfo(55342), GetSpellInfo(12472), GetSpellInfo(12051) }) do COOLDOWNS[n] = 100 end
upd()
check(reco() == "steal" and st("steal") == "urgent", "Arcane: listed buff -> urgent steal (" .. tostring(reco()) .. ")")
AURAS.player = { { GetSpellInfo(45438), 0, nil, 45438 } }; upd()
check(reco() == "ice", "Arcane: emergency beats Spellsteal"); AURAS.player = {}
RANGE.target = 0; upd()
check(reco() ~= "steal" and st("steal") == "prep", "Arcane: out of range -> prep, Arcane goes on (" .. tostring(reco()) .. ")")
RANGE.target = nil
setTarget({}); upd(); check(reco() ~= "steal", "Arcane: buff gone")

-- options
local o = LibStub("AceConfigRegistry-3.0"):GetOptionsTable("ClassHelper", "dialog", "MyLib-1.0")
local g = o.args.spellsteal
check(g and g.args.spellsteal and g.args.spellstealAll and g.args.help, "options group Spellsteal")
g.set({ "spellsteal", "spellstealAll" }, true); check(MH.db.profile.spellstealAll == true, "spellstealAll via options")
g.set({ "spellsteal", "spellstealAll" }, false)
g.set({ "spellsteal", "spellsteal" }, false); check(MH.db.profile.spellsteal == false, "spellsteal off via options")
g.set({ "spellsteal", "spellsteal" }, true)
Slash("raub"); Slash("help")

check(#ERRORS == errors, "no Lua errors (protected frames untouched in combat)")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); COOLDOWNS = {}
Slash("rota auto")
OUT[#OUT + 1] = "SPELLSTEAL OK"
'''

# Frost rotation: auto mode by talents, button set, Water Elemental, cooldown button (Icy Veins,
# Mirror Image, trinkets, T10 order), gem/Evocation, Deep Freeze on Fingers of Frost or a frozen
# target, Cold Snap, Brain Freeze, movement, switching modes in combat.
FROST = r'''
local KR = ClassHelperFrame
local de = GetLocale() == "deDE"
local function upd(n) for i = 1, (n or 3) do Tick(0.15) end end
local function reco() return FRAMES.ClassHelperOneButton.currentKey end
local function shown(k) return FRAMES["ClassHelperButton_" .. k].__shown end
local function macro(k) return FRAMES["ClassHelperButton_" .. k].__attr.macrotext end
local function btnState(k) return FRAMES["ClassHelperButton_" .. k].state end
local function info() return KR.info.__text end
local function S(id) return (GetSpellInfo(id)) end
local DF, SNAP, ELE, IV, MI, FBL = S(44572), S(11958), S(31687), S(12472), S(55342), S(42873)
local FOF = { S(74396), 2, nil, 74396 }
local FROZEN = { { S(42917), 0, nil, 42917, "player" } }

INCOMBAT, MOVING, NOTARGET, TARGETNAME, TARGET_HP, PET = false, false, nil, "Dummy", 100, false
AURAS.player, DEBUFFS.player, DEBUFFS.target, BOSSES = {}, {}, {}, {}
EQUIPPED, BAGS = {}, { [0] = { "|Hitem:33312|h[Mana Sapphire]|h" } }
COOLDOWNS, ITEM_COOLDOWNS, SLOT_COOLDOWNS, ITEM_USE, KNOWN = {}, {}, {}, {}, {}
PLAYER_MANA, PLAYER_MANA_MAX = 30000, 30000
Slash("rota auto")
PLAYER_TALENTS = { 0, 0, 0 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(shown("lb") and not shown("fbolt"), "no talents: Fire")
PLAYER_TALENTS = { 18, 0, 53 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(MH.db.profile.rotationMode == "auto", "auto mode")
for _, k in ipairs({ "fbolt", "ilance", "dfreeze", "ffb", "fcd", "csnap", "elem", "gem", "evo", "fb_move", "ice", "invis", "stop" }) do check(shown(k), "Frost button shown: " .. k) end
for _, k in ipairs({ "lb", "pyro", "fireball", "comb", "cd", "ab", "am", "abarr", "ap", "pom", "mirror" }) do check(not shown(k), "Fire/Arcane button hidden: " .. k) end
local m = macro("fcd")
check(m:find("#showtooltip " .. IV, 1, true) and not m:find("/use 13", 1, true) and not m:find("/use 14", 1, true), "cooldown button macro without trinkets: no /use 13/14: " .. m)
EQUIPPED = { [13] = "|Hitem:50353|h[x]|h", [14] = "|Hitem:50365|h[x]|h" }; ITEM_USE[50365] = "Use"
FireEvent("UNIT_INVENTORY_CHANGED", "player"); m = macro("fcd")
check(not m:find("/use 13", 1, true) and m:find("/use 14", 1, true), "passive trinket 13: no /use 13, on-use 14: /use 14: " .. m)
check(m:find("/use 14", 1, true) < m:find("/cast " .. MI, 1, true), "trinket before Mirror Image")
EQUIPPED, ITEM_USE = {}, {}; FireEvent("UNIT_INVENTORY_CHANGED", "player"); m = macro("fcd")
check(not m:find("/use 1[34]"), "trinkets gone: no /use 13/14 again: " .. m)
check(not m:find("/use 10", 1, true) == not MH.db.profile.useGloves, "gloves line follows the gloves option: " .. m)
check(m:find("/cast " .. IV, 1, true) < m:find("/cast " .. MI, 1, true), "without T10: Icy Veins before Mirror Image")

-- Water Elemental whenever no pet is out (also out of combat); out of combat no cooldowns, gem or Evocation
upd(); check(reco() == "elem" and btnState("elem") == "glow", "no pet, out of combat with a target: Water Elemental, not urgent (" .. tostring(reco()) .. ", " .. tostring(btnState("elem")) .. ")")
check(info():find(de and "Vor dem Pull" or "Pre-pull", 1, true), "pre-pull note: " .. info())
NOTARGET = true; upd(); check(reco() ~= "elem" and btnState("elem") == "normal", "no pet, out of combat, no target: no Water Elemental (" .. tostring(reco()) .. ")")
TARGET_FRIENDLY = true; NOTARGET = nil; upd(); check(reco() ~= "elem", "friendly target out of combat: no Water Elemental")
TARGET_FRIENDLY = nil
PET = true; upd(); check(reco() == "fbolt", "pet out, out of combat: Frostbolt (" .. tostring(reco()) .. ")")
PLAYER_MANA = 3000; upd(); check(reco() == "fbolt", "out of combat: no Mana Gem or Evocation (" .. tostring(reco()) .. ")")
PLAYER_MANA = 30000

-- cooldowns only in combat with a target
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); NOTARGET = true; upd()
check(reco() ~= "fcd", "in combat without a target: no cooldowns (" .. tostring(reco()) .. ")")
NOTARGET = nil; upd(); check(reco() == "fcd", "in combat with a target: cooldown button")
check(info():find(IV, 1, true), "Icy Veins named: " .. info())
check(not pcall(FRAMES.ClassHelperButton_fbolt.Hide, FRAMES.ClassHelperButton_fbolt), "stub: secure button Hide() blocked in combat")
COOLDOWNS[IV] = 100; upd(); check(reco() == "fcd" and info():find(MI, 1, true), "Icy Veins on CD: Mirror Image via the button")
COOLDOWNS[MI] = 1.2; upd()   -- only the GCD runs on Mirror Image
check(reco() == "fcd" and btnState("fcd") == "prep", "GCD: stays recommended, not clickable yet (" .. tostring(btnState("fcd")) .. ")")
COOLDOWNS[MI] = 100; upd(); check(reco() == "fbolt", "all cooldowns used: Frostbolt")
-- on-use trinket (a passive one doesn't count)
EQUIPPED[14] = "|Hitem:50353|h[x]|h"; upd(); check(reco() == "fbolt", "passive trinket: no cooldown hint")
EQUIPPED[13] = "|Hitem:50365|h[x]|h"; ITEM_USE[50365] = "Use"; upd()
check(reco() == "fcd" and btnState("fcd") == "urgent", "on-use trinket ready: cooldown button (" .. tostring(btnState("fcd")) .. ")")
SLOT_COOLDOWNS[13] = 60; upd(); check(reco() == "fbolt", "trinket on CD: Frostbolt")
EQUIPPED, SLOT_COOLDOWNS, ITEM_USE = {}, {}, {}
-- T10 4-piece: Mirror Image first; the macro changes only after combat
COOLDOWNS[IV], COOLDOWNS[MI] = nil, nil
EQUIPPED = { [1] = "|Hitem:51281|h[x]|h", [3] = "|Hitem:51155|h[x]|h", [5] = "|Hitem:50278|h[x]|h", [7] = "|Hitem:51282|h[x]|h" }
FireEvent("UNIT_INVENTORY_CHANGED", "player"); upd()
check(reco() == "fcd" and info():find("T10", 1, true), "T10: Mirror Image first (" .. info() .. ")")
check(macro("fcd") == m, "macro unchanged in combat")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd(1)
m = macro("fcd")
check(m:find("/cast " .. MI, 1, true) < m:find("/cast " .. IV, 1, true), "T10 after combat: Mirror Image before Icy Veins: " .. m)
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
EQUIPPED = {}; FireEvent("UNIT_INVENTORY_CHANGED", "player")
COOLDOWNS[IV], COOLDOWNS[MI] = 100, 100

-- the pet dies in combat: summon again (unless on cooldown)
PET = false; upd(); check(reco() == "elem" and btnState("elem") == "urgent", "pet died in combat: Water Elemental, urgent (" .. tostring(btnState("elem")) .. ")")
NOTARGET = true; upd(); check(reco() == "elem" and btnState("elem") == "urgent", "in combat without a target: Water Elemental still urgent"); NOTARGET = nil
COOLDOWNS[ELE] = 150; upd(); check(reco() == "fbolt", "Water Elemental on CD: Frostbolt")
PET, COOLDOWNS[ELE] = true, nil

-- Mana Gem when the missing mana >= its yield
PLAYER_MANA = 27000; upd(); check(reco() == "fbolt", "3000 missing: no gem yet")
PLAYER_MANA = 26000; upd(); check(reco() == "gem", "4000 missing: Mana Gem")
ITEM_CHARGES[33312] = 0; upd(); check(reco() ~= "gem", "Frost: gem with 0 charges left: not recommended (" .. tostring(reco()) .. ")")
ITEM_CHARGES[33312] = nil
ITEM_COOLDOWNS[33312] = 60; PLAYER_MANA = 30000

-- Deep Freeze on Fingers of Frost (both aura IDs) or a frozen target
AURAS.player = { FOF }; upd()
check(reco() == "dfreeze", "Fingers of Frost: Deep Freeze (" .. tostring(reco()) .. ")")
check(info():find("FoF: |cff33ff332", 1, true), "info line shows 2 FoF charges: " .. info())
COOLDOWNS[DF] = 1.2; upd(); check(reco() == "dfreeze", "Deep Freeze stays recommended during the GCD")
COOLDOWNS[DF] = nil
AURAS.player = { { S(44544), 0, nil, 44544 } }; upd(); check(reco() == "dfreeze", "Fingers of Frost (44544): Deep Freeze")
AURAS.player = {}; DEBUFFS.target = FROZEN; upd(); check(reco() == "dfreeze", "frozen target: Deep Freeze")
DEBUFFS.target = {}; upd(); check(reco() == "fbolt", "nothing up: Frostbolt")

-- SimC 3.3 order: Deep Freeze > Frostbolt with FoF/frozen (not moving) > Cold Snap > Frostfire Bolt
local BF = { S(57761), 0, nil, 57761 }
AURAS.player = { FOF, BF }; COOLDOWNS[DF] = 28; upd()
check(reco() == "fbolt" and info():find(S(74396), 1, true), "FoF + Brain Freeze, Deep Freeze on CD: Frostbolt first (" .. tostring(reco()) .. ", " .. info() .. ")")
AURAS.player = { BF }; DEBUFFS.target = FROZEN; upd(); check(reco() == "fbolt", "frozen + Brain Freeze: Frostbolt first (" .. tostring(reco()) .. ")")
DEBUFFS.target = {}
-- Cold Snap when Deep Freeze has more than 15 s left and Icy Veins is on cooldown, not active
AURAS.player = {}; upd()
check(reco() == "csnap", "Deep Freeze 28 s, Icy Veins on CD: Cold Snap (" .. tostring(reco()) .. ")")
check(info():find("DF 28", 1, true), "info line: Deep Freeze cooldown: " .. info())
AURAS.player = { BF }; upd(); check(reco() == "csnap", "Cold Snap above Brain Freeze")
AURAS.player = { { IV, 0, nil, 12472 } }; upd(); check(reco() ~= "csnap", "Icy Veins active: no Cold Snap (" .. tostring(reco()) .. ")")
AURAS.player = {}; COOLDOWNS[IV] = nil; COOLDOWNS[MI] = 100; upd()
check(reco() == "fcd", "Icy Veins ready: cooldown button, not Cold Snap (" .. tostring(reco()) .. ")")
KNOWN[12472] = false; upd(); check(reco() ~= "csnap", "Icy Veins not known: no Cold Snap (" .. tostring(reco()) .. ")")
KNOWN[12472] = nil; COOLDOWNS[IV] = 100; upd(); check(reco() == "csnap", "Icy Veins on CD again: Cold Snap")
KNOWN[11958] = false; upd(); check(reco() == "fbolt", "Cold Snap not talented: Frostbolt")
KNOWN[11958] = nil
COOLDOWNS[DF] = 12; upd(); check(reco() == "fbolt", "Deep Freeze 12 s CD: no Cold Snap")
COOLDOWNS[SNAP], COOLDOWNS[DF] = 400, 28; upd(); check(reco() == "fbolt", "Cold Snap on CD: Frostbolt")
AURAS.player = {}

-- Brain Freeze: Frostfire Bolt
AURAS.player = { { S(57761), 0, nil, 57761 } }; upd()
check(reco() == "ffb" and info():find("BF!", 1, true), "Brain Freeze: Frostfire Bolt (" .. tostring(reco()) .. ")")
check(macro("ffb"):find("/cast " .. S(47610), 1, true), "Brain Freeze button casts Frostfire Bolt: " .. macro("ffb"))
local FBALL = S(42833)
KNOWN[47610] = false; upd()
check(reco() == "ffb" and info():find(FBALL, 1, true), "no Frostfire Bolt: Fireball on Brain Freeze (" .. info() .. ")")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(macro("ffb"):find("/cast " .. FBALL, 1, true) and not macro("ffb"):find(S(47610), 1, true), "button falls back to Fireball: " .. macro("ffb"))
KNOWN[47610] = nil; FireEvent("PLAYER_TALENT_UPDATE")
check(macro("ffb"):find("/cast " .. S(47610), 1, true), "Frostfire Bolt known again: button casts it: " .. macro("ffb"))
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); upd()
MOVING = true; upd(); check(reco() == "ffb", "Brain Freeze while moving: Frostfire Bolt (instant)")

-- moving: Ice Lance with FoF or frozen, else Fire Blast, else Ice Lance
AURAS.player = { FOF }; upd(); check(reco() == "ilance", "moving with FoF: Ice Lance")
AURAS.player = {}; upd(); check(reco() == "fb_move", "moving without FoF: Fire Blast")
DEBUFFS.target = FROZEN; upd(); check(reco() == "ilance", "moving, frozen target: Ice Lance")
DEBUFFS.target = {}; COOLDOWNS[FBL] = 5; upd(); check(reco() == "ilance", "moving, Fire Blast on CD: Ice Lance")
MOVING, COOLDOWNS[FBL] = false, nil

-- Evocation in combat below 30% mana
PLAYER_MANA = 6000; upd(); check(reco() == "evo", "20% mana: Evocation")
INCOMBAT = false; upd(); check(reco() == "fbolt", "out of combat: no Evocation")
INCOMBAT = true; PLAYER_MANA = 30000; AURAS.player = { FOF, { S(57761), 0, nil, 57761 } }; upd()
OUT[#OUT + 1] = "FROST INFO " .. info()
AURAS.player = {}
Slash("debug on"); upd(); OUT[#OUT + 1] = "FROST DEBUG " .. KR.debugInfo.__text; Slash("debug off")

-- fight report: no Fireball rating
local mark = #OUT
Slash("report")
local report = table.concat(OUT, "\n", mark + 1)
check(report:find(de and "Frost-Rota: keine Feuerball-Wertung" or "Frost rotation: no Fireball rating", 1, true), "Frost fight report: " .. report)

-- switching the rotation in combat waits for the end of the fight; Fire and Arcane unchanged
Slash("rota feuer")
check(MH.db.profile.rotationMode == "fire" and shown("fbolt") and not shown("lb"), "in combat the Frost buttons stay")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(shown("lb") and not shown("fbolt") and not shown("fcd"), "after combat: Fire buttons")
AURAS.player = { { "Hot Streak", 0, nil, 48108 } }; upd(); check(reco() == "pyro", "Fire rotation: Hot Streak -> Pyroblast"); AURAS.player = {}
Slash("rota frost"); check(MH.db.profile.rotationMode == "frost" and shown("fbolt") and not shown("lb"), "/ch rota frost")
Slash("rota arkan"); upd(); check(shown("ab") and not shown("fbolt") and (reco() == "ab" or reco() == "am"), "/ch rota arkan")
Slash("rota auto"); check(shown("fbolt"), "auto with Frost talents")
local o = LibStub("AceConfigRegistry-3.0"):GetOptionsTable("ClassHelper", "dialog", "MyLib-1.0")
check(o.args.rotation.args.rotationMode.values().frost ~= nil, "rotation mode value frost")
o.args.rotation.args.rotationMode.set({ "rotation", "rotationMode" }, "fire"); check(shown("lb"), "options: Fire")
o.args.rotation.args.rotationMode.set({ "rotation", "rotationMode" }, "frost"); check(shown("fbolt"), "options: Frost")
-- Spellsteal hook in the Frost rotation
Slash("rota frost"); INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); PET = true
COOLDOWNS[IV], COOLDOWNS[MI] = 100, 100
check(shown("steal"), "Frost set has the steal button")
AURAS.target = { { (de and "Netherkraft" or "Nether Power"), 1, GetTime() + 600, 67108, nil, 1 } }; FireEvent("UNIT_AURA", "target"); upd()
check(reco() == "steal", "Frost: listed stealable buff -> Spellsteal (" .. tostring(reco()) .. ")")
RANGE.target = 0; upd()
check(reco() ~= "steal" and info():find(de and "außer Reichweite" or "out of range", 1, true), "Frost: out-of-range hint in the info line: " .. info())
RANGE.target = nil; AURAS.target = {}; FireEvent("UNIT_AURA", "target")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED")
Slash("rota")
Slash("rota auto")
PLAYER_TALENTS, PET, COOLDOWNS, ITEM_COOLDOWNS, DEBUFFS.target = nil, false, {}, {}, {}
OUT[#OUT + 1] = "FROST OK"
'''

# Potion choice: auto by the active rotation, fixed potions and none; cooldown macros of all three
# rotations, buff bar by buff ID, changes in combat only after combat.
POTION = r'''
local P = FRAMES.ClassHelperBuff_potion
local C = MH.db.char
local function upd(n) for i = 1, (n or 3) do Tick(0.15) end end
local function macro(k) return FRAMES["ClassHelperButton_" .. k].__attr.macrotext end
local function shown(k) return FRAMES["ClassHelperButton_" .. k].__shown end
local function has(k, item) return macro(k):find("/use item:" .. item, 1, true) ~= nil end
local function potionLines(k) local n = 0; for _ in macro(k):gmatch("/use item:4021[12]") do n = n + 1 end
  for _ in macro(k):gmatch("/use item:33448") do n = n + 1 end; for _ in macro(k):gmatch("/use item:40093") do n = n + 1 end; return n end
local function active() upd(1); return P.timer.__text ~= "!" and P.timer.__text ~= "" end
local function grey() upd(1); return P.timer.__text == "" and string.format("%.2f", P.status.__vc[1]) == "0.55" end
local function drink(buffId) AURAS.player = { { GetSpellInfo(buffId) or "Potion", 0, GetTime() + 15, buffId } } end
INCOMBAT, PLAYER_TALENTS, AURAS.player, EQUIPPED, KNOWN = false, nil, {}, {}, {}
Slash("rota auto"); upd()
check(C.potion == "auto", "default potion choice is auto")
check(shown("lb"), "Fire rotation")
-- Fire: Wild Magic in the cd macro, Mana Sapphire stays, Flame Cap is gone
check(has("cd", 40212) and potionLines("cd") == 1, "Fire cd macro uses Potion of Wild Magic: " .. macro("cd"))
check(has("cd", 33312), "Fire cd macro keeps the Mana Sapphire")
check(not macro("cd"):find("22788", 1, true), "Flame Cap removed")
check(macro("cd"):find("/cast " .. GetSpellInfo(55342), 1, true), "Fire cd macro casts Mirror Image")
check(tostring(P.icon.__tex):find("item40212", 1, true), "buff bar icon: Wild Magic: " .. tostring(P.icon.__tex))
check(not active(), "no potion buff: missing")
drink(53908); check(not active(), "Speed buff does not count for Fire auto")
drink(53909); check(active(), "Wild Magic buff counts (by ID)")
AURAS.player = {}
-- Arcane and Frost: Speed
Slash("rota arkan"); upd()
check(has("ap", 40211) and potionLines("ap") == 1, "Arcane AP macro uses Potion of Speed: " .. macro("ap"))
check(tostring(P.icon.__tex):find("item40211", 1, true), "buff bar icon follows the rotation: " .. tostring(P.icon.__tex))
drink(53908); check(active(), "Arcane: Speed buff counts"); AURAS.player = {}
Slash("rota frost"); upd()
check(has("fcd", 40211) and potionLines("fcd") == 1, "Frost cd macro uses Potion of Speed: " .. macro("fcd"))
check(macro("fcd"):find("/cast " .. GetSpellInfo(55342), 1, true), "Frost cd macro still casts Mirror Image")
-- fixed choices
Slash("trank wild"); check(C.potion == "wildmagic" and has("fcd", 40212) and has("ap", 40212) and has("cd", 40212), "fixed Wild Magic in all macros")
Slash("potion indestructible"); check(C.potion == "indestructible" and has("fcd", 40093) and potionLines("fcd") == 1, "fixed Indestructible")
drink(53762); check(active(), "Indestructible buff counts"); AURAS.player = {}
Slash("trank mana"); check(C.potion == "runicmana" and has("fcd", 33448) and has("ap", 33448), "fixed Runic Mana")
check(grey(), "Runic Mana: buff bar grey (no buff to check)")
check(tostring(P.icon.__tex):find("item33448", 1, true), "Runic Mana icon")
Slash("trank aus"); check(C.potion == "none" and potionLines("fcd") == 0 and potionLines("ap") == 0 and potionLines("cd") == 0, "none: no potion line")
check(has("cd", 33312), "none: Mana Sapphire stays")
check(grey(), "none: buff bar grey")
Slash("potion speed"); check(C.potion == "speed" and has("cd", 40211), "English alias speed")
Slash("trank tempo"); Slash("trank"); Slash("potion bogus")
-- in combat: no protected change, applies after combat
Slash("rota feuer"); Slash("trank auto"); upd()
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); upd()
Slash("trank unzerstoerbar")
check(C.potion == "indestructible" and has("cd", 40212) and not has("cd", 40093), "in combat the cd macro keeps Wild Magic")
check(tostring(P.icon.__tex):find("item40212", 1, true), "in combat the buff bar keeps the potion in the macro")
P.__scripts.OnEnter(P)
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(has("cd", 40093) and not has("cd", 40212), "after combat the cd macro uses the new potion")
check(tostring(P.icon.__tex):find("item40093", 1, true), "after combat the buff bar follows")
P.__scripts.OnEnter(P)
-- options
local o = LibStub("AceConfigRegistry-3.0"):GetOptionsTable("ClassHelper", "dialog", "MyLib-1.0")
local v = o.args.general.args.potion.values()
check(v.auto and v.none and v.speed and v.wildmagic and v.runicmana and v.indestructible, "options list the potions")
OUT[#OUT + 1] = "POTION AUTO " .. v.auto .. " / " .. v.none
o.args.general.args.potion.set({ "general", "potion" }, "speed")
check(C.potion == "speed" and has("cd", 40211), "potion via options")
C.potion = "bogus"
check(o.args.general.args.potion.get() == "auto", "invalid potion value shows as auto")
C.potion = "auto"; Slash("trank auto")
check(has("cd", 40212), "back to auto: Wild Magic for Fire")
AURAS.player = {}
OUT[#OUT + 1] = "POTION OK"
'''

# Professor Putricide Tear Gas (normal only): Invisibility just above 80%/35% (cfg.putricideInvisLead),
# hold while invisible, cancel after the gas lands, re-engage countdown (yells, drinks), threat check
# -> Ice Block or stop casting, ends on 71615 removed / 71620 / timeout / combat end; cast start is a
# late fallback (combat log in the 3.3.5 layout or UnitCastingInfo); heroic and other casters ignored.
TEARGAS = r"""
local KR = ClassHelperFrame
local de = GetLocale() == "deDE"
local function upd(n) for i = 1, (n or 2) do Tick(0.15) end end
local function reco() return FRAMES.ClassHelperOneButton.currentKey end
local function st(k) return FRAMES["ClassHelperButton_" .. k].state end
local function info() return KR.info.__text end
local function S(id) return (GetSpellInfo(id)) end
local function has(s, ger, eng) return s:find(de and ger or eng, 1, true) ~= nil end
local function CL(...) FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, ...) end
local INVIS, ICE, GAS = S(66), S(45438), S(71617)
local PG, PN = "0xF130008F46000123", "Professor Putricide"
local RAIDG = "0x0000000000000042"
local errors = #ERRORS
local function invisible(on) AURAS.player = on and { { INVIS, 0, GetTime() + 20, 32612 } } or {} end
local function fight() INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED") end
local function hp(v) BOSSES.boss1.hp = v; upd() end
local function gasCast(src) CL("SPELL_CAST_START", src or PG, PN, 0xa48, "", nil, 0x80000000, 71617, GAS, 8) end
local function show(tag) OUT[#OUT + 1] = "TEARGAS " .. tag .. " " .. info() end

INCOMBAT, MOVING, NOTARGET, FOCUS, TARGET_HP, PET = false, false, nil, nil, 100, true
AURAS.player, DEBUFFS.player, DEBUFFS.target, AURAS.target, COOLDOWNS, ITEM_COOLDOWNS, CASTING, THREAT = {}, {}, {}, {}, {}, {}, {}, {}
INSTANCE = { difficulty = 1 }
BOSSES = { boss1 = { name = PN, hp = 90, guid = PG } }
TARGETNAME, TARGETGUID = PN, PG
check(MH.db.profile.putricideInvis == true and MH.db.profile.putricideInvisLead == 1.0, "Tear Gas defaults: on, lead 1%")

-- every rotation: pre-warning (blue, no override) and the trigger at threshold + lead (urgent)
for _, mode in ipairs({ "feuer", "arkan", "frost" }) do
  INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); Slash("rota " .. mode); INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
  hp(90); check(reco() ~= "invis" and st("invis") == "normal", mode .. ": 90% nothing")
  hp(81.6); check(reco() ~= "invis" and st("invis") == "prep" and has(info(), "Gleich Tränengas", "Tear Gas soon"), mode .. ": 81.6% pre-warning, blue: " .. info())
  hp(80.9); check(reco() == "invis" and st("invis") == "urgent", mode .. ": 80.9% urgent Invisibility (" .. tostring(reco()) .. ")")
  hp(35.8); check(reco() == "invis" and st("invis") == "urgent", mode .. ": 35.8% urgent Invisibility")
  hp(79); check(reco() ~= "invis", mode .. ": below 80% without a cast: nothing")
  if not de then check(not info():find("[\195]") and not info():find("Seuchenmord", 1, true), "English info line: " .. info()) end
end
show("TRIGGER")

-- full transition in Fire
fight(); INCOMBAT = false; Slash("rota feuer"); INCOMBAT = true
hp(80.9); check(reco() == "invis", "Fire: trigger")
invisible(true); COOLDOWNS[INVIS] = 180; upd()
check(reco() == nil and st("invis") == "normal" and has(info(), "Unsichtbar noch 20 s - Seuchenmord 80.9%", "Invisible for 20 s - Putricide 80.9%"), "invisible: wait, time left and health: " .. info())
show("WAIT")
gasCast(); upd()
check(reco() == nil, "cast started, still invisible: keep waiting")
upd(16) -- 2.4 s later the gas has landed
check(reco() == "invis" and st("invis") == "urgent" and has(info(), "greift in ~", "re-engages in ~"), "gas landed, invisible: cancel Invisibility (" .. tostring(reco()) .. ") " .. info())
check(FRAMES.ClassHelperButton_invis.__attr.macrotext:find("/cancelaura " .. INVIS, 1, true), "invis macro cancels the aura first")
show("CANCEL")
invisible(false); CL("SPELL_AURA_APPLIED", PG, PN, 0xa48, RAIDG, "Anya", 0x514, 71615, GAS, 8, "DEBUFF"); upd()
check(reco() ~= "invis" and reco() ~= nil and has(info(), "Vorsicht Bedrohung", "watch your threat"), "cancelled: rotation + threat hint (" .. tostring(reco()) .. ") " .. info())
CL("SPELL_CAST_START", PG, PN, 0xa48, "", nil, 0x80000000, 71621, "Create Concoction", 8); upd()
check(has(info(), "greift in 9 s", "re-engages in 9 s"), "Create Concoction: re-engage in 4 + 5.5 s: " .. info())
FireEvent("CHAT_MSG_MONSTER_YELL", de and "Hm, ich spüre gar nichts. Nanu?! Wo kommen die denn her?" or "Hrm, I don't feel a thing. Wha?! Where'd those come from?", PN); upd()
check(has(info(), "greift in 5 s", "re-engages in 5 s"), "yell 1: re-engage in 5.5 s: " .. info())
show("COUNTDOWN")
upd(15) -- 2.25 s later: 3 s left, low threat
check(reco() ~= "ice" and reco() ~= nil, "low threat before re-engage: rotation")
upd(8) -- below 2 s left: threat check
THREAT.boss1 = { true, 3, 100, 100 }; upd()
check(reco() == "ice" and st("ice") == "urgent", "tanking Putricide before his re-engage: urgent Ice Block (" .. tostring(reco()) .. ")")
COOLDOWNS[ICE] = 200; upd()
check(reco() == nil and has(info(), "Stop casten", "stop casting"), "Ice Block on cooldown: stop-casting warning: " .. info())
show("THREAT")
THREAT.boss1 = { false, 1, 92, 92 }; COOLDOWNS[ICE] = nil; upd()
check(reco() == "ice", "92% scaled threat: Ice Block")
BOSSES.boss1.hp = 79.5; THREAT.boss1 = nil; CL("SPELL_CAST_SUCCESS", PG, PN, 0xa48, "", nil, 0x80000000, 71620, GAS, 8); upd()
check(has(info(), "greift wieder an", "re-engages"), "71620: re-engaged, threat check still running: " .. info())
upd(22)
check(not has(info(), "Seuchenmord", "Putricide"), "3 s after the re-engage: helper done: " .. info())
hp(80.8); check(reco() ~= "invis", "80% trigger does not fire again")
hp(35.9); check(reco() ~= "invis" and has(info(), "Gleich", "soon"), "35%: Invisibility still on cooldown, only a hint")
COOLDOWNS[INVIS] = nil; upd(); check(reco() == "invis", "35% trigger still pending")
COOLDOWNS[INVIS] = 180

-- 71615 removed ends the transition (Guzzle Potions / yell 2 timings)
invisible(true); upd(); gasCast(); upd(18); invisible(false); upd()
CL("SPELL_CAST_START", PG, PN, 0xa48, "", nil, 0x80000000, 71893, "Guzzle Potions", 8); upd()
check(has(info(), "greift in 12 s", "re-engages in 12 s"), "Guzzle Potions: 4 + 8.5 s: " .. info())
FireEvent("CHAT_MSG_MONSTER_YELL", de and "Schmeckt nach... Kirsche! OH! Verzeihung!" or "Tastes like... Cherry! OH! Excuse me!", PN); upd()
check(has(info(), "greift in 8 s", "re-engages in 8 s"), "yell 2: 8.5 s: " .. info())
BOSSES.boss1.hp = 34.5; CL("SPELL_AURA_REMOVED", PG, PN, 0xa48, RAIDG, "Anya", 0x514, 71615, GAS, 8, "DEBUFF"); upd(22)
check(not has(info(), "Seuchenmord", "Putricide"), "71615 removed: done after the threat check: " .. info())

-- lead setting: slash and options
fight(); COOLDOWNS = {}
local before = #OUT
Slash(de and "tr\195\164nengas 3" or "teargas 3")
check(MH.db.profile.putricideInvisLead == 3 and OUT[before + 1]:find("3.0", 1, true), "/ch tränengas 3 sets the lead: " .. tostring(OUT[before + 1]))
hp(83.2); check(reco() ~= "invis" and st("invis") == "prep", "lead 3: 83.2% only pre-warning")
hp(82.9); check(reco() == "invis", "lead 3: 82.9% urgent")
Slash("traenengas 9"); check(MH.db.profile.putricideInvisLead == 5, "lead clamped to 5")
local o = LibStub("AceConfigRegistry-3.0"):GetOptionsTable("ClassHelper", "dialog", "MyLib-1.0")
local b = o.args.bosses.args
check(b.putricideInvisLead.min == 0.5 and b.putricideInvisLead.max == 5, "options: lead slider 0.5-5")
o.args.bosses.set({ "bosses", "putricideInvisLead" }, 0.5); fight()
check(MH.db.profile.putricideInvisLead == 0.5, "options: lead 0.5")
hp(80.6); check(reco() ~= "invis", "lead 0.5: 80.6% not yet")
hp(80.4); check(reco() == "invis", "lead 0.5: 80.4% urgent")
b.putricideInvis.set({ "bosses", "putricideInvis" }, false); upd()
check(MH.db.profile.putricideInvis == false and reco() ~= "invis" and st("invis") == "normal", "options: off -> nothing")
Slash("teargas on"); Slash("teargas 1"); upd(); check(reco() == "invis", "/ch teargas on")
Slash("teargas off"); upd(); check(reco() ~= "invis", "/ch teargas off -> nothing")
gasCast(); upd(); check(reco() ~= "invis", "off: cast start ignored")
Slash("teargas on"); fight()

-- heroic and other instances: off
INSTANCE.difficulty = 3; hp(80.9); check(reco() ~= "invis" and st("invis") == "normal", "10 heroic: nothing")
INSTANCE.difficulty = 4; gasCast(); upd(); check(reco() ~= "invis", "25 heroic: cast ignored")
INSTANCE = { difficulty = 2, dynamic = 1 }; hp(80.9); check(reco() ~= "invis", "heroic reported as 25 + dynamic flag: nothing")
INSTANCE = nil; hp(80.9); check(reco() ~= "invis", "outside a raid: nothing")
INSTANCE = { difficulty = 2 }; hp(80.9); check(reco() == "invis", "25 normal: trigger")

-- fallback on the cast start (window missed)
fight(); hp(70)
gasCast("0xF130001234000001"); upd(); check(reco() ~= "invis", "71617 from another NPC: ignored")
BOSSES.boss1.guid = "0xF130001234000001"; TARGETGUID = "GUID-x"; hp(80.9); check(reco() ~= "invis", "not Putricide: no trigger")
BOSSES.boss1.guid = PG; TARGETGUID = PG; hp(70)
gasCast(); upd()
check(reco() ~= "invis" and reco() ~= nil and st("invis") == "prep" and has(info(), "Tränengas wird gewirkt - Unsichtbarkeit vermutlich zu spät", "Tear Gas is being cast - Invisibility probably too late"),
  "cast start fallback: not urgent, blue button + hint, rotation goes on (" .. tostring(reco()) .. ") " .. info())
show("FALLBACK")
upd(22); check(reco() ~= "invis" and st("invis") ~= "prep", "3 s after the cast: too late, nothing")
DEBUFFS.player = { { GAS, 0, GetTime() + 18, 71615 } }; upd(); check(reco() ~= "invis" and reco() ~= nil, "stunned anyway: no Tear Gas recommendation")
DEBUFFS.player = {}; fight()
CASTING.boss1 = { GAS, GetTime() * 1000, GetTime() * 1000 + 2500 }; upd()
check(reco() ~= "invis" and st("invis") == "prep", "UnitCastingInfo fallback (name from GetSpellInfo): blue hint")
CASTING.boss1 = nil
COOLDOWNS[INVIS] = 100; fight(); gasCast(); upd(); check(reco() ~= "invis" and st("invis") == "normal" and not has(info(), "zu spät", "too late"), "Invisibility on cooldown: no fallback")
upd(300); check(not has(info(), "Seuchenmord", "Putricide"), "timeout ends the transition")
COOLDOWNS = {}; hp(80.9); invisible(true); upd(); check(reco() == nil, "invisible in the window: wait")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); invisible(false); hp(70)
check(reco() ~= nil, "combat end: back to the rotation")

local function iceBlock(on) AURAS.player = on and { { ICE, 0, GetTime() + 10, 45438 } } or {} end
local function press(spell) FireEvent("UNIT_SPELLCAST_SENT", "player", spell, "", "") end
local HYPO = { S(41425), 0, GetTime() + 600, 41425 }
local function concoction() CL("SPELL_CAST_START", PG, PN, 0xa48, "", nil, 0x80000000, 71621, "Create Concoction", 8) end

-- Ice Block from the threat check: no "cancel Ice Block" until it ends, then "stop casting" while the threat stays high
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); COOLDOWNS = {}; MH.db.profile.iceCancelHelper = true; hp(80.2)
gasCast(); upd(18); BOSSES.boss1.hp = 79.5
concoction(); upd(); upd(52) -- 1.7 s before the re-engage: threat window
THREAT.boss1 = { true, 3, 100, 100 }; upd()
check(reco() == "ice" and st("ice") == "urgent", "threat window: Ice Block (" .. tostring(reco()) .. ")")
press(ICE); iceBlock(true); COOLDOWNS[ICE] = 300; upd()
check(reco() == nil and st("ice") ~= "urgent", "Ice Block from the threat check: wait, no cancel (" .. tostring(reco()) .. ") " .. info())
CL("SPELL_CAST_SUCCESS", PG, PN, 0xa48, "", nil, 0x80000000, 71620, GAS, 8); upd(30)
check(reco() == nil and st("ice") ~= "urgent" and not has(info(), "EISBLOCK ABBRECHEN", "CANCEL ICE BLOCK"), "re-engaged 4.5 s ago, still in Ice Block: no cancel hint (" .. tostring(reco()) .. ") " .. info())
iceBlock(false); DEBUFFS.player = { HYPO }; upd()
check(reco() == nil and has(info(), "Bedrohung: Stop casten", "Threat: stop casting"), "Ice Block over, threat still high: stop casting: " .. info())
show("ICEEND")
upd(22); check(not has(info(), "Seuchenmord", "Putricide") and not has(info(), "Bedrohung: Stop", "Threat: stop"), "3 s after Ice Block: Tear Gas helper done: " .. info())

-- Hypothermia: no Ice Block from an existing boss skip ...
THREAT.boss1 = nil; COOLDOWNS = {}
DEBUFFS.player = { { "Boiling Blood", 0, GetTime() + 20, 72385 } }; upd()
check(reco() == "ice", "Boiling Blood: Ice Block skip (" .. tostring(reco()) .. ")")
DEBUFFS.player[2] = HYPO; upd()
check(reco() ~= "ice" and has(info(), "Eisblock CD", "Ice Block on CD"), "Boiling Blood with Hypothermia: no Ice Block: " .. info())
-- ... nor from the Tear Gas threat check
DEBUFFS.player = {}; fight(); hp(80.2); gasCast(); upd(18); BOSSES.boss1.hp = 79.5; concoction(); upd(); upd(52)
DEBUFFS.player = { HYPO }; THREAT.boss1 = { true, 3, 100, 100 }; upd()
check(reco() ~= "ice" and has(info(), "Bedrohung hoch", "High threat"), "Tear Gas threat check with Hypothermia: stop casting, no Ice Block: " .. info())
DEBUFFS.player = {}; THREAT.boss1 = nil

-- invisible before the gas, outside the lead window: wait, and the analyzer does not ask to cancel
fight(); COOLDOWNS = {}; hp(81.8); invisible(true); COOLDOWNS[INVIS] = 180; upd()
check(reco() == nil and has(info(), "Unsichtbar: warten auf Tränengas", "Invisible: wait for Tear Gas"), "invisible at 81.8% (above the 1% lead): wait: " .. info())
check(ClassHelperAnalyzer_GetPriorityOverride() == nil, "analyzer override quiet at 81.8% before the gas")
hp(79.6)
check(reco() == nil and has(info(), "Unsichtbar: warten auf Tränengas", "Invisible: wait for Tear Gas"), "invisible at 79.6% before the cast: wait: " .. info())
check(ClassHelperAnalyzer_GetPriorityOverride() == nil, "analyzer override quiet at 79.6% before the gas")
gasCast(); upd(18)
check(reco() == "invis" and ClassHelperAnalyzer_GetPriorityOverride() ~= nil, "gas landed: cancel Invisibility (helper and analyzer)")
fight(); hp(70); upd()
check(reco() == "invis" and ClassHelperAnalyzer_GetPriorityOverride() ~= nil, "invisible at 70% (no gas coming): analyzer cancel hint as before")
invisible(false); COOLDOWNS = {}

-- trigger from the measured health loss: fast -> earlier than the % lead, slow -> the % lead
local function drain(to, perSec) while BOSSES.boss1.hp > to do BOSSES.boss1.hp = BOSSES.boss1.hp - perSec * 0.15; Tick(0.15) end end
fight(); BOSSES.boss1.hp = 92
drain(85.2, 1.6)
check(reco() ~= "invis" and st("invis") == "prep" and has(info(), "84.0%", "84.0%"), "fast loss 1.6 %/s: pre-warning names the trigger 84.0% (80 + 1.6 * 2.5): " .. info())
show("RATE")
drain(83.95, 1.6)
check(reco() == "invis" and st("invis") == "urgent", "fast loss: urgent Invisibility at " .. BOSSES.boss1.hp .. "% (1% lead alone: 81%)")
fight(); BOSSES.boss1.hp = 83
drain(81.2, 0.2)
check(reco() ~= "invis" and st("invis") == "prep" and has(info(), "81.0%", "81.0%"), "slow loss 0.2 %/s: the 1% lead counts, trigger 81.0%: " .. info())
drain(80.95, 0.2)
check(reco() == "invis", "slow loss: urgent below 81%")

-- double press: no cancel within 1.2 s after the press
fight(); COOLDOWNS = {}; hp(70)
press(ICE); iceBlock(true); COOLDOWNS[ICE] = 300; upd()
check(reco() ~= "ice" and st("ice") ~= "urgent", "Ice Block just pressed: no 'cancel Ice Block' (" .. tostring(reco()) .. ")")
upd(7)
check(reco() == "ice" and has(info(), "EISBLOCK ABBRECHEN", "CANCEL ICE BLOCK"), "1.2 s later the generic cancel hint is back: " .. info())
iceBlock(false); COOLDOWNS = {}
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", INVIS, "", ""); AURAS.player = { { INVIS, 0, GetTime() + 3, 66 } }; COOLDOWNS[INVIS] = 180; upd()
check(reco() ~= "invis" and ClassHelperAnalyzer_GetPriorityOverride() == nil, "Invisibility just cast (fading): no 'cancel Invisibility' (" .. tostring(reco()) .. ")")
upd(7); check(reco() == "invis", "away from the gas the analyzer's cancel hint comes back after 1.2 s")
invisible(false); COOLDOWNS = {}
fight(); hp(80.9); check(reco() == "invis", "Tear Gas trigger")
press(INVIS); upd()
check(reco() == nil and st("invis") ~= "urgent", "Invisibility sent, no aura yet: wait, no second urgent press")
AURAS.player = { { INVIS, 0, GetTime() + 3, 66 } }; COOLDOWNS[INVIS] = 180; upd(10)
check(reco() == nil, "fading: wait")
invisible(false); COOLDOWNS = {}

-- Putricide as focus
fight(); local savedBosses = BOSSES; BOSSES = {}; TARGETGUID = "GUID-x"; FOCUS = { name = PN, guid = PG, hp = 80.9 }; upd()
check(reco() == "invis" and st("invis") == "urgent", "Putricide as focus: trigger (" .. tostring(reco()) .. ")")
FOCUS = nil; BOSSES = savedBosses; TARGETGUID = PG

-- Invisibility drops combat mid-fight (some cores): transition and analyzer run survive
fight(); COOLDOWNS = {}; upd(40)
local fights = MH.db.char.analyzer.bossFights
local first = fights[1]
hp(80.9); invisible(true); COOLDOWNS[INVIS] = 180; gasCast(); upd(18)
BOSSES.boss1.combat = true; INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(MH.db.char.analyzer.bossFights[1] == first and reco() == "invis" and has(info(), "greift in", "re-engages in"), "out of combat while invisible, Putricide fighting: run and transition kept: " .. info())
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); invisible(false); upd()
check(has(info(), "greift in", "re-engages in"), "back in combat: same transition: " .. info())
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED")
check(MH.db.char.analyzer.bossFights[1] ~= first, "real fight end saves the run")
first = MH.db.char.analyzer.bossFights[1]
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); upd(40); invisible(true)
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(MH.db.char.analyzer.bossFights[1] == first, "held while invisible and Putricide in combat")
BOSSES.boss1.combat = false; upd()
check(MH.db.char.analyzer.bossFights[1] ~= first, "Putricide out of combat: the held fight end runs")
BOSSES.boss1.combat = nil; invisible(false); COOLDOWNS = {}

check(#ERRORS == errors, "no Lua errors (protected frames untouched in combat)")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED")
BOSSES, TARGETNAME, TARGETGUID, INSTANCE, THREAT, CASTING, AURAS.player, DEBUFFS.player, COOLDOWNS, PET = {}, nil, nil, nil, {}, {}, {}, {}, {}, false
Slash("rota auto")
OUT[#OUT + 1] = "TEARGAS OK"
"""

# ---------------------------------------------------------------------------------------------
# Other classes: each runs in its own Lua state with its own login (the class is fixed at login).
# ---------------------------------------------------------------------------------------------
CLASSCOMMON = r'''
M = ADDONTABLE.M
function upd(n) for i = 1, (n or 3) do Tick(0.15) end end
function shown(k) local b = FRAMES["ClassHelperButton_" .. k]; return b ~= nil and b.__shown end
function buffShown(k) local b = FRAMES["ClassHelperBuff_" .. k]; return b ~= nil and b.__shown end
function macro(k) return FRAMES["ClassHelperButton_" .. k].__attr.macrotext or "" end
function S(id) return GetSpellInfo(id) end
function isRed(b) local c = b.status.__vc; return c and c[1] > 0.9 and c[2] < 0.1 end
function isGreen(b) local c = b.status.__vc; return c and c[2] > 0.9 and c[1] < 0.2 end
function isYellow(b) local c = b.status.__vc; return c and c[1] > 0.9 and c[2] > 0.7 and c[3] < 0.1 end
function isGrey(b) local c = b.status.__vc; return c and c[1] > 0.5 and c[1] < 0.6 and math.abs(c[1] - c[2]) < 0.01 end
function opts() return LibStub("AceConfigRegistry-3.0"):GetOptionsTable("ClassHelper", "dialog", "MyLib-1.0") end
MAGE_FRAMES = { "ClassHelperButton_lb", "ClassHelperButton_fireball", "ClassHelperButton_ab", "ClassHelperButton_fbolt",
  "ClassHelperButton_steal", "ClassHelperButton_ice", "ClassHelperButton_invis", "ClassHelperButton_stop",
  "ClassHelperBuff_armor", "ClassHelperBuff_brilliance", "ClassHelperBuff_fmin", "ClassHelperBuff_fmout",
  "ClassHelperBuff_FMSet", "ClassHelperBuff_potion", "ClassHelperBuff_speed", "ClassHelperBuff_hero",
  "ClassHelperStealIndicator", "ClassHelperFMPicker" }
MAGE_GROUPS = { "rotation", "arcane", "spellsteal", "bosses", "focusMagic", "molten" }
function checkNoMage(who)
  for _, n in ipairs(MAGE_FRAMES) do check(FRAMES[n] == nil, who .. ": no mage frame " .. n) end
  local o = opts()
  check(type(o) == "table", who .. ": options table valid")
  for _, g in ipairs(MAGE_GROUPS) do check(o.args[g].hidden() == true, who .. ": mage option group hidden: " .. g) end
  check(o.args.general.args.potion.hidden() == true, who .. ": potion option hidden")
  local before = #OUT
  Slash("fm"); Slash("t9"); Slash("tränengas an"); Slash("raub an")
  check(FRAMES.ClassHelperFMPicker == nil, who .. ": /ch fm opens nothing")
  check(#OUT == before + 4 and OUT[#OUT]:find(GetLocale() == "deDE" and "Nur für Magier" or "Mage only", 1, true), who .. ": mage commands refused: " .. tostring(OUT[#OUT]))
end
'''

PROT_SET = '{ "hor", "rd", "dprot", "loh", "dshield", "rf", "seal", "sealaoe", "hs", "judge", "hotr", "cons", "sor", "how", "avs", "plea" }'
RET_SET = '{ "seal", "sealaoe", "aw", "judge", "cs", "dstorm", "cons", "how", "exo", "hwrath", "plea" }'

# Paladin logged in with Protection talents: buttons, buff bar, options, recommendation hook,
# spec switches (also in combat), Holy, judgement option, slash commands.
PALADIN_LOGIN = r'''
upd()
check(M.CLASS == "PALADIN" and M.activeRota == "prot", "Prot paladin at login: " .. tostring(M.activeRota))
checkNoMage("paladin")
local o = opts()
check(o.args.paladin.hidden() == false, "paladin option group shown")
check(o.args.druid.hidden() == true and o.args.druidBear.hidden() == true and o.args.druidBearDef.hidden() == true, "druid option groups hidden for a paladin")
check(FRAMES.ClassHelperButton_mangle == nil and FRAMES.ClassHelperBuff_dru_motw == nil, "no druid frames for a paladin")
check(o.args.paladin.args.palUsePallyPower.disabled() == true, "PallyPower option greyed without PallyPower")
check(MH.db.profile.palUsePallyPower == true and MH.db.profile.palJudgement == "wisdom", "paladin defaults")
check(o.args.priest.hidden() == true and o.args.priestShadow.hidden() == true and o.args.priestShadowDef.hidden() == true, "priest option groups hidden for a paladin")
check(FRAMES.ClassHelperButton_vt == nil and FRAMES.ClassHelperBuff_pri_form == nil, "no priest frames for a paladin")
check(ClassHelperFrame.__shown, "rotation bar shown")
for _, k in ipairs(''' + PROT_SET + r''') do check(shown(k), "Prot button shown: " .. k) end
for _, k in ipairs({ "aw", "cs", "dstorm", "exo", "hwrath" }) do check(not shown(k), "Ret-only button hidden: " .. k) end
-- fixed macros, names from GetSpellInfo
check(macro("rd"):find("/cast [@targettarget,help,nodead] " .. S(31789), 1, true), "Righteous Defense on the boss's target: " .. macro("rd"))
check(macro("loh"):find("[@player] " .. S(48788), 1, true), "Lay on Hands on myself")
check(macro("seal"):find("/cast " .. S(31801), 1, true), "default seal (Alliance): Seal of Vengeance: " .. macro("seal"))
check(macro("sealaoe"):find("/cast " .. S(20375), 1, true), "AoE seal: Seal of Command")
check(macro("judge"):find("/cast " .. S(53408), 1, true), "default judgement: Wisdom")
check(not macro("hs"):find("/use 10", 1, true), "no mage gloves line in paladin macros")
-- buff bar: seal, aura, RF, Holy Shield, Divine Plea, flask, food, own default blessings Kings + Sanctuary
for _, k in ipairs({ "pal_seal", "pal_aura", "pal_rf", "pal_hs", "pal_plea", "flask", "food", "pal_bless1", "pal_bless2" }) do check(buffShown(k), "Prot buff entry shown: " .. k) end
check(not buffShown("pal_bless3") and not buffShown("pal_bless4"), "only two blessing slots in use")
local B = function(k) return FRAMES["ClassHelperBuff_" .. k] end
check(B("pal_seal").__attr.spell == S(31801) and B("pal_aura").__attr.spell == S(465), "seal/aura buttons cast Vengeance / Devotion")
check(B("pal_rf").__attr.macrotext == "/cast " .. S(25780), "RF wanted in Prot: button casts it")
check(B("flask").flaskKey == "stoneblood", "Prot flask: Stoneblood")
check(isRed(B("pal_seal")) and isRed(B("pal_rf")) and isRed(B("pal_bless1")), "nothing up: red")
AURAS.player = { { S(31801), 0, 0, 31801 }, { S(25780), 0, 0, 25780 }, { S(25898), 0, GetTime() + 1800, 25898 },
                 { S(48942), 0, 0, 48942 }, { S(48952), 0, GetTime() + 8, 48952 } }
upd()
check(isGreen(B("pal_seal")) and isGreen(B("pal_rf")) and isGreen(B("pal_aura")), "seal, RF, Devotion (max rank by name) green")
check(isGreen(B("pal_bless1")) and isRed(B("pal_bless2")), "greater Kings counts, Sanctuary missing")
check(isYellow(B("pal_hs")), "Holy Shield running out: yellow")
check(tostring(B("pal_bless1").icon.__tex):find("spell20217", 1, true), "own default blessing shows the single icon")
AURAS.player = { { S(21084), 0, 0, 21084 } }; upd()
check(isYellow(B("pal_seal")) and B("pal_seal").timer.__text == "?", "another seal active: yellow '?'")
FRAMES.ClassHelperBuff_pal_seal.__scripts.OnEnter(FRAMES.ClassHelperBuff_pal_seal)
FRAMES.ClassHelperBuff_pal_bless1.__scripts.OnEnter(FRAMES.ClassHelperBuff_pal_bless1)
FRAMES.ClassHelperBuff_pal_rf.__scripts.OnEnter(FRAMES.ClassHelperBuff_pal_rf)
FRAMES.ClassHelperBuff_pal_hs.__scripts.OnEnter(FRAMES.ClassHelperBuff_pal_hs)
-- aura: only my own counts (stance bar active flag, else an aura buff cast by me)
local DE = GetLocale() == "deDE"
local function tipText(k) local before = #OUT; FRAMES["ClassHelperBuff_" .. k].__scripts.OnEnter(FRAMES["ClassHelperBuff_" .. k]); return table.concat(OUT, "\n", before + 1) end
AURAS.player = {}; upd()
check(isRed(B("pal_aura")), "no aura: red")
local tip = tipText("pal_aura")
check(tip:find(DE and "Keine Aura aktiv" or "No aura active", 1, true) and not tip:find(DE and "Andere Aura" or "Another aura", 1, true), "tooltip: no aura active (not 'another'): " .. tip)
check(tip:find(DE and "Eigene Vorgabe" or "Own default", 1, true), "tooltip names the source (own default): " .. tip)
AURAS.player = { { S(48942), 0, 0, 48942, "raid2" } }; upd()
check(isRed(B("pal_aura")), "another paladin's Devotion Aura on me: not mine, red")
PLAYER_FORM = 465; AURAS.player = {}; upd()
check(isGreen(B("pal_aura")), "stance bar: my Devotion Aura active: green")
PLAYER_FORM = 7294; upd()
check(isYellow(B("pal_aura")) and tipText("pal_aura"):find(DE and "Andere Aura aktiv" or "Another aura is active", 1, true), "my Retribution Aura instead of Devotion: yellow, 'another aura'")
PLAYER_FORM = nil
-- Drums of Forgotten Kings count as Kings
AURAS.player = { { S(72586), 0, GetTime() + 1800, 72586 } }; upd()
check(isGreen(B("pal_bless1")), "Blessing of Forgotten Kings (drums) counts as Kings")
-- one aura scan per update, however many entries ask
local scans = M.palAuraScans; upd(5)
check(M.palAuraScans - scans <= 5, "at most one player aura scan per update: " .. (M.palAuraScans - scans))
AURAS.player = {}; upd()
-- buff bar layout skipped in combat (/reload in combat): done after combat
FRAMES.ClassHelperBuff_pal_hs:Hide()
INCOMBAT = true; M.Pal.LayoutBuffs(M.activeRota)
check(M.palLayoutPending and not buffShown("pal_hs"), "layout in combat: pending, nothing touched")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(not M.palLayoutPending and buffShown("pal_hs"), "layout done after combat")
-- the AoE seal entry: Righteousness when Seal of Command is unknown
KNOWN[20375] = false; Slash("aoe an"); upd()
check(B("pal_seal").__attr.spell == S(21084), "Seal of Command unknown: AoE mode wants Righteousness")
Slash("aoe aus"); KNOWN[20375] = nil; upd()
-- option names follow /ch lang (functions, not fixed at file load)
Slash("lang en"); check(o.args.paladin.args.palAoe.name() == "AoE mode (Seal of Command, AoE priorities)" and o.args.paladin.name() == "Paladin", "options in English after /ch lang en")
check(o.args.paladinProtTaunt.name() == "Protection: taunt" and o.args.palret.args.palRetWait.name() == "Retribution: wait tolerance (s)", "Prot/Ret options in English too")
Slash("lang auto"); check(o.args.paladin.args.palAoe.name():find(DE and "AoE-Modus" or "AoE mode", 1, true), "options follow the client language again")
-- empty recommendation: nothing glows, one-button idle
local orig = M.PalProtReco
M.PalProtReco = function() return nil end; upd()
for _, b in pairs(M.buttons) do check(b.state ~= "glow" and b.state ~= "urgent", "no glow without a rotation") end
check(FRAMES.ClassHelperOneButton.currentKey == nil, "one-button idle")
-- the rotation hook drives the glow
local seen
M.PalProtReco = function(St) seen = St; return "hs", true, "Test" end
upd()
check(M.buttons.hs.state == "urgent" and FRAMES.ClassHelperOneButton.currentKey == "hs", "PalProtReco key glows (urgent) and drives the one-button")
check(seen and seen.rota == "prot" and seen.sealWantedId == 31801 and seen.judgementId == 53408 and seen.rfWanted == true, "state snapshot for the rotation")
check(ClassHelperFrame.info.__text:find("Test", 1, true), "note in the info line: " .. ClassHelperFrame.info.__text)
M.PalProtReco = orig; upd()
-- judgement option (refused in combat), AoE mode
Slash("richturteil licht"); check(macro("judge"):find(S(20271), 1, true), "Judgement of Light by option")
INCOMBAT = true; o.args.paladin.args.palJudgement.set({ "paladin", "palJudgement" }, "wisdom")
check(MH.db.profile.palJudgement == "light", "judgement option refused in combat")
INCOMBAT = false; Slash("richturteil weisheit"); check(macro("judge"):find(S(53408), 1, true), "back to Wisdom")
Slash("aoe an"); upd(); check(B("pal_seal").__attr.spell == S(20375), "AoE mode: the seal entry wants Command")
check(macro("seal"):find(S(31801), 1, true), "the seal button keeps the single-target seal")
Slash("aoe aus"); upd()
-- spec switch to Ret
AURAS.player = {}
PLAYER_TALENTS = { 5, 11, 55 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "ret", "talents: Ret")
for _, k in ipairs(''' + RET_SET + r''') do check(shown(k), "Ret button shown: " .. k) end
for _, k in ipairs({ "hor", "rd", "dprot", "loh", "dshield", "rf", "hs", "hotr", "sor", "avs" }) do check(not shown(k), "Prot-only button hidden: " .. k) end
check(not buffShown("pal_hs") and not buffShown("pal_plea") and buffShown("pal_rf"), "Ret buff bar: no Holy Shield / Plea, RF warning entry")
check(B("pal_aura").__attr.spell == S(7294) and B("flask").flaskKey == "endlessrage", "Ret: Retribution Aura, Endless Rage")
check(isGrey(B("pal_rf")) and B("pal_rf").__attr.macrotext == "/cancelaura " .. S(25780), "RF not wanted: grey, click cancels")
AURAS.player = { { S(25780), 0, nil, 25780 } }; upd()
check(isRed(B("pal_rf")), "RF active in Ret: red warning")
check(ClassHelperFrame.info.__text:find(GetLocale() == "deDE" and "nicht gewünscht" or "not wanted", 1, true), "RF warning in the info line")
AURAS.player = {}
local function blessIcon(i) return tostring(B("pal_bless" .. i).icon.__tex) end
upd(5)
check(blessIcon(1):find("spell20217", 1, true) and blessIcon(2):find("spell19740", 1, true), "Ret default blessings: Kings, Might")
-- switch in combat waits for the end of combat
INCOMBAT = true; PLAYER_TALENTS = { 5, 51, 15 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "ret" and shown("cs"), "no button change in combat")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(M.activeRota == "prot" and shown("hs") and not shown("cs"), "switch applied after combat")
-- Holy: buff bar only
PLAYER_TALENTS = { 51, 5, 15 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "holy" and not ClassHelperFrame.__shown, "Holy: rotation bar hidden")
check(FRAMES.ClassHelperBuffBar.__shown and buffShown("pal_seal") and not buffShown("pal_hs"), "Holy: buff bar shown")
check(B("pal_seal").__attr.spell == S(20166) and B("pal_aura").__attr.spell == S(19746), "Holy defaults: Seal of Wisdom, Concentration Aura")
-- /ch show, the option and the minimap button never show an empty bar
Slash("show"); check(not ClassHelperFrame.__shown and MH.db.profile.shown, "Holy: /ch show keeps the empty bar hidden")
o.args.general.args.shown.set({ "general", "shown" }, true); check(not ClassHelperFrame.__shown, "Holy: option keeps the empty bar hidden")
FRAMES.ClassHelperMinimapButton.__scripts.OnClick(); FRAMES.ClassHelperMinimapButton.__scripts.OnClick()
check(not ClassHelperFrame.__shown and MH.db.profile.shown, "Holy: minimap click keeps the empty bar hidden")
-- fixed mode by slash command and options
Slash("rota vergeltung"); check(M.activeRota == "ret" and ClassHelperFrame.__shown and MH.db.profile.palRotationMode == "ret", "/ch rota ret")
o.args.paladin.args.palRotationMode.set({ "paladin", "palRotationMode" }, "prot"); check(M.activeRota == "prot", "mode via options")
check(type(o.args.paladin.args.palRotationMode.values().auto) == "string" and type(o.args.paladin.args.status.name()) == "string", "options texts")
Slash("rota auto"); check(M.activeRota == "holy", "back to auto (Holy talents)")
PLAYER_TALENTS = { 5, 51, 15 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "prot" and ClassHelperFrame.__shown, "Prot again, bar back")
for _, cmd in ipairs({ "help", "", "pal", "rota", "richturteil", "aoe", "report", "debug on", "debug off", "flask", "analyse start", "analyse stop" }) do Slash(cmd) end
Slash("aoe aus")
-- a short fight: nothing breaks, protected frames untouched in combat
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); upd(10)
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_CAST_SUCCESS", "GUID-player", "Kahuchan", 0x511, "GUID-target", "Dummy", 0xa48, 53595, S(53595), 1)
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(53595)); upd(5)
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "PALADIN_LOGIN OK"
'''

# PallyPower present (stubbed globals) -> seal, aura, RF and blessings taken over; option off or
# PallyPower gone -> own defaults; its tables are never written.
PALLYPOWER = r'''
local B = function(k) return FRAMES["ClassHelperBuff_" .. k] end
local function dump(t, seen)
  if type(t) ~= "table" then return tostring(t) end
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = tostring(k) end
  table.sort(keys)
  local s = {}
  for _, k in ipairs(keys) do s[#s + 1] = k .. "=" .. dump(t[k] ~= nil and t[k] or t[tonumber(k)]) end
  return "{" .. table.concat(s, ",") .. "}"
end
PallyPower = { opt = { seal = 4, rf = false, sets = { primary = {}, secondary = {} } } }
PallyPower_AuraAssignments = { Kahuchan = 3, Bpala = 1 }
PallyPower_Assignments = { Kahuchan = { [5] = 3, [1] = 2 }, Bpala = { [5] = 2 }, Gone = { [5] = 1 } }
PallyPower_NormalAssignments = { Bpala = { [5] = { Kahuchan = 4 } } }
AllPallys = { Kahuchan = {}, Bpala = {} }
local snapshot = dump({ PallyPower, PallyPower_AuraAssignments, PallyPower_Assignments, PallyPower_NormalAssignments })
check(M.activeRota == "prot", "starts in Prot")
upd(5)
local o = opts()
check(o.args.paladin.args.palUsePallyPower.disabled() == false, "PallyPower option enabled when loaded")
check(macro("seal"):find("/cast " .. S(21084), 1, true), "seal from PallyPower (Righteousness): " .. macro("seal"))
check(B("pal_seal").__attr.spell == S(21084) and B("pal_aura").__attr.spell == S(19746), "buff bar: PallyPower seal and aura (Concentration): " .. tostring(B("pal_seal").__attr.spell) .. " " .. tostring(B("pal_aura").__attr.spell) .. " shown=" .. tostring(FRAMES.ClassHelperBuffBar.__shown))
check(B("pal_rf").__attr.macrotext == "/cast " .. S(25780), "PallyPower rf=false: RF still wanted in Prot (owner's decision)")
local tb = #OUT; FRAMES.ClassHelperBuff_pal_aura.__scripts.OnEnter(FRAMES.ClassHelperBuff_pal_aura)
check(table.concat(OUT, "\n", tb + 1):find(GetLocale() == "deDE" and "aus PallyPower" or "from PallyPower", 1, true), "aura tooltip names PallyPower as the source")
Slash("rota ret"); upd()
check(B("pal_rf").__attr.macrotext == "/cancelaura " .. S(25780), "PallyPower rf=false in Ret: RF not wanted")
PallyPower.opt.rf = true; upd(); check(B("pal_rf").__attr.macrotext == "/cast " .. S(25780), "PallyPower rf=true in Ret: RF wanted")
PallyPower.opt.rf = false; Slash("rota auto"); upd()
check(M.activeRota == "prot", "back to Prot")
local function blessIcon(i) return tostring(B("pal_bless" .. i).icon.__tex) end
check(buffShown("pal_bless1") and buffShown("pal_bless2") and not buffShown("pal_bless3"), "two blessings assigned to me (paladin 'Gone' skipped)")
check(blessIcon(1):find("spell25898", 1, true), "my greater Kings: " .. blessIcon(1))
check(blessIcon(2):find("spell20911", 1, true), "Bpala's single Sanctuary for me wins over its greater Might: " .. blessIcon(2))
AURAS.player = { { S(20217), 0, 0, 20217 }, { S(25899), 0, 0, 25899 } }; upd()
check(isGreen(B("pal_bless1")) and isGreen(B("pal_bless2")), "single Kings and greater Sanctuary both count")
FRAMES.ClassHelperBuff_pal_bless2.__scripts.OnEnter(FRAMES.ClassHelperBuff_pal_bless2)
check(OUT[#OUT]:find("Bpala", 1, true) or OUT[#OUT - 1]:find("Bpala", 1, true), "blessing tooltip names the paladin")
PallyPower.opt.rf = true; upd(); check(B("pal_rf").__attr.macrotext == "/cast " .. S(25780), "PallyPower rf=true: RF wanted")
-- seal changes in combat apply after combat
INCOMBAT = true; PallyPower.opt.seal = 6; upd()
check(macro("seal"):find(S(21084), 1, true) and B("pal_seal").__attr.spell == S(21084), "no secure change in combat")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(macro("seal"):find(S(31801), 1, true) and B("pal_seal").__attr.spell == S(31801), "seal change applied after combat")
PallyPower.opt.seal = 0; upd(); check(macro("seal"):find(S(31801), 1, true), "PallyPower seal 0: own default")
PallyPower.opt.seal = 4; upd()
local before = #OUT
Slash("pal")
check(table.concat(OUT, "\n", before + 1):find(S(21084), 1, true), "/ch pal shows the PallyPower seal")
-- option off: own defaults
Slash("pallypower aus"); upd(5)
check(MH.db.profile.palUsePallyPower == false, "option off")
check(macro("seal"):find(S(31801), 1, true) and B("pal_aura").__attr.spell == S(465) and B("pal_rf").__attr.macrotext == "/cast " .. S(25780), "option off: own defaults")
check(blessIcon(1):find("spell20217", 1, true) and blessIcon(2):find("spell20911", 1, true), "option off: own blessings Kings/Sanctuary")
Slash("pallypower an"); upd(5)
check(macro("seal"):find(S(21084), 1, true), "option on again")
-- Horde default seal (PallyPower without a seal)
FACTION = "Horde"; PallyPower.opt.seal = 0; upd(); check(macro("seal"):find(S(53736), 1, true), "Horde default: Seal of Corruption")
FACTION = nil; PallyPower.opt.seal = 4; upd()
PallyPower.opt.rf = false -- the test's own change back
check(dump({ PallyPower, PallyPower_AuraAssignments, PallyPower_Assignments, PallyPower_NormalAssignments }) == snapshot, "PallyPower tables unchanged")
-- PallyPower gone (not loaded): own defaults, option greyed
PallyPower, PallyPower_AuraAssignments, PallyPower_Assignments, PallyPower_NormalAssignments, AllPallys = nil, nil, nil, nil, nil
upd(5)
check(o.args.paladin.args.palUsePallyPower.disabled() == true, "option greyed again")
check(macro("seal"):find(S(31801), 1, true) and B("pal_aura").__attr.spell == S(465) and B("pal_rf").__attr.macrotext == "/cast " .. S(25780), "without PallyPower: own defaults")
check(blessIcon(1):find("spell20217", 1, true) and blessIcon(2):find("spell20911", 1, true), "without PallyPower: own blessings")
AURAS.player = {}
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "PALLYPOWER OK"
'''

# Paladin logged in with Retribution talents.
RETLOGIN = r'''
upd()
check(M.CLASS == "PALADIN" and M.activeRota == "ret", "Ret paladin at login: " .. tostring(M.activeRota))
checkNoMage("ret paladin")
for _, k in ipairs(''' + RET_SET + r''') do check(shown(k), "Ret button shown at login: " .. k) end
check(not shown("hor") and not shown("hs"), "Prot buttons hidden at login")
check(FRAMES.ClassHelperBuff_pal_aura.__attr.spell == GetSpellInfo(7294), "Retribution Aura at login")
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "RETLOGIN OK"
'''

# Retribution priority (M.PalRetReco): seal, Avenging Wrath (+ trinkets, marker/Forbearance), the
# SimC order, Consecration TTD, Hammer of Wrath, Art of War, wait tolerance, range, AoE, RF warning.
RET_ROTA = r'''
local function reco() return M.palReco end
local function state(k) return M.buttons[k].state end
local function info() return ClassHelperFrame.info.__text end
local DE = GetLocale() == "deDE"
local AW, JOW, CS, DS, CONS, HOW, EXO, HW, PLEA = 31884, 53408, 35395, 53385, 48819, 48806, 48801, 48817, 54428
local SOV = { S(31801), 0, 0, 31801 }
local function auras(...) AURAS.player = { SOV, ... } end
local function cds(t) COOLDOWNS, COOLDOWN_DURATION = {}, {}; for id, left in pairs(t) do COOLDOWNS[S(id)] = left end end
local guidN = 0
local function newTarget(hp) guidN = guidN + 1; TARGETGUID = "GUID-ret" .. guidN; TARGET_HP = hp or 100; FireEvent("PLAYER_TARGET_CHANGED") end
check(M.activeRota == "ret", "Ret mode")
-- options
local o = opts()
check(o.args.palret and o.args.palret.hidden() == false and o.args.palret.args.palRetWait.max == 1, "Ret options group with the wait tolerance")
check(MH.db.profile.palRetWait == 0.4, "wait tolerance default 0.4 s")
check(type(o.args.palret.args.trinkets.name()) == "string", "trinket note")
-- 1) seal
INCOMBAT = false; AURAS.player = {}; cds({}); newTarget(); upd()
check(reco() == "seal" and state("seal") == "urgent", "no seal: seal, urgent: " .. tostring(reco()))
check(info():find(DE and "Kein Siegel" or "No seal", 1, true), "no-seal note: " .. info())
AURAS.player = { { S(21084), 0, 0, 21084 } }; upd()
check(reco() == "seal" and state("seal") == "glow", "another seal: wanted seal, not urgent")
-- an unknown seal (e.g. below level 64) falls back to Seal of Righteousness
KNOWN[31801] = false; upd()
check(M.PalSealId() == 21084 and macro("seal"):find("/cast " .. S(21084), 1, true), "Seal of Vengeance unknown: Righteousness: " .. macro("seal"))
check(reco() ~= "seal", "Righteousness active and wanted: no seal recommendation: " .. tostring(reco()))
KNOWN[20375] = false; Slash("aoe an"); upd()
check(M.PalSealId() == 21084 and reco() ~= "sealaoe", "Seal of Command untalented: AoE mode wants Righteousness: " .. tostring(reco()))
check(macro("sealaoe"):find("/cast " .. S(21084), 1, true), "AoE seal button casts Righteousness then: " .. macro("sealaoe"))
Slash("aoe aus"); KNOWN[31801], KNOWN[20375] = nil, nil; upd()
check(macro("seal"):find("/cast " .. S(31801), 1, true), "Vengeance known again: back")
-- 2) out of combat with a target: no Avenging Wrath, Judgement opens
auras(); upd()
check(reco() == "judge", "out of combat: Judgement first, no AW: " .. tostring(reco()))
NOTARGET = true; upd(); check(reco() == nil, "no target: nothing"); NOTARGET = nil
-- Avenging Wrath in combat
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); upd()
check(reco() == "aw" and state("aw") == "urgent", "in combat: Avenging Wrath, urgent: " .. tostring(reco()))
check(macro("aw"):find("/cast " .. S(AW), 1, true) and not macro("aw"):find("/use 1", 1, true), "AW macro without on-use trinkets: " .. macro("aw"))
-- Avenging Wrath blocked: fresh Forbearance (no AW Forbearance since 3.0.4), its hidden marker as buff or debuff
DEBUFFS.player = { { S(25771), 0, GetTime() + 110, 25771 } }; upd()
check(reco() == "judge", "Forbearance < 30 s old blocks AW: " .. tostring(reco()))
DEBUFFS.player = { { S(25771), 0, GetTime() + 60, 25771 } }; upd()
check(reco() == "aw", "older Forbearance: AW allowed")
DEBUFFS.player = {}; upd()
DEBUFFS.player = { { S(25771), 0, 0, 25771 } }; upd()
check(reco() == "judge", "Forbearance without expiry, just appeared: blocks AW: " .. tostring(reco()))
SetNow(GetTime() + 31); upd(); check(reco() == "aw", "Forbearance without expiry, seen for 31 s: AW allowed: " .. tostring(reco()))
DEBUFFS.player = { { "Avenging Wrath Marker", 0, GetTime() + 20, 61987 } }; upd()
check(reco() == "judge", "AW marker (debuff) blocks AW")
DEBUFFS.player = {}; auras({ "x", 0, GetTime() + 20, 61987 }); upd()
check(reco() == "judge", "AW marker (buff) blocks AW")
auras(); DEBUFFS.player = { { S(25771), 0, GetTime() + 110, 25771 } }; upd()
check(reco() == "aw", "marker seen this session: Forbearance alone no longer blocks: " .. tostring(reco()))
DEBUFFS.player = {}
auras(); USABLE[S(AW)] = false; upd(); check(reco() == "judge", "AW not usable: skipped"); USABLE[S(AW)] = nil
-- 3) order Judgement > CS > DS > Consecration > HoW > Exorcism (AoW) > Plea
cds({ [AW] = 100 }); upd(); check(reco() == "judge", "AW on cooldown: Judgement")
cds({ [AW] = 100, [JOW] = 5 }); upd(); check(reco() == "cs", "Judgement on cd: Crusader Strike: " .. tostring(reco()))
cds({ [AW] = 100, [JOW] = 5, [CS] = 3 }); upd(); check(reco() == "dstorm", "then Divine Storm")
cds({ [AW] = 100, [JOW] = 5, [CS] = 3, [DS] = 6 }); upd(); check(reco() == "cons", "then Consecration (TTD unknown)")
cds({ [AW] = 100, [JOW] = 5, [CS] = 3, [DS] = 6, [CONS] = 6 }); upd(); check(reco() == "plea", "HoW above 20 %, no AoW: Divine Plea: " .. tostring(reco()))
auras({ S(PLEA), 0, GetTime() + 10, PLEA }); upd(); check(reco() == nil, "Divine Plea active: nothing")
auras({ S(59578), 0, GetTime() + 10, 59578 }); upd(); check(reco() == "exo", "The Art of War: Exorcism: " .. tostring(reco()))
check(info():find(S(59578), 1, true), "AoW note: " .. info())
auras({ S(53489), 0, GetTime() + 10, 53489 }); upd(); check(reco() == "exo", "Art of War rank 1: Exorcism")
auras(); cds({ [AW] = 100, [JOW] = 5, [CS] = 3, [DS] = 6, [CONS] = 6, [PLEA] = 50 }); upd()
check(reco() == nil, "everything on cooldown: nothing")
-- Hammer of Wrath only at 20 % (3.3: Avenging Wrath does not enable it, that came in Cataclysm)
TARGET_HP = 20; upd(); check(reco() == "how", "target at 20 %: Hammer of Wrath: " .. tostring(reco()))
USABLE[S(HOW)] = false; upd(); check(reco() == nil, "HoW not usable: skipped"); USABLE[S(HOW)] = nil
TARGET_HP = 50; auras({ S(AW), 0, GetTime() + 15, AW }); upd(); check(reco() == nil, "Avenging Wrath up, 50 %: no Hammer of Wrath: " .. tostring(reco()))
auras(); upd(); check(reco() == nil, "no AW, 50 %: no HoW")
-- Consecration needs time to die >= 6 s
cds({ [AW] = 100, [JOW] = 5, [CS] = 3, [DS] = 6, [HOW] = 6, [PLEA] = 50 })
newTarget(40)
for i = 1, 36 do TARGET_HP = math.max(1, 40 - i * 1); Tick(0.15) end
check(reco() == nil, "target dies in < 6 s: no Consecration: " .. tostring(reco()))
newTarget(90)
for i = 1, 36 do TARGET_HP = 90 - i * 0.05; Tick(0.15) end
check(reco() == "cons", "target lives long: Consecration: " .. tostring(reco()))
-- 4) wait tolerance: a higher ability ready within 0.4 s keeps the glow
newTarget(); cds({ [AW] = 100 }); COOLDOWNS[S(JOW)], COOLDOWN_DURATION[S(JOW)] = 0.3, 8; upd()
check(reco() == "judge" and state("judge") == "prep", "Judgement ready in 0.3 s: stays (blue): " .. tostring(reco()) .. " " .. tostring(state("judge")))
COOLDOWNS[S(JOW)] = 0.6; upd(); check(reco() == "cs", "Judgement 0.6 s away: Crusader Strike")
MH.db.profile.palRetWait = 0; COOLDOWNS[S(JOW)] = 0.3; upd(); check(reco() == "cs", "tolerance 0: Crusader Strike")
MH.db.profile.palRetWait = 1; COOLDOWNS[S(JOW)] = 0.9; upd(); check(reco() == "judge", "tolerance 1 s: Judgement")
o.args.palret.set({ "palret", "palRetWait" }, 0.4); check(MH.db.profile.palRetWait == 0.4, "set via options")
cds({ [AW] = 100, [JOW] = 1.2 }); upd(); check(reco() == "judge", "only the GCD running: counts as ready")
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(JOW)); upd(1)
check(reco() == "cs", "right after the cast (client shows only the GCD): not Judgement again: " .. tostring(reco()))
Tick(2); cds({ [AW] = 100 })
-- 5) melee range
RANGE.target = 0; cds({ [AW] = 100, [PLEA] = 50 }); upd()
check(reco() == nil and info():find(DE and "Nahkampfreichweite" or "melee range", 1, true), "out of range: nothing, note: " .. info())
cds({ [AW] = 100, [PLEA] = 50, [JOW] = 5, [CS] = 3, [DS] = 6, [CONS] = 6 }); upd()
check(reco() == nil and not info():find(DE and "Nahkampfreichweite" or "melee range", 1, true), "out of range, melee abilities on cooldown anyway: no range note: " .. info())
RANGE.target = nil; cds({ [AW] = 100, [PLEA] = 50 }); upd(); check(reco() == "judge", "back in range")
-- 6) trinkets ride on the AW button
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED")
EQUIPPED[13] = "|Hitem:50343|h[x]|h"; EQUIPPED[14] = "|Hitem:50355|h[x]|h"; ITEM_USE[50343] = "Use"
FireEvent("UNIT_INVENTORY_CHANGED", "player"); upd()
check(macro("aw"):find("/use 13", 1, true) and not macro("aw"):find("/use 14", 1, true), "AW macro uses the on-use trinket only: " .. macro("aw"))
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); upd()
check(reco() == "aw" and state("aw") == "urgent", "AW on cooldown but trinket ready: AW button: " .. tostring(reco()))
check(info():find(DE and "Schmuckst" or "Trinket ready", 1, true), "trinket note: " .. info())
SLOT_COOLDOWNS[13] = 60; upd(); check(reco() == "judge", "trinket on cooldown too: Judgement")
ITEM_USE[50355] = "Use"; upd() -- slot 14 turns on-use in combat (swap): the macro can't follow until after combat
check(reco() == "judge" and not macro("aw"):find("/use 14", 1, true), "trinket not in the AW macro: no AW glow for it: " .. tostring(reco()))
ITEM_USE[50355] = nil
-- 7) AoE mode: DS > Consecration > Holy Wrath (undead/demon) > CS > HoW > Judgement > Exorcism
Slash("aoe an"); cds({ [AW] = 100 }); upd()
check(reco() == "sealaoe" and state("sealaoe") == "glow", "AoE mode with Seal of Vengeance: Seal of Command, not urgent: " .. tostring(reco()))
AURAS.player = { { S(20375), 0, 0, 20375 } }; upd(); check(reco() == "dstorm", "AoE: Divine Storm first: " .. tostring(reco()))
cds({ [AW] = 100, [DS] = 6 }); upd(); check(reco() == "cons", "AoE: then Consecration")
cds({ [AW] = 100, [DS] = 6, [CONS] = 6 }); upd(); check(reco() == "cs", "AoE vs humanoid: no Holy Wrath, Crusader Strike")
TARGET_TYPE = { "Untoter", "Undead" }; upd(); check(reco() == "hwrath", "AoE vs undead: Holy Wrath: " .. tostring(reco()))
TARGET_TYPE = { "D\195\164mon", "Demon" }; upd(); check(reco() == "hwrath", "AoE vs demon: Holy Wrath")
TARGET_TYPE = { "Wildtier", "Beast" }; upd(); check(reco() == "cs", "AoE vs beast: no Holy Wrath")
TARGET_TYPE = { "Untoter", "Undead" }; Slash("aoe aus"); auras(); cds({ [AW] = 100, [JOW] = 5, [CS] = 3, [DS] = 6, [CONS] = 6 }); upd()
check(reco() == "hwrath", "single target vs undead: Holy Wrath before Divine Plea: " .. tostring(reco()))
auras({ S(59578), 0, GetTime() + 10, 59578 }); upd(); check(reco() == "exo", "single target: Exorcism (AoW) before Holy Wrath: " .. tostring(reco()))
auras(); cds({ [AW] = 100, [JOW] = 5, [CS] = 3, [DS] = 6, [CONS] = 6, [HW] = 20 }); upd()
check(reco() == "plea", "Holy Wrath on cooldown: Divine Plea: " .. tostring(reco()))
TARGET_TYPE = { "Humanoid", "Humanoid" }; cds({ [AW] = 100, [JOW] = 5, [CS] = 3, [DS] = 6, [CONS] = 6 }); upd()
check(reco() == "plea", "single target vs humanoid: no Holy Wrath: " .. tostring(reco()))
TARGET_TYPE = nil
cds({ [AW] = 100, [DS] = 6, [CONS] = 6, [CS] = 3 }); Slash("aoe an"); AURAS.player = { { S(20375), 0, 0, 20375 } }; upd()
check(reco() == "judge", "AoE: Judgement after CS and HoW: " .. tostring(reco()))
Slash("aoe aus"); auras()
-- 8) Righteous Fury in Ret: warning, unless PallyPower wants it
auras({ S(25780), 0, nil, 25780 }); upd()
check(info():find(DE and "nicht gewünscht" or "not wanted", 1, true), "RF active in Ret: warning")
PallyPower = { opt = { seal = 0, rf = true } }; upd()
check(not info():find(DE and "nicht gewünscht" or "not wanted", 1, true), "PallyPower rf = true: no warning")
PallyPower = nil; auras(); upd()
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); EQUIPPED = {}; SLOT_COOLDOWNS = {}; ITEM_USE = {}; cds({}); AURAS.player = {}; upd()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "RET_ROTA OK"
'''

# A class without a module (Warrior): loads, shared parts only, nothing mage.
OTHERCLASS = r'''
upd()
check(M.CLASS == "WARRIOR" and M.classMod == nil and M.activeRota == "none", "warrior: no class module")
checkNoMage("warrior")
check(not ClassHelperFrame.__shown, "no rotation bar")
local o = opts()
check(o.args.paladin.hidden() == true, "paladin options hidden")
check(o.args.druid.hidden() == true and o.args.druidBear.hidden() == true and o.args.druidBearDef.hidden() == true, "druid options hidden")
check(FRAMES.ClassHelperButton_mangle == nil and FRAMES.ClassHelperBuff_dru_motw == nil, "no druid frames")
check(FRAMES.ClassHelperBuffBar.__shown and buffShown("flask") and buffShown("food"), "buff bar with flask and food")
check(o.args.priest.hidden() == true and o.args.priestShadow.hidden() == true, "priest options hidden")
check(FRAMES.ClassHelperButton_vt == nil and FRAMES.ClassHelperBuff_pri_form == nil, "no priest frames")
check(FRAMES.ClassHelperBuff_pal_seal == nil and FRAMES.ClassHelperButton_seal == nil, "no paladin frames")
for _, cmd in ipairs({ "help", "", "rota", "report", "debug on", "debug off", "flask", "analyse start", "analyse stop", "show", "hide", "config" }) do Slash(cmd) end
Slash("show"); check(not ClassHelperFrame.__shown, "warrior: /ch show keeps the empty bar hidden")
-- old MageHelper folder still installed: warning in chat (any class)
ADDONS_INSTALLED.MageHelper = { enabled = true }
local before = #OUT
check(M.WarnOldMageHelper() and #OUT == before + 1 and OUT[#OUT]:find("MageHelper", 1, true) and OUT[#OUT]:find("README", 1, true), "old MageHelper enabled: warning: " .. tostring(OUT[#OUT]))
ADDONS_INSTALLED.MageHelper = { enabled = false, loaded = true }; check(M.WarnOldMageHelper(), "old MageHelper loaded: warning")
ADDONS_INSTALLED.MageHelper = { enabled = false }; check(not M.WarnOldMageHelper(), "old MageHelper disabled: no warning")
ADDONS_INSTALLED.MageHelper = nil; check(not M.WarnOldMageHelper(), "no MageHelper: no warning")
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); upd(10); INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "OTHERCLASS OK"
'''

# Protection rotation, taunt and defensive slots (own Lua state). Helpers are globals so every part sees them.
PROTCOMMON = r'''
function npcGuid(id) return string.format("0xF1300%05X000001", id) end
ME = { name = "Kahuchan", class = "PALADIN" }
TANKY = { name = "Tanky", class = "WARRIOR" }
function protBase()
  INCOMBAT = true
  AURAS.player = { { S(25780), 0, 0, 25780 }, { S(31801), 0, 0, 31801 }, { S(48952), 8, GetTime() + 9, 48952 }, { S(54428), 0, GetTime() + 15, 54428 } }
  DEBUFFS, THREAT = { player = {} }, {}
  COOLDOWNS, RANGE, USABLE, BOSSES = {}, {}, {}, {}
  COOLDOWN_DURATION, SPELL_RANGE = {}, {}
  for id, d in pairs({ [53408] = 8, [20271] = 8, [53595] = 6, [48819] = 8, [61411] = 6, [48952] = 8, [48827] = 30, [62124] = 8,
                       [31789] = 8, [498] = 180, [48788] = 1200, [642] = 300, [54428] = 60, [48806] = 6 }) do COOLDOWN_DURATION[S(id)] = d end
  TARGET_HP, PLAYER_HP, NOTARGET, INSTANCE = 100, nil, nil, nil
  TARGETNAME, TARGETGUID, TARGETTARGET = "Training Dummy", nil, nil
  RAID = { ME, TANKY }
  M.lastCastAt = M.lastCastAt or {}
  for k in pairs(M.lastCastAt) do M.lastCastAt[k] = nil end
end
function reco() upd(2); OUT[#OUT + 1] = "PROTNOTE " .. tostring(M.palReco) .. " " .. tostring(M.palNote); return M.palReco, M.palNote end
function st(k) return M.buttons[k] and M.buttons[k].state end
function cl(ev, dstGUID, dstName, spell, amount)
  FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, ev, TARGETGUID or "GUID-boss", "Boss", 0xa48, dstGUID, dstName, 0x514, spell, S(spell) or "?", 1, "DEBUFF", amount)
end
function boss(npc, name, target) TARGETGUID, TARGETNAME, TARGETTARGET = npcGuid(npc), name, target end
function endCombat() INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd() end
'''

# 969 priority, look-ahead, GCD, just-cast guard, AoE mode, seal/RF, pull, Hammer of Wrath, Plea.
PROT = r'''
upd()
check(M.activeRota == "prot", "Prot at login")
protBase(); INCOMBAT = false
AURAS.player = {}
local k, n = reco()
check(k == "rf" and st("rf") == "glow", "out of combat, nothing up: Righteous Fury first (not urgent): " .. tostring(k))
AURAS.player = { { S(25780), 0, 0, 25780 } }
k, n = reco(); check(k == "seal", "RF up, no seal: seal: " .. tostring(k))
AURAS.player = { { S(25780), 0, 0, 25780 }, { S(21084), 0, 0, 21084 } }
k, n = reco(); check(k == "seal" and n:find(S(21084), 1, true), "wrong seal (Righteousness): seal, named: " .. tostring(n))
Slash("aoe an"); k = reco(); check(k == "sealaoe", "AoE mode: Seal of Command button: " .. tostring(k)); Slash("aoe aus")
AURAS.player = { { S(25780), 0, 0, 25780 }, { S(31801), 0, 0, 31801 } }
k = reco(); check(k == "avs", "out of combat with a target: Avenger's Shield on the pull: " .. tostring(k))
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
k = reco(); check(k == "hs", "in combat, Holy Shield missing: " .. tostring(k))
protBase()
k = reco(); check(k == "judge" and st("judge") == "glow", "969: Judgement first: " .. tostring(k))
COOLDOWNS[S(53408)] = 5; k = reco(); check(k == "hotr", "Judgement on CD: Hammer of the Righteous: " .. tostring(k))
COOLDOWNS[S(53595)] = 3; k = reco(); check(k == "cons", "then Consecration: " .. tostring(k))
COOLDOWNS[S(48819)] = 4; k = reco(); check(k == "sor", "then Shield of Righteousness: " .. tostring(k))
-- look-ahead: a higher one ready within 0.3 s keeps the glow (blue until clickable)
COOLDOWNS[S(53408)] = 0.2; k = reco(); check(k == "judge" and st("judge") == "prep", "Judgement in 0.2 s: still Judgement, blue: " .. tostring(k) .. " " .. tostring(st("judge")))
COOLDOWNS[S(53408)] = 0.5; k = reco(); check(k == "sor", "Judgement in 0.5 s: next ready one (SoR): " .. tostring(k))
-- the GCD alone doesn't count as a cooldown
COOLDOWNS, COOLDOWN_DURATION = { [S(53408)] = 1.5, [S(53595)] = 1.5 }, {}; k = reco(); check(k == "judge", "GCD ignored: " .. tostring(k))
-- right after its cast the spell isn't recommended again (client shows only the GCD for a moment)
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(53408)); k = reco(); check(k == "hotr", "just cast Judgement: Hammer next: " .. tostring(k))
protBase()
-- judgement of Light by option
INCOMBAT = false; Slash("richturteil licht"); INCOMBAT = true
k, n = reco(); check(k == "judge" and n:find(S(20271), 1, true), "Judgement of Light in the note: " .. tostring(n))
INCOMBAT = false; Slash("richturteil weisheit"); INCOMBAT = true
-- everything of the 969 on cooldown: Hammer of Wrath <= 20 %, Avenger's Shield, Divine Plea, then the next one
COOLDOWNS = { [S(53408)] = 5, [S(53595)] = 3, [S(48819)] = 6, [S(61411)] = 2.5 }
TARGET_HP = 15; k = reco(); check(k == "how", "target at 15 %: Hammer of Wrath: " .. tostring(k))
TARGET_HP = 100; k = reco(); check(k == "avs", "Avenger's Shield when ready: " .. tostring(k))
COOLDOWNS[S(48827)] = 10; AURAS.player[4] = nil; k = reco(); check(k == "plea", "Divine Plea missing: " .. tostring(k))
COOLDOWNS[S(54428)] = 50; k, n = reco(); check(k == "sor" and st("sor") == "prep", "nothing ready: the next one (SoR 2.5 s), blue: " .. tostring(k) .. " " .. tostring(st("sor")))
-- not usable (e.g. mana) / out of range is skipped
protBase(); USABLE[S(53408)] = false; k = reco(); check(k == "hotr", "Judgement not usable: skipped: " .. tostring(k))
protBase(); RANGE.target = 0; COOLDOWNS[S(48827)] = 10; k = reco(); check(k ~= "hotr" and k ~= "sor" and k ~= "cons", "out of melee: no melee abilities: " .. tostring(k))
protBase(); for _, id in ipairs({ 53408, 53595, 61411 }) do SPELL_RANGE[S(id)] = 0 end; k = reco(); check(k == "avs", "out of melee in combat: Avenger's Shield (pull): " .. tostring(k))
-- AoE mode: Hammer and Consecration first
protBase(); AURAS.player[2] = { S(20375), 0, 0, 20375 }
Slash("aoe an"); k, n = reco(); check(k == "hotr", "AoE: Hammer first: " .. tostring(k))
COOLDOWNS[S(53595)] = 4; k = reco(); check(k == "cons", "AoE: then Consecration: " .. tostring(k))
Slash("aoe aus")
-- no target: only buffs
protBase(); NOTARGET = true; k = reco(); check(k == nil, "no target, buffs up: nothing: " .. tostring(k)); NOTARGET = nil
endCombat()
-- /ch hide|show in combat: the bar parents secure buttons, so the change waits for the end of combat
check(ClassHelperFrame.__shown, "bar shown before the combat test")
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
local before = #OUT
Slash("hide"); check(ClassHelperFrame.__shown and M.barShownPending and #OUT == before + 1, "/ch hide in combat: deferred, with a note: " .. tostring(OUT[#OUT]))
Slash("show"); Slash("hide"); check(#OUT == before + 1, "in-combat note only once")
FRAMES.ClassHelperMinimapButton.__scripts.OnClick(FRAMES.ClassHelperMinimapButton); check(ClassHelperFrame.__shown, "minimap click in combat: deferred")
FRAMES.ClassHelperMinimapButton.__scripts.OnClick(FRAMES.ClassHelperMinimapButton)
endCombat(); check(not ClassHelperFrame.__shown and not M.barShownPending, "hidden after combat")
opts().args.general.args.shown.set(nil, true); check(ClassHelperFrame.__shown, "option shows the bar out of combat")
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "PROT OK"
'''

# Taunt rules: Festergut stacks, me as the boss's target, HoR on cooldown -> RD, boss not targeted,
# Saurfang Rune of Blood, Gormok heroic threshold, reset on combat end, options.
TAUNT = r'''
protBase(); FireEvent("PLAYER_REGEN_DISABLED")
INSTANCE = { type = "raid", difficulty = 2, dynamic = 0 }
local GB, MP = 72553, 72451
-- swap-debuff stacks on a unit (read by UnitDebuff, not from the combat log)
local function stacks(unit, id, n, exp) DEBUFFS[unit] = n > 0 and { { S(id), n, exp or (GetTime() + 90), id } } or {} end
boss(36626, "Fauldarm", TANKY); upd(4)
stacks("targettarget", GB, 5)
check(M.PalUnitStacks("targettarget", M.PAL_RULE_BY_NPC[36626]) == 5, "Gastric Bloat stacks read from the other tank's auras")
local k, n = reco(); check(k ~= "hor" and k ~= "rd", "5 stacks: no taunt yet: " .. tostring(k))
stacks("targettarget", GB, 6)
k, n = reco(); check(k == "hor" and st("hor") == "urgent", "6 stacks on the other tank: Hand of Reckoning urgent: " .. tostring(k) .. " " .. tostring(st("hor")))
check(n:find("Tanky", 1, true) and n:find("6", 1, true), "note names the tank and stacks: " .. tostring(n))
check(n:find(" | ", 1, true) and n:find(S(53408), 1, true), "taunt note carries the rotation note: " .. tostring(n))
-- the auras decide: a stale/odd combat log event changes nothing, no event at all is fine too
cl("SPELL_AURA_REMOVED", "GUID-Tanky", "Tanky", GB); k = reco(); check(k == "hor", "combat log REMOVED without the aura gone: still taunt")
-- my own stacks still up: no taunt (a new stack on top would add up towards 10 = explosion)
DEBUFFS.player = { { S(GB), 3, GetTime() + 60, GB } }
k, n = reco(); check(k ~= "hor" and k ~= "rd", "own Gastric Bloat still up: no taunt: " .. tostring(k))
DEBUFFS.player = { { S(GB), 3, GetTime() + 1, GB } }
k, n = reco(); check(k == "hor" and st("hor") == "prep", "own stacks about to fall off: blue only, not red: " .. tostring(k) .. " " .. tostring(st("hor")))
check(n:find("3", 1, true), "note shows my own stacks: " .. tostring(n))
local OB = FRAMES.ClassHelperOneButton
check(OB.currentKey == "hor" and OB.state == "prep" and OB.label:GetText() == M.L("GLEICH"), "one-button: prep taunt shown 'not yet', not as click-now: " .. tostring(OB.state) .. " " .. tostring(OB.label:GetText()))
DEBUFFS.player = {}
k = reco(); check(k == "hor" and st("hor") == "urgent", "own stacks gone: red: " .. tostring(st("hor")))
check(OB.currentKey == "hor" and OB.state == "urgent" and OB.label:GetText() == M.L("JETZT"), "one-button: urgent taunt is click-now: " .. tostring(OB.state))
-- Festergut safety: the other tank one below the explosion (9): red even while my own stacks are up
check(M.PAL_FESTER_EMERGENCY == 9 and M.PAL_RULE_BY_NPC[36626].emergency == 9, "Festergut emergency threshold 9")
DEBUFFS.player = { { S(GB), 3, GetTime() + 60, GB } }; stacks("targettarget", GB, 8)
k = reco(); check(k ~= "hor" and k ~= "rd", "8 stacks on the other tank, mine up: no taunt: " .. tostring(k))
stacks("targettarget", GB, 9)
k, n = reco(); check(k == "hor" and st("hor") == "urgent", "EMERGENCY: 9 stacks on the other tank: red although mine are up: " .. tostring(k) .. " " .. tostring(st("hor")))
check(n:find(GetLocale() == "deDE" and "Notfall" or "Emergency", 1, true) and n:find("Tanky", 1, true) and n:find("9", 1, true), "emergency note: " .. tostring(n))
THREAT.target = { true, 3, 100, 100 }; k = reco(); check(k ~= "hor" and k ~= "rd", "emergency, but I tank (threat): no taunt: " .. tostring(k)); THREAT.target = nil
DEBUFFS.player = {}; stacks("targettarget", GB, 6); reco()
-- I tank the boss (threat API): never taunt
THREAT.target = { true, 3, 100, 100 }; k = reco(); check(k ~= "hor" and k ~= "rd", "tanking by threat: no taunt: " .. tostring(k))
THREAT.target = nil
-- I am the boss's target: never taunt
TARGETTARGET = ME; k = reco(); check(k ~= "hor" and k ~= "rd", "boss targets me: no taunt: " .. tostring(k))
-- the boss's target just changed (a target flip during a cast): no taunt until it is stable 0.5 s
TARGETTARGET = TANKY; k = reco(); check(k ~= "hor" and k ~= "rd", "boss target changed 0.3 s ago: no taunt yet: " .. tostring(k))
reco(); k = reco(); check(k == "hor", "boss target stable: taunt: " .. tostring(k))
-- Hand of Reckoning on cooldown: Righteous Defense on the boss's target
COOLDOWNS[S(62124)] = 5; k, n = reco(); check(k == "rd" and st("rd") == "urgent", "HoR on cooldown: Righteous Defense: " .. tostring(k))
check(n:find(S(62124), 1, true), "RD note says HoR is not ready: " .. tostring(n))
COOLDOWNS[S(31789)] = 6; k = reco(); check(k ~= "hor" and k ~= "rd", "both on longer cooldown: rotation: " .. tostring(k))
COOLDOWNS[S(62124)] = 1.8; k = reco(); check(k == "hor" and st("hor") == "prep", "HoR in 1.8 s: shown blue: " .. tostring(k) .. " " .. tostring(st("hor")))
COOLDOWNS = {}
-- a taunt just cast: wait for the boss to turn
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(62124)); k = reco(); check(k ~= "hor" and k ~= "rd", "taunt just cast: no second one: " .. tostring(k))
for p in pairs(M.lastCastAt) do M.lastCastAt[p] = nil end
-- the boss isn't my target (boss1 only): no taunt button (the macros act on my target), hint in the note
TARGETGUID, TARGETNAME, TARGETTARGET = npcGuid(37000), "Gasspore", nil
BOSSES.boss1 = { name = "Fauldarm", guid = npcGuid(36626), target = TANKY }; DEBUFFS.boss1target = DEBUFFS.targettarget
k, n = reco(); check(k ~= "hor" and k ~= "rd", "boss not targeted: no taunt button: " .. tostring(k))
check(n and n:find(GetLocale() == "deDE" and "Boss ins Ziel" or "target the boss", 1, true) and n:find("Tanky", 1, true), "hint to target the boss, with the reason: " .. tostring(n))
BOSSES = {}; boss(36626, "Fauldarm", TANKY)
-- option: threshold 7
MH.db.profile.palT_festerN = 7; k = reco(); check(k ~= "hor", "threshold 7: 6 stacks no taunt: " .. tostring(k))
MH.db.profile.palT_festerN = 6; MH.db.profile.palT_fester = false; k = reco(); check(k ~= "hor", "rule off: no taunt")
MH.db.profile.palT_fester = true; MH.db.profile.palTaunt = false; k = reco(); check(k ~= "hor", "taunt off: no taunt")
MH.db.profile.palTaunt = true
-- the other tank's stacks gone (aura removed): no taunt
stacks("targettarget", GB, 0); k = reco(); check(k ~= "hor", "other tank's aura gone: no taunt: " .. tostring(k))
endCombat()
-- Saurfang: Rune of Blood on the other tank -> taunt at once
protBase(); FireEvent("PLAYER_REGEN_DISABLED")
boss(37813, "Todesbringer Saurfang", TANKY); upd(4)
k = reco(); check(k ~= "hor", "Saurfang without rune: no taunt: " .. tostring(k))
-- a swing whose damage equals the rune's spell ID is no rune (only SPELL_* events carry spell IDs)
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE", TARGETGUID, "Boss", 0xa48, "GUID-Tanky", "Tanky", 0x514, 72410, 0, 1)
k = reco(); check(k ~= "hor", "SWING_DAMAGE of 72410: no rune: " .. tostring(k))
cl("SPELL_CAST_SUCCESS", "GUID-Tanky", "Tanky", 72410)
k, n = reco(); check(k == "hor" and st("hor") == "urgent", "SAURFANG: Rune of Blood on the other tank: taunt: " .. tostring(k))
-- my death mid-fight: UnitAffectingCombat is false while dead, the rune mark must stay
PLAYER_IS_DEAD = true; INCOMBAT = false; upd(2)
check((M.palProt.marks["GUID-Tanky"] or {}).saurfang ~= nil and M.palProt.inCombat, "dead (out of combat by the API): tracking kept")
PLAYER_IS_DEAD = nil; INCOMBAT = true; k = reco(); check(k == "hor", "battle res, back in combat: rune still counts: " .. tostring(k))
TARGETTARGET = ME; k = reco(); check(k ~= "hor", "SAURFANG: boss on me: no taunt")
TARGETTARGET = TANKY; upd(4); SetNow(GetTime() + 21); k = reco(); check(k ~= "hor", "SAURFANG: rune too old: no taunt: " .. tostring(k))
-- boss change resets: Saurfang's marks don't carry over
cl("SPELL_CAST_SUCCESS", "GUID-Tanky", "Tanky", 72410)
boss(34796, "Gormok der Pfähler", TANKY); reco()
check(not (M.palProt.marks["GUID-Tanky"] or {}).saurfang, "boss change: other rules reset")
-- Gormok: 3 stacks normal, 2 heroic (also ICC-style dynamic heroic flag)
INSTANCE = { type = "raid", difficulty = 2, dynamic = 0, isDynamic = false }
stacks("targettarget", 66331, 2)
k = reco(); check(k ~= "hor", "Gormok normal: 2 stacks no taunt: " .. tostring(k))
INSTANCE.difficulty = 4; check(M.PalHeroic(), "difficulty 4 = heroic")
k = reco(); check(k == "hor", "Gormok heroic: 2 stacks taunt: " .. tostring(k))
INSTANCE = { type = "raid", difficulty = 2, dynamic = 1 }; check(M.PalHeroic(), "dynamic heroic flag (ICC) = heroic")
INSTANCE = { type = "raid", difficulty = 2, dynamic = 0 }; check(not M.PalHeroic(), "25 normal")
-- Lich King Soul Reaper: off by default, heroic only
boss(36597, "Der Lichkönig", TANKY)
cl("SPELL_CAST_SUCCESS", "GUID-Tanky", "Tanky", 69409)
k = reco(); check(k ~= "hor", "Soul Reaper rule off by default: " .. tostring(k))
MH.db.profile.palT_lk = true; k = reco(); check(k ~= "hor", "Soul Reaper rule: not on normal")
INSTANCE.dynamic = 1; k = reco(); check(k == "hor", "Soul Reaper rule on, heroic: taunt: " .. tostring(k))
MH.db.profile.palT_lk = false
-- Putricide's Mutated Plague: never left to fall off, the tanks alternate A2/B2/A3/B3 ("leapfrog")
boss(36678, "Professor Seuchenmord", TANKY); DEBUFFS.player = {}
stacks("targettarget", MP, 1); k = reco(); check(k ~= "hor", "PUTRI: 1 stack: no taunt: " .. tostring(k))
stacks("targettarget", MP, 2); k = reco(); check(k == "hor", "PUTRI: other 2, mine 0: taunt: " .. tostring(k))
DEBUFFS.player = { { S(MP), 2, GetTime() + 40, MP } }; stacks("targettarget", MP, 2, GetTime() + 50)
k = reco(); check(k == "hor" and st("hor") == "urgent", "PUTRI: 2 vs 2, theirs newer: taunt although mine are up: " .. tostring(k))
stacks("targettarget", MP, 2, GetTime() + 30); k = reco(); check(k ~= "hor", "PUTRI: 2 vs 2, mine newer (just taunted): no taunt back: " .. tostring(k))
stacks("targettarget", MP, 3, GetTime() + 55); k = reco(); check(k == "hor", "PUTRI: they 3, me 2: taunt: " .. tostring(k))
DEBUFFS.player = { { S(MP), 4, GetTime() + 40, MP } }; k = reco(); check(k ~= "hor", "PUTRI: I have more: no taunt: " .. tostring(k))
DEBUFFS.player = {}
endCombat()
-- options: groups shown for paladins, valid, all texts translated
local o = opts()
local function txt(v) if type(v) == "function" then return v() end return v end
check(o.args.paladinProtTaunt.hidden() == false and o.args.paladinProtDef.hidden() == false, "Prot option groups shown")
check(MH.db.profile.palD_stomp == false, "Gormok Stomp defensive off by default")
for _, g in ipairs({ "paladinProtTaunt", "paladinProtDef" }) do
  OUT[#OUT + 1] = "PROTOPT " .. txt(o.args[g].name)
  for key, a in pairs(o.args[g].args) do
    local nm = txt(a.name)
    check(type(nm) == "string" and nm ~= "", "option name: " .. key)
    OUT[#OUT + 1] = "PROTOPT " .. nm .. " | " .. tostring(txt(a.desc) or "")
    if a.disabled then a.disabled() end
  end
end
o.args.paladinProtTaunt.set({ "paladinProtTaunt", "palT_dwN" }, 4); check(MH.db.profile.palT_dwN == 4, "threshold option sets")
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "TAUNT OK"
'''

# Defensive slot: boss moments and health thresholds, Forbearance, cooldowns.
DEFENSIVE = r'''
protBase(); FireEvent("PLAYER_REGEN_DISABLED")
boss(36597, "Der Lichkönig", ME)
cl("SPELL_CAST_SUCCESS", "GUID-player", "Kahuchan", 69409)
local k, n = reco(); check(k == "dprot" and st("dprot") == "urgent", "DEFENSIVE: Soul Reaper on me: Divine Protection: " .. tostring(k))
check(n:find(S(69409), 1, true), "note names Soul Reaper: " .. tostring(n))
DEBUFFS.player = { { S(25771), 0, GetTime() + 60, 25771 } }
k = reco(); check(k ~= "dprot", "Forbearance: no Divine Protection: " .. tostring(k))
DEBUFFS.player = {}; COOLDOWNS[S(498)] = 60; k = reco(); check(k ~= "dprot", "DP on cooldown: none: " .. tostring(k))
COOLDOWNS = {}; AURAS.player[#AURAS.player + 1] = { S(498), 0, GetTime() + 10, 498 }
k = reco(); check(k ~= "dprot", "DP already up: none: " .. tostring(k))
protBase(); SetNow(GetTime() + 7); k = reco(); check(k ~= "dprot", "Soul Reaper moment over: " .. tostring(k))
MH.db.profile.palD_reaper = false; cl("SPELL_CAST_SUCCESS", "GUID-player", "Kahuchan", 69409); k = reco()
check(k ~= "dprot", "Soul Reaper toggle off"); MH.db.profile.palD_reaper = true
SetNow(GetTime() + 7); cl("SPELL_CAST_SUCCESS", "GUID-Tanky", "Tanky", 69409); k = reco(); check(k ~= "dprot", "Soul Reaper on the other tank: no DP for me")
endCombat()
-- Saurfang Frenzy while he attacks me
protBase(); boss(37813, "Todesbringer Saurfang", ME); THREAT.target = { true, 3, 100, 100 }
cl("SPELL_AURA_APPLIED", TARGETGUID, "Saurfang", 72737)
k = reco(); check(k == "dprot", "Saurfang Frenzy, I tank him (threat): DP: " .. tostring(k))
TARGETTARGET = TANKY; THREAT.target = nil; k = reco(); check(k ~= "dprot", "Frenzy while the other tank tanks: no DP: " .. tostring(k))
TARGETTARGET = ME; k = reco(); check(k ~= "dprot", "Frenzy, boss targets me but the threat API says not tanking (cast flip): no DP: " .. tostring(k))
TARGETNAME, TARGETGUID, THREAT.target = "Training Dummy", nil, { true, 3, 100, 100 }
k = reco(); check(k ~= "dprot", "Frenzy without the boss found: no DP: " .. tostring(k))
endCombat()
-- Ardent Defender's lockout is a debuff: shown in the health note
protBase(); PLAYER_HP = 30; DEBUFFS.player = { { S(66233), 0, GetTime() + 100, 66233 } }
k, n = reco(); check(k == "dprot" and n:find(S(66233), 1, true), "Ardent Defender (debuff) named in the note: " .. tostring(n))
PLAYER_HP = nil; endCombat()
-- Festergut: Pungent Blight cast, and expected after the 3rd inhale
protBase(); boss(36626, "Fauldarm", ME)
cl("SPELL_CAST_START", nil, nil, 69195)
k = reco(); check(k == "dprot", "Pungent Blight cast: DP: " .. tostring(k))
SetNow(GetTime() + 5); k = reco(); check(k ~= "dprot", "Pungent moment over")
cl("SPELL_AURA_APPLIED_DOSE", TARGETGUID, "Fauldarm", 69166, 3)
k = reco(); check(k ~= "dprot", "3rd inhale: not yet")
PLAYER_IS_DEAD = true; INCOMBAT = false; upd(2); check(M.palProt.pungentAt ~= nil, "dead: expected Pungent Blight kept")
PLAYER_IS_DEAD = nil; INCOMBAT = true
SetNow(GetTime() + 32); k = reco(); check(k == "dprot", "about 33 s after the 3rd inhale: DP: " .. tostring(k))
endCombat()
-- Gormok Staggering Stomp, Sindragosa buffet stacks on me
protBase(); boss(34796, "Gormok der Pfähler", ME)
cl("SPELL_CAST_START", nil, nil, 66330); k = reco(); check(k ~= "dprot", "Gormok Stomp: off by default: " .. tostring(k))
MH.db.profile.palD_stomp = true
cl("SPELL_CAST_START", nil, nil, 66330); k = reco(); check(k == "dprot", "Gormok Stomp switched on: DP: " .. tostring(k))
MH.db.profile.palD_stomp = false
endCombat()
protBase(); boss(36853, "Sindragosa", ME)
DEBUFFS.player = { { S(70127), 4, GetTime() + 8, 70127 } }; k = reco(); check(k ~= "dprot", "buffet 4 on me: no DP")
DEBUFFS.player = { { S(70127), 5, GetTime() + 8, 70127 } }; k = reco(); check(k == "dprot", "buffet 5 on me: DP: " .. tostring(k))
endCombat()
-- health thresholds
protBase()
PLAYER_HP = 50; k = reco(); check(k ~= "dprot" and k ~= "loh", "50 % health: nothing defensive")
PLAYER_HP = 30; k, n = reco(); check(k == "dprot" and st("dprot") == "urgent", "HP threshold 35 %: DP: " .. tostring(k))
PLAYER_HP = 10; k = reco(); check(k == "loh" and st("loh") == "urgent", "HP 10 %: Lay on Hands: " .. tostring(k))
COOLDOWNS[S(48788)] = 600; k = reco(); check(k == "dprot", "LoH on cooldown: DP: " .. tostring(k))
MH.db.profile.palDefDS = true; PLAYER_HP = 8; k = reco(); check(k == "dshield", "Divine Shield option on, 8 %: bubble: " .. tostring(k))
MH.db.profile.palDefDS = false
DEBUFFS.player = { { S(25771), 0, GetTime() + 60, 25771 } }; k = reco(); check(k ~= "dprot" and k ~= "loh" and k ~= "dshield", "Forbearance: no DP/LoH/bubble: " .. tostring(k))
DEBUFFS.player = {}; MH.db.profile.palDefHp = false; PLAYER_HP = 10; COOLDOWNS = {}; k = reco(); check(k ~= "loh" and k ~= "dprot", "thresholds off: nothing")
MH.db.profile.palDefHp = true; INCOMBAT = false; k = reco(); check(k ~= "loh", "out of combat: no defensives")
PLAYER_HP = nil
endCombat()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "DEFENSIVE OK"
'''

# ---------------------------------------------------------------------------------------------
# Druid (bear): own Lua state per language, class and talents fixed at login (Feral Combat most points).
# ---------------------------------------------------------------------------------------------
BEAR_SET = '{ "croar", "growl", "sinst", "bark", "frenz", "enrage", "ff", "mangle", "lacerate", "berserk", "maul", "swipe", "bash" }'
CAT_SET = '{ "c_ff", "c_tf", "c_berserk", "c_sr", "c_rip", "c_fb", "c_mangle", "c_rake", "c_shred", "c_swipe", "c_maim" }'

# Login without a form (no bar), shapeshifting, mode setting, talents, combat switch, buttons, buff bar,
# options, slash commands.
DRUID_LOGIN = r'''
upd()
check(M.CLASS == "DRUID" and M.classMod ~= nil and M.activeRota == "none", "druid logs in without a form: no bar: " .. tostring(M.activeRota))
checkNoMage("druid")
check(not ClassHelperFrame.__shown, "no bar in caster form")
check(buffShown("flask") and buffShown("food") and buffShown("dru_motw") and buffShown("dru_form"), "druid buff bar: Mark, form, flask, food")
check(FRAMES.ClassHelperBuff_pal_seal == nil and FRAMES.ClassHelperButton_seal == nil, "no paladin frames")
local o = opts()
check(o.args.druid.hidden() == false and o.args.druidBear.hidden() == false and o.args.druidBearDef.hidden() == false, "druid option groups shown")
check(o.args.paladin.hidden() == true and o.args.paladinProtTaunt.hidden() == true, "paladin option groups hidden")
for _, g in ipairs({ o.args.druid, o.args.druidBear, o.args.druidBearDef }) do
  for k, a in pairs(g.args) do
    if type(a.name) == "function" then check(type(a.name()) == "string", "option name text: " .. k) end
    if type(a.desc) == "function" then check(type(a.desc()) == "string", "option desc text: " .. k) end
    if a.values then check(type(a.values()) == "table", "option values: " .. k) end
  end
end
local p = MH.db.profile
check(p.druRotationMode == "auto" and p.druAoeMode == "auto" and p.druAoeCount == 3 and p.druMaulRage == 40 and p.druSwipeRage == 30, "druid defaults")
check(p.druBerserk == true and p.druEnrage == true and p.druBash == false and p.druDef == true and p.druTaunt == true, "druid default toggles")
local B = function(k) return FRAMES["ClassHelperBuff_" .. k] end
check(isRed(B("dru_motw")) and isRed(B("dru_form")), "nothing up: Mark and form red")
check(B("dru_motw").__attr.macrotext == "/cast [@player,nogroup] " .. S(48469) .. "; [@player] " .. S(48470), "Mark macro: alone Mark, in a group Gift: " .. tostring(B("dru_motw").__attr.macrotext))
check(B("dru_form").__attr.macrotext == "/cast !" .. S(9634), "form macro never cancels the form: " .. tostring(B("dru_form").__attr.macrotext))
AURAS.player = { { S(48469), 0, GetTime() + 3000, 48469 } }; upd()
check(isGreen(B("dru_motw")), "Mark of the Wild up: green")
AURAS.player = { { S(48470), 0, GetTime() + 3000, 48470 } }; upd()
check(isGreen(B("dru_motw")), "Gift of the Wild counts too")
AURAS.player = {}
FRAMES.ClassHelperBuff_dru_motw.__scripts.OnEnter(FRAMES.ClassHelperBuff_dru_motw)
FRAMES.ClassHelperBuff_dru_form.__scripts.OnEnter(FRAMES.ClassHelperBuff_dru_form)

-- cat form: the cat bar (Feral Combat has most points, the form decides between bear and cat)
PLAYER_FORM = 768; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
check(M.activeRota == "cat" and ClassHelperFrame.__shown, "cat form: cat bar: " .. tostring(M.activeRota))
for _, k in ipairs(''' + CAT_SET + r''') do check(shown(k), "cat button shown: " .. k) end
for _, k in ipairs(''' + BEAR_SET + r''') do check(not shown(k), "bear button hidden in cat form: " .. k) end
check(buffShown("dru_form_cat") and not buffShown("dru_form") and not buffShown("dru_form_owl") and isGreen(B("dru_form_cat")), "cat form: cat form entry (green), no bear entry")
check(B("dru_form_cat").__attr.macrotext == "/cast !" .. S(768), "cat form macro never cancels the form: " .. tostring(B("dru_form_cat").__attr.macrotext))
check(B("flask").flaskKey == "endlessrage", "cat flask: Endless Rage: " .. tostring(B("flask").flaskKey))
FRAMES.ClassHelperBuff_dru_form_cat.__scripts.OnEnter(FRAMES.ClassHelperBuff_dru_form_cat)
PLAYER_FORM = nil; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
check(M.activeRota == "none" and buffShown("dru_form_cat") and not buffShown("dru_form"), "no form after cat: the cat entry stays (Feral form used last)")
PLAYER_FORM = 9634; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
check(M.activeRota == "bear" and ClassHelperFrame.__shown, "Dire Bear Form: bear bar: " .. tostring(M.activeRota))
for _, k in ipairs(''' + BEAR_SET + r''') do check(shown(k), "bear button shown: " .. k) end
check(isGreen(B("dru_form")), "bear form: form entry green")
check(B("flask").flaskKey == "stoneblood", "bear flask: Stoneblood")
-- fixed macros, names from GetSpellInfo
check(macro("mangle") == "#showtooltip " .. S(48564) .. "\n/cast " .. S(48564), "Mangle macro: " .. macro("mangle"))
check(macro("growl"):find("/cast [@target,harm,nodead] " .. S(6795), 1, true), "Growl on the target: " .. macro("growl"))
check(macro("croar"):find("/cast " .. S(5209), 1, true) and macro("lacerate"):find("/cast " .. S(48568), 1, true) and macro("swipe"):find("/cast " .. S(48562), 1, true), "Roar, Lacerate, Swipe macros")
check(macro("maul"):find("/cast " .. S(48480), 1, true) and macro("berserk"):find("/cast " .. S(50334), 1, true) and macro("bark"):find("/cast " .. S(22812), 1, true), "Maul, Berserk, Barkskin macros")
check(not macro("mangle"):find("/use 10", 1, true), "no mage gloves line in druid macros")
check(not shown("seal") and FRAMES.ClassHelperButton_lb == nil, "no paladin or mage buttons")
-- Bear Form (not Dire) counts too
PLAYER_FORM = 5487; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd(); check(M.activeRota == "bear", "Bear Form: bar stays")
PLAYER_FORM = 9634; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
-- back out of the form: bar hidden again (also through the options and /ch rota)
PLAYER_FORM = nil; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
check(M.activeRota == "none" and not ClassHelperFrame.__shown, "no form: bar hidden")
-- other talent trees: auto shows nothing, the fixed mode still does
PLAYER_FORM = 9634; PLAYER_TALENTS = { 55, 8, 16 }; FireEvent("UPDATE_SHAPESHIFT_FORM"); FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "none" and not ClassHelperFrame.__shown, "bear form with Balance talents: auto mode shows no bar")
Slash("rota baer"); upd()
check(p.druRotationMode == "bear" and M.activeRota == "bear" and ClassHelperFrame.__shown, "/ch rota baer: bar in any bear form")
Slash("rota auto"); upd()
check(p.druRotationMode == "auto" and M.activeRota == "none", "/ch rota auto: back to talents")
PLAYER_TALENTS = { 8, 55, 16 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "bear", "respec to Feral Combat: bar")
PLAYER_TALENTS = { 20, 20, 20 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "none", "no tree with the most points: no bar")
PLAYER_TALENTS = { 8, 55, 16 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
-- form change in combat: the bar waits for the end of combat (secure buttons)
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
PLAYER_FORM = nil; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
check(M.activeRota == "bear" and ClassHelperFrame.__shown and M.rotaPending, "form lost in combat: switch pending")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(M.activeRota == "none" and not ClassHelperFrame.__shown, "after combat: bar hidden")
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
PLAYER_FORM = 9634; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
check(M.activeRota == "none", "bear form taken in combat: bar after combat")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(M.activeRota == "bear" and ClassHelperFrame.__shown, "after combat: bear bar")
-- option and slash commands
o.args.druid.args.druRotationMode.set(nil, "bear"); check(p.druRotationMode == "bear", "option: fixed bear mode")
o.args.druid.args.druRotationMode.set(nil, "auto")
local before = #OUT
for _, cmd in ipairs({ "help", "rota", "rota xyz", "aoe", "aoe an", "aoe aus", "aoe auto", "aoe xyz", "spott", "spott aus", "taunt on", "zermalmen", "zermalmen 50", "maul 45", "baer", "bear", "druide", "config" }) do Slash(cmd) end
check(#OUT > before + 10, "druid slash commands print")
check(p.druMaulRage == 45 and p.druTaunt == true and p.druAoeMode == "auto", "slash commands changed the settings")
Slash("zermalmen 5"); check(p.druMaulRage == 20, "Maul rage is clamped")
Slash("zermalmen 100000"); check(p.druMaulRage == 100, "Maul rage is clamped (top)")
Slash("maul 40")
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "DRUID_LOGIN OK"
'''

BEARCOMMON = r'''
ME = { name = "Kahuchan", class = "DRUID" }
TANKY = { name = "Tanky", class = "WARRIOR" }
-- debuff entry on the target: { name, stacks, expires, spellId, caster }
function deb(id, count, remain, caster) return { S(id), count or 0, GetTime() + remain, id, caster } end
function bearBase()
  INCOMBAT = false
  PLAYER_TALENTS = { 8, 55, 16 }; PLAYER_FORM = 9634; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
  INCOMBAT = true
  AURAS.player = {}; DEBUFFS = { player = {}, target = {} }; THREAT = {}
  COOLDOWNS, RANGE, USABLE, SPELL_RANGE, KNOWN, CURRENT, CASTING = {}, {}, {}, {}, {}, {}, {}
  COOLDOWN_DURATION = {}
  for id, d in pairs({ [48564] = 6, [16857] = 6, [6795] = 8, [5209] = 180, [50334] = 180, [22812] = 60, [61336] = 180, [22842] = 180, [5229] = 60, [8983] = 30 }) do COOLDOWN_DURATION[S(id)] = d end
  PLAYER_MANA, PLAYER_HP, TARGET_HP, NOTARGET = 20, nil, 100, nil
  TARGETNAME, TARGETGUID, TARGETTARGET = "Training Dummy", nil, ME
  RAID = { ME, TANKY }
  local p = MH.db.profile
  p.druAoeMode, p.druAoeCount, p.druMaulRage, p.druSwipeRage, p.druBerserk, p.druEnrage, p.druBash = "auto", 3, 40, 30, true, true, false
  p.druDef, p.druDefSIPct, p.druDefFRPct, p.druDefFRRage, p.druDefBarkPct, p.druTaunt, p.druRoarCount = true, 35, 45, 30, 70, true, 2
  for k in pairs(M.lastCastAt) do M.lastCastAt[k] = nil end
  M.DruTrackReset()
end
function reco() upd(2); OUT[#OUT + 1] = "BEARNOTE " .. tostring(M.druReco) .. " " .. tostring(M.druNote); return M.druReco, M.druNote end
function st(k) return M.buttons[k] and M.buttons[k].state end
-- 3.3.5 combat log: timestamp, event, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, amount (SWING_DAMAGE)
function hitMe(guid, amount) FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE", guid, "Mob", 0xa48, "GUID-player", "Kahuchan", 0x511, amount or 1, 0) end
function hitOther(guid) FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE", guid, "Mob", 0xa48, "GUID-Tanky", "Tanky", 0x514, 100, 0) end
-- the usual full-debuff state: Faerie Fire, Mangle, own Lacerate
function allDebuffs(stacks, lacRemain) DEBUFFS.target = { deb(16857, 0, 20), deb(33878, 0, 20), deb(48568, stacks or 5, lacRemain or 15) } end
'''

# Single-target priority, readiness, thresholds, AoE mode.
BEAR_ROTA = r'''
upd()
local p = MH.db.profile
bearBase(); INCOMBAT = false
check(M.activeRota == "bear", "bear bar for the rotation tests")
-- out of combat: Enrage, then Faerie Fire (Feral) as the pull
local k, n = reco(); check(k == "enrage" and st("enrage") == "glow" and n:find(S(5229), 1, true), "out of combat: Enrage before the pull: " .. tostring(k))
p.druEnrage = false; k = reco(); check(k == "ff", "Enrage switched off: Faerie Fire pull: " .. tostring(k)); p.druEnrage = true
AURAS.player = { { S(5229), 0, GetTime() + 8, 5229 } }
k, n = reco(); check(k == "ff" and n:find(S(16857), 1, true), "Enrage up: Faerie Fire (Feral) as the pull: " .. tostring(k))
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); AURAS.player = {}
k = reco(); check(k == "ff", "in combat the Faerie Fire debuff is missing: " .. tostring(k))
DEBUFFS.target = { deb(16857, 0, 20) }
k = reco(); check(k == "mangle" and st("mangle") == "glow", "Mangle debuff missing: " .. tostring(k))
DEBUFFS.target = { deb(16857, 0, 20), deb(33878, 0, 0.4) }
k = reco(); check(k == "mangle", "Mangle debuff ends within 0.5 s: renew: " .. tostring(k))
DEBUFFS.target = { deb(16857, 0, 20), deb(33878, 0, 1.2) }
k = reco(); check(k == "lacerate", "Mangle debuff has 0.9 s: not renewed yet, Lacerate: " .. tostring(k))
DEBUFFS.target = { deb(770, 0, 20), deb(46857, 0, 20) }
k = reco(); check(k == "lacerate", "Faerie Fire (Balance) and Trauma count as the debuffs: " .. tostring(k))
-- Lacerate: stacks and refresh time, only my own
DEBUFFS.target = { deb(16857, 0, 20), deb(33878, 0, 20) }
k = reco(); check(k == "lacerate", "no Lacerate: build it: " .. tostring(k))
allDebuffs(3, 15); k = reco(); check(k == "lacerate", "3 stacks: Lacerate: " .. tostring(k))
allDebuffs(5, 5); k, n = reco(); check(k == "lacerate", "5 stacks with 5 s left (<= 6.9): refresh: " .. tostring(k))
allDebuffs(5, 8); COOLDOWNS[S(48564)] = 3; k = reco(); check(k ~= "lacerate", "5 stacks with 8 s left: no Lacerate: " .. tostring(k))
DEBUFFS.target = { deb(16857, 0, 20), deb(33878, 0, 20), { S(48568), 5, GetTime() + 15, 48568, "raid2" } }
k = reco(); check(k == "lacerate", "another druid's Lacerate is not mine: " .. tostring(k))
-- Berserk (hint, optional), then Mangle / Faerie Fire on cooldown
allDebuffs(5, 15); COOLDOWNS = {}
k = reco(); check(k == "berserk" and st("berserk") == "glow", "all up: Berserk hint: " .. tostring(k))
p.druBerserk = false; k = reco(); check(k == "mangle", "Berserk switched off: Mangle on cooldown: " .. tostring(k)); p.druBerserk = true
AURAS.player = { { S(50334), 0, GetTime() + 12, 50334 } }; k = reco(); check(k == "mangle", "Berserk running: Mangle: " .. tostring(k)); AURAS.player = {}
COOLDOWNS[S(50334)] = 100; k = reco(); check(k == "mangle", "Berserk on cooldown: Mangle: " .. tostring(k))
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(48564)); k = reco(); check(k == "ff", "just cast Mangle: Faerie Fire next: " .. tostring(k))
for key in pairs(M.lastCastAt) do M.lastCastAt[key] = nil end
COOLDOWNS[S(48564)] = 3; k = reco(); check(k == "ff", "Mangle on cooldown: Faerie Fire (Feral): " .. tostring(k))
COOLDOWNS[S(16857)] = 4
-- rage excess: Maul (not while Mangle is due within the GCD), Swipe at 5 stacks
PLAYER_MANA = 45; k, n = reco(); check(k == "maul" and n:find("45", 1, true), "rage 45: Maul: " .. tostring(k))
PLAYER_MANA = 39; k = reco(); check(k == "swipe", "rage 39 (< 40), 5 stacks: Swipe: " .. tostring(k))
p.druMaulRage = 60; PLAYER_MANA = 45; k = reco(); check(k == "swipe", "Maul threshold raised to 60: Swipe: " .. tostring(k)); p.druMaulRage = 40
COOLDOWNS[S(48564)] = 1.0; k = reco(); check(k == "swipe", "Mangle due in 1 s: no Maul, Swipe: " .. tostring(k))
COOLDOWNS[S(48564)] = 3
CURRENT[S(48480)] = true; k = reco(); check(k == "swipe", "Maul already queued: Swipe: " .. tostring(k)); CURRENT = {}
PLAYER_MANA = 29; k = reco(); check(k == "mangle" and st("mangle") == "prep", "rage 29: nothing to dump, Mangle comes next (blue): " .. tostring(k) .. " " .. tostring(st("mangle")))
PLAYER_MANA = 35; allDebuffs(4, 15); k = reco(); check(k == "lacerate", "4 stacks: Lacerate before Swipe: " .. tostring(k))
allDebuffs(5, 15); k = reco(); check(k == "swipe" and st("swipe") == "glow", "5 stacks, rage 35: Swipe: " .. tostring(k))
p.druSwipeRage = 40; k = reco(); check(k == "mangle", "Swipe threshold raised to 40: next one: " .. tostring(k)); p.druSwipeRage = 30
-- readiness: usable (rage), range, unknown spells, no target
PLAYER_MANA = 20; DEBUFFS.target = { deb(16857, 0, 20) }; USABLE[S(48564)] = false; COOLDOWNS = {}
k = reco(); check(k == "lacerate", "Mangle not usable (rage): skipped: " .. tostring(k)); USABLE = {}
KNOWN[48564], KNOWN[33987], KNOWN[33986], KNOWN[33878] = false, false, false, false
k = reco(); check(k == "lacerate", "Mangle not known: skipped: " .. tostring(k))
KNOWN[48564] = nil; KNOWN[33987] = nil
k = reco(); check(k == "mangle", "a lower rank known is enough (level 70): " .. tostring(k)); KNOWN = {}
DEBUFFS.target = { deb(16857, 0, 20) }; COOLDOWNS = { [S(50334)] = 100 }; RANGE.target = 0; SPELL_RANGE[S(16857)] = 1
k = reco(); check(k == "ff", "out of melee range: only the ranged Faerie Fire (Feral) is left: " .. tostring(k)); RANGE, SPELL_RANGE = {}, {}
-- Bash on a casting target, optional
allDebuffs(5, 15); COOLDOWNS = { [S(50334)] = 100 }; CASTING.target = { "Frostbolt", 0, 2000 }
k = reco(); check(k ~= "bash", "Bash off by default: " .. tostring(k))
p.druBash = true; k = reco(); check(k == "bash", "casting target, Bash on: " .. tostring(k)); CASTING = {}
k = reco(); check(k ~= "bash", "not casting: no Bash: " .. tostring(k)); p.druBash = false
-- info line and no target
local info = M.KR.info.__text
check(info:find("20", 1, true) and info:find("5/5", 1, true), "info line: rage and Lacerate stacks: " .. tostring(info))
NOTARGET = true; k = reco(); check(k == nil, "no target: nothing: " .. tostring(k)); NOTARGET = nil
-- AoE mode: Swipe goes before the Lacerate upkeep, Maul first at rage excess
bearBase(); allDebuffs(2, 15); COOLDOWNS = { [S(48564)] = 3, [S(16857)] = 4, [S(50334)] = 100 }
Slash("aoe an"); check(p.druAoeMode == "on", "/ch aoe an")
PLAYER_MANA = 35; k = reco(); check(k == "swipe", "AoE, rage 35, 2 stacks: Swipe before Lacerate: " .. tostring(k))
check(M.KR.info.__text:find("AoE", 1, true), "info line shows AoE")
PLAYER_MANA = 20; k = reco(); check(k == "lacerate", "AoE, rage 20: Lacerate upkeep: " .. tostring(k))
PLAYER_MANA = 45; k = reco(); check(k == "maul", "AoE rage excess: Maul on several targets: " .. tostring(k))
CURRENT[S(48480)] = true; k = reco(); check(k == "swipe", "AoE, Maul queued: Swipe: " .. tostring(k)); CURRENT = {}
COOLDOWNS = { [S(16857)] = 4, [S(50334)] = 100 }; PLAYER_MANA = 35; k = reco(); check(k == "mangle", "AoE: Mangle on cooldown still first: " .. tostring(k))
COOLDOWNS = { [S(48564)] = 3, [S(16857)] = 4, [S(50334)] = 100 }
Slash("aoe aus"); check(p.druAoeMode == "off", "/ch aoe aus")
k = reco(); check(k == "lacerate", "AoE off, 2 stacks: Lacerate first: " .. tostring(k))
Slash("aoe auto"); check(p.druAoeMode == "auto", "/ch aoe auto")
k = reco(); check(k == "lacerate", "auto, nobody attacks me: single target: " .. tostring(k))
hitMe("GUID-m1"); hitMe("GUID-m2"); k = reco(); check(k == "lacerate", "auto, 2 enemies on me (< 3): single target: " .. tostring(k))
hitMe("GUID-m3"); k = reco(); check(k == "swipe", "auto, 3 enemies on me: AoE, Swipe: " .. tostring(k))
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "UNIT_DIED", nil, nil, 0, "GUID-m3", "Mob", 0xa48); k = reco(); check(k == "lacerate", "one of them died: back to single target: " .. tostring(k))
hitMe("GUID-m3"); k = reco(); check(k == "swipe", "3 again: AoE")
for i = 1, 40 do Tick(0.15); hitMe("GUID-m1", 0); hitMe("GUID-m2", 0) end -- the third stops hitting
upd(); k = reco(); check(k == "lacerate", "the third stopped attacking (window 4 s): single target: " .. tostring(k))
p.druAoeCount = 2; k = reco(); check(k == "swipe", "AoE count set to 2: AoE: " .. tostring(k)); p.druAoeCount = 3
-- a combat log with a missing or odd argument layout never errors
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE"); FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_DAMAGE", "GUID-x", "X", nil, "GUID-player", "Kahuchan", nil)
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "BEAR_ROTA OK"
'''

# Defensive slot: Survival Instincts, Frenzied Regeneration, Barkskin (health thresholds, damage burst).
BEAR_DEF = r'''
upd()
local p = MH.db.profile
bearBase(); FireEvent("PLAYER_REGEN_DISABLED"); allDebuffs(5, 15); COOLDOWNS[S(50334)] = 100
local k, n = reco(); check(k ~= "sinst" and k ~= "frenz" and k ~= "bark", "full health: no defensive: " .. tostring(k))
PLAYER_HP = 30; k, n = reco(); check(k == "sinst" and st("sinst") == "urgent" and n:find(S(61336), 1, true) and n:find("30", 1, true), "health 30 %: Survival Instincts, red: " .. tostring(k) .. " " .. tostring(n))
PLAYER_HP = 36; k = reco(); check(k ~= "sinst", "health 36 % (> 35): not yet: " .. tostring(k))
p.druDefSIPct = 50; PLAYER_HP = 45; k = reco(); check(k == "sinst", "threshold set to 50: Survival Instincts at 45 %: " .. tostring(k)); p.druDefSIPct = 35
PLAYER_HP = 30; AURAS.player = { { S(61336), 0, GetTime() + 15, 61336 } }; PLAYER_MANA = 40
k, n = reco(); check(k == "frenz" and st("frenz") == "urgent", "Survival Instincts running, rage 40: Frenzied Regeneration: " .. tostring(k))
PLAYER_MANA = 10; k = reco(); check(k ~= "frenz", "rage 10 (< 30): no Frenzied Regeneration: " .. tostring(k))
PLAYER_MANA = 40; AURAS.player = { { S(61336), 0, GetTime() + 15, 61336 }, { S(22842), 0, GetTime() + 9, 22842 } }
k = reco(); check(k ~= "frenz", "Frenzied Regeneration running: not again: " .. tostring(k))
AURAS.player = {}; COOLDOWNS[S(61336)] = 100; k = reco(); check(k == "frenz", "Survival Instincts on cooldown, health 30 %: Frenzied Regeneration: " .. tostring(k))
PLAYER_HP = 40; k = reco(); check(k == "frenz", "health 40 % (<= 45): Frenzied Regeneration: " .. tostring(k))
PLAYER_HP = 46; k = reco(); check(k ~= "frenz", "health 46 % (> 45): " .. tostring(k))
COOLDOWNS[S(22842)] = 100; PLAYER_HP = 30; k = reco(); check(k ~= "frenz" and k ~= "sinst", "both on cooldown: neither: " .. tostring(k))
-- Barkskin: low health while taking damage, or a burst
COOLDOWNS = { [S(50334)] = 100 }; PLAYER_HP = 60; M.DruTrackReset()
k = reco(); check(k ~= "bark", "health 60 % without damage: no Barkskin: " .. tostring(k))
hitMe("GUID-m1", 10); k, n = reco(); check(k == "bark" and st("bark") == "glow" and n:find(S(22812), 1, true), "health 60 % and taking damage: Barkskin (green): " .. tostring(k))
AURAS.player = { { S(22812), 0, GetTime() + 12, 22812 } }; k = reco(); check(k ~= "bark", "Barkskin running: not again: " .. tostring(k)); AURAS.player = {}
PLAYER_HP = 90; k = reco(); check(k ~= "bark", "health 90 %, small damage: no Barkskin: " .. tostring(k))
M.DruTrackReset(); hitMe("GUID-m1", 30); k, n = reco(); check(k == "bark" and n:find("30", 1, true), "burst of 30 % within 4 s: Barkskin: " .. tostring(k) .. " " .. tostring(n))
for i = 1, 40 do Tick(0.15) end
k = reco(); check(k ~= "bark", "the damage left the window: no Barkskin: " .. tostring(k))
COOLDOWNS[S(22812)] = 40; PLAYER_HP = 50; hitMe("GUID-m1", 10); k = reco(); check(k ~= "bark", "Barkskin on cooldown: " .. tostring(k))
COOLDOWNS = { [S(50334)] = 100 }
-- master switch and combat state
p.druDef = false; PLAYER_HP = 20; k = reco(); check(k ~= "sinst" and k ~= "frenz" and k ~= "bark", "defensives off: " .. tostring(k)); p.druDef = true
INCOMBAT = false; k = reco(); check(k ~= "sinst", "out of combat: no defensive: " .. tostring(k)); INCOMBAT = true
-- the defensive slot also works without a target
NOTARGET = true; k = reco(); check(k == "sinst", "no target, health 20 %: Survival Instincts: " .. tostring(k)); NOTARGET = nil
INCOMBAT = false; PLAYER_HP = nil; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "BEAR_DEF OK"
'''

# Taunt slot: Growl when the target attacks someone else, Challenging Roar for several.
BEAR_TAUNT = r'''
upd()
local p = MH.db.profile
bearBase(); FireEvent("PLAYER_REGEN_DISABLED"); allDebuffs(5, 15); COOLDOWNS[S(50334)] = 100
local k, n = reco(); check(k ~= "growl" and k ~= "croar", "the target attacks me: no taunt: " .. tostring(k))
-- the boss attacks the other tank
TARGETNAME, TARGETGUID, TARGETTARGET = "Boss", "GUID-boss", TANKY
k = reco(); check(k ~= "growl", "a brief target change: no Growl yet: " .. tostring(k))
upd(6)
k, n = reco(); check(k == "growl" and st("growl") == "urgent" and n:find("Tanky", 1, true) and n:find("Boss", 1, true), "the boss attacks someone else for 0.5 s: Growl, red: " .. tostring(k) .. " " .. tostring(n))
THREAT.target = { true, 3, 100, 100 }; k = reco(); check(k ~= "growl", "the threat API says I tank it: no Growl: " .. tostring(k)); THREAT = {}
TARGETTARGET = ME; upd(6); k = reco(); check(k ~= "growl", "the boss attacks me: no Growl: " .. tostring(k))
TARGETTARGET = TANKY; k = reco(); check(k ~= "growl", "target flipped back: wait for 0.5 s again: " .. tostring(k))
upd(6); k = reco(); check(k == "growl", "stable again: Growl: " .. tostring(k))
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(6795)); k = reco(); check(k ~= "growl", "Growl just cast: wait for the boss to turn: " .. tostring(k))
for key in pairs(M.lastCastAt) do M.lastCastAt[key] = nil end
COOLDOWNS[S(6795)] = 5; k = reco(); check(k ~= "growl", "Growl on cooldown (5 s): no hint: " .. tostring(k))
COOLDOWNS[S(6795)] = 1.5; k = reco(); check(k == "growl" and st("growl") == "prep", "Growl ready in 1.5 s: blue: " .. tostring(k) .. " " .. tostring(st("growl")))
COOLDOWNS = { [S(50334)] = 100 }
RANGE.target = 0; k = reco(); check(k ~= "growl", "out of Growl's range: " .. tostring(k)); RANGE = {}
INCOMBAT = false; k = reco(); check(k ~= "growl", "out of combat: no Growl: " .. tostring(k)); INCOMBAT = true
p.druTaunt = false; k = reco(); check(k ~= "growl", "taunt hints off: " .. tostring(k))
Slash("spott an"); check(p.druTaunt == true, "/ch spott an"); k = reco(); check(k == "growl", "taunt hints on again: " .. tostring(k))
NOTARGET = true; k = reco(); check(k ~= "growl", "no target: no Growl: " .. tostring(k)); NOTARGET = nil
-- Challenging Roar: several enemies on other players
TARGETNAME, TARGETGUID, TARGETTARGET = "Training Dummy", nil, ME
M.DruTrackReset(); hitOther("GUID-m1"); k = reco(); check(k ~= "croar", "one enemy on the tank: no Roar: " .. tostring(k))
hitOther("GUID-m2"); k, n = reco(); check(k == "croar" and st("croar") == "urgent" and n:find("2", 1, true), "two enemies on the tank: Challenging Roar, red: " .. tostring(k) .. " " .. tostring(n))
hitMe("GUID-m2"); k = reco(); check(k ~= "croar", "one of them turned to me: only one loose: " .. tostring(k))
hitOther("GUID-m2"); k = reco(); check(k == "croar", "and back to the tank: Roar: " .. tostring(k))
COOLDOWNS[S(5209)] = 120; k = reco(); check(k ~= "croar", "Roar on cooldown: " .. tostring(k)); COOLDOWNS = { [S(50334)] = 100 }
p.druRoarCount = 3; k = reco(); check(k ~= "croar", "Roar needs 3 enemies now: " .. tostring(k))
hitOther("GUID-m3"); k = reco(); check(k == "croar", "three enemies: Roar: " .. tostring(k)); p.druRoarCount = 2
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "UNIT_DIED", nil, nil, 0, "GUID-m2", "Mob", 0xa48)
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "UNIT_DIED", nil, nil, 0, "GUID-m3", "Mob", 0xa48)
k = reco(); check(k ~= "croar", "two of them died: no Roar: " .. tostring(k))
hitOther("GUID-m2"); hitOther("GUID-m3"); TARGETNAME, TARGETGUID, TARGETTARGET = "Boss", "GUID-boss", TANKY; upd(6)
k, n = reco(); check(k == "croar", "Roar before Growl when several are loose: " .. tostring(k))
for i = 1, 40 do Tick(0.15) end
k = reco(); check(k == "growl", "the loose ones went quiet (window 4 s): Growl for the target: " .. tostring(k))
p.druTaunt = false; hitOther("GUID-m2"); hitOther("GUID-m3"); k = reco(); check(k ~= "croar" and k ~= "growl", "taunt hints off: no Roar either: " .. tostring(k)); p.druTaunt = true
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(next(M.druTrack.me) == nil and next(M.druTrack.loose) == nil, "tracking reset after combat")
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "BEAR_TAUNT OK"
'''

CATCOMMON = r'''
ME = { name = "Kahuchan", class = "DRUID" }
TANKY = { name = "Tanky", class = "WARRIOR" }
function deb(id, count, remain, caster) return { S(id), count or 0, GetTime() + remain, id, caster } end
function buff(id, remain) return { S(id), 0, GetTime() + remain, id } end
function catBase()
  INCOMBAT = false
  PLAYER_TALENTS = { 8, 55, 16 }; PLAYER_FORM = 768; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
  INCOMBAT = true
  AURAS.player = {}; DEBUFFS = { player = {}, target = {} }; THREAT = {}
  COOLDOWNS, RANGE, USABLE, SPELL_RANGE, KNOWN, CURRENT, CASTING = {}, {}, {}, {}, {}, {}, {}
  COOLDOWN_DURATION = {}
  for id, d in pairs({ [16857] = 6, [50213] = 30, [50334] = 180, [49802] = 10 }) do COOLDOWN_DURATION[S(id)] = d end
  PLAYER_MANA, PLAYER_HP, TARGET_HP, NOTARGET, COMBO = 60, nil, 100, nil, 0
  TARGETNAME, TARGETGUID, TARGETTARGET = "Training Dummy", nil, TANKY
  RAID = { ME, TANKY }
  local p = MH.db.profile
  p.druCatAoeMode, p.druCatAoeCount, p.druCatTFEnergy, p.druCatBerserk, p.druCatFFFiller, p.druCatFrontCheck, p.druCatMaim = "auto", 3, 30, true, true, true, false
  for k in pairs(M.lastCastAt) do M.lastCastAt[k] = nil end
  M.DruCatReset(); M.druCat.notBehindAt = nil
end
function reco() upd(2); OUT[#OUT + 1] = "CATNOTE " .. tostring(M.druReco) .. " " .. tostring(M.druNote); return M.druReco, M.druNote end
function st(k) return M.buttons[k] and M.buttons[k].state end
-- the usual state: Faerie Fire, Mangle, own Rake and Rip on the target, Savage Roar on me (rip = false: no Rip)
function full(rip, rake, sr, mgl)
  DEBUFFS.target = { deb(16857, 0, 200), deb(48566, 0, mgl or 50), deb(48574, 0, rake or 8) }
  if rip ~= false then DEBUFFS.target[4] = deb(49800, 0, rip or 15) end
  AURAS.player = sr and sr > 0 and { buff(52610, sr) } or {}
end
-- 3.3.5 combat log: I hit a hostile unit
function iHit(guid) FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE", "GUID-player", "Kahuchan", 0x511, guid, "Mob", 0xa48, 100, 0) end
'''

# Cat (Feral damage): priority (SimC 3.3.3 cat list), pooling, Shred from behind, own bleeds, time to die, AoE,
# buttons, options and slash commands.
CAT_ROTA = r'''
upd()
local p = MH.db.profile
catBase(); INCOMBAT = false
check(M.activeRota == "cat", "cat bar for the rotation tests: " .. tostring(M.activeRota))
check(p.druCatAoeMode == "auto" and p.druCatTFEnergy == 30 and p.druCatBerserk == true and p.druCatFFFiller == true and p.druCatFrontCheck == true and p.druCatMaim == false, "cat defaults")
-- macros: names from GetSpellInfo, own keys (the bear bar keeps ff / mangle / berserk / swipe)
check(macro("c_shred") == "#showtooltip " .. S(48572) .. "\n/cast [@target,harm,nodead] " .. S(48572), "Shred macro: " .. macro("c_shred"))
check(macro("c_mangle"):find(S(48566), 1, true) and macro("c_rip"):find(S(49800), 1, true) and macro("c_rake"):find(S(48574), 1, true), "Mangle (Cat), Rip, Rake macros")
check(macro("c_sr") == "#showtooltip " .. S(52610) .. "\n/cast " .. S(52610) and macro("c_tf"):find(S(50213), 1, true) and macro("c_swipe"):find(S(62078), 1, true), "Roar, Tiger's Fury, Swipe (Cat) macros")
check(macro("c_ff"):find("/cast [@target,harm,nodead] " .. S(16857), 1, true) and macro("c_fb"):find(S(48577), 1, true) and macro("c_maim"):find(S(49802), 1, true), "Faerie Fire (Feral), Bite, Maim macros")
-- pull: Faerie Fire (Feral) while the debuff is missing
local k, n = reco(); check(k == "c_ff" and st("c_ff") == "glow" and n:find(S(16857), 1, true), "pull: Faerie Fire (Feral): " .. tostring(k) .. " " .. tostring(n))
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
k = reco(); check(k == "c_ff", "in combat the debuff is missing: Faerie Fire: " .. tostring(k))
DEBUFFS.target = { deb(770, 0, 200) }
k, n = reco(); check(k == "c_mangle" and n:find(S(48566), 1, true), "Faerie Fire (Balance) counts; Mangle debuff missing: " .. tostring(k))
DEBUFFS.target = { deb(16857, 0, 200), deb(46857, 0, 50) }
k = reco(); check(k == "c_rake", "Trauma counts as the Mangle debuff: Rake: " .. tostring(k))
DEBUFFS.target = { deb(16857, 0, 200), deb(48564, 0, 0.5) }
k = reco(); check(k == "c_mangle", "Mangle (Bear) debuff ends within 1 s: Mangle (Cat): " .. tostring(k))
DEBUFFS.target = { deb(16857, 0, 200), deb(48566, 0, 50), deb(48574, 0, 8, "raid2") }
k = reco(); check(k == "c_rake", "another druid's Rake is not mine: Rake: " .. tostring(k))
-- 0 CP, no Roar: Shred builds (SimC: Rip <= 2 s lets Shred spend)
full(false, 8, 0); COMBO = 0
k, n = reco(); check(k == "c_shred" and st("c_shred") == "glow", "0 CP: Shred: " .. tostring(k) .. " " .. tostring(n))
COMBO = 1; k, n = reco(); check(k == "c_sr" and n:find(S(52610), 1, true), "1 CP, no Roar: Savage Roar: " .. tostring(k) .. " " .. tostring(n))
full(15, 8, 0.8); COMBO = 2; k = reco(); check(k == "c_sr", "Roar ends within 1 s: renew with 2 CP: " .. tostring(k))
-- 5 CP: Rip when it is missing, never clipped
full(false, 8, 25); COMBO = 5; k, n = reco(); check(k == "c_rip" and st("c_rip") == "glow", "5 CP, no Rip: Rip: " .. tostring(k))
DEBUFFS.target[4] = deb(49800, 0, 10, "raid2"); k = reco(); check(k == "c_rip", "another druid's Rip is not mine: Rip: " .. tostring(k))
-- Bite with 5 CP only while Rip >= 8 s and Roar >= 11 s
full(15, 8, 25); COMBO = 5; k, n = reco(); check(k == "c_fb" and n:find(S(48577), 1, true), "5 CP, Rip 15 s, Roar 25 s: Ferocious Bite: " .. tostring(k))
full(15, 8, 10); COMBO = 5; k = reco(); check(k == "c_shred", "5 CP, Roar 10 s (< 11 for Bite, > 8 for an early Roar), Rip 15 s: Shred: " .. tostring(k))
full(15, 8, 8); COMBO = 5; k = reco(); check(k == "c_sr", "5 CP, Roar 8 s, Rip 15 s: Roar early (desync) instead of Bite: " .. tostring(k))
-- Roar desync: early Roar with >= 3 CP, Roar <= 8 s, Rip - Roar >= -3
full(10, 8, 7); COMBO = 3; k, n = reco(); check(k == "c_sr", "3 CP, Roar 7 s, Rip 10 s: Roar early: " .. tostring(k) .. " " .. tostring(n))
full(3, 8, 7); COMBO = 3; COOLDOWNS[S(50213)] = 20; k = reco(); check(k ~= "c_sr", "Rip 3 s, Roar 7 s (rip - roar = -4): no early Roar: " .. tostring(k))
full(10, 8, 7); COMBO = 2; k = reco(); check(k ~= "c_sr", "2 CP: no early Roar: " .. tostring(k))
-- pooling: Shred only from 80 energy (or Clearcasting, Rip <= 2 s, Berserk, Tiger's Fury soon)
full(5, 8, 20); COMBO = 5; COOLDOWNS[S(50213)] = 20; COOLDOWNS[S(50334)] = 100; COOLDOWNS[S(16857)] = 4
k, n = reco(); check(k == "c_shred" and st("c_shred") == "prep" and n:find("60", 1, true), "5 CP, Rip 5 s, energy 60: pool for Shred (blue): " .. tostring(k) .. " " .. tostring(st("c_shred")) .. " " .. tostring(n))
COMBO = 2; k = reco(); check(k == "c_shred" and st("c_shred") == "prep", "2 CP, energy 60: pool: " .. tostring(k))
PLAYER_MANA = 80; k = reco(); check(k == "c_shred" and st("c_shred") == "glow", "energy 80: Shred: " .. tostring(k) .. " " .. tostring(st("c_shred")))
PLAYER_MANA = 60; COOLDOWNS[S(50213)] = 2; k = reco(); check(k == "c_shred" and st("c_shred") == "glow", "Tiger's Fury ready within 3 s: Shred now: " .. tostring(k))
COOLDOWNS[S(50213)] = 20; AURAS.player = { buff(52610, 20), buff(16870, 10) }
k, n = reco(); check(k == "c_shred" and st("c_shred") == "glow" and n:find(S(16870), 1, true), "Clearcasting: Shred: " .. tostring(k) .. " " .. tostring(n))
AURAS.player = { buff(52610, 20), buff(50334, 10) }; k = reco(); check(k == "c_shred" and st("c_shred") == "glow", "Berserk: Shred without pooling: " .. tostring(k))
-- energy short: Faerie Fire (Feral) fills the gap (not in Berserk, not with Clearcasting)
full(5, 8, 20); COMBO = 2; PLAYER_MANA = 60; COOLDOWNS[S(16857)] = nil
k, n = reco(); check(k == "c_ff" and n:find(S(48572), 1, true), "pooling at 60 energy (target 80): Faerie Fire filler, Shred next: " .. tostring(k) .. " " .. tostring(n))
PLAYER_MANA = 75; k = reco(); check(k == "c_shred" and st("c_shred") == "prep", "pooling at 75 (80 within a second): no filler: " .. tostring(k))
full(1.5, 8, 20); COMBO = 2; PLAYER_MANA = 35; USABLE[S(48572)] = false
k = reco(); check(k == "c_shred" and st("c_shred") == "prep", "Rip 1.5 s, energy 35, Shred (42) affordable within a second: blue, no filler: " .. tostring(k))
PLAYER_MANA = 25
k, n = reco(); check(k == "c_ff" and n:find(S(48572), 1, true), "energy 25, Shred needs 42: Faerie Fire filler, Shred next: " .. tostring(k) .. " " .. tostring(n))
AURAS.player = { buff(52610, 20), buff(50334, 10) }; k = reco(); check(k ~= "c_ff", "Berserk: no filler: " .. tostring(k)); AURAS.player = { buff(52610, 20) }
p.druCatFFFiller = false; k = reco(); check(k == "c_shred" and st("c_shred") == "prep", "filler off: Shred blue: " .. tostring(k)); p.druCatFFFiller = true
COOLDOWNS[S(16857)] = 4; k = reco(); check(k == "c_shred", "Faerie Fire on cooldown: pool: " .. tostring(k))
COOLDOWNS = { [S(50213)] = 20 }; USABLE = {}
-- Tiger's Fury at <= 30 energy, not in Berserk; Berserk at >= 80 energy without Tiger's Fury
full(15, 8, 20); COMBO = 2; COOLDOWNS = {}; PLAYER_MANA = 25
k, n = reco(); check(k == "c_tf" and n:find("25", 1, true), "energy 25: Tiger's Fury: " .. tostring(k) .. " " .. tostring(n))
AURAS.player = { buff(52610, 20), buff(50334, 10) }; k = reco(); check(k ~= "c_tf", "Berserk up: no Tiger's Fury: " .. tostring(k))
p.druCatTFEnergy = 20; AURAS.player = { buff(52610, 20) }; k = reco(); check(k ~= "c_tf", "threshold 20: no Tiger's Fury at 25: " .. tostring(k)); p.druCatTFEnergy = 30
PLAYER_MANA = 85; k = reco(); check(k == "c_berserk", "energy 85: Berserk: " .. tostring(k))
AURAS.player = { buff(52610, 20), buff(50213, 5) }; k = reco(); check(k ~= "c_berserk", "Tiger's Fury buff up: no Berserk: " .. tostring(k))
AURAS.player = { buff(52610, 20) }; p.druCatBerserk = false; k = reco(); check(k ~= "c_berserk", "Berserk hint off: " .. tostring(k)); p.druCatBerserk = true
COOLDOWNS[S(50334)] = 100; k = reco(); check(k == "c_shred", "Berserk on cooldown, energy 85: Shred: " .. tostring(k))
-- Shred needs the caster behind: the target attacks me, or the client's error -> Mangle (Cat)
TARGETTARGET = ME; k, n = reco(); check(k == "c_mangle" and n:find(S(48572), 1, true), "the target attacks me: Mangle instead of Shred: " .. tostring(k) .. " " .. tostring(n))
p.druCatFrontCheck = false; k = reco(); check(k == "c_shred", "front check off: Shred: " .. tostring(k)); p.druCatFrontCheck = true
TARGETTARGET = TANKY; FireEvent("UI_ERROR_MESSAGE", SPELL_FAILED_NOT_BEHIND)
k = reco(); check(k == "c_mangle", "error 'must be behind': Mangle: " .. tostring(k))
upd(14); k = reco(); check(k == "c_shred", "2 s later: Shred again: " .. tostring(k))
FireEvent("UI_ERROR_MESSAGE", "Not enough energy"); k = reco(); check(k == "c_shred", "another error: Shred stays: " .. tostring(k))
-- time to die: no Rip / Rake on a dying target, Bite at the end
local ttd = M.TargetTTD; M.TargetTTD = function() return 5 end
full(false, 8, 25); COMBO = 5; PLAYER_MANA = 60; k = reco(); check(k == "c_fb", "target dies in 5 s, 5 CP: Bite instead of Rip: " .. tostring(k))
COMBO = 2; DEBUFFS.target = { deb(16857, 0, 200), deb(48566, 0, 50) }; k = reco(); check(k == "c_shred", "target dies in 5 s: no Rake, Shred: " .. tostring(k))
M.TargetTTD = function() return 0.8 end; COMBO = 4; k = reco(); check(k == "c_fb", "dies within 1 s, 4 CP: Bite: " .. tostring(k))
M.TargetTTD = ttd
-- Maim on a casting target (option)
full(15, 8, 25); COMBO = 2; CASTING.target = { "Frostbolt", 0, 2000 }
k = reco(); check(k ~= "c_maim", "Maim off by default: " .. tostring(k))
p.druCatMaim = true; k = reco(); check(k == "c_maim" and st("c_maim") == "urgent", "casting target, Maim on: " .. tostring(k))
COMBO = 0; k = reco(); check(k ~= "c_maim", "no combo points: no Maim: " .. tostring(k)); CASTING = {}; p.druCatMaim = false
-- AoE: /ch aoe goes to the cat setting while the cat bar is up; Swipe (Cat), Roar with few points
local bearAoe = p.druAoeMode
Slash("aoe an"); check(p.druCatAoeMode == "on" and p.druAoeMode == bearAoe, "/ch aoe an in cat form: cat setting only")
full(15, 8, 20); COMBO = 0; PLAYER_MANA = 60
k, n = reco(); check(k == "c_swipe" and n:find(S(62078), 1, true), "AoE: Swipe (Cat): " .. tostring(k))
check(M.KR.info.__text:find("AoE", 1, true), "info line shows AoE")
AURAS.player = {}; COMBO = 2; k = reco(); check(k == "c_sr", "AoE, no Roar, 2 CP: Roar: " .. tostring(k))
COMBO = 0; k = reco(); check(k == "c_shred", "AoE, no Roar, 0 CP: one builder: " .. tostring(k))
Slash("aoe auto"); check(p.druCatAoeMode == "auto", "/ch aoe auto")
full(15, 8, 20); COMBO = 2; k = reco(); check(k ~= "c_swipe", "auto, nothing hit: single target: " .. tostring(k))
iHit("GUID-m1"); iHit("GUID-m2"); k = reco(); check(k ~= "c_swipe", "auto, 2 enemies: single target: " .. tostring(k))
iHit("GUID-m3"); k = reco(); check(k == "c_swipe", "auto, 3 enemies hit: Swipe: " .. tostring(k))
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "UNIT_DIED", nil, nil, 0, "GUID-m3", "Mob", 0xa48); k = reco(); check(k ~= "c_swipe", "one died: single target: " .. tostring(k))
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE"); FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_DAMAGE", "GUID-x", "X", nil, "GUID-player", "Kahuchan", nil)
-- info line: energy, combo points, timers; no target; not in Cat Form
full(15, 8, 20); COMBO = 3; k = reco()
local info = M.KR.info.__text
check(info:find("60", 1, true) and info:find("3", 1, true) and info:find("spell52610", 1, true) and info:find("spell49800", 1, true), "info line: energy, CP, Roar / Rip icons: " .. tostring(info))
NOTARGET = true; k = reco(); check(k == nil, "no target: nothing: " .. tostring(k)); NOTARGET = nil
PLAYER_FORM = 9634; FireEvent("UPDATE_SHAPESHIFT_FORM"); k = reco()
check(M.activeRota == "cat" and k == nil and M.KR.info.__text:find(M.L("Nicht in Katzengestalt - Klick wechselt (bricht sie nie ab)"), 1, true), "bear form in combat: cat bar waits, no advice: " .. tostring(k))
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(M.activeRota == "bear" and next(M.druCat.units) == nil, "after combat: bear bar, AoE tracking reset")
PLAYER_FORM = 768; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
-- options, slash commands, the mode select
local o = opts()
check(o.args.druidCat.hidden() == false, "cat option group shown")
for kk, a in pairs(o.args.druidCat.args) do
  if type(a.name) == "function" then check(type(a.name()) == "string", "option name text: " .. kk) end
  if type(a.desc) == "function" then check(type(a.desc()) == "string", "option desc text: " .. kk) end
  if a.values then check(type(a.values()) == "table", "option values: " .. kk) end
end
check(o.args.druid.args.druRotationMode.values().cat ~= nil, "mode select offers cat")
local before = #OUT
for _, cmd in ipairs({ "help", "katze", "cat", "aoe xyz", "aoe", "aoe auto", "rota" }) do Slash(cmd) end
check(#OUT > before + 8, "cat slash commands print")
Slash("rota katze"); check(p.druRotationMode == "cat" and M.activeRota == "cat", "/ch rota katze")
p.druRotationMode = "auto"
PLAYER_TALENTS = { 58, 0, 13 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "none", "cat form with Balance talents: no bar")
Slash("rota cat"); upd(); check(M.activeRota == "cat", "fixed cat mode: bar in any Cat Form")
Slash("rota auto"); PLAYER_TALENTS = { 8, 55, 16 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "CAT_ROTA OK"
'''

# Balance druid logged in without a form: mode dispatcher (bear | owl | none), button sets, buff bar form entry,
# options, slash commands, form and talent changes (also in combat).
OWL_LOGIN = r'''
upd()
check(M.CLASS == "DRUID" and M.activeRota == "none", "balance druid logs in without a form: no bar: " .. tostring(M.activeRota))
checkNoMage("druid owl")
check(not ClassHelperFrame.__shown, "no bar in caster form")
local B = function(k) return FRAMES["ClassHelperBuff_" .. k] end
check(buffShown("dru_form_owl") and not buffShown("dru_form"), "Balance main tree: the buff bar shows the Moonkin entry, not the bear one")
check(buffShown("dru_motw") and buffShown("flask") and buffShown("food"), "Mark, flask, food stay")
check(isRed(B("dru_form_owl")), "no form: Moonkin entry red")
check(B("dru_form_owl").__attr.macrotext == "/cast !" .. S(24858), "Moonkin macro never cancels the form: " .. tostring(B("dru_form_owl").__attr.macrotext))
check(FRAMES.ClassHelperBuff_pal_seal == nil and FRAMES.ClassHelperButton_seal == nil and FRAMES.ClassHelperButton_lb == nil, "no paladin or mage frames")
FRAMES.ClassHelperBuff_dru_form_owl.__scripts.OnEnter(FRAMES.ClassHelperBuff_dru_form_owl)
local o = opts()
check(o.args.druid.hidden() == false and o.args.druidOwl.hidden() == false and o.args.druidBear.hidden() == false, "druid option groups shown")
for _, g in ipairs({ o.args.druid, o.args.druidOwl, o.args.druidBear, o.args.druidBearDef }) do
  for k, a in pairs(g.args) do
    if type(a.name) == "function" then check(type(a.name()) == "string", "option name text: " .. k) end
    if type(a.desc) == "function" then check(type(a.desc()) == "string", "option desc text: " .. k) end
    if a.values then check(type(a.values()) == "table", "option values: " .. k) end
  end
end
local p = MH.db.profile
check(p.druRotationMode == "auto" and p.druOwlInnervate == true and p.druOwlInnervateMana == 20 and p.druOwlStarfall == true and p.druOwlFon == true and p.druOwlTyphoon == false, "owl defaults")
-- Moonkin Form: the owl bar appears
PLAYER_FORM = 24858; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
check(M.activeRota == "owl" and ClassHelperFrame.__shown, "Moonkin Form with Balance talents: owl bar: " .. tostring(M.activeRota))
for _, k in ipairs({ "o_ff", "o_isw", "o_mf", "o_wrath", "o_sf", "o_starfall", "o_fon", "o_typhoon", "o_hurr", "o_inn" }) do check(shown(k), "owl button shown: " .. k) end
for _, k in ipairs({ "ff", "mangle", "lacerate", "maul", "swipe", "growl", "croar" }) do check(not shown(k), "bear button hidden: " .. k) end
check(isGreen(B("dru_form_owl")) and buffShown("dru_form_owl") and not buffShown("dru_form"), "Moonkin Form: entry green, bear entry hidden")
check(B("flask").flaskKey == "frostwyrm", "Balance flask: Frost Wyrm: " .. tostring(B("flask").flaskKey))
check(macro("o_wrath") == "#showtooltip " .. S(48461) .. "\n/cast [@target,harm,nodead] " .. S(48461), "Wrath macro: " .. macro("o_wrath"))
check(macro("o_sf"):find("/cast [@target,harm,nodead] " .. S(48465), 1, true) and macro("o_mf"):find("/cast [@target,harm,nodead] " .. S(48463), 1, true) and macro("o_isw"):find("/cast [@target,harm,nodead] " .. S(48468), 1, true), "Starfire, Moonfire, Insect Swarm macros")
check(macro("o_ff"):find("/cast [@target,harm,nodead] " .. S(770), 1, true), "Faerie Fire (the caster one, not the Feral one) macro: " .. macro("o_ff"))
check(macro("o_starfall") == "#showtooltip " .. S(53201) .. "\n/cast " .. S(53201) and macro("o_fon"):find("/cast " .. S(33831), 1, true) and macro("o_typhoon"):find("/cast " .. S(61384), 1, true) and macro("o_hurr"):find("/cast " .. S(48467), 1, true), "Starfall, Force of Nature, Typhoon, Hurricane macros")
check(macro("o_inn"):find("/cast [@player] " .. S(29166), 1, true), "Innervate on yourself: " .. macro("o_inn"))
check(FRAMES.ClassHelperButton_ff ~= nil and FRAMES.ClassHelperButton_o_ff ~= FRAMES.ClassHelperButton_ff, "the bear's ff button and the owl's o_ff are two frames")
-- other forms and trees: no bar
for _, form in ipairs({ 768, 33891, 9634, 5487 }) do
  PLAYER_FORM = form; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
  check(M.activeRota == "none" and not ClassHelperFrame.__shown, "form " .. form .. " with Balance talents: no bar: " .. tostring(M.activeRota))
end
check(buffShown("dru_form_owl") and not buffShown("dru_form"), "bear form with Balance talents: buff bar still shows the Moonkin entry")
PLAYER_FORM = 24858; PLAYER_TALENTS = { 8, 55, 16 }; FireEvent("UPDATE_SHAPESHIFT_FORM"); FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "none" and not ClassHelperFrame.__shown, "Moonkin Form with Feral talents: auto shows no bar")
check(buffShown("dru_form") and not buffShown("dru_form_owl"), "Feral main tree: the bear entry in the buff bar")
Slash("rota eule"); upd()
check(p.druRotationMode == "owl" and M.activeRota == "owl" and ClassHelperFrame.__shown, "/ch rota eule: owl bar in any Moonkin Form")
check(buffShown("dru_form_owl") and not buffShown("dru_form"), "fixed owl mode: Moonkin entry")
Slash("rota baer"); upd()
check(p.druRotationMode == "bear" and M.activeRota == "none", "fixed bear mode in Moonkin Form: no bar")
PLAYER_FORM = 9634; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
check(M.activeRota == "bear" and buffShown("dru_form") and not buffShown("dru_form_owl"), "fixed bear mode, bear form: bear bar and bear entry")
Slash("rota owl"); upd()
check(M.activeRota == "none", "fixed owl mode in bear form: no bar")
Slash("rota auto"); upd()
check(p.druRotationMode == "auto", "/ch rota auto")
PLAYER_FORM = 24858; PLAYER_TALENTS = { 20, 20, 20 }; FireEvent("UPDATE_SHAPESHIFT_FORM"); FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "none", "no tree with the most points: no bar")
PLAYER_TALENTS = { 58, 0, 13 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "owl", "respec to Balance: bar")
-- the form changes in combat: the bar waits for the end of combat (secure buttons), the buff bar entry too
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
PLAYER_FORM = 9634; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
check(M.activeRota == "owl" and ClassHelperFrame.__shown and M.rotaPending, "bear form taken in combat: owl bar stays, switch pending")
check(M.druReco == nil and M.KR.info.__text:find(M.L("Nicht in Moonkingestalt - Klick wechselt (bricht sie nie ab)"), 1, true), "outside Moonkin Form no recommendation, the info line says so: " .. tostring(M.KR.info.__text))
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(M.activeRota == "none" and not ClassHelperFrame.__shown, "after combat: bar hidden")
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
PLAYER_FORM = 24858; FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
check(M.activeRota == "none", "Moonkin Form taken in combat: bar after combat")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(M.activeRota == "owl" and ClassHelperFrame.__shown, "after combat: owl bar")
-- the buff bar entry changes in combat only afterwards
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
PLAYER_TALENTS = { 8, 55, 16 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(buffShown("dru_form_owl") and M.druLayoutPending, "respec in combat: the buff bar entry waits")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(buffShown("dru_form") and not buffShown("dru_form_owl") and not M.druLayoutPending, "after combat: the bear entry")
PLAYER_TALENTS = { 58, 0, 13 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
-- option and slash commands
o.args.druid.args.druRotationMode.set(nil, "owl"); check(p.druRotationMode == "owl", "option: fixed owl mode")
o.args.druid.args.druRotationMode.set(nil, "auto")
check(o.args.druid.args.druRotationMode.values().owl ~= nil and o.args.druid.args.druRotationMode.values().bear ~= nil, "mode select offers bear and owl")
local before = #OUT
for _, cmd in ipairs({ "help", "rota", "rota xyz", "eule", "owl", "moonkin", "mondkin", "aoe", "baer", "config" }) do Slash(cmd) end
check(#OUT > before + 15, "druid slash commands print")
check(OUT[#OUT - 20] ~= nil, "help output")
Slash("eule"); local capSeen = false
for i = #OUT - 6, #OUT do if OUT[i]:find("368", 1, true) then capSeen = true end end -- no talents read yet: 17 - 3 = 14 % = 368 rating
check(capSeen, "/ch eule shows the hit cap numbers")
o.args.druidOwl.set({ "druOwlInnervateMana" }, 30)
check(p.druOwlInnervateMana == 30, "owl option: Innervate mana threshold")
p.druOwlInnervateMana = 20
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "OWL_LOGIN OK"
'''

OWLCOMMON = r'''
ME = { name = "Kahuchan", class = "DRUID" }
function deb(id, count, remain, caster) return { S(id), count or 0, GetTime() + remain, id, caster } end
-- own buff on the player: Eclipse (Lunar / Solar) with the remaining time and a 15 s duration
function ecl(kind, remain)
  local id = kind == "lunar" and 48518 or 48517
  AURAS.player = { { S(id), 0, GetTime() + remain, id, "player", nil, 15 } }
end
function owlBase()
  INCOMBAT = false
  PLAYER_TALENTS = { 58, 0, 13 }; PLAYER_FORM = 24858
  TALENT_LIST = { [1] = { { 48516, 3, 3 }, { 33592, 2, 2 }, { 33600, 3, 3 } } }
  FireEvent("PLAYER_TALENT_UPDATE"); FireEvent("UPDATE_SHAPESHIFT_FORM"); upd()
  INCOMBAT = true
  AURAS.player = {}; DEBUFFS = { player = {}, target = {} }
  COOLDOWNS, RANGE, USABLE, SPELL_RANGE, KNOWN, CURRENT, CASTING = {}, {}, {}, {}, {}, {}, {}
  COOLDOWN_DURATION = {}
  for id, d in pairs({ [53201] = 90, [33831] = 180, [61384] = 20, [29166] = 180 }) do COOLDOWN_DURATION[S(id)] = d; COOLDOWNS[S(id)] = d end -- all on cooldown
  PLAYER_MANA, PLAYER_MANA_MAX, TARGET_HP, NOTARGET, MOVING, RACE = 30000, 30000, 100, nil, false, nil
  TARGETNAME, TARGETGUID = "Training Dummy", nil
  RATINGS = { [8] = 328, [20] = 691 }
  CAST_MS = { [48461] = 1168, [48465] = 2336 }
  RAID = { ME }
  local p = MH.db.profile
  p.druOwlInnervate, p.druOwlInnervateMana, p.druOwlStarfall, p.druOwlFon, p.druOwlTyphoon = true, 20, true, true, false
  for k in pairs(M.lastCastAt) do M.lastCastAt[k] = nil end
  M.druOwl = {}
end
function reco() upd(2); OUT[#OUT + 1] = "OWLNOTE " .. tostring(M.druReco) .. " " .. tostring(M.druNote); return M.druReco, M.druNote end
function st(k) return M.buttons[k] and M.buttons[k].state end
function nt(fmt, id) return string.format(M.L(fmt), S(id)) end
-- Faerie Fire and both own DoTs on the target
function ffOnly() DEBUFFS.target = { deb(770, 0, 20) } end
function allDots(isw, mf) DEBUFFS.target = { deb(770, 0, 20), deb(48468, 0, isw or 10), deb(48463, 0, mf or 10) } end
'''

OWL_ROTA = r'''
upd()
local p = MH.db.profile
owlBase(); INCOMBAT = false
check(M.activeRota == "owl", "owl bar for the rotation tests")
-- 2. Faerie Fire (talent), also as the pull; the Feral one counts as the debuff
DEBUFFS.target = {}
local k, n = reco(); check(k == "o_ff" and st("o_ff") == "glow" and n == nt("Debuff fehlt: %s", 770), "pull: Faerie Fire: " .. tostring(k) .. " " .. tostring(n))
DEBUFFS.target = { deb(16857, 0, 20) }
k = reco(); check(k == "o_isw", "Faerie Fire (Feral) counts as the debuff, then Insect Swarm: " .. tostring(k))
TALENT_LIST[1] = { { 48516, 3, 3 }, { 33592, 2, 2 } }; FireEvent("PLAYER_TALENT_UPDATE"); DEBUFFS.target = {}
k = reco(); check(k == "o_isw", "without Improved Faerie Fire: no Faerie Fire advice: " .. tostring(k))
TALENT_LIST[1] = { { 48516, 3, 3 }, { 33592, 2, 2 }, { 33600, 3, 3 } }; FireEvent("PLAYER_TALENT_UPDATE")
-- 7. DoTs without an Eclipse: Insect Swarm first, then Moonfire, only my own
ffOnly(); k, n = reco(); check(k == "o_isw" and n == nt("DoT fehlt: %s", 48468), "no DoTs: Insect Swarm first: " .. tostring(k) .. " " .. tostring(n))
DEBUFFS.target = { deb(770, 0, 20), deb(48468, 0, 10) }; k = reco(); check(k == "o_mf", "Insect Swarm up: Moonfire: " .. tostring(k))
DEBUFFS.target = { deb(770, 0, 20), deb(48468, 0, 10, "raid2"), deb(48463, 0, 10, "raid2") }; k = reco(); check(k == "o_isw", "another druid's DoTs are not mine: " .. tostring(k))
allDots(1, 1); k, n = reco(); check(k == "o_wrath", "both DoTs up with 1 s left: never clipped, no refresh: " .. tostring(k))
allDots(); k, n = reco(); check(k == "o_wrath" and n == nt("Finsternis auslösen: %s", 48461), "both DoTs up, Lunar Eclipse can trigger: Wrath: " .. tostring(k) .. " " .. tostring(n))
-- 8. Wrath until Lunar triggers (30 s from its start; 15 s after a Solar start)
M.druOwl = { lunarStart = GetTime() - 10 }; k, n = reco(); check(k == "o_sf" and n == nt("Füllzauber: %s", 48465), "Lunar on its internal cooldown: Starfire filler: " .. tostring(k) .. " " .. tostring(n))
M.druOwl = { lunarStart = GetTime() - 27 }; k = reco(); check(k == "o_sf", "Lunar ready in ~3 s: still Starfire: " .. tostring(k))
M.druOwl = { lunarStart = GetTime() - 29.5 }; k = reco(); check(k == "o_wrath", "Lunar ready within 1.5 s: Wrath: " .. tostring(k))
M.druOwl = { solarStart = GetTime() - 5 }; k = reco(); check(k == "o_sf", "5 s after a Solar start Lunar is locked: Starfire: " .. tostring(k))
M.druOwl = { solarStart = GetTime() - 14 }; k = reco(); check(k == "o_wrath", "14 s after a Solar start Lunar may trigger: Wrath: " .. tostring(k))
M.druOwl = {}
TALENT_LIST[1] = { { 33592, 2, 2 }, { 33600, 3, 3 } }; FireEvent("PLAYER_TALENT_UPDATE")
k = reco(); check(k == "o_sf", "without the Eclipse talent: Starfire only: " .. tostring(k))
TALENT_LIST[1] = { { 48516, 3, 3 }, { 33592, 2, 2 }, { 33600, 3, 3 } }; FireEvent("PLAYER_TALENT_UPDATE")
-- in Eclipse: Lunar -> Starfire, Solar -> Wrath while its remaining time exceeds the cast time
M.druOwl = {}; ecl("lunar", 12); k, n = reco(); check(k == "o_sf" and n:find(S(48465), 1, true), "Lunar Eclipse: Starfire: " .. tostring(k) .. " " .. tostring(n))
check(M.druOwl.lunarStart ~= nil and M.druOwl.kind == "lunar", "the Eclipse start is remembered")
ecl("lunar", 2.0); k, n = reco(); check(k == "o_sf" and n == nt("Füllzauber: %s", 48465), "Lunar with less than the Starfire cast time left: filler: " .. tostring(k) .. " " .. tostring(n))
M.druOwl = {}; ecl("solar", 12); k, n = reco(); check(k == "o_wrath" and n:find(S(48461), 1, true) and n ~= nt("Finsternis auslösen: %s", 48461), "Solar Eclipse: Wrath: " .. tostring(k) .. " " .. tostring(n))
M.druOwl = {}; ecl("solar", 3.0); k, n = reco(); check(k == "o_wrath" and n ~= nt("Finsternis auslösen: %s", 48461), "Solar with 2.7 s left (> cast time): Wrath: " .. tostring(k))
-- Starfall: on cooldown, not in an Eclipse (the DoTs are missing here: Starfall still first)
INCOMBAT = true; M.druOwl = {}; AURAS.player = {}; ffOnly(); COOLDOWNS[S(53201)] = nil
k, n = reco(); check(k == "o_starfall" and n == nt("Cooldown bereit: %s", 53201), "Starfall ready, no Eclipse: " .. tostring(k) .. " " .. tostring(n))
ecl("solar", 7); k = reco(); check(k ~= "o_starfall", "Eclipse running: no Starfall: " .. tostring(k)); AURAS.player = {}; M.druOwl = {}
p.druOwlStarfall = false; k = reco(); check(k == "o_isw", "Starfall switched off: " .. tostring(k)); p.druOwlStarfall = true
for _, id in ipairs({ 53201, 53200, 53199, 48505 }) do KNOWN[id] = false end
k = reco(); check(k == "o_isw", "Starfall not known (no talent): skipped: " .. tostring(k)); KNOWN = {}
INCOMBAT = false; k = reco(); check(k == "o_isw", "out of combat: no Starfall hint: " .. tostring(k)); INCOMBAT = true
COOLDOWNS[S(53201)] = 30; k = reco(); check(k == "o_isw", "Starfall on cooldown: " .. tostring(k))
-- Force of Nature: from 5 s of combat
COOLDOWNS[S(33831)] = nil; M.druOwl = { combatStart = GetTime() - 1 }
k = reco(); check(k == "o_isw", "Force of Nature before 5 s of combat: not yet: " .. tostring(k))
M.druOwl = { combatStart = GetTime() - 6 }
k, n = reco(); check(k == "o_fon" and n == nt("Cooldown bereit: %s", 33831), "Force of Nature after 5 s: " .. tostring(k) .. " " .. tostring(n))
p.druOwlFon = false; k = reco(); check(k == "o_isw", "Force of Nature switched off: " .. tostring(k)); p.druOwlFon = true
COOLDOWNS[S(33831)] = 100
-- 4. Innervate at low mana (above Force of Nature and Starfall)
COOLDOWNS[S(29166)] = nil; COOLDOWNS[S(33831)] = nil; COOLDOWNS[S(53201)] = nil; M.druOwl = { combatStart = GetTime() - 6 }
PLAYER_MANA = 5000; k, n = reco(); check(k == "o_inn" and n:find("17", 1, true), "mana 17 %: Innervate first: " .. tostring(k) .. " " .. tostring(n))
PLAYER_MANA = 6300; k = reco(); check(k == "o_fon", "mana 21 % (> 20): no Innervate, Force of Nature: " .. tostring(k))
p.druOwlInnervateMana = 30; PLAYER_MANA = 8000; k = reco(); check(k == "o_inn", "threshold 30 %, mana 27 %: Innervate: " .. tostring(k)); p.druOwlInnervateMana = 20
PLAYER_MANA = 5000; p.druOwlInnervate = false; k = reco(); check(k == "o_fon", "Innervate hint switched off: " .. tostring(k)); p.druOwlInnervate = true
AURAS.player = { { S(29166), 0, GetTime() + 8, 29166 } }; k = reco(); check(k == "o_fon", "Innervate already running: " .. tostring(k)); AURAS.player = {}
INCOMBAT = false; k = reco(); check(k ~= "o_inn", "out of combat: no Innervate hint: " .. tostring(k)); INCOMBAT = true
PLAYER_MANA = 30000; COOLDOWNS[S(29166)] = 100; COOLDOWNS[S(33831)] = 100; COOLDOWNS[S(53201)] = 100
-- 3. while moving: instants first, Typhoon only by option
MOVING = true; ffOnly(); k, n = reco(); check(k == "o_mf" and n == nt("Beim Laufen: %s", 48463), "moving, no Moonfire: Moonfire: " .. tostring(k) .. " " .. tostring(n))
DEBUFFS.target = { deb(770, 0, 20), deb(48463, 0, 10) }; k = reco(); check(k == "o_isw", "moving, Moonfire up: Insect Swarm: " .. tostring(k))
DEBUFFS.target = {}; k = reco(); check(k == "o_ff", "moving, no Faerie Fire: Faerie Fire still first: " .. tostring(k))
allDots(); COOLDOWNS[S(61384)] = nil
k = reco(); check(k ~= "o_typhoon", "Typhoon off by default: " .. tostring(k))
p.druOwlTyphoon = true; k = reco(); check(k == "o_typhoon", "moving, DoTs up, Typhoon option on: " .. tostring(k)); p.druOwlTyphoon = false
MOVING = false; k = reco(); check(k ~= "o_typhoon", "standing: no Typhoon: " .. tostring(k)); COOLDOWNS[S(61384)] = 10
-- 7. Eclipse edges
M.druOwl = {}; DEBUFFS.target = { deb(770, 0, 20), deb(48463, 0, 20) }; ecl("solar", 13)
k, n = reco(); check(k == "o_isw" and n == nt("Finsternis-Start: %s fehlt", 48468), "Solar just started, Insect Swarm missing: " .. tostring(k) .. " " .. tostring(n))
DEBUFFS.target = { deb(770, 0, 20), deb(48468, 0, 2), deb(48463, 0, 20) }; k = reco(); check(k == "o_isw", "Solar just started, Insect Swarm has 2 s left: renewed: " .. tostring(k))
DEBUFFS.target = { deb(770, 0, 20), deb(48468, 0, 6), deb(48463, 0, 20) }; k = reco(); check(k == "o_wrath", "Solar just started, Insect Swarm has 6 s: no refresh, Wrath: " .. tostring(k))
M.druOwl = {}; DEBUFFS.target = { deb(770, 0, 20), deb(48468, 0, 20) }; ecl("lunar", 13)
k, n = reco(); check(k == "o_mf" and n == nt("Finsternis-Start: %s fehlt", 48463), "Lunar just started, Moonfire missing: " .. tostring(k) .. " " .. tostring(n))
DEBUFFS.target = { deb(770, 0, 20), deb(48463, 0, 20) }; k = reco(); check(k == "o_sf", "Lunar just started, only Insect Swarm missing: Starfire (no Insect Swarm in Lunar): " .. tostring(k))
M.druOwl = {}; DEBUFFS.target = { deb(770, 0, 20) }; ecl("solar", 7)
k = reco(); check(k == "o_wrath", "Solar running for 8 s, DoTs missing: no DoT in the Eclipse: " .. tostring(k))
-- Eclipse ends without DoTs: Insect Swarm if Lunar ended, Moonfire if Solar ended
M.druOwl = {}; ecl("lunar", 12); reco(); AURAS.player = {}; DEBUFFS.target = { deb(770, 0, 20) }
k = reco(); check(M.druOwl.endedKind == "lunar" and k == "o_isw", "Lunar ended, no DoTs: Insect Swarm: " .. tostring(k) .. " " .. tostring(M.druOwl.endedKind))
M.druOwl = {}; ecl("solar", 12); reco(); AURAS.player = {}; DEBUFFS.target = { deb(770, 0, 20) }
k = reco(); check(M.druOwl.endedKind == "solar" and k == "o_mf", "Solar ended, no DoTs: Moonfire: " .. tostring(k) .. " " .. tostring(M.druOwl.endedKind))
Tick(6); DEBUFFS.target = { deb(770, 0, 20) }; k = reco(); check(k == "o_isw", "the edge rule ends after 5 s: Insect Swarm first again: " .. tostring(k))
-- readiness: usable, range, unknown, no target
M.druOwl = { lunarStart = GetTime() - 10 }; allDots(); USABLE[S(48465)] = false
k = reco(); check(k == "o_wrath", "Starfire not usable (mana): Wrath: " .. tostring(k)); USABLE = {}
KNOWN[2912], KNOWN[48465] = nil, false; for _, id in ipairs({ 48464, 26986, 25298, 9876, 9875, 8951, 8950, 8949, 2912 }) do KNOWN[id] = false end
k = reco(); check(k == "o_wrath", "Starfire not known: Wrath: " .. tostring(k)); KNOWN = {}
RANGE.target = 0; k = reco(); check(k == nil, "target out of range: nothing: " .. tostring(k)); RANGE = {}
NOTARGET = true; k = reco(); check(k == nil, "no target: nothing: " .. tostring(k)); NOTARGET = nil
-- a spell just cast is recommended again at once (casts have no cooldown)
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(48465)); k = reco(); check(k == "o_sf", "Starfire just cast: recommended again: " .. tostring(k))
-- info line and debug line
ecl("lunar", 10); k = reco()
local info = M.KR.info.__text
check(info:find(M.L("Mana"), 1, true) and info:find("100%", 1, true) and info:find(S(48518), 1, true), "info line: mana and Eclipse: " .. tostring(info))
AURAS.player = {}; M.druOwl = {}; k = reco(); info = M.KR.info.__text
check(info:find(S(48518), 1, true) and info:find(M.L("%s bereit"):gsub("%%s", ""), 1, true), "info line: Lunar ready: " .. tostring(info))
MH.db.profile.debugMode = true; upd(2); check(M.KR.debugInfo.__text:find("DBG owl", 1, true), "debug line"); MH.db.profile.debugMode = false; upd(2)
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "OWL_ROTA OK"
'''

# Hit cap and haste hints (display only).
OWL_STATS = r'''
upd()
owlBase()
-- the aura scan is cached per timestamp (UNIT_AURA clears it in the game): let time pass between the changes
local function stat() Tick(0.1); return M.DruOwlStatLines() end
RATINGS = { [8] = 328, [20] = 691 }
DEBUFFS.target = {}
local lines = stat()
check(lines[1]:find("263", 1, true) and lines[1]:find("341", 1, true) and lines[1]:find("328", 1, true), "hit line: 328 rating, caps 263 (with debuff) and 341 (without): " .. tostring(lines[1]))
check(lines[2] == string.format(M.L("Feenfeuer-Debuff am Ziel fehlt: Cap nicht prüfbar, ohne Debuff fehlen %d Wertung."), 13), "no debuff on the target: never 'reached', 13 missing: " .. tostring(lines[2]))
DEBUFFS.target = { deb(770, 0, 20) }; lines = stat()
check(lines[2] == string.format(M.L("Cap erreicht (%d über dem Cap, Debuff am Ziel)."), 65), "debuff on the target: cap reached, 65 above: " .. tostring(lines[2]))
DEBUFFS.target = { deb(16857, 0, 20) }; lines = stat()
check(lines[2] == string.format(M.L("Cap erreicht (%d über dem Cap, Debuff am Ziel)."), 65), "the Feral Faerie Fire counts too")
RATINGS[8] = 250; lines = stat()
check(lines[2] == string.format(M.L("Cap nicht erreicht: es fehlen %d Wertung (Debuff am Ziel)."), 13), "250 rating with the debuff: 13 missing: " .. tostring(lines[2]))
RATINGS[8] = 345; DEBUFFS.target = {}; lines = stat()
check(lines[2] == M.L("Feenfeuer-Debuff am Ziel fehlt: Cap nicht prüfbar (ohne Debuff wäre er erreicht)."), "345 without the debuff: not confirmed: " .. tostring(lines[2]))
NOTARGET = true; lines = stat()
check(lines[2] == string.format(M.L("Kein Ziel: Cap gilt mit dem Feenfeuer-Debuff am Ziel (%d Wertung)."), 263), "no target: " .. tostring(lines[2])); NOTARGET = nil
RATINGS[8] = 328; RACE = "Draenei"; lines = stat()
check(lines[1]:find("237", 1, true) and lines[1]:find("315", 1, true), "Draenei in the group: 237 / 315: " .. tostring(lines[1])); RACE = nil
AURAS.player = { { S(6562), 0, GetTime() + 3000, 6562, "raid3" } }; lines = stat()
check(lines[1]:find("237", 1, true), "Heroic Presence buff: 237: " .. tostring(lines[1])); AURAS.player = {}
TALENT_LIST[1] = { { 48516, 3, 3 } }; FireEvent("PLAYER_TALENT_UPDATE"); lines = stat()
check(lines[1]:find("368", 1, true) and lines[1]:find("446", 1, true), "without Balance of Power: caps 368 / 446: " .. tostring(lines[1]))
TALENT_LIST[1] = { { 48516, 3, 3 }, { 33592, 2, 2 }, { 33600, 3, 3 } }; FireEvent("PLAYER_TALENT_UPDATE")
-- haste: Wrath 1.17 s is under the 1.2 s that Nature's Grace brings to the 1.0 s floor
lines = stat()
check(lines[3]:find("691", 1, true) and lines[3]:find("1.17", 1, true) and lines[3]:find("2.34", 1, true), "haste line: " .. tostring(lines[3]))
check(lines[4] == string.format(M.L("%s: %s erreicht den Boden von %.1fs, mehr Haste bringt dem Zauber nichts (Starfire profitiert weiter)."), S(16880), S(48461), 1.0), "Nature's Grace floor reached: " .. tostring(lines[4]))
CAST_MS[48461] = 1500; lines = stat()
check(lines[4] == string.format(M.L("%s: bis %s auf %.1fs fehlen noch %d Wertung."), S(16880), S(48461), 1.0, 993), "Wrath 1.5 s: 993 haste rating missing: " .. tostring(lines[4]))
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "OWL_STATS OK"
'''

# Round 2: talents unreadable at first, moving without cast spells, haste hint with procs, Eclipse history reset
OWL_ROUND2 = r'''
upd()
owlBase()
local p = MH.db.profile
-- talent cache: the first read finds no talents at all and must not be frozen
FireEvent("PLAYER_TALENT_UPDATE"); TALENTS_UNREADABLE = true
check(M.DruTalentRank(48516) == 0, "talents unreadable: rank 0")
TALENTS_UNREADABLE = false
check(M.DruTalentRank(48516) == 3 and M.DruTalentRank(33592) == 2, "talents readable later (no event in between): Eclipse 3, Balance of Power 2")
local capNo, capWith = M.DruOwlHitCaps()
check(capNo == 341 and capWith == 263, "hit caps after the late read: " .. tostring(capNo) .. " / " .. tostring(capWith))
-- moving, both DoTs up, Faerie Fire up: no Wrath / Starfire (cast times)
INCOMBAT = true; MOVING = true; allDots()
local k, n = reco(); check(k == nil and n == M.L("Laufen: kein Zauber mit Castzeit möglich") and M.KR.info.__text:find(n, 1, true), "moving, DoTs up: no cast spell, hint: " .. tostring(k) .. " " .. tostring(n))
ecl("lunar", 12); k = reco(); check(k == nil, "moving in an Eclipse: still no cast spell: " .. tostring(k))
MOVING = false; AURAS.player = {}; M.druOwl = {}; k = reco(); check(k == "o_wrath", "standing again: Wrath: " .. tostring(k))
-- haste hint: a Nature's Grace proc or Bloodlust distorts the cast times
RATINGS = { [8] = 328, [20] = 691 }
Tick(0.1); local lines = M.DruOwlStatLines()
check(lines[3]:find("1.17", 1, true) ~= nil, "no proc: cast times shown: " .. tostring(lines[3]))
AURAS.player = { { S(16880), 0, GetTime() + 3, 99999 } }; Tick(0.1); lines = M.DruOwlStatLines()
check(lines[3] == string.format(M.L("Haste: %d Wertung (%.1f%%). Zauberzeiten gerade durch %s verfälscht, ohne Proc / Bloodlust prüfen."), 691, 691 / 32.79, S(16880)) and lines[4] == nil, "Nature's Grace proc (by name): no cast times: " .. tostring(lines[3]))
AURAS.player = { { S(32182), 0, GetTime() + 30, 32182 } }; Tick(0.1); lines = M.DruOwlStatLines()
check(lines[3]:find(S(32182), 1, true) and lines[4] == nil, "Heroism: no cast times: " .. tostring(lines[3])); AURAS.player = {}
-- Eclipse history: death and a long pause must not look like an Eclipse that just ended
M.druOwl = {}; ffOnly(); ecl("lunar", 12); reco(); AURAS.player = {}; FireEvent("PLAYER_DEAD")
k = reco(); check(M.druOwl.endedKind == nil, "after death: no 'Eclipse ended': " .. tostring(M.druOwl.endedKind))
M.druOwl = {}; ecl("solar", 12); reco(); AURAS.player = {}; Tick(5)
k = reco(); check(M.druOwl.endedKind == nil, "after the bar was not updated for 5 s: no 'Eclipse ended' with age 0: " .. tostring(M.druOwl.endedKind))
ecl("lunar", 12); reco(); AURAS.player = {}; k = reco(); check(M.druOwl.endedKind == "lunar", "a normal end is still recorded: " .. tostring(M.druOwl.endedKind))
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "OWL_ROUND2 OK"
'''

# ---------------------------------------------------------------------------------------------
# Priest (Shadow): own Lua state per language, class and talents fixed at login (Shadow most points).
# ---------------------------------------------------------------------------------------------
PRI_SET = '{ "form", "ifire", "fort", "ve", "fiend", "vt", "swp", "dp", "mb", "swd", "mf", "ms", "cd", "disp", "pws", "fade", "silence", "hymn" }'

# Login: buttons, macros, buff bar, options, defaults, mode switching (talents, Shadowform, fixed mode,
# in combat), slash commands.
PRIEST_LOGIN = r'''
upd()
check(M.CLASS == "PRIEST" and M.classMod ~= nil and M.activeRota == "shadow", "shadow priest at login: " .. tostring(M.activeRota))
checkNoMage("priest")
check(ClassHelperFrame.__shown, "shadow bar shown")
for _, k in ipairs(''' + PRI_SET + r''') do check(shown(k), "shadow button shown: " .. k) end
check(not shown("seal") and FRAMES.ClassHelperButton_lb == nil and FRAMES.ClassHelperButton_mangle == nil, "no paladin, mage or druid buttons")
check(FRAMES.ClassHelperBuff_pal_seal == nil and FRAMES.ClassHelperBuff_dru_motw == nil, "no paladin or druid buff entries")
local o = opts()
check(o.args.priest.hidden() == false and o.args.priestShadow.hidden() == false and o.args.priestShadowDef.hidden() == false, "priest option groups shown")
check(o.args.paladin.hidden() == true and o.args.palret.hidden() == true, "paladin option groups hidden")
for _, g in ipairs({ o.args.priest, o.args.priestShadow, o.args.priestShadowDef }) do
  for k, a in pairs(g.args) do
    if type(a.name) == "function" then check(type(a.name()) == "string", "option name text: " .. k) end
    if type(a.desc) == "function" then check(type(a.desc()) == "string", "option desc text: " .. k) end
    if a.values then check(type(a.values()) == "table", "option values: " .. k) end
  end
end
local p = MH.db.profile
check(p.priRotationMode == "auto" and p.priAoeMode == "auto" and p.priAoeCount == 3 and p.priMindBlast == "auto" and p.priManaReg == false, "priest defaults")
check(p.priSwdMode == "moving" and p.priFiendMode == "both" and p.priFiendMana == 60 and p.priDispMana == 25 and p.priWait == 0.3, "priest rotation defaults")
check(p.priDef == true and p.priDispHP == 30 and p.priFade == true and p.priFadePct == 85 and p.priKick == false, "priest defense defaults")
-- fixed macros, names from GetSpellInfo
check(macro("form") == "#showtooltip " .. S(15473) .. "\n/cast !" .. S(15473), "Shadowform macro never toggles off: " .. macro("form"))
check(macro("mf") == "#showtooltip " .. S(48156) .. "\n/cast [@target,harm,nodead] !" .. S(48156), "Mind Flay macro keeps a running channel: " .. macro("mf"))
check(macro("ms"):find("/cast [@target,harm,nodead] !" .. S(53023), 1, true), "Mind Sear macro")
check(macro("pws"):find("/cast [@player] " .. S(48066), 1, true), "Shield on myself: " .. macro("pws"))
check(macro("silence"):find("/cast [mod:shift,@focus,harm,nodead][@target,harm,nodead] " .. S(15487), 1, true), "Silence: target, Shift = focus: " .. macro("silence"))
check(macro("vt"):find(S(48160), 1, true) and macro("swp"):find(S(48125), 1, true) and macro("dp"):find(S(48300), 1, true) and macro("mb"):find(S(48127), 1, true), "DoT and Mind Blast macros")
check(macro("fiend"):find(S(34433), 1, true) and macro("disp"):find("/cast " .. S(47585), 1, true) and macro("fade"):find("/cast " .. S(25429), 1, true) and macro("hymn"):find(S(64901), 1, true), "Fiend, Dispersion, Fade, Hymn macros")
check(not macro("vt"):find("/use 10", 1, true), "no mage gloves line in priest macros")
check(macro("cd"):find("/use item:40212", 1, true), "cooldown button holds the potion (Wild Magic): " .. macro("cd"))
-- buff bar
local B = function(k) return FRAMES["ClassHelperBuff_" .. k] end
for _, k in ipairs({ "pri_form", "pri_ifire", "pri_fort", "flask", "food" }) do check(buffShown(k), "priest buff entry shown: " .. k) end
check(isRed(B("pri_form")) and isRed(B("pri_ifire")) and isRed(B("pri_fort")), "nothing up: buff entries red")
check(B("pri_fort").__attr.macrotext == "/cast [@player,nogroup] " .. S(48161) .. "; [@player] " .. S(48162), "Fortitude macro: alone single, in a group Prayer: " .. tostring(B("pri_fort").__attr.macrotext))
check(B("pri_form").__attr.macrotext == "/cast !" .. S(15473), "form entry never cancels Shadowform")
check(B("pri_ifire").__attr.spell == S(48168), "Inner Fire entry casts it")
AURAS.player = { { S(15473), 0, GetTime() + 3000, 15473 }, { S(48168), 0, GetTime() + 1800, 48168 }, { S(25389), 0, GetTime() + 1800, 25389 } }; upd()
check(isGreen(B("pri_form")) and isGreen(B("pri_ifire")) and isGreen(B("pri_fort")), "buffs up (Fortitude by a lower rank): green")
AURAS.player = { { S(48162), 0, GetTime() + 1800, 48162 } }; upd(); check(isGreen(B("pri_fort")), "Prayer of Fortitude counts too")
AURAS.player = {}
for _, k in ipairs({ "pri_form", "pri_ifire", "pri_fort" }) do FRAMES["ClassHelperBuff_" .. k].__scripts.OnEnter(FRAMES["ClassHelperBuff_" .. k]) end

-- talents: another tree on top -> no bar, until Shadowform is up (auto mode)
PLAYER_TALENTS = { 40, 8, 23 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "none" and not ClassHelperFrame.__shown, "Discipline talents, no Shadowform: no bar")
AURAS.player = { { S(15473), 0, GetTime() + 3000, 15473 } }; FireEvent("UNIT_AURA", "player"); upd()
check(M.activeRota == "shadow" and ClassHelperFrame.__shown, "Shadowform up: bar (auto mode)")
AURAS.player = {}; FireEvent("UNIT_AURA", "player"); upd()
check(M.activeRota == "none", "Shadowform gone again: bar hidden")
Slash("rota schatten"); upd()
check(p.priRotationMode == "shadow" and M.activeRota == "shadow" and ClassHelperFrame.__shown, "/ch rota schatten: bar in any spec")
Slash("rota auto"); upd()
check(p.priRotationMode == "auto" and M.activeRota == "none", "/ch rota auto: back to talents")
PLAYER_TALENTS = { 5, 8, 58 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "shadow", "respec to Shadow: bar")
PLAYER_TALENTS = { 20, 20, 20 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "none", "no tree with the most points: no bar")
PLAYER_TALENTS = { 5, 8, 58 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
-- switch in combat waits for the end of combat (secure buttons)
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
PLAYER_TALENTS = { 40, 8, 23 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "shadow" and ClassHelperFrame.__shown and M.rotaPending, "respec in combat: switch pending")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(M.activeRota == "none" and not ClassHelperFrame.__shown, "after combat: bar hidden")
PLAYER_TALENTS = { 5, 8, 58 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "shadow", "Shadow again")
-- option and slash commands
o.args.priest.args.priRotationMode.set(nil, "shadow"); check(p.priRotationMode == "shadow", "option: fixed shadow mode")
o.args.priest.args.priRotationMode.set(nil, "auto")
local before = #OUT
for _, cmd in ipairs({ "help", "rota", "rota xyz", "aoe", "aoe an", "aoe aus", "aoe auto", "aoe xyz", "mindblast", "mindblast immer", "mindblast nie", "mindblast auto", "mindblast xyz",
    "manareg", "manareg an", "manareg aus", "fade", "fade 90", "kick", "kick an", "kick aus", "schatten", "shadow", "priester", "config" }) do Slash(cmd) end
check(#OUT > before + 15, "priest slash commands print")
check(p.priFadePct == 90 and p.priKick == false and p.priManaReg == false and p.priMindBlast == "auto" and p.priAoeMode == "auto", "slash commands changed the settings")
Slash("fade 5"); check(p.priFadePct == 50, "Fade threshold is clamped")
Slash("fade 100000"); check(p.priFadePct == 100, "Fade threshold is clamped (top)")
Slash("fade 85")
Slash("mindblast always"); check(p.priMindBlast == "always", "/ch mindblast always (English alias)")
Slash("mindblast never"); check(p.priMindBlast == "never", "/ch mindblast never")
Slash("mindblast auto")
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "PRIEST_LOGIN OK"
'''

PRICOMMON = r'''
ME = { name = "Kahuchan", class = "PRIEST" }
TANKY = { name = "Tanky", class = "WARRIOR" }
PRI_GEN = 0
function L(s) return M.L(s) end
-- aura entry: { name, stacks, expires, spellId, caster }
function aura(id, remain, count, caster) return { S(id), count or 0, GetTime() + (remain or 3000), id, caster } end
function priBase()
  INCOMBAT = false
  PLAYER_TALENTS = { 5, 8, 58 }; FireEvent("PLAYER_TALENT_UPDATE")
  PRI_GEN = PRI_GEN + 1
  AURAS = { player = { aura(15473), aura(48168), aura(48161) } }
  DEBUFFS = { player = {}, target = {} }
  THREAT, CASTING, CHANNELS, CHANNEL = {}, {}, {}, nil
  COOLDOWNS, RANGE, USABLE, SPELL_RANGE, KNOWN, FOCUS, BOSSES = {}, {}, {}, {}, {}, nil, {}
  COOLDOWN_DURATION = {}
  for id, d in pairs({ [48127] = 8, [34433] = 300, [47585] = 120, [48158] = 12, [48066] = 4, [25429] = 30, [15487] = 45, [64901] = 360 }) do COOLDOWN_DURATION[S(id)] = d end
  PLAYER_MANA, PLAYER_MANA_MAX, PLAYER_HP, TARGET_HP, NOTARGET, MOVING, PARTY = 30000, 30000, nil, 100, nil, nil, 0
  TARGETNAME, TARGETGUID, TARGETTARGET = "Training Dummy", "GUID-dummy" .. PRI_GEN, ME
  LEVELS, CLASSIFICATION, EQUIPPED, ITEM_USE, SLOT_COOLDOWNS = {}, {}, {}, {}, {}
  FireEvent("UNIT_INVENTORY_CHANGED", "player") -- out of combat: macros are rebuilt
  RAID = { ME, TANKY }
  local p = MH.db.profile
  p.priAoeMode, p.priAoeCount, p.priMindBlast, p.priManaReg, p.priSwdMode, p.priFiendMode, p.priFiendMana, p.priDispMana, p.priWait =
    "auto", 3, "auto", false, "moving", "both", 60, 25, 0.3
  p.priDef, p.priDispHP, p.priShieldHP, p.priShieldBurst, p.priFade, p.priFadePct, p.priKick = true, 30, 75, 15, true, 85, false
  p.useGloves = true
  for k in pairs(M.lastCastAt) do M.lastCastAt[k] = nil end
  M.PriTrackReset()
  upd(2)
  INCOMBAT = true
  M.priTrack.start = GetTime() - 2 -- 2 s into the fight
  upd(2)
end
-- an inventory change while out of combat (the macros are rebuilt then)
function invChanged() INCOMBAT = false; FireEvent("UNIT_INVENTORY_CHANGED", "player"); INCOMBAT = true end
function reco() upd(2); OUT[#OUT + 1] = "PRINOTE " .. tostring(M.priReco) .. " " .. tostring(M.priNote); return M.priReco, M.priNote end
function st(k) return M.buttons[k] and M.buttons[k].state end
function dots(vt, swp, dp, weave)
  local t = {}
  if vt then t[#t + 1] = aura(48160, vt, 0) end
  if swp then t[#t + 1] = aura(48125, swp, 0) end
  if dp then t[#t + 1] = aura(48300, dp, 0) end
  if weave then t[#t + 1] = aura(15258, 12, weave, "someone") end
  DEBUFFS.target = t
end
function link(id) return "|cff9d9d9d|Hitem:" .. id .. ":0:0:0:0:0:0:0:0|h[Item]|h|r" end
function hitMe(guid, amount) FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE", guid, "Mob", 0xa48, "GUID-player", "Kahuchan", 0x511, amount or 1, 0) end
function hitOther(guid) FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE", guid, "Mob", 0xa48, "GUID-Tanky", "Tanky", 0x514, 100, 0) end
'''

# Rotation order, buffs, Shadow Weaving, DoT timing, Mind Blast rule, Shadowfiend, Shadow Word: Death,
# Dispersion, Mind Flay hold, movement, AoE, cooldown button, Vampiric Embrace.
PRI_ROTA = r'''
local p = MH.db.profile
-- buffs before the pull
priBase(); INCOMBAT = false; AURAS.player = {}; dots()
local k, n = reco(); check(k == "form" and st("form") == "glow", "no Shadowform out of combat: Shadowform: " .. tostring(k) .. " " .. tostring(st("form")))
INCOMBAT = true; k = reco(); check(k == "form" and st("form") == "urgent", "lost in combat: red: " .. tostring(k) .. " " .. tostring(st("form")))
INCOMBAT = false; AURAS.player = { aura(15473) }; k = reco(); check(k == "ifire", "Inner Fire next: " .. tostring(k))
AURAS.player = { aura(15473), aura(48168) }; k = reco(); check(k == "fort", "then Fortitude: " .. tostring(k))
AURAS.player = { aura(15473), aura(48168), aura(48162) }; k, n = reco(); check(k == "vt" and n:find(S(48160), 1, true), "buffed (Prayer of Fortitude): Pull with Vampiric Touch: " .. tostring(k) .. " " .. tostring(n))
INCOMBAT = true; AURAS.player = { aura(15473) }; k = reco(); check(k ~= "ifire" and k ~= "fort", "Inner Fire and Fortitude only out of combat: " .. tostring(k))
NOTARGET = true; INCOMBAT = false; AURAS.player = { aura(15473), aura(48168), aura(48161) }; k, n = reco(); check(k == nil, "buffed without a target: nothing: " .. tostring(k)); NOTARGET = nil
check(M.buttons.vt.state ~= "glow", "no glow without a target")
-- Vampiric Embrace on bosses only
priBase(); dots(10, 10, 10, 5)
k = reco(); check(k ~= "ve", "normal target: no Vampiric Embrace: " .. tostring(k))
BOSSES.boss1 = { name = "Boss", hp = 100, guid = TARGETGUID }; k, n = reco(); check(k == "ve" and n:find(S(15286), 1, true), "boss target: Vampiric Embrace: " .. tostring(k))
AURAS.player = { aura(15473), aura(48168), aura(48161), aura(15286) }; k = reco(); check(k ~= "ve", "Vampiric Embrace up: " .. tostring(k))
BOSSES = {}; LEVELS.target = -1; AURAS.player = { aura(15473), aura(48168), aura(48161) }; k = reco(); check(k == "ve", "level ?? target counts as a boss: " .. tostring(k))
LEVELS = {}; CLASSIFICATION.target = "worldboss"; k = reco(); check(k == "ve", "world boss classification: " .. tostring(k))
CLASSIFICATION = {}
-- order: VT > SW:P (after 5 Shadow Weaving stacks) > DP > Mind Blast > Mind Flay
priBase(); dots()
k = reco(); check(k == "vt", "nothing on the target: Vampiric Touch: " .. tostring(k))
dots(15); k = reco(); check(k == "dp", "VT up, Weaving 0: no SW:P yet, Devouring Plague: " .. tostring(k))
dots(15, nil, 20); k, n = reco(); check(k == "mb", "VT, DP up: Mind Blast: " .. tostring(k) .. " " .. tostring(n))
check(n:find(S(48127), 1, true), "note names Mind Blast")
COOLDOWNS[S(48127)] = 5; k = reco(); check(k == "mf", "Mind Blast on cooldown: Mind Flay filler: " .. tostring(k))
dots(15, nil, 20, 3); k = reco(); check(k == "mf", "Weaving 3: still no SW:P: " .. tostring(k))
dots(15, nil, 20, 5); k = reco(); check(k == "swp", "Weaving 5: SW:P: " .. tostring(k))
dots(15, 18, 20, 5); k = reco(); check(k == "mf", "all DoTs up, Mind Blast on cooldown: Mind Flay: " .. tostring(k))
COOLDOWNS[S(48127)] = 0.2; k = reco(); check(k == "mb", "Mind Blast ready in 0.2 s (wait tolerance 0.3): it keeps the glow: " .. tostring(k))
COOLDOWNS[S(48127)] = 0.9; k = reco(); check(k == "mf", "ready in 0.9 s: Mind Flay now: " .. tostring(k))
p.priWait = 1; k = reco(); check(k == "mb", "wait tolerance 1 s: Mind Blast: " .. tostring(k)); p.priWait = 0.3
-- Shadow Weaving wait ends after PRI_SWP_WAIT s on the same target, or without the talent
priBase(); dots(15, nil, 20, 2); COOLDOWNS[S(48127)] = 5; COOLDOWNS[S(34433)] = 200
k = reco(); check(k == "mf", "Weaving 2: waiting: " .. tostring(k))
for i = 1, 90 do Tick(0.15) end -- 13.5 s on the same target
dots(15, nil, 20, 2); k, n = reco(); check(k == "swp", "waited long enough: SW:P without 5 stacks: " .. tostring(k) .. " " .. tostring(n))
priBase(); KNOWN[15257], KNOWN[15331], KNOWN[15332] = false, false, false; dots(15, nil, 20, 0); COOLDOWNS[S(48127)] = 5
k = reco(); check(k == "swp", "no Shadow Weaving talent: SW:P at once: " .. tostring(k))
-- DoT refresh: VT before it falls off (cast time + latency), others only when gone
priBase(); dots(1.2, 18, 20, 5); COOLDOWNS[S(48127)] = 5
k, n = reco(); check(k == "vt" and n:find("0.9", 1, true), "VT with 0.9 s left (cast 1.5 s + latency 0.1 s): renew: " .. tostring(k) .. " " .. tostring(n))
dots(2.0, 18, 20, 5); k = reco(); check(k == "mf", "VT with 1.7 s left: not yet: " .. tostring(k))
dots(nil, 18, 20, 5); k = reco(); check(k == "vt", "VT gone: VT: " .. tostring(k))
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(48160)); k = reco(); check(k ~= "vt", "VT just cast, aura not yet seen: no second VT: " .. tostring(k))
for i = 1, 6 do Tick(0.15) end; k = reco(); check(k == "vt", "VT really missing: recommended again: " .. tostring(k))
for key in pairs(M.lastCastAt) do M.lastCastAt[key] = nil end
dots(10, 1.0, 1.0, 5); k = reco(); check(k ~= "swp" and k ~= "dp", "SW:P and DP with 0.7 s left: no clipping: " .. tostring(k))
CASTING.player = { S(48160), 0, 0 }; dots(nil, 18, 20, 5); k = reco(); check(k ~= "vt", "casting VT right now: no second VT: " .. tostring(k)); CASTING = {}
-- cast times: VT needs a standing player, Mind Blast too; instants stay
priBase(); dots(nil, nil, nil, 5); MOVING = true
k, n = reco(); check(k == "swp", "moving: SW:P (instant), no Vampiric Touch: " .. tostring(k))
dots(nil, 18, nil, 5); k = reco(); check(k == "dp", "moving: Devouring Plague: " .. tostring(k))
dots(nil, 18, 20, 5); k, n = reco(); check(k == "swd" and n:find(S(48158), 1, true), "moving: Shadow Word: Death: " .. tostring(k) .. " " .. tostring(n))
COOLDOWNS[S(48158)] = 8; k, n = reco(); check(k == nil and n == L("Bewegung: nichts Sofortiges bereit"), "moving, nothing instant ready: no glow and a note: " .. tostring(k) .. " " .. tostring(n))
PLAYER_HP = 35; COOLDOWNS[S(48158)] = nil; k = reco(); check(k ~= "swd", "Shadow Word: Death below 40% health: backlash, no hint: " .. tostring(k)); PLAYER_HP = nil; MOVING = nil
-- Shadow Word: Death as a filler (setting)
priBase(); dots(15, 18, 20, 5); p.priSwdMode = "moving"; COOLDOWNS[S(48127)] = 5
k = reco(); check(k == "mf", "standing, setting 'moving': Mind Flay: " .. tostring(k))
p.priSwdMode = "filler"; k = reco(); check(k == "swd", "setting 'filler': Shadow Word: Death before Mind Flay: " .. tostring(k))
p.priSwdMode = "off"; MOVING = true; k = reco(); check(k ~= "swd", "setting off: never: " .. tostring(k)); MOVING = nil; p.priSwdMode = "moving"
-- Shadowfiend: 15 s into the fight, or below the mana threshold
priBase(); dots(15, 18, 20, 5); COOLDOWNS[S(48127)] = 5
k = reco(); check(k ~= "fiend", "2 s into the fight, full mana: no Shadowfiend: " .. tostring(k))
M.priTrack.start = GetTime() - 16; k, n = reco(); check(k == "fiend" and n:find("16", 1, true), "16 s into the fight: Shadowfiend: " .. tostring(k) .. " " .. tostring(n))
M.priTrack.start = GetTime() - 2; PLAYER_MANA = 15000; k, n = reco(); check(k == "fiend" and n:find("50", 1, true), "mana 50% (< 60): Shadowfiend early: " .. tostring(k) .. " " .. tostring(n))
p.priFiendMode = "time"; k = reco(); check(k ~= "fiend", "mode 'time': low mana alone doesn't count: " .. tostring(k))
p.priFiendMode = "mana"; M.priTrack.start = GetTime() - 30; PLAYER_MANA = 30000; k = reco(); check(k ~= "fiend", "mode 'mana': time alone doesn't count: " .. tostring(k))
p.priFiendMode = "both"; p.priFiendMana = 30; PLAYER_MANA = 15000; M.priTrack.start = GetTime() - 2; k = reco(); check(k ~= "fiend", "threshold 30%: 50% mana is fine: " .. tostring(k)); p.priFiendMana = 60
PLAYER_MANA = 15000; COOLDOWNS[S(34433)] = 200; k = reco(); check(k ~= "fiend", "Shadowfiend on cooldown: " .. tostring(k))
COOLDOWNS = { [S(48127)] = 5 }; INCOMBAT = false; k = reco(); check(k ~= "fiend", "out of combat: no Shadowfiend: " .. tostring(k)); INCOMBAT = true
RANGE.target = 0; k = reco(); check(k ~= "fiend", "out of range: " .. tostring(k)); RANGE = {}
-- Dispersion for mana: low mana, no Shadowfiend about to help
priBase(); dots(15, 18, 20, 5); COOLDOWNS[S(48127)] = 5; COOLDOWNS[S(34433)] = 200; PLAYER_MANA = 6000 -- 20%
k, n = reco(); check(k == "disp" and st("disp") == "glow" and n:find("20", 1, true), "mana 20%, Fiend on cooldown: Dispersion (green): " .. tostring(k) .. " " .. tostring(st("disp")))
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(34433)); COOLDOWNS[S(48127)] = 5; COOLDOWNS[S(34433)] = 300
k = reco(); check(k ~= "disp", "Shadowfiend running (cast just now): no Dispersion: " .. tostring(k))
for key in pairs(M.lastCastAt) do M.lastCastAt[key] = nil end
COOLDOWNS[S(34433)] = 3; k = reco(); check(k ~= "disp", "Shadowfiend back in 3 s: wait for it: " .. tostring(k))
COOLDOWNS[S(34433)] = 200; PLAYER_MANA = 9000; k = reco(); check(k ~= "disp", "mana 30%: not yet: " .. tostring(k))
PLAYER_MANA = 6000; COOLDOWNS[S(47585)] = 100; k = reco(); check(k ~= "disp", "Dispersion on cooldown: " .. tostring(k)); COOLDOWNS[S(47585)] = nil
KNOWN[34433] = false; PLAYER_MANA = 6000; k = reco(); check(k == "disp", "no Shadowfiend learned: Dispersion: " .. tostring(k)); KNOWN = {}
p.priDispMana = 10; k = reco(); check(k ~= "disp", "threshold 10%: " .. tostring(k)); p.priDispMana = 25
-- Mind Flay: keep the channel until its 2nd tick
priBase(); dots(15, 18, 20, 5)
local now = GetTime()
CHANNELS.player = { S(48156), now * 1000, now * 1000 + 3000 }
k, n = reco(); check(k == "mf" and n == L("Gedankenschinden: 2. Tick abwarten"), "channeling Mind Flay, Mind Blast ready: wait for tick 2: " .. tostring(k) .. " " .. tostring(n))
now = GetTime(); CHANNELS.player = { S(48156), (now - 2.2) * 1000, (now - 2.2) * 1000 + 3000 }
k = reco(); check(k == "mb", "2 ticks done: Mind Blast: " .. tostring(k))
now = GetTime(); CHANNELS.player = { S(48156), now * 1000, now * 1000 + 2500 }; dots(0.5, 18, 20, 5)
k = reco(); check(k == "vt", "VT about to fall off before tick 2: switch: " .. tostring(k))
CHANNELS = {}
-- Mind Blast rule: T9 always, T10 4-piece without unless nobody else recovers mana; settings
priBase(); dots(15, 18, 20, 5)
k, n = reco(); check(k == "mb" and n:find(L("MB: mit"), 1, true), "no set: Mind Blast: " .. tostring(k) .. " " .. tostring(n))
EQUIPPED[1], EQUIPPED[3], EQUIPPED[5], EQUIPPED[7] = link(48035), link(48029), link(48031), link(48033) -- T9 Velen's, 4 pieces
FireEvent("UNIT_INVENTORY_CHANGED", "player"); k, n = reco(); check(k == "mb" and n:find(L("MB: mit (T9)"), 1, true), "T9: Mind Blast always: " .. tostring(k) .. " " .. tostring(n))
p.priManaReg = true; k = reco(); check(k == "mb", "T9 with another recovery source: still Mind Blast: " .. tostring(k)); p.priManaReg = false
EQUIPPED = {}; EQUIPPED[1], EQUIPPED[3], EQUIPPED[5] = link(51261), link(51264), link(51263) -- T10: 3 pieces
FireEvent("UNIT_INVENTORY_CHANGED", "player"); p.priManaReg = true; k = reco(); check(k == "mb", "T10 with 3 pieces: no 4-piece bonus: Mind Blast: " .. tostring(k)); p.priManaReg = false
EQUIPPED[7] = link(51262); FireEvent("UNIT_INVENTORY_CHANGED", "player")
k, n = reco(); check(k == "mb" and n:find(L("MB: mit (T10, kein Rückgewinner)"), 1, true), "T10 4-piece, nobody else (default): Mind Blast stays: " .. tostring(k) .. " " .. tostring(n))
p.priManaReg = true; k, n = reco(); check(k == "mf", "T10 4-piece, another mana source: no Mind Blast, Mind Flay: " .. tostring(k) .. " " .. tostring(n))
p.priMindBlast = "always"; k = reco(); check(k == "mb", "setting always: " .. tostring(k))
p.priMindBlast = "never"; p.priManaReg = false; k = reco(); check(k == "mf", "setting never: " .. tostring(k))
p.priMindBlast = "auto"
Slash("manareg an"); check(p.priManaReg == true, "/ch manareg an"); k = reco(); check(k == "mf", "after /ch manareg an: " .. tostring(k))
Slash("manareg aus"); check(p.priManaReg == false, "/ch manareg aus"); k = reco(); check(k == "mb", "after /ch manareg aus: " .. tostring(k))
Slash("mindblast nie"); k = reco(); check(k == "mf", "/ch mindblast nie: " .. tostring(k)); Slash("mindblast immer"); k = reco(); check(k == "mb", "/ch mindblast immer: " .. tostring(k)); Slash("mindblast auto")
Slash("schatten"); check(OUT[#OUT]:find("T10", 1, true) ~= nil, "status shows the set pieces: " .. tostring(OUT[#OUT]))
EQUIPPED = {}; FireEvent("UNIT_INVENTORY_CHANGED", "player")
-- AoE: Mind Sear instead of Mind Flay with 3 enemies fighting (combat log), or by setting
priBase(); dots(15, 18, 20, 5); COOLDOWNS[S(48127)] = 5
k = reco(); check(k == "mf", "single target: Mind Flay: " .. tostring(k))
hitOther("GUID-m1"); hitMe("GUID-m2"); k = reco(); check(k == "mf", "two enemies: Mind Flay: " .. tostring(k))
hitOther("GUID-m3"); k, n = reco(); check(k == "ms" and n:find(S(53023), 1, true), "three enemies: Mind Sear: " .. tostring(k) .. " " .. tostring(n))
check(M.PriInfoText(M.PriState(GetTime()), ""):find("AoE", 1, true), "info line shows AoE")
FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, "UNIT_DIED", nil, nil, 0, "GUID-m3", "Mob", 0xa48); k = reco(); check(k == "mf", "one died: Mind Flay: " .. tostring(k))
p.priAoeMode = "on"; k = reco(); check(k == "ms", "AoE on: Mind Sear: " .. tostring(k))
Slash("aoe aus"); check(p.priAoeMode == "off", "/ch aoe aus"); hitOther("GUID-m3"); k = reco(); check(k == "mf", "AoE off: Mind Flay: " .. tostring(k))
Slash("aoe an"); k = reco(); check(k == "ms", "/ch aoe an"); Slash("aoe auto"); check(p.priAoeMode == "auto", "/ch aoe auto")
p.priAoeMode = "on"; MOVING = true; dots(15, 18, 20, 5); COOLDOWNS[S(48158)] = 8; k = reco(); check(k ~= "ms", "AoE while moving: no channel: " .. tostring(k)); MOVING = nil
KNOWN[53023], KNOWN[48045] = false, false; k = reco(); check(k == "mf", "Mind Sear not learned: Mind Flay: " .. tostring(k)); KNOWN = {}
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(next(M.priTrack.hostile) == nil, "tracking reset after combat")
-- cooldown button: on-use trinkets/gloves of its macro and the potion
priBase(); dots(15, 18, 20, 5); COOLDOWNS[S(48127)] = 5
k = reco(); check(k ~= "cd", "nothing on use: no cooldown glow: " .. tostring(k))
EQUIPPED[13] = link(12345); ITEM_USE[12345] = "Use: bang"; invChanged()
check(macro("cd"):find("/use 13", 1, true) and not macro("cd"):find("/use 14", 1, true), "macro uses the on-use trinket: " .. macro("cd"))
k, n = reco(); check(k == "cd" and n == L("Schmuckstück bereit"), "trinket ready: cooldown button: " .. tostring(k) .. " " .. tostring(n))
SLOT_COOLDOWNS[13] = 60; k = reco(); check(k ~= "cd", "trinket on cooldown: " .. tostring(k))
SLOT_COOLDOWNS = {}; INCOMBAT = false; k = reco(); check(k ~= "cd", "out of combat: no cooldown glow: " .. tostring(k)); INCOMBAT = true
EQUIPPED[10] = link(54321); ITEM_USE[54321] = "Use: gloves"; invChanged()
check(macro("cd"):find("/use 10", 1, true), "gloves with a use effect join the macro")
p.useGloves = false; invChanged(); check(not macro("cd"):find("/use 10", 1, true), "gloves option off: not in the macro"); p.useGloves = true
-- no mana for anything: Hymn of Hope as a last resort
priBase(); dots(15, 18, 20, 5); COOLDOWNS[S(48127)] = 5; COOLDOWNS[S(34433)] = 200; COOLDOWNS[S(47585)] = 100
PLAYER_MANA = 1500; USABLE[S(48156)] = false; k, n = reco(); check(k == "hymn" and n:find("5", 1, true), "no mana, Dispersion and Fiend on cooldown: Hymn of Hope: " .. tostring(k) .. " " .. tostring(n))
USABLE[S(64901)] = false; k = reco(); check(k == nil, "Hymn blocked in Shadowform: nothing: " .. tostring(k))
USABLE = {}; PLAYER_MANA = 30000
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "PRI_ROTA OK"
'''

# Defensives, aggro (Fade), interrupt (Silence).
PRI_DEF = r'''
local p = MH.db.profile
-- Dispersion below the health threshold
priBase(); dots(15, 18, 20, 5)
local k, n = reco(); check(k ~= "disp", "full health: " .. tostring(k))
PLAYER_HP = 25; k, n = reco(); check(k == "disp" and st("disp") == "urgent" and n:find("25", 1, true), "health 25%: Dispersion, red: " .. tostring(k) .. " " .. tostring(n))
PLAYER_HP = 31; k = reco(); check(k ~= "disp", "health 31%: " .. tostring(k))
p.priDispHP = 40; k = reco(); check(k == "disp", "threshold 40%: " .. tostring(k)); p.priDispHP = 30
PLAYER_HP = 25; COOLDOWNS[S(47585)] = 100; k = reco(); check(k ~= "disp", "Dispersion on cooldown: " .. tostring(k)); COOLDOWNS = {}
INCOMBAT = false; k = reco(); check(k ~= "disp", "out of combat: " .. tostring(k)); INCOMBAT = true
p.priDef = false; k = reco(); check(k ~= "disp", "defensive hints off: " .. tostring(k)); p.priDef = true; PLAYER_HP = nil
-- Power Word: Shield after damage, not with Weakened Soul or a shield up
priBase(); dots(15, 18, 20, 5)
k = reco(); check(k ~= "pws", "no damage: no shield: " .. tostring(k))
hitMe("GUID-m1", 5); PLAYER_HP = 70; k, n = reco(); check(k == "pws" and n:find("70", 1, true), "damage taken, health 70% (< 75): shield: " .. tostring(k) .. " " .. tostring(n))
PLAYER_HP = 90; k = reco(); check(k ~= "pws", "health 90%, small hit: no shield: " .. tostring(k))
hitMe("GUID-m1", 20); k, n = reco(); check(k == "pws" and n:find("25", 1, true), "burst 25% of max health in 4 s: shield: " .. tostring(k) .. " " .. tostring(n))
DEBUFFS.player = { aura(6788, 12) }; k = reco(); check(k ~= "pws", "Weakened Soul: no shield: " .. tostring(k)); DEBUFFS.player = {}
AURAS.player = { aura(15473), aura(48168), aura(48161), aura(48066, 20) }; k = reco(); check(k ~= "pws", "shield already up: " .. tostring(k))
AURAS.player = { aura(15473), aura(48168), aura(48161) }
COOLDOWNS[S(48066)] = 3; k = reco(); check(k ~= "pws", "shield on cooldown: " .. tostring(k)); COOLDOWNS = {}
for i = 1, 40 do Tick(0.15) end; k = reco(); check(k ~= "pws", "damage left the 4 s window: " .. tostring(k))
-- Aggro: Fade (group, scaled threat, boss units, status)
priBase(); dots(15, 18, 20, 5); PARTY = 4; RAID = {}
THREAT.target = { false, 1, 70, 60 }; k, n = reco(); check(k ~= "fade", "70% threat: no Fade: " .. tostring(k))
THREAT.target = { false, 1, 86, 80 }; k, n = reco(); check(k == "fade" and st("fade") == "urgent" and n:find("86", 1, true) and n:find("Training Dummy", 1, true), "86% (>= 85): Fade, red: " .. tostring(k) .. " " .. tostring(n))
check(M.PriInfoText(M.PriState(GetTime()), ""):find("86", 1, true), "info line shows the aggro percentage")
THREAT.target = { false, 1, 97, 90 }; PLAYER_HP = 20; k = reco(); check(k == "disp", "Dispersion (health) comes before Fade: " .. tostring(k)); PLAYER_HP = nil
k = reco(); check(k == "fade", "97%: Fade: " .. tostring(k))
THREAT.target = { false, 0, 10, 10 }; k = reco(); check(k ~= "fade", "threat low again: " .. tostring(k))
THREAT.target = { true, 3, 100, 100 }; k = reco(); check(k == "fade", "I tank (status 3, 100%): Fade: " .. tostring(k))
THREAT.target = { false, 2, 50, 50 }; k = reco(); check(k == "fade", "status 2 at 50%: Fade: " .. tostring(k))
THREAT.target = { false, 1, 40, 40 }; BOSSES.boss1 = { name = "Boss", hp = 100 }; THREAT.boss1 = { false, 1, 92, 90 }
k, n = reco(); check(k == "fade" and n:find("Boss", 1, true), "boss unit at 92%: Fade names the boss: " .. tostring(k) .. " " .. tostring(n)); BOSSES = {}; THREAT = {}
THREAT.target = { false, 1, 90, 90 }; COOLDOWNS[S(25429)] = 20; k = reco(); check(k ~= "fade", "Fade on cooldown: " .. tostring(k)); COOLDOWNS = {}
p.priFadePct = 95; k = reco(); check(k ~= "fade", "threshold 95%: 90% is fine: " .. tostring(k))
THREAT.target = { false, 1, 96, 90 }; k = reco(); check(k == "fade", "threshold 95%, at 96%: " .. tostring(k)); p.priFadePct = 85
THREAT.target = { false, 1, 90, 90 }; p.priFade = false; k = reco(); check(k ~= "fade", "Fade hint off: " .. tostring(k)); p.priFade = true
PARTY = 0; RAID = {}; k = reco(); check(k ~= "fade", "solo: no Fade: " .. tostring(k))
PARTY = 4; INCOMBAT = false; k = reco(); check(k ~= "fade", "out of combat: " .. tostring(k)); INCOMBAT = true
Slash("fade 95"); check(p.priFadePct == 95, "/ch fade 95"); k = reco(); check(k ~= "fade", "after /ch fade 95: " .. tostring(k)); Slash("fade 85")
PARTY = 0; RAID = { ME, TANKY }
-- Silence on interruptible casts: setting, bosses, not-interruptible, focus, range, cooldown
priBase(); dots(15, 18, 20, 5)
local ms = GetTime() * 1000
CASTING.target = { "Heilung", ms - 500, ms + 3000 }
k = reco(); check(k ~= "silence", "kick hint off by default: " .. tostring(k))
p.priKick = true; k, n = reco(); check(k == "silence" and st("silence") == "urgent" and n:find("Heilung", 1, true), "target casts: Silence, red: " .. tostring(k) .. " " .. tostring(n))
CASTING.target = { "Heilung", ms - 500, ms + 3000, true }; k = reco(); check(k ~= "silence", "notInterruptible: " .. tostring(k))
CASTING.target = { "Heilung", ms - 500, ms + 3000, 1 }; k = reco(); check(k ~= "silence", "notInterruptible as a number: " .. tostring(k))
CASTING.target = { "Heilung", ms - 500, ms + 3000, "x" }; k = reco(); check(k == "silence", "an odd 9th value is not trusted as 'immune': " .. tostring(k))
CASTING.target = { "Heilung", GetTime() * 1000 - 500, GetTime() * 1000 + 100 }; k = reco(); check(k ~= "silence", "almost finished: " .. tostring(k))
ms = GetTime() * 1000; CASTING.target = { "Heilung", ms - 500, ms + 3000 }
BOSSES.boss1 = { name = "Boss", hp = 100, guid = TARGETGUID }; k = reco(); check(k ~= "silence", "bosses count as immune: " .. tostring(k)); BOSSES = {}
LEVELS.target = -1; k = reco(); check(k ~= "silence", "level ?? counts as a boss: " .. tostring(k)); LEVELS = {}
COOLDOWNS[S(15487)] = 30; k = reco(); check(k ~= "silence", "Silence on cooldown: " .. tostring(k)); COOLDOWNS = {}
RANGE.target = 0; k = reco(); check(k ~= "silence", "out of range: " .. tostring(k)); RANGE = {}
KNOWN[15487] = false; k = reco(); check(k ~= "silence", "talent missing: " .. tostring(k)); KNOWN = {}
CASTING = {}; CHANNELS.target = { "Kanal", GetTime() * 1000 - 200, GetTime() * 1000 + 3000 }; k = reco(); check(k == "silence", "target channels: Silence: " .. tostring(k))
CHANNELS.target = { "Kanal", GetTime() * 1000 - 200, GetTime() * 1000 + 3000, true }; k = reco(); check(k ~= "silence", "channel not interruptible: " .. tostring(k)); CHANNELS = {}
FOCUS = { name = "Caster", hostile = true, guid = "GUID-focus" }; ms = GetTime() * 1000; CASTING.focus = { "Furcht", ms - 500, ms + 3000 }
k, n = reco(); check(k == "silence" and n:find("Caster", 1, true), "the focus casts: Silence (Shift-click): " .. tostring(k) .. " " .. tostring(n))
FOCUS.dead = true; k = reco(); check(k ~= "silence", "dead focus: " .. tostring(k)); FOCUS = nil; CASTING = {}
INCOMBAT = false; CASTING.target = { "Heilung", GetTime() * 1000 - 500, GetTime() * 1000 + 3000 }; k = reco(); check(k ~= "silence", "out of combat: " .. tostring(k)); CASTING = {}
Slash("kick aus"); check(p.priKick == false, "/ch kick aus"); Slash("kick an"); check(p.priKick == true, "/ch kick an"); Slash("kick")
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "PRI_DEF OK"
'''

# ---------------------------------------------------------------------------------------------
# Death Knight (own Lua states): login (Blood and Unholy), rune engine, TankCore taunt/defensives.
# ---------------------------------------------------------------------------------------------
DKCOMMON = r'''
function npcGuid(id) return string.format("0xF1300%05X000001", id) end
ME = { name = "Kahuchan", class = "DEATHKNIGHT" }
TANKY = { name = "Tanky", class = "WARRIOR" }
BLOOD_SET = { "dcmd", "grip", "ibf", "vb", "rt", "ams", "rs", "it", "ps", "pest", "ds", "hs", "bb", "dnd", "how", "bt", "dc", "erw" }
UNHOLY_SET = { "garg", "bone", "raise", "army", "it", "ps", "pest", "bs", "ss", "dc", "how", "erw", "bt", "dnd", "bb", "gfrenzy" }
function B(k) return FRAMES["ClassHelperBuff_" .. k] end
-- rune state: cd[i] = seconds left on rune i, types[i] = current type (4 = Death); fires RUNE_POWER_UPDATE
function runes(cd, types) RUNE_CD = cd or {}; RUNE_TYPES = types or {}; FireEvent("RUNE_POWER_UPDATE", 1) end
function dkState() return M.DkState(GetTime()) end
function dkReco() upd(2); OUT[#OUT + 1] = "DKNOTE " .. tostring(M.dkReco) .. " " .. tostring(M.dkNote); return M.dkReco, M.dkNote end
function st(k) return M.buttons[k] and M.buttons[k].state end
function cl(ev, dstGUID, dstName, spell, amount)
  FireEvent("COMBAT_LOG_EVENT_UNFILTERED", 0, ev, TARGETGUID or "GUID-boss", "Boss", 0xa48, dstGUID, dstName, 0x514, spell, S(spell) or "?", 1, "DEBUFF", amount)
end
function boss(npc, name, target) TARGETGUID, TARGETNAME, TARGETTARGET = npcGuid(npc), name, target end
function dkBase()
  INCOMBAT = true
  AURAS.player, DEBUFFS, THREAT = {}, { player = {} }, {}
  COOLDOWNS, COOLDOWN_DURATION, RANGE, USABLE, SPELL_RANGE, BOSSES = {}, {}, {}, {}, {}, {}
  TARGET_HP, PLAYER_HP, NOTARGET, INSTANCE, PLAYER_RP = 100, nil, nil, nil, 50
  TARGETNAME, TARGETGUID, TARGETTARGET = "Training Dummy", nil, nil
  RAID = { ME, TANKY }
  for k in pairs(M.lastCastAt) do M.lastCastAt[k] = nil end
  runes({})
end
function endCombat() INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd() end
'''

# Blood DK at login: buttons, macros, buff bar (presence, horn, runeforge), options, slash commands, modes.
DK_LOGIN = r'''
upd()
check(M.CLASS == "DEATHKNIGHT" and M.activeRota == "blood", "Blood DK at login: " .. tostring(M.activeRota))
checkNoMage("deathknight")
check(FRAMES.ClassHelperButton_seal == nil and FRAMES.ClassHelperButton_hor == nil and FRAMES.ClassHelperBuff_pal_seal == nil, "no paladin frames")
local o = opts()
check(o.args.paladin.hidden() == true and o.args.paladinProtTaunt.hidden() == true and o.args.palret.hidden() == true, "paladin options hidden")
for _, g in ipairs({ "deathknight", "dkBlood", "dkBloodTaunt", "dkBloodDef", "dkUnholy" }) do check(o.args[g].hidden() == false, "DK option group shown: " .. g) end
check(ClassHelperFrame.__shown, "rotation bar shown")
for _, k in ipairs(BLOOD_SET) do check(shown(k), "Blood button shown: " .. k) end
for _, k in ipairs({ "garg", "bone", "raise", "army", "ss", "bs", "gfrenzy", "mob", "drw", "upres" }) do check(not shown(k), "not in the Blood set: " .. k) end
-- fixed macros, names from GetSpellInfo
check(macro("dcmd"):find("/cast [@target,harm,nodead] " .. S(56222), 1, true), "Dark Command on the hostile target: " .. macro("dcmd"))
check(macro("grip"):find("/cast [@target,harm,nodead] " .. S(49576), 1, true), "Death Grip on the hostile target")
check(macro("hs"):find("/cast " .. S(55262), 1, true), "Heart Strike known: hs button casts it")
check(macro("rs") == "#showtooltip " .. S(56815) .. "\n/cast " .. S(56815), "Rune Strike button: " .. macro("rs"))
check(not macro("it"):find("/use 10", 1, true), "no mage gloves line in DK macros")
KNOWN[55262] = false; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(macro("hs"):find("/cast " .. S(49930), 1, true), "Heart Strike unknown: Blood Strike: " .. macro("hs"))
KNOWN[55262] = nil; FireEvent("PLAYER_TALENT_UPDATE"); upd()
-- buff bar
for _, k in ipairs({ "dk_presence", "dk_horn", "flask", "food", "dk_forge" }) do check(buffShown(k), "Blood buff entry shown: " .. k) end
for _, k in ipairs({ "dk_bone", "dk_ghoul", "dk_diseases", "dk_desolation" }) do check(not buffShown(k), "Unholy-only buff entry hidden: " .. k) end
check(B("flask").flaskKey == "stoneblood", "Blood flask: Stoneblood (even before Frost Presence): " .. tostring(B("flask").flaskKey))
check(B("dk_presence").__attr.spell == S(48263), "presence button casts Frost Presence: " .. tostring(B("dk_presence").__attr.spell))
check(isRed(B("dk_presence")) and isRed(B("dk_horn")) and isGrey(B("dk_forge")), "no presence/horn: red, no weapon: grey")
PLAYER_FORM = 48266; upd(); check(isRed(B("dk_presence")), "Blood Presence as tank: red")
PLAYER_FORM = 48263; upd(); check(isGreen(B("dk_presence")), "Frost Presence: green")
AURAS.player = { { S(58646), 0, GetTime() + 300, 58646 } }; upd(); check(isGreen(B("dk_horn")), "Strength of Earth counts as Horn of Winter")
AURAS.player = { { S(57623), 0, GetTime() + 100, 57623 } }; upd(); check(isGreen(B("dk_horn")), "Horn of Winter green")
EQUIPPED[16] = "|Hitem:49623:3847:0:0:0:0:0:0|h[x]|h"; upd(); check(isGreen(B("dk_forge")), "Stoneskin Gargoyle on a tank: green")
EQUIPPED[16] = "|Hitem:49623:3368:0:0:0:0:0:0|h[x]|h"; upd(); check(isYellow(B("dk_forge")), "Fallen Crusader on a tank: yellow")
EQUIPPED[16] = "|Hitem:49623:0:0:0:0:0:0:0|h[x]|h"; upd(); check(isRed(B("dk_forge")), "no runeforge: red")
EQUIPPED[16] = "|Hitem:49623:3847:0:0:0:0:0:0|h[x]|h"
-- recommendation hook: out of combat with a fresh hostile target the opener's pull (Icy Touch); info line with runes and runic power
PLAYER_RP = 35; upd()
check(M.dkReco == "it" and M.dkState and M.dkState.rp == 35, "Blood out of combat with a target: the pull, Icy Touch: " .. tostring(M.dkReco))
check(M.KR.info.__text:find("B2 U2 F2 D0", 1, true) and M.KR.info.__text:find("RP 35", 1, true), "info line: runes and RP: " .. M.KR.info.__text)
NOTARGET = true; AURAS.player = { { S(57623), 0, GetTime() + 100, 57623 } }; upd()
check(M.dkReco == nil, "no target, Horn up: nothing: " .. tostring(M.dkReco))
for _, b in pairs(M.buttons) do check(b.state ~= "glow" and b.state ~= "urgent", "no glow without a recommendation") end
NOTARGET = nil
-- slash commands and modes
local before = #OUT
Slash("dk"); check(#OUT == before + 5 and OUT[before + 4]:find(S(62158), 1, true), "/ch dk prints the status incl. the runeforge: " .. tostring(OUT[before + 4]))
Slash("rota unholy"); upd()
check(M.activeRota == "unholy" and shown("garg") and not shown("dcmd") and buffShown("dk_ghoul") and B("dk_presence").__attr.spell == S(48266), "/ch rota unholy: Unholy set, Blood Presence wanted")
Slash("rota frost"); upd()
check(M.activeRota == "dkfrost" and not ClassHelperFrame.__shown and FRAMES.ClassHelperBuffBar.__shown and buffShown("dk_presence"), "/ch rota frost: bar hidden, buff bar stays")
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); Slash("rota blut"); upd()
check(M.activeRota == "dkfrost" and M.rotaPending, "mode change in combat: after combat")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(M.activeRota == "blood" and ClassHelperFrame.__shown and shown("dcmd"), "after combat: Blood")
Slash("rota auto"); check(MH.db.profile.dkRotationMode == "auto" and M.activeRota == "blood", "auto: Blood by talents")
Slash("aoe an"); check(MH.db.profile.dkAoe == true and dkState().aoe, "AoE on"); Slash("aoe aus")
for _, cmd in ipairs({ "help", "", "rota", "report", "debug on", "debug off", "flask", "analyse start", "analyse stop", "dk", "aoe" }) do Slash(cmd) end
Slash("aoe aus")
-- options: valid, texts translated, setters
local function txt(v) if type(v) == "function" then return v() end return v end
for _, g in ipairs({ "deathknight", "dkBlood", "dkBloodTaunt", "dkBloodDef", "dkUnholy" }) do
  OUT[#OUT + 1] = "DKOPT " .. txt(o.args[g].name)
  for key, a in pairs(o.args[g].args) do
    local nm = txt(a.name)
    check(type(nm) == "string" and nm ~= "", "option name: " .. key)
    OUT[#OUT + 1] = "DKOPT " .. nm .. " | " .. tostring(txt(a.desc) or "")
    if a.disabled then a.disabled() end
    if a.values then for _, v in pairs(txt(a.values)) do OUT[#OUT + 1] = "DKOPT   " .. v end end
  end
end
check(MH.db.profile.dkOpener == true and MH.db.profile.dkDsHpPct == 70 and MH.db.profile.dkRtPct == 50 and MH.db.profile.dkVbPct == 40
  and MH.db.profile.dkIbfPct == 30 and MH.db.profile.dkGargMode == "buffs" and MH.db.profile.dkGargPresence == false, "DK defaults")
check(MH.db.profile.dkTaunt == true and MH.db.profile.dkT_fester == true and MH.db.profile.dkT_festerN == 6 and MH.db.profile.dkD_breath == true
  and MH.db.profile.dkD_stomp == false and MH.db.profile.dkD_buffetN == 5, "TankCore defaults with prefix dk")
check(o.args.dkBloodDef.args.dkD_breath ~= nil and o.args.paladinProtDef.args.palD_breath == nil, "Frost Breath only for the DK")
o.args.deathknight.args.dkRotationMode.set(nil, "unholy"); check(M.activeRota == "unholy", "mode option switches"); o.args.deathknight.args.dkRotationMode.set(nil, "auto")
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "DK_LOGIN OK"
'''

# Unholy DK at login: buttons, Gargoyle macro with gloves/trinkets, buff bar (Bone Shield, ghoul,
# runeforge, diseases, Desolation) and the state fields.
DK_UNHOLY = r'''
upd()
check(M.activeRota == "unholy", "Unholy DK at login: " .. tostring(M.activeRota))
checkNoMage("deathknight unholy")
for _, k in ipairs(UNHOLY_SET) do check(shown(k), "Unholy button shown: " .. k) end
for _, k in ipairs({ "dcmd", "grip", "ibf", "vb", "rt", "ams", "rs", "ds", "hs" }) do check(not shown(k), "Blood-only button hidden: " .. k) end
for _, k in ipairs({ "dk_presence", "dk_horn", "dk_bone", "dk_ghoul", "flask", "food", "dk_forge", "dk_diseases", "dk_desolation" }) do check(buffShown(k), "Unholy buff entry shown: " .. k) end
check(B("flask").flaskKey == "endlessrage", "Unholy flask: Endless Rage")
check(B("dk_presence").__attr.spell == S(48266), "Unholy wants Blood Presence")
-- Gargoyle: trinkets, gloves with a tinker, racials before the summon
check(macro("garg") == "#showtooltip " .. S(49206) .. "\n/cast " .. S(49206), "Gargoyle without on-use items: " .. macro("garg"))
EQUIPPED[13] = "|Hitem:50353|h[x]|h"; EQUIPPED[14] = "|Hitem:50362|h[x]|h"; ITEM_USE[50353] = "Use"
EQUIPPED[10] = "|Hitem:50000:3604:0:0:0:0:0:0|h[x]|h"
FireEvent("UNIT_INVENTORY_CHANGED", "player")
check(macro("garg") == "#showtooltip " .. S(49206) .. "\n/use 10\n/use 13\n/cast " .. S(49206), "Gargoyle: gloves tinker + on-use trinket before the summon: " .. macro("garg"))
local items = M.dkGargSlots; check(#items == 2 and items[1] == 10 and items[2] == 13, "Gargoyle macro slots recorded")
SLOT_COOLDOWNS = { [10] = 30, [13] = 0 }; check(M.DkGargItems(), "trinket of the macro ready")
SLOT_COOLDOWNS = {}
opts().args.dkUnholy.args.dkGargGloves.set(nil, false)
check(macro("garg") == "#showtooltip " .. S(49206) .. "\n/use 13\n/cast " .. S(49206), "gloves option off: " .. macro("garg"))
INCOMBAT = true; opts().args.dkUnholy.args.dkGargGloves.set(nil, true); check(MH.db.profile.dkGargGloves == false, "gloves option refused in combat")
INCOMBAT = false; opts().args.dkUnholy.args.dkGargGloves.set(nil, true)
EQUIPPED[10] = "|Hitem:50000:0:0:0:0:0:0:0|h[x]|h"; FireEvent("UNIT_INVENTORY_CHANGED", "player")
check(not macro("garg"):find("/use 10", 1, true), "gloves without use effect: no /use 10")
EQUIPPED[10], EQUIPPED[13], EQUIPPED[14], ITEM_USE = nil, nil, nil, {}
FireEvent("UNIT_INVENTORY_CHANGED", "player")
-- buff bar
PET = false; upd(); check(isRed(B("dk_ghoul")) and B("dk_ghoul").__attr.spell == S(46584), "no ghoul: red, click raises it")
PET = true; upd(); check(isGreen(B("dk_ghoul")), "ghoul out: green")
PET_DEAD = true; upd(); check(isRed(B("dk_ghoul")) and not dkState().ghoul, "dead ghoul: red"); PET_DEAD = nil
check(isRed(B("dk_bone")), "Bone Shield missing: red")
AURAS.player = { { S(49222), 3, GetTime() + 200, 49222 } }; upd(); check(isGreen(B("dk_bone")) and dkState().boneShieldCharges == 3, "Bone Shield up, charges")
check(isGrey(B("dk_desolation")), "Desolation not talented: grey")
TALENTS = { { tab = 3, id = 66799, rank = 5 }, { tab = 3, id = 49208, rank = 3 } }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(isRed(B("dk_desolation")), "Desolation talented, buff missing: red")
local St = dkState(); check(St.desolationTalent == 5 and St.reaping == 3, "talent ranks by name: Desolation 5, Reaping 3")
AURAS.player[#AURAS.player + 1] = { S(66803), 0, GetTime() + 20, 66803 }; upd(); check(isYellow(B("dk_desolation")), "Desolation up (20 s): yellow")
check(dkState().desolation, "state: Desolation")
check(isRed(B("dk_diseases")), "no diseases: red")
DEBUFFS.target = { { S(55095), 0, GetTime() + 12, 55095 }, { S(55078), 0, GetTime() + 9, 55078 } }; upd()
check(isYellow(B("dk_diseases")), "both diseases (9 s left): yellow")
St = dkState(); check(St.ff and St.bp and math.abs(St.bpRemain - 9) < 0.5 and St.diseases, "state: diseases with remaining time")
DEBUFFS.target = { { S(55095), 0, GetTime() + 12, 55095, "raid2" }, { S(55078), 0, GetTime() + 9, 55078 } }; upd()
check(isRed(B("dk_diseases")) and not dkState().ff, "another DK's Frost Fever doesn't count")
NOTARGET = true; upd(); check(isGrey(B("dk_diseases")), "no target: grey"); NOTARGET = nil; DEBUFFS.target = nil
EQUIPPED[16] = "|Hitem:49623:3368:0:0:0:0:0:0|h[x]|h"; upd(); check(isGreen(B("dk_forge")), "Fallen Crusader: green")
EQUIPPED[16] = "|Hitem:49623:3369:0:0:0:0:0:0|h[x]|h"; upd(); check(isYellow(B("dk_forge")), "Cinderglacier: yellow")
EQUIPPED[16] = "|Hitem:49623:3370:0:0:0:0:0:0|h[x]|h"; upd(); check(isRed(B("dk_forge")), "Razorice on Unholy: red")
check(M.DkRuneforgeStatus("dkfrost") == true, "Razorice for Frost: ok")
EQUIPPED[16] = nil
-- state: glyph, lust, proc, presence
check(not dkState().glyphDisease, "no Glyph of Disease")
GLYPHS[2] = 63334; FireEvent("PLAYER_TALENT_UPDATE"); check(dkState().glyphDisease, "Glyph of Disease found")
AURAS.player = { { S(2825), 0, GetTime() + 40, 2825 }, { S(71401), 0, GetTime() + 10, 71401 } }; FireEvent("UNIT_AURA", "player")
St = dkState(); check(St.lust and St.procUp and St.procName == S(71401), "state: Bloodlust and a Gargoyle proc")
PLAYER_FORM = 48266; check(dkState().presence == "blood", "state: Blood Presence"); PLAYER_FORM = nil
check(M.dkReco ~= nil, "Unholy rotation recommends something: " .. tostring(M.dkReco))
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "DK_UNHOLY OK"
'''

# Rune engine: cost/ETA math with Death runes, the GetSpellCooldown rune quirk, real cooldowns,
# runic power, look-ahead, button visuals.
RUNES = r'''
dkBase(); INCOMBAT = false
local IT, PS, DS, HS, DND, GF, DC, RS = 49909, 49921, 49924, 55262, 49938, 63560, 49895, 56815
local St = dkState()
check(St.runes.ready.B == 2 and St.runes.ready.U == 2 and St.runes.ready.F == 2 and St.runes.ready.D == 0, "all runes ready")
check(M.DkAvail(St, IT) == 0 and M.DkAvail(St, DND) == 0, "IT and DnD castable now")
-- slots 3/4 Unholy, 5/6 Frost recharging
runes({ nil, nil, 4, 6, 3, 8 }); St = dkState()
check(St.runes.ready.U == 0 and St.runes.ready.F == 0 and St.runes.ready.B == 2, "Unholy and Frost down")
check(math.abs(M.DkAvail(St, IT) - 3) < 0.01, "IT: the sooner Frost rune (3 s): " .. tostring(M.DkAvail(St, IT)))
check(math.abs(M.DkAvail(St, DS) - 4) < 0.01, "DS: max of Frost 3 s and Unholy 4 s: " .. tostring(M.DkAvail(St, DS)))
check(math.abs(M.DkAvail(St, DND) - 4) < 0.01, "DnD: Blood ready, Unholy 4 s")
check(math.abs(M.DkRuneETA({ F = 2 }, St.runes) - 8) < 0.01, "two Frost runes: never one rune twice (8 s)")
-- Death runes pay any type; the best assignment wins, fewer Death runes on a tie
runes({ nil, 5, 4, 6, 3, 8 }, { 4 }); St = dkState()
check(St.runes.ready.D == 1 and St.runes.total.D == 1 and St.deathRunes == 1 and St.runes.total.B == 1, "slot 1 is a ready Death rune")
local eta, deaths = M.DkRuneETA(M.DK_RUNE_COST[IT], St.runes)
check(eta == 0 and deaths == 1, "IT now with the Death rune")
eta, deaths = M.DkRuneETA(M.DK_RUNE_COST[DS], St.runes)
check(math.abs(eta - 3) < 0.01 and deaths == 1, "DS: Frost 3 s + Death rune for Unholy (not Death for Frost + Unholy 4 s): " .. tostring(eta))
runes({}, { 4 }); St = dkState()
eta, deaths = M.DkRuneETA(M.DK_RUNE_COST[HS], St.runes)
check(eta == 0 and deaths == 0, "HS with Blood and Death ready: the Blood rune, the Death rune is kept")
-- right after login the type may be unknown: base type
runes({}, { [5] = false }); St = dkState(); check(St.runes[5].type == 3 and St.runes.total.F == 2, "unknown rune type: slot base type (Frost)")
-- RUNE_POWER_UPDATE invalidates the cache within the same time stamp
runes({}); St = dkState(); check(St.runes.ready.F == 2, "ready")
RUNE_CD = { [5] = 2, [6] = 2 }; check(M.DkRunes(GetTime()).ready.F == 2, "cached until the event")
FireEvent("RUNE_POWER_UPDATE", 5); check(M.DkRunes(GetTime()).ready.F == 0, "RUNE_POWER_UPDATE: rescan")
-- the client reports the rune recharge as the spell's cooldown: ignored for rune spells
runes({ [5] = 7 }); COOLDOWNS[S(IT)] = 7; COOLDOWN_DURATION[S(IT)] = 10; St = dkState()
check(M.DkAvail(St, IT) == 0, "GetSpellCooldown shows the rune recharge, a Frost rune is ready: IT now")
check(M.SpellCD(IT) > 5, "(the generic cooldown would wrongly say 7 s)")
COOLDOWNS, COOLDOWN_DURATION = {}, {}
-- real cooldowns stay: DnD 30 s
COOLDOWNS[S(DND)] = 20; COOLDOWN_DURATION[S(DND)] = 30; St = dkState()
check(math.abs(M.DkAvail(St, DND) - 20) < 0.01, "DnD on its real cooldown: 20 s")
COOLDOWNS[S(DND)] = 8; COOLDOWN_DURATION[S(DND)] = 10; St = dkState()
check(M.DkAvail(St, DND) == 0, "DnD with a 10 s 'cooldown' (rune recharge): ready")
COOLDOWNS, COOLDOWN_DURATION = {}, {}
-- Ghoul Frenzy: 10 s real cooldown, same length as a rune recharge: from the own cast
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(GF)); St = dkState()
check(M.DkAvail(St, GF) > 9, "Ghoul Frenzy just cast: 10 s cooldown from the cast")
SetNow(GetTime() + 10.1); St = dkState(); check(M.DkAvail(St, GF) == 0, "Ghoul Frenzy after 10 s: ready")
-- a plain rune spell has no just-cast guard: the second Icy Touch of the opener right away
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(IT)); runes({ [5] = 10 }); St = dkState()
check(M.DkAvail(St, IT) == 0, "IT just cast, the other Frost rune ready: IT again")
-- runic power and usability
runes({}); PLAYER_RP = 30; St = dkState(); check(M.DkAvail(St, DC) == nil, "Death Coil with 30 RP: not castable")
PLAYER_RP = 40; St = dkState(); check(M.DkAvail(St, DC) == 0, "Death Coil with 40 RP")
USABLE[S(RS)] = false; check(M.DkAvail(St, RS) == nil, "Rune Strike not usable (no dodge/parry)"); USABLE = {}
check(M.DkAvail(St, RS) == 0, "Rune Strike usable")
RANGE.target = 0; check(M.DkAvail(St, IT, "target") == nil, "out of range"); RANGE = {}
KNOWN[HS] = false; check(M.DkAvail(St, HS) == nil, "unknown spell"); KNOWN[HS] = nil
-- look-ahead
runes({ nil, nil, nil, nil, 0.2, 0.25 }); St = dkState(); check(M.DkReady(St, IT), "Frost rune in 0.2 s: ready within the look-ahead")
runes({ nil, nil, nil, nil, 0.5, 0.6 }); St = dkState(); check(not M.DkReady(St, IT) and M.DkReady(St, IT, nil, 0.6), "0.5 s: not yet (custom look-ahead 0.6: yes)")
-- button visuals: rune ETA and the GCD, not the client's rune "cooldown"
runes({ nil, nil, nil, nil, 0.2, 0.25 }); M.MarkRecommended("it"); check(st("it") == "prep", "IT 0.2 s away: blue")
runes({}); M.MarkRecommended("it"); check(st("it") == "glow", "IT ready: green")
COOLDOWNS[S(IT)] = 1.0; COOLDOWN_DURATION[S(IT)] = 1.5; M.MarkRecommended("it"); check(st("it") == "prep", "GCD running: blue")
COOLDOWNS, COOLDOWN_DURATION = {}, {}
runes({ [5] = 6, [6] = 6 }); COOLDOWNS[S(IT)] = 6; COOLDOWN_DURATION[S(IT)] = 10; M.MarkRecommended("ds")
check(st("ds") == "prep" and math.abs(M.DkButtonRemain(DS) - 6) < 0.01, "DS needs Frost (6 s): blue, 6 s")
COOLDOWNS, COOLDOWN_DURATION = {}, {}; runes({}); M.MarkRecommended(nil)
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "RUNES OK"
'''

# Blood tank on TankCore: Dark Command, Death Grip fallback, threat, settings prefix "dk",
# defensive moments mapped to IBF / AMS, side highlight.
DK_TANKCORE = r'''
upd(); check(M.activeRota == "blood", "Blood")
dkBase(); FireEvent("PLAYER_REGEN_DISABLED")
INSTANCE = { type = "raid", difficulty = 2, dynamic = 0 }
local DCMD, GRIP, GB = 56222, 49576, 72553
boss(36626, "Fauldarm", TANKY); upd(4)
DEBUFFS.targettarget = { { S(GB), 6, GetTime() + 90, GB } }
local k, n = dkReco()
check(k == "dcmd" and st("dcmd") == "urgent", "FESTER: 6 stacks on the other tank: Dark Command, red: " .. tostring(k) .. " " .. tostring(st("dcmd")))
check(n:find("Tanky", 1, true) and n:find(S(GB), 1, true), "note names the tank and the debuff: " .. tostring(n))
COOLDOWNS[S(DCMD)] = 6; k, n = dkReco()
check(k == "grip" and st("grip") == "urgent" and n:find(S(DCMD), 1, true), "Dark Command on cooldown: Death Grip: " .. tostring(k) .. " " .. tostring(n))
COOLDOWNS[S(GRIP)] = 30; k, n = dkReco()
check(k ~= "dcmd" and k ~= "grip" and n:find(S(GB), 1, true), "both on cooldown (6 s / 30 s): hint only: " .. tostring(k) .. " " .. tostring(n))
COOLDOWNS[S(DCMD)] = 1.8; COOLDOWN_DURATION[S(DCMD)] = 8; k = dkReco()
check(k == "dcmd" and st("dcmd") == "prep", "Dark Command in 1.8 s: shown blue: " .. tostring(k) .. " " .. tostring(st("dcmd")))
COOLDOWNS, COOLDOWN_DURATION = {}, {}
THREAT.target = { true, 3, 100, 100 }; k = dkReco(); check(k ~= "dcmd", "I tank the boss (threat): no taunt: " .. tostring(k)); THREAT = {}
MH.db.profile.dkT_fester = false; k = dkReco(); check(k ~= "dcmd", "rule off (dk prefix): no taunt")
check(MH.db.profile.palT_fester == true, "the Paladin's setting is separate")
MH.db.profile.dkT_fester = true
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(DCMD)); k = dkReco(); check(k ~= "dcmd" and k ~= "grip", "taunt just cast: wait for the boss to turn")
for p in pairs(M.lastCastAt) do M.lastCastAt[p] = nil end
DEBUFFS.targettarget = {}; k = dkReco(); check(k ~= "dcmd" and k ~= "grip", "no stacks: no taunt: " .. tostring(k))
endCombat()
-- defensive moments: Soul Reaper on me and Frost Breath -> Anti-Magic Shell, Saurfang Frenzy -> Icebound Fortitude
dkBase(); FireEvent("PLAYER_REGEN_DISABLED")
boss(36597, "Der Lichkönig", ME)
cl("SPELL_CAST_SUCCESS", "GUID-player", "Kahuchan", 69409)
k, n = dkReco(); check(k == "ams" and st("ams") == "urgent" and n:find(S(69409), 1, true), "Soul Reaper on me: AMS: " .. tostring(k) .. " " .. tostring(n))
PLAYER_RP = 10; k = dkReco(); check(k ~= "ams", "AMS needs 20 runic power: " .. tostring(k)); PLAYER_RP = 50
AURAS.player = { { S(48707), 0, GetTime() + 5, 48707 } }; k = dkReco(); check(k ~= "ams", "AMS already up: " .. tostring(k)); AURAS.player = {}
endCombat()
dkBase(); FireEvent("PLAYER_REGEN_DISABLED")
boss(36853, "Sindragosa", ME); THREAT.target = { true, 3, 100, 100 }
cl("SPELL_CAST_START", nil, nil, 69649); k = dkReco(); check(k == "ams", "Frost Breath while I tank Sindragosa: AMS: " .. tostring(k))
THREAT = {}; k = dkReco(); check(k ~= "ams", "Frost Breath, not tanking: nothing: " .. tostring(k))
endCombat()
dkBase(); FireEvent("PLAYER_REGEN_DISABLED")
boss(37813, "Todesbringer Saurfang", ME); THREAT.target = { true, 3, 100, 100 }
cl("SPELL_AURA_APPLIED", TARGETGUID, "Saurfang", 72737); k = dkReco(); check(k == "ibf" and st("ibf") == "urgent", "Saurfang Frenzy while I tank him: IBF: " .. tostring(k))
COOLDOWNS[S(48792)] = 60; k = dkReco(); check(k ~= "ibf", "IBF on cooldown: " .. tostring(k)); COOLDOWNS = {}
MH.db.profile.dkD_frenzy = false; k = dkReco(); check(k ~= "ibf", "moment switched off"); MH.db.profile.dkD_frenzy = true
check(M.palTank.state ~= M.dkTank.state and M.palProt.moments.frenzy == nil, "the Paladin's tank instance tracks nothing for the DK")
endCombat()
-- side highlight next to the main recommendation (Rune Strike)
dkBase(); INCOMBAT = false
local orig = M.DkBloodReco
M.DkBloodReco = function(St) return "it", false, "Test", nil, { { "rs", "glow" } } end
k, n = dkReco(); check(k == "it" and st("it") == "glow" and st("rs") == "glow" and n == "Test", "main + side highlight: " .. tostring(st("rs")))
M.DkBloodReco = function(St) return "ds", true, "Test", nil, nil end
k = dkReco(); check(k == "ds" and st("ds") == "urgent" and st("rs") == "normal", "side highlight gone")
M.DkBloodReco = orig; upd()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "DK_TANKCORE OK"
'''

# Blood rotation (Classes\DeathKnightBlood.lua): helpers for the opener, rotation and defensive scenarios.
BLOODCOMMON = r'''
IT, PS, BT, ERW, DS, HS, BS, HOW, RS, DCMD, GRIP, PEST, BB, DND, DC = 49909, 49921, 45529, 47568, 49924, 55262, 49930, 57623, 56815, 56222, 49576, 50842, 49941, 49938, 49895
IBF, VB, RT, AMS, MOB, PACT = 48792, 55233, 48982, 48707, 49005, 48743
function cast(id) FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(id)) end
function pull() INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED") end
function dis(ff, bp)
  local t = {}
  if ff then t[#t + 1] = { S(55095), 0, GetTime() + ff, 55095 } end
  if bp then t[#t + 1] = { S(55078), 0, GetTime() + bp, 55078 } end
  DEBUFFS.target = t
end
function side(k) for _, e in ipairs(M.dkSide or {}) do if e[1] == k then return e[2] end end end
-- out of combat, Horn of Winter up, Rune Strike not usable (no dodge/parry), opener armed
function bloodBase(opener)
  dkBase(); INCOMBAT = false
  USABLE[S(RS)] = false
  AURAS.player = { { S(HOW), 0, GetTime() + 300, HOW } }
  MH.db.profile.dkOpener = opener ~= false
  MH.db.profile.dkAoe = false
  GLYPHS, TALENTS = {}, {}; FireEvent("PLAYER_TALENT_UPDATE")
  for i = #M.dkRecentCasts, 1, -1 do M.dkRecentCasts[i] = nil end
  FireEvent("PLAYER_REGEN_ENABLED"); upd()
end
-- in combat for the rotation and defensive tests: opener off, diseases up, all runes ready
function fight()
  bloodBase(false); dis(15, 15); pull(); upd()
end
'''

# Aggro opener: full sequence, without Empower Rune Weapon / Blood Tap, pull abort, a stray GCD,
# no start mid-fight or at a target below full health, pulls by Death Grip or Death Strike.
BLOOD_OPENER = r'''
upd(); check(M.activeRota == "blood", "Blood")
local O = M.dkOpener
-- full opener: Blood Tap and Empower Rune Weapon ready at the pull
bloodBase()
local k, n = dkReco(); check(k == "it" and n:find("1/9", 1, true), "pre-pull: opener step 1/9 Icy Touch: " .. tostring(k) .. " " .. tostring(n))
cast(IT); runes({ [5] = 10 }); pull()
check(O.state == "run", "the pull cast starts the opener")
k, n = dkReco(); check(k == "it" and n:find("2/9", 1, true), "step 2: Icy Touch: " .. tostring(k) .. " " .. tostring(n))
cast(IT); runes({ [5] = 10, [6] = 10 }); dis(15, nil)
k, n = dkReco(); check(k == "ps" and n:find("3/9", 1, true), "step 3: Plague Strike: " .. tostring(k) .. " " .. tostring(n))
cast(DCMD); k = dkReco(); check(k == "ps", "a taunt in between changes nothing: " .. tostring(k))
cast(PS); runes({ [3] = 10, [5] = 10, [6] = 10 }); dis(15, 15)
k, n = dkReco(); check(k == "bt" and n:find("4/9", 1, true), "step 4: Blood Tap: " .. tostring(k) .. " " .. tostring(n))
cast(BT); COOLDOWNS[S(BT)] = 60; runes({ [3] = 10, [5] = 10, [6] = 10 }, { 4 })
k, n = dkReco(); check(k == "it" and n:find("5/9", 1, true), "step 5: Icy Touch on the Death rune: " .. tostring(k) .. " " .. tostring(n))
cast(IT); runes({ [1] = 10, [3] = 10, [5] = 10, [6] = 10 }, { 4 })
k, n = dkReco(); check(k == "erw" and n:find("6/9", 1, true), "step 6: Empower Rune Weapon: " .. tostring(k) .. " " .. tostring(n))
cast(ERW); COOLDOWNS[S(ERW)] = 300; runes({}, { 4 })
k, n = dkReco(); check(k == "it" and n:find("7/9", 1, true), "step 7: Icy Touch: " .. tostring(k) .. " " .. tostring(n))
cast(IT); runes({ [5] = 10 }, { 4 })
k, n = dkReco(); check(k == "it" and n:find("8/9", 1, true), "step 8: Icy Touch: " .. tostring(k) .. " " .. tostring(n))
cast(IT); runes({ [5] = 10, [6] = 10 }, { 4 })
k, n = dkReco(); check(k == "it" and n:find("9/9", 1, true), "step 9: Icy Touch on the Death rune: " .. tostring(k) .. " " .. tostring(n))
cast(IT); runes({ [1] = 10, [5] = 10, [6] = 10 }, { 4 })
k, n = dkReco(); check(O.state == "done" and k == "hs" and not n:find("Opener", 1, true), "opener done: rotation (Heart Strike with the Blood rune): " .. tostring(k) .. " " .. tostring(n))
-- not restarting in the same fight
cast(DS); runes({ [1] = 10, [3] = 10, [5] = 10, [6] = 10 }, { 4 }); COOLDOWNS = {}
SetNow(GetTime() + 30); cast(IT); k, n = dkReco()
check(O.state == "done" and not tostring(n):find("Opener", 1, true), "mid-fight Icy Touch with Blood Tap and ERW ready again: no new opener: " .. tostring(n))
MH.db.profile.dkOpener = false; upd(); MH.db.profile.dkOpener = true; k, n = dkReco()
check(O.state == "done" and not tostring(n):find("Opener", 1, true), "option toggled mid-fight: no opener")
endCombat(); check(O.state == nil, "out of combat: armed again")

-- without Empower Rune Weapon: Icy Touch x2, Plague Strike, Blood Tap, Icy Touch
bloodBase(); COOLDOWNS[S(ERW)] = 200
k, n = dkReco(); check(k == "it" and n:find("1/5", 1, true), "ERW on cooldown: 5 steps: " .. tostring(n))
pull(); k, n = dkReco(); check(O.state == "run" and not O.full and k == "it" and n:find("1/5", 1, true), "combat start with a target starts it: " .. tostring(n))
cast(IT); runes({ [5] = 10 }); cast(IT); runes({ [5] = 10, [6] = 10 }); cast(PS); runes({ [3] = 10, [5] = 10, [6] = 10 })
k, n = dkReco(); check(k == "bt" and n:find("4/5", 1, true), "Blood Tap: " .. tostring(n))
cast(BT); COOLDOWNS[S(BT)] = 60; runes({ [3] = 10, [5] = 10, [6] = 10 }, { 4 })
k, n = dkReco(); check(k == "it" and n:find("5/5", 1, true), "Icy Touch on the Death rune: " .. tostring(n))
cast(IT); runes({ [1] = 10, [3] = 10, [5] = 10, [6] = 10 }, { 4 }); k = dkReco()
check(O.state == "done", "done after 5 steps")
endCombat()

-- without Blood Tap: Icy Touch x2, Plague Strike, ERW, Icy Touch x2
bloodBase(); COOLDOWNS[S(BT)] = 40
k, n = dkReco(); check(k == "it" and n:find("1/6", 1, true), "Blood Tap on cooldown: 6 steps: " .. tostring(n))
endCombat()

-- pull aborted: the pull cast without combat
bloodBase(); cast(IT); check(O.state == "run", "pull cast")
upd(); check(O.state == "run", "waits for the combat flag a moment")
SetNow(GetTime() + 4); upd(); check(O.state == nil, "no combat after the pull cast: armed again")
-- pull aborted in combat (evade / reset): out of combat ends it
pull(); cast(IT); upd(); check(O.state == "run", "opener runs")
endCombat(); check(O.state == nil, "combat over: opener gone, armed again")

-- one stray GCD: continue with what is possible; the second ends it
bloodBase(); pull(); cast(IT); runes({ [5] = 10 })
cast(DS); runes({ [3] = 10, [5] = 10, [6] = 10 }) -- Death Strike took the other Frost rune
upd(3); k, n = dkReco()
check(O.state == "run" and O.stray == 1 and k == "ps", "after one stray Death Strike: the 2nd Icy Touch (no Frost rune) skipped, Plague Strike: " .. tostring(k) .. " " .. tostring(n))
cast(HS); upd(); check(O.state == "done", "a second stray GCD ends the opener")
endCombat()

-- no opener on a target below full health (mid-fight, after a battle res) or when combat started long ago
bloodBase(); TARGET_HP = 60; k, n = dkReco(); check(not tostring(n):find("Opener", 1, true), "target at 60 %: no opener offered")
cast(IT); check(O.state == nil, "no start on a hurt target"); pull(); upd(); check(O.state == "done", "no opener in this fight")
TARGET_HP = 100; endCombat()
bloodBase(); pull(); M.dkCombat.start = GetTime() - 10; upd(); check(O.state == "done", "combat running for 10 s: no opener")
endCombat()
bloodBase(); pull(); M.dkCombat.start = nil; upd(); check(O.state == "done", "combat start unknown (reload in combat): no opener")
endCombat()
-- in combat without a target first: stays armed for the first seconds
bloodBase(); NOTARGET = true; pull(); upd(); check(O.state == nil, "no target yet: still armed")
NOTARGET = nil; k, n = dkReco(); check(O.state == "run" and k == "it", "target taken in the first seconds: opener")
endCombat()

-- pulls: Death Grip first is fine, Death Strike first means no opener
bloodBase(); cast(GRIP); pull(); k, n = dkReco()
check(O.state == "run" and k == "it" and n:find("1/9", 1, true), "Death Grip pull: opener: " .. tostring(n))
endCombat()
bloodBase(); cast(DS); pull(); k = dkReco(); check(O.state == "done", "Death Strike pull: no opener")
endCombat()
-- option off: no opener at all
bloodBase(false); k, n = dkReco(); check(k == "it" and not tostring(n):find("Opener", 1, true), "option off: plain rotation (Frost Fever missing): " .. tostring(n))
pull(); cast(IT); upd(); check(O.state == nil, "option off: never runs")
endCombat()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "BLOOD_OPENER OK"
'''

# Single-target priority, Death runes, Glyph of Disease, Rune Strike side glow, Death Coil at 80,
# Horn, Blood Tap, ERW, Blade Barrier, AoE.
BLOOD_ROTA = r'''
upd()
fight()
local k, n
dis(nil, 15); k, n = dkReco(); check(k == "it" and n:find(S(55095), 1, true), "Frost Fever missing: Icy Touch: " .. tostring(k) .. " " .. tostring(n))
dis(15, nil); k = dkReco(); check(k == "ps", "Blood Plague missing: Plague Strike: " .. tostring(k))
dis(15, 15); k = dkReco(); check(k == "ds" and st("ds") == "glow", "Frost + Unholy pair: Death Strike: " .. tostring(k))
runes({ nil, nil, 5, 5, 5, 5 }); k = dkReco(); check(k == "hs", "Blood rune: Heart Strike: " .. tostring(k))
KNOWN[HS] = false; k, n = dkReco(); check(k == "hs" and n:find(S(BS), 1, true), "no Heart Strike: Blood Strike on the hs button: " .. tostring(n)); KNOWN[HS] = nil
runes({ nil, nil, 5, 5, 5, 5 }, { 4 }); k, n = dkReco(); check(k == "it", "Death rune ready (Blood one too): Icy Touch first: " .. tostring(k) .. " " .. tostring(n))
-- hurt: Death Strike with Death runes, red
PLAYER_HP = 60; COOLDOWNS[S(VB)] = 50; COOLDOWNS[S(IBF)] = 100; COOLDOWNS[S(RT)] = 20
runes({ nil, nil, 5, 5, 5, 5 }, { 4, 4 }); k = dkReco(); check(k == "ds" and st("ds") == "urgent", "health 60 %: Death Strike with two Death runes, red: " .. tostring(k))
PLAYER_HP = nil; COOLDOWNS = {}
-- lone runes
COOLDOWNS[S(BT)] = 30
runes({ 5, 5, 5, 5 }); k = dkReco(); check(k == "it", "lone Frost: Icy Touch: " .. tostring(k))
runes({ 5, 5, 1, 1 }); k, n = dkReco(); check(k == "ds" and st("ds") == "prep" and n:find(S(DS), 1, true), "Frost ready, Unholy in 1 s: kept for Death Strike (blue): " .. tostring(k) .. " " .. tostring(n))
runes({ 5, 5, nil, nil, 5, 5 }); dis(15, 3); k = dkReco(); check(k == "ps", "lone Unholy, Blood Plague 3 s: Plague Strike: " .. tostring(k))
dis(15, 12); k = dkReco(); check(k ~= "ps", "lone Unholy, Blood Plague 12 s: kept: " .. tostring(k))
COOLDOWNS = {}
-- Glyph of Disease
runes({}); dis(2.5, 2.8); k = dkReco(); check(k == "ds", "no glyph, diseases 2.5 s: no refresh yet: " .. tostring(k))
dis(0.8, 10); k = dkReco(); check(k == "it", "no glyph, Frost Fever 0.8 s: Icy Touch: " .. tostring(k))
GLYPHS[2] = 63334; FireEvent("PLAYER_TALENT_UPDATE")
dis(2.5, 2.8); k, n = dkReco(); check(k == "pest" and n:find(S(PEST), 1, true), "glyph, both below 3 s: Pestilence: " .. tostring(k))
dis(2.5, 12); k = dkReco(); check(k == "pest", "glyph, one below 3 s: Pestilence refreshes both: " .. tostring(k))
dis(0.8, 10); k = dkReco(); check(k == "pest", "glyph, Frost Fever 0.8 s: Pestilence, not Icy Touch: " .. tostring(k))
runes({ 5, 5 }); k = dkReco(); check(k == "it", "glyph but no Blood/Death rune: Icy Touch: " .. tostring(k))
dis(10, 10); runes({ 5, 5, nil, nil, 5, 5 }); k = dkReco(); check(k ~= "ps", "glyph: lone Unholy never for Plague Strike: " .. tostring(k))
GLYPHS = {}; FireEvent("PLAYER_TALENT_UPDATE"); dis(15, 15)
-- Rune Strike side glow, kept 20 runic power for IBF / AMS
USABLE[S(RS)] = nil; PLAYER_RP = 30; runes({})
k = dkReco(); check(k == "ds" and side("rs") == "glow" and st("rs") == "glow", "Rune Strike usable: side glow next to Death Strike")
PLAYER_RP = 10; dkReco(); check(side("rs") == nil and st("rs") ~= "glow", "Rune Strike with 10 RP: no glow")
PLAYER_RP = 30; PLAYER_HP = 38; COOLDOWNS[S(VB)] = 50; COOLDOWNS[S(IBF)] = 100; COOLDOWNS[S(RT)] = 20
dkReco(); check(side("rs") == nil, "health near the IBF threshold: 20 RP kept, no Rune Strike at 30")
PLAYER_RP = 45; dkReco(); check(side("rs") == "glow", "... at 45 RP Rune Strike again")
PLAYER_HP = nil; COOLDOWNS = {}; PLAYER_RP = 30
M.dkTank.state.pungentAt = GetTime() + 5; dkReco(); check(side("rs") == nil, "Pungent Blight expected in 5 s: RP kept for AMS")
M.dkTank.state.pungentAt = nil; dkReco(); check(side("rs") == "glow", "no Pungent Blight expected: Rune Strike")
USABLE[S(RS)] = false
-- all runes down: Horn, Blood Tap, Death Coil, ERW
runes({ 10, 10, 10, 10, 10, 10 }); PLAYER_RP = 0
k = dkReco(); check(k == "how", "all runes down: Horn of Winter (runic power): " .. tostring(k))
COOLDOWNS[S(HOW)] = 15; k = dkReco(); check(k == "bt", "both Blood runes down: Blood Tap: " .. tostring(k))
COOLDOWNS[S(BT)] = 40; PLAYER_RP = 79; k = dkReco(); check(k == "erw", "79 RP: no Death Coil; all runes empty: ERW: " .. tostring(k))
PLAYER_RP = 80; k, n = dkReco(); check(k == "dc" and n:find("80", 1, true), "80 RP: Death Coil: " .. tostring(k) .. " " .. tostring(n))
USABLE[S(RS)] = nil; k = dkReco(); check(k == "dc" and side("rs") == "glow", "80 RP and Rune Strike: Death Coil + Rune Strike glow")
USABLE[S(RS)] = false; PLAYER_RP = 50
MH.db.profile.dkBloodErw = "off"; k = dkReco(); check(k == "ds" and st("ds") == "prep", "ERW option off: the next spell, blue: " .. tostring(k))
MH.db.profile.dkBloodErw = "empty"
runes({ 10, 10, 10, 10, 1, 10 }); k = dkReco(); check(k ~= "erw", "a Frost rune back in 1 s: no ERW: " .. tostring(k))
PLAYER_HP = 50; COOLDOWNS[S(VB)] = 50; COOLDOWNS[S(IBF)] = 100; COOLDOWNS[S(RT)] = 20
runes({ 1, 1, 6, 6, 6, 6 }); k = dkReco(); check(k == "erw" and st("erw") == "urgent", "hurt, Death Strike 6 s away: ERW (emergency): " .. tostring(k))
PLAYER_HP = nil; COOLDOWNS = {}
AURAS.player = {}; runes({}); k = dkReco(); check(k == "ds", "Horn missing but runes ready: runes first: " .. tostring(k))
runes({ 5, 5, 5, 5, 5, 5 }); COOLDOWNS[S(BT)] = 40; k = dkReco(); check(k == "how", "Horn missing: Horn of Winter: " .. tostring(k))
AURAS.player = { { S(HOW), 0, GetTime() + 300, HOW } }; COOLDOWNS = {}
-- Blade Barrier: one Blood slot recharging, the other ready: spend it (both on cooldown trigger the effect)
runes({ 5, nil, nil, 5, 5, 5 }, { [3] = 4 }); k = dkReco(); check(k == "it", "no Blade Barrier talent: Death rune first: " .. tostring(k))
TALENTS = { { tab = 1, id = 49182, rank = 5 } }; FireEvent("PLAYER_TALENT_UPDATE")
k, n = dkReco(); check(k == "hs" and n:find(S(49182), 1, true), "Blade Barrier: the last ready Blood rune first: " .. tostring(k) .. " " .. tostring(n))
runes({}); k = dkReco(); check(k == "ds", "both Blood runes ready: normal order (Death Strike): " .. tostring(k))
TALENTS = {}; FireEvent("PLAYER_TALENT_UPDATE")
-- AoE mode
Slash("aoe an"); runes({})
k, n = dkReco(); check(k == "dnd", "AoE: Death and Decay: " .. tostring(k))
COOLDOWNS[S(DND)] = 20; dis(nil, 15); k = dkReco(); check(k == "it", "AoE: Frost Fever missing: Icy Touch: " .. tostring(k))
dis(15, 15); k = dkReco(); check(k == "pest", "AoE: diseases up: Pestilence to spread: " .. tostring(k))
cast(PEST); k = dkReco(); check(k == "bb", "AoE: spread done: Blood Boil: " .. tostring(k))
cast(IT); k = dkReco(); check(k == "pest", "AoE: new Icy Touch after the spread: Pestilence again: " .. tostring(k))
cast(PEST); runes({ 5, 5 }); PLAYER_HP = 60; COOLDOWNS[S(VB)] = 50; COOLDOWNS[S(IBF)] = 100; COOLDOWNS[S(RT)] = 20
k = dkReco(); check(k == "ds" and st("ds") == "urgent", "AoE: no Blood rune, hurt: Death Strike: " .. tostring(k))
PLAYER_HP = nil; COOLDOWNS = { [S(DND)] = 20 }; runes({ 5, 5, 5, 5 }); k = dkReco(); check(k == "it", "AoE: only Frost: Icy Touch: " .. tostring(k))
Slash("aoe aus")
endCombat()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "BLOOD_ROTA OK"
'''

# Defensive slot: health thresholds, staggering, boss moments -> AMS / IBF / VB, no stacking,
# Rune Tap and Death Pact as side highlights, Mark of Blood button, taunt over the rotation.
BLOOD_DEF = r'''
upd()
fight()
local k, n
PLAYER_HP = 45; k, n = dkReco()
check(k == "ds" and side("rt") == "urgent" and st("rt") == "urgent" and n:find(S(RT), 1, true), "45 %: Rune Tap red next to Death Strike: " .. tostring(k) .. " " .. tostring(n))
PLAYER_HP = 38; k, n = dkReco(); check(k == "vb" and st("vb") == "urgent" and side("rt") == "urgent", "38 %: Vampiric Blood + Rune Tap: " .. tostring(k))
AURAS.player[#AURAS.player + 1] = { S(VB), 0, GetTime() + 8, VB }
PLAYER_HP = 25; k = dkReco(); check(k ~= "ibf" and k ~= "vb" and side("rt") == "urgent", "Vampiric Blood up, 25 %: no IBF on top, Rune Tap only: " .. tostring(k))
AURAS.player = { { S(HOW), 0, GetTime() + 300, HOW } }
k = dkReco(); check(k == "ibf" and st("ibf") == "urgent" and side("rt") == "urgent", "25 %, nothing up: Icebound Fortitude (Rune Tap next to it): " .. tostring(k))
AURAS.player[#AURAS.player + 1] = { S(IBF), 0, GetTime() + 10, IBF }
PLAYER_HP = 35; k = dkReco(); check(k ~= "vb" and k ~= "ibf", "IBF up, 35 %: Vampiric Blood waits (staggered): " .. tostring(k))
AURAS.player = { { S(HOW), 0, GetTime() + 300, HOW } }; COOLDOWNS[S(IBF)] = 100
k = dkReco(); check(k == "vb", "IBF over (on cooldown), 35 %: Vampiric Blood: " .. tostring(k))
COOLDOWNS[S(RT)] = 20; PLAYER_HP = 45; k = dkReco(); check(side("rt") == nil, "Rune Tap on cooldown: no side highlight")
COOLDOWNS = {}; PLAYER_RP = 10; PLAYER_HP = 25; k = dkReco(); check(k == "vb", "IBF needs 20 RP: Vampiric Blood instead: " .. tostring(k)); PLAYER_RP = 50
MH.db.profile.dkDefHp = false; k = dkReco(); check(k ~= "ibf" and k ~= "vb" and side("rt") == nil, "health thresholds off: nothing: " .. tostring(k))
MH.db.profile.dkDefHp = true; MH.db.profile.dkIbfPct = 20; k = dkReco(); check(k == "vb", "IBF threshold 20 %: at 25 % Vampiric Blood: " .. tostring(k))
MH.db.profile.dkIbfPct = 30; PLAYER_HP = nil
-- Death Pact (option, with a ghoul), off the GCD
MH.db.profile.dkUsePact, MH.db.profile.dkUseMoB = true, true; PET = true; PLAYER_HP = 25; COOLDOWNS[S(IBF)] = 100; COOLDOWNS[S(VB)] = 50
k = dkReco(); check(not shown("mob") and not shown("pact") and side("pact") == nil and k ~= "mob", "options switched on in combat: buttons and recommendations wait: " .. tostring(k))
endCombat(); check(shown("mob") and shown("pact"), "after combat: Mark of Blood and Death Pact on the bar")
fight(); PET = true; PLAYER_HP = 25; COOLDOWNS[S(IBF)] = 100; COOLDOWNS[S(VB)] = 50
k = dkReco(); check(side("pact") == "urgent" and side("rt") == "urgent", "Death Pact option, 25 %, ghoul out: red side highlight with Rune Tap")
PET = false; k = dkReco(); check(side("pact") == nil, "no ghoul: no Death Pact")
PLAYER_HP = 38
k = dkReco(); check(k == "mob", "38 %, Vampiric Blood on cooldown: Mark of Blood: " .. tostring(k))
DEBUFFS.target[#DEBUFFS.target + 1] = { S(MOB), 0, GetTime() + 15, MOB }; k = dkReco(); check(k ~= "mob", "Mark of Blood already on the target: " .. tostring(k))
MH.db.profile.dkUseMoB, MH.db.profile.dkUsePact = false, false; PLAYER_HP = nil; COOLDOWNS = {}
endCombat(); check(not shown("mob") and not shown("pact"), "options off: buttons gone after combat")
for _, key in ipairs(BLOOD_SET) do check(shown(key), "Blood set intact: " .. key) end
-- boss moments: magic -> AMS (else IBF), physical -> IBF (else VB); nothing when covered
fight(); boss(36626, "Fauldarm", ME)
cl("SPELL_CAST_START", nil, nil, 69195); k, n = dkReco()
check(k == "ams" and st("ams") == "urgent" and n:find(S(69195), 1, true), "Pungent Blight (nature): Anti-Magic Shell: " .. tostring(k) .. " " .. tostring(n))
COOLDOWNS[S(AMS)] = 30; k = dkReco(); check(k == "ibf", "AMS on cooldown: Icebound Fortitude: " .. tostring(k)); COOLDOWNS = {}
AURAS.player[#AURAS.player + 1] = { S(AMS), 0, GetTime() + 4, AMS }; k = dkReco(); check(k ~= "ams" and k ~= "ibf", "AMS already up: nothing on top: " .. tostring(k))
AURAS.player = { { S(HOW), 0, GetTime() + 300, HOW }, { S(IBF), 0, GetTime() + 9, IBF } }; k = dkReco(); check(k ~= "ams" and k ~= "ibf", "IBF up: covered: " .. tostring(k))
AURAS.player = { { S(HOW), 0, GetTime() + 300, HOW } }
endCombat()
fight(); boss(37813, "Todesbringer Saurfang", ME); THREAT.target = { true, 3, 100, 100 }
cl("SPELL_AURA_APPLIED", TARGETGUID, "Saurfang", 72737); k = dkReco(); check(k == "ibf", "Saurfang Frenzy (physical): IBF: " .. tostring(k))
COOLDOWNS[S(IBF)] = 100; k = dkReco(); check(k == "vb", "IBF on cooldown: Vampiric Blood: " .. tostring(k)); COOLDOWNS = {}
AURAS.player[#AURAS.player + 1] = { S(AMS), 0, GetTime() + 4, AMS }; k = dkReco(); check(k == "ibf", "AMS doesn't cover a physical hit: IBF: " .. tostring(k))
AURAS.player = { { S(HOW), 0, GetTime() + 300, HOW }, { S(VB), 0, GetTime() + 8, VB } }; k = dkReco(); check(k ~= "ibf" and k ~= "vb", "Vampiric Blood up: covered: " .. tostring(k))
AURAS.player = { { S(HOW), 0, GetTime() + 300, HOW } }
endCombat()
fight(); boss(36597, "Der Lichkönig", ME)
cl("SPELL_CAST_SUCCESS", "GUID-player", "Kahuchan", 69409); k = dkReco(); check(k == "ams", "Soul Reaper (shadow) on me: AMS: " .. tostring(k))
PLAYER_RP = 10; USABLE[S(RS)] = nil; k = dkReco(); check(k ~= "ams" and k ~= "ibf" and side("rs") == nil, "10 RP: neither AMS nor IBF, no Rune Strike: " .. tostring(k))
PLAYER_RP = 30; k = dkReco(); check(k == "ams", "30 RP: AMS: " .. tostring(k)); USABLE[S(RS)] = false; PLAYER_RP = 50
endCombat()
fight(); boss(36853, "Sindragosa", ME); THREAT.target = { true, 3, 100, 100 }
cl("SPELL_CAST_START", nil, nil, 69649); k = dkReco(); check(k == "ams", "Frost Breath while tanking: AMS: " .. tostring(k))
DEBUFFS.player = { { S(70127), 6, GetTime() + 8, 70127 } }; SetNow(GetTime() + 4); k = dkReco()
check(k == "ibf", "Mystic Buffet 6 stacks: IBF first: " .. tostring(k))
endCombat()
fight(); boss(34796, "Gormok der Pfähler", ME)
cl("SPELL_CAST_START", nil, nil, 66330); k = dkReco(); check(k ~= "ibf" and k ~= "vb", "Gormok Stomp: off by default: " .. tostring(k))
MH.db.profile.dkD_stomp = true; k = dkReco(); check(k == "ibf", "Stomp on: IBF: " .. tostring(k)); MH.db.profile.dkD_stomp = false
endCombat()
-- Festergut: Pungent Blight predicted after the 3rd inhale keeps runic power
fight(); boss(36626, "Fauldarm", ME); USABLE[S(RS)] = nil; PLAYER_RP = 30
k = dkReco(); check(side("rs") == "glow", "Rune Strike glows before")
cl("SPELL_AURA_APPLIED_DOSE", TARGETGUID, "Fauldarm", 69166, 3); SetNow(GetTime() + 27); k = dkReco()
check(side("rs") == nil and k ~= "ams", "Pungent Blight expected in ~6 s: 20 RP kept, no defensive yet: " .. tostring(k))
SetNow(GetTime() + 5); k = dkReco(); check(k == "ams", "Pungent Blight about to come (prediction): AMS: " .. tostring(k))
USABLE[S(RS)] = false
endCombat()
-- taunt (Dark Command, Death Grip fallback, no runes) over the opener and the rotation
bloodBase(); pull(); INSTANCE = { type = "raid", difficulty = 2, dynamic = 0 }
boss(36626, "Fauldarm", TANKY); upd(4)
DEBUFFS.targettarget = { { S(72553), 6, GetTime() + 90, 72553 } }
runes({ 10, 10, 10, 10, 10, 10 }); k, n = dkReco()
check(k == "dcmd" and st("dcmd") == "urgent" and n:find("Opener", 1, true), "taunt with all runes down, over the opener (its note kept): " .. tostring(k) .. " " .. tostring(n))
COOLDOWNS[S(DCMD)] = 6; k = dkReco(); check(k == "grip", "Dark Command on cooldown: Death Grip: " .. tostring(k))
local before = #M.dkOpener.steps; cast(GRIP); check(#M.dkOpener.steps == before and M.dkOpener.state == "run", "a taunt cast doesn't move the opener")
INSTANCE = nil; COOLDOWNS = {}; DEBUFFS.targettarget = nil
endCombat()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "BLOOD_DEF OK"
'''

# Unholy rotation: helpers for UNHOLY_ROTA / GARGOYLE / UNHOLY_AOE (own Lua state, Unholy talents).
UHCOMMON = r'''
IT, PS, PEST, BS, SS, DC, HOW, ERW, BT, GARG, GF, BONE, RAISE, ARMY, DND, BB, UPRES, BPRES = 49909, 49921, 50842, 49930, 55271, 49895, 57623, 47568, 45529, 49206, 63560, 49222, 46584, 42650, 49938, 49941, 48265, 48266
POTION = 40211
DE = GetLocale() == "deDE"
function aura(id, left, count) return { S(id), count or 0, GetTime() + (left or 60), id } end
-- my diseases on the target: seconds left (nil = missing)
function dis(ff, bp)
  DEBUFFS.target = {}
  if ff then table.insert(DEBUFFS.target, aura(55095, ff)) end
  if bp then table.insert(DEBUFFS.target, aura(55078, bp)) end
end
-- player buffs: Bone Shield, Horn of Winter, Desolation (rank 5)
function buffs() AURAS.player = { aura(BONE, 200, 3), aura(HOW, 100), aura(66803, 15) } end
function setTalents(reaping, deso)
  TALENTS = {}
  if deso then table.insert(TALENTS, { tab = 3, id = 66799, rank = deso }) end
  if reaping then table.insert(TALENTS, { tab = 3, id = 49208, rank = reaping }) end
  FireEvent("PLAYER_TALENT_UPDATE")
end
function cdOf(id, left, dur) COOLDOWNS[S(id)] = left; COOLDOWN_DURATION[S(id)] = dur or left end
-- standard fight: in combat, Blood Presence, ghoul with Ghoul Frenzy, buffs, both diseases (15 s),
-- Desolation talented, no Reaping, all runes ready, RP 50, Gargoyle (100 s) and ERW (200 s) on cooldown
function uhBase()
  dkBase()
  PLAYER_FORM, PET, PET_DEAD, TARGET_LEVEL, GLYPHS, BAGS, ITEM_COOLDOWNS = 48266, true, nil, nil, {}, { [0] = {} }, {}
  AURAS.pet = { aura(GF, 25) }
  setTalents(nil, 5)
  buffs(); dis(15, 15)
  cdOf(GARG, 100, 180); cdOf(ERW, 200, 300)
  MH.db.profile.dkGargMode, MH.db.profile.dkUnholyWait = "buffs", 0.4
  FireEvent("PLAYER_REGEN_DISABLED")
end
function noRunes() runes({ 8, 8, 8, 8, 8, 8 }) end
function rk() local k, n = dkReco(); return k, n or "" end
function has(n, s) return s ~= nil and n:find(s, 1, true) ~= nil end
'''

# Unholy single-target priority (SimC 46a72f29): diseases, Glyph of Disease, Desolation, Reaping
# variant, Scourge Strike / Blood Strike / Death Coil / Horn of Winter, Ghoul Frenzy, ERW rule,
# wait tolerance, range, pre-pull.
UNHOLY_ROTA = r'''
upd(); check(M.activeRota == "unholy", "Unholy")
check(shown("pot") and not shown("upres") and not shown("bpres"), "potion button in the bar, presence buttons only with the option")
check(macro("pot"):find("/use item:40211", 1, true), "potion button uses the Potion of Speed: " .. macro("pot"))
uhBase()
local k, n
-- diseases
dis(nil, nil); k, n = rk(); check(k == "it" and has(n, S(55095)), "Frost Fever missing: Icy Touch: " .. tostring(k) .. " " .. n)
dis(15, nil); k, n = rk(); check(k == "ps" and has(n, S(55078)), "Blood Plague missing: Plague Strike: " .. tostring(k))
dis(1.5, 15); k = rk(); check(k == "it", "Frost Fever 1.5 s: Icy Touch: " .. tostring(k))
dis(15, 1.8); k = rk(); check(k == "ps", "Blood Plague 1.8 s: Plague Strike: " .. tostring(k))
dis(3, 3); k = rk(); check(k ~= "it" and k ~= "ps" and k ~= "pest", "diseases 3 s, no glyph: no refresh yet: " .. tostring(k))
-- Glyph of Disease: Pestilence when a disease has <= 5 s (both up)
GLYPHS[2] = 63334; FireEvent("PLAYER_TALENT_UPDATE")
dis(4.5, 12); k, n = rk(); check(k == "pest" and has(n, S(PEST)), "Glyph of Disease, Frost Fever 4.5 s: Pestilence: " .. tostring(k))
dis(1.5, 12); k = rk(); check(k == "pest", "Glyph: Pestilence also before Icy Touch while both are up: " .. tostring(k))
dis(nil, 12); k = rk(); check(k == "it", "Glyph, Frost Fever gone: Icy Touch (Pestilence can't bring it back): " .. tostring(k))
dis(12, 12); k = rk(); check(k ~= "pest", "Glyph, both 12 s: no Pestilence: " .. tostring(k))
GLYPHS = {}; FireEvent("PLAYER_TALENT_UPDATE"); dis(15, 15)
-- Desolation, Scourge Strike, Blood Strike, Death Coil, Horn of Winter
AURAS.player = { aura(BONE, 200, 3), aura(HOW, 100) }; k, n = rk()
check(k == "bs" and has(n, S(66803)), "Desolation missing: Blood Strike: " .. tostring(k) .. " " .. n)
buffs(); k = rk(); check(k == "ss", "Desolation up: Scourge Strike: " .. tostring(k))
runes({ nil, nil, 8, 8, 8, 8 }); k = rk(); check(k == "bs", "no Frost/Unholy rune: Blood Strike: " .. tostring(k))
setTalents(nil, nil); AURAS.player = { aura(BONE, 200, 3), aura(HOW, 100) }; runes({}); k = rk()
check(k == "ss", "Desolation not talented: no Blood Strike for it, Scourge Strike: " .. tostring(k)); setTalents(nil, 5); buffs()
noRunes(); PLAYER_RP = 50; k = rk(); check(k == "dc", "runes down, 50 RP: Death Coil: " .. tostring(k))
PLAYER_RP = 30; k = rk(); check(k == "how", "runes down, 30 RP: Horn of Winter as filler: " .. tostring(k))
cdOf(HOW, 15, 20); k, n = rk(); check(k == nil and has(n, DE and "Warten auf Runen" or "Waiting for runes"), "nothing castable: wait note: " .. tostring(k) .. " " .. n)
COOLDOWNS[S(HOW)] = nil
AURAS.player = { aura(BONE, 200, 3), aura(66803, 15) }; PLAYER_RP = 50; k = rk(); check(k == "dc", "Horn missing but 50 RP: Death Coil first (SimC order): " .. tostring(k))
PLAYER_RP = 20; k, n = rk(); check(k == "how" and has(n, S(HOW)), "Horn missing, 20 RP: Horn of Winter: " .. tostring(k))
PLAYER_RP = 80; buffs(); runes({}); k = rk(); check(k == "ss", "runes ready: Scourge Strike before Death Coil: " .. tostring(k))
-- Reaping (talent): Blood Strike turns Blood runes into Death runes, Death runes go into Scourge Strike
setTalents(3, 5)
runes({}); k, n = rk(); check(k == "bs" and has(n, S(BS)), "Reaping, no Death rune: Blood Strike: " .. tostring(k) .. " " .. n)
runes({}, { 4, 4 }); k = rk(); check(k == "ss", "Reaping, two Death runes: Scourge Strike: " .. tostring(k))
runes({}, { 4 }); k = rk(); check(k == "bs", "Reaping, 1 Death + 1 Blood ready: Blood Strike: " .. tostring(k))
runes({ nil, 8 }, { 4 }); k = rk(); check(k == "ss", "Reaping, only the Death rune of the Blood slots: Scourge Strike: " .. tostring(k))
runes({ nil, 8, 8, 8, 8, 8 }); k = rk(); check(k == "bt", "Reaping, Frost 0, Unholy 0, Blood 1, no Death: Blood Tap: " .. tostring(k))
cdOf(BT, 40, 60); k = rk(); check(k == "bs", "Blood Tap on cooldown: Blood Strike: " .. tostring(k)); COOLDOWNS[S(BT)] = nil
AURAS.player = { aura(BONE, 200, 3), aura(HOW, 100) }; runes({}, { 4, 4 }); k = rk()
check(k == "ss", "Reaping: no extra Blood Strike for Desolation: " .. tostring(k))
setTalents(nil, 5); buffs(); runes({})
-- Ghoul Frenzy (talented, ghoul out): buff missing or <= 10 s
AURAS.pet = {}; k = rk(); check(k == "gfrenzy", "Ghoul Frenzy missing: Ghoul Frenzy: " .. tostring(k))
AURAS.pet = { aura(GF, 8) }; k = rk(); check(k == "gfrenzy", "Ghoul Frenzy 8 s: refresh: " .. tostring(k))
AURAS.pet = { aura(GF, 20) }; k = rk(); check(k == "ss", "Ghoul Frenzy 20 s: no: " .. tostring(k))
AURAS.pet = {}; KNOWN[GF] = false; k = rk(); check(k == "ss", "Ghoul Frenzy not talented: never: " .. tostring(k)); KNOWN[GF] = nil
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(GF)); k = rk(); check(k ~= "gfrenzy", "Ghoul Frenzy just cast (10 s cooldown): " .. tostring(k))
AURAS.pet = { aura(GF, 25) }
-- ghoul died in combat: Raise Dead, red
PET = false; k = rk(); check(k == "raise" and st("raise") == "urgent", "ghoul dead in combat: Raise Dead, red: " .. tostring(k)); PET = true
-- Empower Rune Weapon: all runes empty, only after the Gargoyle
noRunes(); PLAYER_RP = 30; cdOf(HOW, 15, 20); COOLDOWNS[S(ERW)] = nil
k, n = rk(); check(k == "erw" and has(n, S(ERW)), "all runes empty, Gargoyle used (100 s): ERW: " .. tostring(k))
runes({ 8, 8, 8, 8, 8, 0.2 }); k = rk(); check(k ~= "erw", "one rune ready within the look-ahead: no ERW: " .. tostring(k))
noRunes(); cdOf(GARG, 10, 180); k = rk(); check(k ~= "erw", "Gargoyle due in 10 s: no ERW before it: " .. tostring(k))
cdOf(GARG, 0); k = rk(); check(k ~= "erw", "Gargoyle ready (but 30 RP): no ERW: " .. tostring(k))
KNOWN[GARG] = false; k = rk(); check(k == "erw", "Gargoyle not known: ERW: " .. tostring(k)); KNOWN[GARG] = nil
cdOf(GARG, 100, 180); cdOf(ERW, 200, 300); k = rk(); check(k ~= "erw", "ERW on cooldown: " .. tostring(k))
COOLDOWNS[S(HOW)] = nil; PLAYER_RP = 50
-- wait tolerance: a higher rune spell about to come keeps the glow (blue)
runes({ nil, nil, 8, 0.3, 8, 0.3 }); k = rk(); check(k == "ss" and st("ss") == "prep", "SS runes in 0.3 s: SS stays, blue: " .. tostring(k) .. " " .. tostring(st("ss")))
runes({ nil, nil, 8, 0.8, 8, 0.8 }); k = rk(); check(k == "bs", "SS runes in 0.8 s: Blood Strike now: " .. tostring(k))
MH.db.profile.dkUnholyWait = 0; runes({ nil, nil, 8, 0.3, 8, 0.3 }); k = rk(); check(k == "bs", "tolerance 0: Blood Strike: " .. tostring(k))
MH.db.profile.dkUnholyWait = 0.4; runes({})
-- range: melee strikes out of range
RANGE.target = 0; PLAYER_RP = 20; cdOf(HOW, 15, 20); k, n = rk()
check(k == nil and has(n, DE and "Nicht in Nahkampfreichweite" or "Not in melee range"), "out of range: note: " .. tostring(k) .. " " .. n)
RANGE = {}; COOLDOWNS[S(HOW)] = nil; PLAYER_RP = 50
-- pre-pull
endCombat(); dkBase(); INCOMBAT = false; PET = true; buffs(); AURAS.pet = { aura(GF, 25) }; cdOf(GARG, 100, 180)
AURAS.player = { aura(HOW, 100) }; k, n = rk(); check(k == "bone" and has(n, S(BONE)), "pre-pull: Bone Shield: " .. tostring(k))
buffs(); PET = false; k = rk(); check(k == "raise" and st("raise") == "glow", "pre-pull: Raise Dead (not red): " .. tostring(k) .. " " .. tostring(st("raise")))
PET = true; dis(nil, nil); k = rk(); check(k == "it" and st("army") == "normal", "trash target: Icy Touch, no Army hint: " .. tostring(k))
TARGET_LEVEL = -1; k = rk(); check(k == "it" and st("army") == "glow", "boss target out of combat: Army of the Dead side hint: " .. tostring(st("army")))
NOTARGET = true; k = rk(); check(k == nil, "no target: nothing: " .. tostring(k)); NOTARGET = nil
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); k = rk(); check(st("army") ~= "glow", "in combat: no Army: " .. tostring(st("army")))
TARGET_LEVEL = nil; endCombat()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "UNHOLY_ROTA OK"
'''

# Summon Gargoyle: RP/disease/Desolation gate, procs at once, trinkets in the macro, Potion of Speed
# rules (pre-pot window, Bloodlust, TTD, hold), mode "lust", presence swap with fixed buttons.
GARGOYLE = r'''
upd()
local k, n
local function gargBase() uhBase(); cdOf(GARG, 0); noRunes(); PLAYER_RP = 70 end
gargBase()
k, n = rk(); check(k == "garg" and st("garg") == "urgent" and has(n, S(GARG)), "ready, 70 RP, diseases + Desolation: Gargoyle, red: " .. tostring(k) .. " " .. n)
PLAYER_RP = 50; k, n = rk()
check(k ~= "garg" and k ~= "dc", "50 RP: no Gargoyle, no Death Coil (RP kept): " .. tostring(k))
check(has(n, DE and "sparen" or "Saving runic power"), "pool note: " .. n)
PLAYER_RP = 70; runes({ 8, 8, nil, nil, 8, 8 }); dis(15, nil); k = rk(); check(k == "ps", "Blood Plague missing: Plague Strike first: " .. tostring(k))
noRunes(); k, n = rk()
check(k ~= "garg" and has(n, DE and "wartet auf Krankheiten" or "waits for diseases"), "disease missing: Gargoyle waits: " .. tostring(k) .. " " .. n)
dis(15, 15); AURAS.player = { aura(BONE, 200, 3), aura(HOW, 100) }; k, n = rk()
check(k ~= "garg" and has(n, DE and "Verwüstung" or "Desolation"), "Desolation missing: Gargoyle waits: " .. tostring(k) .. " " .. n)
-- proc buff: at once, without the gate, even before Scourge Strike
AURAS.player = { aura(BONE, 200, 3), aura(HOW, 100), aura(71492, 20) }; k, n = rk()
check(k == "garg" and has(n, S(71492)), "Deathbringer's Will haste proc: Gargoyle at once: " .. tostring(k) .. " " .. n)
runes({}); k = rk(); check(k == "garg", "proc: Gargoyle before Scourge Strike: " .. tostring(k))
AURAS.player = { aura(BONE, 200, 3), aura(HOW, 100), aura(66803, 15), aura(71560, 20) }; k = rk(); check(k == "garg", "heroic haste proc 71560: " .. tostring(k))
AURAS.player = { aura(BONE, 200, 3), aura(HOW, 100), aura(66803, 15), aura(71401, 20) }; k = rk(); check(k == "garg", "Icy Rage: " .. tostring(k))
check(#M.DK_UH_PROCS == #M.DK_GARG_PROCS + 3, "proc list: shared list + DBW haste (2) + Speed")
-- no proc: runes ready -> SS first (SimC order), the Gargoyle on the next free GCD
buffs(); k = rk(); check(k == "ss", "no proc, runes ready: Scourge Strike before Gargoyle: " .. tostring(k))
noRunes(); k = rk(); check(k == "garg", "runes down: Gargoyle: " .. tostring(k))
-- on-use trinket: in the Gargoyle macro, used with the summon
endCombat()
EQUIPPED[13] = "|Hitem:50353|h[x]|h"; ITEM_USE[50353] = "Use"; FireEvent("UNIT_INVENTORY_CHANGED", "player")
check(macro("garg") == "#showtooltip " .. S(GARG) .. "\n/use 13\n/cast " .. S(GARG), "trinket first, then the summon: " .. macro("garg"))
gargBase(); k = rk(); check(k == "garg", "with trinket: Gargoyle")
endCombat(); EQUIPPED[13], ITEM_USE = nil, {}; FireEvent("UNIT_INVENTORY_CHANGED", "player")
-- Potion of Speed: pre-pot window (first 20 s), Bloodlust, TTD < 60; before the Gargoyle
gargBase(); BAGS[0][1] = "|Hitem:" .. POTION .. "|h[x]|h"
k, n = rk(); check(k == "pot" and st("pot") == "urgent" and st("garg") == "prep", "first 20 s: potion first, Gargoyle blue: " .. tostring(k) .. " " .. tostring(st("garg")))
check(has(n, DE and "vor dem Gargoyle" or "before the Gargoyle"), "potion note: " .. n)
ITEM_COOLDOWNS[POTION] = 60; k = rk(); check(k == "garg", "potion used (cooldown): Gargoyle: " .. tostring(k)); ITEM_COOLDOWNS = {}
AURAS.player[#AURAS.player + 1] = aura(53908, 14); k = rk(); check(k == "garg", "Speed buff up: Gargoyle at once: " .. tostring(k)); buffs()
M.dkUh.potSince = nil; M.dkCombat.start = GetTime() - 30; k = rk(); check(k == "garg", "30 s into the fight, no lust, no TTD: Gargoyle without potion: " .. tostring(k))
AURAS.player[#AURAS.player + 1] = aura(2825, 30); k = rk(); check(k == "pot", "Bloodlust up: potion: " .. tostring(k)); buffs()
local ttd = M.TargetTTD; M.TargetTTD = function() return 45 end
M.dkUh.potSince = nil; k = rk(); check(k == "pot", "target dies in 45 s: potion: " .. tostring(k))
M.TargetTTD = function() return 90 end; k = rk(); check(k == "garg", "target lives 90 s: no potion: " .. tostring(k)); M.TargetTTD = ttd
BAGS[0] = {}; M.dkCombat.start = GetTime(); k = rk(); check(k == "garg", "no potion in the bags: Gargoyle: " .. tostring(k))
-- potion not pressed: the Gargoyle goes after 3 s
gargBase(); M.dkUh.potSince = nil; BAGS[0][1] = "|Hitem:" .. POTION .. "|h[x]|h"; k = rk(); check(k == "pot", "potion lit")
SetNow(GetTime() + 3.5); k = rk(); check(k == "garg", "potion ignored for 3 s: Gargoyle without it: " .. tostring(k))
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(GARG)); check(M.dkUh.potSince == nil and not M.dkUh.potSkip, "Gargoyle cast resets the potion window")
-- pre-pull: potion and Army hint on a boss
endCombat(); dkBase(); INCOMBAT = false; PET = true; buffs(); dis(nil, nil); TARGET_LEVEL = -1; cdOf(GARG, 0)
BAGS[0][1] = "|Hitem:" .. POTION .. "|h[x]|h"; k = rk()
check(k == "it" and st("pot") == "glow" and st("army") == "glow", "pre-pull on a boss: potion and Army hints: " .. tostring(st("pot")))
TARGET_LEVEL = nil; BAGS[0] = {}
-- mode "lust": after the first Gargoyle only in the first 60 s, with Bloodlust or a dying target
gargBase(); MH.db.profile.dkGargMode = "lust"
k = rk(); check(k == "garg", "lust mode, first Gargoyle: on cooldown: " .. tostring(k))
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(GARG)); M.lastCastAt[S(GARG)] = nil
M.dkCombat.start = GetTime() - 50; k = rk(); check(k == "garg", "lust mode, second within 60 s: " .. tostring(k))
M.dkCombat.start = GetTime() - 200; k, n = rk()
check(k ~= "garg" and has(n, DE and "Kampfrausch" or "Bloodlust"), "lust mode after 60 s: waits for Bloodlust: " .. tostring(k) .. " " .. n)
check(k ~= "erw", "waiting Gargoyle: still no ERW before it")
PLAYER_RP = 100; k = rk(); check(k == "dc", "waiting for Bloodlust: Death Coil not held back: " .. tostring(k)); PLAYER_RP = 70
AURAS.player[#AURAS.player + 1] = aura(32182, 30); k = rk(); check(k == "garg", "Heroism up: Gargoyle: " .. tostring(k)); buffs()
M.TargetTTD = function() return 25 end; k = rk(); check(k == "garg", "target dies in 25 s: Gargoyle: " .. tostring(k)); M.TargetTTD = ttd
MH.db.profile.dkGargMode = "buffs"; k = rk(); check(k == "garg", "buffs mode: no waiting: " .. tostring(k))
-- presence swap (option, default off): Unholy Presence -> Gargoyle -> Blood Presence, fixed buttons
endCombat()
local o = opts().args.dkUnholy.args.dkGargPresence
check(MH.db.profile.dkGargPresence == false, "presence swap off by default")
check(has(o.desc(), "WotLK"), "option marked as WotLK Classic source: " .. o.desc())
INCOMBAT = true; o.set(nil, true); check(MH.db.profile.dkGargPresence == false and not shown("upres"), "option refused in combat"); INCOMBAT = false
o.set(nil, true); check(shown("upres") and shown("bpres"), "option on: presence buttons in the bar")
check(macro("upres") == "#showtooltip " .. S(UPRES) .. "\n/cast " .. S(UPRES) and macro("bpres"):find("/cast " .. S(BPRES), 1, true), "presence buttons: fixed macros")
gargBase(); runes({ 8, 8, nil, nil, 8, 8 })
k, n = rk(); check(k == "upres" and st("upres") == "urgent" and st("garg") == "prep", "swap: Unholy Presence first, Gargoyle blue: " .. tostring(k) .. " " .. tostring(st("garg")))
PLAYER_FORM = 48265; k = rk(); check(k == "garg", "in Unholy Presence: Gargoyle: " .. tostring(k))
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(GARG)); cdOf(GARG, 179, 180)
runes({ 8, 8, nil, nil, 8, 8 }); k = rk(); check(k ~= "bpres" and st("bpres") == "prep", "after the summon, no Blood rune: Blood Presence blue hint: " .. tostring(k) .. " " .. tostring(st("bpres")))
runes({ nil, 8, 8, 8, 8, 8 }); k, n = rk(); check(k == "bpres" and has(n, S(BPRES)), "Blood rune ready: back to Blood Presence: " .. tostring(k))
PLAYER_FORM = 48266; k = rk(); check(k ~= "bpres" and k ~= "upres", "back in Blood Presence: rotation: " .. tostring(k))
-- no Unholy rune soon: no swap, Gargoyle directly; within 3 s: wait (rotation continues)
cdOf(GARG, 0); runes({ 8, 8, 2, 2, 8, 8 }); k = rk(); check(k ~= "garg" and st("upres") == "prep", "Unholy rune in 2 s: wait for the swap: " .. tostring(k))
runes({ 8, 8, 6, 6, 8, 8 }); k = rk(); check(k == "garg", "Unholy rune in 6 s: Gargoyle without the swap: " .. tostring(k))
endCombat(); o.set(nil, false); check(not shown("upres") and not shown("bpres"), "option off: presence buttons gone")
-- profile switch in combat: the set follows after combat
INCOMBAT = true; MH.db.profile.dkGargPresence = true; M.Dk.ApplyProfile(); check(not shown("upres") and M.dkUhSetPending, "set change in combat waits")
endCombat(); check(shown("upres") and shown("bpres") and not M.dkUhSetPending, "after combat: presence buttons in the bar")
o.set(nil, false)
gargBase(); runes({ 8, 8, nil, nil, 8, 8 }); k = rk(); check(k == "garg", "option off: Gargoyle directly: " .. tostring(k))
endCombat()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "GARGOYLE OK"
'''

# AoE mode: diseases, Pestilence to spread, Death and Decay, Desolation, Blood Boil, Scourge Strike.
UNHOLY_AOE = r'''
upd(); uhBase(); Slash("aoe an")
local k, n
dis(nil, nil); k = rk(); check(k == "it", "AoE: Icy Touch first: " .. tostring(k))
dis(15, nil); k = rk(); check(k == "ps", "AoE: Plague Strike: " .. tostring(k))
dis(15, 15); k, n = rk(); check(k == "pest" and has(n, S(PEST)), "AoE: Pestilence to spread: " .. tostring(k) .. " " .. n)
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(PEST)); k = rk(); check(k == "dnd", "AoE: spread done: Death and Decay: " .. tostring(k))
AURAS.player = { aura(BONE, 200, 3), aura(HOW, 100) }; k = rk(); check(k == "bs", "AoE: Desolation missing: Blood Strike, no DnD: " .. tostring(k))
buffs(); cdOf(DND, 20, 30); k = rk(); check(k == "bb", "AoE: DnD on cooldown: Blood Boil: " .. tostring(k))
runes({ 8, 8 }); k = rk(); check(k == "ss", "AoE: no Blood rune: Scourge Strike: " .. tostring(k))
noRunes(); k = rk(); check(k == "dc", "AoE: Death Coil: " .. tostring(k))
SetNow(GetTime() + 13); runes({}); dis(15, 15); buffs(); AURAS.pet = { aura(GF, 25) }; k = rk(); check(k == "pest", "AoE: Pestilence again after 12 s: " .. tostring(k))
Slash("aoe aus"); k = rk(); check(k ~= "pest" and k ~= "bb", "AoE off: single target: " .. tostring(k))
endCombat()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "UNHOLY_AOE OK"
'''

# ---------------------------------------------------------------------------------------------
# Hunter: base module (HUNTER_LOGIN), shared state (HUNCOMMON) and one block per spec. Each spec
# block (BM / MM / SV, between its BEGIN and END marker) belongs to that spec alone: its scenario
# strings and its *_PARTS tuple, which CLASS_RUNS runs after the login of the matching talents.
# Hunter output lines start with "HUN" (printed without touching PREFIXES).
# ---------------------------------------------------------------------------------------------
HUN_SPECS_LUA = '{ "bm", "mm", "sv" }'

# Login with Beast Mastery talents: buttons, macros, spec interface, buff bar, options, defaults,
# mode switching (talents, fixed mode, in combat), slash commands, events.
HUNTER_LOGIN = r'''
upd()
check(M.CLASS == "HUNTER" and M.classMod == M.Hun and M.activeRota == "bm", "BM hunter at login: " .. tostring(M.activeRota))
checkNoMage("hunter")
check(ClassHelperFrame.__shown, "hunter bar shown")
check(FRAMES.ClassHelperButton_seal == nil and FRAMES.ClassHelperButton_mangle == nil and FRAMES.ClassHelperButton_vt == nil, "no paladin, druid or priest buttons")
-- spec interface: one table per spec, own button keys with the spec prefix, every bar key has a button
for _, k in ipairs(''' + HUN_SPECS_LUA + r''') do
  local spec = M.HunSpec[k]
  check(type(spec) == "table" and spec.key == k, "spec table: " .. k)
  check(spec.Reco == nil or type(spec.Reco) == "function", "spec Reco: " .. k)
  for _, d in ipairs(spec.buttons or {}) do
    check(type(d[1]) == "string" and d[1]:sub(1, #k + 1) == k .. "_", "spec button key has the prefix " .. k .. "_: " .. tostring(d[1]))
    check(FRAMES["ClassHelperButton_" .. d[1]] ~= nil, "spec button created: " .. d[1])
  end
  check(#M.ROTA_SETS[k] > 0, "bar set not empty: " .. k)
  for _, key in ipairs(M.ROTA_SETS[k]) do check(FRAMES["ClassHelperButton_" .. key] ~= nil, "set key has a button: " .. k .. "/" .. key) end
  if spec.BuffList then
    for _, data in ipairs(spec.BuffList()) do check(data.key:sub(1, #k + 5) == "hun_" .. k .. "_", "spec buff key prefix: " .. data.key) end
  end
  check(M.CLASS_OPTIONS["hunter_" .. k] ~= nil, "option group for the spec: " .. k)
  check(M.POTION_BY_ROTA[k] == "speed", "potion: Speed for " .. k)
end
local inBm = {}
for _, key in ipairs(M.ROTA_SETS.bm) do inBm[key] = true; check(shown(key), "bm button shown: " .. key) end
for _, k in ipairs({ "mm", "sv" }) do
  for _, key in ipairs(M.ROTA_SETS[k]) do if not inBm[key] then check(not shown(key), "other spec's button hidden: " .. key) end end
end
-- shared buttons: fixed macros, names from GetSpellInfo
for _, key in ipairs({ "auto", "mark", "steady", "serpent", "arcane", "multi", "aimed", "kill", "kc", "volley", "etrap", "rf", "md", "fd", "raptor", "pot" }) do
  check(FRAMES["ClassHelperButton_" .. key] ~= nil, "shared button exists: " .. key)
end
check(macro("auto") == "#showtooltip " .. S(75) .. "\n/cast [@target,harm,nodead] !" .. S(75), "Auto Shot never toggles off: " .. macro("auto"))
check(macro("mark") == "#showtooltip " .. S(53338) .. "\n/cast [@target,harm,nodead] " .. S(53338), "Hunter's Mark macro: " .. macro("mark"))
check(macro("md"):find("/cast [@focus,help,nodead][@pet,exists,nodead] " .. S(34477), 1, true), "Misdirection: friendly focus, else pet: " .. macro("md"))
check(macro("rf") == "#showtooltip " .. S(3045) .. "\n/cast " .. S(3045), "Rapid Fire macro: " .. macro("rf"))
check(macro("pot") == "#showtooltip\n/use item:40211", "potion button: Potion of Speed: " .. macro("pot"))
check(macro("steady"):find(S(49052), 1, true) and macro("kill"):find(S(61006), 1, true) and macro("kc"):find("/cast " .. S(34026), 1, true), "shot macros")
EQUIPPED[13] = "|Hitem:50353|h[x]|h"; ITEM_USE[50353] = "Use"; FireEvent("UNIT_INVENTORY_CHANGED", "player")
check(macro("rf") == "#showtooltip " .. S(3045) .. "\n/cast " .. S(3045) .. "\n/use 13", "Rapid Fire with the on-use trinket: " .. macro("rf"))
EQUIPPED[13], ITEM_USE = nil, {}; FireEvent("UNIT_INVENTORY_CHANGED", "player")
-- buff bar
local B = function(k) return FRAMES["ClassHelperBuff_" .. k] end
for _, k in ipairs({ "hun_aspect", "hun_pet", "hun_ammo", "flask", "food" }) do check(buffShown(k), "hunter buff entry shown: " .. k) end
check(isRed(B("hun_aspect")) and isRed(B("hun_pet")), "no aspect, no pet: red")
check(isGreen(B("hun_ammo")), "1000 ammo: green")
check(B("hun_aspect").__attr.macrotext == "/cast [mod:shift] !" .. S(34074) .. "; !" .. S(61847), "aspect: Dragonhawk, Shift = Viper: " .. tostring(B("hun_aspect").__attr.macrotext))
check(B("hun_pet").__attr.macrotext == "/cast [@pet,dead] " .. S(982) .. "; [nopet] " .. S(883) .. "; [@pet] " .. S(48990), "pet entry: revive, call or mend: " .. tostring(B("hun_pet").__attr.macrotext))
for _, k in ipairs({ "hun_aspect", "hun_pet", "hun_ammo" }) do B(k).__scripts.OnEnter(B(k)) end
-- options
local o = opts()
check(o.args.hunter.hidden() == false, "hunter option group shown")
check(o.args.paladin.hidden() == true and o.args.priest.hidden() == true and o.args.deathknight.hidden() == true, "other classes' groups hidden")
for _, k in ipairs(''' + HUN_SPECS_LUA + r''') do
  local g = o.args["hunter_" .. k]
  check(g ~= nil and type(g.name()) == "string", "spec group name: " .. k)
  check(g.hidden() == (next(g.args) == nil), "spec group hidden while empty: " .. k)
end
for gname, g in pairs(o.args) do
  if gname == "hunter" or gname:find("^hunter_") then
    for k, a in pairs(g.args) do
      if type(a.name) == "function" then check(type(a.name()) == "string", "option name text: " .. k) end
      if type(a.desc) == "function" then check(type(a.desc()) == "string", "option desc text: " .. k) end
      if a.values then check(type(a.values()) == "table", "option values: " .. k) end
    end
  end
end
local p = MH.db.profile
check(p.hunRotationMode == "auto" and p.hunViperStart == 10 and p.hunViperStop == 30 and p.hunAmmoLow == 300, "hunter defaults")
-- mode by talents, fixed mode, switch in combat
PLAYER_TALENTS = { 7, 57, 7 }; FireEvent("PLAYER_TALENT_UPDATE"); upd(); check(M.activeRota == "mm", "MM talents: mm")
PLAYER_TALENTS = { 5, 15, 51 }; FireEvent("PLAYER_TALENT_UPDATE"); upd(); check(M.activeRota == "sv", "SV talents: sv")
PLAYER_TALENTS = { 0, 0, 0 }; FireEvent("PLAYER_TALENT_UPDATE"); upd(); check(M.activeRota == "bm", "no talents: bm")
PLAYER_TALENTS = { 51, 15, 5 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
Slash("rota treff"); upd(); check(p.hunRotationMode == "mm" and M.activeRota == "mm", "/ch rota treff: fixed mm")
Slash("rota sv"); upd(); check(p.hunRotationMode == "sv" and M.activeRota == "sv", "/ch rota sv")
Slash("rota tier"); upd(); check(M.activeRota == "bm", "/ch rota tier")
Slash("rota auto"); upd(); check(p.hunRotationMode == "auto" and M.activeRota == "bm", "/ch rota auto: by talents")
o.args.hunter.args.hunRotationMode.set(nil, "mm"); upd(); check(M.activeRota == "mm", "option: fixed mm")
o.args.hunter.args.hunRotationMode.set(nil, "auto"); upd(); check(M.activeRota == "bm", "option: auto")
INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED")
PLAYER_TALENTS = { 5, 15, 51 }; FireEvent("PLAYER_TALENT_UPDATE"); upd()
check(M.activeRota == "bm" and M.rotaPending, "respec in combat: switch pending")
INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd()
check(M.activeRota == "sv", "after combat: sv")
PLAYER_TALENTS = { 51, 15, 5 }; FireEvent("PLAYER_TALENT_UPDATE"); upd(); check(M.activeRota == "bm", "BM again")
-- slash commands
local before = #OUT
for _, cmd in ipairs({ "help", "rota", "rota xyz", "jaeger", "hunter", "j\195\164ger", "config" }) do Slash(cmd) end
check(#OUT > before + 8, "hunter slash commands print")
check(p.hunRotationMode == "auto", "/ch rota xyz changes nothing")
local b2 = #OUT; Slash("j\195\164ger"); check(#OUT >= b2 + 5, "/ch jaeger with umlaut: status")
Slash("rota \195\188berleben"); upd(); check(M.activeRota == "sv", "/ch rota ueberleben with umlaut"); Slash("rota auto"); upd()
-- every event of the dispatcher runs without errors (the spec gets it too)
local got = {}
local spec = M.HunSpec.bm
local oldOnEvent = spec.OnEvent
spec.OnEvent = function(e) got[e] = true end
for _, e in ipairs(M.Hun.EVENTS) do check(type(M.Hun[e]) == "function", "dispatcher for " .. e) end
FireEvent("UNIT_PET", "player"); FireEvent("UNIT_HAPPINESS", "pet"); FireEvent("UI_ERROR_MESSAGE", "x")
FireEvent("START_AUTOREPEAT_SPELL"); FireEvent("STOP_AUTOREPEAT_SPELL"); FireEvent("UNIT_SPELLCAST_START", "player", S(49052))
FireEvent("UNIT_SPELLCAST_STOP", "player", S(49052)); FireEvent("PLAYER_TARGET_CHANGED"); FireEvent("UNIT_AURA", "target")
check(got.UNIT_PET and got.UNIT_HAPPINESS and got.START_AUTOREPEAT_SPELL and got.UNIT_SPELLCAST_START and got.PLAYER_TARGET_CHANGED and got.UNIT_AURA, "active spec's OnEvent gets the events")
spec.OnEvent = oldOnEvent
-- debug line
p.debugMode = true; upd(); check(M.KR.debugInfo.__text:find("DBG reco=", 1, true) and M.KR.debugInfo.__text:find("aspect=", 1, true), "debug line: " .. tostring(M.KR.debugInfo.__text)); p.debugMode = false
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "HUNTER_LOGIN OK"
'''

# Shared helpers for the spec scenarios plus the checks of the shared state (run once per spec run):
# aspect + Viper hysteresis, Hunter's Mark (not twice), pet dead / missing / unhappy, the Auto Shot
# clock from UNIT_SPELLCAST_SUCCEEDED and from RANGE_DAMAGE, range ("too close"), ammo, GCD, the
# recommendation hook. Ends in hunBase() (out of combat, pet out, Dragonhawk-less, full mana).
HUNCOMMON = r'''
ME = { name = "Kahuchan", class = "HUNTER" }
TANKY = { name = "Tanky", class = "WARRIOR" }
function hunState() return M.HunState(GetTime()) end
function st(k) local b = FRAMES["ClassHelperButton_" .. k]; return b and b.state end
function B(k) return FRAMES["ClassHelperBuff_" .. k] end
function aura(id, left, count, caster) return { S(id), count or 0, GetTime() + (left or 100), id, caster or "player" } end
function has(s, sub) return s ~= nil and s:find(sub, 1, true) ~= nil end
function reco() upd(); return M.hunReco, M.hunNote or "" end
function endCombat() INCOMBAT = false; FireEvent("PLAYER_REGEN_ENABLED"); upd() end
function startCombat() INCOMBAT = true; FireEvent("PLAYER_REGEN_DISABLED"); upd() end
function hunBase()
  if INCOMBAT then endCombat() end
  NOTARGET, TARGET_DEAD, TARGET_FRIENDLY, TARGET_HP, TARGET_YARDS, MOVING = nil, nil, nil, 100, nil, nil
  AURAS.player, AURAS.pet, DEBUFFS.target = {}, {}, {}
  COOLDOWNS, COOLDOWN_DURATION, USABLE, KNOWN, SPELL_RANGE, RANGE, CASTING = {}, {}, {}, {}, {}, {}, {}
  PET, PET_DEAD, PET_HP, PET_HAPPINESS, PET_FOCUS, PET_TARGET = true, nil, 100, 3, 100, true
  AMMO, RANGED_SPEED, PLAYER_MANA, PLAYER_MANA_MAX = 1000, 2.0, 30000, 30000
  StopAutoShot()
  M.hun.petDead, M.hun.tooCloseAt, M.hunAuto.last = false, -100, nil
  FireEvent("UNIT_PET", "player"); FireEvent("PLAYER_TARGET_CHANGED"); FireEvent("UNIT_AURA", "player"); upd()
end

local function near(a, b) return a ~= nil and math.abs(a - b) < 0.01 end
hunBase()
local St
-- aspect: none -> Dragonhawk wanted; Viper below 10 %, kept until 30 %
St = hunState(); check(St.aspect == nil and St.aspectWanted == "dragonhawk" and not St.aspectOK, "no aspect: Dragonhawk wanted")
AURAS.player = { aura(61847) }; FireEvent("UNIT_AURA", "player"); upd(); St = hunState()
check(St.aspect == "dragonhawk" and St.aspectOK and isGreen(B("hun_aspect")), "Dragonhawk up: ok, green")
PLAYER_MANA = 2700; upd(); St = hunState()
check(St.aspectWanted == "viper" and not St.aspectOK and isYellow(B("hun_aspect")), "9 % mana: Viper wanted, Dragonhawk yellow")
check(B("hun_aspect").__attr.macrotext == "/cast [mod:shift] !" .. S(61847) .. "; !" .. S(34074), "Viper wanted: click Viper, Shift Dragonhawk: " .. tostring(B("hun_aspect").__attr.macrotext))
AURAS.player = { aura(34074) }; PLAYER_MANA = 6000; upd(); St = hunState()
check(St.aspect == "viper" and St.aspectWanted == "viper" and isGreen(B("hun_aspect")), "Viper at 20 %: stays (hysteresis)")
PLAYER_MANA = 9300; upd(); St = hunState(); check(St.aspectWanted == "dragonhawk" and isYellow(B("hun_aspect")), "Viper at 31 %: back to Dragonhawk")
AURAS.player = { aura(61847) }; PLAYER_MANA = 6000; upd(); St = hunState(); check(St.aspectWanted == "dragonhawk", "Dragonhawk at 20 %: no Viper yet")
MH.db.profile.hunViperStart = 25; St = hunState(); check(St.aspectWanted == "viper", "setting: Viper below 25 %"); MH.db.profile.hunViperStart = 10
KNOWN[61847], KNOWN[61846] = false, false; PLAYER_MANA = 30000; St = hunState(); check(St.aspectWanted == "hawk", "Dragonhawk not learned: Hawk")
AURAS.player = { aura(25296) }; FireEvent("UNIT_AURA", "player"); St = hunState(); check(St.aspect == "hawk" and St.aspectOK, "Hawk by a lower rank"); KNOWN = {}
AURAS.player = { aura(5118) }; upd(); St = hunState(); check(St.aspect == "cheetah" and not St.aspectWarn and isYellow(B("hun_aspect")), "Cheetah out of combat: yellow, no warning")
startCombat(); St = hunState(); check(St.aspectWarn and isRed(B("hun_aspect")), "Cheetah in combat: warning, red")
AURAS.player = { aura(13159) }; FireEvent("UNIT_AURA", "player"); St = hunState(); check(St.aspectWarn, "Pack in combat: warning"); endCombat()
AURAS.player = {}; FireEvent("UNIT_AURA", "player")
-- Hunter's Mark: wanted once, never twice; another hunter's counts
St = hunState(); check(St.markWanted and not St.markUp, "target without a mark: wanted")
DEBUFFS.target = { aura(53338, 200, 0, "raid2") }; FireEvent("UNIT_AURA", "target"); St = hunState()
check(St.markUp and not St.markMine and not St.markWanted, "another hunter's mark: not wanted")
DEBUFFS.target = { aura(14325, 200) }; FireEvent("UNIT_AURA", "target"); St = hunState()
check(St.markUp and St.markMine and near(St.markRemain, 200), "my mark (lower rank): up, mine")
DEBUFFS.target = {}; FireEvent("UNIT_AURA", "target"); FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(53338), "", 1); St = hunState()
check(not St.markWanted, "mark just cast, debuff not there yet: not again")
Tick(1.6); St = hunState(); check(St.markWanted, "1.5 s later without the debuff: wanted again")
NOTARGET = true; St = hunState(); check(not St.markWanted and not St.markUp, "no target: no mark"); NOTARGET = nil
-- pet: missing, dead (also after it despawned), unhappy, low health, target, focus
PET = false; FireEvent("UNIT_PET", "player"); upd(); St = hunState()
check(not St.pet and not St.petExists and not St.petDead and isRed(B("hun_pet")), "no pet: red")
PET = true; PET_DEAD = true; FireEvent("UNIT_PET", "player"); upd(); St = hunState()
check(St.petDead and not St.pet and isRed(B("hun_pet")), "dead pet: red")
PET = false; FireEvent("UNIT_PET", "player"); upd(); St = hunState()
check(St.petDead and B("hun_pet").__attr.macrotext == "/cast " .. S(982), "dead pet despawned: still dead, click revives: " .. tostring(B("hun_pet").__attr.macrotext))
check(has(M.hunNote, M.L("Tier tot - wiederbeleben")), "note: pet dead: " .. tostring(M.hunNote))
FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", S(982), "", 1); St = hunState(); check(not St.petDead, "Revive Pet cast: no longer dead")
FireEvent("UI_ERROR_MESSAGE", ERR_PET_SPELL_DEAD); St = hunState(); check(St.petDead, "error 'pet is dead': dead")
PET_DEAD = nil; PET = true; FireEvent("UNIT_PET", "player"); upd(); St = hunState()
check(St.pet and not St.petDead and St.petHappy == 3 and near(St.petHpPct, 100) and isGreen(B("hun_pet")), "pet out, happy: green")
check(B("hun_pet").__attr.macrotext:find("[nopet] " .. S(883), 1, true), "pet alive again: normal macro")
PET = false; CombatLog("UNIT_DIED", nil, nil, "GUID-pet", "Wolf"); St = hunState(); check(St.petDead, "combat log: my pet died")
PET = true; FireEvent("UNIT_PET", "player"); St = hunState(); check(St.pet and not St.petDead, "pet back")
PET_HAPPINESS = 2; upd(); St = hunState(); check(St.petHappy == 2 and isYellow(B("hun_pet")), "content pet: yellow")
PET_HAPPINESS = 1; upd(); check(isRed(B("hun_pet")), "unhappy pet: red")
PET_HAPPINESS, PET_HP = 3, 40; upd(); St = hunState(); check(near(St.petHpPct, 40) and isYellow(B("hun_pet")), "pet at 40 %: yellow"); PET_HP = 100
PET_TARGET = true; St = hunState(); check(St.petOnTarget, "pet attacks my target")
PET_TARGET = "Other Mob"; St = hunState(); check(not St.petOnTarget, "pet on another mob")
PET_TARGET = nil; St = hunState(); check(not St.petOnTarget, "pet idle"); PET_TARGET = true
PET_FOCUS = 35; St = hunState(); check(St.petFocus == 35 and St.petFocusMax == 100, "pet focus"); PET_FOCUS = 100
-- Auto Shot clock: active flag, last shot from UNIT_SPELLCAST_SUCCEEDED and from RANGE_DAMAGE, speed
St = hunState(); check(not St.autoOn and St.autoNext == nil, "Auto Shot off: no clock")
StartAutoShot(); St = hunState(); check(St.autoOn and St.autoNext == nil, "Auto Shot on, no shot seen: unknown")
AutoShotCast(); St = hunState(); check(near(St.autoLast, GetTime()) and near(St.autoNext, 2.0) and near(St.autoSpeed, 2.0), "shot seen (cast event): next in 2.0 s")
local n = M.hunAuto.count; AutoShotLog(); check(M.hunAuto.count == n and M.hunAuto.src == "cast", "the same shot in the combat log is not counted twice")
Tick(0.5); St = hunState(); check(near(St.autoNext, 1.5) and near(St.autoSince, 0.5), "0.5 s later: 1.5 s left")
Tick(2); St = hunState(); check(near(St.autoNext, 0), "overdue: due now")
AutoShotLog(); St = hunState(); check(near(St.autoLast, GetTime()) and M.hunAuto.src == "log", "RANGE_DAMAGE of spell 75: shot seen (combat log)")
Tick(1); AutoShotLog("RANGE_MISSED"); check(near(M.hunAuto.last, GetTime()), "RANGE_MISSED counts too")
Tick(1); local last = M.hunAuto.last
CombatLog("RANGE_DAMAGE", "GUID-Other", "Other", UnitGUID("target"), "Dummy", 75, S(75), 1, 500, 0, 1)
CombatLog("SPELL_CAST_START", "GUID-player", "Kahuchan", nil, nil, 49052, S(49052), 1)
AutoShotLog("RANGE_DAMAGE", 49052)
check(M.hunAuto.last == last, "other hunter's shot, Steady Shot cast start, other spell: no Auto Shot")
RANGED_SPEED = 1.5; AutoShotCast(); St = hunState(); check(near(St.autoNext, 1.5), "faster weapon/haste: 1.5 s")
StopAutoShot(); St = hunState(); check(not St.autoOn and St.autoNext == nil, "Auto Shot stopped"); RANGED_SPEED = 2.0
-- range: too close = out of Auto Shot range and in melee range / within 10 yd / client error
St = hunState(); check(St.inRange and not St.tooClose, "in range")
SPELL_RANGE[S(75)] = 0; St = hunState(); check(not St.inRange and St.tooClose, "out of Auto Shot range, Raptor Strike in range: too close")
upd(); check(has(M.hunNote, M.L("Zu nah - Abstand nehmen")), "note: too close: " .. tostring(M.hunNote))
SPELL_RANGE[S(48996)] = 0; St = hunState(); check(not St.inRange and not St.tooClose, "out of both ranges: too far")
upd(); check(has(M.hunNote, M.L("Au\195\159er Reichweite")), "note: out of range: " .. tostring(M.hunNote))
TARGET_YARDS = 8; St = hunState(); check(St.tooClose, "within 10 yd: too close")
SPELL_RANGE, TARGET_YARDS = {}, nil
FireEvent("UI_ERROR_MESSAGE", SPELL_FAILED_TOO_CLOSE); St = hunState(); check(St.tooClose and not St.inRange, "error 'too close': too close")
Tick(2.5); St = hunState(); check(not St.tooClose, "2 s later: forgotten")
-- ammo
AMMO = 0; upd(); St = hunState(); check(St.ammoEmpty and isRed(B("hun_ammo")) and has(M.hunNote, M.L("Keine Munition")), "no ammo: red, note")
AMMO = 100; upd(); St = hunState(); check(St.ammoLow and not St.ammoEmpty and isYellow(B("hun_ammo")), "100 ammo: low, yellow")
AMMO = 1000; upd(); check(isGreen(B("hun_ammo")), "1000 ammo: green")
-- GCD and readiness helpers
COOLDOWNS[S(53338)], COOLDOWN_DURATION[S(53338)] = 1.0, 1.5; St = hunState(); check(near(St.gcd, 1.0), "GCD left: " .. tostring(St.gcd))
COOLDOWNS[S(3045)], COOLDOWN_DURATION[S(3045)] = 100, 300; check(M.HunCD("rf", GetTime()) > 99 and not M.HunReady(St, "rf"), "Rapid Fire on cooldown")
COOLDOWNS = {}; St = hunState(); check(M.HunReady(St, "rf") and M.HunReady(St, 3045), "Rapid Fire ready (key or ID)")
KNOWN[49052] = false; check(M.HunKnows("steady") and M.HunKnows(49052), "lower rank of Steady Shot known: known"); KNOWN = {}
USABLE[S(49052)] = false; check(M.HunAvail(St, "steady", "target") == nil, "not usable: not available"); USABLE = {}
DEBUFFS.target = { aura(49001, 12), aura(53338, 200, 0, "raid2") }; FireEvent("UNIT_AURA", "target")
check(near(M.HunMyDebuff("serpent", GetTime()), 12) and M.HunMyDebuff("mark", GetTime()) == 0, "own debuff remain (caster filter)")
DEBUFFS.target = {}; FireEvent("UNIT_AURA", "target")
-- recommendation hook: key, urgent, note, side
local spec = M.HunSpec[M.activeRota]
local oldReco = spec.Reco
spec.Reco = function(S2) return "mark", true, "test", nil, { { "rf", "prep" } } end
local k, nt = reco(); check(k == "mark" and st("mark") == "urgent" and st("rf") == "prep" and has(nt, "test"), "spec Reco: key, urgent, side, note")
spec.Reco = oldReco
hunBase()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "HUNCOMMON OK"
'''

# ===== BEGIN BM block: Beast Mastery (Tierherrschaft) - owned by the BM spec, replace only this block =====
# BMSPELLS: pet abilities the stub lacks. BMCOMMON: a wolf pet bar (Growl on, Bite off, Call of the Wild on, Furious
# Howl on), Dragonhawk, Auto Shot on; bmBase() resets the BM state between scenarios.
# BM_ROTA: Bestial Wrath only with the pet at the target (and blue right before it is ready), Kill Command
# synced with Bestial Wrath (SimC: during it, or when Bestial Wrath is at least one KC cooldown away; the
# cooldown read from the client), Call of the Wild / Rapid Fire / trinkets with Bestial Wrath, Kill Shot,
# Serpent Sting only when mine is missing, Aimed vs. Multi-Shot, the SimC Arcane Shot rule (glyph + ArP),
# Viper, moving, AoE, Bloodlust, level-62 spells.
# BM_PET: pet autocast hints (buff entry, note), Call of the Wild modes, Growl in a group, options, slash.
BMSPELLS = r'''
AddSpell(52476, "Schlag", "Smack"); AddSpell(55499, "Monstr\195\182ser Biss", "Monstrous Bite"); AddSpell(58611, "Lavaatem", "Lava Breath")
AddSpell(61198, "Geisterschlag", "Spirit Strike"); AddSpell(55754, "S\195\164urespucke", "Acid Spit"); AddSpell(61684, "Spurt", "Dash")
AddSpell(23145, "Sturzflug", "Dive"); AddSpell(2649, "Knurren", "Growl"); AddSpell(1742, "Ducken", "Cower")
'''
BMCOMMON = r'''
function petBar()
  PET_ACTIONS = { { "PET_ACTION_ATTACK", nil, "i", true, false, false, false }, { S(2649), nil, "i", false, false, true, true },
    { S(52474), nil, "i", false, false, true, false }, { S(53434), nil, "i", false, false, true, true }, { S(64495), nil, "i", false, false, true, true } }
  PET_ACTION_CD = {}
end
function bmBase()
  hunBase()
  petBar(); PARTY, RATINGS, GLYPHS, CLASSIFICATION = 0, {}, {}, {}
  local p = MH.db.profile
  p.hunBmCotwMode, p.hunBmRfMode, p.hunBmArcane, p.hunBmArpLimit, p.hunBmViperSkip, p.hunBmAoe, p.hunBmPetHints = "bw", "bw", "simc", 800, true, false, true
  for _, id in ipairs(M.HUN_RANKS.aimed) do KNOWN[id] = false end
  M.hunBm.kcDur, M.hunBm.glyphAt = nil, -100
  AURAS.player = { aura(61847) }; StartAutoShot(); AutoShotCast()
  FireEvent("UNIT_AURA", "player"); FireEvent("UNIT_AURA", "target"); upd()
end
function bmCd(id, left, dur) COOLDOWNS[S(id)], COOLDOWN_DURATION[S(id)] = left, dur or left end
function serpentUp(left) DEBUFFS.target = { aura(49001, left or 12) }; FireEvent("UNIT_AURA", "target") end
function bwUp() AURAS.pet = { aura(19574, 10) }; bmCd(19574, 118, 120) end
'''

BM_ROTA = r'''
bmBase()
check(M.activeRota == "bm" and M.HunSpec.bm ~= nil, "BM talents: bm mode: " .. tostring(M.activeRota))
check(macro("bm_bw") == "#showtooltip " .. S(19574) .. "\n/cast " .. S(19574), "Bestial Wrath macro: " .. macro("bm_bw"))
check(macro("bm_cotw") == "#showtooltip " .. S(53434) .. "\n/cast " .. S(53434), "Call of the Wild macro (pet ability by name): " .. macro("bm_cotw"))
for _, k in ipairs({ "auto", "mark", "bm_bw", "kc", "kill", "serpent", "aimed", "multi", "arcane", "steady", "bm_cotw", "rf", "volley", "pot", "md", "fd" }) do
  check(shown(k), "bm bar shows " .. k)
end
check(not shown("etrap") and not shown("raptor"), "no trap / raptor button in the BM bar")
local p = MH.db.profile
check(p.hunBmCotwMode == "bw" and p.hunBmRfMode == "bw" and p.hunBmArcane == "simc" and p.hunBmArpLimit == 800 and p.hunBmViperSkip and not p.hunBmAoe and p.hunBmPetHints, "BM defaults")
local k, n
-- out of combat the pet is not fighting yet: no Bestial Wrath, the sting first
k = reco(); check(k == "serpent", "out of combat: Serpent Sting first, no Bestial Wrath: " .. tostring(k))
startCombat()
-- 1. Bestial Wrath with the pet at the target; Kill Command and Call of the Wild follow (blue)
k, n = reco(); check(k == "bm_bw" and st("bm_bw") == "urgent" and st("kc") == "prep" and has(n, M.L("Zorn: Tier am Ziel")), "Bestial Wrath: pet at the target, KC prepared: " .. tostring(k) .. " " .. n)
PET_TARGET = "Other Mob"; k, n = reco()
check(k ~= "bm_bw" and has(n, M.L("Tier nicht am Ziel: Zorn wartet")), "pet on another mob: no Bestial Wrath, note: " .. tostring(k) .. " " .. n)
PET_TARGET = true
bmCd(19574, 0.3, 120); k = reco(); check(k == "bm_bw" and st("bm_bw") == "prep", "Bestial Wrath ready in 0.3 s: blue, wait for it: " .. tostring(k))
bmCd(19574, 0, 120)
KNOWN[19574] = false; k = reco(); check(k ~= "bm_bw", "Bestial Wrath not learned: not shown"); KNOWN[19574] = nil
-- 2. during Bestial Wrath: Kill Command (off the GCD) is the main key, the GCD shot glows next to it
bwUp(); k, n = reco()
check(k == "kc" and st("kc") == "urgent" and st("serpent") == "glow" and has(n, S(34026)), "Bestial Wrath up: Kill Command, Serpent glows: " .. tostring(k) .. " " .. n)
AURAS.pet = {}; AURAS.player = { aura(61847), aura(34471, 10) }; FireEvent("UNIT_AURA", "player"); k = reco()
check(k == "kc", "The Beast Within on the hunter counts as Bestial Wrath up: " .. tostring(k))
AURAS.player = { aura(61847) }; FireEvent("UNIT_AURA", "player"); bwUp()
bmCd(34026, 59, 60); upd()
check(M.hunBm.kcDur == 60, "Kill Command cooldown read from the client: " .. tostring(M.hunBm.kcDur))
-- 3. Call of the Wild: autocast on -> the pet casts it, no glow; autocast off -> by hand with Bestial Wrath
k = reco(); check(k ~= "bm_cotw", "Call of the Wild on autocast: not by hand: " .. tostring(k))
PET_ACTIONS[4][7] = false; k, n = reco(); check(k == "bm_cotw" and st("bm_cotw") == "urgent", "Call of the Wild by hand during Bestial Wrath: " .. tostring(k) .. " " .. n)
PET_ACTION_CD[4] = 290
-- 4. Rapid Fire (with the trinkets) during Bestial Wrath
k = reco(); check(k == "rf" and st("rf") == "urgent", "Rapid Fire during Bestial Wrath: " .. tostring(k))
bmCd(3045, 290, 300)
-- 5. shots: Serpent missing -> Serpent; up -> Multi (no Aimed talent) -> Arcane -> Steady
k = reco(); check(k == "serpent", "sting missing: Serpent Sting: " .. tostring(k))
serpentUp(2); k = reco(); check(k == "multi", "my sting 2 s left: no early refresh, Multi-Shot: " .. tostring(k))
serpentUp(0.2); k = reco(); check(k == "serpent", "my sting 0.2 s left: renew: " .. tostring(k))
DEBUFFS.target = { aura(49001, 12, 0, "raid2") }; FireEvent("UNIT_AURA", "target"); k = reco()
check(k == "serpent", "another hunter's sting: mine is still missing: " .. tostring(k))
serpentUp(12)
KNOWN[49050] = nil; k = reco(); check(k == "aimed", "Aimed Shot talented: Aimed instead of Multi: " .. tostring(k))
bmCd(49050, 9, 10); k = reco(); check(k == "arcane", "Aimed on cooldown: no Multi (shared timer), Arcane: " .. tostring(k))
bmCd(49050, nil); for _, id in ipairs(M.HUN_RANKS.aimed) do KNOWN[id] = false end
bmCd(49048, 9, 10); k = reco(); check(k == "arcane", "Multi on cooldown: Arcane Shot: " .. tostring(k))
GLYPHS[2] = 56826; RATINGS[25] = 900; M.hunBm.glyphAt = -100; k = reco()
check(k == "steady", "Glyph of Steady Shot + ArP 900: no Arcane (SimC), Steady: " .. tostring(k))
RATINGS[25] = 500; k = reco(); check(k == "arcane", "glyph + ArP 500: Arcane: " .. tostring(k))
p.hunBmArcane = "never"; k = reco(); check(k == "steady", "Arcane: never: " .. tostring(k)); p.hunBmArcane = "simc"
GLYPHS = {}; M.hunBm.glyphAt = -100
bmCd(49045, 5.5, 6); k, n = reco(); check(k == "steady" and has(n, S(49052)), "Multi and Arcane on cooldown: Steady Shot: " .. tostring(k))
bmCd(49045, nil); bmCd(49048, nil)
AURAS.player = { aura(34074) }; FireEvent("UNIT_AURA", "player"); k = reco()
check(k == "steady", "Aspect of the Viper: no Multi/Arcane (EJ), Steady: " .. tostring(k))
p.hunBmViperSkip = false; k = reco(); check(k == "multi", "Viper, option off: Multi-Shot: " .. tostring(k)); p.hunBmViperSkip = true
AURAS.player = { aura(61847) }; FireEvent("UNIT_AURA", "player")
USABLE[S(49052)] = false; bmCd(49048, 9, 10); bmCd(49045, 5.5, 6); k = reco(); check(k == "steady" and st("steady") == "prep", "Steady short of mana: blue: " .. tostring(k)); USABLE = {}
MOVING = true; k, n = reco(); check(k == nil and has(n, M.L("Laufen: nur Sofortsch\195\188sse")), "moving, instants on cooldown: nothing, note: " .. tostring(k) .. " " .. n)
bmCd(49045, nil); k = reco(); check(k == "arcane", "moving: Arcane Shot goes: " .. tostring(k)); MOVING = nil
bmCd(49048, nil)
TARGET_HP = 15; k = reco(); check(k == "kill" and has(M.hunNote, "20"), "target at 15 %: Kill Shot: " .. tostring(k))
KNOWN[61006], KNOWN[61005], KNOWN[53351] = false, false, false; k = reco(); check(k == "multi", "Kill Shot not learned (< 71): Multi: " .. tostring(k))
KNOWN[61006], KNOWN[61005], KNOWN[53351] = nil, nil, nil; TARGET_HP = 100
-- 6. AoE: Multi-Shot first, Volley as the filler
Slash("aoe an"); check(p.hunBmAoe, "/ch aoe an"); bmCd(49048, 9, 10); bmCd(49045, 5.5, 6); k = reco()
check(k == "volley", "AoE, Multi/Arcane on cooldown: Volley: " .. tostring(k)); Slash("aoe aus"); check(not p.hunBmAoe, "/ch aoe aus")
bmCd(49048, nil); bmCd(49045, nil)
-- 7. Kill Command outside Bestial Wrath (SimC sync): only when Bestial Wrath is at least one KC cooldown away
AURAS.pet = {}; bmCd(34026, nil); bmCd(19574, 70, 120); k = reco()
check(k == "kc", "Bestial Wrath in 70 s, KC cooldown 60: KC now: " .. tostring(k))
bmCd(19574, 50, 120); k = reco(); check(k ~= "kc", "Bestial Wrath in 50 s: KC waits for it: " .. tostring(k))
M.hunBm.kcDur = 45; k = reco(); check(k == "kc", "Catlike Reflexes (KC 45 s read): KC now: " .. tostring(k)); M.hunBm.kcDur = nil
-- 8. Rapid Fire and trinkets: wait for Bestial Wrath, Bloodlust at once, SimC modes
bmCd(34026, 40, 60); bmCd(3045, nil); PET_ACTION_CD[4] = 200; bmCd(19574, 10, 120); k = reco()
check(k ~= "rf", "Rapid Fire: Bestial Wrath in 10 s -> wait: " .. tostring(k))
AURAS.player = { aura(61847), aura(2825, 30) }; FireEvent("UNIT_AURA", "player"); k, n = reco()
check(k == "rf" and has(n, S(3045)), "Bloodlust: Rapid Fire at once: " .. tostring(k) .. " " .. n)
AURAS.player = { aura(61847) }; FireEvent("UNIT_AURA", "player")
bmCd(19574, 40, 120); k = reco(); check(k == "rf", "Bestial Wrath in 40 s: Rapid Fire now: " .. tostring(k))
p.hunBmRfMode = "lust"; k = reco(); check(k ~= "rf", "Rapid Fire 'Bloodlust only' (SimC): not now: " .. tostring(k)); p.hunBmRfMode = "bw"
bmCd(3045, 200, 300)
endCombat(); EQUIPPED[13] = "|Hitem:50353|h[x]|h"; ITEM_USE[50353] = "Use"; FireEvent("UNIT_INVENTORY_CHANGED", "player"); upd(); startCombat()
check(has(macro("rf"), "/use 13"), "rf button macro uses the on-use trinket (rebuilt out of combat)")
bmCd(19574, 10, 120); k = reco(); check(k ~= "rf", "trinket: Bestial Wrath in 10 s -> wait: " .. tostring(k))
bmCd(19574, 30, 120); k = reco(); check(k == "rf", "trinket: Bestial Wrath in 30 s -> now (rf button uses the trinket): " .. tostring(k))
EQUIPPED[13], ITEM_USE = nil, {}; FireEvent("UNIT_INVENTORY_CHANGED", "player")
-- 9. level 62 (no Kill Command, Kill Shot, Dragonhawk): Bestial Wrath, then the next cooldown
bmBase(); startCombat(); KNOWN[34026] = false; k = reco(); check(k == "bm_bw" and st("kc") ~= "prep", "level 62: Bestial Wrath, no KC hint: " .. tostring(k))
bwUp(); PET_ACTIONS[4][7] = false; k = reco(); check(k == "bm_cotw", "level 62 during Bestial Wrath: Call of the Wild: " .. tostring(k))
-- info and debug line
p.debugMode = true; upd(); check(has(M.KR.debugInfo.__text, "bw=") and has(M.KR.debugInfo.__text, "kc="), "debug line has the BM fields: " .. tostring(M.KR.debugInfo.__text)); p.debugMode = false
check(has(M.KR.info.__text, (M.L("Zorn: %s"):gsub("%%s", ""))), "info line shows Bestial Wrath: " .. tostring(M.KR.info.__text))
endCombat(); bmBase()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "HUN BM_ROTA OK"
'''

BM_PET = r'''
bmBase()
local p = MH.db.profile
local Bx = B("hun_bm_autocast")
check(Bx ~= nil and buffShown("hun_bm_autocast"), "BM buff entry: pet autocast")
-- wolf bar: Bite off (wanted on), Call of the Wild on (wanted off: by hand), Growl on (solo: fine)
upd(); check(isYellow(Bx), "autocast differs: yellow")
local St = M.hunState
check(St.bm.bar.on[1] == S(52474) and St.bm.bar.off[1] == S(53434) and #St.bm.bar.on == 1 and #St.bm.bar.off == 1, "autocast: Bite on, Call of the Wild off")
Bx.__scripts.OnEnter(Bx)
PET_ACTIONS[3][7] = true; PET_ACTIONS[4][7] = false; upd(); check(isGreen(Bx), "autocast as wanted: green")
PARTY = 2; upd(); check(isYellow(Bx) and M.hunState.bm.bar.off[1] == S(2649), "in a group: Growl autocast off wanted")
PARTY = 0
p.hunBmCotwMode = "auto"; upd(); check(M.hunState.bm.bar.on[1] == S(53434), "Call of the Wild mode autocast (SimC): autocast on wanted")
p.hunBmCotwMode = "off"; upd(); check(isGreen(Bx), "Call of the Wild mode off: not checked"); p.hunBmCotwMode = "bw"
PET = false; FireEvent("UNIT_PET", "player"); upd(); check(isGrey(Bx), "no pet: grey"); PET = true; FireEvent("UNIT_PET", "player")
-- options (names/descs/values are checked by the login scenario too)
local o = opts()
local g = o.args.hunter_bm
check(g ~= nil and g.hidden() == false, "BM option group shown")
for _, key in ipairs({ "hunBmCotwMode", "hunBmRfMode", "hunBmArcane", "hunBmArpLimit", "hunBmViperSkip", "hunBmAoe", "hunBmPetHints" }) do
  check(g.args[key] ~= nil, "BM option: " .. key)
end
check(type(g.args.hunBmCotwMode.desc()) == "string" and g.args.hunBmCotwMode.values().bw ~= nil, "Call of the Wild option texts")
-- slash
local before = #OUT
Slash("tier"); check(#OUT >= before + 4, "/ch tier: BM status")
before = #OUT; Slash("bm"); check(#OUT >= before + 4, "/ch bm: BM status")
before = #OUT; Slash("help"); local helpOk = false
for i = before + 1, #OUT do if OUT[i]:find(M.L("/ch aoe an|aus - Tierherrschaft: AoE (Mehrfachschuss, Salve)"), 1, true) then helpOk = true end end
check(helpOk, "help lists the BM commands")
Slash("aoe"); check(not p.hunBmAoe, "/ch aoe without argument changes nothing")
-- status lines in the options
check(has(table.concat(M.HunStatusLines(), "\n"), S(53434)), "status lines name Call of the Wild")
-- pet hints off: no 'pet not at the target' note
startCombat(); PET_TARGET = "Other Mob"; p.hunBmPetHints = false; local _, n = reco()
check(not has(n, M.L("Tier nicht am Ziel: Zorn wartet")), "pet hints off: no note: " .. n)
p.hunBmPetHints = true; endCombat(); bmBase()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "HUN BM_PET OK"
'''
# BMSPELLS before HUNCOMMON: M.SN caches unknown IDs as missing at the first lookup
BM_PARTS = (("bm_rota", BMSPELLS + HUNCOMMON + BMCOMMON + BM_ROTA), ("bm_pet", BMSPELLS + HUNCOMMON + BMCOMMON + BM_PET))
# ===== END BM block =====

# ===== BEGIN MM block: Marksmanship (Treffsicherheit) - owned by the MM spec, replace only this block =====
# Marksmanship rotation (SimC WotLK order): opener, Chimera / Aimed / Steady, Arcane (SimC condition, moving), Kill Shot,
# interrupt, Readiness under Rapid Fire, AoE (Multi-Shot, Volley), side glows off the GCD, Trueshot Aura, low level,
# options, slash commands, info and debug line.
MM_ROTA = r'''
hunBase()
check(M.activeRota == "mm" and M.HunSpec.mm ~= nil, "MM talents: mm mode: " .. tostring(M.activeRota))
for _, key in ipairs(M.ROTA_SETS.mm) do check(shown(key), "mm button shown: " .. key) end
check(macro("mm_chim") == "#showtooltip " .. S(53209) .. "\n/cast [@target,harm,nodead] " .. S(53209), "Chimera macro: " .. macro("mm_chim"))
check(macro("mm_sil"):find(S(34490), 1, true) and macro("mm_ready"):find("/cast " .. S(23989), 1, true), "Silencing / Readiness macros")
-- Kick button: Silencing Shot on the target, Shift = focus (like the priest's Silence); Readiness in the MM bar
check(macro("mm_sil") == "#showtooltip " .. S(34490) .. "\n/cast [mod:shift,@focus,harm,nodead][@target,harm,nodead] " .. S(34490), "Kick: target, Shift = focus: " .. macro("mm_sil"))
check(FRAMES.ClassHelperButton_mm_sil.text.__text == "Kick", "Kick label: " .. tostring(FRAMES.ClassHelperButton_mm_sil.text.__text))
local inSet = {}; for _, key in ipairs(M.ROTA_SETS.mm) do inSet[key] = true end
check(inSet.mm_ready and shown("mm_ready") and inSet.mm_sil and shown("mm_sil"), "Readiness and Kick in the MM bar, shown")
local SERP, CHIM, AIMED, ARC, KILL, SIL, READY, RF, MULTI, VOLLEY, KC =
  S(49001), S(53209), S(49050), S(49045), S(61006), S(34490), S(23989), S(3045), S(49048), S(58434), S(34026)
local function cd(name, left, dur) COOLDOWNS[name], COOLDOWN_DURATION[name] = left, dur end
local function allCd() cd(CHIM, 6, 10); cd(AIMED, 6, 10); cd(MULTI, 6, 10); cd(ARC, 4, 6); cd(KILL, 10, 15); cd(SIL, 15, 20); cd(READY, 100, 180); cd(RF, 100, 180); cd(KC, 50, 60) end
local function fresh() M.hunMm.arcAt = nil; M.hunMm.units = {} end
-- buff bar: Trueshot Aura
check(buffShown("hun_mm_tsa"), "Trueshot Aura entry shown")
check(isRed(B("hun_mm_tsa")), "Trueshot Aura missing: red")
AURAS.player = { aura(61847), aura(19506) }; FireEvent("UNIT_AURA", "player"); upd()
check(isGreen(B("hun_mm_tsa")), "Trueshot Aura up: green")
B("hun_mm_tsa").__scripts.OnEnter(B("hun_mm_tsa"))
-- high armor penetration with the glyph: no Arcane Shot (SimC)
RATINGS[25] = 1200; GLYPHS[1] = 56826; fresh()
StartAutoShot(); AutoShotCast(); startCombat()
DEBUFFS.target = { aura(53338, 200) }; FireEvent("UNIT_AURA", "target")
local k, n = reco(); check(k == "serpent" and has(n, SERP), "opener: Serpent Sting: " .. tostring(k) .. " / " .. n)
DEBUFFS.target = { aura(53338, 200), aura(49001, 15) }; FireEvent("UNIT_AURA", "target")
k = reco(); check(k == "mm_chim", "sting up, Chimera ready: Chimera: " .. tostring(k))
cd(CHIM, 6, 10); k = reco(); check(k == "aimed", "Chimera on cooldown: Aimed: " .. tostring(k))
cd(AIMED, 6, 10); cd(MULTI, 6, 10); k = reco(); check(k == "steady", "Aimed on cooldown, high ArP + glyph: Steady (no Arcane): " .. tostring(k))
local St = M.hunState; check(St.arcaneSimc == false and St.arp == 1200, "SimC Arcane condition false: " .. tostring(St.arcaneSimc))
RATINGS[25] = 300; fresh(); k = reco(); check(k == "arcane", "low ArP: Arcane before Steady: " .. tostring(k))
RATINGS[25] = 1200; GLYPHS[1] = nil; fresh(); k = reco(); check(k == "arcane", "no Glyph of Steady Shot: Arcane: " .. tostring(k))
GLYPHS[1] = 56826; fresh(); k = reco(); check(k == "steady", "glyph again: Steady")
MH.db.profile.hunMmArcane = "always"; k = reco(); check(k == "arcane", "option Arcane always"); MH.db.profile.hunMmArcane = "auto"
-- moving: instants only
MOVING = true; k, n = reco(); check(k == "arcane" and has(n, ARC), "moving: Arcane Shot: " .. tostring(k))
cd(ARC, 4, 6); k, n = reco(); check(k == nil and has(n, M.L("Bewegung - nichts bereit")), "moving, nothing instant: no Steady: " .. tostring(k) .. " / " .. n)
MOVING = nil; k = reco(); check(k == "steady", "standing again: Steady")
-- Chimera within the look-ahead (SimC waits < 0.25 s): already shown
cd(CHIM, 0.2, 10); k = reco(); check(k == "mm_chim", "Chimera ready in 0.2 s: Chimera, not Steady: " .. tostring(k))
cd(CHIM, 6, 10)
-- Kill Shot below 20 %
TARGET_HP = 15; k, n = reco(); check(k == "kill" and has(n, KILL), "target 15 %: Kill Shot: " .. tostring(k))
cd(KILL, 10, 15); k = reco(); check(k == "steady", "Kill Shot on cooldown: Steady")
cd(KILL, nil); TARGET_HP = 25; k = reco(); check(k ~= "kill", "target 25 %: no Kill Shot")
-- interrupt: Silencing Shot urgent
cd(SIL, nil); CASTING.target = { "Frostbolt", 0, 3000000 }; k, n = reco()
check(k == "mm_sil" and st("mm_sil") == "urgent" and has(n, SIL), "target casts: Silencing Shot urgent: " .. tostring(k))
CASTING.target = { "Frostbolt", 0, 3000000, true }; k = reco(); check(k ~= "mm_sil", "not interruptible: no interrupt: " .. tostring(k))
CASTING.target = nil
CHANNELS.target = { "Kanal", 0, 3000000 }; k = reco(); check(k == "mm_sil" and st("mm_sil") == "urgent", "target channels: Kick urgent: " .. tostring(k)); CHANNELS = {}
-- the focus casts (target does not): Kick as an urgent side glow, the rotation stays the main recommendation
-- (Silencing Shot is off the GCD); the note names the focus and Shift
FOCUS = { name = "Caster", hostile = true, guid = "GUID-focus" }; CASTING.focus = { "Furcht", 0, 3000000 }
k, n = reco(); check(k == "steady" and st("mm_sil") == "urgent" and has(n, "Caster") and has(n, "Furcht") and has(n, M.L("Shift")), "focus casts: Steady stays, Kick urgent beside it, Shift note: " .. tostring(k) .. " / " .. tostring(st("mm_sil")) .. " / " .. n)
-- no target: the focus Kick is the main recommendation
NOTARGET = true; FireEvent("PLAYER_TARGET_CHANGED"); k, n = reco(); check(k == "mm_sil" and st("mm_sil") == "urgent" and has(n, "Caster") and has(n, M.L("Shift")), "no target, focus casts: Kick urgent: " .. tostring(k) .. " / " .. n)
NOTARGET = nil; FireEvent("PLAYER_TARGET_CHANGED")
-- the target casts too but is out of range: the focus takes the Kick
RANGE.target = 0; CASTING.target = { "Frostbolt", 0, 3000000 }; k, n = reco()
check(k == "mm_sil" and st("mm_sil") == "urgent" and has(n, "Caster") and has(n, "Furcht") and has(n, M.L("Shift")), "target out of range casts, focus casts: Kick on the focus: " .. tostring(k) .. " / " .. n)
RANGE = {}; CASTING.target = nil
-- out of combat: no focus Kick (a focused caster fighting another group)
INCOMBAT = false; k, n = reco(); check(k ~= "mm_sil" and st("mm_sil") ~= "urgent" and not has(n, "Caster"), "out of combat, focus casts: no Kick: " .. tostring(k) .. " / " .. tostring(st("mm_sil"))); INCOMBAT = true
RANGE.focus = 0; k = reco(); check(k ~= "mm_sil" and st("mm_sil") ~= "urgent", "focus out of range: no Kick: " .. tostring(k)); RANGE = {}
CASTING.focus = { "Furcht", 0, 3000000, true }; k = reco(); check(k ~= "mm_sil" and st("mm_sil") ~= "urgent", "focus spell not interruptible: no Kick: " .. tostring(k))
CASTING.focus = { "Furcht", 0, 3000000 }; FOCUS.hostile = false; k = reco(); check(k ~= "mm_sil" and st("mm_sil") ~= "urgent", "friendly focus: no Kick: " .. tostring(k))
FOCUS.hostile = true; FOCUS.dead = true; k = reco(); check(k ~= "mm_sil" and st("mm_sil") ~= "urgent", "dead focus: no Kick: " .. tostring(k))
FOCUS.dead = nil; CASTING.target = { "Frostbolt", 0, 3000000 }; k, n = reco(); check(k == "mm_sil" and has(n, "Frostbolt") and not has(n, M.L("Shift")), "target and focus cast: the target first: " .. n)
MH.db.profile.hunMmSilencing = "off"; k = reco(); check(k ~= "mm_sil", "option off: no Kick: " .. tostring(k)); MH.db.profile.hunMmSilencing = "damage"
MH.db.profile.hunMmSilencing = "interrupt"; k = reco(); check(k == "mm_sil", "option interrupt only: Kick: " .. tostring(k)); MH.db.profile.hunMmSilencing = "damage"
CASTING.target = nil; MH.db.profile.hunMmSilencing = "off"; reco(); check(M.hunState.focusCast == nil, "option off: the focus cast is not even read"); MH.db.profile.hunMmSilencing = "damage"
FOCUS = nil; CASTING = {}
-- off the GCD: side glows (Silencing as damage, Kill Command, Rapid Fire)
k = reco(); check(k == "steady" and st("mm_sil") == "glow", "Silencing Shot ready: side glow")
cd(KC, nil); cd(RF, nil); k = reco(); check(st("kc") == "glow" and st("rf") == "glow", "Kill Command and Rapid Fire ready: side glow")
MH.db.profile.hunMmSilencing = "interrupt"; k = reco(); check(st("mm_sil") ~= "glow", "Silencing interrupt only: no glow"); MH.db.profile.hunMmSilencing = "damage"
-- Readiness while Rapid Fire runs, after Chimera and Aimed are spent
allCd(); cd(READY, nil); cd(RF, 170, 180); AURAS.player = { aura(61847), aura(19506), aura(3045, 10) }; FireEvent("UNIT_AURA", "player")
cd(CHIM, 8, 10); cd(AIMED, 8, 10); k, n = reco(); check(k == "mm_ready" and has(n, READY), "Rapid Fire up, Chimera/Aimed spent: Readiness: " .. tostring(k))
DEBUFFS.target = { aura(53338, 200), aura(49001, 60) }; FireEvent("UNIT_AURA", "target") -- sting stays up through the checks below
-- (a) Arcane Shot ready too (allowed by the option): Readiness first, it outranks Arcane and Steady
MH.db.profile.hunMmArcane = "always"; cd(ARC, nil); k, n = reco()
check(k == "mm_ready" and has(n, READY), "Rapid Fire up, Chimera/Aimed spent, Arcane ready: Readiness before Arcane: " .. tostring(k))
-- ... but not before a ready Chimera or Kill Shot
cd(CHIM, nil); k = reco(); check(k == "mm_chim", "Chimera ready: Chimera before Readiness: " .. tostring(k)); cd(CHIM, 8, 10)
TARGET_HP = 15; cd(KILL, nil); k = reco(); check(k == "kill", "Kill Shot ready: Kill Shot before Readiness: " .. tostring(k)); TARGET_HP = 100; cd(KILL, 10, 15)
cd(ARC, 4, 6); MH.db.profile.hunMmArcane = "auto"
cd(CHIM, 2, 10); k = reco(); check(k == "steady", "Chimera back soon: no Readiness yet: " .. tostring(k))
AURAS.player = { aura(61847), aura(19506), aura(3045, 2) }; FireEvent("UNIT_AURA", "player")
k = reco(); check(k == "mm_ready", "Rapid Fire ends in 2 s: Readiness: " .. tostring(k))
-- the target dies soon (no boss): no Readiness, the reset would go to waste (Rapid Fire needs >= 12 s, too)
local ttdFn = M.TargetTTD; M.TargetTTD = function() return 5 end
k = reco(); check(k ~= "mm_ready", "target dies in 5 s: no Readiness: " .. tostring(k))
CLASSIFICATION.target = "worldboss"; k = reco(); check(k == "mm_ready", "boss dies in 5 s: Readiness anyway: " .. tostring(k))
CLASSIFICATION.target = nil; M.TargetTTD = ttdFn
-- (b) Readiness not learned: never
KNOWN[23989] = false; k = reco(); check(k ~= "mm_ready", "Readiness not learned: never: " .. tostring(k))
cd(CHIM, 8, 10); k = reco(); check(k ~= "mm_ready", "Readiness not learned, Chimera/Aimed spent: never: " .. tostring(k)); KNOWN = {}
-- (c) Rapid Fire not up: no Readiness
AURAS.player = { aura(61847), aura(19506) }; FireEvent("UNIT_AURA", "player")
k = reco(); check(k == "steady", "Rapid Fire not up: no Readiness")
MH.db.profile.hunMmArcane = "always"; cd(ARC, nil); k = reco(); check(k == "arcane", "Rapid Fire not up, Arcane ready: Arcane, no Readiness: " .. tostring(k)); cd(ARC, 4, 6); MH.db.profile.hunMmArcane = "auto"
-- Rapid Fire up but not from my cooldown (RF ready, e.g. already reset): no Readiness
AURAS.player = { aura(61847), aura(19506), aura(3045, 10) }; FireEvent("UNIT_AURA", "player"); cd(RF, nil)
k = reco(); check(k ~= "mm_ready", "Rapid Fire up, its cooldown already reset: no Readiness: " .. tostring(k))
-- (d) after Readiness (Rapid Fire's cooldown reset, Readiness on cooldown): Rapid Fire again as the side glow
cd(READY, 179, 180); k = reco()
check(k ~= "mm_ready" and st("rf") == "prep", "after Readiness, first Rapid Fire still up: RF blue (next): " .. tostring(st("rf")))
AURAS.player = { aura(61847), aura(19506) }; FireEvent("UNIT_AURA", "player"); k = reco()
check(st("rf") == "glow", "after Readiness, first Rapid Fire over: second Rapid Fire glows: " .. tostring(st("rf")))
cd(RF, 170, 180); cd(READY, nil)
-- AoE: hostile units from the combat log
allCd(); cd(MULTI, nil); cd(AIMED, nil)
for i = 1, 2 do CombatLog("RANGE_DAMAGE", "GUID-player", "Kahuchan", "GUID-mob" .. i, "Mob", 75, S(75), 1, 500, 0, 1) end
k = reco(); check(k == "multi" and M.hunState.enemies == 2, "2 enemies: Multi-Shot instead of Aimed: " .. tostring(k))
for i = 3, 5 do FireEvent("COMBAT_LOG_EVENT_UNFILTERED", GetTime(), "SPELL_DAMAGE", "GUID-mob" .. i, "Mob", 0xa48, "GUID-player", "Kahuchan", 0x511, 1, "Hit", 1, 500) end
k = reco(); check(k == "multi" and M.hunState.enemies == 5, "5 enemies: Multi-Shot first: " .. tostring(k))
cd(MULTI, 6, 10); cd(AIMED, 6, 10); k, n = reco(); check(k == "volley" and has(n, VOLLEY), "5 enemies, Multi on cooldown: Volley: " .. tostring(k))
MOVING = true; k = reco(); check(k ~= "volley", "moving: no Volley"); MOVING = nil
Slash("aoe aus"); k = reco(); check(k ~= "volley" and k ~= "multi" and MH.db.profile.hunMmAoeMode == "off", "/ch aoe aus: single target: " .. tostring(k))
Slash("aoe auto"); Tick(5); upd(); check(M.hunState.enemies == 0 and not M.hunState.aoe, "4 s later: no enemies counted")
-- Hunter's Mark when none is on the target
DEBUFFS.target = { aura(49001, 15) }; FireEvent("UNIT_AURA", "target"); k = reco(); check(k == "mark", "no mark: Hunter's Mark: " .. tostring(k))
DEBUFFS.target = { aura(53338, 200), aura(49001, 15) }; FireEvent("UNIT_AURA", "target")
-- low level: no Steady, Chimera, Aimed, Kill Shot, Readiness learned
allCd(); cd(ARC, nil)
for _, id in ipairs({ 49052, 49051, 34120, 56641, 53209, 61006, 61005, 53351, 23989 }) do KNOWN[id] = false end
for _, id in ipairs({ 49050, 49049, 27065, 20904, 20903, 20902, 20901, 20900, 19434 }) do KNOWN[id] = false end
k = reco(); check(k == "arcane", "without Steady Shot: Arcane as the filler: " .. tostring(k))
cd(ARC, 4, 6); cd(MULTI, nil); k = reco(); check(k == "multi", "without Aimed: Multi-Shot (SimC): " .. tostring(k))
cd(MULTI, 6, 10); k = reco(); check(k == nil, "nothing ready: only Auto Shot")
KNOWN = {}
-- range: too close -> nothing (the shared note)
SPELL_RANGE[S(75)] = 0; k = reco(); check(k == nil, "too close: no shot"); SPELL_RANGE = {}
-- info and debug line, status, options, slash commands
upd(); check(M.KR.info.__text:find("|T", 1, true) ~= nil, "info line with sting/Chimera timers: " .. tostring(M.KR.info.__text))
MH.db.profile.debugMode = true; upd(); check(M.KR.debugInfo.__text:find("mm: chim=", 1, true), "debug line: " .. tostring(M.KR.debugInfo.__text)); MH.db.profile.debugMode = false
local o = opts()
local g = o.args.hunter_mm
check(g ~= nil and g.hidden() == false, "MM option group shown")
for key, a in pairs(g.args) do
  if type(a.name) == "function" then check(type(a.name()) == "string", "option name: " .. key) end
  if type(a.desc) == "function" then check(type(a.desc()) == "string", "option desc: " .. key) end
  if a.values then check(type(a.values()) == "table", "option values: " .. key) end
end
endCombat()
g.args.hunMmTrueshot.set(nil, false); upd(); check(not buffShown("hun_mm_tsa"), "Trueshot Aura entry off"); g.args.hunMmTrueshot.set(nil, true); upd()
check(buffShown("hun_mm_tsa"), "Trueshot Aura entry on again")
local p = MH.db.profile
check(p.hunMmAoeMode == "auto" and p.hunMmMultiCount == 2 and p.hunMmVolleyCount == 4 and p.hunMmArcane == "auto" and p.hunMmSilencing == "damage", "MM defaults")
local before = #OUT
for _, cmd in ipairs({ "treff", "mm", "aoe", "aoe xyz", "aoe auto", "help" }) do Slash(cmd) end
check(#OUT > before + 6, "MM slash commands print")
check(p.hunMmAoeMode == "auto", "aoe auto restored")
hunBase(); RATINGS[25] = nil; GLYPHS[1] = nil; fresh()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "HUN MM_ROTA OK"
'''
MM_PARTS = (("mm_rota", HUNCOMMON + MM_ROTA),)
# ===== END MM block =====

# ===== BEGIN SV block: Survival (Ueberleben) - owned by the SV spec, replace only this block =====
# Survival: buttons and bar, defaults and options, the priority (Kill Shot, Explosive Shot, Black Arrow,
# Serpent Sting, Aimed Shot, Steady Shot), the wait windows, the Steady Shot brake, Lock and Load without
# clipping the Explosive Shot dot (gap filled by an instant, else wait), no Arcane Shot with Explosive Shot,
# moving, AoE toggle, side glows (Rapid Fire, Kill Command), status/info/debug lines.
SV_ROTA = r'''
hunBase()
check(M.activeRota == "sv" and M.HunSpec.sv ~= nil, "SV talents: sv mode: " .. tostring(M.activeRota))
local ES, BA, AIM, SERP, KS, STEADY, MULTI, ARC, LNL = S(60053), S(63672), S(49050), S(49001), S(61006), S(49052), S(49048), S(49045), S(56453)
-- buttons, bar, defaults, options
check(FRAMES.ClassHelperButton_sv_es ~= nil and FRAMES.ClassHelperButton_sv_ba ~= nil, "SV buttons created")
check(macro("sv_es") == "#showtooltip " .. ES .. "\n/cast [@target,harm,nodead] " .. ES, "Explosive Shot macro: " .. macro("sv_es"))
check(macro("sv_ba") == "#showtooltip " .. BA .. "\n/cast [@target,harm,nodead] " .. BA, "Black Arrow macro: " .. macro("sv_ba"))
for _, k in ipairs({ "auto", "mark", "kill", "sv_es", "sv_ba", "serpent", "aimed", "multi", "steady", "arcane", "volley", "kc", "rf", "md", "fd" }) do check(shown(k), "SV bar shows " .. k) end
check(M.ROTA_SETS.sv[4] == "sv_es" and M.ROTA_SETS.sv[5] == "sv_ba", "SV bar order: Kill Shot, Explosive Shot, Black Arrow")
local p = MH.db.profile
check(p.hunSvBuild == "auto" and p.hunSvEsWait == 0.5 and p.hunSvAntiClip == true and p.hunSvAoe == false, "SV defaults")
local o = opts()
check(o.args.hunter_sv.hidden() == false and o.args.hunter_sv.args.hunSvBuild.values().aimed ~= nil, "SV option group shown, build values")
local function cd(name, left, dur) COOLDOWNS[name], COOLDOWN_DURATION[name] = left, dur end
local function tgt(...) DEBUFFS.target = { ... }; FireEvent("UNIT_AURA", "target") end
local function me(...) AURAS.player = { aura(61847), ... }; FireEvent("UNIT_AURA", "player") end
StartAutoShot(); AutoShotCast(); me(); startCombat()
tgt(aura(49001, 12))
-- priority
local k, n = reco(); check(k == "sv_es" and st("sv_es") == "glow", "all ready: Explosive Shot: " .. tostring(k))
cd(ES, 4, 6); k = reco(); check(k == "sv_ba", "Explosive Shot on cooldown: Black Arrow: " .. tostring(k))
cd(BA, 20, 30); tgt(); k = reco(); check(k == "serpent", "Serpent Sting missing: Serpent Sting: " .. tostring(k))
tgt(aura(49001, 12, 0, "raid2")); k = reco(); check(k == "serpent", "another hunter's Serpent Sting: still mine: " .. tostring(k))
tgt(aura(49001, 12)); k = reco(); check(k == "aimed", "Serpent up: Aimed Shot: " .. tostring(k))
cd(AIM, 5, 10); k = reco(); check(k == "steady", "nothing due: Steady Shot: " .. tostring(k))
cd(ARC, 0); k = reco(); check(k ~= "arcane", "never Arcane Shot with Explosive Shot (shared cooldown)")
-- wait windows and the Steady Shot brake (stub Steady Shot: 2.0 s)
cd(ES, 0.3, 6); k, n = reco(); check(k == "sv_es" and st("sv_es") == "prep" and has(n, ES), "Explosive Shot in 0.3 s: wait, blue: " .. tostring(k) .. " " .. n)
cd(ES, 1.0, 6); k, n = reco(); check(k == "sv_es" and st("sv_es") == "prep" and st("steady") ~= "glow", "Explosive Shot in 1.0 s: no Steady Shot (would push it 1.0 s): " .. tostring(k))
cd(ES, 1.6, 6); k = reco(); check(k == "steady", "Explosive Shot in 1.6 s: Steady Shot (pushes it 0.4 s): " .. tostring(k))
cd(ES, 1.0, 6); cd(AIM, nil); k = reco(); check(k == "aimed", "Explosive Shot in 1.0 s, Aimed ready: Aimed Shot: " .. tostring(k))
cd(AIM, 0.2, 10); cd(ES, 4, 6); k = reco(); check(k == "aimed" and st("aimed") == "prep", "Aimed Shot in 0.2 s: wait: " .. tostring(k))
cd(AIM, 5, 10)
p.hunSvEsWait = 0; cd(ES, 0.3, 6); cd(AIM, nil); k = reco(); check(k == "aimed", "wait window 0: Aimed Shot instead of waiting for Explosive Shot: " .. tostring(k)); p.hunSvEsWait = 0.5; cd(AIM, 5, 10)
-- Kill Shot
cd(ES, nil); TARGET_HP = 15; k = reco(); check(k == "kill" and st("kill") == "urgent", "target 15 %: Kill Shot before Explosive Shot: " .. tostring(k))
cd(KS, 0.2, 15); k = reco(); check(k == "kill" and st("kill") == "prep", "Kill Shot in 0.2 s: wait for it: " .. tostring(k))
cd(KS, 5, 15); k = reco(); check(k == "sv_es", "Kill Shot on cooldown: Explosive Shot: " .. tostring(k))
TARGET_HP = 30; cd(KS, nil); k = reco(); check(k ~= "kill", "target 30 %: no Kill Shot")
TARGET_HP = 100
-- Lock and Load: never clip the own Explosive Shot dot
me(aura(56453, 10, 2)); tgt(aura(49001, 12), aura(60053, 1.2)); cd(AIM, nil)
k, n = reco(); check(k == "aimed" and st("sv_es") == "prep" and has(n, AIM), "LnL, own dot ticking: Aimed Shot fills the gap, ES blue: " .. tostring(k) .. " " .. n)
cd(AIM, 5, 10); k, n = reco(); check(k == "sv_es" and st("sv_es") == "prep", "LnL gap without a due instant: wait (no Steady Shot): " .. tostring(k) .. " " .. n)
tgt(aura(49001, 12), aura(60053, 1.2, 0, "raid3")); k, n = reco(); check(k == "sv_es" and st("sv_es") == "urgent" and has(n, "2"), "another hunter's dot does not block, LnL: urgent: " .. tostring(k) .. " " .. n)
check(has(M.KR.info.__text, "LnL 2"), "info line shows LnL: " .. tostring(M.KR.info.__text))
tgt(aura(49001, 12)); FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", ES, "", 1)
k = reco(); check(k ~= "sv_es" or st("sv_es") == "prep", "ES just cast, dot not shown yet: no second one: " .. tostring(k))
Tick(2.1); k = reco(); check(k == "sv_es" and st("sv_es") == "urgent", "2 s later: second LnL Explosive Shot: " .. tostring(k))
me(aura(56453, 0.9, 1)); tgt(aura(49001, 12), aura(60053, 1.2)); k = reco(); check(k == "sv_es", "LnL ends before the dot: shoot anyway (save the charge): " .. tostring(k))
me(aura(56453, 10, 2)); tgt(aura(49001, 12), aura(60053, 1.2)); p.hunSvAntiClip = false
k = reco(); check(k == "sv_es", "anti-clip off: Explosive Shot at once: " .. tostring(k)); p.hunSvAntiClip = true
me(); tgt(aura(49001, 12))
-- leveling without Explosive Shot: Arcane Shot is allowed
for _, id in ipairs({ 60053, 60052, 60051, 53301 }) do KNOWN[id] = false end
cd(BA, 20, 30); cd(AIM, 5, 10); k = reco(); check(k == "arcane", "no Explosive Shot learned: Arcane Shot: " .. tostring(k))
KNOWN = {}
-- moving: instants only
cd(ES, 4, 6); MOVING = true; k, n = reco(); check(k == nil and has(n, M.L("Beim Laufen: nur Sofortsch\195\188sse")), "moving, only Steady possible: nothing: " .. tostring(k) .. " " .. n)
cd(ES, nil); k = reco(); check(k == "sv_es", "moving: Explosive Shot (instant): " .. tostring(k))
MOVING = false
-- build and AoE
cd(ES, 4, 6); cd(AIM, nil); p.hunSvBuild = "multi"; k = reco(); check(k == "multi", "build multi: Multi-Shot: " .. tostring(k)); p.hunSvBuild = "auto"
Slash("aoe an"); check(p.hunSvAoe == true, "/ch aoe an: on")
cd(BA, nil); k = reco(); check(k == "multi", "AoE: Multi-Shot before Black Arrow: " .. tostring(k))
cd(AIM, 5, 10); cd(MULTI, 5, 10); cd(BA, 20, 30); k = reco(); check(k == "volley", "AoE, nothing due: Volley as filler: " .. tostring(k))
Slash("aoe aus"); check(p.hunSvAoe == false, "/ch aoe aus: off")
k = reco(); check(k == "steady", "AoE off: Steady Shot again: " .. tostring(k))
-- side glows: Rapid Fire and Kill Command off the GCD
check(st("rf") == "glow" and st("kc") == "glow", "Rapid Fire and Kill Command ready: glow next to it")
cd(S(3045), 100, 300); cd(S(34026), 30, 60); k = reco(); check(st("rf") ~= "glow" and st("kc") ~= "glow", "on cooldown: no glow")
-- out of range / too close: nothing (shared note)
SPELL_RANGE[S(75)] = 0; k = reco(); check(k == nil, "too close: no shot"); SPELL_RANGE = {}
-- status, debug
local b = #OUT; Slash("jaeger"); check(#OUT >= b + 7, "/ch jaeger with SV lines")
p.debugMode = true; upd(); check(has(M.KR.debugInfo.__text, "sv es="), "debug line with SV fields: " .. tostring(M.KR.debugInfo.__text)); p.debugMode = false
endCombat(); hunBase()
check(#ERRORS == 0, "no Lua errors")
OUT[#OUT + 1] = "HUN SV_ROTA OK"
'''
SV_PARTS = (("sv_rota", HUNCOMMON + SV_ROTA),)
# ===== END SV block =====

CLASS_RUNS = (
    ("PALADIN", "{ 5, 51, 15 }", (("paladin_login", PALADIN_LOGIN), ("pallypower", PALLYPOWER))),
    ("PALADIN", "{ 5, 51, 15 }", (("prot", PROTCOMMON + PROT), ("taunt", PROTCOMMON + TAUNT), ("defensive", PROTCOMMON + DEFENSIVE))),
    ("PALADIN", "{ 5, 11, 55 }", (("retlogin", RETLOGIN), ("ret_rota", RET_ROTA))),
    ("DRUID", "{ 8, 55, 16 }", (("druid_login", DRUID_LOGIN), ("bear_rota", BEARCOMMON + BEAR_ROTA), ("bear_def", BEARCOMMON + BEAR_DEF), ("bear_taunt", BEARCOMMON + BEAR_TAUNT), ("cat_rota", CATCOMMON + CAT_ROTA))),
    ("DRUID", "{ 58, 0, 13 }", (("owl_login", OWL_LOGIN), ("owl_rota", OWLCOMMON + OWL_ROTA), ("owl_stats", OWLCOMMON + OWL_STATS), ("owl_round2", OWLCOMMON + OWL_ROUND2))),
    ("PRIEST", "{ 5, 8, 58 }", (("priest_login", PRIEST_LOGIN), ("pri_rota", PRICOMMON + PRI_ROTA), ("pri_def", PRICOMMON + PRI_DEF))),
    ("WARRIOR", "{ 5, 51, 15 }", (("otherclass", OTHERCLASS),)),
    ("DEATHKNIGHT", "{ 51, 0, 20 }", (("dk_login", DKCOMMON + DK_LOGIN), ("dk_tankcore", DKCOMMON + DK_TANKCORE))),
    ("DEATHKNIGHT", "{ 0, 17, 54 }", (("dk_unholy", DKCOMMON + DK_UNHOLY), ("runes", DKCOMMON + RUNES))),
    ("DEATHKNIGHT", "{ 51, 0, 20 }", (("blood_opener", DKCOMMON + BLOODCOMMON + BLOOD_OPENER), ("blood_rota", DKCOMMON + BLOODCOMMON + BLOOD_ROTA), ("blood_def", DKCOMMON + BLOODCOMMON + BLOOD_DEF))),
    ("DEATHKNIGHT", "{ 0, 17, 54 }", (("unholy_rota", DKCOMMON + UHCOMMON + UNHOLY_ROTA), ("gargoyle", DKCOMMON + UHCOMMON + GARGOYLE), ("unholy_aoe", DKCOMMON + UHCOMMON + UNHOLY_AOE))),
    ("HUNTER", "{ 51, 15, 5 }", (("hunter_login", HUNTER_LOGIN),) + BM_PARTS),
    ("HUNTER", "{ 7, 57, 7 }", MM_PARTS),
    ("HUNTER", "{ 5, 15, 51 }", SV_PARTS),
)

GERMAN = re.compile(r"[äöüßÄÖÜ]|\b(Klick|Linksklick|Rechtsklick|gesetzt|gespeichert|Befehle|Ziel|Hose|Eisblock|Feuerball|Kampf|Lauf|keine?|nach|anzeigen|AUS|AN)\b")

version, files = toc_files()
failed = False
PREFIXES = ("T10LOGIN", "ROWS", "LABEL", "STATUS", "PICKER", "MIGRATION", "COMBATLOG", "OPTIONS", "T9", "THEMES", "FLASK", "ARCANE", "STEAL", "SPELLSTEAL", "FROST", "POTION", "TEARGAS",
            "PALADIN_LOGIN", "PALLYPOWER", "PROT OK", "TAUNT OK", "DEFENSIVE OK", "RETLOGIN", "RET_ROTA", "DRUID_LOGIN", "BEAR_ROTA OK", "BEAR_DEF OK", "BEAR_TAUNT OK", "CAT_ROTA OK", "OWL_LOGIN OK", "OWL_ROTA OK", "OWL_STATS OK", "OWL_ROUND2 OK", "PRIEST_LOGIN", "PRI_ROTA OK", "PRI_DEF OK", "OTHERCLASS", "DK_LOGIN", "DK_UNHOLY", "RUNES OK", "DK_TANKCORE", "BLOOD_OPENER OK", "BLOOD_ROTA OK", "BLOOD_DEF OK", "UNHOLY_ROTA", "GARGOYLE", "UNHOLY_AOE", "HUN", "|cffff7d0aClassHelper v")
AUTOLOG = r'''
-- combat log mode: off never touches it, instance logs inside, a manual log stays on
COMBATLOGGING = false
Slash("combatlog off"); FireEvent("ZONE_CHANGED_NEW_AREA")
check(COMBATLOGGING == false, "combatlog off: not switched on")
Slash("combatlog instance")
check(COMBATLOGGING == false, "combatlog instance: outside stays off")
INSTANCE = { type = "raid", difficulty = 1 }
FireEvent("ZONE_CHANGED_NEW_AREA")
check(COMBATLOGGING == true, "combatlog instance: on in the raid")
FireEvent("PLAYER_ENTERING_WORLD")
check(COMBATLOGGING == true, "combatlog instance: second event does not toggle it off")
INSTANCE = nil
FireEvent("ZONE_CHANGED_NEW_AREA")
check(COMBATLOGGING == false, "combatlog instance: off again after leaving")
COMBATLOGGING = true -- switched on by hand
FireEvent("ZONE_CHANGED_NEW_AREA")
check(COMBATLOGGING == true, "combatlog instance: manual log outside stays on")
COMBATLOGGING = false
Slash("combatlog always"); FireEvent("ZONE_CHANGED_NEW_AREA")
check(COMBATLOGGING == true, "combatlog always: on outside")
Slash("combatlog off")
check(COMBATLOGGING == false, "combatlog off: own log switched off")
check(MH.db.profile.combatLogMode == "off", "combatlog mode saved in the profile")
'''

MAGE_PARTS = (("t10login", T10LOGIN), ("migration", MIGRATION), ("main", SCRIPT), ("combatlog", COMBATLOG), ("options", OPTIONS), ("picker", PICKER), ("t9", T9), ("themes", THEMES), ("flask", FLASK), ("arcane", ARCANE), ("spellsteal", SPELLSTEAL), ("frost", FROST), ("potion", POTION), ("teargas", TEARGAS), ("autolog", AUTOLOG))


def run(loc, label, parts, player_class=None, talents=None, common=""):
    """One login in a fresh Lua state: load the files in TOC order, fire the login events, run the parts."""
    global failed
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    g = lua.globals()
    g.LOCALE, g.ADDON_VERSION = loc, version
    lua.execute(STUB)
    if player_class:
        # the class is read once at login: set it (and the talents) before ADDON_LOADED
        lua.execute(f'PLAYER_CLASS, PLAYER_TALENTS = "{player_class}", {talents}')
    else:
        # SavedVariables as the client provides them before ADDON_LOADED
        legacy = lua.execute(LEGACY)
        if loc == "deDE": g.ClassHelperLegacyDB = legacy
        else: g.ClassHelperDB = legacy  # variant: per-character file was not renamed
    for f in files:
        g.LoadAddonFile(open(f, encoding="utf-8-sig").read(), os.path.relpath(f, ROOT), "ClassHelper")
    g.FireEvent("ADDON_LOADED", "ClassHelper")
    g.LOGGEDIN = True
    g.FireEvent("PLAYER_LOGIN")
    g.FireEvent("PLAYER_ENTERING_WORLD")
    try:
        for name, part in parts:
            lua.execute(COMMON + common + part)
    except Exception as e:
        failed = True
        print(f"!!!!! {loc} {label} scenario '{name}' failed: {e}")
    out = list(g.OUT.values())
    for l in out:
        if l.startswith(PREFIXES): print("  " + l)
    errors = list(g.ERRORS.values())
    for e in errors: print("  LUA ERROR:", e)
    failed = failed or bool(errors)
    print(f"===== {loc} {label}: {len(files)} files, {len(out)} output lines, {len(errors)} Lua errors, unknown globals: {sorted(g.MISSING.keys())}")
    if loc == "enUS":
        bad = [l for l in out if GERMAN.search(l)]
        print("  German-looking lines in English output:", len(bad))
        for l in bad: print("    ", l)
    if "-v" in sys.argv:
        frames = g.FRAMES
        for k in sorted(k for k in frames.keys() if isinstance(k, str)):
            mt = frames[k]["__attr"]["macrotext"]
            if mt: print("  MACRO", k, "->", mt.replace(chr(10), " | "))
        for l in out: print("   ", l)


for loc in ("deDE", "enUS"):
    run(loc, "MAGE", MAGE_PARTS)
    for cls, talents, parts in CLASS_RUNS:
        run(loc, cls + " " + talents, parts, cls, talents, CLASSCOMMON)
sys.exit(1 if failed else 0)
