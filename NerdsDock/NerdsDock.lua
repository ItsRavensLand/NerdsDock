--[[--------------------------------------------------------------------------
	NerdsDock — Unified Obsidian Dock Bar for Council of Nerds Addons
	WotLK 3.3.5a (Interface 30300, Lua 5.1) • Council of Nerds

	Features:
	  • Automatically docks RaidRadar, WGAlarm, RaidLockout, RaidReplay, and
	    ItemSense pills into ONE unified obsidian dock bar
	  • Multi-row & vertical layouts: 1 Row, 2 Rows, 3 Rows, or Vertical stack
	  • Display modes: Default, Icon + Text, or compact Icon Only tiles
	  • Full Settings Panel (/dock): reorder buttons (▲/▼), toggle visibility,
	    pick custom WoW 3.3.5a icons (24 presets + SpellID / ItemID / path),
	    adjust bar scale (80%–140%), Combat Auto-Hide, and Mouseover Fade
--------------------------------------------------------------------------]]

local ND = {}
_G.NerdsDock = ND

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local format, lower = string.format, string.lower
local tinsert, tremove = table.insert, table.remove

local function PickHUDFont()
	if _G.ElvUI then
		local E = _G.ElvUI[1]
		if E and E.media and E.media.normFont then return E.media.normFont end
	end
	local probe = UIParent:CreateFontString(nil, "OVERLAY")
	if probe:SetFont("Interface\\AddOns\\ElvUI\\Media\\Fonts\\PTSansNarrow.ttf", 11, "") then
		probe:Hide()
		return "Interface\\AddOns\\ElvUI\\Media\\Fonts\\PTSansNarrow.ttf"
	end
	probe:Hide()
	return "Fonts\\ARIALN.TTF"
end

local FONT_PATH  = PickHUDFont()
local WHITE_TEX  = "Interface\\Buttons\\WHITE8X8"
local HANDLE_W   = 26
local VHANDLE_H  = 18
local IDLE_ALPHA = 0.25

local BACKDROP_1PX = {
	bgFile   = WHITE_TEX,
	edgeFile = WHITE_TEX,
	tile     = false,
	edgeSize = 1,
	insets   = { left = 0, right = 0, top = 0, bottom = 0 },
}

local function GetClassRGB()
	local _, cf = UnitClass("player")
	if cf == "PRIEST" then
		if GetTalentTabInfo then
			local _, _, p1 = GetTalentTabInfo(1)
			local _, _, p2 = GetTalentTabInfo(2)
			local _, _, p3 = GetTalentTabInfo(3)
			if (p3 or 0) > (p1 or 0) and (p3 or 0) > (p2 or 0) then
				return 0.68, 0.42, 0.98
			end
		end
		return 0.96, 0.76, 0.26
	end
	local cc = cf and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cf]
	if cc then return cc.r, cc.g, cc.b end
	return 0.28, 0.74, 0.98
end

local function GetClassHex()
	local r, g, b = GetClassRGB()
	return format("|cff%02x%02x%02x", floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
end

local MEDIA_DIR = "Interface\\AddOns\\NerdsDock\\Media\\"

-- Known addon pill frames to dock automatically (default order)
local DOCK_TARGETS = {
	{ id = "RaidRadar",   frameName = "RaidRadarToggleBtn",   width = 52, label = "RaidRadar",   defaultWord = "RR", defaultIcon = MEDIA_DIR .. "rr.tga", isGlyph = true },
	{ id = "WGAlarm",     frameName = "WGAlarmPill",          width = 60, label = "WGAlarm",     defaultWord = "WA", defaultIcon = MEDIA_DIR .. "wa.tga", isGlyph = true },
	{ id = "RaidLockout", frameName = "RaidLockoutToggleBtn", width = 52, label = "RaidLockout", defaultWord = "RL", defaultIcon = MEDIA_DIR .. "rl.tga", isGlyph = true },
	{ id = "RaidReplay",  frameName = "RaidReplayPill",       width = 58, label = "RaidReplay",  defaultWord = "RP", defaultIcon = MEDIA_DIR .. "rp.tga", isGlyph = true },
	{ id = "ItemSense",   frameName = "ItemSenseMiniPill",    width = 72, label = "ItemSense",   defaultWord = "IS", defaultIcon = MEDIA_DIR .. "is.tga", isGlyph = true, hasNativeIcon = true },
	{ id = "LivePing",    frameName = "LivePingPill",         width = 58, label = "LivePing",    defaultWord = "LP", defaultIcon = MEDIA_DIR .. "lp.tga", isGlyph = true },
	{ id = "Pathfinder",  frameName = "PathfinderPill",       width = 56, label = "Pathfinder",  defaultWord = "PF", defaultIcon = MEDIA_DIR .. "pf.tga", isGlyph = true },
}

local TARGET_BY_ID = {}
for i = 1, #DOCK_TARGETS do
	TARGET_BY_ID[DOCK_TARGETS[i].id] = DOCK_TARGETS[i]
end

-- 24 Verified WotLK 3.3.5a Blizzard Icons (zero green-square risk)
local ICON_PRESETS = {
	"Interface\\Icons\\INV_Misc_Spyglass_03",
	"Interface\\Icons\\INV_Misc_Eye_02",
	"Interface\\Icons\\Spell_Frost_ChainsOfIce",
	"Interface\\Icons\\Spell_Holy_BorrowedTime",
	"Interface\\Icons\\INV_Misc_Map_01",
	"Interface\\Icons\\Achievement_Quests_Completed_08",
	"Interface\\Icons\\INV_Misc_Gear_01",
	"Interface\\Icons\\INV_Misc_Rune_07",
	"Interface\\Icons\\Ability_Warrior_OffensiveStance",
	"Interface\\Icons\\Ability_Warrior_Rampage",
	"Interface\\Icons\\Ability_Paladin_ShieldofVengeance",
	"Interface\\Icons\\Ability_Paladin_ArtofWar",
	"Interface\\Icons\\Ability_Rogue_EnvelopingShadows",
	"Interface\\Icons\\Ability_Druid_Eclipse",
	"Interface\\Icons\\Spell_Fire_Fire",
	"Interface\\Icons\\Spell_Shadow_LastingAfflictions",
	"Interface\\Icons\\Spell_Holy_MagicalSentry",
	"Interface\\Icons\\Spell_Holy_SenseUndead",
	"Interface\\Icons\\INV_Misc_Gem_01",
	"Interface\\Icons\\INV_Scroll_03",
	"Interface\\Icons\\Trade_Mining",
	"Interface\\Icons\\Trade_Blacksmithing",
	"Interface\\Icons\\Trade_Engineering",
	"Interface\\Icons\\Achievement_BG_grab_cap_flagunderXseconds",
}

local dockFrame     = nil
local handleBtn     = nil
local menuFrame     = nil
local settingsFrame = nil
local iconPicker    = nil
local dockedById    = {} -- [id] = { slot, pill, target }
local floatPods     = {} -- [id] = floating Obsidian mini-pod frame
local divPool       = {} -- reusable 1px grid divider textures
local isHovered     = false
local inCombat      = false
local hoverCheckT   = 0

local STYLE_CYCLE = { false, "DEFAULT", "ICON_TEXT", "ICON_ONLY", "WORDS" }
local STYLE_LABELS = {
	DEFAULT   = "Default",
	ICON_TEXT = "Icon+Txt",
	ICON_ONLY = "Icons",
	WORDS     = "Letters",
}

-- SavedVariables & Defaults -----------------------------------------

local function EnsureOrderTable(db)
	if type(db.order) ~= "table" then db.order = {} end
	local seen = {}
	local clean = {}
	for i = 1, #db.order do
		local id = db.order[i]
		if TARGET_BY_ID[id] and not seen[id] then
			seen[id] = true
			tinsert(clean, id)
		end
	end
	for i = 1, #DOCK_TARGETS do
		local id = DOCK_TARGETS[i].id
		if not seen[id] then
			seen[id] = true
			tinsert(clean, id)
		end
	end
	db.order = clean
end

local function GetDB()
	if not NerdsDockDB then NerdsDockDB = {} end
	if NerdsDockDB.hideInCombat == nil then NerdsDockDB.hideInCombat = true end
	if NerdsDockDB.mouseoverFade == nil then NerdsDockDB.mouseoverFade = false end
	if NerdsDockDB.collapsed == nil then NerdsDockDB.collapsed = false end
	if NerdsDockDB.rows == nil then NerdsDockDB.rows = 1 end
	if NerdsDockDB.displayMode == nil then NerdsDockDB.displayMode = "DEFAULT" end
	if NerdsDockDB.scale == nil then NerdsDockDB.scale = 1.0 end
	if type(NerdsDockDB.hidden) ~= "table" then NerdsDockDB.hidden = {} end
	if type(NerdsDockDB.icons) ~= "table" then NerdsDockDB.icons = {} end
	if not NerdsDockDB.glyphPackV1 then
		-- One-time upgrade: clear old Blizzard icon overrides so all 6 new custom vector glyphs appear
		NerdsDockDB.icons = {}
		NerdsDockDB.glyphPackV1 = true
	end
	if type(NerdsDockDB.words) ~= "table" then NerdsDockDB.words = {} end
	if type(NerdsDockDB.floating) ~= "table" then NerdsDockDB.floating = {} end
	if type(NerdsDockDB.floatPos) ~= "table" then NerdsDockDB.floatPos = {} end
	if type(NerdsDockDB.slotStyles) ~= "table" then NerdsDockDB.slotStyles = {} end
	EnsureOrderTable(NerdsDockDB)
	return NerdsDockDB
end

local function GetSlotMode(id, db)
	db = db or GetDB()
	return db.slotStyles[id] or db.displayMode or "DEFAULT"
end

function ND:IsAddonFloating(id)
	local db = GetDB()
	return db.floating[id] and true or false
end

function ND:SetAddonFloating(id, isFloat)
	local db = GetDB()
	db.floating[id] = isFloat and true or nil
	self:Layout()
	if RefreshSettings then RefreshSettings() end
end

function ND:GetAddonStyle(id)
	local db = GetDB()
	return db.slotStyles[id] -- nil means Auto (follow bar)
end

function ND:SetAddonStyle(id, mode)
	local db = GetDB()
	if mode == "AUTO" or mode == false then mode = nil end
	db.slotStyles[id] = mode
	self:Layout()
	if RefreshSettings then RefreshSettings() end
end

-- Helpers (Ultra-Minimal Compact HUD System) ------------------------

local function SetHUDFont(fs, size)
	fs:SetFont(FONT_PATH, size, "")
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 0.85)
end

