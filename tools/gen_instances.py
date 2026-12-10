#!/usr/bin/env python3
"""Generate Data/Instances.lua and Textures/Dungeon*.blp: the dungeon and raid maps, a picture a floor, and their
pins (bosses, entrances, the ways between floors, quests and items), from MapUtils (github.com/d4kir92/MapUtils:
NOTICE.md), as WoW Forever loads it.

  python3 tools/gen_instances.py ../MapUtils

MapUtils' Lua is read as data only: each file runs in an empty environment (no os, io, require, no globals but
string, math and table). The pictures are copied as they are (1024 x 1024 BLP, the top `h` px of it the map);
they aren't under the GPLv3 (NOTICE.md).
- Floors: data/classic/instances.lua, then data/forever/instances.lua (`art[instanceID] = { name, { { key,
  floor name?, credit? }, ... } }`; Forever's own under made-up ids, the real one an alias of it).
- Pins: shared/InstancePins/instance_map_pins.lua by a floor's key as a number (220003: "220_3"), with
  instance_pin_info.lua's bosses, quests and raids, as instancepinrows.lua builds them: a row on its parking grid
  (placed by nobody yet) or of a kind it drops (AzerothCompendium's markers) left out.
"""
from __future__ import annotations

import argparse
import os
import shutil
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_transports import read, sandbox  # noqa: E402
from mmtools.log import log  # noqa: E402
from mmtools.luaout import data_head, lua_str  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SIZE = 1024  # px: a picture's side
HEIGHT = 683  # px of it the map shows, but where MapUtils' heights say
MADE_UP = 900000  # MapUtils' own ids for Forever's dungeons: never an instance's


def parked(x: float, y: float) -> bool:
    column, row = (x - 0.05) / 0.075, (y - 0.08) / 0.11
    return -0.01 < column < 7.01 and row > -0.01 and abs(column - round(column)) < 0.01 and abs(row - round(row)) < 0.01


def num(v: float) -> str:
    s = f"{v:.3f}".rstrip("0").rstrip(".")
    return s or "0"


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("maputils", help="a MapUtils checkout")
    p.add_argument("-o", "--out", default=os.path.join(ROOT, "Data", "Instances.lua"))
    p.add_argument("--textures", default=os.path.join(ROOT, "Textures"))
    a = p.parse_args()

    L, run, mu = sandbox()
    for rel in ("data/classic/instances.lua", "data/forever/instances.lua",
                "shared/InstancePins/instance_map_pins.lua", "shared/InstancePins/instance_pin_info.lua"):
        run(read(os.path.join(a.maputils, rel)), "@" + rel, mu)
    art, info, raw = mu.INSTANCEDATA.art, mu.INSTANCEPININFO, mu.INSTANCEMAPPINS
    keys, heights, raids = info["keys"], info["heights"], info["raids"]
    bosses, quests = info["bosses"], info["quests"]  # (bossSides' one-faction bosses: both kept)

    maps, where = {}, {}  # instance -> { name, raid, floors }; a floor's key -> (instance, floor)
    for inst in sorted(k for k in art.keys() if k < MADE_UP):
        name, floors = art[inst][1], art[inst][2]
        out = []
        for i in range(1, len(floors) + 1):
            f = floors[i]
            key = str(f[1])
            src = os.path.join(a.maputils, "media", key + ".blp")
            if not os.path.exists(src):
                continue
            out.append({"key": key, "name": f[2], "credit": f[3], "h": int(heights[key] or HEIGHT)})
            where[key] = (int(inst), len(out))
        if out:
            maps[int(inst)] = {"name": name, "floors": out}

    def key_of(n):
        k = keys[n]
        return str(n) if k is True else k

    pins, dropped = {}, 0
    for n in raw.keys():
        key = key_of(n)
        if key not in where:
            continue
        inst, floor = where[key]
        rows = pins.setdefault(inst, {}).setdefault(floor, [])
        if raids[n]:
            maps[inst]["raid"] = True
        for i in range(1, len(raw[n]) + 1):
            e = raw[n][i]
            kind, x, y, arg = e[1], e[2], e[3], e[4]
            if parked(x, y):
                dropped += 1
                continue
            at = f"{num(x)}, {num(y)}"
            if kind == "boss" and bosses[arg]:
                b = bosses[arg]
                rows.append(f'{{ "boss", {at}, {arg}, {lua_str(b[1])}, {b[2] or "nil"}, {b[4] or 0} }}')
            elif kind == "entrance":
                rows.append(f'{{ "entrance", {at} }}')
            elif kind == "level" and arg and key_of(arg) in where and where[key_of(arg)][0] == inst:
                rows.append(f'{{ "level", {at}, {where[key_of(arg)][1]}, {"true" if e[5] else "false"} }}')
            elif kind in ("queststart", "questend") and arg:
                q = quests[arg]
                rows.append(f'{{ "{kind}", {at}, {arg}, {lua_str(q[1]) if q else "nil"} }}')
            elif kind == "item" and arg:
                rows.append(f'{{ "item", {at}, {arg}, {lua_str(e.hint) if e.hint else "nil"} }}')
            else:
                dropped += 1

    copied = 0
    for inst, m in maps.items():
        for f in m["floors"]:
            dst = os.path.join(a.textures, "Dungeon" + f["key"] + ".blp")
            shutil.copyfile(os.path.join(a.maputils, "media", f["key"] + ".blp"), dst)
            copied += 1

    out = ["-- GENERATED by tools/gen_instances.py from MapUtils (github.com/d4kir92/MapUtils; the pictures aren't under the",
           "-- GPLv3: NOTICE.md). Do not edit.",
           "-- maps[instanceID] = { name, raid, { { file (Textures/), floor name, credit, height px of 1024 }, ... } }",
           "-- pins[instanceID][floor] = { { kind, u, v, ... }, ... }: u, v the picture's (0..1 of its width and its height px);",
           "--   boss: npc, name, level, rank (1 elite, 2 rare elite, 3 boss, 4 rare); entrance; level: floor, up;",
           "--   queststart / questend: quest, name; item: item, hint",
           data_head("Instances").rstrip("\n"), "D.Instances = {", "  maps = {"]
    for inst, m in sorted(maps.items()):
        floors = ", ".join(f'{{ {lua_str("Dungeon" + f["key"] + ".blp")}, {lua_str(f["name"]) if f["name"] else "nil"}, '
                           f'{lua_str(f["credit"]) if f["credit"] else "nil"}, {f["h"]} }}' for f in m["floors"])
        out.append(f'    [{inst}] = {{ {lua_str(m["name"])}, {"true" if m.get("raid") else "false"}, {{ {floors} }} }},')
    out += ["  },", "  pins = {"]
    for inst in sorted(pins):
        out.append(f"    [{inst}] = {{")
        for floor in sorted(pins[inst]):
            out.append(f"      [{floor}] = {{")
            out += [f"        {r}," for r in pins[inst][floor]]
            out.append("      },")
        out.append("    },")
    out += ["  },", "}", ""]
    with open(a.out, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    n = sum(len(r) for fl in pins.values() for r in fl.values())
    log(f"{a.out}: {len(maps)} instances, {sum(len(m['floors']) for m in maps.values())} floors ({copied} pictures "
        f"in {a.textures}), {n} pins ({dropped} left out)")


if __name__ == "__main__":
    main()
