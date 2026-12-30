-- The report dashboard: donut charts, stacked severity bars, culprit bars,
-- a frame-time and memory series, and a session compare. Built on first
-- open. Nothing runs while it is hidden.
--
-- The look follows Polestar's on-screen panels (night ground, hairline
-- border, accent on the active tab): Polestar, Copyright (c) 2026 The
-- Polestar authors, GPL-3.0, https://github.com/Polestar-Guides/polestar.
-- Drawn with the client's own textures. No Polestar file is loaded.
-- Charts are original drawing, not Details! code or art.
--
-- Plain frames only. No secure templates, and no game frame is touched.

local _, ns = ...
local Core, Stats, Charts = ns.Core, ns.Stats, ns.Charts
local Dash = {}
ns.Dashboard = Dash

local fmt = string.format
local floor, max, min = math.floor, math.max, math.min
local cos, sin, rad, atan2, deg = math.cos, math.sin, math.rad, math.atan2, math.deg
local WHITE = "Interface\\Buttons\\WHITE8X8"
local MASK = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local WIDTH, HEIGHT = 640, 420
local MIN_W, MIN_H = 520, 360
local SPOKES = 72
local TABS = { "Overview", "Timeline", "Culprits", "Session", "Compare" }

local GRADE_COLOR = {
	A = { 0.25, 0.82, 0.35 }, B = { 0.55, 0.82, 0.30 }, C = { 0.95, 0.78, 0.18 },
	D = { 0.95, 0.55, 0.18 }, F = { 0.90, 0.22, 0.18 },
}
local CAUSE_COLOR = {
	Addon = { 0.35, 0.65, 1 }, Game = { 0.95, 0.75, 0.25 }, Unmeasured = { 0.65, 0.65, 0.7 },
	Memory = { 0.75, 0.45, 0.9 }, Loading = { 0.4, 0.8, 0.75 }, Other = { 0.55, 0.55, 0.6 },
}
local SEV_COLOR = {
	Minor = { 0.35, 0.75, 0.4 }, Moderate = { 0.9, 0.8, 0.25 },
	Severe = { 0.95, 0.5, 0.2 }, Critical = { 0.9, 0.22, 0.18 },
}
local BAR_COLORS = {
	{ 0.35, 0.65, 1 }, { 0.95, 0.75, 0.25 }, { 0.40, 0.80, 0.75 }, { 0.75, 0.45, 0.90 },
	{ 0.95, 0.50, 0.20 }, { 0.55, 0.82, 0.30 }, { 0.90, 0.40, 0.55 }, { 0.70, 0.70, 0.78 },
}

Dash.GRADE_COLOR, Dash.CAUSE_COLOR, Dash.SEV_COLOR = GRADE_COLOR, CAUSE_COLOR, SEV_COLOR

local frame, tip, tab, pick
local panels = {}

