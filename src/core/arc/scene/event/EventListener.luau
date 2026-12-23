--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/EventListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface, as a comment.

-- Low level interface for receiving events. Typically there is a listener class for each specific event class.
-- @author Nathan Sweet
--
-- An object with the method
--   handle(event): boolean   tries to handle the given event, if it is applicable. Returns true if the event should be
--                            considered handled by the scene
export type EventListener = { handle: (self: any, event: any) -> boolean }

return table.freeze({})
