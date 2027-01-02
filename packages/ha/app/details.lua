-- Екран одного пристрою: яскравість, температура, гучність... Живе в пам'яті, лише поки відкритий.
local api, things = require("api"), require("things")

return function(app, id)
  local kind, domain = things.kind(id)
  local text, err = api.render(things.details(id))
  if not text then return app.fail(err) end
  local d = things.parse(text)
  local m = ui.Menu(d.name)
  local later = {} -- повзунок: надіслати, коли спинився

  local function act(service, data)
    data = data or {}
    data.entity_id = id
    local ok, e = api.call(domain .. "." .. service, data)
    if not ok then app.fail(e) end
    return ok
  end
  local function has(bit) return (tonumber(d.supported_features) or 0) & bit ~= 0 end

  local power
  local function slider(icon, title, o, service, key, scale)
    if not o.value then o.value = o.min or 0 end
    return m:slider(icon, title, o, function(_m, _i, v)
      later[service .. key] = {t = sys.millis(), service = service, key = key, v = v * (scale or 1)}
    end)
  end
  local function button(icon, title, service, data)
    m:add(icon, title, function() act(service, data) end)
  end
  -- Вибір зі списку
  local function choice(icon, title, key, list, value, service)
    local values = things.split(list)
    if #values == 0 then return end
    local names = {}
    for i, v in ipairs(values) do names[i] = things.state_name(v) end
    m:add(icon, title, value and things.state_name(value) or "", function(_m, i)
      local k = ui.menu(title, names)
      if k and act(service, {[key] = values[k]}) then m:set_value(i, names[k]) end
    end)
  end

  if kind.tap == "toggle" then
    power = m:add("power", _("Power"), things.state_name(d.state), function(_m, i)
      if act("toggle") then
        d.state = d.state == "on" and "off" or "on"
        m:set_value(i, things.state_name(d.state))
      end
    end)
  end
  if domain == "light" then
    local modes = d.supported_color_modes or ""
    if modes ~= "onoff" and modes ~= "" then
      slider("tint", _("Brightness"), {min = 1, max = 100, step = 5, unit = "%",
        value = math.max(1, ((tonumber(d.brightness) or 0) / 2.55 + 0.5) // 1 | 0)}, "turn_on", "brightness_pct")
    end
    local lo, hi = tonumber(d.min_color_temp_kelvin), tonumber(d.max_color_temp_kelvin)
    if modes:find("color_temp") and lo and hi then
      lo, hi = (lo + 99) // 100 * 100 | 0, hi // 100 * 100 | 0
      slider("image", _("Warm — cold"), {min = lo, max = hi, step = 100, unit = "K", value = (tonumber(d.color_temp_kelvin) or lo) // 1 | 0},
        "turn_on", "color_temp_kelvin")
    end
    if modes:find("rgb") or modes:find("hs") or modes:find("xy") then
      m:add("edit", _("Colour"), function()
        local c = ui.pick_color(d.name, 0xFF8000)
        if c then act("turn_on", {rgb_color = {c >> 16 & 255, c >> 8 & 255, c & 255}}) end
      end)
    end
  elseif domain == "climate" then
    if d.current_temperature then m:add("home", _("Now"), d.current_temperature .. "°") end
    if d.temperature then
      m:add("up", _("Temperature"), d.temperature .. "°", function(_m, i)
        local v = ui.pick_number(_("Temperature"), tonumber(d.temperature), {min = tonumber(d.min_temp) or 5, max = tonumber(d.max_temp) or 35,
          step = tonumber(d.target_temp_step) or 0.5, unit = "°"})
        if v and act("set_temperature", {temperature = v}) then
          d.temperature = ("%g"):format(v)
          m:set_value(i, d.temperature .. "°")
        end
      end)
    end
    choice("refresh", _("Mode"), "hvac_mode", d.hvac_modes, d.state, "set_hvac_mode")
    choice("loop", _("Fan"), "fan_mode", d.fan_modes, d.fan_mode, "set_fan_mode")
  elseif domain == "media_player" then
    if d.media_title then m:add("audio", d.media_title, d.media_artist or "") end
    if d.state == "off" and has(128) then button("power", _("Turn on"), "turn_on") end
    if has(1) or has(16384) then button("play", _("Play / pause"), "media_play_pause") end
    if has(4) then
      slider("volume", _("Volume"), {min = 0, max = 100, step = 2, unit = "%", value = ((tonumber(d.volume_level) or 0) * 100 + 0.5) // 1 | 0},
        "volume_set", "volume_level", 0.01)
    end
    if has(32) then button("next", _("Next"), "media_next_track") end
    if has(16) then button("prev", _("Previous"), "media_previous_track") end
    if has(2048) then choice("list", _("Source"), "source", d.source_list, d.source, "select_source") end
    if d.state ~= "off" and has(256) then button("power", _("Turn off"), "turn_off") end
  elseif domain == "cover" then
    button("up", _("Open the cover"), "open_cover")
    if has(8) then button("stop", _("Stop"), "stop_cover") end
    button("down", _("Close the cover"), "close_cover")
    if has(4) then
      slider("bars", _("Position"), {min = 0, max = 100, step = 5, unit = "%", value = tonumber(d.current_position) or 0},
        "set_cover_position", "position")
    end
  elseif domain == "fan" and has(1) then
    slider("refresh", _("Speed"), {min = 0, max = 100, step = 10, unit = "%", value = (tonumber(d.percentage) or 0) // 1 | 0},
      "set_percentage", "percentage")
  elseif domain == "vacuum" then
    button("play", _("Start"), "start")
    button("pause", _("Pause"), "pause")
    button("home", _("Return to base"), "return_to_base")
  elseif domain == "lock" then
    button("eye_close", _("Lock"), "lock")
    m:add("eye", _("Unlock"), function()
      if ui.ask(_("Unlock?"), d.name, false) then act("unlock") end
    end)
  end

  m:separator()
  local star = m:add("ok", "", function(_m, i)
    app.favorite(id)
    m:set(i, {text = app.is_favorite(id) and _("Remove from favorites") or _("Add to favorites")})
  end)
  m:set(star, {text = app.is_favorite(id) and _("Remove from favorites") or _("Add to favorites")})

  local function flush(all)
    for k, p in pairs(later) do
      if all or sys.millis() - p.t > 400 then
        later[k] = nil
        if act(p.service, {[p.key] = p.v}) and domain == "light" and power and d.state ~= "on" then
          d.state = "on"
          m:set_value(power, things.state_name("on"))
        end
      end
    end
  end
  m.interval = 300
  m.on_tick = function() flush() end
  m:show()
  flush(true)
end
