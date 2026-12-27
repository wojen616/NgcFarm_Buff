local ADDON, ns = ...
-- NgcFarm_Buff: the one place that decides what is next. The keybind (Button.lua) asks for the
-- next action, the warning (Warning.lua) for everything that is lacking, both from the same
-- rules, so the warning's first entry is what the next keypress does (Stealth and the meal rules
-- in Stealth.lua aside).
--
-- Order (replaces ForeverBuff's fixed "spells, weapon items, food" and ngcified's correction of
-- it after the fact):
--   0. recovery food, only when asked for with the "Eat now" modifier (Recovery.lua; the food
--      key has its own button);
--   1. ordinary buffs (ForeverBuff's list and order; group versions; target option);
--   2. then the categories in the priority order of the context (outside / in dungeons):
--        food      buff food, unless skipped in dungeons and raids
--        weapon    a shaman's weapon imbue, then the poison per hand (main hand first)
--        stone     the weapon item per hand: stone, weightstone, oil, lure
-- A lower place never switches anything off.

local P = {}
ns.Planner = P

-- Units the keybind and the warning pass over: members out of reach, when that option is on.
local function Unreachable(unit, e)
	if not ns.db.hideUnreachable or unit == "player" then return false end
	return not ns.Reach.Reachable(unit, e and e.spell)
end
P.Unreachable = Unreachable

local function BuffAction()
	local spell, unit, e = ns.Pick("buffs", Unreachable)
	if spell then return { kind = "buff", spell = spell, unit = unit, entry = e } end
end

local function WeaponAction(minLeft)
	local spell, _, e, slot = ns.Pick("weapons")
	if spell then return { kind = "weapon", category = "weapon", spell = spell, unit = "player", slot = slot, entry = e, imbue = true } end
	for _, hand in ipairs(ns.Weapons.HANDS) do
		local item = ns.WeaponItemDue(hand, minLeft, "poison")
		if item then return { kind = "weapon", category = "weapon", item = item, slot = hand, poison = true } end
	end
end

local function StoneAction(minLeft)
	for _, hand in ipairs(ns.Weapons.HANDS) do
		local item = ns.WeaponItemDue(hand, minLeft, "item")
		if item then return { kind = "weapon", category = "stone", item = item, slot = hand } end
	end
end

local function FoodAction(minLeft)
	local food = ns.FoodDue(minLeft)
	if food then return { kind = "food", category = "food", item = food } end
end

-- The next action, or nil and a reason: "skipped" when only buff food was due and it is skipped
-- in dungeons and raids. Every check is made afresh.
function P.Next()
	local rec = ns.Recovery.Due()
	if rec then return { kind = "recovery", category = "recovery", item = rec.id, forced = true } end
	return P.NextPlanned()
end

-- The same without recovery food (asked for only with a modifier on a keypress): what the key
-- casts or applies next. No side effects, so the mini icons can ask any time.
function P.NextPlanned()
	local db = ns.db
	local minLeft = db.minLeft or 0
	local Pr = ns.Priority
	local order = Pr.Order(Pr.Context())
	local buff = BuffAction()
	if buff then return buff end
	local skipped = false
	for _, c in ipairs(order) do
		local a
		if c == "food" then
			a = FoodAction(minLeft)
			if a and Pr.SkipFood() then a, skipped = nil, true end
		elseif c == "weapon" then
			a = WeaponAction(minLeft)
		elseif c == "stone" then
			a = StoneAction(minLeft)
		end
		if a then return a end
	end
	return nil, skipped and "skipped" or nil
end

function P.Describe(a)
	if not a then return "nothing" end
	local hand = a.slot and (a.slot == ns.Weapons.OFF and " (off hand)" or " (main hand)") or ""
	if a.spell then
		local who = (a.unit and a.unit ~= "player") and (" on " .. (UnitName(a.unit) or a.unit)) or ""
		return string.format("%s %s%s%s", a.kind, C_Spell.GetSpellName(a.spell) or a.spell, who, hand)
	end
	return string.format("%s %s%s", a.category or a.kind, C_Item.GetItemNameByID(a.item) or a.item, hand)
end

-------------------------------------------------------------------------------
--  Everything lacking, for the warning
-------------------------------------------------------------------------------

local notedSecretTimers = false

-- Whether a tracked buff is missing somewhere, or running out on someone. Returns true, the unit,
-- the seconds left and the weapon slot; nil seconds = missing outright. Members out of reach are
-- passed over when that option is on (a member in reach who lacks it, or the player, still counts).
local function Lacking(e, below, group)
	local slots = ns.WEAPON_SLOTS[e.target]
	if slots then
		for _, slot in ipairs(slots) do
			if ns.SlotHoldsWeapon(slot) then
				local present, left = ns.WeaponState(slot, "Imbue")
				if not present then
					return true, nil, nil, slot
				elseif below > 0 and left and left < below then
					return true, nil, left, slot
				end
			end
		end
		return false
	end
	local list = (e.target == "self") and { "player" } or group
	for _, unit in ipairs(list) do
		if ns.UnitOk(unit) and (e.target ~= "mana" or ns.UsesMana(unit)) and not Unreachable(unit, e) then
			local present, left = ns.AuraState(unit, e.auras, e.auraNames)
			if not present then
				return true, unit, nil
			elseif below > 0 and left and left < below then
				return true, unit, left
			elseif below > 0 and left == nil and not notedSecretTimers and e.key then
				notedSecretTimers = true
				ns.Print("This client keeps buff timers secret, so the reminder can only show buffs that are missing outright.")
			end
		end
	end
	return false
end

-- Every lacking thing, in the order the keybind would take it, each as
-- { e = entry, unit, left (nil = missing), slot, item, food, category, short }.
-- After them (1.10.0) the chosen items that are due but not in the bags, short = true: the key
-- passes them over (nothing is ever swapped in), so they come last and the first entry is still
-- what the next keypress does.
function P.Lacking()
	local db = ns.db
	local below = db.minLeft or 0
	local group = ns.Units()
	local buffs, weapons, list, short = {}, {}, {}, {}
	local function Note(into, e, lacking, u, l, s)
		if lacking then into[#into + 1] = { e = e, unit = u, left = l, slot = s } end
	end
	for _, e in ipairs(ns.active) do
		if not db.disabled[e.key] then
			Note(ns.WEAPON_SLOTS[e.target] and weapons or buffs, e, Lacking(e, below, group))
		end
	end
	-- Auras from items or places, such as a sleeping bag: only reminded of.
	for _, id in ipairs(db.watch) do
		local name = C_Spell.GetSpellName(id)
		if name then
			local e = { spell = id, auras = { id }, auraNames = { name }, target = "self", watched = true }
			Note(buffs, e, Lacking(e, below, group))
		end
	end
	for _, r in ipairs(buffs) do list[#list + 1] = r end
	local Pr = ns.Priority
	for _, c in ipairs(Pr.Order(Pr.Context())) do
		if c == "food" then
			local food, left = ns.FoodDue(below)
			if food and not Pr.SkipFood() then
				list[#list + 1] = { e = { food = food }, unit = "player", left = left, category = "food" }
			end
			food, left = ns.FoodShort(below)
			if food and not Pr.SkipFood() then
				short[#short + 1] = { e = { food = food }, unit = "player", left = left, category = "food", short = true }
			end
		elseif c == "weapon" or c == "stone" then
			local which = (c == "weapon") and "poison" or "item"
			if c == "weapon" then
				for _, r in ipairs(weapons) do r.category = "weapon"; list[#list + 1] = r end
			end
			for _, hand in ipairs(ns.Weapons.HANDS) do
				local item, left = ns.WeaponItemDue(hand, below, which)
				if item then list[#list + 1] = { e = { item = item }, left = left, slot = hand, category = c } end
				item, left = ns.WeaponItemShort(hand, below, which)
				if item then short[#short + 1] = { e = { item = item }, left = left, slot = hand, category = c, short = true } end
			end
		end
	end
	for _, r in ipairs(short) do list[#list + 1] = r end
	return list
end
