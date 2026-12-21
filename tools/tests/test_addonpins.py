"""Questie's current-zone icons and patrol layer on the continuous map."""
from test_addon import boot, errors


def questie():
    lua, sim, ns = boot()
    sim.LoadQuestie()
    sim.FireEvent("ADDON_LOADED", "Questie")
    lua.execute("""
        icon = Sim.QuestieIcon({Type = "objective", Id = 123})
        Sim.questiePins:AddWorldMapIconMap(Questie, icon, 1429, 0.3, 0.55, -1)
    """)
    sim.Slash("/mm toggle")
    sim.Run(2)
    return lua, sim, ns


def test_questie_current_zone():
    lua, sim, ns = questie()
    assert not errors(sim, ns), errors(sim, ns)
    assert lua.eval("function(f) return icon:IsVisible() and icon:GetParent():GetParent() == f end")(ns.UI.Sockets.world.frame)
    lua.execute("""
        mapped = Sim.QuestieIcon({Type = "objective", Id = 234})
        Sim.questiePins:AddWorldMapIconMap(Questie, mapped, 1429, 0.3, 0.55, 0)
    """)
    sim.Press("M")
    sim.Run(1)
    ns.UI.Motion.SetZoom(32)
    sim.Run(2)
    assert not lua.eval("icon:IsVisible()")
    assert lua.eval("mapped:IsVisible()")
    lua.execute("Questie.db = {profile = {hideIconsOnContinents = true}}")
    sim.Run(2)
    assert not lua.eval("mapped:IsVisible()")
    assert not errors(sim, ns)


def test_questie_layout_moves_borrowed_icon():
    """Questie 12.21 lays out the icons on Blizzard's current map: scaled by its canvas, anchored to its layer, while
    the parent stays our holder. The next pass sets it back on our map at scale 1; given back, its scale is its own."""
    lua, sim, ns = questie()
    lua.execute("""
        function where()
            local x, y = icon:GetCenter()
            local _, to = icon:GetPoint(1)
            return x, y, icon:GetScale(), to == icon:GetParent()
        end
        scaled = Sim.QuestieIcon({Type = "objective", Id = 345})
        Sim.questiePins:AddWorldMapIconMap(Questie, scaled, 1429, 0.31, 0.55, -1) -- (placed on Blizzard's map: scaled)
    """)
    x, y, scale, ours = lua.globals().where()
    assert scale == 1 and ours
    lua.execute("""
        WorldMapFrame.mapID = 1429 -- (its map on the icon's zone: Questie lays it out there)
        Sim.questiePins.worldmapProvider.forceUpdate = true
        Sim.questiePins.worldmapProvider:RefreshAllData()
    """)
    sim.Run(1.2)
    assert lua.eval("icon:GetScale() == 1 and select(2, icon:GetPoint(1)) == icon:GetParent()")
    lua.execute("Sim.questiePins.Layout()")
    sim.Run(1.2)
    assert not errors(sim, ns), errors(sim, ns)
    nx, ny, nscale, nours = lua.globals().where()
    assert nscale == 1 and nours
    assert abs(nx - x) < 0.01 and abs(ny - y) < 0.01
    assert lua.eval("icon:IsVisible() and scaled:IsVisible() and scaled:GetScale() == 1")
    sim.Slash("/mm toggle")
    sim.Run(1)
    assert lua.eval("scaled:GetScale()") == 1.6  # (the library's own placement, given back)
    assert not errors(sim, ns), errors(sim, ns)


