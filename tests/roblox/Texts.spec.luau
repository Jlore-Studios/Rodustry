--!strict
-- Rodustry: original file (GPL-3.0).
-- What stands between players' texts and the world (roblox/server/Texts and Code), and what a client may show of a
-- printed text (roblox/client/Printed).

local assert = require("../assert")
local host = require("./host")
local LogicBlock = require("../../src/core/world/blocks/logic/LogicBlock") :: any
local Seq = require("../../src/core/arc/struct/Seq") :: any
local Zlib = require("../../src/core/java/Zlib")
local place = require("./place")

type Setup = {
	place: place.Place,
	texts: any,
	Texts: any,
	-- What came through, and what didn't and why.
	through: { any },
	refused: { string },
	-- Sends an intent, in a thread of its own as Roblox's events do. Returns the thread if it waits.
	send: (intent: any, player: any?) -> thread?,
	player: any,
}

-- hook replaces Roblox's filter.
local function setup(hook: ((text: string) -> string?)?): Setup
	local it: any = { place = place.new(), through = {}, refused = {} }
	local server = it.place.server
	it.Texts = server.load("roblox/server/Texts")
	local filter = server.load("roblox/server/TextFilter").new(hook)
	it.texts = it.Texts.new(filter, it.place.clock, function(_player: any, why: string, intent: any)
		table.insert(it.refused, `{intent.type}: {why}`)
	end)
	it.player = { UserId = 7 }
	function it.send(intent: any, player: any?): thread?
		local thread = coroutine.create(function()
			it.texts:pass(player or it.player, intent, function(clean: any)
				table.insert(it.through, clean)
			end)
		end)
		local ok, err = coroutine.resume(thread)
		if not ok then
			error(err, 0)
		end
		return if coroutine.status(thread) == "suspended" then thread else nil
	end
	return it
end

local AT = { x = 1, y = 2 }

local function code(text: string): any
	return { bytes = LogicBlock.compress(text, Seq.new()) }
end

local function config(value: any): any
	return { type = "tileConfig", build = AT, value = value }
end

