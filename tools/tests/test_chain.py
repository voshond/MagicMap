"""Quest chains (atlas/Chain.lua, Data/QuestChains.lua by tools/gen_chains.py, model/Chain.lua, game/parts/QuestsDone.lua)
and what the quest log shows of them:

  test_chain_rules: on made-up quests, a chain is the line both ends agree on: cut where a quest opens several (a fork)
    or needs several at once; a step done back to back counts once; Previous says when one of several is enough; Next
    leaves out another race's quest and a second version of one; Unlocks and Requires leave out the chain's own;
    Diagram holds each quest once.
  test_chain_real_data: on the generated data, A Fishy Peril's seven steps from any of them, and what Cutting Teeth
    opens for an orc warrior (OneMoreQuest's diagram).
  test_gen_chains: the generator's follow-ups and back-to-back steps.
  test_chain_in_quest_log: the list shows a quest's step after its name; its details list the chain's steps marked
    done, in your log, to pick up or not yet, and what it unlocks; a quest handed in updates them.
"""
import os
import sys

import pytest

from atlas_lua import load_atlas
from test_addon import errors
from test_questdetails import DETAILS, shown_texts
from test_questlog import big, row
from test_quests import CANDLES, FRONTIER, LOVERS, client

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import gen_chains  # noqa: E402

# Made-up quests: { name, level, requiredLevel, races, classes, preQuestSingle, preQuestGroup, nextQuest }
QUESTS = {
    1: ("Start", 5, None, None, None, None, None, 2),
    2: ("Middle", 6, None, None, None, [1], None, None),
    3: ("End", 7, None, None, None, [2], None, None),
    4: ("Branch A", 8, None, None, None, [3], None, None),  # 3 opens 4 and 5: a fork, the chain stops at 3
    5: ("Branch B", 8, None, None, None, [3], None, None),
    6: ("Join", 9, None, None, None, None, [4, 5], None),  # needs both
    7: ("Either", 9, None, None, None, [4, 5], None, None),  # needs one of them
    8: ("Orc only", 8, None, 2, None, [3], None, None),  # bit 2: orcs
    10: ("Talk", 3, None, None, None, None, None, None),
    11: ("Talk", 3, None, None, None, [10], None, None),  # 10's back-to-back step
    12: ("After talk", 4, None, None, None, [11], None, None),
}
FOLLOW = {1: [2], 2: [3], 3: [4, 5, 8], 4: [6, 7], 5: [6, 7], 10: [11], 11: [12]}
INSTANT = {10: 11}

LOAD = """function(A, quests, follow, instant)
    local rows = {}
    for id, q in pairs(quests) do
        rows[id] = { q[1], q[2], q[3], nil, q[4], q[5], nil, nil, nil, nil, nil, nil, q[6], q[7], nil, q[8] }
    end
    A.Data.Quests, A.Data.QuestChains = rows, { follow = follow, instant = instant }
end"""


def lua_list(L, v):
    return L.table_from(v) if isinstance(v, list) else v


def chains():
    L, A = load_atlas()
    quests = L.table_from({i: L.table_from({k + 1: lua_list(L, x) for k, x in enumerate(q) if x is not None})
                           for i, q in QUESTS.items()})
    follow = L.table_from({i: L.table_from(v) for i, v in FOLLOW.items()})
    L.eval(LOAD)(A, quests, follow, L.table_from(INSTANT))
    return L, A


def ids(t):
    return list(t.values())


def test_chain_rules():
    L, A = chains()
    C = A.Chain
    assert ids(C.Quests(1)) == ids(C.Quests(3)) == [1, 2, 3]
    assert C.Step(1) == (1, 3) and C.Step(3) == (3, 3)
    assert C.Step(4) is None and ids(C.Quests(4)) == [4]  # past the fork: in no chain
    assert C.Step(6) is None  # needs two at once
    before, anyone = C.Previous(6)
    assert sorted(ids(before)) == [4, 5] and not anyone
    before, anyone = C.Previous(7)
    assert sorted(ids(before)) == [4, 5] and anyone
    assert ids(C.Next(3, None)) == [4, 5, 8]
    human = L.table_from({"race": 1, "class": 1})
    orc = L.table_from({"race": 2, "class": 1})
    assert ids(C.Next(3, human)) == [4, 5] and ids(C.Next(3, orc)) == [4, 5, 8]
    assert ids(C.Unlocks(3, human)) == [4, 5] and ids(C.Unlocks(2, None)) == []  # 3 is its chain's
    assert ids(C.Requires(2)[0]) == [] and sorted(ids(C.Requires(6)[0])) == [4, 5]
    # Back to back: 10 and 11 one step, the chain two.
    assert ids(C.Quests(12)) == [11, 12] and C.Step(10) == (1, 2) and C.Step(11) == (1, 2) and C.Step(12) == (2, 2)
    d = C.Diagram(3, None)
    assert [n.id for n in ids(d.before)] == [2] and [n.id for n in ids(d.before[1].children)] == [1]
    assert [n.id for n in ids(d.after)] == [4, 5, 8]
    # 6 and 7 hang under 4 only: each quest once.
    assert [n.id for n in ids(d.after[1].children)] == [6, 7] and ids(d.after[2].children) == []
    assert not d.cutBefore and not d.cutAfter


