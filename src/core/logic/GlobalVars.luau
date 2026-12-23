--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/GlobalVars.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the logic ids are generated; a value is a number where Java's is a Number.

-- Stores global logic variables for logic processors.
--
-- The translation: get(name) and get(name, privileged) are one method, as are put's overloads, whose privileged and
-- hidden default to false and true, and remove's, which tells a name from an LVar. A value is a number where Java's
-- is a Number. The logic ids are LogicIds, generated from upstream's logicids.dat. rand is seeded from world state by
-- whatever makes a run depend on it, as Mathf.rand is.
--
-- The @sfx constants come from Core.assets' sounds, and are missing without assets, as in a headless game.
local Character = require("../java/Character")
local Color = require("../arc/graphics/Color")
local Colors = require("../arc/graphics/Colors")
local ContentType = require("../ctype/ContentType")
local Core = require("../arc/Core")
local LAccess = require("./LAccess")
local LStatement = require("./LStatement")
local LVar = require("./LVar")
local Log = require("../arc/util/Log")
local LogicIds = require("./LogicIds")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local ObjectMap = require("../arc/struct/ObjectMap")
local ObjectSet = require("../arc/struct/ObjectSet")
local Rand = require("../arc/math/Rand")
local Seq = require("../arc/struct/Seq")
local Sound = require("../arc/audio/Sound")
local Sounds = require("../gen/Sounds")
local Strings = require("../arc/util/Strings")
local Team = require("../game/Team")
local Vars = require("../Vars")
local World = require("../core/World")

local f32 = Num.f32

local GlobalVars = {}
GlobalVars.__index = GlobalVars

-- An entry that describes a variable for documentation purposes. This is *only* used inside UI for global variables.
export type VarEntry = { name: string, description: string, icon: string, privileged: boolean }

type Fields = {
	vars: ObjectMap.ObjectMap,
	varEntries: Seq.Seq,
	privilegedNames: ObjectSet.ObjectSet,
	-- By content type's ordinal + 1, then by logic id + 1: content, or false for a name that isn't content here.
	logicIdToContent: { [number]: { any } },
	-- By content type's ordinal + 1, then by content id + 1.
	contentIdToLogicId: { [number]: { number } },
}

export type GlobalVars = typeof(setmetatable({} :: Fields, GlobalVars))

GlobalVars.ctrlProcessor = 1
GlobalVars.ctrlPlayer = 2
GlobalVars.ctrlCommand = 3
GlobalVars.lookableContent =
	{ ContentType.block, ContentType.unit, ContentType.item, ContentType.liquid, ContentType.team }
GlobalVars.writableLookableContent = { ContentType.block, ContentType.unit, ContentType.item, ContentType.liquid }
-- Global random state.
GlobalVars.rand = Rand.new()

--non-constants that depend on state
local varTime, varTick, varSecond, varMinute, varWave, varWaveTime, varMapW, varMapH, varWait, varServer, varClient
local varClientLocale, varClientUnit, varClientName, varClientTeam, varClientMobile
local varClientMusicPlaying, varClientCurrentMusic

function GlobalVars.new(): GlobalVars
	return setmetatable(
		{
			vars = ObjectMap.new(),
			varEntries = Seq.new(),
			privilegedNames = ObjectSet.new(),
			logicIdToContent = {},
			contentIdToLogicId = {},
		} :: Fields,
		GlobalVars
	)
end

