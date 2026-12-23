--!strict
-- Rodustry: derived from Arc extensions/flabel/src/arc/flabel/FLabel.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the texts are strings.

-- An extension of Label that progressively shows the text as if it was being typed in real time, and allows the use of tokens
-- in the following format: {TOKEN=PARAMETER}.
-- Code taken and ported from https://github.com/rafaskb/typing-label
--
-- The translation:
-- - getText, getOriginalText and restart deal in strings, and setText(text, modifyOriginalText) is one method: true if it's
--   left out. skipToTheEnd(ignoreEvents = true, ignoreEffects = false) is one too.
-- - A glyph's offsets are ints, so what an effect adds to one is cut to a whole number, as Java's += does.
local Align = require("../util/Align")
local Class = require("../../java/Class")
local Color = require("../graphics/Color")
local FConfig = require("./FConfig")
local FGlyph = require("./FGlyph")
local FParser = require("./FParser")
local IntSeq = require("../struct/IntSeq")
local JavaString = require("../../java/JavaString")
local Label = require("../scene/ui/Label")
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local ObjectMap = require("../struct/ObjectMap")
local Pools = require("../util/pooling/Pools")
local Seq = require("../struct/Seq")

local band = bit32.band
local f32 = Num.f32

local TokenCategory = FParser.TokenCategory
local NEW_LINE = string.byte("\n")

local FLabel: any = setmetatable({}, Label)
FLabel.__index = FLabel
FLabel.__newindex = (Label :: any).__newindex

export type FLabel = any

local function resetState(self: any)
	self.textSpeed = FConfig.defaultSpeedPerChar
	self.charCooldown = self.textSpeed
	self.rawCharIndex = -2 -- All chars, including color codes
	self.glyphCharIndex = -1 -- Only renderable chars, excludes color codes
	self.glyphCharCompensation = 0
	self.cachedGlyphCharIndex = -1 -- Last glyphCharIndex sent to the cache
	self.lastLayoutX = 0
	self.lastLayoutY = 0
	self.parsed = false
	self.paused = false
	self.ended = false
	self.skipping = false
	self.ignoringEvents = false
	self.ignoringEffects = false
end

function FLabel.construct(self: any, text: any)
	Label.construct(self, text)

	-- Collections
	self.variables = ObjectMap.new()
	self.tokenEntries = Seq.new()

	-- Config
	self.clearColor = Color.new(FConfig.defaultClearColor)
	self.listener = nil
	self.forceMarkupColor = FConfig.forceColorMarkupByDefault

	-- Internal state
	self.originalText = ""
	self.glyphCache = Seq.new()
	self.glyphRunCapacities = IntSeq.new()
	self.offsetCache = IntSeq.new()
	self.layoutLineBreaks = IntSeq.new()
	self.activeEffects = Seq.new()
	resetState(self)
	self.defaultToken = ""

	self:saveOriginalText()
end

function FLabel.new(text: any): FLabel
	local self = setmetatable({}, FLabel)
	FLabel.construct(self, text)
	return self
end

-- Modifies the text of this label. If the char progression is already running, it's highly recommended to use restart(text)
-- instead.
--
-- modifyOriginalText: Flag determining if the original text should be modified as well. If false, only the display text is
-- changed while the original text is untouched.
function FLabel.setText(self: FLabel, newText: any, modifyOriginalText: boolean?)
	Label.setText(self, newText)
	if modifyOriginalText ~= false and self.originalText ~= nil then
		self:saveOriginalText()
	end
end

-- Similar to getText(), but returns the original text with all the tokens unchanged.
function FLabel.getOriginalText(self: FLabel): string
	return self.originalText
end

-- Copies the content of getText() to the original text with all tokens unchanged.
function FLabel.saveOriginalText(self: FLabel)
	self.originalText = self:getText()
end

-- Restores the original text with all tokens unchanged to this label. Make sure to call parseTokens() to parse the tokens
-- again.
function FLabel.restoreOriginalText(self: FLabel)
	Label.setText(self, self.originalText)
	self.parsed = false
end

-- Returns the FListener associated with this label. May be nil.
function FLabel.getTypingListener(self: FLabel): any
	return self.listener
end

-- Sets the FListener associated with this label, or nil to remove the current one.
function FLabel.setTypingListener(self: FLabel, listener: any)
	self.listener = listener
end

