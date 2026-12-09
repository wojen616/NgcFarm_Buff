# NgcFarm_Buff: feature map, migration, deployment

## Features (old -> new)
| Feature | Was | Now |
|---|---|---|
| Buff list, order, targets, group buffs, threshold | ForeverBuff Scan/Button/Options | Scan.lua, Planner.lua, Options (Buffs, General) |
| Reminder (text/icons, scale, position, lock, Edit Mode, rest/mount/taxi) | FB Remind.lua | Warning.lua (list from Planner.Lacking) |
| Unreachable members hidden | ngcified hook on FB warning (text mode only) | Planner (key + warning, both modes) |
| Buff food, go on after Well Fed | FB Food + ngcified Stealth | Food.lua + Stealth.lua |
| Poisons, stones/oils per hand | FB WeaponItems + ngcified Weapons | Weapons.lua (one item + one poison per hand, learned enchant slots) |
| Stealth before actions / after starting to eat | ngcified wrapper of FB PreClick | Stealth.lua called from our own PreClick |
| Priority world/instance, skip food in instances | ngcified Priority (after FB's choice) | Priority.lua + Planner.Next |
| Recovery food (Shift + key, threshold) | ngcified 1.5.1 Recovery | Recovery.lua |
| Thanks, minimap, Custom.lua, watch list | FB | same files |

## Saved variables
| Old | New |
|---|---|
| ForeverBuffDB (per char): enabled, minLeft, remind, hideResting, hideMounted, warnScale, iconsOnly, lockWarning, warnPos, buffTarget, thank, groupFrom, minimap, disabled, target, custom, order, watch, food, mainItem, offItem, mainPoison, offPoison | NgcFarmBuffCharDB, same keys |
| ForeverBuff_ngcifiedDB (per char): stealthFirst, hideUnreachable, recovery*, priority*, separatePriority, skipFoodInstance | NgcFarmBuffCharDB, same keys |
| ForeverBuff_ngcifiedDB.stoneMain / stoneOff | mainItem / offItem (conflict noted in /ngcbuff status) |
| ForeverBuff_ngcifiedAccount.typeOf / ids | NgcFarmBuffDB.typeOf / ids (only if empty) |

Import runs once per character (NgcFarmBuffCharDB.migration), only from addons that are loaded. Old files are never written.

## Order per device (main PC, Deck, second PC)
1. Install NgcFarm_Buff (updater or copy). Leave ForeverBuff and ForeverBuff_ngcified in place and enabled.
2. Log in on a character. NgcFarm_Buff imports its settings and **stands by** (does nothing, ForeverBuff still works). A window offers the switch.
3. Click **Switch now (reload)** (or `/ngcbuff switch`): ForeverBuff's key moves to NgcFarm_Buff, the old addons are turned off for this character only, UI reloads.
4. Repeat 2–3 on each character that used ForeverBuff (each imports its own settings).
5. Copying files to the Deck does not change which addons are enabled there: do steps 2–4 on the Deck too.
6. When all characters are switched, the old addon folders can be deleted by hand (optional). Back: `/ngcbuff rollback confirm`.
