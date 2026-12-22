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

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContextActionService = game:GetService("ContextActionService")
local VirtualUser = game:GetService("VirtualUser")
local PathfindingService = game:GetService("PathfindingService")
local Workspace = game:GetService("Workspace")
local okGuiSvc, GuiService = pcall(function()
	return game:GetService("GuiService")
end)
local okUisSvc, UserInputService = pcall(function()
	return game:GetService("UserInputService")
end)
local okVimSvc, VirtualInputManager = pcall(function()
	return game:GetService("VirtualInputManager")
end)
GuiService = if okGuiSvc then GuiService else nil
UserInputService = if okUisSvc then UserInputService else nil
VirtualInputManager = if okVimSvc then VirtualInputManager else nil

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
	task.wait()
	LocalPlayer = Players.LocalPlayer
end

local SharedFolder = ReplicatedStorage:WaitForChild("Shared", 10)
local dataLoadedAttr = "DataLoaded"
local bootWaitTimeout = 10
do
	local configsFolder = SharedFolder and SharedFolder:WaitForChild("Configs", 10)
	local dataConfigMod = configsFolder and configsFolder:FindFirstChild("DataConfig", true)
	if dataConfigMod and dataConfigMod:IsA("ModuleScript") then
		local okCfg, cfg = pcall(require, dataConfigMod)
		if okCfg and typeof(cfg) == "table" then
			if typeof(cfg.DATA_LOADED_ATTRIBUTE) == "string" and cfg.DATA_LOADED_ATTRIBUTE ~= "" then
				dataLoadedAttr = cfg.DATA_LOADED_ATTRIBUTE
			end
			if typeof(cfg.BOOT_WAIT_TIMEOUT) == "number" and cfg.BOOT_WAIT_TIMEOUT > 0 then
				bootWaitTimeout = cfg.BOOT_WAIT_TIMEOUT
			end
		end
	end
end

if LocalPlayer:GetAttribute(dataLoadedAttr) ~= true then
	local bootDeadline = os.clock() + bootWaitTimeout
	while LocalPlayer:GetAttribute(dataLoadedAttr) ~= true and os.clock() < bootDeadline do
		task.wait(0.1)
	end
end

local packagesFolder = SharedFolder and SharedFolder:WaitForChild("Packages", bootWaitTimeout)
local NetFolder = packagesFolder and packagesFolder:WaitForChild("Net", bootWaitTimeout)
if not NetFolder then
	return { loaded = false }
end
local PlayerData = LocalPlayer:WaitForChild("PlayerData", bootWaitTimeout)
local OnPullUpBar = PlayerData and PlayerData:WaitForChild("OnPullUpBar", 5)
local PullUpBarX2Active = PlayerData and PlayerData:WaitForChild("PullUpBarX2Active", 5)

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
	fullAfkEnabled = false,
	afkPhase = "Idle",
	afkPhaseEnd = 0,
	afkBenchSeconds = 45,
	afkBuySeconds = 20,
	afkThrowSeconds = 30,
	antiAfkEnabled = true,
	autoEquipPetsEnabled = false,
	autoThrowEnabled = false,
	autoThrowWhenNightEnabled = false,
	dayMaxRarity = "Common",
	nightUseBestBalut = true,
	autoGoBackEnabled = true,
	skipThrowEnabled = false,
	appliedSkipActive = false,
	savedSkipSetting = nil,
	rearmingThrowPad = false,
	autoBenchEnabled = false,
	autoBuyBalutsEnabled = false,
	autoUpgradeRollEnabled = false,
	buyMinRarity = "Rare",
	autoNightVendorEnabled = false,
	vendorMinRarity = "Rare",
	vendorBusy = false,
	vendorNightDone = false,
	vendorRestockKey = "",
	vendorPurchasedCounts = {},
	vendorInitialStock = {},
	vendorSoldOutItems = {},
	vendorFailCounts = {},
	vendorInactiveHits = 0,
	vendorRetryAfter = 0,
	vendorWaitCashTarget = math.huge,
	vendorLastNightState = nil,
	vendorLastRemaining = 0,
	vendorSessionGen = 0,
	afkClaimBusy = false,
	autoPresentEnabled = false,
	christmasBusy = false,
	autoBalutRainEnabled = false,
	autoSantaWishEnabled = false,
	santaWishSkipFavorites = true,
	santaWishAllowBase = false,
	santaWishBusy = false,
	santaWishLastSlot = nil,
	santaWishNextTryAt = 0,
	santaWishHandInDone = false,
	autoDailyRewardsEnabled = false,
	dailyRewardsBusy = false,
	autoSimbangGabiEnabled = false,
	simbangBusy = false,
	autoAguinaldoEnabled = false,
	aguinaldoBusy = false,
	aguinaldoNextAt = 0,
	autoOfflineEarningsEnabled = false,
	offlineEarningsBusy = false,
	offlineEarningsDone = false,
	autoEventGamesEnabled = false,
	eventGamesBusy = false,
	belenCarryIdx = nil,
	currentAction = "Idle",
	hookedButton = nil,
	resetConfigConfirming = false,
	resetConfigToken = 0,
	hookedThrowChoices = nil,
	revealClickAlt = false,
	sawThrowCamera = false,
	rearmDirIndex = 0,
}

local Timers = {
	x2Trigger = 0,
	equipBest = 0,
	afkPing = 0,
	afkClaim = 0,
	onPadIdleSince = 0,
	lastAgainAt = 0,
	lastThrowActiveAt = 0,
	lastThrowStartAt = 0,
	revealChoice = 0,
	upgradeRoll = 0,
	nightVendorCheck = 0,
	lastThrowCdAt = 0,
	ulanPoll = 0,
	rearmStartedAt = 0,
	lastEquipAt = 0,
	lastEventCutsceneSkip = 0,
	dailyRewardsNextAt = 0,
	simbangNextAt = 0,
	offlineEarningsNextAt = 0,
	eventGameNextAt = 0,
}

local UI = {
	controls = {},
	dropdowns = {},
}

local connections = {}
local charConnections = {}
local liveState = env and env.STATE

local function disconnectCharConnections()
	for _, conn in ipairs(charConnections) do
		pcall(function()
			if typeof(conn) == "RBXScriptConnection" then
				if conn.Connected then
					conn:Disconnect()
				end
			elseif typeof(conn) == "table" and typeof(conn.Disconnect) == "function" then
				conn:Disconnect()
			end
		end)
		local idx = table.find(connections, conn)
		if idx then
			table.remove(connections, idx)
		end
	end
	table.clear(charConnections)
end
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

local function safeGetFn(tbl, key)
	if typeof(tbl) ~= "table" then
		return nil
	end
	local ok, val = pcall(function()
		return tbl[key]
	end)
	if ok and typeof(val) == "function" then
		return val
	end
	return nil
end

local function isFiniteNumber(n)
	return typeof(n) == "number" and n == n and math.abs(n) < math.huge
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
	UpgradeFoodRoll = NetFolder:FindFirstChild("RF/UpgradeFoodRoll"),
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
	"Limited",
}

local Data = {
	PERFECT_SECTION = 7,
	BENCH_RING_Y_OFFSET = -5.17,
	X2_RETRY_DELAY = 1,
	X2_COOLDOWN_TOLERANCE = 0.25,
	ROLL_STATION_RANGE = 5,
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
	gameRarityOrder = nil,
	foodMetaVersion = 0,
	knownFoodKeysDirty = false,
}

local function rebuildBalutRarityTables()
	local merged = {}
	local seen = {}
	local indexByLower = {}

	local function pushUnique(name)
		if typeof(name) ~= "string" or name == "" then
			return
		end
		local low = string.lower(name)
		if seen[low] then
			return
		end
		seen[low] = true
		table.insert(merged, name)
		indexByLower[low] = #merged
	end

	if typeof(Data.gameRarityOrder) == "table" and #Data.gameRarityOrder > 0 then
		for _, r in ipairs(Data.gameRarityOrder) do
			pushUnique(r)
		end
		for i, r in ipairs(BALUT_CANONICAL_RARITIES) do
			local low = string.lower(r)
			if not seen[low] then
				local insertAt = 1
				for prev = i - 1, 1, -1 do
					local prevIdx = indexByLower[string.lower(BALUT_CANONICAL_RARITIES[prev])]
					if prevIdx then
						insertAt = prevIdx + 1
						break
					end
				end
				seen[low] = true
				table.insert(merged, insertAt, r)
				for idx = insertAt, #merged do
					indexByLower[string.lower(merged[idx])] = idx
				end
			end
		end
	else
		for _, r in ipairs(BALUT_CANONICAL_RARITIES) do
			pushUnique(r)
		end
	end

	local extras = {}
	for _, r in ipairs(Data.BALUT_RARITY_ORDER) do
		if typeof(r) == "string" and r ~= "" and not seen[string.lower(r)] then
			table.insert(extras, r)
		end
	end
	table.sort(extras)
	for _, r in ipairs(extras) do
		pushUnique(r)
	end

	table.clear(Data.BALUT_RARITY_ORDER)
	for _, r in ipairs(merged) do
		table.insert(Data.BALUT_RARITY_ORDER, r)
	end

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

	Data.foodMetaVersion += 1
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

local function resolveRarityLabel(raw, allowRegister)
	if typeof(raw) == "number" then
		if not isFiniteNumber(raw) then
			return nil
		end
		local idx = math.floor(raw)
		if idx < 1 then
			return nil
		end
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
	if allowRegister == false then
		return nil
	end
	registerBalutRarity(trimmed)
	return Data.BALUT_RARITY_BY_LOWER[low] or trimmed
end

local function rebuildKnownFoodKeys()
	table.clear(Data.knownFoodKeysDesc)
	for lowKey, rarityName in pairs(Data.foodRarityMapLower) do
		if #lowKey >= 4 then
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
	Data.knownFoodKeysDirty = false
end

local function recordFoodMetadata(keyName, rStr, score, price, preserveHigherScore)
	if typeof(keyName) ~= "string" or keyName == "" then
		return
	end
	local norm = normalizeFoodKey(keyName)
	local lowKey = string.lower(keyName)
	local lowNorm = string.lower(norm)
	local addedNew = Data.foodRarityMapLower[lowKey] == nil
	local changed = addedNew or (Data.foodRarityMapLower[lowKey] ~= rStr)

	Data.foodRarityMap[keyName] = rStr
	Data.foodRarityMapLower[lowKey] = rStr

	local prevScore = Data.foodScoreMapLower[lowKey]
	if isFiniteNumber(score) and (not preserveHigherScore or prevScore == nil or score > prevScore) then
		Data.foodScoreMap[keyName] = score
		Data.foodScoreMapLower[lowKey] = score
		if prevScore ~= score then
			changed = true
		end
	end

	if norm ~= "" then
		if Data.foodRarityMapLower[lowNorm] == nil then
			addedNew = true
			changed = true
		elseif Data.foodRarityMapLower[lowNorm] ~= rStr then
			changed = true
		end
		Data.foodRarityMap[norm] = rStr
		Data.foodRarityMapLower[lowNorm] = rStr
		local prevNormScore = Data.foodScoreMapLower[lowNorm]
		if isFiniteNumber(score) and (not preserveHigherScore or prevNormScore == nil or score > prevNormScore) then
			Data.foodScoreMap[norm] = score
			Data.foodScoreMapLower[lowNorm] = score
			if prevNormScore ~= score then
				changed = true
			end
		end
	end

	if isFiniteNumber(price) then
		Data.foodPriceMap[keyName] = price
		Data.foodPriceMapLower[lowKey] = price
		if norm ~= "" then
			Data.foodPriceMap[norm] = price
			Data.foodPriceMapLower[lowNorm] = price
		end
	end

	if changed then
		Data.knownFoodKeysDirty = true
		Data.foodMetaVersion += 1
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
	MARKER_TINT_TIME = true,
	MARKER_SQUASH_TIME = true,
	PRESS_FOV_IN_TIME = true,
	PRESS_FOV_OUT_TIME = true,
	BURST_TIME = true,
	SLOWMO_TIME = true,
	FLIGHT_WIND_FADE = true,
	REVEAL_DRUMROLL_FADE = true,
	REVEAL_SKIP_FADE_TIME = true,
	REVEAL_LETTER_POP_TIME = true,
	REVEAL_NAME_POP_TIME = true,
	REVEAL_GLOW_IN_TIME = true,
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
			local fname = safeGet(entry, "Name")
				or safeGet(entry, "DisplayName")
				or safeGet(entry, "Title")
				or safeGet(entry, "FoodName")
				or safeGet(entry, "Id")
				or (typeof(key) == "string" and key or nil)
			local fpower = safeGet(entry, "AttractionPower") or safeGet(entry, "Power")
			local fodds = safeGet(entry, "Odds") or safeGet(entry, "Chance")
			local fprice = safeGet(entry, "Price") or safeGet(entry, "Cost")

			if typeof(fname) == "string" and fname ~= "" and rawRarity ~= nil then
				local rStr = resolveRarityLabel(rawRarity)
				if rStr then
					local rRank = Data.BALUT_RARITY_RANK_LOWER[string.lower(rStr)] or 1
					local powerNum = if isFiniteNumber(fpower) then fpower else 0
					local oddsNum = if isFiniteNumber(fodds) then math.clamp(fodds, 0, 999999) else 0
					local cleanPrice = if isFiniteNumber(fprice) then fprice else nil
					local score = (rRank * 1000000000) + (powerNum * 1000000) + oddsNum
					recordFoodMetadata(fname, rStr, score, cleanPrice, false)
					if typeof(key) == "string" and key ~= "" and key ~= fname then
						recordFoodMetadata(key, rStr, score, cleanPrice, false)
					end
					for _, altKey in ipairs({ "Name", "DisplayName", "Title", "FoodName", "Id" }) do
						local altVal = safeGet(entry, altKey)
						if typeof(altVal) == "string" and altVal ~= "" and altVal ~= fname then
							recordFoodMetadata(altVal, rStr, score, cleanPrice, false)
						end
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

	if (lower:find("food") or lower:find("balut") or lower:find("seed")) and not lower:find("roll") and not lower:find("ulan") and not lower:find("balutrun") then
		local foodUpdated = false
		for _, orderKey in ipairs({ "RarityOrder", "Rarities", "RARITIES", "RarityList", "Tiers" }) do
			local order = safeGet(cfg, orderKey)
			if typeof(order) == "table" and not isSignalLike(order) then
				local ordered = {}
				local isDeterministic = false
				if #order > 0 then
					for _, v in ipairs(order) do
						if typeof(v) == "string" and v ~= "" then
							table.insert(ordered, v)
						end
					end
					isDeterministic = #ordered > 0
				else
					local ranked = {}
					for k, v in pairs(order) do
						if typeof(k) == "string" and k ~= "" and typeof(v) == "number" then
							table.insert(ranked, { name = k, rank = v })
						elseif typeof(v) == "string" and v ~= "" then
							table.insert(ordered, v)
						end
					end
					if #ranked > 0 then
						table.sort(ranked, function(a, b)
							if a.rank ~= b.rank then
								return a.rank < b.rank
							end
							return a.name < b.name
						end)
						table.clear(ordered)
						for _, entry in ipairs(ranked) do
							table.insert(ordered, entry.name)
						end
						isDeterministic = true
					end
				end
				if isDeterministic and (typeof(Data.gameRarityOrder) ~= "table" or #ordered > #Data.gameRarityOrder) then
					Data.gameRarityOrder = ordered
					foodUpdated = true
				end
				for _, rName in ipairs(ordered) do
					if Data.BALUT_RARITY_RANK_LOWER[string.lower(rName)] == nil then
						table.insert(Data.BALUT_RARITY_ORDER, rName)
						foodUpdated = true
					end
				end
			end
		end

		if foodUpdated then
			rebuildBalutRarityTables()
		end
		extractFoodEntriesFromTable(cfg, 0, {})
	end

	if lower == "throwconfig" then
		local sections = safeGet(cfg, "TIMING_SECTIONS")
		if typeof(sections) == "table" and #sections > 0 then
			Data.PERFECT_SECTION = #sections
		end
		if not State.appliedSkipActive then
			table.clear(Mod.throwTimerSnapshots)
			captureThrowTimerSnapshots(cfg)
		end
	end

	if lower == "pullupbarconfig" then
		local x2Boost = safeGet(cfg, "X2Boost")
		local retryDelay = typeof(x2Boost) == "table" and safeGet(x2Boost, "RETRY_DELAY")
		if typeof(retryDelay) == "number" and retryDelay > 0 then
			Data.X2_RETRY_DELAY = retryDelay
		end
		local retryTol = typeof(x2Boost) == "table" and safeGet(x2Boost, "SERVER_COOLDOWN_TOLERANCE")
		if isFiniteNumber(retryTol) and retryTol >= 0 then
			Data.X2_COOLDOWN_TOLERANCE = retryTol
		end
		local ringOff = safeGet(cfg, "RANGE_RING_HEIGHT_OFFSET")
		if typeof(ringOff) == "number" then
			Data.BENCH_RING_Y_OFFSET = ringOff
		end
		Cache.benchTargetPos = nil
		Cache.benchTriggerRadius = nil
	end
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
	if text == lastStatusText then
		return
	end
	if (now - lastStatusUpdate) < 0.25 then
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
	rearmAttempts = 0,
	lastChar = nil,
	lastSkipApply = 0,
	lastBarHide = 0,
	lastPhase = "Idle",
	nonIdleSince = 0,
	lastAimPress = 0,
	inputGen = 0,
	lastSitJumpAt = 0,
	revealGen = 0,
	lastRevealFoodName = nil,
	skippedHatchModel = nil,
}

local HookedChoiceButtons = setmetatable({}, { __mode = "k" })
local HookedThrowGuis = setmetatable({}, { __mode = "k" })
local HookedChoicesNodes = setmetatable({}, { __mode = "k" })
local ToolInfoCache = setmetatable({}, { __mode = "k" })
local SkipTrackSeenAt = setmetatable({}, { __mode = "k" })
local installedHooks = {}

local THROW_KNOWN_PHASES = {
	"Aiming",
	"Playing",
	"Stance",
	"Timing",
	"Charging",
	"Flight",
	"Rolling",
	"Landed",
	"Attract",
	"Revealing",
	"Reveal",
	"Throwing",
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

local function resetThrowRearmState()
	Timers.onPadIdleSince = 0
	Timers.rearmStartedAt = 0
	ThrowMeta.rearmPhase = "idle"
	ThrowMeta.rearmExitUntil = 0
	ThrowMeta.rearmAttempts = 0
	State.rearmingThrowPad = false
end

local function resetThrowMetaIfRespawned()
	local char = LocalPlayer.Character
	if char ~= ThrowMeta.lastChar then
		ThrowMeta.lastChar = char
		ThrowMeta.hookedThrowGui = nil
		State.hookedThrowChoices = nil
		ThrowMeta.revealShownAt = 0
		ThrowMeta.revealAgainTries = 0
		ThrowMeta.savedFov = nil
		ThrowMeta.nonIdleSince = 0
		ThrowMeta.revealGen += 1
		ThrowMeta.lastRevealFoodName = nil
		if typeof(ThrowMeta.skippedHatchModel) == "Instance" then
			local staleModel = ThrowMeta.skippedHatchModel
			pcall(function()
				if staleModel.Parent then
					staleModel:Destroy()
				end
			end)
		end
		ThrowMeta.skippedHatchModel = nil
		resetThrowRearmState()
	end
end

function Fn.forceRecoverStuckThrow(phase)
	if phase == "Playing" or phase == "Reveal" or phase == "Revealing" then
		local finishName = Fn.getRemoteName("Throw", "Finish", "FinishThrow")
		if finishName then
			Fn.fireRemoteByName(finishName, nil)
		end
	end
	local enterName = Fn.getRemoteName("Throw", "Enter", "EnterThrow")
	if enterName then
		Fn.fireRemoteByName(enterName, nil)
	end
	for _, item in ipairs({
		{ mod = Mod.ThrowInput, key = "Stop" },
		{ mod = Mod.SkipSetting, key = "End" },
		{ mod = Mod.ThrowAimController, key = "Stop" },
		{ mod = Mod.ThrowRevealController, key = "Hide" },
		{ mod = Mod.ThrowAreaBanner, key = "Hide" },
		{ mod = Mod.ThrowLuckCounter, key = "Hide" },
		{ mod = Mod.ThrowSpeedLines, key = "Hide" },
		{ mod = Mod.BlackBars, key = "Hide" },
		{ mod = Mod.TreeGrow, key = "StopCamera" },
		{ mod = Mod.BalutHatch, key = "Stop" },
		{ mod = Mod.ThrowState, key = "DestroyTracked" },
	}) do
		local fn = typeof(item.mod) == "table" and safeGetFn(item.mod, item.key)
		if fn then
			pcall(fn)
		end
	end
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local restoreFn = typeof(Mod.ThrowCamera) == "table" and safeGetFn(Mod.ThrowCamera, "Restore")
	if restoreFn and hum then
		pcall(restoreFn, hum)
	end
	local unlockFn = typeof(Mod.ThrowPlayer) == "table" and safeGetFn(Mod.ThrowPlayer, "Unlock")
	if unlockFn and root then
		pcall(unlockFn, root)
	end
	local holdFn = typeof(Mod.HideHUDController) == "table" and safeGetFn(Mod.HideHUDController, "SetHold")
	if holdFn then
		pcall(holdFn, "Throw", false)
	end
	if typeof(Mod.ThrowState) == "table" then
		writeHookField(Mod.ThrowState, "Phase", "Idle")
	end
	ThrowMeta.nonIdleSince = 0
	ThrowMeta.lastPhase = "Idle"
	ThrowMeta.revealShownAt = 0
	ThrowMeta.revealAgainTries = 0
	ThrowMeta.revealGen += 1
	ThrowMeta.lastRevealFoodName = nil
	if typeof(ThrowMeta.skippedHatchModel) == "Instance" then
		local staleModel = ThrowMeta.skippedHatchModel
		pcall(function()
			if staleModel.Parent then
				staleModel:Destroy()
			end
		end)
	end
	ThrowMeta.skippedHatchModel = nil
	Timers.lastThrowStartAt = 0
	State.sawThrowCamera = false
	Fn.stopWalk("Throw")
	Fn.stopWalk("ThrowRearm")
	resetThrowRearmState()
end

local function runSkipCallbacks(...)
	local n = select("#", ...)
	for i = 1, n do
		local arg = select(i, ...)
		if typeof(arg) == "function" then
			pcall(arg)
		end
	end
end

local function fireGuiButton(btn, useAlt)
	if not (btn and btn:IsA("GuiButton") and btn.Visible) then
		return false
	end
	local primarySig = if useAlt then btn.MouseButton1Click else btn.Activated
	local secondarySig = if useAlt then btn.Activated else btn.MouseButton1Click
	local fired = false

	if typeof(getconnections) == "function" then
		for _, sig in ipairs({ primarySig, secondarySig }) do
			local okConns, conns = pcall(getconnections, sig)
			if okConns and typeof(conns) == "table" and #conns > 0 then
				for _, conn in ipairs(conns) do
					if pcall(function() conn:Fire() end) then
						fired = true
					end
				end
				if fired then
					break
				end
			end
		end
	end

	if not fired and typeof(firesignal) == "function" then
		local ok = pcall(firesignal, primarySig)
		if ok then
			fired = true
		else
			fired = pcall(firesignal, secondarySig)
		end
	end

	if not fired and VirtualInputManager and GuiService then
		local okClick = pcall(function()
			local inset = GuiService:GetGuiInset()
			local screenGui = btn:FindFirstAncestorOfClass("ScreenGui")
			local offsetY = if screenGui and screenGui.IgnoreGuiInset then 0 else inset.Y
			local pos = btn.AbsolutePosition + (btn.AbsoluteSize * 0.5)
			local x, y = pos.X, pos.Y + offsetY
			VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
			VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
		end)
		if okClick then
			fired = true
		end
	end
	return fired
end

local function getThrowGuiAndChoices()
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local throwGui = playerGui and playerGui:FindFirstChild("ThrowGui")
	if not (throwGui and throwGui:IsA("ScreenGui")) then
		return nil, nil, nil
	end
	local reveal = throwGui:FindFirstChild("Reveal")
	if not (reveal and reveal:IsA("GuiObject")) then
		reveal = nil
	end
	local choices = (reveal and reveal:FindFirstChild("Choices")) or throwGui:FindFirstChild("Choices")
	if not (choices and choices:IsA("GuiObject")) then
		return throwGui, nil, reveal
	end
	return throwGui, choices, reveal
end

local function hookChoiceNode(node)
	if not (node and node:IsA("GuiObject")) or HookedChoiceButtons[node] then
		return
	end
	if node.Name ~= "ThrowAgain" and node.Name ~= "GoBack" then
		return
	end
	HookedChoiceButtons[node] = true
	trackConnection(node:GetPropertyChangedSignal("Visible"), function()
		if isAlive() and node.Visible then
			task.defer(function()
				if isAlive() then
					Fn.triggerThrowGuiAction(false)
				end
			end)
		end
	end)
end

function Fn.getThrowPhase()
	local throwGui, choices = getThrowGuiAndChoices()
	if throwGui and throwGui.Enabled and choices and choices.Visible then
		return "Revealing"
	end
	local isThrowingVal = nil
	local tc = Mod.ThrowController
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
		local getFn = safeGetFn(ts, "Get")
		if getFn then
			local okGet, stateStr = pcall(getFn)
			if okGet and typeof(stateStr) == "string" and stateStr ~= "" then
				if stateStr ~= "Idle" and isThrowingVal == false then
					return "Idle"
				end
				if stateStr == "Idle" and isThrowingVal == true then
					return "Throwing"
				end
				return stateStr
			end
		end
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
		local isFn = safeGetFn(ts, "Is")
		if isFn then
			local okIdle, isIdle = pcall(isFn, "Idle")
			if okIdle and typeof(isIdle) == "boolean" then
				if isIdle then
					if isThrowingVal == true then
						return "Throwing"
					end
					return "Idle"
				end
				if isThrowingVal == false then
					return "Idle"
				end
				for _, phaseName in ipairs(THROW_KNOWN_PHASES) do
					local okPhase, inPhase = pcall(isFn, phaseName)
					if okPhase and inPhase == true then
						return phaseName
					end
				end
				return "Throwing"
			end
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
		if not HookedThrowGuis[throwGui] then
			HookedThrowGuis[throwGui] = true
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
					task.defer(function()
						if isAlive() then
							Fn.triggerThrowGuiAction(false)
						end
					end)
				elseif not throwGui.Enabled then
					ThrowMeta.revealShownAt = 0
					ThrowMeta.revealAgainTries = 0
					State.revealClickAlt = false
				end
			end)
			trackConnection(throwGui.ChildAdded, function(child)
				if isAlive() and (child.Name == "Choices" or child.Name == "Reveal") then
					task.defer(function()
						if isAlive() then
							Fn.ensureThrowGuiHooked()
						end
					end)
				end
			end)
		end
	end
	if choices and choices ~= State.hookedThrowChoices then
		State.hookedThrowChoices = choices
		for _, child in ipairs(choices:GetChildren()) do
			hookChoiceNode(child)
		end
		if not HookedChoicesNodes[choices] then
			HookedChoicesNodes[choices] = true
			trackConnection(choices.ChildAdded, function(child)
				if isAlive() then
					hookChoiceNode(child)
				end
			end)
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
					task.defer(function()
						if isAlive() then
							Fn.triggerThrowGuiAction(false)
						end
					end)
				else
					ThrowMeta.revealShownAt = 0
					ThrowMeta.revealAgainTries = 0
					State.revealClickAlt = false
				end
			end)
		end
	end
end

function Fn.isEventThrowLocked()
	local eventWorld = LocalPlayer:GetAttribute("EventWorld")
	if eventWorld ~= nil and eventWorld ~= false and eventWorld ~= "" then
		return true
	end
	local belenCarry = LocalPlayer:GetAttribute("BelenCarry")
	if belenCarry ~= nil and belenCarry ~= false and belenCarry ~= "" and belenCarry ~= 0 then
		return true
	end
	local biikCarry = LocalPlayer:GetAttribute("BiikCarry")
	if biikCarry ~= nil and biikCarry ~= false and biikCarry ~= "" and biikCarry ~= 0 then
		return true
	end
	local throwLocked = LocalPlayer:GetAttribute("ThrowLocked")
	if throwLocked ~= nil and throwLocked ~= false and Fn.getThrowPhase() == "Idle" then
		return true
	end
	return false
end

local ThrowPadOverrides = {}

function Fn.isThrowPadHijacked()
	if next(ThrowPadOverrides) ~= nil then
		return true
	end
	local functional = Workspace:FindFirstChild("Functional")
	local wsActive = functional and functional:FindFirstChild("ActiveEvents")
	local rsActive = ReplicatedStorage:FindFirstChild("ActiveEvents")
	if not wsActive and not rsActive then
		return false
	end
	for _, evId in ipairs({ "BalutRush", "BalutSteer", "Kampana", "ParolParade", "NocheBuena" }) do
		if (wsActive and wsActive:FindFirstChild(evId) ~= nil) or (rsActive and rsActive:FindFirstChild(evId) ~= nil) then
			return true
		end
	end
	return false
end

function Fn.hasInThrowOverride()
	local eventWorld = LocalPlayer:GetAttribute("EventWorld")
	if eventWorld ~= nil and eventWorld ~= false and eventWorld ~= "" then
		return true
	end
	local belenCarry = LocalPlayer:GetAttribute("BelenCarry")
	if belenCarry ~= nil and belenCarry ~= false and belenCarry ~= "" and belenCarry ~= 0 then
		return true
	end
	local biikCarry = LocalPlayer:GetAttribute("BiikCarry")
	if biikCarry ~= nil and biikCarry ~= false and biikCarry ~= "" and biikCarry ~= 0 then
		return true
	end
	return State.christmasBusy or State.santaWishBusy or State.aguinaldoBusy or State.eventGamesBusy or Fn.isUlanActive() or (Fn.isNightVendorActive() and State.vendorBusy)
end

function Fn.hasActivePriorityOverride()
	return Fn.hasInThrowOverride() or Fn.isEventThrowLocked()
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
	if isFiniteNumber(mantissa) and isFiniteNumber(exponent) then
		local total = mantissa * (10 ^ exponent)
		if total == total and total >= 0 then
			return total
		end
	end
	return 0
end

function Fn.isNightActive()
	local attr = Workspace:GetAttribute("IsNight")
	if typeof(attr) == "boolean" then
		return attr
	end
	return false
end

function Fn.isNightThrowOverrideActive()
	return State.autoThrowWhenNightEnabled == true and Fn.isNightActive()
end

function Fn.isAfkThrowWindowOpen(now)
	if not State.fullAfkEnabled then
		return true
	end
	if Fn.isNightThrowOverrideActive() and State.afkPhase == "Throw" then
		return true
	end
	return State.afkPhaseEnd > (now or os.clock())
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
		return false, nil, nil
	end
	local args = table.pack(...)
	local rf = NetFolder:FindFirstChild("RF/" .. remoteName) or NetFolder:FindFirstChild(remoteName)
	if rf and rf:IsA("RemoteFunction") then
		local packed = table.pack(pcall(rf.InvokeServer, rf, table.unpack(args, 1, args.n)))
		return packed[1], packed[2], packed[3]
	end
	local re = NetFolder:FindFirstChild("RE/" .. remoteName) or NetFolder:FindFirstChild(remoteName)
	if re and re:IsA("RemoteEvent") then
		local ok = pcall(function()
			re:FireServer(table.unpack(args, 1, args.n))
		end)
		return ok, nil, nil
	end
	if Mod.NetModule and typeof(Mod.NetModule.Invoke) == "function" then
		local packed = table.pack(pcall(function()
			return Mod.NetModule:Invoke(remoteName, table.unpack(args, 1, args.n))
		end))
		if packed[1] then
			return true, packed[2], packed[3]
		end
	end
	return false, nil, nil
end

