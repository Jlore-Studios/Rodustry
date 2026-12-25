--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client shows otherwise than upstream's renderer does and may: each by its name, with why. tools/sight has the plain picture do the
-- same, or the client leave it, so that everything else that differs is seen. With ALL=1 nothing is allowed, with ALL=steps,legs all but those.
local process = require("@lune/process")

local Bodies = require("../../src/view/Bodies") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Strides = require("../../src/view/Strides") :: any
local Vec2 = require("../../src/core/arc/math/geom/Vec2") :: any
local UnitType = require("../../src/core/type/UnitType") :: any

local allowed = {}

allowed.reasons = {
	order = "in one layer a crowd lies by its type's number and its team's, over the units that aren't in one, and not as the group has them: "
		.. "the same from picture to picture (docs/lanes/recipes.md)",
	legs = "what a type's sheet shows of its legs doesn't turn white when it is hit, only the body over them does "
		.. "(src/view/Strides, docs/lanes/crowds.md)",
	steps = "a mech's step has 32 places on its type's sheet, and a weapon that is drawn back in a crowd up to four "
		.. "(src/view/Strides, src/view/Bodies, docs/lanes/crowds.md)",
	shades = "a type's sheet has a mech's legs and its soft shadow in one picture, so in a crowd the legs of one lie over the shadow of the "
		.. "one beside it, where upstream has all legs under all shadows: the slit between two that overlap is a little lighter "
		.. "(src/view/Strides)",
	still = "a sprite nearer than an eighth of a pixel to its place stays where it is (STILL in roblox/client/render/WorldView)",
	insects = "four insects of a type or more have the legs of one that walks straight on, by how far each has walked "
		.. "(src/view/Strides, docs/lanes/crowds.md)",
}

function allowed.is(name: string): boolean
	assert((allowed.reasons :: any)[name] ~= nil, name)
	local all = process.env.ALL
	return all == nil or all ~= "1" and string.find(`,{all},`, `,{name},`, 1, true) == nil
end

-- Has a view put each sprite where it belongs, however near it is.
function allowed.still(view: any)
	if view ~= nil and allowed.is("still") then
		view.sprites.options.still = 0
	end
end

-- Has the insects of a view keep their own legs.
function allowed.insects(view: any)
	if view ~= nil and allowed.is("insects") then
		for _, its in view.strides.kinds do
			if its.insect then
				its.able = false
			end
		end
	end
end

-- Has the legs of mechs that a sheet showed draw themselves as if they weren't hit, and in the middle of the sheet's step. The body over them
-- sways by where the unit really is. Returns what ends that.
function allowed.legs(view: any, legged: { [any]: boolean }): () -> ()
	local white, steps, shades = allowed.is("legs"), allowed.is("steps"), allowed.is("shades")
	local drawMech, softShadow, sway = UnitType.drawMech, UnitType.drawUnitSoftShadow, Vec2.new()
	function UnitType.drawMech(kind: any, unit: any)
		local hit, walked = unit.hitTime, unit.walkTime
		if legged[unit] then
			if white then
				unit.hitTime = 0
			end
			local stride = view.strides.kinds[kind]
			if steps and stride ~= nil then
				local period = stride.period
				local place = math.min(math.floor(walked % period / period * Strides.STEPS), Strides.STEPS - 1)
				unit.walkTime = (place + 0.5) / Strides.STEPS * period
			end
		end
		drawMech(kind, unit)
		if shades and legged[unit] and kind.drawSoftShadow then
			kind:sway(unit, sway)
			softShadow(kind, unit.x + sway.x, unit.y + sway.y, unit.rotation, 1)
		end
		unit.hitTime, unit.walkTime = hit, walked
	end
	function UnitType.drawUnitSoftShadow(kind: any, unit: any, ...: any)
		-- Its legs had it with them.
		if not shades or type(unit) ~= "table" or not legged[unit] or unit.walkTime == nil then
			softShadow(kind, unit, ...)
		end
	end
	return function()
		UnitType.drawMech, UnitType.drawUnitSoftShadow = drawMech, softShadow
	end
end

-- Has a weapon that is drawn back be where the body's sheet has it. Returns what puts it back.
function allowed.steps(view: any, bodied: { [any]: boolean }): () -> ()
	local undo: { () -> () } = {}
	if allowed.is("steps") then
		for _, unit in Groups.unit do
			local ofTeams = view.bodies.kinds[unit.type]
			local body = if ofTeams ~= nil then ofTeams[unit.team] else nil
			if body ~= nil and body.levels ~= nil and bodied[unit] then
				for i, mount in unit.mounts do
					local was, most, pow = mount.recoil, body.levels[i], mount.weapon.recoilPow
					local far = if was > 0 then was ^ pow else 0
					mount.recoil = if most > 1 then (math.floor(far * (most - 1) + 0.5) / (most - 1)) ^ (1 / pow) else 0
					table.insert(undo, function()
						mount.recoil = was
					end)
				end
			end
		end
	end
	return function()
		for _, back in undo do
			back()
		end
	end
end

-- Remembers which units are drawn as a crowd (Pictures.join), and which have the legs of a sheet, those or others (Strides.again), and whose body
-- is one (Bodies.draw).
function allowed.watch(pictures: any, view: any): ({ [any]: boolean }, { [any]: boolean }, { [any]: boolean })
	local joined: { [any]: boolean }, legged: { [any]: boolean }, bodied: { [any]: boolean } = {}, {}, {}
	local join, again, draw = getmetatable(pictures).join, Strides.again, Bodies.draw
	function pictures.join(own: any, list: any, unit: any): boolean
		local is = join(own, list, unit)
		joined[unit], legged[unit], bodied[unit] = is or nil, is or nil, is or nil
		return is
	end
	function view.strides.again(own: any, list: any, unit: any): boolean
		local is = again(own, list, unit)
		legged[unit] = is or nil
		return is
	end
	function view.bodies.draw(own: any, list: any, unit: any, ...: any)
		bodied[unit] = true
		draw(own, list, unit, ...)
	end
	return joined, legged, bodied
end

-- What draws a group (Renderer.drawGroup) as upstream does, but for the order.
function allowed.ordered(joined: { [any]: boolean }): ((group: any, draw: (any) -> ()) -> ())?
	if not allowed.is("order") then
		return nil
	end
	return function(group: any, draw: (any) -> ())
		local crowds, places = {}, {}
		group:draw(function(item: any)
			if joined[item] then
				table.insert(crowds, item)
				places[item] = #crowds
			else
				draw(item)
			end
		end)
		table.sort(crowds, function(a, b)
			if a.type ~= b.type then
				return a.type.id < b.type.id
			elseif a.team ~= b.team then
				return a.team.id < b.team.id
			end
			return places[a] < places[b]
		end)
		for _, unit in crowds do
			draw(unit)
		end
	end
end

return allowed
