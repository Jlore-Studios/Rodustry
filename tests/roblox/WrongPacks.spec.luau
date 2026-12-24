--!strict
-- Rodustry: original file (GPL-3.0).
-- Packs that can't be (docs/API.md, "Packs of a place" and "Packs"): each is refused as the server starts, with an error that names the
-- pack and what of it, and never first by a player's machine, which only shows nothing for it.

local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local Host = require("../../src/api/Host")
local hosted = require("./hosted")
local keep = require("../keep")
local messaging = require("./messaging")
local roblox: any = require("@lune/roblox")
local Vars = require("../../src/core/Vars") :: any

type Hosted = hosted.Hosted

local DUO = { image = "rbxassetid://1", width = 32, height = 32 }

-- A pack with a sprite of the duo's that has these fields besides. NONE takes one away.
local NONE = {}
local function duo(change: { [string]: any }): any
	local sprite: any = table.clone(DUO)
	for name, value in change do
		sprite[name] = if value == NONE then nil else value
	end
	return { name = "mine", sprites = { duo = sprite } }
end

-- Whether it is refused with these words, and nothing has begun: no client finds a thing.
local function refuses(it: Hosted, options: any, why: string)
	local ok, said = pcall(it.start, options)
	assert.equal({ ok, said } :: { any }, { false, why } :: { any })
	assert.equal(it.place.functions.RodustryPacks, nil)
	assert.equal(it.warnings, {})
end

-- What a round is made of, with this content pack in it.
local function with(pack: string): any
	local made = hosted.options()
	made.packs = { pack }
	return made
end

-- One with this content, and these fields besides.
local function tin(kind: string, data: string, more: string?): string
	return `\{"name": "mine", "content": [\{"type": "{kind}", "name": "tin", "data": {data}}]{more or ""}}`
end

local function sprites(list: string): string
	return tin(
		"block",
		'{"type": "ItemTurret", "drawer": {"type": "DrawTurret", "parts": [{"suffix": "-arm", "name": "claw"}]}}',
		`, "sprites": \{{list}}`
	)
end

local function sprite(name: string, image: string?): string
	return `"{name}": \{"image": "{image or "rbxassetid://1"}", "width": 32, "height": 32}`
end

local function module(name: string, returns: any): any
	return {
		Name = name,
		ClassName = "ModuleScript",
		value = returns,
		IsA = function(_self: any, class: string): boolean
			return class == "ModuleScript" or class == "LuaSourceContainer"
		end,
		GetChildren = function(): { any }
			return {}
		end,
	}
end

local function folder(children: { any }): any
	return {
		GetChildren = function(): { any }
			return children
		end,
	}
end

