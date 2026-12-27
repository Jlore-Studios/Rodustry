--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/OverlayRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: CoreEdge.displayed is a function of the player's team; a client may have fewer indicators (apart), and works out the screen's middle once for all of them.

-- What the player sees over the world: which way others are, what the cursor is on, the range of enemy cores and spawns,
-- and what an item would be dropped into. The input handler (Vars.control.input) draws its own parts from here.
local Angles = require("../arc/math/Angles")
local Binding = require("../input/Binding")
local Building = require("../entities/Building")
local Color = require("../arc/graphics/Color")
local Core: any = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Drawf = require("./Drawf")
local EntityProcess = require("../entities/EntityProcess")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Fill = require("../arc/graphics/g2d/Fill")
local Groups = require("../gen/Groups")
local Lines = require("../arc/graphics/g2d/Lines")
local LogicAI = require("../ai/types/LogicAI")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Pal = require("./Pal")
local Rect = require("../arc/math/geom/Rect")
local Sized = require("../entities/Sized")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Vars: any = require("../Vars")
local Vec2 = require("../arc/math/geom/Vec2")
local Voronoi = require("./Voronoi")

local f32 = Num.f32
local tilesize = Vars.tilesize

local indicatorLength = 14
-- The ways that drawTop has an indicator for already, by team and angle.
local pointed: { [number]: boolean } = {}
local spawnerMargin = tilesize * 11
local rect = Rect.new()

type CoreEdge = { x1: number, y1: number, x2: number, y2: number, t1: any, t2: any }

local OverlayRenderer = {}
OverlayRenderer.__index = OverlayRenderer

-- The port's: a client may have one indicator for all enemies of a team within so many degrees (drawTop). In a crowd hundreds lie on each
-- other. Without it each enemy has its own, as upstream.
OverlayRenderer.apart = nil :: number?

export type OverlayRenderer = typeof(setmetatable(
	{} :: {
		buildFade: number,
		unitFade: number,
		lastSelect: any,
		cedges: { CoreEdge },
		updatedCores: boolean,
	},
	OverlayRenderer
))

function OverlayRenderer.new(): OverlayRenderer
	local self: OverlayRenderer = setmetatable({
		buildFade = 0,
		unitFade = 0,
		lastSelect = nil :: any,
		cedges = {} :: { CoreEdge },
		updatedCores = false,
	}, OverlayRenderer)

	Events.on(EventType.WorldLoadEvent, function(_event: any)
		self.updatedCores = true
	end)

	Events.on(EventType.CoreChangeEvent, function(_event: any)
		self.updatedCores = true
	end)
	return self
end

function OverlayRenderer.updateCoreEdges(self: OverlayRenderer)
	if not self.updatedCores then
		return
	end

	self.updatedCores = false
	table.clear(self.cedges)

	local pos: { any } = {}
	local teams: { any } = {}
	for _, data in Vars.state.teams.active do
		if not data.team:rules().protectCores then
			continue
		end

		for _, b in data.cores do
			table.insert(teams, b)
			table.insert(pos, Vec2.new(b.x, b.y))
		end
	end

	if #pos == 0 then
		return
	end

	--if this is laggy, it could be shoved in another thread.
	local world = Vars.world
	local result = Voronoi.generate(pos, 0, world:unitWidth(), 0, world:unitHeight())
	for _, edge in result do
		table.insert(self.cedges, {
			x1 = edge.x1,
			y1 = edge.y1,
			x2 = edge.x2,
			y2 = edge.y2,
			t1 = teams[edge.site1 + 1].team,
			t2 = teams[edge.site2 + 1].team,
		})
	end
end

function OverlayRenderer.drawBottom(_self: OverlayRenderer)
	local input, player = Vars.control.input, Vars.player

	if Vars.renderer.showOtherBuildPlans then
		input:drawOtherBuildPlans()
	end

	if player:dead() then
		return
	end

	if player:isBuilder() then
		input:drawBuildPlans()
	end

	input:drawBottom()
end

-- Whether a place is in the middle nine tenths of the screen.
local function onScreen(x: number, y: number): boolean
	local camera = Core.camera
	return rect:setSize(f32(camera.width * f32(0.9)), f32(camera.height * f32(0.9)))
		:setCenter(camera.position.x, camera.position.y)
		:contains(x, y)
end

-- CoreEdge.displayed.
local function displayed(edge: CoreEdge, team: any): any?
	local t1, t2 = edge.t1, edge.t2
	return if t1 == t2
		then nil
		elseif t1 == team then t2
		elseif t2 == team then t1
		elseif t2.id == 0 then t1
		elseif t1.id < t2.id and t1.id ~= 0 then t1
		else t2
end

