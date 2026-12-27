local ADDON, ns = ...
-- NgcFarm_Buff: mini mode. Small icons, one per lacking thing, in place of the warning.
--
-- No detection of its own: Warning.lua hands over the list it would show (Planner.Lacking, with
-- the same rules for combat, rest areas, mounts and taxis), or nil when nothing is to be shown.
-- Red border = missing, amber border with the time left = running out. The sweep on an icon is its
-- cooldown or the global cooldown (Cooldown.lua).
--
-- Plain frames, nothing secure: a click never casts or uses anything. Clicks go through to the
-- world unless Alt is held, the options window is open or Blizzard's Edit Mode is on, or the icon
-- is a buff food, poison or weapon item: a click (no Alt, no drag) there opens the item picker
-- (ns.Picker, Warning.lua, 1.10.0). The mouse is still seen for the tooltips.
-- Alt + drag moves the icons, Alt + drag on the corner grip resizes them; "Lock the reminder in
-- place" locks both.
--
-- What it shows (1.5.0), NgcFarmBuffDB.mini.show:
--   "all"   one icon per lacking thing, in the key's order (default);
--   "next"  one icon: what the key casts or applies next (Planner.NextPlanned). When the key has
--           nothing it can do now (member out of range, spell on cooldown, a watched aura), the
--           first lacking thing instead, as the text reminder shows it, so nothing missing goes
--           unseen.
--
-- Saved for the whole account in NgcFarmBuffDB.mini = { on, size, pos, show }, so another character or
-- a /reload starts where the last one left off. pos = { "TOPLEFT", "BOTTOMLEFT", x, y }: the top
-- left corner from the bottom left of the screen, so the icons grow to the right and down.

local Mini = {}
ns.Mini = Mini

Mini.MIN, Mini.MAX, Mini.DEFAULT = 16, 64, 32
local GAP = 3
local PER_ROW = 8
local MISSING = { 1, 0.1, 0.1 }
local EXPIRING = { 1, 0.7, 0.1 }
local SAMPLE_HINT = "Alt + drag moves, Alt + drag on the corner resizes. Without Alt while the options are open."

function Mini.Settings()
	local acct = ns.acct
	if not acct then return nil end
	if type(acct.mini) ~= "table" then acct.mini = {} end
	local m = acct.mini
	local size = tonumber(m.size) or Mini.DEFAULT
	m.size = math.max(Mini.MIN, math.min(Mini.MAX, math.floor(size + 0.5)))
	m.on = m.on and true or false
	if m.show ~= "next" then m.show = "all" end
	return m
end

function Mini.On()
	local m = Mini.Settings()
	return m and m.on or false
end

local frame = CreateFrame("Frame", "NgcFarmBuffMini", UIParent)
frame:SetSize(Mini.DEFAULT, Mini.DEFAULT)
frame:SetPoint("TOPLEFT", UIParent, "CENTER", -60, 160)
frame:SetMovable(true)
frame:SetClampedToScreen(true)
frame:SetFrameStrata("MEDIUM")
frame:Hide()

-- Blue backdrop while it can be moved, as the warning has in Edit Mode.
local moveBg = frame:CreateTexture(nil, "BACKGROUND")
moveBg:SetPoint("TOPLEFT", -4, 4)
moveBg:SetPoint("BOTTOMRIGHT", 4, -4)
moveBg:SetColorTexture(0.1, 0.5, 1, 0.3)
moveBg:Hide()

local icons, shown = {}, {}
Mini.icons = icons   -- read by the tests
local moving, sizing = false, nil

local function Preview()
	local o = NgcFarmBuffOptions
	return o and o:IsShown() or false
end

-- Whether a drag moves or resizes now.
local function Grab()
	if ns.db and ns.db.lockWarning then return false end
	return (ns.WarningEditing and ns.WarningEditing()) or Preview() or IsAltKeyDown()
end
Mini.Grab = Grab

local function SavePosition()
	local m = Mini.Settings()
	local left, top = frame:GetLeft(), frame:GetTop()
	if not (m and left and top) then return end
	m.pos = { "TOPLEFT", "BOTTOMLEFT", left, top }
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

