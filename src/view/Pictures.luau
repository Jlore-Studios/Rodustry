--!strict
-- Rodustry: original file (GPL-3.0).
-- What units drew, kept from one frame to the next. A unit's body, its cell, its outline and its weapons are the same sprites in
-- each frame, at another place. So as long as nothing changed that they are made of, the unit isn't asked to draw: the draw list
-- (DrawList.own) gets what it drew last, at the place and the turn that it has now.
--
-- A Picture is what one unit drew on one layer, as a draw list of its own that is only read (DrawList.seal). The draw list has it as one
-- command, PICTURE. On a layer all of a unit's sprites come right after each other, as upstream's sorting has it, so nothing is
-- lost by taking them together. Upstream's own code draws every picture (UnitType.draw): what is here only says when it has to.
--
-- What a unit's sprites are made of, by what becomes of them when it changes:
--
--   its place, its turn, a mech's sway       the picture is put there
--   health below all of it, which pulses     its cells take the new color
--   a hit's or a repair's flash              all that has it takes the new mix color
--   its walk, its legs, its tracks           what is under its body is drawn again, by the type's drawMech, drawLegs or drawTank
--   its engines, which pulse                 drawn each time, between what is under them and what is over them on their layer
--   its shadow, if it flies or has legs      drawn each time: it is one sprite, whose color goes by the floor
--   its light, in a world that has light     asked for each time (UnitType.drawLight): it is no sprite, but one of LightRenderer's circles
--   a mech's step, an insect's in a crowd    what is under its body, with its soft shadow, is a cell of its type's sheet (Strides), if there is one
--   any of these, in a crowd                 its body is a cell of a sheet of its type and team (Bodies), if there is one
--   where its weapons point and how far they are drawn back, heat, elevation, drowning, team, type, sprites    all is drawn again
--
-- A unit that has more to show than that draws itself as ever, and nothing of it is kept: a player's, one with a shield, items, a payload,
-- one that builds or mines, one that is pointed at, that has a trail, that has parts that move, and
-- any whose type or weapons draw by code of their own (kindOf, odd).
--
-- tests/view/Pictures.spec.luau draws every unit of the content both ways. Whatever a unit's drawing comes to read has to be in one of
-- those lists, or that spec fails.
local Ability = require("../core/entities/abilities/Ability") :: any
local Core = require("../core/arc/Core") :: any
local Draw = require("../core/arc/graphics/g2d/Draw") :: any
local DrawList = require("./DrawList") :: any
local Layer = require("../core/graphics/Layer") :: any
local Mathf = require("../core/arc/math/Mathf")
local Num = require("../core/java/Num")
local StatusEffect = require("../core/type/StatusEffect") :: any
local UnitType = require("../core/type/UnitType") :: any
local Vars = require("../core/Vars") :: any
local Vec2 = require("../core/arc/math/geom/Vec2") :: any
local Weapon = require("../core/type/Weapon") :: any

local f32 = Num.f32
local readf32, writef32, readu8 = buffer.readf32, buffer.writef32, buffer.readu8

local Pictures = {}
Pictures.__index = Pictures

-- A picture as a list: DrawList's fields that are read. And besides:
export type Picture = {
	data: buffer,
	records: number,
	count: number,
	order: { number },
	sources: { any },
	images: { any },
	-- What it sorts by, and its layer.
	key: number,
	z: number,
	-- Another number each time that something in it changes, so that a renderer knows what it has: tone if that is no more than the
	-- colors of sprites.
	version: number,
	tone: number,
	-- Whether its sprites are better off as sprites of their own than as a group. Nil is false.
	loose: boolean?,
	-- Where the unit was as it was drawn, and how it was turned, in degrees. Its sprites turn with it around that place.
	x: number,
	y: number,
	turn: number,
	-- The box that all of it is within as it was drawn: where its middle is from there, and how far it goes to each side of that.
	middleX: number,
	middleY: number,
	halfX: number,
	halfY: number,
}

-- One of a body's, or false where its engines go.
type Slice = any

-- What is known of a type.
type Kind = {
	-- Whether what its units draw can be kept.
	plain: boolean,
	-- The textures of the cells, its own and its weapons'.
	cells: { [any]: boolean },
}

