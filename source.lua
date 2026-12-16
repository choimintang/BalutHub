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
	return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
	task.wait()
	LocalPlayer = Players.LocalPlayer
end

local SharedFolder = ReplicatedStorage:WaitForChild("Shared", 10)
if not SharedFolder then return end
local NetFolder = SharedFolder:WaitForChild("Packages", 5) and SharedFolder.Packages:WaitForChild("Net", 5)
if not NetFolder then return end
local PlayerData = LocalPlayer:WaitForChild("PlayerData", 10)
if not PlayerData then return end
local OnPullUpBar = PlayerData:WaitForChild("OnPullUpBar", 5)
local PullUpBarX2Active = PlayerData:FindFirstChild("PullUpBarX2Active")

local Window = Rayfield:CreateWindow({
	Name = "Balut Hub",
	LoadingTitle = "Balut Hub",
	LoadingSubtitle = "Lightweight AFK",
	Theme = "Ocean",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "BalutHubLite",
		FileName = "Config",
	},
	KeySystem = false,
})

local Tabs = {
	Main = Window:CreateTab("Main"),
	Farm = Window:CreateTab("Farm"),
	Shop = Window:CreateTab("Shop & Vendors"),
	Events = Window:CreateTab("Events"),
	Settings = Window:CreateTab("Settings"),
}

local State = {
	running = true,
	fullAfk = false,
	antiAfk = true,
	autoThrow = false,
	autoGoBack = true,
	skipAnim = false,
	throwBestNight = true,
	minDayRarity = "Common",
	autoRoll = false,
	autoBuyBalut = false,
	buyTarget = "Balut",
	autoBench = false,
	autoVendors = false,
	autoNightVendor = false,
	autoSantaPresents = false,
	autoSantaGifts = false,
	autoBalutRain = false,
	autoEquipPets = false,
	walkSpeed = 16,
	jumpPower = 50,
	statusTime = "Day",
	statusTarget = "None",
	statusAction = "Idle",
	vendorBusy = false,
	vendorDone = false,
	lastStuck = 0,
	lastPos = nil,
}

local Counts = { throw = 0, roll = 0, buy = 0, vendor = 0 }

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

local function safeGet(tbl, key)
	if typeof(tbl) ~= "table" then return nil end
	local ok, val = pcall(function() return tbl[key] end)
	if ok then return val end
	return nil
end

local Mod = {
	RequestX2 = NetFolder:FindFirstChild("RE/RequestPullUpBarX2Boost"),
	StopTraining = NetFolder:FindFirstChild("RE/RequestPullUpBarStopTraining"),
	RequestUpgrade = NetFolder:FindFirstChild("RE/RequestPullUpBarUpgrade"),
	RollFood = NetFolder:FindFirstChild("RF/RollFood"),
	BuyRolledFood = NetFolder:FindFirstChild("RF/BuyRolledFood"),
}

local BALUT_RARITIES = {
	"Common", "UnCommon", "Rare", "Epic", "Legendary", "Mythic",
	"Divine", "Cosmic", "Secret", "Eternal", "Admin", "Event", "Limited"
}
local RARITY_RANK = {}
for i, r in ipairs(BALUT_RARITIES) do
	RARITY_RANK[r] = i
	RARITY_RANK[string.lower(r)] = i
end

local function getRarityRank(name)
	if typeof(name) ~= "string" then return 1 end
	return RARITY_RANK[name] or RARITY_RANK[string.lower(name)] or 1
end

local function isNight()
	local attr = Workspace:GetAttribute("IsNight")
	if typeof(attr) == "boolean" then return attr end
	local clock = Lighting.ClockTime
	return clock >= 18 or clock < 6
end

local function notify(title, content, duration)
	restoreExecutorIdentity()
	pcall(function()
		Rayfield:Notify({ Title = title, Content = content, Duration = duration or 3 })
	end)
end

