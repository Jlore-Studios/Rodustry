--!strict
-- Rodustry: original file (GPL-3.0).
-- The schematics in a store of the place's own (Server.start's `schematics`, roblox/server/SchematicStore): what the place is
-- asked and when, what its answers do, and what a player's machine hears. What the player sees of it is Returned.spec's.

local sure = assert
local assert = require("../assert")
local Base64Coder = require("../../src/core/arc/util/serialization/Base64Coder")
local Core = require("../../src/core/arc/Core") :: any
local hosted = require("./hosted")
local keep = require("../keep")
local Rodustry = require("../../src/api") :: any
local Vars = require("../../src/core/Vars") :: any
local Zlib = require("../../src/core/java/Zlib")

type Hosted = hosted.Hosted

local function textOf(name: string?, more: any?): string
	local schematic: any = {
		name = name,
		width = 2,
		height = 1,
		blocks = { { block = "conveyor", x = 0, y = 0 }, { block = "duo", x = 1, y = 0 } },
	}
	for field, value in more or {} do
		schematic[field] = value
	end
	return Rodustry.writeSchematic(schematic)
end

-- What a place does that has the schematics itself, and what it was asked, in order.
type Shop = {
	-- Each player's, in the order they were saved, by user id.
	shelves: { [number]: { { id: string, text: string } } },
	asked: { string },
	-- What it answers in place of doing it, by function.
	says: { [string]: (...any) -> ...any },
	functions: any,
	-- The names of a player's, in their order.
	has: (player: any) -> string,
}

