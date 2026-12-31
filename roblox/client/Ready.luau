--!strict
-- Rodustry: original file (GPL-3.0).
-- A place of the world that is made ready to be seen while another one is on the screen (Stage.prepare): its floor, its buildings, its units and all
-- that moves there stand in the world, where the camera isn't, so that it only has to turn to them (Stage.swap).
--
--   local next = Ready.new(spot, view, list, furnish)   the place, a WorldView and a DrawList of its own, and what gives a list all that it needs
--   next:piece()                                        one of the game's frames, in which nothing else of the world is drawn: one piece of it
--   next.whole                                          whether all of it is there
--
-- A camera that is put to another place makes all of that in one frame, 800,000 calls of the game's functions and as many sprites as the place has. Here
-- a piece is, in this order:
--
--   - a chunk of the floor drawn into its list (FloorRenderer.cacheAhead), or a square or a chunk of the buildings (BlockRenderer.cacheAhead);
--   - the whole place drawn into the list, once, as any picture of the game's;
--   - COMES of its sprites, and an image of a chunk of its floor, until none is missing. The list stays the same for that, so the place looks as it did
--     then until the camera is there, and the first picture after that brings it up to date.
--
-- What a piece works out waits at the end of a slice as all of the game's frame does (Breaks.slice), and its slices are SECONDS long at most.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Breaks = require("./Breaks")
local clean = require("./clean")
local WorldView = require("./render/WorldView")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core = rodustry:WaitForChild("core")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local FloorRenderer = require(core:WaitForChild("graphics"):WaitForChild("FloorRenderer")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Ready = {}
Ready.__index = Ready

-- How many sprites come in a piece.
Ready.COMES = 100
-- How many seconds of one of Roblox's frames a piece may take, up to the next place to wait at.
Ready.SECONDS = 0.004

-- Where the camera will be and how much it will see, in world units.
export type Spot = { name: string, x: number, y: number, width: number, height: number }

export type Ready = typeof(setmetatable(
	{} :: {
		spot: Spot,
		view: WorldView.WorldView,
		list: any,
		furnish: (list: any, view: WorldView.WorldView) -> (),
		-- The world that it is a place of.
		tiles: any,
		-- Whether all that the list is drawn from is there, whether it is drawn, and whether it was shown for the first time.
		cached: boolean,
		drawn: boolean,
		begun: boolean,
		whole: boolean,
		-- How many pieces there were.
		pieces: number,
	},
	Ready
))

function Ready.new(
	spot: Spot,
	view: WorldView.WorldView,
	list: any,
	furnish: (list: any, view: WorldView.WorldView) -> ()
): Ready
	view:makes(Ready.COMES)
	return setmetatable({
		spot = spot,
		view = view,
		list = list,
		furnish = furnish,
		tiles = Vars.world.tiles,
		cached = false,
		drawn = false,
		begun = false,
		whole = false,
		pieces = 0,
	}, Ready)
end

-- Runs what goes by the camera as if it was there already.
local function there(self: Ready, run: () -> ())
	local camera, renderer, spot, batch = Core.camera, Vars.renderer, self.spot, Core.batch
	local x, y, width, height = camera.position.x, camera.position.y, camera.width, camera.height
	local scale, target = renderer.camerascale, renderer.targetscale
	camera.position:set(spot.x, spot.y)
	camera.width, camera.height = spot.width, spot.height
	renderer.camerascale = scale * width / spot.width
	renderer.targetscale = renderer.camerascale
	camera:update()
	Core.batch = self.list
	local ok, fault = xpcall(run :: () -> any, debug.traceback)
	Core.batch = batch
	camera.position:set(x, y)
	camera.width, camera.height = width, height
	renderer.camerascale, renderer.targetscale = scale, target
	camera:update()
	if not ok then
		clean(self.list)
		error(fault, 0)
	end
end

-- Whether there was still something to be got for the list.
local function caches(): boolean
	local blocks, jumps = Vars.renderer.blocks, FloorRenderer.jumps
	-- One chunk, and not all that are missing.
	FloorRenderer.jumps = false
	local ok, more = pcall(function(): boolean
		return blocks.floor:cacheAhead(true) or blocks:cacheAhead()
	end)
	FloorRenderer.jumps = jumps
	if not ok then
		error(more, 0)
	end
	return more
end

local function piece(self: Ready)
	local list, view, width = self.list, self.view, Core.graphics:getWidth()
	if not self.cached then
		there(self, function()
			self.cached = not caches()
		end)
	elseif not self.drawn then
		there(self, function()
			local renderer = Vars.renderer
			self.furnish(list, view)
			list:begin()
			getmetatable(renderer).draw(renderer)
			list:finish()
		end)
		self.drawn = true
	elseif not self.begun then
		self.begun = true
		view:show(list, width, 0)
		self.whole = view.settled
	else
		view:more(list, width)
		self.whole = view.settled
	end
end

function Ready.piece(self: Ready)
	if self.whole then
		return
	end
	self.pieces += 1
	Breaks.small(function()
		piece(self)
	end, Ready.SECONDS)
end

return Ready
