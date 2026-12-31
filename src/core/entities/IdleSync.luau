--!strict
-- Rodustry: original file (GPL-3.0).
-- What a server's block snapshots do to a client's buildings that rest (Idle.luau). Every six seconds a server sends all its
-- turrets, crafters, generators and storage, and to read one wakes it and all that wait for it: in a large base half of what
-- rests, though next to nothing in it is new.
--
-- So one that rests is read without waking anybody, and what it would save is compared from before to after. If the read
-- changed something, it wakes them then. If not, and the same bytes come again while it goes on resting, they would change nothing
-- either, and are passed over. All others are read as upstream has it.
--
-- How long a boost still lasts (timeScaleDuration) is another number in nearly every snapshot of a base with overdrive domes. It is
-- taken over and counts for no change: it only ends the rest when the boost does.
local ByteArrayOutputStream = require("../java/ByteArrayOutputStream") :: any
local DataOutputStream = require("../java/DataOutputStream") :: any
local Idle = require("./Idle")
local Num = require("../java/Num")
local Writes = require("../arc/util/io/Writes") :: any

local IdleSync = {}

-- The bytes that a server sent last of a building that they changed nothing in: up to its timeScaleDuration, and from there on.
-- One that isn't boosted has none of it in its bytes, and so no tail.
-- And what liquid it had, since not all are told of that (Idle.steady).
type Known = { head: string, tail: string?, liquid: any, amount: number }
local last: { [any]: Known } = setmetatable({}, { __mode = "k" }) :: any

-- Stands in for timeScaleDuration, and shows where in the bytes it is.
local MARK = Num.f32(1.2345678e30)
local MARKED = string.pack(">f", MARK)

local stream: any, writes: any = nil, nil
-- What a building would save, but for its timeScaleDuration. It is settled by that.
local function saved(build: any): string
	if stream == nil then
		stream = ByteArrayOutputStream.new()
		writes = Writes.new(DataOutputStream.new(stream))
	end
	Idle.settled(build)
	local left = build.timeScaleDuration
	build.timeScaleDuration = MARK
	stream:reset()
	build:writeSync(writes)
	build.timeScaleDuration = left
	return buffer.tostring(stream:toByteArray())
end

-- How long the bytes from `at` on are, if they are what is known.
local function same(build: any, known: Known, bytes: buffer, at: number): number?
	if
		build.liquids ~= nil
		and (build.liquids:current() ~= known.liquid or build.liquids:currentAmount() ~= known.amount)
	then
		return nil
	end
	local head, tail = known.head, known.tail
	local size = #head + (if tail ~= nil then 4 + #tail else 0)
	if at + size > buffer.len(bytes) or buffer.readstring(bytes, at, #head) ~= head then
		return nil
	elseif tail ~= nil and buffer.readstring(bytes, at + #head + 4, #tail) ~= tail then
		return nil
	end
	return size
end

-- build:readSync(read, revision), from bytes, of which `input` is the stream that `read` reads.
function IdleSync.read(build: any, read: any, revision: number, input: any, bytes: buffer)
	-- who waits for one that leaves is told, so not within quiet
	Idle.show(build)
	if Idle.stands(build) then
		-- Nobody looks whether it changed: it has no update, and neither has nearly anyone who waits for it.
		last[build] = nil
		Idle.quiet(function()
			build:readSync(read, revision)
		end)
		Idle.rouse(build)
		return
	end
	local at = input:position()
	-- its boost may be over, and nobody have noticed
	Idle.boosted(build)
	local known = last[build]
	if known ~= nil and Idle.untouched[build] then
		local size = same(build, known, bytes, at)
		if size ~= nil then
			if known.tail ~= nil then
				Idle.boostLeft(build, (string.unpack(">f", buffer.readstring(bytes, at + #known.head, 4))))
			end
			input:skip(size)
			return
		end
	end
	if not Idle.rests(build) then
		last[build] = nil
		build:readSync(read, revision)
		return
	end

	local before, liquids = saved(build), build.liquids
	local current = if liquids ~= nil then liquids:current() else nil
	-- A byte each, from which an update makes them anew. One that rests has none.
	local potential, efficiency, optional = build.potentialEfficiency, build.efficiency, build.optionalEfficiency
	Idle.quiet(function()
		build:readSync(read, revision)
	end)
	-- The bytes don't say which liquid it handled last, and a read takes the one that there is most of. A mixer's next update makes it
	-- what it pours again, even if so little flows that nothing shows it.
	if saved(build) ~= before or (liquids ~= nil and liquids:current() ~= current) then
		last[build] = nil
		Idle.rouse(build)
		return
	end
	build.potentialEfficiency, build.efficiency, build.optionalEfficiency = potential, efficiency, optional
	Idle.boostLeft(build, build.timeScaleDuration)
	local size, mark = input:position() - at, string.find(before, MARKED, 1, true)
	if size ~= #before then
		-- One of the two is boosted, and the other isn't: its bytes have no time scale in them, and leave this one's as it is.
		last[build] = nil
	elseif build.block.update then
		-- Nobody tells of one that never has an update, as a container: it is read each time.
		last[build] = {
			head = buffer.readstring(bytes, at, if mark == nil then size else mark - 1),
			tail = if mark == nil then nil else buffer.readstring(bytes, at + mark + 3, size - mark - 3),
			liquid = current,
			amount = if liquids ~= nil then liquids:currentAmount() else 0,
		}
		Idle.untouched[build] = true
	end
end

return IdleSync
