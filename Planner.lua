local ADDON, ns = ...
-- NgcFarm_Buff: the one place that decides what is next. The keybind (Button.lua) asks for the
-- next action, the warning (Warning.lua) for everything that is lacking, both from the same
-- rules, so the warning's first entry is what the next keypress does (Stealth and the meal rules
-- in Stealth.lua aside).
--
-- Order (replaces ForeverBuff's fixed "spells, weapon items, food" and ngcified's correction of
-- it after the fact):
--   1. ordinary buffs (ForeverBuff's list and order; group versions; target option),
--      unless recovery food is due and at the top of the priority (or asked for with the
--      modifier): then the meal comes first;
--   2. then the categories in the priority order of the context (outside / in dungeons):
--        recovery  recovery food (Recovery.lua)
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
	local db = ns.db
	local minLeft = db.minLeft or 0
	local Pr = ns.Priority
	local order = Pr.Order(Pr.Context())
	local rec = ns.Recovery.Due()
	local recovery = rec and { kind = "recovery", category = "recovery", item = rec.id, forced = rec.forced } or nil
	if recovery and rec.forced then return recovery end   -- asked for with the modifier: before everything
	if not (recovery and order[1] == "recovery") then
		local buff = BuffAction()
		if buff then return buff end
	end
	local skipped = false
	for _, c in ipairs(order) do
		local a
		if c == "recovery" then
			a = recovery
		elseif c == "food" then
			a = FoodAction(minLeft)
			if a and Pr.SkipFood() then a, skipped = nil, true end
		elseif c == "weapon" then
			a = WeaponAction(minLeft)
		elseif c == "stone" then
			a = StoneAction(minLeft)
		end
		if a then return a end
	end
	-- Recovery food was at the top: the ordinary buffs come after it.
	local buff = BuffAction()
	if buff then return buff end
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
				ns.Print("This client keeps buff timers secret, so the warning can only report buffs that are missing outright.")
			end
		end
	end
	return false
end

-- Every lacking thing, in the order the keybind would take it, each as
-- { e = entry, unit, left (nil = missing), slot, item, food, category }.
function P.Lacking()
	local db = ns.db
	local below = db.minLeft or 0
	local group = ns.Units()
	local buffs, weapons, list = {}, {}, {}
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
			local e = { spell = id, auras = { id }, auraNames = { name }, target = "self" }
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
		elseif c == "weapon" then
			for _, r in ipairs(weapons) do r.category = "weapon"; list[#list + 1] = r end
			for _, hand in ipairs(ns.Weapons.HANDS) do
				local item, left = ns.WeaponItemDue(hand, below, "poison")
				if item then list[#list + 1] = { e = { item = item }, left = left, slot = hand, category = "weapon" } end
			end
		elseif c == "stone" then
			for _, hand in ipairs(ns.Weapons.HANDS) do
				local item, left = ns.WeaponItemDue(hand, below, "item")
				if item then list[#list + 1] = { e = { item = item }, left = left, slot = hand, category = "stone" } end
			end
		end
		-- "recovery" is never warned about: low health is visible, and on Forever it is hidden from addons.
	end
	return list
end
