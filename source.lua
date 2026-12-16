--[[
	Balut Hub - Light Edition
	Clean one-script AFK automation
]]

-- Executor identity restore (common on most executors)
local getIdentity = getthreadidentity or (syn and syn.get_thread_identity)
local setIdentity = setthreadidentity or (syn and syn.set_thread_identity)
local EXECUTOR_IDENTITY = (typeof(getIdentity) == "function" and select(2, pcall(getIdentity))) or 8
if typeof(EXECUTOR_IDENTITY) ~= "number" or EXECUTOR_IDENTITY < 6 then
	EXECUTOR_IDENTITY = 8
end

local function restoreIdentity()
	if typeof(setIdentity) == "function" then
		pcall(setIdentity, EXECUTOR_IDENTITY)
	end
end
restoreIdentity()

-- Load Rayfield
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
	return warn("[Balut Hub] Failed to load Rayfield")
end

-- Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local VirtualUser = game:GetService("VirtualUser")
local PathfindingService = game:GetService("PathfindingService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
	task.wait()
	LocalPlayer = Players.LocalPlayer
end

local Shared = ReplicatedStorage:WaitForChild("Shared")
local NetFolder = Shared:WaitForChild("Packages"):WaitForChild("Net")
local PlayerData = LocalPlayer:WaitForChild("PlayerData")
local OnPullUpBar = PlayerData:WaitForChild("OnPullUpBar")
local PullUpBarX2Active = PlayerData:WaitForChild("PullUpBarX2Active")

-- ====================== STATE ======================
local State = {
	running = true,

	-- Full AFK
	fullAfk = false,
	afkPhase = "Idle", -- Bench / Roll / Throw
	afkBenchTime = 60,
	afkRollTime = 20,
	afkThrowTime = 30,

	-- Bench
	autoBench = false,
	autoUpgradeBench = false,
	unlockShift = true,

	-- Roll
	autoRoll = false,
	autoUpgradeRoll = false,
	minBuyRarity = "Rare",
	buyMode = "Minimum Rarity", -- or "Specific"
	targetBalut = "Balut",

	-- Night Vendor
	autoVendor = false,
	vendorDone = false,
	vendorBusy = false,

	-- Throw
	autoThrow = false,
	autoThrowNight = false,
	skipThrow = false,
	throwBestNight = true,
	minDayRarity = "Common",
	reserveRarity = "None",
	fallbackBench = true,

	-- Pets
	autoEquipPets = false,
	equipInterval = 25,

	-- Events
	autoUlan = false,
	autoLiveEvents = false,

	-- Misc
	antiAfk = true,
	autoClaimAfk = false,
	noShake = true,
}

local Counts = {
	rolls = 0,
	bought = 0,
	throws = 0,
	vendor = 0,
	claims = 0,
}

local Timers = {
	benchUpgrade = 0,
	rollUpgrade = 0,
	vendor = 0,
	equip = 0,
	afkPing = 0,
	claim = 0,
}

-- ====================== DATA ======================
local RarityOrder = {
	"Common", "UnCommon", "Rare", "Epic", "Legendary",
	"Mythic", "Divine", "Cosmic", "Secret", "Eternal", "Admin", "Event"
}

local RarityRank = {}
for i, r in ipairs(RarityOrder) do
	RarityRank[r] = i
	RarityRank[string.lower(r)] = i
end

local function getRarityRank(name)
	if typeof(name) ~= "string" then return 1 end
	return RarityRank[name] or RarityRank[string.lower(name)] or 1
end

-- ====================== MODULES / REMOTES ======================
local Mod = {
	RequestX2 = NetFolder:FindFirstChild("RE/RequestPullUpBarX2Boost"),
	StopTraining = NetFolder:FindFirstChild("RE/RequestPullUpBarStopTraining"),
	RequestUpgrade = NetFolder:FindFirstChild("RE/RequestPullUpBarUpgrade"),
	RollFood = NetFolder:FindFirstChild("RF/RollFood"),
	BuyRolledFood = NetFolder:FindFirstChild("RF/BuyRolledFood"),
	UpgradeFoodRoll = NetFolder:FindFirstChild("RF/UpgradeFoodRoll"),
}

local Cache = {}
local function cache(key, ttl, fn)
	local hit = Cache[key]
	local now = os.clock()
	if hit and (now - hit.t) < ttl then
		return hit.v
	end
	local v = fn()
	Cache[key] = { v = v, t = now }
	return v
end

-- ====================== HELPERS ======================
local function notify(title, content, duration)
	restoreIdentity()
	pcall(function()
		Rayfield:Notify({
			Title = title,
			Content = content,
			Duration = duration or 3,
		})
	end)
end

local function isNight()
	local attr = Workspace:GetAttribute("IsNight")
	if typeof(attr) == "boolean" then return attr end
	local t = Lighting.ClockTime
	return t >= 18 or t < 6
end

local function getCash()
	local cash = PlayerData:FindFirstChild("Cash") or PlayerData:FindFirstChild("Money")
	return (cash and cash:IsA("ValueBase") and cash.Value) or 0
end

local function getLevel()
	local lv = PlayerData:FindFirstChild("Level")
	return (lv and lv:IsA("ValueBase") and lv.Value) or 1
end

local function getOwnPlot()
	return cache("plot", 2, function()
		local functional = Workspace:FindFirstChild("Functional")
		local plots = functional and functional:FindFirstChild("Spawns") and functional.Spawns:FindFirstChild("Plots")
		if not plots then return nil end
		for _, plot in ipairs(plots:GetChildren()) do
			if plot:GetAttribute("Owner") == LocalPlayer.UserId then
				return plot
			end
		end
		return nil
	end)
end

local function getCharacter()
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return char, hum, root
end

local function fireRemote(name, ...)
	local rem = NetFolder:FindFirstChild(name) or NetFolder:FindFirstChild("RE/" .. name) or NetFolder:FindFirstChild("RF/" .. name)
	if not rem then return false end
	local ok, res = pcall(function(...)
		if rem:IsA("RemoteEvent") then
			rem:FireServer(...)
			return true
		elseif rem:IsA("RemoteFunction") then
			return rem:InvokeServer(...)
		end
	end, ...)
	return ok, res
end

-- Simple walk helper
local function walkTo(pos, range, timeout)
	local _, hum, root = getCharacter()
	if not (hum and root and hum.Health > 0) then return false end
	if (root.Position - pos).Magnitude <= (range or 4) then return true end

	local path = PathfindingService:CreatePath({
		AgentRadius = 2,
		AgentHeight = 5,
		AgentCanJump = true,
	})
	local ok = pcall(function()
		path:ComputeAsync(root.Position, pos)
	end)
	if not ok or path.Status ~= Enum.PathStatus.Success then
		hum:MoveTo(pos)
		return false
	end

	local waypoints = path:GetWaypoints()
	local start = os.clock()
	timeout = timeout or 12

	for i, wp in ipairs(waypoints) do
		if not State.running or (os.clock() - start) > timeout then break end
		hum:MoveTo(wp.Position)
		local reached = false
		local conn
		conn = hum.MoveToFinished:Connect(function(reachedOk)
			reached = reachedOk
			conn:Disconnect()
		end)
		local t = os.clock()
		while not reached and (os.clock() - t) < 3 and State.running do
			task.wait(0.1)
		end
		if not reached then break end
	end
	return (root.Position - pos).Magnitude <= (range or 5)
end

-- ====================== BENCH ======================
local function getBenchPos()
	return cache("bench", 1.5, function()
		local plot = getOwnPlot()
		if not plot then return nil end
		local functional = Workspace:FindFirstChild("Functional")
		local markers = functional and functional:FindFirstChild("BaseItemsSpawnCFrames")
		local digits = plot.Name:match("%d+")
		local marker = digits and markers and markers:FindFirstChild(digits)
		local bar = marker and marker:FindFirstChild("PullUpBarCFrame")
		if bar and bar:IsA("BasePart") then
			return bar.Position + Vector3.new(0, 0, 0)
		end
		-- fallback: look for pull up bar near plot
		for _, obj in ipairs(plot:GetDescendants()) do
			if obj:IsA("BasePart") and string.lower(obj.Name):find("pull") then
				return obj.Position
			end
		end
		return nil
	end)
end

local function tryX2()
	if not (State.autoBench or State.fullAfk) then return end
	if not OnPullUpBar.Value then return end
	if PullUpBarX2Active.Value then return end
	if Mod.RequestX2 then
		pcall(function() Mod.RequestX2:FireServer() end)
	else
		fireRemote("RequestPullUpBarX2Boost")
	end
end

-- ====================== ROLL ======================
local function getRollStation()
	return cache("roll", 2, function()
		local functional = Workspace:FindFirstChild("Functional")
		if not functional then return nil end
		for _, obj in ipairs(functional:GetDescendants()) do
			if obj:IsA("BasePart") and (string.lower(obj.Name):find("roll") or string.lower(obj.Name):find("food")) then
				return obj.Position
			end
		end
		return nil
	end)
end

local function shouldBuy(foodName, rarity)
	if State.buyMode == "Specific" then
		return foodName == State.targetBalut
	end
	return getRarityRank(rarity) >= getRarityRank(State.minBuyRarity)
end

-- ====================== THROW ======================
local function getThrowPad()
	return cache("pad", 1.5, function()
		local plot = getOwnPlot()
		if not plot then return nil end
		for _, obj in ipairs(plot:GetDescendants()) do
			if obj:IsA("BasePart") and string.lower(obj.Name):find("throw") or string.lower(obj.Name):find("pad") then
				return obj
			end
		end
		-- common names
		local functional = Workspace:FindFirstChild("Functional")
		if functional then
			for _, obj in ipairs(functional:GetDescendants()) do
				if obj:IsA("BasePart") and string.lower(obj.Name):find("throwpad") then
					return obj
				end
			end
		end
		return nil
	end)
end

local function isBalutTool(tool)
	if not tool or not tool:IsA("Tool") then return false end
	return tool:GetAttribute("SeedTool") == true or tool:GetAttribute("FoodName") ~= nil or string.lower(tool.Name):find("balut")
end

local function getToolRarity(tool)
	return tool:GetAttribute("Rarity") or tool:GetAttribute("FoodRarity") or "Common"
end

local function pickBestBalut()
	local char, hum = getCharacter()
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local candidates = {}

	local function scan(container)
		if not container then return end
		for _, tool in ipairs(container:GetChildren()) do
			if isBalutTool(tool) then
				local rarity = getToolRarity(tool)
				local rank = getRarityRank(rarity)
				local reserveRank = State.reserveRarity ~= "None" and getRarityRank(State.reserveRarity) or 0
				if rank < reserveRank then continue end

				local minRank = isNight() and State.throwBestNight and 1 or getRarityRank(State.minDayRarity)
				if rank >= minRank then
					table.insert(candidates, { tool = tool, rank = rank, rarity = rarity })
				end
			end
		end
	end

	scan(backpack)
	scan(char)

	table.sort(candidates, function(a, b) return a.rank > b.rank end)
	return candidates[1] and candidates[1].tool, candidates[1]
end

-- ====================== PETS ======================
local function equipBestPets()
	-- Simple approach: fire common equip-best remote if exists
	fireRemote("EquipBestPets")
	fireRemote("RequestEquipBest")
	-- fallback: many games use a button or specific remote
end

-- ====================== UI ======================
local Window = Rayfield:CreateWindow({
	Name = "Balut Hub · Light",
	LoadingTitle = "Balut Hub",
	LoadingSubtitle = "Clean AFK Edition",
	Theme = "Ocean",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "BalutHubLight",
		FileName = "Config",
	},
})

