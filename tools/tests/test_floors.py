"""Dungeon and raid maps (Data/Instances.lua and Textures/Dungeon*.blp from MapUtils, tools/gen_instances.py):

  test_floor_atlas: each instance with floors is a map of its own (-instanceID; the map picker lists it in its
    tiles' place), its picture's rectangle its bounds; its pins on the floor's rectangle, each way to another floor to one it has.
  test_floors: on the big map, The Deadmines' map shows its first floor's picture on its rectangle at the camera's
    zoom, a floor row of its two floors; a button, or a way's pin, goes to the other (kept for next time); the floor's
    pins on the places layer, a boss's tooltip its name and level. A dungeon entrance's popup offers Open map.
  test_floors_inside: in The Deadmines (the client withholds where you are), the small map stays Blizzard's
    minimap (the curtain); the big map opens on its floors, with no Blizzard minimap over them.
"""
from atlas_lua import load_atlas
from test_addon import boot, errors


def ids(t):
    return list(t.values())


def test_floor_atlas():
    L, Atlas = load_atlas()
    maps = {m.inst: m for m in ids(Atlas.InstanceMaps())}
    m = maps[36]
    assert (m.id, m.name, m.raid) == (-36, "The Deadmines", False) and maps[409].raid  # (Molten Core: a raid)
    assert Atlas.FloorOf(-36) == 36 and Atlas.FloorOf(36) is None and Atlas.FloorOf(-1) is None
    assert [f.name for f in ids(m.floors)] == ["Floor 1", "Ironclad Cove"] and m.floors[1].file.endswith("Textures\\Dungeon291.blp")
    c0, r0, c1, r1 = Atlas.TileBounds(-36)
    assert (c0, r0, c1) == (30.5, 30.5, 33.5) and abs(r1 - (30.5 + 3 * 683 / 1024)) < 1e-9
    total = 0
    for f in ids(Atlas.InstanceMaps()):
        for n in range(1, len(f.floors) + 1):
            for p in ids(Atlas.InstancePins(f.inst, n)):
                total += 1
                c0, r0, c1, r1 = Atlas.FloorRect(f.floors[n])
                assert c0 - 1 <= p.col <= c1 + 1 and r0 - 1 <= p.row <= r1 + 1, (f.name, n, p.kind)
                if p.kind == "level":
                    assert f.floors[p.to] is not None and p.to != n, (f.name, n)
    assert total > 400
    bosses = [p.name for p in ids(Atlas.InstancePins(36, 2)) if p.kind == "boss"]
    assert any(b.startswith("Edwin VanCleef") for b in bosses)


def big(sim):
    sim.Slash("/mm toggle")
    sim.Run(1.5)
    sim.Press("M")
    sim.Run(1)


def test_floors():
    L, sim, ns = boot()
    S, UI, Atlas = sim.state, ns.UI, ns.Atlas
    big(sim)
    UI.Menus.ShowMap(-36)
    sim.Run(1)
    assert UI.Camera.inst == -36 and not UI.Camera.follow
    lay = UI.FloorLayer
    t = lay.front.pools.floor[1]
    assert S[t].texture.endswith("Textures\\Dungeon291.blp")
    assert abs(S[t].width - 3 * lay.front.zoom) < 1e-6
    row = UI.Floors.buttons
    assert S[UI.Floors.row].shown and [S[b.GetFontString(b)].text for b in ids(row)] == ["Floor 1", "Ironclad Cove"]
    assert not S[row[1]].enabled and S[row[2]].enabled is not False
    sim.Click(row[2])
    sim.Run(1)
    assert L.globals().MagicMap2DB.UI.floors[36] == 2 and not S[row[2]].enabled
    UI.Floors.Set(36, 1)
    sim.Run(1)

    def pins():
        p = UI.Places.front.pools.pin
        return [p[i].entry for i in range(1, p.n + 1) if p[i].entry.kind == "floors"]
    first = pins()
    assert first and {e.pin.kind for e in first} >= {"boss", "entrance", "level"}
    boss = next(e for e in first if e.pin.kind == "boss")
    lines = list(L.eval("function(f, e) return { f(e) } end")(UI.Floors.Lines, boss).values())
    assert lines[0] == boss.name and lines[1].endswith(f"level {boss.pin.level}")

    # The way down to Ironclad Cove: its popup goes there, and the next time too.
    way = next(e for e in first if e.pin.kind == "level")
    actions = ids(UI.Track.Actions(way))
    assert [a[1] for a in actions] == ["Go to Ironclad Cove"]
    actions[0][2]()
    sim.Run(1)
    assert S[lay.front.pools.floor[1]].texture.endswith("Textures\\Dungeon292.blp")
    assert L.globals().MagicMap2DB.UI.floors[36] == 2
    assert any(e.name.startswith("Edwin VanCleef") for e in pins())
    UI.Floors.Set(36, 1)
    sim.Run(1)
    assert S[lay.front.pools.floor[1]].texture.endswith("Textures\\Dungeon291.blp")

    # On Westfall, the Deadmines' entrance: Track, Path to, Open map.
    UI.Menus.ShowMap(0)
    sim.Run(1)
    e = next(e for e in ids(ns.Model.Known("places")[0]) if e.place == "dungeon" and "Deadmines" in e.name)
    actions = ids(UI.Track.Actions(e))
    assert [a[1] for a in actions] == ["Track", "Path to", "Open map"]
    actions[2][2]()
    sim.Run(1)
    assert UI.Camera.inst == -36 and UI.BigMap.big
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_floors_inside():
    L, sim, ns = boot()
    UI = ns.UI
    sim.Slash("/mm toggle")
    sim.Run(1.5)
    sim.player.inst, sim.restricted = 36, True  # (in The Deadmines: no position)
    sim.Run(2)
    assert UI.Window.Blank() and not UI.View().floors  # small: Blizzard's minimap, the curtain over ours
    sim.Press("M")
    sim.Run(1.5)
    assert UI.Camera.inst == -36 and UI.View().floors and not UI.Window.Blank()
    assert UI.FloorLayer.front.pools.floor[1] is not None
    sim.Press("M")
    sim.Run(1.5)
    assert UI.Window.Blank()
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))
