local env = typeof(getfenv) == "function" and getfenv() or nil

local Rayfield
do
	local urls = {
		"https://sirius.menu/rayfield",
		"https://raw.githubusercontent.com/SiriusSoftwareLtd/Rayfield/main/source.lua",
	}
	for _, url in ipairs(urls) do
		local ok, lib = pcall(function()
			return loadstring(game:HttpGet(url))()
		end)
		if ok and typeof(lib) == "table" then
			Rayfield = lib
			break
		end
	end
end

if not Rayfield then
	return { loaded = false }
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")
local VirtualUser = game:GetService("VirtualUser")
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
	task.wait()
	LocalPlayer = Players.LocalPlayer
end

local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local NetFolder = SharedFolder:WaitForChild("Packages"):WaitForChild("Net")
local PlayerData = LocalPlayer:WaitForChild("PlayerData")
local OnPullUpBar = PlayerData:WaitForChild("OnPullUpBar")
local PullUpBarX2Active = PlayerData:WaitForChild("PullUpBarX2Active")

local CONFIG_FOLDER = "BalutHub"
local CONFIG_FILE = "BalutHub_Config"

local Window = Rayfield:CreateWindow({
	Name = "Balut Hub",
	LoadingTitle = "Balut Hub",
	LoadingSubtitle = "Lightweight Automation",
	Theme = "Ocean",
	ToggleUIKeybind = "K",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = CONFIG_FOLDER,
		FileName = CONFIG_FILE,
	},
})

local Tabs = {
	main = Window:CreateTab("Main"),
	farm = Window:CreateTab("Farm"),
	shop = Window:CreateTab("Shop & Vendors"),
	events = Window:CreateTab("Events"),
	settings = Window:CreateTab("Settings"),
}

local State = {
	running = true,
	configLoaded = false,
	fullAfkEnabled = false,
	afkPhase = "Idle",
	afkPhaseEnd = 0,
	afkBenchSeconds = 45,
	afkBuySeconds = 20,
	afkThrowSeconds = 30,
	antiAfkEnabled = true,
	autoEquipPetsEnabled = false,
	autoThrowEnabled = false,
	dayMaxRarity = "Common",
	nightUseBestBalut = true,
	autoGoBackEnabled = true,
	skipThrowEnabled = false,
	appliedSkipActive = false,
	savedSkipSetting = nil,
	rearmingThrowPad = false,
	autoBenchEnabled = false,
	autoBuyBalutsEnabled = false,
	buyMinRarity = "Rare",
	autoNightVendorEnabled = false,
	vendorMinRarity = "Rare",
	vendorBusy = false,
	vendorNightDone = false,
	vendorSessionKey = "",
	vendorPurchasedCounts = {},
	vendorInitialStock = {},
	vendorSoldOutItems = {},
	autoPresentEnabled = false,
	christmasBusy = false,
	autoBalutRainEnabled = false,
	currentAction = "Idle",
	hookedButton = nil,
	resetConfigConfirming = false,
	resetConfigToken = 0,
}

local Timers = {
	x2Trigger = 0,
	equipBest = 0,
	afkPing = 0,
	afkClaim = 0,
	onPadIdleSince = 0,
	lastAgainAt = 0,
	lastThrowActiveAt = 0,
	revealChoice = 0,
	nightVendorCheck = 0,
	santaWorld = 0,
	ulanPoll = 0,
}

local UI = {
	controls = {},
	dropdowns = {},
}

local connections = {}
local liveState = env and env.STATE
local Cache = {}

local function cacheGet(key, ttl, build)
	local hit = Cache[key]
	local now = os.clock()
	if hit and (now - hit.at) < ttl then
		return hit.val
	end
	local val = build()
	Cache[key] = { val = val, at = now }
	return val
end

local function trackConnection(signal, fn)
	if liveState and liveState.connect then
		return liveState.connect(signal, fn)
	end
	local conn = signal:Connect(fn)
	table.insert(connections, conn)
	return conn
end

local function isAlive()
	if liveState and liveState.alive then
		return liveState.alive()
	end
	return State.running
end

local function notify(title, content, duration)
	pcall(function()
		Rayfield:Notify({
			Title = title,
			Content = content,
			Duration = duration or 2.5,
		})
	end)
end

local function isSignalLike(val)
	local t = typeof(val)
	if t == "RBXScriptSignal" or t == "Instance" or t == "function" then
		return true
	end
	if t == "table" then
		if rawget(val, "Connect") ~= nil or rawget(val, "connect") ~= nil or rawget(val, "_handlerListHead") ~= nil then
			return true
		end
	end
	return false
end

local function safeGet(tbl, key)
	if typeof(tbl) ~= "table" or isSignalLike(tbl) then
		return nil
	end
	local direct = rawget(tbl, key)
	if direct ~= nil then
		if isSignalLike(direct) then
			return nil
		end
		return direct
	end
	if getmetatable(tbl) == nil then
		return nil
	end
	local ok, val = pcall(function()
		return tbl[key]
	end)
	if not ok or isSignalLike(val) then
		return nil
	end
	return val
end

local function normalizeFoodKey(name)
	if typeof(name) ~= "string" then
		return ""
	end
	local cleaned = name:gsub("<[^>]+>", "")
	cleaned = cleaned:gsub("%s*%[x?%d+x?%]", "")
	cleaned = cleaned:gsub("%s*%(x?%d+x?%)", "")
	cleaned = cleaned:gsub("^x?%d+x?%s+", "")
	cleaned = cleaned:gsub("%s+x?%d+x?$", "")
	cleaned = cleaned:match("^%s*(.-)%s*$") or ""
	return cleaned
end

local Mod = {
	RequestX2 = NetFolder:FindFirstChild("RE/RequestPullUpBarX2Boost"),
	StopTraining = NetFolder:FindFirstChild("RE/RequestPullUpBarStopTraining"),
	RollFood = NetFolder:FindFirstChild("RF/RollFood"),
	BuyRolledFood = NetFolder:FindFirstChild("RF/BuyRolledFood"),
	throwTimerSnapshots = {},
}

local BALUT_CANONICAL_RARITIES = {
	"Common",
	"UnCommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
	"Divine",
	"Cosmic",
	"Secret",
	"Eternal",
	"Admin",
	"Event",
	"Limited",
}

local Data = {
	PERFECT_SECTION = 7,
	BENCH_RING_Y_OFFSET = -5.17,
	X2_RETRY_DELAY = 1,
	X2_COOLDOWN_TOLERANCE = 0.25,
	ROLL_STATION_RANGE = 10,
	BALUT_RARITY_ORDER = table.clone(BALUT_CANONICAL_RARITIES),
	BALUT_RARITY_RANK = {},
	BALUT_RARITY_RANK_LOWER = {},
	BALUT_RARITY_BY_LOWER = {},
	rarityKeywordsDesc = {},
	knownFoodKeysDesc = {},
	foodScoreMap = {},
	foodScoreMapLower = {},
	foodRarityMap = {},
	foodRarityMapLower = {},
	foodPriceMap = {},
	foodPriceMapLower = {},
}

local function rebuildBalutRarityTables()
	local canonicalIdx = {}
	for i, r in ipairs(BALUT_CANONICAL_RARITIES) do
		canonicalIdx[string.lower(r)] = i
	end

	table.sort(Data.BALUT_RARITY_ORDER, function(a, b)
		local ia = canonicalIdx[string.lower(a)]
		local ib = canonicalIdx[string.lower(b)]
		if ia and ib then
			return ia < ib
		end
		if ia then
			return true
		end
		if ib then
			return false
		end
		return a < b
	end)

	table.clear(Data.BALUT_RARITY_RANK)
	table.clear(Data.BALUT_RARITY_RANK_LOWER)
	table.clear(Data.BALUT_RARITY_BY_LOWER)
	table.clear(Data.rarityKeywordsDesc)

	for idx, rarityName in ipairs(Data.BALUT_RARITY_ORDER) do
		local low = string.lower(rarityName)
		Data.BALUT_RARITY_RANK[rarityName] = idx
		Data.BALUT_RARITY_RANK_LOWER[low] = idx
		Data.BALUT_RARITY_BY_LOWER[low] = rarityName
		table.insert(Data.rarityKeywordsDesc, {
			name = rarityName,
			lower = low,
			rank = idx,
		})
	end

	table.sort(Data.rarityKeywordsDesc, function(a, b)
		if #a.lower ~= #b.lower then
			return #a.lower > #b.lower
		end
		return a.rank > b.rank
	end)
end

rebuildBalutRarityTables()

local function registerBalutRarity(name)
	if typeof(name) ~= "string" or name == "" then
		return false
	end
	local key = string.lower(name)
	if Data.BALUT_RARITY_RANK_LOWER[key] == nil then
		table.insert(Data.BALUT_RARITY_ORDER, name)
		rebuildBalutRarityTables()
		return true
	end
	return false
end

local function resolveRarityLabel(raw)
	if typeof(raw) == "number" then
		local idx = math.floor(raw)
		return Data.BALUT_RARITY_ORDER[idx]
	end
	if typeof(raw) ~= "string" or raw == "" then
		return nil
	end
	local trimmed = raw:match("^%s*(.-)%s*$") or ""
	if trimmed == "" then
		return nil
	end
	local low = string.lower(trimmed)
	if Data.BALUT_RARITY_BY_LOWER[low] then
		return Data.BALUT_RARITY_BY_LOWER[low]
	end
	registerBalutRarity(trimmed)
	return Data.BALUT_RARITY_BY_LOWER[low] or trimmed
end

local function rebuildKnownFoodKeys()
	table.clear(Data.knownFoodKeysDesc)
	for lowKey, rarityName in pairs(Data.foodRarityMapLower) do
		if #lowKey >= 3 then
			table.insert(Data.knownFoodKeysDesc, {
				lower = lowKey,
				rarity = rarityName,
				score = Data.foodScoreMapLower[lowKey] or 0,
			})
		end
	end
	table.sort(Data.knownFoodKeysDesc, function(a, b)
		return #a.lower > #b.lower
	end)
end

local function recordFoodMetadata(keyName, rStr, score, price)
	if typeof(keyName) ~= "string" or keyName == "" then
		return
	end
	local norm = normalizeFoodKey(keyName)
	local lowKey = string.lower(keyName)
	local lowNorm = string.lower(norm)
	local addedNew = Data.foodRarityMapLower[lowKey] == nil
	Data.foodRarityMap[keyName] = rStr
	Data.foodRarityMapLower[lowKey] = rStr
	Data.foodScoreMap[keyName] = score
	Data.foodScoreMapLower[lowKey] = score
	if norm ~= "" then
		if Data.foodRarityMapLower[lowNorm] == nil then
			addedNew = true
		end
		Data.foodRarityMap[norm] = rStr
		Data.foodRarityMapLower[lowNorm] = rStr
		Data.foodScoreMap[norm] = score
		Data.foodScoreMapLower[lowNorm] = score
	end
	if typeof(price) == "number" then
		Data.foodPriceMap[keyName] = price
		Data.foodPriceMapLower[lowKey] = price
		if norm ~= "" then
			Data.foodPriceMap[norm] = price
			Data.foodPriceMapLower[lowNorm] = price
		end
	end
	if addedNew then
		rebuildKnownFoodKeys()
	end
end

local SKIP_SAFE_DURATION_KEYS = {
	STANCE_CAMERA_TWEEN_TIME = true,
	BAR_SHOW_TIME = true,
	BAR_HIDE_TIME = true,
	RESULT_POP_TIME = true,
	RESULT_HOLD_TIME = true,
	PLUS_POP_TIME = true,
	PLUS_FLOAT_TIME = true,
	FLIGHT_TIME_BASE = true,
	FLIGHT_TIME_MAX = true,
	BOUNCE_TIME = true,
	SETTLE_SQUASH_TIME = true,
	ROLLOUT_TIME_MAX = true,
	NEST_POP_TIME = true,
	LANDED_PAUSE = true,
	APPROACH_TIME = true,
	REVEAL_ZOOM_TIME = true,
	REVEAL_FLASH_TIME = true,
	REVEAL_EAT_TIME = true,
	REVEAL_HOP_CROUCH_TIME = true,
	REVEAL_HOP_TIME = true,
	REVEAL_HOP_SETTLE_TIME = true,
	REVEAL_DETAIL_STAGGER = true,
	REVEAL_INCOME_POP_TIME = true,
	REVEAL_INCOME_COUNT_TIME = true,
	REVEAL_BADGE_TIME = true,
	REVEAL_CONTINUE_FADE_TIME = true,
	BANNER_IN_TIME = true,
	BANNER_HOLD_TIME = true,
	BANNER_OUT_TIME = true,
	LUCK_POP_TIME = true,
	LUCK_SHOW_TIME = true,
}

local function captureThrowTimerSnapshots(cfg)
	if typeof(cfg) ~= "table" or isSignalLike(cfg) then
		return
	end
	for k, v in pairs(cfg) do
		if typeof(k) == "string" and typeof(v) == "number" and SKIP_SAFE_DURATION_KEYS[k] and v > 0 then
			table.insert(Mod.throwTimerSnapshots, { tbl = cfg, key = k, val = v })
		end
	end
	for _, subKey in ipairs({ "STANCE_TRANSITION", "ATTRACT_TRANSITION", "REVEAL_TRANSITION" }) do
		local sub = safeGet(cfg, subKey)
		if typeof(sub) == "table" and not isSignalLike(sub) then
			for _, field in ipairs({ "Time", "Hold" }) do
				local val = safeGet(sub, field)
				if typeof(val) == "number" and val > 0 then
					table.insert(Mod.throwTimerSnapshots, { tbl = sub, key = field, val = val })
				end
			end
		end
	end
	local hype = safeGet(cfg, "REVEAL_HYPE")
	if typeof(hype) == "table" and not isSignalLike(hype) then
		for _, entry in pairs(hype) do
			if typeof(entry) == "table" and not isSignalLike(entry) then
				local zt = safeGet(entry, "ZoomTime")
				if typeof(zt) == "number" and zt > 0 then
					table.insert(Mod.throwTimerSnapshots, { tbl = entry, key = "ZoomTime", val = zt })
				end
			end
		end
	end
end

local function extractFoodEntriesFromTable(tbl, depth, seen)
	if typeof(tbl) ~= "table" or isSignalLike(tbl) or depth > 4 or seen[tbl] then
		return
	end
	seen[tbl] = true

	for key, entry in pairs(tbl) do
		if typeof(entry) == "table" and not isSignalLike(entry) then
			local rawRarity = safeGet(entry, "Rarity")
				or safeGet(entry, "Tier")
				or safeGet(entry, "FoodRarity")
				or safeGet(entry, "Grade")
				or safeGet(entry, "Category")
				or safeGet(entry, "Class")
			local fname = safeGet(entry, "Name")
				or safeGet(entry, "DisplayName")
				or safeGet(entry, "Title")
				or safeGet(entry, "FoodName")
				or safeGet(entry, "Id")
				or (typeof(key) == "string" and key or nil)
			local fpower = safeGet(entry, "AttractionPower") or safeGet(entry, "Power")
			local fodds = safeGet(entry, "Odds") or safeGet(entry, "Chance")
			local fprice = safeGet(entry, "Price") or safeGet(entry, "Cost")

			if typeof(fname) == "string" and fname ~= "" and (rawRarity ~= nil or fprice ~= nil or fpower ~= nil) then
				local rStr = resolveRarityLabel(rawRarity) or "Common"
				local rRank = Data.BALUT_RARITY_RANK_LOWER[string.lower(rStr)] or 1
				local score = (rRank * 100000000) + ((typeof(fpower) == "number" and fpower or 0) * 1000) + (typeof(fodds) == "number" and fodds or 0)
				recordFoodMetadata(fname, rStr, score, fprice)
				if typeof(key) == "string" and key ~= "" and key ~= fname then
					recordFoodMetadata(key, rStr, score, fprice)
				end
				for _, altKey in ipairs({ "Name", "DisplayName", "Title", "FoodName", "Id" }) do
					local altVal = safeGet(entry, altKey)
					if typeof(altVal) == "string" and altVal ~= "" and altVal ~= fname then
						recordFoodMetadata(altVal, rStr, score, fprice)
					end
				end
			else
				extractFoodEntriesFromTable(entry, depth + 1, seen)
			end
		end
	end
end

local function parseConfigTable(modName, cfg)
	if typeof(cfg) ~= "table" or isSignalLike(cfg) then
		return
	end
	local lower = string.lower(modName)

	if (lower:find("food") or lower:find("balut") or lower:find("seed")) and not lower:find("roll") then
		for _, orderKey in ipairs({ "RarityOrder", "Rarities", "RARITIES", "RarityList", "Tiers" }) do
			local order = safeGet(cfg, orderKey)
			if typeof(order) == "table" and not isSignalLike(order) then
				for k, v in pairs(order) do
					if typeof(v) == "string" then
						registerBalutRarity(v)
					elseif typeof(k) == "string" and typeof(v) == "number" then
						registerBalutRarity(k)
					end
				end
			end
		end

		extractFoodEntriesFromTable(cfg, 0, {})
	end

	if lower:find("throwconfig") then
		local sections = safeGet(cfg, "TIMING_SECTIONS")
		if typeof(sections) == "table" and #sections > 0 then
			Data.PERFECT_SECTION = #sections
		end
		table.clear(Mod.throwTimerSnapshots)
		captureThrowTimerSnapshots(cfg)
	end

	rebuildBalutRarityTables()
end

local function refreshDropdownOptions()
	pcall(function()
		if UI.dropdowns.dayMaxRarity and typeof(UI.dropdowns.dayMaxRarity.Refresh) == "function" then
			UI.dropdowns.dayMaxRarity:Refresh(Data.BALUT_RARITY_ORDER)
		end
		if UI.dropdowns.buyMinRarity and typeof(UI.dropdowns.buyMinRarity.Refresh) == "function" then
			UI.dropdowns.buyMinRarity:Refresh(Data.BALUT_RARITY_ORDER)
		end
		if UI.dropdowns.vendorMinRarity and typeof(UI.dropdowns.vendorMinRarity.Refresh) == "function" then
			UI.dropdowns.vendorMinRarity:Refresh(Data.BALUT_RARITY_ORDER)
		end
	end)
end