local function ApplyHUDShell(f, glowH)
	f:SetBackdrop(BACKDROP_1PX)
	f:SetBackdropColor(0.045, 0.048, 0.062, 0.97)
	f:SetBackdropBorderColor(0.14, 0.15, 0.19, 1)

	local grad = f:CreateTexture(nil, "BACKGROUND")
	grad:SetPoint("TOPLEFT", 1, -1)
	grad:SetPoint("BOTTOMRIGHT", -1, 1)
	grad:SetTexture(WHITE_TEX)
	grad:SetGradientAlpha("VERTICAL", 0.032, 0.034, 0.046, 0.95, 0.072, 0.076, 0.098, 0.95)

	local r, g, b = GetClassRGB()
	if glowH and glowH > 0 then
		local glow = f:CreateTexture(nil, "BORDER")
		glow:SetHeight(glowH)
		glow:SetPoint("TOPLEFT", 1, -1)
		glow:SetPoint("TOPRIGHT", -1, -1)
		glow:SetTexture(WHITE_TEX)
		glow:SetGradientAlpha("VERTICAL", r, g, b, 0.0, r, g, b, 0.14)
	end

	local stripe = f:CreateTexture(nil, "OVERLAY")
	stripe:SetHeight(1)
	stripe:SetPoint("TOPLEFT", 1, -1)
	stripe:SetPoint("TOPRIGHT", -1, -1)
	stripe:SetTexture(WHITE_TEX)
	stripe:SetVertexColor(r, g, b, 0.95)
	return stripe
end