-- What is kept of a unit, in its field `pictured`: what its sprites were made of when they were drawn last, and the pictures of
-- them. What changes in every frame isn't worth a picture: there is one once it was drawn the same twice.
type Kept = {
	by: any,
	epoch: number,
	kind: any,
	team: any,
	elevation: number,
	drown: number,
	drownFloor: any,
	-- Three numbers for each weapon: its turn, its recoil and its heat.
	mounts: { number },
	-- In their order, with false where the engines go.
	body: { Slice }?,
	-- The mix color that applyColor gave, whether the unit flashed then, and whether it was hurt.
	mix: number,
	flashed: boolean,
	hurt: boolean,

	-- The same of what is under the body.
	under: { Picture }?,
	underEpoch: number,
	walk: number,
	base: number,
	hit: number,
	heal: number,
	floor: any,
	legs: { number },
	-- Which of its body is its soft shadow and nothing else, or 0: the sheet of its type's legs has that already.
	shade: number,
	-- How far a mech's body is from its place.
	swayX: number,
	swayY: number,
}

export type Pictures = typeof(setmetatable(
	{} :: {
		atlas: any,
		scale: number,
		kinds: { [any]: Kind },
		-- Another number for other sprites.
		epoch: number,
		-- The unit that draws itself now to be kept, for take, and how many requests the list had before.
		unit: any,
		requests: number,
		-- What has mechs' and insects' legs as one sprite (Strides.new), if a host gave it.
		strides: any,
		-- What has the bodies of a crowd as one sprite each (Bodies.new), if a host gave it.
		bodies: any,
	},
	Pictures
))

-- DrawList's: a record's bytes, where a sprite has its mix color and its color.
local STRIDE, MIX, COLOR = 92, 8, 12
local F_001, F_002 = f32(0.01), f32(0.02)

-- What draws a unit. A type that has one of its own isn't plain.
local DRAWS = {
	"draw",
	"applyColor",
	"applyOutlineColor",
	"drawEngines",
	"drawLegs",
	"drawLight",
	"drawMech",
	"drawOutline",
	"drawShadow",
	"drawTank",
	"drawUnitBody",
	"drawUnitCell",
	"drawUnitItems",
	"drawUnitSoftShadow",
	"drawWeaponOutlines",
	"drawWeapons",
}

-- The records of any picture, in order, from 0, and nothing, for what none of them has.
local numbers: { number } = {}
local NONE = table.freeze({})

local sway = Vec2.new()

function Pictures.new(): Pictures
	return setmetatable(
		{ atlas = nil, scale = 0, kinds = {}, epoch = 0, unit = nil, requests = 0, strides = nil, bodies = nil } :: any,
		Pictures
	)
end

local bits = buffer.create(4)
-- A layer as a draw list keeps it.
local function layered(z: number): number
	writef32(bits, 0, z)
	return readf32(bits, 0)
end

-- The layer of what is under a body on that layer, and of its shadow.
local function underOf(z: number): number
	return layered(f32(z - F_002))
end

local function shadowOf(z: number): number
	return layered(Num.min(Layer.darkness, f32(z - 1)))
end

local function kindOf(self: Pictures, kind: any): Kind
	local known: Kind = { plain = false, cells = {} }
	self.kinds[kind] = known
	for _, name in DRAWS do
		if kind[name] ~= UnitType[name] then
			return known
		end
	end
	if kind.parts.size > 0 or kind.trailLength > 0 or kind.segments > 0 or kind.engineLayer > 0 then
		return known
	end
	for i = 0, kind.engines.size - 1 do
		local engine = kind.engines:get(i)
		if engine.draw ~= UnitType.UnitEngine.draw then
			return known
		end
	end
	for _, ability in kind.abilities do
		if ability.draw ~= Ability.draw then
			return known
		end
	end
	known.cells[kind.cellRegion.texture] = true
	local z = f32(kind.groundLayer + Mathf.clamp(f32(kind.hitSize / 4000), 0, F_001))
	for _, weapon in kind.weapons do
		if weapon.draw ~= Weapon.draw or weapon.drawOutline ~= Weapon.drawOutline or weapon.parts.size > 0 then
			return known
		end
		for _, body in { z, kind.flyingLayer } do
			local layer = layered(f32(body + weapon.layerOffset))
			-- What is drawn again by itself has a layer to itself.
			if layer == underOf(body) or layer == shadowOf(body) then
				return known
			end
		end
		if weapon.cellRegion ~= nil and weapon.cellRegion:found() then
			known.cells[weapon.cellRegion.texture] = true
		end
	end
	-- A cell is known by its texture (recolor), so nothing else may have that.
	local others = { kind.region, kind.outlineRegion, kind.softShadowRegion }
	for _, weapon in kind.weapons do
		table.insert(others, weapon.region)
		table.insert(others, weapon.outlineRegion)
		table.insert(others, weapon.heatRegion)
	end
	for _, region in others do
		if known.cells[region.texture] then
			return known
		end
	end
	known.plain = true
	return known
