--!strict
-- Rodustry: original file (GPL-3.0).
-- Log (src/core/arc/util/Log.luau): levels, formatting with and without colors, and the handlers.
local assert = require("../../../assert")
local ColorCodes = require("../../../../src/core/arc/util/ColorCodes")
local Log = require("../../../../src/core/arc/util/Log")
local Throwable = require("../../../../src/core/java/Throwable")

-- Runs fn with a logger that records each line as "level: text", colors off, then puts Log back.
local function capture(level: Log.LogLevel, fn: () -> ()): { string }
	local lines = {}
	local oldLogger, oldLevel, oldColors = Log.logger, Log.level, Log.useColors
	Log.logger = function(l: Log.LogLevel, text: string)
		table.insert(lines, `{l.name}: {text}`)
	end
	Log.level = level
	Log.useColors = false
	local ok, err = pcall(fn)
	Log.logger, Log.level, Log.useColors = oldLogger, oldLevel, oldColors
	if not ok then
		error(err, 0)
	end
	return lines
end

return {
	["a line below the level is dropped"] = function()
		local lines = capture(Log.LogLevel.warn, function()
			Log.debug("d")
			Log.info("i")
			Log.warn("w")
			Log.err("e")
		end)
		assert.equal(table.concat(lines, "|"), "warn: w|err: e")
		assert.equal(#capture(Log.LogLevel.none, function()
			Log.err("e")
		end), 0)
	end,

	["each call formats its arguments, and a single value is its string"] = function()
		local lines = capture(Log.LogLevel.debug, function()
			Log.info("@ of @", { 3, "x" })
			Log.debug(nil)
			Log.info(12)
			Log.info("@ stays")
			Log.infoList({ 1, "a", true })
			Log.infoTag("Tag", "text")
			Log.errTag("E", "bad")
			Log.warn("w @", { 1.5 })
		end)
		assert.equal(
			table.concat(lines, "|"),
			"info: 3 of x|debug: null|info: 12|info: @ stays|info: 1 a true |info: [Tag] text|err: [E] bad|warn: w 1.5"
		)
	end,

	["infoList does nothing below its level"] = function()
		assert.equal(#capture(Log.LogLevel.warn, function()
			Log.infoList({ 1 })
		end), 0)
	end,

	["errThrowable logs a stack trace, after the text when there is one"] = function()
		local th = Throwable.new("java.lang.RuntimeException", "boom")
		local lines = capture(Log.LogLevel.info, function()
			Log.errThrowable(th)
			Log.errThrowable("while loading", th)
		end)
		assert.equal(lines[1], "err: " .. th:printStackTrace())
		assert.equal(lines[2], "err: while loading: " .. th:printStackTrace())
	end,

	["addColors puts each code's escape in, and removeColors takes the codes out"] = function()
		assert.equal(Log.addColors("&lrred&fr"), ColorCodes.lightRed .. "red" .. ColorCodes.reset)
		assert.equal(Log.removeColors("&lrred&fr &bb&b&lb&w!"), "red !")
		assert.equal(Log.removeColors("&lwhite"), "hite", "lw is a code")
		assert.equal(Log.formatColors("&fb@", false, { 1 }), "1")
		assert.equal(Log.formatColors("&fb@", true, { 1 }), ColorCodes.bold .. "1")
	end,

	["the default handler prints, the no-op one doesn't, and the default formatter is Strings.format's"] = function()
		assert.equal(type(Log.DefaultLogHandler.new()), "function")
		Log.NoopLogHandler.new()(Log.LogLevel.err, "nothing")
		assert.equal(Log.DefaultLogFormatter.new()("@-@", false, { "a", "b" }), "a-b")
		assert.equal(Log.level, Log.LogLevel.info)
		assert.equal(Log.useColors, true)
	end,
}
