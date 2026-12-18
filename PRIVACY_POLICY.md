# Privacy Policy — Stealth Core

**Last updated:** 2025-01-01

## Overview

Stealth Core is a watch face for Garmin Connect IQ devices. It displays time,
date, and user-configurable complications (such as heart rate, steps, battery,
sunrise/sunset times) on the watch screen.

## Data Collection

**Stealth Core does not collect, store, transmit, or share any personal data.**

- All sensor data (heart rate, steps, altitude, etc.) is read locally on the
  watch via the Connect IQ Complications API and displayed on screen.
- No data leaves the device.
- No analytics, tracking, or advertising SDKs are included.
- No network requests are made.

## Permissions

The app requests the following Connect IQ permissions:

- **ComplicationSubscriber** — to read complication data (heart rate, steps,
  battery, sunrise/sunset, etc.) for display on the watch face.
- **Positioning** — to display altitude as an optional complication. Position data
  is read locally and never transmitted.

## Settings

User preferences (complication slot selections, theme, UTC offset) are stored
locally on the device using the Connect IQ Properties API. They are not
transmitted to any server.

## Third-Party Services

None. The app does not integrate with any third-party services.

## Children's Privacy

The app is not directed at children under 13 and does not knowingly collect
data from children.

## Changes to This Policy

Any changes to this privacy policy will be posted in this repository.

## Contact

For questions about this privacy policy, please open an issue on the
[GitHub repository](https://github.com/kpkdev/garmin_core_watchface).
