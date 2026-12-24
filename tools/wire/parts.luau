--!strict
-- Rodustry: original file (GPL-3.0).
-- What the world that a player gets on joining is made of, for tools/wire: the bytes of each part of NetworkIO.writeWorld, how many
-- they are once deflated alone, and the milliseconds that writing, deflating and inflating take. And the same of src/net/WorldPack, in
-- whose form a client with deltas gets it, and which knows the content's names.
local parts = {}

local WRITERS = {
	"writeDataPatches",
	"writeStringMap",
	"writeContentHeader",
	"writeMap",
	"writeEntityMapping",
	"writeTeamBlocks",
	"writeWorldEntities",
	"writeMarkers",
	"writeCustomChunks",
}

function parts.print(load: (string) -> any)
	local ByteArrayOutputStream = load("src/core/java/ByteArrayOutputStream")
	local Groups, Vars = load("src/core/gen/Groups"), load("src/core/Vars")
	local NetworkIO, SaveIO = load("src/core/net/NetworkIO"), load("src/core/io/SaveIO")
	local Zlib = load("src/core/java/Zlib")
	local JsonIO = load("src/core/io/JsonIO")
	-- Older code (--from) has none.
	local ok, WorldPack = pcall(load, "src/net/WorldPack")
	local player = Groups.player:index(0)
	local out = ByteArrayOutputStream.new()
	local writer = SaveIO.getSaveWriter()
	local marks: { { name: string, from: number, to: number, took: number } } = {}
	for _, name in WRITERS do
		writer[name] = function(self: any, ...: any)
			writer[name] = nil
			local from, began = out:size(), os.clock()
			writer[name](self, ...)
			table.insert(marks, { name = name, from = from, to = out:size(), took = os.clock() - began })
		end
	end
	local began = os.clock()
	NetworkIO.writeWorld(player, out)
	local took = os.clock() - began
	for _, name in WRITERS do
		writer[name] = nil
	end
	local whole = out:toByteArray()
	began = os.clock()
	local packed = Zlib.deflate(whole)
	local deflated = os.clock() - began
	began = os.clock()
	Zlib.inflate(packed)
	print(
		string.format(
			"joining now: %d bytes, %d of them deflated. %.1f ms to write, %.1f to deflate, %.1f to inflate",
			buffer.len(whole),
			buffer.len(packed),
			took * 1000,
			deflated * 1000,
			(os.clock() - began) * 1000
		)
	)
	if ok then
		local at = {}
		for _, mark in marks do
			if mark.name == "writeContentHeader" or mark.name == "writeMap" then
				table.insert(at, mark.from)
				at[3] = mark.to
			end
		end
		local names = WorldPack.names()
		began = os.clock()
		local pack = WorldPack.pack(whole, at, function(id: number): number
			return Vars.content:block(id).size
		end, WorldPack.id(names))
		local packing = os.clock() - began
		began = os.clock()
		WorldPack.unpack(pack, names)
		print(
			string.format(
				"as WorldPack has it: %d bytes. %.1f ms to pack, %.1f to unpack",
				buffer.len(pack),
				packing * 1000,
				(os.clock() - began) * 1000
			)
		)
	end
	print(string.format("  rules: %d bytes", #JsonIO.write(Vars.state.rules)))
	for _, mark in marks do
		local piece = buffer.create(mark.to - mark.from)
		buffer.copy(piece, 0, whole, mark.from, buffer.len(piece))
		print(
			string.format(
				"  %-20s %9d bytes, alone %8d deflated, %7.1f ms to write",
				mark.name,
				buffer.len(piece),
				buffer.len(Zlib.deflate(piece)),
				mark.took * 1000
			)
		)
	end
end

return table.freeze(parts)
