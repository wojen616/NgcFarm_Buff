local ADDON, ns = ...
-- NgcFarm_Buff: from ForeverBuff_ngcified 1.5.1 (Stealth.lua), merged; adjusted to the one namespace.

-- The Stealth rules. Button.lua calls in twice per keypress, out of combat only:
--
--   S.BeforeChoice()      before the planner picks anything. Looks at the
--                         character as it is right now: eating or not,
--                         stealthed or not. Answers a decision, or nil to let
--                         the planner choose.
--   S.AfterChoice(action) the planner's choice, as { kind = "buff" | "weapon"
--                         | "food" | "recovery", spell, item }. Answers a decision or nil.
--
-- A decision is "cast", spellID (this press casts Stealth and nothing else)
-- or "block" (this press does nothing at all).
--
-- What a meal is for (S.MealKind), told apart once per meal and kept until it
-- ends:
--   recovery food  started by a press with recovery food (Recovery.lua), or
--                  its eating aura is that of a recovery food in the bags.
--                  Protected while health is below 100 %: the threshold starts
--                  a meal, it never ends one. Well Fed plays no part. At full
--                  health the next press goes on.
--   buff food      everything else (the buff food). Protected while
--                  the food's buff is not on yet (S.FoodBuffOk: Well Fed
--                  missing or due for renewing); once it is on, the next press
--                  goes on, as in 1.4.0. With the recovery option on, a buff
--                  meal that began below the recovery threshold is also kept
--                  until full health: it regenerates as well.
-- A protected meal:
--   not stealthed -> the press casts Stealth only
--   stealthed     -> the press does nothing; the meal and Stealth go on
-- The planner is not even asked then, so it can neither eat again nor cast a
-- buff that would end the meal. Once the buff is on, the meal is no longer
-- protected: the press goes on as if not eating (Stealth first, then the next
-- poison or stone), even if that ends the rest of the regeneration. Nothing is
-- cast from a timer or an event: protected actions need the keypress.
--
-- Not eating: the planner chooses as usual. Food (buff or recovery): eaten as
-- is, never after a Stealth. Using the item proves nothing; only the aura does. Right after the
-- food was used, presses wait CONFIRM_WAIT seconds for the aura so a quick
-- second press cannot bite twice.
--
-- Buffs and weapon items (poisons): Stealth first. Not stealthed -> the press
-- casts Stealth, the next press does the action. Stealth is a toggle, never
-- cast while stealthed. Once stealthed in a run, the run carries on without
-- casting Stealth again even if an action broke it (run ends on combat or
-- after RUN_GAP seconds without an action).

local S = {}
ns.Stealth = S

local issecretvalue = issecretvalue or function() return false end

-- Classic ids, best rank first: a rogue's Stealth, then a druid's Prowl (only
-- usable in Cat Form). Forever keeps the Classic Era ids; the names catch a
-- Forever id the list does not know.
local STEALTH_IDS = { 1787, 1786, 1785, 1784, 9913, 6783, 5215 }
local STEALTH_NAMED = { 1784, 5215 }
local FOOD_SPELL = 433       -- "Food", the eating aura of classic food
local WELL_FED_SPELL = 19705 -- "Well Fed", what a buff food leaves behind
local MAX_EATING = 60        -- an eating aura lasts 30 s at most; Well Fed lasts minutes

S.RUN_GAP = 30        -- seconds without an action that end a run
S.MAX_TRIES = 2       -- Stealth casts per run that may fail before going ahead
S.CONFIRM_WAIT = 2    -- seconds after using food in which the eating aura must show
S.BREAK_WINDOW = 1.5  -- an eating aura gone this soon after our Stealth was ended by it

-- Item ids of the foods that may be eaten: the buff food chosen in the options.
S.FoodItems = function() return { ns.db and ns.db.food or nil } end
-- Whether the chosen food's buff is on and needs no renewing (Food.lua).
S.FoodBuffOk = function() return (ns.WellFedOk()) end

local run           -- { last, tries, seen, noted }
local foodUsedAt    -- when the food went through, until the aura shows
local foodItem      -- that food
local castAt, castExpires  -- our Stealth during a meal, and when the meal was due to end
local recoveryUsed         -- the food just used was recovery food, until its aura shows
local meal                 -- { spellId, expirationTime, kind } of the meal running now
local stealthEndsMeals     -- seen this session: Stealth ended a meal
local noted = {}           -- notes given once per meal

local function Known(id)
	return id and (IsPlayerSpell(id) or IsSpellKnown(id)) or false
end

-- The Stealth spell this character knows, or nil.
function S.KnownSpell()
	for _, id in ipairs(STEALTH_IDS) do
		if Known(id) then return id end
	end
	for _, base in ipairs(STEALTH_NAMED) do
		local name = C_Spell.GetSpellName(base)
		local info = name and C_Spell.GetSpellInfo(name)
		if info and Known(info.spellID) then return info.spellID end
	end
