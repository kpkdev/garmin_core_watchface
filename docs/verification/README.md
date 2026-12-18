# Performance verification — digital face

Simulator: Connect IQ SDK 9.3.1 (fenix 8 simulator), screenshots cropped at
the native device resolution from the simulator window.

## Watch Face Diagnostics (fenix 8 Solar 47 mm, low power)

The simulator's Watch Face Diagnostics dialog only reports the low-power
update path. The digital face has no `onPartialUpdate()`; its onUpdate runs
only at the top of the minute in low power, so the dialog keeps the same
numbers before and after the cache work:

| | Total | Execution | Graphics | Display |
| --- | ---: | ---: | ---: | ---: |
| before | 6 | 6 | 0 | 0 |
| after | 6 | 6 | 0 | 0 |

The diagnostic dialog is disabled on AMOLED devices and does not expose a
high-power `onUpdate()` average, so no separate onUpdate number is
reported here. The cache makes the high-power per-second call a single
`drawBitmap` blit.

## Screenshots

- `before/` — captured from `main` before any change.
- `after_perf/` — captured from the tree after item 5 (all performance work
  complete, no design changes applied yet) for an apples-to-apples
  comparison.
- `after/` — final tree including the item 9 label design.

`fenix847mm` (454 px) and `fenix8solar51mm` (280 px) were captured at
06:30:00 for all three themes (normal, stealth red, stealth green).
`fenix8solar47mm` (260 px) was also captured for all themes to cover the
item 4 pixel comparison. The simulator screenshot differs by a handful of
anti-aliased edge pixels because the buffered bitmap stores colours at a
different precision from the direct screen path; shapes, layout and text are
unchanged.

Diagnostics: `before/diag_digital_solar47.png` and
`after/diag_digital_solar47.png`.

## Final design revision

`after/d847_theme0.png` and `after/d47_theme0.png` were refreshed after the
final layout tweak: the lower block now sits below a blank gap matching the
date-to-time gap. `after_perf/` is unchanged (it predates the design work).

## AMOLED always-on layout

When `System.getDeviceSettings().requiresBurnInProtection` is true and the
face is asleep (`onEnterSleep`), `onUpdate` clears to black and draws only
the dot-matrix HH:MM in a dim colour (`0x70746B`), nudged on a 7x7 pixel
grid that changes every minute. No date, labels, markers or second hand.
`after/aod_d847_0630.png` and `after/aod_d847_0632.png` show the shift.
On MIP (`requiresBurnInProtection` false) the normal low-power face is
unchanged.
