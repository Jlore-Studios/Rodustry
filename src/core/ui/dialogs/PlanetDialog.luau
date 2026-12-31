--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/PlanetDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads renamed; the hovered sector's label is written whole; the campaign can be the player's own on a server (OwnedCampaign), whose map marks where to go next, says what giving up does and can land on a lost sector again; PlanetDialog.stands.

-- The campaign's map: the planets, their sectors, and what a player launches from one to another.
--
-- The translation:
-- - displayItems with and without a builder are one method. selectSector(sector) and lookAt(sector, alpha) keep their names;
--   lookAt's alpha is optional.
-- - PlanetInterfaceRenderer's methods (renderSectors, renderOverProjections, renderProjections) are the dialog's own: it's
--   its state's renderer.
-- - Mode is PlanetDialog.Mode.
-- - The field hovered is hoveredField, since an Element has a method of that name.
-- - LaunchLoadoutDialog, which reads debugSelect here, is required as a dialog is made.
-- - A label's text is a string, so what Java appends to the hovered sector's label is built apart, then set whole.
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local Binding = require("../../input/Binding")
local ButtonGroup = require("../../arc/scene/ui/ButtonGroup")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local ContentType = require("../../ctype/ContentType")
local Core = require("../../arc/Core")
local CoreBlock = require("../../world/blocks/storage/CoreBlock")
local Dialog = require("../../arc/scene/ui/Dialog")
local Draw = require("../../arc/graphics/g2d/Draw")
local Element = require("../../arc/scene/Element")
local ElementGestureListener = require("../../arc/scene/event/ElementGestureListener")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local Fonts = require("../Fonts")
local FrameBuffer = require("../../arc/graphics/gl/FrameBuffer")
local Gl = require("../../arc/graphics/Gl")
local Icon = require("../../gen/Icon")
local Iconc = require("../../gen/Iconc")
local InputListener = require("../../arc/scene/event/InputListener")
local IntSeq = require("../../arc/struct/IntSeq")
local JavaEnum = require("../../java/JavaEnum")
local JavaString = require("../../java/JavaString")
local JsonIO = require("../../io/JsonIO")
local KeyCode = require("../../arc/input/KeyCode")
local Label = require("../../arc/scene/ui/Label")
local Log = require("../../arc/util/Log")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local OwnedCampaign = require("../../net/OwnedCampaign")
local Pal = require("../../graphics/Pal")
local Planet = require("../../type/Planet")
local PlanetParams = require("../../graphics/g3d/PlanetParams")
local PlanetMarks = require("../../graphics/g3d/PlanetMarks")
local PlanetRenderer = require("../../graphics/g3d/PlanetRenderer")
local Planets = require("../../content/Planets")
local Ptile = require("../../graphics/g3d/PlanetGrid").Ptile
local Scaling = require("../../arc/util/Scaling")
local Scl = require("../../arc/scene/ui/layout/Scl")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local SectorPreset = require("../../type/SectorPreset")
local SectorSelectDialog = require("./SectorSelectDialog")
local SectorSubmissions = require("../../maps/SectorSubmissions")
local Seq = require("../../arc/struct/Seq")
local StringBuilder = require("../../java/StringBuilder")
local Structs = require("../../arc/util/Structs")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Team = require("../../game/Team")
local Tex = require("../../gen/Tex")
local Texture = require("../../arc/graphics/Texture")
local TextureLoader = require("../../arc/assets/loaders/TextureLoader")
local TextureRegion = require("../../arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../../arc/scene/style/TextureRegionDrawable")
local Throwable = require("../../java/Throwable")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Touchable = require("../../arc/scene/event/Touchable")
local UI = require("../../core/UI")
local Vars = require("../../Vars")
local Vec3 = require("../../arc/math/geom/Vec3")

local f32, toInt = Num.f32, Num.toInt
local outlineRad, camLength = PlanetRenderer.outlineRad, PlanetRenderer.camLength
local hoverColor, borderColor, shadowColor =
	PlanetRenderer.hoverColor, PlanetRenderer.borderColor, PlanetRenderer.shadowColor
local iconSmall, iconMed = Vars.iconSmall, Vars.iconMed

local PlanetDialog: any = setmetatable({}, BaseDialog)
PlanetDialog.__index = PlanetDialog
PlanetDialog.__newindex = (BaseDialog :: any).__newindex

export type PlanetDialog = any

local Mode = table.freeze({
	-- Look around for existing sectors. Can only deploy.
	look = JavaEnum.value("look", 0),
	-- Select a sector for some purpose.
	select = JavaEnum.value("select", 1),
	-- Launch between planets.
	planetLaunch = JavaEnum.value("planetLaunch", 2),
})
PlanetDialog.Mode = Mode
local look, select_, planetLaunch = Mode.look, Mode.select, Mode.planetLaunch

-- If true, enables launching anywhere for testing.
PlanetDialog.debugSelect = false
PlanetDialog.debugSectorAttackEdit = false
PlanetDialog.debugShowNumbers = false
-- A host's to set, with PlanetRenderer.marks: for how many frames what the sectors look like and their icons are used again, if the planet, the
-- sector that is chosen, the mode and the interface's alpha stay as they are. A few of them are looked at in each frame, and all in the next
-- one if any isn't what it was. 0 has all of them looked at in each frame, as Java's.
PlanetDialog.stands = 0

PlanetDialog.sectorShowDuration = f32(60 * f32(2.4))

local function hasBase(sector: any): boolean
	return sector:hasBase()
end

local function isAttacked(sector: any): boolean
	return sector:isAttacked()
end

local function char(name: string): string
	return utf8.char(Iconc.codes[name])
end

-- What a sector's name comes after, if it has an icon.
local function iconPrefix(sector: any): string
	local ic = sector:iconChar()
	return if ic == nil or ic == "" then "" else ic .. " "
end

-- An enemy's sector that attacks the ones by it.
local function threatens(sector: any): boolean
	return sector:hasEnemyBase() and (sector.preset == nil or not sector.preset.requireUnlock)
end

-- Asks which campaign to play first.
local function selectCampaign(self: any)
	local diag: any = BaseDialog.new("@campaign.select")

	local selected: any = nil
	local group = ButtonGroup.new()
	group:setMinCheckCount(0)
	self.state.planet = (Planets :: any).sun
	for i, planet in { (Planets :: any).serpulo, (Planets :: any).erekir } do
		local tex = TextureRegion.new(self.planetTextures[i])

		diag.cont
			:buttonCons(
				function(b: any)
					b:top()
					b:add(planet.localizedName):color(Pal.accent):style(Styles.outlineLabel)
					b:row()
					b:image(TextureRegionDrawable.new(tex)):grow():scaling(Scaling.fit)
				end,
				Styles.togglet,
				function()
					selected = planet
				end
			)
			:size(if Vars.mobile then 220 else 320)
			:group(group)
	end

	diag.cont:row()
	diag.cont
		:label(function(): string
			return if selected == nil then "@campaign.none" else "@campaign." .. selected.name
		end)
		:labelAlign(Align.center)
		:style(Styles.outlineLabel)
		:width(440)
		:wrap()
		:colspan(2)

	diag.buttons
		:button("@ok", Icon.ok, function()
			self.state.planet = selected
			self:lookAt(selected:getStartSector())
			self:selectSector(selected:getStartSector())
			Core.settings:put("campaignselect", true)
			diag:hide()
		end)
		:size(300, 64)
		:disabledBoolf(function(_b: any): boolean
			return selected == nil
		end)

	Core.app:post(function()
		diag:show()
	end)
end

-- Says that a save's sectors aren't where they were.
local function tellRemaps()
	local diag: any = BaseDialog.new("@campaign.rework.title")
	diag.cont:add("@campaign.rework.serpulo"):labelAlign(Align.center):growX():wrap():maxWidth(500)
	diag.buttons
		:button("@ok", Icon.ok, function()
			diag:hide()
		end)
		:size(280, 64)

	Core.app:post(function()
		diag:show()
	end)
end