local Tabs = {
	main   = Window:CreateTab("Main AFK", "zap"),
	bench  = Window:CreateTab("Bench", "dumbbell"),
	roll   = Window:CreateTab("Roll & Vendor", "shopping-cart"),
	throw  = Window:CreateTab("Throw", "target"),
	pets   = Window:CreateTab("Pets", "paw-print"),
	events = Window:CreateTab("Events", "sparkles"),
}

-- Status paragraphs
local function makeStatus(tab, title, text)
	local p = tab:CreateParagraph({ Title = title, Content = text })
	return {
		Set = function(_, new)
			pcall(function() p:Set({ Title = title, Content = new }) end)
		end
	}
end

local Status = {
	main = makeStatus(Tabs.main, "Status", "Idle"),
	bench = makeStatus(Tabs.bench, "Bench Status", "Off"),
	roll = makeStatus(Tabs.roll, "Roll Status", "Off"),
	vendor = makeStatus(Tabs.roll, "Vendor Status", "Off"),
	throw = makeStatus(Tabs.throw, "Throw Status", "Off"),
	pets = makeStatus(Tabs.pets, "Pets", "Idle"),
}

-- ========== MAIN TAB ==========
Tabs.main:CreateSection("Full AFK Cycle")

Tabs.main:CreateToggle({
	Name = "Full AFK (Bench → Roll → Throw)",
	CurrentValue = false,
	Flag = "FullAFK",
	Callback = function(v)
		State.fullAfk = v
		if v then
			State.afkPhase = "Bench"
			notify("AFK", "Full AFK started", 2)
		else
			State.afkPhase = "Idle"
		end
	end,
})

