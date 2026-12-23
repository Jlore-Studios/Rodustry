--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.TextFormatter and java.text.MessageFormat against Java's (data/upstream/vectors/textformatter.json): every
-- pattern with every list of arguments, through each of the formatter's two syntaxes, errors included.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Locale = require("../../../../src/core/java/Locale")
local MessageFormat = require("../../../../src/core/java/MessageFormat")
local Seq = require("../../../../src/core/arc/struct/Seq")
local TextFormatter = require("../../../../src/core/arc/util/TextFormatter")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local vectors = json.decode(fs.readFile("data/upstream/vectors/textformatter.json"))

local scratch = buffer.create(4)
local function argument(value: any): any
	if type(value) ~= "table" then
		return value
	elseif value.f then
		buffer.writeu32(scratch, 0, value.f)
		return buffer.readf32(scratch, 0)
	elseif value.vec then
		return Vec2.new(value.vec[1], value.vec[2])
	end
	return Seq.with(table.unpack(value.seq))
end

return {
	["patterns format as Java's do, in both syntaxes"] = function()
		local failures = {}
		local formatters = {
			[true] = TextFormatter.new(Locale.ENGLISH, true),
			[false] = TextFormatter.new(Locale.ENGLISH, false),
		}
		for _, case in vectors do
			local args: any = { n = case.n }
			for i = 1, case.n do
				args[i] = argument(case.args[i])
			end
			local ok, got = pcall(function()
				return formatters[case.full]:format(case.pattern, args)
			end)
			local want = case.out
			if case.error then
				want = `{string.match(case.error, "[^.]+$")}: {case.message}`
			end
			if ok ~= (case.error == nil) or got ~= want then
				table.insert(failures, `{case.full} "{case.pattern}" with {case.n}: got {got}, Java {want}`)
			end
		end
		assert.none(failures, "patterns")
	end,

	["an element with a type errors"] = function()
		assert.errors(function()
			MessageFormat.new("{0,number}", Locale.ENGLISH)
		end, "ot yet ported")
	end,
}
