--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of what covers the screen: plays a case of the whole scene, with a game to be in, as stage() of
-- tools/extract/VectorsUiMenus.java does. Its header says what the steps do.
local scenes = require("./scenes")
local screens = require("./screens")
local CallData = require("../src/core/gen/CallData")
local Button = require("../src/core/arc/scene/ui/Button")
local Core = require("../src/core/arc/Core") :: any
local EventType = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local Fonts = require("../src/core/ui/Fonts") :: any
local GameState = require("../src/core/core/GameState")
local JavaEnum = require("../src/core/java/JavaEnum")
local KeyCode = require("../src/core/arc/input/KeyCode")
local MenuResult = require("../src/core/ui/builder/MenuResult")
local Obj = require("../src/core/java/Obj")
local Table = require("../src/core/arc/scene/ui/layout/Table")
local UI = require("../src/core/core/UI")
local Vars = require("../src/core/Vars") :: any

export type Ops = { [string]: (number) -> () }

local stages = {} :: any

local bits = screens.bits
local told: { string } = {}

-- Whether the game is offline (0), a server (1) or a client (2).
stages.role = 0
-- The local player.
stages.me = { name = "me" }
-- What the atlas doesn't have, as the recorder's Atlas.absent.
stages.absent = {}

function stages.tell(...: any)
	for i = 1, select("#", ...) do
		local what = select(i, ...)
		table.insert(told, (if what == nil then "null" else tostring(what)) .. " ")
	end
end

-- What an argument of a packet or of a method is.
function stages.shown(x: any): string
	if x == nil then
		return "null"
	elseif x == stages.me or type(x) == "table" and x.isLocal ~= nil then
		return "me"
	elseif getmetatable(x) == MenuResult then
		local values = string.match(x:toString(), "values=(.*)}$")
		return `{x.tokenHi}:{x.tokenLo}{values}{x.result or "null"}`
	end
	return if type(x) == "table" then x.name else tostring(x)
end

-- Whether a packet's field is a float, which the recorder writes the bits of.
local function isFloat(call: string, field: string): boolean
	for _, overload in CallData[call] do
		if table.find(overload.params, `float {field}`) ~= nil then
			return true
		end
	end
	return false
end

local network = {
	active = function()
		return stages.role ~= 0
	end,
	server = function()
		return stages.role == 1
	end,
	client = function()
		return stages.role == 2
	end,
	send = function(_: any, packet: any, reliable: boolean)
		local has = {}
		for key, value in packet do
			if key ~= "call" then
				table.insert(has, `{key}={if isFloat(packet.call, key) then bits(value) else stages.shown(value)}`)
			end
		end
		table.sort(has)
		stages.tell("send", packet.call, `\{{table.concat(has, ", ")}}`, reliable)
	end,
}

-- Presses a button by its number among those in a group of the last tree.
function stages.press(within: any, number: number)
	local at = 0
	for i = 0, screens.count() - 1 do
		local e = screens.element(i)
		if Obj.instanceOf(e, Button) and (within == nil or e:isDescendantOf(within)) then
			if at == number then
				e:fireClick()
			end
			at += 1
		end
	end
end

-- Plays a case of the whole scene, with a game to be in, as the recorder's stage() does.
function stages.play(
	vectors: any,
	bundle: { [string]: string },
	steps: { any },
	build: (any) -> (),
	act: (number) -> (),
	ops: Ops?,
	absent: { [string]: boolean }?
)
	screens.hosted(vectors, function()
		local info: any = Table.new()
		local names = screens.names()
		stages.absent = absent or { cancel = true, ["net-cat"] = true, ["net-dog"] = true, nowhere = true }
		local atlas = Core.atlas
		local has, drawable = atlas.has, atlas.drawable
		function atlas.has(self: any, name: string): boolean
			return not stages.absent[name] and has(self, name)
		end
		function atlas.drawable(self: any, name: string): any
			return drawable(self, if stages.absent[name] then "error" else name)
		end
		function scenes.app.openURI(_: any, uri: string): boolean
			stages.tell("openURI", uri)
			return true
		end
		function scenes.app.setClipboardText(_: any, text: string)
			stages.tell("setClipboardText", text)
		end
		function scenes.pointer.getTextInput(_: any, i: any)
			stages.tell("getTextInput", i.title, i.message, i.text, i.numeric, i.maxLength, i.allowEmpty, i.multiline)
			i.accepted("typed")
			i.canceled()
		end
		Events.on(EventType.MenuOptionChooseEvent, function(e: any)
			stages.tell("event", stages.shown(e.player), e.menuId, e.option)
		end)
		Events.on(EventType.TextInputEvent, function(e: any)
			stages.tell("event", stages.shown(e.player), e.textInputId, e.text)
		end)
		Events.on(EventType.MenuBuilderOptionChooseEvent, function(e: any)
			stages.tell("event", stages.shown(e.player), e.menuId, stages.shown(e.result))
		end)

		local all: Ops = {
			tap = function(n)
				screens.element(n % screens.count()):fireClick()
			end,
			key = function(n)
				stages.tell(Core.scene:keyDown(KeyCode.all[n + 1]))
				Core.scene:keyUp(KeyCode.all[n + 1])
			end,
			type = function(n)
				stages.tell(Core.scene:keyTyped(n))
			end,
			state = function(n)
				Vars.state:set(JavaEnum.values(GameState.State)[n + 1])
			end,
			role = function(n)
				stages.role = n
			end,
			mobile = function(n)
				Vars.mobile = n > 0
			end,
			hud = function(n)
				Vars.ui.hudfrag.shownField = n > 0
			end,
			info = function(n)
				info.visibleField = n > 0
			end,
			buttons = function(n)
				local dialog = Core.scene:getDialog()
				if dialog ~= nil then
					stages.press(dialog, n)
				end
			end,
			clear = function()
				local children = Core.scene.root:getChildren()
				for _, e in children:copy() do
					if e ~= children:first() then
						e:remove()
					end
				end
			end,
		}
		all["do"] = function(n)
			act(n)
			stages.tell(Vars.ui:hasAnnouncement())
		end
		for name, op in ops or {} :: Ops do
			all[name] = op
		end

		stages.role = 0
		screens.play(steps, function(root)
			Vars.mobile = false
			Vars.state = GameState.new()
			Vars.net = network
			Vars.player = stages.me
			root:add(info):size(30, 41):get().name = "coreinfo"
			-- UI's constructor loads the fonts, which are here already.
			local loadFonts = Fonts.loadFonts
			Fonts.loadFonts = function() end
			local ui: any = UI.new()
			Fonts.loadFonts = loadFonts
			local showLabel = ui.showLabel
			function ui.showLabel(
				self: any,
				text: string?,
				id: number,
				duration: number,
				x: number,
				y: number,
				flags: number
			)
				if text == nil then
					showLabel(self, text, id, duration, x, y, flags)
				end
				stages.tell("label", text, id, bits(duration), bits(x), bits(y), flags)
			end
			ui.loadfrag = {
				hide = function()
					stages.tell("hide")
				end,
			}
			ui.hudfrag = {
				shownField = true,
				setHudText = function(_: any, text: string)
					stages.tell("setHudText", text)
				end,
				toggleHudText = function(_: any, on: boolean)
					stages.tell("toggleHudText", on)
				end,
				showToast = function(_: any, icon: any, text: string)
					stages.tell("showToast", `"{screens.named(names, icon)}"`, text)
				end,
			}
			Vars.ui = ui
			build(root)
		end, all, told, true)
	end, bundle)
end

return stages
