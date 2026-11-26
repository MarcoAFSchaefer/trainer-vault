-- Checks for Trainer Vault: stand-ins for the engine modules it asks for, a
-- stand-in game whose "continue" reads SaveData.load, and a stand-in store.
local OUT = os.getenv("TEST_OUT") or "/tmp/vault_out"
local DIR = assert(os.getenv("VAULT_MOD"), "VAULT_MOD")
local G = love.graphics
function love.errorhandler(msg) print("HARNESS ERROR", msg, debug.traceback()); return function() return 1 end end
local function check(cond, msg) if not cond then error("CHECK FAILED: " .. msg, 2) end; print("ok  " .. msg) end
local function copy(v) if type(v) ~= "table" then return v end local t = {} for k, x in pairs(v) do t[k] = copy(x) end return t end

function love.load()
  os.execute("mkdir -p " .. OUT)
  local disk = { map = "FR_PALLET_TOWN", x = 1, y = 1, party = { { level = 5, hp = 20, maxHp = 20 } }, boxed = 0,
    playTime = { hours = 1, minutes = 2, seconds = 3 }, meta = { savedAt = os.time() - 600, playthroughId = "save-a" } }
  local battle, mapNow = false, "FR_PALLET_TOWN"
  local written = 0
  local SaveData = { load = function() return copy(disk) end, loadOptions = function() return {} end,
    buildMeta = function(_, previous) local m = copy(previous or {}); m.savedAt = os.time(); return m end,
    save = function() written = written + 1 end }
  package.preload["src.core.SaveData"] = function() return SaveData end
  package.preload["src.core.game3.save_schema_firered"] = function() return {
    toSaveTable = function(s) return { map = s.map, x = s.x, y = s.y, party = copy(s.party), boxed = s.storage.n, playTime = copy(s.playtime), meta = copy(s.meta) } end } end
  package.preload["src.core.game3.battle"] = function() return { isActive = function() return battle end } end
  package.preload["src.core.game3.map"] = function() return setmetatable({}, { __index = function(_, k) if k == "current" then return mapNow end end }) end
  package.preload["src.core.game3.storage"] = function() return { countTotalMons = function(st) return st.n end } end
  package.preload["src.core.game3.player"] = function() return {} end
  package.preload["src.core.game3.runtime"] = function() return {} end
  package.preload["src.core.game3.scripting.space"] = function() return {} end
  package.preload["src.core.game3.ghosts"] = function() return { clear = function() end } end

  local game = { phase = "boot", allowed = true }
  function game:quickSaveAllowed() return self.allowed end
  function game:_tearDownField() self.torn = (self.torn or 0) + 1 end
  local events = {}
  function game:_handleBootAction()
    local save = SaveData.load()
    self.session = { map = save.map, x = save.x, y = save.y, party = copy(save.party), storage = { n = save.boxed }, playtime = copy(save.playTime), meta = copy(save.meta) }
    self.save = { meta = copy(save.meta) }
    mapNow = save.map
    self.phase = "field"
    if events["save.loaded"] then events["save.loaded"]({}) end
  end

  local stores, cache, hooks, options = {}, {}, {}, { language = os.getenv("TEST_LANG") or "en", keep = "5" }
  local function read(name) local f = io.open(DIR .. "/" .. name, "rb"); if not f then return nil end local s = f:read("*a"); f:close(); return s end
  local panels = {}
  local pilotBot = { running = false, mode = "hunt" }
  local registry = { trainer_desk = { exports = { dock = { api = 1, active = function() return true end,
    register = function(def) panels[def.id] = def end, unregister = function(id) panels[id] = nil end, theme = function() return { colors = {} } end } } },
    trainer_pilot = { exports = { bot = pilotBot } } }
  local mod = { id = "trainer_vault", exports = {}, generation = 3 }
  mod.read = function(_, n) return read(n) end
  mod.options = { define = function(_, rows) for _, row in ipairs(rows) do if options[row.key] == nil then options[row.key] = row.default end end end,
    get = function(_, k) return options[k] end }
  mod.hooks = { wrap = function(_, n, f) hooks[n] = f end }
  mod.events = { on = function(_, n, f) events[n] = f end }
  mod.log = { warn = function(_, f, ...) print("WARN", f:format(...)) end, info = function() end }
  mod.cache = { read = function(_, k) return cache[k] end, write = function(_, k, v) cache[k] = v return true end }
  mod.find = function(id) return registry[id] end
  mod.storage = {
    context = function(_, g) return g.save and { playthroughId = g.save.meta.playthroughId } or nil end,
    read = function(_, g, key) local t = stores[g.save.meta.playthroughId] return t and copy(t[key]) or nil end,
    write = function(_, g, key, value) local id = g.save.meta.playthroughId; stores[id] = stores[id] or {}; stores[id][key] = copy(value) return true end,
    delete = function(_, g, key) local t = stores[g.save.meta.playthroughId]; if t then t[key] = nil end return true end }
  assert(loadstring(read("main.lua"), "@trainer_vault/main.lua"))()(mod)
  local dbg, vault = mod.exports.debug, mod.exports.vault
  local function step(n) for _ = 1, n or 1 do hooks["core.update"](function() end, game, 1 / 60) end end
  local function key(name) hooks["input.key"](function() end, game, { phase = "pressed", key = name }) end
  local function snaps() local n = 0 for k in pairs(stores["save-a"] or {}) do if k:find("^snap/") then n = n + 1 end end return n end
  local function reasons() local t = {} for _, row in ipairs(vault.list()) do t[#t + 1] = row.reason end return table.concat(t, ",") end

  -- continue: nothing kept yet, so nothing to say
  game:_handleBootAction(); step(3)
  check(dbg.notice() == nil and #vault.list() == 0, "a save with no temporary saves opens quietly")

  -- F5 keeps one; the real save is not written
  game.session.x = 7; key("f5"); step(1)
  check(#vault.list() == 1 and snaps() == 1 and written == 0 and vault.list()[1].reason == "manual", "F5 keeps a temporary save and writes no real save")
  check(vault.list()[1].place == "Pallet Town", "the place is named from the map: " .. tostring(vault.list()[1].place))

  -- where the game offers no save, nothing is kept
  game.allowed = false; key("f5"); step(1)
  check(#vault.list() == 1, "nothing is kept where the game would not offer a save")
  game.allowed = true

  -- a catch: one more owned after a battle
  battle = true; step(2); game.session.storage.n = 1; battle = false
  game.allowed = false; step(3)
  check(#vault.list() == 1 and dbg.pending() == "capture", "a catch waits for the first moment a save is possible")
  game.allowed = true; step(1)
  check(reasons() == "manual,capture", "then it is kept: " .. reasons())
  -- a level up
  battle = true; step(2); game.session.party[1].level = 6; game.session.party[1].hp = 3; battle = false; step(2)
  check(reasons() == "manual,capture,level", "a level up in battle is kept: " .. reasons())
  -- a battle with neither keeps nothing
  battle = true; step(2); battle = false; step(2)
  check(#vault.list() == 3, "a plain battle keeps nothing")
  -- arriving in a town through a route; doors do not count
  mapNow = "FR_PALLET_TOWN_PLAYERS_HOUSE_1F"; step(1); mapNow = "FR_PALLET_TOWN"; step(1)
  check(#vault.list() == 3, "coming out of a house is not an arrival")
  mapNow = "FR_ROUTE_1"; step(1); mapNow = "FR_VIRIDIAN_CITY"; step(1)
  check(reasons() == "manual,capture,level,arrival", "arriving in another town is kept: " .. reasons())
  -- healing at a Center (and not with a potion on the road)
  game.session.party[1].hp = game.session.party[1].maxHp; step(1)
  check(#vault.list() == 4, "healed outside a Center: nothing kept")
  game.session.party[1].hp = 3; step(1)
  mapNow = "FR_VIRIDIAN_CITY_POKEMON_CENTER_1F"; step(1); game.session.party[1].hp = game.session.party[1].maxHp; step(1)
  check(reasons() == "manual,capture,level,arrival,heal", "a heal at a Center is kept: " .. reasons())
  -- an event switched off
  options.ev_level = false
  battle = true; step(2); game.session.party[1].level = 7; battle = false; step(2)
  check(#vault.list() == 5, "an event switched off in the options keeps nothing")
  options.ev_level = true

  -- the oldest leaves when the limit is passed (5 here)
  key("f5"); step(1)
  check(#vault.list() == 5 and snaps() == 5 and vault.list()[1].reason == "capture", "only the newest five stay, files included")

  -- going back: the moment left is kept first, then the game continues from the chosen one
  local target = vault.list()[2]   -- the level up, in Pallet Town at level 6
  game.session.x = 99
  panels["trainer_vault.vault"].draw(0, 480, 432)
  dbg.panel.pointer("down", 420, 0) -- nothing there
  local torn = game.torn or 0
  -- through the panel's own callbacks: twice on the same row (ask, then do)
  local c = G.newCanvas(480, 432)
  local function shot(name) G.setCanvas(c); G.clear(0, 0, 0, 1); panels["trainer_vault.vault"].draw(0, 480, 432); G.setCanvas()
    local f = io.open(OUT .. "/" .. name .. ".png", "wb"); f:write(c:newImageData():encode("png"):getString()); f:close() end
  shot("vault-list")
  -- rows are newest first: the level up is the 4th of 5
  local ry = 74 + 3 * 33 + 15
  dbg.panel.pointer("down", 425, ry); shot("vault-sure"); step(1)
  check((game.torn or 0) == torn, "one press on Go back only asks")
  dbg.panel.pointer("down", 425, ry); step(1)
  check((game.torn or 0) == torn + 1 and game.session.party[1].level == 6 and mapNow == "FR_PALLET_TOWN", "the second press goes back to that moment")
  check(vault.list()[#vault.list()].reason == "back" and written == 0, "the moment left behind was kept first, and the real save is untouched")
  check(dbg.fromTemp() == target.n, "it is known that the game now runs from a temporary save")
  shot("vault-from-temp")
  step(3)
  check(vault.list()[#vault.list()].reason == "back", "loading a temporary save is not itself an event")
  if events["save.writing"] then events["save.writing"]({}) end
  check(dbg.fromTemp() == nil, "saving makes it the real save")

  -- F6: the newest
  game.session.x = 55; key("f6"); step(1)
  check(game.session.x ~= 55, "F6 goes back to the newest temporary save")

  -- Pilot hunting: the clock stands, and starts again after
  local pt = game.session.playtime
  pilotBot.running = true; step(1)
  local h0, m0, s0 = pt.hours, pt.minutes, pt.seconds
  pt.minutes = pt.minutes + 30; step(1)
  check(pt.minutes == m0 and game.session.playTimeMinutes == m0, "play time stands still while Trainer Pilot hunts")
  pilotBot.running = false; step(1); pt.minutes = pt.minutes + 1; step(1)
  check(pt.minutes == m0 + 1, "and runs again after")
  panels["trainer_vault.vault"].draw(0, 480, 432); dbg.panel.pointer("down", 440, 74); step(1)   -- the switch (under the temporary-save line)
  pilotBot.running = true; step(1); pt.minutes = pt.minutes + 5; step(1)
  check(pt.minutes == m0 + 6 and stores["save-a"].settings.huntTime == false, "the panel's switch lets it count, and is kept with the save")
  pilotBot.running = false

  -- closed without saving: a new start of the game finds a temporary save newer than the save
  hooks["core.quit_to_launcher"](function() end)
  game.phase, game.session = "boot", nil
  game:_handleBootAction(); step(2)
  local n = dbg.notice()
  check(n and n.startup == vault.list()[#vault.list()].n, "opening a save older than its newest temporary save says so")
  G.setCanvas(c); G.clear(0.2, 0.4, 0.3, 1); G.setCanvas()
  G.setCanvas(c); hooks["render.hud"](function() end, game, { scale = 2, gameX = 0, gameY = 0, gameWidth = 480 }); G.setCanvas()
  do local f = io.open(OUT .. "/vault-notice.png", "wb"); f:write(c:newImageData():encode("png"):getString()); f:close() end
  local before = #vault.list()
  key("f6"); step(1)
  check(#vault.list() == before and dbg.fromTemp() == n.startup, "F6 continues from it, with nothing more kept (the save is on disk)")
  -- and F7 would have stayed on the save
  hooks["core.quit_to_launcher"](function() end)
  game.phase, game.session = "boot", nil
  game:_handleBootAction(); step(2)
  check(dbg.notice() ~= nil, "the notice again on the next start")
  key("f7"); step(1)
  check(dbg.notice() == nil and dbg.fromTemp() == nil, "F7 dismisses it and stays on the save")
  -- a save newer than every temporary save: quiet
  disk.meta.savedAt = os.time() + 100
  hooks["core.quit_to_launcher"](function() end)
  game.phase, game.session = "boot", nil
  game:_handleBootAction(); step(2)
  check(dbg.notice() == nil, "a save newer than the temporary saves opens quietly")
  check(not (cache.log or ""):find("error", 1, true), "no errors in the log:\n" .. tostring(cache.log))
  print("ALL VAULT CHECKS PASSED")
  love.event.quit(0)
end
