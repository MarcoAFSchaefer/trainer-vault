-- panel.lua: the Trainer Desk panel of Trainer Vault (the list of temporary
-- saves and its buttons) and the small notices drawn over the game.
return function(env)
  local G = love.graphics
  local T, F = env.T, env.F
  local floor, max, min = math.floor, math.max, math.min
  local Panel = { W = 480, H = 432, page = 1 }
  local ROWS = 9

  local fonts = {}
  local function font(size)
    size = max(8, floor(size + 0.5))
    if not fonts[size] then fonts[size] = env.font(size) end
    return fonts[size]
  end
  local function hex(v) return { tonumber(v:sub(1, 2), 16) / 255, tonumber(v:sub(3, 4), 16) / 255, tonumber(v:sub(5, 6), 16) / 255 } end
  local C = { bg = hex("0f1216"), card = hex("1b1f26"), line = hex("2f3742"), text = hex("e6ebf2"), muted = hex("9aa5b4"),
    accent = hex("4f9cf7"), go = hex("2f9e58"), warn = hex("d1912a"), bad = hex("d0524a"), off = hex("252b34") }
  function Panel.theme(colors)
    if type(colors) ~= "table" then return end
    C.bg, C.card, C.off = colors.panel or C.bg, colors.dock or C.card, colors.tabActive or C.off
    C.text, C.muted, C.accent = colors.textActive or C.text, colors.text or C.muted, colors.accent or C.accent
  end

  local kx, ky, kf, hits = 1, 1, 1, {}
  local function color(c, a) G.setColor(c[1], c[2], c[3], a or 1) end
  local function box(x, y, w, h, c, r)
    color(c)
    G.rectangle("fill", floor(x * kx), floor(y * ky), floor(w * kx + 0.5), floor(h * ky + 0.5), (r or 5) * kf, (r or 5) * kf)
  end
  local function shorten(f, str, room)
    str = tostring(str)
    if f:getWidth(str) <= room then return str end
    local list = {}
    for ch in str:gmatch("[%z\1-\127\194-\244][\128-\191]*") do list[#list + 1] = ch end
    while #list > 0 and f:getWidth(table.concat(list) .. "..") > room do list[#list] = nil end
    return table.concat(list) .. ".."
  end
  local function line(str, x, y, c, size, room, align)
    local f = font(size * kf)
    G.setFont(f); color(c)
    room = max(1, room * kx)
    str = shorten(f, str, room)
    local px = x * kx
    if align == "right" then px = px + room - f:getWidth(str)
    elseif align == "center" then px = px + (room - f:getWidth(str)) / 2 end
    G.print(str, floor(px), floor(y * ky))
  end
  local function button(label, x, y, w, h, c, action)
    box(x, y, w, h, c, h / 2)
    line(label, x + 4, y + (h - 14) / 2, C.text, 11, w - 8, "center")
    hits[#hits + 1] = { x = x * kx, y = y * ky, w = w * kx, h = h * ky, action = action }
  end
  local function toggle(label, x, y, w, value, action)
    box(x, y, w, 24, C.card)
    line(label, x + 8, y + 5, C.text, 12, w - 58)
    local sw, sh = 36 * kf, 18 * kf
    local sx, sy = (x + w) * kx - sw - 8 * kf, y * ky + (24 * ky - sh) / 2
    color(value and C.accent or C.line)
    G.rectangle("fill", sx, sy, sw, sh, sh / 2, sh / 2)
    color(C.text)
    G.circle("fill", value and sx + sw - sh / 2 or sx + sh / 2, sy + sh / 2, sh / 2 - 3 * kf)
    hits[#hits + 1] = { x = x * kx, y = y * ky, w = w * kx, h = 24 * ky, action = action }
  end

  function Panel.span(seconds)
    local minutes = floor(max(0, seconds) / 60)
    if minutes < 60 then return F("MIN", minutes) end
    return F("HOUR", floor(minutes / 60), minutes % 60)
  end
  local REASON_COLOR = { manual = "accent", capture = "go", level = "warn", heal = "bad", arrival = "muted" }
  local asked   -- { n, till }: the row whose button was pressed once

  function Panel.draw(clock, w, h)
    hits = {}
    w, h = tonumber(w) or Panel.W, tonumber(h) or Panel.H
    kx, ky = max(0.6, min(2.4, w / Panel.W)), max(0.6, min(2.4, h / Panel.H))
    kf = max(0.75, min(1.5, min(kx, ky)))
    G.push("all")
    color(C.bg); G.rectangle("fill", 0, 0, w, h)
    local v = env.view()
    -- the real save, and whether what is being played came from a temporary one
    box(10, 8, 460, v.fromTemp and 50 or 32, C.card)
    line(v.savedAgo and F("LAST_SAVE", Panel.span(v.savedAgo)) or T("LAST_SAVE_NONE"), 20, 16, C.text, 12, 300)
    button(T("KEEP_NOW"), 350, 12, 112, 24, C.accent, function() env.keep() end)
    local y = 44
    if v.fromTemp then
      line(T("FROM_TEMP"), 20, 37, C.warn, 11, 440)
      y = 62
    end
    toggle(T("HUNT_TIME"), 10, y, 460, v.huntTime, function() env.setHuntTime(not v.huntTime) end)
    y = y + 30
    local list = v.list
    if #list == 0 then
      line(T("EMPTY"), 14, y + 8, C.muted, 12, 452)
      G.setFont(font(11 * kf)); color(C.muted)
      G.printf(T("EMPTY_2"), floor(14 * kx), floor((y + 28) * ky), floor(452 * kx))
      G.pop()
      return
    end
    local pages = max(1, math.ceil(#list / ROWS))
    Panel.page = max(1, min(pages, Panel.page))
    local now = os.time()
    if asked and now > asked.till then asked = nil end
    -- newest first
    for row = 1, ROWS do
      local item = list[#list - ((Panel.page - 1) * ROWS + row) + 1]
      if not item then break end
      local ry = y + (row - 1) * 33
      box(10, ry, 460, 30, C.card)
      line(os.date("%H:%M", item.at), 18, ry + 3, C.text, 12, 44)
      line(os.date("%d/%m", item.at), 18, ry + 17, C.muted, 9, 44)
      local reason = tostring(item.reason or "manual")
      box(64, ry + 7, 62, 16, C.off, 8)
      line(T("R_" .. reason), 66, ry + 8, C[REASON_COLOR[reason] or "muted"], 10, 58, "center")
      line(item.place or "?", 134, ry + 3, C.text, 12, 190)
      line(item.note or "", 134, ry + 17, C.muted, 9, 190)
      line(("%d:%02d"):format(tonumber(item.hours) or 0, tonumber(item.minutes) or 0), 326, ry + 8, C.muted, 11, 50, "right")
      local sure = asked and asked.n == item.n
      button(sure and T("CONFIRM") or T("BACK"), 386, ry + 4, 78, 22, sure and C.bad or C.off, function()
        if sure then asked = nil; env.back(item.n) else asked = { n = item.n, till = os.time() + 4 } end
      end)
    end
    if pages > 1 then
      local py = y + ROWS * 33 + 2
      button("<", 190, py, 30, 20, C.off, function() Panel.page = max(1, Panel.page - 1) end)
      line(F("PAGE", Panel.page, pages), 222, py + 3, C.muted, 11, 36, "center")
      button(">", 260, py, 30, 20, C.off, function() Panel.page = min(pages, Panel.page + 1) end)
    end
    G.pop()
  end

  function Panel.pointer(action, x, y)
    if action ~= "down" then return end
    for i = #hits, 1, -1 do
      local at = hits[i]
      if x >= at.x and x < at.x + at.w and y >= at.y and y < at.y + at.h then at.action() return end
    end
  end

  -- Over the game: one or two lines at the top of the picture.
  function Panel.drawNotice(lines, viewport, strong)
    local s = tonumber(viewport.scale) or 1
    local gx, gy = tonumber(viewport.gameX) or 0, tonumber(viewport.gameY) or 0
    local gw = tonumber(viewport.gameWidth) or 240 * s
    G.push("all")
    local f = font(max(10, 4.5 * s))
    G.setFont(f)
    local pad, lh = max(3, 2 * s), f:getHeight()
    local room = gw - 6 * s - pad * 2
    local shown, w = {}, 0
    for i, text in ipairs(lines) do shown[i] = shorten(f, text, room); w = max(w, f:getWidth(shown[i])) end
    local x, y = gx + 3 * s, gy + 3 * s
    color(C.bg, 0.88)
    G.rectangle("fill", x, y, w + pad * 2, lh * #shown + pad * 2, 3 * s, 3 * s)
    color(strong and C.warn or C.accent); G.rectangle("fill", x, y, max(1, s), lh * #shown + pad * 2)
    for i, text in ipairs(shown) do
      color(i == 1 and C.text or C.muted)
      G.print(text, floor(x + pad), floor(y + pad + (i - 1) * lh))
    end
    G.pop()
  end
  return Panel
end
