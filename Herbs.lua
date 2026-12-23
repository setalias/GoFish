-- The herb range ring: a circle on the minimap as far out as Find Herbs shows herbs.
-- The game gives addons no way to read that range, so it is a setting (about 100 yards).

local _, ns = ...

local Herbs = {}
ns.Herbs = Herbs

local FIND_HERBS = 2383 -- the tracking spell

-- media/ring.tga is a circle whose line runs through this share of the texture's half width.
local RING_AT = 0.94
local COLOR = { 0.35, 1, 0.35, 0.85 }
local POLL = 0.2 -- seconds between looks at the minimap's zoom (indoors and out differ too)

local ring -- the frame, made the first time it is needed
local tracking = false -- Find Herbs is on, as last read

-- Whether Find Herbs is on: true or false, nil when the game does not say.
function Herbs.ReadTracking()
	local count = C_Minimap and ns.Number(C_Minimap.GetNumTrackingTypes())
	for i = 1, count or 0 do
		local info = ns.Known(C_Minimap.GetTrackingInfo(i))
		if type(info) == "table" and ns.Number(info.spellID) == FIND_HERBS then
			return ns.Known(info.active)
		end
	end
	return nil
end

-- The ring's radius on screen for a minimap `width` wide that shows `view` yards from its middle
-- to its edge. nil when the ring would not fit: then everything on the minimap is in range.
function Herbs.Radius(range, view, width)
	if not (range and view and width) or view <= 0 or range >= view then
		return nil
	end
	return range / view * width / 2
end

-- Sizes the ring to the minimap as it is now.
local function Fit()
	local radius = Herbs.Radius(ns.db.herbRange, ns.Number(C_Minimap.GetViewRadius()),
		ns.Number(Minimap:GetWidth()))
	if radius then
		local size = radius * 2 / RING_AT
		ring:SetSize(size, size)
	end
	ring.line:SetShown(radius ~= nil)
end

local function Build()
	ring = CreateFrame("Frame", "GoFishHerbRing", Minimap)
	ring:SetPoint("CENTER", Minimap, "CENTER")
	ring:EnableMouse(false)
	ring.line = ring:CreateTexture(nil, "ARTWORK")
	ring.line:SetAllPoints()
	ring.line:SetTexture(ns.MEDIA .. "ring")
	ring.line:SetVertexColor(unpack(COLOR))
	local waited = 0
	ring:SetScript("OnUpdate", function(_, elapsed)
		waited = waited + elapsed
		if waited >= POLL then
			waited = 0
			Fit()
		end
	end)
end

-- Shows or hides the ring per the setting, the power button and the tracking.
function Herbs.Update()
	local want = ns.db.enabled and ns.db.herbRing and tracking
	if want and not ring then
		Build()
	end
	if ring then
		ring:SetShown(want)
		if want then
			Fit()
		end
	end
end

-- Reads the tracking again; an unreadable answer keeps the last one.
local function Refresh()
	if not ns.db then
		return
	end
	local on = Herbs.ReadTracking()
	if on ~= nil then
		tracking = on
	end
	Herbs.Update()
end

ns.On("MINIMAP_UPDATE_TRACKING", Refresh)
ns.On("MINIMAP_UPDATE_ZOOM", Refresh)
ns.On("PLAYER_ENTERING_WORLD", Refresh)

Herbs.Setup = Refresh
