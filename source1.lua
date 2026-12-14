--[[
	Balut Hub v2.10  —  "Roll and Throw a Balut" (Duwende)
	Live config-driven rarities/baluts (no hardcoded lists), official AutoClick +
	AutoRoll remotes, Extra tab for QoL, mutation order from MutationsConfig.
	[Patched: Continuous 20Hz lookahead pathfinder, priority nav lock, smooth station loops]

	TABLE OF CONTENTS
	  1.  Bootstrap & executor identity
	  2.  Services, LocalPlayer, UI window, tabs (incl. Extra)
	  3.  Persistent state (State / Counts / Timers / UI handles)
	  4.  Cache + connection tracking helpers
	  5.  Status paragraph plumbing
	  6.  Game module loader (optional modules are non-fatal)
	  7.  Live data from game configs (rarities, baluts, mutations)
	  8.  Core helpers (numbers, rarity, world/player queries)
	  9.  Bench automation (+ official AutoClick)
	  10. Roll & Night Vendor (+ official AutoRoll)
	  11. Throw automation
	  12. Pets (equip / fuse / sell)
	  13. Config save / load / reset
	  14. Remote invocation helpers
	  15. Game-module hooks (throw/skip/shake)
	  16. Cleanup / unload
	  17. UI construction
	  18. Event listeners & startup
	  19. Background loops
--]]

local synLib: any = (_G :: any).syn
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

-- ============================================================================
-- 2. SERVICES, LOCALPLAYER, UI WINDOW, TABS
-- ============================================================================
local Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local PathfindingService = game:GetService("PathfindingService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local NetFolder = SharedFolder:WaitForChild("Packages"):WaitForChild("Net")
local PlayerData = LocalPlayer:WaitForChild("PlayerData")
local OnPullUpBar = PlayerData:WaitForChild("OnPullUpBar") :: BoolValue
local PullUpBarX2Active = PlayerData:WaitForChild("PullUpBarX2Active") :: BoolValue

local CONFIG_FILE = "BalutHub_Config.json"

local Window = Rayfield:CreateWindow({
	Name = "Balut Hub  |  v2.10",
	LoadingTitle = "Balut Hub",
	LoadingSubtitle = "v2.10 • Area power targeting • Index QoL",
	Theme = "Ocean",
	ConfigurationSaving = {
		Enabled = false,
	},
})

local Tabs = {
	afk = Window:CreateTab("AFK & Overview"),
	bench = Window:CreateTab("Bench"),
	roll = Window:CreateTab("Roll & Vendor"),
	throw = Window:CreateTab("Throw"),
	pets = Window:CreateTab("Pets"),
	extra = Window:CreateTab("Extra"),
	config = Window:CreateTab("Configs"),
}

-- ============================================================================
-- 3. PERSISTENT STATE
-- ============================================================================
local State = {
	-- Merged Bench + 2x Boost + QoL
	autoBenchPressEnabled = false,
	autoUpgradeBenchEnabled = false,
	unlockBenchShiftEnabled = true,
	useOfficialAutoClick = false, -- removed: needs gamepass
	useOfficialAutoRoll = false,

	-- Roll & Buy
	autoRollBuyEnabled = false,
	autoUpgradeRollEnabled = false,
	rollBuyMode = "Minimum Rarity",
	minBuyRarity = "Rare",
	targetBalutName = "Balut",

	-- Night Vendor (One-time purchase per night stock)
	autoBuyVendorEnabled = false,
	vendorBusy = false,
	vendorNightDone = false,
	vendorSessionKey = "",
	vendorPurchasedCounts = {} :: { [string]: number },
	vendorInitialStock = {} :: { [string]: number },
	vendorSoldOutItems = {} :: { [string]: boolean },
	vendorBuyMode = "All Affordable",
	minVendorRarity = "Rare",
	targetVendorBalutName = "Admin Balut",

	-- Merged Throw + Skip Animations + Telemetry
	autoThrowEnabled = false,
	autoThrowAtNightEnabled = false,
	skipThrowEnabled = false,
	appliedSkipActive = false,
	savedSkipSetting = nil :: boolean?,
	reserveBalutRarity = "None (Throw All)",
	throwBestAtNightEnabled = true,
	minDayThrowRarity = "Common",
	autoAreaPowerEnabled = true,
	targetThrowArea = "Max Power",
	areaPowerMode = "Target Area", -- Target Area | Max Power
	fallbackBenchWhenNoBalut = true,
	rearmingThrowPad = false,
	lastLandedLuck = nil :: number?,
	lastLandedRecord = false,

	-- Full AFK, Events & Performance
	fullAfkEnabled = false,
	afkPhase = "Idle",
	afkBenchSeconds = 60,
	afkRollSeconds = 20,
	afkThrowSeconds = 30,
	autoClaimAfkRewardsEnabled = false,
	autoLiveEventsEnabled = false,
	autoSantaGiftsEnabled = false,
	autoUlanCatchEnabled = false,
	autoFreeGiftsEnabled = false,
	autoSimbangGabiEnabled = false,
	autoGroupRewardsEnabled = false,
	autoLuckyThrowEnabled = false,
	autoIndexClaimEnabled = false,
	autoLeaveRewardEnabled = false,
	autoOfflineEarningsEnabled = false,
	autoDailyRewardsEnabled = false,
	autoRebirthEnabled = false,
	noLevelUpShakeEnabled = true,
	antiAfkEnabled = true,
	allowTeleportFallback = false,
	autoLoadConfigEnabled = false,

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
	resolvedSellMethod = nil :: { remoteName: string, mode: string }?,
	resolvedFuseMethod = nil :: { remoteName: string, mode: string }?,

	-- Runtime Labels
	benchUpgradePhase = nil :: string?,
	pendingRollLabel = nil :: string?,
	pendingThrowLabel = nil :: string?,
	pendingVendorLabel = nil :: string?,
	pendingEventLabel = nil :: string?,
	running = true,
	hookedButton = nil :: GuiObject?,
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
	simbang = 0,
	groupReward = 0,
	indexClaim = 0,
	offlineEarn = 0,
	dailyReward = 0,
	afkPing = 0,
	revealClick = 0,
	onPadIdleSince = 0,
	noBalutSince = 0,
}

local UI = {
	controls = {} :: { [string]: any },
	dropdowns = {} :: { [string]: any },
}

-- ============================================================================
-- 4. CACHE + CONNECTION TRACKING
-- Many lookups (own plot, markers, station prompts, equipped pets, event state)
-- are read every tick by several loops. They change slowly, so memoise them.
-- ============================================================================
local connections: { RBXScriptConnection } = {}
local liveState = (getfenv() :: { [string]: any }).STATE

local Cache: { [string]: { val: any, at: number } } = {}

local function cacheGet(key: string, ttl: number, build: () -> any): any
	local hit = Cache[key]
	local now = os.clock()
	if hit and (now - hit.at) < ttl then
		return hit.val
	end
	local val = build()
	Cache[key] = { val = val, at = now }
	return val
end

local function trackConnection(signal: RBXScriptSignal, fn: (...any) -> ())
	if liveState and liveState.connect then
		return liveState.connect(signal, fn)
	end
	local conn = signal:Connect(fn)
	table.insert(connections, conn)
	return conn
end

local function isAlive(): boolean
	if liveState and liveState.alive then
		return liveState.alive()
	end
	return State.running
end

local function notify(title: string, content: string, duration: number?)
	restoreExecutorIdentity()
	pcall(function()
		Rayfield:Notify({
			Title = title,
			Content = content,
			Duration = duration or 3,
		})
	end)
end

-- ============================================================================
-- 5. STATUS PARAGRAPH PLUMBING
-- ============================================================================
local Status: { [string]: any } = {}
do
	local function createStatusParagraph(tab: any, title: string, initialContent: string)
		restoreExecutorIdentity()
		local para = tab:CreateParagraph({
			Title = title,
			Content = initialContent,
		})
		local lastContent: string? = initialContent
		local lastAt = 0
		local function apply(newContent: string)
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
			Set = function(_, newContent: string)
				apply(newContent)
			end,
		}
	end

	Status.overview = createStatusParagraph(Tabs.afk, "Live Player & World Overview", "Cash: $0 | Lv 1 | Rebirths: 0 | Day")
	Status.afk = createStatusParagraph(Tabs.afk, "AFK & Events Status", "Idle | Rebirths: 0 | AFK Claims: 0 | Anti-AFK: ON")
	Status.bench = createStatusParagraph(Tabs.bench, "Bench & 2x Boost Telemetry", "Disabled | 0 XP/s | Upgrade: OFF")
	Status.roll = createStatusParagraph(Tabs.roll, "Roll Station Status", "Disabled | Rolls: 0 | Bought: 0")
	Status.vendor = createStatusParagraph(Tabs.roll, "Night Vendor Status", "Disabled | Bought: 0")
	Status.throw = createStatusParagraph(Tabs.throw, "Throw & Area Telemetry", "Disabled | Throws: 0")
	Status.pet = createStatusParagraph(Tabs.pets, "Pet Manager Status", "Idle | Sold: 0 | Fused: 0")
	Status.config = createStatusParagraph(Tabs.config, "Config Status", "Ready (" .. CONFIG_FILE .. ")")
end

