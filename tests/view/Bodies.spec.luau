--!strict
-- Rodustry: original file (GPL-3.0).
-- The body of a unit in a crowd as one sprite (src/view/Bodies): that what a player sees of it is, point by point, what upstream draws, with
-- its weapons drawn back, hurt and hit, that only a crowd has it, and that a unit with more to show draws itself.
local Bodies: any = require("../../src/view/Bodies")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local Team: any = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")
local sheetworld = require("./sheetworld")

type Rig = sheetworld.Rig

local X, Y = sheetworld.X, sheetworld.Y
local world, drawAll, pointOf = sheetworld.world, sheetworld.drawAll, sheetworld.pointOf

-- A crowd of a type, each away from the others.
local function crowd(kind: any, count: number, team: any): { any }
	local units = {}
	for i = 1, count do
		local unit = kind:spawn(team, X + (i - 1) * 40 - 140, Y)
		unit.rotation, unit.hitTime, unit.healTime = 90, 0, 0
		if unit.baseRotation ~= nil then
			unit.baseRotation = 90
		end
		units[i] = unit
	end
	return units
end

local function warm(rig: Rig, units: { any })
	rig.list.pictures.bodies = rig.bodies
	for _ = 1, 40 do
		drawAll(rig, units)
	end
end

local function cellsOf(rig: Rig): { number }
	local list, cells = rig.list, {}
	for i = 0, list.count - 1 do
		local source = list:source(i)
		if source ~= nil and source.name == "\0body" then
			table.insert(cells, i)
		end
	end
	return cells
end

-- What the types of a crowd are, those of a wave first.
local WITH = { "dagger", "mace", "fortress", "nova", "pulsar", "crawler", "atrax" }

