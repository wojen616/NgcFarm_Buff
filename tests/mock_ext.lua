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
