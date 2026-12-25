--!strict
-- Rodustry: original file (GPL-3.0).
-- Serpulo's campaign as a player plays it, over the public API's host: core/Control, game/Saves, Universe and the
-- research dialog's own rules, on groundZero's and frozenForest's own maps (upstream/). Only what a client shows or hears
-- is a stand-in. parity/scenarios/campaign-*.json hold the same journey to Java, but for Control and research, which
-- upstream's server doesn't have: their own specs do that (tests/core/core/Control, tests/core/ui/dialogs/ResearchDialog).
local fs = require("@lune/fs")
local assert = require("../assert")
local keep = require("../keep")
local Blocks = require("../../src/core/content/Blocks") :: any
local Camera = require("../../src/core/arc/graphics/Camera") :: any
local Control = require("../../src/core/core/Control") :: any
local Core = require("../../src/core/arc/Core") :: any
local EventType = require("../../src/core/game/EventType") :: any
local Events = require("../../src/core/arc/Events")
local Fi = require("../../src/core/arc/files/Fi")
local FileSystem = require("../../src/core/java/FileSystem")
local GameState = require("../../src/core/core/GameState") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Host = require("../../src/api/Host")
local Items = require("../../src/core/content/Items") :: any
local MapIO = require("../../src/core/io/MapIO") :: any
local Num = require("../../src/core/java/Num")
local Pixmap = require("../../src/core/arc/graphics/Pixmap") :: any
local Planets = require("../../src/core/content/Planets") :: any
local ResearchDialog = require("../../src/core/ui/dialogs/ResearchDialog") :: any
local Rules = require("../../src/core/game/Rules") :: any
local SectorPresets = require("../../src/core/content/SectorPresets") :: any
local Seq = require("../../src/core/arc/struct/Seq") :: any
local Settings = require("../../src/core/arc/Settings") :: any
local SoundControl = require("../../src/core/audio/SoundControl") :: any
local Sounds = require("../../src/core/gen/Sounds") :: any
local Team = require("../../src/core/game/Team") :: any
local Texture = require("../../src/core/arc/graphics/Texture") :: any
local TextureAtlas = require("../../src/core/arc/graphics/g2d/TextureAtlas") :: any
local Threads = require("../../src/core/arc/util/Threads")
local Vars = require("../../src/core/Vars") :: any

-- Something that shows or plays: any field of it is another, and any call does nothing.
local function silent(fields: any?): any
	return setmetatable(fields or {}, {
		__index = function(self: any, key: any): any
			local value = silent()
			rawset(self, key, value)
			return value
		end,
		__call = function()
			return nil
		end,
	})
end

-- What answers every call with nothing.
local function mute(fields: any?): any
	return setmetatable(fields or {}, {
		__index = function()
			return function() end
		end,
	})
end

type Game = { host: Host.Host, control: any, over: { any } }

-- Starts the game on `files`, and runs fn as its player.
local function play(files: any, fn: (game: Game) -> ())
	local system, desktop, sound = FileSystem.current, Control.DesktopInput, SoundControl.new
	FileSystem.current = files
	local host = Host.launch(Settings.new())
	local over: { any } = {}
	local control: any
	local drop = Events.collect(function()
		Vars.headless = false
		Vars.ui = mute({
			-- Java shows a loading screen first.
			loadAnd = function(_: any, load: () -> ())
				load()
			end,
			planet = mute(),
			hudfrag = mute(),
			campaignComplete = mute(),
			editor = {
				isShown = function(): boolean
					return false
				end,
			},
			restart = {
				show = function(_: any, winner: any)
					table.insert(over, winner)
				end,
			},
		})
		Vars.renderer, Vars.platform, Vars.netClient = silent(), mute(), mute()
		Core.scene, Core.camera, Core.executor = silent(), Camera.new(), mute()
		Core.assets = mute({
			update = function(): boolean
				return true
			end,
			isLoaded = function(): boolean
				return false
			end,
			getAll = function(_: any, _: any, out: any): any
				return out
			end,
		})
		-- Every region is the error one. A unit that dies leaves its wreck's.
		Core.atlas = TextureAtlas.new()
		Core.atlas:addRegion("error", Texture.new("error", 96, 96), 0, 0, 96, 96)
		Core.atlas:setErrorRegion("error")
		for _, unit in Vars.content:units() do
			unit:load()
		end
		Control.DesktopInput = {
			new = function(): any
				local input: any = { controlGroups = { n = 10 } }
				for _, name in { "update", "updateSelectQuadtree", "updateState", "checkUnit", "add", "remove" } do
					input[name] = function() end
				end
				return input
			end,
		}
		SoundControl.new = mute
		control = Control.new()
		Vars.control = control
		-- as the client starts: the control's asset, then the player
		control:loadAsync()
		control:createPlayer()
		Events.fire(EventType.ClientLoadEvent.new())
		Core.settings:put("skipcoreanimation", true)
		-- Its default is a client's: the settings' dialog sets it.
		Core.settings:put("saveinterval", 60)
	end)
	local ok, err = pcall(fn, { host = host, control = control, over = over })
	drop()
	host:close()
	FileSystem.current, Control.DesktopInput, SoundControl.new = system, desktop, sound
	if not ok then
		error(err, 0)
	end
