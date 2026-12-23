--!strict
-- Rodustry: original file (GPL-3.0).
-- What instructions read of a client's settings and of players, against upstream's own (tools/extract/VectorsSystems.java,
-- logicclient.json): localeprint and a mission's "@" text by the map's locales and the game's bundle, and the unit that
-- fetch gives for a player.
local assert = require("../../assert")
local bullets = require("../../bullets")
local Core: any = require("../../../src/core/arc/Core")
local EntityMapping = require("../../../src/core/gen/EntityMapping")
local Fi = require("../../../src/core/arc/files/Fi")
local fs = require("@lune/fs")
local GameState = require("../../../src/core/core/GameState")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Icon: any = require("../../../src/core/gen/Icon")
local json = require("../../../tools/json")
local keep = require("../../keep")
local LAssembler = require("../../../src/core/logic/LAssembler")
local LExecutor = require("../../../src/core/logic/LExecutor")
local Num = require("../../../src/core/java/Num")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local Team = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/logicclient.json"))

local function f(value: number): string
	return string.format("%08x", Num.floatToRawIntBits(value) % 0x100000000)
end

local function double(value: number): string
	local bytes = buffer.create(8)
	buffer.writef64(bytes, 0, value)
	return string.format("%08x%08x", buffer.readu32(bytes, 4), buffer.readu32(bytes, 0))
end

local function run(code: string): any
	Vars.logicVars:update()
	local exec: any = LExecutor.new()
	exec.privileged = true
	exec:load(LAssembler.assemble(code, true))
	for _ = 1, #exec.instructions do
		exec:runOnce()
	end
	return exec
end

local function filled(map: any, entries: { { string } }): any
	for _, entry in entries do
		map:put(entry[1], entry[2])
	end
	return map
end

