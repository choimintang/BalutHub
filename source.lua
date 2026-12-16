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
	local loader = loadstring or load
	local urls = {
		"https://raw.githubusercontent.com/SiriusSoftwareLtd/Rayfield/main/source.lua",
		"https://sirius.menu/rayfield",
	}
	if typeof(loader) == "function" then
		for _, url in ipairs(urls) do
			local okHttp, src = pcall(function()
				return game:HttpGet(url)
			end)
			if okHttp and typeof(src) == "string" and src ~= "" then
				local chunk, compileErr = loader(src)
				if typeof(chunk) == "function" then
					local okRun, lib = pcall(chunk)
					if okRun and typeof(lib) == "table" then
						Rayfield = lib
						break
					else
						warn("Rayfield runtime error:", tostring(lib))
					end
				else
					warn("Rayfield compile error:", tostring(compileErr))
				end
			else
				warn("Rayfield fetch failed:", url, tostring(src))
			end
		end
	end
end

if not Rayfield then
	warn("Rayfield failed to load")
	return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local PathfindingService = game:GetService("PathfindingService")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
local GuiService = game:GetService("GuiService")
local ContextActionService = game:GetService("ContextActionService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
	task.wait()
	LocalPlayer = Players.LocalPlayer
end

local SharedFolder = ReplicatedStorage:WaitForChild("Shared", 15)
local PackagesFolder = SharedFolder and SharedFolder:FindFirstChild("Packages")
local ConfigsFolder = SharedFolder and SharedFolder:FindFirstChild("Configs")
local EventsConfigsFolder = ConfigsFolder and ConfigsFolder:FindFirstChild("Events")
local NetFolder = PackagesFolder and PackagesFolder:FindFirstChild("Net")
local PlayerData = LocalPlayer:WaitForChild("PlayerData", 15)
local OnPullUpBar = PlayerData and PlayerData:FindFirstChild("OnPullUpBar")
local PullUpBarX2Active = PlayerData and PlayerData:FindFirstChild("PullUpBarX2Active")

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
		return if isSignalLike(direct) then nil else direct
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

local function safeRequire(parent, childName)
	if not parent then
		return nil
	end
	local inst = parent:FindFirstChild(childName)
	if not inst or not inst:IsA("ModuleScript") then
		return nil
	end
	local ok, res = pcall(require, inst)
	if ok then
		return res
	end
	return nil
end

local Mod = {
	NetModule = safeRequire(PackagesFolder, "Net"),
	RemoteConfig = safeRequire(ConfigsFolder, "RemoteConfig"),
	FoodConfig = safeRequire(ConfigsFolder, "FoodConfig"),
	FoodRollConfig = safeRequire(ConfigsFolder, "FoodRollConfig"),
	ThrowConfig = safeRequire(ConfigsFolder, "ThrowConfig"),
	PullUpBarConfig = safeRequire(ConfigsFolder, "PullUpBarConfig"),
	NightMarketConfig = safeRequire(ConfigsFolder, "NightMarketConfig"),
	AFKConfig = safeRequire(ConfigsFolder, "AFKConfig"),
	PlaytimeRewardsConfig = safeRequire(ConfigsFolder, "PlaytimeRewardsConfig"),
	EventsConfig = safeRequire(EventsConfigsFolder, "EventsConfig"),
	SantaConfig = safeRequire(EventsConfigsFolder, "SantaConfig") or safeRequire(ConfigsFolder, "SantaConfig"),
	PaskoConfig = safeRequire(EventsConfigsFolder, "PaskoConfig") or safeRequire(ConfigsFolder, "PaskoConfig"),
	SaluSaloConfig = safeRequire(EventsConfigsFolder, "SaluSaloConfig") or safeRequire(ConfigsFolder, "SaluSaloConfig"),
	UlanNgBalutConfig = safeRequire(EventsConfigsFolder, "UlanNgBalutConfig") or safeRequire(ConfigsFolder, "UlanNgBalutConfig"),
	RequestX2 = NetFolder and NetFolder:FindFirstChild("RE/RequestPullUpBarX2Boost"),
	StopTraining = NetFolder and NetFolder:FindFirstChild("RE/RequestPullUpBarStopTraining"),
	RollFood = NetFolder and NetFolder:FindFirstChild("RF/RollFood"),
	BuyRolledFood = NetFolder and NetFolder:FindFirstChild("RF/BuyRolledFood"),
}

local CANONICAL_RARITIES = {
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
	"Celestial",
	"Transcendent",
	"Infinity",
}

local Data = {
	RARITY_ORDER = table.clone(CANONICAL_RARITIES),
	RARITY_RANK = {},
	RARITY_RANK_LOWER = {},
	foodScoreMap = {},
	foodRarityMap = {},
	foodPriceMap = {},
	buyableBalutNames = { "Balut" },
	PERFECT_SECTION = 7,
	BENCH_RING_Y_OFFSET = -5.17,
	ROLL_STATION_RANGE = 10,
	X2_RETRY_DELAY = 1,
	X2_COOLDOWN_TOLERANCE = 0.25,
}

local function isNoneOption(val)
	if typeof(val) ~= "string" then
		return true
	end
	local lower = string.lower(val)
	return lower == "" or lower == "none" or lower:sub(1, 5) == "none "
end

local function rebuildRarityTables()
	local canonicalIdx = {}
	for i, r in ipairs(CANONICAL_RARITIES) do
		canonicalIdx[string.lower(r)] = i
	end
	table.sort(Data.RARITY_ORDER, function(a, b)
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
	table.clear(Data.RARITY_RANK)
	table.clear(Data.RARITY_RANK_LOWER)
	for idx, r in ipairs(Data.RARITY_ORDER) do
		Data.RARITY_RANK[r] = idx
		Data.RARITY_RANK_LOWER[string.lower(r)] = idx
	end
end

local function registerRarity(name)
	if isNoneOption(name) then
		return false
	end
	local key = string.lower(name)
	if Data.RARITY_RANK_LOWER[key] == nil then
		table.insert(Data.RARITY_ORDER, name)
		rebuildRarityTables()
		return true
	end
	return false
end

rebuildRarityTables()

local function getRarityRank(rarityName)
	if isNoneOption(rarityName) then
		return 1
	end
	local rank = Data.RARITY_RANK[rarityName] or Data.RARITY_RANK_LOWER[string.lower(rarityName)]
	if rank then
		return rank
	end
	if registerRarity(rarityName) then
		return Data.RARITY_RANK[rarityName] or 1
	end
	return 1
end

local function parseFoodConfig()
	if typeof(Mod.FoodConfig) ~= "table" then
		return
	end
	local order = safeGet(Mod.FoodConfig, "RarityOrder") or safeGet(Mod.FoodConfig, "Rarities") or safeGet(Mod.FoodConfig, "RarityList")
	if typeof(order) == "table" then
		for _, r in pairs(order) do
			registerRarity(r)
		end
	end
	local foods = safeGet(Mod.FoodConfig, "Foods") or safeGet(Mod.FoodConfig, "FoodList") or safeGet(Mod.FoodConfig, "Items") or Mod.FoodConfig
	if typeof(foods) == "table" and not isSignalLike(foods) then
		local buyable = {}
		local seen = {}
		for key, entry in pairs(foods) do
			if typeof(entry) == "table" and not isSignalLike(entry) then
				local fname = safeGet(entry, "Name") or (typeof(key) == "string" and key or nil)
				local frarity = safeGet(entry, "Rarity") or safeGet(entry, "Tier") or safeGet(entry, "FoodRarity")
				local fpower = safeGet(entry, "AttractionPower") or safeGet(entry, "Power")
				local fodds = safeGet(entry, "Odds") or safeGet(entry, "Chance")
				local fprice = safeGet(entry, "Price") or safeGet(entry, "Cost")
				if typeof(fname) == "string" and fname ~= "" and (frarity ~= nil or fprice ~= nil or fpower ~= nil) then
					local rStr = if typeof(frarity) == "string" and frarity ~= "" then frarity else "Common"
					registerRarity(rStr)
					local rank = getRarityRank(rStr)
					Data.foodRarityMap[fname] = rStr
					Data.foodScoreMap[fname] = (rank * 100000000) + ((typeof(fpower) == "number" and fpower or 0) * 1000) + (typeof(fodds) == "number" and fodds or 0)
					if typeof(fprice) == "number" then
						Data.foodPriceMap[fname] = fprice
					end
					if not safeGet(entry, "RobuxOnly") and not safeGet(entry, "EventOnly") and not safeGet(entry, "CreatorOnly") and not safeGet(entry, "Hidden") then
						if not seen[fname] then
							seen[fname] = true
							table.insert(buyable, fname)
						end
					end
				end
			end
		end
		if #buyable > 0 then
			table.sort(buyable)
			Data.buyableBalutNames = buyable
		end
	end
end

parseFoodConfig()

if typeof(Mod.PullUpBarConfig) == "table" then
	local ringOff = safeGet(Mod.PullUpBarConfig, "RANGE_RING_HEIGHT_OFFSET")
	if typeof(ringOff) == "number" then
		Data.BENCH_RING_Y_OFFSET = ringOff
	end
	local x2 = safeGet(Mod.PullUpBarConfig, "X2Boost")
	if typeof(x2) == "table" then
		Data.X2_RETRY_DELAY = safeGet(x2, "RETRY_DELAY") or Data.X2_RETRY_DELAY
		Data.X2_COOLDOWN_TOLERANCE = safeGet(x2, "SERVER_COOLDOWN_TOLERANCE") or Data.X2_COOLDOWN_TOLERANCE
	end
end

if typeof(Mod.FoodRollConfig) == "table" then
	local dist = safeGet(Mod.FoodRollConfig, "LEVER_PROMPT_DISTANCE")
	if typeof(dist) == "number" then
		Data.ROLL_STATION_RANGE = math.max(10, dist - 1)
	end
end

if typeof(Mod.ThrowConfig) == "table" then
	local sections = safeGet(Mod.ThrowConfig, "TIMING_SECTIONS")
	if typeof(sections) == "table" and #sections > 0 then
		Data.PERFECT_SECTION = #sections
	end
	Mod.origThrowSkipTimers = {
		STANCE_HOLD = (typeof(safeGet(Mod.ThrowConfig, "STANCE_TRANSITION")) == "table" and safeGet(safeGet(Mod.ThrowConfig, "STANCE_TRANSITION"), "Hold")) or 0.25,
		ATTRACT_HOLD = (typeof(safeGet(Mod.ThrowConfig, "ATTRACT_TRANSITION")) == "table" and safeGet(safeGet(Mod.ThrowConfig, "ATTRACT_TRANSITION"), "Hold")) or 0.15,
		REVEAL_HOLD = (typeof(safeGet(Mod.ThrowConfig, "REVEAL_TRANSITION")) == "table" and safeGet(safeGet(Mod.ThrowConfig, "REVEAL_TRANSITION"), "Hold")) or 0.15,
		LANDED_PAUSE = safeGet(Mod.ThrowConfig, "LANDED_PAUSE"),
		REVEAL_EAT_TIME = safeGet(Mod.ThrowConfig, "REVEAL_EAT_TIME"),
		REVEAL_HOP_CROUCH_TIME = safeGet(Mod.ThrowConfig, "REVEAL_HOP_CROUCH_TIME"),
		REVEAL_HOP_TIME = safeGet(Mod.ThrowConfig, "REVEAL_HOP_TIME"),
		REVEAL_HOP_SETTLE_TIME = safeGet(Mod.ThrowConfig, "REVEAL_HOP_SETTLE_TIME"),
		REVEAL_DETAIL_STAGGER = safeGet(Mod.ThrowConfig, "REVEAL_DETAIL_STAGGER"),
		REVEAL_INCOME_COUNT_TIME = safeGet(Mod.ThrowConfig, "REVEAL_INCOME_COUNT_TIME"),
	}
end

local State = {
	running = true,
	currentAction = "Idle",
	antiAfk = true,
	masterFarm = false,
	masterPhase = "Bench",
	autoEquipPets = false,
	equipInterval = 20,
	autoThrow = false,
	throwBestAtNight = true,
	dayMinRarity = "Common",
	autoGoBack = true,
	trueSkipAnim = false,
	appliedSkip = false,
	savedSkipSetting = nil,
	autoBench = false,
	unlockBenchShift = true,
	autoBuyBaluts = false,
	buyFilterMode = "Minimum Rarity",
	buyMinRarity = "Rare",
	buySpecificBalut = Data.buyableBalutNames[1] or "Balut",
	autoNightVendor = false,
	vendorBuyMode = "All Affordable",
	vendorMinRarity = "Rare",
	vendorBusy = false,
	vendorNightDone = false,
	vendorSessionKey = "",
	vendorPurchasedCounts = {},
	vendorInitialStock = {},
	vendorSoldOutItems = {},
	autoSantaPresents = false,
	autoSantaGifts = false,
	santaBusy = false,
	autoBalutRain = false,
	autoAdminAbuse = false,
	autoPlaytimeRewards = false,
	autoFreeGifts = false,
	autoDailyRewards = false,
	autoOfflineEarnings = false,
	autoIndexRewards = false,
	autoGroupRewards = false,
	autoLuckyThrow = false,
	walkSpeed = 16,
	jumpPower = 50,
	customWalkSpeedActive = false,
	customJumpPowerActive = false,
	rearmingPad = false,
	hookedX2Button = nil,
}

local Timers = {
	x2Trigger = 0,
	equipPets = 0,
	vendorCheck = 0,
	santaWorld = 0,
	santaClaims = 0,
	ulanPoll = 0,
	afkPing = 0,
	playtimeCheck = 0,
	freeGifts = 0,
	dailyRewards = 0,
	offlineEarnings = 0,
	indexRewards = 0,
	groupRewards = 0,
	revealClick = 0,
	onPadIdleSince = 0,
	noBalutSince = 0,
}

local connections = {}
local Cache = {}

local function trackConnection(signal, fn)
	if not signal then
		return nil
	end
	local conn = signal:Connect(fn)
	table.insert(connections, conn)
	return conn
end

local function cacheGet(key, ttl, builder)
	local hit = Cache[key]
	local now = os.clock()
	if hit and (now - hit.at) < ttl then
		return hit.val
	end
	local val = builder()
	Cache[key] = { val = val, at = now }
	return val
end

local function getRig()
	local char = LocalPlayer.Character
	if not char then
		return nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hum and hrp and hum.Health > 0 then
		return char, hum, hrp
	end
	return nil, nil, nil
end

local function getCash()
	local m = LocalPlayer:GetAttribute("CashMantissa")
	local e = LocalPlayer:GetAttribute("CashExponent")
	if typeof(m) == "number" and typeof(e) == "number" then
		return m * (10 ^ e)
	end
	return 0
end

local function isNightActive()
	local attr = Workspace:GetAttribute("IsNight")
	if typeof(attr) == "boolean" then
		return attr
	end
	local clock = Lighting.ClockTime
	return clock >= 18 or clock < 6
end

local function fireRemoteByName(remoteName, ...)
	if typeof(remoteName) ~= "string" or remoteName == "" then
		return false
	end
	local args = { ... }
	if Mod.NetModule and typeof(Mod.NetModule.RemoteEvent) == "function" then
		local okMod = pcall(function()
			Mod.NetModule:RemoteEvent(remoteName):FireServer(table.unpack(args))
		end)
		if okMod then
			return true
		end
	end
	local re = NetFolder and (NetFolder:FindFirstChild("RE/" .. remoteName) or NetFolder:FindFirstChild(remoteName))
	if not re then
		local found = ReplicatedStorage:FindFirstChild(remoteName, true)
		if found and found:IsA("RemoteEvent") then
			re = found
		end
	end
	if re and re:IsA("RemoteEvent") then
		return pcall(function()
			re:FireServer(table.unpack(args))
		end)
	end
	return false
end

local function invokeRemoteByName(remoteName, ...)
	if typeof(remoteName) ~= "string" or remoteName == "" then
		return false, nil
	end
	local args = { ... }
	if Mod.NetModule and typeof(Mod.NetModule.Invoke) == "function" then
		local okMod, resMod = pcall(function()
			return Mod.NetModule:Invoke(remoteName, table.unpack(args))
		end)
		if okMod then
			return true, resMod
		end
	end
	local rf = NetFolder and (NetFolder:FindFirstChild("RF/" .. remoteName) or NetFolder:FindFirstChild(remoteName))
	if not rf then
		local found = ReplicatedStorage:FindFirstChild(remoteName, true)
		if found and found:IsA("RemoteFunction") then
			rf = found
		end
	end
	if rf and rf:IsA("RemoteFunction") then
		return pcall(rf.InvokeServer, rf, table.unpack(args))
	end
	local re = NetFolder and (NetFolder:FindFirstChild("RE/" .. remoteName) or NetFolder:FindFirstChild(remoteName))
	if re and re:IsA("RemoteEvent") then
		local ok = pcall(function()
			re:FireServer(table.unpack(args))
		end)
		return ok, nil
	end
	return false, nil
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

local function clearNav()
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

local function stopWalk(owner)
	if not Nav.active then
		return
	end
	if owner == nil or Nav.owner == owner then
		clearNav()
	end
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
	local hit = Workspace:Raycast(fromPos + Vector3.new(0, 1.5, 0), delta, params)
	return hit == nil or not hit.Instance.CanCollide
end

local function dispatchAsyncPath(gen, fromPos, toPos)
	if Nav.computing then
		return
	end
	Nav.computing = true
	task.spawn(function()
		local ok, path = pcall(function()
			return PathfindingService:CreatePath({
				AgentRadius = 2.4,
				AgentHeight = 5.0,
				AgentCanJump = true,
				AgentCanClimb = true,
				WaypointSpacing = 7.0,
			})
		end)
		local wps = nil
		if ok and path then
			local computed = pcall(function()
				path:ComputeAsync(fromPos, toPos)
			end)
			if computed and path.Status == Enum.PathStatus.Success then
				local list = path:GetWaypoints()
				if #list > 0 then
					wps = list
				end
			end
		end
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
	while State.running do
		if Nav.active and Nav.goalPos then
			local now = os.clock()
			if now > Nav.leaseUntil then
				clearNav()
				task.wait(0.05)
				continue
			end
			local char, hum, hrp = getRig()
			if not (char and hum and hrp) then
				task.wait(0.08)
				continue
			end
			if hum.Sit then
				hum.Sit = false
			end
			local goal = Nav.goalPos
			local distToGoal = (hrp.Position - goal).Magnitude
			if distToGoal <= Nav.stopRange then
				clearNav()
				task.wait(0.05)
				continue
			end
			if Nav.lastProgressPos == nil then
				Nav.lastProgressPos = hrp.Position
				Nav.lastProgressAt = now
			else
				local movedHoriz = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(Nav.lastProgressPos.X, 0, Nav.lastProgressPos.Z)).Magnitude
				if movedHoriz >= 1.25 then
					Nav.lastProgressPos = hrp.Position
					Nav.lastProgressAt = now
				else
					local stalledFor = now - Nav.lastProgressAt
					if stalledFor >= 0.85 and now - Nav.lastJumpAt >= 0.85 then
						Nav.lastJumpAt = now
						hum.Jump = true
					end
					if stalledFor >= 1.4 and not Nav.computing and (now - Nav.lastRecomputeAt >= 1.2) then
						Nav.lastProgressAt = now
						dispatchAsyncPath(Nav.navGen, hrp.Position, goal)
					end
				end
			end
			local desiredMovePos = nil
			if distToGoal <= 9.5 and hasClearLineOfSight(char, hrp.Position, goal) then
				desiredMovePos = goal
			elseif #Nav.waypoints > 0 and Nav.index <= #Nav.waypoints then
				while Nav.index < #Nav.waypoints do
					local wp = Nav.waypoints[Nav.index]
					local horiz = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(wp.Position.X, 0, wp.Position.Z)).Magnitude
					if horiz <= 4.5 and math.abs(hrp.Position.Y - wp.Position.Y) <= 6.5 then
						Nav.index += 1
					else
						break
					end
				end
				local wp = Nav.waypoints[Nav.index]
				if wp then
					if wp.Action == Enum.PathWaypointAction.Jump and now - Nav.lastJumpAt >= 0.75 then
						Nav.lastJumpAt = now
						hum.Jump = true
					end
					desiredMovePos = wp.Position
				end
			elseif not Nav.computing then
				desiredMovePos = goal
				if now - Nav.lastRecomputeAt >= 1.5 and distToGoal > 9.5 then
					dispatchAsyncPath(Nav.navGen, hrp.Position, goal)
				end
			end
			if desiredMovePos then
				local targetChanged = (Nav.lastMoveTarget == nil) or ((Nav.lastMoveTarget - desiredMovePos).Magnitude > 0.75)
				if targetChanged or (now - Nav.lastMoveIssuedAt >= 1.8) then
					Nav.lastMoveTarget = desiredMovePos
					Nav.lastMoveIssuedAt = now
					hum:MoveTo(desiredMovePos)
				end
			end
		end
		task.wait(0.05)
	end
end)

