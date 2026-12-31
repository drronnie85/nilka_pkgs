-- Рідші дії «ІЧ-пульта»: запис з пульта, ручний код, зміна кнопки, імпорт .ir. Окремо від menus.lua, щоб код був у пам'яті
-- лише на час дії (без PSRAM кожні 10 КБ — помітні).

local ir = require("ir")

return function(app, action, ...)
local fail, send, save, settings, device = app.fail, app.send, app.save, app.settings, app.device
local E = {}

-- Чекати сигнал пульта. -> код або nil
function E.listen(title)
  if not device().rx then
    if ui.ask(_("No receiver"), _("To learn, connect an IR receiver (VS1838B) and choose its pin. Open settings?"), false) then settings() end
    if not device().rx then return end
  end
  local caught
  local m = ui.Menu(title)
  m:add("refresh", _("Press a button on the remote..."), "")
  m.interval = 50
  m.on_tick = function(m)
    if caught then return end
    local code, err = device():receive{timeout = 800}
    if code then
      caught = code
      m:close()
    elseif err then
      fail(_(err))
      m:close()
    end
  end
  m:show()
  return caught
end

local function hex_input(title, value)
  local s = ui.input(title, value and string.format("%X", value) or "", false)
  if not s then return end
  local v = tonumber(s, 16)
  if not v then fail(_("Enter a hexadecimal number")) end
  return v and math.tointeger(v)
end

function E.manual()
  local i = ui.menu(_("Protocol"), ir.PROTOCOLS)
  if not i then return end
  local a = hex_input(_("Address (hex)"))
  local c = a and hex_input(_("Command (hex)"))
  return c and {protocol = ir.PROTOCOLS[i], address = a, command = c}
end

-- Додати кнопку: перевірити й назвати
function E.add_button(r, code)
  if not code then return end
  local done
  local m = ui.Menu(_("New button"))
  m:add("ok", ir.describe(code))
  m:add("play", _("Test"), function() send(code) end)
  m:add("save", _("Save"), function()
    local name = ui.input(_("Name"), "")
    if name and name ~= "" then
      code.name = name
      r[#r + 1] = code
      done = save(r)
      return true
    end
  end)
  m:select(2)
  m:show()
  return done
end

-- -> true — перенести кнопку в меню
function E.button_actions(r, b)
  local moving
  local m = ui.Menu(b.name)
  m:add("play", _("Test"), function() send(b) end)
  m:add("edit", _("Rename"), function()
    local name = ui.input(_("Name"), b.name)
    if name and name ~= "" then
      b.name = name
      save(r)
      return true
    end
  end)
  m:add("refresh", _("Learn again"), function()
    local code = E.listen(b.name)
    if code then
      for _i, k in ipairs{"protocol", "address", "command", "frequency", "duty", "data", "file", "raw"} do b[k] = code[k] end
      save(r)
      return true
    end
  end)
  m:add("shuffle", _("Move"), function()
    moving = true
    return true
  end)
  m:add("trash", _("Delete"), function()
    if ui.ask(_("Delete this button?"), b.name, false) then
      for i, x in ipairs(r) do
        if x == b then table.remove(r, i) break end
      end
      save(r)
      return true
    end
  end)
  m:separator()
  m:add("ok", ir.describe(b))
  m:show()
  return moving
end

-- Скопіювати .ir (готовий чи з картки) у свої пульти
function E.import(path, name)
  local list, err = ir.load(path)
  if not list then return fail(_(err)) end
  local good = {}
  for _i, b in ipairs(list) do
    if b.data or b.raw or b.protocol and ir.encode(b) then good[#good + 1] = b end
  end
  if #good == 0 then return fail(_("No supported signals in this file")) end
  if #good < #list then ui.notify(_("Skipped: %d", #list - #good), 4000) end
  good.name = app.free_name(name)
  if save(good) then return good.name end
end

return E[action](...)
end
