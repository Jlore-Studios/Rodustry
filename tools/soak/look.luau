--!strict
-- Rodustry: original file (GPL-3.0).
-- What a game holds, as plain tables of texts and numbers, for the soak to hold a client's to its server's. Each side reads its own.
local EntityProcess = require("../../src/core/entities/EntityProcess") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local JavaArray = require("../../src/core/java/JavaArray") :: any
local JsonIO = require("../../src/core/io/JsonIO") :: any
local LogicBlock = require("../../src/core/world/blocks/logic/LogicBlock") :: any
local Obj = require("../../src/core/java/Obj") :: any
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

export type Look = {
	-- By tile, from 0: floor, overlay, block and its team, and what else a map holds of one.
	tiles: { [number]: string },
	-- By their position.
	builds: { [number]: any },
	-- Those that the game goes on with and no tile has.
	ghosts: { string },
	units: { [number]: any },
	-- What each team's core has.
	cores: { [string]: { [string]: number } },
	-- By field.
	rules: { [string]: string },
	state: { [string]: any },
	fires: number,
	puddles: number,
	weather: number,
	players: { [string]: any },
}

-- A value that was set, as a text. Points and the like say themselves.
local function text(value: any): string
	if type(value) == "table" and value.name ~= nil then
		return value.name
	elseif type(value) == "table" and next(value) == nil then
		return ""
	elseif type(value) == "table" and JavaArray.kind(value) ~= nil then
		local parts = {}
		for i, part in value do
			parts[i] = text(part)
		end
		table.sort(parts)
		return table.concat(parts, ";")
	elseif type(value) == "buffer" then
		return `{buffer.len(value)} bytes`
	end
	return Obj.toString(value)
end

