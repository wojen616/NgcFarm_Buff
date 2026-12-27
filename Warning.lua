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

-- (1.6.0: the icons-only row is gone; one icon per lacking buff is mini mode, Mini.lua.)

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
		if ns.RefreshWarningIcon then ns.RefreshWarningIcon() end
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

-------------------------------------------------------------------------------
--  Item picker (1.10.0): a click on a reminder icon chooses its item
-------------------------------------------------------------------------------
-- Only where the reminder shows a configurable item: buff food (setting "food") and, per hand,
-- the poison (mainPoison / offPoison) or the weapon item (mainItem / offItem: stones, weightstones,
-- oils, lures). Spells, weapon imbues and watched auras have nothing to choose; recovery food is
-- never in the reminder (picked automatically, best in the bags, no saved item).
-- The menu lists only what is in the bags now and fits the clicked kind, from the same lists as
-- Options > Items (ns.BuffFoods: the item tooltip says Well Fed; Weapons: Data.lua's item ids;
-- stones only when they fit the weapon in that hand). A choice is saved with ns.SetItem in the
-- same per-character setting, so it survives /reload, and the reminder updates at once.
-- Plain frames and a plain menu: choosing never uses an item.

local Pk = {}
ns.Picker = Pk

function Pk.Label(id)
	local count = C_Item.GetItemCount(id)
	return format("|T%s:16|t %s  (%d)%s", C_Item.GetItemIconByID(id) or "", C_Item.GetItemNameByID(id) or id, count,
		count == 0 and "  |cffff6040none|r" or "")
end

-- What a reminder entry lets you choose: { field, title, list(), empty }, or nil.
function Pk.SpecFor(r)
	if type(r) ~= "table" or r.sample or type(r.e) ~= "table" then return nil end
	local W = ns.Weapons
	if r.e.food then
		return { field = "food", title = "Buff food", list = ns.BuffFoods, empty = "No buff food in your bags" }
	end
	local item, hand = r.e.item, r.slot
	if not (item and (hand == W.MAIN or hand == W.OFF)) then return nil end
	local kind = W.KindOf(item)
	if kind == "poison" then
		return { field = W.POISON_FIELD[hand], title = W.HAND_NAME[hand] .. " poison", hand = hand,
			list = function() return W.ItemsInBags(hand, true) end, empty = "No poisons in your bags" }
	elseif kind then
		return { field = W.ITEM_FIELD[hand], title = W.HAND_NAME[hand] .. " item (stone, oil)", hand = hand,
			list = function() return W.FittingItems(hand) end, empty = "No stones or oils for this weapon in your bags" }
	end
end

function Pk.Choose(field, id)
	ns.SetItem(field, id)   -- saves, refreshes the options and the reminder at once
end

-- Builds the menu into root (MenuUtil's description); the tests call it directly.
function Pk.Build(root, spec)
	local function Is(id) return (ns.db[spec.field] or 0) == id end
	local function Set(id) Pk.Choose(spec.field, id) end
	root:CreateTitle(spec.title)
	root:CreateRadio(NONE or "None", Is, Set, 0)
	local ids = spec.list()
	for _, id in ipairs(ids) do root:CreateRadio(Pk.Label(id), Is, Set, id) end
	local cur = ns.db[spec.field]
	if cur and C_Item.GetItemCount(cur) == 0 then
		root:CreateTitle("|cffff6040Chosen, not in bags:|r " .. (C_Item.GetItemNameByID(cur) or cur))
	end
	if #ids == 0 then root:CreateTitle(spec.empty) end
end

-- Opens the menu for a reminder entry. Returns whether there was one.
function Pk.Open(owner, r)
	local spec = Pk.SpecFor(r)
	if not spec or not (MenuUtil and MenuUtil.CreateContextMenu) then return false end
	GameTooltip_Hide()
	Pk.last = spec
	MenuUtil.CreateContextMenu(owner, function(_, root) Pk.Build(root, spec) end)
	return true
end

-- The tooltip line under an icon that has a menu.
function Pk.Hint(r)
	local spec = Pk.SpecFor(r)
	return spec and ("Click: choose " .. spec.title:lower()) or nil
end

-- One icon and a line of text for the next buff in cast order. short: the chosen item is not in
-- the bags (grey icon).
local function ShowText(label, left, texture, short)
	icon:SetTexture(texture)
	if icon.SetDesaturated then icon:SetDesaturated(short and true or false) end
	if short then
		text:SetText(label .. " - not in bags")
		text:SetTextColor(1, 0.35, 0.35)
	elseif left then
		text:SetText(string.format("%s - %s left", label, FormatLeft(left)))
		text:SetTextColor(1, 0.75, 0.2)
	else
		text:SetText(label .. " - missing")
		text:SetTextColor(1, 0.35, 0.35)
	end
	text:Show()
	frame:SetWidth(ICON_SIZE + ICON_GAP + text:GetStringWidth())
end

local function ShowSample()
	local e = ns.active[1] or {}
	ShowText(e.spell and C_Spell.GetSpellName(e.spell) or "NgcFarm_Buff", nil, TextureOf(e))
	frame:Show()
end

-- The icon of the text line opens the picker for the entry it shows. Its own plain frame over
-- the icon: it takes the mouse only when that entry has a menu and no drag can start (with Alt or
-- in Edit Mode the warning itself takes the drag).
local iconHit = CreateFrame("Frame", nil, frame)
iconHit:SetAllPoints(icon)
iconHit:EnableMouse(false)
ns.warningIcon = iconHit   -- read by the tests
local function RefreshIconMouse()
	iconHit:EnableMouse((iconHit.entry and Pk.SpecFor(iconHit.entry) and not Grab()) and true or false)
end
iconHit:SetScript("OnMouseUp", function(self, button)
	if button == "LeftButton" and self.entry and not Grab() then Pk.Open(self, self.entry) end
end)
iconHit:SetScript("OnEnter", function(self)
	local hint = Pk.Hint(self.entry)
	if not hint then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	local name = ns.LackingName(self.entry)
	GameTooltip:SetText(name, 1, 1, 1)
	local item = self.entry.e.food or self.entry.e.item
	if self.entry.e.food then GameTooltip:AddLine(C_Item.GetItemNameByID(item) or "?", 0.8, 0.8, 0.8) end
	if self.entry.short then GameTooltip:AddLine("Not in bags", 1, 0.1, 0.1) end
	GameTooltip:AddLine(hint, 0.6, 0.6, 0.6)
	GameTooltip:Show()
end)
iconHit:SetScript("OnLeave", GameTooltip_Hide)
local iconCd = ns.Cooldown.Create(frame, icon)
ns.warningCooldown = iconCd   -- read by the tests
function ns.RefreshWarningCooldown()
	ns.Cooldown.Apply(iconCd, iconHit.entry)
end
local function SetIconEntry(r)
	iconHit.entry = r
	ns.RefreshWarningCooldown()
	RefreshIconMouse()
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
	SetIconEntry(nil)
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

	local r = list[1]
	local name, who = ns.LackingName(r)
	if r.short and r.e.food then who = " (" .. (C_Item.GetItemNameByID(r.e.food) or "?") .. ")" end
	ShowText(name .. who, r.left, TextureOf(r.e), r.short)
	SetIconEntry(r)
	frame:Show()
end

ns.RefreshWarningIcon = function() RefreshIconMouse() end

C_Timer.NewTicker(INTERVAL, function() ns.UpdateWarning() end)
