--!strict
-- Rodustry: original file (GPL-3.0).
-- What the players are told of a round in Rodustry's own modes, Hex PvP and Tower Defense (docs/API.md, "Rounds"): their
-- events in words, the line on every screen that says how the round stands, and the command that lets the players of
-- Tower Defense vote on taking down a building that another one built.
--
-- Upstream's clients show all of it as it is: they are packets that its own servers' plugins send.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Groups = require(core:WaitForChild("gen"):WaitForChild("Groups")) :: any
local JsonIO = require(core:WaitForChild("io"):WaitForChild("JsonIO")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Modes = {}

-- The command: "/break" calls a vote on the building under the player's cursor, or on a phone on the one they tapped last.
-- "/break y" and "/break n" are votes.
Modes.COMMAND = "break"
-- How many places the end of a Hex PvP round lists, and for how many seconds a player sees what befell them.
Modes.PLACES, Modes.TOAST_SECONDS = 10, 5

local OVER = {
	timer = "The time is up.",
	lastPlayer = "One player is left.",
	empty = "Nobody is left.",
}

-- What each mode is about. Upstream's say it in a dialog that only who hosts a game sees.
local GOALS: { [string]: string } = {
	hexPvp = "[accent]Hex PvP.[] Every player has a hex. Destroy the core of another, a player's or one that nobody has, "
		.. "and that is yours too. Whoever has the most when the time is up wins, or whoever is left.\n"
		.. "If your last core falls, or you leave, you are out until the next round.",
	towerDefense = "[accent]Tower Defense.[] The enemies follow the path to the core. Build turrets beside it, since "
		.. "nothing can stand on it, and hold off as many waves as you can.\n"
		.. "Only who built something takes it down: point at it, or tap it, and write [accent]/break[] to ask the others.",
	survival = "[accent]Survival.[] Mine, build and defend the core. Each wave of enemies is stronger than the last.",
	attack = "[accent]Attack.[] You are all one team. Destroy the enemy's cores, and keep your own.",
	pvp = "[accent]PvP.[] Destroy the other teams' cores, and keep your own.",
	sandbox = "[accent]Sandbox.[] Build what you like: it costs nothing.",
}

local function time(ticks: number): string
	local seconds = math.max(0, math.ceil(ticks / 60))
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- How the round ended, or nil if this event isn't the end of one.
function Modes.over(event: any): string?
	if event.type == "towerRoundOver" then
		local waves = if event.waves == 1 then "1 wave" else `{event.waves} waves`
		return `[scarlet]The core has fallen.[]\nYou held off {waves} on {event.map}, for {time(event.elapsed)}.`
	elseif event.type ~= "hexRoundOver" then
		return nil
	end
	local lines = { `[accent]The round is over.[] {OVER[event.reason] or ""}` }
	for i, row in event.placements do
		if i > Modes.PLACES then
			table.insert(lines, `[lightgray]and {#event.placements - Modes.PLACES} more[]`)
			break
		end
		local held = if row.fell ~= nil
			then `[lightgray]out at {time(row.fell)}[]`
			elseif row.hexes == 1 then "1 hex"
			else `{row.hexes} hexes`
		table.insert(lines, `[accent]{row.place}.[] {row.name}: {held}`)
	end
	return table.concat(lines, "\n")
end

local function nameOf(players: { any }, id: string): string
	for _, player in players do
		if player.id == id then
			return player.name
		end
	end
	return "someone who left"
end

-- What whoever enters a world is told of it in the chat: what there is to do.
function Modes.goal(world: any): string?
	if Vars.state:isCampaign() then
		-- A sector has objectives of its own, on the screen.
		return nil
	end
	local round = world:status().round
	return GOALS[if round ~= nil then round.mode else Vars.state.rules:mode().name]
end

-- What an event tells everyone in the chat, or nil. shown gives a player's name as the chat has it, by their id.
function Modes.chat(event: any, players: { any }, shown: ((id: string, name: string) -> string)?): string?
	if event.type == "breakVote" then
		local who = nameOf(players, event.player)
		if shown ~= nil then
			who = shown(event.player, who)
		end
		return `[accent]{who}[] wants to take down the building at {event.x}, {event.y}, which another player built. `
			.. `It takes {event.needed} votes: [accent]/{Modes.COMMAND} y[] or [accent]/{Modes.COMMAND} n[].`
	elseif event.type == "breakVoteOver" then
		return if event.passed
			then `The vote passed: anyone may take down the building at {event.x}, {event.y}.`
			else `The vote failed: the building at {event.x}, {event.y} stays its builder's.`
	end
	return nil
end

local function byId(id: string): any
	return Groups.player:find(function(player: any): boolean
		return player:uuid() == id
	end)
end

-- Where in the world an event has everyone look, as a ping of the player whose vote it is, or nil.
function Modes.ping(event: any): any
	local player = if event.type == "breakVote" then byId(event.player) else nil
	if player == nil then
		return nil
	end
	local tilesize = Vars.tilesize
	return {
		call = "pingLocation",
		player = player,
		x = event.x * tilesize,
		y = event.y * tilesize,
		text = `/{Modes.COMMAND}`,
	}
end

-- What an event tells this player, one of world:players(), or nil.
function Modes.toast(event: any, player: any): string?
	if event.type == "playerOut" and event.player == player.id then
		return "[scarlet]You are out.[] You watch until the next round."
	elseif event.type == "hexCaptured" and event.to == player.team then
		return "[accent]A hex is yours.[]"
	elseif event.type == "hexCaptured" and event.from == player.team then
		return "[scarlet]You lost a hex.[]"
	end
	return nil
end

-- What has a player's client show how the round stands: the mission of its rules, which the box in the corner has in place
-- of the waves, on a screen of any size. Upstream's setHudText would stand over the player's core on a small one, since that
-- keeps room for a boss's health above it. The next world's rules have none.
local function mission(text: string): any
	return { call = "setRule", rule = "mission", jsonData = JsonIO.write(text) }
end

-- How the round stands for each of these, of world:players() and world:watchers(), by id, as the packet that shows it: the time left and their hexes. Nil in
-- other modes, whose waves the game shows by itself.
function Modes.standing(world: any, players: { any }): { [string]: any }?
	local round = world:status().round
	if round == nil or round.left == nil then
		return nil
	end
	local held: { [string]: number } = {}
	for _, hex in world:hexes() do
		held[hex.team] = (held[hex.team] or 0) + 1
	end
	local clock = if round.running then `{time(round.left)} left` else "The round is over"
	local out = {}
	for _, player in players do
		local hexes = held[player.team] or 0
		local own = if player.watches ~= nil
			then `Their hexes: [accent]{hexes}[]`
			elseif player.everything ~= nil then ""
			elseif hexes > 0 then `Your hexes: [accent]{hexes}[]`
			elseif round.running then "[lightgray]You are watching. The next round has a place for you.[]"
			else ""
		out[player.id] = mission(`{clock}\n{own}`)
	end
	return out
end

-- Where in the world this player looks first, or nil if their client knows. It begins at their core, if their team has one
-- as the world loads, or else in the corner of the map. Rodustry's own modes give them their team later, and a phone's
-- camera doesn't follow their unit: the unit follows it, out of the map. Without a core it is the first hex of whoever has
-- the most, or the middle.
function Modes.view(world: any, id: string): (number?, number?)
	local player = byId(id)
	if player == nil then
		return nil, nil
	end
	local own = player.team:core()
	if own ~= nil then
		if world:status().round ~= nil then
			return own.x, own.y
		end
		return nil, nil
	end
	local played: { [string]: boolean } = {}
	for _, one in world:players() do
		played[one.team] = true
	end
	local x, y, most = Vars.world:width() // 2, Vars.world:height() // 2, 0
	local first: { [string]: any }, held: { [string]: number } = {}, {}
	for _, hex in world:hexes() do
		if played[hex.team] then
			first[hex.team] = first[hex.team] or hex
			held[hex.team] = (held[hex.team] or 0) + 1
			if held[hex.team] > most then
				most = held[hex.team]
				x, y = first[hex.team].x, first[hex.team].y
			end
		end
	end
	return x * Vars.tilesize, y * Vars.tilesize
end

-- Puts the command on a new world's server, if its mode has votes. call calls one, as world:apply does. taps has the tile
-- that each player tapped last, by their id.
function Modes.serve(world: any, call: (id: string, intent: any) -> (boolean, string?), taps: { [string]: any })
	local round = world:status().round
	if round == nil or round.mode ~= "towerDefense" then
		return
	end
	Vars.netServer.clientCommands:register(
		Modes.COMMAND,
		"[y/n]",
		"Vote to let anyone take down the building you point at or tapped.",
		function(args: { string }, player: any)
			local answer = if args[1] == nil then nil else string.lower(args[1])
			local ok, why
			if answer == nil then
				local tilesize = Vars.tilesize
				-- Tile's middles are whole numbers of tiles (World.toTile).
				local tile = { x = math.round(player.mouseX / tilesize), y = math.round(player.mouseY / tilesize) }
				if player.con.mobile then
					-- Their pointer is where their finger was last: on the chat's button.
					tile = taps[player:uuid()]
					if tile == nil then
						player:sendMessage("[scarlet]Tap the building first.")
						return
					end
				end
				ok, why = call(player:uuid(), { type = "breakVote", tile = tile })
			elseif answer == "y" or answer == "n" then
				ok, why = world:apply(player:uuid(), { type = "castBreakVote", yes = answer == "y" })
			else
				player:sendMessage("[scarlet]Vote either 'y' (yes) or 'n' (no).")
				return
			end
			if not ok then
				-- The API says it of "the player", to its host.
				local said = string.gsub(
					string.gsub(
						string.gsub(why :: string, "the player isn't", "you aren't"),
						"the player has",
						"you have"
					),
					"the player",
					"you"
				)
				player:sendMessage(`[scarlet]{string.upper(string.sub(said, 1, 1))}{string.sub(said, 2)}.`)
			end
		end
	)
end

return table.freeze(Modes)