-- A set has its values in the order of their hashes, which are others on each machine. And a group whose effect is none says so
-- once it was read, and before that it has none to say. The mission is what each player is told of their own.
local function rulesOf(json: string): { [string]: string }
	json = string.gsub(string.gsub(json, ",effect:none", ""), `,mission:"[^"]*"`, "")
	-- A team's rules are there once somebody has asked for them, and the derelict team's are never the plain ones.
	json = string.gsub(json, "0:{protectCores:false,checkPlacement:false},?", "")
	json = string.gsub(json, "%d+:{},?", "")
	json = string.gsub(json, ",}", "}")
	-- Whoever loads a sector slows its enemy's builders down once more, also a client that got the slow ones: Logic.java.
	json = string.gsub(json, ",buildSpeedMultiplier:[%d%.E%-]+", "")
	-- A world processor sets it on each side by its own clock (LExecutor's setrule), and nobody sends it: an Erekir sector's does.
	json = string.gsub(json, "unitBuildSpeedMultiplier:[%d%.E%-]+,?", "")
	-- Only the server counts these down.
	json = string.gsub(json, ",cooldown:[%d%.]+", "")
	-- What has no weather is taken out by the server as it goes on.
	json = string.gsub(json, "{weather:null,[^{}]*},?", "")
	json = string.gsub(json, ",weather:%[%]", "")
	json = string.gsub(json, "values:%[([^%[%]{}]*)%]", function(values: string): string
		local all = string.split(values, ",")
		table.sort(all)
		return `values:[{table.concat(all, ",")}]`
	end)
	local fields, from, depth = {}, 2, 0
	for i = 2, #json do
		local char = string.sub(json, i, i)
		if (char == "," and depth == 0) or i == #json then
			local name, value = string.match(string.sub(json, from, i - 1), "^(%w+):(.*)$")
			if name ~= nil then
				fields[name] = value
			end
			from = i + 1
		elseif char == "{" or char == "[" then
			depth += 1
		elseif char == "}" or char == "]" then
			depth -= 1
		end
	end
	-- The server puts together what is researched only as it sends the world.
	fields.researched = nil
	-- Each side has the sector's time of day by itself.
	fields.ambientLight = nil
	return fields
end

-- A processor's code, and what it is linked with.
local function program(build: any): string
	local parts = {}
	for _, link in build.links do
		table.insert(parts, `{link.name} {link.x} {link.y} {link.valid}`)
	end
	return `{build.code} [{table.concat(parts, ", ")}]`
end

return function(): Look
	local world, state = Vars.world, Vars.state
	local look: Look = {
		tiles = {},
		builds = {},
		ghosts = {},
		units = {},
		cores = {},
		rules = rulesOf(JsonIO.write(state.rules)),
		state = {
			wave = state.wave,
			enemies = state.enemies,
			gameOver = state.gameOver,
			paused = state:isPaused(),
			wavetime = state.wavetime,
			width = world:width(),
			height = world:height(),
		},
		fires = 0,
		puddles = 0,
		weather = Groups.weather:size(),
		players = {},
	}
	local builds = {}
	for i = 0, world:width() * world:height() - 1 do
		local tile = world.tiles:geti(i)
		-- By the tiles: one that sleeps isn't in Groups.build.
		if tile.build ~= nil and rawequal(tile.build.tile, tile) then
			table.insert(builds, tile.build)
		end
		local block = tile:block()
		look.tiles[i] =
			`{tile:floor().name} {tile:overlay().name} {block.name} {if tile.build ~= nil then tile:team().id else 0}`
	end
	for _, build in Groups.build do
		if build.tile == nil or not rawequal(build.tile.build, build) then
			table.insert(look.ghosts, `{build.block.name} of {build.team.name} at {build:tileX()}, {build:tileY()}`)
		end
	end
	for _, build in builds do
		-- The clients hear the lasers of a generated sector's ruins as they were set while it was made, and set them once more in the whole
		-- of it, as upstream (Schematics.place, Net.setClientLoaded). So one can join there what it couldn't yet.
		local ruin = build.team == Team.derelict
		local wired = not ruin and build.power ~= nil
		local items: { [string]: number }? = nil
		if build.items ~= nil then
			local held: { [string]: number } = {}
			build.items:each(function(item: any, amount: number)
				held[item.name] = amount
			end)
			items = held
		end
		look.builds[build:pos()] = {
			block = build.block.name,
			team = build.team.id,
			-- A client's turrets keep the way they turned by themselves, as upstream (Turret.readSync). Sorters and gates have in it to which
			-- side the next item goes (Sorter, OverflowGate).
			rotation = if build.rotationField == nil and build.block.rotate then build.rotation else 0,
			health = build.health,
			most = build.maxHealth,
			enabled = build.enabled,
			config = if LogicBlock.instanceOf(build.block)
				then program(build)
				elseif ruin and build.block.consumesPower == false and build.power ~= nil then ""
				else text(build:config()),
			items = items,
			synced = build.block.sync,
			links = if wired and build.power.links ~= nil then build.power.links.size else nil,
			graph = if wired and build.power.graph ~= nil then build.power.graph.all.size else nil,
		}
	end
	for _, unit in Groups.unit do
		look.units[unit.id] = {
			type = unit.type.name,
			team = unit.team.id,
			x = unit.x,
			y = unit.y,
			health = unit.health,
			dead = unit.dead,
			player = unit:isPlayer(),
			item = if unit.stack.amount > 0 then `{unit.stack.amount} {unit.stack.item.name}` else "",
			payloads = if EntityProcess.is(unit, "PayloadComp") then unit.payloads.size else 0,
			tether = EntityProcess.is(unit, "BuildingTetherComp"),
		}
	end
	for _, entity in Groups.all do
		look.fires += if EntityProcess.is(entity, "FireComp") then 1 else 0
		look.puddles += if EntityProcess.is(entity, "PuddleComp") then 1 else 0
	end
	for _, team in Team.all do
		local core = team:core()
		if core ~= nil then
			local held: { [string]: number } = {}
			core.items:each(function(item: any, amount: number)
				-- More than it has room for comes from the map, or from its world processors, which run on each side by themselves.
				held[item.name] = math.min(amount, core.storageCapacity)
			end)
			look.cores[team.name] = held
		end
	end
	for _, player in Groups.player do
		look.players[tostring(player.id)] = {
			name = player.name,
			team = player.team.id,
			unit = if player.unit ~= nil then player.unit.id else -1,
			admin = player.admin,
		}
	end
	return look
end