-- Returns a Color instance with the color to be used on CLEARCOLOR tokens. Modify this instance to change the token color.
-- Default value is specified by FConfig.defaultClearColor.
function FLabel.getClearColor(self: FLabel): any
	return self.clearColor
end

-- Sets whether or not this instance should enable markup color by force. See FConfig.forceColorMarkupByDefault.
function FLabel.setForceMarkupColor(self: FLabel, forceMarkupColor: boolean)
	self.forceMarkupColor = forceMarkupColor
end

-- Returns the default token being used in this label. Defaults to empty string.
function FLabel.getDefaultToken(self: FLabel): string
	return self.defaultToken
end

-- Sets the default token being used in this label. This token will be used before the label's text, and after each {RESET}
-- call. Useful if you want a certain token to be active at all times without having to type it all the time.
function FLabel.setDefaultToken(self: FLabel, defaultToken: string?)
	self.defaultToken = defaultToken or ""
	self.parsed = false
end

-- Parses all tokens of this label. Use this after setting the text and any variables that should be replaced.
function FLabel.parseTokens(self: FLabel)
	self:setText(self:getDefaultToken() .. self:getText(), false)
	FParser.parseTokens(self)
	self.parsed = true
end

-- Skips the char progression to the end, showing the entire label. Useful for when users don't want to wait for too long.
--
-- ignoreEvents: If true, the default, skipped events won't be reported to the listener.
-- ignoreEffects: If true, all text effects will be instantly cancelled. False by default.
function FLabel.skipToTheEnd(self: FLabel, ignoreEvents: boolean?, ignoreEffects: boolean?)
	self.skipping = true
	self.ignoringEvents = ignoreEvents ~= false
	self.ignoringEffects = ignoreEffects == true
end

-- Cancels calls to skipToTheEnd(). Useful if you need to restore the label's normal behavior at some event after skipping.
function FLabel.cancelSkipping(self: FLabel)
	if self.skipping then
		self.skipping = false
		self.ignoringEvents = false
		self.ignoringEffects = false
	end
end

-- Returns whether or not this label is paused.
function FLabel.isPaused(self: FLabel): boolean
	return self.paused
end

-- Pauses this label's character progression.
function FLabel.pause(self: FLabel)
	self.paused = true
end

-- Resumes this label's character progression.
function FLabel.resume(self: FLabel)
	self.paused = false
end

-- Returns whether or not this label's char progression has ended.
function FLabel.hasEnded(self: FLabel): boolean
	return self.ended
end

-- Restarts this label with the given text, or the original one, and starts the char progression right away. All tokens are
-- automatically parsed.
function FLabel.restart(self: FLabel, newText: any?)
	if newText == nil then
		newText = self:getOriginalText()
	end

	-- Reset cache collections
	Pools.freeAll(self.glyphCache)
	self.glyphCache:clear()
	self.glyphRunCapacities:clear()
	self.offsetCache:clear()
	self.layoutLineBreaks:clear()
	self.activeEffects:clear()

	-- Reset state
	resetState(self)

	-- Set new text
	self:setText(newText)
	self:invalidate()

	-- Parse tokens
	self.tokenEntries:clear()
	self:parseTokens()
end

-- Returns an ObjectMap with all the variable names and their respective replacement values.
function FLabel.getVariables(self: FLabel): any
	return self.variables
end

-- Registers a variable and its respective replacement value to this label.
function FLabel.setVariable(self: FLabel, var: string, value: string?)
	self.variables:put(JavaString.toUpperCase(var), value)
end

-- Registers a set of variables and their respective replacement values to this label.
function FLabel.setVariables(self: FLabel, variableMap: any)
	self.variables:clear()
	variableMap:each(function(key: string, val: string)
		self.variables:put(JavaString.toUpperCase(key), val)
	end)
end

-- Removes all variables from this label.
function FLabel.clearVariables(self: FLabel)
	self.variables:clear()
end

