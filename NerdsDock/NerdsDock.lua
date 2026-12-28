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

local FONT_PATH  = "Fonts\\FRIZQT__.TTF"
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

-- Palette (Shared Council of Nerds Obsidian Design System)
local C_BG       = { 0.047, 0.047, 0.059, 1.00 }
local C_DOCK_BG  = { 0.047, 0.047, 0.059, 0.96 }
local C_SURFACE  = { 0.075, 0.075, 0.094, 1.00 }
local C_HOVER    = { 0.135, 0.138, 0.168, 1.00 }
local C_BORDER   = { 0.155, 0.160, 0.195, 1.00 }
local C_BDR_HI   = { 0.280, 0.300, 0.365, 1.00 }
local C_ON_BG    = { 0.085, 0.190, 0.125, 1.00 }
local C_ON_BDR   = { 0.200, 0.560, 0.340, 1.00 }
local C_OFF_BG   = { 0.085, 0.088, 0.110, 1.00 }
local C_OFF_BDR  = { 0.180, 0.188, 0.230, 1.00 }

local function GetClassRGB()
	local _, cf = UnitClass("player")
	if cf == "PRIEST" then
		return 0.48, 0.76, 0.98
	end
	local cc = cf and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cf]
	if cc then return cc.r, cc.g, cc.b end
	return 0.22, 0.74, 0.97
end

