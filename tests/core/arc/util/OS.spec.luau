--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.OS: the machine a host describes, by Java's rules, and the Linux server it is until then.

local assert = require("../../../assert")
local Core = require("../../../../src/core/arc/Core")
local OS = require("../../../../src/core/arc/util/OS")

local DEFAULTS = { ["os.name"] = "Linux", ["os.arch"] = "amd64", ["sun.arch.data.model"] = "64" }

local function flags(): string
	local out = {}
	for _, name in
		{ "isWindows", "isLinux", "isMac", "isIos", "isAndroid", "isARM", "is64Bit", "isMobile", "isDesktop" }
	do
		if (OS :: any)[name] then
			table.insert(out, name)
		end
	end
	return table.concat(out, " ")
end

local function with(props: { [string]: string }, env: { [string]: string }?, run: () -> ())
	OS.setProps(props, env, 4)
	local ok, e = pcall(run :: () -> any)
	OS.setProps(DEFAULTS)
	if not ok then
		error(e, 0)
	end
end

return {
	["it's a Linux server until a host says otherwise"] = function()
		assert.equal(flags(), "isLinux is64Bit isDesktop")
		assert.equal(OS.cores, 1)
		assert.equal(OS.osName, "Linux")
		assert.equal(OS.username, nil)
		assert.equal(OS.javaVersionNumber, 8)
		assert.truthy(not OS.hasProp("mindustry.debug"))
	end,

	["each system's properties give its flags"] = function()
		for _, case in
			{
				{ { ["os.name"] = "Windows 11", ["os.arch"] = "amd64" }, "isWindows is64Bit isDesktop" },
				{ { ["os.name"] = "Windows 10", ["os.arch"] = "x86" }, "isWindows isDesktop" },
				{ { ["os.name"] = "Mac OS X", ["os.arch"] = "aarch64" }, "isMac isARM is64Bit isDesktop" },
				{ { ["os.name"] = "FreeBSD", ["os.arch"] = "armv8l" }, "isLinux isARM is64Bit isDesktop" },
				{
					{ ["os.name"] = "Linux", ["os.arch"] = "aarch64", ["java.vm.vendor"] = "The Android Project" },
					"isAndroid isARM isMobile",
				},
				{ { ["os.name"] = "Linux", ["java.runtime.name"] = "Android Runtime" }, "isAndroid isMobile" },
				{ { ["os.name"] = "Mac OS X", ["moe.platform.name"] = "iOS" }, "isIos isMobile" },
				{ { ["os.name"] = "Darwin", ["os.arch"] = "arm64" }, "isIos isARM isMobile" },
				{ {}, "isIos isMobile" },
			} :: { any }
		do
			with(case[1], nil, function()
				assert.equal(flags(), case[2])
				assert.equal(OS.cores, 4)
			end)
		end
	end,

	["a Java version's number is its first, or 8"] = function()
		for version, number in { ["1.8.0_211"] = 8, ["12.0.1"] = 12, ["17"] = 17, ["21-ea"] = 21, ["x"] = 8 } do
			with({ ["java.version"] = version }, nil, function()
				assert.equal(OS.javaVersionNumber, number, version)
			end)
		end
	end,

	["each system keeps an app's data in its own place"] = function()
		local function place(props: { [string]: string }, env: { [string]: string }?): string
			local out = ""
			with(props, env, function()
				out = OS.getAppDataDirectoryString("App")
			end)
			return out
		end
		local home = "/home/x"
		assert.equal(place({ ["os.name"] = "Windows" }, { AppData = "C:\\Data" }), "C:\\Data\\\\App")
		assert.equal(place({ ["os.name"] = "Linux", ["user.home"] = home }), "/home/x/.local/share/App/")
		assert.equal(place({ ["os.name"] = "Linux" }, { XDG_DATA_HOME = "/d" }), "/d/App/")
		assert.equal(place({ ["os.name"] = "Linux" }, { XDG_DATA_HOME = "/d/" }), "/d/App/")
		assert.equal(
			place({ ["os.name"] = "Mac OS X", ["user.home"] = home }),
			"/home/x/Library/Application Support/App/"
		)

		local files = Core.files
		Core.files = {
			getLocalStoragePath = function(_: any)
				return "local/"
			end,
			absolute = function(_: any, path: string)
				return "file " .. path
			end,
		}
		assert.equal(place({}), "local/")
		with({}, nil, function()
			assert.equal(OS.getAppDataDirectory("App"), "file local/")
		end)
		Core.files = files
	end,

	["the environment is the host's"] = function()
		with({}, { A = "1", B = "0", TMP = "t" }, function()
			assert.truthy(OS.hasEnvFlag("A"))
			assert.truthy(not OS.hasEnvFlag("B"))
			assert.truthy(OS.hasEnv("B"))
			assert.truthy(not OS.hasEnv("C"))
			assert.equal(OS.env("B"), "0")
			assert.equal(OS.getWindowsTmpDir(), "t")
		end)
		with({}, { TEMP = "e", TMP = "t" }, function()
			assert.equal(OS.getWindowsTmpDir(), "e")
		end)
		assert.equal(OS.getWindowsTmpDir(), "C:\\Windows\\TEMP")
	end,

	["it runs no processes"] = function()
		assert.errors(function()
			OS.exec({ "ls" })
		end, 'Cannot run program "ls"')
		assert.errors(function()
			OS.exec(true, { "ls" })
		end, 'Cannot run program "ls"')
		assert.equal(OS.execSafe("ls"), false)
	end,
}