local function MakeGhostClose(parent, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(20, 20)
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(b)
	bg:SetTexture(WHITE_TEX)
	bg:SetVertexColor(0.85, 0.22, 0.24, 0)
	local fs = b:CreateFontString(nil, "OVERLAY")
	SetHUDFont(fs, 13)
	fs:SetPoint("CENTER", 0, 0)
	fs:SetText("×")
	fs:SetTextColor(0.55, 0.58, 0.66)
	b:SetScript("OnEnter", function()
		bg:SetVertexColor(0.85, 0.22, 0.24, 0.24)
		fs:SetTextColor(1, 0.55, 0.55)
	end)
	b:SetScript("OnLeave", function()
		bg:SetVertexColor(0.85, 0.22, 0.24, 0)
		fs:SetTextColor(0.55, 0.58, 0.66)
	end)
	b:SetScript("OnClick", onClick)
	return b
end

local function MakeMinimalEdit(parent, w, h, fontSz)
	local eb = CreateFrame("EditBox", nil, parent)
	eb:SetSize(w, h)
	eb:SetAutoFocus(false)
	SetHUDFont(eb, fontSz or 10)
	eb:SetTextInsets(5, 5, 0, 0)
	eb:SetTextColor(0.92, 0.94, 0.98)
	local bg = eb:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(eb)
	bg:SetTexture(WHITE_TEX)
	bg:SetVertexColor(0, 0, 0, 0.36)
	local line = eb:CreateTexture(nil, "OVERLAY")
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT", 0, 0)
	line:SetPoint("BOTTOMRIGHT", 0, 0)
	line:SetTexture(WHITE_TEX)
	line:SetVertexColor(1, 1, 1, 0.14)
	eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	return eb
end

local function ResolveIconTexture(id)
	local db = GetDB()
	local custom = db.icons[id]
	if custom and custom ~= "" then
		return custom, true, false
	end
	local target = TARGET_BY_ID[id]
	if target and target.defaultIcon then
		return target.defaultIcon, false, target.isGlyph == true
	end
	return "Interface\\Icons\\INV_Misc_Gear_01", false, false
end

local function ResolveWordBadge(id)
	local db = GetDB()
	local raw = db.words[id]
	local isCustom = (raw ~= nil and raw ~= "")
	if not isCustom then
		local t = TARGET_BY_ID[id]
		raw = t and t.defaultWord or "ND"
	end
	local clean = string.upper(raw:gsub("%s+", "")):sub(1, 3)
	if clean == "" then clean = "ND" end
	local hex = GetClassHex()
	if #clean >= 2 then
		return hex .. clean:sub(1, 1) .. "|r|cffe8edf5" .. clean:sub(2) .. "|r", clean, isCustom
	end
	return hex .. clean .. "|r", clean, isCustom
end

local function ResolveUserIconInput(raw)
	if not raw then return nil end
	local s = raw:gsub("^%s+", ""):gsub("%s+$", "")
	if s == "" then return nil end
	local num = tonumber(s)
	if num then
		local _, _, spellTex = GetSpellInfo(num)
		if spellTex then return spellTex end
		local itemTex = GetItemIcon and GetItemIcon(num)
		if itemTex then return itemTex end
		return nil
	end
	if not s:find("\\") and not s:find("/") then
		s = "Interface\\Icons\\" .. s
	end
	return s
end

-- Neutralize Standalone Pill Styling --------------------------------

local function NeutralizePillLook(pill, target, slot)
	if not pill._ndStyled then
		pill._ndStyled = true
		if pill.RegisterForDrag then
			pill:RegisterForDrag()
		end
		if pill.SetMovable then
			pill:SetMovable(false)
		end
		if pill.SetScript then
			pill:SetScript("OnDragStart", function(self)
				if self._ndFloatPod then
					self._drag = true
					self._ndFloatPod:StartMoving()
				end
			end)
			pill:SetScript("OnDragStop", function(self)
				if self._ndFloatPod then
					self._ndFloatPod:StopMovingOrSizing()
					self._drag = false
					local cur = GetDB()
					local p, _, rp, x, y = self._ndFloatPod:GetPoint()
					cur.floatPos[target.id] = { p = p, rp = rp, x = floor(x + 0.5), y = floor(y + 0.5) }
				end
			end)
		end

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
		if pill.shadow then pill.shadow:Hide() end
		if pill.backdrop then pill.backdrop:Hide() end

		-- Subtle unified hover highlight + accent stripe on the parent dock slot
		if pill.HookScript then
			pill:HookScript("OnEnter", function()
				if not slot then return end
				local r, g, b = GetClassRGB()
				if slot.hoverBg then
					slot.hoverBg:SetVertexColor(r, g, b, 0.16)
					slot.hoverBg:Show()
				end
				if slot.hoverBar then
					slot.hoverBar:SetVertexColor(r, g, b, 0.95)
					slot.hoverBar:Show()
				end
				if slot.customIcon and slot._isGlyph then
					slot.customIcon:SetVertexColor(r, g, b, 1.0)
				end
			end)
			pill:HookScript("OnLeave", function()
				if not slot then return end
				if slot.hoverBg then slot.hoverBg:Hide() end
				if slot.hoverBar then slot.hoverBar:Hide() end
				if slot.customIcon and slot._isGlyph then
					slot.customIcon:SetVertexColor(0.84, 0.87, 0.93, 0.95)
				end
			end)
		end
	end
end

-- Visibility & Alpha Sync (Combat Auto-Hide + Mouseover Fade) -------

local function UpdateVisibility()
	if not dockFrame then return end
	local db = GetDB()

	local isRec = _G.RaidReplay and _G.RaidReplay.IsRecording and _G.RaidReplay:IsRecording()

	if inCombat and db.hideInCombat and not isRec then
		dockFrame:Hide()
		if menuFrame then menuFrame:Hide() end
		return
	end

	dockFrame:Show()
	local anyPopup = (menuFrame and menuFrame:IsShown()) or (settingsFrame and settingsFrame:IsShown())
	if db.mouseoverFade and not isHovered and not anyPopup and not isRec then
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

-- Grid Divider Pool -------------------------------------------------

local function AcquireDivider(idx)
	local tex = divPool[idx]
	if not tex then
		tex = dockFrame:CreateTexture(nil, "OVERLAY")
		tex:SetTexture(WHITE_TEX)
		tex:SetVertexColor(1, 1, 1, 0.06)
		divPool[idx] = tex
	end
	tex:ClearAllPoints()
	tex:Show()
	return tex
end

local function HideUnusedDividers(fromIdx)
	for i = fromIdx, #divPool do
		divPool[i]:Hide()
	end
end

-- Forward Declarations ----------------------------------------------

local RefreshMenu
local RefreshSettings

-- Minimal HUD Controls ----------------------------------------------

local function MakeSegButton(parent, w, h, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	local fill = b:CreateTexture(nil, "BACKGROUND")
	fill:SetAllPoints(b)
	fill:SetTexture(WHITE_TEX)
	fill:SetVertexColor(1, 1, 1, 0.04)
	b._fill = fill

	local ul = b:CreateTexture(nil, "OVERLAY")
	ul:SetHeight(2)
	ul:SetPoint("BOTTOMLEFT", 2, 0)
	ul:SetPoint("BOTTOMRIGHT", -2, 0)
	ul:SetTexture(WHITE_TEX)
	ul:Hide()
	b._ul = ul

	local fs = b:CreateFontString(nil, "OVERLAY")
	SetHUDFont(fs, 10)
	fs:SetPoint("CENTER", 0, 0)
	fs:SetText(label)
	b.fs = fs
	b._active = false

	b.SetActive = function(self, active)
		self._active = active
		if active then
			local r, g, bC = GetClassRGB()
			self._fill:SetVertexColor(r, g, bC, 0.24)
			self._ul:SetVertexColor(r, g, bC, 1.0)
			self._ul:Show()
			self.fs:SetTextColor(1, 1, 1)
		else
			self._fill:SetVertexColor(1, 1, 1, 0.055)
			self._ul:Hide()
			self.fs:SetTextColor(0.76, 0.80, 0.87)
		end
	end

	b:SetScript("OnEnter", function(self)
		if not self._active then
			self._fill:SetVertexColor(1, 1, 1, 0.10)
			self.fs:SetTextColor(0.95, 0.97, 1)
		end
	end)
	b:SetScript("OnLeave", function(self)
		self:SetActive(self._active)
	end)
	b:SetScript("OnClick", onClick)
	return b
end

local function MakeSwitchPill(parent, w, h, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	local fill = b:CreateTexture(nil, "BACKGROUND")
	fill:SetAllPoints(b)
	fill:SetTexture(WHITE_TEX)
	fill:SetVertexColor(1, 1, 1, 0.04)
	b._fill = fill

	local dot = b:CreateTexture(nil, "OVERLAY")
	dot:SetSize(5, 5)
	dot:SetPoint("LEFT", 7, 0)
	dot:SetTexture(WHITE_TEX)
	b._dot = dot

	local fs = b:CreateFontString(nil, "OVERLAY")
	SetHUDFont(fs, 9.5)
	fs:SetPoint("LEFT", dot, "RIGHT", 5, 0)
	b.fs = fs
	b._on = false

	b.SetOn = function(self, on)
		self._on = on and true or false
		if self._on then
			self._fill:SetVertexColor(0.18, 0.78, 0.44, 0.14)
			self._dot:SetVertexColor(0.28, 0.92, 0.54, 1)
			self.fs:SetTextColor(0.45, 0.95, 0.64)
			self.fs:SetText("ON")
		else
			self._fill:SetVertexColor(1, 1, 1, 0.055)
			self._dot:SetVertexColor(0.55, 0.59, 0.68, 0.9)
			self.fs:SetTextColor(0.70, 0.74, 0.82)
			self.fs:SetText("OFF")
		end
	end

	b:SetScript("OnEnter", function(self)
		if self._on then
			self._fill:SetVertexColor(0.18, 0.78, 0.44, 0.24)
		else
			self._fill:SetVertexColor(1, 1, 1, 0.10)
		end
	end)
	b:SetScript("OnLeave", function(self)
		self:SetOn(self._on)
	end)
	b:SetScript("OnClick", onClick)
	return b
end

local function MakeSmallBtn(parent, w, h, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	local fill = b:CreateTexture(nil, "BACKGROUND")
	fill:SetAllPoints(b)
	fill:SetTexture(WHITE_TEX)
	fill:SetVertexColor(1, 1, 1, 0.055)
	b._fill = fill

	local fs = b:CreateFontString(nil, "OVERLAY")
	SetHUDFont(fs, 10)
	fs:SetPoint("CENTER", 0, 0)
	fs:SetText(label)
	fs:SetTextColor(0.82, 0.85, 0.91)
	b.fs = fs
	b:SetScript("OnEnter", function(self)
		self._fill:SetVertexColor(1, 1, 1, 0.12)
		self.fs:SetTextColor(1, 1, 1)
	end)
	b:SetScript("OnLeave", function(self)
		self._fill:SetVertexColor(1, 1, 1, 0.055)
		self.fs:SetTextColor(0.82, 0.85, 0.91)
	end)
	b:SetScript("OnClick", onClick)
	return b
end

local function MakeSectionTitle(parent, yOff, text)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	SetHUDFont(fs, 9)
	fs:SetPoint("TOPLEFT", 12, yOff)
	fs:SetTextColor(0.46, 0.50, 0.58)
	fs:SetText(text)

	local line = parent:CreateTexture(nil, "OVERLAY")
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", 12, yOff - 12)
	line:SetPoint("TOPRIGHT", -12, yOff - 12)
	line:SetTexture(WHITE_TEX)
	line:SetVertexColor(1, 1, 1, 0.06)
	return fs
end

-- Icon Picker Popup -------------------------------------------------

local function CloseIconPicker()
	if iconPicker then iconPicker:Hide() end
end

local function OpenIconPicker(addonId, anchorBtn)
	if not iconPicker then
		local p = CreateFrame("Frame", "NerdsDockIconPicker", UIParent)
		p:SetSize(228, 276)
		p:SetFrameStrata("FULLSCREEN_DIALOG")
		p:SetToplevel(true)
		p:SetClampedToScreen(true)
		p:EnableMouse(true)
		ApplyHUDShell(p, 28)
		tinsert(UISpecialFrames, "NerdsDockIconPicker")

		local title = p:CreateFontString(nil, "OVERLAY")
		SetHUDFont(title, 11.5)
		title:SetPoint("TOPLEFT", 12, -8)
		title:SetTextColor(0.94, 0.96, 0.99)
		p.title = title

		local closeBtn = MakeGhostClose(p, function() p:Hide() end)
		closeBtn:SetPoint("TOPRIGHT", -5, -4)

		local hSep = p:CreateTexture(nil, "ARTWORK")
		hSep:SetHeight(1)
		hSep:SetPoint("TOPLEFT", 0, -26)
		hSep:SetPoint("TOPRIGHT", 0, -26)
		hSep:SetTexture(WHITE_TEX)
		hSep:SetVertexColor(1, 1, 1, 0.06)

		-- 6 x 4 Preset Icon Grid
		p.cells = {}
		local COLS = 6
		local SZ   = 29
		local GAP  = 6
		for i = 1, #ICON_PRESETS do
			local row = floor((i - 1) / COLS)
			local col = (i - 1) % COLS
			local b = CreateFrame("Button", nil, p)
			b:SetSize(SZ, SZ)
			b:SetPoint("TOPLEFT", 12 + col * (SZ + GAP), -33 - row * (SZ + GAP))

			local bg = b:CreateTexture(nil, "BACKGROUND")
			bg:SetAllPoints(b)
			bg:SetTexture(WHITE_TEX)
			bg:SetVertexColor(1, 1, 1, 0.05)
			b._bg = bg

			local ic = b:CreateTexture(nil, "ARTWORK")
			ic:SetPoint("TOPLEFT", 2, -2)
			ic:SetPoint("BOTTOMRIGHT", -2, 2)
			ic:SetTexture(ICON_PRESETS[i])
			ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			b.iconPath = ICON_PRESETS[i]

			b:SetScript("OnEnter", function(self)
				local r, g, bC = GetClassRGB()
				self._bg:SetVertexColor(r, g, bC, 0.85)
			end)
			b:SetScript("OnLeave", function(self)
				local db = GetDB()
				if p.targetId and db.icons[p.targetId] == self.iconPath then
					local r, g, bC = GetClassRGB()
					self._bg:SetVertexColor(r, g, bC, 0.85)
				else
					self._bg:SetVertexColor(1, 1, 1, 0.05)
				end
			end)
			b:SetScript("OnClick", function(self)
				if not p.targetId then return end
				local db = GetDB()
				db.icons[p.targetId] = self.iconPath
				ND:Layout()
				if RefreshSettings then RefreshSettings() end
				p:Hide()
			end)
			p.cells[i] = b
		end

		-- Custom SpellID / ItemID / Icon name input row
		local lbl = p:CreateFontString(nil, "OVERLAY")
		SetHUDFont(lbl, 9)
		lbl:SetPoint("TOPLEFT", 12, -174)
		lbl:SetTextColor(0.48, 0.52, 0.60)
		lbl:SetText("SPELL ID / ITEM ID / ICON")

		local eb = MakeMinimalEdit(p, 146, 20, 10)
		eb:SetPoint("TOPLEFT", 12, -188)
		p.editBox = eb

		local function ApplyCustom()
			if not p.targetId then return end
			local resolved = ResolveUserIconInput(eb:GetText())
			if resolved then
				local db = GetDB()
				db.icons[p.targetId] = resolved
				ND:Layout()
				if RefreshSettings then RefreshSettings() end
				p:Hide()
			else
				DEFAULT_CHAT_FRAME:AddMessage("|cff38bdf8[NerdsDock]|r Could not resolve SpellID/ItemID/icon name.")
			end
		end
		local applyBtn = MakeSmallBtn(p, 52, 20, "Apply", ApplyCustom)
		applyBtn:SetPoint("LEFT", eb, "RIGHT", 6, 0)
		eb:SetScript("OnEnterPressed", function(self)
			self:ClearFocus()
			ApplyCustom()
		end)

		-- Word Icon input row (e.g. RR, WA, RL, RP, IS — 1st letter blue, 2nd white)
		local wLbl = p:CreateFontString(nil, "OVERLAY")
		SetHUDFont(wLbl, 9)
		wLbl:SetPoint("TOPLEFT", 12, -214)
		wLbl:SetTextColor(0.48, 0.52, 0.60)
		wLbl:SetText("WORD BADGE (1-3 LETTERS)")

		local web = MakeMinimalEdit(p, 74, 20, 10)
		web:SetPoint("TOPLEFT", 12, -228)
		web:SetMaxLetters(3)
		p.wordBox = web

		local function ApplyWord()
			if not p.targetId then return end
			local txt = (web:GetText() or ""):gsub("%s+", "")
			local db = GetDB()
			if txt ~= "" then
				db.words[p.targetId] = string.upper(txt:sub(1, 3))
			else
				db.words[p.targetId] = nil
			end
			db.displayMode = "WORDS"
			ND:Layout()
			if RefreshSettings then RefreshSettings() end
			p:Hide()
		end
		local wApply = MakeSmallBtn(p, 58, 20, "Use Word", ApplyWord)
		wApply:SetPoint("LEFT", web, "RIGHT", 6, 0)
		web:SetScript("OnEnterPressed", function(self)
			self:ClearFocus()
			ApplyWord()
		end)

		local defBtn = MakeSmallBtn(p, 60, 20, "Reset", function()
			if not p.targetId then return end
			local db = GetDB()
			db.icons[p.targetId] = nil
			db.words[p.targetId] = nil
			ND:Layout()
			if RefreshSettings then RefreshSettings() end
			p:Hide()
		end)
		defBtn:SetPoint("LEFT", wApply, "RIGHT", 6, 0)

		p:Hide()
		iconPicker = p
	end

	-- Toggle off if clicking the same addon's icon button again
	if iconPicker:IsShown() and iconPicker.targetId == addonId then
		iconPicker:Hide()
		return
	end

	iconPicker.targetId = addonId
	local t = TARGET_BY_ID[addonId]
	iconPicker.title:SetText("Icon · " .. (t and t.label or addonId))

	local db = GetDB()
	local cur = db.icons[addonId] or ""
	iconPicker.editBox:SetText(cur:gsub("^Interface\\Icons\\", ""))
	local _, curWord = ResolveWordBadge(addonId)
	iconPicker.wordBox:SetText(curWord)
	local r, g, bC = GetClassRGB()
	for i = 1, #iconPicker.cells do
		local c = iconPicker.cells[i]
		if cur ~= "" and c.iconPath == cur then
			c._bg:SetVertexColor(r, g, bC, 0.85)
		else
			c._bg:SetVertexColor(1, 1, 1, 0.05)
		end
	end

	iconPicker:ClearAllPoints()
	if settingsFrame and settingsFrame:IsShown() then
		local uiW = UIParent:GetWidth() or 1280
		local rightEdge = (settingsFrame:GetRight() or 0) * (settingsFrame:GetEffectiveScale() / UIParent:GetEffectiveScale())
		if rightEdge + 236 > uiW then
			iconPicker:SetPoint("TOPRIGHT", settingsFrame, "TOPLEFT", -6, 0)
		else
			iconPicker:SetPoint("TOPLEFT", settingsFrame, "TOPRIGHT", 6, 0)
		end
	elseif anchorBtn then
		iconPicker:SetPoint("TOPLEFT", anchorBtn, "TOPRIGHT", 8, 0)
	else
		iconPicker:SetPoint("CENTER", UIParent, "CENTER", 180, 0)
	end
	iconPicker:Show()
	iconPicker:Raise()
end

RefreshSettings = function()
	if not settingsFrame or not settingsFrame:IsShown() then return end
	local db = GetDB()

	-- Row layout buttons
	settingsFrame.rowBtns[1]:SetActive(db.rows == 1)
	settingsFrame.rowBtns[2]:SetActive(db.rows == 2)
	settingsFrame.rowBtns[3]:SetActive(db.rows == 3)
	settingsFrame.rowBtns[4]:SetActive(db.rows == "VERTICAL")

	-- Display style buttons
	settingsFrame.modeBtns[1]:SetActive(db.displayMode == "DEFAULT")
	settingsFrame.modeBtns[2]:SetActive(db.displayMode == "ICON_TEXT")
	settingsFrame.modeBtns[3]:SetActive(db.displayMode == "ICON_ONLY")
	settingsFrame.modeBtns[4]:SetActive(db.displayMode == "WORDS")

	-- Scale & toggles
	settingsFrame.scaleVal:SetText(format("%d%%", floor((db.scale or 1) * 100 + 0.5)))
	settingsFrame.swCombat:SetOn(db.hideInCombat)
	settingsFrame.swFade:SetOn(db.mouseoverFade)

	-- Show ONLY loaded/docked addons in exact user order & dynamically fit window height
	local loadedOrder = {}
	for k = 1, #db.order do
		local id = db.order[k]
		if id and TARGET_BY_ID[id] and dockedById[id] then
			tinsert(loadedOrder, { id = id, orderIdx = k })
		end
	end

	local count = #loadedOrder
	if settingsFrame.emptySlotsFS then
		if count == 0 then settingsFrame.emptySlotsFS:Show() else settingsFrame.emptySlotsFS:Hide() end
	end

	for idx = 1, #settingsFrame.slotRows do
		local rowUI = settingsFrame.slotRows[idx]
		local item = loadedOrder[idx]
		if item then
			local id = item.id
			local t = TARGET_BY_ID[id]
			rowUI.addonId = id
			rowUI.orderIdx = item.orderIdx
			rowUI.prevOrderIdx = loadedOrder[idx - 1] and loadedOrder[idx - 1].orderIdx or nil
			rowUI.nextOrderIdx = loadedOrder[idx + 1] and loadedOrder[idx + 1].orderIdx or nil

			local isVisible = not db.hidden[id]
			local isFloat   = db.floating[id] and true or false
			local customSty = db.slotStyles[id]
			local effMode   = customSty or db.displayMode or "DEFAULT"
			local tex, isCustomIcon, isGlyph = ResolveIconTexture(id)
			local coloredWord = ResolveWordBadge(id)

			rowUI.idxFS:SetText(tostring(idx))
			if effMode == "WORDS" then
				rowUI.iconTex:Hide()
				rowUI.wordFS:SetText(coloredWord)
				rowUI.wordFS:Show()
			else
				rowUI.wordFS:Hide()
				rowUI.iconTex:SetTexture(tex)
				if isGlyph then
					rowUI.iconTex:SetTexCoord(0, 1, 0, 1)
					rowUI.iconTex:SetVertexColor(0.86, 0.89, 0.95, 0.95)
				else
					rowUI.iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
					rowUI.iconTex:SetVertexColor(1, 1, 1, 1)
				end
				rowUI.iconTex:Show()
			end
			rowUI.nameFS:SetText(t.label)
			rowUI.nameFS:SetTextColor(isVisible and 0.92 or 0.48, isVisible and 0.94 or 0.50, isVisible and 0.97 or 0.55)

			-- Per-addon Style button
			if customSty then
				rowUI.styleBtn:SetTag(STYLE_LABELS[customSty] or customSty, true)
			else
				rowUI.styleBtn:SetTag("Auto", false)
			end

			-- Per-addon Dock / Float button
			rowUI.floatBtn:SetTag(isFloat and "Float" or "Dock", isFloat)

			rowUI.visSwitch:SetOn(isVisible)
			rowUI.upBtn:SetAlpha(idx == 1 and 0.35 or 1.0)
			rowUI.downBtn:SetAlpha(idx == count and 0.35 or 1.0)
			rowUI:Show()
		else
			rowUI.addonId = nil
			rowUI:Hide()
		end
	end

	settingsFrame:SetHeight(184 + max(1, count) * 30 + 44)
end

local function MakeTagBtn(parent, w, h, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local fill = b:CreateTexture(nil, "BACKGROUND")
	fill:SetAllPoints(b)
	fill:SetTexture(WHITE_TEX)
	fill:SetVertexColor(1, 1, 1, 0.05)
	b._fill = fill

	local ul = b:CreateTexture(nil, "OVERLAY")
	ul:SetHeight(1)
	ul:SetPoint("BOTTOMLEFT", 2, 0)
	ul:SetPoint("BOTTOMRIGHT", -2, 0)
	ul:SetTexture(WHITE_TEX)
	ul:Hide()
	b._ul = ul

	local fs = b:CreateFontString(nil, "OVERLAY")
	SetHUDFont(fs, 9.5)
	fs:SetPoint("CENTER", 0, 0)
	b.fs = fs

	function b:SetTag(text, active)
		self._active = active
		self.fs:SetText(text)
		local r, g, bc = GetClassRGB()
		if active then
			self._fill:SetVertexColor(r, g, bc, 0.24)
			self.fs:SetTextColor(1, 1, 1)
			self._ul:SetVertexColor(r, g, bc, 0.95)
			self._ul:Show()
		else
			self._fill:SetVertexColor(1, 1, 1, 0.05)
			self.fs:SetTextColor(0.64, 0.68, 0.76)
			self._ul:Hide()
		end
	end

	b:SetScript("OnEnter", function(self)
		if self._active then
			local r, g, bc = GetClassRGB()
			self._fill:SetVertexColor(r, g, bc, 0.34)
		else
			self._fill:SetVertexColor(1, 1, 1, 0.11)
			self.fs:SetTextColor(0.92, 0.94, 0.98)
		end
		if self._ttTitle then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(self._ttTitle, 1, 1, 1)
			if self._ttDesc then GameTooltip:AddLine(self._ttDesc, 0.7, 0.74, 0.80, true) end
			GameTooltip:Show()
		end
	end)
	b:SetScript("OnLeave", function(self)
		self:SetTag(self.fs:GetText() or "", self._active)
		GameTooltip:Hide()
	end)
	b:SetScript("OnClick", onClick)
	return b
end

local function BuildSettingsFrame()
	if settingsFrame then return settingsFrame end
	local f = CreateFrame("Frame", "NerdsDockSettings", UIParent)
	f:SetSize(412, 408)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	ApplyHUDShell(f, 34)
	tinsert(UISpecialFrames, "NerdsDockSettings")

	f:SetScript("OnHide", function()
		CloseIconPicker()
		UpdateVisibility()
	end)

	-- Borderless Header
	local title = f:CreateFontString(nil, "OVERLAY")
	SetHUDFont(title, 13.5)
	title:SetPoint("TOPLEFT", 12, -8)
	title:SetTextColor(0.96, 0.97, 0.99)
	title:SetText("NerdsDock")

	local sub = f:CreateFontString(nil, "OVERLAY")
	SetHUDFont(sub, 10)
	sub:SetPoint("LEFT", title, "RIGHT", 6, -1)
	sub:SetTextColor(0.48, 0.52, 0.60)
	sub:SetText("Layout, Float & Icons")

	local closeBtn = MakeGhostClose(f, function() f:Hide() end)
	closeBtn:SetPoint("TOPRIGHT", -6, -5)

	local hLine = f:CreateTexture(nil, "ARTWORK")
	hLine:SetHeight(1)
	hLine:SetPoint("TOPLEFT", 0, -29)
	hLine:SetPoint("TOPRIGHT", 0, -29)
	hLine:SetTexture(WHITE_TEX)
	hLine:SetVertexColor(1, 1, 1, 0.06)

	-- SECTION 1: LAYOUT
	MakeSectionTitle(f, -37, "GLOBAL LAYOUT")

	local rowLbl = f:CreateFontString(nil, "OVERLAY")
	SetHUDFont(rowLbl, 10.5)
	rowLbl:SetPoint("TOPLEFT", 12, -59)
	rowLbl:SetTextColor(0.74, 0.78, 0.85)
	rowLbl:SetText("Rows")

	local rowOpts = {
		{ val = 1,          lbl = "1 Row" },
		{ val = 2,          lbl = "2 Rows" },
		{ val = 3,          lbl = "3 Rows" },
		{ val = "VERTICAL", lbl = "Vertical" },
	}
	f.rowBtns = {}
	for i = 1, #rowOpts do
		local opt = rowOpts[i]
		local b = MakeSegButton(f, 74, 21, opt.lbl, function()
			local db = GetDB()
			db.rows = opt.val
			ND:Layout()
			RefreshSettings()
		end)
		b:SetPoint("TOPLEFT", 90 + (i - 1) * 78, -54)
		f.rowBtns[i] = b
	end

	local modeLbl = f:CreateFontString(nil, "OVERLAY")
	SetHUDFont(modeLbl, 10.5)
	modeLbl:SetPoint("TOPLEFT", 12, -85)
	modeLbl:SetTextColor(0.74, 0.78, 0.85)
	modeLbl:SetText("Style")

	local modeOpts = {
		{ val = "DEFAULT",   lbl = "Default" },
		{ val = "ICON_TEXT", lbl = "Icon+Txt" },
		{ val = "ICON_ONLY", lbl = "Icons" },
		{ val = "WORDS",     lbl = "Letters" },
	}
	f.modeBtns = {}
	for i = 1, #modeOpts do
		local opt = modeOpts[i]
		local b = MakeSegButton(f, 74, 21, opt.lbl, function()
			local db = GetDB()
			db.displayMode = opt.val
			ND:Layout()
			RefreshSettings()
		end)
		b:SetPoint("TOPLEFT", 90 + (i - 1) * 78, -80)
		f.modeBtns[i] = b
	end

	-- Scale + Combat + Fade compact strip
	local scLbl = f:CreateFontString(nil, "OVERLAY")
	SetHUDFont(scLbl, 10.5)
	scLbl:SetPoint("TOPLEFT", 12, -112)
	scLbl:SetTextColor(0.74, 0.78, 0.85)
	scLbl:SetText("Scale")

	local scMinus = MakeSmallBtn(f, 22, 20, "-", function()
		local db = GetDB()
		db.scale = max(0.75, floor((db.scale - 0.05) * 100 + 0.5) / 100)
		ND:Layout()
		RefreshSettings()
	end)
	scMinus:SetPoint("TOPLEFT", 90, -108)

	local scVal = f:CreateFontString(nil, "OVERLAY")
	SetHUDFont(scVal, 10.5)
	scVal:SetPoint("LEFT", scMinus, "RIGHT", 4, 0)
	scVal:SetWidth(38)
	scVal:SetJustifyH("CENTER")
	scVal:SetTextColor(0.94, 0.96, 0.99)
	f.scaleVal = scVal

	local scPlus = MakeSmallBtn(f, 22, 20, "+", function()
		local db = GetDB()
		db.scale = min(1.40, floor((db.scale + 0.05) * 100 + 0.5) / 100)
		ND:Layout()
		RefreshSettings()
	end)
	scPlus:SetPoint("LEFT", scVal, "RIGHT", 4, 0)

	local cLbl = f:CreateFontString(nil, "OVERLAY")
	SetHUDFont(cLbl, 10)
	cLbl:SetPoint("TOPLEFT", 12, -140)
	cLbl:SetTextColor(0.70, 0.74, 0.82)
	cLbl:SetText("Hide Combat")

	f.swCombat = MakeSwitchPill(f, 44, 19, function()
		local db = GetDB()
		db.hideInCombat = not db.hideInCombat
		UpdateVisibility()
		RefreshSettings()
		if RefreshMenu then RefreshMenu() end
	end)
	f.swCombat:SetPoint("TOPLEFT", 104, -136)

	local fLbl = f:CreateFontString(nil, "OVERLAY")
	SetHUDFont(fLbl, 10)
	fLbl:SetPoint("TOPLEFT", 214, -140)
	fLbl:SetTextColor(0.70, 0.74, 0.82)
	fLbl:SetText("Mouseover Fade")

	f.swFade = MakeSwitchPill(f, 44, 19, function()
		local db = GetDB()
		db.mouseoverFade = not db.mouseoverFade
		UpdateVisibility()
		RefreshSettings()
		if RefreshMenu then RefreshMenu() end
	end)
	f.swFade:SetPoint("TOPRIGHT", -12, -136)

	-- SECTION 2: BUTTONS, PER-ADDON STYLE, FLOAT & ORDER
	MakeSectionTitle(f, -166, "SLOTS  ·  PER-ADDON STYLE & FLOAT (DRAG ANYWHERE)")

	local emptyFS = f:CreateFontString(nil, "OVERLAY")
	SetHUDFont(emptyFS, 10)
	emptyFS:SetPoint("TOP", f, "TOP", 0, -193)
	emptyFS:SetTextColor(0.55, 0.58, 0.66)
	emptyFS:SetText("No Council of Nerds addons currently loaded.")
	emptyFS:Hide()
	f.emptySlotsFS = emptyFS

	f.slotRows = {}
	for i = 1, #DOCK_TARGETS do
		local row = CreateFrame("Frame", nil, f)
		row:SetSize(388, 29)
		row:SetPoint("TOPLEFT", 12, -184 - (i - 1) * 30)

		local rBg = row:CreateTexture(nil, "BACKGROUND")
		rBg:SetAllPoints(row)
		rBg:SetTexture(WHITE_TEX)
		rBg:SetVertexColor(1, 1, 1, (i % 2 == 0) and 0.024 or 0.008)

		local rSep = row:CreateTexture(nil, "BORDER")
		rSep:SetHeight(1)
		rSep:SetPoint("BOTTOMLEFT", 0, 0)
		rSep:SetPoint("BOTTOMRIGHT", 0, 0)
		rSep:SetTexture(WHITE_TEX)
		rSep:SetVertexColor(1, 1, 1, 0.04)

		local idxFS = row:CreateFontString(nil, "OVERLAY")
		SetHUDFont(idxFS, 9.5)
		idxFS:SetPoint("LEFT", 6, 0)
		idxFS:SetWidth(14)
		idxFS:SetTextColor(0.44, 0.48, 0.56)
		row.idxFS = idxFS

		-- Borderless Clickable Icon Tile (opens Icon Picker)
		local icBtn = CreateFrame("Button", nil, row)
		icBtn:SetSize(22, 22)
		icBtn:SetPoint("LEFT", 22, 0)
		local icBg = icBtn:CreateTexture(nil, "BACKGROUND")
		icBg:SetAllPoints(icBtn)
		icBg:SetTexture(WHITE_TEX)
		icBg:SetVertexColor(1, 1, 1, 0.06)
		local icTex = icBtn:CreateTexture(nil, "ARTWORK")
		icTex:SetPoint("TOPLEFT", 2, -2)
		icTex:SetPoint("BOTTOMRIGHT", -2, 2)
		icTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		row.iconTex = icTex

		local icWord = icBtn:CreateFontString(nil, "OVERLAY")
		SetHUDFont(icWord, 10)
		icWord:SetPoint("CENTER", 0, 0)
		icWord:Hide()
		row.wordFS = icWord

		icBtn:SetScript("OnEnter", function(self)
			local r, g, bC = GetClassRGB()
			icBg:SetVertexColor(r, g, bC, 0.55)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine("Change Icon / Word", 1, 1, 1)
			GameTooltip:AddLine("Pick a preset, SpellID, ItemID, or custom letters", 0.7, 0.72, 0.78)
			GameTooltip:Show()
		end)
		icBtn:SetScript("OnLeave", function()
			icBg:SetVertexColor(1, 1, 1, 0.06)
			GameTooltip:Hide()
		end)
		icBtn:SetScript("OnClick", function(self)
			if row.addonId then
				OpenIconPicker(row.addonId, self)
			end
		end)

		local nameFS = row:CreateFontString(nil, "OVERLAY")
		SetHUDFont(nameFS, 11)
		nameFS:SetPoint("LEFT", icBtn, "RIGHT", 8, 0)
		row.nameFS = nameFS

		-- Per-Addon Style Override Button (Auto -> Default -> Icon+Txt -> Icons -> Letters)
		local styleBtn = MakeTagBtn(row, 58, 19, function(_, btn)
			if not row.addonId then return end
			local db = GetDB()
			if btn == "RightButton" then
				db.slotStyles[row.addonId] = nil
			else
				local cur = db.slotStyles[row.addonId] or false
				local nextVal = false
				for idx = 1, #STYLE_CYCLE do
					if STYLE_CYCLE[idx] == cur then
						nextVal = STYLE_CYCLE[(idx % #STYLE_CYCLE) + 1]
						break
					end
				end
				db.slotStyles[row.addonId] = nextVal or nil
			end
			ND:Layout()
			RefreshSettings()
		end)
		styleBtn._ttTitle = "Per-Addon Style"
		styleBtn._ttDesc = "Left-Click: cycle (Auto / Default / Icon+Txt / Icons / Letters)\nRight-Click: reset to Auto (follow bar)"
		styleBtn:SetPoint("RIGHT", -144, 0)
		row.styleBtn = styleBtn

		-- Per-Addon Dock / Float Toggle (detach to drag anywhere on screen)
		local floatBtn = MakeTagBtn(row, 44, 19, function()
			if not row.addonId then return end
			local db = GetDB()
			db.floating[row.addonId] = not db.floating[row.addonId] and true or nil
			ND:Layout()
			RefreshSettings()
		end)
		floatBtn._ttTitle = "Dock / Float"
		floatBtn._ttDesc = "Float detaches just this addon into its own draggable pill so you can place it anywhere on your screen."
		floatBtn:SetPoint("RIGHT", -97, 0)
		row.floatBtn = floatBtn

		-- Show / Hide Switch
		local visSw = MakeSwitchPill(row, 40, 19, function()
			if not row.addonId then return end
			local db = GetDB()
			db.hidden[row.addonId] = not db.hidden[row.addonId]
			ND:Layout()
			RefreshSettings()
		end)
		visSw:SetPoint("RIGHT", -53, 0)
		row.visSwitch = visSw

		-- Move Up (swaps with previous loaded addon in db.order)
		local upBtn = MakeSmallBtn(row, 22, 19, "Up", function()
			local db = GetDB()
			if row.orderIdx and row.prevOrderIdx and db.order[row.orderIdx] and db.order[row.prevOrderIdx] then
				db.order[row.orderIdx], db.order[row.prevOrderIdx] = db.order[row.prevOrderIdx], db.order[row.orderIdx]
				ND:Layout()
				RefreshSettings()
			end
		end)
		upBtn:SetPoint("RIGHT", -28, 0)
		row.upBtn = upBtn

		-- Move Down (swaps with next loaded addon in db.order)
		local dnBtn = MakeSmallBtn(row, 22, 19, "Dn", function()
			local db = GetDB()
			if row.orderIdx and row.nextOrderIdx and db.order[row.orderIdx] and db.order[row.nextOrderIdx] then
				db.order[row.orderIdx], db.order[row.nextOrderIdx] = db.order[row.nextOrderIdx], db.order[row.orderIdx]
				ND:Layout()
				RefreshSettings()
			end
		end)
		dnBtn:SetPoint("RIGHT", -3, 0)
		row.downBtn = dnBtn

		f.slotRows[i] = row
	end

	-- Minimal Footer Strip
	local fSep = f:CreateTexture(nil, "ARTWORK")
	fSep:SetHeight(1)
	fSep:SetPoint("BOTTOMLEFT", 0, 34)
	fSep:SetPoint("BOTTOMRIGHT", 0, 34)
	fSep:SetTexture(WHITE_TEX)
	fSep:SetVertexColor(1, 1, 1, 0.06)

	local rstLayout = MakeSmallBtn(f, 108, 20, "Reset All", function()
		local db = GetDB()
		db.order = nil
		db.hidden = {}
		db.icons = {}
		db.words = {}
		db.floating = {}
		db.floatPos = {}
		db.slotStyles = {}
		db.rows = 1
		db.displayMode = "DEFAULT"
		db.scale = 1.0
		EnsureOrderTable(db)
		CloseIconPicker()
		ND:Layout()
		RefreshSettings()
	end)
	rstLayout:SetPoint("BOTTOMLEFT", 12, 7)

	local rstPos = MakeSmallBtn(f, 88, 20, "Reset Pos", function()
		local db = GetDB()
		db.pos = nil
		db.floatPos = {}
		db.collapsed = false
		if dockFrame then
			dockFrame:ClearAllPoints()
			dockFrame:SetPoint("TOP", UIParent, "TOP", 0, -4)
		end
		for _, pod in pairs(floatPods) do
			pod:ClearAllPoints()
			pod:SetPoint("TOP", UIParent, "TOP", 0, -68)
		end
		ND:Layout()
	end)
	rstPos:SetPoint("LEFT", rstLayout, "RIGHT", 6, 0)

	local doneBtn = MakeSmallBtn(f, 68, 20, "Close", function()
		f:Hide()
	end)
	doneBtn:SetPoint("BOTTOMRIGHT", -12, 7)

	f:Hide()
	settingsFrame = f
	return f
end

function ND:ToggleSettings()
	local f = BuildSettingsFrame()
	if f:IsShown() then
		f:Hide()
	else
		if menuFrame then menuFrame:Hide() end
		f:Show()
		f:Raise()
		RefreshSettings()
		UpdateVisibility()
	end
end

-- Right-Click Quick Settings Menu -----------------------------------

RefreshMenu = function()
	if not menuFrame or not menuFrame:IsShown() then return end
	local db = GetDB()
	local rLbl = (db.rows == "VERTICAL") and "Vert" or (tostring(db.rows) .. "R")
	menuFrame.btnSettings.val:SetText("|cff38bdf8" .. rLbl .. "|r")
	menuFrame.btnCombat.val:SetText(db.hideInCombat and "|cff4ade80ON|r" or "|cff71717aOFF|r")
	menuFrame.btnFade.val:SetText(db.mouseoverFade and "|cff4ade80ON|r" or "|cff71717aOFF|r")
	menuFrame.btnCol.val:SetText(db.collapsed and "|cfffacc15YES|r" or "|cff71717aNO|r")
end

local function MakeMenuRow(parent, yOff, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(166, 22)
	b:SetPoint("TOPLEFT", 4, yOff)

	local fill = b:CreateTexture(nil, "BACKGROUND")
	fill:SetAllPoints(b)
	fill:SetTexture(WHITE_TEX)
	fill:SetVertexColor(1, 1, 1, 0)

	local fs = b:CreateFontString(nil, "OVERLAY")
	SetHUDFont(fs, 10.5)
	fs:SetPoint("LEFT", 6, 0)
	fs:SetTextColor(0.86, 0.89, 0.94)
	fs:SetText(label)

	local val = b:CreateFontString(nil, "OVERLAY")
	SetHUDFont(val, 10)
	val:SetPoint("RIGHT", -6, 0)
	b.val = val

	b:SetScript("OnEnter", function() fill:SetVertexColor(1, 1, 1, 0.09); fs:SetTextColor(1, 1, 1) end)
	b:SetScript("OnLeave", function() fill:SetVertexColor(1, 1, 1, 0); fs:SetTextColor(0.86, 0.89, 0.94) end)
	b:SetScript("OnClick", onClick)
	return b
end

local function ToggleMenu()
	if not menuFrame then
		local m = CreateFrame("Frame", "NerdsDockMenu", UIParent)
		m:SetSize(174, 124)
		m:SetFrameStrata("FULLSCREEN_DIALOG")
		m:SetToplevel(true)
		m:SetClampedToScreen(true)
		m:EnableMouse(true)
		ApplyHUDShell(m, 22)
		tinsert(UISpecialFrames, "NerdsDockMenu")

		m.btnSettings = MakeMenuRow(m, -4, "Settings (Rows & Icons)", function()
			m:Hide()
			ND:ToggleSettings()
		end)
		m.btnCombat = MakeMenuRow(m, -27, "Hide in Combat", function()
			local db = GetDB()
			db.hideInCombat = not db.hideInCombat
			RefreshMenu()
			RefreshSettings()
			UpdateVisibility()
		end)
		m.btnFade = MakeMenuRow(m, -50, "Mouseover Fade", function()
			local db = GetDB()
			db.mouseoverFade = not db.mouseoverFade
			RefreshMenu()
			RefreshSettings()
			UpdateVisibility()
		end)
		m.btnCol = MakeMenuRow(m, -73, "Collapse Bar", function()
			local db = GetDB()
			db.collapsed = not db.collapsed
			ND:Layout()
			RefreshMenu()
		end)
		MakeMenuRow(m, -96, "Reset Position", function()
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
		local uiW = UIParent:GetWidth() or 1280
		local scaleRatio = (dockFrame:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
		local cx = (dockFrame:GetCenter() or 0) * scaleRatio
		local dockBottom = (dockFrame:GetBottom() or 0) * scaleRatio
		local onRight = cx > (uiW * 0.5)
		local nearBottom = dockBottom < 140

		if onRight and nearBottom then
			menuFrame:SetPoint("BOTTOMRIGHT", dockFrame, "TOPRIGHT", 0, 4)
		elseif onRight then
			menuFrame:SetPoint("TOPRIGHT", dockFrame, "BOTTOMRIGHT", 0, -4)
		elseif nearBottom then
			menuFrame:SetPoint("BOTTOMLEFT", dockFrame, "TOPLEFT", 0, 4)
		else
			menuFrame:SetPoint("TOPLEFT", dockFrame, "BOTTOMLEFT", 0, -4)
		end
		menuFrame:Show()
		menuFrame:Raise()
		RefreshMenu()
	end
	UpdateVisibility()
end

-- Build Dock Bar & Sweep All Addon Pills ----------------------------

local function BuildDock()
	if dockFrame then return dockFrame end
	local f = CreateFrame("Frame", "NerdsDockBar", UIParent)
	f:SetHeight(22)
	f:SetWidth(HANDLE_W + 2)
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	ApplyHUDShell(f, 0)

	local db = GetDB()
	if db.pos then
		f:SetPoint(db.pos.p or "TOP", UIParent, db.pos.rp or "TOP", db.pos.x or 0, db.pos.y or -4)
	else
		f:SetPoint("TOP", UIParent, "TOP", 0, -4)
	end

	-- Drawer Handle (Sleek 3-dot grip — Left: Collapse, Right: Menu, Shift+Click: Settings, Drag: Move)
	local h = CreateFrame("Button", nil, f)
	h:SetSize(HANDLE_W, 20)
	h:SetPoint("TOPLEFT", 1, -1)
	h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	h:RegisterForDrag("LeftButton")
	local hFill = h:CreateTexture(nil, "BACKGROUND")
	hFill:SetAllPoints(h)
	hFill:SetTexture(WHITE_TEX)
	hFill:SetVertexColor(1, 1, 1, 0.025)

	h.dots = {}
	for i = 1, 3 do
		local dot = h:CreateTexture(nil, "OVERLAY")
		dot:SetSize(2, 2)
		dot:SetTexture(WHITE_TEX)
		dot:SetVertexColor(0.55, 0.59, 0.68, 0.85)
		h.dots[i] = dot
	end

	h.StyleDots = function(self, isVertical, isCollapsed, isHover)
		local r, g, b = GetClassRGB()
		for i = 1, 3 do
			local d = self.dots[i]
			d:ClearAllPoints()
			local off = (i - 2) * 5
			if isVertical then
				d:SetPoint("CENTER", self, "CENTER", off, 0)
			else
				d:SetPoint("CENTER", self, "CENTER", 0, off)
			end
			if isHover or isCollapsed then
				d:SetVertexColor(r, g, b, 1.0)
			else
				d:SetVertexColor(0.54, 0.58, 0.66, 0.80)
			end
		end
	end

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
		elseif IsShiftKeyDown() then
			ND:ToggleSettings()
		else
			local cur = GetDB()
			cur.collapsed = not cur.collapsed
			ND:Layout()
		end
	end)
	h:SetScript("OnEnter", function(self)
		local cur = GetDB()
		local r, g, b = GetClassRGB()
		hFill:SetVertexColor(r, g, b, 0.14)
		self:StyleDots(cur.rows == "VERTICAL", cur.collapsed, true)
		local rTxt = (cur.rows == "VERTICAL") and "Vertical" or (tostring(cur.rows) .. " Row(s)")
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine(GetClassHex() .. "NerdsDock|r", 1, 1, 1)
		GameTooltip:AddDoubleLine("Layout:", "|cffffffff" .. rTxt .. "|r", 0.68, 0.7, 0.75, 1, 1, 1)
		GameTooltip:AddDoubleLine("Hide in Combat:", cur.hideInCombat and "|cff4ade80ON|r" or "|cff9ca3afOFF|r", 0.68, 0.7, 0.75, 1, 1, 1)
		GameTooltip:AddDoubleLine("Mouseover Fade:", cur.mouseoverFade and "|cff4ade80ON|r" or "|cff9ca3afOFF|r", 0.68, 0.7, 0.75, 1, 1, 1)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("|cff9ca3afLeft-Click:|r Collapse / Expand", 1, 1, 1)
		GameTooltip:AddLine("|cff9ca3afShift+Click:|r Rows & Icons Settings", 1, 1, 1)
		GameTooltip:AddLine("|cff9ca3afRight-Click:|r Quick Menu", 1, 1, 1)
		GameTooltip:AddLine("|cff9ca3afDrag:|r Move entire bar", 1, 1, 1)
		GameTooltip:Show()
	end)
	h:SetScript("OnLeave", function(self)
		local cur = GetDB()
		hFill:SetVertexColor(1, 1, 1, 0.025)
		self:StyleDots(cur.rows == "VERTICAL", cur.collapsed, false)
		GameTooltip:Hide()
	end)

	handleBtn = h
	dockFrame = f
	return f
end

function ND:ScanAndDock()
	local f = BuildDock()

	for i = 1, #DOCK_TARGETS do
		local target = DOCK_TARGETS[i]
		if not dockedById[target.id] then
			local pill = _G[target.frameName]
			if pill then
				local slot = CreateFrame("Frame", nil, f)
				slot:SetSize(target.width, 20)

				-- Subtle accent hover wash + crisp 2px edge stripe
				local hoverBg = slot:CreateTexture(nil, "BACKGROUND")
				hoverBg:SetAllPoints(slot)
				hoverBg:SetTexture(WHITE_TEX)
				hoverBg:SetVertexColor(1, 1, 1, 0.12)
				hoverBg:Hide()
				slot.hoverBg = hoverBg

				local hoverBar = slot:CreateTexture(nil, "OVERLAY")
				hoverBar:SetTexture(WHITE_TEX)
				hoverBar:Hide()
				slot.hoverBar = hoverBar

				-- Custom / Minimalist Vector Glyph Icon overlay
				local ic = slot:CreateTexture(nil, "ARTWORK")
				ic:SetSize(16, 16)
				ic:Hide()
				slot.customIcon = ic

				-- Word Icon overlay (crisp integer 11px monogram in class accent + bright white)
				local wFS = slot:CreateFontString(nil, "OVERLAY")
				SetHUDFont(wFS, 11)
				wFS:SetPoint("CENTER", slot, "CENTER", 0, 0)
				wFS:Hide()
				slot.wordFS = wFS

				NeutralizePillLook(pill, target, slot)
				pill._ndDocked = true
				pill:SetParent(slot)
				pill:ClearAllPoints()
				pill:SetAllPoints(slot)
				pill:SetFrameLevel(slot:GetFrameLevel() + 2)
				pill:Show()

				dockedById[target.id] = { slot = slot, pill = pill, target = target }
			end
		end
	end

	-- Trigger docked addons to refresh their pills into clean pure-info mode immediately
	if _G.RaidRadar and _G.RaidRadar.UpdateGrid then _G.RaidRadar:UpdateGrid(true) end
	if _G.RaidLockout and _G.RaidLockout.RefreshUI then _G.RaidLockout:RefreshUI() end
	if _G.RaidReplay and _G.RaidReplay.RefreshUI then _G.RaidReplay:RefreshUI() end
	if _G.ItemSense and _G.ItemSense.RefreshUI then _G.ItemSense:RefreshUI() end
	if _G.LivePing and _G.LivePing.RefreshUI then _G.LivePing:RefreshUI() end
	if _G.PathfinderHub and _G.PathfinderHub.RefreshPill then _G.PathfinderHub:RefreshPill() end
	if _G.ElvUI and _G.ElvUI[1] and _G.ElvUI[1].WGAlarm and _G.ElvUI[1].WGAlarm.UpdateTimerDisplay then
		_G.ElvUI[1].WGAlarm:UpdateTimerDisplay()
	end

	self:Layout()
	if RefreshSettings then RefreshSettings() end
end

-- Apply Icon & Pill Visuals Inside One Slot -------------------------

local function ApplyIconVisual(texObj, texPath, isGlyph, size)
	texObj:SetSize(size, size)
	texObj:SetTexture(texPath)
	if isGlyph then
		texObj:SetTexCoord(0, 1, 0, 1)
		texObj:SetVertexColor(0.84, 0.87, 0.93, 0.95)
	else
		texObj:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		texObj:SetVertexColor(1, 1, 1, 1)
	end
end

local function PositionHoverBar(slot, isVertical)
	if not slot.hoverBar then return end
	slot.hoverBar:ClearAllPoints()
	if isVertical then
		slot.hoverBar:SetWidth(2)
		slot.hoverBar:SetPoint("TOPLEFT", slot, "TOPLEFT", 0, 0)
		slot.hoverBar:SetPoint("BOTTOMLEFT", slot, "BOTTOMLEFT", 0, 0)
	else
		slot.hoverBar:SetHeight(2)
		slot.hoverBar:SetPoint("BOTTOMLEFT", slot, "BOTTOMLEFT", 0, 0)
		slot.hoverBar:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 0, 0)
	end
end

local function CenterPillLabel(pill, offsetX)
	offsetX = offsetX or 0
	if pill.dot then pill.dot:Hide() end
	if pill.icon then pill.icon:SetAlpha(0) end
	if pill.fs then
		pill.fs:ClearAllPoints()
		pill.fs:SetPoint("CENTER", pill, "CENTER", offsetX, 0)
		pill.fs:SetJustifyH("CENTER")
	elseif pill.label then
		pill.label:ClearAllPoints()
		pill.label:SetPoint("CENTER", pill, "CENTER", offsetX, 0)
		pill.label:SetJustifyH("CENTER")
	elseif pill.text then
		pill.text:ClearAllPoints()
		pill.text:SetPoint("CENTER", pill, "CENTER", offsetX, 0)
		pill.text:SetJustifyH("CENTER")
	end
end

local function StyleSlotContents(entry, displayMode)
	local slot   = entry.slot
	local pill   = entry.pill
	local target = entry.target
	local tex, isCustom, isGlyph = ResolveIconTexture(target.id)
	slot._isGlyph = false

	pill:ClearAllPoints()
	pill:SetAllPoints(slot)

	if displayMode == "WORDS" then
		-- Crisp 2-letter monogram (1st letter class accent, 2nd bright white), keeping pill click & tooltip live!
		pill:SetAlpha(0)
		slot.customIcon:Hide()
		local coloredWord, rawWord = ResolveWordBadge(target.id)
		slot.wordFS:SetText(coloredWord)
		slot.wordFS:Show()
		return (#rawWord >= 3) and 34 or 28, 28
	end

	if slot.wordFS then slot.wordFS:Hide() end

	if displayMode == "ICON_ONLY" then
		-- Hide pill visuals while keeping its click + hover tooltip 100% active!
		pill:SetAlpha(0)
		slot._isGlyph = isGlyph
		slot.customIcon:ClearAllPoints()
		slot.customIcon:SetPoint("CENTER", slot, "CENTER", 0, 0)
		ApplyIconVisual(slot.customIcon, tex, isGlyph, isGlyph and 17 or 16)
		slot.customIcon:Show()
		return 28, 28
	end

	-- Visible text modes (DEFAULT or ICON_TEXT): pure centered info, full-tile click/drag hit area!
	pill:SetAlpha(1)

	local showCustomIcon = (displayMode == "ICON_TEXT") or isCustom
	if showCustomIcon then
		slot._isGlyph = isGlyph
		slot.customIcon:ClearAllPoints()
		slot.customIcon:SetPoint("LEFT", slot, "LEFT", 8, 0)
		ApplyIconVisual(slot.customIcon, tex, isGlyph, 15)
		slot.customIcon:Show()
		CenterPillLabel(pill, 10)
		return target.width + 26, 26
	else
		slot.customIcon:Hide()
		CenterPillLabel(pill, 0)
		return target.width, 22
	end
end

local function EnsureFloatPod(id)
	if floatPods[id] then return floatPods[id] end
	local pod = CreateFrame("Frame", "NerdsDockFloat_" .. id, UIParent)
	pod:SetFrameStrata("MEDIUM")
	pod:SetClampedToScreen(true)
	pod:SetMovable(true)
	pod:EnableMouse(true)
	pod:RegisterForDrag("LeftButton")
	pod:SetScript("OnDragStart", function(self) self:StartMoving() end)
	pod:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local db = GetDB()
		local p, _, rp, x, y = self:GetPoint()
		db.floatPos[id] = { p = p, rp = rp, x = floor(x + 0.5), y = floor(y + 0.5) }
	end)
	ApplyHUDShell(pod, 0)
	pod:Hide()
	floatPods[id] = pod
	return pod
end

-- Master Multi-Row / Vertical + Floating Pods Layout Engine ---------

function ND:Layout()
	if not dockFrame then return end
	local db = GetDB()
	local globalMode = db.displayMode or "DEFAULT"
	local isVert = (db.rows == "VERTICAL")

	dockFrame:SetScale(db.scale or 1.0)

	-- Partition entries into Docked (visible in main bar) vs Floating (independent draggable pods) vs Hidden
	local visible = {}
	for i = 1, #db.order do
		local id = db.order[i]
		local entry = dockedById[id]
		if entry then
			local slotMode = GetSlotMode(id, db)
			if db.hidden[id] then
				entry.slot:Hide()
				entry.pill._ndFloatPod = nil
				if entry.pill.RegisterForDrag then entry.pill:RegisterForDrag() end
				if floatPods[id] then floatPods[id]:Hide() end
			elseif db.floating[id] then
				local pod = EnsureFloatPod(id)
				pod:SetScale(db.scale or 1.0)
				pod:ClearAllPoints()
				local fp = db.floatPos[id]
				if fp then
					pod:SetPoint(fp.p or "TOP", UIParent, fp.rp or "TOP", fp.x or 0, fp.y or -68)
				else
					pod:SetPoint("TOP", UIParent, "TOP", 0, -68 - (i - 1) * 32)
				end

				local w, h = StyleSlotContents(entry, slotMode)
				PositionHoverBar(entry.slot, false)
				pod:SetSize(w + 2, h + 2)

				entry.slot:SetParent(pod)
				entry.slot:ClearAllPoints()
				entry.slot:SetPoint("TOPLEFT", pod, "TOPLEFT", 1, -1)
				entry.slot:SetPoint("BOTTOMRIGHT", pod, "BOTTOMRIGHT", -1, 1)
				entry.slot:Show()

				entry.pill:SetParent(entry.slot)
				entry.pill:SetFrameLevel(entry.slot:GetFrameLevel() + 2)
				entry.pill._ndFloatPod = pod
				if entry.pill.RegisterForDrag then
					entry.pill:RegisterForDrag("LeftButton")
				end
				pod:Show()
			else
				if floatPods[id] then floatPods[id]:Hide() end
				entry.pill._ndFloatPod = nil
				if entry.pill.RegisterForDrag then entry.pill:RegisterForDrag() end
				entry.slot:SetParent(dockFrame)
				tinsert(visible, entry)
			end
		end
	end

	-- Compute uniform docked cell height from active docked slot modes
	local cellH = (globalMode == "ICON_ONLY" or globalMode == "WORDS") and 28 or (globalMode == "ICON_TEXT" and 26 or 22)

	-- Collapsed drawer state (floating pods stay live on screen!)
	if db.collapsed or #visible == 0 then
		for i = 1, #visible do
			visible[i].slot:Hide()
		end
		HideUnusedDividers(1)
		handleBtn:ClearAllPoints()
		handleBtn:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", 1, -1)
		if isVert then
			handleBtn:SetSize(28, VHANDLE_H)
			handleBtn:StyleDots(true, true, false)
			dockFrame:SetSize(30, VHANDLE_H + 2)
		else
			handleBtn:SetSize(HANDLE_W, cellH)
			handleBtn:StyleDots(false, true, false)
			dockFrame:SetSize(HANDLE_W + 2, cellH + 2)
		end
		UpdateVisibility()
		return
	end

	-- Pre-style all docked visible slots using each slot's effective mode
	local widths = {}
	local maxW = 0
	cellH = 22
	for i = 1, #visible do
		local slotMode = GetSlotMode(visible[i].target.id, db)
		local w, h = StyleSlotContents(visible[i], slotMode)
		PositionHoverBar(visible[i].slot, isVert)
		widths[i] = w
		if w > maxW then maxW = w end
		if h > cellH then cellH = h end
	end

	local divIdx = 1

	-- LAYOUT A: VERTICAL STACK (1 Column, Sleek 3-Dot Handle on Top)
	if isVert then
		local colW = max(28, maxW)
		handleBtn:ClearAllPoints()
		handleBtn:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", 1, -1)
		handleBtn:SetSize(colW, VHANDLE_H)
		handleBtn:StyleDots(true, false, false)

		local yCursor = 1 + VHANDLE_H
		for i = 1, #visible do
			local d = AcquireDivider(divIdx); divIdx = divIdx + 1
			d:SetSize(max(6, colW - 10), 1)
			d:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", 6, -yCursor)
			yCursor = yCursor + 1

			local entry = visible[i]
			entry.slot:ClearAllPoints()
			entry.slot:SetSize(colW, cellH)
			entry.slot:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", 1, -yCursor)
			entry.slot:Show()

			entry.pill:SetParent(entry.slot)
			yCursor = yCursor + cellH
		end

		HideUnusedDividers(divIdx)
		dockFrame:SetSize(colW + 2, yCursor + 1)
		UpdateVisibility()
		return
	end

	-- LAYOUT B: SINGLE HORIZONTAL ROW (1 Row — Compact Natural Widths)
	local numRows = tonumber(db.rows) or 1
	if numRows <= 1 or #visible == 1 then
		handleBtn:ClearAllPoints()
		handleBtn:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", 1, -1)
		handleBtn:SetSize(HANDLE_W, cellH)
		handleBtn:StyleDots(false, false, false)

		local xCursor = 1 + HANDLE_W
		for i = 1, #visible do
			local d = AcquireDivider(divIdx); divIdx = divIdx + 1
			d:SetSize(1, max(6, cellH - 10))
			d:SetPoint("LEFT", dockFrame, "LEFT", xCursor, 0)
			xCursor = xCursor + 1

			local entry = visible[i]
			entry.slot:ClearAllPoints()
			entry.slot:SetSize(widths[i], cellH)
			entry.slot:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", xCursor, -1)
			entry.slot:Show()

			entry.pill:SetParent(entry.slot)
			xCursor = xCursor + widths[i]
		end

		HideUnusedDividers(divIdx)
		dockFrame:SetSize(xCursor + 1, cellH + 2)
		UpdateVisibility()
		return
	end

	-- LAYOUT C: MULTI-ROW GRID (2 Rows or 3 Rows — Aligned Columns)
	local R = min(numRows, #visible)
	local C = ceil(#visible / R)
	local colW = maxW
	local totalH = R * cellH + (R - 1) + 2
	local totalW = 1 + HANDLE_W + 1 + C * colW + (C - 1) + 1

	handleBtn:ClearAllPoints()
	handleBtn:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", 1, -1)
	handleBtn:SetSize(HANDLE_W, totalH - 2)
	handleBtn:StyleDots(false, false, false)

	-- Vertical divider after handle
	local hd = AcquireDivider(divIdx); divIdx = divIdx + 1
	hd:SetSize(1, totalH - 4)
	hd:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", 1 + HANDLE_W, -2)

	-- Column dividers
	local gridX = 1 + HANDLE_W + 1
	for c = 1, C - 1 do
		local vd = AcquireDivider(divIdx); divIdx = divIdx + 1
		vd:SetSize(1, totalH - 4)
		vd:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", gridX + c * colW + (c - 1), -2)
	end

	-- Row dividers
	local gridW = C * colW + (C - 1)
	for r = 1, R - 1 do
		local rd = AcquireDivider(divIdx); divIdx = divIdx + 1
		rd:SetSize(gridW - 2, 1)
		rd:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", gridX + 1, -(1 + r * cellH + (r - 1)))
	end

	-- Place visible slots
	for i = 1, #visible do
		local row = floor((i - 1) / C)
		local col = (i - 1) % C
		local sx = gridX + col * (colW + 1)
		local sy = 1 + row * (cellH + 1)

		local entry = visible[i]
		entry.slot:ClearAllPoints()
		entry.slot:SetSize(colW, cellH)
		entry.slot:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", sx, -sy)
		entry.slot:Show()

		entry.pill:SetParent(entry.slot)
	end

	HideUnusedDividers(divIdx)
	dockFrame:SetSize(totalW, totalH)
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
			if rescanCount < 2 then
				rescanDelay = rescanDelay + elapsed
				if rescanDelay >= 1.5 then
					rescanDelay = 0
					rescanCount = rescanCount + 1
					ND:ScanAndDock()
				end
			end
			local db = GetDB()
			if db.mouseoverFade then
				hoverCheckT = hoverCheckT + elapsed
				if hoverCheckT >= 0.12 then
					hoverCheckT = 0
					CheckHoverState()
				end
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

-- Slash Commands ----------------------------------------------------

SLASH_NERDSDOCK1 = "/dock"
SLASH_NERDSDOCK2 = "/nerdsdock"
SlashCmdList["NERDSDOCK"] = function(msg)
	msg = lower((msg or ""):gsub("^%s+", ""):gsub("%s+$", ""))
	local db = GetDB()
	local cmd, arg = msg:match("^(%S+)%s*(.*)$")

	if cmd == "combat" then
		db.hideInCombat = not db.hideInCombat
		DEFAULT_CHAT_FRAME:AddMessage("|cff38bdf8[NerdsDock]|r Hide in Combat: " .. (db.hideInCombat and "|cff4ade80ON|r" or "|cfff87171OFF|r"))
		UpdateVisibility()
		RefreshSettings()
	elseif cmd == "fade" then
		db.mouseoverFade = not db.mouseoverFade
		DEFAULT_CHAT_FRAME:AddMessage("|cff38bdf8[NerdsDock]|r Mouseover Fade: " .. (db.mouseoverFade and "|cff4ade80ON|r" or "|cfff87171OFF|r"))
		UpdateVisibility()
		RefreshSettings()
	elseif cmd == "rows" then
		if arg == "1" or arg == "2" or arg == "3" then
			db.rows = tonumber(arg)
		elseif arg == "v" or arg == "vert" or arg == "vertical" then
			db.rows = "VERTICAL"
		else
			DEFAULT_CHAT_FRAME:AddMessage("|cff38bdf8[NerdsDock]|r Usage: /dock rows 1 | 2 | 3 | vertical")
			return
		end
		ND:Layout()
		RefreshSettings()
	elseif cmd == "style" then
		if arg == "default" then
			db.displayMode = "DEFAULT"
		elseif arg == "both" or arg == "text" or arg == "icontext" then
			db.displayMode = "ICON_TEXT"
		elseif arg == "icon" or arg == "icons" or arg == "icononly" then
			db.displayMode = "ICON_ONLY"
		elseif arg == "word" or arg == "words" or arg == "letter" or arg == "letters" then
			db.displayMode = "WORDS"
		else
			DEFAULT_CHAT_FRAME:AddMessage("|cff38bdf8[NerdsDock]|r Usage: /dock style default | both | icon | letters")
			return
		end
		ND:Layout()
		RefreshSettings()
	elseif cmd == "menu" then
		ToggleMenu()
	elseif cmd == "reset" then
		db.pos = nil
		db.collapsed = false
		db.rows = 1
		db.displayMode = "DEFAULT"
		db.scale = 1.0
		db.hidden = {}
		db.icons = {}
		db.words = {}
		db.order = nil
		EnsureOrderTable(db)
		if dockFrame then
			dockFrame:ClearAllPoints()
			dockFrame:SetPoint("TOP", UIParent, "TOP", 0, -4)
		end
		ND:Layout()
		RefreshSettings()
		DEFAULT_CHAT_FRAME:AddMessage("|cff38bdf8[NerdsDock]|r Reset to defaults.")
	else
		ND:ToggleSettings()
	end
end
