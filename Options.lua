local ADDON, ns = ...
-- NgcFarm_Buff: the settings window. Built from ForeverBuff 0.17.0 by FeuerRabe (Options.lua, MIT
-- License: see LICENSE) - Buffs, Reminder and General keep its layout - and the /fbngc panel of
-- ForeverBuff_ngcified 1.5.1, which becomes the Items, Priority and Switch tabs.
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

local function Tip(region, titleText, lines)
	region:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(titleText)
		for _, line in ipairs(type(lines) == "function" and lines() or lines) do
			if type(line) == "table" then
				GameTooltip:AddLine(line[1], line[2], line[2], line[2], true)
			else
				GameTooltip:AddLine(line, 1, 1, 1, true)
			end
		end
		GameTooltip:Show()
	end)
	region:SetScript("OnLeave", GameTooltip_Hide)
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

local TABS = { "Buffs", "Reminder", "General", "Items", "Priority", "Switch" }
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
local buffsPage, reminderPage, generalPage, itemsPage, priorityPage, switchPage = unpack(pages)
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
Tip(thresh, "Renew below", { "One threshold for buffs, Well Fed and weapon items: what the warning names, the key renews." })

local groupLabel = Label(generalPage, "Group buffs from")
groupLabel:SetPoint("TOPLEFT", threshLabel, "BOTTOMLEFT", 0, -16)
local groupFrom = NumberBox(generalPage, groupLabel, 2, function() return ns.db.groupFrom end,
	function(n) ns.db.groupFrom = n end)
Label(generalPage, "players   (0 = off)", "GameFontDisable"):SetPoint("LEFT", groupFrom, "RIGHT", 6, 0)
Tip(groupFrom, "Group buffs", {
	"Once this many group members lack a buff, the keybind casts its group version instead: Gift of the Wild, Arcane Brilliance or a Prayer.",
	{ "Only when you know the group spell and can cast it, reagent included.", 0.7 },
})

