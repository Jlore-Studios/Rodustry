--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/io/PropertiesUtils.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: chars are read as numbers from a Reader stand-in, and a line without an escape as a whole.
--[[
 *  Licensed to the Apache Software Foundation (ASF) under one or more
 *  contributor license agreements.  See the NOTICE file distributed with
 *  this work for additional information regarding copyright ownership.
 *  The ASF licenses this file to You under the Apache License, Version 2.0
 *  (the "License"); you may not use this file except in compliance with
 *  the License.  You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 *  Unless required by applicable law or agreed to in writing, software
 *  distributed under the License is distributed on an "AS IS" BASIS,
 *  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 *  See the License for the specific language governing permissions and
 *  limitations under the License.
]]

-- Loads and stores the key/value pairs of an ObjectMap of strings in java.util.Properties' line-oriented syntax.
--
-- A Reader and a Writer are src/core/java's; the text is read by Java's chars. store's date parameter doesn't write the
-- date: upstream passes it on as escapeUnicode, so with it every char outside printable ASCII is written as \uXXXX.
-- store(properties, writer, comment, date?) is both of Java's.
local ArcRuntimeException = require("../ArcRuntimeException")
local BufferedReader = require("../../../java/BufferedReader")
local Character = require("../../../java/Character")
local JavaString = require("../../../java/JavaString")
local ObjectMap = require("../../struct/ObjectMap")
local Threads = require("../Threads")
local Throwable = require("../../../java/Throwable")

local PropertiesUtils = {}

local NONE, SLASH, UNICODE, CONTINUE, KEY_DONE, IGNORE = 0, 1, 2, 3, 4, 5
local LINE_SEPARATOR = "\n"

local B, F, N, R, T, U = string.byte("bfnrtu", 1, 6)
local BS, FF, LF, CR, TAB, SPACE = 8, 12, 10, 13, 9, 32
local HASH, BANG, BACKSLASH, COLON, EQUALS = string.byte("#!\\:=", 1, 5)

-- What a letter after a backslash stands for.
local ESCAPES: { [number]: number } = table.freeze({ [B] = BS, [F] = FF, [N] = LF, [R] = CR, [T] = TAB })

-- All that the reader has.
local function textOf(reader: any): string
	local br = BufferedReader.new(reader)
	local chars, count = buffer.create(2 * 8192), 0
	while true do
		local room = buffer.len(chars) // 2 - count
		local n = br:read(chars, count, room)
		if n < 0 then
			return JavaString.fromChars(chars, 0, count)
		end
		count += n
		if n == room then
			local grown = buffer.create(2 * buffer.len(chars))
			buffer.copy(grown, 0, chars)
			chars = grown
		end
	end
end

-- From the start of a line, takes the lines that say what they mean without a look at each char, and returns where the first that doesn't
-- begins. A game's texts are thousands of lines, and few have an escape but "\n". One that is taken is empty, a comment, or a name of plain
-- letters, an equals sign, and a text without another escape that begins with a char of ASCII, or none.
local function plainLines(properties: ObjectMap.ObjectMap, text: string, at: number): number
	while true do
		local first = string.byte(text, at)
		if first == LF then
			at += 1
		elseif first == HASH or first == BANG then
			local stop = string.find(text, "\n", at, true)
			if stop == nil then
				return at
			end
			at = stop + 1
		else
			local key: any, value: any, after: any = string.match(text, "^([%w%.%-_]+)[ \t]*=[ \t]*([^\n]*)\n()", at)
			if key == nil then
				return at
			end
			if string.find(value, "\\", 1, true) ~= nil then
				-- Nearly all of them are a "\n". One at the end takes the next line along.
				if string.find(value, "\\[^n]") ~= nil or string.byte(value, -1) == BACKSLASH then
					return at
				end
				value = string.gsub(value, "\\n", "\n")
			end
			local begins = string.byte(value, 1)
			if begins ~= nil and (begins <= SPACE or begins > 0x7e) then
				return at
			end
			properties:put(key, value)
			at = after
			Threads.rest()
		end
	end
end

