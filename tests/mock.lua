-- Minimal WoW API mock for NgcFarm_Buff tests (from the ForeverBuff_ngcified tests).
local function newObj(kind)
  local o = { __attrs = {}, __scripts = {}, __kind = kind, __checked = false }
  return setmetatable(o, { __index = function(t, k)
    local m = rawget(MOCK_METHODS, k)
    if m then return m end
    return function() return nil end
  end })
end
MOCK_EVENTS = {}
MOCK_METHODS = {
  SetAttribute = function(self, k, v) self.__attrs[k] = v end,
  GetAttribute = function(self, k) return self.__attrs[k] end,
  SetScript = function(self, k, f) self.__scripts[k] = f end,
  GetScript = function(self, k) return self.__scripts[k] end,
  HookScript = function(self, k, f)
    local prev = self.__scripts[k]
    self.__scripts[k] = prev and function(...) prev(...); f(...) end or f
  end,
  RegisterEvent = function(self, e) MOCK_EVENTS[#MOCK_EVENTS+1] = {self, e} end,
  RegisterUnitEvent = function(self, e) MOCK_EVENTS[#MOCK_EVENTS+1] = {self, e} end,
  UnregisterEvent = function(self, e)
    for i = #MOCK_EVENTS, 1, -1 do if MOCK_EVENTS[i][1] == self and MOCK_EVENTS[i][2] == e then table.remove(MOCK_EVENTS, i) end end
  end,
  CreateFontString = function(self, name, layer, template)
    local fs = newObj("FontString"); fs.__font = template; fs.__shown = true
    fs.SetText = function(s, t) s.__text = t end
    fs.GetText = function(s) return s.__text end
    fs.GetFontObject = function(s) return s.__font end
    rawset(self, "__regions", rawget(self, "__regions") or {}); table.insert(rawget(self, "__regions"), fs); return fs end,
  CreateTexture = function(self, name, layer) local t = newObj("Texture"); t.__layer = layer; t.__shown = true; rawset(self, "__regions", rawget(self, "__regions") or {}); table.insert(rawget(self, "__regions"), t); return t end,
  GetDrawLayer = function(self) return self.__layer end,
  SetTexture = function(self, tex) self.__tex = tex end,
  GetTexture = function(self) return self.__tex end,
  GetPoint = function(self) if self.__point then return unpack(self.__point) end end,
  SetWidth = function(self, w) self.__width = w end,
  GetWidth = function(self) return self.__width or 28 end,
  SetSize = function(self, w, h) self.__width = w end,
  GetRegions = function(self) return unpack(rawget(self, "__regions") or {}) end,
  GetStringWidth = function() return 180 end,
  GetObjectType = function(self) return self.__kind end,
  IsProtected = function(self) return self.__template == "SecureActionButtonTemplate" end,
  IsShown = function(self) return self.__shown or false end,
  Show = function(self) self.__shown = true; local f = self.__scripts.OnShow; if f then f(self) end end,
  Hide = function(self) self.__shown = false end,
  SetShown = function(self, v) if v then self:Show() else self:Hide() end end,
  SetChecked = function(self, v) self.__checked = v and true or false end,
  GetChecked = function(self) return self.__checked end,
  SetEnabled = function(self, v) self.__enabled = v end,
  GetName = function(self) return self.__name end,
  HasFocus = function() return false end,
  GetFontString = function() return newObj("fs") end,
  SetHitRectInsets = function(self, l, r, t, b) self.__hit = {l, r, t, b} end,
  SetPoint = function(self, ...) self.__point = {...} end,
  SetText = function(self, t) self.__text = t end,
}
function CreateFrame(kind, name, parent, template)
  local o = newObj(kind); o.__name = name; o.__template = template; o.__parent = parent
  if template == "SecureActionButtonTemplate" then o.__scripts.OnClick = function() end end
  if name then _G[name] = o end
  return o
end
function FireEvent(e, ...)
  local list = {}
  for _, p in ipairs(MOCK_EVENTS) do if p[2] == e then list[#list+1] = p[1] end end
  for _, fr in ipairs(list) do fr.__scripts.OnEvent(fr, e, ...) end
end
UIParent = newObj("Frame")
GameFontNormalLarge = "GameFontNormalLarge"
SPELL_FAILED_LINE_OF_SIGHT = "Target not in line of sight"
function hooksecurefunc(t, name, fn)
  local orig = t[name]
  rawset(t, name, function(...) local r = orig(...); fn(...); return r end)
end
C_Timer = { After = function() end, NewTicker = function() end }
function IsResting() return false end
function UnitOnTaxi() return false end
function IsAltKeyDown() return STATE and STATE.alt or false end
function IsShiftKeyDown() return STATE and STATE.shift or false end
function IsControlKeyDown() return STATE and STATE.ctrl or false end
-- group: PARTY[i] = { unit, name, connected, visible, range, buffs = {name=true}, mana, class, phased, dead }
PARTY = {}
PLAYERBUFFS = {}
local function P(u) for _, p in ipairs(PARTY) do if p.unit == u then return p end end end
function UnitExists(u) return u == "player" or P(u) ~= nil end
function UnitName(u) if u == "player" then return "Ngc" end local p = P(u); return p and p.name end
function UnitIsUnit(a, b) return a == b end
function UnitIsConnected(u) local p = P(u); if p then return p.connected ~= false end return true end
function UnitIsVisible(u) local p = P(u); if p then return p.visible ~= false end return true end
function UnitPhaseReason(u) local p = P(u); return p and p.phased or nil end
function UnitGUID(u) return "GUID-" .. tostring(UnitName(u)) end
function UnitIsDeadOrGhost(u) local p = P(u); return p and p.dead or false end
function UnitCanAssist() return true end
function UnitIsPlayer(u) return UnitExists(u) end
function UnitInParty(u) return P(u) ~= nil end
function UnitInRaid() return false end
function UnitClass(u) local p = P(u); return "x", p and p.class or "ROGUE" end
Enum = { PowerType = { Mana = 0 } }
function UnitPowerMax(u) local p = P(u); if p then return p.mana and 1000 or 0 end return 0 end
function IsInRaid() return false end
function IsInGroup() return #PARTY > 0 end
function GetNumGroupMembers() return #PARTY + 1 end
SPELLNAMES = { [1459] = "Arcane Intellect", [23028] = "Arcane Brilliance", [467] = "Thorns",
  [1126] = "Mark of the Wild", [21849] = "Gift of the Wild", [21850] = "Gift of the Wild" }
function HasBuff(u, name) if u == "player" then return PLAYERBUFFS[name] end local p = P(u); return p and p.buffs and p.buffs[name] end
GameTooltip = newObj("tooltip"); GameTooltip.lines = {}
GameTooltip.AddLine = function(self, t) self.lines[#self.lines+1] = t end
GameTooltip.SetText = function(self, t) self.lines = { t } end
GameTooltip_Hide = function() end
UISpecialFrames = {}
tinsert = table.insert
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
format = string.format
NONE = "None"
SlashCmdList = {}
CHAT = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) CHAT[#CHAT+1] = m end }

-- game state
NOW = 100
FOOD_SPELL = 433
STATE = {}
function ResetState()
  STATE = { stealthed = false, known = { [1787] = true }, cdUntil = 0, mounted = false, usable = true,
            combat = false, moving = false, eating = false, eatEnd = 0, wellFed = false,
            auraAt = nil, eatFails = false, stealthBreaksEating = false, gcd = false }
end
ResetState()
function GetTime() return NOW end
INSTANCE = nil  -- nil = world, else "party", "raid", "pvp", "arena"
function IsInInstance() return INSTANCE ~= nil, INSTANCE or "none" end
ITEMS = {}  -- [itemID] = count
function C_ItemCount(id) return ITEMS[id] or 0 end
function IsStealthed() return STATE.stealthed end
function IsPlayerSpell(id) return STATE.known[id] or false end
function IsSpellKnown() return false end
function IsMounted() return STATE.mounted end
function InCombatLockdown() return STATE.combat end
function UnitCastingInfo() return nil end
function UnitChannelInfo() return nil end
function IsPlayerMoving() return STATE.moving end
C_AddOns = { IsAddOnLoaded = function(n) return n == "ForeverBuff" and FB_LOADED end,
             GetAddOnMetadata = function(n, f) return FB_VERSION end }
FB_LOADED, FB_VERSION = true, "0.16.3"
C_Spell = {
  GetSpellName = function(id)
    if id == 1784 or id == 1787 or id == 1234567 then return "Stealth" elseif id == 5215 or id == 9913 then return "Prowl" end
    if id == 433 then return "Food" elseif id == 19705 then return "Well Fed" end
    if SPELLNAMES[id] then return SPELLNAMES[id] end
    if type(id) == "string" then return nil end
    return "Spell" .. tostring(id) end,
  GetSpellInfo = function(n) if n == "Stealth" and STATE.forever then return { spellID = 1234567 } end end,
  GetSpellCooldown = function()
    if NOW < STATE.cdUntil then return { isActive = true, isOnGCD = false, startTime = STATE.cdUntil - 10, duration = 10 } end
    if STATE.gcd then return { isActive = true, isOnGCD = true, startTime = NOW, duration = 1.5 } end
    return { isActive = false, isOnGCD = false, startTime = 0, duration = 0 }
  end,
  IsSpellUsable = function() return STATE.usable end,
  IsSpellInRange = function(spell, u) local p = P(u); if p then return p.range ~= false end return true end,
  GetSpellTexture = function() return 1 end,
}
-- STATE.itemSpell = { name, id } when the item's spell differs from the eating aura
C_Item = {
  GetItemCount = function(id) return ITEMS[id] or 0 end,
  IsUsableItem = function(id) return (ITEMS[id] or 0) > 0 end,
  GetItemIconByID = function(id) return "icon" .. tostring(id) end,
  GetItemNameByID = function(id) return "Item" .. tostring(id) end,
  GetItemSpell = function(item)
  ITEMSPELL_ARGS[#ITEMSPELL_ARGS+1] = item
  if STATE.itemSpell then return STATE.itemSpell[1], STATE.itemSpell[2] end
  return "Food", FOOD_SPELL end }
ITEMSPELL_ARGS = {}
local function Auras()
  local list = {}
  if STATE.eating then list[#list+1] = { name = STATE.eatName or "Food", spellId = STATE.eatId or FOOD_SPELL, duration = 30, expirationTime = STATE.eatEnd } end
  if STATE.wellFed then list[#list+1] = { name = "Well Fed", spellId = 1249519, duration = 900, expirationTime = NOW + 900 } end
  if STATE.otherBuff then list[#list+1] = { name = "Food", spellId = 4242, duration = 1800, expirationTime = NOW + 1800 } end
  return list
end
C_UnitAuras = {
  GetAuraDataByIndex = function(unit, i, filter) return Auras()[i] end,
  GetPlayerAuraBySpellID = function(id) for _, a in ipairs(Auras()) do if a.spellId == id then return a end end end,
  GetAuraDataBySpellName = function(u, name)
    if u == "player" then for _, a in ipairs(Auras()) do if a.name == name then return a end end end
    if HasBuff(u, name) then return { name = name, duration = 1800, expirationTime = NOW + 1800 } end
  end,
}

-- weapons: equipped items, their class/subclass, and the enchant slots per hand
Enum.ItemEnchantType = { None = 0, Permanent = 1, Temporary = 2, Imbue = 3 }
Enum.WeaponSlot = { MainHand = 0, OffHand = 1, Ranged = 2 }
Enum.ItemClass = { Consumable = 0, Weapon = 2, Armor = 4 }
Enum.ItemWeaponSubclass = { Fishingpole = 20 }
INVSLOT_MAINHAND, INVSLOT_OFFHAND = 16, 17
WEAPONS = { [16] = 1001, [17] = 1002 }
ITEMINFO = { [1001] = { 2, 15 }, [1002] = { 2, 15 }, [1003] = { 2, 4 }, [1004] = { 4, 6 }, [1005] = { 2, 7 } }
ENCH = { [16] = {}, [17] = {} }   -- [enchantType] = { id = enchantID, left = seconds }
NO_ENCHANT_API = false
function GetInventoryItemID(unit, slot) return WEAPONS[slot] end
C_Item.GetItemInfoInstant = function(id)
  local i = ITEMINFO[id]
  if i then return id, nil, nil, nil, nil, i[1], i[2] end
  return id, nil, nil, nil, nil, 0, 0
end
C_Item.GetWeaponEnchantInfo = function(ws)
  if NO_ENCHANT_API then return nil end
  local hand = (ws == 1) and 17 or 16
  local out = { { hasEnchant = false, enchantType = 1, timeLeft = 0, charges = 0, enchantID = 0, enchantIconID = 0 } }
  for _, t in ipairs({ 2, 3 }) do
    local e = ENCH[hand][t]
    if e then out[#out+1] = { hasEnchant = true, enchantType = t, timeLeft = e.left * 1000, charges = 0, enchantID = e.id, enchantIconID = 100 + e.id } end
  end
  return out
end
NUM_BAG_SLOTS = 0
C_Container = {
  GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
  GetContainerItemID = function(bag, slot)
    local i = 0
    for _, id in ipairs(BAGORDER or {}) do if (ITEMS[id] or 0) > 0 then i = i + 1; if i == slot then return id end end end
  end,
}

-- health, level and food item texts (recovery food)
PLAYERLEVEL = 60
function UnitHealth(u) if u == "player" then return STATE.hp or 100 end return 100 end
function UnitHealthMax(u) return 100 end
function UnitLevel(u) return PLAYERLEVEL end
-- FOODS[id] = { use = "Restores ...", minLevel = n, spell = spellID, class = 0, subclass = 5 }
FOODS = {}
C_Item.GetItemInfo = function(id) local f = FOODS[id]; if f then return "Item" .. id, nil, 1, 1, f.minLevel or 1 end end
local baseInstant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function(id)
  local f = FOODS[id]
  if f then return id, nil, nil, nil, nil, f.class or 0, f.subclass or 5 end
  return baseInstant(id)
end
local baseUsable = C_Item.IsUsableItem
C_Item.IsUsableItem = function(id)
  local f = FOODS[id]
  if f and (f.minLevel or 1) > PLAYERLEVEL then return false end
  return baseUsable(id)
end
local baseSpell = C_Item.GetItemSpell
C_Item.GetItemSpell = function(id)
  local f = FOODS[tonumber(id) or tonumber(tostring(id):match("item:(%d+)") or "")]
  if f and f.spell then ITEMSPELL_ARGS[#ITEMSPELL_ARGS+1] = id; return "Food", f.spell end
  return baseSpell(id)
end
TOOLTIPCALLS = 0
C_TooltipInfo = { GetItemByID = function(id)
  TOOLTIPCALLS = TOOLTIPCALLS + 1
  local f = FOODS[id]
  if not f then return { lines = { { leftText = "Item" .. id } } } end
  if f.notLoaded then return nil end
  local lines = { { leftText = "Item" .. id }, { leftText = "Requires Level " .. (f.minLevel or 1) } }
  for _, u in ipairs(type(f.use) == "table" and f.use or { f.use }) do lines[#lines+1] = { leftText = "Use: " .. u } end
  lines[#lines+1] = { leftText = "\"A flavour line\"" }
  return { lines = lines }
end }