function PlanetDialog.construct(self: any)
	BaseDialog.construct(self, "", Styles.fullDialog)

	self.buffer = FrameBuffer.new(2, 2)
	self.loadouts = (require :: any)("./LaunchLoadoutDialog").new()
	self.planets = Vars.renderer.planets

	self.state = PlanetParams.new()
	self.zoom = 1
	self.selected, self.hoveredField, self.launchSector = nil, nil, nil
	-- Must not be nil in planet launch mode.
	self.launchCandidates = nil
	self.mode = look
	self.launching = false
	self.listener = function(_s: any) end

	self.newPresets = Seq.new()
	self.presetShow = 0
	self.showed = false
	self.sectorsShown = false
	self.searchText = ""

	self.sectorTop, self.notifs, self.expandTable = Table.new(), Table.new(), Table.new()
	self.hoverLabel = Label.new("")

	self.mainView = nil
	self.selectDialog = SectorSelectDialog.new()

	local state = self.state
	state.renderer = self
	state.drawUi = true

	self.shouldPause = true
	state.planet = Vars.content:getByName(ContentType.planet, Core.settings:getString("lastplanet", "serpulo"))
	if state.planet == nil then
		state.planet = (Planets :: any).serpulo
	end

	self:clampZoom()

	local keys: any = InputListener.new()
	function keys.keyDown(_: any, event: any, key: any): boolean
		if
			event.targetActor == self
			and (key == KeyCode.escape or key == KeyCode.back or key == Binding.planetMap.value.key)
		then
			if self:showing() and self.newPresets.size > 1 then
				-- clear all except first, which is the last sector.
				self.newPresets:truncate(1)
			elseif self.selected ~= nil then
				self:selectSector(nil)
			else
				Core.app:post(function()
					self:hide()
				end)
			end
			return true
		end
		return false
	end
	self:addListener(keys)

	self.hoverLabel:setStyle(Styles.outlineLabel)
	self.hoverLabel:setAlignment(Align.center)

	self:rebuildButtons()

	self:onResize(function()
		self:rebuildButtons()
	end)

	self:dragged(function(cx: number, cy: number)
		-- no multitouch drag
		if Core.input:getTouches() > 1 then
			return
		end

		if self:showing() and self.newPresets:peek() ~= state.planet:getLastSector() then
			return
		end

		self.newPresets:clear()

		local pos = state.camPos

		local upV = pos:angle(Vec3.Y)
		local xscale, yscale = 9, 10
		local margin = 1

		-- scale X speed depending on polar coordinate
		local speed = f32(1 - f32(math.abs(f32(upV - 90)) / 90))

		pos:rotate(state.camUp, f32(f32(cx / xscale) * speed))

		-- prevent user from scrolling all the way up and glitching it out
		local amount = f32(cy / yscale)
		amount = f32(Mathf.clamp(f32(upV + amount), margin, 180 - margin) - upV)

		pos:rotate(Tmp.v31:set(state.camUp):rotate(state.camDir, 90), amount)
	end)

	local scroll: any = InputListener.new()
	function scroll.scrolled(_: any, event: any, _x: number, _y: number, _amountX: number, amountY: number): boolean
		if event.targetActor == self then
			self.zoom = Mathf.clamp(f32(self.zoom + f32(amountY / 10)), state.planet.minZoom, state.planet.maxZoom)
		end
		return true
	end
	self:addListener(scroll)

	local lastZoom = -1
	local gestures: any = ElementGestureListener.new()
	function gestures.zoom(_: any, _event: any, initialDistance: number, distance: number)
		if lastZoom < 0 then
			lastZoom = self.zoom
		end

		self.zoom =
			Mathf.clamp(f32(f32(initialDistance / distance) * lastZoom), state.planet.minZoom, state.planet.maxZoom)
	end
	function gestures.touchUp(_: any, _event: any, _x: number, _y: number, _pointer: number, _button: any)
		lastZoom = self.zoom
	end
	function gestures.tap(_: any, _event: any, x: number, y: number, _count: number, _button: any)
		local hovered = self:getHoverPlanet(x, y)
		if hovered ~= nil then
			local hit = Core.scene:hit(x, y, true)
			if hit == self.mainView then
				self:viewPlanet(hovered, false)
			end
		end
	end
	self:addCaptureListener(gestures)

	self:shown(function()
		-- What was kept is of when it was open before.
		rawset(self, "sectorsHeld", nil)
		rawset(self, "iconsHeld", nil)
		rawset(self, "nextHeld", nil)
		rawset(self, "arcsHeld", nil)
		self:setup()
	end)

	-- show selection of Erekir/Serpulo campaign if the user has no bases, and hasn't selected yet (essentially a "have they
	-- played campaign before" check). A server's campaign has the planets its place chose.
	self:shown(function()
		if OwnedCampaign.ask ~= nil then
			return
		end
		if
			not Core.settings:getBool("campaignselect")
			and not Vars.content:planets():containsBoolf(function(p: any): boolean
				return p.sectors:containsBoolf(hasBase)
			end)
		then
			selectCampaign(self)
		elseif Vars.hadSerpuloRemaps and Core.settings:getBoolOnce("serpulo-remaps-notice") then
			tellRemaps()
		end
	end)

	self.planetTextures = {}
	for i, name in { "sprites/planets/serpulo.png", "sprites/planets/erekir.png" } do
		local parameter: any = TextureLoader.TextureParameter.new()
		parameter.minFilter = Texture.TextureFilter.linear
		parameter.magFilter = Texture.TextureFilter.linear
		Core.assets:load(name, Texture, parameter).loaded = function(t: any)
			self.planetTextures[i] = t
		end
		Core.assets:finishLoadingAsset(name)
	end
end

function PlanetDialog.new(): PlanetDialog
	local self = setmetatable({}, PlanetDialog)
	PlanetDialog.construct(self)
	return self
end

-- show with no limitations, just as a map.
function PlanetDialog.show(self: PlanetDialog): any
	local state = self.state
	if OwnedCampaign.isGuest() then
		Vars.ui:showInfo("@map.multiplayer")
		return self
	end
	if OwnedCampaign.ask ~= nil then
		-- What the sector that is played makes, and since when, is known only to the server.
		OwnedCampaign.ask({ type = "lookAtMap" })
	end

	-- view current planet by default
	if Vars.state.rules.sector ~= nil then
		state.planet = Vars.state.rules.sector.planet
		Core.settings:put("lastplanet", state.planet.name)
	end

	if not self:selectable(state.planet) then
		state.planet = (Planets :: any).serpulo
	end

	self:rebuildButtons()
	self.mode = look
	state.otherCamPos = nil
	self.selected, self.hoveredField, self.launchSector = nil, nil, nil
	self.launching = false

	self.zoom = 1
	state.zoom = 1
	state.uiAlpha = 0
	self.launchSector = if Vars.state.gameOver then nil else Vars.state:getSector()
	self.presetShow = 0
	self.showed = false
	self.listener = function(_s: any) end

	local newPresets = self.newPresets
	newPresets:clear()

	-- announce new presets
	for _, preset in Vars.content:sectors() do
		if
			preset:isUnlocked()
			and preset.sector.preset == preset
			and not preset.alwaysUnlocked
			and not preset.sector.info.shown
			and preset.requireUnlock
			and not preset.sector:hasBase()
			and preset.planet == state.planet
		then
			newPresets:add(preset.sector)
			preset.sector.info.shown = true
			preset.sector:saveInfo()
		end
	end

	if newPresets:any() then
		newPresets:add(state.planet:getLastSector())
	end

	newPresets:reverse()
	self:updateSelected()

	if state.planet:getLastSector() ~= nil then
		self:lookAt(state.planet:getLastSector())
	end

	return BaseDialog.show(self)
end

-- Package-private.
function PlanetDialog.rebuildButtons(self: PlanetDialog)
	local buttons = self.buttons
	buttons:clearChildren()

	buttons:bottom()

	if Core.graphics:isPortrait() then
		buttons:add(self.sectorTop):colspan(2):fillX():row()
		self:addBack()
		self:addTech()
	else
		self:addBack()
		buttons:add():growX()
		buttons:add(self.sectorTop):minWidth(230)
		buttons:add():growX()
		self:addTech()
	end
end

-- Package-private.
function PlanetDialog.addBack(self: PlanetDialog)
	self.buttons
		:button("@back", Icon.left, function()
			self:hide()
		end)
		:size(200, 54)
		:pad(2)
		:bottom()
end

-- Package-private.
function PlanetDialog.addTech(self: PlanetDialog)
	self.buttons
		:button("@techtree", Icon.tree, function()
			Vars.ui.research:show()
		end)
		:size(200, 54)
		:visibleBoolp(function(): boolean
			return self.mode == look
		end)
		:pad(2)
		:bottom()
end

function PlanetDialog.showOverview(_self: PlanetDialog)
	-- TODO implement later if necessary
	local dialog: any = BaseDialog.new("@overview")
	dialog:addCloseButton()

	dialog:add("@sectors.captured")
end

-- launchCandidates: the planets to choose from, or nil for the sector's planet's own.
-- TODO not fully implemented, cutscene needed
function PlanetDialog.showPlanetLaunch(self: PlanetDialog, sector: any, launchCandidates: any?, listener: (any) -> ())
	local state = self.state
	self.selected = nil
	self.hoveredField = nil
	self.launching = false
	self.listener = listener
	self.launchCandidates = if launchCandidates == nil then sector.planet.launchCandidates else launchCandidates
	self.launchSector = sector

	-- automatically select next planets;
	if self.launchCandidates.size == 1 then
		state.planet = self.launchCandidates:first()
		state.otherCamPos = sector.planet.position
		state.otherCamAlpha = 0

		-- unlock and highlight sector
		local destSec = state.planet.sectors:get(state.planet.startSector)
		local preset = destSec.preset
		if preset ~= nil then
			preset:unlock()
		end
		self.selected = destSec
	end

	-- TODO pan over to correct planet

	-- update view to sector
	self.zoom = 1
	state.zoom = 1
	state.uiAlpha = 0

	self.mode = planetLaunch

	self:updateSelected()
	self:rebuildExpand()

	if self.sectorTop ~= nil then
		self.sectorTop.color.a = 0
	end

	BaseDialog.show(self)
