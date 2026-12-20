local ADDON, ns = ...
-- NgcFarm_Buff: weapon items per hand. Merged from ForeverBuff 0.17.0 by FeuerRabe
-- (WeaponItems.lua, MIT License: see LICENSE) and ForeverBuff_ngcified 1.5.1 (Weapons.lua).
--
-- Per hand two picks, saved per character:
--   item    a sharpening stone, weightstone, oil or (main hand) fishing lure  db.mainItem / offItem
--   poison  a rogue's poison                                                   db.mainPoison / offPoison
-- They stack on one weapon in two enchant slots. What the Forever client offers (Gethe/wow-ui-
-- source, branch forever): C_Item.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand | OffHand)
-- returns a LIST of { hasEnchant, enchantType, timeLeft (ms), charges, enchantID, enchantIconID },
-- enchantType from Enum.ItemEnchantType (Temporary 2, Imbue 3). It does not say which item made
-- an entry, so each pick is checked against the slot its kind fills:
--   1. learned  - a keypress applied the item and exactly one entry appeared or restarted; saved
--                 account-wide in NgcFarmBuffDB.typeOf / .ids (imported from ngcified),
--   2. inferred - the other kind is learned, and they stack, so this one is the other slot,
--   3. assumed  - ForeverBuff's measurement: stones, oils and lures fill Temporary; poisons Imbue
--                 (the slot a shaman's imbue uses; a rogue has none).
-- Learning always wins over 2 and 3. If applying one kind removes the other they do not stack on
-- this client: weapon items are then not applied until /reload, and the chat says why.
-- Observation only happens on events and keypresses; nothing is ever applied from an event.

local W = {}
ns.Weapons = W

local issecretvalue = issecretvalue or function() return false end

W.MAIN = INVSLOT_MAINHAND or 16
W.OFF = INVSLOT_OFFHAND or 17
W.HANDS = { W.MAIN, W.OFF }
W.ITEM_FIELD = { [W.MAIN] = "mainItem", [W.OFF] = "offItem" }
W.POISON_FIELD = { [W.MAIN] = "mainPoison", [W.OFF] = "offPoison" }
W.HAND_NAME = { [W.MAIN] = "Main hand", [W.OFF] = "Off hand" }

W.PENDING_MAX = 10    -- seconds a keypress's item may take to show on the weapon
W.REFRESH_GAIN = 5    -- seconds a timer must grow by to count as restarted
W.MAX_REFUSED = 2     -- refusals of one item on one weapon before it is no longer offered

local TYPE = (Enum and Enum.ItemEnchantType) or {}
local TEMPORARY = TYPE.Temporary or 2
local IMBUE = TYPE.Imbue or 3
local PERMANENT = TYPE.Permanent or 1
W.TYPE_NAME = { [TEMPORARY] = "Temporary", [IMBUE] = "Imbue", [PERMANENT] = "Permanent", [0] = "None" }
local OTHER_TYPE = { [TEMPORARY] = IMBUE, [IMBUE] = TEMPORARY }
-- Slot classes: "poison", and "stone" for every hand item (stone, oil, lure). The names are the
-- ones ngcified saved its learned data under.
local OTHER_CLASS = { poison = "stone", stone = "poison" }
local ASSUMED = { stone = TEMPORARY, poison = IMBUE }

-- Item kinds from Data.lua (ns.WEAPON_ITEMS, ForeverBuff's list checked against Wowhead's Forever
-- database), and which edge a stone needs.
local kindOf = {}
for kind, ids in pairs(ns.WEAPON_ITEMS) do
	for _, id in ipairs(ids) do kindOf[id] = kind end
end
local edgeOf = {}
for _, id in ipairs({ 2862, 2863, 2871, 7964, 12404, 18262, 23122, 287978, 287980 }) do edgeOf[id] = "edged" end
for _, id in ipairs({ 3239, 3240, 3241, 7965, 12643 }) do edgeOf[id] = "blunt" end

local function ItemId(item)
	if type(item) == "number" then return item end
	if type(item) == "string" then return tonumber(item:match("item:(%d+)") or item) end
end
W.ItemId = ItemId

function W.KindOf(item) return kindOf[ItemId(item) or -1] end
local function ClassOf(item)
	local kind = W.KindOf(item)
	if not kind then return nil end
	return kind == "poison" and "poison" or "stone"
end
W.ClassOf = ClassOf

-- Up to ForeverBuff 0.16 a poison was picked as the hand's item; it moves to its own field.
function ns.MovePoisons()
	for hand, field in pairs(W.ITEM_FIELD) do
		local id = ns.db[field]
		if id and kindOf[id] == "poison" then
			local pf = W.POISON_FIELD[hand]
			ns.db[pf] = ns.db[pf] or id
			ns.db[field] = nil
		end
	end
end

-- The pick for a hand: "item" or "poison".
function W.Pick(hand, which)
	local field = (which == "poison" and W.POISON_FIELD or W.ITEM_FIELD)[hand]
	local id = field and ns.db and ns.db[field]
	return type(id) == "number" and id or nil
end

-- The weapon items in the bags the player can use, each listed once, in bag order: poisons when
-- asked for them, otherwise everything else. Lures only for the main hand.
function W.ItemsInBags(hand, poisons)
	local list, seen = {}, {}
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for i = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local id = C_Container.GetContainerItemID(bag, i)
			if id and not seen[id] then
				seen[id] = true
				local kind = kindOf[id]
				if kind and (kind == "poison") == (poisons == true)
					and (hand == W.MAIN or kind ~= "lure") and C_Item.IsUsableItem(id) then
					list[#list + 1] = id
				end
			end
		end
	end
	return list
end

-- Weapon subclasses (Enum.ItemWeaponSubclass, long-standing values).
local WEAPON_CLASS = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
local POLE = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole) or 20
local EDGED = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [15] = true } -- axes, polearm, swords, dagger
local BLUNT = { [4] = true, [5] = true, [10] = true }                                     -- maces, staff
local NEVER = { [2] = true, [3] = true, [16] = true, [18] = true, [19] = true }          -- ranged, wand