local function fireRemote(name, ...)
	local re = NetFolder:FindFirstChild("RE/" .. name) or NetFolder:FindFirstChild(name)
	if re and re:IsA("RemoteEvent") then
		return pcall(function() re:FireServer(...) end)
	end
	return false
end

local function invokeRemote(name, ...)
	local rf = NetFolder:FindFirstChild("RF/" .. name) or NetFolder:FindFirstChild(name)
	if rf and rf:IsA("RemoteFunction") then
		return pcall(function() return rf:InvokeServer(...) end)
	end
	return false, nil
end

local function getCharacter()
	local char = LocalPlayer.Character
	if not char then return nil, nil, nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	return char, hum, root
end

local function stopWalk()
	local _, hum = getCharacter()
	if hum then
		pcall(function() hum:MoveTo(hum.RootPart and hum.RootPart.Position or Vector3.zero) end)
	end
end

local function walkTo(pos, range, timeout)
	range = range or 4
	timeout = timeout or 12
	local char, hum, root = getCharacter()
	if not (hum and root and hum.Health > 0) then return false end
	local start = os.clock()
	local lastCheck = start
	local lastPos = root.Position
	hum:MoveTo(pos)
	while isAlive() and (root.Position - pos).Magnitude > range do
		if os.clock() - start > timeout then
			return false
		end
		if os.clock() - lastCheck > 1.2 then
			if (root.Position - lastPos).Magnitude < 1.5 then
				pcall(function()
					hum.Jump = true
					task.wait(0.3)
					hum:MoveTo(pos)
				end)
			end
			lastPos = root.Position
			lastCheck = os.clock()
		end
		task.wait(0.15)
	end
	return (root.Position - pos).Magnitude <= range
end

local function isAlive()
	return State.running
end

local function getCash()
	local cash = PlayerData:FindFirstChild("Cash") or PlayerData:FindFirstChild("Money")
	if cash and cash:IsA("ValueBase") then return cash.Value end
	return 0
end

local function getOwnPlot()
	return cacheGet("plot", 2, function()
		local functional = Workspace:FindFirstChild("Functional")
		local spawns = functional and functional:FindFirstChild("Spawns")
		local plots = spawns and spawns:FindFirstChild("Plots")
		if not plots then return nil end
		for _, plot in ipairs(plots:GetChildren()) do
			if plot:GetAttribute("Owner") == LocalPlayer.UserId then
				return plot
			end
		end
		return nil
	end)
end

local function getBenchPos()
	return cacheGet("bench", 2, function()
		local plot = getOwnPlot()
		if not plot then return nil end
		local functional = Workspace:FindFirstChild("Functional")
		local markers = functional and functional:FindFirstChild("BaseItemsSpawnCFrames")
		local digits = plot.Name:match("%d+")
		local marker = digits and markers and markers:FindFirstChild(digits)
		local bar = marker and marker:FindFirstChild("PullUpBarCFrame")
		if bar and bar:IsA("BasePart") then
			return bar.Position
		end
		return nil
	end)
end

local function getThrowPad()
	return cacheGet("pad", 1.5, function()
		local plot = getOwnPlot()
		if not plot then return nil end
		for _, d in ipairs(plot:GetDescendants()) do
			if d:IsA("BasePart") and (string.lower(d.Name):find("throw") or string.lower(d.Name):find("pad")) then
				return d
			end
		end
		local functional = Workspace:FindFirstChild("Functional")
		if functional then
			for _, d in ipairs(functional:GetDescendants()) do
				if d:IsA("BasePart") and string.lower(d.Name):find("throwpad") then
					return d
				end
			end
		end
		return nil
	end)
end

local function getRollStation()
	return cacheGet("roll", 2, function()
		local functional = Workspace:FindFirstChild("Functional")
		if not functional then return nil end
		for _, d in ipairs(functional:GetDescendants()) do
			local n = string.lower(d.Name)
			if (n:find("roll") or n:find("foodroll")) and d:IsA("BasePart") then
				return d.Position
			end
		end
		return nil
	end)
end