end

function PlanetDialog.showSelect(self: PlanetDialog, sector: any, listener: (any) -> ())
	local state = self.state
	self.selected = nil
	self.hoveredField = nil
	self.launching = false
	self.listener = listener

	-- update view to sector
	self:lookAt(sector)
	self.zoom = 1
	state.zoom = 1
	state.uiAlpha = 0
	state.otherCamPos = nil
	self.launchSector = sector

	self.mode = select_

	BaseDialog.show(self)
end

-- lookAt(sector), or lookAt(sector, alpha), which turns the camera a part of the way.
function PlanetDialog.lookAt(self: PlanetDialog, sector: any, alpha: number?)
	local state = self.state
	if alpha ~= nil then
		local len = state.camPos:len()
		state.camPos:slerp(sector.planet:lookAt(sector, Tmp.v33):setLength(len), alpha)
		return
	end

	if sector.tile == Ptile.empty then
		return
	end

	-- TODO should this even set `state.planet`? the other lookAt() doesn't, so...
	state.planet = sector.planet
	sector.planet:lookAt(sector, state.camPos)

	self:clampZoom()
end

-- Package-private.
function PlanetDialog.clampZoom(self: PlanetDialog)
	local planet = self.state.planet
	self.zoom = Mathf.clamp(self.zoom, planet.minZoom, planet.maxZoom)
end

-- Package-private.
function PlanetDialog.canSelect(self: PlanetDialog, sector: any): boolean
	local mode, preset, generator = self.mode, sector.preset, sector.planet.generator
	if mode == select_ then
		return sector:hasBase() and self.launchSector ~= nil and sector.planet == self.launchSector.planet
	end

	-- sectors with addStartingItems = true can't be landed on, as they override the core and items of the interplanetary
	-- accelerator
	-- at the moment, this is only true of Ground Zero in vanilla
	-- TODO: maybe relax these restrictions and add better support for these sorts of "tutorial" starting sectors later
	if mode == planetLaunch and (sector:hasBase() or (preset ~= nil and preset.addStartingItems)) then
		return false
	end

	if generator == nil then
		return false
	end

	if sector:isShielded() then
		return false
	end

	if sector:hasBase() or sector.id == sector.planet.startSector then
		return true
	end

	-- preset sectors can only be selected once unlocked
	if preset ~= nil and preset.requireUnlock then
		local node = preset.techNode
		return preset:isUnlocked()
			or node == nil
			or node.parent == nil
			or (
				node.parent.content:isUnlocked()
				and (not (SectorPreset :: any).instanceOf(node.parent.content) or node.parent.content.sector:hasBase())
			)
	end

	return if mode == planetLaunch then generator:allowAcceleratorLanding(sector) else generator:allowLanding(sector)
end

-- Package-private. The sector a launch to this one would come from, or nil.
function PlanetDialog.findLauncher(self: PlanetDialog, to: any): any?
	local launchSector = self.launchSector
	if self.mode == planetLaunch or to.planet.generator == nil then
		return launchSector
	end

	local actualLaunchSector = if launchSector ~= nil and launchSector.planet == to.planet then launchSector else nil

	local candidate = to.planet.generator:findLaunchCandidate(to, actualLaunchSector)
	return if candidate == nil
			and actualLaunchSector ~= nil
			and (self.mode == planetLaunch or not actualLaunchSector:isAttacked())
		then actualLaunchSector
		else candidate
end

-- Package-private.
function PlanetDialog.showing(self: PlanetDialog): boolean
	return self.newPresets:any()
end

-- What a sector is marked with, or nil.
local function sectorColor(sec: any): any?
	local preset = sec.preset
	if sec:hasBase() then
		return Tmp.c2:set(Team.sharded.color):lerp(Team.crux.color, if sec:hasEnemyBase() then 0.5 else 0)
	elseif preset ~= nil and preset.requireUnlock then
		return if preset:isUnlocked()
			then Tmp.c2:set(Team.derelict.color):lerp(Color.white, Mathf.absin(Time.time, 10, 1))
			else Color.gray
	end
	return if sec:hasEnemyBase() then Team.crux.color else nil
end

-- What was kept under a name (stands), or a new table for it if that is of something else, and the first and the last of the planet's sectors, from
-- 1, that are to be looked at in this frame: all of them for a new one, and if one was found to be another way (again).
local function holds(self: any, name: string, planet: any): (any?, number, number)
	local stands, count = PlanetDialog.stands, planet.sectors.size
	if stands <= 0 then
		rawset(self, name, nil)
		return nil, 1, count
	end
	local state, held = self.state, rawget(self, name)
	if
		held == nil
		or held.again
		or held.stands ~= stands
		or held.planet ~= planet
		or held.selected ~= self.selected
		or held.mode ~= self.mode
		or held.launchSector ~= self.launchSector
		or held.alpha ~= state.uiAlpha
	then
		held = {
			stands = stands,
			left = stands - 1,
			planet = planet,
			selected = self.selected,
			mode = self.mode,
			launchSector = self.launchSector,
			alpha = state.uiAlpha,
			again = stands == 1,
			what = nil,
		}
		rawset(self, name, held)
		return held, 1, count
	end
	-- One frame less than it is kept for: the last shows what was found.
	local turns = stands - 1
	if held.left <= 0 then
		held.left = turns
	end
	local turn = turns - held.left
	held.left -= 1
	return held, count * turn // turns + 1, count * (turn + 1) // turns
end

-- Those of a planet's sectors that are something, in their order, by what was kept under a name. Nil if nothing is to be kept.
local function those(self: any, name: string, planet: any, are: (sec: any) -> boolean): { any }?
	local held, from, to = holds(self, name, planet)
	if held == nil then
		return nil
	end
	local sectors = planet.sectors.items
	if held.what == nil then
		held.what, held.is = {}, {}
		for i = from, to do
			held.is[i] = are(sectors[i])
			if held.is[i] then
				table.insert(held.what, sectors[i])
			end
		end
	else
		for i = from, to do
			held.again = held.again or held.is[i] ~= are(sectors[i])
		end
	end
	return held.what
end

-- What a sector that isn't chosen looks like.
local function markSector(self: PlanetDialog, sec: any)
	local state, planets = self.state, self.planets
	if self:canSelect(sec) or sec:unlocked() or PlanetDialog.debugSelect then
		local color = sectorColor(sec)

		if color ~= nil then
			local destColor = Tmp.c1:set(color):mul(f32(0.8)):aFloat(state.uiAlpha)
			if not sec:isCaptured() and sec.preset ~= nil and sec.preset.showHidden then
				planets:drawSpecialSelection(sec, destColor, f32(0.026), f32(-0.001))
			else
				planets:drawSelection(sec, destColor, f32(0.026), f32(-0.001))
			end
		end
	else
		planets:fill(sec, Tmp.c1:set(shadowColor):mul(1, 1, 1, state.uiAlpha), f32(-0.001))
	end
end

-- Whether a sector's color may change in each frame (sectorColor).
local function pulses(sec: any): boolean
	local preset = sec.preset
	return preset ~= nil and preset.requireUnlock and not sec:hasBase() and preset:isUnlocked()
end

-- Looks at some of a planet's sectors for what is kept: all of them for a new one, which has its marks and those that pulse then.
local function watch(self: PlanetDialog, planet: any, held: any, from: number, to: number)
	local planets, selected, sectors = self.planets, self.selected, planet.sectors.items
	local seen, new = self.state.uiAlpha > f32(0.01), held.what == nil
	if new then
		-- first: by sector, from 1, how many marks those before it have. pulse: whether it pulses.
		held.pulsing, held.pulse, held.first, held.probe = {}, {}, {}, PlanetMarks.new()
	end
	local marked, probe = planets.marked, held.probe
	local what, first = held.what, held.first
	probe.count = 0
	planets.marked = probe
	for i = from, to do
		local sec = sectors[i]
		local shows = seen and sec ~= selected
		local moves = shows and pulses(sec)
		if new then
			held.pulse[i], first[i] = moves, probe.count
			if moves then
				table.insert(held.pulsing, sec)
			end
		else
			probe.count = 0
		end
		if shows and not moves then
			markSector(self, sec)
		end
		if new then
			continue
		end
		local much, base = probe.count * PlanetMarks.STRIDE, first[i] * PlanetMarks.STRIDE
		if held.pulse[i] ~= moves or (first[i + 1] - first[i]) * PlanetMarks.STRIDE ~= much then
			held.again = true
		end
		for n = 1, much do
			if what[base + n] ~= probe.list[n] then
				held.again = true
				break
			end
		end
	end
	planets.marked = marked
	if new then
		first[planet.sectors.size + 1] = probe.count
		held.what = probe:keep()
	end
