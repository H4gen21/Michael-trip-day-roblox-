# Traffic uses the U-turns

- **Date:** 2026-12-24
- **Commit:** `2a12357` (also `b68dfc0`, `0ae7d06`, `809cbff`, `915d6fd`, `fbe86b8`, `35e947c`, `0c01cad`)
- **Status:** Done.

## What changed

- Traffic turns round at U-turn openings and stays clear of the dividers.
- Wider U-turn gaps and names on small streets.
- `uturns.py` finds the openings after each world build.

## What it affects

`uturns.py`, `UTurns.lua`, traffic scripts