-- Kept so existing tests that call the old helpers still pass.
function Dash.CauseBars(sum)
	local order = Charts.CAUSE_ORDER
	local total = 0
	for _, k in ipairs(order) do total = total + ((sum.causeMs and sum.causeMs[k]) or 0) end
	local out = {}
	for _, k in ipairs(order) do
		local ms = (sum.causeMs and sum.causeMs[k]) or 0
		out[#out + 1] = { name = k, ms = ms, pct = Stats.Pct(ms, total), count = (sum.cause and sum.cause[k]) or 0 }
	end
	return out, total
end

function Dash.SeverityBars(sum)
	local order = Charts.SEV_ORDER
	local total = sum.count or 0
	local out = {}
	for _, k in ipairs(order) do
		local n = (sum.severity and sum.severity[k]) or 0
		out[#out + 1] = { name = k, count = n, pct = Stats.Pct(n, total) }
	end
	return out, total
end

function Dash.Timeline(samples, seconds, bins)
	bins = bins or 40
	seconds = max(seconds or 0, 0.001)
	local out = {}
	for i = 1, bins do out[i] = { ms = 0, count = 0, tier = nil } end
	for _, h in ipairs(samples or {}) do
		local t = h.t or 0
		local i = min(bins, max(1, floor(t / seconds * bins) + 1))
		local b = out[i]
		b.count = b.count + 1
		if (h.ms or 0) >= b.ms then
			b.ms = h.ms or 0
			b.tier = Stats.Tier(h.ms)
			b.sample = h
		end
	end
	return out
end

function Dash.CulpritBars(sum)
	return Charts.CulpritBars(sum, 8)
end

function Dash.Trend(sessions)
	local rows = Charts.Compare(sessions)
	return rows
end

local function tex(parent, layer)
	local t = parent:CreateTexture(nil, layer or "ARTWORK")
	t:SetTexture(WHITE)
	return t
end

local function edge(parent)
	local t = parent:CreateTexture(nil, "BORDER")
	t:SetTexture(WHITE)
	t:SetVertexColor(0.40, 0.75, 1, 0.55)
	return t
end

local function paintEdges(host, edges)
	edges[1]:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	edges[1]:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
	edges[1]:SetHeight(1)
	edges[2]:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
	edges[2]:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
	edges[2]:SetHeight(1)
	edges[3]:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
	edges[3]:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
	edges[3]:SetWidth(1)
	edges[4]:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
	edges[4]:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
	edges[4]:SetWidth(1)
end

local function locked()
	local st = Core.Settings()
	return st and st.dashLock
end

local function showTip(owner, text)
	if not tip then return end
	tip.label:SetText(text or "")
	tip:SetHeight(36)
	tip:ClearAllPoints()
	tip:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 4)
	tip:Show()
end

local function hideTip() if tip then tip:Hide() end end

local function saveGeom()
	if not (frame and HitchDetectorDB) then return end
	local x, y = frame:GetCenter()
	if x and y then HitchDetectorDB.dashPos = { floor(x + 0.5), floor(y + 0.5) } end
	local w, h = frame:GetWidth(), frame:GetHeight()
	if w and h then HitchDetectorDB.dashSize = { floor(w + 0.5), floor(h + 0.5) } end
end

local function place()
	frame:ClearAllPoints()
	local size = HitchDetectorDB and HitchDetectorDB.dashSize
	if type(size) == "table" and type(size[1]) == "number" then
		frame:SetSize(max(MIN_W, size[1]), max(MIN_H, size[2] or MIN_H))
	else
		frame:SetSize(WIDTH, HEIGHT)
	end
	local pos = HitchDetectorDB and HitchDetectorDB.dashPos
	if type(pos) == "table" and type(pos[1]) == "number" then
		frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", pos[1], pos[2])
	else
		frame:SetPoint("CENTER")
	end
end

local function sessionSamples()
	if pick and pick > 0 then
		local rec = Core.Sessions()[pick]
		if rec and not rec.mig then
			local samples = {}
			for _, row in ipairs(rec.h or {}) do
				local h = Core.DecodeHitch(row)
				if h then samples[#samples + 1] = h end
			end
			return samples, rec.d or 0, rec.trace
		end
	end
	local s = Core.Session()
	return s.samples or {}, s.seconds or 0, s.trace
end

local function currentSummary()
	if pick and pick > 0 then
		local rec = Core.Sessions()[pick]
		if not rec or rec.mig then return Core.LiveSummary(), "Saved session" end
		local samples = sessionSamples()
		return Stats.Summarize(samples, rec.d or 0, rec.m or 0), Core.SessionLine(pick, rec)
	end
	return Core.LiveSummary(), "This session"
end

local function hideList(list)
	if not list then return end
	for i = 1, #list do list[i]:Hide() end
end

local function sliceAt(slices, angle)
	-- angle: 0 at 12 o'clock, clockwise, degrees
	for i = 1, #slices do
		local s = slices[i]
		local a = angle - s.start
		if a < 0 then a = a + 360 end
		if a < s.sweep or (i == #slices and a <= s.sweep + 0.01) then return s end
	end
	return slices[#slices]
end

local function paintDonut(donut, slices, radius)
	radius = radius or 54
	local inner = radius * 0.55
	if #slices == 0 then
		for i = 1, SPOKES do donut.spokes[i]:Hide() end
		donut.note:SetText("No data")
		donut.slices = slices
		return
	end
	donut.note:SetText("")
	for i = 1, SPOKES do
		local mid = (i - 0.5) * (360 / SPOKES)
		local slice = sliceAt(slices, mid)
		local spoke = donut.spokes[i]
		local rgb = (slice and (CAUSE_COLOR[slice.name] or BAR_COLORS[(i % #BAR_COLORS) + 1])) or { 0.3, 0.3, 0.3 }
		if slice and not CAUSE_COLOR[slice.name] then
			rgb = BAR_COLORS[((slice.colorIndex or i) - 1) % #BAR_COLORS + 1]
		end
		spoke:ClearAllPoints()
		local ang = rad(mid)
		local dist = (radius + inner) / 2
		spoke:SetPoint("CENTER", donut, "CENTER", sin(ang) * dist, cos(ang) * dist)
		spoke:SetSize(max(3, radius - inner + 2), max(4, (2 * math.pi * dist) / SPOKES + 1))
		if spoke.SetRotation then spoke:SetRotation(-ang) end
		spoke:SetVertexColor(rgb[1], rgb[2], rgb[3], 1)
		spoke:Show()
	end
	donut.slices = slices
	donut.radius = radius
end

local function donutTip(donut)
	local slices = donut.slices or {}
	if #slices == 0 then return "No data" end
	-- Without a cursor in the stub, show the first slice; in game the hover
	-- uses the cursor angle.
	local angle = 0
	if GetCursorPosition and donut.GetCenter then
		local cx, cy = donut:GetCenter()
		local scale = donut.GetEffectiveScale and donut:GetEffectiveScale() or 1
		local px, py = GetCursorPosition()
		if cx and px then
			px, py = px / scale, py / scale
			angle = deg(atan2(px - cx, py - cy))
			if angle < 0 then angle = angle + 360 end
		end
	end
	local s = sliceAt(slices, angle)
	if not s then return "No data" end
	return fmt("%s · %s · %.1f%%", s.name, tostring(s.count or s.value), s.pct or 0)
end

local function layout()
	if not frame then return end
	local w = frame:GetWidth() or WIDTH
	frame.header:SetWidth(max(120, w - 280))
	local tabW = floor((w - 24) / #TABS)
	for i, name in ipairs(TABS) do
		local b = frame.tabs[i]
		b:SetSize(tabW - 4, 20)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", 12 + (i - 1) * tabW, -46)
		local panel = panels[name]
		panel:ClearAllPoints()
		panel:SetPoint("TOPLEFT", 8, -72)
		panel:SetPoint("BOTTOMRIGHT", -8, 8)
	end
	frame.grip:ClearAllPoints()
	frame.grip:SetPoint("BOTTOMRIGHT", -2, 2)
end

local function paintLegend(panel, slices, x, y)
	for i = 1, 8 do
		local row = panel.legend[i]
		local s = slices[i]
		if s then
			local rgb = CAUSE_COLOR[s.name] or BAR_COLORS[(i - 1) % #BAR_COLORS + 1]
			row.swatch:SetVertexColor(rgb[1], rgb[2], rgb[3], 1)
			row.label:SetText(fmt("%s  %.1f%%", s.name, s.pct or 0))
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y - (i - 1) * 16)
			row:Show()
			row.tip = fmt("%s · %s · %.1f%%", s.name, tostring(s.count or s.value), s.pct or 0)
		else
			row:Hide()
		end
	end
end

local function paint()
	if not (frame and frame:IsShown()) then return end
	layout()
	local sum, title = currentSummary()
	if not sum then return end
	frame.header:SetText(fmt("%s · %d (%s)", title or "", sum.score, sum.grade))
	local gradeRGB = GRADE_COLOR[sum.grade] or GRADE_COLOR.F
	frame.badge:SetVertexColor(gradeRGB[1], gradeRGB[2], gradeRGB[3], 1)
	frame.badgeText:SetText(sum.grade)
	frame.lockText:SetText(locked() and "Unlock" or "Lock")

	for name, panel in pairs(panels) do panel:SetShown(name == tab) end
	for i, name in ipairs(TABS) do
		local on = name == tab
		frame.tabs[i].text:SetTextColor(on and 0.40 or 0.75, on and 0.75 or 0.75, on and 1 or 0.78, 1)
	end

	local samples, seconds, trace = sessionSamples()
	local pw = (frame:GetWidth() or WIDTH) - 16
	local ph = (frame:GetHeight() or HEIGHT) - 80

	if tab == "Overview" then
		local causes = Charts.CausePie(sum)
		local culprits = Charts.CulpritPie(sum, 6)
		for i, s in ipairs(culprits) do s.colorIndex = i end
		paintDonut(panels.Overview.cause, causes, min(70, floor(ph * 0.28)))
		paintDonut(panels.Overview.culprit, culprits, min(70, floor(ph * 0.28)))
		paintLegend(panels.Overview, causes, 16, -8)
		paintLegend(panels.Overview.rightLegendHost, culprits, 0, 0)
		local sevs = Dash.SeverityBars(sum)
		for i, s in ipairs(sevs) do
			local bar = panels.Overview.sevs[i]
			local bh = floor((ph * 0.28) * s.pct / 100 + 0.5)
			bar:ClearAllPoints()
			bar:SetPoint("BOTTOMLEFT", panels.Overview, "BOTTOMLEFT", 24 + (i - 1) * floor(pw / 4), 28)
			bar:SetSize(36, max(bh, s.count > 0 and 2 or 0))
			local rgb = SEV_COLOR[s.name]
			bar.tex:SetVertexColor(rgb[1], rgb[2], rgb[3], 1)
			bar.tip = fmt("%s · %d · %.1f%%", s.name, s.count, s.pct)
			bar:Show()
			panels.Overview.sevLabel[i]:ClearAllPoints()
			panels.Overview.sevLabel[i]:SetPoint("TOP", bar, "BOTTOM", 0, -2)
			panels.Overview.sevLabel[i]:SetText(s.name .. " " .. s.count)
		end
	elseif tab == "Timeline" then
		local stacked, peak = Charts.MinuteBins(samples, seconds)
		local n = #stacked
		local gap = 2
		local bw = max(4, floor((pw - 32 - gap * n) / max(n, 1)))
		local chartH = max(40, ph - 48)
		for i = 1, 60 do
			local col = panels.Timeline.cols[i]
			local bin = stacked[i]
			if bin then
				local x = 16 + (i - 1) * (bw + gap)
				local y = 28
				for s = 1, 4 do
					local seg = col[s]
					local part = bin.stack[s]
					local sh = floor(chartH * (part.frac or 0) + 0.5)
					seg:ClearAllPoints()
					seg:SetPoint("BOTTOMLEFT", panels.Timeline, "BOTTOMLEFT", x, y)
					seg:SetSize(bw, max(sh, part.count > 0 and 2 or 0))
					local rgb = SEV_COLOR[part.name]
					seg.tex:SetVertexColor(rgb[1], rgb[2], rgb[3], 1)
					seg.tip = fmt("Minute %d · %s · %d · stack %d", bin.label or i, part.name, part.count, bin.total)
					if part.count > 0 then seg:Show() else seg:Hide() end
					y = y + sh
				end
				col.label:ClearAllPoints()
				col.label:SetPoint("TOP", col[1], "BOTTOM", 0, -2)
				col.label:SetText(tostring(bin.label or i))
				col.label:Show()
			else
				for s = 1, 4 do col[s]:Hide() end
				col.label:Hide()
			end
		end
		panels.Timeline.note:SetText(fmt("%d minute%s · peak %d hitch%s in a minute", n, n == 1 and "" or "s", peak, peak == 1 and "" or "es"))
	elseif tab == "Culprits" then
		local bars, _, total = Charts.CulpritBars(sum, 8)
		local maxW = max(80, pw - 220)
		for i = 1, 8 do
			local bar, label, value, c = panels.Culprits.bars[i], panels.Culprits.labels[i], panels.Culprits.values[i], bars[i]
			if c then
				local rgb = BAR_COLORS[(i - 1) % #BAR_COLORS + 1]
				bar.tex:SetVertexColor(rgb[1], rgb[2], rgb[3], 1)
				bar:SetWidth(max(2, floor(maxW * c.pct / 100 + 0.5)))
				bar:Show()
				label:SetText(c.name)
				value:SetText(fmt("%.1f", c.blame))
				bar.tip = fmt("%s · blame %.1f · %.1f%% · %d hitches · %s ms · worst %s ms",
					c.name, c.blame, c.share, c.hitches, Core.ms(c.hitchMs), Core.ms(c.worst))
			else
				bar:Hide()
				label:SetText("")
				value:SetText("")
			end
		end
		panels.Culprits.note:SetText(total > 0 and fmt("Blame total %.1f · longest bar is the top culprit", total) or "No addon culprits")
	elseif tab == "Session" then
		local series = Charts.Series(trace, samples)
		local chartW = max(40, pw - 40)
		local chartH = max(40, floor((ph - 50) / 2))
		local function plot(points, peak, lines, y0, rgb)
			hideList(lines)
			if #points == 0 then return end
			local tMax = max(seconds, points[#points].t, 1)
			for i = 1, min(#points, #lines) do
				local p = points[i]
				local x = 16 + floor(chartW * (p.t / tMax) + 0.5)
				local mag = p.v < 0 and -p.v or p.v
				local h = floor(chartH * Charts.Norm(mag, peak) + 0.5)
				local line = lines[i]
				line:ClearAllPoints()
				line:SetPoint("BOTTOMLEFT", panels.Session, "BOTTOMLEFT", x, y0)
				line:SetSize(2, max(h, 1))
				line.tex:SetVertexColor(rgb[1], rgb[2], rgb[3], 0.9)
				line.tip = fmt("%.0fs · %s", p.t, Core.ms and Core.ms(p.v) or tostring(p.v))
				line:Show()
			end
		end
		plot(series.frame, series.framePeak, panels.Session.frame, 28 + chartH + 16, { 0.40, 0.75, 1 })
		plot(series.mem, max(series.memPeak, 1), panels.Session.mem, 28, { 0.75, 0.45, 0.90 })
		if #series.frame == 0 then
			panels.Session.note:SetText("No frame-time series yet.")
		elseif #series.mem == 0 then
			panels.Session.note:SetText("Frame time is plotted. Memory appears after a sample or a hitch with a heap change.")
		else
			panels.Session.note:SetText("Top: frame time (ms). Bottom: Lua memory (KB). Hover a mark for the value.")
		end
	elseif tab == "Compare" then
		local rows, _, ratePeak = Charts.Compare(Core.Sessions())
		hideList(panels.Compare.score)
		hideList(panels.Compare.rate)
		local n = #rows
		local bw = n > 0 and max(8, floor((pw - 40) / n) - 6) or 14
		for i, p in ipairs(rows) do
			local sb, rb = panels.Compare.score[i], panels.Compare.rate[i]
			if not sb then break end
			local x = 16 + (i - 1) * (bw + 6)
			sb:ClearAllPoints()
			sb:SetPoint("BOTTOMLEFT", panels.Compare, "BOTTOMLEFT", x, 36 + floor(ph * 0.38))
			sb:SetSize(bw, max(2, floor((ph * 0.32) * p.score / 100 + 0.5)))
			local rgb = GRADE_COLOR[p.grade] or GRADE_COLOR.F
			sb.tex:SetVertexColor(rgb[1], rgb[2], rgb[3], 1)
			sb.tip = fmt("Session %d · score %d (%s) · %.1f hitches a minute", p.n, p.score, p.grade, p.rate)
			sb:Show()
			rb:ClearAllPoints()
			rb:SetPoint("BOTTOMLEFT", panels.Compare, "BOTTOMLEFT", x, 28)
			rb:SetSize(bw, max(2, floor((ph * 0.28) * p.ratePct / 100 + 0.5)))
			rb.tex:SetVertexColor(0.95, 0.55, 0.18, 1)
			rb.tip = fmt("Session %d · %.2f hitches a minute · %d hitches", p.n, p.rate, p.count)
			rb:Show()
		end
		panels.Compare.note:SetText(n == 0 and "No scored sessions yet." or fmt("%d scored sessions, oldest first · rate peak %.1f a minute", n, ratePeak))
	end
end

local function setTab(name)
	tab = name
	paint()
end

local function makeBar(parent)
	local bar = CreateFrame("Button", nil, parent)
	bar:EnableMouse(true)
	local t = tex(bar)
	t:SetAllPoints()
	bar.tex = t
	bar:SetScript("OnEnter", function(self) showTip(self, self.tip) end)
	bar:SetScript("OnLeave", hideTip)
	return bar
end

local function makeDonut(parent, title)
	local donut = CreateFrame("Frame", nil, parent)
	donut:SetSize(140, 140)
	donut:EnableMouse(true)
	donut.spokes = {}
	for i = 1, SPOKES do
		local spoke = donut:CreateTexture(nil, "ARTWORK")
		spoke:SetTexture(WHITE)
		donut.spokes[i] = spoke
	end
	local hole = donut:CreateTexture(nil, "OVERLAY")
	hole:SetTexture(WHITE)
	hole:SetVertexColor(0.06, 0.06, 0.07, 1)
	hole:SetSize(62, 62)
	hole:SetPoint("CENTER")
	if hole.SetMask and donut.CreateMaskTexture then
		local mask = donut:CreateMaskTexture()
		mask:SetTexture(MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(hole)
		hole:AddMaskTexture(mask)
	end
	donut.hole = hole
	donut.note = donut:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	donut.note:SetPoint("CENTER")
	donut.caption = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	donut.caption:SetText(title)
	donut:SetScript("OnEnter", function(self) showTip(self, donutTip(self)) end)
	donut:SetScript("OnLeave", hideTip)
	return donut
end

local function makeLegend(parent)
	local rows = {}
	for i = 1, 8 do
		local row = CreateFrame("Button", nil, parent)
		row:SetSize(150, 14)
		row.swatch = tex(row)
		row.swatch:SetSize(10, 10)
		row.swatch:SetPoint("LEFT", 0, 0)
		row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.label:SetPoint("LEFT", row.swatch, "RIGHT", 4, 0)
		row:SetScript("OnEnter", function(self) showTip(self, self.tip) end)
		row:SetScript("OnLeave", hideTip)
		row:Hide()
		rows[i] = row
	end
	return rows
end

local function build()
	if frame then return frame end
	local f = CreateFrame("Frame", "HitchDetectorDashboard", UIParent)
	f:SetSize(WIDTH, HEIGHT)
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:SetResizable(true)
	if f.SetMinResize then f:SetMinResize(MIN_W, MIN_H) end
	if f.SetMaxResize then f:SetMaxResize(980, 720) end
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
		if locked() then return end
		self:StartMoving()
	end)
	f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); saveGeom(); place() end)
	f:SetScript("OnHide", hideTip)
	f:SetScript("OnSizeChanged", function() if frame and frame:IsShown() then paint() end end)
	local bg = tex(f, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetVertexColor(0.06, 0.06, 0.07, 0.94)
	f.edges = { edge(f), edge(f), edge(f), edge(f) }
	paintEdges(f, f.edges)

	f.badge = tex(f, "ARTWORK")
	f.badge:SetSize(28, 28)
	f.badge:SetPoint("TOPLEFT", 12, -10)
	f.badgeText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.badgeText:SetPoint("CENTER", f.badge, "CENTER", 0, 0)
	f.header = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	f.header:SetPoint("LEFT", f.badge, "RIGHT", 8, 0)
	f.header:SetWidth(360)
	f.header:SetJustifyH("LEFT")

	local close = CreateFrame("Button", "HitchDetectorDashClose", f)
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", -8, -8)
	close:SetScript("OnClick", function() f:Hide() end)
	local closeText = close:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	closeText:SetPoint("CENTER")
	closeText:SetText("X")

	local lock = CreateFrame("Button", "HitchDetectorDashLock", f)
	lock:SetSize(52, 20)
	lock:SetPoint("RIGHT", close, "LEFT", -6, 0)
	lock:SetScript("OnClick", function()
		local st = Core.Settings()
		Core.Set("dashLock", not (st and st.dashLock))
		paint()
	end)
	f.lockText = lock:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.lockText:SetPoint("CENTER")
	f.lockText:SetText("Lock")

	local prev = CreateFrame("Button", "HitchDetectorDashPrev", f)
	prev:SetSize(50, 20)
	prev:SetPoint("RIGHT", lock, "LEFT", -8, 0)
	prev:SetScript("OnClick", function()
		pick = min(#Core.Sessions(), (pick or 0) + 1)
		paint()
	end)
	local prevText = prev:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	prevText:SetPoint("CENTER")
	prevText:SetText("Older")
	local nxt = CreateFrame("Button", "HitchDetectorDashNext", f)
	nxt:SetSize(50, 20)
	nxt:SetPoint("RIGHT", prev, "LEFT", -4, 0)
	nxt:SetScript("OnClick", function()
		pick = max(0, (pick or 0) - 1)
		paint()
	end)
	local nxtText = nxt:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	nxtText:SetPoint("CENTER")
	nxtText:SetText("Newer")

	f.tabs = {}
	for i, name in ipairs(TABS) do
		local b = CreateFrame("Button", "HitchDetectorDashTab" .. i, f)
		b:SetSize(90, 20)
		b:SetPoint("TOPLEFT", 12 + (i - 1) * 96, -46)
		b:SetScript("OnClick", function() setTab(name) end)
		local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("CENTER")
		fs:SetText(name)
		b.text = fs
		f.tabs[i] = b
		local panel = CreateFrame("Frame", nil, f)
		panel:SetPoint("TOPLEFT", 8, -72)
		panel:SetPoint("BOTTOMRIGHT", -8, 8)
		panels[name] = panel
		panel:Hide()
	end

	panels.Overview.cause = makeDonut(panels.Overview, "Causes")
	panels.Overview.cause:SetPoint("TOPLEFT", 150, -8)
	panels.Overview.cause.caption:SetPoint("BOTTOM", panels.Overview.cause, "TOP", 0, 2)
	panels.Overview.culprit = makeDonut(panels.Overview, "Culprits")
	panels.Overview.culprit:SetPoint("TOPRIGHT", -150, -8)
	panels.Overview.culprit.caption:SetPoint("BOTTOM", panels.Overview.culprit, "TOP", 0, 2)
	panels.Overview.legend = makeLegend(panels.Overview)
	panels.Overview.rightLegendHost = CreateFrame("Frame", nil, panels.Overview)
	panels.Overview.rightLegendHost:SetPoint("TOPRIGHT", -8, -8)
	panels.Overview.rightLegendHost:SetSize(150, 140)
	panels.Overview.rightLegendHost.legend = makeLegend(panels.Overview.rightLegendHost)
	-- paintLegend reads panel.legend
	panels.Overview.rightLegendHost.legend = panels.Overview.rightLegendHost.legend
	panels.Overview.sevs, panels.Overview.sevLabel = {}, {}
	for i = 1, 4 do
		panels.Overview.sevs[i] = makeBar(panels.Overview)
		local lab = panels.Overview:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		panels.Overview.sevLabel[i] = lab
	end

	panels.Timeline.cols = {}
	for i = 1, 60 do
		local col = { label = panels.Timeline:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") }
		for s = 1, 4 do col[s] = makeBar(panels.Timeline) end
		panels.Timeline.cols[i] = col
	end
	panels.Timeline.note = panels.Timeline:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panels.Timeline.note:SetPoint("BOTTOMLEFT", 12, 8)
	local sevLegend = panels.Timeline:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	sevLegend:SetPoint("TOPLEFT", 12, -4)
	sevLegend:SetText("Stacked by severity: Minor, Moderate, Severe, Critical")

	panels.Culprits.bars, panels.Culprits.labels, panels.Culprits.values = {}, {}, {}
	for i = 1, 8 do
		local lab = panels.Culprits:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		lab:SetPoint("TOPLEFT", 12, -8 - (i - 1) * 28)
		lab:SetWidth(120)
		panels.Culprits.labels[i] = lab
		local bar = makeBar(panels.Culprits)
		bar:SetPoint("LEFT", lab, "RIGHT", 6, 0)
		bar:SetHeight(14)
		panels.Culprits.bars[i] = bar
		local val = panels.Culprits:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		val:SetPoint("LEFT", bar, "RIGHT", 6, 0)
		panels.Culprits.values[i] = val
	end
	panels.Culprits.note = panels.Culprits:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panels.Culprits.note:SetPoint("BOTTOMLEFT", 12, 8)

	panels.Session.frame, panels.Session.mem = {}, {}
	for i = 1, 180 do
		panels.Session.frame[i] = makeBar(panels.Session)
		panels.Session.mem[i] = makeBar(panels.Session)
		panels.Session.frame[i]:Hide()
		panels.Session.mem[i]:Hide()
	end
	panels.Session.note = panels.Session:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panels.Session.note:SetPoint("BOTTOMLEFT", 12, 8)

	panels.Compare.score, panels.Compare.rate = {}, {}
	for i = 1, 20 do
		panels.Compare.score[i] = makeBar(panels.Compare)
		panels.Compare.rate[i] = makeBar(panels.Compare)
		panels.Compare.score[i]:Hide()
		panels.Compare.rate[i]:Hide()
	end
	panels.Compare.note = panels.Compare:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panels.Compare.note:SetPoint("BOTTOMLEFT", 12, 8)
	local cmpLegend = panels.Compare:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	cmpLegend:SetPoint("TOPLEFT", 12, -4)
	cmpLegend:SetText("Upper bars: score. Lower bars: hitch rate.")

	local grip = CreateFrame("Button", "HitchDetectorDashGrip", f)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -2, 2)
	grip:EnableMouse(true)
	local gtex = tex(grip)
	gtex:SetAllPoints()
	gtex:SetVertexColor(0.40, 0.75, 1, 0.8)
	grip:SetScript("OnMouseDown", function()
		if locked() then return end
		f:StartSizing("BOTTOMRIGHT")
	end)
	grip:SetScript("OnMouseUp", function()
		f:StopMovingOrSizing()
		saveGeom()
		paint()
	end)
	f.grip = grip

	tip = CreateFrame("Frame", "HitchDetectorDashTip", UIParent)
	tip:SetSize(320, 36)
	tip:SetFrameStrata("TOOLTIP")
	local tbg = tex(tip, "BACKGROUND")
	tbg:SetAllPoints()
	tbg:SetVertexColor(0.05, 0.05, 0.05, 0.94)
	tip.edges = { edge(tip), edge(tip), edge(tip), edge(tip) }
	paintEdges(tip, tip.edges)
	tip.label = tip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	tip.label:SetPoint("LEFT", 8, 0)
	tip.label:SetWidth(304)
	tip.label:SetJustifyH("LEFT")
	tip:Hide()

	frame = f
	tab, pick = "Overview", 0
	place()
	f:Hide()
	return f
end

function Dash.Toggle()
	build()
	if frame:IsShown() then frame:Hide() else frame:Show(); paint() end
end

function Dash.Show()
	build()
	if not frame:IsShown() then frame:Show(); paint() end
end

function Dash.IsShown() return frame ~= nil and frame:IsShown() end
function Dash.Frame() return frame end
function Dash.Tab() return tab end

function Dash.Refresh() paint() end

-- Overview legend for culprits is painted onto the right host.
local rawPaint = paint
paint = function()
	rawPaint()
	if frame and frame:IsShown() and tab == "Overview" and panels.Overview then
		local sum = currentSummary()
		if sum then
			local culprits = Charts.CulpritPie(sum, 6)
			for i, s in ipairs(culprits) do s.colorIndex = i end
			paintLegend(panels.Overview.rightLegendHost, culprits, 0, 0)
		end
	end
end
