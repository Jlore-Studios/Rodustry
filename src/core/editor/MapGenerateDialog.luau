--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/MapGenerateDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a packed tile is a double in a buffer; a host rests, and tiles that a filter leaves are passed over.

-- A map's filters: a card for each with its options, and a preview of what they make of the editor's tiles. Applied, it
-- writes what they make into the editor; else they're the ones a map keeps, which run when it loads.
--
-- The translation:
--   - Java makes the preview on Vars.mainExecutor. Here it is Threads.beside's: a host makes it beside its frames, and
--     without one it is made at once. The texture still gets it in a posted runnable, so an update before then waits for
--     another pass. Where Java waits for the preview it is making, as the dialog closes, this one gives it up (job).
--   - A filter with leaves() (GenerateFilter) isn't run on the tiles that it says it leaves as they are, and a tile that is
--     as it was isn't set again.
--   - PackTile's struct is the block's, the floor's and the overlay's ids, 16 bits each: packTile's whole number, which a
--     double holds. A long[] of them is a buffer of doubles.
--   - Dialog has a private field dragging, which a subclass's would share, so this one's is draggingField.
--   - Methods that share a name with a superclass's are one, which tells them apart by their arguments: show(filters,
--     applier), show(applier) and Dialog's; update() and Element's update(r); hit(x, y) and Element's hit(x, y,
--     touchable); pack(tile) and WidgetGroup's pack().
local Align = require("../arc/util/Align")
local BaseDialog: any = require("../ui/dialogs/BaseDialog")
local BorderImage: any = require("../ui/BorderImage")
local CachedTile: any = require("../world/CachedTile")
local Class = require("../java/Class")
local Core = require("../arc/Core")
local Dialog: any = require("../arc/scene/ui/Dialog")
local GenerateFilter = require("../maps/filters/GenerateFilter")
local Icon = require("../gen/Icon")
local Iconc = require("../gen/Iconc")
local Image: any = require("../arc/scene/ui/Image")
local InputListener: any = require("../arc/scene/event/InputListener")
local JsonIO = require("../io/JsonIO")
local KeyCode = require("../arc/input/KeyCode")
local Log = require("../arc/util/Log")
local MapIO = require("../io/MapIO")
local Maps = require("../maps/Maps")
local Mathf = require("../arc/math/Mathf")
local MirrorFilter = require("../maps/filters/MirrorFilter")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local Pixmap = require("../arc/graphics/Pixmap")
local Rect = require("../arc/math/geom/Rect")
local Scaling = require("../arc/util/Scaling")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Stack: any = require("../arc/scene/ui/layout/Stack")
local Styles = require("../ui/Styles")
local Table: any = require("../arc/scene/ui/layout/Table")
local Team = require("../game/Team")
local Tex = require("../gen/Tex")
local Texture = require("../arc/graphics/Texture")
local Threads = require("../arc/util/Threads")
local Throwable = require("../java/Throwable")
local Time = require("../arc/util/Time")
local Vars = require("../Vars") :: any
local Vec2 = require("../arc/math/geom/Vec2")

local f32 = Num.f32

-- How much of a frame the preview may take, in seconds: a menu has little else to do.
local SHARE = 0.012

local MapGenerateDialog: any = setmetatable({}, BaseDialog)
MapGenerateDialog.__index = MapGenerateDialog
MapGenerateDialog.__newindex = BaseDialog.__newindex

export type MapGenerateDialog = any

-- PackTile.get, and its fields: ids, which are never negative.
local function packTile(block: number, floor: number, overlay: number): number
	return block + floor * 0x10000 + overlay * 0x100000000
end

local function packedBlock(tile: number): number
	return tile % 0x10000
end

local function packedFloor(tile: number): number
	return tile // 0x10000 % 0x10000
end

local function packedOverlay(tile: number): number
	return tile // 0x100000000
end

