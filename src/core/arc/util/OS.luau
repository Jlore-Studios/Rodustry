--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/OS.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a host's properties and environment, not the machine's; it runs no processes.

-- The machine the game runs on. Java reads its properties and environment variables from the JVM. Here OS.setProps takes
-- them from a host, in Java's names, and works out every field again; until then this is a 64-bit Linux server with one
-- core and nothing else known, so that the pure core is the same wherever it runs.
--
-- - exec and execSafe run processes, which nothing here can: exec errors as a failed Java exec does, and execSafe returns
--   false.
-- - osVersion, username and userHome are nil when the host gives no property, as Java's prop is.
local Core: any -- it requires this module, so on first use
local Strings = require("./Strings")

local OS = {}

local props: { [string]: string } = { ["os.name"] = "Linux", ["os.arch"] = "amd64", ["sun.arch.data.model"] = "64" }
local envs: { [string]: string } = {}

OS.cores = 1
-- User's account name.
OS.username = nil :: string?
-- User's home directory.
OS.userHome = nil :: string?
-- Name of the OS being used.
OS.osName = nil :: string?
-- Version of the OS being used; format varies based on OS.
OS.osVersion = nil :: string?
-- Operating system architecture, e.g. "amd64"
OS.osArch = ""
-- Either 32 or 64.
OS.osArchBits = ""
-- JVM version; may contain underscores. Examples: 1.8.0_211 (Java 8 update 211), 12.0.1 (Java 12)
OS.javaVersion = ""
-- Java version as a single number; 0 on iOS or Android. Examples: 8, 10, 17
OS.javaVersionNumber = 0

OS.isWindows = false
OS.isLinux = false
OS.isMac = false
OS.isIos = false
OS.isAndroid = false
OS.isARM = false
OS.is64Bit = false
OS.isMobile = false
OS.isDesktop = false

local function contains(s: string, part: string): boolean
	return string.find(s, part, 1, true) ~= nil
end

local function startsWith(s: string, prefix: string): boolean
	return string.sub(s, 1, #prefix) == prefix
end

function OS.hasProp(name: string): boolean
	return props[name] ~= nil
end

function OS.prop(name: string): string?
	return props[name]
end

-- Returns whether the specified environment variable exists and is set to "1".
function OS.hasEnvFlag(name: string): boolean
	return envs[name] == "1"
end

function OS.hasEnv(name: string): boolean
	return envs[name] ~= nil
end

function OS.env(name: string): string?
	return envs[name]
end

function OS.propNoNull(name: string): string
	return OS.prop(name) or ""
end

-- Java's static initializers, in their order.
local function load()
	local propNoNull = OS.propNoNull
	OS.username = OS.prop("user.name")
	OS.userHome = OS.prop("user.home")
	OS.osName = OS.prop("os.name")
	OS.osVersion = OS.prop("os.version")
	OS.osArch = propNoNull("os.arch")
	OS.osArchBits = propNoNull("sun.arch.data.model")
	OS.javaVersion = propNoNull("java.version")
	-- isAndroid and isIos aren't set yet where Java reads them, so this is never 0
	OS.javaVersionNumber = if startsWith(OS.javaVersion, "1.")
		then 8
		else Strings.parseInt(string.match(OS.javaVersion, "^%d+") or OS.javaVersion, 8)

	OS.isWindows = contains(propNoNull("os.name"), "Windows")
	OS.isLinux = contains(propNoNull("os.name"), "Linux") or contains(propNoNull("os.name"), "BSD")
	OS.isMac = contains(propNoNull("os.name"), "Mac")
	OS.isIos = false
	OS.isAndroid = false
	OS.isARM = startsWith(propNoNull("os.arch"), "arm") or startsWith(propNoNull("os.arch"), "aarch64")
	OS.is64Bit = contains(propNoNull("os.arch"), "64") or startsWith(propNoNull("os.arch"), "armv8")

	if
		contains(propNoNull("java.runtime.name"), "Android Runtime")
		or contains(propNoNull("java.vm.vendor"), "The Android Project")
		or contains(propNoNull("java.vendor"), "The Android Project")
	then
		OS.isAndroid = true
		OS.isWindows = false
		OS.isLinux = false
		OS.isMac = false
		OS.is64Bit = false
	end
	-- if it's none of the standard operating systems, it's iOS
	if
		propNoNull("moe.platform.name") == "iOS"
		or (not OS.isAndroid and not OS.isWindows and not OS.isLinux and not OS.isMac)
	then
		OS.isIos = true
		OS.isAndroid = false
		OS.isWindows = false
		OS.isLinux = false
		OS.isMac = false
		OS.is64Bit = false
	end
	OS.isMobile = OS.isAndroid or OS.isIos
	OS.isDesktop = not OS.isMobile
end

-- Sets the machine: its Java properties by name, its environment variables and its core count. A host's to call, before
-- anything reads one. Not upstream's.
function OS.setProps(newProps: { [string]: string }, newEnvs: { [string]: string }?, cores: number?)
	props = newProps
	envs = newEnvs or {}
	OS.cores = cores or 1
	load()
end

local function getCore(): any
	Core = Core or (require :: any)("../Core")
	return Core
end

function OS.getAppDataDirectoryString(appname: string): string
	if OS.isWindows then
		return (OS.env("AppData") or "null") .. "\\\\" .. appname
	elseif OS.isIos or OS.isAndroid then
		return getCore().files:getLocalStoragePath()
	elseif OS.isLinux then
		local dir = OS.env("XDG_DATA_HOME")
		if dir ~= nil then
			if string.sub(dir, -1) ~= "/" then
				dir ..= "/"
			end
			return dir .. appname .. "/"
		end
		return (OS.userHome or "null") .. "/.local/share/" .. appname .. "/"
	elseif OS.isMac then
		return (OS.userHome or "null") .. "/Library/Application Support/" .. appname .. "/"
	else -- else, probably web
		return ""
	end
end

function OS.getWindowsTmpDir(): string
	return OS.env("TEMP") or OS.env("TMP") or "C:\\Windows\\TEMP"
end

-- Executes, returns the result output string with the err output optionally tacked on: exec(logErr, args) or exec(args).
function OS.exec(logErr: any, args: { string }?): string
	local command: { string } = if type(logErr) == "table" then logErr else args :: any
	return error(`RuntimeException: java.io.IOException: Cannot run program "{command[1]}"`, 0)
end

function OS.execSafe(_command: string | { string }): boolean
	return false
end

function OS.getAppDataDirectory(appname: string): any
	return getCore().files:absolute(OS.getAppDataDirectoryString(appname))
end

load()

return OS
