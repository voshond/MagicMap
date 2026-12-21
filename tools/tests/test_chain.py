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
    done, in your log, to pick up or not yet, and what it unlocks; a quest handed in updates them; a step clicked
    opens the Chain tab around it.
  test_chain_tab: the Chain tab's diagram (ui/QuestChain.lua): its boxes, links, caption and legend; a box clicked.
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


CHAIN_STUB = """local Sim, ns = ...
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


def chain_client():
    L, sim, ns, G = client([CANDLES, FRONTIER, LOVERS], before=CHAIN_STUB)
    L.execute(DETAILS, sim)
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    big(sim)
    return L, sim, ns, G


def steps(ns):
    """The details' chain lines, top down: (text, button)."""
    bs = [b for b in ns.UI.QuestDetails.steps.values() if b.IsShown(b)]
    return [(b.text.GetText(b.text), b) for b in sorted(bs, key=lambda b: -b.GetTop(b))]


def test_chain_in_quest_log():
    L, sim, ns, G = chain_client()
    candles = row(ns, "[7] Kobold Candles")
    assert candles.chain.IsShown(candles.chain) and candles.chain.GetText(candles.chain) == "1/2"  # (its step, top right)
    sim.Click(candles)
    sim.Run(0.3)
    assert "Quest Chain (1 of 2)" in shown_texts(ns) and "Unlocks" not in shown_texts(ns)  # 61 opens them, not 60
    lines = [t for t, _ in steps(ns)]
    assert lines[0].endswith("[7] Kobold Candles") and "ActiveQuestIcon" in lines[0]
    assert lines[1].endswith("[7] Shipment to Stormwind") and ":110:110:110|t" in lines[1]  # (not yet: greyed)
    # Handed in elsewhere: Shipment counts as done (the chain's steps say so), on the next read.
    L.execute("local Sim = ...; Sim.done = { 61 }", sim)
    sim.FireEvent("QUEST_TURNED_IN", 61)
    sim.Run(0.3)
    assert steps(ns)[1][0].startswith("|TInterface\\RaidFrame\\ReadyCheck-Ready")
    # Its chevron: the quest's details, one not in your log as a preview; the quest itself has none.
    assert not steps(ns)[0][1].more.IsShown(steps(ns)[0][1].more)
    sim.Click(steps(ns)[1][1].more)
    sim.Run(0.3)
    assert ns.UI.QuestDetails.Opened() == 61 and ns.UI.QuestPreview.Shown() == 61
    sim.Click(ns.UI.QuestDetails.back)
    sim.Run(0.3)
    sim.Click(candles)
    sim.Run(0.3)
    # A step not in your log, clicked: the Chain tab around it.
    sim.Click(steps(ns)[1][1])
    sim.Run(0.3)
    assert ns.UI.QuestLog.page == "chain"
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_chain_tab():
    """The Chain tab: the quest asked for among the quests around it, what it needs above, what it opens below, joined
    by links; the count over it, the marks' meanings under it; a box clicked: in your log, its details; else the
    diagram around it."""
    L, sim, ns, G = chain_client()
    ql, qc = ns.UI.QuestLog, ns.UI.QuestChain
    # The tab alone: the followed quest's, else the log's first.
    sim.Click(ql.tabs.tabs[2])
    sim.Run(0.3)
    assert ql.page == "chain" and qc.diagram.IsShown(qc.diagram)
    ql.ShowChain(61)
    sim.Run(0.3)
    g = qc.diagram.GetGraph(qc.diagram)
    nodes = {n.quest.name: n for n in g.nodes.values()}
    assert set(nodes) == {"Kobold Candles", "Shipment to Stormwind", "Candle Market", "Candle Run"}
    assert nodes["Kobold Candles"].y < nodes["Shipment to Stormwind"].y < nodes["Candle Run"].y  # before above, after below
    assert nodes["Candle Market"].y == nodes["Candle Run"].y and nodes["Shipment to Stormwind"].quest.this
    ids = {n.id: n.quest.name for n in g.nodes.values()}
    assert sorted((ids[k["from"]], ids[k.to]) for k in g.links.values()) == [
        ("Kobold Candles", "Shipment to Stormwind"), ("Shipment to Stormwind", "Candle Market"),
        ("Shipment to Stormwind", "Candle Run")]
    caption = qc.caption.GetText(qc.caption)
    assert caption.startswith("Shipment to Stormwind") and caption.endswith("1 before, 2 after")
    assert "Not yet" in qc.legend.GetText(qc.legend)
    # A box drawn as its quest: its mark, level and name; the quest itself in gold.
    f = qc.diagram.GetNodeFrame(qc.diagram, nodes["Candle Run"].id)
    assert f.text.GetText(f.text).endswith("[9] Candle Run") and ":110:110:110|t" in f.text.GetText(f.text)
    # Clicked: one not in your log, the diagram around it; one in your log, its details.
    sim.FireScript(f, "OnClick", "LeftButton", False)
    sim.Run(0.3)
    g = qc.diagram.GetGraph(qc.diagram)
    assert next(n for n in g.nodes.values() if n.quest.this).quest.name == "Candle Run"
    ql.ShowChain(61)
    sim.Run(0.3)
    g = qc.diagram.GetGraph(qc.diagram)
    candles = next(n for n in g.nodes.values() if n.quest.name == "Kobold Candles")
    f = qc.diagram.GetNodeFrame(qc.diagram, candles.id)
    sim.FireScript(f, "OnClick", "LeftButton", False)
    sim.Run(0.5)
    assert ql.page == "quests" and ns.UI.QuestDetails.Opened() == 60
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_chain_details_preview():
    """A chain box's chevron opens the quest's details, whatever its state: one not in your log as a preview (what
    Atlas knows: who gives it, needs level), its giver and taker on the map and the map flown to them; Back clears them."""
    stub = CHAIN_STUB.replace('[62] = { name = "Candle Run", level = 9, requiredLevel = 30, preQuestSingle = { 61 } }',
                              '[62] = { name = "Candle Run", level = 9, requiredLevel = 30, preQuestSingle = { 61 }, '
                              'startedBy = { npcs = { 9301 } }, finishedBy = { npcs = { 9301 } } }')
    stub += """
local spawned = Data
function Data()
    spawned()
    local npc = ns.Atlas.Npc
    ns.Atlas.Npc = function(id)
        if id == 9301 then return { name = "Candle Taker", spawns = { [0] = { 31.9, 49.6 } } } end
        return npc(id)
    end
end"""
    L, sim, ns, G = client([CANDLES, FRONTIER, LOVERS], before=stub)
    L.execute(DETAILS, sim)
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    big(sim)
    ql, qc, qd, qp = ns.UI.QuestLog, ns.UI.QuestChain, ns.UI.QuestDetails, ns.UI.QuestPreview
    ql.ShowChain(61)
    sim.Run(0.3)
    g = qc.diagram.GetGraph(qc.diagram)
    run = next(n for n in g.nodes.values() if n.quest.name == "Candle Run")
    f = qc.diagram.GetNodeFrame(qc.diagram, run.id)
    assert f.more.IsShown(f.more)
    sim.Click(f.more)
    sim.Run(0.5)
    assert ql.page == "quests" and qd.Opened() == 62 and qp.Shown() == 62
    texts = shown_texts(ns)
    assert any(t.startswith("Not in your log") and t.endswith("needs level 30") for t in texts)
    assert "Given by" in texts and "Turned in to" in texts
    pins = list(qp.List().values())
    assert {p.look for p in pins} == {"giver", "taker"} and ns.UI.Camera.inst == pins[0].pos.inst
    assert qd.track.GetText(qd.track) == "Path to" and not qd.abandon.IsEnabled(qd.abandon)
    sim.Click(qd.back)
    sim.Run(0.3)
    assert qp.Shown() is None and len(list(qp.List().values())) == 0
    # One in your log: its details as before, nothing previewed.
    ql.ShowChain(61)
    sim.Run(0.3)
    g = qc.diagram.GetGraph(qc.diagram)
    candles = next(n for n in g.nodes.values() if n.quest.name == "Kobold Candles")
    f = qc.diagram.GetNodeFrame(qc.diagram, candles.id)
    sim.Click(f.more)
    sim.Run(0.5)
    assert qd.Opened() == 60 and qp.Shown() is None
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))