-- Whether a filter leaves the tiles alone that are packed so. known: what it answered for this filter.
local function leaves(filter: any, known: { [number]: boolean }, tile: number): boolean
	if filter.leaves == nil then
		return false
	end
	local left = known[tile]
	if left == nil then
		local content = Vars.content
		left = filter:leaves(
			content:block(packedFloor(tile)),
			content:block(packedBlock(tile)),
			content:block(packedOverlay(tile))
		)
		known[tile] = left
	end
	return left
end

-- In place of a packed tile, for one that a filter left as it was.
local AS_IT_IS = -1

-- What a pcall caught, unless it's a path the port lacks, which must not pass for a failed read.
local function caught(thrown: any): any
	local e = Throwable.of(thrown)
	if string.find(e:printStackTrace(), "[Nn]ot yet ported") then
		error(thrown, 0)
	end
	return e
end

local function isDialog(element: any): boolean
	local class = getmetatable(element)
	while class ~= nil and class ~= Dialog do
		class = getmetatable(class)
	end
	return class ~= nil
end

-- A tile that keeps what it's given, and does nothing else.
local PreviewTile: any = setmetatable({}, CachedTile)
PreviewTile.__index = PreviewTile

function PreviewTile.changeBuild(_self: any, _team: any, _entityprov: () -> any, _rotation: number) end

function PreviewTile.setBlock(self: any, type: any, _team: any?, _rotation: number?, _entityprov: (() -> any)?)
	self.blockField = type
end

-- The preview, with what each filter draws over it.
local Preview: any = setmetatable({}, BorderImage)
Preview.__index = Preview
Preview.__newindex = BorderImage.__newindex

function Preview.new(dialog: MapGenerateDialog, texture: any): any
	local self = setmetatable({}, Preview) :: any
	BorderImage.construct(self, texture)
	self.dialog = dialog
	self:setScaling(Scaling.fit)
	return self
end

function Preview.draw(self: any)
	BorderImage.draw(self)
	for _, filter in self.dialog.filters do
		filter:draw(self)
	end
end

-- applied: whether or not to use the applied in-game mode.
function MapGenerateDialog.construct(self: any, applied: boolean)
	BaseDialog.construct(self, "@editor.generate")
	self.applied = applied

	self.pixmap = nil
	self.texture = nil
	self.input = GenerateFilter.GenerateInput.new()
	self.filters = Seq.new()
	self.scaling = if Vars.mobile then 3 else 1
	self.filterTable = nil
	self.preview = nil

	-- The preview that is being made, which goes on only while it is this one.
	self.job = nil
	self.generating = false
	self.updateQueued = false
	self.draggingField = nil
	self.dragRect = Rect.new()
	self.dragAxis = Vec2.new()
	self.lastDrag = 0

	self.buffer1, self.buffer2 = nil, nil
	self.applier = nil
	self.ctile = setmetatable(CachedTile.new(), PreviewTile)

	self:shown(function()
		self:setup()
	end)
	self:addCloseListener()

	local style = Styles.flatt
	local buttons = self.buttons

	buttons:defaults():size(180, 64):pad(2)
	buttons:button("@back", Icon.left, function()
		self:hide()
	end)

	if applied then
		buttons:button("@editor.apply", Icon.ok, function()
			Vars.ui:loadAnd(function()
				self:apply()
				self:hide()
			end)
		end)
	end

	buttons:button("@editor.randomize", Icon.refresh, function()
		for _, filter in self.filters do
			filter:randomize()
		end
		self:update()
	end)

	buttons:button("@edit", Icon.edit, function()
		local dialog = BaseDialog.new("@editor.export")
		dialog.cont:paneCons(function(p)
			p:margin(10)
			p:table(Tex.button, function(in_)
				in_:defaults():size(280, 60):left()

				in_:button("@copy.clipboard", Icon.copy, style, function()
					dialog:hide()

					Core.app:setClipboardText(JsonIO.write(self.filters))
				end)
					:marginLeft(12)
					:row()
				in_:button("@load.clipboard", Icon.download, style, function()
					dialog:hide()
					local ok, e = pcall(function()
						self.filters:set(JsonIO.read(Seq, Core.app:getClipboardText()))

						self:rebuildFilters()
						self:update()
					end)
					if not ok then
						Vars.ui:showException(caught(e))
					end
				end)
					:marginLeft(12)
					:disabledBoolf(function(_b): boolean
						return Core.app:getClipboardText() == nil
					end)
					:row()
				in_:button("@clear", Icon.none, style, function()
					dialog:hide()
					self.filters:clear()
					self:rebuildFilters()
					self:update()
				end)
					:marginLeft(12)
					:row()
				if not applied then
					in_:button("@settings.reset", Icon.refresh, style, function()
						dialog:hide()
						self.filters:set(Vars.maps:readFilters(""))
						self:rebuildFilters()
						self:update()
					end)
						:marginLeft(12)
						:row()
				end
			end)
		end)

		dialog:addCloseButton()
		dialog:show()
	end)

	buttons:button("@add", Icon.add, function()
		self:showAdd()
	end)

	self:hidden(function()
		if applied then
			self:giveUp()
		else
			self:apply()
		end
	end)

	self:onResize(function()
		self:rebuildFilters()
	end)
