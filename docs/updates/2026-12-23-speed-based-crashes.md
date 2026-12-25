# Crashes that depend on speed

- **Date:** 2026-12-23
- **Commit:** `bd257ae` (also `9c05266`, `237b1d6`, `6113a68`, `10352fb`)
- **Status:** Done.

## What changed

- A slow hit is a bump or dent. A fast hit throws the rider and wrecks vehicles.
- Standing still only ever gets you bumped.

## What it affects

`Crash.lua`, `check_crash.py`
