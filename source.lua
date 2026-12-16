local env = typeof(getfenv) == "function" and getfenv() or nil
local genv = typeof(getgenv) == "function" and getgenv() or nil
local synLib = (genv and genv.syn) or (_G and _G.syn)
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
	LoadingSubtitle = "Lightweight Automation",
	Theme = "Ocean",
	ToggleUIKeybind = "K",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "BalutHub",
		FileName = "BalutHub_Config",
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
	antiAfkEnabled = true,
	autoEquipPetsEnabled = false,
	petsDirty = true,
	autoThrowEnabled = false,
	dayMinRarity = "Common",
	autoGoBackEnabled = true,
	skipThrowEnabled = false,
	appliedSkipActive = false,
	savedSkipSetting = nil,
	rearmingThrowPad = false,
	autoRollEnabled = false,
	autoBenchEnabled = false,
	autoBuyBalutsEnabled = false,
	buyMinRarity = "Rare",
	buyTargetBalut = "Any (Use Rarity)",
	autoVendorsEnabled = false,
	autoNightVendorEnabled = false,
	vendorMinRarity = "Rare",
	vendorTargetItem = "All Affordable",
	vendorBusy = false,
	vendorNightDone = false,
	vendorSessionKey = "",
	vendorPurchasedCounts = {},
	vendorInitialStock = {},
	vendorSoldOutItems = {},
	regularVendorCooldowns = {},
	autoSantaPresentsEnabled = false,
	autoSantaGiftsEnabled = false,
	christmasBusy = false,
	autoBalutRainEnabled = false,
	autoLiveEventsEnabled = false,
	walkSpeed = 16,
	jumpPower = 50,
	currentAction = "Idle",
	hookedButton = nil,
}

