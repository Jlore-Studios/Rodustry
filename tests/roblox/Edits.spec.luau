--!strict
-- Rodustry: original file (GPL-3.0).
-- Editing a processor again within a minute, on the server's game (roblox/server/Texts and Code, over Game): what counts
-- as a new text, what waits for its minute, and what becomes of it.

local assert = require("../assert")
local BlockFlag = require("../../src/core/world/meta/BlockFlag") :: any
local Blocks = require("../../src/core/content/Blocks") :: any
local games = require("./games")
local Groups = require("../../src/core/gen/Groups") :: any
local LogicBlock = require("../../src/core/world/blocks/logic/LogicBlock") :: any
local LogicIO = require("../../src/core/logic/LogicIO") :: any
local place = require("./place")
local Point2 = require("../../src/core/arc/math/geom/Point2") :: any
local Seq = require("../../src/core/arc/struct/Seq") :: any
local StringBuilder = require("../../src/core/java/StringBuilder") :: any
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

-- Two processors, and a message between them.
local A, B, MESSAGE = { x = 16, y = 10 }, { x = 18, y = 10 }, { x = 14, y = 10 }

local function setup(body: (it: games.Setup) -> ())
	games.setup(function(it)
		it.options.map.blocks[4] = { block = "micro-processor", x = B.x, y = B.y }
		it.game:begin()
		body(it)
	end)
end

local function build(at: { x: number, y: number }): any
	return Vars.world:tile(at.x, at.y).build
end

local function link(name: string, x: number, y: number): any
	return { name = name, x = x, y = y }
end

local function edit(machine: place.Machine, at: { x: number, y: number }, code: string, links: { any }?)
	machine.link:send({
		type = "tileConfig",
		build = at,
		value = { bytes = LogicBlock.compress(code, Seq.with(table.unpack(links or {}))) },
	})
end

-- The seconds that pass without the ticks of them, and one tick.
local function later(it: games.Setup, seconds: number)
	it.place.now += seconds
	it.tick(1)
end

-- The filter's answer waits until answer() lets it.
local function slowFilter(it: games.Setup): { answer: (which: number?) -> () }
	local waiting: { thread } = {}
	it.game.options.texts.filter.hook = function(text: string): string
		table.insert(waiting, coroutine.running())
		coroutine.yield()
		return (string.gsub(text, "bad", "###"))
	end
	return {
		-- The first that waits, or another.
		answer = function(which: number?)
			assert.equal(coroutine.resume(table.remove(waiting, which or 1) :: thread), true)
		end,
	}
end

