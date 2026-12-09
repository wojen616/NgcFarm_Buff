local ADDON, ns = ...
-- NgcFarm_Buff: from ForeverBuff_ngcified 1.5.1 (Recovery.lua), merged; adjusted to the one namespace.

-- Recovery food: plain food that only regenerates health, eaten through
-- the NgcFarm_Buff keybind when health is low. Planner.lua asks whether a recovery
-- meal is due and which food, and
-- Stealth.lua asks how far health is and whether an eating aura belongs to a
-- recovery food.
--
-- What a food does is read from the game, never guessed from price, quality
-- or item level. The client's own item tooltip (C_TooltipInfo.GetItemByID,
-- wow-ui-source branch forever) holds the item's "Use:" text, built from the
-- item's spell data, for example
--     Use: Restores 234 health over 21 sec.  Must remain seated while eating.
-- (C_Spell.GetSpellDescription of the item's spell when the tooltip API is
-- missing). A food counts only when that text is exactly "Restores <n> health
-- over <s> sec." (optionally "health and <m> mana"), followed by nothing but
-- "Must remain seated while eating." and a cooldown note. Anything more (Well
-- Fed, a stat, experience, a second effect) or less (mana only) and the food
-- is left out; so is anything the client has not loaded yet or a text in a
-- form this file does not know (another client language).
--
-- Only items of class Consumable, subclass Food & Drink: potions, bandages
-- and elixirs are other subclasses. The character must be able to use it:
-- its required level and C_Item.IsUsableItem. The buff food chosen in the options
-- is never a recovery food.
--
-- Best = most health per second; equal -> more health in total.
--
-- When: health below the threshold, if the game tells. WoW Forever does not:
-- UnitHealth, UnitHealthPercent and UnitHealthMissing are always secret
-- values for addons (SecretReturns in its API documentation, and "Health
-- unknown" in game, out of combat too), so no addon can compare them. There
-- the player decides: holding the chosen modifier (default Shift) while
-- pressing the NgcFarm_Buff key eats now. Without a binding of its own for
-- Shift+key, WoW runs the key's plain binding with Shift held.

local R = {}
ns.Recovery = R

local issecretvalue = issecretvalue or function() return false end

R.DEFAULT_THRESHOLD = 50
R.MIN_THRESHOLD, R.MAX_THRESHOLD, R.STEP = 5, 95, 5

local CONSUMABLE = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
local FOOD_DRINK = (Enum and Enum.ItemConsumableSubclass and Enum.ItemConsumableSubclass.Fooddrink) or 5

-- The buff food chosen in the options is never a recovery food.
R.Excluded = function() return { ns.db and ns.db.food or nil } end

-------------------------------------------------------------------------------
--  Health
-------------------------------------------------------------------------------

-- Health in percent, or nil when the game does not tell (secret value, dead).
function R.HealthPct()
	if UnitIsDeadOrGhost("player") then return nil end
	local h, m = UnitHealth("player"), UnitHealthMax("player")
	if h == nil or m == nil or issecretvalue(h) or issecretvalue(m) or m <= 0 then return nil end
	return h * 100 / m, h >= m
end

function R.Threshold()
	local t = tonumber(ns.db and ns.db.recoveryThreshold) or R.DEFAULT_THRESHOLD
	return math.max(R.MIN_THRESHOLD, math.min(R.MAX_THRESHOLD, t))
end

-- Below the threshold: a recovery meal may start. Strictly below, so 50 % at
-- a 50 % threshold does not.
function R.Below()
	local pct = R.HealthPct()
	return pct ~= nil and pct < R.Threshold()
end

-- The modifier that means "eat recovery food now", and whether it is held.
R.MODIFIERS = { "SHIFT", "CTRL", "ALT", "NONE" }
R.MODIFIER_LABEL = { SHIFT = "Shift", CTRL = "Ctrl", ALT = "Alt", NONE = "None" }
local MODIFIER_DOWN = {
	SHIFT = function() return IsShiftKeyDown and IsShiftKeyDown() end,
	CTRL = function() return IsControlKeyDown and IsControlKeyDown() end,
	ALT = function() return IsAltKeyDown and IsAltKeyDown() end,
}

function R.Modifier()
	local m = ns.db and ns.db.recoveryModifier
	return R.MODIFIER_LABEL[m] and m or "SHIFT"
end

function R.ModifierDown()
	local down = MODIFIER_DOWN[R.Modifier()]
	return down and down() and true or false
end

-- Whether the game tells addons the player's health here.
function R.HealthKnown()
	return R.HealthPct() ~= nil or UnitIsDeadOrGhost("player")
end

-- Full health: a recovery meal has done its work.
function R.Full()
	local pct, full = R.HealthPct()
	return pct ~= nil and full
end

-------------------------------------------------------------------------------
--  What a food does
-------------------------------------------------------------------------------

local USE = (ITEM_SPELL_TRIGGER_ONUSE or "Use:")

local function Clean(text)
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	text = text:gsub("%s+", " ")
	return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function Number(s)
	return tonumber((s:gsub(",", "")))
end

-- Reads one "Use:" text. Returns { health, mana, seconds, rate } for a plain
-- recovery food, or nil and why not.
function R.ParseUse(text)
	text = Clean(text)
	local h, rest = nil, nil
	local mana
	local hs, ms, secs, tail = text:match("^Restores ([%d,]+) health and ([%d,]+) mana over ([%d%.]+) sec%.(.*)$")
	if hs then
		h, mana, rest = Number(hs), Number(ms), tail
	else
		hs, secs, tail = text:match("^Restores ([%d,]+) health over ([%d%.]+) sec%.(.*)$")
		if hs then h, rest = Number(hs), tail end
	end
	if not h then
		if text:match("^Restores [%d,]+ mana over") then return nil, "mana only" end
		if text:lower():find("well fed", 1, true) then return nil, "buff food (Well Fed)" end
		return nil, "not a plain health food"
	end
	local seconds = tonumber(secs)
	if not (h and h > 0 and seconds and seconds > 0) then return nil, "not a plain health food" end
	rest = Clean(rest)
	rest = rest:gsub("^Must remain seated while eating%.?", "")
	rest = Clean(rest)
	rest = rest:gsub("^%(%d+ [SsMm][ei][cn]s? [Cc]ooldown%)", "")
	rest = Clean(rest)
	if rest ~= "" then
		if rest:lower():find("well fed", 1, true) then return nil, "buff food (Well Fed)" end
		return nil, "has another effect"
	end
	return { health = h, mana = mana, seconds = seconds, rate = h / seconds }
end

-- The "Use:" lines of an item, as the client shows them. Returns the list,
-- or nil when the client has not loaded the item's text yet.
local function UseLines(id)
	local out = {}
	if C_TooltipInfo and C_TooltipInfo.GetItemByID then
		local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
		if not (ok and type(data) == "table" and type(data.lines) == "table") or #data.lines == 0 then return nil end
		for _, line in ipairs(data.lines) do
			local t = line.leftText
			if type(t) == "string" and not issecretvalue(t) then
				local c = Clean(t)
				if c:sub(1, #USE) == USE then out[#out + 1] = Clean(c:sub(#USE + 1)) end
			end
		end
		return out
	end
	-- No tooltip API: the description of the item's spell says the same.
	local _, spellID = C_Item.GetItemSpell(id)
	if not spellID then return nil end
	local d = C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID)
	if type(d) ~= "string" or d == "" or issecretvalue(d) then return nil end
	out[1] = Clean(d)
	return out
end

local cache = {}   -- itemID -> verdict; only settled verdicts are kept

-- What the game says about an item, as a verdict:
--   { ok = true, health, mana, seconds, rate }  a plain recovery food
--   { ok = false, why }                         not one (or not known)
-- The character's level and usability are not part of it (they change).
function R.Inspect(id)
	if cache[id] then return cache[id] end
	local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
	if classID ~= CONSUMABLE or subclassID ~= FOOD_DRINK then
		cache[id] = { ok = false, why = "not food or drink", settled = true }
		return cache[id]
	end
	local lines = UseLines(id)
	if not lines then return { ok = false, why = "item text not loaded yet" } end
	local v
	if #lines == 0 then
		-- Food without a Use: line is odd; the text may still be loading.
		return { ok = false, why = "no Use: text (yet)" }
	elseif #lines > 1 then
		v = { ok = false, why = "more than one Use: effect" }
	else
		local info, why = R.ParseUse(lines[1])
		if info then
			v = { ok = true, health = info.health, mana = info.mana, seconds = info.seconds, rate = info.rate }
		else
			v = { ok = false, why = why }
		end
	end
	v.text = lines[1]
	v.settled = true
	cache[id] = v
	return v
end

function R.ForgetCache() wipe(cache) end

-- Whether the character can eat it now: required level and usable.
local function Usable(id)
	local minLevel = select(5, C_Item.GetItemInfo(id))
	if type(minLevel) == "number" and minLevel > (UnitLevel("player") or 0) then
		return false, "requires level " .. minLevel
	end
	if not C_Item.IsUsableItem(id) then return false, "not usable now" end
	return true
end

local function Bags()
	local list = {}
	for bag = 0, NUM_BAG_SLOTS or 4 do list[#list + 1] = bag end
	local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
	if reagent and reagent > (NUM_BAG_SLOTS or 4) then list[#list + 1] = reagent end
	return list
end

-- Every food and drink in the bags, once each, with its verdict.
function R.Scan()
	local excluded = {}
	for _, id in ipairs(R.Excluded()) do excluded[id] = true end
	local out, seen = {}, {}
	for _, bag in ipairs(Bags()) do
		for i = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local id = C_Container.GetContainerItemID(bag, i)
			if id and not seen[id] then
				seen[id] = true
				local v = R.Inspect(id)
				if v.why ~= "not food or drink" then
					local e = { id = id, ok = v.ok, why = v.why, health = v.health, mana = v.mana,
						seconds = v.seconds, rate = v.rate, text = v.text }
					if excluded[id] then
						e.ok, e.why = false, "your buff food"
					elseif e.ok then
						local usable, why = Usable(id)
						if not usable then e.ok, e.why = false, why end
					end
					out[#out + 1] = e
				end
			end
		end
	end
	return out
end

local function Better(a, b)
	if a.rate ~= b.rate then return a.rate > b.rate end
	if a.health ~= b.health then return a.health > b.health end
	return a.id < b.id
end

-- Every recovery food in the bags the character can eat.
function R.FoodIds()
	local out = {}
	for _, e in ipairs(R.Scan()) do
		if e.ok then out[#out + 1] = e.id end
	end
	return out
end

-- The best recovery food in the bags, or nil.
function R.Best()
	local best
	for _, e in ipairs(R.Scan()) do
		if e.ok and (not best or Better(e, best)) then best = e end
	end
	return best
end

-- The recovery food to eat now, or nil: option on, alive, and below the
-- threshold or the modifier held, and a suitable food in the bags. .forced
-- marks a meal the player asked for with the modifier: it goes first.
function R.Due()
	if not (ns.db and ns.db.recoveryFood) then return nil end
	if UnitIsDeadOrGhost("player") then return nil end
	local forced = R.ModifierDown()
	if not (forced or R.Below()) then return nil end
	local best = R.Best()
	if best then
		best.forced = forced
	elseif forced then
		ns.Notice("No recovery food in your bags (/ngcbuff food shows why).")
	end
	return best
end

-- Whether an eating aura comes from a recovery food in the bags: its spell is
-- that food's spell. Foods in R.Excluded() never count.
function R.IsRecoveryAura(aura)
	if not (aura and aura.spellId) then return false end
	local excluded = {}
	for _, id in ipairs(R.Excluded()) do
		local _, sid = C_Item.GetItemSpell(id)
		if sid then excluded[sid] = true end
	end
	if excluded[aura.spellId] then return false end
	for _, e in ipairs(R.Scan()) do
		if e.ok then
			local _, sid = C_Item.GetItemSpell(e.id)
			if sid == aura.spellId then return true end
		end
	end
	return false
end

-- Lines for /ngcbuff food and /ngcbuff diag.
function R.DiagLines()
	local lines = {}
	local pct, full = R.HealthPct()
	local mod = R.Modifier()
	lines[1] = string.format("Recovery food: %s. Health %s, threshold %d%%: %s. Eat now: %s.",
		ns.db.recoveryFood and "on" or "off", pct and string.format("%.0f%%", pct) or "hidden from addons",
		R.Threshold(), pct == nil and "cannot be used here" or (pct < R.Threshold() and "below, a meal may start")
			or (full and "full" or "not below"),
		mod == "NONE" and "no modifier set" or ("hold " .. R.MODIFIER_LABEL[mod] .. " while pressing the NgcFarm_Buff key"))
	local best = R.Best()
	local scan = R.Scan()
	if #scan == 0 then lines[#lines + 1] = "  No food or drink in the bags." end
	for _, e in ipairs(scan) do
		local name = C_Item.GetItemNameByID(e.id) or ("item " .. e.id)
		if e.ok then
			lines[#lines + 1] = string.format("  %s%s: %d health over %s s = %.1f/s%s", name,
				(best and best.id == e.id) and " |cff40ff40(picked)|r" or "", e.health, tostring(e.seconds), e.rate,
				e.mana and string.format(", %d mana", e.mana) or "")
		else
			lines[#lines + 1] = string.format("  %s: skipped, %s", name, e.why or "?")
		end
	end
	return lines
end
