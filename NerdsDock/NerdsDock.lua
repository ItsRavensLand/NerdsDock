--[[--------------------------------------------------------------------------
	NerdsDock — Unified Obsidian Dock Bar for Council of Nerds Addons
	WotLK 3.3.5a (Interface 30300, Lua 5.1) • Council of Nerds

	Automatically docks RaidRadar, WGAlarm, RaidLockout, RaidReplay, and
	ItemSense pills into ONE pixel-aligned 22px bar with:
	  • Auto-hide in combat (PvE / PvP zero clutter)
	  • Mouseover fade (subtle idle opacity -> 100% on hover)
	  • 1-click collapse into a single tiny 24x22 drawer icon
	  • Right-click quick menu + draggable anywhere (position saved)
--------------------------------------------------------------------------]]

local ND = {}
_G.NerdsDock = ND

local floor, max = math.floor, math.max
local tinsert = table.insert

local FONT_PATH = "Fonts\\FRIZQT__.TTF"
local WHITE_TEX = "Interface\\Buttons\\WHITE8X8"
local BAR_H     = 22
local HANDLE_W  = 26
local IDLE_ALPHA = 0.25

local BACKDROP_1PX = {
	bgFile   = WHITE_TEX,
	edgeFile = WHITE_TEX,
	tile     = false,
	edgeSize = 1,
	insets   = { left = 0, right = 0, top = 0, bottom = 0 },
}

-- Ordered list of known addon pill frames to dock automatically
local DOCK_TARGETS = {
	{ frameName = "RaidRadarToggleBtn",   width = 76, label = "RaidRadar" },
	{ frameName = "WGAlarmPill",          width = 92, label = "WGAlarm" },
	{ frameName = "RaidLockoutToggleBtn", width = 80, label = "RaidLockout" },
	{ frameName = "RaidReplayPill",       width = 82, label = "RaidReplay" },
	{ frameName = "ItemSenseMiniPill",    width = 88, label = "ItemSense" },
}

local dockFrame   = nil
local handleBtn   = nil
local menuFrame   = nil
local dockedSlots = {}  -- { slot, pill, div, target }
local isHovered   = false
local inCombat    = false
local hoverCheckT = 0

local function GetDB()
	if not NerdsDockDB then NerdsDockDB = {} end
	if NerdsDockDB.hideInCombat == nil then NerdsDockDB.hideInCombat = true end
	if NerdsDockDB.mouseoverFade == nil then NerdsDockDB.mouseoverFade = false end
	if NerdsDockDB.collapsed == nil then NerdsDockDB.collapsed = false end
	return NerdsDockDB
end

local function SetBox(f, r, g, b, a, br, bg, bb, ba)
	f:SetBackdrop(BACKDROP_1PX)
	f:SetBackdropColor(r, g, b, a or 0.94)
	f:SetBackdropBorderColor(br or 0.16, bg or 0.17, bb or 0.21, ba or 1)
end

-- Strip standalone borders/backgrounds from docked pills so they blend seamlessly
local function NeutralizePillLook(pill, target)
	if not pill._ndStyled then
		pill._ndStyled = true
		-- Disable independent dragging so clicking never detaches a pill from the dock
		if pill.RegisterForDrag then
			pill:RegisterForDrag()
		end
		if pill.SetMovable then
			pill:SetMovable(false)
		end
		-- Keep pill transparent inside the unified dock (except RaidReplay REC red glow)
		local origBg = pill.SetBackdropColor
		local origBd = pill.SetBackdropBorderColor
		if origBg and origBd then
			pill:SetBackdropColor(0, 0, 0, 0)
			pill:SetBackdropBorderColor(0, 0, 0, 0)
			if target.frameName ~= "RaidReplayPill" then
				pill.SetBackdropColor = function() end
				pill.SetBackdropBorderColor = function() end
			else
				pill.SetBackdropBorderColor = function(self, r, g, b, a)
					-- Only allow bright red border while actively recording
					if r and r > 0.6 and (g or 0) < 0.35 then
						origBd(self, r, g, b, a)
					else
						origBd(self, 0, 0, 0, 0)
					end
				end
				pill.SetBackdropColor = function(self, r, g, b, a)
					if r and r > 0.12 and (g or 0) < 0.08 then
						origBg(self, r, g, b, 0.85)
					else
						origBg(self, 0, 0, 0, 0)
					end
				end
			end
		end
		-- Strip ElvUI template shadows if any
		if pill.shadow then pill.shadow:Hide() end
		if pill.backdrop then pill.backdrop:Hide() end
	end
end

