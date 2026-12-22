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

test("a secret playerName2 falls back to playerName", function()
	local env = fresh()
	env.secret["opaque"] = true
	env.RS:msgParser("CHAT_MSG_SAY", "123", "Hera", "", "", "opaque")
	eq(env.comm[1][2], "Hera", "payload")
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
	eq(env.RS:PrepareSummon("Zeus"), true, "allowed")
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
	env.RS:PrepareSummon("Zeus")
	eq(env.sent[1].msg, "RaidSummon: Summoning you to Orgrimmar", "whisper")
	eq(env.sent[2].msg, "RaidSummon: Summoning Zeus to Orgrimmar", "raid")
	env.sent = {}
	env.RS.db.profile.zone = false
	env.RS:PrepareSummon("Zeus")
	eq(env.sent[1].msg, "RaidSummon: Summoning you", "whisper without zone")
	eq(env.sent[2].msg, "RaidSummon: Summoning Zeus", "raid without zone")
	env.sent = {}
	env.RS.db.profile.whisper = false
	env.RS.db.profile.raidmsg = false
	env.RS:PrepareSummon("Zeus")
	eq(#env.sent, 0, "everything off")
end)

test("a target that is not the clicked name aborts the summon", function()
	local env = fresh({ roster = raid20(), target = "Hera" })
	eq(env.RS:PrepareSummon("Zeus"), false, "allowed")
	eq(#env.sent, 0, "messages")
	eq(env.prints[#env.prints], env.L["TargetMissmatch"]("Hera", "Zeus"), "message")
end)

test("under 300 mana aborts, 300 casts", function()
	local env = fresh({ roster = raid20(), target = "Zeus", mana = 299 })
	eq(env.RS:PrepareSummon("Zeus"), false, "299 mana")
	eq(env.prints[#env.prints], env.L["NotEnoughMana"], "message")
	env.state.mana = 300
	eq(env.RS:PrepareSummon("Zeus"), true, "300 mana")
end)

test("the Summon button needs no target but still checks mana and class", function()
	local env = fresh({ roster = raid20(), target = nil, mana = 2450 })
	eq(env.RS:PrepareSummon("Zeus", true), true, "no target")
	env.state.class = "MAGE"
	eq(env.RS:PrepareSummon("Zeus", true), false, "mage")
end)

test("summoning in combat is refused", function()
	local env = fresh({ roster = raid20(), target = "Zeus" })
	env.state.combat = true
	eq(env.RS:PrepareSummon("Zeus"), false, "allowed")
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

test("rows are drawn with secure target and cast attributes", function()
	local env = fresh()
	local RS = env.RS
	env.state.time = 100
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	env.state.time = 165
	RS:UpdateList()
	local row = env.G.RaidSummonForeverBoard and RS.board.waitingRows[1]
	eq(row.playerName, "Zeus", "row name")
	eq(row:GetAttribute("type1"), "target", "left click")
	eq(row:GetAttribute("unit"), "raid2", "unit")
	eq(row:GetAttribute("type2"), "spell", "right click")
	eq(row:GetAttribute("spell"), "698", "spell id")
	eq(row.chip:GetAttribute("unit"), "raid2", "chip unit")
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
	eq(RS.board.waitingRows[2].playerName, nil, "second row in combat")
	env.state.combat = false
	RS:PLAYER_REGEN_ENABLED()
	eq(RS.board.waitingRows[2].playerName, "Hera", "second row after combat")
end)

test("a failed check cancels the right-click cast, a good one allows it", function()
	local env = fresh({ roster = raid20(), target = "Hera" })
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	local row = RS.board.waitingRows[1]
	RS:RowPreClick(row, "RightButton")
	eq(row:GetAttribute("type2"), "", "cancelled on target mismatch")
	env.state.target = "Zeus"
	RS:RowPreClick(row, "RightButton")
	eq(row:GetAttribute("type2"), "spell", "allowed")
end)

test("ctrl-left-click on a row asks everyone to remove the player", function()
	local env = fresh()
	local RS = env.RS
	RS:OnCommReceived("RSADD", "Zeus", "RAID", "Nyx")
	env.state.ctrl = true
	RS:RowPreClick(RS.board.waitingRows[1], "LeftButton")
	eq(env.comm[#env.comm][1], "RSRMM", "prefix")
	eq(env.comm[#env.comm][2], "Zeus", "payload")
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
	eq(toc:match("## Version: (%S+)"), "1.0.0", "version")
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
	for _, file in ipairs({ "RaidSummonForever.lua", "Board.lua" }) do
		local src = readAll("RaidSummonForever/" .. file)
		for _, banned in ipairs({ "[^_.%w]GetAddOnMetadata", "[^%.%w_]SendChatMessage%(", "23598" }) do
			if src:find(banned) then error(file .. " uses " .. banned) end
		end
	end
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