-- Processes the tokens at the current index.
local function processTokens(self: any)
	local tokenEntries, activeEffects = self.tokenEntries, self.activeEffects
	while tokenEntries.size > 0 and tokenEntries:peek().index == self.rawCharIndex do
		local entry = tokenEntries:pop()
		local token, category = entry.token, entry.category

		-- Process tokens
		if category == TokenCategory.speed then
			self.textSpeed = entry.floatValue
		elseif category == TokenCategory.wait then
			self.glyphCharIndex -= 1
			self.glyphCharCompensation += 1
			self.charCooldown = f32(self.charCooldown + entry.floatValue)
		elseif category == TokenCategory.skip then
			if entry.stringValue ~= nil then
				self.rawCharIndex += JavaString.length(entry.stringValue)
			end
		elseif category == TokenCategory.event then
			if self.listener ~= nil and not self.ignoringEvents then
				self.listener:event(entry.stringValue)
			end
		elseif category == TokenCategory.effectStart or category == TokenCategory.effectEnd then
			-- End all effects of the same type
			for _, effect in activeEffects do
				if effect.indexEnd < 0 and effect.endToken == token then
					effect.indexEnd = self.glyphCharIndex - 1
				end
			end

			-- Create new effect if necessary
			if category == TokenCategory.effectStart then
				entry.effect.indexStart = self.glyphCharIndex
				activeEffects:add(entry.effect)
			end
		end
	end
end

-- Proccess char progression according to current cooldown and process all tokens in the current index.
local function processCharProgression(self: any)
	-- Keep a counter of how many chars we're processing in this tick.
	local charCounter = 0
	local glyphCache, layoutLineBreaks = self.glyphCache, self.layoutLineBreaks

	-- Process chars while there's room for it
	while self.skipping or self.charCooldown < 0 do
		-- Apply compensation to glyph index, if any
		if self.glyphCharCompensation ~= 0 then
			if self.glyphCharCompensation > 0 then
				self.glyphCharIndex += 1
				self.glyphCharCompensation -= 1
			else
				self.glyphCharIndex -= 1
				self.glyphCharCompensation += 1
			end

			-- Increment cooldown and wait for it
			self.charCooldown = f32(self.charCooldown + self.textSpeed)
			continue
		end

		-- Increase raw char index
		self.rawCharIndex += 1

		-- Get next character and calculate cooldown increment
		local safeIndex = Mathf.clampInt(self.glyphCharIndex + 1, 0, glyphCache.size - 1)
		local primitiveChar = 0 -- Null character by default
		if glyphCache.size > 0 then
			primitiveChar = band(glyphCache:get(safeIndex).id, 0xffff)
			local intervalMultiplier = FConfig.intervalMultipliersByChar:get(primitiveChar, 1)
			self.charCooldown = f32(self.charCooldown + f32(self.textSpeed * intervalMultiplier))
		end

		-- If char progression is finished, or if text is empty, notify listener and abort routine
		local textLen = JavaString.length(self:getText())
		if textLen == 0 or self.rawCharIndex >= textLen then
			if not self.ended then
				self.ended = true
				self.skipping = false
				if self.listener ~= nil then
					self.listener:end_()
				end
			end
			return
		end

		-- Detect layout line breaks
		local isLayoutLineBreak = false
		if layoutLineBreaks:contains(self.glyphCharIndex) then
			layoutLineBreaks:removeValue(self.glyphCharIndex)
			isLayoutLineBreak = true
		end

		-- Increase glyph char index for all characters, except new lines.
		if self.rawCharIndex >= 0 and primitiveChar ~= NEW_LINE and not isLayoutLineBreak then
			self.glyphCharIndex += 1
		end

		-- Process tokens according to the current index
		processTokens(self)

		-- Increment char counter
		charCounter += 1

		-- Break loop if this was our first glyph to prevent glyph issues.
		if self.glyphCharIndex == -1 then
			self.charCooldown = self.textSpeed
			break
		end

		-- Break loop if enough chars were processed
		charCounter += 1
		local charLimit = FConfig.charLimitPerFrame
		if not self.skipping and charLimit > 0 and charCounter > charLimit then
			self.charCooldown = self.textSpeed
			break
		end
	end
end

function FLabel.act(self: FLabel, delta: number)
	Label.act(self, delta)

	-- Force token parsing
	if not self.parsed then
		self:parseTokens()
	end

	-- Update cooldown and process char progression
	if self.skipping or (not self.ended and not self.paused) then
		if not self.skipping then
			self.charCooldown = f32(self.charCooldown - delta)
		end
		if self.skipping or self.charCooldown < 0 then
			processCharProgression(self)
		end
	end

	-- Restore glyph offsets
	local activeEffects, glyphCache, offsetCache = self.activeEffects, self.glyphCache, self.offsetCache
	if activeEffects.size > 0 then
		for i = 0, glyphCache.size - 1 do
			local glyph = glyphCache:get(i)
			glyph.xoffset = offsetCache:get(i * 2)
			glyph.yoffset = offsetCache:get(i * 2 + 1)
		end
	end

	-- Apply effects
	if not self.ignoringEffects then
		for i = activeEffects.size - 1, 0, -1 do
			local effect = activeEffects:get(i)
			effect:update(delta)
			local start = effect.indexStart
			local stop = if effect.indexEnd >= 0 then effect.indexEnd else self.glyphCharIndex

			-- If effect is finished, remove it
			if effect:isFinished() then
				activeEffects:removeInt(i)
				continue
			end

			-- Apply effect to glyph
			for j = math.max(0, start), math.min(self.glyphCharIndex, stop, glyphCache.size - 1) do
				effect:apply(self, glyphCache:get(j), j, delta)
			end
		end
	end
