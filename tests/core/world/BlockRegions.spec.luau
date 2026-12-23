--!strict
-- Rodustry: original file (GPL-3.0).
-- What every block of the game finds in the sprite manifest: the regions its fields, its drawer and its parts have after
-- loadIcon and load, its icons, the regions it wants outlined, and what drawPlan draws of a plan, against upstream's by
-- blockregions.json (tools/extract/VectorsView.java). A block whose class has a method of its own that isn't ported yet
-- must say so.
local assert = require("../../assert")
local keep = require("../../keep")
local BuildPlan = require("../../../src/core/entities/units/BuildPlan")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local drawn = require("../../drawn")
local json = require("../../../tools/json")
local Num = require("../../../src/core/java/Num")
local Seq = require("../../../src/core/arc/struct/Seq")
local Sprites = require("../../../src/view/Sprites")
local Tile = require("../../../src/core/world/Tile")
local Tiles = require("../../../src/core/world/Tiles")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")

local f32 = Num.f32

local regionsDiffer: (any, any, string) -> string?

-- A region, by its name in the atlas, or for a piece of one, by its texture's. A missing one is "error".
local function regionDiffers(got: any, want: string, path: string): string?
	local name = if got == nil then "nil" else got.name or got.texture and got.texture.name or tostring(got)
	return if name ~= want then `{path} is {name}, Java's {want}` else nil
end

local function listDiffers(got: any, want: { any }, length: number, path: string): string?
	if type(got) ~= "table" or #got ~= length then
		return `{path} has {if type(got) == "table" then #got else "no"} regions, Java's {length}`
	end
	for i = 1, length do
		-- The vector leaves out a list's last ones where they are all the same.
		local wanted = want[math.min(i, #want)]
		local why = if type(wanted) == "table"
			then listDiffers(got[i], wanted, #wanted, `{path}[{i - 1}]`)
			else regionDiffers(got[i], wanted, `{path}[{i - 1}]`)
		if why ~= nil then
			return why
		end
	end
	return nil
end

local function heldDiffer(got: any, want: { any }, path: string): string?
	local held: { any } = {}
	if Seq.instanceOf(got) then
		for i = 0, got.size - 1 do
			held[i + 1] = got:get(i)
		end
	elseif type(got) == "table" and getmetatable(got) == nil then
		held = got
	elseif got ~= nil then
		held = { got }
	end
	if #held ~= #want then
		return `{path} holds {#held}, Java's {#want}`
	end
	for i, inner in want do
		local why = regionsDiffer(held[i], inner, `{path}[{i - 1}]`)
		if why ~= nil then
			return why
		end
	end
	return nil
end

function regionsDiffer(object: any, want: any, path: string): string?
	local names = {}
	for name in want do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local wanted: any = want[name]
		-- ShockMine's own teamRegion hides Block's in Java. Here it is teamTopRegion.
		local field = name
		if want["teamRegion@Block"] ~= nil and name == "teamRegion" then
			field = "teamTopRegion"
		elseif name == "teamRegion@Block" then
			field = "teamRegion"
		end
		local got, at = object[field], `{path}.{name}`
		local why: string?
		if type(wanted) == "string" then
			why = regionDiffers(got, wanted, at)
		elseif wanted.holds then
			why = heldDiffer(got, wanted.holds, at)
		elseif wanted.list then
			why = listDiffers(got, wanted.list, wanted.length, at)
		elseif wanted.ammo then
			local count = 0
			for ammo, parts in wanted.ammo do
				count += 1
				local content = Vars.content:item(ammo) or Vars.content:liquid(ammo)
				why = why or heldDiffer(got:get(content), parts, `{at}.{ammo}`)
			end
			why = why or if got.size ~= count then `{at} has {got.size}, Java's {count}` else nil
		else
			why = listDiffers(got, wanted, #wanted, at)
		end
		if why ~= nil then
			return why
		end
	end
	return nil
end

return keep({}, {
	["every block finds the regions Java's does, and draws its plan as Java's does"] = function()
		Vars.init()
		Vars.content:createBaseContent()
		Vars.content:init()
		local list = drawn.setupRenderer()
		local globalTime, world = Time.globalTime, Vars.world
		-- The world VectorsView.java has by then, which a drill's plan looks for ore in: grass and sand by turns.
		local ground = World.new()
		Vars.world = ground
		ground.tiles = Tiles.new(20, 20)
		for x = 0, 19 do
			for y = 0, 19 do
				local floor = Vars.content:block(if x % 2 == 0 then "grass" else "sand-floor")
				local air = Vars.content:block("air")
				ground.tiles:set(x, y, Tile.new(x, y, floor, air, air))
			end
		end
		Time.globalTime = 37.5
		Core.atlas = Sprites.atlas()
		local failures: { string }, waiting: { [string]: number } = {}, { load = 0, icons = 0, plan = 0 }
		local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/blockregions.json"))
		for _, entry in vectors do
			local block: any = Vars.content:block(entry.name)
			-- Runs a step, unless it says it isn't ported.
			local function step(kind: string, body: () -> string?): boolean
				local ok, why: any = pcall(body)
				if not ok and string.find(tostring(why), "not yet ported", 1, true) then
					waiting[kind] += 1
				elseif why ~= nil then
					table.insert(failures, `{entry.name} {kind}: {why}`)
				end
				return ok
			end
			local loaded = step("load", function()
				block:loadIcon()
				block:load()
				return nil
			end)
			if loaded then
				step("icons", function(): string?
					-- In upstream's order: a turret's drawer makes its icons anew once it has outlined.
					local outlined = Seq.new()
					block:getRegionsToOutline(outlined)
					return listDiffers(block:getGeneratedIcons(), entry.icons, #entry.icons, "icons")
						or listDiffers(outlined:toArray(), entry.outlined, #entry.outlined, "outlined")
						or regionsDiffer(block, entry.regions, "")
						or if drawn.near(block.lightClipSize, entry.lightClipSize)
								and block.emitLight == entry.emitLight
							then nil
							else `light {block.lightClipSize} {block.emitLight}`
				end)
			end
			if loaded and entry.plan[5] ~= nil and type(entry.plan[5]) == "table" then
				step("plan", function(): string?
					local x, y, rotation, scale = table.unpack(entry.plan, 1, 4)
					local plan = BuildPlan.new(x, y, rotation, block)
					plan.animScale = f32(scale)
					list:begin()
					Draw.z(30)
					local scl = Draw.sclField
					local ok, why = pcall(function()
						block:drawPlan(plan, Seq.new(), true)
						block:drawPlan(plan, Seq.new(), false, 0.5)
					end)
					Draw.reset()
					-- A drawPlan that throws leaves the scale of the plan.
					Draw.sclField = scl
					list:finish()
					if not ok then
						error(why, 0)
					end
					return drawn.difference(list, entry.plan[5])
				end)
			end
		end
		Draw.z(0)
		Time.globalTime, Vars.world = globalTime, world
		drawn.teardownRenderer()
		assert.equal(
			#failures,
			0,
			`{#failures} of {#vectors} differ:\n{table.concat(failures, "\n", 1, math.min(#failures, 60))}`
		)
		-- 0 once the block classes' own load, icons and drawPlanRegion are ported.
		assert.equal(waiting, { load = 1, icons = 0, plan = 0 }, "the blocks that wait for a method of their class")
	end,
})
