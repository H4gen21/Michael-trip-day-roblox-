# Motorbike crash error from the driven-bus change fixed

- **Date:** 2026-12-26
- **Commit:** see `git log` for this file
- **Status:** Done. Checked in simulation; not verified in Studio.

## What changed

- **Cause:** in `16da2d9`, the driven bus now returns early from `hit` in `src/shared/Crash.lua`, and the line `local mass = big and big.mass or Parts.PLAYER_MASS` was removed with it. The `mass` declared a few lines above only lives inside its own `if` block, so the later use in `throwPlayer` read a global `mass`, which is nil. Any motorbike crash hard enough to throw the rider (force above `THROWN`, 42) then errored on the player's side. The bus path was not affected, because it returns before that line. The ride check (`check.py`) stopped there with `Crash:253: attempt to perform arithmetic on a nil value (global 'mass')`.
- **Fix:** `local mass = Parts.PLAYER_MASS` is declared again before the rider is thrown. For a motorbike rider this is exactly the value the removed line gave, so motorbike crashes behave as before `16da2d9`. The bus still returns early, so it still loses no speed and still flings what it hits.
- The rest of the `16da2d9` diff was checked for similar nil risks: none found. `Parts.massOf` always falls back to `CAR_MASS`, `Parts.blow` still sets its own `mass`, and `solidsOn` in `Traffic.client.lua` is handled while still nil.

## Checks

- `check.py places/world.rbxlx`, in a temporary copy with only the pre-existing speed-bump white-marks assertion skipped (440 bumps, as before): ran to the end, exit 0, no Lua error. The crash part ran: a car hit at 41 km/h and a motorbike hit at 65 km/h.
- `check_drive.py places/world.rbxlx`: ALL OK. Driving into 6 cars and 6 motorbikes at 75 km/h, the bus lost 0.0 km/h in every hit.
- All 43 Lua files in `src/` compile with lupa (Lua 5.4).
- `places/world.rbxlx` had its scripts refreshed with `refresh_scripts.py`. Only the `Crash` script differs, and everything outside the script sources is byte-identical, including the 100-part Gading Utara barrier row. No map build.
- Not verified in Studio.

## What it affects

`src/shared/Crash.lua`, `places/world.rbxlx`