function OverlayRenderer.drawTop(self: OverlayRenderer)
	local state, world, player = Vars.state, Vars.world, Vars.player
	local camera = Core.camera

	if not player:dead() and Vars.ui.hudfrag:shown() then
		-- The port's: they go where the player goes (Batch.own).
		Core.batch:own(player)
		if Core.settings:getBool("playerindicators") then
			for _, other in Groups.player do
				if player ~= other and player.team == other.team then
					if not onScreen(other.x, other.y) then
						Tmp.v1:set(other):sub(player):setLength(indicatorLength)

						Lines.stroke(2, player.team.color)
						Lines.lineAngle(player.x + Tmp.v1.x, player.y + Tmp.v1.y, Tmp.v1:angle(), 4)
						Draw.reset()
					end
				end
			end
		end

		if Core.settings:getBool("indicators") and not state.rules.fog then
			table.clear(pointed)
			-- onScreen, whose rectangle is the same for all of them.
			local wide, high = f32(camera.width * f32(0.9)), f32(camera.height * f32(0.9))
			local left = f32(camera.position.x - f32(wide / 2))
			local bottom = f32(camera.position.y - f32(high / 2))
			local right, top = f32(left + wide), f32(bottom + high)
			local own, apart, units = player.team, OverlayRenderer.apart, Groups.unit.array
			local px, py = player:getX(), player:getY()
			for i = 1, units.size do
				local unit = units.items[i]
				local x, y = unit.x, unit.y
				if
					unit.team ~= own
					and not (left <= x and right >= x and bottom <= y and top >= y)
					and not unit:isLocal()
				then
					if apart ~= nil then
						-- Most of a crowd ends here, so the angle comes before the mark itself.
						local way = unit.team.id * 1000 + math.deg(math.atan2(y - py, x - px)) % 360 // apart
						if pointed[way] then
							continue
						end
						pointed[way] = true
					end

					Tmp.v1:set(x, y):sub(player):setLength(indicatorLength)
					Lines.stroke(1, unit.team.color)
					Lines.lineAngle(player.x + Tmp.v1.x, player.y + Tmp.v1.y, Tmp.v1:angle(), 3)
					Draw.reset()
				end
			end
		end
		Core.batch:own(nil)
	end

	local input = Vars.control.input

	local select = input:selectedUnit()
	if select == nil then
		select = input:selectedControlBuild()
	end
	if not Core.input:keyDown(Binding.control) or not state.rules.possessionAllowed then
		select = nil
	end

	self.unitFade = Mathf.lerpDelta(self.unitFade, Mathf.num(select ~= nil), f32(0.1))

	if select ~= nil then
		self.lastSelect = select
	end
	if select == nil then
		select = self.lastSelect
	end
	if select ~= nil and (not EntityProcess.is(select, "UnitComp") or select:isAI()) then
		local unitFade = self.unitFade
		Draw.mixcol(Pal.accent, 1)
		Draw.alpha(unitFade)
		local isBlock = EntityProcess.is(select, "BlockUnitComp")
		local build = if isBlock then select.tile elseif Building.instanceOf(select) then select else nil
		local region = if build ~= nil then build.block.fullIcon else Core.atlas:white()

		if isBlock then
			Draw.rect(region, select:getX(), select:getY())
		end

		for i = 0, 3 do
			local rot = f32(i * 90 + 45 + math.fmod(-Time.time, 360))
			local length = f32(f32(Sized.hitSize(select) * 1.5) + f32(unitFade * 2.5))
			Draw.rect(
				"select-arrow",
				select:getX() + Angles.trnsx(rot, length),
				select:getY() + Angles.trnsy(rot, length),
				length / f32(1.9),
				length / f32(1.9),
				rot - 135
			)
		end

		Draw.reset()
	end

	--draw config selected block
	if input.config:isShown() then
		local tile = input.config:getSelected()
		tile:drawConfigure()
	end

	if not player:dead() then
		input:drawTop()
	end
	input:drawUnitSelection()

	if player:dead() then
		return --dead players don't draw
	end

	self.buildFade =
		Mathf.lerpDelta(self.buildFade, if input:isPlacing() or input:isUsingSchematic() then 1 else 0, f32(0.06))

	Draw.reset()
	Lines.stroke(self.buildFade * 2)

	if self.buildFade > f32(0.005) then
		if state.rules.polygonCoreProtection then
			self:updateCoreEdges()
			Draw.color(Pal.accent)

			for i = 0, 1 do
				local offset = if i == 0 then -2 else 0
				for _, edge in self.cedges do
					local team = displayed(edge, player.team)
					if team ~= nil then
						Draw.color(
							if i == 0
								then Color.darkGray
								else Tmp.c1:set(team.color):lerp(Pal.accent, Mathf.absin(Time.time, 10, f32(0.2)))
						)
						Lines.line(edge.x1, edge.y1 + offset, edge.x2, edge.y2 + offset)
					end
				end
			end

			Draw.color()
		else
			state.teams:eachEnemyCore(player.team, function(core: any)
				--it must be clear that there is a core here.
				local br = state.rules:buildRadius(core.team)
				if br > 0 and camera:bounds(Tmp.r1):overlaps(Tmp.r2:setCentered(core.x, core.y, f32(br * 2))) then
					Draw.color(Color.darkGray)
					Lines.circle(core.x, core.y - 2, br)
					Draw.color(Pal.accent, core.team.color, f32(0.5 + Mathf.absin(Time.time, 10, 0.5)))
					Lines.circle(core.x, core.y, br)
				end
			end)
		end
	end

	Lines.stroke(2)
	Draw.color(Color.gray, Color.lightGray, Mathf.absin(Time.time, 8, 1))

	if state:hasSpawns() then
		local radius = state.rules.dropZoneRadius
		for _, tile in Vars.spawner:getSpawns() do
			if tile:within(player.x, player.y, f32(radius + spawnerMargin)) then
				Draw.alpha(Mathf.clamp(f32(1 - f32(f32(player:dst(tile) - radius) / spawnerMargin))))
				Lines.dashCircle(tile:worldx(), tile:worldy(), radius)
			end
		end
	end

	Draw.reset()

	--draw selected block
	if input.block == nil and not Core.scene:hasMouse() then
		local vec = Core.input:mouseWorld(input:getMouseX(), input:getMouseY())
		local build = world:buildWorld(vec.x, vec.y)

		if build ~= nil and build.team == player.team then
			build:drawSelect()
			if not build.enabled and build.block.drawDisabled then
				build:drawDisabled()
			end

			if
				Core.input:keyDown(Binding.rotatePlaced)
				and build.block.rotate
				and build.block.quickRotate
				and build:interactable(player.team)
			then
				input:drawArrow(build.block, build:tileX(), build:tileY(), build.rotation, true)
				Draw.color(Pal.accent, f32(f32(0.3) + Mathf.absin(Time.time, 4, f32(0.2))))
				Fill.square(build.x, build.y, build.block.size * tilesize / 2)
				Draw.color()
			end
		end
	end

	input:drawOverSelect()

	local unit = Vars.ui.hudfrag.blockfrag:hover()
	if EntityProcess.is(unit, "UnitComp") and LogicAI.instanceOf(unit.controller) then
		local build = unit.controller.controller
		if build ~= nil and build:isValid() and (state:isEditor() or not build.block.privileged) then
			Drawf.square(build.x, build.y, build.block.size * tilesize / 2 + 2)
			if not unit:within(build, f32(unit.hitSize * 2)) then
				Drawf.arrow(unit.x, unit.y, build.x, build.y, unit.hitSize * 2, 4)
			end
		end
	end

	--draw selection overlay when dropping item
	if input:isDroppingItem() then
		local v = Core.input:mouseWorld(input:getMouseX(), input:getMouseY())
		local size = 8
		Draw.rect(player.unit:item().fullIcon, v.x, v.y, size, size)
		Draw.color(Pal.accent)
		Lines.circle(v.x, v.y, 6 + Mathf.absin(Time.time, 5, 1))
		Draw.reset()

		local build = world:buildWorld(v.x, v.y)
		if
			input:canDropItem()
			and build ~= nil
			and build:interactable(player.team)
			and build:acceptStack(player.unit:item(), player.unit.stack.amount, player.unit) > 0
			and player:within(build, Vars.itemTransferRange)
			and input:canDepositItem(build)
		then
			local invalid = not build:allowDeposit()
			local half = build.block.size * tilesize / 2

			Lines.stroke(3, Pal.gray)
			Lines.square(build.x, build.y, half + 3 + Mathf.absin(Time.time, 5, 1))
			Lines.stroke(1, if invalid then Pal.remove else Pal.place)
			Lines.square(build.x, build.y, half + 2 + Mathf.absin(Time.time, 5, 1))
			Draw.reset()

			if invalid then
				build.block:drawPlaceText(Core.bundle:get("bar.onlycoredeposit"), build:tileX(), build:tileY(), false)
			end
		end
	end
end

function OverlayRenderer.checkApplySelection(self: OverlayRenderer, u: any)
	if self.unitFade > f32(0.001) and self.lastSelect == u then
		local prev = Draw.getMixColor()
		local color = if prev.a > f32(0.001) then prev:lerp(Pal.accent, self.unitFade) else Pal.accent
		-- After the lerp, which changes prev, as in Java.
		Draw.mixcol(color, Num.max(self.unitFade, prev.a))
	end
end

return OverlayRenderer