local function findVendor()
	return cacheGet("vendor", 1, function()
		for _, obj in ipairs(Workspace:GetDescendants()) do
			local n = string.lower(obj.Name)
			if (n:find("vendor") or n:find("nightmarket") or n:find("night vendor")) and (obj:IsA("Model") or obj:IsA("BasePart")) then
				local part = obj:IsA("BasePart") and obj or (obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart"))
				if part then return part end
			end
		end
		return nil
	end)
end

local function pickBestBalut()
	local char = LocalPlayer.Character
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local best, bestRank, bestTool = nil, -1, nil
	local function scan(container)
		if not container then return end
		for _, tool in ipairs(container:GetChildren()) do
			if tool:IsA("Tool") then
				local isBalut = tool:GetAttribute("SeedTool") or string.lower(tool.Name):find("balut")
				if isBalut then
					local rar = tool:GetAttribute("Rarity") or tool:GetAttribute("Tier") or "Common"
					local rank = getRarityRank(rar)
					if isNight() and State.throwBestNight then
						if rank > bestRank then
							bestRank = rank
							best = rar
							bestTool = tool
						end
					else
						local minR = getRarityRank(State.minDayRarity)
						if rank >= minR and rank > bestRank then
							bestRank = rank
							best = rar
							bestTool = tool
						end
					end
				end
			end
		end
	end
	scan(backpack)
	scan(char)
	return bestTool, best
end

local function updateStatus()
	State.statusTime = isNight() and "Night" or "Day"
	local action = "Idle"
	if State.fullAfk then action = "Full AFK" end
	if State.autoThrow then action = "Throwing" end
	if State.autoRoll then action = "Rolling" end
	if State.autoBench then action = "Bench" end
	if State.vendorBusy then action = "Vendor" end
	State.statusAction = action
	local target = State.minDayRarity
	if isNight() and State.throwBestNight then target = "Best" end
	State.statusTarget = target
	pcall(function()
		if StatusPara then
			StatusPara:Set({
				Title = "Status",
				Content = string.format("Time: %s | Target: %s | Action: %s", State.statusTime, State.statusTarget, State.statusAction)
			})
		end
	end)
end

Tabs.Main:CreateSection("Status")
local StatusPara = Tabs.Main:CreateParagraph({
	Title = "Status",
	Content = "Time: Day | Target: Common | Action: Idle",
})

Tabs.Main:CreateSection("Quick Start")
Tabs.Main:CreateToggle({
	Name = "One Click Full AFK",
	CurrentValue = false,
	Flag = "FullAFK",
	Callback = function(v)
		State.fullAfk = v
		if v then
			State.autoThrow = true
			State.autoRoll = true
			State.autoBench = true
			State.autoBuyBalut = true
			State.autoNightVendor = true
			State.antiAfk = true
			notify("AFK", "Full AFK enabled", 2)
		else
			State.autoThrow = false
			State.autoRoll = false
			State.autoBench = false
			stopWalk()
		end
		updateStatus()
	end,
})

Tabs.Main:CreateToggle({
	Name = "Anti AFK",
	CurrentValue = true,
	Flag = "AntiAFK",
	Callback = function(v)
		State.antiAfk = v
	end,
})

Tabs.Main:CreateSection("Pets")
Tabs.Main:CreateToggle({
	Name = "Auto Equip Pets",
	CurrentValue = false,
	Flag = "AutoEquipPets",
	Callback = function(v)
		State.autoEquipPets = v
		if v then
			task.spawn(function()
				pcall(function()
					fireRemote("EquipBestPets")
					invokeRemote("EquipBestPets")
				end)
			end)
		end
	end,
})

Tabs.Farm:CreateSection("Auto Throw")
Tabs.Farm:CreateToggle({
	Name = "Auto Throw",
	CurrentValue = false,
	Flag = "AutoThrow",
	Callback = function(v)
		State.autoThrow = v
		updateStatus()
	end,
})

Tabs.Farm:CreateDropdown({
	Name = "Day Min Rarity",
	Options = BALUT_RARITIES,
	CurrentOption = {"Common"},
	MultipleOptions = false,
	Flag = "MinDayRarity",
	Callback = function(opt)
		local s = typeof(opt) == "table" and opt[1] or opt
		if typeof(s) == "string" then State.minDayRarity = s end
		updateStatus()
	end,
})

Tabs.Farm:CreateToggle({
	Name = "Auto Go Back",
	CurrentValue = true,
	Flag = "AutoGoBack",
	Callback = function(v)
		State.autoGoBack = v
	end,
})

Tabs.Farm:CreateToggle({
	Name = "True Skip Animation",
	CurrentValue = false,
	Flag = "SkipAnim",
	Callback = function(v)
		State.skipAnim = v
	end,
})

Tabs.Farm:CreateSection("Roll & Bench")
Tabs.Farm:CreateToggle({
	Name = "Auto Roll",
	CurrentValue = false,
	Flag = "AutoRoll",
	Callback = function(v)
		State.autoRoll = v
		updateStatus()
	end,
})

Tabs.Farm:CreateToggle({
	Name = "Auto Bench",
	CurrentValue = false,
	Flag = "AutoBench",
	Callback = function(v)
		State.autoBench = v
		updateStatus()
	end,
})

Tabs.Shop:CreateSection("Balut Shop")
Tabs.Shop:CreateToggle({
	Name = "Auto Buy Baluts",
	CurrentValue = false,
	Flag = "AutoBuyBalut",
	Callback = function(v)
		State.autoBuyBalut = v
	end,
})

Tabs.Shop:CreateDropdown({
	Name = "Buy Target",
	Options = {"Balut", "Rare Balut", "Epic Balut", "Legendary Balut", "Admin Balut"},
	CurrentOption = {"Balut"},
	MultipleOptions = false,
	Flag = "BuyTarget",
	Callback = function(opt)
		local s = typeof(opt) == "table" and opt[1] or opt
		if typeof(s) == "string" then State.buyTarget = s end
	end,
})

Tabs.Shop:CreateSection("Vendors")
Tabs.Shop:CreateToggle({
	Name = "Auto Vendors",
	CurrentValue = false,
	Flag = "AutoVendors",
	Callback = function(v)
		State.autoVendors = v
	end,
})

Tabs.Shop:CreateToggle({
	Name = "Auto Night Vendor",
	CurrentValue = false,
	Flag = "AutoNightVendor",
	Callback = function(v)
		State.autoNightVendor = v
		if v then
			State.vendorDone = false
		end
	end,
})

Tabs.Events:CreateSection("Christmas")
Tabs.Events:CreateToggle({
	Name = "Auto Santa Presents",
	CurrentValue = false,
	Flag = "AutoSantaPresents",
	Callback = function(v)
		State.autoSantaPresents = v
	end,
})

Tabs.Events:CreateToggle({
	Name = "Auto Santa Gifts",
	CurrentValue = false,
	Flag = "AutoSantaGifts",
	Callback = function(v)
		State.autoSantaGifts = v
	end,
})

Tabs.Events:CreateSection("Admin & Special")
Tabs.Events:CreateToggle({
	Name = "Auto Balut Rain",
	CurrentValue = false,
	Flag = "AutoBalutRain",
	Callback = function(v)
		State.autoBalutRain = v
	end,
})

Tabs.Settings:CreateSection("Player & UI")
Tabs.Settings:CreateSlider({
	Name = "Walk Speed",
	Range = {16, 100},
	Increment = 1,
	CurrentValue = 16,
	Flag = "WalkSpeed",
	Callback = function(v)
		State.walkSpeed = v
		local _, hum = getCharacter()
		if hum then hum.WalkSpeed = v end
	end,
})

Tabs.Settings:CreateSlider({
	Name = "Jump Power",
	Range = {50, 200},
	Increment = 5,
	CurrentValue = 50,
	Flag = "JumpPower",
	Callback = function(v)
		State.jumpPower = v
		local _, hum = getCharacter()
		if hum then
			hum.JumpPower = v
			hum.UseJumpPower = true
		end
	end,
})

Tabs.Settings:CreateKeybind({
	Name = "Toggle UI",
	CurrentKeybind = "K",
	HoldToInteract = false,
	Flag = "ToggleUIKeybind",
	Callback = function()
		pcall(function() Rayfield:ToggleWindow() end)
	end,
})

Tabs.Settings:CreateButton({
	Name = "Destroy UI",
	Callback = function()
		State.running = false
		pcall(function() Rayfield:Destroy() end)
	end,
})

LocalPlayer.Idled:Connect(function()
	if State.antiAfk and isAlive() then
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new())
		end)
	end