local function shop(): Shop
	local self: any = { shelves = {}, asked = {}, says = {}, functions = {} }
	local function shelfOf(player: any): { any }
		self.shelves[player.UserId] = self.shelves[player.UserId] or {}
		return self.shelves[player.UserId]
	end
	local function find(player: any, id: string): number?
		for i, one in shelfOf(player) do
			if one.id == id then
				return i
			end
		end
		return nil
	end
	local own: { [string]: (...any) -> ...any } = {
		list = function(player: any): any
			return shelfOf(player)
		end,
		save = function(player: any, id: string, _name: string, text: string): boolean
			local at = find(player, id)
			local shelf = shelfOf(player)
			shelf[at or #shelf + 1] = { id = id, text = text }
			return true
		end,
		delete = function(player: any, id: string): boolean
			table.remove(shelfOf(player), find(player, id) :: number)
			return true
		end,
	}
	own.rename = own.save
	for what, does in own do
		self.functions[what] = function(player: any, ...: any): ...any
			local id, name = ...
			table.insert(self.asked, table.concat({ what, player.Name, id, name } :: { any }, " "))
			return (self.says[what] or does)(player, ...)
		end
	end
	function self.has(player: any): string
		local names = {}
		for i, one in shelfOf(player) do
			names[i] = Rodustry.readSchematic(one.text).name or "?"
		end
		return table.concat(names, " ")
	end
	return self
end

-- A player's machine, as far as their files go.
type Files = {
	-- What the server hands out: the names, and what else it says.
	get: () -> ({ [string]: buffer }, { any }),
	-- Sends changes: a file's name, and its text, or none for one that is gone.
	change: (...{ any }) -> (),
	-- What came back since the last time, its files as texts.
	back: () -> { any },
}

local function filesOf(it: Hosted, machine: any): Files
	local KeptFiles = it.place.server.load("roblox/shared/KeptFiles")
	return {
		get = function(): ({ [string]: buffer }, { any })
			local answer = table.pack(it.place.functions.RodustryKept.OnServerInvoke(machine.player, 1))
			assert.equal(answer[2], 1)
			return KeptFiles.unpack({ answer[1] }), { answer[3], answer[4], answer[5], answer[6] } :: { any }
		end,
		change = function(...: { any })
			local changes = {}
			for i, one in { ... } do
				changes[i] = {
					name = if string.find(one[1], ".", 1, true) ~= nil then one[1] else `schematics/{one[1]}.msch`,
					bytes = if one[2] ~= nil then Base64Coder.decode(one[2]) else nil,
				}
			end
			-- An event has a thread of its own, which may wait.
			for _, chunk in KeptFiles.packChanges(changes) do
				sure(coroutine.resume(coroutine.create(function()
					(it :: any).keeping:fire(machine.player, chunk)
				end)))
			end
		end,
		back = function(): { any }
			local out: { any } = {}
			for _, event in machine.events do
				if event[1] == "schematicsBack" then
					local back = table.clone(event[2])
					for i, file in back.files do
						local text = if file.bytes ~= nil then Base64Coder.encode(file.bytes) else nil
						back.files[i] = { name = file.name, text = text }
					end
					table.insert(out, back)
				end
			end
			table.clear(machine.events)
			return out
		end,
	}
end

local function names(files: { [string]: any }): { string }
	local out = {}
	for name in files do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

local WAITS = "had no answer in 30 seconds"

return keep({ Core, Vars }, {
	["what the place has is what the player gets, and what they do the place does"] = function()
		hosted.setup(function(it)
			local place = shop()
			it.start({ rounds = hosted.options, schematics = place.functions })
			local machine = it.enter("ana")
			local ana = filesOf(it, machine)
			local userId = machine.player.UserId
			place.shelves[userId] = { { id = "one", text = textOf("One") }, { id = "2", text = textOf("Two") } }
			local files, said = ana.get()
			assert.equal(names(files), { "schematics/2.msch", "schematics/one.msch" })
			assert.equal(Base64Coder.encode(files["schematics/one.msch"]), textOf("One"))
			-- No other files are kept, for a reason that is no fault, and the schematics are.
			assert.equal(said, { false, true, nil, true } :: { any })

			ana.change({ "Three", textOf("Three") })
			assert.equal(place.has(machine.player), "One Two Three")
			-- A new one has an id that the place can keep it by.
			local id = place.shelves[userId][3].id
			assert.truthy(#id <= 64 and string.match(id, "^[%w%-]+$") ~= nil, id)
			-- Another name alone is a rename, and anything else is a save.
			ana.change({ "Three", textOf("Drei") })
			ana.change({ "Three", textOf("Drei", { description = "A wall." }) })
			ana.change({ "Three", textOf("Tres", { description = "Una torre." }) })
			ana.change({ "Three", textOf("Tres", { description = "Una torre.", blocks = {} }) })
			ana.change({ "Three" })
			ana.change({ "one" }, { "never" })
			assert.equal(place.asked, {
				"list ana",
				`save ana {id} Three`,
				`rename ana {id} Drei`,
				`save ana {id} Drei`,
				`save ana {id} Tres`,
				`save ana {id} Tres`,
				`delete ana {id}`,
				"delete ana one",
			})
			assert.equal(place.has(machine.player), "Two")
			assert.equal(ana.back(), {})
			-- What isn't a schematic has no store.
			ana.change({ "settings.bin", textOf("x") })
			assert.equal(names((ana.get())), { "schematics/2.msch" })
			assert.equal(it.warnings, {})
		end)
	end,

	["a schematic with another name is a rename, however its tags stand in it"] = function()
		hosted.setup(function(it)
			-- One by one tile and no block at all, with these tags in this order.
			local function text(tags: { string }): string
				local parts = { string.pack(">hhB", 1, 1, #tags / 2) }
				for _, one in tags do
					table.insert(parts, string.pack(">s2", one))
				end
				table.insert(parts, string.pack(">Bi4", 0, 0))
				local body = Zlib.deflate(buffer.fromstring(table.concat(parts)))
				return Base64Coder.encode(buffer.fromstring(`msch\1{buffer.tostring(body)}`))
			end
			local place = shop()
			it.start({ rounds = hosted.options, schematics = place.functions })
			local machine = it.enter("ana")
			local ana = filesOf(it, machine)
			local first = text({ "name", "One", "description", "A wall.", "author", "bo" })
			place.shelves[machine.player.UserId] = { { id = "one", text = first } }
			ana.get()
			-- The game writes tags of its own into one that has none, and in an order of its own.
			ana.change({
				"one",
				text({ "labels", "[]", "author", "bo", "description", "A wall.", "name", "Two" }),
			})
			ana.change({ "one", text({ "author", "bo", "description", "A wall.", "name", "Two", "labels", '["x"]' }) })
			assert.equal(place.asked, { "list ana", "rename ana one Two", "save ana one Two" })
		end)
	end,

	["it is there in the next round, for who is in no world, and on the next visit, in this server or another"] = function()
		local place = shop()
		local id = 0
		hosted.setup(function(it)
			it.start({ rounds = hosted.options, schematics = place.functions })
			-- In the main menu, in no world.
			local machine = it.place.machine("ana")
			id = machine.player.UserId
			local ana = filesOf(it, machine)
			ana.get()
			ana.change({ "a", textOf("A") })
			machine.link:enter({})
			machine.link:send({ type = "connectConfirm" })
			it.beat(1)
			ana.change({ "b", textOf("B") })
			it.server:nextRound()
			-- As the new world loads.
			ana.change({ "c", textOf("C") })
			it.beat(2)
			machine.link:send({ type = "connectConfirm" })
			it.beat(2)
			ana.change({ "a", textOf("A2") })
			assert.truthy(it.server:letOut(machine.player, "Out."))
			ana.change({ "d", textOf("D") })
			assert.equal(place.has(machine.player), "A2 B C D")
			place.says.save = function(): ...any
				return false, "No."
			end
			ana.back()
			machine.link:leave()
			ana.change({ "x", textOf("X") })
			assert.equal(#ana.back(), 1)
			local waiting: thread? = nil
			place.says.save = function(): ...any
				waiting = coroutine.running()
				return coroutine.yield()
			end
			ana.change({ "x", textOf("X") })
			it.leave(machine)
			sure(coroutine.resume(waiting :: thread, false, "No."))
			it.beat(10)
			-- Nothing is for them any more.
			assert.equal(ana.back(), {})
			place.says.save = nil :: any
			-- What comes late is for nobody.
			ana.change({ "e", textOf("E") })
			assert.equal(place.has(machine.player), "A2 B C D")

			local again = it.place.machine("ana", nil, id)
			local files = filesOf(it, again).get()
			local titles = {}
			for name, bytes in files do
				titles[Rodustry.readSchematic(Base64Coder.encode(bytes)).name] = name
			end
			assert.equal(names(titles), { "A2", "B", "C", "D" })
			assert.equal(it.warnings, {})
		end)
		hosted.setup(function(it)
			it.start({ rounds = hosted.options, schematics = place.functions })
			local machine = it.place.machine("ana", nil, id)
			local ana = filesOf(it, machine)
			local files = ana.get()
			assert.equal(#names(files), 4)
			it.server:stop("Closing.")
			assert.equal(it.warnings, {})
		end)
	end,

	["what the place refuses goes back as it was, with its words"] = function()
		hosted.setup(function(it)
			local place = shop()
			it.start({ rounds = hosted.options, schematics = place.functions })
			local machine = it.enter("ana")
			local ana = filesOf(it, machine)
			place.shelves[machine.player.UserId] = { { id = "one", text = textOf("One") } }
			ana.get()
			local function no(why: any): (...any) -> ...any
				return function(): ...any
					return false, why
				end
			end
			place.says = { save = no("Not here."), rename = no("Keep its name."), delete = no("It stays.") }
			ana.change({ "new", textOf("New") })
			assert.equal(ana.back(), { { files = { { name = "schematics/new.msch" } }, why = "Not here." } } :: { any })
			ana.change({ "one", textOf("Two") })
			local kept = { { name = "schematics/one.msch", text = textOf("One") } }
			assert.equal(ana.back(), { { files = kept, why = "Keep its name." } } :: { any })
			ana.change({ "one" })
			assert.equal(ana.back(), { { files = kept, why = "It stays." } } :: { any })
			-- Many at once are one message, with the first reason.
			local count = 0
			place.says.save = function(): ...any
				count += 1
				return false, `Reason {count}.`
			end
			ana.change({ "a", textOf("A") }, { "b", textOf("B") }, { "one", textOf("One", { labels = { "x" } }) })
			local back = ana.back()
			assert.equal({ #back, #back[1].files, back[1].why } :: { any }, { 1, 3, "Reason 1." } :: { any })
			-- And only that long.
			place.says.save = no(string.rep("é", 400))
			ana.change({ "a", textOf("A") })
			assert.equal(ana.back()[1].why, string.rep("é", 300))
			assert.equal(place.has(machine.player), "One")
			assert.equal(it.warnings, {})
		end)
	end,

	["how many there can be is the place's to say, as with the server's own store"] = function()
		hosted.setup(function(it)
			local place = shop()
			local may, full = 1, {} :: { any }
			it.start({
				rounds = hosted.options,
				schematics = place.functions,
				mostSchematics = function(): number
					return may
				end,
				onEvent = function(event: any)
					if event.type == "schematicsFull" then
						table.insert(full, `{event.count} of {event.most}`)
					end
				end,
			})
			local machine = it.enter("ana")
			local ana = filesOf(it, machine)
			local _, said = ana.get()
			assert.equal(said, { false, true, 1, true } :: { any })
			ana.change({ "a", textOf("A") })
			ana.change({ "b", textOf("B") }, { "c", textOf("C") })
			assert.equal(place.has(machine.player), "A")
			local both = { { name = "schematics/b.msch" }, { name = "schematics/c.msch" } }
			assert.equal(ana.back(), { { files = both, most = 1 } } :: { any })
			it.beat(1)
			assert.equal(full, { "1 of 1" })
			-- The event also comes where the first that is refused is refused by the place.
			place.says.rename = function(): ...any
				return false, "No."
			end
			ana.change({ "a", textOf("A2") }, { "b", textOf("B") })
			assert.equal(ana.back()[1].why, "No.")
			it.beat(1)
			assert.equal(full, { "1 of 1", "1 of 1" })
			place.says.rename = nil :: any
			-- One takes another's place, whatever comes first.
			ana.change({ "b", textOf("B") }, { "a" })
			assert.equal(place.has(machine.player), "B")
			may = 2
			local KeptFiles = it.place.server.load("roblox/shared/KeptFiles")
			assert.equal(it.place.functions.RodustryKept.OnServerInvoke(machine.player, KeptFiles.MORE, 1), 2)
			ana.change({ "c", textOf("C") })
			assert.equal(place.has(machine.player), "B C")
			-- With fewer than they have, they can delete, and no more.
			may = 1
			ana.change({ "d", textOf("D") })
			ana.change({ "c", textOf("C2") })
			assert.equal(place.has(machine.player), "B C")
			assert.equal(#ana.back(), 2)
			ana.change({ "b" })
			ana.change({ "c", textOf("C2") })
			assert.equal(place.has(machine.player), "C2")
			assert.equal(ana.back(), {})
			assert.equal(it.warnings, {})
		end)
	end,

	["a place that fails, or says what can't be, is told, and costs nobody a schematic"] = function()
		hosted.setup(function(it)
			local place = shop()
			it.start({ rounds = hosted.options, schematics = place.functions })
			local SchematicStore = it.place.server.load("roblox/server/SchematicStore")
			local machine = it.enter("ana")
			local ana = filesOf(it, machine)
			place.shelves[machine.player.UserId] = { { id = "one", text = textOf("One") } }
			ana.get()
			local function warned(words: string)
				assert.equal(#it.warnings, 1)
				assert.truthy(string.find(it.warnings[1], words, 1, true), it.warnings[1])
				table.clear(it.warnings)
			end
			place.says.save = function()
				error("no store", 0)
			end
			ana.change({ "a", textOf("A") })
			warned("the place's schematics.save failed: no store")
			assert.equal(ana.back()[1].why, SchematicStore.NOT_SAVED)
			-- One that forgets to answer.
			place.says.save = function() end
			ana.change({ "a", textOf("A") })
			warned("schematics.save returns true, or false and why, not nil")
			assert.equal(ana.back()[1].why, SchematicStore.NOT_SAVED)
			place.says.delete = function(): any
				return "yes"
			end
			ana.change({ "one" })
			warned("schematics.delete returns true, or false and why, not yes")
			assert.equal(ana.back()[1].why, SchematicStore.NOT_DELETED)
			place.says.save = function(): ...any
				return false, 5
			end
			ana.change({ "a", textOf("A") })
			warned("schematics.save gives its reason as a text, not 5")
			-- No reason is one of the game's.
			place.says.save = function(): ...any
				return false
			end
			ana.change({ "a", textOf("A") })
			assert.equal(ana.back()[2].why, SchematicStore.NOT_SAVED)
			-- And the word is enough.
			place.says.save = function(): ...any
				return nil, "Later."
			end
			ana.change({ "a", textOf("A") })
			assert.equal(ana.back()[1].why, "Later.")
			assert.equal(place.has(machine.player), "One")
			assert.equal(it.warnings, {})
		end)
	end,

	["what the list has wrong is left out, by name, and the rest is there"] = function()
		hosted.setup(function(it)
			local place = shop()
			it.start({ rounds = hosted.options, schematics = place.functions })
			local good = textOf("Good")
			local cases: { { any } } = {
				{ { id = "a b", text = good }, `has an id of 1 to 64 letters, digits, "-" and "_", not a b` },
				{ { id = 5, text = good }, "not 5" },
				{ { text = good }, "not nil" },
				{ { id = string.rep("a", 65), text = good }, "1 to 64" },
				{ { id = "good", text = good }, "has the id of another, good" },
				{ { id = "x" }, ", x, has a text, not a nil" },
				{ { id = "x", text = "hello" }, ", x, is no schematic's text" },
				{ { id = "x", text = string.sub(good, 1, 40) }, ", x, is no schematic's text" },
				{ { id = "x", text = string.rep("a", 1000001) }, "longer than 1000000" },
				{ "x", "not a string" },
			}
			local list: { any } = { { id = "good", text = `  {good}\n` } }
			for i, case in cases do
				list[i + 1] = case[1]
			end
			table.insert(list, { id = "last", text = good })
			function place.says.list(): any
				return list
			end
			local files = filesOf(it, it.enter("ana")).get()
			assert.equal(names(files), { "schematics/good.msch", "schematics/last.msch" })
			assert.equal(#it.warnings, #cases)
			for i, case in cases do
				local warning = it.warnings[i]
				assert.truthy(string.find(warning, `schematic {i + 1} of the place's`, 1, true), warning)
				assert.truthy(string.find(warning, case[2], 1, true), warning)
			end
		end)
	end,

	["a list that can't be had is no empty one: the player is told, and nothing is changed"] = function()
		hosted.setup(function(it)
			local place = shop()
			it.start({ rounds = hosted.options, schematics = place.functions, store = it.Server.dataStore() })
			local SchematicStore = it.place.server.load("roblox/server/SchematicStore")
			for _, answer in
				{
					function()
						error("no store", 0)
					end,
					function(): any
						return nil
					end,
					function(): any
						return { a = textOf("A") }
					end,
				} :: { any }
			do
				place.says.list = answer
				table.clear(place.asked)
				table.clear(it.warnings)
				local machine = it.enter("ana")
				local ana = filesOf(it, machine)
				local files, said = ana.get()
				assert.equal({ names(files), said } :: { any }, { {}, { true, nil, nil, false } } :: { any })
				assert.equal(#it.warnings, 1)
				ana.change({ "a", textOf("A") }, { "settings.bin", textOf("x") })
				assert.equal(
					ana.back(),
					{
						{ files = { { name = "schematics/a.msch" } }, why = SchematicStore.NOT_LOADED },
					} :: { any }
				)
				assert.equal(place.asked, { "list ana" })
				-- Their other files are kept as ever.
				it.leave(machine)
				assert.truthy(it.data[`player_{machine.player.UserId}`].files["settings.bin"] ~= nil)
			end
			-- An empty one is.
			place.says.list = nil :: any
			table.clear(it.warnings)
			local _, said = filesOf(it, it.enter("bo")).get()
			assert.equal(said, { true, nil, nil, true } :: { any })
			assert.equal(it.warnings, {})
		end)
	end,

	["a place that takes its time holds up nothing else, and one that never answers has thirty seconds"] = function()
		hosted.setup(function(it)
			local place = shop()
			it.start({ rounds = hosted.options, schematics = place.functions, store = it.Server.dataStore() })
			local machine = it.enter("ana")
			local ana = filesOf(it, machine)
			ana.get()
			local waiting: { thread } = {}
			place.says.save = function(): any
				table.insert(waiting, coroutine.running())
				return coroutine.yield()
			end
			ana.change({ "a", textOf("A") })
			ana.change({ "b", textOf("B") }, { "settings.bin", textOf("x") })
			ana.change({ "b", textOf("B2") })
			it.beat(20)
			assert.equal(it.server:status().tick, 20)
			-- One after the other, each as it is when its turn comes.
			assert.equal(#waiting, 1)
			sure(coroutine.resume(waiting[1], true))
			it.beat(10)
			assert.equal(#waiting, 2)
			assert.truthy(string.find(place.asked[3], "B2", 1, true))
			-- Changed again while the place had it: what the player has by now isn't put back.
			ana.change({ "b", textOf("B3") })
			sure(coroutine.resume(waiting[2], false, "No."))
			it.beat(10)
			assert.equal({ #waiting, ana.back() } :: { any }, { 3, {} } :: { any })
			-- The last one is never answered.
			it.beat(31 * 60)
			assert.equal(#it.warnings, 1)
			assert.truthy(string.find(it.warnings[1], WAITS, 1, true))
			local back = ana.back()
			assert.equal({ #back, back[1].files[1].name } :: { any }, { 1, "schematics/b.msch" } :: { any })
			-- An answer that comes after all is one too many.
			sure(coroutine.resume(waiting[3], true))
			assert.truthy(string.find(it.warnings[2], "too late", 1, true))

			-- As they leave, what they did last still counts, and their other files don't wait for it.
			ana.change({ "c", textOf("C") }, { "settings.bin", textOf("y") })
			it.leave(machine)
			local saved = it.data[`player_{machine.player.UserId}`]
			assert.equal({ saved.holder, names(saved.files) } :: { any }, { nil, { "settings.bin" } } :: { any })
			assert.equal(#waiting, 4)
			sure(coroutine.resume(waiting[4], true))
			it.beat(10)
			assert.equal((it.server.kept :: any).closing, 0)
		end)
	end,

	["the schematics of the server's store are neither shown nor touched"] = function()
		hosted.setup(function(it)
			local place = shop()
			it.start({ rounds = hosted.options, schematics = place.functions, store = it.Server.dataStore() })
			local machine = it.enter("ana")
			local key = `player_{machine.player.UserId}`
			local old = textOf("Old")
			it.data[key] = { version = 1, files = { ["schematics/Old.msch"] = old, ["settings.bin"] = "AAAA" } }
			local ana = filesOf(it, machine)
			assert.equal(names((ana.get())), { "settings.bin" })
			ana.change({ "Old", textOf("Other") })
			ana.change({ "Old" })
			ana.change({ "settings.bin", textOf("x") })
			it.leave(machine)
			assert.equal(it.data[key].files["schematics/Old.msch"], old)
			assert.equal(#place.asked, 3)
		end)
	end,

	["what a machine makes up doesn't get to the place"] = function()
		hosted.setup(function(it)
			local place = shop()
			it.start({ rounds = hosted.options, schematics = place.functions })
			local SchematicStore = it.place.server.load("roblox/server/SchematicStore")
			SchematicStore.CHANGES = 3
			local machine = it.enter("ana")
			local ana = filesOf(it, machine)
			-- Before it has asked for them.
			ana.change({ "a", textOf("A") })
			assert.equal(place.asked, {})
			ana.get()
			local huge = Zlib.deflate(buffer.create(3000000))
			local bomb = buffer.create(5 + buffer.len(huge))
			buffer.writestring(bomb, 0, "msch\1")
			buffer.copy(bomb, 5, huge)
			for _, bad in { "", "AAAA", string.sub(textOf("A"), 1, 60) } do
				ana.change({ "a", bad })
				assert.equal(ana.back()[1].why, SchematicStore.NO_SCHEMATIC)
			end
			assert.equal(place.asked, { "list ana" })
			-- Too many at once.
			it.beat(60)
			for i = 1, 5 do
				ana.change({ `s{i}`, textOf(`S{i}`) })
			end
			assert.truthy(#place.asked < 8)
		end)
		hosted.setup(function(it)
			local place = shop()
			it.start({ rounds = hosted.options, schematics = place.functions })
			local SchematicStore = it.place.server.load("roblox/server/SchematicStore")
			SchematicStore.MOST, SchematicStore.MOST_BYTES = 2, 1000
			local machine = it.enter("ana")
			local ana = filesOf(it, machine)
			for i = 1, 3 do
				place.shelves[machine.player.UserId] = place.shelves[machine.player.UserId] or {}
				table.insert(place.shelves[machine.player.UserId], { id = `s{i}`, text = textOf(`S{i}`) })
			end
			assert.equal(names((ana.get())), { "schematics/s1.msch", "schematics/s2.msch" })
			assert.equal(#it.warnings, 1)
			assert.truthy(string.find(it.warnings[1], "has 3 for ana, and only the first 2 have room", 1, true))
			ana.change({ "s4", textOf("S4") })
			assert.equal(ana.back()[1].why, SchematicStore.NO_ROOM)
			-- As large as it gets.
			SchematicStore.MOST_TEXT = 20
			ana.change({ "s1", textOf("S1b") })
			assert.equal(ana.back()[1].why, SchematicStore.TOO_LARGE)
		end)
	end,

	["what isn't the place's functions is refused before anything begins"] = function()
		hosted.setup(function(it)
			local functions = shop().functions
			for _, case in
				{
					{ { list = print, save = print }, `needs a function "delete"` },
					{ {}, `needs a function "list"` },
					{ { list = print, save = print, delete = true }, `a function for "delete", not a boolean` },
					{
						{ list = print, save = print, remove = print },
						`has no "remove": it has list, save, rename and delete`,
					},
					{ print, "is a table, not a function" },
				} :: { { any } }
			do
				local ok, why = pcall(it.Server.start, { rounds = hosted.options, schematics = case[1] })
				assert.equal(ok, false)
				assert.truthy(string.find(why :: any, case[2], 1, true), why :: any)
			end
			-- Without a rename of its own, save has it.
			local place = shop()
			place.functions.rename = nil
			assert.truthy(functions.rename ~= nil)
			it.start({ rounds = hosted.options, schematics = place.functions })
			local machine = it.enter("ana")
			local ana = filesOf(it, machine)
			ana.get()
			ana.change({ "a", textOf("A") })
			ana.change({ "a", textOf("B") })
			assert.equal(place.has(machine.player), "B")
			assert.equal(string.sub(place.asked[3], 1, 5), "save ")
		end)
	end,
})
