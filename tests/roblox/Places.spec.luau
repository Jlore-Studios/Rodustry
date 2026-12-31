--!strict
-- Rodustry: original file (GPL-3.0).
-- docs/API.md, "Places": who builds a place reads only that. So what it names is there, what is there it names, its project's
-- folders exist, and its script runs.

local assert = require("../assert")
local campaigns = require("./campaigns")
local Base64Coder = require("../../src/core/arc/util/serialization/Base64Coder")
local Core = require("../../src/core/arc/Core") :: any
local fs = require("@lune/fs")
local hosted = require("./hosted")
local json = require("../../tools/json")
local host = require("./host")
local keep = require("../keep")
local messaging = require("./messaging")
local luau = require("@lune/luau")
local MenuFragment = require("../../src/core/ui/fragments/MenuFragment") :: any
local PausedDialog = require("../../src/core/ui/dialogs/PausedDialog") :: any
local Vars = require("../../src/core/Vars") :: any

local text = fs.readFile("docs/API.md")
text = string.sub(
	text,
	string.find(text, "\n## Places\n", 1, true) :: number,
	string.find(text, "\n## The API by itself\n", 1, true)
)

-- What stands under a heading, up to the next one of its level or a higher one.
local function under(heading: string): string
	local level = #(string.match(heading, "^#+") :: string)
	local out, on, code = {}, false, false
	for _, line in string.split(text, "\n") do
		code = code ~= (string.sub(line, 1, 3) == "```")
		local marks = if code then nil else string.match(line, "^(#+) ")
		if marks ~= nil and #marks <= level then
			on = line == heading
		elseif on then
			table.insert(out, line)
		end
	end
	assert.truthy(#out > 0, heading)
	return table.concat(out, "\n")
end

local function code(of: string, language: string): string
	return string.match(of, "```" .. language .. "\n(.-)\n```") :: string
end

local function sorted(names: { [string]: any }): { string }
	local out = {}
	for name in names do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

-- The names that a pattern finds.
local function found(of: string, pattern: string): { string }
	local out: { [string]: any } = {}
	for name in string.gmatch(of, pattern) do
		out[name] = true
	end
	return sorted(out)
end

-- The names in the first column of a section's tables that have this over it, each a `name` or a `name(what it takes)`.
local function rows(of: string, head: string): { string }
	local out: { [string]: any } = {}
	local table_: string? = nil
	for _, line in string.split(of, "\n") do
		local first = string.match(line, "^| ([^|]+) |")
		if first == nil then
			-- What is under the head is no end of the table.
			table_ = if string.sub(line, 1, 1) == "|" then table_ else nil
		elseif table_ == nil then
			table_ = first
		elseif table_ == head then
			for name in string.gmatch(first, "`([%w:]+)[^`]*`") do
				out[name] = true
			end
		end
	end
	assert.truthy(next(out) ~= nil, head)
	return sorted(out)
end

local function setOf(names: { string }): { string }
	local out: { [string]: any } = {}
	for _, name in names do
		out[name] = true
	end
	return sorted(out)
end

-- What a place requires.
local function serverModule(): any
	local Server
	hosted.setup(function(it)
		Server = it.Server
	end)
	return Server
end

return keep({ Core, Vars }, {
	["the project's folders are there, and are what the demo has"] = function()
		local function paths(tree: any, prefix: string, into: { [string]: any }): { [string]: any }
			for name, child in tree do
				if name == "$path" then
					into[prefix] = if type(child) == "table" then child.optional else child
				elseif type(child) == "table" and string.sub(name, 1, 1) ~= "$" then
					paths(child, `{prefix}/{name}`, into)
				end
			end
			return into
		end
		local given = paths((json.decode(code(under("### Your project"), "json")) :: any).tree, "", {})
		local demo = paths((json.decode(fs.readFile("demo.project.json")) :: any).tree, "", {})
		assert.equal(given["/ServerScriptService/MyServer"], "server.server.luau")
		given["/ServerScriptService/MyServer"] = nil
		-- The demo's own script, and its packs, which are no option of anyone else's.
		demo["/ServerScriptService/RodustryDemo"], demo["/ServerStorage/RodustryPacks"] = nil, nil
		for where, path in given do
			local own = string.match(path, "^rodustry/(.+)$") :: string
			assert.equal(own, demo[where], where)
			assert.truthy(string.sub(own, 1, 6) == "build/" or fs.isDir(own), own)
		end
		assert.equal(sorted(given), sorted(demo))
	end,

	["the project sets for the place what the demo's does"] = function()
		local given = (json.decode(code(under("### Your project"), "json")) :: any).tree
		local demo = (json.decode(fs.readFile("demo.project.json")) :: any).tree
		for name, child in demo do
			-- FilteringEnabled is always on.
			if type(child) == "table" and child["$properties"] ~= nil and name ~= "Workspace" then
				assert.equal(given[name] and given[name]["$properties"], child["$properties"], name)
			end
		end
	end,

	["the commands are in the order in which each has what it needs"] = function()
		local commands = string.match(under("### Your project"), "\n  ```sh\n(.-)\n  ```") :: string
		local at = 0
		for _, command in
			{
				"install-tools.sh",
				"tools/env.sh",
				"fetch-upstream.sh",
				"tools/sprites/run.sh",
				-- The maps' pictures are made of the blocks' colors.
				"lune run tools/files",
				"lune run tools/upload user",
				"lune run tools/sounds/made",
				"lune run tools/sounds user",
			}
		do
			local next_ = string.find(commands, command, at + 1, true)
			assert.truthy(next_ ~= nil, command)
			at = next_ :: number
		end
		for path in string.gmatch(commands, "tools/[%w/%-%.]+") do
			assert.truthy(fs.isFile(path) or fs.isFile(`{path}/init.luau`), path)
		end
	end,

	["every option is there, and none besides"] = function()
		local Server = serverModule()
		local options = rows(under("### The server"), "Option")
		local named = rows(under("#### How players come and go"), "Option")
		for _, name in options do
			-- One that is there is told what it should be, and no other.
			local ok, why = pcall(Server.start, { [name] = coroutine.create(function() end) })
			assert.equal(ok, false)
			assert.truthy(string.find(why :: string, `the option "{name}" is a `, 1, true), why :: string)
		end
		for _, name in named do
			assert.truthy(table.find(options, name) ~= nil, name)
		end
		local source = fs.readFile("roblox/server/init.luau")
		local list = string.match(source, "\nlocal OPTIONS[^\n]*{\n(.-)\n}") :: string
		assert.equal(options, found(list, "(%w+) = "))
	end,

	["every function is there, and none besides"] = function()
		local Server = serverModule()
		for _, name in found(text, "%f[%w]Server%.(%w+)") do
			assert.truthy(Server[name] ~= nil, name)
		end
		local names = string.match(under("### Which names are yours to use"), "returns: (.-) of the") :: string
		assert.equal(found(names, "`(%w+)`"), sorted(Server))
		hosted.setup(function(it)
			local server = it.start({ rounds = hosted.options })
			local methods = getmetatable(server)
			local own = {}
			for name, method in methods do
				if type(method) == "function" then
					own[name] = true
				end
			end
			assert.equal(found(text, "%f[%w]server:(%w+)"), sorted(own))
			local documented = {}
			for _, name in rows(under("### The server"), "Function") do
				documented[string.match(name, "^server:(%w+)$") :: string] = true
			end
			assert.equal(sorted(documented), sorted(own))
			local count = string.match(under("### Which names are yours to use"), "the (%w+) functions of")
			assert.equal(
				({
					ten = 10,
					eleven = 11,
					twelve = 12,
					thirteen = 13,
					fourteen = 14,
					fifteen = 15,
					sixteen = 16,
					seventeen = 17,
				} :: any)[count],
				#sorted(own)
			)
			-- And by messages, besides "start".
			local asked =
				string.match(under("### By messages"), "one of the functions that `start`(.-)%. They take") :: string
			assert.equal(found(asked, '`"(%w+)"`'), sorted(own))
		end)
	end,

	["every field of who watches is there, and none besides"] = function()
		local fields = rows(under("#### Who watches"), "Field")
		hosted.setup(function(it)
			it.start({ rounds = hosted.options })
			local ana = it.enter("ana")
			local function why(name: string): string
				local ok, said = pcall(it.server.watch, it.server, ana.player, { [name] = {} })
				assert.equal(ok, false, name)
				return said :: any
			end
			for _, name in fields do
				-- One that is there is told what it should be.
				assert.truthy(string.find(why(name), "true", 1, true) ~= nil, why(name))
			end
			assert.truthy(string.find(why("noSuchField"), `has no "noSuchField"`, 1, true) ~= nil)
		end)
		local list = string.match(fs.readFile("roblox/server/Game.luau"), "\nlocal WATCHES[^\n]-= {(.-)}") :: string
		local taken = found(list, "(%w+) = ")
		table.insert(taken, "watch")
		assert.equal(fields, setOf(taken))
	end,

	["what a campaign's server takes is there, and nothing besides"] = function()
		local fields = rows(under("### A campaign's server"), "Field")
		local source = fs.readFile("roblox/server/Campaign.luau")
		assert.equal(fields, found(string.match(source, "\nlocal FIELDS[^\n]*{\n(.-)\n}") :: string, "(%w+) = "))
	end,

	["each event of the place's own is there with what it has, and none besides"] = function()
		local said: { [string]: any } = {}
		local at: string? = nil
		for _, line in string.split(under("#### What a place hears"), "\n") do
			local name = string.match(line, "^%- `(%w+)`: ")
			if name ~= nil then
				at, said[name] = name, line
			elseif at ~= nil and string.sub(line, 1, 2) == "  " then
				said[at] ..= line
			else
				at = nil
			end
		end
		-- Where the server makes them: what isn't an event has another name before the brace.
		local made: { [string]: any } = {}
		for _, path in { "roblox/server/init.luau", "roblox/server/Game.luau" } do
			local source = fs.readFile(path)
			for _, opening in { ":tell%((%b{})%)", "table%.freeze%((%b{})%)" } do
				for event in string.gmatch(source, opening) do
					local kind = string.match(event, 'type = "(%w+)"')
					if kind ~= nil then
						made[kind] = event
					end
				end
			end
		end
		assert.equal(sorted(said), sorted(made))
		for kind, event in made do
			for field in string.gmatch(string.gsub(event, "if .- else nil", "x"), "[%s{](%w+) = ") do
				local there = field == "type" or field == "tick" or string.find(said[kind], `\`{field}\``, 1, true)
				assert.truthy(there, `{kind}: {field}`)
			end
			for field in string.gmatch(event, "\n%s+(%w+),") do
				assert.truthy(string.find(said[kind], `\`{field}\``, 1, true), `{kind}: {field}`)
			end
		end
	end,

	["each question of the messages is there, and none besides"] = function()
		local source = fs.readFile("roblox/messages/server.server.luau")
		local questions = found(string.match(source, "\nlocal QUESTIONS = (%b{})") :: string, '"(%w+)"')
		local said = string.match(under("### By messages"), "(%- %*%*`Question%.OnInvoke`.-)\n%- ") :: string
		assert.equal(found(said, '`"(%w+)"`'), questions)
	end,

	["the menus' entries are those that the menus have"] = function()
		local Server = serverModule()
		local section = under("#### How players come and go")
		for option, all in { menu = Server.MENU, paused = Server.PAUSED } do
			local row = string.match(section, `\n| \`{option}\` | ([^\n]+)`) :: string
			local names = {}
			for name in string.gmatch(string.split(row, ". ")[1], '`"(%w+)"`') do
				table.insert(names, name)
			end
			assert.equal(names, all, option)
		end
		local menu = table.clone(Server.MENU)
		table.insert(menu, "workshop")
		assert.equal(setOf(menu), setOf(MenuFragment.ENTRIES))
		assert.equal(setOf(Server.PAUSED), setOf(PausedDialog.ENTRIES))
	end,

	["the names that are taken are those the server makes"] = function()
		local taken = string.match(under("### Which names are yours to use"), "These names are taken: (.+)$") :: string
		hosted.setup(function(it)
			local storage: any = it.place.server.services.ReplicatedStorage
			local made: { [string]: any } = { RodustryRemotes = true }
			for _, class in { "RemoteFunction", "RemoteEvent" } do
				local maker = it.place.server.makers[class]
				it.place.server.makers[class] = function(): any
					local instance = maker()
					return setmetatable({}, {
						__index = instance,
						__newindex = function(_self: any, field: string, value: any)
							instance[field] = value
							if field == "Parent" then
								assert.equal(value, storage)
								made[instance.Name] = true
							end
						end,
					})
				end
			end
			-- With each option that has a name of its own there.
			it.start({ rounds = hosted.options, store = it.Server.dataStore(), frameReport = {} })
			local server, client, attributes = string.match(taken, "^(.-)PlayerGui(.+)on a `Player` (.+)$")
			local Remotes = it.place.server.load("roblox/shared/Remotes")
			local FRAMES =
				string.match(fs.readFile("roblox/client/FrameReport.luau"), '\nFrameReport%.SHOWS = "(%w+)"') :: string
			assert.equal(
				found(attributes :: string, "`(Rodustry%w+)`"),
				{ FRAMES, Remotes.HELD, Remotes.NAME, Remotes.NAME_STYLE, Remotes.TITLE }
			)
			assert.equal(found(server :: string, "`(Rodustry%w+)`"), sorted(made))
			-- What the client puts there, by where each is named.
			local guis: { [string]: any } = {}
			for _, path in
				{
					"roblox/client/render/ScreenBackend.luau",
					"roblox/client/Waiting.luau",
					"roblox/client/host/TextPrompt.luau",
					"roblox/client/host/Typing.luau",
				}
			do
				guis[string.match(fs.readFile(path), 'gui%.Name = "(Rodustry%w*)"') :: string] = true
			end
			guis[string.match(fs.readFile("roblox/client/render/ScreenBackend.luau"), 'LAYER = "(%w+)"') :: string] =
				true
			guis[string.match(fs.readFile("roblox/first/init.client.luau"), 'ATTRIBUTE = "(%w+)"') :: string] = true
			guis[it.place.server.load("roblox/server/Packs").FOLDER] = true
			guis[FRAMES] = true
			assert.equal(found(client :: string, "`(Rodustry%w*)`"), sorted(guis))
		end)
	end,

	["every script that it shows is one"] = function()
		local count = 0
		for block in string.gmatch(text, "```lua\n(.-)\n%s*```") do
			count += 1
			local ok = pcall(luau.compile, block) or pcall(luau.compile, `return \{{block}}`)
			assert.truthy(ok, block)
		end
		assert.truthy(count >= 9, `{count}`)
	end,

	["the script that dresses players has those who came before it too"] = function()
		local styles = under("#### Name styles")
		local given = (luau.load(`return \{{code(styles, "lua")}}`) :: any)()
		local script = string.match(styles, "```lua.-```lua\n(.-)\n```") :: string
		hosted.setup(function(it)
			it.start({ rounds = hosted.options, nameStyles = given.nameStyles })
			local early, late = it.enter("early"), it.place.machine("late")
			local Players: any = { PlayerAdded = host.signal() }
			function Players.GetPlayers(): { any }
				return { early.player }
			end
			luau.load(script, {
				debugName = "docs/API.md",
				environment = { Players = Players, server = it.server, task = it.place.server.task },
			})()
			Players.PlayerAdded:fire(late.player)
			for _, machine in { early, late } do
				assert.equal(it.server.game.looks[tostring(machine.player.UserId)], { nameStyle = "wave" })
			end
			assert.equal(it.warnings, {})
		end)
	end,

	["the whole script by messages runs, and does what it says"] = function()
		local script = string.match(under("### By messages"), "```lua\n(.-)\n```") :: string
		hosted.setup(function(it)
			local place = messaging.begin(it)
			local world = it.place.server
			local ServerStorage = {
				WaitForChild = function(_self: any, name: string): any
					assert.equal(name, "RodustryMessages")
					return place.folder
				end,
			}
			luau.load(script, {
				debugName = "docs/API.md",
				environment = {
					game = {
						GetService = function(_self: any, name: string): any
							return if name == "ServerStorage" then ServerStorage else world.services[name]
						end,
					},
				},
			})()
			assert.equal({ it.place.said.straight, it.place.said.leaves }, { true, true })
			assert.equal(it.dataName, "RodustryFiles")
			local ana = place.enter("ana", 5)
			place.enter("not you", 13)
			it.beat(2)
			local infos = place.ask("players")
			assert.equal({ #infos, infos[1].id }, { 1, "5" } :: { any })
			assert.equal(it.server, nil)
			assert.equal(ana.player:GetAttribute("RodustryNameStyle"), "gold")
			ana.link:send({ type = "quit" })
			assert.equal(place.told[#place.told], { "left", 5 } :: any)
			assert.equal(it.warnings, {})
		end)
	end,

	["the name styles that it shows can be"] = function()
		local given = (luau.load(`return \{{code(under("#### Name styles"), "lua")}}`) :: any)()
		hosted.setup(function(it)
			it.start({ rounds = hosted.options, nameStyles = given.nameStyles })
			assert.truthy(string.find(it.place.said.nameStyles, "wave 4 00ffff,ffffff", 1, true))
		end)
	end,

	["the first script is enough for a game"] = function()
		hosted.setup(function(it: any)
			local world = it.place.server
			-- It stands in a list, by three spaces.
			local script = string.match(under("### Your project"), "\n   ```lua\n(.-)\n   ```") :: string
			luau.load(script, {
				debugName = "docs/API.md",
				environment = {
					game = world.game,
					require = function(what: any): any
						local module = table.clone(world.load(what.path))
						local start = module.start
						function module.start(options: any): any
							it.server = start(options)
							return it.server
						end
						return module
					end,
				},
			})()
			it.enter("ana", 101)
			it.beat(5)
			assert.equal(#it.server:players(), 1)
			assert.equal(it.server:status().map, "Ridges")
		end)
	end,

	["the whole script runs, and does what it says"] = function()
		local script = code(under("### A whole script"), "lua")
		-- What the place has of its own between its servers.
		local kept: { [string]: any } = {}
		-- What each server is of: a reserved one's id, or "" for a public one.
		local id = "abc"
		local function visit(
			play: (it: hosted.Hosted, sent: { any }, warned: { string }, server: any) -> (),
			broken: boolean?
		)
			hosted.setup(function(it)
				local world = it.place.server
				local sent, warned = {}, {}
				local files = world.services.DataStoreService
				world.services.DataStoreService = {
					GetDataStore = function(_self: any, name: string): any
						if name ~= "Worlds" then
							return files:GetDataStore(name)
						end
						return {
							GetAsync = function(_store: any, key: string): any
								if broken then
									error("no data stores today", 0)
								end
								return kept[key]
							end,
							SetAsync = function(_store: any, key: string, value: any)
								assert.equal(type(value), "string")
								kept[key] = value
							end,
						}
					end,
				}
				world.services.EncodingService = {
					Base64Encode = function(_self: any, bytes: buffer): buffer
						return buffer.fromstring(Base64Coder.encode(bytes))
					end,
					Base64Decode = function(_self: any, bytes: buffer): buffer
						return Base64Coder.decode(buffer.tostring(bytes))
					end,
				}
				world.services.TeleportService = {
					TeleportAsync = function(_self: any, to: number, who: { any })
						table.insert(sent, { to, who[1].Name })
					end,
				}
				world.game.PrivateServerId = id
				world.services.MarketplaceService = {
					UserOwnsGamePassAsync = function(_self: any, userId: number, pass: number): boolean
						assert.equal(pass, 7654321)
						return userId == 101
					end,
				}
				local early = it.place.machine("early", nil, 101)
				early.player.AccountAge = 5
				world.services.Players.PlayerAdded = world.services.Players.PlayerAdded or host.signal()
				world.services.Players.GetPlayers = function(): { any }
					return { early.player }
				end
				local server: any
				luau.load(script, {
					debugName = "docs/API.md",
					environment = {
						game = world.game,
						task = world.task,
						require = function(what: any): any
							local module = table.clone(world.load(what.path))
							local start = module.start
							function module.start(options: any): any
								server = start(options)
								return server
							end
							return module
						end,
						warn = function(what: string)
							table.insert(warned, what)
						end,
					},
				})()
				assert.equal(early.player:GetAttribute("RodustryNameStyle"), "gold")
				assert.equal(early.player:GetAttribute("RodustryTitle"), "VIP")
				play(it, sent, warned, server)
				assert.equal(it.warnings, {})
			end)
		end
		local function enter(it: hosted.Hosted, name: string, age: number): any
			local machine = it.place.machine(name)
			machine.player.AccountAge = age
			machine.link:enter({})
			machine.link:send({ type = "connectConfirm" })
			return machine
		end

		visit(function(it, sent, warned)
			assert.equal(it.place.said.straight, true)
			local ana, new = enter(it, "ana", 5), enter(it, "new", 0)
			it.beat(120)
			assert.equal(Vars.state.tick > 100, true)
			assert.truthy(#ana.packets > 10)
			assert.equal(#new.packets, 1)
			ana.link:send({ type = "quit" })
			assert.equal(sent, { { 1234567, "ana" } } :: any)
			assert.equal(kept.world_abc, nil)
			-- As Roblox closes the server.
			Vars.state.wave = 7
			for _, close in it.closing do
				close()
			end
			assert.equal(type(kept.world_abc), "string")
			assert.equal(warned, {})
		end)
		local first = kept.world_abc
		visit(function(it, _sent, warned)
			assert.equal(Vars.state.wave, 7)
			-- And every five minutes.
			enter(it, "ana", 5)
			it.beat(5)
			it.place.now += 300
			it.beat(1)
			assert.truthy(kept.world_abc ~= first)
			assert.equal(warned, {})
		end)
		-- One that can't be loaded isn't written over.
		first = kept.world_abc
		visit(function(it, _sent, warned)
			assert.equal(Vars.state.wave, 1)
			it.place.now += 300
			it.beat(1)
			assert.equal(kept.world_abc, first)
			assert.equal(#warned, 1)
		end, true)
		-- One that can't be played is put aside, and the next world is kept.
		local unread = Base64Coder.encode(buffer.fromstring("no save"))
		kept.world_abc = unread
		visit(function(it, _sent, warned)
			assert.equal(Vars.state.wave, 1)
			assert.equal(#warned, 1)
			assert.truthy(string.find(warned[1], "^The saved world couldn't be played: "), warned[1])
			it.place.now += 300
			it.beat(1)
			assert.truthy(kept.world_abc ~= unread)
			assert.equal(kept.world_abc_unread, unread)
		end)
		-- No world for a while, as after the last failure, is no end of keeping it.
		visit(function(it, _sent, warned, server)
			first = kept.world_abc
			rawset(server, "status", function() end)
			rawset(server, "save", function() end)
			it.place.now += 300
			it.beat(1)
			assert.equal(kept.world_abc, first)
			rawset(server, "status", nil)
			rawset(server, "save", nil)
			enter(it, "ana", 5)
			it.beat(5)
			it.place.now += 300
			it.beat(1)
			assert.truthy(kept.world_abc ~= first)
			assert.equal(warned, {})
		end)
		-- Another server's world, and a public server's, of which there are many.
		local before = table.clone(kept)
		id = "def"
		visit(function(it, _sent, warned)
			assert.equal(Vars.state.wave, 1)
			it.place.now += 300
			it.beat(1)
			assert.equal(type(kept.world_def), "string")
			kept.world_def = nil
			assert.equal(kept, before)
			assert.equal(warned, {})
		end)
		id = ""
		visit(function(it, _sent, warned)
			it.place.now += 300
			it.beat(1)
			for _, close in it.closing do
				close()
			end
			assert.equal(kept, before)
			assert.equal(warned, {})
		end)
	end,

	["the lobby's script sends players to a server of their own, and to the same one again"] = function()
		local script = string.match(under("### A whole script"), "```lua.-```lua\n(.-)\n```") :: string
		local went: { any } = {}
		local send = luau.load(`{script}\nreturn send`, {
			debugName = "docs/API.md",
			environment = {
				Instance = {
					new = function(class: string): any
						assert.equal(class, "TeleportOptions")
						return {}
					end,
				},
				game = {
					GetService = function(_self: any, name: string): any
						assert.equal(name, "TeleportService")
						return {
							TeleportAsync = function(_service: any, to: number, who: { any }, options: any): any
								table.insert(went, { to, who, options })
								return { ReservedServerAccessCode = "new" }
							end,
						}
					end,
				},
			},
		})() :: any
		assert.equal(send({ "ana" }), "new")
		assert.equal(send({ "bo" }, "old"), "old")
		assert.equal(
			went,
			{
				{ 2345678, { "ana" }, { ShouldReserveServer = true } },
				{ 2345678, { "bo" }, { ReservedServerAccessCode = "old" } },
			} :: any
		)
	end,

	["a campaign's server is its owner's, or the first one's who comes"] = campaigns.setup(function(it: any)
		local script = code(under("### A campaign's server"), "lua")
		local world = it.place.server
		local ana = it.place.machine("ana", nil, 101)
		world.game.PrivateServerOwnerId = 0
		local Players = world.services.Players
		Players.PlayerAdded = {
			Wait = function(): any
				return ana.player
			end,
		}
		function Players.GetPlayers(): { any }
			return {}
		end
		local server = luau.load(`{script}\nreturn server`, {
			debugName = "docs/API.md",
			environment = {
				game = world.game,
				require = function(what: any): any
					return world.load(what.path)
				end,
			},
		})() :: any
		it.server = server
		local bo = it.enter("bo", 102)
		ana.link:enter({})
		ana.link:send({ type = "connectConfirm" })
		campaigns.capture()
		it.beat(1)
		for _, machine in { bo, ana } do
			assert.equal(table.find(server:campaignStatus().researched, "conveyor"), nil)
			machine.link:send({ type = "research", content = "conveyor" })
			it.beat(1)
		end
		assert.truthy(table.find(server:campaignStatus().researched, "conveyor") ~= nil)
		server:stop()
		local kept = 0
		for key in it.data do
			assert.truthy(string.find(key, "^campaign_player_101") ~= nil, key)
			kept += 1
		end
		assert.truthy(kept > 0)
	end),
})
