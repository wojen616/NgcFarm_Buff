local ADDON, ns = ...
-- NgcFarm_Buff: its two keybindings, managed from the options window and kept in step with
-- Esc > Options > Keybindings (both read and write the one real WoW binding).
--
--   next  "NgcFarm Buff — next action"  CLICK NgcFarmBuffButton:LeftButton
--   food  "NgcFarm Buff — food"         CLICK NgcFarmBuffFoodButton:LeftButton  default Shift+R
--
-- Why Shift+R did nothing in ForeverBuff_ngcified: "hold Shift + the ForeverBuff key" relied on
-- WoW falling back from an unbound Shift+R to R. But Shift+R is bound by default (Re-whisper,
-- REPLY2), so WoW ran that binding and the buff button never got the press. The food key is now
-- a binding of its own, and a Shift+R taken by something else is shown and replaced only on a click.
-- The "Eat now" modifier still works with the main key, unless it is part of that key (Recovery.lua).
--
-- The default is put on once per binding set (account or character, whichever is active): after
-- that a key the player changed or cleared stays as it is, over /reload and logins.

local K = {}
ns.Keys = K

K.DEFAULT_FOOD = "SHIFT-R"
K.ACTIONS = {
	next = { cmd = "CLICK NgcFarmBuffButton:LeftButton", button = "NgcFarmBuffButton", label = "NgcFarm Buff \226\128\148 next action" },
	food = { cmd = "CLICK NgcFarmBuffFoodButton:LeftButton", button = "NgcFarmBuffFoodButton", label = "NgcFarm Buff \226\128\148 food", default = K.DEFAULT_FOOD },
}
K.ORDER = { "next", "food" }
K.HOW_TO_BIND = "/ngcbuff > General > Change, or Esc > Options > Keybindings > AddOns > NgcFarm_Buff."

local function Set() return (GetCurrentBindingSet and GetCurrentBindingSet()) or 1 end
local function SetName() return Set() == 2 and "character" or "account" end
-- The once-only record lives with the binding set it is about.
local function Store()
	local t = (Set() == 2) and ns.db or ns.acct
	t.keyInit = type(t.keyInit) == "table" and t.keyInit or {}
	return t.keyInit
end

