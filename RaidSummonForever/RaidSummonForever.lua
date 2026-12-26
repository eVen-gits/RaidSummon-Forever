-- RaidSummon Forever: a port of RaidSummon (Tyche-Wild Growth / isitLoVe, GPL-3.0)
-- to WoW Forever. See README.md for the list of changes.
RaidSummonForever = LibStub("AceAddon-3.0"):NewAddon("RaidSummonForever", "AceConsole-3.0", "AceEvent-3.0", "AceTimer-3.0", "AceComm-3.0")
local RS = RaidSummonForever
local L = LibStub("AceLocale-3.0"):GetLocale("RaidSummonForever", true)

-- Forever marks chat text and sender as secret inside instances, where string
-- functions on them raise an error. Older clients have no such function.
local issecretvalue = issecretvalue or function() return false end

local MIN_SUMMON_MANA = 300
local TOC_NAME = "RaidSummonForever"

--set options
local options = {
	name = "RaidSummon Forever",
	handler = RS,
	type = "group",
	args = {
		options = {
			type = "group",
			name = L["OptionGroupOptionsName"],
			order = 10,
			inline = true,
			args = {
				whisper = {
					type = "toggle",
					name = L["OptionWhisperName"],
					desc = L["OptionWhisperDesc"],
					get = "GetOptionWhisper",
					set = "SetOptionWhisper",
					order = 11,
				},
				raidmsg = {
					type = "toggle",
					name = L["OptionRaidmsgName"],
					desc = L["OptionRaidmsgDesc"],
					get = "GetOptionRaidmsg",
					set = "SetOptionRaidmsg",
					order = 12,
				},
				zone = {
					type = "toggle",
					name = L["OptionZoneName"],
					desc = L["OptionZoneDesc"],
					get = "GetOptionZone",
					set = "SetOptionZone",
					order = 13,
				},
				flashwindow = {
					type = "toggle",
					name = L["OptionFlashwindowName"],
					desc = L["OptionFlashwindowDesc"],
					get = "GetOptionFlashwindow",
					set = "SetOptionFlashwindow",
					order = 14,
				},
				skin = {
					type = "select",
					name = L["OptionSkinName"],
					desc = L["OptionSkinDesc"],
					values = "ValuesSkin",
					style = "dropdown",
					get = "GetOptionSkin",
					set = "SetOptionSkin",
					order = 15,
				},
			}
		},
		commands = {
			type = "group",
			name = L["OptionGroupCommandsName"],
			order = 20,
			inline = true,
			args = {
				toggle = {
					type = "execute",
					name = L["OptionToggleName"],
					desc = L["OptionToggleDesc"],
					func = "ExecuteToggle",
					order = 21,
				},
				show = {
					type = "execute",
					name = L["OptionShowName"],
					desc = L["OptionShowDesc"],
					func = "ExecuteShow",
					order = 21.5,
				},
				list = {
					type = "execute",
					name = L["OptionListName"],
					desc = L["OptionListDesc"],
					func = "ExecuteList",
					order = 22,
				},
				clear = {
					type = "execute",
					name = L["OptionClearName"],
					desc = L["OptionClearDesc"],
					func = "ExecuteClear",
					order = 23,
				},
				addall = {
					type = "execute",
					name = L["OptionAddAllName"],
					desc = L["OptionAddAllDesc"],
					func = "ExecuteAddAll",
					order = 24,
				},
				add = {
					type = "input",
					name = L["OptionAddName"],
					desc = L["OptionAddDesc"],
					set = "SetOptionAdd",
					multiline = false,
					order = 25,
				},
				remove = {
					type = "input",
					name = L["OptionRemoveName"],
					desc = L["OptionRemoveDesc"],
					set = "SetOptionRemove",
					multiline = false,
					guiHidden = true,
					order = 26,
				},
				removesel = {
					type = "select",
					name = L["OptionRemoveName"],
					desc = L["OptionRemoveDesc"],
					set = "SetOptionRemove",
					values = "ValuesRemoveSel",
					style = "dropdown",
					order = 27,
				},
			},
		},
		keywords = {
			type = "group",
			name = L["OptionGroupKeywordsName"],
			order = 30,
			inline = true,
			args = {
				kwdescription = {
					type = "description",
					name = L["OptionKWDescription"],
					order = 31,
				},
				kwlist = {
					type = "execute",
					name = L["OptionKWListName"],
					desc = L["OptionKWListDesc"],
					func = "ExecuteKWList",
					order = 32,
				},
				kwadd = {
					type = "input",
					name = L["OptionKWAddName"],
					desc = L["OptionKWAddDesc"],
					set = "SetKWAdd",
					multiline = false,
					order = 33,
				},
				kwremove = {
					type = "input",
					name = L["OptionKWRemoveName"],
					desc = L["OptionKWRemoveDesc"],
					set = "SetKWRemove",
					order = 34,
					guiHidden = true,
				},
				kwremovesel = {
					type = "select",
					name = L["OptionKWRemoveName"],
					desc = L["OptionKWRemoveDesc"],
					values = "ValuesKWRemoveSel",
					style = "dropdown",
					set = "SetKWRemoveSel",
					order = 35,
				},
			},
		},
		help = {
			type = "execute",
			name = L["OptionHelpName"],
			desc = L["OptionHelpDesc"],
			func = "ExecuteHelp",
			guiHidden = true,
		},
		config = {
			type = "execute",
			name = L["OptionConfigName"],
			desc = L["OptionConfigDesc"],
			func = "ExecuteConfig",
			guiHidden = true,
		},
	},
}