local StatusParagraph
do
	StatusParagraph = Tabs.main:CreateParagraph({
		Title = "Live Status",
		Content = "Time: Day | Target: Common | Action: Idle",
	})
end

local lastStatusText = ""
local lastStatusUpdate = 0
local function setLiveStatus(text)
	if not (StatusParagraph and typeof(StatusParagraph.Set) == "function") then
		return
	end
	local now = os.clock()
	if text == lastStatusText and (now - lastStatusUpdate) < 0.85 then
		return
	end
	if (now - lastStatusUpdate) < 0.14 then
		return
	end
	lastStatusText = text
	lastStatusUpdate = now
	pcall(function()
		StatusParagraph:Set({
			Title = "Live Status",
			Content = text,
		})
	end)
end

local Fn = {}

local ThrowMeta = {
	hookedThrowGui = nil,
	savedFov = nil,
	revealShownAt = 0,
	revealAgainTries = 0,
	rearmExitUntil = 0,
	rearmPhase = "idle",
	lastChar = nil,
	lastSkipApply = 0,
	lastBarHide = 0,
}

local function setTableReadonly(tbl, ro)
	if typeof(tbl) ~= "table" then
		return false
	end
	local genv = if typeof(getgenv) == "function" then getgenv() else nil
	local isRoFn = if typeof(isreadonly) == "function" then isreadonly elseif typeof(genv) == "table" then genv.isreadonly else nil
	local setRoFn = if typeof(setreadonly) == "function" then setreadonly elseif typeof(genv) == "table" then genv.setreadonly else nil
	if typeof(setRoFn) ~= "function" then
		return false
	end
	if typeof(isRoFn) == "function" then
		local okCheck, isRo = pcall(isRoFn, tbl)
		if okCheck and isRo == ro then
			return true
		end
	end
	return pcall(setRoFn, tbl, ro)
end

local function writeHookField(tbl, key, value)
	if typeof(tbl) ~= "table" then
		return false
	end
	local okDirect = pcall(function()
		tbl[key] = value
	end)
	if okDirect then
		return true
	end
	local okUnlock = setTableReadonly(tbl, false)
	local okWrite = pcall(function()
		tbl[key] = value
	end)
	if okUnlock then
		setTableReadonly(tbl, true)
	end
	return okWrite
end

local function resetThrowMetaIfRespawned()
	local char = LocalPlayer.Character
	if char ~= ThrowMeta.lastChar then
		ThrowMeta.lastChar = char
		ThrowMeta.hookedThrowGui = nil
		ThrowMeta.revealShownAt = 0
		ThrowMeta.revealAgainTries = 0
		ThrowMeta.rearmExitUntil = 0
		ThrowMeta.rearmPhase = "idle"
		ThrowMeta.savedFov = nil
	end
end

local function getThrowGuiAndChoices()
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local throwGui = playerGui and playerGui:FindFirstChild("ThrowGui")
	if not (throwGui and throwGui:IsA("ScreenGui")) then
		return nil, nil
	end
	local choices = throwGui:FindFirstChild("Choices")
	if not (choices and choices:IsA("GuiObject")) then
		return throwGui, nil
	end
	return throwGui, choices
end

function Fn.getThrowPhase()
	local throwGui, choices = getThrowGuiAndChoices()
	if throwGui and throwGui.Enabled and choices and choices.Visible then
		return "Revealing"
	end
	local tc = Mod.ThrowController
	local isThrowingVal = nil
	if typeof(tc) == "table" then
		local isThrowingFn = safeGetFn(tc, "IsThrowing")
		if isThrowingFn then
			local ok, throwing = pcall(isThrowingFn)
			if ok and typeof(throwing) == "boolean" then
				isThrowingVal = throwing
			end
		end
	end
	local ts = Mod.ThrowState
	if typeof(ts) == "table" then
		local p = safeGet(ts, "Phase")
		if typeof(p) == "string" and p ~= "" then
			if p ~= "Idle" and isThrowingVal == false then
				return "Idle"
			end
			if p == "Idle" and isThrowingVal == true then
				return "Throwing"
			end
			return p
		end
	end
	if isThrowingVal == true then
		return "Throwing"
	end
	return "Idle"
end

function Fn.ensureThrowGuiHooked()
	resetThrowMetaIfRespawned()
	local throwGui, choices = getThrowGuiAndChoices()
	if throwGui and throwGui ~= ThrowMeta.hookedThrowGui then
		ThrowMeta.hookedThrowGui = throwGui
		trackConnection(throwGui:GetPropertyChangedSignal("Enabled"), function()
			if not isAlive() then
				return
			end
			local _, curChoices = getThrowGuiAndChoices()
			if throwGui.Enabled and curChoices and curChoices.Visible then
				ThrowMeta.revealShownAt = os.clock()
				ThrowMeta.revealAgainTries = 0
				State.revealClickAlt = false
				Timers.revealChoice = 0
				Fn.triggerThrowGuiAction()
			elseif not throwGui.Enabled then
				ThrowMeta.revealShownAt = 0
				ThrowMeta.revealAgainTries = 0
				State.revealClickAlt = false
			end
		end)
	end
	if choices and choices ~= State.hookedThrowChoices then
		State.hookedThrowChoices = choices
		trackConnection(choices:GetPropertyChangedSignal("Visible"), function()
			if not isAlive() then
				return
			end
			local curGui = getThrowGuiAndChoices()
			if choices.Visible and curGui and curGui.Enabled then
				ThrowMeta.revealShownAt = os.clock()
				ThrowMeta.revealAgainTries = 0
				State.revealClickAlt = false
				Timers.revealChoice = 0
				Fn.triggerThrowGuiAction()
			else
				ThrowMeta.revealShownAt = 0
				ThrowMeta.revealAgainTries = 0
				State.revealClickAlt = false
			end
		end)
	end
end

function Fn.hasActivePriorityOverride()
	return State.christmasBusy or Fn.isUlanActive() or (Fn.isNightVendorActive() and State.vendorBusy)
end

function Fn.getBalutRarityRank(rarityName)
	if typeof(rarityName) ~= "string" or rarityName == "" then
		return 1
	end
	local rank = Data.BALUT_RARITY_RANK[rarityName] or Data.BALUT_RARITY_RANK_LOWER[string.lower(rarityName)]
	if rank then
		return rank
	end
	if registerBalutRarity(rarityName) then
		refreshDropdownOptions()
	end
	return Data.BALUT_RARITY_RANK[rarityName] or Data.BALUT_RARITY_RANK_LOWER[string.lower(rarityName)] or 1
end

function Fn.getCash()
	local mantissa = LocalPlayer:GetAttribute("CashMantissa")
	local exponent = LocalPlayer:GetAttribute("CashExponent")
	if typeof(mantissa) == "number" and typeof(exponent) == "number" then
		return mantissa * (10 ^ exponent)
	end
	return 0
end

function Fn.isNightActive()
	for _, holder in ipairs({ Workspace, ReplicatedStorage, Lighting }) do
		local attr = holder:GetAttribute("IsNight")
		if typeof(attr) == "boolean" then
			return attr
		end
	end
	local clock = Lighting.ClockTime
	return clock >= 18 or clock < 6
end

function Fn.shouldUseNightBestBalut()
	return Fn.isNightActive() and State.nightUseBestBalut == true
end

function Fn.updateStatusReadout(actionOverride)
	if actionOverride then
		State.currentAction = actionOverride
	end
	local isNight = Fn.isNightActive()
	local timeLabel = if isNight then "Night" else "Day"
	local targetLabel = if Fn.shouldUseNightBestBalut() then "Best Available" else (tostring(State.dayMaxRarity) .. " -> Common")
	local actionText = tostring(State.currentAction)

	if State.fullAfkEnabled and State.afkPhaseEnd > 0 and (State.afkPhase == "Bench" or State.afkPhase == "Buy" or State.afkPhase == "Throw") then
		local secsLeft = math.max(0, math.ceil(State.afkPhaseEnd - os.clock()))
		local phaseLabel = if State.afkPhase == "Buy" then "Roll/Buy" else State.afkPhase
		if actionText:find("Full AFK")
			or actionText == "Auto Bench"
			or actionText == "Auto Buy Baluts"
			or actionText == "Auto Throw"
			or actionText:find("Throwing")
			or actionText:find("Walking")
			or actionText:find("Equipping")
			or actionText:find("Waiting") then
			actionText = string.format("AFK %s (%ds left)", phaseLabel, secsLeft)
		else
			actionText = string.format("%s | %s (%ds left)", actionText, phaseLabel, secsLeft)
		end
	end

	setLiveStatus(string.format("Time: %s | Target: %s | Action: %s", timeLabel, targetLabel, actionText))
end

function Fn.invokeRemoteByName(remoteName, ...)
	if typeof(remoteName) ~= "string" or remoteName == "" then
		return false, nil
	end
	local args = { ... }
	local rf = NetFolder:FindFirstChild("RF/" .. remoteName) or NetFolder:FindFirstChild(remoteName)
	if rf and rf:IsA("RemoteFunction") then
		return pcall(rf.InvokeServer, rf, table.unpack(args))
	end
	local re = NetFolder:FindFirstChild("RE/" .. remoteName) or NetFolder:FindFirstChild(remoteName)
	if re and re:IsA("RemoteEvent") then
		local ok = pcall(function()
			re:FireServer(table.unpack(args))
		end)
		return ok, nil
	end
	if Mod.NetModule and typeof(Mod.NetModule.Invoke) == "function" then
		local okMod, resMod = pcall(function()
			return Mod.NetModule:Invoke(remoteName, table.unpack(args))
		end)
		if okMod then
			return true, resMod
		end
	end
	return false, nil
end

function Fn.fireRemoteByName(remoteName, ...)
	if typeof(remoteName) ~= "string" or remoteName == "" then
		return false
	end
	local args = { ... }
	local re = NetFolder:FindFirstChild("RE/" .. remoteName) or NetFolder:FindFirstChild(remoteName)
	if re and re:IsA("RemoteEvent") then
		return pcall(function()
			re:FireServer(table.unpack(args))
		end)
	end
	if Mod.NetModule and typeof(Mod.NetModule.RemoteEvent) == "function" then
		local okMod = pcall(function()
			Mod.NetModule:RemoteEvent(remoteName):FireServer(table.unpack(args))
		end)
		if okMod then
			return true
		end
	end
	return false
end

local Nav = {
	active = false,
	owner = "",
	priority = 0,
	leaseUntil = 0,
	goalPos = nil,
	stopRange = 4,
	waypoints = {},
	index = 1,
	computing = false,
	lastMoveIssuedAt = 0,
	lastMoveTarget = nil,
	lastProgressPos = nil,
	lastProgressAt = 0,
	lastJumpAt = 0,
	lastRecomputeAt = 0,
	navGen = 0,
}

function Fn.clearNav()
	Nav.navGen += 1
	Nav.active = false
	Nav.owner = ""
	Nav.priority = 0
	Nav.leaseUntil = 0
	Nav.goalPos = nil
	table.clear(Nav.waypoints)
	Nav.index = 1
	Nav.computing = false
	Nav.lastMoveIssuedAt = 0
	Nav.lastMoveTarget = nil
	Nav.lastProgressPos = nil
	Nav.lastProgressAt = 0
	Nav.lastRecomputeAt = 0
end

function Fn.stopWalk(owner)
	if not Nav.active then
		return
	end
	if owner == nil or Nav.owner == owner then
		Fn.clearNav()
	end
end

local function computeAgentPath(fromPos, toPos)
	local ok, path = pcall(function()
		return PathfindingService:CreatePath({
			AgentRadius = 2.4,
			AgentHeight = 5.0,
			AgentCanJump = true,
			AgentCanClimb = true,
			WaypointSpacing = 7.0,
		})
	end)
	if not ok or not path then
		return nil
	end
	local computed = pcall(function()
		path:ComputeAsync(fromPos, toPos)
	end)
	if computed and path.Status == Enum.PathStatus.Success then
		local wps = path:GetWaypoints()
		if #wps > 0 then
			return wps
		end
	end
	return nil
end

local function hasClearLineOfSight(character, fromPos, toPos)
	local delta = Vector3.new(toPos.X - fromPos.X, 0, toPos.Z - fromPos.Z)
	if delta.Magnitude <= 2.5 then
		return true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.IgnoreWater = true
	local origin = fromPos + Vector3.new(0, 1.5, 0)
	local hit = Workspace:Raycast(origin, delta, params)
	return hit == nil or not hit.Instance.CanCollide
end

local function dispatchAsyncPath(gen, fromPos, toPos)
	if Nav.computing then
		return
	end
	Nav.computing = true
	task.spawn(function()
		local wps = computeAgentPath(fromPos, toPos)
		if Nav.navGen ~= gen or not Nav.active then
			return
		end
		Nav.computing = false
		Nav.lastRecomputeAt = os.clock()
		if wps and #wps > 0 then
			Nav.waypoints = wps
			local startIdx = 1
			if #wps > 1 then
				local d1 = (Vector3.new(wps[1].Position.X, 0, wps[1].Position.Z) - Vector3.new(fromPos.X, 0, fromPos.Z)).Magnitude
				if d1 <= 4.0 then
					startIdx = 2
				end
			end
			Nav.index = startIdx
		else
			table.clear(Nav.waypoints)
			Nav.index = 1
		end
		Nav.lastMoveIssuedAt = 0
	end)
end

task.spawn(function()
	while isAlive() do
		if Nav.active and Nav.goalPos then
			local now = os.clock()
			if now > Nav.leaseUntil then
				Fn.clearNav()
				task.wait(0.06)
				continue
			end

			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not (character and humanoid and root and humanoid.Health > 0 and not root.Anchored) then
				task.wait(0.08)
				continue
			end

			local goal = Nav.goalPos
			local distToGoal = (root.Position - goal).Magnitude
			if distToGoal <= Nav.stopRange then
				Fn.clearNav()
				task.wait(0.06)
				continue
			end

			if Nav.lastProgressPos == nil then
				Nav.lastProgressPos = root.Position
				Nav.lastProgressAt = now
			else
				local movedHoriz = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(Nav.lastProgressPos.X, 0, Nav.lastProgressPos.Z)).Magnitude
				if movedHoriz >= 1.25 then
					Nav.lastProgressPos = root.Position
					Nav.lastProgressAt = now
				else
					local stalledFor = now - Nav.lastProgressAt
					if stalledFor >= 0.85 and now - Nav.lastJumpAt >= 0.85 then
						Nav.lastJumpAt = now
						humanoid.Jump = true
					end
					if stalledFor >= 1.4 and not Nav.computing and (now - Nav.lastRecomputeAt >= 1.15) then
						Nav.lastProgressAt = now
						dispatchAsyncPath(Nav.navGen, root.Position, goal)
					end
				end
			end

			local desiredMovePos = nil
			if distToGoal <= 9.5 and hasClearLineOfSight(character, root.Position, goal) then
				desiredMovePos = goal
			elseif #Nav.waypoints > 0 and Nav.index <= #Nav.waypoints then
				while Nav.index < #Nav.waypoints do
					local wp = Nav.waypoints[Nav.index]
					local horiz = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(wp.Position.X, 0, wp.Position.Z)).Magnitude
					if horiz <= 4.5 and math.abs(root.Position.Y - wp.Position.Y) <= 6.5 then
						Nav.index += 1
					else
						break
					end
				end

				local wp = Nav.waypoints[Nav.index]
				if wp then
					if wp.Action == Enum.PathWaypointAction.Jump and now - Nav.lastJumpAt >= 0.75 then
						Nav.lastJumpAt = now
						humanoid.Jump = true
					end
					desiredMovePos = wp.Position
				end
			elseif not Nav.computing then
				desiredMovePos = goal
				if now - Nav.lastRecomputeAt >= 1.4 and distToGoal > 9.5 then
					dispatchAsyncPath(Nav.navGen, root.Position, goal)
				end
			end

			if desiredMovePos then
				local targetChanged = (Nav.lastMoveTarget == nil) or ((Nav.lastMoveTarget - desiredMovePos).Magnitude > 0.75)
				if targetChanged or (now - Nav.lastMoveIssuedAt >= 1.8) then
					Nav.lastMoveTarget = desiredMovePos
					Nav.lastMoveIssuedAt = now
					if humanoid.Sit then
						humanoid.Sit = false
					end
					humanoid:MoveTo(desiredMovePos)
				end
			end
		end
		task.wait(0.06)
	end
end)

function Fn.stepWalkTo(targetPos, stopRange, owner, priority)
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and humanoid.Health > 0 and not root.Anchored) then
		return false
	end

	local range = stopRange or 4
	local reqOwner = owner or "Default"
	local reqPriority = priority or 50
	local now = os.clock()

	if (root.Position - targetPos).Magnitude <= range then
		if Nav.owner == reqOwner then
			Fn.clearNav()
		end
		return true
	end

	if Nav.active and now <= Nav.leaseUntil and Nav.owner ~= reqOwner and Nav.priority > reqPriority then
		return false
	end

	local goalShifted = (not Nav.active)
		or (Nav.owner ~= reqOwner)
		or (Nav.goalPos == nil)
		or ((Nav.goalPos - targetPos).Magnitude > 4.5)

	Nav.owner = reqOwner
	Nav.priority = reqPriority
	Nav.stopRange = range
	Nav.leaseUntil = now + 1.25

	if goalShifted then
		Nav.navGen += 1
		Nav.active = true
		Nav.goalPos = targetPos
		table.clear(Nav.waypoints)
		Nav.index = 1
		Nav.computing = false
		Nav.lastMoveIssuedAt = 0
		Nav.lastMoveTarget = nil
		Nav.lastProgressPos = root.Position
		Nav.lastProgressAt = now

		if (root.Position - targetPos).Magnitude > 9.5 or not hasClearLineOfSight(character, root.Position, targetPos) then
			dispatchAsyncPath(Nav.navGen, root.Position, targetPos)
		end
	end

	return false
end

function Fn.getOwnPlot()
	return cacheGet("ownPlot", 1.5, function()
		local functional = Workspace:FindFirstChild("Functional")
		local spawns = functional and functional:FindFirstChild("Spawns")
		local plots = spawns and spawns:FindFirstChild("Plots")
		if not plots then
			return nil
		end
		for _, plot in ipairs(plots:GetChildren()) do
			if plot:GetAttribute("Owner") == LocalPlayer.UserId then
				return plot
			end
		end
		return nil
	end)
