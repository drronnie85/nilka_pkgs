# lc

Two-panel file manager like mc

```
lc [DIR [DIR2]]
```

The left panel is DIR or the current folder, the right one DIR2 or `/home`.

- `Tab` — the other panel
- `Enter` — open a folder or view a file
- `Space` — mark
- `F3`, `3` — view
- `F4`, `4` — edit: `$EDITOR`, or `nano` if installed
- `F5`, `5` — copy
- `F6`, `6` — move, rename
- `F7`, `7` — new folder
- `F8`, `8` — delete
- `F10`, `0`, `q` — quit

The digits are for terminals without F keys. Full trust opens files outside the allowed folders: `perm allow lc '*'`.

See also: `nano`, `perm`.
