-- Пакет nilka: Диктофон. app/ -> /usr/apps/recorder, ярлик на робочому столі. Записи — ~/recordings.
return {
    name = "recorder",
    version = "1.2",
    requires = { "screen", "mic" },
    title = { en = "Recorder", uk = "Диктофон" },
    desc = { en = "Voice recorder: WAV notes from the built-in microphone", uk = "Голосові нотатки з вбудованого мікрофона (WAV): записати, прослухати, перейменувати" },
    author = "nilka",
    main = "recorder.lua",
    folder = "Tools", -- тека на робочому столі
    desktop = { "recorder.lua" },
}