function Fn.fireRemoteByName(remoteName, ...)
	if typeof(remoteName) ~= "string" or remoteName == "" then
		return false
	end
	local args = table.pack(...)
	local re = NetFolder:FindFirstChild("RE/" .. remoteName) or NetFolder:FindFirstChild(remoteName)
	if re and re:IsA("RemoteEvent") then
		return pcall(function()
			re:FireServer(table.unpack(args, 1, args.n))
		end)
	end
	if Mod.NetModule and typeof(Mod.NetModule.RemoteEvent) == "function" then
		local okMod = pcall(function()
			Mod.NetModule:RemoteEvent(remoteName):FireServer(table.unpack(args, 1, args.n))
		end)
		if okMod then
			return true
		end
	end
	return false
end

function Fn.getRemoteName(groupKey, entryKey, fallbackName)
	local rc = Mod.RemoteConfig
	local group = typeof(rc) == "table" and safeGet(rc, groupKey)
	local def = typeof(group) == "table" and safeGet(group, entryKey)
	local name = typeof(def) == "table" and safeGet(def, "Name")
	if typeof(name) == "string" and name ~= "" then
		return name
	end
	return fallbackName
end

function Fn.pingServerActive()
	local rawInterval = typeof(Mod.AFKConfig) == "table" and safeGet(Mod.AFKConfig, "PING_INTERVAL_SECONDS")
	local interval = if typeof(rawInterval) == "number" and rawInterval > 0 then rawInterval else 15
	local now = os.clock()
	if Timers.afkPing ~= 0 and (now - Timers.afkPing) < interval then
		return false
	end
	Timers.afkPing = now
	return Fn.fireRemoteByName(Fn.getRemoteName("AFK", "Active", "PlayerActive"))
end

function Fn.isOnPullUpBar()
	local rawName = typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "ON_PULL_UP_BAR_VALUE")
	local valName = if typeof(rawName) == "string" and rawName ~= "" then rawName else "OnPullUpBar"
	if not OnPullUpBar or not OnPullUpBar.Parent or OnPullUpBar.Name ~= valName then
		PlayerData = PlayerData or LocalPlayer:FindFirstChild("PlayerData")
		OnPullUpBar = PlayerData and PlayerData:FindFirstChild(valName)
	end
	return OnPullUpBar ~= nil and OnPullUpBar:IsA("ValueBase") and OnPullUpBar.Value == true
end

function Fn.isPullUpBarX2Active()
	local rawName = typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "X2_ACTIVE_VALUE")
	local valName = if typeof(rawName) == "string" and rawName ~= "" then rawName else "PullUpBarX2Active"
	if not PullUpBarX2Active or not PullUpBarX2Active.Parent or PullUpBarX2Active.Name ~= valName then
		PlayerData = PlayerData or LocalPlayer:FindFirstChild("PlayerData")
		PullUpBarX2Active = PlayerData and PlayerData:FindFirstChild(valName)
	end
	return PullUpBarX2Active ~= nil and PullUpBarX2Active:IsA("ValueBase") and PullUpBarX2Active.Value == true
end

function Fn.isOnBench()
	if Fn.isOnPullUpBar() then
		return true
	end
	local character = LocalPlayer.Character
	local benchAttr = character and character:GetAttribute("BenchPress")
	return benchAttr ~= nil and benchAttr ~= false
end

function Fn.stopPullUpBar()
	if not Fn.isOnBench() then
		return false
	end
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Sit then
		pcall(function()
			humanoid.Sit = false
		end)
	end
	Fn.enforceBenchShiftUnlock(character)
	if Mod.StopTraining then
		local ok = pcall(function()
			Mod.StopTraining:FireServer()
		end)
		if ok then
			return true
		end
	end
	return Fn.fireRemoteByName(Fn.getRemoteName("PullUpBar", "RequestStopTraining", "RequestPullUpBarStopTraining"))
end

function Fn.abortAimStance()
	local isFn = typeof(Mod.ThrowState) == "table" and safeGetFn(Mod.ThrowState, "Is")
	if not isFn then
		return false
	end
	local okAim, isAiming = pcall(isFn, "Aiming")
	if not okAim or not isAiming then
		return false
	end
	local stopInput = typeof(Mod.ThrowInput) == "table" and safeGetFn(Mod.ThrowInput, "Stop")
	if stopInput then
		pcall(stopInput)
	end
	local stopAim = typeof(Mod.ThrowAimController) == "table" and safeGetFn(Mod.ThrowAimController, "Stop")
	if stopAim then
		pcall(stopAim)
	end
	return true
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
	avoidSide = 0,
	stallCount = 0,
	stallNudgePos = nil,
	stallNudgeUntil = 0,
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
	Nav.avoidSide = 0
	Nav.stallCount = 0
	Nav.stallNudgePos = nil
	Nav.stallNudgeUntil = 0
end

function Fn.stopWalk(owner)
	if not Nav.active then
		return
	end
	if owner == nil or Nav.owner == owner then
		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and root and humanoid.Health > 0 and not root.Anchored then
			pcall(function()
				humanoid:MoveTo(root.Position)
			end)
		end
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
		local okWps, wps = pcall(function()
			return path:GetWaypoints()
		end)
		if okWps and typeof(wps) == "table" and #wps > 0 then
			return wps
		end
	end
	return nil
end

local losRayParams = RaycastParams.new()
losRayParams.FilterType = Enum.RaycastFilterType.Exclude
losRayParams.IgnoreWater = true

local function hasClearLineOfSight(character, fromPos, toPos)
	local flat = Vector3.new(toPos.X - fromPos.X, 0, toPos.Z - fromPos.Z)
	if flat.Magnitude <= 3.0 then
		return true
	end
	local dir = flat.Unit * math.max(0.5, flat.Magnitude - 2.5)
	local origin = fromPos + Vector3.new(0, 2.5, 0)
	local filter = { character }
	for _ = 1, 6 do
		losRayParams.FilterDescendantsInstances = filter
		local okHit, hit = pcall(Workspace.Raycast, Workspace, origin, dir, losRayParams)
		if not okHit then
			return false
		end
		if hit == nil then
			return true
		end
		if hit.Instance and hit.Instance.CanCollide then
			return false
		end
		if hit.Instance then
			table.insert(filter, hit.Instance)
		else
			return true
		end
	end
	return false
end

local function computeStartWaypointIndex(wps, curPos)
	local idx = 1
	local count = #wps
	if count <= 1 then
		return idx
	end
	for i = 1, count - 1 do
		local wp = wps[i].Position
		local nextWp = wps[i + 1].Position
		local toCur = Vector3.new(curPos.X - wp.X, 0, curPos.Z - wp.Z)
		if math.abs(wp.Y - curPos.Y) <= 6.5 then
			if toCur.Magnitude <= 5.0 then
				idx = i + 1
			else
				local seg = Vector3.new(nextWp.X - wp.X, 0, nextWp.Z - wp.Z)
				if seg.Magnitude > 0.5 then
					local segDir = seg.Unit
					local proj = toCur:Dot(segDir)
					local distPerp = (toCur - segDir * proj).Magnitude
					if proj >= 0.5 and distPerp <= 6.0 then
						idx = i + 1
					else
						break
					end
				else
					break
				end
			end
		else
			break
		end
	end
	return idx
end

local function applyBenchAvoidance(rootPos, desiredPos, goalPos)
	if Nav.owner == "Bench" or Nav.owner == "BenchExit" or typeof(Fn.getBenchTargetPosition) ~= "function" then
		return desiredPos
	end
	local benchPos = Fn.getBenchTargetPosition()
	if not benchPos or math.abs(rootPos.Y - benchPos.Y) > 10.0 then
		return desiredPos
	end
	local trigR = if typeof(Fn.getBenchTriggerRadius) == "function" then Fn.getBenchTriggerRadius() else 7.5
	local avoidR = trigR + 2.5
	local p = Vector3.new(rootPos.X, 0, rootPos.Z)
	local d = Vector3.new(desiredPos.X, 0, desiredPos.Z)
	local g = Vector3.new(goalPos.X, 0, goalPos.Z)
	local b = Vector3.new(benchPos.X, 0, benchPos.Z)
	if (g - b).Magnitude <= trigR + 1.0 then
		Nav.avoidSide = 0
		return desiredPos
	end
	local activeR = if (g - b).Magnitude <= avoidR then (trigR + 1.25) else avoidR
	local seg = d - p
	local segLen = seg.Magnitude
	if segLen < 0.5 then
		return desiredPos
	end
	local segDir = seg / segLen
	if (p - b).Magnitude < activeR and (p - b):Dot(segDir) > 0 then
		return desiredPos
	end
	local t = math.clamp((b - p):Dot(segDir) / segLen, 0, 1)
	local closest = p + seg * t
	local distToSeg = (b - closest).Magnitude
	if distToSeg >= activeR then
		if distToSeg >= activeR + 3.0 then
			Nav.avoidSide = 0
		end
		return desiredPos
	end
	if Nav.avoidSide == 0 then
		local cross = seg.X * (b.Z - p.Z) - seg.Z * (b.X - p.X)
		Nav.avoidSide = if cross >= 0 then 1 else -1
	end
	local perp = if Nav.avoidSide > 0
		then Vector3.new(segDir.Z, 0, -segDir.X)
		else Vector3.new(-segDir.Z, 0, segDir.X)
	local detour = b + perp * (activeR + 1.5)
	return Vector3.new(detour.X, desiredPos.Y, detour.Z)
end

local function dispatchAsyncPath(gen, fromPos, toPos)
	if Nav.computing then
		return
	end
	Nav.lastRecomputeAt = os.clock()
	Nav.computing = true
	task.spawn(function()
		local wps = computeAgentPath(fromPos, toPos)
		if not isAlive() or Nav.navGen ~= gen or not Nav.active then
			return
		end
		Nav.computing = false
		Nav.lastRecomputeAt = os.clock()
		if wps and #wps > 0 then
			local curChar = LocalPlayer.Character
			local curRoot = curChar and curChar:FindFirstChild("HumanoidRootPart")
			local refPos = if curRoot then curRoot.Position else fromPos
			Nav.waypoints = wps
			Nav.index = computeStartWaypointIndex(wps, refPos)
		else
			table.clear(Nav.waypoints)
			Nav.index = 1
		end
	end)
end

task.spawn(function()
	while isAlive() do
		if Nav.active and Nav.goalPos then
			local now = os.clock()
			if now > Nav.leaseUntil then
				Fn.stopWalk(Nav.owner)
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
			local flatGoalDist = (Vector3.new(root.Position.X - goal.X, 0, root.Position.Z - goal.Z)).Magnitude
			local yGoalDiff = math.abs(root.Position.Y - goal.Y)
			local distToGoal = flatGoalDist
			if flatGoalDist <= Nav.stopRange and yGoalDiff <= 8.0 then
				Fn.stopWalk(Nav.owner)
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
					Nav.stallCount = 0
					Nav.stallNudgePos = nil
					Nav.stallNudgeUntil = 0
				else
					local stalledFor = now - Nav.lastProgressAt
					if stalledFor >= 0.85 and now - Nav.lastJumpAt >= 0.85 then
						Nav.lastJumpAt = now
						humanoid.Jump = true
					end
					if stalledFor >= 1.4 and not Nav.computing and (now - Nav.lastRecomputeAt >= 1.15) then
						Nav.stallCount = math.min((Nav.stallCount or 0) + 1, 6)
						Nav.lastProgressAt = now
						if Nav.stallCount >= 2 then
							local flatToGoal = Vector3.new(goal.X - root.Position.X, 0, goal.Z - root.Position.Z)
							if flatToGoal.Magnitude > 1.0 then
								local dir = flatToGoal.Unit
								local side = if (Nav.stallCount % 2 == 0) then 1 else -1
								Nav.stallNudgePos = Vector3.new(root.Position.X - dir.Z * side * 5.0, root.Position.Y, root.Position.Z + dir.X * side * 5.0)
								Nav.stallNudgeUntil = now + 0.45
							end
						end
						dispatchAsyncPath(Nav.navGen, root.Position, goal)
					end
				end
			end

			local desiredMovePos = nil
			if Nav.stallNudgePos and now < Nav.stallNudgeUntil then
				desiredMovePos = Nav.stallNudgePos
			elseif distToGoal <= 9.5 and hasClearLineOfSight(character, root.Position, goal) then
				desiredMovePos = goal
			elseif #Nav.waypoints > 0 and Nav.index <= #Nav.waypoints then
				while Nav.index < #Nav.waypoints do
					local wp = Nav.waypoints[Nav.index]
					local horiz = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(wp.Position.X, 0, wp.Position.Z)).Magnitude
					if horiz <= 5.0 and math.abs(root.Position.Y - wp.Position.Y) <= 6.5 then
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
					if Nav.index == #Nav.waypoints then
						local lastHoriz = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(wp.Position.X, 0, wp.Position.Z)).Magnitude
						if lastHoriz <= 5.5 and math.abs(root.Position.Y - wp.Position.Y) <= 6.5 then
							desiredMovePos = goal
						else
							desiredMovePos = wp.Position
						end
					else
						desiredMovePos = wp.Position
					end
				end
			else
				desiredMovePos = goal
				if not Nav.computing and now - Nav.lastRecomputeAt >= 1.4 and distToGoal > 9.5 then
					dispatchAsyncPath(Nav.navGen, root.Position, goal)
				end
			end

			if humanoid.Sit or humanoid.SeatPart ~= nil then
				pcall(function()
					humanoid.Sit = false
				end)
				if not isFiniteNumber(Nav.lastJumpAt) or (now - Nav.lastJumpAt >= 0.75) then
					Nav.lastJumpAt = now
					humanoid.Jump = true
				end
				Nav.lastMoveTarget = nil
				Nav.lastProgressPos = nil
				Nav.lastProgressAt = now
				task.wait(0.1)
				continue
			end

			if desiredMovePos then
				desiredMovePos = applyBenchAvoidance(root.Position, desiredMovePos, goal)
				local targetChanged = (Nav.lastMoveTarget == nil)
					or ((Nav.lastMoveTarget - desiredMovePos).Magnitude > 2.0)
					or (desiredMovePos == goal and Nav.lastMoveTarget ~= goal)
				if targetChanged or (now - Nav.lastMoveIssuedAt >= 5.0) then
					Nav.lastMoveTarget = desiredMovePos
					Nav.lastMoveIssuedAt = now
					pcall(function()
						humanoid:MoveTo(desiredMovePos)
					end)
				end
			end
		end
		task.wait(if Nav.active then 0.05 else 0.12)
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

	local flatDist = (Vector3.new(root.Position.X - targetPos.X, 0, root.Position.Z - targetPos.Z)).Magnitude
	if flatDist <= range and math.abs(root.Position.Y - targetPos.Y) <= 8.0 then
		if Nav.owner == reqOwner then
			Fn.stopWalk(reqOwner)
		end
		return true
	end

	if Nav.active and now <= Nav.leaseUntil and Nav.owner ~= reqOwner and Nav.priority > reqPriority then
		return false
	end

	local goalFlatShift = if Nav.goalPos
		then Vector3.new(Nav.goalPos.X - targetPos.X, 0, Nav.goalPos.Z - targetPos.Z).Magnitude
		else math.huge
	local goalYShift = if Nav.goalPos then math.abs(Nav.goalPos.Y - targetPos.Y) else math.huge
	local goalShifted = (not Nav.active)
		or (Nav.owner ~= reqOwner)
		or (Nav.goalPos == nil)
		or (goalFlatShift > 4.5)
		or (goalYShift > 10.0)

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
		Nav.avoidSide = 0
		Nav.stallCount = 0
		Nav.stallNudgePos = nil
		Nav.stallNudgeUntil = 0

		if (flatDist > 9.5 or not hasClearLineOfSight(character, root.Position, targetPos)) and (now - Nav.lastRecomputeAt >= 0.25) then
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

function Fn.getBenchTriggerRadius()
	return cacheGet("benchTriggerRadius", 2.0, function()
		local rawRadius = typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "TRIGGER_RADIUS")
		if isFiniteNumber(rawRadius) and rawRadius > 0 then
			return rawRadius
		end
		local plot = Fn.getOwnPlot()
		local setup = plot and plot:FindFirstChild("ClientPullUpBarSetup")
		local ring = setup and setup:FindFirstChild("PullUpRangeRing")
		if ring and ring:IsA("Model") then
			local okPiv, piv = pcall(function()
				return ring:GetPivot()
			end)
			if okPiv and typeof(piv) == "CFrame" then
				local maxR = 0
				for _, child in ipairs(ring:GetChildren()) do
					if child:IsA("BasePart") then
						local localPos = piv:PointToObjectSpace(child.Position)
						local r = Vector3.new(localPos.X, 0, localPos.Z).Magnitude
						if r > maxR then
							maxR = r
						end
					end
				end
				if maxR > 0 then
					return maxR
				end
			end
		end
		return 7.5
	end)
end

function Fn.getBenchTargetPosition()
	return cacheGet("benchTargetPos", 1.5, function()
		local barMarker = Fn.getPullUpBarMarker()
		if barMarker then
			local getBarCf = typeof(Mod.PullUpBarConfig) == "table" and safeGetFn(Mod.PullUpBarConfig, "GetBarCFrame")
			local rawOff = typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "RANGE_RING_HEIGHT_OFFSET")
			local yOff = if isFiniteNumber(rawOff) then rawOff else Data.BENCH_RING_Y_OFFSET
			if getBarCf then
				local okCf, barCf = pcall(getBarCf, barMarker.CFrame)
				if okCf and typeof(barCf) == "CFrame" then
					return Vector3.new(barCf.Position.X, barMarker.Position.Y + yOff, barCf.Position.Z)
				end
			end
		end
		local plot = Fn.getOwnPlot()
		if plot then
			local setup = plot:FindFirstChild("ClientPullUpBarSetup")
			local ring = setup and setup:FindFirstChild("PullUpRangeRing")
			if ring and ring:IsA("Model") then
				local okPiv, piv = pcall(function()
					return ring:GetPivot()
				end)
				if okPiv and typeof(piv) == "CFrame" then
					return piv.Position
				end
			end
		end
		if barMarker then
			local pos = barMarker.Position
			return Vector3.new(pos.X, pos.Y + Data.BENCH_RING_Y_OFFSET, pos.Z)
		end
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
	end)
end

function Fn.exitBenchAndStepOff(owner, towardPos, shouldKeep)
	if not Fn.isOnBench() then
		return false
	end
	if owner then
		Fn.stopWalk(owner)
	end
	Fn.stopWalk("Bench")
	Fn.stopPullUpBar()
	local exitDeadline = os.clock() + 1.2
	local lastRetry = os.clock()
	while isAlive() and Fn.isOnBench() and os.clock() < exitDeadline do
		if shouldKeep and not shouldKeep() then
			break
		end
		if (os.clock() - lastRetry) >= 0.3 then
			lastRetry = os.clock()
			Fn.stopPullUpBar()
		end
		task.wait(0.1)
	end
	Fn.enforceBenchShiftUnlock()
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Sit then
		pcall(function()
			humanoid.Sit = false
		end)
	end
	if Fn.isOnBench() then
		return false
	end
	local benchPos = Fn.getBenchTargetPosition()
	local clearDist = Fn.getBenchTriggerRadius() + 2.5
	local targetDist = clearDist + 1.5
	if benchPos and humanoid and root and humanoid.Health > 0 and math.abs(root.Position.Y - benchPos.Y) <= 10.0 then
		local flatToBench = Vector3.new(root.Position.X - benchPos.X, 0, root.Position.Z - benchPos.Z)
		if flatToBench.Magnitude < clearDist then
			local away = flatToBench
			if away.Magnitude < 0.5 and towardPos then
				away = Vector3.new(towardPos.X - benchPos.X, 0, towardPos.Z - benchPos.Z)
			end
			if away.Magnitude < 0.5 then
				away = Vector3.new(0, 0, 1)
			end
			local exitPos = Vector3.new(benchPos.X, root.Position.Y, benchPos.Z) + away.Unit * targetDist
			local stepDeadline = os.clock() + 1.2
			while isAlive() and os.clock() < stepDeadline do
				if shouldKeep and not shouldKeep() then
					break
				end
				local curChar = LocalPlayer.Character
				local curRoot = curChar and curChar:FindFirstChild("HumanoidRootPart")
				local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
				if not (curRoot and curHum and curHum.Health > 0) then
					break
				end
				if Vector3.new(curRoot.Position.X - benchPos.X, 0, curRoot.Position.Z - benchPos.Z).Magnitude >= clearDist then
					break
				end
				if Fn.isOnBench() then
					Fn.stopPullUpBar()
				else
					Fn.stepWalkTo(Vector3.new(exitPos.X, curRoot.Position.Y, exitPos.Z), 2.0, "BenchExit", 88)
				end
				task.wait(0.08)
			end
			Fn.stopWalk("BenchExit")
		end
	end
	return true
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
	if not Fn.isOnPullUpBar() or Fn.isPullUpBarX2Active() then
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
		local ok = pcall(function()
			Mod.RequestX2:FireServer()
		end)
		if ok then
			return
		end
	end
	Fn.fireRemoteByName(Fn.getRemoteName("PullUpBar", "RequestX2Boost", "RequestPullUpBarX2Boost"))
end

function Fn.ensureButtonHooked()
	local x2Button = Fn.getX2Button()
	if x2Button and x2Button ~= State.hookedButton then
		State.hookedButton = x2Button
		trackConnection(x2Button:GetPropertyChangedSignal("Visible"), function()
			if isAlive() and x2Button.Visible and (State.autoBenchEnabled or State.fullAfkEnabled) then
				Fn.tryClickX2()
			end
		end)
	end
end

function Fn.getDiscountedBalutPrice(basePrice)
	PlayerData = PlayerData or LocalPlayer:FindFirstChild("PlayerData")
	local discountVal = PlayerData and PlayerData:FindFirstChild("FoodRollDiscount")
	local level = if discountVal and discountVal:IsA("ValueBase") and typeof(discountVal.Value) == "number"
		then math.max(1, math.floor(discountVal.Value))
		else 1
	if typeof(Mod.FoodRollConfig) == "table" and typeof(Mod.FoodRollConfig.GetPrice) == "function" then
		local ok, res = pcall(Mod.FoodRollConfig.GetPrice, basePrice, level)
		if ok and typeof(res) == "number" then
			return res
		end
	end
	return basePrice
end

local ROLL_UPGRADE_DATA_KEYS = {
	Luck = "FoodRollLuck",
	Speed = "FoodRollSpeed",
	Slots = "FoodRollSlots",
	Discount = "FoodRollDiscount",
}

local ROLL_UPGRADE_DEFAULT_ORDER = {
	"Luck",
	"Speed",
	"Slots",
	"Discount",
}

function Fn.getAvailableRollUpgrade()
	PlayerData = PlayerData or LocalPlayer:FindFirstChild("PlayerData")
	if not PlayerData or typeof(Mod.FoodRollConfig) ~= "table" then
		return nil, nil
	end
	local upgrades = safeGet(Mod.FoodRollConfig, "Upgrades")
	if typeof(upgrades) ~= "table" then
		return nil, nil
	end
	local rawOrder = safeGet(Mod.FoodRollConfig, "UpgradeOrder")
	local order = if typeof(rawOrder) == "table" and #rawOrder > 0 then rawOrder else ROLL_UPGRADE_DEFAULT_ORDER
	local cash = Fn.getCash()
	for _, statKey in ipairs(order) do
		local uDef = safeGet(upgrades, statKey)
		if typeof(uDef) == "table" then
			local dataKey = safeGet(uDef, "DataKey") or ROLL_UPGRADE_DATA_KEYS[statKey]
			local levels = safeGet(uDef, "Levels")
			local valObj = if typeof(dataKey) == "string" then PlayerData:FindFirstChild(dataKey) else nil
			if valObj and valObj:IsA("ValueBase") and typeof(valObj.Value) == "number" and typeof(levels) == "table" then
				local curLevel = math.max(1, math.floor(valObj.Value))
				local nextDef = safeGet(levels, curLevel + 1)
				local cost = typeof(nextDef) == "table" and safeGet(nextDef, "Cost")
				if isFiniteNumber(cost) and cost > 0 and cash >= cost then
					return statKey, cost
				end
			end
		end
	end
	return nil, nil
end

function Fn.lookupFoodInfo(foodName, allowFuzzy)
	if typeof(foodName) ~= "string" or foodName == "" then
		return nil
	end
	local norm = normalizeFoodKey(foodName)
	local low = string.lower(foodName)
	local lowNorm = string.lower(norm)

	local function cacheLookupEntry(targetKey, entry)
		local r = resolveRarityLabel(safeGet(entry, "Rarity") or safeGet(entry, "Tier") or safeGet(entry, "FoodRarity") or safeGet(entry, "Grade"))
		if r then
			local rank = Fn.getBalutRarityRank(r)
			local fpower = safeGet(entry, "AttractionPower") or safeGet(entry, "Power")
			local fodds = safeGet(entry, "Odds") or safeGet(entry, "Chance")
			local powerNum = if isFiniteNumber(fpower) then fpower else 0
			local oddsNum = if isFiniteNumber(fodds) then math.clamp(fodds, 0, 999999) else 0
			local score = (rank * 1000000000) + (powerNum * 1000000) + oddsNum
			recordFoodMetadata(targetKey, r, score, safeGet(entry, "Price"), true)
		end
	end

	if typeof(Mod.FoodConfig) == "table" then
		local legacyMap = safeGet(Mod.FoodConfig, "LEGACY")
		local candidates = { foodName }
		if norm ~= "" and norm ~= foodName then
			table.insert(candidates, norm)
		end
		if typeof(legacyMap) == "table" then
			local legacyExact = safeGet(legacyMap, foodName)
			if typeof(legacyExact) == "string" and legacyExact ~= "" then
				table.insert(candidates, legacyExact)
			end
			if norm ~= "" then
				local legacyNorm = safeGet(legacyMap, norm)
				if typeof(legacyNorm) == "string" and legacyNorm ~= "" and legacyNorm ~= legacyExact then
					table.insert(candidates, legacyNorm)
				end
			end
		end
		for _, fnName in ipairs({ "Get", "GetFood", "GetItem", "Find" }) do
			local getFn = safeGet(Mod.FoodConfig, fnName)
			if typeof(getFn) == "function" then
				for _, candidate in ipairs(candidates) do
					if typeof(candidate) == "string" and candidate ~= "" then
						local ok, food = pcall(getFn, candidate)
						if ok and typeof(food) == "table" and not isSignalLike(food) then
							cacheLookupEntry(foodName, food)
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
				cacheLookupEntry(foodName, direct)
				return direct
			end
			for k, v in pairs(foods) do
				if typeof(v) == "table" and not isSignalLike(v) then
					local vName = safeGet(v, "Name") or safeGet(v, "DisplayName") or safeGet(v, "Title") or (typeof(k) == "string" and k or nil)
					if typeof(vName) == "string" and (string.lower(vName) == low or (lowNorm ~= "" and string.lower(normalizeFoodKey(vName)) == lowNorm)) then
						cacheLookupEntry(foodName, v)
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

	if allowFuzzy == true then
		if Data.knownFoodKeysDirty then
			rebuildKnownFoodKeys()
		end
		for _, known in ipairs(Data.knownFoodKeysDesc) do
			local esc = known.lower:gsub("([^%w])", "%%%1")
			local pat = "%f[%w]" .. esc .. "%f[%W]"
			if low:find(pat) or (lowNorm ~= "" and lowNorm:find(pat)) then
				return {
					Name = if norm ~= "" then norm else foodName,
					Rarity = known.rarity,
					Price = Data.foodPriceMapLower[known.lower] or 0,
				}
			end
		end
	end

	return nil
end

function Fn.shouldBuyRolledFood(food, slotResult)
	if typeof(food) ~= "table" then
		return false
	end
	if safeGet(food, "EventOnly") or safeGet(food, "CreatorOnly") or safeGet(food, "Hidden") or safeGet(food, "RobuxOnly") then
		return false
	end
	local rawPrice = safeGet(food, "Price") or (typeof(slotResult) == "table" and safeGet(slotResult, "Price"))
	local price = if isFiniteNumber(rawPrice) then rawPrice else 0
	if price <= 0 then
		return false
	end
	local rarity = safeGet(food, "Rarity")
		or safeGet(food, "Tier")
		or safeGet(food, "FoodRarity")
		or (typeof(slotResult) == "table" and (safeGet(slotResult, "Rarity") or safeGet(slotResult, "Tier")))
	local resolvedRarity = resolveRarityLabel(rarity, false)
	if not resolvedRarity then
		return false
	end
	local minRank = Fn.getBalutRarityRank(State.buyMinRarity)
	local foodRank = Fn.getBalutRarityRank(resolvedRarity)
	return foodRank >= minRank
end

function Fn.getVendorItemKey(name)
	if typeof(name) ~= "string" then
		return ""
	end
	local norm = normalizeFoodKey(name)
	if norm ~= "" then
		return string.lower(norm)
	end
	return string.lower(name)
end

function Fn.shouldBuyVendorFood(food, fallbackName)
	if typeof(food) ~= "table" then
		return false
	end
	if safeGet(food, "Hidden") or safeGet(food, "RobuxOnly") or safeGet(food, "EventOnly") then
		return false
	end
	local rawPrice = safeGet(food, "Price") or safeGet(food, "Cost")
	local price = if isFiniteNumber(rawPrice) then rawPrice else 0
	if price <= 0 then
		return false
	end
	local fname = safeGet(food, "Name") or fallbackName
	if typeof(fname) == "string" and fname ~= "" then
		local isSoldFn = typeof(Mod.NightMarketConfig) == "table" and safeGetFn(Mod.NightMarketConfig, "IsSold")
		if isSoldFn then
			local okSold, sold = pcall(isSoldFn, fname)
			if okSold and sold == false then
				return false
			end
		end
	end
	if typeof(fname) == "string" and fname ~= "" then
		local itemKey = Fn.getVendorItemKey(fname)
		if State.vendorSoldOutItems[fname] or (itemKey ~= "" and State.vendorSoldOutItems[itemKey]) then
			return false
		end
	end
	local rawRarity = safeGet(food, "Rarity") or safeGet(food, "Tier") or safeGet(food, "FoodRarity")
	local resolvedRarity = resolveRarityLabel(rawRarity, false)
	if not resolvedRarity then
		return false
	end
	local minRank = Fn.getBalutRarityRank(State.vendorMinRarity)
	local foodRank = Fn.getBalutRarityRank(resolvedRarity)
	return foodRank >= minRank
end

function Fn.resetVendorSession(sessionKey)
	State.vendorSessionGen += 1
	table.clear(State.vendorPurchasedCounts)
	table.clear(State.vendorInitialStock)
	table.clear(State.vendorSoldOutItems)
	table.clear(State.vendorFailCounts)
	State.vendorInactiveHits = 0
	State.vendorNightDone = false
	State.vendorRestockKey = ""
	State.vendorRetryAfter = 0
	State.vendorWaitCashTarget = math.huge
end

function Fn.applyThrowSkipDurations(enable)
	if #Mod.throwTimerSnapshots == 0 and typeof(Mod.ThrowConfig) == "table" then
		captureThrowTimerSnapshots(Mod.ThrowConfig)
	end
	for _, entry in ipairs(Mod.throwTimerSnapshots) do
		if typeof(entry.tbl) == "table" then
			local targetVal = if enable then (if entry.key == "FLIGHT_TIME_MAX" then 0.002 else 0.001) else entry.val
			writeHookField(entry.tbl, entry.key, targetVal)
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
					elseif State.savedSkipSetting ~= nil then
						setFn(State.savedSkipSetting)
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

function Fn.skipEventCutscene()
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local gui = playerGui and playerGui:FindFirstChild("EventCutscene")
	if not gui then
		return false
	end
	local skipBtn = gui:FindFirstChild("Skip")
	if skipBtn and skipBtn:IsA("GuiButton") and skipBtn.Visible then
		local now = os.clock()
		if now - (Timers.lastEventCutsceneSkip or 0) >= 0.25 then
			Timers.lastEventCutsceneSkip = now
			fireGuiButton(skipBtn, false)
			return true
		end
	end
	return false
end

