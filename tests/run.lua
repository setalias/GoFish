-- GoFish test suite. Run from the repository root:  lua5.1 tests/run.lua
-- Exits non-zero when any test fails.

package.path = "./tests/?.lua;" .. package.path
local Mock = require("mock")

local passed, failed = 0, 0

local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL " .. name .. "\n     " .. tostring(err))
	end
end

local function eq(actual, expected, what)
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(what or "value", tostring(expected), tostring(actual)), 2)
	end
end

local function has(text, part, what)
	if type(text) ~= "string" or not text:find(part, 1, true) then
		error(("%s: %q not found in %s"):format(what or "text", part, tostring(text)), 2)
	end
end

-- Logs in and lets the poll set the key once.
local function Start(state)
	local ns = Mock.Login(state)
	Mock.Tick()
	return ns
end

-- ---------------------------------------------------------------- the decision

test("Decide: every case", function()
	local ns = Mock.Login(Mock.DefaultState())
	local D = ns.Fishing.Decide
	local base = { enabled = true, key = "SPACE", pole = true }
	local function With(extra)
		local s = {}
		for k, v in pairs(base) do
			s[k] = v
		end
		for k, v in pairs(extra) do
			s[k] = v
		end
		return s
	end
	eq(D(With({})), "cast", "standing with a pole")
	eq(D(With({ lure = 6530 })), "lure", "lure wanted")
	eq(D(With({ channeling = true, lure = 6530 })), "reel", "bobber out")
	eq(D(With({ moving = true })), nil, "moving")
	eq(D(With({ swimming = true })), nil, "swimming")
	eq(D(With({ pole = false })), nil, "no pole")
	eq(D(With({ combat = true, channeling = true })), nil, "fight")
	eq(D(With({ dead = true })), nil, "dead")
	eq(D(With({ taxi = true })), nil, "taxi")
	eq(D(With({ enabled = false })), nil, "off")
end)

-- ---------------------------------------------------------------- the key

test("standing with a pole: Space clicks the cast button, which dismounts and casts", function()
	local state = Mock.DefaultState()
	state.enchant = true
	Start(state)
	local kind, target = Mock.Bound("SPACE")
	eq(kind, "click")
	eq(target, "GoFishButton")
	local macro = _G.GoFishButton:GetAttribute("macrotext")
	has(macro, "/dismount [mounted]")
	has(macro, "/cancelform [form]") -- a shaman: Ghost Wolf
	has(macro, "/cast Fishing")
	eq(_G.GoFishButton:GetAttribute("type"), "macro")
end)

test("a warrior's cast macro leaves stances alone", function()
	local state = Mock.DefaultState()
	state.enchant = true
	state.class = "WARRIOR"
	Start(state)
	local macro = _G.GoFishButton:GetAttribute("macrotext")
	eq(macro:find("cancelform", 1, true), nil, "no /cancelform")
end)

test("on the move Space is given back (jump), and taken again when standing", function()
	local state = Mock.DefaultState()
	state.enchant = true
	Start(state)
	state.speed = 7
	Mock.Tick()
	eq(Mock.Bound("SPACE"), nil, "moving")
	state.speed = 0
	Mock.Tick()
	eq(Mock.Bound("SPACE"), "click", "standing")
end)

test("the key is not switched while held down", function()
	local state = Mock.DefaultState()
	state.enchant = true
	Start(state)
	state.keysDown.SPACE = true
	state.speed = 7
	Mock.Tick()
	eq(Mock.Bound("SPACE"), "click", "still the old binding while held")
	state.keysDown.SPACE = false
	Mock.Tick()
	eq(Mock.Bound("SPACE"), nil, "released after the key came up")
end)

test("bobber out: Space reels in through the interact binding", function()
	local state = Mock.DefaultState()
	state.enchant = true
	Start(state)
	state.channel = "Fishing"
	Mock.Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
	local kind, target = Mock.Bound("SPACE")
	eq(kind, "command")
	eq(target, "INTERACTTARGET")
end)

