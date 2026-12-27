# NgcFarm_Buff

NgcFarm module: one key casts the next missing buff, eats buff food, applies poisons and
sharpening stones (main and off hand separately), with Stealth and recovery food rules.
Works on its own. Based on ForeverBuff 0.17.0 by FeuerRabe (MIT, see LICENSE) and the local ForeverBuff_ngcified extension.

- Settings: `/ngcbuff`, the Buff shortcut / page in NgcFarm, or the minimap button (if LibDBIcon is loaded by another addon).
- Keys: "NgcFarm Buff — next action" and "NgcFarm Buff — food" (default Shift+R, recovery food). Set them in /ngcbuff > General or Esc > Options > Keybindings > AddOns > NgcFarm_Buff.
- Mini mode: Options > Reminder > "Mini mode" (or `/ngcbuff mini`): one small icon with a red border per missing buff in place of the reminder. Alt + drag moves, Alt + drag on the corner grip (or the slider) resizes; with the options open no Alt is needed. Shows all missing buffs or only the next one the key casts (`/ngcbuff mini all | next`).
- Cooldowns: the reminder's icons (mini and text line) show the cooldown of the spell or item, or the global cooldown.
- Item picker: click the icon of a buff food, poison or stone in the reminder (mini or text line) to choose that item from the bags (per hand for poisons and stones). Only chooses, never uses. A chosen item missing from the bags shows as "not in bags".
- Saved variables: `NgcFarmBuffDB` (account: learned enchant slots, mini mode on/place/size), `NgcFarmBuffCharDB` (per character: everything else).
- Protected actions only from the key (secure button PreClick), never from events or timers.

Feature map: [docs/INVENTORY.md](docs/INVENTORY.md).

Tests: `pip install lupa && python3 -I tests/run_tests.py`. Release zip: `python3 tools/build_release.py`.
Icon source: `tools/make_icon.py` (Media/buff_source_1024.png → buff.tga 64 px, buff_logo.tga 128 px).
