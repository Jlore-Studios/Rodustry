--!strict
-- Rodustry: original file (GPL-3.0).
-- The research dialog against upstream's: tools/extract/VectorsGameResearch.java's cases, each played step by step, and
-- where each node of the game's two trees is laid out.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local dialogs = require("../../../editordialogs")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local scenes = require("../../../scenes")
local screens = require("../../../screens")
local Application = require("../../../../src/core/arc/Application")
local Blocks = require("../../../../src/core/content/Blocks") :: any
local Button = require("../../../../src/core/arc/scene/ui/Button")
local Core = require("../../../../src/core/arc/Core")
local EventType = require("../../../../src/core/game/EventType")
local Events = require("../../../../src/core/arc/Events")
local GameState = require("../../../../src/core/core/GameState")
local Icon = require("../../../../src/core/gen/Icon") :: any
local InputEvent = require("../../../../src/core/arc/scene/event/InputEvent")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Items = require("../../../../src/core/content/Items") :: any
local JsonIO = require("../../../../src/core/io/JsonIO")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local Obj = require("../../../../src/core/java/Obj")
local Objectives = require("../../../../src/core/game/Objectives") :: any
local OrderedSet = require("../../../../src/core/arc/struct/OrderedSet")
local PlanetGrid = require("../../../../src/core/graphics/g3d/PlanetGrid")
local Planets = require("../../../../src/core/content/Planets") :: any
local ResearchDialog = require("../../../../src/core/ui/dialogs/ResearchDialog") :: any
local Scene = require("../../../../src/core/arc/scene/Scene")
local Scl = require("../../../../src/core/arc/scene/ui/layout/Scl")
local Sector = require("../../../../src/core/type/Sector")
local SectorInfo = require("../../../../src/core/game/SectorInfo")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Settings = require("../../../../src/core/arc/Settings")
local Sounds = require("../../../../src/core/gen/Sounds") :: any
local TechTree = require("../../../../src/core/content/TechTree") :: any
local Tex = require("../../../../src/core/gen/Tex")
local TextureRegion = require("../../../../src/core/arc/graphics/g2d/TextureRegion") :: any
local UI = require("../../../../src/core/core/UI") :: any
local UnitTypes = require("../../../../src/core/content/UnitTypes") :: any
local UnlockableContent = require("../../../../src/core/ctype/UnlockableContent")
local Vars = require("../../../../src/core/Vars")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/research-dialog.json"))
local vars = Vars :: any
local Type = InputEvent.InputEventType

local SECTORS = { 0, 1, 5, 6, 7 }

local function tell(...: any)
	for i = 1, select("#", ...) do
		dialogs.tell(tostring((select(i, ...))))
	end
end

type Host = { client: boolean, open: boolean, planets: any }

-- Every content that can be unlocked.
local function unlockable(): { any }
	local found = {}
	for _, all in (Vars.content :: any):getContentMap() do
		for _, content in all do
			if Obj.instanceOf(content, UnlockableContent) then
				table.insert(found, content)
			end
		end
	end
	return found
end

-- Runs with the interface, the planets and the contents as the recorder has them, then puts back what that set.
local function hosted(run: (host: Host) -> ())
	local undo: { () -> () } = {}
	local function set(object: any, field: string, value: any)
		local was = object[field]
		table.insert(undo, function()
			object[field] = was
		end)
		object[field] = value
	end
	local ok, e = pcall(dialogs.hosted, vectors, function()
		local settings: any = Settings.new()
		settings:setJson((JsonIO :: any).json)
		Core.settings = settings
		local host: Host = { client = false, open = false, planets = { planet = Planets.serpulo } }
		vars.net = {
			server = function(): boolean
				return false
			end,
			client = function(): boolean
				return host.client
			end,
			active = function(): boolean
				return host.client
			end,
		}
		vars.ui = setmetatable({
			planet = {
				state = host.planets,
				isShown = function(): boolean
					return host.open
				end,
				setup = function()
					tell("setup")
				end,
			},
			database = {
				show = function()
					tell("database")
				end,
			},
			content = {
				show = function(_: any, content: any)
					tell("shows", content.name)
				end,
			},
		}, UI)
		for planet, size in { [Planets.serpulo] = 3, [Planets.erekir] = 2 } :: { [any]: number } do
			local sectors = Seq.new()
			for _, tile in PlanetGrid.create(size).tiles do
				sectors:add(Sector.new(planet, tile))
			end
			set(planet, "sectors", sectors)
			set(planet, "techTree", planet.techTree)
		end
		for _, content in unlockable() do
			for _, field in
				{ "alwaysUnlocked", "unlocked", "localizedName", "description", "uiIcon", "techNode", "techNodes" }
			do
				set(content, field, content[field])
			end
			set(content, "inlineDescription", true)
		end
		-- The game's own trees ask whether its sectors are captured, and none is.
		for _, preset in Vars.content:sectors() do
			set(preset, "sector", preset.planet.sectors:first())
		end
		for _, seq in { TechTree.roots, TechTree.all } do
			local had = seq:copy()
			table.insert(undo, function()
				seq:clear()
				seq:addAll(had)
			end)
		end
		set(Sounds, "uiUnlock", {
			play = function()
				tell("sound")
			end,
		})
		Events.on(EventType.ResearchEvent, function(event: any)
			tell("research", event.content.name)
		end)
		Events.on(EventType.UnlockEvent, function(event: any)
			tell("unlock", event.content.name)
		end)
		run(host)
	end, vectors.bundle)
	for i = #undo, 1, -1 do
		undo[i]()
	end
	ResearchDialog.debugShowRequirements = false
	if not ok then
		error(e, 0)
	end
