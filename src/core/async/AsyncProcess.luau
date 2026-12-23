--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/async/AsyncProcess.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the interface's default methods, for a class to copy.

-- Work done beside the main loop, once a frame. In Java process() runs on another thread between begin() and end(); here
-- AsyncCore runs it in begin(). A class that implements this copies the defaults it doesn't define (CLAUDE.md, rule 3).
local AsyncProcess = {}

export type AsyncProcess = any

-- Sync. Called when the world loads.
function AsyncProcess.init(_self: AsyncProcess) end

-- Sync. Called when the world resets.
function AsyncProcess.reset(_self: AsyncProcess) end

-- Sync. Called at the beginning of the main loop.
function AsyncProcess.begin(_self: AsyncProcess) end

-- Async. Called in a separate thread.
function AsyncProcess.process(_self: AsyncProcess) end

-- Sync. Called in the end of the main loop.
function AsyncProcess.end_(_self: AsyncProcess) end

function AsyncProcess.shouldProcess(_self: AsyncProcess): boolean
	return true
end

return AsyncProcess
