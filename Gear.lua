-- The fishing pole and the weapons it replaces.
--   * Remembers what was in the hands before the pole went on, and the last pole held.
--   * Swap(): pole on, or weapons back (/gf swap, and a key in the game's Key Bindings).
--   * Attacked with the pole in hand: the weapons go on at once (weapons can be swapped in a
--     fight), and the pole comes back when the fight is over. Both are options.
--   * Fishing gear (option): when the pole goes on, soulbound hats, gloves and boots that add
--     Fishing go on with it; when the pole comes off out of a fight, what was worn comes back.

local _, ns = ...

local Gear = {}
ns.Gear = Gear

local MAIN, OFF = 16, 17 -- inventory slots
local WEAPON, POLE = 2, 20 -- item class Weapon, subclass Fishing Pole

-- The item ID in an inventory slot, or nil.
local function Equipped(slot)
	if type(GetInventoryItemID) == "function" then
		return ns.Number(GetInventoryItemID("player", slot))
	end
	local where = ItemLocation:CreateFromEquipmentSlot(slot)
	if not C_Item.DoesItemExist(where) then
		return nil
	end
	return ns.Number(C_Item.GetItemID(where))
end
Gear.Equipped = Equipped

-- True when itemID is a fishing pole.
function Gear.IsPole(itemID)
	if not itemID or itemID == 0 then
		return false
	end
	local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
	return classID == WEAPON and subclassID == POLE
end

-- True when a fishing pole is in the main hand.
function Gear.HasPole()
	return Gear.IsPole(Equipped(MAIN))
end

-- How many of an item are in the bags (equipped ones not counted).
local function InBags(itemID)
	if not itemID or itemID == 0 then
		return 0
	end
	local all = ns.Number(C_Item.GetItemCount(itemID)) or 0
	local worn = (Equipped(MAIN) == itemID and 1 or 0) + (Equipped(OFF) == itemID and 1 or 0)
	return all - worn
end

-- The first fishing pole found in the bags, or nil.
local function PoleInBags()
	for bag = 0, 4 do
		for slot = 1, ns.Number(C_Container.GetContainerNumSlots(bag)) or 0 do
			local id = ns.Number(C_Container.GetContainerItemID(bag, slot))
			if Gear.IsPole(id) then
				return id
			end
		end
	end
	return nil
end

-- Notes what is in the hands: the weapons when no pole is, else the pole.
function Gear.Remember()
	local char = ns.char
	local main = Equipped(MAIN)
	if Gear.IsPole(main) then
		char.pole = main
	else
		char.lastMain = main or 0
		char.lastOff = Equipped(OFF) or 0
	end
end

-- The weapons to put on: the two picked in settings, else what was held before the pole.
function Gear.Weapons()
	local char = ns.char
	if char.mainHand ~= 0 or char.offHand ~= 0 then
		return char.mainHand, char.offHand
	end
	return char.lastMain, char.lastOff
end

-- Puts the weapons on. Returns true when anything was equipped.
function Gear.WeaponsOn()
	local main, off = Gear.Weapons()
	local done = false
	if main ~= 0 and InBags(main) > 0 then
		C_Item.EquipItemByName(main, MAIN)
		done = true
	end
	if off ~= 0 and InBags(off) > 0 then
		C_Item.EquipItemByName(off, OFF)
		done = true
	end
	return done
end

-- The pole to put on: the last one held when it is in the bags, else the first one there, or nil.
function Gear.PoleID()
	local pole = ns.char.pole
	if pole == 0 or InBags(pole) == 0 then
		pole = PoleInBags()
	end
	return pole
end

-- Puts the pole on: the last one held, else the first in the bags. Returns true when it did.
function Gear.PoleOn()
	local pole = Gear.PoleID()
	if not pole then
		return false
	end
	C_Item.EquipItemByName(pole, MAIN)
	return true
end

-- Pole on, or weapons back on. Out of combat the pole and back; in a fight only the weapons.
function Gear.Swap()
	if Gear.HasPole() then
		if not Gear.WeaponsOn() then
			ns.Print(ns.L["No weapons to put on. Pick them in /gf."])
		end
	elseif ns.InCombat() then
		return
	elseif not Gear.PoleOn() then
		ns.Print(ns.L["No fishing pole in your bags."])
	end
end

local rearmed = false -- the weapons went on for this fight

-- The fight starts: the weapons go on when the pole is in hand.
local function FightStarts()
	if ns.db.enabled and ns.db.rearm and Gear.HasPole() then
		rearmed = Gear.WeaponsOn()
	end
end

-- The fight is over: the pole goes back on when it came off for the fight.
local function FightEnds()
	if not rearmed then
		return
	end
	rearmed = false
	if ns.db.poleBack then
		-- A moment later: right after a fight the hands can still be busy.
		C_Timer.After(0.5, function()
			if not ns.InCombat() and not UnitIsDeadOrGhost("player") and not Gear.HasPole() then
				Gear.PoleOn()
			end
		end)
	end
end

-- Mounting with the pole in hand: the weapons go on for the ride. Gear.mountSwap stays true
-- while on that mount, so the fishing key can get off, put the pole back on and cast.
Gear.mountSwap = false
local function MountChanged()
	if not IsMounted() then
		Gear.mountSwap = false
		return
	end
	if ns.db.enabled and ns.db.mountWeapons and not ns.InCombat() and Gear.HasPole() and Gear.WeaponsOn() then
		Gear.mountSwap = true
	end
end

-- ----------------------------------------------------------------- fishing gear

-- The slots fishing gear can go in, by the item's equip location.
local TACKLE_SLOTS = { INVTYPE_HEAD = 1, INVTYPE_HAND = 10, INVTYPE_FEET = 8 }

-- The Fishing bonus a tooltip promises ("Equip: Increased Fishing +5."), or 0. data is what
-- C_TooltipInfo returned.
function Gear.FishingBonus(data)
	if type(data) ~= "table" or type(data.lines) ~= "table" then
		return 0
	end
	local skill = ns.Fishing.SkillName()
	for _, line in ipairs(data.lines) do
		local text = ns.String(line.leftText)
		if text and text:find(skill, 1, true) then
			local bonus = tonumber(text:match("%+%s*(%d+)") or text:match("(%d+)"))
			if bonus and bonus > 0 then
				return bonus
			end
		end
	end
	return 0
end

-- The Fishing bonus of what is worn in a slot (0 when none).
local function WornBonus(slot)
	if not Equipped(slot) then
		return 0
	end
	local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
	return ok and Gear.FishingBonus(data) or 0
end

-- True when the bag item is soulbound (putting it on binds nothing new).
local function Bound(bag, slot)
	if not (ItemLocation and C_Item.IsBound) then
		return false
	end
	local ok, yes = pcall(C_Item.IsBound, ItemLocation:CreateFromBagAndSlot(bag, slot))
	return ok and ns.Known(yes) == true
end

-- The best soulbound fishing gear in the bags: { [inventory slot] = { id, bonus } }.
function Gear.Tackle()
	local best = {}
	for bag = 0, 4 do
		for slot = 1, ns.Number(C_Container.GetContainerNumSlots(bag)) or 0 do
			local id = ns.Number(C_Container.GetContainerItemID(bag, slot))
			local where = id and TACKLE_SLOTS[select(4, C_Item.GetItemInfoInstant(id)) or ""]
			if where and Bound(bag, slot) then
				local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
				local bonus = ok and Gear.FishingBonus(data) or 0
				if bonus > 0 and (not best[where] or bonus > best[where].bonus) then
					best[where] = { id = id, bonus = bonus }
				end
			end
		end
	end
	return best
end

-- The pole went on: better fishing gear from the bags goes on too, and what it replaces is noted.
function Gear.TackleOn()
	if not (ns.db.enabled and ns.db.fishingGear) or ns.InCombat() then
		return
	end
	local worn = ns.char.worn
	for slot, item in pairs(Gear.Tackle()) do
		if item.bonus > WornBonus(slot) then
			if worn[slot] == nil then
				worn[slot] = Equipped(slot) or 0
			end
			C_Item.EquipItemByName(item.id, slot)
		end
	end
end

-- The pole came off out of a fight: what was worn before the fishing gear goes back on. Kept when
-- the pole came off for a ride (it goes back on at the water) or the thing is no longer carried.
function Gear.TackleOff()
	if ns.InCombat() or Gear.mountSwap then
		return
	end
	local worn = ns.char.worn
	for slot, id in pairs(worn) do
		if type(id) == "number" and id ~= 0 and InBags(id) > 0 and Equipped(slot) ~= id then
			C_Item.EquipItemByName(id, slot)
		end
		worn[slot] = nil
	end
end

local hadPole = false -- a pole was in hand at the last look

-- The main hand changed: fishing gear on with the pole, off after it.
local function PoleChanged()
	local has = Gear.HasPole()
	if has == hadPole then
		return
	end
	hadPole = has
	-- A moment later: the hand swap may still be under way.
	C_Timer.After(0.3, function()
		if Gear.HasPole() ~= has then
			return
		end
		if has then
			Gear.TackleOn()
		else
			Gear.TackleOff()
		end
	end)
end

-- At login: what is held now, and the fight and mount events.
function Gear.Setup()
	Gear.Remember()
	hadPole = Gear.HasPole()
	ns.On("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
		if slot == MAIN or slot == OFF then
			Gear.Remember()
		end
		if slot == MAIN then
			PoleChanged()
		end
	end)
	ns.On("PLAYER_REGEN_DISABLED", FightStarts)
	ns.On("PLAYER_REGEN_ENABLED", FightEnds)
	ns.On("PLAYER_REGEN_ENABLED", function()
		-- The weapons went on for the fight and the pole is not coming back: own gear back on.
		C_Timer.After(1, function()
			if not Gear.HasPole() and not ns.InCombat() then
				Gear.TackleOff()
			end
		end)
	end)
	ns.On("PLAYER_MOUNT_DISPLAY_CHANGED", MountChanged)
end
