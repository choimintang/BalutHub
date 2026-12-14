-- Balut Hub (Rewritten & Fixed)
-- Clean architecture with full game controller & config parity

local function restoreExecutorIdentity()
	pcall(function()
		if setthreadidentity then
			setthreadidentity(8)
		elseif syn and syn.set_thread_identity then
			syn.set_thread_identity(8)
		end
	end)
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
	warn("[Balut Hub] Failed to load Rayfield UI library.")
	return { loaded = false }
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local PathfindingService = game:GetService("PathfindingService")
local CollectionService = game:GetService("CollectionService")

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
	LoadingSubtitle = "Clean Rewritten Edition",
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

-- ============================================================================
-- STATE, COUNTS, TIMERS & MODULES
-- ============================================================================
local State = {
	running = true,
	modulesReady = false,
	hookedButton = nil,

	-- Bench
	autoBenchPressEnabled = false,
	autoUpgradeBenchEnabled = false,
	unlockBenchShiftEnabled = true,
	benchUpgradePhase = nil,

	-- Roll & Night Vendor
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

	-- Throw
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

	-- Full AFK & General
	fullAfkEnabled = false,
	afkPhase = "Idle",
	afkBenchSeconds = 60,
	afkRollSeconds = 20,
	afkThrowSeconds = 30,
	autoClaimAfkRewardsEnabled = false,
	autoLiveEventsEnabled = false,
	noLevelUpShakeEnabled = true,
	antiAfkEnabled = true,
	autoRebirthEnabled = false,

	-- Christmas & Ulan
	autoChristmasWorldEnabled = false,
	autoChristmasClaimsEnabled = false,
	christmasBusy = false,
	christmasStatusLabel = "Idle",
	autoUlanCatchEnabled = false,

	-- Extra Claims
	autoFreeGiftsEnabled = false,
	autoDailyRewardsEnabled = false,
	autoOfflineEarningsEnabled = false,
	autoIndexClaimEnabled = false,
	autoLuckyThrowEnabled = false,
	autoGroupRewardsEnabled = false,

	-- Pets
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

	-- Pending status labels
	pendingRollLabel = nil,
	pendingThrowLabel = nil,
	pendingVendorLabel = nil,
	pendingEventLabel = nil,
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
	ulanPoll = 0,
	onPadIdleSince = 0,
	noBalutSince = 0,
	aguinaldoCooldownUntil = 0,
}

local Mod = {
	RemoteConfig = nil,
	AreasConfig = nil,
	FoodConfig = nil,
	FoodRollConfig = nil,
	AnimalsConfig = nil,
	NightMarketConfig = nil,
	PullUpBarConfig = nil,
	BaseUpgradesConfig = nil,
	RebirthConfig = nil,
	InventoryConfig = nil,
	SellConfig = nil,
	SantaConfig = nil,
	PaskoConfig = nil,
	UlanNgBalutConfig = nil,
	SkipSetting = nil,
	ThrowInput = nil,
	origWaitForPress = nil,
	origLuckLand = nil,
	origLevelUp = nil,
	StopTraining = NetFolder:FindFirstChild("RE/RequestStopTraining"),
	RollFood = NetFolder:FindFirstChild("RF/RollFood"),
	BuyRolledFood = NetFolder:FindFirstChild("RF/BuyRolledFood"),
	UpgradeFoodRoll = NetFolder:FindFirstChild("RF/UpgradeFoodRoll"),
	ChristmasConfigs = {},
}