end

-- The components that a unit may have which draw nothing by themselves, or what this file knows.
local KNOWN = {}
for _, name in
	{
		"BuilderComp",
		"BuildingTetherComp",
		"DrawComp",
		"ElevationMoveComp",
		"EntityComp",
		"HealthComp",
		"HitboxComp",
		"ItemsComp",
		"LegsComp",
		"MechComp",
		"MinerComp",
		"PayloadComp",
		"PhysicsComp",
		"PosComp",
		"RotComp",
		"ShieldComp",
		"StatusComp",
		"SyncComp",
		"TankComp",
		"TeamComp",
		"UnitComp",
		"VelComp",
		"WeaponsComp",
	}
do
	KNOWN[name] = true
end
-- By an entity class's components, whether all of them are known.
local classes: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function plainClass(components: { [string]: boolean }): boolean
	local known = true
	for name in components do
		known = known and KNOWN[name] == true
	end
	classes[components] = known
	return known
end

-- Whether a unit has more to draw than what is kept.
local function odd(unit: any): boolean
	local components = unit.components
	local plain = classes[components]
	if plain == nil then
		plain = plainClass(components)
	end
	local renderer = Vars.renderer
	local overlays = if renderer ~= nil then renderer.overlays else nil
	if
		not plain
		or unit.dead
		or unit.shieldAlpha > 0
		or unit.itemTime > 0.01
		or unit.lastActive ~= nil
		or unit.mineTile ~= nil
		or (unit.payloads ~= nil and unit.payloads.size > 0)
		-- With a look of its own (Appearances), or another reason to draw otherwise.
		or rawget(unit, "draw") ~= nil
		or not unit:isAdded()
		or unit:isPlayer()
		or unit:isLocal()
		or unit:activelyBuilding()
		or (overlays ~= nil and overlays.unitFade > 0.001 and overlays.lastSelect == unit)
	then
		return true
	end
	if unit.statuses.size > 0 then
		for _, entry in unit.statuses do
			if entry.effect.draw ~= StatusEffect.draw then
				return true
			end
		end
	end
	return false
end

-- Whether a unit's weapons look as they did.
local function sameMounts(kept: Kept, unit: any): boolean
	local were, n = kept.mounts, 0
	for _, mount in unit.mounts do
		local turn, recoil, heat = were[n + 1], were[n + 2], were[n + 3]
		if turn ~= mount.rotation or recoil ~= mount.recoil or heat ~= mount.heat then
			-- Not all of them show it.
			local weapon = mount.weapon
			if
				turn == nil
				or (turn ~= mount.rotation and weapon.rotate)
				or (recoil ~= mount.recoil and weapon.recoil ~= 0)
				or (heat ~= mount.heat and weapon.heatRegion:found())
			then
				return false
			end
		end
		n += 3
	end
	return were[n + 1] == nil
end

local function noteBody(self: Pictures, kept: Kept, unit: any)
	kept.epoch, kept.kind, kept.team, kept.elevation = self.epoch, unit.type, unit.team, unit.elevation
	kept.drown, kept.drownFloor = unit.drownTime, unit.lastDrownFloor
	local were, n = kept.mounts, 0
	for _, mount in unit.mounts do
		were[n + 1], were[n + 2], were[n + 3] = mount.rotation, mount.recoil, mount.heat
		n += 3
	end
	were[n + 1] = nil