-- What load does in Java's try.
local function loadFrom(properties: ObjectMap.ObjectMap, reader: any)
	local mode, unicode, count = NONE, 0, 0
	local buf = buffer.create(2 * 40)
	local offset, keyLength = 0, -1
	local firstChar = true
	-- The text of a whole language is read in one go.
	Threads.rest(true)
	local text = textOf(reader)
	Threads.rest()
	-- A "\r" ends a line too: then each char is looked at.
	local plain = string.find(text, "\r", 1, true) == nil
	-- The line that is read char by char, how far, and where the next one begins.
	local line, place, length, at = buffer.create(0), 0, 0, 1

	local function read(): number
		if place == length then
			if at > #text then
				return -1
			end
			local stop = string.find(text, "\n", at, true) or #text
			line, length = JavaString.toChars(string.sub(text, at, stop))
			place, at = 0, stop + 1
		end
		place += 1
		return buffer.readu16(line, 2 * (place - 1))
	end

	local function put(char: number)
		if 2 * offset == buffer.len(buf) then
			local grown = buffer.create(2 * buffer.len(buf))
			buffer.copy(grown, 0, buf)
			buf = grown
		end
		buffer.writeu16(buf, 2 * offset, char)
		offset += 1
	end

	while true do
		if plain and place == length and mode == NONE and firstChar and offset == 0 and keyLength == -1 then
			at = plainLines(properties, text, at)
		end
		local nextChar = read()
		if nextChar == -1 then
			break
		end

		if mode == UNICODE then
			local digit = Character.digit(nextChar, 16)
			if digit >= 0 then
				unicode = unicode * 16 + digit
				count += 1
				if count < 4 then
					continue
				end
			elseif count <= 4 then
				error("IllegalArgumentException: Invalid Unicode sequence: illegal character", 0)
			end
			mode = NONE
			put(unicode)
			if nextChar ~= LF then
				continue
			end
		end
		if mode == SLASH then
			mode = NONE
			if nextChar == CR then
				mode = CONTINUE -- Look for a following \n
				continue
			elseif nextChar == LF then
				mode = IGNORE -- Ignore whitespace on the next line
				continue
			elseif nextChar == U then
				mode = UNICODE
				unicode = 0
				count = 0
				continue
			end
			nextChar = ESCAPES[nextChar] or nextChar
		else
			if nextChar == HASH or nextChar == BANG then
				if firstChar then
					repeat
						nextChar = read()
					until nextChar == -1 or nextChar == CR or nextChar == LF
					continue
				end
			elseif nextChar == LF or nextChar == CR then
				if nextChar == LF and mode == CONTINUE then -- Part of a \r\n sequence
					mode = IGNORE -- Ignore whitespace on the next line
					continue
				end
				mode = NONE
				firstChar = true
				if offset > 0 or (offset == 0 and keyLength == 0) then
					if keyLength == -1 then
						keyLength = offset
					end
					properties:put(
						JavaString.fromChars(buf, 0, keyLength),
						JavaString.fromChars(buf, keyLength, offset - keyLength)
					)
				end
				keyLength = -1
				offset = 0
				continue
			elseif nextChar == BACKSLASH then
				if mode == KEY_DONE then
					keyLength = offset
				end
				mode = SLASH
				continue
			elseif (nextChar == COLON or nextChar == EQUALS) and keyLength == -1 then -- if parsing the key
				mode = NONE
				keyLength = offset
				continue
			end

			if Character.isWhitespace(nextChar) then
				if mode == CONTINUE then
					mode = IGNORE
				end
				-- if key length == 0 or value length == 0
				if offset == 0 or offset == keyLength or mode == IGNORE then
					continue
				end
				if keyLength == -1 then -- if parsing the key
					mode = KEY_DONE
					continue
				end
			end
			if mode == IGNORE or mode == CONTINUE then
				mode = NONE
			end
		end
		firstChar = false
		if mode == KEY_DONE then
			keyLength = offset
			mode = NONE
		end
		put(nextChar)
	end

	if mode == UNICODE and count <= 4 then
		error("IllegalArgumentException: Invalid Unicode sequence: expected format \\uxxxx", 0)
	end
	if keyLength == -1 and offset > 0 then
		keyLength = offset
	end
	if keyLength >= 0 then
		local value = JavaString.fromChars(buf, keyLength, offset - keyLength)
		if mode == SLASH then
			value ..= "\0"
		end
		properties:put(JavaString.fromChars(buf, 0, keyLength), value)
	end