local STEALTH_TIP = {
	{ "Works through the NgcFarm_Buff key, out of combat only.", 0.7 },
	"Poisons, weapon items and buffs: if you are not stealthed, the first press casts Stealth and the next press applies the item or buff. If that breaks Stealth, the following presses carry on without it (until combat or 30 s without an action).",
	"Food: the press starts eating, never Stealth first. During a meal every press looks at you as you are now: eating and not stealthed, it casts only Stealth; eating and stealthed, it does nothing. A buff meal is protected until Well Fed is on; then the next press goes on (Stealth, then poisons and weapon items), even if that cuts the regeneration. A recovery meal is protected until full health or until it ends.",
	"Already stealthed: Stealth is never cast, so it is not switched off. On cooldown: the press does nothing and the chat says when it is ready. No Stealth known or not usable (mounted, a druid out of Cat Form): actions go ahead without it.",
	{ "If Stealth ends a meal, it is not used during meals again until /reload. /ngcbuff diag shows what it sees.", 0.7 },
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
Tip(reset, "Reset", { "All settings of this character back to defaults. The import from ForeverBuff is not run again." })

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
local iconsOnly = Check(reminderPage, "Show icons only, one per missing buff", function(on) ns.db.iconsOnly = on; ns.UpdateWarning() end)
iconsOnly:SetPoint("TOPLEFT", mounted, "BOTTOMLEFT", 0, -2)
local lock = Check(reminderPage, "Lock the reminder in place", function(on) ns.LockWarning(on) end,
	{ "Unlocked: Alt + drag moves it, and so does Blizzard's Edit Mode." })
lock:SetPoint("TOPLEFT", iconsOnly, "BOTTOMLEFT", 0, -2)
local reach = Check(reminderPage, "Hide missing buffs for unreachable party members", function(on) ns.SetOption("hideUnreachable", on) end, {
	"Leaves group members out of the reminder - and the keybind passes over them - while you cannot buff them from here: out of that buff's range, out of sight, too far to be seen, offline or in another instance or phase. You and members in reach still count.",
	"Line of sight: the game offers no check before casting. A member counts as out of sight for 10 s after a keybind cast on them failed with \"not in line of sight\".",
	{ "Works in text and icon mode alike.", 0.7 },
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

-------------------------------------------------------------------------------
--  Items: buff food, recovery food, weapon items and poisons
-------------------------------------------------------------------------------

local ITEM_X = 150

local function ItemLabel(id)
	local count = C_Item.GetItemCount(id)
	return format("|T%s:16|t %s  (%d)%s", C_Item.GetItemIconByID(id) or "", C_Item.GetItemNameByID(id) or id, count,
		count == 0 and "  |cffff6040none|r" or "")
end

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
		"The keybind eats it whenever " .. ns.WellFedName() .. " is missing or running out, in the place \"Buff food\" has in Priority.",
		{ "Lists the foods in your bags that make you " .. ns.WellFedName() .. ".", 0.7 },
	} end, true)

local RECOVERY_TIP = {
	{ "Works through the NgcFarm_Buff key, out of combat and standing still. Losing health alone never does anything: the game allows eating only on a keypress.", 0.7 },
	"Threshold: a meal starts when your health is BELOW the threshold. It only starts the meal; it does not end it.",
	"WoW Forever hides your health from addons (a secret value, also out of combat), so there the threshold cannot work. Hold the \"Eat now\" modifier (default Shift) while pressing the key: that press eats the best recovery food, before anything else. With no binding of its own on Shift+key, WoW runs the key's normal binding.",
	"Food: the best plain food in your bags that only regenerates health (health and mana counts too), read from the game's own item text \"Restores X health over Y sec\". Best = most health per second, then most in total. Left out: buff food, mana-only drinks, potions, bandages, food above your level and any item whose text is not known. /ngcbuff food lists what it sees.",
	"Protection: while that meal runs and health is not full (or unknown), presses never eat again and never cast a buff or apply a poison or weapon item; with the Stealth option on, one press casts Stealth. Interrupted: the next press looks afresh.",
}
local recovery = Check(itemsPage, "Eat recovery food at low health", function(on) ns.SetOption("recoveryFood", on) end, RECOVERY_TIP)
recovery:SetPoint("TOPLEFT", foodLabel, "BOTTOMLEFT", -4, -14)

local thresholdLabel = Label(itemsPage, "Threshold", "GameFontHighlightSmall")
thresholdLabel:SetPoint("LEFT", recovery, "LEFT", 270, 0)
local thresholdMinus = Button(itemsPage, "-", 22, function() ns.SetRecoveryThreshold(ns.Recovery.Threshold() - ns.Recovery.STEP) end)
thresholdMinus:SetPoint("LEFT", thresholdLabel, "RIGHT", 6, 0)
local thresholdValue = Label(itemsPage, "")
thresholdValue:SetPoint("LEFT", thresholdMinus, "RIGHT", 2, 0)
thresholdValue:SetWidth(36)
local thresholdPlus = Button(itemsPage, "+", 22, function() ns.SetRecoveryThreshold(ns.Recovery.Threshold() + ns.Recovery.STEP) end)
thresholdPlus:SetPoint("LEFT", thresholdValue, "RIGHT", 2, 0)
Tip(thresholdMinus, "Health threshold", RECOVERY_TIP)
Tip(thresholdPlus, "Health threshold", RECOVERY_TIP)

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
Label(itemsPage, "with the NgcFarm_Buff key", "GameFontHighlightSmall"):SetPoint("LEFT", modButton, "RIGHT", 6, 0)

local recoveryInfo = Label(itemsPage, "", "GameFontDisableSmall")
recoveryInfo:SetPoint("TOPLEFT", modLabel, "BOTTOMLEFT", 0, -8)
recoveryInfo:SetPoint("RIGHT", -20, 0)
recoveryInfo:SetJustifyH("LEFT")

local weaponHeader = Label(itemsPage, "Weapons", "GameFontNormal")
weaponHeader:SetPoint("TOPLEFT", recoveryInfo, "BOTTOMLEFT", -24, -16)

local Wp = ns.Weapons
local ITEM_TIP = {
	"The keybind applies it whenever its effect on this hand is missing or below the renew time, in the place \"Stones and oils\" has in Priority.",
	{ "Sharpening stones on blades, weightstones on blunt weapons, oils on any weapon, fishing lures on a fishing pole. Skipped when the hand holds nothing it fits on, or none is in the bags.", 0.7 },
	{ "A poison and a weapon item stack on one weapon in two enchant slots; each is checked on its own (/ngcbuff weapons).", 0.7 },
}
local POISON_TIP = {
	"The keybind applies it whenever this hand's poison is missing or below the renew time, in the place \"Weapon buffs and poisons\" has in Priority.",
	{ "A poison holds next to a sharpening stone or an oil on the same weapon.", 0.7 },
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
	.. "order) come before all of them; Recovery food at the top comes before them too. A lower place does not switch "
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
	"On: dungeons and raids use the right-hand order, everywhere else the left one. Off: the left order is used everywhere.",
	{ "Dungeons and raids are instances of type party or raid; arenas and battlegrounds are not. Checked on every keypress.", 0.7 },
})
separate:SetPoint("TOPLEFT", worldList, "BOTTOMLEFT", -4, -4)
local skipFood = Check(priorityPage, "Skip buff food in dungeons and raids", function(on) ns.SetOption("skipFoodInstance", on) end, {
	"In dungeons and raids the keybind never eats buff food, and the reminder leaves it out. Outside them buff food works as usual.",
	{ "Recovery food is not affected. A lower place alone never skips food.", 0.7 },
})
skipFood:SetPoint("TOPLEFT", separate, "BOTTOMLEFT", 0, -2)