function Mini.Place()
	local m = Mini.Settings()
	if not m then return end
	local p = m.pos
	frame:ClearAllPoints()
	if type(p) == "table" and tonumber(p[3]) and tonumber(p[4]) then
		frame:SetPoint(p[1] or "TOPLEFT", UIParent, p[2] or "BOTTOMLEFT", p[3], p[4])
	else
		frame:SetPoint("TOPLEFT", UIParent, "CENTER", -60, 160)
	end
end

function Mini.ResetPosition()
	local m = Mini.Settings()
	if not m then return end
	m.pos = nil
	Mini.Place()
end

-------------------------------------------------------------------------------
--  Icons
-------------------------------------------------------------------------------

local function ShowTooltip(self)
	local r = self.entry
	if not r then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	local name, who = ns.LackingName(r)
	if self.sample and name == "?" then name = "NgcFarm_Buff" end
	GameTooltip:SetText(name, 1, 1, 1)
	if self.sample then
		GameTooltip:AddLine("Sample", 0.6, 0.6, 0.6)
		GameTooltip:AddLine(SAMPLE_HINT, 0.6, 0.6, 0.6, true)
	else
		if who ~= "" then GameTooltip:AddLine((who:gsub("^ ", "")), 0.8, 0.8, 0.8) end
		if r.e.food then GameTooltip:AddLine(C_Item.GetItemNameByID(r.e.food) or "?", 0.8, 0.8, 0.8) end
		if r.short then
			GameTooltip:AddLine("Not in bags", MISSING[1], MISSING[2], MISSING[3])
		elseif r.left then
			GameTooltip:AddLine(ns.FormatLeft(r.left) .. " left", EXPIRING[1], EXPIRING[2], EXPIRING[3])
		else
			GameTooltip:AddLine("Missing", MISSING[1], MISSING[2], MISSING[3])
		end
		local hint = ns.Picker.Hint(r)
		if hint then GameTooltip:AddLine(hint, 0.6, 0.6, 0.6) end
	end
	GameTooltip:Show()
end

local function Mouse(b)
	-- Clicks pass through unless a drag can start or the icon has an item picker; the pointer
	-- still brings up the tooltip.
	b:EnableMouse(true)
	if b.SetMouseClickEnabled then b:SetMouseClickEnabled((Grab() or b.pick) and true or false) end
	if b.SetMouseMotionEnabled then b:SetMouseMotionEnabled(true) end
end

local function IconAt(i)
	local b = icons[i]
	if b then return b end
	b = CreateFrame("Frame", nil, frame)
	b.border = b:CreateTexture(nil, "BACKGROUND")
	b.border:SetAllPoints()
	b.tex = b:CreateTexture(nil, "ARTWORK")
	b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.cd = ns.Cooldown.Create(b, b.tex)
	-- The time left stays readable above the sweep.
	local top = CreateFrame("Frame", nil, b)
	top:SetAllPoints()
	top:SetFrameLevel(b.cd:GetFrameLevel() + 1)
	b.timer = top:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	b.timer:SetPoint("BOTTOM", b, "BOTTOM", 0, 2)
	b:RegisterForDrag("LeftButton")
	b:SetScript("OnMouseDown", function(self) self.dragged = false end)
	-- A click without Alt and without a drag chooses the item; never uses it.
	b:SetScript("OnMouseUp", function(self, button)
		if button ~= "LeftButton" or self.dragged or moving or IsAltKeyDown() then return end
		if self.pick and self.entry then ns.Picker.Open(self, self.entry) end
	end)
	b:SetScript("OnDragStart", function(self)
		if not Grab() then return end
		self.dragged = true
		moving = true
		frame:StartMoving()
	end)
	b:SetScript("OnDragStop", function()
		if not moving then return end
		frame:StopMovingOrSizing()
		moving = false
		SavePosition()
		Mini.RefreshMouse()
	end)
	b:SetScript("OnEnter", ShowTooltip)
	b:SetScript("OnLeave", GameTooltip_Hide)
	Mouse(b)
	icons[i] = b
	return b
end