local Timers = {
	x2Trigger = 0,
	equipBest = 0,
	afkPing = 0,
	afkClaim = 0,
	onPadIdleSince = 0,
	revealClick = 0,
	nightVendorCheck = 0,
	regularVendorCheck = 0,
	santaWorld = 0,
	santaClaims = 0,
	ulanPoll = 0,
	liveEventScan = 0,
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
	restoreExecutorIdentity()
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

local Mod = {
	RequestX2 = NetFolder:FindFirstChild("RE/RequestPullUpBarX2Boost"),
	StopTraining = NetFolder:FindFirstChild("RE/RequestPullUpBarStopTraining"),
	RollFood = NetFolder:FindFirstChild("RF/RollFood"),
	BuyRolledFood = NetFolder:FindFirstChild("RF/BuyRolledFood"),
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

local Data = {
	PERFECT_SECTION = 7,
	BENCH_RING_Y_OFFSET = -5.17,
	X2_RETRY_DELAY = 1,
	X2_COOLDOWN_TOLERANCE = 0.25,
	ROLL_STATION_RANGE = 10,
	BALUT_RARITY_ORDER = table.clone(BALUT_CANONICAL_RARITIES),
	BALUT_RARITY_RANK = {},
	BALUT_RARITY_RANK_LOWER = {},
	BUY_TARGET_OPTIONS = { "Any (Use Rarity)", "Balut" },
	VENDOR_TARGET_OPTIONS = { "All Affordable", "Admin Balut" },
	foodScoreMap = {},
	foodRarityMap = {},
	foodPriceMap = {},
	buyableBalutNames = { "Balut" },
	vendorBalutNames = { "Admin Balut" },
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

	for idx, rarityName in ipairs(Data.BALUT_RARITY_ORDER) do
		Data.BALUT_RARITY_RANK[rarityName] = idx
		Data.BALUT_RARITY_RANK_LOWER[string.lower(rarityName)] = idx
	end
end

local function rebuildTargetOptions()
	table.clear(Data.BUY_TARGET_OPTIONS)
	table.insert(Data.BUY_TARGET_OPTIONS, "Any (Use Rarity)")
	for _, name in ipairs(Data.buyableBalutNames) do
		table.insert(Data.BUY_TARGET_OPTIONS, name)
	end

	table.clear(Data.VENDOR_TARGET_OPTIONS)
	table.insert(Data.VENDOR_TARGET_OPTIONS, "All Affordable")
	local seen = {}
	for _, name in ipairs(Data.vendorBalutNames) do
		if not seen[name] then
			seen[name] = true
			table.insert(Data.VENDOR_TARGET_OPTIONS, name)
		end
	end
	for _, name in ipairs(Data.buyableBalutNames) do
		if not seen[name] then
			seen[name] = true
			table.insert(Data.VENDOR_TARGET_OPTIONS, name)
		end
	end
end

rebuildBalutRarityTables()
rebuildTargetOptions()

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

local function parseConfigTable(modName, cfg)
	if typeof(cfg) ~= "table" or isSignalLike(cfg) then
		return
	end
	local lower = string.lower(modName)

	if lower:find("food") and not lower:find("roll") then
		local order = safeGet(cfg, "RarityOrder") or safeGet(cfg, "Rarities") or safeGet(cfg, "RARITIES") or safeGet(cfg, "RarityList")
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
						if not safeGet(food, "EventOnly") and not safeGet(food, "CreatorOnly") and not safeGet(food, "Hidden") and (typeof(fprice) == "number" and fprice > 0) then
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

	if lower:find("nightmarket") or lower:find("vendor") or lower:find("merchant") or lower:find("shop") then
		local items = safeGet(cfg, "Items") or safeGet(cfg, "Stock") or safeGet(cfg, "Catalog")
		if typeof(items) == "table" then
			local newVendor = {}
			for key, item in pairs(items) do
				if typeof(item) == "table" and not isSignalLike(item) then
					local iname = safeGet(item, "Name") or (typeof(key) == "string" and key or nil)
					local iprice = safeGet(item, "Price") or safeGet(item, "Cost")
					if typeof(iname) == "string" and iname ~= "" then
						if not safeGet(item, "Hidden") and (typeof(iprice) == "number" and iprice > 0) then
							addUniqueString(newVendor, iname)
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
	end

	if lower:find("throwconfig") then
		local sections = safeGet(cfg, "TIMING_SECTIONS")
		if typeof(sections) == "table" and #sections > 0 then
			Data.PERFECT_SECTION = #sections
		end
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

	rebuildBalutRarityTables()
	rebuildTargetOptions()
end

local function refreshDropdownOptions()
	restoreExecutorIdentity()
	pcall(function()
		if UI.dropdowns.dayMinRarity and typeof(UI.dropdowns.dayMinRarity.Refresh) == "function" then
			UI.dropdowns.dayMinRarity:Refresh(Data.BALUT_RARITY_ORDER)
		end
		if UI.dropdowns.buyMinRarity and typeof(UI.dropdowns.buyMinRarity.Refresh) == "function" then
			UI.dropdowns.buyMinRarity:Refresh(Data.BALUT_RARITY_ORDER)
		end
		if UI.dropdowns.buyTargetBalut and typeof(UI.dropdowns.buyTargetBalut.Refresh) == "function" then
			UI.dropdowns.buyTargetBalut:Refresh(Data.BUY_TARGET_OPTIONS)
		end
		if UI.dropdowns.vendorMinRarity and typeof(UI.dropdowns.vendorMinRarity.Refresh) == "function" then
			UI.dropdowns.vendorMinRarity:Refresh(Data.BALUT_RARITY_ORDER)
		end
		if UI.dropdowns.vendorTargetItem and typeof(UI.dropdowns.vendorTargetItem.Refresh) == "function" then
			UI.dropdowns.vendorTargetItem:Refresh(Data.VENDOR_TARGET_OPTIONS)
		end
	end)
end

local StatusParagraph
do
	restoreExecutorIdentity()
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
	if text == lastStatusText and (now - lastStatusUpdate) < 0.75 then
		return
	end
	if (now - lastStatusUpdate) < 0.08 then
		return
	end
	lastStatusText = text
	lastStatusUpdate = now
	restoreExecutorIdentity()
	pcall(function()
		StatusParagraph:Set({
			Title = "Live Status",
			Content = text,
		})
	end)
end

local Fn = {}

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
	local attr = Workspace:GetAttribute("IsNight")
	if typeof(attr) == "boolean" then
		return attr
	end
	local clock = Lighting.ClockTime
	return clock >= 18 or clock < 6
end

function Fn.updateStatusReadout(actionOverride)
	if actionOverride then
		State.currentAction = actionOverride
	end
	local isNight = Fn.isNightActive()
	local timeLabel = if isNight then "Night" else "Day"
	local targetLabel = if isNight then "Best Available" else tostring(State.dayMinRarity)
	setLiveStatus(string.format("Time: %s | Target: %s | Action: %s", timeLabel, targetLabel, tostring(State.currentAction)))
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

function Fn.fireProximityPrompt(prompt)
	if not prompt or not prompt.Parent then
		return
	end
	local hold = 0.45
	pcall(function()
		prompt.Enabled = true
		prompt.RequiresLineOfSight = false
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
			if not (character and humanoid and root and humanoid.Health > 0 and not root.Anchored) then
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
		task.wait(0.05)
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

function Fn.bindCharacterWatchers(character)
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
			Fn.applyPlayerMovementStats(character)
		end
	end)
end

function Fn.applyPlayerMovementStats(charOverride)
	local character = charOverride or LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	if State.walkSpeed > 16 then
		humanoid.WalkSpeed = State.walkSpeed
	end
	if State.jumpPower > 50 then
		humanoid.UseJumpPower = true
		humanoid.JumpPower = State.jumpPower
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
	if typeof(Mod.FoodConfig) == "table" then
		local getFn = safeGet(Mod.FoodConfig, "Get")
		if typeof(getFn) == "function" then
			local ok, food = pcall(getFn, foodName)
			if ok and typeof(food) == "table" and not isSignalLike(food) then
				local r = safeGet(food, "Rarity") or safeGet(food, "Tier")
				if typeof(r) == "string" and r ~= "" then
					Data.foodRarityMap[foodName] = r
					registerBalutRarity(r)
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
					registerBalutRarity(r)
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

function Fn.shouldBuyRolledFood(food, fallbackName)
	if typeof(food) ~= "table" then
		return false
	end
	if safeGet(food, "EventOnly") or safeGet(food, "CreatorOnly") or safeGet(food, "Hidden") then
		return false
	end
	local rawPrice = safeGet(food, "Price")
	local price = if typeof(rawPrice) == "number" then rawPrice else 0
	if price <= 0 then
		return false
	end
	local fname = safeGet(food, "Name") or fallbackName
	local specificTarget = State.buyTargetBalut
	if specificTarget ~= "Any (Use Rarity)" then
		return fname == specificTarget
	end
	local starterFood = typeof(Mod.FoodConfig) == "table" and safeGet(Mod.FoodConfig, "STARTER_FOOD")
	if fname ~= nil and fname == starterFood and State.buyMinRarity ~= "Common" then
		return false
	end
	local minRank = Fn.getBalutRarityRank(State.buyMinRarity)
	local foodRank = Fn.getBalutRarityRank(safeGet(food, "Rarity") or safeGet(food, "Tier"))
	return foodRank >= minRank
end

function Fn.shouldBuyVendorFood(food, fallbackName)
	if typeof(food) ~= "table" then
		return false
	end
	if safeGet(food, "Hidden") then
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
	if State.vendorTargetItem ~= "All Affordable" then
		return fname == State.vendorTargetItem
	end
	local minRank = Fn.getBalutRarityRank(State.vendorMinRarity)
	local foodRank = Fn.getBalutRarityRank(safeGet(food, "Rarity") or safeGet(food, "Tier"))
	return foodRank >= minRank
end

function Fn.resetVendorSession(sessionKey)
	table.clear(State.vendorPurchasedCounts)
	table.clear(State.vendorInitialStock)
	table.clear(State.vendorSoldOutItems)
	State.vendorNightDone = false
	State.vendorSessionKey = sessionKey or ""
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

function Fn.syncSkipSetting()
	local shouldSkip = State.skipThrowEnabled == true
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

function Fn.isBalutTool(tool)
	if not (tool and tool:IsA("Tool")) then
		return false
	end
	if tool:GetAttribute("SeedTool") then
		return true
	end
	local catAttr = typeof(Mod.InventoryConfig) == "table" and safeGet(Mod.InventoryConfig, "CATEGORY_ATTRIBUTE")
	local cats = typeof(Mod.InventoryConfig) == "table" and safeGet(Mod.InventoryConfig, "Categories")
	local seedsCat = typeof(cats) == "table" and safeGet(cats, "Seeds")
	if typeof(catAttr) == "string" and seedsCat ~= nil and tool:GetAttribute(catAttr) == seedsCat then
		return true
	end
	return false
end

function Fn.getBalutToolInfo(tool)
	if not Fn.isBalutTool(tool) then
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
	if not Fn.isNightActive() then
		local minRank = Fn.getBalutRarityRank(State.dayMinRarity)
		if info.rank < minRank then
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
	local minRank = if not isNight then Fn.getBalutRarityRank(State.dayMinRarity) else nil

	for _, container in ipairs({ character, backpack }) do
		if container then
			for _, child in ipairs(container:GetChildren()) do
				local info = Fn.getBalutToolInfo(child)
				if info then
					local passesMin = (not minRank) or (info.rank >= minRank)
					if passesMin then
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

function Fn.isThrowWorkActive()
	if State.fullAfkEnabled then
		return State.afkPhase == "Throw"
	end
	return State.autoThrowEnabled
end

function Fn.isRollWorkActive()
	if State.fullAfkEnabled then
		return State.afkPhase == "Roll"
	end
	return State.autoRollEnabled or State.autoBuyBalutsEnabled
end

function Fn.isBenchWorkActive()
	if State.fullAfkEnabled then
		return State.afkPhase == "Bench"
	end
	return State.autoBenchEnabled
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

	local wantThrowAgain = Fn.isThrowWorkActive() and (Fn.pickBestBalutTool() ~= nil)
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
	if _nightVendorCache.part and _nightVendorCache.prompt and (os.clock() - _nightVendorCache.at) < 10 then
		if _nightVendorCache.part.Parent and _nightVendorCache.prompt.Parent then
			return _nightVendorCache.part, _nightVendorCache.prompt
		end
	end
	local rawPrompt = typeof(Mod.NightMarketConfig) == "table" and safeGet(Mod.NightMarketConfig, "PROMPT_NAME")
	local promptName = if typeof(rawPrompt) == "string" and rawPrompt ~= "" then rawPrompt else "VendorPrompt"
	for _, obj in ipairs(Workspace:GetDescendants()) do
		local ok, isPrompt = pcall(function()
			return obj:IsA("ProximityPrompt") and obj.Name == promptName
		end)
		if ok and isPrompt then
			local parent = obj.Parent
			if parent and parent:IsA("BasePart") then
				_nightVendorCache = { part = parent, prompt = obj, at = os.clock() }
				return parent, obj
			elseif parent and parent:IsA("Model") then
				local root = parent.PrimaryPart or parent:FindFirstChild("HumanoidRootPart") or parent:FindFirstChildWhichIsA("BasePart")
				_nightVendorCache = { part = root, prompt = obj, at = os.clock() }
				return root, obj
			end
		end
	end
	return nil, nil
end

function Fn.findRegularVendors()
	return cacheGet("regularVendors", 4.0, function()
		local results = {}
		local rawNightPrompt = typeof(Mod.NightMarketConfig) == "table" and safeGet(Mod.NightMarketConfig, "PROMPT_NAME")
		local nightPromptName = if typeof(rawNightPrompt) == "string" and rawNightPrompt ~= "" then rawNightPrompt else "VendorPrompt"
		local scanRoots = { Workspace:FindFirstChild("Functional"), Workspace }
		local seen = {}

		for _, root in ipairs(scanRoots) do
			if root then
				for _, obj in ipairs(root:GetDescendants()) do
					pcall(function()
						if obj:IsA("ProximityPrompt") and obj.Enabled then
							local pName = obj.Name
							local parentName = obj.Parent and obj.Parent.Name or ""
							local grandName = (obj.Parent and obj.Parent.Parent and obj.Parent.Parent.Name) or ""
							local combined = string.lower(pName .. " " .. parentName .. " " .. grandName)
							if (combined:find("vendor") or combined:find("merchant") or combined:find("shop") or combined:find("market"))
								and not combined:find("night")
								and not combined:find("roll")
								and pName ~= nightPromptName then
								local targetPart = if obj.Parent and obj.Parent:IsA("BasePart")
									then obj.Parent
									elseif obj.Parent and obj.Parent:IsA("Model") then (obj.Parent.PrimaryPart or obj.Parent:FindFirstChild("HumanoidRootPart") or obj.Parent:FindFirstChildWhichIsA("BasePart"))
									else nil
								if targetPart and not seen[targetPart] then
									seen[targetPart] = true
									table.insert(results, {
										id = tostring(obj:GetFullName()),
										part = targetPart,
										prompt = obj,
										name = parentName ~= "" and parentName or pName,
									})
								end
							end
						end
					end)
				end
			end
		end
		return results
	end)
end

function Fn.discoverRegularVendorRemotes()
	return cacheGet("regularVendorRemotes", 15.0, function()
		local pairsList = {}
		local rc = typeof(Mod.RemoteConfig) == "table" and Mod.RemoteConfig or nil
		if rc then
			for key, val in pairs(rc) do
				if typeof(key) == "string" and typeof(val) == "table" and not isSignalLike(val) then
					local kl = string.lower(key)
					if (kl:find("vendor") or kl:find("merchant") or kl:find("shop")) and not kl:find("night") then
						local infoDef = safeGet(val, "GetInfo") or safeGet(val, "Info") or safeGet(val, "GetStock")
						local buyDef = safeGet(val, "Buy") or safeGet(val, "Purchase")
						local infoName = typeof(infoDef) == "table" and safeGet(infoDef, "Name")
						local buyName = typeof(buyDef) == "table" and safeGet(buyDef, "Name")
						if typeof(infoName) == "string" and typeof(buyName) == "string" then
							table.insert(pairsList, { info = infoName, buy = buyName })
						end
					end
				end
			end
		end
		return pairsList
	end)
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

function Fn.hookBackpackDirty()
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	if backpack then
		trackConnection(backpack.ChildAdded, function(child)
			if child:IsA("Tool") and not Fn.isBalutTool(child) then
				State.petsDirty = true
			end
		end)
	end
end

local OpenedChristmasRefs = setmetatable({}, { __mode = "k" })
local HookedSantaFolders = setmetatable({}, { __mode = "k" })
local SantaWatcherStarted = false
local SantaWakeSignal = false

function Fn.getSantaGiftsFolder()
	local santaCfg = Mod.SantaConfig or (typeof(Mod.ChristmasConfigs) == "table" and Mod.ChristmasConfigs["SantaConfig"])
	local rawFolder = typeof(santaCfg) == "table" and safeGet(santaCfg, "FOLDER")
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

	local santaCfg = Mod.SantaConfig or (typeof(Mod.ChristmasConfigs) == "table" and Mod.ChristmasConfigs["SantaConfig"])
	local rawLifetime = typeof(santaCfg) == "table" and safeGet(santaCfg, "LIFETIME")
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
		if not isAlive() or not State.autoSantaPresentsEnabled then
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
		Fn.updateStatusReadout("Santa Present")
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
	local rawHold = typeof(santaCfg) == "table" and safeGet(santaCfg, "HOLD_DURATION")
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

		local santaCfg = Mod.SantaConfig or (typeof(Mod.ChristmasConfigs) == "table" and Mod.ChristmasConfigs["SantaConfig"])
		local rawActDist = typeof(santaCfg) == "table" and safeGet(santaCfg, "ACTIVATION_DISTANCE")
		local actDist = if typeof(rawActDist) == "number" then rawActDist else 11
		local stopRange = math.max(4.5, actDist - 4.5)

		while isAlive() and State.autoSantaPresentsEnabled do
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

			if not isAlive() or not State.autoSantaPresentsEnabled then
				break
			end
			if not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
				continue
			end

			local waitUntil = target.landTime + 0.15
			while isAlive() and State.autoSantaPresentsEnabled and target.part.Parent and not Fn.isSantaGiftOpened(target.part) do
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
					if not isAlive() or not State.autoSantaPresentsEnabled or not target.part.Parent or Fn.isSantaGiftOpened(target.part) then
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
		local santaCfg = Mod.SantaConfig or (typeof(Mod.ChristmasConfigs) == "table" and Mod.ChristmasConfigs["SantaConfig"])
		local rawFolder = typeof(santaCfg) == "table" and safeGet(santaCfg, "FOLDER")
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
				if State.autoSantaPresentsEnabled and not State.christmasBusy and isAlive() then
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
			simbangStatus = "SimbangGabiStatus",
			simbangClaim = "SimbangGabiClaim",
			aguinaldoClaim = {},
			genericClaims = {},
		}

		local rc = typeof(Mod.RemoteConfig) == "table" and Mod.RemoteConfig or nil
		if rc then
			local sg = safeGet(rc, "SimbangGabi")
			if typeof(sg) == "table" then
				local st = safeGet(sg, "GetStatus") or safeGet(sg, "Status")
				local cl = safeGet(sg, "Claim") or safeGet(sg, "ClaimDay")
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
			elseif (lower:find("christmas") or lower:find("xmas") or lower:find("santa") or lower:find("pasko") or lower:find("advent"))
				and (lower:find("claim") or lower:find("redeem") or lower:find("open") or lower:find("gift")) then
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
		local days = safeGet(status, "Days") or safeGet(status, "Tiers") or safeGet(status, "Rewards") or status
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
						task.wait(0.2)
					end
				end
			end
		end
	end

	for _, remName in ipairs(info.aguinaldoClaim) do
		local ok, res = Fn.invokeRemoteByName(remName)
		if ok and res ~= false and res ~= nil then
			claimedAny = true
			task.wait(0.2)
		end
	end

	for _, remName in ipairs(info.genericClaims) do
		local ok, res = Fn.invokeRemoteByName(remName)
		if ok and res ~= false and res ~= nil then
			claimedAny = true
			task.wait(0.2)
		end
	end

	return claimedAny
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

function Fn.getActiveLiveEvent()
	return cacheGet("liveEvent", 0.5, function()
		local repActive = ReplicatedStorage:FindFirstChild("ActiveEvents")
		if repActive then
			for _, child in ipairs(repActive:GetChildren()) do
				if child.Name ~= "UlanNgBalut" then
					return child.Name
				end
			end
		end

		for _, container in ipairs({ Workspace, ReplicatedStorage }) do
			local activeEv = container:GetAttribute("ActiveEvent") or container:GetAttribute("CurrentEvent")
			if typeof(activeEv) == "string" and activeEv ~= "" and string.lower(activeEv) ~= "none" and activeEv ~= "UlanNgBalut" then
				return activeEv
			end
			if container:GetAttribute("UFOEventActive") == true or container:GetAttribute("IsUFOEvent") == true or container:GetAttribute("UFOActive") == true then
				return "UFO"
			end
			if container:GetAttribute("DiscoPartyActive") == true or container:GetAttribute("IsDiscoParty") == true or container:GetAttribute("DiscoActive") == true then
				return "DiscoParty"
			end
			if container:GetAttribute("AdminAbuseActive") == true or container:GetAttribute("IsAdminAbuse") == true then
				return "AdminAbuse"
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

		for _, child in ipairs(Workspace:GetChildren()) do
			local lower = string.lower(child.Name)
			if lower == "ufoevent" or lower == "ufo" or lower == "discoparty" or lower == "discopartyevent" or lower == "adminabuse" then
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
	return Fn.isNightActive() and State.autoNightVendorEnabled and not State.vendorNightDone
end

function Fn.claimAfkPlaytimeRewards()
	local rawPing = typeof(Mod.AFKConfig) == "table" and safeGet(Mod.AFKConfig, "PING_INTERVAL_SECONDS")
	local pingInterval = if typeof(rawPing) == "number" then rawPing else 10
	if os.clock() - Timers.afkPing >= pingInterval then
		Timers.afkPing = os.clock()
		local afkCfg = typeof(Mod.RemoteConfig) == "table" and safeGet(Mod.RemoteConfig, "AFK")
		local activeDef = typeof(afkCfg) == "table" and safeGet(afkCfg, "Active")
		local pingName = (typeof(activeDef) == "table" and safeGet(activeDef, "Name")) or "AFKActive"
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
	if typeof(Mod.ThrowInput) == "table" and typeof(Mod.ThrowInput.WaitForPress) == "function" and not installedHooks.ThrowInput then
		installedHooks.ThrowInput = true
		Mod.origWaitForPress = Mod.ThrowInput.WaitForPress
		Mod.ThrowInput.WaitForPress = function(...)
			local skipNow = State.skipThrowEnabled == true
			local phase = typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase") or nil
			if isAlive() and Fn.isThrowWorkActive() and phase == "Aiming" then
				if not skipNow then
					task.wait(0.1)
				end
				return true
			end
			if isAlive() and skipNow and (phase == "Reveal" or phase == "Landing") then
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
			if isAlive() and (Fn.isThrowWorkActive() or State.autoGoBackEnabled) then
				if not State.skipThrowEnabled then
					task.wait(0.12)
				end
				local nextTool = Fn.pickBestBalutTool()
				if Fn.isThrowWorkActive() and nextTool ~= nil then
					return "again"
				end
				return "back"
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
				end
				return Mod.origNextFood(currentFoodName)
			end
		end
	end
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
			{ key = "InventoryConfig", name = "InventoryConfig" },
			{ key = "ThrowConfig", name = "ThrowConfig" },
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
	restoreExecutorIdentity()
	State.running = false
	State.fullAfkEnabled = false
	State.autoEquipPetsEnabled = false
	State.autoThrowEnabled = false
	State.autoGoBackEnabled = false
	State.skipThrowEnabled = false
	State.appliedSkipActive = false
	State.autoRollEnabled = false
	State.autoBenchEnabled = false
	State.autoBuyBalutsEnabled = false
	State.autoVendorsEnabled = false
	State.autoNightVendorEnabled = false
	State.vendorBusy = false
	State.autoSantaPresentsEnabled = false
	State.autoSantaGiftsEnabled = false
	State.christmasBusy = false
	State.autoBalutRainEnabled = false
	State.autoLiveEventsEnabled = false
	State.rearmingThrowPad = false

	Fn.clearNav()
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

	Tabs.main:CreateSection("Quick Start")

	UI.controls.fullAfkToggle = Tabs.main:CreateToggle({
		Name = "One-Click Full AFK",
		CurrentValue = false,
		Flag = "FullAfkMaster",
		Callback = function(enabled)
			State.fullAfkEnabled = enabled
			State.afkPhase = if enabled then "Bench" else "Idle"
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

	UI.controls.antiAfkToggle = Tabs.main:CreateToggle({
		Name = "Anti-AFK",
		CurrentValue = true,
		Flag = "AntiAfk",
		Callback = function(enabled)
			State.antiAfkEnabled = enabled
		end,
	})

	Tabs.main:CreateSection("Pets")

	UI.controls.autoEquipPetsToggle = Tabs.main:CreateToggle({
		Name = "Auto Equip Pets",
		CurrentValue = false,
		Flag = "AutoEquipPets",
		Callback = function(enabled)
			State.autoEquipPetsEnabled = enabled
			State.petsDirty = true
			if enabled then
				Timers.equipBest = os.clock()
				Fn.fireEquipBestPets(true)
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
			Fn.updateStatusReadout(if enabled then "Auto Throw" else "Idle")
		end,
	})

	UI.dropdowns.dayMinRarity = Tabs.farm:CreateDropdown({
		Name = "Day Min Rarity",
		Options = Data.BALUT_RARITY_ORDER,
		CurrentOption = { "Common" },
		MultipleOptions = false,
		Flag = "DayMinRarity",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" and selected ~= "" then
				State.dayMinRarity = selected
				Fn.updateStatusReadout()
			end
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
		Name = "True Skip Animation",
		CurrentValue = false,
		Flag = "TrueSkipAnim",
		Callback = function(enabled)
			State.skipThrowEnabled = enabled
			Fn.syncSkipSetting()
			if enabled then
				Fn.stopThrowAnimations()
			end
		end,
	})

	Tabs.farm:CreateSection("Roll & Bench")

	UI.controls.autoRollToggle = Tabs.farm:CreateToggle({
		Name = "Auto Roll",
		CurrentValue = false,
		Flag = "AutoRoll",
		Callback = function(enabled)
			State.autoRollEnabled = enabled
			Fn.updateStatusReadout(if enabled then "Auto Roll" else "Idle")
		end,
	})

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
		end,
	})

	UI.dropdowns.buyMinRarity = Tabs.shop:CreateDropdown({
		Name = "Target Rarity",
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

	UI.dropdowns.buyTargetBalut = Tabs.shop:CreateDropdown({
		Name = "Target Balut",
		Options = Data.BUY_TARGET_OPTIONS,
		CurrentOption = { "Any (Use Rarity)" },
		MultipleOptions = false,
		Flag = "BuyTargetBalut",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" and selected ~= "" then
				State.buyTargetBalut = selected
			end
		end,
	})

	Tabs.shop:CreateSection("Vendors")

	UI.controls.autoVendorsToggle = Tabs.shop:CreateToggle({
		Name = "Auto Vendors",
		CurrentValue = false,
		Flag = "AutoVendors",
		Callback = function(enabled)
			State.autoVendorsEnabled = enabled
			if not enabled then
				Fn.stopWalk("RegularVendor")
			end
		end,
	})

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
		Name = "Vendor Min Rarity",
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

	UI.dropdowns.vendorTargetItem = Tabs.shop:CreateDropdown({
		Name = "Vendor Target Item",
		Options = Data.VENDOR_TARGET_OPTIONS,
		CurrentOption = { "All Affordable" },
		MultipleOptions = false,
		Flag = "VendorTargetItem",
		Callback = function(opt)
			local selected = if typeof(opt) == "table" then opt[1] else opt
			if typeof(selected) == "string" and selected ~= "" then
				State.vendorTargetItem = selected
			end
		end,
	})

	Tabs.events:CreateSection("Christmas")

	UI.controls.autoSantaPresentsToggle = Tabs.events:CreateToggle({
		Name = "Auto Santa Presents",
		CurrentValue = false,
		Flag = "AutoSantaPresents",
		Callback = function(enabled)
			State.autoSantaPresentsEnabled = enabled
			if not enabled then
				State.christmasBusy = false
			end
		end,
	})

	UI.controls.autoSantaGiftsToggle = Tabs.events:CreateToggle({
		Name = "Auto Santa Gifts",
		CurrentValue = false,
		Flag = "AutoSantaGifts",
		Callback = function(enabled)
			State.autoSantaGiftsEnabled = enabled
			if enabled then
				task.spawn(function()
					restoreExecutorIdentity()
					Fn.claimAllChristmasRewards()
				end)
			end
		end,
	})

	Tabs.events:CreateSection("Admin & Special")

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

	UI.controls.autoLiveEventsToggle = Tabs.events:CreateToggle({
		Name = "Auto Live Events",
		CurrentValue = false,
		Flag = "AutoLiveEvents",
		Callback = function(enabled)
			State.autoLiveEventsEnabled = enabled
			if not enabled then
				Fn.stopWalk("LiveEvent")
			end
		end,
	})

	Tabs.settings:CreateSection("Player & UI")

	UI.controls.walkSpeedSlider = Tabs.settings:CreateSlider({
		Name = "Walk Speed",
		Range = { 16, 120 },
		Increment = 2,
		Suffix = " ws",
		CurrentValue = 16,
		Flag = "WalkSpeed",
		Callback = function(val)
			State.walkSpeed = val
			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.WalkSpeed = val
			end
		end,
	})

	UI.controls.jumpPowerSlider = Tabs.settings:CreateSlider({
		Name = "Jump Power",
		Range = { 50, 200 },
		Increment = 5,
		Suffix = " jp",
		CurrentValue = 50,
		Flag = "JumpPower",
		Callback = function(val)
			State.jumpPower = val
			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.UseJumpPower = true
				humanoid.JumpPower = val
			end
		end,
	})

	Tabs.settings:CreateButton({
		Name = "Destroy UI",
		Callback = cleanup,
	})
end

do
	restoreExecutorIdentity()
	Fn.setupUlanListeners()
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
		Fn.hookBackpackDirty()
		State.petsDirty = true
		Timers.onPadIdleSince = 0
	end)

	task.defer(function()
		restoreExecutorIdentity()
		if not isAlive() then
			return
		end
		pcall(function()
			Rayfield:LoadConfiguration()
		end)
		Fn.enforceBenchShiftUnlock()
		Fn.syncSkipSetting()
		Fn.applyPlayerMovementStats()
		notify("Balut Hub", "Loaded successfully", 2)
	end)

	Fn.hookBackpackDirty()
	Fn.ensureButtonHooked()
	Fn.updateStatusReadout("Idle")
end

task.spawn(function()
	restoreExecutorIdentity()
	local sequence = { "Bench", "Roll", "Throw" }
	local durations = { Bench = 45, Roll = 20, Throw = 30 }
	local phaseIdx = 1

	while isAlive() do
		if State.fullAfkEnabled then
			Fn.claimAfkPlaytimeRewards()

			if Fn.isLiveEventOverrideActive() or Fn.isUlanActive() or State.christmasBusy or (Fn.isNightVendorActive() and State.vendorBusy) then
				task.wait(0.4)
				continue
			end

			local currentPhase = sequence[phaseIdx]
			if currentPhase == "Throw" and Fn.pickBestBalutTool() == nil then
				phaseIdx = (phaseIdx % #sequence) + 1
				continue
			end

			State.afkPhase = currentPhase
			Fn.updateStatusReadout("Full AFK: " .. currentPhase)

			local phaseEnd = os.clock() + durations[currentPhase]
			while isAlive() and State.fullAfkEnabled and os.clock() < phaseEnd do
				if Fn.isLiveEventOverrideActive() or Fn.isUlanActive() or State.christmasBusy or (Fn.isNightVendorActive() and State.vendorBusy) then
					break
				end
				if currentPhase == "Throw" and Fn.pickBestBalutTool() == nil then
					local throwPhase = (typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle"
					if throwPhase == "Idle" then
						break
					end
				end
				task.wait(0.35)
			end

			if isAlive() and State.fullAfkEnabled then
				local throwPhase = (typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle"
				if currentPhase == "Throw" and throwPhase ~= "Idle" then
					local waitUntil = os.clock() + 3.5
					while isAlive() and State.fullAfkEnabled and ((typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle") ~= "Idle" and os.clock() < waitUntil do
						task.wait(0.2)
					end
				end
				phaseIdx = (phaseIdx % #sequence) + 1
			end
		else
			State.afkPhase = "Idle"
			task.wait(0.35)
		end
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		Fn.applyPlayerMovementStats()
		if State.autoEquipBestPetsEnabled and os.clock() - Timers.equipBest >= 15 then
			Timers.equipBest = os.clock()
			Fn.fireEquipBestPets(false)
		end
		if State.autoBenchEnabled or Fn.isBenchWorkActive() then
			Fn.ensureButtonHooked()
			Fn.tryClickX2()
		end
		Fn.updateStatusReadout()
		task.wait(0.45)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.christmasBusy or Fn.isUlanActive() or Fn.isLiveEventOverrideActive() or (Fn.isNightVendorActive() and State.vendorBusy) then
			Fn.stopWalk("Bench")
			task.wait(0.25)
			continue
		end

		local throwPhase = (typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle"
		local shouldBench = Fn.isBenchWorkActive() and not Fn.isThrowWorkActive() and not Fn.isRollWorkActive()

		if shouldBench then
			local character = LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if humanoid and root and humanoid.Health > 0 and not OnPullUpBar.Value and throwPhase == "Idle" then
				local target = Fn.getBenchTargetPosition()
				if target then
					Fn.updateStatusReadout("Auto Bench")
					Fn.stepWalkTo(target, 3.5, "Bench", 50)
				end
			else
				Fn.stopWalk("Bench")
				if OnPullUpBar.Value then
					Fn.updateStatusReadout(if State.fullAfkEnabled then "Full AFK: Bench" else "Auto Bench")
				end
			end
		else
			Fn.stopWalk("Bench")
		end

		task.wait(0.2)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.christmasBusy or Fn.isUlanActive() or Fn.isLiveEventOverrideActive() or (Fn.isNightVendorActive() and State.vendorBusy) then
			Fn.stopWalk("Roll")
			task.wait(0.25)
			continue
		end

		if Fn.isRollWorkActive() and not Fn.isThrowWorkActive() then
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
					task.wait(0.3)
				elseif (root.Position - stationPos).Magnitude > Data.ROLL_STATION_RANGE then
					Fn.updateStatusReadout("Walking to Roll")
					Fn.stepWalkTo(stationPos, Data.ROLL_STATION_RANGE, "Roll", 55)
					task.wait(0.15)
				else
					Fn.stopWalk("Roll")
					Fn.updateStatusReadout(if State.fullAfkEnabled then "Full AFK: Roll" else "Auto Roll")

					local ok, rollResult = false, nil
					if Mod.RollFood then
						ok, rollResult = pcall(function()
							return Mod.RollFood:InvokeServer()
						end)
					else
						ok, rollResult = Fn.invokeRemoteByName("RollFood")
					end

					if ok and typeof(rollResult) == "table" and typeof(rollResult.Results) == "table" then
						local shouldBuy = State.autoBuyBalutsEnabled or State.fullAfkEnabled
						if shouldBuy then
							for slotIndex, slotResult in ipairs(rollResult.Results) do
								if not isAlive() or not Fn.isRollWorkActive() then
									break
								end
								if typeof(slotResult) == "table" and not slotResult.Owned and typeof(slotResult.Name) == "string" then
									local food = Fn.lookupFoodInfo(slotResult.Name)
									if food and Fn.shouldBuyRolledFood(food, slotResult.Name) then
										local rawPrice = safeGet(food, "Price")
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
			task.wait(0.25)
		end
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.autoNightVendorEnabled and Fn.isNightActive() and not Fn.isLiveEventOverrideActive() and not State.christmasBusy then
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
					task.wait(0.15)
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
							if not isAlive() or not State.autoNightVendorEnabled or not Fn.isNightActive() then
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

							local food = Fn.lookupFoodInfo(itemName) or { Name = itemName, Rarity = "Common", Price = tonumber(entry.Price) or 0 }
							local price = tonumber(entry.Price) or tonumber(safeGet(food, "Price")) or 0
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
					end

					if unboughtMatchingRemaining == 0 then
						State.vendorNightDone = true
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

		if State.autoVendorsEnabled and not State.vendorBusy and not Fn.isLiveEventOverrideActive() and not State.christmasBusy and not Fn.isUlanActive() then
			if os.clock() - Timers.regularVendorCheck >= 2.5 then
				Timers.regularVendorCheck = os.clock()
				local remotePairs = Fn.discoverRegularVendorRemotes()
				local vendors = Fn.findRegularVendors()
				local character = LocalPlayer.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")

				if root and (#vendors > 0 or #remotePairs > 0) then
					for _, v in ipairs(vendors) do
						if not isAlive() or not State.autoVendorsEnabled then
							break
						end
						local cd = State.regularVendorCooldowns[v.id] or 0
						if os.clock() - cd >= 12 and v.part and v.part.Parent then
							local dist = (root.Position - v.part.Position).Magnitude
							if dist > 8 then
								Fn.updateStatusReadout("Regular Vendor")
								Fn.stepWalkTo(v.part.Position, 7, "RegularVendor", 78)
							else
								Fn.stopWalk("RegularVendor")
								State.regularVendorCooldowns[v.id] = os.clock()
								if v.prompt and v.prompt.Parent then
									Fn.fireProximityPrompt(v.prompt)
								end
							end
							break
						end
					end

					for _, pair in ipairs(remotePairs) do
						local okInfo, vInfo = Fn.invokeRemoteByName(pair.info)
						if okInfo and typeof(vInfo) == "table" and typeof(vInfo.Items) == "table" then
							for _, entry in ipairs(vInfo.Items) do
								if typeof(entry) == "table" and typeof(entry.Name) == "string" and not entry.SoldOut then
									local food = Fn.lookupFoodInfo(entry.Name) or { Name = entry.Name, Rarity = "Common", Price = tonumber(entry.Price) or 0 }
									local price = tonumber(entry.Price) or tonumber(safeGet(food, "Price")) or 0
									if Fn.shouldBuyVendorFood(food, entry.Name) and price > 0 and Fn.getCash() >= price then
										Fn.invokeRemoteByName(pair.buy, entry.Name)
										task.wait(0.12)
									end
								end
							end
						end
					end
				else
					Fn.stopWalk("RegularVendor")
				end
			end
		else
			Fn.stopWalk("RegularVendor")
		end

		task.wait(0.3)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	while isAlive() do
		if State.skipThrowEnabled then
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

		if State.christmasBusy or Fn.isUlanActive() or Fn.isLiveEventOverrideActive() or (Fn.isNightVendorActive() and State.vendorBusy) then
			Timers.onPadIdleSince = 0
			Fn.stopWalk("Throw")
			Fn.stopWalk("ThrowRearm")
			task.wait(0.25)
			continue
		end

		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local isWalkingStep = false
		local throwPhase = (typeof(Mod.ThrowState) == "table" and safeGet(Mod.ThrowState, "Phase")) or "Idle"

		if Fn.isThrowWorkActive() and humanoid and root and humanoid.Health > 0 then
			if throwPhase == "Idle" then
				local heldTool = character:FindFirstChildWhichIsA("Tool")
				if heldTool and Fn.isBalutTool(heldTool) and not Fn.isBalutToolAllowed(heldTool) then
					humanoid:UnequipTools()
				end

				local balutTool, balutInfo = Fn.pickBestBalutTool()
				if not balutTool then
					Timers.onPadIdleSince = 0
					State.rearmingThrowPad = false
					Fn.stopWalk("Throw")
					Fn.stopWalk("ThrowRearm")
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
						local pad = Fn.getThrowPad()
						if not pad then
							Timers.onPadIdleSince = 0
							Fn.stopWalk("Throw")
						elseif balutTool.Parent ~= character then
							Timers.onPadIdleSince = 0
							Fn.stopWalk("Throw")
							Fn.updateStatusReadout("Equipping " .. tostring(balutInfo.name))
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
							Fn.updateStatusReadout("Walking to Pad")
							Fn.stepWalkTo(pad.Position, 2.5, "Throw", 70)
						else
							Fn.stopWalk("Throw")
							if Timers.onPadIdleSince == 0 then
								Timers.onPadIdleSince = os.clock()
							end
							if os.clock() - Timers.onPadIdleSince >= 1.2 or State.rearmingThrowPad then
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
				Timers.onPadIdleSince = 0
				State.rearmingThrowPad = false
				Fn.stopWalk("Throw")
				Fn.stopWalk("ThrowRearm")
				if State.skipThrowEnabled then
					Fn.stopThrowAnimations()
				end
				Fn.updateStatusReadout("Throwing (" .. tostring(throwPhase) .. ")")
			end
		else
			Timers.onPadIdleSince = 0
			State.rearmingThrowPad = false
			Fn.stopWalk("Throw")
			Fn.stopWalk("ThrowRearm")
		end

		task.wait(if isWalkingStep then 0.12 elseif Fn.isThrowWorkActive() then 0.18 else 0.3)
	end
end)

task.spawn(function()
	restoreExecutorIdentity()
	local cachedEventTarget = nil

	local function clickEventHudJoin()
		local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
		if not playerGui then
			return
		end
		for _, gui in ipairs(playerGui:GetChildren()) do
			if gui:IsA("ScreenGui") and gui.Enabled and string.sub(gui.Name, 1, 9) == "EventHud_" then
				local actionHolder = gui:FindFirstChild("Action")
				if actionHolder and actionHolder:IsA("GuiObject") and actionHolder.Visible then
					local lbl = actionHolder:FindFirstChild("TextLabel", true)
					if lbl and lbl:IsA("TextLabel") and string.upper(lbl.Text or ""):find("JOIN") then
						Fn.clickGuiTarget(actionHolder)
					end
				end
			end
		end
	end

	while isAlive() do
		if State.autoSantaPresentsEnabled and os.clock() - Timers.santaWorld >= 1.25 then
			Timers.santaWorld = os.clock()
			pcall(Fn.collectChristmasWorldTargets)
		end

		if State.autoSantaGiftsEnabled and os.clock() - Timers.santaClaims >= 10 then
			Timers.santaClaims = os.clock()
			pcall(Fn.claimAllChristmasRewards)
		end

		if State.autoBalutRainEnabled then
			pcall(Fn.catchUlanDrops)
		end

		if State.autoLiveEventsEnabled then
			local activeEvent = Fn.getActiveLiveEvent()
			if activeEvent then
				Fn.updateStatusReadout("Event: " .. tostring(activeEvent))
				if OnPullUpBar.Value and Mod.StopTraining then
					pcall(function()
						Mod.StopTraining:FireServer()
					end)
					task.wait(0.4)
				end

				clickEventHudJoin()

				local character = LocalPlayer.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				local root = character and character:FindFirstChild("HumanoidRootPart")

				if humanoid and root and humanoid.Health > 0 and not root.Anchored then
					if os.clock() - Timers.liveEventScan >= 1.25 then
						Timers.liveEventScan = os.clock()
						local targetPos = nil
						local bestDist = math.huge
						local functional = Workspace:FindFirstChild("Functional")
						for _, scanRoot in ipairs({ functional, Workspace }) do
							if scanRoot then
								for _, obj in ipairs(scanRoot:GetDescendants()) do
									pcall(function()
										local lower = string.lower(obj.Name)
										if lower:find("ufo") or lower:find("disco") or lower:find("event") or lower:find("admin") or lower:find("langit") or lower:find("patintero") then
											if obj:IsA("ProximityPrompt") and obj.Enabled then
												local parent = obj.Parent
												local part = if parent and parent:IsA("BasePart")
													then parent
													elseif parent and parent:IsA("Model") then (parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart"))
													else nil
												if part then
													local dist = (root.Position - part.Position).Magnitude
													if dist <= (obj.MaxActivationDistance or 12) then
														Fn.fireProximityPrompt(obj)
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
								if targetPos then
									break
								end
							end
						end
						cachedEventTarget = targetPos
					end

					if cachedEventTarget then
						if (root.Position - cachedEventTarget).Magnitude > 4 then
							Fn.stepWalkTo(cachedEventTarget, 4, "LiveEvent", 95)
						else
							Fn.stopWalk("LiveEvent")
						end
					else
						Fn.stopWalk("LiveEvent")
					end
				else
					Fn.stopWalk("LiveEvent")
				end
			else
				cachedEventTarget = nil
				Fn.stopWalk("LiveEvent")
			end
		else
			cachedEventTarget = nil
			Fn.stopWalk("LiveEvent")
		end

		task.wait(0.35)
	end
end)

return {
	loaded = true,
}
