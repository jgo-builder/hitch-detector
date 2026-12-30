-- The hitch counter: a small button on the screen with this session's hitch
-- count. Shift-drag moves it. Left-click opens the dashboard. Right-click
-- opens a menu: sessions, report, lock, settings.
--
-- The look follows Polestar's on-screen action button (night ground, hairline
-- border that takes the accent on hover, inset icon, count at the corner):
-- Polestar, Copyright (c) 2026 The Polestar authors, GPL-3.0,
-- https://github.com/Polestar-Guides/polestar. Drawn here with the client's
-- own textures; no Polestar file is loaded and Polestar need not be installed.
--
-- A plain Button, never a secure template, and no game frame is touched.

local _, ns = ...
local Core = ns.Core
local Button = {}
ns.Button = Button

local fmt = string.format
local floor, max, min = math.floor, math.max, math.min

local SIZE = 36
local PAD = 2
local MENU_ROWS = 12
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"

local button, tip, menu, menuRows, menuTitle
local build
local db

local function settings() return Core.Settings() end

-- Hitch rate of the live session, hitches a minute.
local function rate()
	local s = Core.Session()
	if not s or (s.seconds or 0) < 1 then return 0 end
	return (s.hitchCount or 0) * 60 / s.seconds
end

-- Green, yellow or red from the session's hitch rate.
local function severity()
	local r = rate()
	if r < 1 then return 0.25, 0.82, 0.35 end
	if r < 4 then return 0.95, 0.78, 0.18 end
	return 0.90, 0.22, 0.18
end

local function edge(parent)
	local t = parent:CreateTexture(nil, "BORDER")
	t:SetTexture(WHITE)
	return t
end

local function paintBorder(hover)
	if not button then return end
	local r, g, b = 0.45, 0.45, 0.45
	if hover then r, g, b = 0.40, 0.75, 1 end
	for i = 1, 4 do button.edges[i]:SetVertexColor(r, g, b, hover and 1 or 0.7) end
end

local function place()
	if not button then return end
	button:ClearAllPoints()
	local pos = db and db.buttonPos
	if type(pos) == "table" and type(pos[1]) == "number" and type(pos[2]) == "number" then
		button:SetPoint("CENTER", UIParent, "BOTTOMLEFT", pos[1], pos[2])
	else
		button:SetPoint("CENTER", UIParent, "TOPRIGHT", -80, -120)
	end
end

local function savePos()
	if not (button and db) then return end
	local x, y = button:GetCenter()
	if x and y then db.buttonPos = { floor(x + 0.5), floor(y + 0.5) } end
end

local function hideTip()
	if tip then tip:Hide() end
end

local function showTip()
	if not (button and tip) then return end
	local s = Core.Session()
	local n = s and s.hitchCount or 0
	tip.lines[1]:SetText("Hitch Detector")
	tip.lines[2]:SetText(fmt("%d hitch%s this session · %.1f a minute", n, n == 1 and "" or "es", rate()))
	tip.lines[3]:SetText("Left-click: dashboard · Right-click: menu")
	tip.lines[4]:SetText("Shift-drag: move it")
	tip:ClearAllPoints()
	tip:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
	tip:Show()
end

local function hideMenu()
	if menu then menu:Hide() end
end

local ACTIONS = {
	{ id = "sessions", label = "Sessions" },
	{ id = "report", label = "Report" },
	{ id = "lock", label = "Lock" },
	{ id = "settings", label = "Settings" },
}

