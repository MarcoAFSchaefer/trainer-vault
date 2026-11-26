-- Trainer Vault: temporary saves kept beside the real one.
--
-- A temporary save is the table the game would write as its save, built the
-- way Game3:saveGame builds it, but stored in the mod's per-save store
-- (mod_storage/<game>/<save>/trainer_vault/snap/<n>.lua) and never written
-- to the save file. Going back to one walks the game's own "continue" path
-- with that table in place of the file; it becomes the real save only when
-- the player saves.
--
--   * kept by themselves on a catch, a level up in battle, a heal at a
--     Pokémon Center and on arriving in a town; F5 (or the panel) keeps one now;
--   * the last ones are listed in a Trainer Desk panel, each with a button to
--     go back to it. F6 goes back to the newest. The moment left behind is
--     kept first, so going back never loses anything;
--   * opening a save that is older than its newest temporary save says so
--     over the game: the game was closed without saving;
--   * play time can stand still while Trainer Pilot hunts.
--
-- Works without the other Trainer mods (keys and notices); the list needs
-- Trainer Desk. What happened is written to mod_cache/trainer_vault/log.
return function(mod)
  if mod.generation ~= nil and mod.generation ~= 3 then return end
  local floor, max = math.floor, math.max
  local function load_(name, ...)
    return assert(load(assert(mod:read(name)), "@trainer_vault/" .. name))()(...)
  end

  mod.options:define({
    { key = "language", label = "LANGUAGE", type = "choice", default = "en",
      choices = { { "ENGLISH", "en" }, { "ESPANOL", "es" }, { "PORTUGUES", "pt" }, { "JAPANESE", "ja" } },
      description = "Language of the panel and the notices." },
    { key = "keep", label = "TEMPORARY SAVES KEPT", type = "choice", default = "10",
      choices = { { "5", "5" }, { "10", "10" }, { "20", "20" }, { "30", "30" } },
      description = "How many temporary saves are kept for each save. The oldest leaves when a new one comes." },
    { key = "ev_capture", label = "KEEP ON A CATCH", type = "toggle", default = true, description = "A temporary save after every catch." },
    { key = "ev_level", label = "KEEP ON A LEVEL UP", type = "toggle", default = true, description = "A temporary save after a battle in which a Pokemon went up a level." },
    { key = "ev_heal", label = "KEEP ON A HEAL", type = "toggle", default = true, description = "A temporary save after healing at a Pokemon Center." },
    { key = "ev_arrival", label = "KEEP ON ARRIVING", type = "toggle", default = true, description = "A temporary save on arriving in a town or city, on foot or by Fly." },
  })
  local function option(key)
    local ok, value = pcall(function() return mod.options:get(key) end)
    if ok then return value end
    return nil
  end
  local I18n = load_("i18n.lua", mod, function() return option("language") end)
  local T, F = I18n.T, I18n.F

  local game
  local lines = {}
  local function log(fmt, ...)
    local text = os.date("%H:%M:%S ") .. fmt:format(...)
    lines[#lines + 1] = text
    while #lines > 300 do table.remove(lines, 1) end
    if mod.cache and mod.cache.write then pcall(mod.cache.write, mod.cache, "log", table.concat(lines, "\n") .. "\n") end
  end
  local missing = {}
  local function engine(name)
    local ok, module = pcall(require, name)
    if ok and type(module) == "table" then return module end
    if not missing[name] then missing[name] = true; log("engine module %s is not available: %s", name, tostring(module)) end
    return nil
  end
  local SaveData = engine("src.core.SaveData")
  local Schema = engine("src.core.game3.save_schema_firered")
  local function try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return value end
    return nil
  end

  ---------------------------------------------------------------------------
  -- The store of the save that is open.
  ---------------------------------------------------------------------------
  local store = { id = nil, list = nil, settings = nil }
  local function saveId(g)
    local context = type(mod.storage) == "table" and try(mod.storage.context, mod.storage, g)
    return type(context) == "table" and context.playthroughId or nil
  end
  local function snapKey(n) return ("snap/%04d"):format(n) end
  local function index(g)
    local id = saveId(g)
    if not id then return nil end
    if store.id ~= id or not store.list then
      local data = try(mod.storage.read, mod.storage, g, "index")
      store.list = type(data) == "table" and type(data.list) == "table" and data or { next = 1, list = {} }
      local settings = try(mod.storage.read, mod.storage, g, "settings")
      store.settings = type(settings) == "table" and settings or { huntTime = true }
      store.id = id
    end
    return store.list
  end
  local function writeSettings(g)
    if store.settings and saveId(g) == store.id then pcall(mod.storage.write, mod.storage, g, "settings", store.settings) end
  end

  local function ready(g)
    if type(g) ~= "table" or g.phase ~= "field" or not g.session then return false end
    return try(g.quickSaveAllowed, g) == true
  end
  local function placeName(map)
    local name = tostring(map or "?"):gsub("^%u%u_", ""):gsub("^MAP_", ""):gsub("_", " "):lower()
    return (name:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
  end

  -- The save table of this moment, as Game3:saveGame builds it; nothing is written.
  local function capture(g)
    local session = g.session
    local Runtime = engine("src.core.game3.runtime")
    if Runtime and Runtime.getSession then session = Runtime.getSession() or session end
    local Space = engine("src.core.game3.scripting.space")
    if Space and Space.persistSession then pcall(Space.persistSession, nil, g) end
    local P = engine("src.core.game3.player")
    if P and P.facing and not P.moving and P.cellX == session.x and P.cellY == session.y then
      session.facing = P.facing
      session.surfing = P.surfing == true
      session.underwater = P.underwater == true
      session.biking = P.biking == true
      session.bikeType = P.bikeType
      session.elevation = P.elevation
    end
    local save = Schema.toSaveTable(session)
    local rules = Schema.rulesFor and Schema.rulesFor(session.version)
    if rules and rules.saveLocation then
      local map, x, y, facing = rules.saveLocation(session, g)
      if map then save.map, save.x, save.y, save.facing = map, x, y, facing end
    end
    if SaveData.buildMeta then
      save.meta = SaveData.buildMeta(g.modStatus and g.modStatus.loaded, session.meta or (g.save and g.save.meta), g.sessionStartedAt)
    end
    save.options = nil
    return save
  end

  local notice   -- { lines, till, strong, startup }
  local function say(seconds, strong, ...)
    notice = { lines = { ... }, till = love.timer.getTime() + seconds, strong = strong }
  end

  local function keep(g, reason, quiet)
    if not (SaveData and Schema and ready(g)) then
      if not quiet then say(2, true, T("BUSY")) end
      return false
    end
    local list = index(g)
    if not list then return false end
    local started = love.timer.getTime()
    local built, save, err = pcall(capture, g)
    if not built or type(save) ~= "table" then log("not kept (%s): %s", reason, tostring(built and err or save)) return false end
    local n = list.next
    local done, code, message = mod.storage:write(g, snapKey(n), { save = save })
    if not done then log("not kept (%s): %s %s", reason, tostring(code), tostring(message)) return false end
    local time = save.playTime or save.playtime or {}
    local count, top = 0, 0
    for _, mon in ipairs(type(g.session.party) == "table" and g.session.party or {}) do
      count, top = count + 1, max(top, tonumber(mon.level) or 0)
    end
    list.next = n + 1
    list.list[#list.list + 1] = { n = n, at = os.time(), reason = reason, map = tostring(save.map), place = placeName(save.map),
      note = ("%d Pokémon · Lv %d"):format(count, top), hours = tonumber(time.hours) or 0, minutes = tonumber(time.minutes) or 0 }
    local limit = tonumber(option("keep")) or 10
    while #list.list > limit do
      local old = table.remove(list.list, 1)
      pcall(mod.storage.delete, mod.storage, g, snapKey(old.n))
    end
    mod.storage:write(g, "index", list)
    log("kept #%d (%s) at %s, %d kept, %.0f ms", n, reason, tostring(save.map), #list.list, (love.timer.getTime() - started) * 1000)
    if not quiet then say(2, false, F("KEPT", placeName(save.map))) end
    return true
  end

  -- Back to a temporary save: the game's own "continue", fed this table
  -- instead of the save file. SaveData.load is put back before anything else
  -- runs. The moment left behind is kept first (unless told not to).
  local fromTemp, loadingOurs
  local function goBack(g, n, keepFirst)
    if not (SaveData and Schema and ready(g)) then say(2, true, T("BUSY")) return false end
    local list = index(g)
    local item
    for _, row in ipairs(list and list.list or {}) do if row.n == n then item = row end end
    if not item then return false end
    local data = try(mod.storage.read, mod.storage, g, snapKey(n))
    if not (type(data) == "table" and type(data.save) == "table") then log("not loaded: #%d could not be read", n) say(2, true, T("BUSY")) return false end
    if keepFirst then keep(g, "back", true) end
    local save = data.save
    save.options = try(SaveData.loadOptions)
    local realLoad = SaveData.load
    SaveData.load = function() return save end
    loadingOurs = true
    local done, err = pcall(function()
      g:_tearDownField()
      local Ghosts = engine("src.core.game3.ghosts")
      if Ghosts and Ghosts.clear then pcall(Ghosts.clear) end
      g:_handleBootAction({ action = "continue" })
    end)
    SaveData.load = realLoad
    loadingOurs = false
    if not done then log("LOAD FAILED #%d: %s", n, tostring(err)) say(3, true, T("BUSY")) return false end
    fromTemp = n
    log("loaded #%d (kept %s, %s) at %s, phase %s", n, os.date("%H:%M:%S", item.at), tostring(item.reason), tostring(item.map), tostring(g.phase))
    say(3, false, F("LOADED", item.place or "?", os.date("%H:%M", item.at)))
    return true
  end

  ---------------------------------------------------------------------------
  -- The real save: when it was last written, and whether the game was closed
  -- without it.
  ---------------------------------------------------------------------------
  local lastSaved, startupDone
  local function span(seconds)
    local minutes = floor(max(0, seconds) / 60)
    if minutes < 60 then return F("MIN", minutes) end
    return F("HOUR", floor(minutes / 60), minutes % 60)
  end
  local function metaSavedAt(g)
    local meta = (g.session and g.session.meta) or (g.save and g.save.meta)
    return type(meta) == "table" and tonumber(meta.savedAt) or nil
  end
  local function startup(g)
    if startupDone or not g.session then return end
    local list = index(g)
    if not list then return end
    startupDone = true
    lastSaved = metaSavedAt(g)
    local newest = list.list[#list.list]
    if newest and lastSaved and newest.at > lastSaved + 2 then
      notice = { startup = newest.n, strong = true, till = love.timer.getTime() + 90,
        lines = { F("NOTICE", os.date("%H:%M", newest.at), newest.place or "?", span(newest.at - lastSaved)), T("NOTICE_KEYS") } }
      log("closed without saving: #%d of %s is newer than the save of %s", newest.n, os.date("%H:%M:%S", newest.at), os.date("%H:%M:%S", lastSaved))
    end
  end
  pcall(function()
    mod.events:on("save.writing", function() lastSaved, fromTemp = os.time(), nil end)
    mod.events:on("save.loaded", function() if not loadingOurs then fromTemp = nil end end)
  end)

  ---------------------------------------------------------------------------
  -- What is worth keeping: watched every frame, kept at the first moment the
  -- game would offer a save.
  ---------------------------------------------------------------------------
  local function pilot()
    local other = mod.find and mod.find("trainer_pilot")
    local bot = other and other.exports and other.exports.bot
    return type(bot) == "table" and bot or nil
  end
  local watch, pending = {}, nil
  local RANK = { capture = 3, level = 2, heal = 2, arrival = 1 }
  local function want(reason)
    if option("ev_" .. reason) == false then return end
    if not pending or (RANK[reason] or 0) > (RANK[pending] or 0) then pending = reason end
  end
  local function isTown(map) return map:find("_CITY$") ~= nil or map:find("_TOWN$") ~= nil or map:find("_ISLAND$") ~= nil end
  local function isRoute(map) return map:find("_ROUTE_?%d+$") ~= nil end
  local function owned(s)
    local Storage = engine("src.core.game3.storage")
    local boxed = Storage and type(s.storage) == "table" and tonumber(try(Storage.countTotalMons, s.storage)) or 0
    return #(type(s.party) == "table" and s.party or {}) + boxed
  end
  local function watchTick(g)
    local s = g.session
    local Battle = engine("src.core.game3.battle")
    local Map = engine("src.core.game3.map")
    local party = type(s.party) == "table" and s.party or {}
    local inBattle = Battle and try(Battle.isActive) == true
    local map = tostring(Map and Map.current or s.map or "")
    local hurt = false
    for _, mon in ipairs(party) do
      if not mon.isEgg and (tonumber(mon.hp) or 0) < (tonumber(mon.maxHp) or 0) then hurt = true end
    end
    if s ~= watch.session then   -- a save was loaded: nothing happened yet
      watch = { session = s, map = map, hurt = hurt, outdoor = (isTown(map) or isRoute(map)) and map or nil }
      pending = nil
      return
    end
    if inBattle then
      if not watch.battle then
        local levels = {}
        for _, mon in ipairs(party) do levels[mon] = tonumber(mon.level) or 0 end
        watch.battle = { owned = owned(s), levels = levels }
      end
      return
    end
    if watch.battle then
      local before = watch.battle
      watch.battle = nil
      if owned(s) > before.owned then want("capture")
      else
        for _, mon in ipairs(party) do
          if before.levels[mon] and (tonumber(mon.level) or 0) > before.levels[mon] then want("level") break end
        end
      end
    end
    if watch.hurt and not hurt and map:find("POKEMON_CENTER", 1, true) then want("heal") end
    watch.hurt = hurt
    if map ~= watch.map then
      if isTown(map) and watch.outdoor and watch.outdoor ~= map then want("arrival") end
      if isTown(map) or isRoute(map) then watch.outdoor = map end
      watch.map = map
    end
  end

  -- Play time stands still while Trainer Pilot hunts (the save's switch).
  local frozen
  local function huntClock(g)
    local bot = pilot()
    local hunting = bot and bot.running and (bot.mode == "hunt" or bot.mode == "reset") and store.settings and store.settings.huntTime
    local s = g.session
    local pt = s and (s.playtime or s.playTime)
    if not (hunting and type(pt) == "table") then frozen = nil return end
    if not frozen or frozen.session ~= s then
      -- a reset hunt reloads the save: the clock of the first load is the one that stands
      local base = frozen and frozen.base or { hours = pt.hours, minutes = pt.minutes, seconds = pt.seconds }
      frozen = { session = s, base = base }
    end
    pt.hours, pt.minutes, pt.seconds = frozen.base.hours, frozen.base.minutes, frozen.base.seconds
    s.playTimeHours, s.playTimeMinutes, s.playTimeSeconds = pt.hours, pt.minutes, pt.seconds
    s.hours, s.minutes, s.seconds = pt.hours, pt.minutes, pt.seconds
  end

  ---------------------------------------------------------------------------
  -- Keys, the panel and the notices.
  ---------------------------------------------------------------------------
  local wanted
  local function newest(g)
    local list = index(g)
    local row = list and list.list[#list.list]
    return row and row.n or nil
  end
  local Panel = load_("panel.lua", { T = T, F = F, font = I18n.font,
    view = function()
      local list = game and index(game)
      return { list = list and list.list or {}, fromTemp = fromTemp ~= nil,
        savedAgo = lastSaved and (os.time() - lastSaved) or nil, huntTime = store.settings and store.settings.huntTime == true }
    end,
    keep = function() wanted = { "keep" } end,
    back = function(n) wanted = { "back", n } end,
    setHuntTime = function(on)
      if store.settings and game then store.settings.huntTime = on and true or false; writeSettings(game) end
    end })

  mod.hooks:wrap("input.key", function(nextHook, hookGame, event, ...)
    if type(event) == "table" and (event.key == "f5" or event.key == "f6" or (event.key == "f7" and notice and notice.startup)) then
      if event.phase == "pressed" then
        if event.key == "f5" then wanted = { "keep" }
        elseif event.key == "f6" then wanted = { "back" }
        else notice = nil end
      end
      return
    end
    return nextHook(hookGame, event, ...)
  end, 2500)

  local function tick(g)
    if not (SaveData and Schema and g.session) then return end
    if g.phase == "field" or g.phase == "quest_log" then startup(g) end
    if not startupDone then return end
    local bot = pilot()
    local resetting = bot and bot.running and bot.mode == "reset"
    if not resetting then watchTick(g) else pending = nil end
    huntClock(g)
    if wanted then
      local what, n = wanted[1], wanted[2]
      wanted = nil
      if what == "keep" then keep(g, "manual")
      else
        local startupN = notice and notice.startup
        n = n or startupN or newest(g)
        -- continuing from the notice leaves nothing behind: the save is on disk
        if n then goBack(g, n, not (startupN and startupN == n)) end
      end
    elseif pending and ready(g) then
      local reason = pending
      pending = nil
      keep(g, reason, true)
    end
  end

  mod.hooks:wrap("render.hud", function(nextHook, g, viewport)
    nextHook(g, viewport)
    if not (notice and type(viewport) == "table") then return end
    if love.timer.getTime() > notice.till then notice = nil return end
    pcall(Panel.drawNotice, notice.lines, viewport, notice.strong)
  end, 870)

  local docked
  local function syncDock()
    local other = mod.find and mod.find("trainer_desk")
    local dock = other and other.exports and other.exports.dock
    dock = type(dock) == "table" and dock.api == 1 and dock.active() and dock or nil
    local language = tostring(option("language"))
    if docked and (docked.api ~= dock or docked.language ~= language) then
      pcall(docked.api.unregister, "trainer_vault.vault")
      docked = nil
    end
    if dock and not docked then
      dock.register({
        icon = (function()
          -- The Vault Badge, this mod's mark in the Trainer Badges family: drawn
          -- here, on a 100-unit square, so no picture file is needed.
          local G = love.graphics
          local SHAPE = { 32,8, 68,8, 92,32, 92,68, 68,92, 32,92, 8,68, 8,32 }
          local LIGHT = { 32,8, 68,8, 92,32, 8,68, 8,32 }
          local function fillAt(pts, x, y, k, f)
            local t = {}
            for i = 1, #pts, 2 do
              t[i], t[i + 1] = x + (50 + (pts[i] - 50) * f) * k, y + (50 + (pts[i + 1] - 50) * f) * k
            end
            local ok, tris = pcall(love.math.triangulate, t)
            if ok then for _, tri in ipairs(tris) do G.polygon("fill", tri) end end
          end
          return function(x, y, size, alpha)
            local k, a = size / 100, alpha or 1
            local r, g, b, a0 = G.getColor()
            G.setColor(0.85, 0.88, 0.92, a); fillAt(SHAPE, x, y, k, 1)
            G.setColor(0.31, 0.72, 0.23, a); fillAt(SHAPE, x, y, k, 0.82)
            G.setColor(1, 1, 1, 0.28 * a); fillAt(LIGHT, x, y, k, 0.82)
            local width = G.getLineWidth()
            G.setColor(1, 1, 1, 0.8 * a); G.setLineWidth(math.max(1, 5 * k))
            G.circle("line", x + 50 * k, y + 50 * k, 17 * k)
            G.circle("fill", x + 50 * k, y + 50 * k, 5 * k)
            G.setLineWidth(width)
            G.setColor(r, g, b, a0)
          end
        end)(),
        id = "trainer_vault.vault", title = T("TITLE"), width = Panel.W, height = Panel.H, pixel = 1,
        responsive = true, interval = 0.5, side = "right", pointer = Panel.pointer,
        draw = function(clock, w, h)
          if dock.theme then Panel.theme(dock.theme().colors) end
          Panel.draw(clock, w, h)
        end })
      docked = { api = dock, language = language }
    end
  end

  mod.hooks:wrap("core.update", function(nextHook, g, dt)
    game = g or game
    if game then
      local ok, err = pcall(tick, game)
      if not ok and not missing.tick then missing.tick = true; log("error: %s", tostring(err)) end
      pcall(syncDock)
    end
    return nextHook(g, dt)
  end, 870)
  mod.hooks:wrap("core.quit_to_launcher", function(nextHook)
    if docked then pcall(docked.api.unregister, "trainer_vault.vault") end
    game, docked, notice, wanted, pending, startupDone, fromTemp, frozen = nil, nil, nil, nil, nil, nil, nil, nil
    store, watch = { id = nil, list = nil, settings = nil }, {}
    return nextHook()
  end, 870)
  mod.events:on("game.ready", function(payload) game = payload and payload.game or game end)

  mod.exports = mod.exports or {}
  mod.exports.vault = { api = 1,
    keep = function(reason) return game and keep(game, tostring(reason or "manual"), true) or false end,
    list = function() local l = game and index(game); return l and l.list or {} end }
  mod.exports.debug = { panel = Panel, tick = tick, watch = function() return watch end, pending = function() return pending end,
    notice = function() return notice end, fromTemp = function() return fromTemp end }
  log("Trainer Vault loaded (engine modules: %s)", (SaveData and Schema) and "ok" or "MISSING")
end