end

-- An empty disk with the two sectors' maps, which are in upstream's assets.
local function disk(): any
	local system, files = FileSystem.current, FileSystem.memory()
	FileSystem.current = files
	for _, name in { "groundZero", "frozenForest" } do
		local path = `maps/serpulo/{name}.msav`
		Fi.new(path):writeBytes(buffer.fromstring(fs.readFile("upstream/mindustry/core/assets/" .. path)), false)
	end
	FileSystem.current = system
	return files
end

local function frames(game: Game, count: number)
	for _ = 1, count do
		game.host:frame()
		game.control:update()
	end
end

local function core(): any
	return Vars.state.rules.defaultTeam:core()
end

-- The sectors, once the content is there.
local function sectors(): (any, any)
	return SectorPresets.groundZero.sector, SectorPresets.frozenForest.sector
end

-- The research dialog on Serpulo's tree without its tables: what it shows is a stand-in, what it does is its own.
local function research(content: any)
	local dialog: any = setmetatable({
		lastNode = Planets.serpulo.techTree,
		rootPlanets = Seq.new(),
		itemDisplay = mute(),
		nodes = silent(),
		checkNodes = function() end,
		treeLayout = function() end,
		checkMargin = function() end,
	}, ResearchDialog)
	dialog:rebuildItems()
	local node = content.techNode
	local view = setmetatable({ dialog = dialog, rebuild = function() end }, { __index = ResearchDialog.View })
	assert.truthy(dialog:selectable(node), `{content.name} can be researched`)
	view:spend(node)
end

-- Waves until the sector is won: the next one comes at once, and what it brings dies at once.
local function win(game: Game, waves: number)
	local rules = Vars.state.rules
	rules.winWave = waves
	while Vars.state.wave < waves do
		game.host.logic:runWave()
		frames(game, 2)
		for _, unit in Groups.unit:copy() do
			if unit.team == rules.waveTeam then
				unit:kill()
			end
		end
		frames(game, 2)
	end
	-- the spawner takes two seconds to say it is done
	frames(game, 125)
end

