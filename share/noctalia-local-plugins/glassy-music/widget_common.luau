--!nonstrict
-- Shared placeholder desktop widget client for Glassy Music.
-- Keeps Noctalia's desktop widget box transparent while undershell renders
-- the GLES 3 layer-shell widget directly, and notifies the service immediately
-- when the widget surface or its per-instance settings change.

local M = {}

function M.mount(defaultW: number, defaultH: number, settingKeys: { string })
  local status = noctalia.state.get("status")

  local function readDeclaredSettings()
    for _, key in ipairs(settingKeys) do
      pcall(function() return noctalia.getConfig(key) end)
    end
  end

  local function errorCard(title: string, hint: string)
    return ui.column({
      width = defaultW,
      height = defaultH,
      padding = 20,
      gap = 8,
      fill = "surface",
      radius = 16,
      align = "center",
      justify = "center",
    }, {
      ui.glyph({ name = "alert-triangle", size = 32, color = "primary" }),
      ui.label({ text = title, fontSize = 15, fontWeight = "bold", color = "on_surface", textAlign = "center" }),
      ui.label({ text = hint, fontSize = 12, color = "on_surface_variant", textAlign = "center" }),
    })
  end

  local function render()
    readDeclaredSettings()
    local problem = if type(status) == "table" then status.problem else nil
    if problem == "missing_undershell" then
      desktopWidget.render(errorCard(noctalia.tr("widget.missing_undershell"), noctalia.tr("widget.missing_undershell_hint")))
    else
      desktopWidget.render(ui.box({ width = defaultW, height = defaultH, fill = "#00000000" }, {}))
    end
  end

  noctalia.state.set("surface", noctalia.nowMs())
  noctalia.state.watch("status", function(value)
    status = value
    render()
  end)

  render()
  return function()
    readDeclaredSettings()
    noctalia.state.set("surface", noctalia.nowMs())
  end
end

return M
