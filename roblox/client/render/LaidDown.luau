--!strict
-- Rodustry: original file (GPL-3.0).
-- Keeps what others are told until it is all to be done at once. A picture of a large fight takes longer to work out than a frame of the screen has. So
-- it is worked out in slices, what Roblox would be told is kept here meanwhile, and what is on the screen stays the picture before it, as a whole.
--
--   local later = LaidDown.new()
--   later:watch(backend, LaidDown.SPRITES)   what of an object is kept: by a method's name, how many arguments it has
--   later:hold()                          from now on those calls are kept. Nobody who makes them has to know
--   later:now(backend, "move")            the method itself, for what can't wait
--   later:add(run, a)                     keeps something else too
--   later:lay()                           does all of it, in the order in which it came, and keeps nothing more
--
-- An object that isn't held has its own methods, so nothing asks whether it is.
local LaidDown = {}
LaidDown.__index = LaidDown

-- What sprites are told (Backend). What `create` makes isn't shown until it is moved, so that is done at once.
LaidDown.SPRITES = table.freeze({
	setSize = 3,
	setFlip = 3,
	setPart = 5,
	setColor = 5,
	setCut = 5,
	setText = 2,
	hide = 1,
	destroy = 1,
	spare = 1,
	sizeGroup = 4,
	setInGroup = 10,
	colorInGroup = 4,
	dropGroup = 1,
	-- These have lists, which the caller goes on with, or an answer.
	move = 0,
	hideAll = 0,
	send = 0,
	setLook = 0,
}) :: { [string]: number }
-- And the images of chunks (FloorBaker).
LaidDown.IMAGES = table.freeze({ place = 2, drop = 1 }) :: { [string]: number }

type Watched = {
	object: any,
	methods: { [string]: number },
	-- What stands in for each method while it is held, the method itself, and what the object had of its own.
	keeps: { [string]: any },
	real: { [string]: any },
	own: { [string]: any },
}

export type LaidDown = typeof(setmetatable(
	{} :: {
		watched: { Watched },
		of: { [any]: Watched },
		held: boolean,
		-- The calls one after another: the function, how many arguments it has, and those.
		calls: { any },
		size: number,
		-- The host's: where the work can wait, and where what glides is now, by its number in the list (Glides).
		wait: (name: string?) -> (),
		places: () -> ({ number }?, { number }?),
	},
	LaidDown
))

function LaidDown.new(): LaidDown
	return setmetatable({
		watched = {},
		of = {},
		held = false,
		calls = {},
		size = 0,
		wait = function(_name: string?) end,
		places = function(): ({ number }?, { number }?)
			return nil, nil
		end,
	}, LaidDown)
end

-- What stands in for a method with so many arguments besides the object.
local function keeping(self: LaidDown, real: { [string]: any }, name: string, count: number): any
	local calls = self.calls
	if name == "move" then
		return function(object: any, sprites: { any }, places: { number }, n: number, hidden: { any }?, hides: number?)
			self:add(
				real.move,
				object,
				table.move(sprites, 1, n, 1, table.create(n)),
				table.move(places, 1, n * 4, 1, table.create(n * 4)),
				n,
				if hidden ~= nil and hides ~= nil then table.move(hidden, 1, hides, 1, table.create(hides)) else {},
				hides or 0
			)
		end
	elseif name == "hideAll" then
		return function(object: any, sprites: { any }, n: number)
			self:add(real.hideAll, object, table.move(sprites, 1, n, 1, table.create(n)), n)
		end
	elseif name == "send" then
		return function(object: any, parts: { any }, frames: { any })
			self:add(real.send, object, table.clone(parts), table.clone(frames))
		end
	elseif name == "setLook" then
		return function(object: any, sprite: any, look: any): boolean
			if not object:mayLook(sprite, look) then
				return false
			end
			self:add(real.setLook, object, sprite, look)
			return true
		end
	elseif count == 3 then
		return function(object: any, a: any, b: any, c: any)
			local at = self.size
			calls[at + 1], calls[at + 2], calls[at + 3], calls[at + 4], calls[at + 5], calls[at + 6] =
				real[name], 4, object, a, b, c
			self.size = at + 6
		end
	elseif count == 5 then
		return function(object: any, a: any, b: any, c: any, d: any, e: any)
			local at = self.size
			calls[at + 1], calls[at + 2], calls[at + 3], calls[at + 4] = real[name], 6, object, a
			calls[at + 5], calls[at + 6], calls[at + 7], calls[at + 8] = b, c, d, e
			self.size = at + 8
		end
	end
	return function(object: any, ...: any)
		self:add(real[name], object, ...)
	end
end

function LaidDown.watch(self: LaidDown, object: any, methods: { [string]: number })
	if self.of[object] ~= nil then
		return
	end
	local real, keeps = {}, {}
	for name, count in methods do
		keeps[name] = keeping(self, real, name, count)
	end
	local watched = { object = object, methods = methods, keeps = keeps, real = real, own = {} }
	self.of[object] = watched
	table.insert(self.watched, watched)
end

function LaidDown.hold(self: LaidDown)
	self.held = true
	for _, watched in self.watched do
		local object, real, own = watched.object, watched.real, watched.own
		for name in watched.methods do
			-- A backend doesn't have all of them.
			real[name], own[name] = object[name], rawget(object, name)
			if real[name] ~= nil then
				object[name] = watched.keeps[name]
			end
		end
	end
end

function LaidDown.now(self: LaidDown, object: any, name: string): any
	return if self.held then self.of[object].real[name] else object[name]
end

-- None of the arguments may be nil.
function LaidDown.add(self: LaidDown, run: any, ...: any)
	local calls, at, count = self.calls, self.size, select("#", ...)
	calls[at + 1], calls[at + 2] = run, count
	for n = 1, count do
		calls[at + 2 + n] = (select(n, ...))
	end
	self.size = at + 2 + count
end

function LaidDown.lay(self: LaidDown)
	if not self.held then
		return
	end
	self.held = false
	for _, watched in self.watched do
		local object, own = watched.object, watched.own
		for name in watched.methods do
			if watched.real[name] ~= nil then
				object[name] = own[name]
			end
		end
	end
	local calls, size = self.calls, self.size
	self.size = 0
	local at = 1
	while at <= size do
		local run, count = calls[at], calls[at + 1]
		if count == 4 then
			run(calls[at + 2], calls[at + 3], calls[at + 4], calls[at + 5])
		elseif count == 6 then
			run(calls[at + 2], calls[at + 3], calls[at + 4], calls[at + 5], calls[at + 6], calls[at + 7])
		else
			run(table.unpack(calls, at + 2, at + 1 + count))
		end
		at += 2 + count
	end
	table.clear(calls)
end

return LaidDown
