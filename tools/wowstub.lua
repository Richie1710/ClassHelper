-- Minimal WoW 3.3.5 API stub for smoke-testing ClassHelper (incl. its embedded Ace3) outside the game.
-- Globals provided by the Python driver: LOCALE ("deDE"/"enUS"), ADDON_VERSION; it then calls
-- LoadAddonFile() for every file in TOC order and FireEvent("ADDON_LOADED"/"PLAYER_LOGIN").
OUT = {}
MISSING = {}
local now = 1000
function SetNow(t) now = t end

local SPELLS = {
  [44457]={"Lebende Bombe","Living Bomb"}, [42891]={"Pyroschlag","Pyroblast"},
  [42833]={"Feuerball","Fireball"}, [42832]={"Feuerball","Fireball"}, [133]={"Feuerball","Fireball"},
  [55360]={"Lebende Bombe","Living Bomb"}, [55362]={"Lebende Bombe","Living Bomb"}, [42873]={"Feuerschlag","Fire Blast"},
  [11129]={"Ein\195\164schern","Combustion"}, [55342]={"Spiegelbild","Mirror Image"},
  [45438]={"Eisblock","Ice Block"}, [2139]={"Gegenzauber","Counterspell"},
  [66]={"Unsichtbarkeit","Invisibility"}, [43046]={"Gl\195\188hende R\195\188stung","Molten Armor"},
  [43002]={"Arkane Brillanz","Arcane Brilliance"}, [54646]={"Fokusmagie","Focus Magic"},
  [69195]={"Stechende Seuche","Pungent Blight"}, [32182]={"Heldentum","Heroism"},
  [57399]={"Gut gen\195\164hrt","Well Fed"}, [54758]={"Hypergeschwindigkeitsbeschleunigung","Hyperspeed Acceleration"},
  [48263]={"Frostpr\195\164senz","Frost Presence"}, [9634]={"Terrorb\195\164rengestalt","Dire Bear Form"}, [5487]={"B\195\164rengestalt","Bear Form"},
  -- Arcane; cost/cast as GetSpellInfo returns them in 3.3.5 (4th and 7th value)
  [42897]={"Arkanschlag","Arcane Blast", cost=229, cast=2500}, [36032]={"Arkanschlag","Arcane Blast"},
  [42846]={"Arkane Geschosse","Arcane Missiles"}, [44781]={"Arkanbeschuss","Arcane Barrage"},
  [12042]={"Arkane Macht","Arcane Power"}, [12043]={"Geistesgegenwart","Presence of Mind"},
  [12472]={"Eisige Adern","Icy Veins"}, [12051]={"Hervorrufung","Evocation"}, [44401]={"Geschosssalve","Missile Barrage"},
  [30449]={"Zauberraub","Spellsteal"},
  -- Frost
  [42842]={"Frostblitz","Frostbolt"}, [42914]={"Eislanze","Ice Lance"}, [44572]={"Tiefk\195\188hlen","Deep Freeze"},
  [47610]={"Frostfeuerblitz","Frostfire Bolt"}, [11958]={"K\195\164lteeinbruch","Cold Snap"},
  [31687]={"Wasserelementar beschw\195\182ren","Summon Water Elemental"}, [74396]={"Eisige Finger","Fingers of Frost"},
  [44544]={"Eisige Finger","Fingers of Frost"}, [57761]={"Feuerball!","Fireball!"}, [42917]={"Frostnova","Frost Nova"},
  [33395]={"Einfrieren","Freeze"},
  -- Potion use spells (buffs, Runic Mana has none)
  [53908]={"Geschwindigkeit","Speed"}, [53909]={"Wilde Magie","Wild Magic"},
  [53762]={"Unzerst\195\182rbar","Indestructible"}, [43186]={"Mana wiederherstellen","Restore Mana"},
  -- Professor Putricide: Tear Gas cast and stun
  [71617]={"Tr\195\164nengas","Tear Gas"}, [71615]={"Tr\195\164nengas","Tear Gas"},
  [41425]={"Unterk\195\188hlung","Hypothermia"},
  -- Paladin (all ranks share the name, like the client)
  [25780]={"Zorn der Gerechtigkeit","Righteous Fury"},
  [20164]={"Siegel der Gerechtigkeit","Seal of Justice"}, [20165]={"Siegel des Lichts","Seal of Light"},
  [20166]={"Siegel der Weisheit","Seal of Wisdom"}, [21084]={"Siegel der Rechtschaffenheit","Seal of Righteousness"},
  [53720]={"Siegel des M\195\164rtyrers","Seal of the Martyr"}, [31801]={"Siegel der Vergeltung","Seal of Vengeance"},
  [20375]={"Siegel des Befehls","Seal of Command"}, [53736]={"Siegel der Verderbnis","Seal of Corruption"},
  [31892]={"Siegel des Blutes","Seal of Blood"},
  [465]={"Aura der Hingabe","Devotion Aura"}, [48942]={"Aura der Hingabe","Devotion Aura"},
  [7294]={"Aura der Vergeltung","Retribution Aura"}, [54043]={"Aura der Vergeltung","Retribution Aura"},
  [19746]={"Aura der Konzentration","Concentration Aura"}, [19876]={"Aura des Schattenwiderstands","Shadow Resistance Aura"},
  [19888]={"Aura des Frostwiderstands","Frost Resistance Aura"}, [19891]={"Aura des Feuerwiderstands","Fire Resistance Aura"},
  [32223]={"Aura des Kreuzfahrers","Crusader Aura"},
  [19742]={"Segen der Weisheit","Blessing of Wisdom"}, [48936]={"Segen der Weisheit","Blessing of Wisdom"},
  [25894]={"Gro\195\159er Segen der Weisheit","Greater Blessing of Wisdom"}, [48938]={"Gro\195\159er Segen der Weisheit","Greater Blessing of Wisdom"},
  [19740]={"Segen der Macht","Blessing of Might"}, [48932]={"Segen der Macht","Blessing of Might"},
  [25782]={"Gro\195\159er Segen der Macht","Greater Blessing of Might"}, [48934]={"Gro\195\159er Segen der Macht","Greater Blessing of Might"},
  [20217]={"Segen der K\195\182nige","Blessing of Kings"}, [25898]={"Gro\195\159er Segen der K\195\182nige","Greater Blessing of Kings"},
  [20911]={"Segen des Refugiums","Blessing of Sanctuary"}, [25899]={"Gro\195\159er Segen des Refugiums","Greater Blessing of Sanctuary"},
  [62124]={"Hand der Abrechnung","Hand of Reckoning"}, [31789]={"Rechtschaffene Verteidigung","Righteous Defense"},
  [498]={"G\195\182ttlicher Schutz","Divine Protection"}, [642]={"Gottesschild","Divine Shield"},
  [48788]={"Handauflegung","Lay on Hands"}, [25771]={"Vorahnung","Forbearance"},
  [48952]={"Heiliger Schild","Holy Shield"}, [54428]={"G\195\182ttliche Bitte","Divine Plea"},
  [53595]={"Hammer der Rechtschaffenen","Hammer of the Righteous"}, [48819]={"Weihe","Consecration"},
  [61411]={"Schild der Rechtschaffenheit","Shield of Righteousness"}, [48806]={"Hammer des Zorns","Hammer of Wrath"},
  [48827]={"Schild des R\195\164chers","Avenger's Shield"},
  [53408]={"Richturteil der Weisheit","Judgement of Wisdom"}, [20271]={"Richturteil des Lichts","Judgement of Light"},
  [31884]={"Zornige Vergeltung","Avenging Wrath"}, [35395]={"Kreuzfahrersto\195\159","Crusader Strike"},
  [53385]={"G\195\182ttlicher Sturm","Divine Storm"}, [48801]={"Exorzismus","Exorcism"}, [48817]={"Heiliger Zorn","Holy Wrath"},
  [59578]={"Die Kunst des Krieges","The Art of War"}, [53489]={"Die Kunst des Krieges","The Art of War"},
  [61987]={"Zornige Vergeltung","Avenging Wrath Marker"}, -- hidden marker (German name unknown)
  [53758]={"Fl\195\164schchen des Steinbluts","Flask of Stoneblood"}, [53760]={"Fl\195\164schchen des endlosen Zorns","Flask of Endless Rage"},
  [66233]={"Unerm\195\188dlicher Verteidiger","Ardent Defender"},
  [72586]={"Segen der vergessenen K\195\182nige","Blessing of Forgotten Kings"},
  -- boss mechanics for the Protection taunt/defensive rules (one rank each is enough for names)
  [71204]={"Ber\195\188hrung der Bedeutungslosigkeit","Touch of Insignificance"}, [72410]={"Blutrune","Rune of Blood"},
  [72219]={"Magenbl\195\164hung","Gastric Bloat"}, [72553]={"Magenbl\195\164hung","Gastric Bloat"},
  [72451]={"Mutierte Seuche","Mutated Plague"}, [70127]={"Mystischer Puffer","Mystic Buffet"}, [72528]={"Mystischer Puffer","Mystic Buffet"},
  [66331]={"Pf\195\164hlen","Impale"}, [67477]={"Pf\195\164hlen","Impale"}, [69409]={"Seelenernter","Soul Reaper"},
  [72737]={"Raserei","Frenzy"}, [69166]={"Eingeatmete Seuche","Inhaled Blight"}, [66330]={"Wankendes Stampfen","Staggering Stomp"},
  -- Druid (bear): every rank shares the name, like the client
  [768]={"Katzengestalt","Cat Form"},
  [48564]={"Zerfleischen (B\195\164r)","Mangle (Bear)"}, [33987]={"Zerfleischen (B\195\164r)","Mangle (Bear)"}, [33986]={"Zerfleischen (B\195\164r)","Mangle (Bear)"}, [33878]={"Zerfleischen (B\195\164r)","Mangle (Bear)"},
  [33876]={"Zerfleischen (Katze)","Mangle (Cat)"}, [33917]={"Zerfleischen","Mangle"}, [46857]={"Trauma","Trauma"}, [46856]={"Trauma","Trauma"},
  [48568]={"Aufschlitzen","Lacerate"}, [48567]={"Aufschlitzen","Lacerate"}, [33745]={"Aufschlitzen","Lacerate"},
  [48480]={"Zermalmen","Maul"}, [48479]={"Zermalmen","Maul"}, [26996]={"Zermalmen","Maul"},
  [48562]={"Prankenhieb (B\195\164r)","Swipe (Bear)"}, [48561]={"Prankenhieb (B\195\164r)","Swipe (Bear)"}, [26997]={"Prankenhieb (B\195\164r)","Swipe (Bear)"},
  [16857]={"Feenfeuer (Wildes)","Faerie Fire (Feral)"}, [770]={"Feenfeuer","Faerie Fire"},
  [6795]={"Knurren","Growl"}, [5209]={"Herausforderndes Gebr\195\188ll","Challenging Roar"}, [50334]={"Berserker","Berserk"},
  [22812]={"Baumrinde","Barkskin"}, [61336]={"\195\156berlebensinstinkte","Survival Instincts"}, [22842]={"Rasende Regeneration","Frenzied Regeneration"},
  [5229]={"Wutanfall","Enrage"}, [8983]={"Hieb","Bash"},
  -- Druid (cat): every rank shares the name, like the client
  [48566]={"Zerfleischen (Katze)","Mangle (Cat)"}, [48565]={"Zerfleischen (Katze)","Mangle (Cat)"},
  [48572]={"Schreddern","Shred"}, [48571]={"Schreddern","Shred"}, [48574]={"Krallenhieb","Rake"}, [48573]={"Krallenhieb","Rake"},
  [49800]={"Zerfetzen","Rip"}, [49799]={"Zerfetzen","Rip"}, [48577]={"Wilder Biss","Ferocious Bite"},
  [52610]={"Wildes Br\195\188llen","Savage Roar"}, [50213]={"Tigerfuror","Tiger's Fury"}, [50212]={"Tigerfuror","Tiger's Fury"},
  [62078]={"Prankenhieb (Katze)","Swipe (Cat)"}, [49802]={"Verst\195\188mmeln","Maim"}, [16870]={"Freizaubern","Clearcasting"},
  [48469]={"Mal der Wildnis","Mark of the Wild"}, [48470]={"Gabe der Wildnis","Gift of the Wild"},
  -- Druid (owl / Balance): every rank shares the name; cast = ms as GetSpellInfo returns them (CAST_MS overrides, haste-adjusted in the client)
  [24858]={"Mondkingestalt","Moonkin Form"}, [33891]={"Baum des Lebens","Tree of Life"},
  [48461]={"Zorn","Wrath", cast=1200}, [5176]={"Zorn","Wrath", cast=1200},
  [48465]={"Sternenfeuer","Starfire", cast=2400}, [2912]={"Sternenfeuer","Starfire", cast=2400},
  [48463]={"Mondfeuer","Moonfire"}, [8921]={"Mondfeuer","Moonfire"},
  [48468]={"Insektenschwarm","Insect Swarm"}, [5570]={"Insektenschwarm","Insect Swarm"},
  [53201]={"Sternenregen","Starfall"}, [48505]={"Sternenregen","Starfall"},
  [33831]={"Naturgewalt","Force of Nature"}, [61384]={"Taifun","Typhoon"}, [50516]={"Taifun","Typhoon"},
  [48467]={"Hurrikan","Hurricane"}, [16914]={"Hurrikan","Hurricane"}, [29166]={"Innervieren","Innervate"},
  [48517]={"Finsternis (Sonne)","Eclipse (Solar)"}, [48518]={"Finsternis (Mond)","Eclipse (Lunar)"},
  [48516]={"Finsternis","Eclipse"}, [33592]={"Gleichgewicht der Kr\195\164fte","Balance of Power"},
  [33600]={"Verbessertes Feenfeuer","Improved Faerie Fire"}, [16880]={"Anmut der Natur","Nature's Grace"},
  [6562]={"Heldenhafte Pr\195\164senz","Heroic Presence"},
  [69649]={"Frostatem","Frost Breath"},
  -- Death Knight (max ranks; rank 1 talent spells for talent names)
  [49909]={"Eisige Ber\195\188hrung","Icy Touch"}, [49921]={"Seuchenhieb","Plague Strike"}, [49924]={"Todessto\195\159","Death Strike"},
  [55262]={"Herzsto\195\159","Heart Strike"}, [49930]={"Blutsto\195\159","Blood Strike"}, [50842]={"Pestilenz","Pestilence"},
  [49941]={"Siedendes Blut","Blood Boil"}, [49938]={"Tod und Verfall","Death and Decay"}, [55271]={"Gei\195\159elsto\195\159","Scourge Strike"},
  [42650]={"Armee der Toten","Army of the Dead"}, [55233]={"Vampirblut","Vampiric Blood"}, [48982]={"Runenzapfer","Rune Tap"},
  [49005]={"Mal des Blutes","Mark of Blood"}, [49895]={"Todesmantel","Death Coil"}, [56815]={"Runenschlag","Rune Strike"},
  [48792]={"Eisige Gegenwehr","Icebound Fortitude"}, [48707]={"Antimagische H\195\188lle","Anti-Magic Shell"},
  [49028]={"Tanzende Runenwaffe","Dancing Rune Weapon"}, [49206]={"Gargoyle beschw\195\182ren","Summon Gargoyle"},
  [57623]={"Horn des Winters","Horn of Winter"}, [45529]={"Blutzapfer","Blood Tap"}, [47568]={"Runenwaffe erm\195\164chtigen","Empower Rune Weapon"},
  [56222]={"Dunkler Befehl","Dark Command"}, [49576]={"Todesgriff","Death Grip"}, [49222]={"Knochenschild","Bone Shield"},
  [46584]={"Totenerweckung","Raise Dead"}, [63560]={"Ghulraserei","Ghoul Frenzy"}, [48743]={"Todespakt","Death Pact"},
  [48266]={"Blutpr\195\164senz","Blood Presence"}, [48265]={"Unheilige Pr\195\164senz","Unholy Presence"},
  [55095]={"Frostfieber","Frost Fever"}, [55078]={"Blutseuche","Blood Plague"}, [58646]={"St\195\164rke der Erde","Strength of Earth"},
  [63334]={"Glyphe der Krankheit","Glyph of Disease"}, [49208]={"Ernte","Reaping"}, [66799]={"Verw\195\188stung","Desolation"},
  [63583]={"Verw\195\188stung","Desolation"}, [66803]={"Verw\195\188stung","Desolation"}, [2825]={"Kampfrausch","Bloodlust"},
  [71401]={"Eisiger Zorn","Icy Rage"},
  [71492]={"Geschwindigkeit der Vrykul","Speed of the Vrykul"}, [71560]={"Geschwindigkeit der Vrykul","Speed of the Vrykul"},
  [53344]={"Rune des gefallenen Kreuzfahrers","Rune of the Fallen Crusader"}, [53341]={"Rune des Cinderglacier","Rune of Cinderglacier"},
  [53343]={"Rune des Razorice","Rune of Razorice"}, [62158]={"Rune des Steinhautgargoyles","Rune of the Stoneskin Gargoyle"},
  [70164]={"Rune des nerubischen Panzers","Rune of the Nerubian Carapace"},
  [49182]={"Klingenbarriere","Blade Barrier"}, -- Blood talent (rank 1 spell = talent name)
}
-- Priest (shadow): every rank shares the name, like the client; cast = cast time in ms (7th value)
do
  local R = {
    { "Schattengestalt", "Shadowform", { 15473 } },
    { "Inneres Feuer", "Inner Fire", { 48168, 48040, 25431, 10952, 10951, 1006, 602, 7128, 588 } },
    { "Machtwort: Seelenst\195\164rke", "Power Word: Fortitude", { 48161, 25389, 10938, 10937, 2791, 1245, 1244, 1243 } },
    { "Gebet der Seelenst\195\164rke", "Prayer of Fortitude", { 48162, 25392, 21564, 21562 } },
    { "Vampirumarmung", "Vampiric Embrace", { 15286 } },
    { "Schattengeist", "Shadowfiend", { 34433 } },
    { "Vampirber\195\188hrung", "Vampiric Touch", { 48160, 48159, 34917, 34916, 34914 }, 1500 },
    { "Schattenwort: Schmerz", "Shadow Word: Pain", { 48125, 48124, 25368, 25367, 10894, 10893, 10892, 2767, 992, 970, 594, 589 } },
    { "Verschlingende Seuche", "Devouring Plague", { 48300, 48299, 25467, 19280, 19279, 19278, 19277, 19276, 2944 } },
    { "Gedankenschlag", "Mind Blast", { 48127, 48126, 25375, 25372, 10947, 10946, 10945, 8106, 8105, 8104, 8103, 8102, 8092 }, 1500 },
    { "Schattenwort: Tod", "Shadow Word: Death", { 48158, 48157, 32996, 32379 } },
    { "Gedankenschinden", "Mind Flay", { 48156, 48155, 25387, 18807, 17314, 17313, 17312, 17311, 15407 } },
    { "Gedankenexplosion", "Mind Sear", { 53023, 48045 } },
    { "Dispersion", "Dispersion", { 47585 } },
    { "Machtwort: Schild", "Power Word: Shield", { 48066, 48065, 25218, 25217, 10901, 10900, 10899, 10898, 6066, 6065, 3747, 600, 592, 17 } },
    { "Verblassen", "Fade", { 25429, 10942, 10941, 9592, 9579, 9578, 586 } },
    { "Stille", "Silence", { 15487 } },
    { "Hymne der Hoffnung", "Hymn of Hope", { 64901 } },
    { "Gesch\195\164chte Seele", "Weakened Soul", { 6788 } },
    { "Schattenwebung", "Shadow Weaving", { 15258, 15257, 15331, 15332 } },
  }
  for _, e in ipairs(R) do for _, id in ipairs(e[3]) do SPELLS[id] = { e[1], e[2], cast = e[4] } end end