-- The weapon in a hand: item id and subclass, or nil for an empty hand, a shield or an off-hand item.
function W.WeaponIn(hand)
	local id = GetInventoryItemID("player", hand)
	if not id then return nil end
	local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
	if classID ~= WEAPON_CLASS then return nil end
	return id, subclassID
end

-- Whether the item can go on the hand as equipped now. A lure only on a fishing pole, everything
-- else never on one; a sharpening stone on a blade, a weightstone on a blunt weapon. For a weapon
-- type in neither list (fist weapons) the game decides, and a refusal is noticed.
function W.Fits(item, hand)
	local weapon, sub = W.WeaponIn(hand)
	if not weapon then return false, "no weapon" end
	if W.KindOf(item) == "lure" then
		if sub == POLE then return true end
		return false, "no fishing pole"
	end
	if sub == POLE or NEVER[sub] then return false, "wrong weapon type" end
	local edge = edgeOf[ItemId(item)]
	if edge == "edged" and BLUNT[sub] then return false, "blunt weapon" end
	if edge == "blunt" and EDGED[sub] then return false, "edged weapon" end
	return true
end

-------------------------------------------------------------------------------
--  Reading the weapon
-------------------------------------------------------------------------------

function W.Supported()
	return C_Item and C_Item.GetWeaponEnchantInfo and Enum and Enum.WeaponSlot and true or false
end

-- The temporary effects on a hand: { type, id, icon, left (s or nil), charges } for each
-- Temporary and Imbue entry that has an enchant; nil when the client cannot say.
function W.Effects(hand)
	if not W.Supported() then return nil end
	local slot = (hand == W.OFF) and Enum.WeaponSlot.OffHand or Enum.WeaponSlot.MainHand
	local ok, list = pcall(C_Item.GetWeaponEnchantInfo, slot)
	if not ok or type(list) ~= "table" then return nil end
	local out = {}
	for _, e in ipairs(list) do
		if type(e) == "table" and e.hasEnchant == true and (e.enchantType == TEMPORARY or e.enchantType == IMBUE) then
			local left = e.timeLeft
			out[#out + 1] = {
				type = e.enchantType,
				id = (not issecretvalue(e.enchantID)) and e.enchantID or nil,
				icon = e.enchantIconID,
				left = (left ~= nil and not issecretvalue(left)) and left / 1000 or nil,
				charges = e.charges,
			}
		end
	end
	return out
end

local function Learned() return ns.acct or {} end

-- The enchant type a slot class fills, and how it is known: "learned", "inferred" or "assumed".
function W.TypeOf(class)
	local L = Learned()
	local t = L.typeOf and L.typeOf[class]
	if t then return t, "learned" end
	local other = L.typeOf and L.typeOf[OTHER_CLASS[class]]
	if other and OTHER_TYPE[other] then return OTHER_TYPE[other], "inferred" end
	return ASSUMED[class], "assumed"
