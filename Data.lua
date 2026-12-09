local ADDON, ns = ...
-- NgcFarm_Buff. Derived from ForeverBuff 0.17.0 by FeuerRabe (Data.lua), MIT License:
-- see LICENSE. Changes for NgcFarm_Buff are marked where they matter.


-- Seed buff list.
--
-- Forever keeps the Classic Era spell ids, ranks and learn levels for classic
-- spells; new Forever spells have 7-digit ids. Everything below is checked
-- against Forever client data (Wowhead's Forever database and ForeverChanges,
-- beta build 70124). Confirmed in game on top of that: Mark of the Wild,
-- Thorns, Power Word: Fortitude and Rockbiter Weapon.
--
-- Every entry still lists candidate cast ids. At login Scan.lua keeps the first
-- one the character actually knows, casts the best rank of it, and drops the
-- entry when none match, so a spell a character lacks costs nothing.
--
-- Fixing or extending the list in game:
--   /ngcbuff          tick any spell from the spellbook
--   /ngcbuff scan     lists every candidate spell with the ids of all its ranks
--
-- target: "self"       cast on the player only (armor, aspects, shouts)
--         "any"        cast on the player and on group members
--         "mana"       like "any", but only on those with a mana bar
--         "mainhand"   applied to the weapon in that slot, not to a unit
--         "offhand"
--         "bothhands"
--
-- The hand can be changed per spell in the options dialog, which is also how a
-- weapon buff that is not listed here gets marked as one.
--
-- Order is priority order: the first entry that is missing somewhere wins.

ns.SEED = {
	-- Druid
	{ key = "markofthewild", class = "DRUID",   target = "any",  ids = { 1126 },        auras = { 1126, 21849, 21850 } },
	{ key = "thorns",        class = "DRUID",   target = "any",  ids = { 467 },         auras = { 467 } },

	-- Mage
	{ key = "arcaneint",     class = "MAGE",    target = "any",  ids = { 1459 },        auras = { 1459, 23028 } },
	{ key = "magearmor",     class = "MAGE",    target = "self", ids = { 6117, 7302, 168 }, auras = { 6117, 7302, 168 } },

	-- Priest. 21562 is Prayer of Fortitude rank 1 on Forever (retail reuses it
	-- for the single buff), so it only counts as an aura here, never as the cast.
	{ key = "fortitude",     class = "PRIEST",  target = "any",  ids = { 1243 },        auras = { 1243, 21562, 21564 } },
	{ key = "divinespirit",  class = "PRIEST",  target = "any",  ids = { 14752 },       auras = { 14752, 27681 } },
	{ key = "shadowprot",    class = "PRIEST",  target = "any",  ids = { 976 },         auras = { 976, 27683 } },
	{ key = "innerfire",     class = "PRIEST",  target = "self", ids = { 588 },         auras = { 588 } },

	-- Paladin. Only one Blessing per Paladin fits on a target, so these form an
	-- exclusive set below: whichever is ticked highest gets cast. The Greater
	-- Blessing of the same kind counts as the Blessing being there.
	{ key = "blessingkings", class = "PALADIN", target = "any",  ids = { 20217 },       auras = { 20217, 25898 } },
	{ key = "blessingmight", class = "PALADIN", target = "any",  ids = { 19740 },       auras = { 19740, 25782, 25916 } },
	{ key = "blessingwis",   class = "PALADIN", target = "any",  ids = { 19742 },       auras = { 19742, 25894, 25918 } },

	-- Warrior (self cast, affects the party). Commanding Shout does not exist
	-- on Forever.
	{ key = "battleshout",   class = "WARRIOR", target = "self", ids = { 6673 },        auras = { 6673 } },

	-- Shaman. Water Shield is a Restoration talent on Forever (408510) and
	-- replaces Lightning Shield; Earth Shield does not exist.
	{ key = "shield",        class = "SHAMAN",  target = "self", ids = { 408510, 324 }, auras = { 408510, 324 } },

	-- Shaman weapon imbues, read from the weapon rather than from auras. Any
	-- imbue on a weapon counts, so only the first known of these is applied.
	-- Main hand by default; switch a line to both hands in the options when
	-- dual wielding.
	{ key = "windfury",      class = "SHAMAN",  target = "mainhand", ids = { 8232 }, auras = {} },
	{ key = "flametongue",   class = "SHAMAN",  target = "mainhand", ids = { 8024 }, auras = {} },
	{ key = "frostbrand",    class = "SHAMAN",  target = "mainhand", ids = { 8033 }, auras = {} },
	{ key = "rockbiter",     class = "SHAMAN",  target = "mainhand", ids = { 8017 }, auras = {} },

	-- Warlock. Fel Armor does not exist on Forever.
	{ key = "unendbreath",   class = "WARLOCK", target = "any",  ids = { 5697 },        auras = { 5697 } },
	{ key = "demonarmor",    class = "WARLOCK", target = "self", ids = { 706, 687 },    auras = { 706, 687 } },

	-- Hunter. Trueshot Aura was renumbered on Forever: rank 1 is the talent
	-- 1299346, rank 2 the new 1299348, and the classic ids are ranks 3-5.
	{ key = "trueshot",      class = "HUNTER",  target = "self", ids = { 1299346, 1299348, 19506, 20905, 20906 },
		auras = { 1299346, 1299348, 19506, 20905, 20906 } },
	{ key = "aspect",        class = "HUNTER",  target = "self", ids = { 13165 },       auras = { 13165 } },
}

