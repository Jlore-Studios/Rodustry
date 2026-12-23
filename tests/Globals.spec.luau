--!strict
-- Rodustry: original file (GPL-3.0).
-- tests/globals.luau, which the runner holds every spec to, and what it lets a spec leave behind.
local ClickListener = require("../src/core/arc/scene/event/ClickListener") :: any
local Color = require("../src/core/arc/graphics/Color")
local ColorMapper = require("../src/core/world/ColorMapper")
local Colors = require("../src/core/arc/graphics/Colors")
local Core = require("../src/core/arc/Core")
local Draw = require("../src/core/arc/graphics/g2d/Draw") :: any
local EventType = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local Fonts = require("../src/core/ui/Fonts") :: any
local Groups = require("../src/core/gen/Groups")
local Icon = require("../src/core/gen/Icon")
local Locale = require("../src/core/java/Locale")
local MockApplication = require("../src/core/arc/mock/MockApplication") :: any
local MockGraphics = require("../src/core/arc/mock/MockGraphics") :: any
local Musics = require("../src/core/gen/Musics")
local Obj = require("../src/core/java/Obj")
local PathClock = require("../src/core/ai/PathClock")
local PerfCounter = require("../src/core/core/PerfCounter") :: any
local PowerNode = require("../src/core/world/blocks/power/PowerNode")
local Rect = require("../src/core/arc/math/geom/Rect")
local Sound = require("../src/core/arc/audio/Sound")
local Sounds = require("../src/core/gen/Sounds")
local Team = require("../src/core/game/Team") :: any
local Time = require("../src/core/arc/util/Time")
local Tooltips = (require("../src/core/arc/scene/ui/Tooltip") :: any).Tooltips
local Vars = require("../src/core/Vars")
local World = require("../src/core/core/World")
local assert = require("./assert")
local globals = require("./globals")
local keep = require("./keep")

local function has(changes: { string }, text: string): boolean
	for _, change in changes do
		if string.find(change, text, 1, true) then
			return true
		end
	end
	return false
end

