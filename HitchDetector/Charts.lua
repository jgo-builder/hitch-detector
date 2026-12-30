-- Chart data for the dashboard. Pure functions: slice angles, stacked bins,
-- minute bins and compare rows. The window draws these; tests call them
-- without opening it.

local _, ns = ...
local Stats = ns.Stats
local Charts = {}
ns.Charts = Charts

local floor, max, min = math.floor, math.max, math.min

local CAUSE_ORDER = { "Addon", "Game", "Unmeasured", "Memory", "Loading" }
local SEV_ORDER = { "Minor", "Moderate", "Severe", "Critical" }

Charts.CAUSE_ORDER = CAUSE_ORDER
Charts.SEV_ORDER = SEV_ORDER

-- Pie slices whose angles sum to 360. Empty input, or every value 0, returns
-- no slices. A single positive value is one 360 degree slice.
-- items: array of { name, value, ... }. Extra fields are copied.
function Charts.Pie(items)
	items = items or {}
	local total = 0
	for i = 1, #items do
		local v = items[i].value or 0
		if v > 0 then total = total + v end
	end
	local out = {}
	if total <= 0 then return out, 0 end
	local used = 0
	local last
	for i = 1, #items do
		local src = items[i]
		local v = src.value or 0
		if v > 0 then
			local slice = {}
			for k, val in pairs(src) do slice[k] = val end
			slice.value = v
			slice.pct = v * 100 / total
			slice.start = used
			local sweep = v / total * 360
			slice.sweep = sweep
			used = used + sweep
			out[#out + 1] = slice
			last = slice
		end
	end
	-- Absorb rounding so the drawn pie closes.
	if last then
		last.sweep = last.sweep + (360 - used)
		if last.sweep < 0 then last.sweep = 0 end
	end
	return out, total
end

function Charts.CausePie(sum)
	sum = sum or {}
	local items = {}
	local cause = sum.cause or {}
	local causeMs = sum.causeMs or {}
	for _, name in ipairs(CAUSE_ORDER) do
		items[#items + 1] = {
			name = name,
			value = cause[name] or 0,
			ms = causeMs[name] or 0,
			count = cause[name] or 0,
		}
	end
	return Charts.Pie(items)
end

function Charts.CulpritPie(sum, limit)
	sum = sum or {}
	limit = limit or 6
	local items = {}
	local culprits = sum.culprits or {}
	local n = min(limit, #culprits)
	local shown = 0
	for i = 1, n do
		local c = culprits[i]
		local v = c.blame or c.hitches or 0
		shown = shown + v
		items[#items + 1] = {
			name = c.name, value = v, blame = c.blame, hitches = c.hitches,
			hitchMs = c.hitchMs, worst = c.worst,
		}
	end
	local rest = 0
	for i = n + 1, #culprits do rest = rest + (culprits[i].blame or culprits[i].hitches or 0) end
	if rest > 0 then items[#items + 1] = { name = "Other", value = rest } end
	return Charts.Pie(items)
end

-- Horizontal bars. pct is share of the top value (100 for the longest bar).
-- share is share of the total blame.
function Charts.CulpritBars(sum, limit)
	sum = sum or {}
	limit = limit or 8
	local culprits = sum.culprits or {}
	local out, top, total = {}, 0, 0
	local n = min(limit, #culprits)
	for i = 1, #culprits do total = total + (culprits[i].blame or 0) end
	for i = 1, n do
		local c = culprits[i]
		local blame = c.blame or 0
		if blame > top then top = blame end
		out[i] = {
			name = c.name, blame = blame, hitches = c.hitches or 0,
			hitchMs = c.hitchMs or 0, worst = c.worst or 0,
		}
	end
	for _, c in ipairs(out) do
		c.pct = top > 0 and (c.blame * 100 / top) or 0
		c.share = total > 0 and (c.blame * 100 / total) or 0
	end
	return out, top, total
end

-- Stack severity counts. parts[i] is the count; from/to are the stacked
-- offsets from 0. Empty bins stay at 0. Heights are fractions of `peak`
-- when peak is given, otherwise of the tallest stack (at least 1).
function Charts.Stack(columns, peak)
	columns = columns or {}
	local out = {}
	local tallest = 0
	for i = 1, #columns do
		local col = columns[i]
		local total = 0
		local parts = {}
		for s = 1, #SEV_ORDER do
			local n = 0
			if col then
				n = col[SEV_ORDER[s]] or col[s] or 0
			end
			parts[s] = n
			total = total + n
		end
		if total > tallest then tallest = total end
		out[i] = { parts = parts, total = total, label = col and col.label }
	end
	local scale = peak or tallest
	if scale < 1 then scale = 1 end
	for i = 1, #out do
		local row = out[i]
		local acc = 0
		row.stack = {}
		for s = 1, #SEV_ORDER do
			local n = row.parts[s]
			row.stack[s] = { name = SEV_ORDER[s], count = n, from = acc, to = acc + n, frac = n / scale }
			acc = acc + n
		end
		row.frac = row.total / scale
	end
	return out, scale
end

-- Hitches per minute, stacked by severity. Always at least one bin.
-- samples: hitch records with t (seconds) and ms.
function Charts.MinuteBins(samples, seconds)
	samples = samples or {}
	seconds = max(seconds or 0, 0)
	local minutes = max(1, math.ceil(seconds / 60))
	if seconds <= 0 and #samples == 0 then minutes = 1 end
	local bins = {}
	for i = 1, minutes do
		bins[i] = { Minor = 0, Moderate = 0, Severe = 0, Critical = 0, count = 0, label = i }
	end
	for i = 1, #samples do
		local h = samples[i]
		local t = h.t or 0
		local idx = floor(t / 60) + 1
		if idx < 1 then idx = 1 end
		if idx > minutes then idx = minutes end
		local tier = Stats and Stats.Tier(h.ms) or "Minor"
		bins[idx][tier] = (bins[idx][tier] or 0) + 1
		bins[idx].count = bins[idx].count + 1
	end
	return Charts.Stack(bins)
end

-- Frame-time and memory series. Prefers a once-a-second trace when present.
-- Otherwise uses hitch frame times, and heapKB on those hitches when set.
-- Returns { frame = { {t, v}... }, mem = { {t, v}... }, framePeak, memPeak }
function Charts.Series(trace, samples)
	local frame, mem = {}, {}
	local framePeak, memPeak = 0, 0
	if type(trace) == "table" and #trace > 0 then
		for i = 1, #trace do
			local p = trace[i]
			local t = p.t or p[1] or 0
			local ms = p.ms or p[2] or 0
			local kb = p.kb or p[3]
			frame[#frame + 1] = { t = t, v = ms }
			if ms > framePeak then framePeak = ms end
			if kb then
				mem[#mem + 1] = { t = t, v = kb }
				if kb > memPeak then memPeak = kb end
			end
		end
	else
		samples = samples or {}
		for i = 1, #samples do
			local h = samples[i]
			local t = h.t or 0
			local ms = h.ms or 0
			frame[#frame + 1] = { t = t, v = ms }
			if ms > framePeak then framePeak = ms end
			if h.heapKB then
				local kb = h.heapKB
				mem[#mem + 1] = { t = t, v = kb }
				local mag = kb < 0 and -kb or kb
				if mag > memPeak then memPeak = mag end
			end
		end
	end
	if framePeak < 1 then framePeak = 1 end
	return { frame = frame, mem = mem, framePeak = framePeak, memPeak = memPeak }
end

-- Compare rows, oldest first. score 0-100, rate is hitches a minute.
function Charts.Compare(sessions)
	sessions = sessions or {}
	local out = {}
	local scorePeak, ratePeak = 100, 1
	for i = #sessions, 1, -1 do
		local rec = sessions[i]
		if rec and not rec.mig then
			local seconds = rec.d or 0
			local count = rec.n or 0
			local rate = seconds > 0 and (count * 60 / seconds) or count
			local score = rec.sc
			if score then
				if rate > ratePeak then ratePeak = rate end
				out[#out + 1] = {
					n = i, score = score, grade = rec.gr or (Stats and Stats.Grade(score)) or "F",
					rate = rate, count = count, seconds = seconds,
				}
			end
		end
	end
	for _, row in ipairs(out) do
		row.scorePct = row.score
		row.ratePct = ratePeak > 0 and (row.rate * 100 / ratePeak) or 0
	end
	return out, scorePeak, ratePeak
end

-- Place a value on a 0-1 axis. span 0 maps to 0.
function Charts.Norm(v, peak)
	if not peak or peak <= 0 then return 0 end
	v = v or 0
	if v < 0 then v = 0 end
	if v > peak then v = peak end
	return v / peak
end
