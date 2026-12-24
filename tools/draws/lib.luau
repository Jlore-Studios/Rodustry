--!strict
-- Rodustry: original file (GPL-3.0).
-- Counts what Roblox has to draw of a scene that tools/frame/recorder wrote down, and how many draw calls that takes.
--
-- How Roblox does it, by its own words (devforum.roblox.com/t/130333) and by what Studio counted:
--   - Parts of one solid color are all one call, wherever they are and however large.
--   - A Decal is always drawn as something clear, and so from the lowest to the highest. Neighbors in that order share a call if they show the
--     same image. Their size, place, color, clearness and part of the image don't matter.
--   - What a SurfaceGui shows shares calls with nothing else, and within it labels do that show the same image one after another.
--   - A half clear part is a call.
-- Nobody says in which order sprites at the same height come. So there are two counts: in the order that they were made in, and by image, which is
-- the fewest. Studio showed 560 to 590 calls in the fight whose first count is 529, and which has 588 with an order by chance.
local lib = {}

-- recorder.luau's.
export type Shown = { order: number, image: string, clear: number, cell: { number } }
export type Part = {
	id: number,
	at: { number },
	wide: number,
	deep: number,
	clear: number,
	moved: boolean,
	decals: { Shown },
	guis: { { Shown } },
}
export type Scene = { parts: { Part }, view: { number } }

export type Count = {
	-- All parts that aren't far below, those of them that the camera sees, and those that moved.
	parts: number,
	seen: number,
	moved: number,
	-- Of the seen ones: of one solid color, half clear, with a Decal, with a SurfaceGui, and with nothing to show.
	solid: number,
	faint: number,
	decals: number,
	guis: number,
	labels: number,
	nothing: number,
	images: number,
	-- How many different parts of uploaded images show, and how much of a page they take together.
	sprites: number,
	room: number,
	heights: number,
	-- Draw calls: of SurfaceGuis alone, and of all by the two orders. The same with all uploaded images on one page.
	guiCalls: number,
	calls: number,
	fewest: number,
	onePage: number,
	-- How many times over the clear ones cover the view.
	layers: number,
}

-- A page's sides, in pixels (tools/upload), and what is left free around a sprite on one.
local PAGE, AROUND = 1024, 4
-- What is as clear as this shows nothing.
local CLEAR = 0.998

local function runs(images: { string }): number
	local count = 0
	for i, image in images do
		if i == 1 or image ~= images[i - 1] then
			count += 1
		end
	end
	return count
end

local function paged(image: string): string
	return if string.find(image, "rbxassetid", 1, true) ~= nil then "page" else image
end

type One = { height: number, id: number, image: string, calls: number, paged: string, pagedCalls: number }

local function total(ones: { One }, byImage: boolean, onPage: boolean): number
	table.sort(ones, function(a, b)
		if a.height ~= b.height then
			return a.height < b.height
		end
		local x, y = if onPage then a.paged else a.image, if onPage then b.paged else b.image
		if byImage and x ~= y then
			return x < y
		end
		return a.id < b.id
	end)
	local count, last = 0, nil :: string?
	for _, one in ones do
		local image = if onPage then one.paged else one.image
		if image ~= last then
			count += if onPage then one.pagedCalls else one.calls
		end
		last = image
	end
	return count
end

-- wide: how much wider than high the window is.
function lib.count(scene: Scene, wide: number): Count
	local eyeX, eyeY, eyeZ, field = scene.view[1], scene.view[2], scene.view[3], scene.view[4]
	local halfZ = eyeY * math.tan(math.rad(field) / 2)
	local halfX = halfZ * wide
	local count: Count = {
		parts = #scene.parts,
		seen = 0,
		moved = 0,
		solid = 0,
		faint = 0,
		decals = 0,
		guis = 0,
		labels = 0,
		nothing = 0,
		images = 0,
		sprites = 0,
		room = 0,
		heights = 0,
		guiCalls = 0,
		calls = 0,
		fewest = 0,
		onePage = 0,
		layers = 0,
	}
	local ones: { One }, images: { [string]: boolean }, heights: { [number]: boolean } = {}, {}, {}
	local cells: { [string]: boolean } = {}
	-- A label says its part of a page in pixels, and a Decal in pages.
	local function fits(shown: Shown, scale: number)
		local width, height = math.round(shown.cell[3] * scale), math.round(shown.cell[4] * scale)
		local x, y = math.round(shown.cell[1] * scale), math.round(shown.cell[2] * scale)
		local key = `{shown.image} {x} {y} {width} {height}`
		if string.find(shown.image, "rbxassetid", 1, true) ~= nil and not cells[key] then
			cells[key] = true
			count.sprites += 1
			count.room += (width + AROUND) * (height + AROUND) / (PAGE * PAGE)
		end
	end
	local function add(part: Part, image: string, calls: number, onPage: string, pagedCalls: number)
		-- What stands on one level is a hair off by how it was worked out.
		local height = math.round(part.at[2] * 1e4)
		table.insert(
			ones,
			{ height = height, id = part.id, image = image, calls = calls, paged = onPage, pagedCalls = pagedCalls }
		)
		if not heights[height] then
			heights[height] = true
			count.heights += 1
		end
		local width = math.min(part.at[1] + part.wide / 2, eyeX + halfX)
			- math.max(part.at[1] - part.wide / 2, eyeX - halfX)
		local depth = math.min(part.at[3] + part.deep / 2, eyeZ + halfZ)
			- math.max(part.at[3] - part.deep / 2, eyeZ - halfZ)
		count.layers += width * depth / (4 * halfX * halfZ)
	end
	for _, part in scene.parts do
		count.moved += if part.moved then 1 else 0
		if
			math.abs(part.at[1] - eyeX) - part.wide / 2 >= halfX
			or math.abs(part.at[3] - eyeZ) - part.deep / 2 >= halfZ
		then
			continue
		end
		count.seen += 1
		local shows = false
		if part.clear <= 0 then
			count.solid += 1
			shows = true
		elseif part.clear < CLEAR then
			count.faint += 1
			shows = true
			add(part, `faint {part.id}`, 1, `faint {part.id}`, 1)
		end
		for _, decal in part.decals do
			count.decals += 1
			shows = shows or decal.clear < CLEAR
			fits(decal, PAGE)
			if not images[decal.image] then
				images[decal.image] = true
				count.images += 1
			end
			add(part, decal.image, 1, paged(decal.image), 1)
		end
		for n, gui in part.guis do
			local its, onPage = {}, {}
			for _, label in gui do
				if label.clear < CLEAR then
					fits(label, 1)
					table.insert(its, label.image)
					table.insert(onPage, paged(label.image))
				end
			end
			shows = shows or #its > 0
			count.guis += 1
			count.labels += #its
			count.guiCalls += runs(its)
			add(part, `gui {part.id} {n}`, runs(its), `gui {part.id} {n}`, runs(onPage))
		end
		count.nothing += if shows then 0 else 1
	end
	local solid = if count.solid > 0 then 1 else 0
	count.calls = total(ones, false, false) + solid
	count.fewest = total(ones, true, false) + solid
	count.onePage = total(ones, false, true) + solid
	return count
end

return lib