test("no pole: Space is left alone", function()
	local state = Mock.DefaultState()
	state.equipped[16] = 2000
	Start(state)
	eq(Mock.Bound("SPACE"), nil)
end)

test("a fight gives the key back at once", function()
	local state = Mock.DefaultState()
	state.enchant = true
	local ns = Start(state)
	ns.db.rearm = false
	Mock.Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	Mock.Tick()
	eq(Mock.Bound("SPACE"), nil)
end)

test("power off gives the key back; a new key moves the binding", function()
	local state = Mock.DefaultState()
	state.enchant = true
	local ns = Start(state)
	ns.SetEnabled(false)
	eq(Mock.Bound("SPACE"), nil, "off")
	ns.SetEnabled(true)
	ns.db.key = "F"
	ns.Fishing.Rebind()
	eq(Mock.Bound("SPACE"), nil, "old key free")
	eq(Mock.Bound("F"), "click", "new key")
end)

test("Shift + Space does what Space normally does, unless the player uses that pair", function()
	local state = Mock.DefaultState()
	state.enchant = true
	Start(state)
	local kind, target = Mock.Bound("SHIFT-SPACE")
	eq(kind, "command")
	eq(target, "JUMP")
	state.channel = "Fishing"
	Mock.Tick()
	eq(select(2, Mock.Bound("SPACE")), "INTERACTTARGET")
	eq(select(2, Mock.Bound("SHIFT-SPACE")), "JUMP", "bobber out")
	state.channel = nil
	state.speed = 7
	Mock.Tick()
	eq(Mock.Bound("SHIFT-SPACE"), nil, "moving: given back")
	state = Mock.DefaultState()
	state.keys["SHIFT-SPACE"] = "TOGGLESHEATH"
	Start(state)
	eq(Mock.Bound("SPACE"), "click")
	eq(Mock.Bound("SHIFT-SPACE"), nil, "the player's own")
end)

test("a key with a modifier gets no Shift pair", function()
	local state = Mock.DefaultState()
	state.savedDB = { version = 1, key = "ALT-F" }
	state.keys["ALT-F"] = "JUMP"
	Start(state)
	eq(Mock.Bound("ALT-F"), "click")
	eq(Mock.Bound("SHIFT-ALT-F"), nil)
end)

test("a secret cast (dungeons): Space reels, and the fishing settings change and come back", function()
	local state = Mock.DefaultState()
	state.enchant = true
	local ns = Start(state)
	eq(Mock.Bound("SPACE"), "click", "nothing cast yet")
	state.channel = Mock.SECRET
	Mock.Fire("UNIT_SPELLCAST_CHANNEL_START", Mock.SECRET)
	eq(select(2, Mock.Bound("SPACE")), "INTERACTTARGET")
	eq(state.cvars.SoftTargetInteract, "3")
	state.channel = nil
	Mock.Fire("UNIT_SPELLCAST_CHANNEL_STOP", Mock.SECRET)
	Mock.RunTimers()
	eq(state.cvars.SoftTargetInteract, "2")
	Mock.Tick()
	eq(Mock.Bound("SPACE"), "click", "cast again")
	eq(ns.lastError, nil)
end)

test("another addon on the same key is noticed, and forgotten when it lets go", function()
	local state = Mock.DefaultState()
	state.enchant = true
	local ns = Start(state)
	Mock.Tick()
	eq(ns.Fishing.Clash(), nil, "alone")
	state.overrides.SPACE = "CLICK OtherFishButton:LeftButton"
	Mock.Tick()
	eq(ns.Fishing.Clash(), "SPACE", "it won the key")
	ns.Settings.Window():Open("fishing")
	state.overrides.SPACE = nil
	state.speed = 7
	Mock.Tick()
	state.speed = 0
	Mock.Tick()
	eq(ns.Fishing.Clash(), nil, "gone")
	eq(ns.lastError, nil)
end)