local Data = {
	BALUT_RARITY_ORDER = {
		"Common", "UnCommon", "Rare", "Epic", "Legendary", "Mythic", "Divine", "Secret", "Admin", "Event", "Limited",
	},
	BALUT_RARITY_RANK = {},
	BALUT_RARITY_RANK_LOWER = {},
	RESERVE_BALUT_OPTIONS = { "None (Throw All)" },

	PET_RARITY_ORDER = {
		"Common", "UnCommon", "Rare", "Epic", "Legendary", "Mythic", "Divine", "Cosmic", "Eternal",
	},
	PET_RARITY_RANK = {},
	PET_RARITY_RANK_LOWER = {},
	KEEP_PET_OPTIONS = { "None (Sell All Below $)" },

	SUFFIX_LIST = {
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
}

for _, item in ipairs(Data.SUFFIX_LIST) do
	Data.SUFFIX_MAP[string.lower(item.suffix)] = item.mult
end

local UI = { controls = {}, dropdowns = {} }
local Status = {}
local Fn = {}
local Connections = {}
local Cache = {}

local function isAlive()
	return State.running
end

local function trackConnection(signal, callback)
	if not signal then
		return nil
	end
	local conn = signal:Connect(function(...)
		if not isAlive() then
			return
		end
		callback(...)
	end)
	table.insert(Connections, conn)
	return conn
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

local function cacheGet(key, ttl, builder)
	local now = os.clock()
	local entry = Cache[key]
	if entry and (now - entry.at) <= ttl then
		return entry.val
	end
	local val = builder()
	Cache[key] = { val = val, at = now }
	return val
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
	return rawget(tbl, key)
end

local function dynRequire(modScript)
	if not modScript or not modScript:IsA("ModuleScript") then
		return nil
	end
	restoreExecutorIdentity()
	local ok, res = pcall(require, modScript)
	if ok then
		return res
	end
	return nil
end

-- ============================================================================
-- RARITY & DATA SYNCHRONIZATION (Including AreasConfig.RARITIES)
-- ============================================================================
local BALUT_CANONICAL_RARITIES = {
	"Common", "UnCommon", "Rare", "Epic", "Legendary", "Mythic", "Divine", "Secret", "Admin", "Event", "Limited",
}

local PET_CANONICAL_RARITIES = {
	"Common", "UnCommon", "Rare", "Epic", "Legendary", "Mythic", "Divine", "Cosmic", "Eternal",
}

local function rebuildBalutRarityTables()
	local canonicalIdx = {}
	for i, r in ipairs(BALUT_CANONICAL_RARITIES) do
		canonicalIdx[string.lower(r)] = i
	end
	table.sort(Data.BALUT_RARITY_ORDER, function(a, b)
		local ia = canonicalIdx[string.lower(a)] or 999
		local ib = canonicalIdx[string.lower(b)] or 999
		if ia ~= ib then
			return ia < ib
		end
		return a < b
	end)
	table.clear(Data.BALUT_RARITY_RANK)
	table.clear(Data.BALUT_RARITY_RANK_LOWER)
	table.clear(Data.RESERVE_BALUT_OPTIONS)
	table.insert(Data.RESERVE_BALUT_OPTIONS, "None (Throw All)")
	for idx, r in ipairs(Data.BALUT_RARITY_ORDER) do
		Data.BALUT_RARITY_RANK[r] = idx
		Data.BALUT_RARITY_RANK_LOWER[string.lower(r)] = idx
		table.insert(Data.RESERVE_BALUT_OPTIONS, r)
	end
end

local function rebuildPetRarityTables()
	local canonicalIdx = {}
	for i, r in ipairs(PET_CANONICAL_RARITIES) do
		canonicalIdx[string.lower(r)] = i
	end
	table.sort(Data.PET_RARITY_ORDER, function(a, b)
		local ia = canonicalIdx[string.lower(a)] or 999
		local ib = canonicalIdx[string.lower(b)] or 999
		if ia ~= ib then
			return ia < ib
		end
		return a < b
	end)
	table.clear(Data.PET_RARITY_RANK)
	table.clear(Data.PET_RARITY_RANK_LOWER)
	table.clear(Data.KEEP_PET_OPTIONS)
	table.insert(Data.KEEP_PET_OPTIONS, "None (Sell All Below $)")
	for idx, r in ipairs(Data.PET_RARITY_ORDER) do
		Data.PET_RARITY_RANK[r] = idx
		Data.PET_RARITY_RANK_LOWER[string.lower(r)] = idx
		table.insert(Data.KEEP_PET_OPTIONS, r)
	end
end

rebuildBalutRarityTables()
rebuildPetRarityTables()

local function registerBalutRarity(name)
	if typeof(name) ~= "string" or name == "" then
		return
	end
	local lower = string.lower(name)
	for _, existing in ipairs(Data.BALUT_RARITY_ORDER) do
		if string.lower(existing) == lower then
			return
		end
	end
	table.insert(Data.BALUT_RARITY_ORDER, name)
end

local function registerPetRarity(name)
	if typeof(name) ~= "string" or name == "" then
		return
	end
	local lower = string.lower(name)
	for _, existing in ipairs(Data.PET_RARITY_ORDER) do
		if string.lower(existing) == lower then
			return
		end
	end
	table.insert(Data.PET_RARITY_ORDER, name)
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
		or lower:find("holiday") ~= nil
end

local function parseConfigTable(modName, cfg)
	if typeof(cfg) ~= "table" then
		return
	end
	local lower = string.lower(modName)

	if isChristmasKeyword(modName) then
		Mod.ChristmasConfigs[modName] = cfg
	end

	-- Sync canonical rarities from AreasConfig.RARITIES
	if lower:find("areas") then
		local rarities = safeGet(cfg, "RARITIES") or safeGet(cfg, "Rarities")
		if typeof(rarities) == "table" then
			for _, r in ipairs(rarities) do
				registerBalutRarity(r)
				registerPetRarity(r)
			end
		end
	end

	if lower:find("food") and not lower:find("roll") then
		local foods = safeGet(cfg, "Foods")
		if typeof(foods) == "table" then
			local newBuyable = {}
			local newVendor = {}
			for _, f in pairs(foods) do
				if typeof(f) == "table" then
					local fname = safeGet(f, "Name")
					local rarity = safeGet(f, "Rarity")
					local price = safeGet(f, "Price")
					local score = safeGet(f, "Score") or safeGet(f, "Luck")
					if typeof(fname) == "string" and fname ~= "" then
						if typeof(rarity) == "string" then
							Data.foodRarityMap[fname] = rarity
							registerBalutRarity(rarity)
						end
						if typeof(price) == "number" then
							Data.foodPriceMap[fname] = price
						end
						if typeof(score) == "number" then
							Data.foodScoreMap[fname] = score
						end
						if safeGet(f, "NightMarket") or safeGet(f, "VendorOnly") or string.lower(rarity or "") == "admin" then
							table.insert(newVendor, fname)
						else
							table.insert(newBuyable, fname)
						end
					end
				end
			end
			if #newBuyable > 0 then
				table.sort(newBuyable)
				Data.buyableBalutNames = newBuyable
			end
			if #newVendor > 0 then
				table.sort(newVendor)
				Data.vendorBalutNames = newVendor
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
		local pets = safeGet(cfg, "Pets") or safeGet(cfg, "Animals")
		if typeof(pets) == "table" then
			for _, p in pairs(pets) do
				if typeof(p) == "table" then
					local r = safeGet(p, "Rarity")
					if typeof(r) == "string" then
						registerPetRarity(r)
					end
				end
			end
		end
	end

	if lower:find("levelup") then
		Mod.origLevelUp = {
			FOV_PUNCH = safeGet(cfg, "FOV_PUNCH"),
			SHAKE = safeGet(cfg, "SHAKE"),
			BANNER_SPARKS = safeGet(cfg, "BANNER_SPARKS"),
			BAR_SPARKS = safeGet(cfg, "BAR_SPARKS"),
		}
	end

	rebuildBalutRarityTables()
	rebuildPetRarityTables()
end

local function refreshDropdownOptions()
	restoreExecutorIdentity()
	local map = {
		{ drop = UI.dropdowns.minBuyRarityDropdown, opts = Data.BALUT_RARITY_ORDER },
		{ drop = UI.dropdowns.targetBalutDropdown, opts = Data.buyableBalutNames },
		{ drop = UI.dropdowns.minVendorRarityDropdown, opts = Data.BALUT_RARITY_ORDER },
		{ drop = UI.dropdowns.targetVendorBalutDropdown, opts = Data.vendorBalutNames },
		{ drop = UI.dropdowns.minDayThrowRarityDropdown, opts = Data.BALUT_RARITY_ORDER },
		{ drop = UI.dropdowns.reserveBalutRarityDropdown, opts = Data.RESERVE_BALUT_OPTIONS },
		{ drop = UI.dropdowns.maxFuseRarityDropdown, opts = Data.PET_RARITY_ORDER },
		{ drop = UI.dropdowns.minPetKeepRarityDropdown, opts = Data.KEEP_PET_OPTIONS },
	}
	for _, entry in ipairs(map) do
		if entry.drop and typeof(entry.drop.Refresh) == "function" then
			pcall(function()
				entry.drop:Refresh(entry.opts)
			end)
		end
	end
end

-- ============================================================================
-- NUMBER FORMATTING & REMOTE HELPERS
-- ============================================================================
function Fn.shortNum(n)
	if typeof(n) ~= "number" or n ~= n then
		return "0"
	end
	if n == math.huge then
		return "INF"
	end
	local abs = math.abs(n)
	for _, item in ipairs(Data.SUFFIX_LIST) do
		if abs >= item.mult then
			return string.format("%.2f%s", n / item.mult, item.suffix):gsub("%.00", "")
		end
	end
	return tostring(math.floor(n))
end

function Fn.parseSuffixNumber(str)
	if typeof(str) ~= "string" then
		return nil
	end
	local cleaned = str:gsub(",", ""):gsub("%$", ""):gsub("/s", ""):match("^%s*(.-)%s*$")
	if not cleaned or cleaned == "" then
		return nil
	end
	local numPart, sufPart = cleaned:match("^([%d%.]+)%s*(%a*)$")
	local base = tonumber(numPart)
	if not base then
		return nil
	end
	if sufPart and sufPart ~= "" then
		local mult = Data.SUFFIX_MAP[string.lower(sufPart)]
		if mult then
			return base * mult
		end
	end
	return base
end

function Fn.getSellPercent()
	local pctStr = tostring(State.maxPetSellText or ""):match("^%s*([%d%.]+)%s*%%%s*$")
	local pct = tonumber(pctStr)
	if pct and pct > 0 and pct <= 100 then
		return pct
	end
	return nil
end

function Fn.getCash()
	local m = LocalPlayer:GetAttribute("CashMantissa")
	local e = LocalPlayer:GetAttribute("CashExponent")
	if typeof(m) == "number" and typeof(e) == "number" then
		return m * (10 ^ e)
	end
	local cashVal = PlayerData:FindFirstChild("Cash") or PlayerData:FindFirstChild("Money")
	if cashVal and cashVal:IsA("ValueBase") and typeof(cashVal.Value) == "number" then
		return cashVal.Value
	end
	return 0
end

function Fn.getLevel()
	local lv = PlayerData:FindFirstChild("Level")
	return (lv and lv:IsA("ValueBase") and lv.Value) or LocalPlayer:GetAttribute("Level") or 1
end

function Fn.getRebirths()
	local rb = PlayerData:FindFirstChild("Rebirths")
	return (rb and rb:IsA("ValueBase") and rb.Value) or LocalPlayer:GetAttribute("Rebirths") or 0
end

function Fn.isNightActive()
	return Workspace:GetAttribute("IsNight") == true
end

function Fn.invokeRemoteByName(remoteName, ...)
	local args = { ... }
	local rf = NetFolder:FindFirstChild("RF/" .. remoteName)
	if rf and rf:IsA("RemoteFunction") then
		return pcall(function()
			return rf:InvokeServer(table.unpack(args))
		end)
	end
	local re = NetFolder:FindFirstChild("RE/" .. remoteName)
	if re and re:IsA("RemoteEvent") then
		return pcall(function()
			re:FireServer(table.unpack(args))
		end)
	end
	return false, nil
end

-- ============================================================================
-- NAVIGATION & PATHFINDING
-- ============================================================================
local NavState = {
	owner = nil,
	waypoints = nil,
	wpIndex = 1,
	lastGoal = nil,
	lastCompute = 0,
	stuckSince = 0,
	lastPos = nil,
}

function Fn.clearNav()
	NavState.owner = nil
	NavState.waypoints = nil
	NavState.wpIndex = 1
	NavState.lastGoal = nil
	NavState.stuckSince = 0
	NavState.lastPos = nil
end

function Fn.stopWalk(owner)
	if owner and NavState.owner and NavState.owner ~= owner then
		return
	end
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if hum and root then
		hum:MoveTo(root.Position)
	end
	Fn.clearNav()
end

function Fn.stepWalkTo(goalPos, stopRadius, owner, priority)
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and root and hum.Health > 0 and typeof(goalPos) == "Vector3") then
		return false
	end

	local flatDist = ((goalPos - root.Position) * Vector3.new(1, 0, 1)).Magnitude
	if flatDist <= (stopRadius or 3.5) then
		Fn.stopWalk(owner)
		return true
	end

	NavState.owner = owner
	local now = os.clock()

	if NavState.lastPos then
		if (root.Position - NavState.lastPos).Magnitude < 0.35 then
			if NavState.stuckSince == 0 then
				NavState.stuckSince = now
			elseif now - NavState.stuckSince >= 1.1 then
				hum.Jump = true
				NavState.lastCompute = 0
				NavState.stuckSince = now
			end
		else
			NavState.stuckSince = 0
		end
	end
	NavState.lastPos = root.Position

	local needRecompute = (not NavState.waypoints)
		or (not NavState.lastGoal)
		or ((NavState.lastGoal - goalPos).Magnitude > 6)
		or (now - NavState.lastCompute > 2.2)

	if needRecompute then
		NavState.lastCompute = now
		NavState.lastGoal = goalPos
		local path = PathfindingService:CreatePath({
			AgentRadius = 2.0,
			AgentHeight = 5.0,
			AgentCanJump = true,
			WaypointSpacing = 4.0,
		})
		local ok = pcall(function()
			path:ComputeAsync(root.Position, goalPos)
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			NavState.waypoints = path:GetWaypoints()
			NavState.wpIndex = 2
		else
			NavState.waypoints = nil
		end
	end

	if NavState.waypoints and NavState.waypoints[NavState.wpIndex] then
		local wp = NavState.waypoints[NavState.wpIndex]
		if wp.Action == Enum.PathWaypointAction.Jump then
			hum.Jump = true
		end
		hum:MoveTo(wp.Position)
		if ((wp.Position - root.Position) * Vector3.new(1, 0, 1)).Magnitude <= 3.0 then
			NavState.wpIndex += 1
		end
	else
		hum:MoveTo(goalPos)
	end
	return false
end

-- ============================================================================
-- PLOT & WORLD MARKER LOOKUPS
-- ============================================================================
function Fn.getOwnedPlot()
	return cacheGet("ownedPlot", 2.0, function()
		local functional = Workspace:FindFirstChild("Functional")
		local spawns = functional and functional:FindFirstChild("Spawns")
		local plots = spawns and spawns:FindFirstChild("Plots")
		if not plots then
			return nil
		end
		local ownerAttr = (typeof(Mod.PlotConfig) == "table" and safeGet(Mod.PlotConfig, "OWNER_ATTRIBUTE")) or "OwnerUserId"
		for _, plot in ipairs(plots:GetChildren()) do
			if plot:GetAttribute(ownerAttr) == LocalPlayer.UserId or plot:GetAttribute("Owner") == LocalPlayer.UserId then
				return plot
			end
		end
		return nil
	end)
end

function Fn.getPlotIndex()
	local plot = Fn.getOwnedPlot()
	if not plot then
		return nil
	end
	return plot.Name:match("%d+")
end

function Fn.getBaseMarkersFolder()
	local idx = Fn.getPlotIndex()
	if not idx then
		return nil
	end
	local functional = Workspace:FindFirstChild("Functional")
	local markers = functional and functional:FindFirstChild("BaseItemsSpawnCFrames")
	return markers and markers:FindFirstChild(idx)
end

function Fn.getBenchTargetPosition()
	local markers = Fn.getBaseMarkersFolder()
	local barMarker = markers and markers:FindFirstChild("PullUpBarCFrame")
	if barMarker and barMarker:IsA("BasePart") then
		return barMarker.Position
	end
	local plot = Fn.getOwnedPlot()
	if plot then
		local setup = plot:FindFirstChild("ClientPullUpBarSetup")
		local ring = setup and setup:FindFirstChild("PullUpRangeRing")
		if ring then
			return ring:GetPivot().Position
		end
	end
	return nil
end

function Fn.getBenchUpgradePad()
	local plot = Fn.getOwnedPlot()
	local setup = plot and plot:FindFirstChild("ClientPullUpBarSetup")
	local pad = setup and setup:FindFirstChild("UpgradeBarPad")
	return pad and pad:FindFirstChild("Button")
end

function Fn.getRollStationPosition()
	return cacheGet("rollPos", 3.0, function()
		local markers = Fn.getBaseMarkersFolder()
		local rollMarker = markers and (markers:FindFirstChild("FoodRollCFrame") or markers:FindFirstChild("RollFoodCFrame"))
		if rollMarker and rollMarker:IsA("BasePart") then
			return rollMarker.Position
		end
		local plot = Fn.getOwnedPlot()
		if plot then
			for _, desc in ipairs(plot:GetDescendants()) do
				if desc.Name == "RollPanel" or desc.Name == "LeverArm" then
					local part = desc:IsA("BasePart") and desc or desc:FindFirstChildWhichIsA("BasePart", true)
					if part then
						return part.Position
					end
				end
			end
		end
		return nil
	end)
end

function Fn.getThrowPad()
	return cacheGet("throwPad", 3.0, function()
		local plot = Fn.getOwnedPlot()
		if plot then
			local pad = plot:FindFirstChild("ThrowPad", true) or plot:FindFirstChild("LaunchPad", true)
			if pad then
				return pad:IsA("BasePart") and pad or pad:FindFirstChildWhichIsA("BasePart", true)
			end
		end
		local markers = Fn.getBaseMarkersFolder()
		local throwMarker = markers and (markers:FindFirstChild("ThrowPadCFrame") or markers:FindFirstChild("ThrowCFrame"))
		if throwMarker and throwMarker:IsA("BasePart") then
			return throwMarker
		end
		return nil
	end)
end

function Fn.isOnPad(pad, pos)
	if not pad then
		return false
	end
	local padPos = pad:IsA("BasePart") and pad.Position or pad:GetPivot().Position
	return ((pos - padPos) * Vector3.new(1, 0, 1)).Magnitude <= 4.5
end

function Fn.getThrowPadRearmPoint(pad)
	local cf = pad:IsA("BasePart") and pad.CFrame or pad:GetPivot()
	return (cf * CFrame.new(0, 0, 8)).Position
end

-- ============================================================================
-- ULAN NG BALUT (BALUT RAIN) - HIGH PRIORITY OVERRIDE
-- ============================================================================
local ActiveUlanDrops = {}
local HookedUlanRemotes = {}

local function getUlanConfigValues()
	local cfg = Mod.UlanNgBalutConfig
	if not cfg then
		local evFolder = SharedFolder:FindFirstChild("Configs") and SharedFolder.Configs:FindFirstChild("Events")
		local mod = evFolder and evFolder:FindFirstChild("UlanNgBalutConfig")
		if mod then
			cfg = dynRequire(mod)
			Mod.UlanNgBalutConfig = cfg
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
	ActiveUlanDrops[tostring(id)] = {
		id = id,
		pos = pos,
		tierId = tierId,
		landAt = landTs,
		goneAt = landTs + lifetime,
	}
end

local function removeUlanDropById(id)
	if id == nil then
		return
	end
	ActiveUlanDrops[tostring(id)] = nil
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
			if typeof(cDef) == "table" and typeof(safeGet(cDef, "Name")) == "string" then
				info.catch = safeGet(cDef, "Name")
			end
			if typeof(gDef) == "table" and typeof(safeGet(gDef, "Name")) == "string" then
				info.getDrops = safeGet(gDef, "Name")
			end
			if typeof(dDef) == "table" and typeof(safeGet(dDef, "Name")) == "string" then
				info.drop = safeGet(dDef, "Name")
			end
			if typeof(rDef) == "table" and typeof(safeGet(rDef, "Name")) == "string" then
				info.caught = safeGet(rDef, "Name")
			end
		end
		return info
	end)
