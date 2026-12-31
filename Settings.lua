-- GoFish's settings window (the kit's), its minimap button, its place in the other Forever
-- addons' switcher, and the label of its key in the game's Key Bindings window.
-- One heading, "GoFish", with a power button that turns the fishing key off.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Settings = {}
ns.Settings = Settings

-- The part of media/banner.tga (1024x256) the art uses; cut by ForeverKit's tools/make-banner.py.
local BANNER_W, BANNER_H = 762, 256

BINDING_HEADER_GOFISH = "GoFish"
BINDING_NAME_GOFISH_SWAP = L["Fishing pole on or off"]

-- ----------------------------------------------------------------- the key button

local MODIFIERS = {
	LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
	LMETA = true, RMETA = true, UNKNOWN = true,
}

-- A key as the game shows it ("Space", "Shift-F").
local function KeyText(key)
	if not key or key == "" then
		return L["None"]
	end
	if type(GetBindingText) == "function" then
		return GetBindingText(key) or key
	end
	return key
end

-- The key with the modifiers held now in front ("SHIFT-F").
local function WithModifiers(key)
	local out = key
	if IsShiftKeyDown() then
		out = "SHIFT-" .. out
	end
	if IsControlKeyDown() then
		out = "CTRL-" .. out
	end
	if IsAltKeyDown() then
		out = "ALT-" .. out
	end
	return out
end

-- The button on the key row: click it, press a key. Escape cancels.
local function KeyButton(row)
	local b = Kit.FlatButton(row, "", 140, nil)
	local listening = false
	local function Paint()
		b.label:SetText(listening and L["Press a key..."] or KeyText(ns.db.key))
	end
	local function Stop()
		listening = false
		b:SetScript("OnKeyDown", nil)
		b:EnableKeyboard(false) -- a key script turns the keyboard on for the frame: off again
		Paint()
	end
	b:SetScript("OnClick", function()
		if listening then
			Stop()
			return
		end
		listening = true
		Paint()
		b:SetScript("OnKeyDown", function(_, key)
			if MODIFIERS[key] then
				return
			end
			if key ~= "ESCAPE" then
				if ns.InCombat() then
					ns.Print(L["Change the key after the fight."])
				else
					ns.db.key = WithModifiers(key)
					ns.Fishing.Rebind()
				end
			end
			Stop()
		end)
		b:EnableKeyboard(true)
	end)
	b:SetScript("OnHide", function()
		if listening then
			Stop()
		end
	end)
	b.Refresh = Paint
	b.Value = function() -- what "Reset page" compares
		return ns.db.key
	end
	Paint()
	return b
end

-- ----------------------------------------------------------------- the weapon slots

