local ADDON, ns = ...
-- NgcFarm_Buff. Derived from ForeverBuff 0.17.0 by FeuerRabe (Food.lua), MIT License: see LICENSE.
-- Merged with ForeverBuff_ngcified: "eating" is read from the eating aura itself (Stealth.lua),
-- and Well Fed is checked once, here, for the keybind, the warning and the meal protection alike.
--
-- Buff food: the player picks one food from the bags, and once "Well Fed" is missing or running
-- out the keybind eats it. Every buff food gives an aura of the same name after ten seconds of
-- eating; only the ids differ (Forever's own is 1249519). So the aura is looked for by name, taken
-- from a classic Well Fed spell in the client's language.

local issecretvalue = issecretvalue or function() return false end
local WELL_FED = 19705

function ns.WellFedName()
	return C_Spell.GetSpellName(WELL_FED) or "Well Fed"
end

-- A food is a buff food when its tooltip says eating it makes you well fed ("...you will become
-- well fed...", "...werdet Ihr satt..."). Only a hit is cached: a freshly looted item's tooltip
-- can still lack its text, and a miss remembered then would hide the food until the next reload.
local isBuffFood = {}

local function IsBuffFood(id)
	if isBuffFood[id] ~= nil then return isBuffFood[id] end
	local classID = select(6, C_Item.GetItemInfoInstant(id))
	if classID ~= Enum.ItemClass.Consumable then
		isBuffFood[id] = false
		return false
	end
	local data = C_TooltipInfo and C_TooltipInfo.GetItemByID(id)
	if not (data and data.lines and #data.lines > 0) then return false end
	local word = "%f[%a]" .. ns.WellFedName():lower():gsub("%p", "%%%0") .. "%f[%A]"
	local found = false
	for _, line in ipairs(data.lines) do
		local text = line.leftText
		if type(text) == "string" and not issecretvalue(text) and text:lower():find(word) then
			found = true
			break
		end
	end
	if found then isBuffFood[id] = true end
	return found
end
ns.IsBuffFood = IsBuffFood

-- The buff foods in the bags the player can eat, each listed once, in bag order.
function ns.BuffFoods()
	local list, seen = {}, {}
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local id = C_Container.GetContainerItemID(bag, slot)
			if id and not seen[id] then
				seen[id] = true
				if IsBuffFood(id) and C_Item.IsUsableItem(id) then list[#list + 1] = id end
			end
		end
	end
	return list
end

-- Whether the food's buff is on and needs no renewing: Well Fed with at least minLeft seconds
-- left. The eating aura, the item use or sitting down never count. An unreadable timer counts as
-- fine. Also returns the seconds left when readable.
function ns.WellFedOk(minLeft)
	minLeft = minLeft or (ns.db and ns.db.minLeft) or 0
	local present, left = ns.AuraState("player", {}, { ns.WellFedName() })
	if not present then return false end
	if minLeft > 0 and left and left < minLeft then return false, left end
	return true, left
end

-- The chosen buff food when it should be eaten now: Well Fed missing or below minLeft, the food
-- in the bags and usable, and nobody eating (a second bite would start over). Also returns the
-- seconds left, nil when missing.
function ns.FoodDue(minLeft)
	local food = ns.db.food
	if not food or C_Item.GetItemCount(food) == 0 or not C_Item.IsUsableItem(food) then return end
	if ns.Stealth.EatingAura() then return end
	local ok, left = ns.WellFedOk(minLeft)
	if ok then return end
	return food, left
end

-- The chosen buff food when Well Fed is due but the food is not in the bags (1.10.0): the reminder
-- shows it as "not in bags" and nothing takes its place; the key passes it over. Also returns the
-- seconds left, nil when missing.
function ns.FoodShort(minLeft)
	local food = ns.db.food
	if not food or C_Item.GetItemCount(food) > 0 then return end
	if ns.Stealth.EatingAura() then return end
	local ok, left = ns.WellFedOk(minLeft)
	if ok then return end
	return food, left
end
