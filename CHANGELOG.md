# Changelog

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