local function fillMenu()
	local st = settings()
	local list = Core.Sessions()
	menuTitle:SetText("Hitch Detector")
	for i = 1, #ACTIONS do
		local row = menuRows[i]
		row.n = nil
		row.action = ACTIONS[i].id
		local label = ACTIONS[i].label
		if row.action == "lock" then label = (st and st.buttonLock) and "Unlock" or "Lock" end
		if row.action == "sessions" then
			label = #list == 0 and "Sessions (none saved)" or ("Sessions (" .. #list .. ")")
		end
		row.label:SetText(label)
		row:Show()
	end
	for i = 1, MENU_ROWS do
		local row, rec = menuRows[#ACTIONS + i], list[i]
		if row then
			row.action = nil
			row.n = rec and i or nil
			if rec then
				row.label:SetText(Core.SessionLine(i, rec))
				row:Show()
			else
				row.label:SetText("")
				row:Hide()
			end
		end
	end
	local h = 28 + #ACTIONS * 20 + max(0, min(MENU_ROWS, #list)) * 20
	menu:SetHeight(h)
end

function Button.ToggleMenu(anchor)
	if not menu then
		if button then build() end
	end
	if not menu then return end
	if menu:IsShown() then hideMenu(); return end
	fillMenu()
	menu:ClearAllPoints()
	local at = anchor or button
	if at then menu:SetPoint("TOPLEFT", at, "BOTTOMLEFT", 0, -4) else menu:SetPoint("CENTER") end
	menu:Show()
end

function Button.MenuAction(id)
	if id == "report" then
		hideMenu()
		if ns.UI then ns.UI.ShowText("Report", Core.Report()) end
	elseif id == "lock" then
		local st = settings()
		Core.Set("buttonLock", not (st and st.buttonLock))
		fillMenu()
	elseif id == "settings" then
		hideMenu()
		if ns.UI then ns.UI.Toggle() end
	elseif id == "sessions" then
		fillMenu()
	end
end

build = function()
	if button then return button end
	local b = CreateFrame("Button", "HitchDetectorCounter", UIParent)
	b:SetSize(SIZE, SIZE)
	b:SetFrameStrata("MEDIUM")
	b:SetMovable(true)
	b:SetClampedToScreen(true)
	b:EnableMouse(true)
	b:RegisterForClicks("AnyUp")
	b:RegisterForDrag("LeftButton")

	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture(WHITE)
	bg:SetAllPoints(b)
	bg:SetVertexColor(0.06, 0.06, 0.07, 0.92)
	b.Bg = bg

	b.edges = {
		edge(b), edge(b), edge(b), edge(b),
	}
	b.edges[1]:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
	b.edges[1]:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
	b.edges[1]:SetHeight(1)
	b.edges[2]:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
	b.edges[2]:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
	b.edges[2]:SetHeight(1)
	b.edges[3]:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
	b.edges[3]:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
	b.edges[3]:SetWidth(1)
	b.edges[4]:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
	b.edges[4]:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
	b.edges[4]:SetWidth(1)

	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	icon:SetPoint("TOPLEFT", b, "TOPLEFT", PAD, -PAD)
	icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -PAD, PAD)
	b.Icon = icon

	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture(WHITE)
	hl:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
	hl:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
	hl:SetVertexColor(1, 1, 1, 0.12)
	b.Hl = hl

	local count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 3)
	b.Count = count

	b:SetScript("OnEnter", function(self)
		self.hover = true
		paintBorder(true)
		showTip()
	end)
	b:SetScript("OnLeave", function(self)
		self.hover = nil
		paintBorder(false)
		hideTip()
	end)
	b:SetScript("OnMouseDown", function(self)
		self.Icon:SetVertexColor(0.7, 0.7, 0.7, 1)
	end)
	b:SetScript("OnMouseUp", function(self)
		self.Icon:SetVertexColor(1, 1, 1, 1)
	end)
	b:SetScript("OnClick", function(_, mouse)
		hideTip()
		if mouse == "RightButton" then
			Button.ToggleMenu()
		elseif ns.Dashboard then
			ns.Dashboard.Show()
		end
	end)
	b:SetScript("OnDragStart", function(self)
		hideTip()
		hideMenu()
		if not (IsShiftKeyDown and IsShiftKeyDown()) then return end
		self:StartMoving()
		self.moving = true
	end)
	b:SetScript("OnDragStop", function(self)
		if not self.moving then return end
		self:StopMovingOrSizing()
		self.moving = nil
		savePos()
		place()
	end)
	b:SetScript("OnHide", function(self)
		if self.moving then
			self:StopMovingOrSizing()
			self.moving = nil
			savePos()
		end
		hideTip()
		hideMenu()
	end)

	tip = CreateFrame("Frame", "HitchDetectorCounterTip", UIParent)
	tip:SetSize(240, 72)
	tip:SetFrameStrata("TOOLTIP")
	local tbg = tip:CreateTexture(nil, "BACKGROUND")
	tbg:SetTexture(WHITE)
	tbg:SetAllPoints(tip)
	tbg:SetVertexColor(0.05, 0.05, 0.05, 0.94)
	local tedge = tip:CreateTexture(nil, "BORDER")
	tedge:SetTexture(WHITE)
	tedge:SetPoint("TOPLEFT", 0, 0)
	tedge:SetPoint("TOPRIGHT", 0, 0)
	tedge:SetHeight(1)
	tedge:SetVertexColor(0.40, 0.75, 1, 0.7)
	tip.lines = {}
	for i = 1, 4 do
		local fs = tip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetPoint("TOPLEFT", 8, -6 - (i - 1) * 16)
		fs:SetWidth(224)
		fs:SetJustifyH("LEFT")
		tip.lines[i] = fs
	end
	tip:Hide()

	menu = CreateFrame("Frame", "HitchDetectorCounterMenu", UIParent)
	menu:SetSize(420, 28 + (4 + MENU_ROWS) * 20)
	menu:SetFrameStrata("DIALOG")
	menu:EnableMouse(true)
	local mbg = menu:CreateTexture(nil, "BACKGROUND")
	mbg:SetTexture(WHITE)
	mbg:SetAllPoints(menu)
	mbg:SetVertexColor(0.05, 0.05, 0.05, 0.96)
	local medge = menu:CreateTexture(nil, "BORDER")
	medge:SetTexture(WHITE)
	medge:SetPoint("TOPLEFT", 0, 0)
	medge:SetPoint("TOPRIGHT", 0, 0)
	medge:SetHeight(1)
	medge:SetVertexColor(0.40, 0.75, 1, 0.7)
	menuTitle = menu:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	menuTitle:SetPoint("TOPLEFT", 8, -6)
	menuRows = {}
	for i = 1, 4 + MENU_ROWS do
		local row = CreateFrame("Button", "HitchDetectorCounterRow" .. i, menu)
		row:SetPoint("TOPLEFT", 6, -24 - (i - 1) * 20)
		row:SetSize(408, 18)
		row:SetScript("OnClick", function(self)
			if self.action then Button.MenuAction(self.action); return end
			if not self.n then return end
			hideMenu()
			local text = Core.SessionReport(self.n)
			if text and ns.UI then ns.UI.ShowText("Session " .. self.n, text) end
		end)
		row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.label:SetPoint("LEFT", 4, 0)
		row.label:SetWidth(400)
		row.label:SetJustifyH("LEFT")
		menuRows[i] = row
	end
	menu:Hide()

	button = b
	paintBorder(false)
	place()
	b:Hide()
	return b
end

function Button.Refresh()
	if not button or not button:IsShown() then return end
	local s = Core.Session()
	local n = s and s.hitchCount or 0
	button.Count:SetText(tostring(n))
	local r, g, b = severity()
	button.Count:SetTextColor(r, g, b, 1)
	button.Bg:SetVertexColor(0.06 + r * 0.08, 0.06 + g * 0.05, 0.07, 0.92)
end

function Button.Apply()
	db = HitchDetectorDB
	local st = settings()
	if not st then return end
	if st.button then
		build()
		place()
		button:Show()
		Button.Refresh()
	elseif button then
		button:Hide()
	end
end

function Button.Frame() return button end
function Button.Menu() return menu end
function Button.CountText() return button and button.Count and button.Count:GetText() or nil end
function Button.MenuLine(i)
	local row = menuRows and menuRows[i]
	return row and row:IsShown() and row.label:GetText() or nil
end

-- Called once the player is in the world and settings are loaded.
function Button.Init()
	db = HitchDetectorDB
	Button.Apply()
end
