--!strict
-- Rodustry: original file (GPL-3.0).
-- A soak (tools/soak/Soak.luau) whose players have a screen (sight.luau), and with it all that a client leaves out, does later or keeps. After
-- each stretch each of them is held to the server, and what they draw to the same moment drawn from nothing.
--
--   local mirror = Mirror.new({ mode = "survival", players = 2, seed = 1 })
--   mirror.soak:run(3600)
--   mirror:hold()
--   mirror.found             what was seen, by its kind: how often, and the first time
--   mirror:close()
--
-- plain: how many of the players, from the last, have no screen and none of those shortcuts: the port as it was. What is different for them as
-- well, where another one looks, is no fault of a shortcut.
local fs = require("@lune/fs")
local loader = require("../../bench/loader")
local Soak = require("../soak/Soak")

-- A module that is first asked for as a floor is drawn ahead (FloorRenderer.cacheAhead) is read in a coroutine, and Lune's files let
-- others run meanwhile, with the floor's batch in place. Roblox's require doesn't. So all files are read before.
local files: { [string]: string } = {}
local function gather(folder: string)
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if string.sub(name, -5) == ".luau" then
			files[path] = fs.readFile(path)
		elseif fs.isDir(path) then
			gather(path)
		end
	end
end
local function readAll()
	if next(files) ~= nil then
		return
	end
	for _, folder in { "src", "roblox" } do
		gather(folder)
	end
	loader.fs = {
		isFile = function(path: string): boolean
			return files[path] ~= nil or fs.isFile(path)
		end,
		readFile = function(path: string): string
			return files[path] or fs.readFile(path)
		end,
	}
end

local Mirror = {}
Mirror.__index = Mirror

export type Options = Soak.Options & {
	plain: number?,
	-- The screen, in pixels.
	width: number?,
	height: number?,
	-- By player, for how many ticks at most the world isn't drawn.
	waits: { number }?,
	crowd: number?,
	-- How many places each one looks at in a hold.
	places: number?,
}

type Found = { count: number, first: string }
export type Mirror = any

-- How often a building is read for its gauges, and how many ticks apart. A block snapshot comes every six seconds.
local READS, APART = 14, 30
-- How far apart what the server had and what a client had may be, as a part of what fits in.
local OFF = 0.12

function Mirror.new(options: Options): Mirror
	readAll()
	local players = options.players or 1
	local plain = options.plain or 0
	local given: any = table.clone(options)
	given.sight = function(i: number): { [string]: any }?
		if i > players - plain then
			return nil
		end
		local waits = options.waits or {}
		return {
			width = options.width or 1280,
			height = options.height or 720,
			waits = waits[i] or 0,
			crowd = options.crowd,
		}
	end
	local soak = Soak.new(given)
	return setmetatable(
		{ soak = soak, options = options, found = {} :: { [string]: Found }, order = {} :: { string }, looks = 0 },
		Mirror
	)
end

function Mirror.note(self: Mirror, kind: string, text: string)
	local found = self.found[kind]
	if found == nil then
		found = { count = 0, first = `tick {self.soak.ticks}, {text}` }
		self.found[kind] = found
		table.insert(self.order, kind)
	end
	found.count += 1
end

type Range = { block: string, least: { [string]: number }, most: { [string]: number }, reads: number }

local function widen(ranges: { [number]: Range }, read: { [number]: any })
	for pos, gauge in read do
		local range = ranges[pos]
		if range == nil then
			range = { block = gauge.block, least = {}, most = {}, reads = 0 }
			ranges[pos] = range
		elseif range.block ~= gauge.block then
			range.block = "changed"
			continue
		end
		range.reads += 1
		for name, value in gauge.numbers do
			range.least[name] = math.min(range.least[name] or value, value)
			range.most[name] = math.max(range.most[name] or value, value)
		end
	end
end

