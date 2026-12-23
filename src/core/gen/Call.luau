--!strict
-- Rodustry: original file (GPL-3.0).
-- mindustry.gen.Call, the class upstream's annotation processor makes from every @Remote method. Java's runs the method
-- here if it should run here, then sends it to the other side. The core is always the server of a game without
-- clients (Vars.net is inactive), so each of these only runs its method.
--
-- One line for each remote method a ported caller needs: its name, and the module that declares it. That module is
-- required on the first call, since most of them load the content. A spec can put its own function in a name's place.
local Call: { [string]: any } = {}

local function remote(name: string, load: () -> any)
	Call[name] = function(...: any): ...any
		return load()[name](...)
	end
end

local function units(): any
	return (require :: any)("../entities/Units")
end

local function inputHandler(): any
	return (require :: any)("../input/InputHandler")
end

local function build(): any
	return require("../world/Build")
end

remote("unitCapDeath", units)
remote("unitEnvDeath", units)
remote("unitDeath", units)
remote("unitDestroy", units)
remote("unitDespawn", units)
remote("unitSafeDeath", units)

remote("transferItemTo", inputHandler)

remote("beginBreak", build)
remote("beginPlace", build)

return Call