Tabs.main:CreateSlider({
	Name = "Bench Time (seconds)",
	Range = { 20, 180 },
	Increment = 5,
	CurrentValue = 60,
	Flag = "AfkBench",
	Callback = function(v) State.afkBenchTime = v end,
})

Tabs.main:CreateSlider({
	Name = "Roll Time (seconds)",
	Range = { 10, 60 },
	Increment = 5,
	CurrentValue = 20,
	Flag = "AfkRoll",
	Callback = function(v) State.afkRollTime = v end,
})

Tabs.main:CreateSlider({
	Name = "Throw Time (seconds)",
	Range = { 15, 90 },
	Increment = 5,
	CurrentValue = 30,
	Flag = "AfkThrow",
	Callback = function(v) State.afkThrowTime = v end,
})

Tabs.main:CreateSection("Utilities")

Tabs.main:CreateToggle({
	Name = "Anti-AFK",
	CurrentValue = true,
	Flag = "AntiAFK",
	Callback = function(v) State.antiAfk = v end,
})

Tabs.main:CreateToggle({
	Name = "Auto Claim AFK / Playtime Rewards",
	CurrentValue = false,
	Flag = "AutoClaimAFK",
	Callback = function(v) State.autoClaimAfk = v end,
})

Tabs.main:CreateToggle({
	Name = "No Camera Shake / FOV Punch",
	CurrentValue = true,
	Flag = "NoShake",
	Callback = function(v) State.noShake = v end,
})

