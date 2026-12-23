--!strict
-- Rodustry: original file (GPL-3.0).
-- The host: it starts the server's game, runs it a frame at a time, and steps out of the port's globals and back in.

local fs = require("@lune/fs")
local Blocks = require("../../src/core/content/Blocks")
local Colors = require("../../src/core/arc/graphics/Colors")
local Core = require("../../src/core/arc/Core")
local EventType = require("../../src/core/game/EventType")
local Events = require("../../src/core/arc/Events")
local Fi = require("../../src/core/arc/files/Fi")
local FileSystem = require("../../src/core/java/FileSystem")
local Fonts = require("../../src/core/ui/Fonts")
local Groups = require("../../src/core/gen/Groups")
local Host = require("../../src/api/Host")
local Log = require("../../src/core/arc/util/Log")
local Mathf = require("../../src/core/arc/math/Mathf")
local NetServer = require("../../src/core/core/NetServer")
local Packets = require("../../src/core/net/Packets") :: any
local Pal = require("../../src/core/graphics/Pal")
local Team = require("../../src/core/game/Team")
local Time = require("../../src/core/arc/util/Time")
local Vars = require("../../src/core/Vars")
local assert = require("../assert")
local baseparts = require("../baseparts")
local globals = require("../globals")
local keep = require("../keep")
local players = require("../players")

local AdminAction = Packets.AdminAction

-- Runs fn with a new host, and closes it however fn ends.
local function hosted(fn: (host: Host.Host) -> ()): () -> ()
	return function()
		local host = Host.launch()
		local ok, err = pcall(fn, host)
		host:close()
		if not ok then
			error(err, 0)
		end
	end
end

-- What fn logs, which goes nowhere else.
local function quiet(fn: () -> ()): { string }
	local lines: { string } = {}
	local logger = Log.logger
	Log.logger = function(_level: any, text: string)
		table.insert(lines, text)
	end
	local ok, err = pcall(fn)
	Log.logger = logger
	if not ok then
		error(err, 0)
	end
	return lines
end

-- A stone map with a conveyor line that a source feeds, playing. Returns the source's and the last conveyor's building.
local function play(host: Host.Host): (any, any)
	host.logic:reset()
	Mathf.rand:setSeed(7)
	Vars.state.rules.canGameOver = false
	local world = Vars.world
	world:loadGenerator(12, 12, function(tiles: any)
		tiles:fill()
		for _, tile in tiles do
			tile:setFloor(Blocks.stone:asFloor())
		end
	end)
	world:tile(1, 5):setBlock(Blocks.itemSource, Team.sharded, 0)
	for x = 2, 6 do
		world:tile(x, 5):setBlock(Blocks.conveyor, Team.sharded, 0)
	end
	world:build(1, 5):configureAny(Vars.content:item("copper"))
	host.logic:play()
	return world:build(1, 5), world:build(6, 5)
end