end

local function setupUlanListeners()
	local rem = discoverUlanRemotes()
	local dropEv = NetFolder:FindFirstChild("RE/" .. rem.drop)
	if dropEv and dropEv:IsA("RemoteEvent") and not HookedUlanRemotes[dropEv] then
		HookedUlanRemotes[dropEv] = true
		trackConnection(dropEv.OnClientEvent, function(id, pos, tierId, landsAt)
			registerUlanDrop(id, pos, tierId, landsAt)
		end)
	end
	local caughtEv = NetFolder:FindFirstChild("RE/" .. rem.caught)
	if caughtEv and caughtEv:IsA("RemoteEvent") and not HookedUlanRemotes[caughtEv] then
		HookedUlanRemotes[caughtEv] = true
		trackConnection(caughtEv.OnClientEvent, function(id)
			removeUlanDropById(id)
		end)
	end
end

Fn.setupUlanListeners = setupUlanListeners

function Fn.isUlanActive()
	if not State.autoUlanCatchEnabled then
		return false
	end
	local activeEvents = ReplicatedStorage:FindFirstChild("ActiveEvents")
	if activeEvents and (activeEvents:FindFirstChild("UlanNgBalut") or activeEvents:FindFirstChild("BalutRain")) then
		return true
	end
	local now = Workspace:GetServerTimeNow()
	for k, drop in pairs(ActiveUlanDrops) do
		if now < drop.goneAt then
			return true
		else
			ActiveUlanDrops[k] = nil
		end
	end
	return false
end

function Fn.catchUlanDrops()
	setupUlanListeners()
	local rem = discoverUlanRemotes()
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return 0
	end

	local now = Workspace:GetServerTimeNow()
	local hasAny = false
	for k, drop in pairs(ActiveUlanDrops) do
		if now >= drop.goneAt then
			ActiveUlanDrops[k] = nil
		else
			hasAny = true
		end
	end

	local pollInterval = if hasAny then 2.5 else 1.0
	if os.clock() - (Timers.ulanPoll or 0) >= pollInterval then
		Timers.ulanPoll = os.clock()
		local ok, drops = Fn.invokeRemoteByName(rem.getDrops)
		if ok and typeof(drops) == "table" then
			for _, tuple in ipairs(drops) do
				if typeof(tuple) == "table" and tuple[1] ~= nil and typeof(tuple[2]) == "Vector3" then
					registerUlanDrop(tuple[1], tuple[2], tuple[3], tuple[4])
				end
			end
		end
	end

	local pickupRadius = getUlanConfigValues()
	local candidates = {}
	local caught = 0

	for k, drop in pairs(ActiveUlanDrops) do
		if now >= drop.goneAt then
			ActiveUlanDrops[k] = nil
		else
			local flatDist = ((drop.pos - root.Position) * Vector3.new(1, 0, 1)).Magnitude
			local isLanded = now >= drop.landAt
			if isLanded and flatDist <= pickupRadius + 2.0 then
				local ok, res = Fn.invokeRemoteByName(rem.catch, drop.id)
				if ok and res ~= false then
					ActiveUlanDrops[k] = nil
					caught += 1
					Counts.ulanCaught += 1
				end
			else
				table.insert(candidates, {
					drop = drop,
					flatDist = flatDist,
					isLanded = isLanded,
				})
			end
		end
	end

	if #candidates > 0 then
		table.sort(candidates, function(a, b)
			if a.isLanded ~= b.isLanded then
				return a.isLanded
			end
			return a.flatDist < b.flatDist
		end)
		local target = candidates[1].drop
		if OnPullUpBar.Value then
			if Mod.StopTraining then
				Mod.StopTraining:FireServer()
			end
		else
			Fn.stepWalkTo(target.pos, math.max(3.5, pickupRadius - 2.5), "UlanCatch", 95)
		end
	else
		Fn.stopWalk("UlanCatch")
	end
	return caught
end

-- ============================================================================
-- CHRISTMAS, SANTA GIFTS, SIMBANG GABI & AGUINALDO (FIXED)
-- ============================================================================
local OpenedChristmasRefs = setmetatable({}, { __mode = "k" })
local HookedSantaFolders = setmetatable({}, { __mode = "k" })
local SantaWatcherStarted = false
local SantaWakeSignal = false

function Fn.updateChristmasStatus(detail)
	if detail then
		State.christmasStatusLabel = detail
	end
	if Status.christmas then
		Status.christmas:Set(string.format(
			"%s | Presents: %d | Rewards: %d",
			State.christmasStatusLabel,
			Counts.christmasPresents,
			Counts.christmasRewards
		))
	end
end

function Fn.discoverChristmasRemotes()
	return cacheGet("christmasRemotes", 15.0, function()
		local info = {
			simbangStatus = "SimbangGabiStatus",
			simbangClaim = "SimbangGabiClaim",
			aguinaldoClaim = { "PaskoAguinaldo", "Aguinaldo" },
			genericClaims = {},
		}
		local paskoDef = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "Pasko")
		if typeof(paskoDef) == "table" then
			local st = safeGet(paskoDef, "SimbangStatus")
			local cl = safeGet(paskoDef, "SimbangClaim")
			local ag = safeGet(paskoDef, "Aguinaldo")
			if typeof(st) == "table" and typeof(safeGet(st, "Name")) == "string" then
				info.simbangStatus = safeGet(st, "Name")
			end
			if typeof(cl) == "table" and typeof(safeGet(cl, "Name")) == "string" then
				info.simbangClaim = safeGet(cl, "Name")
			end
			if typeof(ag) == "table" and typeof(safeGet(ag, "Name")) == "string" then
				info.aguinaldoClaim = { safeGet(ag, "Name") }
			end
		end
		for _, child in ipairs(NetFolder:GetChildren()) do
			local stripped = child.Name:gsub("^R[FE]/", "")
			local lower = string.lower(stripped)
			if isChristmasKeyword(stripped) and (lower:find("claim") or lower:find("redeem") or lower:find("gift")) then
				if stripped ~= info.simbangClaim and not table.find(info.genericClaims, stripped) then
					table.insert(info.genericClaims, stripped)
				end
			end
		end
		return info
	end)
end

