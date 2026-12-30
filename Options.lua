local ADDON, ns = ...
-- NgcFarm_Buff: the settings window. Built from ForeverBuff 0.17.0 by FeuerRabe (Options.lua, MIT
-- License: see LICENSE) - Buffs, Reminder and General keep its layout - and the /fbngc panel of
-- ForeverBuff_ngcified 1.5.1, which becomes the Items and Priority tabs.
--
-- No secure frame in here, so it opens, closes and takes changes in combat too. Changes only touch
-- ns.db and ns.active, and the button reads both fresh on every press.

local W, H = 500, 600
local ROW_H = 26
local ICON_SIZE = 20
local CHECK_SKIN = { borderInset = 4 }

local SOURCE = { seed = "built-in", file = "Custom.lua", user = "added" }
local TARGET_ORDER = { "any", "mana", "self", "mainhand", "offhand", "bothhands" }
local TARGET_LABEL = {
	any = "group", mana = "mana users", self = "self",
	mainhand = "main hand", offhand = "off hand", bothhands = "both hands",
}

local f = CreateFrame("Frame", "NgcFarmBuffOptions", UIParent, "BackdropTemplate")
f:SetSize(W, H)
f:SetPoint("CENTER")
f:SetFrameStrata("DIALOG")
f:SetBackdrop({
	bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
	edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
	tile = true, tileSize = 32, edgeSize = 16,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
f:SetMovable(true)
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", function(self) self:StartMoving() end)
f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
f:Hide()
tinsert(UISpecialFrames, f:GetName())   -- Escape closes it; it has no secure children

local logo = f:CreateTexture(nil, "ARTWORK")
logo:SetSize(32, 32)
logo:SetPoint("TOPLEFT", 12, -8)
logo:SetTexture(ns.LOGO)

local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
title:SetText("NgcFarm_Buff")

local modeText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
modeText:SetPoint("LEFT", title, "RIGHT", 12, 0)
modeText:SetPoint("RIGHT", -36, 0)
modeText:SetJustifyH("LEFT")

local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -2, -2)

local function Label(parent, text, template)
	local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
	fs:SetText(text)
	return fs
end

-- A line is text (white) or { text, grey }; { text, grey, more = true } is a detail, shown while
-- Shift is held (1.3: otherwise one grey "Hold Shift for details" line). Shift redraws the open tooltip.
local SHIFT_HINT = "Hold Shift for details"
local lastTip
local function Tip(region, titleText, lines)
	local function show(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(titleText)
		local shift, hasDetails = IsShiftKeyDown and IsShiftKeyDown() or false, false
		for _, line in ipairs(type(lines) == "function" and lines() or lines) do
			if type(line) == "table" then
				if line.more then hasDetails = true end
				if shift or not line.more then
					local c = line[2] or 1
					GameTooltip:AddLine(line[1], c, c, c, true)
				end
			else
				GameTooltip:AddLine(line, 1, 1, 1, true)
			end
		end
		if hasDetails and not shift then GameTooltip:AddLine(SHIFT_HINT, 0.6, 0.6, 0.6) end
		lastTip = hasDetails and { self, show } or nil
		GameTooltip:Show()
	end
	region:SetScript("OnEnter", show)
	region:SetScript("OnLeave", GameTooltip_Hide)
end
do
	local f = CreateFrame("Frame")
	pcall(f.RegisterEvent, f, "MODIFIER_STATE_CHANGED")
	f:SetScript("OnEvent", function(_, _, key)
		if type(key) == "string" and not key:find("SHIFT") then return end
		if lastTip and GameTooltip:IsOwned(lastTip[1]) then lastTip[2](lastTip[1]) end
	end)
end

-- A checkbox with its own label; the label belongs to it for the mouse.
local checks = {}
local function Check(parent, text, onClick, tip)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	cb.label = Label(cb, text)
	cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
	cb:SetHitRectInsets(0, -(math.max(cb.label:GetStringWidth(), 200) + 4), 0, 0)
	cb:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
	if tip then Tip(cb, text, tip) end
	checks[#checks + 1] = cb
	return cb
end

local buttons = {}
local function Button(parent, text, w, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(w, 22)
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	buttons[#buttons + 1] = b
	return b
end

-------------------------------------------------------------------------------
--  Tabs
-------------------------------------------------------------------------------

local TABS = { "Buffs", "Reminder", "General", "Items", "Priority" }
local pages, tabs = {}, {}

local function ShowTab(n)
	for i, page in ipairs(pages) do
		page:SetShown(i == n)
		if i == n then tabs[i]:LockHighlight() else tabs[i]:UnlockHighlight() end
	end
end
ns.ShowOptionsTab = ShowTab

for i, name in ipairs(TABS) do
	local page = CreateFrame("Frame", nil, f)
	page:SetPoint("TOPLEFT", 0, -74)
	page:SetPoint("BOTTOMRIGHT")
	pages[i] = page
	local tab = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	tab:SetSize(76, 24)
	tab:SetText(name)
	tab:SetPoint("TOPLEFT", 16 + (i - 1) * 78, -44)
	tab:SetScript("OnClick", function() ShowTab(i) end)
	tabs[i] = tab
end
local buffsPage, reminderPage, generalPage, itemsPage, priorityPage = unpack(pages)
ShowTab(1)

-------------------------------------------------------------------------------
--  General
-------------------------------------------------------------------------------

local enabled = Check(generalPage, "Enable buffing", function(on) ns.SetEnabled(on) end)
enabled:SetPoint("TOPLEFT", 20, -4)

local buffTarget = Check(generalPage, "Also buff my target (players outside the group)", function(on)
	ns.db.buffTarget = on
	ns.UpdateWarning()
end)
buffTarget:SetPoint("TOPLEFT", enabled, "BOTTOMLEFT", 0, -2)

local thank = Check(generalPage, "Thank players outside the group who buff me", function(on) ns.db.thank = on end)
thank:SetPoint("TOPLEFT", buffTarget, "BOTTOMLEFT", 0, -2)

local threshLabel = Label(generalPage, "Renew buffs below")
threshLabel:SetPoint("TOPLEFT", thank, "BOTTOMLEFT", 4, -12)

local function NumberBox(parent, anchor, maxLetters, get, set)
	local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	box:SetSize(44, 20)
	box:SetPoint("LEFT", anchor, "RIGHT", 12, 0)
	box:SetAutoFocus(false)
	box:SetNumeric(true)
	box:SetMaxLetters(maxLetters)
	box:SetJustifyH("CENTER")
	box:SetScript("OnEditFocusLost", function(self)
		local n = tonumber(self:GetText())
		if n and n ~= get() then set(n) end
		self:SetText(tostring(get()))
	end)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEscapePressed", function(self) self:SetText(tostring(get())); self:ClearFocus() end)
	return box
end

local thresh = NumberBox(generalPage, threshLabel, 4, function() return ns.db.minLeft end, ns.SetThreshold)
Label(generalPage, "seconds   (0 = only missing buffs)", "GameFontDisable"):SetPoint("LEFT", thresh, "RIGHT", 6, 0)
Tip(thresh, "Renew below", { "Buffs, Well Fed and weapon items below this are renewed by the key." })

local groupLabel = Label(generalPage, "Group buffs from")
groupLabel:SetPoint("TOPLEFT", threshLabel, "BOTTOMLEFT", 0, -16)
local groupFrom = NumberBox(generalPage, groupLabel, 2, function() return ns.db.groupFrom end,
	function(n) ns.db.groupFrom = n end)
Label(generalPage, "players   (0 = off)", "GameFontDisable"):SetPoint("LEFT", groupFrom, "RIGHT", 6, 0)
Tip(groupFrom, "Group buffs", {
	"From this many members missing a buff, the key casts the group version (Gift of the Wild, Arcane Brilliance, Prayer).",
	{ "Only if you know it and have the reagent.", 0.7 },
})

local STEALTH_TIP = {
	"Buffs, poisons and items: press once for Stealth, again to apply.",
	"Food: start eating, then press again for Stealth.",
	{ "Use the NgcFarm Buff key out of combat.", 0.7 },
	{ "A buff meal is protected until Well Fed is on, a recovery meal until full health or its end; then presses go on.", 0.7, more = true },
	{ "Already stealthed: never cast again. On cooldown: the press waits (chat says when). No usable Stealth: actions go ahead without it.", 0.7, more = true },
	{ "If Stealth ends a meal, it is skipped during meals until /reload. /ngcbuff diag shows what it sees.", 0.7, more = true },
}
local stealth = Check(generalPage, "Stealth before poisons, after starting to eat", function(on) ns.SetOption("stealthFirst", on) end, STEALTH_TIP)
stealth:SetPoint("TOPLEFT", groupLabel, "BOTTOMLEFT", -4, -14)
local stealthKnown = Label(generalPage, "", "GameFontDisableSmall")
stealthKnown:SetPoint("TOPLEFT", stealth, "BOTTOMLEFT", 28, -2)

-- Key bindings: the same bindings as Esc > Options > Keybindings > AddOns > NgcFarm_Buff.
local keyHeader = Label(generalPage, "Keys", "GameFontNormal")
keyHeader:SetPoint("TOPLEFT", stealthKnown, "BOTTOMLEFT", -28, -18)

-- Waits for the next key (with Shift/Ctrl/Alt) and assigns it; Escape cancels.
local capture = CreateFrame("Frame", nil, f)
capture:SetAllPoints(f)
capture:SetFrameStrata("FULLSCREEN_DIALOG")
capture:EnableKeyboard(true)
capture:EnableMouse(true)
capture:Hide()
local captureText = Label(capture, "", "GameFontNormalLarge")
captureText:SetPoint("CENTER")
local captureBg = capture:CreateTexture(nil, "BACKGROUND")
captureBg:SetAllPoints()
captureBg:SetColorTexture(0, 0, 0, 0.75)
local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, UNKNOWN = true }
capture:SetScript("OnKeyDown", function(self, key)
	if MODIFIER_KEYS[key] then return end
	self:Hide()
	if key == "ESCAPE" then return end
	local mods = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
	ns.Keys.Request(self.action, mods .. key)
end)
capture:SetScript("OnMouseDown", function(self) self:Hide() end)

local keyRows = {}
local function KeyRow(id, anchor)
	local a = ns.Keys.ACTIONS[id]
	local label = Label(generalPage, a.label, "GameFontHighlightSmall")
	label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
	local value = Label(generalPage, "", "GameFontHighlight")
	value:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 8, -6)
	value:SetWidth(120)
	value:SetJustifyH("LEFT")
	local change = Button(generalPage, "Change", 70, function()
		if InCombatLockdown() then ns.Print("Key bindings cannot change in combat.") return end
		capture.action = id
		captureText:SetText("Press a key for \"" .. a.label .. "\"\n(Escape cancels)")
		capture:Show()
	end)
	change:SetPoint("LEFT", value, "RIGHT", 6, 0)
	local clear = Button(generalPage, "Clear", 60, function() ns.Keys.Clear(id) end)
	clear:SetPoint("LEFT", change, "RIGHT", 4, 0)
	local reset
	if a.default then
		reset = Button(generalPage, ns.Keys.KeyText(a.default), 70, function() ns.Keys.Default(id) end)
		reset:SetPoint("LEFT", clear, "RIGHT", 4, 0)
		Tip(reset, "Default key", { "Puts " .. ns.Keys.KeyText(a.default) .. " back. If another action has it, asks first and names it." })
	end
	keyRows[id] = { value = value, clear = clear }
	return value
end
local keyInfo = KeyRow("food", KeyRow("next", keyHeader))

local reset = Button(generalPage, "Reset", 110, function() ns.ResetSettings() end)
reset:SetPoint("BOTTOMLEFT", 20, 18)
Tip(reset, "Reset", { "All settings of this character back to defaults. Key bindings stay as they are." })

-------------------------------------------------------------------------------
--  Reminder
-------------------------------------------------------------------------------

local remind = Check(reminderPage, "Show reminder for missing and expiring buffs", function(on)
	ns.db.remind = on
	ns.UpdateWarning()
end)
remind:SetPoint("TOPLEFT", 20, -4)
local resting = Check(reminderPage, "Hide the reminder in rest areas", function(on) ns.db.hideResting = on; ns.UpdateWarning() end)
resting:SetPoint("TOPLEFT", remind, "BOTTOMLEFT", 0, -2)
local mounted = Check(reminderPage, "Hide the reminder while mounted", function(on) ns.db.hideMounted = on; ns.UpdateWarning() end)
mounted:SetPoint("TOPLEFT", resting, "BOTTOMLEFT", 0, -2)
local lock = Check(reminderPage, "Lock the reminder in place", function(on) ns.LockWarning(on) end,
	{ "Unlocked: Alt + drag moves it, and so does Blizzard's Edit Mode." })
lock:SetPoint("TOPLEFT", mounted, "BOTTOMLEFT", 0, -2)
local reach = Check(reminderPage, "Hide missing buffs for unreachable party members", function(on) ns.SetOption("hideUnreachable", on) end, {
	"Skips members you cannot buff from here: out of range or sight, offline, another instance or phase.",
	{ "Line of sight: a member counts as out of sight for 10 s after a key cast failed with \"not in line of sight\".", 0.7, more = true },
})
reach:SetPoint("TOPLEFT", lock, "BOTTOMLEFT", 0, -2)

local sizeLabel = Label(reminderPage, "Reminder size")
sizeLabel:SetPoint("TOPLEFT", reach, "BOTTOMLEFT", 4, -14)
local size = CreateFrame("Slider", nil, reminderPage, "MinimalSliderTemplate")
size:SetWidth(160)
size:SetPoint("LEFT", sizeLabel, "RIGHT", 12, 0)
size:SetMinMaxValues(50, 200)
size:SetValueStep(10)
local sizeValue = Label(reminderPage, "")
sizeValue:SetPoint("LEFT", size, "RIGHT", 8, 0)
size:SetScript("OnValueChanged", function(_, value)
	value = math.floor(value + 0.5)
	sizeValue:SetText(value .. "%")
	if ns.db and value / 100 ~= ns.db.warnScale then ns.ScaleWarning(value / 100) end
end)

-- Mini mode (Mini.lua): saved for the whole account.
local mini = Check(reminderPage, "Mini mode: small icons with a red border", function(on) ns.Mini.SetOn(on) end, {
	"One small icon per missing buff, in place of the reminder above. Same buffs, same rules.",
	"Move: Alt + drag. Resize: Alt + drag the corner, or the slider.",
	{ "While this window is open they show (samples if nothing is missing) and move without Alt. Clicks on them never cast anything.", 0.7, more = true },
	{ "On/off, place and size are saved for the whole account.", 0.7, more = true },
})
mini:SetPoint("TOPLEFT", reach, "BOTTOMLEFT", 0, -48)
-- What the mini icons show: one of two, as radio buttons (1.9.0). A click always selects its
-- option - clicking the selected one keeps it - and both buttons are set at once, not only on
-- the next refresh, so there is never a moment with neither selected.
local RADIO = "Interface\\Buttons\\UI-RadioButton"
local miniShow = {}
local function SelectShow(value)
	for v, rb in pairs(miniShow) do rb:SetChecked(v == value) end
end
local function Radio(text, value, tip)
	local rb = Check(reminderPage, text, function()
		SelectShow(value)
		ns.Mini.SetShow(value)
	end, tip)
	rb:SetSize(16, 16)
	rb:SetNormalTexture(RADIO)
	rb:GetNormalTexture():SetTexCoord(0, 0.25, 0, 1)
	rb:SetPushedTexture(RADIO)
	rb:GetPushedTexture():SetTexCoord(0, 0.25, 0, 1)
	rb:SetCheckedTexture(RADIO)
	rb:GetCheckedTexture():SetTexCoord(0.25, 0.5, 0, 1)
	rb:SetHighlightTexture(RADIO, "ADD")
	rb:GetHighlightTexture():SetTexCoord(0.5, 0.75, 0, 1)
	rb.label:ClearAllPoints()
	rb.label:SetPoint("LEFT", rb, "RIGHT", 8, 0)
	miniShow[value] = rb
	return rb
end
local miniAll = Radio("All missing buffs", "all",
	{ "One icon for each missing or expiring buff, in the order the key takes them." })
miniAll:SetPoint("TOPLEFT", mini, "BOTTOMLEFT", 24, -6)
local miniNext = Radio("Single buff (next to cast)", "next", {
	"Only the buff the key casts or applies next.",
	{ "If the key can do nothing now (out of range, cooldown, a watched aura), the first missing buff instead.", 0.7, more = true },
})
miniNext:SetPoint("TOPLEFT", miniAll, "BOTTOMLEFT", 0, -8)
local miniSizeLabel = Label(reminderPage, "Mini icon size")
miniSizeLabel:SetPoint("TOPLEFT", miniNext, "BOTTOMLEFT", -20, -16)
local miniSize = CreateFrame("Slider", nil, reminderPage, "MinimalSliderTemplate")
miniSize:SetWidth(160)
miniSize:SetPoint("LEFT", miniSizeLabel, "RIGHT", 12, 0)
miniSize:SetMinMaxValues(ns.Mini.MIN, ns.Mini.MAX)
miniSize:SetValueStep(2)
local miniSizeValue = Label(reminderPage, "")
miniSizeValue:SetPoint("LEFT", miniSize, "RIGHT", 8, 0)
miniSize:SetScript("OnValueChanged", function(_, value)
	value = math.floor(value + 0.5)
	miniSizeValue:SetText(value .. " px")
	local m = ns.Mini.Settings()
	if m and value ~= m.size then ns.Mini.SetSize(value) end
end)
local miniReset = Button(reminderPage, "Reset place", 100, function() ns.Mini.ResetPosition() end)
miniReset:SetPoint("TOPLEFT", miniSizeLabel, "BOTTOMLEFT", -4, -14)
Tip(miniReset, "Reset place", { "Mini icons back to their default place above the middle of the screen." })

-------------------------------------------------------------------------------
--  Items: buff food, recovery food, weapon items and poisons
-------------------------------------------------------------------------------

local ITEM_X = 150

local ItemLabel = ns.Picker.Label   -- same label as the reminder's item picker

-- A row with a menu button: none, or one item from the bags. list(): ids; keeps the current pick
-- listed even when it is not in the bags.
local itemButtons = {}
local function ItemRow(text, anchor, field, menuTitle, list, empty, tip, first)
	local label = Label(itemsPage, text)
	if first then label:SetPoint("TOPLEFT", 20, -8) else label:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14) end
	local btn = Button(itemsPage, NONE, 240, nil)
	btn:SetPoint("LEFT", label, "LEFT", ITEM_X, 0)
	local function Is(id) return (ns.db[field] or 0) == id end
	local function Set(id) ns.SetItem(field, id) end
	btn:SetScript("OnClick", function(self)
		MenuUtil.CreateContextMenu(self, function(_, root)
			root:CreateTitle(menuTitle())
			root:CreateRadio(NONE, Is, Set, 0)
			local ids, listed = list(), false
			for _, id in ipairs(ids) do
				root:CreateRadio(ItemLabel(id), Is, Set, id)
				if id == ns.db[field] then listed = true end
			end
			if ns.db[field] and not listed then root:CreateRadio(ItemLabel(ns.db[field]), Is, Set, ns.db[field]) end
			if #ids == 0 then root:CreateTitle(empty) end
		end)
	end)
	Tip(btn, text, tip)
	itemButtons[field] = btn
	return label, btn
end

local foodLabel = ItemRow("Buff food", nil, "food",
	function() return "Eat when " .. ns.WellFedName() .. " is missing" end, ns.BuffFoods, "No buff food in your bags",
	function() return {
		"Eaten when " .. ns.WellFedName() .. " is missing or running out (Priority: \"Buff food\").",
		{ "Lists the foods in your bags that give " .. ns.WellFedName() .. ".", 0.7, more = true },
	} end, true)

local RECOVERY_TIP = {
	"Eats your best recovery food when asked: the food key (default Shift+R) or the Eat now modifier with the main key.",
	{ "Out of combat, standing still. No health threshold: WoW Forever hides your health.", 0.7 },
	{ "Food: plain food that only restores health, most per second first. Never buff food, drinks, potions, bandages or food above your level. /ngcbuff food lists it.", 0.7, more = true },
	{ "While the meal runs, presses do nothing else (with Stealth on: one press casts Stealth).", 0.7, more = true },
}
local recovery = Check(itemsPage, "Recovery food (food key or Eat now modifier)", function(on) ns.SetOption("recoveryFood", on) end, RECOVERY_TIP)
recovery:SetPoint("TOPLEFT", foodLabel, "BOTTOMLEFT", -4, -14)

local modLabel = Label(itemsPage, "Eat now: hold", "GameFontHighlightSmall")
modLabel:SetPoint("TOPLEFT", recovery, "BOTTOMLEFT", 28, -8)
local modButton = Button(itemsPage, "Shift", 70, function(self)
	local R = ns.Recovery
	MenuUtil.CreateContextMenu(self, function(_, root)
		root:CreateTitle("Eat recovery food now")
		for _, m in ipairs(R.MODIFIERS) do
			root:CreateRadio(R.MODIFIER_LABEL[m], function(v) return R.Modifier() == v end, function(v) ns.SetRecoveryModifier(v) end, m)
		end
	end)
end)
modButton:SetPoint("LEFT", modLabel, "RIGHT", 6, 0)
Tip(modButton, "Eat now", RECOVERY_TIP)
Label(itemsPage, "with the main key", "GameFontHighlightSmall"):SetPoint("LEFT", modButton, "RIGHT", 6, 0)

local recoveryInfo = Label(itemsPage, "", "GameFontDisableSmall")
recoveryInfo:SetPoint("TOPLEFT", modLabel, "BOTTOMLEFT", 0, -8)
recoveryInfo:SetPoint("RIGHT", -20, 0)
recoveryInfo:SetJustifyH("LEFT")

local weaponHeader = Label(itemsPage, "Weapons", "GameFontNormal")
weaponHeader:SetPoint("TOPLEFT", recoveryInfo, "BOTTOMLEFT", -24, -16)

local Wp = ns.Weapons
local ITEM_TIP = {
	"Applied when missing or below the renew time (Priority: \"Stones and oils\").",
	{ "Stones on blades, weightstones on blunt weapons, oils on any weapon, lures on a fishing pole.", 0.7, more = true },
	{ "Stacks with a poison on the same weapon; each is checked on its own (/ngcbuff weapons).", 0.7, more = true },
}
local POISON_TIP = {
	"Applied when missing or below the renew time (Priority: \"Weapon buffs and poisons\").",
	{ "Holds next to a stone or oil on the same weapon.", 0.7, more = true },
}
local mainItemLabel = ItemRow("Main hand item", weaponHeader, "mainItem", function() return "Apply when the main hand has none" end,
	function() return Wp.ItemsInBags(Wp.MAIN, false) end, "No weapon items in your bags", ITEM_TIP)
local offItemLabel = ItemRow("Off hand item", mainItemLabel, "offItem", function() return "Apply when the off hand has none" end,
	function() return Wp.ItemsInBags(Wp.OFF, false) end, "No weapon items in your bags", ITEM_TIP)
local mainPoisonLabel, mainPoison = ItemRow("Main hand poison", offItemLabel, "mainPoison", function() return "Apply when the main hand has none" end,
	function() return Wp.ItemsInBags(Wp.MAIN, true) end, "No poisons in your bags", POISON_TIP)
local offPoisonLabel, offPoison = ItemRow("Off hand poison", mainPoisonLabel, "offPoison", function() return "Apply when the off hand has none" end,
	function() return Wp.ItemsInBags(Wp.OFF, true) end, "No poisons in your bags", POISON_TIP)

local weaponInfo = Label(itemsPage, "", "GameFontDisableSmall")
weaponInfo:SetPoint("TOPLEFT", offPoisonLabel, "BOTTOMLEFT", 0, -12)
weaponInfo:SetPoint("RIGHT", -20, 0)
weaponInfo:SetJustifyH("LEFT")

-------------------------------------------------------------------------------
--  Priority
-------------------------------------------------------------------------------

local prioHeader = Label(priorityPage, "Action priority", "GameFontNormal")
prioHeader:SetPoint("TOPLEFT", 20, -6)
local prioNow = Label(priorityPage, "", "GameFontDisableSmall")
prioNow:SetPoint("LEFT", prioHeader, "RIGHT", 10, 0)
local prioHint = Label(priorityPage, "When several are lacking, the upper one comes first. Ordinary buffs (Buffs tab, in their own "
	.. "order) come before all of them; recovery food asked for comes first of all. A lower place does not switch "
	.. "anything off.", "GameFontDisableSmall")
prioHint:SetPoint("TOPLEFT", prioHeader, "BOTTOMLEFT", 0, -4)
prioHint:SetPoint("RIGHT", -20, 0)
prioHint:SetJustifyH("LEFT")

local lists = {}
local function PriorityList(ctx, x)
	local box = CreateFrame("Frame", nil, priorityPage)
	box:SetSize(220, 14 + 24 * #ns.Priority.CATEGORIES)
	box:SetPoint("TOPLEFT", prioHint, "BOTTOMLEFT", x, -10)
	box.title = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	box.title:SetPoint("TOPLEFT", 0, 0)
	box.rows = {}
	for i = 1, #ns.Priority.CATEGORIES do
		local row = CreateFrame("Frame", nil, box)
		row:SetSize(220, 24)
		row:SetPoint("TOPLEFT", 0, -14 - (i - 1) * 24)
		row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		row.text:SetPoint("LEFT", 4, 0)
		row.down = CreateFrame("Button", nil, row, "UIPanelScrollDownButtonTemplate")
		row.down:SetPoint("RIGHT", -4, 0)
		row.down:SetScript("OnClick", function() ns.Priority.Move(ctx, i, 1); ns.UpdateWarning() end)
		row.up = CreateFrame("Button", nil, row, "UIPanelScrollUpButtonTemplate")
		row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
		row.up:SetScript("OnClick", function() ns.Priority.Move(ctx, i, -1); ns.UpdateWarning() end)
		box.rows[i] = row
	end
	lists[ctx] = box
	return box
end
local worldList = PriorityList("world", 0)
PriorityList("instance", 236)

local separate = Check(priorityPage, "Use separate priority in dungeons and raids", function(on) ns.SetOption("separatePriority", on) end, {
	"On: dungeons and raids use the right-hand order, elsewhere the left one.",
	{ "Not arenas or battlegrounds.", 0.7, more = true },
})
separate:SetPoint("TOPLEFT", worldList, "BOTTOMLEFT", -4, -4)
local skipFood = Check(priorityPage, "Skip buff food in dungeons and raids", function(on) ns.SetOption("skipFoodInstance", on) end, {
	"No buff food in dungeons and raids (key and reminder).",
	{ "Recovery food is not affected.", 0.7 },
})
skipFood:SetPoint("TOPLEFT", separate, "BOTTOMLEFT", 0, -2)

-- Authorship of the code this window was built from.
local credits = Label(generalPage, "NgcFarm_Buff contains code from ForeverBuff by FeuerRabe (MIT License) and from the "
	.. "ForeverBuff_ngcified extension. See LICENSE in the addon folder.", "GameFontDisableSmall")
credits:SetPoint("BOTTOMLEFT", 140, 18)
credits:SetPoint("RIGHT", -20, 0)
credits:SetJustifyH("LEFT")

-------------------------------------------------------------------------------
--  Buffs: the spell list (ForeverBuff)
-------------------------------------------------------------------------------

local header = Label(buffsPage, "Ticked buffs are cast from top to bottom", "GameFontNormal")
header:SetPoint("TOPLEFT", 16, -4)
local headerHint = Label(buffsPage, "The arrows move a buff up or down. \"Only on self\" ticked: that buff goes only on you; "
	.. "unticked: also on party members (group or mana users, the button next to it). "
	.. "Weapon imbues go in the Priority tab's \"Weapon buffs\" place.", "GameFontDisableSmall")
-- Wrapped to the window's width (it ran past the edge on one line); the list starts below it.
headerHint:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
headerHint:SetPoint("RIGHT", buffsPage, "RIGHT", -16, 0)
headerHint:SetJustifyH("LEFT")
headerHint:SetWordWrap(true)
header:SetPoint("RIGHT", buffsPage, "RIGHT", -16, 0)
header:SetJustifyH("LEFT")

local scroll = CreateFrame("ScrollFrame", "NgcFarmBuffOptionsScroll", buffsPage, "ScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", headerHint, "BOTTOMLEFT", 0, -8)
scroll:SetPoint("BOTTOMRIGHT", buffsPage, "BOTTOMRIGHT", -30, 20)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(W - 60, 1)
scroll:SetScrollChild(content)

local function BuildRows()
	local out, seen = {}, {}
	for _, e in ipairs(ns.active) do
		out[#out + 1] = { id = e.spell, name = e.auraName, rank = e.rank, entry = e }
		seen[e.auraName] = true
	end
	local rest = {}
	local _, families = ns.SpellFamilies()
	for _, fam in ipairs(families) do
		if not seen[fam.name] then rest[#rest + 1] = { id = fam.best, name = fam.name, rank = fam.subName } end
	end
	table.sort(rest, function(a, b) return a.name < b.name end)
	for _, r in ipairs(rest) do out[#out + 1] = r end
	return out
end

local function RemoveSpell(list, name)
	for i = #list, 1, -1 do
		if C_Spell.GetSpellName(list[i]) == name then table.remove(list, i) end
	end
end

local function Toggle(data, on)
	local e = data.entry
	if not e then
		table.insert(ns.db.custom, data.id)
	elseif e.source == "user" and not on then
		RemoveSpell(ns.db.custom, e.auraName)
	else
		ns.db.disabled[e.key] = (not on) or nil
	end
	ns.Rebuild()
end

-- A buff that can go on party members cycles group <-> mana users; "only yourself" is its party
-- tick. Others cycle through every target, as before.
local PARTY_ORDER = { "any", "mana" }
local function NextTarget(e)
	local order = e.partyCapable and PARTY_ORDER or TARGET_ORDER
	local current = e.partyCapable and e.groupTarget or e.target
	local nextTarget = order[1]
	for i, t in ipairs(order) do
		if t == current then nextTarget = order[i % #order + 1] break end
	end
	return nextTarget
end

local function CycleTarget(e)
	ns.db.target[e.key] = NextTarget(e)
	ns.Rebuild()
end

-- "Only on self" (1.8.0) is the inverse of the 1.7.0 "party" tick; both are db.partyOff[key].
function ns.SetOnlySelf(e, on) ns.SetParty(e, not on) end

function ns.SetParty(e, on)
	ns.db.partyOff[e.key] = (not on) or nil
	if on and ns.db.target[e.key] == "self" then ns.db.target[e.key] = nil end
	ns.Rebuild()
end

local function Move(e, step)
	local order, at = {}, nil
	for i, a in ipairs(ns.active) do
		order[i] = a.key
		if a == e then at = i end
	end
	local to = at and at + step
	if not to or to < 1 or to > #order then return end
	order[at], order[to] = order[to], order[at]
	ns.db.order = order
	ns.Rebuild()
end

local rows = {}
local skin

local function GetRow(i)
	if rows[i] then return rows[i] end
	local row = CreateFrame("Frame", nil, content)
	row:SetSize(content:GetWidth(), ROW_H)
	row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
	row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
	row.check:SetSize(24, 24)
	row.check:SetPoint("LEFT")
	row.check:SetScript("OnClick", function(self) Toggle(row.data, self:GetChecked() and true or false) end)
	if skin then skin.Checkbox(row.check, CHECK_SKIN) end
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ICON_SIZE, ICON_SIZE)
	row.icon:SetPoint("LEFT", row.check, "RIGHT", 4, 0)
	row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	row.down = CreateFrame("Button", nil, row, "UIPanelScrollDownButtonTemplate")
	row.down:SetPoint("RIGHT", -4, 0)
	row.down:SetScript("OnClick", function() Move(row.data.entry, 1) end)
	row.up = CreateFrame("Button", nil, row, "UIPanelScrollUpButtonTemplate")
	row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
	row.up:SetScript("OnClick", function() Move(row.data.entry, -1) end)
	row.target = CreateFrame("Button", nil, row)
	row.target:SetHeight(ROW_H)
	row.target:SetPoint("RIGHT", row.up, "LEFT", -6, 0)
	-- "Only on self" tick, only on buffs that can go on party members (1.8.0; was "party").
	row.partyLabel = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.partyLabel:SetText("Only on self")
	row.partyLabel:SetPoint("RIGHT", row.target, "LEFT", -10, 0)
	row.party = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
	row.party:SetSize(20, 20)
	row.party:SetPoint("RIGHT", row.partyLabel, "LEFT", -1, 0)
	row.party:SetHitRectInsets(0, -72, 0, 0)
	row.party:SetScript("OnClick", function(self)
		if row.data and row.data.entry then ns.SetOnlySelf(row.data.entry, self:GetChecked() and true or false) end
	end)
	Tip(row.party, "Only on self", {
		"Ticked: only on you. Unticked: also on party members.",
		{ "Group versions (Gift, Prayer, Arcane Brilliance) only while unticked.", 0.7, more = true },
	})
	if skin then skin.Checkbox(row.party, CHECK_SKIN) end
	row.target:SetNormalFontObject("GameFontNormalSmall")
	row.target:SetHighlightFontObject("GameFontHighlightSmall")
	row.target:SetScript("OnClick", function() if row.data and row.data.entry then CycleTarget(row.data.entry) end end)
	row.target:SetScript("OnEnter", function(self)
		local e = row.data and row.data.entry
		if not e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local onlySelf = e.partyCapable and not e.party
		GameTooltip:SetText("Target: " .. (onlySelf and "self" or TARGET_LABEL[e.target] or e.target))
		if onlySelf then
			GameTooltip:AddLine('Uncheck "Only on self" to change targets.', 1, 1, 1, true)
		else
			GameTooltip:AddLine("Click to switch to " .. TARGET_LABEL[NextTarget(e)] .. ".", 1, 1, 1, true)
			if e.partyCapable then GameTooltip:AddLine('For yourself only, check "Only on self".', .7, .7, .7, true) end
		end
		GameTooltip:AddLine("Source: " .. SOURCE[e.source], .7, .7, .7, true)
		GameTooltip:Show()
	end)
	row.target:SetScript("OnLeave", GameTooltip_Hide)
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
	row.name:SetPoint("RIGHT", row.party, "LEFT", -6, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	rows[i] = row
	return row
end

local function RefreshRows()
	local data = BuildRows()
	for i, d in ipairs(data) do
		local row = GetRow(i)
		local e = d.entry
		row.data = d
		row.icon:SetTexture(C_Spell.GetSpellTexture(d.id))
		local rank = (d.rank and d.rank ~= "") and ("  |cff909090" .. d.rank .. "|r") or ""
		row.name:SetText((d.name or ("Spell " .. d.id)) .. rank)
		row.check:SetChecked(e ~= nil and not ns.db.disabled[e.key])
		if e then
			if e.partyCapable then
				row.party:SetChecked(not e.party)
				row.party:Show()
				row.partyLabel:Show()
				row.target:SetEnabled(e.party)
			else
				row.party:Hide()
				row.partyLabel:Hide()
				row.target:SetEnabled(true)
			end
			row.target:SetText(e.partyCapable and not e.party and "|cff909090self|r" or TARGET_LABEL[e.target] or e.target)
			row.target:SetWidth(row.target:GetFontString():GetStringWidth() + 4)
			row.target:Show()
			row.up:SetEnabled(i > 1)
			row.down:SetEnabled(i < #ns.active)
			row.up:Show()
			row.down:Show()
		else
			row.party:Hide()
			row.partyLabel:Hide()
			row.target:Hide()
			row.up:Hide()
			row.down:Hide()
		end
		row:Show()
	end
	for i = #data + 1, #rows do rows[i]:Hide() end
	content:SetHeight(math.max(1, #data * ROW_H))
end

-------------------------------------------------------------------------------
--  Refresh
-------------------------------------------------------------------------------

local function Refresh()
	if not f:IsShown() or not ns.db then return end
	local db = ns.db
	modeText:SetText(db.enabled and "|cff40ff40On|r" or "|cffff6040Off|r")

	enabled:SetChecked(db.enabled)
	buffTarget:SetChecked(db.buffTarget)
	thank:SetChecked(db.thank)
	if not thresh:HasFocus() then thresh:SetText(tostring(db.minLeft)) end
	if not groupFrom:HasFocus() then groupFrom:SetText(tostring(db.groupFrom)) end
	stealth:SetChecked(db.stealthFirst)
	local sid = ns.Stealth.KnownSpell()
	stealthKnown:SetText(sid and ("This character uses " .. (C_Spell.GetSpellName(sid) or sid) .. ".")
		or "This character knows no Stealth: the option changes nothing here.")
	for id, row in pairs(keyRows) do
		local text = ns.Keys.KeysText(id)
		row.value:SetText(text and ("|cffffd100" .. text .. "|r") or "|cff909090not bound|r")
		row.clear:SetEnabled(text ~= nil)
	end

	remind:SetChecked(db.remind)
	resting:SetChecked(db.hideResting)
	mounted:SetChecked(db.hideMounted)
	lock:SetChecked(db.lockWarning)
	reach:SetChecked(db.hideUnreachable)
	size:SetValue(db.warnScale * 100)
	sizeValue:SetText(math.floor(db.warnScale * 100 + 0.5) .. "%")
	local m = ns.Mini.Settings()
	if m then
		mini:SetChecked(m.on)
		SelectShow(m.show)
		miniSize:SetValue(m.size)
		miniSizeValue:SetText(m.size .. " px")
	end

	for field, btn in pairs(itemButtons) do btn:SetText(db[field] and ItemLabel(db[field]) or NONE) end
	local isRogue = select(2, UnitClass("player")) == "ROGUE" or db.mainPoison or db.offPoison
	for _, region in ipairs({ mainPoisonLabel, mainPoison, offPoisonLabel, offPoison }) do region:SetShown(isRogue and true or false) end
	local R = ns.Recovery
	recovery:SetChecked(db.recoveryFood)
	local mod = R.Modifier()
	modButton:SetText(R.MODIFIER_LABEL[mod])
	local best = R.Best()
	local food = best and string.format("It eats: %s (%d health over %s s, %.1f/s).",
		C_Item.GetItemNameByID(best.id) or best.id, best.health, tostring(best.seconds), best.rate)
		or "No suitable recovery food in your bags."
	if R.ModifierInMainKey(mod) then
		food = "|cffffc040" .. R.MODIFIER_LABEL[mod] .. " is part of the main key, so it does not mean Eat now there; use the food key or another modifier.|r " .. food
	end
	recoveryInfo:SetText(food)
	if Wp.noStack then
		weaponInfo:SetText("|cffff6040Poison and weapon item replaced each other: weapon items paused next to a poison until /reload.|r")
	else
		local function T(class)
			local t, how = Wp.TypeOf(class)
			return (Wp.TYPE_NAME[t] or tostring(t)) .. " (" .. how .. ")"
		end
		weaponInfo:SetText("Enchant slots: poison " .. T("poison") .. ", weapon item " .. T("stone") .. ". /ngcbuff weapons shows what the game reports.")
	end

	separate:SetChecked(db.separatePriority)
	skipFood:SetChecked(db.skipFoodInstance)
	local P = ns.Priority
	local ctx = P.Context()
	for c, box in pairs(lists) do
		local order = P.Order(c)
		local on = (c == "world") or db.separatePriority
		box.title:SetText((c == "world" and (db.separatePriority and "Outside dungeons and raids" or "Everywhere")
			or "In dungeons and raids") .. ((c == ctx) and "  |cff40ff40(now)|r" or ""))
		box:SetAlpha(on and 1 or 0.4)
		for i, row in ipairs(box.rows) do
			row.text:SetText(i .. ". " .. P.LABEL[order[i]])
			row.up:SetEnabled(on and i > 1)
			row.down:SetEnabled(on and i < #order)
		end
	end
	prioNow:SetText(P.InInstance() and "you are in a dungeon or raid" or "you are outside dungeons and raids")

	RefreshRows()
end

ns.RefreshOptions = Refresh
f:SetScript("OnShow", Refresh)
-- Open options let the mini icons be placed (samples, no Alt needed); closed, they go back.
f:HookScript("OnShow", function() ns.UpdateWarning() end)
f:SetScript("OnHide", function() ns.UpdateWarning() end)

local zone = CreateFrame("Frame")
zone:RegisterEvent("PLAYER_ENTERING_WORLD")
zone:RegisterEvent("ZONE_CHANGED_NEW_AREA")
zone:RegisterEvent("BAG_UPDATE_DELAYED")
zone:RegisterEvent("PLAYER_LEVEL_UP")
zone:RegisterEvent("UPDATE_BINDINGS")
zone:SetScript("OnEvent", function() Refresh() end)

-- tab: optional tab number to open on.
function ns.ToggleOptions(tab)
	if f:IsShown() and not tab then
		f:Hide()
		return
	end
	if tab then ShowTab(tab) end
	f:Show()
	Refresh()
end
function ns.OptionsShown() return f:IsShown() end

-- With EllesmereUI installed the window takes its look, as ForeverBuff's did.
if EllesmereUI and EllesmereUI.RegisterSkin then
	EllesmereUI.RegisterSkin(ADDON, function(S)
		skin = S
		S.Shell(f)
		S.CloseButton(close)
		for _, tab in ipairs(tabs) do S.Button(tab) end
		for _, cb in ipairs(checks) do S.Checkbox(cb, CHECK_SKIN) end
		for _, b in ipairs(buttons) do S.Button(b) end
		S.EditBox(thresh)
		S.EditBox(groupFrom)
		S.ScrollBar(scroll.ScrollBar)
		for _, row in ipairs(rows) do S.Checkbox(row.check, CHECK_SKIN) end
	end)
end