end

function Fn.getPullUpBarMarker()
	return cacheGet("pullUpBarMarker", 1.5, function()
		local plot = Fn.getOwnPlot()
		local functional = Workspace:FindFirstChild("Functional")
		local markers = functional and functional:FindFirstChild("BaseItemsSpawnCFrames")
		local digits = plot and plot.Name:match("%d+")
		local marker = digits and markers and markers:FindFirstChild(digits)
		local barCFrame = marker and marker:FindFirstChild("PullUpBarCFrame")
		if barCFrame and barCFrame:IsA("BasePart") then
			return barCFrame
		end
		return nil
	end)
end

function Fn.getBenchTargetPosition()
	local barMarker = Fn.getPullUpBarMarker()
	if barMarker then
		local pos = barMarker.Position
		return Vector3.new(pos.X, pos.Y + Data.BENCH_RING_Y_OFFSET, pos.Z)
	end
	local plot = Fn.getOwnPlot()
	if plot then
		local barFolder = plot:FindFirstChild("ClientPullUpBar")
		if barFolder then
			for _, model in ipairs(barFolder:GetChildren()) do
				if model:IsA("Model") then
					local mat = model:FindFirstChild("Mat")
					if mat and mat:IsA("BasePart") then
						return mat.Position
					end
					if model.PrimaryPart then
						return model.PrimaryPart.Position
					end
				end
			end
		end
	end
	return nil
end

function Fn.getRollStationPosition()
	return cacheGet("rollStation", 1.5, function()
		local plot = Fn.getOwnPlot()
		local functional = Workspace:FindFirstChild("Functional")
		local markers = functional and functional:FindFirstChild("BaseItemsSpawnCFrames")
		local digits = plot and plot.Name:match("%d+")
		local marker = digits and markers and markers:FindFirstChild(digits)
		local rawMarkerName = typeof(Mod.FoodRollConfig) == "table" and safeGet(Mod.FoodRollConfig, "MARKER_NAME")
		local markerName = if typeof(rawMarkerName) == "string" and rawMarkerName ~= "" then rawMarkerName else "FoodRollCFrame"
		local rollMarker = marker and marker:FindFirstChild(markerName)
		if rollMarker and rollMarker:IsA("BasePart") then
			return rollMarker.Position
		end
		return nil
	end)
end

function Fn.enforceBenchShiftUnlock(charOverride)
	local character = charOverride or LocalPlayer.Character
	if not character then
		return
	end
	local benchAttr = character:GetAttribute("BenchPress")
	if benchAttr ~= nil and benchAttr ~= false then
		pcall(function()
			ContextActionService:UnbindAction("BenchBlockShift")
		end)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.AutoRotate = true
		end
	end
end

function Fn.getX2Button()
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local main = playerGui and playerGui:FindFirstChild("Main")
	local frames = main and main:FindFirstChild("Frames")
	local x2Button = frames and frames:FindFirstChild("X2PullUp")
	if x2Button and x2Button:IsA("GuiObject") then
		return x2Button
	end
	return nil
end

function Fn.tryClickX2()
	if not OnPullUpBar.Value or PullUpBarX2Active.Value then
		return
	end
	local x2Button = Fn.getX2Button()
	if not x2Button or not x2Button.Visible then
		return
	end
	local now = os.clock()
	local minRetry = math.max(0.22, Data.X2_RETRY_DELAY - Data.X2_COOLDOWN_TOLERANCE - 0.15)
	if now - Timers.x2Trigger < minRetry then
		return
	end
	Timers.x2Trigger = now
	if Mod.RequestX2 then
		pcall(function()
			Mod.RequestX2:FireServer()
		end)
	end
end

function Fn.ensureButtonHooked()
	local x2Button = Fn.getX2Button()
	if x2Button and x2Button ~= State.hookedButton then
		State.hookedButton = x2Button
		trackConnection(x2Button:GetPropertyChangedSignal("Visible"), function()
			if x2Button.Visible and (State.autoBenchEnabled or State.fullAfkEnabled) then
				Fn.tryClickX2()
			end
		end)
	end
end

function Fn.getDiscountedBalutPrice(basePrice)
	local discountVal = PlayerData:FindFirstChild("FoodRollDiscount")
	local level = if discountVal and discountVal:IsA("ValueBase") then discountVal.Value else 1
	if typeof(Mod.FoodRollConfig) == "table" and typeof(Mod.FoodRollConfig.GetPrice) == "function" then
		local ok, res = pcall(Mod.FoodRollConfig.GetPrice, basePrice, level)
		if ok and typeof(res) == "number" then
			return res
		end
	end
	return basePrice
end

function Fn.lookupFoodInfo(foodName)
	if typeof(foodName) ~= "string" or foodName == "" then
		return nil
	end
	local norm = normalizeFoodKey(foodName)
	local low = string.lower(foodName)
	local lowNorm = string.lower(norm)

	if typeof(Mod.FoodConfig) == "table" then
		for _, fnName in ipairs({ "Get", "GetFood", "GetItem", "Find" }) do
			local getFn = safeGet(Mod.FoodConfig, fnName)
			if typeof(getFn) == "function" then
				for _, candidate in ipairs({ foodName, norm }) do
					if candidate ~= "" then
						local ok, food = pcall(getFn, candidate)
						if ok and typeof(food) == "table" and not isSignalLike(food) then
							local r = resolveRarityLabel(safeGet(food, "Rarity") or safeGet(food, "Tier") or safeGet(food, "FoodRarity") or safeGet(food, "Grade"))
							if r then
								local rank = Fn.getBalutRarityRank(r)
								recordFoodMetadata(candidate, r, rank * 100000000, safeGet(food, "Price"))
							end
							return food
						end
					end
				end
			end
		end

		local foods = safeGet(Mod.FoodConfig, "Foods") or safeGet(Mod.FoodConfig, "Items") or safeGet(Mod.FoodConfig, "List") or Mod.FoodConfig
		if typeof(foods) == "table" and not isSignalLike(foods) then
			local direct = safeGet(foods, foodName) or (norm ~= "" and safeGet(foods, norm))
			if typeof(direct) == "table" and not isSignalLike(direct) then
				local r = resolveRarityLabel(safeGet(direct, "Rarity") or safeGet(direct, "Tier") or safeGet(direct, "FoodRarity") or safeGet(direct, "Grade"))
				if r then
					local rank = Fn.getBalutRarityRank(r)
					recordFoodMetadata(foodName, r, rank * 100000000, safeGet(direct, "Price"))
				end
				return direct
			end
			for k, v in pairs(foods) do
				if typeof(v) == "table" and not isSignalLike(v) then
					local vName = safeGet(v, "Name") or safeGet(v, "DisplayName") or safeGet(v, "Title") or (typeof(k) == "string" and k or nil)
					if typeof(vName) == "string" and (string.lower(vName) == low or (lowNorm ~= "" and string.lower(normalizeFoodKey(vName)) == lowNorm)) then
						local r = resolveRarityLabel(safeGet(v, "Rarity") or safeGet(v, "Tier") or safeGet(v, "FoodRarity") or safeGet(v, "Grade"))
						if r then
							local rank = Fn.getBalutRarityRank(r)
							recordFoodMetadata(foodName, r, rank * 100000000, safeGet(v, "Price"))
						end
						return v
					end
				end
			end
		end
	end

	local cachedRarity = Data.foodRarityMap[foodName]
		or Data.foodRarityMapLower[low]
		or (norm ~= "" and Data.foodRarityMap[norm])
		or (lowNorm ~= "" and Data.foodRarityMapLower[lowNorm])

	if cachedRarity then
		return {
			Name = if norm ~= "" then norm else foodName,
			Rarity = cachedRarity,
			Price = Data.foodPriceMap[foodName] or Data.foodPriceMapLower[low] or Data.foodPriceMap[norm] or 0,
		}
	end

	for _, known in ipairs(Data.knownFoodKeysDesc) do
		if low:find(known.lower, 1, true) or (lowNorm ~= "" and lowNorm:find(known.lower, 1, true)) then
			recordFoodMetadata(foodName, known.rarity, known.score, Data.foodPriceMapLower[known.lower])
			return {
				Name = if norm ~= "" then norm else foodName,
				Rarity = known.rarity,
				Price = Data.foodPriceMapLower[known.lower] or 0,
			}
		end
	end

	return nil
end

function Fn.shouldBuyRolledFood(food, slotResult)
	if typeof(food) ~= "table" then
		return false
	end
	if safeGet(food, "EventOnly") or safeGet(food, "CreatorOnly") or safeGet(food, "Hidden") then
		return false
	end
	local rawPrice = safeGet(food, "Price") or (typeof(slotResult) == "table" and safeGet(slotResult, "Price"))
	local price = if typeof(rawPrice) == "number" then rawPrice else 0
	if price <= 0 then
		return false
	end
	local rarity = safeGet(food, "Rarity")
		or safeGet(food, "Tier")
		or safeGet(food, "FoodRarity")
		or (typeof(slotResult) == "table" and (safeGet(slotResult, "Rarity") or safeGet(slotResult, "Tier")))
	local minRank = Fn.getBalutRarityRank(State.buyMinRarity)
	local foodRank = Fn.getBalutRarityRank(rarity)
	return foodRank >= minRank
end

function Fn.shouldBuyVendorFood(food, fallbackName)
	if typeof(food) ~= "table" then
		return false
	end
	if safeGet(food, "Hidden") or safeGet(food, "RobuxOnly") then
		return false
	end
	local rawPrice = safeGet(food, "Price") or safeGet(food, "Cost")
	local price = if typeof(rawPrice) == "number" then rawPrice else 0
	if price <= 0 then
		return false
	end
	local fname = safeGet(food, "Name") or fallbackName
	if fname and State.vendorSoldOutItems[fname] then
		return false
	end
	local minRank = Fn.getBalutRarityRank(State.vendorMinRarity)
	local foodRank = Fn.getBalutRarityRank(safeGet(food, "Rarity") or safeGet(food, "Tier") or safeGet(food, "FoodRarity"))
	return foodRank >= minRank
end

function Fn.resetVendorSession(sessionKey)
	table.clear(State.vendorPurchasedCounts)
	table.clear(State.vendorInitialStock)
	table.clear(State.vendorSoldOutItems)
	State.vendorNightDone = false
	State.vendorSessionKey = sessionKey or ""
end

function Fn.applyThrowSkipDurations(enable)
	if #Mod.throwTimerSnapshots == 0 and typeof(Mod.ThrowConfig) == "table" then
		captureThrowTimerSnapshots(Mod.ThrowConfig)
	end
	for _, entry in ipairs(Mod.throwTimerSnapshots) do
		if typeof(entry.tbl) == "table" then
			writeHookField(entry.tbl, entry.key, if enable then 0.001 else entry.val)
		end
	end
	ThrowMeta.lastSkipApply = os.clock()
end

function Fn.syncSkipSetting()
	local shouldSkip = State.skipThrowEnabled == true
	local now = os.clock()
	if typeof(Mod.SkipSetting) == "table" then
		if shouldSkip and State.savedSkipSetting == nil and typeof(Mod.origSkipIsEnabled) == "function" then
			local okSaved, valSaved = pcall(Mod.origSkipIsEnabled)
			if okSaved and typeof(valSaved) == "boolean" then
				State.savedSkipSetting = valSaved
			end
		end
		if shouldSkip ~= State.appliedSkipActive then
			State.appliedSkipActive = shouldSkip
			Fn.applyThrowSkipDurations(shouldSkip)
			local setFn = safeGetFn(Mod.SkipSetting, "SetEnabled")
			if setFn then
				pcall(function()
					if shouldSkip then
						setFn(true)
					else
						setFn(State.savedSkipSetting == true)
					end
				end)
			end
		elseif shouldSkip and (now - ThrowMeta.lastSkipApply) >= 1.0 then
			Fn.applyThrowSkipDurations(true)
		end
	elseif shouldSkip ~= State.appliedSkipActive then
		State.appliedSkipActive = shouldSkip
		Fn.applyThrowSkipDurations(shouldSkip)
	elseif shouldSkip and (now - ThrowMeta.lastSkipApply) >= 1.0 then
		Fn.applyThrowSkipDurations(true)
	end
end

function Fn.accelerateActiveThrowTracks()
	local phase = Fn.getThrowPhase()
	if phase == "Idle" then
		table.clear(SkipTrackSeenAt)
		return
	end
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local animSource = humanoid:FindFirstChildOfClass("Animator") or humanoid
	local okTracks, tracks = pcall(function()
		return animSource:GetPlayingAnimationTracks()
	end)
	if not okTracks or typeof(tracks) ~= "table" then
		return
	end
	local now = os.clock()
	for _, track in ipairs(tracks) do
		pcall(function()
			local prio = track.Priority
			if prio == Enum.AnimationPriority.Movement or prio == Enum.AnimationPriority.Core then
				return
			end
			track:AdjustSpeed(100)
			if not track.Looped then
				local seen = SkipTrackSeenAt[track]
				if seen == nil then
					SkipTrackSeenAt[track] = now
				elseif (now - seen) >= 0.28 or track.Length <= 0 or track.TimePosition >= (track.Length * 0.96) then
					track:Stop(0)
				end
			end
		end)
	end
end

function Fn.restoreIdleThrowCamera()
	local phase = Fn.getThrowPhase()
	local cam = Workspace.CurrentCamera
	local hideFn = typeof(Mod.BlackBars) == "table" and safeGetFn(Mod.BlackBars, "Hide")
	local now = os.clock()

	if phase ~= "Idle" then
		State.sawThrowCamera = true
		if State.skipThrowEnabled and hideFn and (now - ThrowMeta.lastBarHide) >= 0.12 then
			ThrowMeta.lastBarHide = now
			pcall(hideFn)
		end
		return
	end

	if hideFn and (State.skipThrowEnabled or State.sawThrowCamera) and (now - ThrowMeta.lastBarHide) >= 0.12 then
		ThrowMeta.lastBarHide = now
		pcall(hideFn)
	end

	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if cam and humanoid then
		if cam.CameraType == Enum.CameraType.Custom and not State.sawThrowCamera then
			if cam.FieldOfView >= 60 and cam.FieldOfView <= 90 then
				ThrowMeta.savedFov = cam.FieldOfView
			end
		end
		if State.sawThrowCamera or (State.skipThrowEnabled and cam.CameraType == Enum.CameraType.Scriptable) then
			pcall(function()
				if cam.CameraType ~= Enum.CameraType.Custom then
					cam.CameraType = Enum.CameraType.Custom
				end
				cam.CameraSubject = humanoid
				if ThrowMeta.savedFov ~= nil and math.abs(cam.FieldOfView - ThrowMeta.savedFov) > 0.5 then
					cam.FieldOfView = ThrowMeta.savedFov
				end
			end)
			State.sawThrowCamera = false
		end
	elseif State.sawThrowCamera then
		State.sawThrowCamera = false
	end
end

function Fn.triggerThrowGuiAction()
	local throwGui, choices = getThrowGuiAndChoices()
	if not (throwGui and throwGui.Enabled and choices and choices.Visible) then
		ThrowMeta.revealShownAt = 0
		ThrowMeta.revealAgainTries = 0
		State.revealClickAlt = false
		return
	end

	local now = os.clock()
	if ThrowMeta.revealShownAt == 0 then
		ThrowMeta.revealShownAt = now
		ThrowMeta.revealAgainTries = 0
	end

	if not (Fn.isThrowWorkActive() or State.autoGoBackEnabled) then
		return
	end

	local minClickGap = if State.skipThrowEnabled then 0.16 else 0.24
	if (now - Timers.revealChoice) < minClickGap then
		return
	end

	local canChainAgain = Fn.isThrowWorkActive()
		and not Fn.hasActivePriorityOverride()
		and (not State.fullAfkEnabled or State.afkPhaseEnd > now)
		and (Fn.pickBestBalutTool() ~= nil)

	local againStuck = ThrowMeta.revealAgainTries >= 3 or (now - ThrowMeta.revealShownAt) >= 1.5
	local againNode = choices:FindFirstChild("ThrowAgain")
	local backNode = choices:FindFirstChild("GoBack")
	local node = nil

	if canChainAgain and not againStuck and againNode and againNode:IsA("GuiObject") and againNode.Visible then
		node = againNode
	elseif (State.autoGoBackEnabled or Fn.isThrowWorkActive()) and backNode and backNode:IsA("GuiObject") and backNode.Visible then
		node = backNode
	elseif canChainAgain and againNode and againNode:IsA("GuiObject") and againNode.Visible then
		node = againNode
	end

	if not node then
		return
	end

	Timers.revealChoice = now
	if node.Name == "ThrowAgain" then
		ThrowMeta.revealAgainTries += 1
		Timers.lastAgainAt = now
		Timers.onPadIdleSince = 0
		Timers.rearmStartedAt = 0
		ThrowMeta.rearmPhase = "idle"
		State.rearmingThrowPad = false
	end

	local btn = if node:IsA("GuiButton") then node else (node:FindFirstChild("Button") or node:FindFirstChildWhichIsA("GuiButton", true))
	if btn and btn:IsA("GuiButton") then
		fireGuiButton(btn, State.revealClickAlt)
		State.revealClickAlt = not State.revealClickAlt
	end
end

function Fn.isBalutTool(tool)
	if not (tool and tool:IsA("Tool")) then
		return false
	end
	if tool:GetAttribute("SeedTool") then
		return true
	end
	if tool:GetAttribute("FoodName") ~= nil then
		return true
	end
	local catAttr = typeof(Mod.InventoryConfig) == "table" and safeGet(Mod.InventoryConfig, "CATEGORY_ATTRIBUTE")
	local cats = typeof(Mod.InventoryConfig) == "table" and safeGet(Mod.InventoryConfig, "Categories")
	local seedsCat = typeof(cats) == "table" and safeGet(cats, "Seeds")
	if typeof(catAttr) == "string" and seedsCat ~= nil and tool:GetAttribute(catAttr) == seedsCat then
		return true
	end
	local lowName = string.lower(tool.Name or "")
	if lowName:find("balut") or lowName:find("penoy") or lowName:find("abnoy") or lowName:find("kwek") or lowName:find("tokneneng") then
		return true
	end
	return false