function Fn.getSantaGiftsFolder()
	local santaCfg = Mod.SantaConfig or Mod.ChristmasConfigs["SantaConfig"]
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
	if santaFolder then
		for _, child in ipairs(santaFolder:GetChildren()) do
			local part = child:IsA("BasePart") and child or child:FindFirstChildWhichIsA("BasePart", true)
			if part and not Fn.isSantaGiftOpened(part) and not (sessionSkipped and sessionSkipped[part]) then
				local prompt = child:FindFirstChildWhichIsA("ProximityPrompt", true)
				table.insert(targets, {
					kind = "Present",
					part = part,
					prompt = prompt,
					landTime = Fn.getSantaGiftLandTime(part),
				})
			end
		end
	end

	-- Also check Carolers NPCs if Aguinaldo cooldown is ready (from PaskoConfig.AGUINALDO)
	local activeEvents = ReplicatedStorage:FindFirstChild("ActiveEvents")
	if activeEvents and activeEvents:FindFirstChild("PaskongPinoy") and os.clock() >= Timers.aguinaldoCooldownUntil then
		for _, obj in ipairs(Workspace:GetChildren()) do
			if obj:IsA("Model") and string.lower(obj.Name):find("carol") then
				local cRoot = obj.PrimaryPart or obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChildWhichIsA("BasePart")
				if cRoot and not (sessionSkipped and sessionSkipped[cRoot]) then
					table.insert(targets, {
						kind = "Caroler",
						part = cRoot,
						prompt = obj:FindFirstChildWhichIsA("ProximityPrompt", true),
						landTime = 0,
					})
				end
			end
		end
	end

	return targets
end

function Fn.triggerSantaPrompt(part, prompt, attempt)
	if not part or not part.Parent then
		return false
	end
	if not prompt then
		prompt = part:FindFirstChildWhichIsA("ProximityPrompt", true)
			or (part.Parent and part.Parent:FindFirstChildWhichIsA("ProximityPrompt", true))
	end
	if not prompt then
		return false
	end
	local holdDur = prompt.HoldDuration or 0.4
	if typeof(fireproximityprompt) == "function" then
		pcall(function()
			fireproximityprompt(prompt)
		end)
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

function Fn.walkToSantaTarget(targetPart, stopRange, maxTime)
	local deadline = os.clock() + (maxTime or 25)
	while os.clock() < deadline do
		if not isAlive() or not State.autoChristmasWorldEnabled then
			break
		end
		if not targetPart or not targetPart.Parent or Fn.isSantaGiftOpened(targetPart) then
			break
		end
		local char = LocalPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root then
			break
		end
		local remDist = ((targetPart.Position - root.Position) * Vector3.new(1, 0, 1)).Magnitude
		if remDist <= stopRange then
			Fn.stopWalk("Christmas")
			return true
		end
		Fn.updateChristmasStatus(string.format("Walking to target (%d studs)...", math.floor(remDist)))
		Fn.stepWalkTo(targetPart.Position, stopRange, "Christmas", 85)
		task.wait(0.15)
	end
	Fn.stopWalk("Christmas")
	return false
end

-- Single unified, pcall-guarded collector (duplicate removed)
function Fn.collectChristmasWorldTargets()
	if State.christmasBusy then
		return 0
	end
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (root and hum and hum.Health > 0) then
		return 0
	end

	local sessionSkipped = {}
	if #Fn.findChristmasWorldTargets(sessionSkipped) == 0 then
		return 0
	end

	State.christmasBusy = true
	local collected = 0

	local ok, err = pcall(function()
		if OnPullUpBar and OnPullUpBar.Value and Mod.StopTraining then
			Mod.StopTraining:FireServer()
			task.wait(0.45)
		end

		local santaCfg = Mod.SantaConfig or Mod.ChristmasConfigs["SantaConfig"]
		local actDist = (typeof(santaCfg) == "table" and safeGet(santaCfg, "ACTIVATION_DISTANCE")) or 11
		local stopRange = math.max(4.5, actDist - 4.5)

		while isAlive() and State.autoChristmasWorldEnabled do
			char = LocalPlayer.Character
			root = char and char:FindFirstChild("HumanoidRootPart")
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
				return (a.part.Position - root.Position).Magnitude < (b.part.Position - root.Position).Magnitude
			end)

			local target = targets[1]
			Fn.walkToSantaTarget(target.part, stopRange, 22)

			if not isAlive() or not State.autoChristmasWorldEnabled then
				break
			end
			if not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
				continue
			end

			if target.kind == "Present" then
				local waitUntil = target.landTime + 0.15
				while isAlive() and State.autoChristmasWorldEnabled and target.part.Parent and not Fn.isSantaGiftOpened(target.part) do
					local remFall = waitUntil - Workspace:GetServerTimeNow()
					if remFall <= 0 then
						break
					end
					Fn.updateChristmasStatus(string.format("Waiting for present to land (%.1fs)...", remFall))
					task.wait(math.min(0.2, remFall))
				end
			end

			char = LocalPlayer.Character
			root = char and char:FindFirstChild("HumanoidRootPart")
			if not root or not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
				continue
			end

			if (root.Position - target.part.Position).Magnitude <= actDist + 3.0 then
				if target.kind == "Caroler" then
					local rem = Fn.discoverChristmasRemotes()
					local agName = rem.aguinaldoClaim[1] or "PaskoAguinaldo"
					local okAg, resAg = Fn.invokeRemoteByName(agName)
					if okAg and typeof(resAg) == "table" then
						if resAg.Ok then
							collected += 1
							Counts.christmasRewards += 1
							Timers.aguinaldoCooldownUntil = os.clock() + (resAg.Cooldown or 600)
							Fn.updateChristmasStatus("Received Aguinaldo from Carolers!")
						elseif resAg.Wait then
							Timers.aguinaldoCooldownUntil = os.clock() + resAg.Wait
						end
					end
					sessionSkipped[target.part] = true
				else
					for attempt = 1, 3 do
						if not isAlive() or not State.autoChristmasWorldEnabled or not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
							break
						end
						Fn.updateChristmasStatus("Opening present...")
						Fn.triggerSantaPrompt(target.part, target.prompt, attempt)
						task.wait(0.2)
						if Fn.isSantaGiftOpened(target.part) then
							break
						end
					end
					if Fn.isSantaGiftOpened(target.part) then
						collected += 1
						Counts.christmasPresents += 1
						Fn.updateChristmasStatus("Opened present!")
					else
						sessionSkipped[target.part] = true
					end
				end
			else
				sessionSkipped[target.part] = true
			end
		end
	end)

	if not ok then
		warn("[Balut Hub] collectChristmasWorldTargets error:", err)
	end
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
		local santaCfg = Mod.SantaConfig or Mod.ChristmasConfigs["SantaConfig"]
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

function Fn.claimAllChristmasRewards()
	local rem = Fn.discoverChristmasRemotes()
	local claimedCount = 0

	local simbangStatusName = rem.simbangStatus or "SimbangGabiStatus"
	local simbangClaimName = rem.simbangClaim or "SimbangGabiClaim"
	local okStatus, status = Fn.invokeRemoteByName(simbangStatusName)
	local daysToTry = {}
	local canTrySimbang = true

	if okStatus and typeof(status) == "table" then
		if status.CanClaim == false and status.Ready == false then
			canTrySimbang = false
		elseif typeof(status.Day) == "number" then
			table.insert(daysToTry, status.Day)
		end
	end

	if canTrySimbang then
		if #daysToTry == 0 then
			for d = 1, 9 do
				table.insert(daysToTry, d)
			end
		end
		local triedDay = {}
		for _, d in ipairs(daysToTry) do
			if not triedDay[d] then
				triedDay[d] = true
				local okDay, resDay = Fn.invokeRemoteByName(simbangClaimName, d)
				if okDay and resDay ~= false and resDay ~= nil then
					if typeof(resDay) ~= "table" or (resDay.Success ~= false and resDay.Error == nil and resDay.Ok ~= false) then
						claimedCount += 1
					end
				end
				task.wait(0.1)
			end
		end
	end

	local aguinaldoList = if #rem.aguinaldoClaim > 0 then rem.aguinaldoClaim else { "PaskoAguinaldo" }
	for _, agName in ipairs(aguinaldoList) do
		local okAg, resAg = Fn.invokeRemoteByName(agName)
		if okAg and typeof(resAg) == "table" and resAg.Ok == true then
			claimedCount += 1
		end
		task.wait(0.1)
	end

	for _, genName in ipairs(rem.genericClaims) do
		local okGen, resGen = Fn.invokeRemoteByName(genName)
		if okGen and resGen ~= false and resGen ~= nil then
			if typeof(resGen) ~= "table" or (resGen.Success ~= false and resGen.Error == nil) then
				claimedCount += 1
			end
		end
		task.wait(0.1)
	end

	if claimedCount > 0 then
		Counts.christmasRewards += claimedCount
		Fn.updateChristmasStatus(string.format("Claimed %d reward(s)!", claimedCount))
	end
	return claimedCount > 0
end

-- ============================================================================
-- LIVE EVENTS OVERRIDE (UFO, DISCO, LANGIT-LUPA, PATINTERO)
-- ============================================================================
function Fn.isLiveEventOverrideActive()
	if not State.autoLiveEventsEnabled then
		return false
	end
	local activeEvents = ReplicatedStorage:FindFirstChild("ActiveEvents")
	if not activeEvents then
		return false
	end
	for _, ev in ipairs(activeEvents:GetChildren()) do
		local lower = string.lower(ev.Name)
		if lower:find("ufo") or lower:find("disco") or lower:find("budots") or lower:find("langit") or lower:find("patintero") then
			return true
		end
	end
	return false
end

function Fn.stepLiveEvents()
	local activeEvents = ReplicatedStorage:FindFirstChild("ActiveEvents")
	if not activeEvents then
		State.pendingEventLabel = nil
		return false
	end
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end

	-- 1. Langit-Lupa (stand on elevated/safe "Up" platforms when Lupa phase is active)
	if activeEvents:FindFirstChild("LangitLupa") then
		local bestPlat = nil
		local bestDist = math.huge
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj:IsA("BasePart") and (obj:GetAttribute("State") == "Up" or obj.Name:find("LangitPlatform")) then
				local d = ((obj.Position - root.Position) * Vector3.new(1, 0, 1)).Magnitude
				if d < bestDist then
					bestDist = d
					bestPlat = obj
				end
			end
		end
		if bestPlat then
			State.pendingEventLabel = "Langit-Lupa: Moving to safe platform"
			Fn.stepWalkTo(bestPlat.Position + Vector3.new(0, 3, 0), 3.0, "LiveEvent", 90)
			return true
		end
	end

	-- 2. UFO / Disco / Budots
	for _, ev in ipairs(activeEvents:GetChildren()) do
		local lower = string.lower(ev.Name)
		if lower:find("ufo") or lower:find("disco") or lower:find("budots") then
			State.pendingEventLabel = "Event Active: " .. ev.Name
			for _, obj in ipairs(Workspace:GetDescendants()) do
				if obj:IsA("BasePart") and (string.lower(obj.Name):find("ufo") or string.lower(obj.Name):find("dance") or string.lower(obj.Name):find("disco")) then
					Fn.stepWalkTo(obj.Position, 6.0, "LiveEvent", 85)
					return true
				end
			end
			return true
		end
	end

	State.pendingEventLabel = nil
	Fn.stopWalk("LiveEvent")
	return false
