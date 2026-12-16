local synLib = (_G).syn
local getIdentity = getthreadidentity or (synLib and synLib.get_thread_identity)
local setIdentity = setthreadidentity or (synLib and synLib.set_thread_identity)
local EXECUTOR_IDENTITY = (typeof(getIdentity) == "function" and select(2, pcall(getIdentity))) or 8
if typeof(EXECUTOR_IDENTITY) ~= "number" or EXECUTOR_IDENTITY < 6 then
	EXECUTOR_IDENTITY = 8
end

local function restoreExecutorIdentity()
	if typeof(setIdentity) == "function" then
		pcall(setIdentity, EXECUTOR_IDENTITY)
	end
end

restoreExecutorIdentity()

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
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
local GuiService = game:GetService("GuiService")
local PathfindingService = game:GetService("PathfindingService")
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

local Window = Rayfield:CreateWindow({
	Name = "Balut Hub",
	LoadingTitle = "Balut Hub",
	LoadingSubtitle = "Paywall-Free Automation",
	Theme = "Ocean",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "BalutHub",
		FileName = "BalutHub_Config",
	},
})

local Tabs = {
	afk = Window:CreateTab("AFK & Overview"),
	bench = Window:CreateTab("Bench"),
	roll = Window:CreateTab("Roll & Vendor"),
	throw = Window:CreateTab("Throw"),
	pets = Window:CreateTab("Pets"),
	extra = Window:CreateTab("Events & Extra"),
}

local State = {
	autoBenchPressEnabled = false,
	autoUpgradeBenchEnabled = false,
	unlockBenchShiftEnabled = true,
	autoRollBuyEnabled = false,
	autoUpgradeRollEnabled = false,
	rollBuyMode = "Minimum Rarity",
	minBuyRarity = "Rare",
	targetBalutName = "Balut",
	autoBuyVendorEnabled = false,
	vendorBusy = false,
	vendorNightDone = false,
	vendorSessionKey = "",
	vendorPurchasedCounts = {},
	vendorInitialStock = {},
	vendorSoldOutItems = {},
	vendorBuyMode = "All Affordable",
	minVendorRarity = "Rare",
	targetVendorBalutName = "Admin Balut",
	autoThrowEnabled = false,
	autoThrowAtNightEnabled = false,
	skipThrowEnabled = false,
	autoGoBackEnabled = true,
	appliedSkipActive = false,
	savedSkipSetting = nil,
	reserveBalutRarity = "None (Throw All)",
	throwBestAtNightEnabled = true,
	minDayThrowRarity = "Common",
	fallbackBenchWhenNoBalut = true,
	rearmingThrowPad = false,
	lastLandedLuck = nil,
	lastLandedRecord = false,
	fullAfkEnabled = false,
	afkPhase = "Idle",
	afkBenchSeconds = 60,
	afkRollSeconds = 20,
	afkThrowSeconds = 30,
	autoClaimAfkRewardsEnabled = false,
	autoLiveEventsEnabled = false,
	autoChristmasWorldEnabled = false,
	autoChristmasClaimsEnabled = false,
	christmasBusy = false,
	christmasStatusLabel = "Idle",
	autoUlanCatchEnabled = false,
	autoFreeGiftsEnabled = false,
	autoDailyRewardsEnabled = false,
	autoOfflineEarningsEnabled = false,
	autoIndexClaimEnabled = false,
	autoLuckyThrowEnabled = false,
	autoGroupRewardsEnabled = false,
	autoRebirthEnabled = false,
	noLevelUpShakeEnabled = true,
	antiAfkEnabled = true,
	autoEquipBestPetsEnabled = false,
	autoEquipInterval = 25,
	petsDirty = true,
	petStationBusy = false,
	autoSellPetsEnabled = false,
	maxPetSellText = "5000",
	maxPetSellValue = 5000,
	protectMutatedPets = true,
	minPetKeepRarity = "Mythic",
	autoFusePetsEnabled = false,
	maxFuseRarity = "Legendary",
	petActionLabel = "Idle",
	resolvedSellMethod = nil,
	resolvedFuseMethod = nil,
	benchUpgradePhase = nil,
	pendingRollLabel = nil,
	pendingThrowLabel = nil,
	pendingVendorLabel = nil,
	pendingEventLabel = nil,
	running = true,
	hookedButton = nil,
	modulesReady = false,
}

local Counts = {
	click = 0,
	throw = 0,
	roll = 0,
	bought = 0,
	vendorBought = 0,
	rebirth = 0,
	soldPets = 0,
	fusedPets = 0,
	claimedAfk = 0,
	christmasPresents = 0,
	christmasRewards = 0,
	ulanCaught = 0,
}

local Timers = {
	trigger = 0,
	benchMountedAt = 0,
	x2ActivatedAt = 0,
	x2EndedAt = 0,
	benchUpgrade = 0,
	benchUpgradeWalkUntil = 0,
	rollUpgrade = 0,
	vendorCheck = 0,
	rebirthCheck = 0,
	equipBest = 0,
	sellPets = 0,
	fusePets = 0,
	afkRewardCheck = 0,
	freeGifts = 0,
	christmasClaims = 0,
	christmasWorld = 0,
	groupReward = 0,
	indexClaim = 0,
	offlineEarn = 0,
	dailyReward = 0,
	afkPing = 0,
	revealClick = 0,
	onPadIdleSince = 0,
	noBalutSince = 0,
	ulanPoll = 0,
}

local UI = {
	controls = {},
	dropdowns = {},
}

local connections = {}
local liveState = (getfenv()).STATE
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
	restoreExecutorIdentity()
	pcall(function()
		Rayfield:Notify({
			Title = title,
			Content = content,
			Duration = duration or 3,
		})
	end)
end

local Status = {}
do
	local function createStatusParagraph(tab, title, initialContent)
		restoreExecutorIdentity()
		local para = tab:CreateParagraph({
			Title = title,
			Content = initialContent,
		})
		local lastContent = initialContent
		local lastAt = 0
		local function apply(newContent)
			if not (para and typeof(para.Set) == "function") then
				return
			end
			local now = os.clock()
			if newContent == lastContent and (now - lastAt) < 0.75 then
				return
			end
			if (now - lastAt) < 0.05 then
				return
			end
			lastContent = newContent
			lastAt = now
			restoreExecutorIdentity()
			pcall(function()
				para:Set({
					Title = title,
					Content = newContent,
				})
			end)
		end
		return {
			Set = function(_, newContent)
				apply(newContent)
			end,
		}
	end

	Status.overview = createStatusParagraph(Tabs.afk, "Live Player & World Overview", "Cash: $0 | Lv 1 | Rebirths: 0 | Day")
	Status.afk = createStatusParagraph(Tabs.afk, "AFK & Events Status", "Idle | Rebirths: 0 | AFK Claims: 0 | Anti-AFK: ON")
	Status.bench = createStatusParagraph(Tabs.bench, "Bench & 2x Boost Telemetry", "Disabled | 0 XP/s | Upgrade: OFF")
	Status.roll = createStatusParagraph(Tabs.roll, "Roll Station Status", "Disabled | Rolls: 0 | Bought: 0")
	Status.vendor = createStatusParagraph(Tabs.roll, "Night Vendor Status", "Disabled | Bought: 0")
	Status.throw = createStatusParagraph(Tabs.throw, "Throw Telemetry", "Disabled | Throws: 0")
	Status.pet = createStatusParagraph(Tabs.pets, "Pet Manager Status", "Idle | Sold: 0 | Fused: 0")
	Status.christmas = createStatusParagraph(Tabs.extra, "Christmas Event Status", "Idle | Presents: 0 | Rewards: 0")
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

local Mod = {
	RequestX2 = NetFolder:FindFirstChild("RE/RequestPullUpBarX2Boost"),
	StopTraining = NetFolder:FindFirstChild("RE/RequestPullUpBarStopTraining"),
	RequestUpgrade = NetFolder:FindFirstChild("RE/RequestPullUpBarUpgrade"),
	RollFood = NetFolder:FindFirstChild("RF/RollFood"),
	BuyRolledFood = NetFolder:FindFirstChild("RF/BuyRolledFood"),
	UpgradeFoodRoll = NetFolder:FindFirstChild("RF/UpgradeFoodRoll"),
	ChristmasConfigs = {},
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

local PET_CANONICAL_RARITIES = {
	"Common",
	"UnCommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
	"Divine",
	"Secret",
	"Cosmic",
	"Eternal",
	"Celestial",
	"Transcendent",
	"Infinity",
	"Limited",
}

local Data = {
	PERFECT_SECTION = 7,
	UPGRADE_BUY_RANGE = 6,
	BENCH_UPGRADE_OFFSET = Vector3.new(0, -5.208, 11),
	BENCH_RING_Y_OFFSET = -5.17,
	X2_MULTIPLIER = 2,
	X2_DURATION = 5,
	X2_FIRST_DELAY = 6,
	X2_REAPPEAR_DELAY = 6,
	X2_RETRY_DELAY = 1,
	X2_COOLDOWN_TOLERANCE = 0.25,
	ROLL_STATION_RANGE = 10,
	FUSE_REQUIRED_COUNT = 3,
	FUSE_STATION_NAME = "Fuse",
	FUSE_STATION_RANGE = 13,
	SELL_MAX_DISTANCE = 30,
	SELL_STATION_RANGE = 8,
	SELL_BATCH_SIZE = 100,
    BALUT_RARITY_ORDER = table.clone(BALUT_CANONICAL_RARITIES),
	BALUT_RARITY_RANK = {},
	BALUT_RARITY_RANK_LOWER = {},
	MIN_BUY_BALUT_OPTIONS = {},
	MIN_VENDOR_BALUT_OPTIONS = {},
	MIN_DAY_THROW_BALUT_OPTIONS = {},
	RESERVE_BALUT_OPTIONS = { "None (Throw All)" },
	PET_RARITY_ORDER = table.clone(PET_CANONICAL_RARITIES),
	PET_RARITY_RANK = {},
	PET_RARITY_RANK_LOWER = {},
	MAX_FUSE_PET_OPTIONS = {},
	KEEP_PET_OPTIONS = { "None (Sell All Below $)" },
	MUTATION_ORDER = {},
	SUFFIX_LIST = {
		{ suffix = "Dd", mult = 1e39 },
		{ suffix = "Ud", mult = 1e36 },
		{ suffix = "Dc", mult = 1e33 },
		{ suffix = "No", mult = 1e30 },
		{ suffix = "Oc", mult = 1e27 },
		{ suffix = "Sp", mult = 1e24 },
		{ suffix = "Sx", mult = 1e21 },
		{ suffix = "Qi", mult = 1e18 },
		{ suffix = "Qa", mult = 1e15 },
		{ suffix = "T", mult = 1e12 },
		{ suffix = "B", mult = 1e9 },
		{ suffix = "M", mult = 1e6 },
		{ suffix = "K", mult = 1e3 },
	},
	SUFFIX_MAP = {},
	foodScoreMap = {},
	foodRarityMap = {},
	foodPriceMap = {},
	buyableBalutNames = { "Balut" },
	vendorBalutNames = { "Admin Balut" },
	workspaceAreas = {},
	christmasFolderNames = { "SantaGifts", "ChristmasGifts", "PaskoGifts", "Presents", "HolidayGifts", "EventGifts" },
	christmasPromptNames = { "SantaGiftPrompt", "PresentPrompt", "GiftPrompt", "CarolerPrompt", "PamaskoPrompt" },
}

for _, item in ipairs(Data.SUFFIX_LIST) do
	Data.SUFFIX_MAP[string.lower(item.suffix)] = item.mult
end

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
	table.clear(Data.MIN_BUY_BALUT_OPTIONS)
	table.clear(Data.MIN_VENDOR_BALUT_OPTIONS)
	table.clear(Data.MIN_DAY_THROW_BALUT_OPTIONS)
	table.clear(Data.RESERVE_BALUT_OPTIONS)

	table.insert(Data.RESERVE_BALUT_OPTIONS, "None (Throw All)")

	for idx, rarityName in ipairs(Data.BALUT_RARITY_ORDER) do
		Data.BALUT_RARITY_RANK[rarityName] = idx
		Data.BALUT_RARITY_RANK_LOWER[string.lower(rarityName)] = idx
		table.insert(Data.MIN_BUY_BALUT_OPTIONS, rarityName)
		table.insert(Data.MIN_VENDOR_BALUT_OPTIONS, rarityName)
		table.insert(Data.MIN_DAY_THROW_BALUT_OPTIONS, rarityName)
		table.insert(Data.RESERVE_BALUT_OPTIONS, rarityName)
	end
end

local function rebuildPetRarityTables()
	local canonicalIdx = {}
	for i, r in ipairs(PET_CANONICAL_RARITIES) do
		canonicalIdx[string.lower(r)] = i
	end

	table.sort(Data.PET_RARITY_ORDER, function(a, b)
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

	table.clear(Data.PET_RARITY_RANK)
	table.clear(Data.PET_RARITY_RANK_LOWER)
	table.clear(Data.MAX_FUSE_PET_OPTIONS)
	table.clear(Data.KEEP_PET_OPTIONS)

	table.insert(Data.KEEP_PET_OPTIONS, "None (Sell All Below $)")

	for idx, rarityName in ipairs(Data.PET_RARITY_ORDER) do
		Data.PET_RARITY_RANK[rarityName] = idx
		Data.PET_RARITY_RANK_LOWER[string.lower(rarityName)] = idx
		table.insert(Data.MAX_FUSE_PET_OPTIONS, rarityName)
		table.insert(Data.KEEP_PET_OPTIONS, rarityName)
	end
end

rebuildBalutRarityTables()
rebuildPetRarityTables()

local function isNoneOption(val)
	if typeof(val) ~= "string" then
		return true
	end
	local lower = string.lower(val)
	return lower == "" or lower == "none" or lower:sub(1, 5) == "none "
end

local function registerBalutRarity(name)
	if isNoneOption(name) then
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

local function registerPetRarity(name)
	if isNoneOption(name) then
		return false
	end
	local key = string.lower(name)
	if Data.PET_RARITY_RANK_LOWER[key] == nil then
		table.insert(Data.PET_RARITY_ORDER, name)
		rebuildPetRarityTables()
		return true
	end
	return false
end

local function scanWorkspaceAreas()
	local found = {}
	local functional = Workspace:FindFirstChild("Functional")
	local searchRoots = { Workspace, functional }
	for _, root in ipairs(searchRoots) do
		if root then
			for _, child in ipairs(root:GetChildren()) do
				local lower = string.lower(child.Name)
				if lower:find("area") or lower:find("zone") or lower:find("world") then
					for _, sub in ipairs(child:GetChildren()) do
						if sub:IsA("BasePart") or sub:IsA("Model") then
							local pos = if sub:IsA("BasePart") then sub.Position else (sub.PrimaryPart and sub.PrimaryPart.Position)
							if pos then
								found[sub.Name] = pos
							end
						end
					end
				end
			end
		end
	end
	Data.workspaceAreas = found
end

local function isChristmasKeyword(text)
	if typeof(text) ~= "string" then
		return false
	end
	local lower = string.lower(text)
	return lower:find("santa") ~= nil
		or lower:find("christmas") ~= nil
		or lower:find("xmas") ~= nil
		or lower:find("pasko") ~= nil
		or lower:find("simbang") ~= nil
		or lower:find("aguinaldo") ~= nil
		or lower:find("carol") ~= nil
		or lower:find("pamasko") ~= nil
		or lower:find("advent") ~= nil
		or lower:find("holiday") ~= nil
		or lower:find("present") ~= nil
		or lower:find("stocking") ~= nil
		or lower:find("sleigh") ~= nil
		or lower:find("reindeer") ~= nil
		or lower:find("snowman") ~= nil
		or lower:find("gingerbread") ~= nil
		or lower:find("candycane") ~= nil
		or lower:find("candy_cane") ~= nil
end

local function addUniqueString(list, val)
	if typeof(val) ~= "string" or val == "" then
		return
	end
	for _, existing in ipairs(list) do
		if existing == val then
			return
		end
	end
	table.insert(list, val)
end

local function extractChristmasConfigStrings(tbl, depth)
	if typeof(tbl) ~= "table" or isSignalLike(tbl) or depth > 4 then
		return
	end
	for k, v in pairs(tbl) do
		if typeof(k) == "string" and typeof(v) == "string" and v ~= "" then
			local kl = string.lower(k)
			if kl:find("folder") or kl:find("container") then
				addUniqueString(Data.christmasFolderNames, v)
			elseif kl:find("prompt") then
				addUniqueString(Data.christmasPromptNames, v)
			end
		elseif typeof(v) == "table" and not isSignalLike(v) then
			extractChristmasConfigStrings(v, depth + 1)
		end
	end
end

local function parseConfigTable(modName, cfg)
	if typeof(cfg) ~= "table" or isSignalLike(cfg) then
		return
	end
	local lower = string.lower(modName)

	if lower:find("food") and not lower:find("roll") then
		local order = safeGet(cfg, "RarityOrder") or safeGet(cfg, "Rarities") or safeGet(cfg, "RarityList")
		if typeof(order) == "table" then
			for _, r in pairs(order) do
				registerBalutRarity(r)
			end
		end

		local foods = safeGet(cfg, "Foods") or safeGet(cfg, "FoodList") or safeGet(cfg, "Items") or cfg
		if typeof(foods) == "table" and not isSignalLike(foods) then
			local newBuyable = {}
			local seenBuyable = {}
			for key, food in pairs(foods) do
				if typeof(food) == "table" and not isSignalLike(food) then
					local fname = safeGet(food, "Name") or (typeof(key) == "string" and key or nil)
					local frarity = safeGet(food, "Rarity") or safeGet(food, "Tier") or safeGet(food, "FoodRarity")
					local fpower = safeGet(food, "AttractionPower") or safeGet(food, "Power")
					local fodds = safeGet(food, "Odds") or safeGet(food, "Chance")
					local fprice = safeGet(food, "Price") or safeGet(food, "Cost")
					if typeof(fname) == "string" and fname ~= "" and (frarity ~= nil or fprice ~= nil or fpower ~= nil) then
						local rStr = if typeof(frarity) == "string" and frarity ~= "" then frarity else "Common"
						registerBalutRarity(rStr)
						local rRank = Data.BALUT_RARITY_RANK_LOWER[string.lower(rStr)] or 1
						Data.foodScoreMap[fname] = (rRank * 100000000) + ((typeof(fpower) == "number" and fpower or 0) * 1000) + (typeof(fodds) == "number" and fodds or 0)
						Data.foodRarityMap[fname] = rStr
						if typeof(fprice) == "number" then
							Data.foodPriceMap[fname] = fprice
						end
						if not safeGet(food, "RobuxOnly") and not safeGet(food, "EventOnly") and not safeGet(food, "CreatorOnly") and not safeGet(food, "Hidden") then
							if not seenBuyable[fname] then
								seenBuyable[fname] = true
								table.insert(newBuyable, fname)
							end
						end
					end
				end
			end
			if #newBuyable > 0 then
				table.sort(newBuyable)
				Data.buyableBalutNames = newBuyable
			end
		end
	end

	if lower:find("animal") then
		local order = safeGet(cfg, "RarityOrder") or safeGet(cfg, "Rarities") or safeGet(cfg, "RarityList")
		if typeof(order) == "table" then
			for _, r in pairs(order) do
				registerPetRarity(r)
			end
		end
		local collections = { safeGet(cfg, "Pets"), safeGet(cfg, "Animals"), safeGet(cfg, "List"), cfg }
		for _, col in ipairs(collections) do
			if typeof(col) == "table" and not isSignalLike(col) then
				for _, entry in pairs(col) do
					if typeof(entry) == "table" and not isSignalLike(entry) then
						local r = safeGet(entry, "Rarity") or safeGet(entry, "rarity") or safeGet(entry, "Tier")
						if typeof(r) == "string" then
							registerPetRarity(r)
						end
					end
				end
			end
		end
	end

	if lower:find("nightmarket") then
		local items = safeGet(cfg, "Items")
		if typeof(items) == "table" then
			local newVendor = {}
			for _, item in pairs(items) do
				if typeof(item) == "table" and not isSignalLike(item) then
					local iname = safeGet(item, "Name")
					local iprice = safeGet(item, "Price")
					if typeof(iname) == "string" and iname ~= "" then
						if not safeGet(item, "RobuxOnly") and not safeGet(item, "Hidden") and (typeof(iprice) == "number" and iprice > 0) then
							table.insert(newVendor, iname)
						end
					end
				end
			end
			if #newVendor > 0 then
				Data.vendorBalutNames = newVendor
			end
		end
	end

	if isChristmasKeyword(modName) then
		Mod.ChristmasConfigs[modName] = cfg
		extractChristmasConfigStrings(cfg, 1)
	end

	if lower:find("pullupbar") then
		local x2 = safeGet(cfg, "X2Boost")
		if typeof(x2) == "table" then
			Data.X2_MULTIPLIER = safeGet(x2, "MULTIPLIER") or Data.X2_MULTIPLIER
			Data.X2_DURATION = safeGet(x2, "DURATION") or Data.X2_DURATION
			Data.X2_FIRST_DELAY = safeGet(x2, "FIRST_APPEAR_DELAY") or Data.X2_FIRST_DELAY
			Data.X2_REAPPEAR_DELAY = safeGet(x2, "REAPPEAR_DELAY") or Data.X2_REAPPEAR_DELAY
			Data.X2_RETRY_DELAY = safeGet(x2, "RETRY_DELAY") or Data.X2_RETRY_DELAY
			Data.X2_COOLDOWN_TOLERANCE = safeGet(x2, "SERVER_COOLDOWN_TOLERANCE") or Data.X2_COOLDOWN_TOLERANCE
		end
		local padOff = safeGet(cfg, "UPGRADE_PAD_OFFSET")
		if typeof(padOff) == "Vector3" then
			Data.BENCH_UPGRADE_OFFSET = padOff
		end
		local ringOff = safeGet(cfg, "RANGE_RING_HEIGHT_OFFSET")
		if typeof(ringOff) == "number" then
			Data.BENCH_RING_Y_OFFSET = ringOff
		end
	end

	if lower:find("foodroll") then
		local dist = safeGet(cfg, "LEVER_PROMPT_DISTANCE")
		if typeof(dist) == "number" then
			Data.ROLL_STATION_RANGE = math.max(10, dist - 1)
		end
	end

	if lower:find("fuse") then
		local req = safeGet(cfg, "PETS_REQUIRED")
		if typeof(req) == "number" then
			Data.FUSE_REQUIRED_COUNT = req
		end
		local stName = safeGet(cfg, "STATION_NAME")
		if typeof(stName) == "string" and stName ~= "" then
			Data.FUSE_STATION_NAME = stName
		end
		local slack = safeGet(cfg, "STATION_SLACK")
		if typeof(slack) == "number" then
			Data.FUSE_STATION_RANGE = math.max(8, slack - 2)
		end
	end

	if lower:find("sell") then
		local maxD = safeGet(cfg, "MAX_SELL_DISTANCE")
		if typeof(maxD) == "number" then
			Data.SELL_MAX_DISTANCE = maxD
			Data.SELL_STATION_RANGE = math.min(8, math.max(6, maxD - 4))
		end
		local maxItems = safeGet(cfg, "MAX_ITEMS_PER_SELL")
		if typeof(maxItems) == "number" then
			Data.SELL_BATCH_SIZE = math.min(100, maxItems)
		end
	end

	if lower:find("mutations") then
		local ord = safeGet(cfg, "Order")
		if typeof(ord) == "table" then
			table.clear(Data.MUTATION_ORDER)
			for _, n in ipairs(ord) do
				if typeof(n) == "string" then
					table.insert(Data.MUTATION_ORDER, n)
				end
			end
		end
	end

	if lower:find("throwconfig") then
		local sections = safeGet(cfg, "TIMING_SECTIONS")
		if typeof(sections) == "table" and #sections > 0 then
			Data.PERFECT_SECTION = #sections
		end
		Mod.origThrowEffects = {
			PRESS_FOV_PUNCH = safeGet(cfg, "PRESS_FOV_PUNCH"),
			PRESS_SHAKE = safeGet(cfg, "PRESS_SHAKE"),
			SPEED_FOV_WIDEN = safeGet(cfg, "SPEED_FOV_WIDEN"),
			SLOWMO_FOV_ZOOM = safeGet(cfg, "SLOWMO_FOV_ZOOM"),
			LAND_SHAKE = safeGet(cfg, "LAND_SHAKE"),
			FOOTSTEP_SHAKE = safeGet(cfg, "FOOTSTEP_SHAKE"),
			REVEAL_FOV_PUNCH = safeGet(cfg, "REVEAL_FOV_PUNCH"),
			REVEAL_SHAKE = safeGet(cfg, "REVEAL_SHAKE"),
		}
		local stTrans = safeGet(cfg, "STANCE_TRANSITION")
		local atTrans = safeGet(cfg, "ATTRACT_TRANSITION")
		local rvTrans = safeGet(cfg, "REVEAL_TRANSITION")
		Mod.origThrowSkipTimers = {
			STANCE_HOLD = (typeof(stTrans) == "table" and safeGet(stTrans, "Hold")) or 0.25,
			ATTRACT_HOLD = (typeof(atTrans) == "table" and safeGet(atTrans, "Hold")) or 0.15,
			REVEAL_HOLD = (typeof(rvTrans) == "table" and safeGet(rvTrans, "Hold")) or 0.15,
			LANDED_PAUSE = safeGet(cfg, "LANDED_PAUSE"),
			REVEAL_EAT_TIME = safeGet(cfg, "REVEAL_EAT_TIME"),
			REVEAL_HOP_CROUCH_TIME = safeGet(cfg, "REVEAL_HOP_CROUCH_TIME"),
			REVEAL_HOP_TIME = safeGet(cfg, "REVEAL_HOP_TIME"),
			REVEAL_HOP_SETTLE_TIME = safeGet(cfg, "REVEAL_HOP_SETTLE_TIME"),
			REVEAL_DETAIL_STAGGER = safeGet(cfg, "REVEAL_DETAIL_STAGGER"),
			REVEAL_INCOME_COUNT_TIME = safeGet(cfg, "REVEAL_INCOME_COUNT_TIME"),
		}
	end

	if lower:find("levelup") then
		Mod.origLevelUp = {
			FOV_PUNCH = safeGet(cfg, "FOV_PUNCH"),
			SHAKE = safeGet(cfg, "SHAKE"),
			BANNER_SPARKS = safeGet(cfg, "BANNER_SPARKS"),
			BAR_SPARKS = safeGet(cfg, "BAR_SPARKS"),
		}
	end

    if lower:find("areasconfig") then
		local rarities = safeGet(cfg, "RARITIES")
		if typeof(rarities) == "table" then
			for _, r in ipairs(rarities) do
				registerPetRarity(r)
			end
		end
	end

	rebuildBalutRarityTables()
	rebuildPetRarityTables()
end

local function refreshDropdownOptions()
	pcall(function()
		if UI.dropdowns.minBuyRarityDropdown and UI.dropdowns.minBuyRarityDropdown.Refresh then
			UI.dropdowns.minBuyRarityDropdown:Refresh(Data.MIN_BUY_BALUT_OPTIONS, true)
		end
		if UI.dropdowns.minVendorRarityDropdown and UI.dropdowns.minVendorRarityDropdown.Refresh then
			UI.dropdowns.minVendorRarityDropdown:Refresh(Data.MIN_VENDOR_BALUT_OPTIONS, true)
		end
		if UI.dropdowns.minDayThrowRarityDropdown and UI.dropdowns.minDayThrowRarityDropdown.Refresh then
			UI.dropdowns.minDayThrowRarityDropdown:Refresh(Data.MIN_DAY_THROW_BALUT_OPTIONS, true)
		end
		if UI.dropdowns.reserveBalutDropdown and UI.dropdowns.reserveBalutDropdown.Refresh then
			UI.dropdowns.reserveBalutDropdown:Refresh(Data.RESERVE_BALUT_OPTIONS, true)
		end
		if UI.dropdowns.maxFuseRarityDropdown and UI.dropdowns.maxFuseRarityDropdown.Refresh then
			UI.dropdowns.maxFuseRarityDropdown:Refresh(Data.MAX_FUSE_PET_OPTIONS, true)
		end
		if UI.dropdowns.minPetKeepRarityDropdown and UI.dropdowns.minPetKeepRarityDropdown.Refresh then
			UI.dropdowns.minPetKeepRarityDropdown:Refresh(Data.KEEP_PET_OPTIONS, true)
		end
	end)
end

local Fn = {}

local function syncGameData()
	scanWorkspaceAreas()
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
			{ key = "AnimalsConfig", name = "AnimalsConfig" },
			{ key = "FoodRollConfig", name = "FoodRollConfig" },
			{ key = "NightMarketConfig", name = "NightMarketConfig" },
			{ key = "AreasConfig", name = "AreasConfig" },
		}

		for _, item in ipairs(priorityTargets) do
			local inst = configsFolder:FindFirstChild(item.name)
			if inst and inst:IsA("ModuleScript") then
				local ok, res = pcall(dynRequire, inst)
				if ok and typeof(res) == "table" then
					Mod[item.key] = res
					pcall(parseConfigTable, item.name, res)
				end
			end
		end

		local asyncTargets = {
			{ key = "PullUpBarConfig", name = "PullUpBarConfig" },
			{ key = "RebirthConfig", name = "RebirthConfig" },
			{ key = "InventoryConfig", name = "InventoryConfig" },
			{ key = "ThrowConfig", name = "ThrowConfig" },
			{ key = "LevelUpConfig", name = "LevelUpConfig" },
			{ key = "AFKConfig", name = "AFKConfig" },
			{ key = "PlaytimeRewardsConfig", name = "PlaytimeRewardsConfig" },
			{ key = "FuseConfig", name = "FuseConfig" },
			{ key = "SellConfig", name = "SellConfig" },
			{ key = "Tags", name = "Tags" },
			{ key = "MutationsConfig", name = "MutationsConfig" },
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
						if Fn.syncNoShakeEffects then
							Fn.syncNoShakeEffects()
						end
						if Fn.syncSkipSetting then
							Fn.syncSkipSetting()
						end
					end
				end)
			end
		end

		for _, child in ipairs(configsFolder:GetDescendants()) do
			if child:IsA("ModuleScript") and isChristmasKeyword(child.Name) then
				task.spawn(function()
					local ok, res = pcall(dynRequire, child)
					if ok and typeof(res) == "table" then
						Mod[child.Name] = res
						pcall(parseConfigTable, child.Name, res)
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
				{ key = "ThrowLuckCounter", name = "ThrowLuckCounter" },
			}
			for _, item in ipairs(throwModules) do
				local m = throwFolder:FindFirstChild(item.name)
				if m and m:IsA("ModuleScript") then
					task.spawn(function()
						local ok, res = pcall(dynRequire, m)
						if ok and res ~= nil then
							Mod[item.key] = res
							if Fn.installGameHooks then
								Fn.installGameHooks()
							end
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
						if Fn.installGameHooks then
							Fn.installGameHooks()
						end
						if Fn.syncSkipSetting then
							Fn.syncSkipSetting()
						end
					end
				end)
			end
		end
	end)

	State.modulesReady = true
	if Fn.setupUlanListeners then
		Fn.setupUlanListeners()
	end
	if Fn.startSantaWatcher then
		Fn.startSantaWatcher()
	end
