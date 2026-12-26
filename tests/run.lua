-- Run from the repository root: lua5.1 tests/run.lua
package.path = "tests/?.lua;" .. package.path
local stub = require("wow_stub")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1; print("ok   " .. name)
	else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(actual, expected, what)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
	end
end

local function raid20()
	local r = {}
	local names = { "Nyx", "Zeus", "Eros", "Hera", "Artemis", "Athene", "Demeter", "Aphrodite", "Ares", "Kronos" }
	local classes = { "WARLOCK", "SHAMAN", "PALADIN", "MAGE", "HUNTER", "DRUID", "PRIEST", "ROGUE", "WARRIOR", "MAGE" }
	for i, n in ipairs(names) do r[i] = { name = n, class = classes[i], zone = "Wyrmbog" } end
	r[2].zone = "Stranglethorn Vale"
	r[9].zone = "Un'Goro Crater"
	return r
end

local function fresh(opts)
	local env = stub.new(opts or { roster = raid20() })
	stub.enable(env)
	return env
end

local function waitFor(RS, names)
	for _, n in ipairs(names) do RS:OnCommReceived("RSADD", n, "RAID", "Nyx") end
end

-- Keywords ------------------------------------------------------------------

test("default keywords ^123$, ^sum, ^port ask for a summon", function()
	local env = fresh()
	local RS = env.RS
	eq(table.concat(RS.db.profile.keywords, " "), "^123$ ^sum ^port", "default keywords")
	for _, line in ipairs({ "123", "summon please", "sum", "port me" }) do
		eq(RS:LineMatches(line, "Zeus"), true, line)
	end
	for _, line in ipairs({ "1234", "hello", "can someone summon me", "transport" }) do
		eq(RS:LineMatches(line, "Zeus"), false, line)
	end
end)