-- Visibility & Alpha Sync (Combat Auto-Hide + Mouseover Fade) -------

local function UpdateVisibility()
	if not dockFrame then return end
	local db = GetDB()

	-- Always keep visible if RaidReplay is actively recording (optional safety)
	local isRec = _G.RaidReplay and _G.RaidReplay.IsRecording and _G.RaidReplay:IsRecording()

	if inCombat and db.hideInCombat and not isRec then
		dockFrame:Hide()
		if menuFrame then menuFrame:Hide() end
		return
	end

	dockFrame:Show()
	if db.mouseoverFade and not isHovered and not (menuFrame and menuFrame:IsShown()) and not isRec then
		dockFrame:SetAlpha(IDLE_ALPHA)
	else
		dockFrame:SetAlpha(1.0)
	end
end

local function CheckHoverState()
	if not dockFrame or not dockFrame:IsShown() then
		isHovered = false
		return
	end
	local over = MouseIsOver(dockFrame)
	if not over and menuFrame and menuFrame:IsShown() and MouseIsOver(menuFrame) then
		over = true
	end
	if over ~= isHovered then
		isHovered = over
		UpdateVisibility()
	end
end

-- Right-Click Quick Settings Menu -----------------------------------

local function RefreshMenu()
	if not menuFrame or not menuFrame:IsShown() then return end
	local db = GetDB()
	menuFrame.btnCombat.val:SetText(db.hideInCombat and "|cff4ade80ON|r" or "|cff71717aOFF|r")
	menuFrame.btnFade.val:SetText(db.mouseoverFade and "|cff4ade80ON|r" or "|cff71717aOFF|r")
	menuFrame.btnCol.val:SetText(db.collapsed and "|cfffacc15YES|r" or "|cff71717aNO|r")
end