end

function Fn.getBalutToolInfo(tool)
	if not Fn.isBalutTool(tool) then
		return nil
	end
	local rawAttrName = tool:GetAttribute("FoodName")
		or tool:GetAttribute("ItemName")
		or tool:GetAttribute("SeedName")
		or tool:GetAttribute("Id")
		or tool:GetAttribute("Name")
	local foodName = if typeof(rawAttrName) == "string" and rawAttrName ~= ""
		then rawAttrName
		else normalizeFoodKey(tool.Name)
	if foodName == "" then
		foodName = tool.Name
	end

	local normName = normalizeFoodKey(foodName)
	local lowName = string.lower(foodName)
	local lowNorm = string.lower(normName)

	local rarity = Data.foodRarityMap[foodName]
		or Data.foodRarityMapLower[lowName]
		or (normName ~= "" and Data.foodRarityMap[normName])
		or (lowNorm ~= "" and Data.foodRarityMapLower[lowNorm])

	if not rarity then
		local info = Fn.lookupFoodInfo(foodName)
		if typeof(info) == "table" then
			rarity = resolveRarityLabel(safeGet(info, "Rarity") or safeGet(info, "Tier") or safeGet(info, "FoodRarity") or safeGet(info, "Grade"))
		end
	end

	if not rarity and normName ~= "" and normName ~= foodName then
		local infoNorm = Fn.lookupFoodInfo(normName)
		if typeof(infoNorm) == "table" then
			rarity = resolveRarityLabel(safeGet(infoNorm, "Rarity") or safeGet(infoNorm, "Tier") or safeGet(infoNorm, "FoodRarity") or safeGet(infoNorm, "Grade"))
		end
	end

	if not rarity then
		local okAttrs, attrs = pcall(function()
			return tool:GetAttributes()
		end)
		if okAttrs and typeof(attrs) == "table" then
			for attrKey, attrVal in pairs(attrs) do
				local kl = string.lower(tostring(attrKey))
				if kl:find("rarity") or kl:find("tier") or kl:find("grade") then
					local resolved = resolveRarityLabel(attrVal)
					if resolved then
						rarity = resolved
						break
					end
				elseif typeof(attrVal) == "string" and Data.BALUT_RARITY_BY_LOWER[string.lower(attrVal)] then
					rarity = Data.BALUT_RARITY_BY_LOWER[string.lower(attrVal)]
					break
				end
			end
		end
	end

	if not rarity then
		for _, child in ipairs(tool:GetDescendants()) do
			if child:IsA("StringValue") then
				local cl = string.lower(child.Name)
				if cl:find("rarity") or cl:find("tier") or cl:find("grade") or Data.BALUT_RARITY_BY_LOWER[string.lower(child.Value)] then
					local resolved = resolveRarityLabel(child.Value)
					if resolved then
						rarity = resolved
						break
					end
				end
			elseif child:IsA("TextLabel") and child.Text ~= "" then
				local cleanText = string.lower(child.Text:gsub("<[^>]+>", ""))
				for _, kw in ipairs(Data.rarityKeywordsDesc) do
					if cleanText:find(kw.lower, 1, true) then
						rarity = kw.name
						break
					end
				end
				if rarity then
					break
				end
			end
		end
	end

	if not rarity then
		local searchStr = string.lower(foodName .. " " .. tool.Name .. " " .. (tool.ToolTip or ""))
		for _, kw in ipairs(Data.rarityKeywordsDesc) do
			if searchStr:find(kw.lower, 1, true) then
				rarity = kw.name
				break
			end
		end
	end

	if rarity then
		local rRank = Fn.getBalutRarityRank(rarity)
		recordFoodMetadata(foodName, rarity, rRank * 100000000, nil)
		local score = Data.foodScoreMap[foodName]
			or Data.foodScoreMapLower[lowName]
			or (normName ~= "" and Data.foodScoreMap[normName])
			or (lowNorm ~= "" and Data.foodScoreMapLower[lowNorm])
			or (rRank * 100000000)

		return {
			tool = tool,
			name = foodName,
			rarity = rarity,
			rank = rRank,
			score = score,
		}
	end

	return {
		tool = tool,
		name = foodName,
		rarity = nil,
		rank = math.huge,
		score = 0,
	}
end

function Fn.isBalutToolAllowed(tool)
	local info = Fn.getBalutToolInfo(tool)
	if not info then
		return false
	end
	if not Fn.shouldUseNightBestBalut() then
		if info.rarity == nil then
			return false
		end
		local maxRank = Fn.getBalutRarityRank(State.dayMaxRarity)
		if info.rank > maxRank then
			return false
		end
	end
	return true
end

function Fn.pickBestBalutTool()
	local character = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local bestInfo = nil
	local useNightBest = Fn.shouldUseNightBestBalut()
	local maxRank = if not useNightBest then Fn.getBalutRarityRank(State.dayMaxRarity) else nil

	for _, container in ipairs({ character, backpack }) do
		if container then
			for _, child in ipairs(container:GetChildren()) do
				local info = Fn.getBalutToolInfo(child)
				if info then
					if useNightBest then
						local effRank = if info.rarity ~= nil then info.rank else 0
						if not bestInfo
							or effRank > bestInfo.effRank
							or (effRank == bestInfo.effRank and info.score > bestInfo.score) then
							bestInfo = {
								tool = info.tool,
								name = info.name,
								rarity = info.rarity or "Unknown",
								rank = info.rank,
								effRank = effRank,
								score = info.score,
							}
						end
					else
						if info.rarity ~= nil and info.rank <= maxRank then
							if not bestInfo
								or info.rank > bestInfo.rank
								or (info.rank == bestInfo.rank and info.score > bestInfo.score) then
								bestInfo = {
									tool = info.tool,
									name = info.name,
									rarity = info.rarity,
									rank = info.rank,
									effRank = info.rank,
									score = info.score,
								}
							end
						end
					end
				end
			end
		end
	end

	return if bestInfo then bestInfo.tool else nil, bestInfo
end

function Fn.isThrowWorkActive()
	if State.fullAfkEnabled then
		return State.afkPhase == "Throw"
	end
	return State.autoThrowEnabled
end

function Fn.enforceAllowedEquippedBalut(charOverride)
	if not Fn.isThrowWorkActive() then
		return
	end
	if Fn.getThrowPhase() ~= "Idle" then
		return
	end
	local character = charOverride or LocalPlayer.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local bestTool = Fn.pickBestBalutTool()

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") and Fn.isBalutTool(child) then
			if not Fn.isBalutToolAllowed(child) or (bestTool ~= nil and child ~= bestTool) then
				if humanoid then
					pcall(function()
						humanoid:UnequipTools()
					end)
				end
				if backpack and child.Parent == character then
					pcall(function()
						child.Parent = backpack
					end)
				end
			end
		end
	end

	if humanoid and bestTool and backpack and bestTool.Parent == backpack then
		pcall(function()
			humanoid:EquipTool(bestTool)
		end)
	end
end

function Fn.bindCharacterWatchers(character)
	trackConnection(character:GetAttributeChangedSignal("BenchPress"), function()
		task.defer(function()
			if isAlive() then
				Fn.enforceBenchShiftUnlock(character)
			end
		end)
	end)
	trackConnection(character.ChildAdded, function(child)
		if child:IsA("Tool") and isAlive() then
			Fn.enforceAllowedEquippedBalut(character)
			task.defer(function()
				if isAlive() then
					Fn.enforceAllowedEquippedBalut(character)
				end
			end)
		end
	end)
	task.defer(function()
		if isAlive() then
			Fn.enforceBenchShiftUnlock(character)
			Fn.enforceAllowedEquippedBalut(character)
		end
	end)
end

function Fn.isBuyBalutsWorkActive()
	if State.fullAfkEnabled then
		return State.afkPhase == "Buy"
	end
	return State.autoBuyBalutsEnabled
end

function Fn.isBenchWorkActive()
	if State.fullAfkEnabled then
		return State.afkPhase == "Bench"
	end
	return State.autoBenchEnabled
end

function Fn.getThrowPad()
	if typeof(Mod.ThrowWorld) == "table" and typeof(Mod.ThrowWorld.GetPad) == "function" then
		local ok, pad = pcall(Mod.ThrowWorld.GetPad)
		if ok and pad and pad:IsA("BasePart") then
			return pad
		end
	end
	local functional = Workspace:FindFirstChild("Functional")
	local rawPadName = typeof(Mod.ThrowConfig) == "table" and safeGet(Mod.ThrowConfig, "PAD_NAME")
	local padName = if typeof(rawPadName) == "string" and rawPadName ~= "" then rawPadName else "ThrowPad"
	local pad = functional and functional:FindFirstChild(padName)
	if pad and pad:IsA("BasePart") then
		return pad
	end
	return nil
end

function Fn.getThrowLineDirection(pad)
	if typeof(Mod.ThrowWorld) == "table" and typeof(Mod.ThrowWorld.LineDirection) == "function" then
		local ok, dir = pcall(Mod.ThrowWorld.LineDirection, pad)
		if ok and typeof(dir) == "Vector3" then
			return dir
		end
	end
	return pad.CFrame.LookVector
end

function Fn.getThrowPadRearmPoint(pad)
	local dir = Fn.getThrowLineDirection(pad)
	local backOffset = (pad.Size.Z * 0.5) + 3.5
	return pad.Position - dir * backOffset
end

function Fn.isOnPad(pad, pos)
	if typeof(Mod.ThrowWorld) == "table" and typeof(Mod.ThrowWorld.IsOnPad) == "function" then
		local ok, onPad = pcall(Mod.ThrowWorld.IsOnPad, pad, pos)
		if ok and typeof(onPad) == "boolean" then
			return onPad
		end
	end
	local rel = pad.CFrame:PointToObjectSpace(pos)
	return math.abs(rel.X) <= pad.Size.X / 2
		and math.abs(rel.Z) <= pad.Size.Z / 2
		and rel.Y >= 0
		and rel.Y <= pad.Size.Y / 2 + 10
end

local _nightVendorCache = { part = nil, prompt = nil, at = 0 }
function Fn.findNightVendorRoot()
	if _nightVendorCache.part and _nightVendorCache.prompt and (os.clock() - _nightVendorCache.at) < 5 then
		if _nightVendorCache.part.Parent and _nightVendorCache.prompt.Parent then
			return _nightVendorCache.part, _nightVendorCache.prompt
		end
	end
	if not Fn.isNightActive() then
		return nil, nil
	end
	local rawPrompt = typeof(Mod.NightMarketConfig) == "table" and safeGet(Mod.NightMarketConfig, "PROMPT_NAME")
	local promptName = if typeof(rawPrompt) == "string" and rawPrompt ~= "" then rawPrompt else "VendorPrompt"
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("ProximityPrompt") and obj.Name == promptName then
			local parent = obj.Parent
			if parent and parent:IsA("BasePart") then
				_nightVendorCache = { part = parent, prompt = obj, at = os.clock() }
				return parent, obj
			elseif parent and parent:IsA("Model") then
				local root = parent.PrimaryPart or parent:FindFirstChild("HumanoidRootPart") or parent:FindFirstChildWhichIsA("BasePart")
				if root then
					_nightVendorCache = { part = root, prompt = obj, at = os.clock() }
					return root, obj
				end
			end
		end
	end
	return nil, nil
end

function Fn.isNightVendorActive()
	return Fn.isNightActive() and State.autoNightVendorEnabled and not State.vendorNightDone
end

function Fn.fireEquipBestPets()
	local animalsCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "Animals")
	local equipBestDef = typeof(animalsCfg) == "table" and safeGet(animalsCfg, "EquipBestAnimals")
	local remoteName = (typeof(equipBestDef) == "table" and safeGet(equipBestDef, "Name")) or "EquipBestAnimals"
	Fn.fireRemoteByName(remoteName)
end

local OpenedChristmasRefs = setmetatable({}, { __mode = "k" })
local HookedSantaFolders = setmetatable({}, { __mode = "k" })
local SantaWatcherStarted = false
local SantaWakeSignal = false

function Fn.getSantaGiftsFolder()
	local rawFolder = typeof(Mod.SantaConfig) == "table" and safeGet(Mod.SantaConfig, "FOLDER")
	local folderName = if typeof(rawFolder) == "string" and rawFolder ~= "" then rawFolder else "SantaGifts"
	return Workspace:FindFirstChild(folderName)
end

function Fn.isSantaGiftOpened(part)
	if not part or not part.Parent then
		return true
	end
	if OpenedChristmasRefs[part] then
		return true
	end
	local giftId = part:GetAttribute("GiftId")
	if giftId ~= nil and LocalPlayer:GetAttribute("SantaGiftOpened_" .. tostring(giftId)) ~= nil then
		OpenedChristmasRefs[part] = true
		return true
	end
	return false
end

function Fn.getSantaGiftLandTime(part)
	local dropAt = part:GetAttribute("DropAt")
	local fallTime = part:GetAttribute("FallTime")
	if typeof(dropAt) == "number" and typeof(fallTime) == "number" then
		return dropAt + fallTime
	end
	return 0
end

function Fn.findChristmasWorldTargets(sessionSkipped)
	local targets = {}
	local santaFolder = Fn.getSantaGiftsFolder()
	if not santaFolder then
		return targets
	end

	local rawLifetime = typeof(Mod.SantaConfig) == "table" and safeGet(Mod.SantaConfig, "LIFETIME")
	local lifetime = if typeof(rawLifetime) == "number" then rawLifetime else 45
	local now = Workspace:GetServerTimeNow()

	for _, child in ipairs(santaFolder:GetChildren()) do
		if child:IsA("BasePart") and (not sessionSkipped or not sessionSkipped[child]) and not Fn.isSantaGiftOpened(child) then
			local landTime = Fn.getSantaGiftLandTime(child)
			if landTime == 0 or now < landTime + lifetime + 2 then
				local prompt = child:FindFirstChildOfClass("ProximityPrompt") or child:FindFirstChildWhichIsA("ProximityPrompt", true)
				table.insert(targets, {
					part = child,
					prompt = prompt,
					landTime = landTime,
				})
			end
		end
	end

	return targets
end

function Fn.walkToSantaTarget(targetPart, stopRange, maxTime)
	local deadline = os.clock() + (maxTime or 25)
	local lastCheckTime = os.clock()
	local lastPos = nil
	local strafeSign = 1

	while os.clock() < deadline do
		if not isAlive() or not State.autoPresentEnabled then
			break
		end
		if not targetPart or not targetPart.Parent or Fn.isSantaGiftOpened(targetPart) then
			break
		end

		local character = LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not (root and humanoid and humanoid.Health > 0) then
			break
		end

		local goal = targetPart.Position
		local flatDelta = (goal - root.Position) * Vector3.new(1, 0, 1)
		local dist = flatDelta.Magnitude

		if dist <= stopRange then
			humanoid:MoveTo(root.Position)
			return true
		end

		if not lastPos then
			lastPos = root.Position
		end

		if os.clock() - lastCheckTime >= 0.65 then
			local moved = ((root.Position - lastPos) * Vector3.new(1, 0, 1)).Magnitude
			lastPos = root.Position
			lastCheckTime = os.clock()
			if moved < 1.2 then
				humanoid.Jump = true
				local side = Vector3.new(-flatDelta.Z, 0, flatDelta.X)
				if side.Magnitude > 0.01 then
					side = side.Unit * (4 * strafeSign)
					strafeSign = -strafeSign
					humanoid:MoveTo(root.Position + side)
					task.wait(0.18)
				end
			end
		end

		humanoid:MoveTo(goal)
		Fn.updateStatusReadout("Auto Present")
		task.wait(0.1)
	end

	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid then
		humanoid:MoveTo(root.Position)
	end
	return false
end

function Fn.triggerSantaPrompt(part, prompt, attempt)
	if not part or not part.Parent or Fn.isSantaGiftOpened(part) then
		return false
	end
	if not prompt or not prompt.Parent then
		prompt = part:FindFirstChildOfClass("ProximityPrompt") or part:FindFirstChildWhichIsA("ProximityPrompt", true)
	end
	if not prompt or not prompt.Parent then
		return false
	end

	local rawHold = typeof(Mod.SantaConfig) == "table" and safeGet(Mod.SantaConfig, "HOLD_DURATION")
	local holdDur = if typeof(rawHold) == "number" then rawHold else (prompt.HoldDuration or 0.4)

	pcall(function()
		prompt.Enabled = true
		prompt.RequiresLineOfSight = false
	end)

	if attempt == 1 and typeof(fireproximityprompt) == "function" then
		pcall(fireproximityprompt, prompt)
		task.wait(0.15)
		if Fn.isSantaGiftOpened(part) then
			return true
		end
	end

	pcall(function()
		prompt:InputHoldBegin()
	end)
	task.wait(holdDur + 0.16)
	pcall(function()
		prompt:InputHoldEnd()
	end)

	return true
end

