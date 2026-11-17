-- Blizzard's Edit Mode: switching from it into the library's edit mode and back, and the overlay, which shows
-- addons' movers on top of it with their changes saved and reverted along with Blizzard's.

local lib = LibStub("LibAeonSettings-1.0")
if not lib.loading then
	return
end

local L = lib.L

lib.NativeEditModeHandlers = lib.NativeEditModeHandlers or {}
local Handlers = lib.NativeEditModeHandlers

---@return boolean
function lib:IsNativeEditModeOpen()
	local manager = EditModeManagerFrame

	return manager ~= nil and manager:IsShown() and manager:IsEditModeActive() == true
end

-- A session opened by a switch returns here on leaving.
lib.NativeReturn = lib.NativeReturn or { Open = function() lib.NativeEditModeHandlers.Return() end }

function Handlers.Return()
	local manager = EditModeManagerFrame
	if manager and not InCombatLockdown() and manager:CanEnterEditMode() then
		ShowUIPanel(manager)
	end
end

---Closes Blizzard's Edit Mode through its own close path, which asks first when it has unsaved changes, and opens
---the library's edit mode from `addonName` once it has closed. `onOpen` runs once the session is open.
---@param addonName string
---@param onOpen fun(session: LibAeonSettingsSession)?
function lib:SwitchFromNative(addonName, onOpen)
	if self.nativeSwitch then
		return
	end
	if InCombatLockdown() then
		UIErrorsFrame:AddMessage(L.COMBAT_REFUSED, lib:GetColor("destructive"))
		return
	end
	self.nativeSwitch = { addonName = addonName, onOpen = onOpen }
	EditModeManagerFrame.onCloseCallback()
end

function Handlers.Hidden()
	if lib.nativePanel then
		lib.nativePanel:Hide()
	end
	local switch = lib.nativeSwitch
	lib.nativeSwitch = nil
	local overlay = lib.session.open and lib.session.overlay
	-- Hidden while still active: Quick Keybind mode or a hide-and-lock, not a close. The overlay waits for it.
	if EditModeManagerFrame:IsEditModeActive() then
		if overlay then
			lib:HideEditUI()
		end
		return
	end
	if switch then
		C_Timer.After(0, function()
			local function Opened(session)
				if switch.onOpen then
					switch.onOpen(session)
				end
				session.returnTo = lib.NativeReturn
			end
			if lib.session.open and lib.session.overlay then
				lib:PromoteOverlay(switch.addonName, Opened)
			else
				lib:OpenEditMode(switch.addonName, Opened)
			end
		end)
	elseif overlay then
		if lib:IsDirty() then
			lib:HideEditUI()
			StaticPopup_Show("LIBAEONSETTINGS_OVERLAY_EXIT")
		else
			lib:CloseEditMode(false)
		end
	end
end

local function DialogShown(dialog)
	return dialog ~= nil and dialog:IsShown()
end

-- Cancelling Blizzard's unsaved-changes dialog, or the new-layout dialog that Save and Exit opens on a preset layout,
-- leaves its Edit Mode open: the switch is forgotten. Its Exit and Save and Exit hide the dialog as Edit Mode closes,
-- and one dialog replaces another, so the check waits a frame.
function Handlers.DialogHidden()
	C_Timer.After(0, function()
		if EditModeManagerFrame:IsShown() and not DialogShown(EditModeUnsavedChangesDialog)
			and not DialogShown(EditModeLayoutDialog) then
			lib.nativeSwitch = nil
		end
	end)
end

-- The Addon Movers panel: docked to the left of Blizzard's Edit Mode window, one row per addon that registered
-- placement. It is parented to UIParent: a child of Blizzard's window would need `ignoreInLayout`, which spreads taint.

local PANEL_WIDTH, ROW_HEIGHT, PADDING, TITLE_HEIGHT = 240, 28, 10, 20
local EDIT_WIDTH, EDIT_HEIGHT, LABEL_GAP, CHECK_SIZE = 56, 22, 6, 26
local FOOTER_HEIGHT, FOOTER_GAP = 30, 8
local PANEL_GAP, LEVELS_ABOVE = 8, 5
local SOUND_ON = SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
local SOUND_OFF = SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF

