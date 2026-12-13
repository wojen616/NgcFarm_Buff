local ADDON, ns = ...
-- NgcFarm_Buff. Derived from ForeverBuff 0.17.0 by FeuerRabe (Scan.lua), MIT License:
-- see LICENSE. Change: ns.Pick takes a filter, so the planner can ask for ordinary buffs and
-- for weapon imbues separately (Planner.lua puts them in their own priority places).

-- Reading a secret value is fine, doing arithmetic on one raises an error.
-- The global only exists on clients that have secret values at all.
local issecretvalue = issecretvalue or function() return false end

local GetTime, wipe, pcall = GetTime, wipe, pcall
local UnitExists, UnitIsUnit, UnitIsConnected = UnitExists, UnitIsUnit, UnitIsConnected
local UnitIsDeadOrGhost, UnitIsVisible, UnitCanAssist = UnitIsDeadOrGhost, UnitIsVisible, UnitCanAssist
local IsInRaid, IsInGroup, GetNumGroupMembers = IsInRaid, IsInGroup, GetNumGroupMembers

-- Entries from ns.SEED (plus custom ones) that this character can actually
-- cast, rebuilt whenever the spellbook changes. Each carries the resolved
-- cast id in .spell.
ns.active = {}

local function ResolveCast(ids)
	for i = 1, #ids do
		local id = ids[i]
		if IsPlayerSpell(id) or IsSpellKnown(id) then return id end
	end
end

-- A spell without range can only land on the caster. Treated as a group buff
-- it would pick a party member, land on the player anyway, and pick the same
-- member again on every press.
local function TargetOf(id)
	local info = C_Spell.GetSpellInfo(id)
	return (info and info.maxRange == 0) and "self" or "any"
end

-- Spells that are castable and friendly but no buff: shapeshift forms, which
-- a second cast leaves again, auto attack and the Skyborne racials. A
-- paladin's auras sit on the same bar but are buffs; cast only while missing,
-- they never toggle off.
local function NotABuff()
	local out = {
		[6603] = true,     -- Attack, in case the check below is missing
		[1259416] = true,  -- Air Walking: a 10 s glide
		[1259705] = true,  -- Read Ley Line: 15 s of regeneration, on cooldown
	}
	if GetNumShapeshiftForms and GetShapeshiftFormInfo and select(2, UnitClass("player")) ~= "PALADIN" then
		for i = 1, GetNumShapeshiftForms() do
			local _, _, _, spellID = GetShapeshiftFormInfo(i)
			if spellID then out[spellID] = true end
		end
	end
	return out
end

-- A spell on a cooldown of a minute or more is an emergency button (Evasion,
-- Barkskin, Ice Block), not a buff to keep up. Classic's buffs have none,
-- Fear Ward's is 30 s. Measured on Forever: Evasion 300000, Find Minerals 0.
local LONG_COOLDOWN = 60000  -- ms
local function LongCooldown(id)
	local ms = GetSpellBaseCooldown and GetSpellBaseCooldown(id)
	return ms ~= nil and not issecretvalue(ms) and ms >= LONG_COOLDOWN
end

-- A spell with a cast time is a heal, a summon, a conjure or a resurrection;
-- every classic buff is instant.
local function HasCastTime(id)
	local info = C_Spell.GetSpellInfo(id)
	local ms = info and info.castTime
	return ms ~= nil and not issecretvalue(ms) and ms > 0
end

local function RankOf(subName)
	return subName and tonumber(subName:match("%d+")) or 0
end

