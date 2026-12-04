--!nonstrict
-- Glassy Music service:
--   1) Exports the live Noctalia theme palette (noctalia.getColor) atomically to
--      ~/.cache/undershell/noctalia-palette.json so undershell follows every
--      builtin/community/wallpaper/custom theme in real time.
--   2) Mirrors Noctalia's [desktop_widgets] placements and per-instance settings
--      into ~/.config/undershell/config.toml, making undershell widgets flexible
--      and manageable inside Noctalia's native Desktop Widget Editor.
--   3) Ensures undershell.service is active while widgets are placed & enabled.

noctalia.setUpdateInterval(1000)

local WIDGET_VIZ = "local/glassy-music:visualizer"
local WIDGET_LYRICS = "local/glassy-music:lyrics"
local WIDGET_PLAYER = "local/glassy-music:player"

local DEFAULTS = {
  [WIDGET_VIZ] = { w = 1080, h = 280, kind = "visualizer" },
  [WIDGET_LYRICS] = { w = 660, h = 510, kind = "lyrics" },
  [WIDGET_PLAYER] = { w = 640, h = 96, kind = "player" },
}

local PALETTE_ROLES = {
  "primary", "on_primary", "secondary", "on_secondary",
  "tertiary", "on_tertiary", "error", "on_error",
  "surface", "surface_container", "on_surface", "on_surface_variant",
  "outline", "outline_variant", "hover",
}

local CACHE_DIR = noctalia.expandPath("~/.cache/undershell")
local PALETTE_PATH = `{CACHE_DIR}/noctalia-palette.json`
local CONFIG_DIR = noctalia.expandPath("~/.config/undershell")
local CONFIG_PATH = `{CONFIG_DIR}/config.toml`
local ENABLED_FILE = `{noctalia.pluginDataDir()}/enabled`

local enabled = true
local ticks = 0
local checking = false
local running = false
local lastPaletteJson = nil
local lastConfigToml = nil
local lastStatusKey = nil

local function log(msg)
  noctalia.log(`glassy-music: {msg}`)
end

local function atomicWrite(dir: string, path: string, content: string): boolean
  noctalia.mkdirAll(dir)
  local tmp = `{path}.tmp`
  local ok = noctalia.writeFile(tmp, content)
  if not ok then
    return false
  end
  local moved = noctalia.renameFile(tmp, path)
  return moved == true
end

local function loadEnabled()
  local raw = noctalia.readFile(ENABLED_FILE)
  enabled = raw == nil or noctalia.string.trim(raw) ~= "0"
end

local function saveEnabled()
  noctalia.mkdirAll(noctalia.pluginDataDir())
  noctalia.writeFile(ENABLED_FILE, if enabled then "1" else "0")
end

local function undershellBinary(): string?
  local localBin = noctalia.expandPath("~/.local/bin/undershell")
  if noctalia.fileExists(localBin) then
    return localBin
  end
  if noctalia.commandExists("undershell") then
    return "undershell"
  end
  return nil
end

-- ── 1. Live Palette Bridge ───────────────────────────────────────────────────

local function syncPalette()
  if not noctalia.getColor then
    return
  end
  local colors = {}
  local count = 0
  for _, role in ipairs(PALETTE_ROLES) do
    local c = noctalia.getColor(role)
    if type(c) == "string" and c ~= "" then
      colors[role] = c
      count += 1
    end
  end
  if count == 0 then
    return
  end
  local payload = noctalia.json.encode({
    dark = noctalia.isDarkMode() == true,
    colors = colors,
  }, true)
  if type(payload) == "string" and payload ~= lastPaletteJson then
    if atomicWrite(CACHE_DIR, PALETTE_PATH, payload) then
      lastPaletteJson = payload
    end
  end
end

-- ── 2. Desktop Widgets → ~/.config/undershell/config.toml ────────────────────

local function tomlStr(v: any): string
  local s = tostring(v or "")
  s = s:gsub("\\", "\\\\"):gsub('"', '\\"')
  return `"{s}"`
end

local function tomlBool(v: any, fallback: boolean): string
  if type(v) == "boolean" then
    return if v then "true" else "false"
  end
  if type(v) == "string" then
    if v == "true" then return "true" end
    if v == "false" then return "false" end
  end
  return if fallback then "true" else "false"
end

local function num(v: any, fallback: number): number
  local n = tonumber(v)
  return if n ~= nil then n else fallback
end