local function CreatePanel()
	local panel = CreateFrame("Frame", nil, UIParent)
	panel:SetFrameStrata("DIALOG")
	panel:EnableMouse(true)
	panel:SetWidth(PANEL_WIDTH)
	lib:ApplyPanelArt(panel)
	panel.title = panel:CreateFontString(nil, "OVERLAY")
	lib:SetType(panel.title, "body", "cream")
	panel.title:SetPoint("TOP", 0, -PADDING)
	panel.title:SetText(L.ADDON_MOVERS)
	panel.rows = {}
	panel.save = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	panel.revert = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	local buttonWidth = (PANEL_WIDTH - PADDING * 2 - FOOTER_GAP) / 2
	panel.save:SetSize(buttonWidth, EDIT_HEIGHT)
	panel.revert:SetSize(buttonWidth, EDIT_HEIGHT)
	panel.save:SetPoint("BOTTOMLEFT", PADDING, PADDING)
	panel.revert:SetPoint("BOTTOMRIGHT", -PADDING, PADDING)
	panel.save:SetText(L.SAVE)
	panel.revert:SetText(L.REVERT)
	panel.save:SetScript("OnClick", function() lib.NativeEditModeHandlers.Settle(true) end)
	panel.revert:SetScript("OnClick", function() lib.NativeEditModeHandlers.Settle(false) end)
	panel:Hide()

	return panel
end

local function Row(panel, index)
	local row = panel.rows[index]
	if row then
		return row
	end
	row = CreateFrame("Frame", nil, panel)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", panel, "TOPLEFT", PADDING, -(PADDING + TITLE_HEIGHT + (index - 1) * ROW_HEIGHT))
	row:SetPoint("RIGHT", panel, "RIGHT", -PADDING, 0)
	row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
	row.check:SetSize(CHECK_SIZE, CHECK_SIZE)
	row.check:SetPoint("LEFT")
	row.check:SetScript("OnClick", function(self) lib.NativeEditModeHandlers.Check(self) end)
	row.check:SetScript("OnEnter", function(self) lib.NativeEditModeHandlers.CheckEnter(self) end)
	row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row.edit = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
	row.edit:SetSize(EDIT_WIDTH, EDIT_HEIGHT)
	row.edit:SetPoint("RIGHT")
	row.edit:SetText(L.EDIT)
	row.edit:SetScript("OnClick", function(self) lib.NativeEditModeHandlers.Edit(self) end)
	row.edit:SetScript("OnEnter", function(self) lib.NativeEditModeHandlers.EditEnter(self) end)
	row.edit:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row.label = row:CreateFontString(nil, "OVERLAY")
	lib:SetType(row.label, "secondary")
	row.label:SetPoint("LEFT", row.check, "RIGHT", LABEL_GAP, 0)
	row.label:SetPoint("RIGHT", row.edit, "LEFT", -LABEL_GAP, 0)
	row.label:SetJustifyH("LEFT")
	row.label:SetWordWrap(false)
	panel.rows[index] = row

	return row
end

function Handlers.Edit(button)
	lib:OpenEditMode(button.addonName)
end

function Handlers.EditEnter(button)
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip:SetText(L.EDIT, 1, 1, 1)
	GameTooltip:AddLine(L.EDIT_ADDON_TIP:format(button.title), 1, 0.82, 0, true)
	GameTooltip:Show()
end

function Handlers.Check(check)
	PlaySound(check:GetChecked() and SOUND_ON or SOUND_OFF)
	lib:SetOverlayAddon(check.addonName, check:GetChecked())
end

function Handlers.CheckEnter(check)
	GameTooltip:SetOwner(check, "ANCHOR_RIGHT")
	GameTooltip:SetText(L.SHOW_MOVERS_TIP:format(check.title), 1, 1, 1, 1, true)
	GameTooltip:Show()
end

function Handlers.Settle(save)
	lib:SettleOverlay(save)
end

