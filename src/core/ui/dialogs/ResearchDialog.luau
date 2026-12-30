--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/dialogs/ResearchDialog.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: checkNodes shows the items once, not once a node; the campaign can be the player's own on a server (OwnedCampaign); on a low screen the tree begins in view, and a node's details stay there (isLow); a branch of blocks that a server has nowhere isn't shown (TechNode.isNowhere); it can be opened at some content (showAt); a host may move the tree as a whole (batch.slide).

-- The tech tree: what's researched, what can be, and what it costs, paid from every sector's core.
--
-- The translation:
-- - The inner classes TechTreeNode, LayoutNode and View take the dialog first: ResearchDialog.TechTreeNode.new(dialog,
--   node, parent) and ResearchDialog.View.new(dialog).
-- - The items (rebuildItems' anonymous ItemSeq) are an ItemSeq with an add of their own.
-- - View.rebuild(shine) takes which of the node's requirements flash: Java's shine[i] is shine[i + 1].
-- - rests isn't upstream's, and a host's to set: what is unlocked while the dialog is closed lays out no tree, as shown does that.
-- - ui.planet, ui.content and ui.database are read where Java reads them: ui.planet as the dialog is made, and as it's
--   shown.
local Actions = require("../../arc/scene/actions/Actions")
local Align = require("../../arc/util/Align")
local BaseDialog = require("./BaseDialog")
local Binding = require("../../input/Binding")
local BranchTreeLayout = require("../layout/BranchTreeLayout")
local Class = require("../../java/Class")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local ElementGestureListener = require("../../arc/scene/event/ElementGestureListener")
local EventType = require("../../game/EventType")
local Events = require("../../arc/Events")
local Fonts = require("../Fonts")
local Group = require("../../arc/scene/Group")
local Icon = require("../../gen/Icon")
local ImageButton = require("../../arc/scene/ui/ImageButton")
local InputListener = require("../../arc/scene/event/InputListener")
local Interp = require("../../arc/math/Interp")
local ItemSeq = require("../../type/ItemSeq")
local ItemsDisplay = require("../ItemsDisplay")
local JavaString = require("../../java/JavaString")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local ObjectMap = require("../../arc/struct/ObjectMap")
local ObjectSet = require("../../arc/struct/ObjectSet")
local OwnedCampaign = require("../../net/OwnedCampaign")
local Pal = require("../../graphics/Pal")
local Planets = require("../../content/Planets")
local Rect = require("../../arc/math/geom/Rect")
local RelativeTemporalAction = require("../../arc/scene/actions/RelativeTemporalAction")
local Scaling = require("../../arc/util/Scaling")
local Scl = require("../../arc/scene/ui/layout/Scl")
local Seq = require("../../arc/struct/Seq")
local Sounds = require("../../gen/Sounds")
local Structs = require("../../arc/util/Structs")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local TechTree = require("../../content/TechTree")
local Tex = require("../../gen/Tex")
local Threads = require("../../arc/util/Threads")
local TextButton = require("../../arc/scene/ui/TextButton")
local Touchable = require("../../arc/scene/event/Touchable")
local TreeLayout = require("../layout/TreeLayout")
local UI = require("../../core/UI")
local Vars = require("../../Vars")

local f32, int32, toInt = Num.f32, Num.int32, Num.toInt
local TreeLocation = BranchTreeLayout.TreeLocation

local ResearchDialog: any = setmetatable({}, BaseDialog)
ResearchDialog.__index = ResearchDialog
ResearchDialog.__newindex = (BaseDialog :: any).__newindex

export type ResearchDialog = any

ResearchDialog.debugShowRequirements = false
-- Not upstream's.
ResearchDialog.rests = false

-- A node of the tech tree, as the dialog shows it.
local TechTreeNode: any = setmetatable({}, TreeLayout.TreeNode)
TechTreeNode.__index = TechTreeNode
ResearchDialog.TechTreeNode = TechTreeNode

-- A node of what is laid out: half of the root's children at a time.
local LayoutNode: any = setmetatable({}, TreeLayout.TreeNode)
LayoutNode.__index = LayoutNode

-- The tree itself, which a player drags and zooms.
local View: any = setmetatable({}, Group)
View.__index = View
View.__newindex = (Group :: any).__newindex
ResearchDialog.View = View

function TechTreeNode.new(dialog: ResearchDialog, node: any, parent: any): any
	local self: any = setmetatable({}, TechTreeNode)
	TreeLayout.TreeNode.construct(self)
	self.visible = true
	self.selectable = true
	self.node = node
	self.parent = parent
	self.width = dialog.nodeSize
	self.height = dialog.nodeSize
	dialog.nodes:add(self)
	local children = table.create(node.children.size)
	self.children = children
	for _, child in node.children do
		if not child:isNowhere() then
			table.insert(children, TechTreeNode.new(dialog, child, self))
		end
	end
	return self
end

function LayoutNode.new(dialog: ResearchDialog, node: any, parent: any): any
	local self: any = setmetatable({}, LayoutNode)
	TreeLayout.TreeNode.construct(self)
	self.node = node
	self.parent = parent
	self.width = dialog.nodeSize
	self.height = dialog.nodeSize
	if node.children ~= nil then
		local children = table.create(#node.children)
		for i, child in node.children do
			children[i] = LayoutNode.new(dialog, child, self)
		end
		self.children = children
	end
	return self
end

-- The planet a player looks at: the planets' dialog's while it's open, or the campaign's.
local function currentPlanet(): any?
	local planet, state = Vars.ui.planet, Vars.state
	return if planet:isShown() then planet.state.planet elseif state:isCampaign() then state.rules.sector.planet else nil
end

-- Whether a player has yet to find a tree's root out.
local function hiddenRoot(node: any): boolean
	return node.requiresUnlock and not node.content:unlockedHost()
end

-- The button that shows the tree's name, and asks for another.
local function selectTree(self: any)
	local dialog: any = BaseDialog.new("@techtree.select")
	dialog.cont:paneCons(function(t: any)
		t:table(Tex.button, function(within: any)
			within:defaults():width(300):height(60)
			for _, node in TechTree.roots do
				if hiddenRoot(node) and node ~= self:getPrefRoot() then
					continue
				end

				-- TODO toggle
				within
					:button(node:localizedName(), node:getIcon(), Styles.flatTogglet, Vars.iconMed, function()
						if node == self.lastNode then
							return
						end

						self:rebuildTree(node)
						dialog:hide()
					end)
					:marginLeft(12)
					:checked(node == self.lastNode)
					:row()
			end
		end)
	end)

	dialog:addCloseButton()
	dialog:show()
end

function ResearchDialog.construct(self: any)
	BaseDialog.construct(self, "")
	self.nodeSize = Scl.scl(60)
	self.nodes = ObjectSet.new()
	self.root = TechTreeNode.new(self, TechTree.roots:first(), nil)
	self.lastNode = self.root.node
	self.bounds = Rect.new()
	self.itemDisplay = nil
	self.view = nil

	self.items = nil

	self.rootPlanets = Seq.new(false, 4)
	self.showTechSelect = false
	self.needsRebuild = false

	Events.on(EventType.ResetEvent, function(_e: any)
		self:hide()
	end)

	Events.on(EventType.UnlockEvent, function(_e: any)
		if ResearchDialog.rests and not self:isShown() then
			return
		end
		if Vars.net:client() and not self.needsRebuild then
			self.needsRebuild = true
			Core.app:post(function()
				self.needsRebuild = false

				self:checkNodes(self.root)
				self.view.hoverNode = nil
				self:treeLayout()
				self.view:rebuild()
				Core.scene:act()
			end)
		end
	end)

	local titleTable = self.titleTable
	titleTable:remove()
	titleTable:clear()
	titleTable:top()
	titleTable
		:buttonCons(function(b: any)
			-- TODO custom icon here.
			b:imageDraw(function(): any
				return self.root.node:getIcon()
			end)
				:padRight(8)
				:size(Vars.iconMed)
			b:add():growX()
			b:label(function(): string
				return self.root.node:localizedName()
			end):color(Pal.accent)
			b:add():growX()
			b:add():size(Vars.iconMed)
		end, function()
			selectTree(self)
		end)
		:visibleBoolp(function(): boolean
			self.showTechSelect = TechTree.roots:count(function(node: any): boolean
				return not hiddenRoot(node)
			end) > 1
			return self.showTechSelect
		end)
		:minWidth(300)

	self:margin(0):marginBottom(8)
	self.view = View.new(self)
	self.itemDisplay = ItemsDisplay.new()
	self.cont:stack({ titleTable, self.view, self.itemDisplay }):grow()
	self.itemDisplay:visible(function(): boolean
		return not OwnedCampaign.isGuest()
	end)

	titleTable:toFront()

	self.shouldPause = true

	self:onResize(function()
		self:checkMargin()
	end)

	self:shown(function()
		self:checkMargin()
		Core.app:post(function()
			self:checkMargin()
		end)

		local currPlanet = currentPlanet()

		if currPlanet ~= nil and currPlanet.techTree ~= nil then
			self:switchTree(currPlanet.techTree)
		end
		self:rebuildItems()

		self:checkNodes(self.root)
		self:treeLayout()

		self.view.hoverNode = nil
		self.view.infoTable:remove()
		self.view.infoTable:clear()
	end)

	local planetDialog = Vars.ui.planet
	self:hidden(function()
		planetDialog:setup()
	end)

	self:addCloseButton()

	self:keyDown(function(key: any)
		if key == Binding.research.value.key then
			Core.app:post(function()
				self:hide()
			end)
		end
	end)

	self.buttons
		:button("@database", Icon.book, function()
			self:hide()
			Vars.ui.database:show()
		end)
		:size(210, 64)
		:name("database")

	-- scaling/drag input
	local input: any = InputListener.new()
	function input.scrolled(_: any, _event: any, _x: number, _y: number, _amountX: number, amountY: number): boolean
		local view = self.view
		view:setScale(Mathf.clamp(f32(view.scaleX - f32(f32(amountY / 10) * view.scaleX)), 0.25, 1))
		view:setOrigin(Align.center)
		view:setTransform(true)
		return true
	end
	function input.mouseMoved(this: any, event: any, x: number, y: number): boolean
		self.view:requestScroll()
		return InputListener.mouseMoved(this, event, x, y)
	end
	self:addListener(input)

	self.touchableField = Touchable.enabled

	local gestures: any = ElementGestureListener.new()
	function gestures.zoom(_: any, _event: any, initialDistance: number, distance: number)
		local view = self.view
		if view.lastZoom < 0 then
			view.lastZoom = view.scaleX
		end

		view:setScale(Mathf.clamp(f32(f32(distance / initialDistance) * view.lastZoom), 0.25, 1))
		view:setOrigin(Align.center)
		view:setTransform(true)
	end
	function gestures.touchUp(_: any, _event: any, _x: number, _y: number, _pointer: number, _button: any)
		self.view.lastZoom = self.view.scaleX
	end
	function gestures.pan(_: any, _event: any, _x: number, _y: number, deltaX: number, deltaY: number)
		local view = self.view
		view.panX = f32(view.panX + f32(deltaX / view.scaleX))
		view.panY = f32(view.panY + f32(deltaY / view.scaleY))
		view.moved = true
		view:clamp()
	end
	self:addCaptureListener(gestures)
end

function ResearchDialog.new(): ResearchDialog
	local self = setmetatable({}, ResearchDialog)
	ResearchDialog.construct(self)
	return self
end

-- Package-private.
function ResearchDialog.checkMargin(self: ResearchDialog)
	local itemDisplay = self.itemDisplay
	if Core.graphics:isPortrait() and self.showTechSelect then
		itemDisplay:marginTop(60)
	else
		itemDisplay:marginTop(0)
	end
	itemDisplay:invalidate()
	itemDisplay:layout()
end

-- The items there are for research: those of every base on the tree's planets. What's taken out is taken from the
-- sectors' own.
local function makeItems(self: any): any
	local items: any = ItemSeq.new()
	-- store sector item amounts for modifications
	local cache = ObjectMap.new()

	-- first, find a planets associated with the current tech tree
	local rootPlanets, lastNode = self.rootPlanets, self.lastNode
	rootPlanets:clear()
	for _, planet in Vars.content:planets() do
		if planet.techTree == lastNode or lastNode.planet == planet then
			rootPlanets:add(planet)
		end
	end

	-- if there is no root, fall back to serpulo
	if rootPlanets.size == 0 then
		rootPlanets:add((Planets :: any).serpulo)
	end

	-- add global counts of each sector
	for _, planet in rootPlanets do
		for _, sector in planet.sectors do
			if sector:hasBase() and not sector:isFrozen() then
				local cached = sector:items()
				cache:put(sector, cached)
				cached:each(function(item: any, amount: number)
					items.values[item.id + 1] = int32(items.values[item.id + 1] + math.max(amount, 0))
					items.total = int32(items.total + math.max(amount, 0))
				end)
			end
		end
	end

	-- this is the only method that actually modifies the sequence itself.
	function items.add(this: any, item: any, count: number?)
		if count == nil then
			-- the overloads that come back here for each item
			ItemSeq.add(this, item)
			return
		end
		local amount: number = count
		-- only have custom removal logic for when the sequence gets items taken out of it (e.g. research)
		if amount < 0 then
			local state = Vars.state
			local curSector = if state:isCampaign() then state.rules.sector else nil
			-- remove items from each sector's storage, one by one

			-- negate amount since it's being *removed* - this makes it positive
			amount = -amount

			-- % that gets removed from each sector except the current one
			local current = if curSector ~= nil then cache:get(curSector) else nil
			local percentage = amount / math.max(this:get(item) - (if current ~= nil then current:get(item) else 0), 1)
			local counter = amount

			cache:each(function(sector: any, seq: any)
				if counter == 0 or sector == curSector then
					return
				end

				local available = seq:get(item)
				if available <= 0 then
					return
				end

				-- amount that will be removed
				local toRemove = math.min(counter, math.min(toInt(math.ceil(percentage * available)), available))

				-- actually remove it from the sector
				sector:removeItem(item, toRemove)
				seq:remove(item, toRemove)

				counter -= toRemove
			end)

			-- only consume from the active sector last
			if counter > 0 and curSector ~= nil then
				local seq = cache:get(curSector)
				if seq ~= nil then
					local toRemove = math.min(seq:get(item), counter)

					curSector:removeItem(item, toRemove)
					seq:remove(item, toRemove)

					counter -= toRemove
				end
			end

			-- negate again to display correct number
			amount = -amount
		end

		ItemSeq.add(this, item, amount)
	end

	return items
end

function ResearchDialog.rebuildItems(self: ResearchDialog)
	self.items = makeItems(self)

	self.itemDisplay:rebuild(self.items)
end

function ResearchDialog.getPrefRoot(_self: ResearchDialog): any?
	local currPlanet = currentPlanet()
	return if currPlanet == nil then nil else currPlanet.techTree
end

function ResearchDialog.switchTree(self: ResearchDialog, node: any?)
	if self.lastNode == node or node == nil then
		return
	end
	self.nodes:clear()
	self.root = TechTreeNode.new(self, node, nil)
	self.lastNode = node
	self.view:rebuildAll()

	self:rebuildItems()
end

-- Whether the screen is lower than any of upstream's, as a phone's is: a pixel here is a point there, and it has under 400.
local function isLow(): boolean
	return Core.graphics:getHeight() < 600
end

-- Where the tree's root is at first, from the middle of the view. Upstream's is 200 pixels below it, whatever the screen,
-- which on a low one is out of sight, behind the buttons.
local function startY(): number
	return if isLow() then f32(-Core.graphics:getHeight() / 5) else -200
end

function ResearchDialog.rebuildTree(self: ResearchDialog, node: any)
	self:switchTree(node)
	local view = self.view
	view.panX = 0
	view.panY = startY()
	view:setScale(1)

	view.hoverNode = nil
	view.infoTable:remove()
	view.infoTable:clear()

	self:checkNodes(self.root)
	self:treeLayout()
end

local function layoutBranch(node: any, location: any, spacing: number)
	local layout: any = BranchTreeLayout.new()
	layout.gapBetweenNodes = spacing
	layout.gapBetweenLevels = spacing
	layout.rootLocation = location
	layout:layout(node)
end

-- Package-private.
function ResearchDialog.shift(self: ResearchDialog, children: { any }, amount: number)
	for _, node in children do
		node.y = f32(node.y + amount)
		if node.children ~= nil and #node.children > 0 then
			self:shift(node.children, amount)
		end
	end
end

-- Package-private.
function ResearchDialog.copyInfo(self: ResearchDialog, node: any)
	node.node.x = node.x
	node.node.y = node.y
	if node.children ~= nil then
		for _, child in node.children do
			self:copyInfo(child)
		end
	end
end

-- Package-private.
function ResearchDialog.treeLayout(self: ResearchDialog)
	local spacing = 20
	local node = LayoutNode.new(self, self.root, nil)
	local children = node.children
	local half = math.ceil(#children / 2)
	local leftHalf = table.move(children, 1, half, 1, {})
	local rightHalf = table.move(children, half + 1, #children, 1, {})

	node.children = leftHalf
	layoutBranch(node, TreeLocation.top, spacing)

	local lastY = node.y

	if #rightHalf > 0 then
		node.children = rightHalf
		layoutBranch(node, TreeLocation.bottom, spacing)

		self:shift(leftHalf, f32(node.y - lastY))
	end

	node.children = children

	local minx, miny, maxx, maxy = 0, 0, 0, 0
	self:copyInfo(node)

	for _, n in self.nodes do
		if not n.visible then
			continue
		end
		local w, h = f32(n.width / 2), f32(n.height / 2)
		minx = Num.min(f32(n.x - w), minx)
		maxx = Num.max(f32(n.x + w), maxx)
		miny = Num.min(f32(n.y - h), miny)
		maxy = Num.max(f32(n.y + h), maxy)
	end
	self.bounds = Rect.new(minx, miny, f32(maxx - minx), f32(maxy - miny))
	self.bounds.y = f32(self.bounds.y + f32(self.nodeSize * 1.5))
end

local function checkNode(self: any, node: any)
	local locked = self:locked(node.node)
	if not locked and (node.parent == nil or node.parent.visible) then
		node.visible = true
	end
	node.selectable = self:selectable(node.node)
	for _, l in node.children do
		l.visible = not locked and l.parent.visible
		checkNode(self, l)
	end
end

-- Package-private.
function ResearchDialog.checkNodes(self: ResearchDialog, node: any)
	checkNode(self, node)

	self.itemDisplay:rebuild(self.items)
end

-- Package-private.
function ResearchDialog.selectable(_self: ResearchDialog, node: any): boolean
	-- there's a desync here as far as sectors go, since the client doesn't know about that, but I'm not too concerned
	return node.content:unlockedHost()
		or not node.objectives:containsBoolf(function(i: any): boolean
			return not i:complete()
		end)
end

-- Package-private.
function ResearchDialog.locked(_self: ResearchDialog, node: any): boolean
	return not node.content:unlockedHost()
end

function View.construct(self: any, dialog: ResearchDialog)
	Group.construct(self)
	self.dialog = dialog
	self.panX = 0
	self.panY = startY()
	self.lastZoom = -1
	self.moved = false
	self.hoverNode = nil
	self.infoTable = Table.new()
	-- What a host that moves the tree as a whole draws it by (src/view/Slide).
	self.still = function(left: number, bottom: number, right: number, top: number)
		self:drawStill(left, bottom, right, top)
	end
	self.xs, self.ys = {}, {}

	self:rebuildAll()
end

function View.new(dialog: ResearchDialog): any
	local self = setmetatable({}, View)
	View.construct(self, dialog)
	return self
end

-- Moves the tree until a node's details are in view.
local function intoSight(self: any)
	local infoTable = self.infoTable
	local moveBy = math.max(f32(infoTable:getRight() - Core.graphics:getWidth()), 0)
	-- Upstream moves the tree sideways only. On a low screen the details can also end below the view, behind the buttons.
	local moveUp = if isLow() then math.max(math.min(-infoTable.y, f32(self.height - infoTable:getTop())), 0) else 0
	if moveBy > 0 or moveUp > 0 then
		local action: any = setmetatable({}, RelativeTemporalAction)
		RelativeTemporalAction.construct(action)
		action.duration = f32(0.1)
		action.interpolation = Interp.fade
		function action.updateRelative(_: any, percentDelta: number)
			self.panX = f32(self.panX - f32(moveBy * percentDelta))
			self.panY = f32(self.panY + f32(moveUp * percentDelta))
		end
		self:addAction(action)
	end
end

-- What a click on a node's button does: a phone shows what's to know of it, and elsewhere it's paid for.
local function clickNode(self: any, button: any, node: any)
	if self.moved then
		return
	end

	if Vars.mobile then
		self.hoverNode = button
		self:rebuild()
		intoSight(self)
	elseif self:canSpend(node) and self.dialog:locked(node) then
		self:spend(node)
	end
end

-- Where a node's button is, for a tree that is moved so far.
local function placeNode(self: any, button: any, node: any, panX: number, panY: number)
	local offset = Core.graphics:getHeight() % 2 / 2
	button:setPosition(
		f32(f32(node.x + panX) + f32(self.width / 2)),
		f32(f32(f32(node.y + panY) + f32(self.height / 2)) + offset),
		Align.center
	)
end

-- The details of a node are at its button's upper right corner.
local function placeInfo(infoTable: any, button: any)
	infoTable:setPosition(f32(button.x + button:getWidth()), f32(button.y + button:getHeight()), Align.topLeft)
end

-- The port's: opens the tree at some content, with what's to know of it, or at the one on the way there that can be researched now.
function ResearchDialog.showAt(self: ResearchDialog, content: any)
	self:show()
	local at: any = nil
	for _, node in self.nodes do
		if node.node.content == content then
			at = node
			break
		end
	end
	while at ~= nil and not at.visible do
		at = at.parent
	end
	if at == nil then
		return
	end
	local view = self.view
	view:setScale(1)
	view.panX, view.panY = f32(-at.x), f32(-at.y)
	-- Once the view has its size and its buttons their places.
	Core.app:post(function()
		if not self:isShown() then
			return
		end
		view:clamp()
		view:act(0)
		for _, button in view:getChildren():copy() do
			if button.userObject == at.node then
				view.hoverNode = button
				view:rebuild()
				intoSight(view)
			end
		end
	end)
end

local function addNode(self: any, node: any)
	local dialog = self.dialog
	local button: any = ImageButton.new(node.node.content.uiIcon, Styles.nodei)
	button:resizeImage(32)
	button:getImage():setScaling(Scaling.fit)
	button:visible(function(): boolean
		return node.visible
	end)
	if not OwnedCampaign.isGuest() then
		button:clicked(function()
			clickNode(self, button, node.node)
		end)
	end

	button:hovered(function()
		if not Vars.mobile and self.hoverNode ~= button and node.visible then
			self.hoverNode = button
			self:rebuild()
		end
	end)
	button:exited(function()
		if
			not Vars.mobile
			and self.hoverNode == button
			and not self.infoTable:hasMouse()
			and not self.hoverNode:hasMouse()
		then
			self.hoverNode = nil
			self:rebuild()
		end
	end)
	button:touchable(function(): any
		return if not node.visible then Touchable.disabled else Touchable.enabled
	end)
	button.userObject = node.node
	self.nodeOf[button] = node
	button:setSize(dialog.nodeSize)
	button:update(function()
		local client = OwnedCampaign.isGuest()
		button:setDisabled(client and not Vars.mobile)
		placeNode(self, button, node, self.panX, self.panY)
		local style = button:getStyle()
		local locked = dialog:locked(node.node)
		style.up = if not locked
			then Tex.buttonOver
			elseif not dialog:selectable(node.node) or (not self:canSpend(node.node) and not client) then Tex.buttonRed
			else Tex.button

		style.imageUp:setRegion(if node.selectable then node.node.content.uiIcon else Icon.lock:getRegion())
		button:getImage():setColor(if not locked then Color.white elseif node.selectable then Color.gray else Pal.gray)
		button:getImage():layout()
	end)
	self:addChild(button)
end

function View.rebuildAll(self: any)
	self:clear()
	self.nodeOf = {}
	self.hoverNode = nil
	self.infoTable:clear()
	self.infoTable.touchableField = Touchable.enabled

	for _, node in self.dialog.nodes do
		addNode(self, node)
		Threads.rest()
	end

	if Vars.mobile then
		local listener: any = InputListener.new()
		function listener.touchDown(_: any, _event: any, _x: number, _y: number, pointer: number, _button: any): boolean
			if pointer == -1 then
				return false
			end
			local e = Core.scene:hit(Core.input:mouseX(pointer), Core.input:mouseY(pointer), true)
			if e == self then
				self.hoverNode = nil
				self:rebuild()
			end

			return false
		end
		self:addListener(listener)
	end

	self:setOrigin(Align.center)
	self:setTransform(true)
	self:released(function()
		self.moved = false
	end)
end

-- Package-private.
function View.clamp(self: any)
	local bounds, pad = self.dialog.bounds, self.dialog.nodeSize

	local ox, oy = f32(self.width / 2), f32(self.height / 2)
	local rx, ry = f32(f32(bounds.x + self.panX) + ox), f32(f32(self.panY + oy) + bounds.y)
	local rw, rh = bounds.width, bounds.height
	rx = Mathf.clamp(rx, f32(-rw + pad), f32(Core.graphics:getWidth() - pad))
	ry = Mathf.clamp(ry, f32(-rh + pad), f32(Core.graphics:getHeight() - pad))
	self.panX = f32(f32(rx - bounds.x) - ox)
	self.panY = f32(f32(ry - bounds.y) - oy)
end

-- Package-private.
function View.canSpend(self: any, node: any): boolean
	if not self.dialog:selectable(node) or OwnedCampaign.isGuest() then
		return false
	end

	if #node.requirements == 0 then
		return true
	end

	-- can spend when there's at least 1 item that can be spent (non complete)
	for i, req in node.requirements do
		if node.finishedRequirements[i].amount < req.amount and self.dialog.items:has(req.item) then
			return true
		end
	end

	-- can always spend when locked
	return node.content:locked()
end

-- Package-private.
function View.spend(self: any, node: any)
	if OwnedCampaign.isGuest() then
		return
	elseif OwnedCampaign.ask ~= nil then
		-- The server has the items, and says what became of it.
		OwnedCampaign.ask({ type = "research", content = node.content })
		return
	end

	local dialog = self.dialog
	local items = dialog.items
	local complete = true

	local shine: { boolean } = table.create(#node.requirements, false)
	local usedShine: { boolean } = table.create(Vars.content:items().size, false)

	for i, req in node.requirements do
		local completed = node.finishedRequirements[i]

		-- amount actually taken from inventory
		local used = math.max(math.min(req.amount - completed.amount, items:get(req.item)), 0)
		items:remove(req.item, used)
		completed.amount += used

		if used > 0 then
			shine[i] = true
			usedShine[req.item.id + 1] = true
		end

		-- disable completion if the completed amount has not reached requirements
		if completed.amount < req.amount then
			complete = false
		end
	end

	if complete then
		self:unlock(node)
	end

	node:save()

	-- ??????
	Core.scene:act()
	self:rebuild(shine)
	dialog.itemDisplay:rebuild(items, usedShine)
	dialog:checkMargin()
end

-- Package-private.
function View.unlock(self: any, node: any)
	node.content:unlock()

	-- unlock parent nodes in multiplayer.
	local parent = node.parent
	while parent ~= nil do
		parent.content:unlock()
		parent = parent.parent
	end

	local dialog = self.dialog
	dialog:checkNodes(dialog.root)
	self.hoverNode = nil
	dialog:treeLayout()
	self:rebuild()
	Core.scene:act()
	Sounds.uiUnlock:play()
	Events.fire(EventType.ResearchEvent.new(node.content))
end

-- A label's color, which it fades to from the accent's if it shines.
local function shineTo(label: any, color: any, shiny: boolean)
	if shiny then
		label:setColor(Pal.accent)
		label:actions({ Actions.color(color, 0.75, Interp.fade) })
	else
		label:setColor(color)
	end
end

-- What a node costs, or what has to be done first.
local function showRequirements(self: any, t: any, node: any, selectable: boolean, shine: { boolean }?)
	local items = self.dialog.items
	local requirements, finished = node.requirements, node.finishedRequirements
	t:left()
	if selectable then
		-- check if there is any progress, add research progress text
		if Structs.containsBoolf(finished, function(s: any): boolean
			return s.amount > 0
		end) then
			local sum, used = 0, 0
			local shiny = false

			for i, req in requirements do
				sum = f32(sum + f32(req.item.cost * req.amount))
				used = f32(used + f32(finished[i].item.cost * finished[i].amount))
				if shine ~= nil then
					shiny = shiny or shine[i]
				end
			end

			local progress = math.min(toInt(f32(f32(used / sum) * 100)), 99)
			local label = t:add(Core.bundle:format("research.progress", { tostring(progress) })):left():get()
			shineTo(label, Color.lightGray, shiny)

			t:row()
		end

		for i, req in requirements do
			local completed = finished[i]

			-- skip finished stacks
			if req.amount <= completed.amount and not ResearchDialog.debugShowRequirements then
				continue
			end
			local shiny = shine ~= nil and shine[i]

			t:tableCons(function(list: any)
				local reqAmount = if ResearchDialog.debugShowRequirements
					then req.amount
					else req.amount - completed.amount

				list:left()
				list:image(req.item.uiIcon):size(8 * 3):padRight(3)
				list:add(req.item.localizedName):color(Color.lightGray)
				local label = list:label(function(): string
					return " "
						.. UI.formatAmount(math.min(self.dialog.items:get(req.item), reqAmount))
						.. " / "
						.. UI.formatAmount(reqAmount)
				end):get()

				shineTo(label, if items:has(req.item) then Color.lightGray else Color.scarlet, shiny)
			end)
				:fillX()
				:left()
			t:row()
		end
	elseif node.objectives.size > 0 then
		t:tableCons(function(r: any)
			r:add("@complete"):colspan(2):left()
			r:row()
			for _, o in node.objectives do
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
		t:row()
	end
end

-- Package-private.
-- shine: which of the node's stacks should shine here.
function View.rebuild(self: any, shine: { boolean }?)
	local dialog, infoTable = self.dialog, self.infoTable
	local button = self.hoverNode

	infoTable:remove()
	infoTable:clear()
	infoTable:update(nil)
	infoTable.touchableField = Touchable.enabled

	if button == nil then
		return
	end

	local node = button.userObject

	local listener: any = InputListener.new()
	function listener.exit(_: any, _event: any, _x: number, _y: number, pointer: number, _fromActor: any)
		local at = if pointer == -1 then 0 else pointer
		local e = Core.scene:hit(Core.input:mouseX(at), Core.input:mouseY(at), true)

		if
			self.hoverNode == button
			and not (e ~= nil and (e == infoTable or e:isDescendantOf(infoTable) or e == self.hoverNode or e:isDescendantOf(
				self.hoverNode
			)))
			and (Core.app:isDesktop() or pointer == 0)
		then
			self.hoverNode = nil
			self:rebuild()
		end
	end
	infoTable:addListener(listener)

	infoTable:update(function()
		placeInfo(infoTable, button)
	end)

	infoTable:left()
	infoTable:background(Tex.button):margin(8)

	local selectable = dialog:selectable(node)

	infoTable
		:tableCons(function(b: any)
			b:left()
			b:margin(0):left():defaults():left()

			if selectable then
				b:button(Icon.info, Styles.flati, function()
					Vars.ui.content:show(node.content)
				end)
					:growY()
					:width(50)
			end
			b:add():grow()
			b:tableCons(function(desc: any)
				desc:left():defaults():left()
				desc:add(if selectable then node.content.localizedName else "[accent]???")
				desc:row()
				if dialog:locked(node) or (ResearchDialog.debugShowRequirements and not OwnedCampaign.isGuest()) then
					if OwnedCampaign.isGuest() then
						desc:add("@locked"):color(Pal.remove)
					else
						desc:tableCons(function(t: any)
							showRequirements(self, t, node, selectable, shine)
						end)
					end
				else
					desc:add("@completed")
				end
			end)
				:pad(9)
				:left()
				:growX()

			if Vars.mobile and dialog:locked(node) and not OwnedCampaign.isGuest() then
				b:row()
				local style = TextButton.TextButtonStyle.new()
				style.disabled = Tex.button
				style.font = Fonts.def
				style.fontColor = Color.white
				style.disabledFontColor = Color.gray
				style.up = Tex.buttonOver
				style.over = Tex.buttonDown
				b:button("@research", Icon.ok, style, function()
					self:spend(node)
				end)
					:disabledBoolf(function(_i: any): boolean
						return not self:canSpend(node)
					end)
					:growX()
					:height(44)
					:colspan(3)
			end
		end)
		:growX()
		:left()

	infoTable:row()
	if node.content.description ~= nil and node.content.inlineDescription and selectable then
		infoTable
			:tableCons(function(t: any)
				local text = node.content:displayDescription()
				t:margin(3)
					:left()
					:labelWrapString(text)
					:color(Color.lightGray)
					:maxWidth(if JavaString.length(text) > 20 then 270 else 0)
					:growX()
			end)
			:fillX()
	end

	self:addChild(infoTable)

	dialog:checkMargin()
	Core.app:post(function()
		dialog:checkMargin()
	end)

	infoTable:pack()
	infoTable:act(Core.graphics:getDeltaTime())
end

-- cull: only what is in there has to be drawn.
local function drawTree(self: any, panX: number, panY: number, cull: any?)
	local dialog = self.dialog
	local offsetX, offsetY = f32(panX + f32(self.width / 2)), f32(panY + f32(self.height / 2))
	Draw.sort(true)

	for _, node in dialog.nodes do
		if not node.visible then
			continue
		end
		for _, child in node.children do
			if not child.visible then
				continue
			end
			local lock = dialog:locked(node.node) or dialog:locked(child.node)
			Draw.z(if lock then 1 else 2)

			Lines.stroke(Scl.scl(4), if lock then Pal.gray else Pal.accent)
			Draw.alpha(self.parentAlpha)
			local x1, y1 = f32(node.x + offsetX), f32(node.y + offsetY)
			local x2, y2 = f32(child.x + offsetX), f32(child.y + offsetY)
			if
				cull ~= nil
				and (
					math.max(x1, x2) + 8 < cull.x
					or math.min(x1, x2) - 8 > cull.x + cull.width
					or math.max(y1, y2) + 8 < cull.y
					or math.min(y1, y2) - 8 > cull.y + cull.height
				)
			then
				continue
			end
			if
				Mathf.equal(math.abs(f32(node.y - child.y)), math.abs(f32(node.x - child.x)), 1)
				and Mathf.dstm(node.x, node.y, child.x, child.y) <= f32(node.width * 3)
			then
				Lines.line(x1, y1, x2, y2)
			else
				Lines.line(x1, y1, x2, y1)
				Lines.line(x2, y1, x2, y2)
			end
		end
	end

	Draw.sort(false)
	Draw.reset()
	self.cullingArea = cull
	Group.drawChildren(self)
	self.cullingArea = nil
end

function View.drawChildren(self: any)
	self:clamp()
	local batch: any = Core.batch
	if batch.slide == nil or not batch:slide(self, self.panX, self.panY, self.still) then
		drawTree(self, self.panX, self.panY)
	end
end

-- Draws what is in a box of a tree that isn't moved. Where a node's button is for the pointer stays as it is.
function View.drawStill(self: any, left: number, bottom: number, right: number, top: number)
	local nodeOf, infoTable = self.nodeOf, self.infoTable
	local children = self.children
	local xs, ys = self.xs, self.ys
	for i = 1, children.size do
		local child = children.items[i]
		xs[i], ys[i] = child.x, child.y
		local node = nodeOf[child]
		if node ~= nil then
			placeNode(self, child, node, 0, 0)
		elseif child == infoTable and self.hoverNode ~= nil then
			placeInfo(infoTable, self.hoverNode)
		end
	end
	drawTree(self, 0, 0, Rect.new(left, bottom, right - left, top - bottom))
	for i = 1, children.size do
		local child = children.items[i]
		child.x, child.y = xs[i], ys[i]
	end
end

Class.define(View, {
	name = "mindustry.ui.dialogs.ResearchDialog$View",
	kind = "class",
	super = "arc.scene.Group",
	opaque = true,
})

Class.define(ResearchDialog, {
	name = "mindustry.ui.dialogs.ResearchDialog",
	kind = "class",
	super = "mindustry.ui.dialogs.BaseDialog",
	opaque = true,
})

return ResearchDialog :: any
