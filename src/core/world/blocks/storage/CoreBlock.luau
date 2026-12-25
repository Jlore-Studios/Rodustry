--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/storage/CoreBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: none but the language.

-- A team's core: storage the whole base shares (linked StorageBlocks add their
-- capacity to its), the spawn point for its unitType, and the block a smaller core
-- upgrades into in place.
--
-- The translation:
--   - unitType reads UnitTypes.alpha at construction, upstream's field initializer:
--     a hand-made core from before a content build has none, as TargetDummy's has.
--     launchEffect is Fx.launch the same way. landZoomInterp is an Interp, a
--     function here (Interp's header); a content build's dumped Pow replaces it
--     with the dump's table, as BurstDrill's speedCurve is.
--   - nextItems, upstream's private static hand-off between beforePlaceBegan and
--     placeBegan, is a local.
local Actions: any = require("../../../arc/scene/actions/Actions")
local Angles = require("../../../arc/math/Angles")
local Bar: any = require("../../../ui/Bar")
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building: any = require("../../../entities/Building")
local ButtonGroup: any = require("../../../arc/scene/ui/ButtonGroup")
local Call = require("../../../gen/Call")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Effect: any = require("../../../entities/Effect")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Fx = require("../../../content/Fx")
local Geometry = require("../../../arc/math/geom/Geometry")
local Image: any = require("../../../arc/scene/ui/Image")
local Idle = require("../../../entities/Idle")
local Integer = require("../../../java/Integer")
local Interp = require("../../../arc/math/Interp")
local ItemModule = require("../../modules/ItemModule")
local ItemStack = require("../../../type/ItemStack")
local LAccess = require("../../../logic/LAccess")
local LaunchAnimator = require("../LaunchAnimator")
local Lines = require("../../../arc/graphics/g2d/Lines")
local Mathf = require("../../../arc/math/Mathf")
local Musics = require("../../../gen/Musics")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local PlayerComp = require("../../../entities/comp/PlayerComp")
local Scaling: any = require("../../../arc/util/Scaling")
local Scl = require("../../../arc/scene/ui/layout/Scl")
local ScrollPane: any = require("../../../arc/scene/ui/ScrollPane")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StorageBlock = require("./StorageBlock")
local Styles: any = require("../../../ui/Styles")
local Table: any = require("../../../arc/scene/ui/layout/Table")
local TargetPriority = require("../../../entities/TargetPriority")
local Team = require("../../../game/Team")
local Tex: any = require("../../../gen/Tex")
local Texture = require("../../../arc/graphics/Texture")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Touchable: any = require("../../../arc/scene/event/Touchable")
local UI: any = require("../../../core/UI")
local UnitType = require("../../../type/UnitType")
local UnitTypes = require("../../../content/UnitTypes")
local UnlockableContent: any = require("../../../ctype/UnlockableContent")
local Vars = require("../../../Vars")

local f32 = Num.f32
local tilesize = Vars.tilesize

local CoreBlock = setmetatable({}, StorageBlock)
CoreBlock.__index = CoreBlock

export type CoreBlock = any

-- Damage and Units look through the blocks' buildings: they are required on first use too.
local function Damage(): any
	return (require :: any)("../../../entities/Damage")
end

local function Units(): any
	return (require :: any)("../../../entities/Units")
end

-- TypeIO needs the world, which needs the blocks: it is required on first use.
local function typeIO(): any
	return (require :: any)("../../../io/TypeIO")
end

CoreBlock.cloudScaling = f32(1700)
CoreBlock.cfinScl = f32(-2)
CoreBlock.cfinOffset = f32(0.3)
CoreBlock.calphaFinOffset = f32(0.25)
CoreBlock.cloudAlpha = f32(0.81)
CoreBlock.cloudAlphas = { 0, f32(0.5), 1, f32(0.1), 0, 0 }
CoreBlock.thrusterSizes = { 0, 0, 0, 0, f32(0.3), 1, 1, 1, 1, 1, 1, 1, 1, 0 }

function CoreBlock.construct(self: CoreBlock, name: string)
	StorageBlock.construct(self, name)
	self.thruster1 = nil -- top right
	self.thruster2 = nil -- bot left
	self.thrusterLength = f32(14 / 4)
	self.thrusterOffset = 0
	self.isFirstTier = false
	-- If false, players can't respawn at this core.
	self.allowSpawn = true
	-- If true, this core type requires a core zone to upgrade.
	self.requiresCoreZone = false
	self.incinerateNonBuildable = false

	self.unitType = UnitTypes.alpha
	self.landDuration = 160
	self.landMusic = Musics.land
	self.launchSoundVolume = 1
	self.landSoundVolume = 1
	self.launchSound = Sounds.coreLaunch
	self.landSound = Sounds.coreLand
	self.launchEffect = Fx.launch

	self.landZoomInterp = Interp.pow3
	self.landZoomFrom = f32(0.02)
	self.landZoomTo = 4

	self.captureInvicibility = 60 * 15

	self.solid = true
	self.update = true
	self.hasItems = true
	self.alwaysAllowDeposit = true
	self.priority = TargetPriority.core
	self.flags = EnumSet.of(BlockFlag.core)
	self.unitCapModifier = 10
	self.sync = false --core items are synced elsewhere
	self.drawDisabled = false
	self.canOverdrive = false
	self.commandable = true
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.drawCached = false
	self.drawDynamic = true
	self.allowedInPayloads = false

	--support everything
	self.replaceable = false
	self.destroySound = Sounds.explosionCore
	self.destroySoundVolume = f32(1.6)
end

function CoreBlock.new(name: string): CoreBlock
	local self = setmetatable({}, CoreBlock)
	CoreBlock.construct(self, name)
	return self
end

function CoreBlock.playerSpawn(tile: any, player: any)
	if player == nil or tile == nil or not Building.instanceOf(tile.build, CoreBlock.CoreBuild) then
		return
	end

	local core = tile.build
	local spawnType = core.block.unitType
	if core.wasVisible then
		Fx.spawn:at(core)
	end

	player:set(core)

	if not Vars.net:client() then
		local unit = spawnType:create(tile:team())
		--reset reload so that the player can't shoot immediately
		for _, mount in unit.mounts do
			mount.reload = mount.weapon.reload
		end
		unit:set(core)
		unit.rotation = 90
		unit:impulse(0, 3)
		unit.spawnedByCore = true
		unit:setController(player)
		unit:add()
	end

	if Vars.state:isCampaign() and player == Vars.player then
		spawnType:unlock()
	end
end

function CoreBlock.setStats(self: CoreBlock)
	Block.setStats(self)

	self.stats:add(Stat.unitType, function(table: any)
		local unitType = self.unitType
		table:row()
		table
			:table(Styles.grayPanel, function(b: any)
				b:image(unitType.uiIcon):size(40):pad(10):left():scaling(Scaling.fit)
				b:tableCons(function(info: any)
					info:add(unitType.localizedName):left()
					if Core.settings:getBool("console") then
						info:row()
						info:add(unitType.name):left():color(Color.lightGray)
					end
				end)
				b:button("?", Styles.flatBordert, function()
					(Vars :: any).ui.content:show(unitType)
				end)
					:size(40)
					:pad(10)
					:right()
					:grow()
					:visibleBoolp(function(): boolean
						return unitType:unlockedNow()
					end)
			end)
			:growX()
			:pad(5)
			:row()
	end)
end

function CoreBlock.setBars(self: CoreBlock)
	Block.setBars(self)

	self:addBar("capacity", function(e: any): any
		return Bar.new(function(): string
			return Core.bundle:format("bar.capacity", { UI.formatAmount(e.storageCapacity) })
		end, function(): any
			return Pal.items
		end, function(): number
			local unlocked = Vars.content:items():count(UnlockableContent.unlockedNow)
			return f32(e.items:total() / f32(f32(e.storageCapacity) * unlocked))
		end)
	end)
end

function CoreBlock.init(self: CoreBlock)
	--assign to update clipSize internally
	self.lightRadius = f32(30 + 20 * self.size)
	self.fogRadius = math.max(self.fogRadius, Num.toInt(f32(f32(self.lightRadius / 8) * 3)) + 13)
	self.emitLight = true

	Block.init(self)
end

function CoreBlock.postInit(self: CoreBlock)
	Block.postInit(self)

	--sync shown planets with unit spawned
	self.unitType.shownPlanets:addAll(self.shownPlanets)
end

function CoreBlock.canBreak(_self: CoreBlock, tile: any): boolean
	--always keep at least 1 core to not lose the save
	return Vars.state:isEditor()
		or (
			Vars.state.rules.coreBuildAndConfig
			and CoreBlock.instanceOf(tile:block())
			and Vars.state.teams:cores(tile:team()).size > 1
		)
end

function CoreBlock.canReplace(self: CoreBlock, other: any): boolean
	--coreblocks can upgrade smaller cores
	return Block.canReplace(self, other) or (CoreBlock.instanceOf(other) and self.size >= other.size and other ~= self)
end

function CoreBlock.canPlaceOn(self: CoreBlock, tile: any, team: any, _rotation: number): boolean
	if tile == nil then
		return false
	end
	--in the editor or with gamerule, you can place them anywhere for convenience
	if Vars.state:isEditor() or Vars.state.rules.coreBuildAndConfig then
		return true
	end

	local core = team:core()

	--special floor upon which cores can be placed
	local linked = tile:getLinkedTilesAs(self, Block.tempTiles)
	if
		not linked:containsBoolf(function(o: any): boolean
			return not o:floor().allowCorePlacement or CoreBlock.instanceOf(o:block())
		end)
	then
		return true
	end

	--must have all requirements
	if
		core == nil
		or (
			not Vars.state.rules.infiniteResources
			and not core.items:has(self.requirements, Vars.state.rules.buildCostMultiplier)
		)
	then
		return false
	end

	return CoreBlock.instanceOf(tile:block())
		and self.size > tile:block().size
		and (
			not self.requiresCoreZone
			or linked:allMatch(function(o: any): boolean
				return o:floor().allowCorePlacement
			end)
		)
end

--hacky way to pass item modules between methods
local nextItems: any = nil

function CoreBlock.placeBegan(self: CoreBlock, tile: any, previous: any, builder: any?)
	--finish placement immediately when a block is replaced.
	if CoreBlock.instanceOf(previous) then
		tile:setBlock(self, tile:team())
		tile:block().placeEffect:at(tile, tile:block().size)
		Fx.upgradeCore:at(tile:drawx(), tile:drawy(), 0, tile:block())
		Fx.upgradeCoreBloom:at(tile, tile:block().size)

		--set up the correct items
		if nextItems ~= nil then
			--force-set the total items
			if tile:team():core() ~= nil then
				tile:team():core().items:set(nextItems)
			end

			nextItems = nil
		end

		Events.fire(EventType.BlockBuildEndEvent.new(tile, builder, tile:team(), false, nil))
	end
end

function CoreBlock.beforePlaceBegan(self: CoreBlock, tile: any, _previous: any)
	if Building.instanceOf(tile.build, CoreBlock.CoreBuild) then
		--right before placing, create a "destination" item array which is all the previous items minus core requirements
		local items = tile.build.items:copy()
		local rules: any = Vars.state.rules
		if not rules.infiniteResources then
			items:remove(ItemStack.mult(self.requirements, rules.buildCostMultiplier))
		end

		nextItems = items
	end
end

function CoreBlock.drawPlace(self: CoreBlock, x: number, y: number, rotation: number, valid: boolean)
	local tile = Vars.world:tile(x, y)
	if tile == nil then
		return
	end

	if not self:canPlaceOn(tile, (Vars.player :: any).team, rotation) then
		local core = (Vars.player :: any).team:core()
		local rules = Vars.state.rules
		self:drawPlaceText(
			Core.bundle:get(
				--TODO better message
				if self.isFirstTier
					then "bar.corefloor"
					elseif
						(core ~= nil and core.items:has(self.requirements, rules.buildCostMultiplier))
						or rules.infiniteResources
					then "bar.corereq"
					else "bar.noresources"
			),
			x,
			y,
			valid
		)
	end
end

-- Java's CoreBlock.CoreBuild.
local StorageBuild = StorageBlock.StorageBuild

local CoreBuild: any = setmetatable({}, Building)
CoreBuild.__index = CoreBuild
CoreBuild[LaunchAnimator] = true
CoreBuild.drawLaunchGlobalZ = LaunchAnimator.drawLaunchGlobalZ
CoreBlock.CoreBuild = CoreBuild
CoreBlock.buildClass = CoreBuild

function CoreBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.storageCapacity = 0
	self.noEffect = false
	self.lastDamage = Team.derelict
	self.iframes = -1
	self.thrusterTime = 0
	self.commandPos = nil

	self.cloudSeed = 0
	self.landParticleTimer = 0
end

function CoreBuild.isCommandable(self: any): boolean
	local rules: any = Vars.state.rules
	return self.team ~= rules.defaultTeam and rules.editor
end

function CoreBuild.getCommandPosition(self: any): any
	return self.commandPos
end

function CoreBuild.onCommand(self: any, target: any)
	self.commandPos = target
end

function CoreBuild.canUnload(self: any): boolean
	return self.block.unloadable and (Vars.state.rules :: any).allowCoreUnloaders
end

function CoreBuild.buildConfiguration(self: any, table: any)
	local rules = Vars.state.rules :: any
	if not rules.coreBuildAndConfig or (self.team == rules.defaultTeam and self.team:cores().size == 1) then
		self:deselect()
		return
	end

	local group = ButtonGroup.new()
	group:setMinCheckCount(0)
	local cont = Table.new()
	cont:defaults():size(32)

	for i, team in Team.baseTeams do
		local button = cont:button(Tex.whiteui, Styles.clearTogglei, 24, function() end):group(group):get()
		button:changed(function()
			if button:isChecked() then
				self:configure(team.id)
			end
		end)
		button:getStyle().imageUpColor = team.color
		button:update(function()
			button:setChecked(self.team == team)
		end)

		if i % 3 == 0 then
			cont:row()
		end
	end

	local pane = ScrollPane.new(cont, Styles.smallPane)
	pane:setScrollingDisabled(true, false)
	pane:setOverscroll(false, false)
	table:add(pane):maxHeight(Scl.scl(80)):left()
	table:row()
end

function CoreBuild.configured(self: any, builder: any, value: any)
	Building.configured(self, builder, value)
	if not (Vars.state.rules :: any).coreBuildAndConfig or type(value) ~= "number" then
		return
	end

	local nextTeam = Team.get(value)
	if builder ~= nil and builder:isPlayer() then
		builder:setTeam(nextTeam)
		builder:getPlayer():setTeam(nextTeam)
	end
	self:changeTeam(nextTeam)
end

function CoreBuild.shouldHideConfigure(_self: any, _player: any): boolean
	return not (Vars.state.rules :: any).coreBuildAndConfig
end

function CoreBuild.draw(self: any)
	--draw thrusters when just landed
	if self.thrusterTime > 0 then
		local frame = self.thrusterTime

		Draw.alpha(1)
		self:drawThrusters(frame)
		Draw.rect(self.block.region, self.x, self.y)
		Draw.alpha(Interp.pow4In(frame))
		self:drawThrusters(frame)
		Draw.reset()

		self:drawTeamTop()
	else
		Building.draw(self)
	end
end

function CoreBuild.launchDuration(self: any): number
	return self.block.landDuration
end

function CoreBuild.landMusic(self: any): any
	return self.block.landMusic
end

function CoreBuild.beginLaunch(self: any, launching: boolean)
	self.cloudSeed = Mathf.random(1)
	if launching then
		Fx.coreLaunchConstruct:at(self.x, self.y, self.block.size)
	end

	if not Vars.headless then
		local block = self.block
		local vars: any = Vars
		local sound = if launching then block.launchSound else block.landSound
		sound:at((Core.camera :: any).position, 1, if launching then block.launchSoundVolume else block.landSoundVolume)
		-- Add fade-in and fade-out foreground when landing or launching.
		local image: any = Image.new()
		image.touchableField = Touchable.disabled
		image:setFillParent(true)
		local leaving = vars.renderer:isLaunching()
		if leaving then
			local margin = 30
			image.color.a = 0
			image:actions({
				Actions.delay(f32(f32(self:launchDuration() - margin) / 60)),
				Actions.fadeIn(margin / 60, Interp.pow2In),
				Actions.delay(f32(6 / 60)),
				Actions.remove(),
			})
		else
			image.color.a = 1
			image:actions({ Actions.fadeOut(f32(35 / 60)), Actions.remove() })
		end
		image:update(function()
			image:toFront()
			vars.ui.loadfrag:toFront()
			if vars.state:isMenu() then
				image:remove()
			end
		end)
		Core.scene:add(image)

		if not leaving then
			Time.run(self:launchDuration(), function()
				block.launchEffect:at(self)
				Effect.shake(5, 5, self)
				self.thrusterTime = 1

				local sector = vars.state.rules.sector
				if
					vars.state:isCampaign()
					and vars.showSectorLandInfo
					and (sector.preset == nil or sector.preset.showSectorLandInfo)
				then
					sector = vars.state.rules.sector
					local resources = sector.info.resources
					vars.ui:announce(
						`[accent]{sector:name()}\n`
							.. if resources:any()
								then `[lightgray]{Core.bundle:get("sectors.resources")}[white] {resources:toString(
									" ",
									UnlockableContent.emoji
								)}`
								else "",
						5
					)
				end
			end)
		end
	end
end

function CoreBuild.endLaunch(_self: any) end

function CoreBuild.drawLaunch(self: any)
	local renderer: any = Vars.renderer
	local rules: any = Vars.state.rules
	local clouds = Core.assets:get("sprites/clouds.png", Texture)
	local x, y = self.x, self.y

	local fin = renderer:getLandTimeIn()
	local cameraScl = renderer:getDisplayScale()

	local fout = f32(1 - fin)
	local scl = f32(Scl.scl(4) / cameraScl)
	local pfin, pf = Interp.pow3Out(fin), Interp.pow2In(fout)

	--draw particles
	Draw.color(Pal.lightTrail)
	Angles.randLenVectorsParticle(
		1,
		pfin,
		100,
		f32(f32(800 * scl) * pfin),
		function(ax: number, ay: number, ffin: number, _ffout: number)
			Lines.stroke(f32(f32(f32(scl * ffin) * pf) * 3))
			Lines.lineAngle(x + ax, y + ay, Mathf.angle(ax, ay), f32(f32(f32(ffin * 20) + 1) * scl))
		end
	)
	Draw.color()

	self:drawLanding(x, y)

	Draw.color()
	Draw.mixcol(Color.white, Interp.pow5In(fout))

	--accent tint indicating that the core was just constructed
	if renderer:isLaunching() then
		local f = Mathf.clamp(f32(1 - f32(fout * 12)))
		if f > f32(0.001) then
			Draw.mixcol(Pal.accent, f)
		end
	end

	--draw clouds
	if rules.cloudColor.a > f32(0.0001) then
		local camera = Core.camera
		local position, width, height = camera.position, camera.width, camera.height
		local scaling = CoreBlock.cloudScaling
		local sscl =
			f32(math.max(f32(1 + f32(Mathf.clamp(f32(fin + CoreBlock.cfinOffset)) * CoreBlock.cfinScl)), 0) * cameraScl)

		Tmp.tr1:set(clouds)
		Tmp.tr1:set(
			f32(f32(position.x - f32(f32(width / 2) * sscl)) / scaling),
			f32(f32(position.y - f32(f32(height / 2) * sscl)) / scaling),
			f32(f32(position.x + f32(f32(width / 2) * sscl)) / scaling),
			f32(f32(position.y + f32(f32(height / 2) * sscl)) / scaling)
		)

		Tmp.tr1:scroll(f32(10 * self.cloudSeed), f32(10 * self.cloudSeed))

		Draw.alpha(
			f32(Mathf.sample(CoreBlock.cloudAlphas, f32(fin + CoreBlock.calphaFinOffset)) * CoreBlock.cloudAlpha)
		)
		Draw.mixcol(rules.cloudColor, rules.cloudColor.a)
		Draw.rect(Tmp.tr1, position.x, position.y, width, height)
		Draw.reset()
	end
end

function CoreBuild.drawLanding(self: any, x: number, y: number)
	local renderer: any = Vars.renderer
	local block, team = self.block, self.team
	local size = block.size
	local fin = renderer:getLandTimeIn()
	local fout = f32(1 - fin)

	local scl = f32(Scl.scl(4) / renderer:getDisplayScale())
	local shake = 0
	local s = block.region.width * block.region:scl() * scl * 3.6 * Interp.pow2Out(fout)
	local rotation = f32(Interp.pow2In(fout) * 135)
	x += Mathf.range(shake)
	y += Mathf.range(shake)
	local thrustOpen = 0.25
	local thrusterFrame = if fin >= thrustOpen then 1 else f32(fin / thrustOpen)
	local thrusterSize = Mathf.sample(CoreBlock.thrusterSizes, fin)

	--when launching, thrusters stay out the entire time.
	if renderer:isLaunching() then
		local i = Interp.pow2Out
		thrusterFrame = i(Mathf.clamp(f32(fout * 13)))
		thrusterSize = i(Mathf.clamp(f32(fout * 9)))
	end

	Draw.color(Pal.lightTrail)
	--TODO spikier heat
	Draw.rect("circle-shadow", x, y, s, s)

	Draw.scl(scl)

	--draw thruster flame
	local strength = (1 + (size - 3) / 2.5) * scl * thrusterSize * (0.95 + Mathf.absin(2, 0.1))
	local offset = (size - 3) * 3 * scl

	for i = 0, 3 do
		Tmp.v1:trns(f32(i * 90 + rotation), 1)

		Tmp.v1:setLength((size * tilesize / 2 + 1) * scl + strength * 2 + offset)
		Draw.color(team.color)
		Fill.circle(Tmp.v1.x + x, Tmp.v1.y + y, 6 * strength)

		Tmp.v1:setLength((size * tilesize / 2 + 1) * scl + strength * 0.5 + offset)
		Draw.color(Color.white)
		Fill.circle(Tmp.v1.x + x, Tmp.v1.y + y, 3.5 * strength)
	end

	self:drawLandingThrusters(x, y, rotation, thrusterFrame)

	Drawf.spinSprite(block.region, x, y, rotation)

	Draw.alpha(Interp.pow4In(thrusterFrame))
	self:drawLandingThrusters(x, y, rotation, thrusterFrame)
	Draw.alpha(1)

	local teamRegion = block.teamRegions[team.id + 1]
	if teamRegion == block.teamRegion then
		Draw.color(team.color)
	end

	Drawf.spinSprite(teamRegion, x, y, rotation)

	Draw.color()
	Draw.scl()
	Draw.reset()
end

function CoreBuild.drawLandingThrusters(self: any, x: number, y: number, rotation: number, frame: number)
	local block = self.block
	local length = block.thrusterLength * (frame - 1) - 1 / 4
	local alpha = Draw.getColorAlpha()

	--two passes for consistent lighting
	for j = 0, 1 do
		for i = 0, 3 do
			local reg = if i >= 2 then block.thruster2 else block.thruster1
			local rot = f32(i * 90 + math.fmod(rotation, 90))
			Tmp.v1:trns(rot, f32(length * Draw.xscl))

			--second pass applies extra layer of shading
			if j == 1 then
				Tmp.v1:rotate(-90)
				Draw.alpha(f32(f32(math.fmod(rotation, 90) / 90) * alpha))
				rot -= 90
				Draw.rect(reg, x + Tmp.v1.x, y + Tmp.v1.y, rot)
			else
				Draw.alpha(alpha)
				Draw.rect(reg, x + Tmp.v1.x, y + Tmp.v1.y, rot)
			end
		end
	end
	Draw.alpha(1)
end

function CoreBuild.drawThrusters(self: any, frame: number)
	local block = self.block
	local length = block.thrusterLength * (frame - 1) - 1 / 4
	for i = 0, 3 do
		local reg = if i >= 2 then block.thruster2 else block.thruster1
		local dx, dy = Geometry.d4x(i) * length, Geometry.d4y(i) * length
		Draw.rect(reg, self.x + dx, self.y + dy, i * 90)
	end
end

-- damage(Team, float).
function CoreBuild.damageTeam(self: any, source: any, damage: number)
	if self.iframes > 0 then
		return
	end

	if source ~= nil and source ~= self.team then
		self.lastDamage = source
	end
	Building.damageTeam(self, source, damage)
end

function CoreBuild.created(self: any)
	Building.created(self)
	self.block.configurable = (Vars.state.rules :: any).coreBuildAndConfig

	Events.fire(EventType.CoreChangeEvent.new(self))
end

function CoreBuild.changeTeam(self: any, nextTeam: any, updatePower: boolean?)
	if self.team == nextTeam then
		return
	end

	local state: any = Vars.state
	local itemCapacity = self.block.itemCapacity
	local network, snapshot = self.items, self.items:copy()
	local totalCapacity = self.storageCapacity

	--the old team keeps the linked storage, each with its share of the items
	self:detachStorage(snapshot, totalCapacity, true)

	--if other cores remain, the network stays with them and this core only takes its own share
	if self:sharesItems() then
		Idle.changed(self)
		self.items = ItemModule.new()
		for _, item in Vars.content:items() do
			local amount = math.min(
				itemCapacity,
				Num.toInt(f32(f32(f32(snapshot:get(item)) * f32(itemCapacity)) / f32(totalCapacity)))
			)
			self.items:set(item, amount)
			network:remove(item, amount)
		end
	end

	self:unregister()

	--merge into the new team's network, if it has one; capacity is clamped once this core joins it in onProximityUpdate
	local existing = state.teams:cores(nextTeam):find(function(c: any): boolean
		return c ~= self
	end)
	if existing ~= nil and existing.items ~= self.items then
		existing.items:add(self.items)
	end

	Building.changeTeam(self, nextTeam, updatePower)

	self:onProximityUpdate()

	Events.fire(EventType.CoreChangeEvent.new(self))
end

function CoreBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.itemCapacity then
		return self.storageCapacity
	end
	if sensor == LAccess.maxUnits then
		return Units().getCap(self.team)
	end
	return Building.sense(self, sensor)
end

-- sense(Content).
function CoreBuild.senseContent(self: any, content: any): number
	if UnitType.instanceOf(content) then
		return self.team:data():countType(content)
	end
	return Building.senseContent(self, content)
end

function CoreBuild.canControlSelect(_self: any, player: any): boolean
	return player:isPlayer()
end

function CoreBuild.onControlSelect(self: any, unit: any)
	if not unit:isPlayer() or not self.block.allowSpawn then
		return
	end
	local player = unit:getPlayer()

	Fx.spawn:at(player)
	if Vars.net:client() and player == Vars.player then
		Vars.control.input.controlledType = nil
	end

	player:clearUnit()
	player.deathTimer = PlayerComp.deathDelay + 1
	self:requestSpawn(player)
end

function CoreBuild.requestSpawn(self: any, player: any)
	--do not try to respawn in unsupported environments at all
	if not self.block.unitType:supportsEnv((Vars.state.rules :: any).env) or not self.block.allowSpawn then
		return
	end

	Call.playerSpawn(self.tile, player)
end

function CoreBuild.updateTile(self: any)
	self.block.configurable = (Vars.state.rules :: any).coreBuildAndConfig
	self.iframes = f32(self.iframes - Time.delta)
	self.thrusterTime = f32(self.thrusterTime - f32(Time.delta / 90))
end

-- Returns the camera zoom while landing or launching. May optionally do other things such as setting camera position to
-- itself.
function CoreBuild.zoomLaunch(self: any): number
	local block = self.block
	Core.camera.position:set(self)
	return Interp.apply(
		block.landZoomInterp,
		Scl.scl(block.landZoomFrom),
		Scl.scl(block.landZoomTo),
		(Vars.renderer :: any):getLandTimeIn()
	)
end

function CoreBuild.updateLaunch(self: any)
	local fin = f32((Vars.renderer :: any):getLandTimeIn() * self:launchDuration())
	local tsize = Mathf.sample(CoreBlock.thrusterSizes, f32(f32(fin + 35) / self:launchDuration()))

	self.landParticleTimer = f32(self.landParticleTimer + f32(tsize * Time.delta))
	if self.landParticleTimer >= 1 then
		self.tile:getLinkedTiles(function(t: any)
			if Mathf.chance(f32(0.4)) then
				local tx, ty = t:worldx(), t:worldy()
				Fx.coreLandDust:at(
					tx,
					ty,
					f32(self:angleTo(tx, ty) + Mathf.range(30)),
					Tmp.c1:set(t:floor().mapColor):mul(f32(1.5 + Mathf.range(f32(0.15))))
				)
			end
		end)

		self.landParticleTimer = 0
	end
end

function CoreBuild.onDestroyed(self: any)
	local state: any = Vars.state
	local block = self.block
	if state.rules.coreCapture then
		--just create an explosion, no fire. this prevents immediate recapture
		Damage().dynamicExplosion(
			self.x,
			self.y,
			0,
			0,
			0,
			f32(Vars.tilesize * block.size / 2),
			state.rules.damageExplosions
		)
		Fx.commandSend:at(self.x, self.y, 140)

		--make sure the sound still plays
		if not Vars.headless then
			self:playDestroySound()
		end
	else
		Building.onDestroyed(self)
	end

	Effect.shockwaveDust(self.x, self.y, f32(40 + block.size * Vars.tilesize), 0.5)
	Fx.coreExplosion:at(self.x, self.y, self.team.color)

	--add a spawn to the map for future reference - waves should be disabled, so it shouldn't matter
	if
		state:isCampaign()
		and self.team == state.rules.waveTeam
		and self.team:cores().size <= 1
		and Vars.spawner:getSpawns().size == 0
		and state.rules.sector.planet.enemyCoreSpawnReplace
	then
		--do not recache
		self.tile:setOverlayQuiet((require :: any)("../../../content/Blocks").spawn)

		if not Vars.spawner:getSpawns():contains(self.tile) then
			Vars.spawner:getSpawns():add(self.tile)
		end
	end

	Events.fire(EventType.CoreChangeEvent.new(self))
end

function CoreBuild.playDestroySound(self: any)
	local state: any, player = Vars.state, (Vars :: any).player
	if self.team:data().cores.size <= 1 and player ~= nil and player.team == self.team and state.rules.canGameOver then
		-- play at full volume when doing a game over
		local block = self.block
		block.destroySound:play(
			f32(block.destroySoundVolume * (if Core.audio == nil then 0 else Core.audio.sfxVolume)),
			Mathf.random(block.destroyPitchMin, block.destroyPitchMax),
			0
		)
	else
		Building.playDestroySound(self)
	end
end

function CoreBuild.afterDestroyed(self: any)
	Building.afterDestroyed(self)
	if (Vars.state.rules :: any).coreCapture then
		if not Vars.net:client() then
			local tile, block, lastDamage = self.tile, self.block, self.lastDamage
			tile:setBlock(block, lastDamage)

			--core is invincible for several seconds to prevent recapture
			tile.build.iframes = block.captureInvicibility

			if Vars.net:server() then
				--delay so clients don't destroy it afterwards
				Time.run(0, function()
					tile:setNet(block, lastDamage, 0)
				end)
			end
		end
	end
end

function CoreBuild.drawLight(self: any)
	Drawf.light(self.x, self.y, self.block.lightRadius, Pal.accent, f32(f32(0.65) + Mathf.absin(20, 0.1)))
end

function CoreBuild.acceptItem(self: any, _source: any, item: any): boolean
	return (Vars.state.rules :: any).coreIncinerates or self.items:get(item) < self:getMaximumAccepted(item)
end

function CoreBuild.getMaximumAccepted(self: any, _item: any): number
	return if (Vars.state.rules :: any).coreIncinerates then Num.idiv(Integer.MAX_VALUE, 2) else self.storageCapacity
end

function CoreBuild.onProximityUpdate(self: any)
	Building.onProximityUpdate(self)

	local teams: any = Vars.state.teams
	local world: any = Vars.world
	local proximity = self.proximity

	for _, other in teams:cores(self.team) do
		if other.tile ~= self.tile then
			Idle.changed(self)
			self.items = other.items
		end
	end
	teams:registerCore(self)

	self.storageCapacity = self.block.itemCapacity
		+ proximity:sum(function(e: any): number
			return if self:owns(e) then e.block.itemCapacity else 0
		end)
	proximity:each(function(e: any): boolean
		return self:owns(e)
	end, function(t: any)
		--storage joining the network brings its items with it; when loading, its saved items are a copy of the network
		if t.items ~= self.items and t.items ~= nil and not world:isGenerating() then
			self.items:add(t.items)
		end
		Idle.changed(t)
		t.items = self.items
		t.linkedCore = self
	end)

	for _, other in teams:cores(self.team) do
		if other.tile == self.tile then
			continue
		end
		self.storageCapacity += other.block.itemCapacity + other.proximity:sum(@native function(e: any): number
			return if self:owns(other, e) then e.block.itemCapacity else 0
		end)
	end

	if not world:isGenerating() then
		for _, item in Vars.content:items() do
			self.items:set(item, math.min(self.items:get(item), self.storageCapacity))
		end
	end

	for _, other in teams:cores(self.team) do
		other.storageCapacity = self.storageCapacity
	end
end

function CoreBuild.handleStack(self: any, item: any, amount: number, source: any)
	local state: any = Vars.state
	local incinerate = self.block.incinerateNonBuildable and not item.buildable
	local realAmount = if incinerate then 0 else math.min(amount, self.storageCapacity - self.items:get(item))
	Building.handleStack(self, item, realAmount, source)

	if self.team == state.rules.defaultTeam and state:isCampaign() then
		if not incinerate then
			state.rules.sector.info:handleCoreItem(item, amount)
		end

		if realAmount == 0 and self.wasVisible then
			Fx.coreBurn:at(self.x, self.y)
		end
	end
end

function CoreBuild.removeStack(self: any, item: any, amount: number): number
	local result = Building.removeStack(self, item, amount)

	local state: any = Vars.state
	if self.team == state.rules.defaultTeam and state:isCampaign() then
		state.rules.sector.info:handleCoreItem(item, -result)
	end

	return result
end

function CoreBuild.drawSelect(self: any)
	local cores = self.team:cores()
	--do not draw a pointless single outline when there's no storage
	if
		cores.size <= 1
		and not self.proximity:containsBoolf(function(storage: any): boolean
			return storage.items == self.items
		end)
	then
		return
	end

	Lines.stroke(1, Pal.accent)
	local function outline(b: any)
		for i = 0, 3 do
			local p = Geometry.d8edge(i)
			local offset = -math.max(b.block.size - 1, 0) / 2 * Vars.tilesize
			Draw.rect("block-select", b.x + offset * p.x, b.y + offset * p.y, i * 90)
		end
	end
	cores:each(function(core: any)
		outline(core)
		core.proximity:each(function(storage: any): boolean
			return storage.items == self.items
		end, outline)
	end)
	Draw.reset()
end

-- owns(Building) and owns(Building core, Building tile).
@native
function CoreBuild.owns(self: any, a: any, b: any?): boolean
	local core, tile = self, a
	if b ~= nil then
		core, tile = a, b
	end
	return Building.instanceOf(tile, StorageBuild)
		and tile.block.coreMerge
		and (tile.linkedCore == core or tile.linkedCore == nil)
end

function CoreBuild.damage(self: any, amount: number)
	local player: any, control: any = Vars.player, Vars.control
	if player ~= nil and self.team == player.team and control ~= nil then
		control.lastDamagedCore = self
		Events.fire(EventType.Trigger.teamCoreDamage)
	end
	Building.damage(self, amount)
end

function CoreBuild.onRemoved(self: any)
	--with other cores remaining, the network outlives this core, so detached storage takes its items out of it.
	--otherwise, the items would be lost along with the core, so they are split among the storage
	local sharedItems = self:sharesItems()
	self:detachStorage(
		self.items:copy(),
		if sharedItems
			then self.storageCapacity
			else self.proximity:sum(function(e: any): number
				return if self:owns(e) and e.items == self.items then e.block.itemCapacity else 0
			end),
		sharedItems
	)
	self:unregister()
end

-- Returns whether another core of this team uses the same item module.
function CoreBuild.sharesItems(self: any): boolean
	return self.team:cores():containsBoolf(function(c: any): boolean
		return c ~= self and c.items == self.items
	end)
end

-- Unlinks all storage linked to this core. Each one gets its share of the snapshot, proportional to its capacity.
-- subtract: whether to remove each share from the network, so items are not duplicated.
function CoreBuild.detachStorage(self: any, snapshot: any, totalCapacity: number, subtract: boolean)
	if totalCapacity <= 0 then
		return
	end
	local network = self.items

	self.proximity:each(function(e: any): boolean
		return self:owns(e) and e.items == network
	end, function(ent: any)
		Idle.changed(ent)
		ent.linkedCore = nil
		ent.items = ItemModule.new()
		local itemCapacity = ent.block.itemCapacity
		for _, item in Vars.content:items() do
			local share = f32(f32(f32(snapshot:get(item)) * f32(itemCapacity)) / f32(totalCapacity))
			local amount = Num.toInt(Num.min(f32(itemCapacity), share))
			ent.items:set(item, amount)
			if subtract then
				network:remove(item, amount)
			end
		end
	end)
end

-- Removes this core from its team's network and updates the remaining cores.
function CoreBuild.unregister(self: any)
	local teams: any = Vars.state.teams
	teams:unregisterCore(self)

	for _, other in teams:cores(self.team) do
		other:onProximityUpdate()
	end
end

function CoreBuild.placed(self: any)
	Building.placed(self);
	(Vars.state.teams :: any):registerCore(self)
end

function CoreBuild.itemTaken(self: any, item: any)
	local state: any = Vars.state
	if state:isCampaign() and self.team == state.rules.defaultTeam then
		--update item taken amount
		state.rules.sector.info:handleCoreItem(item, -1)
	end
end

function CoreBuild.handleItem(self: any, source: any, item: any)
	local state: any = Vars.state
	local incinerate = self.block.incinerateNonBuildable and not item.buildable

	if self.team == state.rules.defaultTeam then
		state.stats.coreItemCount:increment(item)
	end

	if Vars.net:server() or not Vars.net:active() then
		if self.team == state.rules.defaultTeam and state:isCampaign() and not incinerate then
			state.rules.sector.info:handleCoreItem(item, 1)
		end

		if self.items:get(item) >= self.storageCapacity or incinerate then
			--create item incineration effect at random intervals
			if not self.noEffect then
				StorageBlock.incinerateEffect(self, source)
			end
			self.noEffect = false
		else
			Building.handleItem(self, source, item)
		end
	elseif
		((state.rules.coreIncinerates and self.items:get(item) >= self.storageCapacity) or incinerate)
		and not self.noEffect
	then
		--create item incineration effect at random intervals
		StorageBlock.incinerateEffect(self, source)
		self.noEffect = false
	end
end

function CoreBuild.version(_self: any): number
	return 1
end

function CoreBuild.write(self: any, write: any)
	Building.write(self, write)
	typeIO().writeVecNullable(write, self.commandPos)
end

function CoreBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	if revision >= 1 then
		self.commandPos = typeIO().readVecNullable(read)
	end
end

-- Whether x is a CoreBlock: its class, or a superclass of its class, is CoreBlock.
@native
function CoreBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == CoreBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return CoreBlock
