--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server has nobody own a campaign yet (docs/lanes/campaign.md, "For the host lane"). owning(server, names)
-- has its worlds take the players of these names in as owners, for the specs and tools/play.

return function(server: any, names: { string })
	local api = server.modules["src/api"]
	local create = api.createWorld
	function api.createWorld(options: any): any
		local world = create(options)
		local shown: any = {}
		function shown.join(_: any, who: any): (boolean, string?)
			who.owner = table.find(names, who.name) ~= nil
			return world:join(who)
		end
		return setmetatable(shown, {
			__index = function(_: any, name: string): any
				return function(_: any, ...: any): ...any
					return world[name](world, ...)
				end
			end,
		})
	end
end
