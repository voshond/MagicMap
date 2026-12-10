"""MapUtils' smaller features, MagicMap's way:

  test_services: spirit healers and meeting stones (QuestieDB's spawns) as place pins, off until turned on, in
    the client's icons.
  test_markers: the map's right-click "Add marker here" (and a middle-click) asks a name in the client's dialog; the
    marker is a pin with its name; its popup renames and removes it; saved, so a /reload keeps it.
  test_fade: Fade while moving: walking, the window eases to its visibility (Blizzard's overlay told the same
    through View.window.alpha); the pointer on the map, or standing still, brings it back whole. Off: never.
  test_zone_facts: a zone's fishing skill under its name (Settings > Map > Names: Fishing skill) and in the
    title, for the zone under the cursor, where a skill is needed; the zone's Explore achievement there (Model.legacy).
"""
from test_addon import boot, errors
from test_world_layers import SETUP, client

GREY = "|cff9d9d9d"


def ids(t):
    return list(t.values())


def test_services():
    L, sim, ns, G = client(big=True, zoom=100)
    UI, Atlas = ns.UI, ns.Atlas
    spots = ids(Atlas.Services(0))
    spirit = [s for s in spots if s.place == "spirit"]
    stones = [s for s in spots if s.place == "stone"]
    assert spirit and stones and all(s.name == "Spirit Healer" for s in spirit) and stones[0].name == "Meeting Stone"
    goldshire = min(spirit, key=lambda s: (s.col - 31.95) ** 2 + (s.row - 49.75) ** 2)
    pool = lambda: UI.Places.front.pools.pin  # noqa: E731

    def drawn(key):
        p = pool()
        return p.at[key] is not None and p.at[key] <= p.n
    key = f"spirit:{goldshire.id}"
    assert not drawn(key)  # (off until turned on)
    UI.Feel.Set("pins.spirit.show", True)
    sim.Run(1)
    assert drawn(key)
    pin = pool()[pool().at[key]]
    assert pin.entry.name == "Spirit Healer" and sim.state[pin.icon].texture == "Interface\\Icons\\Spell_Holy_Resurrection"
    stone = next(s for s in stones if s.col > 0)
    UI.Feel.Set("pins.stone.show", True)
    sim.Run(1)
    assert pin.entry.place == "spirit" and ns.Model.Known("places")[0] is not None and stone.id
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def menu_items(sim, ns, G, col, row):
    G.Over(col, row)
    sim.Click(ns.UI.Window.view, "RightButton", sim.cursorX, sim.cursorY, "screen")
    return {e.text: e for e in sim.menu["items"].values() if e.kind == "button"}


