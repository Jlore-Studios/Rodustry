--!strict
-- Rodustry: original file (GPL-3.0).
-- A git merge driver for port/status.json: merges it entry by entry (lib.merge3), so branches that port different files
-- don't conflict. `sh tools/merge-setup.sh` turns it on. Git runs it as
--
--   lune run tools/tracker/merge <base> <ours> <theirs>
--
-- It writes the result to <ours> and fails if both sides changed the same entry differently, naming each one.
-- PORT_STATUS.md is then stale: run lune run tools/tracker report.

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local lib = require("./lib")

local basePath, oursPath, theirsPath = process.args[1], process.args[2], process.args[3]
if not (basePath and oursPath and theirsPath) then
	print("usage: lune run tools/tracker/merge <base> <ours> <theirs>")
	process.exit(2)
end

local function read(path: string): lib.Status
	return serde.decode("json", fs.readFile(path)) :: lib.Status
end

local merged, conflicts = lib.merge3(read(basePath), read(oursPath), read(theirsPath))
fs.writeFile(oursPath, lib.encode(merged))
for _, key in conflicts do
	print(`tracker merge: both sides changed {key}; kept ours. Set it by hand.`)
end
process.exit(if #conflicts > 0 then 1 else 0)