return keep({ Core, Vars }, {
	["what a place gives as its packs is refused by the pack's name and the field's"] = function()
		hosted.setup(function(it)
			local still = roblox.Instance.new("Part")
			still.Name, still.Archivable = "rock", false
			local mine = 'the pack "mine"'
			local of = 'the pack "mine", the sprite "duo"'
			for _, case in
				{
					{ duo({}), `the option "packs" is a list` },
					{
						{ '{"name": "mine"}' },
						`pack 1 is a table, not a text: a content pack's JSON is for the "packs" of what rounds returns`,
					},
					{ { duo({}), 5 }, "pack 2 is a table, not 5" },
					{ { { sprites = {} } }, "pack 1 has a name, a text" },
					{ { { name = 5 } }, "pack 1 has a name, a text" },
					-- What the world's own are listed as.
					{ { { name = "" } }, "pack 1 has a name, a text" },
					{ { duo({}), duo({}) }, `two packs have the name "mine"` },
					{ { { name = "mine", sprite = { duo = DUO } } }, `{mine} has no "sprite"` },
					{ { { name = "mine", planets = "serpulo" } }, `{mine}: "planets" is a table, not "serpulo"` },
					{
						{ { name = "mine", planets = { "mars" } } },
						`{mine}: its planets are "serpulo" and "erekir", and not "mars"`,
					},
					{ { { name = "mine", planets = {} } }, `{mine}: its planets are one or more, or left out for all` },
					{ { { name = "mine", planets = { serpulo = true } } }, `{mine}: its planets is a list` },
					{ { { name = "mine", sprites = "duo" } }, `{mine}: "sprites" is a table, not "duo"` },
					{ { { name = "mine", sprites = { DUO } } }, `{mine}: its sprites are by name, not a list` },
					{
						{ { name = "mine", sprites = { dou = DUO } } },
						`{mine}, the sprite "dou": the game has no sprite of this name`,
					},
					{
						{ { name = "mine", sprites = { ["dou@gold"] = DUO } } },
						`{mine}, the sprite "dou@gold": the game has no sprite of this name`,
					},
					{
						{ { name = "mine", sprites = { duo = "rbxassetid://1" } } },
						`{of} is a table with image, width and height, not "rbxassetid://1"`,
					},
					{ { duo({ image = NONE }) }, `{of} has no image` },
					{ { duo({ width = NONE }) }, `{of} has no width` },
					{ { duo({ height = NONE }) }, `{of} has no height` },
					{ { duo({ lefft = 1 }) }, `{of} has no "lefft"` },
					{ { duo({ image = 12 }) }, `{of}: "image" is a text, not 12` },
					{ { duo({ width = "32" }) }, `{of}: "width" is a number, not "32"` },
					{ { duo({ width = 0 }) }, `{of}: its width is a whole number of pixels from 1, not 0` },
					{ { duo({ height = 1.5 }) }, `{of}: its height is a whole number of pixels from 1, not 1.5` },
					{ { duo({ width = 0 / 0 }) }, `{of}: its width is a whole number of pixels from 1, not nan` },
					{ { duo({ height = math.huge }) }, `{of}: its height is a whole number of pixels from 1, not inf` },
					{ { duo({ left = 5 }) }, `{of} is on a page, so it has both left and top` },
					{ { duo({ top = 5 }) }, `{of} is on a page, so it has both left and top` },
					{ { duo({ left = 5, top = 0.5 }) }, `{of}: its top is a whole number of pixels, not 0.5` },
					{
						{ duo({ pageWidth = 256 }) },
						`{of} has the size of a page, so it has left and top too: where on it the sprite is`,
					},
					{
						{ duo({ left = 0, top = 0, pageHeight = 0 }) },
						`{of}: its pageHeight is a whole number of pixels from 1, not 0`,
					},
					{
						{ duo({ left = 1024, top = 0 }) },
						`{of}: its left, 1024, is outside of the page, which is 1024 pixels if pageWidth doesn't say another`,
					},
					{
						{ duo({ left = 0, top = 300, pageWidth = 256, pageHeight = 256 }) },
						`{of}: its top, 300, is outside of the page`,
					},
					{
						{ duo({ left = -32, top = 0, pageWidth = 256 }) },
						`{of}: its left, -32, is outside of the page`,
					},
					{
						{ { name = "mine", sounds = { shoot = "rbxassetid://2" } } },
						`{mine} has no "sounds": the game's are in the module RodustrySounds, which tools/sounds makes`,
					},
					{ { { name = "mine", instances = 5 } }, `{mine}: "instances" is a table, not 5` },
					{ { { name = "mine", instances = { rock = still } } }, `{mine}: its instances is a list` },
					{ { { name = "mine", instances = { "rock" } } }, `{mine}: instance 1 is an Instance, not "rock"` },
					{
						{ { name = "mine", instances = { still } } },
						`{mine}: its rock isn't Archivable, so no player can be given a copy`,
					},
				} :: { { any } }
			do
				refuses(it, { rounds = hosted.options, packs = case[1] }, `Rodustry: {case[2]}`)
			end
			for _, image in
				{
					"",
					"12",
					"rbxassetid://",
					"rbxassetid://duo",
					"rbxassetid://a1",
					"rbxassetid://1 ",
					"https://example.com/1.png",
					"https://notroblox.com/a",
				}
			do
				refuses(
					it,
					{ rounds = hosted.options, packs = { duo({ image = image }) } },
					`Rodustry: {of}: its image is an asset of Roblox's, such as "rbxassetid://123", not "{image}"`
				)
			end
		end)
	end,

	["what can be in them is taken, and a server that refused some starts with others"] = function()
		hosted.setup(function(it)
			refuses(
				it,
				{ rounds = hosted.options, packs = { duo({ width = 0 }) } },
				`Rodustry: the pack "mine", the sprite "duo": its width is a whole number of pixels from 1, not 0`
			)
			local rock = roblox.Instance.new("Part")
			rock.Name = "rock"
			local packs = {
				{
					name = "mine",
					planets = { "serpulo" },
					sprites = {
						duo = DUO,
						["duo@gold"] = DUO,
						-- One of the environment's page and one of the interface's.
						["sand-floor1"] = DUO,
						button = DUO,
						["dp-tin"] = DUO,
						["clouds.png"] = DUO,
						["cursor/hand"] = DUO,
						["icon-font/ok"] = DUO,
						wave = { image = "rbxthumb://type=Asset&id=1&w=150&h=150", width = 1, height = 1 },
						hail = {
							image = "http://www.roblox.com/asset/?id=1",
							width = 32,
							height = 32,
							left = -31,
							top = 1023,
						},
						lancer = {
							image = "rbxasset://textures/a.png",
							width = 32,
							height = 32,
							left = 2000,
							top = 255,
							pageWidth = 2048,
							pageHeight = 256,
						},
					},
					instances = { rock },
				},
				{ name = "empty" },
			}
			it.start({ rounds = hosted.options, packs = packs })
			assert.equal(it.warnings, {})
			local listed = it.place.functions.RodustryPacks.OnServerInvoke({ UserId = 1 })
			assert.equal({ listed[1].name, listed[2].name }, { "mine", "empty" })
		end)
	end,

	["a folder's scripts that can't be packs are refused by their names"] = function()
		hosted.setup(function(it)
			local function from(children: any): () -> any
				return function()
					return it.Server.packsIn(children)
				end
			end
			local script = module("mine", {})
			script.ClassName = "Script"
			function script.IsA(_self: any, class: string): boolean
				return class == "LuaSourceContainer"
			end
			local broken = module("mine", nil)
			broken.path = "tests/roblox/nothing"
			for _, case in
				{
					{ "RodustryPacks", `packsIn takes a folder of ModuleScripts, not "RodustryPacks"` },
					{ folder({ script }), `the pack "mine" is a Script, and only a ModuleScript can return one` },
					{ folder({ module("mine", true) }), `the pack "mine": its ModuleScript returns a table, not true` },
					{ folder({ module("mine", { sprite = {} }) }), `the pack "mine" has no "sprite"` },
					{
						folder({ module("mine", { instances = {} }) }),
						`the pack "mine" has no "instances": they are the children of its ModuleScript`,
					},
				} :: { { any } }
			do
				local ok, why = pcall(from(case[1]))
				assert.equal({ ok, why } :: { any }, { false, `Rodustry: {case[2]}` } :: { any })
			end
			assert.errors(from(folder({ broken })), `Rodustry: the pack "mine" can't be read: `)
			local sounds = from(folder({ module("mine", { sounds = {} }) }))()
			refuses(
				it,
				{ rounds = hosted.options, packs = sounds },
				`Rodustry: the pack "mine" has no "sounds": the game's are in the module RodustrySounds, which tools/sounds makes`
			)
			-- Its name may be in there too. What is no script is a note of the place's.
			local note = module("notes", nil)
			function note.IsA(): boolean
				return false
			end
			local read = from(folder({ note, module("b", { name = "b", sprites = { duo = DUO } }), module("a", {}) }))()
			assert.equal(
				{ #read, read[1].name, read[2].name, read[2].sprites.duo } :: { any },
				{ 2, "a", "b", DUO } :: { any }
			)
			it.start({ rounds = hosted.options, packs = read })
		end)
	end,

	["by messages the packs of the folder are refused too"] = function()
		hosted.setup(function(it)
			local place = messaging.begin(it)
			local packs = roblox.Instance.new("Folder")
			packs.Name = "RodustryPacks"
			packs.Parent = it.place.server.services.ServerStorage
			-- Lune's Instances can't be required, which is a script that fails.
			local pack = roblox.Instance.new("ModuleScript")
			pack.Name = "mine"
			pack.Parent = packs
			local ok, why = place.try("start", { playlist = {} })
			assert.equal(ok, false)
			assert.truthy(string.find(why, `^Rodustry: the pack "mine" can't be read: `), why)
			-- What is wrong with the content of a round comes back too, and not only to the server's log.
			pack:Destroy()
			place.ask("start", { playlist = {} })
			ok, why = place.ask("nextRound", with(tin("item", '{"hardnes": 2}')))
			assert.equal(
				{ ok, why } :: { any },
				{
					false,
					`Rodustry: the content pack "mine", item/tin: [tin.json]: Unknown field 'hardnes' for class 'Item'`,
				} :: { any }
			)
		end)
	end,

	["a content pack that upstream only warns of is refused by its name, and what of it"] = function()
		hosted.setup(function(it)
			local mine = 'Rodustry: the content pack "mine", '
			local lost = "nothing in the packs has this name, so it is never shown"
			local asset = `its image is an asset of Roblox's, such as "rbxassetid://123", not`
			for _, case in
				{
					{ tin("item", '{"hardnes": 2}'), `item/tin: [tin.json]: Unknown field 'hardnes' for class 'Item'` },
					{
						'{"name": "mine", "patches": [{"block.duo.health": 9}, {"block.duo.helth": 3}]}',
						"patch 2: Unknown field 'helth' for class 'ItemTurret'",
					},
					{
						tin("block", '{"type": "ItemTurret", "shootSound": "bang"}'),
						"block/tin: Sound not found: bang",
					},
					{
						'{"name": "mine", "patches": [{"block.duo.shootSound": ["shoot", "bang"]}]}',
						"patch 1: Sound not found: bang",
					},
					{ sprites(sprite("tni")), `the sprite tni: {lost}` },
					{ sprites(`{sprite("tin", "1")}`), `the sprite tin: {asset} "1"` },
					{
						sprites(`{sprite("tin-b", "")}, {sprite("tin-a", "x")}`),
						`the sprite tin-a: {asset} "x"\nthe content pack "mine", the sprite tin-b: {asset} ""`,
					},
				} :: { { any } }
			do
				local made = with(case[1])
				refuses(it, {
					rounds = function(): any
						return made
					end,
				}, mine .. case[2])
				assert.truthy(Host.current() == nil, "its world is closed")
			end
			-- Not all of a pack that is wrong from end to end, nor all that the game says of one part.
			local patches = {}
			for i = 1, 12 do
				patches[i] = `\{"block.duo.f{i}": 1}`
			end
			local _, why = pcall(it.start, {
				rounds = function(): any
					return with(`\{"name": "mine", "patches": [{table.concat(patches, ",")}]}`)
				end,
			})
			local lines = string.split(why :: any, "\n")
			assert.equal({ #lines, lines[11] } :: { any }, { 11, "and 2 more" } :: { any })
			_, why = pcall(it.start, {
				rounds = function(): any
					return with('{"name": "mine", "patches": [{"block.dou.health": 3}]}')
				end,
			})
			lines = string.split(why :: any, "\n")
			assert.equal(lines[1], `{mine}patch 1: No key found: 'dou'`)
			assert.truthy(#lines[2] < 400 and string.sub(lines[2], -3) == "...", lines[2])
		end)
	end,

	["a round whose pack is wrong isn't played, and the place hears why"] = function()
		hosted.setup(function(it)
			local wrong = with(tin("item", '{"hardnes": 2}'))
			it.start({
				rounds = function(round: number): any
					return if round == 2 then wrong else hosted.options()
				end,
			})
			local ana = it.enter("ana")
			it.beat(1)
			local why = `the content pack "mine", item/tin: [tin.json]: Unknown field 'hardnes' for class 'Item'`
			local ok, said = it.server:nextRound()
			assert.equal(ok, false)
			assert.truthy(string.find(said, why, 1, true), said)
			assert.equal(#it.warnings, 1)
			assert.truthy(string.find(it.warnings[1], why, 1, true), it.warnings[1])
			for _ = 1, 3 do
				it.beat(1)
				ana.link:send({ type = "connectConfirm" })
			end
			it.beat(1)
			assert.equal({ it.server:status().number, #it.server:players() }, { 2, 1 })
			-- And when it is well again, that.
			assert.equal(it.server:nextRound(), true)
		end)
	end,

	["a next round that can't be says why, if rounds gave it or failed"] = function()
		hosted.setup(function(it)
			it.start({
				rounds = function(round: number): any
					if round == 2 then
						return { map = { width = 0, height = 5 } }
					elseif round == 3 then
						error("no map today")
					end
					return hosted.options()
				end,
			})
			local ok, why = it.server:nextRound()
			assert.equal(ok, false)
			assert.truthy(string.find(why, "width", 1, true), why)
			ok, why = it.server:nextRound()
			assert.equal(ok, false)
			assert.truthy(string.find(why, "^rounds failed: .*no map today$"), why)
			assert.equal(it.server:nextRound(), true)
			assert.equal(it.server:status().number, 4)
		end)
	end,

	["the sprites and sounds that a content pack can have are taken"] = function()
		hosted.setup(function(it)
			local names = {}
			-- Its own, a part, a variant and an icon of it, and one that it names itself.
			for i, name in { "tin", "tin-arm", "tin2", "block-tin-ui", "claw", "claw-heat1" } do
				names[i] = sprite(name)
			end
			local other = '{"name": "other", "patches": [{"block.duo.shootSound": "shootDuo"}, {"block.wave.shootSound": ["none", "shoot"]}],'
				.. ` "sprites": \{{sprite("tin-top")}, {sprite("ore-full")}}}`
			local away =
				'{"name": "away", "planets": ["erekir"], "content": [{"type": "item", "name": "ore", "data": {}}]}'
			local made = with(sprites(table.concat(names, ", ")))
			-- One for what another pack brings, though it isn't in this world.
			made.packs[2], made.packs[3], made.planets = other, away, { "serpulo" }
			it.start({
				rounds = function(): any
					return made
				end,
			})
			assert.equal(it.warnings, {})
			assert.equal(#it.server.game.world:packs(), 2)
		end)
	end,
})
