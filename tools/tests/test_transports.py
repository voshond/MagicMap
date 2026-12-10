"""Boats, zeppelins and trams (Data/Transports.lua from MapUtils, tools/gen_transports.py):

  test_transport_atlas: the piers sit on their harbours and link the routes that sail where they say; a route's
    vessel is at its stop when its cycle says so, the cycle wraps at its loop's length; a ride's samples
    match their route and time, a run on land none.
  test_transports: on the simulated client, the piers are place pins with their tooltip (where it goes,
    "timetable unknown" till ridden); riding the Maiden's Fancy out of Ratchet learns its timetable (saved),
    and its vessel shows, moves with the clock, and its pier says when it comes; galloping on land learns none.
"""
from atlas_lua import load_atlas
from test_addon import boot, errors

TILE_YARDS = 1600 / 3


def ids(t):
    return list(t.values())


def yards(a, b):
    return ((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2) ** 0.5 * TILE_YARDS


def pier_lines(L, ns, e):
    return list(L.eval("function(f, e) return { f(e) } end")(ns.UI.PierLines, e).values())


def test_transport_atlas():
    L, Atlas = load_atlas()
    # A harbour's piers of a kind are one pin: its ways, each pier's routes linked.
    piers = {(p.name, p.kind): p for inst in (0, 1) for p in ids(Atlas.Piers(inst))}
    assert len(piers) == sum(len(ids(Atlas.Piers(i))) for i in (0, 1))
    menethil = piers[("Menethil Harbor", "ship")]
    fp = next(f for f in ids(Atlas.FlightPoints(0)) if f.name.startswith("Menethil"))
    assert yards((menethil.col, menethil.row), (fp.col, fp.row)) < 400
    assert [list(w.values()) for w in ids(menethil.ways)] == [["Southshore", "Auberdine"], ["Theramore Isle"]]
    assert [(l.route, l.stop) for l in ids(menethil.links)] == [(5, 1), (6, 1)]  # The Bravery, The Lady Mehley
    assert len(ids(piers[("Auberdine", "ship")].ways)) == 3
    ogz = piers[("Orgrimmar", "zeppelin")]
    assert ogz.faction == "H" and sorted((l.route, l.stop) for l in ids(ogz.links)) == [(1, 1), (2, 1)]
    assert piers[("Dwarven District", "tram")].kind == "tram"

    r = Atlas.Transport(4)  # The Maiden's Fancy: Ratchet - Booty Bay
    assert r.vessel == "The Maiden's Fancy" and r.n > 100 and r.t[r.n] == r.rtt
    ratchet = piers[("Ratchet", "ship")]
    stop = r.t[r.at[1]] - 1  # (a second before it leaves Ratchet)
    inst, col, row, _, loading = Atlas.TransportAt(r, stop)
    assert inst == 1 and not loading and yards((col, row), (ratchet.col, ratchet.row)) < 120
    assert Atlas.TransportAt(r, stop + r.rtt)[1] == col  # (the loop wraps)
    docked, wait, stay = Atlas.TransportStop(r, 1, stop)
    assert docked and abs(wait - 1) < 1e-6 and stay > 10
    docked, wait, _ = Atlas.TransportStop(r, 1, stop + 2)
    assert not docked and 0 < wait < r.rtt

    # A ride: where the vessel was each second for 8 s, a few yards off (you on its deck); the route and the time.
    def ride(route, cycle, off=0.01):
        samples = []
        for k in range(8):
            i, c, rw = Atlas.TransportAt(Atlas.Transport(route), cycle + k)[:3]
            samples.append({"t": 1000 + k, "inst": i, "col": c + off, "row": rw})
        return L.table_from([L.table_from(s) for s in samples])
    mid = r.t[r.at[1]] + 60  # (a minute out of Ratchet)
    got, cycle = Atlas.TransportMatch(ride(4, mid))
    assert got == 4 and abs(cycle - (mid + 7)) < 1
    land = L.table_from([L.table_from({"t": k, "inst": 0, "col": 32 + k * 0.03, "row": 49}) for k in range(8)])
    assert Atlas.TransportMatch(land) is None  # (Elwynn: no route there)


def test_transports():
    L, sim, ns = boot()
    G, S, UI, Atlas = L.globals(), sim.state, ns.UI, ns.Atlas
    UI.Feel.Set("pins.pier.show", True)  # (off until turned on)
    UI.Feel.Set("pins.vessel.show", True)
    sim.Slash("/mm toggle")
    sim.Run(1.5)
    sim.Press("M")
    sim.Run(1)
    r = Atlas.Transport(4)
    ratchet = next(p for p in ids(Atlas.Piers(1)) if p.name == "Ratchet")

    # Galloping across Elwynn (14 yd/s): no ride.
    sim.player.speed = 14
    sim.Run(12)
    sim.player.speed = 0
    assert ns.Model.Timetable(4) is None and not G.MagicMap2DB.Model.transports[4]

    # At Ratchet: its pier, where it goes, the timetable not known yet.
    sim.player.inst, sim.player.col, sim.player.row = 1, ratchet.col + 0.05, ratchet.row
    sim.Run(2)
    ns.UI.Menus.ShowMap(1)
    sim.Run(1)
    e = next(e for e in ids(ns.Model.Known("places")[0]) if e.key == f"pier:{ratchet.id}")
    assert pier_lines(L, ns, e) == ["Ratchet", "Ship to Booty Bay", "The Maiden's Fancy: timetable unknown, ride it once"]

    # Riding the Maiden's Fancy out of Ratchet: aboard while it's docked, then carried along its route, standing still.
    start = r.t[r.at[1]] - 3
    L.execute("""local Sim, Atlas, r, start = ...
        local t0 = Sim.time
        Sim.onStep = function()
            local i, col, row = Atlas.TransportAt(r, start + Sim.time - t0)
            Sim.player.inst, Sim.player.col, Sim.player.row = i, col, row
        end""", sim, Atlas, r, start)
    t0 = sim.time
    sim.Run(25)
    cycle = ns.Model.Timetable(4)
    assert cycle is not None and abs(cycle - (start + sim.time - t0) % r.rtt) < 1.5
    saved = G.MagicMap2DB.Model.transports[4]
    assert saved.phase and saved.build == ns.Model.build

    # Its vessel on the map where the route says, moving with the clock.
    sim.Run(1)
    vessels = ids(ns.Model.Known("vessels")[0])
    assert [v.route for v in vessels] == [4] and vessels[0].name == "The Maiden's Fancy"
    # (drawn as the party's dots, ui/Vessels.lua: placed again as the list moves, steady every frame between)
    mark = UI.Vessels.marks[1]
    a, steady = (mark.x, mark.y), True
    for _ in range(90):
        sim.Step()
        steady = steady and S[mark].shown and mark.entry.key == "vessel:4"
    assert steady and (mark.x, mark.y) != a and S[mark].atlas == "ShipMissionIcon-Training-Map"
    # Its tooltip under the cursor, out at sea (by Ratchet's pier and flight master, a pin there goes first): the vessel.
    sim.Run(40)
    mark = UI.Vessels.marks[1]
    sim.cursorX, sim.cursorY = (lambda v, x, y: ((v.GetLeft(v) + x) * v.GetEffectiveScale(v),
                                                 (v.GetTop(v) - y) * v.GetEffectiveScale(v)))(UI.Window.view, mark.x, mark.y)
    sim.FireScript(UI.Window.view, "OnEnter")
    sim.Step()
    tip = G.GameTooltip
    assert S[tip].shown and S[tip.GetLeftLine(tip, 1)].text == "The Maiden's Fancy"

    # Ratchet's pier now says when the ship comes back.
    text = pier_lines(L, ns, e)
    assert text[:2] == ["Ratchet", "Ship to Booty Bay"]
    assert text[2].startswith(("The Maiden's Fancy: arrives in ", "The Maiden's Fancy: here, leaves in "))
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))
