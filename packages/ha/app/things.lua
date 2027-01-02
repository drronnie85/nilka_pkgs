-- Що вміє кожен вид пристрою: іконка, дія дотиком, шаблони для Home Assistant.
local M = {}

-- tap — дія дотиком (nil — відкрити деталі)
local KINDS = {
  light = {icon = "tint", tap = "toggle", more = true},
  switch = {icon = "power", tap = "toggle"},
  input_boolean = {icon = "power", tap = "toggle"},
  fan = {icon = "refresh", tap = "toggle", more = true},
  humidifier = {icon = "tint", tap = "toggle"},
  cover = {icon = "bars", more = true},
  climate = {icon = "home", more = true},
  media_player = {icon = "audio", more = true},
  vacuum = {icon = "loop", more = true},
  lock = {icon = "eye_close", more = true},
  scene = {icon = "image", tap = "turn_on"},
  script = {icon = "play", tap = "turn_on"},
}

function M.kind(id)
  local d = id:match("^[^.]+")
  return KINDS[d] or {icon = "file"}, d
end

local list = {}
for d in pairs(KINDS) do list[#list + 1] = "'" .. d .. "'" end

local STATES = {
  on = _("On"), off = _("Off"), open = _("Open"), closed = _("Closed"), opening = _("Opening"), closing = _("Closing"),
  playing = _("Playing"), paused = _("Paused"), idle = _("Idle"), standby = _("Standby"), buffering = _("Playing"),
  heat = _("Heat"), cool = _("Cool"), auto = _("Auto"), dry = _("Dry"), fan_only = _("Fan"), heat_cool = _("Heat/cool"),
  locked = _("Locked"), unlocked = _("Unlocked"), cleaning = _("Cleaning"), docked = _("Docked"), returning = _("Returning"),
  low = _("Low"), medium = _("Medium"), mid = _("Medium"), high = _("High"),
  unavailable = _("No connection"), unknown = "",
}
function M.state_name(s) return STATES[s] or s end

-- Стан у списку: сцени й скрипти його не мають
function M.value(id, s, extra)
  local _k, d = M.kind(id)
  if d == "scene" or d == "script" then return s == "on" and M.state_name(s) or "" end
  if extra and extra ~= "" and s ~= "off" then return extra end -- яскравість, задана температура
  return M.state_name(s)
end

-- ---------------------------------------------------------------- шаблони Jinja2. Рядок пристрою: id, стан, додатково, назва

local HEAD = "{% set D=[" .. table.concat(list, ",") .. "] %}{% macro row(e) %}{{e}}\t{{states(e)}}\t"
  .. "{% if e[:6]=='light.' and is_state(e,'on') and state_attr(e,'brightness') %}{{(state_attr(e,'brightness')/2.55)|round|int}}%"
  .. "{% elif e[:8]=='climate.' and state_attr(e,'temperature') %}{{state_attr(e,'temperature')}}°{% endif %}"
  .. "\t{{state_attr(e,'friendly_name') or e}}\n{% endmacro %}"
local MINE = "e.split('.')[0] in D and states[e] and not is_hidden_entity(e) and states(e)!='unavailable'"

local function quoted(ids)
  local o = {}
  for i, id in ipairs(ids) do o[i] = "'" .. id .. "'" end
  return "[" .. table.concat(o, ",") .. "]"
end

-- Рядки саме цих пристроїв
function M.rows(ids) return HEAD .. "{% for e in " .. quoted(ids) .. " %}{{row(e)}}{% endfor %}" end

-- Вибране, далі кімнати: "@", id, скільки пристроїв, скільки світить, назва
function M.home(favorites)
  return M.rows(favorites)
    .. "{% macro room(id,l,name) %}{% set n=namespace(c=0,on=0) %}{% for e in l if " .. MINE .. " %}{% set n.c=n.c+1 %}"
    .. "{% if e[:6]=='light.' and is_state(e,'on') %}{% set n.on=n.on+1 %}{% endif %}{% endfor %}"
    .. "{% if n.c %}@\t{{id}}\t{{n.c}}\t{{n.on}}\t{{name}}\n{% endif %}{% endmacro %}"
    .. "{% for n in areas()|map('area_name')|sort %}{{room(area_id(n),area_entities(area_id(n)),n)}}{% endfor %}"
    .. "{{room('',states|map(attribute='entity_id')|reject('in',areas()|map('area_entities')|sum(start=[]))|list,'')}}"
end

-- Сторінка пристроїв кімнати ("" — ті, що без кімнати): "#", скільки всього; рядки з from до to
function M.room(area, from, to)
  local all = area ~= "" and "area_entities('" .. area .. "')"
    or "states|map(attribute='entity_id')|reject('in',areas()|map('area_entities')|sum(start=[]))|list"
  return HEAD .. "{% for e in " .. all .. "|sort if " .. MINE .. " %}{% if loop.first %}#{{loop.length}}\n{% endif %}"
    .. "{% if loop.index>=" .. from .. " and loop.index<=" .. to .. " %}{{row(e)}}{% endif %}{% endfor %}"
end

-- Подробиці одного пристрою: рядки ключ=значення
local ATTRS = {
  light = {"brightness", "color_temp_kelvin", "min_color_temp_kelvin", "max_color_temp_kelvin", "supported_color_modes"},
  climate = {"temperature", "current_temperature", "min_temp", "max_temp", "target_temp_step", "hvac_modes", "fan_mode", "fan_modes"},
  media_player = {"volume_level", "is_volume_muted", "media_title", "media_artist", "source", "source_list", "supported_features"},
  cover = {"current_position", "supported_features"},
  fan = {"percentage", "supported_features"},
}
function M.details(id)
  local _k, d = M.kind(id)
  local o = {"{% set e='" .. id .. "' %}state={{states(e)}}\nname={{state_attr(e,'friendly_name') or e}}"}
  for _i, a in ipairs(ATTRS[d] or {}) do
    -- supported_features у HA — набір прапорців: без int вийшов би список
    o[#o + 1] = "{% set v=state_attr(e,'" .. a .. "')" .. (a == "supported_features" and "|int(0)" or "") .. " %}{% if v is not none %}\n" .. a
      .. "={{v|join('\t') if v is iterable and v is not string else v}}{% endif %}"
  end
  return table.concat(o)
end

function M.parse(text) -- ключ=значення -> таблиця
  local t = {}
  for k, v in text:gmatch("([%w_]+)=([^\n]*)") do t[k] = v end
  return t
end

function M.split(s)
  local t = {}
  for v in (s or ""):gmatch("[^\t]+") do t[#t + 1] = v end
  return t
end

return M