function lib:RefreshNativePanel()
	local panel = self.nativePanel
	if not panel then
		return
	end
	local checked = self:CheckedOverlayAddons()
	for index, addonName in ipairs(self.order) do
		local row = Row(panel, index)
		local registration = self.registrations[addonName]
		local title = registration.title or addonName
		row.edit.addonName, row.edit.title = addonName, title
		row.check.addonName, row.check.title = addonName, title
		row.check:SetChecked(checked[addonName] == true)
		row.label:SetText(title)
		row:Show()
	end
	for index = #self.order + 1, #panel.rows do
		panel.rows[index]:Hide()
	end
	local dirty = self.session.open and self.session.overlay and self:IsDirty() or false
	panel.save:SetShown(dirty)
	panel.revert:SetShown(dirty)
	panel:SetHeight(PADDING * 2 + TITLE_HEIGHT + #self.order * ROW_HEIGHT + (dirty and FOOTER_HEIGHT or 0))
end

---Shows the Addon Movers panel beside Blizzard's Edit Mode window, building it the first time.
function lib:ShowNativePanel()
	local manager = EditModeManagerFrame
	self.nativePanel = self.nativePanel or CreatePanel()
	local panel = self.nativePanel
	self:RefreshNativePanel()
	panel:ClearAllPoints()
	panel:SetPoint("TOPRIGHT", manager, "TOPLEFT", -PANEL_GAP, 0)
	panel:SetFrameLevel(manager:GetFrameLevel() + LEVELS_ABOVE)
	panel:Show()
end

function Handlers.Shown()
	if #lib.order == 0 then
		return
	end
	lib:ShowNativePanel()
	StaticPopup_Hide("LIBAEONSETTINGS_OVERLAY_EXIT")
	local session = lib.session
	if session.open and session.overlay then
		lib:ShowEditUI()
	elseif not session.open and next(lib:CheckedOverlayAddons()) then
		lib:OpenOverlay(lib:CheckedOverlayAddons())
	end
end

-- The overlay ---------------------------------------------------------------------------------------------------

---The addons whose box is checked, remembered per account; only addons registered now.
---@return table<string, boolean>
function lib:CheckedOverlayAddons()
	local checked = {}
	for addonName, on in pairs(self:GetPreference("nativeShown") or {}) do
		if on and self.registrations[addonName] then
			checked[addonName] = true
		end
	end

	return checked
end

---Opens the overlay on Blizzard's Edit Mode with the `shown` addons' movers. Refused in combat.
---@param shown table<string, boolean>
function lib:OpenOverlay(shown)
	if InCombatLockdown() then
		UIErrorsFrame:AddMessage(L.COMBAT_REFUSED, lib:GetColor("destructive"))
		return
	end
	self:BeginSession(nil, shown)
	self:ShowEditUI()
	self:RefreshNativePanel()
end

---Checks or unchecks an addon in the panel: remembered, and its movers shown or hidden on top of Blizzard's Edit
---Mode. Unchecking the last addon ends the overlay when nothing is pending.
---@param addonName string
---@param shown boolean
function lib:SetOverlayAddon(addonName, shown)
	if InCombatLockdown() then
		UIErrorsFrame:AddMessage(L.COMBAT_REFUSED, lib:GetColor("destructive"))
		self:RefreshNativePanel()
		return
	end
	local saved = CopyTable(self:GetPreference("nativeShown") or {})
	saved[addonName] = shown or nil
	self:SetPreference("nativeShown", saved)
	local session = self.session
	if not session.open then
		if shown then
			self:OpenOverlay(self:CheckedOverlayAddons())
		end
	elseif session.overlay then
		self:SetAddonShown(addonName, shown)
		if not next(session.shown) and not self:IsDirty() then
			self:CloseEditMode(false)
		end
	end
	self:RefreshNativePanel()
end

---Saves or drops the overlay's pending changes and goes on with the checked addons' movers.
---@param save boolean
function lib:SettleOverlay(save)
	local session = self.session
	if not session.open or not session.overlay or not self:IsDirty() then
		return
	end
	StaticPopup_Hide("LIBAEONSETTINGS_OVERLAY_EXIT")
	self:CloseEditMode(save)
	local checked = self:CheckedOverlayAddons()
	if next(checked) and self:IsNativeEditModeOpen() then
		self:OpenOverlay(checked)
	end
	self:RefreshNativePanel()
end

---Edit while the overlay is open: the overlay becomes a session from `addonName`, its pending changes kept.
---@param addonName string
---@param onOpen fun(session: LibAeonSettingsSession)?
function lib:PromoteOverlay(addonName, onOpen)
	if InCombatLockdown() then
		UIErrorsFrame:AddMessage(L.COMBAT_REFUSED, lib:GetColor("destructive"))
		return
	end
	for _, window in pairs(self.windows or {}) do
		window:Close()
	end
	local session = self.session
	session.overlay = nil
	session.opener = addonName
	if not session.shown[addonName] then
		session.shown[addonName] = true
		self:ShowAddonSamples(addonName, true)
	end
	self:CloseMenus()
	self:ShowEditUI(true)
	PlaySound(self.OPEN_SOUND)
	if onOpen then
		onOpen(session)
	end
end

---The rectangles, in UIParent units, of Blizzard's Edit Mode systems shown on screen, leaving out the `skip` frames.
---@param skip table<table, boolean>
---@return table rects { left, bottom, width, height } each
function lib:NativeSystemRects(skip)
	local rects = {}
	local manager = EditModeManagerFrame
	if not self:IsNativeEditModeOpen() or type(manager.registeredSystemFrames) ~= "table" then
		return rects
	end
	for _, frame in ipairs(manager.registeredSystemFrames) do
		if not skip[frame] and frame:IsVisible() then
			local left, bottom, width, height = self:FrameRect(frame)
			if left then
				table.insert(rects, { left, bottom, width, height })
			end
		end
	end

	return rects
end

function lib:ClearNativeSelection()
	if EditModeManagerFrame and EditModeManagerFrame.ClearSelectedSystem then
		EditModeManagerFrame:ClearSelectedSystem()
	end
end

-- Selecting one of Blizzard's systems clears the overlay's selection.
function Handlers.NativeSelected()
	local session = lib.session
	if session.overlay and session.selected then
		session.selected = nil
		lib:CloseMenus()
		lib:RefreshMovers()
	end
end

-- Blizzard's Save, and anything else that saves its layouts, saves the overlay's changes too.
function Handlers.NativeSaved()
	lib:SettleOverlay(true)
end

-- Blizzard's Revert drops the overlay's changes. Leaving Blizzard's Edit Mode reverts too and is handled on hide;
-- making a new layout reverts and then saves. So the drop waits a frame, for the save or the close.
function Handlers.NativeReverted()
	C_Timer.After(0, function()
		if lib:IsNativeEditModeOpen() then
			lib:SettleOverlay(false)
		end
	end)
end

-- Leaving puts sizes back and applies positions, which waits for combat to end: the question is asked again.
function Handlers.OverlayExit(save)
	if InCombatLockdown() then
		C_Timer.After(0, function() StaticPopup_Show("LIBAEONSETTINGS_OVERLAY_EXIT") end)
		return
	end
	lib:CloseEditMode(save)
end

-- Escape keeps the changes: Blizzard's Edit Mode opens again with the overlay. When it cannot (in combat, or while
-- the game refuses it), the question is asked again.
function Handlers.OverlayStay()
	C_Timer.After(0, function()
		local manager = EditModeManagerFrame
		if InCombatLockdown() or not manager:CanEnterEditMode() then
			StaticPopup_Show("LIBAEONSETTINGS_OVERLAY_EXIT")
		else
			lib.NativeEditModeHandlers.Return()
		end
	end)