-- An item slot for a picked weapon (field = "mainHand" or "offHand" in the character's table):
-- drop an item on it, right-click to empty it. Empty shows what goes on instead, greyed.
local function WeaponSlot(row, field)
	local C = Kit.COLORS
	local b = CreateFrame("Button", nil, row)
	b:SetSize(32, 32)
	Kit.Tex(b, C.box):SetAllPoints()
	local paint = Kit.Outline(b, C.border)
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("TOPLEFT", 2, -2)
	icon:SetPoint("BOTTOMRIGHT", -2, 2)
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")

	-- The item this slot puts on: the picked one, or (greyed) what was held before the pole.
	local function Shown()
		local picked = ns.char[field]
		if picked ~= 0 then
			return picked, true
		end
		local main, off = ns.Gear.Weapons()
		return (field == "mainHand" and main or off), false
	end
	local function Paint()
		local id, picked = Shown()
		if id and id ~= 0 then
			icon:SetTexture(C_Item.GetItemIconByID(id))
			icon:SetDesaturated(not picked)
			icon:SetAlpha(picked and 1 or 0.5)
		else
			icon:SetTexture(nil)
		end
	end
	local function Take()
		local kind, id = GetCursorInfo()
		if kind == "item" and ns.Number(id) then
			ns.char[field] = id
			ClearCursor()
			Paint()
		end
	end
	b:SetScript("OnReceiveDrag", Take)
	b:SetScript("OnClick", function(_, mouse)
		if mouse == "RightButton" then
			ns.char[field] = 0
			Paint()
		else
			Take()
		end
	end)
	b:SetScript("OnEnter", function(self)
		paint(C.gold)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local id, picked = Shown()
		if id and id ~= 0 then
			GameTooltip:SetItemByID(id)
			if not picked then
				GameTooltip:AddLine(L["What you held before the pole."], 0.6, 0.6, 0.6, true)
			end
		end
		GameTooltip:AddLine(L["Drop a weapon here to pick it. Right-click to clear."], 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		paint(C.border)
		GameTooltip:Hide()
	end)
	b.Refresh = Paint
	Paint()
	return b
end

-- ----------------------------------------------------------------- pages

-- What to say when another addon has taken the fishing key too, or nil.
local function ClashText()
	local key = ns.Fishing.Clash()
	return key and L["Another addon uses %s too. Pick another key here, or change it there."]:format(KeyText(key))
end

-- The line under the key row that warns of a clash. Takes no room while there is none.
local function ClashLine(page)
	local item = page:Text("", 12, Kit.COLORS.gold)
	local Place = item.place
	item.refresh = function()
		item.fs:SetText(ClashText() or "")
	end
	item.place = function(y, width)
		local text = ClashText()
		item.fs:SetShown(text ~= nil)
		return text and Place(y, width) or y
	end
	item.refresh()
end

-- The Fishing page: the key, the lure, and what changes while fishing.
local function BuildFishing(page)
	page:Section(L["The key"])
	page:Row(L["Fishing key"], L["Stand still with a pole: cast. Bobber out: reel in. On the move it does what it always does, so Space still jumps."], KeyButton) -- luacheck: no max line length
	ClashLine(page)
	page:Section(L["Lure"])
	page:Dropdown(L["Lure to put on"], L["When the pole has none, the key puts it on first. The next press casts."],
		ns.Lures.Choices, function()
			return ns.db.lure
		end, function(v)
			ns.db.lure = v
		end)
	page:Section(L["While fishing"], L["put back when you stop"])
	page:Toggle("autoLoot", L["Auto loot"], L["The catch goes straight to your bags."], function()
		ns.Fishing.StopSession()
	end)
	page:Toggle("loudSplash", L["Louder splash"], L["Effects up, music and ambience down, so you hear the bite."],
		function()
			ns.Fishing.StopSession()
		end)
	page:Toggle("openCatch", L["Open clams and crates"], L["The key opens what you fished up before the next cast."],
		function()
			ns.Fishing.RefreshCatch()
		end)
	page:Toggle("bagsFull", L["Warn when my bags are full"], L["A line on screen when you cast with no room left."])
	page:Section(L["Minimap"])
	page:Check(L["Show the minimap button"], nil, function()
		return not ns.db.minimapHide
	end, function(v)
		ns.db.minimapHide = not v
		Settings.UpdateMinimap()
	end)
end

-- The Weapons page: what goes on when attacked, and the pole swap.
local function BuildWeapons(page)
	page:Section(L["When attacked"])
	page:Toggle("rearm", L["Put my weapons on"], L["The moment a fight starts with the pole in hand."])
	page:Toggle("poleBack", L["Pole back on after the fight"], nil, nil, function()
		return ns.db.rearm
	end)
	page:Section(L["Fishing gear"])
	page:Toggle("fishingGear", L["Put my fishing gear on with the pole"],
		L["Soulbound hats, gloves and boots that add Fishing. Yours go back on after."])
	page:Section(L["When I mount"])
	page:Toggle("mountWeapons", L["Weapons on when I mount"],
		L["The fishing key on that mount gets off, puts the pole back on and casts."])
	page:Section(L["My weapons"], L["empty: what you held before the pole"])
	page:Row(L["Main hand"], nil, function(row)
		return WeaponSlot(row, "mainHand")
	end)
	page:Row(L["Off hand"], nil, function(row)
		return WeaponSlot(row, "offHand")
	end)
	page:Buttons({
		{ L["Fishing pole on or off"], 180, function()
			ns.Gear.Swap()
		end },
	})
	page:Text(L["Bind the swap to a key in the game's Key Bindings, under GoFish."])
end

-- The Commands page.
local function BuildHelp(page)
	page:Section(L["Commands"])
	for _, line in ipairs(ns.Help()) do
		page:Text(line)
	end
end

local PAGES = {
	{ group = "GoFish", power = {
		get = function()
			return ns.db.enabled ~= false
		end,
		set = function(on)
			ns.SetEnabled(on)
		end,
	} },
	{ key = "fishing", icon = ns.MEDIA .. "page-bobber",
		label = L["Fishing"], subtitle = L["One key to cast and reel in."], build = BuildFishing },
	{ key = "weapons", icon = ns.MEDIA .. "page-swords",
		label = L["Weapons"], subtitle = L["Your weapons back the moment something attacks."],
		build = BuildWeapons },
	{ key = "help", icon = ns.MEDIA .. "page-commands",
		label = L["Commands"], subtitle = L["Every command."], build = BuildHelp, reset = false },
}

-- ----------------------------------------------------------------- the window

local win -- the kit window, made on first use

-- The window, made on first use.
function Settings.Window()
	if not win then
		win = Kit.NewSettings({
			name = "GoFishSettings",
			boxes = true,
			db = function()
				return ns.db
			end,
			defaults = ns.DEFAULTS,
			onReset = function()
				ns.Fishing.Rebind()
			end,
			header = { texture = ns.MEDIA .. "banner", width = BANNER_W, height = BANNER_H, texWidth = 1024,
				texHeight = 256 },
			pages = PAGES,
			onError = ns.Fault,
			version = Kit.Version(ns.ADDON),
			suite = "GoFish",
		})
		Settings.pages = win.pages -- for tests
	end
	return win
end

-- Opens the window on page key (or the last page shown).
function Settings.Open(key)
	Settings.Window():Open(key)
end

-- True while the window is open.
function Settings.IsShown()
	return win ~= nil and win:IsShown()
end

-- Opens or closes the window.
function Settings.Toggle()
	if Settings.IsShown() then
		win:Close()
	else
		Settings.Open()
	end
end

-- ----------------------------------------------------------------- minimap button

-- The minimap tooltip.
local function FillTooltip(tooltip)
	tooltip:AddLine("GoFish")
	if not ns.db.enabled then
		tooltip:AddLine(L["The fishing key is off."], 0.8, 0.4, 0.4)
	end
	local clash = ClashText()
	if clash then
		tooltip:AddLine(clash, 1, 0.82, 0, true)
	end
	tooltip:AddLine(L["Left-click: settings"], 0.7, 0.7, 0.7)
	tooltip:AddLine(L["Right-click: fishing pole on or off"], 0.7, 0.7, 0.7)
end

-- Left-click opens or closes settings, right-click swaps the pole.
function Settings.Click(button)
	if button == "RightButton" then
		ns.Gear.Swap()
	else
		Settings.Toggle()
	end
end

-- Shows or hides the minimap button per the setting.
function Settings.UpdateMinimap()
	if Settings.minimap then
		Settings.minimap:Update()
	end
end

-- At login: the switcher entry and the minimap button.
function Settings.Setup()
	Kit.RegisterSuite({ key = "GoFish", title = "GoFish", icon = ns.ICON, open = function()
		Settings.Open()
	end, window = function()
		return Settings.Window()
	end })
	Settings.minimap = Kit.NewMinimapButton({
		name = "GoFish",
		icon = ns.ICON,
		db = function()
			return ns.db
		end,
		onClick = Settings.Click,
		tooltip = FillTooltip,
	})
end