end

function Fn.getBalutRarityRank(rarityName)
	if isNoneOption(rarityName) then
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

function Fn.getPetRarityRank(rarityName)
	if isNoneOption(rarityName) then
		return 1
	end
	local rank = Data.PET_RARITY_RANK[rarityName] or Data.PET_RARITY_RANK_LOWER[string.lower(rarityName)]
	if rank then
		return rank
	end
	if registerPetRarity(rarityName) then
		refreshDropdownOptions()
	end
	return Data.PET_RARITY_RANK[rarityName] or Data.PET_RARITY_RANK_LOWER[string.lower(rarityName)] or 1
end

function Fn.parseSuffixNumber(rawText)
	local cleaned = rawText:gsub("[,%$%s]", "")
	if cleaned == "" then
		return nil
	end
	local direct = tonumber(cleaned)
	if direct and direct >= 0 then
		return direct
	end
	local numPart, suffixPart = cleaned:match("^([%+%-]?%d*%.?%d+[eE]?[%+%-]?%d*)([a-zA-Z]+)$")
	if numPart and suffixPart then
		local base = tonumber(numPart)
		local mult = Data.SUFFIX_MAP[string.lower(suffixPart)]
		if base and mult and base >= 0 then
			return base * mult
		end
	end
	return nil
end

function Fn.shortNum(value)
	if value < 1000 then
		return tostring(math.floor(value))
	end
	for _, item in ipairs(Data.SUFFIX_LIST) do
		if value >= item.mult then
			local scaled = value / item.mult
			if scaled >= 100 then
				return string.format("%.0f%s", scaled, item.suffix)
			elseif scaled >= 10 then
				return string.format("%.1f%s", scaled, item.suffix):gsub("%.0" .. item.suffix, item.suffix)
			else
				return string.format("%.2f%s", scaled, item.suffix):gsub("%.00" .. item.suffix, item.suffix)
			end
		end
	end
	return string.format("%.2e", value)
end

function Fn.resetVendorSession(sessionKey)
	table.clear(State.vendorPurchasedCounts)
	table.clear(State.vendorInitialStock)
	table.clear(State.vendorSoldOutItems)
	State.vendorNightDone = false
	State.vendorSessionKey = sessionKey or ""
end

function Fn.syncNoShakeEffects()
	if typeof(Mod.LevelUpConfig) == "table" and typeof(Mod.origLevelUp) == "table" then
		if State.noLevelUpShakeEnabled then
			Mod.LevelUpConfig.FOV_PUNCH = 0
			Mod.LevelUpConfig.SHAKE = ""
			Mod.LevelUpConfig.BANNER_SPARKS = 0
			Mod.LevelUpConfig.BAR_SPARKS = 0
		else
			Mod.LevelUpConfig.FOV_PUNCH = Mod.origLevelUp.FOV_PUNCH
			Mod.LevelUpConfig.SHAKE = Mod.origLevelUp.SHAKE
			Mod.LevelUpConfig.BANNER_SPARKS = Mod.origLevelUp.BANNER_SPARKS
			Mod.LevelUpConfig.BAR_SPARKS = Mod.origLevelUp.BAR_SPARKS
		end
	end

	if typeof(Mod.ThrowConfig) == "table" and typeof(Mod.origThrowEffects) == "table" then
		if State.noLevelUpShakeEnabled then
			Mod.ThrowConfig.PRESS_FOV_PUNCH = 0
			Mod.ThrowConfig.PRESS_SHAKE = ""
			Mod.ThrowConfig.SPEED_FOV_WIDEN = 0
			Mod.ThrowConfig.SLOWMO_FOV_ZOOM = 0
			Mod.ThrowConfig.LAND_SHAKE = ""
			Mod.ThrowConfig.FOOTSTEP_SHAKE = ""
			Mod.ThrowConfig.REVEAL_FOV_PUNCH = 0
			Mod.ThrowConfig.REVEAL_SHAKE = ""
		else
			Mod.ThrowConfig.PRESS_FOV_PUNCH = Mod.origThrowEffects.PRESS_FOV_PUNCH
			Mod.ThrowConfig.PRESS_SHAKE = Mod.origThrowEffects.PRESS_SHAKE
			Mod.ThrowConfig.SPEED_FOV_WIDEN = Mod.origThrowEffects.SPEED_FOV_WIDEN
			Mod.ThrowConfig.SLOWMO_FOV_ZOOM = Mod.origThrowEffects.SLOWMO_FOV_ZOOM
			Mod.ThrowConfig.LAND_SHAKE = Mod.origThrowEffects.LAND_SHAKE
			Mod.ThrowConfig.FOOTSTEP_SHAKE = Mod.origThrowEffects.FOOTSTEP_SHAKE
			Mod.ThrowConfig.REVEAL_FOV_PUNCH = Mod.origThrowEffects.REVEAL_FOV_PUNCH
			Mod.ThrowConfig.REVEAL_SHAKE = Mod.origThrowEffects.REVEAL_SHAKE
		end
	end
end

function Fn.syncThrowSkipTimers(shouldSkip)
	if typeof(Mod.ThrowConfig) ~= "table" or typeof(Mod.origThrowSkipTimers) ~= "table" then
		return
	end
	local stTrans = safeGet(Mod.ThrowConfig, "STANCE_TRANSITION")
	local atTrans = safeGet(Mod.ThrowConfig, "ATTRACT_TRANSITION")
	local rvTrans = safeGet(Mod.ThrowConfig, "REVEAL_TRANSITION")
	if shouldSkip then
		if typeof(stTrans) == "table" then
			stTrans.Hold = 0
		end
		if typeof(atTrans) == "table" then
			atTrans.Hold = 0
		end
		if typeof(rvTrans) == "table" then
			rvTrans.Hold = 0
		end
		Mod.ThrowConfig.LANDED_PAUSE = 0
		Mod.ThrowConfig.REVEAL_EAT_TIME = 0
		Mod.ThrowConfig.REVEAL_HOP_CROUCH_TIME = 0
		Mod.ThrowConfig.REVEAL_HOP_TIME = 0
		Mod.ThrowConfig.REVEAL_HOP_SETTLE_TIME = 0
		Mod.ThrowConfig.REVEAL_DETAIL_STAGGER = 0
		Mod.ThrowConfig.REVEAL_INCOME_COUNT_TIME = 0
	else
		if typeof(stTrans) == "table" then
			stTrans.Hold = Mod.origThrowSkipTimers.STANCE_HOLD
		end
		if typeof(atTrans) == "table" then
			atTrans.Hold = Mod.origThrowSkipTimers.ATTRACT_HOLD
		end
		if typeof(rvTrans) == "table" then
			rvTrans.Hold = Mod.origThrowSkipTimers.REVEAL_HOLD
		end
		Mod.ThrowConfig.LANDED_PAUSE = Mod.origThrowSkipTimers.LANDED_PAUSE
		Mod.ThrowConfig.REVEAL_EAT_TIME = Mod.origThrowSkipTimers.REVEAL_EAT_TIME
		Mod.ThrowConfig.REVEAL_HOP_CROUCH_TIME = Mod.origThrowSkipTimers.REVEAL_HOP_CROUCH_TIME
		Mod.ThrowConfig.REVEAL_HOP_TIME = Mod.origThrowSkipTimers.REVEAL_HOP_TIME
		Mod.ThrowConfig.REVEAL_HOP_SETTLE_TIME = Mod.origThrowSkipTimers.REVEAL_HOP_SETTLE_TIME
		Mod.ThrowConfig.REVEAL_DETAIL_STAGGER = Mod.origThrowSkipTimers.REVEAL_DETAIL_STAGGER
		Mod.ThrowConfig.REVEAL_INCOME_COUNT_TIME = Mod.origThrowSkipTimers.REVEAL_INCOME_COUNT_TIME
	end
end

function Fn.stopThrowAnimations()
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	for _, track in ipairs(humanoid:GetPlayingAnimationTracks()) do
		local nameLower = string.lower(track.Name or "")
		if nameLower:find("throw") or nameLower:find("windup") or nameLower:find("stance") or nameLower:find("release") then
			pcall(function()
				track:Stop(0)
			end)
		end
	end
end

function Fn.enforceBenchShiftUnlock(charOverride)
	if not State.unlockBenchShiftEnabled then
		return
	end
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

function Fn.bindCharacterBenchWatcher(character)
	trackConnection(character:GetAttributeChangedSignal("BenchPress"), function()
		task.defer(function()
			if isAlive() then
				Fn.enforceBenchShiftUnlock(character)
			end
		end)
	end)
	task.defer(function()
		if isAlive() then
			Fn.enforceBenchShiftUnlock(character)
		end
	end)
end