def test_questie_patrol():
    lua, sim, ns = questie()
    lua.execute(r"""
        overlay = CreateFrame("Frame", nil, Minimap)
        overlay:SetClipsChildren(true)
        overlay:SetAllPoints(Minimap)
        overlay:CreateMaskTexture():SetTexture("Interface\\AddOns\\Questie\\Icons\\minimap-player-mask.tga")
        Questie.db = {profile = {waypointWidth = 3}}
        local function patrol(x)
            return {owner = icon, route = "npc", instanceId = 0,
                worldBounds = {-900, -9500, 900, -9400},
                world = {{x = x, y = -9500}, {x = 900, y = -9400}}}
        end
        a, b = patrol(-900), patrol(0)
        api = {paths = {[a] = true, [b] = true},
            WorldMapAlpha = function() return 1 end,
            MinimapAlpha = function() return mini end,
            Color = function() return {1, 0, 0, 1} end,
            IsHighlighted = function(p) return p == highlight end}
        QuestieLoader._modules.QuestieWaypoints = api
        highlight, mini = a, 0.5
        function lines(socket)
            local n, first = 0
            for _, f in ipairs({socket:GetChildren()}) do
                for _, l in ipairs({f:GetRegions()}) do
                    if l:GetObjectType() == "Line" and l:IsVisible() then
                        n, first = n + 1, l
                    end
                end
            end
            return n, first
        end
    """)
    socket = ns.UI.Sockets.minimap
    lines = lua.globals().lines
    sim.Run(1.2)
    assert not errors(sim, ns), errors(sim, ns)
    count, line = lines(socket.frame)
    assert count == 1 and line.GetThickness(line) == 3
    assert line.GetStartPoint(line)[2] > 32 * socket.zoom
    assert lua.eval("overlay:GetParent() == MagicMapMinimapStandIn")
    lua.execute("highlight = b")
    sim.Run(0.3)
    count, line = lines(socket.frame)
    assert count == 1 and line.GetStartPoint(line)[2] == 32 * socket.zoom
    ns.UI.Motion.SetZoom(180)
    sim.Run(1)
    assert line.GetStartPoint(line)[2] == 32 * socket.zoom
    ns.UI.Feel.Set("addonpins.Questie", False)
    sim.Run(0.3)
    assert lines(socket.frame)[0] == 0
    ns.UI.Feel.Set("addonpins.Questie", True)
    sim.Run(0.3)
    assert lines(socket.frame)[0] == 1
    lua.execute("mini = nil")
    sim.Run(0.3)
    assert lines(socket.frame)[0] == 0
    sim.Press("M")
    sim.Run(2)
    assert lines(socket.frame)[0] == 1
    lua.execute("api.paths = {}")
    sim.Run(0.3)
    assert lines(socket.frame)[0] == 0
    sim.Press("M")
    sim.Run(1)
    sim.Slash("/mm toggle")
    sim.Run(1)
    assert lua.eval("overlay:GetParent() == Minimap")
    assert not errors(sim, ns), errors(sim, ns)


def test_questie_patrol_hover():
    """The cursor over a drawn patrol hovers its NPC through Questie's WaypointHover, as on Blizzard's map; off it, or
    over anything but the map, the hover ends."""
    lua, sim, ns = questie()
    lua.execute(r"""
        Questie.db = {profile = {waypointWidth = 3}}
        path = {owner = icon, route = "npc", instanceId = 0, worldBounds = {-900, -9500, 900, -9400},
            world = {{x = 0, y = -9500}, {x = 900, y = -9400}}}
        QuestieLoader._modules.QuestieWaypoints = {paths = {[path] = true},
            WorldMapAlpha = function() return 1 end, MinimapAlpha = function() return 1 end,
            Color = function() return {1, 0, 0, 1} end, IsHighlighted = function() return false end}
        calls = {}
        QuestieLoader._modules.WaypointHover = {Radius = function() return 3 / 2 + 1 end,
            Set = function(on, p, owner) calls[#calls + 1] = {on = on, path = p, owner = owner} end}
        -- The screen point a fraction t along the drawn line, and off it by `off` px.
        function along(s, t, off)
            for _, f in ipairs({s:GetChildren()}) do
                for _, l in ipairs({f:GetRegions()}) do
                    if l:GetObjectType() == "Line" and l:IsVisible() then
                        local _, _, ax, ay = l:GetStartPoint()
                        local _, _, bx, by = l:GetEndPoint()
                        local k = s:GetEffectiveScale()
                        return (s:GetLeft() + ax + t * (bx - ax)) * k, (s:GetTop() + ay + t * (by - ay) + off) * k
                    end
                end
            end
        end
    """)
    sim.Run(1.2)
    assert not errors(sim, ns), errors(sim, ns)
    g = lua.globals()
    socket = ns.UI.Sockets.minimap.frame
    x, y = g.along(socket, 0.02, 0)
    g.Sim.cursorX, g.Sim.cursorY = x, y
    sim.Run(0.2)
    assert lua.eval("#calls == 1 and calls[1].on == 'map' and calls[1].path == path and calls[1].owner == icon")
    x, y = g.along(socket, 0.02, 40)
    g.Sim.cursorX, g.Sim.cursorY = x, y
    sim.Run(0.2)
    assert lua.eval("#calls == 2 and calls[2].path == nil")
    x, y = g.along(socket, 0.02, 0)
    g.Sim.cursorX, g.Sim.cursorY = x, y
    sim.Run(0.2)
    ns.UI.Feel.Set("addonpins.Questie", False)
    sim.Run(0.3)
    assert lua.eval("#calls == 4 and calls[4].path == nil")
    assert not errors(sim, ns), errors(sim, ns)
