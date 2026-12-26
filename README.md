<p align="center">
  <img src="logo-512.png" alt="Paper Plates logo" width="128" height="128">
</p>

<h1 align="center">Paper Plates</h1>

<p align="center"><b>Light enemy nameplates with your aggro built in, for WoW Forever</b></p>

<p align="center">Built for <b>WoW Forever</b> (1.60.1). English and French · v0.4.4</p>

---

**Paper Plates** replaces the nameplates of your enemies. Allies keep the game's own nameplates.

## Pick a style

| Style | Idea |
|---|---|
| **Classic** (default) | Simple bars, name below. Bigger in combat, a blue glow on your target, the other mobs darker. The bar is your aggro. |
| **Square** | A tile that empties from top to bottom, with a small cast bar under it. |
| **Vertical** | Two standing columns: the cast rises next to the health. |
| **Block** | One big bar: name, level and health are written inside. |
| **Clean** | A very thin line with the text above. It hides the least of the fight. |
| **Forge** | A metal frame with a box for the level. |

All six share the same look: colors, target corners, wide debuffs with time left, attached cast bar. In the Style tab, show the health as a number, a percent, or both.

Every style can show the name, level, health, casts (with a shield when you can't interrupt, and the name of whoever interrupted), enemy mana, your debuffs, quest mobs, combo points, raid markers and elite icons. Your target is always bigger.

## Aggro, from Not My Aggro

- DPS / healer mode and tank mode, chosen by you for each character: `/pp dps`, `/pp tank`.
- Warning threshold, "not on tank" for DPS, runner-up for tanks.
- If Not My Aggro is installed and on, it keeps showing the aggro and Paper Plates turns its own off. `/nma off` hands it over.

## Mob colors

`/pp zone` lists the mobs of the place you are in.

- **In dungeons**, mobs are sorted into four groups: bosses, elites with mana, elites without mana, small mobs. Each group has a color, shared by all dungeons or set for one dungeon.
- **Outdoors**, each mob can have its own color.
- `/pp mob` (or a key you set in the game's key bindings) colors the hovered or targeted mob. In a dungeon, that color lasts as long as its nameplate stays on screen.

Names come from Questie if you have it, from the mobs you met outdoors, and from a short list of dungeon mobs. When the group of a mob is not known, the list says so.

The game hides from addons who a dungeon mob is, and shows many bosses as plain elites before the pull. The boss color may only appear once the fight starts.

## Edit a nameplate directly

`/pp edit`, out of combat: click a part of a real nameplate, its main settings open next to it, drag it to move it. No enemy around? A sample is shown. The mode closes by itself when combat starts.

Everything else is in the **Advanced** tab: all elements, effects, profiles, export and import as text.

## Commands

| Command | What it does |
|---|---|
| `/pp` | open the window |
| `/pp edit` | edit a nameplate directly |
| `/pp zone` | colors of the mobs here |
| `/pp mob` | color the hovered or targeted mob |
| `/pp tank`, `/pp dps` | aggro mode of this character |
| `/pp on`, `/pp off` | turn on or off |
| `/pp status` | what the addon is doing right now |
| `/pp diag` | record which game reads are hidden, without any name |

`/paperplates` works too.

## Good to know

- The minimap button opens the window; right click opens the Zone tab. Hide it in Advanced or with `/pp minimap`.
- With Plater, Platynator or another nameplate addon, Paper Plates says so once and stays asleep.
- The clickable area and the stacking follow the style, nameplate by nameplate. No game setting is changed behind your back: if enemy nameplate stacking is off, the Style tab says so and offers a button.
- Square and Vertical show names on the target only, so that many nameplates fit. The checkbox is in the Style tab.
- Nothing is sent over the network.

## License

MIT