local defaults = {
	profile = {
		whisper = true,
		raidmsg = true,
		zone = true,
		flashwindow = true,
		skin = "board",
		keywordsinit = false,
	},
}

local function hasValue(tab, val)
	for _, v in ipairs(tab) do
		if v == val then return true end
	end
	return false
end

local function indexOf(tab, val)
	for i, v in ipairs(tab) do
		if v == val then return i end
	end
	return nil
end

function RS:hasValue(tab, val) return hasValue(tab, val) end
function RS:getIndexbyValue(tab, val) return indexOf(tab, val) end

local function getMetadata(field)
	return C_AddOns.GetAddOnMetadata(TOC_NAME, field)
end

function RS:OnInitialize()
	self.db = LibStub("AceDB-3.0"):New("RaidSummonForeverDB", defaults, true)
	self.db.RegisterCallback(self, "OnNewProfile", "RefreshConfig")
	self.db.RegisterCallback(self, "OnProfileChanged", "RefreshConfig")
	self.db.RegisterCallback(self, "OnProfileCopied", "RefreshConfig")
	self.db.RegisterCallback(self, "OnProfileReset", "RefreshConfig")

	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable(TOC_NAME, options)
	self.optionsFrame, self.categoryID = LibStub("AceConfigDialog-3.0"):AddToBlizOptions(TOC_NAME, L["RaidSummon"])

	local optionsProfile = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db)
	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable(TOC_NAME .. "-Profiles", optionsProfile)
	LibStub("AceConfigDialog-3.0"):AddToBlizOptions(TOC_NAME .. "-Profiles", "Profiles", L["RaidSummon"])

	self:RegisterChatCommand("rs", "ChatCommand")
	self:RegisterChatCommand("raidsummon", "ChatCommand")

	-- Chat message prefixes are the original addon's, so both addons' users can sync.
	-- Ace3 comm prefixes are limited to 16 characters.
	COMM_PREFIX_ADD = "RSADD"
	COMM_PREFIX_ADD_MANUAL = "RSADDM"
	COMM_PREFIX_REMOVE = "RSRM"
	COMM_PREFIX_REMOVE_MANUAL = "RSRMM"
	COMM_PREFIX_ADD_ALL = "RSADDALL"

	self:RegisterComm(COMM_PREFIX_ADD)
	self:RegisterComm(COMM_PREFIX_ADD_MANUAL)
	self:RegisterComm(COMM_PREFIX_REMOVE)
	self:RegisterComm(COMM_PREFIX_REMOVE_MANUAL)
	self:RegisterComm(COMM_PREFIX_ADD_ALL)

	self.list = {}       -- names waiting for a summon, in request order
	self.since = {}      -- name -> GetTime() of the request
	self.outbox = {}     -- addon messages held back by the chat lockdown
	self.flushed = {}    -- sent after a hold; their loopback is already applied
	self.rosterDirty = false

	if not self.db.profile.keywordsinit then
		self.db.profile.keywords = { "^123$", "^sum", "^port" }
		self.db.profile.keywordsinit = true
	end
