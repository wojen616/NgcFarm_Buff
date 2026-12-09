local ADDON, ns = ...
-- NgcFarm_Buff. Derived from ForeverBuff 0.17.0 by FeuerRabe (Custom.lua), MIT License:
-- see LICENSE. Changes for NgcFarm_Buff are marked where they matter.


-- Extra buffs for every character, by spell id.
--
-- Ticking spells in the options dialog (/ngcbuff) is the usual way, but it is saved
-- per character. What stands here applies to all of them at once, which is
-- handy with several characters of the same class.
--
-- Find ids in game with /ngcbuff scan, then add them below, one per line:
--
--   ns.CUSTOM = {
--       1126,   -- Mark of the Wild
--       1459,   -- Arcane Intellect
--   }
--
-- Any rank of a spell will do, the best rank known is cast. Spells without
-- range, and the self-only sets in Data.lua such as the hunter aspects, are
-- cast on the player only, everything else on the group too. Ids a character
-- does not know are ignored.

ns.CUSTOM = {
}