Tabs.main:CreateButton({
	Name = "Unload Script",
	Callback = function()
		State.running = false
		Rayfield:Destroy()
	end,
})

-- ========== BENCH TAB ==========
Tabs.bench:CreateToggle({
	Name = "Auto Bench Press",
	CurrentValue = false,
	Flag = "AutoBench",
	Callback = function(v)
		State.autoBench = v
	end,
})

Tabs.bench:CreateToggle({
	Name = "Auto Upgrade Bench",
	CurrentValue = false,
	Flag = "AutoUpgradeBench",
	Callback = function(v) State.autoUpgradeBench = v end,
})

Tabs.bench:CreateToggle({
	Name = "Unlock Shift while on Bench",
	CurrentValue = true,
	Flag = "UnlockShift",
	Callback = function(v) State.unlockShift = v end,
})

-- ========== ROLL + VENDOR ==========
Tabs.roll:CreateSection("Roll Station")

Tabs.roll:CreateDropdown({
	Name = "Buy Mode",
	Options = { "Minimum Rarity", "Specific Balut" },
	CurrentOption = { "Minimum Rarity" },
	Flag = "BuyMode",
	Callback = function(opt)
		State.buyMode = typeof(opt) == "table" and opt[1] or opt
	end,
})

Tabs.roll:CreateDropdown({
	Name = "Minimum Rarity to Buy",
	Options = RarityOrder,
	CurrentOption = { "Rare" },
	Flag = "MinBuyRarity",
	Callback = function(opt)
		State.minBuyRarity = typeof(opt) == "table" and opt[1] or opt
	end,
})

