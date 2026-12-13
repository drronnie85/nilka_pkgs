-- Пакет nilka: бібліотека gps (NMEA 0183) поверх uart. lib/ -> /home/lib: require("gps").
return {
    name = "gps",
    version = "1.0",
    title = { en = "GPS library", uk = "Бібліотека GPS" },
    desc = { en = "GPS module (NMEA 0183: GGA, RMC) over the uart library",
             uk = "GPS-модуль (NMEA 0183: GGA, RMC) через бібліотеку uart" },
    author = "Андрій Ситников (drronnie85)",
    depends = { "uart>=1.0" },
}
