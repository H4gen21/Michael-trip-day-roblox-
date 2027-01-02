# No "Get on" behind a menu

- **Date:** 2027-01-02
- **Commit:** the one that adds this file
- **Status:** Not seen in Studio yet: PC 2 waited for a sign-in.

ran saw "Get on" (E) of their own motorbike over the main menu (QA-121).

The prompts were only switched off when the seat changed, so a rider who already sat down before that was watched kept them. Now `BikeClient` decides it all the time: prompts show only to a player on foot, with no menu, garage, lobby, loading screen or vehicle card open. This covers motorbikes, cars, passenger seats, buses and seats at stations, as they all use Roblox's own prompts. `MainMenu` also switches them off when it opens, before the rest of the game has loaded.

To test: the main menu, the garage and a lobby show no prompt; on foot beside a motorbike "Get on" is back.
