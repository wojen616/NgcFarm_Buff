local ADDON, ns = ...
-- NgcFarm_Buff: the switch from ForeverBuff + ForeverBuff_ngcified.
--
-- 1. Import, once per character, at the first load of NgcFarm_Buff. The old addons are optional
--    dependencies, so when they are enabled their saved variables are in memory by then:
--      ForeverBuffDB                (ForeverBuff, per character)       -> NgcFarmBuffCharDB
--      ForeverBuff_ngcifiedDB       (ngcified, per character)          -> NgcFarmBuffCharDB
--      ForeverBuff_ngcifiedAccount  (ngcified, account: enchant slots) -> NgcFarmBuffDB
--    Copies only: the old tables are never written, so their files stay a way back. A character
--    whose old addons are not loaded gets the defaults and a note; /ngcbuff import does it later.
--    The import never runs again by itself (db.migration is set), so later logins never overwrite
--    new settings.
-- 2. Never two systems at once. While ForeverBuff or ngcified is loaded, NgcFarm_Buff stands by:
--    its key does nothing but say so, its warning stays hidden, it thanks nobody. ForeverBuff keeps
--    working exactly as before until the switch is finished.
-- 3. The switch (button in the window, or /ngcbuff switch): moves the key bound to ForeverBuff to
--    NgcFarm_Buff (only that key, only when NgcFarm_Buff has none), turns the two old addons off
--    for THIS character (other characters keep them until they switch: their own settings can only
--    be imported while the old addons are loaded for them), and reloads. Old addons are never
--    deleted. /ngcbuff rollback goes back.

local M = {}
ns.Migration = M

M.OLD = { "ForeverBuff", "ForeverBuff_ngcified" }
M.OLD_BINDING = "CLICK ForeverBuffCastButton:LeftButton"

-- What is copied, by source. Types are checked against the defaults; anything else is left out.
M.FB_FIELDS = { "enabled", "minLeft", "remind", "hideResting", "hideMounted", "warnScale", "iconsOnly",
	"lockWarning", "buffTarget", "thank", "groupFrom", "minimap", "disabled", "target", "custom", "order",
	"watch", "food", "mainItem", "offItem", "mainPoison", "offPoison", "warnPos" }
M.NGC_FIELDS = { "stealthFirst", "hideUnreachable", "recoveryFood", "recoveryThreshold", "recoveryModifier",
	"priorityWorld", "priorityInstance", "separatePriority", "skipFoodInstance" }
local ITEM_FIELDS = { food = true, mainItem = true, offItem = true, mainPoison = true, offPoison = true }
local TABLE_FIELDS = { warnPos = true }

local function A() return type(C_AddOns) == "table" and C_AddOns or {} end
local function Call(name, ...)
	local fn = A()[name] or rawget(_G, name)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c, d, e = pcall(fn, ...)
	if ok then return a, b, c, d, e end
end

function M.Loaded(name) return Call("IsAddOnLoaded", name) and true or false end
function M.Version(name) return Call("GetAddOnMetadata", name, "Version") end
-- Installed at all (in the AddOns folder), whether enabled or not.
function M.Installed(name)
	local n, _, _, _, reason = Call("GetAddOnInfo", name)
	return n ~= nil and reason ~= "MISSING"
end
function M.OldLoaded()
	for _, name in ipairs(M.OLD) do if M.Loaded(name) then return true end end
	return false
end
local function CharName()
	local f = rawget(_G, "UnitNameUnmodified") or UnitName
	return (f("player"))
end
function M.CharKey()
	local realm = GetNormalizedRealmName and GetNormalizedRealmName() or ""
	return CharName() .. ((realm and realm ~= "") and ("-" .. realm) or "")
end

-------------------------------------------------------------------------------
--  Import
-------------------------------------------------------------------------------

local function Fits(key, v)
	if ITEM_FIELDS[key] then return type(v) == "number" and v > 0 end
	if TABLE_FIELDS[key] then return type(v) == "table" end
	local d = ns.DEFAULTS[key]
	return d ~= nil and type(v) == type(d)
end

