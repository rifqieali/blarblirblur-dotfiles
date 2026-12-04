--!nonstrict
-- Glassy Music Control Center shortcut: click to show/hide widgets, right-click to open settings.

local function apply(status)
  local s = if type(status) == "table" then status else {}
  shortcut.setLabel(noctalia.tr("shortcut.label"))
  shortcut.setIcon("music")
  shortcut.setActive(s.enabled == true and s.problem == nil)
  shortcut.setEnabled(s.problem ~= "missing_undershell")
end

apply(noctalia.state.get("status"))
noctalia.state.watch("status", apply)

function onClick()
  noctalia.state.set("command", { action = "toggle", at = noctalia.nowMs() })
end

function onRightClick()
  noctalia.openSettings()
end
