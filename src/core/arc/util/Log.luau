--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Log.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: handlers and formatters are functions; renames below.

-- Where the port differs from Java:
-- - LogHandler and LogFormatter, interfaces of one method, are functions: a handler is (level, text) -> (), a formatter
--   (text, useColors, args) -> string. DefaultLogHandler.new(), NoopLogHandler.new() and DefaultLogFormatter.new()
--   return one.
-- - A varargs parameter is a Luau array: info("@ items", { 3 }). debug(Object) and info(Object), which Java picks for a
--   single argument, are debug(text) and info(text) with no array, the text any value (Obj.toString's).
-- - err(Throwable) and err(String, Throwable) are errThrowable(th) and errThrowable(text, th), told apart by arity; a
--   Throwable is the stand-in in src/core/java/Throwable.luau.
-- - DefaultLogHandler prints with Luau's print, Java's System.out.println.
local ColorCodes = require("./ColorCodes")
local JavaEnum = require("../../java/JavaEnum")
local Obj = require("../../java/Obj")
local Strings = require("./Strings")
local Throwable = require("../../java/Throwable")

local Log = {}

local empty = table.freeze({})

local LogLevel = table.freeze({
	debug = JavaEnum.value("debug", 0),
	info = JavaEnum.value("info", 1),
	warn = JavaEnum.value("warn", 2),
	err = JavaEnum.value("err", 3),
	none = JavaEnum.value("none", 4),
})
Log.LogLevel = LogLevel

export type LogLevel = JavaEnum.Value
export type LogHandler = (level: LogLevel, text: string) -> ()
export type LogFormatter = (text: string, useColors: boolean, args: { any }) -> string

Log.useColors = true
Log.level = LogLevel.info :: LogLevel
-- Set below, once the default handler and formatter are made.
Log.logger = (nil :: any) :: LogHandler
Log.formatter = (nil :: any) :: LogFormatter

function Log.log(level: LogLevel, text: string, args: { any }?)
	if Log.level.ordinal > level.ordinal then
		return
	end
	Log.logger(level, Log.format(text, args))
end

function Log.debug(text: any, args: { any }?)
	Log.log(LogLevel.debug, if args == nil then Obj.toString(text) else text, args or empty)
end

-- args.n, if set, counts the nils, as Log.format's does.
function Log.infoList(args: { any })
	if Log.level.ordinal > LogLevel.info.ordinal then
		return
	end
	local build = {}
	for i = 1, (args :: any).n or #args do
		table.insert(build, Obj.toString(args[i]))
		table.insert(build, " ")
	end
	Log.info(table.concat(build))
end

function Log.infoTag(tag: string, text: string)
	Log.log(LogLevel.info, "[" .. tag .. "] " .. text)
end

function Log.info(text: any, args: { any }?)
	Log.log(LogLevel.info, if args == nil then Obj.toString(text) else text, args or empty)
end

function Log.warn(text: string, args: { any }?)
	Log.log(LogLevel.warn, text, args)
end

function Log.errTag(tag: string, text: string)
	Log.log(LogLevel.err, "[" .. tag .. "] " .. text)
end

function Log.err(text: string, args: { any }?)
	Log.log(LogLevel.err, text, args)
end

-- errThrowable(th): its stack trace. errThrowable(text, th): the text, ": " and the stack trace.
function Log.errThrowable(a: any, th: Throwable.Throwable?)
	if th == nil then
		Log.err((a :: Throwable.Throwable):printStackTrace())
	else
		Log.err(a .. ": " .. th:printStackTrace())
	end
end

function Log.format(text: string, args: { any }?): string
	return Log.formatColors(text, Log.useColors, args)
end

function Log.formatColors(text: string, useColors: boolean, args: { any }?): string
	return Log.formatter(text, useColors, args or empty)
end

function Log.removeColors(text: string): string
	for _, color in ColorCodes.codes do
		text = Strings.replace(text, "&" .. color, "")
	end
	return text
end

function Log.addColors(text: string): string
	for i, code in ColorCodes.codes do
		text = Strings.replace(text, "&" .. code, ColorCodes.values[i])
	end
	return text
end

Log.DefaultLogFormatter = {}
Log.DefaultLogHandler = {}
Log.NoopLogHandler = {}

function Log.DefaultLogFormatter.new(): LogFormatter
	return function(text: string, useColors: boolean, args: { any }): string
		text = Strings.format(text, args)
		return if useColors then Log.addColors(text) else Log.removeColors(text)
	end
end

function Log.DefaultLogHandler.new(): LogHandler
	return function(level: LogLevel, text: string)
		print(
			Log.format(
				(
					if level == LogLevel.debug
						then "&lc&fb"
						elseif level == LogLevel.info then "&fb"
						elseif level == LogLevel.warn then "&ly&fb"
						elseif level == LogLevel.err then "&lr&fb"
						else ""
				)
					.. text
					.. "&fr"
			)
		)
	end
end

function Log.NoopLogHandler.new(): LogHandler
	return function(_level: LogLevel, _text: string) end
end

Log.logger = Log.DefaultLogHandler.new()
Log.formatter = Log.DefaultLogFormatter.new()

return Log
