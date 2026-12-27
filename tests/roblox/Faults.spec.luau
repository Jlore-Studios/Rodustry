--!strict
-- Rodustry: original file (GPL-3.0).
-- What the whole client (clients.luau) does when something in it fails: HostApplication.step.

local assert = require("../assert")
local clients = require("./clients")
local Color = require("../../src/core/arc/graphics/Color") :: any
local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local KeyCode = require("../../src/core/arc/input/KeyCode") :: any
local players = require("./players")
local Rect = require("../../src/core/arc/math/geom/Rect") :: any
local ScissorStack = require("../../src/core/arc/graphics/g2d/ScissorStack") :: any
local Vars = require("../../src/core/Vars") :: any

local tests = {}

-- What the log says of frames that failed.
local function faults(player: players.Player): { string }
	local out = {}
	for _, text in player.world.warnings do
		if string.find(text, "a frame failed", 1, true) ~= nil then
			table.insert(out, text)
		end
	end
	return out
end

tests["a frame that fails is said once, and the game goes on"] = clients.playing(false, function(shown: clients.Shown)
	local player = shown.player
	shown.load()
	-- Its sprites are counted below, and one that flies into the menu's picture meanwhile would be two more.
	Vars.ui.menufrag.renderer.flyers = 0
	shown.frame(30)
	shown.fails = true

	-- What a key does fails, in the middle of a picture. The key is over, and so is all that the picture had set.
	local pressed, objects = 0, shown.objects()
	local act = Core.scene.act
	Core.scene.act = function(...: any)
		act(...)
		if Core.input:keyTap(KeyCode.f7) then
			pressed += 1
			ScissorStack.push(Rect.new(10, 10, 20, 20))
			Draw.color(Color.red)
			Draw.zTransform(function()
				return 5
			end)
			error("a broken button", 0)
		end
	end
	player.uis.InputBegan:fire(players.event("Keyboard", "F7"), false)
	shown.frame(5)
	Core.scene.act = nil
	assert.equal(pressed, 1)
	assert.equal(#faults(player), 1)
	assert.truthy(string.find(faults(player)[1], "a broken button", 1, true))
	assert.equal(pcall(ScissorStack.pop), false)
	assert.equal(shown.objects(), objects)
	assert.truthy(shown.reads("Play"))
	assert.equal(player.kicked, nil)

	-- A sprite that fails among the world's sorted draws does no more.
	local renderer = Vars.renderer
	local update = renderer.update
	renderer.update = function()
		renderer.update = update
		Draw.sort(true)
		error("a broken effect", 0)
	end
	shown.frame(5)
	assert.equal(#faults(player), 2)
	assert.truthy(string.find(faults(player)[2], "a broken effect", 1, true))
	assert.equal(shown.objects(), objects)
	assert.equal(player.kicked, nil)

	-- And when every frame fails, it is over.
	Core.scene.act = function()
		error("no more", 0)
	end
	for _ = 1, 300 do
		assert.equal(player.kicked, nil)
		shown.frame(1)
	end
	assert.truthy(player.kicked ~= nil)
	assert.equal(#faults(player), 3)
	player.kicked = nil
	shown.frame(1)
	assert.equal(player.kicked, nil)
	Core.scene.act = nil
end)

tests["a frame that waits for the server holds the next ones"] = clients.playing(false, function(shown: clients.Shown)
	shown.load()
	shown.frame(30)
	local waiting: thread? = nil
	local frames, after = 0, 0
	Core.app:post(function()
		waiting = coroutine.running()
		coroutine.yield()
		after = frames
	end)
	Core.app:addListener({
		update = function()
			frames += 1
		end,
	})
	local first = coroutine.create(shown.frame)
	assert.truthy(coroutine.resume(first, 1))
	assert.equal(coroutine.status(first), "suspended")
	assert.equal(frames, 1)
	shown.frame(5)
	assert.equal(frames, 1)
	assert.truthy(coroutine.resume(waiting :: thread))
	assert.equal(after, 1)
	shown.frame(5)
	assert.equal(frames, 6)
end)

tests["a game that can't start stops"] = clients.playing(false, function(shown: clients.Shown)
	shown.fails = true
	Core.assets.update = function()
		error("no assets", 0)
	end
	shown.frame(3)
	assert.truthy(shown.player.kicked ~= nil)
	assert.equal(#faults(shown.player), 1)
end)

return keep({ Vars, Core, FileSystem }, tests)
