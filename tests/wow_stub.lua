-- Minimal stand-in for the parts of the WoW client and Ace3 that RaidSummon
-- Forever touches. Loads the real locale and addon files from the repository.
local M = {}

local ROOT = "RaidSummonForever/"

local function newFrame(name)
	local f = { _name = name, _attrs = {}, _shown = false, _scripts = {}, _text = "" }
	return setmetatable(f, { __index = function(t, k)
		if k == "SetAttribute" then return function(self, a, v) self._attrs[a] = v end end
		if k == "GetAttribute" then return function(self, a) return self._attrs[a] end end
		if k == "Show" then return function(self) self._shown = true end end
		if k == "Hide" then return function(self) self._shown = false end end
		if k == "IsShown" or k == "IsVisible" then return function(self) return self._shown end end
		if k == "SetShown" then return function(self, v) self._shown = v and true or false end end
		if k == "RegisterForClicks" then return function(self, ...) self._clicks = { ... } end end
		if k == "SetScript" then return function(self, s, fn) self._scripts[s] = fn end end
		if k == "SetTextColor" or k == "SetColorTexture" then return function(self, ...) self._color = { ... } end end
		if k == "SetBlendMode" then return function(self, m) self._blend = m end end
		if k == "SetFont" then return function(self, f) self._font = f end end
		if k == "SetText" then return function(self, v) self._text = v end end
		if k == "GetText" then return function(self) return self._text end end
		if k == "GetStringWidth" then return function() return 40 end end
		if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 5, -7 end end
		if k == "CreateTexture" or k == "CreateFontString" then return function() local r = newFrame(); r._shown = true; return r end end
		if type(k) == "string" and k:match("^%u") then return function() end end
		return nil
	end })
end

local function tocField(field)
	local f = assert(io.open(ROOT .. "RaidSummonForever.toc", "rb"))
	local toc = f:read("*a")
	f:close()
	return toc:match("## " .. field .. ": ([^\r\n]+)")
end

