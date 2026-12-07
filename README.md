# ClassHelper

Class rotation helper for **World of Warcraft: Wrath of the Lich King 3.3.5a** (Interface 30300), made for private servers. Works on German and English clients. It picks the module for your class and the rotation for your spec automatically. Currently: **Mage** (Fire, Arcane, Frost), **Paladin** (Protection, Retribution, Holy buff bar), **Druid** (bear tank, cat, Balance owl) **Priest** (Shadow), **Death Knight** (Blood tank, Unholy) and **Hunter** (base module; the Beast Mastery, Marksmanship and Survival rotations are still to come). Other classes get the shared parts (buff bar with flask and food, analyzer). Formerly called *MageHelper*.

*Deutsche Kurzfassung weiter unten.*

## Features

- **Rotation bar:** shows what to cast next – Living Bomb timing (never clip before the explosion), Hot Streak → Pyroblast, Combustion window, burst queue after Combustion (Mirror Image, potion, gloves), Fireballs per minute and cast-gap warnings. Includes a one-button that follows the recommendation.
- **Arcane rotation:** its own button set (Arcane Blast, Arcane Missiles, Arcane Barrage, Arcane Power with Icy Veins if known, Presence of Mind, Mirror Image, Evocation, Mana Gem). Cooldowns as soon as they are ready (Mirror Image first with the T10 4-piece, Presence of Mind only while burning), Mana Gem in combat when it fills up fully, Evocation in combat below 30% mana, Arcane Missiles on Missile Barrage, Arcane Barrage/Fire Blast while moving. **Burn vs. conserve:** burn (Arcane Blast at 4 stacks) always during Arcane Power, Heroism/Bloodlust or the T10 Mirror Image buff, and while your mana is above a threshold (default 35%); below it, *automatic* keeps burning when the boss's time to die (from its health loss, `boss1`-`boss4` before the target) is shorter than your mana lasts (measured drain while burning, or a Missile Barrage cycle model at the start of a fight, with Mana Gem and Evocation spread over their cooldowns); otherwise conserve (Arcane Blast to 3 stacks, then Arcane Missiles). *Mana* mode uses the threshold only. The info line shows stacks, mana, burn/conserve and cooldowns; `/ch debug on` explains the decision.
- **Frost rotation:** its own button set (Frostbolt, Ice Lance, Deep Freeze, Frostfire Bolt, a cooldown button for Icy Veins + Mirror Image + on-use trinkets, Cold Snap, Summon Water Elemental, Mana Gem, Evocation). Water Elemental when no pet is out (in combat urgent, out of combat only as a pre-pull hint with an attackable target), cooldowns as soon as they are ready (Mirror Image first with the T10 4-piece; only on-use trinkets get a `/use` line), Mana Gem in combat when it fills up fully, Deep Freeze on Fingers of Frost or a frozen target, then Frostbolt on Fingers of Frost or a frozen target, Cold Snap when Deep Freeze has more than 15 s left and Icy Veins is on cooldown, Frostfire Bolt on Brain Freeze (Fireball before you learn Frostfire Bolt), Frostbolt as filler; while moving Ice Lance (with Fingers of Frost or a frozen target), Fire Blast, then Ice Lance. Order as in the SimulationCraft 3.3 frost list. The info line shows Fingers of Frost charges, Brain Freeze, the Deep Freeze cooldown, your pet and mana.
- **Fire, Arcane or Frost automatically:** the talent tree with the most points picks the rotation; it switches with your spec, out of combat. Can be fixed in the settings or with `/ch rota`.
- **Spellsteal helper (all rotations):** when your hostile target has a stealable buff worth taking (Lord Jaraxxus' Nether Power, Vampiric Might and Shroud of the Occult at Lady Deathwhisper, the Faction Champions' Heroism/Bloodlust, Earth Shield and Hand of Freedom, Paletress' Renew, Sjonnir's Lightning Shield), the Steal button glows red right after the emergencies (Ice Block, Counterspell) and before damage. Out of Spellsteal's 30 yd range it turns blue with a note in the info line; when only your focus has such a buff, the info line says so. The button casts on your target (the unit the recommendation checks); hold Shift to cast on your mouseover instead, e.g. the focus mob. A small icon above the bar shows the target's first stealable buff (stacks, time left, orange border for the worth list); its tooltip lists all stealable buffs on target and focus. Optionally every stealable buff is recommended (not urgent).
- **Buff bar:** red/green status for Molten Armor, Arcane Brilliance, Focus Magic in/out, flask, food, potion, Hyperspeed and Heroism. The expected flask is configurable per character; *automatic* picks the best one for your class and spec (Frost Wyrm, Endless Rage or Stoneblood).
- **Potion per character:** the cooldown buttons of all three rotations (Fire: Mirror Image + Mana Sapphire, Arcane: Arcane Power, Frost: Icy Veins + Mirror Image) also use the chosen potion – *automatic* follows the active rotation (Fire: Wild Magic, Arcane and Frost: Speed), or fixed Speed, Wild Magic, Runic Mana, Indestructible or none. The buff bar's potion icon checks that potion's buff; Runic Mana (no buff) and *none* show grey. A change in combat applies after the fight.
- **Molten Armor with the T9 2-piece bonus:** click 1 puts on T9 pieces from your bags (found by item ID, any T9 version) until two are worn, click 2 casts Molten Armor, then your previous gear goes back on automatically. The button color shows the step and whether the active armor has the bonus. Can be switched off in the settings.
- **Focus Magic target picker:** scrollable group list with the filters *only mages* and *only healers without Focus Magic* (healer specs are detected by inspecting talents – handy for Valithria). Save a fixed partner, pick a temporary target, switch back with one click.
- **ICC helpers:** Ice Block for boss mechanics (Pungent Blight, Boiling Blood, Swarming Shadows), Sindragosa stack warnings, Putricide Malleable Goo, Blood Queen essence, mandatory interrupts and Lich King threat.
- **Putricide Tear Gas (normal 10/25 only):** just above 80% / 35% of his health (lead adjustable, 0.5–5%) the Invisibility button turns red so you are invisible before the gas stuns the raid; once it lands, cancel Invisibility and damage him alone. The info line counts down to his re-engage (drink casts and yells as in DBM) and, if your threat is too high then, suggests Ice Block or stop casting (`/ch teargas on|off|0.5-5`).
- **Analyzer:** boss fight and training-dummy runs with A/B comparison, fight report and death recap.
- **Color themes:** Standard, Pink, Blue and Red for bars and windows. Signal colors (green, red, orange, blue) never change, and all themes keep readable contrast.
- **Settings window and profiles** (Ace3): `/ch config` or *Interface → AddOns → ClassHelper*. Every character starts with its own profile; profiles can be shared or copied.

## Paladin

