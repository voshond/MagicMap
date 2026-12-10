#!/usr/bin/env python3
"""Generate Data/Transports.lua: the boats, zeppelins and trams, their piers and their routes, from
MapUtils (github.com/d4kir92/MapUtils, GPLv3: NOTICE.md), as WoW Forever loads it.

  python3 tools/gen_transports.py .beluga/scratch/maputils

MapUtils' Lua is read as data only: each file runs in an empty environment (no os, io, require, no
globals but string, math and table), its piers cut out of pins.lua. Nothing of it is loaded in the addon.

- Routes (data/classic/transports.lua, then data/forever/transports.lua over it): each point a delta
  (dx, dy, seconds, heading change in degrees, tags). A route's coords -1: Azeroth-map fractions, put in
  world yards by MapUtils' two continent rects; else world yards in that instance (`raw` for points
  tagged rawp). Written in tile space (Atlas.WorldToTile), the time at each point from the cycle's start.
- Piers (pins.lua's piers, by uiMap and its fractions): put in tile space by our own uiMaps (Atlas.MapToTile),
  each linked to the route platforms within LINK yards of it (a tram's: by its platform number, its
  route runs in the tram's own instance).
"""
from __future__ import annotations

import argparse
import math
import os
import re
import sys

from lupa import lua51

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from atlas_lua import load_atlas  # noqa: E402
from mmtools.log import log  # noqa: E402
from mmtools.luaout import data_head, lua_str  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TILE_YARDS = 1600 / 3
RECTS = {0: (44688.53, 29795.11, 32601.04, 9894.93), 1: (44878.66, 29916.10, 8723.96, 14824.53)}  # MapUtils' transports.lua
LINK = 200  # yards: a pier and a route's platform this close are one stop
JUMP, ZONING = 1, 2  # a point's flags: the vessel hidden on the way to it; a loading screen on it


def sandbox():
    """A Lua with no way out: no python bridge, its chunks run in an empty environment."""
    L = lua51.LuaRuntime(register_eval=False, register_builtins=False, unpack_returned_tuples=True)
    L.execute("python = nil")
    run = L.eval("""function(src, name, mu)
        local f, err = loadstring(src, name)
        if not f then error(err) end
        local env = { string = string, math = math, table = table, tonumber = tonumber, pairs = pairs, ipairs = ipairs,
            tinsert = table.insert }
        setfenv(f, env)
        return f("MapUtils", mu)
    end""")
    mu = L.eval("""function() return { GetFlavor = function() return "forever" end, IsForever = function() return true end,
        AddName = function() end } end""")()
    return L, run, mu


def read(path: str) -> str:
    with open(path, encoding="utf-8") as f:
        return f.read()


def load_routes(src: str):
    L, run, mu = sandbox()
    for rel in ("data/classic/transports.lua", "data/forever/transports.lua"):
        run(read(os.path.join(src, rel)), "@" + rel, mu)
    return mu.TRANSPORTROUTES


def load_piers(src: str):
    """pins.lua's piers table: from `local piers = {}` to the loop that filters it."""
    text = read(os.path.join(src, "pins.lua"))
    start = text.index("local piers = {}")
    end = text.index("for mapID, list in pairs(piers)", start)
    L, run, mu = sandbox()
    return run(text[start:end] + "\nreturn piers", "@pins.lua", mu)


def lua_list(t) -> list:
    return [t[i] for i in range(1, len(t) + 1)] if t else []


def decode(route, Atlas) -> dict:
    coords, raw = route.coords, route.raw
    x = y = t = heading = 0.0
    pts, plats = [], {}
    for i, packed in enumerate(lua_list(route.points), 1):
        f = packed.split(":")
        x, y, t = x + float(f[0] or 0), y + float(f[1] or 0), t + float(f[2] or 0)
        heading += float(f[4] or 0) if len(f) > 4 else 0
        flags = 0
        for tag in f[5:]:
            if tag.startswith("plat"):
                plats[int(tag[4:])] = i
            elif tag.startswith("zone"):
                flags |= ZONING
            elif tag.startswith("jump"):
                flags |= JUMP
        rawp = "rawp" in f[5:]
        if rawp:
            inst, west, north = raw, x, y
        elif coords >= 0:
            inst, west, north = coords, x, y
        else:
            inst = 1 if x < 0.5 else 0
            r = RECTS[inst]
            west, north = r[2] - r[0] * x, r[3] - r[1] * y
        col, row = Atlas.WorldToTile(north, west)
        pts.append((int(inst), col, row, t, heading % 360, flags))
    if pts:  # (the last point's time is the cycle's end: MapUtils' offset[count] = rtt)
        p = pts[-1]
        pts[-1] = (p[0], p[1], p[2], float(route.rtt), p[4], p[5])
    return {"pts": pts, "plats": plats}