def test_chain_real_data():
    L, A = load_atlas()
    if A.Data.Quests is None or A.Data.QuestChains is None:
        pytest.skip("no QuestieDB-derived data (tools/gen_questie.py, tools/gen_chains.py)")
    C = A.Chain
    peril = [A.Quest(i).name for i in ids(C.Quests(35))]
    assert peril[0] == "A Fishy Peril" and len(peril) == 7 and C.Step(35) == (2, 7) and C.Step(40) == (1, 7)
    orc = L.table_from({"race": 2, "class": 1})
    assert [A.Quest(i).name for i in ids(C.Next(788, orc))] == [
        "Simple Parchment", "Sting of the Scorpid", "Galgar's Cactus Apple Surprise"]


def test_gen_chains():
    row = lambda name, pre=None, objectives=None, start=None, finish=None, text=None: [  # noqa: E731
        name, 1, None, None, None, None, start, finish, objectives, text, None, None, pre]
    quests = {
        1: row("Necklace", start=[[5]], finish=[[5]], objectives=[["item", 9]]),
        2: row("Necklace", pre=[1], start=[[5]], finish=[[5]]),  # nothing to do, handed back at once: back to back
        3: row("Necklace", pre=[-2], start=[[5]], finish=[[5]], text=["Bring the gems."]),  # it asks something
        4: row("Other", pre=[2], start=[[6]], finish=[[5]]),
    }
    follow, instant = gen_chains.build(quests)
    assert follow == {1: [2], 2: [3, 4]} and instant == {1: 2}


def test_chain_in_quest_log():
    before = """local Sim, ns = ...
    local quests = { [60] = { name = "Kobold Candles", level = 7, nextQuest = 61, objectives = { { kind = "item", id = 772 } },
            finishedBy = { npcs = { 9301 }, objects = {} } },
        [61] = { name = "Shipment to Stormwind", level = 7, preQuestSingle = { 60 } },
        [62] = { name = "Candle Run", level = 9, requiredLevel = 30, preQuestSingle = { 61 } },
        [63] = { name = "Candle Market", level = 8, preQuestSingle = { 61 } } }
    ns.Atlas.Data.QuestChains = { follow = { [60] = { 61 }, [61] = { 62, 63 } }, instant = {} }
    local data = Data
    function Data()
        data()
        local quest = ns.Atlas.Quest
        ns.Atlas.Quest = function(id) return quests[id] or quest(id) end
    end"""
    L, sim, ns, G = client([CANDLES, FRONTIER, LOVERS], before=before)
    L.execute(DETAILS, sim)
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    big(sim)
    candles = row(ns, "[7] Kobold Candles  |cffa59f8b1/2|r")
    sim.Click(candles)
    sim.Run(0.3)
    texts = shown_texts(ns)
    at = texts.index("Quest Chain (1 of 2)")
    assert texts[at + 1].endswith("[7] Kobold Candles") and "ActiveQuestIcon" in texts[at + 1]
    assert texts[at + 2].endswith("[7] Shipment to Stormwind") and "AvailableQuestIcon:12|t" not in texts[at + 2]
    assert "Unlocks" not in texts  # 61 opens them, not 60
    # Handed in elsewhere: Shipment counts as done (the chain's steps say so), on the next read.
    L.execute("local Sim = ...; Sim.done = { 61 }", sim)
    sim.FireEvent("QUEST_TURNED_IN", 61)
    sim.Run(0.3)
    texts = shown_texts(ns)
    assert texts[texts.index("Quest Chain (1 of 2)") + 2].startswith("|TInterface\\RaidFrame\\ReadyCheck-Ready")
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))

