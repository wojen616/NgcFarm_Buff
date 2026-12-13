local ADDON, ns = ...
-- NgcFarm_Buff. Derived from ForeverBuff 0.17.0 by FeuerRabe (Remind.lua), MIT License: see
-- LICENSE. Changes: the list of lacking things comes from Planner.lua (same rules and order as the
-- keybind, members out of reach left out when that option is on, buff food left out where it is
-- skipped).

-- Reminder for buffs that are missing or about to run out.
--
-- Out of combat only, for two reasons: buffs cannot be cast in combat at all
-- (secure button attributes are locked there), so a warning you could not act
-- on would be noise, and staying out of combat keeps the aura reads clear of
-- the restrictions that apply there.

local INTERVAL = 2
local ICON_SIZE = 28
local ICON_GAP = 8
local ROW_GAP = 4   -- between the icons of the icons-only row

local frame = CreateFrame("Frame", "NgcFarmBuffWarning", UIParent)
frame:SetSize(200, ICON_SIZE)
frame:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
frame:Hide()

local icon = frame:CreateTexture(nil, "ARTWORK")
icon:SetSize(ICON_SIZE, ICON_SIZE)
icon:SetPoint("LEFT")
icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

local text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
text:SetPoint("LEFT", icon, "RIGHT", ICON_GAP, 0)
text:SetJustifyH("LEFT")

-- Icons for the icons-only row, made on demand, each with the time left of a
-- buff that is running out. The first one doubles as the text mode's icon.
local icons, timers = { icon }, {}
local function IconAt(i)
	if not icons[i] then
		local t = frame:CreateTexture(nil, "ARTWORK")
		t:SetSize(ICON_SIZE, ICON_SIZE)
		t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		icons[i] = t
	end
	if not timers[i] then
		local s = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
		s:SetPoint("BOTTOM", icons[i], "BOTTOM", 0, 1)
		timers[i] = s
	end
	return icons[i], timers[i]
end

-- Blizzard's Edit Mode backdrop, the blue of its own frames there.
local editBg = frame:CreateTexture(nil, "BACKGROUND")
editBg:SetPoint("TOPLEFT", -6, 6)
editBg:SetPoint("BOTTOMRIGHT", 6, -6)
editBg:SetColorTexture(0.1, 0.5, 1, 0.35)
editBg:Hide()

-- Alt + drag moves the warning. It only takes the mouse while Alt is held, so
-- any other click goes through to the world behind it. A drag in progress
-- keeps the mouse even if Alt is let go, or the drop would never arrive.
-- In Edit Mode it takes the mouse without Alt. Locked, it never moves.
local dragging, editing = false, false
local function Grab()
	return not (ns.db and ns.db.lockWarning) and (editing or IsAltKeyDown())
end
frame:SetMovable(true)
frame:SetClampedToScreen(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", function(self)
	dragging = true
	self:StartMoving()
end)
frame:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing()
	dragging = false
	self:EnableMouse(Grab())
	local point, _, relPoint, x, y = self:GetPoint()
	ns.db.warnPos = { point, relPoint, x, y }
end)
-- Combat hides the warning, possibly mid-drag; the drop is then taken here.
frame:SetScript("OnHide", function(self)
	if dragging then self:GetScript("OnDragStop")(self) end
end)

-- Changes that decide what is lacking show at once instead of on the next
-- tick. They come in bursts, so all of one moment share a single update.
local queued = false
local function Queue()
	if queued then return end
	queued = true
	C_Timer.After(0.2, function()
		queued = false
		ns.UpdateWarning()
	end)
end

frame:RegisterEvent("MODIFIER_STATE_CHANGED")
for _, event in ipairs({ "UNIT_AURA", "UNIT_INVENTORY_CHANGED", "PLAYER_EQUIPMENT_CHANGED",
	"GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED",
	"ADDON_RESTRICTION_STATE_CHANGED" }) do
	frame:RegisterEvent(event)
end
frame:SetScript("OnEvent", function(self, event, unit)
	if event == "MODIFIER_STATE_CHANGED" then
		if not dragging then self:EnableMouse(Grab()) end
	-- Auras on nameplates and other units the addon never buffs are skipped.
	elseif event ~= "UNIT_AURA" or unit == "player" or unit == "target"
		or unit:find("^party") or unit:find("^raid") then
		Queue()
	end
end)

-- In Blizzard's Edit Mode the warning shows a sample to place it by and can
-- be dragged without Alt. Aura data is only a preview there, so nothing real
-- is checked while it is open.
if EventRegistry then
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		editing = true
		editBg:Show()
		frame:EnableMouse(Grab())
		ns.UpdateWarning()
	end, frame)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		editing = false
		editBg:Hide()
		if not dragging then frame:EnableMouse(Grab()) end
		ns.UpdateWarning()
	end, frame)
end

function ns.LockWarning(on)
	ns.db.lockWarning = on
	if not dragging then frame:EnableMouse(Grab()) end
end

-- The saved size and position, or the default above the middle of the screen.
-- Offsets count in the warning's own scaled units, hence the division.
function ns.PlaceWarning()
	local scale = ns.db.warnScale or 1
	local p = ns.db.warnPos
	frame:SetScale(scale)
	frame:ClearAllPoints()
	if p then
		frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 200 / scale)
	end
