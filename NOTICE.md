# Notices

MagicMap is free software: you can redistribute it and/or modify it under the terms of the GNU General
Public License, version 3, as published by the Free Software Foundation (see [LICENSE](LICENSE)). It
comes with NO WARRANTY, to the extent permitted by law. The map art described under "AI-repainted map
art" below is not covered by this licence.

## Quest, NPC, object and item data

`Data/Npcs.lua`, `Data/Objects.lua`, `Data/Items.lua` and `Data/Quests.lua` are
derived by `tools/gen_questie.py` from **QuestieDB** (https://github.com/Questie/QuestieDB), whose data,
schema and corrections were imported from **Questie** (https://github.com/Questie/Questie). They are
used, modified (filtered, projected onto MagicMap's map coordinates and repacked) and redistributed
under the GPLv3 terms that QuestieDB's and Questie's `LICENSE.md` extend to forks and copies.

Credit for that data belongs to the Questie and QuestieDB authors and contributors: Aero, Logon (Logonz),
Muehe, TheCrux (BreakBB), Drejjmit, Dyaxler, Cheeq, TechnoHunter, Yttrium, Sommos, and everyone else who
contributed to Questie and QuestieDB. As their licence notes say, Questie's history predates its licence;
see their `LICENSE.md` files for the full terms.

MagicMap is not affiliated with or endorsed by the Questie project, and doesn't use the Questie name or
logo for itself: it names Questie only to credit this data and, at runtime, to place Questie's own pins
on its map when Questie is installed.

## Quest chains

`atlas/Chain.lua` (a quest's place in its chain, what it needs first and what it opens, and the tree of the quests
around it) is ported from **OneMoreQuest** by Vidlec (https://github.com/Vidlec/OneMoreQuest), its
`Quests/Chain.lua`. `Data/QuestChains.lua` is derived by `tools/gen_chains.py` from `Data/Quests.lua` (so from
QuestieDB and Questie, above), as OneMoreQuest's `Quests/AvailabilityIndex.lua` indexes it. OneMoreQuest is licensed
under the GPLv3; its code is used, modified (rewritten for MagicMap's Atlas and Model) and redistributed under those
terms. MagicMap is not affiliated with OneMoreQuest.

## FramesUI

`Libs/FramesUI/` (the quest log's widgets) is **FramesUI-1.0** by voshond (https://github.com/voshond/frames-ui-lib),
fetched at the commit `.framesui-version` names by `scripts/fetch-framesui.sh` and shipped in the release zip. It
bundles LibStub (public domain), Polymorph (MIT, `Libs/FramesUI/Libs/Polymorph/LICENSE`), the Roboto Condensed fonts
(SIL Open Font License 1.1, `Libs/FramesUI/Fonts/RobotoCondensed-OFL.txt`) and icons drawn from Material Symbols
(Apache License 2.0, `Libs/FramesUI/Art/MaterialSymbols-LICENSE.txt`), each under its own licence.

## Boat, zeppelin and tram routes, zone facts

`Data/Transports.lua` is derived by `tools/gen_transports.py` from **MapUtils** by D4KiR
(https://github.com/d4kir92/MapUtils): its transport routes and piers, recorded by its author in game.
`Data/Fishing.lua` and `Data/Legacy.lua` (each zone's fishing skill and Explore achievement) are derived from it by
`tools/gen_zone_facts.py`, on the same terms. MapUtils
is licensed under the GPLv3; the routes are used, modified (projected onto MagicMap's map coordinates and
repacked) and redistributed under those terms. MagicMap is not affiliated with MapUtils.

## Dungeon and raid maps

`Textures/Dungeon*.blp` and `Data/Instances.lua` come from **MapUtils** (above) by `tools/gen_instances.py`. The pins'
data is used under MapUtils' GPLv3. The pictures are **not covered by the GPLv3 licence** above: they're copied as
MapUtils ships them. Most are the game's own dungeon map art, whose rights remain Blizzard Entertainment's. The WoW
Forever dungeons' maps and some floors of the Temple of Atal'Hakkar are by Santiago Reyes, from his Atlas de Azeroth:
Forever (https://asguevara433.wixsite.com/srmaps, sreyesmaps.com), which MapUtils uses with his general permission for
addons; his watermarks and credits stay in the pictures, and the map names him under each of his floors. They're
included so the dungeons have a map, and aren't offered for any other use. If you hold rights to one of these
pictures and object, open an issue and it will be removed.

## Game data

The map's terrain tiles, indoor maps, icons and the rest of `Data/` are read from the World of Warcraft
client's own files and APIs at build time (`tools/gen_*.py`), and drawn at runtime from the game's own
textures, apart from the repainted map art below. World of Warcraft is a trademark of Blizzard
Entertainment, Inc.; MagicMap is not affiliated with Blizzard.

## AI-repainted map art

`Textures/Repaint*` and `Data/Repaint.lua` are not covered by the GPLv3 licence above. Parts of the
game's minimap are unfinished: flat blocks of colour. These pictures repaint those parts. They were made
by OpenAI's image models from the surrounding World of Warcraft minimap art, and may contain or derive
from Blizzard Entertainment's art, whose rights remain Blizzard's. They are included only so that the
map looks whole for people playing the game, and aren't offered for any other use. They are drawn only
while the "Repair broken map art" setting is on (the default), and only on the game build they were
made for.

If you are a rights holder and object to these pictures, open an issue and they will be removed.
