--!strict
-- Rodustry: original file (GPL-3.0).
-- What the map of the planets tells Roblox in a frame (tools/planet): next to nothing as it is turned or zoomed, where it was 2,000 properties and
-- methods, less as it stands, and its first frames share the work of its meshes. These are counts, the same on every machine.
local assert = require("../assert")
local Core = require("../../src/core/arc/Core") :: any
local count = require("../../tools/planet/count")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local keep = require("../keep")
local screens = require("./screens")
local DrawList = require("../../src/view/DrawList") :: any
local OwnedCampaign = require("../../src/core/net/OwnedCampaign") :: any
local PlanetDialog = require("../../src/core/ui/dialogs/PlanetDialog") :: any
local PlanetRenderer = require("../../src/core/graphics/g3d/PlanetRenderer") :: any
local SectorPresets = require("../../src/core/content/SectorPresets") :: any
local Time = require("../../src/core/arc/util/Time") :: any
local Vars = require("../../src/core/Vars") :: any

local WIDTH, HEIGHT = 1140, 520

local function names(by: { [string]: number }): string
	local out = {}
	for name, much in by do
		table.insert(out, string.format("%s %.1f", name, much))
	end
	table.sort(out)
	return table.concat(out, ", ")
end

return keep({ Core, Vars, Time, FileSystem, OwnedCampaign }, {
	["a map that is turned moves the camera, and what lies on the planets stays"] = screens.playing(
		"window",
		function(it)
			local map = count.open(it, WIDTH, HEIGHT)
			-- Reading and making the meshes takes many frames, and none of them much. Before, one had 12,695.
			local first = map.opening(90)
			for n, frame in first do
				assert.truthy(frame.told < 7000, `frame {n} was told {frame.told}: {names(frame.by)}`)
			end
			-- The first shows the sky and the sectors' icons, and makes nothing.
			assert.equal(first[1].by["EditableMesh:AddTriangle"], nil)
			assert.truthy(first[1].told < 600, `the first was told {first[1].told}: {names(first[1].by)}`)
			assert.truthy(map.rest() < 1000, "it never comes to rest")

			for kind, most in { turned = 40, zoomed = 35, standing = 25 } :: { [any]: number } do
				local told = map.frames(kind, 40)
				assert.truthy(told.told <= most, `{kind}: {told.told} of {most} told a frame: {names(told.by)}`)
				assert.truthy(told.objects <= 30, `{kind}: {told.objects} objects a frame`)
				assert.equal(told.by["EditableMesh:AddTriangle"], nil)
				-- Roblox takes in all of a mesh again when any of it is told. As the camera moves only small ones are, and few times. As it
				-- stands one of the large ones is, once in many frames. It was 8,848 vertices in a turned frame.
				local held = if kind == "standing" then 600 else 100
				assert.truthy(told.vertices <= held, `{kind}: {told.vertices} vertices a frame`)
				assert.truthy(
					told.heavy <= (if kind == "standing" then 5 else 0),
					`{kind}: many in {told.heavy}% of frames`
				)
				if kind ~= "standing" then
					assert.truthy(told.mostVertices <= count.FEW, `{kind}: {told.mostVertices} vertices in one frame`)
					assert.truthy(told.quiet >= 70, `{kind}: none in {told.quiet}% of frames only`)
				end
				map.rest()
			end
		end
	),

	["however many sectors pulse, their outlines' mesh is made once"] = screens.playing("window", function(it)
		-- The owner of a campaign who has got far: each sector that they can go to next pulses, and so does the border that says so.
		for _, preset in Vars.content:sectors() do
			preset:quietUnlock()
		end
		OwnedCampaign.ask = function() end
		local map = count.open(it, WIDTH, HEIGHT)
		-- What pulses is known once its color has changed.
		map.frames("standing", 120)
		for _, kind in { "standing", "turned", "zoomed" } :: { any } do
			local told = map.frames(kind, 40)
			local few = #map.scene.surface.few.want
			assert.truthy(few > 40, `{kind}: {few} are too few`)
			assert.truthy((told.by["EditableMesh:SetColor"] or 0) > 20, `{kind}: nothing pulses`)
			for _, made in { "EditableMesh:AddTriangle", "new MeshPart", "new Model", "EditableMesh:Destroy" } do
				assert.equal(told.by[made], nil, `{kind}, {made}`)
			end
		end
	end),

	["what the sectors look like is kept for some frames, and is what it would be"] = screens.playing(
		"window",
		function(it)
			count.open(it, WIDTH, HEIGHT)
			local dialog = Vars.ui.planet
			local zero = SectorPresets.groundZero.sector
			dialog.selected, dialog.hoveredField = nil, nil
			local list = DrawList.new()
			-- The marks and how many icons there are.
			local function marks(stands: number): (string, number)
				local before = Core.batch
				Core.batch = list
				PlanetRenderer.marks, PlanetDialog.stands = true, stands
				list:begin()
				local ok, err = pcall(dialog.planets.render, dialog.planets, dialog.state)
				list:finish()
				PlanetRenderer.marks, PlanetDialog.stands = false, 0
				Core.batch = before
				assert.truthy(ok, tostring(err))
				for i = 0, list.count - 1 do
					local step = if list:kind(i) == list.CALL then list:source(i) else nil
					if step ~= nil and step.name == "mesh" and step.shader.name == "marks" then
						-- In whatever order: those that pulse come after the others.
						local out = {}
						for n = 1, step.marks.count * 5, 5 do
							local words = {}
							for k, value in table.move(step.marks.list, n, n + 4, 1, {}) do
								words[k] = if type(value) == "table" then `s{value.id}` else tostring(value)
							end
							table.insert(out, table.concat(words, " "))
						end
						table.sort(out)
						return table.concat(out, "\n"), list.count
					end
				end
				error("no marks")
			end
			local plain, icons = marks(0)
			assert.truthy(#plain > 500)
			for _ = 1, 3 do
				local kept, shown = marks(6)
				assert.equal(kept, plain)
				assert.equal(shown, icons)
			end
			-- It is lost, and looks another way in no more frames than that.
			local save, core = zero.save, zero.info.hasCore
			zero.save, zero.info.hasCore = nil, false
			local frames, kept = 0, plain
			while kept == plain and frames <= 6 do
				frames += 1
				kept = marks(6)
			end
			assert.truthy(frames > 1 and frames <= 6, `{frames} frames`)
			assert.equal(kept, (marks(0)))
			zero.save, zero.info.hasCore = save, core
			-- One whose color pulses does so in each frame.
			local preset, time = zero.preset, Time.time
			zero.save, zero.info.hasCore = nil, false
			local requires, unlocked = preset.requireUnlock, preset.isUnlocked
			preset.requireUnlock = true
			rawset(preset, "isUnlocked", function()
				return true
			end)
			marks(6)
			for _ = 1, 3 do
				Time.time += 7
				kept = marks(6)
				local held = rawget(dialog, "sectorsHeld")
				assert.truthy(held.left < 5, "nothing is kept")
				rawset(dialog, "sectorsHeld", nil)
				assert.equal(kept, (marks(6)))
				rawset(dialog, "sectorsHeld", held)
			end
			Time.time = time
			preset.requireUnlock = requires
			rawset(preset, "isUnlocked", nil)
			assert.equal(preset.isUnlocked, unlocked)
			zero.save, zero.info.hasCore = save, core
			-- One that is chosen has its outline at once.
			dialog.selected = zero
			local chosen = marks(0)
			assert.equal(marks(6), chosen)
		end
	),
})