function Fn.triggerThrowGuiAction(forceGoBack)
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

	if not forceGoBack and not (Fn.isThrowWorkActive() or State.autoGoBackEnabled) then
		return
	end

	local minClickGap = if State.skipThrowEnabled then 0.14 else 0.22
	if (now - Timers.revealChoice) < minClickGap then
		return
	end

	local curChar = LocalPlayer.Character
	local heldTool = curChar and curChar:FindFirstChildWhichIsA("Tool")
	local heldAllowed = not (heldTool and Fn.isBalutTool(heldTool) and not Fn.isBalutToolAllowed(heldTool))
	local lastFoodAllowed = ThrowMeta.lastRevealFoodName == nil or Fn.isFoodNameAllowed(ThrowMeta.lastRevealFoodName, heldTool)
	local canChainAgain = (not forceGoBack)
		and Fn.isThrowWorkActive()
		and not Fn.hasInThrowOverride()
		and Fn.isAfkThrowWindowOpen(now)
		and heldAllowed
		and lastFoodAllowed
		and (Fn.pickBestBalutTool() ~= nil)

	local rawMinInt = typeof(Mod.ThrowConfig) == "table" and safeGet(Mod.ThrowConfig, "MIN_THROW_INTERVAL")
	local minInt = if isFiniteNumber(rawMinInt) and rawMinInt > 0 then rawMinInt else 3
	local maxWait = math.max(if State.skipThrowEnabled then 3.0 else 4.0, minInt + 1.5)
	local maxAgainTries = math.max(12, math.ceil(maxWait / minClickGap) + 2)
	local againStuck = ThrowMeta.revealAgainTries >= maxAgainTries or (now - ThrowMeta.revealShownAt) >= maxWait
	local againNode = choices:FindFirstChild("ThrowAgain")
	local backNode = choices:FindFirstChild("GoBack")
	local node = nil

	if canChainAgain and not againStuck then
		if againNode and againNode:IsA("GuiObject") and againNode.Visible then
			node = againNode
		elseif (now - ThrowMeta.revealShownAt) < 1.0 then
			return
		end
	end
	if not node then
		if (forceGoBack or State.autoGoBackEnabled or Fn.isThrowWorkActive()) and backNode and backNode:IsA("GuiObject") and backNode.Visible then
			node = backNode
		elseif canChainAgain and againNode and againNode:IsA("GuiObject") and againNode.Visible then
			node = againNode
		end
	end

	if not node then
		return
	end

	Timers.revealChoice = now
	if node.Name == "ThrowAgain" then
		ThrowMeta.revealAgainTries += 1
		Timers.lastAgainAt = now
		resetThrowRearmState()
	else
		ThrowMeta.revealShownAt = 0
		ThrowMeta.revealAgainTries = 0
		ThrowMeta.lastRevealFoodName = nil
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
	local rawAttrRarity = tool:GetAttribute("Rarity")
		or tool:GetAttribute("Tier")
		or tool:GetAttribute("FoodRarity")
	local toolName = tool.Name
	local cached = ToolInfoCache[tool]
	if cached
		and cached.version == Data.foodMetaVersion
		and cached.toolName == toolName
		and cached.attrName == rawAttrName
		and cached.attrRarity == rawAttrRarity
		and (cached.info.rarity ~= nil or (os.clock() - (cached.at or 0)) < 5.0) then
		return cached.info
	end

	local foodName = if typeof(rawAttrName) == "string" and rawAttrName ~= ""
		then rawAttrName
		else normalizeFoodKey(toolName)
	if foodName == "" then
		foodName = toolName
	end

	local normName = normalizeFoodKey(foodName)
	local lowName = string.lower(foodName)
	local lowNorm = string.lower(normName)

	local rarity = Data.foodRarityMap[foodName]
		or Data.foodRarityMapLower[lowName]
		or (normName ~= "" and Data.foodRarityMap[normName])
		or (lowNorm ~= "" and Data.foodRarityMapLower[lowNorm])
	local rarityFromTrusted = rarity ~= nil

	if not rarity then
		local info = Fn.lookupFoodInfo(foodName)
		if typeof(info) == "table" then
			local resolvedInfo = resolveRarityLabel(safeGet(info, "Rarity") or safeGet(info, "Tier") or safeGet(info, "FoodRarity") or safeGet(info, "Grade"))
			if resolvedInfo then
				rarity = resolvedInfo
				rarityFromTrusted = true
			end
		end
	end

	if not rarity and normName ~= "" and normName ~= foodName then
		local infoNorm = Fn.lookupFoodInfo(normName)
		if typeof(infoNorm) == "table" then
			local resolvedNorm = resolveRarityLabel(safeGet(infoNorm, "Rarity") or safeGet(infoNorm, "Tier") or safeGet(infoNorm, "FoodRarity") or safeGet(infoNorm, "Grade"))
			if resolvedNorm then
				rarity = resolvedNorm
				rarityFromTrusted = true
			end
		end
	end

	if not rarity then
		local resolvedAttr = resolveRarityLabel(rawAttrRarity, false)
		if resolvedAttr then
			rarity = resolvedAttr
			rarityFromTrusted = true
		end
	end

	if not rarity then
		local okAttrs, attrs = pcall(function()
			return tool:GetAttributes()
		end)
		if okAttrs and typeof(attrs) == "table" then
			for attrKey, attrVal in pairs(attrs) do
				local kl = string.lower(tostring(attrKey))
				if kl:find("rarity") or kl:find("tier") or (kl:find("grade") and not kl:find("upgrade")) then
					local resolved = resolveRarityLabel(attrVal, false)
					if resolved then
						rarity = resolved
						rarityFromTrusted = true
						break
					end
				elseif typeof(attrVal) == "string" and Data.BALUT_RARITY_BY_LOWER[string.lower(attrVal)] then
					rarity = Data.BALUT_RARITY_BY_LOWER[string.lower(attrVal)]
					rarityFromTrusted = true
					break
				end
			end
		end
	end

	if not rarity then
		for _, child in ipairs(tool:GetDescendants()) do
			if child:IsA("StringValue") then
				local cl = string.lower(child.Name)
				if cl:find("rarity") or cl:find("tier") or (cl:find("grade") and not cl:find("upgrade")) or Data.BALUT_RARITY_BY_LOWER[string.lower(child.Value)] then
					local resolved = resolveRarityLabel(child.Value, false)
					if resolved then
						rarity = resolved
						rarityFromTrusted = true
						break
					end
				end
			elseif child:IsA("TextLabel") and child.Text ~= "" then
				local cleanText = string.lower(child.Text:gsub("<[^>]+>", ""))
				for _, kw in ipairs(Data.rarityKeywordsDesc) do
					local esc = kw.lower:gsub("([^%w])", "%%%1")
					local pat = (if kw.lower:match("^%w") then "%f[%w]" else "") .. esc .. (if kw.lower:match("%w$") then "%f[%W]" else "")
					if cleanText:find(pat) then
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
		for _, textCandidate in ipairs({
			string.lower(foodName .. " " .. toolName),
			string.lower(tool.ToolTip or ""),
		}) do
			if textCandidate ~= "" then
				for _, kw in ipairs(Data.rarityKeywordsDesc) do
					local esc = kw.lower:gsub("([^%w])", "%%%1")
					local pat = (if kw.lower:match("^%w") then "%f[%w]" else "") .. esc .. (if kw.lower:match("%w$") then "%f[%W]" else "")
					if textCandidate:find(pat) then
						rarity = kw.name
						break
					end
				end
			end
			if rarity then
				break
			end
		end
	end

	local resultInfo
	if rarity then
		local rRank = Fn.getBalutRarityRank(rarity)
		if rarityFromTrusted and Data.foodRarityMapLower[lowName] == nil then
			recordFoodMetadata(foodName, rarity, rRank * 1000000000, nil, true)
		end
		local score = Data.foodScoreMap[foodName]
			or Data.foodScoreMapLower[lowName]
			or (normName ~= "" and Data.foodScoreMap[normName])
			or (lowNorm ~= "" and Data.foodScoreMapLower[lowNorm])
			or (rRank * 1000000000)

		resultInfo = {
			tool = tool,
			name = foodName,
			rarity = rarity,
			rank = rRank,
			score = score,
		}
	else
		resultInfo = {
			tool = tool,
			name = foodName,
			rarity = nil,
			rank = math.huge,
			score = 0,
		}
	end

	ToolInfoCache[tool] = {
		version = Data.foodMetaVersion,
		toolName = toolName,
		attrName = rawAttrName,
		attrRarity = rawAttrRarity,
		info = resultInfo,
		at = os.clock(),
	}
	return resultInfo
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

function Fn.isFoodNameAllowed(foodName, heldTool)
	if Fn.shouldUseNightBestBalut() then
		return true
	end
	local maxRank = Fn.getBalutRarityRank(State.dayMaxRarity)
	if typeof(foodName) == "string" and foodName ~= "" then
		local info = Fn.lookupFoodInfo(foodName)
		if typeof(info) ~= "table" then
			return false
		end
		local rarity = resolveRarityLabel(safeGet(info, "Rarity") or safeGet(info, "Tier") or safeGet(info, "FoodRarity") or safeGet(info, "Grade"), false)
		if not rarity then
			return false
		end
		return Fn.getBalutRarityRank(rarity) <= maxRank
	end
	if heldTool and Fn.isBalutTool(heldTool) then
		return Fn.isBalutToolAllowed(heldTool)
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
				if child:IsA("Tool") and child:GetAttribute("SeedTool") then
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
	end

	return if bestInfo then bestInfo.tool else nil, bestInfo
end

function Fn.isThrowWorkActive()
	if State.fullAfkEnabled then
		return State.afkPhase == "Throw"
	end
	return State.autoThrowEnabled or Fn.isNightThrowOverrideActive()
end

function Fn.enforceAllowedEquippedBalut(charOverride)
	if not Fn.isThrowWorkActive() or Fn.hasActivePriorityOverride() then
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
	local now = os.clock()

	if bestTool == nil then
		local hadBalut = false
		for _, child in ipairs(character:GetChildren()) do
			if child:IsA("Tool") and Fn.isBalutTool(child) then
				hadBalut = true
				if backpack then
					pcall(function()
						child.Parent = backpack
					end)
				end
			end
		end
		if hadBalut and humanoid then
			pcall(function()
				humanoid:UnequipTools()
			end)
		end
		return
	end

	if bestTool.Parent ~= character and humanoid and backpack and bestTool.Parent == backpack then
		for _, child in ipairs(character:GetChildren()) do
			if child:IsA("Tool") and child ~= bestTool and Fn.isBalutTool(child) and not Fn.isBalutToolAllowed(child) then
				pcall(function()
					child.Parent = backpack
				end)
			end
		end
		if (now - Timers.lastEquipAt) >= 0.16 then
			Timers.lastEquipAt = now
			pcall(function()
				humanoid:EquipTool(bestTool)
			end)
		end
		return
	end

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") and child ~= bestTool and Fn.isBalutTool(child) and backpack then
			pcall(function()
				child.Parent = backpack
			end)
		end
	end
end

function Fn.bindCharacterWatchers(character)
	disconnectCharConnections()
	local benchConn = trackConnection(character:GetAttributeChangedSignal("BenchPress"), function()
		task.defer(function()
			if isAlive() then
				Fn.enforceBenchShiftUnlock(character)
			end
		end)
	end)
	if benchConn ~= nil then
		table.insert(charConnections, benchConn)
	end
	local childConn = trackConnection(character.ChildAdded, function(child)
		if child:IsA("Tool") and isAlive() then
			task.defer(function()
				if isAlive() then
					Fn.enforceAllowedEquippedBalut(character)
				end
			end)
		end
	end)
	if childConn ~= nil then
		table.insert(charConnections, childConn)
	end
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

function Fn.getThrowPadRearmPoint(pad, character)
	local dir = Fn.getThrowLineDirection(pad)
	local flatDir = Vector3.new(dir.X, 0, dir.Z)
	if flatDir.Magnitude < 0.01 then
		flatDir = Vector3.new(0, 0, -1)
	else
		flatDir = flatDir.Unit
	end
	local right = Vector3.new(-flatDir.Z, 0, flatDir.X)
	local padRight = pad.CFrame.RightVector
	local padLook = pad.CFrame.LookVector
	local halfX = math.max(pad.Size.X, 2) * 0.5
	local halfZ = math.max(pad.Size.Z, 2) * 0.5
	local idx = (State.rearmDirIndex or 0) % 3
	local chosenDir = if idx == 0 then -flatDir
		elseif idx == 1 then right
		else -right
	local extent = math.abs(padRight:Dot(chosenDir)) * halfX + math.abs(padLook:Dot(chosenDir)) * halfZ
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local y = if root then root.Position.Y else (pad.Position.Y + pad.Size.Y * 0.5 + 2)
	local margin = 6.0
	local candidate = Vector3.new(pad.Position.X + chosenDir.X * (extent + margin), y, pad.Position.Z + chosenDir.Z * (extent + margin))
	if Fn.isOnPad(pad, candidate) then
		margin += 3.5
		candidate = Vector3.new(pad.Position.X + chosenDir.X * (extent + margin), y, pad.Position.Z + chosenDir.Z * (extent + margin))
	end
	return candidate
end

local _nightVendorCache = { part = nil, prompt = nil, at = 0, missAt = 0 }
local HookedVendorRemotes = setmetatable({}, { __mode = "k" })
local VendorWatchStarted = false
local VendorChangedHooked = false

function Fn.getVendorRemainingSeconds()
	local rem = Workspace:GetAttribute("VendorRemainingSeconds")
	if isFiniteNumber(rem) then
		return rem
	end
	return 0
end

function Fn.isVendorWindowOpen()
	return Fn.isNightActive() or Fn.getVendorRemainingSeconds() > 0
end

function Fn.findNightVendorRoot()
	local now = os.clock()
	if _nightVendorCache.part and _nightVendorCache.prompt and (now - _nightVendorCache.at) < 5 then
		if _nightVendorCache.part:IsDescendantOf(Workspace) and _nightVendorCache.prompt:IsDescendantOf(Workspace) then
			return _nightVendorCache.part, _nightVendorCache.prompt
		end
	end
	if not Fn.isVendorWindowOpen() then
		return nil, nil
	end
	if (now - _nightVendorCache.missAt) < 5.0 then
		return nil, nil
	end
	local rawPrompt = typeof(Mod.NightMarketConfig) == "table" and safeGet(Mod.NightMarketConfig, "PROMPT_NAME")
	local promptName = if typeof(rawPrompt) == "string" and rawPrompt ~= "" then rawPrompt else "VendorPrompt"
	local foundPart, foundPrompt = nil, nil
	pcall(function()
		for _, rig in ipairs(CollectionService:GetTagged("VendorRig")) do
			if rig:IsA("Model") and rig:IsDescendantOf(Workspace) then
				local prompt = rig:FindFirstChild(promptName, true)
				if prompt and prompt:IsA("ProximityPrompt") then
					local parent = prompt.Parent
					local root = if parent and parent:IsA("BasePart")
						then parent
						else (rig.PrimaryPart or rig:FindFirstChild("HumanoidRootPart") or rig:FindFirstChildWhichIsA("BasePart"))
					if root then
						foundPart = root
						foundPrompt = prompt
						break
					end
				end
			end
		end
	end)
	if not (foundPart and foundPrompt) then
		pcall(function()
			for _, obj in ipairs(Workspace:GetDescendants()) do
				if obj:IsA("ProximityPrompt") and obj.Name == promptName then
					local parent = obj.Parent
					if parent and parent:IsA("BasePart") then
						foundPart = parent
						foundPrompt = obj
						break
					elseif parent and parent:IsA("Model") then
						local root = parent.PrimaryPart or parent:FindFirstChild("HumanoidRootPart") or parent:FindFirstChildWhichIsA("BasePart")
						if root then
							foundPart = root
							foundPrompt = obj
							break
						end
					end
				end
			end
		end)
	end
	if foundPart and foundPrompt then
		_nightVendorCache.part = foundPart
		_nightVendorCache.prompt = foundPrompt
		_nightVendorCache.at = now
		_nightVendorCache.missAt = 0
		return foundPart, foundPrompt
	end
	_nightVendorCache.part = nil
	_nightVendorCache.prompt = nil
	_nightVendorCache.missAt = now
	return nil, nil
end

function Fn.isNightVendorActive()
	return Fn.isVendorWindowOpen() and State.autoNightVendorEnabled and not State.vendorNightDone
end

function Fn.setupVendorListeners()
	if VendorChangedHooked and VendorWatchStarted then
		return
	end
	if not VendorChangedHooked then
		local changedEv = NetFolder:FindFirstChild("RE/VendorChanged") or NetFolder:FindFirstChild("VendorChanged")
		if changedEv and changedEv:IsA("RemoteEvent") then
			VendorChangedHooked = true
			if not HookedVendorRemotes[changedEv] then
				HookedVendorRemotes[changedEv] = true
				trackConnection(changedEv.OnClientEvent, function()
			if not isAlive() then
				return
			end
			_nightVendorCache.part = nil
			_nightVendorCache.prompt = nil
			_nightVendorCache.at = 0
			_nightVendorCache.missAt = 0
			Fn.resetVendorSession("changed_" .. tostring(math.floor(os.clock())))
			State.vendorBusy = false
			Timers.nightVendorCheck = 0
					Fn.stopWalk("NightVendor")
				end)
			end
		end
	end
	if VendorWatchStarted then
		return
	end
	VendorWatchStarted = true
	State.vendorLastRemaining = Fn.getVendorRemainingSeconds()
	trackConnection(Workspace:GetAttributeChangedSignal("VendorRemainingSeconds"), function()
		if not isAlive() then
			return
		end
		local rem = Fn.getVendorRemainingSeconds()
		local prev = State.vendorLastRemaining or 0
		State.vendorLastRemaining = rem
		if prev <= 0 and rem > 0 then
			_nightVendorCache.part = nil
			_nightVendorCache.prompt = nil
			_nightVendorCache.at = 0
			_nightVendorCache.missAt = 0
			Fn.resetVendorSession("vendor_" .. tostring(math.floor(os.clock())))
			Timers.nightVendorCheck = 0
		elseif prev > 0 and rem <= 0 and not Fn.isNightActive() then
			State.vendorBusy = false
			Fn.resetVendorSession("")
			Fn.stopWalk("NightVendor")
		end
	end)
	trackConnection(CollectionService:GetInstanceAddedSignal("VendorRig"), function()
		if not isAlive() then
			return
		end
		_nightVendorCache.at = 0
		_nightVendorCache.missAt = 0
	end)
	trackConnection(CollectionService:GetInstanceRemovedSignal("VendorRig"), function(inst)
		if not isAlive() then
			return
		end
		if _nightVendorCache.part and (inst == _nightVendorCache.part or _nightVendorCache.part:IsDescendantOf(inst)) then
			_nightVendorCache.part = nil
			_nightVendorCache.prompt = nil
			_nightVendorCache.at = 0
			_nightVendorCache.missAt = 0
		end
	end)
end

local function extractVendorRestockKey(vendorInfo)
	if typeof(vendorInfo) ~= "table" then
		return ""
	end
	for _, k in ipairs({ "RefreshAt", "RestockAt", "Cycle", "CycleId", "NightId", "SessionId", "Id", "Seed", "ExpiresAt", "NextRefresh" }) do
		local v = safeGet(vendorInfo, k)
		if v ~= nil and (typeof(v) == "number" or typeof(v) == "string") then
			return k .. ":" .. tostring(v)
		end
	end
	return ""
end

local function interpretVendorBuyResult(ok, res, msg, cashBefore, cashAfter)
	if not ok then
		return "fail"
	end
	local lowerMsg = ""
	if typeof(res) == "boolean" then
		if res == true then
			return "ok"
		end
		if typeof(msg) == "string" then
			lowerMsg = string.lower(msg)
		end
	elseif typeof(res) == "table" then
		local flag = safeGet(res, "Success")
		if flag == nil then
			flag = safeGet(res, "Ok")
		end
		if flag == nil then
			flag = safeGet(res, "Bought")
		end
		local rawMsg = safeGet(res, "Message") or safeGet(res, "Reason") or safeGet(res, "Error") or msg
		if typeof(rawMsg) == "string" then
			lowerMsg = string.lower(rawMsg)
		end
		if flag == true then
			return "ok"
		end
		if flag == nil and cashAfter < cashBefore then
			return "ok"
		end
	elseif typeof(res) == "string" then
		lowerMsg = string.lower(res)
	elseif res == nil then
		if cashAfter < cashBefore then
			return "ok"
		end
		return "fail"
	end

	if lowerMsg ~= "" then
		if lowerMsg:find("sold out") or lowerMsg:find("out of stock") or lowerMsg:find("no stock") or lowerMsg:find("already own") or lowerMsg:find("already bought") or lowerMsg:find("stock left") or lowerMsg:find("0 left") then
			return "sold_out"
		end
		if lowerMsg:find("cash") or lowerMsg:find("money") or lowerMsg:find("afford") or lowerMsg:find("enough") or lowerMsg:find("fund") or lowerMsg:find("coin") or lowerMsg:find("broke") then
			return "no_cash"
		end
		if lowerMsg:find("invalid") or lowerMsg:find("unknown") or lowerMsg:find("not found") or lowerMsg:find("bad ") then
			return "invalid_arg"
		end
	end

	if cashAfter < cashBefore then
		return "ok"
	end
	return "fail"
end

local function findVendorResponseItem(vendorTable, targetName)
	local items = safeGet(vendorTable, "Items")
	if typeof(items) ~= "table" then
		return nil
	end
	local targetKey = Fn.getVendorItemKey(targetName)
	for _, entry in pairs(items) do
		if typeof(entry) == "table" then
			local ename = safeGet(entry, "Name")
			if typeof(ename) == "string" and Fn.getVendorItemKey(ename) == targetKey then
				return entry
			end
		end
	end
	return nil
end

local function interpretVendorBuyResponse(ok, res, msg, itemName, prevLeft, cashBefore, cashAfter)
	if ok and typeof(res) == "table" and typeof(safeGet(res, "Items")) == "table" then
		if safeGet(res, "Active") == false then
			return "inactive", 0
		end
		local updated = findVendorResponseItem(res, itemName)
		if typeof(updated) == "table" then
			local newStock = safeGet(updated, "Stock")
			if isFiniteNumber(newStock) then
				local cleanStock = math.max(0, math.floor(newStock))
				if cleanStock < prevLeft then
					return "ok", cleanStock
				end
				if cleanStock <= 0 then
					return "sold_out", 0
				end
				if cashAfter < cashBefore then
					return "ok", cleanStock
				end
				return "fail", cleanStock
			end
		elseif cashAfter < cashBefore then
			return "ok", 0
		end
	end
	return interpretVendorBuyResult(ok, res, msg, cashBefore, cashAfter), nil
end

local function extractVendorEntryData(key, entry)
	local itemName = nil
	local rawId = nil
	local soldOutFlag = false
	local remaining = nil
	local maxStock = nil
	local serverBought = nil
	local entryPrice = nil
	local entryRarity = nil
	local entryHidden = false
	local entryRobux = false
	local entryEventOnly = false

	if typeof(entry) == "string" then
		itemName = entry
		rawId = entry
	elseif typeof(entry) == "table" and not isSignalLike(entry) then
		rawId = safeGet(entry, "Id")
		itemName = safeGet(entry, "Name")
			or safeGet(entry, "FoodName")
			or safeGet(entry, "ItemName")
			or safeGet(entry, "Title")
			or rawId
			or (typeof(key) == "string" and key or nil)
		soldOutFlag = safeGet(entry, "SoldOut") == true
			or safeGet(entry, "OutOfStock") == true
			or safeGet(entry, "Owned") == true
		remaining = safeGet(entry, "Remaining")
		if typeof(remaining) ~= "number" then remaining = safeGet(entry, "Stock") end
		if typeof(remaining) ~= "number" then remaining = safeGet(entry, "Left") end
		if typeof(remaining) ~= "number" then remaining = safeGet(entry, "Quantity") end
		if typeof(remaining) ~= "number" then remaining = safeGet(entry, "Count") end
		if typeof(remaining) ~= "number" then remaining = safeGet(entry, "Amount") end
		maxStock = safeGet(entry, "MaxStock") or safeGet(entry, "Max") or safeGet(entry, "Limit") or safeGet(entry, "TotalStock")
		serverBought = safeGet(entry, "Bought") or safeGet(entry, "Purchased")
		entryPrice = safeGet(entry, "Price") or safeGet(entry, "Cost")
		entryRarity = safeGet(entry, "Rarity") or safeGet(entry, "Tier") or safeGet(entry, "FoodRarity")
		entryHidden = safeGet(entry, "Hidden") == true
		entryRobux = safeGet(entry, "RobuxOnly") == true
		entryEventOnly = safeGet(entry, "EventOnly") == true
	end

	if typeof(itemName) ~= "string" or itemName == "" then
		return nil
	end

	local itemKey = Fn.getVendorItemKey(itemName)
	local baseFood = Fn.lookupFoodInfo(itemName)
	local basePrice = typeof(baseFood) == "table" and (safeGet(baseFood, "Price") or safeGet(baseFood, "Cost")) or nil
	local mergedFood = {
		Name = itemName,
		Price = if isFiniteNumber(entryPrice) then entryPrice elseif isFiniteNumber(basePrice) then basePrice else 0,
		Rarity = resolveRarityLabel(entryRarity, false)
			or (typeof(baseFood) == "table" and resolveRarityLabel(safeGet(baseFood, "Rarity") or safeGet(baseFood, "Tier") or safeGet(baseFood, "FoodRarity"), false))
			or nil,
		Hidden = entryHidden or (typeof(baseFood) == "table" and safeGet(baseFood, "Hidden") == true),
		RobuxOnly = entryRobux or (typeof(baseFood) == "table" and safeGet(baseFood, "RobuxOnly") == true),
		EventOnly = entryEventOnly or (typeof(baseFood) == "table" and safeGet(baseFood, "EventOnly") == true),
	}

	if State.vendorInitialStock[itemKey] == nil then
		if isFiniteNumber(maxStock) then
			State.vendorInitialStock[itemKey] = maxStock
		elseif isFiniteNumber(remaining) then
			State.vendorInitialStock[itemKey] = remaining
		end
	end

	local hasStockInfo = false
	local avail
	if soldOutFlag then
		hasStockInfo = true
		avail = 0
	elseif isFiniteNumber(remaining) then
		hasStockInfo = true
		avail = math.max(0, math.floor(remaining))
	elseif isFiniteNumber(maxStock) and isFiniteNumber(serverBought) then
		hasStockInfo = true
		avail = math.max(0, math.floor(maxStock - serverBought))
	elseif isFiniteNumber(State.vendorInitialStock[itemKey]) then
		hasStockInfo = true
		avail = math.max(0, math.floor(State.vendorInitialStock[itemKey] - (State.vendorPurchasedCounts[itemKey] or 0)))
	else
		avail = 10
	end

	return {
		key = key,
		itemKey = itemKey,
		name = itemName,
		rawId = rawId,
		food = mergedFood,
		price = if typeof(mergedFood.Price) == "number" then mergedFood.Price else 0,
		rank = Fn.getBalutRarityRank(mergedFood.Rarity),
		avail = avail,
		hasStock = hasStockInfo,
	}
end

function Fn.fireEquipBestPets()
	local animalsCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "Animals")
	local equipBestDef = typeof(animalsCfg) == "table" and safeGet(animalsCfg, "EquipBestAnimals")
	local remoteName = (typeof(equipBestDef) == "table" and safeGet(equipBestDef, "Name")) or "EquipBestAnimals"
	Fn.fireRemoteByName(remoteName)
end

local OpenedChristmasRefs = setmetatable({}, { __mode = "k" })
local FailedSantaUntil = setmetatable({}, { __mode = "k" })
local HookedSantaFolders = setmetatable({}, { __mode = "k" })
local SantaFirstSeenAt = setmetatable({}, { __mode = "k" })
local SantaWatcherStarted = false
local SantaWakeSignal = false
local SANTA_OPEN_SETTLE_DELAY = 1.0
local SANTA_FALLBACK_DROP_WAIT = 1.5
local SANTA_PROMPT_WAIT_TIMEOUT = 2.0
local SANTA_POST_PROMPT_WAIT = 0.4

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
	if isFiniteNumber(dropAt) and isFiniteNumber(fallTime) then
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
	local lifetime = if isFiniteNumber(rawLifetime) and rawLifetime > 0 then rawLifetime else 45
	local now = Workspace:GetServerTimeNow()
	local clockNow = os.clock()

	for _, child in ipairs(santaFolder:GetChildren()) do
		local retryAt = FailedSantaUntil[child]
		if child:IsA("BasePart") and (not sessionSkipped or not sessionSkipped[child]) and (not retryAt or clockNow >= retryAt) and not Fn.isSantaGiftOpened(child) then
			if SantaFirstSeenAt[child] == nil then
				SantaFirstSeenAt[child] = clockNow
			end
			local landTime = Fn.getSantaGiftLandTime(child)
			if landTime == 0 or now < landTime + lifetime + 2 then
				local prompt = child:FindFirstChildOfClass("ProximityPrompt") or child:FindFirstChildWhichIsA("ProximityPrompt", true)
				table.insert(targets, {
					part = child,
					prompt = prompt,
					landTime = landTime,
					seenAt = SantaFirstSeenAt[child],
				})
			end
		end
	end

	return targets
end

