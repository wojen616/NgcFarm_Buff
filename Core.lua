local ADDON, ns = ...

-- NgcFarm_Buff: one keybind for the next missing buff, weapon item or meal, as one system.
--
-- Built from ForeverBuff 0.17.0 by FeuerRabe (MIT, see LICENSE) and the local extension
-- ForeverBuff_ngcified 1.5.1, merged into one namespace. Nothing here hooks or calls another
-- addon: the old cast button, warning and options are not touched. Who does what:
--
--   Data.lua, Custom.lua  buff seed list and per-account extra spells        (ForeverBuff)
--   Scan.lua              spellbook, auras, weapon enchants, buff picking   (ForeverBuff)
--   Food.lua              buff food                                          (ForeverBuff)
--   Weapons.lua           weapon items and poisons per hand, enchant slots   (both, merged)
--   Recovery.lua          recovery food at low health / with a modifier      (ngcified)
--   Stealth.lua           Stealth before actions and during meals            (ngcified)
--   Reach.lua             whether a group member can be buffed from here     (ngcified)
--   Priority.lua          order of recovery food, buff food, weapon buffs    (ngcified)
--   Planner.lua           THE choice of the next action, for button and warning alike
--   Button.lua            the secure button and its keybinding
--   Warning.lua           the reminder on screen
--   Migration.lua         one-time import, standing by next to the old addons, keybinding
--   Options.lua           the settings window; Module.lua: NgcFarm page and shortcut

ns.NAME = "NgcFarm_Buff"
local PREFIX = "|cffd9a06bNgcFarm|r |cffe8b46eBuff|r: "
ns.ICON = "Interface\\AddOns\\NgcFarm_Buff\\Media\\buff"
ns.LOGO = "Interface\\AddOns\\NgcFarm_Buff\\Media\\buff_logo"

-- Per character, like both old addons. Tables are copied, never shared.
ns.DEFAULTS = {
	enabled = true,
	minLeft = 60,          -- seconds below which a buff, weapon item or Well Fed counts as stale
	remind = true,         -- show the warning at all
	hideResting = false,
	hideMounted = false,
	warnScale = 1,
	iconsOnly = false,
	lockWarning = false,
	buffTarget = false,    -- also buff a targeted friendly player outside the group
	thank = false,         -- /thank a player outside the group who buffs you
	groupFrom = 0,         -- group version of a buff once this many members lack it, 0 = never
	minimap = {},          -- LibDBIcon's record (position, hide)
	disabled = {},         -- [buff key] = true
	target = {},           -- [buff key] = "any" | "mana" | "self" | "mainhand" | "offhand" | "bothhands"
	custom = {},           -- extra spell ids added in the options or with /ngcbuff add
	order = {},            -- buff keys in the cast order set in the options
	watch = {},            -- aura ids only the warning watches
	-- food, mainItem, offItem, mainPoison, offPoison: item ids, unset = none
	-- warnPos: { point, relativePoint, x, y }
	stealthFirst = false,      -- Stealth before poisons, stones and buffs, after starting to eat
	hideUnreachable = false,   -- leave group members out of reach out of the warning
	recoveryFood = false,      -- eat recovery food with the keybind
	recoveryThreshold = 50,    -- percent of health below which a recovery meal may start
	recoveryModifier = "SHIFT", -- held with the key: eat recovery food now (health is hidden on Forever)
	priorityWorld = { "recovery", "food", "weapon", "stone" },
	priorityInstance = { "recovery", "weapon", "stone", "food" },
	separatePriority = true,
	skipFoodInstance = false,
	-- migration: { state = "imported" | "fresh", at, from = {...}, report = {...} }  (Migration.lua)
}

function ns.Copy(v)
	if type(v) ~= "table" then return v end
	local t = {}
	for k, x in pairs(v) do t[k] = ns.Copy(x) end
	return t
end

function ns.FillDefaults(db)
	for k, v in pairs(ns.DEFAULTS) do
		if db[k] == nil then db[k] = ns.Copy(v) end
	end
end

function ns.Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end

-- Notices a keypress can repeat, rate limited to keep the chat readable.
local lastSaid, lastMsg = 0, nil
function ns.Notice(msg)
	local now = GetTime()
	if now - lastSaid < 3 and msg == lastMsg then return end
	if now - lastSaid < 1 then return end
	lastSaid, lastMsg = now, msg
	ns.Print(msg)
