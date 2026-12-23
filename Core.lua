-- GoFish: shared namespace, saved settings, events and commands.
-- Nothing reads the game at file scope: setup waits for PLAYER_LOGIN.
--
-- The files:
--   Gear.lua      the fishing pole and the weapons it replaces (swap, re-equip when attacked)
--   Lures.lua     which lure to put on the pole
--   Fishing.lua   the one key: what it does right now (cast, lure, reel, or nothing)
--   Herbs.lua     the ring on the minimap that shows how far Find Herbs reaches
--   Settings.lua  the settings window, the minimap button

local ADDON, ns = ...
local Kit = LibStub("ForeverKit-1")

ns.ADDON = ADDON
ns.TITLE = "GoFish"
-- Translations: L[english] gives the client's language (Locales/*.lua fill it), or the English.
ns.L, ns.AddLocale = Kit.NewLocale()
local L = ns.L
ns.DB_VERSION = 1

ns.IsSecret = Kit.IsSecret
ns.Known = Kit.Known
ns.Number = Kit.Number
ns.String = Kit.String
ns.InCombat = Kit.InCombat

-- Where the addon's textures live.
ns.MEDIA = "Interface\\AddOns\\GoFish\\media\\"
-- The addon's painted icon where the kit has one, else the game's fishing icon.
ns.ICON = (Kit.BadgeIcon and Kit.BadgeIcon("GoFish")) or 136245

-- -------------------------------------------------------------------- chat

local PREFIX = "|cffffd100GoFish:|r "

-- A chat line with the GoFish prefix. Only typed commands answer in chat.
function ns.Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

-- An error, kept for /gf (no chat line on its own).
function ns.Fault(text)
	ns.lastError = tostring(text)
end

-- -------------------------------------------------------------------- saved settings

-- Every account-wide setting and its default.
local DEFAULTS = {
	enabled = true, -- the power button
	key = "SPACE", -- the one key
	lure = "best", -- "best", "none", or a lure's item ID as a string (Lures.lua)
	autoLoot = true, -- loot without Shift while fishing, as it was after
	loudSplash = false, -- effects up, music and ambience down while fishing
	rearm = true, -- put the weapons on when attacked with the pole in hand
	poleBack = true, -- and the pole back on once the fight is over
	mountWeapons = true, -- put the weapons on when mounting with the pole in hand
	openCatch = true, -- the key opens clams and crates fished up, before the next cast
	fishingGear = true, -- soulbound fishing hats, gloves and boots go on with the pole
	herbRing = false, -- the ring on the minimap as far out as Find Herbs shows herbs
	herbRange = 100, -- its radius in yards
	minimapHide = false,
}
ns.DEFAULTS = DEFAULTS

-- Per character: the weapons to put on (picked in settings, else what was held before the pole).
local CHAR_DEFAULTS = {
	mainHand = 0, -- item ID picked in settings (0: none picked)
	offHand = 0,
	lastMain = 0, -- what was in the hands the last time no pole was
	lastOff = 0,
	pole = 0, -- the last pole held
}
-- Also per character: worn = { [inventory slot] = item ID taken off for fishing gear (0: none) }.

-- Fills in what a saved table is missing, and drops values of the wrong type.
local function Fill(db, defaults)
	for key, value in pairs(defaults) do
		if db[key] == nil or type(db[key]) ~= type(value) then
			db[key] = value
		end
	end
end

-- Loads both saved tables. A table from an unknown format is set aside under `previous`.
function ns.InitDB()
	local db = type(GoFishDB) == "table" and GoFishDB or {}
	if db.version ~= nil and db.version ~= ns.DB_VERSION then
		db = { previous = db }
	end
	db.version = ns.DB_VERSION
	Fill(db, DEFAULTS)
	GoFishDB = db
	ns.db = db
	local char = type(GoFishCharDB) == "table" and GoFishCharDB or {}
	Fill(char, CHAR_DEFAULTS)
	if type(char.worn) ~= "table" then
		char.worn = {}
	end
	GoFishCharDB = char
	ns.char = char
	return db
end

-- -------------------------------------------------------------------- events

-- Game events. Several modules may listen to one; each handler runs under pcall.
ns.On = Kit.NewEvents(function(text)
	ns.Fault(text)
end)

-- -------------------------------------------------------------------- commands

-- Every command, one line each, in the client's language.
function ns.Help()
	return {
		L["/gf - open or close settings"],
		L["/gf swap - fishing pole on or off"],
		L["/gf on, /gf off - turn the fishing key on or off"],
	}
end

-- Turns the whole addon on or off (the settings power button does the same).
function ns.SetEnabled(on)
	ns.db.enabled = on and true or false
	ns.Fishing.Rebind()
	ns.Herbs.Update()
end

local COMMANDS = {
	[""] = function()
		ns.Settings.Toggle()
	end,
	swap = function()
		ns.Gear.Swap()
	end,
	on = function()
		ns.SetEnabled(true)
		ns.Print(L["The fishing key is on."])
	end,
	off = function()
		ns.SetEnabled(false)
		ns.Print(L["The fishing key is off."])
	end,
	help = function()
		for _, line in ipairs(ns.Help()) do
			ns.Print(line)
		end
		if ns.lastError then
			ns.Print("|cff999999" .. ns.lastError .. "|r")
		end
	end,
}
COMMANDS.options = COMMANDS[""]
COMMANDS.settings = COMMANDS[""]
COMMANDS.config = COMMANDS[""]
COMMANDS.pole = COMMANDS.swap
ns.COMMANDS = COMMANDS

SLASH_GOFISH1 = "/gofish"
SLASH_GOFISH2 = "/gf"
SlashCmdList.GOFISH = function(text)
	local word = (type(text) == "string" and text or ""):lower():match("^%s*(%S*)")
	local run = COMMANDS[word] or COMMANDS.help
	local ok, err = pcall(run)
	if not ok then
		ns.Fault("command: " .. tostring(err))
	end
end

-- The "Fishing pole on or off" key in the game's Key Bindings window (Bindings.xml).
function GoFish_Swap()
	if ns.db and ns.Gear then
		local ok, err = pcall(ns.Gear.Swap)
		if not ok then
			ns.Fault("swap: " .. tostring(err))
		end
	end
end

-- -------------------------------------------------------------------- login

ns.On("PLAYER_LOGIN", function()
	if Kit.IsBlocked() then
		return
	end
	ns.InitDB()
	for _, module in ipairs({ ns.Gear, ns.Fishing, ns.Herbs, ns.Settings }) do
		local ok, err = pcall(module.Setup)
		if not ok then
			ns.Fault("setup: " .. tostring(err))
		end
	end
end)