-- Known addon pill frames to dock automatically (default order)
local DOCK_TARGETS = {
	{ id = "RaidRadar",   frameName = "RaidRadarToggleBtn",   width = 76, label = "RaidRadar",   defaultWord = "RR", defaultIcon = "Interface\\Icons\\INV_Misc_Spyglass_03" },
	{ id = "WGAlarm",     frameName = "WGAlarmPill",          width = 92, label = "WGAlarm",     defaultWord = "WA", defaultIcon = "Interface\\Icons\\Spell_Frost_ChainsOfIce" },
	{ id = "RaidLockout", frameName = "RaidLockoutToggleBtn", width = 80, label = "RaidLockout", defaultWord = "RL", defaultIcon = "Interface\\Icons\\INV_Misc_Map_01" },
	{ id = "RaidReplay",  frameName = "RaidReplayPill",       width = 84, label = "RaidReplay",  defaultWord = "RP", defaultIcon = "Interface\\Icons\\INV_Misc_Rune_07" },
	{ id = "ItemSense",   frameName = "ItemSenseMiniPill",    width = 88, label = "ItemSense",   defaultWord = "IS", defaultIcon = "Interface\\Icons\\Ability_Warrior_OffensiveStance", hasNativeIcon = true },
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
	"Interface\\Icons\\INV_Misc_EnchantedScroll",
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
local divPool       = {} -- reusable 1px grid divider textures
local isHovered     = false
local inCombat      = false
local hoverCheckT   = 0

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
	if type(NerdsDockDB.words) ~= "table" then NerdsDockDB.words = {} end
	EnsureOrderTable(NerdsDockDB)
	return NerdsDockDB
end

-- Helpers -----------------------------------------------------------

local function SetBox(f, r, g, b, a, br, bg, bb, ba)
	f:SetBackdrop(BACKDROP_1PX)
	f:SetBackdropColor(r, g, b, a or 0.94)
	f:SetBackdropBorderColor(br or C_BORDER[1], bg or C_BORDER[2], bb or C_BORDER[3], ba or 1)
end

local function SetBoxTbl(f, bg, bd)
	f:SetBackdrop(BACKDROP_1PX)
	f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
	f:SetBackdropBorderColor(bd[1], bd[2], bd[3], bd[4] or 1)
end

local function AddTopStripe(f, height)
	local stripe = f:CreateTexture(nil, "OVERLAY")
	stripe:SetHeight(height or 2)
	stripe:SetPoint("TOPLEFT", 1, -1)
	stripe:SetPoint("TOPRIGHT", -1, -1)
	stripe:SetTexture(WHITE_TEX)
	local r, g, b = GetClassRGB()
	stripe:SetVertexColor(r, g, b, 0.92)
	return stripe
end

local function ResolveIconTexture(id)
	local db = GetDB()
	local custom = db.icons[id]
	if custom and custom ~= "" then
		return custom, true
	end
	local entry = dockedById[id]
	local target = TARGET_BY_ID[id]
	-- For ItemSense on "Auto", pull its live spec icon texture if available
	if target and target.hasNativeIcon and entry and entry.pill and entry.pill.icon then
		local liveTex = entry.pill.icon:GetTexture()
		if liveTex and liveTex ~= "" then
			return liveTex, false
		end
	end
	return target and target.defaultIcon or "Interface\\Icons\\INV_Misc_Gear_01", false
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
	if #clean >= 2 then
		return "|cff38bdf8" .. clean:sub(1, 1) .. "|r|cfff1f5f9" .. clean:sub(2) .. "|r", clean, isCustom
	end
	return "|cff38bdf8" .. clean .. "|r", clean, isCustom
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

		-- Subtle unified hover highlight on the parent dock slot (works in Icon Only too!)
		if pill.HookScript then
			pill:HookScript("OnEnter", function()
				if slot and slot.hoverBg then slot.hoverBg:Show() end
			end)
			pill:HookScript("OnLeave", function()
				if slot and slot.hoverBg then slot.hoverBg:Hide() end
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
		tex:SetVertexColor(0.18, 0.19, 0.24, 1)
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

-- Icon Picker Popup -------------------------------------------------

local function CloseIconPicker()
	if iconPicker then iconPicker:Hide() end
end

local function OpenIconPicker(addonId, anchorBtn)
	if not iconPicker then
		local p = CreateFrame("Frame", "NerdsDockIconPicker", UIParent)
		p:SetSize(236, 232)
		p:SetFrameStrata("FULLSCREEN_DIALOG")
		p:SetToplevel(true)
		p:SetClampedToScreen(true)
		p:EnableMouse(true)
		SetBoxTbl(p, C_BG, C_BDR_HI)
		AddTopStripe(p, 2)
		tinsert(UISpecialFrames, "NerdsDockIconPicker")

		local title = p:CreateFontString(nil, "OVERLAY")
		title:SetFont(FONT_PATH, 11, "")
		title:SetPoint("TOPLEFT", 10, -10)
		title:SetTextColor(0.92, 0.93, 0.96)
		p.title = title

		local closeBtn = CreateFrame("Button", nil, p)
		closeBtn:SetSize(18, 18)
		closeBtn:SetPoint("TOPRIGHT", -6, -7)
		SetBoxTbl(closeBtn, C_SURFACE, C_BORDER)
		local cFS = closeBtn:CreateFontString(nil, "OVERLAY")
		cFS:SetFont(FONT_PATH, 10, "")
		cFS:SetPoint("CENTER", 0, 0)
		cFS:SetText("X")
		cFS:SetTextColor(0.75, 0.77, 0.82)
		closeBtn:SetScript("OnEnter", function(self) self:SetBackdropColor(0.28, 0.12, 0.14, 1) end)
		closeBtn:SetScript("OnLeave", function(self) SetBoxTbl(self, C_SURFACE, C_BORDER) end)
		closeBtn:SetScript("OnClick", function() p:Hide() end)

		-- 6 x 4 Preset Icon Grid
		p.cells = {}
		local COLS = 6
		local SZ   = 30
		local GAP  = 5
		for i = 1, #ICON_PRESETS do
			local row = floor((i - 1) / COLS)
			local col = (i - 1) % COLS
			local b = CreateFrame("Button", nil, p)
			b:SetSize(SZ, SZ)
			b:SetPoint("TOPLEFT", 14 + col * (SZ + GAP), -32 - row * (SZ + GAP))
			SetBoxTbl(b, C_SURFACE, C_BORDER)

			local ic = b:CreateTexture(nil, "ARTWORK")
			ic:SetPoint("TOPLEFT", 3, -3)
			ic:SetPoint("BOTTOMRIGHT", -3, 3)
			ic:SetTexture(ICON_PRESETS[i])
			ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			b.iconPath = ICON_PRESETS[i]

			b:SetScript("OnEnter", function(self)
				local r, g, bC = GetClassRGB()
				self:SetBackdropBorderColor(r, g, bC, 1)
			end)
			b:SetScript("OnLeave", function(self)
				local db = GetDB()
				if p.targetId and db.icons[p.targetId] == self.iconPath then
					local r, g, bC = GetClassRGB()
					self:SetBackdropBorderColor(r, g, bC, 1)
				else
					self:SetBackdropBorderColor(C_BORDER[1], C_BORDER[2], C_BORDER[3], 1)
				end
			end)
			b:SetScript("OnClick", function(self)
				if not p.targetId then return end
				local db = GetDB()
				db.icons[p.targetId] = self.iconPath
				-- If user is still in DEFAULT mode and picked an icon for a non-native icon addon, it renders automatically!
				ND:Layout()
				if RefreshSettings then RefreshSettings() end
				p:Hide()
			end)
			p.cells[i] = b
		end

		-- Custom SpellID / ItemID / Icon name input row
		local lbl = p:CreateFontString(nil, "OVERLAY")
		lbl:SetFont(FONT_PATH, 9, "")
		lbl:SetPoint("TOPLEFT", 14, -176)
		lbl:SetTextColor(0.62, 0.65, 0.72)
		lbl:SetText("Custom SpellID, ItemID, or Icon Name:")

		local eb = CreateFrame("EditBox", nil, p)
		eb:SetSize(148, 20)
		eb:SetPoint("TOPLEFT", 14, -192)
		eb:SetAutoFocus(false)
		eb:SetFont(FONT_PATH, 9.5, "")
		eb:SetTextInsets(5, 5, 0, 0)
		eb:SetTextColor(0.92, 0.94, 0.98)
		SetBoxTbl(eb, C_SURFACE, C_BORDER)
		eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		p.editBox = eb

		local applyBtn = CreateFrame("Button", nil, p)
		applyBtn:SetSize(56, 20)
		applyBtn:SetPoint("LEFT", eb, "RIGHT", 4, 0)
		SetBoxTbl(applyBtn, C_SURFACE, C_BDR_HI)
		local aFS = applyBtn:CreateFontString(nil, "OVERLAY")
		aFS:SetFont(FONT_PATH, 9.5, "")
		aFS:SetPoint("CENTER", 0, 0)
		aFS:SetText("Apply")
		aFS:SetTextColor(0.90, 0.92, 0.96)
		applyBtn:SetScript("OnEnter", function(self) SetBoxTbl(self, C_HOVER, C_BDR_HI) end)
		applyBtn:SetScript("OnLeave", function(self) SetBoxTbl(self, C_SURFACE, C_BDR_HI) end)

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
		applyBtn:SetScript("OnClick", ApplyCustom)
		eb:SetScript("OnEnterPressed", function(self)
			self:ClearFocus()
			ApplyCustom()
		end)

		-- Word Icon input row (e.g. RR, WA, RL, RP, IS — 1st letter blue, 2nd white)
		local wLbl = p:CreateFontString(nil, "OVERLAY")
		wLbl:SetFont(FONT_PATH, 9, "")
		wLbl:SetPoint("TOPLEFT", 14, -220)
		wLbl:SetTextColor(0.62, 0.65, 0.72)
		wLbl:SetText("Word Icon (1-3 letters, Blue + White):")

		local web = CreateFrame("EditBox", nil, p)
		web:SetSize(74, 20)
		web:SetPoint("TOPLEFT", 14, -236)
		web:SetAutoFocus(false)
		web:SetMaxLetters(3)
		web:SetFont(FONT_PATH, 10, "")
		web:SetTextInsets(5, 5, 0, 0)
		web:SetTextColor(0.92, 0.94, 0.98)
		SetBoxTbl(web, C_SURFACE, C_BORDER)
		web:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		p.wordBox = web

		local wApply = CreateFrame("Button", nil, p)
		wApply:SetSize(64, 20)
		wApply:SetPoint("LEFT", web, "RIGHT", 4, 0)
		SetBoxTbl(wApply, C_SURFACE, C_BDR_HI)
		local waFS = wApply:CreateFontString(nil, "OVERLAY")
		waFS:SetFont(FONT_PATH, 9.5, "")
		waFS:SetPoint("CENTER", 0, 0)
		waFS:SetText("Use Word")
		waFS:SetTextColor(0.90, 0.92, 0.96)
		wApply:SetScript("OnEnter", function(self) SetBoxTbl(self, C_HOVER, C_BDR_HI) end)
		wApply:SetScript("OnLeave", function(self) SetBoxTbl(self, C_SURFACE, C_BDR_HI) end)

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
		wApply:SetScript("OnClick", ApplyWord)
		web:SetScript("OnEnterPressed", function(self)
			self:ClearFocus()
			ApplyWord()
		end)

		-- Reset to Auto / Default button
		local defBtn = CreateFrame("Button", nil, p)
		defBtn:SetSize(112, 18)
		defBtn:SetPoint("BOTTOMLEFT", 14, 7)
		SetBoxTbl(defBtn, C_OFF_BG, C_OFF_BDR)
		local dFS = defBtn:CreateFontString(nil, "OVERLAY")
		dFS:SetFont(FONT_PATH, 9, "")
		dFS:SetPoint("CENTER", 0, 0)
		dFS:SetText("Reset Icon & Word")
		dFS:SetTextColor(0.75, 0.78, 0.85)
		defBtn:SetScript("OnEnter", function(self) SetBoxTbl(self, C_HOVER, C_BDR_HI) end)
		defBtn:SetScript("OnLeave", function(self) SetBoxTbl(self, C_OFF_BG, C_OFF_BDR) end)
		defBtn:SetScript("OnClick", function()
			if not p.targetId then return end
			local db = GetDB()
			db.icons[p.targetId] = nil
			db.words[p.targetId] = nil
			ND:Layout()
			if RefreshSettings then RefreshSettings() end
			p:Hide()
		end)

		p:SetHeight(290)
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
	iconPicker.title:SetText("Icon: " .. (t and t.label or addonId))

	local db = GetDB()
	local cur = db.icons[addonId] or ""
	iconPicker.editBox:SetText(cur:gsub("^Interface\\Icons\\", ""))
	local _, curWord = ResolveWordBadge(addonId)
	iconPicker.wordBox:SetText(curWord)
	local r, g, bC = GetClassRGB()
	for i = 1, #iconPicker.cells do
		local c = iconPicker.cells[i]
		if cur ~= "" and c.iconPath == cur then
			c:SetBackdropBorderColor(r, g, bC, 1)
		else
			c:SetBackdropBorderColor(C_BORDER[1], C_BORDER[2], C_BORDER[3], 1)
		end
	end

	iconPicker:ClearAllPoints()
	if settingsFrame and settingsFrame:IsShown() then
		local uiW = UIParent:GetWidth() or 1280
		local rightEdge = (settingsFrame:GetRight() or 0) * (settingsFrame:GetEffectiveScale() / UIParent:GetEffectiveScale())
		if rightEdge + 245 > uiW then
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

-- Full Obsidian Settings Panel (/dock) ------------------------------

local function MakeSegButton(parent, w, h, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	SetBoxTbl(b, C_SURFACE, C_BORDER)
	local fs = b:CreateFontString(nil, "OVERLAY")
	fs:SetFont(FONT_PATH, 9.5, "")
	fs:SetPoint("CENTER", 0, 0)
	fs:SetText(label)
	b.fs = fs
	b._active = false

	b.SetActive = function(self, active)
		self._active = active
		if active then
			local r, g, bC = GetClassRGB()
			self:SetBackdropColor(r * 0.22 + 0.05, g * 0.22 + 0.05, bC * 0.22 + 0.06, 1)
			self:SetBackdropBorderColor(r, g, bC, 0.95)
			self.fs:SetTextColor(1, 1, 1)
		else
			SetBoxTbl(self, C_SURFACE, C_BORDER)
			self.fs:SetTextColor(0.68, 0.71, 0.77)
		end
	end

	b:SetScript("OnEnter", function(self)
		if not self._active then
			SetBoxTbl(self, C_HOVER, C_BDR_HI)
			self.fs:SetTextColor(0.92, 0.94, 0.98)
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
	SetBoxTbl(b, C_OFF_BG, C_OFF_BDR)
	local fs = b:CreateFontString(nil, "OVERLAY")
	fs:SetFont(FONT_PATH, 9, "")
	fs:SetPoint("CENTER", 0, 0)
	b.fs = fs
	b._on = false

	b.SetOn = function(self, on)
		self._on = on and true or false
		if self._on then
			SetBoxTbl(self, C_ON_BG, C_ON_BDR)
			self.fs:SetTextColor(0.45, 0.92, 0.62)
			self.fs:SetText("ON")
		else
			SetBoxTbl(self, C_OFF_BG, C_OFF_BDR)
			self.fs:SetTextColor(0.55, 0.58, 0.65)
			self.fs:SetText("OFF")
		end
	end

	b:SetScript("OnEnter", function(self)
		self:SetBackdropBorderColor(C_BDR_HI[1], C_BDR_HI[2], C_BDR_HI[3], 1)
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
	SetBoxTbl(b, C_SURFACE, C_BORDER)
	local fs = b:CreateFontString(nil, "OVERLAY")
	fs:SetFont(FONT_PATH, 9.5, "")
	fs:SetPoint("CENTER", 0, 0)
	fs:SetText(label)
	fs:SetTextColor(0.82, 0.84, 0.89)
	b.fs = fs
	b:SetScript("OnEnter", function(self)
		SetBoxTbl(self, C_HOVER, C_BDR_HI)
		self.fs:SetTextColor(1, 1, 1)
	end)
	b:SetScript("OnLeave", function(self)
		SetBoxTbl(self, C_SURFACE, C_BORDER)
		self.fs:SetTextColor(0.82, 0.84, 0.89)
	end)
	b:SetScript("OnClick", onClick)
	return b
end

local function MakeSectionTitle(parent, yOff, text)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(FONT_PATH, 10, "")
	fs:SetPoint("TOPLEFT", 14, yOff)
	fs:SetTextColor(0.60, 0.64, 0.72)
	fs:SetText(text)

	local line = parent:CreateTexture(nil, "OVERLAY")
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", 14, yOff - 14)
	line:SetPoint("TOPRIGHT", -14, yOff - 14)
	line:SetTexture(WHITE_TEX)
	line:SetVertexColor(0.15, 0.16, 0.20, 1)
	return fs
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

	-- Addon slot rows in exact user order
	for idx = 1, #settingsFrame.slotRows do
		local rowUI = settingsFrame.slotRows[idx]
		local id = db.order[idx]
		local t = id and TARGET_BY_ID[id]
		if t then
			rowUI.addonId = id
			local isDetected = dockedById[id] ~= nil
			local isVisible  = not db.hidden[id]
			local tex, isCustomIcon = ResolveIconTexture(id)
			local coloredWord, _, isCustomWord = ResolveWordBadge(id)

			rowUI.idxFS:SetText(tostring(idx))
			if db.displayMode == "WORDS" then
				rowUI.iconTex:Hide()
				rowUI.wordFS:SetText(coloredWord)
				rowUI.wordFS:Show()
			else
				rowUI.wordFS:Hide()
				rowUI.iconTex:SetTexture(tex)
				rowUI.iconTex:Show()
			end
			rowUI.nameFS:SetText(t.label)
			if isDetected then
				rowUI.nameFS:SetTextColor(isVisible and 0.92 or 0.48, isVisible and 0.94 or 0.50, isVisible and 0.97 or 0.55)
				if db.displayMode == "WORDS" then
					rowUI.statusFS:SetText(isCustomWord and "|cff38bdf8Custom Word|r" or "|cff71717aWord Icon|r")
				else
					rowUI.statusFS:SetText(isCustomIcon and "|cff38bdf8Custom Icon|r" or "|cff71717aActive|r")
				end
			else
				rowUI.nameFS:SetTextColor(0.45, 0.47, 0.52)
				rowUI.statusFS:SetText("|cff52525bNot Loaded|r")
			end
			rowUI.visSwitch:SetOn(isVisible)
			rowUI.upBtn:SetAlpha(idx == 1 and 0.35 or 1.0)
			rowUI.downBtn:SetAlpha(idx == #db.order and 0.35 or 1.0)
			rowUI:Show()
		else
			rowUI:Hide()
		end
	end
end

local function BuildSettingsFrame()
	if settingsFrame then return settingsFrame end
	local f = CreateFrame("Frame", "NerdsDockSettings", UIParent)
	f:SetSize(356, 408)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	SetBoxTbl(f, C_BG, C_BDR_HI)
	AddTopStripe(f, 2)
	tinsert(UISpecialFrames, "NerdsDockSettings")

	f:SetScript("OnHide", function()
		CloseIconPicker()
		UpdateVisibility()
	end)

	-- Header
	local title = f:CreateFontString(nil, "OVERLAY")
	title:SetFont(FONT_PATH, 13, "")
	title:SetPoint("TOPLEFT", 14, -12)
	title:SetTextColor(0.95, 0.96, 0.99)
	title:SetText("NerdsDock")

	local sub = f:CreateFontString(nil, "OVERLAY")
	sub:SetFont(FONT_PATH, 9.5, "")
	sub:SetPoint("LEFT", title, "RIGHT", 7, -1)
	sub:SetTextColor(0.54, 0.58, 0.66)
	sub:SetText("Rows, Icons & Bar Settings")

	local closeBtn = CreateFrame("Button", nil, f)
	closeBtn:SetSize(20, 20)
	closeBtn:SetPoint("TOPRIGHT", -10, -10)
	SetBoxTbl(closeBtn, C_SURFACE, C_BORDER)
	local cFS = closeBtn:CreateFontString(nil, "OVERLAY")
	cFS:SetFont(FONT_PATH, 11, "")
	cFS:SetPoint("CENTER", 0, 0)
	cFS:SetText("×")
	cFS:SetTextColor(0.75, 0.78, 0.84)
	closeBtn:SetScript("OnEnter", function(self) self:SetBackdropColor(0.28, 0.12, 0.14, 1) end)
	closeBtn:SetScript("OnLeave", function(self) SetBoxTbl(self, C_SURFACE, C_BORDER) end)
	closeBtn:SetScript("OnClick", function() f:Hide() end)

	-- SECTION 1: ROWS & LAYOUT
	MakeSectionTitle(f, -40, "BAR LAYOUT & ROWS")

	local rowLbl = f:CreateFontString(nil, "OVERLAY")
	rowLbl:SetFont(FONT_PATH, 10, "")
	rowLbl:SetPoint("TOPLEFT", 14, -64)
	rowLbl:SetTextColor(0.84, 0.86, 0.91)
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
		local b = MakeSegButton(f, 58, 22, opt.lbl, function()
			local db = GetDB()
			db.rows = opt.val
			ND:Layout()
			RefreshSettings()
		end)
		b:SetPoint("TOPLEFT", 98 + (i - 1) * 61, -59)
		f.rowBtns[i] = b
	end

	local modeLbl = f:CreateFontString(nil, "OVERLAY")
	modeLbl:SetFont(FONT_PATH, 10, "")
	modeLbl:SetPoint("TOPLEFT", 14, -93)
	modeLbl:SetTextColor(0.84, 0.86, 0.91)
	modeLbl:SetText("Icon Style")

	local modeOpts = {
		{ val = "DEFAULT",   lbl = "Default" },
		{ val = "ICON_TEXT", lbl = "Icon+Txt" },
		{ val = "ICON_ONLY", lbl = "Icons" },
		{ val = "WORDS",     lbl = "Letters" },
	}
	f.modeBtns = {}
	for i = 1, #modeOpts do
		local opt = modeOpts[i]
		local b = MakeSegButton(f, 58, 22, opt.lbl, function()
			local db = GetDB()
			db.displayMode = opt.val
			ND:Layout()
			RefreshSettings()
		end)
		b:SetPoint("TOPLEFT", 98 + (i - 1) * 61, -88)
		f.modeBtns[i] = b
	end

	-- Scale + Combat + Fade compact strip
	local scLbl = f:CreateFontString(nil, "OVERLAY")
	scLbl:SetFont(FONT_PATH, 10, "")
	scLbl:SetPoint("TOPLEFT", 14, -123)
	scLbl:SetTextColor(0.84, 0.86, 0.91)
	scLbl:SetText("Bar Scale")

	local scMinus = MakeSmallBtn(f, 22, 20, "-", function()
		local db = GetDB()
		db.scale = max(0.75, floor((db.scale - 0.05) * 100 + 0.5) / 100)
		ND:Layout()
		RefreshSettings()
	end)
	scMinus:SetPoint("TOPLEFT", 98, -119)

	local scVal = f:CreateFontString(nil, "OVERLAY")
	scVal:SetFont(FONT_PATH, 10, "")
	scVal:SetPoint("LEFT", scMinus, "RIGHT", 6, 0)
	scVal:SetWidth(38)
	scVal:SetJustifyH("CENTER")
	scVal:SetTextColor(0.92, 0.94, 0.98)
	f.scaleVal = scVal

	local scPlus = MakeSmallBtn(f, 22, 20, "+", function()
		local db = GetDB()
		db.scale = min(1.40, floor((db.scale + 0.05) * 100 + 0.5) / 100)
		ND:Layout()
		RefreshSettings()
	end)
	scPlus:SetPoint("LEFT", scVal, "RIGHT", 6, 0)

	local cLbl = f:CreateFontString(nil, "OVERLAY")
	cLbl:SetFont(FONT_PATH, 9.5, "")
	cLbl:SetPoint("TOPLEFT", 14, -152)
	cLbl:SetTextColor(0.80, 0.82, 0.88)
	cLbl:SetText("Hide in Combat")

	f.swCombat = MakeSwitchPill(f, 44, 20, function()
		local db = GetDB()
		db.hideInCombat = not db.hideInCombat
		UpdateVisibility()
		RefreshSettings()
		if RefreshMenu then RefreshMenu() end
	end)
	f.swCombat:SetPoint("TOPLEFT", 118, -148)

	local fLbl = f:CreateFontString(nil, "OVERLAY")
	fLbl:SetFont(FONT_PATH, 9.5, "")
	fLbl:SetPoint("TOPLEFT", 184, -152)
	fLbl:SetTextColor(0.80, 0.82, 0.88)
	fLbl:SetText("Mouseover Fade")

	f.swFade = MakeSwitchPill(f, 44, 20, function()
		local db = GetDB()
		db.mouseoverFade = not db.mouseoverFade
		UpdateVisibility()
		RefreshSettings()
		if RefreshMenu then RefreshMenu() end
	end)
	f.swFade:SetPoint("TOPLEFT", 296, -148)

	-- SECTION 2: BUTTONS, ORDER & ICONS
	MakeSectionTitle(f, -182, "BUTTONS, ORDER & ICONS  (Click icon to change)")

	f.slotRows = {}
	for i = 1, #DOCK_TARGETS do
		local row = CreateFrame("Frame", nil, f)
		row:SetSize(328, 30)
		row:SetPoint("TOPLEFT", 14, -204 - (i - 1) * 33)
		SetBoxTbl(row, C_SURFACE, C_BORDER)

		local idxFS = row:CreateFontString(nil, "OVERLAY")
		idxFS:SetFont(FONT_PATH, 9.5, "")
		idxFS:SetPoint("LEFT", 8, 0)
		idxFS:SetWidth(14)
		idxFS:SetTextColor(0.50, 0.54, 0.62)
		row.idxFS = idxFS

		-- Clickable Icon Button (opens Icon Picker)
		local icBtn = CreateFrame("Button", nil, row)
		icBtn:SetSize(22, 22)
		icBtn:SetPoint("LEFT", 24, 0)
		SetBoxTbl(icBtn, C_BG, C_BDR_HI)
		local icTex = icBtn:CreateTexture(nil, "ARTWORK")
		icTex:SetPoint("TOPLEFT", 2, -2)
		icTex:SetPoint("BOTTOMRIGHT", -2, 2)
		icTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		row.iconTex = icTex

		local icWord = icBtn:CreateFontString(nil, "OVERLAY")
		icWord:SetFont(FONT_PATH, 9.5, "")
		icWord:SetPoint("CENTER", 0, 0)
		icWord:SetShadowOffset(1, -1)
		icWord:SetShadowColor(0, 0, 0, 0.85)
		icWord:Hide()
		row.wordFS = icWord

		icBtn:SetScript("OnEnter", function(self)
			local r, g, bC = GetClassRGB()
			self:SetBackdropBorderColor(r, g, bC, 1)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine("Change Icon", 1, 1, 1)
			GameTooltip:AddLine("Click to pick a preset or enter a SpellID / ItemID", 0.7, 0.72, 0.78)
			GameTooltip:Show()
		end)
		icBtn:SetScript("OnLeave", function(self)
			self:SetBackdropBorderColor(C_BDR_HI[1], C_BDR_HI[2], C_BDR_HI[3], 1)
			GameTooltip:Hide()
		end)
		icBtn:SetScript("OnClick", function(self)
			if row.addonId then
				OpenIconPicker(row.addonId, self)
			end
		end)

		local nameFS = row:CreateFontString(nil, "OVERLAY")
		nameFS:SetFont(FONT_PATH, 10.5, "")
		nameFS:SetPoint("LEFT", icBtn, "RIGHT", 8, 0)
		row.nameFS = nameFS

		local statusFS = row:CreateFontString(nil, "OVERLAY")
		statusFS:SetFont(FONT_PATH, 8.5, "")
		statusFS:SetPoint("LEFT", nameFS, "RIGHT", 6, 0)
		row.statusFS = statusFS

		-- Show / Hide Switch
		local visSw = MakeSwitchPill(row, 40, 20, function()
			if not row.addonId then return end
			local db = GetDB()
			db.hidden[row.addonId] = not db.hidden[row.addonId]
			ND:Layout()
			RefreshSettings()
		end)
		visSw:SetPoint("RIGHT", -61, 0)
		row.visSwitch = visSw

		-- Move Up
		local upBtn = MakeSmallBtn(row, 24, 20, "Up", function()
			local db = GetDB()
			if i > 1 and db.order[i] and db.order[i - 1] then
				db.order[i], db.order[i - 1] = db.order[i - 1], db.order[i]
				ND:Layout()
				RefreshSettings()
			end
		end)
		upBtn:SetPoint("RIGHT", -33, 0)
		row.upBtn = upBtn

		-- Move Down
		local dnBtn = MakeSmallBtn(row, 24, 20, "Dn", function()
			local db = GetDB()
			if i < #db.order and db.order[i] and db.order[i + 1] then
				db.order[i], db.order[i + 1] = db.order[i + 1], db.order[i]
				ND:Layout()
				RefreshSettings()
			end
		end)
		dnBtn:SetPoint("RIGHT", -6, 0)
		row.downBtn = dnBtn

		f.slotRows[i] = row
	end

	-- Footer Action Buttons
	local rstLayout = MakeSmallBtn(f, 118, 22, "Reset Icons & Order", function()
		local db = GetDB()
		db.order = nil
		db.hidden = {}
		db.icons = {}
		db.words = {}
		db.rows = 1
		db.displayMode = "DEFAULT"
		db.scale = 1.0
		EnsureOrderTable(db)
		CloseIconPicker()
		ND:Layout()
		RefreshSettings()
	end)
	rstLayout:SetPoint("BOTTOMLEFT", 14, 12)

	local rstPos = MakeSmallBtn(f, 100, 22, "Reset Position", function()
		local db = GetDB()
		db.pos = nil
		db.collapsed = false
		if dockFrame then
			dockFrame:ClearAllPoints()
			dockFrame:SetPoint("TOP", UIParent, "TOP", 0, -4)
		end
		ND:Layout()
	end)
	rstPos:SetPoint("LEFT", rstLayout, "RIGHT", 6, 0)

	local doneBtn = MakeSmallBtn(f, 96, 22, "Close", function()
		f:Hide()
	end)
	doneBtn:SetPoint("BOTTOMRIGHT", -14, 12)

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
	b:SetSize(172, 22)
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
		m:SetSize(180, 128)
		m:SetFrameStrata("FULLSCREEN_DIALOG")
		m:SetToplevel(true)
		m:SetClampedToScreen(true)
		m:EnableMouse(true)
		SetBoxTbl(m, C_BG, C_BDR_HI)
		AddTopStripe(m, 1)
		tinsert(UISpecialFrames, "NerdsDockMenu")

		m.btnSettings = MakeMenuRow(m, -5, "Settings (Rows & Icons)...", function()
			m:Hide()
			ND:ToggleSettings()
		end)
		m.btnCombat = MakeMenuRow(m, -29, "Hide in Combat", function()
			local db = GetDB()
			db.hideInCombat = not db.hideInCombat
			RefreshMenu()
			RefreshSettings()
			UpdateVisibility()
		end)
		m.btnFade = MakeMenuRow(m, -53, "Mouseover Fade", function()
			local db = GetDB()
			db.mouseoverFade = not db.mouseoverFade
			RefreshMenu()
			RefreshSettings()
			UpdateVisibility()
		end)
		m.btnCol = MakeMenuRow(m, -77, "Collapse Bar", function()
			local db = GetDB()
			db.collapsed = not db.collapsed
			ND:Layout()
			RefreshMenu()
		end)
		MakeMenuRow(m, -101, "Reset Top-Center", function()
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
	SetBoxTbl(f, C_DOCK_BG, C_BORDER)
	AddTopStripe(f, 1)

	local db = GetDB()
	if db.pos then
		f:SetPoint(db.pos.p or "TOP", UIParent, db.pos.rp or "TOP", db.pos.x or 0, db.pos.y or -4)
	else
		f:SetPoint("TOP", UIParent, "TOP", 0, -4)
	end

	-- Drawer Handle (Left-Click: Collapse/Expand, Right-Click: Menu, Shift+Click: Settings, Drag: Move)
	local h = CreateFrame("Button", nil, f)
	h:SetSize(HANDLE_W, 20)
	h:SetPoint("TOPLEFT", 1, -1)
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
		elseif IsShiftKeyDown() then
			ND:ToggleSettings()
		else
			local cur = GetDB()
			cur.collapsed = not cur.collapsed
			ND:Layout()
		end
	end)
	h:SetScript("OnEnter", function(self)
		self:SetBackdropColor(0.14, 0.16, 0.21, 1)
		local cur = GetDB()
		local rTxt = (cur.rows == "VERTICAL") and "Vertical" or (tostring(cur.rows) .. " Row(s)")
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine("|cff38bdf8NerdsDock|r", 1, 1, 1)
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
		self:SetBackdropColor(0.08, 0.09, 0.12, 1)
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

				-- Subtle hover highlight texture (underneath icon & pill)
				local hoverBg = slot:CreateTexture(nil, "BACKGROUND")
				hoverBg:SetAllPoints(slot)
				hoverBg:SetTexture(WHITE_TEX)
				hoverBg:SetVertexColor(0.14, 0.15, 0.20, 0.80)
				hoverBg:Hide()
				slot.hoverBg = hoverBg

				-- Custom / Mode Icon overlay
				local ic = slot:CreateTexture(nil, "ARTWORK")
				ic:SetSize(14, 14)
				ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				ic:Hide()
				slot.customIcon = ic

				-- Word Icon overlay (2-letter monogram: 1st blue, 2nd white)
				local wFS = slot:CreateFontString(nil, "OVERLAY")
				wFS:SetFont(FONT_PATH, 11.5, "")
				wFS:SetPoint("CENTER", slot, "CENTER", 0, 0)
				wFS:SetShadowOffset(1, -1)
				wFS:SetShadowColor(0, 0, 0, 0.90)
				wFS:Hide()
				slot.wordFS = wFS

				NeutralizePillLook(pill, target, slot)
				pill:SetParent(slot)
				pill:ClearAllPoints()
				pill:SetAllPoints(slot)
				pill:SetFrameLevel(slot:GetFrameLevel() + 2)
				pill:Show()

				dockedById[target.id] = { slot = slot, pill = pill, target = target }
			end
		end
	end

	self:Layout()
	if RefreshSettings then RefreshSettings() end
end

-- Apply Icon & Pill Visuals Inside One Slot -------------------------

local function StyleSlotContents(entry, displayMode)
	local slot   = entry.slot
	local pill   = entry.pill
	local target = entry.target
	local tex, isCustom = ResolveIconTexture(target.id)

	if displayMode == "WORDS" then
		-- Sleek 2-letter word icon tile (1st letter blue, 2nd white), keeping pill click & tooltip live!
		pill:SetAlpha(0)
		pill:ClearAllPoints()
		pill:SetAllPoints(slot)
		slot.customIcon:Hide()
		local coloredWord, rawWord = ResolveWordBadge(target.id)
		slot.wordFS:SetText(coloredWord)
		slot.wordFS:Show()
		return (#rawWord >= 3) and 34 or 28
	end

	if slot.wordFS then slot.wordFS:Hide() end

	if displayMode == "ICON_ONLY" then
		-- Hide pill visuals while keeping its click + hover tooltip 100% active!
		pill:SetAlpha(0)
		pill:ClearAllPoints()
		pill:SetAllPoints(slot)
		slot.customIcon:SetSize(16, 16)
		slot.customIcon:ClearAllPoints()
		slot.customIcon:SetPoint("CENTER", slot, "CENTER", 0, 0)
		slot.customIcon:SetTexture(tex)
		slot.customIcon:Show()
		return 28
	end

	-- Visible text modes (DEFAULT or ICON_TEXT)
	pill:SetAlpha(1)

	local showCustomIcon = (displayMode == "ICON_TEXT") or isCustom
	if target.hasNativeIcon then
		-- ItemSense already has pill.icon at LEFT (5,0) with text anchored to it!
		if isCustom then
			if pill.icon then pill.icon:SetAlpha(0) end
			slot.customIcon:SetSize(14, 14)
			slot.customIcon:ClearAllPoints()
			slot.customIcon:SetPoint("LEFT", slot, "LEFT", 5, 0)
			slot.customIcon:SetTexture(tex)
			slot.customIcon:Show()
		else
			if pill.icon then pill.icon:SetAlpha(1) end
			slot.customIcon:Hide()
		end
		pill:ClearAllPoints()
		pill:SetAllPoints(slot)
		return target.width
	end

	if showCustomIcon then
		slot.customIcon:SetSize(14, 14)
		slot.customIcon:ClearAllPoints()
		slot.customIcon:SetPoint("LEFT", slot, "LEFT", 5, 0)
		slot.customIcon:SetTexture(tex)
		slot.customIcon:Show()

		pill:ClearAllPoints()
		pill:SetPoint("TOPLEFT", slot, "TOPLEFT", 18, 0)
		pill:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 0, 0)
		return target.width + 18
	else
		slot.customIcon:Hide()
		pill:ClearAllPoints()
		pill:SetAllPoints(slot)
		return target.width
	end
end

-- Master Multi-Row / Vertical Layout Engine -------------------------

function ND:Layout()
	if not dockFrame then return end
	local db = GetDB()
	local mode = db.displayMode or "DEFAULT"
	local cellH = (mode == "ICON_ONLY" or mode == "WORDS") and 24 or 20

	dockFrame:SetScale(db.scale or 1.0)

	-- Build ordered visible list & hide excluded entries
	local visible = {}
	local visSet  = {}
	for i = 1, #db.order do
		local id = db.order[i]
		local entry = dockedById[id]
		if entry then
			if not db.hidden[id] then
				tinsert(visible, entry)
				visSet[id] = true
			else
				entry.slot:Hide()
			end
		end
	end

	-- Collapsed drawer state
	if db.collapsed or #visible == 0 then
		for _, entry in pairs(dockedById) do
			entry.slot:Hide()
		end
		HideUnusedDividers(1)
		handleBtn:ClearAllPoints()
		handleBtn:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", 1, -1)
		if db.rows == "VERTICAL" then
			handleBtn:SetSize(HANDLE_W, VHANDLE_H)
			handleBtn.fs:SetText("|cff38bdf8+|r")
			dockFrame:SetSize(HANDLE_W + 2, VHANDLE_H + 2)
		else
			handleBtn:SetSize(HANDLE_W, cellH)
			handleBtn.fs:SetText("|cff38bdf8»|r")
			dockFrame:SetSize(HANDLE_W + 2, cellH + 2)
		end
		UpdateVisibility()
		return
	end

	-- Pre-style all visible slots & compute natural widths
	local widths = {}
	local maxW = 0
	for i = 1, #visible do
		local w = StyleSlotContents(visible[i], mode)
		widths[i] = w
		if w > maxW then maxW = w end
	end

	local divIdx = 1

	-- LAYOUT A: VERTICAL STACK (1 Column, Handle on Top)
	if db.rows == "VERTICAL" then
		local colW = max(HANDLE_W, maxW)
		handleBtn:ClearAllPoints()
		handleBtn:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", 1, -1)
		handleBtn:SetSize(colW, VHANDLE_H)
		handleBtn.fs:SetText("|cff38bdf8-|r")

		local yCursor = 1 + VHANDLE_H
		for i = 1, #visible do
			local d = AcquireDivider(divIdx); divIdx = divIdx + 1
			d:SetSize(colW - 4, 1)
			d:SetPoint("TOPLEFT", dockFrame, "TOPLEFT", 3, -yCursor)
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
		handleBtn.fs:SetText("|cff38bdf8«|r")

		local xCursor = 1 + HANDLE_W
		for i = 1, #visible do
			local d = AcquireDivider(divIdx); divIdx = divIdx + 1
			d:SetSize(1, cellH - 4)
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
	handleBtn.fs:SetText("|cff38bdf8«|r")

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