end

function FLabel.remove(self: FLabel): boolean
	Pools.freeAll(self.glyphCache)
	self.glyphCache:clear()
	return Label.remove(self)
end

-- Reallocate glyph clones according to the updated GlyphLayout. This should only be called when the text or the layout
-- changes.
local function layoutCache(self: any)
	local cache = self:getFontCache()
	local layout = Label.getGlyphLayout(self)
	local runs = layout.runs
	local glyphCache, offsetCache, layoutLineBreaks = self.glyphCache, self.offsetCache, self.layoutLineBreaks

	-- Reset layout line breaks
	layoutLineBreaks:clear()

	-- Store GlyphRun sizes and count how many glyphs we have
	local glyphCount = 0
	self.glyphRunCapacities:setSize(runs.size)
	for i, run in runs do
		local size = run.glyphs.size
		self.glyphRunCapacities:set(i, size)
		glyphCount += size
	end

	-- Make sure our cache array can hold all glyphs
	if glyphCache.size < glyphCount then
		glyphCache:setSize(glyphCount)
		offsetCache:setSize(glyphCount * 2)
	end

	-- Clone original glyphs with independent instances
	local index = -1
	local lastY = 0
	for _, run in runs do
		local glyphs = run.glyphs
		for j = 0, glyphs.size - 1 do
			-- Detect and store layout line breaks
			if not Mathf.equal(run.y, lastY) then
				lastY = run.y
				layoutLineBreaks:add(index)
			end

			-- Increment index
			index += 1

			-- Get clone glyph
			local clone = nil
			if index < glyphCache.size then
				clone = glyphCache:get(index)
			end
			if clone == nil then
				clone = Pools.obtain(FGlyph, FGlyph.new)
				glyphCache:set(index, clone)
			end
			clone:set(glyphs:get(j))
			clone.width = Num.toInt(f32(clone.width * self:getFontScaleX()))
			clone.height = Num.toInt(f32(clone.height * self:getFontScaleY()))
			clone.xoffset = Num.toInt(f32(clone.xoffset * self:getFontScaleX()))
			clone.yoffset = Num.toInt(f32(clone.yoffset * self:getFontScaleY()))
			clone.run = run

			-- Store offset data
			offsetCache:set(index * 2, clone.xoffset)
			offsetCache:set(index * 2 + 1, clone.yoffset)

			-- Replace glyph in original array
			glyphs:set(j, clone)
		end
	end

	-- Remove exceeding glyphs from original array
	local glyphCountdown = self.glyphCharIndex
	for _, run in runs do
		local glyphs = run.glyphs
		if glyphs.size < glyphCountdown then
			glyphCountdown -= glyphs.size
			continue
		end

		for j = 0, glyphs.size - 1 do
			if glyphCountdown < 0 then
				glyphs:removeRange(j, glyphs.size - 1)
				break
			end
			glyphCountdown -= 1
		end
	end

	-- Pass new layout with custom glyphs to FontCache
	cache:setText(layout, self.lastLayoutX, self.lastLayoutY)
end

