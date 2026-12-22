-- @name Air alert
-- @icon bell
-- @desc Air raid alert: red missile or yellow plane; no alert — nothing
-- @type applet
nilka.fps = 0.5

local icons = dofile("/usr/lib/airalert_icons.lua")
local ICON = {red = "missile", yellow = "plane"}
local COLOR = {red = 0xFF3030, yellow = 0xFFC800}
local shown

function nilka.draw()
  local i = service.info("airalert")
  local level = i and i.running and i.status:match("^%l+") or ""
  if not ICON[level] then level = "" end
  if level == shown then return end -- кадр лишається на полотні
  shown = level
  display.clear()
  if level ~= "" then icons.draw(ICON[level], 0, 0, 18, COLOR[level]) end
end