end

function PlanetDialog.renderSectors(self: PlanetDialog, planet: any)
	local state, planets, selected, hovered = self.state, self.planets, self.selected, self.hoveredField

	-- What all but the chosen one look like: kept for some frames, for a host that has them come by name, but for those that pulse.
	local marked = planets.marked
	local held, from, to = nil, 0, 0
	if marked ~= nil and marked.count == 0 then
		held, from, to = holds(self, "sectorsHeld", planet)
	end
	if held ~= nil then
		watch(self, planet, held, from, to)
		marked:take(held.what)
		for _, sec in held.pulsing do
			markSector(self, sec)
		end
	elseif state.uiAlpha > f32(0.01) then
		for _, sec in planet.sectors do
			if sec ~= selected then
				markSector(self, sec)
			end
		end
	end

	local current = Vars.state:getSector()
	if current ~= nil and current:isBeingPlayed() and current.planet == state.planet then
		planets:fill(current, hoverColor:write(Tmp.c1):mulA(state.uiAlpha), f32(-0.001))
	end

	-- The port's: where the owner of a campaign on a server can go next.
	if OwnedCampaign.ask ~= nil and self.mode == look and state.uiAlpha > f32(0.01) then
		local function isNext(sec: any): boolean
			return OwnedCampaign.isNext(sec) and self:canSelect(sec)
		end
		local nexts = if marked ~= nil then those(self, "nextHeld", planet, isNext) else nil
		for _, sec in nexts or planet.sectors do
			if sec ~= selected and sec ~= hovered and isNext(sec) then
				local alpha = f32(state.uiAlpha * f32(0.4 + Mathf.absin(Time.globalTime, 10, f32(0.6))))
				planets:drawSelection(sec, alpha)
				planets:drawBorders(sec, borderColor, alpha)
			end
		end
	end

	-- draw hover border
	if hovered ~= nil then
		planets:fill(hovered, hoverColor:write(Tmp.c1):mulA(state.uiAlpha), f32(-0.003))
		planets:drawBorders(hovered, borderColor, state.uiAlpha)
	end

	-- draw selected borders
	if selected ~= nil then
		planets:drawSelection(selected, state.uiAlpha)
		planets:drawBorders(selected, borderColor, state.uiAlpha)
	end

	planets.batch:flush(Gl.triangles)
end

function PlanetDialog.renderOverProjections(self: PlanetDialog, planet: any)
	local state, planets, selected, hovered = self.state, self.planets, self.selected, self.hoveredField
	local uiAlpha = state.uiAlpha
	local hoverOrSelect = if hovered ~= nil then hovered else selected
	local launchFrom = if hoverOrSelect ~= nil and not hoverOrSelect:hasBase()
		then self:findLauncher(hoverOrSelect)
		else nil

	if
		hoverOrSelect ~= nil
		and not hoverOrSelect:hasBase()
		and launchFrom ~= nil
		and hoverOrSelect ~= launchFrom
		and self:canSelect(hoverOrSelect)
	then
		planets:drawArcLine(planet, launchFrom.tile.v, hoverOrSelect.tile.v)
	end

	if self.mode == planetLaunch and self.launchSector ~= nil and selected ~= nil and hovered == nil then
		planets:drawArcLine(planet, self.launchSector.tile.v, selected.tile.v)
	end

	if uiAlpha <= f32(0.001) then
		return
	end
	local held = if PlanetRenderer.marks
		then those(self, "arcsHeld", planet, function(sec: any): boolean
			return sec.shieldTarget ~= nil or sec:hasBase()
		end)
		else nil
	for _, sec in held or planet.sectors do
		-- draw shield arc
		local target = sec.shieldTarget
		if
			target ~= nil
			and not sec:isCaptured()
			and not target:isCaptured()
			and (planet.generator:allowLanding(sec) or planet.generator:allowLanding(target))
		then
			planets:drawArcLine(
				planet,
				sec.tile.v,
				target.tile.v,
				Team.crux.color:write(Tmp.c2):aFloat(uiAlpha),
				Tmp.c3:set(Tmp.c2):mulA(0.5),
				f32(0.3),
				110,
				25,
				f32(0.006)
			)
		end

		if not sec:hasBase() then
			continue
		end

		-- draw vulnerable sector attack arc
		if planet.campaignRules.sectorInvasion then
			for _, enemy in sec:near() do
				if threatens(enemy) then
					planets:drawArcLine(
						planet,
						enemy.tile.v,
						sec.tile.v,
						Team.crux.color:write(Tmp.c2):aFloat(uiAlpha),
						Color.clear,
						f32(0.24),
						110,
						25,
						f32(0.005)
					)
				end
			end
		end

		if selected ~= nil and selected ~= sec and selected:hasBase() then
			-- imports
			if sec.info.destination == selected and sec.info:anyExports() then
				planets:drawArc(
					planet,
					sec.tile.v,
					selected.tile.v,
					Color.gray:write(Tmp.c2):aFloat(uiAlpha),
					Pal.accent:write(Tmp.c3):aFloat(uiAlpha),
					f32(0.4),
					90,
					25
				)
			end
			-- exports
			if selected.info.destination == sec and selected.info:anyExports() then
				planets:drawArc(
					planet,
					selected.tile.v,
					sec.tile.v,
					Pal.place:write(Tmp.c2):aFloat(uiAlpha),
					Pal.accent:write(Tmp.c3):aFloat(uiAlpha),
					f32(0.4),
					90,
					25
				)
			end
		end
	end
end

-- The icon that is drawn on a sector the pointer isn't on, or nil. preficon: the sector's own.
local function projectedIcon(self: any, sec: any, preficon: any): any?
	local preset = sec.preset
	if sec:isAttacked() then
		return Fonts.getLargeIcon("warning")
	end
	if preset ~= nil then
		local found = preset.requireUnlock and preset:isUnlocked()
		-- What Java writes as a second condition here, for the terrain's icon, always holds.
		if not sec:hasBase() and (found or (preset.showHidden and self.mode == planetLaunch)) and preficon == nil then
			return preset.uiIcon
		end
		local node = preset.techNode
		if
			preset.requireUnlock
			and preset:locked()
			and node ~= nil
			and (node.parent == nil or not node.parent.content:locked())
		then
			return Fonts.getLargeIcon("lock")
		end
	end
	return preficon
end

function PlanetDialog.renderProjections(self: PlanetDialog, planet: any)
	local state, planets, hovered = self.state, self.planets, self.hoveredField
	local iw = 64 / 4

	local held = if PlanetRenderer.marks and not PlanetDialog.debugShowNumbers
		then those(self, "iconsHeld", planet, function(sec: any): boolean
			return projectedIcon(self, sec, sec:icon()) ~= nil
		end)
		else nil
	for _, sec in held or planet.sectors do
		if sec ~= hovered then
			local preficon = sec:icon()
			local icon = projectedIcon(self, sec, preficon)
			local color = if sec:isAttacked() then Team.sharded.color else Color.white

			if icon ~= nil then
				planets:drawPlane(sec, function()
					-- use white for content icons
					Draw.color(
						if preficon == icon and sec.info.contentIcon ~= nil then Color.white else color,
						state.uiAlpha
					)
					Draw.rect(icon, 0, 0, iw, f32(iw * icon.height / icon.width))
				end)
			end
		end

		if PlanetDialog.debugShowNumbers and (sec:hasEnemyBase() or sec.preset ~= nil) then
			planets:drawPlane(sec, function()
				local font = Fonts.outline
				font:getData():setScale(0.5)
				font:setColor(if sec.preset == nil then Color.scarlet else Color.white)

				font:draw(tostring(sec.id), 0, 0, Align.center)
				font:setColor(Color.white)
				font:getData():setScale(1)
			end)
		end
	end

	Draw.reset()

	if hovered ~= nil and state.uiAlpha > f32(0.01) then
		planets:drawPlane(hovered, function()
			Draw.color(if hovered:isAttacked() then Pal.remove else Color.white, Pal.accent, Mathf.absin(5, 1))
			Draw.alpha(state.uiAlpha)

			local generator = hovered.planet.generator
			local icon = if hovered:locked()
					and not self:canSelect(hovered)
					and generator ~= nil
				then generator:getLockedIcon(hovered)
				elseif hovered:isAttacked() then Fonts.getLargeIcon("warning")
				else hovered:icon()

			if icon ~= nil then
				Draw.rect(icon, 0, 0, iw, f32(iw * icon.height / icon.width))
			end

			Draw.reset()
		end)
	end

	Draw.reset()
end