function Fn.walkToSantaTarget(targetPart, stopRange, maxTime)
	local deadline = os.clock() + (maxTime or 25)
	while os.clock() < deadline do
		if not isAlive() or not State.autoPresentEnabled or Fn.isUlanActive() then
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

		if Fn.isOnBench() then
			Fn.exitBenchAndStepOff("Santa", targetPart.Position, function()
				return State.autoPresentEnabled and not Fn.isUlanActive()
			end)
			task.wait(0.08)
			continue
		end

		local goal = Vector3.new(targetPart.Position.X, root.Position.Y, targetPart.Position.Z)
		Fn.updateStatusReadout("Auto Present")
		if Fn.stepWalkTo(goal, stopRange, "Santa", 95) then
			Fn.stopWalk("Santa")
			return true
		end
		task.wait(0.05)
	end

	Fn.stopWalk("Santa")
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
	local fallbackHold = if isFiniteNumber(prompt.HoldDuration) then prompt.HoldDuration else 0.4
	local holdDur = math.max(0, if isFiniteNumber(rawHold) then rawHold else fallbackHold)

	pcall(function()
		prompt.Enabled = true
		prompt.RequiresLineOfSight = false
	end)

	if attempt == 1 and typeof(fireproximityprompt) == "function" then
		local okFire = pcall(fireproximityprompt, prompt)
		if okFire then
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
	if State.christmasBusy or Fn.isUlanActive() then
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
		if Fn.getThrowPhase() ~= "Idle" then
			local exitDeadline = os.clock() + 2.5
			while Fn.getThrowPhase() ~= "Idle" and os.clock() < exitDeadline do
				if not isAlive() or not State.autoPresentEnabled or Fn.isUlanActive() then
					return
				end
				Fn.abortAimStance()
				Fn.triggerThrowGuiAction(true)
				task.wait(0.2)
			end
			if Fn.getThrowPhase() ~= "Idle" then
				return
			end
		end
		Fn.stopWalk("EventGame")
		Fn.stopWalk("SantaWish")
		Fn.stopWalk("Aguinaldo")
		Fn.stopWalk("BalutRain")
		Fn.stopWalk("NightVendor")
		Fn.stopWalk("Throw")
		Fn.stopWalk("ThrowRearm")
		Fn.stopWalk("Bench")
		Fn.stopWalk("Roll")

		if Fn.isOnBench() then
			Fn.exitBenchAndStepOff("Santa", nil, function()
				return State.autoPresentEnabled and not Fn.isUlanActive()
			end)
		end

		local rawActDist = typeof(Mod.SantaConfig) == "table" and safeGet(Mod.SantaConfig, "ACTIVATION_DISTANCE")
		local actDist = if typeof(rawActDist) == "number" then rawActDist else 11
		local stopRange = math.max(4.5, actDist - 4.5)

		while isAlive() and State.autoPresentEnabled and not Fn.isUlanActive() do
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
			local clkNow = os.clock()
			table.sort(targets, function(a, b)
				local aReady = if a.landTime > 0 then now >= (a.landTime + SANTA_OPEN_SETTLE_DELAY) else (clkNow - (a.seenAt or clkNow)) >= SANTA_FALLBACK_DROP_WAIT
				local bReady = if b.landTime > 0 then now >= (b.landTime + SANTA_OPEN_SETTLE_DELAY) else (clkNow - (b.seenAt or clkNow)) >= SANTA_FALLBACK_DROP_WAIT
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

			if not isAlive() or not State.autoPresentEnabled or Fn.isUlanActive() then
				break
			end
			if not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
				continue
			end

			local liveLandTime = target.landTime
			local seenAt = target.seenAt or os.clock()
			local dropDeadline = os.clock() + 12
			while isAlive() and State.autoPresentEnabled and not Fn.isUlanActive() and target.part.Parent and not Fn.isSantaGiftOpened(target.part) do
				local curLand = Fn.getSantaGiftLandTime(target.part)
				if curLand > 0 then
					liveLandTime = curLand
				end
				local serverNow = Workspace:GetServerTimeNow()
				local waitNow = os.clock()
				local rem = if liveLandTime > 0
					then (liveLandTime + SANTA_OPEN_SETTLE_DELAY) - serverNow
					else SANTA_FALLBACK_DROP_WAIT - (waitNow - seenAt)
				if rem <= 0 or waitNow >= dropDeadline then
					break
				end
				Fn.updateStatusReadout("Auto Present (Drop Wait)")
				task.wait(math.min(0.2, math.max(0.05, rem)))
			end

			local prompt = target.prompt
			if not (prompt and prompt.Parent) then
				local promptDeadline = os.clock() + SANTA_PROMPT_WAIT_TIMEOUT
				while isAlive() and State.autoPresentEnabled and not Fn.isUlanActive() and target.part.Parent and not Fn.isSantaGiftOpened(target.part) do
					prompt = target.part:FindFirstChildOfClass("ProximityPrompt") or target.part:FindFirstChildWhichIsA("ProximityPrompt", true)
					if (prompt and prompt.Parent) or os.clock() >= promptDeadline then
						break
					end
					task.wait(0.1)
				end
			end

			if not isAlive() or not State.autoPresentEnabled or Fn.isUlanActive() then
				break
			end
			character = LocalPlayer.Character
			humanoid = character and character:FindFirstChildOfClass("Humanoid")
			root = character and character:FindFirstChild("HumanoidRootPart")
			if not (humanoid and root and humanoid.Health > 0) or not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
				continue
			end

			local flatAfter = ((root.Position - target.part.Position) * Vector3.new(1, 0, 1)).Magnitude
			if flatAfter > stopRange then
				Fn.walkToSantaTarget(target.part, stopRange, math.clamp(flatAfter / 10 + 6, 6, 15))
				if not isAlive() or not State.autoPresentEnabled or Fn.isUlanActive() then
					break
				end
				character = LocalPlayer.Character
				humanoid = character and character:FindFirstChildOfClass("Humanoid")
				root = character and character:FindFirstChild("HumanoidRootPart")
			end
			if not (humanoid and root and humanoid.Health > 0) or not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
				continue
			end

			Fn.updateStatusReadout("Auto Present")
			if (root.Position - target.part.Position).Magnitude <= actDist + 2.0 then
				for attempt = 1, 3 do
					if not isAlive() or not State.autoPresentEnabled or Fn.isUlanActive() or not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
						break
					end
					local fired = Fn.triggerSantaPrompt(target.part, prompt, attempt)
					task.wait(if fired then SANTA_POST_PROMPT_WAIT else 0.15)
					if Fn.isSantaGiftOpened(target.part) then
						break
					end
				end

				if Fn.isSantaGiftOpened(target.part) then
					collected += 1
				else
					sessionSkipped[target.part] = true
					FailedSantaUntil[target.part] = os.clock() + 5
				end
			else
				sessionSkipped[target.part] = true
				FailedSantaUntil[target.part] = os.clock() + 5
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
	trackConnection(folder.ChildAdded, function(child)
		if isAlive() then
			if typeof(child) == "Instance" and child:IsA("BasePart") and SantaFirstSeenAt[child] == nil then
				SantaFirstSeenAt[child] = os.clock()
			end
			SantaWakeSignal = true
		end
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
		if not isAlive() then
			return
		end
		local rawFolder = typeof(Mod.SantaConfig) == "table" and safeGet(Mod.SantaConfig, "FOLDER")
		local folderName = if typeof(rawFolder) == "string" and rawFolder ~= "" then rawFolder else "SantaGifts"
		if child.Name == folderName then
			Fn.bindSantaFolder(child)
			SantaWakeSignal = true
		end
	end)

	task.spawn(function()
		local lastErrAt = 0
		while isAlive() do
			local okWatch, errWatch = pcall(function()
				local f = Fn.getSantaGiftsFolder()
				if f then
					Fn.bindSantaFolder(f)
				end
				if State.autoPresentEnabled and not State.christmasBusy and not Fn.isUlanActive() and isAlive() then
					if SantaWakeSignal or #Fn.findChristmasWorldTargets() > 0 then
						SantaWakeSignal = false
						Fn.collectChristmasWorldTargets()
					end
				end
			end)
			if not okWatch and (os.clock() - lastErrAt) >= 5 then
				lastErrAt = os.clock()
				warn("SantaWatcher: " .. tostring(errWatch))
			end
			task.wait(0.45)
		end
		SantaWatcherStarted = false
	end)
end

local ActiveUlanDrops = {}
local UlanCatchTimes = {}
local UlanCaughtAt = {}
local lastUlanPollErrAt = 0
local ulanPolling = false
local lastUlanDropKey = nil
local HookedUlanRemotes = setmetatable({}, { __mode = "k" })
local UlanDropHooked = false
local UlanCaughtHooked = false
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
	local landTs = if isFiniteNumber(landsAt) then landsAt else now
	local goneTs = landTs + lifetime
	if now >= goneTs then
		return
	end

	local key = tostring(id)
	local seenAt = os.clock()
	local existing = ActiveUlanDrops[key]
	if existing then
		existing.pos = pos
		existing.tierId = tierId or existing.tierId
		existing.landsAt = landTs
		existing.goneAt = goneTs
		existing.seenAt = seenAt
	else
		ActiveUlanDrops[key] = {
			rawId = id,
			pos = pos,
			tierId = tostring(tierId or "Balut"),
			landsAt = landTs,
			goneAt = goneTs,
			seenAt = seenAt,
			lastAsk = 0,
			askCount = 0,
		}
	end
end

local function removeUlanDropById(id)
	if id ~= nil then
		local key = tostring(id)
		ActiveUlanDrops[key] = nil
		UlanCaughtAt[key] = os.clock()
	end
end

local function isUlanEventRunning()
	local rsActive = ReplicatedStorage:FindFirstChild("ActiveEvents")
	if rsActive and rsActive:FindFirstChild("UlanNgBalut") ~= nil then
		return true
	end
	local functional = Workspace:FindFirstChild("Functional")
	local wsActive = functional and functional:FindFirstChild("ActiveEvents")
	return wsActive ~= nil and wsActive:FindFirstChild("UlanNgBalut") ~= nil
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
	if UlanDropHooked and UlanCaughtHooked then
		return
	end
	local rem = discoverUlanRemotes()
	if not UlanDropHooked then
		local dropEv = NetFolder:FindFirstChild("RE/" .. rem.drop) or NetFolder:FindFirstChild(rem.drop)
		if dropEv and dropEv:IsA("RemoteEvent") then
			UlanDropHooked = true
			if not HookedUlanRemotes[dropEv] then
				HookedUlanRemotes[dropEv] = true
				trackConnection(dropEv.OnClientEvent, function(id, pos, tierId, landsAt)
					if isAlive() then
						registerUlanDrop(id, pos, tierId, landsAt)
					end
				end)
			end
		end
	end

	if not UlanCaughtHooked then
		local caughtEv = NetFolder:FindFirstChild("RE/" .. rem.caught) or NetFolder:FindFirstChild(rem.caught)
		if caughtEv and caughtEv:IsA("RemoteEvent") then
			UlanCaughtHooked = true
			if not HookedUlanRemotes[caughtEv] then
				HookedUlanRemotes[caughtEv] = true
				trackConnection(caughtEv.OnClientEvent, function(id)
					if isAlive() then
						removeUlanDropById(id)
					end
				end)
			end
		end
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
		if typeof(drop) ~= "table" or typeof(drop.goneAt) ~= "number" or now >= drop.goneAt then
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
		table.clear(UlanCaughtAt)
		lastUlanDropKey = nil
		Fn.stopWalk("BalutRain")
		return 0
	end

	if State.santaWishBusy or State.aguinaldoBusy or State.eventGamesBusy then
		Fn.stopWalk("BalutRain")
		return 0
	end
	if State.christmasBusy then
		Fn.stopWalk("Santa")
	end
	if Fn.getThrowPhase() ~= "Idle" then
		Fn.abortAimStance()
		Fn.triggerThrowGuiAction(true)
		return 0
	end

	local rem = discoverUlanRemotes()
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and humanoid.Health > 0) then
		return 0
	end

	if Fn.isOnBench() then
		Fn.exitBenchAndStepOff("BalutRain", nil, function()
			return State.autoBalutRainEnabled
		end)
		return 0
	end

	local now = Workspace:GetServerTimeNow()
	local hasAny = false
	for k, drop in pairs(ActiveUlanDrops) do
		if typeof(drop) ~= "table" or typeof(drop.goneAt) ~= "number" or now >= drop.goneAt then
			ActiveUlanDrops[k] = nil
		else
			hasAny = true
		end
	end

	local pollInterval = if hasAny then 2.0 else 0.75
	local pollStart = os.clock()
	if not ulanPolling and pollStart - Timers.ulanPoll >= pollInterval then
		ulanPolling = true
		Timers.ulanPoll = pollStart
		task.spawn(function()
			local okPoll, errPoll = pcall(function()
				local ok, drops = Fn.invokeRemoteByName(rem.getDrops)
				if not isAlive() or not State.autoBalutRainEnabled or not isUlanEventRunning() then
					return
				end
				for ck, ts in pairs(UlanCaughtAt) do
					if (pollStart - ts) >= 30 then
						UlanCaughtAt[ck] = nil
					end
				end
				if ok and typeof(drops) == "table" then
					local validKeys = {}
					for _, tuple in ipairs(drops) do
						if typeof(tuple) == "table" and tuple[1] ~= nil and typeof(tuple[2]) == "Vector3" then
							local dropKey = tostring(tuple[1])
							if (UlanCaughtAt[dropKey] or 0) < pollStart then
								validKeys[dropKey] = true
								registerUlanDrop(tuple[1], tuple[2], tuple[3], tuple[4])
							end
						end
					end
					for k, drop in pairs(ActiveUlanDrops) do
						if not validKeys[k] and (typeof(drop) ~= "table" or (drop.seenAt or 0) < pollStart) then
							ActiveUlanDrops[k] = nil
						end
					end
				end
			end)
			if not okPoll and (os.clock() - lastUlanPollErrAt) >= 5 then
				lastUlanPollErrAt = os.clock()
				warn("UlanGetDrops: " .. tostring(errPoll))
			end
			ulanPolling = false
		end)
	end

	local pickupRadius = getUlanConfigValues()
	local rawServerRad = typeof(Mod.UlanNgBalutConfig) == "table" and safeGet(Mod.UlanNgBalutConfig, "SERVER_RADIUS")
	local serverRadius = if isFiniteNumber(rawServerRad) and rawServerRad > 0 then rawServerRad else 18
	local catchRadius = math.max(pickupRadius, serverRadius - 2)

	now = Workspace:GetServerTimeNow()
	local clk = os.clock()
	for i = #UlanCatchTimes, 1, -1 do
		if clk - UlanCatchTimes[i] >= 1.0 then
			table.remove(UlanCatchTimes, i)
		end
	end
	local rawMaxRate = typeof(Mod.UlanNgBalutConfig) == "table" and safeGet(Mod.UlanNgBalutConfig, "MAX_CATCHES_PER_SECOND")
	local maxPerSec = if isFiniteNumber(rawMaxRate) and rawMaxRate > 0 then math.floor(rawMaxRate) else 8
	local caught = 0
	local bestDrop = nil
	local bestKey = nil
	local bestLanded = false
	local bestScore = math.huge
	local curDrop = lastUlanDropKey and ActiveUlanDrops[lastUlanDropKey]
	local curLanded = false
	local curScore = math.huge
	if typeof(curDrop) == "table" and typeof(curDrop.pos) == "Vector3" and typeof(curDrop.goneAt) == "number" and now < curDrop.goneAt then
		local curFlat = ((root.Position - curDrop.pos) * Vector3.new(1, 0, 1)).Magnitude
		local curPrio = ULAN_TIER_PRIORITY[tostring(curDrop.tierId)] or 5
		curLanded = now >= curDrop.landsAt
		curScore = curFlat + (curPrio * 8)
	else
		curDrop = nil
		lastUlanDropKey = nil
	end

	for k, drop in pairs(ActiveUlanDrops) do
		if now >= drop.goneAt then
			ActiveUlanDrops[k] = nil
			continue
		end

		local flatDist = ((root.Position - drop.pos) * Vector3.new(1, 0, 1)).Magnitude
		local yDiff = math.abs(root.Position.Y - drop.pos.Y)
		local priority = ULAN_TIER_PRIORITY[tostring(drop.tierId)] or 5
		local isLanded = now >= drop.landsAt
		local score = flatDist + (priority * 8)

		if (isLanded and not bestLanded) or (isLanded == bestLanded and score < bestScore) then
			bestLanded = isLanded
			bestScore = score
			bestDrop = drop
			bestKey = k
		end

		if now >= drop.landsAt and flatDist <= catchRadius and yDiff < 12 and (root.Position - drop.pos).Magnitude <= catchRadius then
			if #UlanCatchTimes < maxPerSec and clk - (drop.lastAsk or 0) >= 0.25 then
				table.insert(UlanCatchTimes, clk)
				drop.lastAsk = clk
				drop.askCount = (drop.askCount or 0) + 1
				Fn.fireRemoteByName(rem.catch, drop.rawId)
				caught += 1
				if drop.askCount >= 4 then
					ActiveUlanDrops[k] = nil
				end
			end
		end
	end

	if curDrop and ActiveUlanDrops[lastUlanDropKey] ~= nil and bestDrop ~= curDrop then
		if (curLanded and not bestLanded) or (curLanded == bestLanded and curScore <= bestScore + 10) then
			bestDrop = curDrop
			bestKey = lastUlanDropKey
		end
	end
	lastUlanDropKey = if bestDrop and ActiveUlanDrops[bestKey] ~= nil then bestKey else nil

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

local function getSantaWishToolContainers()
	local containers = {}
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	if backpack then
		table.insert(containers, backpack)
	end
	if LocalPlayer.Character then
		table.insert(containers, LocalPlayer.Character)
	end
	return containers
end

local function getPetSpeciesAndMutated(rawName)
	if typeof(rawName) ~= "string" or rawName == "" then
		return nil, false
	end
	local animalsCfg = Mod.AnimalsConfig
	local petsTbl = typeof(animalsCfg) == "table" and safeGet(animalsCfg, "Pets")
	if typeof(petsTbl) == "table" then
		local entry = safeGet(petsTbl, rawName)
		if typeof(entry) == "table" then
			local sp = safeGet(entry, "Species")
			local mut = safeGet(entry, "Mutation")
			return (if typeof(sp) == "string" and sp ~= "" then sp else rawName), mut ~= nil
		end
	end
	return rawName, false
end

local function matchesSantaWish(wishCfg, wishTable, rawName)
	if typeof(wishCfg) ~= "table" or typeof(wishTable) ~= "table" or typeof(rawName) ~= "string" or rawName == "" then
		return false
	end
	local matchesFn = safeGetFn(wishCfg, "Matches")
	if not matchesFn then
		return false
	end
	local species = getPetSpeciesAndMutated(rawName)
	if not species then
		return false
	end
	local ok, matched = pcall(matchesFn, wishTable, species)
	if ok and matched == true then
		return true
	end
	if species ~= rawName then
		local okRaw, matchedRaw = pcall(matchesFn, wishTable, rawName)
		if okRaw and matchedRaw == true then
			return true
		end
	end
	return false
end

local function isSantaWishClosed(ev)
	if not ev or not ev.Parent then
		return true
	end
	if ev:GetAttribute("Taken") == true then
		return true
	end
	local winner = ev:GetAttribute("Winner")
	if typeof(winner) == "string" and winner ~= "" then
		return true
	end
	return false
end

function Fn.getSantaWishEvent()
	local wishCfg = Mod.SantaWishConfig
	if typeof(wishCfg) ~= "table" then
		return nil, nil
	end
	local evId = safeGet(wishCfg, "EVENT_ID")
	if typeof(evId) ~= "string" or evId == "" then
		return nil, nil
	end
	local rsActive = ReplicatedStorage:FindFirstChild("ActiveEvents")
	local ev = rsActive and rsActive:FindFirstChild(evId)
	if not ev then
		local functional = Workspace:FindFirstChild("Functional")
		local wsActive = functional and functional:FindFirstChild("ActiveEvents")
		ev = wsActive and wsActive:FindFirstChild(evId)
	end
	return ev, wishCfg
end

local function getCurrentSantaWish(ev, wishCfg)
	local slot = nil
	if ev then
		local rawSlot = ev:GetAttribute("Slot")
		if isFiniteNumber(rawSlot) then
			slot = math.floor(rawSlot)
		end
	end
	local slotAtFn = safeGetFn(wishCfg, "SlotAt")
	if slot == nil and slotAtFn then
		local okSlot, resSlot = pcall(slotAtFn, Workspace:GetServerTimeNow())
		if okSlot and isFiniteNumber(resSlot) then
			slot = math.floor(resSlot)
		end
	end
	local wishForFn = safeGetFn(wishCfg, "WishFor")
	if slot == nil or not wishForFn then
		return nil, slot
	end
	local okWish, wishTable = pcall(wishForFn, slot)
	if okWish and typeof(wishTable) == "table" then
		return wishTable, slot
	end
	return nil, slot
end

local function isSantaWishPetTool(item, catAttr, petsCat)
	if not (item and item:IsA("Tool")) then
		return false
	end
	local animalId = item:GetAttribute("AnimalId")
	if typeof(animalId) ~= "string" or animalId == "" then
		return false
	end
	if catAttr and petsCat then
		return item:GetAttribute(catAttr) == petsCat
	end
	return not Fn.isBalutTool(item)
end

local function findSantaWishToolById(animalId)
	if typeof(animalId) ~= "string" or animalId == "" then
		return nil
	end
	for _, container in ipairs(getSantaWishToolContainers()) do
		for _, item in ipairs(container:GetChildren()) do
			if item:IsA("Tool") and item:GetAttribute("AnimalId") == animalId then
				return item
			end
		end
	end
	return nil
end

local function getBestSantaWishCandidate(wishCfg, wishTable, skipFavorites, allowFromBase)
	local invCfg = Mod.InventoryConfig
	local rawCatAttr = typeof(invCfg) == "table" and safeGet(invCfg, "CATEGORY_ATTRIBUTE")
	local rawCats = typeof(invCfg) == "table" and safeGet(invCfg, "Categories")
	local rawPetsCat = typeof(rawCats) == "table" and safeGet(rawCats, "Pets")
	local catAttr = if typeof(rawCatAttr) == "string" and rawCatAttr ~= "" then rawCatAttr else nil
	local petsCat = if typeof(rawPetsCat) == "string" and rawPetsCat ~= "" then rawPetsCat else nil

	local bestTool = nil
	local bestVal = math.huge
	local bestMutRank = math.huge
	local bestWeight = math.huge

	for _, container in ipairs(getSantaWishToolContainers()) do
		for _, item in ipairs(container:GetChildren()) do
			if isSantaWishPetTool(item, catAttr, petsCat) and not (skipFavorites and item:GetAttribute("Favorite") == true) then
				local rawName = item:GetAttribute("AnimalName")
				local petName = if typeof(rawName) == "string" and rawName ~= "" then rawName else item.Name
				local matchedName = if matchesSantaWish(wishCfg, wishTable, petName)
					then petName
					elseif petName ~= item.Name and matchesSantaWish(wishCfg, wishTable, item.Name)
					then item.Name
					else nil
				if matchedName then
					local _, isMut = getPetSpeciesAndMutated(matchedName)
					local mutRank = if isMut then 1 else 0
					local rawSell = tonumber(item:GetAttribute("SellValue"))
					local rawWeight = tonumber(item:GetAttribute("WeightKg"))
					local sellVal = if isFiniteNumber(rawSell) then rawSell else math.huge
					local weightKg = if isFiniteNumber(rawWeight) then rawWeight else math.huge
					if sellVal < bestVal
						or (sellVal == bestVal and mutRank < bestMutRank)
						or (sellVal == bestVal and mutRank == bestMutRank and weightKg < bestWeight) then
						bestTool = item
						bestVal = sellVal
						bestMutRank = mutRank
						bestWeight = weightKg
					end
				end
			end
		end
	end

	if bestTool then
		return {
			source = "Tool",
			tool = bestTool,
			animalId = bestTool:GetAttribute("AnimalId"),
		}
	end

	if not allowFromBase then
		return nil
	end

	local plot = Fn.getOwnPlot()
	local baseAnimals = plot and plot:FindFirstChild("BaseAnimals")
	if not baseAnimals then
		return nil
	end

	local bestModelId = nil
	local bestMps = math.huge
	local bestBaseMutRank = math.huge
	local bestBaseWeight = math.huge

	for _, model in ipairs(baseAnimals:GetChildren()) do
		if model:IsA("Model") then
			local animalId = model:GetAttribute("AnimalId")
			if typeof(animalId) == "string" and animalId ~= "" and matchesSantaWish(wishCfg, wishTable, model.Name) then
				local _, isMut = getPetSpeciesAndMutated(model.Name)
				local mutRank = if isMut then 1 else 0
				local rawMps = tonumber(model:GetAttribute("MoneyPerSecond"))
				local rawWeight = tonumber(model:GetAttribute("WeightKg"))
				local mps = if isFiniteNumber(rawMps) then rawMps else math.huge
				local weightKg = if isFiniteNumber(rawWeight) then rawWeight else math.huge
				if mps < bestMps
					or (mps == bestMps and mutRank < bestBaseMutRank)
					or (mps == bestMps and mutRank == bestBaseMutRank and weightKg < bestBaseWeight) then
					bestModelId = animalId
					bestMps = mps
					bestBaseMutRank = mutRank
					bestBaseWeight = weightKg
				end
			end
		end
	end

	if bestModelId then
		return {
			source = "Base",
			animalId = bestModelId,
		}
	end

	return nil
end

local function getSantaWishPromptWorldPos(prompt)
	local parent = prompt and prompt.Parent
	if not parent then
		return nil
	end
	if parent:IsA("Attachment") then
		return parent.WorldPosition
	end
	if parent:IsA("BasePart") then
		return parent.Position
	end
	if parent:IsA("Model") then
		return parent:GetPivot().Position
	end
	return nil
end

local function findSantaWishPrompt(spotPos, talkDist, ev)
	local containers = {}
	for _, modelName in ipairs({ "SantaWish", "SantaWishStage" }) do
		local c = Workspace:FindFirstChild(modelName)
		if c then
			table.insert(containers, c)
		end
	end
	if ev and ev:IsDescendantOf(Workspace) then
		table.insert(containers, ev)
	end
	local bestPrompt = nil
	local bestDist = talkDist + 4
	for _, container in ipairs(containers) do
		for _, desc in ipairs(container:GetDescendants()) do
			if desc:IsA("ProximityPrompt") and desc.Enabled then
				local pos = getSantaWishPromptWorldPos(desc)
				if pos then
					local dist = (pos - spotPos).Magnitude
					if dist <= bestDist then
						bestPrompt = desc
						bestDist = dist
					end
				end
			end
		end
	end
	return bestPrompt
end

local function tryTriggerSantaWishPrompt(spotPos, talkDist, ev)
	local prompt = findSantaWishPrompt(spotPos, talkDist, ev)
	if not prompt or not prompt.Parent then
		return false
	end
	local holdDur = tonumber(prompt.HoldDuration) or 0
	pcall(function()
		prompt.RequiresLineOfSight = false
	end)
	if typeof(fireproximityprompt) == "function" then
		local ok = pcall(fireproximityprompt, prompt)
		if ok then
			if holdDur > 0 then
				task.wait(holdDur + 0.15)
			end
			return true
		end
	end
	local okHold = pcall(function()
		prompt:InputHoldBegin()
	end)
	if okHold then
		task.wait(math.max(0.1, holdDur + 0.16))
		pcall(function()
			prompt:InputHoldEnd()
		end)
		return true
	end
	return false
end

function Fn.runSantaWishStep()
	if not isAlive() or not State.autoSantaWishEnabled or State.christmasBusy or State.santaWishBusy then
		return false, "skipped"
	end
	local ev, wishCfg = Fn.getSantaWishEvent()
	if not ev or not wishCfg then
		return false, "inactive"
	end
	local wishTable, slot = getCurrentSantaWish(ev, wishCfg)
	if slot ~= State.santaWishLastSlot then
		State.santaWishLastSlot = slot
		State.santaWishHandInDone = false
		State.santaWishNextTryAt = 0
	end
	if State.santaWishHandInDone or isSantaWishClosed(ev) then
		return false, "closed"
	end
	if os.clock() < State.santaWishNextTryAt then
		return false, "cooldown"
	end
	local spotPos = safeGet(wishCfg, "SPOT")
	if typeof(spotPos) ~= "Vector3" or typeof(wishTable) ~= "table" then
		State.santaWishNextTryAt = os.clock() + 4
		return false, "missing_wish_data"
	end

	local candidate = getBestSantaWishCandidate(wishCfg, wishTable, State.santaWishSkipFavorites ~= false, State.santaWishAllowBase == true)
	if not candidate then
		State.santaWishNextTryAt = os.clock() + 4
		return false, "no_match"
	end

	State.santaWishBusy = true
	local unequippedFromBase = false
	local stepOk = false
	local stepReason = "idle"

	local okStep, errStep = pcall(function()
		local exitDeadline = os.clock() + 3.0
		while Fn.getThrowPhase() ~= "Idle" and os.clock() < exitDeadline do
			if not isAlive() or not State.autoSantaWishEnabled or State.christmasBusy then
				stepReason = "aborted"
				return
			end
			Fn.abortAimStance()
			Fn.triggerThrowGuiAction(true)
			task.wait(0.2)
		end
		if Fn.getThrowPhase() ~= "Idle" then
			State.santaWishNextTryAt = os.clock() + 1.0
			stepReason = "throw_busy"
			return
		end

		Fn.stopWalk("EventGame")
		Fn.stopWalk("Aguinaldo")
		Fn.stopWalk("BalutRain")
		Fn.stopWalk("NightVendor")
		Fn.stopWalk("Throw")
		Fn.stopWalk("ThrowRearm")
		Fn.stopWalk("Bench")
		Fn.stopWalk("Roll")

		if Fn.isOnBench() then
			Fn.exitBenchAndStepOff("SantaWish", spotPos, function()
				return State.autoSantaWishEnabled and not State.christmasBusy
			end)
		end

		local tool = candidate.tool
		if candidate.source == "Base" then
			local unequipName = Fn.getRemoteName("Animals", "UnequipAnimal", "UnequipAnimal")
			local fired = Fn.fireRemoteByName(unequipName, candidate.animalId)
			if not fired then
				State.santaWishNextTryAt = os.clock() + 6
				stepReason = "unequip_failed"
				return
			end
			unequippedFromBase = true
			local pollEnd = os.clock() + 2.5
			while os.clock() < pollEnd and isAlive() and State.autoSantaWishEnabled and not State.christmasBusy do
				tool = findSantaWishToolById(candidate.animalId)
				if tool then
					break
				end
				task.wait(0.1)
			end
			if not tool then
				State.santaWishNextTryAt = os.clock() + 6
				stepReason = "unequip_timeout"
				return
			end
		end

		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (character and humanoid and root and humanoid.Health > 0 and tool and tool.Parent) then
			State.santaWishNextTryAt = os.clock() + 4
			stepReason = "no_character_or_tool"
			return
		end

		if tool.Parent ~= character then
			pcall(function()
				humanoid:EquipTool(tool)
			end)
			task.wait(0.15)
		end

		local talkDist = tonumber(safeGet(wishCfg, "TALK_DISTANCE")) or 14
		local stopDist = math.max(3, math.min(7, talkDist - 4))
		local arrived = false
		local walkDeadline = os.clock() + 25
		while os.clock() < walkDeadline do
			if not isAlive() or not State.autoSantaWishEnabled or State.christmasBusy or isSantaWishClosed(ev) or not tool.Parent then
				stepReason = "walk_aborted"
				return
			end
			local _, curSlot = getCurrentSantaWish(ev, wishCfg)
			if curSlot ~= slot then
				stepReason = "slot_changed"
				return
			end
			character = LocalPlayer.Character
			humanoid = character and character:FindFirstChildOfClass("Humanoid")
			root = character and character:FindFirstChild("HumanoidRootPart")
			if not (character and humanoid and root and humanoid.Health > 0) then
				task.wait(0.15)
				continue
			end
			if Fn.isOnBench() then
				Fn.exitBenchAndStepOff("SantaWish", spotPos, function()
					return State.autoSantaWishEnabled and not State.christmasBusy and not isSantaWishClosed(ev)
				end)
				task.wait(0.1)
				continue
			end
			local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
			if backpack and tool.Parent == backpack then
				pcall(function()
					humanoid:EquipTool(tool)
				end)
			end
			Fn.updateStatusReadout("Santa Wish")
			local goal = Vector3.new(spotPos.X, root.Position.Y, spotPos.Z)
			if Fn.stepWalkTo(goal, stopDist, "SantaWish", 92) then
				arrived = true
				break
			end
			task.wait(0.1)
		end

		Fn.stopWalk("SantaWish")
		if not arrived then
			State.santaWishNextTryAt = os.clock() + 8
			stepReason = "walk_timeout"
			return
		end

		character = LocalPlayer.Character
		humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
		if character and humanoid and backpack and tool.Parent == backpack then
			pcall(function()
				humanoid:EquipTool(tool)
			end)
			task.wait(0.15)
		end

		local triggered = tryTriggerSantaWishPrompt(spotPos, talkDist, ev)
		local confirmEnd = os.clock() + 1.2
		while os.clock() < confirmEnd do
			if not isAlive() or not State.autoSantaWishEnabled or State.christmasBusy or not tool.Parent or isSantaWishClosed(ev) then
				break
			end
			task.wait(0.15)
		end

		local curChar = LocalPlayer.Character
		local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
		local curAlive = curChar == character and curHum ~= nil and curHum.Health > 0
		if isSantaWishClosed(ev) or (curAlive and not tool.Parent) then
			State.santaWishHandInDone = true
			stepOk = true
			stepReason = "handed_in"
		else
			State.santaWishNextTryAt = os.clock() + 12
			stepOk = triggered
			stepReason = if triggered then "prompt_fired" else "arrived_no_prompt"
		end
	end)

	Fn.stopWalk("SantaWish")
	if unequippedFromBase and isAlive() then
		Fn.fireEquipBestPets()
	end
	if State.currentAction == "Santa Wish" then
		Fn.updateStatusReadout("Idle")
	end
	State.santaWishBusy = false
	if not okStep then
		State.santaWishNextTryAt = os.clock() + 5
		return false, tostring(errStep)
	end
	return stepOk, stepReason
end

local RewardWatchStarted = false

local function bindRewardValue(inst)
	if not isAlive() or not (inst and inst:IsA("ValueBase")) then
		return
	end
	if inst.Name == "DailyRewardStreak" or inst.Name == "DailyRewardLastClaimAt" or inst.Name == "BestArea" then
		trackConnection(inst.Changed, function()
			if isAlive() then
				Timers.dailyRewardsNextAt = 0
				if inst.Name == "BestArea" then
					Timers.afkClaim = 0
				end
			end
		end)
	elseif inst.Name == "PlaytimeSessionStartedAt" then
		trackConnection(inst.Changed, function()
			if isAlive() then
				Timers.afkClaim = 0
			end
		end)
	elseif inst.Name == "SimbangGabiCount" or inst.Name == "SimbangGabiLastDay" then
		trackConnection(inst.Changed, function()
			if isAlive() then
				Timers.simbangNextAt = 0
			end
		end)
	elseif inst.Name == "TutorialCompleted" then
		trackConnection(inst.Changed, function()
			if isAlive() then
				Timers.offlineEarningsNextAt = 0
			end
		end)
	end
