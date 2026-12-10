# 0013 Dungeon floors as maps of their own

Status: **accepted** (2026-12-10, a proof of concept the user asked for).

## Context

In an instance the client gives addons no position, so the map had nothing to show there: Blizzard's own minimap
stood in for it, on the big map too. MapUtils ships a picture for each floor of 35 dungeons and raids, with pins for
bosses, entrances, the ways between floors, quests and items. ADR 0008 removed an earlier renderer that cut the
world map's art into tile-space pieces; the pictures here aren't tile-space art at all.

## Decision

**A dungeon's floors are a map of their own, -instanceID** (atlas/Instances.lua, ui/Floors.lua). Its picture lies on a
fixed rectangle of tile space (3 tiles wide, centred on 32, 32), and its pins on that rectangle, so the camera, zoom,
pan, pins and tooltips need nothing new. The id is the instance's, negated: the instance's own id stays its tiles'
and every other datum's (quest objectives, NPC spawns, labels, interiors), none of which belongs on the picture.

- Inside an instance with floors, the big map opens on them; the small map stays Blizzard's minimap.
- The floor is picked by hand (a row of buttons, or a way's pin), kept per instance. No arrow: there's no position.
- The pictures are copied as MapUtils ships them (Textures/Dungeon*.blp, about 120 MB) and aren't under the GPLv3
  (NOTICE.md).

## Why

- The negative id keeps every existing layer correct by construction: none has data for it.
- A fixed rectangle needs no transform data, which MapUtils has for only some floors.

## Not chosen

- The instance's own id for the pictures: every datum in the instance's tile space (quest objectives, spawns, labels,
  interiors) would draw over them where it doesn't belong.
- A pin layer of their own: the boats' own layer, tried first, pushed the zone names' layout back a frame on the big
  flick (test_zoom_look: one more layout every zoom step). The floors' pins, like the boats', are on the places layer.

## Consequences

- The map picker and `/mm map` list an instance by its floors, not its tiles, where it has floors.
- The release zip grows by the pictures' size.
