--!strict
-- Rodustry: original file (GPL-3.0).
-- The map over the whole screen, step by step against Java's: the "minimap" cases of
-- tools/extract/VectorsUnitsFragments.java, a written one and random ones, with a stand-in for what draws on it.
local Core = require("../../../../src/core/arc/Core") :: any
local fragments = require("../../../fragments")
local InputEvent = require("../../../../src/core/arc/scene/event/InputEvent")
local keep = require("../../../keep")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local MinimapFragment = require("../../../../src/core/ui/fragments/MinimapFragment")
local Num = require("../../../../src/core/java/Num")
local TextField = require("../../../../src/core/arc/scene/ui/TextField")
local Texture = require("../../../../src/core/arc/graphics/Texture")
local Tiles = require("../../../../src/core/world/Tiles")
local Vars = require("../../../../src/core/Vars") :: any
local World = require("../../../../src/core/core/World")

local tell, bits = fragments.tell, fragments.bits
local f32 = Num.f32
local Type = InputEvent.InputEventType

local function play(name: string)
	local Binding = require("../../../../src/core/input/Binding") :: any
	local chatting, control, menu = false, false, false
	local typed: ((string) -> ())? = nil
	local map: any = nil
	fragments.client = true
	Vars.mobile = false

	local input = Core.input
	input.keyTap = function(_self: any, key: any): boolean
		return key == Binding.menu and menu
	end
	input.ctrl = function(): boolean
		return control
	end
	-- MockInput's: every touch is at the same time
	input.getCurrentEventTime = function(): number
		return 0
	end
	Vars.ui = {
		chatfrag = {
			shown = function(): boolean
				return chatting
			end,
		},
		showTextInput = function(_self: any, title: string, text: string, length: number, def: string, confirmed: any)
			tell("showTextInput", title, text, length, def)
			typed = confirmed
		end,
	}
	Vars.control = {
		input = {
			panCamera = function(_self: any, to: any)
				tell("panCamera", bits(to.x), bits(to.y))
			end,
		},
	}
	Vars.renderer = {
		minimap = {
			getTexture = function(): any
				return map
			end,
			drawEntities = function(_self: any, x: number, y: number, w: number, h: number, full: boolean)
				tell("drawEntities", bits(x), bits(y), bits(w), bits(h), full)
			end,
		},
	}
	local world: any = setmetatable({ tiles = Tiles.new(50, 40) }, World)
	Vars.world = world
	local dead = false
	Vars.player = {
		x = 100,
		y = 60,
		dead = function(): boolean
			return dead
		end,
	}
	local f = MinimapFragment.new()
	local other: any = nil

	local function fire(kind: any, at: number, pointer: number, key: any, scroll: number?)
		local event = InputEvent.new()
		event.type = kind
		event.pointer = pointer
		event.keyCode = key
		event.stageX, event.stageY = at // 1000, at % 1000
		event.scrollAmountX, event.scrollAmountY = 0, scroll or 0
		f.elem:fire(event)
		tell("handled", event.handled)
	end
	local function touch(kind: any, pointer: number, key: any): (number) -> ()
		return function(v)
			fire(kind, v, pointer, key)
		end
	end

	fragments.play(name, function(root)
		f:build(root)
		other = TextField.new("abc")
		root:add(other)
	end, {
		toggle = function()
			f:toggle()
		end,
		gone = function()
			f:hide()
		end,
		texture = function(v)
			map = nil
			if v > 0 then
				map = Texture.new("page1", if v == 1 then 50 else 30, if v == 1 then 40 else 70)
				map.page = 1
			end
		end,
		world = function(v)
			world.tiles = Tiles.new(v // 1000, v % 1000)
		end,
		dead = function(v)
			dead = v > 0
		end,
		at = function(v)
			Vars.player.x, Vars.player.y = v, f32(v / 3)
		end,
		down = touch(Type.touchDown, 0, KeyCode.mouseLeft),
		drag = touch(Type.touchDragged, 0, KeyCode.mouseLeft),
		up = touch(Type.touchUp, 0, KeyCode.mouseLeft),
		down2 = touch(Type.touchDown, 1, KeyCode.mouseLeft),
		drag2 = touch(Type.touchDragged, 1, KeyCode.mouseLeft),
		up2 = touch(Type.touchUp, 1, KeyCode.mouseLeft),
		downRight = touch(Type.touchDown, 0, KeyCode.mouseRight),
		dragRight = touch(Type.touchDragged, 0, KeyCode.mouseRight),
		upRight = touch(Type.touchUp, 0, KeyCode.mouseRight),
		scroll = function(v)
			fire(Type.scrolled, 100100, 0, nil, v)
		end,
		ping = function(v)
			fire(Type.keyDown, v, 0, Binding.ping.value.key)
		end,
		key = function(v)
			fire(Type.keyDown, v, 0, KeyCode.f12)
		end,
		typed = function()
			if typed ~= nil then
				typed("abc :play: tap")
			end
		end,
		control = function(v)
			control = v > 0
		end,
		menu = function(v)
			menu = v > 0
		end,
		mobile = function(v)
			Vars.mobile = v > 0
		end,
		chat = function(v)
			chatting = v > 0
		end,
		client = function(v)
			fragments.client = v > 0
		end,
		focus = function(v)
			Core.scene:setKeyboardFocus(if v > 0 then other else nil)
			Core.scene:setScrollFocus(nil)
		end,
		tell = function()
			tell(
				f:shown(),
				bits(f.panx),
				bits(f.pany),
				bits(f.zoom),
				bits(f.lastZoom),
				Core.scene:getKeyboardFocus() == f.elem,
				Core.scene:getScrollFocus() == f.elem
			)
		end,
	})
end

local function played(from: number, to: number): () -> ()
	return function()
		fragments.hosted(function()
			for i = from, to do
				play(`minimap{i}`)
			end
		end)
	end
end

return keep({ Core, Vars }, {
	["the map is dragged, zoomed, pinged and drawn as Java's"] = played(0, 0),
	["and through random steps"] = played(1, 2),
})
