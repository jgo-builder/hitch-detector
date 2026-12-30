-- LibDataBroker launcher: minimap button, broker text (hitch count and
-- grade), and a launcher NaowhForever's top bar can add. The bar lists any
-- LibDataBroker object that has an icon (DataObjectIterator); the player
-- adds it with a side's +.
--
-- Libraries, embedded under their own licenses:
--   LibStub, public domain
--   CallbackHandler-1.0, BSD-style (Ace3)
--   LibDataBroker-1.1, public domain
--   LibDBIcon-1.0, BSD-style
--
-- The minimap button is a normal LibDBIcon button named
-- LibDBIcon10_HitchDetector, so OpenMap_MiniMap's addon-button tray can
-- collect it. /hd minimap sets the saved hide flag the tray already reads.

local _, ns = ...
local Core, Stats = ns.Core, ns.Stats
local Launcher = {}
ns.Launcher = Launcher

local fmt = string.format
local NAME = "HitchDetector"
local ICON = "Interface\\Icons\\INV_Misc_PocketWatch_01"

local ldb, icon, obj

function Launcher.Text(count, grade)
	count = count or 0
	grade = grade or "-"
	return fmt("%d · %s", count, grade)
end

-- Cheap grade for the broker line. The dashboard still uses the full score.
-- Summarize walks every hitch against every other hitch, so it stays off
-- the once-a-second refresh.
local function quickGrade(s)
	if not s or (s.hitchCount or 0) == 0 then return "A" end
	local n = s.hitchCount
	local seconds = s.seconds or 0
	local rate = seconds > 0 and (n * 60 / seconds) or n
	local worst = s.worst or 0
	local tier = worst >= 500 and 8 or worst >= 250 and 4 or worst >= 100 and 2 or 1
	local score = 100 - math.min(40, rate * 4) - math.min(35, tier * 4)
	local lost = seconds > 0 and ((s.hitchMs or 0) / 1000) / seconds or 0
	score = score - math.min(25, lost * 200)
	if score < 0 then score = 0 end
	return Stats and Stats.Grade(score) or "A"
end

local function live()
	local s = Core.Session()
	local count = s and s.hitchCount or 0
	return count, quickGrade(s)
end

function Launcher.Refresh()
	if not obj then return end
	local count, grade = live()
	local text = Launcher.Text(count, grade)
	if obj.text ~= text then obj.text = text end
end

local function openDash()
	if ns.Dashboard then ns.Dashboard.Show() end
end

local function menu(anchor)
	if ns.Button and ns.Button.ToggleMenu then
		ns.Button.ToggleMenu(anchor)
	end
end

function Launcher.Object() return obj end
function Launcher.Name() return NAME end

function Launcher.MinimapShown()
	local db = HitchDetectorDB and HitchDetectorDB.minimap
	return not (db and db.hide)
end

function Launcher.SetMinimap(shown)
	if not HitchDetectorDB then return end
	HitchDetectorDB.minimap = HitchDetectorDB.minimap or { minimapPos = 200 }
	HitchDetectorDB.minimap.hide = not shown
	if not icon then return end
	if shown then icon:Show(NAME) else icon:Hide(NAME) end
end

function Launcher.ToggleMinimap()
	local shown = not Launcher.MinimapShown()
	Launcher.SetMinimap(shown)
	return shown
end

function Launcher.Init()
	if obj then
		Launcher.Refresh()
		return obj
	end
	if not (LibStub and HitchDetectorDB) then return nil end
	ldb = LibStub:GetLibrary("LibDataBroker-1.1", true)
	icon = LibStub:GetLibrary("LibDBIcon-1.0", true)
	if not ldb then return nil end
	HitchDetectorDB.minimap = HitchDetectorDB.minimap or { minimapPos = 200, hide = false }
	obj = ldb:GetDataObjectByName(NAME)
	if not obj then
		obj = ldb:NewDataObject(NAME, {
			type = "launcher",
			label = "Hitch Detector",
			icon = ICON,
			text = Launcher.Text(0, "-"),
			OnClick = function(_, button)
				if button == "RightButton" then
					menu()
				else
					openDash()
				end
			end,
			OnTooltipShow = function(tooltip)
				if not tooltip then return end
				local count, grade = live()
				tooltip:AddLine("Hitch Detector")
				tooltip:AddLine(Launcher.Text(count, grade) .. " this session")
				tooltip:AddLine("Left-click: dashboard")
				tooltip:AddLine("Right-click: sessions, report, lock, settings")
				tooltip:AddLine("Drag to move the minimap button.")
			end,
		})
	end
	if icon and not icon:GetMinimapButton(NAME) then
		icon:Register(NAME, obj, HitchDetectorDB.minimap)
	end
	if icon then
		if HitchDetectorDB.minimap.hide then icon:Hide(NAME) else icon:Show(NAME) end
	end
	Launcher.Refresh()
	return obj
end
