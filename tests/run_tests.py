"""NgcFarm_Buff tests: start on existing settings and on a clean install, keybindings, the planner
and the button (food, Stealth, poisons, stones, recovery food), settings saving, warning, module,
options, mini mode.

    pip install lupa
    python3 -I tests/run_tests.py

Runs the addon's own files against a mock of the WoW API (tests/mock.lua + mock_ext.lua). The
sample saved variables in tests/fixtures (settings only, in the format of ForeverBuff 0.16.3 /
ngcified 1.4.0) check that their presence changes nothing.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from harness import Game, HERE, ROOT  # noqa: E402

FIX = os.path.join(HERE, 'fixtures')
FOOD = 'CLICK NgcFarmBuffFoodButton:LeftButton'
PASSED, FAILED = [], []


def check(name, cond, detail=''):
    (PASSED if cond else FAILED).append(name)
    if not cond:
        print(f'FAIL {name} {detail}')


def fixture(name):
    return open(os.path.join(FIX, name), encoding='utf-8').read()


# The user's real setup: ForeverBuff + ngcified loaded, their saved variables, R bound to ForeverBuff.
OLD_ON = r'''
ADDONS.ForeverBuff = { installed = true, loaded = true, enabled = true, version = "0.17.0" }
ADDONS.ForeverBuff_ngcified = { installed = true, loaded = true, enabled = true, version = "1.5.1" }
BINDINGS.R = "CLICK ForeverBuffCastButton:LeftButton"
BINDINGS.Q = "MULTIACTIONBAR1BUTTON1"
'''
OLD_OFF = r'''
ADDONS.ForeverBuff = { installed = true, loaded = false, enabled = false, version = "0.17.0" }
ADDONS.ForeverBuff_ngcified = { installed = true, loaded = false, enabled = false, version = "1.5.1" }
'''
REAL_SV = fixture('ForeverBuff_sample.lua') + '\n' + fixture('ForeverBuff_ngcified_sample.lua') + '\n' \
    + fixture('ForeverBuff_ngcified_sample_account.lua')

# A rogue with two daggers, the user's food and poisons, a stone and a recovery food in the bags.
ROGUE = r'''
ITEMS[8364] = 10; ITEMS[8926] = 5; ITEMS[8984] = 5; ITEMS[2871] = 5; ITEMS[2287] = 10
BAGORDER = { 8364, 8926, 8984, 2871, 2287 }
FOODS[8364] = { use = "Restores 874 health over 27 sec.  If you spend at least 10 seconds eating you will become well fed and gain 8 Stamina and Spirit for 15 min.", spell = 433 }
FOODS[2287] = { use = "Restores 61 health over 18 sec.  Must remain seated while eating.", spell = 433 }
ITEMINFO[1001] = { 2, 15 }; ITEMINFO[1002] = { 2, 15 }
'''


def session(setup='', sv=''):
    return Game(setup + '\n' + sv).load()


# NgcFarm_Buff 1.1.0 saved variables as the import left them: migration markers, the retired
# threshold, "recovery" in the priority orders.
EXISTING = r'''
NgcFarmBuffDB = { typeOf = { poison = 3 }, ids = { [623] = "poison" }, migrated = { Ngc = { state = "imported" } } }
NgcFarmBuffCharDB = { enabled = true, minLeft = 90, food = 8364, mainPoison = 8926, offPoison = 8984, mainItem = 2871,
  stealthFirst = true, hideUnreachable = true, skipFoodInstance = true, recoveryFood = true, recoveryThreshold = 35,
  recoveryModifier = "SHIFT", priorityWorld = { "recovery", "food", "weapon", "stone" },
  priorityInstance = { "weapon", "recovery", "stone", "food" }, separatePriority = true,
  disabled = {}, target = {}, custom = {}, order = {}, watch = {}, minimap = {}, warnPos = { "TOP", "TOP", 0, -120 },
  migration = { state = "imported", from = { ForeverBuff = "0.17.0" }, prompted = 1 }, keyInit = { food = true } }
'''


def run_startup():
    for label, extra in (("old addons off", OLD_OFF), ("old addons still on", OLD_ON + REAL_SV)):
        g = session(extra + ROGUE, EXISTING).login()
        check(f'existing ({label}): active at once', g.ev('NS.mode') == 'active')
        check(f'existing ({label}): no migration window or question', g.ev('NgcFarmBuffSwitch') is None
              and not any('witch' in m or 'import' in m.lower() for m in g.chat()), g.chat())
        check(f'existing ({label}): settings kept', g.ev('NgcFarmBuffCharDB.minLeft') == 90 and g.ev('NgcFarmBuffCharDB.food') == 8364
              and g.ev('NgcFarmBuffCharDB.mainItem') == 2871 and g.ev('NgcFarmBuffCharDB.hideUnreachable') is True
              and g.ev('NgcFarmBuffCharDB.warnPos[4]') == -120 and g.ev('NgcFarmBuffDB.typeOf.poison') == 3)
        check(f'existing ({label}): priorities kept, retired recovery dropped',
              g.ev('table.concat(NgcFarmBuffCharDB.priorityWorld, ",")') == 'food,weapon,stone'
              and g.ev('table.concat(NgcFarmBuffCharDB.priorityInstance, ",")') == 'weapon,stone,food')
        check(f'existing ({label}): old SV not read', g.ev('NgcFarmBuffCharDB.offItem') is None)
        check(f'existing ({label}): key acts', g.press() == 'item:item:8364')
        check(f'existing ({label}): old bindings untouched', g.ev('BINDINGS.R') in (None, 'CLICK ForeverBuffCastButton:LeftButton')
              and g.ev('ADDONS.ForeverBuff.enabled') is (label == "old addons still on") and g.ev('RELOADS') == 0)
    g = session(ROGUE).login()
    check('clean install: active', g.ev('NS.mode') == 'active')
    check('clean install: defaults', g.ev('NgcFarmBuffCharDB.minLeft') == 60 and g.ev('NgcFarmBuffCharDB.recoveryThreshold') is None
          and g.ev('table.concat(NgcFarmBuffCharDB.priorityWorld, ",")') == 'food,weapon,stone')
    check('clean install: food key Shift+R', g.ev('BINDINGS["SHIFT-R"]') == FOOD)
    check('clean install: no-key note for the main action', any('No key is bound' in m for m in g.chat()))
    check('clean install: nothing set -> nothing', g.press() == 'none')
    check('no migration code left', not os.path.exists(os.path.join(ROOT, 'Migration.lua')))
    toc = open(os.path.join(ROOT, 'NgcFarm_Buff.toc'), encoding='utf-8').read()
    check('toc: no old dependencies', 'OptionalDeps: EllesmereUI' in toc and 'ForeverBuff_ngcified' not in toc)


def copy_table(dst, src, name):
    """Serialises a saved-variables table from one game into the next (like a reload)."""
    ser = src.lua.eval(r'''function(t)
  local function S(v)
    if type(v) == "table" then
      local out = {}
      for k, x in pairs(v) do
        local key = type(k) == "number" and ("[" .. k .. "]") or ("[" .. string.format("%q", k) .. "]")
        out[#out + 1] = key .. "=" .. S(x)
      end
      return "{" .. table.concat(out, ",") .. "}"
    elseif type(v) == "string" then return string.format("%q", v)
    else return tostring(v) end
  end
  return S(t)
end''')(src.G[name])
    return dst.lua.eval(ser)


def active(extra='', settings=''):
    g = session(OLD_OFF + ROGUE + extra).login()
    g.run('NgcFarmBuffCharDB.food = 8364; NgcFarmBuffCharDB.mainPoison = 8926; NgcFarmBuffCharDB.offPoison = 8984; '
          'NgcFarmBuffCharDB.mainItem = 2871; NgcFarmBuffCharDB.stealthFirst = true; ' + settings)
    return g


def eat(g):
    """The meal starts (the eating aura appears)."""
    g.run('STATE.eating = true; STATE.eatEnd = NOW + 30; FireEvent("UNIT_AURA", "player")')


def stealth_on(g):
    g.run('STATE.stealthed = true; FireEvent("UPDATE_STEALTH")')


def apply_enchant(g, hand, kind, eid):
    g.run(f'ENCH[{hand}][{kind}] = {{ id = {eid}, left = 1800 }}; FireEvent("UNIT_INVENTORY_CHANGED", "player")')


def run_planner():
    # Food first outside, Stealth after starting to eat, poisons, then stones.
    g = active()
    check('food: first press eats', g.press() == 'item:item:8364')
    eat(g)
    check('food: during meal, Stealth', g.press() == 'spell:Stealth@player')
    stealth_on(g)
    check('food: meal protected until Well Fed', g.press() == 'none')
    check('food: no second bite', g.press() == 'none')
    g.run('STATE.wellFed = true; FireEvent("UNIT_AURA", "player")')
    r = g.press()
    check('food: Well Fed on -> poison main hand (stealthed)', r == 'weapon:item:8926@16', r)
    apply_enchant(g, 16, 3, 623)
    r = g.press()
    check('poison: then off hand', r == 'weapon:item:8984@17', r)
    apply_enchant(g, 17, 3, 626)
    r = g.press()
    check('stone: main hand next to poison', r == 'weapon:item:2871@16', r)
    apply_enchant(g, 16, 2, 1643)
    check('stone: nothing left', g.press() == 'none')
    check('stone: off hand none set -> nothing', g.ev('NgcFarmBuffCharDB.offItem') is None)

    # Stealth before poisons when not stealthed.
    g = active(settings='NgcFarmBuffCharDB.food = nil')
    check('stealth: before poison', g.press() == 'spell:Stealth@player')
    stealth_on(g)
    check('stealth: then poison', g.press() == 'weapon:item:8926@16')
    # Stealth option off: poison right away.
    g = active(settings='NgcFarmBuffCharDB.food = nil; NgcFarmBuffCharDB.stealthFirst = false')
    check('stealth off: poison right away', g.press() == 'weapon:item:8926@16')

    # Instance: priority weapon first, buff food skipped.
    g = active('INSTANCE = "party"', 'NgcFarmBuffCharDB.skipFoodInstance = true; NgcFarmBuffCharDB.stealthFirst = false')
    check('instance: poison first', g.press() == 'weapon:item:8926@16')
    apply_enchant(g, 16, 3, 623); apply_enchant(g, 17, 3, 626); apply_enchant(g, 16, 2, 1643)
    check('instance: buff food skipped', g.press() == 'none')
    check('instance: says skipped', any('skipped in dungeons' in m for m in g.chat()))
    lacking = g.ev('#NS.Planner.Lacking()')
    check('instance: warning leaves food out', lacking == 0, lacking)
    g.run('INSTANCE = nil')
    check('world again: food', g.press() == 'item:item:8364')
    # Separate priority off: the world order everywhere.
    g = active('INSTANCE = "raid"', 'NgcFarmBuffCharDB.separatePriority = false; NgcFarmBuffCharDB.stealthFirst = false')
    check('one priority: food first in a raid too', g.press() == 'item:item:8364')

    # Missing materials are skipped.
    g = active(settings='ITEMS[8364] = 0; ITEMS[8926] = 0; NgcFarmBuffCharDB.stealthFirst = false')
    check('materials: no food, no main poison -> off hand poison', g.press() == 'weapon:item:8984@17')

    # Moving: food waits, says stand still.
    g = active(settings='STATE.moving = true')
    check('moving: no food', g.press() == 'none')
    # Combat: nothing at all.
    g = active(settings='STATE.combat = true')
    check('combat: nothing', g.press() == 'none')
    # Disabled.
    g = active(settings='NgcFarmBuffCharDB.enabled = false')
    check('disabled: nothing', g.press() == 'none')

    # Recovery food: Shift + key eats it before anything; the meal is then protected.
    g = active(settings='NgcFarmBuffCharDB.recoveryFood = true; STATE.shift = true')
    r = g.press()
    check('recovery: Shift eats recovery food first', r == 'item:item:2287', r)
    g.run('STATE.shift = false; STATE.eating = true; STATE.eatEnd = NOW + 18; '
          'C_Item.GetItemSpell = function() return "Food", 433 end; FireEvent("UNIT_AURA", "player")')
    r = g.press()
    check('recovery: during the meal only Stealth', r == 'spell:Stealth@player', r)
    stealth_on(g)
    check('recovery: protected while eating (no health read)', g.press() == 'none')
    g.run('STATE.hp = 100')
    check('recovery: full health changes nothing', g.press() == 'none')
    g.run('STATE.eating = false; FireEvent("UNIT_AURA", "player")')
    check('recovery: meal over -> goes on', g.press() != 'none')
    # Without the modifier nothing ever eats recovery food, whatever the health.
    g = active(settings='NgcFarmBuffCharDB.recoveryFood = true; NgcFarmBuffCharDB.food = nil; STATE.hp = 5; NgcFarmBuffCharDB.stealthFirst = false')
    check('recovery: never without asking', g.press() == 'weapon:item:8926@16')
    # The modifier inside the main key itself is ignored (main key Shift+T).
    g = active(settings='NgcFarmBuffCharDB.recoveryFood = true; BINDINGS["SHIFT-T"] = "CLICK NgcFarmBuffButton:LeftButton"; STATE.shift = true')
    check('modifier in main key: no recovery', g.press() == 'item:item:8364')
    check('modifier in main key: shown', g.ev('NS.Recovery.ModifierInMainKey()') is True)
    # Option off: Shift does nothing special.
    g = active(settings='NgcFarmBuffCharDB.recoveryFood = false; STATE.shift = true')
    check('recovery off: Shift ignored', g.press() == 'item:item:8364')
    # Other modifier.
    g = active(settings='NgcFarmBuffCharDB.recoveryFood = true; NgcFarmBuffCharDB.recoveryModifier = "CTRL"; STATE.shift = true')
    check('recovery: Shift is not Ctrl', g.press() == 'item:item:8364')
    g = active(settings='NgcFarmBuffCharDB.recoveryFood = true; NgcFarmBuffCharDB.recoveryModifier = "CTRL"; STATE.ctrl = true')
    check('recovery: Ctrl eats', g.press() == 'item:item:2287')


MAGE = r'''
SPELLBOOK = { { id = 1459, name = "Arcane Intellect" } }
STATE.known[1459] = true
PARTY = { { unit = "party1", name = "Tank", mana = true, buffs = {}, range = false, class = "WARRIOR" } }
local baseClass = UnitClass
function UnitClass(u) if u == "player" then return "Mage", "MAGE" end return baseClass(u) end
'''


def run_buffs():
    g = session(OLD_OFF + MAGE + 'PLAYERBUFFS["Arcane Intellect"] = true').login()
    check('buffs: entry from the seed list', g.ev('#NS.active') == 1)
    g.run('NgcFarmBuffCharDB.hideUnreachable = false')
    r = g.press()
    check('reach off: key never casts out of range (ForeverBuff rule)', r == 'none', r)
    check('reach off: warned', g.ev('#NS.Planner.Lacking()') == 1)
    g.run('NgcFarmBuffCharDB.hideUnreachable = true')
    check('reach on: passed over', g.press() == 'none')
    check('reach on: not warned', g.ev('#NS.Planner.Lacking()') == 0)
    g.run('PARTY[1].range = true')
    check('reach on: in range again', g.press() == 'spell:Arcane Intellect@party1')
    # Disabled buff is neither cast nor warned.
    g.run('NgcFarmBuffCharDB.disabled.arcaneint = true')
    check('buff unticked: nothing', g.press() == 'none' and g.ev('#NS.Planner.Lacking()') == 0)
    # The warning's first entry is what the key does next.
    g = active(MAGE, 'NgcFarmBuffCharDB.stealthFirst = false')
    first = g.ev('NS.Planner.Lacking()[1].unit')
    check('warning order = key order: buff first', first == 'player' or first == 'party1')
    check('key: buff before food', g.press().startswith('spell:Arcane Intellect'))


def run_settings():
    g = session(OLD_OFF).login()
    g.run('NS.SetOption("stealthFirst", true); NS.SetRecoveryModifier("ALT"); NS.SetThreshold(240)')
    check('settings: per character table', g.ev('NgcFarmBuffCharDB.stealthFirst') is True
          and g.ev('NgcFarmBuffCharDB.recoveryModifier') == 'ALT'
          and g.ev('NgcFarmBuffCharDB.minLeft') == 240)
    g.run('NS.ResetSettings()')
    check('reset: defaults back', g.ev('NgcFarmBuffCharDB.stealthFirst') is False and g.ev('NgcFarmBuffCharDB.minLeft') == 60)
    check('reset: keeps the key record', g.ev('NgcFarmBuffCharDB.keyInit.food') is True)
    # Reload keeps them.
    g.run('NS.SetOption("hideUnreachable", true)')
    g2 = Game(OLD_OFF)
    g2.G.NgcFarmBuffCharDB = copy_table(g2, g, 'NgcFarmBuffCharDB')
    g2.load().login()
    check('settings: survive a reload', g2.ev('NgcFarmBuffCharDB.hideUnreachable') is True)
    # Slash command is added as a key only.
    check('slash: key added, table not replaced', g2.ev('type(SlashCmdList.NGCFARMBUFF)') == 'function'
          and g2.ev('SLASH_NGCFARMBUFF1') == '/ngcbuff')


def run_module_and_ui():
    g = session(OLD_OFF + ROGUE).login()
    check('module: registered', g.ev('MODULES.buff ~= nil'))
    check('module: icon', g.ev('MODULES.buff.icon') == 'Interface\\AddOns\\NgcFarm_Buff\\Media\\buff')
    check('module: shortcut opens options', g.ev('MODULES.buff.shortcut.Open()') is True
          and g.ev('NgcFarmBuffOptions:IsShown()') is True)
    toc = open(os.path.join(ROOT, 'NgcFarm_Buff.toc'), encoding='utf-8').read()
    check('toc: IconTexture', '## IconTexture: Interface\\AddOns\\NgcFarm_Buff\\Media\\buff' in toc)
    check('toc: module tags', '## X-NgcFarm-Module: buff' in toc and '## Dependencies: NgcFarm' in toc)
    check('media: textures there', all(os.path.exists(os.path.join(ROOT, 'Media', n)) for n in ('buff.tga', 'buff_logo.tga')))
    # Every tab refreshes without errors, in standby too.
    for t in range(1, 6):
        g.run(f'NS.ShowOptionsTab({t}); NS.RefreshOptions()')
    check('options: refresh ok', True)
    page = g.ev('CreateFrame("Frame")')
    g.G.MODULES.buff.Build(page, None)
    g.G.MODULES.buff.OnShow(page)
    check('module page: built', g.ev('MODULES.buff') is not None)
    check('options: five tabs, no Switch', g.ev('NS.ShowOptionsTab ~= nil') and g.ev('NgcFarmBuffOptions:IsShown()') is True)
    # Without NgcFarm the addon still loads (its TOC requires it, but nothing breaks).
    gn = Game(OLD_OFF, ngcfarm=False).load().login()
    check('no NgcFarm API: loads', gn.ev('NS.mode') == 'active')


def run_slash():
    g = session(OLD_OFF + ROGUE).login()
    for cmd in ('help', 'status', 'list', 'diag', 'weapons', 'food', 'food 40', 'food ctrl', 'stealth', 'reach',
                'warn', 'off', 'on'):
        g.run(f'SlashCmdList.NGCFARMBUFF("{cmd}")')
    check('slash: no threshold any more', g.ev('NgcFarmBuffCharDB.recoveryThreshold') is None)
    check('slash: food modifier', g.ev('NgcFarmBuffCharDB.recoveryModifier') == 'CTRL')
    check('slash: on again', g.ev('NgcFarmBuffCharDB.enabled') is True)
    check('slash: status shows keys', any('NgcFarmBuffFoodButton' in m for m in g.chat()))


def press_food(g):
    return g.ev(r'''(function()
  local b = NgcFarmBuffFoodButton
  b.__scripts.PreClick(b, "LeftButton", true)
  local a = b.__attrs
  local r = a.type == "item" and ("item:" .. a.item) or a.type == "spell" and ("spell:" .. C_Spell.GetSpellName(a.spell)) or "none"
  b.__scripts.PostClick(b, "LeftButton", true)
  if a.type then error("PostClick left the button armed") end
  return r
end)()''')


def reload(prev, setup):
    g = Game(setup)
    g.G.NgcFarmBuffCharDB = copy_table(g, prev, 'NgcFarmBuffCharDB')
    g.G.NgcFarmBuffDB = copy_table(g, prev, 'NgcFarmBuffDB')
    g.G.BINDINGS = copy_table(g, prev, 'BINDINGS')
    return g.load().login()


def run_food_key():
    # Shift+R free: assigned to the food key once.
    g = session(OLD_OFF + ROGUE).login()
    check('food key: Shift+R by default', g.ev('BINDINGS["SHIFT-R"]') == FOOD)
    check('food key: binding name', g.ev('_G["BINDING_NAME_" .. "' + FOOD + '"]') == 'NgcFarm Buff \u2014 food')
    check('food key: button exists, key-down', g.ev('NgcFarmBuffFoodButton ~= nil') and g.ev('NgcFarmBuffFoodButton.__attrs.useOnKeyDown') is True)
    g.run('NgcFarmBuffCharDB.recoveryFood = true')
    check('food key: eats recovery food', press_food(g) == 'item:item:2287')
    g = session(OLD_OFF + ROGUE).login()
    g.run('NgcFarmBuffCharDB.recoveryFood = false')
    check('food key: option off -> nothing, says why', press_food(g) == 'none' and any('Recovery food is off' in m for m in g.chat()))
    # Cleared on purpose: stays cleared after a reload.
    g.run('NS.Keys.Clear("food")')
    check('clear: unbound', g.ev('BINDINGS["SHIFT-R"]') is None)
    g2 = reload(g, OLD_OFF + ROGUE)
    check('clear: not restored after reload', g2.ev('BINDINGS["SHIFT-R"]') is None)
    # Own key: replaces the old one, survives a reload.
    g2.run('NS.Keys.Request("food", "CTRL-F")')
    check('own key: set', g2.ev('BINDINGS["CTRL-F"]') == FOOD)
    g3 = reload(g2, OLD_OFF + ROGUE)
    check('own key: kept after reload, no Shift+R', g3.ev('BINDINGS["CTRL-F"]') == FOOD and g3.ev('BINDINGS["SHIFT-R"]') is None)
    g3.run('NS.Keys.Request("food", "SHIFT-R")')
    check('own key: one key per action', g3.ev('BINDINGS["CTRL-F"]') is None and g3.ev('BINDINGS["SHIFT-R"]') == FOOD)

    # Shift+R taken by another action: asked, never silently replaced.
    g = session(OLD_OFF + ROGUE + 'BINDINGS["SHIFT-R"] = "REPLY2"; BINDING_NAME_REPLY2 = "Re-Whisper"').login()
    check('conflict: kept', g.ev('BINDINGS["SHIFT-R"]') == 'REPLY2')
    check('conflict: asks with the name', g.ev('NgcFarmBuffKeyConfirm:IsShown()') is True
          and 'Re-Whisper' in g.ev('NgcFarmBuffKeyConfirm.text:GetText()'))
    st = g.ev('table.concat(NS.Keys.StatusLines(), "\\n")')
    check('status: conflict, buttons', 'Re-Whisper' in st and 'NgcFarmBuffFoodButton' in st and 'NgcFarmBuffButton' in st, st)
    g.run('NgcFarmBuffKeyConfirm.yes.__scripts.OnClick()')
    check('conflict: replaced on click', g.ev('BINDINGS["SHIFT-R"]') == FOOD)
    # "Keep it": stays, and does not ask again at the next login.
    g = session(OLD_OFF + ROGUE + 'BINDINGS["SHIFT-R"] = "REPLY2"').login()
    g.run('NgcFarmBuffKeyConfirm.no.__scripts.OnClick()')
    g2 = reload(g, OLD_OFF + ROGUE)
    check('keep: not asked again', g2.ev('NgcFarmBuffKeyConfirm') is None and g2.ev('BINDINGS["SHIFT-R"]') == 'REPLY2')

    # Shift+R bound to ForeverBuff's old button counts as taken: asked, not moved silently.
    g = session(OLD_OFF + ROGUE + 'BINDINGS["SHIFT-R"] = "CLICK ForeverBuffCastButton:LeftButton"').login()
    check('old button key: asked first', g.ev('BINDINGS["SHIFT-R"]') == 'CLICK ForeverBuffCastButton:LeftButton'
          and g.ev('NgcFarmBuffKeyConfirm:IsShown()') is True)

    # Character binding set: the once-only record goes with the character.
    g = session(OLD_OFF + ROGUE + 'GetCurrentBindingSet = function() return 2 end').login()
    check('char set: record per character', g.ev('NgcFarmBuffCharDB.keyInit.food') is True and g.ev('NgcFarmBuffDB.keyInit') is None)
    g = session(OLD_OFF + ROGUE + 'GetCurrentBindingSet = function() return 1 end').login()
    check('account set: record per account', g.ev('NgcFarmBuffDB.keyInit.food') is True)

    # Combat: no change, clear message.
    g = session(OLD_OFF + ROGUE).login()
    g.run('STATE.combat = true')
    check('combat: blocked', g.ev('NS.Keys.Assign("food", "CTRL-G", true)') == 'combat' and g.ev('BINDINGS["CTRL-G"]') is None
          and any('cannot change in combat' in m for m in g.chat()))
    # The main key's choice is unchanged by the food key.
    g = active()
    check('next key unchanged', g.press() == 'item:item:8364')


MINI_SETUP = OLD_OFF + MAGE + 'PLAYERBUFFS["Arcane Intellect"] = true; PARTY[1].range = true'


def mini_icons(g):
    return g.ev('(function() local n = 0 for _, b in ipairs(NS.Mini.icons) do if b:IsShown() then n = n + 1 end end return n end)()')


NOTHING_SECURE = r'''(function()
  for _, x in ipairs(NS.Mini.icons) do
    if rawget(x, '__template') or x.__scripts.OnClick or x.__scripts.PreClick then return false end
  end
  return rawget(NgcFarmBuffMini, '__template') == nil and rawget(NS.Mini.grip, '__template') == nil
end)()'''


def run_mini():
    g = session(MINI_SETUP).login()
    g.run('NgcFarmBuffCharDB.hideUnreachable = false; NS.UpdateWarning()')
    check('mini: off by default, warning as before', g.ev('NgcFarmBuffDB.mini.on') is False
          and g.ev('NgcFarmBuffWarning:IsShown()') is True and g.ev('NgcFarmBuffMini:IsShown()') is False)
    lacking = g.ev('#NS.Planner.Lacking()')
    g.run('NS.Mini.SetOn(true)')
    check('mini on: icons instead of the warning', g.ev('NgcFarmBuffMini:IsShown()') is True
          and g.ev('NgcFarmBuffWarning:IsShown()') is False and lacking == 1 and mini_icons(g) == lacking, (lacking, mini_icons(g)))
    b = 'NS.Mini.icons[1]'
    check('mini: red border when missing', g.ev(b + '.border.__color[1]') == 1 and g.ev(b + '.border.__color[2]') < 0.2)
    check('mini: icon texture from the buff', g.ev(b + '.tex:GetTexture()') is not None)
    check('mini: default size', g.ev('NgcFarmBuffDB.mini.size') == 32 and g.ev(b + '.__width') == 32)
    g.run(b + '.__scripts.OnEnter(' + b + ')')
    tip = g.ev('table.concat(GameTooltip.lines, "|")')
    check('mini: tooltip names the buff', tip.startswith('Arcane Intellect') and 'Tank' in tip and 'Missing' in tip, tip)
    # Several lacking: one icon each, amber with time for the expiring one.
    g.run('NS.Mini.Update({ { e = { spell = 1459 }, unit = "player" }, { e = { spell = 467 }, unit = "player", left = 30 },'
          ' { e = { item = 8364 }, unit = "player" } })')
    check('mini: one icon per lacking buff, compact row', mini_icons(g) == 3 and g.ev('NgcFarmBuffMini.__width') == 3 * 32 + 2 * 3)
    check('mini: amber border + time when running out', g.ev('NS.Mini.icons[2].border.__color[2]') > 0.5
          and g.ev('NS.Mini.icons[2].timer:GetText()') == '30s' and g.ev('NS.Mini.icons[1].timer:GetText()') == '')
    check('mini: nothing secure, no click action', g.ev(NOTHING_SECURE) is True)
    g.run('NS.UpdateWarning()')
    check('mini: clicks go through without Alt', g.ev(b + '.__click') is False and g.ev(b + '.__mouse') is True
          and g.ev('NS.Mini.grip:IsShown()') is False)
    g.run(b + '.__scripts.OnDragStart(' + b + ')')
    check('mini: no drag without Alt', not g.ev('rawget(NgcFarmBuffMini, "__movingNow")'))
    g.run('STATE.alt = true; FireEvent("MODIFIER_STATE_CHANGED", "LALT", 1)')
    check('mini: Alt takes the mouse, shows the grip', g.ev(b + '.__click') is True and g.ev('NS.Mini.grip:IsShown()') is True)
    g.run('NgcFarmBuffMini.__left = 300; NgcFarmBuffMini.__top = 500')
    g.run(b + '.__scripts.OnDragStart(' + b + '); ' + b + '.__scripts.OnDragStop(' + b + ')')
    check('mini: Alt + drag saves the place (account)', g.ev('table.concat(NgcFarmBuffDB.mini.pos, ",")') == 'TOPLEFT,BOTTOMLEFT,300,500')
    check('mini: size from drag, clamped', g.ev('NS.Mini.SizeFromDrag(32, 30, 1)') == 62 and g.ev('NS.Mini.SizeFromDrag(32, 500, 3)') == 64
          and g.ev('NS.Mini.SizeFromDrag(32, -500, 1)') == 16 and g.ev('NS.Mini.SizeFromDrag(32, 30, 3)') == 42)
    g.run('CURSOR_X = 0; local gr = NS.Mini.grip; gr.__scripts.OnMouseDown(gr, "LeftButton"); CURSOR_X = 8; '
          'gr.__scripts.OnUpdate(gr); gr.__scripts.OnMouseUp(gr, "LeftButton")')
    check('mini: grip resizes and saves', g.ev('NgcFarmBuffDB.mini.size') == 40 and g.ev(b + '.__width') == 40, g.ev('NgcFarmBuffDB.mini.size'))
    g.run('NS.Mini.SetSize(20)')
    check('mini: size from the options slider', g.ev('NgcFarmBuffDB.mini.size') == 20 and g.ev(b + '.__width') == 20)
    g.run('NS.Mini.SetSize(40)')
    # Locked: neither move nor resize, even with Alt.
    g.run('NgcFarmBuffCharDB.lockWarning = true; FireEvent("MODIFIER_STATE_CHANGED", "LALT", 1)')
    check('mini: locked ignores Alt', g.ev(b + '.__click') is False and g.ev('NS.Mini.Grab()') is False)
    g.run('NgcFarmBuffCharDB.lockWarning = false; STATE.alt = false')
    # Combat and "reminder off" hide it, like the warning.
    g.run('STATE.combat = true; NS.UpdateWarning()')
    check('mini: hidden in combat', g.ev('NgcFarmBuffMini:IsShown()') is False)
    g.run('STATE.combat = false; NgcFarmBuffCharDB.remind = false; NS.UpdateWarning()')
    check('mini: follows "show reminder"', g.ev('NgcFarmBuffMini:IsShown()') is False)
    g.run('NgcFarmBuffCharDB.remind = true; NS.UpdateWarning()')
    check('mini: back after combat', g.ev('NgcFarmBuffMini:IsShown()') is True)
    # Buffed: the icon goes away.
    g.run('PARTY[1].buffs["Arcane Intellect"] = true; NS.UpdateWarning()')
    check('mini: gone once buffed', g.ev('NgcFarmBuffMini:IsShown()') is False)
    # Options open: samples to place, movable without Alt.
    g.run('NgcFarmBuffOptions:Show()')
    check('mini: samples while options are open', g.ev('NgcFarmBuffMini:IsShown()') is True and mini_icons(g) >= 1
          and g.ev(b + '.sample') is True and g.ev(b + '.__click') is True)
    g.run('NgcFarmBuffOptions:Hide(); NgcFarmBuffOptions.__scripts.OnHide(NgcFarmBuffOptions)')
    check('mini: samples gone with the options', g.ev('NgcFarmBuffMini:IsShown()') is False)
    # Another character / reload: on, place and size kept (account-wide).
    g2 = Game(MINI_SETUP)
    g2.G.NgcFarmBuffDB = copy_table(g2, g, 'NgcFarmBuffDB')
    g2.load().login()
    check('mini: kept on another character and after reload', g2.ev('NS.Mini.On()') is True and g2.ev('NgcFarmBuffDB.mini.size') == 40
          and g2.ev('table.concat({ NgcFarmBuffMini:GetPoint() }, ",", 3)') == 'BOTTOMLEFT,300,500')
    for cmd in ('mini 50', 'mini 999', 'mini reset', 'mini off'):
        g2.run(f'SlashCmdList.NGCFARMBUFF("{cmd}")')
    check('slash mini: size clamped, reset, off', g2.ev('NgcFarmBuffDB.mini.size') == 64 and g2.ev('NgcFarmBuffDB.mini.pos') is None
          and g2.ev('NgcFarmBuffDB.mini.on') is False)
    g2.run('NgcFarmBuffCharDB.hideUnreachable = false; NS.UpdateWarning()')
    check('mini off: warning back', g2.ev('NgcFarmBuffWarning:IsShown()') is True and g2.ev('NgcFarmBuffMini:IsShown()') is False)
    # Bad saved values do not break it.
    g3 = Game(MINI_SETUP + '\nNgcFarmBuffDB = { mini = { on = true, size = "x", pos = { "TOPLEFT" } } }').load().login()
    check('mini: bad saved values -> defaults', g3.ev('NgcFarmBuffDB.mini.size') == 32
          and g3.ev('(select(3, NgcFarmBuffMini:GetPoint()))') == 'CENTER')


def run_mini_single():
    # Several things lacking: the buff for the Tank, buff food, poisons, a stone.
    g = active(MAGE, 'NgcFarmBuffCharDB.stealthFirst = false; NgcFarmBuffCharDB.hideUnreachable = false; PARTY[1].range = true')
    g.run('NS.Mini.SetOn(true)')
    n = g.ev('#NS.Planner.Lacking()')
    check('mini all: default, one icon each', g.ev('NgcFarmBuffDB.mini.show') == 'all' and n > 1 and mini_icons(g) == n, (n, mini_icons(g)))
    g.run('NS.Mini.SetShow("next")')
    check('mini next: one icon', mini_icons(g) == 1)
    tip = lambda: (g.run('NS.Mini.icons[1].__scripts.OnEnter(NS.Mini.icons[1])'), g.ev('table.concat(GameTooltip.lines, "|")'))[1]
    t = tip()
    p = g.press()
    check('mini next: the key\'s next action', t.startswith('Arcane Intellect') and p.startswith('spell:Arcane Intellect')
          and ('@party1' in p) == ('Tank' in t), (t, p))
    check('mini next: same look (red border, size)', g.ev('NS.Mini.icons[1].border.__color[2]') < 0.2 and g.ev('NS.Mini.icons[1].__width') == 32)
    # Buffed: the next thing moves up, still one icon.
    g.run('PARTY[1].buffs["Arcane Intellect"] = true; PLAYERBUFFS["Arcane Intellect"] = true; NS.UpdateWarning()')
    nxt = g.ev('NS.Planner.Describe(NS.Planner.NextPlanned())')
    t = tip()
    check('mini next: follows the key after buffing', mini_icons(g) == 1 and nxt.startswith('food')
          and t.startswith('Well Fed') and nxt.split(' ', 1)[1] in t, (t, nxt))
    # The key can do nothing now (member out of range): the first lacking thing, never nothing.
    g2 = session(MINI_SETUP).login()
    g2.run('NgcFarmBuffCharDB.hideUnreachable = false; PARTY[1].range = false; NS.Mini.SetOn(true); NS.Mini.SetShow("next")')
    check('mini next: key idle -> first lacking shown', g2.press() == 'none' and g2.ev('#NS.Planner.Lacking()') == 1 and mini_icons(g2) == 1)
    g2.run('PARTY[1].buffs["Arcane Intellect"] = true; NS.UpdateWarning()')
    check('mini next: nothing lacking -> hidden', g2.ev('NgcFarmBuffMini:IsShown()') is False)
    g2.run('NgcFarmBuffOptions:Show()')
    check('mini next: one sample in the options', mini_icons(g2) == 1)
    g2.run('NgcFarmBuffOptions:Hide()')
    # Saved account-wide: kept after reload and on another character.
    g3 = Game(MINI_SETUP)
    g3.G.NgcFarmBuffDB = copy_table(g3, g2, 'NgcFarmBuffDB')
    g3.load().login()
    check('mini next: kept after reload / other character', g3.ev('NgcFarmBuffDB.mini.show') == 'next')
    g3.run('SlashCmdList.NGCFARMBUFF("mini all")')
    check('slash mini all', g3.ev('NgcFarmBuffDB.mini.show') == 'all')
    g3.run('SlashCmdList.NGCFARMBUFF("mini next")')
    check('slash mini next', g3.ev('NgcFarmBuffDB.mini.show') == 'next')
    g4 = Game(MINI_SETUP + '\nNgcFarmBuffDB = { mini = { on = true, show = "bogus" } }').load().login()
    check('mini: unknown show -> all', g4.ev('NgcFarmBuffDB.mini.show') == 'all')
    # Recovery food (modifier held) is not what the mini icon shows: no chat notice from it.
    g5 = active(MAGE, 'NgcFarmBuffCharDB.recoveryFood = true; ITEMS[2287] = 0; NS.Mini.SetOn(true); NS.Mini.SetShow("next")')
    before = len(g5.chat())
    g5.run('STATE.shift = true; NS.UpdateWarning()')
    check('mini next: no recovery notices', len(g5.chat()) == before and mini_icons(g5) == 1, g5.chat()[before:])


def run_icons_only_removed():
    src = ''.join(open(os.path.join(ROOT, f), encoding='utf-8').read() for f in ('Options.lua', 'Warning.lua', 'Core.lua'))
    check('icons only: option and code gone', 'Show icons only' not in src and 'db.iconsOnly' not in src and 'iconsOnly =' not in src)
    # Old character with icons only on, mini never switched on: mini mode, all buffs, once.
    g = Game(MINI_SETUP + '\nNgcFarmBuffCharDB = { iconsOnly = true, remind = true }').load().login()
    g.run('NgcFarmBuffCharDB.hideUnreachable = false; NS.UpdateWarning()')
    check('icons only on -> mini all', g.ev('NgcFarmBuffCharDB.iconsOnly') is None and g.ev('NgcFarmBuffDB.mini.on') is True
          and g.ev('NgcFarmBuffDB.mini.show') == 'all' and any('Show icons only' in m for m in g.chat()))
    check('icons only on -> icons shown, reminder hidden', g.ev('NgcFarmBuffMini:IsShown()') is True and mini_icons(g) == 1
          and g.ev('NgcFarmBuffWarning:IsShown()') is False)
    # Mini already set up (the user's account: on, single buff): left as it is, no note.
    g = Game(MINI_SETUP + '\nNgcFarmBuffDB = { mini = { on = true, show = "next", size = 40, pos = { "TOPLEFT", "BOTTOMLEFT", 300, 500 } } }'
             '\nNgcFarmBuffCharDB = { iconsOnly = true }').load().login()
    check('icons only + mini set up: mini unchanged', g.ev('NgcFarmBuffCharDB.iconsOnly') is None and g.ev('NgcFarmBuffDB.mini.show') == 'next'
          and g.ev('NgcFarmBuffDB.mini.size') == 40 and g.ev('NgcFarmBuffDB.mini.pos[3]') == 300
          and not any('Show icons only' in m for m in g.chat()))
    # Off: just dropped, the text reminder as before, mini stays off.
    g = Game(MINI_SETUP + '\nNgcFarmBuffCharDB = { iconsOnly = false, warnScale = 1.5, warnPos = { "TOP", "TOP", 0, -120 } }').load().login()
    g.run('NgcFarmBuffCharDB.hideUnreachable = false; NS.UpdateWarning()')
    check('icons only off: dropped, text reminder', g.ev('NgcFarmBuffCharDB.iconsOnly') is None and g.ev('NgcFarmBuffDB.mini.on') is False
          and g.ev('NgcFarmBuffWarning:IsShown()') is True and 'Arcane Intellect' in (g.ev('NgcFarmBuffWarning.__regions[2]:GetText()') or '')
          and g.ev('NgcFarmBuffCharDB.warnScale') == 1.5 and g.ev('NgcFarmBuffCharDB.warnPos[4]') == -120, g.ev('NgcFarmBuffWarning.__regions[2]:GetText()'))
    # Reset and a reload never bring it back.
    g.run('SlashCmdList.NGCFARMBUFF("reset")')
    g2 = reload(g, MINI_SETUP)
    check('icons only: not back after reset / reload', g2.ev('NgcFarmBuffCharDB.iconsOnly') is None)


PARTY_ROWS = r'''(function()
  local out = {}
  for _, f in ipairs(ALL_FRAMES) do
    local p = rawget(f, "party")
    if p and rawget(f, "data") and f:IsShown() then
      out[#out + 1] = f.data.name .. "=" .. (p:IsShown() and (p:GetChecked() and "on" or "off") or "none")
    end
  end
  table.sort(out)
  return table.concat(out, ",")
end)()'''


def run_party():
    setup = MINI_SETUP + '''
SPELLBOOK[#SPELLBOOK + 1] = { id = 6117, name = "Mage Armor" }; STATE.known[6117] = true; SPELLNAMES[6117] = "Mage Armor"
PLAYERBUFFS["Mage Armor"] = true'''
    g = session(setup).login()
    g.run('NgcFarmBuffCharDB.hideUnreachable = false')
    e = lambda key, f: g.ev(f'(function() for _, e in ipairs(NS.active) do if e.key == "{key}" then return e.{f} end end end)()')
    check('party: group buff can go on party, armor cannot', e('arcaneint', 'partyCapable') is True and e('magearmor', 'partyCapable') is False)
    check('party: ticked by default, casts on the Tank', e('arcaneint', 'party') is True and g.press() == 'spell:Arcane Intellect@party1')
    # Options: checkbox only on the party buff, header wrapped to the window.
    g.run('NgcFarmBuffOptions:Show(); NS.ShowOptionsTab(1); NS.RefreshOptions()')
    rows = g.ev(PARTY_ROWS)
    check('only on self: checkbox only where it can go on party, unticked', 'Arcane Intellect=off' in rows and 'Mage Armor=none' in rows, rows)
    hint = g.ev(r'''(function() for _, f in ipairs(ALL_FRAMES) do for _, r in ipairs(rawget(f, "__regions") or {}) do
      local t = rawget(r, "__text")
      if type(t) == "string" and t:find("arrows move") then
        local right = false
        for _, p in ipairs(rawget(r, "__points") or {}) do if p[1] == "RIGHT" then right = true end end
        return tostring(right) .. "," .. tostring(rawget(r, "__wrap")) end end end end)()''')
    check('buffs tab: description wraps to the window width', hint == 'true,true', hint)
    # Untick: only on yourself; the Tank is not buffed or warned about.
    g.run('for _, f in ipairs(ALL_FRAMES) do if rawget(f, "party") and rawget(f, "data") and f.data.entry and f.data.entry.key == "arcaneint" then '
          'f.party:SetChecked(true); f.party.__scripts.OnClick(f.party) end end')
    check('party off: saved per buff', g.ev('NgcFarmBuffCharDB.partyOff.arcaneint') is True and e('arcaneint', 'target') == 'self')
    check('party off: Tank skipped by key and reminder', g.press() == 'none' and g.ev('#NS.Planner.Lacking()') == 0)
    g.run('PLAYERBUFFS["Arcane Intellect"] = nil')
    check('party off: still cast on yourself', g.press() == 'spell:Arcane Intellect@player')
    g.run('PLAYERBUFFS["Arcane Intellect"] = true; NS.RefreshOptions()')
    check('only on self: ticked, target shows self', 'Arcane Intellect=on' in g.ev(PARTY_ROWS))
    # Kept after a reload; ticking again goes back to the group target chosen before.
    g.run('NgcFarmBuffCharDB.target.arcaneint = "mana"; NS.Rebuild()')
    g2 = reload(g, setup)
    g2.run('NgcFarmBuffCharDB.hideUnreachable = false')
    check('party off: kept after reload', g2.ev('NgcFarmBuffCharDB.partyOff.arcaneint') is True and g2.press() == 'none')
    g2.run('for _, e in ipairs(NS.active) do if e.key == "arcaneint" then NS.SetParty(e, true) end end')
    check('party on again: group target kept (mana users)', g2.ev('NgcFarmBuffCharDB.partyOff.arcaneint') is None
          and g2.ev('(function() for _, e in ipairs(NS.active) do if e.key == "arcaneint" then return e.target end end end)()') == 'mana'
          and g2.press() == 'spell:Arcane Intellect@party1')
    # Older settings: "self" chosen with the target button becomes party off, same behaviour.
    g3 = Game(setup + '\nNgcFarmBuffCharDB = { target = { arcaneint = "self", magearmor = "self" }, disabled = {}, order = { "magearmor", "arcaneint" } }').load().login()
    g3.run('NgcFarmBuffCharDB.hideUnreachable = false')
    check('old target self -> party off', g3.ev('NgcFarmBuffCharDB.partyOff.arcaneint') is True and g3.ev('NgcFarmBuffCharDB.target.arcaneint') is None
          and g3.ev('NgcFarmBuffCharDB.target.magearmor') == 'self' and g3.press() == 'none'
          and g3.ev('NgcFarmBuffCharDB.order[1]') == 'magearmor')
    # Target button on a party buff: group <-> mana users only.
    g4 = session(setup).login()
    g4.run('NgcFarmBuffOptions:Show(); NS.ShowOptionsTab(1); NS.RefreshOptions()')
    click = r'''(function() for _, f in ipairs(ALL_FRAMES) do if rawget(f, "party") and rawget(f, "data") and f.data.entry and f.data.entry.key == "arcaneint" then
      f.target.__scripts.OnClick(f.target) return NgcFarmBuffCharDB.target.arcaneint end end end)()'''
    seq = [g4.ev(click) for _ in range(3)]
    check('target button: group / mana users only', seq == ['mana', 'any', 'mana'], seq)


RADIOS = r'''(function()
  local out = {}
  for _, f in ipairs(ALL_FRAMES) do
    local l = rawget(f, "label")
    local t = l and rawget(l, "__text")
    if t == "All missing buffs" or t == "Single buff (next to cast)" then out[t] = f end
  end
  return out
end)()'''


def run_mini_radio():
    g = active(MAGE, 'NgcFarmBuffCharDB.stealthFirst = false; NgcFarmBuffCharDB.hideUnreachable = false; PARTY[1].range = true')
    g.run('NS.Mini.SetOn(true); NgcFarmBuffOptions:Show(); NS.ShowOptionsTab(2); NS.RefreshOptions()')
    g.run('RB = ' + RADIOS)
    state = lambda: (g.ev('RB["All missing buffs"]:GetChecked()'), g.ev('RB["Single buff (next to cast)"]:GetChecked()'),
                     g.ev('NgcFarmBuffDB.mini.show'), mini_icons(g))
    # A click as WoW does it: the button flips its own tick first, then OnClick runs.
    click = lambda name: g.run(f'local b = RB["{name}"]; b:SetChecked(not b:GetChecked()); b.__scripts.OnClick(b)')
    n = g.ev('#NS.Planner.Lacking()')
    check('radio: default all selected', state() == (True, False, 'all', n) and n > 1, state())
    check('radio: radio look', g.ev('RB["All missing buffs"]:GetCheckedTexture().__tex') == 'Interface\\Buttons\\UI-RadioButton')
    click('Single buff (next to cast)')
    check('radio: single selected, icons follow', state() == (False, True, 'next', 1), state())
    click('Single buff (next to cast)')
    check('radio: clicking the selected one keeps it', state() == (False, True, 'next', 1), state())
    click('All missing buffs')
    check('radio: back to all, icons follow', state() == (True, False, 'all', n), state())
    click('All missing buffs')
    check('radio: never none selected', state() == (True, False, 'all', n), state())
    g.run('SlashCmdList.NGCFARMBUFF("mini next")')
    check('radio: slash keeps the buttons in step', state() == (False, True, 'next', 1), state())


# 1.10.0: a click on a reminder icon opens the item picker for that kind of item.
PICKER_BAGS = r"""
ITEMS[4457] = 3; ITEMS[3241] = 4; ITEMS[20744] = 1
BAGORDER = { 8364, 8926, 8984, 2871, 2287, 4457, 3241, 20744 }
FOODS[4457] = { use = "Restores 552 health over 21 sec.  If you spend at least 10 seconds eating you will become well fed and gain 6 Stamina and Spirit for 15 min.", spell = 433 }
"""
MENU_CAPTURE = r"""
MENU = nil; MENUS = 0
MenuUtil.CreateContextMenu = function(owner, gen)
  local root = { items = {} }
  function root:CreateTitle(t) table.insert(self.items, { title = t }) end
  function root:CreateRadio(t, is, set, v) table.insert(self.items, { text = t, is = is, set = set, value = v }) end
  gen(owner, root); MENU = root; MENUS = MENUS + 1
