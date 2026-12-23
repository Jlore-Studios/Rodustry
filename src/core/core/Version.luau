--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/core/Version.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: init is given the text of version.properties.

-- Which version of the game this is. A host calls init with its version's properties; without that, it is "unknown".
local Integer = require("../java/Integer")
local ObjectMap = require("../arc/struct/ObjectMap")
local PropertiesUtils = require("../arc/util/io/PropertiesUtils")
local StringReader = require("../java/StringReader")
local Strings = require("../arc/util/Strings")
local Upstream = require("../Upstream")

local Version = {
	-- Build type. 'official' for official releases; 'custom' or 'bleeding edge' are also used.
	type = "unknown",
	-- Build modifier, e.g. 'alpha' or 'release'
	modifier = "unknown",
	-- Git commit hash (short)
	commitHash = "unknown",
	-- Date that this version was built.
	buildDate = "unknown",
	-- Number specifying the major version, e.g. '4'
	number = 0,
	-- Build number, e.g. '43'. set to '-1' for custom builds.
	build = 0,
	-- Revision number. Used for hotfixes. Does not affect server compatibility.
	revision = 0,
	-- Whether the Steam version of the game is requested.
	isSteam = false,
	-- Whether version loading is enabled.
	enabled = true,
}

-- Rodustry's own version.properties: upstream's numbers, and a type that says it isn't upstream's build. A client and its
-- server both give init this one.
Version.RODUSTRY = `type=Rodustry\nnumber=8\nmodifier=release\nbuild={string.sub(Upstream.MINDUSTRY_TAG, 2)}\n`

function Version.init(properties: string)
	if not Version.enabled then
		return
	end

	local map = ObjectMap.new()
	PropertiesUtils.load(map, StringReader.new(properties))

	Version.type = map:get("type")
	Version.number = Integer.parseInt(map:get("number", "4"))
	Version.modifier = map:get("modifier")
	Version.commitHash = map:get("commitHash", "unknown")
	Version.buildDate = map:get("buildDate", "unknown")
	Version.isSteam = string.find(Version.modifier, "steam", 1, true) ~= nil
	local build: string = map:get("build")
	if string.find(build, ".", 1, true) then
		local split = string.split(build, ".")
		local read = pcall(function()
			Version.build = Integer.parseInt(split[1])
			Version.revision = Integer.parseInt(split[2])
		end)
		if not read then
			Version.build = -1
		end
	else
		Version.build = if Strings.canParseInt(build) then Integer.parseInt(build) else -1
	end
end

-- isAtLeast("120.1"): whether the current game version is greater than the specified version string.
-- isAtLeast(build, revision, "120.1"): whether these version numbers are.
function Version.isAtLeast(a: any, b: number?, c: string?): boolean
	if b == nil then
		return Version.isAtLeast(Version.build, Version.revision, a)
	end
	local build: number, revision: number, str = a, b, c
	if build <= 0 or str == nil or str == "" then
		return true
	end

	local dot = string.find(str, ".", 1, true)
	if dot ~= nil then
		local major = Strings.parseInt(string.sub(str, 1, dot - 1), 0)
		local minor = Strings.parseInt(string.sub(str, dot + 1), 0)
		return build > major or (build == major and revision >= minor)
	else
		return build >= Strings.parseInt(str, 0)
	end
end

function Version.buildString(): string
	return if Version.build < 0
		then "custom"
		else `{Version.build}{if Version.revision == 0 then "" else `.{Version.revision}`}`
end

-- get menu version without colors
function Version.combined(): string
	if Version.build == -1 then
		return "custom build"
	end
	return (if Version.type == "official" then Version.modifier else Version.type)
		.. ` build {Version.build}{if Version.revision == 0 then "" else `.{Version.revision}`}`
		.. (if Version.commitHash == "unknown" then "" else ` ({Version.commitHash})`)
end

return Version