function FLabel.layout(self: FLabel)
	-- --- SUPERCLASS IMPLEMENTATION (but with accessible getters instead) ---
	local cache = self:getFontCache()
	local text = self:getText()
	local layout = Label.getGlyphLayout(self)
	local lineAlign = self:getLineAlign()
	local labelAlign = self:getLabelAlign()
	local style = self:getStyle()

	local font = cache:getFont()
	local oldScaleX, oldScaleY = font:getScaleX(), font:getScaleY()
	if self.fontScaleChanged then
		font:getData():setScale(self:getFontScaleX(), self:getFontScaleY())
	end

	local wrap = self.wrap and self.ellipsis == nil
	if wrap then
		local prefHeight = self:getPrefHeight()
		if prefHeight ~= self.lastPrefHeight then
			self.lastPrefHeight = prefHeight
			self:invalidateHierarchy()
		end
	end

	local width, height = self:getWidth(), self:getHeight()
	local background = style.background
	local x, y = 0, 0
	if background ~= nil then
		x = background:getLeftWidth()
		y = background:getBottomHeight()
		width = f32(width - f32(background:getLeftWidth() + background:getRightWidth()))
		height = f32(height - f32(background:getBottomHeight() + background:getTopHeight()))
	end

	-- If the text can span multiple lines, determine the text's actual size so it can be aligned within the label.
	layout:setText(font, text, 0, JavaString.length(text), Color.white, width, lineAlign, wrap, self.ellipsis)
	local textWidth, textHeight = layout.width, layout.height

	if band(labelAlign, Align.left) == 0 then
		if band(labelAlign, Align.right) ~= 0 then
			x = f32(x + f32(width - textWidth))
		else
			x = f32(x + f32(f32(width - textWidth) / 2))
		end
	end

	local flipped = font:isFlipped()
	if band(labelAlign, Align.top) ~= 0 then
		y = f32(y + (if flipped then 0 else f32(height - textHeight)))
		y = f32(y + style.font:getDescent())
	elseif band(labelAlign, Align.bottom) ~= 0 then
		y = f32(y + (if flipped then f32(height - textHeight) else 0))
		y = f32(y - style.font:getDescent())
	else
		y = f32(y + f32(f32(height - textHeight) / 2))
	end
	if not flipped then
		y = f32(y + textHeight)
	end

	-- Don't set the layout or cache now, since we progressively update both over time.
	if self.fontScaleChanged then
		font:getData():setScale(oldScaleX, oldScaleY)
	end

	-- --- END OF SUPERCLASS IMPLEMENTATION ---

	-- Store coordinates passed to FontCache
	self.lastLayoutX = x
	self.lastLayoutY = y

	-- Perform cache layout operation, where the magic happens
	Pools.freeAll(self.glyphCache)
	self.glyphCache:clear()
	layoutCache(self)
end

-- Adds cached glyphs to the active FontCache as the char index progresses.
local function addMissingGlyphs(self: any)
	-- Add additional glyphs to layout array, if any
	local glyphLeft = self.glyphCharIndex - self.cachedGlyphCharIndex
	if glyphLeft < 1 then
		return
	end

	-- Get runs
	local layout = Label.getGlyphLayout(self)
	local runs = layout.runs

	-- Iterate through GlyphRuns to find the next glyph spot
	local glyphCount = 0
	for runIndex = 0, self.glyphRunCapacities.size - 1 do
		local runCapacity = self.glyphRunCapacities:get(runIndex)
		if glyphCount + runCapacity < self.cachedGlyphCharIndex then
			glyphCount += runCapacity
			continue
		end

		-- Get run and increase glyphCount up to its current size
		local glyphs = runs:get(runIndex).glyphs
		glyphCount += glyphs.size

		-- Next glyphs go here
		while glyphLeft > 0 do
			-- Skip run if this one is full
			if runCapacity == glyphs.size then
				break
			end

			-- Put new glyph to this run
			self.cachedGlyphCharIndex += 1
			local glyph = self.glyphCache:get(self.cachedGlyphCharIndex)
			glyphs:add(glyph)

			-- Cache glyph's vertex index
			glyph.internalIndex = glyphCount

			-- Advance glyph count
			glyphCount += 1
			glyphLeft -= 1

			-- Notify listener about char progression
			if self.listener ~= nil then
				self.listener:onChar(band(glyph.id, 0xffff))
			end
		end
	end
end

function FLabel.draw(self: FLabel)
	Label.validate(self)
	addMissingGlyphs(self)

	-- Update cache with new glyphs
	local cache = self:getFontCache()
	cache:setText(self:getGlyphLayout(), self.lastLayoutX, self.lastLayoutY)

	-- Tint glyphs
	for _, glyph in self.glyphCache do
		if glyph.internalIndex >= 0 and glyph.color ~= nil then
			cache:setColors(glyph.color, glyph.internalIndex, glyph.internalIndex + 1)
		end
	end

	Label.draw(self)
end

Class.define(FLabel, { name = "arc.flabel.FLabel", kind = "class", super = "arc.scene.ui.Label", opaque = true })

return table.freeze(FLabel) :: any
