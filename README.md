# NgcFarm_Buff

NgcFarm module: one key casts the next missing buff, eats buff food, applies poisons and
sharpening stones (main and off hand separately), with Stealth and recovery food rules.
Replaces ForeverBuff + ForeverBuff_ngcified. Based on ForeverBuff 0.17.0 by FeuerRabe (MIT, see LICENSE).

- Settings: `/ngcbuff`, the Buff shortcut / page in NgcFarm, or the minimap button (if LibDBIcon is loaded by another addon).
- Key: Key Bindings > AddOns > NgcFarm_Buff > "NgcFarm_Buff — next action". ForeverBuff's key moves over by itself.
- Saved variables: `NgcFarmBuffDB` (account: learned enchant slots, migration log), `NgcFarmBuffCharDB` (per character: everything else).
- Protected actions only from the key (secure button PreClick), never from events or timers.

Migration, switch order per device and the feature map: [docs/INVENTORY.md](docs/INVENTORY.md).

Tests: `pip install lupa && python3 -I tests/run_tests.py`. Release zip: `python3 tools/build_release.py`.
Icon source: `tools/make_icon.py` (Media/buff_source_1024.png → buff.tga 64 px, buff_logo.tga 128 px).
