--!strict
-- Rodustry: original file (GPL-3.0).
-- What buildings drew, kept (src/view/Stands.luau), against the same buildings that draw themselves in every frame: BlockRenderer.drawBlocks
-- draws every block of the content both ways, through the same changes, and the same has to be seen (bothways.luau).
local BlockRenderer: any = require("../../src/core/graphics/BlockRenderer")
local Core: any = require("../../src/core/arc/Core")
local Draw: any = require("../../src/core/arc/graphics/g2d/Draw")
local DrawList: any = require("../../src/view/DrawList")
local DrawPart: any = require("../../src/core/entities/part/DrawPart")
local Fonts: any = require("../../src/core/ui/Fonts")
local Lod: any = require("../../src/core/graphics/Lod")
local Mathf: any = require("../../src/core/arc/math/Mathf")
local Rand = require("../../src/core/arc/math/Rand")
local Renderer: any = require("../../src/core/core/Renderer")
local Seq: any = require("../../src/core/arc/struct/Seq")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local bothways = require("./bothways")
local gamefonts = require("../gamefonts")
local keep = require("../keep")

type Rigs = bothways.Rigs

-- The middle of the picture, in tiles.
local TX, TY = bothways.X // 8, bothways.Y // 8

-- Draws buildings every way, from the same state: how the kept ones differ, or nil.
local function drawAll(rigs: Rigs, builds: { any }): string?
	local tiles = Seq.new()
	for _, build in builds do
		tiles:add(build.tile)
	end
	local none = Seq.new()
	local blocks: any = setmetatable({
		drawDestroyed = function() end,
		chunksToDraw = none,
		tileview = tiles,
		tileExtraCachedView = none,
		tileWithConsumerView = none,
		lightview = none,
	}, BlockRenderer)
	local function draw()
		-- A flame's size is a random one.
		Mathf.rand:setSeed(1)
		Draw.reset()
		blocks:drawBlocks()
	end
	bothways.frame(rigs.plain, draw)
	for n, kept in rigs.kept do
		for _, build in builds do
			-- Each has its own notes.
			build.pictured = rigs.notes[n][build]
		end
		bothways.frame(kept, draw)
		for _, build in builds do
			rigs.notes[n][build] = build.pictured
		end
		local why = bothways.differ(rigs.plain, kept)
		if why ~= nil then
			return why
		end
	end
	return nil
end

local function put(block: any, x: number, y: number, team: any?): any
	local tile = Vars.world:tile(x, y)
	tile:setBlock(block, team or Team.sharded, 0)
	local build = tile.build
	build.wasVisible = true
	return build
end

local function isKept(build: any): boolean
	return build.pictured ~= nil and build.pictured.pictures ~= nil
end

