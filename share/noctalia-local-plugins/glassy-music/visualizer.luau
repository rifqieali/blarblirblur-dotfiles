--!nonstrict
local onChange = require("./widget_common.luau").mount(1080, 280, {
  "style", "color_source", "color_role", "color2_role",
  "custom_color", "custom_color2", "bars", "glow",
  "reflection", "opacity", "depth", "fps", "idle",
})

function onConfigChanged()
  onChange()
end