return {
	["what a player writes for others goes through the filter, and the rest as it is"] = function()
		local it = setup()
		local plain = {
			{ type = "tileTap", tile = AT },
			config(nil),
			config(5),
			config(""),
			config(" \n"),
			config({ item = "copper" }),
			config({ bytes = buffer.fromstring("no code, but a canvas's picture") }),
			{ type = "pingLocation", x = 1, y = 2 },
			{ type = "textInputResult", textInputId = 1 },
			{ type = "sendChatMessage", message = "/sync" },
			{ type = "sendChatMessage", message = "/help 2" },
			{ type = "sendChatMessage", message = "/vote y" },
		}
		for i, intent in plain do
			it.send(intent)
			assert.truthy(rawequal(it.through[i], intent), tostring(i))
		end
		assert.equal(it.place.asked, {})
		table.clear(it.through)

		for _, intent in
			{
				config("a bad sign"),
				{ type = "pingLocation", x = 1, y = 2, text = "bad place" },
				{ type = "textInputResult", textInputId = 1, text = "bad answer" },
				{ type = "sendChatMessage", message = "/votekick me bad" },
			} :: { any }
		do
			it.send(intent)
			it.place.now += it.Texts.SECONDS
		end
		assert.equal(it.through, {
			config("a ### sign"),
			{ type = "pingLocation", x = 1, y = 2, text = "### place" },
			{ type = "textInputResult", textInputId = 1, text = "### answer" },
			{ type = "sendChatMessage", message = "/votekick me ###" },
		})
		assert.equal(it.place.asked[1], "7 PublicChat: a bad sign")
		assert.equal(it.refused, {})
	end,

	["what is typed into a menu goes through the filter, and the choice counts without it"] = function()
		local it = setup()
		local function menu(...: any): any
			local values = {}
			for i, value in { ... } do
				values[i] = { id = `v{i}`, value = value }
			end
			return { type = "menuBuilderChoose", menuId = 1, results = { result = "bad button", values = values } }
		end
		it.send(menu(true, 5, ""))
		it.send({ type = "menuBuilderChoose", menuId = 1, results = 5 })
		it.send({ type = "menuBuilderChoose", menuId = 1, results = { values = "x" } })
		assert.equal(it.place.asked, {})
		-- Nothing typed is an answer too.
		assert.equal(it.through[1], menu(true, 5, ""))
		table.clear(it.through)
		it.send(menu("a bad name", 5, "fine"))
		it.send(menu("another", 6, "fine"))
		local short = menu("another", 6, "fine")
		table.remove(short.results.values, 1)
		assert.equal(it.through, { menu("a ### name", 5, "fine"), short })
		assert.equal(it.refused, { "menuBuilderChoose: soon" })
	end,

	["a sector's name goes through the filter, and so do the blocks that a launch brings"] = function()
		local it = setup()
		it.send({ type = "renameSector", sector = "groundZero", name = "bad home" })
		assert.equal(it.through[1], { type = "renameSector", sector = "groundZero", name = "### home" })
		it.send({ type = "renameSector", sector = "groundZero", name = "a new one" })
		assert.equal(it.refused, { "renameSector: soon" })
		table.clear(it.through)
		table.clear(it.refused)

		local plain = {
			{ type = "playSector", sector = "frozenForest" },
			{ type = "playSector", sector = "frozenForest", loadout = "core-shard" },
			{ type = "playSector", sector = "frozenForest", loadout = { blocks = 5 } },
		}
		for i, intent in plain :: { any } do
			it.send(intent)
			assert.truthy(rawequal(it.through[i], intent), tostring(i))
		end
		table.clear(it.through)

		local function launch(...: any): any
			local blocks = {}
			for i, value in { ... } do
				blocks[i] = { block = "message", x = i, y = 0, rotation = 0, config = value }
			end
			return { type = "playSector", sector = "frozenForest", loadout = { width = 9, height = 1, blocks = blocks } }
		end
		local function configs(): { any }
			local out = {}
			local last = it.through[#it.through]
			assert.equal(last.loadout.width, 9)
			for i, block in last.loadout.blocks do
				assert.equal({ block.block, block.x }, { "message", i } :: { any })
				out[i] = block.config or "none"
			end
			return out
		end
		local item, clear = { item = "copper" }, code("print x")
		it.place.now += it.Texts.SECONDS
		local all = launch("a bad sign", item, clear, code("print bad"), "a bad sign", "good")
		it.send(all)
		assert.equal(configs(), { "a ### sign", item, clear, "none", "a ### sign", "good" } :: { any })
		assert.equal(it.refused, { "playSector: code" })
		-- As it was sent, it is no more than it was.
		assert.equal(all.loadout.blocks[1].config, "a bad sign")
		-- What was filtered before may be there again, and what is new too soon is left out. The launch goes.
		it.send(launch("good", "newer", 5))
		assert.equal(configs(), { "good", "none", 5 } :: { any })
		assert.equal(it.refused[2], "playSector: soon")

		it.place.now += it.Texts.SECONDS
		local many = {}
		for i = 1, it.Texts.MOST_LAUNCHED + 1 do
			many[i] = `text {i}`
		end
		it.send(launch(table.unpack(many)))
		local got = configs()
		assert.equal({ got[1], got[#many - 1], got[#many] }, { many[1], many[#many - 1], "none" })
		assert.equal(it.refused[3], "playSector: often")
		assert.equal(#it.through, 3)
	end,

	["chat is left to Roblox"] = function()
		local it = setup()
		for _, message in { "hello", "/t hello", "/a hello", "/t", "/\nt hello", "/t\thello", " /sync", "" } do
			it.send({ type = "sendChatMessage", message = message })
		end
		it.send({ type = "sendChatMessage" })
		it.send({ type = "sendChatMessage", message = 5 })
		assert.equal(it.through, {})
		assert.equal(#it.refused, 10)
		assert.equal(it.refused[1], "sendChatMessage: chat")
		assert.equal(it.place.asked, {})
	end,

	["one new text a minute, and what was filtered before is none"] = function()
		local it = setup()
		it.send(config("one"))
		it.send(config("one"))
		it.send(config("two"))
		it.send({ type = "pingLocation", x = 1, y = 2, text = "here" })
		it.send({ type = "textInputResult", textInputId = 3, text = "yes" })
		-- A ping still goes out, and a question is closed.
		assert.equal(it.through, {
			config("one"),
			config("one"),
			{ type = "pingLocation", x = 1, y = 2 },
			{ type = "textInputResult", textInputId = 3 },
		})
		assert.equal(it.refused, { "tileConfig: soon", "pingLocation: soon", "textInputResult: soon" })
		it.place.now = 59
		it.send(config("two"))
		assert.equal(#it.through, 4)
		-- Another player has their own minute, and leaving doesn't end it.
		it.send(config("two"), { UserId = 8 })
		assert.equal(#it.through, 5)
		it.texts:forget(it.player)
		it.send(config("two"))
		assert.equal(#it.through, 5)
		it.place.now = 60
		it.send(config("two"))
		assert.equal(#it.through, 6)
		assert.equal(#it.place.asked, 3)
	end,

	["what is kept of a player's texts has an end"] = function()
		local it = setup()
		local function size(of: { [string]: any }): number
			local n = 0
			for _ in of do
				n += 1
			end
			return n
		end
		local most, writer = it.Texts.MOST_KEPT, nil :: any
		for i = 1, most do
			it.send(config(code(`set word{i} 1`)))
			it.place.now += it.Texts.SECONDS
		end
		writer = it.texts.writers[it.player]
		assert.equal({ size(writer.filtered), writer.kept }, { most, most })
		assert.equal({ size(writer.configs), writer.read }, { most, most })
		it.send(config(code("set word 1")))
		assert.equal({ size(writer.filtered), writer.kept }, { 1, 1 })
		assert.equal({ size(writer.configs), writer.read }, { 1, 1 })
		assert.equal(#it.through, most + 1)
	end,

	["long texts are kept only up to so many bytes"] = function()
		local it = setup()
		local LONG = 40000
		-- What is really held, and what the writer counts.
		local function held(): ({ number }, { number })
			local writer = it.texts.writers[it.player]
			local filtered, configs = 0, 0
			for text, shown in writer.filtered do
				filtered += #text + #shown
			end
			for key, read in writer.configs do
				configs += #key + #(read.text or "")
			end
			return { filtered, configs }, { writer.filteredBytes, writer.configBytes }
		end
		local most, sends = { 0, 0 }, 20
		for i = 1, sends do
			it.send(config(code(`print "{string.rep(`word{i} `, LONG // 6)}"`)))
			it.place.now += it.Texts.SECONDS
			local really, counted = held()
			assert.equal(counted, really)
			most = { math.max(most[1], really[1]), math.max(most[2], really[2]) }
		end
		assert.equal(#it.through, sends)
		-- As much as there may be, and what goes over it with the last one.
		assert.truthy(most[1] > it.Texts.KEPT_BYTES and most[1] < it.Texts.KEPT_BYTES + 3 * LONG, tostring(most[1]))
		assert.truthy(most[2] > it.Texts.KEPT_BYTES and most[2] < it.Texts.KEPT_BYTES + 3 * LONG, tostring(most[2]))
	end,

	["a text the filter can't be asked about isn't taken"] = function()
		local broken = true
		local it = setup(function(text: string): string?
			return if broken then nil else text
		end)
		it.send(config("sign"))
		assert.equal(it.through, {})
		assert.equal(it.refused, { "tileConfig: filter" })
		broken = false
		it.place.now = 60
		it.send(config("sign"))
		assert.equal(#it.through, 1)
	end,

	["a processor's words are seen, and its code is taken as it is or not at all"] = function()
		local it = setup()
		local good = config(code('print "hello"\nset x 5551234567'))
		it.send(good)
		assert.truthy(rawequal(it.through[1], good))
		assert.equal(it.place.asked, { "7 PublicChat: print\nhello\nset\nx" })
		it.place.now = 60
		it.send(config(code('print "a bad thing"')))
		assert.equal(it.refused, { "tileConfig: code" })
		-- Two texts printed one after another.
		it.place.now = 120
		it.send(config(code('print "b"\nprint "ad"')))
		assert.equal(#it.refused, 2)
		-- Code without a word of the player's.
		it.send(config(code("")))
		it.send(config(code("  \n5 6")))
		assert.equal(#it.through, 3)
		assert.equal(#it.refused, 2)
	end,

	["the words in code are its texts, comments and names"] = function()
		local Code = setup().place.server.load("roblox/server/Code")
		for text, words in
			{
				[""] = "",
				["set a 1;set b 0x10 #a note; here\nset a %ff00aa"] = "set\na\nb\na note; here",
				['print "one two"print "\\u0062ad" #x'] = "print\none two\nbad\nx\none twobad",
				['print "a \\"b\\" \\\\ c\\nd"'] = 'print\na "b" \\ c\nd',
				['print "never closed\nset q 1'] = "print\nnever closed\nset\nq",
				["set @unit $x\r\rend"] = "set\n@unit\n$x\nend",
				['"\\ud800x\\udfffy"'] = "?x?y",
				['"" x'] = "x",
				['"\\\\"x'] = "\\\nx",
				['"\\'] = "\\",
				["#"] = "",
				["#one\n#one"] = "one",
				["1 x"] = "x",
			}
		do
			assert.equal(Code.words(text), words, text)
		end
	end,

	["a config that inflates past what a processor holds is refused, and costs little"] = function()
		local it = setup()
		local Code = it.place.server.load("roblox/server/Code")
		-- A version, a length, then zeros.
		local function bomb(size: number, length: number): buffer
			local bytes = buffer.create(size)
			buffer.writeu8(bytes, 0, 1)
			buffer.writeu32(bytes, 1, bit32.byteswap(length))
			return Zlib.deflate(bytes)
		end
		local large = bomb(3000000, 100)
		assert.truthy(buffer.len(large) < 4000)
		it.send(config({ bytes = large }))
		assert.equal(it.refused, { "tileConfig: code" })
		assert.equal({ Code.of(bomb(200000, 102401)) }, { nil, true, 200000 } :: any)
		assert.equal((Code.of(bomb(200000, 102400))), string.rep("\0", 102400))
		-- Nothing but the code, and less than it says, which the game passes over.
		local function cutTo(size: number): buffer
			local bytes = buffer.create(size)
			buffer.writeu8(bytes, 0, 1)
			buffer.writeu32(bytes, 1, bit32.byteswap(3))
			buffer.fill(bytes, 5, string.byte("x"))
			return Zlib.deflate(bytes)
		end
		assert.equal({ Code.of(cutTo(8)) }, { "xxx", false, 8 } :: any)
		assert.equal({ Code.of(cutTo(7)) }, { nil, false, 7 } :: any)
		assert.equal({ Code.of(Zlib.deflate(buffer.create(4))) }, { nil, false, 4 } :: any)
		assert.equal({ Code.of(Zlib.deflate(buffer.create(5))) }, { "", false, 5 } :: any)
		-- Damaged after the code, which LogicBuild takes too.
		local whole = LogicBlock.compress(string.rep('print "bad"\n', 50), Seq.new())
		local cut = buffer.create(buffer.len(whole) - 6)
		buffer.copy(cut, 0, whole, 0, buffer.len(cut))
		assert.equal((Code.of(cut)), string.rep('print "bad"\n', 50))

		-- So much is inflated for one player, and then no more for a while.
		local inflated = 0
		local of = Code.of
		Code.of = function(bytes: buffer): (string?, boolean, number)
			local text, tooLarge, size = of(bytes)
			inflated += size
			return text, tooLarge, size
		end
		for i = 1, 40 do
			it.send(config({ bytes = bomb(300000 + i, 0) }))
		end
		assert.truthy(inflated < it.Texts.INFLATED + 400000, tostring(inflated))
		assert.equal(it.refused[#it.refused], "tileConfig: soon")
		-- A quarter of it in each second.
		it.place.now = 100
		for i = 1, 40 do
			it.send(config({ bytes = bomb(300000 + i, 1) }))
		end
		inflated = 0
		it.place.now += 2
		for i = 1, 40 do
			it.send(config({ bytes = bomb(300000 + i, 2) }))
		end
		assert.truthy(
			inflated > it.Texts.INFLATED / 4 and inflated < it.Texts.INFLATED / 2 + 400000,
			tostring(inflated)
		)
		it.place.now = 200
		it.send(config({ bytes = bomb(300000, 0) }))
		assert.equal(#it.through > 0, true)
		-- The same config again is no work.
		local before = inflated
		for _ = 1, 10 do
			it.send(config({ bytes = bomb(300000, 0) }))
		end
		assert.equal(inflated, before)
	end,

	["a plan waits for its text while the others go on"] = function()
		local waiting: thread? = nil
		local answer: ((text: string) -> string)?
		local it = setup(function(text: string): string
			waiting = coroutine.running()
			coroutine.yield()
			return (answer :: any)(text)
		end)
		answer = function(text)
			return (string.gsub(text, "bad", "###"))
		end
		local wall = { x = 1, y = 1, block = "copper-wall" }
		local sign = { x = 2, y = 1, block = "message", config = "bad sign" }
		local fine = { x = 3, y = 1, block = "micro-processor", config = code("set fine 1") }
		local bare = { x = 4, y = 1, block = "micro-processor", config = code("set bad 1") }
		local function snapshot(plans: { any }): any
			return { type = "clientSnapshot", x = 5, plans = plans }
		end
		local all = snapshot({ sign, wall, fine, bare })
		local thread = it.send(all)
		assert.truthy(thread ~= nil)
		assert.equal(it.through, { snapshot({ wall }) })
		-- The next ones ask for nothing, and go on.
		assert.equal(it.send(all), nil)
		assert.equal(it.send({ type = "clientSnapshot", x = 6 }), nil)
		assert.equal(#it.through, 3)
		-- Three texts are one new one.
		for _ = 1, 3 do
			assert.truthy(coroutine.resume(waiting :: thread))
		end
		assert.equal(coroutine.status(thread :: thread), "dead")
		-- Whose code it is counts for what it prints.
		assert.equal(it.texts.coder, nil)
		it.send(all)
		assert.equal(it.texts.coder, 7)
		assert.equal(
			it.through[4],
			snapshot({
				{ x = 2, y = 1, block = "message", config = "### sign" },
				wall,
				fine,
				{ x = 4, y = 1, block = "micro-processor" },
			})
		)
		assert.equal(sign.config, "bad sign")
		-- Another text before the minute is over stays out.
		local new = snapshot({ { x = 2, y = 1, block = "message", config = "new" }, wall })
		assert.equal(it.send(new), nil)
		assert.equal(it.through[5], snapshot({ wall }))
		it.place.now = 60
		it.send(new)
		-- However long the filter takes, it is asked once.
		it.place.now = 180
		assert.equal(it.send(new), nil)
		coroutine.resume(waiting :: thread)
		table.remove(it.through)
		it.send(new)
		assert.equal(it.through[7], new)
		-- More plans than the world takes are its to refuse, and none that isn't a table is looked into.
		local many = snapshot(table.create(21, sign))
		it.send(many)
		assert.truthy(rawequal(it.through[8], many))
		-- One alone is looked at too.
		it.send(snapshot({ sign }))
		assert.equal(table.remove(it.through).plans[1].config, "### sign")
		it.send(snapshot(table.create(20, sign)))
		assert.equal(#it.through[9].plans, 20)
		assert.equal(it.through[9].plans[1].config, "### sign")
		table.remove(it.through)
		it.send(snapshot({ 5 :: any, "x" }))
		assert.equal(it.through[9], snapshot({ 5 :: any, "x" }))
	end,

	["what a player does after a text waits for it, and is lost if they leave"] = function()
		local waiting: thread
		local it = setup(function(text: string): string
			waiting = coroutine.running()
			coroutine.yield()
			return text
		end)
		local tap = { type = "tileTap", tile = AT }
		assert.truthy(it.send(config("first")) ~= nil)
		assert.equal(it.send(config("first")), nil)
		assert.equal(it.send(tap), nil)
		it.send({ type = "clientSnapshot" })
		it.send(tap, { UserId = 9 })
		assert.equal(it.through, { { type = "clientSnapshot" }, tap } :: { any })
		coroutine.resume(waiting)
		assert.equal(it.through, { { type = "clientSnapshot" }, tap, config("first"), config("first"), tap } :: { any })
		-- Not without end.
		it.place.now = 60
		table.clear(it.through)
		it.send(config("second"))
		for _ = 1, it.Texts.MOST_WAITING + 50 do
			it.send(tap)
		end
		coroutine.resume(waiting)
		assert.equal(#it.through, 1 + it.Texts.MOST_WAITING)

		it.place.now = 120
		table.clear(it.through)
		it.send(config("third"))
		it.send(tap)
		it.texts:forget(it.player)
		coroutine.resume(waiting)
		assert.equal(it.through, {})
	end,

	["an intent that fails doesn't hold up the next"] = function()
		local it = setup()
		local through = 0
		for i = 1, 2 do
			it.texts:pass(it.player, { type = "tileTap" }, function()
				through += 1
				if i == 1 then
					error("broken")
				end
			end)
		end
		assert.equal(through, 2)
		assert.equal(#it.place.server.warnings, 1)
	end,

	["a printed text shows as the server returns it"] = function()
		local it = setup()
		it.texts:serve()
		local remote = it.place.functions[it.Texts.REMOTE]
		it.send(config(code('print "x"')))
		table.clear(it.place.asked)
		-- It is taken for the text of whoever last wrote code.
		assert.equal(remote.OnServerInvoke({ UserId = 9 }, "a bad print"), "a ### print for 9")
		assert.equal(it.place.asked, { "7 PublicChat: a bad print" })
		assert.truthy(remote.Parent ~= nil)
		assert.equal(remote.OnServerInvoke({ UserId = 9 }, 5), nil)
		local longest = string.rep("a", it.Texts.MOST_PRINTED)
		assert.equal(remote.OnServerInvoke({ UserId = 9 }, longest), longest .. " for 9")
		assert.equal(remote.OnServerInvoke({ UserId = 9 }, string.rep("a", it.Texts.MOST_PRINTED + 1)), nil)
		local answers = 0
		for _ = 1, it.Texts.PRINTS + 5 do
			answers += if remote.OnServerInvoke({ UserId = 10 }, "text") ~= nil then 1 else 0
		end
		assert.equal(answers, it.Texts.PRINTS)
		-- Four more in a second.
		it.place.now += 1
		for _ = 1, 10 do
			answers += if remote.OnServerInvoke({ UserId = 10 }, "text") ~= nil then 1 else 0
		end
		assert.equal(answers, it.Texts.PRINTS + 4)

		local world = host.new()
		local asked: { string }, later: { () -> () } = {}, {}
		local reply: string? = "shown"
		world.replicated.RodustryPrinted = {
			InvokeServer = function(_self: any, text: string): string?
				table.insert(asked, text)
				return reply
			end,
		}
		local now = 100
		local Printed = world.load("roblox/client/Printed")
		local printed = Printed.new(function()
			return now
		end, function(run: () -> ())
			table.insert(later, run)
		end)
		assert.equal(printed:get("wave 5"), "")
		assert.equal(printed:get("other"), "")
		assert.equal(#later, 1)
		table.remove(later, 1)()
		assert.equal(printed:get("wave 5"), "shown")
		-- Numbers show at once, unless they could be someone's telephone.
		assert.equal(printed:get("12.5% 3/4"), "12.5% 3/4")
		assert.equal(printed:get(""), "")
		assert.equal(printed:get("123 456"), "123 456")
		assert.equal(printed:get("1234567"), "")
		table.remove(later, 1)()
		assert.equal(printed:get("1234567"), "shown")
		assert.equal(printed:get("555 123 4567"), "")
		reply = nil
		table.remove(later, 1)()
		assert.equal(asked, { "wave 5", "1234567", "555 123 4567" })
		assert.equal(printed:get("555 123 4567"), "")
		assert.equal(#later, 0)
		now += Printed.AGAIN
		printed:get("555 123 4567")
		assert.equal(#later, 1)
		table.remove(later, 1)()
		-- What it keeps has an end.
		reply = "s"
		for i = 1, Printed.MOST * 2 do
			printed:get(`text {i}`)
			table.remove(later, 1)()
		end
		assert.truthy(printed.count <= Printed.MOST)
		local kept = 0
		for _ in printed.texts do
			kept += 1
		end
		assert.equal(kept, printed.count)
	end,
}
