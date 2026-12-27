--!strict
-- Rodustry: original file (GPL-3.0).
-- A core that lands or starts, and an accelerator's that goes to another planet: what the client's parts show of LaunchAnimator.drawLaunch
-- at a part of its way, beside the same draw list as upstream's sprite batch draws it (batch.luau). Both on black, without the world.
--
--   local flights = Flights.open("core-shard", "serpulo", 640, 360)     the block that flies, and whose clouds it goes through
--   local look = flights.look("starts", 0.3)                            0: as it stands, 1: as far away as it gets
--   flights.close()
local roblox: any = require("@lune/roblox")

local batch = require("./batch")
local compare = require("./compare")
local Eye = require("./Eye")
local paint = require("./paint")

local Core = require("../../src/core/arc/Core") :: any
local Draw = require("../../src/core/arc/graphics/g2d/Draw") :: any
local DrawList = require("../../src/view/DrawList") :: any
local Layer = require("../../src/core/graphics/Layer") :: any
local Planets = require("../../src/core/content/Planets") :: any
local Vars = require("../../src/core/Vars") :: any

local Flights = {}

export type Look = { kept: paint.Picture, plain: paint.Picture, patches: { compare.Patch } }
export type Flights = { look: (way: string, part: number) -> Look, close: () -> () }

local function own(uri: string): string
	return uri
end

function Flights.open(name: string, planet: string, width: number, height: number): Flights
	local blocks = { { block = "core-shard", x = 8, y = 8 } }
	if name ~= "core-shard" then
		table.insert(blocks, { block = name, x = 24, y = 24 })
	end
	local eye = Eye.new({
		width = width,
		height = height,
		real = false,
		map = { width = 48, height = 48, blocks = blocks },
		rules = { waveTimer = false, canGameOver = false },
	})
	Vars.state.rules.cloudColor = Planets[planet].landCloudColor
	local spot = blocks[#blocks]
	local flier = Vars.world:tile(spot.x, spot.y).build
	local SpriteFrame = eye.host.load("roblox/client/render/SpriteFrame")
	local PartBackend = eye.host.load("roblox/client/render/PartBackend")
	local assets, pixelsOf = eye.stage.assets, eye.images.pixelsOf
	return {
		look = function(way: string, part: number): Look
			local renderer, camera = Vars.renderer, Core.camera
			renderer.launchAnimator, renderer.launching = flier, way == "starts"
			flier.cloudSeed = 0.37
			local duration = flier:launchDuration()
			renderer.landTime = if way == "starts" then duration * (1 - part) else duration * part
			renderer.camerascale = flier:zoomLaunch()
			local scale = renderer.camerascale
			camera.width, camera.height = width / scale, height / scale
			camera:update()

			local list, before = DrawList.new(), Core.batch
			Core.batch = list
			list:begin()
			Draw.reset()
			Draw.z(Layer.space)
			flier:drawLaunch()
			flier:drawLaunchGlobalZ()
			Draw.reset()
			list:finish()
			Core.batch = before
			renderer.launchAnimator, renderer.landTime = nil, 0

			local folder = roblox.Instance.new("Folder")
			local x, y = camera.position.x, camera.position.y
			local wide, high = camera.width / 2, camera.height / 2
			SpriteFrame.new(PartBackend.new(assets, folder)):show(list, x - wide, y - high, x + wide, y + high, scale)
			local view: any = { x = x, y = y, width = width, height = height, scale = scale }
			local kept = paint.draw(paint.read(folder, pixelsOf), view, pixelsOf)
			local plain = batch.draw(list, view, function(texture: string): paint.Pixels?
				local asset = assets:get(texture)
				return if asset ~= nil then pixelsOf(asset.image) else nil
			end)
			return {
				kept = kept,
				plain = plain,
				patches = compare.patches({ things = {}, picture = kept }, { things = {}, picture = plain }, view, own),
			}
		end,
		close = function()
			eye:close()
		end,
	}
end

return Flights