-- ============================================================================
-- 6. GAME MODULE LOADER
-- Rayfield must be loaded BEFORE game modules are required (requiring them
-- lowers thread identity, which breaks Rayfield's CoreGui lookup on Real).
-- ============================================================================
-- Require game modules inside a separate coroutine so the main thread keeps full executor capabilities
local Mod: { [string]: any } = {}
do
	local modulesLoaded = false
	local loadErr: any = nil

	task.spawn(function()
		local ok, err = pcall(function()
			local dynRequire = require :: any
			local ConfigsFolder = SharedFolder:WaitForChild("Configs")
			local ClientFolder = LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Client")
			local ThrowFolder = ClientFolder:WaitForChild("Throw")

			Mod.RequestX2 = NetFolder:WaitForChild("RE/RequestPullUpBarX2Boost") :: RemoteEvent
			Mod.StopTraining = NetFolder:WaitForChild("RE/RequestPullUpBarStopTraining") :: RemoteEvent
			Mod.RequestUpgrade = NetFolder:WaitForChild("RE/RequestPullUpBarUpgrade") :: RemoteEvent
			Mod.RollFood = NetFolder:WaitForChild("RF/RollFood") :: RemoteFunction
			Mod.BuyRolledFood = NetFolder:WaitForChild("RF/BuyRolledFood") :: RemoteFunction
			Mod.UpgradeFoodRoll = NetFolder:WaitForChild("RF/UpgradeFoodRoll") :: RemoteFunction

			Mod.NetModule = dynRequire(SharedFolder:WaitForChild("Packages"):WaitForChild("Net"))
			Mod.RemoteConfig = dynRequire(ConfigsFolder:WaitForChild("RemoteConfig"))
			Mod.FoodConfig = dynRequire(ConfigsFolder:WaitForChild("FoodConfig"))
			Mod.FoodRollConfig = dynRequire(ConfigsFolder:WaitForChild("FoodRollConfig"))
			Mod.PullUpBarConfig = dynRequire(ConfigsFolder:WaitForChild("PullUpBarConfig"))
			Mod.RebirthConfig = dynRequire(ConfigsFolder:WaitForChild("RebirthConfig"))
			Mod.InventoryConfig = dynRequire(ConfigsFolder:WaitForChild("InventoryConfig"))
			Mod.ThrowConfig = dynRequire(ConfigsFolder:WaitForChild("ThrowConfig"))
			local okAreas, areasCfg = pcall(function()
				return dynRequire(ConfigsFolder:WaitForChild("AreasConfig"))
			end)
			Mod.AreasConfig = if okAreas then areasCfg else nil
			Mod.NightMarketConfig = dynRequire(ConfigsFolder:WaitForChild("NightMarketConfig"))

			local okLevelUp, lvlCfg = pcall(function()
				return dynRequire(ConfigsFolder:WaitForChild("LevelUpConfig"))
			end)
			Mod.LevelUpConfig = if okLevelUp then lvlCfg else nil
			if typeof(Mod.LevelUpConfig) == "table" then
				Mod.origLevelUp = {
					FOV_PUNCH = Mod.LevelUpConfig.FOV_PUNCH,
					SHAKE = Mod.LevelUpConfig.SHAKE,
					BANNER_SPARKS = Mod.LevelUpConfig.BANNER_SPARKS,
					BAR_SPARKS = Mod.LevelUpConfig.BAR_SPARKS,
				}
			end

			if typeof(Mod.ThrowConfig) == "table" then
				Mod.origThrowEffects = {
					PRESS_FOV_PUNCH = Mod.ThrowConfig.PRESS_FOV_PUNCH,
					PRESS_SHAKE = Mod.ThrowConfig.PRESS_SHAKE,
					SPEED_FOV_WIDEN = Mod.ThrowConfig.SPEED_FOV_WIDEN,
					SLOWMO_FOV_ZOOM = Mod.ThrowConfig.SLOWMO_FOV_ZOOM,
					LAND_SHAKE = Mod.ThrowConfig.LAND_SHAKE,
					FOOTSTEP_SHAKE = Mod.ThrowConfig.FOOTSTEP_SHAKE,
					REVEAL_FOV_PUNCH = Mod.ThrowConfig.REVEAL_FOV_PUNCH,
					REVEAL_SHAKE = Mod.ThrowConfig.REVEAL_SHAKE,
				}
				Mod.origThrowSkipTimers = {
					STANCE_HOLD = Mod.ThrowConfig.STANCE_TRANSITION and Mod.ThrowConfig.STANCE_TRANSITION.Hold or 0.25,
					ATTRACT_HOLD = Mod.ThrowConfig.ATTRACT_TRANSITION and Mod.ThrowConfig.ATTRACT_TRANSITION.Hold or 0.15,
					REVEAL_HOLD = Mod.ThrowConfig.REVEAL_TRANSITION and Mod.ThrowConfig.REVEAL_TRANSITION.Hold or 0.15,
					LANDED_PAUSE = Mod.ThrowConfig.LANDED_PAUSE,
					REVEAL_EAT_TIME = Mod.ThrowConfig.REVEAL_EAT_TIME,
					REVEAL_HOP_CROUCH_TIME = Mod.ThrowConfig.REVEAL_HOP_CROUCH_TIME,
					REVEAL_HOP_TIME = Mod.ThrowConfig.REVEAL_HOP_TIME,
					REVEAL_HOP_SETTLE_TIME = Mod.ThrowConfig.REVEAL_HOP_SETTLE_TIME,
					REVEAL_DETAIL_STAGGER = Mod.ThrowConfig.REVEAL_DETAIL_STAGGER,
					REVEAL_INCOME_COUNT_TIME = Mod.ThrowConfig.REVEAL_INCOME_COUNT_TIME,
				}
			end

			local okAFK, afkCfg = pcall(function()
				return dynRequire(ConfigsFolder:WaitForChild("AFKConfig"))
			end)
			Mod.AFKConfig = if okAFK then afkCfg else nil

			local okPlaytime, ptCfg = pcall(function()
				return dynRequire(ConfigsFolder:WaitForChild("PlaytimeRewardsConfig"))
			end)
			Mod.PlaytimeRewardsConfig = if okPlaytime then ptCfg else nil

			local okAnimals, animCfg = pcall(function()
				return dynRequire(ConfigsFolder:WaitForChild("AnimalsConfig"))
			end)
			Mod.AnimalsConfig = if okAnimals then animCfg else nil

			local okFuse, fuseCfg = pcall(function()
				return dynRequire(ConfigsFolder:WaitForChild("FuseConfig"))
			end)
			Mod.FuseConfig = if okFuse then fuseCfg else nil

			local okSell, sellCfg = pcall(function()
				return dynRequire(ConfigsFolder:WaitForChild("SellConfig"))
			end)
			Mod.SellConfig = if okSell then sellCfg else nil

			local okTags, tagsCfg = pcall(function()
				return dynRequire(ConfigsFolder:WaitForChild("Tags"))
			end)
			Mod.Tags = if okTags then tagsCfg else nil

			local okMut, mutCfg = pcall(function()
				return dynRequire(ConfigsFolder:WaitForChild("MutationsConfig"))
			end)
			Mod.MutationsConfig = if okMut then mutCfg else nil

			local okSanta, santaCfg = pcall(function()
				local ev = ConfigsFolder:FindFirstChild("Events")
				if ev then
					return dynRequire(ev:WaitForChild("SantaConfig"))
				end
				return nil
			end)
			Mod.SantaConfig = if okSanta then santaCfg else nil

			local okMonet, monetCfg = pcall(function()
				return dynRequire(ConfigsFolder:WaitForChild("MonetizationConfig"))
			end)
			Mod.MonetizationConfig = if okMonet then monetCfg else nil

			Mod.ThrowInput = dynRequire(ThrowFolder:WaitForChild("ThrowInput"))
			Mod.ThrowTimingBar = dynRequire(ThrowFolder:WaitForChild("ThrowTimingBar"))
			Mod.ThrowRevealChoices = dynRequire(ThrowFolder:WaitForChild("ThrowRevealChoices"))
			Mod.ThrowState = dynRequire(ThrowFolder:WaitForChild("ThrowState"))

			local okThrowWorld, twMod = pcall(function()
				return dynRequire(ThrowFolder:WaitForChild("ThrowWorld"))
			end)
			Mod.ThrowWorld = if okThrowWorld then twMod else nil

			local okPowerChoice, tpcMod = pcall(function()
				return dynRequire(ThrowFolder:WaitForChild("ThrowPowerChoice"))
			end)
			Mod.ThrowPowerChoice = if okPowerChoice then tpcMod else nil

			local okLuckCounter, tlcMod = pcall(function()
				return dynRequire(ThrowFolder:WaitForChild("ThrowLuckCounter"))
			end)
			Mod.ThrowLuckCounter = if okLuckCounter then tlcMod else nil

			Mod.SkipSetting = dynRequire(ClientFolder:WaitForChild("Settings"):WaitForChild("SkipSetting"))
			Mod.origSkipPressed = Mod.SkipSetting.Pressed
			Mod.origSkipScale = Mod.SkipSetting.Scale
		end)
		if not ok then
			loadErr = err
		end
		modulesLoaded = true
	end)

	while not modulesLoaded do
		task.wait()
	end
	restoreExecutorIdentity()
	if loadErr then
		error(loadErr)
	end
end

-- ============================================================================
-- 7. STATIC DATA PULLED FROM GAME CONFIGS
-- ============================================================================
local Data: { [string]: any } = {}
do
	local x2Cfg = (typeof(Mod.PullUpBarConfig) == "table" and Mod.PullUpBarConfig.X2Boost) or {}
	Data.PERFECT_SECTION = (typeof(Mod.ThrowConfig) == "table" and typeof(Mod.ThrowConfig.TIMING_SECTIONS) == "table")
		and #Mod.ThrowConfig.TIMING_SECTIONS
		or 7
	Data.UPGRADE_BUY_RANGE = 6
	Data.BENCH_UPGRADE_OFFSET = (typeof(Mod.PullUpBarConfig) == "table" and Mod.PullUpBarConfig.UPGRADE_PAD_OFFSET) or Vector3.new(0, -5.208, 11)
	Data.BENCH_RING_Y_OFFSET = (typeof(Mod.PullUpBarConfig) == "table" and Mod.PullUpBarConfig.RANGE_RING_HEIGHT_OFFSET) or -5.17
	Data.X2_MULTIPLIER = x2Cfg.MULTIPLIER or 2
	Data.X2_DURATION = x2Cfg.DURATION or 5
	Data.X2_FIRST_DELAY = x2Cfg.FIRST_APPEAR_DELAY or 6
	Data.X2_REAPPEAR_DELAY = x2Cfg.REAPPEAR_DELAY or 6
	Data.X2_RETRY_DELAY = x2Cfg.RETRY_DELAY or 1
	Data.X2_COOLDOWN_TOLERANCE = x2Cfg.SERVER_COOLDOWN_TOLERANCE or 0.25

	Data.ROLL_STATION_RANGE = math.max(10, (Mod.FoodRollConfig.LEVER_PROMPT_DISTANCE or 11) - 1)
	Data.FUSE_REQUIRED_COUNT = (typeof(Mod.FuseConfig) == "table" and Mod.FuseConfig.PETS_REQUIRED) or 3
	Data.FUSE_STATION_NAME = (typeof(Mod.FuseConfig) == "table" and Mod.FuseConfig.STATION_NAME) or "Fuse"
	Data.FUSE_STATION_RANGE = math.max(8, ((typeof(Mod.FuseConfig) == "table" and Mod.FuseConfig.STATION_SLACK) or 15) - 2)
	Data.SELL_MAX_DISTANCE = (typeof(Mod.SellConfig) == "table" and Mod.SellConfig.MAX_SELL_DISTANCE) or 30
	Data.SELL_STATION_RANGE = math.min(8, math.max(6, Data.SELL_MAX_DISTANCE - 4))
	Data.SELL_BATCH_SIZE = math.min(100, (typeof(Mod.SellConfig) == "table" and Mod.SellConfig.MAX_ITEMS_PER_SELL) or 100)

	-- Live rarity list: discovered from FoodConfig / AnimalsConfig (not hardcoded)
	local raritySeen: { [string]: boolean } = {}
	local rarityList: { string } = {}
	local function addRarity(name: any)
		if typeof(name) ~= "string" or name == "" or raritySeen[name] then
			return
		end
		raritySeen[name] = true
		table.insert(rarityList, name)
	end
	-- Prefer explicit order if AnimalsConfig exposes one
	if typeof(Mod.AnimalsConfig) == "table" then
		local order = Mod.AnimalsConfig.RarityOrder or Mod.AnimalsConfig.Rarities or Mod.AnimalsConfig.RarityList
		if typeof(order) == "table" then
			for _, n in ipairs(order) do
				addRarity(n)
			end
		end
	end
	if typeof(Mod.FoodConfig) == "table" and typeof(Mod.FoodConfig.Foods) == "table" then
		for _, food in ipairs(Mod.FoodConfig.Foods) do
			if typeof(food) == "table" then
				addRarity(food.Rarity)
			end
		end
	end
	if typeof(Mod.AnimalsConfig) == "table" then
		local animals = Mod.AnimalsConfig.Animals or Mod.AnimalsConfig.List or Mod.AnimalsConfig
		if typeof(animals) == "table" then
			for _, entry in pairs(animals) do
				if typeof(entry) == "table" then
					addRarity(entry.Rarity or entry.rarity)
				end
			end
		end
	end
	-- Fallback baseline if configs empty
	if #rarityList == 0 then
		for _, n in ipairs({ "Common", "UnCommon", "Rare", "Epic", "Legendary", "Mythic", "Divine", "Cosmic", "Eternal", "Secret" }) do
			addRarity(n)
		end
	end
	Data.RARITY_ORDER = rarityList

	Data.MUTATION_ORDER = {}
	if typeof(Mod.MutationsConfig) == "table" and typeof(Mod.MutationsConfig.Order) == "table" then
		for _, n in ipairs(Mod.MutationsConfig.Order) do
			table.insert(Data.MUTATION_ORDER, n)
		end
	end

	Data.KEEP_RARITY_OPTIONS = { "None (Sell All Below $)" }
	Data.RESERVE_BALUT_OPTIONS = { "None (Throw All)" }
	Data.RARITY_RANK = {}
	Data.RARITY_RANK_LOWER = {}
	for idx, rarityName in ipairs(Data.RARITY_ORDER) do
		Data.RARITY_RANK[rarityName] = idx
		Data.RARITY_RANK_LOWER[string.lower(rarityName)] = idx
		table.insert(Data.KEEP_RARITY_OPTIONS, rarityName)
		table.insert(Data.RESERVE_BALUT_OPTIONS, rarityName)
	end

	Data.SUFFIX_LIST = {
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
	}

	Data.SUFFIX_MAP = {}
	for _, item in ipairs(Data.SUFFIX_LIST) do
		Data.SUFFIX_MAP[string.lower(item.suffix)] = item.mult
	end

	Data.foodScoreMap = {}
	Data.foodRarityMap = {}
	Data.buyableBalutNames = {}
	for _, food in ipairs(Mod.FoodConfig.Foods) do
		Data.foodScoreMap[food.Name] = (food.AttractionPower or 0) * 10000000 + (food.Odds or 0)
		Data.foodRarityMap[food.Name] = food.Rarity or "Common"
		if not food.RobuxOnly and not food.EventOnly and not food.CreatorOnly and not food.Hidden then
			table.insert(Data.buyableBalutNames, food.Name)
		end
	end

	Data.vendorBalutNames = {}
	for _, item in ipairs(Mod.NightMarketConfig.Items or {}) do
		if not item.RobuxOnly and not item.Hidden and (item.Price or 0) > 0 then
			table.insert(Data.vendorBalutNames, item.Name)
		end
	end
	if #Data.vendorBalutNames == 0 then
		Data.vendorBalutNames = table.clone(Data.buyableBalutNames)
	end

	-- Area power table from ThrowConfig (for auto power-by-area)
	Data.AREA_POWER = {}
	Data.AREA_ORDER = {}
	Data.THROW_AREA_OPTIONS = { "Max Power" }
	if typeof(Mod.ThrowConfig) == "table" and typeof(Mod.ThrowConfig.AREA_POWER) == "table" then
		for areaName, power in pairs(Mod.ThrowConfig.AREA_POWER) do
			if typeof(areaName) == "string" and typeof(power) == "number" then
				Data.AREA_POWER[areaName] = power
			end
		end
	end
	if typeof(Mod.AreasConfig) == "table" and typeof(Mod.AreasConfig.AreaOrder) == "table" then
		for _, areaName in ipairs(Mod.AreasConfig.AreaOrder) do
			table.insert(Data.AREA_ORDER, areaName)
			table.insert(Data.THROW_AREA_OPTIONS, areaName)
		end
	else
		-- fallback: sort AREA_POWER keys by power
		local tmp = {}
		for name, power in pairs(Data.AREA_POWER) do
			table.insert(tmp, { name = name, power = power })
		end
		table.sort(tmp, function(a, b)
			return a.power < b.power
		end)
		for _, row in ipairs(tmp) do
			table.insert(Data.AREA_ORDER, row.name)
			table.insert(Data.THROW_AREA_OPTIONS, row.name)
		end
	end
end

-- ============================================================================
-- 8. CORE HELPERS (numbers, rarity, world/player queries)
-- ============================================================================
local Fn: { [string]: any } = {}

function Fn.getRarityRank(rarityName: string?): number
	if typeof(rarityName) ~= "string" or rarityName == "" then
		return 1
	end
	return Data.RARITY_RANK[rarityName] or Data.RARITY_RANK_LOWER[string.lower(rarityName)] or 1
end

function Fn.parseSuffixNumber(rawText: string): number?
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

function Fn.shortNum(value: number): string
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

function Fn.resetVendorSession(sessionKey: string?)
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

function Fn.syncThrowSkipTimers(shouldSkip: boolean)
	if typeof(Mod.ThrowConfig) ~= "table" or typeof(Mod.origThrowSkipTimers) ~= "table" then
		return
	end
	if shouldSkip then
		if typeof(Mod.ThrowConfig.STANCE_TRANSITION) == "table" then
			Mod.ThrowConfig.STANCE_TRANSITION.Hold = 0
		end
		if typeof(Mod.ThrowConfig.ATTRACT_TRANSITION) == "table" then
			Mod.ThrowConfig.ATTRACT_TRANSITION.Hold = 0
		end
		if typeof(Mod.ThrowConfig.REVEAL_TRANSITION) == "table" then
			Mod.ThrowConfig.REVEAL_TRANSITION.Hold = 0
		end
		Mod.ThrowConfig.LANDED_PAUSE = 0
		Mod.ThrowConfig.REVEAL_EAT_TIME = 0
		Mod.ThrowConfig.REVEAL_HOP_CROUCH_TIME = 0
		Mod.ThrowConfig.REVEAL_HOP_TIME = 0
		Mod.ThrowConfig.REVEAL_HOP_SETTLE_TIME = 0
		Mod.ThrowConfig.REVEAL_DETAIL_STAGGER = 0
		Mod.ThrowConfig.REVEAL_INCOME_COUNT_TIME = 0
	else
		if typeof(Mod.ThrowConfig.STANCE_TRANSITION) == "table" then
			Mod.ThrowConfig.STANCE_TRANSITION.Hold = Mod.origThrowSkipTimers.STANCE_HOLD
		end
		if typeof(Mod.ThrowConfig.ATTRACT_TRANSITION) == "table" then
			Mod.ThrowConfig.ATTRACT_TRANSITION.Hold = Mod.origThrowSkipTimers.ATTRACT_HOLD
		end
		if typeof(Mod.ThrowConfig.REVEAL_TRANSITION) == "table" then
			Mod.ThrowConfig.REVEAL_TRANSITION.Hold = Mod.origThrowSkipTimers.REVEAL_HOLD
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

function Fn.enforceBenchShiftUnlock(charOverride: Model?)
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

function Fn.bindCharacterBenchWatcher(character: Model)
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

function Fn.getOwnPlot(): Instance?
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

function Fn.getPullUpBarMarker(): BasePart?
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

-- AnimalsConfig.Pets is a dictionary keyed by the full pet name, including
-- mutation variants ("Gold Diwata" -> { Species = "Diwata", Mutation = "Gold" }).
-- There is no AnimalsConfig.Get in this game (verified), but the guarded fallback
-- keeps this working if the config ever gains one.
function Fn.getAnimalConfigEntry(animalName: string): any
	if typeof(Mod.AnimalsConfig) ~= "table" or typeof(animalName) ~= "string" or animalName == "" then
		return nil
	end
	local pets = Mod.AnimalsConfig.Pets
	if typeof(pets) == "table" and typeof(pets[animalName]) == "table" then
		return pets[animalName]
	end
	if typeof(Mod.AnimalsConfig.Get) == "function" then
		local ok, info = pcall(Mod.AnimalsConfig.Get, animalName)
		if ok and typeof(info) == "table" then
			return info
		end
	end
	if typeof(Mod.AnimalsConfig[animalName]) == "table" then
		return Mod.AnimalsConfig[animalName]
	end
	return nil
end

function Fn.getPetRarity(tool: Tool, baseName: string): string
	for _, attrName in ipairs({ "Rarity", "Tier", "PetRarity", "AnimalRarity" }) do
		local attrRarity = tool:GetAttribute(attrName)
		if typeof(attrRarity) == "string" and attrRarity ~= "" then
			return attrRarity
		end
	end
	local info = Fn.getAnimalConfigEntry(baseName)
	if typeof(info) == "table" and typeof(info.Rarity) == "string" and info.Rarity ~= "" then
		return info.Rarity
	end
	return "Common"
end

function Fn.getPetMutation(tool: Tool, baseName: string?): string
	for _, attrName in ipairs({ "Mutation", "MutationName", "Variant", "Modifier", "Trait" }) do
		local val = tool:GetAttribute(attrName)
		if typeof(val) == "string" and val ~= "" then
			local lower = string.lower(val)
			if lower ~= "none" and lower ~= "normal" and lower ~= "default" and lower ~= "regular" and lower ~= "basic" and lower ~= "standard" then
				return val
			end
		end
	end
	for _, boolAttr in ipairs({ "Mutated", "IsMutated", "Shiny", "Golden", "Rainbow", "Diamond", "Toxic", "Galactic" }) do
		if tool:GetAttribute(boolAttr) == true then
			return boolAttr
		end
	end
	-- The game encodes mutations in the pet name ("Gold Diwata", "Rainbow Pilandok")
	-- rather than in tool attributes. Read the authoritative value from AnimalsConfig,
	-- and fall back to the name prefix if the config entry only exposes Species.
	if typeof(baseName) == "string" and baseName ~= "" then
		local info = Fn.getAnimalConfigEntry(baseName)
		if typeof(info) == "table" then
			if typeof(info.Mutation) == "string" and info.Mutation ~= "" and string.lower(info.Mutation) ~= "none" then
				return info.Mutation
			end
			if typeof(info.Species) == "string" and info.Species ~= "" and info.Species ~= baseName then
				local at = string.find(baseName, info.Species, 1, true)
				if at and at > 1 then
					return (string.gsub(string.sub(baseName, 1, at - 1), "%s+$", ""))
				end
			end
		end
	end
	return ""
end

function Fn.getEquippedPetIdSet(): { [string]: boolean }
	return cacheGet("equippedPetIds", 2.0, function()
		local equippedSet: { [string]: boolean } = {}
		local plot = Fn.getOwnPlot()
		if plot then
			for _, child in ipairs(plot:GetChildren()) do
				local lower = string.lower(child.Name)
				if lower:find("animal") or lower:find("pet") or lower:find("spawn") or lower:find("placed") then
					local v = child:GetAttribute("AnimalId")
					if typeof(v) == "string" and v ~= "" then
						equippedSet[v] = true
					end
					-- Placed pets are direct children of BaseAnimals and carry AnimalId
					-- on the model itself, so one level is enough. GetDescendants() here
					-- touched every body part and was the single hottest call in the hub.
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

function Fn.getPetSellValue(tool: Tool): number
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

function Fn.collectPlayerPets(): { any }
	local results = {}
	local character = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local equippedSet = Fn.getEquippedPetIdSet()

	local catAttr = if typeof(Mod.InventoryConfig) == "table" then Mod.InventoryConfig.CATEGORY_ATTRIBUTE else nil
	local petsCategory = if typeof(Mod.InventoryConfig) == "table" and typeof(Mod.InventoryConfig.Categories) == "table"
		then Mod.InventoryConfig.Categories.Pets
		else nil

	local function scanContainer(container: Instance?, isHeld: boolean)
		if not container then
			return
		end
		for _, item in ipairs(container:GetChildren()) do
			if item:IsA("Tool") then
				local petId = item:GetAttribute("AnimalId")
				local rawName = item:GetAttribute("AnimalName")
				if typeof(petId) == "string" and petId ~= "" and typeof(rawName) == "string" and rawName ~= "" then
					if typeof(catAttr) == "string" and petsCategory ~= nil then
						local itemCat = item:GetAttribute(catAttr)
						if itemCat ~= nil and itemCat ~= petsCategory then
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
					-- The game's own sell UI excludes Favorite pets; the hub must
					-- never send them in a batch either.
					local favorite = item:GetAttribute("Favorite") == true

					table.insert(results, {
						tool = item,
						id = petId,
						name = rawName,
						weightKg = w,
						rarity = rarity,
						rarityRank = Fn.getRarityRank(rarity),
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

function Fn.isNightActive(): boolean
	return Workspace:GetAttribute("IsNight") == true
end

function Fn.getActiveLiveEvent(): string?
	-- Verified layout: events are not exposed as Workspace attributes (the server
	-- only exposes IsNight / boost timers). The client keeps EventAreas.UFO parked
	-- under Functional, and the live event folder is Functional.ActiveEvents.
	-- This checks attributes first (cheap), then the event folders, and only falls
	-- back to a top-level name scan.
	return cacheGet("liveEvent", 0.4, function()
		for _, container in { Workspace, ReplicatedStorage } do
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

function Fn.isLiveEventOverrideActive(): boolean
	return State.autoLiveEventsEnabled and (Fn.getActiveLiveEvent() ~= nil)
end

function Fn.isNightVendorActive(): boolean
	return Fn.isNightActive() and State.autoBuyVendorEnabled and not State.vendorNightDone
end

function Fn.isNightOverrideActive(): boolean
	return Fn.isNightActive() and (State.autoThrowAtNightEnabled or Fn.isNightVendorActive())
end

function Fn.isBenchPhaseActive(): boolean
	if Fn.isLiveEventOverrideActive() or Fn.isNightOverrideActive() then
		return false
	end
	return if State.fullAfkEnabled then (State.afkPhase == "Bench") else State.autoBenchPressEnabled
end

function Fn.isBenchUpgradeActive(): boolean
	if Fn.isLiveEventOverrideActive() or Fn.isNightOverrideActive() then
		return false
	end
	return if State.fullAfkEnabled then (State.afkPhase == "Bench" and State.autoUpgradeBenchEnabled) else State.autoUpgradeBenchEnabled
end

function Fn.isRollPhaseActive(): boolean
	if Fn.isLiveEventOverrideActive() or Fn.isNightOverrideActive() then
		return false
	end
	return if State.fullAfkEnabled then (State.afkPhase == "Roll") else State.autoRollBuyEnabled
end

function Fn.isRollUpgradeActive(): boolean
	if Fn.isLiveEventOverrideActive() or Fn.isNightOverrideActive() then
		return false
	end
	return if State.fullAfkEnabled then (State.afkPhase == "Roll" and State.autoUpgradeRollEnabled) else State.autoUpgradeRollEnabled
end

function Fn.isThrowPhaseActive(): boolean
	if Fn.isLiveEventOverrideActive() then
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

function Fn.isBenchFallbackActive(): boolean
	return Fn.isThrowPhaseActive() and State.fallbackBenchWhenNoBalut and (Fn.pickBestBalutTool() == nil)
end

function Fn.isAuto2xActive(): boolean
	return State.autoBenchPressEnabled or Fn.isBenchPhaseActive() or Fn.isBenchFallbackActive()
end

function Fn.hasOfficialAutoClick(): boolean
	return LocalPlayer:GetAttribute("AutoClickOwned") == true
end

function Fn.isOfficialAutoClickOn(): boolean
	return LocalPlayer:GetAttribute("AutoClickOn") == true
end

function Fn.setOfficialAutoClick(enabled: boolean)
	local name = "SetAutoClick"
	local def = Mod.RemoteConfig and Mod.RemoteConfig.PullUpBar and Mod.RemoteConfig.PullUpBar.SetAutoClick
	if typeof(def) == "table" and typeof(def.Name) == "string" then
		name = def.Name
	end
	pcall(function()
		Mod.NetModule:RemoteEvent(name):FireServer(enabled == true)
	end)
end

function Fn.ensureOfficialAutoClick(): boolean
	if not State.useOfficialAutoClick then
		return false
	end
	if not Fn.hasOfficialAutoClick() then
		return false
	end
	if not Fn.isOfficialAutoClickOn() then
		Fn.setOfficialAutoClick(true)
	end
	return true
end

function Fn.startOfficialAutoRoll(): boolean
	if not State.useOfficialAutoRoll then
		return false
	end
	local def = Mod.RemoteConfig and Mod.RemoteConfig.Food and Mod.RemoteConfig.Food.AutoRollStart
	if typeof(def) ~= "table" or typeof(def.Name) ~= "string" then
		return false
	end
	local ok = pcall(function()
		Mod.NetModule:Invoke(def.Name)
	end)
	return ok
end

function Fn.stopOfficialAutoRoll()
	local def = Mod.RemoteConfig and Mod.RemoteConfig.Food and Mod.RemoteConfig.Food.AutoRollStop
	if typeof(def) ~= "table" or typeof(def.Name) ~= "string" then
		return
	end
	pcall(function()
		Mod.NetModule:Invoke(def.Name)
	end)
end

function Fn.fireProximityPrompt(prompt: ProximityPrompt)
	if not prompt or not prompt.Parent then
		return
	end
	local hold = 0.45
	pcall(function()
		hold = math.max(0.4, (prompt.HoldDuration or 0.4) + 0.05)
	end)
	-- Prefer executor helper with duration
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

-- ============================================================================
-- CONTINUOUS 20Hz LOOKAHEAD NAVIGATION CONTROLLER
-- Eliminates waypoint stop-and-go pauses and loop-to-loop MoveTo hijacking.
-- ============================================================================
local Nav = {
	active = false,
	owner = "",
	priority = 0,
	leaseUntil = 0,
	goalPos = nil :: Vector3?,
	stopRange = 4,
	waypoints = {} :: { PathWaypoint },
	index = 1,
	computing = false,
	lastMoveIssuedAt = 0,
	lastMoveTarget = nil :: Vector3?,
	lastProgressPos = nil :: Vector3?,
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

function Fn.stopWalk(owner: string?)
	if not Nav.active then
		return
	end
	if owner == nil or Nav.owner == owner then
		Fn.clearNav()
	end
end

local function computeAgentPath(fromPos: Vector3, toPos: Vector3): { PathWaypoint }?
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

local function hasClearLineOfSight(character: Model, fromPos: Vector3, toPos: Vector3): boolean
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

local function dispatchAsyncPath(gen: number, fromPos: Vector3, toPos: Vector3)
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
			-- Skip first node if it's right on top of the character so we never step backward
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
		Nav.lastMoveIssuedAt = 0 -- force immediate MoveTo on next stepper tick
	end)
end

-- Dedicated 20Hz continuous stepper: chains waypoints ahead of arrival so the
-- humanoid maintains uninterrupted walking velocity without stopping at nodes.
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
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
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

			-- Stuck detection: only triggers if actually blocked for > 0.9s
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

			local desiredMovePos: Vector3? = nil

			-- Direct line-of-sight final approach when close and unobstructed
			if distToGoal <= 9.5 and hasClearLineOfSight(character, root.Position, goal) then
				desiredMovePos = goal
			elseif #Nav.waypoints > 0 and Nav.index <= #Nav.waypoints then
				-- Lookahead chaining: advance to next waypoint 4.5 studs BEFORE reaching current node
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
				-- Fallback direct MoveTo while path computes or if straight line
				desiredMovePos = goal
				if now - Nav.lastRecomputeAt >= 1.5 and distToGoal > 9.5 then
					dispatchAsyncPath(Nav.navGen, root.Position, goal)
				end
			end

			if desiredMovePos then
				local targetChanged = (Nav.lastMoveTarget == nil) or ((Nav.lastMoveTarget - desiredMovePos).Magnitude > 0.75)
				-- Re-issue MoveTo every 2.0s so Roblox's 8-second MoveTo timeout never cancels a long walk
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

-- Registers/refreshes a continuous walk target with ownership & priority protection.
function Fn.stepWalkTo(targetPos: Vector3, stopRange: number?, owner: string?, priority: number?): boolean
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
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

	-- Do not let a lower-priority loop (e.g. UlanCatch) hijack an active station walk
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

-- Blocking pathfinder walk for long multi-step journeys (Sell booth, Fuse station, Santa gifts).
-- Claims top priority (100) in the continuous 20Hz Nav stepper so nothing interrupts it.
function Fn.walkToPositionBlocking(
	targetPos: Vector3,
	stopRange: number,
	maxSeconds: number,
	cancelCheck: (() -> boolean)?,
	onProgress: ((number) -> ())?
): boolean
	local deadline = os.clock() + maxSeconds

	while isAlive() and os.clock() < deadline do
		if cancelCheck and cancelCheck() then
			Fn.stopWalk("BlockingWalk")
			return false
		end

		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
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
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	Fn.stopWalk("BlockingWalk")
	return root ~= nil and (root.Position - targetPos).Magnitude <= stopRange
end

function Fn.collectSantaGifts(): number
	-- Workspace.SantaGifts (SantaConfig.FOLDER); open via ProximityPrompt hold (HOLD_DURATION 0.4)
	local folderName = "SantaGifts"
	if typeof(Mod.SantaConfig) == "table" and typeof(Mod.SantaConfig.FOLDER) == "string" then
		folderName = Mod.SantaConfig.FOLDER
	end
	local folder = Workspace:FindFirstChild(folderName)
	if not folder then
		-- sometimes nested
		folder = Workspace:FindFirstChild(folderName, true)
	end
	if not folder then
		return 0
	end
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and humanoid and humanoid.Health > 0) then
		return 0
	end
	local collected = 0
	local gifts = folder:GetChildren()
	table.sort(gifts, function(a, b)
		local pa = a:IsA("BasePart") and a or a:FindFirstChildWhichIsA("BasePart", true)
		local pb = b:IsA("BasePart") and b or b:FindFirstChildWhichIsA("BasePart", true)
		if not pa or not pb then
			return false
		end
		return (root.Position - pa.Position).Magnitude < (root.Position - pb.Position).Magnitude
	end)
	for _, gift in ipairs(gifts) do
		if not isAlive() or not State.autoSantaGiftsEnabled then
			break
		end
		local giftId = gift:GetAttribute("GiftId")
		if giftId ~= nil then
			local openedKey = ("SantaGiftOpened_%s"):format(tostring(giftId))
			if LocalPlayer:GetAttribute(openedKey) ~= nil then
				continue
			end
		end
		local part: BasePart? = if gift:IsA("BasePart") then gift else gift:FindFirstChildWhichIsA("BasePart", true)
		local prompt = gift:FindFirstChildWhichIsA("ProximityPrompt", true)
		if not prompt and part then
			prompt = part:FindFirstChildWhichIsA("ProximityPrompt", true)
		end
		if part then
			local dist = (root.Position - part.Position).Magnitude
			if dist > 8.5 then
				local walkMax = math.clamp(dist / 10 + 8, 10, 32)
				Fn.walkToPositionBlocking(part.Position, 8, walkMax, function()
					return not State.autoSantaGiftsEnabled
				end)
				root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not root then
					break
				end
			end
		end
		if prompt and prompt.Enabled then
			Fn.fireProximityPrompt(prompt)
			collected += 1
			task.wait(0.35)
		elseif part then
			-- fallback: any prompt under gift after move
			for _, d in ipairs(gift:GetDescendants()) do
				if d:IsA("ProximityPrompt") then
					Fn.fireProximityPrompt(d)
					collected += 1
					task.wait(0.35)
					break
				end
			end
		end
	end
	return collected
end

function Fn.catchUlanDrops(): number
	-- UlanCatch is a RemoteEvent taking drop Id (number/string), not a part
	local catchName = "UlanCatch"
	local getName = "UlanGetDrops"
	local def = Mod.RemoteConfig and Mod.RemoteConfig.UlanNgBalut
	if typeof(def) == "table" then
		if typeof(def.Catch) == "table" and typeof(def.Catch.Name) == "string" then
			catchName = def.Catch.Name
		end
		if typeof(def.GetDrops) == "table" and typeof(def.GetDrops.Name) == "string" then
			getName = def.GetDrops.Name
		end
	end
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return 0
	end
	local caught = 0
	local nearestPos: Vector3? = nil
	local nearestDist = math.huge
	local ok, drops = pcall(function()
		return Mod.NetModule:Invoke(getName)
	end)
	if ok and typeof(drops) == "table" then
		for _, drop in pairs(drops) do
			if not isAlive() or not State.autoUlanCatchEnabled then
				break
			end
			local id = nil
			local pos = nil
			if typeof(drop) == "table" then
				id = drop.Id or drop.id or drop.DropId
				pos = drop.Position or drop.Pos or drop.Land or drop.LandPos
			else
				id = drop
			end
			if id ~= nil then
				if typeof(pos) == "Vector3" then
					local d = (root.Position - pos).Magnitude
					if d > 16 then
						if d < nearestDist then
							nearestDist = d
							nearestPos = pos
						end
						continue
					end
				end
				pcall(function()
					Mod.NetModule:RemoteEvent(catchName):FireServer(id)
				end)
				caught += 1
				task.wait(0.05)
			end
		end
	end
	local primaryRoutineBusy = State.petStationBusy
		or Fn.isThrowPhaseActive()
		or Fn.isBenchPhaseActive()
		or Fn.isRollPhaseActive()
		or (Fn.isNightVendorActive() and State.vendorBusy)
		or Fn.isLiveEventOverrideActive()
	if caught == 0 and nearestPos and not primaryRoutineBusy then
		if OnPullUpBar.Value then
			Mod.StopTraining:FireServer()
		else
			Fn.stepWalkTo(nearestPos, 11, "UlanCatch", 20)
		end
	end
	return caught
end

function Fn.claimFreeGiftsReady(): number
	local claimed = 0
	local statusName = "FreeGiftsGetStatus"
	local spinName = "FreeGiftsSpin"
	local fg = Mod.RemoteConfig and Mod.RemoteConfig.FreeGifts
	if typeof(fg) == "table" then
		if typeof(fg.GetStatus) == "table" and typeof(fg.GetStatus.Name) == "string" then
			statusName = fg.GetStatus.Name
		end
		if typeof(fg.Spin) == "table" and typeof(fg.Spin.Name) == "string" then
			spinName = fg.Spin.Name
		end
	end
	local ok, status = pcall(function()
		return Mod.NetModule:Invoke(statusName)
	end)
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
			local spinOk = pcall(function()
				Mod.NetModule:Invoke(spinName, idx)
			end)
			if spinOk then
				claimed += 1
				task.wait(0.4)
			end
		end
	end
	return claimed
end



function Fn.claimDailyReward(): boolean
	local ok, status = pcall(function()
		return Mod.NetModule:Invoke("GetDailyRewardsStatus")
	end)
	if not ok or typeof(status) ~= "table" then
		return false
	end
	local can = status.CanClaim == true or status.Ready == true or status.Claimable == true
	if status.Available == true then
		can = true
	end
	-- some shapes use ClaimedToday false + streak
	if status.ClaimedToday == false and status.Claimed ~= true then
		can = true
	end
	if not can and typeof(status.RemainingSeconds) == "number" and status.RemainingSeconds <= 0 then
		can = true
	end
	if can then
		local ok2 = pcall(function()
			Mod.NetModule:Invoke("ClaimDailyReward")
		end)
		return ok2
	end
	return false
end

function Fn.claimOfflineEarnings(): boolean
	local ok, status = pcall(function()
		return Mod.NetModule:Invoke("GetOfflineEarningsStatus")
	end)
	if not ok or typeof(status) ~= "table" then
		return false
	end
	local amount = status.Amount or status.Cash or status.Earnings or status.Value
	if amount and typeof(amount) == "number" and amount <= 0 then
		return false
	end
	if status.CanClaim == false then
		return false
	end
	local ok2 = pcall(function()
		Mod.NetModule:Invoke("ClaimOfflineEarnings")
	end)
	return ok2
end

function Fn.claimLeaveReward(): boolean
	pcall(function()
		Mod.NetModule:Invoke("RequestLeaveReward")
	end)
	local ok = pcall(function()
		Mod.NetModule:Invoke("ClaimLeaveReward")
	end)
	return ok
end

function Fn.claimSimbangGabi(): boolean
	local ok, status = pcall(function()
		return Mod.NetModule:Invoke("SimbangGabiStatus")
	end)
	if ok and typeof(status) == "table" then
		if status.CanClaim == false or status.Ready == false then
			return false
		end
	end
	local ok2 = pcall(function()
		Mod.NetModule:Invoke("SimbangGabiClaim")
	end)
	return ok2
end

function Fn.claimPaskoAguinaldo(): boolean
	local ok = pcall(function()
		Mod.NetModule:Invoke("PaskoAguinaldo")
	end)
	return ok
end



function Fn.claimAnimalIndex(): number
	local claimed = 0
	-- Prefer claim-all
	local okAll, resAll = pcall(function()
		return Mod.NetModule:Invoke("ClaimAllAnimalRewards")
	end)
	if okAll and resAll ~= false then
		claimed += 1
	end
	local okSt, status = pcall(function()
		return Mod.NetModule:Invoke("GetIndexStatus")
	end)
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
					local ok = pcall(function()
						Mod.NetModule:Invoke("ClaimAnimalReward", id)
					end)
					if ok then
						claimed += 1
						task.wait(0.15)
					end
				end
			end
		end
	end
	return claimed
end

function Fn.setLuckyThrow(enabled: boolean)
	pcall(function()
		Mod.NetModule:RemoteEvent("SetLuckyThrow"):FireServer(enabled == true)
	end)
end

function Fn.ensureLuckyThrowOn()
	if not State.autoLuckyThrowEnabled then
		return
	end
	-- Only useful if player has LuckyThrows5 / LuckyThrows50 charges (game-tracked)
	local charges = 0
	pcall(function()
		local pd = LocalPlayer:FindFirstChild("PlayerData")
		-- attributes may be on player
		local a50 = LocalPlayer:GetAttribute("LuckyThrows50")
		local a5 = LocalPlayer:GetAttribute("LuckyThrows5")
		if typeof(a50) == "number" then charges += a50 end
		if typeof(a5) == "number" then charges += a5 end
	end)
	if LocalPlayer:GetAttribute("LuckyThrowOn") ~= true then
		Fn.setLuckyThrow(true)
	end
end

function Fn.claimGroupRewards(): boolean
	local ok, status = pcall(function()
		return Mod.NetModule:Invoke("GetStatus")
	end)
	-- Group rewards GetStatus name may collide; try RemoteConfig path
	local gr = Mod.RemoteConfig and Mod.RemoteConfig.GroupRewards
	if typeof(gr) == "table" and typeof(gr.GetStatus) == "table" then
		ok, status = pcall(function()
			return Mod.NetModule:Invoke(gr.GetStatus.Name)
		end)
	end
	if not ok then
		return false
	end
	local claimName = "ClaimReward"
	if typeof(gr) == "table" and typeof(gr.ClaimReward) == "table" and typeof(gr.ClaimReward.Name) == "string" then
		claimName = gr.ClaimReward.Name
	end
	local ok2 = pcall(function()
		Mod.NetModule:Invoke(claimName)
	end)
	return ok2
end

function Fn.redeemCode(code: string): boolean
	if typeof(code) ~= "string" or code == "" then
		return false
	end
	local ok, res = pcall(function()
		return Mod.NetModule:Invoke("RedeemCode", code)
	end)
	return ok and res ~= false
end


function Fn.getAreaPower(areaName: string): number?
	if typeof(areaName) ~= "string" then
		return nil
	end
	return Data.AREA_POWER[areaName]
end

function Fn.applyThrowPowerForArea()
	if typeof(Mod.ThrowPowerChoice) ~= "table" or typeof(Mod.ThrowPowerChoice.Set) ~= "function" then
		return
	end
	if not State.autoAreaPowerEnabled or State.targetThrowArea == "Max Power" or State.areaPowerMode == "Max Power" then
		pcall(function()
			Mod.ThrowPowerChoice.Set(nil)
		end)
		return
	end
	local need = Fn.getAreaPower(State.targetThrowArea)
	if typeof(need) ~= "number" then
		pcall(function()
			Mod.ThrowPowerChoice.Set(nil)
		end)
		return
	end
	local maxPower = 0
	pcall(function()
		maxPower = Mod.ThrowPowerChoice.GetMax() or 0
	end)
	if maxPower > 0 and maxPower < need then
		pcall(function()
			Mod.ThrowPowerChoice.Set(nil)
		end)
		return
	end
	local target = if maxPower > 0 then math.min(need, maxPower) else need
	pcall(function()
		Mod.ThrowPowerChoice.Set(target)
	end)
end

function Fn.isSkipActive(): boolean
	-- Independent toggle: works whenever enabled (not tied only to throw phase)
	return State.skipThrowEnabled == true
end

function Fn.syncSkipSetting()
	local shouldSkip = Fn.isSkipActive()
	if shouldSkip and not State.appliedSkipActive then
		pcall(function()
			State.savedSkipSetting = Mod.SkipSetting.IsEnabled()
		end)
	end
	if shouldSkip ~= State.appliedSkipActive then
		State.appliedSkipActive = shouldSkip
		Fn.syncThrowSkipTimers(shouldSkip)
		pcall(function()
			if shouldSkip then
				Mod.SkipSetting.SetEnabled(true)
			else
				Mod.SkipSetting.SetEnabled(State.savedSkipSetting == true)
			end
		end)
	end
end

function Fn.getX2Button(): GuiObject?
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local main = playerGui and playerGui:FindFirstChild("Main")
	local frames = main and main:FindFirstChild("Frames")
	local x2Button = frames and frames:FindFirstChild("X2PullUp")
	if x2Button and x2Button:IsA("GuiObject") then
		return x2Button
	end
	return nil
end

function Fn.getCash(): number
	local mantissa = LocalPlayer:GetAttribute("CashMantissa")
	local exponent = LocalPlayer:GetAttribute("CashExponent")
	if typeof(mantissa) == "number" and typeof(exponent) == "number" then
		return mantissa * (10 ^ exponent)
	end
	return 0
end

function Fn.getPlayerLevel(): number
	local lv = PlayerData:FindFirstChild("Level")
	return if lv and lv:IsA("ValueBase") then (lv :: any).Value else 1
end

function Fn.getPlayerRebirths(): number
	local rb = PlayerData:FindFirstChild("Rebirths")
	return if rb and rb:IsA("ValueBase") then (rb :: any).Value else 0
end

function Fn.getPullUpBarLevel(): number
	local level = PlayerData:FindFirstChild("PullUpBarLevel")
	return if level then level.Value else 0
end

function Fn.getCurrentBenchXpPerSec(): number
	local level = Fn.getPullUpBarLevel()
	local levelCfg = Mod.PullUpBarConfig.Levels[level]
	local baseXp = (levelCfg and levelCfg.XpPerSecond) or 0
	if PullUpBarX2Active.Value then
		return baseXp * Data.X2_MULTIPLIER
	end
	return baseXp
end

function Fn.getX2TelemetryLabel(): string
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

function Fn.getThrowPrediction(): (string?, number?)
	if typeof(Mod.ThrowConfig) ~= "table" then
		return nil, nil
	end
	local power = 0
	if typeof(Mod.ThrowPowerChoice) == "table" then
		if typeof(Mod.ThrowPowerChoice.Get) == "function" then
			local ok, val = pcall(Mod.ThrowPowerChoice.Get)
			if ok and typeof(val) == "number" then
				power = val
			end
		end
		if power <= 0 and typeof(Mod.ThrowPowerChoice.GetMax) == "function" then
			local okMax, maxVal = pcall(Mod.ThrowPowerChoice.GetMax)
			if okMax and typeof(maxVal) == "number" then
				power = maxVal
			end
		end
	end
	if power <= 0 then
		for _, key in ipairs({ "ThrowPower", "Power", "Strength" }) do
			local v = PlayerData:FindFirstChild(key)
			if v and v:IsA("ValueBase") and typeof((v :: any).Value) == "number" then
				power = (v :: any).Value
				break
			end
		end
	end
	local okDist, landingStuds = pcall(Mod.ThrowConfig.GetLandingDistance, power, Data.PERFECT_SECTION)
	local okArea, areaName = pcall(Mod.ThrowConfig.GetReachedArea, power)
	local okLuck, luckMult = pcall(Mod.ThrowConfig.GetLuck, if okDist then landingStuds else 0)
	if okArea and typeof(areaName) == "string" then
		return areaName, if okLuck and typeof(luckMult) == "number" then luckMult else nil
	end
	return nil, nil
end

function Fn.updateOverviewStatus()
	local worldTag = if Fn.isNightActive() then "Night" else "Day"
	local activeEv = Fn.getActiveLiveEvent()
	if activeEv then
		worldTag ..= " (" .. activeEv .. ")"
	end

	local routine = "Idle"
	if Fn.isLiveEventOverrideActive() then
		routine = "Live Event (" .. tostring(activeEv) .. ")"
	elseif Fn.isNightVendorActive() and State.vendorBusy then
		routine = "Night Vendor"
	elseif Fn.isThrowPhaseActive() then
		routine = if Fn.isBenchFallbackActive() then "Throw (Bench Fallback)" else "Auto Throw + Skip"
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

function Fn.updateAfkStatus(detail: string?)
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

function Fn.getBenchTargetPosition(): Vector3?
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
	if Fn.isLiveEventOverrideActive() then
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
		if level >= Mod.PullUpBarConfig.MAX_LEVEL then
			upgState = "MAX"
		elseif State.benchUpgradePhase then
			upgState = State.benchUpgradePhase
		else
			local nextLevel = Mod.PullUpBarConfig.Levels[level + 1]
			local cost = nextLevel and nextLevel.UpgradeCost or 0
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

function Fn.updatePetStatus(detail: string?)
	if detail then
		State.petActionLabel = detail
	end
	local pct = Fn.getSellPercent()
	local ruleLabel = if pct
		then string.format("cheapest %s%%", Fn.shortNum(pct))
		else "$" .. Fn.shortNum(State.maxPetSellValue) .. "/s"
	Status.pet:Set(string.format(
		"%s | Equip: %s (%ds) | Sell: %s: %s | Sold: %d | Fused: %d",
		State.petActionLabel,
		if State.autoEquipBestPetsEnabled then "ON" else "OFF",
		State.autoEquipInterval,
		ruleLabel,
		if State.autoSellPetsEnabled then "ON" else "OFF",
		Counts.soldPets,
		Counts.fusedPets
	))
end

function Fn.getRollStationPosition(): Vector3?
	return cacheGet("rollStation", 1.0, function()
		local plot = Fn.getOwnPlot()
		local functional = Workspace:FindFirstChild("Functional")
		local markers = functional and functional:FindFirstChild("BaseItemsSpawnCFrames")
		local digits = plot and plot.Name:match("%d+")
		local marker = digits and markers and markers:FindFirstChild(digits)
		local rollMarker = marker and marker:FindFirstChild(Mod.FoodRollConfig.MARKER_NAME or "FoodRollCFrame")
		if rollMarker and rollMarker:IsA("BasePart") then
			return rollMarker.Position
		end
		return nil
	end)
end

function Fn.getDiscountedBalutPrice(basePrice: number): number
	local discountVal = PlayerData:FindFirstChild("FoodRollDiscount")
	local level = if discountVal and discountVal:IsA("ValueBase") then (discountVal :: any).Value else 1
	return Mod.FoodRollConfig.GetPrice(basePrice, level)
end

function Fn.shouldBuyFood(food: any): boolean
	if not food then
		return false
	end
	if food.RobuxOnly or food.EventOnly or food.CreatorOnly or food.Hidden then
		return false
	end
	if (food.Price or 0) <= 0 then
		return false
	end
	local mode: string = State.rollBuyMode
	-- Use a boolean here: testing `mode` directly makes the analyser narrow it
	-- to a single literal and then flag the later "All Affordable" branch.
	local isSpecific = (mode == "Specific Balut")
	if food.Name == Mod.FoodConfig.STARTER_FOOD and not isSpecific then
		return false
	end

	if mode == "All Affordable" then
		return true
	elseif mode == "Specific Balut" then
		return food.Name == State.targetBalutName
	else
		local minRank = Fn.getRarityRank(State.minBuyRarity)
		local foodRank = Fn.getRarityRank(food.Rarity)
		return foodRank >= minRank
	end
end

function Fn.shouldBuyVendorFood(food: any): boolean
	if not food then
		return false
	end
	-- Hard block Robux / Event / Creator / Hidden / free
	if food.RobuxOnly or food.EventOnly or food.CreatorOnly or food.Hidden then
		return false
	end
	if (food.Price or 0) <= 0 then
		return false
	end
	if State.vendorSoldOutItems[food.Name] then
		return false
	end

	local mode: string = State.vendorBuyMode
	if mode == "All Affordable" then
		return true
	elseif mode == "Specific Balut" then
		return food.Name == State.targetVendorBalutName
	else
		local minRank = Fn.getRarityRank(State.minVendorRarity)
		local foodRank = Fn.getRarityRank(food.Rarity)
		return foodRank >= minRank
	end
end

function Fn.updateRollStatus(overrideLabel: string?)
	local label = overrideLabel or State.pendingRollLabel
	if not label then
		if Fn.isLiveEventOverrideActive() then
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

function Fn.updateVendorStatus(overrideLabel: string?)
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

function Fn.getUpgradeTargetPosition(): Vector3?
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

function Fn.getUpgradeCost(): number?
	local level = Fn.getPullUpBarLevel()
	if level <= 0 or level >= Mod.PullUpBarConfig.MAX_LEVEL then
		return nil
	end
	local nextLevel = Mod.PullUpBarConfig.Levels[level + 1]
	return nextLevel and nextLevel.UpgradeCost or nil
end

function Fn.canAffordUpgrade(): boolean
	local cost = Fn.getUpgradeCost()
	return cost ~= nil and Fn.getCash() >= cost
end

function Fn.updateThrowStatus(stateLabel: string?)
	Fn.syncSkipSetting()
	local label = stateLabel or State.pendingThrowLabel
	if not label then
		if not Fn.isThrowPhaseActive() then
			if Fn.isLiveEventOverrideActive() then
				label = "Paused (Live Event)"
			elseif Fn.isNightVendorActive() and State.vendorBusy then
				label = "Paused (Night Vendor)"
			else
				label = "Disabled"
			end
		else
			local isNight = Fn.isNightActive()
			local modePrefix = if isNight
				then (if State.throwBestAtNightEnabled then "[NIGHT: Best] " else "[NIGHT] ")
				else string.format("[DAY: ≤%s] ", State.minDayThrowRarity)
			label = modePrefix .. tostring(Mod.ThrowState.Phase or "Idle") .. (if State.skipThrowEnabled then " (Skip ON)" else " (Skip OFF)") .. (if State.autoAreaPowerEnabled then (" | Pwr:" .. tostring(State.targetThrowArea)) else "")
		end
	end

	local targetArea, predictedLuck = Fn.getThrowPrediction()
	local targetStr = ""
	if targetArea then
		if predictedLuck then
			targetStr = string.format(" | Target: %s (%.1fx)", targetArea, predictedLuck)
		else
			targetStr = " | Target: " .. targetArea
		end
	end

	local lastStr = ""
	if State.lastLandedLuck then
		lastStr = string.format(" | Last: %.2fx%s", State.lastLandedLuck, if State.lastLandedRecord then " [NEW]" else "")
	end

	Status.throw:Set(string.format("%s | Throws: %d%s%s", label, Counts.throw, targetStr, lastStr))
end

function Fn.getDefaultConfigTable(): { [string]: any }
	return {
		autoLoadConfigEnabled = false,
		fullAfkEnabled = false,
		afkBenchSeconds = 60,
		afkRollSeconds = 20,
		afkThrowSeconds = 30,
		autoClaimAfkRewardsEnabled = false,
		autoLiveEventsEnabled = false,
		autoSantaGiftsEnabled = false,
		autoUlanCatchEnabled = false,
		autoFreeGiftsEnabled = false,
		autoDailyRewardsEnabled = false,
		autoOfflineEarningsEnabled = false,
		autoSimbangGabiEnabled = false,
		autoIndexClaimEnabled = false,
		autoLuckyThrowEnabled = false,
		autoGroupRewardsEnabled = false,
		autoRebirthEnabled = false,
		noLevelUpShakeEnabled = true,
		antiAfkEnabled = true,
		allowTeleportFallback = false,
		autoBenchPressEnabled = false,
		autoUpgradeBenchEnabled = false,
		useOfficialAutoClick = false,
		useOfficialAutoRoll = false,
		unlockBenchShiftEnabled = true,
		rollBuyMode = "Minimum Rarity",
		minBuyRarity = "Rare",
		targetBalutName = Data.buyableBalutNames[1] or "Balut",
		autoRollBuyEnabled = false,
		autoUpgradeRollEnabled = false,
		vendorBuyMode = "All Affordable",
		minVendorRarity = "Rare",
		targetVendorBalutName = Data.vendorBalutNames[1] or "Admin Balut",
		autoBuyVendorEnabled = false,
		autoThrowEnabled = false,
		autoThrowAtNightEnabled = false,
		skipThrowEnabled = false,
		reserveBalutRarity = "None (Throw All)",
		throwBestAtNightEnabled = true,
		minDayThrowRarity = "Common",
		autoAreaPowerEnabled = true,
		targetThrowArea = "Max Power",
		fallbackBenchWhenNoBalut = true,
		autoEquipBestPetsEnabled = false,
		autoEquipInterval = 25,
		maxPetSellText = "5000",
		protectMutatedPets = true,
		minPetKeepRarity = "Mythic",
		autoSellPetsEnabled = false,
		autoFusePetsEnabled = false,
		maxFuseRarity = "Legendary",
	}
end

function Fn.buildConfigTable(): { [string]: any }
	return {
		autoLoadConfigEnabled = State.autoLoadConfigEnabled,
		fullAfkEnabled = State.fullAfkEnabled,
		afkBenchSeconds = State.afkBenchSeconds,
		afkRollSeconds = State.afkRollSeconds,
		afkThrowSeconds = State.afkThrowSeconds,
		autoClaimAfkRewardsEnabled = State.autoClaimAfkRewardsEnabled,
		autoLiveEventsEnabled = State.autoLiveEventsEnabled,
		autoSantaGiftsEnabled = State.autoSantaGiftsEnabled,
		autoUlanCatchEnabled = State.autoUlanCatchEnabled,
		autoFreeGiftsEnabled = State.autoFreeGiftsEnabled,
		autoDailyRewardsEnabled = State.autoDailyRewardsEnabled,
		autoOfflineEarningsEnabled = State.autoOfflineEarningsEnabled,
		autoSimbangGabiEnabled = State.autoSimbangGabiEnabled,
		autoIndexClaimEnabled = State.autoIndexClaimEnabled,
		autoLuckyThrowEnabled = State.autoLuckyThrowEnabled,
		autoGroupRewardsEnabled = State.autoGroupRewardsEnabled,
		autoRebirthEnabled = State.autoRebirthEnabled,
		noLevelUpShakeEnabled = State.noLevelUpShakeEnabled,
		antiAfkEnabled = State.antiAfkEnabled,
		allowTeleportFallback = State.allowTeleportFallback,
		autoBenchPressEnabled = State.autoBenchPressEnabled,
		autoUpgradeBenchEnabled = State.autoUpgradeBenchEnabled,
		useOfficialAutoClick = State.useOfficialAutoClick,
		useOfficialAutoRoll = State.useOfficialAutoRoll,
		unlockBenchShiftEnabled = State.unlockBenchShiftEnabled,
		rollBuyMode = State.rollBuyMode,
		minBuyRarity = State.minBuyRarity,
		targetBalutName = State.targetBalutName,
		autoRollBuyEnabled = State.autoRollBuyEnabled,
		autoUpgradeRollEnabled = State.autoUpgradeRollEnabled,
		vendorBuyMode = State.vendorBuyMode,
		minVendorRarity = State.minVendorRarity,
		targetVendorBalutName = State.targetVendorBalutName,
		autoBuyVendorEnabled = State.autoBuyVendorEnabled,
		autoThrowEnabled = State.autoThrowEnabled,
		autoThrowAtNightEnabled = State.autoThrowAtNightEnabled,
		skipThrowEnabled = State.skipThrowEnabled,
		reserveBalutRarity = State.reserveBalutRarity,
		throwBestAtNightEnabled = State.throwBestAtNightEnabled,
		minDayThrowRarity = State.minDayThrowRarity,
		autoAreaPowerEnabled = State.autoAreaPowerEnabled,
		targetThrowArea = State.targetThrowArea,
		fallbackBenchWhenNoBalut = State.fallbackBenchWhenNoBalut,
		autoEquipBestPetsEnabled = State.autoEquipBestPetsEnabled,
		autoEquipInterval = State.autoEquipInterval,
		maxPetSellText = State.maxPetSellText,
		protectMutatedPets = State.protectMutatedPets,
		minPetKeepRarity = State.minPetKeepRarity,
		autoSellPetsEnabled = State.autoSellPetsEnabled,
		autoFusePetsEnabled = State.autoFusePetsEnabled,
		maxFuseRarity = State.maxFuseRarity,
	}
end

function Fn.applyConfigTable(cfg: { [string]: any })
	restoreExecutorIdentity()
	local function setCtrl(ctrl: any, val: any)
		if ctrl and typeof(ctrl.Set) == "function" then
			pcall(function()
				ctrl:Set(val)
			end)
		end
	end
	local function setDrop(drop: any, val: string)
		if drop and typeof(drop.Set) == "function" then
			pcall(function()
				drop:Set({ val })
			end)
		end
	end

	if typeof(cfg.autoLoadConfigEnabled) == "boolean" then
		State.autoLoadConfigEnabled = cfg.autoLoadConfigEnabled
		setCtrl(UI.controls.autoLoadConfigToggle, State.autoLoadConfigEnabled)
	end
	if typeof(cfg.fullAfkEnabled) == "boolean" then
		State.fullAfkEnabled = cfg.fullAfkEnabled
		State.afkPhase = if State.fullAfkEnabled then "Bench" else "Idle"
		setCtrl(UI.controls.fullAfkToggle, State.fullAfkEnabled)
	end
	if typeof(cfg.afkBenchSeconds) == "number" then
		State.afkBenchSeconds = cfg.afkBenchSeconds
		setCtrl(UI.controls.benchDurationSlider, State.afkBenchSeconds)
	end
	if typeof(cfg.afkRollSeconds) == "number" then
		State.afkRollSeconds = cfg.afkRollSeconds
		setCtrl(UI.controls.rollDurationSlider, State.afkRollSeconds)
	end
	if typeof(cfg.afkThrowSeconds) == "number" then
		State.afkThrowSeconds = cfg.afkThrowSeconds
		setCtrl(UI.controls.throwDurationSlider, State.afkThrowSeconds)
	end
	if typeof(cfg.autoClaimAfkRewardsEnabled) == "boolean" then
		State.autoClaimAfkRewardsEnabled = cfg.autoClaimAfkRewardsEnabled
		setCtrl(UI.controls.autoClaimAfkRewardsToggle, State.autoClaimAfkRewardsEnabled)
	end
	if typeof(cfg.autoLiveEventsEnabled) == "boolean" then
		State.autoLiveEventsEnabled = cfg.autoLiveEventsEnabled
		setCtrl(UI.controls.autoLiveEventsToggle, State.autoLiveEventsEnabled)
	end
	if typeof(cfg.autoSantaGiftsEnabled) == "boolean" then
		State.autoSantaGiftsEnabled = cfg.autoSantaGiftsEnabled
		setCtrl(UI.controls.autoSantaGiftsToggle, State.autoSantaGiftsEnabled)
	end
	if typeof(cfg.autoUlanCatchEnabled) == "boolean" then
		State.autoUlanCatchEnabled = cfg.autoUlanCatchEnabled
		setCtrl(UI.controls.autoUlanCatchToggle, State.autoUlanCatchEnabled)
	end
	if typeof(cfg.autoFreeGiftsEnabled) == "boolean" then
		State.autoFreeGiftsEnabled = cfg.autoFreeGiftsEnabled
		setCtrl(UI.controls.autoFreeGiftsToggle, State.autoFreeGiftsEnabled)
	end
	if typeof(cfg.autoDailyRewardsEnabled) == "boolean" then
		State.autoDailyRewardsEnabled = cfg.autoDailyRewardsEnabled
		setCtrl(UI.controls.autoDailyRewardsToggle, State.autoDailyRewardsEnabled)
	end
	if typeof(cfg.autoOfflineEarningsEnabled) == "boolean" then
		State.autoOfflineEarningsEnabled = cfg.autoOfflineEarningsEnabled
		setCtrl(UI.controls.autoOfflineEarningsToggle, State.autoOfflineEarningsEnabled)
	end
	if typeof(cfg.autoSimbangGabiEnabled) == "boolean" then
		State.autoSimbangGabiEnabled = cfg.autoSimbangGabiEnabled
		setCtrl(UI.controls.autoSimbangGabiToggle, State.autoSimbangGabiEnabled)
	end
	if typeof(cfg.autoIndexClaimEnabled) == "boolean" then
		State.autoIndexClaimEnabled = cfg.autoIndexClaimEnabled
		setCtrl(UI.controls.autoIndexClaimToggle, State.autoIndexClaimEnabled)
	end
	if typeof(cfg.autoLuckyThrowEnabled) == "boolean" then
		State.autoLuckyThrowEnabled = cfg.autoLuckyThrowEnabled
		setCtrl(UI.controls.autoLuckyThrowToggle, State.autoLuckyThrowEnabled)
	end
	if typeof(cfg.autoGroupRewardsEnabled) == "boolean" then
		State.autoGroupRewardsEnabled = cfg.autoGroupRewardsEnabled
		setCtrl(UI.controls.autoGroupRewardsToggle, State.autoGroupRewardsEnabled)
	end
	if typeof(cfg.autoRebirthEnabled) == "boolean" then
		State.autoRebirthEnabled = cfg.autoRebirthEnabled
		setCtrl(UI.controls.autoRebirthToggle, State.autoRebirthEnabled)
	end
	if typeof(cfg.noLevelUpShakeEnabled) == "boolean" then
		State.noLevelUpShakeEnabled = cfg.noLevelUpShakeEnabled
		setCtrl(UI.controls.noLevelUpShakeToggle, State.noLevelUpShakeEnabled)
	end
	if typeof(cfg.antiAfkEnabled) == "boolean" then
		State.antiAfkEnabled = cfg.antiAfkEnabled
		setCtrl(UI.controls.antiAfkToggle, State.antiAfkEnabled)
	end
	if typeof(cfg.allowTeleportFallback) == "boolean" then
		State.allowTeleportFallback = cfg.allowTeleportFallback
		setCtrl(UI.controls.allowTeleportFallbackToggle, State.allowTeleportFallback)
	end
	if typeof(cfg.autoBenchPressEnabled) == "boolean" then
		State.autoBenchPressEnabled = cfg.autoBenchPressEnabled
		setCtrl(UI.controls.autoBenchPressToggle, State.autoBenchPressEnabled)
	elseif typeof(cfg.autoClickEnabled) == "boolean" then
		State.autoBenchPressEnabled = cfg.autoClickEnabled
		setCtrl(UI.controls.autoBenchPressToggle, State.autoBenchPressEnabled)
	end
	if typeof(cfg.autoUpgradeBenchEnabled) == "boolean" then
		State.autoUpgradeBenchEnabled = cfg.autoUpgradeBenchEnabled
		setCtrl(UI.controls.autoUpgradeBenchToggle, State.autoUpgradeBenchEnabled)
	end
	if typeof(cfg.useOfficialAutoClick) == "boolean" then
		State.useOfficialAutoClick = cfg.useOfficialAutoClick
		setCtrl(UI.controls.useOfficialAutoClickToggle, State.useOfficialAutoClick)
	end
	if typeof(cfg.useOfficialAutoRoll) == "boolean" then
		State.useOfficialAutoRoll = cfg.useOfficialAutoRoll
		setCtrl(UI.controls.useOfficialAutoRollToggle, State.useOfficialAutoRoll)
	end
	if typeof(cfg.unlockBenchShiftEnabled) == "boolean" then
		State.unlockBenchShiftEnabled = cfg.unlockBenchShiftEnabled
		setCtrl(UI.controls.unlockBenchShiftToggle, State.unlockBenchShiftEnabled)
	end
	if typeof(cfg.rollBuyMode) == "string" then
		State.rollBuyMode = cfg.rollBuyMode
		setDrop(UI.dropdowns.rollBuyModeDropdown, State.rollBuyMode)
	end
	if typeof(cfg.minBuyRarity) == "string" then
		State.minBuyRarity = cfg.minBuyRarity
		setDrop(UI.dropdowns.minBuyRarityDropdown, State.minBuyRarity)
	end
	if typeof(cfg.targetBalutName) == "string" then
		State.targetBalutName = cfg.targetBalutName
		setDrop(UI.dropdowns.targetBalutDropdown, State.targetBalutName)
	end
	if typeof(cfg.autoRollBuyEnabled) == "boolean" then
		State.autoRollBuyEnabled = cfg.autoRollBuyEnabled
		State.pendingRollLabel = nil
		setCtrl(UI.controls.autoRollBuyToggle, State.autoRollBuyEnabled)
	end
	if typeof(cfg.autoUpgradeRollEnabled) == "boolean" then
		State.autoUpgradeRollEnabled = cfg.autoUpgradeRollEnabled
		setCtrl(UI.controls.autoUpgradeRollToggle, State.autoUpgradeRollEnabled)
	end
	if typeof(cfg.vendorBuyMode) == "string" then
		State.vendorBuyMode = cfg.vendorBuyMode
		setDrop(UI.dropdowns.vendorBuyModeDropdown, State.vendorBuyMode)
	end
	if typeof(cfg.minVendorRarity) == "string" then
		State.minVendorRarity = cfg.minVendorRarity
		setDrop(UI.dropdowns.minVendorRarityDropdown, State.minVendorRarity)
	end
	if typeof(cfg.targetVendorBalutName) == "string" then
		State.targetVendorBalutName = cfg.targetVendorBalutName
		setDrop(UI.dropdowns.targetVendorBalutDropdown, State.targetVendorBalutName)
	end
	if typeof(cfg.autoBuyVendorEnabled) == "boolean" then
		State.autoBuyVendorEnabled = cfg.autoBuyVendorEnabled
		if not State.autoBuyVendorEnabled then
			State.vendorBusy = false
		else
			Fn.resetVendorSession("toggle_" .. tostring(math.floor(os.clock())))
		end
		State.pendingVendorLabel = nil
		setCtrl(UI.controls.autoBuyVendorToggle, State.autoBuyVendorEnabled)
	end
	if typeof(cfg.autoThrowEnabled) == "boolean" then
		State.autoThrowEnabled = cfg.autoThrowEnabled
		State.pendingThrowLabel = nil
		setCtrl(UI.controls.autoThrowToggle, State.autoThrowEnabled)
	end
	if typeof(cfg.autoThrowAtNightEnabled) == "boolean" then
		State.autoThrowAtNightEnabled = cfg.autoThrowAtNightEnabled
		State.pendingThrowLabel = nil
		setCtrl(UI.controls.autoThrowAtNightToggle, State.autoThrowAtNightEnabled)
	end
	if typeof(cfg.skipThrowEnabled) == "boolean" then
		State.skipThrowEnabled = cfg.skipThrowEnabled
		setCtrl(UI.controls.skipThrowToggle, State.skipThrowEnabled)
		Fn.syncSkipSetting()
	end
	if typeof(cfg.reserveBalutRarity) == "string" then
		State.reserveBalutRarity = cfg.reserveBalutRarity
		setDrop(UI.dropdowns.reserveBalutRarityDropdown, State.reserveBalutRarity)
	end
	if typeof(cfg.throwBestAtNightEnabled) == "boolean" then
		State.throwBestAtNightEnabled = cfg.throwBestAtNightEnabled
		setCtrl(UI.controls.throwBestAtNightToggle, State.throwBestAtNightEnabled)
	end
	if typeof(cfg.minDayThrowRarity) == "string" then
		State.minDayThrowRarity = cfg.minDayThrowRarity
		setDrop(UI.dropdowns.minDayThrowRarityDropdown, State.minDayThrowRarity)
	end
	if typeof(cfg.autoAreaPowerEnabled) == "boolean" then
		State.autoAreaPowerEnabled = cfg.autoAreaPowerEnabled
		setCtrl(UI.controls.autoAreaPowerToggle, State.autoAreaPowerEnabled)
	end
	if typeof(cfg.targetThrowArea) == "string" then
		State.targetThrowArea = cfg.targetThrowArea
		setDrop(UI.dropdowns.targetThrowAreaDropdown, State.targetThrowArea)
		Fn.applyThrowPowerForArea()
	end
	if typeof(cfg.fallbackBenchWhenNoBalut) == "boolean" then
		State.fallbackBenchWhenNoBalut = cfg.fallbackBenchWhenNoBalut
		setCtrl(UI.controls.fallbackBenchToggle, State.fallbackBenchWhenNoBalut)
	end
	if typeof(cfg.autoEquipBestPetsEnabled) == "boolean" then
		State.autoEquipBestPetsEnabled = cfg.autoEquipBestPetsEnabled
		State.petsDirty = true
		setCtrl(UI.controls.autoEquipBestPetsToggle, State.autoEquipBestPetsEnabled)
	end
	if typeof(cfg.autoEquipInterval) == "number" then
		State.autoEquipInterval = cfg.autoEquipInterval
		setCtrl(UI.controls.autoEquipIntervalSlider, State.autoEquipInterval)
	end
	if typeof(cfg.maxPetSellText) == "string" then
		local parsed = Fn.parseSuffixNumber(cfg.maxPetSellText)
		local isPercent = string.match(cfg.maxPetSellText, "^%s*%d+%.?%d*%s*%%%s*$") ~= nil
		if parsed or isPercent then
			State.maxPetSellText = cfg.maxPetSellText
			if parsed then
				State.maxPetSellValue = parsed
			end
			setCtrl(UI.controls.maxPetSellInput, State.maxPetSellText)
		end
	elseif typeof(cfg.maxPetSellValue) == "number" then
		State.maxPetSellValue = cfg.maxPetSellValue
		State.maxPetSellText = Fn.shortNum(State.maxPetSellValue)
		setCtrl(UI.controls.maxPetSellInput, State.maxPetSellText)
	end
	if typeof(cfg.protectMutatedPets) == "boolean" then
		State.protectMutatedPets = cfg.protectMutatedPets
		setCtrl(UI.controls.protectMutatedToggle, State.protectMutatedPets)
	end
	if typeof(cfg.minPetKeepRarity) == "string" then
		State.minPetKeepRarity = cfg.minPetKeepRarity
		setDrop(UI.dropdowns.minPetKeepRarityDropdown, State.minPetKeepRarity)
	end
	if typeof(cfg.autoSellPetsEnabled) == "boolean" then
		State.autoSellPetsEnabled = cfg.autoSellPetsEnabled
		setCtrl(UI.controls.autoSellPetsToggle, State.autoSellPetsEnabled)
	end
	if typeof(cfg.autoFusePetsEnabled) == "boolean" then
		State.autoFusePetsEnabled = cfg.autoFusePetsEnabled
		setCtrl(UI.controls.autoFusePetsToggle, State.autoFusePetsEnabled)
	end
	if typeof(cfg.maxFuseRarity) == "string" then
		State.maxFuseRarity = cfg.maxFuseRarity
		setDrop(UI.dropdowns.maxFuseRarityDropdown, State.maxFuseRarity)
	end

	Fn.syncNoShakeEffects()
	Fn.enforceBenchShiftUnlock()
	Fn.syncSkipSetting()
	Fn.updateOverviewStatus()
	Fn.updateAfkStatus()
	Fn.updateBenchStatus()
	Fn.updateRollStatus()
	Fn.updateVendorStatus()
	Fn.updateThrowStatus()
	Fn.updatePetStatus()
end

function Fn.saveConfig(): boolean
	restoreExecutorIdentity()
	if typeof(writefile) ~= "function" then
		Status.config:Set("writefile not supported")
		return false
	end
	local ok, encoded = pcall(function()
		return HttpService:JSONEncode(Fn.buildConfigTable())
	end)
	if not ok or not encoded then
		Status.config:Set("Encode failed")
		return false
	end
	local wrote = pcall(writefile, CONFIG_FILE, encoded)
	if wrote then
		Status.config:Set("Saved to " .. CONFIG_FILE)
		notify("Config Saved", "Saved settings to " .. CONFIG_FILE, 2.5)
		return true
	end
	Status.config:Set("Save failed")
	return false
end

function Fn.loadConfig(silent: boolean?): boolean
	restoreExecutorIdentity()
	if typeof(readfile) ~= "function" then
		if not silent then
			Status.config:Set("readfile not supported")
		end
		return false
	end
	local exists = true
	if typeof(isfile) == "function" then
		local okExists, resExists = pcall(isfile, CONFIG_FILE)
		exists = okExists and resExists == true
	end
	if not exists then
		if not silent then
			Status.config:Set("No saved config found")
		end
		return false
	end
	local okRead, raw = pcall(readfile, CONFIG_FILE)
	if not okRead or typeof(raw) ~= "string" or raw == "" then
		if not silent then
			Status.config:Set("Read failed")
		end
		return false
	end
	local okDecode, decoded = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not okDecode or typeof(decoded) ~= "table" then
		if not silent then
			Status.config:Set("Invalid config JSON")
		end
		return false
	end
	Fn.applyConfigTable(decoded)
	Status.config:Set(if silent then "Auto-loaded " .. CONFIG_FILE else "Loaded " .. CONFIG_FILE)
	if not silent then
		notify("Config Loaded", "Loaded settings from " .. CONFIG_FILE, 2.5)
	end
	return true
end

function Fn.resolveClickBox(obj: GuiObject): GuiObject
	local current: GuiObject = obj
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

function Fn.fireGuiButton(obj: GuiObject)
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
					for _, conn in ipairs(getconnections(sig)) do
						if conn.Function then
							task.spawn(conn.Function)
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

function Fn.clickGuiTarget(target: GuiObject)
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

function Fn.pickBestBalutTool(): Tool?
	local character = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local bestTool: Tool? = nil
	local bestScore = -math.huge
	local bestRank = -1

	local isNight = Fn.isNightActive()
	local enforceRarityCap = (not isNight) or (not State.throwBestAtNightEnabled)
	local maxCapRank = if enforceRarityCap
		then Fn.getRarityRank(State.minDayThrowRarity)
		else nil
	local reserveRank = if State.reserveBalutRarity == "None (Throw All)"
		then nil
		else Fn.getRarityRank(State.reserveBalutRarity)

	for _, container in { character, backpack } do
		if container then
			for _, child in ipairs(container:GetChildren()) do
				if child:IsA("Tool") and child:GetAttribute("SeedTool") then
					local foodName = child:GetAttribute("FoodName")
					if typeof(foodName) == "string" then
						local rarity = Data.foodRarityMap[foodName] or "Common"
						local rank = Fn.getRarityRank(rarity)
						local passesCap = (not maxCapRank) or (rank <= maxCapRank)
						local passesReserve = (not reserveRank) or (rank < reserveRank)
						if passesCap and passesReserve then
							local score = Data.foodScoreMap[foodName] or (rank * 10000000)
							if score > bestScore or (score == bestScore and rank > bestRank) then
								bestScore = score
								bestRank = rank
								bestTool = child
							end
						end
					end
				end
			end
		end
	end
	return bestTool
end

function Fn.handleRevealChoicesUi()
	local now = os.clock()
	if now - Timers.revealClick < 0.35 then
		return
	end

	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then
		return
	end

	local throwGui = playerGui:FindFirstChild("ThrowGui")
	local choices = throwGui and throwGui:FindFirstChild("Choices")
	local choicesVisible = choices and choices:IsA("GuiObject") and choices.Visible
	local phase = if typeof(Mod.ThrowState) == "table" then Mod.ThrowState.Phase else nil
	-- Skip the whole UI walk unless a reveal is actually on screen.
	if not choicesVisible and phase ~= "Reveal" and phase ~= "Landing" then
		return
	end

	local wantThrowAgain = Fn.isThrowPhaseActive() and (Fn.pickBestBalutTool() ~= nil)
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
	Mod.RequestX2:FireServer()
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

function Fn.getThrowPad(): BasePart?
	if typeof(Mod.ThrowWorld) == "table" and typeof(Mod.ThrowWorld.GetPad) == "function" then
		local ok, pad = pcall(Mod.ThrowWorld.GetPad)
		if ok and pad and pad:IsA("BasePart") then
			return pad
		end
	end
	local functional = Workspace:FindFirstChild("Functional")
	local pad = functional and functional:FindFirstChild(Mod.ThrowConfig.PAD_NAME or "ThrowPad")
	if pad and pad:IsA("BasePart") then
		return pad
	end
	return nil
end

function Fn.getThrowLineDirection(pad: BasePart): Vector3
	if typeof(Mod.ThrowWorld) == "table" and typeof(Mod.ThrowWorld.LineDirection) == "function" then
		local ok, dir = pcall(Mod.ThrowWorld.LineDirection, pad)
		if ok and typeof(dir) == "Vector3" then
			return dir
		end
	end
	return pad.CFrame.LookVector
end

function Fn.getThrowPadRearmPoint(pad: BasePart): Vector3
	local dir = Fn.getThrowLineDirection(pad)
	local backOffset = (pad.Size.Z * 0.5) + 3.5
	return pad.Position - dir * backOffset
end

function Fn.isOnPad(pad: BasePart, pos: Vector3): boolean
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

local _vendorCache: { part: BasePart?, prompt: ProximityPrompt?, at: number } = { part = nil, prompt = nil, at = 0 }
function Fn.findVendorRoot(): (BasePart?, ProximityPrompt?)
	if _vendorCache.part and _vendorCache.prompt and (os.clock() - _vendorCache.at) < 15 then
		if _vendorCache.part.Parent and _vendorCache.prompt.Parent then
			return _vendorCache.part, _vendorCache.prompt
		end
	end
	local promptName = Mod.NightMarketConfig.PROMPT_NAME or "VendorPrompt"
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

local function findStationTargetUncached(kind: "fuse" | "sell"): (BasePart?, ProximityPrompt?)
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local rootPos = if root then root.Position else Vector3.zero

	if kind == "sell" then
		local hitboxTag = (typeof(Mod.Tags) == "table" and Mod.Tags.SellAnimalsHitbox) or "SellAnimalsHitbox"
		local promptTag = (typeof(Mod.Tags) == "table" and Mod.Tags.SellAnimalsPrompt) or "SellAnimalsPrompt"

		local closestHitbox: BasePart? = nil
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

		local closestPrompt: ProximityPrompt? = nil
		local closestPromptPart: BasePart? = nil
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

	local bestPart: BasePart? = nil
	local bestPrompt: ProximityPrompt? = nil
	local bestScore = -1

	local function matchesKind(text: string): number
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

-- Station discovery walks the whole map for ProximityPrompts; memoise it so the
-- pet loops don't repeat that scan every couple of seconds.
function Fn.findStationTarget(kind: "fuse" | "sell"): (BasePart?, ProximityPrompt?)
	local rec = cacheGet("station:" .. kind, 4.0, function()
		local part, prompt = findStationTargetUncached(kind)
		return { part = part, prompt = prompt }
	end)
	return rec.part, rec.prompt
end

function Fn.callRemoteDef(def: any, ...): (boolean, any)
	if not def or typeof(def.Name) ~= "string" then
		return false, nil
	end
	local rf = NetFolder:FindFirstChild("RF/" .. def.Name)
	if rf and rf:IsA("RemoteFunction") then
		return pcall(rf.InvokeServer, rf, ...)
	end
	local re = NetFolder:FindFirstChild("RE/" .. def.Name)
	if re and re:IsA("RemoteEvent") then
		local args = { ... }
		local ok = pcall(function()
			re:FireServer(table.unpack(args))
		end)
		return ok, nil
	end
	local args = { ... }
	return pcall(function()
		return Mod.NetModule:Invoke(def.Name, table.unpack(args))
	end)
end

function Fn.invokeRemoteByName(remoteName: string, ...): (boolean, any)
	local args = { ... }
	local okMod, resMod = pcall(function()
		return Mod.NetModule:Invoke(remoteName, table.unpack(args))
	end)
	if okMod then
		return true, resMod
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

local _remoteCache: { [string]: { names: { string }, at: number } } = {}
function Fn.findCandidateRemotes(kind: "fuse" | "sell"): { string }
	local cached = _remoteCache[kind]
	if cached and (os.clock() - cached.at) < 45 and #cached.names > 0 then
		return cached.names
	end
	local candidates: { string } = {}
	local seen: { [string]: boolean } = {}

	local function addName(name: any)
		if typeof(name) == "string" and name ~= "" and not seen[name] then
			if NetFolder:FindFirstChild("RF/" .. name) or NetFolder:FindFirstChild("RE/" .. name) then
				seen[name] = true
				table.insert(candidates, name)
			end
		end
	end

	if kind == "fuse" then
		local fuseCfg = Mod.RemoteConfig.Fuse
		if typeof(fuseCfg) == "table" and typeof(fuseCfg.FusePets) == "table" then
			addName(fuseCfg.FusePets.Name)
		end
	else
		local invCfg = Mod.RemoteConfig.Inventory
		if typeof(invCfg) == "table" and typeof(invCfg.SellSelected) == "table" then
			addName(invCfg.SellSelected.Name)
		end
		local animCfg = Mod.RemoteConfig.Animals
		if typeof(animCfg) == "table" then
			for _, key in ipairs({ "SellSelected", "SellAnimals", "SellAnimal", "SellPets", "SellPet", "Sell" }) do
				if typeof(animCfg[key]) == "table" then
					addName(animCfg[key].Name)
				end
			end
		end
	end

	local function walkRemoteConfig(tbl: any, depth: number)
		if typeof(tbl) ~= "table" or depth > 5 then
			return
		end
		for k, v in pairs(tbl) do
			local lk = string.lower(tostring(k))
			if typeof(v) == "table" then
				if typeof(v.Name) == "string" then
					local ln = string.lower(v.Name)
					if kind == "fuse" then
						if lk:find("fuse") or lk:find("combine") or lk:find("merge") or lk:find("craft") or lk:find("evolv")
							or ln:find("fuse") or ln:find("combine") or ln:find("merge") or ln:find("craft") or ln:find("evolv") then
							addName(v.Name)
						end
					else
						if (lk:find("sell") or ln:find("sell")) and not lk:find("food") and not lk:find("balut") and not ln:find("food") and not ln:find("balut") then
							addName(v.Name)
						end
					end
				end
				walkRemoteConfig(v, depth + 1)
			elseif typeof(v) == "string" then
				local lv = string.lower(v)
				if kind == "fuse" then
					if lk:find("fuse") or lv:find("fuse") or lk:find("combine") or lv:find("combine") then
						addName(v)
					end
				else
					if (lk:find("sell") or lv:find("sell")) and not lk:find("food") and not lv:find("food") and not lk:find("balut") and not lv:find("balut") then
						addName(v)
					end
				end
			end
		end
	end

	walkRemoteConfig(Mod.RemoteConfig, 1)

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

function Fn.countRemainingPetIds(ids: { string }): number
	local lookup: { [string]: boolean } = {}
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

function Fn.tryApproachPetStation(kind: "fuse" | "sell"): boolean
	if Fn.isThrowPhaseActive() or Fn.isLiveEventOverrideActive() then
		return false
	end
	local stationPart = Fn.findStationTarget(kind)
	if not stationPart then
		return false
	end
	local character = LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (humanoid and root and humanoid.Health > 0) then
		return false
	end

	local requiredRange = if kind == "fuse" then Data.FUSE_STATION_RANGE else Data.SELL_STATION_RANGE
	-- The server accepts a sell batch anywhere inside SellConfig.MAX_SELL_DISTANCE
	-- (verified: works at 25 studs, refused at 35). Standing exactly at the booth is
	-- unnecessary, but we must be inside the limit before invoking or it is refused.
	local sendRange = if kind == "sell"
		then math.max(requiredRange, (Data.SELL_MAX_DISTANCE or 30) - 3)
		else requiredRange
	local function distance(): number?
		character = LocalPlayer.Character
		humanoid = character and character:FindFirstChildOfClass("Humanoid")
		root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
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

	if OnPullUpBar.Value then
		Mod.StopTraining:FireServer()
		task.wait(0.45)
	end

	-- Legit PathfindingService walk across the map (no forced teleporting).
	local startDist = d or 160
	local walkBudget = math.clamp(startDist / 10 + 12, 16, 45)
	local labelPrefix = if kind == "fuse" then "Walking to Fuse station" else "Walking to Sell booth"

	Fn.walkToPositionBlocking(
		stationPart.Position,
		requiredRange,
		walkBudget,
		function()
			return Fn.isThrowPhaseActive() or Fn.isLiveEventOverrideActive()
		end,
		function(remDist: number)
			Fn.updatePetStatus(string.format("%s (%d studs)...", labelPrefix, math.floor(remDist)))
		end
	)

	d = distance()
	if d ~= nil and d > sendRange and root and State.allowTeleportFallback then
		Fn.updatePetStatus(if kind == "fuse" then "Teleport fallback to Fuse..." else "Teleport fallback to Sell...")
		local spot = stationPart.Position + Vector3.new(0, 3, 4)
		pcall(function()
			root.CFrame = CFrame.new(spot)
		end)
		task.wait(0.7)
		d = distance()
	end

	State.petStationBusy = false
	return d ~= nil and d <= sendRange
end

function Fn.executePetBatchAction(
	kind: "fuse" | "sell",
	batch: { string },
	allowSingleFallback: boolean
): (boolean, number)
	if #batch == 0 then
		return false, 0
	end

	local cacheKey = if kind == "fuse" then "resolvedFuseMethod" else "resolvedSellMethod"
	local cached = (State :: any)[cacheKey]

	local function buildSetMap(ids: { string }): { [string]: boolean }
		local map: { [string]: boolean } = {}
		for _, id in ipairs(ids) do
			map[id] = true
		end
		return map
	end

	local function trySend(remoteName: string, mode: string, targetIds: { string }): (boolean, number)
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
		(State :: any)[cacheKey] = nil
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
					(State :: any)[cacheKey] = {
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

function Fn.fireEquipBestPets(force: boolean?)
	if not force and not State.petsDirty then
		return
	end
	local animalsCfg = Mod.RemoteConfig.Animals
	local equipBestDef = animalsCfg and animalsCfg.EquipBestAnimals
	if equipBestDef and equipBestDef.Name then
		local ok = pcall(function()
			Mod.NetModule:RemoteEvent(equipBestDef.Name):FireServer()
		end)
		if ok then
			State.petsDirty = false
		end
	end
end

function Fn.autoFuseDuplicatePets()
	local pets = Fn.collectPlayerPets()
	if #pets < Data.FUSE_REQUIRED_COUNT then
		Fn.updatePetStatus(string.format("Fuse: %d/%d pets in bag", #pets, Data.FUSE_REQUIRED_COUNT))
		return
	end

	local maxRank = Fn.getRarityRank(State.maxFuseRarity)
	local groups: { [string]: { name: string, ids: { string } } } = {}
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
		Fn.updatePetStatus("Fuse: waiting to reach the station...")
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
				local remList = Fn.findCandidateRemotes("fuse")
				Fn.updatePetStatus(string.format("Fuse failed (%s)", table.concat(remList, ",")))
				return
			end
		end
	end

	if fusedAny and State.autoEquipBestPetsEnabled then
		Fn.fireEquipBestPets(true)
	end
end

function Fn.getPetIncomePerSec(pet: any): number
	local seconds = math.max(1, (typeof(Mod.SellConfig) == "table" and Mod.SellConfig.PET_SECONDS_OF_INCOME) or 60)
	return (pet.sellValue or 0) / seconds
end

-- The money input also accepts a percentage ("5%"), which means "sell pets
-- earning less than 5% of your best pet's income". That is scale-free (a fixed
-- $/s number cannot work both at 50/s and at 5Sp/s) and stable: as weak pets are
-- sold the best pet stays, so the rule stops instead of draining the whole bag.
function Fn.getSellPercent(): number?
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

function Fn.sellLowValuePets()
	local pets = Fn.collectPlayerPets()
	if #pets == 0 then
		Fn.updatePetStatus("Sell: 0 pets in bag")
		return
	end

	local keepRank = if State.minPetKeepRarity == "None (Sell All Below $)"
		then nil
		else Fn.getRarityRank(State.minPetKeepRarity)

	local fuseReservedIds: { [string]: boolean } = {}
	if State.autoFusePetsEnabled then
		local maxFuseRank = Fn.getRarityRank(State.maxFuseRarity)
		local fuseGroups: { [string]: { string } } = {}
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

	local candidates: { any } = {}
	local skippedEquipped, skippedFavorite, skippedFuse, skippedMutated, skippedRarity = 0, 0, 0, 0, 0
	local cheapestIncome: number? = nil

	for _, pet in ipairs(pets) do
		if pet.equipped then
			skippedEquipped += 1
		elseif pet.favorite then
			skippedFavorite += 1
		elseif fuseReservedIds[pet.id] then
			skippedFuse += 1
		elseif State.protectMutatedPets and pet.mutation ~= "" then
			skippedMutated += 1
		elseif keepRank and pet.rarityRank >= keepRank then
			skippedRarity += 1
		else
			local income = Fn.getPetIncomePerSec(pet)
			if cheapestIncome == nil or income < cheapestIncome then
				cheapestIncome = income
			end
			table.insert(candidates, pet)
		end
	end

	local idsToSell: { string } = {}
	local percent = Fn.getSellPercent()
	local overThreshold = 0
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
			else
				overThreshold += 1
			end
		end
	else
		for _, pet in ipairs(candidates) do
			if Fn.getPetIncomePerSec(pet) <= State.maxPetSellValue then
				table.insert(idsToSell, pet.id)
			else
				overThreshold += 1
			end
		end
	end

	if #idsToSell == 0 then
		local rule = if percent
			then string.format("<= %s%% of best", Fn.shortNum(percent))
			else string.format("<= $%s/s", Fn.shortNum(State.maxPetSellValue))
		Fn.updatePetStatus(string.format(
			"Sell: 0/%d (%s) | skip eq %d / fav %d / fuse %d / mut %d / rarity %d / over %d | cheapest %s",
			#pets, rule,
			skippedEquipped, skippedFavorite, skippedFuse, skippedMutated, skippedRarity, overThreshold,
			if cheapestIncome then "$" .. Fn.shortNum(cheapestIncome) .. "/s" else "-"
		))
		return
	end

	if not Fn.tryApproachPetStation("sell") then
		Fn.updatePetStatus("Sell: waiting to reach the booth...")
		return
	end

	-- Prefer the real game remote: Inventory.SellSelected with an array of AnimalIds
	local sellRemoteName = "SellSelected"
	local invCfg = Mod.RemoteConfig and Mod.RemoteConfig.Inventory
	if typeof(invCfg) == "table" and typeof(invCfg.SellSelected) == "table" and typeof(invCfg.SellSelected.Name) == "string" then
		sellRemoteName = invCfg.SellSelected.Name
	end

	for i = 1, #idsToSell, Data.SELL_BATCH_SIZE do
		if not isAlive() or not State.autoSellPetsEnabled then
			break
		end
		local batch = table.move(idsToSell, i, math.min(i + Data.SELL_BATCH_SIZE - 1, #idsToSell), 1, {})
		local before = Fn.countRemainingPetIds(batch)

		-- Try primary method first (array of ids)
		local ok, res = Fn.invokeRemoteByName(sellRemoteName, table.clone(batch))
		task.wait(0.25)
		local after = Fn.countRemainingPetIds(batch)
		local soldCount = before - after

		if soldCount <= 0 then
			-- Fallback to generic discovery
			ok, soldCount = Fn.executePetBatchAction("sell", batch, true)
		end

		if soldCount and soldCount > 0 then
			Counts.soldPets += soldCount
			State.petsDirty = true
			Fn.updatePetStatus(string.format("Sold %d pet(s)! (threshold $%s/s)", soldCount, Fn.shortNum(State.maxPetSellValue)))
			task.wait(0.2)
		else
			Fn.updatePetStatus(string.format("Sell failed — check station / threshold ($%s/s)", Fn.shortNum(State.maxPetSellValue)))
			break
		end
	end
end

function Fn.hookBackpackDirty()
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	if backpack then
		trackConnection(backpack.ChildAdded, function(child)
			if child:IsA("Tool") and not child:GetAttribute("SeedTool") then
				State.petsDirty = true
			end
		end)
	end
end

-- ============================================================================
-- 15. GAME-MODULE HOOKS (throw / skip / shake)
-- These run on the game's own threads: never touch Rayfield UI from inside them,
-- only set State/Timers and let the loops repaint.
-- ============================================================================
-- Pure hooks: never touch Rayfield UI from inside game-thread hooks
do
	Mod.origWaitForPress = Mod.ThrowInput.WaitForPress
	Mod.ThrowInput.WaitForPress = function(...)
		local skipNow = Fn.isSkipActive()
		if isAlive() and Fn.isThrowPhaseActive() and Mod.ThrowState.Phase == "Aiming" then
			-- Small human-like jitter while still near-instant
			task.wait(if skipNow then (0.03 + math.random() * 0.04) else 0.12)
			Counts.throw += 1
			State.pendingThrowLabel = "Perfect Throw!"
			return true
		end
		if isAlive() and skipNow and (Mod.ThrowState.Phase == "Reveal" or Mod.ThrowState.Phase == "Landing") then
			task.wait(0.03 + math.random() * 0.03)
			State.pendingThrowLabel = "Skipped reveal / anim"
			return true
		end
		return Mod.origWaitForPress(...)
	end

	Mod.SkipSetting.Pressed = function()
		if isAlive() and Fn.isSkipActive() then
			return true
		end
		return Mod.origSkipPressed()
	end

	Mod.SkipSetting.Scale = function()
		if isAlive() and Fn.isSkipActive() then
			return 100
		end
		return Mod.origSkipScale()
	end

	Mod.origSectionAt = Mod.ThrowTimingBar.SectionAt
	Mod.ThrowTimingBar.SectionAt = function(progress: number)
		if isAlive() and Fn.isThrowPhaseActive() then
			return Data.PERFECT_SECTION
		end
		return Mod.origSectionAt(progress)
	end

	Mod.origRevealWait = Mod.ThrowRevealChoices.Wait
	Mod.ThrowRevealChoices.Wait = function(canThrowAgain: boolean)
		if isAlive() and Fn.isThrowPhaseActive() then
			task.wait(if Fn.isSkipActive() then 0.03 else 0.25)
			if Fn.pickBestBalutTool() ~= nil then
				State.pendingThrowLabel = "Throwing Again..."
				return "again"
			end
			State.pendingThrowLabel = "Out of balut"
			return "back"
		end
		return Mod.origRevealWait(canThrowAgain)
	end

	Mod.origNextFood = Mod.ThrowRevealChoices.NextFood
	Mod.ThrowRevealChoices.NextFood = function(currentFoodName: string)
		if isAlive() and Fn.isThrowPhaseActive() then
			local bestTool = Fn.pickBestBalutTool()
			if bestTool then
				local foodName = bestTool:GetAttribute("FoodName")
				if typeof(foodName) == "string" then
					return foodName
				end
			end
		end
		return Mod.origNextFood(currentFoodName)
	end

	if typeof(Mod.ThrowLuckCounter) == "table" and typeof(Mod.ThrowLuckCounter.Land) == "function" then
		Mod.origLuckLand = Mod.ThrowLuckCounter.Land
		Mod.ThrowLuckCounter.Land = function(luckMult: number, isRecord: boolean?, ...)
			if isAlive() and typeof(luckMult) == "number" then
				State.lastLandedLuck = luckMult
				State.lastLandedRecord = (isRecord == true)
			end
			return Mod.origLuckLand(luckMult, isRecord, ...)
		end
	end
end

-- ============================================================================
-- 16. CLEANUP / UNLOAD
-- ============================================================================
local function cleanup()
	restoreExecutorIdentity()
	State.running = false
	State.vendorBusy = false
	State.petStationBusy = false
	State.rearmingThrowPad = false
	State.fullAfkEnabled = false
	State.autoBenchPressEnabled = false
	State.autoUpgradeBenchEnabled = false
	State.unlockBenchShiftEnabled = false
	State.autoThrowEnabled = false
	State.autoThrowAtNightEnabled = false
	State.throwBestAtNightEnabled = true
	State.minDayThrowRarity = "Common"
	State.autoBuyVendorEnabled = false
	State.autoRollBuyEnabled = false
	State.autoUpgradeRollEnabled = false
	State.skipThrowEnabled = false
	State.autoClaimAfkRewardsEnabled = false
	State.autoLiveEventsEnabled = false
	State.autoSantaGiftsEnabled = false
	State.autoUlanCatchEnabled = false
	State.autoFreeGiftsEnabled = false
	State.autoDailyRewardsEnabled = false
	State.autoOfflineEarningsEnabled = false
	State.autoSimbangGabiEnabled = false
	State.autoIndexClaimEnabled = false
	State.autoLuckyThrowEnabled = false
	State.autoGroupRewardsEnabled = false
	State.autoRebirthEnabled = false
	State.noLevelUpShakeEnabled = false
	State.autoEquipBestPetsEnabled = false
	State.autoSellPetsEnabled = false
	State.autoFusePetsEnabled = false
	State.benchUpgradePhase = nil
	State.pendingRollLabel = nil
	State.pendingVendorLabel = nil
	State.pendingEventLabel = nil
	State.appliedSkipActive = false

	Fn.clearNav()
	Fn.syncNoShakeEffects()
	Fn.syncThrowSkipTimers(false)
	if typeof(Mod.ThrowPowerChoice) == "table" and typeof(Mod.ThrowPowerChoice.Set) == "function" then
		pcall(function()
			Mod.ThrowPowerChoice.Set(nil)
		end)
	end
	Mod.ThrowInput.WaitForPress = Mod.origWaitForPress
	Mod.ThrowTimingBar.SectionAt = Mod.origSectionAt
	Mod.ThrowRevealChoices.Wait = Mod.origRevealWait
	Mod.ThrowRevealChoices.NextFood = Mod.origNextFood
	if Mod.origLuckLand and typeof(Mod.ThrowLuckCounter) == "table" then
		Mod.ThrowLuckCounter.Land = Mod.origLuckLand
	end
	Mod.SkipSetting.Pressed = Mod.origSkipPressed
	Mod.SkipSetting.Scale = Mod.origSkipScale
	pcall(function()
		Mod.SkipSetting.SetEnabled(State.savedSkipSetting == true)
	end)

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

-- ============================================================================
-- 17. UI CONSTRUCTION
-- ============================================================================
-- Build clean, streamlined UI controls
do
	restoreExecutorIdentity()

	-- TAB 1: AFK & OVERVIEW
	Tabs.afk:CreateSection("Full AFK Cycle (Bench -> Roll -> Throw)")

	UI.controls.fullAfkToggle = Tabs.afk:CreateToggle({
		Name = "Full AFK Loop (Bench → Roll → Throw)",
		CurrentValue = false,
		Flag = "FullAfkLoop",
		Callback = function(enabled: boolean)
			State.fullAfkEnabled = enabled
			State.afkPhase = if enabled then "Bench" else "Idle"
			Fn.updateOverviewStatus()
			Fn.updateAfkStatus()
			Fn.updateBenchStatus()
			Fn.updateRollStatus()
			Fn.updateThrowStatus()
			if enabled then
				notify("Full AFK", "Bench → Roll → Throw cycle started", 2)
			end
		end,
	})

	UI.controls.benchDurationSlider = Tabs.afk:CreateSlider({
		Name = "Bench Phase Duration",
		Range = { 10, 600 },
		Increment = 5,
		Suffix = "s",
		CurrentValue = 60,
		Flag = "AfkBenchDuration",
		Callback = function(val: number)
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
		Callback = function(val: number)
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
		Callback = function(val: number)
			State.afkThrowSeconds = val
		end,
	})

	Tabs.afk:CreateSection("Rewards, Live Events & Utility")

	UI.controls.autoClaimAfkRewardsToggle = Tabs.afk:CreateToggle({
		Name = "Auto Claim & Reset AFK Rewards",
		CurrentValue = false,
		Flag = "AutoClaimAfkRewards",
		Callback = function(enabled: boolean)
			State.autoClaimAfkRewardsEnabled = enabled
			Fn.updateAfkStatus()
		end,
	})

	-- (Live events / rebirth / QoL moved to Extra tab)

	Tabs.extra:CreateSection("Holiday / Update Events")

	UI.controls.autoSantaGiftsToggle = Tabs.extra:CreateToggle({
		Name = "Auto Collect Santa Presents",
		CurrentValue = false,
		Flag = "AutoSantaGifts",
		Callback = function(enabled: boolean)
			State.autoSantaGiftsEnabled = enabled
		end,
	})

	UI.controls.autoUlanCatchToggle = Tabs.extra:CreateToggle({
		Name = "Auto Catch Balut Rain (Ulan)",
		CurrentValue = false,
		Flag = "AutoUlanCatch",
		Callback = function(enabled: boolean)
			State.autoUlanCatchEnabled = enabled
		end,
	})

	UI.controls.autoFreeGiftsToggle = Tabs.extra:CreateToggle({
		Name = "Auto Spin Free Gifts (when ready)",
		CurrentValue = false,
		Flag = "AutoFreeGifts",
		Callback = function(enabled: boolean)
			State.autoFreeGiftsEnabled = enabled
		end,
	})

	UI.controls.autoDailyRewardsToggle = Tabs.extra:CreateToggle({
		Name = "Auto Claim Daily Rewards",
		CurrentValue = false,
		Flag = "AutoDailyRewards",
		Callback = function(enabled: boolean)
			State.autoDailyRewardsEnabled = enabled
		end,
	})

	UI.controls.autoOfflineEarningsToggle = Tabs.extra:CreateToggle({
		Name = "Auto Claim Offline Earnings",
		CurrentValue = false,
		Flag = "AutoOfflineEarnings",
		Callback = function(enabled: boolean)
			State.autoOfflineEarningsEnabled = enabled
		end,
	})

	UI.controls.autoSimbangGabiToggle = Tabs.extra:CreateToggle({
		Name = "Auto Claim Simbang Gabi (Pasko)",
		CurrentValue = false,
		Flag = "AutoSimbangGabi",
		Callback = function(enabled: boolean)
			State.autoSimbangGabiEnabled = enabled
		end,
	})

	Tabs.extra:CreateSection("Index · Lucky Throw · Group")

	UI.controls.autoIndexClaimToggle = Tabs.extra:CreateToggle({
		Name = "Auto Claim Animal Index Rewards",
		CurrentValue = false,
		Flag = "AutoIndexClaim",
		Callback = function(enabled: boolean)
			State.autoIndexClaimEnabled = enabled
		end,
	})

	UI.controls.autoLuckyThrowToggle = Tabs.extra:CreateToggle({
		Name = "Keep Lucky Throw ON (if you have charges)",
		CurrentValue = false,
		Flag = "AutoLuckyThrow",
		Callback = function(enabled: boolean)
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
		Callback = function(enabled: boolean)
			State.autoGroupRewardsEnabled = enabled
		end,
	})

	Tabs.extra:CreateSection("Codes (QoL)")

	UI.controls.codeInput = Tabs.extra:CreateInput({
		Name = "Redeem Code",
		PlaceholderText = "ENTER CODE",
		RemoveTextAfterFocusLost = false,
		Callback = function(text: string)
			local code = string.gsub(text or "", "^%s*(.-)%s*$", "%1")
			if code == "" then
				return
			end
			local ok = Fn.redeemCode(code)
			notify("Code", if ok then ("Redeemed: " .. code) else ("Failed: " .. code), 3)
		end,
	})

	Tabs.extra:CreateSection("Live Events & Progression")

	UI.controls.autoLiveEventsToggle = Tabs.extra:CreateToggle({
		Name = "Auto Farm Live Events (UFO & Disco)",
		CurrentValue = false,
		Flag = "AutoLiveEvents",
		Callback = function(enabled: boolean)
			State.autoLiveEventsEnabled = enabled
			State.pendingEventLabel = nil
			Fn.updateOverviewStatus()
			Fn.updateAfkStatus()
			Fn.updateBenchStatus()
			Fn.updateRollStatus()
			Fn.updateThrowStatus()
		end,
	})

	UI.controls.autoRebirthToggle = Tabs.extra:CreateToggle({
		Name = "Auto Rebirth",
		CurrentValue = false,
		Flag = "AutoRebirth",
		Callback = function(enabled: boolean)
			State.autoRebirthEnabled = enabled
			Fn.updateAfkStatus()
		end,
	})

	Tabs.extra:CreateSection("QoL & Safety")

	UI.controls.noLevelUpShakeToggle = Tabs.extra:CreateToggle({
		Name = "Disable Level-Up & Throw Shake",
		CurrentValue = true,
		Flag = "NoLevelUpShake",
		Callback = function(enabled: boolean)
			State.noLevelUpShakeEnabled = enabled
			Fn.syncNoShakeEffects()
		end,
	})

	UI.controls.antiAfkToggle = Tabs.extra:CreateToggle({
		Name = "Anti-AFK (Prevent Idle Kick)",
		CurrentValue = true,
		Flag = "AntiAfk",
		Callback = function(enabled: boolean)
			State.antiAfkEnabled = enabled
			Fn.updateAfkStatus()
		end,
	})

	UI.controls.allowTeleportFallbackToggle = Tabs.extra:CreateToggle({
		Name = "Allow Teleport Fallback if Stuck (OFF = Always Walk)",
		CurrentValue = false,
		Flag = "AllowTeleportFallback",
		Callback = function(enabled: boolean)
			State.allowTeleportFallback = enabled
		end,
	})

	Tabs.extra:CreateSection("Live Game Data")

	Tabs.extra:CreateParagraph({
		Title = "Dynamic Configs",
		Content = "Rarities & balut lists are loaded from the game at runtime (FoodConfig / AnimalsConfig / MutationsConfig). After a game update, re-execute the loadstring — no hardcoded lists.",
	})

	Tabs.extra:CreateButton({
		Name = "Print Loaded Rarities / Balut Counts",
		Callback = function()
			local rarities = table.concat(Data.RARITY_ORDER, ", ")
			notify("Live Data", string.format("%d rarities | %d baluts | %d vendor items", #Data.RARITY_ORDER, #Data.buyableBalutNames, #Data.vendorBalutNames), 4)
			print("[BalutHub] Rarities:", rarities)
			print("[BalutHub] Baluts:", table.concat(Data.buyableBalutNames, ", "))
		end,
	})

	Tabs.extra:CreateButton({
		Name = "Unload Balut Hub",
		Callback = cleanup,
	})

	-- TAB 2: BENCH
	Tabs.bench:CreateSection("Bench Automation & QoL")

	UI.controls.autoBenchPressToggle = Tabs.bench:CreateToggle({
		Name = "Auto Bench Press + Auto 2x",
		CurrentValue = false,
		Flag = "AutoBenchPress",
		Callback = function(enabled: boolean)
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
		Callback = function(enabled: boolean)
			State.autoUpgradeBenchEnabled = enabled
			Fn.updateBenchStatus()
		end,
	})


	UI.controls.unlockBenchShiftToggle = Tabs.bench:CreateToggle({
		Name = "Unlock Shift-Lock on Bench",
		CurrentValue = true,
		Flag = "UnlockBenchShift",
		Callback = function(enabled: boolean)
			State.unlockBenchShiftEnabled = enabled
			if enabled then
				Fn.enforceBenchShiftUnlock()
			end
		end,
	})

	-- TAB 3: ROLL & NIGHT VENDOR
	Tabs.roll:CreateSection("Balut Roll Station")

	UI.dropdowns.rollBuyModeDropdown = Tabs.roll:CreateDropdown({
		Name = "Buy Filter Mode",
		Options = { "Minimum Rarity", "Specific Balut", "All Affordable" },
		CurrentOption = { "Minimum Rarity" },
		MultipleOptions = false,
		Flag = "RollBuyMode",
		Callback = function(opt: any)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.rollBuyMode = selected
			end
		end,
	})

	UI.dropdowns.minBuyRarityDropdown = Tabs.roll:CreateDropdown({
		Name = "Minimum Rarity to Buy",
		Options = Data.RARITY_ORDER,
		CurrentOption = { "Rare" },
		MultipleOptions = false,
		Flag = "MinBuyRarity",
		Callback = function(opt: any)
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
		Callback = function(opt: any)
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
		Callback = function(enabled: boolean)
			State.autoRollBuyEnabled = enabled
			State.pendingRollLabel = nil
			if not enabled then
				pcall(Fn.stopOfficialAutoRoll)
			end
			Fn.updateOverviewStatus()
			Fn.updateRollStatus()
			Fn.updateBenchStatus()
		end,
	})

	UI.controls.useOfficialAutoRollToggle = Tabs.roll:CreateToggle({
		Name = "Official AutoRoll (gamepass only — keep OFF)",
		CurrentValue = false,
		Flag = "UseOfficialAutoRoll",
		Callback = function(enabled: boolean)
			State.useOfficialAutoRoll = enabled
			if not enabled then
				pcall(Fn.stopOfficialAutoRoll)
			end
		end,
	})

	UI.controls.autoUpgradeRollToggle = Tabs.roll:CreateToggle({
		Name = "Auto Upgrade Roll Stats",
		CurrentValue = false,
		Flag = "AutoUpgradeRoll",
		Callback = function(enabled: boolean)
			State.autoUpgradeRollEnabled = enabled
			Fn.updateRollStatus()
		end,
	})

	Tabs.roll:CreateSection("Night Vendor (One-Time Cash Buy)")

	UI.dropdowns.vendorBuyModeDropdown = Tabs.roll:CreateDropdown({
		Name = "Night Vendor Buy Mode",
		Options = { "All Affordable", "Minimum Rarity", "Specific Balut" },
		CurrentOption = { "All Affordable" },
		MultipleOptions = false,
		Flag = "VendorBuyMode",
		Callback = function(opt: any)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.vendorBuyMode = selected
			end
		end,
	})

	UI.dropdowns.minVendorRarityDropdown = Tabs.roll:CreateDropdown({
		Name = "Night Vendor Minimum Rarity",
		Options = Data.RARITY_ORDER,
		CurrentOption = { "Rare" },
		MultipleOptions = false,
		Flag = "MinVendorRarity",
		Callback = function(opt: any)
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
		Callback = function(opt: any)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.targetVendorBalutName = selected
			end
		end,
	})

	UI.controls.autoBuyVendorToggle = Tabs.roll:CreateToggle({
		Name = "Auto Buy Night Vendor (Once Per Stock)",
		CurrentValue = false,
		Flag = "AutoBuyVendor",
		Callback = function(enabled: boolean)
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
		Callback = function(enabled: boolean)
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
		Name = "Skip Throw Animations / Reveal",
		CurrentValue = false,
		Flag = "SkipThrow",
		Callback = function(enabled: boolean)
			State.skipThrowEnabled = enabled
			Fn.syncSkipSetting()
			Fn.updateThrowStatus()
			if enabled then
				notify("Skip Throw", "Animations & reveal skip ON", 2)
			end
		end,
	})

	UI.controls.autoThrowAtNightToggle = Tabs.throw:CreateToggle({
		Name = "Auto Throw at Night (After Vendor)",
		CurrentValue = false,
		Flag = "AutoThrowAtNight",
		Callback = function(enabled: boolean)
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

	Tabs.throw:CreateSection("Day / Night Balut Rules")

	UI.controls.throwBestAtNightToggle = Tabs.throw:CreateToggle({
		Name = "Prefer Best Balut at Night (still respects Reserve)",
		CurrentValue = true,
		Flag = "ThrowBestAtNight",
		Callback = function(enabled: boolean)
			State.throwBestAtNightEnabled = enabled
			Fn.updateThrowStatus()
			Fn.updateBenchStatus()
		end,
	})

	UI.dropdowns.minDayThrowRarityDropdown = Tabs.throw:CreateDropdown({
		Name = "Max Rarity to Throw (Day) — this & below",
		Options = Data.RARITY_ORDER,
		CurrentOption = { "Common" },
		MultipleOptions = false,
		Flag = "MinDayThrowRarity",
		Callback = function(opt: any)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.minDayThrowRarity = selected
				Fn.updateThrowStatus()
				Fn.updateBenchStatus()
			end
		end,
	})

	Tabs.throw:CreateSection("Throw Safeguards")

	UI.dropdowns.reserveBalutRarityDropdown = Tabs.throw:CreateDropdown({
		Name = "Reserve Rarity & Above (Never Throw)",
		Options = Data.RESERVE_BALUT_OPTIONS,
		CurrentOption = { "None (Throw All)" },
		MultipleOptions = false,
		Flag = "ReserveBalutRarity",
		Callback = function(opt: any)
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
		Callback = function(enabled: boolean)
			State.fallbackBenchWhenNoBalut = enabled
			Fn.updateBenchStatus()
		end,
	})

	Tabs.throw:CreateSection("Area Power (reach pets by zone)")

	UI.controls.autoAreaPowerToggle = Tabs.throw:CreateToggle({
		Name = "Auto Set Power for Target Area",
		CurrentValue = true,
		Flag = "AutoAreaPower",
		Callback = function(enabled: boolean)
			State.autoAreaPowerEnabled = enabled
			Fn.applyThrowPowerForArea()
			Fn.updateThrowStatus()
		end,
	})

	UI.dropdowns.targetThrowAreaDropdown = Tabs.throw:CreateDropdown({
		Name = "Target Area (sets throw power)",
		Options = Data.THROW_AREA_OPTIONS,
		CurrentOption = { State.targetThrowArea },
		MultipleOptions = false,
		Flag = "TargetThrowArea",
		Callback = function(option)
			local value = option
			if typeof(option) == "table" then
				value = option[1]
			end
			if typeof(value) == "string" then
				State.targetThrowArea = value
				Fn.applyThrowPowerForArea()
				local p = Fn.getAreaPower(value)
				if value == "Max Power" then
					notify("Area Power", "Using maximum throw power", 2)
				elseif typeof(p) == "number" then
					notify("Area Power", ("%s needs ~%s power"):format(value, Fn.shortNum(p)), 2.5)
				end
				Fn.updateThrowStatus()
			end
		end,
	})

	-- TAB 5: PETS
	Tabs.pets:CreateSection("Smart Auto Equip")

	UI.controls.autoEquipBestPetsToggle = Tabs.pets:CreateToggle({
		Name = "Auto Equip Best Pets",
		CurrentValue = false,
		Flag = "AutoEquipBestPets",
		Callback = function(enabled: boolean)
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
		Callback = function(val: number)
			State.autoEquipInterval = val
			Fn.updatePetStatus()
		end,
	})

	Tabs.pets:CreateSection("Auto Fuse (" .. tostring(Data.FUSE_REQUIRED_COUNT) .. " Same Pets)")

	UI.dropdowns.maxFuseRarityDropdown = Tabs.pets:CreateDropdown({
		Name = "Max Rarity to Auto Fuse",
		Options = Data.RARITY_ORDER,
		CurrentOption = { "Legendary" },
		MultipleOptions = false,
		Flag = "MaxFuseRarity",
		Callback = function(opt: any)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.maxFuseRarity = selected
			end
		end,
	})

	UI.controls.autoFusePetsToggle = Tabs.pets:CreateToggle({
		Name = "Auto Fuse Duplicate Pets (Before Sell)",
		CurrentValue = false,
		Flag = "AutoFusePets",
		Callback = function(enabled: boolean)
			State.autoFusePetsEnabled = enabled
			Timers.fusePets = 0
			Fn.updatePetStatus(if enabled then "Scanning fuse..." else "Idle")
		end,
	})

	Tabs.pets:CreateSection("Auto Sell & Safeguards")

	UI.controls.maxPetSellInput = Tabs.pets:CreateInput({
		Name = "Max $/s to Sell (5K / 10M / 500Sp) or % (25%)",
		CurrentValue = "5000",
		PlaceholderText = "e.g. 5K, 10M, 500Sp or 25%",
		RemoveTextAfterFocusLost = false,
		Flag = "MaxPetSellValue",
		Callback = function(text: string)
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
		Callback = function(enabled: boolean)
			State.protectMutatedPets = enabled
		end,
	})

	UI.dropdowns.minPetKeepRarityDropdown = Tabs.pets:CreateDropdown({
		Name = "Minimum Rarity to Keep",
		Options = Data.KEEP_RARITY_OPTIONS,
		CurrentOption = { "Mythic" },
		MultipleOptions = false,
		Flag = "MinPetKeepRarity",
		Callback = function(opt: any)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" then
				State.minPetKeepRarity = selected
			end
		end,
	})

	UI.controls.autoSellPetsToggle = Tabs.pets:CreateToggle({
		Name = "Auto Sell Pets ≤ Max $/s",
		CurrentValue = false,
		Flag = "AutoSellPets",
		Callback = function(enabled: boolean)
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

	-- TAB 6: CONFIGS
	Tabs.config:CreateSection("Profile Management")

	Tabs.config:CreateButton({
		Name = "Save Config",
		Callback = function()
			Fn.saveConfig()
		end,
	})

	Tabs.config:CreateButton({
		Name = "Load Config",
		Callback = function()
			Fn.loadConfig(false)
		end,
	})

	Tabs.config:CreateButton({
		Name = "Delete Saved Config",
		Callback = function()
			restoreExecutorIdentity()
			if typeof(delfile) == "function" and typeof(isfile) == "function" then
				local okExists, exists = pcall(isfile, CONFIG_FILE)
				if okExists and exists then
					local ok = pcall(delfile, CONFIG_FILE)
					if ok then
						Status.config:Set("Deleted " .. CONFIG_FILE)
						notify("Config Deleted", "Saved config removed.", 2.5)
					else
						Status.config:Set("Delete failed")
					end
				else
					Status.config:Set("No config to delete")
				end
			else
				Status.config:Set("delfile not supported")
			end
		end,
	})

	UI.controls.autoLoadConfigToggle = Tabs.config:CreateToggle({
		Name = "Auto Load Config on Start",
		CurrentValue = false,
		Flag = "AutoLoadConfig",
		Callback = function(enabled: boolean)
			State.autoLoadConfigEnabled = enabled
		end,
	})

	Tabs.config:CreateButton({
		Name = "Reset All Settings to Default",
		Callback = function()
			Fn.applyConfigTable(Fn.getDefaultConfigTable())
			Status.config:Set("Reset to defaults")
			notify("Config Reset", "All settings restored to default.", 2.5)
		end,
	})
end

-- ============================================================================
-- 18. EVENT LISTENERS & STARTUP
-- ============================================================================
-- Event Listeners & Startup
do
	restoreExecutorIdentity()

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

	trackConnection(LocalPlayer.CharacterAdded, function(newChar: Model)
		table.clear(Cache) -- plot/marker/equipped caches are stale after a respawn
		Fn.clearNav()
		Fn.bindCharacterBenchWatcher(newChar)
		task.wait(0.5)
		Fn.hookBackpackDirty()
		State.petsDirty = true
		Timers.onPadIdleSince = 0
		Timers.noBalutSince = 0
	end)

	task.defer(function()
		restoreExecutorIdentity()
		if not isAlive() then
			return
		end
		if typeof(readfile) == "function" then
			local exists = true
			if typeof(isfile) == "function" then
				local okEx, resEx = pcall(isfile, CONFIG_FILE)
				exists = okEx and resEx == true
			end
			if exists then
				local okR, raw = pcall(readfile, CONFIG_FILE)
				if okR and typeof(raw) == "string" and raw ~= "" then
					local okD, dec = pcall(function()
						return HttpService:JSONDecode(raw)
					end)
					if okD and typeof(dec) == "table" and dec.autoLoadConfigEnabled == true then
						Fn.applyConfigTable(dec)
						Status.config:Set("Auto-loaded " .. CONFIG_FILE)
					end
				end
			end
		end
		notify("Balut Hub Ready", "v2.10 — smooth continuous walk + live configs", 2.5)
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
end

-- ============================================================================
-- 19. BACKGROUND LOOPS
-- ============================================================================
-- Live Overview & Bench Telemetry Updater (adaptive rate)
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

-- Full AFK Timed Orchestrator: Bench -> Roll -> Throw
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
				if currentPhase == "Throw" and Mod.ThrowState.Phase ~= "Idle" then
					Fn.updateAfkStatus("Finishing throw...")
					local waitUntil = os.clock() + 4
					while isAlive() and State.fullAfkEnabled and Mod.ThrowState.Phase ~= "Idle" and os.clock() < waitUntil do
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

-- Auto Claim & Reset AFK (Playtime) Rewards + AFK Heartbeat
task.spawn(function()
	restoreExecutorIdentity()
	local pingInterval = (typeof(Mod.AFKConfig) == "table" and Mod.AFKConfig.PING_INTERVAL_SECONDS) or 10

	while isAlive() do
		if State.autoClaimAfkRewardsEnabled then
			if os.clock() - Timers.afkPing >= pingInterval then
				Timers.afkPing = os.clock()
				local afkActiveDef = Mod.RemoteConfig.AFK and Mod.RemoteConfig.AFK.Active
				if afkActiveDef and afkActiveDef.Name then
					pcall(function()
						Mod.NetModule:RemoteEvent(afkActiveDef.Name):FireServer()
					end)
				end
			end

			-- Playtime: GetPlaytimeRewardsStatus then ClaimPlaytimeReward(tier) only when ready
			if os.clock() - Timers.afkRewardCheck >= 6 then
				Timers.afkRewardCheck = os.clock()
				local statusOk, status = pcall(function()
					return Mod.NetModule:Invoke("GetPlaytimeRewardsStatus")
				end)
				if not statusOk or typeof(status) ~= "table" then
					-- try RF path
					statusOk, status = Fn.invokeRemoteByName("GetPlaytimeRewardsStatus")
				end
				if statusOk and typeof(status) == "table" and typeof(status.StartedAt) == "number" then
					local claimedSet: { [number]: boolean } = {}
					if typeof(status.ClaimedTiers) == "table" then
						for _, tierIdx in ipairs(status.ClaimedTiers) do
							if typeof(tierIdx) == "number" then
								claimedSet[tierIdx] = true
							end
						end
					end
					-- The RF already returns ElapsedSeconds (verified); fall back to the
					-- clock only if an older server omits it.
					local elapsed = if typeof(status.ElapsedSeconds) == "number"
						then status.ElapsedSeconds
						else math.max(0, Workspace:GetServerTimeNow() - status.StartedAt)
					local tiers = (typeof(Mod.PlaytimeRewardsConfig) == "table" and Mod.PlaytimeRewardsConfig.Tiers) or {}
					for tierIdx, tierDef in ipairs(tiers) do
						if not isAlive() or not State.autoClaimAfkRewardsEnabled then
							break
						end
						if claimedSet[tierIdx] then
							continue
						end
						local needSec = (typeof(tierDef) == "table" and typeof(tierDef.Minutes) == "number") and (tierDef.Minutes * 60) or math.huge
						if elapsed >= needSec then
							local claimOk, claimRes = pcall(function()
								return Mod.NetModule:Invoke("ClaimPlaytimeReward", tierIdx)
							end)
							if not claimOk then
								claimOk, claimRes = Fn.invokeRemoteByName("ClaimPlaytimeReward", tierIdx)
							end
							if claimOk and claimRes ~= false then
								Counts.claimedAfk += 1
								Fn.updateAfkStatus(string.format("Claimed playtime tier %d (%sm)", tierIdx, tostring(tierDef.Minutes)))
								task.wait(0.35)
							end
						end
					end
				end
			end
		end
		task.wait(0.5)
	end
end)

-- Live Event Auto-Handler (UFO & Disco Party)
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

				if OnPullUpBar.Value then
					Mod.StopTraining:FireServer()
					task.wait(0.45)
				end

				local character = LocalPlayer.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?

				if humanoid and root and humanoid.Health > 0 then
					local targetPos: Vector3? = nil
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
										if dist <= (obj.MaxActivationDistance or 12) and typeof(fireproximityprompt) == "function" then
											pcall(fireproximityprompt, obj)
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

-- Auto Rebirth loop
task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.autoRebirthEnabled and os.clock() - Timers.rebirthCheck >= 2 then
			Timers.rebirthCheck = os.clock()
			local rebirths = Fn.getPlayerRebirths()
			local nextRebirth = Mod.RebirthConfig.GetNext(rebirths)
			if nextRebirth and Fn.getPlayerLevel() >= nextRebirth.LevelRequired then
				if OnPullUpBar.Value then
					Mod.StopTraining:FireServer()
					task.wait(0.4)
				end
				local reqDef = Mod.RemoteConfig.Rebirth and Mod.RemoteConfig.Rebirth.RequestRebirth
				if reqDef and reqDef.Name then
					local ok, success = pcall(function()
						return Mod.NetModule:Invoke(reqDef.Name)
					end)
					if ok and success ~= false then
						Counts.rebirth += 1
						Fn.updateOverviewStatus()
						Fn.updateAfkStatus()
						task.wait(1.5)
					end
				end
			end
		end
		task.wait(0.5)
	end
end)

-- Auto Fuse FIRST, then Auto Sell, then Equip Best (strict order)
task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		-- Fuse always runs before sell so we don't sell fuse material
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

-- Auto Click 2x + official AutoClick loop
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

-- Walk to exact PullUpBarCFrame ring & Upgrade Pad (continuous walk without stopping mid-stride)
task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.petStationBusy then
			Fn.stopWalk("Bench")
			Fn.stopWalk("BenchUpgrade")
			task.wait(0.25)
			continue
		end

		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local isWalkingStep = false

		if Fn.isBenchUpgradeActive() and not Fn.isThrowPhaseActive() and not Fn.isRollPhaseActive() and Fn.canAffordUpgrade() and os.clock() - Timers.benchUpgrade >= 2.5 then
			local upgradePosition = Fn.getUpgradeTargetPosition()
			if upgradePosition and humanoid and root and humanoid.Health > 0 then
				-- Only run the remote-only check if we aren't already walking to the upgrade pad
				if os.clock() > Timers.benchUpgradeWalkUntil then
					local prevLevel = Fn.getPullUpBarLevel()
					State.benchUpgradePhase = "Remote check"
					Fn.updateBenchStatus()
					Mod.RequestUpgrade:FireServer()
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
					Mod.StopTraining:FireServer()
					task.wait(0.45)
					character = LocalPlayer.Character
					humanoid = character and character:FindFirstChildOfClass("Humanoid")
					root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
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
						Mod.RequestUpgrade:FireServer()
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
				if humanoid and root and humanoid.Health > 0 and not OnPullUpBar.Value and Mod.ThrowState.Phase == "Idle" then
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

-- Auto Roll & Buy Balut loop
task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.petStationBusy then
			Fn.stopWalk("Roll")
			task.wait(0.25)
			continue
		end

		if Fn.isRollPhaseActive() and not Fn.isThrowPhaseActive() then
			if OnPullUpBar.Value then
				State.pendingRollLabel = "Leaving bench..."
				Fn.updateRollStatus()
				Mod.StopTraining:FireServer()
				task.wait(0.45)
			else
				local character = LocalPlayer.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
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

					if State.useOfficialAutoRoll then
						pcall(Fn.startOfficialAutoRoll)
					end

					local ok, rollResult = pcall(function()
						return Mod.RollFood:InvokeServer()
					end)

					if ok and typeof(rollResult) == "table" and typeof(rollResult.Results) == "table" then
						Counts.roll += 1
						local boughtAny = false

						for slotIndex, slotResult in ipairs(rollResult.Results) do
							if not isAlive() or not Fn.isRollPhaseActive() then
								break
							end
							if typeof(slotResult) == "table" and not slotResult.Owned and typeof(slotResult.Name) == "string" then
								local food = Mod.FoodConfig.Get(slotResult.Name)
								if food and Fn.shouldBuyFood(food) then
									local price = Fn.getDiscountedBalutPrice(food.Price or 0)
									if Fn.getCash() >= price then
										State.pendingRollLabel = "Buying " .. food.Name .. "..."
										Fn.updateRollStatus()
										local buyOk, buySuccess = pcall(function()
											return Mod.BuyRolledFood:InvokeServer(slotIndex)
										end)
										if buyOk and buySuccess then
											Counts.bought += 1
											boughtAny = true
											State.pendingRollLabel = "Bought " .. food.Name .. "!"
											Fn.updateRollStatus()
										end
										task.wait(0.1)
									else
										State.pendingRollLabel = "Need $" .. Fn.shortNum(price) .. " for " .. food.Name
										Fn.updateRollStatus()
									end
								end
							end
						end

						if not boughtAny then
							State.pendingRollLabel = "Rolled (no match/cash)"
							Fn.updateRollStatus()
						end

						task.wait(math.max(0.25, (Mod.FoodRollConfig.AUTO_ROLL_PAUSE or 0.8) * 0.45))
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

-- Auto Upgrade Roll stats loop
task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if Fn.isRollUpgradeActive() and not Fn.isThrowPhaseActive() and os.clock() - Timers.rollUpgrade >= 1.5 then
			local stationPos = Fn.getRollStationPosition()
			local character = LocalPlayer.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if stationPos and root and (root.Position - stationPos).Magnitude <= Data.ROLL_STATION_RANGE then
				local bestUpgradeKey: string? = nil
				local bestCost = math.huge

				for _, upgradeKey in ipairs(Mod.FoodRollConfig.UpgradeOrder) do
					local upgradeDef = Mod.FoodRollConfig.Upgrades[upgradeKey]
					local dataVal = upgradeDef and PlayerData:FindFirstChild(upgradeDef.DataKey)
					local currentLv = if dataVal and dataVal:IsA("ValueBase") then (dataVal :: any).Value else 1
					local nextLv = upgradeDef and upgradeDef.Levels[currentLv + 1]
					if nextLv and typeof(nextLv.Cost) == "number" and nextLv.Cost < bestCost then
						bestCost = nextLv.Cost
						bestUpgradeKey = upgradeKey
					end
				end

				if bestUpgradeKey and Fn.getCash() >= bestCost then
					Timers.rollUpgrade = os.clock()
					pcall(function()
						Mod.UpgradeFoodRoll:InvokeServer(bestUpgradeKey)
					end)
				end
			end
		end
		task.wait(0.5)
	end
end)

-- Auto-Buy Night Balut Seller loop (walks continuously without 1.5s pauses; strictly buys available stock ONCE per night cycle)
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
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?

			if vendorRoot and root and humanoid and humanoid.Health > 0 then
				State.vendorBusy = true
				Fn.updateThrowStatus()

				if OnPullUpBar.Value then
					State.pendingVendorLabel = "Leaving bench for vendor..."
					Fn.updateVendorStatus()
					Mod.StopTraining:FireServer()
					task.wait(0.45)
					continue
				end

				local buyDist = (Mod.NightMarketConfig.BUY_DISTANCE or 45) - 6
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
					local infoOk, vendorInfo = pcall(function()
						return Mod.NetModule:Invoke("VendorInfo")
					end)

					-- RemoteConfig has no NightMarket section (verified against the live
					-- game); the vendor pair is the fixed RF/VendorBuy + RF/VendorInfo.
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
								rawStock = math.max(0, (tonumber(entry.Stock) :: number) - entry.Purchased)
							end

							if rawStock <= 0 then
								State.vendorSoldOutItems[itemName] = true
								continue
							end

							if State.vendorInitialStock[itemName] == nil then
								State.vendorInitialStock[itemName] = rawStock
							end

							local alreadyBought = State.vendorPurchasedCounts[itemName] or 0
							local effectiveRemaining: number
							if rawStock < State.vendorInitialStock[itemName] then
								effectiveRemaining = rawStock
							else
								effectiveRemaining = math.max(0, rawStock - alreadyBought)
							end

							if effectiveRemaining <= 0 then
								State.vendorSoldOutItems[itemName] = true
								continue
							end

							local food = Mod.FoodConfig.Get(itemName)
							local price = tonumber(entry.Price) or (food and tonumber(food.Price)) or 0
							if food and Fn.shouldBuyVendorFood(food) and price > 0 then
								while effectiveRemaining > 0 and Fn.getCash() >= price and isAlive() and State.autoBuyVendorEnabled and Fn.isNightActive() do
									State.pendingVendorLabel = string.format("Buying %s ($%s)...", itemName, Fn.shortNum(price))
									Fn.updateVendorStatus()

									local ok, res = pcall(function()
										return Mod.NetModule:Invoke(buyRemoteName, itemName)
									end)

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

									-- Always mark as done for this item on any failure so we never loop buy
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

-- Auto-continue egg hatch screen while Auto Throw + Skip is active
task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if Fn.isSkipActive() then
			pcall(Fn.pressEggHatchContinue)
			task.wait(0.15)
		else
			task.wait(0.5)
		end
	end
end)

-- Equip-first Throw movement + Pad Re-Arm Unstick + Debounced Bench fallback when out of balut
task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		Fn.syncSkipSetting()
		Fn.handleRevealChoicesUi()

		if State.petStationBusy then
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
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local isWalkingStep = false

		if Fn.isThrowPhaseActive() and humanoid and root and humanoid.Health > 0 then
			if Mod.ThrowState.Phase == "Idle" then
				State.pendingThrowLabel = nil
				Fn.applyThrowPowerForArea()
				local balutTool = Fn.pickBestBalutTool()
				if not balutTool then
					Timers.onPadIdleSince = 0
					State.rearmingThrowPad = false
					Fn.stopWalk("Throw")
					Fn.stopWalk("ThrowRearm")

					-- Debounce 0.65s so momentary tool reparenting during Equip/Throw never causes a 1-step walk toward the bench
					if Timers.noBalutSince == 0 then
						Timers.noBalutSince = os.clock()
					end
					if os.clock() - Timers.noBalutSince >= 0.65 then
						local heldTool = character:FindFirstChildWhichIsA("Tool")
						if heldTool and heldTool:GetAttribute("SeedTool") then
							humanoid:UnequipTools()
						end
						if State.fallbackBenchWhenNoBalut then
							Fn.updateThrowStatus("No balut -> Bench fallback")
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
							Fn.updateThrowStatus("No balut found!")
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
						Mod.StopTraining:FireServer()
						task.wait(0.45)
					else
						local pad = Fn.getThrowPad()
						if not pad then
							Timers.onPadIdleSince = 0
							Fn.stopWalk("Throw")
							Fn.updateThrowStatus("Waiting for throw pad...")
						elseif balutTool.Parent ~= character then
							-- Equip before stepping onto ThrowPad so ThrowController never triggers PushBack()
							Timers.onPadIdleSince = 0
							Fn.stopWalk("Throw")
							Fn.updateThrowStatus("Equipping " .. balutTool.Name .. "...")
							humanoid:EquipTool(balutTool)
							if Fn.isOnPad(pad, root.Position) then
								isWalkingStep = true
								Fn.stepWalkTo(Fn.getThrowPadRearmPoint(pad), 1.5, "ThrowRearm", 75)
							end
						elseif not Fn.isOnPad(pad, root.Position) then
							Timers.onPadIdleSince = 0
							State.rearmingThrowPad = false
							Fn.stopWalk("ThrowRearm")
							isWalkingStep = true
							Fn.updateThrowStatus("Walking to throw pad...")
							Fn.stepWalkTo(pad.Position, 2.5, "Throw", 70)
						else
							Fn.stopWalk("Throw")
							-- Character is standing on ThrowPad with balut equipped; unstick if v_u_39 is false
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
								Fn.updateThrowStatus("Entering throw stance...")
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
				Fn.updateThrowStatus(State.pendingThrowLabel or ("Phase: " .. tostring(Mod.ThrowState.Phase)))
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

		task.wait(if isWalkingStep then 0.12 elseif Fn.isThrowPhaseActive() then 0.25 else 0.45)
	end
end)


-- Holiday / update events: Santa, Ulan rain, Free Gifts, Daily, Offline, Simbang
task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.autoSantaGiftsEnabled then
			local n = 0
			pcall(function()
				n = Fn.collectSantaGifts()
			end)
			if n > 0 then
				notify("Santa", ("Opened %d present(s)"):format(n), 2)
			end
		end
		if State.autoUlanCatchEnabled then
			pcall(Fn.catchUlanDrops)
		end
		if State.autoFreeGiftsEnabled and os.clock() - (Timers.freeGifts or 0) >= 5 then
			Timers.freeGifts = os.clock()
			pcall(Fn.claimFreeGiftsReady)
		end
		if State.autoDailyRewardsEnabled and os.clock() - (Timers.dailyReward or 0) >= 30 then
			Timers.dailyReward = os.clock()
			pcall(Fn.claimDailyReward)
		end
		if State.autoOfflineEarningsEnabled and os.clock() - (Timers.offlineEarn or 0) >= 20 then
			Timers.offlineEarn = os.clock()
			pcall(Fn.claimOfflineEarnings)
		end
		if State.autoSimbangGabiEnabled and os.clock() - (Timers.simbang or 0) >= 15 then
			Timers.simbang = os.clock()
			pcall(Fn.claimSimbangGabi)
		end
		if State.autoIndexClaimEnabled and os.clock() - (Timers.indexClaim or 0) >= 20 then
			Timers.indexClaim = os.clock()
			local n = 0
			pcall(function()
				n = Fn.claimAnimalIndex()
			end)
			if n > 0 then
				notify("Index", ("Claimed index reward(s) x%d"):format(n), 2)
			end
		end
		if State.autoGroupRewardsEnabled and os.clock() - (Timers.groupReward or 0) >= 45 then
			Timers.groupReward = os.clock()
			pcall(Fn.claimGroupRewards)
		end
		if State.autoLuckyThrowEnabled then
			pcall(Fn.ensureLuckyThrowOn)
		end
		task.wait(0.55)
	end
end)


return {
	loaded = true,
}
