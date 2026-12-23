--!strict
-- Rodustry: original file (GPL-3.0).
-- Schematics (src/core/game/Schematic.luau, Schematics.luau, content/Loadouts.luau) against Java's: what upstream
-- writes and reads, turns, plans, takes from a world and places in one, and what its list of files does, from
-- data/upstream/vectors/liquids-schematics.json (tools/extract/VectorsLiquidsSchematics.java says how each is laid out).

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local listeners = require("../../../tools/listeners")
local Base64Coder = require("../../../src/core/arc/util/serialization/Base64Coder")
local Blocks: any = require("../../../src/core/content/Blocks")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ConstructBlock: any = require("../../../src/core/world/blocks/ConstructBlock")
local ContentType: any = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local Fi = require("../../../src/core/arc/files/Fi")
local FileSystem = require("../../../src/core/java/FileSystem")
local Groups = require("../../../src/core/gen/Groups")
local ItemSeq = require("../../../src/core/type/ItemSeq")
local JavaArray = require("../../../src/core/java/JavaArray")
local JavaNumber = require("../../../src/core/java/JavaNumber")
local Loadouts = require("../../../src/core/content/Loadouts")
local Log = require("../../../src/core/arc/util/Log")
local Num = require("../../../src/core/java/Num")
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local PowerNode: any = require("../../../src/core/world/blocks/power/PowerNode")
local Schematic = require("../../../src/core/game/Schematic")
local Schematics = require("../../../src/core/game/Schematics")
local SectorPresets = require("../../../src/core/content/SectorPresets")
local Seq = require("../../../src/core/arc/struct/Seq")
local Settings = require("../../../src/core/arc/Settings")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local Team = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local Universe: any = require("../../../src/core/game/Universe")
local Vars: any = require("../../../src/core/Vars")

-- What null is in the vectors, so that a list with one in it has no hole.
local NULL = "null"
local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-schematics.json"), { null = NULL })

local services: any = json.decode(fs.readFile("data/upstream/vectors/liquids-services.json"), { null = NULL })

local function block(name: string): any
	return Vars.content:block(name)
end

