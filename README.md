# Dot Matrix

A Garmin Connect IQ digital watch face for the fēnix 8 family: a large
dot-matrix HH:MM, the date, four configurable data fields and a fifth field
that defaults to a second time zone. Normal, stealth red and stealth green
themes.

![Preview](mockups/mockup_fenix8_454.png)

## Supported devices

| Device | Screen |
| --- | ---: |
| fēnix 8 43 mm (`fenix843mm`) | 416×416 AMOLED |
| fēnix 8 47 mm (`fenix847mm`) | 454×454 AMOLED |
| fēnix 8 Pro 47 mm (`fenix8pro47mm`) | 454×454 AMOLED |
| fēnix 8 Solar 47 mm (`fenix8solar47mm`) | 260×260 MIP |
| fēnix 8 Solar 51 mm (`fenix8solar51mm`) | 280×280 MIP |

The layout is drawn procedurally from fractions of the screen width, so one
resource set serves every size.

## Build

```sh
./build.sh
```

The script finds the newest Connect IQ SDK installed by the SDK Manager
(macOS, Linux or Windows/Git Bash). Override it with
`CONNECTIQ_SDK=/path/to/sdk`, and the signing key with
`CONNECTIQ_DEVELOPER_KEY=/path/to/key.der` (default
`../garmin-core/developer_key.der`). Output is one `.prg` per device in
`build/`, which is not committed.

```sh
monkeydo build/dot-matrix-fenix847mm.prg fenix847mm
```

## Settings

Set in the Connect IQ phone app, or on the watch by tapping the face:

- **Complications 1–4** (row) and **bottom slot**: heart rate, steps,
  altitude, barometer, temperature, weather, battery, calories, calendar,
  next sunrise/sunset, sunset, stress, Body Battery, sleep score, pulse ox,
  intensity minutes, floors, notifications, second time zone, or off.
- **Second time zone UTC offset**: whole hours, −12 to +14.
- **Stealth theme**: normal (pale grey), stealth red or stealth green.

Values above 999 are shortened with a `k` suffix (`10329` → `10.3k`).

## Source layout

| Path | Contents |
| --- | --- |
| `source/SuuntoCoreWatchFace.mc` | App, view, drawing, complication formatting |
| `source/SettingsMenu.mc` | On-watch settings menu and property helpers |
| `source/GlyphData.mc` | Generated dot-matrix glyph table (do not edit) |
| `tools/gen_glyphs.py` | Regenerates `GlyphData.mc` and `glyphs.json` from the font |
| `tools/render_mockup.py` | Offline preview renderer (Pillow) |
| `mockups/` | Rendered previews |
