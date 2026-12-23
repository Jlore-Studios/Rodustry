--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Universe.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: no sector saves yet; fields that share a method's name are renamed.

-- Updates and handles state of the campaign universe. Has no relevance to other gamemodes.
--
-- The translation:
--   - The private fields seconds and turn are secondsField and turnField, beside the methods.
--   - updateLoadout(block, schem?) is both overloads.
--   - It loads from and saves to Core.settings, which the host makes: make a Universe after it, as Vars.init does.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - A planet generator the content dump describes, whose class isn't ported: getLastLoadout needs its default loadout.
--   - Call.setRules, which tells a server's clients of an invasion.
--   - Sector.saveInfo and the planets' angles error in their own modules until they are ported.
local Core = require("../arc/Core")
local EventType = require("./EventType")
local Events = require("../arc/Events")
local ItemSeq = require("../type/ItemSeq")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Schematic = require("./Schematic") :: any
local SectorInfo = require("./SectorInfo")
local Seq = require("../arc/struct/Seq") :: any
local StringMap = require("../arc/struct/StringMap") :: any
local Time = require("../arc/util/Time")
local Vars = require("../Vars")

local f32 = Num.f32

local Universe = {}
Universe.__index = Universe

export type Universe = any

local function notPorted(what: string): never
	error(`Universe: not yet ported ({what})`, 3)
end

local function load(self: Universe)
	self.secondsField = Core.settings:getInt("utimei")
	self.turnField = Core.settings:getInt("turn")
end

local function save(self: Universe)
	Core.settings:putInt("utimei", self.secondsField)
	Core.settings:putInt("turn", self.turnField)
end

function Universe.new(): Universe
	local self: any = setmetatable({
		secondsField = 0,
		netSeconds = 0,
		secondCounter = 0,
		turnField = 0,
		turnCounter = 0,

		lastLoadout = nil,
		lastLaunchResources = ItemSeq.new(),
	}, Universe)
	load(self)

	-- update base coverage on capture
	Events.on(EventType.SectorCaptureEvent, function()
		if not Vars.net:client() and Vars.state:isCampaign() then
			Vars.state:getSector().planet:updateBaseCoverage()
		end
	end)
	return self
end

local function updatePlanet(planet: any)
	planet.position:setZero()
	planet:addParentOffset(planet.position)
	if planet.parent ~= nil then
		planet.position:add(planet.parent.position)
	end
	for _, child in planet.children do
		updatePlanet(child)
	end
end

-- Update regardless of whether the player is in the campaign.
function Universe.updateGlobal(_self: Universe)
	for _, planet in Vars.content:planets() do
		-- update all parentless planets (solar system root), regardless of which one the player is in
		if planet.parent == nil then
			updatePlanet(planet)
		end
	end
end

function Universe.turn(self: Universe): number
	return self.turnField
end

-- Update planet rotations, global time and relevant state.
function Universe.update(self: Universe)
	-- only update time when not in multiplayer
	if not Vars.net:client() then
		self.secondCounter = f32(self.secondCounter + f32(Time.delta / 60))
		self.turnCounter = f32(self.turnCounter + Time.delta)

		-- auto-run turns
		if self.turnCounter >= Vars.turnDuration then
			self.turnCounter = 0
			self:runTurn()
		end

		if self.secondCounter >= 1 then
			self.secondsField = Num.int32(self.secondsField + Num.toInt(self.secondCounter))
			self.secondCounter = math.fmod(self.secondCounter, 1)

			-- save every few seconds
			if Num.imod(self.secondsField, 10) == 1 then
				save(self)
			end
		end
	end

	local state = Vars.state
	if
		state:hasSector()
		and state:getSector().planet.updateLighting
		and not (state:getSector().preset ~= nil and state:getSector().preset.noLighting)
	then
		local planet = state:getSector().planet
		-- update sector light
		local light = state:getSector():getLight()
		local alpha = Mathf.clamp(
			Mathf.map(light, planet.lightSrcFrom, planet.lightSrcTo, planet.lightDstFrom, planet.lightDstTo)
		)

		-- assign and map so darkness is not 100% dark
		state.rules.ambientLight.a = f32(1 - alpha)
		state.rules.lighting = not Mathf.equal(alpha, 1)
	end
