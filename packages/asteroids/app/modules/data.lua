ROOT = 'resources/'

data = {
    ASTEROID_16_SPRITE = resources.load_image(ROOT .. "asteroid_16.bmp", MAGENTA),
    ASTEROID_32_SPRITE = resources.load_image(ROOT .. "asteroid_32.bmp", MAGENTA),
    ASTEROID_48_SPRITE = resources.load_image(ROOT .. "asteroid_48.bmp", MAGENTA),
    ASTEROID_64_SPRITE = resources.load_image(ROOT .. "asteroid_64.bmp", MAGENTA),

    SHIP_SPRITE = resources.load_image(ROOT .. "ship.bmp", MAGENTA),
    SHIP_FORWARD_SPRITE = resources.load_image(ROOT .. "ship_forward.bmp", MAGENTA),
    SHIP_BACKWARD_SPRITE = resources.load_image(ROOT .. "ship_backward.bmp", MAGENTA),

    BANNER = {}, -- nilka: див. data.banner
    PRESS_START = resources.load_image(ROOT .. "press_start.bmp"),
    YOU_ARE_DEAD = resources.load_image(ROOT .. "game_over.bmp"),

    SHOOT_SOUND = resources.load_audio(ROOT .. "shoot.wav"),
    BOOM_SOUND = resources.load_audio(ROOT .. "boom.wav"),
    DEATH_SOUND = resources.load_audio(ROOT .. "death.wav"),

    -- Мелодії для баззера: частоти, кожна нота — 1/8 (nilka: таблиці нот складає playsound)
    SHOOT_MELODY = { 880, 784, 698, 659, 587, 523, 440, 392, 349, 330, 294, 262 },

    BOOM_MELODY = { 440, 392, 349, 330, 294, 262, 220, 196, 175, 165, 147, 131, 123, 110, 98, 88 },

    -- Low-pitch (100-200 Hz) noise.
    DEATH_MELODY = { 200, 100, 150, 200, 100, 150, 100, 150, 100, 150, 50, 100, 50, 100, 50, 100, 50, 100, 50, 100, 50 },
}

-- nilka: банери заставки — лише поки вона на екрані: без PSRAM їхня пам'ять потрібніша грі. Вантажаться по одному; забракло
-- місця (після смерті ще грає звук) — спробуємо трохи згодом
local next_try = 0
function data.banner()
    local all = data.BANNER
    if #all < 4 and util.time() >= next_try then
        local ok, image = pcall(resources.load_image, ROOT .. "banner" .. #all + 1 .. ".bmp")
        if ok and image then
            all[#all + 1] = image
        else
            next_try = util.time() + 0.5
        end
    end
    return all[math.random(1, math.max(#all, 1))]
end

return data