end

function Fn.getPaskoEventId()
	local evId = typeof(Mod.PaskoConfig) == "table" and safeGet(Mod.PaskoConfig, "EVENT_ID")
	if typeof(evId) == "string" and evId ~= "" then
		return evId
	end
	return "PaskongPinoy"
end

function Fn.isPaskoSimbangActive()
	local rsActive = ReplicatedStorage:FindFirstChild("ActiveEvents")
	return rsActive ~= nil and rsActive:FindFirstChild(Fn.getPaskoEventId()) ~= nil
end

function Fn.isPaskoWorldActive()
	local evId = Fn.getPaskoEventId()
	local functional = Workspace:FindFirstChild("Functional")
	local wsActive = functional and functional:FindFirstChild("ActiveEvents")
	if wsActive and wsActive:FindFirstChild(evId) ~= nil then
		return true
	end
	local rsActive = ReplicatedStorage:FindFirstChild("ActiveEvents")
	return rsActive ~= nil and rsActive:FindFirstChild(evId) ~= nil
end

function Fn.bindRewardWatchers()
	if RewardWatchStarted then
		return
	end
	RewardWatchStarted = true
	local function hookPlayerData(pd)
		if not pd then
			return
		end
		for _, name in ipairs({ "DailyRewardStreak", "DailyRewardLastClaimAt", "BestArea", "PlaytimeSessionStartedAt", "SimbangGabiCount", "SimbangGabiLastDay", "TutorialCompleted" }) do
			bindRewardValue(pd:FindFirstChild(name))
		end
		trackConnection(pd.ChildAdded, bindRewardValue)
	end
	PlayerData = PlayerData or LocalPlayer:FindFirstChild("PlayerData")
	if PlayerData then
		hookPlayerData(PlayerData)
	else
		local pdConn
		pdConn = trackConnection(LocalPlayer.ChildAdded, function(child)
			if isAlive() and child.Name == "PlayerData" then
				PlayerData = child
				if pdConn and typeof(pdConn.Disconnect) == "function" then
					pcall(function()
						pdConn:Disconnect()
					end)
				end
				hookPlayerData(child)
			end
		end)
	end
	local hookedActiveEvents = setmetatable({}, { __mode = "k" })
	local function hookActiveEvents(folder)
		if not folder or hookedActiveEvents[folder] then
			return
		end
		hookedActiveEvents[folder] = true
		if folder:FindFirstChild(Fn.getPaskoEventId()) ~= nil then
			Timers.simbangNextAt = 0
		end
		trackConnection(folder.ChildAdded, function(child)
			if isAlive() and child.Name == Fn.getPaskoEventId() then
				Timers.simbangNextAt = 0
			end
		end)
	end
	local rsActive = ReplicatedStorage:FindFirstChild("ActiveEvents")
	if rsActive then
		hookActiveEvents(rsActive)
	else
		trackConnection(ReplicatedStorage.ChildAdded, function(child)
			if isAlive() and child.Name == "ActiveEvents" then
				hookActiveEvents(child)
			end
		end)
	end
end

function Fn.runDailyRewardsCheck()
	if not isAlive() or not State.autoDailyRewardsEnabled or State.dailyRewardsBusy then
		return false
	end
	if os.clock() < Timers.dailyRewardsNextAt then
		return false
	end
	State.dailyRewardsBusy = true
	local claimed = false
	local okDaily, errDaily = pcall(function()
		local ok, status = Fn.invokeRemoteByName(Fn.getRemoteName("DailyRewards", "GetStatus", "GetDailyRewardsStatus"))
		if not isAlive() or not State.autoDailyRewardsEnabled then
			return
		end
		if ok and typeof(status) == "table" then
			if status.CanClaim == true and isFiniteNumber(status.Day) then
				local claimOk, claimRes = Fn.invokeRemoteByName(Fn.getRemoteName("DailyRewards", "Claim", "ClaimDailyReward"), status.Day)
				if claimOk and claimRes then
					claimed = true
					notify("Daily Rewards", "Claimed Day " .. tostring(status.Day) .. " reward.", 2.5)
				end
				Timers.dailyRewardsNextAt = os.clock() + 5
			elseif isFiniteNumber(status.SecondsUntilClaim) then
				Timers.dailyRewardsNextAt = os.clock() + math.clamp(status.SecondsUntilClaim + 1, 5, 300)
			else
				Timers.dailyRewardsNextAt = os.clock() + 30
			end
		else
			Timers.dailyRewardsNextAt = os.clock() + 15
		end
	end)
	if not okDaily then
		Timers.dailyRewardsNextAt = os.clock() + 15
		warn("DailyRewards: " .. tostring(errDaily))
	end
	State.dailyRewardsBusy = false
	return claimed
end

function Fn.runSimbangGabiCheck()
	if not isAlive() or not State.autoSimbangGabiEnabled or State.simbangBusy then
		return false
	end
	if not Fn.isPaskoSimbangActive() then
		return false
	end
	if os.clock() < Timers.simbangNextAt then
		return false
	end
	State.simbangBusy = true
	local claimed = false
	local okSimbang, errSimbang = pcall(function()
		local ok, status = Fn.invokeRemoteByName(Fn.getRemoteName("Pasko", "SimbangStatus", "SimbangGabiStatus"))
		if not isAlive() or not State.autoSimbangGabiEnabled or not Fn.isPaskoSimbangActive() then
			return
		end
		if ok and typeof(status) == "table" then
			if status.Done == true then
				Timers.simbangNextAt = os.clock() + 300
			elseif status.CanClaim == true and isFiniteNumber(status.Day) then
				local claimOk, claimRes = Fn.invokeRemoteByName(Fn.getRemoteName("Pasko", "SimbangClaim", "SimbangGabiClaim"), status.Day)
				if claimOk and claimRes then
					claimed = true
					notify("Simbang Gabi", "Claimed Night " .. tostring(status.Day) .. " gift.", 2.5)
				end
				Timers.simbangNextAt = os.clock() + 5
			elseif isFiniteNumber(status.SecondsUntilClaim) then
				Timers.simbangNextAt = os.clock() + math.clamp(status.SecondsUntilClaim + 1, 5, 300)
			else
				Timers.simbangNextAt = os.clock() + 30
			end
		else
			Timers.simbangNextAt = os.clock() + 15
		end
	end)
	if not okSimbang then
		Timers.simbangNextAt = os.clock() + 15
		warn("SimbangGabi: " .. tostring(errSimbang))
	end
	State.simbangBusy = false
	return claimed
end

function Fn.isAguinaldoReady()
	return State.autoAguinaldoEnabled
		and not State.christmasBusy
		and not State.santaWishBusy
		and not Fn.isUlanActive()
		and Fn.isNightActive()
		and Fn.isPaskoWorldActive()
		and os.clock() >= State.aguinaldoNextAt
		and typeof(Mod.PaskoConfig) == "table"
		and safeGetFn(Mod.PaskoConfig, "CarolerSpot") ~= nil
end

local function getNearestCarolerPos(rootPos)
	local spotFn = typeof(Mod.PaskoConfig) == "table" and safeGetFn(Mod.PaskoConfig, "CarolerSpot")
	if not spotFn then
		return nil, math.huge
	end
	local carolersCfg = safeGet(Mod.PaskoConfig, "CAROLERS")
	local members = if typeof(carolersCfg) == "table" and typeof(carolersCfg.Members) == "number"
		then math.max(1, math.floor(carolersCfg.Members))
		else 5
	local serverNow = Workspace:GetServerTimeNow()
	local bestPos = nil
	local bestDist = math.huge
	for idx = 0, members - 1 do
		local ok, pos = pcall(spotFn, serverNow, idx)
		if ok and typeof(pos) == "Vector3" then
			local dist = ((rootPos - pos) * Vector3.new(1, 0, 1)).Magnitude
			if dist < bestDist then
				bestDist = dist
				bestPos = pos
			end
		end
	end
	return bestPos, bestDist
end

function Fn.runAguinaldoStep()
	if not isAlive() or State.aguinaldoBusy or not Fn.isAguinaldoReady() then
		return false
	end
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and humanoid and root and humanoid.Health > 0) then
		if State.eventGamesBusy then
			State.eventGamesBusy = false
			Fn.stopWalk("EventGame")
			if string.sub(State.currentAction, 1, 7) == "Event: " then
				Fn.updateStatusReadout("Idle")
			end
		end
		return false
	end
	local aguinaldoCfg = typeof(Mod.PaskoConfig) == "table" and safeGet(Mod.PaskoConfig, "AGUINALDO")
	local radius = if typeof(aguinaldoCfg) == "table" and typeof(aguinaldoCfg.Radius) == "number" and aguinaldoCfg.Radius > 0
		then aguinaldoCfg.Radius
		else 12
	local defaultCd = if typeof(aguinaldoCfg) == "table" and typeof(aguinaldoCfg.Cooldown) == "number" and aguinaldoCfg.Cooldown > 0
		then aguinaldoCfg.Cooldown
		else 600
	local stopDist = math.max(3, radius - 3)

	State.aguinaldoBusy = true
	local claimed = false
	local okStep = pcall(function()
		local exitDeadline = os.clock() + 3.0
		while Fn.getThrowPhase() ~= "Idle" and os.clock() < exitDeadline do
			if not isAlive() or not Fn.isAguinaldoReady() then
				return
			end
			Fn.abortAimStance()
			Fn.triggerThrowGuiAction(true)
			task.wait(0.2)
		end
		if Fn.getThrowPhase() ~= "Idle" then
			State.aguinaldoNextAt = os.clock() + 2
			return
		end

		Fn.stopWalk("EventGame")
		Fn.stopWalk("NightVendor")
		Fn.stopWalk("Throw")
		Fn.stopWalk("ThrowRearm")
		Fn.stopWalk("Bench")
		Fn.stopWalk("Roll")

		if Fn.isOnBench() then
			Fn.exitBenchAndStepOff("Aguinaldo", nil, Fn.isAguinaldoReady)
		end

		local arrived = false
		local walkDeadline = os.clock() + 30
		while os.clock() < walkDeadline do
			if not isAlive() or not Fn.isAguinaldoReady() then
				return
			end
			character = LocalPlayer.Character
			humanoid = character and character:FindFirstChildOfClass("Humanoid")
			root = character and character:FindFirstChild("HumanoidRootPart")
			if not (character and humanoid and root and humanoid.Health > 0) then
				task.wait(0.15)
				continue
			end
			if Fn.isOnBench() then
				Fn.exitBenchAndStepOff("Aguinaldo", nil, Fn.isAguinaldoReady)
				task.wait(0.1)
				continue
			end
			local pos, flatDist = getNearestCarolerPos(root.Position)
			if not pos then
				break
			end
			if flatDist <= stopDist then
				arrived = true
				break
			end
			Fn.updateStatusReadout("Aguinaldo")
			Fn.stepWalkTo(Vector3.new(pos.X, root.Position.Y, pos.Z), stopDist, "Aguinaldo", 85)
			task.wait(0.1)
		end

		Fn.stopWalk("Aguinaldo")
		if not arrived then
			State.aguinaldoNextAt = os.clock() + 4
			return
		end

		local ok, res = Fn.invokeRemoteByName(Fn.getRemoteName("Pasko", "Aguinaldo", "PaskoAguinaldo"))
		if ok and typeof(res) == "table" then
			if res.Ok then
				local cd = if isFiniteNumber(res.Cooldown) and res.Cooldown > 0 then res.Cooldown else defaultCd
				State.aguinaldoNextAt = os.clock() + cd
				claimed = true
				notify("Aguinaldo", "Claimed Aguinaldo from carolers.", 2.5)
			elseif isFiniteNumber(res.Wait) and res.Wait > 0 then
				State.aguinaldoNextAt = os.clock() + res.Wait
			else
				State.aguinaldoNextAt = os.clock() + 3
			end
		else
			State.aguinaldoNextAt = os.clock() + 5
		end
	end)

	Fn.stopWalk("Aguinaldo")
	if State.currentAction == "Aguinaldo" then
		Fn.updateStatusReadout("Idle")
	end
	if not okStep then
		State.aguinaldoNextAt = os.clock() + 5
	end
	State.aguinaldoBusy = false
	return claimed
end

local function getOfflineRemoteName(key)
	local rc = typeof(Mod.RemoteConfig) == "table" and Mod.RemoteConfig or nil
	local section = rc and typeof(rc.OfflineEarnings) == "table" and rc.OfflineEarnings or nil
	local entry = section and typeof(section[key]) == "table" and section[key] or nil
	if entry and typeof(entry.Name) == "string" and entry.Name ~= "" then
		return entry.Name
	end
	local ok, mod = pcall(function()
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		local configs = shared and shared:FindFirstChild("Configs")
		local rcInst = configs and configs:FindFirstChild("RemoteConfig")
		if rcInst and rcInst:IsA("ModuleScript") then
			return require(rcInst)
		end
		return nil
	end)
	if ok and typeof(mod) == "table" then
		Mod.RemoteConfig = mod
		local sec = typeof(mod.OfflineEarnings) == "table" and mod.OfflineEarnings or nil
		local ent = sec and typeof(sec[key]) == "table" and sec[key] or nil
		if ent and typeof(ent.Name) == "string" and ent.Name ~= "" then
			return ent.Name
		end
	end
	return nil
end

local function formatOfflineReward(cashVal, secsVal)
	local cashNum = if isFiniteNumber(cashVal) then cashVal else 0
	local secsNum = if isFiniteNumber(secsVal) then secsVal else 0
	local cashText = tostring(math.floor(cashNum))
	local secsText = tostring(math.floor(secsNum)) .. "s"
	pcall(function()
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		local pkgs = shared and shared:FindFirstChild("Packages")
		local nfMod = pkgs and pkgs:FindFirstChild("NumberFormat")
		local tfMod = pkgs and pkgs:FindFirstChild("TimeFormat")
		if nfMod and nfMod:IsA("ModuleScript") then
			local nf = require(nfMod)
			if typeof(nf) == "table" and typeof(nf.Format) == "function" then
				cashText = nf.Format(cashNum)
			end
		end
		if tfMod and tfMod:IsA("ModuleScript") then
			local tf = require(tfMod)
			if typeof(tf) == "table" and typeof(tf.FormatDuration) == "function" then
				secsText = tf.FormatDuration(secsNum)
			end
		end
	end)
	return cashText, secsText
end

function Fn.runOfflineEarningsCheck()
	if not isAlive() or not State.autoOfflineEarningsEnabled or State.offlineEarningsBusy or State.offlineEarningsDone then
		return false
	end
	if os.clock() < Timers.offlineEarningsNextAt then
		return false
	end
	PlayerData = PlayerData or LocalPlayer:FindFirstChild("PlayerData")
	local tut = PlayerData and PlayerData:FindFirstChild("TutorialCompleted")
	if tut and tut:IsA("BoolValue") and not tut.Value then
		Timers.offlineEarningsNextAt = os.clock() + 10
		return false
	end
	local statusName = getOfflineRemoteName("GetStatus")
	local claimName = getOfflineRemoteName("Claim")
	if not statusName or not claimName then
		Timers.offlineEarningsNextAt = os.clock() + 30
		return false
	end
	State.offlineEarningsBusy = true
	local claimed = false
	local okCall, errCall = pcall(function()
		local statusOk, status = Fn.invokeRemoteByName(statusName)
		if not isAlive() or not State.autoOfflineEarningsEnabled then
			return
		end
		if not statusOk then
			Timers.offlineEarningsNextAt = os.clock() + 15
		elseif typeof(status) ~= "table" then
			State.offlineEarningsDone = true
		elseif not isFiniteNumber(status.Cash) then
			Timers.offlineEarningsNextAt = os.clock() + 30
		elseif status.Cash <= 0 then
			State.offlineEarningsDone = true
		else
			local claimOk, claimRes = Fn.invokeRemoteByName(claimName)
			if claimOk and claimRes ~= false then
				State.offlineEarningsDone = true
				claimed = true
				local cashText, secsText = formatOfflineReward(status.Cash, status.Seconds)
				notify("Offline Earnings", "Claimed +" .. cashText .. " Cash (" .. secsText .. ").", 3)
			else
				Timers.offlineEarningsNextAt = os.clock() + 10
			end
		end
	end)
	if not okCall then
		Timers.offlineEarningsNextAt = os.clock() + 15
		warn("OfflineEarnings: " .. tostring(errCall))
	end
	State.offlineEarningsBusy = false
	return claimed
end

function Fn.claimAfkPlaytimeRewards()
	Fn.pingServerActive()
	if State.afkClaimBusy or os.clock() - Timers.afkClaim < 6 then
		return
	end
	State.afkClaimBusy = true
	Timers.afkClaim = os.clock()
	task.spawn(function()
		local okRun, errRun = pcall(function()
			local statusOk, status = Fn.invokeRemoteByName(Fn.getRemoteName("PlaytimeRewards", "GetStatus", "GetPlaytimeRewardsStatus"))
			if not isAlive() or not State.fullAfkEnabled then
				return
			end
			if statusOk and typeof(status) == "table" and isFiniteNumber(status.StartedAt) then
				local claimedSet = {}
				if typeof(status.ClaimedTiers) == "table" then
					for _, tierIdx in ipairs(status.ClaimedTiers) do
						if isFiniteNumber(tierIdx) then
							claimedSet[tierIdx] = true
						end
					end
				end
				local elapsed = if isFiniteNumber(status.ElapsedSeconds)
					then status.ElapsedSeconds
					else math.max(0, Workspace:GetServerTimeNow() - status.StartedAt)
				local tiers = (typeof(Mod.PlaytimeRewardsConfig) == "table" and safeGet(Mod.PlaytimeRewardsConfig, "Tiers")) or {}
				if typeof(tiers) == "table" then
					for tierIdx, tierDef in pairs(tiers) do
						if not isAlive() or not State.fullAfkEnabled then
							break
						end
						local idx = if isFiniteNumber(tierIdx) then tierIdx else tonumber(tierIdx)
						if not isFiniteNumber(idx) or claimedSet[idx] then
							continue
						end
						local mins = typeof(tierDef) == "table" and safeGet(tierDef, "Minutes")
						local needSec = if isFiniteNumber(mins) then (mins * 60) else math.huge
						if elapsed >= needSec then
							local claimOk, claimRes = Fn.invokeRemoteByName(Fn.getRemoteName("PlaytimeRewards", "Claim", "ClaimPlaytimeReward"), idx)
							if claimOk and claimRes ~= false then
								task.wait(0.3)
							end
						end
					end
				end
			end
		end)
		State.afkClaimBusy = false
		if not okRun then
			warn(errRun)
		end
	end)
end

local function getActiveEventGameId()
	local functional = Workspace:FindFirstChild("Functional")
	local wsActive = functional and functional:FindFirstChild("ActiveEvents")
	local rsActive = ReplicatedStorage:FindFirstChild("ActiveEvents")
	for _, evId in ipairs({ "Bagyo", "BelenNight", "Biik", "Palayok", "NocheBuena", "ParolParade" }) do
		if (wsActive and wsActive:FindFirstChild(evId) ~= nil) or (rsActive and rsActive:FindFirstChild(evId) ~= nil) then
			return evId
		end
	end
	return nil
end

local function fireEventGameAction(eventId, action, ...)
	local name = Fn.getRemoteName("EventGames", "Action", "EventGameAction")
	if select("#", ...) > 0 then
		return Fn.fireRemoteByName(name, eventId, action, ...)
	end
	return Fn.fireRemoteByName(name, eventId, action)
end

local function stepBagyo(root)
	local cfg = Mod.BagyoConfig
	local rawCenter = typeof(cfg) == "table" and safeGet(cfg, "CENTER")
	local center = if typeof(rawCenter) == "Vector3" then rawCenter else Vector3.new(0, 2.1, 40)
	local reach = (typeof(cfg) == "table" and tonumber(safeGet(cfg, "REACH"))) or 7
	local slots = math.max(1, math.floor((typeof(cfg) == "table" and tonumber(safeGet(cfg, "SLOTS"))) or 16))
	local flatDist = ((root.Position - center) * Vector3.new(1, 0, 1)).Magnitude
	if flatDist > reach then
		Fn.stepWalkTo(Vector3.new(center.X, root.Position.Y, center.Z), math.max(3, reach - 2), "EventGame", 94)
		return
	end
	Fn.stopWalk("EventGame")
	for slot = 1, slots do
		fireEventGameAction("Bagyo", "Take", slot)
	end
end

local function stepBelenNight(root)
	local cfg = Mod.BelenConfig
	local rawSpot = typeof(cfg) == "table" and safeGet(cfg, "SPOT")
	local spot = if typeof(rawSpot) == "Vector3" then rawSpot else Vector3.new(-78, 2.14, 8)
	local pickDist = (typeof(cfg) == "table" and tonumber(safeGet(cfg, "PICK_DISTANCE"))) or 8
	local giveDist = (typeof(cfg) == "table" and tonumber(safeGet(cfg, "GIVE_DISTANCE"))) or 16
	local count = math.max(1, math.floor((typeof(cfg) == "table" and tonumber(safeGet(cfg, "COUNT"))) or 12))
	local carrying = LocalPlayer:GetAttribute("BelenCarry")
	if carrying ~= nil and carrying ~= false and carrying ~= "" and carrying ~= 0 then
		State.belenCarryIdx = nil
		local d = ((root.Position - spot) * Vector3.new(1, 0, 1)).Magnitude
		if d > giveDist then
			Fn.stepWalkTo(Vector3.new(spot.X, root.Position.Y, spot.Z), math.max(4, giveDist - 4), "EventGame", 94)
		else
			Fn.stopWalk("EventGame")
			fireEventGameAction("BelenNight", "Give")
		end
		return
	end
	local startIdx = if typeof(State.belenCarryIdx) == "number" and State.belenCarryIdx >= 1 and State.belenCarryIdx <= count then math.floor(State.belenCarryIdx) else 1
	local placeFn = typeof(cfg) == "table" and safeGetFn(cfg, "Place")
	if placeFn then
		local okNow, serverNow = pcall(function()
			return Workspace:GetServerTimeNow()
		end)
		if okNow and typeof(serverNow) == "number" then
			for offset = 0, count - 1 do
				local idx = ((startIdx - 1 + offset) % count) + 1
				local ok, pos = pcall(placeFn, idx, 0, serverNow)
				if ok and typeof(pos) == "Vector3" then
					local d = ((root.Position - pos) * Vector3.new(1, 0, 1)).Magnitude
					if d > pickDist then
						State.belenCarryIdx = idx
						Fn.stepWalkTo(Vector3.new(pos.X, root.Position.Y, pos.Z), math.max(3, pickDist - 2), "EventGame", 94)
					else
						Fn.stopWalk("EventGame")
						fireEventGameAction("BelenNight", "Pick", idx)
						State.belenCarryIdx = (idx % count) + 1
					end
					return
				end
			end
		end
	end
	fireEventGameAction("BelenNight", "Pick", startIdx)
	State.belenCarryIdx = (startIdx % count) + 1
end

local function stepBiik(root)
	local cfg = Mod.BiikConfig
	local rawCenter = typeof(cfg) == "table" and safeGet(cfg, "CENTER")
	local center = if typeof(rawCenter) == "Vector3" then rawCenter else Vector3.new(3000, 300, 1400)
	local reach = (typeof(cfg) == "table" and tonumber(safeGet(cfg, "REACH"))) or 8.5
	local penRadius = (typeof(cfg) == "table" and tonumber(safeGet(cfg, "PEN_RADIUS"))) or 10.5
	local pens = (typeof(cfg) == "table" and safeGet(cfg, "PENS")) or { Vector3.new(-46, 0, 0), Vector3.new(46, 0, 0) }
	local carrying = LocalPlayer:GetAttribute("BiikCarry")
	if carrying ~= nil and carrying ~= false and carrying ~= "" and carrying ~= 0 then
		local bestPen = nil
		local bestDist = math.huge
		if typeof(pens) == "table" then
			for _, offset in ipairs(pens) do
				if typeof(offset) == "Vector3" then
					local penPos = center + offset
					local d = ((root.Position - penPos) * Vector3.new(1, 0, 1)).Magnitude
					if d < bestDist then
						bestDist = d
						bestPen = penPos
					end
				end
			end
		end
		if bestPen and bestDist > penRadius then
			Fn.stepWalkTo(Vector3.new(bestPen.X, root.Position.Y, bestPen.Z), math.max(3, penRadius - 3), "EventGame", 94)
		else
			Fn.stopWalk("EventGame")
		end
		return
	end
	local flatDist = ((root.Position - center) * Vector3.new(1, 0, 1)).Magnitude
	if flatDist > reach then
		Fn.stepWalkTo(Vector3.new(center.X, root.Position.Y, center.Z), math.max(3, reach - 2), "EventGame", 94)
		return
	end
	Fn.stopWalk("EventGame")
	fireEventGameAction("Biik", "Grab")
end

local function stepPalayok(root)
	local cfg = Mod.PalayokConfig
	local reach = (typeof(cfg) == "table" and tonumber(safeGet(cfg, "REACH"))) or 4.8
	local scene = Workspace:FindFirstChild("PalayokScene")
	local potsFolder = scene and scene:FindFirstChild("Pots")
	if not potsFolder then
		local rawCenter = typeof(cfg) == "table" and safeGet(cfg, "CENTER")
		local center = if typeof(rawCenter) == "Vector3" then rawCenter else Vector3.new(0, 2.36, 9.5)
		if ((root.Position - center) * Vector3.new(1, 0, 1)).Magnitude > reach then
			Fn.stepWalkTo(Vector3.new(center.X, root.Position.Y, center.Z), math.max(2, reach - 1), "EventGame", 94)
		else
			Fn.stopWalk("EventGame")
			fireEventGameAction("Palayok", "Swing")
		end
		return
	end
	local bestPot = nil
	local bestScore = math.huge
	for _, pot in ipairs(potsFolder:GetChildren()) do
		if pot:GetAttribute("Broken") ~= true then
			local pos = if pot:IsA("BasePart") then pot.Position elseif pot:IsA("Model") then pot:GetPivot().Position else nil
			if pos then
				local d = ((root.Position - pos) * Vector3.new(1, 0, 1)).Magnitude
				local isGold = pot:GetAttribute("Golden") == true
				local score = if isGold then d * 0.25 else d
				if score < bestScore then
					bestScore = score
					bestPot = pos
				end
			end
		end
	end
	if not bestPot then
		Fn.stopWalk("EventGame")
		return
	end
	if ((root.Position - bestPot) * Vector3.new(1, 0, 1)).Magnitude > reach then
		Fn.stepWalkTo(Vector3.new(bestPot.X, root.Position.Y, bestPot.Z), math.max(2, reach - 1.2), "EventGame", 94)
		return
	end
	Fn.stopWalk("EventGame")
	fireEventGameAction("Palayok", "Swing")
end

local function getTargetThrowSafePos(cfg, root)
	local pad = Fn.getThrowPad()
	local canThrowFn = safeGetFn(cfg, "CanThrowFrom")
	if pad then
		local targetY = if math.abs(root.Position.Y - pad.Position.Y) <= 6 then root.Position.Y else (pad.Position.Y + 4)
		local padExit = Vector3.new(pad.Position.X, targetY, pad.Position.Z + pad.Size.Z * 0.5 + 5)
		if not canThrowFn then
			return padExit
		end
		local okExit, validExit = pcall(canThrowFn, padExit)
		if okExit and validExit == true then
			return padExit
		end
	end
	local rawCenter = safeGet(cfg, "CENTER")
	local center = if typeof(rawCenter) == "Vector3" then rawCenter else Vector3.new(-2, 2, -80)
	local rawMinZ = tonumber(safeGet(cfg, "MIN_Z"))
	local minZ = rawMinZ or -52
	return Vector3.new(center.X, root.Position.Y, math.max(minZ + 6, center.Z + 34))
end

local function pickTargetThrowSlot(eventId, cfg, activeFolder)
	local modes = safeGet(cfg, "MODES")
	local mode = typeof(modes) == "table" and safeGet(modes, eventId)
	local slots = typeof(mode) == "table" and tonumber(safeGet(mode, "Slots"))
	local getFn = safeGetFn(cfg, "Get")
	if not isFiniteNumber(slots) or slots < 1 or not getFn then
		return nil, 0
	end
	local okNow, serverNow = pcall(function()
		return Workspace:GetServerTimeNow()
	end)
	if not okNow or typeof(serverNow) ~= "number" then
		return nil, 0
	end
	local rawIntro = tonumber(safeGet(cfg, "INTRO"))
	local intro = if isFiniteNumber(rawIntro) then rawIntro else 8
	local startedAt = activeFolder:GetAttribute("StartedAt")
	if not isFiniteNumber(startedAt) or (serverNow - startedAt) < intro then
		return nil, 0
	end
	local rawFlight = tonumber(safeGet(cfg, "FLIGHT"))
	local flight = if isFiniteNumber(rawFlight) then rawFlight else 0.8
	local hitTime = serverNow + flight
	local bestSlot = nil
	local bestPoints = -1
	local bestEnds = math.huge
	for slot = 1, math.floor(slots) do
		local downUntil = activeFolder:GetAttribute("Down" .. slot)
		local downAt = if isFiniteNumber(downUntil) then downUntil else 0
		if downAt <= serverNow then
			local okInfo, info = pcall(getFn, eventId, slot, hitTime)
			if okInfo and typeof(info) == "table" and info.Visible == true then
				local points = if isFiniteNumber(info.Points) then info.Points elseif eventId == "ParolParade" and info.Gold == true then 5 elseif eventId == "NocheBuena" and info.Gold == true then 3 else 1
				local ends = if isFiniteNumber(info.Ends) then info.Ends else math.huge
				if points > bestPoints or (points == bestPoints and ends < bestEnds) then
					bestSlot = slot
					bestPoints = points
					bestEnds = ends
				end
			end
		end
	end
	return bestSlot, if bestPoints > 0 then bestPoints else 0
end

local function findEventHudLeaveButton()
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then
		return nil
	end
	for _, sg in ipairs(playerGui:GetChildren()) do
		if sg:IsA("ScreenGui") and sg.Enabled and string.sub(sg.Name, 1, 9) == "EventHud_" then
			for _, child in ipairs(sg:GetChildren()) do
				if child.Name == "Action" and child:IsA("GuiObject") and child.Visible then
					local btn = child:FindFirstChildWhichIsA("TextButton", true)
					local main = btn and btn:FindFirstChild("Main")
					local label = main and main:FindFirstChild("TextLabel")
					if btn and label and label:IsA("TextLabel") then
						local upper = string.upper(label.Text)
						if upper == "LEAVE" or string.sub(upper, 1, 7) == "LEAVE [" then
							return btn
						end
					end
				end
			end
		end
	end
	return nil
end

local function exitPadThrow()
	local leaveBtn = findEventHudLeaveButton()
	if leaveBtn then
		local okClick, fired = pcall(fireGuiButton, leaveBtn, false)
		if okClick and fired then
			return
		end
	end
	local okSel, selObj = pcall(function()
		if GuiService then
			return GuiService.SelectedObject
		end
		return nil
	end)
	local okFocus, focusedBox = pcall(function()
		if UserInputService then
			return UserInputService:GetFocusedTextBox()
		end
		return nil
	end)
	if VirtualInputManager and okSel and selObj == nil and okFocus and focusedBox == nil then
		pcall(function()
			VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Q, false, game)
			task.delay(0.03, function()
				pcall(function()
					VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Q, false, game)
				end)
			end)
		end)
	end
end