function K.KeysOf(id)
	local out = {}
	if type(GetBindingKey) ~= "function" then return out end
	for _, k in ipairs({ GetBindingKey(K.ACTIONS[id].cmd) }) do
		if type(k) == "string" and k ~= "" then out[#out + 1] = k end
	end
	return out
end

function K.KeyText(key)
	return (GetBindingText and GetBindingText(key)) or key
end

function K.KeysText(id)
	local t = {}
	for _, k in ipairs(K.KeysOf(id)) do t[#t + 1] = K.KeyText(k) end
	return #t > 0 and table.concat(t, ", ") or nil
end

-- A binding command's readable name, as the Keybindings window shows it.
function K.NameOf(cmd)
	if not cmd or cmd == "" then return nil end
	return rawget(_G, "BINDING_NAME_" .. cmd) or cmd
end

local function Save() SaveBindings(Set()) end

local function NotInCombat()
	if InCombatLockdown() then
		ns.Print("Key bindings cannot change in combat. Try again after the fight.")
		return false
	end
	return true
end

-- Puts key on action id. A key bound to something else needs confirm (the caller asks).
-- Returns "set" | "conflict", other command | "combat".
function K.Assign(id, key, confirm)
	if not NotInCombat() then return "combat" end
	local a = K.ACTIONS[id]
	local other = GetBindingAction(key)
	if other and other ~= "" and other ~= a.cmd and not confirm then return "conflict", other end
	for _, old in ipairs(K.KeysOf(id)) do
		if old ~= key then SetBinding(old) end
	end
	SetBinding(key, a.cmd)
	Save()
	Store()[id] = true
	ns.Print(string.format("%s: %s (%s bindings).", a.label, K.KeyText(key), SetName()))
	ns.RefreshOptions()
	return "set"
end

-- Asks before replacing another binding; shows its name.
function K.Request(id, key)
	local result, other = K.Assign(id, key, false)
	if result == "conflict" then K.Confirm(id, key, other) end
	return result
end

function K.Clear(id)
	if not NotInCombat() then return false end
	local keys = K.KeysOf(id)
	for _, k in ipairs(keys) do SetBinding(k) end
	if #keys > 0 then Save() end
	Store()[id] = true   -- cleared on purpose: the default does not come back
	ns.Print(K.ACTIONS[id].label .. ": no key.")
	ns.RefreshOptions()
	return true
end

function K.Default(id)
	local d = K.ACTIONS[id].default
	if d then return K.Request(id, d) end
end

-------------------------------------------------------------------------------
--  Confirm dialog (own frame: no Blizzard popup tables touched)
-------------------------------------------------------------------------------

local dlg
function K.Confirm(id, key, other)
	if not dlg then
		dlg = CreateFrame("Frame", "NgcFarmBuffKeyConfirm", UIParent, "BackdropTemplate")
		dlg:SetSize(420, 130)
		dlg:SetPoint("CENTER", 0, 160)
		dlg:SetFrameStrata("FULLSCREEN_DIALOG")
		dlg:SetBackdrop({
			bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
			tile = true, tileSize = 32, edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		})
		dlg:EnableMouse(true)
		dlg.text = dlg:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		dlg.text:SetPoint("TOPLEFT", 16, -16)
		dlg.text:SetPoint("RIGHT", -16, 0)
		dlg.text:SetJustifyH("LEFT")
		dlg.yes = CreateFrame("Button", nil, dlg, "UIPanelButtonTemplate")
		dlg.yes:SetSize(150, 24)
		dlg.yes:SetPoint("BOTTOMLEFT", 16, 14)
		dlg.yes:SetText("Replace")
		dlg.no = CreateFrame("Button", nil, dlg, "UIPanelButtonTemplate")
		dlg.no:SetSize(150, 24)
		dlg.no:SetPoint("BOTTOMRIGHT", -16, 14)
		dlg.no:SetText("Keep it")
		tinsert(UISpecialFrames, dlg:GetName())
	end
	local a = K.ACTIONS[id]
	dlg.text:SetText(string.format("%s is bound to \"%s\".\nReplace it with \"%s\"?", K.KeyText(key),
		K.NameOf(other) or other, a.label))
	dlg.yes:SetScript("OnClick", function() dlg:Hide(); K.Assign(id, key, true) end)
	dlg.no:SetScript("OnClick", function()
		dlg:Hide()
		Store()[id] = true
		ns.Print(string.format("%s kept for \"%s\". Set a key for %s in /ngcbuff (General) or Esc > Options > Keybindings.",
			K.KeyText(key), K.NameOf(other) or other, a.label))
		ns.RefreshOptions()
	end)
	dlg:Show()
end

-------------------------------------------------------------------------------
--  First start: the default food key, once per binding set
-------------------------------------------------------------------------------

-- Returns false when it has to wait (combat).
function K.InitDefaults()
	if not ns.IsActive() then return true end
	if InCombatLockdown() then return false end
	local store = Store()
	for _, id in ipairs(K.ORDER) do
		local a = K.ACTIONS[id]
		if a.default and not store[id] then
			if #K.KeysOf(id) > 0 then
				store[id] = true
			else
				local other = GetBindingAction(a.default)
				if other == nil or other == "" then
					K.Assign(id, a.default, true)
				else
					K.Confirm(id, a.default, other)
				end
			end
		end
	end
	return true
end

-------------------------------------------------------------------------------
--  Diagnostics (/ngcbuff status)
-------------------------------------------------------------------------------

function K.StatusLines()
	local L = { string.format("Key bindings (%s set):", SetName()) }
	for _, id in ipairs(K.ORDER) do
		local a = K.ACTIONS[id]
		local keys = K.KeysOf(id)
		local btn = rawget(_G, a.button)
		local line = string.format("  %s: %s -> %s%s", a.label, #keys > 0 and K.KeysText(id) or "no key", a.button,
			btn and "" or " |cffff6040(button missing)|r")
		L[#L + 1] = line
		for _, k in ipairs(keys) do
			-- An override binding (a vehicle bar, another addon) wins over the normal one.
			local now = GetBindingAction(k, true)
			if now and now ~= "" and now ~= a.cmd then
				L[#L + 1] = string.format("    |cffffc040%s is taken over right now by \"%s\" (override binding).|r", K.KeyText(k), K.NameOf(now) or now)
			end
		end
		if a.default and #keys == 0 then
			local other = GetBindingAction(a.default)
			if other and other ~= "" then
				L[#L + 1] = string.format("    |cffffc040%s is bound to \"%s\".|r", K.KeyText(a.default), K.NameOf(other) or other)
			end
		end
	end
	return L
end

-- At login: the default food key (bindings are in place by PLAYER_ENTERING_WORLD; a fight delays
-- it), and one note when the main action has no key.
function K.OnLogin()
	local waiter = CreateFrame("Frame")
	waiter:RegisterEvent("PLAYER_ENTERING_WORLD")
	waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
	waiter:SetScript("OnEvent", function(self)
		if not K.InitDefaults() then return end
		self:UnregisterAllEvents()
		if #K.KeysOf("next") == 0 then
			ns.Print("No key is bound to \"" .. K.ACTIONS.next.label .. "\" yet. " .. K.HOW_TO_BIND)
		end
	end)
end