end

-- Adds the pairs in the reader's text to the map. The reader stays open.
function PropertiesUtils.load(properties: ObjectMap.ObjectMap, reader: any)
	if (properties :: any) == nil then
		error("NullPointerException: ObjectMap cannot be null", 0)
	elseif reader == nil then
		error("NullPointerException: Reader cannot be null", 0)
	end
	local ok, thrown = (pcall :: any)(loadFrom, properties, reader)
	if not ok then
		error(if Throwable.isIOException(thrown) then ArcRuntimeException.new(Throwable.of(thrown)) else thrown, 0)
	end
end

local ESCAPED: { [number]: string } = table.freeze({
	[LF] = "\\n",
	[CR] = "\\r",
	[TAB] = "\\t",
	[FF] = "\\f",
	[EQUALS] = "\\=",
	[COLON] = "\\:",
	[HASH] = "\\#",
	[BANG] = "\\!",
	[BACKSLASH] = "\\\\",
})

local function dumpString(s: string, escapeSpace: boolean, escapeUnicode: boolean): string
	local chars, n = JavaString.toChars(s)
	local out = {}
	-- Runs of chars that stand for themselves are kept whole, so a surrogate pair stays one.
	local start = 0
	for i = 0, n - 1 do
		local ch = buffer.readu16(chars, 2 * i)
		local text = ESCAPED[ch]
		if ch == SPACE then
			text = if i == 0 or escapeSpace then "\\ " else nil :: any
		elseif text == nil and escapeUnicode and (ch < 0x20 or ch > 0x7e) then
			text = string.format("\\u%04x", ch)
		end
		if text ~= nil then
			table.insert(out, JavaString.fromChars(chars, start, i - start))
			table.insert(out, text)
			start = i + 1
		end
	end
	table.insert(out, JavaString.fromChars(chars, start, n - start))
	return table.concat(out)
end

local function writeComment(writer: any, comment: string)
	writer:write("#")
	local chars, len = JavaString.toChars(comment)
	local curIndex, lastIndex = 0, 0
	while curIndex < len do
		local c = buffer.readu16(chars, 2 * curIndex)
		if c > 0xff or c == LF or c == CR then
			if lastIndex ~= curIndex then
				writer:write(JavaString.fromChars(chars, lastIndex, curIndex - lastIndex))
			end
			if c > 0xff then
				writer:write(string.format("\\u%04x", c))
			else
				writer:write(LINE_SEPARATOR)
				if c == CR and curIndex ~= len - 1 and buffer.readu16(chars, 2 * (curIndex + 1)) == LF then
					curIndex += 1
				end
				local after = if curIndex == len - 1 then -1 else buffer.readu16(chars, 2 * (curIndex + 1))
				if after ~= HASH and after ~= BANG then
					writer:write("#")
				end
			end
			lastIndex = curIndex + 1
		end
		curIndex += 1
	end
	if lastIndex ~= curIndex then
		writer:write(JavaString.fromChars(chars, lastIndex, curIndex - lastIndex))
	end
	writer:write(LINE_SEPARATOR)
end

-- Writes the map's pairs, one a line, after the comment if there is one, and flushes the writer, which stays open.
function PropertiesUtils.store(properties: ObjectMap.ObjectMap, writer: any, comment: string?, date: boolean?)
	local escapeUnicode = date == true
	if comment ~= nil then
		writeComment(writer, comment)
	end
	for _, entry in properties:entries() do
		writer:write(LINE_SEPARATOR)
		writer:write(dumpString(entry.key, true, escapeUnicode) .. "=" .. dumpString(entry.value, false, escapeUnicode))
	end
	writer:flush()
end

return table.freeze(PropertiesUtils)