end

local function IdClass(id)
	local L = Learned()
	return id and L.ids and L.ids[id] or nil
end

-- Whether a slot class is on the hand: "present", seconds left (or nil); "missing"; nil (no API).
function W.State(hand, class)
	local fx = W.Effects(hand)
	if not fx then return nil end
	for _, e in ipairs(fx) do
		if IdClass(e.id) == class then return "present", e.left end
	end
	local t = W.TypeOf(class)
	for _, e in ipairs(fx) do
		if e.type == t and IdClass(e.id) ~= OTHER_CLASS[class] then return "present", e.left end
	end
	return "missing"
end

-------------------------------------------------------------------------------
--  What is due
-------------------------------------------------------------------------------

local pending = {}   -- [hand] = { class, item, at, weapon, before = { [type] = effect } }
local refused = {}   -- [hand] = { weapon, item, count, msg }
W.noStack = nil      -- text once seen that the two kinds replace each other
W.last = {}          -- [hand] = what the last observation found, for /ngcbuff weapons

function W.Pending(hand) return pending[hand] end

local function Refused(hand, item)
	local r = refused[hand]
	return r and r.item == item and r.weapon == GetInventoryItemID("player", hand) and r.count >= W.MAX_REFUSED
end

-- Whether the item should go on the hand now. Returns true and the seconds left (nil = missing),
-- or false and why not. absent: the same question for an item NOT in the bags (would be due if it
-- were there), for the reminder's "not in bags" state.
function W.Due(hand, item, minLeft, absent)
	item = ItemId(item)
	local class = item and ClassOf(item)
	if not class then return false, "not a weapon item" end
	local fits, why = W.Fits(item, hand)
	if not fits then return false, why end
	if absent then
		if C_Item.GetItemCount(item) > 0 then return false, "in bags" end
	else
		if C_Item.GetItemCount(item) == 0 then return false, "not in bags" end
		if not C_Item.IsUsableItem(item) then return false, "not usable" end
	end
	if class == "stone" and W.noStack and W.Pick(hand, "poison") then return false, "does not stack with the poison here" end
	if Refused(hand, item) then return false, "refused by the game" end
	local p = pending[hand]
	if p and p.class == class then return false, "being applied" end
	local state, left = W.State(hand, class)
	if state == nil then
		-- No per-slot API: ForeverBuff's own reading (any enchant of the assumed type).
		local has, l = ns.WeaponState(hand, W.TYPE_NAME[ASSUMED[class]])
		state, left = has and "present" or "missing", l
	end
	if state == "missing" then return true, nil end
	minLeft = tonumber(minLeft) or 0
	if minLeft > 0 and left and left < minLeft then return true, left end
	return false, "active"
end

-- For the warning and the planner: the pick of this hand ("item" or "poison") if due now.
function ns.WeaponItemDue(hand, minLeft, which)
	local id = W.Pick(hand, which)
	if not id then return nil end
	local due, left = W.Due(hand, id, minLeft)
	if due then return id, left end
end

-- The pick of this hand when it would be due but is not in the bags: shown as "not in bags",
-- never replaced by another item.
function ns.WeaponItemShort(hand, minLeft, which)
	local id = W.Pick(hand, which)
	if not id then return nil end
	local due, left = W.Due(hand, id, minLeft, true)
	if due then return id, left end
end

