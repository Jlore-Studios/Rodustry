--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/ArcRuntimeException.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: a Throwable stand-in of this class (src/core/java/Throwable.luau).

-- Typed runtime exception used throughout Arc.
local Throwable = require("../../java/Throwable")

local ArcRuntimeException = {}

ArcRuntimeException.className = "arc.util.ArcRuntimeException"

-- ArcRuntimeException(message), (t) and (message, t), told apart by the first argument's type. Java's (t) takes
-- t.toString() as its message, as Throwable(cause) does.
function ArcRuntimeException.new(a: any, t: Throwable.Throwable?): Throwable.Throwable
	if type(a) == "string" then
		return Throwable.new(ArcRuntimeException.className, a, t)
	end
	local cause = a :: Throwable.Throwable
	return Throwable.new(ArcRuntimeException.className, cause:toString(), cause)
end

return table.freeze(ArcRuntimeException)