local function pickFallbackBalutTool()
	local character = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local bestTool = nil
	local bestIsSeed = false
	local bestRank = math.huge
	local bestScore = math.huge
	for _, container in ipairs({ character, backpack }) do
		if container then
			for _, child in ipairs(container:GetChildren()) do
				if child:IsA("Tool") and Fn.isBalutTool(child) then
					local isSeed = child:GetAttribute("SeedTool") == true
					local info = Fn.getBalutToolInfo(child)
					local rank = if info and typeof(info.rank) == "number" then info.rank else math.huge
					local score = if info and typeof(info.score) == "number" then info.score else 0
					if bestTool == nil
						or (isSeed and not bestIsSeed)
						or (isSeed == bestIsSeed and (rank < bestRank or (rank == bestRank and score < bestScore))) then
						bestTool = child
						bestIsSeed = isSeed
						bestRank = rank
						bestScore = score
					end
				end
			end
		end
	end
	return bestTool
end

local function stepTargetThrow(eventId, character, humanoid, root)
	local cfg = Mod.TargetThrowConfig
	if typeof(cfg) ~= "table" then
		Fn.stopWalk("EventGame")
		return
	end
	local functional = Workspace:FindFirstChild("Functional")
	local wsActive = functional and functional:FindFirstChild("ActiveEvents")
	local activeFolder = wsActive and wsActive:FindFirstChild(eventId)
	if not activeFolder then
		Fn.stopWalk("EventGame")
		return
	end
	local pad = Fn.getThrowPad()
	local onPad = pad ~= nil and Fn.isOnPad(pad, root.Position)
	local canThrowFn = safeGetFn(cfg, "CanThrowFrom")
	local canThrow = true
	if canThrowFn then
		local okCan, resCan = pcall(canThrowFn, root.Position)
		canThrow = okCan and resCan == true
	end
	if onPad and root.Anchored then
		Fn.stopWalk("EventGame")
		exitPadThrow()
		Timers.eventGameNextAt = os.clock() + 0.3
		return
	end
	if onPad or not canThrow then
		Fn.stepWalkTo(getTargetThrowSafePos(cfg, root), 2.5, "EventGame", 94)
		return
	end
	Fn.stopWalk("EventGame")
	local heldTool = character:FindFirstChildWhichIsA("Tool")
	if not (heldTool and Fn.isBalutTool(heldTool)) then
		local equipTool = pickFallbackBalutTool()
		local nowClk = os.clock()
		if equipTool then
			if (nowClk - Timers.lastEquipAt) >= 0.16 then
				Timers.lastEquipAt = nowClk
				pcall(function()
					humanoid:EquipTool(equipTool)
				end)
			end
			Timers.eventGameNextAt = nowClk + 0.2
		else
			Timers.eventGameNextAt = nowClk + 0.5
		end
		return
	end
	local slot = pickTargetThrowSlot(eventId, cfg, activeFolder)
	if not slot then
		return
	end
	local rawCd = tonumber(safeGet(cfg, "COOLDOWN"))
	local cooldown = if isFiniteNumber(rawCd) and rawCd > 0 then rawCd else 1
	local sent = fireEventGameAction(eventId, "Throw", slot, true)
	Timers.eventGameNextAt = os.clock() + (if sent then (math.max(cooldown, 1) + 0.2) else 0.5)
end

function Fn.runEventGamesStep()
	if not isAlive() or not State.autoEventGamesEnabled or State.christmasBusy or State.santaWishBusy or State.aguinaldoBusy then
		if State.eventGamesBusy then
			State.eventGamesBusy = false
			Fn.stopWalk("EventGame")
			if string.sub(State.currentAction, 1, 7) == "Event: " then
				Fn.updateStatusReadout("Idle")
			end
		end
		return false
	end
	local evId = getActiveEventGameId()
	if not evId then
		if State.eventGamesBusy then
			State.eventGamesBusy = false
			Fn.stopWalk("EventGame")
			if string.sub(State.currentAction, 1, 7) == "Event: " then
				Fn.updateStatusReadout("Idle")
			end
		end
		return false
	end
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and humanoid and root and humanoid.Health > 0) then
		if State.eventGamesBusy then
			State.eventGamesBusy = false
			Fn.stopWalk("EventGame")
			if string.sub(State.currentAction, 1, 7) == "Event: " then
				Fn.updateStatusReadout("Idle")
			end
		end
		return false
	end
	local now = os.clock()
	if now < (Timers.eventGameNextAt or 0) then
		return true
	end
	State.eventGamesBusy = true
	Fn.updateStatusReadout("Event: " .. evId)
	if Fn.getThrowPhase() ~= "Idle" then
		Fn.abortAimStance()
		Fn.triggerThrowGuiAction(true)
		return true
	end
	Fn.stopWalk("BalutRain")
	Fn.stopWalk("NightVendor")
	Fn.stopWalk("Throw")
	Fn.stopWalk("ThrowRearm")
	Fn.stopWalk("Bench")
	Fn.stopWalk("Roll")
	if Fn.isOnBench() then
		Fn.exitBenchAndStepOff("EventGame", nil, function()
			return State.autoEventGamesEnabled and not State.christmasBusy and not State.santaWishBusy and not State.aguinaldoBusy
		end)
		if not isAlive() or not State.autoEventGamesEnabled or State.christmasBusy or State.santaWishBusy or State.aguinaldoBusy then
			State.eventGamesBusy = false
			return false
		end
		if Fn.isOnBench() then
			Timers.eventGameNextAt = os.clock() + 0.25
			return true
		end
		character = LocalPlayer.Character
		humanoid = character and character:FindFirstChildOfClass("Humanoid")
		root = character and character:FindFirstChild("HumanoidRootPart")
		if not (character and humanoid and root and humanoid.Health > 0) then
			State.eventGamesBusy = false
			return false
		end
	end
	if evId == "NocheBuena" or evId == "ParolParade" then
		local held = character:FindFirstChildWhichIsA("Tool")
		if not (held and Fn.isBalutTool(held)) and pickFallbackBalutTool() == nil then
			State.eventGamesBusy = false
			Fn.stopWalk("EventGame")
			Timers.eventGameNextAt = os.clock() + 1.5
			return false
		end
	end
	Timers.eventGameNextAt = os.clock() + (if evId == "Palayok" then 0.9 elseif evId == "Biik" then 0.75 elseif evId == "NocheBuena" or evId == "ParolParade" then 0.25 else 0.4)
	local okEv, errEv = true, nil
	if evId == "Bagyo" then
		okEv, errEv = pcall(stepBagyo, root)
	elseif evId == "BelenNight" then
		okEv, errEv = pcall(stepBelenNight, root)
	elseif evId == "Biik" then
		okEv, errEv = pcall(stepBiik, root)
	elseif evId == "Palayok" then
		okEv, errEv = pcall(stepPalayok, root)
	elseif evId == "NocheBuena" or evId == "ParolParade" then
		okEv, errEv = pcall(stepTargetThrow, evId, character, humanoid, root)
	end
	if not okEv then
		warn("EventGame " .. tostring(evId) .. ": " .. tostring(errEv))
	end
	if Nav.active and Nav.owner == "EventGame" then
		Timers.eventGameNextAt = math.min(Timers.eventGameNextAt, os.clock() + 0.25)
	end
	return true
end

