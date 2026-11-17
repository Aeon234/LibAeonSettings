-- The edit session's screen: the tint, the grid, the toolbar and the Escape key. Built on first use.

local lib = LibStub("LibAeonSettings-1.0")
if not lib.loading then
	return
end

local L = lib.L

local GRID_SPACING = 32
lib.GRID_SPACING = GRID_SPACING -- snapping's lines fall on the grid's
local TOOLBAR_HEIGHT = 52
local TOOLBAR_PADDING = 16  -- left and right, around the centered row of controls
local TOOLBAR_GAP = 8       -- between any two controls, the separator included
local BUTTON_HEIGHT = 28  -- the three-slice button art's own height
local TOGGLE_HEIGHT = 40
local SCALE_MIN, SCALE_MAX, SCALE_STEP = 1, 1.5, 0.1
local SCALE_BUTTON_WIDTH = 28
local TOOLBAR_CLEARANCE = 6  -- space kept between the toolbar's opening spot and any mover
local TOOLBAR_SPOT_STEP = 16 -- step when looking down the screen for a free spot
local TOOLBAR_DOCK_GAP = 4 -- docked, the toolbar's distance below the screen's top: its art's 3-unit border and 1
local ACCENT = { 0.84, 0.67, 0.36 }
local TINT = { 0.03, 0.023, 0.018, 0.25 } -- 25 %
local GRID_MODES = { DIMMED = "BRIGHT", BRIGHT = "OFF", OFF = "DIMMED" }
local GRID_LABELS = { DIMMED = L.DIMMED, BRIGHT = L.BRIGHT, OFF = L.OFF }
-- The outlined grid in gold, its inner lines faint when Dimmed and full when Bright.
local GRID_ICONS = { DIMMED = "icon-grid-dim", BRIGHT = "icon-grid-bright" }
local ICON_ON, ICON_OFF = lib.COLOR.accent, { 0.62, 0.62, 0.62 }
local ICON_ALPHA_ON, ICON_ALPHA_OFF, ICON_ALPHA_HOVER = 0.8, 0.45, 1
-- Clicks in edit mode use the checkbox sounds, off when a toggle turns off.
local SOUND_ON = SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
local SOUND_OFF = SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF

-- Every script calls through the library at run time, so a newer copy's code runs on frames an older copy built.
lib.EditUIHandlers = lib.EditUIHandlers or {}
local Handlers = lib.EditUIHandlers

local function Texture(name)
	return lib.mediaPath .. "Textures\\" .. name
end

---Height of the strip between the top of the game's window and UIParent's top, in UIParent units. It is the
---display's notch when the client moves UIParent down to avoid it (C_UI.ShouldUIParentAvoidNotch), else 0.
function lib:TopInset()
	local worldTop, uiTop = WorldFrame:GetTop(), UIParent:GetTop()
	if not worldTop or not uiTop then
		return 0
	end
	local scale = UIParent:GetEffectiveScale()

	return math.max(0, (worldTop * WorldFrame:GetEffectiveScale() - uiTop * scale) / scale)
end

-- Grid ---------------------------------------------------------------------------------------------------------

---@return number pixel one screen pixel in UIParent's units
function lib:PixelSize()
	return PixelUtil.GetPixelToUIUnitFactor() / UIParent:GetEffectiveScale()
end

local function GridLine(grid, index)
	local line = grid.lines[index]
	if not line then
		line = grid:CreateTexture(nil, "BACKGROUND")
		grid.lines[index] = line
	end
	line:ClearAllPoints()
	line:Show()

	return line
end