end

function ns.Nothing() ns.Notice("Nothing to buff.") end
function ns.StandStill(recovery)
	ns.Notice(recovery and "Stand still to eat recovery food." or "Stand still to eat your buff food.")
end
function ns.Paused()
	ns.Notice("Paused: during a PvP match or a boss encounter Blizzard hides buffs from addons.")
end

-- "active": this addon acts and warns. "standby": ForeverBuff is loaded too, so this addon does
-- nothing at all until the switch is finished (Migration.lua). "waiting": before login.
ns.mode = "waiting"
function ns.IsActive() return ns.mode == "active" end

function ns.RefreshOptions() end   -- replaced by Options.lua
function ns.RefreshMinimap() end   -- replaced by Minimap.lua
function ns.UpdateWarning() end    -- replaced by Warning.lua

-------------------------------------------------------------------------------
--  Settings
-------------------------------------------------------------------------------

function ns.Rebuild()
	local n = ns.Resolve()
	ns.RefreshMinimap()
	ns.RefreshOptions()
	ns.UpdateWarning()
	return n
end

function ns.SetEnabled(on)
	ns.db.enabled = on and true or false
	ns.RefreshMinimap()
	ns.RefreshOptions()
	ns.UpdateWarning()
	ns.Print(ns.db.enabled and "Enabled." or "Disabled.")
end

-- One threshold for the warning and the keybind: what the warning names, the key renews.
function ns.SetThreshold(sec)
	ns.db.minLeft = sec
	if sec > 0 then
		ns.Print(string.format("Buffs count as stale below %ds. The warning names them, the keybind renews them.", sec))
	else
		ns.Print("Renewing off. Only buffs that are missing outright are cast and warned about.")
	end
	ns.UpdateWarning()
	ns.RefreshOptions()
end

function ns.SetOption(key, on)
	ns.db[key] = on and true or false
	if key == "stealthFirst" then ns.Stealth.Reset() end
	ns.RefreshOptions()
	ns.UpdateWarning()
end

function ns.SetRecoveryThreshold(pct)
	local R = ns.Recovery
	pct = tonumber(pct)
	if not pct then return end
	pct = math.floor(pct / R.STEP + 0.5) * R.STEP
	ns.db.recoveryThreshold = math.max(R.MIN_THRESHOLD, math.min(R.MAX_THRESHOLD, pct))
	ns.RefreshOptions()
end

function ns.SetRecoveryModifier(m)
	if not ns.Recovery.MODIFIER_LABEL[m] then return end
	ns.db.recoveryModifier = m
	ns.RefreshOptions()
end

-- field: "food", "mainItem", "offItem", "mainPoison", "offPoison". 0 or nil = none.
function ns.SetItem(field, id)
	ns.db[field] = (type(id) == "number" and id ~= 0) and id or nil
	ns.RefreshOptions()
	ns.UpdateWarning()
end

function ns.ResetSettings()
	local keep = ns.db.migration
	wipe(ns.db)
	ns.FillDefaults(ns.db)
	ns.db.migration = keep   -- a reset never brings back the one-time import
	ns.Stealth.Reset()
	ns.InitMinimap()
	ns.PlaceWarning()
	ns.Rebuild()
	ns.Print("Reset to defaults.")
end

-------------------------------------------------------------------------------
--  Slash commands
-------------------------------------------------------------------------------

function ns.CmdList()
	if #ns.active == 0 then
		ns.Print("No buffs resolved. Tick your buffs in /ngcbuff, or run /ngcbuff scan.")
		return
	end
	ns.Print("Tracked buffs, in cast priority:")
	for i, e in ipairs(ns.active) do
		local name = C_Spell.GetSpellName(e.spell) or "?"
		local state = ns.db.disabled[e.key] and " |cffff4040(off)|r" or ""
		local tag = (e.source ~= "seed") and " |cff909090custom|r" or ""
		DEFAULT_CHAT_FRAME:AddMessage(string.format("  %d. %s |cff909090(%d, %s)|r%s%s", i, name, e.spell, e.target, tag, state))
	end