-- What may happen to a building from one frame to the next.
local function changesOf(build: any, rand: any): { [string]: () -> () }
	local block = build.block
	local changes: { [string]: () -> () } = {
		health = function()
			build.health = build.maxHealth * rand:random(0.1, 1)
		end,
		team = function()
			build.team = if build.team == Team.sharded then Team.crux else Team.sharded
		end,
	}
	local function number(field: string, most: number)
		if type(build[field]) == "number" then
			changes[field] = function()
				build[field] = rand:random(most)
			end
		end
	end
	number("rotationField", 360)
	number("heat", 1)
	number("curRecoil", 1)
	number("charge", 1)
	number("shootWarmup", 1)
	number("reloadCounter", block.reload or 1)
	number("warmupField", 1)
	number("totalProgress", 100)
	if build.recoilOffset ~= nil then
		changes.recoilX = function()
			build.recoilOffset.x = rand:range(3)
		end
		changes.recoilY = function()
			build.recoilOffset.y = rand:range(3)
		end
	end
	if build.curRecoils ~= nil then
		changes.curRecoils = function()
			build.curRecoils[rand:randomInt(1, #build.curRecoils)] = rand:random(1)
		end
	end
	if build.liquids ~= nil then
		for _, name in { "water", "cryofluid" } do
			changes[name] = function()
				local liquid = Vars.content:liquid(name)
				build.liquids:clear()
				build.liquids:add(liquid, rand:random(1, block.liquidCapacity))
			end
		end
	end
	if block.ammoTypes ~= nil and build.ammo ~= nil and type(build.handleItem) == "function" then
		for _, item in block.ammoTypes:keys():toSeq() do
			if item.getContentType ~= nil and Vars.content:item(item.name) == item then
				changes[`ammo {item.name}`] = function()
					build.ammo:clear()
					build:handleItem(nil, item)
				end
			end
		end
	end
	return changes
end

return keep({ Core, Vars, DrawList, Draw, Fonts, Lod, Renderer }, {
	["every block of the content looks the same kept and drawn, whatever becomes of it"] = function()
		bothways.world(function(rigs)
			local rand: any = Rand.new(7)
			local drawn, kept = 0, {}
			-- The game loads these with its first picture.
			Renderer.loadFluidFrames(Vars.renderer)
			Fonts.outline = gamefonts.font("outline", gamefonts.world())
			local failed = {}
			for _, block in Vars.content:blocks() do
				if not block:hasBuilding() or block.size > 9 or block:isFloor() or block:isOverlay() then
					continue
				end
				local build = put(block, TX, TY)
				drawn += 1
				local changes = changesOf(build, rand)
				local names = {}
				for name in changes do
					table.insert(names, name)
				end
				table.sort(names)
				-- Each after it stood still, and what comes of it for as long.
				table.insert(names, 1, "nothing")
				-- A display makes its buffer when it is drawn first.
				pcall(drawAll, rigs, { build })
				for _, name in names do
					if name ~= "nothing" then
						changes[name]()
					end
					for n = 1, 3 do
						Time.time += 1
						local ok, why = pcall(drawAll, rigs, { build })
						if not ok or why ~= nil then
							table.insert(failed, `{block.name}, {name}, frame {n}: {why}`)
							break
						end
					end
					kept[block.name] = isKept(build)
				end
				build.tile:setBlock(Vars.content:block("air"))
			end
			assert.equal(table.concat(failed, "\n"), "")
			assert.truthy(drawn > 200, `{drawn} blocks`)
			for _, name in
				{
					"duo",
					"hail",
					"lancer",
					"arc",
					"wave",
					"ripple",
					"salvo",
					"cyclone",
					"power-node",
					"power-node-large",
				}
			do
				assert.truthy(kept[name], `{name} is kept`)
			end
		end)
	end,

	["each thing that a turret's drawing reads has it drawn anew by itself"] = function()
		bothways.world(function(rigs)
			local function each(build: any, changes: { { any } })
				for _, change in changes do
					for _ = 1, 3 do
						assert.equal(drawAll(rigs, { build }), nil)
					end
					assert.truthy(isKept(build), `kept before {change[1]}`)
					local before = bothways.look(rigs.plain)
					change[2]()
					for n = 1, 3 do
						local why = drawAll(rigs, { build })
						if why ~= nil then
							error(`{change[1]}, frame {n}: {why}`, 0)
						end
					end
					assert.truthy(before ~= bothways.look(rigs.plain), `{change[1]} is seen`)
				end
			end
			local wave = put(Vars.content:block("wave"), TX, TY)
			local water, cryofluid = Vars.content:liquid("water"), Vars.content:liquid("cryofluid")
			wave.liquids:add(water, 4)
			each(wave, {
				{
					"more of its liquid",
					function()
						wave.liquids:add(water, 5)
					end,
				},
				{
					"as much of another",
					function()
						wave.liquids:clear()
						wave.liquids:add(cryofluid, 9)
					end,
				},
			})
			wave.tile:setBlock(Vars.content:block("air"))

			-- Parts that go by each of what they can go by.
			local duo = put(Vars.content:block("duo"), TX, TY)
			local drawer = duo.block.drawer
			local part = drawer.parts:first()
			local was, moved = part.progress, part.moveY
			part.moveY = 5
			local function by(name: string, field: string, value: number)
				part.progress = DrawPart.PartProgress[name]
				for _, notes in rigs.notes do
					table.clear(notes)
				end
				each(duo, {
					{
						name,
						function()
							duo[field] = value
						end,
					},
				})
			end
			local ok, why = pcall(function()
				duo.heat, duo.charge, duo.reloadCounter, duo.shootWarmup = 0, 0, 0, 0
				by("reload", "reloadCounter", duo.block.reload / 2)
				by("charge", "charge", 0.7)
				by("warmup", "shootWarmup", 0.7)
				by("recoil", "curRecoil", 0.7)
				-- One barrel of two.
				part.progress, part.recoilIndex, duo.curRecoils = DrawPart.PartProgress.recoil, 1, { 0, 0 }
				each(duo, {
					{
						"a barrel's recoil",
						function()
							duo.curRecoils[2] = 0.6
						end,
					},
				})
				local copper, graphite = Vars.content:item("copper"), Vars.content:item("graphite")
				local loaded = copper
				duo.getAmmoContent = function(): any
					return loaded
				end
				drawer.ammoParts:put(graphite, Seq.with(part))
				each(duo, {
					{
						"other ammo",
						function()
							loaded = graphite
						end,
					},
				})
			end)
			drawer.ammoParts:clear()
			part.progress, part.moveY, part.recoilIndex = was, moved, -1
			assert.truthy(ok, tostring(why))
		end)
	end,

	["a part that goes by the clock isn't kept"] = function()
		bothways.world(function(rigs)
			local duo = put(Vars.content:block("duo"), TX, TY)
			local part = duo.block.drawer.parts:first()
			local was = part.progress
			part.progress = DrawPart.PartProgress.time
			for _ = 1, 4 do
				Time.time += 0.3
				local ok, why = pcall(drawAll, rigs, { duo })
				if not ok or why ~= nil then
					part.progress = was
					error(why, 0)
				end
			end
			part.progress = was
			assert.equal(duo.pictured, nil)
		end)
	end,

	["a node's lasers go where its links are, in the color of its graph"] = function()
		bothways.world(function(rigs)
			local node = Vars.content:block("power-node")
			local builds = {
				put(node, TX, TY),
				put(node, TX + 5, TY),
				put(node, TX, TY + 4),
				put(node, TX - 4, TY),
				put(node, TX + 3, TY + 3),
			}
			local function check(what: string, change: () -> ())
				for _ = 1, 3 do
					Time.time += 1
					assert.equal(drawAll(rigs, builds), nil)
				end
				for _, build in builds do
					assert.truthy(isKept(build), `kept before {what}`)
				end
				change()
				for n = 1, 3 do
					Time.time += 1
					local why = drawAll(rigs, builds)
					if why ~= nil then
						error(`{what}, frame {n}: {why}`, 0)
					end
				end
			end
			local satisfaction = 1
			for _, build in builds do
				build.power.graph = setmetatable({
					getSatisfaction = function(): number
						return satisfaction
					end,
				}, { __index = build.power.graph })
			end
			local function link(a: any, b: any)
				a.power.links:add(b:pos())
				b.power.links:add(a:pos())
			end
			local sprites = #bothways.seen(rigs.plain)
			check("a link", function()
				link(builds[2], builds[1])
			end)
			check("another", function()
				link(builds[3], builds[1])
			end)
			assert.truthy(#bothways.seen(rigs.plain) > sprites, "lasers are seen")
			check("one in place of another", function()
				builds[3].power.links:clear()
				builds[3].power.links:add(builds[4]:pos())
				builds[4].power.links:add(builds[3]:pos())
			end)
			local function only(to: any)
				for _, build in builds do
					build.power.links:removeValue(builds[5]:pos())
				end
				builds[5].power.links:clear()
				link(builds[5], to)
			end
			check("a third", function()
				only(builds[1])
			end)
			check("one beside the last", function()
				only(builds[2])
			end)
			check("the first again", function()
				only(builds[1])
			end)
			check("one above the last", function()
				only(builds[3])
			end)
			check("less power", function()
				satisfaction = 0.2
			end)
			check("the setting", function()
				Renderer.laserOpacity = 0.4
			end)
			check("the zoom", function()
				Lod.alpha1 = 0.5
			end)
			check("the zoom, for larger ones", function()
				Lod.alpha2 = 0.7
			end)
			check("no lasers", function()
				Renderer.laserOpacity = 0
			end)
			check("lasers again", function()
				Renderer.laserOpacity = 1
			end)
			check("a larger one at the end", function()
				builds[4].tile:setBlock(Vars.content:block("air"))
				builds[4] = put(Vars.content:block("power-node-large"), TX - 4, TY)
				builds[4].power.links:add(builds[3]:pos())
			end)
			local battery = put(Vars.content:block("battery"), TX + 5, TY + 4)
			check("a battery", function()
				link(builds[2], battery)
			end)
			check("a larger one there", function()
				local x = battery.x
				battery.tile:setBlock(Vars.content:block("air"))
				battery = put(Vars.content:block("battery-large"), TX + 5, TY + 4)
				battery.power.links:clear()
				builds[2].power.links:removeValue(battery:pos())
				link(builds[2], battery)
				assert.equal(battery.x, x)
			end)
			check("nobody's", function()
				builds[2].team = Team.derelict
			end)
		end)
	end,

	["nothing is kept under light, nor of other sprites or another scale"] = function()
		bothways.world(function(rigs)
			local builds = { put(Vars.content:block("duo"), TX, TY) }
			local function draw(what: string)
				for n = 1, 3 do
					local why = drawAll(rigs, builds)
					if why ~= nil then
						error(`{what}, frame {n}: {why}`, 0)
					end
				end
			end
			draw("as it is")
			assert.truthy(isKept(builds[1]))
			Draw.sclField = 1 / 2
			draw("another scale")
			local block = builds[1].block
			local was = block.drawer.base
			Core.atlas = setmetatable({}, { __index = Core.atlas })
			block.drawer.base = Vars.content:block("copper-wall").region
			local ok, why = pcall(draw, "other sprites")
			block.drawer.base = was
			assert.truthy(ok, tostring(why))
			Vars.state.rules.lighting = true
			assert.equal(drawAll(rigs, builds), nil)
			Vars.state.rules.lighting = false
			assert.equal(builds[1].pictured, nil)
		end)
	end,
})