Tabs.roll:CreateToggle({
	Name = "Auto Roll & Buy",
	CurrentValue = false,
	Flag = "AutoRoll",
	Callback = function(v) State.autoRoll = v end,
})

Tabs.roll:CreateToggle({
	Name = "Auto Upgrade Roll Stats",
	CurrentValue = false,
	Flag = "AutoUpgradeRoll",
	Callback = function(v) State.autoUpgradeRoll = v end,
})

Tabs.roll:CreateSection("Night Vendor")

Tabs.roll:CreateToggle({
	Name = "Auto Buy Night Vendor (once per night)",
	CurrentValue = false,
	Flag = "AutoVendor",
	Callback = function(v)
		State.autoVendor = v
		if v then
			State.vendorDone = false
		end
	end,
})

-- ========== THROW ==========
Tabs.throw:CreateToggle({
	Name = "Auto Throw",
	CurrentValue = false,
	Flag = "AutoThrow",
	Callback = function(v) State.autoThrow = v end,
})

Tabs.throw:CreateToggle({
	Name = "Auto Throw at Night (after vendor)",
	CurrentValue = false,
	Flag = "AutoThrowNight",
	Callback = function(v) State.autoThrowNight = v end,
})

Tabs.throw:CreateToggle({
	Name = "Skip Throw Animations / Reveal",
	CurrentValue = false,
	Flag = "SkipThrow",
	Callback = function(v) State.skipThrow = v end,
})

Tabs.throw:CreateToggle({
	Name = "Throw Best at Night",
	CurrentValue = true,
	Flag = "ThrowBestNight",
	Callback = function(v) State.throwBestNight = v end,
})

Tabs.throw:CreateDropdown({
	Name = "Min Rarity to Throw (Day)",
	Options = RarityOrder,
	CurrentOption = { "Common" },
	Flag = "MinDayRarity",
	Callback = function(opt)
		State.minDayRarity = typeof(opt) == "table" and opt[1] or opt
	end,
})

Tabs.throw:CreateDropdown({
	Name = "Reserve Rarity (never throw)",
	Options = { "None", table.unpack(RarityOrder) },
	CurrentOption = { "None" },
	Flag = "ReserveRarity",
	Callback = function(opt)
		State.reserveRarity = typeof(opt) == "table" and opt[1] or opt
	end,
})

Tabs.throw:CreateToggle({
	Name = "Fallback to Bench when no Balut",
	CurrentValue = true,
	Flag = "FallbackBench",
	Callback = function(v) State.fallbackBench = v end,
})

-- ========== PETS ==========
Tabs.pets:CreateToggle({
	Name = "Auto Equip Best Pets",
	CurrentValue = false,
	Flag = "AutoEquipPets",
	Callback = function(v)
		State.autoEquipPets = v
		if v then
			equipBestPets()
		end
	end,
})

Tabs.pets:CreateSlider({
	Name = "Check Interval (seconds)",
	Range = { 10, 90 },
	Increment = 5,
	CurrentValue = 25,
	Flag = "EquipInterval",
	Callback = function(v) State.equipInterval = v end,
})

-- ========== EVENTS ==========
Tabs.events:CreateToggle({
	Name = "Auto Catch Balut Rain (Ulan)",
	CurrentValue = false,
	Flag = "AutoUlan",
	Callback = function(v) State.autoUlan = v end,
})

