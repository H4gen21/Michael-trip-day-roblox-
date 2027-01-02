# 2 January 2027: a death wobble on speed bumps, instead of always falling

**Asked by ran:** too fast over a speed bump should not be instant death. Give a chance of a death wobble with a quick-time event; the faster, the likelier an instant fall. At 60 to 70: 30% fine, 40% wobble, 40% fall. That adds up to 110%, so the fall became 30%.

## What changed

- **The odds** (motorbike, usual bump). Between two speeds they change evenly.

| km/h | fine | death wobble | falls at once |
| --- | --- | --- | --- |
| 42 and slower | 100% | 0 | 0 |
| 55 | 60% | 35% | 5% |
| 60 to 70 | 30% | 40% | 30% |
| 85 | 10% | 35% | 55% |
| 100 and faster | 3% | 12% | 85% |

- **Tall bumps** (Graha Raya) have the same odds at lower speeds: 30/40/30 from 38 to 46 km/h, 85% falls from 70.
- Leaning into a bend or braking hard on the bump adds up to 25 points to the chance to fall at once, as before.
- **The death wobble:** the motorbike lands and the handlebar slaps from side to side. The screen lights up left or right, 4 to 6 times. Steer that way before the bar runs out (0.7 to 1.05 seconds, a little longer the first time). Every one that is caught makes it calmer. Too late or the wrong way: a fall. Holding one way does not count; it must be a new press.
- Works with the steering keys the player has set (and shows them), a gamepad, the touch stick, and by tapping the two large buttons.
- During it the gas does nothing and the brakes work at 40%. Slowed down below 5 km/h it is over.
- Cars and the bus are as before: they never fall over.

## Where

- `src/shared/SpeedBumps.lua`: `ODDS` at the top.
- `src/shared/DeathWobble.lua`: the event and its buttons. `TIMES`, `WINDOW` at the top make it easier or harder.
- `src/client/BikeClient.client.lua`: gas, steering and handlebar during the wobble.

## Tested

`check_feel.py`: the odds, saved and failed events at 15 to 144 frames a second, changed keys, the touch buttons, tall bumps, cars and the bus. All other checks pass. Not seen in Studio yet, nor on a real phone.

Claude's own choices: every number outside 60 to 70 km/h, how often and how fast the event asks, and the brakes.