return keep({ Core, Vars, Draw }, {
	["a cell looks as upstream draws the body, with its weapons back, hurt and hit"] = function()
		world(function(rig)
			for _, name in WITH do
				local kind = Vars.content:unit(name)
				local units = crowd(kind, Bodies.MANY, Team.crux)
				local before = rig.image.count
				warm(rig, units)
				assert.truthy(rig.bodies.kinds[kind][Team.crux].sheet ~= nil, name)
				assert.truthy(rig.image.count > before, name)
				local image = rig.bodies.kinds[kind][Team.crux].sheet.regions[1].texture
				assert.truthy(image.width <= 1024 and image.height <= 1024, `{image.width} by {image.height}`)
				local unit = units[4]
				local levels = rig.bodies.kinds[kind][Team.crux].levels
				for case, set in
					{
						function() end,
						-- The first weapon all the way back, and the last at its next place.
						function()
							for i, mount in unit.mounts do
								local count = levels[i]
								local far = if i == 1 then 1 elseif count > 1 then 1 / (count - 1) else 0
								mount.recoil = far ^ (1 / mount.weapon.recoilPow)
							end
						end,
						function()
							unit.health = unit.maxHealth * 0.3
						end,
						function()
							unit.hitTime = 0.6
						end,
						-- Healed, which the cell shows in its team's color too.
						function()
							unit.hitTime, unit.healTime = 0, 0.8
						end,
					}
				do
					set()
					drawAll(rig, units)
					local list = rig.list
					-- Only the body, whose cells are among the crowd's.
					local shows: { any } = {}
					for _, i in cellsOf(rig) do
						local x = list:rect(i)
						if math.abs(x - unit.x) < 5 then
							table.insert(shows, i)
						end
					end
					assert.equal(#shows, if case >= 4 then 3 elseif case == 3 then 2 else 1, `{name}, {case}`)
					local function seen(x: number, y: number): (number, number, number, number)
						return pointOf(list, x, y, shows)
					end
					local got = {}
					for dy = -11, 11, 0.75 do
						for dx = -11, 11, 0.75 do
							table.insert(
								got,
								{ dx + 0.125, dy + 0.125, seen(unit.x + dx + 0.125, unit.y + dy + 0.125) }
							)
						end
					end
					-- And the same by upstream's methods alone.
					local was = Core.batch
					Core.batch = list
					list:begin()
					kind:drawOutline(unit)
					kind:drawWeaponOutlines(unit)
					kind:drawUnitBody(unit)
					kind:drawUnitCell(unit)
					kind:drawWeapons(unit)
					list:finish()
					Core.batch = was
					local swayX, swayY = 0, 0
					if unit.components.MechComp then
						local sway = kind:sway(unit, (require("../../src/core/arc/math/geom/Vec2") :: any).new())
						swayX, swayY = sway.x, sway.y
					end
					local off, worst = 0, ""
					for _, one in got do
						local r, g, b, a = pointOf(list, unit.x + one[1] - swayX, unit.y + one[2] - swayY)
						local apart = math.abs(one[6] - a)
						if a > 100 then
							apart = math.max(apart, math.abs(one[3] - r), math.abs(one[4] - g), math.abs(one[5] - b))
						end
						if apart > 6 then
							off += 1
							worst = `{one[1]}, {one[2]}: {one[3]} {one[4]} {one[5]} {one[6]}, not {r} {g} {b} {a}`
						end
					end
					-- A point on the border of two pixels may be of either.
					if off > #got * 0.03 then
						error(`{name}, {case}: {off} of {#got} points. {worst}`, 0)
					end
				end
				for _, one in units do
					one:remove()
				end
			end
		end)
	end,

	["only a crowd of a type and team has cells"] = function()
		world(function(rig)
			local kind = Vars.content:unit("mace")
			local units = crowd(kind, Bodies.MANY, Team.crux)
			local others = crowd(kind, Bodies.MANY - 1, Team.sharded)
			for _, unit in others do
				unit.y += 60
				table.insert(units, unit)
			end
			warm(rig, units)
			assert.equal(#cellsOf(rig), Bodies.MANY, "those of one team")
			assert.equal(rig.image.count, 2, "its body and its legs")
			assert.equal(rig.bodies.kinds[kind][Team.sharded].sheet, nil)
			local function shows(count: number): number
				local some = table.move(units, 1, count, 1, {})
				for _ = 1, 3 do
					drawAll(rig, some)
				end
				return #cellsOf(rig)
			end
			assert.equal(shows(Bodies.FEW), Bodies.FEW, "they keep it for a while")
			assert.equal(shows(Bodies.FEW - 1), 0)
			assert.equal(shows(Bodies.MANY - 1), 0, "and don't have it again at once")
			assert.equal(shows(Bodies.MANY), Bodies.MANY)
		end)
	end,

	["a unit with more to show draws itself, and is right when it comes back to its picture"] = function()
		world(function(rig)
			local kind = Vars.content:unit("nova")
			local units = crowd(kind, Bodies.MANY + 1, Team.crux)
			warm(rig, units)
			local all = #units
			assert.equal(#cellsOf(rig), all)
			local unit = units[1]
			assert.equal(unit.pictured, nil)
			for case, set in
				{
					drowns = { "drownTime", 0.4, 0 },
					["is shielded"] = { "shieldAlpha", 1, 0 },
					flies = { "elevation", 1, 0 },
				}
			do
				unit[set[1]] = set[2]
				drawAll(rig, units)
				assert.equal(#cellsOf(rig), all - 1, case)
				unit[set[1]] = set[3]
				drawAll(rig, units)
				assert.equal(#cellsOf(rig), all, case)
			end
			-- Few are left, of which one was hit and drew its weapons back meanwhile.
			unit.mounts[1].recoil = 0.7
			local few = { unit }
			for _ = 1, 5 do
				drawAll(rig, few)
			end
			assert.equal(#cellsOf(rig), 0)
			local list, x = rig.list, nil
			local weapon = unit.mounts[1].weapon.region.texture
			for i = 0, list.count - 1 do
				local source = list:source(i)
				if list:kind(i) == list.PICTURE then
					for n = 0, source.count - 1 do
						if source:source(n) == weapon then
							x = true
						end
					end
				end
			end
			assert.equal(x, true, "its picture has its weapon")
		end)
	end,

	["a sheet is made again when its type or its team changes, and gives back what it had"] = function()
		world(function(rig)
			local kind = Vars.content:unit("dagger")
			local units = crowd(kind, Bodies.MANY, Team.crux)
			-- Its legs have a sheet of the same pixels.
			rig.list.pictures.strides = nil
			warm(rig, units)
			assert.equal(rig.image.count, 1)
			local had = rig.bodies.sheets.pixels
			local count = 1
			local weapon = kind.weapons:get(0)
			local color = Team.crux.color:cpy()
			for name, change in
				{
					weapon = function()
						weapon.x += 1
					end,
					recoil = function()
						weapon.recoil += 0.25
					end,
					team = function()
						Team.crux.color.r *= 0.5
					end,
				} :: { [string]: () -> () }
			do
				local x, recoil = weapon.x, weapon.recoil
				change()
				drawAll(rig, units)
				assert.equal(#cellsOf(rig), 0, `{name}: none of the old one`)
				warm(rig, units)
				count += 1
				assert.equal(rig.image.count, count, name)
				assert.equal(#cellsOf(rig), Bodies.MANY, name)
				assert.equal(rig.bodies.sheets.pixels, rig.image.width * rig.image.height, name)
				weapon.x, weapon.recoil = x, recoil
				Team.crux.color:set(color)
				warm(rig, units)
				count += 1
				assert.equal(rig.image.count, count, name)
			end
			assert.equal(rig.bodies.sheets.pixels, had)
		end)
	end,

	["without the pixels of a sprite a crowd keeps its pictures"] = function()
		world(function(rig)
			rig.readable = false
			local units = crowd(Vars.content:unit("dagger"), Bodies.MANY, Team.crux)
			warm(rig, units)
			assert.equal(#cellsOf(rig), 0)
			assert.equal(rig.image.count, 0)
			assert.truthy(units[1].pictured ~= nil)
		end)
	end,
})
