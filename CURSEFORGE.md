# Gearscout Forever

Gearscout Forever is an item finder for WoW: Forever. Type part of a name or the stats you want, and it lists every matching item in the game: armor and weapons, but also potions, bags, reagents, recipes, quest items and keys, including the new items Forever added.

Say you are a priest at level 42 and want a better helm with shadow damage. Open Gearscout Forever with /fif, pick Head, set a minimum for shadow damage and you get the list sorted by what suits your spec. Click an item and you see its stats, who drops it, how often, and whether a vendor or a quest gives it instead.

The Best gear tab does the work for you. Choose a class, spec and level, or just use your own character, and it picks the strongest items for every slot. It knows which armor types and weapons your class can wear at that level.

When you know what you want, Gearscout Forever shows you where to go. It opens the world map at the boss, the mob spawns or the instance entrance and can set a waypoint (TomTom works too). Track an item and it stays in a small list on screen with pins on the map until it drops. Item tooltips everywhere in the game also show where that item comes from.

The Recipes tab lists every profession recipe on Forever by profession and category. Pick one and you see the reagents and how many you already carry, the skill it needs, and where to learn it: the nearest trainer of your faction and the price, or the pattern with the vendor that sells it and the mobs that drop it, all with map pins. It reads the recipes you know from your profession window, so you can hide them or show only what you can learn right now. With ForeverForge Auction enabled, it also shows the price of each reagent and the total cost of one craft.

The Materials tab covers the reagents. Look up Peacebloom or Mithril Ore and it pins the herb or ore nodes on the map, lists the creatures to skin, the fishing zones, the vendors that sell it and the mobs that drop it most, plus every recipe that needs it.

The Disenchant tab finds cheap gear to disenchant. Pick a material such as Nexus Crystal and it lists the auctions that give it, sorted by what each crystal costs you that way, next to the chance and the average profit. It also shows what crafting the item would cost, and lists items you can craft that nobody is selling. It needs ForeverForge Auction for the prices and follows them while you play.

Forever changed a lot of loot, so Gearscout Forever keeps learning while you play. Drops you loot, vendors you visit and quest rewards you see are saved on your computer and fill in what the bundled data does not know yet.

The Gearscout Forever button on the minimap opens the window with a left click and the options with a right click. Drag it to move it, or hide it in the options. It also appears in Titan Panel, ChocolateBar and other broker displays.

## Commands

| Command | What it does |
|---|---|
| /fif or /gearscout | open or close the window |
| /fif text | search right away, for example /fif shadow>=20 slot:head |
| /fif recipes | open the Recipes tab, /fif recipes name searches all professions |
| /fif mats | open the Materials tab, /fif mats name searches it |
| /fif de | open the Disenchant tab |
| /fif where item | every known source of an item (name, link or id) |
| /fif track item | track an item on the map and in the tracker list |
| /fif untrack item | stop tracking it |
| /fif tracker | show the tracker list again |
| /fif minimap | show or hide the minimap button |
| /fif minimap reset | show the minimap button again at the top right of the minimap |
| /fif options | open the options |
| /fif tooltip | turn the sources in item tooltips on or off |
| /fif resetpos | move the window back to the middle of the screen |

## Where the data comes from

Item stats come from the Blizzard Game Data API and from the game client itself.

Boss loot for the Forever dungeons and raids and the instance entrances come from [Dungeon Crawler Forever](https://github.com/perweum/dungeon-crawler-forever) (GPL 3.0 or later), whose loot facts come from AtlasLoot Forever by sliccer.

Drop chances measured on WoW: Forever come from [Forever Drop Tables](https://github.com/valcheffnet/DropTables) by the Forever Drop Tables contributors (CC BY SA 4.0). Their counts include data from Blackthornes Farmer, EG Link by Efficient Games and Everloot players.

Recipes and their reagents come from the Blizzard Game Data API. Classic drops, vendors, quests, crafting, trainers and spawn points come from [CMaNGOS Classic DB](https://github.com/cmangos/classic-db) (GPL 3.0).

Thank you to everyone behind these projects.

## License

Gearscout Forever is free software under the GNU General Public License 3.0 or later. The drop chances adapted from Forever Drop Tables are also shared under CC BY SA 4.0. The details are in Data/LICENSE-data.txt inside the addon. Source code and bug reports: https://github.com/HuzarO/wow_forever_items_finder