def yards(a, b) -> float:
    return math.hypot(a[1] - b[1], a[2] - b[2]) * TILE_YARDS if a[0] == b[0] else math.inf


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("maputils", help="a MapUtils checkout")
    p.add_argument("-o", "--out", default=os.path.join(ROOT, "Data", "Transports.lua"))
    a = p.parse_args()
    _, Atlas = load_atlas()

    routes = {}
    raw = load_routes(a.maputils)
    for rid in sorted(raw.keys()):
        r = raw[rid]
        d = decode(r, Atlas)
        names = lua_list(r.platforms)
        stops = [d["plats"].get(n) for n in range(1, len(names) + 1)]
        routes[int(rid)] = {"vessel": r.vessel, "kind": r.kind, "faction": r.faction, "rtt": float(r.rtt),
                            "names": names, "stops": stops, "pts": d["pts"]}

    piers, unplaced = [], 0
    raw = load_piers(a.maputils)
    for ui_map in sorted(raw.keys()):
        for pier in lua_list(raw[ui_map]):
            if pier.minBuildNr is not None:
                continue
            xy = (pier.forever[1], pier.forever[2]) if pier.forever else (pier.x, pier.y)
            at = Atlas.MapToTile(int(ui_map), xy[0], xy[1])
            if not at or at[0] is None:
                unplaced += 1
                continue
            name = pier.name
            if pier.nameMapID:
                m = Atlas.UiMap(int(pier.nameMapID))
                name = m.name if m else name
            dests = []
            for d in lua_list(pier.routes):
                dest = d.dest
                if not dest and d.mapID:
                    m = Atlas.UiMap(int(d.mapID))
                    dest = m and m.name
                if dest:
                    dests.append(dest)
            kind = pier.transport or "ship"
            near = []  # (yards, route, platform): the stops of this kind by it
            for rid, r in routes.items():
                if r["kind"] != kind:
                    continue
                for n, i in enumerate(r["stops"], 1):
                    if i is None:
                        continue
                    if kind == "tram":
                        if pier.platform == n:
                            near.append((0, rid, n))
                    elif yards(at, r["pts"][i - 1]) <= LINK:
                        near.append((yards(at, r["pts"][i - 1]), rid, n))
            # A harbour has several piers: each takes the routes that sail where it says (another stop's name
            # starts with one of its destinations), else the nearest.
            def goes(rid, n):
                return any(o != n and name.lower().startswith(d.lower()[:8]) for d in dests
                           for o, name in enumerate(routes[rid]["names"], 1))
            links = [(rid, n) for _, rid, n in near if goes(rid, n)] or [(rid, n) for _, rid, n in sorted(near)[:1]]
            piers.append({"name": name, "kind": kind, "faction": {"Alliance": "A", "Horde": "H"}.get(pier.faction),
                          "at": at, "dests": dests, "links": links})

    def num(v: float, nd: int = 4) -> str:
        s = f"{v:.{nd}f}".rstrip("0").rstrip(".")
        return s if s not in ("", "-0") else "0"

    out = ["-- GENERATED by tools/gen_transports.py from MapUtils (github.com/d4kir92/MapUtils, GPLv3: NOTICE.md). Do not edit.",
           "-- piers = { { name, kind, faction, inst, col, row, { destination, ... }, { routeID, platform, ... } }, ... }",
           "-- routes[id] = { vessel, kind, faction, rtt, { platform name, ... }, { platform's point, ... }, points }",
           "--   points: inst, col, row, seconds from the cycle's start, heading (degrees), flags (1: hidden on the way",
           "--   to it, 2: a loading screen) for each, one after the other",
           data_head("Transports").rstrip("\n"),
           "D.Transports = {", "  piers = {"]
    for pr in piers:
        links = ", ".join(f"{rid}, {n}" for rid, n in pr["links"])
        out.append(f"    {{ {lua_str(pr['name'])}, {lua_str(pr['kind'])}, {lua_str(pr['faction']) if pr['faction'] else 'nil'}, "
                   f"{pr['at'][0]}, {num(pr['at'][1], 3)}, {num(pr['at'][2], 3)}, "
                   f"{{ {', '.join(lua_str(d) for d in pr['dests'])} }}, {{ {links} }} }},")
    out += ["  },", "  routes = {"]
    for rid, r in sorted(routes.items()):
        stops = ", ".join(str(i) if i else "nil" for i in r["stops"])
        out.append(f"    [{rid}] = {{ {lua_str(r['vessel'])}, {lua_str(r['kind'])}, {lua_str(r['faction'])}, {num(r['rtt'], 3)}, "
                   f"{{ {', '.join(lua_str(n) for n in r['names'])} }}, {{ {stops} }}, {{")
        for pt in r["pts"]:
            out.append(f"      {pt[0]}, {num(pt[1])}, {num(pt[2])}, {num(pt[3], 2)}, {num(pt[4], 1)}, {pt[5]},")
        out.append("    } },")
    out += ["  },", "}", ""]
    with open(a.out, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    linked = sum(1 for pr in piers if pr["links"])
    log(f"{a.out}: {len(piers)} piers ({linked} on a route, {unplaced} off our maps), {len(routes)} routes, "
        f"{sum(len(r['pts']) for r in routes.values())} points")


if __name__ == "__main__":
    main()