function Fn.getOwnPlot()
	return cacheGet("ownPlot", 1.0, function()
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
	return cacheGet("pullUpBarMarker", 1.0, function()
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

function Fn.getAnimalConfigEntry(animalName)
	if typeof(Mod.AnimalsConfig) ~= "table" or typeof(animalName) ~= "string" or animalName == "" then
		return nil
	end
	for _, colName in ipairs({ "Pets", "Animals", "List" }) do
		local col = safeGet(Mod.AnimalsConfig, colName)
		if typeof(col) == "table" then
			local entry = safeGet(col, animalName)
			if typeof(entry) == "table" and not isSignalLike(entry) then
				return entry
			end
		end
	end
	local getFn = safeGet(Mod.AnimalsConfig, "Get")
	if typeof(getFn) == "function" then
		local ok, info = pcall(getFn, animalName)
		if ok and typeof(info) == "table" and not isSignalLike(info) then
			return info
		end
	end
	local direct = safeGet(Mod.AnimalsConfig, animalName)
	if typeof(direct) == "table" and not isSignalLike(direct) then
		return direct
	end
	return nil
end

function Fn.getPetMutation(tool, baseName)
	for _, attrName in ipairs({ "Mutation", "MutationName", "Variant", "Modifier", "Trait" }) do
		local val = tool:GetAttribute(attrName)
		if typeof(val) == "string" and val ~= "" then
			local lower = string.lower(val)
			if lower ~= "none" and lower ~= "normal" and lower ~= "default" and lower ~= "regular" and lower ~= "basic" and lower ~= "standard" then
				return val
			end
		end
	end
	for _, boolAttr in ipairs({ "Mutated", "IsMutated", "Shiny", "Golden", "Rainbow", "Diamond", "Emerald", "Ruby", "Toxic", "Galactic" }) do
		if tool:GetAttribute(boolAttr) == true then
			return boolAttr
		end
	end
	if typeof(baseName) == "string" and baseName ~= "" then
		if typeof(Mod.MutationsConfig) == "table" and typeof(Mod.MutationsConfig.Split) == "function" then
			local ok, _, splitMut = pcall(Mod.MutationsConfig.Split, baseName)
			if ok and typeof(splitMut) == "string" and splitMut ~= "" and string.lower(splitMut) ~= "none" and string.lower(splitMut) ~= "normal" then
				return splitMut
			end
		end
		for _, mut in ipairs(Data.MUTATION_ORDER) do
			if string.lower(mut) ~= "none" and string.lower(mut) ~= "normal" then
				if string.sub(baseName, 1, #mut + 1) == mut .. " " then
					return mut
				end
			end
		end
		local info = Fn.getAnimalConfigEntry(baseName)
		if typeof(info) == "table" then
			local mut = safeGet(info, "Mutation")
			if typeof(mut) == "string" and mut ~= "" and string.lower(mut) ~= "none" then
				return mut
			end
			local species = safeGet(info, "Species")
			if typeof(species) == "string" and species ~= "" and species ~= baseName then
				local at = string.find(baseName, species, 1, true)
				if at and at > 1 then
					return (string.gsub(string.sub(baseName, 1, at - 1), "%s+$", ""))
				end
			end
		end
	end
	return ""
end

function Fn.getEquippedPetIdSet()
	return cacheGet("equippedPetIds", 2.0, function()
		local equippedSet = {}
		local plot = Fn.getOwnPlot()
		if plot then
			for _, child in ipairs(plot:GetChildren()) do
				local lower = string.lower(child.Name)
				if lower:find("animal") or lower:find("pet") or lower:find("spawn") or lower:find("placed") then
					local v = child:GetAttribute("AnimalId")
					if typeof(v) == "string" and v ~= "" then
						equippedSet[v] = true
					end
					for _, desc in ipairs(child:GetChildren()) do
						local dv = desc:GetAttribute("AnimalId")
						if typeof(dv) == "string" and dv ~= "" then
							equippedSet[dv] = true
						end
					end
				end
			end
		end
		return equippedSet
	end)
end

function Fn.getPetSellValue(tool)
	local rawSellVal = tool:GetAttribute("SellValue")
	if typeof(rawSellVal) == "number" then
		return rawSellVal
	elseif typeof(rawSellVal) == "string" then
		local parsed = Fn.parseSuffixNumber(rawSellVal)
		if parsed ~= nil then
			return parsed
		end
	end
	return 0
end

function Fn.collectPlayerPets()
	local results = {}
	local character = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local equippedSet = Fn.getEquippedPetIdSet()

	local catAttr = typeof(Mod.InventoryConfig) == "table" and safeGet(Mod.InventoryConfig, "CATEGORY_ATTRIBUTE") or nil
	local cats = typeof(Mod.InventoryConfig) == "table" and safeGet(Mod.InventoryConfig, "Categories") or nil
	local validCategories = {}
	if typeof(cats) == "table" then
		local petsCat = safeGet(cats, "Pets")
		local animalsCat = safeGet(cats, "Animals")
		if petsCat ~= nil then
			validCategories[petsCat] = true
		end
		if animalsCat ~= nil then
			validCategories[animalsCat] = true
		end
	end
	local hasCategoryFilter = next(validCategories) ~= nil

	local function scanContainer(container, isHeld)
		if not container then
			return
		end
		for _, item in ipairs(container:GetChildren()) do
			if item:IsA("Tool") then
				local petId = item:GetAttribute("AnimalId")
				local rawName = item:GetAttribute("AnimalName")
				if typeof(petId) == "string" and petId ~= "" and typeof(rawName) == "string" and rawName ~= "" then
					if typeof(catAttr) == "string" and hasCategoryFilter then
						local itemCat = item:GetAttribute(catAttr)
						if itemCat ~= nil and not validCategories[itemCat] then
							continue
						end
					end

					local weightKg = item:GetAttribute("WeightKg")
					local w = if typeof(weightKg) == "number" then weightKg else 0
					local rarity = Fn.getPetRarity(item, rawName)
					local mutation = Fn.getPetMutation(item, rawName)
					local equipped = isHeld
						or equippedSet[petId] == true
						or (item:GetAttribute("Equipped") == true)
						or (item:GetAttribute("IsEquipped") == true)
						or (item:GetAttribute("Placed") == true)
					local favorite = item:GetAttribute("Favorite") == true

					table.insert(results, {
						tool = item,
						id = petId,
						name = rawName,
						weightKg = w,
						rarity = rarity,
						rarityRank = Fn.getPetRarityRank(rarity),
						mutation = mutation,
						sellValue = Fn.getPetSellValue(item),
						favorite = favorite,
						equipped = equipped,
					})
				end
			end
		end
	end

	scanContainer(backpack, false)
	scanContainer(character, true)
	return results
end

function Fn.isNightActive()
	local attr = Workspace:GetAttribute("IsNight")
	if typeof(attr) == "boolean" then
		return attr
	end
	local clock = Lighting.ClockTime
	return clock >= 18 or clock < 6
end

function Fn.getActiveLiveEvent()
	return cacheGet("liveEvent", 0.4, function()
		for _, container in ipairs({ Workspace, ReplicatedStorage }) do
			local activeEv = container:GetAttribute("ActiveEvent") or container:GetAttribute("CurrentEvent")
			if typeof(activeEv) == "string" and activeEv ~= "" and string.lower(activeEv) ~= "none" then
				return activeEv
			end
			if container:GetAttribute("UFOEventActive") == true or container:GetAttribute("IsUFOEvent") == true or container:GetAttribute("UFOActive") == true then
				return "UFO"
			end
			if container:GetAttribute("DiscoPartyActive") == true or container:GetAttribute("IsDiscoParty") == true or container:GetAttribute("DiscoActive") == true then
				return "DiscoParty"
			end
		end

		local functional = Workspace:FindFirstChild("Functional")
		local activeEvents = functional and functional:FindFirstChild("ActiveEvents")
		if activeEvents then
			local first = activeEvents:GetChildren()[1]
			if first then
				return first.Name
			end
		end

		local eventAreas = functional and functional:FindFirstChild("EventAreas")
		if eventAreas then
			for _, area in ipairs(eventAreas:GetChildren()) do
				if area:GetAttribute("Active") == true or #area:GetChildren() > 0 then
					return area.Name
				end
			end
		end

		for _, child in ipairs(Workspace:GetChildren()) do
			local lower = string.lower(child.Name)
			if lower == "ufoevent" or lower == "ufo" or lower == "discoparty" or lower == "discopartyevent" then
				return child.Name
			end
		end
		return nil
	end)
end

function Fn.isLiveEventOverrideActive()
	return State.autoLiveEventsEnabled and (Fn.getActiveLiveEvent() ~= nil)
end

function Fn.isNightVendorActive()
	return Fn.isNightActive() and State.autoBuyVendorEnabled and not State.vendorNightDone
end

function Fn.isNightOverrideActive()
	return Fn.isNightActive() and (State.autoThrowAtNightEnabled or Fn.isNightVendorActive())
end

local ActiveUlanDrops = {}

function Fn.isUlanActive()
	if not State.autoUlanCatchEnabled then
		return false
	end

	local activeEvents = ReplicatedStorage:FindFirstChild("ActiveEvents")
	if activeEvents and activeEvents:FindFirstChild("UlanNgBalut") then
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

function Fn.isBenchPhaseActive()
	if Fn.isUlanActive() or Fn.isLiveEventOverrideActive() or State.christmasBusy then
		return false
	end
	return if State.fullAfkEnabled then (State.afkPhase == "Bench") else State.autoBenchPressEnabled
end

function Fn.isBenchUpgradeActive()
	if Fn.isUlanActive() or Fn.isLiveEventOverrideActive() or State.christmasBusy then
		return false
	end
	return if State.fullAfkEnabled then (State.afkPhase == "Bench" and State.autoUpgradeBenchEnabled) else State.autoUpgradeBenchEnabled
end

function Fn.isRollPhaseActive()
	if Fn.isLiveEventOverrideActive() or Fn.isNightOverrideActive() or State.christmasBusy or Fn.isUlanActive() then
		return false
	end
	return if State.fullAfkEnabled then (State.afkPhase == "Roll") else State.autoRollBuyEnabled
end

function Fn.isRollUpgradeActive()
	if Fn.isLiveEventOverrideActive() or Fn.isNightOverrideActive() or State.christmasBusy or Fn.isUlanActive() then
		return false
	end
	return if State.fullAfkEnabled then (State.afkPhase == "Roll" and State.autoUpgradeRollEnabled) else State.autoUpgradeRollEnabled
end

function Fn.isThrowPhaseActive()
	if Fn.isUlanActive() or Fn.isLiveEventOverrideActive() or State.christmasBusy then
		return false
	end
	if Fn.isNightActive() and State.autoThrowAtNightEnabled then
		if Fn.isNightVendorActive() and State.vendorBusy then
			return false
		end
		return true
	end
	return if State.fullAfkEnabled then (State.afkPhase == "Throw") else State.autoThrowEnabled
end

function Fn.isBenchFallbackActive()
	return Fn.isThrowPhaseActive() and State.fallbackBenchWhenNoBalut and (Fn.pickBestBalutTool() == nil)
end

function Fn.isAuto2xActive()
	return State.autoBenchPressEnabled or Fn.isBenchPhaseActive() or Fn.isBenchFallbackActive()
end

function Fn.fireProximityPrompt(prompt)
	if not prompt or not prompt.Parent then
		return
	end
	local hold = 0.45
	pcall(function()
		hold = math.max(0.4, (prompt.HoldDuration or 0.4) + 0.05)
	end)
	if typeof(fireproximityprompt) == "function" then
		pcall(fireproximityprompt, prompt, hold)
		return
	end
	pcall(function()
		prompt:InputHoldBegin()
	end)
	task.wait(hold)
	pcall(function()
		prompt:InputHoldEnd()
	end)
end

function Fn.interactWithWorldTarget(targetObj, part, prompt)
	local acted = false
	if prompt and prompt.Parent and prompt.Enabled then
		Fn.fireProximityPrompt(prompt)
		acted = true
	end

	local clickDetector = (targetObj and targetObj:FindFirstChildWhichIsA("ClickDetector", true))
		or (part and part:FindFirstChildWhichIsA("ClickDetector", true))
	if clickDetector and typeof(fireclickdetector) == "function" then
		pcall(fireclickdetector, clickDetector)
		acted = true
	end

	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local touchTransmitter = (targetObj and targetObj:FindFirstChildWhichIsA("TouchTransmitter", true))
		or (part and part:FindFirstChildWhichIsA("TouchTransmitter", true))
	if touchTransmitter and root and typeof(firetouchinterest) == "function" then
		local touchPart = touchTransmitter.Parent
		if touchPart and touchPart:IsA("BasePart") then
			pcall(function()
				firetouchinterest(root, touchPart, 0)
				task.wait(0.05)
				firetouchinterest(root, touchPart, 1)
			end)
			acted = true
		end
	end

	return acted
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
	restoreExecutorIdentity()
	while isAlive() do
		if Nav.active and Nav.goalPos then
			local now = os.clock()
			if now > Nav.leaseUntil then
				Fn.clearNav()
				task.wait(0.05)
				continue
			end

			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not (character and humanoid and root and humanoid.Health > 0) then
				task.wait(0.08)
				continue
			end

			local goal = Nav.goalPos
			local distToGoal = (root.Position - goal).Magnitude
			if distToGoal <= Nav.stopRange then
				Fn.clearNav()
				task.wait(0.05)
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
					if stalledFor >= 0.9 and now - Nav.lastJumpAt >= 0.9 then
						Nav.lastJumpAt = now
						humanoid.Jump = true
					end
					if stalledFor >= 1.45 and not Nav.computing and (now - Nav.lastRecomputeAt >= 1.2) then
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
				if now - Nav.lastRecomputeAt >= 1.5 and distToGoal > 9.5 then
					dispatchAsyncPath(Nav.navGen, root.Position, goal)
				end
			end

			if desiredMovePos then
				local targetChanged = (Nav.lastMoveTarget == nil) or ((Nav.lastMoveTarget - desiredMovePos).Magnitude > 0.75)
				if targetChanged or (now - Nav.lastMoveIssuedAt >= 2.0) then
					Nav.lastMoveTarget = desiredMovePos
					Nav.lastMoveIssuedAt = now
					humanoid:MoveTo(desiredMovePos)
				end
			end
		end
		task.wait(0.05)
	end
end)

function Fn.stepWalkTo(targetPos, stopRange, owner, priority)
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and humanoid.Health > 0) then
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

function Fn.walkToPositionBlocking(targetPos, stopRange, maxSeconds, cancelCheck, onProgress)
	local deadline = os.clock() + maxSeconds

	while isAlive() and os.clock() < deadline do
		if cancelCheck and cancelCheck() then
			Fn.stopWalk("BlockingWalk")
			return false
		end

		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (humanoid and root and humanoid.Health > 0) then
			task.wait(0.15)
			continue
		end

		local dist = (root.Position - targetPos).Magnitude
		if dist <= stopRange then
			Fn.stopWalk("BlockingWalk")
			return true
		end

		if onProgress then
			onProgress(dist)
		end

		Fn.stepWalkTo(targetPos, stopRange, "BlockingWalk", 100)
		task.wait(0.1)
	end

	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	Fn.stopWalk("BlockingWalk")
	return root ~= nil and (root.Position - targetPos).Magnitude <= stopRange
end

function Fn.invokeRemoteByName(remoteName, ...)
	local args = { ... }
	if Mod.NetModule and typeof(Mod.NetModule.Invoke) == "function" then
		local okMod, resMod = pcall(function()
			return Mod.NetModule:Invoke(remoteName, table.unpack(args))
		end)
		if okMod then
			return true, resMod
		end
	end
	local rf = NetFolder:FindFirstChild("RF/" .. remoteName)
	if rf and rf:IsA("RemoteFunction") then
		return pcall(rf.InvokeServer, rf, table.unpack(args))
	end
	local re = NetFolder:FindFirstChild("RE/" .. remoteName)
	if re and re:IsA("RemoteEvent") then
		local ok = pcall(function()
			re:FireServer(table.unpack(args))
		end)
		return ok, nil
	end
	return false, nil
end

function Fn.fireRemoteByName(remoteName, ...)
	local args = { ... }
	if Mod.NetModule and typeof(Mod.NetModule.RemoteEvent) == "function" then
		local okMod = pcall(function()
			Mod.NetModule:RemoteEvent(remoteName):FireServer(table.unpack(args))
		end)
		if okMod then
			return true
		end
	end
	local re = NetFolder:FindFirstChild("RE/" .. remoteName)
	if re and re:IsA("RemoteEvent") then
		return pcall(function()
			re:FireServer(table.unpack(args))
		end)
	end
	return false
end

function Fn.updateChristmasStatus(detail)
	if detail then
		State.christmasStatusLabel = detail
	end
	Status.christmas:Set(string.format(
		"%s | Presents: %d | Rewards: %d",
		State.christmasStatusLabel,
		Counts.christmasPresents,
		Counts.christmasRewards
	))
end

local OpenedChristmasRefs = setmetatable({}, { __mode = "k" })
local HookedUlanRemotes = {}
local HookedSantaFolders = setmetatable({}, { __mode = "k" })
local SantaWatcherStarted = false
local SantaWakeSignal = false

function Fn.getSantaGiftsFolder()
	local santaCfg = Mod.SantaConfig or (typeof(Mod.ChristmasConfigs) == "table" and Mod.ChristmasConfigs["SantaConfig"])
	local folderName = (typeof(santaCfg) == "table" and safeGet(santaCfg, "FOLDER")) or "SantaGifts"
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

	local santaCfg = Mod.SantaConfig or (typeof(Mod.ChristmasConfigs) == "table" and Mod.ChristmasConfigs["SantaConfig"])
	local lifetime = (typeof(santaCfg) == "table" and safeGet(santaCfg, "LIFETIME")) or 45
	local now = Workspace:GetServerTimeNow()

	for _, child in ipairs(santaFolder:GetChildren()) do
		local part = if child:IsA("BasePart")
			then child
			elseif child:IsA("Model") then (child.PrimaryPart or child:FindFirstChildWhichIsA("BasePart", true))
			else nil
		if part and (not sessionSkipped or not sessionSkipped[part]) and not Fn.isSantaGiftOpened(part) then
			local landTime = Fn.getSantaGiftLandTime(part)
			if landTime == 0 or now < landTime + lifetime + 2 then
				local prompt = child:FindFirstChildOfClass("ProximityPrompt") or child:FindFirstChildWhichIsA("ProximityPrompt", true)
				table.insert(targets, {
					obj = child,
					part = part,
					prompt = prompt,
					landTime = landTime,
					kind = "present",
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
		if not isAlive() or not State.autoChristmasWorldEnabled then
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
		if Fn.updateChristmasStatus then
			Fn.updateChristmasStatus(string.format("Walking to present (%d studs)...", math.floor(dist)))
		end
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

	local santaCfg = Mod.SantaConfig or (typeof(Mod.ChristmasConfigs) == "table" and Mod.ChristmasConfigs["SantaConfig"])
	local holdDur = (typeof(santaCfg) == "table" and safeGet(santaCfg, "HOLD_DURATION")) or prompt.HoldDuration or 0.4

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

		local santaCfg = Mod.SantaConfig or (typeof(Mod.ChristmasConfigs) == "table" and Mod.ChristmasConfigs["SantaConfig"])
		local actDist = (typeof(santaCfg) == "table" and safeGet(santaCfg, "ACTIVATION_DISTANCE")) or 11
		local stopRange = math.max(4.5, actDist - 4.5)

		while isAlive() and State.autoChristmasWorldEnabled do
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

			if not isAlive() or not State.autoChristmasWorldEnabled then
				break
			end
			if not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
				continue
			end

			local waitUntil = target.landTime + 0.15
			while isAlive() and State.autoChristmasWorldEnabled and target.part.Parent and not Fn.isSantaGiftOpened(target.part) do
				local remFall = waitUntil - Workspace:GetServerTimeNow()
				if remFall <= 0 then
					break
				end
				if Fn.updateChristmasStatus then
					Fn.updateChristmasStatus(string.format("Waiting for present to land (%.1fs)...", remFall))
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
					if not isAlive() or not State.autoChristmasWorldEnabled or not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
						break
					end
					if Fn.updateChristmasStatus then
						Fn.updateChristmasStatus("Opening present...")
					end
					Fn.triggerSantaPrompt(target.part, target.prompt, attempt)
					task.wait(0.2)
					if Fn.isSantaGiftOpened(target.part) then
						break
					end
				end

				if Fn.isSantaGiftOpened(target.part) then
					collected += 1
					Counts.christmasPresents += 1
					if Fn.updateChristmasStatus then
						Fn.updateChristmasStatus("Opened present!")
					end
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
		local santaCfg = Mod.SantaConfig or (typeof(Mod.ChristmasConfigs) == "table" and Mod.ChristmasConfigs["SantaConfig"])
		local folderName = (typeof(santaCfg) == "table" and safeGet(santaCfg, "FOLDER")) or "SantaGifts"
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
				if State.autoChristmasWorldEnabled and not State.christmasBusy and isAlive() then
					if SantaWakeSignal or #Fn.findChristmasWorldTargets() > 0 then
						SantaWakeSignal = false
						Fn.collectChristmasWorldTargets()
					end
				end
			end)
			task.wait(0.35)
		end
		SantaWatcherStarted = false
	end)
end

function Fn.discoverChristmasRemotes()
	return cacheGet("christmasRemotes", 15.0, function()
		local info = {
			simbangStatus = "SimbangStatus",
			simbangClaim = "SimbangClaim",
			aguinaldoClaim = {},
			carolerRemotes = {},
			genericClaims = {},
		}

		local rc = typeof(Mod.RemoteConfig) == "table" and Mod.RemoteConfig or nil
		if rc then
			local sg = safeGet(rc, "Pasko") or safeGet(rc, "SimbangGabi")
			if typeof(sg) == "table" then
				local st = safeGet(sg, "SimbangStatus") or safeGet(sg, "GetStatus") or safeGet(sg, "Status")
				local cl = safeGet(sg, "SimbangClaim") or safeGet(sg, "Claim") or safeGet(sg, "ClaimDay")
				if typeof(st) == "table" and typeof(safeGet(st, "Name")) == "string" then
					info.simbangStatus = safeGet(st, "Name")
				end
				if typeof(cl) == "table" and typeof(safeGet(cl, "Name")) == "string" then
					info.simbangClaim = safeGet(cl, "Name")
				end
			end
		end

		for _, child in ipairs(NetFolder:GetChildren()) do
			local stripped = child.Name:gsub("^R[FE]/", "")
			local lower = string.lower(stripped)
			if lower:find("simbang") then
				if lower:find("status") or lower:find("get") then
					info.simbangStatus = stripped
				elseif lower:find("claim") then
					info.simbangClaim = stripped
				end
			elseif lower:find("aguinaldo") or lower:find("pamasko") then
				if not lower:find("status") and not lower:find("get") then
					addUniqueString(info.aguinaldoClaim, stripped)
				end
			elseif lower:find("carol") then
				if not lower:find("status") and not lower:find("get") then
					addUniqueString(info.carolerRemotes, stripped)
				end
			elseif (lower:find("christmas") or lower:find("xmas") or lower:find("santa") or lower:find("pasko") or lower:find("advent"))
				and (lower:find("claim") or lower:find("redeem") or lower:find("open")) then
				addUniqueString(info.genericClaims, stripped)
			end
		end

		return info
	end)
end

function Fn.claimAllChristmasRewards()
	local info = Fn.discoverChristmasRemotes()
	local claimedAny = false

	local okStatus, status = Fn.invokeRemoteByName(info.simbangStatus)
	if okStatus and typeof(status) == "table" then
		if status.CanClaim == true and status.Claimed ~= true then
			local dayArg = status.Day or status.CurrentDay or status.Index
			local okClaim, resClaim = if dayArg ~= nil
				then Fn.invokeRemoteByName(info.simbangClaim, dayArg)
				else Fn.invokeRemoteByName(info.simbangClaim)
			if okClaim and resClaim ~= false then
				claimedAny = true
				Counts.christmasRewards += 1
				task.wait(0.2)
			end
		else
			local days = safeGet(status, "Days") or safeGet(status, "Tiers") or safeGet(status, "Rewards")
			if typeof(days) == "table" then
				for key, entry in pairs(days) do
					local canClaim = false
					local arg = key
					if typeof(entry) == "table" then
						canClaim = (entry.CanClaim == true or entry.Ready == true or entry.Claimable == true or entry.Unlocked == true)
							and entry.Claimed ~= true
						arg = entry.Day or entry.Index or entry.Id or key
					elseif typeof(entry) == "boolean" then
						canClaim = entry
					end
					if canClaim then
						local okClaim, resClaim = Fn.invokeRemoteByName(info.simbangClaim, arg)
						if okClaim and resClaim ~= false then
							claimedAny = true
							Counts.christmasRewards += 1
							task.wait(0.2)
						end
					end
				end
			end
		end
	end

	for _, remName in ipairs(info.aguinaldoClaim) do
		local ok, res = Fn.invokeRemoteByName(remName)
		if ok and res ~= false and res ~= nil then
			claimedAny = true
			Counts.christmasRewards += 1
			task.wait(0.2)
		end
	end

	for _, remName in ipairs(info.genericClaims) do
		local ok, res = Fn.invokeRemoteByName(remName)
		if ok and res ~= false and res ~= nil then
			claimedAny = true
			Counts.christmasRewards += 1
			task.wait(0.2)
		end
	end

	if claimedAny then
		Fn.updateChristmasStatus("Claimed rewards!")
	end
	return claimedAny
end

local ULAN_TIER_PRIORITY = {
	Bahaghari = 1,
	Regalo = 2,
	Ginto = 3,
	Pilak = 4,
	Balut = 5,
}

local function getUlanConfigValues()
	local cfg = Mod.UlanNgBalutConfig
	if not cfg then
		local ok, mod = pcall(function()
			local shared = ReplicatedStorage:FindFirstChild("Shared")
			local configs = shared and shared:FindFirstChild("Configs")
			local events = configs and configs:FindFirstChild("Events")
			local target = events and events:FindFirstChild("UlanNgBalutConfig")
			return target and require(target) or nil
		end)
		if ok and typeof(mod) == "table" then
			Mod.UlanNgBalutConfig = mod
			cfg = mod
		end
	end
	local pickupRadius = (typeof(cfg) == "table" and safeGet(cfg, "PICKUP_RADIUS")) or 7
	local lifetime = (typeof(cfg) == "table" and safeGet(cfg, "LIFETIME")) or 16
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
	if id == nil then
		return
	end
	ActiveUlanDrops[tostring(id)] = nil
end

local function isUlanEventRunning()
	local activeEvents = ReplicatedStorage:FindFirstChild("ActiveEvents")
	return activeEvents ~= nil and activeEvents:FindFirstChild("UlanNgBalut") ~= nil
end

local function fireOrInvokeNet(remoteName, ...)
	if not remoteName or remoteName == "" then
		return false, nil
	end
	local rf = NetFolder:FindFirstChild("RF/" .. remoteName) or NetFolder:FindFirstChild(remoteName)
	if rf and rf:IsA("RemoteFunction") then
		return pcall(rf.InvokeServer, rf, ...)
	end
	local re = NetFolder:FindFirstChild("RE/" .. remoteName) or NetFolder:FindFirstChild(remoteName)
	if re and re:IsA("RemoteEvent") then
		local ok, err = pcall(re.FireServer, re, ...)
		return ok, err
	end
	return false, nil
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
			if typeof(cDef) == "table" and cDef.Name then info.catch = cDef.Name end
			if typeof(gDef) == "table" and gDef.Name then info.getDrops = gDef.Name end
			if typeof(dDef) == "table" and dDef.Name then info.drop = dDef.Name end
			if typeof(rDef) == "table" and rDef.Name then info.caught = rDef.Name end
		end

		return info
	end)
end

local function setupUlanListeners()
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

Fn.setupUlanListeners = setupUlanListeners

function Fn.catchUlanDrops()
	if not State.autoUlanCatchEnabled or not isAlive() then
		return 0
	end

	setupUlanListeners()

	if not isUlanEventRunning() then
		table.clear(ActiveUlanDrops)
		return 0
	end

	local rem = discoverUlanRemotes()
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root) then
		return 0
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
	if os.clock() - (Timers.ulanPoll or 0) >= pollInterval then
		Timers.ulanPoll = os.clock()
		local ok, drops = fireOrInvokeNet(rem.getDrops)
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
	local serverRadius = (typeof(Mod.UlanNgBalutConfig) == "table" and safeGet(Mod.UlanNgBalutConfig, "SERVER_RADIUS")) or 18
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
				fireOrInvokeNet(rem.catch, drop.rawId)
				caught += 1
				Counts.ulanCaught = (Counts.ulanCaught or 0) + 1
				if drop.askCount >= 4 then
					ActiveUlanDrops[k] = nil
				end
			end
		end
	end

	if bestDrop and typeof(bestDrop.pos) == "Vector3" then
		local flatDist = ((root.Position - bestDrop.pos) * Vector3.new(1, 0, 1)).Magnitude
		if flatDist > (pickupRadius * 0.65) then
			if humanoid.Sit then
				humanoid.Sit = false
			end
			humanoid:MoveTo(Vector3.new(bestDrop.pos.X, root.Position.Y, bestDrop.pos.Z))
		end
	end

	return caught
