-- Пакет nilka: Датчик руху. app/ -> /usr/apps/motion, ярлик на робочому столі.
return {
    name = "motion",
    version = "1.0",
    requires = { "screen", "imu" },
    title = { en = "Motion sensor", uk = "Датчик руху" },
    desc = { en = "Motion sensor test: a ball rolls where you tilt the device; acceleration, rotation, steps", uk = "Перевірка датчика руху: кулька котиться туди, куди нахилено; прискорення, оберти, кроки" },
    author = "nilka",
    main = "motion.lua",
    desktop = { "motion.lua" },
}