end

local function sameBody(self: Pictures, kept: Kept, unit: any): boolean
	return kept.epoch == self.epoch
		and kept.kind == unit.type
		and kept.team == unit.team
		and kept.elevation == unit.elevation
		and kept.drown == unit.drownTime
		and kept.drownFloor == unit.lastDrownFloor
		and sameMounts(kept, unit)
end

-- What legs are drawn by: where the unit is, since its feet stay as it goes, where each one's foot and joint are, and how far its
-- step is.
local function noteLegs(kept: Kept, unit: any)
	local were, n = kept.legs, 2
	were[1], were[2] = unit.x, unit.y
	for _, leg in unit.legs do
		local foot, joint = leg.base, leg.joint
		were[n + 1], were[n + 2], were[n + 3], were[n + 4] = foot.x, foot.y, joint.x, joint.y
		were[n + 5] = if leg.moving then leg.stage else -1
		n += 5
	end
	were[n + 1] = nil
end

local function sameLegs(kept: Kept, unit: any): boolean
	local were, n = kept.legs, 2
	if were[1] ~= unit.x or were[2] ~= unit.y then
		return false
	end
	for _, leg in unit.legs do
		local foot, joint = leg.base, leg.joint
		if
			were[n + 1] ~= foot.x
			or were[n + 2] ~= foot.y
			or were[n + 3] ~= joint.x
			or were[n + 4] ~= joint.y
			or were[n + 5] ~= (if leg.moving then leg.stage else -1)
		then
			return false
		end
		n += 5
	end
	return were[n + 1] == nil
end

-- The floor that colors a mech's legs, or nil.
local function wet(unit: any): any
	if not unit.components.MechComp or unit:isFlying() then
		return nil
	end
	local floor = unit:floorOn()
	return if floor.isLiquid then floor else nil
end

local function noteUnder(kept: Kept, unit: any)
	kept.underEpoch = kept.epoch
	kept.walk, kept.base = unit.walkTime or unit.treadTime or 0, unit.baseRotation or 0
	kept.hit, kept.heal = math.max(unit.hitTime, 0), math.max(unit.healTime, 0)
	kept.floor = wet(unit)
	if unit.legs ~= nil then
		noteLegs(kept, unit)
	end
	if unit.components.MechComp then
		unit.type:sway(unit, sway)
		kept.swayX, kept.swayY = sway.x, sway.y
	end
end

local function sameUnder(kept: Kept, unit: any): boolean
	return kept.underEpoch == kept.epoch
		and kept.walk == (unit.walkTime or unit.treadTime or 0)
		and kept.base == (unit.baseRotation or 0)
		and kept.hit == math.max(unit.hitTime, 0)
		and kept.heal == math.max(unit.healTime, 0)
		and kept.floor == wet(unit)
		and (unit.legs == nil or sameLegs(kept, unit))
end

-- How what is under a body turns with it. Feet and a mech's legs have a turn of their own, which is noted.
local function underTurn(unit: any): number
	return if unit.components.TankComp then unit.rotation else 0
end

-- Draws what is under a unit's body, as UnitType.draw does.
local function drawUnder(kind: any, unit: any, z: number)
	Draw.z(f32(z - F_002))
	local components = unit.components
	if components.MechComp then
		kind:drawMech(unit)
	end
	if components.TankComp then
		kind:drawTank(unit)
	end
	if components.LegsComp then
		kind:drawLegs(unit)
	end
end

local function newPicture(key: number, z: number, x: number, y: number, turn: number): Picture
	return setmetatable({
		data = buffer.create(STRIDE * 4),
		records = 0,
		count = 0,
		order = numbers,
		sources = {},
		images = NONE,
		shaders = NONE,
		blendings = {},
		oneBlending = false,
		owners = NONE,
		owned = 0,
		looks = NONE,
		looked = false,
		key = key,
		z = z,
		version = 1,
		tone = 1,
		x = x,
		y = y,
		turn = turn,
		middleX = 0,
		middleY = 0,
		halfX = 0,
		halfY = 0,
	}, DrawList) :: any
