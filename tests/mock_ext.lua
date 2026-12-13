-- Extra mock pieces NgcFarm_Buff needs on top of mock.lua: spellbook, bindings, addon states.
Enum.SpellBookSpellBank = { Player = 0 }
Enum.SpellBookItemType = { Spell = 1 }
Enum.AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3 }
-- SPELLBOOK = { {id=, name=, sub=} } known player spells
SPELLBOOK = {}
C_SpellBook = {
  GetNumSpellBookSkillLines = function() return 1 end,
  GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #SPELLBOOK, name = "General" } end,
  GetSpellBookItemType = function(i) local s = SPELLBOOK[i]; if s then return 1, s.id, s.id end end,
  GetSpellBookItemInfo = function(i) local s = SPELLBOOK[i]; if s then return { name = s.name, subName = s.sub, spellID = s.id } end end,
}
C_Spell.IsSpellPassive = function() return false end
C_Spell.IsSpellHarmful = function() return false end
C_Spell.GetSpellInfo = function(n)
  if n == "Stealth" and STATE.forever then return { spellID = 1234567 } end
  if type(n) == "number" then return { spellID = n, name = C_Spell.GetSpellName(n), castTime = 0 } end
end
function GetSpellBaseCooldown() return 0 end
function GetNumShapeshiftForms() return 0 end
function GetShapeshiftFormInfo() return nil end
function GetProfessions() return nil end
function GetNormalizedRealmName() return "" end
C_RestrictedActions = { IsAddOnRestrictionActive = function() return false end }
C_Minimap = { GetNumTrackingTypes = function() return 0 end, GetTrackingInfo = function() end }
C_TooltipInfo.GetInventoryItem = function() return { lines = {} } end
C_UnitAuras.GetUnitAuraBySpellID = function() return nil end

-- keybindings: BINDINGS[key] = command
BINDINGS = {}
SAVED_BINDINGS = 0
function GetBindingKey(cmd)
  local out = {}
  for k, c in pairs(BINDINGS) do if c == cmd then out[#out+1] = k end end
  table.sort(out)
  return unpack(out)
end
function GetBindingAction(key) return BINDINGS[key] or "" end
function GetBindingText(key) return key end
function SetBinding(key, cmd) if cmd then BINDINGS[key] = cmd else BINDINGS[key] = nil end return true end
function GetCurrentBindingSet() return 2 end
function SaveBindings() SAVED_BINDINGS = SAVED_BINDINGS + 1 end

-- addons: ADDONS[name] = { installed, loaded, enabled, version }
ADDONS = {}
RELOADS = 0
function ReloadUI() RELOADS = RELOADS + 1 end
C_AddOns = {
  IsAddOnLoaded = function(n) local a = ADDONS[n]; return a and a.loaded or false end,
  GetAddOnMetadata = function(n, f) local a = ADDONS[n]; if a and f == "Version" then return a.version end end,
  GetAddOnInfo = function(n) local a = ADDONS[n]; if a and a.installed then return n, n, "", true, nil end return n, nil, nil, false, "MISSING" end,
  GetAddOnEnableState = function(n, who) local a = ADDONS[n]; return (a and a.enabled) and 2 or 0 end,
  DisableAddOn = function(n, who) local a = ADDONS[n]; if a then a.enabled = false end end,
  EnableAddOn = function(n, who) local a = ADDONS[n]; if a then a.enabled = true end end,
}
function UnitNameUnmodified(u) return UnitName(u) end
GameFontHighlight = "GameFontHighlight"
LibStub = nil
MenuUtil = { CreateContextMenu = function() end }

-- Mini mode (1.4.0): frame geometry, cursor, mouse flags.
MOCK_METHODS.GetFrameLevel = function() return 1 end
MOCK_METHODS.GetLeft = function(self) return self.__left end
MOCK_METHODS.GetTop = function(self) return self.__top end
MOCK_METHODS.SetSize = function(self, w, h) self.__width = w; self.__height = h end
MOCK_METHODS.GetHeight = function(self) return self.__height or 28 end
MOCK_METHODS.SetColorTexture = function(self, r, g, b, a) self.__color = { r, g, b, a } end
MOCK_METHODS.SetMouseClickEnabled = function(self, v) self.__click = v and true or false end
MOCK_METHODS.EnableMouse = function(self, v) self.__mouse = v and true or false end
MOCK_METHODS.StartMoving = function(self) self.__movingNow = true end
MOCK_METHODS.StopMovingOrSizing = function(self) self.__movingNow = false end
MOCK_METHODS.IsOwned = function() return false end
CURSOR_X = 0
function GetCursorPosition() return CURSOR_X, 0 end
UIParent.GetEffectiveScale = function() return 1 end

-- Options layout checks (1.7.0): every frame made, every anchor set.
ALL_FRAMES = {}
local baseCreateFrame = CreateFrame
function CreateFrame(...)
  local o = baseCreateFrame(...)
  ALL_FRAMES[#ALL_FRAMES + 1] = o
  return o
end
MOCK_METHODS.SetPoint = function(self, ...)
  self.__point = {...}
  rawset(self, "__points", rawget(self, "__points") or {})
  table.insert(rawget(self, "__points"), {...})
end
MOCK_METHODS.SetWordWrap = function(self, v) self.__wrap = v end

-- Radio buttons (1.9.0): button textures.
for _, kind in ipairs({ "Normal", "Pushed", "Checked", "Highlight" }) do
  MOCK_METHODS["Set" .. kind .. "Texture"] = function(self, path)
    local t = CreateFrame("Texture"); t.__tex = path; rawset(self, "__" .. kind, t)
  end
  MOCK_METHODS["Get" .. kind .. "Texture"] = function(self) return rawget(self, "__" .. kind) end
end
