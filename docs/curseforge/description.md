**Summary**

A radial menu for priest buffs: hold the middle mouse button, flick toward a buff, let go. Group buffs on top, single-target buffs below, Inner Fire on the side.

---

# Forever Buff Wheel

Buffing a raid means seven spells on seven buttons. Forever Buff Wheel puts them on one key. Hold it and a wheel opens at your cursor. Move toward the buff you want and let go to cast it. No action bar space, no macros.

## The wheel
- **Top row:** Prayer of Fortitude, Prayer of Spirit, Prayer of Shadow Protection.
- **Bottom row:** the same buffs for one target: Power Word: Fortitude, Divine Spirit, Shadow Protection. Each sits right under its group version, so up is the group and down is a single target.
- **Right:** Inner Fire.
- Casts the **highest rank you know**, on your friendly target or on yourself if you have none.
- Spells you have not learned yet stay hidden. Their neighbours take over the empty space, so the other buffs keep their direction.
- Let go in the middle to cancel.
- The global cooldown runs as a clock sweep over the icons.
- **Group buffs show your candles:** Holy Candles for the first rank of Prayer of Fortitude, Sacred Candles for everything above. The number turns red at zero.
- A buff you cannot cast right now (out of mana, missing reagent) is greyed out.

## In combat
The game does not let addons change what a key casts during combat. Out of combat the wheel works as usual. In combat the key casts the buff you picked last, which is usually the one you want to refresh.

## Make it yours
- **Any key:** the middle mouse button by default, or mouse button 4 or 5, or a keyboard key, with or without Shift, Ctrl or Alt.
- **Switch each buff on or off.**
- **Move each buff** to any of eight places on the wheel. Pick a taken place and the two buffs swap.
- Spell name in the middle of the wheel or below it.
- Radius, icon size, the size of the highlighted icon, the dead zone in the middle, background opacity.
- A preview button shows the wheel for four seconds while you adjust it.

## Options
- Its own options window in the style of the other Forever addons, opened with `/buffwheel` (or `/bwheel`) and under Interface → AddOns.
- English and Deutsch.

## Notes
- Made for WoW: Forever (Interface 16001). Priests only; other classes load it and nothing happens.
- Spells are found by their English names, so the wheel needs an English game client for now.
- `/buffwheel status` lists what the wheel sees, `/buffwheel fassung` checks which game functions are there.
