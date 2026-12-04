--!nonstrict
local onChange = require("./widget_common.luau").mount(640, 96, {
  "layout", "plate", "accent_source", "rail_style",
  "show_lyrics", "show_viz", "opacity", "depth",
})

function onConfigChanged()
  onChange()
end
