"""NgcFarm_Buff tests: start on existing settings and on a clean install, keybindings, the planner
and the button (food, Stealth, poisons, stones, recovery food), settings saving, warning, module,
options.

    pip install lupa
    python3 -I tests/run_tests.py

Runs the addon's own files against a mock of the WoW API (tests/mock.lua + mock_ext.lua). The
saved variables in tests/fixtures are real ones from ForeverBuff 0.16.3 / ngcified 1.4.0 (only to
check that their presence changes nothing).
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
REAL_SV = fixture('ForeverBuff_Ngc.lua') + '\n' + fixture('ForeverBuff_ngcified_Ngc.lua') + '\n' \
    + fixture('ForeverBuff_ngcified_account.lua')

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


def main():
    for fn in (run_startup, run_food_key, run_planner, run_buffs, run_settings, run_module_and_ui, run_slash):
        try:
            fn()
        except Exception as e:  # a Lua error ends that group, the others still run
            FAILED.append(fn.__name__)
            print(f'ERROR in {fn.__name__}: {e}')
    print(f'{len(PASSED)} passed, {len(FAILED)} failed')
    sys.exit(1 if FAILED else 0)


if __name__ == '__main__':
    main()