end

function Fn.claimFreeGiftsReady()
	local claimed = 0
	local statusName = "FreeGiftsGetStatus"
	local spinName = "FreeGiftsSpin"
	local fg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "FreeGifts")
	if typeof(fg) == "table" then
		local st = safeGet(fg, "GetStatus")
		local sp = safeGet(fg, "Spin")
		if typeof(st) == "table" and typeof(safeGet(st, "Name")) == "string" then
			statusName = safeGet(st, "Name")
		end
		if typeof(sp) == "table" and typeof(safeGet(sp, "Name")) == "string" then
			spinName = safeGet(sp, "Name")
		end
	end
	local ok, status = Fn.invokeRemoteByName(statusName)
	if not ok or typeof(status) ~= "table" then
		return 0
	end
	local tiers = status.Tiers or status
	if typeof(tiers) ~= "table" then
		return 0
	end
	for tierIdx, tierInfo in pairs(tiers) do
		if not isAlive() or not State.autoFreeGiftsEnabled then
			break
		end
		local remaining = 0
		if typeof(tierInfo) == "table" then
			remaining = tierInfo.RemainingSeconds or tierInfo.Remaining or 0
		elseif typeof(tierInfo) == "number" then
			remaining = tierInfo
		end
		local idx = if typeof(tierIdx) == "number" then tierIdx else tonumber(tierIdx)
		if remaining <= 0 and idx then
			local spinOk = Fn.invokeRemoteByName(spinName, idx)
			if spinOk then
				claimed += 1
				task.wait(0.35)
			end
		end
	end
	return claimed
end

function Fn.claimDailyReward()
	local statusName = "GetDailyRewardsStatus"
	local claimName = "ClaimDailyReward"
	local dr = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "DailyRewards")
	if typeof(dr) == "table" then
		local st = safeGet(dr, "GetStatus")
		local cl = safeGet(dr, "Claim") or safeGet(dr, "ClaimReward")
		if typeof(st) == "table" and typeof(safeGet(st, "Name")) == "string" then
			statusName = safeGet(st, "Name")
		end
		if typeof(cl) == "table" and typeof(safeGet(cl, "Name")) == "string" then
			claimName = safeGet(cl, "Name")
		end
	end

	local ok, status = Fn.invokeRemoteByName(statusName)
	if not ok or typeof(status) ~= "table" then
		return false
	end
	local can = status.CanClaim == true or status.Ready == true or status.Claimable == true or status.Available == true
	if status.ClaimedToday == false and status.Claimed ~= true then
		can = true
	end
	if not can and typeof(status.RemainingSeconds) == "number" and status.RemainingSeconds <= 0 then
		can = true
	end
	if can then
		local dayArg = status.Day or status.CurrentDay or status.Index
		local ok2, res2 = if dayArg ~= nil
			then Fn.invokeRemoteByName(claimName, dayArg)
			else Fn.invokeRemoteByName(claimName)
		return ok2 and res2 ~= false
	end
	return false
end

function Fn.claimOfflineEarnings()
	local statusName = "GetOfflineEarningsStatus"
	local claimName = "ClaimOfflineEarnings"
	local oe = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "OfflineEarnings")
	if typeof(oe) == "table" then
		local st = safeGet(oe, "GetStatus")
		local cl = safeGet(oe, "Claim")
		if typeof(st) == "table" and typeof(safeGet(st, "Name")) == "string" then
			statusName = safeGet(st, "Name")
		end
		if typeof(cl) == "table" and typeof(safeGet(cl, "Name")) == "string" then
			claimName = safeGet(cl, "Name")
		end
	end

	local ok, status = Fn.invokeRemoteByName(statusName)
	if not ok or typeof(status) ~= "table" then
		return false
	end
	if status.CanClaim == false then
		return false
	end
	local amount = status.Cash or status.Amount or status.Earnings or status.Value
	if status.CanClaim ~= true and (typeof(amount) ~= "number" or amount <= 0) then
		return false
	end
	local ok2, res2 = Fn.invokeRemoteByName(claimName)
	return ok2 and res2 ~= false
end

function Fn.claimAnimalIndex()
	local statusName = "GetIndexStatus"
	local claimAllName = "ClaimAllAnimalRewards"
	local claimName = "ClaimAnimalReward"
	local ai = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "AnimalIndex")
	if typeof(ai) == "table" then
		local st = safeGet(ai, "GetStatus")
		local ca = safeGet(ai, "ClaimAll")
		local cl = safeGet(ai, "Claim") or safeGet(ai, "ClaimReward")
		if typeof(st) == "table" and typeof(safeGet(st, "Name")) == "string" then
			statusName = safeGet(st, "Name")
		end
		if typeof(ca) == "table" and typeof(safeGet(ca, "Name")) == "string" then
			claimAllName = safeGet(ca, "Name")
		end
		if typeof(cl) == "table" and typeof(safeGet(cl, "Name")) == "string" then
			claimName = safeGet(cl, "Name")
		end
	end

	local claimed = 0
	local okAll, resAll = Fn.invokeRemoteByName(claimAllName)
	if okAll and resAll ~= false and resAll ~= nil then
		claimed += 1
	end
	local okSt, status = Fn.invokeRemoteByName(statusName)
	if okSt and typeof(status) == "table" then
		local list = status.Claimable or status.Ready or status.Animals or status.Rewards or status
		if typeof(list) == "table" then
			for key, entry in pairs(list) do
				if not isAlive() or not State.autoIndexClaimEnabled then
					break
				end
				local can = false
				local id = key
				if typeof(entry) == "boolean" then
					can = entry
				elseif typeof(entry) == "table" then
					can = entry.CanClaim == true or entry.Ready == true or entry.Claimable == true or entry.Completed == true
					id = entry.Id or entry.Name or entry.Animal or key
				end
				if can then
					local ok, res = Fn.invokeRemoteByName(claimName, id)
					if ok and res ~= false then
						claimed += 1
						task.wait(0.15)
					end
				end
			end
		end
	end
	return claimed
end

function Fn.setLuckyThrow(enabled)
	Fn.fireRemoteByName("SetLuckyThrow", enabled == true)
end

function Fn.ensureLuckyThrowOn()
	if not State.autoLuckyThrowEnabled then
		return
	end
	if LocalPlayer:GetAttribute("LuckyThrowOn") ~= true then
		Fn.setLuckyThrow(true)
	end
end

function Fn.claimGroupRewards()
	local statusName = "GetStatus"
	local claimName = "ClaimReward"
	local gr = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "GroupRewards")
	if typeof(gr) == "table" then
		local st = safeGet(gr, "GetStatus")
		local cl = safeGet(gr, "ClaimReward")
		if typeof(st) == "table" and typeof(safeGet(st, "Name")) == "string" then
			statusName = safeGet(st, "Name")
		end
		if typeof(cl) == "table" and typeof(safeGet(cl, "Name")) == "string" then
			claimName = safeGet(cl, "Name")
		end
	end
	local ok = Fn.invokeRemoteByName(statusName)
	if not ok then
		return false
	end
	local ok2 = Fn.invokeRemoteByName(claimName)
	return ok2
end

function Fn.redeemCode(code)
	if typeof(code) ~= "string" or code == "" then
		return false
	end
	local ok, res = Fn.invokeRemoteByName("RedeemCode", code)
	return ok and res ~= false
end

function Fn.isSkipActive()
	return State.skipThrowEnabled == true
end

function Fn.syncSkipSetting()
	local shouldSkip = Fn.isSkipActive()
	if typeof(Mod.SkipSetting) == "table" then
		if shouldSkip and not State.appliedSkipActive then
			pcall(function()
				if typeof(Mod.SkipSetting.IsEnabled) == "function" then
					State.savedSkipSetting = Mod.SkipSetting.IsEnabled()
				end
			end)
		end
		if shouldSkip ~= State.appliedSkipActive then
			State.appliedSkipActive = shouldSkip
			Fn.syncThrowSkipTimers(shouldSkip)
			pcall(function()
				if typeof(Mod.SkipSetting.SetEnabled) == "function" then
					if shouldSkip then
						Mod.SkipSetting.SetEnabled(true)
					else
						Mod.SkipSetting.SetEnabled(State.savedSkipSetting == true)
					end
				end
			end)
		end
	elseif shouldSkip ~= State.appliedSkipActive then
		State.appliedSkipActive = shouldSkip
		Fn.syncThrowSkipTimers(shouldSkip)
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

function Fn.getCash()
	local mantissa = LocalPlayer:GetAttribute("CashMantissa")
	local exponent = LocalPlayer:GetAttribute("CashExponent")
	if typeof(mantissa) == "number" and typeof(exponent) == "number" then
		return mantissa * (10 ^ exponent)
	end
	return 0
end

function Fn.getPlayerLevel()
	local lv = PlayerData:FindFirstChild("Level")
	return if lv and lv:IsA("ValueBase") then lv.Value else 1
end

function Fn.getPlayerRebirths()
	local rb = PlayerData:FindFirstChild("Rebirths")
	return if rb and rb:IsA("ValueBase") then rb.Value else 0
end

function Fn.getPullUpBarLevel()
	local level = PlayerData:FindFirstChild("PullUpBarLevel")
	return if level and level:IsA("ValueBase") then level.Value else 0
end

function Fn.getCurrentBenchXpPerSec()
	local level = Fn.getPullUpBarLevel()
	local levels = typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "Levels")
	local levelCfg = typeof(levels) == "table" and safeGet(levels, level)
	local baseXp = (typeof(levelCfg) == "table" and safeGet(levelCfg, "XpPerSecond")) or 0
	if PullUpBarX2Active.Value then
		return baseXp * Data.X2_MULTIPLIER
	end
	return baseXp
end

function Fn.getX2TelemetryLabel()
	if not OnPullUpBar.Value then
		return if Fn.isAuto2xActive() then "2x: Armed" else "2x: Idle"
	end
	local now = os.clock()
	if PullUpBarX2Active.Value then
		local remaining = math.max(0, Data.X2_DURATION - (now - Timers.x2ActivatedAt))
		return string.format("2x ACTIVE (%.1fs)", remaining)
	end
	local x2Btn = Fn.getX2Button()
	if x2Btn and x2Btn.Visible then
		return "2x READY!"
	end
	local refTime = if Timers.x2EndedAt > Timers.benchMountedAt then Timers.x2EndedAt else Timers.benchMountedAt
	local delayNeeded = if Timers.x2EndedAt > Timers.benchMountedAt then Data.X2_REAPPEAR_DELAY else Data.X2_FIRST_DELAY
	if refTime > 0 then
		local untilNext = math.max(0, delayNeeded - (now - refTime))
		if untilNext > 0 then
			return string.format("Next 2x: %.1fs", untilNext)
		end
	end
	return "2x: Waiting"
end

function Fn.updateOverviewStatus()
	local worldTag = if Fn.isNightActive() then "Night" else "Day"
	local activeEv = Fn.getActiveLiveEvent()
	if activeEv then
		worldTag ..= " (" .. activeEv .. ")"
	end

	local routine = "Idle"
	if State.christmasBusy then
		routine = "Christmas Presents"
	elseif Fn.isLiveEventOverrideActive() then
		routine = "Live Event (" .. tostring(activeEv) .. ")"
	elseif Fn.isNightVendorActive() and State.vendorBusy then
		routine = "Night Vendor"
	elseif Fn.isThrowPhaseActive() then
		routine = if Fn.isBenchFallbackActive() then "Throw (Bench Fallback)" else "Auto Throw"
	elseif Fn.isRollPhaseActive() then
		routine = "Auto Roll & Buy"
	elseif Fn.isBenchPhaseActive() then
		routine = "Auto Bench + 2x"
	elseif State.autoBenchPressEnabled then
		routine = "Manual 2x Armed"
	end

	Status.overview:Set(string.format(
		"Cash: $%s | Lv %d | Rebirths: %d | %s | Mode: %s",
		Fn.shortNum(Fn.getCash()),
		Fn.getPlayerLevel(),
		Fn.getPlayerRebirths(),
		worldTag,
		routine
	))
end

function Fn.updateAfkStatus(detail)
	local stateStr
	if Fn.isLiveEventOverrideActive() then
		stateStr = State.pendingEventLabel or ("Event: " .. tostring(Fn.getActiveLiveEvent()))
	elseif State.fullAfkEnabled then
		stateStr = detail or ("Phase: " .. State.afkPhase)
	else
		stateStr = "Full AFK: OFF"
	end
	Status.afk:Set(string.format(
		"%s | Rebirths: %d | AFK Claims: %d | Anti-AFK: %s",
		stateStr,
		Counts.rebirth,
		Counts.claimedAfk,
		if State.antiAfkEnabled then "ON" else "OFF"
	))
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

function Fn.updateBenchStatus()
	local benchState
	if State.christmasBusy then
		benchState = "Paused (Christmas)"
	elseif Fn.isLiveEventOverrideActive() then
		benchState = "Paused (Live Event)"
	elseif Fn.isNightOverrideActive() and not Fn.isBenchFallbackActive() then
		benchState = "Paused (Night)"
	elseif Fn.isBenchFallbackActive() then
		benchState = if OnPullUpBar.Value then "Training (Fallback)" else "Walking to Ring"
	elseif Fn.isThrowPhaseActive() or Fn.isRollPhaseActive() then
		benchState = if OnPullUpBar.Value then "Leaving Bench" else "Paused (Other Task)"
	elseif Fn.isBenchPhaseActive() then
		benchState = if OnPullUpBar.Value then "Training" else "Walking to Ring"
	elseif State.autoBenchPressEnabled then
		benchState = if OnPullUpBar.Value then "Manual Bench" else "Paused (Other Task)"
	else
		benchState = "Disabled"
	end

	local xpPerSec = Fn.getCurrentBenchXpPerSec()
	local x2Info = Fn.getX2TelemetryLabel()

	local upgState = "OFF"
	if Fn.isBenchUpgradeActive() then
		local level = Fn.getPullUpBarLevel()
		local maxLv = (typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "MAX_LEVEL")) or 19
		if level >= maxLv then
			upgState = "MAX"
		elseif State.benchUpgradePhase then
			upgState = State.benchUpgradePhase
		else
			local levels = typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "Levels")
			local nextLevel = typeof(levels) == "table" and safeGet(levels, level + 1)
			local cost = (typeof(nextLevel) == "table" and safeGet(nextLevel, "UpgradeCost")) or 0
			local pct = if cost > 0 then math.min(100, math.floor((Fn.getCash() / cost) * 100)) else 100
			upgState = string.format("Lv %d->%d (%d%%)", level, level + 1, pct)
		end
	end

	Status.bench:Set(string.format(
		"%s | %s XP/s | %s (%d clicks) | Upgrade: %s",
		benchState,
		Fn.shortNum(xpPerSec),
		x2Info,
		Counts.click,
		upgState
	))
end

function Fn.getSellPercent()
	local text = State.maxPetSellText
	if typeof(text) ~= "string" then
		return nil
	end
	local pct = tonumber(string.match(text, "^%s*(%d+%.?%d*)%s*%%%s*$"))
	if not pct then
		return nil
	end
	return math.clamp(pct, 0.01, 100)
end

function Fn.updatePetStatus(detail)
	if detail then
		State.petActionLabel = detail
	end
	local pct = Fn.getSellPercent()
	local ruleLabel = if pct
		then string.format("cheapest %s%%", Fn.shortNum(pct))
		else "$" .. Fn.shortNum(State.maxPetSellValue) .. "/s"
	Status.pet:Set(string.format(
		"%s | Equip: %s (%ds) | Sell: %s (%s) | Sold: %d | Fused: %d",
		State.petActionLabel,
		if State.autoEquipBestPetsEnabled then "ON" else "OFF",
		State.autoEquipInterval,
		ruleLabel,
		if State.autoSellPetsEnabled then "ON" else "OFF",
		Counts.soldPets,
		Counts.fusedPets
	))
end

function Fn.getRollStationPosition()
	return cacheGet("rollStation", 1.0, function()
		local plot = Fn.getOwnPlot()
		local functional = Workspace:FindFirstChild("Functional")
		local markers = functional and functional:FindFirstChild("BaseItemsSpawnCFrames")
		local digits = plot and plot.Name:match("%d+")
		local marker = digits and markers and markers:FindFirstChild(digits)
		local markerName = (typeof(Mod.FoodRollConfig) == "table" and safeGet(Mod.FoodRollConfig, "MARKER_NAME")) or "FoodRollCFrame"
		local rollMarker = marker and marker:FindFirstChild(markerName)
		if rollMarker and rollMarker:IsA("BasePart") then
			return rollMarker.Position
		end
		return nil
	end)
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

local function normalizeFoodEntry(food, fallbackName)
	if typeof(food) ~= "table" then
		return nil
	end
	local r = safeGet(food, "Rarity") or safeGet(food, "Tier")
	if typeof(r) == "string" and r ~= "" then
		Data.foodRarityMap[fallbackName] = r
		registerBalutRarity(r)
	end
	if safeGet(food, "Name") == nil then
		local copy = table.clone(food)
		copy.Name = fallbackName
		return copy
	end
	return food
end

function Fn.lookupFoodInfo(foodName)
	if typeof(foodName) ~= "string" or foodName == "" then
		return nil
	end
	if typeof(Mod.FoodConfig) == "table" then
		local getFn = safeGet(Mod.FoodConfig, "Get")
		if typeof(getFn) == "function" then
			local ok, food = pcall(getFn, foodName)
			if ok and typeof(food) == "table" and not isSignalLike(food) then
				return normalizeFoodEntry(food, foodName)
			end
		end
		local foods = safeGet(Mod.FoodConfig, "Foods")
		if typeof(foods) == "table" then
			local direct = safeGet(foods, foodName)
			if typeof(direct) == "table" and not isSignalLike(direct) then
				return normalizeFoodEntry(direct, foodName)
			end
		end
	end
	if Data.foodRarityMap[foodName] then
		return {
			Name = foodName,
			Rarity = Data.foodRarityMap[foodName],
			Price = Data.foodPriceMap[foodName] or 0,
		}
	end
	return nil
end

function Fn.shouldBuyFood(food, fallbackName)
	if typeof(food) ~= "table" then
		return false
	end
	if safeGet(food, "RobuxOnly") or safeGet(food, "EventOnly") or safeGet(food, "CreatorOnly") or safeGet(food, "Hidden") then
		return false
	end
	local price = safeGet(food, "Price") or 0
	if price <= 0 then
		return false
	end
	local fname = safeGet(food, "Name") or fallbackName
	local mode = State.rollBuyMode
	local isSpecific = (mode == "Specific Balut")
	local starterFood = typeof(Mod.FoodConfig) == "table" and safeGet(Mod.FoodConfig, "STARTER_FOOD")
	if fname == starterFood and not isSpecific then
		return false
	end

	if mode == "All Affordable" then
		return true
	elseif mode == "Specific Balut" then
		return fname == State.targetBalutName
	else
		local minRank = Fn.getBalutRarityRank(State.minBuyRarity)
		local foodRank = Fn.getBalutRarityRank(safeGet(food, "Rarity") or safeGet(food, "Tier"))
		return foodRank >= minRank
	end
end

function Fn.shouldBuyVendorFood(food, fallbackName)
	if typeof(food) ~= "table" then
		return false
	end
	if safeGet(food, "RobuxOnly") or safeGet(food, "EventOnly") or safeGet(food, "CreatorOnly") or safeGet(food, "Hidden") then
		return false
	end
	local price = safeGet(food, "Price") or 0
	if price <= 0 then
		return false
	end
	local fname = safeGet(food, "Name") or fallbackName
	if fname and State.vendorSoldOutItems[fname] then
		return false
	end

	local mode = State.vendorBuyMode
	if mode == "All Affordable" then
		return true
	elseif mode == "Specific Balut" then
		return fname == State.targetVendorBalutName
	else
		local minRank = Fn.getBalutRarityRank(State.minVendorRarity)
		local foodRank = Fn.getBalutRarityRank(safeGet(food, "Rarity") or safeGet(food, "Tier"))
		return foodRank >= minRank
	end
end

function Fn.updateRollStatus(overrideLabel)
	local label = overrideLabel or State.pendingRollLabel
	if not label then
		if State.christmasBusy then
			label = "Paused (Christmas active)"
		elseif Fn.isLiveEventOverrideActive() then
			label = "Paused (Live Event active)"
		elseif Fn.isNightOverrideActive() then
			label = "Paused (Night active)"
		elseif not Fn.isRollPhaseActive() then
			label = if Fn.isRollUpgradeActive() then "Upgrading roll stats (idle)" else "Disabled"
		elseif Fn.isThrowPhaseActive() then
			label = "Paused (Throw active)"
		else
			label = "Ready"
		end
	end
	Status.roll:Set(string.format("%s | Rolls: %d | Bought: %d", label, Counts.roll, Counts.bought))
end

function Fn.updateVendorStatus(overrideLabel)
	local label = overrideLabel or State.pendingVendorLabel
	if not label then
		if not State.autoBuyVendorEnabled then
			label = "Disabled"
		elseif not Fn.isNightActive() then
			label = "Waiting for Night..."
		elseif State.vendorNightDone then
			label = "Stock bought (done for tonight)"
		else
			label = "Checking in-stock items..."
		end
	end
	Status.vendor:Set(string.format("%s | Bought: %d", label, Counts.vendorBought))
end

function Fn.getUpgradeTargetPosition()
	local plot = Fn.getOwnPlot()
	local setup = plot and plot:FindFirstChild("ClientPullUpBarSetup")
	local pad = setup and setup:FindFirstChild("UpgradeBarPad")
	local button = pad and pad:FindFirstChild("Button")
	if button and button:IsA("BasePart") then
		return button.Position
	end

	local barMarker = Fn.getPullUpBarMarker()
	if barMarker then
		return (barMarker.CFrame * CFrame.new(Data.BENCH_UPGRADE_OFFSET)).Position
	end
	return nil
end

function Fn.getUpgradeCost()
	local level = Fn.getPullUpBarLevel()
	local maxLv = (typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "MAX_LEVEL")) or 19
	if level <= 0 or level >= maxLv then
		return nil
	end
	local levels = typeof(Mod.PullUpBarConfig) == "table" and safeGet(Mod.PullUpBarConfig, "Levels")
	local nextLevel = typeof(levels) == "table" and safeGet(levels, level + 1)
	return typeof(nextLevel) == "table" and safeGet(nextLevel, "UpgradeCost") or nil
end

function Fn.canAffordUpgrade()
	local cost = Fn.getUpgradeCost()
	return typeof(cost) == "number" and Fn.getCash() >= cost
end

