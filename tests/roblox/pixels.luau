--!strict
-- Rodustry: original file (GPL-3.0).
-- An AssetService whose EditableImages hold their pixels, for the specs of what is made as the game runs. A rectangle
-- fills the pixels whose centers it covers. Triangles and images are only counted, with what they were given.
--
--   local service = pixels.service()
--   service.images                  the images made that are not destroyed
--   service.locked[uri] = true      an image that can't be read
--   service.memory = 3              how many more images there is memory for: any number, if nil
--   service.holds = 80              how many megabytes the images may take together, those that nobody uses too: more are nil. Any number, if nil
--   service.used()                  the megabytes that the images take, of the 80 that a client has for what it can edit
--   service.stays                   whether content that can't be edited can be made of one, whose Uri is "opaque:<n>"
--   service.frees = true            the pixels of an image go with it, which a spec that looks at them later doesn't want
--   service.slow = wait             what that waits for, if it doesn't come at once
--   pixels.at(image, x, y)          a pixel's red, green, blue and alpha, from 0 to 255, from 0 at the top left
local assert = require("../assert")
local roblox: any = require("@lune/roblox")

local pixels = {}

local Vector2 = roblox.Vector2

function pixels.at(image: any, x: number, y: number): (number, number, number, number)
	local at = (y * image.Size.X + x) * 4
	return buffer.readu8(image.data, at),
		buffer.readu8(image.data, at + 1),
		buffer.readu8(image.data, at + 2),
		buffer.readu8(image.data, at + 3)
end

local function newImage(service: any, size: any): any
	local image: any = { Size = size, data = buffer.create(size.X * size.Y * 4), writes = 0, written = 0, drawn = {} }
	service.images[image] = true
	service.made += 1

	local function alive()
		assert.truthy(service.images[image], "the image is destroyed")
	end
	-- Upstream's Blending.normal keeps what is under something half clear as it is. In Studio, AlphaBlend was seen to make
	-- that half clear too: 128 over 255 is 191.
	local function blends(how: any)
		assert.truthy(how ~= roblox.Enum.ImageCombineType.AlphaBlend, "AlphaBlend makes what is beneath it clearer")
	end
	function image.WritePixelsBuffer(_self: any, at: any, box: any, data: buffer)
		alive()
		assert.equal(buffer.len(data), box.X * box.Y * 4)
		assert.truthy(at.X >= 0 and at.Y >= 0 and at.X + box.X <= size.X and at.Y + box.Y <= size.Y, "off the image")
		for y = 0, box.Y - 1 do
			buffer.copy(image.data, ((at.Y + y) * size.X + at.X) * 4, data, y * box.X * 4, box.X * 4)
		end
		image.writes += 1
		image.written += box.X * box.Y
	end
	function image.ReadPixelsBuffer(_self: any, at: any, box: any): buffer
		alive()
		local data = buffer.create(box.X * box.Y * 4)
		for y = 0, box.Y - 1 do
			buffer.copy(data, y * box.X * 4, image.data, ((at.Y + y) * size.X + at.X) * 4, box.X * 4)
		end
		return data
	end
	function image.DrawRectangle(_self: any, at: any, box: any, color: any, transparency: number, how: any)
		alive()
		blends(how)
		table.insert(image.drawn, { "rectangle", at, box, color, transparency })
		local over = how == roblox.Enum.ImageCombineType.Overwrite
		if over and transparency == 1 and at == Vector2.zero and box == size and color == roblox.Color3.new() then
			buffer.fill(image.data, 0, 0)
			return
		end
		for y = math.max(0, math.ceil(at.Y - 0.5)), math.min(size.Y, math.ceil(at.Y + box.Y - 0.5)) - 1 do
			for x = math.max(0, math.ceil(at.X - 0.5)), math.min(size.X, math.ceil(at.X + box.X - 0.5)) - 1 do
				local i = (y * size.X + x) * 4
				local alpha = 1 - transparency
				if over then
					buffer.writeu8(image.data, i, math.round(color.R * 255))
					buffer.writeu8(image.data, i + 1, math.round(color.G * 255))
					buffer.writeu8(image.data, i + 2, math.round(color.B * 255))
					buffer.writeu8(image.data, i + 3, math.round(alpha * 255))
				elseif alpha > 0 then
					local before = buffer.readu8(image.data, i + 3) / 255
					local after = alpha + before * (1 - alpha)
					for n, value in { color.R, color.G, color.B } do
						local old = buffer.readu8(image.data, i + n - 1) / 255
						local new = (value * alpha + old * before * (1 - alpha)) / after
						buffer.writeu8(image.data, i + n - 1, math.round(new * 255))
					end
					buffer.writeu8(image.data, i + 3, math.round(after * 255))
				end
			end
		end
	end
	function image.DrawTriangle(_self: any, a: any, b: any, c: any, color: any, transparency: number)
		alive()
		table.insert(image.drawn, { "triangle", a, b, c, color, transparency })
	end
	function image.DrawImageTransformed(_self: any, at: any, scale: any, turn: number, source: any, how: any)
		alive()
		blends(how.CombineType)
		assert.truthy(service.images[source], "the source is destroyed")
		table.insert(image.drawn, { "image", at, scale, turn, source })
	end
	function image.Destroy()
		alive()
		service.images[image] = nil
		if service.frees then
			image.data = nil
		end
	end
	return image
end

function pixels.service(): any
	local service: any = { images = {}, made = 0, locked = {}, memory = nil, read = {}, stays = true, slow = nil }
	service.opaques = 0
	function service.CreateEditableImage(_self: any, options: any): any
		if service.memory ~= nil then
			if service.memory == 0 then
				return nil
			end
			service.memory -= 1
		end
		if service.holds ~= nil and service.used() + options.Size.X * options.Size.Y * 4 / 1048576 > service.holds then
			return nil
		end
		assert.truthy(options.Size.X <= 1024 and options.Size.Y <= 1024, "an image has 1024 pixels a side at most")
		return newImage(service, options.Size)
	end
	function service.CreateEditableImageAsync(_self: any, content: any): any
		table.insert(service.read, content.Uri)
		if service.locked[content.Uri] then
			error("no access")
		end
		return newImage(service, Vector2.new(32, 32))
	end
	function service.used(): number
		local sum = 0
		for image in service.images do
			-- One that a tool made for itself is no client's.
			sum += if image.apart then 0 else image.Size.X * image.Size.Y * 4 / 1048576
		end
		return sum
	end
	-- content: what Content.fromObject gave for an image. Studio was seen to take 50 ms for one of 960 by 960.
	function service.CreateDataModelContentAsync(_self: any, _content: any): (any, any)
		if service.slow ~= nil then
			service.slow()
		end
		if not service.stays then
			return roblox.Enum.CreateContentResult.StorageLimitExceeded, nil
		end
		service.opaques += 1
		return roblox.Enum.CreateContentResult.Success, roblox.Content.fromUri(`opaque:{service.opaques}`)
	end
	-- How many images there are.
	function service.count(): number
		local count = 0
		for _ in service.images do
			count += 1
		end
		return count
	end
	return service
end

return pixels
