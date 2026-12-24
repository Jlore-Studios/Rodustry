--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/EffectsDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: show(Cons) is showCons; the list's columns are counted by what the scene's margins leave; a host may have it made when it is first shown.

-- The effects that the effect instruction can make, each played in a cell of its own, to look at or to pick one.
--
-- The translation:
-- - entries is anything that iterates with the entry second, as a Seq does.
-- - The effects of withAllEffects are the content's own, in the order of Fx's fields, which is the order of their ids.
-- - The batch that measures an effect has Batch.draw and Batch.drawVertices, Java's two draw(...).
-- - An effect that throws has no size, as in Java, unless what it throws is that the port lacks something.
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local Batch = require("../../arc/graphics/g2d/Batch")
local Block = require("../../world/Block")
local Blocks = require("../../content/Blocks") :: any
local Class = require("../../java/Class")
local ClickListener = require("../../arc/scene/event/ClickListener")
local Color = require("../../arc/graphics/Color")
local ContentData = require("../../content/ContentData") :: any
local Core = require("../../arc/Core") :: any
local Draw = require("../../arc/graphics/g2d/Draw")
local Element = require("../../arc/scene/Element")
local Fx = require("../../content/Fx") :: any
local HandCursorListener = require("../../arc/scene/event/HandCursorListener")
local LStatement = require("../../logic/LStatement")
local Lines = require("../../arc/graphics/g2d/Lines")
local LogicFx = require("../../logic/LogicFx")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Room = require("../Room")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local Tex = require("../../gen/Tex") :: any
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local VERTEX_SIZE = 6

-- Takes what is drawn for how far from 0, 0 it gets.
local BoundsBatch: any = setmetatable({}, Batch)
BoundsBatch.__index = BoundsBatch

function BoundsBatch.new(): any
	local self: any = setmetatable({}, BoundsBatch)
	Batch.construct(self)
	self.maxField = 0
	return self
end

function BoundsBatch.reset(self: any)
	self.maxField = 0
end

function BoundsBatch.max(self: any, ...: number)
	for i = 1, select("#", ...) do
		local f = (select(i, ...))
		if f ~= f then
			continue
		end
		self.maxField = Num.max(self.maxField, math.abs(f))
	end
end

function BoundsBatch.drawVertices(self: any, _texture: any, spriteVertices: { number }, offset: number, count: number)
	for i = offset, count - 1, VERTEX_SIZE do
		self:max(spriteVertices[i + 1], spriteVertices[i + 2])
	end
end

function BoundsBatch.draw(
	self: any,
	_region: any,
	x: number,
	y: number,
	originX: number,
	originY: number,
	width: number,
	height: number,
	rotation: number
)
	local worldOriginX = f32(x + originX)
	local worldOriginY = f32(y + originY)
	local fx = -originX
	local fy = -originY
	local fx2 = f32(width - originX)
	local fy2 = f32(height - originY)
	local cos = Mathf.cosDeg(rotation)
	local sin = Mathf.sinDeg(rotation)
	local x1 = f32(f32(f32(cos * fx) - f32(sin * fy)) + worldOriginX)
	local y1 = f32(f32(f32(sin * fx) + f32(cos * fy)) + worldOriginY)
	local x2 = f32(f32(f32(cos * fx) - f32(sin * fy2)) + worldOriginX)
	local y2 = f32(f32(f32(sin * fx) + f32(cos * fy2)) + worldOriginY)
	local x3 = f32(f32(f32(cos * fx2) - f32(sin * fy2)) + worldOriginX)
	local y3 = f32(f32(f32(sin * fx2) + f32(cos * fy2)) + worldOriginY)

	self:max(x1, y1, x2, y2, x3, y3, f32(x1 + f32(x3 - x2)), f32(y3 - f32(y2 - y1)))
end

function BoundsBatch.flush(_self: any) end

local EffectsDialog: any = setmetatable({}, BaseDialog)
-- Not upstream's, and a host's to set: the list is made when the dialog is shown, and not before, where nobody sees it. Some 60 effects
-- are each drawn 240 times for it, to find their sizes.
EffectsDialog.later = false
EffectsDialog.__index = EffectsDialog
EffectsDialog.__newindex = (BaseDialog :: any).__newindex

export type EffectsDialog = any

local bounds = BoundsBatch.new()

local function getData(class: any): any
	if class == Block then
		return Blocks.router
	end
	return nil
end

function EffectsDialog.calculateSize(entry: any): number
	if entry.boundsField >= 0 then
		return entry.boundsField
	end

	local effect = entry.effect
	local ok, thrown = pcall(function()
		effect:init()
		local prev = Core.batch
		bounds:reset()
		Core.batch = bounds
		local data = getData(entry.dataField)

		local lifetime = effect.lifetime
		local rot = 1
		local steps = 60
		local seeds = 4
		for _ = 1, seeds do
			for i = 0, steps do
				effect:render(1, Color.white, f32(f32(i / steps) * lifetime), lifetime, rot, 0, 0, data)
			end
		end

		Core.batch = prev

		entry.boundsField = f32(bounds.maxField * 2)
	end)
	if ok then
		return entry.boundsField
	end
	if string.find(string.lower(tostring(thrown)), "not yet ported", 1, true) ~= nil then
		error(thrown, 0)
	end
	--might crash with invalid data
	return -1
