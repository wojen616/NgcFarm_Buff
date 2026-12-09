local _, ns = ...
-- NgcFarm_Buff. Derived from ForeverBuff 0.17.0 by FeuerRabe (Thanks.lua), MIT License:
-- see LICENSE. Changes for NgcFarm_Buff are marked where they matter.


-- Thanks a player outside the group who buffs you, with the /thank emote
-- (/danke on a German client). Off by default, switched on in the options.
--
-- The caster comes from the aura's sourceUnit, the only source there is:
-- Forever has no combat log. The client only fills sourceUnit while it has a
-- unit token for the caster, such as target, mouseover or a nameplate, so a
-- stranger without one goes unthanked. Group members buff each other all the
-- time and are never thanked.

local AGAIN = 300   -- seconds before the same player is thanked again
local thanked = {}  -- [name] = GetTime() of the last thanks

local issecretvalue = issecretvalue or function() return false end

-- During an encounter the client blocks addon chat, emotes included.
local function ChatBlocked()
	local kind = Enum.AddOnRestrictionType and Enum.AddOnRestrictionType.Chat
	return kind ~= nil and C_RestrictedActions ~= nil
		and C_RestrictedActions.IsAddOnRestrictionActive(kind)
end

local function Stranger(unit)
	return not issecretvalue(unit) and unit ~= nil and UnitIsPlayer(unit)
		and not UnitIsUnit(unit, "player")
		and not UnitInParty(unit) and not UnitInRaid(unit)
end

local frame = CreateFrame("Frame")
frame:RegisterUnitEvent("UNIT_AURA", "player")
frame:SetScript("OnEvent", function(_, _, _, info)
	-- NgcFarm_Buff: only while it is the active system, never next to ForeverBuff (two thanks).
	if not (ns.db and ns.db.thank and info and info.addedAuras and ns.IsActive()) then return end
	if ns.AurasHidden() or ChatBlocked() then return end
	for _, aura in ipairs(info.addedAuras) do
		if not issecretvalue(aura.isHelpful) and aura.isHelpful and Stranger(aura.sourceUnit) then
			local name = GetUnitName(aura.sourceUnit, true)
			local now = GetTime()
			if name and now - (thanked[name] or -AGAIN) >= AGAIN then
				thanked[name] = now
				C_ChatInfo.PerformEmote("THANK", name)
			end
		end
	end
end)