def test_markers():
    L, sim, ns, G = client(big=True, zoom=100)
    UI, S = ns.UI, sim.state
    items = menu_items(sim, ns, G, 32.2, 49.6)
    assert "Add marker here" in items
    items["Add marker here"].onSelect()
    sim.Run(0.2)
    assert sim.popup.text == "Name this marker" and sim.popup.dialog.editBox.text == ""
    sim.AcceptPopup("Camp")
    sim.Run(1)
    saved = ids(G.MagicMap2DB.UI.markers)
    assert [(m.id, m.name, m.inst) for m in saved] == [(1, "Camp", 0)] and abs(saved[0].col - 32.2) < 0.01
    pool = UI.Places.front.pools.pin
    pin = pool[pool.at["marker:1"]]
    assert S[pin.icon].atlas == "xmarksthespot" and pin.entry.name == "Camp"

    # A middle-click: another, named "Marker" when left empty.
    G.Over(32.4, 49.7)
    sim.Click(UI.Window.view, "MiddleButton", sim.cursorX, sim.cursorY, "screen")
    sim.AcceptPopup("")
    sim.Run(1)
    assert [m.name for m in ids(G.MagicMap2DB.UI.markers)] == ["Camp", "Marker"]

    # Its popup: Track, Path to, Rename, Remove.
    actions = ids(UI.Track.Actions(pin.entry))
    assert [a[1] for a in actions] == ["Track", "Path to", "Rename", "Remove"]
    actions[2][2]()
    assert sim.popup.dialog.editBox.text == "Camp"
    sim.AcceptPopup("Base camp")
    sim.Run(1)
    assert ids(G.MagicMap2DB.UI.markers)[0].name == "Base camp"

    # A /reload keeps them.
    db = L.eval("function(t) return t end")(G.MagicMap2DB)
    from fixtures import lua_tools
    L2, sim2, ns2 = boot("MagicMap2DB = " + lua_tools(L).Dump(db))
    L2.execute(SETUP, sim2, ns2)
    assert [e.name for e in ids(ns2.UI.Markers.List())] == ["Base camp", "Marker"]

    # Removed: gone, the other kept by its key.
    ids(UI.Track.Actions(pool[pool.at["marker:1"]].entry))[3][2]()
    sim.Run(1)
    assert [m.id for m in ids(G.MagicMap2DB.UI.markers)] == [2]
    assert pool.at["marker:2"] is not None
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_fade():
    L, sim, ns, G = client()
    UI = ns.UI
    frame = UI.Window.frame
    alpha = lambda: sim.state[frame].alpha  # noqa: E731
    sim.player.speed = 7
    sim.Run(2)
    assert alpha() == 1 and ns.Game.obs is not None  # (off by default)
    UI.Feel.Set("fade.on", True)
    sim.cursorX, sim.cursorY = 5, 5  # (off the map)
    sim.Run(2)
    assert abs(alpha() - 0.5) < 1e-6 and abs(UI.View().window.alpha - 0.5) < 1e-6
    G.Over(31.95, 49.75)  # pointing at it: whole
    sim.Run(1)
    assert alpha() == 1
    sim.cursorX, sim.cursorY = 5, 5
    sim.Run(1)
    assert abs(alpha() - 0.5) < 1e-6
    sim.player.speed = 0  # standing: whole
    sim.Run(1)
    assert alpha() == 1
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_zone_facts():
    L, sim, ns, G = client(big=True, zoom=60)
    UI, Atlas = ns.UI, ns.Atlas
    assert Atlas.Fishing(1429) == (1, None) and Atlas.Fishing(1434) == (130, 205) and Atlas.ExploreAchievements()[1429]
    UI.Feel.Set("labels.fishing", True)
    sim.Run(1.5)
    texts = {sim.state[fs].text for fs in ids(UI.Labels.front.pools.label)[: UI.Labels.front.pools.label.n]} \
        if UI.Labels.front.pools.label else set()
    assert "Fishing 1" in texts, texts
    UI.Feel.Set("labels.levels", True)
    sim.Run(1.5)
    texts = {sim.state[fs].text for fs in ids(UI.Labels.front.pools.label)[: UI.Labels.front.pools.label.n]}
    assert any(t.startswith("Level ") and t.endswith(", fishing 1") for t in texts), [t for t in texts if "Level" in t or "Fish" in t]

    # The title over the map, on hover (Settings > Header: Zone facts, there by default): the zone under
    # the cursor, Duskwood, asks fishing 55; its Explore achievement as Game hands it over. Not in the right-click.
    L.execute("""local ns = ... ns.Game.Part("legacy", function() return { [1431] = { 3, 7 } } end)""", ns)
    sim.Run(0.5)
    G.Over(34.6, 51.9)
    sim.Run(0.5)
    title, sub = (sim.state[x].text for x in (UI.Title.title, UI.Title.subtitle))
    assert "Duskwood" in title + sub and "Fishing 55" in sub and "Explored 3/7" in sub, (title, sub)
    titles = [e.text for e in (menu_items(sim, ns, G, 34.6, 51.9) and sim.menu["items"].values()) if e.kind == "title"]
    assert not any("Fishing" in t or "Explored" in t for t in titles), titles
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_party_dots():
    """Party dots: none of ours while Blizzard's Minimap is seen over the small map (its own blips are there: two dots a
    few px apart, else); on the big map, a level under the turn-ins, over every other pin."""
    L, sim, ns, G = client()
    S, UI = sim.state, ns.UI
    L.execute("""Put("group", { { key = "Player-1-00000002", kind = "group", name = "Ally", class = "MAGE", level = 12,
        live = true, pos = { inst = 0, col = 32.0, row = 49.8 } } })
        Overlaid = false
        NS.Game.Part("minimap", function(obs) local m = obs.minimap; m.overlaid = Overlaid; return m end)""")
    sim.Step()
    dot = UI.Group.dots[1]
    assert S[dot].shown
    G.Overlaid = True
    sim.Step()
    assert not S[dot].shown
    G.Overlaid = False
    sim.Press("M")
    sim.Run(1)
    view = UI.Window.view
    level = S[view].level + UI.TurnIns.level - 1 + 2
    assert S[dot].shown and S[UI.Group.dots[1].GetParent(UI.Group.dots[1])].level == level
    assert level < S[view].level + UI.TurnIns.level + 2  # (the turn-ins' pins over it)
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_harbours_never_grouped():
    """A harbour's pier stands alone, never in a group's pill: in sight at every zoom with grouping on."""
    L, sim, ns, G = client(big=True)
    UI = ns.UI
    UI.saved.cluster = True
    UI.Feel.Set("pins.pier.show", True)
    UI.Menus.ShowMap(0)
    sim.Run(1)
    menethil = next(p for p in ids(ns.Atlas.Piers(0)) if p.name == "Menethil Harbor")
    for z in (200, 50, 25, 12):
        UI.Motion.SetZoom(z)
        sim.Run(1.5)
        p = UI.Places.front.pools.pin
        assert p.at[f"pier:{menethil.id}"] is not None and p.at[f"pier:{menethil.id}"] <= p.n, z
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def test_offer_kinds():
    """Quests to pick up as Blizzard's world map draws them (QuestOfferDataProvider.lua): a campaign's banner, a
    repeatable's blue; a dungeon's or raid's quest wears the quest log's dungeon or raid icon in its corner (its tag);
    their tooltip line says so. Settings > Quests: Icons by kind off, the plain mark; Dungeon badge off, none."""
    L, sim, ns, G = boot_offers()
    S, UI = sim.state, ns.UI

    def pin(q):
        p = UI.Offers.front.pools.pin
        i = p.at[f"quest:{q}"]
        return p[i] if i is not None and i <= p.n else None
    camp, dung, plain = pin(901), pin(902), pin(70)
    assert S[camp.icon].atlas == "Quest-Campaign-Available" and S[plain.icon].atlas != S[camp.icon].atlas  # (the plain "!")
    assert S[dung.icon].atlas == "UI-QuestPoiRecurring-QuestBang"
    assert S[dung.badge].atlas == "questlog-questtypeicon-dungeon" and S[dung.badge].shown
    assert not (plain.badge and S[plain.badge].shown)
    assert dung.entry.text == "Dungeon quest" and camp.entry.text == "Campaign quest"
    UI.Feel.Set("offers.byKind", False)
    sim.Run(0.5)
    assert S[pin(901).icon].texture == S[pin(70).icon].texture and S[pin(902).badge].shown  # (both the plain mark)
    UI.Feel.Set("offers.badges", False)
    sim.Run(0.5)
    assert not S[pin(902).badge].shown
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))


