--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/EventListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface is a type.

-- Low level interface for receiving events. Typically there is a listener class for each specific event class.
-- @see InputListener
-- @see InputEvent
-- @author Nathan Sweet
--
-- handle(event) tries to handle the given event, if it is applicable, and returns true if the event should be considered
-- handled by scene2d.
export type EventListener = {
	handle: (self: any, event: any) -> boolean,
}

return {}