function Fn.collectChristmasWorldTargets()
	if State.christmasBusy then
		return 0
	end
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and humanoid and humanoid.Health > 0) then
		return 0
	end

	local sessionSkipped = {}
	if #Fn.findChristmasWorldTargets(sessionSkipped) == 0 then
		return 0
	end

	State.christmasBusy = true
	local collected = 0

	pcall(function()
		if OnPullUpBar and OnPullUpBar.Value and Mod.StopTraining then
			Mod.StopTraining:FireServer()
			task.wait(0.45)
		end

		local rawActDist = typeof(Mod.SantaConfig) == "table" and safeGet(Mod.SantaConfig, "ACTIVATION_DISTANCE")
		local actDist = if typeof(rawActDist) == "number" then rawActDist else 11
		local stopRange = math.max(4.5, actDist - 4.5)

		while isAlive() and State.autoPresentEnabled do
			character = LocalPlayer.Character
			root = character and character:FindFirstChild("HumanoidRootPart")
			if not root then
				break
			end

			local targets = Fn.findChristmasWorldTargets(sessionSkipped)
			if #targets == 0 then
				break
			end

			local now = Workspace:GetServerTimeNow()
			table.sort(targets, function(a, b)
				local aReady = now >= a.landTime
				local bReady = now >= b.landTime
				if aReady ~= bReady then
					return aReady
				end
				return (root.Position - a.part.Position).Magnitude < (root.Position - b.part.Position).Magnitude
			end)

			local target = targets[1]
			local dist = ((root.Position - target.part.Position) * Vector3.new(1, 0, 1)).Magnitude

			if dist > stopRange then
				local walkMax = math.clamp(dist / 10 + 12, 14, 45)
				Fn.walkToSantaTarget(target.part, stopRange, walkMax)
			end

			if not isAlive() or not State.autoPresentEnabled then
				break
			end
			if not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
				continue
			end

			local waitUntil = target.landTime + 0.15
			while isAlive() and State.autoPresentEnabled and target.part.Parent and not Fn.isSantaGiftOpened(target.part) do
				local remFall = waitUntil - Workspace:GetServerTimeNow()
				if remFall <= 0 then
					break
				end
				task.wait(math.min(0.2, remFall))
			end

			character = LocalPlayer.Character
			root = character and character:FindFirstChild("HumanoidRootPart")
			if not root or not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
				continue
			end

			if (root.Position - target.part.Position).Magnitude <= actDist + 2.0 then
				for attempt = 1, 3 do
					if not isAlive() or not State.autoPresentEnabled or not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
						break
					end
					Fn.triggerSantaPrompt(target.part, target.prompt, attempt)
					task.wait(0.2)
					if Fn.isSantaGiftOpened(target.part) then
						break
					end
				end

				if Fn.isSantaGiftOpened(target.part) then
					collected += 1
				else
					sessionSkipped[target.part] = true
				end
			else
				sessionSkipped[target.part] = true
			end
		end
	end)

	State.christmasBusy = false
	return collected
end

function Fn.bindSantaFolder(folder)
	if not folder or HookedSantaFolders[folder] then
		return
	end
	HookedSantaFolders[folder] = true
	trackConnection(folder.ChildAdded, function()
		SantaWakeSignal = true
	end)
end

function Fn.startSantaWatcher()
	local folder = Fn.getSantaGiftsFolder()
	if folder then
		Fn.bindSantaFolder(folder)
	end
	if SantaWatcherStarted then
		return
	end
	SantaWatcherStarted = true

	trackConnection(Workspace.ChildAdded, function(child)
		local rawFolder = typeof(Mod.SantaConfig) == "table" and safeGet(Mod.SantaConfig, "FOLDER")
		local folderName = if typeof(rawFolder) == "string" and rawFolder ~= "" then rawFolder else "SantaGifts"
		if child.Name == folderName then
			Fn.bindSantaFolder(child)
			SantaWakeSignal = true
		end
	end)

	task.spawn(function()
		while isAlive() do
			pcall(function()
				local f = Fn.getSantaGiftsFolder()
				if f then
					Fn.bindSantaFolder(f)
				end
				if State.autoPresentEnabled and not State.christmasBusy and isAlive() then
					if SantaWakeSignal or #Fn.findChristmasWorldTargets() > 0 then
						SantaWakeSignal = false
						Fn.collectChristmasWorldTargets()
					end
				end
			end)
			task.wait(0.45)
		end
		SantaWatcherStarted = false
	end)
end

local ActiveUlanDrops = {}
local HookedUlanRemotes = {}
local ULAN_TIER_PRIORITY = {
	Bahaghari = 1,
	Regalo = 2,
	Ginto = 3,
	Pilak = 4,
	Balut = 5,
}

local function getUlanConfigValues()
	local cfg = Mod.UlanNgBalutConfig
	local rawPickup = typeof(cfg) == "table" and safeGet(cfg, "PICKUP_RADIUS")
	local rawLife = typeof(cfg) == "table" and safeGet(cfg, "LIFETIME")
	local pickupRadius = if typeof(rawPickup) == "number" then rawPickup else 7
	local lifetime = if typeof(rawLife) == "number" then rawLife else 16
	return pickupRadius, lifetime
end

local function registerUlanDrop(id, pos, tierId, landsAt)
	if id == nil or typeof(pos) ~= "Vector3" then
		return
	end
	local _, lifetime = getUlanConfigValues()
	local now = Workspace:GetServerTimeNow()
	local landTs = if typeof(landsAt) == "number" then landsAt else now
	local goneTs = landTs + lifetime
	if now >= goneTs then
		return
	end

	local key = tostring(id)
	local existing = ActiveUlanDrops[key]
	if existing then
		existing.pos = pos
		existing.tierId = tierId or existing.tierId
		existing.landsAt = landTs
		existing.goneAt = goneTs
	else
		ActiveUlanDrops[key] = {
			rawId = id,
			pos = pos,
			tierId = tostring(tierId or "Balut"),
			landsAt = landTs,
			goneAt = goneTs,
			lastAsk = 0,
			askCount = 0,
		}
	end
end

local function removeUlanDropById(id)
	if id ~= nil then
		ActiveUlanDrops[tostring(id)] = nil
	end
end

local function isUlanEventRunning()
	local activeEvents = ReplicatedStorage:FindFirstChild("ActiveEvents")
	return activeEvents ~= nil and activeEvents:FindFirstChild("UlanNgBalut") ~= nil
end

local function discoverUlanRemotes()
	return cacheGet("ulanRemotes", 15.0, function()
		local info = {
			catch = "UlanCatch",
			getDrops = "UlanGetDrops",
			drop = "UlanDrop",
			caught = "UlanCaught",
		}
		local def = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "UlanNgBalut")
		if typeof(def) == "table" then
			local cDef = safeGet(def, "Catch")
			local gDef = safeGet(def, "GetDrops")
			local dDef = safeGet(def, "Drop")
			local rDef = safeGet(def, "Caught")
			if typeof(cDef) == "table" and typeof(cDef.Name) == "string" then info.catch = cDef.Name end
			if typeof(gDef) == "table" and typeof(gDef.Name) == "string" then info.getDrops = gDef.Name end
			if typeof(dDef) == "table" and typeof(dDef.Name) == "string" then info.drop = dDef.Name end
			if typeof(rDef) == "table" and typeof(rDef.Name) == "string" then info.caught = rDef.Name end
		end
		return info
	end)
end

function Fn.setupUlanListeners()
	local rem = discoverUlanRemotes()
	local dropEv = NetFolder:FindFirstChild("RE/" .. rem.drop) or NetFolder:FindFirstChild(rem.drop)
	if dropEv and dropEv:IsA("RemoteEvent") and not HookedUlanRemotes[dropEv] then
		HookedUlanRemotes[dropEv] = true
		trackConnection(dropEv.OnClientEvent, function(id, pos, tierId, landsAt)
			registerUlanDrop(id, pos, tierId, landsAt)
		end)
	end

	local caughtEv = NetFolder:FindFirstChild("RE/" .. rem.caught) or NetFolder:FindFirstChild(rem.caught)
	if caughtEv and caughtEv:IsA("RemoteEvent") and not HookedUlanRemotes[caughtEv] then
		HookedUlanRemotes[caughtEv] = true
		trackConnection(caughtEv.OnClientEvent, function(id)
			removeUlanDropById(id)
		end)
	end
end

function Fn.isUlanActive()
	if not State.autoBalutRainEnabled then
		return false
	end
	if isUlanEventRunning() then
		return true
	end
	local now = Workspace:GetServerTimeNow()
	for k, drop in pairs(ActiveUlanDrops) do
		if typeof(drop) ~= "table" or (drop.goneAt and now >= drop.goneAt) then
			ActiveUlanDrops[k] = nil
		else
			return true
		end
	end
	return false
end

function Fn.catchUlanDrops()
	if not State.autoBalutRainEnabled or not isAlive() then
		Fn.stopWalk("BalutRain")
		return 0
	end

	Fn.setupUlanListeners()

	if not isUlanEventRunning() then
		table.clear(ActiveUlanDrops)
		Fn.stopWalk("BalutRain")
		return 0
	end

	local rem = discoverUlanRemotes()
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root) then
		return 0
	end

	if OnPullUpBar.Value and Mod.StopTraining then
		pcall(function()
			Mod.StopTraining:FireServer()
		end)
		task.wait(0.4)
	end

	local now = Workspace:GetServerTimeNow()
	local hasAny = false
	for k, drop in pairs(ActiveUlanDrops) do
		if typeof(drop) ~= "table" or (drop.goneAt and now >= drop.goneAt) then
			ActiveUlanDrops[k] = nil
		else
			hasAny = true
		end
	end

	local pollInterval = if hasAny then 2.0 else 0.75
	if os.clock() - Timers.ulanPoll >= pollInterval then
		Timers.ulanPoll = os.clock()
		local ok, drops = Fn.invokeRemoteByName(rem.getDrops)
		if ok and typeof(drops) == "table" then
			local validKeys = {}
			for _, tuple in ipairs(drops) do
				if typeof(tuple) == "table" and tuple[1] ~= nil and typeof(tuple[2]) == "Vector3" then
					validKeys[tostring(tuple[1])] = true
					registerUlanDrop(tuple[1], tuple[2], tuple[3], tuple[4])
				end
			end
			for k in pairs(ActiveUlanDrops) do
				if not validKeys[k] then
					ActiveUlanDrops[k] = nil
				end
			end
		end
	end

	local pickupRadius = getUlanConfigValues()
	local rawServerRad = typeof(Mod.UlanNgBalutConfig) == "table" and safeGet(Mod.UlanNgBalutConfig, "SERVER_RADIUS")
	local serverRadius = if typeof(rawServerRad) == "number" then rawServerRad else 18
	local catchRadius = math.max(pickupRadius, serverRadius - 2)

	now = Workspace:GetServerTimeNow()
	local clk = os.clock()
	local caught = 0
	local bestDrop = nil
	local bestScore = math.huge

	for k, drop in pairs(ActiveUlanDrops) do
		if now >= drop.goneAt then
			ActiveUlanDrops[k] = nil
			continue
		end

		local flatDist = ((root.Position - drop.pos) * Vector3.new(1, 0, 1)).Magnitude
		local yDiff = math.abs(root.Position.Y - drop.pos.Y)
		local priority = ULAN_TIER_PRIORITY[tostring(drop.tierId)] or 5
		local score = flatDist + (priority * 8)

		if score < bestScore then
			bestScore = score
			bestDrop = drop
		end

		if now >= (drop.landsAt - 0.1) and flatDist <= catchRadius and yDiff < 16 then
			if clk - (drop.lastAsk or 0) >= 0.25 then
				drop.lastAsk = clk
				drop.askCount = (drop.askCount or 0) + 1
				Fn.invokeRemoteByName(rem.catch, drop.rawId)
				caught += 1
				if drop.askCount >= 4 then
					ActiveUlanDrops[k] = nil
				end
			end
		end
	end

	if bestDrop and typeof(bestDrop.pos) == "Vector3" then
		Fn.updateStatusReadout("Balut Rain")
		local stopDist = math.max(2.5, pickupRadius * 0.65)
		local flatDist = ((root.Position - bestDrop.pos) * Vector3.new(1, 0, 1)).Magnitude
		if flatDist > stopDist then
			Fn.stepWalkTo(Vector3.new(bestDrop.pos.X, root.Position.Y, bestDrop.pos.Z), stopDist, "BalutRain", 90)
		else
			Fn.stopWalk("BalutRain")
		end
	else
		Fn.stopWalk("BalutRain")
	end

	return caught
end

function Fn.claimAfkPlaytimeRewards()
	local rawPing = typeof(Mod.AFKConfig) == "table" and safeGet(Mod.AFKConfig, "PING_INTERVAL_SECONDS")
	local pingInterval = if typeof(rawPing) == "number" then rawPing else 10
	if os.clock() - Timers.afkPing >= pingInterval then
		Timers.afkPing = os.clock()
		local afkCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "AFK")
		local activeDef = typeof(afkCfg) == "table" and safeGet(afkCfg, "Active")
		local pingName = (typeof(activeDef) == "table" and safeGet(activeDef, "Name")) or "PlayerActive"
		Fn.fireRemoteByName(pingName)
	end

	if os.clock() - Timers.afkClaim >= 6 then
		Timers.afkClaim = os.clock()
		local statusOk, status = Fn.invokeRemoteByName("GetPlaytimeRewardsStatus")
		if statusOk and typeof(status) == "table" and typeof(status.StartedAt) == "number" then
			local claimedSet = {}
			if typeof(status.ClaimedTiers) == "table" then
				for _, tierIdx in ipairs(status.ClaimedTiers) do
					if typeof(tierIdx) == "number" then
						claimedSet[tierIdx] = true
					end
				end
			end
			local elapsed = if typeof(status.ElapsedSeconds) == "number"
				then status.ElapsedSeconds
				else math.max(0, Workspace:GetServerTimeNow() - status.StartedAt)
			local tiers = (typeof(Mod.PlaytimeRewardsConfig) == "table" and safeGet(Mod.PlaytimeRewardsConfig, "Tiers")) or {}
			if typeof(tiers) == "table" then
				for tierIdx, tierDef in pairs(tiers) do
					if not isAlive() or not State.fullAfkEnabled then
						break
					end
					local idx = if typeof(tierIdx) == "number" then tierIdx else tonumber(tierIdx)
					if not idx or claimedSet[idx] then
						continue
					end
					local mins = typeof(tierDef) == "table" and safeGet(tierDef, "Minutes")
					local needSec = if typeof(mins) == "number" then (mins * 60) else math.huge
					if elapsed >= needSec then
						local claimOk, claimRes = Fn.invokeRemoteByName("ClaimPlaytimeReward", idx)
						if claimOk and claimRes ~= false then
							task.wait(0.3)
						end
					end
				end
			end
		end
	end
end

local installedHooks = {}
function Fn.installGameHooks()
	local waitForPressFn = typeof(Mod.ThrowInput) == "table" and safeGetFn(Mod.ThrowInput, "WaitForPress")
	if waitForPressFn and not installedHooks.ThrowInput then
		Mod.origWaitForPress = waitForPressFn
		local hooked = writeHookField(Mod.ThrowInput, "WaitForPress", function(...)
			if isAlive() and Fn.isThrowWorkActive() and not Fn.hasActivePriorityOverride() then
				local character = LocalPlayer.Character
				local heldTool = character and character:FindFirstChildWhichIsA("Tool")
				if heldTool and Fn.isBalutTool(heldTool) and not Fn.isBalutToolAllowed(heldTool) then
					Fn.enforceAllowedEquippedBalut(character)
					task.wait(0.05)
					heldTool = character and character:FindFirstChildWhichIsA("Tool")
					if heldTool and Fn.isBalutTool(heldTool) and not Fn.isBalutToolAllowed(heldTool) then
						return Mod.origWaitForPress(...)
					end
				end
				if State.skipThrowEnabled then
					task.wait()
					return true
				end
				local phase = Fn.getThrowPhase()
				if phase ~= "Idle" or (heldTool and Fn.isBalutToolAllowed(heldTool)) then
					task.wait(0.04)
					return true
				end
			end
			return Mod.origWaitForPress(...)
		end)
		if hooked then
			installedHooks.ThrowInput = true
		end
	end

	if typeof(Mod.SkipSetting) == "table" and not installedHooks.SkipSetting then
		Mod.origSkipIsEnabled = safeGetFn(Mod.SkipSetting, "IsEnabled")
		Mod.origSkipPressed = safeGetFn(Mod.SkipSetting, "Pressed")
		Mod.origSkipScale = safeGetFn(Mod.SkipSetting, "Scale")
		if State.savedSkipSetting == nil and typeof(Mod.origSkipIsEnabled) == "function" then
			local okSaved, valSaved = pcall(Mod.origSkipIsEnabled)
			if okSaved and typeof(valSaved) == "boolean" then
				State.savedSkipSetting = valSaved
			end
		end
		local okAny = false
		if typeof(Mod.origSkipIsEnabled) == "function" then
			if writeHookField(Mod.SkipSetting, "IsEnabled", function()
				if isAlive() and State.skipThrowEnabled then
					return true
				end
				return Mod.origSkipIsEnabled()
			end) then
				okAny = true
			end
		end
		if writeHookField(Mod.SkipSetting, "Pressed", function()
			if isAlive() and State.skipThrowEnabled then
				return true
			end
			if typeof(Mod.origSkipPressed) == "function" then
				return Mod.origSkipPressed()
			end
			return false
		end) then
			okAny = true
		end
		if writeHookField(Mod.SkipSetting, "Scale", function()
			if isAlive() and State.skipThrowEnabled then
				return 100
			end
			if typeof(Mod.origSkipScale) == "function" then
				return Mod.origSkipScale()
			end
			return 1
		end) then
			okAny = true
		end
		if okAny then
			installedHooks.SkipSetting = true
		end
	end

	if typeof(Mod.CircleTransition) == "table" and not installedHooks.CircleTransition then
		local okAny = false
		local playFn = safeGetFn(Mod.CircleTransition, "Play")
		if playFn then
			Mod.origCirclePlay = playFn
			if writeHookField(Mod.CircleTransition, "Play", function(...)
				if isAlive() and State.skipThrowEnabled then
					return runSkipCallbacks(...)
				end
				return Mod.origCirclePlay(...)
			end) then
				okAny = true
			end
		end
		local playThroughFn = safeGetFn(Mod.CircleTransition, "PlayThrough")
		if playThroughFn then
			Mod.origCirclePlayThrough = playThroughFn
			if writeHookField(Mod.CircleTransition, "PlayThrough", function(...)
				if isAlive() and State.skipThrowEnabled then
					return runSkipCallbacks(...)
				end
				return Mod.origCirclePlayThrough(...)
			end) then
				okAny = true
			end
		end
		if okAny then
			installedHooks.CircleTransition = true
		end
	end

	local blackBarsShowFn = typeof(Mod.BlackBars) == "table" and safeGetFn(Mod.BlackBars, "Show")
	if blackBarsShowFn and not installedHooks.BlackBars then
		Mod.origBlackBarsShow = blackBarsShowFn
		if writeHookField(Mod.BlackBars, "Show", function(...)
			if isAlive() and State.skipThrowEnabled then
				local hideFn = safeGetFn(Mod.BlackBars, "Hide")
				if hideFn then
					pcall(hideFn)
				end
				return
			end
			return Mod.origBlackBarsShow(...)
		end) then
			installedHooks.BlackBars = true
		end
	end

	local sectionAtFn = typeof(Mod.ThrowTimingBar) == "table" and safeGetFn(Mod.ThrowTimingBar, "SectionAt")
	if sectionAtFn and not installedHooks.ThrowTimingBar then
		Mod.origSectionAt = sectionAtFn
		if writeHookField(Mod.ThrowTimingBar, "SectionAt", function(progress)
			if isAlive() and Fn.isThrowWorkActive() and not Fn.hasActivePriorityOverride() then
				return Data.PERFECT_SECTION
			end
			return Mod.origSectionAt(progress)
		end) then
			installedHooks.ThrowTimingBar = true
		end
	end

	local revealWaitFn = typeof(Mod.ThrowRevealChoices) == "table" and safeGetFn(Mod.ThrowRevealChoices, "Wait")
	if revealWaitFn and not installedHooks.ThrowRevealChoices then
		Mod.origRevealWait = revealWaitFn
		local okWait = writeHookField(Mod.ThrowRevealChoices, "Wait", function(canThrowAgain)
			if isAlive() and (Fn.isThrowWorkActive() or State.autoGoBackEnabled) then
				if not State.skipThrowEnabled then
					task.wait(0.08)
				else
					task.wait()
				end
				if Fn.isThrowWorkActive()
					and not Fn.hasActivePriorityOverride()
					and (not State.fullAfkEnabled or State.afkPhaseEnd > os.clock())
					and canThrowAgain ~= false
					and Fn.pickBestBalutTool() ~= nil then
					Timers.lastAgainAt = os.clock()
					Timers.onPadIdleSince = 0
					Timers.rearmStartedAt = 0
					ThrowMeta.rearmPhase = "idle"
					State.rearmingThrowPad = false
					return "again"
				end
				if State.autoGoBackEnabled or Fn.isThrowWorkActive() then
					return "back"
				end
			end
			return Mod.origRevealWait(canThrowAgain)
		end)

		local nextFoodFn = safeGetFn(Mod.ThrowRevealChoices, "NextFood")
		if nextFoodFn then
			Mod.origNextFood = nextFoodFn
			writeHookField(Mod.ThrowRevealChoices, "NextFood", function(currentFoodName)
				if isAlive() and Fn.isThrowWorkActive() and not Fn.hasActivePriorityOverride() and (not State.fullAfkEnabled or State.afkPhaseEnd > os.clock()) then
					local bestTool, bestInfo = Fn.pickBestBalutTool()
					if bestTool and bestInfo then
						return bestInfo.name
					end
					return nil
				end
				return Mod.origNextFood(currentFoodName)
			end)
		end

		if okWait then
			installedHooks.ThrowRevealChoices = true
		end
	end