local function str(v: any, fallback: string): string
  return if type(v) == "string" and v ~= "" then v else fallback
end

local function boolVal(v: any, fallback: boolean): boolean
  if type(v) == "boolean" then return v end
  if type(v) == "string" then
    if v == "true" then return true end
    if v == "false" then return false end
  end
  return fallback
end

local function sanitizeId(kind: string, rawId: string): string
  local slug = rawId:gsub("[^%w_-]", "_"):gsub("_+", "_")
  return `{kind}_{slug}`
end

local function collectPlacements()
  local list = {}
  local widgets = noctalia.getSetting("desktop_widgets.widget")
  if type(widgets) ~= "table" then
    return list
  end

  local order = noctalia.getSetting("desktop_widgets.widget_order")
  local placed = nil
  local orderIdx = {}
  if type(order) == "table" and #order > 0 then
    placed = {}
    for i, id in ipairs(order) do
      local sid = tostring(id)
      placed[sid] = true
      orderIdx[sid] = i
    end
  end

  local outputs = {}
  local firstOutput = nil
  for _, o in ipairs(noctalia.outputs() or {}) do
    outputs[o.name] = o
    firstOutput = firstOutput or o
  end

  for id, w in pairs(widgets) do
    local meta = if type(w) == "table" then DEFAULTS[w.type] else nil
    if meta and w.enabled ~= false and (placed == nil or placed[tostring(id)]) then
      local out = outputs[w.output] or firstOutput
      if out then
        local pw = if (w.placement_width or 0) > 0 then w.placement_width else out.width
        local ph = if (w.placement_height or 0) > 0 then w.placement_height else out.height
        local sx = out.width / pw
        local sy = out.height / ph
        local bw = if (w.box_width or 0) > 0 then w.box_width else meta.w
        local bh = if (w.box_height or 0) > 0 then w.box_height else meta.h
        local cx = (w.cx or pw / 2) * sx
        local cy = (w.cy or ph / 2) * sy
        local width = math.max(48, math.floor(bw * sx + 0.5))
        local height = math.max(32, math.floor(bh * sy + 0.5))
        local x = math.floor(cx - width / 2 + 0.5)
        local y = math.floor(cy - height / 2 + 0.5)
        table.insert(list, {
          rawId = tostring(id),
          id = sanitizeId(meta.kind, tostring(id)),
          kind = meta.kind,
          order = orderIdx[tostring(id)] or 9999,
          output = out.name,
          x = x,
          y = y,
          width = width,
          height = height,
          spaceW = math.floor(out.width + 0.5),
          spaceH = math.floor(out.height + 0.5),
          rotation = tonumber(w.rotation) or 0,
          settings = if type(w.settings) == "table" then w.settings else {},
        })
      end
    end
  end

  table.sort(list, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.rawId < b.rawId
  end)
  return list
end

local function appendCommonGeom(lines: { string }, p: any)
  table.insert(lines, `output = {tomlStr(p.output)}`)
  table.insert(lines, `x = {p.x}`)
  table.insert(lines, `y = {p.y}`)
  table.insert(lines, `width = {p.width}`)
  table.insert(lines, `height = {p.height}`)
  table.insert(lines, `space = [{p.spaceW}, {p.spaceH}]`)
  if math.abs(p.rotation) > 0.05 then
    table.insert(lines, string.format("rotation = %.2f", p.rotation))
  end
end