local function stepWalkTo(targetPos, stopRange, owner, priority)
	local char, hum, hrp = getRig()
	if not (char and hum and hrp) then
		return false
	end
	local range = stopRange or 4
	local reqOwner = owner or "Default"
	local reqPriority = priority or 50
	local now = os.clock()
	if (hrp.Position - targetPos).Magnitude <= range then
		if Nav.owner == reqOwner then
			clearNav()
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
		Nav.lastProgressPos = hrp.Position
		Nav.lastProgressAt = now
		if (hrp.Position - targetPos).Magnitude > 9.5 or not hasClearLineOfSight(char, hrp.Position, targetPos) then
			dispatchAsyncPath(Nav.navGen, hrp.Position, targetPos)
		end
	end
	return false
end

local function walkToBlocking(targetPos, stopRange, maxSeconds, cancelCheck)
	local deadline = os.clock() + (maxSeconds or 20)
	while State.running and os.clock() < deadline do
		if cancelCheck and cancelCheck() then
			stopWalk("BlockingWalk")
			return false
		end
		local _, hum, hrp = getRig()
		if not (hum and hrp) then
			task.wait(0.15)
			continue
		end
		if (hrp.Position - targetPos).Magnitude <= stopRange then
			stopWalk("BlockingWalk")
			return true
		end
		stepWalkTo(targetPos, stopRange, "BlockingWalk", 100)
		task.wait(0.1)
	end
	local _, _, hrp = getRig()
	stopWalk("BlockingWalk")
	return hrp ~= nil and (hrp.Position - targetPos).Magnitude <= stopRange
end

