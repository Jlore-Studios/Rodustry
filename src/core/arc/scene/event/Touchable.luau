--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/Touchable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Determines how touch input events are distributed to an actor and any children.
-- @author Nathan Sweet
local JavaEnum = require("../../../java/JavaEnum")

export type Touchable = JavaEnum.Value

local Touchable = table.freeze({
	-- All touch input events will be received by the actor and any children.
	enabled = JavaEnum.value("enabled", 0),
	-- No touch input events will be received by the actor or any children.
	disabled = JavaEnum.value("disabled", 1),
	-- No touch input events will be received by the actor, but children will still receive events. Note that events on the
	-- children will still bubble to the parent.
	childrenOnly = JavaEnum.value("childrenOnly", 2),
})

return Touchable
