--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/io/PropertiesUtils.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: reads a string and writes to a function, not Readers and Writers.
--
--  Licensed to the Apache Software Foundation (ASF) under one or more
--  contributor license agreements.  See the NOTICE file distributed with
--  this work for additional information regarding copyright ownership.
--  The ASF licenses this file to You under the Apache License, Version 2.0
--  (the "License"); you may not use this file except in compliance with
--  the License.  You may obtain a copy of the License at
--
--     http://www.apache.org/licenses/LICENSE-2.0
--
--  Unless required by applicable law or agreed to in writing, software
--  distributed under the License is distributed on an "AS IS" BASIS,
--  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
--  See the License for the specific language governing permissions and
--  limitations under the License.
--
-- Loads and stores an ObjectMap of strings in the line-oriented syntax of java.util.Properties: the bundles'.
--
-- - load's reader is the text it would read, and store's writer a function that takes each piece of text.
-- - store's last argument is called date in Java, but Java passes it on as escapeUnicode, so it writes no date: it
--   makes chars outside printable ASCII "\uXXXX". The port names it for what it does.
local Character = require("../../../java/Character")
local JavaString = require("../../../java/JavaString")
local ObjectMap = require("../../struct/ObjectMap")

local PropertiesUtils = {}

local NONE, SLASH, UNICODE, CONTINUE, KEY_DONE, IGNORE = 0, 1, 2, 3, 4, 5
local LINE_SEPARATOR = "\n"

-- The char codes both ways use.
local BACKSPACE, TAB, NEWLINE, FORM_FEED, RETURN = 8, 9, 10, 12, 13
local SPACE, BANG, HASH, COLON, EQUALS, BACKSLASH = 32, 33, 35, 58, 61, 92
-- What a letter after a backslash stands for.
local ESCAPES: { [number]: number } = {
	[string.byte("b")] = BACKSPACE,
	[string.byte("f")] = FORM_FEED,
	[string.byte("n")] = NEWLINE,
	[string.byte("r")] = RETURN,
	[string.byte("t")] = TAB,
}

local readu16, writeu16 = buffer.readu16, buffer.writeu16

-- Adds the key and value pairs in the text to the map. Errors if a \u escape is malformed.
function PropertiesUtils.load(properties: any, reader: string)
	if properties == nil then
		error("NullPointerException: ObjectMap cannot be null", 0)
	end
	if reader == nil then
		error("NullPointerException: Reader cannot be null", 0)
	end
	local chars, length = JavaString.toChars(reader)
	local position = 0
	-- The next char, or -1 at the end.
	local function read(): number
		if position >= length then
			return -1
		end
		position += 1
		return readu16(chars, 2 * (position - 1))
	end

	local mode, unicode, count = NONE, 0, 0
	-- Java's buf grows as it fills; no line outgrows the text.
	local buf = buffer.create(2 * length + 2)
	local offset, keyLength = 0, -1
	local firstChar = true

	local function put(ending: string)
		properties:put(
			JavaString.fromChars(buf, 0, keyLength),
			JavaString.fromChars(buf, keyLength, offset - keyLength) .. ending
		)
	end

	while true do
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
			else
				error("IllegalArgumentException: Invalid Unicode sequence: illegal character", 0)
			end
			mode = NONE
			writeu16(buf, 2 * offset, unicode)
			offset += 1
			continue
		end
		if mode == SLASH then
			mode = NONE
			if nextChar == RETURN then
				mode = CONTINUE -- Look for a following \n
				continue
			elseif nextChar == NEWLINE then
				mode = IGNORE -- Ignore whitespace on the next line
				continue
			elseif nextChar == string.byte("u") then
				mode = UNICODE
				unicode, count = 0, 0
				continue
			end
			nextChar = ESCAPES[nextChar] or nextChar
		else
			if (nextChar == HASH or nextChar == BANG) and firstChar then
				repeat
					nextChar = read()
				until nextChar == -1 or nextChar == RETURN or nextChar == NEWLINE
				continue
			elseif nextChar == NEWLINE and mode == CONTINUE then -- Part of a \r\n sequence
				mode = IGNORE -- Ignore whitespace on the next line
				continue
			elseif nextChar == NEWLINE or nextChar == RETURN then
				mode = NONE
				firstChar = true
				if offset > 0 or keyLength == 0 then
					if keyLength == -1 then
						keyLength = offset
					end
					put("")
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
		writeu16(buf, 2 * offset, nextChar)
		offset += 1
	end
	if mode == UNICODE then
		error("IllegalArgumentException: Invalid Unicode sequence: expected format \\uxxxx", 0)
	end
	if keyLength == -1 and offset > 0 then
		keyLength = offset
	end
	if keyLength >= 0 then
		put(if mode == SLASH then "\0" else "")
	end