- **Mode by talents:** Protection and Retribution get their own button sets, Holy only the buff bar. Fixed with `/ch rota auto|prot|ret|holy` or in the settings.
- **Buttons:** secure buttons with fixed macros; only the glow shows the recommendation. Protection: taunt (Hand of Reckoning, Righteous Defense on the boss's target) and defensive buttons first, then Righteous Fury, seal, Seal of Command for AoE, Holy Shield, Judgement, Hammer of the Righteous, Consecration, Shield of Righteousness, Hammer of Wrath, Avenger's Shield, Divine Plea. Retribution: seal, Seal of Command, Avenging Wrath, Judgement, Crusader Strike, Divine Storm, Consecration, Hammer of Wrath, Exorcism, Holy Wrath, Divine Plea.
- **Retribution rotation** (SimulationCraft 3.3 default action list, checked against the source): seal if missing (an unknown seal falls back to Seal of Righteousness, e.g. Seal of Command untalented), Avenging Wrath (in combat; the button also uses the on-use trinkets in slots 13/14, and a ready trinket only glows when the button's macro really uses it; blocked within 30 s of Divine Shield / Divine Protection / Lay on Hands by its hidden marker, or by a fresh Forbearance on cores that never show the marker), then Judgement > Crusader Strike > Divine Storm > Consecration (only if the target lives at least 6 more seconds) > Hammer of Wrath (target at 20 % or below; in 3.3 Avenging Wrath does not unlock it) > Exorcism (only with The Art of War) > Holy Wrath (undead and demons only) > Divine Plea. AoE mode: Divine Storm > Consecration > Holy Wrath (undead and demons only) > Crusader Strike > Hammer of Wrath > Judgement > Exorcism. **Wait tolerance** (settings, default 0.4 s): an ability higher in the order that is ready within this time stays the recommendation, so the glow doesn't jump around. Out of melee range the melee abilities are skipped; the "not in melee range" note only shows when one of them would have been next.
- **Judgement:** Wisdom or Light (`/ch judgement wisdom|light`). **AoE mode:** `/ch aoe on|off`.
- **Protection rotation:** Righteous Fury (always, regardless of PallyPower) > seal > Avenger's Shield on the pull > Holy Shield > 969 (Judgement > Hammer of the Righteous > Consecration > Shield of Righteousness; AoE mode: Hammer and Consecration first) > Hammer of Wrath (target at 20 % or less) > Avenger's Shield > Divine Plea. Real cooldowns (the GCD ignored), usability and range are checked; an ability ready within 0.3 s keeps the glow (blue until clickable).
- **Taunt (Protection):** Hand of Reckoning glows red, Righteous Defense on the boss's target while it is on cooldown, when the boss attacks another player who carries the swap debuff at the threshold. The stacks are read from the auras of the boss's target and your own (not only the combat log), so deaths, battle resurrections and missed events don't matter. Who tanks is decided by the threat API, and the boss's target must stay the same for 0.5 s, so a short target switch during a cast (Sindragosa, Saurfang) never triggers a taunt; never while you tank the boss; the boss must be your target (otherwise the info line says so, with the reason). Per boss: Lady Deathwhisper (Touch of Insignificance, 3), Festergut (Gastric Bloat, 6), Sindragosa (Mystic Buffet, 3), Gormok (Impale, 3 / heroic 2) taunt only when **your own stacks are gone** (a new stack would add to the old ones; Gastric Bloat lasts 100 s and explodes at 10, so the taunt usually comes at 7-8 stacks on the other tank); while yours are about to fall off (last 1.5 s) the button is only blue. Putricide (Mutated Plague, 2) alternates instead: the plague lasts far longer than a swap and heals him when it expires, so tanks carry their stacks (A2/B2/A3/B3...): taunt when the other tank has at least the threshold and more stacks than you, or the same number with the newer stack. Saurfang (Rune of Blood on the other tank), Lich King heroic (Soul Reaper, off by default). The info line shows the reason (who, how many stacks, yours) next to the rotation note. Each rule and threshold can be changed in the settings (*Protection: taunt*).
- **Defensives (Protection):** Divine Protection on Saurfang's Frenzy (only while you tank him, by threat), Festergut's Pungent Blight, Soul Reaper on you, high Mystic Buffet stacks on you and, if switched on, Gormok's Staggering Stomp (off by default); health thresholds for Divine Protection (35 %), Lay on Hands (15 %) and optionally Divine Shield. Only when ready and without Forbearance (settings: *Protection: defensives*).
- **Buff bar:** seal, aura (only your own aura counts, not another paladin's; the tooltip says whether the wanted aura comes from PallyPower or your own defaults), Righteous Fury (Protection: missing = red; otherwise red while active, a click cancels it), Holy Shield and Divine Plea (Protection), flask (Stoneblood for Protection, Endless Rage for Retribution), food, and one icon per blessing you should have (Drums of Forgotten Kings count as Kings).
- **PallyPower (optional):** if [PallyPower](https://www.curseforge.com/wow/addons/pally-power) is loaded, ClassHelper reads (never changes) your seal, aura and Righteous Fury setting and the blessings assigned to you there. Switch it off with `/ch pallypower off` or in the settings; without PallyPower your own defaults are used (Seal of Vengeance / Corruption, Devotion or Retribution Aura, Kings + Sanctuary or Kings + Might). `/ch pal` shows what is used.

## Druide (Bär)

Für Druiden mit Schwerpunkt Wilder Kampf gibt es eine Bärenleiste für Tanks. Sie erscheint nur, solange du in Bärengestalt (Bären- oder Terrorbärengestalt) bist und Wilder Kampf der Talentbaum mit den meisten Punkten ist; in jeder anderen Gestalt ist sie ausgeblendet. Mit `/ch rota baer` erscheint sie in jeder Bärengestalt, egal wie du geskillt bist (`/ch rota auto` stellt zurück). Die Buttons wechseln nur außerhalb des Kampfes: wer im Kampf in den Bären schlüpft, bekommt die Leiste erst nach dem Kampf. In Katzengestalt erscheint stattdessen die Katzenleiste (siehe *Druide (Katze)*); welche der beiden Leisten kommt, entscheidet allein die Gestalt.

- **Buttons:** feste Makros, nur das Leuchten zeigt die Empfehlung. Ganz links Herausforderndes Gebrüll und Knurren, dann Überlebensinstinkte, Baumrinde, Rasende Regeneration und Wutanfall, danach Feenfeuer (Wildes), Zerfleischen, Aufschlitzen, Berserker, Zermalmen, Prankenhieb und Hieb. Gewirkt wird immer der höchste bekannte Rang.
- **Reihenfolge für ein Ziel:** Wutanfall vor dem Pull (nicht im Kampf) > Feenfeuer (Wildes), solange der Debuff am Ziel fehlt > Zerfleischen, wenn der Zerfleischen-Debuff fehlt oder in 0,5 s ausläuft > Aufschlitzen unter 5 Stapeln oder mit 6,9 s oder weniger Restdauer (nur deine eigenen Stapel zählen) > Berserker (nur ein Hinweis, abschaltbar) > Zerfleischen auf Abklingzeit > Feenfeuer auf Abklingzeit > Zermalmen bei Wutüberschuss (ab 40 Wut, nicht wenn Zerfleischen innerhalb einer Sekunde wieder bereit ist, nicht wenn Zermalmen schon vorgemerkt ist) > Prankenhieb bei Wutüberschuss (ab 30 Wut, nur mit 5 Aufschlitzen-Stapeln). Ist nichts bereit, leuchtet blau, was als Nächstes dran ist.
- **AoE:** `/ch aoe auto|an|aus`. Automatisch gilt AoE, wenn mindestens 3 Gegner (einstellbar) dich in den letzten 4 Sekunden getroffen haben. Dann kommt nach Berserker und Zerfleischen zuerst Zermalmen (bei Wutüberschuss), dann Prankenhieb ab 30 Wut, erst danach die Aufschlitzen-Pflege und Feenfeuer.
- **Verteidigung:** Überlebensinstinkte (rot) unter 35 % Leben, Rasende Regeneration (rot) unter 45 % Leben und mit mindestens 30 Wut, Baumrinde, wenn du Schaden nimmst und unter 70 % Leben bist oder wenn innerhalb von 4 Sekunden ein Viertel deiner Lebenspunkte weg ist. Alle Schwellen sind einstellbar (*Bär: Verteidigung und Spott*). Nur Hinweise; es wird nie etwas automatisch gewirkt.
- **Spott:** Knurren (rot) leuchtet, wenn dein Ziel einen anderen Spieler angreift und die Bedrohungsabfrage sagt, dass du es nicht tankst (das Ziel des Gegners muss 0,5 s lang dasselbe bleiben, nach einem Knurren ist 1,5 s Ruhe; ist es gleich wieder bereit, leuchtet es blau). Herausforderndes Gebrüll (rot), wenn mindestens 2 Gegner (einstellbar) andere Spieler treffen und dich nicht. Wer als Off-Tank mit Absicht nicht tankt, schaltet die Hinweise mit `/ch spott aus` ab.
- **Buff-Leiste:** Mal der Wildnis (allein auf dich, in einer Gruppe Gabe der Wildnis, die ein Reagenz braucht), Bärengestalt (ein Klick wechselt in die Gestalt und bricht sie nie ab), Flask (Steinblut in Bärengestalt) und Essen.
- **Befehle:** `/ch rota auto|baer`, `/ch aoe auto|an|aus`, `/ch spott an|aus`, `/ch zermalmen 20-100` (Wutschwelle für Zermalmen), `/ch baer` (Status). Alle Werte stehen auch im Einstellungsfenster unter *Druide*, *Bär: Rotation* und *Bär: Verteidigung und Spott*.
- Die Reihenfolge folgt der SimulationCraft-Liste von 2010 und den damaligen Bärenguides; sie ist nicht im Spiel gegen Messwerte geprüft.

## Druide (Katze)

Für Druiden mit Schwerpunkt Wilder Kampf gibt es in Katzengestalt eine Katzenleiste (Schaden). Sie erscheint nur in Katzengestalt, wenn Wilder Kampf der Talentbaum mit den meisten Punkten ist; `/ch rota katze` zeigt sie in jeder Katzengestalt, `/ch rota auto` stellt zurück. Bär und Katze teilen sich den Talentbaum, deshalb entscheidet die Gestalt: Bärengestalt = Bärenleiste, Katzengestalt = Katzenleiste. Die Buttons wechseln nur außerhalb des Kampfes; außerhalb der Katzengestalt wird mit der Katzenleiste nichts empfohlen.

- **Buttons:** feste Makros, nur das Leuchten zeigt die Empfehlung: Feenfeuer (Tiergestalt), Tigerfuror, Berserker, Wildes Brüllen, Zerfetzen, Wilder Biss, Zerfleischen (Katze), Krallenhieb, Schreddern, Prankenhieb (Katze), Verstümmeln. Gewirkt wird immer der höchste bekannte Rang; die Namen kommen aus dem Client.
- **Reihenfolge** (SimulationCraft-Katzenliste von 3.3.3, ergänzt um die Guides der Zeit): Verstümmeln auf ein Ziel, das zaubert (nur per Option) > Feenfeuer (Tiergestalt), solange der Rüstungs-Debuff fehlt (egal von wem) > Tigerfuror bei höchstens 30 Energie (einstellbar), nie in Berserker > Berserker ab 80 Energie ohne Tigerfuror-Buff (Hinweis, abschaltbar) > Wildes Brüllen mit mindestens 1 Kombopunkt, wenn es fehlt oder in 1 s ausläuft > Zerfetzen mit 5 Kombopunkten, wenn dein eigenes Zerfetzen fehlt und das Ziel noch mindestens 6 s lebt (nie vorzeitig erneuert) > Wildes Brüllen früh erneuern (ab 3 Punkten, höchstens 8 s Rest, Zerfetzen endet höchstens 3 s vor dem Brüllen: so laufen beide nicht gleichzeitig aus) > Wilder Biss zum Kampfende (5 Punkte und Ziel stirbt in 6 s, 4 Punkte und 1 s) > Wilder Biss mit 5 Punkten, wenn Zerfetzen noch mindestens 8 s und Brüllen mindestens 11 s hat > Zerfleischen, wenn kein Zerfleischen- oder Trauma-Debuff am Ziel ist oder er in 1 s ausläuft (60 s Dauer seit 3.3.3, egal von wem) > Krallenhieb, wenn dein eigener fehlt und das Ziel noch mindestens 9 s lebt > Schreddern mit Energie-Sammeln: erst ab 80 Energie, außer bei Freizaubern, Berserker, Zerfetzen unter 2 s oder Tigerfuror in höchstens 3 s > Schreddern, wenn das Ziel in 9 s stirbt oder ohne Punkte das Brüllen in 2 s ausläuft. Fehlt nur Energie, leuchtet der Zauber blau; ist die Lücke größer als eine Sekunde, füllt Feenfeuer (Tiergestalt) sie (nicht in Berserker oder mit Freizaubern, abschaltbar). Ohne Lebensverlust-Schätzung (zu wenig Daten, Trainingspuppe) gilt der Kampf als lang.
- **Schreddern nur von hinten:** Das Addon kennt die Blickrichtung nicht. Greift das Ziel dich an (es schaut dich an), oder meldet der Client, dass du nicht hinter dem Ziel stehst (Fehlertext `SPELL_FAILED_NOT_BEHIND`), kommt 2 s lang Zerfleischen als Aufbau statt Schreddern. Die Prüfung „Ziel greift dich an“ ist abschaltbar.
- **AoE:** `/ch aoe auto|an|aus` (in Katzengestalt für die Katze, sonst für den Bären). Automatisch gilt AoE, wenn mindestens 3 Gegner (einstellbar) in den letzten 4 Sekunden von dir getroffen wurden oder dich getroffen haben. Dann: Tigerfuror, Berserker, Wildes Brüllen mit wenigen Punkten (es verstärkt auch Prankenhieb), ein Aufbau-Schlag, wenn das Brüllen ohne Punkte ausläuft, sonst Prankenhieb (Katze); kein Zerfetzen.
- **Info-Zeile:** Energie, Kombopunkte und die Restzeiten von Wildes Brüllen, Zerfetzen, Krallenhieb und Zerfleischen als Symbol mit Sekunden (rot „-“ = fehlt, orange = unter 3 s).
- **Buff-Leiste:** Mal der Wildnis, Katzengestalt (ein Klick wechselt in die Gestalt und bricht sie nie ab), Flask (Endlose Wut) und Essen.
- **Befehle:** `/ch rota auto|baer|katze|eule`, `/ch katze` (Status), `/ch aoe auto|an|aus`. Schwellen und Hinweise stehen im Einstellungsfenster unter *Katze: Rotation*.
- Die Reihenfolge folgt der SimulationCraft-Liste von 2010 und den damaligen Guides; sie ist nicht im Spiel gegen Messwerte geprüft. Kein Bear-Weaving.

## Druide (Eule)

Für Druiden mit Schwerpunkt Gleichgewicht gibt es eine Eulenleiste. Sie erscheint nur in Moonkingestalt, wenn Gleichgewicht der Talentbaum mit den meisten Punkten ist (`/ch rota eule` zeigt sie in jeder Moonkingestalt, `/ch rota auto` stellt zurück; `/ch rota baer`, `/ch rota katze` bzw. `/ch rota eule` legen den Modus fest). Baum des Lebens und Reisegestalten haben keine Leiste. Die Buttons wechseln nur außerhalb des Kampfes: wer im Kampf die Gestalt wechselt, bekommt die andere Leiste erst nach dem Kampf; außerhalb der Moonkingestalt wird nichts empfohlen.

- **Buttons:** feste Makros, nur das Leuchten zeigt die Empfehlung: Feenfeuer, Insektenschwarm, Mondfeuer, Zorn, Sternenfeuer, Sternenregen, Naturgewalt, Taifun, Hurrikan, Innervieren. Naturgewalt und Hurrikan sind Bodenzauber (Klick, dann auf den Boden zielen). Gewirkt wird immer der höchste bekannte Rang.
- **Reihenfolge** (SimulationCraft-Liste von 2010 und die Balance-Guides der Zeit): Mondkingestalt fehlt (Buff-Leiste) > Feenfeuer, solange der Debuff am Ziel fehlt (mit Verbessertes Feenfeuer) > beim Laufen Mondfeuer, dann Insektenschwarm, jeweils wenn nicht auf dem Ziel (Taifun nur per Option) > Innervieren bei wenig Mana (Standard unter 20 %) > Naturgewalt auf Abklingzeit ab 5 s Kampf > Sternenregen auf Abklingzeit, aber nicht in einer Finsternis > Insektenschwarm vor Mondfeuer, nur wenn sie fehlen und keine Finsternis läuft (nie vorzeitig aufgefrischt) > Zorn, solange die Mondfinsternis ausgelöst werden soll > Sternenfeuer in der Mondfinsternis und Zorn in der Sonnenfinsternis, solange die Restdauer die Zauberzeit übersteigt > sonst Sternenfeuer als Füllzauber.
- **Finsternis (3.3.5):** Es gibt keine Finsternis-Leiste, sie ist ein Proc: Zorn-Krits lösen die Mondfinsternis aus, Sternenfeuer-Krits die Sonnenfinsternis, je 15 s Dauer, 30 s interne Abklingzeit, nie beide zugleich. Das Addon liest die beiden Buffs und zählt die Abklingzeit selbst mit (Beginn der letzten Finsternis); die Info-Zeile zeigt die Restdauer bzw. wann die Mondfinsternis wieder auslösen kann. Zu Beginn einer Finsternis ohne DoT kommt Insektenschwarm bei Sonnenfinsternis bzw. Mondfeuer bei Mondfinsternis, am Ende ohne DoTs Insektenschwarm nach der Mond- und Mondfeuer nach der Sonnenfinsternis (Guides).
- **Trefferwertung und Haste:** `/ch eule` (und das Einstellungsfenster unter *Eule: Rotation*) zeigt die Trefferwertung und das Cap gegen einen Boss (17 % minus 2 % je Rang Gleichgewicht der Kräfte minus 3 % durch den Feenfeuer-Debuff am Ziel, minus 1 % mit einem Draenei in der Gruppe; 26,23 Wertung je Prozent, also 263 bzw. 237 bei vollen Talenten). „Cap erreicht“ steht nur da, wenn der Debuff am Ziel liegt. Dazu die Zauberzeiten und wie viel Haste noch bis zu 1,0 s Zorn mit Natur-Gnade fehlt (32,79 Wertung je Prozent). Nur Anzeige.
- **Buff-Leiste:** Mal der Wildnis, Moonkingestalt (ein Klick wechselt in die Gestalt und bricht sie nie ab), Flask (Frostwyrm) und Essen.
- **Befehle:** `/ch rota auto|baer|eule`, `/ch eule` (Status, Treffer, Haste). Hinweise und Schwellen (Innervieren und Mana-Schwelle, Sternenregen, Naturgewalt, Taifun) stehen im Einstellungsfenster unter *Eule: Rotation*.
- Die Reihenfolge folgt der SimulationCraft-Liste von 2010 und den damaligen Guides; sie ist nicht im Spiel gegen Messwerte geprüft.

## Priest

- **Mode by talents:** the Shadow bar appears when Shadow is the tree with the most points or Shadowform is up; fixed with `/ch rota auto|shadow` or in the settings. Discipline and Holy get only the buff bar.
- **Buttons:** secure buttons with fixed macros (highest known rank, by name, so German and English clients work); only the glow shows the recommendation. Shadowform, Inner Fire, Fortitude, Vampiric Embrace (boss hint only), Shadowfiend, Vampiric Touch, Shadow Word: Pain, Devouring Plague, Mind Blast, Shadow Word: Death, Mind Flay, Mind Sear, a cooldown button (on-use trinkets, gloves, the potion), Dispersion, Power Word: Shield, Fade, Silence, Hymn of Hope (emergency only).
- **Rotation order** (SimulationCraft 3.3 shadow list, commit 906944d, plus the guides of that time): buffs before the pull > Shadowfiend (15 s into the fight, or below 60 % mana; setting) > Vampiric Touch (not up, or less left than its cast time plus latency) > Shadow Word: Pain (from 5 Shadow Weaving stacks on the target, then only while not up; after 12 s on one target without 5 stacks it is cast anyway) > Devouring Plague (while not up) > Mind Blast (rule below) > Shadow Word: Death (only while moving, optionally also as a filler) > Dispersion (mana below 25 % and no Shadowfiend available) > Mind Flay (AoE mode: Mind Sear). While moving only instants. DoTs are renewed only when they are gone, never clipped. A running Mind Flay is kept until its 2nd tick when something else becomes ready. **Wait tolerance** (settings, default 0.3 s) as for the Paladin. On purpose different from SimC: Dispersion sits before the filler (SimC puts it last, where it would never be reached because Mind Flay is always ready), and SimC's haste gate for Mind Blast / Shadow Word: Death is not implemented.
- **Mind Blast rule** (`/ch mindblast auto|always|never`, `/ch manareg on|off`): *auto* = with T9 always; with the T10 4-piece normally without, **unless nobody else in the group recovers mana** (`manareg` off, the default, means nobody else, so Mind Blast stays). Reason: Mind Blast is what triggers Replenishment through Vampiric Touch (1 % max mana per 5 s for the group); the 4-piece shortens Mind Flay by about 0.5 s, so the filler beats Mind Blast, but only if another source (retribution paladin, frost mage, restoration druid, ...) keeps Replenishment up. This is the owner's rule; **SimulationCraft does not contain it** (it casts Mind Blast with T9 and T10 alike, gate `spell_haste > 0.60` only), and the guides disagree (wowtbc and legacy-wow: skip with the 4-piece; others: never drop it). Set pieces are found by item ID (T9 Velen's / Zabra's Regalia, T10 Crimson Acolyte Regalia, all versions).
- **AoE mode** (`/ch aoe auto|on|off`): Mind Sear instead of Mind Flay. *Auto* counts enemies from the combat log (hostile units that hit a player in the last 4 s) and switches at 3 or more (setting).
- **Aggro:** in a group, Fade glows red when your scaled threat on the target or a boss (`boss1`-`boss4`) reaches the threshold (`/ch fade 50-100`, default 85) or you already hold aggro (status 2/3); from 95 % it comes before the other hints. Not solo. The info line shows the mob and the percentage.
- **Defensives (hints only, nothing is cast for you):** Dispersion in red below 30 % health; Power Word: Shield after damage (below 75 % health, or 15 % of max health within 4 s) without Weakened Soul; thresholds in the settings (*Shadow: defensives and aggro*).
- **Interrupt:** `/ch kick on|off` (default off): Silence glows red when the target or focus casts or channels something interruptible and has at least 0.3 s left. Bosses (and level ?? units) count as immune. The focus is cast with Shift-click.
- **Info line:** mana, Shadow Weaving stacks, DoT times, AoE, Mind Blast mode, Shadowfiend and Dispersion cooldowns, aggro.
- **Not verified in the client yet:** the Shadow Weaving debuff ID (15258), Fade rank 7 (25429), the notInterruptible return values (9th of `UnitCastingInfo`, 8th of `UnitChannelInfo`; only a boolean or a number is trusted, anything else counts as interruptible), whether `!` keeps a running Mind Flay from restarting, and whether Hymn of Hope can be cast in Shadowform (it is only recommended when `IsUsableSpell` says so). Test on a dummy first.

## Death Knight

The Blood (tank) and Unholy rotations are in place.

- **Mode by talents:** Blood (tank) and Unholy get their own button sets, Frost only the buff bar. Fixed with `/ch rota auto|blood|unholy|frost` or in the settings; `/ch aoe on|off` for the AoE mode.
- **Buttons:** secure buttons with fixed macros; only the glow will show the recommendation. Blood starts with the taunt (Dark Command, Death Grip) and defensive slots (Icebound Fortitude, Vampiric Blood, Rune Tap, Anti-Magic Shell) and Rune Strike. The Gargoyle button also uses on-use gloves (also engineering tinkers), on-use trinkets and Berserking / Blood Fury before the summon.
- **Runes:** the helper tracks every rune (Death runes included) and judges rune spells by the runes themselves, because the client reports a rune's recharge as the spell's cooldown.
- **Blood aggro opener** (on by default, *Death Knight: Blood*): at the pull Icy Touch, Icy Touch, Plague Strike, Blood Tap, Icy Touch (Death rune), Empower Rune Weapon, Icy Touch x3, then the rotation. It follows your own casts, leaves out what isn't ready at the pull (no Blood Tap or Empower Rune Weapon: the steps that need them), skips a step whose runes aren't there, survives one other spell in between and ends on a second one, when the pull breaks off or after combat. It only starts at a pull (first seconds of combat, target at full health), never again in the same fight.
- **Blood rotation:** diseases (with Glyph of Disease Pestilence refreshes them), Death Strike (red below the set health), Frost + Unholy pairs into Death Strike, Death runes into Icy Touch for threat, Heart Strike (Blood Strike without the talent; with Blade Barrier the last ready Blood rune first, so both are on cooldown), Horn of Winter, Blood Tap, Death Coil from 80 runic power, Empower Rune Weapon only when all runes are empty or in an emergency (or never). Rune Strike glows as a second button whenever it is usable and keeps 20 runic power when Icebound Fortitude or Anti-Magic Shell is about to be needed. AoE mode: Death and Decay, diseases, Pestilence to spread, Blood Boil.
- **Taunt and defensives (Blood):** the same boss rules as the Protection Paladin (Dark Command, Death Grip while it is on cooldown). One defensive at a time, never two together: magic hits (Festergut's Pungent Blight, Sindragosa's Frost Breath, Soul Reaper) Anti-Magic Shell, else Icebound Fortitude; physical ones (Saurfang's Frenzy, Gormok's Stomp off by default) Icebound Fortitude, else Vampiric Blood. Health thresholds: Icebound Fortitude, then Vampiric Blood after it (or the other way round); Rune Tap (and optionally Death Pact) lights up red next to them as an off-GCD heal; Mark of Blood optional. Settings: *Death Knight: Blood - taunt / defensives*.
- **Unholy rotation** (SimulationCraft 3.3 trunk order, May 2010): before the pull Bone Shield, Raise Dead without a ghoul and, on a boss, an Army of the Dead hint (never in combat). Then Icy Touch / Plague Strike when a disease has 2 s or less left (with Glyph of Disease Pestilence at 5 s, refreshing both), Ghoul Frenzy (if talented) when its buff on the ghoul has 10 s or less, Blood Strike for Desolation, Scourge Strike, Blood Strike, Summon Gargoyle, Empower Rune Weapon only when every rune is empty and the Gargoyle was already used, Death Coil (keeps 60 runic power while the Gargoyle is due), Horn of Winter. With **Reaping** the Blood Strikes turn Blood runes into Death runes and the Death runes go into Scourge Strike (Blood Tap when only one Blood rune is left). A **wait tolerance** (default 0.4 s) keeps the glow on a higher ability whose runes are about to come back. AoE mode: diseases, Pestilence to spread, Death and Decay, Blood Strike for Desolation, Blood Boil, Scourge Strike.
- **Summon Gargoyle:** by default on cooldown once you have 60 runic power and both diseases and Desolation are up; with a proc buff (Deathbringer's Will, Icy Rage, Piercing Twilight, Greatness, Paragon, Potion of Speed) at once, without waiting for procs otherwise. The Gargoyle button uses your on-use trinkets, gloves and racial in the same click; a Potion of Speed button lights up first in the opening 20 s, with Bloodlust/Heroism or when the target dies within a minute. Options: *wait for Bloodlust/Heroism after the first Gargoyle* (SimC rule: first 60 s or Bloodlust), and a *presence swap* (Unholy Presence for the summon, then back to Blood Presence; from WotLK Classic guides, off by default) that adds both presence buttons to the bar.
- **Buff bar:** presence (Frost for Blood, Blood for Unholy and Frost), Horn of Winter (Strength of Earth counts), flask (Stoneblood for Blood, Endless Rage otherwise), food, runeforge on your weapon; Unholy also Bone Shield, ghoul, your diseases on the target and Desolation.
- `/ch dk` shows mode, presence, runes, runic power and runeforge.

## Jäger (Hunter)

The base module is in place; the three rotations are still empty (the bar shows the buttons, nothing glows yet).

- **Mode by talents:** Beast Mastery, Marksmanship or Survival, by the tree with the most points; fixed with `/ch rota auto|bm|mm|sv` (German `tier|treff|ueberleben`) or in the settings. The buttons change only out of combat.
- **Buttons:** secure buttons with fixed macros (highest known rank, by name): Auto Shot (never toggles off), Hunter's Mark, Rapid Fire (with on-use trinkets), Misdirection (friendly focus, else the pet), Feign Death; each rotation adds its own shots.
- **Buff bar:** aspect (Dragonhawk, Hawk before it is learned; Aspect of the Viper below 10 % mana until 30 %, settings; yellow for another aspect, red without one or for Cheetah/Pack in combat; click casts the wanted aspect, Shift-click the other one), pet (red when missing, dead or unhappy, yellow when content or below 50 % health; click revives, calls or mends it), ammo (red empty, yellow low), flask, food.
- **Info line:** spec, aspect, pet health, the time to the next Auto Shot (from the shot events and the combat log), ammo and notes (too close, out of range, pet dead, no ammo). `/ch hunter` (German `/ch jaeger`) shows the status.

### Beast Mastery (BM)

Not built yet.

### Marksmanship (MM)

Priority after the SimulationCraft WotLK Marksmanship list (Kick, Hunter's Mark, Serpent Sting, Kill Shot, Chimera Shot, Aimed Shot / Multi-Shot, Readiness, Arcane Shot, Steady Shot; AoE with Multi-Shot and Volley). Off the GCD next to it: Rapid Fire (with on-use trinkets), Kill Command, Silencing Shot as damage, Potion of Speed under Heroism.

- **Readiness** (SimC `readiness,wait_for_rapid_fire=1`): recommended only while your Rapid Fire buff is up and Rapid Fire's cooldown is running (you used it, it was not reset yet), once Chimera Shot and Aimed Shot are spent (more than 5 s cooldown left) or at the latest when Rapid Fire ends within 3 s. It ranks right after the big shots: a ready Kill Shot, Chimera or Aimed Shot still goes first, Arcane Shot and Steady Shot come after it. Readiness resets Rapid Fire; the second Rapid Fire shows blue ("next") while the first buff still runs and glows as soon as it ends (SimC never casts Rapid Fire over its own buff). Up to 4.4 Readiness stood behind Arcane Shot and needed both big shots on a long cooldown at the same moment, so it practically never showed.
- **Kick** (Silencing Shot, MM talent): the button casts on the target, Shift-click on the focus (`[mod:shift,@focus,harm,nodead][@target,harm,nodead]`, like the priest's Silence). It glows red when the target casts or channels something interruptible, otherwise when a hostile focus in range does (the note names the focus and says Shift-click). Setting *Silencing Shot*: damage (also glows on cooldown next to the rotation, SimC), interrupt only, or off.
- Settings: AoE mode (`/ch aoe auto|on|off`), Multi-Shot / Volley thresholds, Arcane Shot (automatic by the SimC condition, always, only while moving, never), Trueshot Aura in the buff bar. `/ch mm` (German `/ch treff`) shows the status.
- Beast Mastery and Survival have no interrupt of their own in 3.3.5 (Silencing Shot is a Marksmanship talent), so their bars have no Kick button.

### Survival (SV)

Not built yet.

## Installation

1. Download `ClassHelper-vX.Y.zip` from the [latest release](https://github.com/Richie1710/ClassHelper/releases/latest).
2. Unzip it into `World of Warcraft\Interface\AddOns\` – it already contains the `ClassHelper` folder.
3. Restart the game completely (a new addon folder is not picked up by `/reload`).

Updating: unzip the new release over the old folder; your settings are kept.

**Coming from MageHelper:** delete the old `MageHelper` folder in `Interface\AddOns`. To keep your settings, before starting the game rename `MageHelper.lua` to `ClassHelper.lua` in `WTF\Account\<account>\SavedVariables\` and in each character's `SavedVariables` folder, and inside those files replace `MageHelperDB` with `ClassHelperDB` and `MageHelperLegacyDB` with `ClassHelperLegacyDB`. The old commands `/mh` and `/magehelper` keep working next to `/ch` and `/classhelper`. If the old `MageHelper` folder is still installed, ClassHelper prints a warning in chat at login.

From source instead: clone into a folder named exactly `ClassHelper` (WoW only loads it when the folder matches `ClassHelper.toc`):

```bash
git clone https://github.com/Richie1710/ClassHelper.git ClassHelper
```

Ace3 is embedded – no other addons are required.

## Usage

| Command | What it does |
| --- | --- |
| `/ch help` | List all commands |
| `/ch config` | Open the settings window |
| `/ch rota auto\|fire\|arcane\|frost` | Rotation: automatic by talents, or fixed (Paladin: `auto\|prot\|ret\|holy`) |
| `/ch judgement wisdom\|light`, `/ch aoe on\|off` | Paladin: Judgement, AoE mode |
| `/ch rota auto\|shadow` | Priest: Shadow mode (automatic by talents or Shadowform) |
| `/ch aoe auto\|on\|off` | Priest: AoE mode (Mind Sear; automatic from 3 enemies fighting) |
| `/ch mindblast auto\|always\|never`, `/ch manareg on\|off` | Priest: Mind Blast rule (T9 always, T10 4-piece without unless nobody else recovers mana), other mana recovery in the group |
| `/ch fade 50-100`, `/ch kick on\|off`, `/ch shadow` | Priest: Fade threat threshold, Silence hint, status |
| `/ch pallypower on\|off`, `/ch pal` | Paladin: use PallyPower's settings; show seal, aura and blessings in use |
| `/ch rota auto\|baer`, `/ch aoe auto\|an\|aus`, `/ch spott an\|aus`, `/ch zermalmen 20-100`, `/ch baer` | Druid (bear): mode, AoE mode, taunt hints, Maul rage threshold, status |
| `/ch rota auto\|baer\|katze\|eule`, `/ch eule` | Druid: mode (bear, cat, owl), owl status with hit cap and haste hints |
| `/ch katze`, `/ch aoe auto\|an\|aus` (in Cat Form) | Druid (cat): status, AoE mode of the cat rotation |
| `/ch rota auto\|blood\|unholy\|frost`, `/ch aoe on\|off`, `/ch dk` | Death Knight: mode, AoE mode, status |
| `/ch rota auto\|bm\|mm\|sv`, `/ch hunter` | Hunter: mode (German `auto\|tier\|treff\|ueberleben`), status with aspect, pet, Auto Shot and ammo (German `/ch jaeger`) |
| `/ch burn auto\|mana [percent]` | Arcane burn/conserve: time-to-die estimate or mana threshold only (10–90%) |
| `/ch steal on\|off\|all\|worth` | Spellsteal hint on/off; *all* also recommends unlisted stealable buffs, *worth* only the list (German: `/ch raub an\|aus\|alle\|lohnend`) |
| `/ch fm` | Open the Focus Magic target picker |
| `/ch t9` | Show T9 pieces found and the Molten Armor status |
| `/ch theme standard\|pink\|blue\|red` | Color theme |
| `/ch flask auto\|frost\|rage\|stone\|mojo\|resi\|any` | Which flask the buff bar expects |
| `/ch potion auto\|speed\|wild\|mana\|indestructible\|none` | Potion for the cooldown buttons and the buff bar (German: `/ch trank auto\|tempo\|wild\|mana\|unzerstoerbar\|aus`) |
| `/ch lang auto\|de\|en` | Display language (default: client language) |
| `/ch analyse` | Open the analyzer window |
| `/ch debug on` | Live line explaining why something is recommended |

`/magehelper` works as an alias for `/ch`.

## Development

There is no build step; the game loads the files straight from the folder. `tools/smoke.py` runs the addon (including the embedded Ace3) outside the game in Lua 5.1 against a fake WoW API (`tools/wowstub.lua`), once as a German and once as an English client:

```bash
py -m venv venv
venv\Scripts\pip install lupa
venv\Scripts\python -I tools\smoke.py
```

It replays a fight, every slash command, the settings window, profile switching, the Focus Magic picker and the Spellsteal helper, and exits with code 1 on any failed check or Lua error. It does not replace testing in the game.

**Releases:** bump `## Version` in `ClassHelper.toc`, then push a matching tag (`git tag v3.4 && git push origin v3.4`). A GitHub Action runs the smoke test, checks that the tag matches the TOC version and attaches `ClassHelper-v3.4.zip` (just the addon folder) to the release.

## Credits

- Embedded libraries: [Ace3](https://www.wowace.com/projects/ace3) (Release-r960) by the Ace3 Development Team, see [`Libs/Ace3-LICENSE.txt`](Libs/Ace3-LICENSE.txt).
- Original addon (KahuRota) by Kahu/Shiro.

## AI disclaimer

Parts of this addon's source code, its tests and this README were created or revised with the help of generative AI (an AI coding assistant), under the direction of the maintainer. This includes the German/English localization, the Focus Magic target picker, the move to Ace3 and the out-of-game smoke test. Changes are checked with the automated smoke test outside the game; they are not guaranteed to have been tested in every in-game situation. Please report problems as an issue.

This notice is given voluntarily for transparency.

## License

ClassHelper is released under the [MIT License](LICENSE) – you may use, change and share it as long as the copyright notice (Kahu/Shiro) and the license text stay included. The embedded Ace3 libraries keep their own license ([`Libs/Ace3-LICENSE.txt`](Libs/Ace3-LICENSE.txt)).

---

## Deutsch (Kurzfassung)

Helfer für Feuer-, Arkan- und Frostmagier in **WotLK 3.3.5a**, für deutsche und englische Clients:

- **Rota-Leiste** mit Empfehlung für den nächsten Zauber
- **Arkan- und Frost-Rota** mit eigenen Buttons; Feuer, Arkan oder Frost wird automatisch nach der Skillung gewählt (`/ch rota auto|feuer|arkan|frost`)
- **Frost:** Wasserelementar, wenn kein Pet da ist (im Kampf dringend, außerhalb nur als Hinweis vor dem Pull mit angreifbarem Ziel); Eisige Adern, Spiegelbild und Schmuckstücke mit Benutzen-Effekt sofort; Tiefkühlen, dann Frostblitz bei Eisige Finger oder eingefrorenem Ziel; Kälteeinbruch, wenn Tiefkühlen noch über 15 s Abklingzeit hat und Eisige Adern abklingt; Frostfeuerblitz bei Hirnfrost (vorher Feuerball); sonst Frostblitz
- **Burn oder Sparen** bei Arkan: Burn über der Mana-Schwelle und während Arkane Macht/Heldentum; automatisch darunter weiter, solange dein Mana bis zum Tod des Bosses reicht, oder nur nach Mana-Schwelle (`/ch burn auto|mana [Prozent]`)
- **Zauberraub-Hilfe** (Feuer und Arkan): lohnende stehlbare Buffs auf dem Ziel (z. B. Netherkraft bei Jaraxxus, Heldentum/Kampfrausch der Fraktionschampions) lassen den Raub-Button rot leuchten, außer Reichweite (30 m) blau; der Button wirkt aufs Ziel, mit Shift auf Mouseover; Hinweis, wenn nur der Fokus so einen Buff hat; Symbol mit dem stehlbaren Buff über der Leiste (`/ch raub an|aus|alle|lohnend`)
- **Buff-Leiste**
- **Glühende Rüstung mit T9-Bonus:** T9 automatisch an- und danach wieder ausziehen
- **Farbschemata** Standard, Rosa, Blau und Rot (`/ch theme`); die Signalfarben bleiben immer gleich
- **Flask pro Charakter einstellbar** (`/ch flask`), automatisch passend zu Klasse und Skillung
- **Trank pro Charakter** (`/ch trank auto|tempo|wild|mana|unzerstoerbar|aus`): die Cooldown-Buttons aller Rotas benutzen ihn mit; automatisch Wilde Magie für Feuer, Geschwindigkeit für Arkan und Frost; die Buff-Leiste prüft seinen Buff
- **MF-Ziel-Auswahl** mit den Filtern „nur Mages“ und „nur Heiler ohne MF“
- **ICC-Hinweise**
- **Seuchenmord-Tränengas** (nur normal): knapp über 80 % / 35 % Unsichtbarkeit, nach dem Gas abbrechen und allein Schaden machen; Countdown bis zum Wiederangriff, bei zu hoher Bedrohung Eisblock (`/ch tränengas an|aus|0.5-5`)
- **Analyzer**
- **Einstellungsfenster mit Profilen** (`/ch config`)

Klassen-Rotationshelfer für WotLK 3.3.5a, früher *MageHelper*. Er wählt das Modul passend zu Klasse und Skillung; derzeit **Magier** (Feuer, Arkan, Frost), **Paladin** (Schutz, Vergeltung, Heilig nur Buff-Leiste) **Druide** (Bär, Katze und Eule, siehe Abschnitte *Druide (Bär)*, *Druide (Katze)* und *Druide (Eule)*), **Priester** (Schatten, siehe unten) **Todesritter** (Blut-Tank, Unheilig) und **Jäger** (Grundmodul: Modus nach Skillung `/ch rota auto|tier|treff|ueberleben`, Buttons, Buff-Leiste mit Aspekt samt Viper-Umschaltung, Tier und Munition, Uhr für den Automatischen Schuss, `/ch jaeger`; die Rotationen für Tierherrschaft, Treffsicherheit und Überleben folgen). Paladine: Buttons und Buff-Leiste je Skillung, Richturteil wählbar (`/ch richturteil weisheit|licht`), AoE-Modus (`/ch aoe an|aus`); ist **PallyPower** geladen, werden Siegel, Aura, Zorn der Gerechtigkeit und die dir zugewiesenen Segen von dort gelesen (nie verändert, abschaltbar mit `/ch pallypower aus`). Vergeltung folgt der SimulationCraft-3.3-Reihenfolge (Siegel, Zornige Vergeltung samt Schmuckstücken, Richturteil > Kreuzfahrerstoß > Göttlicher Sturm > Weihe > Hammer des Zorns unter 20 % > Exorzismus mit Kunst des Krieges > Heiliger Zorn gegen Untote/Dämonen > Göttliche Bitte; AoE mit Heiligem Zorn weiter vorn) mit einstellbarer Wartetoleranz (Standard 0,4 s). Schutz: Spott-Empfehlung nach den echten Stapeln auf beiden Tanks (Fauldarm, Todeswisper, Sindragosa, Gormok erst wenn deine eigenen weg sind; Seuchenmord abwechselnd A2/B2/A3/B3), nie solange du laut Bedrohung tankst. **Todesritter:** Grundmodul vorhanden (Modus nach Skillung `/ch rota auto|blut|unheilig|frost`, Buttons, Runen-Logik, Buff-Leiste mit Präsenz, Horn des Winters, Runenschmiede; `/ch dk`). **Blut-Tank:** Aggro-Opener beim Pull (Eisige Berührung x2, Seuchenstoß, Blutzapfer, Eisige Berührung, Runenwaffe ermächtigen, Eisige Berührung x3; nur mögliche Schritte, nie zweimal im Kampf), Rota mit Krankheiten, Todesstoß, Herzstoß, Runenschlag als zweiter Button; Spott mit Dunkler Befehl/Todesgriff; immer nur eine Verteidigung (Antimagische Hülle bei magischem Schaden, Eisige Gegenwehr/Vampirblut bei körperlichem, Runenzapfer als Heilung daneben). Unheilig-Rota nach SimulationCraft 3.3 (Krankheiten, Verwüstung, Ernte, Geißelstoß, Gargoyle mit Schmuckstücken, Trank des Tempos und optional Präsenzwechsel).

Priester (Schatten): Rota-Leiste nach Talenten oder Schattengestalt (`/ch rota auto|schatten`), Reihenfolge nach SimulationCraft 3.3: Buffs vor dem Pull, Schattengeist (nach 15 s Kampf oder unter 60 % Mana), Vampirberührung, Schattenwort: Schmerz (ab 5 Schattenwebung-Stapeln), Verschlingende Seuche, Gedankenschlag, Schattenwort: Tod beim Laufen, Dispersion bei wenig Mana, Gedankenschinden (AoE: Gedankenexplosion, `/ch aoe auto|an|aus`), beim Laufen nur Sofortzauber. **Gedankenschlag-Regel** (`/ch mindblast auto|immer|nie`, `/ch manareg an|aus`): mit T9 immer; mit dem T10-4-Set normalerweise ohne, außer niemand sonst gibt Mana zurück (Gedankenschlag löst über Vampirberührung das Auffüllen aus; SimC kennt diese Regel nicht). Verblassen leuchtet in Gruppen ab einstellbarer Bedrohung (`/ch fade 50-100`, Standard 85), Dispersion und Machtwort: Schild als Verteidigungs-Hinweise, Stille auf unterbrechbare Zauber (`/ch kick an|aus`). Es wird nie automatisch gewirkt; nicht alles ist im Client geprüft (siehe Abschnitt Priest).

**Installation:**
1. `ClassHelper-vX.Y.zip` aus dem [neuesten Release](https://github.com/Richie1710/ClassHelper/releases/latest) laden und nach `Interface\AddOns\` entpacken – der Ordner `ClassHelper` ist schon drin.
2. Das Spiel komplett neu starten.

Alle Befehle zeigt `/ch help`.

**Lizenz:** MIT (siehe [LICENSE](LICENSE)). Nutzen, ändern und weitergeben ist erlaubt, solange der Copyright-Hinweis (Kahu/Shiro) und der Lizenztext erhalten bleiben.

**KI-Hinweis:** Teile des Quellcodes, der Tests und dieser README wurden unter Anleitung des Maintainers mit Unterstützung generativer KI (eines KI-Programmierassistenten) erstellt oder überarbeitet. Das betrifft unter anderem:
- die deutsch-englische Lokalisierung
- die MF-Ziel-Auswahl
- den Umbau auf Ace3
- den Test außerhalb des Spiels

Änderungen werden mit dem automatisierten Test außerhalb des Spiels geprüft. Dass sie in jeder Spielsituation getestet wurden, ist nicht garantiert. Probleme bitte als Issue melden. Dieser Hinweis erfolgt freiwillig zur Transparenz.
