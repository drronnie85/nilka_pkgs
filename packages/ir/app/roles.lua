-- Назви кнопок у файлах .ir — хто як назвав: "Vol_up", "VOL +", "Volume Up". role("Vol +") -> "volup"; невідома назва -> nil

local ALIAS = {
  power = "power on_off pwr power_toggle",
  mute = "mute",
  volup = "vol_up vol+ volume_up volume+ vol_+ vol_plus volup",
  voldn = "vol_dn vol_down vol- vol_dwn volume_down volume- vol_- vol_minus voldown",
  chup = "ch_next ch_up ch+ ch_+ channel_up chan_up chann_up channel+ prog_+ prog+ pr+ p+ cn_next p_up",
  chdn = "ch_prev ch_down ch_dn ch- ch_- channel_down chan_down chann_down channel- channnel- prog_- prog- pr- p- cn_prev p_down",
  up = "up up_arrow arrow_up arw_up cursor_up nav_up",
  down = "down dn dwn down_arrow arrow_down arw_down cursor_down nav_down",
  left = "left left_arrow arrow_left arw_left cursor_left nav_left",
  right = "right right_arrow arrow_right arw_right cursor_right nav_right",
  ok = "ok enter select ok/enter ok_enter center ent",
  back = "back return back_return last previous exit/back",
  home = "home smart smart_hub smarthub webos myapp my_apps my_app apps",
  menu = "menu settings setup q_menu options option tools",
  source = "source input sources inputs tv/av av tv_video input_av input/av eingangsquelle",
  exit = "exit",
  info = "info i information display",
  guide = "guide epg tv_guide",
  list = "list ch_list chlist channel_list",
  text = "text txt teletext ttx",
  cc = "subtitle subtitles sttl cc caption captions",
  red = "red r red_button red_1 red_(1_dot)",
  green = "green g green_button green_2 green_(2_dots)",
  yellow = "yellow y yelow yellow_button yellow_3 yellow_(3_dots)",
  blue = "blue b blue_button blue_4 blue_(4_dots)",
  play = "play play_pause play/pause play_pa resume",
  pause = "pause freeze",
  stop = "stop",
  rew = "rewind rew rwd rr reverse fast_ba backward backwd bkwd fast_backwards <<_rwd rev",
  ff = "forward fwd ff fast_forward fastforward fast_fwd fast_fo ffwd ffd fw >>_ff",
  rec = "rec record rec/*",
  netflix = "netflix",
  youtube = "youtube",
  prime = "prime_video primevideo prime amazon",
}

local MAP = {}
for role, names in pairs(ALIAS) do
  for n in names:gmatch("%S+") do MAP[n] = role end
end

local function role(name)
  local n = name:lower():gsub("[%s%.]+", "_"):gsub("^_+(.)", "%1")
  return MAP[n] or n:match("^%d$")
end

-- Список кнопок файлу -> {роль = кнопка}: з однакових назв — перша
return function(list)
  if type(list) == "string" then return role(list) end
  local out = {}
  for _i, b in ipairs(list) do
    local r = role(b.name)
    if r and not out[r] then out[r] = b end
  end
  return out
end
