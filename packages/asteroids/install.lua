-- Пакет nilka: Asteroids. Типове встановлення: app/ -> /home/apps/asteroids, ярлик на робочому столі.
return {
    name = "asteroids",
    version = "1.1",
    requires = { "screen" },
    title = { en = "Asteroids", uk = "Астероїди" },
    desc = { en = "Classic arcade: shoot the asteroids, don't crash", uk = "Класична аркада: збивай астероїди й не врізайся" },
    author = "Andrii \"and3rson\" Dunai (KeiraOS); nilka port",
    main = "asteroids.lua",
    desktop = { "asteroids.lua" },
}
