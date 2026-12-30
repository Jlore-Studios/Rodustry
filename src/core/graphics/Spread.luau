--!strict
-- Rodustry: original file (GPL-3.0).
-- Work of the renderer's that can go on over several frames. Upstream does all of it in the frame that asks for it, and so does the port
-- until a host sets run: a map whose area grows has 65,536 tiles of darkness to draw then, and that is a frame a player feels.
--
--   Spread.on()        whether a host spreads it
--   Spread.each(step)  calls step until it says that nothing is left (it returns whether there is more), or the host says that this frame
--                      had enough. Returns whether there is more: whoever asked goes on in the next frame. At least one step is done
--
-- A step is a small part of the work, and nothing is half done after it.
local Spread = {}

-- A host's to set: has steps done for as long as this frame has time for them, and returns whether there is more. It is told by the frame,
-- so that all who spread something share the time.
Spread.run = nil :: ((step: () -> boolean) -> boolean)?

function Spread.on(): boolean
	return Spread.run ~= nil
end

function Spread.each(step: () -> boolean): boolean
	local run = Spread.run
	if run ~= nil then
		return run(step)
	end
	local more = true
	while more do
		more = step()
	end
	return false
end

return Spread