-- Copies the old settings into db (a fresh table). Returns a report.
function M.Import(db, fb, ngc, ngcAcct, acct)
	local report = { copied = 0, notes = {} }
	local function note(s) report.notes[#report.notes + 1] = s end
	if type(fb) == "table" then
		for _, k in ipairs(M.FB_FIELDS) do
			if fb[k] ~= nil then
				if Fits(k, fb[k]) then
					db[k] = ns.Copy(fb[k]); report.copied = report.copied + 1
				else
					note("ForeverBuff " .. k .. ": unexpected value, default kept")
				end
			end
		end
	end
	if type(ngc) == "table" then
		for _, k in ipairs(M.NGC_FIELDS) do
			if ngc[k] ~= nil then
				if Fits(k, ngc[k]) then
					db[k] = ns.Copy(ngc[k]); report.copied = report.copied + 1
				else
					note("ngcified " .. k .. ": unexpected value, default kept")
				end
			end
		end
		-- ngcified's sharpening stones become the weapon item of the hand (ForeverBuff 0.17 has
		-- its own item per hand now; there is one place for it).
		for src, dst in pairs({ stoneMain = "mainItem", stoneOff = "offItem" }) do
			local stone = ngc[src]
			if type(stone) == "number" and stone > 0 then
				if db[dst] and db[dst] ~= stone then
					note(string.format("%s: ngcified's stone %d replaces ForeverBuff's item %d", dst, stone, db[dst]))
				end
				db[dst] = stone; report.copied = report.copied + 1
			end
		end
	end
	-- Learned enchant slots (a property of the game): only into an empty account record.
	if type(ngcAcct) == "table" and type(acct) == "table" and not (acct.typeOf and next(acct.typeOf)) then
		if type(ngcAcct.typeOf) == "table" then acct.typeOf = ns.Copy(ngcAcct.typeOf) end
		if type(ngcAcct.ids) == "table" then acct.ids = ns.Copy(ngcAcct.ids) end
		report.account = true
	end
	return report
end

local function Sources()
	local fb = M.Loaded("ForeverBuff") and rawget(_G, "ForeverBuffDB") or nil
	local ngcOn = M.Loaded("ForeverBuff_ngcified")
	local ngc = ngcOn and rawget(_G, "ForeverBuff_ngcifiedDB") or nil
	local ngcAcct = ngcOn and rawget(_G, "ForeverBuff_ngcifiedAccount") or nil
	return (type(fb) == "table") and fb or nil, (type(ngc) == "table") and ngc or nil,
		(type(ngcAcct) == "table") and ngcAcct or nil
end

local function From(fb, ngc)
	local from = {}
	if fb then from.ForeverBuff = M.Version("ForeverBuff") or "?" end
	if ngc then from.ForeverBuff_ngcified = M.Version("ForeverBuff_ngcified") or "?" end
	return from
end

local function Log(state, from)
	ns.acct.migrated = type(ns.acct.migrated) == "table" and ns.acct.migrated or {}
	ns.acct.migrated[M.CharKey()] = { state = state, at = time(), from = from }
end

-- At the first load for this character only (before the defaults are filled in).
function M.OnLoad()
	local db = ns.db
	if type(db.migration) == "table" then return end
	local fb, ngc, ngcAcct = Sources()
	if fb or ngc then
		local report = M.Import(db, fb, ngc, ngcAcct, ns.acct)
		db.migration = { state = "imported", at = time(), from = From(fb, ngc), report = report }
		Log("imported", db.migration.from)
	else
		db.migration = { state = "fresh", at = time(), oldInstalled = M.Installed("ForeverBuff") or nil }
		-- The account record may still come from ngcified when only it was loaded somewhere.
		if ngcAcct then M.Import({}, nil, nil, ngcAcct, ns.acct) end
	end
end

