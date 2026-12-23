--!strict
-- Rodustry: original file (GPL-3.0).
-- Where the port plays its sounds: logic's instructions, packets, global variables, mods, data packs and buildings.
-- Audio.spec.luau holds the sound control to Java's.
local assert = require("../../assert")
local AssetManager = require("../../../src/core/arc/assets/AssetManager")
local BuildingComp = require("../../../src/core/entities/comp/BuildingComp")
local bullets = require("../../bullets")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local Class = require("../../../src/core/java/Class")
local ContentParser = require("../../../src/core/mod/ContentParser")
local Core: any = require("../../../src/core/arc/Core")
local CoreBlock: any = require("../../../src/core/world/blocks/storage/CoreBlock")
local Damage: any = require("../../../src/core/entities/Damage")
local DataAudioLoader = require("../../../src/core/mod/DataAudioLoader")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local GlobalVars = require("../../../src/core/logic/GlobalVars")
local InputHandler: any = require("../../../src/core/input/InputHandler")
local keep = require("../../keep")
local LExecutor = require("../../../src/core/logic/LExecutor")
local LMarkerControl: any = require("../../../src/core/logic/LMarkerControl")
local Log = require("../../../src/core/arc/util/Log")
local LVar = require("../../../src/core/logic/LVar")
local FileTree = require("../../../src/core/core/FileTree")
local Music = require("../../../src/core/arc/audio/Music")
local Musics = require("../../../src/core/gen/Musics")
local NetClient = require("../../../src/core/core/NetClient")
local Num = require("../../../src/core/java/Num")
local Reads = require("../../../src/core/arc/util/io/Reads")
local Seq = require("../../../src/core/arc/struct/Seq")
local Sound = require("../../../src/core/arc/audio/Sound")
local sounds = require("../../sounds")
local Sounds = require("../../../src/core/gen/Sounds")
local Team = require("../../../src/core/game/Team")
local TypeIO = require("../../../src/core/io/TypeIO")
local Vars: any = require("../../../src/core/Vars")
local Writes = require("../../../src/core/arc/util/io/Writes")

local f32 = Num.f32

-- A game without content, which is slow to make.
local function bare(run: () -> ()): () -> ()
	return function()
		local headless = Vars.headless
		Vars.init()
		local ok, err = pcall(run)
		Vars.headless = headless
		Vars.init()
		if not ok then
			error(err, 0)
		end
	end
end

-- A client with an asset manager and an audio player at half volume, in a game of a kind: bare, or bullets.headless,
-- which has the base content.
local function client(game: (() -> ()) -> () -> (), run: () -> ()): () -> ()
	return game(function()
		local core, logger = table.clone(Core), Log.logger
		local ok, err = pcall(function()
			Vars.headless = false
			Core.assets = AssetManager.new(nil, false)
			Core.audio = {
				sfxVolume = 0.5,
				initialized = function()
					return true
				end,
			}
			run()
		end)
		Log.logger = logger
		for key in table.clone(Core) do
			Core[key] = nil
		end
		for key, value in core do
			Core[key] = value
		end
		if not ok then
			error(err, 0)
		end
	end)
end

local function num(value: number): any
	local out = LVar.new("n")
	out:setnum(value)
	return out
end

local function obj(value: any): any
	local out = LVar.new("o")
	out:setobj(value)
	return out
end

-- A file that knows its name and its size.
local function file(name: string, length: number): any
	return {
		nameWithoutExtension = function()
			return name
		end,
		length = function()
			return length
		end,
		path = function()
			return name
		end,
	}
end

