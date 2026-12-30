--!strict
-- Rodustry: original file (GPL-3.0).
-- A client of a spec is gone after its test: its game and what it drew. The specs share a process, and a client that stays takes some 90 MB
-- of it, and the time of each collection after it. clients.playing puts back what holds one. The first client of a process does stay,
-- once: something is made with it and never again.
local assert = require("../assert")
local clients = require("./clients")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local heap = require("../../tools/memory/heap")
local keep = require("../keep")
local tracks = require("./tracks")
local Vars = require("../../src/core/Vars") :: any

return keep({ Core, FileSystem, Vars }, {
	["a client that played is gone once the next has been there, but for the first"] = function()
		local held: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any
		local function visit(watched: boolean): () -> ()
			return keep({ Core, FileSystem, Vars }, {
				visit = tracks.visit(function(shown: clients.Shown)
					tracks.land(shown)
					if watched then
						for name, part in
							{
								place = shown.player.world,
								app = Core.app,
								atlas = Core.atlas,
								scene = Core.scene,
								control = Vars.control,
								renderer = Vars.renderer,
								ui = Vars.ui,
								world = Vars.world,
							} :: { [string]: any }
						do
							held[part] = name
						end
					end
				end),
			}).visit
		end
		visit(false)()
		visit(true)()
		-- What modules have of the last game's, as its atlas, is this one's then.
		visit(false)()
		heap.collect()
		local left = {}
		for _, name in held do
			table.insert(left, name)
		end
		table.sort(left)
		assert.equal(left, {})
	end,
})
