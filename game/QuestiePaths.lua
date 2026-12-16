-- Questie draws patrols outside HereBeDragons. Its world points are west, north in yards.
-- Use the camera socket even on the big map: it follows every pan and zoom, and the window
-- clips its children to the visible map instead of Blizzard's minimap radius.
local _, ns = ...
local Game, Atlas = ns.Game, ns.Atlas
local routes, pool = {}, {}
local layer, refresh, big, inst, zoom
local nextScan
local REFRESH = 0.1 -- Questie can change visibility and highlighting without moving an icon
local PAD = 64 -- pixels beyond the viewport to keep while panning between refreshes

local function Recycle(entry)
	for _, line in ipairs(entry.lines) do
		line:Hide()
		pool[#pool + 1] = line
	end
	wipe(entry.lines)
	entry.zoom = nil
end

local function Release(route, entry)
	Recycle(entry)
	routes[route] = nil
end

local function Draw(entry, s, color, width)
	local z, lines = s.zoom, entry.lines
	local ax, ay
	for i, point in ipairs(entry.path.world) do
		local col, row = Atlas.WorldToTile(point.y, point.x)
		local x, y = col * z, -row * z
		if i > 1 then
			local line = lines[i - 1]
			if not line then
				line = table.remove(pool) or layer:CreateLine(nil, "ARTWORK")
				lines[i - 1] = line
				line:Show()
			end
			if entry.zoom ~= z then
				line:SetStartPoint("TOPLEFT", layer, ax, ay)
				line:SetEndPoint("TOPLEFT", layer, x, y)
			end
			if color then
				line:SetThickness(width)
				line:SetColorTexture(color[1], color[2], color[3], entry.a)
			end
		end
		ax, ay = x, y
	end
	entry.zoom = z
end

-- Bounds include segments crossing the window with both endpoints outside it.
local function Collect(api, s, opacity, only, untracked)
	local north, west = Atlas.TileToWorld(s.cx, s.cy)
	local scale = Atlas.TILE_YARDS / s.zoom -- /: never 0 (camera zoom is positive)
	local dx, dy = (s.width * 0.5 + PAD) * scale, (s.height * 0.5 + PAD) * scale
	for _, entry in pairs(routes) do entry.rank = nil end
	for path in pairs(api.paths) do
		local b = path.worldBounds
		if path.instanceId == s.inst and b and b[1] <= west + dx and b[3] >= west - dx
			and b[2] <= north + dy and b[4] >= north - dy then
			local alpha = opacity(path)
			if alpha and alpha > 0 and not untracked(path.owner, only) then
				local entry = routes[path.route]
				if not entry then
					entry = { lines = {} }
					routes[path.route] = entry
				end
				-- One NPC may own several quests. Questie prefers its highlighted copy.
				local rank = alpha + (api.IsHighlighted(path) and 2 or 0)
				if not entry.rank or rank > entry.rank then
					entry.best, entry.rank, entry.alpha = path, rank, alpha
				end
			end
		end
	end
end

local function Style(api, entry, width)
	if entry.path ~= entry.best then
		Recycle(entry)
		entry.path = entry.best
	end
	local c = api.Color(entry.path)
	local alpha = c[4] * entry.alpha
	if entry.zoom and entry.width == width and entry.r == c[1] and entry.g == c[2]
		and entry.b == c[3] and entry.a == alpha then return end
	entry.width, entry.r, entry.g, entry.b, entry.a = width, c[1], c[2], c[3], alpha
	return c
end

function Game.QuestiePaths(view, untracked)
	local modules = type(QuestieLoader) == "table" and rawget(QuestieLoader, "_modules")
	local api = type(modules) == "table" and rawget(modules, "QuestieWaypoints")
	if not Game.minimap.engaged then
		nextScan = nil
	elseif api and api.paths and (not nextScan or GetTime() >= nextScan) and next(api.paths) then
		nextScan = Game.HideQuestiePatrol() and math.huge or GetTime() + 1
	end
	local s = view.sockets.minimap
	local large = view.window.big
	local opacity = api and (large and api.WorldMapAlpha or api.MinimapAlpha)
	if not (s and view.layers["addon:Questie"] and opacity and api.paths and api.Color and api.IsHighlighted
		and not WorldMapFrame:IsShown()) then
		if refresh then
			for route, entry in pairs(routes) do Release(route, entry) end
			refresh = nil
		end
		return
	end
	local now = GetTime()
	local update = not refresh or now >= refresh or big ~= large or inst ~= s.inst
	if update then
		refresh, big, inst = now + REFRESH, large, s.inst
		Collect(api, s, opacity, view.trackedOnly, untracked)
	elseif zoom == s.zoom then
		return -- the socket moves every line together during a pan
	end
	zoom = s.zoom
	local profile = Questie and Questie.db and Questie.db.profile
	local width = profile and profile.waypointWidth or 2
	for route, entry in pairs(routes) do
		if not entry.rank then
			Release(route, entry)
		else
			if not layer then
				layer = CreateFrame("Frame", nil, s.frame)
				layer:SetAllPoints(s.frame)
				layer:SetFrameLevel(s.level - 4) -- just below the world pins
			end
			local color = update and Style(api, entry, width)
			if color or entry.zoom ~= s.zoom then Draw(entry, s, color, width) end
		end
	end
end
