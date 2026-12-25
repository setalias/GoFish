std = "lua51"
max_line_length = 120
exclude_files = { "tools/**", ".luacheckrc", "Libs/LibStub/**", "Libs/ForeverKit/**" }

-- Globals the addon defines.
globals = {
	"GoFishDB",
	"GoFishCharDB",
	"GoFish_Swap",
	"SLASH_GOFISH1",
	"SLASH_GOFISH2",
	"SlashCmdList",
	"BINDING_HEADER_GOFISH",
	"BINDING_NAME_GOFISH_SWAP",
}

-- Game API the addon reads.
read_globals = {
	"LibStub",
	"C_CVar",
	"C_Container",
	"C_Item",
	"C_Spell",
	"C_Timer",
	"C_TooltipInfo",
	"GetLootSlotLink",
	"GetNumLootItems",
	"GetTime",
	"ClearCursor",
	"ClearOverrideBindings",
	"CreateFrame",
	"DEFAULT_CHAT_FRAME",
	"GameTooltip",
	"GetBindingAction",
	"GetBindingText",
	"GetCursorInfo",
	"GetInventoryItemID",
	"GetUnitSpeed",
	"GetWeaponEnchantInfo",
	"InCombatLockdown",
	"IsAltKeyDown",
	"IsControlKeyDown",
	"IsFalling",
	"IsKeyDown",
	"IsMounted",
	"IsShiftKeyDown",
	"IsSwimming",
	"ItemLocation",
	"SetOverrideBinding",
	"SetOverrideBindingClick",
	"UIErrorsFrame",
	"UIParent",
	"UnitChannelInfo",
	"UnitClass",
	"UnitIsDeadOrGhost",
	"UnitOnTaxi",
}

files["tests/**"] = { std = "+busted", globals = { "_G" }, read_globals = {} }
files["tests/**"].ignore = { "211", "212", "213" }
files["Locales/**"] = { max_line_length = false }
