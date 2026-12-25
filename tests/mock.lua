-- A small stand-in for the WoW: Forever client, enough to load GoFish and drive it.
-- Tests describe the game in a state table (Mock.DefaultState), call Mock.Login(state), then
-- change the state, fire events and run the poll (Mock.Tick).

local Mock = {}

local frames = {}

-- Stands for a value the game keeps secret.
Mock.SECRET = "<secret>"

local function NewFrame(kind, name)
	local f = { kind = kind, name = name, scripts = {}, events = {}, shown = false, text = "" }
	function f:RegisterEvent(event)
		self.events[event] = true
	end
	function f:UnregisterEvent(event)
		self.events[event] = nil
	end
	function f:SetScript(script, fn)
		self.scripts[script] = fn
		-- As in the game: a key script turns keyboard input on, and keys stop at the frame.
		if fn and (script == "OnKeyDown" or script == "OnKeyUp") then
			self.keyboard = true
		end
	end
	function f:EnableKeyboard(on)
		self.keyboard = on and true or false
	end
	function f:SetPropagateKeyboardInput(on) -- restricted-ok: mock
		self.propagate = on and true or false
	end
	function f:GetScript(script)
		return self.scripts[script]
	end
	-- Anchors, kept so tests can see where a window was placed.
	function f:SetPoint(...)
		local anchors = rawget(self, "anchors") or {}
		anchors[#anchors + 1] = { ... }
		rawset(self, "anchors", anchors)
	end
	function f:ClearAllPoints()
		rawset(self, "anchors", {})
	end
	function f:Show()
		self.shown = true
	end
	function f:Hide()
		self.shown = false
		if self.scripts.OnHide then
			self.scripts.OnHide(self)
		end
	end
	function f:IsShown()
		return self.shown
	end
	function f:SetText(text)
		self.text = text
	end
	function f:GetText()
		return self.text
	end
	function f:SetTitle(title)
		self.title = title
	end
	function f:HighlightText()
		self.highlighted = true
	end
	function f:CreateFontString()
		return NewFrame("FontString")
	end
	function f:CreateTexture()
		return NewFrame("Texture")
	end
	function f:GetStringHeight()
		return 12
	end
	function f:GetWidth()
		return 140
	end
	function f:IsVisible()
		return self.shown
	end
	function f:SetAlpha(a)
		self.alpha = a
	end
	function f:SetShown(on)
		if on then
			self:Show()
		else
			self.shown = false
		end
	end
	function f:SetEnabled(on)
		self.enabled = on and true or false
	end
	function f:IsEnabled()
		return rawget(self, "enabled") ~= false
	end
	function f:SetChecked(v)
		self.checked = v and true or false
	end
	function f:GetChecked()
		return self.checked == true
	end
	setmetatable(f, {
		-- Any game method the mock does not model is a no-op. Refresh and Paint are the kit's own
		-- optional fields on its controls (never game methods), so those stay nil when unset.
		__index = function(_, key)
			if key == "Refresh" or key == "Paint" then
				return nil
			end
			return function() end
		end,
	})
	frames[#frames + 1] = f
	if name then
		_G[name] = f
	end
	return f
end


function Mock.Fire(event, ...)
	for _, f in ipairs(frames) do
		if f.events[event] and f.scripts.OnEvent then
			f.scripts.OnEvent(f, event, ...)
		end
	end
end

-- Runs every OnUpdate script once, as if 0.2 seconds went by.
function Mock.Tick()
	for _, f in ipairs(frames) do
		if f.scripts.OnUpdate then
			f.scripts.OnUpdate(f, 0.2)
		end
	end
end

local timers = {}

-- Runs the waiting C_Timer callbacks (and any they schedule).
function Mock.RunTimers()
	local guard = 0
	while #timers > 0 do
		guard = guard + 1
		assert(guard < 100, "timers keep scheduling timers")
		local batch = timers
		timers = {}
		for _, fn in ipairs(batch) do
			fn()
		end
	end
end

-- Items the tests use: [itemID] = { classID, subclassID, name }.
Mock.ITEMS = {
	[6256] = { 2, 20, "Fishing Pole" },
	[6365] = { 2, 20, "Strong Fishing Pole" },
	[2000] = { 2, 7, "Sword" },
	[2001] = { 4, 6, "Shield" },
	[2002] = { 2, 0, "Axe" },
	[6529] = { 0, 8, "Shiny Bauble" },
	[6530] = { 0, 8, "Nightcrawlers" },
	[6533] = { 0, 8, "Aquadynamic Fish Attractor" },
	[5523] = { 15, 0, "Small Barnacled Clam" },
	[6352] = { 15, 0, "Waterlogged Crate" },
	[19972] = { 4, 1, "Lucky Fishing Hat", "INVTYPE_HEAD", "Equip: Increased Fishing +5." },
	[3000] = { 4, 1, "Plain Hat", "INVTYPE_HEAD" },
	[3001] = { 4, 1, "Unbound Angler's Hat", "INVTYPE_HEAD", "Equip: Increased Fishing +10." },
}

function Mock.DefaultState()
	return {
		combat = false,
		dead = false,
		taxi = false,
		swimming = false,
		falling = false,
		speed = 0,
		class = "SHAMAN",
		channel = nil, -- the spell being channeled
		keysDown = {},
		keys = { SPACE = "JUMP" },
		overrides = {},
		freeSlots = 5,
		equipped = { [16] = 6256, [17] = nil },
		bags = { [2000] = 1, [2001] = 1, [6530] = 5 }, -- [itemID] = count
		enchant = false, -- a lure on the main hand
		cvars = { SoftTargetInteract = "2", SoftTargetInteractArc = "0", SoftTargetInteractRange = "10",
			autoLootDefault = "0", Sound_SFXVolume = "0.5", Sound_MusicVolume = "0.4", Sound_AmbienceVolume = "0.6" },
		cursor = nil, -- an item ID held on the cursor
		lootable = { [5523] = true, [6352] = true }, -- openable items
		unbound = { [3001] = true }, -- items not yet soulbound
		loot = {}, -- item IDs in the open loot window
		now = 0,
	}
end

-- What the key is bound to: Mock.bindings[owner][key] = { kind, target }.
local function Install(state)
	frames, timers = {}, {}
	Mock.chat = {}
	Mock.bindings = {}
	Mock.equips = {}
	_G.issecretvalue = function(v)
		return v == Mock.SECRET
	end
	Mock.errors = {}
	_G.UIErrorsFrame = { AddMessage = function(_, text)
		Mock.errors[#Mock.errors + 1] = text
	end }
	_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text)
		Mock.chat[#Mock.chat + 1] = text
	end }
	_G.CreateFrame = function(kind, name, _, template)
		local f = NewFrame(kind, name)
		f.template = template
		f.attributes = {}
		function f:SetAttribute(k, v)
			self.attributes[k] = v
		end
		function f:GetAttribute(k)
			return self.attributes[k]
		end
		return f
	end
	_G.UIParent = NewFrame("Frame", "UIParent")
	_G.UISpecialFrames = {}
	_G.SlashCmdList = {}
	_G.GameTooltip = NewFrame("GameTooltip", "GameTooltip")
	_G.Minimap = NewFrame("Minimap", "Minimap")
	_G.InCombatLockdown = function()
		return state.combat
	end
	_G.IsControlKeyDown = function() return false end
	_G.IsAltKeyDown = function() return false end
	_G.IsShiftKeyDown = function() return false end
	_G.IsKeyDown = function(key)
		return state.keysDown[key] == true
	end
	_G.GetLocale = function() return "enUS" end
	_G.GetTime = function() return state.now end
	_G.GetNumLootItems = function() return #state.loot end
	_G.GetLootSlotLink = function(i)
		return state.loot[i] and ("|Hitem:" .. state.loot[i] .. "::|h[x]|h") or nil
	end
	_G.ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot)
		return { bag = bag, slot = slot }
	end }
	-- What C_TooltipInfo gives for an item: its one special line, if any.
	local function Tip(id)
		local i = id and Mock.ITEMS[id]
		return { lines = { { leftText = i and i[3] or "" }, i and i[5] and { leftText = i[5] } or nil } }
	end
	_G.C_TooltipInfo = {
		GetInventoryItem = function(_, slot)
			return Tip(state.equipped[slot])
		end,
		GetBagItem = function(bag, slot)
			return Tip(_G.C_Container.GetContainerItemID(bag, slot))
		end,
	}
	_G.C_Timer = { After = function(_, fn)
		timers[#timers + 1] = fn
	end }
	_G.C_AddOns = { GetAddOnMetadata = function() return "@project-version@" end }
	_G.UnitName = function() return "Tester" end
	_G.UnitFullName = function() return "Tester", "Realm" end
	_G.GetRealmName = function() return "Realm" end
	_G.GetNormalizedRealmName = function() return "Realm" end
	_G.UnitClass = function() return "Class", state.class end
	_G.UnitIsDeadOrGhost = function() return state.dead end
	_G.UnitOnTaxi = function() return state.taxi end
	_G.IsSwimming = function() return state.swimming end
	_G.IsMounted = function() return state.mounted == true end
	_G.IsFalling = function() return state.falling end
	_G.GetUnitSpeed = function() return state.speed end
	_G.UnitChannelInfo = function()
		if state.channel then
			return state.channel, nil, nil, nil, nil, false, nil, nil, false, 0, 1
		end
	end
	-- state.keys: the game's Key Bindings; state.overrides: another addon's, on top of ours.
	_G.GetBindingAction = function(key, overrides)
		if overrides then
			local kind, target = Mock.Bound(key)
			local ours = kind == "click" and ("CLICK " .. target .. ":LeftButton") or target
			local over = state.overrides[key] or ours
			if over then
				return over
			end
		end
		return state.keys[key] or ""
	end
	_G.C_Spell = { GetSpellName = function(id)
		return id == 7620 and "Fishing" or nil
	end }
	_G.GetInventoryItemID = function(_, slot)
		return state.equipped[slot]
	end
	_G.GetWeaponEnchantInfo = function()
		return state.enchant
	end
	_G.C_Item = {
		GetItemInfoInstant = function(id)
			local i = Mock.ITEMS[id]
			if not i then
				return nil
			end
			return id, "", "", i[4] or "", 134400, i[1], i[2]
		end,
		GetItemCount = function(id)
			local n = state.bags[id] or 0
			for _, worn in pairs(state.equipped) do
				if worn == id then
					n = n + 1
				end
			end
			return n
		end,
		GetItemNameByID = function(id)
			return Mock.ITEMS[id] and Mock.ITEMS[id][3]
		end,
		GetItemIconByID = function() return 134400 end,
		IsBound = function(where)
			local id = _G.C_Container.GetContainerItemID(where.bag, where.slot)
			return id ~= nil and not state.unbound[id]
		end,
		EquipItemByName = function(id, slot)
			Mock.equips[#Mock.equips + 1] = { id, slot }
			local was = state.equipped[slot]
			state.bags[id] = (state.bags[id] or 1) - 1
			if was then
				state.bags[was] = (state.bags[was] or 0) + 1
			end
			state.equipped[slot] = id
			Mock.Fire("PLAYER_EQUIPMENT_CHANGED", slot, false)
		end,
	}
	_G.C_Container = {
		GetContainerItemInfo = function(bag, slot)
			local id = _G.C_Container.GetContainerItemID(bag, slot)
			return id and { itemID = id, hasLoot = state.lootable[id] == true, isLocked = false } or nil
		end,
		GetContainerNumFreeSlots = function(bag)
			return bag == 0 and state.freeSlots or 0, 0
		end,
		GetContainerNumSlots = function(bag)
			return bag == 0 and 16 or 0
		end,
		GetContainerItemID = function(bag, slot)
			if bag ~= 0 then
				return nil
			end
			local i = 0
			for id, n in pairs(state.bags) do
				if n > 0 then
					i = i + 1
					if i == slot then
						return id
					end
				end
			end
			return nil
		end,
	}
	_G.C_CVar = {
		GetCVar = function(name)
			return state.cvars[name]
		end,
		SetCVar = function(name, value)
			state.cvars[name] = value
		end,
	}
	_G.GetCursorInfo = function()
		if state.cursor then
			return "item", state.cursor
		end
	end
	_G.ClearCursor = function()
		state.cursor = nil
	end
	_G.ClearOverrideBindings = function(owner)
		Mock.bindings[owner] = nil
	end
	_G.SetOverrideBinding = function(owner, _, key, command)
		Mock.bindings[owner] = Mock.bindings[owner] or {}
		Mock.bindings[owner][key] = { "command", command }
	end
	_G.SetOverrideBindingClick = function(owner, _, key, name)
		Mock.bindings[owner] = Mock.bindings[owner] or {}
		Mock.bindings[owner][key] = { "click", name }
	end
	_G.GetBindingText = function(key)
		return key == "SPACE" and "Space" or key
	end
	_G.LibStub = nil
	_G.GoFishDB = state.savedDB
	_G.GoFishCharDB = state.savedChar
end

-- What key is bound to now, by any owner: "click", "command" + target, or nil.
function Mock.Bound(key)
	for _, keys in pairs(Mock.bindings) do
		if keys[key] then
			return keys[key][1], keys[key][2]
		end
	end
	return nil
end

-- The TOC's files, in order.
local function TocFiles(root)
	local files = {}
	for line in io.lines(root .. "GoFish.toc") do
		line = line:gsub("\r", "")
		if line ~= "" and not line:match("^#") then
			files[#files + 1] = line
		end
	end
	return files
end

-- Loads the addon fresh into a new namespace and logs in.
function Mock.Login(state, root)
	root = root or "./"
	Install(state)
	local ns = {}
	for _, file in ipairs(TocFiles(root)) do
		local chunk, err = loadfile(root .. file:gsub("\\", "/"))
		assert(chunk, err)
		chunk("GoFish", ns)
	end
	Mock.Fire("PLAYER_LOGIN")
	Mock.ns = ns
	return ns
end

return Mock