def boot_offers():
    """Elwynn's offers and two more: a campaign quest, and a repeatable one for a dungeon."""
    L, sim, ns = boot()
    G = L.globals()
    L.execute("""local Sim = ...
        local e = Sim.offers[1429]
        e[#e + 1] = { questID = 901, questName = "The Story", questLineName = "", questLineID = 2, x = 0.4, y = 0.6,
            isHidden = false, inProgress = false, startMapID = 1429 }
        e[#e + 1] = { questID = 902, questName = "Into the Mines", questLineName = "", questLineID = 3, x = 0.5, y = 0.6,
            isHidden = false, inProgress = false, startMapID = 1429 }
        Sim.offerClasses[901], Sim.offerClasses[902] = Enum.QuestClassification.Campaign, Enum.QuestClassification.Recurring
        Sim.offerTags[902] = Enum.QuestTag.Dungeon""", sim)
    sim.Slash("/mm toggle")
    sim.Run(1.5)
    sim.Press("M")
    sim.Run(2)
    return L, sim, ns, G


def test_questie_shift():
    """Shift over a Questie icon on our map draws its tooltip again (its "Hold Shift" details), as Questie does itself
    only over Blizzard's maps; not for a tooltip that isn't a hosted icon's."""
    L, sim, ns, G = client(big=True)
    q = L.execute("""local sim = ...
        local q = sim.LoadQuestie()
        sim.FireEvent("ADDON_LOADED", "Questie")
        local icon = sim.QuestieIcon({ Type = "available", Id = 4242 })
        q:AddWorldMapIconMap(Questie, icon, 1429, 0.45, 0.6, HBD_PINS_WORLDMAP_SHOW_WORLD)
        Icon = icon
        return q""", sim)
    sim.Run(3)
    L.execute("""local tip = GameTooltip
        Rebuilds = 0
        tip._owner = Icon
        tip._Rebuild = function(self) Rebuilds = Rebuilds + 1; self:AddLine("rebuilt") end
        tip:SetOwner(Icon, "ANCHOR_CURSOR")
        tip:AddLine("Brother Crowley")
        tip:Show()""")
    sim.FireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    sim.Step()
    assert G.Rebuilds == 1 and sim.state[G.GameTooltip].shown
    sim.FireEvent("MODIFIER_STATE_CHANGED", "LCTRL", 1)
    sim.Step()
    assert G.Rebuilds == 1
    L.execute("GameTooltip._owner = UIParent")  # (not a hosted icon's: left alone)
    sim.FireEvent("MODIFIER_STATE_CHANGED", "RSHIFT", 0)
    sim.Step()
    assert G.Rebuilds == 1 and q is not None
    assert not errors(sim, ns), "\n\n".join(errors(sim, ns))