-------------------------------------------------------------------------------
--  Switch: from ForeverBuff, keybinding
-------------------------------------------------------------------------------

local switchText = Label(switchPage, "", "GameFontHighlight")
switchText:SetPoint("TOPLEFT", 20, -8)
switchText:SetPoint("RIGHT", -20, 0)
switchText:SetJustifyH("LEFT")
switchText:SetSpacing(3)

local switchNow = Button(switchPage, "Switch now (reload)", 180, function() ns.Migration.Switch() end)
switchNow:SetPoint("TOPLEFT", switchText, "BOTTOMLEFT", 0, -16)
Tip(switchNow, "Switch now", {
	"Moves the key bound to ForeverBuff to NgcFarm_Buff (only when NgcFarm_Buff has none), turns ForeverBuff and ForeverBuff_ngcified off for this character and reloads.",
	{ "Nothing is deleted; their settings stay as they are. Other characters switch at their own first login.", 0.7 },
})
local moveKey = Button(switchPage, "Move ForeverBuff's key", 180, function() ns.Migration.MoveBinding(true); ns.RefreshOptions() end)
moveKey:SetPoint("LEFT", switchNow, "RIGHT", 10, 0)
Tip(moveKey, "Move the key", { "Only a key bound to ForeverBuff's button, and only when NgcFarm_Buff has no key yet. No other binding changes." })
local importAgain = Button(switchPage, "Import again", 180, function() ns.Migration.ImportAgain(false) end)
importAgain:SetPoint("TOPLEFT", switchNow, "BOTTOMLEFT", 0, -10)
Tip(importAgain, "Import again", { "Replaces this character's settings with ForeverBuff's and ngcified's (only while they are loaded). Asks for /ngcbuff import confirm." })
local rollback = Button(switchPage, "Back to ForeverBuff", 180, function() ns.Migration.Rollback(false) end)
rollback:SetPoint("LEFT", importAgain, "RIGHT", 10, 0)
Tip(rollback, "Back to ForeverBuff", { "Gives the key back to ForeverBuff and turns the old addons on for this character. Asks for /ngcbuff rollback confirm." })

local credits = Label(switchPage, "NgcFarm_Buff contains code from ForeverBuff by FeuerRabe (MIT License) and from the "
	.. "local ForeverBuff_ngcified extension. See LICENSE in the addon folder.", "GameFontDisableSmall")
credits:SetPoint("BOTTOMLEFT", 20, 20)
credits:SetPoint("RIGHT", -20, 0)
credits:SetJustifyH("LEFT")

-------------------------------------------------------------------------------
--  Buffs: the spell list (ForeverBuff)
-------------------------------------------------------------------------------

local header = Label(buffsPage, "Ticked buffs are cast from top to bottom", "GameFontNormal")
header:SetPoint("TOPLEFT", 16, -4)
local headerHint = Label(buffsPage, "The arrows move a buff up or down. Weapon imbues go in the Priority tab's \"Weapon buffs\" place.", "GameFontDisableSmall")
headerHint:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)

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