end

StaticPopupDialogs.LIBAEONSETTINGS_OVERLAY_EXIT = {
	text = L.UNSAVED_CHANGES,
	button1 = L.SAVE_AND_EXIT,
	button2 = L.EXIT_WITHOUT_SAVING,
	OnAccept = function() lib.NativeEditModeHandlers.OverlayExit(true) end,
	OnCancel = function() lib.NativeEditModeHandlers.OverlayExit(false) end,
	OnEscape = function() lib.NativeEditModeHandlers.OverlayStay() end,
	hideOnEscape = true,
	whileDead = true,
	timeout = 0,
	preferredIndex = 3,
}

---Hooks Blizzard's Edit Mode, each hook once for every copy of the library; the hooks call the newest copy's
---handlers.
function lib:WatchNativeEditMode()
	local manager = EditModeManagerFrame
	if not manager then
		if EventUtil and not self.nativeWaiting then
			self.nativeWaiting = true
			EventUtil.ContinueOnAddOnLoaded("Blizzard_EditMode", function() lib:WatchNativeEditMode() end)
		end
		return
	end
	local hooked = self.nativeHooked or {}
	self.nativeHooked = hooked
	local function Once(name, install)
		if not hooked[name] then
			hooked[name] = true
			install()
		end
	end
	Once("OnShow", function()
		manager:HookScript("OnShow", function() lib.NativeEditModeHandlers.Shown() end)
	end)
	Once("OnHide", function()
		manager:HookScript("OnHide", function() lib.NativeEditModeHandlers.Hidden() end)
	end)
	Once("DialogHidden", function()
		for _, dialog in ipairs({ EditModeUnsavedChangesDialog, EditModeLayoutDialog }) do
			dialog:HookScript("OnHide", function() lib.NativeEditModeHandlers.DialogHidden() end)
		end
	end)
	Once("SelectSystem", function()
		hooksecurefunc(manager, "SelectSystem", function() lib.NativeEditModeHandlers.NativeSelected() end)
	end)
	Once("RevertAllChanges", function()
		hooksecurefunc(manager, "RevertAllChanges", function() lib.NativeEditModeHandlers.NativeReverted() end)
	end)
	Once("SavedLayouts", function()
		EventRegistry:RegisterCallback("EditMode.SavedLayouts", function()
			lib.NativeEditModeHandlers.NativeSaved()
		end)
	end)
end

-- Addons registered with an older copy that had no Blizzard Edit Mode hooks.
if next(lib.registrations) then
	lib:WatchNativeEditMode()
end
