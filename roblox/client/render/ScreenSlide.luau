--!strict
-- Rodustry: original file (GPL-3.0).
-- Shows what a player drags about or scrolls as a whole (src/view/Slide), which is a step of its pane's list. Its sprites lie in a frame of their own
-- at the step's place in the list, over what came before it and under what comes after. While it is only dragged, Roblox hears of that frame alone. A
-- list that is scrolled is seen through another one, which clips it, and each sprite of it stays what it is as rows come and go.
--
--   slide:begin()         before a pane is shown
--   sprites.onStep        hands it the step
--   slide:finish()        after: takes it off the screen if there was none
--
-- A pane has one for each such step: ScreenSlide.of(slides, step) is the one for it, or nil if there is to be another.
local ScreenBackend = require("./ScreenBackend")
local SpriteFrame = require("./SpriteFrame")

local ScreenSlide = {}
ScreenSlide.__index = ScreenSlide

-- How far a sprite of a list may be from where it was and still be the same one, in pixels (SpriteFrame's near): it is right there.
local NEAR = 1
-- What a pane that isn't moved has, whose list says nothing of it.
local PLAIN = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }

export type ScreenSlide = typeof(setmetatable(
	{} :: {
		-- The pane's.
		sprites: SpriteFrame.SpriteFrame,
		backend: ScreenBackend.ScreenBackend,
		own: SpriteFrame.SpriteFrame,
		options: SpriteFrame.Options,
		-- What it shows, and how many white images there were then.
		slide: any,
		version: number,
		made: number,
		stepped: boolean,
	},
	ScreenSlide
))

function ScreenSlide.new(
	layer: ScreenBackend.ScreenBackend,
	sprites: SpriteFrame.SpriteFrame,
	options: SpriteFrame.Options
): ScreenSlide
	local backend = layer:layer()
	-- Its own: `near` is by what it shows.
	options = table.clone(options)
	return setmetatable({
		sprites = sprites,
		backend = backend,
		own = SpriteFrame.new(backend :: any, options),
		options = options,
		slide = nil :: any,
		version = 0,
		made = 0,
		stepped = false,
	}, ScreenSlide)
end

-- The one that showed it last, or else one that shows nothing now.
function ScreenSlide.of(slides: { ScreenSlide }, step: any): ScreenSlide?
	local free: ScreenSlide? = nil
	for _, one in slides do
		if one.slide == step.slide then
			return one
		elseif free == nil and not one.stepped and not one.backend.seen then
			free = one
		end
	end
	return free
end

function ScreenSlide.begin(self: ScreenSlide)
	self.stepped = false
end

function ScreenSlide.show(self: ScreenSlide, step: any)
	self.stepped = true
	local sprites, backend, slide = self.sprites :: any, self.backend, step.slide
	backend:lift(sprites.levels:over(nil, slide))
	backend:stack(true, backend.order)
	backend:look(step.window)
	local m = sprites.transform or PLAIN
	local scaleX, scaleY = m[1], m[5]
	backend:slide(math.round(step.x * scaleX), math.round(step.y * scaleY))
	local whites = sprites.options.whites
	local made = if whites ~= nil then whites.made else 0
	if self.slide ~= slide or self.version ~= step.version or self.made ~= made then
		self.slide, self.version, self.made = slide, step.version, made
		local window = step.window
		self.options.near = if window ~= nil then NEAR else nil
		self.own.outerLevels.deep = if window ~= nil then window.y + window.height else nil
		self.own:show(
			slide.list,
			slide.left * scaleX + m[7],
			slide.bottom * scaleY + m[8],
			slide.right * scaleX + m[7],
			slide.top * scaleY + m[8]
		)
	end
end

-- Of a pane that was shown.
function ScreenSlide.finish(self: ScreenSlide)
	if not self.stepped then
		self.backend:stack(false, self.backend.order)
	end
end

return ScreenSlide