function Fn.installGameHooks()
	local waitForPressFn = typeof(Mod.ThrowInput) == "table" and safeGetFn(Mod.ThrowInput, "WaitForPress")
	if waitForPressFn and not installedHooks.ThrowInput_WaitForPress then
		if not Mod.origWaitForPress then
			Mod.origWaitForPress = waitForPressFn
		end
		if writeHookField(Mod.ThrowInput, "WaitForPress", function(...)
			if isAlive() and Fn.isThrowWorkActive() and not Fn.hasInThrowOverride() then
				local character = LocalPlayer.Character
				local heldTool = character and character:FindFirstChildWhichIsA("Tool")
				if heldTool and Fn.isBalutTool(heldTool) and not Fn.isBalutToolAllowed(heldTool) then
					return false
				end
				local myGen = ThrowMeta.inputGen
				Timers.lastThrowCdAt = os.clock()
				if State.skipThrowEnabled then
					task.wait()
				else
					task.wait(0.04)
				end
				if myGen ~= ThrowMeta.inputGen or not isAlive() or Fn.hasInThrowOverride() then
					return false
				end
				if not Fn.isThrowWorkActive() then
					return Mod.origWaitForPress(...)
				end
				local curChar = LocalPlayer.Character
				local curHeld = curChar and curChar:FindFirstChildWhichIsA("Tool")
				if curHeld and Fn.isBalutTool(curHeld) and not Fn.isBalutToolAllowed(curHeld) then
					return false
				end
				return true
			end
			return Mod.origWaitForPress(...)
		end) then
			installedHooks.ThrowInput_WaitForPress = true
		end
	end
	local stopInputFn = typeof(Mod.ThrowInput) == "table" and safeGetFn(Mod.ThrowInput, "Stop")
	if stopInputFn and not installedHooks.ThrowInput_Stop then
		if not Mod.origThrowInputStop then
			Mod.origThrowInputStop = stopInputFn
		end
		if writeHookField(Mod.ThrowInput, "Stop", function(...)
			ThrowMeta.inputGen += 1
			return Mod.origThrowInputStop(...)
		end) then
			installedHooks.ThrowInput_Stop = true
		end
	end

	if typeof(Mod.SkipSetting) == "table" then
		if not installedHooks.SkipSetting_IsEnabled then
			local fn = safeGetFn(Mod.SkipSetting, "IsEnabled")
			if fn then
				if not Mod.origSkipIsEnabled then
					Mod.origSkipIsEnabled = fn
				end
				if State.savedSkipSetting == nil then
					local okSaved, valSaved = pcall(Mod.origSkipIsEnabled)
					if okSaved and typeof(valSaved) == "boolean" then
						State.savedSkipSetting = valSaved
					end
				end
				if writeHookField(Mod.SkipSetting, "IsEnabled", function()
					if isAlive() and State.skipThrowEnabled then
						return true
					end
					return Mod.origSkipIsEnabled()
				end) then
					installedHooks.SkipSetting_IsEnabled = true
				end
			end
		end
		if not installedHooks.SkipSetting_Pressed then
			if not Mod.origSkipPressed then
				Mod.origSkipPressed = safeGetFn(Mod.SkipSetting, "Pressed")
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
				installedHooks.SkipSetting_Pressed = true
			end
		end
		if not installedHooks.SkipSetting_Scale then
			if not Mod.origSkipScale then
				Mod.origSkipScale = safeGetFn(Mod.SkipSetting, "Scale")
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
				installedHooks.SkipSetting_Scale = true
			end
		end
	end

	if typeof(Mod.CircleTransition) == "table" then
		if not installedHooks.CircleTransition_Play then
			local playFn = safeGetFn(Mod.CircleTransition, "Play")
			if playFn then
				if not Mod.origCirclePlay then
					Mod.origCirclePlay = playFn
				end
				if writeHookField(Mod.CircleTransition, "Play", function(...)
					if isAlive() and State.skipThrowEnabled then
						return runSkipCallbacks(...)
					end
					return Mod.origCirclePlay(...)
				end) then
					installedHooks.CircleTransition_Play = true
				end
			end
		end
		if not installedHooks.CircleTransition_PlayThrough then
			local playThroughFn = safeGetFn(Mod.CircleTransition, "PlayThrough")
			if playThroughFn then
				if not Mod.origCirclePlayThrough then
					Mod.origCirclePlayThrough = playThroughFn
				end
				if writeHookField(Mod.CircleTransition, "PlayThrough", function(...)
					if isAlive() and State.skipThrowEnabled then
						return runSkipCallbacks(...)
					end
					return Mod.origCirclePlayThrough(...)
				end) then
					installedHooks.CircleTransition_PlayThrough = true
				end
			end
		end
	end

	local blackBarsShowFn = typeof(Mod.BlackBars) == "table" and safeGetFn(Mod.BlackBars, "Show")
	if blackBarsShowFn and not installedHooks.BlackBars_Show then
		if not Mod.origBlackBarsShow then
			Mod.origBlackBarsShow = blackBarsShowFn
		end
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
			installedHooks.BlackBars_Show = true
		end
	end

	local sectionAtFn = typeof(Mod.ThrowTimingBar) == "table" and safeGetFn(Mod.ThrowTimingBar, "SectionAt")
	if sectionAtFn and not installedHooks.ThrowTimingBar_SectionAt then
		if not Mod.origSectionAt then
			Mod.origSectionAt = sectionAtFn
		end
		if writeHookField(Mod.ThrowTimingBar, "SectionAt", function(progress)
			if isAlive() and Fn.isThrowWorkActive() and not Fn.hasInThrowOverride() then
				return Data.PERFECT_SECTION
			end
			return Mod.origSectionAt(progress)
		end) then
			installedHooks.ThrowTimingBar_SectionAt = true
		end
	end

	local function isThrowStatePhase(targetPhase)
		if typeof(Mod.ThrowState) ~= "table" then
			return true
		end
		local isFn = safeGetFn(Mod.ThrowState, "Is")
		if isFn then
			local ok, matched = pcall(isFn, targetPhase)
			if ok and typeof(matched) == "boolean" then
				return matched
			end
		end
		local p = safeGet(Mod.ThrowState, "Phase")
		if typeof(p) == "string" and p ~= "" then
			return p == targetPhase
		end
		return true
	end

	if not Fn.waitThrowCooldown then
		Fn.waitThrowCooldown = function(requireCanAgain, canThrowAgain, expectedRevealGen)
			local rawCd = typeof(Mod) == "table" and typeof(Mod.ThrowConfig) == "table" and tonumber(Mod.ThrowConfig.MIN_THROW_INTERVAL)
			local cd = if isFiniteNumber(rawCd) and rawCd >= 0 then rawCd else 3
			cd = cd + 0.3
			local lastStamp = math.max(tonumber(Timers.lastThrowCdAt) or 0, tonumber(Timers.lastAgainAt) or 0, tonumber(Timers.lastThrowStartAt) or 0)
			local now = os.clock()
			if lastStamp <= 0 or (now - lastStamp) > 15 then
				lastStamp = now
				Timers.lastThrowCdAt = now
			end
			local deadline = lastStamp + cd
			while isAlive() do
				if expectedRevealGen ~= nil and (ThrowMeta.revealGen ~= expectedRevealGen or not isThrowStatePhase("Reveal")) then
					return false
				end
				local t = os.clock()
				local work = Fn.isThrowWorkActive()
				local prio = Fn.hasInThrowOverride()
				local afkOk = Fn.isAfkThrowWindowOpen(t)
				local hasTool = Fn.pickBestBalutTool() ~= nil
				local curChar = LocalPlayer.Character
				local heldTool = curChar and curChar:FindFirstChildWhichIsA("Tool")
				local heldAllowed = not (heldTool and Fn.isBalutTool(heldTool) and not Fn.isBalutToolAllowed(heldTool))
				local foodAllowed = heldAllowed and Fn.isFoodNameAllowed(ThrowMeta.lastRevealFoodName, heldTool)
				if not (work and not prio and afkOk and hasTool and foodAllowed and (not requireCanAgain or canThrowAgain ~= false)) then
					return false
				end
				if t >= deadline then
					return true
				end
				task.wait(math.min(0.1, deadline - t))
			end
			return false
		end
	end

	if typeof(Mod.ThrowRevealChoices) == "table" then
		if not installedHooks.ThrowRevealChoices_Hide then
			local revealHideFn = safeGetFn(Mod.ThrowRevealChoices, "Hide")
			if revealHideFn then
				if not Mod.origRevealHide then
					Mod.origRevealHide = revealHideFn
				end
				if writeHookField(Mod.ThrowRevealChoices, "Hide", function(...)
					ThrowMeta.revealGen += 1
					ThrowMeta.revealShownAt = 0
					ThrowMeta.revealAgainTries = 0
					ThrowMeta.lastRevealFoodName = nil
					return Mod.origRevealHide(...)
				end) then
					installedHooks.ThrowRevealChoices_Hide = true
				end
			end
		end
		if not installedHooks.ThrowRevealChoices_Wait then
			local revealWaitFn = safeGetFn(Mod.ThrowRevealChoices, "Wait")
			if revealWaitFn then
				if not Mod.origRevealWait then
					Mod.origRevealWait = revealWaitFn
				end
				if writeHookField(Mod.ThrowRevealChoices, "Wait", function(canThrowAgain)
					if isAlive() and (Fn.isThrowWorkActive() or State.autoGoBackEnabled or State.vendorBusy) then
						ThrowMeta.revealGen += 1
						local myRevealGen = ThrowMeta.revealGen
						if not State.skipThrowEnabled then
							task.wait(0.08)
						else
							task.wait()
						end
						if not isAlive() or myRevealGen ~= ThrowMeta.revealGen or not isThrowStatePhase("Reveal") then
							return nil
						end
						local work = Fn.isThrowWorkActive()
						local prio = Fn.hasInThrowOverride()
						local afkOk = Fn.isAfkThrowWindowOpen(os.clock())
						local hasTool = Fn.pickBestBalutTool() ~= nil
						local curChar = LocalPlayer.Character
						local heldTool = curChar and curChar:FindFirstChildWhichIsA("Tool")
						local heldAllowed = not (heldTool and Fn.isBalutTool(heldTool) and not Fn.isBalutToolAllowed(heldTool))
						local foodAllowed = heldAllowed and Fn.isFoodNameAllowed(ThrowMeta.lastRevealFoodName, heldTool)
						if work and not prio and afkOk and canThrowAgain ~= false and hasTool and foodAllowed then
							if Fn.waitThrowCooldown(true, canThrowAgain, myRevealGen) then
								local stamp = os.clock()
								Timers.lastAgainAt = stamp
								Timers.lastThrowCdAt = stamp
								Timers.lastThrowStartAt = stamp
								ThrowMeta.nonIdleSince = stamp
								resetThrowRearmState()
								ThrowMeta.revealShownAt = 0
								ThrowMeta.revealAgainTries = 0
								return "again"
							end
							if not isAlive() or myRevealGen ~= ThrowMeta.revealGen or not isThrowStatePhase("Reveal") then
								return nil
							end
						end
						if State.autoGoBackEnabled or work or State.vendorBusy then
							ThrowMeta.revealShownAt = 0
							ThrowMeta.revealAgainTries = 0
							ThrowMeta.lastRevealFoodName = nil
							return "back"
						end
					end
					return Mod.origRevealWait(canThrowAgain)
				end) then
					installedHooks.ThrowRevealChoices_Wait = true
				end
			end
		end
		if not installedHooks.ThrowRevealChoices_NextFood then
			local nextFoodFn = safeGetFn(Mod.ThrowRevealChoices, "NextFood")
			if nextFoodFn then
				if not Mod.origNextFood then
					Mod.origNextFood = nextFoodFn
				end
				if writeHookField(Mod.ThrowRevealChoices, "NextFood", function(currentFoodName)
					if isAlive() and Fn.isThrowWorkActive() and not Fn.hasInThrowOverride() and Fn.isAfkThrowWindowOpen(os.clock()) then
						local bestTool, bestInfo = Fn.pickBestBalutTool()
						if bestTool and bestInfo then
							local attrFood = bestTool:GetAttribute("FoodName")
							if typeof(attrFood) == "string" and attrFood ~= "" then
								return attrFood
							end
							return bestInfo.name
						end
						return nil
					end
					return Mod.origNextFood(currentFoodName)
				end) then
					installedHooks.ThrowRevealChoices_NextFood = true
				end
			end
		end
	end

	local padSetFn = typeof(Mod.ThrowPadOverride) == "table" and safeGetFn(Mod.ThrowPadOverride, "Set")
	if padSetFn and not installedHooks.ThrowPadOverride_Set then
		if not Mod.origThrowPadSet then
			Mod.origThrowPadSet = padSetFn
		end
		if writeHookField(Mod.ThrowPadOverride, "Set", function(eventId, callback)
			if eventId ~= nil then
				ThrowPadOverrides[eventId] = if typeof(callback) == "function" then true else nil
			end
			return Mod.origThrowPadSet(eventId, callback)
		end) then
			installedHooks.ThrowPadOverride_Set = true
		end
	end
	local padTakeFn = typeof(Mod.ThrowPadOverride) == "table" and safeGetFn(Mod.ThrowPadOverride, "Take")
	if padTakeFn and not installedHooks.ThrowPadOverride_Take then
		if not Mod.origThrowPadTake then
			Mod.origThrowPadTake = padTakeFn
		end
		if writeHookField(Mod.ThrowPadOverride, "Take", function()
			if isAlive() and State.autoEventGamesEnabled then
				local hasTarget = false
				local onlyTarget = true
				for k, v in pairs(ThrowPadOverrides) do
					if v then
						if k == "NocheBuena" or k == "ParolParade" then
							hasTarget = true
						else
							onlyTarget = false
							break
						end
					end
				end
				if hasTarget and onlyTarget then
					return true
				end
			end
			return Mod.origThrowPadTake()
		end) then
			installedHooks.ThrowPadOverride_Take = true
		end
	end

	if typeof(Mod.ThrowRevealController) == "table" then
		local function hideRevealSafe()
			local hideFn = safeGetFn(Mod.ThrowRevealController, "Hide")
			if hideFn then
				local okHide = pcall(hideFn)
				if okHide then
					return
				end
			end
			local choicesHideFn = typeof(Mod.ThrowRevealChoices) == "table" and safeGetFn(Mod.ThrowRevealChoices, "Hide")
			if choicesHideFn then
				pcall(choicesHideFn)
			end
		end

		local function resolveSkipRevealChoice(foodName)
			ThrowMeta.lastRevealFoodName = if typeof(foodName) == "string" and foodName ~= "" then foodName else nil
			ThrowMeta.revealGen += 1
			local myRevealGen = ThrowMeta.revealGen
			task.wait(0.05)
			if not isAlive() or myRevealGen ~= ThrowMeta.revealGen or not isThrowStatePhase("Reveal") then
				return nil
			end
			local work = Fn.isThrowWorkActive()
			local prio = Fn.hasInThrowOverride()
			local afkOk = Fn.isAfkThrowWindowOpen(os.clock())
			local hasTool = Fn.pickBestBalutTool() ~= nil
			local curChar = LocalPlayer.Character
			local heldTool = curChar and curChar:FindFirstChildWhichIsA("Tool")
			local heldAllowed = not (heldTool and Fn.isBalutTool(heldTool) and not Fn.isBalutToolAllowed(heldTool))
			local foodAllowed = heldAllowed and Fn.isFoodNameAllowed(foodName, heldTool)
			if isAlive() and work and not prio and afkOk and hasTool and foodAllowed then
				if Fn.waitThrowCooldown(false, true, myRevealGen) then
					local stamp = os.clock()
					Timers.lastAgainAt = stamp
					Timers.lastThrowCdAt = stamp
					Timers.lastThrowStartAt = stamp
					ThrowMeta.nonIdleSince = stamp
					resetThrowRearmState()
					ThrowMeta.revealShownAt = 0
					ThrowMeta.revealAgainTries = 0
					return "again"
				end
				if not isAlive() or myRevealGen ~= ThrowMeta.revealGen or not isThrowStatePhase("Reveal") then
					return nil
				end
			end
			ThrowMeta.revealShownAt = 0
			ThrowMeta.revealAgainTries = 0
			ThrowMeta.lastRevealFoodName = nil
			return "back"
		end

		local playTreeFn = safeGetFn(Mod.ThrowRevealController, "PlayTree")
		if playTreeFn and not installedHooks.ThrowRevealController_PlayTree then
			if not Mod.origRevealPlayTree then
				Mod.origRevealPlayTree = playTreeFn
			end
			if writeHookField(Mod.ThrowRevealController, "PlayTree", function(result, model, foodName)
				local matchesSkippedHatch = ThrowMeta.skippedHatchModel ~= nil and model == ThrowMeta.skippedHatchModel
				if isAlive() and (State.skipThrowEnabled or matchesSkippedHatch) and (Fn.isThrowWorkActive() or State.autoGoBackEnabled or State.vendorBusy) then
					if matchesSkippedHatch then
						ThrowMeta.skippedHatchModel = nil
					end
					if not model or not isThrowStatePhase("Reveal") then
						if typeof(model) == "Instance" then
							pcall(function()
								if model.Parent then
									model:Destroy()
								end
							end)
						end
						if matchesSkippedHatch then
							hideRevealSafe()
						end
						return nil
					end
					if typeof(model) == "Instance" then
						pcall(function()
							if model.Parent then
								model:Destroy()
							end
						end)
					end
					hideRevealSafe()
					return resolveSkipRevealChoice(foodName)
				end
				if matchesSkippedHatch then
					ThrowMeta.skippedHatchModel = nil
					if typeof(model) == "Instance" then
						pcall(function()
							if model.Parent then
								model:Destroy()
							end
						end)
					end
					hideRevealSafe()
					return nil
				end
				if typeof(model) ~= "Instance" then
					return nil
				end
				if isAlive() and isThrowStatePhase("Reveal") then
					ThrowMeta.lastRevealFoodName = if typeof(foodName) == "string" and foodName ~= "" then foodName else nil
				end
				return Mod.origRevealPlayTree(result, model, foodName)
			end) then
				installedHooks.ThrowRevealController_PlayTree = true
			end
		end

		local playRevealFn = safeGetFn(Mod.ThrowRevealController, "Play")
		if playRevealFn and not installedHooks.ThrowRevealController_Play then
			if not Mod.origRevealPlay then
				Mod.origRevealPlay = playRevealFn
			end
			if writeHookField(Mod.ThrowRevealController, "Play", function(result, targetPos, cframe, pos, foodName)
				if isAlive() and State.skipThrowEnabled and (Fn.isThrowWorkActive() or State.autoGoBackEnabled or State.vendorBusy) then
					if not isThrowStatePhase("Playing") then
						return nil
					end
					if typeof(Mod.ThrowState) == "table" then
						writeHookField(Mod.ThrowState, "Phase", "Reveal")
					end
					hideRevealSafe()
					return resolveSkipRevealChoice(foodName)
				end
				if isAlive() and isThrowStatePhase("Playing") then
					ThrowMeta.lastRevealFoodName = if typeof(foodName) == "string" and foodName ~= "" then foodName else nil
				end
				return Mod.origRevealPlay(result, targetPos, cframe, pos, foodName)
			end) then
				installedHooks.ThrowRevealController_Play = true
			end
		end
	end

	local hatchPlayFn = typeof(Mod.BalutHatch) == "table" and safeGetFn(Mod.BalutHatch, "Play")
	if hatchPlayFn and not installedHooks.BalutHatch_Play then
		if not Mod.origBalutHatchPlay then
			Mod.origBalutHatchPlay = hatchPlayFn
		end
		if writeHookField(Mod.BalutHatch, "Play", function(...)
			if isAlive() and State.skipThrowEnabled and installedHooks.ThrowRevealController_PlayTree and (Fn.isThrowWorkActive() or State.autoGoBackEnabled or State.vendorBusy) then
				if typeof(Mod.ThrowState) == "table" then
					writeHookField(Mod.ThrowState, "Phase", "Reveal")
				end
				local stopFn = safeGetFn(Mod.BalutHatch, "Stop")
				if stopFn then
					pcall(stopFn)
				end
				local foodModel = select(2, ...)
				if installedHooks.ThrowRevealController_PlayTree and typeof(foodModel) == "Instance" then
					if typeof(ThrowMeta.skippedHatchModel) == "Instance" and ThrowMeta.skippedHatchModel ~= foodModel then
						local prevModel = ThrowMeta.skippedHatchModel
						pcall(function()
							if prevModel.Parent then
								prevModel:Destroy()
							end
						end)
					end
					ThrowMeta.skippedHatchModel = foodModel
					return foodModel
				end
				ThrowMeta.skippedHatchModel = nil
				if typeof(foodModel) == "Instance" then
					pcall(function()
						if foodModel.Parent then
							foodModel:Destroy()
						end
					end)
				end
				return nil
			end
			return Mod.origBalutHatchPlay(...)
		end) then
			installedHooks.BalutHatch_Play = true
		end
	end

	local treeGrowPlayFn = typeof(Mod.TreeGrow) == "table" and safeGetFn(Mod.TreeGrow, "Play")
	if treeGrowPlayFn and not installedHooks.TreeGrow_Play then
		if not Mod.origTreeGrowPlay then
			Mod.origTreeGrowPlay = treeGrowPlayFn
		end
		if writeHookField(Mod.TreeGrow, "Play", function(...)
			if isAlive() and State.skipThrowEnabled and installedHooks.ThrowRevealController_PlayTree and (Fn.isThrowWorkActive() or State.autoGoBackEnabled or State.vendorBusy) then
				if typeof(Mod.ThrowState) == "table" then
					writeHookField(Mod.ThrowState, "Phase", "Reveal")
				end
				local stopCamFn = safeGetFn(Mod.TreeGrow, "StopCamera")
				if stopCamFn then
					pcall(stopCamFn)
				end
				local seedModel = select(2, ...)
				if installedHooks.ThrowRevealController_PlayTree and typeof(seedModel) == "Instance" then
					if typeof(ThrowMeta.skippedHatchModel) == "Instance" and ThrowMeta.skippedHatchModel ~= seedModel then
						local prevModel = ThrowMeta.skippedHatchModel
						pcall(function()
							if prevModel.Parent then
								prevModel:Destroy()
							end
						end)
					end
					ThrowMeta.skippedHatchModel = seedModel
					return seedModel
				end
				ThrowMeta.skippedHatchModel = nil
				if typeof(seedModel) == "Instance" then
					pcall(function()
						if seedModel.Parent then
							seedModel:Destroy()
						end
					end)
				end
				return nil
			end
			return Mod.origTreeGrowPlay(...)
		end) then
			installedHooks.TreeGrow_Play = true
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
	State.autoThrowWhenNightEnabled = false
	State.dayMaxRarity = "Common"
	State.nightUseBestBalut = true
	State.autoGoBackEnabled = true
	State.skipThrowEnabled = false
	State.autoBenchEnabled = false
	State.autoBuyBalutsEnabled = false
	State.autoUpgradeRollEnabled = false
	State.buyMinRarity = "Rare"
	State.autoNightVendorEnabled = false
	State.vendorMinRarity = "Rare"
	State.vendorBusy = false
	Fn.resetVendorSession("")
	State.autoPresentEnabled = false
	State.christmasBusy = false
	State.autoBalutRainEnabled = false
	State.autoSantaWishEnabled = false
	State.santaWishSkipFavorites = true
	State.santaWishAllowBase = false
	State.santaWishBusy = false
	State.santaWishLastSlot = nil
	State.santaWishNextTryAt = 0
	State.santaWishHandInDone = false
	State.autoDailyRewardsEnabled = false
	State.dailyRewardsBusy = false
	State.autoSimbangGabiEnabled = false
	State.simbangBusy = false
	State.autoAguinaldoEnabled = false
	State.aguinaldoBusy = false
	State.aguinaldoNextAt = 0
	State.autoOfflineEarningsEnabled = false
	State.offlineEarningsBusy = false
	State.offlineEarningsDone = false
	State.autoEventGamesEnabled = false
	State.eventGamesBusy = false
	State.belenCarryIdx = nil
	State.rearmDirIndex = 0
	ThrowMeta.revealGen += 1
	ThrowMeta.lastRevealFoodName = nil
	Timers.equipBest = 0
	Timers.afkPing = 0
	Timers.afkClaim = 0
	Timers.upgradeRoll = 0
	Timers.nightVendorCheck = 0
	Timers.lastThrowCdAt = 0
	Timers.ulanPoll = 0
	Timers.lastEquipAt = 0
	Timers.lastEventCutsceneSkip = 0
	Timers.dailyRewardsNextAt = 0
	Timers.simbangNextAt = 0
	Timers.offlineEarningsNextAt = 0
	Timers.eventGameNextAt = 0
	table.clear(Cache)
	resetThrowRearmState()

	Fn.clearNav()
	Fn.syncSkipSetting()

	local controlDefaults = {
		{ ctrl = UI.controls.fullAfkToggle, val = false },
		{ ctrl = UI.controls.afkBenchSecondsSlider, val = 45 },
		{ ctrl = UI.controls.afkBuySecondsSlider, val = 20 },
		{ ctrl = UI.controls.afkThrowSecondsSlider, val = 30 },
		{ ctrl = UI.controls.autoEquipPetsToggle, val = false },
		{ ctrl = UI.controls.autoThrowToggle, val = false },
		{ ctrl = UI.controls.autoThrowWhenNightToggle, val = false },
		{ ctrl = UI.controls.nightBestBalutToggle, val = true },
		{ ctrl = UI.controls.autoGoBackToggle, val = true },
		{ ctrl = UI.controls.skipThrowToggle, val = false },
		{ ctrl = UI.controls.autoBenchToggle, val = false },
		{ ctrl = UI.controls.autoBuyBalutsToggle, val = false },
		{ ctrl = UI.controls.autoUpgradeRollToggle, val = false },
		{ ctrl = UI.controls.autoNightVendorToggle, val = false },
		{ ctrl = UI.controls.autoPresentToggle, val = false },
		{ ctrl = UI.controls.autoBalutRainToggle, val = false },
		{ ctrl = UI.controls.autoSantaWishToggle, val = false },
		{ ctrl = UI.controls.santaWishSkipFavToggle, val = true },
		{ ctrl = UI.controls.santaWishAllowBaseToggle, val = false },
		{ ctrl = UI.controls.autoDailyRewardsToggle, val = false },
		{ ctrl = UI.controls.autoSimbangGabiToggle, val = false },
		{ ctrl = UI.controls.autoAguinaldoToggle, val = false },
		{ ctrl = UI.controls.autoOfflineEarningsToggle, val = false },
		{ ctrl = UI.controls.autoEventGamesToggle, val = false },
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
	local configsFolder = SharedFolder and SharedFolder:FindFirstChild("Configs")
	local packagesFolder = SharedFolder and SharedFolder:FindFirstChild("Packages")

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
			{ key = "AnimalsConfig", name = "AnimalsConfig" },
			{ key = "PullUpBarConfig", name = "PullUpBarConfig" },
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

		local x2Name = Fn.getRemoteName("PullUpBar", "RequestX2Boost", "RequestPullUpBarX2Boost")
		local stopName = Fn.getRemoteName("PullUpBar", "RequestStopTraining", "RequestPullUpBarStopTraining")
		local rollName = Fn.getRemoteName("Food", "Roll", "RollFood")
		local buyName = Fn.getRemoteName("Food", "Buy", "BuyRolledFood")
		local upgradeName = Fn.getRemoteName("Food", "Upgrade", "UpgradeFoodRoll")
		Mod.RequestX2 = NetFolder:FindFirstChild("RE/" .. x2Name) or NetFolder:FindFirstChild(x2Name) or Mod.RequestX2
		Mod.StopTraining = NetFolder:FindFirstChild("RE/" .. stopName) or NetFolder:FindFirstChild(stopName) or Mod.StopTraining
		Mod.RollFood = NetFolder:FindFirstChild("RF/" .. rollName) or NetFolder:FindFirstChild(rollName) or Mod.RollFood
		Mod.BuyRolledFood = NetFolder:FindFirstChild("RF/" .. buyName) or NetFolder:FindFirstChild(buyName) or Mod.BuyRolledFood
		Mod.UpgradeFoodRoll = NetFolder:FindFirstChild("RF/" .. upgradeName) or NetFolder:FindFirstChild(upgradeName) or Mod.UpgradeFoodRoll

		for _, child in ipairs(configsFolder:GetDescendants()) do
			if child:IsA("ModuleScript") then
				local cl = string.lower(child.Name)
				if (cl:find("food") or cl:find("balut") or cl:find("seed")) and not cl:find("roll") and not cl:find("ulan") and not cl:find("balutrun") and Mod[child.Name] == nil then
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
			for _, evName in ipairs({ "SantaConfig", "UlanNgBalutConfig", "SantaWishConfig", "PaskoConfig", "BagyoConfig", "BelenConfig", "BiikConfig", "PalayokConfig", "TargetThrowConfig" }) do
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
			local inst = configsFolder:FindFirstChild(item.name, true)
			if inst and inst:IsA("ModuleScript") then
				task.spawn(function()
					local ok, res = pcall(dynRequire, inst)
					if not isAlive() then
						return
					end
					if ok and typeof(res) == "table" then
						Mod[item.key] = res
					end
				end)
			end
		end
	end

	refreshDropdownOptions()

	if configsFolder and Mod.ThrowConfig == nil then
		task.spawn(function()
			for attempt = 1, 6 do
				if not isAlive() then
					return
				end
				local inst = configsFolder:FindFirstChild("ThrowConfig", true)
				if inst and inst:IsA("ModuleScript") then
					local ok, res = pcall(dynRequire, inst)
					if not isAlive() then
						return
					end
					if ok and typeof(res) == "table" then
						Mod.ThrowConfig = res
						pcall(parseConfigTable, "ThrowConfig", res)
						if State.skipThrowEnabled then
							Fn.applyThrowSkipDurations(true)
						end
						break
					end
				end
				if attempt < 6 then
					task.wait(2)
				end
			end
		end)
	end

	task.spawn(function()
		local playerScripts = LocalPlayer:FindFirstChild("PlayerScripts") or LocalPlayer:WaitForChild("PlayerScripts", 5)
		if not isAlive() then
			return
		end
		local clientFolder = playerScripts and (playerScripts:FindFirstChild("Client") or playerScripts:WaitForChild("Client", 5))
		if not isAlive() or not clientFolder then
			return
		end

		local throwFolder = clientFolder:FindFirstChild("Throw") or clientFolder:WaitForChild("Throw", 5)
		if not isAlive() then
			return
		end
		if throwFolder then
			local throwModules = {
				{ key = "ThrowController", name = "ThrowController" },
				{ key = "ThrowInput", name = "ThrowInput" },
				{ key = "ThrowTimingBar", name = "ThrowTimingBar" },
				{ key = "ThrowRevealChoices", name = "ThrowRevealChoices" },
				{ key = "ThrowState", name = "ThrowState" },
				{ key = "ThrowWorld", name = "ThrowWorld" },
				{ key = "ThrowPadOverride", name = "ThrowPadOverride" },
				{ key = "ThrowAimController", name = "ThrowAimController" },
				{ key = "ThrowRevealController", name = "ThrowRevealController" },
				{ key = "BalutHatch", name = "BalutHatch" },
			}
			for _, item in ipairs(throwModules) do
				local m = throwFolder:FindFirstChild(item.name)
				if m and m:IsA("ModuleScript") then
					task.spawn(function()
						local ok, res = pcall(dynRequire, m)
						if not isAlive() then
							return
						end
						if ok and res ~= nil then
							Mod[item.key] = res
							Fn.installGameHooks()
						end
					end)
				end
			end
		end

		local effectsFolder = clientFolder:FindFirstChild("UIEffects") or clientFolder:WaitForChild("UIEffects", 5)
		if not isAlive() then
			return
		end
		if effectsFolder then
			for _, item in ipairs({
				{ key = "CircleTransition", name = "CircleTransition" },
				{ key = "BlackBars", name = "BlackBars" },
			}) do
				local m = effectsFolder:FindFirstChild(item.name)
				if m and m:IsA("ModuleScript") then
					task.spawn(function()
						local ok, res = pcall(dynRequire, m)
						if not isAlive() then
							return
						end
						if ok and typeof(res) == "table" then
							Mod[item.key] = res
							Fn.installGameHooks()
						end
					end)
				end
			end
		end

		local settingsFolder = clientFolder:FindFirstChild("Settings") or clientFolder:WaitForChild("Settings", 5)
		if not isAlive() then
			return
		end
		if settingsFolder then
			local skipMod = settingsFolder:FindFirstChild("SkipSetting")
			if skipMod and skipMod:IsA("ModuleScript") then
				task.spawn(function()
					local ok, res = pcall(dynRequire, skipMod)
					if not isAlive() then
						return
					end
					if ok and typeof(res) == "table" then
						Mod.SkipSetting = res
						State.appliedSkipActive = nil
						Fn.installGameHooks()
						Fn.syncSkipSetting()
					end
				end)
			end
		end

		local uiFolder = clientFolder:FindFirstChild("UI") or clientFolder:WaitForChild("UI", 5)
		if not isAlive() then
			return
		end
		if uiFolder then
			local hideMod = uiFolder:FindFirstChild("HideHUDController")
			if hideMod and hideMod:IsA("ModuleScript") then
				task.spawn(function()
					local ok, res = pcall(dynRequire, hideMod)
					if isAlive() and ok and typeof(res) == "table" then
						Mod.HideHUDController = res
					end
				end)
			end
		end
		if throwFolder then
			for _, modName in ipairs({ "ThrowAreaBanner", "ThrowLuckCounter", "ThrowSpeedLines", "ThrowCamera", "ThrowPlayer", "TreeGrow" }) do
				local m = throwFolder:FindFirstChild(modName)
				if m and m:IsA("ModuleScript") then
					task.spawn(function()
						local ok, res = pcall(dynRequire, m)
						if isAlive() and ok and typeof(res) == "table" then
							Mod[modName] = res
							if modName == "TreeGrow" then
								Fn.installGameHooks()
							end
						end
					end)
				end
			end
		end
	end)

	Fn.setupUlanListeners()
	Fn.setupVendorListeners()
	Fn.bindRewardWatchers()
	Fn.startSantaWatcher()
end

local function cleanup()
	State.running = false
	State.fullAfkEnabled = false
	State.afkPhaseEnd = 0
	State.autoEquipPetsEnabled = false
	State.autoThrowEnabled = false
	State.autoThrowWhenNightEnabled = false
	State.autoGoBackEnabled = false
	State.skipThrowEnabled = false
	State.appliedSkipActive = false
	State.autoBenchEnabled = false
	State.autoBuyBalutsEnabled = false
	State.autoUpgradeRollEnabled = false
	State.autoNightVendorEnabled = false
	State.vendorBusy = false
	Fn.resetVendorSession("")
	State.autoPresentEnabled = false
	State.christmasBusy = false
	State.autoBalutRainEnabled = false
	State.autoSantaWishEnabled = false
	State.santaWishBusy = false
	State.santaWishLastSlot = nil
	State.santaWishNextTryAt = 0
	State.santaWishHandInDone = false
	State.autoDailyRewardsEnabled = false
	State.dailyRewardsBusy = false
	State.autoSimbangGabiEnabled = false
	State.simbangBusy = false
	State.autoAguinaldoEnabled = false
	State.aguinaldoBusy = false
	State.aguinaldoNextAt = 0
	State.autoOfflineEarningsEnabled = false
	State.offlineEarningsBusy = false
	State.offlineEarningsDone = false
	State.autoEventGamesEnabled = false
	State.eventGamesBusy = false
	State.belenCarryIdx = nil
	Timers.dailyRewardsNextAt = 0
	Timers.simbangNextAt = 0
	Timers.offlineEarningsNextAt = 0
	Timers.eventGameNextAt = 0
	resetThrowRearmState()
	ThrowMeta.hookedThrowGui = nil
	State.hookedThrowChoices = nil
	ThrowMeta.revealGen += 1
	ThrowMeta.lastRevealFoodName = nil
	if typeof(ThrowMeta.skippedHatchModel) == "Instance" then
		local staleModel = ThrowMeta.skippedHatchModel
		pcall(function()
			if staleModel.Parent then
				staleModel:Destroy()
			end
		end)
	end
	ThrowMeta.skippedHatchModel = nil

	table.clear(SkipTrackSeenAt)
	table.clear(ToolInfoCache)
	table.clear(HookedChoiceButtons)
	table.clear(HookedThrowGuis)
	table.clear(HookedChoicesNodes)
	table.clear(ActiveUlanDrops)
	table.clear(UlanCatchTimes)
	table.clear(UlanCaughtAt)
	lastUlanDropKey = nil
	ThrowMeta.lastAimPress = 0
	Fn.stopWalk()
	Fn.clearNav()
	Fn.applyThrowSkipDurations(false)

	ThrowMeta.inputGen += 1
	if typeof(Mod.ThrowInput) == "table" then
		if Mod.origWaitForPress then
			writeHookField(Mod.ThrowInput, "WaitForPress", Mod.origWaitForPress)
		end
		if Mod.origThrowInputStop then
			writeHookField(Mod.ThrowInput, "Stop", Mod.origThrowInputStop)
		end
	end
	if typeof(Mod.ThrowTimingBar) == "table" and Mod.origSectionAt then
		writeHookField(Mod.ThrowTimingBar, "SectionAt", Mod.origSectionAt)
	end
	if typeof(Mod.ThrowRevealChoices) == "table" then
		if Mod.origRevealHide then
			writeHookField(Mod.ThrowRevealChoices, "Hide", Mod.origRevealHide)
		end
		if Mod.origRevealWait then
			writeHookField(Mod.ThrowRevealChoices, "Wait", Mod.origRevealWait)
		end
		if Mod.origNextFood then
			writeHookField(Mod.ThrowRevealChoices, "NextFood", Mod.origNextFood)
		end
	end
	if typeof(Mod.CircleTransition) == "table" then
		if Mod.origCirclePlay then
			writeHookField(Mod.CircleTransition, "Play", Mod.origCirclePlay)
		end
		if Mod.origCirclePlayThrough then
			writeHookField(Mod.CircleTransition, "PlayThrough", Mod.origCirclePlayThrough)
		end
	end
	if typeof(Mod.BlackBars) == "table" and Mod.origBlackBarsShow then
		writeHookField(Mod.BlackBars, "Show", Mod.origBlackBarsShow)
	end
	if typeof(Mod.ThrowPadOverride) == "table" then
		if Mod.origThrowPadSet then
			writeHookField(Mod.ThrowPadOverride, "Set", Mod.origThrowPadSet)
		end
		if Mod.origThrowPadTake then
			writeHookField(Mod.ThrowPadOverride, "Take", Mod.origThrowPadTake)
		end
	end
	if typeof(Mod.BalutHatch) == "table" and Mod.origBalutHatchPlay then
		writeHookField(Mod.BalutHatch, "Play", Mod.origBalutHatchPlay)
	end
	if typeof(Mod.TreeGrow) == "table" and Mod.origTreeGrowPlay then
		writeHookField(Mod.TreeGrow, "Play", Mod.origTreeGrowPlay)
	end
	if typeof(Mod.ThrowRevealController) == "table" then
		if Mod.origRevealPlayTree then
			writeHookField(Mod.ThrowRevealController, "PlayTree", Mod.origRevealPlayTree)
		end
		if Mod.origRevealPlay then
			writeHookField(Mod.ThrowRevealController, "Play", Mod.origRevealPlay)
		end
	end

	if typeof(Mod.SkipSetting) == "table" then
		if installedHooks.SkipSetting_IsEnabled then
			writeHookField(Mod.SkipSetting, "IsEnabled", Mod.origSkipIsEnabled)
		end
		if installedHooks.SkipSetting_Pressed then
			writeHookField(Mod.SkipSetting, "Pressed", Mod.origSkipPressed)
		end
		if installedHooks.SkipSetting_Scale then
			writeHookField(Mod.SkipSetting, "Scale", Mod.origSkipScale)
		end
		local setFn = safeGetFn(Mod.SkipSetting, "SetEnabled")
		if setFn and State.savedSkipSetting ~= nil then
			pcall(function()
				setFn(State.savedSkipSetting)
			end)
		end
	end
	table.clear(ThrowPadOverrides)
	table.clear(installedHooks)

	if State.sawThrowCamera then
		local cam = Workspace.CurrentCamera
		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local hideFn = typeof(Mod.BlackBars) == "table" and safeGetFn(Mod.BlackBars, "Hide")
		if hideFn then
			pcall(hideFn)
		end
		if cam and humanoid then
			pcall(function()
				cam.CameraType = Enum.CameraType.Custom
				cam.CameraSubject = humanoid
				if ThrowMeta.savedFov ~= nil then
					cam.FieldOfView = ThrowMeta.savedFov
				end
			end)
		end
		State.sawThrowCamera = false
	end

	State.hookedButton = nil
	disconnectCharConnections()
	for _, conn in ipairs(connections) do
		pcall(function()
			if typeof(conn) == "RBXScriptConnection" then
				if conn.Connected then
					conn:Disconnect()
				end
			elseif typeof(conn) == "table" and typeof(conn.Disconnect) == "function" then
				conn:Disconnect()
			end
		end)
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
			if enabled and not State.santaWishBusy then
				Timers.equipBest = os.clock()
				Fn.fireEquipBestPets()
			end
		end,
	})

	Tabs.main:CreateSection("Rewards")

	UI.controls.autoDailyRewardsToggle = Tabs.main:CreateToggle({
		Name = "Auto Daily Rewards",
		CurrentValue = false,
		Flag = "AutoDailyRewards",
		Callback = function(enabled)
			State.autoDailyRewardsEnabled = enabled
			if enabled then
				Timers.dailyRewardsNextAt = 0
			end
		end,
	})

	UI.controls.autoOfflineEarningsToggle = Tabs.main:CreateToggle({
		Name = "Auto Offline Earnings",
		CurrentValue = false,
		Flag = "AutoOfflineEarnings",
		Callback = function(enabled)
			State.autoOfflineEarningsEnabled = enabled
			if enabled then
				State.offlineEarningsDone = false
				Timers.offlineEarningsNextAt = 0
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
			if Fn.getThrowPhase() == "Idle" then
				Timers.lastAgainAt = 0
				Timers.lastThrowActiveAt = 0
				Timers.lastThrowStartAt = 0
				Timers.lastThrowCdAt = 0
				ThrowMeta.lastPhase = "Idle"
				resetThrowRearmState()
			end
			if enabled then
				Fn.enforceAllowedEquippedBalut()
			else
				Fn.stopWalk("Throw")
				Fn.stopWalk("ThrowRearm")
			end
			Fn.updateStatusReadout(if enabled then "Auto Throw" else "Idle")
		end,
	})

	UI.controls.autoThrowWhenNightToggle = Tabs.farm:CreateToggle({
		Name = "Auto Throw When Night",
		CurrentValue = false,
		Flag = "AutoThrowWhenNight",
		Callback = function(enabled)
			State.autoThrowWhenNightEnabled = enabled
			if enabled and Fn.isNightActive() then
				if Fn.getThrowPhase() == "Idle" then
					Timers.lastAgainAt = 0
					Timers.lastThrowActiveAt = 0
					Timers.lastThrowStartAt = 0
					Timers.lastThrowCdAt = 0
					ThrowMeta.lastPhase = "Idle"
					resetThrowRearmState()
				end
				Fn.enforceAllowedEquippedBalut()
				Fn.updateStatusReadout("Auto Throw (Night)")
			elseif not enabled and not Fn.isThrowWorkActive() then
				resetThrowRearmState()
				Fn.stopWalk("Throw")
				Fn.stopWalk("ThrowRearm")
				Fn.updateStatusReadout("Idle")
			else
				Fn.enforceAllowedEquippedBalut()
				Fn.updateStatusReadout()
			end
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
				Timers.lastEquipAt = 0
				local curChar = LocalPlayer.Character
				local curHeld = curChar and curChar:FindFirstChildWhichIsA("Tool")
				if curHeld and Fn.isBalutTool(curHeld) and not Fn.isBalutToolAllowed(curHeld) then
					Fn.abortAimStance()
				end
				Fn.enforceAllowedEquippedBalut(curChar)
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
			Timers.lastEquipAt = 0
			local curChar = LocalPlayer.Character
			local curHeld = curChar and curChar:FindFirstChildWhichIsA("Tool")
			if not enabled and curHeld and Fn.isBalutTool(curHeld) and not Fn.isBalutToolAllowed(curHeld) then
				Fn.abortAimStance()
			end
			Fn.enforceAllowedEquippedBalut(curChar)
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
				Fn.triggerThrowGuiAction(false)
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
			else
				Fn.stopWalk("Bench")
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

	UI.controls.autoUpgradeRollToggle = Tabs.shop:CreateToggle({
		Name = "Auto Upgrade Roll Machine",
		CurrentValue = false,
		Flag = "AutoUpgradeFoodRoll",
		Callback = function(enabled)
			State.autoUpgradeRollEnabled = enabled
			if not enabled then
				Fn.stopWalk("Roll")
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
				Timers.nightVendorCheck = 0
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
				if selected ~= State.vendorMinRarity then
					State.vendorMinRarity = selected
					State.vendorNightDone = false
					State.vendorRetryAfter = 0
					State.vendorWaitCashTarget = math.huge
					table.clear(State.vendorFailCounts)
				end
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
				Fn.stopWalk("Santa")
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

	UI.controls.autoEventGamesToggle = Tabs.events:CreateToggle({
		Name = "Auto Event Games",
		CurrentValue = false,
		Flag = "AutoEventGames",
		Callback = function(enabled)
			State.autoEventGamesEnabled = enabled
			if not enabled then
				State.eventGamesBusy = false
				Fn.stopWalk("EventGame")
			else
				Timers.eventGameNextAt = 0
			end
		end,
	})

	Tabs.events:CreateSection("Santa Wish")

	UI.controls.autoSantaWishToggle = Tabs.events:CreateToggle({
		Name = "Auto Santa Wish",
		CurrentValue = false,
		Flag = "AutoSantaWish",
		Callback = function(enabled)
			State.autoSantaWishEnabled = enabled
			if not enabled then
				Fn.stopWalk("SantaWish")
			else
				State.santaWishNextTryAt = 0
				State.santaWishHandInDone = false
			end
		end,
	})

	UI.controls.santaWishSkipFavToggle = Tabs.events:CreateToggle({
		Name = "Skip Favorite Pets",
		CurrentValue = true,
		Flag = "SantaWishSkipFavorites",
		Callback = function(enabled)
			State.santaWishSkipFavorites = enabled
			State.santaWishNextTryAt = 0
		end,
	})

	UI.controls.santaWishAllowBaseToggle = Tabs.events:CreateToggle({
		Name = "Allow Base Pets",
		CurrentValue = false,
		Flag = "SantaWishAllowBase",
		Callback = function(enabled)
			State.santaWishAllowBase = enabled
			State.santaWishNextTryAt = 0
		end,
	})

	Tabs.events:CreateSection("Paskong Pinoy")

	UI.controls.autoSimbangGabiToggle = Tabs.events:CreateToggle({
		Name = "Auto Simbang Gabi",
		CurrentValue = false,
		Flag = "AutoSimbangGabi",
		Callback = function(enabled)
			State.autoSimbangGabiEnabled = enabled
			if enabled then
				Timers.simbangNextAt = 0
			end
		end,
	})

	UI.controls.autoAguinaldoToggle = Tabs.events:CreateToggle({
		Name = "Auto Aguinaldo",
		CurrentValue = false,
		Flag = "AutoAguinaldo",
		Callback = function(enabled)
			State.autoAguinaldoEnabled = enabled
			if enabled then
				State.aguinaldoNextAt = 0
			else
				Fn.stopWalk("Aguinaldo")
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

local function handleNightStateTransition()
	local isNight = Fn.isNightActive()
	if State.vendorLastNightState == isNight then
		return
	end
	State.vendorLastNightState = isNight
	_nightVendorCache.at = 0
	_nightVendorCache.missAt = 0
	if isNight then
		Fn.resetVendorSession("night_" .. tostring(math.floor(os.clock())))
		if State.autoThrowWhenNightEnabled and Fn.getThrowPhase() == "Idle" then
			Timers.lastAgainAt = 0
			Timers.lastThrowActiveAt = 0
			Timers.lastThrowStartAt = 0
			Timers.lastThrowCdAt = 0
			ThrowMeta.lastPhase = "Idle"
			resetThrowRearmState()
		end
	else
		if Fn.getVendorRemainingSeconds() <= 0 then
			State.vendorBusy = false
			Fn.resetVendorSession("")
			Fn.stopWalk("NightVendor")
		end
		if not Fn.isThrowWorkActive() then
			resetThrowRearmState()
			Fn.stopWalk("Throw")
			Fn.stopWalk("ThrowRearm")
		end
	end
	Fn.enforceAllowedEquippedBalut()
	if not isNight and not Fn.isThrowWorkActive() and State.currentAction == "Auto Throw (Night)" then
		Fn.updateStatusReadout("Idle")
	else
		Fn.updateStatusReadout()
	end
end

do
	syncGameData()
	State.vendorLastNightState = Fn.isNightActive()
	State.vendorLastRemaining = Fn.getVendorRemainingSeconds()

	local lastPollErrAt = 0
	task.spawn(function()
		while isAlive() do
			local okPoll, errPoll = pcall(function()
				if not (ThrowMeta.hookedThrowGui and ThrowMeta.hookedThrowGui.Parent and State.hookedThrowChoices and State.hookedThrowChoices.Parent) then
					Fn.ensureThrowGuiHooked()
				end
				if State.skipThrowEnabled or Fn.isThrowWorkActive() or State.autoPresentEnabled or State.autoBalutRainEnabled or State.autoSantaWishEnabled or State.autoAguinaldoEnabled or State.autoEventGamesEnabled or State.vendorBusy then
					Fn.skipEventCutscene()
				end
				if Fn.isThrowWorkActive() and not Fn.hasActivePriorityOverride() then
					local nowClk = os.clock()
					if nowClk - (ThrowMeta.lastAimPress or 0) >= 0.35 then
						local okBound, boundInfo = pcall(function()
							return ContextActionService:GetBoundActionInfo("ThrowFood")
						end)
						if okBound and typeof(boundInfo) == "table" and next(boundInfo) ~= nil then
							local character = LocalPlayer.Character
							local heldTool = character and character:FindFirstChildWhichIsA("Tool")
							if heldTool and Fn.isBalutTool(heldTool) and not Fn.isBalutToolAllowed(heldTool) then
								Fn.abortAimStance()
							else
								local okSel, selObj = pcall(function()
									if GuiService then
										return GuiService.SelectedObject
									end
									return nil
								end)
								local okFocus, focusedBox = pcall(function()
									if UserInputService then
										return UserInputService:GetFocusedTextBox()
									end
									return nil
								end)
								if VirtualInputManager and okSel and selObj == nil and okFocus and focusedBox == nil then
									ThrowMeta.lastAimPress = nowClk
									pcall(function()
										VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
										task.delay(0.02, function()
											pcall(function()
												VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
											end)
										end)
									end)
								end
							end
						end
					end
				end
				if State.skipThrowEnabled then
					Fn.accelerateActiveThrowTracks()
					Fn.triggerThrowGuiAction(State.vendorBusy)
					Fn.restoreIdleThrowCamera()
				else
					if Fn.isThrowWorkActive() or State.autoGoBackEnabled or State.vendorBusy then
						Fn.triggerThrowGuiAction(State.vendorBusy)
					end
					if State.sawThrowCamera then
						Fn.restoreIdleThrowCamera()
					end
				end
			end)
			if not okPoll and (os.clock() - lastPollErrAt) >= 5 then
				lastPollErrAt = os.clock()
				warn(errPoll)
			end
			local fastPoll = State.skipThrowEnabled or Fn.isThrowWorkActive() or State.vendorBusy or ThrowMeta.lastPhase ~= "Idle"
			task.wait(if fastPoll then 0.08 else 0.25)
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

	local boundBarObj = nil
	local boundX2Obj = nil
	local function bindPullUpValue(inst)
		if not isAlive() or not (inst and inst:IsA("ValueBase")) then
			return
		end
		local rawOn = typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "ON_PULL_UP_BAR_VALUE")
		local rawX2 = typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "X2_ACTIVE_VALUE")
		local onName = if typeof(rawOn) == "string" and rawOn ~= "" then rawOn else "OnPullUpBar"
		local x2Name = if typeof(rawX2) == "string" and rawX2 ~= "" then rawX2 else "PullUpBarX2Active"
		if inst.Name == onName and inst ~= boundBarObj then
			boundBarObj = inst
			OnPullUpBar = inst
			trackConnection(inst.Changed, function()
				if not isAlive() then
					return
				end
				if Fn.isOnPullUpBar() then
					Fn.stopWalk("Bench")
					local buyBlocking = Fn.isBuyBalutsWorkActive() and (State.fullAfkEnabled or Fn.getRollStationPosition() ~= nil)
					local throwBlocking = Fn.isThrowWorkActive() and (State.fullAfkEnabled or Fn.pickBestBalutTool() ~= nil)
					if Fn.isBenchWorkActive() and not Fn.hasActivePriorityOverride() and not buyBlocking and not throwBlocking then
						Fn.tryClickX2()
					end
				end
			end)
		elseif inst.Name == x2Name and inst ~= boundX2Obj then
			boundX2Obj = inst
			PullUpBarX2Active = inst
			trackConnection(inst.Changed, function()
				if not isAlive() or Fn.isPullUpBarX2Active() then
					return
				end
				local buyBlocking = Fn.isBuyBalutsWorkActive() and (State.fullAfkEnabled or Fn.getRollStationPosition() ~= nil)
				local throwBlocking = Fn.isThrowWorkActive() and (State.fullAfkEnabled or Fn.pickBestBalutTool() ~= nil)
				if Fn.isBenchWorkActive() and not Fn.hasActivePriorityOverride() and not buyBlocking and not throwBlocking then
					Fn.tryClickX2()
				end
			end)
		end
	end
	bindPullUpValue(OnPullUpBar)
	bindPullUpValue(PullUpBarX2Active)
	if PlayerData then
		local rawOn = typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "ON_PULL_UP_BAR_VALUE")
		local rawX2 = typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "X2_ACTIVE_VALUE")
		bindPullUpValue(PlayerData:FindFirstChild(if typeof(rawOn) == "string" and rawOn ~= "" then rawOn else "OnPullUpBar"))
		bindPullUpValue(PlayerData:FindFirstChild(if typeof(rawX2) == "string" and rawX2 ~= "" then rawX2 else "PullUpBarX2Active"))
		trackConnection(PlayerData.ChildAdded, bindPullUpValue)
	end

	trackConnection(Workspace:GetAttributeChangedSignal("IsNight"), handleNightStateTransition)

	if LocalPlayer.Character then
		Fn.bindCharacterWatchers(LocalPlayer.Character)
	end

	trackConnection(LocalPlayer.CharacterAdded, function(newChar)
		if not isAlive() then
			return
		end
		table.clear(Cache)
		Fn.clearNav()
		Fn.bindCharacterWatchers(newChar)
		task.wait(0.4)
		if not isAlive() or LocalPlayer.Character ~= newChar then
			return
		end
		Timers.lastAgainAt = 0
		Timers.lastThrowActiveAt = 0
		Timers.lastThrowStartAt = 0
		Timers.lastThrowCdAt = 0
		ThrowMeta.lastPhase = "Idle"
		resetThrowRearmState()
	end)

	task.defer(function()
		pcall(function()
			Rayfield:LoadConfiguration()
		end)
		if State.fullAfkEnabled then
			State.antiAfkEnabled = true
			pcall(function()
				if UI.controls.antiAfkToggle and typeof(UI.controls.antiAfkToggle.Set) == "function" then
					UI.controls.antiAfkToggle:Set(true)
				end
			end)
		end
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
		local raw = if phase == "Bench"
			then tonumber(State.afkBenchSeconds)
			elseif phase == "Buy" then tonumber(State.afkBuySeconds)
			else tonumber(State.afkThrowSeconds)
		local fallback = if phase == "Bench" then 45 elseif phase == "Buy" then 20 else 30
		return math.max(1, if isFiniteNumber(raw) then raw else fallback)
	end

	while isAlive() do
		if State.fullAfkEnabled then
			Fn.claimAfkPlaytimeRewards()

			if Fn.hasActivePriorityOverride() then
				State.afkPhase = "Paused"
				State.afkPhaseEnd = 0
				task.wait(0.4)
				continue
			end

			local currentPhase = sequence[phaseIdx]
			local nightThrowMode = Fn.isNightThrowOverrideActive()
			if nightThrowMode and Fn.pickBestBalutTool() ~= nil then
				phaseIdx = 3
				currentPhase = "Throw"
			elseif currentPhase == "Throw" and Fn.pickBestBalutTool() == nil then
				phaseIdx = (phaseIdx % #sequence) + 1
				continue
			end

			local holdNightThrow = nightThrowMode and currentPhase == "Throw"
			local phaseDur = getPhaseDuration(currentPhase)
			local phaseStart = os.clock()
			State.afkPhase = currentPhase
			State.afkPhaseEnd = if holdNightThrow then 0 else (phaseStart + phaseDur)
			Fn.updateStatusReadout(if holdNightThrow then "Full AFK: Night Throw" else ("Full AFK: " .. currentPhase))

			local interrupted = false
			while isAlive() and State.fullAfkEnabled do
				Fn.claimAfkPlaytimeRewards()
				if Fn.hasActivePriorityOverride() then
					interrupted = true
					break
				end
				local nightNow = Fn.isNightThrowOverrideActive()
				if currentPhase == "Bench" and nightNow and Fn.pickBestBalutTool() ~= nil then
					interrupted = true
					break
				end
				if currentPhase == "Throw" then
					if Fn.pickBestBalutTool() == nil then
						if Fn.getThrowPhase() == "Idle" then
							break
						end
					elseif nightNow then
						State.afkPhaseEnd = 0
						holdNightThrow = true
						task.wait(0.35)
						continue
					elseif holdNightThrow then
						break
					end
				end
				if (os.clock() - phaseStart) >= phaseDur then
					break
				end
				task.wait(0.35)
			end

			if isAlive() and State.fullAfkEnabled then
				if interrupted then
					State.afkPhase = "Paused"
					State.afkPhaseEnd = 0
					continue
				end
				if currentPhase == "Throw" and Fn.getThrowPhase() ~= "Idle" then
					local waitUntil = os.clock() + 3.5
					while isAlive() and State.fullAfkEnabled and Fn.getThrowPhase() ~= "Idle" and os.clock() < waitUntil do
						task.wait(0.2)
					end
				end
				phaseIdx = (phaseIdx % #sequence) + 1
			end
		else
			phaseIdx = 1
			State.afkPhase = "Idle"
			State.afkPhaseEnd = 0
			task.wait(0.4)
		end
	end
end)

task.spawn(function()
	while isAlive() do
		if State.antiAfkEnabled then
			Fn.pingServerActive()
		end
		if State.autoEquipPetsEnabled and not State.santaWishBusy and (os.clock() - Timers.equipBest >= 30) then
			Timers.equipBest = os.clock()
			Fn.fireEquipBestPets()
		end
		if Fn.isBenchWorkActive() then
			local buyBlocking = Fn.isBuyBalutsWorkActive() and (State.fullAfkEnabled or Fn.getRollStationPosition() ~= nil)
			local throwBlocking = Fn.isThrowWorkActive() and (State.fullAfkEnabled or Fn.pickBestBalutTool() ~= nil)
			local prioBlocking = Fn.hasActivePriorityOverride()
			if Fn.isOnBench() then
				Fn.stopWalk("Bench")
				if not prioBlocking and not buyBlocking and not throwBlocking then
					Fn.ensureButtonHooked()
					Fn.tryClickX2()
				end
			elseif not prioBlocking then
				if not buyBlocking and not throwBlocking then
					local benchPos = Fn.getBenchTargetPosition()
					if benchPos then
						local benchStop = math.max(2, math.min(4, Fn.getBenchTriggerRadius() - 2.0))
						Fn.updateStatusReadout(if State.fullAfkEnabled then "Full AFK: Bench" else "Auto Bench")
						Fn.stepWalkTo(benchPos, benchStop, "Bench", 50)
					else
						Fn.stopWalk("Bench")
					end
				else
					Fn.stopWalk("Bench")
				end
			else
				Fn.stopWalk("Bench")
			end
		else
			Fn.stopWalk("Bench")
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
			resetThrowRearmState()
			Fn.stopWalk("Throw")
			Fn.stopWalk("ThrowRearm")
			task.wait(0.2)
			continue
		end

		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local isWalkingStep = false
		local throwPhase = Fn.getThrowPhase()

		if Fn.isThrowWorkActive() and humanoid and root and humanoid.Health > 0 then
			if throwPhase == "Idle" then
				ThrowMeta.lastPhase = "Idle"
				ThrowMeta.nonIdleSince = 0
				if Fn.isThrowPadHijacked() then
					resetThrowRearmState()
					Fn.stopWalk("Throw")
					Fn.stopWalk("ThrowRearm")
					Fn.updateStatusReadout("Throw Pad Locked (Event)")
					task.wait(0.25)
					continue
				end
				Fn.enforceAllowedEquippedBalut(character)
				local balutTool, balutInfo = Fn.pickBestBalutTool()
				local pad = Fn.getThrowPad()

				if not balutTool then
					Fn.stopWalk("Throw")
					if pad and Fn.isOnPad(pad, root.Position) then
						local now = os.clock()
						if not State.rearmingThrowPad then
							State.rearmingThrowPad = true
							Timers.rearmStartedAt = now
						elseif (now - Timers.rearmStartedAt) >= 2.0 then
							State.rearmDirIndex = (State.rearmDirIndex + 1) % 3
							Timers.rearmStartedAt = now
						end
						isWalkingStep = true
						Fn.updateStatusReadout("Waiting for Balut")
						Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad, character), 2.8, "ThrowRearm", 75)
					else
						resetThrowRearmState()
						Fn.stopWalk("ThrowRearm")
						Fn.updateStatusReadout("Waiting for Balut")
					end
				elseif Fn.isOnBench() then
					resetThrowRearmState()
					Fn.stopWalk("Throw")
					Fn.stopWalk("ThrowRearm")
					Fn.exitBenchAndStepOff("Throw", pad and pad.Position or nil, function()
						return Fn.isThrowWorkActive() and not Fn.hasActivePriorityOverride()
					end)
				elseif not pad then
					resetThrowRearmState()
					Fn.stopWalk("Throw")
					Fn.stopWalk("ThrowRearm")
				else
					local now = os.clock()
					if balutTool.Parent ~= character and (now - Timers.lastEquipAt) >= 0.16 then
						Timers.lastEquipAt = now
						Fn.updateStatusReadout("Equipping " .. tostring(balutInfo.name))
						pcall(function()
							humanoid:EquipTool(balutTool)
						end)
					end

					local onPad = Fn.isOnPad(pad, root.Position)
					local padY = if math.abs(root.Position.Y - pad.Position.Y) <= 6 then root.Position.Y else (pad.Position.Y + pad.Size.Y * 0.5 + 2)
					local padTarget = Vector3.new(pad.Position.X, padY, pad.Position.Z)

					local padFlatDist = (Vector3.new(root.Position.X - pad.Position.X, 0, root.Position.Z - pad.Position.Z)).Magnitude
					local padClear = math.max(pad.Size.X, pad.Size.Z) * 0.5 + 6

					if not onPad then
						Timers.onPadIdleSince = 0
						if ThrowMeta.rearmPhase == "exiting" then
							ThrowMeta.rearmPhase = "pause"
							ThrowMeta.rearmExitUntil = now + (if State.skipThrowEnabled then 0.1 else 0.18)
							ThrowMeta.rearmAttempts = 0
							State.rearmingThrowPad = true
							Fn.stopWalk("Throw")
							Fn.stopWalk("ThrowRearm")
							isWalkingStep = true
						elseif ThrowMeta.rearmPhase == "pause" then
							if now < ThrowMeta.rearmExitUntil then
								Fn.stopWalk("Throw")
								Fn.stopWalk("ThrowRearm")
								isWalkingStep = true
							elseif balutTool.Parent ~= character and padFlatDist <= padClear then
								resetThrowRearmState()
								Fn.stopWalk("Throw")
								Fn.stopWalk("ThrowRearm")
							else
								resetThrowRearmState()
								isWalkingStep = true
								Fn.updateStatusReadout("Walking to Pad")
								Fn.stepWalkTo(padTarget, 2.0, "Throw", 70)
							end
						elseif balutTool.Parent ~= character and padFlatDist <= padClear then
							resetThrowRearmState()
							Fn.stopWalk("Throw")
							Fn.stopWalk("ThrowRearm")
						else
							resetThrowRearmState()
							Fn.stopWalk("ThrowRearm")
							isWalkingStep = true
							Fn.updateStatusReadout("Walking to Pad")
							Fn.stepWalkTo(padTarget, 2.0, "Throw", 70)
						end
					else
						Fn.stopWalk("Throw")
						if humanoid.Sit then
							pcall(function()
								humanoid.Sit = false
							end)
							if (now - ThrowMeta.lastSitJumpAt) >= 0.75 then
								ThrowMeta.lastSitJumpAt = now
								humanoid.Jump = true
							end
							Timers.onPadIdleSince = now
						end
						if ThrowMeta.rearmPhase == "pause" then
							resetThrowRearmState()
							Timers.onPadIdleSince = now
						end
						if Timers.onPadIdleSince == 0 then
							Timers.onPadIdleSince = now
						end
						local rawMinInt = typeof(Mod.ThrowConfig) == "table" and safeGet(Mod.ThrowConfig, "MIN_THROW_INTERVAL")
						local minThrowInterval = if isFiniteNumber(rawMinInt) and rawMinInt > 0 then rawMinInt else 3
						local rearmDelay = if State.skipThrowEnabled then 0.75 else 1.35
						local canRearm = balutTool.Parent == character
							and not humanoid.Sit
							and (now - Timers.onPadIdleSince) >= rearmDelay
							and (now - Timers.lastAgainAt) >= rearmDelay
							and (now - Timers.lastThrowActiveAt) >= rearmDelay
							and (Timers.lastThrowStartAt == 0 or (now - Timers.lastThrowStartAt) >= minThrowInterval)

						if ThrowMeta.rearmPhase == "exiting" then
							if (now - Timers.rearmStartedAt) >= 2.0 then
								ThrowMeta.rearmAttempts += 1
								State.rearmDirIndex = (State.rearmDirIndex + 1) % 3
								if ThrowMeta.rearmAttempts >= 3 then
									resetThrowRearmState()
									Timers.onPadIdleSince = now
									Fn.stopWalk("ThrowRearm")
								else
									Timers.rearmStartedAt = now
									isWalkingStep = true
									Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad, character), 2.8, "ThrowRearm", 75)
								end
							else
								isWalkingStep = true
								Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad, character), 2.8, "ThrowRearm", 75)
							end
						elseif canRearm then
							ThrowMeta.rearmPhase = "exiting"
							ThrowMeta.rearmAttempts = 0
							State.rearmingThrowPad = true
							Timers.rearmStartedAt = now
							isWalkingStep = true
							Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad, character), 1.5, "ThrowRearm", 75)
						else
							Fn.stopWalk("ThrowRearm")
							Fn.updateStatusReadout(if State.fullAfkEnabled then (if Fn.isNightThrowOverrideActive() then "Full AFK: Night Throw" else "Full AFK: Throw") elseif Fn.isNightThrowOverrideActive() and not State.autoThrowEnabled then "Auto Throw (Night)" else "Auto Throw")
						end
					end
				end
			else
				local nowClk = os.clock()
				if ThrowMeta.lastPhase == "Idle" then
					Timers.lastThrowStartAt = nowClk
					ThrowMeta.nonIdleSince = nowClk
				elseif (ThrowMeta.lastPhase == "Reveal" or ThrowMeta.lastPhase == "Revealing") and throwPhase ~= "Reveal" and throwPhase ~= "Revealing" then
					Timers.lastThrowStartAt = nowClk
					ThrowMeta.nonIdleSince = nowClk
				elseif ThrowMeta.nonIdleSince == 0 then
					ThrowMeta.nonIdleSince = nowClk
				end
				local rawMaxSeq = typeof(Mod.ThrowConfig) == "table" and safeGet(Mod.ThrowConfig, "MAX_SEQUENCE_TIME")
				local maxSeqTime = if isFiniteNumber(rawMaxSeq) and rawMaxSeq > 0 then math.max(15, rawMaxSeq) else 60
				if (nowClk - ThrowMeta.nonIdleSince) >= maxSeqTime and (nowClk - (Timers.lastAgainAt or 0)) >= 1.5 then
					Fn.forceRecoverStuckThrow(throwPhase)
					Fn.updateStatusReadout("Recovered Stuck Throw")
				else
					ThrowMeta.lastPhase = throwPhase
					Timers.lastThrowActiveAt = nowClk
					resetThrowRearmState()
					State.sawThrowCamera = true
					Fn.stopWalk("Throw")
					Fn.stopWalk("ThrowRearm")
					if State.skipThrowEnabled then
						Fn.accelerateActiveThrowTracks()
					end
					Fn.triggerThrowGuiAction(false)
					Fn.updateStatusReadout("Throwing (" .. tostring(throwPhase) .. ")")
				end
			end
		else
			ThrowMeta.lastPhase = throwPhase
			ThrowMeta.nonIdleSince = 0
			resetThrowRearmState()
			Fn.stopWalk("Throw")
			Fn.stopWalk("ThrowRearm")
			if throwPhase ~= "Idle" and State.skipThrowEnabled then
				Fn.accelerateActiveThrowTracks()
				Fn.triggerThrowGuiAction(false)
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

		local allowBuy = Fn.isBuyBalutsWorkActive() and (if State.fullAfkEnabled then not Fn.isThrowWorkActive() else (not Fn.isThrowWorkActive() or Fn.pickBestBalutTool() == nil))
		local upKey = nil
		if State.autoUpgradeRollEnabled and (not State.fullAfkEnabled or State.afkPhase == "Buy") and os.clock() >= Timers.upgradeRoll then
			upKey = Fn.getAvailableRollUpgrade()
		end
		local allowUpgrade = upKey ~= nil and (allowBuy or (not Fn.isThrowWorkActive() and not Fn.isBenchWorkActive()))
		if allowBuy or allowUpgrade then
			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local stationPos = Fn.getRollStationPosition()

			if not (humanoid and root and humanoid.Health > 0 and stationPos) then
				Fn.stopWalk("Roll")
				task.wait(0.35)
			elseif Fn.isOnBench() then
				Fn.exitBenchAndStepOff("Roll", stationPos, function()
					return not Fn.hasActivePriorityOverride() and (Fn.isBuyBalutsWorkActive() or State.autoUpgradeRollEnabled)
				end)
				task.wait(0.12)
			else
				local rawMaxDist = typeof(Mod.FoodRollConfig) == "table" and safeGet(Mod.FoodRollConfig, "MAX_DISTANCE")
				local rawBuyDist = typeof(Mod.FoodRollConfig) == "table" and safeGet(Mod.FoodRollConfig, "BUY_PROMPT_DISTANCE")
				local maxDist = if typeof(rawMaxDist) == "number" and rawMaxDist > 0 then rawMaxDist else 45
				local buyDist = if typeof(rawBuyDist) == "number" and rawBuyDist > 0 then rawBuyDist else Data.ROLL_STATION_RANGE
				local stationRange = math.min(maxDist, buyDist, Data.ROLL_STATION_RANGE)
				local walkStopRange = math.max(2, math.min(3, stationRange - 1.5))
				local flatDist = (Vector3.new(root.Position.X - stationPos.X, 0, root.Position.Z - stationPos.Z)).Magnitude
				if flatDist > stationRange or math.abs(root.Position.Y - stationPos.Y) > 8.0 then
					Fn.updateStatusReadout(if allowBuy then "Walking to Buy" else "Walking to Upgrade")
					Fn.stepWalkTo(stationPos, walkStopRange, "Roll", 55)
					task.wait(0.18)
				else
					Fn.stopWalk("Roll")
					if upKey and os.clock() >= Timers.upgradeRoll then
						Timers.upgradeRoll = os.clock() + 1.2
						Fn.updateStatusReadout("Upgrading " .. tostring(upKey))
						local upOk, upRes = false, nil
						if Mod.UpgradeFoodRoll then
							upOk, upRes = pcall(function()
								return Mod.UpgradeFoodRoll:InvokeServer(upKey)
							end)
						else
							upOk, upRes = Fn.invokeRemoteByName(Fn.getRemoteName("Food", "Upgrade", "UpgradeFoodRoll"), upKey)
						end
						if not upOk or upRes == false then
							Timers.upgradeRoll = os.clock() + 5.2
						end
						task.wait(0.12)
						if not isAlive() or Fn.hasActivePriorityOverride() then
							continue
						end
					end
					if not allowBuy or not Fn.isBuyBalutsWorkActive() then
						task.wait(0.25)
						continue
					end
					Fn.updateStatusReadout(if State.fullAfkEnabled then "Full AFK: Buy" else "Auto Buy Baluts")

					local ok, rollResult = false, nil
					if Mod.RollFood then
						ok, rollResult = pcall(function()
							return Mod.RollFood:InvokeServer()
						end)
					else
						ok, rollResult = Fn.invokeRemoteByName(Fn.getRemoteName("Food", "Roll", "RollFood"))
					end

					if not isAlive() or not Fn.isBuyBalutsWorkActive() or Fn.hasActivePriorityOverride() then
						continue
					end

					if ok and typeof(rollResult) == "table" and typeof(rollResult.Results) == "table" then
						local rawMaxSlots = typeof(Mod.FoodRollConfig) == "table" and safeGet(Mod.FoodRollConfig, "MAX_SLOTS")
						local maxSlots = math.max(if isFiniteNumber(rawMaxSlots) and rawMaxSlots > 0 then math.floor(rawMaxSlots) else 6, #rollResult.Results)
						local buyCandidates = {}
						for slotIndex = 1, maxSlots do
							local slotResult = rollResult.Results[slotIndex]
							if typeof(slotResult) == "table" and not slotResult.Owned and typeof(slotResult.Name) == "string" then
								local food = Fn.lookupFoodInfo(slotResult.Name)
								local target = if typeof(food) == "table" then food else slotResult
								if Fn.shouldBuyRolledFood(target, slotResult) then
									local rawPrice = safeGet(target, "Price") or safeGet(slotResult, "Price")
									local price = Fn.getDiscountedBalutPrice(if isFiniteNumber(rawPrice) then rawPrice else 0)
									if isFiniteNumber(price) and price > 0 then
										local rawRarity = safeGet(target, "Rarity")
											or safeGet(target, "Tier")
											or safeGet(target, "FoodRarity")
											or safeGet(slotResult, "Rarity")
											or safeGet(slotResult, "Tier")
										local rarity = resolveRarityLabel(rawRarity, false)
										local rank = if rarity then Fn.getBalutRarityRank(rarity) else 1
										table.insert(buyCandidates, {
											slotIndex = slotIndex,
											rank = rank,
											price = price,
										})
									end
								end
							end
						end
						table.sort(buyCandidates, function(a, b)
							if a.rank ~= b.rank then
								return a.rank > b.rank
							end
							if a.price ~= b.price then
								return a.price > b.price
							end
							return a.slotIndex < b.slotIndex
						end)
						for _, candidate in ipairs(buyCandidates) do
							if not isAlive() or not Fn.isBuyBalutsWorkActive() or Fn.hasActivePriorityOverride() then
								break
							end
							if Fn.getCash() >= candidate.price then
								if Mod.BuyRolledFood then
									local buyOk, buyErr = pcall(function()
										return Mod.BuyRolledFood:InvokeServer(candidate.slotIndex)
									end)
									if not buyOk then
										warn("BuyRolledFood: " .. tostring(buyErr))
									end
								else
									local buyOk, buyErr = Fn.invokeRemoteByName(Fn.getRemoteName("Food", "Buy", "BuyRolledFood"), candidate.slotIndex)
									if not buyOk then
										warn("BuyRolledFood: " .. tostring(buyErr))
									end
								end
								task.wait(0.08)
							end
						end

						local rawPause = typeof(Mod.FoodRollConfig) == "table" and safeGet(Mod.FoodRollConfig, "AUTO_ROLL_PAUSE")
						local rollPause = if isFiniteNumber(rawPause) then rawPause else 0.75
						task.wait(math.clamp(rollPause * 0.4, 0.22, 5.0))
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
		Fn.setupVendorListeners()
		handleNightStateTransition()

		if State.autoNightVendorEnabled and Fn.isVendorWindowOpen() and not State.christmasBusy and not State.santaWishBusy and not State.aguinaldoBusy and not State.eventGamesBusy and not Fn.isUlanActive() then
			if State.vendorNightDone then
				State.vendorBusy = false
				Fn.stopWalk("NightVendor")
				task.wait(1.0)
				continue
			end

			local now = os.clock()
			local currentCash = Fn.getCash()
			if now < State.vendorRetryAfter and (State.vendorWaitCashTarget == math.huge or currentCash < State.vendorWaitCashTarget) then
				State.vendorBusy = false
				Fn.stopWalk("NightVendor")
				task.wait(0.45)
				continue
			end

			local vendorRoot = Fn.findNightVendorRoot()
			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")

			if vendorRoot and root and humanoid and humanoid.Health > 0 then
				State.vendorBusy = true
				Fn.updateStatusReadout("Night Vendor")

				local throwPhase = Fn.getThrowPhase()
				if throwPhase ~= "Idle" then
					Fn.stopWalk("NightVendor")
					Fn.abortAimStance()
					Fn.triggerThrowGuiAction(true)
					task.wait(0.18)
					continue
				end

				if Fn.isOnBench() then
					Fn.exitBenchAndStepOff("NightVendor", vendorRoot.Position, function()
						return State.autoNightVendorEnabled
							and Fn.isVendorWindowOpen()
							and not State.christmasBusy
							and not State.santaWishBusy
							and not State.aguinaldoBusy
							and not State.eventGamesBusy
							and not Fn.isUlanActive()
							and not State.vendorNightDone
					end)
					task.wait(0.12)
					continue
				end

				local rawCfgDist = typeof(Mod.NightMarketConfig) == "table" and safeGet(Mod.NightMarketConfig, "BUY_DISTANCE")
				local cfgDist = if isFiniteNumber(rawCfgDist) and rawCfgDist > 0 then rawCfgDist else 45
				local buyDist = if cfgDist > 12 then cfgDist - 8 else math.max(0.5, cfgDist * 0.65)
				local maxBuyDist = if cfgDist > 2 then math.min(buyDist + 4, cfgDist - 1) else cfgDist
				local flatDist = (Vector3.new(root.Position.X - vendorRoot.Position.X, 0, root.Position.Z - vendorRoot.Position.Z)).Magnitude
				if flatDist > buyDist or math.abs(root.Position.Y - vendorRoot.Position.Y) > 8.0 then
					Fn.stepWalkTo(vendorRoot.Position, buyDist, "NightVendor", 80)
					task.wait(0.16)
					continue
				end

				Fn.stopWalk("NightVendor")

				if now - Timers.nightVendorCheck >= 1.1 then
					Timers.nightVendorCheck = now
					local sessionGen = State.vendorSessionGen
					local infoOk, vendorInfo = Fn.invokeRemoteByName("VendorInfo")
					if sessionGen ~= State.vendorSessionGen then
						continue
					end

					if infoOk and typeof(vendorInfo) == "table" then
						if vendorInfo.Active == false then
							State.vendorInactiveHits = (State.vendorInactiveHits or 0) + 1
							if State.vendorInactiveHits >= 3 then
								State.vendorNightDone = true
							else
								State.vendorRetryAfter = os.clock() + 5.0
							end
							State.vendorBusy = false
							Fn.stopWalk("NightVendor")
							continue
						end
						State.vendorInactiveHits = 0

						local restockKey = extractVendorRestockKey(vendorInfo)
						if restockKey ~= "" and restockKey ~= State.vendorRestockKey then
							if State.vendorRestockKey ~= "" then
								table.clear(State.vendorPurchasedCounts)
								table.clear(State.vendorInitialStock)
								table.clear(State.vendorSoldOutItems)
								table.clear(State.vendorFailCounts)
								State.vendorRetryAfter = 0
								State.vendorWaitCashTarget = math.huge
							end
							State.vendorRestockKey = restockKey
						end

						if vendorInfo.Active and typeof(vendorInfo.Items) == "table" then
							local candidates = {}
							local unboughtMatchingRemaining = 0
							local unaffordableMatching = 0
							local failedMatching = 0
							local minUnaffordablePrice = math.huge
							local boughtAny = false
							local aborted = false
							local outOfRange = false

							local function inspectEntry(k, entry)
								local parsed = extractVendorEntryData(k, entry)
								if not parsed then
									return
								end
								if parsed.hasStock and parsed.avail > 0 then
									State.vendorSoldOutItems[parsed.name] = nil
									State.vendorSoldOutItems[parsed.itemKey] = nil
								end
								if not Fn.shouldBuyVendorFood(parsed.food, parsed.name) then
									return
								end
								if (State.vendorFailCounts[parsed.itemKey] or 0) >= 2 then
									if parsed.avail > 0 then
										failedMatching += 1
									end
									return
								end
								if parsed.avail <= 0 then
									State.vendorSoldOutItems[parsed.name] = true
									State.vendorSoldOutItems[parsed.itemKey] = true
									return
								end
								table.insert(candidates, parsed)
							end

							for k, entry in pairs(vendorInfo.Items) do
								inspectEntry(k, entry)
							end

							table.sort(candidates, function(a, b)
								if a.rank ~= b.rank then
									return a.rank > b.rank
								end
								if a.price ~= b.price then
									return a.price > b.price
								end
								return a.name < b.name
							end)

							for _, item in ipairs(candidates) do
								if sessionGen ~= State.vendorSessionGen or not isAlive() or not State.autoNightVendorEnabled or not Fn.isVendorWindowOpen() or State.christmasBusy or State.santaWishBusy or State.aguinaldoBusy or State.eventGamesBusy or Fn.isUlanActive() or State.vendorNightDone then
									aborted = true
									break
								end

								local curRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
								local curFlatDist = if curRoot and vendorRoot.Parent then (Vector3.new(curRoot.Position.X - vendorRoot.Position.X, 0, curRoot.Position.Z - vendorRoot.Position.Z)).Magnitude else math.huge
								if not curRoot or not vendorRoot.Parent or curFlatDist > (buyDist + 4) or math.abs(curRoot.Position.Y - vendorRoot.Position.Y) > 8.0 then
									outOfRange = true
									unboughtMatchingRemaining += 1
									break
								end

								if State.vendorSoldOutItems[item.name] or State.vendorSoldOutItems[item.itemKey] then
									continue
								end

								local left = item.avail
								local attempts = 0
								local maxAttempts = math.min(left, if item.hasStock then 25 else 10)
								while attempts < maxAttempts and left > 0 do
									if sessionGen ~= State.vendorSessionGen or not isAlive() or not State.autoNightVendorEnabled or not Fn.isVendorWindowOpen() or State.christmasBusy or State.santaWishBusy or State.aguinaldoBusy or State.eventGamesBusy or Fn.isUlanActive() or State.vendorNightDone then
										aborted = true
										break
									end
									local stepRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
									local stepDist = if stepRoot and vendorRoot.Parent then (Vector3.new(stepRoot.Position.X - vendorRoot.Position.X, 0, stepRoot.Position.Z - vendorRoot.Position.Z)).Magnitude else math.huge
									if not stepRoot or not vendorRoot.Parent or stepDist > maxBuyDist or math.abs(stepRoot.Position.Y - vendorRoot.Position.Y) > 8.0 then
										outOfRange = true
										unboughtMatchingRemaining += 1
										break
									end

									local cashBefore = Fn.getCash()
									if cashBefore < item.price then
										unaffordableMatching += 1
										if item.price < minUnaffordablePrice then
											minUnaffordablePrice = item.price
										end
										break
									end

									local buyOk, buyRes, buyMsg = Fn.invokeRemoteByName("VendorBuy", item.name)
									task.wait(0.1)
									if sessionGen ~= State.vendorSessionGen then
										aborted = true
										break
									end
									local cashAfter = Fn.getCash()
									local outcome, newStock = interpretVendorBuyResponse(buyOk, buyRes, buyMsg, item.name, left, cashBefore, cashAfter)

									if outcome == "inactive" then
										State.vendorNightDone = true
										State.vendorBusy = false
										Fn.stopWalk("NightVendor")
										break
									elseif outcome == "ok" then
										boughtAny = true
										attempts += 1
										left = if typeof(newStock) == "number" then math.max(0, math.floor(newStock)) else (left - 1)
										State.vendorPurchasedCounts[item.itemKey] = (State.vendorPurchasedCounts[item.itemKey] or 0) + 1
										State.vendorFailCounts[item.itemKey] = 0
										if (typeof(newStock) == "number" or item.hasStock) and left <= 0 then
											State.vendorSoldOutItems[item.name] = true
											State.vendorSoldOutItems[item.itemKey] = true
										end
									elseif outcome == "sold_out" then
										State.vendorSoldOutItems[item.name] = true
										State.vendorSoldOutItems[item.itemKey] = true
										left = 0
										break
									elseif outcome == "no_cash" then
										unaffordableMatching += 1
										if item.price < minUnaffordablePrice then
											minUnaffordablePrice = item.price
										end
										break
									else
										State.vendorFailCounts[item.itemKey] = (State.vendorFailCounts[item.itemKey] or 0) + 1
										if (State.vendorFailCounts[item.itemKey] or 0) < 2 then
											unboughtMatchingRemaining += 1
										end
										break
									end
								end
								if State.vendorNightDone or outOfRange or aborted then
									break
								end
							end

							if State.vendorNightDone then
								State.vendorBusy = false
								Fn.stopWalk("NightVendor")
							elseif aborted then
								State.vendorRetryAfter = 0
								State.vendorBusy = false
								Fn.stopWalk("NightVendor")
							elseif outOfRange then
								State.vendorRetryAfter = 0
								State.vendorWaitCashTarget = math.huge
								Timers.nightVendorCheck = 0
								State.vendorBusy = true
							elseif boughtAny then
								State.vendorRetryAfter = 0
								State.vendorWaitCashTarget = math.huge
								Timers.nightVendorCheck = os.clock() - 0.65
								State.vendorBusy = true
							elseif unboughtMatchingRemaining == 0 and unaffordableMatching == 0 then
								if failedMatching > 0 then
									State.vendorWaitCashTarget = math.huge
									State.vendorRetryAfter = os.clock() + 30.0
								else
									State.vendorNightDone = true
									State.vendorWaitCashTarget = math.huge
								end
								State.vendorBusy = false
								Fn.stopWalk("NightVendor")
							elseif unaffordableMatching > 0 and unboughtMatchingRemaining == 0 then
								State.vendorWaitCashTarget = minUnaffordablePrice
								State.vendorRetryAfter = os.clock() + 30.0
								State.vendorBusy = false
								Fn.stopWalk("NightVendor")
							else
								State.vendorWaitCashTarget = math.huge
								State.vendorRetryAfter = os.clock() + 2.5
								State.vendorBusy = false
								Fn.stopWalk("NightVendor")
							end
						else
							State.vendorRetryAfter = os.clock() + 2.5
							State.vendorBusy = false
							Fn.stopWalk("NightVendor")
						end
					else
						State.vendorRetryAfter = os.clock() + 2.0
						State.vendorBusy = false
						Fn.stopWalk("NightVendor")
					end
				end
			else
				State.vendorBusy = false
				Fn.stopWalk("NightVendor")
			end
		else
			State.vendorBusy = false
			Fn.stopWalk("NightVendor")
		end

		task.wait(0.35)
	end
end)

