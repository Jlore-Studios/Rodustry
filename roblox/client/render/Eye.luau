--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- A camera in 3D space, found again in the matrix that a mesh's step has (Camera3D.combined), since the step says no
-- more of it. A matrix is 16 numbers, a column after another, as Mat3D.val has them.
local Eye = {}

export type Matrix = { number }

export type Eye = {
	-- Where it is.
	x: number,
	y: number,
	z: number,
	-- Its axes, each as long as 1. It looks along forward.
	right: { number },
	up: { number },
	forward: { number },
	-- Half of what it sees at a distance of 1.
	halfWidth: number,
	halfHeight: number,
	-- In degrees, from the bottom to the top.
	fov: number,
}

-- The camera of a perspective projection and its view.
function Eye.of(m: Matrix): Eye
	local across = math.sqrt(m[1] * m[1] + m[5] * m[5] + m[9] * m[9])
	local along = math.sqrt(m[2] * m[2] + m[6] * m[6] + m[10] * m[10])
	local deep = math.sqrt(m[4] * m[4] + m[8] * m[8] + m[12] * m[12])
	local right = { m[1] / across, m[5] / across, m[9] / across }
	local up = { m[2] / along, m[6] / along, m[10] / along }
	local forward = { m[4] / deep, m[8] / deep, m[12] / deep }
	-- Each row is 0 where the camera is.
	local a, b, c = -m[13] / across, -m[14] / along, -m[16] / deep
	return {
		x = right[1] * a + up[1] * b + forward[1] * c,
		y = right[2] * a + up[2] * b + forward[2] * c,
		z = right[3] * a + up[3] * b + forward[3] * c,
		right = right,
		up = up,
		forward = forward,
		halfWidth = deep / across,
		halfHeight = deep / along,
		fov = math.deg(2 * math.atan(deep / along)),
	}
end

-- A point through a matrix: where it is on the screen, from -1 to 1 each way, and how far before the camera. What isn't
-- before it (0 or less) has no place on the screen.
function Eye.project(m: Matrix, x: number, y: number, z: number): (number, number, number)
	local w = m[4] * x + m[8] * y + m[12] * z + m[16]
	return (m[1] * x + m[5] * y + m[9] * z + m[13]) / w, (m[2] * x + m[6] * y + m[10] * z + m[14]) / w, w
end

-- The point of the screen, a distance before the camera.
function Eye.point(eye: Eye, screenX: number, screenY: number, w: number): (number, number, number)
	local a, b = screenX * eye.halfWidth * w, screenY * eye.halfHeight * w
	local right, up, forward = eye.right, eye.up, eye.forward
	return eye.x + right[1] * a + up[1] * b + forward[1] * w,
		eye.y + right[2] * a + up[2] * b + forward[2] * w,
		eye.z + right[3] * a + up[3] * b + forward[3] * w
end

-- Whether a ball lies between the camera and a point.
function Eye.hidden(
	eye: Eye,
	x: number,
	y: number,
	z: number,
	ballX: number,
	ballY: number,
	ballZ: number,
	radius: number
): boolean
	local dx, dy, dz = x - eye.x, y - eye.y, z - eye.z
	local ox, oy, oz = eye.x - ballX, eye.y - ballY, eye.z - ballZ
	local a = dx * dx + dy * dy + dz * dz
	local b = dx * ox + dy * oy + dz * oz
	local c = ox * ox + oy * oy + oz * oz - radius * radius
	local d = b * b - a * c
	if d <= 0 or a == 0 then
		return false
	end
	-- How far along to the point, from 0 to 1, the ball starts.
	local near = (-b - math.sqrt(d)) / a
	return near > 0 and near < 1
end

return Eye