end)

LocalPlayer.CharacterAdded:Connect(function(char)
	table.clear(Cache)
	task.wait(0.6)
	local hum = char:WaitForChild("Humanoid", 5)
	if hum then
		hum.WalkSpeed = State.walkSpeed
		hum.JumpPower = State.jumpPower
		hum.UseJumpPower = true
	end
end)

task.spawn(function()
	while isAlive() do
		updateStatus()
		task.wait(1)
	end
end)

task.spawn(function()
	while isAlive() do
		if State.autoBench or (State.fullAfk and not State.autoThrow and not State.autoRoll) then
			local _, hum, root = getCharacter()
			if hum and root and hum.Health > 0 then
				if OnPullUpBar and OnPullUpBar.Value then
					if Mod.RequestX2 and not (PullUpBarX2Active and PullUpBarX2Active.Value) then
						pcall(function() Mod.RequestX2:FireServer() end)
					end
				else
					local pos = getBenchPos()
					if pos then
						walkTo(pos, 3.5, 8)
					end
				end
			end
		end
		task.wait(0.4)
	end
end)

task.spawn(function()
	while isAlive() do
		if State.autoRoll or State.fullAfk then
			local pos = getRollStation()
			local _, hum, root = getCharacter()
			if pos and hum and root and hum.Health > 0 then
				if (root.Position - pos).Magnitude > 10 then
					walkTo(pos, 8, 10)
				else
					if Mod.RollFood then
						local ok, res = pcall(function() return Mod.RollFood:InvokeServer() end)
						if ok and typeof(res) == "table" and res.Results then
							Counts.roll += 1
							if State.autoBuyBalut or State.fullAfk then
								for i, slot in ipairs(res.Results) do
									if typeof(slot) == "table" and not slot.Owned and typeof(slot.Name) == "string" then
										if string.find(string.lower(slot.Name), string.lower(State.buyTarget)) or State.buyTarget == "Balut" then
											if Mod.BuyRolledFood then
												pcall(function() Mod.BuyRolledFood:InvokeServer(i) end)
												Counts.buy += 1
											end
										end
									end
								end
							end
						end
					else
						invokeRemote("RollFood")
					end
					task.wait(0.6)
				end
			end
		end
		task.wait(0.35)
	end
end)