end

local function hex(ch: number): string
	return string.format("\\u%04x", ch)
end

-- What a key or a value writes: spaces as "\ " in a key and at a value's start, and the syntax's own chars escaped.
local function dumpString(text: string, escapeSpace: boolean, escapeUnicode: boolean): string
	local chars, length = JavaString.toChars(text)
	local out = {}
	-- Chars that write as themselves gather here, so a surrogate pair stays whole.
	local plain = buffer.create(2 * length)
	local gathered = 0
	local function add(piece: string)
		if gathered > 0 then
			table.insert(out, JavaString.fromChars(plain, 0, gathered))
			gathered = 0
		end
		table.insert(out, piece)
	end
	for i = 0, length - 1 do
		local ch = readu16(chars, 2 * i)
		if ch == BACKSLASH then
			add("\\\\")
		elseif ch == SPACE and (i == 0 or escapeSpace) then
			add("\\ ")
		elseif ch == NEWLINE then
			add("\\n")
		elseif ch == RETURN then
			add("\\r")
		elseif ch == TAB then
			add("\\t")
		elseif ch == FORM_FEED then
			add("\\f")
		elseif ch == EQUALS or ch == COLON or ch == HASH or ch == BANG then
			add("\\" .. string.char(ch))
		elseif (ch < 0x20 or ch > 0x7e) and escapeUnicode then
			add(hex(ch))
		else
			writeu16(plain, 2 * gathered, ch)
			gathered += 1
		end
	end
	add("")
	return table.concat(out)
end

local function writeComment(writer: (string) -> (), comment: string)
	writer("#")
	local chars, len = JavaString.toChars(comment)
	local curIndex, lastIndex = 0, 0
	while curIndex < len do
		local c = readu16(chars, 2 * curIndex)
		if c > 0xff or c == NEWLINE or c == RETURN then
			if lastIndex ~= curIndex then
				writer(JavaString.fromChars(chars, lastIndex, curIndex - lastIndex))
			end
			if c > 0xff then
				writer(hex(c))
			else
				writer(LINE_SEPARATOR)
				if c == RETURN and curIndex ~= len - 1 and readu16(chars, 2 * (curIndex + 1)) == NEWLINE then
					curIndex += 1
				end
				local after = if curIndex == len - 1 then -1 else readu16(chars, 2 * (curIndex + 1))
				if after ~= HASH and after ~= BANG then
					writer("#")
				end
			end
			lastIndex = curIndex + 1
		end
		curIndex += 1
	end
	if lastIndex ~= curIndex then
		writer(JavaString.fromChars(chars, lastIndex, curIndex - lastIndex))
	end
	writer(LINE_SEPARATOR)
end

-- Writes each pair on a line of its own, after the comment if there is one.
function PropertiesUtils.store(
	properties: ObjectMap.ObjectMap,
	writer: (string) -> (),
	comment: string?,
	escapeUnicode: boolean?
)
	if comment ~= nil then
		writeComment(writer, comment)
	end
	local escape = escapeUnicode == true
	for _, entry in properties:entries() do
		writer(LINE_SEPARATOR)
		writer(`{dumpString(entry.key, true, escape)}={dumpString(entry.value, false, escape)}`)
	end
end

return table.freeze(PropertiesUtils)