-- What is apart between two sides' ranges, by position and number.
local function apart(
	server: { [number]: Range },
	client: { [number]: Range }
): { [string]: { kind: string, text: string } }
	local out = {}
	for pos, mine in server do
		local theirs = client[pos]
		if theirs == nil or mine.reads < READS or theirs.reads < READS or mine.block ~= theirs.block then
			continue
		end
		if mine.block == "changed" or string.match(mine.block, "^build%d") ~= nil then
			continue
		end
		local names = {}
		for name in mine.least do
			names[name] = true
		end
		for name in theirs.least do
			names[name] = true
		end
		for name in names do
			-- What one side never had is none of it. An item that it had for some reads only is one that comes and goes.
			local least, most = mine.least[name] or 0, mine.most[name] or 0
			local least2, most2 = theirs.least[name] or 0, theirs.most[name] or 0
			if least - most2 > OFF or least2 - most > OFF then
				out[`{pos} {name}`] = {
					kind = `{mine.block}'s {name}`,
					text = string.format(
						"%d, %d: %.3g to %.3g, client %.3g to %.3g",
						bit32.arshift(pos, 16),
						bit32.band(pos, 0xffff),
						least,
						most,
						least2,
						most2
					),
				}
			end
		end
	end
	return out
end

-- What there is much less or more of on a client than on the server, over all reads.
local function thinned(server: { [string]: number }, client: { [string]: number }, out: { [string]: any })
	local kinds = table.clone(server)
	for kind in client do
		kinds[kind] = kinds[kind] or 0
	end
	for kind, count in kinds do
		local mine = client[kind] or 0
		if math.max(count, mine) >= READS and math.abs(count - mine) > math.max(count, mine) / 2 then
			out[kind] = { kind = `{kind}, how many`, text = `at a time {count / READS}, client {mine / READS}` }
		end
	end
end

local function run(self: Mirror, ticks: number)
	local soak = self.soak
	local till = soak.ticks + ticks
	while soak.ticks < till do
		soak:step(true)
	end
end

type Viewer = { seat: any, box: { number } }

local function teamOf(seat: any): number
	return seat.load("src/core/Vars").player.team.id
end

-- What is apart in each viewer's box: for their own client, and for one without a screen.
local function read(self: Mirror, viewers: { Viewer }, plain: any): { { own: any, plain: any } }?
	local soak = self.soak
	local all: { any }, round = {}, soak.rounds
	for i in viewers do
		all[i] = { server = {}, own = {}, plain = {}, crowds = { server = {}, own = {}, plain = {} } }
	end
	for _ = 1, READS do
		for i, viewer in viewers do
			local team = teamOf(viewer.seat)
			widen(all[i].server, soak.load("tools/mirror/gauge")(viewer.box))
			widen(all[i].own, viewer.seat.load("tools/mirror/gauge")(viewer.box))
			if plain ~= nil then
				widen(all[i].plain, plain.load("tools/mirror/gauge")(viewer.box))
				plain.load("tools/mirror/crowd")(viewer.box, all[i].crowds.plain, team)
			end
			soak.load("tools/mirror/crowd")(viewer.box, all[i].crowds.server, team)
			viewer.seat.load("tools/mirror/crowd")(viewer.box, all[i].crowds.own, team)
		end
		run(self, APART)
	end
	if soak.rounds ~= round or soak.overAt ~= nil then
		return nil
	end
	local out = {}
	for i in viewers do
		out[i] = {
			own = apart(all[i].server, all[i].own),
			plain = if plain ~= nil then apart(all[i].server, all[i].plain) else {},
		}
		thinned(all[i].crowds.server, all[i].crowds.own, out[i].own)
		-- In a fog the server doesn't tell one of another team what this one sees.
		if plain ~= nil and (not soak.server.Vars.state.rules.fog or teamOf(plain) == teamOf(viewers[i].seat)) then
			thinned(all[i].crowds.server, all[i].crowds.plain, out[i].plain)
		end
	end
	return out
end

