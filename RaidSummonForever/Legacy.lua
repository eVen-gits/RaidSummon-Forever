-- The legacy window style: RaidSummon 5.4.0's plain black name list, drawn
-- from the same RS:BuildModel as the raid board. It is never handed to
-- EllesmereUI, so it looks the same whatever UI is installed.
local RS = RaidSummonForever
local L = LibStub("AceLocale-3.0"):GetLocale("RaidSummonForever", true)

local ROWS = 10
local ROW_W, ROW_H = 100, 16
local RITUAL_OF_SUMMONING = "698"
local SHAMAN_BLUE = { 0.00, 0.44, 0.87 }

local function classColor(fileName)
	-- Classic's raid colours draw shamans pink like paladins.
	if fileName == "SHAMAN" then return unpack(SHAMAN_BLUE) end
	local r, g, b = GetClassColor(fileName)
	if not r then return 1, 1, 1 end
	return r, g, b
end

local function makeRow(frame, i)
	local row = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate")
	row:SetSize(ROW_W, ROW_H)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	-- Forever fires secure actions on key-down by default, but PreClick runs on
	-- the up-click; without this the target and cast never fire.
	row:SetAttribute("useOnKeyDown", false)
	row.hl = row:CreateTexture(nil, "HIGHLIGHT")
	row.hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	row.hl:SetAllPoints()
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.name:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
	row.name:SetShadowOffset(1, -1)
	row.name:SetSize(180, 10)
	row.name:SetJustifyH("LEFT")
	row.name:SetPoint("LEFT", row, "LEFT", 0, 0)
	row:SetScript("PreClick", function(self, button) RS:RowPreClick(self, button) end)
	-- the rows cover the frame, so a Shift+drag that starts on one must move it
	row:RegisterForDrag("LeftButton")
	row:SetScript("OnDragStart", function() RS:LegacyDragStart() end)
	row:SetScript("OnDragStop", function() RS:LegacyDragStop() end)
	if i == 1 then
		row:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -15)
	else
		row:SetPoint("TOPLEFT", frame.rows[i - 1], "BOTTOMLEFT", 0, 0)
	end
	row:Hide()
	return row
end

function RS:CreateLegacy()
	if self.legacy then return self.legacy end
	local f = CreateFrame("Frame", "RaidSummonForeverLegacy", UIParent)
	self.legacy = f
	f:SetSize(120, 180)
	f:SetFrameStrata("MEDIUM")
	f:SetToplevel(true)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:Hide()

	local pos = self.db.profile.legacyPos
	if pos then
		f:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
	else
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end

	f.bg = f:CreateTexture(nil, "BACKGROUND")
	f.bg:SetColorTexture(0, 0, 0, 0.8)
	f.bg:SetAllPoints()

	f.header = f:CreateFontString(nil, "OVERLAY")
	f.header:SetFont("Fonts\\FRIZQT__.TTF", 8, "")
	f.header:SetTextColor(0.5, 0.5, 0.5)
	f.header:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -7)
	f.header:SetText(L["FrameHeader"](C_AddOns.GetAddOnMetadata("RaidSummonForever", "Version")))

	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function() RS:LegacyDragStart() end)
	f:SetScript("OnDragStop", function() RS:LegacyDragStop() end)

	f.rows = {}
	-- Secure rows can only be created out of combat; the addon loads out of
	-- combat, so the full pool is built here.
	for i = 1, ROWS do f.rows[i] = makeRow(f, i) end
	return f
end

function RS:LegacyDragStart()
	if not IsShiftKeyDown() then return end
	-- the window holds secure buttons, so moving it in combat is blocked
	if InCombatLockdown() then
		print(L["Lockdown"])
		return
	end
	self.legacy:StartMoving()
end

function RS:LegacyDragStop()
	-- StopMovingOrSizing is protected too, and this runs on release even when
	-- the drag was refused at its start
	if InCombatLockdown() then return end
	local f = self.legacy
	f:StopMovingOrSizing()
	local point, _, relativePoint, x, y = f:GetPoint()
	self.db.profile.legacyPos = { point = point, relativePoint = relativePoint, x = x, y = y }
end

-- Draws a model from RS:BuildModel: the first ROWS waiting players, warlocks
-- first. Call out of combat only.
function RS:RenderLegacy(model)
	local f = self:CreateLegacy()
	for i, row in ipairs(f.rows) do
		local w = model.waiting[i]
		if w then
			row.playerName = w.name
			row.name:SetText(w.name)
			row.name:SetTextColor(classColor(w.fileName))
			row:SetAttribute("type1", "target")
			row:SetAttribute("unit", "raid" .. w.index)
			row:SetAttribute("type2", "spell")
			row:SetAttribute("spell", RITUAL_OF_SUMMONING)
			row:Show()
		else
			row.playerName = nil
			row:Hide()
		end
	end
	if #model.waiting > 0 then
		f:Show()
	elseif not self.pinned then
		f:Hide()
	end
end
