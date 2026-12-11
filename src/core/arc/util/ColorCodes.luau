--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/ColorCodes.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: the codes are always on; codes and values are Luau arrays.

-- Note that these color codes will only work on linux or mac terminals.
--
-- Java's static block blanks every code on Windows (outside Windows Terminal) and Android, which it learns from the OS
-- and the environment. The pure layers read neither (CLAUDE.md, Purity), so the codes stay as they are on Linux: a host
-- whose output shows them as text turns them off with Log.useColors = false.
local OrderedMap = require("../struct/OrderedMap")

local ColorCodes = {}

ColorCodes.flush = "\27[H\27[2J"
ColorCodes.reset = "\27[0m"
ColorCodes.bold = "\27[1m"
ColorCodes.italic = "\27[3m"
ColorCodes.underline = "\27[4m"
ColorCodes.black = "\27[30m"
ColorCodes.red = "\27[31m"
ColorCodes.green = "\27[32m"
ColorCodes.yellow = "\27[33m"
ColorCodes.blue = "\27[34m"
ColorCodes.purple = "\27[35m"
ColorCodes.cyan = "\27[36m"
ColorCodes.lightBlack = "\27[90m"
ColorCodes.lightRed = "\27[91m"
ColorCodes.lightGreen = "\27[92m"
ColorCodes.lightYellow = "\27[93m"
ColorCodes.lightBlue = "\27[94m"
ColorCodes.lightMagenta = "\27[95m"
ColorCodes.lightCyan = "\27[96m"
ColorCodes.lightWhite = "\27[97m"
ColorCodes.white = "\27[37m"
ColorCodes.backDefault = "\27[49m"
ColorCodes.backRed = "\27[41m"
ColorCodes.backGreen = "\27[42m"
ColorCodes.backYellow = "\27[43m"
ColorCodes.backBlue = "\27[44m"

local map = OrderedMap.of(
	"bd",
	ColorCodes.backDefault,
	"br",
	ColorCodes.backRed,
	"bg",
	ColorCodes.backGreen,
	"by",
	ColorCodes.backYellow,
	"bb",
	ColorCodes.backBlue,
	"ff",
	ColorCodes.flush,
	"fr",
	ColorCodes.reset,
	"fb",
	ColorCodes.bold,
	"fi",
	ColorCodes.italic,
	"fu",
	ColorCodes.underline,
	"k",
	ColorCodes.black,
	"lk",
	ColorCodes.lightBlack,
	"lw",
	ColorCodes.lightWhite,
	"r",
	ColorCodes.red,
	"g",
	ColorCodes.green,
	"y",
	ColorCodes.yellow,
	"b",
	ColorCodes.blue,
	"p",
	ColorCodes.purple,
	"c",
	ColorCodes.cyan,
	"lr",
	ColorCodes.lightRed,
	"lg",
	ColorCodes.lightGreen,
	"ly",
	ColorCodes.lightYellow,
	"lm",
	ColorCodes.lightMagenta,
	"lb",
	ColorCodes.lightBlue,
	"lc",
	ColorCodes.lightCyan,
	"w",
	ColorCodes.white
)
ColorCodes.codes = table.freeze(map:orderedKeys():toArray() :: { string })
ColorCodes.values = table.freeze(map:values():toSeq():toArray() :: { string })

return ColorCodes