end

function MapGenerateDialog.new(applied: boolean): MapGenerateDialog
	local self = setmetatable({}, MapGenerateDialog)
	MapGenerateDialog.construct(self, applied)
	return self
end

-- show(filters, applier), show(applier), and Dialog's: show(), show(stage) and show(stage, action).
function MapGenerateDialog.show(self: MapGenerateDialog, ...: any): any
	local a, b = ...
	if type(a) == "function" then
		self:show(self.filters, a)
		return
	elseif type(b) == "function" then
		self.filters = a
		self.applier = b
		self:show()
		return
	end
	return BaseDialog.show(self, ...)
end

-- Applies the specified filters to the editor.
function MapGenerateDialog.applyToEditor(self: MapGenerateDialog, filters: any)
	local editor, world, input = Vars.editor, Vars.world, self.input

	-- writeback buffer
	local size = editor:width() * editor:height()
	local writeTiles = buffer.create(size * 8)
	local writeData = buffer.create(size * 8)

	for _, filter in filters do
		input:begin(editor:width(), editor:height(), function(x, y)
			return editor:tile(x, y)
		end)

		-- write to buffer
		local known: { [number]: boolean } = {}
		for x = 0, editor:width() - 1 do
			Threads.rest()
			for y = 0, editor:height() - 1 do
				local tile = editor:tile(x, y)
				local at = (x + y * world:width()) * 8
				local was = packTile(tile:blockID(), tile:floorID(), tile:overlayID())
				-- setBlock does more than set a larger block that is there.
				local small = tile:block().size == 1
				if small and leaves(filter, known, was) then
					buffer.writef64(writeTiles, at, AS_IT_IS)
					continue
				end
				input:set(tile)
				local hi, lo = input.packedHi, input.packedLo
				filter:applyGenerateInput(input)
				local write = packTile(input.block.id, input.floor.id, input.overlay.id)
				if small and write == was and input.packedHi == hi and input.packedLo == lo then
					write = AS_IT_IS
				end
				buffer.writef64(writeTiles, at, write)
				buffer.writeu32(writeData, at, input.packedHi)
				buffer.writeu32(writeData, at + 4, input.packedLo)
			end
		end

		editor:load(function()
			-- read from buffer back into tiles
			local content = Vars.content
			for i = 0, editor:width() * editor:height() - 1 do
				if i % editor:width() == 0 then
					Threads.rest()
				end
				local write = buffer.readf64(writeTiles, i * 8)
				if write == AS_IT_IS then
					continue
				end
				local tile = world.tiles:geti(i)

				local block, floor, overlay =
					content:block(packedBlock(write)),
					content:block(packedFloor(write)),
					content:block(packedOverlay(write))

				-- don't mess up synthetic stuff.
				if not tile:synthetic() and not block:synthetic() then
					tile:setBlock(block)
				end

				tile:setPackedData(buffer.readu32(writeData, i * 8), buffer.readu32(writeData, i * 8 + 4))

				tile:setFloor(floor)
				tile:setOverlay(overlay)
			end
		end)
	end

	-- reset undo stack as generation... messes things up
	editor.renderer:recache()
	editor:clearOp()