end

-- ============================================================================
-- BENCH PRESS, 2X BOOST & BENCH UPGRADES
-- ============================================================================
function Fn.getBalutRarityRank(rarityName)
	if typeof(rarityName) ~= "string" or rarityName == "" then
		return 1
	end
	return Data.BALUT_RARITY_RANK[rarityName] or Data.BALUT_RARITY_RANK_LOWER[string.lower(rarityName)] or 1
end

function Fn.getPetRarityRank(rarityName)
	if typeof(rarityName) ~= "string" or rarityName == "" then
		return 1
	end
	return Data.PET_RARITY_RANK[rarityName] or Data.PET_RARITY_RANK_LOWER[string.lower(rarityName)] or 1
end

function Fn.isNightOverrideActive()
	if not Fn.isNightActive() then
		return false
	end
	if State.autoBuyVendorEnabled and not State.vendorNightDone then
		return true
	end
	if State.autoThrowAtNightEnabled then
		return true
	end
	return false
end

function Fn.isBenchPhaseActive()
	if Fn.isLiveEventOverrideActive() or Fn.isNightOverrideActive() or State.christmasBusy or Fn.isUlanActive() then
		return false
	end
	if State.fullAfkEnabled then
		return State.afkPhase == "Bench"
	end
	return State.autoBenchPressEnabled
end

function Fn.isBenchUpgradeActive()
	if Fn.isLiveEventOverrideActive() or Fn.isNightOverrideActive() or State.christmasBusy or Fn.isUlanActive() then
		return false
	end
	if State.fullAfkEnabled then
		return State.afkPhase == "Bench" and State.autoUpgradeBenchEnabled
	end
	return State.autoUpgradeBenchEnabled
end

function Fn.isAuto2xActive()
	return State.autoBenchPressEnabled or State.fullAfkEnabled or OnPullUpBar.Value
end

function Fn.enforceBenchShiftUnlock()
	if State.unlockBenchShiftEnabled then
		pcall(function()
			LocalPlayer.DevEnableMouseLock = true
		end)
	end
end

function Fn.bindCharacterBenchWatcher(char)
	if not char then
		return
	end
	trackConnection(char:GetAttributeChangedSignal("OnPullUpBar"), function()
		if OnPullUpBar.Value then
			Timers.benchMountedAt = os.clock()
		end
	end)
end

function Fn.ensureButtonHooked()
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return
	end
	local hud = pg:FindFirstChild("HUD")
	local barFrame = hud and (hud:FindFirstChild("PullUpBar") or hud:FindFirstChild("X2Boost", true))
	local btn = barFrame and barFrame:FindFirstChildWhichIsA("GuiButton", true)
	if btn and State.hookedButton ~= btn then
		State.hookedButton = btn
		trackConnection(btn.Activated, function()
			Counts.click += 1
		end)
	end
end

function Fn.tryClickX2()
	if not OnPullUpBar.Value or PullUpBarX2Active.Value then
		return
	end
	local remName = "RequestX2"
	local barCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "PullUpBar")
	if typeof(barCfg) == "table" then
		local xDef = safeGet(barCfg, "RequestX2") or safeGet(barCfg, "ActivateX2")
		if typeof(xDef) == "table" and typeof(safeGet(xDef, "Name")) == "string" then
			remName = safeGet(xDef, "Name")
		end
	end
	local re = NetFolder:FindFirstChild("RE/" .. remName)
	if re and re:IsA("RemoteEvent") then
		pcall(function()
			re:FireServer()
		end)
	end
end

function Fn.tryUpgradeBench()
	if os.clock() - Timers.benchUpgrade < 2.0 then
		return
	end
	local lvVal = PlayerData:FindFirstChild("PullUpBarLevel")
	local curLv = (lvVal and lvVal:IsA("ValueBase") and lvVal.Value) or 1
	local cfg = Mod.PullUpBarConfig
	if typeof(cfg) == "table" then
		local maxLv = safeGet(cfg, "MAX_LEVEL") or 99
		if curLv >= maxLv then
			State.benchUpgradePhase = nil
			return
		end
		local levels = safeGet(cfg, "Levels")
		local nextInfo = typeof(levels) == "table" and levels[curLv + 1]
		local cost = typeof(nextInfo) == "table" and safeGet(nextInfo, "UpgradeCost")
		if typeof(cost) == "number" and Fn.getCash() < cost then
			State.benchUpgradePhase = nil
			return
		end
	end

	Timers.benchUpgrade = os.clock()
	local remName = "RequestUpgrade"
	local barCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "PullUpBar")
	if typeof(barCfg) == "table" then
		local uDef = safeGet(barCfg, "RequestUpgrade")
		if typeof(uDef) == "table" and typeof(safeGet(uDef, "Name")) == "string" then
			remName = safeGet(uDef, "Name")
		end
	end
	local re = NetFolder:FindFirstChild("RE/" .. remName)
	if re and re:IsA("RemoteEvent") then
		pcall(function()
			re:FireServer()
		end)
	end
end

-- ============================================================================
-- BALUT ROLL & NIGHT VENDOR (WITH LOCKOUT FIX)
-- ============================================================================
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

function Fn.lookupFoodInfo(foodName)
	if typeof(Mod.FoodConfig) == "table" and typeof(Mod.FoodConfig.Get) == "function" then
		local ok, res = pcall(Mod.FoodConfig.Get, foodName)
		if ok and typeof(res) == "table" then
			return res
		end
	end
	return {
		Name = foodName,
		Rarity = Data.foodRarityMap[foodName] or "Common",
		Price = Data.foodPriceMap[foodName] or 0,
		Score = Data.foodScoreMap[foodName] or 1,
	}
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

function Fn.shouldBuyFood(food)
	local mode = State.rollBuyMode
	if mode == "All Affordable" then
		return true
	elseif mode == "Specific Balut" then
		return (safeGet(food, "Name") or "") == State.targetBalutName
	else
		local r = safeGet(food, "Rarity") or "Common"
		return Fn.getBalutRarityRank(r) >= Fn.getBalutRarityRank(State.minBuyRarity)
	end
end

function Fn.shouldBuyVendorFood(food)
	local mode = State.vendorBuyMode
	if mode == "All Affordable" then
		return true
	elseif mode == "Specific Balut" then
		return (safeGet(food, "Name") or "") == State.targetVendorBalutName
	else
		local r = safeGet(food, "Rarity") or "Common"
		return Fn.getBalutRarityRank(r) >= Fn.getBalutRarityRank(State.minVendorRarity)
	end
end

function Fn.resetVendorSession(key)
	State.vendorSessionKey = key or ""
	State.vendorNightDone = false
	State.vendorBusy = false
	table.clear(State.vendorPurchasedCounts)
	table.clear(State.vendorInitialStock)
	table.clear(State.vendorSoldOutItems)
end

function Fn.findVendorRoot()
	return cacheGet("nightVendorRoot", 2.0, function()
		local cfg = Mod.NightMarketConfig
		local npcName = (typeof(cfg) == "table" and safeGet(cfg, "NPC_NAME")) or "NightVendor"
		local found = Workspace:FindFirstChild(npcName, true)
		if found then
			return found:IsA("BasePart") and found or (found:FindFirstChild("HumanoidRootPart") or found:FindFirstChildWhichIsA("BasePart", true))
		end
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj:IsA("Model") and string.lower(obj.Name):find("vendor") then
				return obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChildWhichIsA("BasePart", true)
			end
		end
		return nil
	end)
end

-- ============================================================================
-- THROW AUTOMATION & SKIP EFFECTS
-- ============================================================================
function Fn.isNightVendorActive()
	return Fn.isNightActive() and State.autoBuyVendorEnabled and not State.vendorNightDone
end

function Fn.isThrowPhaseActive()
	if Fn.isLiveEventOverrideActive() or State.christmasBusy or Fn.isUlanActive() then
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

function Fn.isSkipActive()
	return State.skipThrowEnabled and Fn.isThrowPhaseActive()
end

function Fn.syncSkipSetting()
	local active = Fn.isSkipActive()
	if active == State.appliedSkipActive then
		return
	end
	State.appliedSkipActive = active
	if typeof(Mod.SkipSetting) == "table" then
		if active then
			State.savedSkipSetting = safeGet(Mod.SkipSetting, "Enabled")
			pcall(function()
				Mod.SkipSetting.Enabled = true
			end)
		elseif State.savedSkipSetting ~= nil then
			pcall(function()
				Mod.SkipSetting.Enabled = State.savedSkipSetting
			end)
		end
	end
end

function Fn.syncThrowSkipTimers(enabled)
	if not enabled and typeof(Mod.SkipSetting) == "table" and State.savedSkipSetting ~= nil then
		pcall(function()
			Mod.SkipSetting.Enabled = State.savedSkipSetting
		end)
	end
end

function Fn.installGameHooks()
	if typeof(Mod.ThrowInput) == "table" and typeof(Mod.ThrowInput.WaitForPress) == "function" and not Mod.origWaitForPress then
		Mod.origWaitForPress = Mod.ThrowInput.WaitForPress
		Mod.ThrowInput.WaitForPress = function(...)
			if Fn.isThrowPhaseActive() then
				task.wait(0.05)
				return 1.0
			end
			return Mod.origWaitForPress(...)
		end
	end
end

function Fn.pressEggHatchContinue()
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return
	end
	for _, gui in ipairs(pg:GetDescendants()) do
		if gui:IsA("GuiButton") and gui.Visible then
			local lower = string.lower(gui.Name)
			if lower:find("continue") or lower:find("skip") or lower:find("collect") then
				pcall(function()
					for _, conn in ipairs(getconnections(gui.Activated)) do
						conn:Fire()
					end
				end)
			end
		end
	end
end