end

local function needs(...: any): { any }
	return ItemStack.with(...)
end

local function research(content: any): any
	return Objectives.Research.new(content)
end

-- The recorder's trees, and the contents of their nodes.
local function trees(): { any }
	local contents = {
		Blocks.coreShard,
		Blocks.conveyor,
		Blocks.junction,
		Blocks.router,
		Blocks.mechanicalDrill,
		Blocks.duo,
		Blocks.hail,
		Items.scrap,
		Blocks.wave,
		UnitTypes.dagger,
		Blocks.coreBastion,
		Blocks.breach,
		Blocks.duct,
		Blocks.coreFoundation,
		Blocks.vault,
		Blocks.coreAcropolis,
	}
	TechTree.roots:clear()
	for at, content in contents do
		local i = at - 1
		content.techNodes = Seq.new()
		content.localizedName = string.rep("abc cab ", i % 3 + 1) .. string.char(97 + i % 3)
		content.uiIcon = (Core.atlas :: any):find(content.name)
		content.description = if i % 4 == 1 then string.rep("abc bca cab ", 8) elseif i % 4 == 2 then "cab" else nil
	end
	Blocks.hail.inlineDescription = false
	contents[6].uiIcon = TextureRegion.new(contents[6].uiIcon, 0, 0, 12, 5)
	contents[5].description = string.rep("a", 20)
	contents[2].description = string.rep("b", 21)
	local node = TechTree.node
	local function none() end
	local a = TechTree.nodeRoot("a", contents[1], function()
		node(contents[2], needs(Items.copper, 96, Items.lead, 5), function()
			node(contents[3], needs(Items.copper, 12000), none)
			node(contents[4], needs(Items.titanium, 3), function()
				node(contents[5], needs(), none)
			end)
		end)
		node(contents[6], needs(Items.sand, 900, Items.lead, 3, Items.metaglass, 1234567), function()
			node(contents[7], needs(Items.sand, 1), none)
		end)
		local made = Objectives.Produce.new(contents[8])
		node(contents[8], needs(Items.copper, 1), Seq.with(made, research(contents[2])), function()
			node(contents[9], needs(), none)
		end)
		node(contents[10], needs(Items.titanium, 5), Seq.with(research(contents[3]), research(contents[1])), none)
		node(contents[15], needs(Items.thorium, 5), none)
	end)
	local b = TechTree.nodeRoot("b", contents[11], true, function()
		node(contents[12], needs(Items.beryllium, 7), none)
		node(contents[13], needs(Items.beryllium, 8), none)
	end)
	local c = TechTree.nodeRoot("c abc", contents[14], function()
		node(contents[16], needs(Items.beryllium, 1), none)
	end)
	TechTree.nodeRoot("d", contents[16], none)
	c.planet = Planets.erekir
	c.icon = Icon.ok
	Planets.serpulo.techTree = a
	Planets.erekir.techTree = b
	return contents
end

local function press(e: any, type: any, pointer: number)
	local event: any = InputEvent.new()
	event.type = type
	event.pointer = pointer
	e:fire(event)
end

-- Its nodes in the tree's order, as the recorder has them.
local function ordered(d: any)
	d.nodes = OrderedSet.new()
	local root = d.lastNode
	d.lastNode = nil
	d:switchTree(root)
