-- @name Air alert
-- @icon bell
-- @desc Air raid alert: red, yellow, green — none, grey — no data
-- @config hide bool "Hide when clear" default=false
nilka.fps = 0.5

local COLORS = {red = 0xFF3030, yellow = 0xFFC800, clear = 0x40D060, nodata = 0x808890, setup = 0x808890}

function nilka.draw()
  display.clear()
  local i = service.info("airalert")
  if not i or not i.running then return end
  local level = i.status:match("^%l+") or "nodata"
  if level == "clear" and config.hide then return end
  display.text(display.symbol((level == "red" or level == "yellow") and "warning" or "bell"), 0, 0,
    COLORS[level] or COLORS.nodata, 14)
end
