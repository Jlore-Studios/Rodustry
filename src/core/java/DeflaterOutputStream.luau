--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- java.util.zip.DeflaterOutputStream, as Mindustry uses it (new DeflaterOutputStream(out), a zlib stream at the
-- default level, and Arc's FastDeflaterOutputStream on top): what is written reaches the wrapped stream deflated, on
-- top of Zlib.deflate. InputStream's header says how the stream modules translate Java.
--
-- Zlib deflates a whole buffer at once, so this keeps what is written and deflates it in finish() (which close() calls),
-- writing the zlib stream to the wrapped stream in one write. Java's writes it in pieces as it goes; either way the
-- wrapped stream holds the same zlib stream once this is finished (Zlib's header has the one case where it might not).
-- flush() only flushes the wrapped stream, as Java's does when it isn't syncFlush. A write after finish() errors
-- "IOException: write beyond end of stream", as Java's does. The constructors that take a Deflater, a buffer size or
-- syncFlush aren't here: Mindustry doesn't call them.
local FilterOutputStream = require("./FilterOutputStream")
local Zlib = require("./Zlib")

local DeflaterOutputStream = setmetatable({}, FilterOutputStream)
DeflaterOutputStream.__index = DeflaterOutputStream

export type DeflaterOutputStream = any

-- Deflater.DEFAULT_COMPRESSION (-1) is level 6.
local DEFAULT_LEVEL = 6

function DeflaterOutputStream.new(out: any): DeflaterOutputStream
	local self: any = setmetatable({}, DeflaterOutputStream)
	self.out = out
	self.closed = false
	-- What has been written, to deflate.
	self.input = buffer.create(512)
	self.inputSize = 0
	self.finished = false
	return self
end

-- Makes room for `size` bytes in all.
local function ensure(self: DeflaterOutputStream, size: number)
	local input = self.input
	if size > buffer.len(input) then
		local grown = buffer.create(math.max(size, 2 * buffer.len(input)))
		buffer.copy(grown, 0, input, 0, self.inputSize)
		self.input = grown
	end
end

-- write(int) writes the number's low 8 bits, without the array of one byte that Java makes for it; write(b) all of the
-- buffer b, and write(b, off, len) b[off, off + len).
function DeflaterOutputStream.write(self: DeflaterOutputStream, b: number | buffer, off: number?, len: number?)
	if type(b) == "number" then
		if self.finished then
			error("IOException: write beyond end of stream", 0)
		end
		local at = self.inputSize
		ensure(self, at + 1)
		buffer.writeu8(self.input, at, b)
		self.inputSize = at + 1
		return
	end
	if off == nil or len == nil then
		self:write(b, 0, buffer.len(b))
		return
	end
	if self.finished then
		error("IOException: write beyond end of stream", 0)
	end
	if off < 0 or len < 0 or off + len > buffer.len(b) then
		error("IndexOutOfBoundsException", 0)
	elseif len == 0 then
		return
	end
	local size = self.inputSize + len
	ensure(self, size)
	buffer.copy(self.input, self.inputSize, b, off, len)
	self.inputSize = size
end

-- What finish() calls between two blocks, if anything.
local resting: (() -> ())? = nil

-- Not Java's: runs `run`, in which every finish() rests with `rest`. All that was written is in the stream by then, so the
-- world it came from may go on; but whoever calls this has to be fine with the rest of `run` happening later.
function DeflaterOutputStream.withRest(rest: () -> (), run: () -> ())
	local before = resting
	resting = rest
	local ok, err: any = pcall(run :: any)
	resting = before
	if not ok then
		error(err, 0)
	end
end

-- Deflates what was written and writes the zlib stream to the wrapped stream, without closing it. Once only.
function DeflaterOutputStream.finish(self: DeflaterOutputStream)
	if self.finished then
		return
	end
	local data = buffer.create(self.inputSize)
	buffer.copy(data, 0, self.input, 0, self.inputSize)
	local deflated = Zlib.deflate(data, DEFAULT_LEVEL, resting)
	self.finished = true
	self.input = buffer.create(0)
	self.inputSize = 0
	self.out:write(deflated, 0, buffer.len(deflated))
end

function DeflaterOutputStream.flush(self: DeflaterOutputStream)
	self.out:flush()
end

-- Finishes, then closes the wrapped stream, once.
function DeflaterOutputStream.close(self: DeflaterOutputStream)
	if not self.closed then
		self:finish()
		self.out:close()
		self.closed = true
	end
end

return DeflaterOutputStream