end

function ns.CmdScan()
	local tracked = {}
	for _, e in ipairs(ns.active) do tracked[e.spell] = true end
	ns.Print("Castable non-harmful spells, ids of every rank in brackets:")
	local _, families = ns.SpellFamilies()
	for _, fam in ipairs(families) do
		local rank = (fam.subName and fam.subName ~= "") and (" " .. fam.subName) or ""
		local mark = tracked[fam.best] and " |cff40ff40tracked|r" or ""
		DEFAULT_CHAT_FRAME:AddMessage(string.format("  %s%s |cff909090(%s)|r%s", fam.name, rank, table.concat(fam.ids, ", "), mark))
	end
	ns.Print(#families .. " spells listed. Tick buffs in /ngcbuff, or put their ids into Custom.lua.")
end

local function CmdAdd(arg)
	local id = tonumber(arg)
	if not id then ns.Print("Usage: /ngcbuff add <spellID>") return end
	if not (IsPlayerSpell(id) or IsSpellKnown(id)) then
		ns.Print("You do not know spell " .. id .. ". For a buff from an item or a place, /ngcbuff watch " .. id .. " has the warning name it.")
		return
	end
	for _, existing in ipairs(ns.db.custom) do
		if existing == id then ns.Print("Already tracked.") return end
	end
	ns.db.custom[#ns.db.custom + 1] = id
	ns.Rebuild()
	ns.Print("Added " .. (C_Spell.GetSpellName(id) or id) .. ".")
end

local function CmdRemove(arg)
	local id = tonumber(arg)
	if not id then ns.Print("Usage: /ngcbuff remove <spellID>") return end
	for i, existing in ipairs(ns.db.custom) do
		if existing == id then
			table.remove(ns.db.custom, i)
			ns.Rebuild()
			ns.Print("Removed " .. id .. ".")
			return
		end
	end
	for _, e in ipairs(ns.active) do
		if e.spell == id then
			local off = not ns.db.disabled[e.key]
			ns.db.disabled[e.key] = off or nil
			ns.Rebuild()
			ns.Print((C_Spell.GetSpellName(id) or id) .. (off and " switched off." or " switched on."))
			return
		end
	end
	ns.Print("Not tracked: " .. id)
end

local function CmdWatch(arg)
	local id = tonumber(arg)
	if not id then
		ns.Print("Usage: /ngcbuff watch <spellID>, again to stop.")
		for _, w in ipairs(ns.db.watch) do
			DEFAULT_CHAT_FRAME:AddMessage(string.format("  watching %s |cff909090(%d)|r", C_Spell.GetSpellName(w) or "?", w))
		end
		return
	end
	local name = C_Spell.GetSpellName(id)
	for i, w in ipairs(ns.db.watch) do
		if w == id then
			table.remove(ns.db.watch, i)
			ns.UpdateWarning()
			ns.Print("Stopped watching " .. (name or id) .. ".")
			return
		end
	end
	if not name then ns.Print("No aura with id " .. id .. ".") return end
	ns.db.watch[#ns.db.watch + 1] = id
	ns.UpdateWarning()
	ns.Print("Watching " .. name .. ": the warning names it when it is missing, the keybind cannot apply it.")
end

local HELP = {
	"/ngcbuff                open the options",
	"/ngcbuff on | off       switch buffing on or off",
	"/ngcbuff list           tracked buffs in cast priority",
	"/ngcbuff scan           every castable spell with its id",
	"/ngcbuff add <id>       track an extra spell",
	"/ngcbuff remove <id>    drop a custom spell, or toggle a built-in buff",
	"/ngcbuff watch <id>     warn about a buff from an item or place, again to stop",
	"/ngcbuff rebuff <s>     renew below <s> seconds, 0 = only missing",
	"/ngcbuff warn on | off  show or hide the warning",
	"/ngcbuff stealth on | off  Stealth before poisons, after starting to eat",
	"/ngcbuff reach on | off    hide warnings for unreachable party members",
	"/ngcbuff food [on | off | <percent> | shift | ctrl | alt | none]  recovery food",
	"/ngcbuff weapons [forget]  weapon items and poisons per hand",
	"/ngcbuff diag           what it sees now",
	"/ngcbuff status         switch from ForeverBuff, keybinding",
	"/ngcbuff switch         finish the switch: old addons off for this character, reload",
	"/ngcbuff import         import ForeverBuff settings again (overwrites)",
	"/ngcbuff binding        move ForeverBuff's key to NgcFarm_Buff",
	"/ngcbuff rollback       back to ForeverBuff for this character",
	"/ngcbuff reset          back to defaults",
}

local function Arg(input)
	return string.lower(string.match(input or "", "^%s*%S+%s+(%S+)") or "")
end

local function Cmd(input)
	local cmd = string.lower(string.match(input or "", "^%s*(%S*)") or "")
	local arg = Arg(input)
	if cmd == "" or cmd == "config" or cmd == "options" then
		ns.ToggleOptions()
	elseif cmd == "on" or cmd == "off" then
		ns.SetEnabled(cmd == "on")
	elseif cmd == "list" then
		ns.CmdList()
	elseif cmd == "scan" then
		ns.CmdScan()
	elseif cmd == "add" then
		CmdAdd(arg)
	elseif cmd == "remove" then
		CmdRemove(arg)
	elseif cmd == "watch" then
		CmdWatch(arg)
	elseif cmd == "rebuff" then
		local sec = tonumber(arg)
		if not sec or sec < 0 then ns.Print("Usage: /ngcbuff rebuff <seconds>") return end
		ns.SetThreshold(sec)
	elseif cmd == "warn" then
		local sec = tonumber(arg)
		if arg == "off" then
			ns.db.remind = false
			ns.Print("Warning off. Renewing still follows /ngcbuff rebuff.")
		elseif arg == "on" or arg == "" then
			ns.db.remind = true
			ns.Print("Warning on.")
		elseif sec and sec >= 0 then
			ns.SetThreshold(sec)
		else
			ns.Print("Usage: /ngcbuff warn on | off | <seconds>")
			return
		end
		ns.UpdateWarning()
		ns.RefreshOptions()
	elseif cmd == "stealth" then
		if arg == "on" or arg == "off" then ns.SetOption("stealthFirst", arg == "on") end
		ns.Print("Stealth before poisons, after starting to eat: " .. (ns.db.stealthFirst and "on." or "off."))
	elseif cmd == "reach" then
		if arg == "on" or arg == "off" then ns.SetOption("hideUnreachable", arg == "on") end
		ns.Print("Hide missing buffs for unreachable party members: " .. (ns.db.hideUnreachable and "on." or "off."))
	elseif cmd == "food" then
		if arg == "on" or arg == "off" then
			ns.SetOption("recoveryFood", arg == "on")
		elseif ns.Recovery.MODIFIER_LABEL[string.upper(arg)] then
			ns.SetRecoveryModifier(string.upper(arg))
		elseif tonumber((arg:gsub("%%", ""))) then
			ns.SetRecoveryThreshold(tonumber((arg:gsub("%%", ""))))
		end
		for _, line in ipairs(ns.Recovery.DiagLines()) do ns.Print(line) end
	elseif cmd == "weapons" then
		if arg == "forget" then
			ns.Weapons.ForgetLearned()
			ns.Print("Forgot which enchant slot poisons and weapon items fill; the next application shows it again.")
		end
		ns.WeaponDiag()
	elseif cmd == "diag" then
		ns.Diag()
	elseif cmd == "status" then
		for _, line in ipairs(ns.Migration.StatusLines()) do ns.Print(line) end
	elseif cmd == "switch" then
		ns.Migration.Switch()
	elseif cmd == "import" then
		ns.Migration.ImportAgain(arg == "confirm")
	elseif cmd == "binding" then
		ns.Migration.MoveBinding(true)
	elseif cmd == "rollback" then
		ns.Migration.Rollback(arg == "confirm")
	elseif cmd == "reset" then
		ns.ResetSettings()
	else
		ns.Print("Commands:")
		for _, l in ipairs(HELP) do DEFAULT_CHAT_FRAME:AddMessage("  |cff909090" .. l .. "|r") end
		ns.Print("Bind a key under Key Bindings -> AddOns -> NgcFarm_Buff, then press it out of combat.")
	end
end
ns.Command = Cmd

-- Only a new key in SlashCmdList, never the global itself (taint, see NgcDestroyer 1.3.0).
SLASH_NGCFARMBUFF1, SLASH_NGCFARMBUFF2 = "/ngcbuff", "/ngcfarmbuff"
if SlashCmdList then SlashCmdList.NGCFARMBUFF = Cmd end

-------------------------------------------------------------------------------
--  Diagnostics
-------------------------------------------------------------------------------

function ns.WeaponDiag()
	for _, line in ipairs(ns.Weapons.DiagLines()) do
		DEFAULT_CHAT_FRAME:AddMessage("  |cff909090" .. line .. "|r")
	end
end

function ns.Diag()
	local S = ns.Stealth
	ns.Print(ns.Migration.StatusLines()[1])
	local id = S.KnownSpell()
	ns.Print(string.format("Stealth option %s. Stealth: %s, active: %s.", ns.db.stealthFirst and "on" or "off",
		id and ((C_Spell.GetSpellName(id) or "?") .. " " .. id) or "none", S.IsStealthed() and "yes" or "no"))
	local eating = S.EatingAura()
	local fedOk, fedLeft = ns.WellFedOk()
	local protected, kind = false, nil
	if eating then protected, kind = S.MealProtected(eating) end
	ns.Print("Eating: " .. (eating and string.format("yes (%s %s, %s food)", tostring(eating.name), tostring(eating.spellId), kind) or "no")
		.. string.format(". Food buff: %s%s. Meal protected: %s.", fedOk and "on" or "missing or due",
			fedLeft and string.format(" (%.0f s left)", fedLeft) or "", protected and "yes" or "no"))
	ns.Print(ns.Recovery.DiagLines()[1])
	local P = ns.Priority
	ns.Print(string.format("Context: %s. Priority: %s. Skip buff food here: %s. Buff food due: %s.",
		P.InInstance() and "dungeon/raid" or "outside", table.concat(P.Order(P.Context()), " > "),
		P.SkipFood() and "yes" or "no", tostring(ns.FoodDue(ns.db.minLeft or 0) or "no")))
	local next = ns.Planner.Next()
	ns.Print("Next action: " .. ns.Planner.Describe(next))
	ns.WeaponDiag()
	for _, u in ipairs(ns.Units()) do
		if u ~= "player" then
			local ok, why = ns.Reach.Reachable(u)
			DEFAULT_CHAT_FRAME:AddMessage(string.format("  |cff909090%s: %s|r", UnitName(u) or u, ok and "reachable" or why))
		end
	end
	for i, a in ipairs(S.PlayerAuras()) do
		if i > 20 then break end
		DEFAULT_CHAT_FRAME:AddMessage(string.format("  |cff909090%s (%s) %s s|r", tostring(a.name), tostring(a.spellId),
			a.duration and string.format("%.0f", a.duration) or "?"))
	end
end

-------------------------------------------------------------------------------
--  Startup
-------------------------------------------------------------------------------

local pending
local function QueueRebuild()
	if pending then return end
	pending = true
	C_Timer.After(1, function()
		pending = nil
		ns.Rebuild()
	end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("SPELLS_CHANGED")
f:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		NgcFarmBuffDB = type(NgcFarmBuffDB) == "table" and NgcFarmBuffDB or {}
		ns.acct = NgcFarmBuffDB
		NgcFarmBuffCharDB = type(NgcFarmBuffCharDB) == "table" and NgcFarmBuffCharDB or {}
		ns.db = NgcFarmBuffCharDB
		-- The old addons are optional dependencies, so their saved variables are loaded by now
		-- when they are enabled. The import runs once per character, before any default.
		ns.Migration.OnLoad()
		ns.FillDefaults(ns.db)
		ns.MovePoisons()
		ns.Priority.Order("world")
		ns.Priority.Order("instance")
		ns.PlaceWarning()
	elseif event == "PLAYER_LOGIN" then
		ns.Migration.OnLogin()
		ns.InitMinimap()
		local n = ns.Rebuild()
		if ns.IsActive() then
			ns.Print(n .. " buffs tracked. /ngcbuff opens the options.")
		end
	elseif event == "SPELLS_CHANGED" then
		if ns.db and ns.mode ~= "waiting" then QueueRebuild() end
	end
end)
