--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client's start leaves for later (roblox/client/Launcher): the planets' meshes, the maps' pictures and the enemies' base parts.

local assert = require("../assert")
local BaseRegistry = require("../../src/core/ai/BaseRegistry") :: any
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local GameState = require("../../src/core/core/GameState") :: any
local Items = require("../../src/core/content/Items") :: any
local keep = require("../keep")
local Maps = require("../../src/core/maps/Maps") :: any
local players = require("./players")
local Seq = require("../../src/core/arc/struct/Seq")
local Vars = require("../../src/core/Vars") :: any

type Shown = clients.Shown

local tests = {}

local function straight(player: players.Player)
	player.said = { straight = true, leaves = false, menu = nil, paused = nil, source = nil }
end

-- A small world, as one that has come from a server.
local function world()
	Vars.world:loadGenerator(20, 20, function(tiles: any)
		tiles:fill()
	end)
end

local function unmade(): number
	local count = 0
	for _, planet in Vars.content:planets() do
		count += if planet.unmade then 1 else 0
		if not planet.unmade then
			assert.truthy(planet.mesh ~= nil, planet.name)
		end
	end
	return count
end

-- Runs a test with a method in another's place.
local function with(class: any, name: string, method: any, run: () -> ())
	local was = class[name]
	class[name] = method
	local ok, message = pcall(run)
	class[name] = was
	if not ok then
		error(message, 0)
	end
end

-- Runs a test with two maps of the player's own that have no pictures, and with what was loaded and made of them.
local function withMaps(run: (loads: { any }, made: { any }) -> ())
	local loads, made = {}, {}
	with(Maps, "all", function(): any
		return Seq.with("one", "two")
	end, function()
		with(Maps, "loadPreviews", function(maps: any, only: any)
			assert.equal(only.size, 1, "one a frame")
			table.insert(loads, only:first())
			maps:queueNewPreview(only:first())
		end, function()
			with(Maps, "createAllPreviews", function(maps: any)
				assert.equal(maps.previewList.size, 1, "one a frame")
				table.insert(made, maps.previewList:first())
				maps.previewList:clear()
			end, function()
				run(loads, made)
			end)
		end)
	end)
end

tests["the menu is up before the planets and the maps' pictures are, and they come beside it"] = clients.playing(
	false,
	function(shown: Shown)
		withMaps(function(loads, made)
			repeat
				assert.equal(#loads, 0)
				shown.frame(1)
			until Vars.clientLoaded
			-- Somebody is on the way into a game at once.
			with(getmetatable(Vars.net), "active", function(): boolean
				return true
			end, function()
				local loaded, later = #loads, unmade()
				assert.truthy(loaded <= 1)
				shown.frame(30)
				assert.equal(#loads, loaded)
				assert.truthy(unmade() >= later - 1)
			end)
			shown.frame(60)
			assert.equal(loads, { "one", "two" })
			table.sort(made)
			assert.equal(made, { "one", "two" })
			assert.equal(unmade(), 0)
		end)
	end
)

local load: any = nil
tests["a world that has come counts as loading until its player has been in it for a second"] = clients.playing(
	false,
	function(shown: Shown)
		withMaps(function()
			shown.load()
			shown.frame(40)
			local Breaks = load("roblox/client/Breaks")
			local said, there, dead = {}, 0, true
			with(Breaks, "loads", function(is: boolean)
				table.insert(said, is)
			end, function()
				with(getmetatable(Vars.player), "dead", function(): boolean
					return dead
				end, function()
					local function until_(most: number): number
						world()
						table.clear(said)
						there = 0
						while said[1] == nil do
							shown.frame(1)
							there += 1
							assert.truthy(there <= most, `{there} frames`)
							if there == 100 then
								dead = false
							end
						end
						assert.equal(said, { false })
						return there
					end
					local alive = until_(200)
					assert.truthy(
						alive >= 159 and alive <= 161,
						`the unit is there after 100, and it ends after {alive}`
					)
					-- Who watches has no unit.
					with(getmetatable(Vars.player), "dead", function(): boolean
						return true
					end, function()
						assert.truthy(until_(400) >= 180)
					end)
				end)
			end)
		end)
	end,
	function(player)
		straight(player)
		load = player.world.load
	end
)

tests["the map editor and other dialogs that few open are made as somebody does, once, and aren't shown until then"] = clients.playing(
	false,
	function(shown: Shown)
		shown.load()
		shown.frame(5)
		local ui = Vars.ui
		for _, name in { "picker", "effects", "editor", "bans", "admins", "traces", "fullText", "campaignComplete" } do
			ui[name]:hide()
			assert.equal(ui[name]:isShown(), false, name)
			-- A dialog has children.
			assert.errors(function()
				return ui[name].children
			end, "left out")
		end
		local stood = ui.editor
		ui.editor:show()
		shown.frame(2)
		local made = ui.editor
		assert.equal({ rawequal(made, stood), made:isShown() }, { false, true })
		-- Who still has what stood for it opens the same one.
		made:hide()
		stood:show()
		shown.frame(2)
		assert.equal({ rawequal(ui.editor, made), made:isShown() }, { true, true })
		ui.fullText:showText("a title", "a text")
		assert.equal(ui.fullText:isShown(), true)
	end
)

tests["the enemies' base parts are read when somebody asks for one, once"] = clients.playing(
	false,
	function(shown: Shown)
		local loads = 0
		with(BaseRegistry, "load", function(bases: any)
			loads += 1
			bases.parts:add("a part")
		end, function()
			shown.load()
			shown.frame(30)
			assert.equal(loads, 0)
			assert.equal(Vars.bases.parts.size, 1)
			assert.equal(Vars.bases.parts:first(), "a part")
			assert.equal(Vars.bases:forResource(Items.copper) ~= nil, true)
			assert.equal(loads, 1)
		end)
	end,
	function(player: players.Player)
		player.files = table.clone(player.files :: any)
		player.files.basepartnames = "a.msch"
	end
)

tests["who goes straight into a game has the planets only if it is a campaign's, and not in its first seconds"] = clients.playing(
	false,
	function(shown: Shown)
		withMaps(function(loads)
			shown.load()
			shown.frame(40)
			local later = unmade()
			assert.equal(later > 0, true)
			local campaign = false
			with(GameState, "isCampaign", function(): boolean
				return campaign
			end, function()
				world()
				shown.frame(700)
				assert.equal(unmade(), later, "a round of another mode")
				campaign = true
				world()
				shown.frame(500)
				assert.equal(unmade(), later, "the first seconds")
				shown.frame(200)
				assert.equal(unmade(), 0)
			end)
			assert.equal(#loads, 0, "the maps' pictures are for the menu")
		end)
	end,
	straight
)

return keep({ Core, Vars, FileSystem }, tests)