local function CycleTarget(e)
	local nextTarget = TARGET_ORDER[1]
	for i, t in ipairs(TARGET_ORDER) do
		if t == e.target then nextTarget = TARGET_ORDER[i % #TARGET_ORDER + 1] break end
	end
	ns.db.target[e.key] = nextTarget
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
	row.target:SetNormalFontObject("GameFontNormalSmall")
	row.target:SetHighlightFontObject("GameFontHighlightSmall")
	row.target:SetScript("OnClick", function() if row.data and row.data.entry then CycleTarget(row.data.entry) end end)
	row.target:SetScript("OnEnter", function(self)
		local e = row.data and row.data.entry
		if not e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Click to change where this buff goes")
		GameTooltip:AddLine("group, mana users, self, main hand, off hand, both hands", 0.7, 0.7, 0.7)
		GameTooltip:AddLine("Weapon buffs need one of the hands.", 0.7, 0.7, 0.7)
		GameTooltip:AddLine("Source: " .. SOURCE[e.source], 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	row.target:SetScript("OnLeave", GameTooltip_Hide)
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
	row.name:SetPoint("RIGHT", row.target, "LEFT", -6, 0)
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
			row.target:SetText(TARGET_LABEL[e.target] or e.target)
			row.target:SetWidth(row.target:GetFontString():GetStringWidth() + 4)
			row.target:Show()
			row.up:SetEnabled(i > 1)
			row.down:SetEnabled(i < #ns.active)
			row.up:Show()
			row.down:Show()
		else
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
	local M = ns.Migration
	if ns.IsActive() then
		modeText:SetText("|cff40ff40Active|r")
	elseif ns.mode == "standby" then
		modeText:SetText("|cffffc040Standing by: ForeverBuff is still on (Switch tab)|r")
	else
		modeText:SetText("")
	end

	enabled:SetChecked(db.enabled)
	buffTarget:SetChecked(db.buffTarget)
	thank:SetChecked(db.thank)
	if not thresh:HasFocus() then thresh:SetText(tostring(db.minLeft)) end
	if not groupFrom:HasFocus() then groupFrom:SetText(tostring(db.groupFrom)) end
	stealth:SetChecked(db.stealthFirst)
	local sid = ns.Stealth.KnownSpell()
	stealthKnown:SetText(sid and ("This character uses " .. (C_Spell.GetSpellName(sid) or sid) .. ".")
		or "This character knows no Stealth: the option changes nothing here.")
	local keys = M.Keys(ns.BINDING)
	for id, row in pairs(keyRows) do
		local text = ns.Keys.KeysText(id)
		row.value:SetText(text and ("|cffffd100" .. text .. "|r") or "|cff909090not bound|r")
		row.clear:SetEnabled(text ~= nil)
	end

	remind:SetChecked(db.remind)
	resting:SetChecked(db.hideResting)
	mounted:SetChecked(db.hideMounted)
	iconsOnly:SetChecked(db.iconsOnly)
	lock:SetChecked(db.lockWarning)
	reach:SetChecked(db.hideUnreachable)
	size:SetValue(db.warnScale * 100)
	sizeValue:SetText(math.floor(db.warnScale * 100 + 0.5) .. "%")

	for field, btn in pairs(itemButtons) do btn:SetText(db[field] and ItemLabel(db[field]) or NONE) end
	local isRogue = select(2, UnitClass("player")) == "ROGUE" or db.mainPoison or db.offPoison
	for _, region in ipairs({ mainPoisonLabel, mainPoison, offPoisonLabel, offPoison }) do region:SetShown(isRogue and true or false) end
	local R = ns.Recovery
	recovery:SetChecked(db.recoveryFood)
	local th = R.Threshold()
	thresholdValue:SetText(th .. "%")
	thresholdMinus:SetEnabled(th > R.MIN_THRESHOLD)
	thresholdPlus:SetEnabled(th < R.MAX_THRESHOLD)
	local mod = R.Modifier()
	modButton:SetText(R.MODIFIER_LABEL[mod])
	local best = R.Best()
	local food = best and string.format("It eats: %s (%d health over %s s, %.1f/s).",
		C_Item.GetItemNameByID(best.id) or best.id, best.health, tostring(best.seconds), best.rate)
		or "No suitable recovery food in your bags: the keybind goes on with the next action."
	if not R.HealthKnown() then
		food = "|cffffc040The game hides your health from addons here: the threshold cannot work"
			.. (mod == "NONE" and "; set an Eat now modifier.|r " or ", use " .. R.MODIFIER_LABEL[mod] .. ".|r ") .. food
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

	switchText:SetText(table.concat(M.StatusLines(), "\n"))
	switchNow:SetEnabled(M.OldLoaded())
	importAgain:SetEnabled(M.OldLoaded())
	moveKey:SetEnabled(#M.Keys(M.OLD_BINDING) > 0 and #keys == 0)
	rollback:SetEnabled(M.Installed("ForeverBuff") and not M.OldLoaded())

	RefreshRows()
end

ns.RefreshOptions = Refresh
f:SetScript("OnShow", Refresh)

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
	if tab then ShowTab(tab) elseif ns.mode == "standby" then ShowTab(6) end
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