return keep({ Core, Vars }, {
	["logic plays a sound at a place or anywhere, and music"] = client(bare, function()
		local id = 100001
		local beep = Sound.new() -- "?", as it's no field of Sounds
		Sounds.registerSound(beep, id)
		local ok, err = pcall(function()
			local exec = LExecutor.new()
			local function playSound(positional: boolean, sound: number, volume: number)
				local i: any = LExecutor.PlaySoundI.new(
					positional,
					num(sound),
					num(volume),
					num(2),
					num(0.25),
					num(3),
					num(4),
					num(1)
				)
				return sounds.heard(function()
					i:run(exec)
				end)
			end
			assert.equal(playSound(true, id, 0.5), { { "?", 24, 32, 2, 0.5 } } :: { sounds.Heard })
			assert.equal(playSound(true, id, 9), { { "?", 24, 32, 2, 2 } } :: { sounds.Heard }, "2 at most")
			assert.equal(playSound(false, id, 1), { { "?", "play", 0.5, 2 } } :: { sounds.Heard })
			assert.equal(playSound(false, id, 9), { { "?", "play", 2, 2 } } :: { sounds.Heard })
			assert.equal(playSound(false, 100002, 1)[1][1], "none", "no such sound")
		end)
		Sounds.unregisterSound(beep)
		if not ok then
			error(err, 0)
		end

		local played: { any } = {}
		Vars.control = {
			sound = {
				playMusic = function(_: any, music: any, interrupt: boolean)
					table.insert(played, { if music == nil then "null" else sounds.name(music), interrupt } :: { any })
				end,
			},
		}
		Core.assets:addAsset("music/land.ogg", Music, Musics.land)
		local exec = LExecutor.new()
		local play: any = LExecutor.PlayMusicI
		play.new(obj("land"), num(1)):run(exec)
		play.new(obj("no such music"), num(0)):run(exec)
		Vars.headless = true
		play.new(obj("land"), num(1)):run(exec)
		Vars.control = nil
		assert.equal(played, { { "land", true }, { "null", false } } :: { any })
	end),

	["a sound is its id in a packet"] = client(bare, function()
		local bytes = ByteArrayOutputStream.new()
		local write = Writes.new(DataOutputStream.new(bytes))
		local beep = Sound.new()
		Sounds.registerSound(beep, 300)
		TypeIO.writeSound(write, beep)
		TypeIO.writeSound(write, Sound.new())
		local data = bytes:toByteArray()
		assert.equal(buffer.len(data), 4)
		assert.equal(buffer.readu16(data, 2), 0xffff, "-1, a sound with no id")
		local read = Reads.new(DataInputStream.new(ByteArrayInputStream.new(data)))
		assert.truthy(rawequal(TypeIO.readSound(read), beep))
		assert.truthy(rawequal(TypeIO.readSound(read), Sounds.none))
		Sounds.unregisterSound(beep)
	end),

	["a loaded sound is a global variable, its id"] = client(bullets.headless, function()
		local one, nameless = Sound.new(), Sound.new()
		one.file = file("beep", 1)
		Sounds.registerSound(one, 100007)
		Core.assets:addAsset("sounds/beep.ogg", Sound, one)
		Core.assets:addAsset("sounds/quiet.ogg", Sound, nameless)
		local vars: any = GlobalVars.new()
		vars:init()
		Sounds.unregisterSound(one)
		assert.equal(vars:get("@sfx-beep"):num(), 100007)
		assert.equal(vars:get("@sfx-quiet"), nil)
	end),

	["a mod names a sound by its field, an asset, or several"] = client(bullets.headless, function()
		local lines: { string } = {}
		Log.logger = function(_, text: string)
			table.insert(lines, Log.removeColors(text))
		end
		local parser: any = ContentParser.new()
		local reader = parser:getJson()
		local sound, music = Class.forName("arc.audio.Sound"), Class.forName("arc.audio.Music")
		assert.equal(sounds.name(reader:fromJson(sound, '"shootDuo"')), "shootDuo")
		assert.equal(sounds.name(reader:fromJson(music, '"land"')), "land")
		local both = reader:fromJson(sound, '["shootDuo", "shootArc"]')
		assert.equal(sounds.name(both), "shootDuo|shootArc")

		local packed = Sound.new()
		Core.assets:addAsset("dp-beep.mp3", Sound, packed)
		assert.truthy(rawequal(reader:fromJson(sound, '"dp-beep"'), packed))
		-- Any other name is a file's.
		local tree = Vars.tree
		local own, song = Sound.new(), Music.new()
		Vars.tree = {
			loadSound = function(_: any, name: string)
				return if name == "nothing" then own else nil
			end,
			loadMusic = function(_: any, name: string)
				return if name == "nothing" then song else nil
			end,
		} :: any
		assert.truthy(rawequal(reader:fromJson(sound, '"nothing"'), own))
		assert.truthy(rawequal(reader:fromJson(music, '"nothing"'), song))
		Vars.tree = tree
		assert.equal(#lines, 0)
		-- Not a sound of the game's, nor a file.
		tree = Vars.tree
		Vars.tree = FileTree.new()
		assert.truthy(getmetatable(reader:fromJson(sound, '"nothing"')) == Sound)
		assert.truthy(getmetatable(reader:fromJson(music, '"nothing"')) == Music)
		Vars.tree = tree
		assert.equal(lines, {
			"Audio file not found: sounds/nothing (.mp3 or .ogg)",
			"Audio file not found: music/nothing (.mp3 or .ogg)",
		})
		table.clear(lines)
		parser.allowAssetLoading = false
		assert.equal(sounds.name(reader:fromJson(sound, '"nothing"')), "none")
		local silent = reader:fromJson(music, '"nothing"')
		assert.equal({ silent.handle, sounds.name(silent) }, { 0, "?" } :: { any }, "an empty one")
		assert.equal(#lines, 2, "a warning for each")

		Vars.headless = true
		assert.equal(sounds.name(reader:fromJson(sound, '"shootDuo"')), "none", "no reason to fetch on a server")
		assert.equal(sounds.name(reader:fromJson(music, '"land"')), "?")
	end),

	["a data pack's sounds and music are loaded, and given back"] = client(bare, function()
		Log.logger = function() end -- the duplicates
		Vars.logicVars = GlobalVars.new()
		local beep = file("cache-beep", 10)
		local function asset(name: string, of: any): any
			return {
				name = name,
				getCacheFile = function()
					return of
				end,
			}
		end
		local loader = DataAudioLoader.new()
		local list = Seq.with(asset("a beep", beep), asset("a beep", beep), asset("lost", nil))
		loader:load(list, Seq.new())
		local loaded = Core.assets:getOrNull("dp-a_beep", Sound)
		assert.truthy(loaded ~= nil and loaded:isLazy())
		assert.equal(Sounds.getSoundId(loaded), 100001)
		assert.equal(Vars.logicVars:get("@sfx-dp-a_beep"):num(), 100001)
		assert.equal(loader:getName(beep), "dp-a_beep")
		assert.truthy(Sounds.getSound(100002) ~= Sounds.none, "the lost one has an id: the duplicate took none")
		assert.truthy(rawequal(Sounds.getSound(100003), Sounds.none))
		assert.equal(Vars.logicVars:get("@sfx-dp-lost"), nil)
		loader:unload()
		assert.equal(Core.assets:getOrNull("dp-a_beep", Sound), nil)
		assert.equal(Vars.logicVars:get("@sfx-dp-a_beep"), nil)
		assert.equal(Sounds.getSoundId(loaded), -1)
		assert.truthy(rawequal(Sounds.getSound(100001), Sounds.none))
		assert.equal(loader:getName(beep), nil)

		-- Music has no id and no variable. It needs an engine to read its file, so one that is made is handed in.
		local create, song = Music.create, file("cache-song", 10)
		Music.create = function(of: any): any
			local music = Music.new()
			music.file = of
			return music
		end
		local ok, err = pcall(function()
			loader:load(Seq.new(), Seq.with(asset("a song", song), asset("a song", song), asset("lost", nil)))
			local music = Core.assets:getOrNull("dp-a_song", Music)
			assert.truthy(music ~= nil and rawequal(music.file, song))
			assert.equal(loader:getName(song), "dp-a_song")
			assert.equal(Core.assets:getOrNull("dp-lost", Music), nil)
			loader:unload()
			assert.equal(Core.assets:getOrNull("dp-a_song", Music), nil)
			Core.audio.initialized = function()
				return false
			end
			loader:load(Seq.with(asset("a beep", beep)), Seq.with(asset("a song", song)))
			assert.equal(Core.assets:getOrNull("dp-a_song", Music), nil, "no audio player: no asset")
			assert.equal(Core.assets:getOrNull("dp-a_beep", Sound), nil)
			loader:unload()
		end)
		Music.create = create
		if not ok then
			error(err, 0)
		end

		-- A server gives them ids, and nothing else.
		Vars.headless = true
		loader:load(list, Seq.new())
		assert.truthy(Sounds.getSound(100003) ~= Sounds.none)
		assert.equal(Vars.logicVars:get("@sfx-dp-a_beep"), nil)
		loader:unload()
	end),

	["a building that is destroyed sounds like what it held"] = client(bullets.headless, function()
		bullets.emptyWorld(8, 8)
		local explode = Damage.dynamicExplosion
		Damage.dynamicExplosion = function() end
		local ok, err = pcall(function()
			local block = Vars.content:block("vault")
			local function heard(items: { [string]: number }, status: number): { string }
				local entity: any = {
					x = 32,
					y = 32,
					tile = Vars.world:tile(4, 4),
					block = setmetatable({
						hasItems = true,
						createRubble = false,
						destroyPitchMin = 2,
						destroyPitchMax = 2,
						destroySoundVolume = 0.5,
						consPower = { buffered = true, capacity = 1000 },
					}, { __index = block }),
					items = {
						get = function(_: any, item: any)
							return items[item.name] or 0
						end,
					},
					power = { status = status },
					explosionItemCap = function()
						return 1000
					end,
					playDestroySound = BuildingComp.playDestroySound,
				}
				local out: { string } = {}
				for _, one in
					sounds.heard(function()
						BuildingComp.onDestroyed(entity)
					end)
				do
					assert.equal({ one[2], one[3], one[4], one[5] }, { 32, 32, 2, 0.5 } :: { any })
					table.insert(out, one[1] :: string)
				end
				return out
			end
			assert.equal(heard({}, 0), { "blockExplode3" })
			assert.equal(heard({ coal = 10 }, 2), { "blockExplode3", "blockExplodeFlammable" })
			assert.equal(heard({ coal = 10 }, 2.5), {
				"blockExplode3",
				"blockExplodeFlammable",
				"blockExplodeElectric",
			})
			assert.equal(heard({}, 31), { "blockExplode3", "blockExplodeElectricBig" })
			local blast = heard({ ["blast-compound"] = 200 }, 0)
			assert.equal(#blast, 2)
			assert.truthy(blast[2] == "blockExplodeExplosive" or blast[2] == "blockExplodeExplosiveAlt", blast[2])
		end)
		Damage.dynamicExplosion = explode
		if not ok then
			error(err, 0)
		end
	end),

	["the player's last core is heard everywhere"] = client(bullets.headless, function()
		bullets.emptyWorld(8, 8)
		local block = Vars.content:block("core-shard")
		local team = Team.sharded
		local core: any =
			setmetatable({ block = block, team = team, tile = Vars.world:tile(4, 4) }, CoreBlock.CoreBuild)
		local function heard(): any
			return sounds.heard(function()
				core:playDestroySound()
			end)[1]
		end
		Vars.player = { team = team }
		Vars.state.rules.canGameOver = true
		local everywhere = heard()
		assert.equal({ everywhere[1], everywhere[2], everywhere[3] }, { "explosionCore", "play", f32(0.8) } :: { any })
		Vars.state.rules.canGameOver = false
		assert.equal({ heard()[2], heard()[3] }, { 32, 32 })
		Vars.state.rules.canGameOver = true
		Vars.player = { team = Team.crux }
		assert.equal(heard()[2], 32, "another team's")
		Vars.player = nil
	end),

	["updateMarkerText sets the text of a marker that is there, and only that"] = bare(function()
		local calls: { any } = {}
		Vars.state.markers = {
			get = function(_: any, id: number): any
				return if id == 3
					then {
						setText = function(_: any, text: string, fetch: boolean)
							table.insert(calls, { text, fetch } :: { any })
						end,
					}
					else nil
			end,
		} :: any
		LExecutor.updateMarkerText(3, LMarkerControl.flushText, true, "hello")
		LExecutor.updateMarkerText(3, LMarkerControl.texture, true, "no")
		LExecutor.updateMarkerText(4, LMarkerControl.flushText, true, "gone")
		assert.equal(calls, { { "hello", true } } :: { any })
	end),

	["units sound as they work, move, crash and die"] = client(bullets.headless, function()
		bullets.emptyWorld(20, 20)
		Vars.state.rules.unitCap = 99
		local function unit(name: string): any
			local u = Vars.content:unit(name):create(Team.sharded)
			u:set(80, 72)
			u:add()
			return u
		end

		-- What flies falls as a wreck, and what walks dies where it stands.
		local flare = unit("flare")
		local type = flare.type
		assert.equal(
			sounds.heard(function()
				flare:killed()
			end),
			{ { sounds.name(type.wreckSound), 80, 72, 1, type.wreckSoundVolume } } :: { any }
		)
		local dagger = unit("dagger")
		dagger.type.createScorch = false
		local explode = Damage.dynamicExplosion
		Damage.dynamicExplosion = function() end
		local ok, died = pcall(sounds.heard, function()
			dagger:killed()
		end)
		dagger.type.createScorch, Damage.dynamicExplosion = true, explode
		assert.truthy(ok, tostring(died))
		assert.equal((died :: any)[1], { "unitExplode1", 80, 72, 1, dagger.type.deathSoundVolume } :: { any })

		-- A unit's own loop, and one for how fast it moves.
		local mover = unit("flare")
		-- Whatever its AI would look for.
		mover.controller.updateUnit = function() end
		mover.vel:set(f32(type.speed / 2), 0)
		local was = { type.loopSound, type.moveSound, type.moveSoundVolume, type.moveSoundPitchMax }
		type.loopSound, type.moveSound, type.moveSoundVolume = Sounds.loopHum, Sounds.loopThruster, f32(0.6)
		local looped = sounds.heard(function()
			mover:update()
		end)
		type.loopSound, type.moveSound, type.moveSoundVolume, type.moveSoundPitchMax = table.unpack(was)
		local volumes: { [string]: number } = {}
		for _, one in looped do
			if one[2] == "loop" then
				volumes[one[1] :: string] = one[5] :: number
			end
		end
		assert.equal(volumes.loopHum, type.loopSoundVolume)
		local progress = f32(mover.vel:len() / type.speed)
		assert.truthy(volumes.loopThruster ~= nil and volumes.loopThruster > 0 and volumes.loopThruster < f32(0.6))
		assert.truthy(progress > 0 and progress < 1)
	end),

	["payloads are heard as they are picked up and dropped, by their size"] = client(bullets.headless, function()
		bullets.emptyWorld(20, 20)
		Vars.state.rules.unitCap = 99
		local mega = Vars.content:unit("mega"):create(Team.sharded)
		mega:set(80, 72)
		mega:add()
		for _, case: any in
			{ { 12, "payloadDrop1" }, { 12.5, "payloadDrop2" }, { 20, "payloadDrop2" }, { 20.5, "payloadDrop3" } }
		do
			local heard = sounds.heard(function()
				mega:playPayloadDropSound({
					size = function()
						return case[1]
					end,
				})
			end)
			assert.equal(#heard, 1)
			assert.equal({ heard[1][1], heard[1][2], heard[1][3], heard[1][5] }, { case[2], 80, 72, 1 } :: { any })
			local pitch = heard[1][4] :: number
			assert.truthy(pitch >= f32(0.9) and pitch <= f32(1.1), pitch)
		end

		local dagger = Vars.content:unit("dagger"):create(Team.sharded)
		dagger:set(80, 72)
		dagger:add()
		local heard = sounds.heard(function()
			mega:pickup(dagger)
		end)
		assert.equal(#heard, 1)
		assert.equal({ heard[1][1], heard[1][2], heard[1][3] }, { "payloadPickup", 80, 72 } :: { any })
	end),

	["a block that turns is heard on a client"] = client(bullets.headless, function()
		bullets.emptyWorld(8, 8)
		local build: any = {
			x = 32,
			y = 24,
			rotation = 1,
			block = { size = 1 },
			updateProximity = function() end,
			noSleep = function() end,
			getX = function()
				return 32
			end,
			getY = function()
				return 24
			end,
		}
		local function turned(): any
			return sounds.heard(function()
				InputHandler.rotateBlock(nil, build, true)
			end)
		end
		local heard = turned()
		assert.equal(build.rotation, 2)
		assert.equal(#heard, 1)
		assert.equal({ heard[1][1], heard[1][2], heard[1][3], heard[1][5] }, { "blockRotate", 32, 24, 1 } :: { any })
		assert.truthy(math.abs(heard[1][4] - 1) <= f32(0.1) + 1e-6, heard[1][4])
		Vars.headless = true
		assert.equal(turned(), {})
	end),

	["a chat message is heard where it is shown"] = client(bare, function()
		local shown = {}
		Vars.ui = {
			chatfrag = {
				addMessage = function(_: any, message: string)
					table.insert(shown, message)
				end,
			},
		}
		assert.equal(
			sounds.heard(function()
				NetClient.sendMessage("hello")
			end),
			{ { "uiChat", "play", 1, 1 } } :: { any }
		)
		assert.equal(shown, { "hello" })
		Vars.ui = nil
		assert.equal(
			sounds.heard(function()
				NetClient.sendMessage("hello")
			end),
			{}
		)
	end),
})
