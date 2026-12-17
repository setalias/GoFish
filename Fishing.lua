-- The one key. While GoFish is on and the player stands still with a fishing pole in hand, the key
-- (Space by default) is taken over; any other time it does what it always does, so Space still
-- jumps on the move.
--   * bobber out:  reel in (the game's "interact with target", which soft-targets the bobber)
--   * a clam or crate you fished up: open it (option)
--   * no lure on and one wanted: put the lure on (next press casts)
--   * else:        cast Fishing, getting off the mount (and out of Ghost Wolf or a druid form)
--                  first. If the game will not cast on the same press, the next press does.
-- The key is never switched while it is held down, and never in a fight (the game forbids it):
-- when a fight starts the key goes back to normal at once.
--
-- While fishing (from the first cast until 20 seconds after the last), a few game settings are
-- changed and put back after: soft-targeting reaches the bobber, auto loot (option), and the
-- splash is louder (option). What they were is saved, so a /reload or crash puts them back too.

local _, ns = ...

local Fishing = {}
ns.Fishing = Fishing

local BUTTON = "GoFishButton"
local FISHING_SPELL = 7620 -- Fishing (any rank casts the best one)
local POLL = 0.1 -- seconds between checks of what the key should do
local LINGER = 20 -- seconds after the last cast that the fishing settings stay

local button -- the secure button the key clicks
local current -- what the key does now: nil (normal), "cast", "lure", "reel"
local currentKey -- the key that was taken over
local currentMacro -- the macro the button holds

-- ----------------------------------------------------------------- the decision

-- What the key should do, from a description of the moment (a plain table, so it can be tested):
-- enabled, key, combat, dead, taxi, channeling (fishing), pole (in hand, or one to put on), moving,
-- swimming, open (item ID of a catch to open, or nil), lure (item ID or nil). Returns nil (the key
-- works as normal), "reel", "open", "lure" or "cast".
function Fishing.Decide(s)
	if not s.enabled or not s.key or s.combat or s.dead or s.taxi then
		return nil
	elseif s.channeling then
		return "reel"
	elseif not s.pole or s.moving or s.swimming then
		return nil
	elseif s.open then
		return "open"
	elseif s.lure then
		return "lure"
	end
	return "cast"
end

-- The Fishing spell's name in the client's language.
local function FishingName()
	return ns.String(C_Spell.GetSpellName(FISHING_SPELL)) or ns.String(_G.PROFESSIONS_FISHING) or "Fishing"
end

-- The Fishing skill's name in the client's language (tooltips name it on fishing gear).
function Fishing.SkillName()
	return FishingName()
end

-- True while the player channels Fishing (the bobber is out).
local function Channeling()
	local name = ns.String(UnitChannelInfo("player"))
	return name ~= nil and name == FishingName()
end

-- True while the player moves or falls (a jump included).
local function Moving()
	local speed = ns.Number(GetUnitSpeed("player")) or 0
	return speed > 0 or IsFalling() == true
end

-- The moment, for Fishing.Decide.
function Fishing.Moment()
	local db = ns.db
	local s = {
		enabled = db.enabled,
		key = db.key ~= "" and db.key or nil,
		combat = ns.InCombat(),
		dead = UnitIsDeadOrGhost("player") == true,
		taxi = UnitOnTaxi("player") == true,
		channeling = Channeling(),
		pole = ns.Gear.HasPole(),
		moving = Moving(),
		swimming = IsSwimming() == true,
	}
	-- On a mount the weapons went on for: the key gets off, puts the pole back on and casts.
	if not s.pole and ns.Gear.mountSwap and IsMounted() then
		s.equipPole = ns.Gear.PoleID()
		s.pole = s.equipPole ~= nil
	end
	if s.pole and not s.equipPole and not s.channeling and not s.combat then
		s.open = Fishing.toOpen
		s.lure = ns.Lures.Needed()
	end
	return s
end

-- ----------------------------------------------------------------- the catch

-- Clams that always come from the water. Anything else openable that the bobber brought up is
-- learned the first time (db.caught), so crates and bloated fish are opened too.
local OPENABLE = {
	[5523] = true, -- Small Barnacled Clam
	[5524] = true, -- Thick-shelled Clam
	[7973] = true, -- Big-mouth Clam
}

local lastReel = -100 -- when the bobber last went away (GetTime)
local REEL_LOOT = 3 -- seconds after that in which a loot window counts as the catch

-- True when this item came out of the water (a known clam, or learned from a catch).
function Fishing.FromWater(id)
	return OPENABLE[id] == true or (type(ns.db.caught) == "table" and ns.db.caught[tostring(id)] == true)
end

-- The first catch in the bags that can be opened now, as an item ID, or nil.
function Fishing.FindCatch()
	if not ns.db.openCatch then
		return nil
	end
	for bag = 0, 4 do
		for slot = 1, ns.Number(C_Container.GetContainerNumSlots(bag)) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if type(info) == "table" then
				local id = ns.Number(info.itemID)
				if id and ns.Known(info.hasLoot) == true and ns.Known(info.isLocked) ~= true and Fishing.FromWater(id) then
					return id
				end
			end
		end
	end
	return nil
end

-- Looks for a catch to open again (the bags changed).
function Fishing.RefreshCatch()
	Fishing.toOpen = Fishing.FindCatch()
end

-- A loot window opened: right after a reel, what it holds came from the water.
local function LearnCatch()
	if GetTime() - lastReel > REEL_LOOT or type(GetNumLootItems) ~= "function" then
		return
	end
	ns.db.caught = type(ns.db.caught) == "table" and ns.db.caught or {}
	for i = 1, ns.Number(GetNumLootItems()) or 0 do
		local link = ns.String(GetLootSlotLink(i))
		local id = link and tonumber(link:match("item:(%d+)"))
		if id then
			ns.db.caught[tostring(id)] = true
		end
	end
end

-- ----------------------------------------------------------------- the macros

-- Gets out of what stops a cast: the mount, and for shamans and druids their travel shapes.
local function Unmount()
	local lines = { "/dismount [mounted]" }
	local _, class = UnitClass("player")
	if class == "SHAMAN" or class == "DRUID" then
		lines[#lines + 1] = "/cancelform [form]"
	end
	return table.concat(lines, "\n")
end

-- The button's macro for an action. pole: a pole's item ID to put on before the cast.
local function Macro(action, lure, pole)
	if action == "open" then
		return "/use item:" .. lure
	end
	if action == "lure" then
		return Unmount() .. "\n/use item:" .. lure .. "\n/use " .. 16
	end
	local equip = pole and ("\n/equip item:" .. pole) or ""
	return Unmount() .. equip .. "\n/cast " .. FishingName()
end

-- ----------------------------------------------------------------- the key

-- Gives the key back (to jump, or whatever the player has on it).
local function Release()
	if current and not InCombatLockdown() then
		ClearOverrideBindings(button)
		current, currentKey = nil, nil
	end
end

-- Takes the key over for an action. Never while the key is held down (the game would see the
-- release on the other binding: a stuck jump or a lost cast). Returns false when it waited.
local function Bind(action, key, lure, pole)
	if IsKeyDown(key) then
		return false
	end
	if action ~= "reel" then
		local macro = Macro(action, lure, pole)
		if macro ~= currentMacro then
			button:SetAttribute("macrotext", macro)
			currentMacro = macro
		end
	end
	if action == current and key == currentKey then
		return true
	end
	ClearOverrideBindings(button)
	if action == "reel" then
		SetOverrideBinding(button, true, key, "INTERACTTARGET")
	else
		SetOverrideBindingClick(button, true, key, BUTTON, "LeftButton")
	end
	current, currentKey = action, key
	return true
end

-- Sets the key for this moment. Nothing changes in a fight.
function Fishing.Update()
	if not button or InCombatLockdown() then
		return
	end
	local s = Fishing.Moment()
	local action = Fishing.Decide(s)
	if not action then
		if current and currentKey and IsKeyDown(currentKey) then
			return -- after the key comes up
		end
		Release()
		return
	end
	Bind(action, s.key, action == "open" and s.open or s.lure, s.equipPole)
end

-- Lets go of the key and takes it again per the settings (the key or the power button changed).
-- Returns false in a fight, when the game allows no change.
function Fishing.Rebind()
	if not button or InCombatLockdown() then
		return false
	end
	ClearOverrideBindings(button)
	current, currentKey, currentMacro = nil, nil, nil
	if not ns.db.enabled then
		Fishing.StopSession()
	end
	Fishing.Update()
	return true
end

-- What the key does now (for the minimap tooltip): nil, "cast", "open", "lure" or "reel".
function Fishing.Current()
	return current
end

-- ----------------------------------------------------------------- while fishing

-- The game settings changed while fishing, and what they are set to.
local function Wanted()
	local want = {
		SoftTargetInteract = "3", -- soft-target things to interact with, the bobber included
		SoftTargetInteractArc = "2", -- all around, not only in front
		SoftTargetInteractRange = "30", -- as far as a cast lands
	}
	if ns.db.autoLoot then
		want.autoLootDefault = "1"
	end
	if ns.db.loudSplash then
		want.Sound_SFXVolume = "1"
		want.Sound_MusicVolume = "0"
		want.Sound_AmbienceVolume = "0.1"
	end
	return want
end

-- Sets a game setting; false when the game refused.
local function Set(name, value)
	return (pcall(C_CVar.SetCVar, name, value))
end

-- Puts back every setting changed for fishing.
function Fishing.Restore()
	local saved = ns.db.restore
	if type(saved) ~= "table" then
		return
	end
	for name, value in pairs(saved) do
		Set(name, value)
	end
	ns.db.restore = nil
end

local token = 0 -- the latest end-of-fishing timer

-- Fishing starts (or goes on): the settings change, and the timer to put them back restarts.
local function StartSession()
	ns.db.restore = type(ns.db.restore) == "table" and ns.db.restore or {}
	local saved = ns.db.restore
	for name, value in pairs(Wanted()) do
		if saved[name] == nil then
			local was = ns.String(C_CVar.GetCVar(name))
			if was and was ~= value and Set(name, value) then
				saved[name] = was
			end
		end
	end
end

-- Puts the settings back LINGER seconds from now, unless fishing goes on.
local function EndSessionLater()
	token = token + 1
	local mine = token
	C_Timer.After(LINGER, function()
		if mine == token and not Channeling() then
			Fishing.Restore()
		end
	end)
end

-- ----------------------------------------------------------------- setup

-- At login: the button, the checks, and the events that change what the key does.
function Fishing.Setup()
	Fishing.Restore() -- left over from a /reload or crash while fishing
	button = CreateFrame("Button", BUTTON, UIParent, "SecureActionButtonTemplate")
	button:SetAttribute("type", "macro")
	button:SetAttribute("useOnKeyDown", true) -- acts on the press, not the release
	button:RegisterForClicks("AnyDown", "AnyUp")
	button:Hide()

	local elapsed = 0
	local ticker = CreateFrame("Frame")
	ticker:SetScript("OnUpdate", function(_, dt)
		elapsed = elapsed + dt
		if elapsed >= POLL then
			elapsed = 0
			local ok, err = pcall(Fishing.Update)
			if not ok then
				ns.Fault("key: " .. tostring(err))
			end
		end
	end)

	-- A fight: the key goes back to normal while the game still allows it; the fishing settings
	-- go back too.
	ns.On("PLAYER_REGEN_DISABLED", function()
		ClearOverrideBindings(button)
		current, currentKey = nil, nil
		token = token + 1
		Fishing.Restore()
	end)
	ns.On("UNIT_SPELLCAST_CHANNEL_START", function(_, unit)
		if unit == "player" and Channeling() then
			StartSession()
			Fishing.Update()
		end
	end)
	ns.On("UNIT_SPELLCAST_CHANNEL_STOP", function(_, unit)
		if unit == "player" then
			lastReel = GetTime()
			EndSessionLater()
		end
	end)
	ns.On("LOOT_READY", LearnCatch)
	ns.On("LOOT_OPENED", LearnCatch)
	ns.On("BAG_UPDATE_DELAYED", Fishing.RefreshCatch)
	Fishing.RefreshCatch()
	-- The pole comes off: fishing is over.
	ns.On("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
		if slot == 16 and not ns.Gear.HasPole() then
			token = token + 1
			Fishing.Restore()
		end
	end)
	ns.On("PLAYER_LOGOUT", function()
		Fishing.Restore()
	end)
end

-- Turns the fishing settings off right away (the addon was switched off, or an option changed).
function Fishing.StopSession()
	token = token + 1
	Fishing.Restore()
end