end

function RS:OnEnable()
	self:Print(L["AddonEnabled"](getMetadata("Version"), getMetadata("Author")))
	self:RegisterEvent("GROUP_JOINED", "GroupEvent")
	self:RegisterEvent("GROUP_LEFT", "GroupEvent")
	self:RegisterEvent("GROUP_ROSTER_UPDATE")
	-- a role change reorders the waiting list
	self:RegisterEvent("PLAYER_ROLES_ASSIGNED", "UpdateList")
	self:RegisterEvent("PLAYER_REGEN_ENABLED")
	self:RegisterEvent("UNIT_SPELLCAST_START", "SummonCastStarted")
	self:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", "FlushOutbox")
	for _, event in ipairs({ "CHAT_MSG_RAID", "CHAT_MSG_PARTY", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_WHISPER" }) do
		self:RegisterEvent(event, "msgParser")
	end

	-- Raid frame menu entries
	-- The callback runs on every menu open; the entries only work in a raid
	-- because the sync goes to RAID and only roster names are accepted.
	local function addEntries(ownerRegion, rootDescription, contextData)
		if not IsInRaid() then return end
		rootDescription:CreateDivider()
		rootDescription:CreateTitle(L["RaidSummonTitle"])
		rootDescription:CreateButton(L["OptionAddName"], function() RS:MenuAction(contextData, "SetOptionAdd") end)
		rootDescription:CreateButton(L["OptionRemoveName"], function() RS:MenuAction(contextData, "SetOptionRemove") end)
	end
	Menu.ModifyMenu("MENU_UNIT_RAID_PLAYER", addEntries)
	Menu.ModifyMenu("MENU_UNIT_SELF", addEntries)

	-- both windows exist from load; only the chosen one is ever drawn
	self:CreateBoard()
	self:CreateLegacy()
end

function RS:OnDisable()
	self:Print(L["AddonDisabled"])
	self.list, self.since = {}, {}
end

-- Chat parsing -------------------------------------------------------------

-- Returns true when the line asks for a summon. The secret test comes first:
-- even comparing a secret value (== "") raises an error.
function RS:LineMatches(text, sender)
	if issecretvalue(text) or issecretvalue(sender) then return false end
	if type(text) ~= "string" or type(sender) ~= "string" or sender == "" then return false end
	for _, pattern in ipairs(self.db.profile.keywords) do
		-- a user-typed keyword can be a malformed pattern; skip it instead of
		-- breaking every later chat line
		local ok, found = pcall(string.find, text, pattern)
		if ok and found then return true end
	end
	return false
end

function RS:msgParser(eventName, text, playerName, languageName, channelName, playerName2)
	-- Forever makes text, playerName and playerName2 secret together, so any
	-- one of them being secret means the whole line is unreadable.
	if issecretvalue(text) or issecretvalue(playerName) or issecretvalue(playerName2) then return end
	local sender = playerName2
	if type(sender) ~= "string" or sender == "" then sender = playerName end
	if self:LineMatches(text, sender) then
		self:Send(COMM_PREFIX_ADD, sender, "RAID")
	end
end

-- Addon messages --------------------------------------------------------------

local function inLockdown()
	return C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
end

-- Inside instances and boss fights addon messages are refused. Hold them and
-- send them once the restriction ends. The player's own change is applied to
-- their list right away, after the current click has finished (a click handler
-- must not redraw the rows its secure action still reads); the loopback of the
-- later send is then ignored so the change is not applied twice.
function RS:Send(prefix, message, distribution)
	if inLockdown() then
		table.insert(self.outbox, { prefix, message, distribution })
		self:ScheduleTimer("FlushOutbox", 2)
		if not self.lockdownNoted then
			self.lockdownNoted = true
			print(L["LockdownHeld"])
		end
		self:ScheduleTimer("ApplyHeld", 0.01, { prefix, message, distribution })
		return
	end
	self:SendCommMessage(prefix, message, distribution)
end

function RS:ApplyHeld(m)
	self:OnCommReceived(m[1], m[2], m[3], (UnitName("player")))
end

-- True when this message is the loopback of one flushed from the outbox.
local function isOwnLoopback(self, prefix, message, sender)
	if type(sender) ~= "string" or sender:match("^[^-]+") ~= (UnitName("player")) then return false end
	for i, m in ipairs(self.flushed) do
		if m[1] == prefix and m[2] == message then
			table.remove(self.flushed, i)
			return true
		end
	end
	return false
end

function RS:FlushOutbox()
	if #self.outbox == 0 then return end
	if inLockdown() then
		self:ScheduleTimer("FlushOutbox", 2)
		return
	end
	local pending = self.outbox
	self.outbox = {}
	self.lockdownNoted = false
	for _, m in ipairs(pending) do
		table.insert(self.flushed, m)
		self:SendCommMessage(m[1], m[2], m[3])
	end
end

-- Roster and list -------------------------------------------------------------

function RS:getRaidMembers()
	if not IsInRaid() then return nil end
	local members = GetNumGroupMembers()
	if members <= 0 then return nil end
	local roster = {}
	local zone = GetZoneText()
	for i = 1, members do
		local rName, _, _, _, rClass, rfileName, rZone = GetRaidRosterInfo(i)
		if rName and rClass and rfileName then
			roster[i] = { rIndex = i, rName = rName, rClass = rClass, rfileName = rfileName, rZone = rZone }
		end
	end
	RaidSummonRaidMembersDB = roster
	return roster
end

local function inRoster(roster, name)
	for _, m in pairs(roster or {}) do
		if m.rName == name then return true end
	end
	return false
end

-- The roster name of the unit a menu was opened on. contextData.name is only
-- the first name; Forever puts the surname in contextData.surname, and the
-- roster holds the full name. The unit's raid slot is authoritative when known.
function RS:MenuRosterName(contextData)
	local roster = self:getRaidMembers()
	if not roster then return nil end
	local unit = contextData.unit
	if type(unit) == "string" and not issecretvalue(unit) then
		local i = tonumber(unit:match("^raid(%d+)$"))
		if not i then
			for n = 1, GetNumGroupMembers() do
				local same = UnitIsUnit(unit, "raid" .. n)
				if not issecretvalue(same) and same then i = n break end
			end
		end
		if i and roster[i] then return roster[i].rName end
	end
	local first, surname = contextData.name, contextData.surname
	if type(first) ~= "string" or issecretvalue(first) then return nil end
	if type(surname) == "string" and not issecretvalue(surname) and surname ~= "" and inRoster(roster, first .. " " .. surname) then
		return first .. " " .. surname
	end
	if inRoster(roster, first) then return first end
	return nil
end

function RS:MenuAction(contextData, method)
	local name = self:MenuRosterName(contextData)
	if not name then
		print(L["MenuNoMatch"])
		return
	end
	self[method](self, nil, name)
end

function RS:AddToList(name)
	if hasValue(self.list, name) then return false end
	table.insert(self.list, name)
	self.since[name] = GetTime()
	return true
end

function RS:RemoveFromList(name)
	local i = indexOf(self.list, name)
	if not i then return false end
	table.remove(self.list, i)
	self.since[name] = nil
	return true
end

function RS:GroupEvent()
	self.flushed = {}
	self.list, self.since = {}, {}
	self:UpdateList()
end

function RS:GROUP_ROSTER_UPDATE()
	local roster = self:getRaidMembers()
	-- walk backwards: removing while walking forwards skips the next name
	for i = #self.list, 1, -1 do
		if not inRoster(roster, self.list[i]) then
			self.since[self.list[i]] = nil
			table.remove(self.list, i)
		end
	end
	self:UpdateList()
end

function RS:PLAYER_REGEN_ENABLED()
	self:FlushOutbox()
	if self.rosterDirty then self:UpdateList() end
end

-- Sync ------------------------------------------------------------------------

function RS:OnCommReceived(prefix, message, distribution, sender)
	if isOwnLoopback(self, prefix, message, sender) then return end
	if prefix == COMM_PREFIX_ADD or prefix == COMM_PREFIX_ADD_MANUAL then
		local roster = self:getRaidMembers()
		if inRoster(roster, message) and self:AddToList(message) then
			if prefix == COMM_PREFIX_ADD_MANUAL then
				print(L["MemberAdded"](message, sender))
			end
			self:UpdateList()
			if self.db.profile.flashwindow then FlashClientIcon() end
		end
	elseif prefix == COMM_PREFIX_REMOVE or prefix == COMM_PREFIX_REMOVE_MANUAL then
		if self:RemoveFromList(message) then
			if prefix == COMM_PREFIX_REMOVE_MANUAL then
				print(L["MemberRemoved"](message, sender))
			end
			self:UpdateList()
		end
	elseif prefix == COMM_PREFIX_ADD_ALL then
		if not IsInRaid() then return end
		local roster = self:getRaidMembers()
		local zone = GetZoneText()
		if zone == "" then zone = nil end
		for _, m in pairs(roster or {}) do
			-- only add players who are not in the current zone
			if zone ~= m.rZone then self:AddToList(m.rName) end
		end
		self:UpdateList()
		print(L["AddAllMessage"])
	end
end

-- Summoning -------------------------------------------------------------------

-- Checks run before the Ritual of Summoning is cast from a row. Returns true
-- when the cast should go ahead. Who is summoned, and the announcement and
-- removal, are decided from the player's own cast events, so a cast started any
-- other way (action bar, key binding, macro) is handled the same.
function RS:PrepareSummon(name, unitIsExplicit, unit)
	if InCombatLockdown() then
		print(L["Lockdown"])
		return false
	end
	local _, classFilename = UnitClass("player")
	if classFilename ~= "WARLOCK" then return false end
	if not self:getRaidMembers() then
		print(L["noRaid"])
		return false
	end
	-- The ritual has no unit target: it summons whoever is selected. A raid board
	-- row targets its unit inside the same secure click, so it skips the check; a
	-- legacy row's right-click keeps the rule that the current target must be the
	-- player on the row.
	if not unitIsExplicit then
		local targetname = UnitName("target")
		if targetname == nil then return false end
		-- Compare units, not names: Forever returns a surname where retail
		-- returns a realm, so no UnitName form equals the roster name.
		local same = UnitIsUnit("target", unit)
		if issecretvalue(same) or not same then
			print(L["TargetMissmatch"](targetname, name))
			return false
		end
	end
	if UnitPower("player") < MIN_SUMMON_MANA then
		print(L["NotEnoughMana"])
		return false
	end
	return true
end

local RITUAL_OF_SUMMONING_ID = 698

-- The roster name of the raid member the player has targeted, or nil. Matched
-- by unit identity because Forever's UnitName never equals the roster name.
function RS:TargetRosterName()
	local roster = self:getRaidMembers()
	if not roster then return nil end
	for n = 1, GetNumGroupMembers() do
		local same = UnitIsUnit("target", "raid" .. n)
		if not issecretvalue(same) and same and roster[n] then return roster[n].rName end
	end
	return nil
end

-- The ritual counts as soon as it starts, not when it succeeds: removing the
-- player then tells other warlocks not to start the same summon. An interrupted
-- cast therefore leaves the player off the list. Only a listed player is
-- announced. The local removal comes first so a refused chat message or addon
-- message cannot leave the player listed.
function RS:SummonCastStarted(_, unit, _, spellID)
	if unit ~= "player" or issecretvalue(spellID) or spellID ~= RITUAL_OF_SUMMONING_ID then return end
	local name = self:TargetRosterName()
	if not name then return end
	if self:RemoveFromList(name) then
		self:UpdateList()
		self:Send(COMM_PREFIX_REMOVE, name, "RAID")
		self:sendChatMsg(name)
	end
end

-- Whether Blizzard's secure handler acts on this phase of a click. A button
-- registered for both phases is dispatched on one of them, set by the key-down
-- CVar; acting in PreClick on the other phase would announce a cast that never fires.
function RS.ActsOnPhase(row, down)
	local onDown = SecureActionButton_ShouldUseOnKeyDown and SecureActionButton_ShouldUseOnKeyDown(row) or false
	return (down and true or false) == (onDown and true or false)
end

function RS:RequestRemoval(name)
	if hasValue(self.list, name) then
		self:Send(COMM_PREFIX_REMOVE_MANUAL, name, "RAID")
	end
end

local function say(message, chatType, target)
	C_ChatInfo.SendChatMessage(message, chatType, nil, target)
end

function RS:sendChatMsg(targetname)
	local zonetext, subzonetext = GetZoneText(), GetSubZoneText()
	if zonetext == "" then zonetext = nil end
	if subzonetext == "" then subzonetext = nil end
	local p = self.db.profile

	if p.zone and p.whisper and zonetext and subzonetext then
		say(L["SummonAnnounceWZS"](zonetext, subzonetext), "WHISPER", targetname)
	elseif p.zone and p.whisper and zonetext then
		say(L["SummonAnnounceWZ"](zonetext), "WHISPER", targetname)
	elseif not p.zone and p.whisper then
		say(L["SummonAnnounceW"], "WHISPER", targetname)
	end

	local channel
	if IsInRaid() then channel = "RAID" elseif IsInGroup() then channel = "PARTY" else channel = "SAY" end

	if p.zone and p.raidmsg and zonetext and subzonetext then
		say(L["SummonAnnounceRZS"](targetname, zonetext, subzonetext), channel)
	elseif p.zone and p.raidmsg and zonetext then
		say(L["SummonAnnounceRZ"](targetname, zonetext), channel)
	elseif not p.zone and p.raidmsg then
		say(L["SummonAnnounceR"](targetname), channel)
	end
end

-- Window model ----------------------------------------------------------------

-- The role the raid assigned ("TANK", "HEALER", "DAMAGER" or "NONE"), or nil
-- when Forever hands it back secret. The secret test comes first: comparing a
-- secret value raises an error.
local function assignedRole(index)
	local role = UnitGroupRolesAssigned("raid" .. index)
	if issecretvalue(role) then return nil end
	return role
end

-- Summon order: tanks, then warlocks, then healers, then everyone else. A
-- warlock set as tank goes with the tanks. Without roles this leaves warlocks
-- first, as RaidSummon always ordered them.
local function summonRank(role, fileName)
	if role == "TANK" then return 1 end
	if fileName == "WARLOCK" then return 2 end
	if role == "HEALER" then return 3 end
	return 4
end

-- Splits the raid into waiting, away (other zone) and here, with the waiting
-- players in summon order. No frame code here, so it can be tested without a client.
function RS:BuildModel()
	local model = { waiting = {}, away = {}, here = {}, total = 0 }
	local roster = self:getRaidMembers()
	if not roster then return model end
	local zone = GetZoneText()
	if zone == "" then zone = nil end
	local byName = {}
	for _, m in pairs(roster) do
		byName[m.rName] = m
		model.total = model.total + 1
	end
	local now = GetTime()
	for _, name in ipairs(self.list) do
		local m = byName[name]
		if m then
			table.insert(model.waiting, {
				name = name, index = m.rIndex, fileName = m.rfileName, zone = m.rZone,
				rank = summonRank(assignedRole(m.rIndex), m.rfileName), waited = now - (self.since[name] or now),
			})
		end
	end
	-- stable: table.sort is not, and equal rows would flicker between refreshes
	for i, w in ipairs(model.waiting) do w.order = i end
	table.sort(model.waiting, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		return a.order < b.order
	end)
	local waitingSet = {}
	for _, w in ipairs(model.waiting) do waitingSet[w.name] = true end
	local ordered = {}
	for _, m in pairs(roster) do table.insert(ordered, m) end
	table.sort(ordered, function(a, b) return a.rIndex < b.rIndex end)
	for _, m in ipairs(ordered) do
		if not waitingSet[m.rName] then
			if zone ~= m.rZone then
				table.insert(model.away, { name = m.rName, fileName = m.rfileName, zone = m.rZone or "" })
			else
				table.insert(model.here, { name = m.rName, fileName = m.rfileName })
			end
		end
	end
	return model
end

function RS:UpdateList()
	if InCombatLockdown() then
		-- secure rows cannot change in combat; PLAYER_REGEN_ENABLED redraws
		self.rosterDirty = true
		return
	end
	self.rosterDirty = false
	local model = self:BuildModel()
	if self:GetWindowStyle() == "legacy" then
		self:RenderLegacy(model)
		self:HideBoard()
	else
		self:RenderBoard(model)
		if self.legacy then self.legacy:Hide() end
	end
end

-- Window styles ---------------------------------------------------------------

-- An unknown saved value counts as the raid board.
function RS:GetWindowStyle()
	return self.db.profile.skin == "legacy" and "legacy" or "board"
end

function RS:ActiveWindow()
	return self:GetWindowStyle() == "legacy" and self.legacy or self.board
end

function RS:IsWindowShown()
	local w = self:ActiveWindow()
	return w and w:IsShown()
end

function RS:ShowWindow()
	local w = self:ActiveWindow()
	if w then w:Show() end
end

function RS:HideWindow()
	local w = self:ActiveWindow()
	if w then w:Hide() end
end

-- Switches at once out of combat. Both windows hold secure buttons, which
-- cannot be shown or hidden in combat, so a switch then is refused.
function RS:SetWindowStyle(style)
	if style ~= "legacy" and style ~= "board" then return false end
	if InCombatLockdown() then
		print(L["Lockdown"])
		return false
	end
	local wasShown = self:IsWindowShown()
	self.db.profile.skin = style
	self:UpdateList()
	if wasShown then self:ShowWindow() end
	return true
end

function RS:ValuesSkin()
	return { legacy = L["SkinLegacy"], board = L["SkinBoard"] }
end

function RS:GetOptionSkin(info) return self:GetWindowStyle() end

function RS:SetOptionSkin(info, value)
	if value ~= "legacy" and value ~= "board" then
		print(L["SkinUnknown"])
		return
	end
	if self:SetWindowStyle(value) then
		print(L["SkinChanged"](value == "legacy" and L["SkinLegacy"] or L["SkinBoard"]))
	end
end

-- Options and commands --------------------------------------------------------

function RS:ChatCommand(input)
	if not input or input:trim() == "" then
		self:ExecuteHelp()
	else
		LibStub("AceConfigCmd-3.0"):HandleCommand("rs", TOC_NAME, input)
	end
end

function RS:GetOptionWhisper(info) return self.db.profile.whisper end
function RS:GetOptionRaidmsg(info) return self.db.profile.raidmsg end
function RS:GetOptionZone(info) return self.db.profile.zone end
function RS:GetOptionFlashwindow(info) return self.db.profile.flashwindow end

local function setToggle(self, key, value, enabledKey, disabledKey)
	self.db.profile[key] = value
	print(value == true and L[enabledKey] or L[disabledKey])
end

function RS:SetOptionWhisper(info, value) setToggle(self, "whisper", value, "OptionWhisperEnabled", "OptionWhisperDisabled") end
function RS:SetOptionRaidmsg(info, value) setToggle(self, "raidmsg", value, "OptionRaidmsgEnabled", "OptionRaidmsgDisabled") end
function RS:SetOptionZone(info, value) setToggle(self, "zone", value, "OptionZoneEnabled", "OptionZoneDisabled") end
function RS:SetOptionFlashwindow(info, value) setToggle(self, "flashwindow", value, "OptionFlashwindowEnabled", "OptionFlashwindowDisabled") end

function RS:ExecuteHelp()
	print(L["OptionHelpPrint"])
end

function RS:ExecuteConfig()
	Settings.OpenToCategory(self.categoryID)
end

function RS:ExecuteList()
	if #self.list == 0 then
		print(L["OptionListEmpty"])
	else
		for _, v in ipairs(self.list) do
			print(L["OptionList"])
			print(tostring(v))
		end
	end
end

function RS:ExecuteClear()
	self.list, self.since = {}, {}
	self:UpdateList()
	print(L["OptionClear"])
end

function RS:ExecuteToggle()
	if InCombatLockdown() then
		print(L["Lockdown"])
		return
	end
	if self:IsWindowShown() then
		self.pinned = false
		self:HideWindow()
	else
		self.pinned = true
		self:UpdateList()
		self:ShowWindow()
	end
end

function RS:ExecuteShow()
	if InCombatLockdown() then
		print(L["Lockdown"])
		return
	end
	self.pinned = true
	self:UpdateList()
	self:ShowWindow()
end

function RS:SetOptionAdd(info, input)
	if input and input:trim() ~= "" then
		self:Send(COMM_PREFIX_ADD_MANUAL, input, "RAID")
	end
end

function RS:SetOptionRemove(info, input)
	if input and input:trim() ~= "" then
		self:Send(COMM_PREFIX_REMOVE_MANUAL, input, "RAID")
	end
end

function RS:ValuesRemoveSel(info)
	local playerlist = {}
	for _, v in ipairs(self.list or {}) do
		playerlist[v] = v
	end
	return playerlist
end

function RS:ExecuteAddAll()
	self:Send(COMM_PREFIX_ADD_ALL, COMM_PREFIX_ADD_ALL, "RAID")
end

function RS:ExecuteKWList()
	if next(self.db.profile.keywords) == nil then
		print(L["OptionListEmpty"])
	else
		print(L["OptionKWList"])
		for _, v in ipairs(self.db.profile.keywords) do
			print(v)
		end
	end
end

function RS:SetKWAdd(info, input)
	if input then
		if hasValue(self.db.profile.keywords, input) then
			print(L["OptionKWAddDuplicate"](input))
		else
			print(L["OptionKWAddAdded"](input))
			table.insert(self.db.profile.keywords, input)
		end
	end
end

function RS:SetKWRemove(info, input)
	if input then
		local index = indexOf(self.db.profile.keywords, input)
		if index then
			print(L["OptionKWRemoveRemoved"](input))
			table.remove(self.db.profile.keywords, index)
		else
			print(L["OptionKWRemoveNF"](input))
		end
	end
end

function RS:ValuesKWRemoveSel(info)
	local kwlist = {}
	for _, v in ipairs(self.db.profile.keywords or {}) do
		table.insert(kwlist, v)
	end
	return kwlist
end

function RS:SetKWRemoveSel(info, input)
	-- input is an index into the profile's keyword table
	if input and self.db.profile.keywords then
		print(L["OptionKWRemoveRemoved"](self.db.profile.keywords[input]))
		table.remove(self.db.profile.keywords, input)
	end
end

function RS:RefreshConfig()
	-- the window style is saved per profile; redraw so the new profile's style
	-- shows. In combat UpdateList waits for the end of combat.
	if self.board and self.legacy then
		local wasShown = self.board:IsShown() or self.legacy:IsShown()
		self:UpdateList()
		if wasShown and not InCombatLockdown() then self:ShowWindow() end
	end
	if not self.db.profile.keywordsinit then
		self.db.profile.keywords = { "^123$", "^sum", "^port" }
		self.db.profile.keywordsinit = true
	end
end

-- Fills the active window with sample players for screenshots and layout checks:
-- /script RaidSummonForever:DummyFill()
function RS:DummyFill()
	local classes = { "WARLOCK", "SHAMAN", "PALADIN", "MAGE", "HUNTER", "DRUID", "PRIEST", "ROGUE", "WARRIOR" }
	local names = { "Nyx", "Zeus", "Eros", "Hera", "Artemis", "Athene", "Demeter", "Aphrodite", "Ares", "Kronos" }
	local model = { waiting = {}, away = {}, here = {}, total = 20 }
	for i, name in ipairs(names) do
		table.insert(model.waiting, { name = name, fileName = classes[(i - 1) % #classes + 1], index = i, waited = i * 17 })
	end
	table.insert(model.away, { name = "Garrick", fileName = "PALADIN", zone = "Stranglethorn Vale" })
	table.insert(model.away, { name = "Sefa", fileName = "DRUID", zone = "Un'Goro Crater" })
	for _, name in ipairs({ "Ondrel", "Tilda", "Harkon", "Ivra", "Dunmore", "Pell", "Quin", "Rhosyn" }) do
		table.insert(model.here, { name = name, fileName = "MAGE" })
	end
	if self:GetWindowStyle() == "legacy" then
		self:RenderLegacy(model)
	else
		self:RenderBoard(model)
	end
	self:ShowWindow()
end