-- /ngcbuff import [confirm]: the same import again, over the current settings.
function M.ImportAgain(confirm)
	local fb, ngc, ngcAcct = Sources()
	if not (fb or ngc) then
		ns.Print("ForeverBuff is not loaded for this character, so its settings are not in memory. Enable "
			.. "ForeverBuff (and ForeverBuff_ngcified) for this character in the AddOns list, /reload, then /ngcbuff import.")
		return
	end
	if not confirm then
		ns.Print("This replaces the current NgcFarm_Buff settings of this character with those of "
			.. (ngc and "ForeverBuff and ngcified" or "ForeverBuff") .. ". Type /ngcbuff import confirm to do it.")
		return
	end
	local fresh = {}
	local report = M.Import(fresh, fb, ngc, nil, nil)
	ns.FillDefaults(fresh)
	fresh.migration = { state = "imported", at = time(), from = From(fb, ngc), report = report, again = true }
	wipe(ns.db)
	for k, v in pairs(fresh) do ns.db[k] = v end
	ns.MovePoisons()
	ns.Priority.Order("world")
	ns.Priority.Order("instance")
	Log("imported", fresh.migration.from)
	ns.PlaceWarning()
	ns.InitMinimap()
	ns.Rebuild()
	ns.Print(string.format("Imported %d settings again.", report.copied))
end

-------------------------------------------------------------------------------
--  Keybinding
-------------------------------------------------------------------------------

