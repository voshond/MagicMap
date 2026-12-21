"""The big map's quest log (ui/QuestLog.lua, game/parts/QuestLog.lua, model/QuestLog.lua, the questwatch, questshare and
questabandon Commands) on the simulated client, as Forever's world map lists your quests beside its map:

  test_questlog_observation: Game reads the whole log only while the big map is up: its headers, and under each its
    quests (hidden ones left out) with level, done, failed, watched, followed, zone map and what each still needs
    (done: the completion line); a read that finds nothing new hands the same table on, a quest unchanged keeps its row.
  test_questlog_panel: hidden on the small map; on the big map once grown, down its right side, the map narrowed to
    leave it; FramesUI's panel with the Quests and Chain tabs; a header and its quests in their difficulty's colour,
    their lines under them, each row as tall as what it holds, the count; the box tracks and untracks; a header folds
    (kept in UI.saved) and unfolds; turned off in Settings, or a window too narrow, it's gone and the map whole again;
    hidden with the window.
  test_questlog_zone_order: each header's level range at its right (its zone map's, else its quests'), in its colour;
    the zone you're in first, then the lowest range first.
  test_questlog_clicks: a click follows the quest (Blizzard's super-tracked quest), flies to its pin, else to its
    zone whole on its own map, and opens its details (test_questdetails.py); the right-click menu (FramesUI's) opens
    the details, tracks, follows, shows the chain, shares and asks to abandon.
"""
from test_addon import errors
from test_quests import CANDLES, FRONTIER, LOVERS, client


def shown_rows(ns):
    """The list's rows in view, top down (the VirtualList's: headers and quests)."""
    rs = [r for r in ns.UI.QuestLog.list.rows.values() if r.IsShown(r) and r.item]
    return sorted(rs, key=lambda r: -r.GetTop(r))


def title(r):
    """A row's title as read: a quest's level (its pill), or [✓] for its tick (done), in brackets before its name; a
    header's name."""
    if r.done and r.done.IsShown(r.done):
        return "[✓] %s" % r.text.GetText(r.text)
    lvl = r.level
    if lvl and lvl.IsShown(lvl):
        return "[%s] %s" % (lvl.GetText(lvl), r.text.GetText(r.text))
    return r.text.GetText(r.text)


def rows(ns):
    """What the panel shows, top down: (kind, title, [lines]) of each shown row."""
    out = []
    for r in shown_rows(ns):
        lines = [fs.GetText(fs) for fs in (r.lines.values() if r.lines else []) if fs.IsShown(fs)]
        out.append(("header" if r.item.data.header else "quest", title(r), lines))
    return out


def seq(t):
    """A Lua list's items in order (its other fields left out)."""
    return [v for k, v in sorted((k, v) for k, v in t.items() if isinstance(k, int))]


def same(L, a, b):
    """The same Lua table (lupa's wrappers don't compare by identity)."""
    return L.eval("function(a, b) return rawequal(a, b) end")(a, b)


def row(ns, text):
    return next(r for r in shown_rows(ns) if title(r) == text)


def box(r):
    """A quest row's tracking box (FramesUI's compact checkbox): its frame, what a click goes to."""
    return r.check.GetFrame(r.check)


def ticked(r):
    return r.check.GetChecked(r.check)


def menu(ns):
    """The open menu's rows (FramesUI's ContextMenu, the first level), top down: (text, row); a separator's text None."""
    level = ns.UI.Kit.Menu(ns.UI.Kit).levels[1]
    rs = [r for r in level.rows.values() if r.IsShown(r) and r.item]
    return [(r.item.text, r) for r in sorted(rs, key=lambda r: -r.GetTop(r))]


def big(sim):
    sim.Press("M")
    sim.Run(0.6)