task.spawn(function()
	while isAlive() do
		if State.autoThrow or State.fullAfk then
			local char, hum, root = getCharacter()
			if hum and root and hum.Health > 0 then
				if OnPullUpBar and OnPullUpBar.Value and Mod.StopTraining then
					pcall(function() Mod.StopTraining:FireServer() end)
					task.wait(0.4)
				end
				local tool, rar = pickBestBalut()
				if tool then
					if tool.Parent ~= char then
						pcall(function() hum:EquipTool(tool) end)
						task.wait(0.25)
					end
					local pad = getThrowPad()
					if pad then
						if (root.Position - pad.Position).Magnitude > 3 then
							walkTo(pad.Position, 2.5, 8)
						else
							if State.skipAnim then
								for _, track in ipairs(hum:GetPlayingAnimationTracks()) do
									local n = string.lower(track.Name or "")
									if n:find("throw") or n:find("stance") or n:find("wind") then
										pcall(function() track:Stop(0) end)
									end
								end
							end
							Counts.throw += 1
							if State.autoGoBack then
								task.wait(0.8)
								local bench = getBenchPos()
								if bench then
									walkTo(bench, 4, 6)
								end
							end
						end
					end
				else
					if State.autoBench or State.fullAfk then
						local bench = getBenchPos()
						if bench then walkTo(bench, 3.5, 6) end
					end
				end
			end
		end
		task.wait(0.25)
	end
end)