end

function Universe.clearLoadoutInfo(self: Universe)
	self.lastLoadout = nil
	self.lastLaunchResources = ItemSeq.new()
	Core.settings:remove("launch-resources-seq")
	Core.settings:remove("lastloadout-core-shard")
	Core.settings:remove("lastloadout-core-nucleus")
	Core.settings:remove("lastloadout-core-foundation")
end

function Universe.getLaunchResources(self: Universe): any
	self.lastLaunchResources = Core.settings:getJson("launch-resources-seq", "mindustry.type.ItemSeq", ItemSeq.new)
	return self.lastLaunchResources
end

function Universe.updateLaunchResources(self: Universe, stacks: any)
	self.lastLaunchResources = stacks
	Core.settings:putJson("launch-resources-seq", self.lastLaunchResources)
end

-- Updates selected loadout for future deployment. Without a schematic, it's an empty one with a single core block.
function Universe.updateLoadout(self: Universe, block: any, schem: any?)
	if schem == nil then
		local stile = Schematic.Stile.new(block, 0, 0, nil, 0)
		return self:updateLoadout(block, Schematic.new(Seq.with(stile), StringMap.new(), block.size, block.size))
	end
	Core.settings:put("lastloadout-" .. block.name, if schem.file == nil then "" else schem.file:nameWithoutExtension())
	self.lastLoadout = schem
	return
end

-- On first use: the loadouts are blocks'.
local function basicShard(): any
	return (require :: any)("../content/Loadouts").basicShard
end

function Universe.getLastLoadout(self: Universe): any
	if self.lastLoadout == nil then
		local sector = Vars.state.rules.sector
		local generator = if sector == nil then nil else sector.planet.generator
		local default = if generator == nil then basicShard() else generator.defaultLoadout
		if type(default) == "table" and default["$class"] ~= nil then
			return notPorted(generator["$class"])
		end
		self.lastLoadout = default
	end
	return self.lastLoadout
end

-- @return the last selected loadout for this specific core type.
function Universe.getLoadout(_self: Universe, core: any): any?
	-- for tools - schem
	local schematics = (Vars :: any).schematics
	if schematics == nil then
		return basicShard()
	end

	-- find last used loadout file name
	local file = Core.settings:getString("lastloadout-" .. core.name, "")

	-- use default (first) schematic if not found
	local all = schematics:getLoadouts(core)
	local schem = all:find(function(s: any): boolean
		return s.file ~= nil and s.file:nameWithoutExtension() == file
	end)

	return if schem == nil then (if all:any() then all:first() else nil) else schem
end