def test_questlog_observation():
    L, sim, ns, G = client([CANDLES, FRONTIER, LOVERS], followed=52)
    L.execute("local Sim = ...; Sim.quests[106].header = 'Westfall'; Sim.quests[52].failed = true", sim)
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    assert ns.Game.obs.questlog is None  # small: not read
    big(sim)
    log = ns.Game.obs.questlog
    shape = [(r.header and "header" or "quest", r.title) for r in seq(log)]
    assert shape == [("header", "Elwynn Forest"), ("quest", "Protect the Frontier"), ("quest", "Kobold Candles"),
                     ("header", "Westfall"), ("quest", "Young Lovers")]
    assert log.quests == 3 and log.max == 40
    frontier, candles, lovers = log[2], log[3], log[5]
    assert frontier.followed and frontier.failed and frontier.level == 11 and frontier.map == 1429
    assert [o.text for o in candles.objectives.values()] == ["Large Candle: 3/8"] and not candles.complete
    assert lovers.complete and [o.text for o in lovers.objectives.values()] == ["Ready for turn-in"]
    # Nothing new: the same table; a count changed: that quest's row new, the others kept.
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    assert same(L, ns.Game.obs.questlog, log)
    L.execute("local Sim = ...; Sim.quests[60].objectives[1].text = 'Large Candle: 4/8'", sim)
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    now = ns.Game.obs.questlog
    assert not same(L, now, log) and not same(L, now[3], candles) and same(L, now[2], frontier) and same(L, now[5], lovers)
    # Hidden quests aren't listed; nor is a header with none left.
    L.execute("local Sim = ...; Sim.quests[106].hidden = true", sim)
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    assert [r.title for r in seq(ns.Game.obs.questlog)] == ["Elwynn Forest", "Protect the Frontier", "Kobold Candles"]
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_questlog_panel():
    L, sim, ns, G = client([CANDLES, FRONTIER, LOVERS])
    UI = ns.UI
    ql, panel, view, f = UI.QuestLog, UI.QuestLog.panel, UI.Window.view, UI.Window.frame
    L.execute("local Sim = ...; Sim.quests[106].header = 'Westfall'", sim)
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    assert not panel.IsShown(panel) and UI.Chrome.side == 0
    sim.Press("M")
    sim.Step()
    assert UI.BigMap.big and not panel.IsShown(panel)  # (growing: it waits)
    sim.Run(0.6)
    assert panel.IsShown(panel) and UI.Chrome.side == 300
    assert ql.tabs.GetValue(ql.tabs) == "quests" and ql.page == "quests"
    # Down the map's right, inside the border; the map stops where it starts.
    rail = UI.Chrome.RAIL  # (the split's line between the map's pane and the quest log's)
    assert abs(panel.GetRight(panel) - view.GetRight(view) - 300 - rail) < 1 and abs(panel.GetWidth(panel) - 300) < 1
    assert panel.GetRight(panel) < f.GetRight(f) and abs(panel.GetTop(panel) - view.GetTop(view)) < 1e-6
    assert rows(ns) == [("header", "Elwynn Forest", []),
                        ("quest", "[11] Protect the Frontier", ["Prowler slain: 2/8"]),
                        ("quest", "[7] Kobold Candles", ["Large Candle: 3/8"]),
                        ("header", "Westfall", []),
                        ("quest", "[✓] Young Lovers", ["Ready for turn-in"])]
    assert ql.count.GetText(ql.count) == "3/40"
    frontier, candles = row(ns, "[11] Protect the Frontier"), row(ns, "[7] Kobold Candles")
    assert tuple(frontier.text.GetTextColor(frontier.text))[:3] == (1, 0.5, 0.25)  # 3 over you (8): orange
    assert tuple(candles.text.GetTextColor(candles.text))[:3] == (1, 0.82, 0)  # yellow
    assert candles.GetTop(candles) < frontier.GetTop(frontier)
    # Each row as tall as it's set, its lines under its name (a RIGHT anchor would size it from the list's middle).
    for r in shown_rows(ns):
        assert abs(sim.Rect(r)[3] - sim.state[r].height) < 1e-6, r.text.GetText(r.text)
    # (the A3 row: its title 22, an objective 17, no foot without rewards or a party; the gap to the next: 8)
    assert sim.state[candles].height == 22 + 17 + 8 and sim.state[row(ns, "Elwynn Forest")].height == 24
    # Its parts left aligned: the level's pill, a counted objective's bar; the bar's words after it, under the title.
    lvl, bar = candles.level.GetFrame(candles.level), candles.bars[1].GetFrame(candles.bars[1])
    obj = next(fs for fs in candles.lines.values() if fs.IsShown(fs))
    at = next(obj.GetPoint(obj, i) for i in range(1, obj.GetNumPoints(obj) + 1) if obj.GetPoint(obj, i)[0] == "LEFT")
    assert abs(lvl.GetLeft(lvl) - bar.GetLeft(bar)) < 1e-6 and at[3] > bar.GetRight(bar) - candles.GetLeft(candles)
    assert bar.GetTop(bar) <= lvl.GetBottom(lvl) and candles.bars[1].GetValue(candles.bars[1]) == (3, 8)
    # The box centred top to bottom in its column, left of everything.
    b = box(candles)
    mid = lambda f: f.GetBottom(f) + f.GetHeight(f) / 2  # noqa: E731
    assert abs(mid(b) - mid(candles)) < 1 and b.GetRight(b) < lvl.GetLeft(lvl)

    # The box: out of Blizzard's tracker (a quest taken is in it), and in again.
    assert ticked(candles)
    sim.Click(box(candles))
    sim.Run(0.1)
    assert sim.watches[60] is False and not ticked(row(ns, "[7] Kobold Candles"))
    sim.Click(box(row(ns, "[7] Kobold Candles")))
    sim.Run(0.1)
    assert sim.watches[60]

    # A header folds its quests away (kept by name), and back.
    sim.Click(row(ns, "Elwynn Forest"))
    assert [r[1] for r in rows(ns)] == ["Elwynn Forest", "Westfall", "[✓] Young Lovers"]
    assert UI.saved.questCollapsed["Elwynn Forest"]
    sim.Click(row(ns, "Elwynn Forest"))
    assert len(rows(ns)) == 5 and not UI.saved.questCollapsed["Elwynn Forest"]

    # A header (FramesUI's nav header): its level range a pill, its fold on the right.
    elwynn = row(ns, "Elwynn Forest")
    assert elwynn.badge.GetText(elwynn.badge) == "1-10" and elwynn.chevron.IsShown(elwynn.chevron)
    sim.Click(elwynn)
    elwynn = row(ns, "Elwynn Forest")
    assert elwynn.item.collapsed
    sim.Click(elwynn)
    candles = row(ns, "[7] Kobold Candles")

    # The toggle at the map's top right: the panel shut puts it away (the setting with it), opened brings it back.
    toggle = ql.toggle

    def chevron():
        return toggle.symbol
    assert toggle.IsShown(toggle) and chevron() == "panel_right_close"
    zoom = (ns.UI.Controls.zoomIn, ns.UI.Controls.zoomOut, ns.UI.Controls.zoomReset)

    def centre_x(f):
        return f.GetLeft(f) + f.GetWidth(f) / 2

    assert abs(centre_x(toggle) - (view.GetRight(view) - ns.UI.Controls.COLUMN)) < 1e-6  # (on the zoom buttons' line)
    assert all(abs(centre_x(b) - centre_x(toggle)) < 1e-6 for b in zoom)  # (one centre line)
    sim.Click(toggle)
    sim.Run(0.1)
    assert not panel.IsShown(panel) and UI.Chrome.side == 0 and UI.Feel.Get("questlog.sidebar") is False
    assert toggle.IsShown(toggle) and chevron() == "panel_right_open"
    assert all(abs(centre_x(b) - centre_x(toggle)) < 1e-6 for b in zoom)  # (the line moved with the map)
    sim.Click(toggle)
    sim.Run(0.1)
    assert panel.IsShown(panel) and UI.Chrome.side == 300 and chevron() == "panel_right_close"

    # Off in Settings: gone, the map whole; on again: back.
    UI.Feel.Set("questlog.sidebar", False)
    sim.Run(0.1)
    assert not panel.IsShown(panel) and UI.Chrome.side == 0
    UI.Feel.Set("questlog.sidebar", True)
    sim.Run(0.1)
    assert panel.IsShown(panel) and UI.Chrome.side == 300
    # Hidden with the window (back small), not shown again with it.
    f.Hide(f)
    assert not panel.IsShown(panel) and UI.Chrome.side == 0
    f.Show(f)
    sim.Run(0.2)
    assert not UI.BigMap.big and not panel.IsShown(panel) and not ql.toggle.IsShown(ql.toggle)
    # A big window too narrow for it: none.
    assert ql.Room(650) == 0 and abs(ql.Room(800) - 300 - UI.Chrome.RAIL) < 1e-9
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_questlog_clicks():
    L, sim, ns, G = client([CANDLES, FRONTIER])
    UI = ns.UI
    # One in Durotar: no pin on the maps read (yours, the one shown), its zone's map alone.
    L.execute("""local Sim = ...
        Sim.quests[840] = { title = "Conscript of the Horde", level = 10, map = 1411, x = 0.5, y = 0.5, complete = false,
            header = "Durotar", objectives = { { text = "Speak to Kargal", type = "event", finished = false } } }""", sim)
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    big(sim)
    candles = row(ns, "[7] Kobold Candles")
    sim.Click(candles)
    sim.Run(1)
    pin = next(e for e in ns.Model.Known("quests")[0].values() if e.quest == 60)
    c = UI.Camera.cam
    assert sim.superTracked == 60 and not UI.Camera.follow
    assert abs(c.cx - pin.pos.col) < 1e-6 and abs(c.cy - pin.pos.row) < 1e-6
    sim.Run(1)
    assert ns.UI.QuestLog.list.GetSelected(ns.UI.QuestLog.list).data.id == 60  # followed: selected

    sim.Click(row(ns, "[10] Conscript of the Horde"))
    sim.Run(1)
    r = ns.Atlas.MapRect(1411)
    assert sim.superTracked == 840 and UI.Camera.inst == r.inst == 1 and UI.Camera.zone == "Durotar"
    assert r.col0 < c.cx < r.col1 and r.row0 < c.cy < r.row1

    # The right-click menu (FramesUI's).
    sim.FireScript(row(ns, "[11] Protect the Frontier"), "OnClick", "RightButton", False)
    assert [t for t, _ in menu(ns)] == ["Protect the Frontier", "Details", "Untrack", "Follow", "Show chain", "Share",
                                        "Abandon", None, "Open in quest log"]

    def pick(text):
        sim.FireScript(row(ns, "[11] Protect the Frontier"), "OnClick", "RightButton", False)
        sim.Click(next(r for t, r in menu(ns) if t == text))
        sim.Run(0.1)
        assert not ns.UI.Kit.IsMenuOpen(ns.UI.Kit)

    pick("Untrack")
    assert sim.watches[52] is False
    sim.Run(1.5)
    pick("Track")
    assert sim.watches[52]
    pick("Follow")
    assert sim.superTracked == 52
    pick("Share")
    assert sim.pushed == L.globals().C_QuestLog.GetLogIndexForQuestID(52)
    pick("Abandon")
    assert sim.abandonAsked == 52
    pick("Show chain")
    assert UI.QuestLog.page == "chain" and UI.QuestLog.tabs.GetValue(UI.QuestLog.tabs) == "chain"
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_questlog_zone_order():
    L, sim, ns, G = client([CANDLES, FRONTIER, LOVERS], before="local Sim = ...; Sim.mapLevels[1429] = { 7, 12 }")
    L.execute("""local Sim = ...; Sim.quests[52].header = 'Westfall'; Sim.quests[60].header = 'Elwynn Forest'
        Sim.quests[106].header = 'Mage'""", sim)
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    big(sim)
    assert [r.title for r in seq(ns.Game.obs.questlog) if r.header] == ["Westfall", "Elwynn Forest", "Mage"]
    # You're in Elwynn (7-12): first, though Mage's quest (6) is lower; then Mage, then Westfall (9-18).
    assert [r[1] for r in rows(ns)] == ["Elwynn Forest", "[7] Kobold Candles", "Mage", "[✓] Young Lovers",
                                        "Westfall", "[11] Protect the Frontier"]
    pills = {h: row(ns, h).badge for h in ("Elwynn Forest", "Mage", "Westfall")}
    assert {h: b.GetText(b) for h, b in pills.items()} == {"Elwynn Forest": "7-12", "Mage": "6", "Westfall": "9-18"}
    westfall = row(ns, "Westfall").item
    assert tuple(westfall.badgeColor.values())[:3] == tuple(ns.Model.ZoneColor(9, 18).values())
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_questlog_recycled_selection():
    L, sim, ns, G = client([CANDLES], followed=60)
    big(sim)
    candles = row(ns, "[7] Kobold Candles")
    assert candles.selectedFill.IsShown(candles.selectedFill)
    assert candles.text.GetTextColor(candles.text)[:3] == (1, 0.82, 0)

    # Replace the only quest so the list must reuse its selected row.
    L.execute("""local Sim = ...
        Sim.quests[60] = nil
        Sim.quests[52] = { title = "Protect the Frontier", level = 11, header = "Elwynn Forest",
            map = 1429, x = 0.5, y = 0.5, complete = false, objectives = {} }""", sim)
    sim.superTracked = 0
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    frontier = row(ns, "[11] Protect the Frontier")
    assert same(L, candles, frontier)
    assert not frontier.selectedFill.IsShown(frontier.selectedFill)
    assert not frontier.marker.IsShown(frontier.marker)
    assert frontier.highlight.IsShown(frontier.highlight)
    assert frontier.text.GetTextColor(frontier.text)[:3] == (1, 0.5, 0.25)
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_questlog_search():
    L, sim, ns, G = client([CANDLES, FRONTIER, LOVERS])
    ql = ns.UI.QuestLog
    search = ql.search
    box = search.edit
    L.execute("local Sim = ...; Sim.quests[106].header = 'Westfall'", sim)
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    big(sim)
    assert box.IsVisible(box) and not box.IsAutoFocus(box) and not box.HasFocus(box)
    # Under the tabs (their rail), the list under it.
    header = ql.tabs.GetFrame(ql.tabs)
    lst = ql.list.frame
    assert box.GetTop(box) <= header.GetBottom(header) and lst.GetTop(lst) <= box.GetBottom(box)
    # Its name's text, any case: those quests under their zones.
    sim.Type(box, "  CANDLE ")
    assert [r[1] for r in rows(ns)] == ["Elwynn Forest", "[7] Kobold Candles"]
    # A zone's name: its quests, folded or not; its header's click doesn't fold it.
    sim.Type(box, "")
    sim.Click(row(ns, "Westfall"))
    assert [r[1] for r in rows(ns)][-1] == "Westfall"
    sim.Type(box, "westf")
    assert [r[1] for r in rows(ns)] == ["Westfall", "[✓] Young Lovers"]
    westfall = row(ns, "Westfall")
    assert not westfall.item.collapsed
    sim.Click(westfall)
    assert len(rows(ns)) == 2
    # Nothing has it: said so.
    sim.Type(box, "murloc")
    assert rows(ns) == [] and ql.none.IsVisible(ql.none)
    # Cleared: the log as it was, Westfall still folded; "No quests found" gone.
    sim.Click(search.clear)
    assert [r[1] for r in rows(ns)] == ["Elwynn Forest", "[11] Protect the Frontier", "[7] Kobold Candles", "Westfall"]
    assert not ql.none.IsShown(ql.none) and box.HasFocus(box)  # (FramesUI's clear keeps the field for typing)
    # Typing, then the map closed: it gives the keyboard back.
    sim.Type(box, "kob")
    assert box.HasFocus(box)
    sim.Press("M")
    sim.Run(0.6)
    assert not box.HasFocus(box)
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_questlog_shift_click():
    """A shift-click puts the quest's link in the chat box: into it where it's open, else it opens holding the link;
    it doesn't follow the quest."""
    L, sim, ns, G = client([CANDLES, FRONTIER])
    big(sim)
    link = "|cffffff00|Hquest:60:7|h[Kobold Candles]|h|r"
    L.execute("local Sim = ...; Sim.modifiers.shift = true", sim)
    sim.Click(row(ns, "[7] Kobold Candles"))
    sim.Run(0.1)
    assert sim.chat == link and sim.superTracked != 60
    L.execute("local Sim = ...; Sim.chat = 'look: '", sim)
    sim.Click(row(ns, "[7] Kobold Candles"))
    sim.Run(0.1)
    assert sim.chat == "look: " + link
    L.execute("local Sim = ...; Sim.modifiers.shift = false", sim)
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_questlog_untracked_off_the_map():
    """Only tracked quests on the map (on by default): unticking a quest's box in the quest log takes its pin and its
    area off the map; followed, it's back (and tracked again, as Blizzard's super-track does); the setting off, every
    quest shows."""
    L, sim, ns, G = client([CANDLES, FRONTIER])
    UI = ns.UI
    L.execute("local Sim = ...; Sim.watches[60] = true; Sim.watches[52] = true", sim)
    sim.FireEvent("QUEST_WATCH_LIST_CHANGED")
    sim.Run(1)
    big(sim)
    UI.Motion.SetFollow(False)
    UI.Motion.SetZoom(200)
    sim.Run(1)

    def pins():
        return sorted(L.eval("""function(layer)
            local out, p = {}, layer.front and layer.front.pools.pin
            for i = 1, p and p.n or 0 do out[#out + 1] = p.keys[i] end
            return out
        end""")(UI.Quests).values())

    def areas():
        return sorted(k for k in L.eval("""function(ns)
            local out = {}
            for _, e in ipairs(ns.Model.Known("quests")) do
                if ns.UI.QuestOnMap(e) and e.areaMap then out[#out + 1] = e.quest end
            end
            return out
        end""")(ns).values())

    assert pins() == ["quest:52", "quest:60"]
    sim.Click(box(row(ns, "[7] Kobold Candles")))
    sim.Run(1)
    assert not sim.watches[60] and pins() == ["quest:52"] and 60 not in areas()
    sim.Click(row(ns, "[7] Kobold Candles"))  # followed: back, untracked or not
    sim.Run(1)
    assert sim.superTracked == 60 and "quest:60" in pins()
    assert sim.watches[60]  # (following tracks it too, as Blizzard's super-track does)
    L.execute("local Sim = ...; Sim.superTracked = 0", sim)
    sim.FireEvent("SUPER_TRACKING_CHANGED")
    sim.Click(box(row(ns, "[7] Kobold Candles")))
    sim.Run(1)
    assert pins() == ["quest:52"]
    UI.Feel.Set("questlog.trackedOnly", False)
    sim.Run(0.5)
    assert pins() == ["quest:52", "quest:60"]
    assert UI.View().trackedOnly is False
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_questlog_fly_fits():
    """A quest clicked: the big map fitted to where it's done (its objectives' spots, Atlas's; a far one left out),
    not its zone whole, nor its pin at the zoom you had."""
    L, sim, ns, G = client([CANDLES, FRONTIER], before="""local Sim, ns = ...
local data = Data
function Data()
    data()
    local npc = ns.Atlas.Npc
    ns.Atlas.Npc = function(id)
        if id == 9001 then
            return { name = "Candle Thief", spawns = { [0] = { 33.0, 50.0, 33.2, 50.1, 33.1, 50.3, 45.0, 40.0 } } }
        end
        return npc(id)
    end
end""")
    sim.FireEvent("QUEST_LOG_UPDATE")
    sim.Run(1.5)
    big(sim)
    UI = ns.UI
    UI.Motion.SetZoom(20)
    sim.Run(0.5)
    sim.Click(row(ns, "[7] Kobold Candles"))
    sim.Run(1.5)
    c = UI.Camera.cam
    assert UI.Camera.inst == 0 and 31.5 < c.cx < 33.5 and 49.0 < c.cy < 50.5, (c.cx, c.cy)  # (the pin and the cluster)
    assert c.zoom > 60, c.zoom  # (fitted in: not the zone, nor the zoom you had)
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))