local function Keys(command)
	local out = {}
	if type(GetBindingKey) ~= "function" then return out end
	for _, k in ipairs({ GetBindingKey(command) }) do
		if type(k) == "string" and k ~= "" then out[#out + 1] = k end
	end
	return out
end
M.Keys = Keys

local function KeyText(keys)
	local t = {}
	for _, k in ipairs(keys) do t[#t + 1] = (GetBindingText and GetBindingText(k)) or k end
	return table.concat(t, ", ")
end

M.HOW_TO_BIND = "/ngcbuff > General > Change, or Esc > Options > Keybindings > AddOns > NgcFarm_Buff > \"NgcFarm Buff \226\128\148 next action\"."

-- Moves the key(s) bound to ForeverBuff's button to NgcFarm_Buff. Safe by construction: only keys
-- whose binding is exactly ForeverBuff's command change, and only when NgcFarm_Buff has no key yet,
-- so no other binding is ever replaced. Returns "moved" | "already" | "none" | "combat" | "failed".
function M.MoveBinding(verbose)
	if InCombatLockdown() then
		if verbose then ns.Print("Not in combat: key bindings cannot change there.") end
		return "combat"
	end
	local mine = Keys(ns.BINDING)
	if #mine > 0 then
		if verbose then ns.Print("NgcFarm_Buff already has a key: " .. KeyText(mine) .. ". Nothing moved.") end
		return "already", mine
	end
	local old = Keys(M.OLD_BINDING)
	if #old == 0 then
		if verbose then ns.Print("No key is bound to ForeverBuff, so there is nothing to move. Bind one: " .. M.HOW_TO_BIND) end
		return "none"
	end
	local moved = {}
	for _, key in ipairs(old) do
		-- Shift+R is left for "NgcFarm Buff — food" (Keys.InitDefaults takes it from ForeverBuff).
		if key ~= ns.Keys.DEFAULT_FOOD and GetBindingAction(key) == M.OLD_BINDING and SetBinding(key, ns.BINDING) ~= false then
			moved[#moved + 1] = key
		end
	end
	if #moved == 0 then
		if verbose then ns.Print("The key could not be moved. Bind it yourself: " .. M.HOW_TO_BIND) end
		return "failed"
	end
	SaveBindings(GetCurrentBindingSet())
	ns.db.migration.binding = { moved = moved, at = time() }
	ns.Print("Key " .. KeyText(moved) .. " now runs \"NgcFarm Buff \226\128\148 next action\" (it was ForeverBuff's).")
	return "moved", moved
end

-------------------------------------------------------------------------------
--  Standing by, switching, going back
-------------------------------------------------------------------------------

local function OldNames()
	local t = {}
	for _, name in ipairs(M.OLD) do if M.Loaded(name) then t[#t + 1] = name end end
	return table.concat(t, " and ")
end

function M.StandbyNotice()
	ns.Notice(OldNames() .. " still on: NgcFarm_Buff stands by and does nothing. /ngcbuff switch finishes the switch.")
end

-- Turns the old addons off for this character. Returns true, or false and the names still on.
local function DisableOld()
	local who, left = CharName(), {}
	for _, name in ipairs(M.OLD) do
		if M.Installed(name) then
			Call("DisableAddOn", name, who)
			local state = Call("GetAddOnEnableState", name, who)
			if state ~= nil and state ~= 0 and state ~= false then left[#left + 1] = name end
		end
	end
	return #left == 0, left
end

function M.Switch()
	if InCombatLockdown() then ns.Print("Not in combat. Try again after the fight.") return end
	if not M.OldLoaded() then
		ns.Print("NgcFarm_Buff is already the active system here; ForeverBuff is not loaded.")
		return
	end
	M.MoveBinding(true)
	local ok, left = DisableOld()
	ns.db.migration.switchedAt = time()
	if not ok then
		ns.Print("Could not turn off " .. table.concat(left, ", ") .. " for this character. Untick them in the AddOns "
			.. "list (character select screen, or Esc > AddOns) and reload. NgcFarm_Buff keeps standing by until then.")
		return
	end
	ns.Print("ForeverBuff and ForeverBuff_ngcified are off for this character (still installed, settings kept). Reloading...")
	ReloadUI()
end

-- /ngcbuff rollback confirm: the key back to ForeverBuff, the old addons on for this character.
function M.Rollback(confirm)
	if InCombatLockdown() then ns.Print("Not in combat. Try again after the fight.") return end
	if not M.Installed("ForeverBuff") then
		ns.Print("ForeverBuff is not installed any more, so there is nothing to go back to.")
		return
	end
	if not confirm then
		ns.Print("This gives NgcFarm_Buff's key back to ForeverBuff, turns ForeverBuff and ForeverBuff_ngcified on "
			.. "for this character and reloads. NgcFarm_Buff then stands by. Type /ngcbuff rollback confirm.")
		return
	end
	local mine = Keys(ns.BINDING)
	for _, key in ipairs(mine) do
		if GetBindingAction(key) == ns.BINDING then SetBinding(key, M.OLD_BINDING) end
	end
	if #mine > 0 then SaveBindings(GetCurrentBindingSet()) end
	local who = CharName()
	for _, name in ipairs(M.OLD) do
		if M.Installed(name) then Call("EnableAddOn", name, who) end
	end
	ns.db.migration.rolledBackAt = time()
	ns.Print("Back to ForeverBuff for this character. Reloading...")
	ReloadUI()
end

function M.StatusLines()
	local L = {}
	local m = ns.db and ns.db.migration or {}
	if ns.IsActive() then
		L[1] = "Active: NgcFarm_Buff is the buff system here."
	elseif ns.mode == "standby" then
		L[1] = "Standing by: " .. OldNames() .. " still loaded, so NgcFarm_Buff does nothing. /ngcbuff switch finishes the switch."
	else
		L[1] = "Starting."
	end
	if m.state == "imported" then
		local from = {}
		for name, v in pairs(m.from or {}) do from[#from + 1] = name .. " " .. tostring(v) end
		table.sort(from)
		L[2] = string.format("Settings imported from %s on %s (%d values).", table.concat(from, " + "),
			date("%Y-%m-%d %H:%M", m.at or 0), m.report and m.report.copied or 0)
		for _, n in ipairs(m.report and m.report.notes or {}) do L[#L + 1] = "  " .. n end
	else
		L[2] = "Nothing imported for this character (ForeverBuff was not loaded at the first start): defaults."
	end
	for _, line in ipairs(ns.Keys.StatusLines()) do L[#L + 1] = line end
	return L
end

-------------------------------------------------------------------------------
--  The switch window, shown once while standing by
-------------------------------------------------------------------------------

local win
local function Window()
	if win then return win end
	win = CreateFrame("Frame", "NgcFarmBuffSwitch", UIParent, "BackdropTemplate")
	win:SetSize(460, 236)
	win:SetPoint("CENTER", 0, 120)
	win:SetFrameStrata("DIALOG")
	win:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
		tile = true, tileSize = 32, edgeSize = 16,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	})
	win:EnableMouse(true)
	win:SetMovable(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	local logo = win:CreateTexture(nil, "ARTWORK")
	logo:SetSize(48, 48)
	logo:SetPoint("TOPLEFT", 16, -14)
	logo:SetTexture(ns.LOGO)
	local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -4)
	title:SetText("Switch to NgcFarm_Buff")
	win.text = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	win.text:SetPoint("TOPLEFT", 16, -72)
	win.text:SetPoint("RIGHT", -16, 0)
	win.text:SetJustifyH("LEFT")
	win.text:SetSpacing(2)
	local go = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
	go:SetSize(170, 24)
	go:SetPoint("BOTTOMLEFT", 16, 16)
	go:SetText("Switch now (reload)")
	go:SetScript("OnClick", function() win:Hide(); M.Switch() end)
	local later = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
	later:SetSize(110, 24)
	later:SetPoint("BOTTOMRIGHT", -16, 16)
	later:SetText("Later")
	later:SetScript("OnClick", function()
		win:Hide()
		ns.Print("Standing by. ForeverBuff keeps working. /ngcbuff switch whenever you are ready.")
	end)
	win.go, win.later = go, later
	if EllesmereUI and EllesmereUI.RegisterSkin then
		EllesmereUI.RegisterSkin(ADDON .. "_Switch", function(S) S.Shell(win); S.Button(go); S.Button(later) end)
	end
	return win
end

function M.ShowWindow()
	local w = Window()
	local m = ns.db.migration
	local imported = m.state == "imported"
	local keys = Keys(M.OLD_BINDING)
	w.text:SetText((imported and "Your ForeverBuff and ngcified settings for this character are imported. "
		or "Nothing was imported for this character. ")
		.. OldNames() .. " is still on, so NgcFarm_Buff stands by and does nothing.\n\n"
		.. "Switch now: " .. (#keys > 0 and ("your key " .. KeyText(keys) .. " moves to NgcFarm_Buff, ") or "")
		.. "the old addons are turned off for this character only (not deleted, settings kept) and the UI reloads.\n"
		.. "Other characters switch at their own first login.")
	w:Show()
end

-------------------------------------------------------------------------------
--  Login
-------------------------------------------------------------------------------

local function CheckKey()
	if not ns.IsActive() then return end
	if not ns.Keys.InitDefaults() then return false end
	local result = M.MoveBinding(false)
	if result == "combat" then return false end
	if #Keys(ns.BINDING) == 0 and not M.keyNoted then
		M.keyNoted = true
		ns.Print("No key is bound to NgcFarm_Buff yet. Bind one: " .. M.HOW_TO_BIND)
	end
	return true
end

function M.OnLogin()
	local m = ns.db.migration
	if M.OldLoaded() then
		ns.mode = "standby"
		ns.Print("|cffffc040Standing by:|r " .. OldNames() .. " is still on, so NgcFarm_Buff does nothing for now. "
			.. "/ngcbuff switch finishes the switch, /ngcbuff status shows what was imported.")
		if not m.prompted then
			m.prompted = time()
			C_Timer.After(3, function() if ns.mode == "standby" and not InCombatLockdown() then M.ShowWindow() end end)
		end
		return
	end
	ns.mode = "active"
	if m.state == "imported" and not m.done then
		m.done = time()
		ns.Print("Switch finished: NgcFarm_Buff is active. ForeverBuff and ForeverBuff_ngcified are no longer needed "
			.. "here; their files and settings are kept.")
	elseif m.state == "fresh" and m.oldInstalled and not m.noted then
		m.noted = time()
		ns.Print("No ForeverBuff settings were imported for this character (ForeverBuff was not loaded). If it had any: "
			.. "turn ForeverBuff on for this character, /reload, then /ngcbuff import.")
	end
	-- Bindings are in place shortly after login; a fight delays the check.
	local waiter = CreateFrame("Frame")
	waiter:RegisterEvent("PLAYER_ENTERING_WORLD")
	waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
	waiter:SetScript("OnEvent", function(self)
		if CheckKey() ~= false then self:UnregisterAllEvents() end
	end)
end
