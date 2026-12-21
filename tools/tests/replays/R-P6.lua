-- P6: where time went was invisible. CONTAINED: every script on a frame the addon made is a
-- Runtime.Wrap closure (timed per name, isolated), after the map and every /mm command. The scripts a frame type
-- or template brings (the client's: a DropdownButton's OnMouseDown) aren't the addon's (Sim.Intrinsic), nor are a
-- library's own (.framesui/: FramesUI's), which call the addon's callbacks: those are Runtime.Wrap closures (ui/Kit.lua).
local T = ...
local function Library(fn) return debug.getinfo(fn, "S").source:find("/.framesui/", 1, true) ~= nil end
local sim, ns = T.Shown()
local names = {}
for _, name in ipairs(ns.Game.commands) do names[#names + 1] = name end
for _, name in ipairs(names) do
	if name ~= "map" then
		sim.Slash("/mm " .. name)
		sim.Step()
	end
end
local all, frames, unwrapped = sim.Frames(), 0, {}
for i = T.simFrames + 1, #all do
	local f = all[i]
	frames = frames + 1
	for script, s in pairs(sim.state[f].scripts) do
		local fns = { s.main }
		for _, h in pairs(s.hooks) do fns[#fns + 1] = h end
		for _, fn in pairs(fns) do
			if not ns.Runtime.Wrapped(fn) and not sim.Intrinsic(fn) and not Library(fn) then
				unwrapped[#unwrapped + 1] = (sim.state[f].name or sim.state[f].type) .. ":" .. script
			end
		end
	end
end
T.Print("P6: %d addon frames checked", frames)
assert(frames > 5 and #unwrapped == 0, table.concat(unwrapped, ", "))
assert(#T.Errors(sim, ns) == 0)
