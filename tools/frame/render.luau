--!strict
-- Rodustry: original file (GPL-3.0).
-- For Roblox Studio, in a running game: whether what glides (WorldView.glide) costs Roblox's own work on a frame by the part, or by the
-- frame in which any part moves. It changes nothing for good, and prints a table after a minute.
--
--   render(WorldView, game:GetService("RunService").RenderStepped, game:GetService("Stats"))
--
-- WorldView has to be the running client's own: a require from the command bar gives another.
--
-- By the part, "half of them" and "every second frame" both take half of the way from "all" to "nothing". By the frame, "half of them" costs
-- as much as "all", and only "every second frame" takes half.
type Way = { name: string, glide: (self: any, xs: { number }?, ys: { number }?) -> () }

return function(WorldView: any, stepped: any, stats: any, turns: number?)
	local glide = WorldView.glide
	local turn = 0
	local halfX: { number }, halfY: { number } = {}, {}
	local ways: { Way } = {
		{ name = "all", glide = glide },
		{
			name = "half of them",
			glide = function(self, xs, ys)
				turn += 1
				if xs == nil or ys == nil then
					glide(self, xs, ys)
					return
				end
				-- The others are told to be where they are, and make up for it in the next frame.
				local x, y = self.sprites.entityX, self.sprites.entityY
				for n = 1, self.sprites.entityCount do
					local goes = (n + turn) % 2 == 0
					halfX[n], halfY[n] = if goes then xs[n] else x[n], if goes then ys[n] else y[n]
				end
				glide(self, halfX, halfY)
			end,
		},
		{
			name = "every second frame",
			glide = function(self, xs, ys)
				turn += 1
				if turn % 2 == 0 then
					glide(self, xs, ys)
				end
			end,
		},
		{ name = "nothing", glide = function() end },
	}
	local TURN, SETTLE = 2.5, 0.5
	local last = (turns or 6) * #ways
	local sums = {}
	for i in ways do
		sums[i] = { frames = 0, seconds = 0, render = 0 }
	end
	local at, since = 0, math.huge
	local connection: any
	connection = stepped:Connect(function(seconds: number)
		since += seconds
		if since >= TURN then
			at, since = at + 1, 0
			if at > last then
				connection:Disconnect()
				WorldView.glide = glide
				for i, way in ways do
					local sum = sums[i]
					print(
						string.format(
							"%-20s %5.1f frames a second, %5.2f ms a frame, render thread %5.2f ms",
							way.name,
							sum.frames / sum.seconds,
							sum.seconds / sum.frames * 1000,
							sum.render / sum.frames * 1000
						)
					)
				end
				return
			end
			WorldView.glide = ways[(at - 1) % #ways + 1].glide
		elseif since > SETTLE then
			local sum = sums[(at - 1) % #ways + 1]
			sum.frames += 1
			sum.seconds += seconds
			sum.render += stats.RenderCPUFrameTime
		end
	end)
end
