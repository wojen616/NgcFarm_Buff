local ADDON, ns = ...
-- NgcFarm_Buff: from ForeverBuff_ngcified 1.5.1 (Priority.lua), merged; adjusted to the one namespace.

-- Action priority between recovery food, buff food, weapon buffs and weapon items.
-- Planner.lua asks which comes first and whether buff food is skipped.
--
-- Four categories: "recovery" (recovery food at low health, Recovery.lua),
-- "food" (buff food), "weapon" (weapon buffs: imbue spells and poisons) and
-- "stone" (the weapon item per hand: sharpening stone, weightstone, oil, lure). Two orders, saved per
-- character: priorityWorld, used everywhere unless separatePriority is on, and
-- priorityInstance, used in dungeons and raids (IsInInstance types "party"
-- and "raid"; arenas, battlegrounds and scenarios are not). The context is
-- read afresh on every keypress and warning update, so entering, leaving and
-- /reload need no bookkeeping.
--
-- A lower place never switches food off: it is still offered after the
-- weapon buffs. Only skipFoodInstance leaves buff food out, in dungeons and
-- raids; it never touches recovery food.

local P = {}
ns.Priority = P

-- Recovery food is no category any more: it is eaten only when asked for (food key or modifier)
-- and then before everything. An older saved order loses its "recovery" entry, the rest keeps
-- its order.
P.CATEGORIES = { "food", "weapon", "stone" }
P.LABEL = { food = "Buff food", weapon = "Weapon buffs and poisons", stone = "Stones and oils" }
P.DEFAULT = {
	world = { "food", "weapon", "stone" },
	instance = { "weapon", "stone", "food" },
}
local RETIRED = { recovery = true }
-- Where a category missing from an older saved order goes: right after this
-- one, or at the very top.
local AFTER = { stone = "weapon" }
local FIRST = {}
local FIELD = { world = "priorityWorld", instance = "priorityInstance" }

function P.InInstance()
	local inside, kind = IsInInstance()
	return inside and (kind == "party" or kind == "raid") or false
end

-- "instance" or "world": which order applies right now.
function P.Context()
	return (ns.db.separatePriority and P.InInstance()) and "instance" or "world"
end

-- A saved order. One saved before a category existed keeps the user's order
-- and gets the new category in its default place (stones right after the
-- weapon buffs); anything else that is not the
-- categories once each is reset.
function P.Order(ctx)
	local list = ns.db[FIELD[ctx]]
	if type(list) == "table" then
		for i = #list, 1, -1 do if RETIRED[list[i]] then table.remove(list, i) end end
	end
	local ok = type(list) == "table" and #list <= #P.CATEGORIES
	local seen = {}
	if ok then
		for _, c in ipairs(list) do
			if not P.LABEL[c] or seen[c] then ok = false break end
			seen[c] = true
		end
	end
	if ok then
		for _, c in ipairs(P.CATEGORIES) do
			if not seen[c] then
				local at = #list + 1
				for i, x in ipairs(list) do if x == AFTER[c] then at = i + 1 end end
				if not AFTER[c] or at > #list + 1 then at = #list + 1 end
				if FIRST[c] then at = 1 end
				table.insert(list, at, c)
				seen[c] = true
			end
		end
		ok = #list == #P.CATEGORIES
	end
	if not ok then
		list = { unpack(P.DEFAULT[ctx]) }
		ns.db[FIELD[ctx]] = list
	end
	return list
end

-- Moves the category at position i one step up (-1) or down (+1).
function P.Move(ctx, i, step)
	local list = P.Order(ctx)
	local j = i + step
	if j < 1 or j > #list then return end
	list[i], list[j] = list[j], list[i]
	ns.RefreshOptions()
end


function P.SkipFood()
	return ns.db.skipFoodInstance and P.InInstance() or false
end
