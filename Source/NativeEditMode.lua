-- Blizzard's Edit Mode: switching from it into the library's edit mode, and back on leaving.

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
	-- Hidden while still active: Quick Keybind mode or a hide-and-lock, not a close.
	if not switch or EditModeManagerFrame:IsEditModeActive() then
		return
	end
	C_Timer.After(0, function()
		lib:OpenEditMode(switch.addonName, function(session)
			if switch.onOpen then
				switch.onOpen(session)
			end
			session.returnTo = lib.NativeReturn
		end)
	end)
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
local EDIT_WIDTH, EDIT_HEIGHT, LABEL_GAP = 56, 22, 6
local PANEL_GAP, LEVELS_ABOVE = 8, 5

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
	row.edit = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
	row.edit:SetSize(EDIT_WIDTH, EDIT_HEIGHT)
	row.edit:SetPoint("RIGHT")
	row.edit:SetText(L.EDIT)
	row.edit:SetScript("OnClick", function(self) lib.NativeEditModeHandlers.Edit(self) end)
	row.edit:SetScript("OnEnter", function(self) lib.NativeEditModeHandlers.EditEnter(self) end)
	row.edit:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row.label = row:CreateFontString(nil, "OVERLAY")
	lib:SetType(row.label, "secondary")
	row.label:SetPoint("LEFT")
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

function lib:RefreshNativePanel()
	local panel = self.nativePanel
	if not panel then
		return
	end
	for index, addonName in ipairs(self.order) do
		local row = Row(panel, index)
		local registration = self.registrations[addonName]
		row.edit.addonName = addonName
		row.edit.title = registration.title or addonName
		row.label:SetText(row.edit.title)
		row:Show()
	end
	for index = #self.order + 1, #panel.rows do
		panel.rows[index]:Hide()
	end
	panel:SetHeight(PADDING * 2 + TITLE_HEIGHT + #self.order * ROW_HEIGHT)
end

function Handlers.Shown()
	if #lib.order == 0 then
		return
	end
	local manager = EditModeManagerFrame
	lib.nativePanel = lib.nativePanel or CreatePanel()
	local panel = lib.nativePanel
	lib:RefreshNativePanel()
	panel:ClearAllPoints()
	panel:SetPoint("TOPRIGHT", manager, "TOPLEFT", -PANEL_GAP, 0)
	panel:SetFrameLevel(manager:GetFrameLevel() + LEVELS_ABOVE)
	panel:Show()
end

---Hooks Blizzard's Edit Mode once, for every copy of the library; the hooks call the newest copy's handlers.
function lib:WatchNativeEditMode()
	if self.nativeWatched then
		return
	end
	if not EditModeManagerFrame then
		if EventUtil and not self.nativeWaiting then
			self.nativeWaiting = true
			EventUtil.ContinueOnAddOnLoaded("Blizzard_EditMode", function() lib:WatchNativeEditMode() end)
		end
		return
	end
	self.nativeWatched = true
	EditModeManagerFrame:HookScript("OnShow", function() lib.NativeEditModeHandlers.Shown() end)
	EditModeManagerFrame:HookScript("OnHide", function() lib.NativeEditModeHandlers.Hidden() end)
	for _, dialog in ipairs({ EditModeUnsavedChangesDialog, EditModeLayoutDialog }) do
		dialog:HookScript("OnHide", function() lib.NativeEditModeHandlers.DialogHidden() end)
	end
end

-- Addons registered with an older copy that had no Blizzard Edit Mode hooks.
if next(lib.registrations) then
	lib:WatchNativeEditMode()
end