-- Package-private. Whether a player can look at this planet.
function PlanetDialog.selectable(self: PlanetDialog, planet: any): boolean
	if planet.removed then
		return false
	end
	if self.mode == select_ then
		return planet == self.state.planet
	end
	if self.mode == planetLaunch then
		return self.launchSector ~= nil
			and (
				self.launchCandidates:contains(planet)
				or (planet == self.launchSector.planet and planet.allowSelfSectorLaunch)
			)
	end
	return (planet.alwaysUnlocked and planet:isLandable()) and OwnedCampaign.hasPlanet(planet)
		or planet.sectors:containsBoolf(hasBase)
		or PlanetDialog.debugSelect
end

-- For debugging: writes which sectors are the enemy's, and where the presets are, to the planet's file.
local function savePlanet(planet: any)
	local ok, thrown = pcall(function()
		local data = (Planet :: any).PlanetData.new()
		local attack = IntSeq.new()
		for _, sector in planet.sectors do
			local preset = sector.preset
			if (preset == nil or not preset.requireUnlock) and sector.generateEnemyBase then
				attack:add(sector.id)
			end

			if preset ~= nil and preset.requireUnlock then
				data.presets:put(preset.name, sector.id)
			end
		end
		Log.info(
			"Saving sectors for @: @ presets, @ procedural attack sectors",
			{ planet.name, data.presets.size, attack.size } :: { any }
		)
		data.attackSectors = attack:toArray()
		Core.files:localString("planets/" .. planet.name .. ".json"):writeString(JsonIO.write(data))

		Vars.ui:showInfoFade("@editor.saved")
	end)
	if not ok then
		Log.errThrowable(Throwable.of(thrown))
	end
end

-- The planets themselves, behind everything else, which a player taps.
local function newMainView(self: any): any
	local view: any = Element.new()

	-- add listener to the background rect, so it doesn't get unnecessary touch input
	local listener: any = ElementGestureListener.new()
	function listener.tap(_: any, _event: any, _x: number, _y: number, count: number, button: any)
		if self:showing() or button ~= KeyCode.mouseLeft then
			return
		end

		local hovered = self.hoveredField
		if hovered ~= nil and self.selected == hovered and count == 2 and self:canPlaySector(hovered) then
			self:playSelected()
		end

		hovered = self.hoveredField
		if hovered ~= nil and (self:canSelect(hovered) or PlanetDialog.debugSelect) then
			self.selected = hovered
		end

		if self.selected ~= nil then
			self:updateSelected()
		end
	end
	function listener.touchDown(this: any, event: any, x: number, y: number, pointer: number, button: any)
		ElementGestureListener.touchDown(this, event, x, y, pointer, button)

		local hovered = self.hoveredField

		if PlanetDialog.debugSectorAttackEdit and hovered ~= nil and button == KeyCode.mouseRight then
			if Core.input:shift() then
				hovered.generateEnemyBase = not hovered.generateEnemyBase
			else
				self.selectDialog:showPlanet(self.state.planet, function(result: any)
					for _, other in self.state.planet.sectors do
						if other.preset == result then
							other.preset = nil
						end
					end
					hovered.preset = result
				end)
			end
		end
	end
	view:addListener(listener)

	function view.act(this: any, delta: number)
		local scene, input = Core.scene, Core.input
		if
			scene:getDialog() == self
			and (
				scene:getHoverElement() == nil
				or not scene:getHoverElement():isDescendantOfBoolf(function(e: any): boolean
					return Obj.instanceOf(e, ScrollPane)
				end)
			)
		then
			scene:setScrollFocus(self)

			if PlanetDialog.debugSectorAttackEdit then
				local timeShift = if input:keyDown(KeyCode.rightBracket)
					then 1
					elseif input:keyDown(KeyCode.leftBracket) then -1
					else 0
				if timeShift ~= 0 then
					Vars.universe:setSeconds(f32(Vars.universe:secondsf() + f32(f32(timeShift * Time.delta) * 2.5)))
				end

				if input:keyTap(KeyCode.r) then
					self.state.planet:reloadMeshAsync()
				end
			end

			if PlanetDialog.debugSectorAttackEdit and input:ctrl() and input:keyTap(KeyCode.s) then
				savePlanet(self.state.planet)
			end
		end

		Element.act(this, delta)
	end

	function view.draw(_: any)
		self.planets:render(self.state)
	end
	return view
end

-- Which planets a player can look at, by their stars.
local function planetChoices(self: any, t: any)
	local state = self.state
	t:top():left()
	local pane = ScrollPane.new(nil, Styles.smallPane)
	t:add(pane):colspan(2):row()
	t:button("@campaign.difficulty", Icon.bookSmall, function()
		Vars.ui.campaignRules:showPlanet(state.planet)
	end)
		:margin(12)
		:size(208, 40)
		:padTop(12)
		:visibleBoolp(function(): boolean
			return state.planet.allowCampaignRules and self.mode ~= planetLaunch
		end)
		:row()
	-- padding for close button
	t:add():height(64)
	local starsTable: any = Table.new(Styles.black)
	pane:setWidget(starsTable)
	pane:setScrollingDisabled(true, false)

	local all = Vars.content:planets()
	local starCount = 0
	for _, star in all do
		if
			star.solarSystem ~= star
			or not all:containsBoolf(function(p: any): boolean
				return p.solarSystem == star and self:selectable(p)
			end)
		then
			continue
		end

		starCount += 1
		if starCount > 1 then
			starsTable:add(star.localizedName):padLeft(10):padBottom(10):padTop(10):left():width(190):row()
		end
		local planetTable: any = Table.new()
		-- less padding
		planetTable:margin(4)
		starsTable:add(planetTable):left():row()
		for _, planet in all do
			if planet.solarSystem == star and self:selectable(planet) then
				local icons = Icon.icons
				local planetButton = planetTable
					:button(
						planet.localizedName,
						icons:get(planet.icon .. "Small", icons:get(planet.icon, Icon.commandRallySmall)),
						Styles.flatTogglet,
						function()
							self:viewPlanet(planet, false)
						end
					)
					:width(200)
					:height(40)
					:update(function(bb: any)
						bb:setChecked(state.planet == planet)
					end)
					:with(function(w: any)
						w:marginLeft(10)
					end)
					:get()
				planetButton:getChildren():get(1):setColor(planet.iconColor)
				planetButton:setColor(planet.iconColor)
				planetTable:background(Tex.pane):row()
			end
		end
	end
end

-- Package-private.
function PlanetDialog.setup(self: PlanetDialog)
	self.searchText = ""
	self.zoom = 1
	self.state.zoom = 1
	self.state.uiAlpha = 1
	Vars.ui.minimapfrag:hide()

	self:clearChildren()

	self:margin(0)

	self.mainView = newMainView(self)

	-- info text
	local info = Table.new(nil, function(t: any)
		t.touchableField = Touchable.disabled
		t:top()
		t:label(function(): string
			return if self.mode == select_
				then "@sectors.select"
				elseif self.mode == planetLaunch then "@sectors.launchselect"
				else ""
		end)
			:style(Styles.outlineLabel)
			:color(Pal.accent)
	end)

	-- planet selection
	local choices: any = Table.new(nil, function(t: any)
		planetChoices(self, t)
	end)
	choices:visible(function(): boolean
		return self.mode ~= select_
	end)

	self:stack({
		self.mainView,
		info,
		self.buttons,
		choices,
		Table.new(nil, function(c: any)
			self.expandTable = c
		end),
	}):grow()
	self:rebuildExpand()
end

-- Package-private.
function PlanetDialog.rebuildExpand(self: PlanetDialog)
	local c = self.expandTable
	local sectors = self.state.planet.sectors
	c:clear()
	c:visible(function(): boolean
		return not (Core.graphics:isPortrait() and Vars.mobile) and self.mode ~= planetLaunch
	end)
	if not sectors:containsBoolf(hasBase) then
		return
	end
	local attacked = sectors:count(isAttacked)

	-- sector notifications & search
	c:top():right()
	c:defaults():width(290)

	local bundle = Core.bundle
	c:button(
		bundle:get("sectorlist")
			.. (
				if attacked == 0
					then ""
					else "\n[red]⚠[lightgray] " .. bundle:format(
						"sectorlist.attacked",
						{ "[red]" .. attacked .. "[]" }
					)
			),
		Icon.downOpen,
		Styles.squareTogglet,
		function()
			self.sectorsShown = not self.sectorsShown
		end
	)
		:height(60)
		:checkedBoolf(function(b: any): boolean
			local image = b:getCells():first():get()
			image:setDrawable(if self.sectorsShown then Icon.upOpen else Icon.downOpen)
			return self.sectorsShown
		end)
		:with(function(t: any)
			t:left():margin(7)
		end)
		:with(function(t: any)
			t:getLabelCell():grow():left()
		end)
		:row()

	c:collapserCons(
		function(t: any)
			t:background(Styles.black8)

			self.notifs = t
			self:rebuildList()
		end,
		false,
		function(): boolean
			return self.sectorsShown
		end
	)
		:padBottom(64)
		:row()
