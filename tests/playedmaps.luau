--!strict
-- Rodustry: original file (GPL-3.0).
-- Upstream's maps and old saves from end to end, against Java's: a server starts one as upstream's does, a player joins,
-- and the player's world is what the server sent. data/upstream/vectors/save-played.json, from
-- tools/extract/VectorsSavesMaps.java, whose played() this is, a file at a time.
--
-- playedmaps(part, parts) is one part of them, as a spec's tests. One file in nine is played, as one takes seconds (nine, for
-- every mode to have some), and every file with RODUSTRY_MAPS=all in the environment.
local fs = require("@lune/fs")
local process = require("@lune/process")
local assert = require("./assert")
local savefiles = require("./savefiles")
local sentworlds = require("./sentworlds")
local Core: any = require("../src/core/arc/Core")
local EventType = require("../src/core/game/EventType") :: any
local Events = require("../src/core/arc/Events")
local Fi = require("../src/core/arc/files/Fi")
local Gamemode = require("../src/core/game/Gamemode") :: any
local GlobalVars = require("../src/core/logic/GlobalVars")
local JsonIO = require("../src/core/io/JsonIO") :: any
local Long = require("../src/core/java/Long")
local MapException = require("../src/core/maps/MapException")
local MapIO = require("../src/core/io/MapIO")
local Player = require("../src/core/entities/Player") :: any
local Settings = require("../src/core/arc/Settings")
local Vars = require("../src/core/Vars") :: any

local EVERY = if process.env.RODUSTRY_MAPS == "all" then 1 else 9

local function check(row: any, place: number)
	local file = Fi.new("map.msav")
	file:writeBytes(buffer.fromstring(fs.readFile(`upstream/mindustry/{row.path}`)), false)
	local map: any = MapIO.createMap(file, false)
	local mode = Gamemode.all[place % 4 + 1]
	Vars.logic:reset()
	savefiles.begin(place)
	local ok, thrown: any = pcall(function()
		Vars.world:loadMap(map, map:applyRules(mode))
		Vars.state.rules = map:applyRules(mode)
		Events.fire(EventType.RulesLoadEvent.new(Vars.state.rules))
		Vars.logic:play()
	end)
	if not ok and getmetatable(thrown) ~= MapException then
		error(thrown, 0)
	end
	assert.equal(if ok then nil else thrown:toString(), row.thrown, `{row.path}: thrown`)
	if not ok then
		return
	end

	local hi, lo = Long.fromNumber(place * 1234567890123)
	local hi1, lo1 = Long.fromNumber(-place - 1)
	GlobalVars.rand:setState(hi, lo, hi1, lo1)
	local player = Player.create()
	player.name = `Player {place}`
	player:setTeam(Vars.state.rules.defaultTeam)
	player:add()
	local world = sentworlds.sent(player)
	assert.equal(sentworlds.parts(world), row.sent, `{row.path}: sent`)

	Vars.logic:reset()
	sentworlds.load(place, world)
	savefiles.same(savefiles.written(), row.loaded, `{row.path}: loaded`)
	local used = 0
	for id = 0, 19999 do
		if Vars.netClient:isEntityUsed(id) then
			used += 1
		end
	end
	assert.equal(used, row.used, `{row.path}: the ids that are used`)
end

return function(part: number, parts: number): { [string]: () -> () }
	return savefiles.inGame({
		["a server plays upstream's maps and a player joins, as in Java"] = function()
			Core.files = savefiles.assets()
			Core.settings = Settings.new()
			Core.settings:setJson(JsonIO.json)
			Vars.maps:load()
			sentworlds.cache()
			for i, row in savefiles.vectors("played") do
				local place = i - 1
				if place % EVERY == 0 and place // EVERY % parts == part - 1 then
					check(row, place)
					Vars.netClient, Vars.player = nil, nil
				end
			end
		end,
	})
end
