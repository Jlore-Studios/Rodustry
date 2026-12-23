--!strict
-- Rodustry: original file (GPL-3.0).
-- Whether a capital sigma ends its word, for String.toLowerCase: Java makes it a final sigma (U+03C2) if a cased letter is
-- before it in its word and none after, and breaks words as java.text's word BreakIterator does. This is that much of the
-- iterator, worked out from what Java 21 does with every code point and with random strings
-- (tools/extract/VectorsArcSigma.java, data/upstream/vectors/sigma.json, which the spec holds both to).
--
-- A word is letters and digits, each with the marks after it. Two letters may have one character of midLetter between them,
-- and two digits one of midDigit, if no mark comes after that. A danda may be between a letter and a digit. What is ignored
-- counts as not there. Java asks its iterator place by place, and that takes the place after a character past U+FFFF for the
-- end of a word, unless it is the text's first: so no letter is looked for beyond one.
local WordBreak = {}

-- Runs of code points: "gap,length" in base 36, a gap from the end of the run before, and a length of 1 left out.
WordBreak.CLASSES = table.freeze({
	letter = table.concat({
		"1t,q 6,q 1b a 4 5,n 1,v 1,cq 4,c e,5 7 1 3l,5 1,2 2,4 1 6 1,3 1 1,k 1,2b 1,3v 8,4m 1,12 2 6,15 1z,r",
		"4,4 19,17 z,2 1,2r 1 f,2 7,2 a,3 2 g 1,u t,2h b o,x 9,2 4 5,m 4 9 3 n,p 7,b 5,o 1,6 h,16 1l,1j 1 1,4",
		"8,4 1,3 7,a f,g 1,2 1,8 2,2 2,m 1,7 1 3,4 3,4 6,2 2,2 1 8 4,2 1,3 e,2 a 6 1,6 4,2 2,m 1,7 1,2 1,2",
		"1,2 4,3 o,4 1 j,3 e 1,9 1,3 1,m 1,7 1,2 1,5 3,4 8 1,2 3 f,2 n 8,2 1,8 2,2 2,m 1,7 1,2 1,5 3,2 1 6,2",
		"2,2 a 4,2 1,3 f h 1,6 3,3 1,4 3,2 1 1,2 3,2 3,3 3,c 4,2 1,2 3,3 1,3 3 6 15,3 1,8 1,3 1,n 1,g 3 3,4",
		"j,3 2 2,2 u 1,2 1,8 1,3 1,n 1,a 1,5 3,2 1,5 2,2 1,2 9,2 6,2 1,2 f,3 e,b 1,3 1,15 2,4 5,3 1,3 1 5,4",
		"7,3 o,6 2,2 1,i 3,o 1,9 1 2,7 8,3 6,8 i,2 d,1c 1,2 c,7 1m,2 1 1,5 1,o 1 1,a 1,2 9 2,5 1 l,4 w 1p,a",
		"1,10 i 8,5 37,19 4 6 2,2 2 g,8 2,4 3,g 4,d 1,2 2,6 1,2 a,3 3,12 1 5 2,17 1,99 1,4 2,7 1 1,4 2,15 1,4",
		"2,x 1,4 2,7 1 1,4 2,f 1,1l 1,4 2,1v 11,g g,2e 2,6 3,h8 2,h 1,q 5,23 6,8 7,i 3 9,j 2 b,i e,d 1,3 f,1g",
		"2 7,8 1,2 e 4 1v,2h 7,5 2,y 1 5,1y a,v 4,4 2,3 4,2 1,6 n,u 2,5 b,18 4,q 1i,n 2,2 5,1i 1 9 1,2 8,6 1g",
		"2k,1c 1 5 1,5 1,a 1h,w 4,2 2 3,2 a,18 1 2,3 1 3,2 c,18 8,2 n,3 a,10 2,9 7,17 2,3 x 7,4 1,6 1,3 2",
		"5,5c 1s,7q 2,6 2,12 2,6 2,8 1 1 1 1,v 2,1h 1,7 1 3,3 1,7 3,4 2,6 4,d 5,3 1,7 38 d g,d 2t 4 2,a 1 3,5",
		"6 1 1 1,4 1,b 2,4 5,5 4 1g,2 22j,6d 6,4 3,2 c,12 1 5 2,1k 7 g,n 9,7 1,7 1,7 1,7 1,7 1,7 1,7 1,7 28",
		"d2 13,2 1,5 5,2 2g,2 8 2n 5,17 1,2m h,w 1c,g e8,534 g6e,yv 1v,1a 2,7h 3,g a,2 k,1b g,v 2,1y 1d,9",
		"2,2v 2,1s 5,2 1 1,5 o,g 1,3 1,4 1,p 2 o,1g c,1w 1a,6 3 1,2 b,s a,n b,2 c,t 6,1c 1,2 4,2 2,3 e g,5",
		"1,a a,5 1,15 6,2 2,2 b,3 1,8 1 i,n 3,2 1,1f 1 3,2 2,5 2 1 o,3 2,c 2,2 2,4 b,6 2,6 2,6 9,7 1,7 1,17",
		"1,e 6,39 1,2 1,2 1 j,8mc c,n 4,1d 6r6,1s 2,2y 12,7 c,5 5 1,a 1,d 1,5 1 1,2 1,2 1,30 x,a3 i,1s 2,1i",
		"14,c 38,5 1,3r 10,q 6,q b,2h 3,6 2,6 2,6 2,3 z,c 1,q 1,j 1,2 1,f 2,e y,3f at,t 3,1d 1b,w d,k 1,8",
		"6,12 a,u 2,10 4,8 1c,4e i,10 4,10 4,14 8,1g c,b 1,f 1,7 1,2 1,b 1,f 1,7 1,2 1v,8n 9,m a,8 o,6 1,16",
		"1,9 1x,6 2 1,18 1,2 3 2,n a,n 9,v 1t,j 1,2 a,m a,q 1y,1k 6,2 1s f,4 1,3 1,t 16,t 3,t z,8 1,s r,1i",
		"a,m a,j d,i 32,21 1j,1f d,1f d,10 9o,16 6,2 26,t a 8,m 16,i 1a,l r,n 9 1,1i 1l,2 2 c,1d 4,2 n,p q,10",
		"5 n,4 8,z 3 b,1g 9,6 9 b 1 z,i 1,s 3,2 1 9,2 1r,7 1 1,4 1,f 1,a 7,1b 1,3 v,2 1,8 2,2 2,m 1,7 1,2 1,5",
		"3,3 1,4 2,2 2,3 2 6 5,7 4c,1k 8,2 3 1,4 k,3 u,1f 6 1,4 2 2,2 1 54,1e 6,4 2 p,4 10,1f 8,2 1 5 1n,17 1",
		"1,2 6 1 1z,r 5,2 4 p,7 55,1b 9 2v,1s v,8 2 2,8 1,2 1,u 1,2 4 1,4 2l,8 2,16 8,4 1 1,2 r a,14 6,2 l",
		"6,2 3,1a d 5 i,21 7b,9 1,12 e 1 1d,u p 7 2 23,7 1,2 1,12 l p,6 1,2 1,11 4,2 1 1 93,j 2,2 b,f 1,10",
		"8,2 1 32 27,pm 6e,5g 218,2p f,ts h,6 33t,g7 6nt,ft 7,v h,27 h,u i,1c g,4 v,l 5,j j4,1s 3k,23 5,1k",
		"b,d 1s,2 1 c,2 e,4qg 8,zt 6w7,4 1,7 1,2 1,83 f t,3 2 e,4 8,b0 1s4,2z 5,d 3,9 7,a 43v,2 6,6 i5,2d",
		"1,1z 1,2 2 2,2 2,4 1,c 1 1,7 1,1t 1,4 2,8 1,7 1,s 1,4 1,5 1 3,7 1,9g 2,p 1,p 1,v 1,p 1,v 1,p 1,v 1,p",
		"1,v 1,p 1,8 1f8,v 6,6 79,1q 42,19 a,7 g 8x,u i,18 dg,s l0,7 1,4 1,2 1,f 1,5h 1n,1w 7 xg,4 1,r 1,2 1",
		"2 1,a 1,4 1 1 6 4 1 1 1,3 1,2 1 2 1 1 1 1 1,2 1 2,4 1,7 1,4 1,4 1 1,a 1,h 5,3 1,5 1,h 3es,1ald",
		"2e7,8mo",
	}, " "),
	digit = table.concat({
		"1c,a 3c,2 5 2,3 141,a 3q,a 5i,a bg,a 3a,a 4,6 30,a 3a,a 3a,a 2,6 32,d 37,a 8,7 2v,a 2w,7 7,j 31,a",
		"2o,a 3a,a 1y,k 7g,a 1y,a jz,k oh,3 6n,a 6,a m,a 8c,a 3k,b 4l,a 6,a 52,a 2e,a 3q,a 6,a t2 3,6 6,a",
		"5i,1f 2,5 k6,1o 26,m hi,u 12h ll p,9 e,3 9j,4 3u,a u,8 1,f w,a 13,f msg,a 58,a 8w,6 4a,a 12,a 5i,a",
		"m,a 2e,a ba,a geu,a dp,19 c,1l h,2 9h,r 10,4 t 8 3q,5 5m,a q6,8 p,7 13,9 23,5 m,6 4g,2 2,g 2,1a 1s,9",
		"1g,2 u,3 23,5 2w,8 o,8 15,7 96,6 1c,a 86,v 4e,a 16,4 34,7 3q,u 3k,a 1o,a 40,a 7,k 6z,a 9i,a 3a,a",
		"ae,a 2u,a 2u,c bo,j 2l,a l2,t 6b,a 1y,a bq,a 2u,l tn,33 dtd,a 2e,a 3q,a 1,7 m6,n js9,k c,k 30,p",
		"ut,1e 1ts,a bq,a dy,a r1,9 3k,a lz,1n 1,3 1,4 24,19 1,f qq,d 25f,a",
	}, " "),
	mark = table.concat({
		"lc,34 7n,7 7b,19 1 1,2 1,2 1 20,b 1c,l g 2t,7 2,6 2,2 1,4 z u,r 2j,b 1m,9 9 o,4 1,9 1,3 1,5 17,3",
		"1o,8 16,o 1,w 1j 1 4,8 4 3,7 a,2 t 1m 4,4 8 k,2 q 2,2 1l 4,2 4,2 2,3 3 u,2 3 b,2 1l 4,5 1,2 4 k,2",
		"m,6 1 1m 2 1,4 8 7,2 b,2 u 1p c 1e 3 1j 1,3 5,3 1,4 7,2 b,2 t 1m 2 6 5,2 k,2 s,2 1l,2 4,4 8 k,2 t 20",
		"7,3 1 2i 2,7 c,8 2q 2,9 b,7 21,2 r 1 1 1j,e 1,5 1,2 5,b 1,10 9 2u,4 1,6 1,2 2,2 p,2 4,3 g,4 d 2,2 6",
		"f jj,3 qa,3 t,2 u,2 u,2 1s,2 1,7 8 2,b 9 19,3 1 39,2 y 3a,3 4,2 9 6,3 63,2 2 1m 1,7 1 1 2,8 6,a 2",
		"1c,v 1d,4 1c 1,5 1 5 14,9 c,2 w,4 2,2 1,3 1k 1,2 3 1,3 1m,8 2,2 48,3 1,d 1,7 4 6 3,2 5i,1s k0,x",
		"2da,3 3x 2o,w fe,4 2z,2 n9w,4 1,a w,2 28,2 7k 3 4 p,2 5 47,2 q,i d 12,8 p,b 1a,3 1c 2,4 2,2 13 1v,6",
		"2,2 2,2 c 8 1b 1f 1,3 2,2 5,2 1 16,2 8 6m 2 4 fn4 kh,g g,g r1 6a 45,5 1ae,3 1,2 5,4 14,3 4 4l,2 fx,4",
		"ar,2 28,3 1y,b 1d,4 3f 1i,f 15 2,2 a,3 1d,4 2,2 7 1p,3 10,5 1,8 1q c,2 1g,9 a,4 2 2n,3 2 1,2 6 2 4d",
		"3,8 l,2 1l,2 3 11,7 3,5 5f,8 2,3 1 n 2c,6 1 4,2 1,2 6m,4 6,2 1,2 r,2 2d,8 2 1,2 2y 1 2,6 1 2t,3 2,4",
		"1,5 77,9 1,2 74,2 1 4 40,4 2,2 4 w,a 14,6 2,4 8 9,6 2,3 1a,d 1,2 ba,7 1,6 1 2a,m 2,7 1,2 1,2 3e,6 3",
		"1,2 1,7 1 20,2 3 1 9n,2 b,2 1g,5 5 1 459 6,f asa,5 1n,7 t4 1r,4 29 f5k,2 3mp,1a 2,n f4,3 h,8 2,7 u,4",
		"44,3 1iz,1j 4,1e 8 e m,5 1,f 11s,7 1,h 2,7 1,2 1,5 2s 4g,7 af 1p,4 e4,4 rk,7 31,7 gzhx,6o",
	}, " "),
	ignored = "16o,6 m 5c 1d ao,2 28 2zv 1ks,5 q,5 1d,5 1,a 17yn 6x,3 ab8,f qxt,3 440,7 h412,2n",
	midLetter = "y 4 5,2 1c 25 yk 1f 2td sl 1l5,6 h n,2 j 2pu 2 v,2 4 s ce j 33 14ls,4 o,3 8 a 4p 1d 31p",
	midDigit = "y 4 4 1 18c",
	danda = "1us,2",
	cased = table.concat({
		"1t,q 6,q 1m a,n 1,v 1,5f 1,4 4,5s 1,10 7,2 u,5 2o 16,4 2,2 2,4 1 6 1,3 1 1,k 1,2b 1,3v 8,4m 1,12",
		"9,15 26v,12 1 5 2,17 2,3 io,2e 2,6 1oi,9 7,17 2,3 1s,2q 9,d 1,y 2t,7q 2,6 2,12 2,6 2,8 1 1 1 1,v",
		"2,1h 1,7 1 3,3 1,7 3,4 2,6 4,d 5,3 1,7 79 4 2,a 1 3,5 6 1 1 1,4 1,6 4 2,4 5,5 4 h,w 3,2 22j,3g 2,2v",
		"6,4 3,2 c,12 1 5 nwy,1a i,s 3q,26 1,n 3,4 1,1n 5,2 1 1,5 r,2 3 mt,17 5,9 7,28 fnk,7 c,5 sp,q 6,q",
		"x1,28 2o,10 4,10 38,b 1,f 1,7 1,2 1,b 1,f 1,7 1,2 1c3,1f d,1f 2b1,1s gv4,1s k1s,2d 1,1z 1,2 2 2,2",
		"2,4 1,c 1 1,7 1,1t 1,4 2,8 1,7 1,s 1,4 1,5 1 3,7 1,9g 2,p 1,p 1,v 1,p 1,v 1,p 1,v 1,p 1,v 1,p 1,8",
		"1f8,a 1,k 6,6 1xx,1w",
	}, " "),
})

