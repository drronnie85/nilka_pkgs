-- Список записів: меню поверх диктофона. Окремо — у пам'яті лише поки відкритий: без PSRAM вона потрібна записові
local DIR, clock, seconds_of, recordings, title_of

local function item_menu(name) -- -> "play" | "changed" | nil
  local p, result = DIR .. "/" .. name, nil
  local m = ui.Menu(title_of(name))
  m:add("play", _("Play"), clock(seconds_of(p)), function() result = "play" return true end)
  m:add("edit", _("Rename"), function()
    local t = ui.input(_("Rename"), title_of(name))
    t = t and t:gsub('[/\\:*?"<>|]', "-"):gsub("^%s+", ""):gsub("[%s.]+$", "")
    if not t or t == "" or t == title_of(name) then return end
    local to = DIR .. "/" .. t .. ".wav"
    if fs.exists(to) then
      ui.alert(_("Rename"), _("This name is taken"))
      return
    end
    fs.rename(p, to)
    result = "changed"
    return true
  end)
  m:add("trash", _("Delete"), function()
    if ui.ask(_("Delete the recording?"), title_of(name), false) then
      fs.remove(p)
      result = "changed"
      return true
    end
  end)
  m:show()
  return result
end

return function(...) -- -> вибраний файл | nil
  DIR, clock, seconds_of, recordings, title_of = ...
  local m = ui.Menu(_("Recordings"))
  local chosen
  local function fill()
    m:clear()
    local names = recordings()
    for _i, name in ipairs(names) do
      m:add(nil, title_of(name), function(m)
        local r = item_menu(name)
        if r == "play" then
          chosen = DIR .. "/" .. name
          return true
        elseif r == "changed" then
          fill()
        end
      end)
    end
    if #names == 0 then m:add(nil, _("No recordings yet")) end
    m:separator()
    m:add("settings", _("Settings"), function() ui.config() end)
  end
  fill()
  m:show()
  controller.get_state() -- натиснуте в меню — не нам
  return chosen
end

