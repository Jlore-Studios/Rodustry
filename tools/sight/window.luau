--!strict
-- Rodustry: original file (GPL-3.0).
-- The whole client's interface beside upstream's: the Roblox objects that it has left on the screen, and what upstream's scene draws in one
-- frame from nothing, all of it, as its sprite batch shows it.
--
--   Window.playing("phone", function(it, look) ... end)()     as screens.playing
--   look.now()         what differs as it stands, with what is drawn now: the scene isn't acted again
--   look.anew()        with all that the scene has acted, laid out and drawn once more, which shows what a pane has missed
--   look.forced(acts)  either of these, after the client has drawn every pane once more too: what is left isn't late
local roblox = require("@lune/roblox")

local Images = require("./images")
local gui = require("./gui")
local items = require("./items")
local listed = require("./listed")
local paint = require("./paint")
local players = require("../../tests/roblox/players")
local screens = require("../../tests/roblox/screens")

local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local DrawList = require("../../src/view/DrawList") :: any
local MenuRenderer = require("../../src/core/graphics/MenuRenderer") :: any
local Panes = require("../../src/view/Panes") :: any
local Scl = require("../../src/core/arc/scene/ui/layout/Scl") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any
local guis = require("../../tests/roblox/guis")

local Window = {}

export type Look = {
	patches: { items.Patch },
	shown: { items.Item },
	wanted: { items.Item },
	unknown: { [string]: number },
	width: number,
	height: number,
}
export type Looks = {
	now: () -> Look,
	anew: () -> Look,
	forced: (acts: boolean) -> Look,
	images: Images.Images,
}

-- Runs something as if no time went by.
local function still(run: () -> ())
	local graphics = Core.graphics
	local seconds, ticks = graphics.deltaTime, Time.delta
	graphics.deltaTime, Time.delta = 0, 0
	local ok, fault = xpcall(run :: () -> any, debug.traceback)
	graphics.deltaTime, Time.delta = seconds, ticks
	if not ok then
		error(fault, 0)
	end
end

-- What upstream draws: all of its scene, into one list.
local function whole(acts: boolean): any
	local list, scene, before = DrawList.new(), Core.scene, Core.batch
	list:begin()
	local panes = scene.panes
	scene.panes, Core.batch = nil, list
	local ok, fault = pcall(still, function()
		Draw.reset()
		if acts then
			scene:act()
		end
		scene:draw()
	end)
	scene.panes, Core.batch = panes, before
	if not ok then
		error(fault, 0)
	end
	list:finish()
	return list
end

-- And those of tests/roblox/screens.luau.
Window.SIZES = {
	-- As low as a window beside another program's.
	low = { width = 1100, height = 420, edges = { 0, 0, 0, 0 }, fingers = false },
	upright = { width = 393, height = 852, edges = { 0, 59, 0, 34 }, fingers = true },
} :: { [string]: screens.Size }

