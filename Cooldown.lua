local ADDON, ns = ...
-- NgcFarm_Buff: cooldown sweep on the reminder's icons (mini icons and the text line's icon).
--
-- Shows how long until the thing on the icon can be cast or used: its own cooldown, or the global
-- cooldown when that is what is running. Display only: what the key does and what the reminder
-- lists do not depend on it. Nothing on samples, watched auras (the key cannot apply them) and
-- chosen items that are not in the bags.

local issecretvalue = issecretvalue or function() return false end

local Cd = {}
ns.Cooldown = Cd

local GCD_SPELL = 61304   -- the game's own "Global Cooldown" spell

-- A sweep over an icon; anchor: the texture it covers.
function Cd.Create(parent, anchor)
	local cd = CreateFrame("Cooldown", nil, parent, "CooldownFrameTemplate")
	cd:SetAllPoints(anchor)
	cd:EnableMouse(false)   -- tooltip, drag and item picker stay with the icon below
	cd:SetDrawEdge(false)
	cd:SetDrawBling(false)
	return cd
end

-- start, duration, whether it is only the global cooldown; nil when ready, or when the client
-- keeps the times secret.
local function Spell(id)
	local c = C_Spell.GetSpellCooldown(id)
	if not c then return nil end
	local start, dur = c.startTime, c.duration
	if start == nil or dur == nil or issecretvalue(start) or issecretvalue(dur) then return nil end
	if start <= 0 or dur <= 0 or start + dur <= GetTime() then return nil end
	return start, dur, (id == GCD_SPELL or c.isOnGCD) and true or false
end

local function Item(id)
	local get = C_Item.GetItemCooldown or (C_Container and C_Container.GetItemCooldown)
	if not get then return nil end
	local start, dur = get(id)
	if start == nil or dur == nil or issecretvalue(start) or issecretvalue(dur) then return nil end
	if start <= 0 or dur <= 0 or start + dur <= GetTime() then return nil end
	return start, dur, false
end

-- What to show for a reminder entry: start, duration, global only; nil = nothing. When both run,
-- the one that ends later.
function Cd.For(r)
	if type(r) ~= "table" or r.sample or r.short or type(r.e) ~= "table" or r.e.watched then return nil end
	local id = r.e.food or r.e.item
	if not id and not r.e.spell then return nil end
	local start, dur, global
	if id then start, dur, global = Item(id) else start, dur, global = Spell(r.e.spell) end
	local gs, gd = Spell(GCD_SPELL)
	if gs and (not start or gs + gd > start + dur) then return gs, gd, true end
	return start, dur, global
end

function Cd.Apply(cd, r)
	local start, dur, global = Cd.For(r)
	if start then
		cd:SetHideCountdownNumbers(global)   -- numbers only on a real cooldown
		cd:SetCooldown(start, dur)
	else
		cd:Clear()
	end
end

-- Only the sweeps: the list itself follows its own events and ticker.
local f = CreateFrame("Frame")
for _, event in ipairs({ "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN" }) do f:RegisterEvent(event) end
f:SetScript("OnEvent", function()
	ns.Mini.RefreshCooldowns()
	ns.RefreshWarningCooldown()
end)
