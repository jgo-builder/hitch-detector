std = "lua51"
max_line_length = false
codes = true

globals = {
	"HitchDetectorDB",
	"HitchDetector_OnAddonCompartmentClick",
	"SLASH_HITCHDETECTOR1",
	"SLASH_HITCHDETECTOR2",
	"SlashCmdList",
}

ignore = { "212", "431", "432" }

read_globals = {
	"LibStub",
	"GetNumAddOns", "GetAddOnInfo", "IsAddOnLoaded", "IsAddOnSecure",
	"ChatFontNormal",
	"CreateFrame", "UIParent", "Minimap", "GameTooltip",
	"GetTime", "GetBuildInfo", "GetLocale", "GetRealZoneText", "GetSubZoneText",
	"GetCursorPosition", "GetMinimapShape", "IsShiftKeyDown", "InCombatLockdown",
	"UnitName", "IsInInstance", "time", "date", "print",
	"C_AddOns", "C_AddOnProfiler", "Enum",
	"UpdateAddOnMemoryUsage", "GetAddOnMemoryUsage",
	"debugprofilestop", "collectgarbage", "issecretvalue",
	"wipe", "hooksecurefunc",
}

exclude_files = {
	"HitchDetector/Libs/",
}

files["tests/"] = {
	std = "lua51+busted",
	globals = { "Stub" },
}
