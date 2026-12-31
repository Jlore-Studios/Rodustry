--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client of another checkout inside of this one gets for some of Lune's modules (side.luau): checkout("build/before/", arguments).
local fs = require("@lune/fs") :: any
local process = require("@lune/process") :: any

return function(folder: string, args: { string }): { [string]: any }
	-- The checkout's files, and this one's where it has none, as the packed sprites.
	local files = table.clone(fs)
	for _, does in { "readFile", "isFile", "isDir", "readDir", "metadata" } do
		files[does] = function(path: string): any
			-- Windows takes a drive's letter in the middle of a path for a fault.
			if string.find(path, "^%a:") ~= nil then
				return fs[does](path)
			end
			return fs[does](if fs.isFile(folder .. path) or fs.isDir(folder .. path) then folder .. path else path)
		end
	end
	local shell = { args = args, env = process.env, exit = process.exit, cwd = process.cwd }
	return { ["@lune/fs"] = files, ["@lune/process"] = shell }
end