-- Runs possible events. Resets event counter.
function Universe.runTurn(self: Universe)
	self.turnField = Num.int32(self.turnField + 1)

	local state, net = Vars.state, Vars.net
	local newSecondsPassed = Num.toInt(f32(Vars.turnDuration / 60))
	local current = state:getPlanet()

	-- update relevant sectors
	for _, planet in Vars.content:planets() do
		-- do not update other planets
		if
			current ~= nil
			and current ~= planet
			and not current.updateGroup:contains(planet)
			and not planet.updateGroup:contains(current)
		then
			continue
		end

		if planet.campaignRules.legacyLaunchPads then
			-- first pass: clear import stats
			for _, sector in planet.sectors do
				if sector:hasBase() and not sector:isBeingPlayed() then
					sector.info.lastImported:clear()
				end
			end

			-- second pass: update export & import statistics
			for _, sector in planet.sectors do
				if sector:hasBase() and not sector:isBeingPlayed() and not sector:isAttacked() then
					-- export to another sector
					if sector.info.destination ~= nil then
						local to = sector.info.destination
						if to:hasBase() and to.planet == planet then
							local items = ItemSeq.new()
							-- calculated exported items to this sector
							sector.info.export:each(function(item: any, stat: any)
								items:add(item, Num.toInt(f32(stat.mean * newSecondsPassed)))
							end)
							to:addItems(items)
							to.info.lastImported:add(items)
						end
					end
				end
			end
		end

		-- third pass: everything else
		for _, sector in planet.sectors do
			if not sector:hasBase() then
				continue
			end
			local info = sector.info
			if info.importRateCache ~= nil then
				info:refreshImportRates(planet)
			end

			-- if it is being attacked, capture time is 0; otherwise, increment the timer
			if sector:isAttacked() then
				info.minutesCaptured = 0
			else
				info.minutesCaptured = f32(info.minutesCaptured + f32(f32(Vars.turnDuration / 60) / 60))
			end

			-- attacked sectors are frozen in time; don't update those
			if not sector:isAttacked() then
				-- increment seconds passed for this sector by the time that just passed with this turn
				if not sector:isBeingPlayed() then
					-- add production, making sure that it's capped
					info.production:each(function(item: any, stat: any)
						info.items:add(
							item,
							math.min(
								Num.toInt(f32(stat.mean * newSecondsPassed)),
								info.storageCapacity - info.items:get(item)
							)
						)
					end)

					if planet.campaignRules.legacyLaunchPads then
						info.export:each(function(item: any, stat: any)
							if
								info.items:get(item) <= 0
								and info.production:getProv(item, SectorInfo.ExportStat.new).mean < 0
								and stat.mean > 0
							then
								-- cap export by import when production is negative.
								-- TODO remove
								stat.mean = Num.min(f32(info.lastImported:get(item) / newSecondsPassed), stat.mean)
							end
						end)
					end

					-- prevent negative values with unloaders
					info.items:checkNegative()

					sector:saveInfo()
				end

				-- queue random invasions
				if
					sector.planet.campaignRules.sectorInvasion
					and info.minutesCaptured > Vars.invasionGracePeriod
					and info.hasSpawns
				then
					local count = sector:near():count(function(s: any): boolean
						return s:hasEnemyBase() and not s:hasBase() and (s.preset == nil or not s.preset.requireUnlock)
					end)

					-- invasion chance depends on # of nearby bases
					if
						count > 0
						and Mathf.chance(f32(Vars.baseInvasionChance * f32(f32(0.8) + f32((count - 1) * f32(0.3)))))
					then
						local waveMax = math.max(info.winWave, if sector:isBeingPlayed() then state.wave else info.wave)
							+ Mathf.randomInt(2, 4) * 5

						-- assign invasion-related things
						if sector:isBeingPlayed() then
							state.rules.winWave = waveMax
							state.rules.waves = true
							state.rules.attackMode = false
							-- enabling waves may force changes in campaign rules
							planet.campaignRules:apply(planet, state.rules)
							-- update rules in multiplayer
							if net:server() then
								notPorted("Call.setRules")
							end
						else
							info.winWave = waveMax
							info.waves = true
							info.attack = false
							sector:saveInfo()
						end

						Events.fire(EventType.SectorInvasionEvent.new(sector))
					end
				end
			end
		end
	end

	Events.fire(EventType.TurnEvent.new())

	save(self)
end

function Universe.updateNetSeconds(self: Universe, value: number)
	self.netSeconds = value
end

function Universe.secondsMod(self: Universe, mod: number, scale: number): number
	return math.fmod(f32(f32(self:seconds()) / scale), mod)
end

function Universe.seconds(self: Universe): number
	-- use networked seconds when playing as client
	return if Vars.net:client() then self.netSeconds else self.secondsField
end

function Universe.setSeconds(self: Universe, seconds: number)
	self.secondsField = Num.toInt(seconds)
	self.secondCounter = f32(seconds - f32(self.secondsField))

	save(self)
end

function Universe.secondsf(self: Universe): number
	return f32(f32(self:seconds()) + self.secondCounter)
end

return Universe