-- Places the icons of the current list at the given size and fits the frame around them.
local function Layout(size)
	local n = #shown
	local border = math.max(2, math.floor(size / 14))
	for i = 1, math.max(n, #icons) do
		local b = (i <= n) and IconAt(i) or icons[i]
		if i <= n then
			local r = shown[i]
			local col, row = (i - 1) % PER_ROW, math.floor((i - 1) / PER_ROW)
			b:SetSize(size, size)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", frame, "TOPLEFT", col * (size + GAP), -row * (size + GAP))
			b.tex:ClearAllPoints()
			b.tex:SetPoint("TOPLEFT", border, -border)
			b.tex:SetPoint("BOTTOMRIGHT", -border, border)
			b.tex:SetTexture(ns.TextureOf(r.e))
			if b.tex.SetDesaturated then b.tex:SetDesaturated(r.short and true or false) end
			local c = r.left and EXPIRING or MISSING
			b.border:SetColorTexture(c[1], c[2], c[3], 1)
			b.timer:SetText(r.left and ns.FormatLeft(r.left) or "")
			b.entry, b.sample = r, r.sample and true or false
			ns.Cooldown.Apply(b.cd, r)
			b.pick = ns.Picker.SpecFor(r) and true or false
			Mouse(b)
			b:Show()
		else
			b.entry, b.pick = nil, false
			b:Hide()
		end
	end
	local cols = math.max(1, math.min(n, PER_ROW))
	local rows = math.max(1, math.ceil(n / PER_ROW))
	frame:SetSize(cols * size + (cols - 1) * GAP, rows * size + (rows - 1) * GAP)
	Mini.cols = cols
end

function Mini.RefreshCooldowns()
	if not frame:IsShown() then return end
	for i, r in ipairs(shown) do
		if icons[i] then ns.Cooldown.Apply(icons[i].cd, r) end
	end
end

-------------------------------------------------------------------------------
--  Resize grip
-------------------------------------------------------------------------------

local grip = CreateFrame("Button", nil, frame)
grip:SetSize(14, 14)
grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 8, -8)
grip:SetFrameLevel(frame:GetFrameLevel() + 10)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
grip:Hide()
Mini.grip = grip

local function CursorX()
	local x = GetCursorPosition()
	return x / UIParent:GetEffectiveScale()
end

-- Size from the cursor: the whole row follows the pointer, each icon by its share.
function Mini.SizeFromDrag(startSize, dx, cols)
	local size = startSize + dx / math.max(1, cols or 1)
	return math.max(Mini.MIN, math.min(Mini.MAX, math.floor(size + 0.5)))
end

local function StopSizing()
	if not sizing then return end
	grip:SetScript("OnUpdate", nil)
	local m = Mini.Settings()
	if m then m.size = sizing.size end
	sizing = nil
	Mini.RefreshMouse()
	ns.RefreshOptions()
end

grip:SetScript("OnMouseDown", function(self, button)
	if button ~= "LeftButton" or not Grab() then return end
	local m = Mini.Settings()
	if not m then return end
	sizing = { x = CursorX(), start = m.size, size = m.size, cols = Mini.cols or 1 }
	self:SetScript("OnUpdate", function()
		if not sizing then return end
		local size = Mini.SizeFromDrag(sizing.start, CursorX() - sizing.x, sizing.cols)
		if size ~= sizing.size then
			sizing.size = size
			Layout(size)
		end
	end)
end)
grip:SetScript("OnMouseUp", StopSizing)
grip:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText("Mini icons: size")
	GameTooltip:AddLine("Drag to resize.", 1, 1, 1)
	GameTooltip:Show()
end)
grip:SetScript("OnLeave", GameTooltip_Hide)

-- Combat or a hide in the middle of a drag: the drop is taken here.
frame:SetScript("OnHide", function(self)
	if moving then
		self:StopMovingOrSizing()
		moving = false
		SavePosition()
	end
	StopSizing()
end)

local function RefreshMouse()
	local grab = Grab() and frame:IsShown()
	for _, b in ipairs(icons) do Mouse(b) end
	grip:SetShown(grab and true or false)
	moveBg:SetShown(grab and true or false)
end
Mini.RefreshMouse = RefreshMouse