test("an action bar addon on an action bar key is no clash", function()
	local state = Mock.DefaultState()
	state.savedDB = { version = 1, key = "5" }
	state.keys["5"] = "ACTIONBUTTON5"
	state.overrides["5"] = "CLICK BarButton5:LeftButton"
	local ns = Start(state)
	Mock.Tick()
	eq(ns.Fishing.Clash(), nil)
end)

test("full bags: said once on the cast, again only after there was room", function()
	local state = Mock.DefaultState()
	state.enchant = true
	local ns = Start(state)
	local function Cast()
		state.channel = "Fishing"
		Mock.Tick()
		state.channel = nil
		Mock.Tick()
	end
	Cast()
	eq(#Mock.errors, 0, "room left")
	state.freeSlots = 0
	Cast()
	Cast()
	eq(#Mock.errors, 1, "once")
	state.freeSlots = 1
	Cast()
	state.freeSlots = 0
	Cast()
	eq(#Mock.errors, 2, "again")
	state.freeSlots = 1
	Cast()
	state.freeSlots = 0
	ns.db.bagsFull = false
	Cast()
	eq(#Mock.errors, 2, "option off")
end)

-- ---------------------------------------------------------------- lures

test("no lure on: the key puts the best lure on first", function()
	local state = Mock.DefaultState()
	state.bags[6529] = 3
	state.bags[6533] = 1
	Start(state)
	has(_G.GoFishButton:GetAttribute("macrotext"), "/use item:6533\n/use 16")
	state.enchant = true
	Mock.Tick()
	has(_G.GoFishButton:GetAttribute("macrotext"), "/cast Fishing")
end)

test("a picked lure that ran out is not swapped for another; none means none", function()
	local state = Mock.DefaultState()
	local ns = Start(state)
	ns.db.lure = "6533"
	Mock.Tick()
	has(_G.GoFishButton:GetAttribute("macrotext"), "/cast Fishing", "picked lure not carried")
	ns.db.lure = "6530"
	Mock.Tick()
	has(_G.GoFishButton:GetAttribute("macrotext"), "/use item:6530", "picked lure carried")
	ns.db.lure = "none"
	Mock.Tick()
	has(_G.GoFishButton:GetAttribute("macrotext"), "/cast Fishing", "none")
end)

test("lure choices list every lure, best first after the two fixed ones", function()
	local ns = Mock.Login(Mock.DefaultState())
	local list = ns.Lures.Choices()
	eq(list[1][1], "best")
	eq(list[2][1], "none")
	eq(list[3][1], "6533")
	has(list[#list][2], "Shiny Bauble")
end)

-- ---------------------------------------------------------------- weapons

test("attacked with the pole: weapons held before go on, the pole after the fight", function()
	local state = Mock.DefaultState()
	state.enchant = true
	state.equipped = { [16] = 2000, [17] = 2001 }
	state.bags = { [6256] = 1 }
	local ns = Start(state)
	ns.Gear.Swap() -- pole on
	eq(state.equipped[16], 6256, "pole on")
	eq(ns.char.lastMain, 2000)
	eq(ns.char.lastOff, 2001)
	state.combat = true
	Mock.Fire("PLAYER_REGEN_DISABLED")
	eq(state.equipped[16], 2000, "sword back")
	eq(state.equipped[17], 2001, "shield back")
	state.combat = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	Mock.RunTimers()
	eq(state.equipped[16], 6256, "pole back")
end)

test("picked weapons win over what was held", function()
	local state = Mock.DefaultState()
	state.bags = { [2000] = 1, [2002] = 1 }
	state.equipped = { [16] = 6256 }
	local ns = Start(state)
	ns.char.mainHand = 2002
	ns.db.poleBack = false
	state.combat = true
	Mock.Fire("PLAYER_REGEN_DISABLED")
	eq(state.equipped[16], 2002, "picked axe")
	state.combat = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	Mock.RunTimers()
	eq(state.equipped[16], 2002, "pole stays off")
end)

test("no rearm when the option is off or no pole is held", function()
	local state = Mock.DefaultState()
	state.equipped = { [16] = 6256 }
	local ns = Start(state)
	ns.char.mainHand = 2000
	ns.db.rearm = false
	Mock.Fire("PLAYER_REGEN_DISABLED")
	eq(state.equipped[16], 6256)
end)

test("mounting with the pole: weapons on; Space on that mount gets off, puts the pole on, casts", function()
	local state = Mock.DefaultState()
	state.enchant = true
	state.equipped = { [16] = 2000, [17] = 2001 }
	state.bags = { [6256] = 1 }
	local ns = Start(state)
	ns.Gear.Swap() -- pole on
	state.mounted = true
	Mock.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
	eq(state.equipped[16], 2000, "sword on for the ride")
	eq(state.equipped[17], 2001, "shield on for the ride")
	Mock.Tick()
	eq(Mock.Bound("SPACE"), "click", "the key still fishes on that mount")
	local macro = _G.GoFishButton:GetAttribute("macrotext")
	has(macro, "/dismount [mounted]\n/cancelform [form]\n/equip item:6256\n/cast Fishing")
	state.speed = 7
	Mock.Tick()
	eq(Mock.Bound("SPACE"), nil, "riding: Space jumps")
	state.speed = 0
	state.mounted = false
	Mock.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
	Mock.Tick()
	eq(Mock.Bound("SPACE"), nil, "got off by hand: weapons stay, Space is normal")
end)

test("mounting with the option off, or without the pole, swaps nothing", function()
	local state = Mock.DefaultState()
	state.equipped = { [16] = 6256 }
	local ns = Start(state)
	ns.char.mainHand = 2000
	ns.db.mountWeapons = false
	state.mounted = true
	Mock.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
	eq(state.equipped[16], 6256, "option off")
	state.mounted = false
	Mock.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
	ns.db.mountWeapons = true
	state.equipped[16] = 2002
	state.mounted = true
	Mock.Fire("PLAYER_MOUNT_DISPLAY_CHANGED")
	eq(state.equipped[16], 2002, "no pole in hand")
	Mock.Tick()
	eq(Mock.Bound("SPACE"), nil, "and Space stays normal")
end)

-- ---------------------------------------------------------------- while fishing

test("fishing settings change on the cast and come back after", function()
	local state = Mock.DefaultState()
	state.enchant = true
	local ns = Start(state)
	ns.db.loudSplash = true
	state.channel = "Fishing"
	Mock.Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
	eq(state.cvars.SoftTargetInteract, "3")
	eq(state.cvars.autoLootDefault, "1")
	eq(state.cvars.Sound_SFXVolume, "1")
	state.channel = nil
	Mock.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
	Mock.RunTimers()
	eq(state.cvars.SoftTargetInteract, "2")
	eq(state.cvars.autoLootDefault, "0")
	eq(state.cvars.Sound_SFXVolume, "0.5")
	eq(ns.db.restore, nil)
end)

test("settings left changed by a /reload are put back at login", function()
	local state = Mock.DefaultState()
	state.cvars.autoLootDefault = "1"
	state.savedDB = { version = 1, restore = { autoLootDefault = "0" } }
	Mock.Login(state)
	eq(state.cvars.autoLootDefault, "0")
end)

-- ---------------------------------------------------------------- settings

test("a clam in the bags: the key opens it before the next cast; off means cast", function()
	local state = Mock.DefaultState()
	state.enchant = true
	state.bags[5523] = 1
	local ns = Start(state)
	Mock.Tick()
	eq(Mock.Bound("SPACE"), "click")
	has(_G.GoFishButton:GetAttribute("macrotext"), "/use item:5523")
	state.bags[5523] = 0
	Mock.Fire("BAG_UPDATE_DELAYED")
	Mock.Tick()
	has(_G.GoFishButton:GetAttribute("macrotext"), "/cast Fishing")
	ns.db.openCatch = false
	state.bags[5523] = 1
	Mock.Fire("BAG_UPDATE_DELAYED")
	Mock.Tick()
	has(_G.GoFishButton:GetAttribute("macrotext"), "/cast Fishing")
end)

test("a crate from the bobber is learned and opened; one from elsewhere is not", function()
	local state = Mock.DefaultState()
	state.enchant = true
	state.now = 100
	local ns = Start(state)
	state.bags[6352] = 1 -- looted from a mob: not learned
	Mock.Fire("BAG_UPDATE_DELAYED")
	Mock.Tick()
	has(_G.GoFishButton:GetAttribute("macrotext"), "/cast Fishing")
	Mock.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
	state.now = 101
	state.loot = { 6352 }
	Mock.Fire("LOOT_OPENED")
	eq(ns.db.caught["6352"], true, "learned")
	Mock.Fire("BAG_UPDATE_DELAYED")
	Mock.Tick()
	has(_G.GoFishButton:GetAttribute("macrotext"), "/use item:6352")
end)

test("fishing gear: the soulbound hat goes on with the pole, yours comes back after", function()
	local state = Mock.DefaultState()
	state.enchant = true
	state.equipped = { [16] = 2000, [1] = 3000 }
	state.bags = { [6256] = 1, [19972] = 1, [3001] = 1 }
	local ns = Start(state)
	ns.Gear.Swap() -- pole on
	Mock.RunTimers()
	eq(state.equipped[16], 6256, "pole on")
	eq(state.equipped[1], 19972, "the bound fishing hat, not the unbound better one")
	ns.Gear.Swap() -- weapons back
	Mock.RunTimers()
	eq(state.equipped[16], 2000)
	eq(state.equipped[1], 3000, "own hat back")
	eq(next(ns.char.worn), nil, "nothing left noted")
end)

test("fishing gear stays on through a fight and when the option is off nothing changes", function()
	local state = Mock.DefaultState()
	state.enchant = true
	state.equipped = { [16] = 2000, [1] = 3000 }
	state.bags = { [6256] = 1, [19972] = 1 }
	local ns = Start(state)
	ns.Gear.Swap()
	Mock.RunTimers()
	eq(state.equipped[1], 19972)
	state.combat = true
	Mock.Fire("PLAYER_REGEN_DISABLED")
	Mock.RunTimers()
	eq(state.equipped[1], 19972, "no armor swap in a fight")
	state.combat = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	Mock.RunTimers()
	eq(state.equipped[16], 6256, "pole back")
	eq(state.equipped[1], 19972, "fishing hat still on")
	ns.Gear.Swap()
	Mock.RunTimers()
	eq(state.equipped[1], 3000)
	ns.db.fishingGear = false
	ns.Gear.Swap()
	Mock.RunTimers()
	eq(state.equipped[1], 3000, "option off")
end)

test("the settings window builds every page", function()
	local ns = Mock.Login(Mock.DefaultState())
	local win = ns.Settings.Window()
	for _, key in ipairs({ "fishing", "weapons", "help" }) do
		win:Open(key)
	end
	eq(#Mock.chat, 0, "no chat")
end)

test("Reset page puts the key and lure back, and the key moves back to Space", function()
	local state = Mock.DefaultState()
	state.enchant = true
	local ns = Start(state)
	ns.db.key = "F"
	ns.db.lure = "none"
	ns.Fishing.Rebind()
	local win = ns.Settings.Window()
	win:Open("fishing")
	local page = win.pages.fishing
	local undo = page:ResetToDefaults()
	eq(ns.db.key, "SPACE")
	eq(ns.db.lure, "best")
	eq(#undo, 2)
	win.onReset("fishing")
	eq(Mock.Bound("SPACE"), "click")
	eq(Mock.Bound("F"), nil)
end)

test("slash commands", function()
	local state = Mock.DefaultState()
	state.enchant = true
	local ns = Start(state)
	_G.SlashCmdList.GOFISH("off")
	eq(ns.db.enabled, false)
	eq(Mock.Bound("SPACE"), nil)
	_G.SlashCmdList.GOFISH("on")
	eq(ns.db.enabled, true)
	_G.SlashCmdList.GOFISH("help")
	eq(ns.lastError, nil, "no error")
end)

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then
	os.exit(1)
end