task.spawn(function()
	while isAlive() do
		local active = false
		if State.autoBalutRainEnabled then
			active = isUlanEventRunning()
			pcall(Fn.catchUlanDrops)
		end
		task.wait(if active then 0.15 else 0.4)
	end
end)

task.spawn(function()
	while isAlive() do
		local active = false
		if State.autoSantaWishEnabled and not State.christmasBusy then
			local ev = Fn.getSantaWishEvent()
			if ev then
				active = true
				pcall(Fn.runSantaWishStep)
			end
		end
		task.wait(if active then 0.4 else 0.75)
	end
end)

task.spawn(function()
	while isAlive() do
		if State.autoDailyRewardsEnabled then
			pcall(Fn.runDailyRewardsCheck)
		end
		if State.autoSimbangGabiEnabled then
			pcall(Fn.runSimbangGabiCheck)
		end
		if State.autoOfflineEarningsEnabled and not State.offlineEarningsDone then
			pcall(Fn.runOfflineEarningsCheck)
		end
		task.wait(1.0)
	end
end)

task.spawn(function()
	while isAlive() do
		local ready = false
		if State.autoAguinaldoEnabled then
			ready = Fn.isAguinaldoReady()
			if ready then
				pcall(Fn.runAguinaldoStep)
			end
		end
		task.wait(if ready then 0.4 else 0.75)
	end
end)

task.spawn(function()
	while isAlive() do
		local active = false
		if State.autoEventGamesEnabled then
			local ok, res = pcall(Fn.runEventGamesStep)
			active = ok and res == true
		end
		task.wait(if active then 0.15 else 0.6)
	end
end)

return {
	loaded = true,
}