end
function MenuValues() local o = {} for _, x in ipairs(MENU.items) do if x.value then o[#o+1] = x.value end end return table.concat(o, ",") end
function MenuTitle() return MENU.items[1].title end
function MenuPick(v) for _, x in ipairs(MENU.items) do if x.value == v then x.set(v) return end end error("no " .. v) end
function MenuChecked() for _, x in ipairs(MENU.items) do if x.value and x.is(x.value) then return x.value end end end
function MiniIcon(test)
  for _, b in ipairs(NS.Mini.icons) do if b:IsShown() and b.entry and test(b.entry) then return b end end
end
function Click(b, alt) STATE.alt = alt or false; b.__scripts.OnMouseDown(b, "LeftButton"); b.__scripts.OnMouseUp(b, "LeftButton"); STATE.alt = false end
"""
FOOD_ICON = 'MiniIcon(function(r) return r.e.food end)'
def POISON_ICON(hand): return f'MiniIcon(function(r) return r.e.item and r.slot == {hand} and NS.Weapons.KindOf(r.e.item) == "poison" end)'
def STONE_ICON(hand): return f'MiniIcon(function(r) return r.e.item and r.slot == {hand} and NS.Weapons.KindOf(r.e.item) ~= "poison" end)'


def run_picker():
    g = active(PICKER_BAGS, 'NgcFarmBuffCharDB.stealthFirst = false; NgcFarmBuffCharDB.offItem = 2871')
    g.run(MENU_CAPTURE + 'NS.Mini.SetOn(true); NS.UpdateWarning()')
    check('picker: food icon clickable without Alt', g.ev(FOOD_ICON + '.__click') is True and g.ev(FOOD_ICON + '.pick') is True)
    g.run(f'Click({FOOD_ICON})')
    check('picker: food menu opens', g.ev('MENUS') == 1 and g.ev('MenuTitle()') == 'Buff food', g.ev('MENUS'))
    check('picker: only buff food in the bags (no poisons, stones, recovery food), None first',
          g.ev('MenuValues()') == '0,8364,4457', g.ev('MenuValues()'))
    check('picker: current choice checked', g.ev('MenuChecked()') == 8364)
    check('picker: label icon, name, count', '|Ticon4457:16|t Item4457  (3)' in g.ev('MENU.items[4].text'), g.ev('MENU.items[4].text'))
    g.run('MenuPick(4457)')
    check('picker: food saved as item id', g.ev('NgcFarmBuffCharDB.food') == 4457)
    check('picker: reminder updated at once', g.ev(FOOD_ICON + '.entry.e.food') == 4457)
    check('picker: choosing used nothing', g.ev('NgcFarmBuffButton.__attrs.type') is None
          and g.ev('NgcFarmBuffFoodButton.__attrs.type') is None and g.ev(NOTHING_SECURE) is True)
    # Poisons: per hand, only poisons.
    g.run(f'Click({POISON_ICON(16)})')
    check('picker: main hand poison menu', g.ev('MenuTitle()') == 'Main hand poison' and g.ev('MenuValues()') == '0,8926,8984',
          (g.ev('MenuTitle()'), g.ev('MenuValues()')))
    g.run('MenuPick(8984)')
    check('picker: main hand poison saved, off hand kept', g.ev('NgcFarmBuffCharDB.mainPoison') == 8984
          and g.ev('NgcFarmBuffCharDB.offPoison') == 8984 and g.ev(POISON_ICON(16) + '.entry.e.item') == 8984)
    g.run(f'Click({POISON_ICON(17)})')
    check('picker: off hand poison menu', g.ev('MenuTitle()') == 'Off hand poison' and g.ev('MenuValues()') == '0,8926,8984')
    g.run('MenuPick(8926)')
    check('picker: off hand poison saved, main hand kept', g.ev('NgcFarmBuffCharDB.offPoison') == 8926
          and g.ev('NgcFarmBuffCharDB.mainPoison') == 8984)
    # Stones: per hand, fitting the weapon (daggers: no weightstone), no poisons or food.
    g.run(f'Click({STONE_ICON(17)})')
    check('picker: off hand stone menu, no weightstone on a dagger', g.ev('MenuTitle()').startswith('Off hand item')
          and g.ev('MenuValues()') == '0,2871,20744', g.ev('MenuValues()'))
    g.run('WEAPONS[16] = 1003; NgcFarmBuffCharDB.mainItem = 20744; FireEvent("PLAYER_EQUIPMENT_CHANGED"); NS.UpdateWarning()')
    g.run(f'Click({STONE_ICON(16)})')
    check('picker: mace in main hand -> weightstone, not sharpening stone', g.ev('MenuValues()') == '0,3241,20744', g.ev('MenuValues()'))
    g.run('WEAPONS[16] = 1001; NgcFarmBuffCharDB.mainItem = 2871; NS.UpdateWarning()')
    g.run(f'Click({STONE_ICON(17)}); MenuPick(0)')
    check('picker: None clears the hand item', g.ev('NgcFarmBuffCharDB.offItem') is None
          and g.ev(STONE_ICON(17)) is None and g.ev('NgcFarmBuffCharDB.mainItem') == 2871)
    # Alt or a drag never opens the menu.
    n = g.ev('MENUS')
    g.run(f'Click({FOOD_ICON}, true)')
    g.run('NgcFarmBuffMini.__left = 300; NgcFarmBuffMini.__top = 500')
    g.run(f'local b = {FOOD_ICON}; STATE.alt = true; b.__scripts.OnMouseDown(b, "LeftButton"); b.__scripts.OnDragStart(b); '
          'b.__scripts.OnDragStop(b); STATE.alt = false; b.__scripts.OnMouseUp(b, "LeftButton")')
    check('picker: Alt click / drag moves, no menu', g.ev('MENUS') == n)
    # Spells have nothing to choose: clicks go through.
    g.run('NS.Mini.Update({ { e = { spell = 1459 }, unit = "player" } })')
    check('picker: spell icon has no menu, clicks pass', g.ev('NS.Mini.icons[1].pick') is False and g.ev('NS.Mini.icons[1].__click') is False)
    g.run('Click(NS.Mini.icons[1])')
    check('picker: spell click opens nothing', g.ev('MENUS') == n)
    g.run('NS.UpdateWarning()')

    # Not in bags: shown as such, never replaced by another item; the key passes it over.
    g.run('ITEMS[4457] = 0; NS.UpdateWarning()')
    check('short: food kept, not swapped', g.ev('NgcFarmBuffCharDB.food') == 4457)
    check('short: icon says not in bags', g.ev(FOOD_ICON + '.entry.short') is True)
    g.run(f'local b = {FOOD_ICON}; b.__scripts.OnEnter(b)')
    tip = g.ev('table.concat(GameTooltip.lines, "|")')
    check('short: tooltip', 'Not in bags' in tip and 'Item4457' in tip and 'Click: choose buff food' in tip, tip)
    check('short: comes after what the key does', g.ev('NS.Planner.Lacking()[#NS.Planner.Lacking()].short') is True)
    g.run(f'Click({FOOD_ICON})')
    check('short: menu marks the missing choice', 'not in bags' in g.ev('MENU.items[#MENU.items].title'))
    g.run('ITEMS[8984] = 0; NS.UpdateWarning()')
    check('short: main hand poison not in bags shown, not swapped',
          g.ev(POISON_ICON(16) + '.entry.short') is True and g.ev(POISON_ICON(16) + '.entry.e.item') == 8984
          and g.ev('NgcFarmBuffCharDB.mainPoison') == 8984)
    g.run(f'Click({POISON_ICON(16)})')
    check('short: poison menu lists only poisons in the bags', g.ev('MenuValues()') == '0,8926', g.ev('MenuValues()'))
    r = g.press()
    check('short: key swaps nothing in (no other food, no other poison on the main hand)',
          not r.startswith('item:item:8364') and r != 'weapon:item:8926@16', r)
    # Survives /reload.
    g2 = reload(g, OLD_OFF + ROGUE + PICKER_BAGS + 'ITEMS[4457] = 0; ITEMS[8984] = 0')
    check('picker: choices survive /reload', g2.ev('NgcFarmBuffCharDB.food') == 4457 and g2.ev('NgcFarmBuffCharDB.mainPoison') == 8984
          and g2.ev('NgcFarmBuffCharDB.offPoison') == 8926 and g2.ev('NgcFarmBuffCharDB.offItem') is None)

    # The text reminder's icon: clickable for an item, Alt hands it to the drag.
    g = active(PICKER_BAGS, 'NgcFarmBuffCharDB.stealthFirst = false')
    g.run(MENU_CAPTURE + 'NS.UpdateWarning()')
    check('warning icon: food first, clickable', g.ev('NS.warningIcon.entry.e.food') == 8364 and g.ev('NS.warningIcon.__mouse') is True)
    g.run('NS.warningIcon.__scripts.OnMouseUp(NS.warningIcon, "LeftButton")')
    check('warning icon: opens the food menu', g.ev('MENUS') == 1 and g.ev('MenuValues()') == '0,8364,4457')
    g.run('STATE.alt = true; FireEvent("MODIFIER_STATE_CHANGED", "LALT", 1)')
    check('warning icon: Alt -> drag, no menu', g.ev('NS.warningIcon.__mouse') is False)
    g.run('STATE.alt = false; FireEvent("MODIFIER_STATE_CHANGED", "LALT", 0); ITEMS[8364] = 0; NS.UpdateWarning()')
    texts = g.ev('(function() for _, r in ipairs(rawget(NgcFarmBuffWarning, "__regions") or {}) do local t = rawget(r, "__text") if t then return t end end end)()')
    check('warning: first line is what the key does', texts is not None and 'Item8926' in texts, texts)
    check('warning: food not in bags is not the first line while the key has work', 'not in bags' not in (texts or ''), texts)
    g.run('NgcFarmBuffCharDB.mainPoison = nil; NgcFarmBuffCharDB.offPoison = nil; NgcFarmBuffCharDB.mainItem = nil; NS.UpdateWarning()')
    texts = g.ev('(function() for _, r in ipairs(rawget(NgcFarmBuffWarning, "__regions") or {}) do local t = rawget(r, "__text") if t then return t end end end)()')
    check('warning: only the missing food left -> "not in bags" line, icon still opens the menu',
          texts == 'Well Fed (Item8364) - not in bags' and g.ev('NS.warningIcon.__mouse') is True, texts)



def run_cooldown():
    g = session(MINI_SETUP).login()
    g.run('''MOCK_METHODS.SetCooldown = function(s, a, b) s.__cd = a .. "+" .. b end
MOCK_METHODS.Clear = function(s) s.__cd = "" end
MOCK_METHODS.SetHideCountdownNumbers = function(s, v) s.__nonum = v end
MYCD, GCD, ITEMCD = nil, nil, nil
C_Spell.GetSpellCooldown = function(id)
  local own = id ~= 61304 and MYCD
  local d = own or GCD
  if d then return { isActive = true, isOnGCD = not own, startTime = NOW, duration = d } end
  return { isActive = false, isOnGCD = false, startTime = 0, duration = 0 }
end
C_Item.GetItemCooldown = function() if ITEMCD then return NOW, ITEMCD, 1 end return 0, 0, 1 end
NS.UpdateWarning()''')
    w, b = 'NS.warningCooldown', 'NS.Mini.icons[1].cd'
    check('cooldown: none when ready', g.ev(w + '.__cd') == '')
    g.run('GCD = 1.5; FireEvent("SPELL_UPDATE_COOLDOWN")')
    check('cooldown: text icon shows the global cooldown, no numbers', g.ev(w + '.__cd') == '100+1.5' and g.ev(w + '.__nonum') is True, g.ev(w + '.__cd'))
    g.run('GCD = nil; NS.Mini.SetOn(true); GCD = 1.5; FireEvent("SPELL_UPDATE_COOLDOWN")')
    check('cooldown: mini icon shows the global cooldown', g.ev(b + '.__cd') == '100+1.5' and g.ev(b + '.__nonum') is True)
    check('cooldown: the sweep never takes the mouse', g.ev(b + '.__mouse') is False and g.ev(w + '.__mouse') is False)
    g.run('MYCD = 10; FireEvent("SPELL_UPDATE_COOLDOWN")')
    check('cooldown: own cooldown wins when longer, with numbers', g.ev(b + '.__cd') == '100+10' and g.ev(b + '.__nonum') is False)
    g.run('MYCD = 1; NS.UpdateWarning()')
    check('cooldown: the later end wins', g.ev(b + '.__cd') == '100+1.5')
    g.run('MYCD, GCD = nil, nil; FireEvent("SPELL_UPDATE_COOLDOWN")')
    check('cooldown: cleared when ready', g.ev(b + '.__cd') == '')
    g.run('ITEMCD = 60; NS.Mini.Update({ { e = { item = 8926 }, slot = 16 }, { e = { food = 8364 }, short = true },'
          ' { e = { spell = 467, watched = true }, unit = "player" }, { e = { spell = 467 }, sample = true } })')
    check('cooldown: item cooldown', g.ev(b + '.__cd') == '100+60')
    g.run('GCD = 1.5; FireEvent("BAG_UPDATE_COOLDOWN")')
    check('cooldown: none on not-in-bags, watched, sample',
          all(g.ev(f'NS.Mini.icons[{i}].cd.__cd') == '' for i in (2, 3, 4)))
    # A Dense Sharpening Stone chosen for the main hand, through the real list.
    g.run('GCD, ITEMCD = 1.5, nil; ITEMS[12404] = 5; NgcFarmBuffCharDB.mainItem = 12404; NS.UpdateWarning()')
    stone = """(function() for _, b in ipairs(NS.Mini.icons) do
      if b:IsShown() and b.entry.e.item == 12404 then return b.cd.__cd end end return "no icon" end)()"""
    check('cooldown: sharpening stone, global cooldown', g.ev(stone) == '100+1.5', g.ev(stone))
    g.run('ITEMCD = 3; FireEvent("BAG_UPDATE_COOLDOWN")')
    check('cooldown: sharpening stone, its own cooldown', g.ev(stone) == '100+3', g.ev(stone))
    g.run('GCD = 0.5; NOW = 200; C_Spell.GetSpellCooldown = function() return { isActive = true, startTime = 100, duration = 10 } end; ITEMCD = nil; FireEvent("SPELL_UPDATE_COOLDOWN")')
    check('cooldown: an ended one is not shown', g.ev(b + '.__cd') == '')


def run_tooltip():
    g = session(MINI_SETUP).login()
    g.run('''
        function GameTooltip:SetOwner(o) self.owner = o end
        function GameTooltip:IsOwned(o) return self.owner == o end
        for _, f in ipairs(ALL_FRAMES) do
            local label = rawget(f, "label")
            if type(label) == "table" and (rawget(label, "__text") or ""):find("Stealth before", 1, true) then
                f.__scripts.OnEnter(f)
                break
            end
        end
    ''')
    for held in (False, True, False):
        g.run(f'STATE.shift = {str(held).lower()}; FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT")')
        lines = g.ev('table.concat(GameTooltip.lines, "|")')
        check('Stealth tooltip follows Shift', ('Hold Shift for details' in lines) != held and ('/ngcbuff diag' in lines) == held, lines)


def main():
    for fn in (run_startup, run_food_key, run_planner, run_buffs, run_settings, run_module_and_ui, run_slash, run_mini, run_mini_single, run_icons_only_removed, run_party, run_mini_radio, run_picker, run_cooldown, run_tooltip):
        try:
            fn()
        except Exception as e:  # a Lua error ends that group, the others still run
            FAILED.append(fn.__name__)
            print(f'ERROR in {fn.__name__}: {e}')
    print(f'{len(PASSED)} passed, {len(FAILED)} failed')
    sys.exit(1 if FAILED else 0)


if __name__ == '__main__':
    main()