end

-- A sector's button in the list.
local function listSector(self: any, con: any, sec: any)
	con:buttonCons(
		function(t: any)
			t:marginRight(10)
			t:left()
			t:defaults():growX()

			t:tableCons(function(head: any)
				head:left():defaults()

				if sec:isAttacked() then
					head:image(Icon.warningSmall)
						:update(function(i: any)
							i.color:set(Pal.accent):lerp(Pal.remove, Mathf.absin(Time.globalTime, 9, 1))
						end)
						:padRight(4)
				elseif sec.preset ~= nil and sec.preset.requireUnlock then
					head:image(sec.preset.uiIcon):size(iconSmall):padRight(4)
				end

				local ic = sec:iconChar()

				head:add((if ic == nil then "" else ic .. " ") .. sec:name()):growX():wrap(true)
			end)
				:growX()
				:row()

			if sec:isAttacked() then
				self:addSurvivedInfo(sec, t, true)
			end
		end,
		Styles.underlineb,
		function()
			self:lookAt(sec)
			self.selected = sec
			self:updateSelected()
		end
	)
		:margin(8)
		:marginLeft(13)
		:marginBottom(6)
		:marginTop(6)
		:padBottom(3)
		:padTop(3)
		:growX()
		:checkedBoolf(function(_b: any): boolean
			return self.selected == sec
		end)
		:row()
end

local bySafety = Structs.comps(
	Structs.comparingBool(function(s: any): boolean
		return not s:isAttacked()
	end),
	Structs.comparingInt(function(s: any): number
		return if s.save == nil then 0 else -Num.int32(s.save.meta.timePlayed)
	end)
)

-- Package-private.
function PlanetDialog.rebuildList(self: PlanetDialog)
	local notifs = self.notifs
	if notifs == nil then
		return
	end

	notifs:clear()

	local all = self.state.planet.sectors:select(hasBase)
	all:sort(bySafety)

	notifs
		:paneCons(function(p: any)
			local readd: () -> ()

			p:tableCons(function(s: any)
				s:image(Icon.zoom):padRight(4)
				s:field(self.searchText, function(t: string)
					self.searchText = t
					readd()
				end)
					:growX()
					:height(50)
			end)
				:growX()
				:row()

			local con = p:table():growX():get()
			con.touchableField = Touchable.enabled

			readd = function()
				con:clearChildren()
				local text = JavaString.toLowerCase(self.searchText)
				for _, sec in all do
					if
						sec:hasBase()
						and (text == "" or string.find(JavaString.toLowerCase(sec:name()), text, 1, true) ~= nil)
					then
						listSector(self, con, sec)
					end
				end

				if con:getChildren():isEmpty() then
					con:add("@none.found"):pad(10)
				end
			end

			readd()
		end)
		:grow()
		:scrollX(false)
end

function PlanetDialog.getHoverPlanet(self: PlanetDialog, mouseX: number, mouseY: number): any?
	local hoverPlanet = nil
	local nearest = math.huge

	for _, planet in Vars.content:planets() do
		local r = self.planets.cam:getPickRay(mouseX, mouseY)

		-- get planet we're hovering over
		local intersect = planet:intersect(r, f32(outlineRad * planet.radius))

		if intersect ~= nil and self:selectable(planet) and intersect:dst(r.origin) < nearest then
			nearest = intersect:dst(r.origin)
			hoverPlanet = planet
		end
	end

	return hoverPlanet
end

function PlanetDialog.viewPlanet(self: PlanetDialog, planet: any, pan: boolean)
	local state = self.state
	if state.planet ~= planet then
		self.selected = nil
		if pan then
			state.otherCamPos = state.planet.position
			state.otherCamAlpha = 0
		end
		self.newPresets:clear()
		state.planet = planet

		self:clampZoom()

		self.selected = nil
		self:updateSelected()
		self:rebuildExpand()
		Core.settings:put("lastplanet", planet.name)
	end
end

function PlanetDialog.draw(self: PlanetDialog)
	local buffer = self.buffer
	local doBuffer = self.color.a < f32(0.99)

	if doBuffer then
		buffer:resize(Core.graphics:getWidth(), Core.graphics:getHeight())
		buffer:begin(Color.clear)
	end

	BaseDialog.draw(self)

	if doBuffer then
		buffer:end_()

		Draw.color(self.color)
		Draw.rect(Draw.wrap(buffer:getTexture()), f32(self.width / 2), f32(self.height / 2), self.width, -self.height)
		Draw.color()
	end
end

-- The name of the sector the pointer is on, or why it can't be chosen.
local function showHovered(self: any)
	local state, hovered, hoverLabel = self.state, self.hoveredField, self.hoverLabel
	self:addChild(hoverLabel)
	hoverLabel:toFront()
	hoverLabel.touchableField = Touchable.disabled
	hoverLabel.color.a = state.uiAlpha

	local pos = hovered.planet:project(hovered, self.planets.cam, Tmp.v31)
	hoverLabel:setPosition(f32(pos.x - Core.scene.marginLeft), f32(pos.y - Core.scene.marginBottom), Align.center)

	local tx = StringBuilder.new()
	if not self:canSelect(hovered) then
		if not (hovered.preset == nil and not hovered.planet.allowLaunchToNumbered) then
			if self.mode == planetLaunch then
				tx:append("[gray]"):append(char("cancel"))
			elseif hovered.planet.generator ~= nil and self.mode ~= select_ then
				hovered.planet.generator:getLockedText(hovered, tx)
			end
		end
	else
		tx:append("[accent][[ [white]"):append(hovered:name()):append("[accent] ]")
	end
	hoverLabel.text = tx:toString()
	hoverLabel:invalidateHierarchy()
end

function PlanetDialog.act(self: PlanetDialog, delta: number)
	BaseDialog.act(self, delta)

	local state, planets = self.state, self.planets
	local newPresets, sectorTop = self.newPresets, self.sectorTop

	-- update lerp
	if state.otherCamPos ~= nil then
		state.otherCamAlpha = Mathf.lerpDelta(state.otherCamAlpha, 1, f32(0.05))
		state.camPos:set(0, camLength, f32(0.1))

		if Mathf.equal(state.otherCamAlpha, 1, f32(0.01)) then
			-- TODO change zoom too
			state.camPos:set(
				Tmp.v31
					:set(state.otherCamPos)
					:slerp(state.planet.position, state.otherCamAlpha)
					:add(state.camPos)
					:sub(state.planet.position)
			)

			state.otherCamPos = nil
			-- announce new sector
			if not state.planet.sectors:isEmpty() then
				newPresets:add(state.planet.sectors:get(state.planet.startSector))
			end
		end
	end

	-- fade in sector dialog after panning
	if sectorTop ~= nil and state.otherCamPos == nil then
		sectorTop.color.a = Mathf.lerpDelta(sectorTop.color.a, 1, f32(0.1))
	end

	if self.hoveredField ~= nil and state.planet:hasGrid() then
		showHovered(self)
	else
		self.hoverLabel:remove()
	end

	if self.launching and self.selected ~= nil then
		self:lookAt(self.selected, f32(0.1))
	end

	if self:showing() then
		local to = newPresets:peek()

		self.presetShow = f32(self.presetShow + Time.delta)

		self:lookAt(to, f32(0.11))
		self.zoom = 0.75

		if self.presetShow >= 20 and not self.showed and newPresets.size > 1 then
			self.showed = true
			Vars.ui:announce(char("lockOpen") .. " [accent]" .. to:name(), 2)
		end

		if self.presetShow > PlanetDialog.sectorShowDuration then
			newPresets:pop()
			self.showed = false
			self.presetShow = 0
		end
	end

	if state.planet:hasGrid() then
		self.hoveredField = if Core.scene:getDialog() == self
			then state.planet:getSector(planets.cam:getMouseRay(), f32(outlineRad * state.planet.radius))
			else nil
	elseif state.planet:isLandable() then
		local wasNull = self.selected == nil
		-- always have the first sector selected.
		-- TODO better support for multiple sectors in gridless planets?
		self.selected = state.planet.sectors:first()
		self.hoveredField = self.selected

		-- autoshow
		if wasNull then
			self:updateSelected()
		end
	else
		self.selected = nil
		self.hoveredField = nil
	end

	state.zoom = Mathf.lerpDelta(state.zoom, self.zoom, f32(0.4))
	state.uiAlpha = Mathf.lerpDelta(state.uiAlpha, Mathf.num(state.zoom < f32(1.9)), f32(0.1))
end

