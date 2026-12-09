"""Loads NgcFarm_Buff (every file of the TOC, in order) into a fresh Lua 5.1 runtime with the mock
WoW API. Used by run_tests.py."""
import os
import lupa.lua51 as L

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)


def toc_files():
    out = []
    for line in open(os.path.join(ROOT, 'NgcFarm_Buff.toc'), encoding='utf-8'):
        line = line.strip()
        if line.endswith('.lua'):
            out.append(line.replace('\\', '/'))
    return out


class Game:
    """One game session: set up saved variables and addons, then login()."""

    def __init__(self, setup='', ngcfarm=True):
        self.lua = L.LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(open(os.path.join(HERE, 'mock.lua'), encoding='utf-8').read())
        self.lua.execute(open(os.path.join(HERE, 'mock_ext.lua'), encoding='utf-8').read())
        self.lua.execute(r'''
time = function() return 1765280000 + NOW end
date = function(f, t) return os.date(f, t) end
MODULES = {}
''')
        if ngcfarm:
            self.lua.execute('NgcFarmAPI = { RegisterModule = function(m) MODULES[m.id] = m end, Open = function() end }')
        if setup:
            self.lua.execute(setup)
        self.G = self.lua.globals()

    def load(self):
        self.lua.execute('NS = {}')
        load = self.lua.eval('function(src, name, ns) local f = assert(loadstring(src, "@" .. name)); f("NgcFarm_Buff", ns) end')
        for f in toc_files():
            load(open(os.path.join(ROOT, f), encoding='utf-8').read(), f, self.G.NS)
        self.lua.execute('FireEvent("ADDON_LOADED", "NgcFarm_Buff")')
        return self

    def login(self):
        self.lua.execute('FireEvent("PLAYER_LOGIN"); FireEvent("PLAYER_ENTERING_WORLD")')
        return self

    def run(self, code):
        return self.lua.execute(code)

    def ev(self, expr):
        return self.lua.eval(expr)

    def press(self):
        """One keypress: PreClick, read the button, PostClick. Returns a description of what the
        secure template would do."""
        return self.lua.eval(r'''(function()
  local b = NgcFarmBuffButton
  b.__scripts.PreClick(b, "LeftButton", true)
  local a = b.__attrs
  local r
  if a.type == "spell" then r = "spell:" .. tostring(C_Spell.GetSpellName(a.spell) or a.spell) .. "@" .. tostring(a.unit or "player")
  elseif a.type == "item" and a["target-slot"] then r = "weapon:" .. tostring(a.item) .. "@" .. tostring(a["target-slot"])
  elseif a.type == "item" then r = "item:" .. tostring(a.item)
  else r = "none" end
  b.__scripts.PostClick(b, "LeftButton", true)
  if a.type then error("PostClick left the button armed") end
  return r
end)()''')

    def chat(self):
        return [self.G.CHAT[i] for i in range(1, len(self.G.CHAT) + 1)]