function GlobalVars.init(self: GlobalVars)
	local content = Vars.content
	self:putEntryOnly("sectionProcessor")

	self:putEntryOnly("@this")
	self:putEntryOnly("@thisx")
	self:putEntryOnly("@thisy")
	self:putEntryOnly("@links")
	self:putEntryOnly("@ipt")

	self:putEntryOnly("sectionGeneral")

	self:put("the end", nil, false, true)
	--add default constants
	self:putEntry("false", 0)
	self:putEntry("true", 1)
	self:put("null", nil, false, true)

	--math
	self:putEntry("@pi", Mathf.PI)
	self:put("π", Mathf.PI, false, true) --for the "cool" kids
	self:putEntry("@e", Mathf.E)
	self:putEntry("@degToRad", Mathf.degRad)
	self:putEntry("@radToDeg", Mathf.radDeg)

	self:putEntryOnly("sectionMap")

	--time
	varTime = self:putEntry("@time", 0)
	varTick = self:putEntry("@tick", 0)
	varSecond = self:putEntry("@second", 0)
	varMinute = self:putEntry("@minute", 0)
	varWave = self:putEntry("@waveNumber", 0)
	varWaveTime = self:putEntry("@waveTime", 0)

	varMapW = self:putEntry("@mapw", 0)
	varMapH = self:putEntry("@maph", 0)
	varWait = self:put("@wait", nil, true, true)

	self:putEntryOnly("sectionNetwork")

	varServer = self:putEntry("@server", 0, true)
	varClient = self:putEntry("@client", 0, true)

	--privileged desynced client variables
	varClientLocale = self:putEntry("@clientLocale", nil, true)
	varClientUnit = self:putEntry("@clientUnit", nil, true)
	varClientName = self:putEntry("@clientName", nil, true)
	varClientTeam = self:putEntry("@clientTeam", 0, true)
	varClientMobile = self:putEntry("@clientMobile", 0, true)
	varClientMusicPlaying = self:putEntry("@clientMusicPlaying", 0, true)
	varClientCurrentMusic = self:putEntry("@clientCurrentMusic", nil, true)

	--special enums
	self:put("@ctrlProcessor", GlobalVars.ctrlProcessor)
	self:put("@ctrlPlayer", GlobalVars.ctrlPlayer)
	self:put("@ctrlCommand", GlobalVars.ctrlCommand)

	--sounds
	if Core.assets ~= nil then
		for _, sound in Core.assets:getAll(Sound, Seq.new()) do
			if sound ~= Sounds.none and sound.file ~= nil then
				self:put("@sfx-" .. sound.file:nameWithoutExtension(), Sounds.getSoundId(sound))
			end
		end
	end

	--store base content

	for _, team in Team.baseTeams do
		self:put("@" .. team.name, team)
	end

	for _, item in content:items() do
		self:put("@" .. item.name, item)
	end

	for _, liquid in content:liquids() do
		self:put("@" .. liquid.name, liquid)
	end

	local LegacyBlock = (require :: any)("../world/blocks/legacy/LegacyBlock")
	for _, block in content:blocks() do
		--only register blocks that have no item equivalent (this skips sand)
		if content:item(block.name) == nil and not Obj.instanceOf(block, LegacyBlock) then
			self:put("@" .. block.name, block)
		end
	end

	for _, type in content:units() do
		if not type.internal then
			self:put("@" .. type.name, type)
		end
	end

	for _, weather in content:weathers() do
		self:put("@" .. weather.name, weather)
	end

	for _, effect in content:statusEffects() do
		self:put("@status-" .. effect.name, effect)
	end

	for _, entry in Colors.getColors() do
		local name: string, color: Color.Color = entry.key, entry.value
		--ignore uppercase variants, they are duplicates
		if not Character.isUpperCase(string.byte(name)) then
			self:put("@color" .. Strings.capitalize(name), color:toDoubleBits())
		end
	end

	--store sensor constants
	for _, sensor in LAccess.all do
		self:put("@" .. sensor.name, sensor)
	end

	LStatement.nameToAlign:each(function(name, align)
		self:put("@" .. name, align)
	end)

	self:putEntryOnly("sectionLookup")

	for _, ctype in GlobalVars.writableLookableContent do
		local names = (LogicIds :: { [string]: { string } })[ctype.name]
		local toContent: { any } = table.create(#names, false)
		local toLogicId = table.create(content:getBy(ctype).size, 0)
		self.logicIdToContent[ctype.ordinal + 1] = toContent
		self.contentIdToLogicId[ctype.ordinal + 1] = toLogicId

		--store count constants
		self:putEntry("@" .. ctype.name .. "Count", #names)

		for i, name in names do
			local fetched = content:getByName(ctype, name)

			if fetched ~= nil then
				toContent[i] = fetched
				toLogicId[fetched.id + 1] = i - 1
			end
		end
	end
end

-- Updates global time and other state variables.
function GlobalVars.update(_self: GlobalVars)
	local state = Vars.state
	local world: World.World? = Vars.world
	--set up time; note that @time is now only updated once every invocation and directly based off of @tick.
	--having time be based off of user system time was a very bad idea.
	varTime.numval = state.tick / 60 * 1000
	varTick.numval = state.tick

	--shorthands for seconds/minutes spent in save
	varSecond.numval = state.tick / 60
	varMinute.numval = state.tick / 60 / 60

	--wave state
	varWave.numval = state.wave
	varWaveTime.numval = f32(state.wavetime / 60)

	-- Upstream's world is there from the start, 0 by 0.
	varMapW.numval = if world ~= nil then world:width() else 0
	varMapH.numval = if world ~= nil then world:height() else 0

	--network
	local net = Vars.net
	varServer.numval = if net:server() or not net:active() then 1 else 0
	varClient.numval = if net:client() then 1 else 0

	--client
	local player = Vars.player
	if player ~= nil then
		varClientLocale.objval = player.locale
		varClientUnit.objval = player.unit
		varClientName.objval = player.name
		varClientTeam.numval = player.team.id
		varClientMobile.numval = if Vars.mobile then 1 else 0
		local sound = Vars.control.sound
		varClientMusicPlaying.numval = if sound:isPlaying() then 1 else 0

		local music = sound:getCurrent()
		local file = if music == nil then nil else music.file
		varClientCurrentMusic.objval = if file == nil
			then nil
			else state.data:getAudioName(file) or file:nameWithoutExtension()
	end
end

function GlobalVars.waitVar(_self: GlobalVars): LVar.LVar
	return varWait
end

function GlobalVars.getEntries(self: GlobalVars): Seq.Seq
	return self.varEntries
end

-- A piece of content based on its logic ID. This is not equivalent to content ID. In the case of teams, the return
-- value may not be Content.
function GlobalVars.lookupContent(self: GlobalVars, type: any, id: number): any
	--teams are a special case; they are not technically content, but can be looked up
	if type == ContentType.team then
		return if id >= 0 and id < 256 then Team.all[id + 1] else nil
	end

	local arr = self.logicIdToContent[type.ordinal + 1]
	return if arr ~= nil and id >= 0 and id < #arr then arr[id + 1] or nil else nil
end

-- The integer logic ID of content, or -1 if invalid.
function GlobalVars.lookupLogicId(self: GlobalVars, content: any): number
	local arr = self.contentIdToLogicId[content:getContentType().ordinal + 1]
	return if arr ~= nil and content.id >= 0 and content.id < #arr then arr[content.id + 1] else -1
end

-- A constant variable if there is a constant with this name, or nil. Attempting to get privileged variable from a
-- non-privileged logic executor (privileged is false) returns a null constant.
function GlobalVars.get(self: GlobalVars, name: string, privileged: boolean?): LVar.LVar?
	if privileged == false and self.privilegedNames:contains(name) then
		return self.vars:get("null")
	end
	return self.vars:get(name)
end

-- Sets a global variable by name.
function GlobalVars.set(self: GlobalVars, name: string, value: number)
	(self:get(name, true) :: LVar.LVar).numval = value
end

-- Adds a constant value by name.
function GlobalVars.put(self: GlobalVars, name: string, value: any, privileged: boolean?, hidden: boolean?): LVar.LVar
	local existingVar = self.vars:get(name)
	if existingVar ~= nil then --don't overwrite existing vars (see #6910)
		Log.debug("Failed to add global logic variable '@', as it already exists.", { name })
		return existingVar
	end

	local var = LVar.new(name)
	var.constant = true
	if type(value) == "number" then
		var.isobj = false
		var.numval = value
	else
		var.isobj = true
		var.objval = value
	end

	self.vars:put(name, var)
	if privileged then
		self.privilegedNames:add(name)
	end

	if hidden == false then
		self.varEntries:add({ name = name, description = "", icon = "", privileged = privileged == true } :: VarEntry)
	end
	return var
end

-- Removes a global variable, given by name, or by its LVar (used for data patch reset), which goes only while it is
-- the one its name gives. This variable is assumed not to be privileged or have a documentation entry.
function GlobalVars.remove(self: GlobalVars, lvar: any)
	if type(lvar) == "string" then
		self.vars:remove(lvar)
	elseif self.vars:get(lvar.name) == lvar then
		self.vars:remove(lvar.name)
	end
end

function GlobalVars.putEntry(self: GlobalVars, name: string, value: any, privileged: boolean?): LVar.LVar
	return self:put(name, value, privileged, false)
end

function GlobalVars.putEntryOnly(self: GlobalVars, name: string)
	self.varEntries:add({ name = name, description = "", icon = "", privileged = false } :: VarEntry)
end

return GlobalVars