-- Package-private. builder: adds what comes between the name and the items, if it's given.
function PlanetDialog.displayItems(_self: PlanetDialog, c: any, stats: any, name: string, builder: ((any) -> ())?)
	local t: any = Table.new():left()

	local i = 0
	for _, item in Vars.content:items() do
		local stat = stats:get(item)
		if stat == nil then
			continue
		end
		local total = toInt(f32(stat.mean * 60))
		if total > 1 then
			t:image(item.uiIcon):padRight(3)
			t:add(UI.formatAmount(total) .. " " .. Core.bundle:get("unit.perminute")):color(Color.lightGray):padRight(3)
			i += 1
			if i % 3 == 0 then
				t:row()
			end
		end
	end

	if t:getChildren():any() then
		c:defaults():left()
		c:add(name):row()
		if builder ~= nil then
			builder(c)
		end
		c:add(t):padLeft(10):row()
	end
end

-- Package-private.
function PlanetDialog.showStats(self: PlanetDialog, sector: any)
	local dialog: any = BaseDialog.new(sector:name())
	local info, bundle = sector.info, Core.bundle

	local function line(c: any, key: string, value: any)
		c:add(`{bundle:get(key)} [accent]{value}`):left():row()
	end

	dialog.cont:paneCons(function(c: any)
		c:defaults():padBottom(5)

		if sector.preset ~= nil and sector.preset.description ~= nil then
			c:add(sector.preset:displayDescription()):width(420):wrap():left():row()
		end

		line(c, "sectors.time", sector.save:getPlayTime())

		if info.attempts > 0 then
			line(c, "sectors.attempts", info.attempts)
		end

		if info.waves and sector:hasBase() then
			line(c, "sectors.wave", info.wave)
		end

		if sector:isAttacked() or not sector:hasBase() then
			line(c, "sectors.threat", sector:displayThreat())
		end

		if sector.save ~= nil and info.resources:any() then
			c:add("@sectors.resources"):left():row()
			c:tableCons(function(t: any)
				for _, uc in info.resources do
					if uc == nil then
						continue
					end
					t:image(uc.uiIcon):scaling(Scaling.fit):padRight(3):size(iconSmall)
				end
			end)
				:padLeft(10)
				:left()
				:row()
		end

		local lockdown = sector:isAttacked() and not sector:isBeingPlayed()

		if lockdown then
			c:add(UI.formatIcons(bundle:get("sector.lockdown"))):wrap():fillX():padBottom(10):row()
		end

		-- production
		self:displayItems(c, info.production, "@sectors.production")

		-- export
		self:displayItems(c, info.export, "@sectors.export", function(t: any)
			local destination = info.destination
			if destination ~= nil and destination:hasBase() then
				t:add(char("rightOpen") .. " " .. iconPrefix(destination) .. destination:name()):padLeft(10):row()
			end
		end)

		-- import
		if sector:hasBase() then
			self:displayItems(c, info.imports, "@sectors.import", function(t: any)
				info:eachImport(sector.planet, function(other: any)
					t:add(char("rightOpen") .. " " .. iconPrefix(other) .. other:name()):padLeft(10):row()
				end)
			end)
		end

		local items = sector:items()

		-- stored resources
		if sector:hasBase() and items.total > 0 then
			c:add("@sectors.stored"):left():row()
			c:tableCons(function(t: any)
				t:left()

				t:tableCons(function(res: any)
					local i = 0
					for _, stack in items do
						res:image(stack.item.uiIcon):padRight(3)
						res:add(UI.formatAmount(math.max(stack.amount, 0))):color(Color.lightGray)
						i += 1
						if i % 4 == 0 then
							res:row()
						end
					end
				end):padLeft(10)
			end)
				:left()
				:row()
		end
	end)

	dialog:addCloseButton()

	if sector:hasBase() then
		dialog.buttons:button("@sector.abandon", Icon.cancel, function()
			self:abandonSectorConfirm(sector, function()
				dialog:hide()
			end)
		end)
	end

	dialog:show()
end

-- The port's. What the owner of a campaign on a server is asked before they give a sector up: upstream's question says neither that all is
-- lost nor what comes then.
PlanetDialog.ABANDON = "All buildings of this sector will be lost, and its core will self-destruct.\n"
	.. "You can start the sector again from its beginning.\nAbandon it?"

function PlanetDialog.abandonSectorConfirm(self: PlanetDialog, sector: any, listener: (() -> ())?)
	local question = if OwnedCampaign.ask ~= nil then PlanetDialog.ABANDON else "@sector.abandon.confirm"
	Vars.ui:showConfirm(question, function()
		if listener ~= nil then
			listener()
		end

		if OwnedCampaign.ask ~= nil then
			if sector:isBeingPlayed() then
				self:hide()
			end
			OwnedCampaign.ask({ type = "abandonSector", sector = sector })
		elseif sector:isBeingPlayed() then
			self:hide()
			-- after dialog is hidden
			Time.runTask(7, function()
				-- force game over in a more dramatic fashion
				for _, core in Vars.player.team:cores():copy() do
					core:kill()
				end
			end)
		else
			sector.info.items:clear()
			sector.info.hasCore = false
			sector.info.production:clear()
			sector:saveInfo()
		end
		self:updateSelected()
		self:rebuildList()
	end)
end

-- Package-private.
function PlanetDialog.addSurvivedInfo(_self: PlanetDialog, _sector: any, t: any, wrap: boolean)
	if not wrap then
		t:add("@sectors.underattack"):wrapLabel(wrap):row()
	end
end

function PlanetDialog.selectSector(self: PlanetDialog, sector: any?)
	self.selected = sector
	self:updateSelected()
end

-- Asks for a sector's icon.
local function pickIcon(self: any, sector: any)
	local info = sector.info
	local dialog: any = Dialog.new("")
	dialog:closeOnBack()
	dialog:setFillParent(true)

	local function refresh()
		sector:saveInfo()
		if OwnedCampaign.ask ~= nil then
			OwnedCampaign.ask({ type = "sectorIcon", sector = sector, icon = info.icon or info.contentIcon })
		end
		dialog:hide()
		self:updateSelected()
		self:rebuildList()
	end

	dialog.cont:paneCons(function(t: any)
		dialog:resized(true, function()
			t:clearChildren()
			t:marginRight(19)
			t:defaults():size(48)

			t:button(Icon.none, Styles.squareTogglei, function()
				info.icon = nil
				info.contentIcon = nil
				refresh()
			end):checked(info.icon == nil and info.contentIcon == nil)

			local cols = toInt(Num.min(20, f32(Core.graphics:getWidth() / Scl.scl(52))))

			local i = 1
			for _, key in Vars.accessibleIcons do
				t:button(Icon.icons:get(key), Styles.squareTogglei, function()
					info.icon = key
					info.contentIcon = nil
					refresh()
				end):checked(key == info.icon)

				i += 1
				if Num.imod(i, cols) == 0 then
					t:row()
				end
			end

			for _, ctype in Vars.defaultContentIcons do
				t:row()
				t:image():colspan(cols):growX():width(-math.huge):height(3):color(Pal.accent)
				t:row()

				i = 0
				for _, u in Vars.content:getBy(ctype) do
					if not u:isHidden() and u:isUnlocked() then
						t:button(TextureRegionDrawable.new(u.uiIcon), Styles.squareTogglei, iconMed, function()
							info.icon = nil
							info.contentIcon = u
							refresh()
						end):checked(info.contentIcon == u)

						i += 1
						if Num.imod(i, cols) == 0 then
							t:row()
						end
					end
				end
			end
		end)
	end)
	dialog.buttons
		:button("@back", Icon.left, function()
			dialog:hide()
		end)
		:size(210, 64)
	dialog:show()
end

-- The name of the selected sector, and the buttons that change it and its icon.
local function sectorTitle(self: any, sector: any, title: any)
	local info, preset = sector.info, sector.preset
	title
		:add(
			"[accent]"
				.. sector:name()
				.. (
					if PlanetDialog.debugSelect and (info.name ~= nil or preset ~= nil)
						then " [lightgray](" .. sector.id .. ")"
						else ""
				)
		)
		:padLeft(3)
	if preset == nil or not preset.requireUnlock then
		title:add():growX()

		title
			:button(Icon.pencilSmall, Styles.clearNonei, function()
				Vars.ui:showTextInput("@sectors.rename", "@name", 32, sector:name(), function(v: string)
					sector:setName(v)
					if OwnedCampaign.ask ~= nil then
						OwnedCampaign.ask({ type = "renameSector", sector = sector, name = v })
					end
					self:updateSelected()
					self:rebuildList()
				end)
			end)
			:size(40)
			:padLeft(4)
	end

	local icon = if info.contentIcon ~= nil
		then TextureRegionDrawable.new(info.contentIcon.uiIcon)
		else Icon.icons:get((info.icon or "null") .. "Small")

	title
		:button(if icon == nil then Icon.noneSmall else icon, Styles.clearNonei, iconSmall, function()
			-- TODO use IconSelectDialog
			pickIcon(self, sector)
		end)
		:size(40)
		:tooltip("@sector.changeicon")
end

