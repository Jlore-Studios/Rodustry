--!strict
-- Rodustry: original file (GPL-3.0).
-- For the specs of the dialogs of logic and content: plays the cases of tools/extract/VectorsSystemsDialogs.java, whose
-- header has the format, on tests/dialogs.luau.
local fs = require("@lune/fs")
local dialogs = require("./dialogs")
local json = require("../tools/json")
local scenes = require("./scenes")
local screens = require("./screens")
local Affine2 = require("../src/core/arc/math/Affine2")
local ContentLoader = require("../src/core/core/ContentLoader")
local ContentInfoDialog = require("../src/core/ui/dialogs/ContentInfoDialog")
local Core = require("../src/core/arc/Core") :: any
local DataManager = require("../src/core/mod/DataManager") :: any
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local Image = require("../src/core/arc/scene/ui/Image")
local ImageButton = require("../src/core/arc/scene/ui/ImageButton")
local InputEvent = require("../src/core/arc/scene/event/InputEvent")
local Obj = require("../src/core/java/Obj")
local TextButton = require("../src/core/arc/scene/ui/TextButton")
local Time = require("../src/core/arc/util/Time") :: any
local UnlockableContent = require("../src/core/ctype/UnlockableContent")
local Vec2 = require("../src/core/arc/math/geom/Vec2")
local Vars = require("../src/core/Vars") :: any

local logicdialogs = {} :: any

local vectors: any = nil

-- The vectors, with each step's tree as tests/dialogs.luau has it.
function logicdialogs.vectors(): any
	if vectors ~= nil then
		return vectors
	end
	local read = json.decode(fs.readFile("data/upstream/vectors/logicdialogs.json"))
	local function whole(packed: any): any
		if packed == 0 then
			return 0
		end
		local node = table.clone(read.elements[packed[1] + 1])
		if node.children ~= nil then
			node.children = {}
			for i = 2, #packed do
				node.children[i - 1] = whole(packed[i])
			end
		end
		return node
	end
	for _, steps in read.cases do
		for _, step in steps do
			step[3] = whole(step[3])
		end
	end
	vectors = read
	return read
end

-- What the last file chooser was asked.
logicdialogs.asked = nil :: any
-- The contents that are said to be patched.
logicdialogs.patched = {} :: { [any]: boolean }
-- Whether the database is shown a few of the contents.
logicdialogs.few = true

local tell = dialogs.tell

local FakeUI: any = {}
FakeUI.__index = FakeUI
function FakeUI.loadAnd(_self: any, call: () -> ())
	tell("load")
	call()
end
function FakeUI.showInfoFade(_self: any, info: string)
	tell("fade " .. info)
end
function FakeUI.showException(_self: any, a: any, b: any)
	tell(if b == nil then "exception" else "exception " .. a)
end

-- Tells the transform when it isn't what it was.
local last = Affine2.new()
local function moved()
	local now = Affine2.new():set(Draw.trans())
	if
		now.m00 == last.m00
		and now.m01 == last.m01
		and now.m02 == last.m02
		and now.m10 == last.m10
		and now.m11 == last.m11
		and now.m12 == last.m12
	then
		return
	end
	last:set(now)
	tell("at " .. screens.bits(now.m00, now.m01, now.m02, now.m10, now.m11, now.m12))
end

local STEPS: { [string]: (number) -> () } = {
	text = function(v)
		dialogs.nth(TextButton, v):fireClick()
	end,
	image = function(v)
		dialogs.nth(ImageButton, v):fireClick()
	end,
	icon = function(v)
		dialogs.nth(Image, v):fireClick()
	end,
	over = function(v)
		screens.pointer(dialogs.nth(Image, v), InputEvent.InputEventType.enter)
	end,
	held = function(v)
		scenes.pointer.held = v > 0
	end,
	console = function(v)
		Core.settings:put("console", v > 0)
	end,
	mobile = function(v)
		Vars.mobile = v > 0
	end,
	time = function(v)
		Time.globalTime = v
	end,
	acts = function(v)
		for _ = 1, v do
			Core.scene:act(0.019999999552965164)
		end
	end,
	mouse = function(v)
		scenes.pointer.x, scenes.pointer.y = v // 1000, v % 1000
	end,
}

-- What every case starts from, but for what its build sets.
local function prepare()
	table.clear(logicdialogs.patched)
	logicdialogs.few = true
	logicdialogs.asked = nil
	last:idt()
	scenes.pointer.held, scenes.pointer.x, scenes.pointer.y = false, 0, 0
	function scenes.screen.setSystemCursor(_self: any, cursor: any)
		tell("cursor " .. cursor:toString())
	end
	for _, name in { "draw", "drawVertices" } do
		local draw = Core.batch[name]
		Core.batch[name] = function(...: any)
			moved()
			draw(...)
		end
	end
	local content = Vars.content
	for _, seq in content:getContentMap() do
		for _, u in seq do
			if Obj.instanceOf(u, UnlockableContent) then
				local icon = Core.atlas:find(`{u:getContentType().name}-{u.name}`)
				u.uiIcon, u.fullIcon = icon, icon
				u.localizedName = u.name
				u.description, u.details, u.credit = nil, nil, nil
				u.unlocked = u.id % 38 == 7
				u.alwaysUnlocked = false
			end
		end
	end
	Vars.content = setmetatable({
		getContentMap = function(_self: any): any
			if not logicdialogs.few then
				return content:getContentMap()
			end
			local out = {}
			for i, seq in content:getContentMap() do
				out[i] = seq:select(function(c: any): boolean
					return c.id % 38 == 0 or c.id % 38 == 7 or c.name == "duo"
				end)
			end
			return out
		end,
	}, { __index = content })
	scenes.pointer.mouseReturn = Vec2.new()
	Vars.ui = setmetatable({ content = ContentInfoDialog.new() }, FakeUI)
	Vars.player = nil
	Vars.mobile = false
	local data = DataManager.new()
	function data.isPatched(_self: any, some: any): boolean
		return logicdialogs.patched[some] == true
	end
	Vars.state.data = data
	Vars.platform = {
		showFileChooser = function(_self: any, params: any)
			tell(
				`chooser {params.openField} {params.titleField} {params.fileName} {table.concat(
					params.extensionsField,
					","
				)}`
			)
			logicdialogs.asked = params
		end,
	}
	function Vars.net.server(): boolean
		return false
	end
	Time.globalTime = 0
end

-- Makes the game's content, to be changed as a case likes. A spec that calls it keeps Vars.
function logicdialogs.content()
	Vars.init()
	Vars.initWorld()
	Vars.content = ContentLoader.new()
	Vars.content:createBaseContent()
	Vars.content:init()
end

-- Plays a case: build makes its dialogs, and ops are its own steps. For a test that has called content(), in
-- tests/keep.luau's of Core, Vars and Time.
function logicdialogs.play(case: string, build: () -> (), ops: { [string]: (number) -> () })
	local all: { [string]: (number) -> () } = table.clone(STEPS)
	for name, op in ops do
		all[name] = op
	end
	dialogs.play(case, function()
		prepare()
		build()
	end, all, logicdialogs.vectors())
end

return logicdialogs