end

-- Finds the box around a picture. False if it has none, since a sprite is nowhere.
local function measure(picture: any): boolean
	local left, bottom, right, top = math.huge, math.huge, -math.huge, -math.huge
	for i = 0, picture.count - 1 do
		for n = 0, 3 do
			local x, y = picture:corner(i, n)
			if (x + y) * 0 ~= 0 then
				return false
			end
			left, right = math.min(left, x), math.max(right, x)
			bottom, top = math.min(bottom, y), math.max(top, y)
		end
	end
	picture.middleX, picture.middleY = (left + right) / 2 - picture.x, (bottom + top) / 2 - picture.y
	picture.halfX, picture.halfY = (right - left) / 2, (top - bottom) / 2
	return true
end

-- Takes the list's requests from `from` to `to` into pictures, one for each layer. They were drawn at x, y and at that turn. Nil if
-- something among them can't be in one.
local function gather(list: any, from: number, to: number, x: number, y: number, turn: number): { Picture }?
	local requests, requestZ, data = list.requests, list.requestZ, list.data
	local into: { Picture } = {}
	for i = from, to do
		local r, key = requests[i], requestZ[i]
		if type(r) ~= "number" then
			return nil
		end
		local at = r * STRIDE
		local z = readf32(data, at + 4)
		if
			readu8(data, at) > DrawList.QUAD
			or list.images[r + 1]
			or list.sources[r + 1] == nil
			or (list.looked and list.looks[r + 1] ~= nil)
			-- These are drawn into buffers (Renderer.draw).
			or (z > Layer.buildBeam - 1 and z < Layer.shields + 2)
		then
			return nil
		end
		local picture: Picture? = nil
		for _, one in into do
			if one.key == key then
				picture = one
				break
			end
		end
		if picture == nil then
			picture = newPicture(key, z, x, y, turn)
			table.insert(into, picture :: Picture)
		end
		local its: any = picture
		local n = its.count
		local size = buffer.len(its.data)
		if (n + 1) * STRIDE > size then
			local grown = buffer.create(size * 2)
			buffer.copy(grown, 0, its.data)
			its.data = grown
		end
		buffer.copy(its.data, n * STRIDE, data, at, STRIDE)
		its.sources[n + 1], its.blendings[n + 1] = list.sources[r + 1], list.blendings[r + 1]
		its.count, its.records = n + 1, n + 1
		if numbers[n + 1] == nil then
			numbers[n + 1] = n
		end
	end
	for _, picture in into do
		if not measure(picture) then
			return nil
		end
	end
	return into
end

-- Has the pictures of the list's last requests, from `from`, in their place, if there can be any.
local function swap(list: any, from: number, x: number, y: number, turn: number): { Picture }?
	if from > list.numRequests then
		return {}
	end
	local pictures = gather(list, from, list.numRequests, x, y, turn)
	if pictures ~= nil then
		list:rewind(from - 1, list.requests[from])
		for _, picture in pictures do
			list:again(picture, x, y, turn)
		end
	end
	return pictures
end

-- Whether a unit's engines show (UnitType.drawEngines).
local function runs(kind: any, unit: any): boolean
	return kind.engines.size > 0 and (if kind.useEngineElevation then unit.elevation else 1) > f32(0.0001)
end

-- The first request of the engines' circles, two for each, from `from`, or nil if they aren't where they should be.
local function enginesAt(list: any, from: number, count: number): number?
	local circle = Core.atlas:find("circle").texture
	for i = from, list.numRequests - count + 1 do
		local all = true
		for n = i, i + count - 1 do
			local r = list.requests[n]
			all = all and type(r) == "number" and list.sources[r + 1] == circle
		end
		if all then
			return i
		end
	end
	return nil
end

-- Which of a body's pictures is the soft shadow alone, or 0.
local function shadeOf(kind: any, body: { Slice }): number
	for n, picture in body do
		if picture and picture.count == 1 and picture.sources[1] == kind.softShadowRegion.texture then
			return n
		end
	end
	return 0
end