local function buildConfigToml(placements): string
  local depthModel = boolVal(noctalia.getConfig("depth_model"), true)
  local depthThreshold = math.floor(num(noctalia.getConfig("depth_threshold"), 30))
  local depthFeather = math.floor(num(noctalia.getConfig("depth_feather"), 8))
  local noiseReduction = num(noctalia.getConfig("noise_reduction"), 0.45)
  local musicApp = str(noctalia.getConfig("music_app"), "youtube-music")

  local lines = {
    "# Managed by Noctalia local/glassy-music plugin. Edit widgets in Settings -> Desktop.",
    "",
    "[general]",
    "grid = 16",
    string.format("noise_reduction = %.2f", noiseReduction),
    "monstercat = false",
    'idle = "hide"',
    'language = "system"',
    "profiles = false",
    'performance = "auto"',
    'on_battery = "lower"',
    `depth_model = {tomlBool(depthModel, true)}`,
    `depth_threshold = {depthThreshold}`,
    `depth_feather = {depthFeather}`,
  }

  if not enabled then
    return table.concat(lines, "\n") .. "\n"
  end

  for _, p in ipairs(placements) do
    local s = p.settings
    table.insert(lines, "")
    table.insert(lines, "[[widget]]")
    table.insert(lines, `id = {tomlStr(p.id)}`)

    if p.kind == "visualizer" then
      table.insert(lines, 'type = "visualizer"')
      appendCommonGeom(lines, p)
      table.insert(lines, `style = {tomlStr(str(s.style, "wave"))}`)
      local cs = str(s.color_source, "theme_gradient")
      if cs == "cover" then
        table.insert(lines, 'colors_from = "cover"')
        table.insert(lines, 'color_mode = "gradient"')
        table.insert(lines, `color = {tomlStr(str(s.color_role, "primary"))}`)
        table.insert(lines, `color2 = {tomlStr(str(s.color2_role, "tertiary"))}`)
      elseif cs == "theme_single" then
        table.insert(lines, 'colors_from = "theme"')
        table.insert(lines, 'color_mode = "custom"')
        table.insert(lines, `color = {tomlStr(str(s.color_role, "primary"))}`)
      elseif cs == "custom" then
        table.insert(lines, 'colors_from = "theme"')
        table.insert(lines, 'color_mode = "gradient"')
        table.insert(lines, `color = {tomlStr(str(s.custom_color, "#c4a7e7"))}`)
        table.insert(lines, `color2 = {tomlStr(str(s.custom_color2, "#9ccfd8"))}`)
      else
        table.insert(lines, 'colors_from = "theme"')
        table.insert(lines, 'color_mode = "gradient"')
        table.insert(lines, `color = {tomlStr(str(s.color_role, "primary"))}`)
        table.insert(lines, `color2 = {tomlStr(str(s.color2_role, "tertiary"))}`)
      end
      table.insert(lines, `bars = {math.floor(num(s.bars, 72))}`)
      table.insert(lines, "thickness = 0.62")
      table.insert(lines, string.format("glow = %.2f", num(s.glow, 0.75)))
      table.insert(lines, string.format("reflection = %.2f", num(s.reflection, 0.16)))
      table.insert(lines, "gain = 1.1")
      table.insert(lines, "smoothing = 0.55")
      table.insert(lines, 'grow = "up"')
      table.insert(lines, 'shape = "rounded"')
      table.insert(lines, `fps = {math.floor(num(s.fps, 60))}`)
      table.insert(lines, `idle = {tomlStr(str(s.idle, "hide"))}`)
      table.insert(lines, string.format("opacity = %.2f", num(s.opacity, 0.92)))
      table.insert(lines, `depth = {tomlBool(s.depth, true)}`)
    elseif p.kind == "lyrics" then
      table.insert(lines, 'type = "lyrics"')
      appendCommonGeom(lines, p)
      table.insert(lines, `layout = {tomlStr(str(s.layout, "lines"))}`)
      table.insert(lines, `fallback = {tomlStr(str(s.fallback, "hide"))}`)
      table.insert(lines, 'style = "plain"')
      table.insert(lines, `font = {tomlStr(str(s.font, "Inter Display"))}`)
      table.insert(lines, "weight = 700")
      table.insert(lines, `align = {tomlStr(str(s.align, "left"))}`)
      table.insert(lines, 'fill = "gradient"')
      local cs = str(s.color_source, "theme")
      if cs == "cover" then
        table.insert(lines, 'colors_from = "cover"')
        table.insert(lines, `color = {tomlStr(str(s.color_role, "on_surface"))}`)
        table.insert(lines, `color2 = {tomlStr(str(s.accent_role, "primary"))}`)
        table.insert(lines, `glow_color = {tomlStr(str(s.accent_role, "primary"))}`)
      elseif cs == "custom" then
        table.insert(lines, 'colors_from = "theme"')
        table.insert(lines, `color = {tomlStr(str(s.custom_color, "#e0def4"))}`)
        table.insert(lines, `color2 = {tomlStr(str(s.custom_accent, "#c4a7e7"))}`)
        table.insert(lines, `glow_color = {tomlStr(str(s.custom_accent, "#c4a7e7"))}`)
      else
        table.insert(lines, 'colors_from = "theme"')
        table.insert(lines, `color = {tomlStr(str(s.color_role, "on_surface"))}`)
        table.insert(lines, `color2 = {tomlStr(str(s.accent_role, "primary"))}`)
        table.insert(lines, `glow_color = {tomlStr(str(s.accent_role, "primary"))}`)
      end
      table.insert(lines, "angle = 0")
      table.insert(lines, "shadow = 0.35")
      table.insert(lines, string.format("glow = %.2f", num(s.glow, 0.45)))
      table.insert(lines, 'react = "glow"')
      table.insert(lines, string.format("offset = %.2f", num(s.offset, 0.0)))
      table.insert(lines, string.format("opacity = %.2f", num(s.opacity, 0.98)))
      table.insert(lines, `depth = {tomlBool(s.depth, false)}`)
    elseif p.kind == "player" then
      table.insert(lines, 'type = "now_playing"')
      appendCommonGeom(lines, p)
      table.insert(lines, `layout = {tomlStr(str(s.layout, "strip"))}`)
      table.insert(lines, `plate = {tomlStr(str(s.plate, "glass"))}`)
      table.insert(lines, 'cover_shape = "rounded"')
      table.insert(lines, `show_lyrics = {tomlBool(s.show_lyrics, false)}`)
      table.insert(lines, `show_viz = {tomlBool(s.show_viz, false)}`)
      table.insert(lines, "show_cover = true")
      table.insert(lines, "show_artist = true")
      table.insert(lines, "show_time = true")
      table.insert(lines, "show_rail = true")
      table.insert(lines, `rail_style = {tomlStr(str(s.rail_style, "wave"))}`)
      table.insert(lines, "show_transport = true")
      table.insert(lines, "show_open = true")
      table.insert(lines, "show_pulse = true")
      table.insert(lines, `accent_source = {tomlStr(str(s.accent_source, "theme"))}`)
      table.insert(lines, 'ink = "on_surface"')
      table.insert(lines, `music_app = {tomlStr(musicApp)}`)
      table.insert(lines, string.format("opacity = %.2f", num(s.opacity, 0.95)))
      table.insert(lines, "fps = 30")
      table.insert(lines, `depth = {tomlBool(s.depth, false)}`)
    end
  end

  return table.concat(lines, "\n") .. "\n"