function Fn.updateThrowStatus(stateLabel)
	Fn.syncSkipSetting()
	local throwPhase = (typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle"
	local label = stateLabel or State.pendingThrowLabel
	if not label then
		if not Fn.isThrowPhaseActive() then
			if State.christmasBusy then
				label = "Paused (Christmas)"
			elseif Fn.isLiveEventOverrideActive() then
				label = "Paused (Live Event)"
			elseif Fn.isNightVendorActive() and State.vendorBusy then
				label = "Paused (Night Vendor)"
			else
				label = "Disabled"
			end
		else
			local isNight = Fn.isNightActive()
			local modePrefix = if isNight
				then (if State.throwBestAtNightEnabled then "[NIGHT: Best] " else string.format("[NIGHT: >=%s] ", State.minDayThrowRarity))
				else string.format("[DAY: >=%s] ", State.minDayThrowRarity)
			label = modePrefix .. tostring(throwPhase) .. (if State.skipThrowEnabled then " (Skip ON)" else " (Skip OFF)")
		end
	end

	local lastStr = ""
	if State.lastLandedLuck then
		lastStr = string.format(" | Last: %.2fx%s", State.lastLandedLuck, if State.lastLandedRecord then " [NEW]" else "")
	end

	Status.throw:Set(string.format("%s | Throws: %d%s", label, Counts.throw, lastStr))
end

function Fn.resolveClickBox(obj)
	local current = obj
	local parent = current.Parent
	while parent and parent:IsA("GuiObject") do
		if parent:IsA("GuiButton") then
			return parent
		end
		if parent.AbsoluteSize.X > 120 and parent.AbsoluteSize.X < 280 and parent.AbsoluteSize.Y > 24 and parent.AbsoluteSize.Y < 130 then
			current = parent
		end
		parent = parent.Parent
	end
	return current
end

function Fn.fireGuiButton(obj)
	local clickObj = Fn.resolveClickBox(obj)

	for _, candidate in ipairs({ clickObj, obj }) do
		if candidate:IsA("GuiButton") then
			if typeof(firesignal) == "function" then
				pcall(firesignal, candidate.Activated)
				pcall(firesignal, candidate.MouseButton1Click)
				pcall(firesignal, candidate.MouseButton1Down)
				pcall(firesignal, candidate.MouseButton1Up)
			end
			if typeof(getconnections) == "function" then
				for _, sig in ipairs({ candidate.Activated, candidate.MouseButton1Click, candidate.MouseButton1Down, candidate.MouseButton1Up }) do
					local ok, conns = pcall(getconnections, sig)
					if ok and typeof(conns) == "table" then
						for _, conn in ipairs(conns) do
							if conn.Function then
								pcall(task.spawn, conn.Function)
							end
						end
					end
				end
			end
		end
	end

	local pos = clickObj.AbsolutePosition
	local size = clickObj.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		local inset = GuiService:GetGuiInset()
		local cx = pos.X + size.X * 0.5 + inset.X
		local cy = pos.Y + size.Y * 0.5 + inset.Y
		pcall(function()
			VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, true, game, 1)
			task.wait(0.03)
			VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, false, game, 1)
		end)
	end
end

function Fn.clickGuiTarget(target)
	if target:IsA("GuiButton") then
		Fn.fireGuiButton(target)
		return
	end
	for _, desc in ipairs(target:GetDescendants()) do
		if desc:IsA("GuiButton") and desc.Visible then
			Fn.fireGuiButton(desc)
			return
		end
	end
	Fn.fireGuiButton(target)
end

function Fn.pressEggHatchContinue()
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local eggGui = playerGui and playerGui:FindFirstChild("EggHatch")
	if not eggGui or not eggGui:IsA("ScreenGui") or not eggGui.Enabled then
		return
	end

	local press = eggGui:FindFirstChild("Press")
	if press and press:IsA("GuiObject") then
		Fn.clickGuiTarget(press)
	end
end

function Fn.getBalutToolInfo(tool)
	if not (tool and tool:IsA("Tool") and tool:GetAttribute("SeedTool")) then
		return nil
	end
	local foodName = tool:GetAttribute("FoodName")
	if typeof(foodName) ~= "string" or foodName == "" then
		foodName = tool.Name
	end

	local rarity = Data.foodRarityMap[foodName]
	if not rarity then
		local info = Fn.lookupFoodInfo(foodName)
		if typeof(info) == "table" then
			rarity = safeGet(info, "Rarity") or safeGet(info, "Tier")
		end
	end
	if not rarity then
		for _, attrName in ipairs({ "Rarity", "FoodRarity", "Tier" }) do
			local attrVal = tool:GetAttribute(attrName)
			if typeof(attrVal) == "string" and attrVal ~= "" then
				rarity = attrVal
				Data.foodRarityMap[foodName] = attrVal
				break
			end
		end
	end
	rarity = rarity or "Common"

	local rank = Fn.getBalutRarityRank(rarity)
	local score = Data.foodScoreMap[foodName] or (rank * 100000000)

	return {
		tool = tool,
		name = foodName,
		rarity = rarity,
		rank = rank,
		score = score,
	}
end

function Fn.isBalutToolAllowed(tool)
	local info = Fn.getBalutToolInfo(tool)
	if not info then
		return false
	end
	local isNight = Fn.isNightActive()
	local enforceMin = (not isNight) or (not State.throwBestAtNightEnabled)
	if enforceMin then
		local minRank = Fn.getBalutRarityRank(State.minDayThrowRarity)
		if info.rank < minRank then
			return false
		end
	end
	if not isNoneOption(State.reserveBalutRarity) then
		local reserveRank = Fn.getBalutRarityRank(State.reserveBalutRarity)
		if info.rank >= reserveRank then
			return false
		end
	end
	return true
end

function Fn.pickBestBalutTool()
	local character = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local bestInfo = nil

	local isNight = Fn.isNightActive()
	local enforceMin = (not isNight) or (not State.throwBestAtNightEnabled)
	local minRank = if enforceMin
		then Fn.getBalutRarityRank(State.minDayThrowRarity)
		else nil
	local reserveRank = if isNoneOption(State.reserveBalutRarity)
		then nil
		else Fn.getBalutRarityRank(State.reserveBalutRarity)

	for _, container in ipairs({ character, backpack }) do
		if container then
			for _, child in ipairs(container:GetChildren()) do
				local info = Fn.getBalutToolInfo(child)
				if info then
					local passesMin = (not minRank) or (info.rank >= minRank)
					local passesReserve = (not reserveRank) or (info.rank < reserveRank)
					if passesMin and passesReserve then
						if not bestInfo
							or info.rank > bestInfo.rank
							or (info.rank == bestInfo.rank and info.score > bestInfo.score) then
							bestInfo = info
						end
					end
				end
			end
		end
	end

	return if bestInfo then bestInfo.tool else nil, bestInfo
end

function Fn.handleRevealChoicesUi()
	local now = os.clock()
	if now - Timers.revealClick < 0.25 then
		return
	end

	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then
		return
	end

	local throwGui = playerGui:FindFirstChild("ThrowGui")
	local choices = throwGui and throwGui:FindFirstChild("Choices")
	local choicesVisible = choices and choices:IsA("GuiObject") and choices.Visible
	local phase = typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase") or nil

	if not choicesVisible and phase ~= "Reveal" and phase ~= "Landing" then
		return
	end

	local wantThrowAgain = Fn.isThrowPhaseActive() and (Fn.pickBestBalutTool() ~= nil)
	if not wantThrowAgain and not State.autoGoBackEnabled then
		return
	end

	local targetAction = if wantThrowAgain then "THROW AGAIN" else "GO BACK"
	local targetNodeName = if wantThrowAgain then "ThrowAgain" else "GoBack"

	if choicesVisible then
		local node = choices:FindFirstChild(targetNodeName) or choices:FindFirstChild("GoBack")
		if node and node:IsA("GuiObject") and node.Visible then
			Timers.revealClick = now
			Fn.clickGuiTarget(node)
			return
		end
	end

	for _, screenGui in ipairs(playerGui:GetChildren()) do
		if screenGui:IsA("ScreenGui") and screenGui.Enabled and screenGui.Name ~= "Rayfield" then
			for _, desc in ipairs(screenGui:GetDescendants()) do
				if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and desc.Visible then
					local upperText = string.upper(desc.Text or "")
					if upperText == targetAction or upperText == "GO BACK" then
						local allVisible = true
						local p = desc.Parent
						while p and p ~= screenGui do
							if p:IsA("GuiObject") and not p.Visible then
								allVisible = false
								break
							end
							p = p.Parent
						end
						if allVisible then
							Timers.revealClick = now
							Fn.clickGuiTarget(desc)
							return
						end
					end
				end
			end
		end
	end
end

function Fn.tryClickX2()
	if not Fn.isAuto2xActive() then
		return
	end
	if not OnPullUpBar.Value or PullUpBarX2Active.Value then
		return
	end

	local x2Button = Fn.getX2Button()
	if not x2Button or not x2Button.Visible then
		return
	end

	local now = os.clock()
	local minRetry = math.max(0.22, Data.X2_RETRY_DELAY - Data.X2_COOLDOWN_TOLERANCE - 0.15)
	if now - Timers.trigger < minRetry then
		return
	end

	Timers.trigger = now
	Counts.click += 1
	if Mod.RequestX2 then
		Mod.RequestX2:FireServer()
	end
	Fn.updateBenchStatus()
end

function Fn.ensureButtonHooked()
	local x2Button = Fn.getX2Button()
	if x2Button and x2Button ~= State.hookedButton then
		State.hookedButton = x2Button
		trackConnection(x2Button:GetPropertyChangedSignal("Visible"), function()
			Fn.updateBenchStatus()
			if x2Button.Visible then
				Fn.tryClickX2()
			end
		end)
	end
end

function Fn.getThrowPad()
	if typeof(Mod.ThrowWorld) == "table" and typeof(Mod.ThrowWorld.GetPad) == "function" then
		local ok, pad = pcall(Mod.ThrowWorld.GetPad)
		if ok and pad and pad:IsA("BasePart") then
			return pad
		end
	end
	local functional = Workspace:FindFirstChild("Functional")
	local padName = (typeof(Mod.ThrowConfig) == "table" and safeGet(Mod.ThrowConfig, "PAD_NAME")) or "ThrowPad"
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

local _vendorCache = { part = nil, prompt = nil, at = 0 }
function Fn.findVendorRoot()
	if _vendorCache.part and _vendorCache.prompt and (os.clock() - _vendorCache.at) < 15 then
		if _vendorCache.part.Parent and _vendorCache.prompt.Parent then
			return _vendorCache.part, _vendorCache.prompt
		end
	end
	local promptName = (typeof(Mod.NightMarketConfig) == "table" and safeGet(Mod.NightMarketConfig, "PROMPT_NAME")) or "VendorPrompt"
	for _, obj in ipairs(Workspace:GetDescendants()) do
		local ok, isPrompt = pcall(function()
			return obj:IsA("ProximityPrompt") and obj.Name == promptName
		end)
		if ok and isPrompt then
			local parent = obj.Parent
			if parent and parent:IsA("BasePart") then
				_vendorCache = { part = parent, prompt = obj, at = os.clock() }
				return parent, obj
			elseif parent and parent:IsA("Model") then
				local root = parent.PrimaryPart or parent:FindFirstChild("HumanoidRootPart") or parent:FindFirstChildWhichIsA("BasePart")
				_vendorCache = { part = root, prompt = obj, at = os.clock() }
				return root, obj
			end
		end
	end
	return nil, nil
end

local function findStationTargetUncached(kind)
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local rootPos = if root then root.Position else Vector3.zero

	if kind == "sell" then
		local hitboxTag = (typeof(Mod.Tags) == "table" and safeGet(Mod.Tags, "SellAnimalsHitbox")) or "SellAnimalsHitbox"
		local promptTag = (typeof(Mod.Tags) == "table" and safeGet(Mod.Tags, "SellAnimalsPrompt")) or "SellAnimalsPrompt"

		local closestHitbox = nil
		local closestDist = math.huge
		for _, inst in ipairs(CollectionService:GetTagged(hitboxTag)) do
			if inst:IsA("BasePart") then
				local d = (inst.Position - rootPos).Magnitude
				if d < closestDist then
					closestDist = d
					closestHitbox = inst
				end
			end
		end

		local closestPrompt = nil
		local closestPromptPart = nil
		local closestPromptDist = math.huge
		for _, inst in ipairs(CollectionService:GetTagged(promptTag)) do
			if inst:IsA("ProximityPrompt") then
				local parent = inst.Parent
				local part = if parent and parent:IsA("BasePart")
					then parent
					elseif parent and parent:IsA("Model") then (parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart"))
					else nil
				if part then
					local d = (part.Position - rootPos).Magnitude
					if d < closestPromptDist then
						closestPromptDist = d
						closestPrompt = inst
						closestPromptPart = part
					end
				end
			end
		end

		if closestHitbox then
			return closestHitbox, closestPrompt
		end
		if closestPromptPart then
			return closestPromptPart, closestPrompt
		end
	end

	local functional = Workspace:FindFirstChild("Functional")
	local openFrames = functional and functional:FindFirstChild("OpenFrames")

	if openFrames then
		if kind == "fuse" then
			local exact = openFrames:FindFirstChild(Data.FUSE_STATION_NAME)
			if exact and exact:IsA("BasePart") then
				return exact, exact:FindFirstChildWhichIsA("ProximityPrompt", true)
			end
		end
		for _, child in ipairs(openFrames:GetChildren()) do
			local lower = string.lower(child.Name)
			if (kind == "fuse" and lower:find("fuse")) or (kind == "sell" and lower:find("sell")) then
				local part = if child:IsA("BasePart")
					then child
					elseif child:IsA("Model") then (child.PrimaryPart or child:FindFirstChildWhichIsA("BasePart"))
					else nil
				if part then
					return part, part:FindFirstChildWhichIsA("ProximityPrompt", true)
				end
			end
		end
	end

	local bestPart = nil
	local bestPrompt = nil
	local bestScore = -1

	local function matchesKind(text)
		local lower = string.lower(text)
		if lower:find("food") or lower:find("balut") or lower:find("night") or lower:find("vendor") or lower:find("robux") then
			return 0
		end
		if kind == "fuse" then
			if lower:find("fuse") or lower:find("fusion") then
				return 3
			end
			if lower:find("combin") or lower:find("evolv") or lower:find("craft") then
				return 2
			end
		else
			if lower:find("sell") then
				return 3
			end
			if lower:find("merchant") or lower:find("trader") then
				return 2
			end
		end
		return 0
	end

	for _, obj in ipairs(Workspace:GetDescendants()) do
		pcall(function()
			if obj:IsA("ProximityPrompt") then
				local score = math.max(
					matchesKind(obj.Name),
					matchesKind(obj.ActionText or ""),
					matchesKind(obj.ObjectText or "")
				)
				if obj.Parent then
					score = math.max(score, matchesKind(obj.Parent.Name))
				end
				if score > bestScore then
					local parent = obj.Parent
					local part = if parent and parent:IsA("BasePart")
						then parent
						elseif parent and parent:IsA("Model") then (parent.PrimaryPart or parent:FindFirstChild("HumanoidRootPart") or parent:FindFirstChildWhichIsA("BasePart"))
						else nil
					if part then
						bestScore = score
						bestPart = part
						bestPrompt = obj
					end
				end
			elseif obj:IsA("BasePart") then
				local score = matchesKind(obj.Name)
				if obj.Parent then
					score = math.max(score, matchesKind(obj.Parent.Name))
				end
				if score > bestScore then
					bestScore = score
					bestPart = obj
					bestPrompt = obj:FindFirstChildWhichIsA("ProximityPrompt", true)
				end
			end
		end)
	end

	return bestPart, bestPrompt
end

function Fn.findStationTarget(kind)
	local rec = cacheGet("station:" .. kind, 4.0, function()
		local part, prompt = findStationTargetUncached(kind)
		return { part = part, prompt = prompt }
	end)
	return rec.part, rec.prompt
end

local _remoteCache = {}
function Fn.findCandidateRemotes(kind)
	local cached = _remoteCache[kind]
	if cached and (os.clock() - cached.at) < 45 and #cached.names > 0 then
		return cached.names
	end
	local candidates = {}
	local seen = {}

	local function addName(name)
		if typeof(name) == "string" and name ~= "" and not seen[name] then
			if NetFolder:FindFirstChild("RF/" .. name) or NetFolder:FindFirstChild("RE/" .. name) then
				seen[name] = true
				table.insert(candidates, name)
			end
		end
	end

	if typeof(Mod.RemoteConfig) == "table" then
		if kind == "fuse" then
			local fuseCfg = safeGet(Mod.RemoteConfig, "Fuse")
			local fp = typeof(fuseCfg) == "table" and safeGet(fuseCfg, "FusePets")
			if typeof(fp) == "table" then
				addName(safeGet(fp, "Name"))
			end
		else
			local invCfg = safeGet(Mod.RemoteConfig, "Inventory")
			local ss = typeof(invCfg) == "table" and safeGet(invCfg, "SellSelected")
			if typeof(ss) == "table" then
				addName(safeGet(ss, "Name"))
			end
			local animCfg = safeGet(Mod.RemoteConfig, "Animals")
			if typeof(animCfg) == "table" then
				for _, key in ipairs({ "SellSelected", "SellAnimals", "SellAnimal", "SellPets", "SellPet", "Sell" }) do
					local entry = safeGet(animCfg, key)
					if typeof(entry) == "table" then
						addName(safeGet(entry, "Name"))
					end
				end
			end
		end
	end

	for _, child in ipairs(NetFolder:GetChildren()) do
		local stripped = child.Name:gsub("^R[FE]/", "")
		local lower = string.lower(stripped)
		if kind == "fuse" then
			if lower:find("fuse") or lower:find("combine") or lower:find("merge") or lower:find("craft") or lower:find("evolv") then
				addName(stripped)
			end
		else
			if lower:find("sell") and not lower:find("food") and not lower:find("balut") then
				addName(stripped)
			end
		end
	end

	_remoteCache[kind] = { names = candidates, at = os.clock() }
	return candidates
end

function Fn.countRemainingPetIds(ids)
	local lookup = {}
	for _, id in ipairs(ids) do
		lookup[id] = true
	end
	local remaining = 0
	for _, pet in ipairs(Fn.collectPlayerPets()) do
		if lookup[pet.id] then
			remaining += 1
		end
	end
	return remaining
end

function Fn.tryApproachPetStation(kind)
	if Fn.isThrowPhaseActive() or Fn.isLiveEventOverrideActive() or State.christmasBusy then
		return false
	end
	local stationPart = Fn.findStationTarget(kind)
	if not stationPart then
		return false
	end
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and humanoid.Health > 0) then
		return false
	end

	local requiredRange = if kind == "fuse" then Data.FUSE_STATION_RANGE else Data.SELL_STATION_RANGE
	local sendRange = if kind == "sell"
		then math.max(requiredRange, (Data.SELL_MAX_DISTANCE or 30) - 3)
		else requiredRange

	local function distance()
		character = LocalPlayer.Character
		humanoid = character and character:FindFirstChildOfClass("Humanoid")
		root = character and character:FindFirstChild("HumanoidRootPart")
		if not (humanoid and root and humanoid.Health > 0) then
			return nil
		end
		return (root.Position - stationPart.Position).Magnitude
	end

	local d = distance()
	if d and d <= requiredRange then
		return true
	end

	State.petStationBusy = true
	Fn.updatePetStatus(if kind == "fuse" then "Walking to Fuse station..." else "Walking to Sell booth...")

	if OnPullUpBar.Value and Mod.StopTraining then
		Mod.StopTraining:FireServer()
		task.wait(0.45)
	end

	local startDist = d or 160
	local walkBudget = math.clamp(startDist / 10 + 12, 16, 45)
	local labelPrefix = if kind == "fuse" then "Walking to Fuse station" else "Walking to Sell booth"

	Fn.walkToPositionBlocking(
		stationPart.Position,
		requiredRange,
		walkBudget,
		function()
			return Fn.isThrowPhaseActive() or Fn.isLiveEventOverrideActive() or State.christmasBusy
		end,
		function(remDist)
			Fn.updatePetStatus(string.format("%s (%d studs)...", labelPrefix, math.floor(remDist)))
		end
	)

	d = distance()
	State.petStationBusy = false
	return d ~= nil and d <= sendRange
end

function Fn.executePetBatchAction(kind, batch, allowSingleFallback)
	if #batch == 0 then
		return false, 0
	end

	local cacheKey = if kind == "fuse" then "resolvedFuseMethod" else "resolvedSellMethod"
	local cached = State[cacheKey]

	local function buildSetMap(ids)
		local map = {}
		for _, id in ipairs(ids) do
			map[id] = true
		end
		return map
	end

	local function trySend(remoteName, mode, targetIds)
		local beforeCount = Fn.countRemainingPetIds(targetIds)
		if beforeCount == 0 then
			return false, 0
		end

		local ok, res
		if mode == "array" then
			ok, res = Fn.invokeRemoteByName(remoteName, table.clone(targetIds))
		elseif mode == "unpack" then
			ok, res = Fn.invokeRemoteByName(remoteName, table.unpack(targetIds))
		elseif mode == "set_map" then
			ok, res = Fn.invokeRemoteByName(remoteName, buildSetMap(targetIds))
		elseif mode == "dict_animals" then
			ok, res = Fn.invokeRemoteByName(remoteName, { AnimalIds = table.clone(targetIds) })
		elseif mode == "dict_ids" then
			ok, res = Fn.invokeRemoteByName(remoteName, { ids = table.clone(targetIds) })
		elseif mode == "single" then
			for _, singleId in ipairs(targetIds) do
				Fn.invokeRemoteByName(remoteName, singleId)
				task.wait(0.06)
			end
			ok = true
		else
			return false, 0
		end

		if not ok or res == false then
			return false, 0
		end

		task.wait(0.2)
		local afterCount = Fn.countRemainingPetIds(targetIds)
		local removed = beforeCount - afterCount
		if removed > 0 then
			return true, removed
		end
		return false, 0
	end

	if cached then
		local ok, count = trySend(cached.remoteName, cached.mode, batch)
		if ok and count > 0 then
			return true, count
		end
		State[cacheKey] = nil
	end

	local remotes = Fn.findCandidateRemotes(kind)
	if #remotes == 0 then
		return false, 0
	end

	local modes = { "array", "unpack", "set_map", "dict_animals", "dict_ids" }
	if allowSingleFallback then
		table.insert(modes, "single")
	end

	for attempt = 1, 2 do
		if attempt == 2 then
			if not Fn.tryApproachPetStation(kind) then
				break
			end
		end

		for _, remoteName in ipairs(remotes) do
			for _, mode in ipairs(modes) do
				local probeBatch = if mode == "single" then { batch[1] } else batch
				local ok, count = trySend(remoteName, mode, probeBatch)
				if ok and count > 0 then
					State[cacheKey] = {
						remoteName = remoteName,
						mode = mode,
					}
					if mode == "single" and #batch > 1 then
						local rest = table.move(batch, 2, #batch, 1, {})
						local _, restCount = trySend(remoteName, "single", rest)
						return true, count + restCount
					end
					return true, count
				end
			end
		end
	end

	return false, 0
end

function Fn.fireEquipBestPets(force)
	if not force and not State.petsDirty then
		return
	end
	local animalsCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "Animals")
	local equipBestDef = typeof(animalsCfg) == "table" and safeGet(animalsCfg, "EquipBestAnimals")
	local remoteName = (typeof(equipBestDef) == "table" and safeGet(equipBestDef, "Name")) or "EquipBestAnimals"
	if Fn.fireRemoteByName(remoteName) then
		State.petsDirty = false
	end
