--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server for tools/play (run.sh starts it): `lune run tools/play/server <port>`. It has one player's
-- seat, and it stands still but for what it is asked:
--
--   POST /       a list of intents, as Plain has them. The server takes them, ticks once, and answers with what it fired
--                at the player and what it says of itself.
--   POST /eval   Luau, which it runs with Vars, Call, Groups, Team and game (roblox/server/Game) at hand, and module(path)
--                as client.luau has it. Answers with what that returns. What it puts in the table `kept` is there for the
--                next one.
local luau = require("@lune/luau") :: any
local net = require("@lune/net") :: any
local process = require("@lune/process") :: any

local Call = require("../../src/core/gen/Call") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local place = require("../../tests/roblox/place")
local rounds = require("../../roblox/server/Rounds")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any
local Version = require("../../src/core/core/Version") :: any

local it = place.new()
local server = it.server
local Plain = server.load("roblox/shared/Plain")
local fired: { any } = {}
for _, name in { "Events", "Packets", "Snapshots" } do
	it.remotes[name].FireClient = function(_remote: any, _player: any, ...: any)
		table.insert(fired, { remote = name, args = { ... } })
	end
end

local game_: any
local texts = server
	.load("roblox/server/Texts")
	.new(server.load("roblox/server/TextFilter").new(), it.clock, function(player: any, why: string, intent: any)
		game_:refuse(player, why, intent)
	end)
local link = server.load("roblox/server/Link").new(function(player: any, intent: buffer)
	game_:take(player, intent)
end, it.clock)
Version.init(Version.RODUSTRY)
game_ = server.load("roblox/server/Game").new({
	link = link,
	texts = texts,
	clock = it.clock,
	rounds = rounds,
	name = "Rodustry",
	most = 12,
})
local player = { UserId = 7, Name = "ana", DisplayName = "Ana", LocaleId = "en-us" }

local environment = {
	Vars = Vars,
	Call = Call,
	Groups = Groups,
	Team = Team,
	game = game_,
	kept = {},
	module = function(path: string): any
		return (require :: any)(`../../src/core/{path}`)
	end,
}

local function evaluate(code: string): string
	local run = luau.load(code, { environment = environment })
	local answer = run()
	return tostring(answer)
end

local function tick(body: string): string
	if body ~= "" then
		for _, intent in Plain.decode(buffer.fromstring(body)) do
			it.remotes.Intents.OnServerEvent:fire(player, intent)
		end
	end
	it.now += 1 / 60
	game_:tick()
	local sent = fired
	fired = {}
	return buffer.tostring(Plain.encode({ about = it.remotes.About.Value, fired = sent }))
end

net.serve(assert(tonumber(process.args[1]), "a port"), function(request: any): any
	local ok, out = xpcall(if request.path == "/eval" then evaluate else tick, debug.traceback :: any, request.body)
	return { status = if ok then 200 else 500, body = tostring(out) }
end)
print("ready")