function Fn.handleRevealChoicesUi()
	if not Fn.isThrowPhaseActive() then
		return
	end
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not pg then
		return
	end
	local reveal = pg:FindFirstChild("ThrowRevealGui") or pg:FindFirstChild("RevealChoices", true)
	if reveal and reveal:IsA("LayerCollector") and reveal.Enabled then
		for _, btn in ipairs(reveal:GetDescendants()) do
			if btn:IsA("GuiButton") and btn.Visible and (string.lower(btn.Name):find("keep") or string.lower(btn.Name):find("accept") or string.lower(btn.Name):find("claim")) then
				pcall(function()
					for _, conn in ipairs(getconnections(btn.Activated)) do
						conn:Fire()
					end
				end)
				break
			end
		end
	end
end

function Fn.stopThrowAnimations()
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not animator then
		return
	end
	for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
		local name = string.lower(track.Name)
		if name:find("throw") or name:find("hatch") or name:find("windup") then
			pcall(function()
				track:Stop(0)
			end)
		end
	end
end

function Fn.pickBestBalutTool()
	local char = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local reserveRank = if State.reserveBalutRarity ~= "None (Throw All)"
		then Fn.getBalutRarityRank(State.reserveBalutRarity)
		else math.huge

	local minDayRank = Fn.getBalutRarityRank(State.minDayThrowRarity)
	local isNight = Fn.isNightActive()

	local bestTool = nil
	local bestInfo = nil
	local bestScore = -1

	local function scan(container)
		if not container then
			return
		end
		for _, item in ipairs(container:GetChildren()) do
			if item:IsA("Tool") and item:GetAttribute("AnimalId") == nil then
				local foodName = item:GetAttribute("FoodName") or item.Name
				local info = Fn.lookupFoodInfo(foodName)
				local rarity = safeGet(info, "Rarity") or item:GetAttribute("Rarity") or "Common"
				local rank = Fn.getBalutRarityRank(rarity)

				if rank >= reserveRank then
					continue
				end
				if not isNight and rank < minDayRank then
					continue
				end

				local score = (rank * 1e6) + (safeGet(info, "Score") or safeGet(info, "Price") or 1)
				if isNight and State.throwBestAtNightEnabled then
					if score > bestScore then
						bestScore = score
						bestTool = item
						bestInfo = { name = foodName, rarity = rarity, rank = rank }
					end
				else
					if not bestTool or score < bestScore then
						bestScore = score
						bestTool = item
						bestInfo = { name = foodName, rarity = rarity, rank = rank }
					end
				end
			end
		end
	end

	scan(char)
	scan(backpack)
	return bestTool, bestInfo
end

function Fn.isBenchFallbackActive()
	return Fn.isThrowPhaseActive() and State.fallbackBenchWhenNoBalut and (Fn.pickBestBalutTool() == nil)
end

-- ============================================================================
-- PET MANAGER (EQUIP BEST, FUSE, SELL)
-- ============================================================================
function Fn.hookBackpackDirty()
	local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
	if bp then
		trackConnection(bp.ChildAdded, function()
			State.petsDirty = true
		end)
		trackConnection(bp.ChildRemoved, function()
			State.petsDirty = true
		end)
	end
end

function Fn.getEquippedPetIdSet()
	return cacheGet("equippedPets", 1.5, function()
		local equippedSet = {}
		local plot = Fn.getOwnedPlot()
		if plot then
			for _, child in ipairs(plot:GetDescendants()) do
				local id = child:GetAttribute("AnimalId")
				if typeof(id) == "string" and id ~= "" then
					equippedSet[id] = true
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

function Fn.getPetIncomePerSec(pet)
	local seconds = math.max(1, (typeof(Mod.SellConfig) == "table" and safeGet(Mod.SellConfig, "PET_SECONDS_OF_INCOME")) or 60)
	return (pet.sellValue or 0) / seconds
end

function Fn.collectPlayerPets()
	local results = {}
	local character = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local equippedSet = Fn.getEquippedPetIdSet()

	local function scanContainer(container, isHeld)
		if not container then
			return
		end
		for _, item in ipairs(container:GetChildren()) do
			if item:IsA("Tool") then
				local petId = item:GetAttribute("AnimalId")
				local rawName = item:GetAttribute("AnimalName")
				if typeof(petId) == "string" and petId ~= "" and typeof(rawName) == "string" and rawName ~= "" then
					local rarity = item:GetAttribute("Rarity") or "Common"
					local mutation = item:GetAttribute("Mutation")
					local w = item:GetAttribute("WeightKg") or 0
					local equipped = isHeld
						or (equippedSet[petId] == true)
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

function Fn.fireEquipBestPets(force)
	if not force and not State.petsDirty then
		return
	end
	State.petsDirty = false
	local remName = "EquipBest"
	local animCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "Animals")
	if typeof(animCfg) == "table" then
		local eb = safeGet(animCfg, "EquipBest")
		if typeof(eb) == "table" and typeof(safeGet(eb, "Name")) == "string" then
			remName = safeGet(eb, "Name")
		end
	end
	Fn.invokeRemoteByName(remName)
end

function Fn.tryApproachPetStation(kind)
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	local tagName = if kind == "sell" then "SellAnimalsHitbox" else "FuseAnimalsHitbox"
	local tagged = CollectionService:GetTagged(tagName)
	local targetPart = tagged[1]
	if not targetPart then
		for _, obj in ipairs(Workspace:GetDescendants()) do
			if obj:IsA("BasePart") and string.lower(obj.Name):find(kind) and string.lower(obj.Name):find("animal") then
				targetPart = obj
				break
			end
		end
	end
	if not targetPart then
		return true
	end
	local dist = ((targetPart.Position - root.Position) * Vector3.new(1, 0, 1)).Magnitude
	if dist <= 12 then
		Fn.stopWalk("PetStation")
		return true
	end
	State.petStationBusy = true
	Fn.stepWalkTo(targetPart.Position, 8.0, "PetStation", 75)
	return false
end

function Fn.autoFuseDuplicatePets()
	if State.petStationBusy then
		return
	end
	local pets = Fn.collectPlayerPets()
	local maxRank = Fn.getPetRarityRank(State.maxFuseRarity)
	local groups = {}

	for _, pet in ipairs(pets) do
		if not pet.equipped and not pet.favorite and pet.rarityRank <= maxRank then
			if not (State.protectMutatedPets and pet.mutation ~= nil and pet.mutation ~= "") then
				local key = pet.name .. "|" .. tostring(pet.mutation or "")
				groups[key] = groups[key] or { name = pet.name, list = {} }
				table.insert(groups[key].list, pet)
			end
		end
	end

	local fuseRemote = "FuseAnimals"
	local animCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "Animals")
	if typeof(animCfg) == "table" then
		local fDef = safeGet(animCfg, "Fuse") or safeGet(animCfg, "FuseAnimals")
		if typeof(fDef) == "table" and typeof(safeGet(fDef, "Name")) == "string" then
			fuseRemote = safeGet(fDef, "Name")
		end
	end

	local fusedAny = false
	for _, group in pairs(groups) do
		if #group.list >= 3 then
			if not Fn.tryApproachPetStation("fuse") then
				Fn.updatePetStatus("Fuse: walking to station...")
				return
			end
			State.petStationBusy = true
			local ids = { group.list[1].id, group.list[2].id, group.list[3].id }
			local ok, res = Fn.invokeRemoteByName(fuseRemote, ids)
			State.petStationBusy = false
			if ok and res ~= false then
				fusedAny = true
				Counts.fusedPets += 1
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

