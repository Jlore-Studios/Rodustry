--!strict
-- Rodustry: original file (GPL-3.0).
-- Hours of play, with a server and its players' clients in one process (Soak.luau).
--
--   lune run tools/soak                              two players in survival, 10 minutes of the game
--   lune run tools/soak mode=hexPvp players=4 minutes=60 length=4
--
-- mode      survival, attack, sandbox, pvp, hexPvp, towerDefense or campaign
-- maps      as the place's attribute has them (roblox/server/Playlist)
-- players   1 to 4
-- seed      what they do follows from it
-- minutes   of the game
-- length    ticks in each update: 1 to 4, or 0 for updates that come late
-- uneven    1: the clients' frames are of any length, and not of whole ticks
-- every     minutes from one comparison of the worlds to the next
-- round     minutes from one end of a round to the next, which the soak brings about; 0 for never: the players lose, or
--           win if there is an enemy's core. In a campaign its owner goes to another sector then
-- place     minutes from one thing that the owner's scripts do to the next (place.luau); 0 for nothing
-- owner     seconds from one thing that a campaign's owner asks of the server to the next (owner.luau); 0 for nothing
-- restart   minutes from one server to the next, which goes on with what the last one kept; 0 for one server
-- build     how many times faster everyone builds: more buildings, of more kinds, in the same minutes
-- zoo       1: units of any kind come, with any status, for the players and against them
-- plots     how many buildings of any kind the server puts down near each player's core every ten seconds; 0 for none
-- watch     1: every update that a resting building is spared is held to what is made up for it, all the time (tools/bases)
-- fresh     from how many teams on a server looks for targets by its lists and squares, while whatever it keeps or finds on a short way is
--           asked anew, on each side (fresh.luau); 0 for not
-- steady    from how many entities on units that go on as they went aren't in each snapshot (src/net/Steady); 0 for never
-- parts     in how many parts a snapshot is written (src/api/Connections.PARTS)
-- loss      of a hundred unreliable events, how many are lost
-- delay     ticks that everything is on its way
-- fill      what the cores are filled up to of each item, so that there is something to build with; 0 for nothing
-- as        native, or server, as a Roblox server compiles the modules: they load faster and run slower (bench/loader.luau)
-- sector    a campaign's, as serpulo-27 or a preset's name
-- planets   a campaign's, with commas between them; serpulo if there are none
--
-- It prints a line for each comparison: the time that a tick takes the server and the clients, the memory once collected, the
-- last entity's id, and how much there is in the world. In the end: what went wrong, and what was different.
local process = require("@lune/process")
local collected = require("../tests/collected")
local place = require("@self/place")
local Soak = require("@self/Soak")

local given: { [string]: string } = {
	mode = "survival",
	maps = "",
	players = "2",
	seed = "1",
	minutes = "10",
	length = "1",
	uneven = "0",
	every = "2",
	round = "0",
	place = "0",
	owner = "0",
	restart = "0",
	build = "1",
	zoo = "0",
	plots = "0",
	watch = "0",
	fresh = "0",
	steady = "0",
	parts = "1",
	loss = "0",
	delay = "0",
	sector = "",
	planets = "",
	fill = "2000",
	as = "native",
}
for _, arg in process.args do
	local name, value = string.match(arg, "^(%w+)=([%w_,%-%.]+)$")
	if name == nil or given[name] == nil then
		error(`{arg} is none of what this file's header lists`, 0)
	end
	given[name] = value
end
local function number(name: string): number
	return tonumber(given[name]) or error(`{name} is a number`, 0)
end

local began = os.clock()
local planet, id = string.match(given.sector, "^(%a+)%-(%d+)$")
local soak = Soak.new({
	mode = given.mode,
	maps = given.maps,
	players = number("players"),
	seed = number("seed"),
	length = number("length"),
	place = number("place") * 3600,
	owner = number("owner") * 60,
	rules = if number("build") ~= 1 then { buildSpeedMultiplier = number("build") } else nil,
	uneven = number("uneven") == 1,
	zoo = number("zoo") == 1,
	plots = number("plots"),
	watch = number("watch") == 1,
	fresh = number("fresh"),
	loss = number("loss"),
	delay = number("delay"),
	fill = number("fill"),
	steady = number("steady"),
	parts = number("parts"),
	as = given.as,
	sector = if planet ~= nil
		then { planet = planet, id = tonumber(id) }
		elseif given.sector ~= "" then given.sector
		else nil,
	planets = if given.planets ~= "" then string.split(given.planets, ",") else nil,
})
print(`{math.round(os.clock() - began)} s to load`)

local minutes, every, round = number("minutes"), number("every"), number("round")
local restart = number("restart")
local ended, servers = 0, 0
while soak.ticks < minutes * 3600 do
	soak.took, soak.clientsTook = 0, 0
	local from = soak.ticks
	soak:run(every * 3600)
	local ticks = soak.ticks - from
	local server, clients = soak.took / ticks * 1000, soak.clientsTook / ticks * 1000
	local held = soak:hold()
	soak:rests(20)
	local Groups = soak.server.Groups
	print(
		string.format(
			"minute %.0f: round %d, a tick %.2f ms, clients %.2f ms, %.1f MB, id %d, %d buildings, %d units, wave %d%s",
			soak.ticks / 3600,
			soak.rounds,
			server,
			clients,
			collected() / 1024,
			soak.EntityGroup.lastId,
			Groups.build:size(),
			Groups.unit:size(),
			soak.server.Vars.state.wave,
			if held then "" else ", not compared"
		)
	)
	if restart > 0 and soak.ticks // (restart * 3600) > servers then
		servers = soak.ticks // (restart * 3600)
		place.restart(soak)
	end
	if round > 0 and soak.ticks // (round * 3600) > ended then
		ended = soak.ticks // (round * 3600)
		if given.mode == "campaign" then
			soak:travel()
		elseif ended % 2 == 0 and soak:enemy() ~= nil then
			soak:lose(soak:enemy())
		else
			soak:lose()
		end
	end
end
local placed = {}
for what, count in soak.placed do
	table.insert(placed, `{what} {count}`)
end
table.sort(placed)
print("the place: " .. table.concat(placed, ", "))
local did = {}
for _, seat in soak.seats do
	for what, count in seat.acts.done do
		did[what] = (did[what] or 0) + count
	end
end
local lines = {}
for what, count in did do
	table.insert(lines, `{what} {count}`)
end
table.sort(lines)
print("done: " .. table.concat(lines, ", "))
lines = {}
for what, count in soak.heardOf do
	table.insert(lines, `{what} {count}`)
end
table.sort(lines)
print("heard: " .. table.concat(lines, ", "))
soak:close()
lines = {}
for what, count in soak.spared do
	table.insert(lines, `{what} {count}`)
end
table.sort(lines)
soak:print()
if number("fresh") > 0 then
	local asked = {}
	for what, count in soak.asked do
		table.insert(asked, `{what} {count}`)
	end
	table.sort(asked)
	print("asked anew: " .. table.concat(asked, ", "))
end
print("spared: " .. table.concat(lines, ", "))
print(`{math.round(os.clock() - began)} s`)