-- The spellbook's castable, non-passive, non-harmful spells, grouped by name.
--
-- Forever keeps classic spell ranks, and every rank is its own spell id and
-- its own spellbook entry. Grouping by name turns them back into one spell:
-- .ids holds every rank, .best the highest one, .subName its rank text as the
-- spellbook shows it ("Rang 2"). Returns the families by name and in
-- spellbook order.
function ns.SpellFamilies()
	local byName, order = {}, {}
	local bank = Enum.SpellBookSpellBank.Player
	local skip = NotABuff()
	local notBuff = {}
	for _, id in ipairs(ns.NOT_BUFFS) do
		local name = C_Spell.GetSpellName(id)
		if name then notBuff[name] = true end
	end

	-- only: a set of names; when given, other spells are left out.
	local function Take(si, only)
		local itemType, actionID, spellID = C_SpellBook.GetSpellBookItemType(si, bank)
		local id = spellID or actionID
		-- The filters are guarded: they exist on this client, but a
		-- missing one must widen the list rather than stop the scan.
		if itemType == Enum.SpellBookItemType.Spell and id and not skip[id]
			and not LongCooldown(id) and not HasCastTime(id)
			and not (C_Spell.IsSpellPassive and C_Spell.IsSpellPassive(id))
			and not (C_Spell.IsSpellHarmful and C_Spell.IsSpellHarmful(id)) then
			local info = C_SpellBook.GetSpellBookItemInfo and C_SpellBook.GetSpellBookItemInfo(si, bank)
			local name = (info and info.name) or C_Spell.GetSpellName(id)
			if name and not notBuff[name] and (not only or only[name]) then
				local fam = byName[name]
				if not fam then
					fam = { name = name, ids = {} }
					byName[name] = fam
					order[#order + 1] = fam
				end
				fam.ids[#fam.ids + 1] = id
				local subName = info and info.subName
				local rank = RankOf(subName)
				if not fam.best or rank >= fam.rank then
					fam.best, fam.rank, fam.subName = id, rank, subName
				end
			end
		end
	end

	for li = 1, C_SpellBook.GetNumSpellBookSkillLines() do
		local line = C_SpellBook.GetSpellBookSkillLineInfo(li)
		if line and not line.shouldHide and line.itemIndexOffset and line.numSpellBookItems then
			for si = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
				Take(si)
			end
		end
	end

	-- Profession spells such as Find Herbs sit outside the skill lines, at each
	-- profession's own offset; Blizzard's profession frame reads them the same
	-- way. GetProfessions leaves gaps for professions not learned. Only the
	-- tracking spells are kept, see ns.PROFESSION_BUFFS.
	if GetProfessions and GetProfessionInfo then
		local only = {}
		for _, id in ipairs(ns.PROFESSION_BUFFS) do
			local name = C_Spell.GetSpellName(id)
			if name then only[name] = true end
		end
		for _, index in pairs({ GetProfessions() }) do
			local _, _, _, _, numSpells, offset = GetProfessionInfo(index)
			if numSpells and offset then
				for si = offset + 1, offset + numSpells do Take(si, only) end
			end
		end
	end
	return byName, order
end

-- Rebuilds ns.active. Entries whose cast spell is unknown drop out silently:
-- the seed list is a guess at Forever's spell ids, so misses are expected.
--
-- Each entry records where it came from in .source, which decides what
-- unticking it in the options means: "seed" (Data.lua) and "file"
-- (Custom.lua) are switched off, "user" (/fb add, the options dialog) is
-- dropped from the list.
function ns.Resolve()
	wipe(ns.active)
	local class = select(2, UnitClass("player"))
	local families = ns.SpellFamilies()
	local seen = {}

	-- Names of every member of the exclusive set a spell name belongs to, and
	-- the names whose set is cast on the player only.
	local setOf, selfOnly = {}, {}
	for _, set in ipairs(ns.EXCLUSIVE or {}) do
		local names = {}
		for _, id in ipairs(set) do
			local name = C_Spell.GetSpellName(id)
			if name then
				names[#names + 1] = name
				setOf[name] = names
				selfOnly[name] = set.self
			end
		end
	end

	-- The names an entry's own auras go by: its cast spell plus whatever else
	-- the seed lists for it, such as the Greater Blessing or the other armors.
	local function OwnNames(name, auras)
		local names, have = { name }, { [name] = true }
		for _, a in ipairs(auras) do
			local n = C_Spell.GetSpellName(a)
			if n and not have[n] then
				have[n] = true
				names[#names + 1] = n
			end
		end
		return names
	end

	-- Whatever rank an entry names, it casts the best rank the player knows,
	-- and counts any known rank's aura as the buff being there. .auraNames lets
	-- the aura check go by name as well, which also catches a higher rank that
	-- someone else cast. A spell listed twice keeps its first entry.
	--
	-- In an exclusive set the first ticked member is the one the user wants: it
	-- goes by its own names, so another member on the target does not count
	-- and gets replaced. Every member below it lists the whole set, which is
	-- what keeps two ticked members from being recast in turn.
	local claimed = {}
	local function Add(id, key, target, auras, source)
		local name = C_Spell.GetSpellName(id)
		if not name or seen[name] then return end
		seen[name] = true
		local fam = families[name]
		local list = {}
		for _, a in ipairs(auras) do list[#list + 1] = a end
		if fam then
			for _, a in ipairs(fam.ids) do list[#list + 1] = a end
		end
		-- A buff that can go on others ("any"/"mana" by nature) has an "Only on self" tick in the
		-- options (1.8.0; 1.7.0 showed it inverted as "party"): db.partyOff[key] = true, cast on
		-- the player only. Unticked by default. A choice of
		-- "self" made earlier with the target button is the same thing and moves over to it.
		local partyCapable = target == "any" or target == "mana"
		local chosen = ns.db.target[key]
		if partyCapable and chosen == "self" then
			ns.db.partyOff[key] = true
			ns.db.target[key] = nil
			chosen = nil
		end
		local party = partyCapable and not ns.db.partyOff[key]
		local set, names = setOf[name], { name }
		if set and (claimed[set] or ns.db.disabled[key] ~= nil) then
			names = set
		elseif set then
			claimed[set] = true
			names = OwnNames(name, auras)
		end
		ns.active[#ns.active + 1] = {
			key = key, spell = fam and fam.best or id, auras = list,
			auraName = name, auraNames = names,
			rank = fam and fam.subName,
			target = (partyCapable and not party) and "self" or chosen or target,
			partyCapable = partyCapable, party = party, groupTarget = chosen or target,
			source = source,
		}
	end

	-- Everything is queued first and added in the order set in the options,
	-- since the order also decides which member of an exclusive set wins.
	local queue = {}
	local function Queue(id, key, target, auras, source)
		queue[#queue + 1] = { id = id, key = key, target = target, auras = auras, source = source }
	end

	for i = 1, #ns.SEED do
		local e = ns.SEED[i]
		if e.class == nil or e.class == class then
			local spell = ResolveCast(e.ids)
			if spell then Queue(spell, e.key, e.target, e.auras, "seed") end
		end
	end

	-- The cast spell doubles as the aura to look for, which holds for ordinary
	-- self and friendly buffs; ns.OTHER_AURAS lists the exceptions.
	local otherOf = {}
	for id, auras in pairs(ns.OTHER_AURAS or {}) do
		local name = C_Spell.GetSpellName(id)
		if name then otherOf[name] = auras end
	end
	local function AddCustom(id, source)
		if IsPlayerSpell(id) or IsSpellKnown(id) then
			local name = C_Spell.GetSpellName(id)
			local other = otherOf[name]
			local target = (selfOnly[name] or other) and "self" or TargetOf(id)
			Queue(id, "custom" .. id, target, other or { id }, source)
		end
	end
	for _, id in ipairs(ns.CUSTOM or {}) do AddCustom(id, "file") end
	for _, id in ipairs(ns.db.custom) do AddCustom(id, "user") end

	-- Moved entries first, in their saved order; the rest keeps its own order
	-- after them, which is all of them until something has been moved.
	local pos = {}
	for i, key in ipairs(ns.db.order) do pos[key] = i end
	for i, q in ipairs(queue) do q.i = i end
	table.sort(queue, function(a, b)
		local pa, pb = pos[a.key] or math.huge, pos[b.key] or math.huge
		if pa ~= pb then return pa < pb end
		return a.i < b.i
	end)
	for _, q in ipairs(queue) do Add(q.id, q.key, q.target, q.auras, q.source) end

	return #ns.active
end

-- Group roster, player first. Rebuilt per keypress: cheap enough at raid size
-- and always correct after a join or leave.
local units = {}
function ns.Units()
	wipe(units)
	units[1] = "player"
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			local u = "raid" .. i
			if not UnitIsUnit(u, "player") then units[#units + 1] = u end
		end
	elseif IsInGroup() then
		for i = 1, GetNumGroupMembers() - 1 do
			units[#units + 1] = "party" .. i
		end
	end
	-- A friendly player outside the group in the target, when wanted.
	if ns.db.buffTarget and UnitIsPlayer("target") and not UnitIsUnit("target", "player")
		and not UnitInParty("target") and not UnitInRaid("target") then
		units[#units + 1] = "target"
	end
	return units
end

-- Whether a unit has a mana bar, for buffs only worth it there (Divine
-- Spirit, Arcane Intellect). Druids count in any form, in case their mana is
-- not reported while shapeshifted; an unreadable value counts as mana.
function ns.UsesMana(unit)
	if select(2, UnitClass(unit)) == "DRUID" then return true end
	local max = UnitPowerMax(unit, Enum.PowerType.Mana)
	return issecretvalue(max) or max > 0
end

function ns.UnitOk(unit)
	return UnitExists(unit) and UnitIsConnected(unit) and not UnitIsDeadOrGhost(unit)
		and UnitIsVisible(unit) and UnitCanAssist("player", unit)
end
local UnitOk = ns.UnitOk

-- Presence and remaining seconds of one aura record, as ns.AuraState returns
-- them.
local function Examine(data)
	if issecretvalue(data) then return true, nil end
	local dur, exp = data.duration, data.expirationTime
	if dur and exp and not issecretvalue(dur) and not issecretvalue(exp) then
		if dur > 0 then return true, exp - GetTime() end
		return true, math.huge
	end
	return true, nil
end

-- Reports whether the unit has one of the auras, by id or by name, and how
-- long it still has.
--
-- Presence is always readable: a non-nil result means the aura is there even
-- when every field on it is a secret value. The remaining time is not, so it
-- comes back as nil whenever the client will not hand out a usable timer, and
-- callers must read that as "unknown" rather than "expired". A permanent aura
-- reports math.huge, which keeps every "is it running out" test false without
-- a special case.
--
-- Whether one of the names is the player's active tracking (Find Herbs, a
-- hunter's track) in the minimap's tracking list. Classic shows tracking as an
-- aura; should Forever only list it there, this still sees it.
local function Tracking(names)
	if not (C_Minimap and C_Minimap.GetNumTrackingTypes) then return false end
	for i = 1, C_Minimap.GetNumTrackingTypes() do
		local info = C_Minimap.GetTrackingInfo(i)
		if info and info.active then
			for j = 1, #names do
				if info.name == names[j] then return true end
			end
		end
	end
	return false
end

-- While an addon restriction is active - combat, a boss encounter, a keystone
-- dungeon, or a running PvP match such as a battleground - every aura is a
-- secret, and the lookups below return nothing for it. Every buff would look
-- missing then, so the reminder and the keybind pause instead.
local RESTRICTIONS = Enum.AddOnRestrictionType and {
	Enum.AddOnRestrictionType.Combat, Enum.AddOnRestrictionType.Encounter,
	Enum.AddOnRestrictionType.ChallengeMode, Enum.AddOnRestrictionType.PvPMatch,
} or {}
function ns.AurasHidden()
	if not (C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive) then return false end
	for _, kind in ipairs(RESTRICTIONS) do
		if C_RestrictedActions.IsAddOnRestrictionActive(kind) then return true end
	end
	return false
end

-- The names catch ranks the ids do not list, such as a higher rank a group
-- member got from another player, and the other members of an exclusive set.
function ns.AuraState(unit, auras, names)
	for i = 1, #auras do
		local id = auras[i]
		local ok, data
		if UnitIsUnit(unit, "player") then
			ok, data = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
		else
			ok, data = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, id)
		end
		if ok and data ~= nil then return Examine(data) end
	end
	for i = 1, #(names or {}) do
		local ok, data = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, names[i], "HELPFUL")
		if ok and data ~= nil then return Examine(data) end
	end
	if names and UnitIsUnit(unit, "player") and Tracking(names) then return true, math.huge end
	return false, nil
end

-- minLeft (seconds) triggers an early rebuff, but only when the timer happens
-- to be readable -- an unreadable one counts as "still fine" rather than
-- recasting the buff on every keypress.
local function HasAura(unit, e, minLeft)
	local present, left = ns.AuraState(unit, e.auras, e.auraNames)
	if not present then return false end
	if minLeft > 0 and left and left < minLeft then return false end
	return true
end

-- Weapon buffs are temporary weapon enchants, not auras: C_UnitAuras never
-- sees them, however they were added. GetWeaponEnchantInfo is the only way,
-- and it reports the remaining time in milliseconds.
-- Blizzard's constants, with their long-standing values as a fallback.
ns.MAIN_HAND = INVSLOT_MAINHAND or 16
ns.OFF_HAND = INVSLOT_OFFHAND or 17
local WEAPON_CLASS = (Enum.ItemClass and Enum.ItemClass.Weapon) or 2
local FISHING_POLE = (Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole) or 20

ns.WEAPON_SLOTS = {
	mainhand = { ns.MAIN_HAND },
	offhand = { ns.OFF_HAND },
	bothhands = { ns.MAIN_HAND, ns.OFF_HAND },
}

-- "weapon", "pole" for a fishing pole, or nil for an empty slot, a shield or
-- an off-hand trinket.
local function WeaponIn(slot)
	local id = GetInventoryItemID("player", slot)
	if not id then return nil end
	if not C_Item.GetItemInfoInstant then return "weapon" end
	local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
	if classID ~= WEAPON_CLASS then return nil end
	return subclassID == FISHING_POLE and "pole" or "weapon"
end

-- An empty slot, or one holding a shield or an off-hand trinket, can never
-- take an imbue; without this the buff would count as missing forever. A
-- fishing pole is no place for an imbue or a stone either, only for a lure.
function ns.SlotHoldsWeapon(slot)
	return WeaponIn(slot) == "weapon"
end

function ns.SlotHoldsPole(slot)
	return WeaponIn(slot) == "pole"
end

-- Last-resort reading of a temporary enchant: the weapon tooltip shows it
-- with its time left, e.g. "Felsbeißer 1 (47 Min.)", even where no API
-- reports it. The line is matched against the client's own localised format
-- strings for it, which keeps this working in every language.
--
-- Those strings may carry a plural token such as "|4hour:hrs;". Each is turned
-- into one pattern per form, since a single loose pattern for the hours line
-- would also match a minutes line and read 47 minutes as 47 hours.
--
-- Placeholders can be positional: the German client has "%1$s (%2$d Min.)",
-- not "%s (%d Min.)", so both spellings are recognised.
local ENCHANT_TIMES = {}
do
	local function Patterns(fmt)
		local out = {}
		for _, form in ipairs({ "%1", "%2" }) do
			local p = fmt:gsub("|4([^:;]*):([^;]*);", form)
			p = p:gsub("%%%d*%$?s", "\2"):gsub("%%%d*%$?d", "\3")
			p = p:gsub("[%%%(%)%.%[%]%*%+%-%?%^%$]", "%%%0")
			p = p:gsub("\2", ".-"):gsub("\3", "(%%d+)")
			out[#out + 1] = "^" .. p .. "$"
		end
		return out
	end
	for name, seconds in pairs({
		ITEM_ENCHANT_TIME_LEFT_HOURS = 3600,
		ITEM_ENCHANT_TIME_LEFT_MIN = 60,
		ITEM_ENCHANT_TIME_LEFT_SEC = 1,
	}) do
		local fmt = _G[name]
		if type(fmt) == "string" then
			for _, pattern in ipairs(Patterns(fmt)) do
				ENCHANT_TIMES[#ENCHANT_TIMES + 1] = { pattern = pattern, seconds = seconds }
			end
		end
	end
end

-- Seconds left on the temporary enchant in the tooltip of an equipped item,
-- to the minute, or nil when the tooltip shows none.
local function TooltipEnchantLeft(slot)
	if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return nil end
	local data = C_TooltipInfo.GetInventoryItem("player", slot)
	if not (data and data.lines) then return nil end
	for _, line in ipairs(data.lines) do
		local text = line.leftText
		if type(text) == "string" and not issecretvalue(text) then
			for _, t in ipairs(ENCHANT_TIMES) do
				local n = text:match(t.pattern)
				if n then return tonumber(n) * t.seconds end
			end
		end
	end
end

-- Forever keeps shaman imbues in an enchant slot of their own next to the
-- temporary one (Enum.ItemEnchantType.Imbue). Only C_Item.GetWeaponEnchantInfo
-- reports that slot; the old global is a shim that looks at the temporary
-- slot alone, which is why it saw nothing. Permanent enchants are skipped,
-- they are not a buff that runs out.
--
-- want: "Imbue" or "Temporary" to count only that slot, so a sharpening stone
-- does not pass for a shaman's imbue, nil for either. With a slot asked for,
-- the answer here is final: the sources after it cannot tell the slots apart.
local function ApiEnchant(slot, want)
	if not (C_Item.GetWeaponEnchantInfo and Enum.WeaponSlot and Enum.ItemEnchantType) then return nil end
	local weaponSlot = (slot == ns.OFF_HAND) and Enum.WeaponSlot.OffHand or Enum.WeaponSlot.MainHand
	local ok, list = pcall(C_Item.GetWeaponEnchantInfo, weaponSlot)
	if not ok or type(list) ~= "table" then return nil end
	for _, info in ipairs(list) do
		local kind = info.enchantType
		local wanted
		if want then
			wanted = kind == Enum.ItemEnchantType[want]
		else
			wanted = kind == Enum.ItemEnchantType.Imbue or kind == Enum.ItemEnchantType.Temporary
		end
		if info.hasEnchant == true and wanted then
			local left = info.timeLeft
			if left == nil or issecretvalue(left) then return true, nil end
			return true, left / 1000
		end
	end
	if want then return false end
end

-- Same contract as ns.AuraState: present, and seconds left or nil when the
-- client will not say. Three sources, most exact first: Forever's C_Item API,
-- the old global for clients without it, and the tooltip as the last resort.
-- want as for ApiEnchant.
function ns.WeaponState(slot, want)
	local has, left = ApiEnchant(slot, want)
	if has then return true, left end
	if has == false then return false, nil end

	if GetWeaponEnchantInfo then
		local hasMain, mainLeft, _, _, hasOff, offLeft = GetWeaponEnchantInfo()
		if slot == ns.OFF_HAND then has, left = hasOff, offLeft else has, left = hasMain, mainLeft end
		if has then
			if left == nil or issecretvalue(left) then return true, nil end
			return true, left / 1000
		end
	end

	local tipLeft = TooltipEnchantLeft(slot)
	if tipLeft then return true, tipLeft end
	return false, nil
end

local function SpellReady(spell)
	if not C_Spell.IsSpellUsable(spell) then return false end
	local cd = C_Spell.GetSpellCooldown(spell)
	-- isOnGCD marks the global cooldown, which is not a reason to skip a buff.
	if cd and cd.isActive and not cd.isOnGCD then return false end
	return true
end

ns.SpellReady = SpellReady
ns.HasAura = HasAura

-- The group version of a buff when it is worth casting: known, ready, and
-- lacking on at least db.groupFrom group members. Those count within sight,
-- not within the single buff's range, since the group version reaches 100 yd
-- around the caster. A target outside the group gets nothing from it.
local function GroupSpell(e, us, minLeft)
	local need = ns.db.groupFrom or 0
	local ids = need > 0 and ns.GROUP_BUFFS[e.key]
	if not ids then return nil end
	local spell
	for _, id in ipairs(ids) do
		if IsPlayerSpell(id) or IsSpellKnown(id) then
			spell = id
			break
		end
	end
	if not spell or not SpellReady(spell) then return nil end
	local lacking = 0
	for j = 1, #us do
		local u = us[j]
		if u ~= "target" and UnitOk(u) and (e.target ~= "mana" or ns.UsesMana(u))
			and not HasAura(u, e, minLeft) then
			lacking = lacking + 1
		end
	end
	if lacking >= need then return spell end
end

-- Picks the next buff to cast, highest priority first, and within one buff the
-- player before the rest of the group. Returns the spell id and either a unit
-- or, for a weapon buff, an inventory slot as the fourth value.
-- NgcFarm_Buff: filter "buffs" skips weapon imbues, "weapons" picks only them, nil both.
-- skip(unit, e), optional: a unit this press should pass over (unreachable members).
function ns.Pick(filter, skip)
	local db = ns.db
	local minLeft = db.minLeft or 0
	local us = ns.Units()

	for i = 1, #ns.active do
		local e = ns.active[i]
		local slots = ns.WEAPON_SLOTS[e.target]
		local wanted = (filter == nil) or (filter == "weapons") == (slots ~= nil)
		if wanted and db.disabled[e.key] == nil and SpellReady(e.spell) then
			if slots then
				for _, slot in ipairs(slots) do
					if ns.SlotHoldsWeapon(slot) then
						-- A spell on a weapon is a shaman's imbue, kept in a slot of its own.
						local has, left = ns.WeaponState(slot, "Imbue")
						if not has or (minLeft > 0 and left and left < minLeft) then
							return e.spell, nil, e, slot
						end
					end
				end
			elseif e.target == "self" then
				if not HasAura("player", e, minLeft) then
					return e.spell, "player", e
				end
			else
				local group = GroupSpell(e, us, minLeft)
				if group then return group, "player", e end
				for j = 1, #us do
					local u = us[j]
					if UnitOk(u)
						and (e.target ~= "mana" or ns.UsesMana(u))
						and C_Spell.IsSpellInRange(e.spell, u) ~= false
						and not (skip and skip(u, e))
						and not HasAura(u, e, minLeft) then
						return e.spell, u, e
					end
				end
			end
		end
	end
end