return {
	["edits without a word of the player's own are taken at once, and the filter sees them"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			edit(ana, A, "set mine 1\n")
			assert.equal(build(A).code, "set mine 1\n")
			local asked = #it.place.asked
			-- Each has new words, and none that is hers alone.
			local codes = {
				"set mine 1\nop add mine mine 1\n",
				"set mine 1\nop mul mine mine @copper\nprintflush message1\n",
				"sensor mine cell1 @totalItems\njump 0 notEqual mine null\nubind @flare\n",
				"end\n",
			}
			for _, code in codes do
				edit(ana, A, code)
				assert.equal(build(A).code, code)
			end
			assert.equal(#it.place.asked, asked + #codes)
			assert.equal(
				it.place.asked[asked + 3],
				`{ana.player.UserId} PublicChat: sensor\nmine\ncell1\n@totalItems\njump\nnotEqual\nnull\nubind\n@flare`
			)
			assert.equal(ana.events, {})
			assert.equal(#it.game.options.texts.later, 0)
		end)
	end,

	["an edit with new words waits for its minute, and the last one wins"] = function()
		setup(function(it)
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.tick(1)
			edit(ana, A, "set one 1\n")
			local asked = #it.place.asked
			edit(ana, A, "set two 1\n")
			later(it, 20)
			edit(ana, A, "set three 1\n")
			assert.equal(build(A).code, "set one 1\n")
			-- She is told, and nothing is put back.
			assert.equal(ana.events, { { "textWaits", A }, { "textWaits", A } })
			it.heard(ana)
			later(it, 39)
			assert.equal(build(A).code, "set one 1\n")
			assert.equal(#it.place.asked, asked)
			it.heard(bo)
			later(it, 1)
			assert.equal(build(A).code, "set three 1\n")
			assert.equal(#it.place.asked, asked + 1)
			it.tick(1)
			assert.equal(games.count(it.heard(bo), "tileConfig"), 1)
			assert.equal(games.count(it.heard(ana), "blockSnapshot"), 0)
			-- Only that one.
			later(it, 120)
			assert.equal(build(A).code, "set three 1\n")
			assert.equal(#it.place.asked, asked + 1)
			assert.equal(#ana.events, 2)
		end)
	end,

	["who has the world sent again while their program waits gets it once it is taken"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			edit(ana, A, "set one 1\n")
			edit(ana, A, "set two 1\n")
			it.tick(400)
			ana.link:send({ type = "sendChatMessage", message = "/sync" })
			it.tick(1)
			assert.equal(games.count(it.heard(ana), "worldDataBegin"), 1)
			later(it, 60)
			assert.equal(build(A).code, "set two 1\n")
			it.tick(1)
			-- What the others are told of it isn't told to its writer.
			local heard = it.heard(ana)
			assert.equal({ games.count(heard, "tileConfig"), games.count(heard, "blockSnapshot") }, { 0, 1 })
		end)
	end,

	["a sign that isn't taken is put back also where Roblox loses what it may"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			ana.link:send({ type = "tileConfig", build = MESSAGE, value = "a sign" })
			-- What may be lost doesn't reach her machine from now on.
			it.place.remotes.Snapshots.FireClient = function() end
			it.heard(ana)
			ana.link:send({ type = "tileConfig", build = MESSAGE, value = "another sign" })
			assert.equal(ana.events, { { "textRefused", "soon" } })
			it.tick(1)
			assert.equal(games.count(it.heard(ana), "blockSnapshot"), 1)
			-- So is what she sets too often.
			local acts = it.game.acts
			assert.truthy(acts:take(ana.player.UserId, math.floor(acts.burst) - 1, it.place.clock()))
			ana.link:send({ type = "tileConfig", build = MESSAGE, value = "" })
			it.tick(1)
			assert.equal(build(MESSAGE).message:toString(), "a sign")
			assert.equal(games.count(it.heard(ana), "blockSnapshot"), 1)
			-- What nobody asked for may be lost as before.
			it.tick(400)
			assert.equal(games.count(it.heard(ana), "blockSnapshot"), 0)
		end)
	end,

	["each processor has its newest wait, one a minute goes, and no other new text comes before them"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			edit(ana, A, "set one 1\n")
			edit(ana, A, "set two 1\n")
			edit(ana, B, "set three 1\n")
			-- In the place of the one that waited.
			edit(ana, A, "set four 1\n")
			it.place.now += 60
			ana.link:send({ type = "tileConfig", build = MESSAGE, value = "a sign" })
			assert.equal(build(MESSAGE).message:toString(), "")
			assert.equal(table.remove(ana.events), { "textRefused", "soon" })
			it.tick(1)
			assert.equal({ build(A).code, build(B).code }, { "set four 1\n", "" })
			later(it, 59)
			assert.equal(build(B).code, "")
			later(it, 1)
			assert.equal(build(B).code, "set three 1\n")
			later(it, 60)
			ana.link:send({ type = "tileConfig", build = MESSAGE, value = "a sign" })
			assert.equal(build(MESSAGE).message:toString(), "a sign")
		end)
	end,

	["an edit that is taken at once, or refused, is newer than the one that waits"] = function()
		setup(function(it)
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.tick(1)
			local texts = it.game.options.texts
			edit(ana, A, "set one 1\n")
			edit(ana, A, "set two 1\n")
			assert.equal(#texts.later, 1)
			edit(ana, A, "set one 2\nend\n")
			assert.equal(#texts.later, 0)
			assert.equal(build(A).code, "set one 2\nend\n")
			-- Another player's too.
			edit(ana, A, "set two 1\n")
			edit(bo, A, "set hers 1\n")
			assert.equal(#texts.later, 0)
			assert.equal(build(A).code, "set hers 1\n")
			-- One that is too long is put back, and what she wrote before it doesn't come after.
			edit(ana, A, "set two 1\n")
			edit(ana, A, string.rep(" ", 102401))
			assert.equal(#texts.later, 0)
			assert.equal(ana.events[#ana.events], { "textRefused", "code" })
			later(it, 120)
			assert.equal(build(A).code, "set hers 1\n")
		end)
	end,

	["one that waited and that the filter changes is refused, and says which it was"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			edit(ana, A, "set one 1\n")
			edit(ana, A, 'print "a bad word"\n')
			it.heard(ana)
			table.clear(ana.events)
			later(it, 60)
			assert.equal(build(A).code, "set one 1\n")
			assert.equal(ana.events, { { "textRefused", { why = "code", build = A } } })
			it.tick(1)
			assert.equal(games.count(it.heard(ana), "blockSnapshot"), 1)
			later(it, 120)
			assert.equal(build(A).code, "set one 1\n")
			assert.equal(#ana.events, 1)
			-- One that can't be asked about is the same.
			edit(ana, A, "set two 1\n")
			edit(ana, A, "set three 1\n")
			it.game.options.texts.filter.hook = function(): string
				error("no filter")
			end
			table.clear(ana.events)
			later(it, 60)
			assert.equal(ana.events, { { "textRefused", { why = "filter", build = A } } })
			assert.equal(build(A).code, "set two 1\n")
		end)
	end,

	["what waits of a player who leaves is dropped, and the filter isn't asked"] = function()
		setup(function(it)
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.tick(1)
			local texts = it.game.options.texts
			local function wait(word: string)
				edit(ana, A, `set {word}1 1\n`)
				edit(ana, A, `set {word}2 1\n`)
				assert.equal(build(A).code, `set {word}1 1\n`)
				assert.equal(#texts.later, 1)
			end
			local function gone(code: string)
				assert.equal(#texts.later, 0)
				local asked = #it.place.asked
				later(it, 60)
				assert.equal(build(A).code, code)
				assert.equal(#it.place.asked, asked)
			end
			-- To the menu, and back.
			wait("a")
			ana.link:leave()
			gone("set a1 1\n")
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			it.tick(1)
			-- A new round.
			wait("b")
			it.game:begin()
			gone("")
			it.tick(5)
			for _, machine in { ana, bo } do
				machine.link:send({ type = "connectConfirm" })
			end
			it.tick(1)
			-- Kicked.
			wait("d")
			for _, player in Groups.player do
				if player.name == "ana" then
					player:kick("enough", 0)
				end
			end
			it.tick(2)
			gone("set d1 1\n")
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			it.tick(1)
			-- Out of the place.
			wait("c")
			it.game:remove(ana.player)
			gone("set c1 1\n")
		end)
	end,

	["nor is it set when they leave, or another program is, while the filter has it"] = function()
		setup(function(it)
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.tick(1)
			edit(ana, A, "set one 1\n")
			edit(ana, A, "set two 1\n")
			local filter = slowFilter(it)
			later(it, 60)
			assert.equal(build(A).code, "set one 1\n")
			coroutine.wrap(edit)(bo, A, "end\n")
			-- Ana's own next one comes after it.
			coroutine.wrap(edit)(ana, B, "end\n")
			assert.equal(build(B).code, "")
			local first = table.clone(ana.events)
			it.tick(1)
			filter.answer()
			assert.equal(build(A).code, "set two 1\n")
			filter.answer()
			assert.equal(build(A).code, "end\n")
			filter.answer()
			assert.equal(build(B).code, "end\n")
			assert.equal(ana.events, first)

			-- Bo's is set first.
			edit(ana, A, "set two 2\nset other 1\n")
			later(it, 60)
			coroutine.wrap(edit)(bo, A, "stop\n")
			filter.answer(2)
			assert.equal(build(A).code, "stop\n")
			filter.answer()
			assert.equal(build(A).code, "stop\n")

			later(it, 60)
			coroutine.wrap(edit)(ana, A, "set three 1\n")
			filter.answer()
			edit(ana, A, "set four 1\n")
			later(it, 60)
			coroutine.wrap(edit)(bo, A, "end\nend\nset @unit\n")
			ana.link:leave()
			filter.answer()
			assert.equal(build(A).code, "set three 1\n")
			filter.answer()
			assert.equal(build(A).code, "end\nend\nset @unit\n")
		end)
	end,

	["a processor that is gone, another, or another team's by then keeps what it has"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			local asked = 0
			local function wait(word: string)
				edit(ana, A, `set {word}1 1\n`)
				edit(ana, A, `set {word}2 1\n`)
				assert.equal(#it.game.options.texts.later, 1)
				asked = #it.place.asked
				table.clear(ana.events)
			end
			local function dropped()
				later(it, 60)
				assert.equal(#it.game.options.texts.later, 0)
				assert.equal({ #it.place.asked, #ana.events }, { asked, 0 })
				assert.equal(it.place.server.warnings, {})
			end
			local tile = Vars.world:tile(A.x, A.y)
			wait("a")
			tile:setNet(Blocks.air)
			dropped()
			assert.equal(tile.build, nil)
			-- Another is there in its place.
			tile:setNet(Blocks.microProcessor, Team.sharded, 0)
			wait("b")
			tile:setNet(Blocks.air)
			tile:setNet(Blocks.microProcessor, Team.sharded, 0)
			dropped()
			assert.equal(tile.build.code, "")
			wait("c")
			tile.build:changeTeam(Team.crux)
			dropped()
			assert.equal(tile.build.code, "set c1 1\n")
			-- The player is of another team.
			tile.build:changeTeam(Team.sharded)
			wait("d")
			Groups.player:index(0):setTeam(Team.crux)
			dropped()
			assert.equal(tile.build.code, "set d1 1\n")
		end)
	end,

	["what is linked while a program waits stays linked"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			local function links(): { string }
				local out = {}
				for _, one in build(A).links do
					table.insert(out, `{one.name} {one.x} {one.y}`)
				end
				return out
			end
			edit(ana, A, "set one 1\n")
			edit(ana, A, "set two 1\n")
			ana.link:send({ type = "tileConfig", build = A, value = Point2.pack(MESSAGE.x, MESSAGE.y) })
			assert.equal(links(), { "message1 14 10" })
			assert.equal(#it.game.options.texts.later, 1)
			later(it, 60)
			assert.equal(build(A).code, "set two 1\n")
			assert.equal(links(), { "message1 14 10" })
			-- And what is unlinked, not.
			edit(ana, A, "set three 1\n", { link("message1", -2, 0) })
			ana.link:send({ type = "tileConfig", build = A, value = Point2.pack(MESSAGE.x, MESSAGE.y) })
			later(it, 60)
			assert.equal(build(A).code, "set three 1\n")
			assert.equal(links(), {})
		end)
	end,

	["a link's own name is a player's word, as the game's isn't"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			edit(ana, A, "end\n", { link("message1", -2, 0) })
			assert.equal(build(A).links:first().name, "message1")
			local before = #it.place.asked
			edit(ana, A, "stop\n", { link("message1 is bad", -2, 0) })
			assert.equal(it.place.asked[before + 1], `{ana.player.UserId} PublicChat: stop\nmessage1 is bad`)
			assert.equal(ana.events, { { "textRefused", "code" } })
			assert.equal({ build(A).code, build(A).links:first().name }, { "end\n", "message1" })
			-- It is a new text.
			edit(ana, A, "stop\n", { link("message1 is fine", -2, 0) })
			assert.equal(ana.events[2], { "textWaits", A })
		end)
	end,

	["a player sets so many blocks in six seconds, as upstream has it"] = function()
		setup(function(it)
			local ana = it.enter("ana")
			it.tick(1)
			local texts = it.game.options.texts
			local set = 0
			for i = 1, 40 do
				local code = `set result {i}\n{string.rep("end\n", i)}`
				edit(ana, A, code)
				set += if build(A).code == code then 1 else 0
			end
			-- They are all the same to the filter, which was asked once.
			assert.equal(set, 25)
			assert.equal(#it.place.asked, 1)
			it.tick(6 * 60 + 2)
			edit(ana, A, "end\n")
			assert.equal(build(A).code, "end\n")
			-- With other words of the language each time, it is asked no more often than that either.
			local names: { string } = {}
			for _, item in Vars.content:items() do
				table.insert(names, `@{item.name}`)
			end
			for _, liquid in Vars.content:liquids() do
				table.insert(names, `@{liquid.name}`)
			end
			assert.truthy(#names > texts.asks.burst)
			it.tick(6 * 60 + 2)
			local asked = #it.place.asked
			table.clear(ana.events)
			for _, name in names do
				edit(ana, A, `ubind {name}\n`)
			end
			assert.equal(#it.place.asked, asked + 25)
			assert.equal(build(A).code, `ubind {names[25]}\n`)
			assert.equal(#ana.events, #names - 25)
			assert.equal(ana.events[1], { "textRefused", "often" })
		end)
	end,

	["only so many programs of a player wait"] = function()
		games.setup(function(it)
			local most = it.place.server.load("roblox/server/Texts").MOST_LATER
			for i = 1, most + 1 do
				it.options.map.blocks[3 + i] = { block = "micro-processor", x = 10 + i, y = 20 }
			end
			it.game:begin()
			local ana = it.enter("ana")
			it.tick(1)
			edit(ana, A, "set one 1\n")
			for i = 1, most + 1 do
				edit(ana, { x = 10 + i, y = 20 }, `set word{i} 1\n`)
			end
			assert.equal(#it.game.options.texts.later, most)
			assert.equal(ana.events[most], { "textWaits", { x = 10 + most, y = 20 } })
			assert.equal(ana.events[most + 1], { "textRefused", "soon" })
		end)
	end,

	["the language's words are its instructions, operators and variables, and what links are called"] = function()
		setup(function(it)
			local Code = it.place.server.load("roblox/server/Code")
			local function own(code: string, links: { string }?): string
				local _, theirs = Code.words(code, links)
				return theirs
			end
			-- Every statement as the editor adds it, but for the texts in it.
			for _, make in LogicIO.allStatements do
				local out = StringBuilder.new()
				LogicIO.write(make(), out)
				local code = string.gsub(out:toString(), '"[^"]*"', "0")
				assert.equal(own(code), "", code)
			end
			for _, flag in BlockFlag.all do
				assert.equal(own(`ulocate building {flag.name} true @copper outx outy found building`), "")
			end
			for code, theirs in
				{
					["op idiv x @thisx @links"] = "",
					["set x @nosuchthing"] = "@nosuchthing",
					["set x @Copper"] = "@Copper",
					["read x cell1 0\nread x bank12 0"] = "",
					["read x cell 0\nread x cell01 0\nread x cell6001 0\nread x cells1 0"] = "cell\ncell01\ncell6001\ncells1",
					['print "set"#add\nset add 1'] = "set\nadd",
					['set x "message1"'] = "message1",
					["mylabel:\njump mylabel always"] = "mylabel:\nmylabel",
				}
			do
				assert.equal(own(code), theirs, code)
			end
			assert.equal(own("end", { "message1", "messages", " ", "message1", "node3" }), "messages")
		end)
	end,
}