-- Builds a fresh environment. opts: roster (list of {name, class, zone, role}), zone, subzone,
-- player class, mana, target, combat, secret (set of secret strings)
function M.new(opts)
	opts = opts or {}
	local env = {
		sent = {}, comm = {}, prints = {}, events = {}, timers = {}, flashed = 0,
		state = {
			roster = opts.roster or {}, zone = opts.zone or "Wyrmbog", subzone = opts.subzone or "",
			class = opts.class or "WARLOCK", mana = opts.mana or 2450, target = opts.target, targetSurname = opts.targetSurname,
			keyDown = opts.keyDown ~= false, combat = false, lockdown = false, time = 100, inRaid = true, ctrl = false, alt = false, shift = false,
		},
		secret = {},
	}
	local S = env.state
	local G = setmetatable({}, { __index = _G })
	env.G = G
	G._G = G

	G.print = function(...) table.insert(env.prints, table.concat({ ... }, " ")) end
	G.GetTime = function() return S.time end
	G.IsInRaid = function() return S.inRaid end
	G.IsInGroup = function() return S.inRaid end
	G.GetNumGroupMembers = function() return #S.roster end
	G.GetRaidRosterInfo = function(i)
		local m = S.roster[i]
		if not m then return nil end
		return m.name, 0, 1, 60, m.class:sub(1, 1) .. m.class:sub(2):lower(), m.class, m.zone
	end
	-- Forever answers "NONE" for a member without a role, never nil
	G.UnitGroupRolesAssigned = function(unit)
		local m = S.roster[tonumber(unit:match("^raid(%d+)$"))]
		return m and m.role or "NONE"
	end
	G.GetZoneText = function() return S.zone end
	G.GetSubZoneText = function() return S.subzone end
	G.UnitClass = function() return S.class:sub(1, 1) .. S.class:sub(2):lower(), S.class, 9 end
	G.UnitPower = function() return S.mana end
	G.UnitName = function(unit)
		if unit == "player" then return "Nyx", nil end
		return S.target, S.targetSurname
	end
	-- Identity by roster slot, the way the game answers: a target "Elroy" with
	-- surname "Jenkins" is the raid unit whose roster name is "Elroy Jenkins".
	G.UnitIsUnit = function(a, b)
		if a ~= "target" or S.target == nil then return false end
		local m = S.roster[tonumber(b:match("^raid(%d+)$"))]
		if not m then return false end
		local full = S.target .. (S.targetSurname and (" " .. S.targetSurname) or "")
		return m.name == full or m.name == S.target
	end
	-- Blizzard's secure click handler acts on the key-down or the key-up phase
	-- of a click depending on the ActionButtonUseKeyDown CVar.
	G.SecureActionButton_ShouldUseOnKeyDown = function() return S.keyDown end
	G.C_Spell = { GetSpellName = function(id) return id == 698 and "Ritual of Summoning" or nil end }
	G.InCombatLockdown = function() return S.combat end
	G.IsControlKeyDown = function() return S.ctrl end
	G.IsAltKeyDown = function() return S.alt end
	G.IsShiftKeyDown = function() return S.shift end
	G.FlashClientIcon = function() env.flashed = env.flashed + 1 end
	G.GetClassColor = function(c) return 0.5, 0.5, 0.5, "ff808080" end
	G.GetItemCount = function() return 6 end
	G.BreakUpLargeNumbers = function(n) return tostring(n) end
	G.STANDARD_TEXT_FONT = "Fonts\\ARIALN.TTF"
	G.OPTIONS = "Options"
	if opts.ellesmere then
		G.EllesmereUI = { RegisterSkin = function(name, fn) env.skinName, env.skinFn = name, fn end }
	end
	G.UIParent = newFrame("UIParent")
	G.GameTooltip = newFrame("GameTooltip")
	G.CreateFrame = function(_, name) local f = newFrame(name); if name then G[name] = f end; return f end
	G.issecretvalue = function(v) return env.secret[v] == true end
	G.Menu = { ModifyMenu = function(name, fn) env.events["menu:" .. name] = fn end }
	G.Settings = { OpenToCategory = function(id) env.openedCategory = id end }
	G.C_AddOns = { GetAddOnMetadata = function(_, f) return tocField(f) end }
	G.C_ChatInfo = {
		SendChatMessage = function(msg, chatType, lang, target)
			table.insert(env.sent, { msg = msg, chatType = chatType, target = target })
		end,
		InChatMessagingLockdown = function() return S.lockdown end,
	}
	-- the retail global is absent on Forever unless a CVar re-enables it
	G.SendChatMessage = nil
	string.trim = string.trim or function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

	local locales = {}
	local libs = {}
	libs["AceLocale-3.0"] = {
		NewLocale = function(_, app)
			locales[app] = locales[app] or {}
			return locales[app]
		end,
		GetLocale = function(_, app) return locales[app] end,
	}
	libs["AceAddon-3.0"] = {
		NewAddon = function(_, name)
			local a = { name = name }
			function a:Print(...) table.insert(env.prints, table.concat({ ... }, " ")) end
			function a:RegisterEvent(e, h) env.events[e] = h or e end
			function a:RegisterComm(p) env.comm[p] = true end
			function a:RegisterChatCommand() end
			function a:SendCommMessage(prefix, msg, dist) table.insert(env.comm, { prefix, msg, dist }) end
			function a:ScheduleTimer(m, secs, arg) table.insert(env.timers, { m, secs, arg }) end
			env.addon = a
			return a
		end,
	}
	local noopDb = { RegisterCallback = function() end }
	libs["AceDB-3.0"] = { New = function(_, _, defaults)
		local p = {}
		for k, v in pairs(defaults.profile) do p[k] = v end
		return setmetatable({ profile = p }, { __index = noopDb })
	end }
	libs["AceConfigRegistry-3.0"] = { RegisterOptionsTable = function(_, name, t) env.options = env.options or {}; env.options[name] = t end }
	libs["AceConfigDialog-3.0"] = { AddToBlizOptions = function(_, key) return {}, 42 end }
	libs["AceDBOptions-3.0"] = { GetOptionsTable = function() return {} end }
	libs["AceConfigCmd-3.0"] = { HandleCommand = function() end }
	G.LibStub = setmetatable({}, { __call = function(_, name) return libs[name] end, __index = { GetLibrary = function(_, n) return libs[n] end } })

	local function load(path)
		local chunk = assert(loadfile(path))
		setfenv(chunk, G)
		chunk("RaidSummonForever")
	end
	load(ROOT .. "Locales/RaidSummonForever-enUS.lua")
	load(ROOT .. "RaidSummonForever.lua")
	load(ROOT .. "Board.lua")
	load(ROOT .. "Legacy.lua")
	env.RS = G.RaidSummonForever
	env.load = load
	-- Runs the timers scheduled so far, as the client would once their delay passed.
	env.runTimers = function()
		local due = env.timers
		env.timers = {}
		for _, t in ipairs(due) do env.RS[t[1]](env.RS, t[3]) end
	end
	-- Dispatches one phase of a click the way Blizzard's secure handler does: the
	-- row is only clicked when registered for that phase, PreClick runs, then the
	-- action fires only on the phase the key-down setting picks. Returns the
	-- action taken, as {type=, unit=, macrotext=} or nil.
	env.click = function(row, button, down)
		local wanted = down and "AnyDown" or "AnyUp"
		local registered = false
		for _, c in ipairs(row._clicks or {}) do if c == wanted then registered = true end end
		if not registered then return nil end
		if row._scripts.PreClick then row._scripts.PreClick(row, button, down) end
		if (down and true or false) ~= (S.keyDown and true or false) then return nil end
		local n = button == "LeftButton" and "1" or "2"
		local t = row:GetAttribute("type" .. n)
		if t == nil or t == "" then return nil end
		return { type = t, unit = row:GetAttribute("unit"), macrotext = row:GetAttribute("macrotext" .. n), spell = row:GetAttribute("spell") }
	end
	env.L = locales["RaidSummonForever"]
	return env
end

-- Runs OnInitialize and OnEnable the way Ace3 would.
function M.enable(env)
	env.RS:OnInitialize()
	env.RS:OnEnable()
end

return M
