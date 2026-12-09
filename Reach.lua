local ADDON, ns = ...
-- NgcFarm_Buff: from ForeverBuff_ngcified 1.5.1 (Reach.lua), merged; adjusted to the one namespace.

-- Whether a group member can be buffed from here.
--
-- What the client can tell before a cast:
--   offline              UnitIsConnected
--   other phase/instance UnitPhaseReason, where the client has it
--   too far to be seen   UnitIsVisible (about 100 yd; says nothing about walls)
--   out of spell range   C_Spell.IsSpellInRange(spell, unit) == false
-- Line of sight: there is no API that answers it before casting, and
-- UnitIsVisible is not one. So a member only counts as out of sight for
-- LOS_SKIP seconds after a cast of ours on them failed with the client's own
-- "not in line of sight" error, and a cast that lands on them clears it.

local R = {}
ns.Reach = R

local issecretvalue = issecretvalue or function() return false end

R.LOS_SKIP = 10    -- seconds a member is skipped after a confirmed line-of-sight error
R.LOS_WINDOW = 1   -- seconds after our keypress in which such an error is ours

local losUntil = {}  -- [guid] = time
local lastCast       -- { guid, at }

local function Guid(unit)
	local g = UnitGUID(unit)
	if g == nil or issecretvalue(g) then return nil end
	return g
end

-- Called for every keypress that casts on a unit.
function R.NoteCast(unit)
	local guid = unit and Guid(unit)
	lastCast = guid and { guid = guid, at = GetTime() } or nil
end

function R.LosBlocked(unit)
	local guid = Guid(unit)
	local t = guid and losUntil[guid]
	if t and t > GetTime() then return true end
	if t then losUntil[guid] = nil end
	return false
end

local function Flag(v)
	return v ~= nil and not issecretvalue(v) and v
end

-- Returns true, or false and why: "offline", "phased", "far", "sight", "range".
function R.Reachable(unit, spell)
	if not UnitExists(unit) then return false, "gone" end
	if UnitIsConnected and Flag(UnitIsConnected(unit)) == false then return false, "offline" end
	if UnitPhaseReason and Flag(UnitPhaseReason(unit)) then return false, "phased" end
	if UnitIsVisible and Flag(UnitIsVisible(unit)) == false then return false, "far" end
	if R.LosBlocked(unit) then return false, "sight" end
	if spell then
		local ok, inRange = pcall(C_Spell.IsSpellInRange, spell, unit)
		if ok and Flag(inRange) == false then return false, "range" end
	end
	return true
end

-- Whether the unit carries none of the named auras.
function R.Lacks(unit, names)
	for _, name in ipairs(names) do
		local ok, data = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, name, "HELPFUL")
		if ok and data ~= nil then return false end
	end
	return true
end

local LOS_TEXT = SPELL_FAILED_LINE_OF_SIGHT or "Target not in line of sight"

local f = CreateFrame("Frame")
f:RegisterEvent("UI_ERROR_MESSAGE")
f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:SetScript("OnEvent", function(_, event, a1, a2)
	local now = GetTime()
	if event == "UI_ERROR_MESSAGE" then
		local message = a2
		if message == LOS_TEXT and lastCast and now - lastCast.at <= R.LOS_WINDOW then
			losUntil[lastCast.guid] = now + R.LOS_SKIP
			lastCast = nil
		end
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		if lastCast and now - lastCast.at <= 2 then
			losUntil[lastCast.guid] = nil
			lastCast = nil
		end
	elseif event == "GROUP_ROSTER_UPDATE" then
		for guid, t in pairs(losUntil) do
			if t <= now then losUntil[guid] = nil end
		end
	end
end)