end

-- ── 3. Daemon & Status Sync ──────────────────────────────────────────────────

local function ensureDaemon()
  if checking then
    return
  end
  checking = true
  noctalia.processMatches(function(matched)
    checking = false
    running = matched
    if not matched then
      log("starting undershell.service")
      noctalia.runAsync({ "systemctl", "--user", "start", "undershell.service" })
    end
  end, "undershell")
end

local function publish(count: number, hasBinary: boolean)
  local problem = if not hasBinary then "missing_undershell" elseif not enabled then "disabled" else nil
  local status = {
    enabled = enabled,
    running = running,
    count = count,
    problem = problem,
  }
  local key = `{enabled}|{running}|{count}|{problem}`
  if key ~= lastStatusKey then
    lastStatusKey = key
    noctalia.state.set("status", status)
  end
end

local function sync()
  syncPalette()
  local bin = undershellBinary()
  local placements = collectPlacements()
  local toml = buildConfigToml(placements)
  if toml ~= lastConfigToml then
    if atomicWrite(CONFIG_DIR, CONFIG_PATH, toml) then
      lastConfigToml = toml
    end
  end
  if bin and enabled and #placements > 0 and (ticks % 5 == 0) then
    ensureDaemon()
  end
  publish(#placements, bin ~= nil)
end

local function setEnabled(on: boolean)
  enabled = on
  saveEnabled()
  ticks = 0
  sync()
end

local function handleAction(action: string)
  if action == "toggle" then
    setEnabled(not enabled)
  elseif action == "on" then
    setEnabled(true)
  elseif action == "off" then
    setEnabled(false)
  elseif action == "settings" then
    noctalia.openSettings()
  end
end

noctalia.state.watch("surface", function(_v)
  sync()
end)

noctalia.state.watch("command", function(value)
  if type(value) == "table" and type(value.action) == "string" then
    handleAction(value.action)
  end
end)

function onIpc(event, payload)
  if event == "request" and type(payload) == "string" and payload ~= "" then
    local ok, decoded = pcall(noctalia.json.decode, payload)
    if ok and type(decoded) == "table" and type(decoded.action) == "string" then
      handleAction(decoded.action)
    end
    return
  end
  handleAction(event)
end

function onConfigChanged()
  sync()
end

function update()
  ticks += 1
  sync()
end

loadEnabled()
sync()