end

function MapGenerateDialog.hit(self: MapGenerateDialog, x: number, y: number, touchable: boolean?): any
	if touchable ~= nil then
		return BaseDialog.hit(self, x, y, touchable)
	end
	if self.preview == nil then
		return nil
	end

	local dragRect, dragAxis = self.dragRect, self.dragAxis
	MirrorFilter.getDrawRect(self.preview, dragRect)
	if dragRect.width <= 0 or dragRect.height <= 0 then
		return nil
	end

	local out: any = nil
	local dst = math.huge
	local pad = Scl.scl(16)
	local amount = 0

	-- pick the closest mirror line to the cursor
	for _, filter in self.filters do
		if getmetatable(filter) == MirrorFilter then
			local mirror = filter
			local px = f32(dragRect.x + f32(Mathf.clamp(mirror.axisX, 0, 1) * dragRect.width))
			local py = f32(dragRect.y + f32(Mathf.clamp(mirror.axisY, 0, 1) * dragRect.height))

			dragAxis:trnsExact(f32(mirror.angle - 90), 1)
			local ndst = math.abs(f32(f32(f32(x - px) * dragAxis.y) - f32(f32(y - py) * dragAxis.x)))
			if ndst < dst then
				dst = ndst
				out = mirror
			end
			amount += 1
		end
	end

	if out ~= nil and dst <= pad then
		return out
	end
	if
		amount == 1
		and out ~= nil
		and x >= f32(dragRect.x - pad)
		and y >= f32(dragRect.y - pad)
		and x <= f32(f32(dragRect.x + dragRect.width) + pad)
		and y <= f32(f32(dragRect.y + dragRect.height) + pad)
	then
		return out
	end
	return nil
end

function MapGenerateDialog.drag(self: MapGenerateDialog, x: number, y: number)
	local dragging, dragRect = self.draggingField, self.dragRect
	if self.preview == nil or dragging == nil then
		return
	end

	MirrorFilter.getDrawRect(self.preview, dragRect)
	if dragRect.width <= 0 or dragRect.height <= 0 then
		return
	end

	-- convert preview coordinates back into normalized axis coordinates
	dragging.axisX = Mathf.clamp(f32(f32(x - dragRect.x) / dragRect.width), 0, 1)
	dragging.axisY = Mathf.clamp(f32(f32(y - dragRect.y) / dragRect.height), 0, 1)
end

function MapGenerateDialog.dragUpdate(self: MapGenerateDialog, force: boolean)
	local now = Time.millis()
	if not force and now - self.lastDrag < 33 then
		return
	end
	self.lastDrag = now
	self:update()
end