function Fn.sellLowValuePets()
	if State.petStationBusy then
		return
	end
	local pets = Fn.collectPlayerPets()
	local keepRank = if State.minPetKeepRarity ~= "None (Sell All Below $)"
		then Fn.getPetRarityRank(State.minPetKeepRarity)
		else math.huge

	local candidates = {}
	for _, pet in ipairs(pets) do
		if not pet.equipped and not pet.favorite and pet.rarityRank < keepRank then
			if not (State.protectMutatedPets and pet.mutation ~= nil and pet.mutation ~= "") then
				table.insert(candidates, pet)
			end
		end
	end

	if #candidates == 0 then
		Fn.updatePetStatus("Sell: 0 eligible pets")
		return
	end

	local idsToSell = {}
	local pct = Fn.getSellPercent()
	if pct then
		table.sort(candidates, function(a, b)
			return Fn.getPetIncomePerSec(a) < Fn.getPetIncomePerSec(b)
		end)
		local count = math.max(1, math.floor(#candidates * (pct / 100)))
		for i = 1, count do
			table.insert(idsToSell, candidates[i].id)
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
	if typeof(invCfg) == "table" then
		local sDef = safeGet(invCfg, "SellSelected")
		if typeof(sDef) == "table" and typeof(safeGet(sDef, "Name")) == "string" then
			sellRemoteName = safeGet(sDef, "Name")
		end
	end

	State.petStationBusy = true
	local ok, res = Fn.invokeRemoteByName(sellRemoteName, idsToSell)
	State.petStationBusy = false
	if ok and res ~= false then
		Counts.soldPets += #idsToSell
		Fn.updatePetStatus(string.format("Sold %d pet(s)!", #idsToSell))
	end
end

-- ============================================================================
-- DAILY, FREE GIFTS, OFFLINE EARNINGS, INDEX, GROUP, LUCKY THROW
-- ============================================================================
function Fn.claimFreeGiftsReady()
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
	if ok and typeof(status) == "table" and (status.SpinsAvailable or 0) > 0 then
		Fn.invokeRemoteByName(spinName)
	end
end

function Fn.claimDailyReward()
	local remName = "ClaimDailyReward"
	local dr = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "DailyRewards")
	if typeof(dr) == "table" then
		local cl = safeGet(dr, "Claim")
		if typeof(cl) == "table" and typeof(safeGet(cl, "Name")) == "string" then
			remName = safeGet(cl, "Name")
		end
	end
	Fn.invokeRemoteByName(remName)
end

function Fn.claimOfflineEarnings()
	Fn.invokeRemoteByName("ClaimOfflineEarnings")
end

function Fn.claimAnimalIndex()
	Fn.invokeRemoteByName("ClaimIndexRewards")
end

function Fn.claimGroupRewards()
	Fn.invokeRemoteByName("ClaimGroupReward")
end

function Fn.ensureLuckyThrowOn()
	if LocalPlayer:GetAttribute("LuckyThrowEnabled") ~= true then
		Fn.invokeRemoteByName("ToggleLuckyThrow", true)
	end
end

function Fn.claimPlaytimeRewards()
	for i = 1, 12 do
		local ok, res = Fn.invokeRemoteByName("ClaimLobbyReward", i)
		if ok and res == true then
			Counts.claimedAfk += 1
		end
	end
end

-- ============================================================================
-- VISUAL / SHAKE SYNC & STATUS PARAGRAPHS
-- ============================================================================
function Fn.syncNoShakeEffects()
	local evFolder = SharedFolder:FindFirstChild("Configs")
	local lvMod = evFolder and evFolder:FindFirstChild("LevelUpConfig")
	local cfg = lvMod and dynRequire(lvMod)
	if typeof(cfg) == "table" then
		if not Mod.origLevelUp then
			Mod.origLevelUp = {
				FOV_PUNCH = safeGet(cfg, "FOV_PUNCH"),
				SHAKE = safeGet(cfg, "SHAKE"),
			}
		end
		pcall(function()
			if State.noLevelUpShakeEnabled then
				cfg.FOV_PUNCH = 0
				cfg.SHAKE = 0
			elseif Mod.origLevelUp then
				cfg.FOV_PUNCH = Mod.origLevelUp.FOV_PUNCH
				cfg.SHAKE = Mod.origLevelUp.SHAKE
			end
		end)
	end
end

local function createStatusParagraph(tab, title, initialContent)
	local para = tab:CreateParagraph({
		Title = title,
		Content = initialContent,
	})
	local lastContent = initialContent
	local lastAt = 0
	return {
		Set = function(_, newContent)
			if newContent == lastContent and (os.clock() - lastAt) < 1.5 then
				return
			end
			lastContent = newContent
			lastAt = os.clock()
			restoreExecutorIdentity()
			pcall(function()
				para:Set({
					Title = title,
					Content = newContent,
				})
			end)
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

function Fn.updateOverviewStatus()
	Status.overview:Set(string.format(
		"Cash: $%s | Lv %d | Rebirths: %d | %s",
		Fn.shortNum(Fn.getCash()),
		Fn.getLevel(),
		Fn.getRebirths(),
		if Fn.isNightActive() then "Night" else "Day"
	))
end

function Fn.updateAfkStatus()
	local phaseText = if State.fullAfkEnabled then ("Phase: " .. State.afkPhase) else "Idle"
	if State.pendingEventLabel then
		phaseText = State.pendingEventLabel
	end
	Status.afk:Set(string.format(
		"%s | Rebirths: %d | AFK Claims: %d | Anti-AFK: %s",
		phaseText,
		Counts.rebirth,
		Counts.claimedAfk,
		if State.antiAfkEnabled then "ON" else "OFF"
	))
end

function Fn.updateBenchStatus()
	local stateLabel = if OnPullUpBar.Value
		then (if PullUpBarX2Active.Value then "Training (2x Active)" else "Training")
		elseif Fn.isBenchPhaseActive() or Fn.isBenchFallbackActive() then "Walking to Bench"
		else "Disabled"
	Status.bench:Set(string.format(
		"%s | Clicks: %d | Upgrade: %s",
		stateLabel,
		Counts.click,
		if State.autoUpgradeBenchEnabled then "ON" else "OFF"
	))
end

function Fn.updateRollStatus()
	local label = State.pendingRollLabel or (if Fn.isRollPhaseActive() then "Rolling..." else "Disabled")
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

function Fn.updateThrowStatus(overrideLabel)
	local label = overrideLabel or State.pendingThrowLabel or (if Fn.isThrowPhaseActive() then "Active" else "Disabled")
	Status.throw:Set(string.format("%s | Throws: %d", label, Counts.throw))
end

function Fn.updatePetStatus(overrideLabel)
	if overrideLabel then
		State.petActionLabel = overrideLabel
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

-- ============================================================================
-- SYNC LIVE GAME CONFIGS
-- ============================================================================
local function syncGameData()
	restoreExecutorIdentity()
	local configsFolder = SharedFolder:FindFirstChild("Configs")
	if not configsFolder then
		return
	end

	local known = {
		{ name = "RemoteConfig", key = "RemoteConfig" },
		{ name = "AreasConfig", key = "AreasConfig" },
		{ name = "FoodConfig", key = "FoodConfig" },
		{ name = "FoodRollConfig", key = "FoodRollConfig" },
		{ name = "AnimalsConfig", key = "AnimalsConfig" },
		{ name = "NightMarketConfig", key = "NightMarketConfig" },
		{ name = "PullUpBarConfig", key = "PullUpBarConfig" },
		{ name = "BaseUpgradesConfig", key = "BaseUpgradesConfig" },
		{ name = "RebirthConfig", key = "RebirthConfig" },
		{ name = "InventoryConfig", key = "InventoryConfig" },
		{ name = "SellConfig", key = "SellConfig" },
	}

	for _, item in ipairs(known) do
		local modScript = configsFolder:FindFirstChild(item.name, true)
		if modScript and modScript:IsA("ModuleScript") then
			local res = dynRequire(modScript)
			if typeof(res) == "table" then
				Mod[item.key] = res
				pcall(parseConfigTable, item.name, res)
			end
		end
	end

	local eventsFolder = configsFolder:FindFirstChild("Events")
	if eventsFolder then
		for _, child in ipairs(eventsFolder:GetChildren()) do
			if child:IsA("ModuleScript") then
				local res = dynRequire(child)
				if typeof(res) == "table" then
					if child.Name == "SantaConfig" then
						Mod.SantaConfig = res
					elseif child.Name == "PaskoConfig" then
						Mod.PaskoConfig = res
					elseif child.Name == "UlanNgBalutConfig" then
						Mod.UlanNgBalutConfig = res
					end
					pcall(parseConfigTable, child.Name, res)
				end
			end
		end
	end

	local clientFolder = LocalPlayer:FindFirstChild("PlayerScripts") and LocalPlayer.PlayerScripts:FindFirstChild("Client")
	if clientFolder then
		local skipMod = clientFolder:FindFirstChild("SkipSetting", true)
		if skipMod then
			local res = dynRequire(skipMod)
			if typeof(res) == "table" then
				Mod.SkipSetting = res
			end
		end
		local throwInMod = clientFolder:FindFirstChild("ThrowInput", true)
		if throwInMod then
			local res = dynRequire(throwInMod)
			if typeof(res) == "table" then
				Mod.ThrowInput = res
			end
		end
	end

	Fn.installGameHooks()
	refreshDropdownOptions()
	Fn.syncNoShakeEffects()
	Fn.syncSkipSetting()

	State.modulesReady = true
	Fn.setupUlanListeners()
	Fn.startSantaWatcher()
end

-- ============================================================================
-- CLEANUP & UNLOAD
-- ============================================================================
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
	State.autoRollBuyEnabled = false
	State.autoUpgradeRollEnabled = false
	State.autoBuyVendorEnabled = false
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
	SantaWatcherStarted = false

	Fn.clearNav()
	Fn.syncNoShakeEffects()
	Fn.syncThrowSkipTimers(false)

	if typeof(Mod.ThrowInput) == "table" and Mod.origWaitForPress then
		Mod.ThrowInput.WaitForPress = Mod.origWaitForPress
	end

	for _, conn in ipairs(Connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(Connections)

	pcall(function()
		Rayfield:Destroy()
	end)
end

-- ============================================================================
-- RAYFIELD UI CONTROLS
-- ============================================================================
do
	restoreExecutorIdentity()

	-- TAB 1: AFK & OVERVIEW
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

	-- TAB 2: BENCH
	Tabs.bench:CreateSection("Bench Automation & QoL")
	UI.controls.autoBenchPressToggle = Tabs.bench:CreateToggle({
		Name = "Auto Bench Press + Auto 2x",
		CurrentValue = false,
		Flag = "AutoBenchPress",
		Callback = function(enabled)
			State.autoBenchPressEnabled = enabled
			Fn.updateBenchStatus()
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

	-- TAB 3: ROLL & VENDOR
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
		Name = "Minimum Balut Rarity to Buy",
		Options = Data.BALUT_RARITY_ORDER,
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
		Options = Data.BALUT_RARITY_ORDER,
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

	-- TAB 4: THROW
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
		Name = "Skip Throw & Hatch Animations",
		CurrentValue = false,
		Flag = "SkipThrow",
		Callback = function(enabled)
			State.skipThrowEnabled = enabled
			Fn.syncSkipSetting()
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
		Options = Data.BALUT_RARITY_ORDER,
		CurrentOption = { "Common" },
		MultipleOptions = false,
		Flag = "MinDayThrowRarity",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.minDayThrowRarity = selected
				Fn.updateThrowStatus()
			end
		end,
	})

	Tabs.throw:CreateSection("Balut Safeguards")
	UI.dropdowns.reserveBalutRarityDropdown = Tabs.throw:CreateDropdown({
		Name = "Reserve Balut Rarity & Above (Never Throw)",
		Options = Data.RESERVE_BALUT_OPTIONS,
		CurrentOption = { "None (Throw All)" },
		MultipleOptions = false,
		Flag = "ReserveBalutRarity",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.reserveBalutRarity = selected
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

	-- TAB 5: PETS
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
		Name = "Max Pet Rarity to Auto Fuse",
		Options = Data.PET_RARITY_ORDER,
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
				State.minPetKeepRarity = selected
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

	-- TAB 6: EVENTS & EXTRA
	Tabs.extra:CreateSection("Christmas & Santa Event")
	UI.controls.autoChristmasWorldToggle = Tabs.extra:CreateToggle({
		Name = "Auto Collect Christmas Presents & Carolers (Walk)",
		CurrentValue = false,
		Flag = "AutoChristmasWorld",
		Callback = function(enabled)
			State.autoChristmasWorldEnabled = enabled
			if not enabled then
				State.christmasBusy = false
				Fn.stopWalk("Christmas")
				Fn.updateChristmasStatus("Idle")
			else
				Fn.updateChristmasStatus("Scanning presents & carolers...")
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
		Name = "Auto Farm Live Events (UFO, Disco & Langit-Lupa)",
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

	Tabs.extra:CreateSection("Daily, Free Gifts, Index & Group")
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

	Tabs.extra:CreateSection("Utilities")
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

-- ============================================================================
-- EVENT CONNECTIONS & RUNTIME LOOPS
-- ============================================================================
do
	restoreExecutorIdentity()
	setupUlanListeners()
	syncGameData()

	trackConnection(LocalPlayer.Idled, function()
		if State.antiAfkEnabled then
			pcall(function()
				VirtualUser:CaptureController()
				VirtualUser:ClickButton2(Vector2.new())
			end)
		end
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
		task.wait(0.5)
		Fn.hookBackpackDirty()
		State.petsDirty = true
		Timers.onPadIdleSince = 0
		Timers.noBalutSince = 0
	end)

	-- Overview UI Refresh Loop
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

	-- Full AFK Phase Cycle Loop
	task.spawn(function()
		restoreExecutorIdentity()
		local sequence = { "Bench", "Roll", "Throw" }
		local phaseIdx = 1
		local phaseStart = os.clock()

		while isAlive() do
			if State.fullAfkEnabled then
				local dur = if State.afkPhase == "Bench"
					then State.afkBenchSeconds
					elseif State.afkPhase == "Roll" then State.afkRollSeconds
					else State.afkThrowSeconds

				if os.clock() - phaseStart >= dur then
					phaseIdx = (phaseIdx % #sequence) + 1
					State.afkPhase = sequence[phaseIdx]
					phaseStart = os.clock()
					Fn.updateAfkStatus()
					Fn.updateBenchStatus()
					Fn.updateRollStatus()
					Fn.updateThrowStatus()
				end
			else
				phaseStart = os.clock()
			end
			task.wait(0.5)
		end
	end)

	-- Auto Rebirth Loop
	task.spawn(function()
		restoreExecutorIdentity()
		while isAlive() do
			if State.autoRebirthEnabled and os.clock() - Timers.rebirthCheck >= 3.0 then
				Timers.rebirthCheck = os.clock()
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
			task.wait(0.5)
		end
	end)

	-- Pet Manager Loop (Equip Best, Fuse, Sell)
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

	-- Auto 2x Click Loop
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

	-- Bench Press & Bench Upgrade Loop
	task.spawn(function()
		restoreExecutorIdentity()
		while isAlive() do
			if State.petStationBusy or State.christmasBusy or Fn.isUlanActive() or Fn.isLiveEventOverrideActive() then
				Fn.stopWalk("Bench")
				Fn.stopWalk("BenchUpgrade")
				task.wait(0.25)
				continue
			end

			local char = LocalPlayer.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local isWalkingStep = false

			if hum and root and hum.Health > 0 then
				if Fn.isBenchUpgradeActive() then
					Fn.tryUpgradeBench()
				end

				if Fn.isBenchPhaseActive() or Fn.isBenchFallbackActive() then
					Fn.enforceBenchShiftUnlock()
					if not OnPullUpBar.Value then
						local benchTarget = Fn.getBenchTargetPosition()
						if benchTarget then
							isWalkingStep = true
							Fn.stepWalkTo(benchTarget, 3.5, "Bench", 50)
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

	-- Balut Roll & Roll Stat Upgrade Loop
	task.spawn(function()
		restoreExecutorIdentity()
		while isAlive() do
			if State.petStationBusy or State.christmasBusy or Fn.isUlanActive() or Fn.isLiveEventOverrideActive() then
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
					continue
				end

				local rollPos = Fn.getRollStationPosition()
				local char = LocalPlayer.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				if rollPos and root and ((rollPos - root.Position) * Vector3.new(1, 0, 1)).Magnitude > 14 then
					State.pendingRollLabel = "Walking to roll station..."
					Fn.updateRollStatus()
					Fn.stepWalkTo(rollPos, 8.0, "Roll", 60)
					task.wait(0.15)
					continue
				end
				Fn.stopWalk("Roll")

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
									if buyOk and buySuccess ~= false then
										Counts.bought += 1
									end
								end
							end
						end
					end
					State.pendingRollLabel = "Rolled & checked slots"
					Fn.updateRollStatus()
				end

				if Fn.isRollUpgradeActive() and os.clock() - Timers.rollUpgrade >= 3.0 then
					Timers.rollUpgrade = os.clock()
					for _, key in ipairs({ "Luck", "Slots", "Discount", "Cooldown" }) do
						if Mod.UpgradeFoodRoll then
							pcall(function()
								Mod.UpgradeFoodRoll:InvokeServer(key)
							end)
						else
							Fn.invokeRemoteByName("UpgradeFoodRoll", key)
						end
					end
				end
			else
				Fn.stopWalk("Roll")
				if State.pendingRollLabel then
					State.pendingRollLabel = nil
					Fn.updateRollStatus()
				end
			end
			task.wait(0.5)
		end
	end)

	-- Night Vendor Loop (With Premature Lockout Fix)
	task.spawn(function()
		restoreExecutorIdentity()
		while isAlive() do
			if State.autoBuyVendorEnabled and Fn.isNightActive() and not Fn.isLiveEventOverrideActive() and not State.christmasBusy then
				if State.vendorNightDone then
					State.vendorBusy = false
					Fn.stopWalk("NightVendor")
					State.pendingVendorLabel = "Stock bought (done for tonight)"
					Fn.updateVendorStatus()
					task.wait(1.0)
					continue
				end

				local vendorRoot = Fn.findVendorRoot()
				local char = LocalPlayer.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local root = char and char:FindFirstChild("HumanoidRootPart")

				if vendorRoot and root and hum and hum.Health > 0 then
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

						-- FIXED: Only evaluate stock when VendorInfo explicitly reports Active == true
						if infoOk and typeof(vendorInfo) == "table" and vendorInfo.Active == true and typeof(vendorInfo.Items) == "table" then
							local buyRemoteName = "VendorBuy"
							local boughtAny = false
							local unboughtMatchingRemaining = 0

							for _, entry in ipairs(vendorInfo.Items) do
								if not isAlive() or not State.autoBuyVendorEnabled or not Fn.isNightActive() then
									break
								end
								if typeof(entry) ~= "table" or typeof(entry.Name) ~= "string" then
									continue
								end
								local itemName = entry.Name
								if State.vendorSoldOutItems[itemName] or entry.Purchased == true or entry.Bought == true or entry.Owned == true or entry.SoldOut == true then
									State.vendorSoldOutItems[itemName] = true
									continue
								end

								local food = Fn.lookupFoodInfo(itemName)
								local price = safeGet(entry, "Price") or safeGet(food, "Price") or 0
								local stock = safeGet(entry, "Stock") or safeGet(entry, "Remaining") or 1

								if food and Fn.shouldBuyVendorFood(food) and price > 0 and stock > 0 then
									unboughtMatchingRemaining += 1
									while stock > 0 and Fn.getCash() >= price and isAlive() and State.autoBuyVendorEnabled and Fn.isNightActive() do
										State.pendingVendorLabel = string.format("Buying %s ($%s)...", itemName, Fn.shortNum(price))
										Fn.updateVendorStatus()
										local ok, res = Fn.invokeRemoteByName(buyRemoteName, itemName)
										local failed = (not ok) or (res == false) or (res == nil)
											or (typeof(res) == "table" and (res.Success == false or res.Error ~= nil))
										if failed then
											break
										end
										boughtAny = true
										Counts.vendorBought += 1
										stock -= 1
										if stock <= 0 then
											State.vendorSoldOutItems[itemName] = true
											unboughtMatchingRemaining -= 1
										end
										task.wait(0.15)
									end
								end
							end

							if unboughtMatchingRemaining <= 0 then
								State.vendorNightDone = true
								State.pendingVendorLabel = if boughtAny then "Bought all stock (done for tonight)" else "No matching stock (done for tonight)"
							else
								State.pendingVendorLabel = "Need more cash for remaining stock"
							end
						else
							State.pendingVendorLabel = "Waiting for Night Vendor stock..."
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

	-- Throw Animation Skip Loop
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

	-- Throw Execution Loop
	task.spawn(function()
		restoreExecutorIdentity()
		while isAlive() do
			Fn.syncSkipSetting()
			Fn.handleRevealChoicesUi()

			if State.petStationBusy or State.christmasBusy or Fn.isUlanActive() or Fn.isLiveEventOverrideActive() then
				Timers.onPadIdleSince = 0
				Timers.noBalutSince = 0
				Fn.stopWalk("Throw")
				Fn.stopWalk("ThrowRearm")
				Fn.stopWalk("ThrowFallback")
				task.wait(0.25)
				continue
			end

			local char = LocalPlayer.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local isWalkingStep = false

			if Fn.isThrowPhaseActive() and char and hum and root and hum.Health > 0 then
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
						elseif balutTool.Parent ~= char then
							Timers.onPadIdleSince = 0
							Fn.stopWalk("Throw")
							Fn.updateThrowStatus(string.format("Equipping %s [%s]...", balutInfo.name, balutInfo.rarity))
							hum:EquipTool(balutTool)
							if Fn.isOnPad(pad, root.Position) then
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
			end

			task.wait(if isWalkingStep then 0.12 else 0.3)
		end
	end)

	-- Events, Christmas & Daily Claims Loop
	task.spawn(function()
		restoreExecutorIdentity()
		while isAlive() do
			if State.autoLiveEventsEnabled then
				pcall(Fn.stepLiveEvents)
			end
			if State.autoChristmasWorldEnabled and os.clock() - Timers.christmasWorld >= 1.5 then
				Timers.christmasWorld = os.clock()
				local n = 0
				pcall(function()
					n = Fn.collectChristmasWorldTargets()
				end)
				if n > 0 then
					notify("Christmas Event", string.format("Collected %d present(s) / aguinaldo!", n), 2)
				else
					Fn.updateChristmasStatus("Scanning presents & carolers...")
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
			if State.autoIndexClaimEnabled and os.clock() - Timers.indexClaim >= 15 then
				Timers.indexClaim = os.clock()
				pcall(Fn.claimAnimalIndex)
			end
			if State.autoGroupRewardsEnabled and os.clock() - Timers.groupReward >= 30 then
				Timers.groupReward = os.clock()
				pcall(Fn.claimGroupRewards)
			end
			if State.autoClaimAfkRewardsEnabled and os.clock() - Timers.afkRewardCheck >= 10 then
				Timers.afkRewardCheck = os.clock()
				pcall(Fn.claimPlaytimeRewards)
			end
			if State.autoLuckyThrowEnabled then
				pcall(Fn.ensureLuckyThrowOn)
			end
			task.wait(0.25)
		end
	end)
end

-- ============================================================================
-- BOOTSTRAP & CONFIG LOAD
-- ============================================================================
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
	notify("Balut Hub Ready", "Clean rewritten version loaded with all fixes applied.", 2.5)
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

return { loaded = true }
