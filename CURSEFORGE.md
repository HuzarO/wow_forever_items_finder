# Forever Items Finder

Find any armor or weapon in **WoW: Forever**, see the best gear for your class, spec and level,
and learn exactly where to get it.

## Features

- **Search** by name and stats, with filters for slot, armor and weapon type, quality, required level,
  item level, class, spec and up to six stat conditions. Sort by any stat or by a spec score.
- **Best gear**: pick a class, spec and level (or your own character) and get the best items for every slot.
- **Where to get it**: boss loot of every Forever dungeon and raid, drop chances measured on Forever,
  vendors, quests and crafting, shown in item tooltips and in a sources window (Alt-click any item link).
- **Map pins and tracking**: open the world map at a mob's spawn points or an instance entrance,
  set a waypoint (TomTom supported) and track items like quests.
- **Learns as you play**: drops, vendors and quests you see on Forever are saved locally and fill the gaps.
- **Minimap button**: left click opens the window, right click opens the options, drag to move it.
  Also shows up in LibDataBroker displays (Titan Panel, ChocolateBar and others).

## Commands

| Command | What it does |
|---|---|
| `/fif` | open or close the window |
| `/fif <text>` | search right away, e.g. `/fif shadow>=20 slot:head` |
| `/fif where <item>` | sources window for an item name, link or id |
| `/fif track <item>` / `/fif untrack <item>` | track an item on the map and in the tracker list |
| `/fif tracker` | show the tracker list again |
| `/fif minimap` | show or hide the minimap button |
| `/fif options` | open the options |
| `/fif tooltip` | turn the sources lines in tooltips on or off |
| `/fif resetpos` | move the window back to the middle of the screen |

## Data and credits

Item stats come from the Blizzard Game Data API and the game client. Item sources come from:

- [CMaNGOS Classic-DB](https://github.com/cmangos/classic-db) (GPL-3.0): vanilla drops, vendors, quests, crafting and spawn points.
- [Dungeon Crawler Forever](https://github.com/perweum/dungeon-crawler-forever) (GPL-3.0-or-later): boss loot of the Forever
  dungeons and raids and instance entrances. Its loot facts come from AtlasLoot Forever by sliccer.
- [Forever Drop Tables](https://github.com/valcheffnet/DropTables) by the Forever Drop Tables contributors (CC BY-SA 4.0):
  drop chances measured on WoW: Forever, which include counts from Blackthornes Farmer, EG Link (Efficient Games)
  and Everloot players.

## License

The addon is free software under the GNU General Public License v3.0 or later. The drop chances adapted from
Forever Drop Tables are also shared under CC BY-SA 4.0. Full details are in `Data/LICENSE-data.txt` inside the addon.
Source code and bug reports: https://github.com/HuzarO/wow_forever_items_finder