end

function Fn.autoFuseDuplicatePets()
	local pets = Fn.collectPlayerPets()
	if #pets < Data.FUSE_REQUIRED_COUNT then
		Fn.updatePetStatus(string.format("Fuse: %d/%d pets in bag", #pets, Data.FUSE_REQUIRED_COUNT))
		return
	end

	local maxRank = Fn.getPetRarityRank(State.maxFuseRarity)
	local groups = {}
	local eligibleCount = 0

	for _, pet in ipairs(pets) do
		if pet.equipped or pet.favorite then
			continue
		end
		if State.protectMutatedPets and pet.mutation ~= "" then
			continue
		end
		if pet.rarityRank > maxRank then
			continue
		end

		eligibleCount += 1
		if not groups[pet.name] then
			groups[pet.name] = { name = pet.name, ids = {} }
		end
		table.insert(groups[pet.name].ids, pet.id)
	end

	local bestGroupCount = 0
	local hasReadySet = false
	for _, group in pairs(groups) do
		if #group.ids > bestGroupCount then
			bestGroupCount = #group.ids
		end
		if #group.ids >= Data.FUSE_REQUIRED_COUNT then
			hasReadySet = true
		end
	end

	if not hasReadySet then
		Fn.updatePetStatus(string.format("Fuse: %d/%d same pet (%d/%d elig)", bestGroupCount, Data.FUSE_REQUIRED_COUNT, eligibleCount, #pets))
		return
	end

	if not Fn.tryApproachPetStation("fuse") then
		Fn.updatePetStatus("Fuse: walking to station...")
		return
	end

	local fusedAny = false
	for _, group in pairs(groups) do
		while #group.ids >= Data.FUSE_REQUIRED_COUNT and isAlive() and State.autoFusePetsEnabled do
			local batch = {}
			for _ = 1, Data.FUSE_REQUIRED_COUNT do
				table.insert(batch, table.remove(group.ids))
			end
			local ok, count = Fn.executePetBatchAction("fuse", batch, false)
			if ok and count > 0 then
				fusedAny = true
				Counts.fusedPets += count
				State.petsDirty = true
				Fn.updatePetStatus("Fused " .. group.name .. "!")
				task.wait(0.25)
			else
				Fn.updatePetStatus("Fuse failed")
				return
			end
		end
	end

	if fusedAny and State.autoEquipBestPetsEnabled then
		Fn.fireEquipBestPets(true)
	end
end

function Fn.getPetIncomePerSec(pet)
	local seconds = math.max(1, (typeof(Mod.SellConfig) == "table" and safeGet(Mod.SellConfig, "PET_SECONDS_OF_INCOME")) or 60)
	return (pet.sellValue or 0) / seconds
end

function Fn.sellLowValuePets()
	local pets = Fn.collectPlayerPets()
	if #pets == 0 then
		Fn.updatePetStatus("Sell: 0 pets in bag")
		return
	end

	local keepRank = if State.minPetKeepRarity == "None (Sell All Below $)"
		then nil
		else Fn.getPetRarityRank(State.minPetKeepRarity)

	local fuseReservedIds = {}
	if State.autoFusePetsEnabled then
		local maxFuseRank = Fn.getPetRarityRank(State.maxFuseRarity)
		local fuseGroups = {}
		for _, pet in ipairs(pets) do
			if not pet.equipped and not pet.favorite and (not State.protectMutatedPets or pet.mutation == "") and pet.rarityRank <= maxFuseRank then
				if not fuseGroups[pet.name] then
					fuseGroups[pet.name] = {}
				end
				table.insert(fuseGroups[pet.name], pet.id)
			end
		end
		for _, idList in pairs(fuseGroups) do
			local setsCount = math.floor(#idList / Data.FUSE_REQUIRED_COUNT) * Data.FUSE_REQUIRED_COUNT
			for i = 1, setsCount do
				fuseReservedIds[idList[i]] = true
			end
		end
	end

	local candidates = {}
	for _, pet in ipairs(pets) do
		if not pet.equipped
			and not pet.favorite
			and not fuseReservedIds[pet.id]
			and not (State.protectMutatedPets and pet.mutation ~= "")
			and not (keepRank and pet.rarityRank >= keepRank) then
			table.insert(candidates, pet)
		end
	end

	local idsToSell = {}
	local percent = Fn.getSellPercent()
	if percent then
		local bestIncome = 0
		for _, pet in ipairs(pets) do
			local inc = Fn.getPetIncomePerSec(pet)
			if inc > bestIncome then
				bestIncome = inc
			end
		end
		local limit = bestIncome * percent / 100
		for _, pet in ipairs(candidates) do
			if Fn.getPetIncomePerSec(pet) <= limit then
				table.insert(idsToSell, pet.id)
			end
		end
	else
		for _, pet in ipairs(candidates) do
			if Fn.getPetIncomePerSec(pet) <= State.maxPetSellValue then
				table.insert(idsToSell, pet.id)
			end
		end
	end

	if #idsToSell == 0 then
		Fn.updatePetStatus("Sell: 0 eligible pets")
		return
	end

	if not Fn.tryApproachPetStation("sell") then
		Fn.updatePetStatus("Sell: walking to booth...")
		return
	end

	local sellRemoteName = "SellSelected"
	local invCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "Inventory")
	local ssDef = typeof(invCfg) == "table" and safeGet(invCfg, "SellSelected")
	if typeof(ssDef) == "table" and typeof(safeGet(ssDef, "Name")) == "string" then
		sellRemoteName = safeGet(ssDef, "Name")
	end

	for i = 1, #idsToSell, Data.SELL_BATCH_SIZE do
		if not isAlive() or not State.autoSellPetsEnabled then
			break
		end
		local batch = table.move(idsToSell, i, math.min(i + Data.SELL_BATCH_SIZE - 1, #idsToSell), 1, {})
		local before = Fn.countRemainingPetIds(batch)

		local ok = Fn.invokeRemoteByName(sellRemoteName, table.clone(batch))
		task.wait(0.25)
		local after = Fn.countRemainingPetIds(batch)
		local soldCount = before - after

		if soldCount <= 0 then
			ok, soldCount = Fn.executePetBatchAction("sell", batch, true)
		end

		if ok and soldCount and soldCount > 0 then
			Counts.soldPets += soldCount
			State.petsDirty = true
			Fn.updatePetStatus(string.format("Sold %d pet(s)!", soldCount))
			task.wait(0.2)
		else
			Fn.updatePetStatus("Sell failed")
			break
		end
	end
end

local HookedBackpacks = setmetatable({}, { __mode = "k" })

local function bindBackpack(backpack)
	if not backpack or not backpack:IsA("Backpack") or HookedBackpacks[backpack] then
		return
	end
	HookedBackpacks[backpack] = true
	trackConnection(backpack.ChildAdded, function(child)
		if child:IsA("Tool") and not child:GetAttribute("SeedTool") then
			State.petsDirty = true
		end
	end)
end

function Fn.hookBackpackDirty()
	bindBackpack(LocalPlayer:FindFirstChildOfClass("Backpack"))
	trackConnection(LocalPlayer.ChildAdded, function(child)
		if child:IsA("Backpack") then
			bindBackpack(child)
			State.petsDirty = true
		end
	end)
end

local installedHooks = {}
function Fn.installGameHooks()
	if typeof(Mod.ThrowInput) == "table" and typeof(Mod.ThrowInput.WaitForPress) == "function" and not installedHooks.ThrowInput then
		installedHooks.ThrowInput = true
		Mod.origWaitForPress = Mod.ThrowInput.WaitForPress
		Mod.ThrowInput.WaitForPress = function(...)
			local skipNow = Fn.isSkipActive()
			local phase = typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase") or nil
			if isAlive() and Fn.isThrowPhaseActive() and phase == "Aiming" then
				if not skipNow then
					task.wait(0.1)
				end
				Counts.throw += 1
				State.pendingThrowLabel = "Perfect Throw!"
				return true
			end
			if isAlive() and skipNow and (phase == "Reveal" or phase == "Landing") then
				State.pendingThrowLabel = "Skipped reveal"
				return true
			end
			return Mod.origWaitForPress(...)
		end
	end

	if typeof(Mod.SkipSetting) == "table" and not installedHooks.SkipSetting then
		installedHooks.SkipSetting = true
		Mod.origSkipPressed = Mod.SkipSetting.Pressed
		Mod.origSkipScale = Mod.SkipSetting.Scale
		Mod.SkipSetting.Pressed = function()
			if isAlive() and Fn.isSkipActive() then
				return true
			end
			if typeof(Mod.origSkipPressed) == "function" then
				return Mod.origSkipPressed()
			end
			return false
		end
		Mod.SkipSetting.Scale = function()
			if isAlive() and Fn.isSkipActive() then
				return 100
			end
			if typeof(Mod.origSkipScale) == "function" then
				return Mod.origSkipScale()
			end
			return 1
		end
	end

	if typeof(Mod.ThrowTimingBar) == "table" and typeof(Mod.ThrowTimingBar.SectionAt) == "function" and not installedHooks.ThrowTimingBar then
		installedHooks.ThrowTimingBar = true
		Mod.origSectionAt = Mod.ThrowTimingBar.SectionAt
		Mod.ThrowTimingBar.SectionAt = function(progress)
			if isAlive() and Fn.isThrowPhaseActive() then
				return Data.PERFECT_SECTION
			end
			return Mod.origSectionAt(progress)
		end
	end

	if typeof(Mod.ThrowRevealChoices) == "table" and typeof(Mod.ThrowRevealChoices.Wait) == "function" and not installedHooks.ThrowRevealChoices then
		installedHooks.ThrowRevealChoices = true
		Mod.origRevealWait = Mod.ThrowRevealChoices.Wait
		Mod.ThrowRevealChoices.Wait = function(canThrowAgain)
			if isAlive() and (Fn.isThrowPhaseActive() or State.autoGoBackEnabled) then
				if not Fn.isSkipActive() then
					task.wait(0.15)
				end
				local nextTool, nextInfo = Fn.pickBestBalutTool()
				if Fn.isThrowPhaseActive() and nextTool ~= nil then
					State.pendingThrowLabel = string.format("Again: %s [%s]", nextInfo.name, nextInfo.rarity)
					return "again"
				end
				State.pendingThrowLabel = "Going Back..."
				return "back"
			end
			return Mod.origRevealWait(canThrowAgain)
		end

		if typeof(Mod.ThrowRevealChoices.NextFood) == "function" then
			Mod.origNextFood = Mod.ThrowRevealChoices.NextFood
			Mod.ThrowRevealChoices.NextFood = function(currentFoodName)
				if isAlive() and Fn.isThrowPhaseActive() then
					local bestTool, bestInfo = Fn.pickBestBalutTool()
					if bestTool and bestInfo then
						return bestInfo.name
					end
				end
				return Mod.origNextFood(currentFoodName)
			end
		end
	end

	if typeof(Mod.ThrowLuckCounter) == "table" and typeof(Mod.ThrowLuckCounter.Land) == "function" and not installedHooks.ThrowLuckCounter then
		installedHooks.ThrowLuckCounter = true
		Mod.origLuckLand = Mod.ThrowLuckCounter.Land
		Mod.ThrowLuckCounter.Land = function(luckMult, isRecord, ...)
			if isAlive() and typeof(luckMult) == "number" then
				State.lastLandedLuck = luckMult
				State.lastLandedRecord = (isRecord == true)
			end
			return Mod.origLuckLand(luckMult, isRecord, ...)
		end
	end
end

local function cleanup()
	restoreExecutorIdentity()
	State.running = false
	State.vendorBusy = false
	State.petStationBusy = false
	State.christmasBusy = false
	State.rearmingThrowPad = false
	State.fullAfkEnabled = false
	State.autoBenchPressEnabled = false
	State.autoUpgradeBenchEnabled = false
	State.unlockBenchShiftEnabled = false
	State.autoThrowEnabled = false
	State.autoThrowAtNightEnabled = false
	State.autoBuyVendorEnabled = false
	State.autoRollBuyEnabled = false
	State.autoUpgradeRollEnabled = false
	State.skipThrowEnabled = false
	State.autoGoBackEnabled = false
	State.autoClaimAfkRewardsEnabled = false
	State.autoLiveEventsEnabled = false
	State.autoChristmasWorldEnabled = false
	State.autoChristmasClaimsEnabled = false
	State.autoUlanCatchEnabled = false
	State.autoFreeGiftsEnabled = false
	State.autoDailyRewardsEnabled = false
	State.autoOfflineEarningsEnabled = false
	State.autoIndexClaimEnabled = false
	State.autoLuckyThrowEnabled = false
	State.autoGroupRewardsEnabled = false
	State.autoRebirthEnabled = false
	State.noLevelUpShakeEnabled = false
	State.autoEquipBestPetsEnabled = false
	State.autoSellPetsEnabled = false
	State.autoFusePetsEnabled = false
	State.appliedSkipActive = false

	Fn.clearNav()
	Fn.syncNoShakeEffects()
	Fn.syncThrowSkipTimers(false)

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
	if typeof(Mod.ThrowLuckCounter) == "table" and Mod.origLuckLand then
		Mod.ThrowLuckCounter.Land = Mod.origLuckLand
	end
	if typeof(Mod.SkipSetting) == "table" then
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
	restoreExecutorIdentity()

	Tabs.afk:CreateSection("Full AFK Cycle (Bench -> Roll -> Throw)")

	UI.controls.fullAfkToggle = Tabs.afk:CreateToggle({
		Name = "Full AFK Loop (Bench -> Roll -> Throw)",
		CurrentValue = false,
		Flag = "FullAfkLoop",
		Callback = function(enabled)
			State.fullAfkEnabled = enabled
			State.afkPhase = if enabled then "Bench" else "Idle"
			Fn.updateOverviewStatus()
			Fn.updateAfkStatus()
			Fn.updateBenchStatus()
			Fn.updateRollStatus()
			Fn.updateThrowStatus()
		end,
	})

	UI.controls.benchDurationSlider = Tabs.afk:CreateSlider({
		Name = "Bench Phase Duration",
		Range = { 10, 600 },
		Increment = 5,
		Suffix = "s",
		CurrentValue = 60,
		Flag = "AfkBenchDuration",
		Callback = function(val)
			State.afkBenchSeconds = val
		end,
	})

	UI.controls.rollDurationSlider = Tabs.afk:CreateSlider({
		Name = "Roll Phase Duration",
		Range = { 5, 300 },
		Increment = 5,
		Suffix = "s",
		CurrentValue = 20,
		Flag = "AfkRollDuration",
		Callback = function(val)
			State.afkRollSeconds = val
		end,
	})

	UI.controls.throwDurationSlider = Tabs.afk:CreateSlider({
		Name = "Throw Phase Duration",
		Range = { 5, 300 },
		Increment = 5,
		Suffix = "s",
		CurrentValue = 30,
		Flag = "AfkThrowDuration",
		Callback = function(val)
			State.afkThrowSeconds = val
		end,
	})

	Tabs.afk:CreateSection("Rewards & Safety")

	UI.controls.autoClaimAfkRewardsToggle = Tabs.afk:CreateToggle({
		Name = "Auto Claim Playtime / AFK Rewards",
		CurrentValue = false,
		Flag = "AutoClaimAfkRewards",
		Callback = function(enabled)
			State.autoClaimAfkRewardsEnabled = enabled
			Fn.updateAfkStatus()
		end,
	})

	UI.controls.autoRebirthToggle = Tabs.afk:CreateToggle({
		Name = "Auto Rebirth",
		CurrentValue = false,
		Flag = "AutoRebirth",
		Callback = function(enabled)
			State.autoRebirthEnabled = enabled
			Fn.updateAfkStatus()
		end,
	})

	UI.controls.antiAfkToggle = Tabs.afk:CreateToggle({
		Name = "Anti-AFK (Prevent Idle Kick)",
		CurrentValue = true,
		Flag = "AntiAfk",
		Callback = function(enabled)
			State.antiAfkEnabled = enabled
			Fn.updateAfkStatus()
		end,
	})

	UI.controls.noLevelUpShakeToggle = Tabs.afk:CreateToggle({
		Name = "Disable Level-Up & Throw Shake",
		CurrentValue = true,
		Flag = "NoLevelUpShake",
		Callback = function(enabled)
			State.noLevelUpShakeEnabled = enabled
			Fn.syncNoShakeEffects()
		end,
	})

	Tabs.bench:CreateSection("Bench Automation & QoL")

	UI.controls.autoBenchPressToggle = Tabs.bench:CreateToggle({
		Name = "Auto Bench Press + Auto 2x",
		CurrentValue = false,
		Flag = "AutoBenchPress",
		Callback = function(enabled)
			State.autoBenchPressEnabled = enabled
			Fn.updateOverviewStatus()
			Fn.updateBenchStatus()
			if enabled then
				Fn.ensureButtonHooked()
				Fn.tryClickX2()
			end
		end,
	})

	UI.controls.autoUpgradeBenchToggle = Tabs.bench:CreateToggle({
		Name = "Auto Upgrade Bench",
		CurrentValue = false,
		Flag = "AutoUpgradeBench",
		Callback = function(enabled)
			State.autoUpgradeBenchEnabled = enabled
			Fn.updateBenchStatus()
		end,
	})

	UI.controls.unlockBenchShiftToggle = Tabs.bench:CreateToggle({
		Name = "Unlock Shift-Lock on Bench",
		CurrentValue = true,
		Flag = "UnlockBenchShift",
		Callback = function(enabled)
			State.unlockBenchShiftEnabled = enabled
			if enabled then
				Fn.enforceBenchShiftUnlock()
			end
		end,
	})

	Tabs.roll:CreateSection("Balut Roll Station")

	UI.dropdowns.rollBuyModeDropdown = Tabs.roll:CreateDropdown({
		Name = "Buy Filter Mode",
		Options = { "Minimum Rarity", "Specific Balut", "All Affordable" },
		CurrentOption = { "Minimum Rarity" },
		MultipleOptions = false,
		Flag = "RollBuyMode",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.rollBuyMode = selected
			end
		end,
	})

	UI.dropdowns.minBuyRarityDropdown = Tabs.roll:CreateDropdown({
	Name = "Roll Minimum Balut Rarity",
	Options = Data.MIN_BUY_BALUT_OPTIONS,
	CurrentOption = { "Rare" },
	MultipleOptions = false,
	Flag = "MinBuyRarity",
	Callback = function(opt)
		local selected = if typeof(opt) == "table" then opt[1] else opt
		if typeof(selected) == "string" then
			State.minBuyRarity = selected
		end
	end,
    })

	UI.dropdowns.targetBalutDropdown = Tabs.roll:CreateDropdown({
		Name = "Specific Balut to Buy",
		Options = Data.buyableBalutNames,
		CurrentOption = { Data.buyableBalutNames[1] or "Balut" },
		MultipleOptions = false,
		Flag = "TargetBalut",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.targetBalutName = selected
			end
		end,
	})

	UI.controls.autoRollBuyToggle = Tabs.roll:CreateToggle({
		Name = "Auto Roll & Buy Balut",
		CurrentValue = false,
		Flag = "AutoRollBuy",
		Callback = function(enabled)
			State.autoRollBuyEnabled = enabled
			State.pendingRollLabel = nil
			Fn.updateOverviewStatus()
			Fn.updateRollStatus()
			Fn.updateBenchStatus()
		end,
	})

	UI.controls.autoUpgradeRollToggle = Tabs.roll:CreateToggle({
		Name = "Auto Upgrade Roll Stats",
		CurrentValue = false,
		Flag = "AutoUpgradeRoll",
		Callback = function(enabled)
			State.autoUpgradeRollEnabled = enabled
			Fn.updateRollStatus()
		end,
	})

	Tabs.roll:CreateSection("Night Vendor (Once Per Stock)")

	UI.dropdowns.vendorBuyModeDropdown = Tabs.roll:CreateDropdown({
		Name = "Night Vendor Buy Mode",
		Options = { "All Affordable", "Minimum Rarity", "Specific Balut" },
		CurrentOption = { "All Affordable" },
		MultipleOptions = false,
		Flag = "VendorBuyMode",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.vendorBuyMode = selected
			end
		end,
	})

	UI.dropdowns.minVendorRarityDropdown = Tabs.roll:CreateDropdown({
	Name = "Night Vendor Minimum Balut Rarity",
	Options = Data.MIN_VENDOR_BALUT_OPTIONS,
	CurrentOption = { "Rare" },
	MultipleOptions = false,
	Flag = "MinVendorRarity",
	Callback = function(opt)
		local selected = if typeof(opt) == "table" then opt[1] else opt
		if typeof(selected) == "string" then
			State.minVendorRarity = selected
		end
	end,
    })

	UI.dropdowns.targetVendorBalutDropdown = Tabs.roll:CreateDropdown({
		Name = "Night Vendor Specific Balut",
		Options = Data.vendorBalutNames,
		CurrentOption = { Data.vendorBalutNames[1] or "Admin Balut" },
		MultipleOptions = false,
		Flag = "TargetVendorBalut",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.targetVendorBalutName = selected
			end
		end,
	})

	UI.controls.autoBuyVendorToggle = Tabs.roll:CreateToggle({
		Name = "Auto Buy Night Vendor",
		CurrentValue = false,
		Flag = "AutoBuyVendor",
		Callback = function(enabled)
			State.autoBuyVendorEnabled = enabled
			if not enabled then
				State.vendorBusy = false
			else
				Fn.resetVendorSession("toggle_" .. tostring(math.floor(os.clock())))
			end
			State.pendingVendorLabel = nil
			Fn.updateOverviewStatus()
			Fn.updateVendorStatus()
			Fn.updateBenchStatus()
			Fn.updateRollStatus()
			Fn.updateThrowStatus()
		end,
	})

	Tabs.throw:CreateSection("Throw Automation")

	UI.controls.autoThrowToggle = Tabs.throw:CreateToggle({
		Name = "Auto Throw",
		CurrentValue = false,
		Flag = "AutoThrow",
		Callback = function(enabled)
			State.autoThrowEnabled = enabled
			State.pendingThrowLabel = nil
			Timers.onPadIdleSince = 0
			Timers.noBalutSince = 0
			Fn.updateOverviewStatus()
			Fn.updateThrowStatus()
			Fn.updateBenchStatus()
			Fn.updateRollStatus()
		end,
	})

	UI.controls.skipThrowToggle = Tabs.throw:CreateToggle({
		Name = "True Skip Throw Animations & Reveal",
		CurrentValue = false,
		Flag = "SkipThrow",
		Callback = function(enabled)
			State.skipThrowEnabled = enabled
			Fn.syncSkipSetting()
			if enabled then
				Fn.stopThrowAnimations()
			end
			Fn.updateThrowStatus()
		end,
	})

	UI.controls.autoGoBackToggle = Tabs.throw:CreateToggle({
		Name = "Auto Go Back After Throw",
		CurrentValue = true,
		Flag = "AutoGoBack",
		Callback = function(enabled)
			State.autoGoBackEnabled = enabled
		end,
	})

	UI.controls.autoThrowAtNightToggle = Tabs.throw:CreateToggle({
		Name = "Auto Throw at Night (After Vendor)",
		CurrentValue = false,
		Flag = "AutoThrowAtNight",
		Callback = function(enabled)
			State.autoThrowAtNightEnabled = enabled
			State.pendingThrowLabel = nil
			Timers.onPadIdleSince = 0
			Timers.noBalutSince = 0
			Fn.updateOverviewStatus()
			Fn.updateThrowStatus()
			Fn.updateBenchStatus()
			Fn.updateRollStatus()
		end,
	})

	Tabs.throw:CreateSection("Balut Day / Night Rarity Filter")

	UI.controls.throwBestAtNightToggle = Tabs.throw:CreateToggle({
		Name = "Throw Best Available Balut at Night",
		CurrentValue = true,
		Flag = "ThrowBestAtNight",
		Callback = function(enabled)
			State.throwBestAtNightEnabled = enabled
			Fn.updateThrowStatus()
		end,
	})

	UI.dropdowns.minDayThrowRarityDropdown = Tabs.throw:CreateDropdown({
	Name = "Minimum Balut Rarity to Throw (Day)",
	Options = Data.MIN_DAY_THROW_BALUT_OPTIONS,
	CurrentOption = { "Common" },
	MultipleOptions = false,
	Flag = "MinDayThrowRarity",
	Callback = function(opt)
		local selected = if typeof(opt) == "table" then opt[1] else opt
		if typeof(selected) == "string" then
			State.minDayThrowRarity = selected
		end
	end,
    })

	Tabs.throw:CreateSection("Balut Safeguards")

	UI.dropdowns.reserveBalutDropdown = Tabs.throw:CreateDropdown({
		Name = "Reserve Balut Rarity & Above",
		Options = Data.RESERVE_BALUT_OPTIONS,
		CurrentOption = { "None (Throw All)" },
		MultipleOptions = false,
		Flag = "ReserveBalutRarity",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.reserveBalutRarity = if isNoneOption(selected) then "None (Throw All)" else selected
			end
		end,
	})

	UI.controls.fallbackBenchToggle = Tabs.throw:CreateToggle({
		Name = "Train on Bench When Out of Balut",
		CurrentValue = true,
		Flag = "FallbackBenchWhenNoBalut",
		Callback = function(enabled)
			State.fallbackBenchWhenNoBalut = enabled
			Fn.updateBenchStatus()
		end,
	})

	Tabs.pets:CreateSection("Smart Auto Equip")

	UI.controls.autoEquipBestPetsToggle = Tabs.pets:CreateToggle({
		Name = "Auto Equip Best Pets",
		CurrentValue = false,
		Flag = "AutoEquipBestPets",
		Callback = function(enabled)
			State.autoEquipBestPetsEnabled = enabled
			State.petsDirty = true
			Fn.updatePetStatus(if enabled then "Equipping best..." else "Idle")
			if enabled then
				Timers.equipBest = os.clock()
				Fn.fireEquipBestPets(true)
			end
		end,
	})

	UI.controls.autoEquipIntervalSlider = Tabs.pets:CreateSlider({
		Name = "Auto Equip Check Interval",
		Range = { 5, 120 },
		Increment = 5,
		Suffix = "s",
		CurrentValue = 25,
		Flag = "AutoEquipInterval",
		Callback = function(val)
			State.autoEquipInterval = val
			Fn.updatePetStatus()
		end,
	})

	Tabs.pets:CreateSection("Auto Fuse (Pet Rarity)")

	UI.dropdowns.maxFuseRarityDropdown = Tabs.pets:CreateDropdown({
	Name = "Max Pet Rarity to Fuse",
	Options = Data.MAX_FUSE_PET_OPTIONS,
	CurrentOption = { "Legendary" },
	MultipleOptions = false,
	Flag = "MaxFuseRarity",
	Callback = function(opt)
		local selected = if typeof(opt) == "table" then opt[1] else opt
		if typeof(selected) == "string" then
			State.maxFuseRarity = selected
		end
	end,
    })

	UI.controls.autoFusePetsToggle = Tabs.pets:CreateToggle({
		Name = "Auto Fuse Duplicate Pets",
		CurrentValue = false,
		Flag = "AutoFusePets",
		Callback = function(enabled)
			State.autoFusePetsEnabled = enabled
			Timers.fusePets = 0
			Fn.updatePetStatus(if enabled then "Scanning fuse..." else "Idle")
		end,
	})

	Tabs.pets:CreateSection("Auto Sell & Pet Safeguards")

	UI.controls.maxPetSellInput = Tabs.pets:CreateInput({
		Name = "Max $/s to Sell (5K / 10M / 500Sp) or % (25%)",
		CurrentValue = "5000",
		PlaceholderText = "e.g. 5K, 10M, 500Sp or 25%",
		RemoveTextAfterFocusLost = false,
		Flag = "MaxPetSellValue",
		Callback = function(text)
			State.maxPetSellText = text
			local parsed = Fn.parseSuffixNumber(text)
			if parsed and parsed >= 0 then
				State.maxPetSellValue = parsed
			end
			Fn.updatePetStatus()
		end,
	})

	UI.controls.protectMutatedToggle = Tabs.pets:CreateToggle({
		Name = "Protect Mutated Pets",
		CurrentValue = true,
		Flag = "ProtectMutatedPets",
		Callback = function(enabled)
			State.protectMutatedPets = enabled
		end,
	})

	UI.dropdowns.minPetKeepRarityDropdown = Tabs.pets:CreateDropdown({
		Name = "Minimum Pet Rarity to Keep",
		Options = Data.KEEP_PET_OPTIONS,
		CurrentOption = { "Mythic" },
		MultipleOptions = false,
		Flag = "MinPetKeepRarity",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.minPetKeepRarity = if isNoneOption(selected) then "None (Sell All Below $)" else selected
			end
		end,
	})

	UI.controls.autoSellPetsToggle = Tabs.pets:CreateToggle({
		Name = "Auto Sell Pets <= Max $/s",
		CurrentValue = false,
		Flag = "AutoSellPets",
		Callback = function(enabled)
			State.autoSellPetsEnabled = enabled
			Timers.sellPets = 0
			Fn.updatePetStatus(if enabled then "Scanning sell..." else "Idle")
		end,
	})

	Tabs.pets:CreateButton({
		Name = "Run Fuse & Sell Now",
		Callback = function()
			task.spawn(function()
				restoreExecutorIdentity()
				if State.autoFusePetsEnabled then
					Fn.autoFuseDuplicatePets()
				end
				if State.autoSellPetsEnabled then
					Fn.sellLowValuePets()
				end
				if not State.autoFusePetsEnabled and not State.autoSellPetsEnabled then
					local pets = Fn.collectPlayerPets()
					Fn.updatePetStatus(string.format("Found %d pet(s) (enable Fuse/Sell)", #pets))
				end
			end)
		end,
	})

	Tabs.extra:CreateSection("Christmas & Santa Event")

	UI.controls.autoChristmasWorldToggle = Tabs.extra:CreateToggle({
		Name = "Auto Collect Christmas Presents & Carolers (Walk)",
		CurrentValue = false,
		Flag = "AutoChristmasWorld",
		Callback = function(enabled)
			State.autoChristmasWorldEnabled = enabled
			if not enabled then
				State.christmasBusy = false
				Fn.stopWalk("BlockingWalk")
				Fn.updateChristmasStatus("Idle")
			else
				Fn.updateChristmasStatus("Scanning presents...")
			end
		end,
	})

	UI.controls.autoChristmasClaimsToggle = Tabs.extra:CreateToggle({
		Name = "Auto Claim Simbang Gabi & Aguinaldo Rewards",
		CurrentValue = false,
		Flag = "AutoChristmasClaims",
		Callback = function(enabled)
			State.autoChristmasClaimsEnabled = enabled
			if enabled then
				task.spawn(function()
					restoreExecutorIdentity()
					Fn.claimAllChristmasRewards()
				end)
			end
		end,
	})

	Tabs.extra:CreateButton({
		Name = "Claim All Christmas Rewards Now",
		Callback = function()
			task.spawn(function()
				restoreExecutorIdentity()
				local ok = Fn.claimAllChristmasRewards()
				notify("Christmas Event", if ok then "Claimed Simbang Gabi / Aguinaldo rewards!" else "No Christmas rewards ready right now", 2.5)
			end)
		end,
	})

	Tabs.extra:CreateSection("Balut Rain & Live Events")

	UI.controls.autoUlanCatchToggle = Tabs.extra:CreateToggle({
		Name = "Auto Catch Balut Rain (Ulan)",
		CurrentValue = false,
		Flag = "AutoUlanCatch",
		Callback = function(enabled)
			State.autoUlanCatchEnabled = enabled
		end,
	})

	UI.controls.autoLiveEventsToggle = Tabs.extra:CreateToggle({
		Name = "Auto Farm Live Events (UFO & Disco)",
		CurrentValue = false,
		Flag = "AutoLiveEvents",
		Callback = function(enabled)
			State.autoLiveEventsEnabled = enabled
			State.pendingEventLabel = nil
			Fn.updateOverviewStatus()
			Fn.updateAfkStatus()
			Fn.updateBenchStatus()
			Fn.updateRollStatus()
			Fn.updateThrowStatus()
		end,
	})

	Tabs.extra:CreateSection("Daily · Free Gifts · Index · Group")

	UI.controls.autoFreeGiftsToggle = Tabs.extra:CreateToggle({
		Name = "Auto Spin Free Gifts",
		CurrentValue = false,
		Flag = "AutoFreeGifts",
		Callback = function(enabled)
			State.autoFreeGiftsEnabled = enabled
		end,
	})

	UI.controls.autoDailyRewardsToggle = Tabs.extra:CreateToggle({
		Name = "Auto Claim Daily Rewards",
		CurrentValue = false,
		Flag = "AutoDailyRewards",
		Callback = function(enabled)
			State.autoDailyRewardsEnabled = enabled
		end,
	})

	UI.controls.autoOfflineEarningsToggle = Tabs.extra:CreateToggle({
		Name = "Auto Claim Offline Earnings",
		CurrentValue = false,
		Flag = "AutoOfflineEarnings",
		Callback = function(enabled)
			State.autoOfflineEarningsEnabled = enabled
		end,
	})

	UI.controls.autoIndexClaimToggle = Tabs.extra:CreateToggle({
		Name = "Auto Claim Animal Index Rewards",
		CurrentValue = false,
		Flag = "AutoIndexClaim",
		Callback = function(enabled)
			State.autoIndexClaimEnabled = enabled
		end,
	})

	UI.controls.autoLuckyThrowToggle = Tabs.extra:CreateToggle({
		Name = "Keep Lucky Throw ON",
		CurrentValue = false,
		Flag = "AutoLuckyThrow",
		Callback = function(enabled)
			State.autoLuckyThrowEnabled = enabled
			if enabled then
				Fn.ensureLuckyThrowOn()
			end
		end,
	})

	UI.controls.autoGroupRewardsToggle = Tabs.extra:CreateToggle({
		Name = "Auto Claim Group Rewards",
		CurrentValue = false,
		Flag = "AutoGroupRewards",
		Callback = function(enabled)
			State.autoGroupRewardsEnabled = enabled
		end,
	})

	Tabs.extra:CreateSection("Codes & System")

	UI.controls.codeInput = Tabs.extra:CreateInput({
		Name = "Redeem Code",
		PlaceholderText = "ENTER CODE",
		RemoveTextAfterFocusLost = false,
		Callback = function(text)
			local code = string.gsub(text or "", "^%s*(.-)%s*$", "%1")
			if code == "" then
				return
			end
			task.spawn(function()
				restoreExecutorIdentity()
				local ok = Fn.redeemCode(code)
				notify("Code", if ok then ("Redeemed: " .. code) else ("Failed: " .. code), 3)
			end)
		end,
	})

	Tabs.extra:CreateButton({
		Name = "Refresh Live Game Data",
		Callback = function()
			syncGameData()
			notify("Balut Hub", string.format("Synced %d balut rarities | %d pet rarities", #Data.BALUT_RARITY_ORDER, #Data.PET_RARITY_ORDER), 2.5)
		end,
	})

	Tabs.extra:CreateButton({
		Name = "Unload Balut Hub",
		Callback = cleanup,
	})
end

do
	restoreExecutorIdentity()
	setupUlanListeners()
	syncGameData()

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
			Timers.benchMountedAt = os.clock()
			Fn.stopWalk("Bench")
		else
			Timers.benchMountedAt = 0
			Timers.x2ActivatedAt = 0
			Timers.x2EndedAt = 0
		end
		Fn.updateBenchStatus()
		Fn.tryClickX2()
	end)

	trackConnection(PullUpBarX2Active.Changed, function()
		if PullUpBarX2Active.Value then
			Timers.x2ActivatedAt = os.clock()
		else
			Timers.x2EndedAt = os.clock()
		end
		Fn.updateBenchStatus()
		Fn.tryClickX2()
	end)

	trackConnection(Workspace:GetAttributeChangedSignal("IsNight"), function()
		if Fn.isNightActive() then
			Fn.resetVendorSession("night_" .. tostring(math.floor(os.clock())))
		else
			State.vendorBusy = false
			State.vendorNightDone = false
			table.clear(State.vendorPurchasedCounts)
			table.clear(State.vendorInitialStock)
			table.clear(State.vendorSoldOutItems)
			Fn.stopWalk("NightVendor")
		end
		Fn.updateOverviewStatus()
		Fn.updateVendorStatus()
		Fn.updateThrowStatus()
		Fn.updateBenchStatus()
		Fn.updateRollStatus()
	end)

	if LocalPlayer.Character then
		Fn.bindCharacterBenchWatcher(LocalPlayer.Character)
	end

	trackConnection(LocalPlayer.CharacterAdded, function(newChar)
		table.clear(Cache)
		Fn.clearNav()
		Fn.bindCharacterBenchWatcher(newChar)
		bindBackpack(LocalPlayer:FindFirstChildOfClass("Backpack"))
		State.petsDirty = true
		Timers.onPadIdleSince = 0
		Timers.noBalutSince = 0
	end)

	task.defer(function()
		restoreExecutorIdentity()
		if not isAlive() then
			return
		end
		pcall(function()
			Rayfield:LoadConfiguration()
		end)
		Fn.syncNoShakeEffects()
		Fn.enforceBenchShiftUnlock()
		Fn.syncSkipSetting()
		notify("Balut Hub Ready", "Loaded cleanly with separate Balut/Pet rarities & Christmas event", 2.5)
	end)

	Fn.syncNoShakeEffects()
	Fn.hookBackpackDirty()
	Fn.ensureButtonHooked()
	Fn.updateOverviewStatus()
	Fn.updateAfkStatus()
	Fn.updateBenchStatus()
	Fn.updateRollStatus()
	Fn.updateVendorStatus()
	Fn.updateThrowStatus()
	Fn.updatePetStatus()
	Fn.updateChristmasStatus("Idle")
end

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		Fn.updateOverviewStatus()
		if OnPullUpBar.Value or Fn.isBenchPhaseActive() or Fn.isBenchUpgradeActive() then
			Fn.updateBenchStatus()
			task.wait(0.6)
		else
			task.wait(1.25)
		end
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	local sequence = { "Bench", "Roll", "Throw" }
	local phaseIdx = 1

	while isAlive() do
		if State.fullAfkEnabled then
			if Fn.isLiveEventOverrideActive() then
				State.afkPhase = "Event"
				Fn.updateAfkStatus()
				task.wait(0.5)
				continue
			end

			if Fn.isNightOverrideActive() then
				State.afkPhase = "Night"
				Fn.updateAfkStatus(if Fn.isNightVendorActive() then "Night Vendor Active" else "Night Throw Active")
				task.wait(0.5)
				continue
			end

			local currentPhase = sequence[phaseIdx]
			State.afkPhase = currentPhase
			local duration = if currentPhase == "Bench"
				then State.afkBenchSeconds
				elseif currentPhase == "Roll" then State.afkRollSeconds
				else State.afkThrowSeconds

			Fn.updateOverviewStatus()
			Fn.updateBenchStatus()
			Fn.updateRollStatus()
			Fn.updateThrowStatus()

			local phaseEnd = os.clock() + duration
			while isAlive() and State.fullAfkEnabled and not Fn.isNightOverrideActive() and not Fn.isLiveEventOverrideActive() and os.clock() < phaseEnd do
				local remaining = math.max(0, math.ceil(phaseEnd - os.clock()))
				Fn.updateAfkStatus(string.format("%s (%ds left)", currentPhase, remaining))
				task.wait(0.5)
			end

			if isAlive() and State.fullAfkEnabled and not Fn.isNightOverrideActive() and not Fn.isLiveEventOverrideActive() then
				local throwPhase = (typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle"
				if currentPhase == "Throw" and throwPhase ~= "Idle" then
					Fn.updateAfkStatus("Finishing throw...")
					local waitUntil = os.clock() + 4
					while isAlive() and State.fullAfkEnabled and ((typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle") ~= "Idle" and os.clock() < waitUntil do
						task.wait(0.2)
					end
				end
				phaseIdx = (phaseIdx % #sequence) + 1
			end
		else
			State.afkPhase = "Idle"
			task.wait(0.3)
		end
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		local pingInterval = (typeof(Mod.AFKConfig) == "table" and safeGet(Mod.AFKConfig, "PING_INTERVAL_SECONDS")) or 10
		if State.autoClaimAfkRewardsEnabled then
			if os.clock() - Timers.afkPing >= pingInterval then
				Timers.afkPing = os.clock()
				local afkCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "AFK")
				local activeDef = typeof(afkCfg) == "table" and safeGet(afkCfg, "Active")
				local pingName = (typeof(activeDef) == "table" and safeGet(activeDef, "Name")) or "AFKActive"
				Fn.fireRemoteByName(pingName)
			end

			if os.clock() - Timers.afkRewardCheck >= 6 then
				Timers.afkRewardCheck = os.clock()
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
						for tierIdx, tierDef in ipairs(tiers) do
							if not isAlive() or not State.autoClaimAfkRewardsEnabled then
								break
							end
							if claimedSet[tierIdx] then
								continue
							end
							local mins = typeof(tierDef) == "table" and safeGet(tierDef, "Minutes")
							local needSec = if typeof(mins) == "number" then (mins * 60) else math.huge
							if elapsed >= needSec then
								local claimOk, claimRes = Fn.invokeRemoteByName("ClaimPlaytimeReward", tierIdx)
								if claimOk and claimRes ~= false then
									Counts.claimedAfk += 1
									Fn.updateAfkStatus(string.format("Claimed playtime tier %d", tierIdx))
									task.wait(0.35)
								end
							end
						end
					end
				end
			end
		end
		task.wait(0.5)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.autoLiveEventsEnabled then
			local activeEvent = Fn.getActiveLiveEvent()
			if activeEvent then
				State.pendingEventLabel = "Event: " .. activeEvent .. " Active"
				Fn.updateAfkStatus()
				Fn.updateBenchStatus()
				Fn.updateRollStatus()
				Fn.updateThrowStatus()

				if OnPullUpBar.Value and Mod.StopTraining then
					Mod.StopTraining:FireServer()
					task.wait(0.45)
				end

				local character = LocalPlayer.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				local root = character and character:FindFirstChild("HumanoidRootPart")

				if humanoid and root and humanoid.Health > 0 then
					local targetPos = nil
					local bestDist = math.huge

					for _, obj in ipairs(Workspace:GetDescendants()) do
						pcall(function()
							local lower = string.lower(obj.Name)
							if lower:find("ufo") or lower:find("disco") or lower:find("event") then
								if obj:IsA("ProximityPrompt") and obj.Enabled then
									local parent = obj.Parent
									local part = if parent and parent:IsA("BasePart")
										then parent
										elseif parent and parent:IsA("Model") then (parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart"))
										else nil
									if part then
										local dist = (root.Position - part.Position).Magnitude
					for _, obj in ipairs(Workspace:GetDescendants()) do
						pcall(function()
							local lower = string.lower(obj.Name)
							if lower:find("ufo") or lower:find("disco") or lower:find("event") then
								if obj:IsA("ProximityPrompt") and obj.Enabled then
									local parent = obj.Parent
									local part = if parent and parent:IsA("BasePart")
										then parent
										elseif parent and parent:IsA("Model") then (parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart"))
										else nil
									if part then
										local dist = (root.Position - part.Position).Magnitude
										if dist <= (obj.MaxActivationDistance or 12) and typeof(fireproximityprompt) == "function" then
											pcall(fireproximityprompt, obj)
											bestDist = 0
											targetPos = part.Position
										elseif dist < bestDist then
											bestDist = dist
											targetPos = part.Position
										end
									end
								elseif obj:IsA("BasePart") and (lower:find("pad") or lower:find("floor") or lower:find("beam") or lower:find("zone") or lower:find("orb")) then
									local dist = (root.Position - obj.Position).Magnitude
									if dist < bestDist then
										bestDist = dist
										targetPos = obj.Position
									end
								end
							end
						end)
					end

					if targetPos and bestDist > 4 then
						Fn.stepWalkTo(targetPos, 4, "LiveEvent", 95)
					else
						Fn.stopWalk("LiveEvent")
					end
				end
			elseif State.pendingEventLabel then
				State.pendingEventLabel = nil
				Fn.stopWalk("LiveEvent")
				Fn.updateAfkStatus()
				Fn.updateBenchStatus()
				Fn.updateRollStatus()
				Fn.updateThrowStatus()
			end
		elseif State.pendingEventLabel then
			State.pendingEventLabel = nil
			Fn.stopWalk("LiveEvent")
		end
		task.wait(if State.autoLiveEventsEnabled and Fn.getActiveLiveEvent() then 0.25 else 1.0)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.autoRebirthEnabled and os.clock() - Timers.rebirthCheck >= 2 then
			Timers.rebirthCheck = os.clock()
			local rebirths = Fn.getPlayerRebirths()
			local nextRebirth = nil
			if typeof(Mod.RebirthConfig) == "table" and typeof(Mod.RebirthConfig.GetNext) == "function" then
				local ok, res = pcall(Mod.RebirthConfig.GetNext, rebirths)
				if ok then
					nextRebirth = res
				end
			end
			local reqLv = typeof(nextRebirth) == "table" and safeGet(nextRebirth, "LevelRequired")
			if typeof(reqLv) == "number" and Fn.getPlayerLevel() >= reqLv then
				if OnPullUpBar.Value and Mod.StopTraining then
					Mod.StopTraining:FireServer()
					task.wait(0.4)
				end
				local rebCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "Rebirth")
				local reqDef = typeof(rebCfg) == "table" and safeGet(rebCfg, "RequestRebirth")
				local remName = (typeof(reqDef) == "table" and safeGet(reqDef, "Name")) or "RequestRebirth"
				local ok, success = Fn.invokeRemoteByName(remName)
				if ok and success ~= false then
					Counts.rebirth += 1
					Fn.updateOverviewStatus()
					Fn.updateAfkStatus()
					task.wait(1.5)
				end
			end
		end
		task.wait(0.5)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.autoFusePetsEnabled and os.clock() - Timers.fusePets >= 1.8 then
			Timers.fusePets = os.clock()
			Fn.autoFuseDuplicatePets()
		end
		if State.autoSellPetsEnabled and os.clock() - Timers.sellPets >= 2.2 then
			Timers.sellPets = os.clock()
			Fn.sellLowValuePets()
		end
		if State.autoEquipBestPetsEnabled and os.clock() - Timers.equipBest >= State.autoEquipInterval then
			Timers.equipBest = os.clock()
			Fn.fireEquipBestPets(false)
		end
		task.wait(0.35)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if Fn.isAuto2xActive() then
			Fn.ensureButtonHooked()
			Fn.tryClickX2()
			task.wait(0.35)
		else
			task.wait(0.7)
		end
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.petStationBusy or State.christmasBusy then
			Fn.stopWalk("Bench")
			Fn.stopWalk("BenchUpgrade")
			task.wait(0.25)
			continue
		end

		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local isWalkingStep = false
		local throwPhase = (typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle"

		if Fn.isBenchUpgradeActive() and not Fn.isThrowPhaseActive() and not Fn.isRollPhaseActive() and Fn.canAffordUpgrade() and os.clock() - Timers.benchUpgrade >= 2.5 then
			local upgradePosition = Fn.getUpgradeTargetPosition()
			if upgradePosition and humanoid and root and humanoid.Health > 0 then
				if os.clock() > Timers.benchUpgradeWalkUntil then
					local prevLevel = Fn.getPullUpBarLevel()
					State.benchUpgradePhase = "Remote check"
					Fn.updateBenchStatus()
					if Mod.RequestUpgrade then
						Mod.RequestUpgrade:FireServer()
					end
					task.wait(0.45)

					if Fn.getPullUpBarLevel() > prevLevel then
						Timers.benchUpgrade = os.clock()
						State.benchUpgradePhase = nil
						Fn.stopWalk("BenchUpgrade")
						Fn.updateBenchStatus()
						task.wait(0.2)
						continue
					end
					Timers.benchUpgradeWalkUntil = os.clock() + 12
				end

				if OnPullUpBar.Value then
					State.benchUpgradePhase = "Leaving bench"
					Fn.updateBenchStatus()
					if Mod.StopTraining then
						Mod.StopTraining:FireServer()
					end
					task.wait(0.45)
					character = LocalPlayer.Character
					humanoid = character and character:FindFirstChildOfClass("Humanoid")
					root = character and character:FindFirstChild("HumanoidRootPart")
				end

				if humanoid and root and isAlive() then
					if (root.Position - upgradePosition).Magnitude > Data.UPGRADE_BUY_RANGE then
						State.benchUpgradePhase = "Walking to pad"
						isWalkingStep = true
						Fn.stepWalkTo(upgradePosition, Data.UPGRADE_BUY_RANGE, "BenchUpgrade", 60)
					else
						Fn.stopWalk("BenchUpgrade")
						Timers.benchUpgradeWalkUntil = 0
						State.benchUpgradePhase = "Buying upgrade"
						Timers.benchUpgrade = os.clock()
						if Mod.RequestUpgrade then
							Mod.RequestUpgrade:FireServer()
						end
						task.wait(0.6)
					end
				end
			else
				State.benchUpgradePhase = nil
				Timers.benchUpgradeWalkUntil = 0
				Fn.stopWalk("BenchUpgrade")
			end
			Fn.updateBenchStatus()
		else
			State.benchUpgradePhase = nil
			Timers.benchUpgradeWalkUntil = 0
			Fn.stopWalk("BenchUpgrade")
			if Fn.isBenchPhaseActive() and not Fn.isThrowPhaseActive() and not Fn.isRollPhaseActive() then
				if humanoid and root and humanoid.Health > 0 and not OnPullUpBar.Value and throwPhase == "Idle" then
					local target = Fn.getBenchTargetPosition()
					if target then
						isWalkingStep = true
						Fn.stepWalkTo(target, 3.5, "Bench", 50)
					end
				else
					Fn.stopWalk("Bench")
				end
				Fn.updateBenchStatus()
			else
				Fn.stopWalk("Bench")
			end
		end

		task.wait(if isWalkingStep then 0.15 else 0.35)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.petStationBusy or State.christmasBusy then
			Fn.stopWalk("Roll")
			task.wait(0.25)
			continue
		end

		if Fn.isRollPhaseActive() and not Fn.isThrowPhaseActive() then
			if OnPullUpBar.Value then
				State.pendingRollLabel = "Leaving bench..."
				Fn.updateRollStatus()
				if Mod.StopTraining then
					Mod.StopTraining:FireServer()
				end
				task.wait(0.45)
			else
				local character = LocalPlayer.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				local root = character and character:FindFirstChild("HumanoidRootPart")
				local stationPos = Fn.getRollStationPosition()

				if not (humanoid and root and humanoid.Health > 0 and stationPos) then
					State.pendingRollLabel = "Waiting for roll station..."
					Fn.updateRollStatus()
					task.wait(0.35)
				elseif (root.Position - stationPos).Magnitude > Data.ROLL_STATION_RANGE then
					State.pendingRollLabel = "Walking to roll station..."
					Fn.updateRollStatus()
					Fn.stepWalkTo(stationPos, Data.ROLL_STATION_RANGE, "Roll", 50)
					task.wait(0.15)
				else
					Fn.stopWalk("Roll")
					State.pendingRollLabel = "Rolling..."
					Fn.updateRollStatus()

					local ok, rollResult = false, nil
					if Mod.RollFood then
						ok, rollResult = pcall(function()
							return Mod.RollFood:InvokeServer()
						end)
					else
						ok, rollResult = Fn.invokeRemoteByName("RollFood")
					end

					if ok and typeof(rollResult) == "table" and typeof(rollResult.Results) == "table" then
						Counts.roll += 1
						local boughtAny = false

						for slotIndex, slotResult in ipairs(rollResult.Results) do
							if not isAlive() or not Fn.isRollPhaseActive() then
								break
							end
							if typeof(slotResult) == "table" and not slotResult.Owned and typeof(slotResult.Name) == "string" then
								local food = Fn.lookupFoodInfo(slotResult.Name)
								if food and Fn.shouldBuyFood(food) then
									local price = Fn.getDiscountedBalutPrice(safeGet(food, "Price") or 0)
									if Fn.getCash() >= price then
										local fname = safeGet(food, "Name") or slotResult.Name
										State.pendingRollLabel = "Buying " .. fname .. "..."
										Fn.updateRollStatus()
										local buyOk, buySuccess = false, false
										if Mod.BuyRolledFood then
											buyOk, buySuccess = pcall(function()
												return Mod.BuyRolledFood:InvokeServer(slotIndex)
											end)
										else
											buyOk, buySuccess = Fn.invokeRemoteByName("BuyRolledFood", slotIndex)
										end
										if buyOk and buySuccess then
											Counts.bought += 1
											boughtAny = true
											State.pendingRollLabel = "Bought " .. fname .. "!"
											Fn.updateRollStatus()
										end
										task.wait(0.1)
									else
										local fname = safeGet(food, "Name") or slotResult.Name
										State.pendingRollLabel = "Need $" .. Fn.shortNum(price) .. " for " .. fname
										Fn.updateRollStatus()
									end
								end
							end
						end

						if not boughtAny then
							State.pendingRollLabel = "Rolled (no match/cash)"
							Fn.updateRollStatus()
						end

						local rollPause = (typeof(Mod.FoodRollConfig) == "table" and safeGet(Mod.FoodRollConfig, "AUTO_ROLL_PAUSE")) or 0.8
						task.wait(math.max(0.25, rollPause * 0.45))
					else
						State.pendingRollLabel = "Roll cooldown / busy..."
						Fn.updateRollStatus()
						task.wait(0.5)
					end
				end
			end
		else
			Fn.stopWalk("Roll")
			if State.pendingRollLabel then
				State.pendingRollLabel = nil
				Fn.updateRollStatus()
			end
			task.wait(0.3)
		end
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if Fn.isRollUpgradeActive() and not Fn.isThrowPhaseActive() and os.clock() - Timers.rollUpgrade >= 1.5 then
			local stationPos = Fn.getRollStationPosition()
			local character = LocalPlayer.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if stationPos and root and (root.Position - stationPos).Magnitude <= Data.ROLL_STATION_RANGE and typeof(Mod.FoodRollConfig) == "table" then
				local bestUpgradeKey = nil
				local bestCost = math.huge
				local upgOrder = safeGet(Mod.FoodRollConfig, "UpgradeOrder")
				local upgs = safeGet(Mod.FoodRollConfig, "Upgrades")

				if typeof(upgOrder) == "table" and typeof(upgs) == "table" then
					for _, upgradeKey in ipairs(upgOrder) do
						local upgradeDef = safeGet(upgs, upgradeKey)
						local dataKey = typeof(upgradeDef) == "table" and safeGet(upgradeDef, "DataKey")
						local dataVal = dataKey and PlayerData:FindFirstChild(dataKey)
						local currentLv = if dataVal and dataVal:IsA("ValueBase") then dataVal.Value else 1
						local levels = typeof(upgradeDef) == "table" and safeGet(upgradeDef, "Levels")
						local nextLv = typeof(levels) == "table" and safeGet(levels, currentLv + 1)
						local cost = typeof(nextLv) == "table" and safeGet(nextLv, "Cost")
						if typeof(cost) == "number" and cost < bestCost then
							bestCost = cost
							bestUpgradeKey = upgradeKey
						end
					end
				end

				if bestUpgradeKey and Fn.getCash() >= bestCost then
					Timers.rollUpgrade = os.clock()
					if Mod.UpgradeFoodRoll then
						pcall(function()
							Mod.UpgradeFoodRoll:InvokeServer(bestUpgradeKey)
						end)
					else
						Fn.invokeRemoteByName("UpgradeFoodRoll", bestUpgradeKey)
					end
				end
			end
		end
		task.wait(0.5)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.autoBuyVendorEnabled and Fn.isNightActive() and not Fn.isLiveEventOverrideActive() then
			if State.vendorNightDone then
				State.vendorBusy = false
				Fn.stopWalk("NightVendor")
				State.pendingVendorLabel = "Stock bought (done for tonight)"
				Fn.updateVendorStatus()
				task.wait(1.0)
				continue
			end

			local vendorRoot = Fn.findVendorRoot()
			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")

			if vendorRoot and root and humanoid and humanoid.Health > 0 then
				State.vendorBusy = true
				Fn.updateThrowStatus()

				if OnPullUpBar.Value then
					State.pendingVendorLabel = "Leaving bench for vendor..."
					Fn.updateVendorStatus()
					if Mod.StopTraining then
						Mod.StopTraining:FireServer()
					end
					task.wait(0.45)
					continue
				end

				local cfgDist = (typeof(Mod.NightMarketConfig) == "table" and safeGet(Mod.NightMarketConfig, "BUY_DISTANCE")) or 45
				local buyDist = cfgDist - 6
				local dist = (root.Position - vendorRoot.Position).Magnitude
				if dist > buyDist then
					State.pendingVendorLabel = "Walking to Night Vendor..."
					Fn.updateVendorStatus()
					Fn.stepWalkTo(vendorRoot.Position, buyDist, "NightVendor", 80)
					task.wait(0.15)
					continue
				end

				Fn.stopWalk("NightVendor")

				if os.clock() - Timers.vendorCheck >= 1.5 then
					Timers.vendorCheck = os.clock()
					local infoOk, vendorInfo = Fn.invokeRemoteByName("VendorInfo")
					local buyRemoteName = "VendorBuy"
					local boughtAny = false
					local unboughtMatchingRemaining = 0

					if infoOk and typeof(vendorInfo) == "table" and vendorInfo.Active and typeof(vendorInfo.Items) == "table" then
						local cycleTag = vendorInfo.EndTime or vendorInfo.RefreshTime or vendorInfo.DespawnTime or vendorInfo.SpawnTime or vendorInfo.Seed
						if cycleTag ~= nil then
							local tagStr = "cycle_" .. tostring(cycleTag)
							if State.vendorSessionKey ~= "" and State.vendorSessionKey ~= tagStr then
								Fn.resetVendorSession(tagStr)
							elseif State.vendorSessionKey == "" then
								State.vendorSessionKey = tagStr
							end
						end

						for _, entry in ipairs(vendorInfo.Items) do
							if not isAlive() or not State.autoBuyVendorEnabled or not Fn.isNightActive() then
								break
							end
							if typeof(entry) ~= "table" or typeof(entry.Name) ~= "string" then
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
							local effectiveRemaining
							if rawStock < State.vendorInitialStock[itemName] then
								effectiveRemaining = rawStock
							else
								effectiveRemaining = math.max(0, rawStock - alreadyBought)
							end

							if effectiveRemaining <= 0 then
								State.vendorSoldOutItems[itemName] = true
								continue
							end

							local food = Fn.lookupFoodInfo(itemName)
							local price = tonumber(entry.Price) or (food and tonumber(safeGet(food, "Price"))) or 0
							if food and Fn.shouldBuyVendorFood(food) and price > 0 then
								while effectiveRemaining > 0 and Fn.getCash() >= price and isAlive() and State.autoBuyVendorEnabled and Fn.isNightActive() do
									State.pendingVendorLabel = string.format("Buying %s ($%s)...", itemName, Fn.shortNum(price))
									Fn.updateVendorStatus()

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

									Counts.vendorBought += 1
									boughtAny = true
									alreadyBought += 1
									State.vendorPurchasedCounts[itemName] = alreadyBought
									effectiveRemaining -= 1

									if typeof(res) == "table" and typeof(res.Items) == "table" then
										for _, updated in ipairs(res.Items) do
											if updated.Name == itemName then
												local updatedStock = tonumber(updated.Remaining) or tonumber(updated.Stock) or 0
												if updatedStock <= 0 or updated.Purchased == true or updated.SoldOut == true then
													effectiveRemaining = 0
												end
												break
											end
										end
									end

									if effectiveRemaining <= 0 then
										State.vendorSoldOutItems[itemName] = true
									end

									State.pendingVendorLabel = "Bought " .. itemName .. "!"
									Fn.updateVendorStatus()
									task.wait(0.15)
								end

								if not State.vendorSoldOutItems[itemName] and effectiveRemaining > 0 then
									unboughtMatchingRemaining += 1
								end
							end
						end
					end

					if unboughtMatchingRemaining == 0 then
						State.vendorNightDone = true
						State.pendingVendorLabel = if boughtAny then "Bought all stock (done for tonight)" else "No stock available (done for tonight)"
					else
						State.pendingVendorLabel = "Need more cash for remaining stock"
					end

					Fn.updateVendorStatus()
					State.vendorBusy = false
					Fn.updateThrowStatus()
				end
			else
				State.vendorBusy = false
				Fn.stopWalk("NightVendor")
				State.pendingVendorLabel = "Waiting for Night Vendor spawn..."
				Fn.updateVendorStatus()
				Fn.updateThrowStatus()
			end
		else
			if not Fn.isNightActive() or not State.autoBuyVendorEnabled then
				State.vendorBusy = false
			end
			Fn.stopWalk("NightVendor")
			if State.pendingVendorLabel then
				State.pendingVendorLabel = nil
				Fn.updateVendorStatus()
			end
		end
		task.wait(0.35)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if Fn.isSkipActive() then
			pcall(Fn.pressEggHatchContinue)
			Fn.stopThrowAnimations()
			task.wait(0.12)
		else
			task.wait(0.45)
		end
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		Fn.syncSkipSetting()
		Fn.handleRevealChoicesUi()

		if State.petStationBusy or State.christmasBusy then
			Timers.onPadIdleSince = 0
			Timers.noBalutSince = 0
			Fn.stopWalk("Throw")
			Fn.stopWalk("ThrowRearm")
			Fn.stopWalk("ThrowFallback")
			task.wait(0.25)
			continue
		end

		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local isWalkingStep = false
		local throwPhase = (typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle"

		if Fn.isThrowPhaseActive() and humanoid and root and humanoid.Health > 0 then
			if throwPhase == "Idle" then
				State.pendingThrowLabel = nil
				local heldTool = character:FindFirstChildWhichIsA("Tool")
				if heldTool and heldTool:GetAttribute("SeedTool") and not Fn.isBalutToolAllowed(heldTool) then
					humanoid:UnequipTools()
				end

				local balutTool, balutInfo = Fn.pickBestBalutTool()
				if not balutTool then
					Timers.onPadIdleSince = 0
					State.rearmingThrowPad = false
					Fn.stopWalk("Throw")
					Fn.stopWalk("ThrowRearm")

					if Timers.noBalutSince == 0 then
						Timers.noBalutSince = os.clock()
					end
					if os.clock() - Timers.noBalutSince >= 0.45 then
						if State.fallbackBenchWhenNoBalut then
							Fn.updateThrowStatus("No matching balut -> Bench fallback")
							Fn.updateBenchStatus()
							if not OnPullUpBar.Value then
								local benchTarget = Fn.getBenchTargetPosition()
								if benchTarget then
									isWalkingStep = true
									Fn.stepWalkTo(benchTarget, 3.5, "ThrowFallback", 45)
								end
							else
								Fn.stopWalk("ThrowFallback")
							end
						else
							Fn.stopWalk("ThrowFallback")
							Fn.updateThrowStatus("No matching balut!")
						end
					end
				else
					Timers.noBalutSince = 0
					Fn.stopWalk("ThrowFallback")

					if OnPullUpBar.Value then
						Timers.onPadIdleSince = 0
						Fn.stopWalk("Throw")
						Fn.stopWalk("ThrowRearm")
						Fn.updateThrowStatus("Leaving bench...")
						if Mod.StopTraining then
							Mod.StopTraining:FireServer()
						end
						task.wait(0.45)
					else
						local pad = Fn.getThrowPad()
						if not pad then
							Timers.onPadIdleSince = 0
							Fn.stopWalk("Throw")
							Fn.updateThrowStatus("Waiting for throw pad...")
						elseif balutTool.Parent ~= character then
							Timers.onPadIdleSince = 0
							Fn.stopWalk("Throw")
							Fn.updateThrowStatus(string.format("Equipping %s [%s]...", balutInfo.name, balutInfo.rarity))
							humanoid:EquipTool(balutTool)
							if Fn.isOnPad(pad, root.Position) then
								State.rearmingThrowPad = true
								isWalkingStep = true
								Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad), 1.5, "ThrowRearm", 75)
							end
						elseif not Fn.isOnPad(pad, root.Position) then
							Timers.onPadIdleSince = 0
							State.rearmingThrowPad = false
							Fn.stopWalk("ThrowRearm")
							isWalkingStep = true
							Fn.updateThrowStatus(string.format("Walking to pad (%s [%s])...", balutInfo.name, balutInfo.rarity))
							Fn.stepWalkTo(pad.Position, 2.5, "Throw", 70)
						else
							Fn.stopWalk("Throw")
							if Timers.onPadIdleSince == 0 then
								Timers.onPadIdleSince = os.clock()
							end
							if os.clock() - Timers.onPadIdleSince >= 1.25 or State.rearmingThrowPad then
								State.rearmingThrowPad = true
								isWalkingStep = true
								Fn.updateThrowStatus("Re-arming throw pad...")
								Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad), 1.5, "ThrowRearm", 75)
							else
								Fn.stopWalk("ThrowRearm")
								Fn.updateThrowStatus(string.format("Ready: %s [%s]", balutInfo.name, balutInfo.rarity))
							end
						end
					end
				end
			else
				Timers.onPadIdleSince = 0
				Timers.noBalutSince = 0
				State.rearmingThrowPad = false
				Fn.stopWalk("Throw")
				Fn.stopWalk("ThrowRearm")
				Fn.stopWalk("ThrowFallback")
				if Fn.isSkipActive() then
					Fn.stopThrowAnimations()
				end
				Fn.updateThrowStatus(State.pendingThrowLabel or ("Phase: " .. tostring(throwPhase)))
			end
		else
			Timers.onPadIdleSince = 0
			Timers.noBalutSince = 0
			State.rearmingThrowPad = false
			Fn.stopWalk("Throw")
			Fn.stopWalk("ThrowRearm")
			Fn.stopWalk("ThrowFallback")
			if Fn.isNightActive() and State.autoThrowAtNightEnabled and Fn.isNightVendorActive() and State.vendorBusy then
				Fn.updateThrowStatus("Paused (Night Vendor)")
			end
		end

		task.wait(if isWalkingStep then 0.12 elseif Fn.isThrowPhaseActive() then 0.2 else 0.35)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.autoChristmasWorldEnabled and os.clock() - Timers.christmasWorld >= 1.5 then
			Timers.christmasWorld = os.clock()
			local n = 0
			pcall(function()
				n = Fn.collectChristmasWorldTargets()
			end)
			if n > 0 then
				notify("Christmas Event", string.format("Opened %d present(s)!", n), 2)
			else
				Fn.updateChristmasStatus("Scanning presents...")
			end
		end

		if State.autoChristmasClaimsEnabled and os.clock() - Timers.christmasClaims >= 10 then
			Timers.christmasClaims = os.clock()
			pcall(Fn.claimAllChristmasRewards)
		end

		if State.autoUlanCatchEnabled then
			pcall(Fn.catchUlanDrops)
		end
		if State.autoFreeGiftsEnabled and os.clock() - Timers.freeGifts >= 5 then
			Timers.freeGifts = os.clock()
			pcall(Fn.claimFreeGiftsReady)
		end
		if State.autoDailyRewardsEnabled and os.clock() - Timers.dailyReward >= 30 then
			Timers.dailyReward = os.clock()
			pcall(Fn.claimDailyReward)
		end
		if State.autoOfflineEarningsEnabled and os.clock() - Timers.offlineEarn >= 20 then
			Timers.offlineEarn = os.clock()
			pcall(Fn.claimOfflineEarnings)
		end
		if State.autoIndexClaimEnabled and os.clock() - Timers.indexClaim >= 20 then
			Timers.indexClaim = os.clock()
			local n = 0
			pcall(function()
				n = Fn.claimAnimalIndex()
			end)
			if n > 0 then
				notify("Index", ("Claimed index reward(s) x%d"):format(n), 2)
			end
		end
		if State.autoGroupRewardsEnabled and os.clock() - Timers.groupReward >= 45 then
			Timers.groupReward = os.clock()
			pcall(Fn.claimGroupRewards)
		end
		if State.autoLuckyThrowEnabled then
			pcall(Fn.ensureLuckyThrowOn)
		end
		task.wait(0.45)
	end
end)

return {
	loaded = true,
}