end

	if typeof(Mod.SkipSetting) == "table" and not installedHooks.SkipSetting then
		installedHooks.SkipSetting = true
		Mod.origSkipIsEnabled = Mod.SkipSetting.IsEnabled
		Mod.origSkipPressed = Mod.SkipSetting.Pressed
		Mod.origSkipScale = Mod.SkipSetting.Scale
		if typeof(Mod.SkipSetting.IsEnabled) == "function" then
			Mod.SkipSetting.IsEnabled = function()
				if isAlive() and State.skipThrowEnabled then
					return true
				end
				return Mod.origSkipIsEnabled()
			end
		end
		Mod.SkipSetting.Pressed = function()
			if isAlive() and State.skipThrowEnabled then
				return true
			end
			if typeof(Mod.origSkipPressed) == "function" then
				return Mod.origSkipPressed()
			end
			return false
		end
		Mod.SkipSetting.Scale = function()
			if isAlive() and State.skipThrowEnabled then
				return 50
			end
			if typeof(Mod.origSkipScale) == "function" then
				return Mod.origSkipScale()
			end
			return 1
		end
	end

	if typeof(Mod.CircleTransition) == "table" and not installedHooks.CircleTransition then
		installedHooks.CircleTransition = true
		if typeof(Mod.CircleTransition.Play) == "function" then
			Mod.origCirclePlay = Mod.CircleTransition.Play
			Mod.CircleTransition.Play = function(...)
				if isAlive() and State.skipThrowEnabled then
					return
				end
				return Mod.origCirclePlay(...)
			end
		end
		if typeof(Mod.CircleTransition.PlayThrough) == "function" then
			Mod.origCirclePlayThrough = Mod.CircleTransition.PlayThrough
			Mod.CircleTransition.PlayThrough = function(...)
				if isAlive() and State.skipThrowEnabled then
					return
				end
				return Mod.origCirclePlayThrough(...)
			end
		end
	end

	if typeof(Mod.BlackBars) == "table" and typeof(Mod.BlackBars.Show) == "function" and not installedHooks.BlackBars then
		installedHooks.BlackBars = true
		Mod.origBlackBarsShow = Mod.BlackBars.Show
		Mod.BlackBars.Show = function(...)
			if isAlive() and State.skipThrowEnabled then
				if typeof(Mod.BlackBars.Hide) == "function" then
					pcall(Mod.BlackBars.Hide)
				end
				return
			end
			return Mod.origBlackBarsShow(...)
		end
	end

	if typeof(Mod.ThrowTimingBar) == "table" and typeof(Mod.ThrowTimingBar.SectionAt) == "function" and not installedHooks.ThrowTimingBar then
		installedHooks.ThrowTimingBar = true
		Mod.origSectionAt = Mod.ThrowTimingBar.SectionAt
		Mod.ThrowTimingBar.SectionAt = function(progress)
			if isAlive() and Fn.isThrowWorkActive() then
				return Data.PERFECT_SECTION
			end
			return Mod.origSectionAt(progress)
		end
	end

	if typeof(Mod.ThrowRevealChoices) == "table" and typeof(Mod.ThrowRevealChoices.Wait) == "function" and not installedHooks.ThrowRevealChoices then
		installedHooks.ThrowRevealChoices = true
		Mod.origRevealWait = Mod.ThrowRevealChoices.Wait
		Mod.ThrowRevealChoices.Wait = function(canThrowAgain)
			if isAlive() and (Fn.isThrowWorkActive() or State.autoGoBackEnabled or State.skipThrowEnabled) then
				if not State.skipThrowEnabled then
					task.wait(0.12)
				end
				local nextTool = Fn.pickBestBalutTool()
				if Fn.isThrowWorkActive() and nextTool ~= nil and canThrowAgain ~= false then
					Timers.lastAgainAt = os.clock()
					Timers.onPadIdleSince = 0
					State.rearmingThrowPad = false
					return "again"
				end
				if State.autoGoBackEnabled then
					return "back"
				end
			end
			return Mod.origRevealWait(canThrowAgain)
		end

		if typeof(Mod.ThrowRevealChoices.NextFood) == "function" then
			Mod.origNextFood = Mod.ThrowRevealChoices.NextFood
			Mod.ThrowRevealChoices.NextFood = function(currentFoodName)
				if isAlive() and Fn.isThrowWorkActive() then
					local bestTool, bestInfo = Fn.pickBestBalutTool()
					if bestTool and bestInfo then
						return bestInfo.name
					end
					return nil
				end
				return Mod.origNextFood(currentFoodName)
			end
		end
	end
end

function Fn.resetConfigToDefaults()
	State.resetConfigConfirming = false
	State.resetConfigToken += 1

	pcall(function()
		if UI.controls.resetConfigButton and typeof(UI.controls.resetConfigButton.Set) == "function" then
			UI.controls.resetConfigButton:Set("Reset Config")
		end
	end)

	if typeof(isfile) == "function" then
		for _, ext in ipairs({ ".rfld", ".json", "" }) do
			local path = CONFIG_FOLDER .. "/" .. CONFIG_FILE .. ext
			local existsOk, exists = pcall(isfile, path)
			if existsOk and exists then
				if typeof(delfile) == "function" then
					pcall(delfile, path)
				elseif typeof(writefile) == "function" then
					pcall(writefile, path, "{}")
				end
			end
		end
	end

	State.fullAfkEnabled = false
	State.afkPhase = "Idle"
	State.afkPhaseEnd = 0
	State.afkBenchSeconds = 45
	State.afkBuySeconds = 20
	State.afkThrowSeconds = 30
	State.antiAfkEnabled = true
	State.autoEquipPetsEnabled = false
	State.autoThrowEnabled = false
	State.dayMaxRarity = "Common"
	State.nightUseBestBalut = true
	State.autoGoBackEnabled = true
	State.skipThrowEnabled = false
	State.autoBenchEnabled = false
	State.autoBuyBalutsEnabled = false
	State.buyMinRarity = "Rare"
	State.autoNightVendorEnabled = false
	State.vendorMinRarity = "Rare"
	State.vendorBusy = false
	Fn.resetVendorSession("")
	State.autoPresentEnabled = false
	State.christmasBusy = false
	State.autoBalutRainEnabled = false
	State.rearmingThrowPad = false

	Fn.clearNav()
	Fn.syncSkipSetting()

	local controlDefaults = {
		{ ctrl = UI.controls.fullAfkToggle, val = false },
		{ ctrl = UI.controls.afkBenchSecondsSlider, val = 45 },
		{ ctrl = UI.controls.afkBuySecondsSlider, val = 20 },
		{ ctrl = UI.controls.afkThrowSecondsSlider, val = 30 },
		{ ctrl = UI.controls.autoEquipPetsToggle, val = false },
		{ ctrl = UI.controls.autoThrowToggle, val = false },
		{ ctrl = UI.controls.nightBestBalutToggle, val = true },
		{ ctrl = UI.controls.autoGoBackToggle, val = true },
		{ ctrl = UI.controls.skipThrowToggle, val = false },
		{ ctrl = UI.controls.autoBenchToggle, val = false },
		{ ctrl = UI.controls.autoBuyBalutsToggle, val = false },
		{ ctrl = UI.controls.autoNightVendorToggle, val = false },
		{ ctrl = UI.controls.autoPresentToggle, val = false },
		{ ctrl = UI.controls.autoBalutRainToggle, val = false },
		{ ctrl = UI.controls.antiAfkToggle, val = true },
	}

	for _, item in ipairs(controlDefaults) do
		if item.ctrl and typeof(item.ctrl.Set) == "function" then
			pcall(function()
				item.ctrl:Set(item.val)
			end)
		end
	end

	local dropdownDefaults = {
		{ dd = UI.dropdowns.dayMaxRarity, val = { "Common" } },
		{ dd = UI.dropdowns.buyMinRarity, val = { "Rare" } },
		{ dd = UI.dropdowns.vendorMinRarity, val = { "Rare" } },
	}

	for _, item in ipairs(dropdownDefaults) do
		if item.dd and typeof(item.dd.Set) == "function" then
			pcall(function()
				item.dd:Set(item.val)
			end)
		end
	end

	pcall(function()
		Rayfield:SaveConfiguration()
	end)

	Fn.updateStatusReadout("Idle")
	notify("Config Reset", "All settings and saved configuration have been restored to defaults.", 3)
end

function Fn.handleResetConfigClick()
	if not State.resetConfigConfirming then
		State.resetConfigConfirming = true
		State.resetConfigToken += 1
		local myToken = State.resetConfigToken

		pcall(function()
			if UI.controls.resetConfigButton and typeof(UI.controls.resetConfigButton.Set) == "function" then
				UI.controls.resetConfigButton:Set("WARNING: Click Again to Confirm Reset")
			end
		end)

		notify("Warning: Reset Config", "This will wipe all saved settings and restore defaults. Click the button again within 8 seconds to confirm.", 6)

		task.delay(8, function()
			if isAlive() and State.resetConfigConfirming and State.resetConfigToken == myToken then
				State.resetConfigConfirming = false
				pcall(function()
					if UI.controls.resetConfigButton and typeof(UI.controls.resetConfigButton.Set) == "function" then
						UI.controls.resetConfigButton:Set("Reset Config")
					end
				end)
			end
		end)
		return
	end

	Fn.resetConfigToDefaults()
end

local function syncGameData()
	local dynRequire = require
	local configsFolder = SharedFolder:FindFirstChild("Configs")
	local packagesFolder = SharedFolder:FindFirstChild("Packages")

	if packagesFolder then
		local netMod = packagesFolder:FindFirstChild("Net")
		if netMod and netMod:IsA("ModuleScript") then
			local ok, res = pcall(dynRequire, netMod)
			if ok and res ~= nil then
				Mod.NetModule = res
			end
		end
	end

	if configsFolder then
		local priorityTargets = {
			{ key = "RemoteConfig", name = "RemoteConfig" },
			{ key = "FoodConfig", name = "FoodConfig" },
			{ key = "FoodRollConfig", name = "FoodRollConfig" },
			{ key = "NightMarketConfig", name = "NightMarketConfig" },
			{ key = "InventoryConfig", name = "InventoryConfig" },
			{ key = "ThrowConfig", name = "ThrowConfig" },
		}

		for _, item in ipairs(priorityTargets) do
			local inst = configsFolder:FindFirstChild(item.name, true)
			if inst and inst:IsA("ModuleScript") then
				local ok, res = pcall(dynRequire, inst)
				if ok and typeof(res) == "table" then
					Mod[item.key] = res
					pcall(parseConfigTable, item.name, res)
				end
			end
		end

		for _, child in ipairs(configsFolder:GetDescendants()) do
			if child:IsA("ModuleScript") then
				local cl = string.lower(child.Name)
				if (cl:find("food") or cl:find("balut") or cl:find("seed")) and not cl:find("roll") and Mod[child.Name] == nil then
					local ok, res = pcall(dynRequire, child)
					if ok and typeof(res) == "table" then
						Mod[child.Name] = res
						pcall(parseConfigTable, child.Name, res)
					end
				end
			end
		end

		local eventsFolder = configsFolder:FindFirstChild("Events")
		if eventsFolder then
			for _, evName in ipairs({ "SantaConfig", "UlanNgBalutConfig" }) do
				local evMod = eventsFolder:FindFirstChild(evName)
				if evMod and evMod:IsA("ModuleScript") then
					local ok, res = pcall(dynRequire, evMod)
					if ok and typeof(res) == "table" then
						Mod[evName] = res
						pcall(parseConfigTable, evName, res)
					end
				end
			end
		end

		local asyncTargets = {
			{ key = "AFKConfig", name = "AFKConfig" },
			{ key = "PlaytimeRewardsConfig", name = "PlaytimeRewardsConfig" },
		}

		for _, item in ipairs(asyncTargets) do
			local inst = configsFolder:FindFirstChild(item.name)
			if inst and inst:IsA("ModuleScript") then
				task.spawn(function()
					local ok, res = pcall(dynRequire, inst)
					if ok and typeof(res) == "table" then
						Mod[item.key] = res
						pcall(parseConfigTable, item.name, res)
						refreshDropdownOptions()
						Fn.syncSkipSetting()
					end
				end)
			end
		end
	end

	refreshDropdownOptions()

	task.spawn(function()
		local playerScripts = LocalPlayer:FindFirstChild("PlayerScripts") or LocalPlayer:WaitForChild("PlayerScripts", 5)
		local clientFolder = playerScripts and (playerScripts:FindFirstChild("Client") or playerScripts:WaitForChild("Client", 5))
		if not clientFolder then
			return
		end

		local throwFolder = clientFolder:FindFirstChild("Throw") or clientFolder:WaitForChild("Throw", 5)
		if throwFolder then
			local throwModules = {
				{ key = "ThrowInput", name = "ThrowInput" },
				{ key = "ThrowTimingBar", name = "ThrowTimingBar" },
				{ key = "ThrowRevealChoices", name = "ThrowRevealChoices" },
				{ key = "ThrowState", name = "ThrowState" },
				{ key = "ThrowWorld", name = "ThrowWorld" },
			}
			for _, item in ipairs(throwModules) do
				local m = throwFolder:FindFirstChild(item.name)
				if m and m:IsA("ModuleScript") then
					task.spawn(function()
						local ok, res = pcall(dynRequire, m)
						if ok and res ~= nil then
							Mod[item.key] = res
							Fn.installGameHooks()
						end
					end)
				end
			end
		end

		local effectsFolder = clientFolder:FindFirstChild("UIEffects") or clientFolder:WaitForChild("UIEffects", 5)
		if effectsFolder then
			for _, item in ipairs({
				{ key = "CircleTransition", name = "CircleTransition" },
				{ key = "BlackBars", name = "BlackBars" },
			}) do
				local m = effectsFolder:FindFirstChild(item.name)
				if m and m:IsA("ModuleScript") then
					task.spawn(function()
						local ok, res = pcall(dynRequire, m)
						if ok and typeof(res) == "table" then
							Mod[item.key] = res
							Fn.installGameHooks()
						end
					end)
				end
			end
		end

		local settingsFolder = clientFolder:FindFirstChild("Settings") or clientFolder:WaitForChild("Settings", 5)
		if settingsFolder then
			local skipMod = settingsFolder:FindFirstChild("SkipSetting")
			if skipMod and skipMod:IsA("ModuleScript") then
				task.spawn(function()
					local ok, res = pcall(dynRequire, skipMod)
					if ok and typeof(res) == "table" then
						Mod.SkipSetting = res
						Fn.installGameHooks()
						Fn.syncSkipSetting()
					end
				end)
			end
		end
	end)

	Fn.setupUlanListeners()
	Fn.startSantaWatcher()
end