function Window.playing(
	which: string | screens.Size,
	test: (it: screens.Screens, look: Looks) -> (),
	options: { real: boolean?, scale: number?, fingers: boolean? }?
): () -> ()
	local given = options or {}
	local size: any = if type(which) == "string" then Window.SIZES[which] or screens.SIZES[which] else which
	return function()
		local images: Images.Images = nil :: any
		-- What the client has drawn into buffers.
		local drawn: any = nil
		local before, menu = screens.dress, MenuRenderer.render
		if which ~= "window" or given.scale ~= nil then
			-- The menu's background is one image, which is held to upstream's at the window's size, where its tiles are on whole pixels.
			MenuRenderer.render = function() end
		end
		local loadSettings = Vars.loadSettings
		if given.scale ~= nil then
			-- As if the player had chosen it before they started the game.
			Vars.loadSettings = function()
				loadSettings()
				Core.settings:put("uiscale", given.scale)
				Scl.setProduct(given.scale / 100)
			end
		end
		screens.dress = function(player: players.Player)
			local world = player.world
			images = Images.new(world, given.real ~= false and Images.packed())
			local module = world.load("roblox/client/render/Images")
			local make = module.new
			module.new = function(...: any): any
				drawn = make(...)
				return drawn
			end
			if images.text ~= nil then
				world.replicated.RodustryImages = { value = images.text }
			else
				-- Made up as each is asked for.
				local assets = world.load("roblox/client/render/Assets")
				local new = assets.new
				assets.new = function(): any
					local made = new()
					made.assets = images.assets
					return made
				end
				world.replicated.RodustryImages = { value = "" }
			end
		end
		local ok, fault = pcall(function()
			screens.playing(size, function(it)
				-- The planets are globe.luau's.
				Vars.renderer.planets.render = function() end
				local shown = it.shown
				local assets = shown.player.world.load("roblox/client/render/Assets")
				local all = if images.text ~= nil then assets.parse(images.text) else images.assets
				local letters: { [string]: paint.Pixels } = {}
				local function letter(text: string): paint.Pixels?
					if text == " " or text == "" then
						return nil
					end
					local known = letters[text]
					if known == nil then
						known = images.pixelsOf(`glyph:{text}`) :: paint.Pixels
						letters[text] = known
					end
					return known
				end
				local known: { [string]: paint.Pixels } = {}
				-- One table for each image, by which its things are told apart.
				local function pixelsOf(uri: string): paint.Pixels?
					local pixels = images.pixelsOf(uri)
					local last = known[uri]
					if pixels ~= nil and last ~= nil and last.data == pixels.data then
						return last
					elseif pixels ~= nil then
						known[uri] = pixels
					end
					return pixels
				end
				local function look(acts: boolean): Look
					local width, height = Core.graphics:getWidth(), Core.graphics:getHeight()
					local screen = guis.of(shown.player.parent)
					local own = gui.items(screen, width, height, {
						image = function(object: any): paint.Pixels?
							local named, uri = pcall(function(): any
								return object.Image
							end)
							if not named or uri == nil or uri == "" then
								local fine, content = pcall(function(): any
									return object.ImageContent
								end)
								uri = if fine and content ~= nil then content.Uri else nil
							end
							return if uri ~= nil then pixelsOf(uri) else nil
						end,
						letter = letter,
						wide = function(label: any, text: string): number
							if text == "" then
								return 0
							end
							local service = shown.player.world.services.TextService
							return service:GetTextSize(text, label.TextSize, label.Font, roblox.Vector2.new(1e5, 1e5)).X
						end,
					})
					local wanted, unknown = listed.items(whole(acts), width, height, {
						texture = function(texture: any): (paint.Pixels?, number, number, number, number)
							if texture.name == "framebuffer" then
								local image = drawn:find(texture)
								if image == nil then
									return nil, 0, 0, 1, 1
								end
								local wide, high = image.Size.X, image.Size.Y
								return { width = wide, height = high, data = image.data }, 0, 0, wide, high
							end
							local asset = all[texture.name]
							if asset == nil then
								return nil, 0, 0, 1, 1
							end
							local pixels = pixelsOf(asset.image)
							return pixels, asset.left or 0, asset.top or 0, asset.width, asset.height
						end,
						letter = letter,
					})
					return {
						patches = items.differ(own, wanted, width, height),
						shown = own,
						wanted = wanted,
						unknown = unknown,
						width = width,
						height = height,
					}
				end
				test(it, {
					images = images,
					now = function(): Look
						return look(false)
					end,
					anew = function(): Look
						return look(true)
					end,
					forced = function(acts: boolean): Look
						Panes.KEEPS = false
						local moves = Panes.moves
						Panes.moves = function()
							return true
						end
						local fine, thrown = pcall(shown.frame, 2, 0)
						Panes.moves, Panes.KEEPS = moves, true
						if not fine then
							error(thrown, 0)
						end
						return look(acts)
					end,
				})
			end, given.fingers)()
		end)
		screens.dress, Vars.loadSettings, MenuRenderer.render = before, loadSettings, menu
		if not ok then
			error(fault, 0)
		end
	end
end

return Window