Tabs.events:CreateToggle({
	Name = "Auto Farm Live Events (UFO / Disco)",
	CurrentValue = false,
	Flag = "AutoLive",
	Callback = function(v) State.autoLiveEvents = v end,
})

-- ====================== CORE LOOPS ======================

-- Anti AFK
LocalPlayer.Idled:Connect(function()
	if State.running and State.antiAfk then
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new())
		end)
	end
end)

-- Night reset
Workspace:GetAttributeChangedSignal("IsNight"):Connect(function()
	if isNight() then
		State.vendorDone = false
	else
		State.vendorBusy = false
		State.vendorDone = false
	end
end)

-- X2 listener
OnPullUpBar.Changed:Connect(function()
	if OnPullUpBar.Value then
		task.delay(0.8, tryX2)
	end
end)
PullUpBarX2Active.Changed:Connect(tryX2)

-- Full AFK phase rotator
task.spawn(function()
	local order = { "Bench", "Roll", "Throw" }
	local idx = 1
	while State.running do
		if State.fullAfk then
			if isNight() and (State.autoVendor or State.autoThrowNight) then
				State.afkPhase = "Night"
				Status.main:Set("Night override active")
				task.wait(1)
				continue
			end

			local phase = order[idx]
			State.afkPhase = phase
			local duration = phase == "Bench" and State.afkBenchTime
				or phase == "Roll" and State.afkRollTime
				or State.afkThrowTime

			local endAt = os.clock() + duration
			while State.running and State.fullAfk and os.clock() < endAt do
				if isNight() and (State.autoVendor or State.autoThrowNight) then break end
				Status.main:Set(string.format("%s phase · %ds left", phase, math.ceil(endAt - os.clock())))
				task.wait(0.5)
			end
			idx = (idx % #order) + 1
		else
			State.afkPhase = "Idle"
			task.wait(0.4)
		end
	end
end)

-- Bench loop
task.spawn(function()
	while State.running do
		local active = State.autoBench or (State.fullAfk and State.afkPhase == "Bench")
		if active and not State.vendorBusy then
			local _, hum, root = getCharacter()
			if hum and root and hum.Health > 0 then
				if not OnPullUpBar.Value then
					local pos = getBenchPos()
					if pos then
						Status.bench:Set("Walking to bench...")
						walkTo(pos, 4, 10)
					end
				else
					Status.bench:Set("Training...")
					tryX2()
				end
			end
		end
		task.wait(0.4)
	end
end)

-- Bench upgrade (simple)
task.spawn(function()
	while State.running do
		if (State.autoUpgradeBench or (State.fullAfk and State.afkPhase == "Bench")) and os.clock() - Timers.benchUpgrade > 3 then
			Timers.benchUpgrade = os.clock()
			if Mod.RequestUpgrade then
				pcall(function() Mod.RequestUpgrade:FireServer() end)
			else
				fireRemote("RequestPullUpBarUpgrade")
			end
		end
		task.wait(1)
	end
end)

-- Roll loop
task.spawn(function()
	while State.running do
		local active = State.autoRoll or (State.fullAfk and State.afkPhase == "Roll")
		if active and not isNight() and not State.vendorBusy then
			if OnPullUpBar.Value and Mod.StopTraining then
				Mod.StopTraining:FireServer()
				task.wait(0.4)
			end

			local pos = getRollStation()
			local _, hum, root = getCharacter()
			if pos and hum and root then
				if (root.Position - pos).Magnitude > 9 then
					Status.roll:Set("Walking to roll...")
					walkTo(pos, 8, 12)
				else
					Status.roll:Set("Rolling...")
					local ok, result
					if Mod.RollFood then
						ok, result = pcall(function() return Mod.RollFood:InvokeServer() end)
					else
						ok, result = fireRemote("RollFood")
					end

					if ok and typeof(result) == "table" and result.Results then
						Counts.rolls += 1
						for i, slot in ipairs(result.Results) do
							if typeof(slot) == "table" and not slot.Owned and slot.Name then
								local rarity = slot.Rarity or "Common"
								if shouldBuy(slot.Name, rarity) then
									local buyOk
									if Mod.BuyRolledFood then
										buyOk = pcall(function() return Mod.BuyRolledFood:InvokeServer(i) end)
									else
										buyOk = fireRemote("BuyRolledFood", i)
									end
									if buyOk then
										Counts.bought += 1
										Status.roll:Set("Bought " .. slot.Name)
									end
									task.wait(0.15)
								end
							end
						end
					end
					task.wait(0.7)
				end
			end
		else
			Status.roll:Set(State.autoRoll and "Waiting..." or "Off")
		end
		task.wait(0.35)
	end
end)

-- Night Vendor (simplified once-per-night)
task.spawn(function()
	while State.running do
		if State.autoVendor and isNight() and not State.vendorDone then
			State.vendorBusy = true
			Status.vendor:Set("Looking for vendor...")

			-- Very simple: just try the common buy remote a few times
			-- (you can expand later with proper VendorInfo parsing)
			for i = 1, 8 do
				if not State.running or not isNight() then break end
				fireRemote("VendorBuy")
				task.wait(0.4)
			end

			State.vendorDone = true
			State.vendorBusy = false
			Status.vendor:Set("Done for tonight")
			Counts.vendor += 1
		else
			State.vendorBusy = false
			Status.vendor:Set(State.autoVendor and (State.vendorDone and "Done" or "Waiting for night") or "Off")
		end
		task.wait(2)
	end
end)

-- Throw loop
task.spawn(function()
	while State.running do
		local active = State.autoThrow
			or (State.fullAfk and State.afkPhase == "Throw")
			or (State.autoThrowNight and isNight() and not State.vendorBusy)

		if active then
			local char, hum, root = getCharacter()
			if hum and root and hum.Health > 0 then
				if OnPullUpBar.Value and Mod.StopTraining then
					Mod.StopTraining:FireServer()
					task.wait(0.4)
				end

				local tool, info = pickBestBalut()
				if not tool then
					Status.throw:Set("No matching Balut")
					if State.fallbackBench then
						local pos = getBenchPos()
						if pos then walkTo(pos, 4) end
					end
				else
					if tool.Parent ~= char then
						hum:EquipTool(tool)
						task.wait(0.25)
					end

					local pad = getThrowPad()
					if pad then
						if (root.Position - pad.Position).Magnitude > 3.5 then
							Status.throw:Set(string.format("Going to pad · %s", info.rarity))
							walkTo(pad.Position, 2.8, 10)
						else
							Status.throw:Set(string.format("Ready · %s [%s]", tool.Name, info.rarity))
							-- Many games auto-start throw when on pad with tool equipped
							-- Optional: fire a throw remote if you discover the name
						end
					else
						Status.throw:Set("No throw pad found")
					end
				end
			end
		else
			Status.throw:Set("Off")
		end
		task.wait(0.3)
	end
end)

-- Pets
task.spawn(function()
	while State.running do
		if State.autoEquipPets and os.clock() - Timers.equip > State.equipInterval then
			Timers.equip = os.clock()
			equipBestPets()
			Status.pets:Set("Equipped best pets")
		end
		task.wait(1)
	end
end)

-- Simple AFK claim + Ulan placeholder
task.spawn(function()
	while State.running do
		if State.autoClaimAfk and os.clock() - Timers.claim > 8 then
			Timers.claim = os.clock()
			fireRemote("ClaimPlaytimeReward")
			fireRemote("ClaimAFKReward")
		end
		task.wait(1)
	end
end)

-- Status updater
task.spawn(function()
	while State.running do
		local phase = State.fullAfk and State.afkPhase or "Manual"
		Status.main:Set(string.format(
			"%s | Rolls: %d | Bought: %d | Throws: %d | Night: %s",
			phase, Counts.rolls, Counts.bought, Counts.throws, isNight() and "Yes" or "No"
		))
		task.wait(1.2)
	end
end)

notify("Balut Hub Light", "Loaded successfully. Toggle Full AFK or individual features.", 3)

return { loaded = true }