-- Has a body's pictures where they go now, with its engines among them. Without the one of number `but`.
local function putBody(kept: Kept, list: any, unit: any, z: number, but: number)
	local x, y = unit.x, unit.y
	local atX, atY = x + kept.swayX, y + kept.swayY
	for n, picture in kept.body :: { Slice } do
		if n == but then
			continue
		elseif picture then
			list:again(picture, atX, atY, unit.rotation)
		else
			unit.x, unit.y = atX, atY
			Draw.z(z)
			unit.type:drawEngines(unit)
			unit.x, unit.y = x, y
		end
	end
end

-- After a unit that again() let draw itself.
function Pictures.take(self: Pictures, list: any)
	local unit = self.unit
	if unit == nil then
		return
	end
	self.unit = nil
	local kept: Kept, kind = unit.pictured, unit.type
	-- What is under the body comes first, and stays as it is this time.
	local requestZ = list.requestZ
	local z = layered(kind:bodyLayer(unit))
	local shadow, under = DrawList.keyOf(shadowOf(z)), DrawList.keyOf(underOf(z))
	local from = self.requests + 1
	while from <= list.numRequests and requestZ[from] == shadow do
		from += 1
	end
	while from <= list.numRequests and requestZ[from] == under do
		from += 1
	end
	local x, y, turn = unit.x + kept.swayX, unit.y + kept.swayY, unit.rotation
	local engines = if runs(kind, unit) then kind.engines.size * 2 else 0
	local first = if engines > 0 then enginesAt(list, from, engines) else list.numRequests + 1
	if first == nil then
		return
	end
	local lower = gather(list, from, first - 1, x, y, turn)
	local upper = gather(list, first + engines, list.numRequests, x, y, turn)
	if lower == nil or upper == nil then
		return
	end
	local body: { Slice } = lower :: any
	if engines > 0 then
		table.insert(body, false)
		table.move(upper, 1, #upper, #body + 1, body :: any)
	end
	kept.body = body
	local components = unit.components
	kept.shade = if components.MechComp or components.LegsComp then shadeOf(kind, body) else 0
	if from <= list.numRequests then
		list:rewind(from - 1, list.requests[from])
	end
	putBody(kept, list, unit, z, 0)
	kind:applyColor(unit)
	kept.mix, kept.flashed = layered(Core.batch.mixColorPacked), unit.hitTime > 0 or unit.healTime > 0
	kept.hurt = Mathf.clamp(unit:healthf()) < 1
	Draw.reset()
end

-- Gives all records that have a mix color another one.
local function remix(pictures: { Slice }, from: number, to: number)
	for _, picture in pictures do
		if not picture then
			continue
		end
		local data, found = picture.data, false
		for at = MIX, (picture.count - 1) * STRIDE + MIX, STRIDE do
			if readf32(data, at) == from then
				writef32(data, at, to)
				found = true
			end
		end
		if found then
			picture.version += 1
		end
	end
end

local function recolor(pictures: { Slice }, cells: { [any]: boolean }, color: number)
	writef32(bits, 0, color)
	color = readf32(bits, 0)
	for _, picture in pictures do
		if not picture then
			continue
		end
		local data = picture.data
		for n, source in picture.sources do
			local at = (n - 1) * STRIDE + COLOR
			if cells[source] and readu8(data, at - COLOR) == DrawList.SPRITE and readf32(data, at) ~= color then
				writef32(data, at, color)
				picture.tone += 1
			end
		end
	end
end

-- Draws a unit whose body is a cell of its sheet (Bodies), as UnitType.draw does.
local function drawCell(self: Pictures, list: any, unit: any, sheet: any)
	local kind = unit.type
	local z = kind:bodyLayer(unit)
	if unit:isFlying() or kind.shadowElevation > 0 then
		Draw.z(shadowOf(z))
		kind:drawShadow(unit)
	end
	local x, y = unit.x, unit.y
	if unit.components.MechComp then
		kind:sway(unit, sway)
		x, y = x + sway.x, y + sway.y
	end
	list:z(f32(z - F_002))
	if self.strides == nil or not self.strides:again(list, unit) then
		drawUnder(kind, unit, z)
		if kind.drawSoftShadow then
			Draw.z(Num.min(f32(z - F_001), Layer.bullet - 1))
			kind:drawUnitSoftShadow(x, y, unit.rotation, 1)
		end
	end
	Draw.z(z)
	self.bodies:draw(list, unit, sheet, x, y)
	if Vars.state.rules.lighting then
		local atX, atY = unit.x, unit.y
		unit.x, unit.y = x, y
		kind:drawLight(unit)
		unit.x, unit.y = atX, atY
	end
	Draw.z(z)
	Draw.reset()
end

-- DrawList.own, before a unit draws itself: whether the list has all of it already. If not, take() has to come after it.
function Pictures.again(self: Pictures, list: any, unit: any): boolean
	self.unit = nil
	if self.atlas ~= Core.atlas or self.scale ~= Draw.sclField then
		-- Other sprites: nothing that was kept is right.
		self.atlas, self.scale, self.kinds = Core.atlas, Draw.sclField, {}
		self.epoch += 1
	end
	local kind = unit.type
	local known = self.kinds[kind] or kindOf(self, kind)
	if not known.plain or odd(unit) then
		unit.pictured = nil
		return false
	elseif unit:inFogTo(Vars.player.team) then
		return true
	end
	local flashes = unit.hitTime > 0 or unit.healTime > 0
	if flashes and not kind.healFlash then
		-- What color it flashes in is what was drawn last (applyColor).
		unit.pictured = nil
		return false
	end
	if self.bodies ~= nil and not runs(kind, unit) then
		local sheet = self.bodies:of(unit, known.cells)
		if sheet ~= nil then
			-- What was kept of it isn't looked after meanwhile.
			unit.pictured = nil
			drawCell(self, list, unit, sheet)
			return true
		end
	end
	local kept: Kept = unit.pictured
	if kept == nil or kept.by ~= self or not sameBody(self, kept, unit) then
		if kept == nil or kept.by ~= self then
			kept = { by = self, mounts = {}, legs = {}, shade = 0, swayX = 0, swayY = 0 } :: any
			unit.pictured = kept
		end
		kept.body, kept.under = nil, nil
		noteBody(self, kept, unit)
		noteUnder(kept, unit)
		return false
	end
	local under = sameUnder(kept, unit)
	if not under then
		kept.under = nil
		noteUnder(kept, unit)
	end
	local body = kept.body
	if body == nil then
		self.unit, self.requests = unit, list.numRequests
		return false
	end

	local batch = Core.batch
	if flashes or kept.flashed then
		kind:applyColor(unit)
		local mix = layered(batch.mixColorPacked)
		if mix ~= kept.mix then
			remix(body, kept.mix, mix)
			kept.mix = mix
		end
		kept.flashed = flashes
		Draw.reset()
	end
	local hurt = Mathf.clamp(unit:healthf()) < 1
	if hurt or kept.hurt then
		Draw.color(kind:cellColor(unit))
		recolor(body, known.cells, batch.colorPacked)
		kept.hurt = hurt
		Draw.reset()
	end

	local z = kind:bodyLayer(unit)
	if unit:isFlying() or kind.shadowElevation > 0 then
		Draw.z(shadowOf(z))
		kind:drawShadow(unit)
	end
	local x, y = unit.x, unit.y
	local lower, but = kept.under, 0
	if kept.shade > 0 and self.strides ~= nil then
		list:z(f32(z - F_002))
		if self.strides:again(list, unit) then
			but = kept.shade
		end
	end
	if but == 0 and lower ~= nil then
		local turn = underTurn(unit)
		for _, picture in lower do
			list:again(picture, x, y, turn)
		end
	elseif but == 0 then
		local from = list.numRequests + 1
		drawUnder(kind, unit, z)
		if under then
			kept.under = swap(list, from, x, y, underTurn(unit))
		end
	end
	putBody(kept, list, unit, z, but)
	if Vars.state.rules.lighting then
		-- From where the body is, as UnitType.draw has it.
		unit.x, unit.y = x + kept.swayX, y + kept.swayY
		kind:drawLight(unit)
		unit.x, unit.y = x, y
	end
	Draw.z(z)
	Draw.reset()
	return true
end

-- For Lasers.
Pictures.gather = gather

return Pictures
