"""The PathLab addon finds the way: Path to hands it the target (owned as MagicMap), its walking legs are the route
up to its first ride (partial past it), and MagicMap's own takes over when PathLab has none or the setting says so."""
import sim as S

MOCK = r"""
    calls = {}
    local goal, legs, listener
    PathlabAPI = { version = 3 }
    function PathlabAPI.SetWorldGoal(map, x, y, title, options)
        calls[#calls + 1] = { "set", map, x, y, title, options.owner }
        goal = { id = #calls, owner = options.owner, title = title, map = map, x = x, y = y, state = "planning" }
        return true, goal.id
    end
    function PathlabAPI.ClearGoal(id)
        calls[#calls + 1] = { "clear", id }
        goal, legs = nil, nil
        return true
    end
    function PathlabAPI.GetGoal() return goal end
    function PathlabAPI.GetRoute() return legs end
    function PathlabAPI.Subscribe(fn) listener = fn; return function() end end
    -- PathLab found a way: on foot through (north, west) mid, then a ride on.
    function Found(north, west, midN, midW)
        goal.state = "route"
        legs = {
            { map = 0, kind = "walk", points = { { x = north, y = west }, { x = midN, y = midW }, { x = goal.x, y = goal.y + 200 } } },
            { map = 0, kind = "ride", points = { { x = goal.x, y = goal.y + 200 }, { x = goal.x, y = goal.y } } },
        }
        listener("route", goal.id)
    end
"""


def test_pathlab_route():
    c = S.boot()
    c.slash("/mm toggle")
    c.run(6)
    c.L.execute(MOCK)
    g, ns = c.L.globals(), c.ns
    c.lua("ns.UI.Track.Start({ kind = 'place', key = 'lake', name = 'Lakeshire', "
          "pos = { inst = 0, col = 36.09, row = 49.28 } }, true)")
    c.run(1)
    assert not c.errors(), c.errors()
    first = g.calls[1]
    north, west = ns.Atlas.TileToWorld(36.09, 49.28)
    assert first[1] == "set" and first[2] == 0 and first[6] == "MagicMap" and first[5] == "Lakeshire"
    assert abs(first[3] - north) < 1 and abs(first[4] - west) < 1
    assert len(list(g.calls.values())) == 1  # (set once: not again each frame)

    # PathLab's way: through a point ours would never take, then a ride: the route is its walk, partial.
    you = ns.Model.you
    yn, yw = ns.Atlas.TileToWorld(you.col, you.row)
    mid = ((yn + north) / 2 + 300, (yw + west) / 2)
    g.Found(yn, yw, mid[0], mid[1])
    c.run(0.5)
    route = ns.Model.Route()
    mc, mr = ns.Atlas.WorldToTile(mid[0], mid[1])
    pts = list(route.values()) if route else []
    assert route and route.partial and route.pathlab
    assert any(abs(p.col - mc) < 1e-6 and abs(p.row - mr) < 1e-6 for p in pts), pts

    # MagicMap's own again: PathLab's goal cleared, ours found.
    ns.UI.Feel.Set("route.engine", "magicmap")
    c.run(3)
    assert [v[1] for v in g.calls.values()] == ["set", "clear"]
    route = ns.Model.Route()
    assert route and not route.pathlab
    assert not any(abs(p.col - mc) < 1e-6 and abs(p.row - mr) < 1e-6 for p in route.values())
    assert not c.errors(), c.errors()
