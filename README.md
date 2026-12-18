# Stealth Core

A Garmin Connect IQ (Monkey C) digital watch face for the fēnix 8, fēnix 9
and Enduro 3 families with a dot-matrix LCD look. AMOLED (416/454/466 px) and
Solar MIP (260/280 px, 64 colours) builds use the same layout, scaled from the
screen width; `manifest.xml` targets `enduro3`, `fenix843mm`, `fenix847mm`,
`fenix8pro47mm`, `fenix8solar47mm`, `fenix8solar51mm`, `fenix943mm`,
`fenix947mm`, `fenix9pro43mm`, `fenix9pro47mm`, `fenix9pro51mm`,
`fenix9prosolar47mm` and `fenix9prosolar51mm` with `minApiLevel 5.1.0`.
The app version is set by `version` in `manifest.xml`.

![454 px mockup](mockups/mockup_fenix8_454.png)
![260 px Solar mockup](mockups/mockup_solar_260.png)

## Layout

- a light triangle at 12 o'clock and ticks at 3/9 o'clock;
- weekday/date complication in the top band;
- a large hand-drawn dot-matrix `HH:MM`; the glyph table lives in
  `tools/glyphs.json` and `tools/gen_glyphs.py` writes it to
  `source/GlyphData.mc`;
- four configurable complications: a bold label over a value;
- a bottom row with a second time-zone/UTC offset or a fifth complication;
  the UTC value is drawn at the same text size as its UTC label;
- a blank gap below the time equal to the gap between the date row and the
  time row (the whole lower block is shifted down to make room).

On AMOLED always-on, when the device requires burn-in protection and the face
is asleep, only a dim dot-matrix HH:MM is drawn. Each lit matrix cell is a
small square dot (45% of the cell) whose shared offset cycles through a 3x3
grid inside the cell every minute, keeping the lit area to about 2% of the
round display.

Five complications are configured from the phone settings or by tapping the
face. Stored values 1–19 select a complication kind, 20 is off (the mapping
is unchanged from the original face). Three themes are available: normal
pale grey, stealth red and stealth green.

## Performance

- `onLayout()` creates a full-screen `BufferedBitmap` (`Graphics.createBufferedBitmap`).
  On MIP it uses a six-colour palette (the colours the face actually uses);
  on AMOLED it uses a full-colour cache with a palette fallback if the
  allocation does not fit. `onUpdate()` blits the cache and only rebuilds it
  when the minute changes, a complication callback fires, a setting or theme
  changes, or the face enters/leaves sleep.
- The 1 Hz `Timer` was removed: the system already calls `onUpdate()` once a
  second in high power and once a minute in low power.
- Settings are read once (`AppBase.onStart` / `AppBase.onSettingsChanged`),
  cached in the view, and never read from `onUpdate()`.
- Each glyph of the large time is pre-rendered into a small bitmap on first
  use and blitted instead of drawing hundreds of cells per frame.
- Complication `Id` objects are built once in `syncSlots()` and slot ids are
  numeric constants; the old string `equals()` chains are array lookups.
- Data-row labels use a larger, heavier (over-painted) cell, a brighter grey
  and more space above the value row; the bottom time-zone row uses the same
  treatment. See `docs/verification/README.md` for the before/after captures
  and simulator Watch Face Diagnostics numbers.

## Build and preview

```sh
./build.sh
```

`build.sh` finds the newest Connect IQ SDK installed by the SDK Manager
(macOS, Linux or Windows/Git Bash) and builds one `.prg` per device into
`build/`, which is not committed. Override the SDK with
`CONNECTIQ_SDK=/path/to/sdk` and the signing key with
`CONNECTIQ_DEVELOPER_KEY=/path/to/key.der` (default
`../developer_key.der`). Run one build in the simulator:

```sh
monkeydo build/stealth-core-fenix847mm.prg fenix847mm
```

Package the signed store upload (one release `.iq` with every manifest
product, named after the manifest version) with:

```sh
./build.sh --iq
```

Keep the same developer key for every release: an app signed with another key
cannot be published as an update.

Regenerate the launcher icon (dot-matrix time only, no wordmark) with
`python tools/render_icon.py`.

Regenerate the offline mockups after editing `tools/render_mockup.py`:

```sh
python tools/render_mockup.py 454 mockups/mockup_fenix8_454.png normal
python tools/render_mockup.py 260 mockups/mockup_solar_260.png normal
# also stealthgreen / stealth themes for the other mockup files
```

Verification screenshots and notes are in `docs/verification/`.

## Privacy

See [PRIVACY_POLICY.md](PRIVACY_POLICY.md). The short version: no data is
collected, stored, or transmitted. All sensor data stays on the watch.