-- Package-private.
function PlanetDialog.updateSelected(self: PlanetDialog)
	local sector = self.selected
	local stable = self.sectorTop

	if sector == nil then
		stable:clear()
		stable.visibleField = false
		return
	end
	stable.visibleField = true

	local x, y = stable:getX(Align.center), stable:getY(Align.center)
	stable:clear()
	stable:background(Styles.black6)

	local mode, preset, bundle = self.mode, sector.preset, Core.bundle

	stable
		:tableCons(function(title: any)
			sectorTitle(self, sector, title)
		end)
		:row()

	stable:image():color(Pal.accent):fillX():height(3):pad(3):row()

	local locked = self:isLocked(sector)

	if locked then
		stable
			:tableCons(function(r: any)
				r:add("@complete"):colspan(2):left()
				r:row()
				for _, o in preset.techNode.objectives do
					if o:complete() then
						continue
					end

					r:add("> " .. o:display()):color(Color.lightGray):left()
					r:image(
						if o:complete() then Icon.ok else Icon.cancel,
						if o:complete() then Color.lightGray else Color.scarlet
					):padLeft(3)
					r:row()
				end
			end)
			:row()
	elseif not sector:hasBase() then
		stable:add(bundle:get("sectors.threat") .. " [accent]" .. sector:displayThreat()):row()
	end

	if sector:isAttacked() then
		self:addSurvivedInfo(sector, stable, false)
	elseif
		sector:hasBase()
		and sector.planet.campaignRules.sectorInvasion
		and sector:near():containsBoolf(threatens)
	then
		stable:add("@sectors.vulnerable")
		stable:row()
	elseif not sector:hasBase() and sector:hasEnemyBase() then
		stable:add("@sectors.enemybase")
		stable:row()
	end

	if sector.save ~= nil and sector.info.resources:any() then
		stable
			:tableCons(function(t: any)
				t:add("@sectors.resources"):padRight(4)
				for _, c in sector.info.resources do
					if c == nil then
						-- apparently this is possible.
						continue
					end
					t:image(c.uiIcon):padRight(3):scaling(Scaling.fit):size(iconSmall)
				end
			end)
			:padLeft(10)
			:fillX()
			:row()
	end

	stable:row()

	if sector:hasBase() then
		stable
			:button("@stats", Icon.info, Styles.cleart, function()
				self:showStats(sector)
			end)
			:height(40)
			:fillX()
			:row()
	end

	if
		(sector:hasBase() and mode == look)
		or self:canSelect(sector)
		or (preset ~= nil and preset.alwaysUnlocked)
		or PlanetDialog.debugSelect
	then
		if Vars.showSectorSubmissions then
			local link = SectorSubmissions.getSectorThread(sector)
			if link ~= nil then
				stable
					:button("@sectors.viewsubmission", Icon.link, function()
						Core.app:openURI(link)
					end)
					:growX()
					:height(54)
					:minWidth(170)
					:padTop(2)
					:row()
			end
		end

		local noCandidate = self:hasNoCandidate(sector)

		stable
			:button(
				if mode == select_
					then "@sectors.select"
					elseif sector:isBeingPlayed() then "@sectors.resume"
					elseif sector:hasBase() then "@sectors.go"
					elseif locked then "@locked"
					elseif noCandidate then "@sectors.nolaunchcandidate"
					else "@sectors.launch",
				if locked then Icon.lock else Icon.play,
				function()
					self:playSelected()
				end
			)
			:growX()
			:height(54)
			:minWidth(170)
			:padTop(4)
			:disabled(locked or noCandidate)
	end

	stable:pack()
	stable:setPosition(x, y, Align.center)

	stable:act(0)
end

-- Package-private.
function PlanetDialog.hasNoCandidate(self: PlanetDialog, sector: any): boolean
	return sector ~= sector.planet:getStartSector() and not sector:hasBase() and self:findLauncher(sector) == nil
end

-- Package-private.
function PlanetDialog.isLocked(_self: PlanetDialog, sector: any): boolean
	local preset = sector.preset
	return preset ~= nil and preset:locked() and not sector:hasBase() and preset.techNode ~= nil
end

-- Package-private.
function PlanetDialog.canPlaySector(self: PlanetDialog, sector: any): boolean
	return not self:isLocked(sector) and not self:hasNoCandidate(sector)
end

-- Goes to a sector that has a base, or lands on one that no other launches to.
local function goTo(sector: any)
	if OwnedCampaign.ask ~= nil then
		OwnedCampaign.ask({ type = "playSector", sector = sector })
	else
		Vars.control:playSector(sector)
	end
end

-- Launches from one sector to another, with what the player chose to take.
local function launch(self: any, from: any, sector: any)
	local control, universe = Vars.control, Vars.universe
	local loadout = universe:getLastLoadout()
	if OwnedCampaign.ask ~= nil then
		-- The server finds the same sector to launch from, and has it pay.
		local resources = universe:getLaunchResources()
		OwnedCampaign.ask({ type = "playSector", sector = sector, loadout = loadout, items = resources })
		self:hide()
		return
	end
	-- throws if it has none; Java does no more with it
	loadout:findCore()
	from:removeItems(loadout:requirements())
	from:removeItems(universe:getLaunchResources())

	Events.fire(EventType.SectorLaunchLoadoutEvent.new(sector, from, loadout))

	local core = Vars.player.team:core()
	if core == nil or Core.settings:getBool("skipcoreanimation") then
		-- just... go there
		control:playSector(from, sector)
		-- hide only after load screen is shown
		Time.runTask(8, function()
			self:hide()
		end)
		return
	end

	-- hide immediately so launch sector is visible
	self:hide()

	-- allow planet dialog to finish hiding before actually launching
	Time.runTask(5, function()
		local function doLaunch()
			Vars.renderer:showLaunch(core)
			-- run with less delay, as the loading animation is delayed by several frames
			Time.runTask(f32(core:launchDuration() - 8), function()
				control:playSector(from, sector)
			end)
		end

		-- load launchFrom sector right before launching so animation is correct
		if not from:isBeingPlayed() then
			-- run *after* the loading animation is done
			Time.runTask(9, doLaunch)
			control:playSector(from)
		else
			doLaunch()
		end
	end)
end

-- The port's, for GameOverDialog: the way that the map itself goes to a sector that is lost, without the map. canStartAgain says whether
-- there is one.
function PlanetDialog.canStartAgain(self: PlanetDialog, sector: any): boolean
	self.mode, self.launchSector = look, nil
	return self:canSelect(sector) and self:canPlaySector(sector)
end

function PlanetDialog.startAgain(self: PlanetDialog, sector: any)
	self.mode, self.launchSector, self.selected = look, nil, sector
	self:playSelected()
end

-- The port's: opens the map at a sector that the player may go to, once it has shown what is new on it.
function PlanetDialog.showAt(self: PlanetDialog, sector: any?)
	self:show()
	if sector == nil or not self:isShown() then
		return
	end
	local newPresets = self.newPresets
	if newPresets:any() then
		-- It comes to rest there, and not at the sector that was played last.
		newPresets:set(0, sector)
	end
	self:lookAt(sector)
	self:selectSector(sector)
end

-- Package-private.
function PlanetDialog.playSelected(self: PlanetDialog)
	local sector, mode, control = self.selected, self.mode, Vars.control
	if sector == nil then
		return
	end

	if sector:isBeingPlayed() then
		-- already at this sector
		self:hide()
		return
	end

	local preset = sector.preset
	if
		preset ~= nil
		and preset.requireUnlock
		and preset:locked()
		and preset.techNode ~= nil
		and not sector:hasBase()
	then
		return
	end

	local shouldHide = true

	-- save before launch.
	if not Vars.net:client() and control.saves:getCurrent() ~= nil and Vars.state:isGame() and mode ~= select_ then
		local ok, thrown = pcall(function()
			control.saves:getCurrent():save()
		end)
		if not ok then
			local e = Throwable.of(thrown)
			Log.errThrowable(e)
			Vars.ui:showException("[accent]" .. Core.bundle:get("savefail"), e)
		end
	end

	if mode == look and not sector:hasBase() then
		shouldHide = false
		local from = self:findLauncher(sector)

		if from == nil then
			-- clear loadout information, so only the basic loadout gets used
			Vars.universe:clearLoadoutInfo()
			-- free launch. playSector hides the dialog, and a server doesn't.
			goTo(sector)
			if OwnedCampaign.ask ~= nil then
				self:hide()
			end
		else
			local best = from.info.bestCoreType
			local block = if sector:allowLaunchSchematics() and CoreBlock.instanceOf(best)
				then best
				else from.planet.defaultCore

			self.loadouts:showCoreBlock(block, from, sector, function()
				launch(self, from, sector)
			end)
		end
	elseif mode == select_ or mode == planetLaunch then
		self.listener(sector)
	else
		-- sector should have base here
		goTo(sector)
	end

	if shouldHide then
		self:hide()
	end
end

Class.define(PlanetDialog, {
	name = "mindustry.ui.dialogs.PlanetDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return PlanetDialog