local function cleanup()
	State.running = false
	State.fullAfkEnabled = false
	State.afkPhaseEnd = 0
	State.autoEquipPetsEnabled = false
	State.autoThrowEnabled = false
	State.autoGoBackEnabled = false
	State.skipThrowEnabled = false
	State.appliedSkipActive = false
	State.autoBenchEnabled = false
	State.autoBuyBalutsEnabled = false
	State.autoNightVendorEnabled = false
	State.vendorBusy = false
	State.autoPresentEnabled = false
	State.christmasBusy = false
	State.autoBalutRainEnabled = false
	State.rearmingThrowPad = false

	Fn.clearNav()
	Fn.applyThrowSkipDurations(false)

	if typeof(Mod.ThrowInput) == "table" and Mod.origWaitForPress then
		Mod.ThrowInput.WaitForPress = Mod.origWaitForPress
	end
	if typeof(Mod.ThrowTimingBar) == "table" and Mod.origSectionAt then
		Mod.ThrowTimingBar.SectionAt = Mod.origSectionAt
	end
	if typeof(Mod.ThrowRevealChoices) == "table" then
		if Mod.origRevealWait then
			Mod.ThrowRevealChoices.Wait = Mod.origRevealWait
		end
		if Mod.origNextFood then
			Mod.ThrowRevealChoices.NextFood = Mod.origNextFood
		end
	end
	if typeof(Mod.CircleTransition) == "table" then
		if Mod.origCirclePlay then
			Mod.CircleTransition.Play = Mod.origCirclePlay
		end
		if Mod.origCirclePlayThrough then
			Mod.CircleTransition.PlayThrough = Mod.origCirclePlayThrough
		end
	end
	if typeof(Mod.BlackBars) == "table" and Mod.origBlackBarsShow then
		Mod.BlackBars.Show = Mod.origBlackBarsShow
	end
	if typeof(Mod.SkipSetting) == "table" then
		if Mod.origSkipIsEnabled then
			Mod.SkipSetting.IsEnabled = Mod.origSkipIsEnabled
		end
		if Mod.origSkipPressed then
			Mod.SkipSetting.Pressed = Mod.origSkipPressed
		end
		if Mod.origSkipScale then
			Mod.SkipSetting.Scale = Mod.origSkipScale
		end
		if typeof(Mod.SkipSetting.SetEnabled) == "function" then
			pcall(function()
				Mod.SkipSetting.SetEnabled(State.savedSkipSetting == true)
			end)
		end
	end

	for _, conn in ipairs(connections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(connections)
	pcall(function()
		Rayfield:Destroy()
	end)
end

if liveState and liveState.onCleanup then
	liveState.onCleanup(cleanup)
end

do
	Tabs.main:CreateSection("Quick Start")

	UI.controls.fullAfkToggle = Tabs.main:CreateToggle({
		Name = "One-Click Full AFK",
		CurrentValue = false,
		Flag = "FullAfkMaster",
		Callback = function(enabled)
			State.fullAfkEnabled = enabled
			State.afkPhase = if enabled then "Bench" else "Idle"
			State.afkPhaseEnd = 0
			if enabled then
				State.antiAfkEnabled = true
				pcall(function()
					if UI.controls.antiAfkToggle and typeof(UI.controls.antiAfkToggle.Set) == "function" then
						UI.controls.antiAfkToggle:Set(true)
					end
				end)
			end
			Fn.updateStatusReadout(if enabled then "Full AFK: Bench" else "Idle")
		end,
	})

	Tabs.main:CreateSection("AFK Timers")

	UI.controls.afkBenchSecondsSlider = Tabs.main:CreateSlider({
		Name = "Bench Seconds",
		Range = { 5, 300 },
		Increment = 5,
		Suffix = " s",
		CurrentValue = 45,
		Flag = "AfkBenchSeconds",
		Callback = function(val)
			State.afkBenchSeconds = val
		end,
	})

	UI.controls.afkBuySecondsSlider = Tabs.main:CreateSlider({
		Name = "Buy Balut Seconds",
		Range = { 5, 300 },
		Increment = 5,
		Suffix = " s",
		CurrentValue = 20,
		Flag = "AfkBuySeconds",
		Callback = function(val)
			State.afkBuySeconds = val
		end,
	})

	UI.controls.afkThrowSecondsSlider = Tabs.main:CreateSlider({
		Name = "Throw Seconds",
		Range = { 5, 300 },
		Increment = 5,
		Suffix = " s",
		CurrentValue = 30,
		Flag = "AfkThrowSeconds",
		Callback = function(val)
			State.afkThrowSeconds = val
		end,
	})

	Tabs.main:CreateSection("Pets")

	UI.controls.autoEquipPetsToggle = Tabs.main:CreateToggle({
		Name = "Auto Equip Pets",
		CurrentValue = false,
		Flag = "AutoEquipPets",
		Callback = function(enabled)
			State.autoEquipPetsEnabled = enabled
			if enabled then
				Timers.equipBest = os.clock()
				Fn.fireEquipBestPets()
			end
		end,
	})

	Tabs.farm:CreateSection("Auto Throw")

	UI.controls.autoThrowToggle = Tabs.farm:CreateToggle({
		Name = "Auto Throw",
		CurrentValue = false,
		Flag = "AutoThrow",
		Callback = function(enabled)
			State.autoThrowEnabled = enabled
			Timers.onPadIdleSince = 0
			Timers.lastAgainAt = 0
			Timers.lastThrowActiveAt = 0
			if enabled then
				Fn.enforceAllowedEquippedBalut()
			end
			Fn.updateStatusReadout(if enabled then "Auto Throw" else "Idle")
		end,
	})

	UI.dropdowns.dayMaxRarity = Tabs.farm:CreateDropdown({
		Name = "Day Max Rarity",
		Options = Data.BALUT_RARITY_ORDER,
		CurrentOption = { "Common" },
		MultipleOptions = false,
		Flag = "DayMaxRarity",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" and selected ~= "" then
				State.dayMaxRarity = selected
				Fn.enforceAllowedEquippedBalut()
				Fn.updateStatusReadout()
			end
		end,
	})

	UI.controls.nightBestBalutToggle = Tabs.farm:CreateToggle({
		Name = "Use Best Balut at Night",
		CurrentValue = true,
		Flag = "NightUseBestBalut",
		Callback = function(enabled)
			State.nightUseBestBalut = enabled
			Fn.enforceAllowedEquippedBalut()
			Fn.updateStatusReadout()
		end,
	})

	UI.controls.autoGoBackToggle = Tabs.farm:CreateToggle({
		Name = "Auto Go Back",
		CurrentValue = true,
		Flag = "AutoGoBack",
		Callback = function(enabled)
			State.autoGoBackEnabled = enabled
		end,
	})

	UI.controls.skipThrowToggle = Tabs.farm:CreateToggle({
		Name = "Instant Skip Animation",
		CurrentValue = false,
		Flag = "TrueSkipAnim",
		Callback = function(enabled)
			State.skipThrowEnabled = enabled
			Fn.syncSkipSetting()
			if enabled then
				Fn.accelerateActiveThrowTracks()
				Fn.triggerThrowGuiAction()
			else
				Fn.restoreIdleThrowCamera()
			end
		end,
	})

	Tabs.farm:CreateSection("Bench")

	UI.controls.autoBenchToggle = Tabs.farm:CreateToggle({
		Name = "Auto Bench",
		CurrentValue = false,
		Flag = "AutoBench",
		Callback = function(enabled)
			State.autoBenchEnabled = enabled
			if enabled then
				Fn.ensureButtonHooked()
				Fn.tryClickX2()
			end
			Fn.updateStatusReadout(if enabled then "Auto Bench" else "Idle")
		end,
	})

	Tabs.shop:CreateSection("Balut Shop")

	UI.controls.autoBuyBalutsToggle = Tabs.shop:CreateToggle({
		Name = "Auto Buy Baluts",
		CurrentValue = false,
		Flag = "AutoBuyBaluts",
		Callback = function(enabled)
			State.autoBuyBalutsEnabled = enabled
			Fn.updateStatusReadout(if enabled then "Auto Buy Baluts" else "Idle")
		end,
	})

	UI.dropdowns.buyMinRarity = Tabs.shop:CreateDropdown({
		Name = "Min Rarity",
		Options = Data.BALUT_RARITY_ORDER,
		CurrentOption = { "Rare" },
		MultipleOptions = false,
		Flag = "BuyMinRarity",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" and selected ~= "" then
				State.buyMinRarity = selected
			end
		end,
	})

	Tabs.shop:CreateSection("Night Vendor")

	UI.controls.autoNightVendorToggle = Tabs.shop:CreateToggle({
		Name = "Auto Night Vendor",
		CurrentValue = false,
		Flag = "AutoNightVendor",
		Callback = function(enabled)
			State.autoNightVendorEnabled = enabled
			if not enabled then
				State.vendorBusy = false
				Fn.stopWalk("NightVendor")
			else
				Fn.resetVendorSession("toggle_" .. tostring(math.floor(os.clock())))
			end
		end,
	})

	UI.dropdowns.vendorMinRarity = Tabs.shop:CreateDropdown({
		Name = "Night Min Rarity",
		Options = Data.BALUT_RARITY_ORDER,
		CurrentOption = { "Rare" },
		MultipleOptions = false,
		Flag = "VendorMinRarity",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" and selected ~= "" then
				State.vendorMinRarity = selected
			end
		end,
	})

	Tabs.events:CreateSection("Active Events")

	UI.controls.autoPresentToggle = Tabs.events:CreateToggle({
		Name = "Auto Present",
		CurrentValue = false,
		Flag = "AutoPresent",
		Callback = function(enabled)
			State.autoPresentEnabled = enabled
			if not enabled then
				State.christmasBusy = false
			end
		end,
	})

	UI.controls.autoBalutRainToggle = Tabs.events:CreateToggle({
		Name = "Auto Balut Rain",
		CurrentValue = false,
		Flag = "AutoBalutRain",
		Callback = function(enabled)
			State.autoBalutRainEnabled = enabled
			if not enabled then
				Fn.stopWalk("BalutRain")
			end
		end,
	})

	Tabs.settings:CreateSection("System")

	UI.controls.antiAfkToggle = Tabs.settings:CreateToggle({
		Name = "Anti-AFK",
		CurrentValue = true,
		Flag = "AntiAfk",
		Callback = function(enabled)
			State.antiAfkEnabled = enabled
		end,
	})

	UI.controls.resetConfigButton = Tabs.settings:CreateButton({
		Name = "Reset Config",
		Callback = function()
			Fn.handleResetConfigClick()
		end,
	})

	Tabs.settings:CreateButton({
		Name = "Destroy UI",
		Callback = cleanup,
	})
end

do
	Fn.setupUlanListeners()
	syncGameData()

	local heartbeatAccum = 0
	trackConnection(RunService.Heartbeat, function(dt)
		if not isAlive() then
			return
		end
		heartbeatAccum += (dt or 0)
		if heartbeatAccum < 0.08 then
			return
		end
		heartbeatAccum = 0

		if not (ThrowMeta.hookedThrowGui and ThrowMeta.hookedThrowGui.Parent and State.hookedThrowChoices and State.hookedThrowChoices.Parent) then
			Fn.ensureThrowGuiHooked()
		end
		if State.skipThrowEnabled then
			Fn.accelerateActiveThrowTracks()
			Fn.triggerThrowGuiAction()
			Fn.restoreIdleThrowCamera()
		end
	end)

	trackConnection(LocalPlayer.Idled, function()
		if isAlive() and State.antiAfkEnabled then
			pcall(function()
				VirtualUser:CaptureController()
				VirtualUser:ClickButton2(Vector2.new())
			end)
		end
	end)

	trackConnection(OnPullUpBar.Changed, function()
		if OnPullUpBar.Value then
			Fn.stopWalk("Bench")
			if State.autoBenchEnabled or State.fullAfkEnabled then
				Fn.tryClickX2()
			end
		end
	end)

	trackConnection(PullUpBarX2Active.Changed, function()
		if not PullUpBarX2Active.Value and (State.autoBenchEnabled or State.fullAfkEnabled) then
			Fn.tryClickX2()
		end
	end)

	trackConnection(Workspace:GetAttributeChangedSignal("IsNight"), function()
		_nightVendorCache.at = 0
		if Fn.isNightActive() then
			Fn.resetVendorSession("night_" .. tostring(math.floor(os.clock())))
		else
			State.vendorBusy = false
			Fn.resetVendorSession("")
			Fn.stopWalk("NightVendor")
		end
		Fn.enforceAllowedEquippedBalut()
		Fn.updateStatusReadout()
	end)

	if LocalPlayer.Character then
		Fn.bindCharacterWatchers(LocalPlayer.Character)
	end

	trackConnection(LocalPlayer.CharacterAdded, function(newChar)
		table.clear(Cache)
		Fn.clearNav()
		Fn.bindCharacterWatchers(newChar)
		task.wait(0.4)
		Timers.onPadIdleSince = 0
		Timers.lastAgainAt = 0
		Timers.lastThrowActiveAt = 0
	end)

	task.defer(function()
		if not isAlive() then
			return
		end
		pcall(function()
			Rayfield:LoadConfiguration()
		end)
		State.configLoaded = true
		Fn.enforceBenchShiftUnlock()
		Fn.enforceAllowedEquippedBalut()
		Fn.syncSkipSetting()
		notify("Balut Hub", "Loaded successfully", 2)
	end)

	Fn.ensureButtonHooked()
	Fn.updateStatusReadout("Idle")
end

task.spawn(function()
	local sequence = { "Bench", "Buy", "Throw" }
	local phaseIdx = 1

	local function getPhaseDuration(phase)
		if phase == "Bench" then
			return math.max(1, tonumber(State.afkBenchSeconds) or 45)
		elseif phase == "Buy" then
			return math.max(1, tonumber(State.afkBuySeconds) or 20)
		else
			return math.max(1, tonumber(State.afkThrowSeconds) or 30)
		end
	end

	while isAlive() do
		if State.fullAfkEnabled then
			Fn.claimAfkPlaytimeRewards()

			if Fn.hasActivePriorityOverride() then
				task.wait(0.4)
				continue
			end

			local currentPhase = sequence[phaseIdx]
			if currentPhase == "Throw" and Fn.pickBestBalutTool() == nil then
				phaseIdx = (phaseIdx % #sequence) + 1
				continue
			end

			local phaseDur = getPhaseDuration(currentPhase)
			local phaseStart = os.clock()
			State.afkPhase = currentPhase
			State.afkPhaseEnd = phaseStart + phaseDur
			Fn.updateStatusReadout("Full AFK: " .. currentPhase)

			while isAlive() and State.fullAfkEnabled and (os.clock() - phaseStart) < phaseDur do
				if Fn.hasActivePriorityOverride() then
					break
				end
				if currentPhase == "Throw" and Fn.pickBestBalutTool() == nil then
					if Fn.getThrowPhase() == "Idle" then
						break
					end
				end
				task.wait(0.35)
			end

			if isAlive() and State.fullAfkEnabled then
				if currentPhase == "Throw" and Fn.getThrowPhase() ~= "Idle" then
					local waitUntil = os.clock() + 3.5
					while isAlive() and State.fullAfkEnabled and Fn.getThrowPhase() ~= "Idle" and os.clock() < waitUntil do
						task.wait(0.2)
					end
				end
				phaseIdx = (phaseIdx % #sequence) + 1
			end
		else
			State.afkPhase = "Idle"
			State.afkPhaseEnd = 0
			task.wait(0.4)
		end
	end
end)

task.spawn(function()
	while isAlive() do
		if State.autoEquipPetsEnabled and (os.clock() - Timers.equipBest >= 30) then
			Timers.equipBest = os.clock()
			Fn.fireEquipBestPets()
		end
		if State.autoBenchEnabled or Fn.isBenchWorkActive() then
			Fn.ensureButtonHooked()
			Fn.tryClickX2()
		end
		Fn.updateStatusReadout()
		task.wait(0.35)
	end
end)

task.spawn(function()
	while isAlive() do
		resetThrowMetaIfRespawned()
		Fn.syncSkipSetting()

		if Fn.hasActivePriorityOverride() then
			Timers.onPadIdleSince = 0
			Timers.rearmStartedAt = 0
			ThrowMeta.rearmPhase = "idle"
			ThrowMeta.rearmExitUntil = 0
			State.rearmingThrowPad = false
			Fn.stopWalk("Throw")
			Fn.stopWalk("ThrowRearm")
			task.wait(0.3)
			continue
		end

		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local isWalkingStep = false
		local throwPhase = Fn.getThrowPhase()

		if Fn.isThrowWorkActive() and humanoid and root and humanoid.Health > 0 then
			if throwPhase == "Idle" then
				Fn.enforceAllowedEquippedBalut(character)
				local balutTool, balutInfo = Fn.pickBestBalutTool()
				local pad = Fn.getThrowPad()

				if not balutTool then
					Timers.onPadIdleSince = 0
					Timers.rearmStartedAt = 0
					ThrowMeta.rearmPhase = "idle"
					ThrowMeta.rearmExitUntil = 0
					Fn.stopWalk("Throw")
					if pad and Fn.isOnPad(pad, root.Position) then
						local now = os.clock()
						if not State.rearmingThrowPad then
							State.rearmingThrowPad = true
							Timers.rearmStartedAt = now
						elseif (now - Timers.rearmStartedAt) >= 2.2 then
							State.rearmDirIndex = (State.rearmDirIndex + 1) % 4
							Timers.rearmStartedAt = now
						end
						isWalkingStep = true
						Fn.updateStatusReadout("Waiting for Balut")
						Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad, character), 1.5, "ThrowRearm", 75)
					else
						State.rearmingThrowPad = false
						Timers.rearmStartedAt = 0
						Fn.stopWalk("ThrowRearm")
						Fn.updateStatusReadout("Waiting for Balut")
					end
				elseif OnPullUpBar.Value then
					Timers.onPadIdleSince = 0
					Timers.rearmStartedAt = 0
					ThrowMeta.rearmPhase = "idle"
					ThrowMeta.rearmExitUntil = 0
					State.rearmingThrowPad = false
					Fn.stopWalk("Throw")
					Fn.stopWalk("ThrowRearm")
					if Mod.StopTraining then
						pcall(function()
							Mod.StopTraining:FireServer()
						end)
					else
						Fn.fireRemoteByName("RequestPullUpBarStopTraining")
					end
					task.wait(0.4)
				elseif not pad then
					Timers.onPadIdleSince = 0
					Timers.rearmStartedAt = 0
					ThrowMeta.rearmPhase = "idle"
					ThrowMeta.rearmExitUntil = 0
					State.rearmingThrowPad = false
					Fn.stopWalk("Throw")
					Fn.stopWalk("ThrowRearm")
				else
					local now = os.clock()
					if balutTool.Parent ~= character and (now - Timers.lastEquipAt) >= 0.18 then
						Timers.lastEquipAt = now
						Fn.updateStatusReadout("Equipping " .. tostring(balutInfo.name))
						pcall(function()
							humanoid:EquipTool(balutTool)
						end)
					end

					local onPad = Fn.isOnPad(pad, root.Position)
					local padTarget = Vector3.new(pad.Position.X, root.Position.Y, pad.Position.Z)

					if not onPad then
						Timers.onPadIdleSince = 0
						if ThrowMeta.rearmPhase == "exiting" then
							ThrowMeta.rearmPhase = "pause"
							ThrowMeta.rearmExitUntil = now + 0.22
							State.rearmingThrowPad = true
							Fn.stopWalk("Throw")
							Fn.stopWalk("ThrowRearm")
							isWalkingStep = true
						elseif ThrowMeta.rearmPhase == "pause" then
							if now < ThrowMeta.rearmExitUntil then
								Fn.stopWalk("Throw")
								Fn.stopWalk("ThrowRearm")
								isWalkingStep = true
							else
								ThrowMeta.rearmPhase = "idle"
								ThrowMeta.rearmExitUntil = 0
								Timers.rearmStartedAt = 0
								State.rearmingThrowPad = false
								isWalkingStep = true
								Fn.updateStatusReadout("Walking to Pad")
								Fn.stepWalkTo(padTarget, 2.0, "Throw", 70)
							end
						else
							Timers.rearmStartedAt = 0
							State.rearmingThrowPad = false
							Fn.stopWalk("ThrowRearm")
							isWalkingStep = true
							Fn.updateStatusReadout("Walking to Pad")
							Fn.stepWalkTo(padTarget, 2.0, "Throw", 70)
						end
					else
						Fn.stopWalk("Throw")
						if ThrowMeta.rearmPhase == "pause" then
							ThrowMeta.rearmPhase = "idle"
							ThrowMeta.rearmExitUntil = 0
							State.rearmingThrowPad = false
							Timers.onPadIdleSince = now
						end
						if Timers.onPadIdleSince == 0 then
							Timers.onPadIdleSince = now
						end
						local rearmDelay = if State.skipThrowEnabled then 0.85 else 1.5
						local canRearm = (now - Timers.onPadIdleSince) >= rearmDelay
							and (now - Timers.lastAgainAt) >= rearmDelay
							and (now - Timers.lastThrowActiveAt) >= rearmDelay

						if ThrowMeta.rearmPhase == "exiting" then
							if (now - Timers.rearmStartedAt) >= 2.2 then
								ThrowMeta.rearmPhase = "idle"
								State.rearmingThrowPad = false
								State.rearmDirIndex = (State.rearmDirIndex + 1) % 4
								Timers.onPadIdleSince = now
								Timers.rearmStartedAt = 0
								Fn.stopWalk("ThrowRearm")
							else
								isWalkingStep = true
								Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad, character), 1.5, "ThrowRearm", 75)
							end
						elseif canRearm then
							ThrowMeta.rearmPhase = "exiting"
							State.rearmingThrowPad = true
							Timers.rearmStartedAt = now
							isWalkingStep = true
							Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad, character), 1.5, "ThrowRearm", 75)
						else
							Fn.stopWalk("ThrowRearm")
							Fn.updateStatusReadout(if State.fullAfkEnabled then "Full AFK: Throw" else "Auto Throw")
						end
					end
				end
			else
				Timers.lastThrowActiveAt = os.clock()
				Timers.onPadIdleSince = 0
				Timers.rearmStartedAt = 0
				ThrowMeta.rearmPhase = "idle"
				ThrowMeta.rearmExitUntil = 0
				State.rearmingThrowPad = false
				State.sawThrowCamera = true
				Fn.stopWalk("Throw")
				Fn.stopWalk("ThrowRearm")
				if State.skipThrowEnabled then
					Fn.accelerateActiveThrowTracks()
				end
				Fn.triggerThrowGuiAction()
				Fn.updateStatusReadout("Throwing (" .. tostring(throwPhase) .. ")")
			end
		else
			Timers.onPadIdleSince = 0
			Timers.rearmStartedAt = 0
			ThrowMeta.rearmPhase = "idle"
			ThrowMeta.rearmExitUntil = 0
			State.rearmingThrowPad = false
			Fn.stopWalk("Throw")
			Fn.stopWalk("ThrowRearm")
			if throwPhase ~= "Idle" and State.skipThrowEnabled then
				Fn.accelerateActiveThrowTracks()
				Fn.triggerThrowGuiAction()
			end
		end

		local waitStep = if State.skipThrowEnabled and (Fn.isThrowWorkActive() or throwPhase ~= "Idle")
			then 0.04
			elseif isWalkingStep then 0.12
			elseif Fn.isThrowWorkActive() then 0.14
			else 0.35
		task.wait(waitStep)
	end