return keep({ Vars, Core }, {
	["a field set, replaced or cleared is named, and put back"] = function()
		Vars.player = "before" :: any
		Core.camera = { "before" }
		local camera = Core.camera
		local before = globals.snapshot()
		assert.equal(globals.changes(before), {})
		Vars.headless = not Vars.headless
		Vars.player = nil
		Core.camera = { "after" }
		(Vars :: any).noSuchField = 1
		assert.equal(globals.changes(before), {
			"Core.camera is another one, and was a table",
			`Vars.headless is {Vars.headless}, and was {not Vars.headless}`,
			"Vars.noSuchField is 1, and was nil",
			"Vars.player is nil, and was before",
		})
		globals.restore(before)
		assert.equal(globals.changes(before), {})
		assert.truthy(rawequal(Core.camera, camera))
		assert.equal((Vars :: any).noSuchField, nil)
	end,

	["Vars.init changes the fields it is allowed to, all of them, and nothing else"] = function()
		local was = table.clone(Vars) :: any
		-- Made on the first call only.
		Vars.assetCacheDirectory = nil
		was.assetCacheDirectory = nil
		local before = globals.snapshot()
		Vars.init()
		local changed: { string } = {}
		for field, value in Vars :: any do
			if not rawequal(was[field], value) then
				table.insert(changed, field)
			end
		end
		table.sort(changed)
		assert.equal(changed, globals.MADE_BY_INIT)
		assert.equal(globals.changes(before), {})
	end,

	["a listener left or gone is named with the line that added it, and put back in its place"] = function()
		local heard: { string } = {}
		local class = EventType.PlayEvent
		local function first()
			table.insert(heard, "first")
		end
		Events.on(class, first)
		Events.on(class, function()
			table.insert(heard, "second")
		end)
		local before = globals.snapshot()

		Events.run(EventType.Trigger.shock, function() end)
		assert.equal(#globals.changes(before), 1)
		assert.truthy(has(globals.changes(before), "a listener of Trigger.shock is left, added at tests/Globals.spec:"))
		Events.remove(class, first)
		assert.truthy(has(globals.changes(before), "a listener of PlayEvent is gone, added at tests/Globals.spec:"))
		globals.restore(before)
		assert.equal(globals.changes(before), {})
		Events.fireAs(class, {})
		assert.equal(heard, { "first", "second" })

		Events.clear()
		assert.truthy(has(globals.changes(before), "a listener of PlayEvent is gone"))
		globals.restore(before)
		assert.equal(globals.changes(before), {})
	end,

	["what the watched modules listen for as they load is put back too"] = function()
		local before = globals.snapshot()
		globals.restore(before)
		local found = false
		for _, entry in globals.snapshot().entries do
			if
				rawequal(entry.class, EventType.ContentInitEvent) and string.find(entry.from, "src/core/Vars:", 1, true)
			then
				found = entry.stays
			end
		end
		assert.truthy(found, "the listener that makes Vars.emptyTile")
	end,

	["what a module listens for comes back though a spec clears the listeners after it loads"] = function()
		local before = globals.snapshot()
		-- Vars.init()'s stay as a module's do.
		local count = 0
		Vars.init()
		for _, entry in globals.snapshot().entries do
			count += if entry.stays then 1 else 0
		end
		Events.clear()
		globals.restore(before)
		local after = 0
		for _, entry in globals.snapshot().entries do
			after += if entry.stays then 1 else 0
		end
		assert.equal(after, count)
	end,

	["a world left behind is named by its constructor's listeners, and collect's are taken back"] = function()
		local before = globals.snapshot()
		local drop = Events.collect(function()
			World.new()
		end)
		assert.equal(#globals.changes(before), 3)
		assert.truthy(
			has(globals.changes(before), "a listener of WorldLoadEvent is left, added at src/core/core/World:")
		)
		drop()
		assert.equal(globals.changes(before), {})
	end,

	["the length of a frame is watched, whichever way it is set"] = function()
		Time.setDeltaProvider(function()
			return 1
		end)
		local before = globals.snapshot()
		Time.setDeltaProvider(function()
			return 0.5
		end)
		assert.equal(globals.changes(before), {
			"Time's delta provider gives 0.5, and gave 1",
			"Time.delta is 0.5, and was 1",
		})
		Time.delta = 1
		assert.equal(globals.changes(before), { "Time's delta provider gives 0.5, and gave 1" })
		globals.restore(before)
		assert.equal(globals.changes(before), {})
		Time.updateGlobal()
		assert.equal(Time.delta, 1)
	end,

	["the date is watched, and goes on from where it was"] = function()
		local before = globals.snapshot()
		local millis = Time.millis()
		Time.setMillis(millis + 5000)
		Time.updateGlobal()
		assert.equal(globals.changes(before), { "Time's date is moved by 5000 ms (Time.setMillis)" })
		local passed = Time.timeSinceMillis(millis + 5000)
		globals.restore(before)
		assert.equal(globals.changes(before), {})
		assert.equal(Time.millis(), millis + passed)
	end,

	["sounds, music, fonts and icons that are loaded are named, and unloaded again"] = function()
		local before = globals.snapshot()
		local sound, duo = Sound.new(), Sounds.shootDuo
		local id = Sounds.getSoundId(duo)
		Sounds.shootDuo = sound
		Sounds.registerSound(sound, id)
		Musics.menu = {}
		Fonts.def = {}
		local maps = Fonts.maps()
		maps.unicodeIcons:put("zz", 0xF000)
		maps.unicodeToName:put(0xF000, "zz")
		maps.stringIcons:put("zz", "z")
		maps.largeIcons:put("zz", {})
		Icon.warning = {}
		Icon.icons:put("warning", Icon.warning)
		Team.sharded.emoji = "x"
		local sounds: any = Sounds.maps().soundToId
		assert.equal(globals.changes(before), {
			"Fonts' largeIcons holds 1, and held 0",
			"Fonts' stringIcons holds 1, and held 0",
			"Fonts' unicodeIcons holds 1, and held 0",
			"Fonts' unicodeToName holds 1, and held 0",
			"Fonts.def is a table, and was nil",
			"Icon.icons holds 1, and held 0",
			"Icon.warning is a table, and was nil",
			"Musics.menu is another one, and was a table",
			"Sounds' idToSound holds 1, and held 0",
			`Sounds' soundToId holds {sounds.size}, and held {sounds.size - 1}`,
			"Sounds.shootDuo is another one, and was a table",
			"Team.sharded.emoji is x, and was ",
		})
		-- keep() puts them back without being told their modules.
		globals.restoreHidden(before)
		assert.equal(globals.changes(before), {})
		assert.truthy(rawequal(Sounds.shootDuo, duo))
		assert.equal({ Sounds.getSoundId(duo), Sounds.getSoundId(sound) }, { id, -1 })
		assert.truthy(rawequal(Sounds.getSound(id), Sounds.none))
		assert.equal(Fonts.getUnicode("zz"), 0)

		globals.restoreHidden(before)
		-- An IntMap has 0's value apart, and looking a sound up puts it there.
		Sounds.getSound(0)
		assert.equal(globals.changes(before), { "Sounds' idToSound holds 1, and held 0" })
		globals.restoreHidden(before)
		assert.equal(globals.changes(before), {})

		-- A map whose size stays is looked through.
		Sounds.registerSound(duo, 900)
		assert.equal(#globals.changes(before), 2)
		globals.restoreHidden(before)
		assert.equal(Sounds.getSoundId(duo), id)
	end,

	["identity hashes started again are named, and an object has its own again"] = function()
		local before = globals.snapshot()
		local id = Sounds.getSoundId(Sounds.shootDuo)
		assert.truthy(id >= 0)
		Obj.resetIdentities()
		assert.equal(Sounds.getSoundId(Sounds.shootDuo), -1, "its map can't find it")
		Obj.resetIdentities()
		assert.equal(globals.changes(before), { "identity hashes have started from 1 again (Obj.resetIdentities)" })
		globals.restoreHidden(before)
		assert.equal(globals.changes(before), {})
		assert.equal(Sounds.getSoundId(Sounds.shootDuo), id)
	end,

	["entities left in Groups and the statics that leak are named, and put back"] = function()
		local before = globals.snapshot()
		local maxRange, maxSteps = PowerNode.maxRange, PathClock.maxSteps
		PowerNode.maxRange = maxRange + 15
		PathClock.maxSteps = 7
		Groups.powerGraph:add({ remove = function() end } :: any)
		assert.equal(globals.changes(before), {
			`Groups.powerGraph holds 1, and held 0`,
			`PathClock.maxSteps is 7, and was {maxSteps}`,
			`PowerNode.maxRange is {maxRange + 15}, and was {maxRange}`,
		})
		globals.restoreHidden(before)
		assert.equal(globals.changes(before), {})
		assert.equal(PowerNode.maxRange, maxRange)
	end,

	["what any game leaves is as in a new process before the next spec"] = function()
		local app, graphics, batch = Core.app, Core.graphics, Core.batch
		Core.app, Core.graphics = MockApplication.new() :: any, MockGraphics.new() :: any
		Core.batch = { z = function() end } :: any
		Draw.z(30)
		Draw.scl(2, 3)
		Rect.tmp:set(1, 2, 3, 4)
		local tooltips = Tooltips.getInstance()
		tooltips.animations = true
		PerfCounter.ui:add(3e6)
		Colors.put("accent", Color.red)
		Locale.setDefault(Locale.new("fr"))
		ClickListener.clickedField = error
		local content, red = Vars.content, Color.red:rgba()
		local block = { mapColor = Color.red }
		Vars.content = {
			blocks = function(): any
				return { block }
			end,
		} :: any
		ColorMapper.load()
		Vars.content = content
		assert.equal(ColorMapper.get(red), block)
		local millis = Time.millis()
		Core.app, Core.graphics, Core.batch = app, graphics, batch

		globals.fresh()
		assert.truthy(rawequal(Core.batch, batch))
		assert.equal({ Draw.z(), Draw.xscl, Draw.yscl }, { 0, 1, 1 })
		assert.equal({ Rect.tmp.x, Rect.tmp.width }, { 0, 0 })
		assert.equal({ PerfCounter.ui.lastUpdateFrame, PerfCounter.ui.mean:getCount() }, { -1, 0 })
		assert.equal(Colors.get("accent"), nil)
		assert.truthy(ColorMapper.get(red) ~= block)
		assert.truthy(rawequal(Vars.content, content))
		assert.truthy(rawequal(Locale.getDefault(), Locale.ENGLISH))
		ClickListener.clickedField()
		assert.truthy(Time.timeSinceMillis(millis) >= 60000)
		assert.equal(Time.globalTime % 3600, 0)
		Core.app = MockApplication.new() :: any
		assert.truthy(not rawequal(Tooltips.getInstance(), tooltips))
		assert.equal(Tooltips.getInstance().animations, false)
		Core.app = app
		Tooltips.forgetInstance()
	end,

	["keep drops a test's listeners, however it ends"] = function()
		local before = globals.snapshot()
		local tests = keep({}, {
			passes = function()
				World.new()
			end,
			fails = function()
				World.new()
				error("the test's own error", 0)
			end,
		})
		tests.passes()
		assert.equal(globals.changes(before), {})
		assert.errors(tests.fails, "the test's own error")
		assert.equal(globals.changes(before), {})
	end,
})