local ev = CreateFrame("Frame")
ev:RegisterEvent("MODIFIER_STATE_CHANGED")
ev:SetScript("OnEvent", function()
	if not moving and not sizing then RefreshMouse() end
end)

-------------------------------------------------------------------------------
--  Update (called by ns.UpdateWarning)
-------------------------------------------------------------------------------

-- The key's next action as an entry of the list (its time left, when the list has it).
local function NextEntry(list)
	local a = ns.Planner.NextPlanned()
	if not a then return list[1] end
	local r
	if a.kind == "buff" or a.imbue then
		r = { e = { spell = a.spell }, unit = a.unit or "player", slot = a.imbue and a.slot or nil }
		for _, x in ipairs(list) do
			if x.e == a.entry and (x.slot == r.slot) and (a.imbue or x.unit == a.unit) then r.left = x.left break end
		end
	elseif a.kind == "food" then
		r = { e = { food = a.item }, unit = "player", category = "food" }
		for _, x in ipairs(list) do if x.e.food then r.left = x.left break end end
	else
		r = { e = { item = a.item }, slot = a.slot, category = a.category }
		for _, x in ipairs(list) do
			if x.e.item == a.item and x.slot == a.slot then r.left = x.left break end
		end
	end
	return r
end
Mini.NextEntry = NextEntry

local function Sample()
	local list = {}
	local n = (Mini.Settings().show == "next") and 1 or 3
	for i = 1, math.max(1, math.min(n, #(ns.active or {}))) do
		list[i] = { e = (ns.active and ns.active[i]) or {}, unit = "player", sample = true }
	end
	return list
end

-- list: what the warning would show now, or nil when nothing is to be shown. With mini mode on,
-- the options window open or Edit Mode on, samples stand in for an empty list so the icons can
-- be placed.
function Mini.Update(list)
	if not Mini.On() then
		frame:Hide()
		return
	end
	if sizing then return end   -- the grip is being dragged: keep the icons under the pointer
	local placing = Preview() or (ns.WarningEditing and ns.WarningEditing())
	if not list or #list == 0 then
		list = placing and Sample() or nil
	elseif Mini.Settings().show == "next" then
		list = { NextEntry(list) }
	end
	if not list then
		wipe(shown)
		frame:Hide()
		RefreshMouse()
		return
	end
	wipe(shown)
	for i, r in ipairs(list) do shown[i] = r end
	Layout(Mini.Settings().size)
	frame:Show()
	RefreshMouse()
end

function Mini.SetOn(on)
	local m = Mini.Settings()
	if not m then return end
	m.on = on and true or false
	Mini.Place()
	ns.UpdateWarning()
	ns.RefreshOptions()
end

-- 1.6.0 removed the reminder's "Show icons only, one per missing buff" (a row of icons in the
-- reminder's place): mini mode with "All missing buffs" does the same. A character that still has
-- it on gets mini mode with all missing buffs instead, once; the old setting is dropped either way.
function Mini.FromIconsOnly()
	local db = ns.db
	if not db or db.iconsOnly == nil then return end
	local was = db.iconsOnly == true
	db.iconsOnly = nil
	local m = Mini.Settings()
	if was and m and not m.on then
		m.on, m.show = true, "all"
		ns.Print("\"Show icons only\" is now Mini mode (all missing buffs): Options > Reminder.")
	end
end

function Mini.SetShow(show)
	local m = Mini.Settings()
	if not m then return end
	m.show = (show == "next") and "next" or "all"
	ns.RefreshOptions()   -- first: the options show the choice even if the update below fails
	ns.UpdateWarning()
end

function Mini.SetSize(size)
	local m = Mini.Settings()
	if not m then return end
	m.size = size
	m = Mini.Settings()   -- clamps
	if frame:IsShown() and not sizing then Layout(m.size) end
end

-- Edit Mode on or off changes whether a drag is taken.
if EventRegistry then
	EventRegistry:RegisterCallback("EditMode.Enter", function() C_Timer.After(0, RefreshMouse) end, Mini)
	EventRegistry:RegisterCallback("EditMode.Exit", function() C_Timer.After(0, RefreshMouse) end, Mini)
end
