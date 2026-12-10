--!strict
-- Rodustry: derived from Arc arc-core/test/utils/QueueTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: JUnit's asserts are assert.equal; the failure messages are shorter.

local assert = require("../../../assert")
local Queue = require("../../../../src/core/arc/struct/Queue")
local Obj = require("../../../../src/core/java/Obj")

local function assertValues(q: Queue.Queue, ...: number)
	local values = { ... }
	for i = 0, #values - 1 do
		assert.equal(q:get(i), values[i + 1], `item {i}`)
	end
end

local function assertEqualsAndHash(q1: Queue.Queue, q2: Queue.Queue)
	assert.truthy(q1:equals(q2), "equal")
	assert.equal(q1:hashCode(), q2:hashCode(), "Hash codes are not equal")
end

return {
	resizableQueueTest = function()
		local q = Queue.new(8)

		assert.equal(q.size, 0, "New queue is not empty!")

		for i = 0, 99 do
			for j = 0, i - 1 do
				q:addLast(j)
				assert.equal(q:last(), j, `peekLast ({i})`)
				assert.equal(q.size, j + 1, `size ({i})`)
			end

			if i ~= 0 then
				assert.equal(q:first(), 0, `First thing is not zero ({i})`)
			end

			for j = 0, i - 1 do
				assert.equal(q:removeFirst(), j, `popped ({i})`)
				assert.equal(q.size, i - 1 - j, `size ({i})`)
			end

			assert.equal(q.size, 0, `Not empty after cycle {i}`)
		end

		for _ = 0, 55 do
			q:addLast(42)
		end
		q:clear()
		assert.equal(q.size, 0, "Clear did not clear properly")
	end,

	-- resizableQueueTest in reverse
	resizableDequeTest = function()
		local q = Queue.new(8)

		assert.equal(q.size, 0, "New deque is not empty!")

		for i = 0, 99 do
			for j = 0, i - 1 do
				q:addFirst(j)
				assert.equal(q:first(), j, `peek ({i})`)
				assert.equal(q.size, j + 1, `size ({i})`)
			end

			if i ~= 0 then
				assert.equal(q:last(), 0, `Last thing is not zero ({i})`)
			end

			for j = 0, i - 1 do
				assert.equal(q:removeLast(), j, `popped ({i})`)
				assert.equal(q.size, i - 1 - j, `size ({i})`)
			end

			assert.equal(q.size, 0, `Not empty after cycle {i}`)
		end

		for _ = 0, 55 do
			q:addFirst(42)
		end
		q:clear()
		assert.equal(q.size, 0, "Clear did not clear properly")
	end,

	getTest = function()
		local q = Queue.new(7)
		for i = 0, 4 do
			for j = 0, 3 do
				q:addLast(j)
			end
			assert.equal(q:get(0), q:first(), `get(0) is not equal to peek ({i})`)
			assert.equal(q:get(q.size - 1), q:last(), `get(size-1) is not equal to peekLast ({i})`)
			for j = 0, 3 do
				assert.equal(q:get(j), j)
			end
			for _ = 0, 4 - 2 do
				q:removeFirst()
				assert.equal(q:get(0), q:first(), `get(0) is not equal to peek ({i})`)
			end
			q:removeFirst()
			assert.equal(q.size, 0, "broken test")
			assert.errors(function()
				q:get(0)
			end, "index can't be >= size: 0 >= 0", "get() on empty queue did not throw")
		end
	end,

	removeTest = function()
		local q = Queue.new()

		-- head < tail
		for j = 0, 6 do
			q:addLast(j)
		end
		assertValues(q, 0, 1, 2, 3, 4, 5, 6)
		q:removeIndex(0)
		assertValues(q, 1, 2, 3, 4, 5, 6)
		q:removeIndex(1)
		assertValues(q, 1, 3, 4, 5, 6)
		q:removeIndex(4)
		assertValues(q, 1, 3, 4, 5)
		q:removeIndex(2)
		assertValues(q, 1, 3, 5)

		-- head >= tail and index >= head
		q:clear()
		for j = 2, 0, -1 do
			q:addFirst(j)
		end
		for j = 3, 6 do
			q:addLast(j)
		end
		assertValues(q, 0, 1, 2, 3, 4, 5, 6)
		q:removeIndex(1)
		assertValues(q, 0, 2, 3, 4, 5, 6)
		q:removeIndex(0)
		assertValues(q, 2, 3, 4, 5, 6)

		-- head >= tail and index < tail
		q:clear()
		for j = 2, 0, -1 do
			q:addFirst(j)
		end
		for j = 3, 6 do
			q:addLast(j)
		end
		assertValues(q, 0, 1, 2, 3, 4, 5, 6)
		q:removeIndex(5)
		assertValues(q, 0, 1, 2, 3, 4, 6)
		q:removeIndex(5)
		assertValues(q, 0, 1, 2, 3, 4)
	end,

	indexOfTest = function()
		local q = Queue.new()

		-- head < tail
		for j = 0, 6 do
			q:addLast(j)
		end
		for j = 0, 6 do
			assert.equal(q:indexOf(j, false), j)
		end

		-- head >= tail
		q:clear()
		for j = 2, 0, -1 do
			q:addFirst(j)
		end
		for j = 3, 6 do
			q:addLast(j)
		end
		for j = 0, 6 do
			assert.equal(q:indexOf(j, false), j)
		end
	end,

	iteratorTest = function()
		local q = Queue.new()

		local function walk()
			local iter = q:iterator()
			for j = 0, 6 do
				assert.equal(iter:next(), j)
			end
			iter = q:iterator()
			iter:next()
			iter:remove()
			assertValues(q, 1, 2, 3, 4, 5, 6)
			iter:next()
			iter:remove()
			assertValues(q, 2, 3, 4, 5, 6)
			iter:next()
			iter:next()
			iter:remove()
			assertValues(q, 2, 4, 5, 6)
			iter:next()
			iter:next()
			iter:next()
			iter:remove()
			assertValues(q, 2, 4, 5)
		end

		-- head < tail
		for j = 0, 6 do
			q:addLast(j)
		end
		walk()

		-- head >= tail
		q:clear()
		for j = 2, 0, -1 do
			q:addFirst(j)
		end
		for j = 3, 6 do
			q:addLast(j)
		end
		walk()
	end,

	-- Arc's #4300
	iteratorRemoveEdgeCaseTest = function()
		local queue = Queue.new()

		-- as a game would use it
		for i = 0, 99 do
			queue:addLast(i)
			if i > 50 then
				queue:removeFirst()
			end
		end

		local it = queue:iterator()
		while it:hasNext() do
			it:next()
			it:remove()
		end

		queue:addLast(1337)

		assert.equal(queue:first(), 1337)
	end,

	toStringTest = function()
		local q = Queue.new(1)
		assert.equal(q:toString(), "[]")
		q:addLast(4)
		assert.equal(q:toString(), "[4]")
		q:addLast(5)
		q:addLast(6)
		q:addLast(7)
		assert.equal(q:toString(), "[4, 5, 6, 7]")
	end,

	hashEqualsTest = function()
		local q1 = Queue.new()
		local q2 = Queue.new()

		assertEqualsAndHash(q1, q2)
		q1:addFirst(1)
		assert.truthy(not Obj.equals(q1, q2))
		q2:addFirst(1)
		assertEqualsAndHash(q1, q2)

		q1:clear()
		q1:addLast(1)
		q1:addLast(2)
		q2:addLast(2)
		assertEqualsAndHash(q1, q2)

		for i = 0, 99 do
			q1:addLast(i)
			q1:addLast(i)
			q1:removeFirst()

			assert.truthy(not Obj.equals(q1, q2))

			q2:addLast(i)
			q2:addLast(i)
			q2:removeFirst()

			assertEqualsAndHash(q1, q2)
		end
	end,
}