end

local function sector(planet: any, id: number, saved: boolean, ...: any)
	local s = planet.sectors:get(id)
	s.save = if saved then {} else nil
	s.info = SectorInfo.new()
	s.info.waves = false
	s.info.hasCore = true
	s.info.attack = id == 5
	s.info.storageCapacity = 5000
	local items = { ... }
	for i = 1, #items, 2 do
		s.info.items:set(items[i], items[i + 1])
	end
end

local function play(name: string)
	hosted(function(host)
		local d: any
		local contents: { any }
		local pointer = scenes.pointer
		local function node(content: number): any
			for _, e in d.view:getChildren() do
				if e.userObject ~= nil and e.userObject.content == contents[content + 1] then
					return e
				end
			end
			error(`node {content}`)
		end
		dialogs.play(vectors.cases[name], {}, function()
			Core.settings:clear()
			pointer.x, pointer.y = -100, -100
			vars.state = GameState.new()
			local first = { Items.copper, Items.lead, Items.sand, Items.titanium, Blocks.coreShard }
			for _, content in unlockable() do
				content.alwaysUnlocked = false
				content.unlocked = table.find(first, content) ~= nil
			end
			contents = trees()
			local serpulo = Planets.serpulo
			sector(serpulo, 0, true, Items.copper, 4096, Items.lead, 2, Items.sand, -7, Items.titanium, 3)
			sector(serpulo, 1, true, Items.copper, 2048, Items.sand, 100, Items.titanium, 3, Items.thorium, -7)
			sector(serpulo, 5, true, Items.copper, 999)
			sector(serpulo, 6, false, Items.copper, 999)
			sector(serpulo, 7, true, Items.lead, 10)
			sector(Planets.erekir, 0, true, Items.beryllium, 7)
			d = ResearchDialog.new()
			ordered(d)
		end, {
			show = function()
				d:show()
			end,
			open = function(v)
				host.open = v >= 0
				host.planets.planet = if v == 1 then Planets.erekir elseif v == 2 then Planets.sun else Planets.serpulo
			end,
			campaign = function(v)
				local planet = if v >= 100 then Planets.erekir else Planets.serpulo
				Vars.state.rules.sector = if v < 0 then nil else planet.sectors:get(v % 100)
			end,
			choose = function()
				d.titleTable:getChildren():first():fireClick()
			end,
			info = function()
				local found: any = nil
				d.view.infoTable:forEach(function(e: any)
					if found == nil and Obj.instanceOf(e, Button) then
						found = e
					end
				end)
				found:fireClick()
			end,
			pick = function(v)
				node(v):fireClick()
			end,
			buy = function(v)
				d.view:unlock(node(v).userObject)
			end,
			over = function(v)
				press(node(v), Type.enter, -1)
			end,
			out = function(v)
				press(node(v), Type.exit, -1)
			end,
			exit = function(v)
				press(d.view.infoTable, Type.exit, v)
			end,
			mouse = function(v)
				local at
				if v == 0 then
					at = Vec2.new(-100, -100)
				elseif v == 2 then
					at = Vec2.new(30, 300)
				else
					local e = if v == 1 then d.view.infoTable else node(v - 10)
					at = e:localToStageCoordinates(Vec2.new(e:getWidth() / 2, e:getHeight() / 2))
				end
				pointer.x, pointer.y = math.modf(at.x), (math.modf(at.y))
			end,
			hit = function()
				local e: any = Core.scene:hit(pointer.x, pointer.y, true)
				while e ~= nil and e ~= d.view and getmetatable(e.userObject) ~= TechTree.TechNode do
					e = e.parent
				end
				tell(if e == nil then "none" elseif e == d.view then "tree" else e.userObject.content.name)
			end,
			slide = function(v)
				pointer.x += v
				pointer.y += (math.modf(v / 2))
			end,
			down = function(v)
				Core.scene:touchDown(pointer.x, pointer.y, v, KeyCode.mouseLeft)
			end,
			drag = function(v)
				Core.scene:touchDragged(pointer.x, pointer.y, v)
			end,
			up = function(v)
				Core.scene:touchUp(pointer.x, pointer.y, v, KeyCode.mouseLeft)
			end,
			poke = function(v)
				press(d.view, Type.touchDown, v)
			end,
			scroll = function(v)
				press(d.view, Type.mouseMoved, -1)
				tell(Core.scene:getScrollFocus() == d.view, Core.scene:scrolled(0, v))
			end,
			view = function()
				local view, b = d.view, d.bounds
				tell(
					screens.bits(view.panX, view.panY, view.lastZoom, view.scaleX, b.x, b.y, b.width, b.height),
					view.moved
				)
			end,
			mobile = function(v)
				vars.mobile = v > 0
				d.view:rebuildAll()
			end,
			desktop = function(v)
				scenes.app.type = if v > 0
					then Application.ApplicationType.desktop
					else Application.ApplicationType.headless
			end,
			client = function(v)
				host.client = v > 0
				d.view:rebuildAll()
			end,
			researched = function(v)
				Vars.state.rules.researched:add(contents[v + 1])
			end,
			unlock = function(v)
				contents[v + 1]:unlock()
			end,
			reset = function()
				Events.fire(EventType.ResetEvent.new())
			end,
			debug = function(v)
				ResearchDialog.debugShowRequirements = v > 0
			end,
			key = function(v)
				tell(Core.scene:keyDown(if v > 0 then KeyCode.j else KeyCode.k))
			end,
			tall = function(v)
				scenes.screen.height = v
				Core.scene:resize(scenes.screen.width, v)
			end,
			root = function()
				local pref = d:getPrefRoot()
				tell(if pref == nil then "none" else pref.name, d.lastNode.name, Vars.state:getState().name)
			end,
			playing = function()
				Vars.state:set(GameState.State.playing)
			end,
			copper = function(v)
				Planets.serpulo.sectors:get(0).info.items:add(Items.copper, v)
			end,
			tell = function()
				for _, item in Vars.content:items() do
					local has = {}
					for i, id in SECTORS do
						has[i] = Planets.serpulo.sectors:get(id).info.items:get(item)
					end
					table.insert(has, Planets.erekir.sectors:get(0).info.items:get(item))
					table.sort(has)
					if has[1] ~= 0 or has[#has] ~= 0 then
						tell(item.name, `[{table.concat(has, ", ")}]`, d.items:get(item))
					end
				end
				local out = { `{d.items.total} ` }
				for _, content in contents do
					table.insert(out, if content:isUnlocked() then "1" else "0")
					for _, stack in content.techNode.finishedRequirements do
						local kept = Core.settings:getInt(`req-{content.name}-{stack.item.name}`)
						table.insert(out, ` {stack.amount} {kept} `)
					end
				end
				tell(table.concat(out))
			end,
		})
	end)
end

return keep({ Core, Vars }, {
	["what's needed is shown and paid as Java does"] = function()
		play("spend")
	end,

	["a client looks on as Java's does"] = function()
		play("client")
	end,

	["the pointer moves the tree and picks its nodes as Java's does"] = function()
		play("pointer")
	end,

	["a phone's taps do what Java's do"] = function()
		play("mobile")
	end,

	["another tree is chosen as Java does"] = function()
		play("trees")
	end,

	-- Upstream's begins 200 pixels below the middle, which a phone's screen here doesn't have.
	["on a phone's low screen the tree begins in view, and so are a node's details"] = function()
		hosted(function()
			local core, screen = Core :: any, scenes.screen
			local width, height, product = screen.width, screen.height, Scl.getProduct()
			core.scene = Scene.new()
			Tex.loadStyles()
			for _, content in unlockable() do
				content.alwaysUnlocked, content.unlocked = true, true
				content.uiIcon = (Core.atlas :: any):find("error")
			end
			vars.mobile = true
			-- How far the root's middle is above the buttons, and below the planet's name.
			local function room(tall: number, scale: number): (number, number, any)
				screen.width, screen.height = 800, tall
				Scl.setProduct(scale)
				core.scene:resize(800, tall)
				local d = ResearchDialog.new()
				d:rebuildTree(Planets.serpulo.techTree)
				d:show()
				core.scene:act(1)
				core.scene:act(1)
				local at = Vec2.new(d.view.width / 2 + d.view.panX, d.view.height / 2 + d.view.panY)
				local root = d.view:localToStageCoordinates(at)
				local buttons = d.buttons:localToStageCoordinates(Vec2.new(0, d.buttons.height))
				local title = d.titleTable:getChildren():first():localToStageCoordinates(Vec2.new(0, 0))
				local over, under = root.y - buttons.y, title.y - root.y
				return over, under, d
			end
			local ok, e = pcall(function()
				local over, under, phone = room(360, 0.56)
				assert.truthy(over > phone.nodeSize / 2, `the root is {over} above the buttons`)
				assert.truthy(under > phone.nodeSize / 2, `the root is {under} below the title`)
				-- The details of what is right below the root would end behind the buttons.
				local view = phone.view
				local shown = 0
				for _, button in view:getChildren() do
					local node = button.userObject
					if node ~= nil and node.parent == phone.root.node then
						view.panX, view.panY = 0, -72
						core.scene:act(1)
						button:fireClick()
						core.scene:act(1)
						core.scene:act(1)
						local info = view.infoTable
						shown += 1
						assert.truthy(info.height < view.height, `{node.content.name}: {info.height} high`)
						assert.truthy(info.y > -1, `{node.content.name}: the details end at {info.y}`)
						assert.truthy(
							info:getTop() < view.height + 1,
							`{node.content.name}: they begin at {info:getTop()}`
						)
					end
				end
				assert.truthy(shown > 2, `{shown} shown`)
				phone:remove()
				local _, _, window = room(600, 1)
				window:remove()
				assert.equal(window.view.panY, -200)
			end)
			screen.width, screen.height = width, height
			Scl.setProduct(product)
			if not ok then
				error(e, 0)
			end
		end)
	end,

	["with rests, what is unlocked lays out a tree that is shown, and a closed one as it is shown"] = function()
		hosted(function(host)
			local core = Core :: any
			core.scene = Scene.new()
			Tex.loadStyles()
			for _, content in unlockable() do
				content.alwaysUnlocked, content.unlocked = false, false
				content.uiIcon = (Core.atlas :: any):find("error")
			end
			host.client = true
			local posted: { () -> () } = {}
			local app: any = scenes.app
			local post = app.post
			function app.post(_: any, run: () -> ())
				table.insert(posted, run)
			end
			local d = ResearchDialog.new()
			d:switchTree(Planets.serpulo.techTree)
			local laid = 0
			local treeLayout = d.treeLayout
			rawset(d, "treeLayout", function(self: any)
				laid += 1
				treeLayout(self)
			end)
			local function unlock(content: any): number
				local before = laid
				content.unlocked = true
				-- What a client knows of its server's.
				vars.state.rules.researched:add(content)
				Events.fire(EventType.UnlockEvent.new(content))
				while #posted > 0 do
					(table.remove(posted, 1) :: () -> ())()
				end
				return laid - before
			end
			-- Which nodes the tree shows.
			local function shown(): string
				local names = {}
				for _, node in d.nodes do
					if node.visible then
						table.insert(names, node.node.content.name)
					end
				end
				return table.concat(names, " ")
			end
			local ok, e = pcall(function()
				assert.equal(unlock(Blocks.coreShard), 1, "upstream's lays it out")
				ResearchDialog.rests = true
				assert.equal(unlock(Blocks.conveyor), 0)
				d:show()
				local closed = shown()
				d:checkNodes(d.root)
				assert.equal(shown(), closed)
				assert.truthy(string.find(closed, "junction", 1, true) ~= nil, closed)
				assert.equal(unlock(Blocks.junction), 1)
			end)
			ResearchDialog.rests, app.post = false, post
			if not ok then
				error(e, 0)
			end
		end)
	end,

	["the game's trees are laid out as Java lays them out"] = function()
		hosted(function()
			local core = Core :: any
			core.scene = Scene.new()
			Tex.loadStyles()
			for _, content in unlockable() do
				content.alwaysUnlocked, content.unlocked = false, false
				content.uiIcon = (Core.atlas :: any):find("error")
			end
			local d = ResearchDialog.new()
			ordered(d)
			local n = 0
			for _, root in { Planets.serpulo.techTree, Planets.erekir.techTree } do
				for _, unlocked in { false, true } do
					n += 1
					local want = vectors.trees[n]
					root:each(function(node: any)
						node.content.alwaysUnlocked = unlocked or node == root or node.parent == root
					end)
					d:rebuildTree(root)
					local at, seen = {}, {}
					for _, node in d.nodes do
						table.insert(at, screens.bits(node.x, node.y))
						table.insert(
							seen,
							(if node.visible then "1" else "0") .. (if node.selectable then "1" else "0")
						)
					end
					assert.equal(d.nodes.size, want.nodes)
					assert.equal(table.concat(at, " "), want.at)
					assert.equal(table.concat(seen, " "), want.seen)
					assert.equal(screens.bits(d.bounds.x, d.bounds.y, d.bounds.width, d.bounds.height), want.bounds)
				end
			end
		end)
	end,
})