end

-- Resizing keeps the warning where it is on screen: the saved offsets are
-- converted to the new scale.
function ns.ScaleWarning(scale)
	local p, old = ns.db.warnPos, ns.db.warnScale or 1
	if p then
		p[3], p[4] = p[3] * old / scale, p[4] * old / scale
	end
	ns.db.warnScale = scale
	ns.PlaceWarning()
end

local function Find()
	return ns.Planner.Lacking()
end

function ns.FormatLeft(sec)
	sec = math.floor(sec)
	if sec >= 60 then
		return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
	end
	return sec .. "s"
end

local FormatLeft = ns.FormatLeft

function ns.TextureOf(e)
	if e.food or e.item then return C_Item.GetItemIconByID(e.food or e.item) end
	return e.spell and C_Spell.GetSpellTexture(e.spell) or 134400  -- question mark
end
local TextureOf = ns.TextureOf

-- What one lacking entry is called, and on whom or which hand: "Arcane Intellect on Tank".
-- Shared by the text line and the mini icons' tooltips.
function ns.LackingName(r)
	local e = r.e
	local name
	if e.food then
		name = ns.WellFedName()
	elseif e.item then
		name = C_Item.GetItemNameByID(e.item) or "?"
	else
		name = e.spell and C_Spell.GetSpellName(e.spell) or "?"
	end
	local who
	if r.slot then
		who = (r.slot == ns.OFF_HAND) and " (off hand)" or " (main hand)"
	elseif r.unit then
		who = UnitIsUnit(r.unit, "player") and "" or (" on " .. (UnitName(r.unit) or "?"))
	else
		who = ""
	end
	return name, who
end

function ns.WarningEditing() return editing end

-- Shows the first n icons side by side and hides the rest; returns the width.
local function Row(n)
	for i = 1, math.max(n, #icons) do
		local t, timer = IconAt(i)
		if i <= n then
			t:ClearAllPoints()
			t:SetPoint("LEFT", frame, "LEFT", (i - 1) * (ICON_SIZE + ROW_GAP), 0)
			t:Show()
		else
			t:Hide()
		end
		timer:SetText("")
	end
	return n * ICON_SIZE + (n - 1) * ROW_GAP
end

-- One icon and a line of text for the next buff in cast order.
local function ShowText(label, left, texture)
	Row(1)
	icon:SetTexture(texture)
	if left then
		text:SetText(string.format("%s - %s left", label, FormatLeft(left)))
		text:SetTextColor(1, 0.75, 0.2)
	else
		text:SetText(label .. " - missing")
		text:SetTextColor(1, 0.35, 0.35)
	end
	text:Show()
	frame:SetWidth(ICON_SIZE + ICON_GAP + text:GetStringWidth())
end

-- One icon per lacking buff, with the time left on those running out.
local function ShowIcons(list)
	text:Hide()
	frame:SetWidth(Row(#list))
	for i, r in ipairs(list) do
		icons[i]:SetTexture(TextureOf(r.e))
		timers[i]:SetText(r.left and FormatLeft(r.left) or "")
	end
end

local function ShowSample()
	if ns.db.iconsOnly then
		local list = {}
		for i = 1, math.max(1, math.min(3, #ns.active)) do list[i] = { e = ns.active[i] or {} } end
		ShowIcons(list)
	else
		local e = ns.active[1] or {}
		ShowText(e.spell and C_Spell.GetSpellName(e.spell) or "NgcFarm_Buff", nil, TextureOf(e))
	end
	frame:Show()
end

-- With mini mode on (Mini.lua) the mini icons take the warning's place: same list, same rules
-- for when it shows; this frame then stays hidden.
function ns.UpdateWarning()
	local Mini = ns.Mini
	-- Before login nothing is known yet.
	if not ns.db or not ns.IsActive() then
		frame:Hide()
		Mini.Update(nil)
		return
	end
	local mini = Mini.On()
	if editing then
		if mini then frame:Hide() else ShowSample() end
		Mini.Update(nil)
		return
	end
	if InCombatLockdown() or ns.AurasHidden() then
		frame:Hide()
		Mini.Update(nil)
		return
	end

	-- The count goes to broker displays even with the reminder switched off.
	local list = Find()
	ns.SetBrokerCount(#list)
	-- No spell can be cast during a taxi flight, so the warning waits for the landing.
	local off = not ns.db.remind or (ns.db.hideResting and IsResting())
		or (ns.db.hideMounted and IsMounted()) or UnitOnTaxi("player")
	if mini then
		frame:Hide()
		Mini.Update(not off and list or nil)
		return
	end
	Mini.Update(nil)
	if #list == 0 or off then
		frame:Hide()
		return
	end

	if ns.db.iconsOnly then
		ShowIcons(list)
	else
		local r = list[1]
		local name, who = ns.LackingName(r)
		ShowText(name .. who, r.left, TextureOf(r.e))
	end
	frame:Show()
end

C_Timer.NewTicker(INTERVAL, function() ns.UpdateWarning() end)