local function MakeMenuRow(parent, yOff, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(166, 22)
	b:SetPoint("TOPLEFT", 4, yOff)
	SetBox(b, 0, 0, 0, 0, 0, 0, 0, 0)

	local fs = b:CreateFontString(nil, "OVERLAY")
	fs:SetFont(FONT_PATH, 10, "")
	fs:SetPoint("LEFT", 6, 0)
	fs:SetTextColor(0.88, 0.90, 0.94)
	fs:SetText(label)

	local val = b:CreateFontString(nil, "OVERLAY")
	val:SetFont(FONT_PATH, 9.5, "")
	val:SetPoint("RIGHT", -6, 0)
	b.val = val

	b:SetScript("OnEnter", function(self) self:SetBackdropColor(0.14, 0.15, 0.19, 1) end)
	b:SetScript("OnLeave", function(self) self:SetBackdropColor(0, 0, 0, 0) end)
	b:SetScript("OnClick", onClick)
	return b
end

local function ToggleMenu()
	if not menuFrame then
		local m = CreateFrame("Frame", "NerdsDockMenu", UIParent)
		m:SetSize(174, 104)
		m:SetFrameStrata("DIALOG")
		m:EnableMouse(true)
		SetBox(m, 0.05, 0.05, 0.07, 0.98, 0.22, 0.24, 0.30, 1)
		tinsert(UISpecialFrames, "NerdsDockMenu")

		m.btnCombat = MakeMenuRow(m, -5, "Hide in Combat", function()
			local db = GetDB()
			db.hideInCombat = not db.hideInCombat
			RefreshMenu()
			UpdateVisibility()
		end)
		m.btnFade = MakeMenuRow(m, -29, "Mouseover Fade", function()
			local db = GetDB()
			db.mouseoverFade = not db.mouseoverFade
			RefreshMenu()
			UpdateVisibility()
		end)
		m.btnCol = MakeMenuRow(m, -53, "Collapse Bar", function()
			local db = GetDB()
			db.collapsed = not db.collapsed
			ND:Layout()
			RefreshMenu()
		end)
		MakeMenuRow(m, -77, "Reset Top-Center", function()
			local db = GetDB()
			db.pos = nil
			dockFrame:ClearAllPoints()
			dockFrame:SetPoint("TOP", UIParent, "TOP", 0, -4)
			m:Hide()
		end)

		m:Hide()
		menuFrame = m
	end

	if menuFrame:IsShown() then
		menuFrame:Hide()
	else
		menuFrame:ClearAllPoints()
		menuFrame:SetPoint("TOPLEFT", dockFrame, "BOTTOMLEFT", 0, -4)
		menuFrame:Show()
		RefreshMenu()
	end
	UpdateVisibility()
end

-- Build Dock Bar & Sweep All Addon Pills ----------------------------

local function BuildDock()
	if dockFrame then return dockFrame end
	local f = CreateFrame("Frame", "NerdsDockBar", UIParent)
	f:SetHeight(BAR_H)
	f:SetWidth(HANDLE_W + 4)
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	SetBox(f, 0.047, 0.047, 0.059, 0.94, 0.155, 0.160, 0.195, 1)

	-- Matching 2px class-colored top accent stripe (same design system as all Council addons)
	local stripe = f:CreateTexture(nil, "OVERLAY")
	stripe:SetHeight(1)
	stripe:SetPoint("TOPLEFT", 1, -1)
	stripe:SetPoint("TOPRIGHT", -1, -1)
	stripe:SetTexture(WHITE_TEX)
	local _, cf = UnitClass("player")
	local cc = cf and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cf]
	if cc then
		stripe:SetVertexColor(cc.r, cc.g, cc.b, 0.9)
	else
		stripe:SetVertexColor(0.22, 0.74, 0.97, 0.9)
	end

	local db = GetDB()
	if db.pos then
		f:SetPoint(db.pos.p or "TOP", UIParent, db.pos.rp or "TOP", db.pos.x or 0, db.pos.y or -4)
	else
		f:SetPoint("TOP", UIParent, "TOP", 0, -4)
	end

	-- Left Drawer Handle (Left-Click: Collapse/Expand, Right-Click: Menu, Drag: Move entire dock)
	local h = CreateFrame("Button", nil, f)
	h:SetSize(HANDLE_W, BAR_H - 2)
	h:SetPoint("LEFT", 1, 0)
	h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	h:RegisterForDrag("LeftButton")
	SetBox(h, 0.08, 0.09, 0.12, 1, 0, 0, 0, 0)

	local hFS = h:CreateFontString(nil, "OVERLAY")
	hFS:SetFont(FONT_PATH, 10, "")
	hFS:SetPoint("CENTER", 0, 0)
	hFS:SetText("|cff38bdf8«|r")
	h.fs = hFS

	h:SetScript("OnDragStart", function(self)
		self._drag = true
		f:StartMoving()
	end)
	h:SetScript("OnDragStop", function(self)
		f:StopMovingOrSizing()
		self._drag = false
		local cur = GetDB()
		local p, _, rp, x, y = f:GetPoint()
		cur.pos = { p = p, rp = rp, x = floor(x + 0.5), y = floor(y + 0.5) }
	end)
	h:SetScript("OnClick", function(self, btn)
		if self._drag then return end
		if btn == "RightButton" then
			ToggleMenu()
		else
			local cur = GetDB()
			cur.collapsed = not cur.collapsed
			ND:Layout()
		end
	end)
	h:SetScript("OnEnter", function(self)
		self:SetBackdropColor(0.14, 0.16, 0.21, 1)
		local cur = GetDB()
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine("|cff38bdf8NerdsDock|r", 1, 1, 1)
		GameTooltip:AddDoubleLine("Hide in Combat:", cur.hideInCombat and "|cff4ade80ON|r" or "|cff9ca3afOFF|r", 0.68, 0.7, 0.75, 1, 1, 1)
		GameTooltip:AddDoubleLine("Mouseover Fade:", cur.mouseoverFade and "|cff4ade80ON|r" or "|cff9ca3afOFF|r", 0.68, 0.7, 0.75, 1, 1, 1)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("|cff9ca3afLeft-Click:|r Collapse / Expand", 1, 1, 1)
		GameTooltip:AddLine("|cff9ca3afRight-Click:|r Dock Settings", 1, 1, 1)
		GameTooltip:AddLine("|cff9ca3afDrag:|r Move entire bar", 1, 1, 1)
		GameTooltip:Show()
	end)
	h:SetScript("OnLeave", function(self)
		self:SetBackdropColor(0.08, 0.09, 0.12, 1)
		GameTooltip:Hide()
	end)

	handleBtn = h
	dockFrame = f
	return f
end

function ND:ScanAndDock()
	local f = BuildDock()
	local existing = {}
	for _, entry in ipairs(dockedSlots) do
		existing[entry.target.frameName] = true
	end

	for _, target in ipairs(DOCK_TARGETS) do
		if not existing[target.frameName] then
			local pill = _G[target.frameName]
			if pill then
				local slot = CreateFrame("Frame", nil, f)
				slot:SetSize(target.width, BAR_H - 2)

				local div = f:CreateTexture(nil, "OVERLAY")
				div:SetSize(1, BAR_H - 6)
				div:SetTexture(WHITE_TEX)
				div:SetVertexColor(0.19, 0.20, 0.25, 1)

				NeutralizePillLook(pill, target)
				pill:SetParent(slot)
				pill:ClearAllPoints()
				pill:SetAllPoints(slot)
				pill:SetFrameLevel(slot:GetFrameLevel() + 2)
				pill:Show()

				tinsert(dockedSlots, { slot = slot, pill = pill, div = div, target = target })
			end
		end
	end

	self:Layout()