function lib:RefreshGrid()
	local grid = self.ui and self.ui.grid
	if not grid then
		return
	end
	for _, line in ipairs(grid.lines) do
		line:Hide()
	end
	local mode = self:GetPreference("grid")
	if mode == "OFF" then
		return
	end

	local alpha = mode == "BRIGHT" and 0.3 or 0.15
	local width, height = UIParent:GetWidth(), UIParent:GetHeight()
	-- The grid stays centered on UIParent and also covers the strip above it (a display's notch area).
	local inset = self:TopInset()
	local lineHeight = height + 2 * inset
	local thickness = PixelUtil.GetNearestPixelSize(1, UIParent:GetEffectiveScale(), 1)
	local pixel = self:PixelSize()
	local count = 0
	-- Each line starts on a screen pixel, so every line is equally sharp whatever the UI scale.
	local function Add(vertical, offset, lineAlpha, length, r, g, b)
		count = count + 1
		local line = GridLine(grid, count)
		line:SetColorTexture(r or ACCENT[1], g or ACCENT[2], b or ACCENT[3], lineAlpha)
		local start = lib.Geometry.PixelLineStart((vertical and width or height) / 2 + offset, thickness, pixel)
		if vertical then
			line:SetSize(thickness, length or lineHeight)
			line:SetPoint("LEFT", grid, "LEFT", start, 0)
		else
			line:SetSize(length or width, thickness)
			line:SetPoint("BOTTOM", grid, "BOTTOM", 0, start)
		end
	end

	for offset = GRID_SPACING, width / 2, GRID_SPACING do
		Add(true, offset, alpha)
		Add(true, -offset, alpha)
	end
	for offset = GRID_SPACING, height / 2 + inset, GRID_SPACING do
		Add(false, offset, alpha)
		if offset <= height / 2 then
			Add(false, -offset, alpha)
		end
	end
	local centerAlpha = math.min(0.6, alpha * 3)
	Add(true, 0, centerAlpha)
	Add(false, 0, centerAlpha)
	Add(true, 0, 0.5, 40, 1, 1, 1)
	Add(false, 0, 0.5, 40, 1, 1, 1)
end

-- Toolbar ------------------------------------------------------------------------------------------------------

local function PaintToggle(toggle, on, label, hovered, iconOn)
	toggle.icon:SetTexture(Texture(on and (iconOn or toggle.iconOn) or toggle.iconOff))
	toggle.icon:SetVertexColor(unpack(on and ICON_ON or ICON_OFF))
	toggle.icon:SetAlpha(hovered and ICON_ALPHA_HOVER or on and ICON_ALPHA_ON or ICON_ALPHA_OFF)
	toggle.state:SetText(label)
	toggle.state:SetTextColor(unpack(on and ICON_ON or ICON_OFF))
end

local function CreateToggle(toolbar, name, iconName, onClick, tooltip, isOn)
	local toggle = CreateFrame("Button", nil, toolbar)
	toggle:SetHeight(TOGGLE_HEIGHT)
	toggle.iconOn, toggle.iconOff = "icon-" .. iconName .. "-on", "icon-" .. iconName .. "-off"
	toggle.icon = toggle:CreateTexture(nil, "ARTWORK")
	toggle.icon:SetSize(28, 28)
	toggle.icon:SetPoint("LEFT", 6, 0)
	toggle.name = toggle:CreateFontString(nil, "OVERLAY")
	lib:SetType(toggle.name, "caption")
	toggle.name:SetPoint("TOPLEFT", toggle.icon, "TOPRIGHT", 8, 0)
	toggle.name:SetText(name)
	toggle.state = toggle:CreateFontString(nil, "OVERLAY")
	lib:SetType(toggle.state, "caption", "accent")
	toggle.state:SetPoint("TOPLEFT", toggle.name, "BOTTOMLEFT", 0, -2)
	toggle:SetScript("OnClick", function(self) Handlers.ToggleClick(self) end)
	toggle:SetScript("OnEnter", function(self) Handlers.ToggleHover(self, true) end)
	toggle:SetScript("OnLeave", function(self) Handlers.ToggleHover(self, false) end)
	toggle.onClick = onClick
	toggle.tooltip = tooltip
	toggle.isOn = isOn

	return toggle
end

function Handlers.ToggleClick(toggle)
	toggle.onClick()
	PlaySound((not toggle.isOn or toggle.isOn()) and SOUND_ON or SOUND_OFF)
	lib:RefreshToolbar()
end

---Shows a toolbar control's name and what it does, below the toolbar.
local function ShowTooltip(control, title, text)
	if not text then
		return
	end
	local _, centerY = lib.ui.toolbar:GetCenter()
	local low = centerY and centerY * lib.ui.toolbar:GetScale() < UIParent:GetHeight() / 2
	GameTooltip:SetOwner(control, low and "ANCHOR_TOP" or "ANCHOR_BOTTOM")
	GameTooltip:SetText(title, 1, 0.82, 0)
	GameTooltip:AddLine(text, 1, 1, 1, true)
	GameTooltip:Show()
end

function Handlers.ToggleHover(toggle, hovered)
	toggle.hovered = hovered
	if hovered then
		ShowTooltip(toggle, toggle.name:GetText(), toggle.tooltip)
	else
		GameTooltip:Hide()
	end
	lib:RefreshToolbar()
end

local function CreateButton(toolbar, text, onClick, tooltip, template)
	local button = CreateFrame("Button", nil, toolbar, template or "SharedButtonSmallTemplate")
	button:SetText(text)
	button:SetHeight(BUTTON_HEIGHT)
	button:SetScript("OnClick", onClick)
	button:HookScript("OnEnter", function(self) ShowTooltip(self, self.tooltipTitle or text, tooltip) end)
	button:HookScript("OnLeave", function() GameTooltip:Hide() end)

	return button
end

local function CreateToolbar()
	local toolbar = CreateFrame("Frame", nil, UIParent)
	toolbar:SetFrameStrata("FULLSCREEN_DIALOG")
	toolbar:SetHeight(TOOLBAR_HEIGHT)
	toolbar:EnableMouse(true)
	toolbar:SetMovable(true)
	toolbar:SetClampedToScreen(true)
	toolbar:RegisterForDrag("LeftButton")
	toolbar:SetScript("OnDragStart", function(self) Handlers.ToolbarDragStart(self) end)
	toolbar:SetScript("OnDragStop", function(self) Handlers.ToolbarDragStop(self) end)

	-- The same art as the menus.
	lib:ApplyPanelArt(toolbar)

	toolbar.exit = CreateButton(toolbar, L.EXIT, function() lib:RequestClose(false) end, L.TIP_EXIT)
	toolbar.save = CreateButton(toolbar, L.SAVE_AND_EXIT, function() lib:RequestClose(true) end, L.TIP_SAVE)
	toolbar.separator = toolbar:CreateTexture(nil, "ARTWORK")
	toolbar.separator:SetColorTexture(1, 1, 1, 0.12)
	toolbar.separator:SetSize(1, 30)
	toolbar.buttons = { toolbar.exit, toolbar.save }
	toolbar.grid = CreateToggle(toolbar, L.GRID_LINES, "grid", function()
		lib:SetPreference("grid", GRID_MODES[lib:GetPreference("grid")] or "DIMMED")
		lib:RefreshGrid()
	end, L.TIP_GRID, function() return lib:GetPreference("grid") ~= "OFF" end)
	toolbar.fill = CreateToggle(toolbar, L.MOVER_FILL, "dark-overlays", function()
		lib:SetPreference("fill", not lib:GetPreference("fill"))
		lib:RefreshMovers()
	end, L.TIP_FILL, function() return lib:GetPreference("fill") end)
	toolbar.snap = CreateToggle(toolbar, L.SNAP_ELEMENTS, "snap", function()
		lib:SetPreference("snap", not lib:GetPreference("snap"))
	end, L.TIP_SNAP, function() return lib:GetPreference("snap") end)
	toolbar.coordinates = CreateToggle(toolbar, L.COORDINATES, "coordinates", function()
		lib:SetPreference("coordinates", not lib:GetPreference("coordinates"))
		lib:RefreshMovers()
	end, L.TIP_COORDINATES, function() return lib:GetPreference("coordinates") end)
	toolbar.hoverBar = CreateToggle(toolbar, L.HOVER_TOP_BAR, "hover-top-bar", function()
		lib:SetPreference("hoverBar", not lib:GetPreference("hoverBar"))
		lib:RefreshEffects()
	end, L.TIP_HOVER_TOP_BAR, function() return lib:GetPreference("hoverBar") end)
	toolbar.addons = CreateToggle(toolbar, L.ADDONS, "addons", function() lib:ToggleAddonsWindow() end, L.TIP_ADDONS,
		function() return lib:IsAddonsWindowShown() end)
	toolbar.toggles = { toolbar.grid, toolbar.fill, toolbar.snap, toolbar.coordinates,
		toolbar.hoverBar, toolbar.addons }

	-- Toolbar scale, 100 to 150 percent in steps of 10.
	local function Scale(delta)
		PlaySound(SOUND_ON)
		local scale = lib:GetPreference("toolbarScale") or SCALE_MIN
		scale = math.max(SCALE_MIN, math.min(SCALE_MAX, Round((scale + delta) * 10) / 10))
		lib:SetPreference("toolbarScale", scale)
		lib:RefreshToolbar()
	end
	toolbar.smaller = CreateButton(toolbar, "-", function() Scale(-SCALE_STEP) end, L.TIP_SMALLER,
		"SharedButtonExtraSmallTemplate")
	toolbar.smaller.tooltipTitle = L.TOOLBAR_SMALLER
	toolbar.larger = CreateButton(toolbar, "+", function() Scale(SCALE_STEP) end, L.TIP_LARGER,
		"SharedButtonExtraSmallTemplate")
	toolbar.larger.tooltipTitle = L.TOOLBAR_LARGER

	return toolbar
end

function lib:RefreshToolbar()
	local toolbar = self.ui and self.ui.toolbar
	if not toolbar then
		return
	end
	local mode = self:GetPreference("grid")
	PaintToggle(toolbar.grid, mode ~= "OFF", GRID_LABELS[mode] or L.DIMMED, toolbar.grid.hovered, GRID_ICONS[mode])
	local fill = self:GetPreference("fill")
	PaintToggle(toolbar.fill, fill, fill and L.ON or L.OFF, toolbar.fill.hovered)
	local snap = self:GetPreference("snap")
	PaintToggle(toolbar.snap, snap, snap and L.ON or L.OFF, toolbar.snap.hovered)
	local coordinates = self:GetPreference("coordinates")
	PaintToggle(toolbar.coordinates, coordinates, coordinates and L.ON or L.OFF, toolbar.coordinates.hovered)
	local hoverBar = self:GetPreference("hoverBar")
	PaintToggle(toolbar.hoverBar, hoverBar, hoverBar and L.ON or L.OFF, toolbar.hoverBar.hovered)
	local shownCount, total = self:ShownAddonCount()
	PaintToggle(toolbar.addons, true, L.ADDONS_SHOWN:format(shownCount, total), toolbar.addons.hovered)
	-- The Addons toggle appears only when more than one addon registered placement.
	toolbar.addons:SetShown(total > 1)

	-- Every button and every toggle takes the width of the widest of its kind, the toggles measured over all their
	-- states, so nothing shifts when a state changes; the row is centered with equal padding.
	-- Measured once per addon count and kept: measuring again at another scale gives slightly different text
	-- widths, which would make the bar change width while it is used.
	if toolbar.measuredFor ~= total then
		toolbar.measuredFor = total
		local buttonWidth = 0
		for _, button in ipairs(toolbar.buttons) do
			buttonWidth = math.max(buttonWidth, button:GetFontString():GetStringWidth() + 30)
		end
		local toggleWidth = 0
		for _, toggle in ipairs(toolbar.toggles) do
			local current = toggle.state:GetText()
			local labelWidth = math.max(toggle.name:GetStringWidth(), toggle.state:GetStringWidth())
			for _, state in ipairs({ L.ON, L.OFF, L.DIMMED, L.BRIGHT, L.ADDONS_SHOWN:format(total, total) }) do
				toggle.state:SetText(state)
				labelWidth = math.max(labelWidth, toggle.state:GetStringWidth())
			end
			toggle.state:SetText(current)
			toggleWidth = math.max(toggleWidth, 6 + 28 + 8 + labelWidth + 10)
		end
		toolbar.buttonWidth, toolbar.toggleWidth = math.ceil(buttonWidth), math.ceil(toggleWidth)
	end
	local buttonWidth, toggleWidth = toolbar.buttonWidth, toolbar.toggleWidth

	local x = TOOLBAR_PADDING
	local function Place(region, width)
		region:ClearAllPoints()
		region:SetPoint("LEFT", toolbar, "LEFT", x, 0)
		x = x + width + TOOLBAR_GAP
	end
	for _, button in ipairs(toolbar.buttons) do
		button:SetWidth(buttonWidth)
		Place(button, buttonWidth)
	end
	Place(toolbar.separator, 1)
	for _, toggle in ipairs(toolbar.toggles) do
		if toggle:IsShown() then
			toggle:SetWidth(toggleWidth)
			Place(toggle, toggleWidth)
		end
	end
	local scale = self:GetPreference("toolbarScale") or SCALE_MIN
	for _, button in ipairs({ toolbar.smaller, toolbar.larger }) do
		button:SetSize(SCALE_BUTTON_WIDTH, BUTTON_HEIGHT)
		Place(button, SCALE_BUTTON_WIDTH)
	end
	toolbar.smaller:SetEnabled(scale > SCALE_MIN)
	toolbar.larger:SetEnabled(scale < SCALE_MAX)
	toolbar:SetScale(scale)
	toolbar:SetWidth(x - TOOLBAR_GAP + TOOLBAR_PADDING)
end

-- Screen -------------------------------------------------------------------------------------------------------

function Handlers.KeyDown(frame, key)
	if InCombatLockdown() then
		return
	end
	if key ~= "ESCAPE" then
		frame:SetPropagateKeyboardInput(not lib:NudgeSelected(key))
		return
	end
	frame:SetPropagateKeyboardInput(false)
	if StaticPopup_Visible("LIBAEONSETTINGS_EDIT_EXIT") then
		StaticPopup_Hide("LIBAEONSETTINGS_EDIT_EXIT")
		return
	end
	if lib.menuPanels and lib.menuPanels.flyout and lib.menuPanels.flyout:IsShown() then
		lib:CloseFlyout()
		lib:ShowGuides(nil, nil)
		return
	end
	if lib.session.pick then
		lib:EndPick()
		return
	end
	if lib:CloseAddonsWindow() then
		return
	end
	if lib:CloseMenus() then
		lib:RefreshMovers()
		return
	end
	-- On top of Blizzard's Edit Mode, Escape goes on to the game, which closes Blizzard's Edit Mode.
	if lib.session.overlay then
		frame:SetPropagateKeyboardInput(true)
		return
	end
	lib:RequestClose(false)
end

local function BuildEditUI()
	local ui = {}

	ui.screen = CreateFrame("Frame", nil, UIParent)
	ui.screen:SetFrameStrata("FULLSCREEN")
	ui.screen:SetAllPoints(UIParent)
	ui.screen:EnableKeyboard(true)
	ui.screen:SetScript("OnKeyDown", function(self, key) Handlers.KeyDown(self, key) end)

	ui.tint = ui.screen:CreateTexture(nil, "BACKGROUND", nil, -8)
	ui.tint:SetAllPoints(WorldFrame) -- the whole window, including a notch strip above UIParent
	ui.tint:SetColorTexture(unpack(TINT))

	ui.grid = CreateFrame("Frame", nil, ui.screen)
	ui.grid:SetAllPoints()
	ui.grid.lines = {}

	ui.guideLayer = CreateFrame("Frame", nil, ui.screen)
	ui.guideLayer:SetAllPoints()
	ui.guideLayer:SetFrameLevel(ui.screen:GetFrameLevel() + 5)

	ui.pickDim = ui.guideLayer:CreateTexture(nil, "ARTWORK")
	ui.pickDim:SetAllPoints(UIParent)
	ui.pickDim:SetColorTexture(0, 0, 0, 1)
	ui.pickDim:Hide()

	ui.moverLayer = CreateFrame("Frame", nil, ui.screen)
	ui.moverLayer:SetAllPoints()
	ui.moverLayer:SetFrameLevel(ui.screen:GetFrameLevel() + 10)

	ui.toolbar = CreateToolbar()

	return ui
end

function lib:LayoutTopInset()
	self:PlaceToolbar()
end

---Places the toolbar. Docked, it hangs just inside the top of the screen (below a notch strip) with its whole
---border; `ui.toolbarSlide` raises it during the opening sequence. Once placed elsewhere or dragged
---(`ui.toolbarSpot`, its bottom left in UIParent units) it stays there.
function lib:PlaceToolbar()
	local ui = self.ui
	if not ui then
		return
	end
	local toolbar = ui.toolbar
	local scale = toolbar:GetScale()
	toolbar:ClearAllPoints()
	if ui.toolbarSpot then
		toolbar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", ui.toolbarSpot.left / scale, ui.toolbarSpot.bottom / scale)
	else
		toolbar:SetPoint("TOP", UIParent, "TOP", 0, (ui.toolbarSlide or 0) / scale - TOOLBAR_DOCK_GAP)
	end
end

---How far above its docked place the toolbar must start to be wholly out of view, notch strip included.
function lib:ToolbarHiddenOffset()
	local scale = self.ui.toolbar:GetScale()

	return (TOOLBAR_HEIGHT + TOOLBAR_DOCK_GAP + 8) * scale + self:TopInset()
end

local function Overlaps(aLeft, aBottom, aRight, aTop, bLeft, bBottom, bRight, bTop)
	return aLeft < bRight and aRight > bLeft and aBottom < bTop and aTop > bBottom
end

---Chooses where the toolbar opens: docked at the top when no shown mover lies there, else the highest free spot
---down the middle of the screen, else docked anyway. Returns nil for docked, or the spot's bottom left.
function lib:FindToolbarSpot()
	local ui = self.ui
	local scale = ui.toolbar:GetScale()
	local width, height = ui.toolbar:GetWidth() * scale, TOOLBAR_HEIGHT * scale
	local parentWidth, parentHeight = UIParent:GetWidth(), UIParent:GetHeight()
	local left = (parentWidth - width) / 2
	local rects = {}
	for _, mover in pairs(ui.movers or {}) do
		if mover:IsShown() and mover:GetLeft() then
			table.insert(rects, { mover:GetLeft() - TOOLBAR_CLEARANCE, mover:GetBottom() - TOOLBAR_CLEARANCE,
				mover:GetRight() + TOOLBAR_CLEARANCE, mover:GetTop() + TOOLBAR_CLEARANCE })
		end
	end
	local function Free(bottom)
		for _, rect in ipairs(rects) do
			if Overlaps(left, bottom, left + width, bottom + height, rect[1], rect[2], rect[3], rect[4]) then
				return false
			end
		end

		return true
	end
	if Free(parentHeight - height - TOOLBAR_DOCK_GAP * scale) then
		return nil
	end
	for bottom = parentHeight - height - TOOLBAR_SPOT_STEP, 0, -TOOLBAR_SPOT_STEP do
		if Free(bottom) then
			return { left = left, bottom = bottom }
		end
	end

	return nil
end

-- The toolbar's background can be dragged to move it anywhere on screen for the rest of the session.
function Handlers.ToolbarDragStart(toolbar)
	if InCombatLockdown() then
		return
	end
	toolbar:SetDontSavePosition(true)
	toolbar:StartMoving()
end

function Handlers.ToolbarDragStop(toolbar)
	toolbar:StopMovingOrSizing()
	local scale = toolbar:GetScale()
	lib.ui.toolbarSpot = { left = toolbar:GetLeft() * scale, bottom = toolbar:GetBottom() * scale }
	lib:PlaceToolbar()
end

-- Display changes resize UIParent and re-anchor frames after the event, so the screen is laid out again on the
-- next frame and once more shortly after.
local function RelayoutEditScreen()
	if lib.session.open and not lib.session.paused then
		lib:LayoutTopInset()
		lib:RefreshGrid()
		lib:RefreshMovers()
	end
end

---Shows edit mode's screen. `opening`: true plays the opening sequence with the toolbar placed afresh; "return"
---fades it all back in where it was (after combat). A closing still running turns around where it is.
function lib:ShowEditUI(opening)
	self.ui = self.ui or BuildEditUI()
	local ui = self.ui
	if self.session.overlay then
		self:ShowOverlayUI()
		return
	end
	ui.screen:SetFrameStrata("FULLSCREEN")
	ui.tint:Show()
	ui.grid:Show()
	local resumeAt = self:StopClosing()
	local placeToolbar = opening == true and not resumeAt
	if placeToolbar then
		ui.toolbarSpot = nil
	end
	if opening then
		self:PrepareOpening()
	else
		self:StopOpening()
	end
	ui.screen:Show()
	self.editLayoutEvents:RegisterEvent("UI_SCALE_CHANGED")
	self.editLayoutEvents:RegisterEvent("DISPLAY_SIZE_CHANGED")
	self.editLayoutEvents:RegisterEvent("NOTCHED_DISPLAY_MODE_CHANGED")
	self:RefreshGrid()
	self:RefreshToolbar()
	self:RefreshMovers()
	if placeToolbar then
		ui.toolbarSpot = self:FindToolbarSpot()
	end
	self:LayoutTopInset()
	ui.toolbar:Show()
	self:RefreshEffects()
	self:WatchShift(true)
	if opening then
		self:PlayOpening(resumeAt, opening == "return" or resumeAt ~= nil)
	end
end

---Hides edit mode's screen: with `animated`, the opening sequence runs backward first and the movers stay as they
---were while it does. `after` runs once the screen is gone.
---@param animated boolean?
---@param after function?
function lib:HideEditUI(animated, after)
	local ui = self.ui
	if not ui then
		return
	end
	self:HideFirstTip()
	self:WatchShift(false)
	self:CloseAddonsWindow()
	if animated and ui.screen:IsShown() and not self.session.overlay then
		self:PlayClosing(function()
			lib:FinishHideEditUI()
			if after then
				after()
			end
		end)
		return
	end
	self:StopClosing()
	self:FinishHideEditUI()
	if after then
		after()
	end
end

---The overlay's screen: movers above Blizzard's selection boxes and below its Edit Mode window and dialogs, with no
---tint, grid, toolbar or opening sequence.
function lib:ShowOverlayUI()
	local ui = self.ui
	-- After combat, the session's return shows it again.
	if not self:IsNativeEditModeOpen() or self.session.paused or InCombatLockdown() then
		return
	end
	self:StopClosing()
	self:StopOpening()
	ui.screen:SetFrameStrata("HIGH")
	ui.tint:Hide()
	ui.grid:Hide()
	ui.toolbar:Hide()
	ui.screen:Show()
	self.editLayoutEvents:RegisterEvent("UI_SCALE_CHANGED")
	self.editLayoutEvents:RegisterEvent("DISPLAY_SIZE_CHANGED")
	self:RefreshMovers()
	self:RefreshEffects()
end

function lib:FinishHideEditUI()
	self:StopOpening()
	self.ui.screen:Hide()
	self.ui.toolbar:Hide()
	self.editLayoutEvents:UnregisterAllEvents()
	self:RefreshEffects()
	self:RefreshMovers()
end

-- The grid follows UI scale and resolution changes while edit mode's screen shows; its events are registered only then.
local layoutEvents = lib.editLayoutEvents or CreateFrame("Frame")
lib.editLayoutEvents = layoutEvents
layoutEvents:SetScript("OnEvent", function()
	RelayoutEditScreen()
	C_Timer.After(0, RelayoutEditScreen)
	C_Timer.After(0.25, RelayoutEditScreen)
end)
