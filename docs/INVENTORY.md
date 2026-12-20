# NgcFarm_Buff: feature map

## Features (old -> new)
| Feature | Was | Now |
|---|---|---|
| Buff list, order, targets, group buffs, threshold | ForeverBuff Scan/Button/Options | Scan.lua, Planner.lua, Options (Buffs, General) |
| Reminder (text line; icons-only row removed in 1.6.0 -> mini mode; scale, position, lock, Edit Mode, rest/mount/taxi) | FB Remind.lua | Warning.lua (list from Planner.Lacking) |
| Item picker on reminder icons: buff food / poison per hand / stone-oil per hand fitting the weapon, None; "not in bags" state (1.10.0) | new | Warning.lua (ns.Picker), Mini.lua, Planner.Lacking (short entries), Food.FoodShort, Weapons.WeaponItemShort / FittingItems |
| Mini mode: small icons, red border = missing, amber = running out, tooltip, Alt + drag / corner grip, account-wide place + size; all / single next buff (1.5.0) | new (1.4.0) | Mini.lua (same list and rules as the warning, via ns.UpdateWarning) |
| "Only on self" tick per buff (only buffs that can go on others; was "party" in 1.7.0; old target "self" migrates) | new (1.7.0, 1.8.0) | Scan.lua Add (partyOff -> target "self"), Options.lua rows |
| Unreachable members hidden | ngcified hook on FB warning (text mode only) | Planner (key + warning, both modes) |
| Buff food, go on after Well Fed | FB Food + ngcified Stealth | Food.lua + Stealth.lua |
| Poisons, stones/oils per hand | FB WeaponItems + ngcified Weapons | Weapons.lua (one item + one poison per hand, learned enchant slots) |
| Stealth before actions / after starting to eat | ngcified wrapper of FB PreClick | Stealth.lua called from our own PreClick |
| Priority world/instance, skip food in instances | ngcified Priority (after FB's choice) | Priority.lua + Planner.Next |
| Recovery food | ngcified 1.5.1 Recovery (threshold, Shift + key) | Recovery.lua: food key (Shift+R) or Eat now modifier, no threshold |
| Thanks, minimap, Custom.lua, watch list | FB | same files |

## Deployment
Install NgcFarm_Buff (LAN updater or copy) and log in: it works at once, with no migration step.
Turn ForeverBuff and ForeverBuff_ngcified off in the AddOns list yourself if they are still on, or two systems act on their keys.
