-- The raid board window: waiting players on the left, the rest of the raid on
-- the right. All drawing is here; RaidSummonForever.lua decides what to show.
local RS = RaidSummonForever
local L = LibStub("AceLocale-3.0"):GetLocale("RaidSummonForever", true)

local WIDTH = 440
local ROW_H = 22
local MAX_WAITING = 12
local MAX_AWAY = 8
local HERE_LINES = 4
-- the click tip's two 11 px lines and the gap above them
local CLICK_TIP_H = 32
local SOUL_SHARD_ITEM = 6265
-- Ritual of Summoning
local RITUAL_OF_SUMMONING_ID = 698

local ACCENT = { 0.863, 0.655, 0.498 }   -- #DCA77F
local PANEL = { 0.067, 0.067, 0.067 }    -- #111111
local DIM = { 0.55, 0.55, 0.55 }

local SHAMAN_BLUE = { 0.00, 0.44, 0.87 }

local function classColor(fileName)
	-- Classic's raid colours draw shamans pink like paladins.
	if fileName == "SHAMAN" then return unpack(SHAMAN_BLUE) end
	local r, g, b = GetClassColor(fileName)
	if not r then return 1, 1, 1 end
	return r, g, b
end

local function hex(r, g, b)
	return string.format("|cff%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

function RS.FormatWait(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function solid(parent, layer, r, g, b, a)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND")
	t:SetColorTexture(r, g, b, a or 1)
	return t
end

local function text(parent, size, r, g, b, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(STANDARD_TEXT_FONT, size, "")
	fs:SetTextColor(r or 1, g or 1, b or 1)
	fs:SetJustifyH(justify or "LEFT")
	return fs
end

-- Waiting rows ----------------------------------------------------------------

-- Legacy rows: left-click targets, right-click casts on the row's raid unit,
-- Ctrl+left-click removes.
-- The click handlers set the secure "type" attribute so a failed check cancels
-- the cast; that is allowed because summoning is refused in combat anyway.
function RS:RowPreClick(row, button, down)
	if not RS.ActsOnPhase(row, down) then return end
	if button == "LeftButton" and IsControlKeyDown() then
		self:RequestRemoval(row.playerName)
	elseif button == "RightButton" then
		if InCombatLockdown() then return self:PrepareSummon(row.playerName, false, row:GetAttribute("unit")) end
		row:SetAttribute("type2", self:PrepareSummon(row.playerName, false, row:GetAttribute("unit")) and "spell" or "")
	end
end

-- The ritual has no unit target, so it summons whoever is selected. A board
-- row's left click is one secure macro that selects the row's raid unit and then
-- casts, so the summoned player is always the one on the row.
function RS.SummonMacro(raidIndex)
	local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(RITUAL_OF_SUMMONING_ID)
	if not name or issecretvalue(name) then name = "Ritual of Summoning" end
	return "/target raid" .. raidIndex .. "\n/cast " .. name
end

-- Raid board rows: left-click targets and casts on the row's raid unit,
-- right-click only targets, Alt or Ctrl+left-click removes. The unmodified
-- "type1" attribute does not fire on a modified click, so a removal never casts.
-- Right-click needs no handler: "type2" is a plain target action.
function RS:BoardRowPreClick(row, button, down)
	if button ~= "LeftButton" or not RS.ActsOnPhase(row, down) then return end
	if IsAltKeyDown() or IsControlKeyDown() then
		self:RequestRemoval(row.playerName)
	elseif InCombatLockdown() then
		self:PrepareSummon(row.playerName, true)
	else
		row:SetAttribute("type1", self:PrepareSummon(row.playerName, true) and "macro" or "")
	end
end

local function makeWaitingRow(board, i)
	local row = CreateFrame("Button", nil, board, "SecureActionButtonTemplate")
	row:SetSize(210, ROW_H)
	-- Both phases: Blizzard's handler acts on the one the key-down CVar picks,
	-- and PreClick runs on the same one (RS.ActsOnPhase).
	row:RegisterForClicks("AnyDown", "AnyUp")
	row.hover = solid(row, "HIGHLIGHT", 1, 1, 1, 0.06)
	row.hover:SetAllPoints()
	row.bar = solid(row, "ARTWORK", 1, 1, 1, 1)
	row.bar:SetSize(3, ROW_H - 6)
	row.bar:SetPoint("LEFT", 0, 0)
	row.name = text(row, 12)
	row.name:SetPoint("LEFT", 10, 0)
	row.name:SetWidth(84)
	row.name:SetWordWrap(false)
	row.wait = text(row, 11, DIM[1], DIM[2], DIM[3], "RIGHT")
	row.wait:SetPoint("LEFT", 94, 0)
	row.wait:SetWidth(38)
	row:SetScript("PreClick", function(self, button, down) RS:BoardRowPreClick(self, button, down) end)
	row:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.playerName or "")
		GameTooltip:AddLine(L["BoardTargetTip"], 1, 1, 1, true)
		GameTooltip:AddLine(L["BoardRemoveTip"], 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return row
end

local function makeAwayRow(board, i)
	local row = CreateFrame("Button", nil, board)
	row:SetSize(200, ROW_H)
	row.hover = solid(row, "HIGHLIGHT", 1, 1, 1, 0.06)
	row.hover:SetAllPoints()
	row.name = text(row, 12)
	row.name:SetPoint("LEFT", 8, 0)
	row.name:SetWidth(70)
	row.name:SetWordWrap(false)
	row.zone = text(row, 11, DIM[1], DIM[2], DIM[3])
	row.zone:SetPoint("LEFT", 82, 0)
	row.zone:SetWidth(90)
	row.zone:SetWordWrap(false)
	row.plus = text(row, 14, ACCENT[1], ACCENT[2], ACCENT[3], "CENTER")
	row.plus:SetPoint("RIGHT", -4, 0)
	row.plus:SetText("+")
	row:SetScript("OnClick", function(self) RS:SetOptionAdd(nil, self.playerName) end)
	row:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L["BoardAddTip"])
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return row
end

-- Window ----------------------------------------------------------------------

function RS:CreateBoard()
	if self.board then return self.board end
	local board = CreateFrame("Frame", "RaidSummonForeverBoard", UIParent)
	self.board = board
	board:SetSize(WIDTH, 200)
	board:SetFrameStrata("MEDIUM")
	board:SetToplevel(true)
	board:SetMovable(true)
	board:SetClampedToScreen(true)
	board:EnableMouse(true)
	board:Hide()

	local pos = self.db.profile.pos
	if pos then
		board:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
	else
		board:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end

	board.bg = solid(board, "BACKGROUND", PANEL[1], PANEL[2], PANEL[3], 0.96)
	board.bg:SetAllPoints()
	board.edge = solid(board, "BORDER", 1, 1, 1, 0.08)
	board.edge:SetPoint("TOPLEFT", -1, 1)
	board.edge:SetPoint("BOTTOMRIGHT", 1, -1)
	board.edge:SetDrawLayer("BACKGROUND", -1)

	local title = CreateFrame("Frame", nil, board)
	board.titleBar = title
	title:SetPoint("TOPLEFT")
	title:SetPoint("TOPRIGHT")
	title:SetHeight(28)
	title:EnableMouse(true)
	title:RegisterForDrag("LeftButton")
	-- the board holds secure buttons, so moving or hiding it in combat is blocked
	title:SetScript("OnDragStart", function()
		if InCombatLockdown() then
			print(L["Lockdown"])
			return
		end
		board:StartMoving()
	end)
	title:SetScript("OnDragStop", function()
		-- StopMovingOrSizing is protected too, and this runs on release even
		-- when the drag was refused at its start
		if InCombatLockdown() then return end
		board:StopMovingOrSizing()
		local point, _, relativePoint, x, y = board:GetPoint()
		RS.db.profile.pos = { point = point, relativePoint = relativePoint, x = x, y = y }
	end)
	board.accent = solid(title, "ARTWORK", ACCENT[1], ACCENT[2], ACCENT[3], 1)
	board.accent:SetPoint("BOTTOMLEFT")
	board.accent:SetPoint("BOTTOMRIGHT")
	board.accent:SetHeight(1)
	board.title = text(title, 13, 1, 1, 1)
	board.title:SetPoint("LEFT", 12, 0)
	board.title:SetText(L["BoardTitle"])
	board.count = text(title, 11, DIM[1], DIM[2], DIM[3])
	board.count:SetPoint("LEFT", board.title, "RIGHT", 10, 0)

	board.close = CreateFrame("Button", nil, title)
	board.close:SetSize(24, 24)
	board.close:SetPoint("RIGHT", -4, 0)
	board.close.label = text(board.close, 16, DIM[1], DIM[2], DIM[3], "CENTER")
	board.close.label:SetPoint("CENTER")
	board.close.label:SetText("x")
	board.close:SetScript("OnClick", function()
		if InCombatLockdown() then
			print(L["Lockdown"])
			return
		end
		RS.pinned = false
		board:Hide()
	end)
	board.close:SetScript("OnEnter", function(self) self.label:SetTextColor(1, 1, 1) end)
	board.close:SetScript("OnLeave", function(self) self.label:SetTextColor(DIM[1], DIM[2], DIM[3]) end)

	board.gear = CreateFrame("Button", nil, title)
	board.gear:SetSize(24, 24)
	board.gear:SetPoint("RIGHT", board.close, "LEFT", -2, 0)
	board.gear.label = text(board.gear, 11, DIM[1], DIM[2], DIM[3], "CENTER")
	board.gear.label:SetPoint("CENTER")
	board.gear.label:SetText(OPTIONS or "Options")
	board.gear:SetWidth(board.gear.label:GetStringWidth() + 8)
	board.gear:SetScript("OnClick", function() RS:ExecuteConfig() end)

	board.waitingHead = text(board, 11, ACCENT[1], ACCENT[2], ACCENT[3])
	board.waitingHead:SetPoint("TOPLEFT", 10, -36)
	board.awayHead = text(board, 11, ACCENT[1], ACCENT[2], ACCENT[3])
	board.hereHead = text(board, 11, ACCENT[1], ACCENT[2], ACCENT[3])
	board.empty = text(board, 12, DIM[1], DIM[2], DIM[3])
	board.empty:SetText(L["BoardEmpty"])
	board.clickTip = text(board, 11, DIM[1], DIM[2], DIM[3])
	board.clickTip:SetText(L["BoardClickTip"])
	board.hereList = text(board, 11, 0.8, 0.8, 0.8)
	board.hereList:SetWidth(200)
	board.hereList:SetJustifyV("TOP")
	board.hereList:SetWordWrap(true)
	board.hereList:SetMaxLines(HERE_LINES)
	board.footer = text(board, 11, DIM[1], DIM[2], DIM[3])
	board.footerLine = solid(board, "ARTWORK", 1, 1, 1, 0.08)
	board.footerLine:SetHeight(1)

	board.waitingRows, board.awayRows = {}, {}
	-- Secure rows can only be created and changed out of combat; the addon
	-- loads out of combat, so the full pool is built here.
	for i = 1, MAX_WAITING do board.waitingRows[i] = makeWaitingRow(board, i) end
	for i = 1, MAX_AWAY do board.awayRows[i] = makeAwayRow(board, i) end

	local elapsed = 0
	board:SetScript("OnUpdate", function(_, dt)
		elapsed = elapsed + dt
		if elapsed >= 1 then
			elapsed = 0
			RS:TickBoard()
		end
	end)
	self:ApplySkin()
	return board
end

-- EllesmereUI paints the window in the user's theme when it is installed and
-- skinning is on; the flat look above remains otherwise. The skin object is
-- kept because the callback can run before or after the board exists.
function RS:ApplySkin()
	local S, board = self.skin, self.board
	if not S or not board then return end
	S.Shell(board)
	S.CloseButton(board.close)
	-- the skin draws its own X; ours would overlap it
	board.close.label:Hide()
	S.Button(board.gear)
	for _, fs in ipairs({ board.title, board.count, board.waitingHead, board.awayHead, board.hereHead, board.empty, board.clickTip, board.hereList, board.footer }) do
		S.Font(fs)
	end
	for _, row in ipairs(board.waitingRows) do
		S.Font(row.name)
		S.Font(row.wait)
	end
	for _, row in ipairs(board.awayRows) do
		S.Font(row.name)
		S.Font(row.zone)
	end
	-- after the fonts: the accent follows the user's live colour
	self:ApplyAccent(S.GetAccentColor())
	if not self.skinWatching then
		self.skinWatching = true
		S.OnLooksChanged(function() RS:ApplyAccent(S.GetAccentColor()) end)
	end
end

function RS:ApplyAccent(r, g, b)
	local board = self.board
	if not r or not board then return end
	local function text(fs) fs:SetTextColor(r, g, b) end
	board.accent:SetColorTexture(r, g, b, 1)
	for _, fs in ipairs({ board.waitingHead, board.awayHead, board.hereHead, board.gear.label }) do text(fs) end
	for _, row in ipairs(board.awayRows) do text(row.plus) end
end

if EllesmereUI and EllesmereUI.RegisterSkin then
	EllesmereUI.RegisterSkin("RaidSummonForever", function(S)
		RS.skin = S
		RS:ApplySkin()
	end)
end

function RS:IsBoardShown()
	return self.board and self.board:IsShown()
end

function RS:ShowBoard()
	if self.board then self.board:Show() end
end

function RS:HideBoard()
	if self.board then self.board:Hide() end
end

-- Draws a model from RS:BuildModel. Call out of combat only.
function RS:RenderBoard(model)
	local board = self:CreateBoard()
	local waiting, away, here = model.waiting, model.away, model.here
	local shownWaiting = math.min(#waiting, MAX_WAITING)
	local shownAway = math.min(#away, MAX_AWAY)

	board.count:SetText(L["BoardInRaid"](model.total))
	board.waitingHead:SetText(string.format("%s \194\183 %d", L["BoardWaiting"], #waiting))

	for i, row in ipairs(board.waitingRows) do
		local w = waiting[i]
		if w and i <= shownWaiting then
			local r, g, b = classColor(w.fileName)
			row.playerName = w.name
			row.name:SetText(w.name)
			row.name:SetTextColor(r, g, b)
			row.bar:SetColorTexture(r, g, b, 1)
			row.wait:SetText(RS.FormatWait(w.waited or 0))
			row:SetAttribute("type1", "macro")
			row:SetAttribute("macrotext1", RS.SummonMacro(w.index))
			row:SetAttribute("unit", "raid" .. w.index)
			row:SetAttribute("type2", "target")
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", board, "TOPLEFT", 10, -56 - (i - 1) * ROW_H)
			row:Show()
		else
			row.playerName = nil
			row:Hide()
		end
	end
	board.empty:ClearAllPoints()
	board.empty:SetPoint("TOPLEFT", board, "TOPLEFT", 18, -60)
	board.empty:SetShown(#waiting == 0)
	local leftRows = math.max(shownWaiting, 1)
	if #waiting > MAX_WAITING then
		board.empty:SetText(string.format("+%d", #waiting - MAX_WAITING))
		board.empty:SetPoint("TOPLEFT", board, "TOPLEFT", 18, -60 - MAX_WAITING * ROW_H)
		board.empty:Show()
		leftRows = MAX_WAITING + 1
	else
		board.empty:SetText(L["BoardEmpty"])
	end
	local leftBottom = 56 + leftRows * ROW_H
	board.clickTip:ClearAllPoints()
	board.clickTip:SetPoint("TOPLEFT", board, "TOPLEFT", 20, -leftBottom - 6)
	board.clickTip:SetShown(#waiting > 0)
	if #waiting > 0 then leftBottom = leftBottom + CLICK_TIP_H end

	local x = 10 + 210 + 10
	board.awayHead:ClearAllPoints()
	board.awayHead:SetPoint("TOPLEFT", board, "TOPLEFT", x + 6, -36)
	board.awayHead:SetText(string.format("%s \194\183 %d", L["BoardAway"], #away))
	for i, row in ipairs(board.awayRows) do
		local a = away[i]
		if a and i <= shownAway then
			local r, g, b = classColor(a.fileName)
			row.playerName = a.name
			row.name:SetText(a.name)
			row.name:SetTextColor(r, g, b)
			row.zone:SetText(a.zone or "")
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", board, "TOPLEFT", x, -56 - (i - 1) * ROW_H)
			row:Show()
		else
			row.playerName = nil
			row:Hide()
		end
	end
	local rightY = 56 + shownAway * ROW_H + 8
	board.hereHead:ClearAllPoints()
	board.hereHead:SetPoint("TOPLEFT", board, "TOPLEFT", x + 6, -rightY)
	board.hereHead:SetText(string.format("%s \194\183 %d", L["BoardHere"], #here))
	local names = {}
	for _, h in ipairs(here) do
		table.insert(names, hex(classColor(h.fileName)) .. h.name .. "|r")
	end
	board.hereList:ClearAllPoints()
	board.hereList:SetPoint("TOPLEFT", board, "TOPLEFT", x + 6, -rightY - 18)
	board.hereList:SetText(table.concat(names, ", "))
	rightY = rightY + 18 + (#here > 0 and HERE_LINES * 14 or 0)

	local bodyBottom = math.max(leftBottom, rightY) + 6
	board.footerLine:ClearAllPoints()
	board.footerLine:SetPoint("TOPLEFT", board, "TOPLEFT", 0, -bodyBottom)
	board.footerLine:SetPoint("TOPRIGHT", board, "TOPRIGHT", 0, -bodyBottom)
	board.footer:ClearAllPoints()
	board.footer:SetPoint("TOPLEFT", board, "TOPLEFT", 12, -bodyBottom - 8)
	board:SetHeight(bodyBottom + 28)
	self:TickBoard()

	if #waiting > 0 then
		board:Show()
	elseif not self.pinned then
		board:Hide()
	end
end

-- Cheap per-second refresh of text only; safe in combat.
function RS:TickBoard()
	local board = self.board
	if not board or not board:IsShown() then return end
	local now = GetTime()
	for _, row in ipairs(board.waitingRows) do
		if row:IsShown() and row.playerName and self.since[row.playerName] then
			row.wait:SetText(RS.FormatWait(now - self.since[row.playerName]))
		end
	end
	local count = (C_Item and C_Item.GetItemCount or GetItemCount)(SOUL_SHARD_ITEM)
	board.footer:SetText(string.format("%s %d \194\183 %s %s \194\183 %s",
		L["BoardShards"], count or 0, L["BoardMana"], BreakUpLargeNumbers(UnitPower("player")), GetZoneText()))
end
