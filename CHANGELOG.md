# Changelog

## 1.11.1 — Tooltips (2026-12-30)
- Shorter Stealth instructions, current and next buff targets, and Shift details that collapse on release.

## 1.11.0 (2026-12-27)
- The icons of missing buffs (mini icons and the text line's icon) show a cooldown sweep: the cooldown of the spell or item, or the global cooldown. When both run, the one that ends later; countdown numbers (the game's own setting) only on a real cooldown. Not on watched auras, samples and chosen items that are not in the bags.

## 1.10.1 (2026-12-21)
- Clearer texts: the addon list shows *NgcFarm Buff* (like the other modules), the module page title is
  *BUFF*; chat messages and `/ngcbuff` help say "reminder", the name used in the options, instead of
  "warning"; shorter TOC note. No behaviour changes (`/ngcbuff warn` stays).

## 1.10.0 (2026-12-20)
- Reminder icons of items are clickable (mini icons and the text line's icon): a click opens a menu to choose the item. Buff food -> only buff foods in the bags (Well Fed per the item tooltip); poison -> only poisons, per hand (main / off hand separately); weapon item -> only stones / weightstones / oils that fit the weapon in that hand. Each entry shows icon, name and count; "None" clears the choice. Spells, imbues and watched auras have no menu (clicks pass through as before); recovery food is never in the reminder (picked automatically).
- The choice is saved in the same per-character setting as Options > Items (food, mainPoison / offPoison, mainItem / offItem), the reminder updates at once and it survives /reload. The menu only chooses: nothing is used or cast by a click. Alt + click / drag still moves.
- A chosen item that is due but not in the bags is shown as "not in bags" (grey icon, red border, tooltip), after what the key does; it is never replaced by another item, and the key passes it over.

## 1.9.0 (2026-12-13)
- Mini mode "All missing buffs" / "Single buff (next to cast)" are radio buttons: a click selects that option, clicking the selected one keeps it, exactly one is always selected (set at once on click, not only on the next refresh). Same saved value (NgcFarmBuffDB.mini.show) and default (all); the icons switch at once.

## 1.8.0 (2026-12-13)
- The per-buff tick is now "Only on self" (was "party", inverted): ticked = only on you, unticked (default, also for new buffs) = also on party members by the target button (group / mana users). Only on buffs that can go on party members.
- Saved as before (NgcFarmBuffCharDB.partyOff[key] = true means only on self), so 1.7.0 choices keep their behaviour with no migration; an old "self" target still becomes "Only on self".
- Buffs tab description explains it and wraps to the window's width.

## 1.7.0 (2026-12-13)
- Buffs tab: the description under "Ticked buffs are cast from top to bottom" wraps to the window's width instead of running past its edge; the list starts below it.
- New "party" tick on every buff that can go on party members (Fortitude, Arcane Intellect, Mark of the Wild, Blessings, ...): ticked = also on party members (as before), unticked = only on yourself. Self-only buffs (Inner Fire, armors, shouts) and weapon imbues have none. Saved per buff per character (NgcFarmBuffCharDB.partyOff[key]); key, reminder and mini icons follow it; group versions only with party ticked.
- The target button of such a buff switches group <-> mana users; it is greyed "self" while party is unticked and keeps its choice for when party is ticked again.
- Old settings: a buff set to "self" with the target button becomes party unticked (same behaviour); other targets, order and ticks are kept.

## 1.6.0 (2026-12-13)
- Removed Options > Reminder "Show icons only, one per missing buff": Mini mode ("All missing buffs" / "Single buff (next to cast)") does the same. The reminder is the text line again (icon + name, missing / time left); its size, place, lock, Edit Mode and other options are unchanged.
- Old settings: the per-character iconsOnly entry is removed at login. A character that had it on, while Mini mode was off, gets Mini mode with all missing buffs (once, with a chat note); an existing Mini mode setup is left as it is.

## 1.5.0 (2026-12-13)
- Mini mode shows "All missing buffs" (as before, default) or "Single buff (next to cast)": only what the key casts or applies next (Planner.NextPlanned, the key's own choice without recovery food). If the key can do nothing now (member out of range, cooldown, a watched aura), the first missing buff instead, so nothing missing goes unseen. Options > Reminder under "Mini mode", or /ngcbuff mini all | next; saved account-wide (NgcFarmBuffDB.mini.show).
- Mini tooltip for buff food also names the food.

## 1.4.0 (2026-12-13)
- Mini mode (Options > Reminder > "Mini mode: small icons with a red border", or /ngcbuff mini): one small icon per missing buff in place of the reminder, red border = missing, amber border with time = running out. Same list and rules as the reminder (Planner), icons come and go with it.
- Tooltip with the buff's name, who or which hand, and missing / time left.
- Alt + drag moves, Alt + drag on the corner grip resizes (16-64 px; also a slider). With the options window open (samples when nothing is missing) or in Edit Mode no Alt is needed. "Lock the reminder in place" locks it too. Plain frames: a click never casts or uses anything, and without Alt clicks pass through.
- On/off, place and size saved account-wide (NgcFarmBuffDB.mini): the same on every character and after /reload. /ngcbuff mini on | off | <size> | reset.

## 1.3.0 (2026-12-10)
- Shorter option tooltips; details under Shift ("Shift: details", Shift redraws the open tooltip):
  Stealth (meal protection, cooldown, /reload rule), Recovery food / Eat now (which food, what a
  press does during the meal), weapon items and poisons (what fits where, stacking), buff food,
  Hide unreachable members (line of sight rule), separate priority (arenas / battlegrounds).
- Shorter: Renew below, Group buffs, Skip buff food, the priority row's target button.

## 1.2.0 (2026-12-09)
- Recovery food: no health threshold and no health reads (WoW Forever hides health). Eaten only on the food key or with the Eat now modifier; a modifier that is part of the main key is ignored. A recovery meal is protected until the eating ends or is interrupted. "Recovery food" is no longer a priority category (old saved orders keep the rest).
- Migration removed: no import, standby, switch window, rollback or key moving; no dependency on ForeverBuff / ForeverBuff_ngcified. Existing settings (also imported ones) are kept; old migration markers are ignored. Old addons and their files are left alone.

## 1.1.0 (2026-12-09)
- New keybinding "NgcFarm Buff — food" (own secure button NgcFarmBuffFoodButton), default Shift+R: eats the best recovery food.
- Cause of the dead Shift+R in ngcified: "Shift + ForeverBuff key" needed WoW to fall back from Shift+R to R, but Shift+R is bound by default (Re-whisper), so that binding ran instead.
- Shift+R is put on once per binding set (account/character): taken from ForeverBuff's button if it had it; another action keeps it until you confirm a dialog that names it. Cleared or changed keys stay that way.
- Options > General: both keys with Change / Clear / Shift+R; same bindings as Esc > Keybindings. Changes blocked in combat.
- /ngcbuff status: keys, target buttons, override and Shift+R conflicts.

## 1.0.0 (2026-12-09)
- First version: ForeverBuff 0.17.0 and ForeverBuff_ngcified 1.5.1 merged into one NgcFarm module.
- One planner for the key and the warning (buffs, recovery, buff food, poisons, stones; separate priority in dungeons/raids).
- Unreachable members filtered in the key and the warning, text and icon mode.
- One-time import from ForeverBuffDB / ForeverBuff_ngcifiedDB / ForeverBuff_ngcifiedAccount; standby while the old addons are loaded; switch, key move, rollback.
- Gold shield icon (TOC, NgcFarm page and shortcut, options header, minimap).
