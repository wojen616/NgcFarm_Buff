local ADDON, ns = ...
-- NgcFarm_Buff: its page and shortcut in NgcFarm (module API v3). The settings themselves live in
-- the NgcFarm_Buff window (Options.lua); the page shows the state and opens it.

local API = NgcFarmAPI
if not (API and API.RegisterModule) then return end

local GOLD = { 0.91, 0.71, 0.43 }

local function StatusText()
	local db = ns.db
	if not db then return "Loading..." end
	local M = ns.Migration
	local lines = {}
	if ns.mode == "standby" then
		lines[#lines + 1] = "|cffffc040Standing by:|r ForeverBuff is still on for this character, so NgcFarm_Buff does nothing yet. Open the options and use Switch."
	elseif not db.enabled then
		lines[#lines + 1] = "|cffff6040Buffing is off.|r"
	else
		lines[#lines + 1] = "|cff40ff40Active.|r " .. #ns.active .. " buffs tracked."
	end
	local keys = M.Keys(ns.BINDING)
	lines[#lines + 1] = #keys > 0 and ("Key: |cffffd100" .. table.concat(keys, ", ") .. "|r")
		or ("|cffffc040No key bound.|r " .. M.HOW_TO_BIND)
	if ns.mode ~= "standby" and ns.Planner then
		local ok, lacking = pcall(ns.Planner.Lacking)
		if ok and type(lacking) == "table" then
			lines[#lines + 1] = #lacking == 0 and "Nothing missing right now."
				or ("Missing now: " .. #lacking .. " (see the reminder).")
		end
	end
	return table.concat(lines, "\n\n")
end

local page
local function Build(p)
	page = p
	p.logo = p:CreateTexture(nil, "ARTWORK")
	p.logo:SetSize(40, 40)
	p.logo:SetPoint("TOPLEFT", 20, -10)
	p.logo:SetTexture(ns.LOGO)
	p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	p.title:SetPoint("TOPLEFT", 70, -14)
	p.title:SetText("NGCFARM BUFF")
	p.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
	p.sub = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	p.sub:SetPoint("TOPLEFT", 70, -36)
	p.sub:SetText("Buffs, buff food, poisons and stones on one key. Based on ForeverBuff by FeuerRabe.")

	p.status = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	p.status:SetPoint("TOPLEFT", 22, -74)
	p.status:SetPoint("RIGHT", p, "RIGHT", -22, 0)
	p.status:SetJustifyH("LEFT")
	p.status:SetSpacing(2)

	p.open = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
	p.open:SetSize(160, 24)
	p.open:SetPoint("TOPLEFT", p.status, "BOTTOMLEFT", 0, -16)
	p.open:SetText("Open options")
	p.open:SetScript("OnClick", function() ns.ToggleOptions(ns.mode == "standby" and 6 or 1) end)

	p.hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	p.hint:SetPoint("TOPLEFT", p.open, "BOTTOMLEFT", 0, -10)
	p.hint:SetText("Also /ngcbuff. Keys: General tab of the options, or Key Bindings > AddOns > NgcFarm_Buff.")
end

local function OnShow()
	if page and page.status then page.status:SetText(StatusText()) end
end

API.RegisterModule({
	id = "buff", name = "NgcFarm Buff", icon = ns.ICON,
	description = "Buffs, buff food, poisons and sharpening stones on one key (based on ForeverBuff).",
	Build = Build, OnShow = OnShow,
	-- The shortcut opens the NgcFarm_Buff window itself; nothing is cast from it.
	shortcut = {
		label = "Buff", action = "Open buff options", icon = ns.ICON,
		Open = function() ns.ToggleOptions(ns.mode == "standby" and 6 or 1) return true end,
		Hint = function()
			if ns.mode == "standby" then return "Standing by: ForeverBuff is still on" end
			if ns.db and not ns.db.enabled then return "Buffing is off" end
			return nil
		end,
	},
})
