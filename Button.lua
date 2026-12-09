local ADDON, ns = ...
-- NgcFarm_Buff: the cast button. Derived from ForeverBuff 0.17.0 by FeuerRabe (Button.lua, MIT
-- License: see LICENSE); the Stealth and meal rules of ForeverBuff_ngcified now sit directly in
-- this PreClick instead of a wrapper around someone else's.
--
-- Built from SecureActionButtonTemplate alone, with the action written from an ordinary Lua
-- PreClick: no secure snippets. So it works out of combat only (attributes are locked in combat),
-- and every protected action - a spell, using an item - happens only because the key was pressed.
-- Nothing is cast or used from an event or a timer. PostClick clears the button again, so no
-- action outlives the click and a keypress in combat finds nothing.

-- Key-down only: a CLICK binding sends a down and an up; with "AnyDown" alone (and useOnKeyDown)
-- one press acts once, on the down, without waiting for the key to be released.
local function MakeButton(name)
	local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyDown")
	b:SetAttribute("useOnKeyDown", true)
	b:SetSize(1, 1)
	b:SetAlpha(0)
	b:EnableMouse(false)
	b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", -100, -100)
	b:Show()  -- parented to UIParent and never hidden: works whatever window is open or closed
	return b
end
local btn = MakeButton("NgcFarmBuffButton")
local foodBtn = MakeButton("NgcFarmBuffFoodButton")

ns.button, ns.foodButton = btn, foodBtn
ns.BINDING = "CLICK NgcFarmBuffButton:LeftButton"
ns.FOOD_BINDING = "CLICK NgcFarmBuffFoodButton:LeftButton"

local function Clear(self)
	self:SetAttribute("type", nil)
	self:SetAttribute("spell", nil)
	self:SetAttribute("unit", nil)
	self:SetAttribute("macrotext", nil)
	self:SetAttribute("item", nil)
	self:SetAttribute("target-slot", nil)
end

local function CastSpell(self, spell, unit)
	self:SetAttribute("type", "spell")
	self:SetAttribute("unit", unit)
	self:SetAttribute("spell", spell)
end

-- Puts one planner action onto the button.
local function Apply(self, a)
	if a.kind == "buff" or (a.kind == "weapon" and a.spell) then
		-- A weapon imbue enchants the weapon when cast; the hand only decides what is checked.
		CastSpell(self, a.spell, a.unit or "player")
		if a.unit and a.unit ~= "player" then ns.Reach.NoteCast(a.unit) end
	elseif a.slot then
		-- A weapon item puts up a cursor for what it goes on; the template answers with target-slot.
		self:SetAttribute("type", "item")
		self:SetAttribute("item", "item:" .. a.item)
		self:SetAttribute("target-slot", a.slot)
		ns.Weapons.NoteApply(a.slot, a.item)
	else
		self:SetAttribute("type", "item")
		self:SetAttribute("item", "item:" .. a.item)
	end
end

local errorSaid = false
local function Choose(self)
	pcall(ns.Weapons.ObserveAll)
	-- 1. The character as it is right now: during a protected meal the planner is not asked at
	--    all; the press casts Stealth or does nothing.
	local decision, spell = ns.Stealth.BeforeChoice()
	if decision == "cast" then CastSpell(self, spell) return end
	if decision == "block" then return end
	-- 2. The one choice of what is next.
	local a, why = ns.Planner.Next()
	if not a then
		if why == "skipped" then ns.Notice("Buff food is skipped in dungeons and raids.") else ns.Nothing() end
		return
	end
	-- Eaten on the move, the food leaves the bags uneaten.
	if (a.kind == "food" or a.kind == "recovery") and IsPlayerMoving() then
		ns.StandStill(a.kind == "recovery")
		return
	end
	-- 3. Stealth first for buffs, poisons and weapon items; food is eaten first.
	local d, sp = ns.Stealth.AfterChoice({ kind = a.kind, spell = a.spell, item = a.item and ("item:" .. a.item) })
	if d == "cast" then CastSpell(self, sp) return end
	if d == "block" then return end
	Apply(self, a)
end

-- "NgcFarm Buff — food": the best recovery food now, before anything else. During a meal the
-- same rules as the main key apply (Stealth or nothing).
local function ChooseFood(self)
	local decision, spell = ns.Stealth.BeforeChoice()
	if decision == "cast" then CastSpell(self, spell) return end
	if decision == "block" then return end
	if not ns.db.recoveryFood then
		ns.Notice("Recovery food is off: tick \"Eat recovery food at low health\" in /ngcbuff (Items).")
		return
	end
	if UnitIsDeadOrGhost("player") then return end
	local best = ns.Recovery.Best()
	if not best then
		ns.Notice("No recovery food in your bags (/ngcbuff food shows why).")
		return
	end
	if IsPlayerMoving() then ns.StandStill(true) return end
	ns.Stealth.AfterChoice({ kind = "recovery", item = "item:" .. best.id })
	Apply(self, { kind = "recovery", item = best.id })
end

local function PreClick(choose)
	return function(self)
		if InCombatLockdown() then return end
		Clear(self)
		if not ns.IsActive() then
			ns.Migration.StandbyNotice()
			return
		end
		if not ns.db.enabled then
			ns.Notice("Disabled. Use /ngcbuff on to switch it back on.")
			return
		end
		-- Pressing the key mid-cast would only clip the cast that is already running.
		if UnitCastingInfo("player") or UnitChannelInfo("player") then return end
		-- Every buff would look missing; casting blind would only repeat the first.
		if ns.AurasHidden() then
			ns.Paused()
			return
		end
		local ok, err = pcall(choose, self)
		if not ok then
			Clear(self)
			if not errorSaid then
				errorSaid = true
				ns.Print("|cffff6040Internal error:|r " .. tostring(err) .. " (/ngcbuff diag, please report).")
			end
		end
	end
end

local function PostClick(self)
	if InCombatLockdown() then return end
	Clear(self)
end

btn:SetScript("PreClick", PreClick(Choose))
btn:SetScript("PostClick", PostClick)
foodBtn:SetScript("PreClick", PreClick(ChooseFood))
foodBtn:SetScript("PostClick", PostClick)

BINDING_HEADER_NGCFARMBUFF = "NgcFarm_Buff"
_G["BINDING_NAME_CLICK NgcFarmBuffButton:LeftButton"] = "NgcFarm Buff \226\128\148 next action"
_G["BINDING_NAME_CLICK NgcFarmBuffFoodButton:LeftButton"] = "NgcFarm Buff \226\128\148 food"