local function getOwnPlot()
	return cacheGet("ownPlot", 2.0, function()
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

local function getPullUpBarMarker()
	return cacheGet("pullUpBarMarker", 2.0, function()
		local plot = getOwnPlot()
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

local function getBenchTargetPosition()
	local barMarker = getPullUpBarMarker()
	if barMarker then
		local pos = barMarker.Position
		return Vector3.new(pos.X, pos.Y + Data.BENCH_RING_Y_OFFSET, pos.Z)
	end
	local plot = getOwnPlot()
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

local function getRollStationPosition()
	return cacheGet("rollStation", 2.0, function()
		local plot = getOwnPlot()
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

local function enforceBenchShiftUnlock(charOverride)
	if not State.unlockBenchShift then
		return
	end
	local char = charOverride or LocalPlayer.Character
	if not char then
		return
	end
	local benchAttr = char:GetAttribute("BenchPress")
	if benchAttr ~= nil and benchAttr ~= false then
		pcall(function()
			ContextActionService:UnbindAction("BenchBlockShift")
		end)
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.AutoRotate = true
		end
	end
end

local function getX2Button()
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local main = playerGui and playerGui:FindFirstChild("Main")
	local frames = main and main:FindFirstChild("Frames")
	local x2Button = frames and frames:FindFirstChild("X2PullUp")
	if x2Button and x2Button:IsA("GuiObject") then
		return x2Button
	end
	return nil
end

local function tryClickX2()
	if not (OnPullUpBar and OnPullUpBar.Value) then
		return
	end
	if PullUpBarX2Active and PullUpBarX2Active.Value then
		return
	end
	local btn = getX2Button()
	if not btn or not btn.Visible then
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

local function ensureX2Hooked()
	local btn = getX2Button()
	if btn and btn ~= State.hookedX2Button then
		State.hookedX2Button = btn
		trackConnection(btn:GetPropertyChangedSignal("Visible"), function()
			if State.running and (State.autoBench or State.masterFarm) and btn.Visible then
				tryClickX2()
			end
		end)
	end
end

local function lookupFoodInfo(foodName)
	if typeof(foodName) ~= "string" or foodName == "" then
		return nil
	end
	if typeof(Mod.FoodConfig) == "table" then
		local getFn = safeGet(Mod.FoodConfig, "Get") or safeGet(Mod.FoodConfig, "Resolve")
		if typeof(getFn) == "function" then
			local ok, food = pcall(getFn, foodName)
			if ok and typeof(food) == "table" and not isSignalLike(food) then
				local r = safeGet(food, "Rarity") or safeGet(food, "Tier")
				if typeof(r) == "string" and r ~= "" then
					Data.foodRarityMap[foodName] = r
					registerRarity(r)
				end
				return food
			end
		end
		local foods = safeGet(Mod.FoodConfig, "Foods")
		if typeof(foods) == "table" then
			local direct = safeGet(foods, foodName)
			if typeof(direct) == "table" and not isSignalLike(direct) then
				local r = safeGet(direct, "Rarity") or safeGet(direct, "Tier")
				if typeof(r) == "string" and r ~= "" then
					Data.foodRarityMap[foodName] = r
					registerRarity(r)
				end
				return direct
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

local function getDiscountedBalutPrice(basePrice)
	local discountVal = PlayerData and PlayerData:FindFirstChild("FoodRollDiscount")
	local level = if discountVal and discountVal:IsA("ValueBase") then discountVal.Value else 1
	if typeof(Mod.FoodRollConfig) == "table" and typeof(Mod.FoodRollConfig.GetPrice) == "function" then
		local ok, res = pcall(Mod.FoodRollConfig.GetPrice, basePrice, level)
		if ok and typeof(res) == "number" then
			return res
		end
	end
	return basePrice
end

local function getBalutToolInfo(tool)
	if not (tool and tool:IsA("Tool") and tool:GetAttribute("SeedTool")) then
		return nil
	end
	local foodName = tool:GetAttribute("FoodName")
	if typeof(foodName) ~= "string" or foodName == "" then
		foodName = tool.Name
	end
	local rarity = Data.foodRarityMap[foodName]
	if not rarity then
		local info = lookupFoodInfo(foodName)
		if typeof(info) == "table" then
			rarity = safeGet(info, "Rarity") or safeGet(info, "Tier")
		end
	end
	if not rarity then
		for _, attrName in ipairs({ "Rarity", "FoodRarity", "Tier" }) do
			local v = tool:GetAttribute(attrName)
			if typeof(v) == "string" and v ~= "" then
				rarity = v
				Data.foodRarityMap[foodName] = v
				break
			end
		end
	end
	rarity = rarity or "Common"
	local rank = getRarityRank(rarity)
	local score = Data.foodScoreMap[foodName] or (rank * 100000000)
	return {
		tool = tool,
		name = foodName,
		rarity = rarity,
		rank = rank,
		score = score,
	}
end

local function pickBestBalutTool()
	local char = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local night = isNightActive()
	local enforceDayMin = not (night and State.throwBestAtNight)
	local minRank = if enforceDayMin then getRarityRank(State.dayMinRarity) else 1
	local bestInfo = nil

	for _, container in ipairs({ char, backpack }) do
		if container then
			for _, child in ipairs(container:GetChildren()) do
				local info = getBalutToolInfo(child)
				if info and info.rank >= minRank then
					if not bestInfo or info.rank > bestInfo.rank or (info.rank == bestInfo.rank and info.score > bestInfo.score) then
						bestInfo = info
					end
				end
			end
		end
	end

	return if bestInfo then bestInfo.tool else nil, bestInfo
end

local function isBalutToolAllowed(tool)
	local info = getBalutToolInfo(tool)
	if not info then
		return false
	end
	local night = isNightActive()
	if night and State.throwBestAtNight then
		return true
	end
	return info.rank >= getRarityRank(State.dayMinRarity)
end

local function syncThrowSkipTimers(shouldSkip)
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

local function stopThrowAnimations()
	local _, hum = getRig()
	if not hum then
		return
	end
	for _, track in ipairs(hum:GetPlayingAnimationTracks()) do
		local nameLower = string.lower(track.Name or "")
		if nameLower:find("throw") or nameLower:find("windup") or nameLower:find("stance") or nameLower:find("release") then
			pcall(function()
				track:Stop(0)
			end)
		end
	end
end

local function resolveClickBox(obj)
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

local function fireGuiButton(obj)
	local clickObj = resolveClickBox(obj)
	for _, candidate in ipairs({ clickObj, obj }) do
		if candidate:IsA("GuiButton") then
			if typeof(firesignal) == "function" then
				pcall(firesignal, candidate.Activated)
				pcall(firesignal, candidate.MouseButton1Click)
			end
			if typeof(getconnections) == "function" then
				for _, sig in ipairs({ candidate.Activated, candidate.MouseButton1Click }) do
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

local function clickGuiTarget(target)
	if not target then
		return
	end
	if target:IsA("GuiButton") then
		fireGuiButton(target)
		return
	end
	for _, desc in ipairs(target:GetDescendants()) do
		if desc:IsA("GuiButton") and desc.Visible then
			fireGuiButton(desc)
			return
		end
	end
	fireGuiButton(target)
end

local function pressEggHatchContinue()
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	local eggGui = playerGui and playerGui:FindFirstChild("EggHatch")
	if eggGui and eggGui:IsA("ScreenGui") and eggGui.Enabled then
		local press = eggGui:FindFirstChild("Press")
		if press and press:IsA("GuiObject") then
			clickGuiTarget(press)
		end
	end
end

local function handleThrowUiCleanup()
	local now = os.clock()
	if now - Timers.revealClick < 0.25 then
		return
	end
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then
		return
	end
	local throwGui = playerGui:FindFirstChild("ThrowGui")
	if State.trueSkipAnim and throwGui then
		local skipBtn = throwGui:FindFirstChild("Skip", true)
		if skipBtn and skipBtn:IsA("GuiObject") and skipBtn.Visible then
			Timers.revealClick = now
			clickGuiTarget(skipBtn)
			return
		end
	end
	local choices = throwGui and throwGui:FindFirstChild("Choices")
	local choicesVisible = choices and choices:IsA("GuiObject") and choices.Visible
	local phase = typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase") or nil
	if not choicesVisible and phase ~= "Reveal" and phase ~= "Landing" then
		return
	end
	local wantThrowAgain = (State.autoThrow or State.masterFarm) and (pickBestBalutTool() ~= nil)
	if not wantThrowAgain and not State.autoGoBack then
		return
	end
	local targetNodeName = if wantThrowAgain then "ThrowAgain" else "GoBack"
	if choicesVisible then
		local node = choices:FindFirstChild(targetNodeName) or choices:FindFirstChild("GoBack")
		if node and node:IsA("GuiObject") and node.Visible then
			Timers.revealClick = now
			clickGuiTarget(node)
			return
		end
	end
	if not wantThrowAgain and State.autoGoBack and choicesVisible then
		local finishName = (typeof(Mod.RemoteConfig) == "table" and typeof(safeGet(Mod.RemoteConfig, "Throw")) == "table" and typeof(safeGet(safeGet(Mod.RemoteConfig, "Throw"), "Finish")) == "table" and safeGet(safeGet(safeGet(Mod.RemoteConfig, "Throw"), "Finish"), "Name")) or "FinishThrow"
		fireRemoteByName(finishName, nil)
		choices.Visible = false
	end
end

local function getThrowPad()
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

local function getThrowLineDirection(pad)
	if typeof(Mod.ThrowWorld) == "table" and typeof(Mod.ThrowWorld.LineDirection) == "function" then
		local ok, dir = pcall(Mod.ThrowWorld.LineDirection, pad)
		if ok and typeof(dir) == "Vector3" then
			return dir
		end
	end
	return pad.CFrame.LookVector
end

local function getThrowPadRearmPoint(pad)
	local dir = getThrowLineDirection(pad)
	local backOffset = (pad.Size.Z * 0.5) + 3.5
	return pad.Position - dir * backOffset
end

local function isOnPad(pad, pos)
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

local function installClientThrowHooks()
	local playerScripts = LocalPlayer:FindFirstChild("PlayerScripts")
	local clientFolder = playerScripts and playerScripts:FindFirstChild("Client")
	if not clientFolder then
		return
	end
	local throwFolder = clientFolder:FindFirstChild("Throw")
	if throwFolder then
		Mod.ThrowInput = safeRequire(throwFolder, "ThrowInput")
		Mod.ThrowTimingBar = safeRequire(throwFolder, "ThrowTimingBar")
		Mod.ThrowRevealChoices = safeRequire(throwFolder, "ThrowRevealChoices") or safeRequire(throwFolder, "ThrowRevealAnimal")
		Mod.ThrowState = safeRequire(throwFolder, "ThrowState")
		Mod.ThrowWorld = safeRequire(throwFolder, "ThrowWorld")
	end
	local settingsFolder = clientFolder:FindFirstChild("Settings")
	if settingsFolder then
		Mod.SkipSetting = safeRequire(settingsFolder, "SkipSetting")
	end

	if typeof(Mod.ThrowInput) == "table" and typeof(Mod.ThrowInput.WaitForPress) == "function" and not Mod.origWaitForPress then
		Mod.origWaitForPress = Mod.ThrowInput.WaitForPress
		Mod.ThrowInput.WaitForPress = function(...)
			local phase = typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase") or nil
			if State.running and (State.autoThrow or State.masterFarm) and phase == "Aiming" then
				if not State.trueSkipAnim then
					task.wait(0.08)
				end
				return true
			end
			if State.running and State.trueSkipAnim and (phase == "Reveal" or phase == "Landing") then
				return true
			end
			return Mod.origWaitForPress(...)
		end
	end

	if typeof(Mod.ThrowTimingBar) == "table" and typeof(Mod.ThrowTimingBar.SectionAt) == "function" and not Mod.origSectionAt then
		Mod.origSectionAt = Mod.ThrowTimingBar.SectionAt
		Mod.ThrowTimingBar.SectionAt = function(progress)
			if State.running and (State.autoThrow or State.masterFarm) then
				return Data.PERFECT_SECTION
			end
			return Mod.origSectionAt(progress)
		end
	end

	if typeof(Mod.ThrowRevealChoices) == "table" and typeof(Mod.ThrowRevealChoices.Wait) == "function" and not Mod.origRevealWait then
		Mod.origRevealWait = Mod.ThrowRevealChoices.Wait
		Mod.ThrowRevealChoices.Wait = function(canThrowAgain)
			if State.running and (State.autoThrow or State.masterFarm or State.autoGoBack) then
				if not State.trueSkipAnim then
					task.wait(0.12)
				end
				local nextTool = pickBestBalutTool()
				if (State.autoThrow or State.masterFarm) and nextTool ~= nil then
					return "again"
				end
				return "back"
			end
			return Mod.origRevealWait(canThrowAgain)
		end
		if typeof(Mod.ThrowRevealChoices.NextFood) == "function" and not Mod.origNextFood then
			Mod.origNextFood = Mod.ThrowRevealChoices.NextFood
			Mod.ThrowRevealChoices.NextFood = function(currentFoodName)
				if State.running and (State.autoThrow or State.masterFarm) then
					local _, bestInfo = pickBestBalutTool()
					if bestInfo then
						return bestInfo.name
					end
				end
				return Mod.origNextFood(currentFoodName)
			end
		end
	end

	if typeof(Mod.SkipSetting) == "table" and not Mod.origSkipPressed then
		Mod.origSkipPressed = Mod.SkipSetting.Pressed
		Mod.origSkipScale = Mod.SkipSetting.Scale
		Mod.SkipSetting.Pressed = function()
			if State.running and State.trueSkipAnim then
				return true
			end
			if typeof(Mod.origSkipPressed) == "function" then
				return Mod.origSkipPressed()
			end
			return false
		end
		Mod.SkipSetting.Scale = function()
			if State.running and State.trueSkipAnim then
				return 100
			end
			if typeof(Mod.origSkipScale) == "function" then
				return Mod.origSkipScale()
			end
			return 1
		end
	end
end

local function syncSkipSetting()
	local shouldSkip = State.trueSkipAnim == true
	if typeof(Mod.SkipSetting) == "table" then
		if shouldSkip and not State.appliedSkip then
			pcall(function()
				if typeof(Mod.SkipSetting.IsEnabled) == "function" then
					State.savedSkipSetting = Mod.SkipSetting.IsEnabled()
				end
			end)
		end
		if shouldSkip ~= State.appliedSkip then
			State.appliedSkip = shouldSkip
			syncThrowSkipTimers(shouldSkip)
			pcall(function()
				if typeof(Mod.SkipSetting.SetEnabled) == "function" then
					Mod.SkipSetting.SetEnabled(if shouldSkip then true else (State.savedSkipSetting == true))
				end
			end)
		end
	elseif shouldSkip ~= State.appliedSkip then
		State.appliedSkip = shouldSkip
		syncThrowSkipTimers(shouldSkip)
	end
end

local function resetVendorSession(sessionKey)
	table.clear(State.vendorPurchasedCounts)
	table.clear(State.vendorInitialStock)
	table.clear(State.vendorSoldOutItems)
	State.vendorNightDone = false
	State.vendorSessionKey = sessionKey or ""
end

local _vendorCache = { part = nil, prompt = nil, at = 0 }
local function findVendorRoot()
	if _vendorCache.part and _vendorCache.prompt and (os.clock() - _vendorCache.at) < 12 then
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

local function shouldBuyVendorFood(food)
	if typeof(food) ~= "table" then
		return false
	end
	if safeGet(food, "RobuxOnly") or safeGet(food, "EventOnly") or safeGet(food, "CreatorOnly") or safeGet(food, "Hidden") then
		return false
	end
	local fname = safeGet(food, "Name")
	if fname and State.vendorSoldOutItems[fname] then
		return false
	end
	if State.vendorBuyMode == "All Affordable" then
		return true
	end
	local minRank = getRarityRank(State.vendorMinRarity)
	local foodRank = getRarityRank(safeGet(food, "Rarity") or safeGet(food, "Tier"))
	return foodRank >= minRank
end

local function shouldBuyShopFood(food)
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
	local starterFood = typeof(Mod.FoodConfig) == "table" and safeGet(Mod.FoodConfig, "STARTER_FOOD")
	if safeGet(food, "Name") == starterFood and State.buyFilterMode ~= "Specific Balut" then
		return false
	end
	if State.buyFilterMode == "All Affordable" then
		return true
	elseif State.buyFilterMode == "Specific Balut" then
		return safeGet(food, "Name") == State.buySpecificBalut
	else
		local minRank = getRarityRank(State.buyMinRarity)
		local foodRank = getRarityRank(safeGet(food, "Rarity") or safeGet(food, "Tier"))
		return foodRank >= minRank
	end
end

local OpenedSantaRefs = setmetatable({}, { __mode = "k" })

local function getSantaGiftsFolder()
	local folderName = (typeof(Mod.SantaConfig) == "table" and safeGet(Mod.SantaConfig, "FOLDER")) or "SantaGifts"
	return Workspace:FindFirstChild(folderName)
end

local function isSantaGiftOpened(part)
	if not part or not part.Parent then
		return true
	end
	if OpenedSantaRefs[part] then
		return true
	end
	local giftId = part:GetAttribute("GiftId")
	if giftId ~= nil and LocalPlayer:GetAttribute("SantaGiftOpened_" .. tostring(giftId)) ~= nil then
		OpenedSantaRefs[part] = true
		return true
	end
	return false
end

local function getSantaGiftLandTime(part)
	local dropAt = part:GetAttribute("DropAt")
	local fallTime = part:GetAttribute("FallTime")
	if typeof(dropAt) == "number" and typeof(fallTime) == "number" then
		return dropAt + fallTime
	end
	return 0
end

local function findSantaPresentTargets(skipped)
	local targets = {}
	local folder = getSantaGiftsFolder()
	if not folder then
		return targets
	end
	local lifetime = (typeof(Mod.SantaConfig) == "table" and safeGet(Mod.SantaConfig, "LIFETIME")) or 45
	local now = Workspace:GetServerTimeNow()
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("BasePart") and (not skipped or not skipped[child]) and not isSantaGiftOpened(child) then
			local landTime = getSantaGiftLandTime(child)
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

local function triggerPrompt(part, prompt)
	if not part or not part.Parent then
		return false
	end
	local p = prompt
	if not p or not p.Parent then
		p = part:FindFirstChildOfClass("ProximityPrompt") or part:FindFirstChildWhichIsA("ProximityPrompt", true)
	end
	if not p or not p.Parent then
		return false
	end
	local holdDur = (typeof(Mod.SantaConfig) == "table" and safeGet(Mod.SantaConfig, "HOLD_DURATION")) or p.HoldDuration or 0.4
	pcall(function()
		p.Enabled = true
		p.RequiresLineOfSight = false
	end)
	if typeof(fireproximityprompt) == "function" then
		pcall(fireproximityprompt, p)
		task.wait(0.12)
	end
	pcall(function()
		p:InputHoldBegin()
	end)
	task.wait(holdDur + 0.15)
	pcall(function()
		p:InputHoldEnd()
	end)
	return true
end

local function collectSantaPresents()
	if State.santaBusy then
		return false
	end
	local _, _, hrp = getRig()
	if not hrp then
		return false
	end
	local skipped = {}
	if #findSantaPresentTargets(skipped) == 0 then
		return false
	end
	State.santaBusy = true
	pcall(function()
		if OnPullUpBar and OnPullUpBar.Value and Mod.StopTraining then
			Mod.StopTraining:FireServer()
			task.wait(0.4)
		end
		local actDist = (typeof(Mod.SantaConfig) == "table" and safeGet(Mod.SantaConfig, "ACTIVATION_DISTANCE")) or 11
		local stopRange = math.max(4.5, actDist - 4.5)
		while State.running and State.autoSantaPresents do
			local _, _, root = getRig()
			if not root then
				break
			end
			local targets = findSantaPresentTargets(skipped)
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
			State.currentAction = "Santa Present"
			local flatDist = ((root.Position - target.part.Position) * Vector3.new(1, 0, 1)).Magnitude
			if flatDist > stopRange then
				walkToBlocking(target.part.Position, stopRange, math.clamp(flatDist / 10 + 12, 14, 40), function()
					return not State.autoSantaPresents or not target.part.Parent or isSantaGiftOpened(target.part)
				end)
			end
			if not State.running or not State.autoSantaPresents or not target.part.Parent or isSantaGiftOpened(target.part) then
				continue
			end
			local waitUntil = target.landTime + 0.15
			while State.running and State.autoSantaPresents and target.part.Parent and not isSantaGiftOpened(target.part) do
				local rem = waitUntil - Workspace:GetServerTimeNow()
				if rem <= 0 then
					break
				end
				task.wait(math.min(0.2, rem))
			end
			_, _, root = getRig()
			if root and target.part.Parent and not isSantaGiftOpened(target.part) then
				if (root.Position - target.part.Position).Magnitude <= actDist + 2.5 then
					for _ = 1, 3 do
						if isSantaGiftOpened(target.part) or not target.part.Parent then
							break
						end
						triggerPrompt(target.part, target.prompt)
						task.wait(0.2)
					end
					if not isSantaGiftOpened(target.part) then
						skipped[target.part] = true
					end
				else
					skipped[target.part] = true
				end
			end
		end
	end)
	State.santaBusy = false
	return true
end

local function claimSantaAndChristmasGifts()
	local simbangStatus = "SimbangGabiStatus"
	local simbangClaim = "SimbangGabiClaim"
	if typeof(Mod.RemoteConfig) == "table" then
		local sg = safeGet(Mod.RemoteConfig, "SimbangGabi")
		if typeof(sg) == "table" then
			local st = safeGet(sg, "GetStatus") or safeGet(sg, "Status")
			local cl = safeGet(sg, "Claim") or safeGet(sg, "ClaimDay")
			if typeof(st) == "table" and typeof(safeGet(st, "Name")) == "string" then
				simbangStatus = safeGet(st, "Name")
			end
			if typeof(cl) == "table" and typeof(safeGet(cl, "Name")) == "string" then
				simbangClaim = safeGet(cl, "Name")
			end
		end
	end
	local okStatus, status = invokeRemoteByName(simbangStatus)
	if okStatus and typeof(status) == "table" then
		local days = safeGet(status, "Days") or safeGet(status, "Tiers") or safeGet(status, "Rewards") or status
		if typeof(days) == "table" then
			for key, entry in pairs(days) do
				local canClaim = false
				local arg = key
				if typeof(entry) == "table" then
					canClaim = (entry.CanClaim == true or entry.Ready == true or entry.Claimable == true or entry.Unlocked == true) and entry.Claimed ~= true
					arg = entry.Day or entry.Index or entry.Id or key
				elseif typeof(entry) == "boolean" then
					canClaim = entry
				end
				if canClaim then
					invokeRemoteByName(simbangClaim, arg)
					task.wait(0.15)
				end
			end
		end
	end
	if NetFolder then
		for _, child in ipairs(NetFolder:GetChildren()) do
			local stripped = child.Name:gsub("^R[FE]/", "")
			local lower = string.lower(stripped)
			if not lower:find("status") and not lower:find("get") then
				if lower:find("aguinaldo") or lower:find("pamasko") or lower:find("carol")
					or ((lower:find("santa") or lower:find("pasko") or lower:find("christmas") or lower:find("xmas") or lower:find("advent"))
						and (lower:find("claim") or lower:find("redeem") or lower:find("open") or lower:find("gift"))) then
					invokeRemoteByName(stripped)
					task.wait(0.15)
				end
			end
		end
	end
	for _, folderName in ipairs({ "ChristmasGifts", "PaskoGifts", "HolidayGifts", "EventGifts" }) do
		local folder = Workspace:FindFirstChild(folderName)
		if folder then
			local _, _, hrp = getRig()
			if hrp then
				for _, item in ipairs(folder:GetChildren()) do
					local part = if item:IsA("BasePart") then item elseif item:IsA("Model") then (item.PrimaryPart or item:FindFirstChildWhichIsA("BasePart")) else nil
					if part and (hrp.Position - part.Position).Magnitude <= 35 then
						local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
						if prompt and prompt.Enabled then
							triggerPrompt(part, prompt)
						end
					end
				end
			end
		end
	end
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

local function discoverUlanRemotes()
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
		if typeof(cDef) == "table" and cDef.Name then
			info.catch = cDef.Name
		end
		if typeof(gDef) == "table" and gDef.Name then
			info.getDrops = gDef.Name
		end
		if typeof(dDef) == "table" and dDef.Name then
			info.drop = dDef.Name
		end
		if typeof(rDef) == "table" and rDef.Name then
			info.caught = rDef.Name
		end
	end
	return info
end

local function registerUlanDrop(id, pos, tierId, landsAt)
	if id == nil or typeof(pos) ~= "Vector3" then
		return
	end
	local lifetime = (typeof(Mod.UlanNgBalutConfig) == "table" and safeGet(Mod.UlanNgBalutConfig, "LIFETIME")) or 16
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
		existing.tierId = tostring(tierId or existing.tierId)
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

local function setupUlanListeners()
	local rem = discoverUlanRemotes()
	local dropEv = NetFolder and (NetFolder:FindFirstChild("RE/" .. rem.drop) or NetFolder:FindFirstChild(rem.drop))
	if dropEv and dropEv:IsA("RemoteEvent") and not HookedUlanRemotes[dropEv] then
		HookedUlanRemotes[dropEv] = true
		trackConnection(dropEv.OnClientEvent, function(id, pos, tierId, landsAt)
			registerUlanDrop(id, pos, tierId, landsAt)
		end)
	end
	local caughtEv = NetFolder and (NetFolder:FindFirstChild("RE/" .. rem.caught) or NetFolder:FindFirstChild(rem.caught))
	if caughtEv and caughtEv:IsA("RemoteEvent") and not HookedUlanRemotes[caughtEv] then
		HookedUlanRemotes[caughtEv] = true
		trackConnection(caughtEv.OnClientEvent, function(id)
			if id ~= nil then
				ActiveUlanDrops[tostring(id)] = nil
			end
		end)
	end
end

local function isUlanEventActive()
	if not State.autoBalutRain then
		return false
	end
	local activeEvents = ReplicatedStorage:FindFirstChild("ActiveEvents")
	if activeEvents and activeEvents:FindFirstChild("UlanNgBalut") then
		return true
	end
	local now = Workspace:GetServerTimeNow()
	for k, drop in pairs(ActiveUlanDrops) do
		if typeof(drop) ~= "table" or now >= drop.goneAt then
			ActiveUlanDrops[k] = nil
		else
			return true
		end
	end
	return false
end

local function stepBalutRain()
	if not State.autoBalutRain then
		return false
	end
	setupUlanListeners()
	local activeEvents = ReplicatedStorage:FindFirstChild("ActiveEvents")
	if not (activeEvents and activeEvents:FindFirstChild("UlanNgBalut")) and next(ActiveUlanDrops) == nil then
		return false
	end
	local _, hum, hrp = getRig()
	if not (hum and hrp) then
		return false
	end
	local rem = discoverUlanRemotes()
	local now = Workspace:GetServerTimeNow()
	local hasAny = false
	for k, drop in pairs(ActiveUlanDrops) do
		if typeof(drop) ~= "table" or now >= drop.goneAt then
			ActiveUlanDrops[k] = nil
		else
			hasAny = true
		end
	end
	local pollInterval = if hasAny then 2.0 else 0.75
	if os.clock() - Timers.ulanPoll >= pollInterval then
		Timers.ulanPoll = os.clock()
		local ok, drops = invokeRemoteByName(rem.getDrops)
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
	local pickupRadius = (typeof(Mod.UlanNgBalutConfig) == "table" and safeGet(Mod.UlanNgBalutConfig, "PICKUP_RADIUS")) or 7
	local serverRadius = (typeof(Mod.UlanNgBalutConfig) == "table" and safeGet(Mod.UlanNgBalutConfig, "SERVER_RADIUS")) or 18
	local catchRadius = math.max(pickupRadius, serverRadius - 2)
	now = Workspace:GetServerTimeNow()
	local clk = os.clock()
	local bestDrop = nil
	local bestScore = math.huge
	for k, drop in pairs(ActiveUlanDrops) do
		if now >= drop.goneAt then
			ActiveUlanDrops[k] = nil
			continue
		end
		local flatDist = ((hrp.Position - drop.pos) * Vector3.new(1, 0, 1)).Magnitude
		local yDiff = math.abs(hrp.Position.Y - drop.pos.Y)
		local priority = ULAN_TIER_PRIORITY[drop.tierId] or 5
		local score = flatDist + (priority * 8)
		if score < bestScore then
			bestScore = score
			bestDrop = drop
		end
		if now >= (drop.landsAt - 0.1) and flatDist <= catchRadius and yDiff < 16 then
			if clk - drop.lastAsk >= 0.25 then
				drop.lastAsk = clk
				drop.askCount += 1
				invokeRemoteByName(rem.catch, drop.rawId)
				if drop.askCount >= 4 then
					ActiveUlanDrops[k] = nil
				end
			end
		end
	end
	if bestDrop then
		State.currentAction = "Balut Rain (" .. bestDrop.tierId .. ")"
		if OnPullUpBar and OnPullUpBar.Value and Mod.StopTraining then
			Mod.StopTraining:FireServer()
		end
		local flatDist = ((hrp.Position - bestDrop.pos) * Vector3.new(1, 0, 1)).Magnitude
		if flatDist > (pickupRadius * 0.65) then
			stepWalkTo(Vector3.new(bestDrop.pos.X, hrp.Position.Y, bestDrop.pos.Z), pickupRadius * 0.65, "BalutRain", 98)
		else
			stopWalk("BalutRain")
		end
		return true
	end
	stopWalk("BalutRain")
	return false
end

local function getActiveAdminOrWorldEvent()
	for _, container in ipairs({ Workspace, ReplicatedStorage }) do
		local activeEv = container:GetAttribute("ActiveEvent") or container:GetAttribute("CurrentEvent")
		if typeof(activeEv) == "string" and activeEv ~= "" and string.lower(activeEv) ~= "none" and activeEv ~= "UlanNgBalut" then
			return activeEv
		end
		for _, flagAttr in ipairs({ "UFOEventActive", "IsUFOEvent", "UFOActive", "DiscoPartyActive", "IsDiscoParty", "DiscoActive", "BudotsActive", "SaluSaloActive" }) do
			if container:GetAttribute(flagAttr) == true then
				return flagAttr
			end
		end
	end
	local repEvents = ReplicatedStorage:FindFirstChild("ActiveEvents")
	if repEvents then
		for _, child in ipairs(repEvents:GetChildren()) do
			if child.Name ~= "UlanNgBalut" then
				return child.Name
			end
		end
	end
	local functional = Workspace:FindFirstChild("Functional")
	local activeEvents = functional and functional:FindFirstChild("ActiveEvents")
	if activeEvents then
		for _, child in ipairs(activeEvents:GetChildren()) do
			if child.Name ~= "UlanNgBalut" then
				return child.Name
			end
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
	return nil
end

local function stepAdminAbuseEvents()
	if not State.autoAdminAbuse then
		return false
	end
	local evName = getActiveAdminOrWorldEvent()
	if not evName then
		stopWalk("AdminEvent")
		return false
	end
	local _, hum, hrp = getRig()
	if not (hum and hrp) then
		return false
	end
	State.currentAction = "Event: " .. evName
	if OnPullUpBar and OnPullUpBar.Value and Mod.StopTraining then
		Mod.StopTraining:FireServer()
		task.wait(0.35)
	end
	local functional = Workspace:FindFirstChild("Functional")
	local activeEvents = functional and functional:FindFirstChild("ActiveEvents")
	local evObj = activeEvents and activeEvents:FindFirstChild(evName)
	if evObj then
		local phase = evObj:GetAttribute("Phase")
		if phase == "Fight" then
			fireRemoteByName(evName, "Throw")
		end
	end
	local targetPos = nil
	local bestDist = math.huge
	local searchRoots = { activeEvents, functional and functional:FindFirstChild("EventAreas"), Workspace }
	for _, rootObj in ipairs(searchRoots) do
		if rootObj then
			for _, obj in ipairs(rootObj:GetDescendants()) do
				pcall(function()
					local lower = string.lower(obj.Name)
					if lower:find("ufo") or lower:find("disco") or lower:find("budots") or lower:find("salusalo") or lower:find("kapre") or lower:find("palayok") or lower:find("kalabaw") or lower:find("event") or lower:find("blindfold") then
						if obj:IsA("ProximityPrompt") and obj.Enabled then
							local parent = obj.Parent
							local part = if parent and parent:IsA("BasePart") then parent elseif parent and parent:IsA("Model") then (parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart")) else nil
							if part then
								local dist = (hrp.Position - part.Position).Magnitude
								if dist <= (obj.MaxActivationDistance or 12) then
									triggerPrompt(part, obj)
								elseif dist < bestDist then
									bestDist = dist
									targetPos = part.Position
								end
							end
						elseif obj:IsA("ClickDetector") then
							local parent = obj.Parent
							local part = if parent and parent:IsA("BasePart") then parent elseif parent and parent:IsA("Model") then (parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart")) else nil
							if part and (hrp.Position - part.Position).Magnitude <= (obj.MaxActivationDistance or 25) and typeof(fireclickdetector) == "function" then
								pcall(fireclickdetector, obj)
							end
						elseif obj:IsA("BasePart") and (lower:find("pad") or lower:find("floor") or lower:find("beam") or lower:find("zone") or lower:find("orb") or lower:find("spot")) then
							local dist = (hrp.Position - obj.Position).Magnitude
							if dist < bestDist then
								bestDist = dist
								targetPos = obj.Position
							end
						end
					end
				end)
			end
			if targetPos then
				break
			end
		end
	end
	if targetPos and bestDist > 4.5 then
		stepWalkTo(targetPos, 4.5, "AdminEvent", 94)
	else
		stopWalk("AdminEvent")
	end
	return true
end

local function stepNightVendor()
	if not (State.autoNightVendor and isNightActive()) then
		State.vendorBusy = false
		stopWalk("NightVendor")
		return false
	end
	if State.vendorNightDone then
		State.vendorBusy = false
		stopWalk("NightVendor")
		return false
	end
	local vendorRoot = findVendorRoot()
	local _, hum, hrp = getRig()
	if not (vendorRoot and hum and hrp) then
		State.vendorBusy = false
		stopWalk("NightVendor")
		return false
	end
	State.vendorBusy = true
	State.currentAction = "Night Vendor"
	if OnPullUpBar and OnPullUpBar.Value and Mod.StopTraining then
		Mod.StopTraining:FireServer()
		task.wait(0.4)
		return true
	end
	local cfgDist = (typeof(Mod.NightMarketConfig) == "table" and safeGet(Mod.NightMarketConfig, "BUY_DISTANCE")) or 45
	local buyDist = math.max(8, cfgDist - 6)
	if (hrp.Position - vendorRoot.Position).Magnitude > buyDist then
		stepWalkTo(vendorRoot.Position, buyDist, "NightVendor", 85)
		return true
	end
	stopWalk("NightVendor")
	if os.clock() - Timers.vendorCheck < 1.2 then
		return true
	end
	Timers.vendorCheck = os.clock()
	local infoOk, vendorInfo = invokeRemoteByName("VendorInfo")
	local unboughtRemaining = 0
	if infoOk and typeof(vendorInfo) == "table" and vendorInfo.Active and typeof(vendorInfo.Items) == "table" then
		local cycleTag = vendorInfo.EndTime or vendorInfo.RefreshTime or vendorInfo.DespawnTime or vendorInfo.SpawnTime or vendorInfo.Seed
		if cycleTag ~= nil then
			local tagStr = "cycle" .. tostring(cycleTag)
			if State.vendorSessionKey ~= "" and State.vendorSessionKey ~= tagStr then
				resetVendorSession(tagStr)
			elseif State.vendorSessionKey == "" then
				State.vendorSessionKey = tagStr
			end
		end
		for _, entry in ipairs(vendorInfo.Items) do
			if not State.running or not State.autoNightVendor or not isNightActive() then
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
			local effectiveRemaining = if rawStock < State.vendorInitialStock[itemName]
				then rawStock
				else math.max(0, rawStock - alreadyBought)
			if effectiveRemaining <= 0 then
				State.vendorSoldOutItems[itemName] = true
				continue
			end
			local food = lookupFoodInfo(itemName)
			local price = tonumber(entry.Price) or (food and tonumber(safeGet(food, "Price"))) or 0
			if food and shouldBuyVendorFood(food) and price > 0 then
				while effectiveRemaining > 0 and getCash() >= price and State.running and State.autoNightVendor and isNightActive() do
					local ok, res = invokeRemoteByName("VendorBuy", itemName)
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
					task.wait(0.15)
				end
				if not State.vendorSoldOutItems[itemName] and effectiveRemaining > 0 then
					unboughtRemaining += 1
				end
			end
		end
	end
	if unboughtRemaining == 0 then
		State.vendorNightDone = true
	end
	State.vendorBusy = false
	return true
end

local function stepBuyBaluts()
	if not State.autoBuyBaluts then
		stopWalk("BuyBalut")
		return false
	end
	local _, hum, hrp = getRig()
	local stationPos = getRollStationPosition()
	if not (hum and hrp and stationPos) then
		return false
	end
	State.currentAction = "Buying Baluts"
	if OnPullUpBar and OnPullUpBar.Value and Mod.StopTraining then
		Mod.StopTraining:FireServer()
		task.wait(0.4)
		return true
	end
	if (hrp.Position - stationPos).Magnitude > Data.ROLL_STATION_RANGE then
		stepWalkTo(stationPos, Data.ROLL_STATION_RANGE, "BuyBalut", 55)
		return true
	end
	stopWalk("BuyBalut")
	local ok, rollResult = false, nil
	if Mod.RollFood then
		ok, rollResult = pcall(function()
			return Mod.RollFood:InvokeServer()
		end)
	else
		ok, rollResult = invokeRemoteByName("RollFood")
	end
	if ok and typeof(rollResult) == "table" and typeof(rollResult.Results) == "table" then
		for slotIndex, slotResult in ipairs(rollResult.Results) do
			if not State.running or not State.autoBuyBaluts then
				break
			end
			if typeof(slotResult) == "table" and not slotResult.Owned and typeof(slotResult.Name) == "string" then
				local food = lookupFoodInfo(slotResult.Name)
				if food and shouldBuyShopFood(food) then
					local price = getDiscountedBalutPrice(safeGet(food, "Price") or 0)
					if getCash() >= price then
						if Mod.BuyRolledFood then
							pcall(function()
								Mod.BuyRolledFood:InvokeServer(slotIndex)
							end)
						else
							invokeRemoteByName("BuyRolledFood", slotIndex)
						end
						task.wait(0.1)
					end
				end
			end
		end
		local pause = (typeof(Mod.FoodRollConfig) == "table" and safeGet(Mod.FoodRollConfig, "AUTO_ROLL_PAUSE")) or 0.8
		task.wait(math.max(0.25, pause * 0.45))
	else
		task.wait(0.4)
	end
	return true
end

local function stepAutoThrow()
	if not State.autoThrow then
		Timers.onPadIdleSince = 0
		Timers.noBalutSince = 0
		State.rearmingPad = false
		stopWalk("Throw")
		stopWalk("ThrowRearm")
		return false
	end
	local char, hum, hrp = getRig()
	if not (char and hum and hrp) then
		return false
	end
	local throwPhase = (typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle"
	if throwPhase ~= "Idle" then
		Timers.onPadIdleSince = 0
		Timers.noBalutSince = 0
		State.rearmingPad = false
		stopWalk("Throw")
		stopWalk("ThrowRearm")
		if State.trueSkipAnim then
			stopThrowAnimations()
		end
		State.currentAction = "Throwing (" .. tostring(throwPhase) .. ")"
		return true
	end
	local heldTool = char:FindFirstChildWhichIsA("Tool")
	if heldTool and heldTool:GetAttribute("SeedTool") and not isBalutToolAllowed(heldTool) then
		hum:UnequipTools()
	end
	local balutTool, balutInfo = pickBestBalutTool()
	if not balutTool then
		Timers.onPadIdleSince = 0
		State.rearmingPad = false
		stopWalk("Throw")
		stopWalk("ThrowRearm")
		if Timers.noBalutSince == 0 then
			Timers.noBalutSince = os.clock()
		end
		return false
	end
	Timers.noBalutSince = 0
	if OnPullUpBar and OnPullUpBar.Value and Mod.StopTraining then
		State.currentAction = "Leaving Bench"
		Mod.StopTraining:FireServer()
		task.wait(0.4)
		return true
	end
	local pad = getThrowPad()
	if not pad then
		return false
	end
	State.currentAction = "Throwing " .. balutInfo.name
	if balutTool.Parent ~= char then
		Timers.onPadIdleSince = 0
		stopWalk("Throw")
		hum:EquipTool(balutTool)
		if isOnPad(pad, hrp.Position) then
			stepWalkTo(getThrowPadRearmPoint(pad), 1.5, "ThrowRearm", 75)
		end
		return true
	end
	if not isOnPad(pad, hrp.Position) then
		Timers.onPadIdleSince = 0
		State.rearmingPad = false
		stopWalk("ThrowRearm")
		stepWalkTo(pad.Position, 2.5, "Throw", 70)
		return true
	end
	stopWalk("Throw")
	if Timers.onPadIdleSince == 0 then
		Timers.onPadIdleSince = os.clock()
	end
	if os.clock() - Timers.onPadIdleSince >= 1.25 or State.rearmingPad then
		State.rearmingPad = true
		stepWalkTo(getThrowPadRearmPoint(pad), 1.5, "ThrowRearm", 75)
	else
		stopWalk("ThrowRearm")
	end
	return true
end

local function stepAutoBench()
	if not State.autoBench then
		stopWalk("Bench")
		return false
	end
	local _, hum, hrp = getRig()
	if not (hum and hrp) then
		return false
	end
	local throwPhase = (typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle"
	if throwPhase ~= "Idle" then
		stopWalk("Bench")
		return false
	end
	State.currentAction = "Bench Press"
	if OnPullUpBar and OnPullUpBar.Value then
		stopWalk("Bench")
		ensureX2Hooked()
		tryClickX2()
		return true
	end
	local target = getBenchTargetPosition()
	if target then
		stepWalkTo(target, 3.5, "Bench", 50)
		return true
	end
	return false
end

local function claimPlaytimeRewards()
	local pingInterval = (typeof(Mod.AFKConfig) == "table" and safeGet(Mod.AFKConfig, "PING_INTERVAL_SECONDS")) or 10
	if os.clock() - Timers.afkPing >= pingInterval then
		Timers.afkPing = os.clock()
		local afkCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "AFK")
		local activeDef = typeof(afkCfg) == "table" and safeGet(afkCfg, "Active")
		local pingName = (typeof(activeDef) == "table" and safeGet(activeDef, "Name")) or "AFKActive"
		fireRemoteByName(pingName)
	end
	if os.clock() - Timers.playtimeCheck < 8 then
		return
	end
	Timers.playtimeCheck = os.clock()
	local ok, status = invokeRemoteByName("GetPlaytimeRewardsStatus")
	if not (ok and typeof(status) == "table" and typeof(status.StartedAt) == "number") then
		return
	end
	local claimedSet = {}
	if typeof(status.ClaimedTiers) == "table" then
		for _, idx in ipairs(status.ClaimedTiers) do
			if typeof(idx) == "number" then
				claimedSet[idx] = true
			end
		end
	end
	local elapsed = if typeof(status.ElapsedSeconds) == "number"
		then status.ElapsedSeconds
		else math.max(0, Workspace:GetServerTimeNow() - status.StartedAt)
	local tiers = (typeof(Mod.PlaytimeRewardsConfig) == "table" and safeGet(Mod.PlaytimeRewardsConfig, "Tiers")) or {}
	if typeof(tiers) == "table" then
		for tierIdx, tierDef in ipairs(tiers) do
			if not claimedSet[tierIdx] then
				local mins = typeof(tierDef) == "table" and safeGet(tierDef, "Minutes")
				local needSec = if typeof(mins) == "number" then (mins * 60) else math.huge
				if elapsed >= needSec then
					invokeRemoteByName("ClaimPlaytimeReward", tierIdx)
					task.wait(0.25)
				end
			end
		end
	end
end

local function claimFreeGifts()
	if os.clock() - Timers.freeGifts < 8 then
		return
	end
	Timers.freeGifts = os.clock()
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
	local ok, status = invokeRemoteByName(statusName)
	if not (ok and typeof(status) == "table") then
		return
	end
	local tiers = status.Tiers or status
	if typeof(tiers) ~= "table" then
		return
	end
	for tierIdx, tierInfo in pairs(tiers) do
		local remaining = if typeof(tierInfo) == "table"
			then (tierInfo.RemainingSeconds or tierInfo.Remaining or 0)
			elseif typeof(tierInfo) == "number" then tierInfo
			else 999
		local idx = if typeof(tierIdx) == "number" then tierIdx else tonumber(tierIdx)
		if remaining <= 0 and idx then
			invokeRemoteByName(spinName, idx)
			task.wait(0.25)
		end
	end
end

local function claimDailyRewards()
	if os.clock() - Timers.dailyRewards < 30 then
		return
	end
	Timers.dailyRewards = os.clock()
	local ok, status = invokeRemoteByName("GetDailyRewardsStatus")
	if ok and typeof(status) == "table" then
		local can = status.CanClaim == true or status.Ready == true or status.Claimable == true or status.Available == true
		if status.ClaimedToday == false and status.Claimed ~= true then
			can = true
		end
		if not can and typeof(status.RemainingSeconds) == "number" and status.RemainingSeconds <= 0 then
			can = true
		end
		if can then
			invokeRemoteByName("ClaimDailyReward")
		end
	end
end

local function claimOfflineEarnings()
	if os.clock() - Timers.offlineEarnings < 25 then
		return
	end
	Timers.offlineEarnings = os.clock()
	local ok, status = invokeRemoteByName("GetOfflineEarningsStatus")
	if ok and typeof(status) == "table" then
		local amount = status.Amount or status.Cash or status.Earnings or status.Value
		if typeof(amount) == "number" and amount <= 0 then
			return
		end
		if status.CanClaim == false then
			return
		end
		invokeRemoteByName("ClaimOfflineEarnings")
	end
end

local function claimIndexRewards()
	if os.clock() - Timers.indexRewards < 25 then
		return
	end
	Timers.indexRewards = os.clock()
	invokeRemoteByName("ClaimAllAnimalRewards")
	local okSt, status = invokeRemoteByName("GetIndexStatus")
	if okSt and typeof(status) == "table" then
		local list = status.Claimable or status.Ready or status.Animals or status.Rewards or status
		if typeof(list) == "table" then
			for key, entry in pairs(list) do
				local can = false
				local id = key
				if typeof(entry) == "boolean" then
					can = entry
				elseif typeof(entry) == "table" then
					can = entry.CanClaim == true or entry.Ready == true or entry.Claimable == true or entry.Completed == true
					id = entry.Id or entry.Name or entry.Animal or key
				end
				if can then
					invokeRemoteByName("ClaimAnimalReward", id)
					task.wait(0.15)
				end
			end
		end
	end
end

local function claimGroupRewards()
	if os.clock() - Timers.groupRewards < 45 then
		return
	end
	Timers.groupRewards = os.clock()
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
	if invokeRemoteByName(statusName) then
		invokeRemoteByName(claimName)
	end
end

local function cleanup()
	restoreExecutorIdentity()
	State.running = false
	State.masterFarm = false
	State.autoThrow = false
	State.autoBench = false
	State.autoBuyBaluts = false
	State.autoNightVendor = false
	State.autoSantaPresents = false
	State.autoSantaGifts = false
	State.autoBalutRain = false
	State.autoAdminAbuse = false
	State.autoEquipPets = false
	State.trueSkipAnim = false
	State.appliedSkip = false
	clearNav()
	syncThrowSkipTimers(false)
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
	local _, hum = getRig()
	if hum then
		hum.WalkSpeed = 16
		hum.JumpPower = 50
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

restoreExecutorIdentity()

local Window = Rayfield:CreateWindow({
	Name = "Balut Hub",
	LoadingTitle = "Balut Hub",
	LoadingSubtitle = "Lightweight Automation",
	Theme = "Ocean",
	ToggleUIKeybind = "K",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "BalutHub",
		FileName = "BalutHub_Clean",
	},
})

local MainTab = Window:CreateTab("Main", 4483362458)
MainTab:CreateSection("Status")
local StatusParagraph = MainTab:CreateParagraph({
	Title = "Live Status",
	Content = "Time: Day | Target: Common | Action: Idle",
})

MainTab:CreateSection("AFK")
MainTab:CreateToggle({
	Name = "Anti-AFK",
	CurrentValue = true,
	Flag = "Main_AntiAFK",
	Callback = function(val)
		State.antiAfk = val
	end,
})

local AutoEquipToggle
local AutoThrowToggle
local AutoBenchToggle
local AutoBuyToggle
local AutoNightVendorToggle
local AutoSantaPresentsToggle
local AutoSantaGiftsToggle
local AutoBalutRainToggle
local AutoAdminAbuseToggle

MainTab:CreateToggle({
	Name = "Master AFK Farm",
	CurrentValue = false,
	Flag = "Main_MasterAFK",
	Callback = function(val)
		State.masterFarm = val
		if val then
			if AutoEquipToggle then AutoEquipToggle:Set(true) end
			if AutoThrowToggle then AutoThrowToggle:Set(true) end
			if AutoBenchToggle then AutoBenchToggle:Set(true) end
			if AutoBuyToggle then AutoBuyToggle:Set(true) end
			if AutoNightVendorToggle then AutoNightVendorToggle:Set(true) end
			if AutoSantaPresentsToggle then AutoSantaPresentsToggle:Set(true) end
			if AutoSantaGiftsToggle then AutoSantaGiftsToggle:Set(true) end
			if AutoBalutRainToggle then AutoBalutRainToggle:Set(true) end
			if AutoAdminAbuseToggle then AutoAdminAbuseToggle:Set(true) end
		else
			if AutoThrowToggle then AutoThrowToggle:Set(false) end
			if AutoBenchToggle then AutoBenchToggle:Set(false) end
			if AutoBuyToggle then AutoBuyToggle:Set(false) end
			State.currentAction = "Idle"
		end
	end,
})

MainTab:CreateSection("Pets")
AutoEquipToggle = MainTab:CreateToggle({
	Name = "Auto Equip Best Pets",
	CurrentValue = false,
	Flag = "Main_AutoEquipPets",
	Callback = function(val)
		State.autoEquipPets = val
		if val then
			Timers.equipPets = os.clock()
			local equipBestName = (typeof(Mod.RemoteConfig) == "table" and typeof(safeGet(Mod.RemoteConfig, "Animals")) == "table" and typeof(safeGet(safeGet(Mod.RemoteConfig, "Animals"), "EquipBestAnimals")) == "table" and safeGet(safeGet(safeGet(Mod.RemoteConfig, "Animals"), "EquipBestAnimals"), "Name")) or "EquipBestAnimals"
			fireRemoteByName(equipBestName)
		end
	end,
})

MainTab:CreateSlider({
	Name = "Auto Equip Interval",
	Range = { 5, 120 },
	Increment = 5,
	Suffix = "s",
	CurrentValue = 20,
	Flag = "Main_EquipInterval",
	Callback = function(val)
		State.equipInterval = val
	end,
})

local ThrowBenchTab = Window:CreateTab("Throw & Bench", 4483362458)
ThrowBenchTab:CreateSection("Auto Throw")
AutoThrowToggle = ThrowBenchTab:CreateToggle({
	Name = "Auto Throw",
	CurrentValue = false,
	Flag = "Throw_AutoThrow",
	Callback = function(val)
		State.autoThrow = val
		Timers.onPadIdleSince = 0
		Timers.noBalutSince = 0
		if not val then
			stopWalk("Throw")
			stopWalk("ThrowRearm")
		end
	end,
})

ThrowBenchTab:CreateToggle({
	Name = "Throw Best Balut at Night",
	CurrentValue = true,
	Flag = "Throw_BestAtNight",
	Callback = function(val)
		State.throwBestAtNight = val
	end,
})

ThrowBenchTab:CreateDropdown({
	Name = "Day Minimum Rarity",
	Options = Data.RARITY_ORDER,
	CurrentOption = { "Common" },
	MultipleOptions = false,
	Flag = "Throw_DayMinRarity",
	Callback = function(opt)
		local selected = if typeof(opt) == "table" then opt[1] else opt
		if typeof(selected) == "string" then
			State.dayMinRarity = selected
		end
	end,
})

ThrowBenchTab:CreateToggle({
	Name = "Auto Go Back After Throw",
	CurrentValue = true,
	Flag = "Throw_AutoGoBack",
	Callback = function(val)
		State.autoGoBack = val
	end,
})

ThrowBenchTab:CreateToggle({
	Name = "True Skip Animation",
	CurrentValue = false,
	Flag = "Throw_TrueSkipAnim",
	Callback = function(val)
		State.trueSkipAnim = val
		syncSkipSetting()
		if val then
			stopThrowAnimations()
		end
	end,
})

ThrowBenchTab:CreateSection("Auto Bench")
AutoBenchToggle = ThrowBenchTab:CreateToggle({
	Name = "Auto Bench Press",
	CurrentValue = false,
	Flag = "Bench_AutoBench",
	Callback = function(val)
		State.autoBench = val
		if val then
			ensureX2Hooked()
			tryClickX2()
		else
			stopWalk("Bench")
			if OnPullUpBar and OnPullUpBar.Value and Mod.StopTraining then
				pcall(function()
					Mod.StopTraining:FireServer()
				end)
			end
		end
	end,
})

ThrowBenchTab:CreateToggle({
	Name = "Unlock Shift-Lock on Bench",
	CurrentValue = true,
	Flag = "Bench_UnlockShift",
	Callback = function(val)
		State.unlockBenchShift = val
		if val then
			enforceBenchShiftUnlock()
		end
	end,
})

local BuyTab = Window:CreateTab("Buy", 4483362458)
BuyTab:CreateSection("Balut Shop")
AutoBuyToggle = BuyTab:CreateToggle({
	Name = "Auto Buy Baluts",
	CurrentValue = false,
	Flag = "Buy_AutoBuyBaluts",
	Callback = function(val)
		State.autoBuyBaluts = val
		if not val then
			stopWalk("BuyBalut")
		end
	end,
})

BuyTab:CreateDropdown({
	Name = "Buy Filter Mode",
	Options = { "Minimum Rarity", "Specific Balut", "All Affordable" },
	CurrentOption = { "Minimum Rarity" },
	MultipleOptions = false,
	Flag = "Buy_FilterMode",
	Callback = function(opt)
		local selected = if typeof(opt) == "table" then opt[1] else opt
		if typeof(selected) == "string" then
			State.buyFilterMode = selected
		end
	end,
})

BuyTab:CreateDropdown({
	Name = "Minimum Rarity to Buy",
	Options = Data.RARITY_ORDER,
	CurrentOption = { "Rare" },
	MultipleOptions = false,
	Flag = "Buy_MinRarity",
	Callback = function(opt)
		local selected = if typeof(opt) == "table" then opt[1] else opt
		if typeof(selected) == "string" then
			State.buyMinRarity = selected
		end
	end,
})

BuyTab:CreateDropdown({
	Name = "Specific Balut",
	Options = Data.buyableBalutNames,
	CurrentOption = { Data.buyableBalutNames[1] or "Balut" },
	MultipleOptions = false,
	Flag = "Buy_SpecificBalut",
	Callback = function(opt)
		local selected = if typeof(opt) == "table" then opt[1] else opt
		if typeof(selected) == "string" then
			State.buySpecificBalut = selected
		end
	end,
})

local EventsTab = Window:CreateTab("Events", 4483362458)
EventsTab:CreateSection("Night Vendor")
AutoNightVendorToggle = EventsTab:CreateToggle({
	Name = "Auto Night Vendor",
	CurrentValue = false,
	Flag = "Events_NightVendor",
	Callback = function(val)
		State.autoNightVendor = val
		if val then
			resetVendorSession("toggle_" .. tostring(math.floor(os.clock())))
		else
			State.vendorBusy = false
			stopWalk("NightVendor")
		end
	end,
})

EventsTab:CreateDropdown({
	Name = "Night Vendor Buy Mode",
	Options = { "All Affordable", "Minimum Rarity" },
	CurrentOption = { "All Affordable" },
	MultipleOptions = false,
	Flag = "Events_NightVendorMode",
	Callback = function(opt)
		local selected = if typeof(opt) == "table" then opt[1] else opt
		if typeof(selected) == "string" then
			State.vendorBuyMode = selected
		end
	end,
})

EventsTab:CreateDropdown({
	Name = "Night Vendor Minimum Rarity",
	Options = Data.RARITY_ORDER,
	CurrentOption = { "Rare" },
	MultipleOptions = false,
	Flag = "Events_NightVendorMinRarity",
	Callback = function(opt)
		local selected = if typeof(opt) == "table" then opt[1] else opt
		if typeof(selected) == "string" then
			State.vendorMinRarity = selected
		end
	end,
})

EventsTab:CreateSection("Christmas Events")
AutoSantaPresentsToggle = EventsTab:CreateToggle({
	Name = "Auto Santa Presents (Walk & Open)",
	CurrentValue = false,
	Flag = "Events_SantaPresents",
	Callback = function(val)
		State.autoSantaPresents = val
		if not val then
			State.santaBusy = false
			stopWalk("BlockingWalk")
		end
	end,
})

AutoSantaGiftsToggle = EventsTab:CreateToggle({
	Name = "Auto Santa & Christmas Gifts",
	CurrentValue = false,
	Flag = "Events_SantaGifts",
	Callback = function(val)
		State.autoSantaGifts = val
		if val then
			task.spawn(function()
				pcall(claimSantaAndChristmasGifts)
			end)
		end
	end,
})

EventsTab:CreateSection("Admin Abuse Events")
AutoBalutRainToggle = EventsTab:CreateToggle({
	Name = "Auto Balut Rain Pickup",
	CurrentValue = false,
	Flag = "Events_BalutRain",
	Callback = function(val)
		State.autoBalutRain = val
		if not val then
			stopWalk("BalutRain")
		end
	end,
})

AutoAdminAbuseToggle = EventsTab:CreateToggle({
	Name = "Auto Admin & Live Event Collectors",
	CurrentValue = false,
	Flag = "Events_AdminAbuse",
	Callback = function(val)
		State.autoAdminAbuse = val
		if not val then
			stopWalk("AdminEvent")
		end
	end,
})

EventsTab:CreateSection("Other Events")
EventsTab:CreateToggle({
	Name = "Auto Claim Playtime Rewards",
	CurrentValue = false,
	Flag = "Events_PlaytimeRewards",
	Callback = function(val)
		State.autoPlaytimeRewards = val
	end,
})

EventsTab:CreateToggle({
	Name = "Auto Spin Free Gifts",
	CurrentValue = false,
	Flag = "Events_FreeGifts",
	Callback = function(val)
		State.autoFreeGifts = val
	end,
})

EventsTab:CreateToggle({
	Name = "Auto Claim Daily Rewards",
	CurrentValue = false,
	Flag = "Events_DailyRewards",
	Callback = function(val)
		State.autoDailyRewards = val
	end,
})

EventsTab:CreateToggle({
	Name = "Auto Claim Offline Earnings",
	CurrentValue = false,
	Flag = "Events_OfflineEarnings",
	Callback = function(val)
		State.autoOfflineEarnings = val
	end,
})

EventsTab:CreateToggle({
	Name = "Auto Claim Animal Index Rewards",
	CurrentValue = false,
	Flag = "Events_IndexRewards",
	Callback = function(val)
		State.autoIndexRewards = val
	end,
})

EventsTab:CreateToggle({
	Name = "Auto Claim Group Rewards",
	CurrentValue = false,
	Flag = "Events_GroupRewards",
	Callback = function(val)
		State.autoGroupRewards = val
	end,
})

EventsTab:CreateToggle({
	Name = "Keep Lucky Throw ON",
	CurrentValue = false,
	Flag = "Events_LuckyThrow",
	Callback = function(val)
		State.autoLuckyThrow = val
		if val and LocalPlayer:GetAttribute("LuckyThrowOn") ~= true then
			fireRemoteByName("SetLuckyThrow", true)
		end
	end,
})

local SettingsTab = Window:CreateTab("Settings", 4483362458)
SettingsTab:CreateSection("Movement & UI")
SettingsTab:CreateSlider({
	Name = "WalkSpeed",
	Range = { 16, 120 },
	Increment = 1,
	Suffix = " studs/s",
	CurrentValue = 16,
	Flag = "Settings_WalkSpeed",
	Callback = function(val)
		State.walkSpeed = val
		State.customWalkSpeedActive = (val ~= 16)
		local _, hum = getRig()
		if hum then
			hum.WalkSpeed = val
		end
	end,
})

SettingsTab:CreateSlider({
	Name = "JumpPower",
	Range = { 50, 200 },
	Increment = 5,
	Suffix = "",
	CurrentValue = 50,
	Flag = "Settings_JumpPower",
	Callback = function(val)
		State.jumpPower = val
		State.customJumpPowerActive = (val ~= 50)
		local _, hum = getRig()
		if hum then
			hum.UseJumpPower = true
			hum.JumpPower = val
		end
	end,
})

SettingsTab:CreateButton({
	Name = "Destroy UI",
	Callback = cleanup,
})

installClientThrowHooks()
setupUlanListeners()
ensureX2Hooked()

trackConnection(LocalPlayer.Idled, function()
	if State.running and State.antiAfk then
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new())
		end)
		local afkCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "AFK")
		local activeDef = typeof(afkCfg) == "table" and safeGet(afkCfg, "Active")
		local pingName = (typeof(activeDef) == "table" and safeGet(activeDef, "Name")) or "AFKActive"
		fireRemoteByName(pingName)
	end
end)

if OnPullUpBar then
	trackConnection(OnPullUpBar.Changed, function()
		if OnPullUpBar.Value then
			stopWalk("Bench")
			if State.autoBench or State.masterFarm then
				ensureX2Hooked()
				tryClickX2()
			end
		end
	end)
end

if PullUpBarX2Active then
	trackConnection(PullUpBarX2Active.Changed, function()
		if not PullUpBarX2Active.Value and (State.autoBench or State.masterFarm) then
			tryClickX2()
		end
	end)
end

trackConnection(Workspace:GetAttributeChangedSignal("IsNight"), function()
	if isNightActive() then
		resetVendorSession("night_" .. tostring(math.floor(os.clock())))
	else
		State.vendorBusy = false
		State.vendorNightDone = false
		table.clear(State.vendorPurchasedCounts)
		table.clear(State.vendorInitialStock)
		table.clear(State.vendorSoldOutItems)
		stopWalk("NightVendor")
	end
end)

local function bindCharacter(char)
	if not char then
		return
	end
	trackConnection(char:GetAttributeChangedSignal("BenchPress"), function()
		task.defer(function()
			if State.running then
				enforceBenchShiftUnlock(char)
			end
		end)
	end)
	enforceBenchShiftUnlock(char)
	local hum = char:WaitForChild("Humanoid", 5)
	if hum then
		if State.customWalkSpeedActive then
			hum.WalkSpeed = State.walkSpeed
		end
		if State.customJumpPowerActive then
			hum.UseJumpPower = true
			hum.JumpPower = State.jumpPower
		end
	end
end

if LocalPlayer.Character then
	bindCharacter(LocalPlayer.Character)
end

trackConnection(LocalPlayer.CharacterAdded, function(newChar)
	table.clear(Cache)
	clearNav()
	Timers.onPadIdleSince = 0
	Timers.noBalutSince = 0
	bindCharacter(newChar)
end)

task.spawn(function()
	restoreExecutorIdentity()
	local lastStatus = ""
	while State.running do
		local night = isNightActive()
		local timeLabel = if night then "Night" else "Day"
		local _, bestInfo = pickBestBalutTool()
		local targetLabel = if (night and State.throwBestAtNight)
			then (if bestInfo then ("Best (" .. bestInfo.rarity .. ")") else "Best")
			else State.dayMinRarity
		local statusText = string.format("Time: %s | Target: %s | Action: %s", timeLabel, targetLabel, State.currentAction)
		if statusText ~= lastStatus then
			lastStatus = statusText
			pcall(function()
				StatusParagraph:Set({
					Title = "Live Status",
					Content = statusText,
				})
			end)
		end
		task.wait(0.35)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	local masterCycle = { "Bench", "Buy", "Throw" }
	local cycleIdx = 1
	local phaseStartedAt = os.clock()

	while State.running do
		syncSkipSetting()
		handleThrowUiCleanup()
		if State.trueSkipAnim then
			pcall(pressEggHatchContinue)
		end

		local _, hum = getRig()
		if hum then
			if State.customWalkSpeedActive and hum.WalkSpeed ~= State.walkSpeed then
				hum.WalkSpeed = State.walkSpeed
			end
			if State.customJumpPowerActive and hum.JumpPower ~= State.jumpPower then
				hum.UseJumpPower = true
				hum.JumpPower = State.jumpPower
			end
		end

		if State.autoEquipPets and os.clock() - Timers.equipPets >= State.equipInterval then
			Timers.equipPets = os.clock()
			local equipBestName = (typeof(Mod.RemoteConfig) == "table" and typeof(safeGet(Mod.RemoteConfig, "Animals")) == "table" and typeof(safeGet(safeGet(Mod.RemoteConfig, "Animals"), "EquipBestAnimals")) == "table" and safeGet(safeGet(safeGet(Mod.RemoteConfig, "Animals"), "EquipBestAnimals"), "Name")) or "EquipBestAnimals"
			fireRemoteByName(equipBestName)
		end

		if State.autoSantaGifts and os.clock() - Timers.santaClaims >= 12 then
			Timers.santaClaims = os.clock()
			pcall(claimSantaAndChristmasGifts)
		end
		if State.autoPlaytimeRewards then
			pcall(claimPlaytimeRewards)
		end
		if State.autoFreeGifts then
			pcall(claimFreeGifts)
		end
		if State.autoDailyRewards then
			pcall(claimDailyRewards)
		end
		if State.autoOfflineEarnings then
			pcall(claimOfflineEarnings)
		end
		if State.autoIndexRewards then
			pcall(claimIndexRewards)
		end
		if State.autoGroupRewards then
			pcall(claimGroupRewards)
		end
		if State.autoLuckyThrow and LocalPlayer:GetAttribute("LuckyThrowOn") ~= true then
			fireRemoteByName("SetLuckyThrow", true)
		end

		local worked = false

		if State.autoSantaPresents and not worked then
			if #findSantaPresentTargets() > 0 then
				local ok, didSanta = pcall(collectSantaPresents)
				if ok and didSanta then
					worked = true
				end
			end
		end

		if State.autoBalutRain and not worked then
			if isUlanEventActive() then
				local ok, didRain = pcall(stepBalutRain)
				if ok and didRain then
					worked = true
				end
			end
		end

		if State.autoNightVendor and isNightActive() and not State.vendorNightDone and not worked then
			local ok, didVendor = pcall(stepNightVendor)
			if ok and didVendor then
				worked = true
			end
		end

		if State.autoAdminAbuse and not worked then
			local ok, didAdmin = pcall(stepAdminAbuseEvents)
			if ok and didAdmin then
				worked = true
			end
		end

		if not worked then
			if State.masterFarm then
				if isNightActive() and State.autoThrow then
					local okThrow, didThrow = pcall(stepAutoThrow)
					if okThrow and didThrow then
						worked = true
					elseif State.autoBench then
						local okBench, didBench = pcall(stepAutoBench)
						if okBench and didBench then
							worked = true
						end
					end
				else
					local now = os.clock()
					local phase = masterCycle[cycleIdx]
					local phaseDuration = if phase == "Bench" then 45 elseif phase == "Buy" then 15 else 25
					local throwPhase = (typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle"
					if now - phaseStartedAt >= phaseDuration and (phase ~= "Throw" or throwPhase == "Idle") then
						cycleIdx = (cycleIdx % #masterCycle) + 1
						phaseStartedAt = now
						phase = masterCycle[cycleIdx]
					end
					if phase == "Throw" then
						local okThrow, didThrow = pcall(stepAutoThrow)
						if okThrow and didThrow then
							worked = true
						else
							cycleIdx = 1
							phaseStartedAt = now
							local okBench, didBench = pcall(stepAutoBench)
							if okBench and didBench then
								worked = true
							end
						end
					elseif phase == "Buy" then
						local okBuy, didBuy = pcall(stepBuyBaluts)
						if okBuy and didBuy then
							worked = true
						end
					else
						local okBench, didBench = pcall(stepAutoBench)
						if okBench and didBench then
							worked = true
						end
					end
				end
			else
				if State.autoThrow then
					local okThrow, didThrow = pcall(stepAutoThrow)
					if okThrow and didThrow then
						worked = true
					end
				end
				if not worked and State.autoBuyBaluts then
					local okBuy, didBuy = pcall(stepBuyBaluts)
					if okBuy and didBuy then
						worked = true
					end
				end
				if not worked and State.autoBench then
					local okBench, didBench = pcall(stepAutoBench)
					if okBench and didBench then
						worked = true
					end
				end
			end
		end

		if not worked and not (OnPullUpBar and OnPullUpBar.Value) then
			State.currentAction = "Idle"
		end

		task.wait(if Nav.active then 0.1 else 0.2)
	end
end)

task.defer(function()
	restoreExecutorIdentity()
	if State.running then
		pcall(function()
			Rayfield:LoadConfiguration()
		end)
		syncSkipSetting()
		enforceBenchShiftUnlock()
	end
end)

return {
	loaded = true,
}