return keep({ Core, Vars, Sounds }, {
	["a player lands, researches, wins a sector, launches on, loses the next and wins it back"] = function()
		Sounds.uiUnlock = mute()
		play(disk(), function(game)
			local control = game.control
			local ground, forest = sectors()

			control:playSector(ground)
			assert.truthy(Vars.state:isPlaying())
			assert.equal(Vars.state.rules.sector, ground)
			assert.truthy(ground:isBeingPlayed())
			assert.truthy(ground.save ~= nil)
			assert.equal(ground.info.attempts, 1)
			frames(game, 5)
			assert.truthy(ground:hasBase())
			assert.equal(forest:hasBase(), false)

			-- research takes the core's items, and what isn't paid for stays locked
			core().items:add(Items.copper, 3000)
			assert.equal(Blocks.junction:isUnlocked(), false)
			assert.equal(Blocks.conveyor:isUnlocked(), false)
			research(Blocks.conveyor)
			assert.truthy(Blocks.conveyor:isUnlocked())
			local left = core().items:get(Items.copper)
			assert.truthy(left < 3000)

			win(game, 3)
			assert.truthy(ground.info.wasCaptured)
			assert.truthy(ground:isCaptured())
			assert.equal(Vars.state.rules.waves, false)
			assert.equal(Vars.state.gameOver, false)
			assert.equal(#game.over, 0)

			-- on to the next sector. The first one keeps its base, as it was left.
			control:playSector(ground, forest)
			assert.equal(Vars.state.rules.sector, forest)
			assert.equal(forest.info.origin, ground)
			frames(game, 5)
			assert.truthy(forest:hasBase())
			assert.truthy(ground:hasBase())
			assert.equal(ground:isBeingPlayed(), false)
			assert.equal(ground.info.items:get(Items.copper), left)
			assert.equal(ground.info.waves, false)

			-- a core that falls loses the sector
			local tile = core().tile
			local at = { tile.x, tile.y }
			Vars.world:tile(tile.x + 5, tile.y):setBlock(Blocks.duo, Vars.state.rules.defaultTeam, 0)
			core():kill()
			frames(game, 5)
			assert.truthy(Vars.state.gameOver)
			assert.equal(forest:hasBase(), false)
			assert.equal(forest.info.hasCore, false)

			-- a second landing there finds a new core where the old one was, and the old base in ruins
			control:playSector(forest)
			frames(game, 5)
			assert.equal(Vars.state.gameOver, false)
			assert.truthy(forest:hasBase())
			assert.equal(forest.info.attempts, 2)
			assert.equal({ core().tile.x, core().tile.y }, at)
			local ruin = Vars.world:build(at[1] + 5, at[2])
			assert.equal(ruin.block, Blocks.duo)
			assert.equal(ruin.team, Team.derelict)
			win(game, 2)
			assert.truthy(forest:isCaptured())

			-- and the first sector is as it was
			control:playSector(ground)
			frames(game, 5)
			assert.equal(Vars.state.rules.sector, ground)
			assert.equal(core().items:get(Items.copper), left)
			assert.equal(ground.info.attempts, 1)
			assert.truthy(ground:isCaptured())
			assert.truthy(forest:hasBase())
		end)
	end,

	["a custom game plays a map by the rules it was given, out of the campaign"] = function()
		play(disk(), function(game)
			game.control:playSector((sectors()))
			frames(game, 2)
			local map = MapIO.createMap(Fi.new("maps/serpulo/frozenForest.msav"), true)
			local rules = Rules.new()
			rules.winWave = 77
			rules.waves = true
			game.control:playMap(map, rules)
			frames(game, 2)
			assert.truthy(Vars.state:isPlaying())
			assert.truthy(rawequal(Vars.state.rules, rules))
			assert.equal(Vars.state:isCampaign(), false)
			assert.equal(Vars.world:width(), map.width)
			assert.truthy(core() ~= nil)
		end)
	end,

	["a game that starts again goes on from its saves"] = function()
		Sounds.uiUnlock = mute()
		local files = disk()
		play(files, function(game)
			local ground, forest = sectors()
			game.control:playSector(ground)
			frames(game, 5)
			core().items:add(Items.copper, 2000)
			research(Blocks.conveyor)
			win(game, 2)
			game.control:playSector(ground, forest)
			frames(game, 5)
			core().items:add(Items.lead, 321)
			Vars.world:tile(core().tile.x + 5, core().tile.y):setBlock(Blocks.duo, Vars.state.rules.defaultTeam, 1)
			frames(game, 5)
			-- as a client that closes does
			game.control:dispose()
		end)
		play(files, function(game)
			local ground, forest = sectors()
			assert.truthy(Vars.state:isMenu())
			assert.truthy(Blocks.conveyor:isUnlocked())
			assert.truthy(ground:hasBase())
			assert.truthy(ground:isCaptured())
			assert.truthy(forest:hasBase())
			assert.equal(forest:isCaptured(), false)
			assert.equal(Planets.serpulo:getLastSector(), forest)

			game.control:playSector(forest)
			frames(game, 5)
			assert.equal(forest.info.attempts, 1)
			assert.equal(forest.info.origin, ground)
			assert.equal(core().items:get(Items.lead), 321)
			local duo = Vars.world:build(core().tile.x + 5, core().tile.y)
			assert.equal(duo.block, Blocks.duo)
			assert.equal(duo.rotation, 1)
		end)
	end,

	["an autosave is what the world was then, however late a host is done with it"] = function()
		play(disk(), function(game)
			local jobs: { () -> () } = {}
			local ground = sectors()
			game.control:playSector(ground)
			frames(game, 5)
			local slot = game.control.saves:getCurrent()
			-- Of the core that is there now: a load makes another.
			local function set(amount: number)
				core().items:set(Items.copper, amount)
			end
			local function file(): string
				return buffer.tostring(slot.file:readBytes())
			end
			-- What a file has in the core.
			local function has(): number
				slot:load()
				return core().items:get(Items.copper)
			end
			local function job()
				assert.equal(#jobs > 0, true)
				local first = table.remove(jobs, 1) :: () -> ()
				first()
			end
			Threads.setBeside(function(run: () -> ())
				table.insert(jobs, run)
			end)
			local ok, err = pcall(function()
				-- The autosave itself, and its picture.
				local picture = Pixmap.new(3, 2)
				picture:fill(0xff0000ff)
				Vars.renderer.minimap = {
					getPixmap = function(): any
						return picture
					end,
				}
				set(111)
				local before = file()
				game.control.saves.time = 60 * 60 + 1
				frames(game, 1)
				assert.equal({ slot.raw ~= nil, file() == before }, { true, true })
				local wave = slot:getWave()
				picture:fill(0x00ff00ff)
				set(555)
				while #jobs > 0 do
					job()
				end
				assert.equal({ slot.raw, slot:getWave() }, { nil, wave } :: { any })
				local kept =
					Pixmap.new(Vars.mapPreviewDirectory:child(`save_slot_{slot.file:nameWithoutExtension()}.png`))
				assert.equal(kept:get(1, 1), Num.int32(0xff0000ff))
				assert.equal(file() ~= before, true)
				assert.equal(has(), 111)

				-- Whoever loads it before it is done has it too.
				set(222)
				slot:saveBeside()
				set(555)
				assert.equal(has(), 222)
				before = file()
				while #jobs > 0 do
					job()
				end
				assert.equal(file() == before, true)

				-- So does who takes a copy.
				set(333)
				slot:saveBeside()
				local copy = Fi.new("/tmp/copy.msav")
				slot:exportFile(copy)
				assert.equal(has(), 333)
				assert.equal(buffer.tostring(copy:readBytes()) == file(), true)
				table.clear(jobs)

				-- One that is saved again meanwhile isn't set back.
				set(444)
				slot:saveBeside()
				slot:saveBeside()
				set(445)
				slot:save()
				before = file()
				while #jobs > 0 do
					job()
				end
				assert.equal(file() == before, true)
				assert.equal(has(), 445)

				-- Nor by the save as the game closes.
				Vars.state:set(GameState.State.playing)
				slot:saveBeside()
				set(446)
				game.control:dispose()
				before = file()
				while #jobs > 0 do
					job()
				end
				assert.equal(file() == before, true)
				assert.equal(has(), 446)

				-- In the menu nothing is saved as it closes, but what was is there.
				set(447)
				slot:saveBeside()
				set(448)
				assert.truthy(Vars.state:isMenu())
				before = file()
				game.control:dispose()
				assert.equal({ slot.raw, file() ~= before }, { nil, true } :: { any })
				assert.equal(has(), 447)

				-- One that is gone stays gone.
				slot:saveBeside()
				slot:delete()
				while #jobs > 0 do
					job()
				end
				assert.equal(slot.file:exists(), false)
			end)
			Threads.setBeside(nil)
			assert.equal({ ok, err }, { true } :: { any })
		end)
	end,
})