-- The weapon items of the hand's "item" pick (stones, weightstones, oils, lures; no poisons) in
-- the bags that fit the weapon in that hand now.
function W.FittingItems(hand)
	local out = {}
	for _, id in ipairs(W.ItemsInBags(hand, false)) do
		if W.Fits(id, hand) then out[#out + 1] = id end
	end
	return out
end

-------------------------------------------------------------------------------
--  Learning from a keypress
-------------------------------------------------------------------------------

local function Snapshot(hand)
	local before = {}
	for _, e in ipairs(W.Effects(hand) or {}) do before[e.type] = e end
	return before
end

-- A keypress put this weapon item on the button for this hand.
function W.NoteApply(hand, item)
	item = ItemId(item)
	local class = item and ClassOf(item)
	if not (class and W.Supported()) then return end
	pending[hand] = { class = class, item = item, at = GetTime(), weapon = GetInventoryItemID("player", hand),
		before = Snapshot(hand) }
end

local function Learn(hand, p, e, removed)
	local L = ns.acct
	if not L then return end
	L.typeOf = L.typeOf or {}
	L.ids = L.ids or {}
	local other = OTHER_CLASS[p.class]
	local name = C_Item.GetItemNameByID(p.item) or ("item " .. p.item)
	local clash
	if L.typeOf[other] == e.type then
		clash = string.format("%s went into the %s slot, where the %s was", name, W.TYPE_NAME[e.type] or e.type,
			other == "stone" and "weapon item" or other)
	end
	for _, r in ipairs(removed) do
		if IdClass(r.id) == other or (L.typeOf[other] and r.type == L.typeOf[other]) then
			clash = string.format("applying %s removed the %s", name, other == "stone" and "weapon item" or other)
		end
	end
	L.typeOf[p.class] = e.type
	if e.id then L.ids[e.id] = p.class end
	W.last[hand] = string.format("%s -> %s (enchant %s)", p.class == "stone" and "item" or p.class,
		W.TYPE_NAME[e.type] or tostring(e.type), tostring(e.id))
	if clash and not W.noStack then
		W.noStack = clash
		ns.Print("|cffff6040Poison and weapon item do not stack here:|r " .. clash
			.. ". Weapon items are not applied next to a poison until /reload. /ngcbuff weapons shows details.")
		ns.RefreshOptions()
	end
end

-- Looks at the hand after a keypress applied something. Learns once exactly one effect appeared
-- or restarted; gives up after PENDING_MAX seconds.
function W.Observe(hand)
	local p = pending[hand]
	if not p then return end
	local now = GetTime()
	if GetInventoryItemID("player", hand) ~= p.weapon then
		pending[hand] = nil
		W.last[hand] = "weapon changed before the effect showed"
		return
	end
	local fx = W.Effects(hand) or {}
	local elapsed = now - p.at
	local changed, removed, present = {}, {}, {}
	for _, e in ipairs(fx) do
		present[e.type] = true
		local b = p.before[e.type]
		if not b or b.id ~= e.id or (e.left and b.left and e.left > b.left - elapsed + W.REFRESH_GAIN)
			or (e.left and not b.left) then
			changed[#changed + 1] = e
		end
	end
	for t, b in pairs(p.before) do
		if not present[t] and not (b.left and b.left - elapsed < 2) then removed[#removed + 1] = b end
	end
	if #changed == 1 then
		pending[hand] = nil
		Learn(hand, p, changed[1], removed)
	elseif #changed > 1 then
		pending[hand] = nil
		W.last[hand] = "two effects changed at once: nothing learned"
	elseif elapsed > W.PENDING_MAX then
		pending[hand] = nil
		W.last[hand] = string.format("%s: no change on the weapon within %d s (not confirmed)",
			p.class == "stone" and "item" or p.class, W.PENDING_MAX)
	end
end

function W.ObserveAll()
	for _, hand in ipairs(W.HANDS) do W.Observe(hand) end
end

-- Errors that say "not now" rather than "not on this weapon".
local TRANSIENT = {}
for _, key in ipairs({ "SPELL_FAILED_MOVING", "SPELL_FAILED_NOT_STANDING", "SPELL_FAILED_SPELL_IN_PROGRESS",
	"ERR_SPELL_COOLDOWN", "ERR_ITEM_COOLDOWN", "SPELL_FAILED_ITEM_NOT_READY", "SPELL_FAILED_STUNNED",
	"SPELL_FAILED_SILENCED", "SPELL_FAILED_INTERRUPTED", "ERR_NOT_IN_COMBAT", "SPELL_FAILED_AFFECTING_COMBAT" }) do
	local text = rawget(_G, key)
	if type(text) == "string" then TRANSIENT[text] = true end
end

-- The game did not apply the item: no learning. A refusal that is not just "not now" counts;
-- after MAX_REFUSED of them on the same weapon the item is not offered again for it.
local function Failed(msg, counts, spellID)
	local now = GetTime()
	for hand, p in pairs(pending) do
		local _, itemSpell = C_Item.GetItemSpell(p.item)
		if now - p.at <= W.PENDING_MAX and not (spellID and itemSpell and spellID ~= itemSpell) then
			pending[hand] = nil
			W.last[hand] = string.format("%s not applied: %s", p.class == "stone" and "item" or p.class, tostring(msg))
			if counts and not TRANSIENT[msg] then
				local r = refused[hand]
				if not (r and r.item == p.item and r.weapon == p.weapon) then
					r = { item = p.item, weapon = p.weapon, count = 0 }
					refused[hand] = r
				end
				r.count = r.count + 1
				r.msg = msg
				if r.count >= W.MAX_REFUSED then
					ns.Notice(string.format("%s: %s was refused %d times (%s). Not offered again for this weapon.",
						W.HAND_NAME[hand], C_Item.GetItemNameByID(p.item) or p.item, r.count, tostring(msg)))
				end
			end
		end
	end
end

function W.Reset()
	wipe(pending)
	wipe(refused)
	W.last = {}
	W.noStack = nil
end

function W.ForgetLearned()
	if ns.acct then ns.acct.typeOf, ns.acct.ids = {}, {} end
	W.Reset()
end

-------------------------------------------------------------------------------
--  Diagnostics
-------------------------------------------------------------------------------

local function TooltipLines(hand)
	local out = {}
	if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return out end
	local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", hand)
	if not (ok and data and data.lines) then return out end
	for _, line in ipairs(data.lines) do
		local text = line.leftText
		if type(text) == "string" and not issecretvalue(text) and text:find("%(%d+") then out[#out + 1] = text end
	end
	return out
end

function W.DiagLines()
	local L = {}
	local function add(s) L[#L + 1] = s end
	if not W.Supported() then
		add("Weapon effects: this client has no C_Item.GetWeaponEnchantInfo; ForeverBuff's own reading is used.")
	end
	local function typeText(class)
		local t, how = W.TypeOf(class)
		return string.format("%s (%s)", W.TYPE_NAME[t] or tostring(t), how)
	end
	add(string.format("Enchant slots: poison -> %s, weapon item -> %s.%s", typeText("poison"), typeText("stone"),
		W.noStack and (" |cffff6040No stacking: " .. W.noStack .. "|r") or ""))
	local minLeft = ns.db and ns.db.minLeft or 0
	for _, hand in ipairs(W.HANDS) do
		local weapon, sub = W.WeaponIn(hand)
		add(string.format("%s: weapon %s (subclass %s)", W.HAND_NAME[hand], tostring(weapon or "none"), tostring(sub)))
		for _, e in ipairs(W.Effects(hand) or {}) do
			add(string.format("    %s: enchant %s, icon %s, %s s, charges %s, learned as %s", W.TYPE_NAME[e.type] or e.type,
				tostring(e.id), tostring(e.icon), e.left and string.format("%.0f", e.left) or "?", tostring(e.charges),
				tostring(IdClass(e.id) or "-")))
		end
		for _, which in ipairs({ "item", "poison" }) do
			local item = W.Pick(hand, which)
			local class = which == "poison" and "poison" or "stone"
			local state, left = W.State(hand, class)
			local due, why = false, "none set"
			if item then due, why = W.Due(hand, item, minLeft) end
			add(string.format("    %s %s: %s%s, %s", which, item and (C_Item.GetItemNameByID(item) or item) or "-",
				tostring(state), left and string.format(" %.0f s", left) or "", due and "due" or ("not due: " .. tostring(why))))
		end
		for _, t in ipairs(TooltipLines(hand)) do add("    tooltip: " .. t) end
		if pending[hand] then add(string.format("    waiting for the %s to show (%.0f s)", pending[hand].class, GetTime() - pending[hand].at)) end
		if W.last[hand] then add("    last: " .. W.last[hand]) end
	end
	return L
end

-------------------------------------------------------------------------------
--  Events: only observation, never an action
-------------------------------------------------------------------------------

local f = CreateFrame("Frame")
for _, e in ipairs({ "WEAPON_ENCHANT_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "UI_ERROR_MESSAGE" }) do
	pcall(f.RegisterEvent, f, e)
end
for _, e in ipairs({ "UNIT_INVENTORY_CHANGED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do
	pcall(f.RegisterUnitEvent, f, e, "player")
end
f:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
	if not next(pending) then return end
	if event == "UI_ERROR_MESSAGE" then
		local now, recent = GetTime(), false
		for _, p in pairs(pending) do if now - p.at <= 1.5 then recent = true end end
		if recent then Failed(type(arg2) == "string" and arg2 or tostring(arg1), true) end
	elseif event == "UNIT_SPELLCAST_FAILED" then
		if arg1 == "player" then Failed("cast failed", true, arg3) end
	elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
		if arg1 == "player" then Failed("interrupted", false, arg3) end
	else
		W.ObserveAll()
	end
end)