-- Holds what each player's camera sees to the server and to those without a screen. What is apart has to be so twice, some seconds
-- from each other: a pump or a crafter that has just come into view has another amount for a while (docs/lanes/horizon.md).
local function gauges(self: Mirror)
	local soak = self.soak
	local viewers: { Viewer } = {}
	local plain: any = nil
	for _, seat in soak.seats do
		if not seat.client.playing() then
			continue
		elseif seat.sight == nil then
			plain = seat
			continue
		end
		local camera = seat.load("src/core/arc/Core").camera
		local x, y = camera.position.x, camera.position.y
		local width, height = camera.width / 2, camera.height / 2
		table.insert(viewers, { seat = seat, box = { x - width, y - height, x + width, y + height } })
	end
	local first = read(self, viewers, plain)
	local second = if first ~= nil then read(self, viewers, plain) else nil
	if first == nil or second == nil then
		return
	end
	for i, viewer in viewers do
		self.looks += 1
		for key, one in second[i].own do
			if first[i].own[key] == nil then
				continue
			end
			local kind = if plain == nil
				then "in view"
				elseif second[i].plain[key] ~= nil or first[i].plain[key] ~= nil then "in view, plain too"
				else "in view, only with shortcuts"
			self:note(`{kind}: {one.kind}`, `{viewer.seat.name}: {one.text}`)
		end
		for key, one in second[i].plain do
			if first[i].plain[key] ~= nil and second[i].own[key] == nil then
				self:note(`in view, only plain: {one.kind}`, `{plain.name}: {one.text}`)
			end
		end
	end
end

-- What was drawn from what was kept, against nothing kept, for each player.
function Mirror.pictures(self: Mirror)
	for _, seat in self.soak.seats do
		if seat.sight == nil or not seat.client.playing() then
			continue
		end
		local ok, texts = xpcall(seat.sight.look, debug.traceback)
		if not ok then
			self:note(`{seat.name}'s look failed`, tostring(texts))
			continue
		end
		self.looks += 1
		for _, text in texts :: { string } do
			local kind =
				string.gsub(string.match(text, "^(.-) at %-?%d") or string.match(text, "^(.-):") or text, "%d+", "#")
			self:note(`picture: {kind}`, `{seat.name}: {text}`)
		end
	end
end

function Mirror.hold(self: Mirror): boolean
	local soak = self.soak
	-- In the midst of it all: what was drawn at that moment.
	self:pictures()
	local held = soak:hold()
	for _, seat in soak.seats do
		if seat.sight ~= nil then
			seat.sight.stand(true)
		end
		if seat.client.playing() then
			seat.acts.rest()
		end
	end
	for place = 1, self.options.places or 2 do
		for i, seat in soak.seats do
			if seat.sight ~= nil and seat.client.playing() then
				seat.sight.jump()
				seat.sight.zoom(({ 1.5, 3, 0.75, 4 })[(place + i) % 4 + 1])
			end
		end
		run(self, 90)
		self:pictures()
		-- The first block snapshot after what the camera shows came live.
		run(self, 60 * 7)
		gauges(self)
		self:pictures()
	end
	for _, seat in soak.seats do
		if seat.sight ~= nil then
			seat.sight.stand(false)
		end
		seat.acts.busy = true
	end
	return held
end

-- Puts a player into the next team that has a core, as an admin does.
function Mirror.turncoat(self: Mirror)
	local soak = self.soak
	local Groups, Vars = soak.server.Groups, soak.server.Vars
	self.turned = (self.turned or 0) % #soak.seats + 1
	local name = soak.seats[self.turned].name
	for _, player in Groups.player do
		if string.find(player.name, name, 1, true) == nil then
			continue
		end
		local teams = {}
		for _, data in Vars.state.teams:getActive() do
			if data:hasCore() then
				table.insert(teams, data.team)
			end
		end
		table.sort(teams, function(a: any, b: any): boolean
			return a.id < b.id
		end)
		local to = teams[1]
		for _, team in teams do
			if team.id > player.team.id then
				to = team
				break
			end
		end
		if to ~= nil then
			player:setTeam(to)
		end
		return
	end
end

function Mirror.print(self: Mirror)
	self.soak:print()
	print(`{self.looks} looks`)
	table.sort(self.order, function(a: string, b: string): boolean
		return a < b
	end)
	for _, kind in self.order do
		local found = self.found[kind]
		print(`SEEN {kind}, {found.count} times: {found.first}`)
	end
end

function Mirror.close(self: Mirror)
	self.soak:close()
end

return Mirror
