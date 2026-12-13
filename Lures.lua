-- Which lure goes on the pole. The setting (db.lure) is "best" (the strongest one carried),
-- "none", or one lure's item ID as text. A picked lure that has run out is not swapped for
-- another: the player picked it.

local _, ns = ...
local L = ns.L

local Lures = {}
ns.Lures = Lures

-- Every lure the game has, weakest first: item ID, fishing bonus, English name (shown until
-- the client has the item's own name).
Lures.LIST = {
	{ id = 6529, bonus = 25, name = "Shiny Bauble" },
	{ id = 6530, bonus = 50, name = "Nightcrawlers" },
	{ id = 6811, bonus = 50, name = "Aquadynamic Fish Lens" },
	{ id = 6532, bonus = 75, name = "Bright Baubles" },
	{ id = 7307, bonus = 75, name = "Flesh Eating Worm" },
	{ id = 6533, bonus = 100, name = "Aquadynamic Fish Attractor" },
}

-- How many of a lure are carried.
local function Count(id)
	return ns.Number(C_Item.GetItemCount(id)) or 0
end
Lures.Count = Count

-- A lure's name in the client's language, or the English one.
function Lures.Name(entry)
	return ns.String(C_Item.GetItemNameByID(entry.id)) or entry.name
end

-- The lure to put on per the setting, as its item ID, or nil (none wanted or none carried).
function Lures.Wanted()
	local choice = ns.db.lure
	if choice == "none" then
		return nil
	elseif choice == "best" then
		local best
		for _, entry in ipairs(Lures.LIST) do
			if Count(entry.id) > 0 and (not best or entry.bonus >= best.bonus) then
				best = entry
			end
		end
		return best and best.id
	end
	local id = tonumber(choice)
	return id and Count(id) > 0 and id or nil
end

-- True when the pole has a lure on (a temporary enchant on the main hand). When the game does not
-- say, counts as on, so the key never keeps trying to put one on.
function Lures.OnPole()
	if type(GetWeaponEnchantInfo) ~= "function" then
		return true
	end
	local has = GetWeaponEnchantInfo()
	if ns.IsSecret(has) then
		return true
	end
	return has and true or false
end

-- The lure the key should put on now, as an item ID, or nil.
function Lures.Needed()
	if Lures.OnPole() then
		return nil
	end
	return Lures.Wanted()
end

-- The choices for the settings dropdown: { value, label } pairs.
function Lures.Choices()
	local out = {
		{ "best", L["The best lure I carry"] },
		{ "none", L["No lure"] },
	}
	for i = #Lures.LIST, 1, -1 do
		local entry = Lures.LIST[i]
		local n = Count(entry.id)
		local label
		if n == 0 then
			label = ("|cff777777%s +%d|r"):format(Lures.Name(entry), entry.bonus)
		else
			label = ("%s |cff999999+%d (%d)|r"):format(Lures.Name(entry), entry.bonus, n)
		end
		out[#out + 1] = { tostring(entry.id), label }
	end
	return out
end