-- Group versions of seed buffs, best rank first, by the seed's key. On Forever
-- each one reaches the whole party or raid within 100 yd, unlike Classic's
-- target's party, so a cast on the player covers everyone. Mostly learned from
-- books, so every rank is checked on its own. Each needs a reagent unless the
-- Reagent Economy perk waives it; whether the spell is usable covers both.
ns.GROUP_BUFFS = {
	markofthewild = { 21850, 21849 },                -- Gift of the Wild
	arcaneint     = { 23028 },                       -- Arcane Brilliance
	fortitude     = { 21564, 21562 },                -- Prayer of Fortitude
	divinespirit  = { 27681 },                       -- Prayer of Spirit
	shadowprot    = { 27683 },                       -- Prayer of Shadow Protection
}

-- Buffs that replace one another: a target carries only one of each set from
-- the same caster. Tracking two of a set would recast them in turn forever, so
-- only the highest-priority tracked member is wanted: it is cast whenever it
-- is not on the target itself, replacing another member that is. For the
-- tracked members below it any member of the set counts as buffed. Listed by
-- rank-1 id; the sets are matched by spell name, which covers every rank. Ids
-- a client does not know are skipped.
--
-- Auras are matched by name, not by caster, so with several Paladins in a
-- group another Paladin's Blessing counts like one's own; assign Blessings
-- among Paladins by hand there.
--
-- self = true marks a set that is only ever cast on the player. A member the
-- user ticks in the options then starts out as a self buff whatever range the
-- client reports: Forever gives Aspect of the Monkey a range of 100 yd.
ns.EXCLUSIVE = {
	{ 20217, 19740, 19742, 1038, 19977,               -- Blessings: Kings, Might, Wisdom, Salvation, Light
	  25898, 25782, 25894, 25895, 25890 },            -- and their Greater Blessings
	{ self = true, 465, 7294, 19746, 19876, 19888, 19891, 20218 }, -- Paladin auras
	{ self = true, 13165, 13163, 5118, 13159, 20043, 13161 },      -- Hunter aspects
	{ self = true, 168, 7302, 6117 },                 -- Frost, Ice and Mage Armor
	{ self = true, 687, 706 },                        -- Demon Skin, Demon Armor
	{ self = true, 324, 408510 },                     -- Lightning Shield, Water Shield
	{ self = true, 2383, 2580, 2481,                  -- Tracking, one at a time: Find Herbs, Find Minerals, Find Treasure,
	  1494, 19878, 19879, 19880, 19882, 19883, 19884, 19885, -- the hunter's tracks,
	  5225, 5500, 5502 },                             -- Track Humanoids (druid), Sense Demons, Sense Undead
}

-- Spells whose buff is an aura of another name that only ever sits on the
-- player. Ticked in the options, such a spell is a self buff whatever range
-- the client reports, and any of the listed auras counts as the buff being
-- there. Matched by name.
ns.OTHER_AURAS = {
	[18788] = { 18789, 18790, 18791, 18792 },     -- Demonic Sacrifice: Burning Shadow, Fel Stamina, Touch of Fire, Fel Energy, one per demon
}

-- Items that enchant a weapon for a while, by kind. Forever files all of them
-- as Consumable / Other (measured), so only their ids tell them apart. Checked
-- against Wowhead's Forever database. A lure goes on a fishing pole only, the
-- other kinds never do.
ns.WEAPON_ITEMS = {
	stone = {
		2862, 2863, 2871, 7964, 12404, 18262, 23122, 287978, 287980,    -- sharpening stones
		3239, 3240, 3241, 7965, 12643,                                  -- weightstones
	},
	oil = {
		3824, 3829,                                     -- Shadow Oil, Frost Oil
		20744, 20746, 20750, 20749, 23123, 287979,      -- wizard oils
		20745, 20747, 20748,                            -- mana oils
	},
	lure = { 6529, 6530, 6532, 6533, 6811, 7307, 291005 },
	poison = {
		6947, 6949, 6950, 8926, 8927, 8928,             -- Instant Poison
		2892, 2893, 8984, 8985, 20844,                  -- Deadly Poison
		3775, 3776,                                     -- Crippling Poison
		5237, 6951, 9186,                               -- Mind-numbing Poison
		10918, 10920, 10921, 10922,                     -- Wound Poison
	},
}

-- The only profession spells that are buffs. Everything else a profession
-- puts in the spellbook (Cooking, Skinning, Smelting) opens a crafting window
-- or does nothing on its own. Matched by name, so any id Forever gives them counts.
ns.PROFESSION_BUFFS = { 2383, 2580 }                -- Find Herbs, Find Minerals

-- Instant, friendly spells on a short or no cooldown that are still no buffs
-- to keep up: dispels, heals over time and shields that last seconds, escapes
-- and channels. Spells with a cast time (heals, summons, conjures) and with a
-- cooldown of a minute or more are left out by Scan.lua anyway. Matched by name.
ns.NOT_BUFFS = {
	1152, 4987,                                     -- Purify, Cleanse
	2782, 8946, 2893,                               -- Remove Curse, Cure Poison, Abolish Poison (druid)
	475,                                            -- Remove Lesser Curse (mage)
	527, 528, 552,                                  -- Dispel Magic, Cure Disease, Abolish Disease (priest)
	526, 2870,                                      -- Cure Poison, Cure Disease (shaman)
	774, 139,                                       -- Rejuvenation, Renew
	17, 586, 2096, 1706,                            -- Power Word: Shield, Fade, Mind Vision, Levitate
	1463, 11426, 1953, 130,                         -- Mana Shield, Ice Barrier, Blink, Slow Fall
	6229, 1454, 755,                                -- Shadow Ward, Life Tap, Health Funnel
	136, 5384,                                      -- Mend Pet, Feign Death
	18499, 5217,                                    -- Berserker Rage, Tiger's Fury
}