return keep({ Core, Icon, Vars }, {
	["localeprint and missions read the map's locales and the bundle"] = bullets.headless(function()
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.bundle:setProperties(filled(ObjectMap.new(), vectors.texts.bundle))
		local locale
		Core.settings = {
			getString = function(_self: any, key: string): string
				assert.equal(key, "locale")
				return locale
			end,
		}
		for _, case in vectors.cases do
			Vars.state = GameState.new()
			local locales = Vars.state.mapLocales
			locales:put("en", filled(StringMap.new(), vectors.texts.en))
			locales:put("de", filled(StringMap.new(), vectors.texts.de))
			locale = case.locale
			Vars.mobile = case.mobile
			local exec = run(case.code)
			local at = `{case.code} in {case.locale}, mobile {case.mobile}`
			assert.equal(exec.textBuffer:toString(), case.text, at)
			assert.equal(tostring(Vars.state.rules.mission or "null"), case.mission, at)
		end
	end),

	["fetch gives a player's unit, or the building that it controls"] = bullets.headless(function()
		bullets.emptyWorld(40, 40)
		Vars.state.rules.unitCap = 99
		Vars.world:tile(10, 10):setBlock(Vars.content:block("duo"), Team.sharded, 0)
		local duo = Vars.world:build(10, 10)
		local flare = Vars.content:unit("flare"):create(Team.sharded)
		-- What duo:unit() makes upstream.
		local block = (EntityMapping.map("block") :: any)()
		block.tile = duo
		-- Players come with the entities lane: this is what fetch reads of one.
		local players = Vars.state.teams:get(Team.sharded).players
		for _, unit in { flare, false, block } :: { any } do
			players:add({ unit = if unit == false then nil else unit })
		end
		for _, want in vectors.players do
			local exec = run(`fetch player p @sharded {want[1]}\nfetch playerCount c @sharded 0`)
			local got = exec:optionalVar("p").objval
			local name = if got == nil
				then "null"
				elseif got == flare then "flare"
				elseif got == duo then "duo"
				else "other"
			assert.equal(name, want[2], `player {want[1]}`)
			assert.equal(exec:optionalVar("c").numval, want[3])
		end
		players:clear()
	end),

	["messages and cutscenes ask the client what Java's ask"] = bullets.headless(function()
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.bundle:setProperties(filled(ObjectMap.new(), vectors.texts.bundle))
		-- a host loads the icons
		Icon.info = { name = "info" }
		local calls: { string } = {}
		local case: any
		local function announced(): boolean
			return case.announced
		end
		Vars.ui = {
			hasAnnouncement = announced,
			announce = function(_self: any, text: string, duration: number)
				table.insert(calls, `announce {f(duration)} {text}`)
			end,
			showInfoToast = function(_self: any, text: string, duration: number)
				table.insert(calls, `infoToast {f(duration)} {text}`)
			end,
			hudfrag = {
				hasToast = function(): boolean
					return case.toasted
				end,
				showToast = function(_self: any, icon: any, text: string)
					table.insert(calls, `toast {if icon == Icon.info then "info" else icon} {text}`)
				end,
			},
		}
		Vars.renderer = {
			shake = function(_self: any, intensity: number, duration: number)
				table.insert(calls, `shake {f(intensity)} {f(duration)}`)
			end,
		}
		for i, c in vectors.asks do
			case = c
			Vars.state = GameState.new()
			local input = {
				logicCutscene = false,
				logicHideHud = false,
				logicCamPan = Vec2.new(1, 2),
				logicCamSpeed = Num.f32(0.1),
				logicCutsceneZoom = -1,
			}
			Vars.control = { input = input }
			Vars.headless = true
			Vars.logicVars:update()
			local exec: any = LExecutor.new()
			exec.privileged = true
			exec:load(LAssembler.assemble(case.code, true))
			Vars.headless = case.headless
			table.clear(calls)
			local yields = 0
			for _ = 1, #exec.instructions do
				exec:runOnce()
				if exec.yield then
					yields += 1
				end
				exec.yield = false
			end
			Vars.headless = true
			local at = `case {i}: {case.code}`
			assert.equal(calls, case.calls, at)
			for name, want in case.vars do
				local v = exec:optionalVar(name)
				local got = if v.isobj then "=" .. tostring(v.objval or "null") else double(v.numval)
				assert.equal(got, want, `{at}, {name}`)
			end
			assert.equal(exec.textBuffer:toString(), case.text, at)
			assert.equal(tostring(Vars.state.rules.mission or "null"), case.mission, at)
			assert.equal(yields, case.yields, at)
			assert.equal(exec.counter.numval, case.counter, at)
			assert.equal(
				`{input.logicCutscene} {input.logicHideHud} {f(input.logicCamPan.x)} {f(input.logicCamPan.y)} {f(
					input.logicCamSpeed
				)} {f(input.logicCutsceneZoom)}`,
				case.input,
				at
			)
		end
	end),

	["the variables of a client follow its player, its music and its network"] = bullets.headless(function()
		Vars.state = GameState.new()
		Vars.state.data = {
			getAudioName = function(_self: any, file: any): string?
				return if file:name() == "asset.ogg" then "a map's own" else nil
			end,
		}
		local flare = Vars.content:unit("flare"):create(Team.sharded)
		local music: any, playing = nil, false
		Vars.control = {
			sound = {
				isPlaying = function(): boolean
					return playing
				end,
				getCurrent = function(): any
					return music
				end,
			},
		}
		for i, case in vectors.updates do
			local name, locale, team, unit, mobile, file, plays, network = table.unpack(case.step)
			Vars.player = if name == "null"
				then nil
				else {
					name = name,
					locale = locale,
					team = Team.all[team + 1],
					unit = if unit == "flare" then flare else nil,
				}
			Vars.mobile = mobile
			music = if file == "null" then nil elseif file == "" then {} else { file = Fi.new("music/" .. file) }
			playing = plays
			Vars.net = {
				active = function(): boolean
					return network ~= "none"
				end,
				server = function(): boolean
					return network == "server"
				end,
				client = function(): boolean
					return network == "client"
				end,
			}
			Vars.logicVars:update()
			for key, want in case.values do
				local v = Vars.logicVars:get(key, true)
				local got: any = v.numval
				if v.isobj then
					got = if v.objval == nil then "null" elseif v.objval == flare then "flare" else v.objval
				end
				assert.equal(got, want, `step {i}: {key}`)
			end
		end
	end),
})
