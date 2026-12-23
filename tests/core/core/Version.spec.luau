--!strict
-- Rodustry: original file (GPL-3.0).
-- Version, by Version.java: what a version's properties say, and which is at least which.
local assert = require("../../assert")
local keep = require("../../keep")
local Version = require("../../../src/core/core/Version") :: any

local tests: { [string]: () -> () } = {}

local function build(text: string): { number }
	Version.build, Version.revision = 0, 0
	Version.init(`type=official\nmodifier=release\nbuild={text}`)
	return { Version.build, Version.revision }
end

tests["a version is unknown until it is read"] = function()
	assert.equal(
		{ Version.type, Version.build, Version.number, Version.isSteam },
		{ "unknown", 0, 0, false } :: { any }
	)
	assert.equal(Version.combined(), "unknown build 0")
	Version.enabled = false
	assert.equal(build("146"), { 0, 0 })
end

tests["the properties are read"] = function()
	Version.init("type=official\nnumber=8\nmodifier=steam-beta\nbuild=149.2\ncommitHash=abc\nbuildDate=today")
	assert.equal(
		{ Version.type, Version.number, Version.modifier, Version.commitHash, Version.buildDate, Version.isSteam },
		{ "official", 8, "steam-beta", "abc", "today", true } :: { any }
	)
	assert.equal(Version.buildString(), "149.2")
	assert.equal(Version.combined(), "steam-beta build 149.2 (abc)")
	Version.init("type=bleeding edge\nmodifier=beta\nbuild=149")
	assert.equal({ Version.number, Version.commitHash, Version.isSteam }, { 4, "unknown", false } :: { any })
	assert.equal(Version.combined(), "bleeding edge build 149.2")
end

tests["a build is a number, with a revision after a dot, or custom"] = function()
	assert.equal(build("146"), { 146, 0 })
	assert.equal(build("146.3"), { 146, 3 })
	assert.equal(build("146.3.9"), { 146, 3 })
	assert.equal(build("custom build"), { -1, 0 })
	assert.equal(build("a.3"), { -1, 0 })
	assert.equal(Version.buildString(), "custom")
	assert.equal(Version.combined(), "custom build")
end

tests["which version is at least which"] = function()
	for _, case in
		{
			{ 146, 2, "146.2", true },
			{ 146, 1, "146.2", false },
			{ 146, 3, "146.2", true },
			{ 147, 0, "146.2", true },
			{ 145, 9, "146.2", false },
			{ 146, 0, "146", true },
			{ 145, 9, "146", false },
			{ 0, 0, "146", true },
			{ -1, 0, "146", true },
			{ 1, 0, "", true },
			{ 1, 0, "x", true },
			{ 1, 0, "x.1", true },
			{ 1, 0, "1.x", true },
		} :: { any }
	do
		assert.equal(Version.isAtLeast(case[1], case[2], case[3]), case[4], `{case[1]}.{case[2]} and {case[3]}`)
	end
	assert.equal(Version.isAtLeast(1, 0, nil), true)
	Version.build, Version.revision = 146, 1
	assert.equal({ Version.isAtLeast("146.1"), Version.isAtLeast("146.2") }, { true, false })
end

return keep({ Version }, tests)
