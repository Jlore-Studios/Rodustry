--!strict
-- Rodustry: original file (GPL-3.0).
-- The menu in the world: a campaign's way to its planets, how it fits on the screen, and the entries of a place's own
-- (roblox/shared/Entries, docs/API.md, "Entries of your own"), from the option to the event that the place hears.

local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local Entries = require("../../roblox/shared/Entries")
local every = require("./everyscreen")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local GameState = require("../../src/core/core/GameState") :: any
local hosted = require("./hosted")
local Iconc = require("../../src/core/gen/Iconc") :: any
local keep = require("../keep")
local messaging = require("./messaging")
local players = require("./players")
local screens = require("./screens")
local Vars = require("../../src/core/Vars") :: any

local ALL = { "settings", "save", "load", "database", "host", "invite", "players", "quit" }
local SHOP = { id = "shop", text = "Shop", icon = "star" }
local VIP = { id = "vip-1", text = "[accent]Very Important, Really[]" }

-- A list with so many of a place's own before Quit.
local function with(count: number): { any }
	local out: { any } = { "settings", SHOP }
	for i = 2, count do
		table.insert(out, { id = `own{i}`, text = `Entry number {i}`, icon = if i % 3 == 0 then nil else "chat" })
	end
	table.insert(out, "quit")
	return out
end

-- The menu's buttons from the top left, by their names or texts, and each one's box.
local function buttons(): { { name: string, box: any } }
	local out = {}
	for _, child in Vars.ui.paused.cont:getChildren() do
		if child.visibleField then
			table.insert(out, { name = child.name or tostring(child:getText()), box = screens.boxOf(child) })
		end
	end
	return out
end

-- What is wrong with where the menu's buttons are: under the title, off the screen, or on each other.
local function misplaced(where: string)
	local paused = Vars.ui.paused
	local title = screens.boxOf(paused.titleTable)
	local all = buttons()
	for i, one in all do
		local box = one.box
		assert.truthy(box.top <= title.bottom + 1, `{where}: {one.name} lies over the title: {box.top} {title.bottom}`)
		assert.truthy(
			box.bottom >= -1 and box.left >= -1 and box.right <= Core.scene:getWidth() + 1,
			`{where}: {one.name} is off the screen`
		)
		assert.truthy(box.top - box.bottom >= 24, `{where}: {one.name} is {box.top - box.bottom} high`)
		for n = i + 1, #all do
			local other = all[n].box
			assert.truthy(
				box.left >= other.right - 1
					or other.left >= box.right - 1
					or box.bottom >= other.top - 1
					or other.bottom >= box.top - 1,
				`{where}: {one.name} and {all[n].name} lie on each other`
			)
		end
	end
end

local function sized(width: number, height: number, fingers: boolean, edges: { number }?): any
	return { width = width, height = height, edges = edges or { 0, 0, 0, 0 }, fingers = fingers }
end

-- Opens the menu as it is in a server's world, with so many entries of a place's own. The world here is the player's own.
local function visit(it: any, own: number, sector: any)
	local paused, net = Vars.ui.paused, Vars.net
	local rules = Vars.state.rules
	paused.entries = nil
	paused.own = if own > 0 then Entries.own(with(own)) else nil
	paused.credits = true
	paused.invites = function(): any
		return function() end
	end
	rules.sector = sector
	paused:show()
	net.client = function(): boolean
		return true
	end
	paused:rebuild()
	net.client = nil
	it.settle()
end

local function leave(it: any)
	Vars.ui.paused:hide()
	Vars.state.rules.sector = nil
	it.settle()
end