task.spawn(function()
	while isAlive() do
		if (State.autoNightVendor or State.autoVendors or State.fullAfk) and isNight() and not State.vendorDone then
			local vendor = findVendor()
			local _, hum, root = getCharacter()
			if vendor and hum and root and hum.Health > 0 then
				State.vendorBusy = true
				if OnPullUpBar and OnPullUpBar.Value and Mod.StopTraining then
					pcall(function() Mod.StopTraining:FireServer() end)
					task.wait(0.4)
				end
				if (root.Position - vendor.Position).Magnitude > 12 then
					walkTo(vendor.Position, 10, 12)
				else
					local ok, info = invokeRemote("VendorInfo")
					if ok and typeof(info) == "table" and info.Active and typeof(info.Items) == "table" then
						for _, entry in ipairs(info.Items) do
							if typeof(entry) == "table" and typeof(entry.Name) == "string" then
								local price = tonumber(entry.Price) or 0
								if price > 0 and getCash() >= price then
									local bought = invokeRemote("VendorBuy", entry.Name)
									if bought then
										Counts.vendor += 1
										task.wait(0.2)
									end
								end
							end
						end
						State.vendorDone = true
					end
				end
				State.vendorBusy = false
			end
		end
		if not isNight() then
			State.vendorDone = false
		end
		task.wait(0.6)
	end
end)

task.spawn(function()
	while isAlive() do
		if State.autoSantaPresents or State.autoSantaGifts or State.fullAfk then
			for _, obj in ipairs(Workspace:GetDescendants()) do
				local n = string.lower(obj.Name)
				if (n:find("present") or n:find("gift") or n:find("santa") or n:find("pasko")) and obj:IsA("ProximityPrompt") and obj.Enabled then
					local parent = obj.Parent
					local part = parent and (parent:IsA("BasePart") and parent or parent:FindFirstChildWhichIsA("BasePart"))
					if part then
						local _, hum, root = getCharacter()
						if root and (root.Position - part.Position).Magnitude < 30 then
							walkTo(part.Position, 6, 6)
							pcall(function()
								if fireproximityprompt then
									fireproximityprompt(obj)
								else
									obj:InputHoldBegin()
									task.wait(obj.HoldDuration or 0.5)
									obj:InputHoldEnd()
								end
							end)
							task.wait(0.3)
						end
					end
				end
			end
		end
		task.wait(1.5)
	end
end)

task.spawn(function()
	while isAlive() do
		if State.autoBalutRain or State.fullAfk then
			local active = ReplicatedStorage:FindFirstChild("ActiveEvents")
			if active and active:FindFirstChild("UlanNgBalut") then
				for _, obj in ipairs(Workspace:GetDescendants()) do
					if obj:IsA("BasePart") and string.lower(obj.Name):find("balut") then
						local _, _, root = getCharacter()
						if root and (root.Position - obj.Position).Magnitude < 40 then
							walkTo(obj.Position, 4, 5)
							task.wait(0.2)
						end
					end
				end
			end
		end
		task.wait(0.8)
	end
end)

task.spawn(function()
	while isAlive() do
		if State.autoEquipPets then
			pcall(function()
				fireRemote("EquipBestPets")
				invokeRemote("EquipBestPets")
			end)
			task.wait(20)
		else
			task.wait(2)
		end
	end
end)

task.defer(function()
	restoreExecutorIdentity()
	pcall(function() Rayfield:LoadConfiguration() end)
	notify("Balut Hub", "Lightweight AFK ready", 2.5)
	updateStatus()
end)

return true
