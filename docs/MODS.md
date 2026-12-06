# Mods

Per-game overlay manager. Import a `.zip` or `.7z` from Files, extract into
`Documents/Games/<appid>`, and keep a backup of every overwritten file under
`.cinderforge-mods/backups/<mod-id>/`.

Enable, disable, and uninstall are per mod. Load order is a list: later
enabled mods win when two packs write the same relative path.

Wine DLL overrides (dinput8, winhttp, version, d3d11, …) default to
`native,builtin` so loader DLLs next to the exe are tried before Wine's
builtin. That is the usual REFramework / BepInEx / ReShade-style setup.

**Injection mods are untested on iOS.** Wine is userspace. Kernel injectors
and some anti-cheat-adjacent loaders will not run. Solid, AES, and BCJ 7z
archives need to be re-exported as zip.
