# Changelog

## 0.4.4

- New: when a cast is interrupted, the red cast bar shows who did it, in their class color. Turn it off in Advanced, cast bar.
- New: nameplate range slider in Advanced, General. It changes the game's own setting, out of combat. 41 is the most the game shows.

## 0.4.3

- Fixed: in the Zone tab, the sample nameplate now shows the color you pick for the mob, not an aggro warning.

## 0.4.2

First public version.

- New target corners and aggro glow, drawn for Paper Plates.
- Zone tab: tents, mounts and pets no longer show up among the mobs outdoors.
- Changing a setting near many enemies is much smoother.
- New image file: restart the game once, a reload is not enough.

## 0.4.1

- Fixed: enemy nameplates could overlap even with stacking turned on in the game.
- Nameplates stay closer together: room for debuffs is kept only when there are debuffs.

## 0.4.0

- Square, Vertical, Block, Clean and Forge are redrawn with the look of Classic: same colors, see-through background, corners on the target, wide debuffs with time left, attached cast bar with time left. No mob group icon by default (still an option).
- Each style keeps its own shape. Square: a tile that empties from top to bottom. Vertical: cast and health as two columns. Block: one big bar with everything written inside. Clean: a very thin line with the text above, to see more of the fight. Forge: a metal frame with a box for the level.
- New choice in the Style tab: health as a number, a percent, or both. It works for all styles and stays when you change style. The number is written in full when it fits (345678), short when it does not (1.2M).
- Forge: the broken frame is fixed. It is now drawn by the addon instead of cutting a game image.
- The mob's name is hidden while a cast bar takes its place: it could be seen behind the spell name.
- Time left on debuffs follows the size of the icon in every style and in the small previews.
- New logo, and a minimap button: left click opens the window, right click opens the Zone tab, drag to move it. Hide it in Advanced or with /pp minimap. Works with MiniDock.
- From 0.3: untouched profiles of the five styles get the new look. If you changed something, your changes stay and the old profile is kept as "Before 0.4". Classic profiles keep their health text. Mob colors do not change if you chose them.

## 0.3.0

- New default style: Classic. Simple bars, name below. Bars grow when the mob is in combat, the target gets a blue glow and corners, other mobs in combat darken.
- Classic also shows: elite and rare icons, time left on casts and debuffs, how a cast ended, crowd control on the right, buffs you can dispel, quest mob colors, mouseover light, focus stripes, out of range opacity, execute mark.
- In Classic, only bosses and elites with mana start with their own dungeon color. All colors can still be changed in the Zone tab.
- New Effects page in the Advanced tab. In the Aggro tab, the aggro can color the bar, the edge, or both.
- Square, Vertical, Block, Clean and Forge are still there.
- From 0.2: your active profile moves to Classic. Your old one is kept as the "Before 0.3" profile. Your aggro choices and mob colors stay.
- New image files: restart the game once, a reload is not enough.

## 0.2.1

- Nameplates no longer count only the health box when the game stacks them: debuffs, cast, quest and raid icons get their own room.
- Square and Vertical are more compact: names, spell names and extra debuffs show on the target only. One checkbox in the Style tab brings the names back.
- Raid and quest icons moved to the side. The Vertical style is a little shorter.
- The Style tab tells you if enemy nameplate stacking is off in the game, with a button to turn it on.

## 0.2.0

Second test version: new look, new window.

- Five styles, chosen by picture: Square (default), Vertical, Block, Clean, Forge. They replace Modern and Classic.
- Dungeon colors by group (bosses, elites with mana, elites without mana, small mobs) instead of level.
- Zone tab: the mobs of the place you are in, ready to color. Uses Questie if it is installed.
- `/pp edit`: click and drag the parts of a real nameplate.
- Simpler window: Style, Zone, Aggro, Advanced.
- The clickable area and the stacking follow the shape of the style.
- From 0.1.0: the look starts fresh, your aggro choices and outdoor colors stay, dungeon colors by level are dropped.

## 0.1.0

First test version.

- Enemy nameplates: health, name, level, cast bar, mana, your debuffs, quest mobs, combo points, raid markers.
- Aggro from Not My Aggro 0.2.0: DPS / healer and tank modes, threshold, "not on tank", runner-up.
- Mob colors: by level, rank and mana in dungeons, by exact mob outdoors.
- Classic and Modern styles, visual editor, profiles, import and export as text.
- `/pp diag`: records which game reads are hidden from addons, without any name.
