--!strict
-- Rodustry: original file (GPL-3.0).
-- What the units lane draws (src/core/type/Weapon.luau, type/weapons, Weather.luau and type/weather,
-- entities/abilities, and UnitType's colors and mining beam), against what upstream's Java told its batch for the same
-- unit, mount, ability, weather and clock: data/upstream/vectors/units-draws.json (tools/extract/VectorsUnitsDraw.java).
-- Colors, layers, regions and blendings match exactly, places within tests/drawn.luau's tolerance.
local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local keep = require("../../keep")
local unitdraws = require("../../unitdraws")
local ArmorPlateAbility = require("../../../src/core/entities/abilities/ArmorPlateAbility")
local BuildWeapon = require("../../../src/core/type/weapons/BuildWeapon")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core = require("../../../src/core/arc/Core")
local Draw = require("../../../src/core/arc/graphics/g2d/Draw")
local EnergyFieldAbility = require("../../../src/core/entities/abilities/EnergyFieldAbility")
local ForceFieldAbility = require("../../../src/core/entities/abilities/ForceFieldAbility")
local Lines = require("../../../src/core/arc/graphics/g2d/Lines")
local MineWeapon = require("../../../src/core/type/weapons/MineWeapon")
local MoveLightningAbility = require("../../../src/core/entities/abilities/MoveLightningAbility")
local Num = require("../../../src/core/java/Num")
local ParticleWeather = require("../../../src/core/type/weather/ParticleWeather")
local PosComp = require("../../../src/core/entities/comp/PosComp")
local RainWeather = require("../../../src/core/type/weather/RainWeather")
local RepairBeamWeapon = require("../../../src/core/type/weapons/RepairBeamWeapon")
local ShieldArcAbility = require("../../../src/core/entities/abilities/ShieldArcAbility")
local SuppressionFieldAbility = require("../../../src/core/entities/abilities/SuppressionFieldAbility")
local Team = require("../../../src/core/game/Team")
local Texture = require("../../../src/core/arc/graphics/Texture")
local Tile = require("../../../src/core/world/Tile")
local Tmp = require("../../../src/core/arc/util/Tmp")
local UnitSpawnAbility = require("../../../src/core/entities/abilities/UnitSpawnAbility")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local Weather = require("../../../src/core/type/Weather")
local WeatherState = require("../../../src/core/entities/WeatherState")
local Weapon = require("../../../src/core/type/Weapon")
local WeaponMount = require("../../../src/core/entities/units/WeaponMount")
local World = require("../../../src/core/core/World")

local fromBits = Num.intBitsToFloat
local value, put, start, check = unitdraws.value, unitdraws.put, unitdraws.start, unitdraws.check

local data: any = nil

local ABILITIES: { [string]: any } = {
	ArmorPlate = ArmorPlateAbility,
	UnitSpawn = UnitSpawnAbility,
	EnergyField = EnergyFieldAbility,
	ForceField = ForceFieldAbility,
	MoveLightning = MoveLightningAbility,
	ShieldArc = ShieldArcAbility,
	SuppressionField = SuppressionFieldAbility,
}

local UNIT_SPECIAL =
	{ type = true, team = true, lastDrownFloor = true, vel = true, mineTile = true, shieldColor = true }

local Unit: any = { getX = PosComp.getX, getY = PosComp.getY }
Unit.__index = Unit
function Unit.mining(self: any): boolean
	return self.mines
end
function Unit.activelyBuilding(self: any): boolean
	return self.builds
end
function Unit.isLocal(self: any): boolean
	return self["local"]
end
function Unit.canShoot(self: any): boolean
	return self.can
end
function Unit.healthf(self: any): number
	return Num.f32(self.health / self.maxHealth)
end
function Unit.drawBuildingBeam(_self: any, px: number, py: number)
	Draw.z(77)
	Draw.rect("beam", px, py)
end

local function unit(note: any): any
	local u = setmetatable({}, Unit)
	put(u, note, UNIT_SPECIAL)
	u.type = Vars.content:unit(note.type)
	assert.truthy(u.type ~= nil, note.type)
	u.team = Team.get(note.team)
	if note.lastDrownFloor ~= nil then
		u.lastDrownFloor = Vars.content:getByName(ContentType.block, note.lastDrownFloor)
	end
	u.vel = Vec2.new(fromBits(note.vel[1]), fromBits(note.vel[2]))
	u.mineTile = Tile.new(note.mineTile[1], note.mineTile[2])
	return u
end

local function withView(body: () -> ())
	return function()
		if data == nil then
			data = json.decode(fs.readFile("data/upstream/vectors/units-draws.json"))
		end
		unitdraws.view(data.regions, body)
	end
end

local function near(got: number, want: number, what: string)
	assert.truthy(math.abs(got - want) <= 1e-5 * math.max(1, math.abs(want)), `{what}: {got}, not {want}`)
end

-- before is told the ability before it is drawn, after the list that holds it.
local function drawAbility(case: any, name: string, before: ((any) -> ())?, after: ((any) -> ())?)
	local ability = ABILITIES[case.kind].new()
	put(ability, case.ability)
	if ability.hash ~= nil then
		-- Java's identity hash, which its probe fixes.
		function ability.hashCode(self: any): number
			return self.hash
		end
	end
	local u = unit(case.unit)
	local region, shieldColor = u.type.region, u.type.shieldColor
	u.type.region = Core.atlas:find(u.type.name)
	u.type.shieldColor = value(case.unit.shieldColor)
	if before ~= nil then
		before(ability)
	end
	start(case)
	local ok, why = pcall(ability.draw, ability, u)
	u.type.region, u.type.shieldColor = region, shieldColor
	assert.truthy(ok, tostring(why))
	if after ~= nil then
		after(unitdraws.list)
	end
	check(case.draws, name)
end

local function mountOf(weapon: any, case: any): any
	local make = if weapon.newMount ~= nil then weapon.newMount else WeaponMount.new
	local mount = make(weapon)
	put(mount, case.mount, { recoils = true, lastEnd = true, target = true })
	if case.mount.recoils ~= nil then
		mount.recoils = {}
		for k, recoil in case.mount.recoils do
			mount.recoils[k] = fromBits(recoil)
		end
	end
	return mount
end

local function drawWeapon(weapon: any, u: any, mount: any, case: any, name: string)
	start(case)
	Draw.xscl = fromBits(case.xscl)
	weapon:draw(u, mount)
	check(case.draws, name)
	weapon:drawOutline(u, mount)
	check(case.outline, name .. ", outline")
end

-- The world of the weathers, whose floors are Java's.
local function floors()
	local world = World.new()
	Vars.world = world
	world:resize(60, 60)
	world.tiles:fill()
	local names = {}
	for k, name in data.floors.names do
		names[k] = Vars.content:getByName(ContentType.block, name)
	end
	for at = 0, 3599 do
		local k = tonumber(string.sub(data.floors.map, at + 1, at + 1)) :: number
		world:tile(at % 60, at // 60).floorField = names[k + 1]
	end
end

local function drawWeather(weather: any, case: any, name: string)
	put(weather, case.weather, { rain = true, probe = true })
	weather:load()
	if weather.drawNoise == true then
		weather.noise = Texture.new("noise", 256, 256)
	end
	local state = WeatherState.create()
	state.weather = weather
	state.intensity = fromBits(case.state.intensity.f)
	state.opacity = fromBits(case.state.opacity.f)
	state.windVector = Vec2.new(fromBits(case.state.wind[1]), fromBits(case.state.wind[2]))
	start(case)
	local v = case.view
	unitdraws.renderer.minScale = function()
		return fromBits(v[1])
	end
	Core.graphics = {
		getWidth = function()
			return v[2]
		end,
		getHeight = function()
			return v[3]
		end,
	}
	Core.camera.position:set(fromBits(v[4]), fromBits(v[5]))
	Core.camera:resize(fromBits(v[6]), fromBits(v[7]))
	unitdraws.renderer.weatherAlpha = fromBits(case.alpha)
	unitdraws.renderer.drawWeather = case.drawWeather
	Core.settings = {
		getBool = function(_self: any, setting: string): boolean
			assert.equal(setting, "showweather")
			return case.show
		end,
	}
	state:draw()
	Core.settings = nil
	check(case.draws, name)
end

-- A part that draws where it is told to, and leaves colors behind (the Java's DirtyPart).
local DirtyPart: any = {}
DirtyPart.__index = DirtyPart
function DirtyPart.load(_self: any, _name: string) end
function DirtyPart.draw(self: any, p: any)
	Draw.rect("beam", p.x, p.y, if self.turretShading then 3 else 5, 7, Num.f32(p.recoil * 100))
	Draw.rect("light", p.x, p.y)
	if self.colors then
		Draw.color(0.2, 0.4, 0.6, 0.8)
		Draw.mixcol(Color.red, 0.5)
	end
end

local KINDS: { [string]: any } = { Mine = MineWeapon, Build = BuildWeapon, Parts = Weapon }

-- Runs body with a color for each floor that has one in the file: a floor's is its image's, which nothing loads here.
local function withMapColors(body: () -> ())
	local was = {}
	for name, v in data.edges.mapColors do
		local block = Vars.content:getByName(ContentType.block, name)
		was[block] = block.mapColor
		block.mapColor = value(v)
	end
	local ok, why = pcall(body)
	for block, color in was do
		block.mapColor = color
	end
	if not ok then
		error(why, 0)
	end
end

return keep({ Core, Vars }, {
	["abilities draw as Java's do"] = withView(function()
		assert.equal(#data.abilities, 84)
		for i, case in data.abilities do
			drawAbility(case, `{case.kind} {i}`)
		end
	end),

	["every unit type's weapons draw as Java's do"] = withView(function()
		assert.equal(#data.weapons, 298)
		local repairs, builds = 0, 0
		for i, case in data.weapons do
			local u = unit(case.unit)
			u.type.mineLaserRegion = Core.atlas:find("minelaser")
			u.type.mineLaserEndRegion = Core.atlas:find("minelaser-end")
			local weapon = u.type.weapons:get(case.index):copy()
			weapon:load()
			put(weapon, case.weapon)

			local mount = mountOf(weapon, case)
			if case.mount.lastEnd ~= nil then
				repairs += 1
				assert.truthy(RepairBeamWeapon.instanceOf(weapon))
				mount.lastEnd:set(fromBits(case.mount.lastEnd[1]), fromBits(case.mount.lastEnd[2]))
			end
			local target = case.mount.target
			if target ~= nil then
				mount.target = setmetatable({
					x = fromBits(target[1]),
					y = fromBits(target[2]),
					hitSize = fromBits(target[3]),
					rotation = fromBits(target[4]),
					id = target[5],
					components = { RotComp = true },
				}, Unit)
			end
			if u.builds then
				builds += 1
			end

			drawWeapon(weapon, u, mount, case, `{i}, {case.unit.type}'s weapon {case.index}`)
		end
		assert.truthy(repairs > 0 and builds > 0)
	end),

	["a unit type's colors and mining beam are Java's"] = withView(function()
		assert.equal(#data.types, 48)
		for i, case in data.types do
			local u = unit(case.unit)
			local type_ = u.type
			local was = table.clone(type_)
			put(type_, case.type)
			type_.mineLaserRegion = Core.atlas:find("minelaser")
			type_.mineLaserEndRegion = Core.atlas:find("minelaser-end")
			start(case)
			unitdraws.renderer.unitLaserOpacity = fromBits(case.opacity)
			type_:applyColor(u)
			check(case.draws[1], `{i}, applyColor`)
			Draw.color(0.5, 0.6, 0.7, 0.8)
			type_:applyOutlineColor(u)
			check(case.draws[2], `{i}, applyOutlineColor`)
			Draw.color(type_:cellColor(u))
			check(case.draws[3], `{i}, cellColor`)
			type_:drawMining(u)
			check(case.draws[4], `{i}, drawMining`)
			type_.healFlash, type_.drawMineBeam, type_.mineBeamOffset =
				was.healFlash, was.drawMineBeam, was.mineBeamOffset
		end
	end),

	["applyColor asks the overlays about the unit, and a beam without a renderer is opaque"] = withView(function()
		local case = data.types[1]
		local u = unit(case.unit)
		local asked = nil
		unitdraws.renderer.overlays = {
			checkApplySelection = function(_self: any, x: any)
				asked = x
			end,
		}
		u.type:applyColor(u)
		assert.equal(asked, u)
		Vars.renderer = nil
		u.mines = true
		u.type.mineLaserRegion = Core.atlas:find("minelaser")
		u.type.mineLaserEndRegion = Core.atlas:find("minelaser-end")
		unitdraws.fresh()
		u.type:drawMiningBeam(u, 0, 0)
		assert.truthy(unitdraws.list.count > 0)
		-- The packed color's alpha is its top byte, whose lowest bit a float can't hold.
		assert.equal(bit32.rshift(unitdraws.list:color(0), 24), 254)
	end),

	["applyColor mixes anew when the flash or its color changes, and leaves it in Tmp.c1"] = withView(function()
		local u = unit(data.types[1].unit)
		local heal = Color.new(0.25, 0.5, 0.75, 0.5)
		local type_ = setmetatable({ healFlash = true, healColor = heal }, { __index = u.type }) :: any
		u.drownTime = 0
		-- One thing changes at a time, since applyColor keeps the last mix.
		local steps: { () -> () } = { function() end }
		for _, part in { "r", "g", "b", "a" } do
			table.insert(steps, function()
				(heal :: any)[part] = 0.125
			end)
		end
		table.insert(steps, function()
			u.healTime = 0.25
		end)
		table.insert(steps, function()
			u.hitTime = 0.125
		end)
		table.insert(steps, function()
			u.hitTime, u.healTime = 0.5, 0.625
		end)
		u.hitTime, u.healTime = 0, 0.5
		for i, change in steps do
			change()
			type_:applyColor(u)
			local mixed = Draw.getMixColorPacked()
			local by = math.clamp(u.healTime - u.hitTime, 0, 1)
			local want = Color.new(Color.white):lerp(heal, by)
			assert.equal(Tmp.c1, want, `step {i}`)
			want.a = math.max(u.hitTime, u.healTime)
			assert.equal(mixed, want:toFloatBits(), `step {i}, packed`)
		end
	end),

	["weather draws as Java's does"] = withView(function()
		assert.equal(#data.weather, 45)
		floors()
		for i, case in data.weather do
			local weather: any = Vars.content:getByName(ContentType.weather, case.name)
			if weather == nil then
				weather = if case.weather.rain ~= nil
					then setmetatable({}, RainWeather)
					else setmetatable({}, ParticleWeather)
				local class: any = getmetatable(weather)
				class.construct(weather, case.name)
			end
			drawWeather(weather, case, `{i}, {case.name}`)
		end
	end),

	["what no content's case shows draws as Java's does"] = withView(function()
		local edges = data.edges
		assert.equal(#edges.abilities, 20)
		for i, case in edges.abilities do
			drawAbility(case, `edge, {case.kind} {i}`)
		end

		assert.equal(#edges.weapons, 48)
		for i, case in edges.weapons do
			local u = unit(case.unit)
			u.type.mineLaserRegion = Core.atlas:find("minelaser")
			u.type.mineLaserEndRegion = Core.atlas:find("minelaser-end")
			local weapon = KINDS[case.kind].new("rodustry-tool")
			put(weapon, case.weapon)
			for _, part in case.parts do
				weapon.parts:add(
					setmetatable(
						{ recoilIndex = part[1], under = part[2], colors = part[3], turretShading = true },
						DirtyPart
					)
				)
			end
			weapon:load()
			drawWeapon(weapon, u, mountOf(weapon, case), case, `edge, {case.kind} weapon {i}`)
		end

		withMapColors(function()
			assert.equal(#edges.types, 16)
			for i, case in edges.types do
				local u = unit(case.unit)
				start(case)
				Draw.color(0.5, 0.6, 0.7, 0.8)
				u.type:applyColor(u)
				check(case.draws[1], `edge {i}, applyColor`)
				Draw.color(0.5, 0.6, 0.7, 0.8)
				u.type:applyOutlineColor(u)
				check(case.draws[2], `edge {i}, applyOutlineColor`)
			end

			floors()
			assert.equal(#edges.weather, 16)
			local function dirty(region: string)
				Draw.rect(region, 1, 2)
				Draw.color(0.2, 0.4, 0.6, 0.8)
				Lines.stroke(3)
			end
			local probe = Weather.new("rodustry-probe")
			function probe.drawOver(_self: any, _state: any)
				dirty("beam")
			end
			function probe.drawUnder(_self: any, _state: any)
				dirty("light")
			end
			for i, case in edges.weather do
				local weather: any = probe
				if case.weather.rain then
					weather = RainWeather.new(case.name)
				end
				drawWeather(weather, case, `edge {i}, {case.name}`)
			end
		end)
	end),

	["a weather's noise layers are NoiseEffect's"] = withView(function()
		local noise = Texture.new("noise", 256, 256)
		Core.camera:resize(100, 50)
		Weather.drawNoiseLayers(noise, Color.white, 100, 0.5, 1, 1, 1, 0, 3, 1.5, 0.5, 1, 1)
		assert.equal(unitdraws.list.count, 3)
		assert.equal(unitdraws.list:source(0), noise)
		assert.equal(bit32.rshift(unitdraws.list:color(0), 24), 126)
		assert.equal(bit32.rshift(unitdraws.list:color(1), 24), 62)
	end),

	["a particle weather asks a client's assets for its noise, and takes it on the first draw"] = withView(function()
		local weather: any = ParticleWeather.new("rodustry-noise")
		weather.drawNoise = true
		weather.drawParticles = false
		weather.noisePath = "fog"
		local noise = Texture.new("fog", 64, 64)
		local calls = {}
		Core.assets = {
			load = function(_self: any, path: string, kind: any)
				table.insert(calls, "load " .. path)
				assert.equal(kind, Texture)
			end,
			get = function(_self: any, path: string, kind: any): any
				table.insert(calls, "get " .. path)
				assert.equal(kind, Texture)
				return noise
			end,
		}
		weather:load()
		local state = { intensity = 1, opacity = 1, windVector = Vec2.new(1, 0) }
		weather:drawOver(state)
		weather:drawOver(state)
		assert.equal(table.concat(calls, ", "), "load sprites/fog.png, get sprites/fog.png")
		assert.equal(noise.uWrap, Texture.TextureWrap["repeat"])
		assert.equal(noise.vWrap, Texture.TextureWrap["repeat"])
		assert.equal(noise.minFilter, Texture.TextureFilter.linear)
		assert.equal(noise.magFilter, Texture.TextureFilter.linear)
		-- Without noise to draw, nothing is asked for.
		weather.drawNoise = false
		weather:load()
		assert.equal(#calls, 2)
	end),

	["an armor plate's shine and a unit being made are drawn as Java draws them, by the same shaders"] = function()
		local shaders = json.decode(fs.readFile("data/upstream/vectors/units-shaders.json"))
		unitdraws.view(shaders.regions, function()
			local scl = Draw.sclField
			Draw.sclField = 0.25
			local seen = { ArmorPlate = 0, UnitSpawn = 0 }
			local ok, why = pcall(function()
				for i, case in shaders.cases do
					local made = Vars.content:unit(case.made)
					local fullIcon, useUnitCap = made.fullIcon, made.useUnitCap
					made.fullIcon, made.useUnitCap = Core.atlas:find(made.name .. "-full"), case.capped
					local shades = {}
					local list: any = nil
					drawAbility(case, `{case.kind} {i}`, function(ability)
						if case.kind == "UnitSpawn" then
							ability.unit = made
						end
					end, function(drawing)
						list = drawing
					end)
					-- After the probe, which no shader draws.
					for at = 0, list.count - 1 do
						local shader = list:shader(at)
						if shader ~= nil then
							table.insert(shades, { at = at, shader = shader })
						end
					end
					made.fullIcon, made.useUnitCap = fullIcon, useUnitCap
					assert.equal(#shades, #case.shades, `{case.kind} {i}, shaders`)
					for k, want in case.shades do
						local at, shader = shades[k].at, shades[k].shader
						assert.equal({ at, shader.name, shader.region.name }, { want[1], want[2], want[3] })
						near(shader.progress, fromBits(want[4]), "progress")
						near(shader.time, fromBits(want[5]), "time")
						if want[6] ~= nil then
							local color = value(want[6])
							for _, channel in { "r", "g", "b", "a" } do
								near(shader.color[channel], color[channel], channel)
							end
						end
						seen[case.kind] += 1
					end
				end
			end)
			Draw.sclField = scl
			assert.truthy(ok, tostring(why))
			assert.truthy(seen.ArmorPlate > 10 and seen.UnitSpawn > 10)
		end)
	end,
})