return keep({ Core, Vars }, {
	["launch starts a headless server's empty game, and a second host has to wait"] = hosted(function(host)
		assert.equal(Host.current(), host)
		assert.truthy(Vars.headless)
		assert.truthy(Core.app:isHeadless())
		assert.truthy(Vars.state:isMenu())
		assert.equal(Vars.content, host.content)
		assert.truthy(Vars.content:blocks().size > 300)
		-- The server's own listener, then the async processes' begin, the logic, the net server, and their end.
		assert.equal(Core.app:getListeners().size, 5)
		assert.errors(Host.launch, "another host is in")
		host:frame()
	end),

	["a world runs: what is posted, the entities and the clock, a tick a frame"] = hosted(function(host)
		local _, last = play(host)
		local order: { string } = {}
		Events.run(EventType.Trigger.update, function()
			table.insert(order, "update")
		end)
		Core.app:post(function()
			table.insert(order, "posted")
		end)
		assert.equal(order, {})
		local time, frameId = Time.time, Core.graphics:getFrameId()
		host:frame()
		assert.equal(order, { "posted", "update" })
		for _ = 2, 120 do
			host:frame()
		end
		assert.equal(Time.time - time, 120)
		assert.equal(Core.graphics:getFrameId() - frameId, 120)
		assert.truthy(last.items:total() > 0)
	end),

	["an admin's request for the next wave runs it"] = hosted(function(host)
		play(host)
		local admin = players.player(1, "admin")
		admin.admin = true
		local wave = Vars.state.wave
		quiet(function()
			NetServer.adminRequest(admin, admin, AdminAction.wave, nil)
		end)
		assert.equal(Vars.state.wave, wave + 1)
		host:frame()
	end),

	["leave gives the globals back as they were, and enter takes them again"] = function()
		Vars.headless = false
		local before = globals.snapshot()
		local vars, core = table.clone(Vars) :: any, table.clone(Core) :: any
		local host = Host.launch()
		play(host)
		host:frame()
		assert.truthy(Groups.build:size() > 0)
		host:leave()
		assert.equal(Host.current(), nil)
		assert.equal(globals.changes(before), {})
		for field in table.clone(Vars) :: any do
			assert.truthy(rawequal((Vars :: any)[field], vars[field]), field)
		end
		for field in table.clone(Core) :: any do
			assert.truthy(rawequal((Core :: any)[field], core[field]), field)
		end
		assert.errors(function()
			host:frame()
		end, "enter() it first")

		host:enter()
		assert.equal(Vars.content, host.content)
		assert.equal(Groups.build:size(), 0)
		local _, last = play(host)
		for _ = 1, 120 do
			host:frame()
		end
		assert.truthy(last.items:total() > 0)
		host:close()
		assert.equal(globals.changes(before), {})
		assert.errors(function()
			host:enter()
		end, "is closed")
	end,

	["the same world and seed run the same, after leaving too"] = hosted(function(host)
		local function run(): { any }
			local source, last = play(host)
			local out: { any } = {}
			for _ = 1, 100 do
				host:frame()
				table.insert(out, last.items:total())
			end
			table.insert(out, source.items:total())
			table.insert(out, Mathf.rand:nextInt())
			return out
		end
		local first = run()
		assert.equal(run(), first)
		host:leave()
		host:enter()
		assert.equal(run(), first)
	end),

	["a reset forgets who was kicked, what was set, and how long the universe has lasted"] = hosted(function(host)
		host:reset(1)
		Vars.netServer.admins:handleKicked("someone", "someone", 1e9)
		Core.settings:put("set", 5)
		Vars.universe.secondsField, Vars.universe.turnField = 70, 3
		assert.truthy(Vars.netServer.admins:getKickTime("someone", "someone") > Time.millis())
		local millis = Time.millis()
		host:reset(1)
		assert.equal(Vars.netServer.admins:getKickTime("someone", "someone"), 0)
		assert.equal(Core.settings:getInt("set", 0), 0)
		assert.equal({ Vars.universe:seconds(), Vars.universe.turnField }, { 0, 0 })
		assert.truthy(Time.timeSinceMillis(millis) >= 60000)
	end),

	["a host whose content was replaced says so"] = function()
		local host = Host.launch()
		assert.truthy(not host:isStale())
		host:leave()
		local other = Host.launch()
		other:close()
		assert.truthy(host:isStale())
		assert.errors(function()
			host:enter()
		end, "launch() a new host")
	end,

	["a launch that fails leaves nothing behind"] = function()
		local before = globals.snapshot()
		local initWorld = Vars.initWorld
		Vars.initWorld = function()
			error("no world today", 0)
		end
		local ok, err = pcall(Host.launch)
		Vars.initWorld = initWorld
		assert.truthy(not ok)
		assert.equal(err, "no world today")
		assert.equal(Host.current(), nil)
		assert.equal(globals.changes(before), {})
	end,

	-- They would go with the first host to leave, and never come back.
	["Host loads every module that listens as it loads"] = function()
		local host = fs.readFile("src/api/Host.luau")
		local missing: { string } = {}
		local function scan(dir: string)
			for _, entry in fs.readDir(dir) do
				local path = `{dir}/{entry}`
				if fs.isDir(path) then
					scan(path)
				elseif string.find(`\n{fs.readFile(path)}`, "\nEvents%.%a+%(") then
					local name = string.match(path, "^src/(.*)%.luau$") :: string
					if not string.find(host, `require("../{name}")`, 1, true) then
						table.insert(missing, name)
					end
				end
			end
		end
		scan("src/core")
		assert.none(missing, "modules that listen as they load")
	end,

	["a launch names the colors and icons that text shows, until it leaves"] = function()
		assert.equal(Colors.get("accent"), nil)
		local host = Host.launch()
		local ok, err = pcall(function()
			for name, color in { accent = Pal.accent, stat = Pal.stat, negstat = Pal.negativeStat } do
				assert.equal(Colors.get(name), color, name)
			end
			local copper = Fonts.getUnicodeStr("copper")
			assert.truthy(copper ~= "")
			assert.equal(utf8.codepoint(copper), Fonts.getUnicode("copper"))
			assert.equal(Team.sharded.emoji, Fonts.getUnicodeStr("sharded"))
			host:leave()
			assert.equal({ Colors.get("accent"), Fonts.getUnicodeStr("copper"), Team.sharded.emoji }, { nil, "", "" })
			host:enter()
			assert.equal(Colors.get("accent"), Pal.accent)
			assert.equal(Fonts.getUnicodeStr("copper"), copper)
			assert.equal(Team.sharded.emoji, Fonts.getUnicodeStr("sharded"))
		end)
		host:close()
		assert.truthy(ok, tostring(err))
	end,

	["enemy bases have their parts where the host has the game's files, and none without"] = function()
		local function parts(): { number }
			local host = Host.launch()
			local bases = Vars.bases
			local found = { bases.cores.size, bases.parts.size }
			host:close()
			return found
		end
		assert.equal(parts(), { 0, 0 })
		baseparts.use(function()
			assert.equal(parts(), { #baseparts.vectors.cores, #baseparts.vectors.parts })
		end)
	end,

	["a host's mods: their content and patches, and one with errors stops the launch"] = function()
		local filesBefore = FileSystem.current
		local function launched(files: { [string]: string }, run: () -> ())
			FileSystem.current = FileSystem.memory()
			for path, text in files do
				Fi.new(`/config/mods/abc/{path}`):writeString(text)
			end
			local ok, err = pcall(run)
			FileSystem.current = filesBefore
			if not ok then
				error(err, 0)
			end
		end
		local meta = '{"name": "abc", "displayName": "Abc", "minGameVersion": "146"}'
		launched({
			["mod.json"] = meta,
			["content/items/tin.json"] = '{"cost": 2}',
			["patches/a.json"] = '{"item": {"copper": {"cost": 9}}}',
		}, function()
			hosted(function(host)
				assert.equal(Vars.mods:list().size, 1)
				assert.equal(Vars.content:item("abc-tin").cost, 2)
				assert.equal(Vars.content:item("copper").cost, 9)
				host:frame()
			end)()
		end)
		launched({ ["mod.json"] = meta, ["content/items/bad.json"] = '{"cost": "dear"}' }, function()
			local before = globals.snapshot()
			local lines = quiet(function()
				local ok, err = pcall(Host.launch)
				if ok then
					(Host.current() :: any):close()
				end
				assert.equal({ ok, err } :: { any }, { false, "ServerLauncher: a mod's content has errors" })
			end)
			assert.truthy(string.find(table.concat(lines, "\n"), "bad.json", 1, true) ~= nil, "the file is told")
			assert.equal(Host.current(), nil)
			assert.equal(globals.changes(before), {})
		end)
	end,
})
