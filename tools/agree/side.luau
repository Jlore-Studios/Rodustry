--!strict
-- Rodustry: original file (GPL-3.0).
-- One of the two worlds that tools/agree holds to each other: the port in a set of modules of its own (bench/loader.luau), and a world in it. The plain one
-- goes without what makes a server fast: every building is updated in every tick (Idle.on), every unit and bullet by its own update.
local fs = require("@lune/fs")
local landing = require("../bases/landing")
local loader = require("../../bench/loader")
local order = require("./order")

export type Scene = {
	-- One of Mindustry's own maps ("default/fork") and how it is played, or a campaign's sector ("serpulo-27", "frozenForest"), or a map as
	-- createWorld takes it (crowd.luau).
	map: string?,
	mode: string?,
	sector: string?,
	made: any?,
	rules: { [string]: any }?,
	seed: number,
	-- What is set and given before the first tick, and what happens in which update.
	first: { any },
	orders: { [number]: { any } },
}

export type Options = {
	-- The checkout it is played by, "" for this one or "build/old/", and as what its modules are compiled (loader.luau).
	root: string,
	as: string,
	-- What it goes without: "rest", "units", "bullets", or "check" to do all and hold each rest to its update (tools/bases/check.luau).
	without: { [string]: boolean },
	-- Whether each rest is over by the clock after a few ticks. After that a building rests again if it says once that it can, where others have
	-- to say it twice, so it shows when one says so too soon.
	eager: boolean?,
	-- Whether it goes without the net under a wake that somebody forgot (Idle's tidy).
	bare: boolean?,
}

export type Side = {
	load: (path: string) -> any,
	world: any,
	step: (length: number) -> (),
	order: (what: any) -> string?,
	-- Saves the game, and goes on with what was saved. What was.
	again: () -> buffer,
	close: () -> (),
}

local ASSETS = "upstream/mindustry/core/assets/"

-- The modules of each side, for its next world: to load them takes longer than most worlds do.
local kept: { [string]: (path: string) -> any } = {}

return function(scene: Scene, options: Options): Side
	local key =
		`{options.root} {options.as} {if next(options.without) == nil then "quick" else "plain"} {options.eager}`
	local fresh = kept[key] == nil
	local loads = kept[key] or loader.new(options.as :: any)
	kept[key] = loads
	local function load(path: string): any
		return loads(options.root .. path)
	end
	local Api = load("src/api")
	local host = load("tests/hostcampaign")
	Api.useFiles(host.read)
	local Groups, Idle = load("src/core/gen/Groups"), load("src/core/entities/Idle")
	if options.without.rest then
		Idle.on = false
	end
	Idle.net = not options.bare
	if options.eager and fresh then
		local ask = Idle.ask
		Idle.ask = function(idle: any, build: any, place: number)
			ask(idle, build, place)
			local untils, clock = idle.untils, idle.clock
			if untils[place] > clock and not idle.pours[place] then
				untils[place] = math.min(untils[place], clock + 1 + (place + idle.pass) % 7)
			end
		end
		Idle.more = function(): boolean
			return false
		end
	end
	local world: any
	if scene.sector ~= nil then
		landing.open(load("src/core/ui/dialogs/PlanetDialog"))
		world = Api.createWorld({
			campaign = { sector = landing.sector(scene.sector) },
			planets = { "serpulo", "erekir" },
			seed = scene.seed,
		})
	else
		world = Api.createWorld({
			map = if scene.map ~= nil
				then buffer.fromstring(fs.readFile(`{ASSETS}maps/{scene.map}.msav`))
				else scene.made,
			mode = scene.mode or "survival",
			rules = scene.rules,
			seed = scene.seed,
		})
	end
	Api.settleClasses()

	local function plainly()
		if options.without.units then
			Groups.unit.fly = nil
		end
		if options.without.bullets then
			Groups.bullet.fly = nil
		end
	end
	plainly()
	-- What is kept to be asked for once is forgotten before every update, so what is out of date on the quick side is found fresh on this one.
	local Vars = load("src/core/Vars")
	local function forget()
		for _, build in Groups.build do
			if build.near then
				build.near = false
			end
			if rawget(build, "boostedOnes") ~= nil then
				build.boostedOnes = nil
			end
		end
		table.clear(Vars.indexer.kept)
		local pathfinder, control = Vars.pathfinder, Vars.controlPath
		for _, path in pathfinder.mainList do
			path.nextsCompleted = -1
		end
		if control ~= nil and control.rays ~= nil then
			table.clear(control.rays)
		end
	end
	local lib, updates = load("tools/parity/lib"), 0
	local self: Side
	local give = order(load, function(): any
		return self.world
	end)
	local NetConnection = load("src/core/net/NetConnection")
	-- Whoever has no connection the server takes for gone (NetServer.sync), so who joins gets one that sends nothing.
	local function does(what: any): string?
		local refused = give(what)
		if what["do"] == "player" then
			for _, player in Groups.player do
				if player.con == nil then
					local con = setmetatable({}, NetConnection)
					NetConnection.construct(con, "nobody")
					con.send = function() end
					con.close = function() end
					player.con = con
				end
			end
		end
		return refused
	end
	self = {
		load = load,
		world = world,
		step = function(length: number)
			if options.without.kept then
				forget()
			end
			-- What the players hold down, as their games send it every few ticks.
			if updates % 4 == 0 then
				lib.hold()
			end
			updates += 1
			self.world:step(length, length)
		end,
		order = does,
		again = function(): buffer
			local campaign = scene.sector ~= nil
			local saved = if campaign then self.world:saveCampaign() else self.world:save()
			self.world:close()
			self.world = if campaign
				then Api.createWorld({
					campaign = { state = saved },
					planets = { "serpulo", "erekir" },
					seed = scene.seed,
				})
				else Api.loadWorld(saved, { seed = scene.seed })
			plainly()
			return saved
		end,
		close = function()
			self.world:close()
		end,
	}
	for _, what in scene.first do
		local problem = does(what)
		if problem ~= nil then
			print(`  {what["do"]} fails: {problem}`)
		end
	end
	return self
end