end

-- Whether a spell (id or name, as a button attribute holds it) is a Stealth.
function S.IsStealthSpell(spell)
	if spell == nil then return false end
	local name = C_Spell.GetSpellName(spell) or spell
	for _, base in ipairs(STEALTH_NAMED) do
		if name == C_Spell.GetSpellName(base) then return true end
	end
	for _, id in ipairs(STEALTH_IDS) do
		if spell == id then return true end
	end
	return false
end

function S.IsStealthed()
	if IsStealthed then return IsStealthed() and true or false end
	local id = S.KnownSpell()
	if not id then return false end
	local ok, data = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
	return ok and data ~= nil
end

-------------------------------------------------------------------------------
--  Eating, read from the character's auras on every call
-------------------------------------------------------------------------------

local function ItemId(item)
	if type(item) == "number" then return item end
	if type(item) == "string" then return tonumber(item:match("item:(%d+)") or item) end
end

-- What an eating aura can be called or numbered: the classic "Food" aura and
-- the spell of every food that may be eaten. Well Fed never counts.
local function EatingSignatures()
	local names, ids = {}, {}
	local food = C_Spell.GetSpellName(FOOD_SPELL)
	if food then names[food] = true end
	ids[FOOD_SPELL] = true
	local items = S.FoodItems()
	if foodItem then items[#items + 1] = foodItem end
	-- Recovery foods in the bags, also when eaten by hand.
	if ns.db and ns.db.recoveryFood then
		for _, id in ipairs(ns.Recovery.FoodIds()) do items[#items + 1] = id end
	end
	for _, item in ipairs(items) do
		local id = ItemId(item)
		local spellName, spellID = nil, nil
		if id then spellName, spellID = C_Item.GetItemSpell(id) end
		if spellName then names[spellName] = true end
		if spellID then ids[spellID] = true end
	end
	local wellFed = C_Spell.GetSpellName(WELL_FED_SPELL)
	if wellFed then names[wellFed] = nil end
	ids[WELL_FED_SPELL] = nil
	return names, ids, wellFed
end

-- Every helpful aura on the player, as plain readable fields.
local function PlayerAuras()
	local out = {}
	for i = 1, 255 do
		local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
		if not ok or not a then break end
		if not issecretvalue(a) then
			local name, id, dur, exp = a.name, a.spellId, a.duration, a.expirationTime
			out[#out + 1] = {
				name = (not issecretvalue(name)) and name or nil,
				spellId = (not issecretvalue(id)) and id or nil,
				duration = (not issecretvalue(dur)) and dur or nil,
				expirationTime = (not issecretvalue(exp)) and exp or nil,
			}
		end
	end
	return out
end
S.PlayerAuras = PlayerAuras

-- The eating aura on the player right now, or nil. Well Fed, which stays for
-- minutes after the meal, is not eating: it neither carries the eating name
-- nor lasts as briefly.
function S.EatingAura()
	local names, ids, wellFed = EatingSignatures()
	for _, a in ipairs(PlayerAuras()) do
		local match = (a.spellId and ids[a.spellId]) or (a.name and names[a.name])
		if match and a.name ~= wellFed
			and not (a.duration and (a.duration <= 0 or a.duration > MAX_EATING)) then
			return a
		end
	end
end

-- What this eating aura is for: { buff = waits for Well Fed, heal = waits
-- for full health, kind = "recovery" | "buff" }. Decided at the first press
-- or aura change that sees it and kept until it ends, so health rising above
-- the threshold during the meal changes nothing.
function S.MealKind(eating)
	if meal and meal.spellId == eating.spellId and meal.expirationTime == eating.expirationTime then
		return meal
	end
	local on = ns.db and ns.db.recoveryFood
	local R = ns.Recovery
	local recovery = on and (recoveryUsed or R.IsRecoveryAura(eating)) or false
	meal = {
		spellId = eating.spellId, expirationTime = eating.expirationTime,
		kind = recovery and "recovery" or "buff",
		buff = not recovery,
		heal = recovery or (on and R.Below()) or false,
	}
	recoveryUsed = nil
	return meal
end

-- Whether the meal running now is protected, and its kind.
function S.MealProtected(eating)
	local m = S.MealKind(eating)
	local protected = (m.heal and not ns.Recovery.Full()) or (m.buff and not S.FoodBuffOk())
	return protected and true or false, m.kind
end

-------------------------------------------------------------------------------
--  Decisions
-------------------------------------------------------------------------------

-- Seconds of real cooldown left, 0 when ready (the global cooldown does not
-- count), nil when it is running but the client will not say for how long.
local function CooldownLeft(id)
	local cd = C_Spell.GetSpellCooldown(id)
	if not (cd and cd.isActive) or cd.isOnGCD then return 0 end
	local start, dur = cd.startTime, cd.duration
	if start == nil or dur == nil or issecretvalue(start) or issecretvalue(dur) then return nil end
	return math.max(0, start + dur - GetTime())
end

-- Whether Stealth can be cast now. Returns the spell; or nil and "block" when
-- it is coming (cooldown); or nil when it will not come.
local function Usable(state)
	local id = S.KnownSpell()
	if not id then
		if not state.noted then state.noted = true; ns.Notice("Stealth option is on, but this character knows no Stealth.") end
		return nil
	end
	local name = C_Spell.GetSpellName(id) or "Stealth"
	local left = CooldownLeft(id)
	if left == nil or left > 0 then
		ns.Notice(left and string.format("%s is ready in %d s. Press again then.", name, math.ceil(left))
			or (name .. " is on cooldown. Press again when it is ready."))
		return nil, "block"
	end
	if IsMounted() or not C_Spell.IsSpellUsable(id) then
		if not state.noted then state.noted = true; ns.Notice(name .. " cannot be used right now (mounted or wrong form).") end
		return nil
	end
	if state.tries and state.tries >= S.MAX_TRIES then
		if not state.noted then state.noted = true; ns.Notice(name .. " did not start.") end
		return nil
	end
	return id
end

function S.BeforeChoice()
	local now = GetTime()
	local eating = S.EatingAura()
	if eating then
		foodUsedAt = nil
		-- Recovery meal at full health, or buff meal with its buff on: the
		-- rest of the meal is not needed, the press goes on.
		if not S.MealProtected(eating) then return nil end
		-- Stealthed: nothing to do, and Stealth must not be toggled off. With
		-- the Stealth option off the meal is still protected: nothing at all.
		if not ns.db.stealthFirst or S.IsStealthed() or stealthEndsMeals then return "block" end
		local id = Usable(noted)
		if not id then return "block" end
		castAt, castExpires = now, eating.expirationTime
		return "cast", id
	end
	noted = {}
	meal = nil
	if foodUsedAt then
		-- The bite may not have registered yet: never a second food.
		if now - foodUsedAt < S.CONFIRM_WAIT then return "block" end
		foodUsedAt, recoveryUsed = nil, nil  -- the food was used but no eating started
	end
	return nil
end

function S.AfterChoice(action)
	if not action then return nil end
	local now = GetTime()

	if action.kind == "food" or action.kind == "recovery" then
		foodUsedAt, foodItem = now, action.item
		recoveryUsed = action.kind == "recovery" or nil
		return nil  -- eat first; Stealth comes on a press during the meal
	end
	if not ns.db.stealthFirst then return nil end

	-- A buff or a weapon item (poison): Stealth first.
	-- The action is a Stealth itself (ticked in the buff list): leave it.
	if action.kind == "buff" and S.IsStealthSpell(action.spell) then return nil end

	if run and now - run.last > S.RUN_GAP then run = nil end
	run = run or { tries = 0 }
	run.last = now

	if S.IsStealthed() then
		run.seen = true
		return nil
	end
	-- Stealthed earlier in this run, so an action broke it: carry on rather
	-- than spend another Stealth on every pending action.
	if run.seen then return nil end

	local id, wait = Usable(run)
	if wait then return wait end
	if not id then return nil end  -- no Stealth to be had: go ahead without it
	run.tries = run.tries + 1
	return "cast", id
end

function S.Reset()
	run, foodUsedAt, castAt, castExpires = nil, nil, nil, nil
	recoveryUsed, meal = nil, nil
	noted = {}
end

-- Only bookkeeping here, never a cast: whether our Stealth ended a meal, and
-- the run seeing Stealth between keypresses. Combat forgets everything.
local f = CreateFrame("Frame")
f:RegisterEvent("UPDATE_STEALTH")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterUnitEvent("UNIT_AURA", "player")
f:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then
		S.Reset()
	elseif event == "UNIT_AURA" then
		-- The meal has shown up: the wait for it is over, so an interrupted
		-- meal leaves nothing pending behind.
		local eating = S.EatingAura()
		if foodUsedAt and eating then
			foodUsedAt = nil
			S.MealKind(eating)  -- settle the kind while it is known how it began
		end
		-- The meal ended or was interrupted: forget it, the next press looks
		-- at everything afresh.
		if meal and not eating then meal = nil end
		if castAt and not S.EatingAura() then
			local now = GetTime()
			if now - castAt <= S.BREAK_WINDOW and castExpires and castExpires - castAt > S.BREAK_WINDOW + 1 then
				stealthEndsMeals = true
				ns.Print("Stealth interrupted eating. Until the next /reload Stealth is no longer used during meals.")
			end
			castAt, castExpires = nil, nil
		end
	elseif run and S.IsStealthed() then
		run.seen = true
	end
end)