end)

task.spawn(function()
	while isAlive() do
		if Fn.hasActivePriorityOverride() then
			Fn.stopWalk("Roll")
			task.wait(0.3)
			continue
		end

		if Fn.isBuyBalutsWorkActive() and not Fn.isThrowWorkActive() then
			if OnPullUpBar.Value then
				if Mod.StopTraining then
					pcall(function()
						Mod.StopTraining:FireServer()
					end)
				end
				task.wait(0.4)
			else
				local character = LocalPlayer.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				local root = character and character:FindFirstChild("HumanoidRootPart")
				local stationPos = Fn.getRollStationPosition()

				if not (humanoid and root and humanoid.Health > 0 and stationPos) then
					task.wait(0.35)
				elseif (root.Position - stationPos).Magnitude > Data.ROLL_STATION_RANGE then
					Fn.updateStatusReadout("Walking to Buy")
					Fn.stepWalkTo(stationPos, Data.ROLL_STATION_RANGE, "Roll", 55)
					task.wait(0.18)
				else
					Fn.stopWalk("Roll")
					Fn.updateStatusReadout(if State.fullAfkEnabled then "Full AFK: Buy" else "Auto Buy Baluts")

					local ok, rollResult = false, nil
					if Mod.RollFood then
						ok, rollResult = pcall(function()
							return Mod.RollFood:InvokeServer()
						end)
					else
						ok, rollResult = Fn.invokeRemoteByName("RollFood")
					end

					if ok and typeof(rollResult) == "table" and typeof(rollResult.Results) == "table" then
						for slotIndex, slotResult in ipairs(rollResult.Results) do
							if not isAlive() or not Fn.isBuyBalutsWorkActive() then
								break
							end
							if typeof(slotResult) == "table" and not slotResult.Owned and typeof(slotResult.Name) == "string" then
								local food = Fn.lookupFoodInfo(slotResult.Name)
								if food and Fn.shouldBuyRolledFood(food, slotResult) then
									local rawPrice = safeGet(food, "Price") or safeGet(slotResult, "Price")
									local price = Fn.getDiscountedBalutPrice(if typeof(rawPrice) == "number" then rawPrice else 0)
									if Fn.getCash() >= price then
										if Mod.BuyRolledFood then
											pcall(function()
												Mod.BuyRolledFood:InvokeServer(slotIndex)
											end)
										else
											Fn.invokeRemoteByName("BuyRolledFood", slotIndex)
										end
										task.wait(0.08)
									end
								end
							end
						end

						local rawPause = typeof(Mod.FoodRollConfig) == "table" and safeGet(Mod.FoodRollConfig, "AUTO_ROLL_PAUSE")
						local rollPause = if typeof(rawPause) == "number" then rawPause else 0.75
						task.wait(math.max(0.22, rollPause * 0.4))
					else
						task.wait(0.4)
					end
				end
			end
		else
			Fn.stopWalk("Roll")
			task.wait(0.3)
		end
	end
end)

task.spawn(function()
	while isAlive() do
		if State.autoNightVendorEnabled and Fn.isNightActive() and not State.christmasBusy then
			if State.vendorNightDone then
				State.vendorBusy = false
				Fn.stopWalk("NightVendor")
				task.wait(1.0)
				continue
			end

			local vendorRoot = Fn.findNightVendorRoot()
			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")

			if vendorRoot and root and humanoid and humanoid.Health > 0 then
				State.vendorBusy = true
				Fn.updateStatusReadout("Night Vendor")

				if OnPullUpBar.Value then
					if Mod.StopTraining then
						pcall(function()
							Mod.StopTraining:FireServer()
						end)
					end
					task.wait(0.4)
					continue
				end

				local rawCfgDist = typeof(Mod.NightMarketConfig) == "table" and safeGet(Mod.NightMarketConfig, "BUY_DISTANCE")
				local cfgDist = if typeof(rawCfgDist) == "number" then rawCfgDist else 45
				local buyDist = math.max(5, cfgDist - 6)
				local dist = (root.Position - vendorRoot.Position).Magnitude
				if dist > buyDist then
					Fn.stepWalkTo(vendorRoot.Position, buyDist, "NightVendor", 80)
					task.wait(0.18)
					continue
				end

				Fn.stopWalk("NightVendor")

				if os.clock() - Timers.nightVendorCheck >= 1.25 then
					Timers.nightVendorCheck = os.clock()
					local nmCfg = typeof(Mod.RemoteConfig) == "table" and (safeGet(Mod.RemoteConfig, "NightMarket") or safeGet(Mod.RemoteConfig, "Vendor"))
					local infoDef = typeof(nmCfg) == "table" and (safeGet(nmCfg, "GetInfo") or safeGet(nmCfg, "Info") or safeGet(nmCfg, "VendorInfo"))
					local buyDef = typeof(nmCfg) == "table" and (safeGet(nmCfg, "Buy") or safeGet(nmCfg, "VendorBuy"))
					local infoRemoteName = (typeof(infoDef) == "table" and safeGet(infoDef, "Name")) or "VendorInfo"
					local buyRemoteName = (typeof(buyDef) == "table" and safeGet(buyDef, "Name")) or "VendorBuy"

					local infoOk, vendorInfo = Fn.invokeRemoteByName(infoRemoteName)
					local unboughtMatchingRemaining = 0

					if infoOk and typeof(vendorInfo) == "table" and vendorInfo.Active and typeof(vendorInfo.Items) == "table" then
						for _, entry in ipairs(vendorInfo.Items) do
							if not isAlive() or not State.autoNightVendorEnabled or not Fn.isNightActive() then
								break
							end
							if typeof(entry) ~= "table" or typeof(entry.Name) ~= "string" then
								continue
							end
							if entry.RobuxOnly == true or entry.Currency == "Robux" then
								continue
							end

							local itemName = entry.Name
							if State.vendorSoldOutItems[itemName] then
								continue
							end
							if entry.Purchased == true or entry.Bought == true or entry.Owned == true or entry.SoldOut == true then
								State.vendorSoldOutItems[itemName] = true
								continue
							end

							local rawStock = tonumber(entry.Remaining) or tonumber(entry.Stock) or 0
							if typeof(entry.Purchased) == "number" and tonumber(entry.Stock) then
								rawStock = math.max(0, tonumber(entry.Stock) - entry.Purchased)
							end
							if rawStock <= 0 then
								State.vendorSoldOutItems[itemName] = true
								continue
							end

							if State.vendorInitialStock[itemName] == nil then
								State.vendorInitialStock[itemName] = rawStock
							end

							local alreadyBought = State.vendorPurchasedCounts[itemName] or 0
							local effectiveRemaining = if rawStock < State.vendorInitialStock[itemName]
								then rawStock
								else math.max(0, rawStock - alreadyBought)

							if effectiveRemaining <= 0 then
								State.vendorSoldOutItems[itemName] = true
								continue
							end

							local entryRarity = entry.Rarity or entry.Tier or entry.FoodRarity
							local baseFood = Fn.lookupFoodInfo(itemName)
							local food = {
								Name = (baseFood and safeGet(baseFood, "Name")) or itemName,
								Rarity = (baseFood and (safeGet(baseFood, "Rarity") or safeGet(baseFood, "Tier") or safeGet(baseFood, "FoodRarity"))) or entryRarity or "Common",
								Price = (baseFood and (safeGet(baseFood, "Price") or safeGet(baseFood, "Cost"))) or tonumber(entry.Price) or 0,
								Hidden = (baseFood and safeGet(baseFood, "Hidden")) or false,
								RobuxOnly = (baseFood and safeGet(baseFood, "RobuxOnly")) or false,
							}
							local price = tonumber(entry.Price) or tonumber(food.Price) or 0
							if Fn.shouldBuyVendorFood(food, itemName) and price > 0 then
								while effectiveRemaining > 0 and Fn.getCash() >= price and isAlive() and State.autoNightVendorEnabled and Fn.isNightActive() do
									local ok, res = Fn.invokeRemoteByName(buyRemoteName, itemName)
									local failed = (not ok)
										or (res == false)
										or (res == nil)
										or (typeof(res) == "table" and (
											res.Success == false
											or res.success == false
											or res.Bought == false
											or res.Purchased == false
											or res.Error ~= nil
											or res.SoldOut == true
											or res.OutOfStock == true
										))

									if failed then
										State.vendorSoldOutItems[itemName] = true
										State.vendorPurchasedCounts[itemName] = (State.vendorPurchasedCounts[itemName] or 0) + 1
										effectiveRemaining = 0
										break
									end

									alreadyBought += 1
									State.vendorPurchasedCounts[itemName] = alreadyBought
									effectiveRemaining -= 1
									if effectiveRemaining <= 0 then
										State.vendorSoldOutItems[itemName] = true
									end
									task.wait(0.12)
								end

								if not State.vendorSoldOutItems[itemName] and effectiveRemaining > 0 then
									unboughtMatchingRemaining += 1
								end
							end
						end

						if unboughtMatchingRemaining == 0 then
							State.vendorNightDone = true
						end
					end

					State.vendorBusy = false
				end
			else
				State.vendorBusy = false
				Fn.stopWalk("NightVendor")
			end
		else
			if not Fn.isNightActive() or not State.autoNightVendorEnabled then
				State.vendorBusy = false
			end
			Fn.stopWalk("NightVendor")
		end

		task.wait(0.35)
	end
end)

task.spawn(function()
	while isAlive() do
		Fn.syncSkipSetting()

		if Fn.hasActivePriorityOverride() then
			Timers.onPadIdleSince = 0
			Fn.stopWalk("Throw")
			Fn.stopWalk("ThrowRearm")
			task.wait(0.3)
			continue
		end

		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local isWalkingStep = false
		local throwPhase = Fn.getThrowPhase()

		if Fn.isThrowWorkActive() and humanoid and root and humanoid.Health > 0 then
			Fn.enforceAllowedEquippedBalut(character)

			if throwPhase == "Idle" then
				local balutTool, balutInfo = Fn.pickBestBalutTool()
				local pad = Fn.getThrowPad()

				if not balutTool then
					Timers.onPadIdleSince = 0
					Fn.stopWalk("Throw")
					if pad and Fn.isOnPad(pad, root.Position) then
						State.rearmingThrowPad = true
						isWalkingStep = true
						Fn.updateStatusReadout("Waiting for Balut")
						Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad), 1.5, "ThrowRearm", 75)
					else
						State.rearmingThrowPad = false
						Fn.stopWalk("ThrowRearm")
					end
				else
					if OnPullUpBar.Value then
						Timers.onPadIdleSince = 0
						Fn.stopWalk("Throw")
						Fn.stopWalk("ThrowRearm")
						if Mod.StopTraining then
							pcall(function()
								Mod.StopTraining:FireServer()
							end)
						end
						task.wait(0.4)
					else
						if not pad then
							Timers.onPadIdleSince = 0
							Fn.stopWalk("Throw")
						elseif balutTool.Parent ~= character then
							Timers.onPadIdleSince = 0
							Fn.stopWalk("Throw")
							Fn.updateStatusReadout("Equipping " .. tostring(balutInfo.name))
							humanoid:EquipTool(balutTool)
							if Fn.isOnPad(pad, root.Position) and (os.clock() - Timers.lastAgainAt) >= 3.2 and (os.clock() - Timers.lastThrowActiveAt) >= 3.2 then
								isWalkingStep = true
								Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad), 1.5, "ThrowRearm", 75)
							end
						elseif not Fn.isOnPad(pad, root.Position) then
							Timers.onPadIdleSince = 0
							State.rearmingThrowPad = false
							Fn.stopWalk("ThrowRearm")
							isWalkingStep = true
							Fn.updateStatusReadout("Walking to Pad")
							Fn.stepWalkTo(pad.Position, 2.5, "Throw", 70)
						else
							Fn.stopWalk("Throw")
							local now = os.clock()
							if Timers.onPadIdleSince == 0 then
								Timers.onPadIdleSince = now
							end
							local canRearm = (now - Timers.onPadIdleSince) >= 3.2
								and (now - Timers.lastAgainAt) >= 3.2
								and (now - Timers.lastThrowActiveAt) >= 3.2
							if canRearm or State.rearmingThrowPad then
								State.rearmingThrowPad = true
								isWalkingStep = true
								Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad), 1.5, "ThrowRearm", 75)
							else
								Fn.stopWalk("ThrowRearm")
								Fn.updateStatusReadout(if State.fullAfkEnabled then "Full AFK: Throw" else "Auto Throw")
							end
						end
					end
				end
			else
				Timers.lastThrowActiveAt = os.clock()
				Timers.onPadIdleSince = 0
				State.rearmingThrowPad = false
				Fn.stopWalk("Throw")
				Fn.stopWalk("ThrowRearm")
				if State.skipThrowEnabled then
					Fn.accelerateActiveThrowTracks()
					Fn.triggerThrowGuiAction()
				end
				Fn.updateStatusReadout("Throwing (" .. tostring(throwPhase) .. ")")
			end
		else
			Timers.onPadIdleSince = 0
			State.rearmingThrowPad = false
			Fn.stopWalk("Throw")
			Fn.stopWalk("ThrowRearm")
		end

		local waitStep = if State.skipThrowEnabled and Fn.isThrowWorkActive()
			then 0.08
			elseif isWalkingStep then 0.14
			elseif Fn.isThrowWorkActive() then 0.18
			else 0.35
		task.wait(waitStep)
	end
end)

task.spawn(function()
	while isAlive() do
		if State.autoPresentEnabled and not State.christmasBusy and os.clock() - Timers.santaWorld >= 1.25 then
			Timers.santaWorld = os.clock()
			pcall(Fn.collectChristmasWorldTargets)
		end

		if State.autoBalutRainEnabled then
			pcall(Fn.catchUlanDrops)
		end

		task.wait(0.4)
	end
end)

return {
	loaded = true,
}