end
-- Hunter (all three specs, pet and auras): every rank shares the name; cast = cast time in ms
do
  local R = {
    { "Automatischer Schuss", "Auto Shot", { 75 } },
    { "Zuverl\195\164ssiger Schuss", "Steady Shot", { 49052, 49051, 34120, 56641 }, 2000 },
    { "Mal des J\195\164gers", "Hunter's Mark", { 53338, 14325, 14324, 14323, 1130 } },
    { "Schlangenbiss", "Serpent Sting", { 49001, 49000, 27016, 25295, 13555, 13554, 13553, 13552, 13551, 13550, 13549, 1978 } },
    { "Arkaner Schuss", "Arcane Shot", { 49045, 49044, 27019, 14287, 14286, 14285, 14284, 14283, 14282, 14281, 3044 } },
    { "Mehrfachschuss", "Multi-Shot", { 49048, 49047, 27021, 25294, 14290, 14289, 14288, 2643 }, 500 },
    { "Gezielter Schuss", "Aimed Shot", { 49050, 49049, 27065, 20904, 20903, 20902, 20901, 20900, 19434 } },
    { "T\195\182dlicher Schuss", "Kill Shot", { 61006, 61005, 53351 } },
    { "Befehl zum T\195\182ten", "Kill Command", { 34026, 34027 } },
    { "Salve", "Volley", { 58434, 58431, 27022, 14295, 14294, 1510 } },
    { "Sprengfalle", "Explosive Trap", { 49067, 49066, 27025, 14317, 14316, 13813 } },
    { "Sprengfalle", "Explosive Trap Effect", { 49065 } },
    { "Feuerbrandfalle", "Immolation Trap", { 49056, 49055 } },
    { "Schnellfeuer", "Rapid Fire", { 3045 } },
    { "Irref\195\188hrung", "Misdirection", { 34477, 35079 } },
    { "Totstellen", "Feign Death", { 5384 } },
    { "Raptorsto\195\159", "Raptor Strike", { 48996, 48995, 27014, 14266, 14265, 14264, 14263, 14262, 14261, 14260, 2973 } },
    { "R\195\188ckzug", "Disengage", { 781 } },
    { "Abschreckung", "Deterrence", { 19263 } },
    { "Aspekt des Drachenfalken", "Aspect of the Dragonhawk", { 61847, 61846 } },
    { "Aspekt des Falken", "Aspect of the Hawk", { 27044, 25296, 14322, 14321, 14320, 14319, 14318, 13165 } },
    { "Aspekt der Viper", "Aspect of the Viper", { 34074 } },
    { "Aspekt des Geparden", "Aspect of the Cheetah", { 5118 } },
    { "Aspekt des Rudels", "Aspect of the Pack", { 13159 } },
    { "Aspekt des Affen", "Aspect of the Monkey", { 13163 } },
    { "Aspekt des Wildtiers", "Aspect of the Beast", { 13161 } },
    { "Aspekt der Wildnis", "Aspect of the Wild", { 49071, 27045, 20190, 20043 } },
    { "Aura des Volltreffers", "Trueshot Aura", { 19506 } },
    { "Tier rufen", "Call Pet", { 883 } },
    { "Tier wiederbeleben", "Revive Pet", { 982 }, 10000 },
    { "Tier heilen", "Mend Pet", { 48990, 48989, 27046, 13544, 13543, 13542, 3662, 3661, 3111, 136 } },
    { "Tier f\195\188ttern", "Feed Pet", { 6991 } },
    { "Tier freigeben", "Dismiss Pet", { 2641 }, 5000 },
    -- Marksmanship
    { "Schim\195\164renschuss", "Chimera Shot", { 53209 } },
    { "Bereitschaft", "Readiness", { 23989 } },
    { "Unterdr\195\188ckender Schuss", "Silencing Shot", { 34490 } },
    { "Verbesserter zuverl\195\164ssiger Schuss", "Improved Steady Shot", { 53220 } },
    { "Scharfsch\195\188tzentraining", "Sniper Training", { 64420, 64419, 64418 } },
    { "Schnelle Sch\195\188sse", "Quick Shots", { 6150 } },
    -- Beast Mastery (incl. pet abilities and auras)
    { "Zorn des Wildtiers", "Bestial Wrath", { 19574 } },
    { "Das Biest in dir", "The Beast Within", { 34471 } },
    { "Einsch\195\188chterung", "Intimidation", { 19577 } },
    { "Ruf der Wildnis", "Call of the Wild", { 53434 } },
    { "Tollwut", "Rabid", { 53401 } },
    { "W\195\188tendes Geheul", "Furious Howl", { 64495 } },
    { "Bei\195\159en", "Bite", { 52474 } },
    { "Klaue", "Claw", { 52472 } },
    { "Raserei", "Frenzy Effect", { 19615 } },
    { "Kobrast\195\182\195\159e", "Cobra Strikes", { 53257 } },
    { "Wilde Inspiration", "Ferocious Inspiration", { 75447 } },
    { "Die Herde ausd\195\188nnen", "Culling the Herd", { 70893 } },
    -- Survival
    { "Explosivschuss", "Explosive Shot", { 60053, 60052, 60051, 53301 } },
    { "Schwarzer Pfeil", "Black Arrow", { 63672, 63671, 63670, 63669, 63668, 3674 } },
    { "Sichern und Laden", "Lock and Load", { 56453 } },
    { "Schwachstelle aufdecken", "Expose Weakness", { 34501 } },
    { "Wyvernstich", "Wyvern Sting", { 49012 } },
    { "Schw\195\164che ausnutzen", "Exploit Weakness", { 70728 } },
    { "Stachel", "Stinger", { 71007 } },
  }
  for _, e in ipairs(R) do for _, id in ipairs(e[3]) do SPELLS[id] = { e[1], e[2], cast = e[4] } end end
