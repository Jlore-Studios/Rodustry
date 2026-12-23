--!strict
-- Rodustry: derived from Arc arc-core/src/arc/ApplicationCore.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: modules is a Luau array, replaced on each add as Java's is.

-- An application made of modules, each a listener. A subclass's metatable is this class, and it defines setup(), which
-- adds the modules.
local ApplicationListener = require("./ApplicationListener")

local ApplicationCore: any = setmetatable({}, ApplicationListener :: any)
ApplicationCore.__index = ApplicationCore

-- The constructor. A subclass's calls ApplicationCore.construct(self).
function ApplicationCore.construct(self: any)
	self.modules = {}
end

function ApplicationCore.add(self: any, module: any)
	-- a new array each time, as Java's: an iteration under way doesn't reach a module added during it
	local news = table.clone(self.modules)
	table.insert(news, module)
	self.modules = news
end

-- setup() is abstract.

function ApplicationCore.init(self: any)
	self:setup()

	for _, listener in self.modules do
		listener:init()
	end
end

function ApplicationCore.resize(self: any, width: number, height: number)
	for _, listener in self.modules do
		listener:resize(width, height)
	end
end

function ApplicationCore.update(self: any)
	for _, listener in self.modules do
		listener:update()
	end
end

function ApplicationCore.pause(self: any)
	for _, listener in self.modules do
		listener:pause()
	end
end

function ApplicationCore.resume(self: any)
	for _, listener in self.modules do
		listener:resume()
	end
end

function ApplicationCore.dispose(self: any)
	for _, listener in self.modules do
		listener:dispose()
	end
end

function ApplicationCore.fileDropped(self: any, file: any)
	for _, listener in self.modules do
		listener:fileDropped(file)
	end
end

return ApplicationCore
