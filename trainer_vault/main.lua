-- Trainer Vault (prototype): temporary saves kept beside the real one.
--
--   F5  keep this moment as a temporary save
--   F6  go back to the last temporary save
--
-- A temporary save is the table the game would write as its save, built the
-- way Game3:saveGame builds it, but stored in the mod's per-save store
-- (mod_storage/<game>/<save>/trainer_vault/snap/<n>.lua) and never written
-- to the save file. Going back walks the game's own "continue" path with
-- that table in place of the file. What happened is written, line by line, to
-- mod_cache/trainer_vault/log.
return function(mod)
  local KEEP = 10
  local game
  local lines = {}
  local function log(fmt, ...)
    local text = os.date("%H:%M:%S ") .. fmt:format(...)
    lines[#lines + 1] = text
    while #lines > 200 do table.remove(lines, 1) end
    if mod.cache and mod.cache.write then pcall(mod.cache.write, mod.cache, "log", table.concat(lines, "\n") .. "\n") end
    if mod.log and mod.log.info then pcall(mod.log.info, mod.log, "%s", text) end
  end
  local function engine(name)
    local ok, module = pcall(require, name)
    if ok and type(module) == "table" then return module end
    log("engine module %s is not available: %s", name, tostring(module))
    return nil
  end
  local SaveData = engine("src.core.SaveData")
  local Schema = engine("src.core.game3.save_schema_firered")

  local function ready(g)
    if type(g) ~= "table" or g.phase ~= "field" or not g.session then return false, "not in the field" end
    local ok, allowed = pcall(g.quickSaveAllowed, g)
    if not (ok and allowed) then return false, "the game does not offer a save here" end
    return true
  end

  -- The save table of this moment, as Game3:saveGame builds it; nothing is written.
  local function capture(g)
    local session = g.session
    local Runtime = engine("src.core.game3.runtime")
    if Runtime and Runtime.getSession then session = Runtime.getSession() or session end
    local storageUi = package and package.loaded and package.loaded["src.ui.game3.box_storage_ui"]
    if storageUi and storageUi._session == session and storageUi.hasPendingMon and storageUi.hasPendingMon() then
      return nil, "a Pokemon is held in the PC"
    end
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

  local function index(g)
    local ok, data = pcall(mod.storage.read, mod.storage, g, "index")
    if ok and type(data) == "table" and type(data.list) == "table" then return data end
    return { next = 1, list = {} }
  end

  local function keep(g, reason)
    local ok, why = ready(g)
    if not ok then log("not kept: %s", why) return false end
    local started = love.timer.getTime()
    local built, save, err = pcall(capture, g)
    if not built or not save then log("not kept: %s", tostring(built and err or save)) return false end
    local list = index(g)
    local n = list.next
    local time = save.playTime or save.playtime or {}
    local done, code, message = mod.storage:write(g, ("snap/%04d"):format(n), { save = save })
    if not done then log("not kept: %s %s", tostring(code), tostring(message)) return false end
    list.next = n + 1
    list.list[#list.list + 1] = { n = n, at = os.time(), reason = reason, map = tostring(save.map), x = save.x, y = save.y,
      hours = time.hours, minutes = time.minutes, seconds = time.seconds }
    while #list.list > KEEP do
      local old = table.remove(list.list, 1)
      pcall(mod.storage.delete, mod.storage, g, ("snap/%04d"):format(old.n))
    end
    mod.storage:write(g, "index", list)
    log("kept #%d (%s) at %s %s,%s, play time %s:%02d:%02d, %d kept, %.0f ms", n, reason, tostring(save.map), tostring(save.x), tostring(save.y),
      tonumber(time.hours) or 0, tonumber(time.minutes) or 0, tonumber(time.seconds) or 0, #list.list, (love.timer.getTime() - started) * 1000)
    return true
  end

  -- Back to a temporary save: the game's own "continue", fed this table
  -- instead of the save file. SaveData.load is put back before anything else runs.
  local function goBack(g)
    local ok, why = ready(g)
    if not ok then log("not loaded: %s", why) return false end
    local list = index(g)
    local last = list.list[#list.list]
    if not last then log("not loaded: nothing kept yet") return false end
    local read, data = pcall(mod.storage.read, mod.storage, g, ("snap/%04d"):format(last.n))
    if not (read and type(data) == "table" and type(data.save) == "table") then log("not loaded: #%d could not be read", last.n) return false end
    local save = data.save
    if SaveData.loadOptions then
      local okO, options = pcall(SaveData.loadOptions)
      if okO then save.options = options end
    end
    local started = love.timer.getTime()
    local realLoad = SaveData.load
    SaveData.load = function() return save end
    local done, err = pcall(function()
      g:_tearDownField()
      local Ghosts = engine("src.core.game3.ghosts")
      if Ghosts and Ghosts.clear then pcall(Ghosts.clear) end
      g:_handleBootAction({ action = "continue" })
    end)
    SaveData.load = realLoad
    if not done then log("LOAD FAILED: %s", tostring(err)) return false end
    log("loaded #%d (kept %s) at %s %s,%s, phase %s, %.0f ms", last.n, os.date("%H:%M:%S", last.at), tostring(last.map), tostring(last.x), tostring(last.y),
      tostring(g.phase), (love.timer.getTime() - started) * 1000)
    return true
  end

  local wanted
  mod.hooks:wrap("input.key", function(nextHook, hookGame, event, ...)
    if type(event) == "table" and (event.key == "f5" or event.key == "f6") then
      if event.phase == "pressed" then wanted = event.key end
      return
    end
    return nextHook(hookGame, event, ...)
  end, 2500)
  mod.hooks:wrap("core.update", function(nextHook, g, dt)
    game = g or game
    if wanted and SaveData and Schema then
      local what = wanted
      wanted = nil
      local ok, err = pcall(what == "f5" and keep or goBack, game, "manual")
      if not ok then log("error: %s", tostring(err)) end
    end
    return nextHook(g, dt)
  end, 500)
  mod.events:on("game.ready", function(event) game = event and event.game or game end)
  log("Trainer Vault prototype loaded (engine modules: %s)", (SaveData and Schema) and "ok" or "MISSING")
end
