local ADDON, ns = ...
-- NgcFarm_Buff. Derived from ForeverBuff 0.17.0 by FeuerRabe (Minimap.lua), MIT License: see
-- LICENSE. Change: the libraries are not embedded. LibDataBroker-1.1 and LibDBIcon-1.0 are used
-- when another addon has loaded them (most do: Questie, TradeSkillMaster, ...); without them there
-- is no minimap button, and the options open from NgcFarm's shortcut or /ngcbuff.

local DIMMED = 0.45
local launcher, DBIcon, registered

local function Libs()
	local stub = rawget(_G, "LibStub")
	if type(stub) ~= "table" then return nil end
	local ldb = stub("LibDataBroker-1.1", true)
	return ldb, stub("LibDBIcon-1.0", true)
end

local function Create()
	if launcher then return launcher end
	local ldb, icon = Libs()
	if not ldb then return nil end
	DBIcon = icon
	launcher = ldb:NewDataObject(ADDON, {
		type = "data source",
		label = "Missing buffs",
		text = "0",
		icon = ns.ICON,
		OnClick = function(_, button)
			if button == "RightButton" then
				ns.SetEnabled(not ns.db.enabled)
			else
				ns.ToggleOptions()
			end
		end,
		OnTooltipShow = function(tooltip)
			tooltip:AddLine("NgcFarm_Buff")
			if not ns.IsActive() then
				tooltip:AddLine("|cffffc040Standing by: ForeverBuff is still loaded.|r", 1, 1, 1)
			else
				tooltip:AddLine(ns.db.enabled and "|cff40ff40Enabled|r" or "|cffff4040Disabled|r", 1, 1, 1)
			end
			tooltip:AddLine(" ")
			tooltip:AddLine("Left click: options", 0.7, 0.7, 0.7)
			tooltip:AddLine("Right click: switch on or off", 0.7, 0.7, 0.7)
			tooltip:AddLine("Drag: move around the minimap", 0.7, 0.7, 0.7)
		end,
	})
	return launcher
end

-- LibDBIcon keeps position and visibility in the table it is handed (db.minimap, imported from
-- ForeverBuff). Called at login and again after a reset, which replaces that table.
function ns.InitMinimap()
	if not Create() or not DBIcon then return end
	if registered then
		DBIcon:Refresh(ADDON, ns.db.minimap)
	else
		DBIcon:Register(ADDON, launcher, ns.db.minimap)
		registered = true
	end
	ns.RefreshMinimap()
end

function ns.HasMinimapButton() return registered and true or false end

function ns.RefreshMinimap()
	if not launcher then return end
	local c = (ns.db and ns.db.enabled and ns.IsActive()) and 1 or DIMMED
	launcher.iconR, launcher.iconG, launcher.iconB = c, c, c
end

-- Broker displays show how many things are lacking (the warning's scan feeds it).
function ns.SetBrokerCount(count)
	if launcher then launcher.text = tostring(count) end
end