-- Each class's runs as first and last code points in turn.
local decoded: { [string]: { number } } = {}

local function decode(class: string): { number }
	local runs = {}
	local at = 0
	for gap, length in string.gmatch(WordBreak.CLASSES[class], "(%w+),?(%w*)") do
		at += tonumber(gap, 36) :: number
		local count = if length == "" then 1 else tonumber(length, 36) :: number
		table.insert(runs, at)
		table.insert(runs, at + count - 1)
		at += count
	end
	decoded[class] = runs
	return runs
end

-- Whether a code point is of the class.
function WordBreak.is(class: string, ch: number): boolean
	local runs = decoded[class] or decode(class)
	local low, high = 1, #runs // 2
	while low <= high do
		local mid = (low + high) // 2
		if ch < runs[mid * 2 - 1] then
			high = mid - 1
		elseif ch > runs[mid * 2] then
			low = mid + 1
		else
			return true
		end
	end
	return false
end

local is = WordBreak.is

local function kind(ch: number?): string?
	if ch == nil then
		return nil
	end
	return if is("letter", ch) then "letter" elseif is("digit", ch) then "digit" else nil
end

local MID = table.freeze({ letter = "midLetter", digit = "midDigit" })

-- Whether there is a cased letter in the word of the letter chars[at], on the side step (1 or -1) goes to.
local function casedBeside(chars: { number }, at: number, step: number): boolean
	local current = "letter"
	-- The next that isn't ignored, from k on.
	local function past(k: number): number
		while chars[k] ~= nil and is("ignored", chars[k]) do
			k += step
		end
		return k
	end
	-- Whether one of chars[from] to chars[to] is cased, as far as Java looks.
	local reach = at + step
	local function casedIn(from: number, to: number): boolean
		for m = from, to, step do
			while reach ~= m + step do
				local passed = if step == 1 then reach - 1 else reach
				if chars[passed] > 0xffff and passed ~= 1 then
					return false
				end
				reach += step
			end
			if is("cased", chars[m]) then
				return true
			end
		end
		return false
	end
	local k = at + step
	while true do
		-- marks are of the character before them
		local from = k
		local marked = false
		while chars[k] ~= nil and (is("mark", chars[k]) or is("ignored", chars[k])) do
			marked = marked or is("mark", chars[k])
			k += step
		end
		local base = chars[k]
		local found = kind(base)
		if step == 1 then
			-- these are the marks of a character already in the word
			if casedIn(from, k - 1) then
				return true
			end
		end
		if found == nil and base ~= nil and (step == 1 or not marked) then
			-- one between two of a kind, or a danda, whose own marks would end the word
			local beyond = past(k + step)
			local marks = beyond
			if step == -1 then
				while chars[beyond] ~= nil and (is("mark", chars[beyond]) or is("ignored", chars[beyond])) do
					beyond -= 1
				end
			end
			local other = kind(chars[beyond])
			local joins = other ~= nil
				and (
					(other == current and is(MID[current], base))
					or (is("danda", base) and current == (if step == 1 then "letter" else "digit") and other ~= current)
				)
			if joins then
				from, k, found = marks, beyond, other
			end
		end
		if found == nil then
			return false
		end
		if step == -1 then
			if casedIn(from, k + 1) then
				return true
			end
		end
		if casedIn(k, k) then
			return true
		end
		current = found
		k += step
	end
end

-- Whether the capital sigma chars[at] is a final one. chars are code points.
function WordBreak.endsWord(chars: { number }, at: number): boolean
	return casedBeside(chars, at, -1) and not casedBeside(chars, at, 1)
end

return table.freeze(WordBreak)