test("a matching chat line sends one RSADD for its sender", function()
	local env = fresh()
	env.RS:msgParser("CHAT_MSG_RAID", "123", "Zeus-Realm", "", "", "Zeus")
	eq(#env.comm, 1, "messages sent")
	eq(env.comm[1][1], "RSADD", "prefix")
	eq(env.comm[1][2], "Zeus", "payload")
	eq(env.comm[1][3], "RAID", "channel")
end)

test("secret chat lines are skipped and never reach string.find", function()
	local env = fresh()
	local secretText, secretName = "123 (secret text)", "Zeus (secret name)"
	env.secret[secretText] = true
	env.secret[secretName] = true
	local realFind, calls = string.find, 0
	string.find = function(...) calls = calls + 1; return realFind(...) end
	env.RS:msgParser("CHAT_MSG_RAID", secretText, "Zeus", "", "", "Zeus")
	env.RS:msgParser("CHAT_MSG_RAID", "123", secretName, "", "", secretName)
	string.find = realFind
	eq(calls, 0, "string.find calls")
	eq(#env.comm, 0, "messages sent")
end)

test("a line is skipped when only the sender is secret", function()
	local env = fresh()
	env.secret["opaque"] = true
	env.RS:msgParser("CHAT_MSG_SAY", "123", "Hera", "", "", "opaque")
	env.RS:msgParser("CHAT_MSG_SAY", "123", "opaque", "", "", "Hera")
	eq(#env.comm, 0, "messages sent")
end)

test("a malformed keyword pattern does not stop later keywords", function()
	local env = fresh()
	table.insert(env.RS.db.profile.keywords, 1, "[")
	eq(env.RS:LineMatches("port", "Zeus"), true, "later keyword still matches")
end)

-- Sync --------------------------------------------------------------------------

test("RSADD adds raid members once and ignores strangers", function()
	local env = fresh()
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Hera")
	RS:OnCommReceived("RSADD", "Stranger", "RAID", "Hera")
	eq(#RS.list, 1, "list size")
	eq(RS.list[1], "Zeus", "name")
	eq(env.flashed, 1, "flashed once for the one real add")
end)

test("RSADDM adds and prints who asked", function()
	local env = fresh()
	env.RS:OnCommReceived("RSADDM", "Hera", "RAID", "Nyx")
	eq(env.RS.list[1], "Hera", "name")
	eq(env.prints[#env.prints], env.L["MemberAdded"]("Hera", "Nyx"), "message")
end)

test("RSRM and RSRMM remove, RSRMM prints who asked", function()
	local env = fresh()
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	RS:OnCommReceived("RSADD", "Hera", "RAID", "Nyx")
	RS:OnCommReceived("RSRM", "Zeus", "RAID", "Nyx")
	eq(table.concat(RS.list, ","), "Hera", "after RSRM")
	RS:OnCommReceived("RSRMM", "Hera", "RAID", "Nyx")
	eq(#RS.list, 0, "after RSRMM")
	eq(env.prints[#env.prints], env.L["MemberRemoved"]("Hera", "Nyx"), "message")
end)

test("RSADDALL adds only players outside the current zone", function()
	local env = fresh()
	env.RS:OnCommReceived("RSADDALL", "RSADDALL", "RAID", "Nyx")
	table.sort(env.RS.list)
	eq(table.concat(env.RS.list, ","), "Ares,Zeus", "added") -- Zeus and Ares are in other zones
end)

test("leaving the raid drops players from the list without skipping neighbours", function()
	local env = fresh()
	local RS = env.RS
	for _, n in ipairs({ "Zeus", "Eros", "Hera" }) do RS:OnCommReceived("RSADD", n, "RAID", "Nyx") end
	table.remove(env.state.roster, 3) -- Eros leaves
	table.remove(env.state.roster, 2) -- Zeus leaves; Hera is now at slot 2
	RS:GROUP_ROSTER_UPDATE()
	eq(table.concat(RS.list, ","), "Hera", "remaining")
end)

-- Summon checks and announcements ------------------------------------------------

test("summoning announces by whisper and raid with zone and subzone through C_ChatInfo", function()
	local env = fresh({ roster = raid20(), zone = "Orgrimmar", subzone = "Valley of Wisdom", target = "Zeus" })
	env.RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	eq(env.RS:PrepareSummon("Zeus", false, "raid2"), true, "allowed")
	eq(#env.sent, 0, "nothing announced before the cast starts")
	env.RS:SummonCastStarted("UNIT_SPELLCAST_START", "player", "guid", 698)
	eq(#env.sent, 2, "messages")
	eq(env.sent[1].chatType, "WHISPER", "whisper type")
	eq(env.sent[1].target, "Zeus", "whisper target")
	eq(env.sent[1].msg, "RaidSummon: Summoning you to Orgrimmar - Valley of Wisdom", "whisper text")
	eq(env.sent[2].chatType, "RAID", "raid type")
	eq(env.sent[2].msg, "RaidSummon: Summoning Zeus to Orgrimmar - Valley of Wisdom", "raid text")
	eq(env.comm[#env.comm][1], "RSRM", "removal synced")
	eq(env.comm[#env.comm][2], "Zeus", "removal payload")
end)

test("announcements without a subzone, or with zone mentions off", function()
	local env = fresh({ roster = raid20(), zone = "Orgrimmar", target = "Zeus" })
	local function summon()
		env.RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
		env.RS:PrepareSummon("Zeus", false, "raid2")
		env.RS:SummonCastStarted("UNIT_SPELLCAST_START", "player", "guid", 698)
	end
	summon()
	eq(env.sent[1].msg, "RaidSummon: Summoning you to Orgrimmar", "whisper")
	eq(env.sent[2].msg, "RaidSummon: Summoning Zeus to Orgrimmar", "raid")
	env.sent = {}
	env.RS.db.profile.zone = false
	summon()
	eq(env.sent[1].msg, "RaidSummon: Summoning you", "whisper without zone")
	eq(env.sent[2].msg, "RaidSummon: Summoning Zeus", "raid without zone")
	env.sent = {}
	env.RS.db.profile.whisper = false
	env.RS.db.profile.raidmsg = false
	summon()
	eq(#env.sent, 0, "everything off")
end)

test("a target that is not the clicked name aborts the summon", function()
	local env = fresh({ roster = raid20(), target = "Hera" })
	eq(env.RS:PrepareSummon("Zeus", false, "raid2"), false, "allowed")
	eq(#env.sent, 0, "messages")
	eq(env.prints[#env.prints], env.L["TargetMissmatch"]("Hera", "Zeus"), "message")
end)

test("under 300 mana aborts, 300 casts", function()
	local env = fresh({ roster = raid20(), target = "Zeus", mana = 299 })
	eq(env.RS:PrepareSummon("Zeus", false, "raid2"), false, "299 mana")
	eq(env.prints[#env.prints], env.L["NotEnoughMana"], "message")
	env.state.mana = 300
	eq(env.RS:PrepareSummon("Zeus", false, "raid2"), true, "300 mana")
end)

test("the raid board's left-click summon needs no target but still checks mana and class", function()
	local env = fresh({ roster = raid20(), target = nil, mana = 2450 })
	eq(env.RS:PrepareSummon("Zeus", true), true, "no target")
	env.state.mana = 299
	eq(env.RS:PrepareSummon("Zeus", true), false, "299 mana")
	eq(env.prints[#env.prints], env.L["NotEnoughMana"], "message")
	env.state.mana = 2450
	env.state.class = "MAGE"
	eq(env.RS:PrepareSummon("Zeus", true), false, "mage")
end)

test("summoning in combat is refused", function()
	local env = fresh({ roster = raid20(), target = "Zeus" })
	env.state.combat = true
	eq(env.RS:PrepareSummon("Zeus", false, "raid2"), false, "allowed")
	eq(env.prints[#env.prints], env.L["Lockdown"], "message")
end)

-- Addon message lockdown ----------------------------------------------------------

test("addon messages wait out a lockdown and go out once afterwards", function()
	local env = fresh()
	local RS = env.RS
	env.state.lockdown = true
	RS:Send("RSADD", "Zeus", "RAID")
	RS:Send("RSRM", "Hera", "RAID")
	eq(#env.comm, 0, "sent during lockdown")
	RS:FlushOutbox()
	eq(#env.comm, 0, "still locked")
	env.state.lockdown = false
	RS:FlushOutbox()
	RS:FlushOutbox()
	eq(#env.comm, 2, "sent after")
	eq(env.comm[1][1] .. env.comm[2][1], "RSADDRSRM", "order kept")
end)

-- Own changes inside a lockdown -------------------------------------------------

test("an add and a removal made during lockdown show soon and sync later", function()
	local env = fresh()
	local RS = env.RS
	env.state.lockdown = true
	RS:SetOptionAdd(nil, "Zeus")
	env.runTimers()
	eq(table.concat(RS.list, ","), "Zeus", "after add")
	eq(#env.comm, 0, "nothing sent yet")
	RS:SetOptionRemove(nil, "Zeus")
	env.runTimers()
	eq(#RS.list, 0, "after remove")
	local notes = 0
	for _, p in ipairs(env.prints) do if p == env.L["LockdownHeld"] then notes = notes + 1 end end
	eq(notes, 1, "lockdown note printed once")
	env.state.lockdown = false
	RS:FlushOutbox()
	eq(#env.comm, 2, "synced after")
	eq(env.comm[1][1], "RSADDM", "first prefix")
end)

test("flushed messages come back as loopback without changing the list or printing", function()
	local env = fresh()
	local RS = env.RS
	env.state.lockdown = true
	RS:SetOptionAdd(nil, "Zeus")
	RS:Send("RSADDALL", "RSADDALL", "RAID")
	RS:Send("RSRM", "Zeus", "RAID")
	env.runTimers()
	local listAfter, printsAfter, flashAfter = table.concat(RS.list, ","), #env.prints, env.flashed
	eq(listAfter, "Ares", "Zeus summoned away, Ares added by AddAll")
	env.state.lockdown = false
	RS:FlushOutbox()
	for _, m in ipairs(env.comm) do RS:OnCommReceived(m[1], m[2], m[3], "Nyx") end
	eq(table.concat(RS.list, ","), listAfter, "list")
	eq(#env.prints, printsAfter, "prints")
	eq(env.flashed, flashAfter, "flashes")
	-- a later add by the same player is not swallowed
	RS:OnCommReceived("RSADDM", "Hera", "RAID", "Nyx")
	eq(RS.list[#RS.list], "Hera", "later add")
end)

test("a summon click in lockdown keeps the clicked row's unit until the click is done", function()
	local env = fresh({ roster = raid20(), target = "Zeus" })
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	RS:OnCommReceived("RSADD", "Hera", "RAID", "Nyx")
	local row = RS.board.waitingRows[1]
	eq(row:GetAttribute("unit"), "raid2", "Zeus first")
	env.state.lockdown = true
	RS:BoardRowPreClick(row, "LeftButton", true)
	eq(row:GetAttribute("unit"), "raid2", "row unit after left-click PreClick")
	env.state.ctrl = true
	RS:BoardRowPreClick(row, "LeftButton", true)
	eq(row:GetAttribute("unit"), "raid2", "row unit after ctrl-click")
	env.runTimers()
	eq(row:GetAttribute("unit"), "raid4", "next player once the click is over")
end)

-- Window --------------------------------------------------------------------------

test("model puts waiting warlocks first and splits the rest by zone", function()
	local env = fresh()
	local RS = env.RS
	for _, n in ipairs({ "Hera", "Nyx", "Zeus", "Eros" }) do RS:OnCommReceived("RSADD", n, "RAID", "Eros") end
	local m = RS:BuildModel()
	local w = {}
	for _, e in ipairs(m.waiting) do table.insert(w, e.name) end
	eq(table.concat(w, ","), "Nyx,Hera,Zeus,Eros", "waiting order")
	eq(m.waiting[1].index, 1, "raid index of Nyx")
	eq(#m.away, 1, "away") -- Ares in Un'Goro; Zeus is waiting
	eq(m.away[1].name, "Ares", "away name")
	eq(m.away[1].zone, "Un'Goro Crater", "away zone")
	eq(#m.here, 5, "here")
	eq(m.total, 10, "total")
end)

-- Summon priority -----------------------------------------------------------------
-- Intent: the owner asked for tanks to be summoned first, then warlocks, then
-- healers, by the raid roles Forever now has; with no role set the order stays
-- warlocks first (the test above).

local function rolesRaid()
	return {
		{ name = "Nyx", class = "WARLOCK", zone = "Wyrmbog", role = "DAMAGER" },
		{ name = "Zeus", class = "SHAMAN", zone = "Wyrmbog", role = "HEALER" },
		{ name = "Eros", class = "WARRIOR", zone = "Wyrmbog", role = "TANK" },
		{ name = "Hera", class = "MAGE", zone = "Wyrmbog", role = "DAMAGER" },
		{ name = "Artemis", class = "WARLOCK", zone = "Wyrmbog", role = "TANK" },
		{ name = "Athene", class = "PRIEST", zone = "Wyrmbog", role = "HEALER" },
		{ name = "Demeter", class = "ROGUE", zone = "Wyrmbog", role = "NONE" },
		{ name = "Aphrodite", class = "DRUID", zone = "Wyrmbog", role = "TANK" },
		{ name = "Ares", class = "WARLOCK", zone = "Wyrmbog", role = "NONE" },
	}
end

local function waitingNames(model)
	local w = {}
	for _, e in ipairs(model.waiting) do table.insert(w, e.name) end
	return table.concat(w, ",")
end

test("waiting players go tanks, warlocks, healers, then the rest, each in request order", function()
	local env = fresh({ roster = rolesRaid() })
	local RS = env.RS
	waitFor(RS, { "Hera", "Zeus", "Nyx", "Eros", "Demeter", "Athene", "Ares", "Aphrodite", "Artemis" })
	-- Artemis is a warlock set as tank, so goes with the tanks
	eq(waitingNames(RS:BuildModel()), "Eros,Aphrodite,Artemis,Nyx,Ares,Zeus,Athene,Hera,Demeter", "waiting order")
end)

test("a role Forever hands back secret counts as no role", function()
	local raid = rolesRaid()
	local env = fresh({ roster = raid })
	local RS = env.RS
	-- only Eros answers TANK among these three, and that answer is secret
	env.secret["TANK"] = true
	waitFor(RS, { "Hera", "Eros", "Nyx" })
	eq(waitingNames(RS:BuildModel()), "Nyx,Hera,Eros", "Eros without a readable role")
end)

test("a role change redraws both window styles in the new order", function()
	local raid = rolesRaid()
	raid[3].role = "NONE" -- Eros has no role yet
	local env = fresh({ roster = raid })
	local RS = env.RS
	waitFor(RS, { "Hera", "Eros" })
	eq(RS.board.waitingRows[1].playerName, "Hera", "request order before roles")
	raid[3].role = "TANK"
	RS[env.events["PLAYER_ROLES_ASSIGNED"]](RS, "PLAYER_ROLES_ASSIGNED")
	eq(RS.board.waitingRows[1].playerName, "Eros", "board: tank first")
	eq(RS.board.waitingRows[1]:GetAttribute("unit"), "raid3", "board: summon goes to the tank")
	RS:SetOptionSkin(nil, "legacy")
	eq(RS.legacy.rows[1].playerName, "Eros", "legacy: tank first")
	eq(RS.legacy.rows[1]:GetAttribute("unit"), "raid3", "legacy: summon goes to the tank")
	eq(RS.legacy.rows[2].playerName, "Hera", "legacy: then the rest")
end)

test("rows are drawn with secure target and cast attributes", function()
	local env = fresh()
	local RS = env.RS
	env.state.time = 100
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	env.state.time = 165
	RS:UpdateList()
	local row = env.G.RaidSummonForeverBoard and RS.board.waitingRows[1]
	eq(row.playerName, "Zeus", "row name")
	eq(row:GetAttribute("type1"), "macro", "left click")
	eq(row:GetAttribute("macrotext1"), "/target raid2\n/cast Ritual of Summoning", "left click macro")
	eq(row:GetAttribute("unit"), "raid2", "unit")
	eq(row:GetAttribute("type2"), "target", "right click")
	eq(row.wait:GetText(), "1:05", "wait text")
	eq(RS.board:IsShown(), true, "board shown")
	eq(RS.board.waitingRows[2]:IsShown(), false, "unused row hidden")
end)

test("rows and attributes do not change in combat and are redrawn after it", function()
	local env = fresh()
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	env.state.combat = true
	RS:OnCommReceived("RSADD", "Hera", "RAID", "Nyx")
	local second = RS.board.waitingRows[2]
	eq(second.playerName, nil, "second row in combat")
	eq(second:GetAttribute("unit"), nil, "unit in combat")
	eq(second:GetAttribute("type1"), nil, "type in combat")
	env.state.combat = false
	RS:PLAYER_REGEN_ENABLED()
	eq(second.playerName, "Hera", "second row after combat")
	eq(second:GetAttribute("unit"), "raid4", "unit after combat")
	eq(second:GetAttribute("type1"), "macro", "type after combat")
end)

-- Intent: the owner asked to drop the raid board's Summon button for a short
-- tip, with left-click summoning, right-click targeting and Alt or Ctrl removing.

test("a raid board left-click casts on the row's player, a failed check cancels it", function()
	local env = fresh({ roster = raid20(), target = "Hera", mana = 299 })
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	local row = RS.board.waitingRows[1]
	RS:BoardRowPreClick(row, "LeftButton", true)
	eq(row:GetAttribute("type1"), "", "cancelled under 300 mana")
	env.state.mana = 2450
	RS:BoardRowPreClick(row, "LeftButton", true)
	eq(row:GetAttribute("type1"), "macro", "allowed with someone else targeted")
	eq(#env.sent, 0, "nothing announced before the cast starts")
end)

test("a raid board right-click only targets and announces nothing", function()
	local env = fresh({ roster = raid20(), target = "Zeus" })
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	local row = RS.board.waitingRows[1]
	RS:BoardRowPreClick(row, "RightButton", true)
	eq(row:GetAttribute("type2"), "target", "right click")
	eq(#env.sent, 0, "announcements")
end)

test("alt- or ctrl-left-click on a raid board row asks everyone to remove the player and casts nothing", function()
	for _, key in ipairs({ "alt", "ctrl" }) do
		local env = fresh()
		local RS = env.RS
		RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
		env.state[key] = true
		RS:BoardRowPreClick(RS.board.waitingRows[1], "LeftButton", true)
		eq(env.comm[#env.comm][1], "RSRMM", key .. " prefix")
		eq(env.comm[#env.comm][2], "Zeus", key .. " payload")
		eq(#env.sent, 0, key .. " announcements")
	end
end)

test("the click tip shows under the waiting rows only while someone waits", function()
	local env = fresh()
	local RS = env.RS
	eq(RS.board.clickTip:GetText(), "Left: summon \194\183 Right: target\nAlt or Ctrl: remove", "tip text")
	RS:ExecuteToggle()
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	eq(RS.board.clickTip:IsShown(), true, "shown with a waiting player")
	RS:OnCommReceived("RSRM", "Zeus", "RAID", "Nyx")
	eq(RS.board:IsShown(), true, "board kept open by hand")
	eq(RS.board.clickTip:IsShown(), false, "hidden with nobody waiting")
end)

test("the window hides when the list empties unless it was opened by hand", function()
	local env = fresh()
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	RS:OnCommReceived("RSRM", "Zeus", "RAID", "Nyx")
	eq(RS.board:IsShown(), false, "auto-hidden")
	RS:ExecuteToggle()
	eq(RS.board:IsShown(), true, "opened by hand")
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	RS:OnCommReceived("RSRM", "Zeus", "RAID", "Nyx")
	eq(RS.board:IsShown(), true, "stays open")
end)

-- Intent: the owner asked that left click target and summon in one secure
-- click, and right click only target, whatever the key-down setting is.

for _, keyDown in ipairs({ true, false }) do
	local setting = keyDown and "key-down" or "key-up"
	local function boardRow(opts)
		opts = opts or {}
		opts.roster, opts.keyDown = raid20(), keyDown
		local env = fresh(opts)
		env.RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
		return env, env.RS.board.waitingRows[1]
	end

	test("left click targets the row's player and casts in one secure action, " .. setting, function()
		local env, row = boardRow({ target = "Hera" })
		local actions = {}
		for _, down in ipairs({ true, false }) do
			actions[#actions + 1] = env.click(row, "LeftButton", down)
		end
		eq(actions[1].type, "macro", "action type")
		eq(actions[1].macrotext, "/target raid2\n/cast Ritual of Summoning", "targets Zeus, then casts")
		eq(#env.sent, 0, "nothing announced before the cast starts")
		eq(env.RS.list[1], "Zeus", "still listed before the cast starts")
	end)

	test("right click only targets the row's player, " .. setting, function()
		local env, row = boardRow({ target = "Hera" })
		local actions = {}
		for _, down in ipairs({ true, false }) do
			actions[#actions + 1] = env.click(row, "RightButton", down)
		end
		eq(actions[1].type, "target", "action type")
		eq(actions[1].unit, "raid2", "unit")
		eq(#env.sent, 0, "nothing announced")
		eq(env.RS.list[1], "Zeus", "still listed")
	end)

	test("ctrl-left-click asks for the removal once across both phases, " .. setting, function()
		local env, row = boardRow()
		env.state.ctrl = true
		for _, down in ipairs({ true, false }) do env.click(row, "LeftButton", down) end
		local n = 0
		for _, m in ipairs(env.comm) do if m[1] == "RSRMM" then n = n + 1 end end
		eq(n, 1, "removal requests")
	end)

	test("a refused left click casts nothing and announces nothing, " .. setting, function()
		local env, row = boardRow({ mana = 100 })
		eq(env.click(row, "LeftButton", true), nil, "down")
		eq(env.click(row, "LeftButton", false), nil, "up")
		eq(#env.sent, 0, "nothing announced")
	end)
end

test("the announcement and removal wait for the player's own ritual to start", function()
	local env = fresh({ roster = raid20(), target = "Zeus" })
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	RS:BoardRowPreClick(RS.board.waitingRows[1], "LeftButton", true)
	eq(#env.sent, 0, "the click alone announces nothing")
	eq(#RS.list, 1, "the click alone removes nothing")
	RS:SummonCastStarted("UNIT_SPELLCAST_START", "party1", "guid", 698)
	RS:SummonCastStarted("UNIT_SPELLCAST_START", "player", "guid", 1459)
	eq(#env.sent, 0, "other casts announce nothing")
	eq(#RS.list, 1, "other casts remove nothing")
	RS:SummonCastStarted("UNIT_SPELLCAST_START", "player", "guid", 698)
	eq(#env.sent, 2, "whisper and raid message")
	eq(env.sent[1].target, "Zeus", "whisper to the targeted player")
	eq(env.comm[#env.comm][1], "RSRM", "removal synced")
	eq(env.comm[#env.comm][2], "Zeus", "removal payload")
end)

test("the summoned player leaves the list, however the cast was started", function()
	local env = fresh({ roster = raid20(), target = "Zeus" })
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	RS:OnCommReceived("RSADD", "Hera", "RAID", "Nyx")
	eq(table.concat(RS.list, ","), "Zeus,Hera", "listed before")
	-- no row click at all: action bar, key binding or macro
	RS:SummonCastStarted("UNIT_SPELLCAST_START", "player", "guid", 698)
	eq(table.concat(RS.list, ","), "Hera", "only the summoned player is gone")
	eq(#env.sent, 2, "announced")
end)

test("a summon started long after any click still removes the player", function()
	local env = fresh({ roster = raid20(), target = "Zeus" })
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	RS:BoardRowPreClick(RS.board.waitingRows[1], "LeftButton", true)
	env.state.time = env.state.time + 10
	RS:SummonCastStarted("UNIT_SPELLCAST_START", "player", "guid", 698)
	eq(#RS.list, 0, "list is empty")
end)

test("the removal is not lost when the chat announcement raises an error", function()
	local env = fresh({ roster = raid20(), target = "Zeus" })
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	env.G.C_ChatInfo.SendChatMessage = function() error("chat refused") end
	pcall(RS.SummonCastStarted, RS, "UNIT_SPELLCAST_START", "player", "guid", 698)
	eq(#RS.list, 0, "list is empty")
	eq(env.comm[#env.comm][1], "RSRM", "removal synced")
end)

test("a ritual on a raid member who is not listed announces nothing", function()
	local env = fresh({ roster = raid20(), target = "Hera" })
	env.RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	env.RS:SummonCastStarted("UNIT_SPELLCAST_START", "player", "guid", 698)
	eq(#env.sent, 0, "announced")
	eq(table.concat(env.RS.list, ","), "Zeus", "list")
end)

test("a target whose surname Forever splits off is still found by unit identity", function()
	local roster = raid20()
	roster[2].name = "Elroy Jenkins"
	local env = fresh({ roster = roster, target = "Elroy", targetSurname = "Jenkins" })
	env.RS:OnCommReceived("RSADD", "Elroy Jenkins", "RAID", "Nyx")
	env.RS:SummonCastStarted("UNIT_SPELLCAST_START", "player", "guid", 698)
	eq(#env.RS.list, 0, "list")
	eq(env.sent[1].target, "Elroy Jenkins", "whisper target")
end)

test("a ritual on a target outside the raid announces and removes nothing", function()
	local env = fresh({ roster = raid20(), target = "Stranger" })
	env.RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	env.RS:SummonCastStarted("UNIT_SPELLCAST_START", "player", "guid", 698)
	eq(#env.sent, 0, "announced")
	eq(#env.RS.list, 1, "list")
end)

test("legacy rows refuse a wrong target and ask for a removal once, not once per click phase", function()
	for _, keyDown in ipairs({ true, false }) do
		local env = fresh({ roster = raid20(), target = "Hera", keyDown = keyDown })
		env.RS.db.profile.skin = "legacy"
		waitFor(env.RS, { "Zeus" })
		local row = env.RS.legacy.rows[1]
		for _, down in ipairs({ true, false }) do env.click(row, "RightButton", down) end
		local mismatches = 0
		for _, p in ipairs(env.prints) do if p == env.L["TargetMissmatch"]("Hera", "Zeus") then mismatches = mismatches + 1 end end
		eq(mismatches, 1, "wrong-target message, keyDown " .. tostring(keyDown))
		env.state.ctrl = true
		for _, down in ipairs({ true, false }) do env.click(row, "LeftButton", down) end
		local removals = 0
		for _, m in ipairs(env.comm) do if m[1] == "RSRMM" then removals = removals + 1 end end
		eq(removals, 1, "removal requests, keyDown " .. tostring(keyDown))
	end
end)

-- Intent: the owner asked for the unit menu's Add/Remove Player only in a raid,
-- sending the full name; contextData is shaped as Blizzard's UnitPopupManager
-- builds it, the first name in name and the surname in surname.

local function openMenu(env, contextData)
	local entries = {}
	local desc = {
		CreateDivider = function() end, CreateTitle = function() end,
		CreateButton = function(_, label, fn) entries[label] = fn end,
	}
	env.events["menu:MENU_UNIT_RAID_PLAYER"](nil, desc, contextData)
	return entries
end

test("the unit menu has no entries outside a raid", function()
	local env = fresh({ roster = raid20() })
	env.state.inRaid = false
	local n = 0
	for _ in pairs(openMenu(env, { name = "Zeus", unit = "raid2" })) do n = n + 1 end
	eq(n, 0, "entries")
end)

test("the unit menu's Add and Remove send the roster's full name", function()
	local roster = raid20()
	roster[2].name = "Elroy Jenkins"
	local env = fresh({ roster = roster })
	local RS = env.RS
	local e = openMenu(env, { name = "Elroy", surname = "Jenkins", unit = "raid2" })
	e[env.L["OptionAddName"]]()
	eq(env.comm[#env.comm][1], "RSADDM", "add prefix")
	eq(env.comm[#env.comm][2], "Elroy Jenkins", "add payload")
	e[env.L["OptionRemoveName"]]()
	eq(env.comm[#env.comm][1], "RSRMM", "remove prefix")
	eq(env.comm[#env.comm][2], "Elroy Jenkins", "remove payload")
	-- without a unit the first name and surname are joined
	e = openMenu(env, { name = "Elroy", surname = "Jenkins" })
	e[env.L["OptionAddName"]]()
	eq(env.comm[#env.comm][2], "Elroy Jenkins", "joined name")
end)

test("the unit menu says so when it cannot match the player to the raid", function()
	local env = fresh({ roster = raid20() })
	local before = #env.comm
	openMenu(env, { name = "Stranger", surname = "Nobody" })[env.L["OptionAddName"]]()
	eq(#env.comm, before, "nothing sent")
	eq(env.prints[#env.prints], env.L["MenuNoMatch"], "message")
end)

-- Intent: the owner asked for a /raidsummon show command.

test("the show command shows and pins the window, and is refused in combat", function()
	local env = fresh({ roster = raid20() })
	local RS = env.RS
	eq(env.options.RaidSummonForever.args.commands.args.show.func, "ExecuteShow", "listed as a command")
	eq(RS:IsWindowShown(), false, "hidden")
	env.state.combat = true
	RS:ExecuteShow()
	eq(RS:IsWindowShown(), false, "refused in combat")
	eq(env.prints[#env.prints], env.L["Lockdown"], "message")
	env.state.combat = false
	RS:ExecuteShow()
	eq(RS:IsWindowShown(), true, "shown")
	eq(RS.pinned, true, "pinned")
end)

-- Window styles ------------------------------------------------------------------
-- Intent: the owner asked for a legacy style beside the raid board; new installs
-- keep opening the board.

test("new profiles open the raid board and both windows exist from load", function()
	local env = fresh()
	eq(env.RS.db.profile.skin, "board", "default style")
	eq(env.RS:GetWindowStyle(), "board", "active style")
	eq(env.RS.board ~= nil and env.RS.legacy ~= nil, true, "both built")
end)

test("a style switch shows one window and hides the other", function()
	local env = fresh()
	local RS = env.RS
	waitFor(RS, { "Zeus" })
	eq(RS.board:IsShown(), true, "board shown")
	eq(RS.legacy:IsShown(), false, "legacy hidden")
	RS:SetOptionSkin(nil, "legacy")
	eq(RS.db.profile.skin, "legacy", "saved")
	eq(RS.legacy:IsShown(), true, "legacy shown")
	eq(RS.board:IsShown(), false, "board hidden")
	RS:SetOptionSkin(nil, "board")
	eq(RS.board:IsShown(), true, "board back")
	eq(RS.legacy:IsShown(), false, "legacy hidden again")
end)

test("a window opened by hand stays open across a switch", function()
	local env = fresh()
	local RS = env.RS
	RS:ExecuteToggle()
	eq(RS.board:IsShown(), true, "board opened")
	RS:SetOptionSkin(nil, "legacy")
	eq(RS.legacy:IsShown(), true, "legacy opened in its place")
	eq(RS.board:IsShown(), false, "board hidden")
	RS:ExecuteToggle()
	eq(RS.legacy:IsShown(), false, "toggle closes the active window")
end)

test("a style switch is refused in combat and prints the lockdown line", function()
	local env = fresh()
	local RS = env.RS
	waitFor(RS, { "Zeus" })
	env.state.combat = true
	RS:SetOptionSkin(nil, "legacy")
	eq(RS.db.profile.skin, "board", "style kept")
	eq(RS.board:IsShown(), true, "board still shown")
	eq(RS.legacy:IsShown(), false, "legacy still hidden")
	eq(env.prints[#env.prints], env.L["Lockdown"], "message")
end)

test("the Window style select lists both styles and an unknown value is refused", function()
	local env = fresh()
	local RS = env.RS
	local opt = env.options["RaidSummonForever"].args.options.args.skin
	eq(opt.type, "select", "type")
	eq(opt.name, "Window style", "name")
	local values = RS:ValuesSkin()
	eq(values.legacy, "Legacy", "legacy label")
	eq(values.board, "Raid board", "board label")
	RS:SetOptionSkin(nil, "fancy")
	eq(RS.db.profile.skin, "board", "unchanged")
	eq(env.prints[#env.prints], env.L["SkinUnknown"], "message")
	RS.db.profile.skin = "fancy"
	eq(RS:GetWindowStyle(), "board", "unknown saved value acts as board")
end)

test("legacy rows carry the original click actions", function()
	local env = fresh()
	local RS = env.RS
	RS.db.profile.skin = "legacy"
	waitFor(RS, { "Zeus" })
	local row = RS.legacy.rows[1]
	eq(row.playerName, "Zeus", "name")
	eq(row.name:GetText(), "Zeus", "text")
	eq(row:GetAttribute("type1"), "target", "left click")
	eq(row:GetAttribute("unit"), "raid2", "unit")
	eq(row:GetAttribute("type2"), "spell", "right click")
	eq(row:GetAttribute("spell"), "698", "spell id")
	eq(RS.legacy.rows[2]:IsShown(), false, "unused row hidden")
end)

test("legacy right-click casts only on the target match, ctrl-click removes", function()
	local env = fresh({ roster = raid20(), target = "Hera" })
	local RS = env.RS
	RS.db.profile.skin = "legacy"
	waitFor(RS, { "Zeus" })
	local row = RS.legacy.rows[1]
	RS:RowPreClick(row, "RightButton", true)
	eq(row:GetAttribute("type2"), "", "cancelled on mismatch")
	env.state.target = "Zeus"
	RS:RowPreClick(row, "RightButton", true)
	eq(row:GetAttribute("type2"), "spell", "allowed")
	env.state.ctrl = true
	RS:RowPreClick(row, "LeftButton", true)
	eq(env.comm[#env.comm][1], "RSRMM", "removal prefix")
	eq(env.comm[#env.comm][2], "Zeus", "removal payload")
end)

test("legacy right-click casts on a target whose surname the game returns in the realm slot", function()
	-- WoW Forever: UnitName("target") is "Elroy", "Jenkins"; the roster name is "Elroy Jenkins".
	local roster = raid20()
	roster[2].name = "Elroy Jenkins"
	local env = fresh({ roster = roster, target = "Elroy", targetSurname = "Jenkins" })
	local RS = env.RS
	RS.db.profile.skin = "legacy"
	RS:OnCommReceived("RSADD", "Elroy Jenkins", "RAID", "Nyx")
	local row = RS.legacy.rows[1]
	RS:RowPreClick(row, "RightButton", true)
	eq(row:GetAttribute("type2"), "spell", "allowed")
	env.state.target, env.state.targetSurname = "Hera", nil
	RS:RowPreClick(row, "RightButton", true)
	eq(row:GetAttribute("type2"), "", "other target still cancelled")
end)

test("legacy lists waiting warlocks first and shows at most ten names", function()
	local roster = {}
	for i = 1, 12 do roster[i] = { name = "P" .. i, class = "MAGE", zone = "Wyrmbog" } end
	roster[12].class = "WARLOCK"
	local env = fresh({ roster = roster })
	local RS = env.RS
	RS.db.profile.skin = "legacy"
	for i = 1, 12 do RS:OnCommReceived("RSADD", "P" .. i, "RAID", "P1") end
	eq(RS.legacy.rows[1].playerName, "P12", "warlock first")
	eq(RS.legacy.rows[2].playerName, "P1", "then request order")
	eq(RS.legacy.rows[10].playerName, "P9", "tenth row")
	eq(#RS.legacy.rows, 10, "row pool")
	eq(RS.legacy.rows[10]:IsShown(), true, "last row shown")
end)

test("legacy window moves on shift-drag only, out of combat, and saves its own position", function()
	local env = fresh()
	local RS = env.RS
	local moved, stopped = 0, 0
	RS.legacy.StartMoving = function() moved = moved + 1 end
	RS.legacy.StopMovingOrSizing = function() stopped = stopped + 1 end
	RS.legacy._scripts.OnDragStart()
	eq(moved, 0, "no shift")
	env.state.shift = true
	env.state.combat = true
	RS.legacy.rows[1]._scripts.OnDragStart()
	eq(moved, 0, "combat")
	env.state.combat = false
	RS.legacy.rows[1]._scripts.OnDragStart()
	eq(moved, 1, "shift-drag on a row moves the window")
	RS.legacy._scripts.OnDragStop()
	eq(stopped, 1, "stopped")
	eq(RS.db.profile.legacyPos.x, 5, "legacy position saved")
	eq(RS.db.profile.pos, nil, "board position untouched")
end)

test("a profile change redraws with the new profile's window style", function()
	local env = fresh()
	local RS = env.RS
	RS:ExecuteToggle()
	eq(RS.board:IsShown(), true, "board open")
	RS.db.profile.skin = "legacy"
	RS:RefreshConfig()
	eq(RS.legacy:IsShown(), true, "legacy open")
	eq(RS.board:IsShown(), false, "board hidden")
end)

test("legacy hover highlight adds to the background and names keep the template font", function()
	local env = fresh()
	local row = env.RS.legacy.rows[1]
	eq(row.hl._blend, "ADD", "blend mode")
	eq(row.name._font, nil, "font not replaced")
end)

test("DummyFill fills the active window only", function()
	local env = fresh()
	local RS = env.RS
	RS:SetOptionSkin(nil, "legacy")
	RS:DummyFill()
	eq(RS.legacy:IsShown(), true, "legacy shown")
	eq(RS.legacy.rows[10].playerName, "Kronos", "ten names")
	eq(RS.board:IsShown(), false, "board hidden")
	RS:SetOptionSkin(nil, "board")
	RS:DummyFill()
	eq(RS.board:IsShown(), true, "board shown")
	eq(RS.legacy:IsShown(), false, "legacy hidden")
end)

test("closing and dragging the board are refused in combat", function()
	local env = fresh()
	local RS = env.RS
	local moved = 0
	RS.board.StartMoving = function() moved = moved + 1 end
	RS:ExecuteToggle()
	env.state.combat = true
	RS.board.close._scripts.OnClick()
	eq(RS.board:IsShown(), true, "still shown")
	RS.board.titleBar._scripts.OnDragStart()
	eq(moved, 0, "moved in combat")
	local stopped = 0
	RS.board.StopMovingOrSizing = function() stopped = stopped + 1 end
	RS.board.titleBar._scripts.OnDragStop()
	eq(stopped, 0, "stopped in combat")
	env.state.combat = false
	RS.board.titleBar._scripts.OnDragStart()
	eq(moved, 1, "moved out of combat")
	RS.board.titleBar._scripts.OnDragStop()
	eq(stopped, 1, "stopped out of combat")
	RS.board.close._scripts.OnClick()
	eq(RS.board:IsShown(), false, "closed out of combat")
end)

test("EllesmereUI skins the window, buttons and fonts when it is installed", function()
	local env = stub.new({ roster = raid20(), ellesmere = true })
	eq(env.skinName, "RaidSummonForever", "registered name")
	local calls = {}
	local S = setmetatable({}, { __index = function(_, k) return function(obj) table.insert(calls, { k, obj }) end end })
	-- the callback can run before the board exists ...
	env.skinFn(S)
	eq(#calls, 0, "nothing to skin yet")
	stub.enable(env)
	local board = env.RS.board
	local function skinned(kind, obj)
		for _, c in ipairs(calls) do if c[1] == kind and c[2] == obj then return true end end
		return false
	end
	eq(skinned("Shell", board), true, "shell")
	eq(skinned("CloseButton", board.close), true, "close")
	eq(skinned("Font", board.clickTip), true, "click tip font")
	eq(skinned("Font", board.title), true, "font")
end)

test("the skin hides our close glyph and paints accents in the user's colour", function()
	local env = stub.new({ roster = raid20(), ellesmere = true })
	stub.enable(env)
	local watchers = {}
	local color = { 0.1, 0.2, 0.3 }
	local S = setmetatable({
		GetAccentColor = function() return unpack(color) end,
		OnLooksChanged = function(fn) table.insert(watchers, fn) end,
	}, { __index = function() return function() end end })
	local board = env.RS.board
	eq(board.close.label:IsShown(), true, "own X shown without the skin")
	env.skinFn(S)
	eq(board.close.label:IsShown(), false, "own X hidden")
	eq(board.accent._color[1], 0.1, "underline red")
	eq(board.waitingHead._color[3], 0.3, "heading blue")
	color = { 0.9, 0.8, 0.7 }
	watchers[1]()
	eq(board.accent._color[1], 0.9, "underline after live change")
	eq(#watchers, 1, "one watcher")
end)

test("a board built after the skin callback is skinned too", function()
	local env = stub.new({ roster = raid20(), ellesmere = true })
	stub.enable(env)
	local shells = 0
	local S = setmetatable({}, { __index = function(_, k) return function() if k == "Shell" then shells = shells + 1 end end end })
	env.skinFn(S)
	eq(shells, 1, "shell after callback")
end)

test("wait times read as minutes and seconds", function()
	local env = fresh()
	eq(env.RS.FormatWait(0), "0:00", "0")
	eq(env.RS.FormatWait(12.9), "0:12", "12.9")
	eq(env.RS.FormatWait(168), "2:48", "168")
end)

-- Package ---------------------------------------------------------------------------

local function readAll(path)
	local f = assert(io.open(path, "rb")); local s = f:read("*a"); f:close(); return s
end

test("the TOC targets Forever, names its saved variables and lists existing files", function()
	local toc = readAll("RaidSummonForever/RaidSummonForever.toc")
	eq(toc:match("## Interface: (%d+)"), "16001", "interface")
	eq(toc:match("## SavedVariables: (%S+)"), "RaidSummonForeverDB", "saved variables")
	eq(toc:match("## Version: (%S+)"), "1.4.1", "version")
	local count = 0
	for line in toc:gmatch("[^\r\n]+") do
		if not line:match("^#") and line:match("%S") then
			local path = "RaidSummonForever/" .. line:gsub("\\", "/")
			local f = io.open(path, "rb")
			if not f then error("missing file listed in TOC: " .. line) end
			f:close()
			count = count + 1
		end
	end
	eq(count > 8, true, "files listed")
end)

test("no source calls APIs that Forever removed", function()
	for _, file in ipairs({ "RaidSummonForever.lua", "Board.lua", "Legacy.lua" }) do
		local src = readAll("RaidSummonForever/" .. file)
		for _, banned in ipairs({ "[^_.%w]GetAddOnMetadata", "[^%.%w_]SendChatMessage%(", "23598" }) do
			if src:find(banned) then error(file .. " uses " .. banned) end
		end
	end
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
