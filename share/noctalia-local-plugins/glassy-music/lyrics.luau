--!nonstrict
local onChange = require("./widget_common.luau").mount(660, 510, {
  "layout", "color_source", "color_role", "accent_role",
  "custom_color", "custom_accent", "font", "align",
  "glow", "opacity", "fallback", "offset", "depth",
})

function onConfigChanged()
  onChange()
end