function MapGenerateDialog.setup(self: MapGenerateDialog)
	local editor = Vars.editor

	if self.pixmap ~= nil then
		self.pixmap:dispose()
		self.texture:dispose()
		self.pixmap = nil
		self.texture = nil
	end

	self.pixmap = Pixmap.new(editor:width() // self.scaling, editor:height() // self.scaling)
	self.texture = Texture.new(self.pixmap)

	self.cont:clear()
	self.cont
		:tableCons(function(t)
			t:margin(8)
			local preview = Preview.new(self, self.texture)
			self.preview = preview

			local listener = InputListener.new()
			function listener.touchDown(
				_: any,
				_event: any,
				x: number,
				y: number,
				_pointer: number,
				button: any
			): boolean
				if button ~= KeyCode.mouseLeft then
					return false
				end

				self.draggingField = self:hit(x, y)
				if self.draggingField == nil then
					return false
				end

				self:drag(x, y)
				self:dragUpdate(true)
				return true
			end
			function listener.touchDragged(_: any, _event: any, x: number, y: number, _pointer: number)
				if self.draggingField == nil then
					return
				end
				self:drag(x, y)
				self:dragUpdate(false)
			end
			function listener.touchUp(_: any, _event: any, x: number, y: number, _pointer: number, _button: any)
				if self.draggingField == nil then
					return
				end
				self:drag(x, y)
				self:dragUpdate(true)
				self.draggingField = nil
			end
			preview:addListener(listener)

			local working = Stack.new()
			working:add(Image.new(Styles.black8))
			working:add(Image.new(Icon.refresh, Scaling.none))
			working:visible(function(): boolean
				return self.generating and not Vars.updateEditorOnChange and self.draggingField == nil
			end)
			t:stack({ preview, working }):uniformX():grow():padRight(10)
			t:paneCons(function(p)
				self.filterTable = p:marginRight(6)
			end)
				:update(function(pane)
					local focus = Core.scene:getKeyboardFocus()
					if focus ~= self and isDialog(focus) then
						return
					end

					local v = pane:stageToLocalCoordinates(Core.input:mouse())

					if v.x >= 0 and v.y >= 0 and v.x <= pane:getWidth() and v.y <= pane:getHeight() then
						Core.scene:setScrollFocus(pane)
					else
						Core.scene:setScrollFocus(nil)
					end
				end)
				:grow()
				:uniformX()
				:scrollX(false)
		end)
		:grow()

	self.buffer1 = self:create()
	self.buffer2 = self:create()

	self:update()
	self:rebuildFilters()
end

function MapGenerateDialog.create(self: MapGenerateDialog): buffer
	local editor, scaling = Vars.editor, self.scaling
	return buffer.create((editor:width() // scaling) * (editor:height() // scaling) * 8)
end

function MapGenerateDialog.rebuildFilters(self: MapGenerateDialog)
	local filters, filterTable = self.filters, self.filterTable
	local cols = math.max(Num.toInt(f32(f32(Core.graphics:getWidth() / 2) / Scl.scl(290))), 1)
	filterTable:clearChildren()
	filterTable:top():left()
	local i = 0

	local function changed()
		self:update()
	end

	for _, filter in filters do
		-- main container
		filterTable
			:table(Tex.pane, function(c)
				c:margin(0)

				-- icons to perform actions
				c:table(Tex.whiteui, function(t)
					t:setColor(Pal.gray)

					t:top():left()
					t:add(filter:name()):left():padLeft(6):width(100):wrap()

					t:add():growX()

					local style = Styles.geni
					t:defaults():size(42):padLeft(-5)

					t:button(Icon.refresh, style, function()
						filter:randomize()
						self:update()
					end)
						:padLeft(-16)
						:tooltip("@editor.randomize")

					if filter ~= filters:first() then
						t:button(Icon.upOpen, style, function()
							local idx = filters:indexOf(filter)
							filters:swap(idx, math.max(0, idx - 1))
							self:rebuildFilters()
							self:update()
						end):tooltip("@editor.moveup")
					end

					if filter ~= filters:peek() then
						t:button(Icon.downOpen, style, function()
							local idx = filters:indexOf(filter)
							filters:swap(idx, math.min(filters.size - 1, idx + 1))
							self:rebuildFilters()
							self:update()
						end):tooltip("@editor.movedown")
					end

					t:button(Icon.copy, style, function()
						local copy = filter:copy()
						copy:randomize()
						filters:insert(filters:indexOf(filter) + 1, copy)
						self:rebuildFilters()
						self:update()
					end):tooltip("@editor.copy")

					t:button(Icon.cancel, style, function()
						filters:remove(filter)
						self:rebuildFilters()
						self:update()
					end):tooltip("@waves.remove")
				end):growX()

				c:row()
				-- all the options
				c:tableCons(function(f)
					f:left():top()
					for _, option in filter:options() do
						option.changed = changed

						f:tableCons(function(t)
							t:left()
							option:build(t)
						end)
							:growX()
							:left()
						f:row()
					end
				end)
					:grow()
					:left()
					:pad(6)
					:top()
			end)
			:width(280)
			:pad(3)
			:top()
			:left()
			:fillY()

		i += 1
		if i % cols == 0 then
			filterTable:row()
		end
	end

	if filters:isEmpty() then
		filterTable:add("@filters.empty"):wrap():width(200)
	end
end

function MapGenerateDialog.showAdd(self: MapGenerateDialog)
	local selection = BaseDialog.new("@add")
	selection.cont
		:paneCons(function(p)
			p:background(Tex.button)
			p:marginRight(14)
			p:defaults():size(195, 56)
			local i = 0
			for _, gen in Maps.allFilterTypes do
				local filter = gen()
				local icon = filter:icon()

				if filter:isPost() and self.applied then
					continue
				end

				p:button((if icon == "\0" then "" else icon .. " ") .. filter:name(), Styles.flatt, function()
					filter:randomize()
					self.filters:add(filter)
					self:rebuildFilters()
					self:update()
					selection:hide()
				end)
					:with(Table.left)
					:get()
					:getLabelCell()
					:growX()
					:left()
					:padLeft(5)
					:labelAlign(Align.left)
				i += 1
				if i % 3 == 0 then
					p:row()
				end
			end

			p:button(utf8.char(Iconc.refresh) .. " " .. Core.bundle:get("filter.defaultores"), Styles.flatt, function()
				Vars.maps:addDefaultOres(self.filters)
				self:rebuildFilters()
				self:update()
				selection:hide()
			end)
				:with(Table.left)
				:get()
				:getLabelCell()
				:growX()
				:left()
				:padLeft(5)
				:labelAlign(Align.left)
		end)
		:scrollX(false)

	selection:addCloseButton()
	selection:show()
end

function MapGenerateDialog.pack(self: MapGenerateDialog, tile: any): any
	if tile == nil then
		return BaseDialog.pack(self)
	end
	return packTile(tile:blockID(), tile:floorID(), tile:overlayID())
end

function MapGenerateDialog.unpack(self: MapGenerateDialog, tile: number): any
	local ctile, content = self.ctile, Vars.content
	ctile:setFloor(content:block(packedFloor(tile)))
	ctile:setBlock(content:block(packedBlock(tile)))
	ctile:setOverlay(content:block(packedOverlay(tile)))
	return ctile
end

-- Not upstream's: stops the preview that is being made, which nobody will see.
function MapGenerateDialog.giveUp(self: MapGenerateDialog)
	self.job = nil
	self.generating = false
end

function MapGenerateDialog.apply(self: MapGenerateDialog)
	self:giveUp()

	self.buffer1 = nil
	self.buffer2 = nil
	self.preview = nil
	self.draggingField = nil
	if self.pixmap ~= nil then
		self.pixmap:dispose()
		self.texture:dispose()
		self.pixmap = nil
		self.texture = nil
	end

	self.applier(self.filters)
end

-- What update's task does: the filters' work on the editor's tiles, into the pixmap. Returns whether it got to the end:
-- it stops once the dialog has another job.
local function generate(self: MapGenerateDialog, copy: any, job: any): boolean
	local editor, world, content = Vars.editor, Vars.world, Vars.content
	local pixmap, input, scaling = self.pixmap, self.input, self.scaling
	local buffer1, buffer2 = self.buffer1, self.buffer2
	local w, h = pixmap.width, pixmap.height

	-- The game's frames that go by meanwhile aren't of a world that is made. Returns whether to go on.
	local function rest(): boolean
		world:setGenerating(false)
		Threads.rest()
		if self.job ~= job then
			return false
		end
		world:setGenerating(true)
		return true
	end

	if not copy:isEmpty() then
		-- write to buffer1 for reading
		for px = 0, w - 1 do
			if not rest() then
				return false
			end
			for py = 0, h - 1 do
				buffer.writef64(buffer1, (px + py * w) * 8, self:pack(editor:tile(px * scaling, py * scaling)))
			end
		end
	end

	for _, filter in copy do
		input:begin(editor:width(), editor:height(), function(x: number, y: number): any
			return self:unpack(
				buffer.readf64(
					buffer1,
					(Mathf.clampInt(x // scaling, 0, w - 1) + w * Mathf.clampInt(y // scaling, 0, h - 1)) * 8
				)
			)
		end)

		-- read from buffer1 and write to buffer2
		local known: { [number]: boolean } = {}
		for py = 0, h - 1 do
			if not rest() then
				return false
			end
			for px = 0, w - 1 do
				local at = (px + py * w) * 8
				local tile = buffer.readf64(buffer1, at)
				if leaves(filter, known, tile) then
					buffer.writef64(buffer2, at, tile)
					continue
				end
				input:set(
					px * scaling,
					py * scaling,
					content:block(packedBlock(tile)),
					content:block(packedFloor(tile)),
					content:block(packedOverlay(tile)),
					0,
					0
				)
				filter:applyGenerateInput(input)
				buffer.writef64(buffer2, at, packTile(input.block.id, input.floor.id, input.overlay.id))
			end
		end

		buffer.copy(buffer1, 0, buffer2)
	end

	for px = 0, w - 1 do
		if not rest() then
			return false
		end
		for py = 0, h - 1 do
			local color: number
			-- get result from buffer1 if there's filters left, otherwise get from editor directly
			if copy:isEmpty() then
				local tile = editor:tile(px * scaling, py * scaling)
				color = MapIO.colorFor(tile:block(), tile:floor(), tile:overlay(), Team.derelict)
			else
				local tile = buffer.readf64(buffer1, (px + py * w) * 8)
				color = MapIO.colorFor(
					content:block(packedBlock(tile)),
					content:block(packedFloor(tile)),
					content:block(packedOverlay(tile)),
					Team.derelict
				)
			end
			pixmap:set(px, h - 1 - py, color)
		end
	end
	return true
end

-- update(), and Element's: update(r).
function MapGenerateDialog.update(self: MapGenerateDialog, ...: any): any
	if select("#", ...) > 0 then
		return BaseDialog.update(self, ...)
	end

	if self.generating then
		self.updateQueued = true
		return nil
	end

	local copy = Seq.new(self.filters.size)
	-- copy filters so preview generation doesn't race with UI edits
	for _, filter in self.filters do
		copy:add(filter:copy())
	end

	self.generating = true
	self.updateQueued = false

	local job = {}
	self.job = job
	Threads.beside(function()
		if self.job ~= job then
			return
		end
		Vars.world:setGenerating(true)
		local ok, e = pcall(generate :: any, self, copy, job)
		if self.job ~= job then
			return
		end
		if ok then
			Core.app:post(function()
				if self.job ~= job then
					return
				end
				if self.pixmap == nil or self.texture == nil then
					self.generating = false
					return
				end
				self.texture:draw(self.pixmap)
				self.generating = false
				if self.updateQueued then
					-- run one more pass if changes came in while generating
					self:update()
				end
			end)
		else
			self.generating = false
			Log.errThrowable(caught(e))
			Core.app:post(function()
				if self.updateQueued then
					self:update()
				end
			end)
		end
		Vars.world:setGenerating(false)
	end, SHARE)
	return nil
end

Class.define(MapGenerateDialog, {
	name = "mindustry.editor.MapGenerateDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return table.freeze(MapGenerateDialog) :: any