end

-- Java's EffectsDialog.EffectCell, which draws one effect over and over.
local EffectCell: any = setmetatable({}, Element)
EffectCell.__index = EffectCell
EffectCell.__newindex = (Element :: any).__newindex

function EffectCell.new(dialog: any, effect: any, cl: any): any
	local self: any = setmetatable({}, EffectCell)
	Element.construct(self)
	self.dialog = dialog
	self.effect = effect
	self.size = -1
	self.id = 1
	self.time = 0
	self.lifetime = effect.effect.lifetime
	self.rotation = 1
	self.cl = cl
	self.data = getData(effect.dataField)
	return self
end

function EffectCell.draw(self: any)
	if self.size < 0 then
		self.size = f32(EffectsDialog.calculateSize(self.effect) + 1)
	end

	local x, y, width, height = self.x, self.y, self.width, self.height
	self.color:fromHsv(f32(math.fmod(f32(Time.globalTime * 2), 360)), 1, 1)

	if self:clipBegin(x, y, width, height) then
		Draw.colorl(if self.cl:isOver() and self.dialog.listener ~= nil then f32(0.4) else 0.5)
		Draw.alpha(self.parentAlpha)
		Tex.alphaBg:draw(x, y, width, height)
		Draw.reset()
		Draw.flush()

		local scale = f32(width / self.size)
		Tmp.m1:set(Draw.trans())
		Draw.trans():translate(f32(x + f32(width / 2)), f32(y + f32(height / 2))):scale(scale, scale)
		Draw.flush()
		self.lifetime =
			self.effect.effect:render(self.id, self.color, self.time, self.lifetime, self.rotation, 0, 0, self.data)

		Draw.flush()
		Draw.trans():set(Tmp.m1)
		self:clipEnd()
	end

	Lines.stroke(Scl.scl(3), Color.black)
	Lines.rect(x, y, width, height)
	Draw.reset()
end

function EffectCell.act(self: any, delta: number)
	Element.act(self, delta)

	self.time = f32(self.time + Time.delta)
	if self.time >= self.lifetime then
		self.id += 1
	end
	self.time = f32(math.fmod(self.time, self.lifetime))
end

-- entries: LogicFx's, if none are given.
function EffectsDialog.construct(self: any, entries: any)
	BaseDialog.construct(self, "Effects")
	self.listener = nil

	self.entries = if entries == nil then LogicFx.entries() else entries

	local function setup()
		self:setup()
	end
	self:addCloseButton()
	self:makeButtonOverlay()
	self:onResize(setup)
	self:shown(setup)

	if not EffectsDialog.later then
		self:setup()
	end
end

function EffectsDialog.new(entries: any): EffectsDialog
	local self = setmetatable({}, EffectsDialog)
	EffectsDialog.construct(self, entries)
	return self
end

function EffectsDialog.withAllEffects(): EffectsDialog
	local names = {}
	for name, effect in Fx do
		names[effect] = name
	end
	local entries = Seq.new()
	for _, effect in ContentData.effects() do
		if names[effect] ~= nil then
			entries:add(LogicFx.EffectEntry.new(effect):name(names[effect]))
		end
	end
	return EffectsDialog.new(entries)
end

-- Java's show(Cons<EffectEntry>): shows the effects to pick one of, which listener takes.
function EffectsDialog.showCons(self: EffectsDialog, listener: (any) -> ()): any
	self.listener = listener
	return BaseDialog.show(self)
end

-- show(), to look at the effects, and Dialog's others.
function EffectsDialog.show(self: EffectsDialog, ...: any): any
	if select("#", ...) == 0 then
		self.listener = nil
	end
	return BaseDialog.show(self, ...)
end

function EffectsDialog.setup(self: EffectsDialog)
	local size = 280
	local cols = Num.toInt(math.max(1, f32(Room.width() / Scl.scl(size + 12))))

	self.cont:clearChildren()
	self.cont
		:paneCons(function(t: any)
			local i = 0
			for _, entry in self.entries do
				if EffectsDialog.calculateSize(entry) <= 0 then
					continue
				end

				local cl = ClickListener.new()

				t:stack({
					EffectCell.new(self, entry, cl),
					Table.new(function(af: any)
						af:add(LStatement.bundle(entry.nameField))
							:grow()
							:labelAlign(Align.bottomLeft)
							:style(Styles.outlineLabel)
							:bottom()
							:left()
					end),
				})
					:size(size)
					:with(function(a: any)
						a:clicked(function()
							if self.listener ~= nil then
								self.listener(entry)
								self:hide()
							end
						end)
						a:addListener(cl)
						a:addListener(HandCursorListener.new(function(): boolean
							return self.listener ~= nil
						end, true))
					end)

				i += 1
				if i % cols == 0 then
					t:row()
				end
			end
		end)
		:grow()
		:scrollX(false)
end

Class.define(EffectsDialog, {
	name = "mindustry.ui.dialogs.EffectsDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})
Class.define(EffectCell, {
	name = "mindustry.ui.dialogs.EffectsDialog$EffectCell",
	kind = "class",
	super = "arc.scene.Element",
	opaque = true,
})

return EffectsDialog :: any
