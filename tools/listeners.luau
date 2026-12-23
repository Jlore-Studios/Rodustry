--!strict
-- Rodustry: original file (GPL-3.0).
-- Event listeners for as long as a run needs them. Upstream's classes register theirs as they are made and never take
-- them off, which suits a game that is one to a process. The parity harness and the specs' replays share theirs with
-- every other spec, whose events a listener left behind would answer: a second BlockIndexer indexes each building
-- twice. So they capture what a class registers, and add it only while they run.

local Events: any = require("../src/core/arc/Events")

local listeners = {}

export type Listeners = { { class: any, listener: (any) -> () } }

-- Runs make, collecting the listeners it registers without registering them. Returns what make returns, and those.
-- Whatever make requires must be loaded already: a module that registers its own as it loads must keep them.
function listeners.capture(make: () -> any): (any, Listeners)
	local captured: Listeners = {}
	local on, run = Events.on, Events.run
	Events.on = function(class: any, listener: (any) -> ())
		table.insert(captured, { class = class, listener = listener })
	end
	Events.run = function(trigger: any, listener: () -> ())
		Events.on(trigger, function(_: any)
			listener()
		end)
	end
	local ok, made = pcall(make)
	Events.on, Events.run = on, run
	if not ok then
		error(made, 0)
	end
	return made, captured
end

function listeners.add(list: Listeners)
	for _, entry in list do
		Events.on(entry.class, entry.listener)
	end
end

function listeners.remove(list: Listeners)
	for _, entry in list do
		Events.remove(entry.class, entry.listener)
	end
end

return listeners