-- Whether two values from the vectors are the same, all the way down; if not, it says where they part.
local function same(actual: any, expected: any, label: string?)
	local at = label or "value"
	if type(actual) ~= "table" or type(expected) ~= "table" then
		assert.equal(actual, expected, at)
		return
	end
	for i = 1, math.max(#actual, #expected) do
		same(actual[i], expected[i], `{at}, {i}`)
	end
end

-- Java's sort of strings, for ASCII ones.
local function sorted(list: { string }): { string }
	table.sort(list)
	return list
end

-- A config from the vectors, and one as they write it.
local function decode(c: any): any
	if c == nil or c == NULL then
		return nil
	end
	local kind, value = c[1], c[2]
	if kind == "content" then
		return Vars.content:getByName(ContentType[value], c[3])
	elseif kind == "point" then
		return Point2.new(value, c[3])
	elseif kind == "points" then
		local points = {}
		for i = 2, #c, 2 do
			table.insert(points, Point2.new(c[i], c[i + 1]))
		end
		return JavaArray.of("Point2", points)
	elseif kind == "float" then
		return JavaNumber.float(Num.intBitsToFloat(value))
	elseif kind == "bytes" then
		return Base64Coder.decode(value)
	end
	return value
end

local function encode(c: any): any
	if c == nil then
		return NULL
	elseif type(c) == "boolean" then
		return { "bool", c }
	elseif type(c) == "string" then
		return { "string", c }
	elseif type(c) == "buffer" then
		return { "bytes", Base64Coder.encode(c) }
	elseif JavaNumber.instanceOf(c) then
		if JavaNumber.kind(c) == "Integer" then
			return { "int", c }
		end
		assert.equal(JavaNumber.kind(c), "Float")
		return { "float", Num.floatToRawIntBits(JavaNumber.toDouble(c)) }
	elseif getmetatable(c) == Point2 then
		return { "point", c.x, c.y }
	elseif JavaArray.kind(c) == "Point2" then
		local points: { any } = { "points" }
		for _, p in c do
			table.insert(points, p.x)
			table.insert(points, p.y)
		end
		return points
	end
	return { "content", c:getContentType().name, c.name }
end

local function schematic(s: any): any
	local tags, labels, tiles = {}, {}, {}
	for _, e in s.tags:entries() do
		table.insert(tags, { e.key, e.value })
	end
	for _, label in s.labels do
		table.insert(labels, label)
	end
	for _, t in s.tiles do
		table.insert(tiles, { if t.block == nil then NULL else t.block.name, t.x, t.y, t.rotation, encode(t.config) })
	end
	return { s.width, s.height, tags, labels, tiles }
end

local function build(s: any): any
	local tags, tiles = StringMap.new(), Seq.new()
	for _, tag in s[3] do
		tags:put(tag[1], tag[2])
	end
	for _, t in s[5] do
		tiles:add(Schematic.Stile.new(block(t[1]), t[2], t[3], decode(t[5]), t[4]))
	end
	local out = Schematic.new(tiles, tags, s[1], s[2])
	for _, label in s[4] do
		out.labels:add(label)
	end
	return out
end

-- In a headless game of its own, with a world, settings and files, and everything put back after.
local function game(run: () -> ())
	local headless, size, directory, tmp =
		Vars.headless, Vars.maxSchematicSize, Vars.schematicDirectory, Vars.tmpDirectory
	local schematics, settings, files, logger = Vars.schematics, Core.settings, FileSystem.current, Log.logger
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	Vars.initWorld()
	-- Each power node that joins a world raises maxRange.
	local maxRange = PowerNode.maxRange
	Vars.headless = true
	Vars.schematics = Schematics.new()
	Core.settings = Settings.new()
	FileSystem.current = FileSystem.memory()
	Vars.schematicDirectory = Fi.new("/data/schematics")
	Vars.tmpDirectory = Fi.new("/data/tmp")
	local ok, err = pcall(run)
	Vars.headless, Vars.maxSchematicSize, Vars.schematicDirectory, Vars.tmpDirectory = headless, size, directory, tmp
	Vars.schematics, Core.settings, FileSystem.current, Log.logger = schematics, settings, files, logger
	PowerNode.maxRange = maxRange
	Groups.clear()
	-- The game goes, and its world with it.
	Vars.init()
	if not ok then
		error(err, 0)
	end
end

-- What the vectors' schematics are once read, for the cases that name one by its number, from 0.
local function readAll(): { any }
	local out = {}
	for i, case in java.written do
		out[i] = Schematics.readBase64(case[3])
	end
	return out
end

local function world(size: number)
	Groups.clear()
	Vars.state.teams = Teams.new()
	Vars.world:setGenerating(true)
	Vars.world:resize(size, size)
	local Tile = require("../../../src/core/world/Tile") :: any
	for i = 0, size * size - 1 do
		Vars.world.tiles:seti(i, Tile.new(i % size, i // size, Blocks.stone, Blocks.air, Blocks.air))
	end
end

local function fill(placements: { any })
	for _, p in placements do
		local b = block(p[1])
		local tile = Vars.world:tile(p[2], p[3])
		if p[7] ~= 0 then
			tile:setBlock(ConstructBlock.get(b.size), Team.sharded, p[4])
			if p[7] == 2 then
				tile.build:setDeconstruct(b)
			else
				tile.build:setConstruct(Blocks.air, b)
			end
			tile.build.lastConfig = decode(p[5])
		else
			tile:setBlock(b, Team.sharded, p[4])
			if tile.build ~= nil then
				tile.build:configureAny(decode(p[5]))
			end
		end
		if tile.build ~= nil then
			tile.build.wasVisible = p[6]
		end
	end
end

return {
	["the loadouts are upstream's, and are written as it writes them"] = function()
		game(function()
			local made = { Loadouts.basicShard, Loadouts.basicFoundation, Loadouts.basicNucleus, Loadouts.basicBastion }
			assert.equal(#made, #java.loadouts)
			for i, case in java.loadouts do
				local s = Schematics.readBase64(
					Loadouts.text[({ "basicShard", "basicFoundation", "basicNucleus", "basicBastion" })[i]]
				)
				same(schematic(s), case[1])
				assert.equal(made[i].width, s.width)
				assert.equal(Vars.schematics:writeBase64(s), case[2])
			end
		end)
	end,

	["a schematic is written to the same text as Java's, reads back the same, and adds up the same"] = function()
		game(function()
			for i, case in java.written do
				local s = build(case[1])
				same(schematic(s), case[1], `schematic {i}`)
				local needs = {}
				for _, stack in s:requirements() do
					table.insert(needs, { stack.item.name, stack.amount })
				end
				same(
					{
						Num.floatToRawIntBits(s:powerProduction()),
						Num.floatToRawIntBits(s:powerConsumption()),
						needs,
						if s:hasCore() then s:findCore().name else NULL,
						s:name(),
						s:description(),
						s:getSteamID() or NULL,
					} :: { any },
					case[2],
					`about {i}`
				)
				assert.equal(Vars.schematics:writeBase64(s), case[3], `text {i}`)
				local text = (if i % 2 == 1 then " \n" else "") .. case[3] .. "\t\n "
				same(schematic(Schematics.readBase64(text)), case[4], `read {i}`)
			end
			assert.errors(function()
				Schematic.new(Seq.new(), StringMap.new(), 1, 1):findCore()
			end, "Schematic is missing a core!")
		end)
	end,

	["old, foreign and broken schematics read as Java reads them"] = function()
		game(function()
			for i, case in java.streams do
				local bytes = Base64Coder.decode(case[1])
				local ok, result: any = pcall(function()
					return schematic(Schematics.read(ByteArrayInputStream.new(bytes)))
				end)
				if type(case[3]) == "string" then
					assert.truthy(not ok, `stream {i} should be an error`)
					assert.truthy(string.find(tostring(result), case[3], 1, true) ~= nil, tostring(result))
				else
					assert.truthy(ok, `stream {i}: {tostring(result)}`)
					same(result, case[3], `stream {i}`)
				end
				local file = Fi.new("/data/some.msch")
				file:writeBytes(bytes)
				assert.equal(Schematics.isSchematic(file), case[2], `isSchematic {i}`)
			end
			assert.equal(Schematics.isSchematic(Fi.new("/data/none.msch")), false)
		end)
	end,

	["rotate turns the tiles and what their configs point at"] = function()
		game(function()
			local made = readAll()
			for i, case in java.rotated do
				local s = made[case[1] + 1]
				local turned = Schematics.rotate(s, case[2])
				same(schematic(Schematics.rotate(turned, case[3])), case[4], `turn {i}`)
				same(schematic(s), java.written[case[1] + 1][4], "what it turns is left as it was")
			end
		end)
	end,

	["toPlans centers the plans, sorts them by priority and leaves out what can't be built"] = function()
		game(function()
			local made = readAll()
			for _, name in java.files[1] do
				block(name):quietUnlock()
			end
			for i, case in java.plans do
				local s = if type(case[1]) == "table" then build(case[1]) else made[case[1] + 1]
				Vars.state.rules.sector = if case[5] then SectorPresets.groundZero.sector else nil
				local plans = {}
				local function list(seq: any): { any }
					local out = {}
					for _, p in seq do
						table.insert(out, { p.block.name, p.x, p.y, p.rotation, encode(p.config) })
					end
					return out
				end
				plans = list(Vars.schematics:toPlans(s, case[2], case[3], case[4]))
				same(plans, case[6], `plans {i}`)
				if case[4] then
					same(list(Vars.schematics:toPlans(s, case[2], case[3])), case[6], "hidden blocks are checked")
				end
			end
		end)
	end,

	["create leaves out what the player's team hasn't discovered, and what it no longer sees"] = function()
		game(function()
			world(40)
			for x = 10, 13 do
				Vars.world:tile(x, 10):setBlock(Blocks.router, Team.crux, 0)
			end
			local shown: { [number]: boolean } = { [10] = true, [11] = true, [13] = true }
			local asked: any = nil
			for x = 10, 13 do
				local router = Vars.world:tile(x, 10).build
				router.wasVisible = x ~= 11
				router.isDiscovered = function(_: any, team: any): boolean
					asked = team
					return shown[x] == true
				end
			end
			local before = Vars.player
			Vars.player = { team = Team.sharded }
			Vars.headless = false
			local ok, s = pcall(Vars.schematics.create, Vars.schematics, 9, 9, 14, 11)
			Vars.player = before
			assert.truthy(ok, tostring(s))
			assert.equal(asked, Team.sharded)
			local at = {}
			for _, t in s.tiles do
				table.insert(at, t.x)
			end
			assert.equal({ s.width, at } :: { any }, { 4, { 0, 3 } } :: { any })
		end)
	end,

	["create takes a world's buildings, those being built and their configs"] = function()
		game(function()
			for i, case in java.created do
				world(40)
				fill(case[1])
				for n, area in case[2] do
					Vars.maxSchematicSize = area[5]
					local s = Vars.schematics:create(area[1], area[2], area[3], area[4])
					same(schematic(s), area[6], `world {i}, area {n}`)
				end
			end
		end)
	end,

	["place and placeLoadout put a schematic in a world"] = function()
		game(function()
			local made = readAll()
			for i, case in java.placed do
				world(40)
				fill(case[1])
				local s, x, y, way, team = made[case[2] + 1], case[3], case[4], case[5], Team.get(case[6])
				local ok, err: any = pcall(function()
					if way == 0 then
						Schematics.place(s, x, y, team)
					elseif way == 1 then
						Schematics.place(s, x, y, team, false)
					elseif way == 2 then
						Schematics.placeLoadout(s, x, y, team)
					else
						Schematics.placeLoadout(s, x, y, team, false)
					end
				end)
				if case[7] == NULL then
					assert.truthy(ok, `world {i}: {tostring(err)}`)
				else
					assert.truthy(string.find(tostring(err), case[7], 1, true) ~= nil, tostring(err))
				end
				local tiles = {}
				for _, tile in Vars.world.tiles do
					local b = tile.build
					if tile:block() ~= Blocks.air and (b == nil or b.tile == tile) then
						table.insert(tiles, {
							tile:block().name,
							tile.x,
							tile.y,
							if b == nil then -1 else b.rotation,
							tile:team().id,
							if b == nil then NULL else encode(b:config()),
						})
					end
				end
				same(tiles, case[8], `world {i}`)
				assert.equal(Vars.state.teams:cores(team).size, case[9], `cores {i}`)
			end
		end)
	end,

	["the list of files goes through the same steps as Java's"] = function()
		game(function()
			local schematics = Vars.schematics
			Log.logger = function() end
			Vars.schematicDirectory:mkdirs()
			for _, name in java.files[1] do
				block(name):quietUnlock()
			end
			local coreBlocks = { "core-shard", "core-foundation", "core-nucleus", "core-bastion" }
			local function listed(): any
				local names, files, cores, disk = {}, {}, {}, {}
				for _, s in schematics:all() do
					table.insert(names, s:name())
					local file = if s.file == nil then "null" else s.file:name()
					table.insert(files, `{file} {s:name()} {s.width}x{s.height} {s.tiles.size}`)
				end
				for _, name in coreBlocks do
					for _, s in schematics:getLoadouts(block(name)) do
						local file = if s.file == nil then "null" else s.file:name()
						local default = schematics:getDefaultLoadout(block(name)) == s
						table.insert(cores, `{name} {file} {default} {schematics:isDefaultLoadout(s)}`)
					end
				end
				for _, file in Vars.schematicDirectory:list() do
					table.insert(disk, file:name())
				end
				return { names, sorted(files), sorted(cores), sorted(disk) }
			end
			local function named(file: string): any
				return schematics:all():find(function(s: any): boolean
					return s.file ~= nil and s.file:name() == file
				end)
			end
			local dir = Vars.schematicDirectory
			for i, step in java.files[2] do
				local kind = step[1]
				if kind == "load" then
					schematics:loadSync()
				elseif kind == "add" then
					schematics:add(build(step[2]))
				elseif kind == "remove" then
					schematics:remove(named(step[2]))
				elseif kind == "overwrite" then
					local other = build(step[3])
					other.tags:put("extra", "1")
					schematics:overwrite(named(step[2]), other)
					same(schematic(other), step[4], `step {i}`)
				elseif kind == "save" then
					local s = named(step[2])
					s.tags:put("name", step[3])
					s:save()
				elseif kind == "steam" then
					local s = named(step[2])
					s:addSteamID("77")
					assert.equal(s:steamTitle() .. s:steamDescription() .. s:steamTag() .. s:extraTags().size, step[3])
				else
					dir:child("bad.msch"):writeString("nonsense")
					dir:child("other.txt"):writeString("nonsense")
					local bytes = Base64Coder.decode(Loadouts.text.basicFoundation)
					dir:child("4242"):child("inner.MSCH"):writeBytes(bytes)
					dir:child("4243"):child("inner.msch"):writeBytes(bytes)
					schematics:loadSync()
				end
				same(listed(), step[#step], `step {i}, {kind}`)
			end
		end)
	end,

	["the workshop's and the mods' schematics load with the folder's"] = function()
		game(function()
			local bytes = Base64Coder.decode(Loadouts.text.basicShard)
			local function file(path: string): any
				local out = Fi.new(path)
				out:writeBytes(bytes)
				return out
			end
			local mod = {}
			Vars.platform = {
				getWorkshopContent = function(_self: any, class: any): any
					assert.equal(class, Schematic)
					return Seq.with(file("/workshop/77/a.msch"))
				end,
			}
			Vars.mods = {
				listFiles = function(_self: any, folder: string, cons: (any, any) -> ())
					assert.equal(folder, "schematics")
					cons(mod, file("/mods/one/b.msch"))
					cons(mod, file("/mods/one/readme.txt"))
				end,
			}
			local ok, err = pcall(function()
				Vars.schematics:load()
			end)
			Vars.platform, Vars.mods = nil, nil
			assert.truthy(ok, tostring(err))
			local all = Vars.schematics:all()
			assert.equal(all.size, 2)
			for _, s in all do
				local modded = s.file:name() == "b.msch"
				assert.equal(s.mod, if modded then mod else nil)
				assert.equal(s:getSteamID(), if modded then "one" else "77")
			end
			local s = all:first()
			s:removeSteamID()
			assert.equal(s:getSteamID(), nil)
			assert.equal(Schematics.read(s.file):getSteamID(), nil, "it is saved")
			assert.equal(s:hasSteamID(), false)
			assert.equal(s:prePublish(), true)

			local copy = s:createSteamFolder("5")
			assert.equal(copy:path(), "/data/tmp/schematic_5/schematic.msch")
			assert.equal(Schematics.read(copy).width, s.width)
		end)
	end,

	["a file that can't be written is shown, not thrown"] = function()
		game(function()
			local shown, logged = {}, {}
			local ui = Vars.ui
			Vars.ui = {
				showException = function(_self: any, e: any)
					table.insert(shown, e:getMessage())
				end,
			}
			Log.logger = function(_level: any, text: string)
				table.insert(logged, text)
			end
			local ok, err = pcall(function()
				local s = Schematics.readBase64(Loadouts.text.basicShard)
				local broken = {
					name = function()
						return "broken"
					end,
				}
				local real = Schematics.write
				Schematics.write = function()
					error("IOException: disk full", 0)
				end
				local done, thrown = pcall(function()
					Vars.schematics:add(s)
					assert.equal(#shown, 1)
					assert.equal(#logged, 1)
					assert.equal(s.file, nil)
					-- One with no file has nothing to save.
					s:save()
					assert.equal(#shown, 1)
					s.file = broken
					s:save()
					assert.equal(#shown, 2)
					assert.equal(#logged, 1)
					Vars.schematics:overwrite(s, Schematics.readBase64(Loadouts.text.basicNucleus))
					assert.equal(#shown, 3)
					assert.equal(#logged, 3)
				end)
				Schematics.write = real
				if not done then
					error(thrown, 0)
				end
				for _, message in shown do
					assert.truthy(string.find(message, "disk full", 1, true) ~= nil, message)
				end
			end)
			Vars.ui = ui
			assert.truthy(ok, tostring(err))
		end)
	end,

	["placeLoadout removes what is in the way of all but a core, unless it is told not to"] = function()
		game(function()
			local s = Schematic.new(
				Seq.with(
					Schematic.Stile.new(Blocks.coreShard, 2, 2, nil, 0),
					Schematic.Stile.new(Blocks.battery, 6, 2, nil, 0),
					Schematic.Stile.new(Blocks.vault, 6, 6, nil, 0)
				),
				StringMap.new(),
				8,
				8
			)
			local function removed(check: boolean?): { string }
				world(40)
				Vars.world:tile(11, 11):setBlock(Blocks.boulder)
				Vars.world:tile(16, 12):setBlock(Blocks.boulder)
				-- One of two tiles a side, whose other tiles go with the first.
				Vars.world:tile(15, 15):setBlock(block("copper-wall-large"), Team.sharded, 0)
				local out = {}
				for _, tile in Vars.world.tiles do
					local remove = tile.remove
					tile.remove = function(self: any)
						table.insert(out, `{self.x} {self.y} {self:block().name}`)
						remove(self)
					end
				end
				Schematics.placeLoadout(s, 12, 12, Team.sharded, check)
				return sorted(out)
			end
			local expected = { "15 15 copper-wall-large", "16 12 boulder" }
			assert.equal(removed(), expected)
			assert.equal(removed(true), expected)
			assert.equal(removed(false), {})
		end)
	end,

	["placeLaunchLoadout places the universe's last loadout with its resources"] = function()
		game(function()
			world(40)
			local universe = Vars.universe
			local resources = Seq.with({ item = block("copper-wall").requirements[1].item, amount = 7 })
			local loadout: any = Loadouts.basicShard
			Vars.universe = {
				getLastLoadout = function()
					return loadout
				end,
				getLaunchResources = function()
					return resources
				end,
			}
			local ok, err = pcall(function()
				Schematics.placeLaunchLoadout(20, 21)
				local core = Vars.world:tile(20, 21).build
				assert.equal(core.block, Blocks.coreShard)
				assert.equal(core.team, Vars.state.rules.defaultTeam)
				assert.equal(core.items:get(resources:first().item), 7)
				assert.errors(function()
					Schematics.placeLaunchLoadout(200, 200)
				end)
			end)
			Vars.universe = universe
			assert.truthy(ok, tostring(err))
		end)
	end,

	["a tile's place is a short, its rotation a byte, and one without a block is air"] = function()
		game(function()
			local t = Schematic.Stile.new(Blocks.router, 32768, -32769, 5, 257)
			assert.equal(t.x, -32768)
			assert.equal(t.y, 32767)
			assert.equal(t.rotation, 1)
			local copy = t:copy()
			assert.truthy(copy ~= t)
			for _, name in { "block", "x", "y", "config", "rotation" } do
				assert.equal((copy :: any)[name], (t :: any)[name], name)
			end
			local empty = Schematic.Stile.new()
			assert.equal(empty.block, Blocks.air)
			assert.equal(empty.x + empty.y + empty.rotation, 0)
		end)
	end,

	["the universe remembers a loadout, and launches it, as Java's does"] = function()
		game(function()
			local function who(s: any): any
				if s == nil then
					return NULL
				end
				local first = s.tiles:first()
				local file = if s.file == nil then "-" else s.file:nameWithoutExtension()
				return `{file} {s.width}x{s.height} {s.tiles.size} {first.block.name} {first.rotation}`
			end
			local sectors = {
				groundZero = SectorPresets.groundZero.sector,
				onset = SectorPresets.onset.sector,
			}
			-- The planets' generators aren't ported: these are what they set.
			SectorPresets.groundZero.sector.planet.generator = { defaultLoadout = Loadouts.basicShard }
			SectorPresets.onset.sector.planet.generator = { defaultLoadout = Loadouts.basicBastion }
			local before = Vars.universe
			local universe, listening = listeners.capture(Universe.new)
			Vars.universe = universe
			for i, step in services.launch do
				if (i - 1) % 40 == 0 then
					universe:clearLoadoutInfo()
					Vars.schematicDirectory:deleteDirectory()
					Vars.schematicDirectory:mkdirs()
					Vars.schematics = Schematics.new()
					Vars.schematics:load()
					for n = 0, 2 do
						local core = if n % 2 == 0 then Blocks.coreShard else Blocks.coreFoundation
						Vars.schematics:add(
							Schematic.new(
								Seq.with(
									Schematic.Stile.new(core, 2, 2, nil, n),
									Schematic.Stile.new(Blocks.router, 5, 5, nil, 0)
								),
								StringMap.of("name", `mine {n}`),
								8,
								8
							)
						)
					end
				end
				local op, core, arg = step[1], block(step[2]), step[5]
				Vars.state.rules.sector = if step[3] == NULL then nil else sectors[step[3]]
				local schematics = Vars.schematics
				if step[4] then
					Vars.schematics = nil
				end
				local result: any = NULL
				if op == "alone" then
					universe:updateLoadout(core)
				elseif op == "update" then
					local found: any = nil
					for _, s in schematics:getLoadouts(core) do
						if who(s) == arg then
							found = s
							break
						end
					end
					universe:updateLoadout(core, found or error(`no {arg}`))
				elseif op == "loadout" then
					result = who(universe:getLoadout(core))
				elseif op == "last" then
					if arg == "clear" then
						universe:clearLoadoutInfo()
					end
					result = who(universe:getLastLoadout())
				elseif op == "resources" then
					local resources = ItemSeq.new()
					for _, item in arg do
						resources:add(Vars.content:item(item[1]), item[2])
					end
					universe:updateLaunchResources(resources)
				else
					world(40)
					local ok = pcall(Schematics.placeLaunchLoadout, arg[1], arg[2])
					if ok then
						local core_ = Vars.world:tile(arg[1], arg[2]).build
						local held = {}
						core_.items:each(function(item: any, amount: number)
							table.insert(held, { item.id, amount })
						end)
						result = { core_.block.name, core_.team.id, held }
					else
						result = "NullPointerException"
					end
				end
				Vars.schematics = schematics
				same(result, step[6], `step {i}, {op}`)
				assert.equal(Core.settings:getString("lastloadout-" .. core.name, "none"), step[7], `step {i}, {op}`)
			end
			Vars.universe = before
			listeners.remove(listening)
		end)
	end,

	["previews error as not yet ported"] = function()
		game(function()
			local s = Loadouts.basicShard
			for _, run in
				{
					function()
						Vars.schematics:getPreview(s)
					end,
					function()
						Vars.schematics:getBuffer(s)
					end,
					function()
						s:createSteamPreview("1")
					end,
				}
			do
				assert.errors(run, "not yet ported")
			end
			assert.equal(Vars.schematics:hasPreview(s), false)
		end)
	end,
}