local function everywhere(fingers: boolean, sizes: { any }): () -> ()
	return screens.playing(sizes[1], function(it)
		every.play(it)
		for _, size in sizes do
			it.resize(size)
			it.settle()
			for _, own in { 0, 1, 4, 12 } do
				for _, sector in { false, Vars.content:sector("groundZero").sector } :: { any } do
					visit(it, own, sector or nil)
					local where = `{size.width}x{size.height}, {own} of its own, a sector: {sector ~= false}`
					misplaced(where)
					assert.equal(Vars.ui.paused:find("shop") ~= nil, own > 0, where)
					assert.equal(#buttons() >= own + 4, true, where)
					leave(it)
				end
			end
		end

		-- As the window changes, the menu that is open does.
		it.resize(sizes[1])
		it.settle()
		Vars.state.rules.sector = Vars.content:sector("groundZero").sector
		Vars.ui.paused:show()
		it.settle()
		for _, size in sizes do
			it.resize(size)
			it.settle()
			misplaced(`{size.width}x{size.height}, from another`)
		end
		leave(it)
	end, fingers)
end

local tests = {}

tests["at a computer the menu fits under its title in every window, also with a place's own entries"] =
	everywhere(false, {
		sized(1280, 720, false),
		sized(1920, 1080, false),
		sized(1100, 500, false),
		sized(911, 416, false),
	})

tests["on a phone the menu fits too"] = everywhere(true, {
	sized(844, 390, true, { 47, 0, 47, 21 }),
	sized(720, 360, true),
	sized(390, 844, true, { 0, 47, 0, 34 }),
})

tests["a campaign's menu leads to the planets and to research at a computer, over all else"] = screens.playing(
	"window",
	function(it)
		every.play(it)
		local paused, rules = Vars.ui.paused, Vars.state.rules
		paused:show()
		it.settle()
		assert.equal({ paused:find("planetmap"), paused:find("research") } :: any, {})
		paused:hide()
		it.settle()

		rules.sector = Vars.content:sector("groundZero").sector
		paused:show()
		it.settle()
		local all = buttons()
		assert.equal({ all[1].name, all[2].name }, { "planetmap", "research" })
		for i = 3, #all do
			assert.truthy(all[i].box.top <= all[1].box.bottom)
		end
		it.press(paused:find("research"))
		assert.equal(Vars.ui.research:isShown(), true)
		Vars.ui.research:hide()
		it.settle()
		it.press(paused:find("planetmap"))
		assert.equal({ paused:isShown(), Vars.ui.planet:isShown() }, { false, true })
		Vars.ui.planet:hide()
		it.settle()
		rules.sector = nil
	end
)

-- The place's own among the game's: where the list has them.
local function order(fingers: boolean): () -> ()
	return clients.playing(fingers, function(shown: clients.Shown)
		shown.load()
		shown.frame(30)
		local paused = Vars.ui.paused
		paused:rebuild()
		assert.equal(paused:find("shop"), nil, "a game of the player's own has none")
		Vars.ui.join:connect("roblox", Vars.port)
		shown.frame(5)
		Vars.state:set(GameState.State.playing)
		paused:show()
		shown.frame(30)
		local names = {}
		for _, one in buttons() do
			-- Those without a name have their text, "@quit" in a place without upstream's texts.
			table.insert(names, string.lower((string.gsub(one.name, "@", ""))))
		end
		local all, last = table.concat(names, " "), 0
		for _, name in { "first", "settings", "shop", "quit", "vip-1" } do
			local at = table.find(names, name) or 0
			assert.truthy(at > last, `{name} in {all}`)
			last = at
		end
		assert.equal(last, #names)

		-- A press closes the menu, and the server hears which it was.
		table.clear(shown.player.sent)
		paused:find("shop"):fireClick()
		shown.frame(60)
		assert.equal(paused:isShown(), false)
		local sent = {}
		for _, intent in shown.player.sent do
			if intent.type == "pressed" then
				table.insert(sent, intent)
			end
		end
		assert.equal(sent, { { type = "pressed", id = "shop" } })
	end, function(player: players.Player)
		player.said = {
			straight = false,
			leaves = false,
			paused = { { id = "first", text = "First" }, "settings", SHOP, "quit", VIP },
		}
	end)
end

tests["an entry of a place's own is where the list has it, and the server hears of a press, at a computer"] =
	order(false)

tests["an entry of a place's own is where the list has it, and the server hears of a press, on a phone"] = order(true)

tests["what a list of entries may be"] = function()
	Entries.check(nil, ALL, Iconc.NAMES)
	Entries.check({}, ALL, Iconc.NAMES)
	Entries.check({ "settings", SHOP, "quit", VIP }, ALL, Iconc.NAMES)
	Entries.check(with(Entries.MOST), ALL, Iconc.NAMES)
	for why, wrong in
		{
			['has no entry "shop"'] = { "shop" },
			['has "id" by name'] = { id = "shop", text = "Shop" },
			["has names and tables, not a number"] = { 5 },
			["whose id is no text of 1 to 32 letters"] = { { text = "Shop" } },
			[`digits, "_" and "-": a,b`] = { { id = "a,b", text = "Shop" } },
			['with the id "quit", which is one of the game\'s'] = { { id = "quit", text = "Shop" } },
			['has two entries with the id "shop"'] = { SHOP, SHOP },
			["whose text isn't one line of 1 to 32 letters"] = { { id = "shop" } },
			['the entry "a", whose text'] = { { id = "a", text = "two\nlines" } },
			['the entry "b", whose text'] = { { id = "b", text = string.rep("é", 33) } },
			['the entry "c", whose text'] = { { id = "c", text = "  " } },
			[`with an icon that there isn't: "cart"`] = { { id = "shop", text = "Shop", icon = "cart" } },
			['has an entry with "name"'] = { { id = "shop", text = "Shop", name = "x" } },
			["has 12 entries of the place's own at most, not 13"] = with(13),
		} :: { [string]: any }
	do
		assert.errors(function()
			Entries.check(wrong, ALL, Iconc.NAMES)
		end, why)
	end
	for _, list in { {}, { "quit" }, { "settings", SHOP, "quit", VIP }, { VIP } } :: { { any } } do
		assert.equal(Entries.read(Entries.write(list)), list)
	end
	assert.equal(Entries.ids({ "settings", SHOP, VIP }), { shop = true, ["vip-1"] = true })
	assert.equal(Entries.ids(nil), {})
end

tests["the place hears which of its entries a player pressed, and nothing else of what a client says"] = function()
	hosted.setup(function(it)
		local heard: { any } = {}
		it.start({
			rounds = function(): any
				return hosted.options()
			end,
			paused = { "settings", SHOP, "quit", VIP },
			onEvent = function(event: any)
				if event.type == "pressed" then
					table.insert(heard, event)
				end
			end,
		})
		assert.equal(it.place.said.paused, { "settings", SHOP, "quit", VIP })
		local ana = it.enter("ana")
		local bo = it.place.machine("bo")
		it.beat(30)
		-- Who isn't in the world has no menu.
		bo.link:send({ type = "pressed", id = "shop" })
		for _, wrong in { "quit", "nothing", 5, true, "" } :: { any } do
			ana.link:send({ type = "pressed", id = wrong })
		end
		ana.link:send({ type = "pressed" })
		it.beat(1)
		assert.equal(heard, {})
		ana.link:send({ type = "pressed", id = "vip-1" })
		it.beat(1)
		assert.equal(#heard, 1)
		assert.equal(
			{ heard[1].player, heard[1].id, type(heard[1].tick) },
			{ tostring(ana.player.UserId), "vip-1", "number" }
		)

		-- A few a second at most.
		it.beat(120)
		table.clear(heard)
		for _ = 1, 50 do
			ana.link:send({ type = "pressed", id = "shop" })
		end
		it.beat(1)
		assert.equal(#heard, 3)
		it.beat(60)
		for _ = 1, 50 do
			ana.link:send({ type = "pressed", id = "shop" })
		end
		it.beat(1)
		assert.equal(#heard, 5)
		assert.equal(it.warnings, {})
	end)
end

tests["a wrong entry stops the start"] = function()
	hosted.setup(function(it)
		assert.errors(function()
			it.start({ rounds = hosted.options, paused = { { id = "shop" } } })
		end, `the option "paused" has the entry "shop", whose text`)
	end)
end

tests["a place that has the server by messages hears of its entries too"] = function()
	hosted.setup(function(it)
		local self = messaging.begin(it)
		self.ask("start", {
			playlist = { mode = "survival", maps = "ridges", seed = 3 },
			paused = { "settings", SHOP, "quit" },
		})
		assert.equal(it.place.said.paused, { "settings", SHOP, "quit" })
		local ana = self.enter("ana")
		it.beat(5)
		ana.link:send({ type = "pressed", id = "shop" })
		it.beat(1)
		local last = self.told[#self.told]
		assert.equal({ last[1], last[2].type, last[2].player, last[2].id }, {
			"event",
			"pressed",
			tostring(ana.player.UserId),
			"shop",
		})
	end)
end

return keep({ Core, Vars, FileSystem }, tests)
