--!strict
-- Rodustry: original file (GPL-3.0).
-- CLAUDE.md, Purity: the pure layers (src/core, src/view, src/net, src/api) never touch Roblox, the clock or an
-- unseeded random source, so they run the same under Lune and in Roblox and a world replays exactly from its seed
-- and its intents. selene's plain-Luau std (selene.toml) is the other check.

local fs = require("@lune/fs")
local assert = require("./assert")
local source = require("./source")

local PURE_DIRS = { "src/core", "src/view", "src/net", "src/api" }

-- Globals a pure module may not name: Roblox's, the clock's and the engine's scheduler.
local BANNED = {
	"game",
	"workspace",
	"script",
	"plugin",
	"shared",
	"Instance",
	"Enum",
	"task",
	"tick",
	"time",
	"elapsedTime",
	"wait",
	"delay",
	"spawn",
	"DateTime",
	"Random",
	"Vector2",
	"Vector3",
	"CFrame",
	"Color3",
	"UDim",
	"UDim2",
	"settings",
	"UserSettings",
}
-- Library functions a pure module may not call.
local BANNED_FIELDS = {
	os = { "time", "clock", "date" },
	math = { "random", "randomseed" },
}

local bannedSet: { [string]: boolean } = {}
for _, name in BANNED do
	bannedSet[name] = true
end

-- Each violation in `text`, as "path:line: what".
local function violations(path: string, text: string): { string }
	local code = source.codeOnly(text)
	local found: { string } = {}
	for at, name in string.gmatch(code, "()([%a_][%w_]*)") do
		if not bannedSet[name] and not BANNED_FIELDS[name] then
			continue
		end
		-- The last character before the name that isn't a space. (Looking back from the name, not matching the whole
		-- text before it, which made the scan quadratic in a file's length.)
		local back = at - 1
		while back > 0 and string.find(string.sub(code, back, back), "^%s") do
			back -= 1
		end
		local before = if back > 0 then string.sub(code, back, back) else nil
		local isField = before == "." or before == ":"
		-- A key in a table constructor ({ tick = 0 }) or a field in a table type ({ tick: number }) is a name, not
		-- the global: upstream's GameState.tick keeps its name. A method call (game:GetService) has no space after
		-- the colon, as StyLua writes it.
		if before == "{" or before == "," then
			local rest = string.sub(code, at + #name, at + #name + 2)
			if string.match(rest, "^%s*=[^=]") or string.match(rest, "^%s*:%s") then
				isField = true
			end
		end
		if not isField and bannedSet[name] then
			table.insert(found, `{path}:{source.lineAt(code, at)}: uses {name}`)
		end
		local fields = BANNED_FIELDS[name]
		if not isField and fields then
			local field = string.match(code, "^%s*%.%s*([%a_][%w_]*)", at + #name)
			if field and table.find(fields, field) then
				table.insert(found, `{path}:{source.lineAt(code, at)}: uses {name}.{field}`)
			end
		end
	end
	return found
end

return {
	["no pure module uses Roblox, the clock or an unseeded random source"] = function()
		local found: { string } = {}
		for _, dir in PURE_DIRS do
			for _, path in source.files(dir) do
				for _, v in violations(path, fs.readFile(path)) do
					table.insert(found, v)
				end
			end
		end
		assert.none(found, "impure code in a pure layer (CLAUDE.md, Purity)")
	end,

	["the scan catches what it bans and ignores comments, strings and fields"] = function()
		local planted = table.concat({
			"local a = game:GetService('x')",
			"local b = os.clock()",
			"local c = math.random(1, 6)",
			"-- task.wait() in a comment is fine",
			"local d = 'workspace in a string is fine'",
			"local e = self.time + world.task",
			"local f = math.floor(2.5)",
			"local g = { wave = 1, tick = 0 }",
			"type H = { tick: number,",
			"\ttime: number }",
			"local i = { tick }",
			"local j = f(a, tick)",
			"local k = { game:GetService('x') }",
			"local l = { x = 1, y = tick == 1 }",
		}, "\n")
		local found = violations("planted", planted)
		assert.equal(found, {
			"planted:1: uses game",
			"planted:2: uses os.clock",
			"planted:3: uses math.random",
			"planted:11: uses tick",
			"planted:12: uses tick",
			"planted:13: uses game",
			"planted:14: uses tick",
		})
	end,
}