end
-- Scenarios add spells the stub doesn't know yet (talent names, procs) without editing this file:
-- AddSpell(id, "Deutsch", "English"[, castMs])
function AddSpell(id, de, en, castMs) SPELLS[id] = { de, en, cast = castMs } end
function GetLocale() return LOCALE end
CAST_MS = {} -- CAST_MS[spellId] = cast time in ms (the client's value includes haste)
function GetSpellInfo(x)
  if type(x) == "number" then
    local s = SPELLS[x]; if not s then return nil end
    return (LOCALE == "deDE") and s[1] or s[2], nil, "Interface\\Icons\\spell" .. x, s.cost or 0, false, 0, CAST_MS[x] or s.cast or 0
  end
  return x, nil, "Interface\\Icons\\byname"
end
function GetItemInfo() return nil end           -- items not cached
function GetItemIcon(id) return "Interface\\Icons\\item" .. id end
function GetTime() return now end
-- COOLDOWNS[spell name] / ITEM_COOLDOWNS[item ID] = seconds left (set by the test; GetTime() moves on)
COOLDOWNS, ITEM_COOLDOWNS = {}, {}
-- COOLDOWN_DURATION[spell name] = full cooldown (optional): then a short rest isn't mistaken for the GCD
COOLDOWN_DURATION = {}
local function cd(left, dur)
  if left and left > 0 then dur = math.max(dur or left, left); return now - (dur - left), dur, 1 end
  return 0, 0, 1
end
function GetSpellCooldown(name) return cd(COOLDOWNS[name], COOLDOWN_DURATION[name]) end
function GetItemCooldown(id) return cd(ITEM_COOLDOWNS[id]) end
-- KNOWN[spellId] = false makes a spell unknown (default: every spell is known)
KNOWN = {}
function IsSpellKnown(id) return KNOWN[id] ~= false end
-- SLOT_COOLDOWNS[slot] = seconds left on an equipped item; ITEM_USE[itemId] = name of its use effect
SLOT_COOLDOWNS, ITEM_USE = {}, {}
function GetInventoryItemCooldown(unit, slot) return cd(SLOT_COOLDOWNS[slot]) end
function GetItemSpell(id) return ITEM_USE[id] end
function GetManaRegen() return 0, 0 end      -- base, in combat (mana per second)
function GetAddOnMetadata(a, k) if k == "Version" then return ADDON_VERSION end end
function print(...)
  local t = {}
  for i = 1, select("#", ...) do t[#t+1] = tostring((select(i, ...))) end
  OUT[#OUT+1] = table.concat(t, " ")
end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function date() return "12:00:00" end

-- WoW's Lua globals / helpers used by Ace3
format, strfind, strlower, strupper, strsub, strlen, strrep, gsub, strmatch, strbyte, strchar =
  string.format, string.find, string.lower, string.upper, string.sub, string.len, string.rep, string.gsub, string.match, string.byte, string.char
tremove, tconcat, sort = table.remove, table.concat, table.sort
floor, ceil, min, max, abs, mod = math.floor, math.ceil, math.min, math.max, math.abs, math.fmod
function strtrim(s) return (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) end
function strsplit(sep, s, limit)
  local out, pos = {}, 1
  while true do
    if limit and #out == limit - 1 then out[#out+1] = s:sub(pos); break end
    local a, b = s:find(sep, pos, true)
    if not a then out[#out+1] = s:sub(pos); break end
    out[#out+1] = s:sub(pos, a - 1); pos = b + 1
  end
  return unpack(out)
end
function strjoin(sep, ...) return table.concat({ ... }, sep) end
function tostringall(...) local t = { ... }; for i = 1, select("#", ...) do t[i] = tostring(t[i]) end; return unpack(t, 1, select("#", ...)) end
-- Ace calls addon code through xpcall(..., geterrorhandler()); collect those errors for the test.
ERRORS = {}
local errorhandler = function(e) ERRORS[#ERRORS+1] = tostring(e) .. "\n" .. debug.traceback("", 2); return e end
function geterrorhandler() return errorhandler end
function seterrorhandler(f) errorhandler = f end
function hooksecurefunc(a, b, c)
  local t, name, hook = _G, a, b
  if type(a) == "table" then t, name, hook = a, b, c end
  local orig = t[name]
  t[name] = function(...) local r = { orig(...) }; hook(...); return unpack(r) end
end
function securecall(f, ...) if type(f) == "string" then f = _G[f] end return f(...) end
function issecurevariable() return false end
function debugstack() return "" end
LOGGEDIN = false
function IsLoggedIn() return LOGGEDIN end
function GetRealmName() return "Rising-Gods" end
function UnitRace() return "Gnom", RACE or "Gnome" end
function UnitFactionGroup() if FACTION == "Horde" then return "Horde", "Horde" end return "Alliance", "Allianz" end
function GetScreenWidth() return 1920 end
function GetScreenHeight() return 1080 end
function GetCursorPosition() return 0, 0 end
function PlaySound() end
function GetCVar() return nil end
function InterfaceOptions_AddCategory(f) OPTIONS_CATEGORIES = (OPTIONS_CATEGORIES or 0) + 1 end
function InterfaceOptionsFrame_OpenToCategory(f) OPTIONS_OPENED = f end
DEFAULT_CHAT_FRAME = { AddMessage = function(self, m) OUT[#OUT+1] = tostring(m) end }
ChatFrame1 = DEFAULT_CHAT_FRAME

-- Raid roster for tests: RAID[i] = {name=, class=, talents={a,b,c}, online=, dead=, range=}.
-- RAID[1] should be the player ("Kahuchan"). Empty = solo.
RAID = {}
PLAYER_IS_DEAD = false -- the player dead (UnitIsDeadOrGhost("player"))
local function raidEntry(u)
  if u == "player" then return { name = "Kahuchan", class = PLAYER_CLASS or "MAGE", dead = PLAYER_IS_DEAD == true } end
  -- the boss's target: TARGETTARGET / BOSSES.bossN.target = a RAID entry (or { name = "Kahuchan" } = me)
  if u == "targettarget" then return TARGETTARGET end
  local b = type(u) == "string" and u:match("^(boss%d)target$")
  if b then return BOSSES[b] and BOSSES[b].target end
  local i = type(u) == "string" and tonumber(u:match("^raid(%d+)$"))
  if i then return RAID[i] end
end

AURAS = { player = {} }   -- AURAS[unit] = { {name, count, expires, spellId, casterUnit}, ... }
function UnitBuff(unit, i)
  local a = AURAS[unit] and AURAS[unit][i]
  if not a then return nil end
  return a[1], nil, "icon", a[2] or 0, nil, a[7] or 10, a[3] or (now + 10), a[5] or "player", nil, nil, a[4]
end
DEBUFFS = { player = {} } -- same format as AURAS
function UnitDebuff(unit, i)
  local a = DEBUFFS[unit] and DEBUFFS[unit][i]
  if not a then return nil end
  return a[1], nil, "icon", a[2] or 0, nil, 10, a[3] or (now + 10), a[5] or "player", nil, nil, a[4]
end
-- UnitAura(unit, i, "HELPFUL"/"HARMFUL") reads AURAS/DEBUFFS; the 6th field is isStealable, returned
-- as the 9th value like 3.3.5 does (1 or nil). The icon is "aura<spellId>".
AURA_CALLS = 0
function UnitAura(unit, i, filter)
  AURA_CALLS = AURA_CALLS + 1
  local src = (filter and filter:find("HARMFUL", 1, true)) and DEBUFFS or AURAS
  local a = src[unit] and src[unit][i]
  if not a then return nil end
  return a[1], nil, "aura" .. tostring(a[4]), a[2] or 0, "Magic", 10, a[3] or (now + 10), a[5] or "player", a[6], nil, a[4]
end
-- RANGE[unit] = 0 makes IsSpellInRange report out of range (default 1 for an existing unit)
RANGE, USABLE = {}, {}
-- SPELL_RANGE[spell name] = 0/1 overrides RANGE for that spell (melee vs. ranged abilities)
SPELL_RANGE = {}
function IsSpellInRange(spell, unit)
  if not UnitExists(unit) then return nil end
  if SPELL_RANGE[spell] ~= nil then return SPELL_RANGE[spell] end
  return RANGE[unit] or 1
end
-- CURRENT[spell name] = true: the on-next-swing spell is queued (Maul)
CURRENT = {}
function IsCurrentSpell(name) return CURRENT[name] == true end
function IsUsableSpell(spell) if USABLE[spell] == false then return nil, 1 end return 1, nil end
-- creature type of the target, localized like the client: TARGET_TYPE = { "Untoter", "Undead" } (default Humanoid)
TARGET_TYPE = nil
function UnitCreatureType(u)
  if u ~= "target" or not UnitExists("target") then return nil end
  local t = TARGET_TYPE or { "Humanoid", "Humanoid" }
  return (LOCALE == "deDE") and t[1] or t[2]
end
-- mana and target health for the Arcane rotation
PLAYER_MANA, PLAYER_MANA_MAX, TARGET_HP = 30000, 30000, 100
-- runic power (power type 6, Death Knight): PLAYER_RP / PLAYER_RP_MAX
PLAYER_RP, PLAYER_RP_MAX = 0, 100
-- pet (hunter): PET_FOCUS / PET_FOCUS_MAX = the pet's focus (UnitPower("pet")), PET_HP = its health in %
PET_FOCUS, PET_FOCUS_MAX, PET_HP = 100, 100, 100
function UnitPower(u, t)
  if u == "player" then if t == 6 then return PLAYER_RP end return PLAYER_MANA end
  if u == "pet" then return PET == true and PET_FOCUS or 0 end
  return 0
end
-- combo points on the target (druid cat, rogue): COMBO
COMBO = 0
function GetComboPoints(u, t) if u == "player" and t == "target" and UnitExists("target") then return COMBO or 0 end return 0 end
-- global error strings of the client (UI_ERROR_MESSAGE text)
SPELL_FAILED_NOT_BEHIND = "You must be behind your target."
function UnitPowerMax(u, t)
  if u == "player" then if t == 6 then return PLAYER_RP_MAX end return PLAYER_MANA_MAX end
  if u == "pet" then return PET == true and PET_FOCUS_MAX or 0 end
  return 0
end
-- Hunter: ranged attack speed (UnitRangedDamage's first value, haste included) RANGED_SPEED, ranged attack
-- power RANGED_AP; Auto Shot repeating AUTOREPEAT (IsAutoRepeatSpell); ammo in slot 0 AMMO (nil = 0).
RANGED_SPEED, RANGED_AP, AUTOREPEAT, AMMO = 2.0, 5000, false, 1000
function UnitRangedDamage(u) if u == "player" then return RANGED_SPEED, 500, 600, 0, 0, 1 end return 0, 0, 0, 0, 0, 1 end
function UnitRangedAttackPower(u) if u == "player" then return RANGED_AP, 0, 0 end return 0, 0, 0 end
function IsAutoRepeatSpell(name) return AUTOREPEAT == true and name == GetSpellInfo(75) and 1 or nil end
function GetInventoryItemCount(unit, slot)
  if unit ~= "player" then return 0 end
  if slot == 0 then return AMMO or 0 end
  return EQUIPPED[slot] and 1 or 0
end
-- Auto Shot as the client reports it: StartAutoShot()/StopAutoShot() set AUTOREPEAT and fire
-- START_/STOP_AUTOREPEAT_SPELL; AutoShotCast() fires UNIT_SPELLCAST_SUCCEEDED("player", "Auto Shot");
-- AutoShotLog(event, spellId) fires the combat log line of a shot (default RANGE_DAMAGE, spell 75; on
-- Rising-Gods Auto Shot appears only as RANGE_DAMAGE). CombatLog(event, srcGUID, srcName, dstGUID,
-- dstName, ...) fires any combat log line in the 3.3.5 layout (flags 0x511 player / 0xa48 hostile NPC).
function StartAutoShot() AUTOREPEAT = true; FireEvent("START_AUTOREPEAT_SPELL") end
function StopAutoShot() AUTOREPEAT = false; FireEvent("STOP_AUTOREPEAT_SPELL") end
function AutoShotCast() FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", GetSpellInfo(75), "", 1) end
function CombatLog(event, src, srcName, dst, dstName, ...)
  FireEvent("COMBAT_LOG_EVENT_UNFILTERED", now, event, src, srcName, 0x511, dst, dstName, 0xa48, ...)
end
function AutoShotLog(event, spellId, amount)
  spellId = spellId or 75
  CombatLog(event or "RANGE_DAMAGE", "GUID-player", "Kahuchan", UnitGUID("target"), UnitName("target"),
    spellId, GetSpellInfo(spellId), 1, amount or 1000, 0, 1, 0, 0, 0, nil, nil, nil)
end
-- Pet: PET (out), PET_DEAD, PET_HAPPINESS (1 unhappy, 2 content, 3 happy), PET_NAME (UnitName("pet"),
-- nil = no name), PET_FAMILY = { "Wolf", "Wolf" } (UnitCreatureFamily, de/en), PET_TARGET = true (the pet
-- attacks my target) or a name (another unit), PET_ACTIONS[i] = { name, subtext, texture, isToken,
-- isActive, autoCastAllowed, autoCastEnabled } (GetPetActionInfo), PET_ACTION_CD[i] = seconds left;
-- CastPetAction / TogglePetAutocast / PetAttack / PetFollow / PetDefensiveMode / PetPassiveMode /
-- PetAggressiveMode are recorded in PET_CALLS ("CastPetAction 3", "PetAttack", ...).
PET_HAPPINESS, PET_NAME, PET_FAMILY, PET_TARGET = 3, nil, nil, nil
PET_ACTIONS, PET_ACTION_CD, PET_CALLS = {}, {}, {}
NUM_PET_ACTION_SLOTS = 10
function GetPetHappiness() if PET == true and not PET_DEAD then return PET_HAPPINESS, 125, 0 end return nil end
function HasPetUI() if PET == true then return 1, (PLAYER_CLASS == "HUNTER") and 1 or nil end return nil end
function UnitCreatureFamily(u)
  if u == "pet" and PET == true and PET_FAMILY then return (LOCALE == "deDE") and PET_FAMILY[1] or PET_FAMILY[2] end
  return nil
end
function GetPetActionInfo(i)
  local a = PET_ACTIONS[i]
  if a then return a[1], a[2], a[3], a[4], a[5], a[6], a[7] end
end
function GetPetActionCooldown(i) return cd(PET_ACTION_CD[i]) end
function CastPetAction(i) PET_CALLS[#PET_CALLS + 1] = "CastPetAction " .. tostring(i) end
function TogglePetAutocast(i)
  PET_CALLS[#PET_CALLS + 1] = "TogglePetAutocast " .. tostring(i)
  local a = PET_ACTIONS[i]; if a then a[7] = not a[7] end
end
for _, f in ipairs({ "PetAttack", "PetFollow", "PetDefensiveMode", "PetPassiveMode", "PetAggressiveMode", "PetStopAttack" }) do
  _G[f] = function() PET_CALLS[#PET_CALLS + 1] = f end
end
-- client error texts (UI_ERROR_MESSAGE) for the hunter
SPELL_FAILED_TOO_CLOSE = "Target too close"
SPELL_FAILED_NO_AMMO = "Ammo needs to be in the paper doll ammo slot before it can be fired"
ERR_PET_SPELL_DEAD = "Your pet is dead."
ERR_OUT_OF_RANGE = "Out of range."
SPELL_FAILED_LINE_OF_SIGHT = "Target not in line of sight"
-- Death Knight runes: slots 1-2 Blood, 3-4 Unholy, 5-6 Frost (like the client). RUNE_CD[i] = seconds
-- left (nil/0 = ready), RUNE_DUR = full recharge; RUNE_TYPES[i] = 1 Blood, 2 Unholy, 3 Frost, 4 Death
-- (nil = the slot's base type, false = not known yet after login: GetRuneType returns nil).
RUNE_CD, RUNE_TYPES, RUNE_DUR = {}, {}, 10
function GetRuneCooldown(i)
  local left = RUNE_CD[i]
  if left and left > 0 then return now - (RUNE_DUR - left), RUNE_DUR, false end
  return 0, RUNE_DUR, true
end
function GetRuneType(i)
  local t = RUNE_TYPES[i]
  if t == false then return nil end
  return t or math.floor((i + 1) / 2)
end
-- glyphs: GLYPHS[socket] = glyph spell ID (enabled, type, spell ID, icon like 3.3.5)
GLYPHS = {}
function GetGlyphSocketInfo(i) if GLYPHS[i] then return 1, (i % 2 == 1) and 1 or 2, GLYPHS[i], "icon" end return 1, (i % 2 == 1) and 1 or 2, nil, nil end
-- talents by name: TALENTS = { { tab = 3, id = 49208, rank = 3 }, ... } (id = the talent's rank 1 spell)
TALENTS = {}
-- (GetNumTalents / GetTalentInfo: one merged version below, serving TALENTS and TALENT_LIST)
-- boss frames: BOSSES.boss1 = { name=, hp=, attackable= }; a target named like a boss is that boss
BOSSES = {}
function UnitHealth(u)
  if u == "target" then return TARGET_HP end
  if u == "player" and PLAYER_HP then return PLAYER_HP end
  if BOSSES[u] then return BOSSES[u].hp or 100 end
  if u == "focus" and FOCUS then return FOCUS.hp or 100 end
  if u == "pet" then return PET_HP or 100 end
  return 100
end
function UnitHealthMax() return 100 end
-- target level: TARGET_LEVEL = -1 makes the target a skull-level boss (default 80)
-- focus: FOCUS = { name=, hostile=, dead=, guid=, hp= } or nil (no focus); PET = true while the player's pet (Water Elemental) is out
PET = false
function UnitExists(u) return (u == "target" and not NOTARGET) or (u == "focus" and FOCUS ~= nil) or (u == "pet" and PET == true) or (u == "pettarget" and PET == true and PET_TARGET ~= nil) or raidEntry(u) ~= nil or BOSSES[u] ~= nil end
function UnitIsDead(u)
  if u == "focus" then return FOCUS ~= nil and FOCUS.dead or false end
  if u == "pet" then return PET_DEAD == true end
  if u == "target" then return TARGET_DEAD == true end
  return BOSSES[u] ~= nil and BOSSES[u].dead or false
end
function UnitIsDeadOrGhost(u) local e = raidEntry(u); return e and e.dead or false end
function UnitCanAttack(a, b)
  if BOSSES[b] then return BOSSES[b].attackable ~= false end
  if b == "focus" then return FOCUS ~= nil and FOCUS.hostile ~= false end
  return b == "target" and not NOTARGET and not TARGET_FRIENDLY
end
function UnitIsFriend(a, b) return raidEntry(b) ~= nil end
function UnitIsPlayer(u) return raidEntry(u) ~= nil end
function UnitName(u)
  if u == "target" then return TARGETNAME or "Training Dummy" end
  if u == "focus" then return FOCUS and FOCUS.name end
  if BOSSES[u] then return BOSSES[u].name end
  if u == "pet" and PET == true and rawget(_G, "PET_NAME") then return PET_NAME end
  if u == "pettarget" and PET == true and PET_TARGET ~= nil then return PET_TARGET == true and UnitName("target") or tostring(PET_TARGET) end
  local e = raidEntry(u); return e and e.name
end
function UnitIsUnit(a, b) return a == b or (UnitName(a) ~= nil and UnitName(a) == UnitName(b)) end
function UnitGUID(u)
  if u == "target" then return TARGETGUID or ("GUID-" .. (TARGETNAME or "target")) end
  if BOSSES[u] then return BOSSES[u].guid or ("GUID-" .. BOSSES[u].name) end
  if u == "focus" and FOCUS and FOCUS.guid then return FOCUS.guid end
  local e = raidEntry(u)
  if e and e.name == "Kahuchan" then return "GUID-player" end
  return e and ("GUID-" .. e.name) or ("GUID-" .. u)
end
function UnitClass(u) local e = raidEntry(u); if e then return e.class, e.class end end
function UnitIsConnected(u) local e = raidEntry(u); return e ~= nil and e.online ~= false end
-- BOSSES[u].combat = true/false overrides INCOMBAT for that boss (player out of combat, boss still fighting)
function UnitAffectingCombat(u)
  if BOSSES[u] and BOSSES[u].combat ~= nil then return BOSSES[u].combat end
  return INCOMBAT
end
-- CASTING[unit] = { name, startMS, endMS } (3.3.5: name, subText, text, icon, startTime, endTime, ...; no spell ID)
CASTING = {}
function UnitCastingInfo(u)
  local c = CASTING[u]
  if c then return c[1], nil, c[1], "icon", c[2], c[3], false, 1, c[4] or false end
end
-- CHANNELS[unit] = { name, startMS, endMS, notInterruptible }; the old CHANNEL (a single value) stays for the player
CHANNELS = {}
function UnitChannelInfo(u)
  local c = CHANNELS[u]
  if c then return c[1], nil, c[1], "icon", c[2], c[3], false, c[4] or false end
  if u == "player" then return CHANNEL end
end
-- THREAT[unit] = { isTanking, status, scaledPercent, rawPercent } on that mob (default: low threat)
THREAT = {}
function UnitDetailedThreatSituation(u, mob)
  local t = THREAT[mob]
  if t then return t[1], t[2], t[3], t[4] end
  return false, 0, 10, 10
end
-- instance: INSTANCE = { type = "raid", difficulty = 1-4, dynamic = 0/1, isDynamic = true } (default: outside)
INSTANCE = nil
function GetInstanceInfo()
  local i = INSTANCE
  if not i then return "World", "none", 1, "", 5, 0, false end
  return "Icecrown Citadel", i.type or "raid", i.difficulty, "", i.difficulty == 2 and 25 or 10, i.dynamic or 0, i.isDynamic ~= false
end
COMBATLOGGING = false
function LoggingCombat(v) if v ~= nil then COMBATLOGGING = v and true or false end return COMBATLOGGING end
function GetInstanceDifficulty() return INSTANCE and INSTANCE.difficulty or 1 end
function GetUnitSpeed() return MOVING and 7 or 0 end
function InCombatLockdown() return INCOMBAT and true or false end
function GetNumRaidMembers() return #RAID end
PARTY = 0 -- group members besides the player (tests set it)
function GetNumPartyMembers() return PARTY end
-- unit level (-1 = ??) and classification: LEVELS[unit], CLASSIFICATION[unit]
LEVELS, CLASSIFICATION = {}, {}
function UnitLevel(u) if LEVELS[u] then return LEVELS[u] end if u == "target" then return TARGET_LEVEL or 80 end return 80 end -- merged: LEVELS (druid/priest) and TARGET_LEVEL (DK)
function UnitClassification(u) return CLASSIFICATION[u] or "normal" end
function GetNetStats() return 0, 0, 100, 100 end

-- inspection: NotifyInspect remembers the unit; the test fires INSPECT_TALENT_READY itself
INSPECT_PENDING = false
INSPECT_COUNT = 0
function CanInspect(u) return raidEntry(u) ~= nil end
-- TARGET_YARDS = distance to the target (nil = unknown: CheckInteractDistance("target") false); index 1/4 28 yd,
-- 2 11.11 yd, 3 9.9 yd like the client
local INTERACT_YARDS = { 28, 11.11, 9.9, 28 }
function CheckInteractDistance(u, i)
  if u == "target" and rawget(_G, "TARGET_YARDS") and UnitExists("target") then return TARGET_YARDS <= (INTERACT_YARDS[i] or 0) end
  local e = raidEntry(u); return e ~= nil and e.range ~= false
end
function NotifyInspect(u) INSPECTED = raidEntry(u); INSPECT_PENDING = true; INSPECT_COUNT = INSPECT_COUNT + 1 end
function GetActiveTalentGroup() return 1 end
-- TALENT_LIST[tab] = { { spellId, rank, maxRank }, ... }: the talents GetTalentInfo walks (the name is the spell's)
TALENT_LIST = {}
TALENTS_UNREADABLE = false -- true: the client answers with no talents (right after login)
-- merged: TALENT_LIST[tab] = { { spellId, rank, maxRank } } (druid/priest tests) and TALENTS = { { tab, id, rank, max } } (death knight tests)
local function talentRows(tab)
  local rows = {}
  for _, t in ipairs(TALENT_LIST[tab] or {}) do rows[#rows + 1] = { t[1], t[2], t[3] } end
  for _, t in ipairs(TALENTS) do if t.tab == tab then rows[#rows + 1] = { t.id, t.rank, t.max or t.rank } end end
  return rows
end
function GetNumTalents(tab) if TALENTS_UNREADABLE then return 0 end return #talentRows(tab) end
function GetTalentInfo(tab, i)
  local t = talentRows(tab)[i]
  if not t then return nil end
  return GetSpellInfo(t[1]), "icon", 1, 1, t[2], t[3]
end
-- RATINGS[index] = combat rating (8 spell hit, 20 spell haste)
RATINGS = {}
function GetCombatRating(i) return RATINGS[i] or 0 end
function GetTalentTabInfo(tab, inspect)
  local t = (inspect and INSPECTED and INSPECTED.talents) or (not inspect and PLAYER_TALENTS) or { 0, 0, 0 }
  return "Tab" .. tab, "icon", t[tab] or 0
end

-- equipment and bags: EQUIPPED[slot] = item link, BAGS[bag][i] = item link
EQUIPPED, BAGS = {}, { [0] = {} }
function time() return math.floor(now) end
function GetInventoryItemLink(unit, slot) if unit == "player" then return EQUIPPED[slot] end end
function GetContainerNumSlots(bag) return BAGS[bag] and 16 or 0 end
function GetContainerItemLink(bag, i) return BAGS[bag] and BAGS[bag][i] end
local function itemId(link) return link and tonumber(tostring(link):match("item:(%d+)")) end
-- like the client: the item from the bags goes into the slot, the worn item takes its bag place
function EquipItemByName(item, slot)
  if INCOMBAT then error("EquipItemByName: armor can't be swapped in combat") end
  local want = itemId(item)
  for bag, items in pairs(BAGS) do
    for i = 1, 16 do
      if items[i] and itemId(items[i]) == want then
        items[i], EQUIPPED[slot] = EQUIPPED[slot], items[i]
        EQUIP_COUNT = (EQUIP_COUNT or 0) + 1
        return
      end
    end
  end
end

-- shapeshift form (death knight presence, druid form): PLAYER_FORM = spell ID of the active form
function GetShapeshiftForm() return PLAYER_FORM and 1 or 0 end
function GetShapeshiftFormInfo(i) if i == 1 and PLAYER_FORM then return "icon", GetSpellInfo(PLAYER_FORM), true, true end end
function GetNumShapeshiftForms() return PLAYER_FORM and 1 or 0 end
-- other installed addons: ADDONS_INSTALLED[name] = { enabled = true/false, loaded = true/false }
ADDONS_INSTALLED = {}
function GetAddOnInfo(name)
  local a = ADDONS_INSTALLED[name]
  if a then return name, name, "", a.enabled and 1 or nil, 1, nil, "INSECURE" end
end
function IsAddOnLoaded(name) local a = ADDONS_INSTALLED[name]; return a and a.loaded and 1 or nil end
-- ITEM_CHARGES[id] = charges reported with includeCharges (3rd argument), e.g. the Mana Sapphire's 3
ITEM_CHARGES = {}
function GetItemCount(id, includeBank, includeCharges)
  if includeCharges and ITEM_CHARGES[id] then return ITEM_CHARGES[id] end
  local n = 0
  for _, items in pairs(BAGS) do for i = 1, 16 do if items[i] and itemId(items[i]) == id then n = n + 1 end end end
  return n
end

-- FrameXML helpers used by the picker
function FauxScrollFrame_Update(f, total) f.__total = total end
function FauxScrollFrame_GetOffset(f) return f.__offset or 0 end
function FauxScrollFrame_SetOffset(f, o) f.__offset = o end
function FauxScrollFrame_OnVerticalScroll(f, value, h, fn) f.__offset = math.floor(value / h + 0.5); fn() end
RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })
UISpecialFrames = {}
tinsert = table.insert
function RunMacroText(m) OUT[#OUT+1] = "RUNMACRO " .. m end
function CastSpellByName() end
SlashCmdList = {}

-- frames
local function newObj(kind, name)
  local o = { __kind = kind, __scripts = {}, __attr = {}, __shown = true, __text = "", __points = {}, __events = {} }
  return setmetatable(o, { __index = function(t, k)
    local f = rawget(_G, "FRAME_" .. k)
    if f then return f end
    -- unknown widget methods (CamelCase) are no-ops; ALL_CAPS names are event handlers a frame
    -- doesn't have unless the addon defines them (ClassHelper registers a class module's extra
    -- EVENTS only when the main frame has no handler of that name)
    if type(k) == "string" and k:match("^%u") and not k:match("^[%u%d_]+$") then return function() end end
    return nil
  end })
end
-- Like the client: protected frames (SecureActionButtonTemplate and every frame that holds one,
-- e.g. the main bar ClassHelperFrame) can't be shown, hidden, moved, resized, scaled, reparented or
-- get attributes in combat.
local function guard(self, what)
  if self.__protected and INCOMBAT then
    error("ADDON_ACTION_BLOCKED: " .. tostring(self.__name or self.__kind) .. ":" .. what .. "() in combat", 3)
  end
end
-- A frame becomes protected when a protected frame is parented to it (and so do its parents) or
-- anchored to it.
local function protect(f)
  while type(f) == "table" and f ~= UIParent do f.__protected = true; f = f.__parent end
end
function FRAME_SetScript(self, k, f) self.__scripts[k] = f end
function FRAME_GetScript(self, k) return self.__scripts[k] end
function FRAME_HookScript(self, k, f) self.__scripts[k] = f end
function FRAME_Show(self)
  guard(self, "Show")
  if self.__shown then return end
  self.__shown = true
  if self.__scripts.OnShow then self.__scripts.OnShow(self) end
end
function FRAME_Hide(self)
  guard(self, "Hide")
  if not self.__shown then return end
  self.__shown = false
  if self.__scripts.OnHide then self.__scripts.OnHide(self) end
end
function FRAME_SetChecked(self, v) self.__checked = v end
function FRAME_GetChecked(self) return self.__checked end
function FRAME_Enable(self) self.__enabled = true end
function FRAME_Disable(self) self.__enabled = false end
function FRAME_IsShown(self) return self.__shown end
function FRAME_SetText(self, t) self.__text = t end
function FRAME_GetText(self) return self.__text end
function FRAME_SetTexture(self, t, g, b, a) self.__tex = t; if g then self.__rgba = { t, g, b, a } end end
function FRAME_SetVertexColor(self, r, g, b, a) self.__vc = { r, g, b, a } end
function FRAME_SetTextColor(self, r, g, b, a) self.__tc = { r, g, b, a } end
function FRAME_GetTexture(self) return self.__tex end
function FRAME_SetAttribute(self, k, v) guard(self, "SetAttribute"); self.__attr[k] = v end
function FRAME_SetPoint(self, point, rel, ...)
  guard(self, "SetPoint")
  if type(rel) == "string" then rel = rawget(_G, rel) end
  if self.__protected and type(rel) == "table" then protect(rel) end
end
function FRAME_SetAllPoints(self, rel)
  guard(self, "SetAllPoints")
  if type(rel) == "string" then rel = rawget(_G, rel) end
  if self.__protected and type(rel) == "table" then protect(rel) end
end
function FRAME_ClearAllPoints(self) guard(self, "ClearAllPoints") end
function FRAME_GetAttribute(self, k) return self.__attr[k] end
function FRAME_GetPoint(self) return "CENTER", nil, "CENTER", 0, 0 end
function FRAME_CreateTexture(self) return newObj("Texture") end
function FRAME_CreateFontString(self) return newObj("FontString") end
function FRAME_AddLine(self, t) OUT[#OUT+1] = "TIP " .. tostring(t) end
function FRAME_RegisterEvent(self, e) self.__events[e] = true end
function FRAME_UnregisterEvent(self, e) self.__events[e] = nil end
function FRAME_UnregisterAllEvents(self) self.__events = {} end
function FRAME_IsEventRegistered(self, e) return self.__events[e] and 1 or nil end
function FRAME_IsVisible(self) return self.__shown end
function FRAME_SetWidth(self, w) guard(self, "SetWidth"); self.__w = w end
function FRAME_SetHeight(self, h) guard(self, "SetHeight"); self.__h = h end
function FRAME_SetScale(self, s) guard(self, "SetScale"); self.__scale = s end
function FRAME_GetScale(self) return self.__scale or 1 end
function FRAME_GetWidth(self) return self.__w or 100 end
function FRAME_GetHeight(self) return self.__h or 20 end
function FRAME_GetName(self) return self.__name end
function FRAME_GetObjectType(self) return self.__kind end
function FRAME_SetParent(self, p)
  guard(self, "SetParent")
  if type(p) == "string" then p = rawget(_G, p) end
  self.__parent = p
  if self.__protected then protect(p) end
end
function FRAME_GetParent(self) return self.__parent end
function FRAME_GetFrameLevel(self) return 1 end
function FRAME_GetStringWidth(self) return #tostring(self.__text or "") * 6 end
FRAMES = {}
function CreateFrame(kind, name, parent, template)
  local f = newObj(kind, name)
  f.__name = name; f.__parent = parent
  if template and tostring(template):find("SecureActionButtonTemplate", 1, true) then protect(f) end
  if name then _G[name] = f; FRAMES[name] = f end
  if template == "UICheckButtonTemplate" and name then _G[name .. "Text"] = newObj("FontString") end
  FRAMES[#FRAMES+1] = f
  return f
end
-- Dispatch an event to every frame that registered it (AceEvent, AceAddon, ...).
function FireEvent(e, ...)
  local list = {}
  for i = 1, #FRAMES do list[i] = FRAMES[i] end
  for _, f in ipairs(list) do
    if f.__events[e] and f.__scripts.OnEvent then f.__scripts.OnEvent(f, e, ...) end
  end
end
-- Advance time and run OnUpdate of all shown frames (AceTimer, glow pulse, FM picker).
function Tick(dt)
  SetNow(GetTime() + dt)
  local list = {}
  for i = 1, #FRAMES do list[i] = FRAMES[i] end
  for _, f in ipairs(list) do
    if f.__shown and f.__scripts.OnUpdate then f.__scripts.OnUpdate(f, dt) end
  end
end
UIParent = newObj("Frame", "UIParent")
Minimap = newObj("Frame", "Minimap")
GameTooltip = newObj("GameTooltip", "GameTooltip")
function GameTooltip.SetText(self, t) OUT[#OUT+1] = "TIP " .. tostring(t) end

-- Unknown globals: record and return nil (catches typos / APIs the stub lacks)
setmetatable(_G, { __index = function(t, k)
  if type(k) == "string" and not k:match("^ClassHelper") and not k:match("^SLASH_") and not k:match("^FRAME_") then
    MISSING[k] = true
  end
  return nil
end })

-- The addon's private table (second vararg of every file); tests reach the class modules via ADDONTABLE.M.
ADDONTABLE = {}
function LoadAddonFile(code, name, addonName)
  local fn, err = loadstring(code, "@" .. name)
  if not fn then error("SYNTAX: " .. err) end
  fn(addonName, ADDONTABLE)
end