end

function ND:Layout()
	if not dockFrame then return end
	local db = GetDB()

	if db.collapsed then
		handleBtn.fs:SetText("|cff38bdf8»|r")
		for _, entry in ipairs(dockedSlots) do
			entry.slot:Hide()
			entry.div:Hide()
		end
		dockFrame:SetWidth(HANDLE_W + 2)
		UpdateVisibility()
		return
	end

	handleBtn.fs:SetText("|cff38bdf8«|r")
	local xCursor = HANDLE_W + 1
	for _, entry in ipairs(dockedSlots) do
		-- Place 1px vertical separator
		entry.div:ClearAllPoints()
		entry.div:SetPoint("LEFT", dockFrame, "LEFT", xCursor, 0)
		entry.div:Show()
		xCursor = xCursor + 1

		-- Place slot
		entry.slot:ClearAllPoints()
		entry.slot:SetPoint("LEFT", dockFrame, "LEFT", xCursor, 0)
		entry.slot:Show()

		-- Keep pill pinned cleanly inside its slot (in case an addon reset its point)
		entry.pill:SetParent(entry.slot)
		entry.pill:ClearAllPoints()
		entry.pill:SetAllPoints(entry.slot)

		xCursor = xCursor + entry.target.width
	end
	dockFrame:SetWidth(max(HANDLE_W + 2, xCursor + 1))
	UpdateVisibility()
end

-- Event & Hover Driver ----------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")

local rescanDelay = 0
local rescanCount = 0

ev:SetScript("OnEvent", function(self, event)
	if event == "PLAYER_ENTERING_WORLD" then
		inCombat = InCombatLockdown() and true or false
		ND:ScanAndDock()
		rescanDelay = 0
		rescanCount = 0
		self:SetScript("OnUpdate", function(_, elapsed)
			-- Delayed sweeps (1s, 3s) catch addons that build pills lazily after login
			if rescanCount < 2 then
				rescanDelay = rescanDelay + elapsed
				if rescanDelay >= 1.5 then
					rescanDelay = 0
					rescanCount = rescanCount + 1
					ND:ScanAndDock()
				end
			end
			-- Lightweight 0.12s hover check ONLY when Mouseover Fade is enabled
			local db = GetDB()
			if db.mouseoverFade then
				hoverCheckT = hoverCheckT + elapsed
				if hoverCheckT >= 0.12 then
					hoverCheckT = 0
					CheckHoverState()
				end
			elseif rescanCount >= 2 then
				-- Nothing to poll when mouseover fade is off and initial scans are done!
			end
		end)
	elseif event == "PLAYER_REGEN_DISABLED" then
		inCombat = true
		UpdateVisibility()
	elseif event == "PLAYER_REGEN_ENABLED" then
		inCombat = false
		UpdateVisibility()
	end
end)

SLASH_NERDSDOCK1 = "/dock"
SLASH_NERDSDOCK2 = "/nerdsdock"
SlashCmdList["NERDSDOCK"] = function(msg)
	msg = string.lower((msg or ""):gsub("^%s+", ""):gsub("%s+$", ""))
	local db = GetDB()
	if msg == "combat" then
		db.hideInCombat = not db.hideInCombat
		DEFAULT_CHAT_FRAME:AddMessage("|cff38bdf8[NerdsDock]|r Hide in Combat: " .. (db.hideInCombat and "|cff4ade80ON|r" or "|cfff87171OFF|r"))
		UpdateVisibility()
	elseif msg == "fade" then
		db.mouseoverFade = not db.mouseoverFade
		DEFAULT_CHAT_FRAME:AddMessage("|cff38bdf8[NerdsDock]|r Mouseover Fade: " .. (db.mouseoverFade and "|cff4ade80ON|r" or "|cfff87171OFF|r"))
		UpdateVisibility()
	elseif msg == "reset" then
		db.pos = nil
		db.collapsed = false
		if dockFrame then
			dockFrame:ClearAllPoints()
			dockFrame:SetPoint("TOP", UIParent, "TOP", 0, -4)
		end
		ND:Layout()
	else
		ToggleMenu()
	end
end
