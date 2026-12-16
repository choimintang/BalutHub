local synLib = rawget(_G, "syn")
local getIdentity = getthreadidentity or (synLib and synLib.get_thread_identity)
local setIdentity = setthreadidentity or (synLib and synLib.set_thread_identity)
local EXECUTOR_IDENTITY = 8
pcall(function()
	if typeof(getIdentity) == "function" then
		local ok, id = pcall(getIdentity)
		if ok and typeof(id) == "number" and id >= 6 then
			EXECUTOR_IDENTITY = id
		end
	end
end)

local function restoreIdentity()
	if typeof(setIdentity) == "function" then
		pcall(setIdentity, EXECUTOR_IDENTITY)
	end
end
restoreIdentity()

local function safeHttpGet(url)
	local ok, res = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and typeof(res) == "string" and #res > 0 then
		return res
	end
	return nil
end

local Rayfield
do
	local sources = {
		"https://sirius.menu/rayfield",
		"https://raw.githubusercontent.com/SiriusSoftwareLtd/Rayfield/main/source.lua",
		"https://raw.githubusercontent.com/InfernusScripts/Rayfield/main/source.lua",
	}
	for _, url in ipairs(sources) do
		local src = safeHttpGet(url)
		if src then
			local chunk = loadstring(src)
			if typeof(chunk) == "function" then
				local ok, lib = pcall(chunk)
				if ok and typeof(lib) == "table" and typeof(lib.CreateWindow) == "function" then
					Rayfield = lib
					break
				end
			end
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

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
	task.wait()
	LocalPlayer = Players.LocalPlayer
end

local function getNetFolder()
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local packages = shared and shared:FindFirstChild("Packages")
	return packages and packages:FindFirstChild("Net")
end

local function getPlayerData()
	return LocalPlayer:FindFirstChild("PlayerData")
end

local function isOnPullUpBar()
	local pd = getPlayerData()
	local v = pd and pd:FindFirstChild("OnPullUpBar")
	return v and v:IsA("BoolValue") and v.Value or false
end

local function isPullUpBarX2()
	local pd = getPlayerData()
	local v = pd and pd:FindFirstChild("PullUpBarX2Active")
	return v and v:IsA("BoolValue") and v.Value or false
end

local Window = Rayfield:CreateWindow({
	Name = "Balut Hub",
	LoadingTitle = "Balut Hub",
	LoadingSubtitle = "Lightweight",
	Theme = "Ocean",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "BalutHubLite",
		FileName = "Config",
	},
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
	autoBuy = false,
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
	vendorDone = false,
	moveOwner = nil,
	statusTime = "Day",
	statusTarget = "Common",
	statusAction = "Idle",
}

local RARITIES = {"Common","UnCommon","Rare","Epic","Legendary","Mythic","Divine","Cosmic","Secret","Eternal","Admin","Event","Limited"}
local RANK = {}
for i, r in ipairs(RARITIES) do
	RANK[r] = i
	RANK[string.lower(r)] = i
end

local function rankOf(name)
	if typeof(name) ~= "string" then return 1 end
	return RANK[name] or RANK[string.lower(name)] or 1
end

local function isNight()
	local a = Workspace:GetAttribute("IsNight")
	if typeof(a) == "boolean" then return a end
	local t = Lighting.ClockTime
	return t >= 18 or t < 6
end

local function notify(title, text, dur)
	restoreIdentity()
	pcall(function()
		Rayfield:Notify({Title = title, Content = text, Duration = dur or 2.5})
	end)
end

local function fireRE(name, ...)
	local net = getNetFolder()
	if not net then return false end
	local re = net:FindFirstChild("RE/" .. name) or net:FindFirstChild(name)
	if re and re:IsA("RemoteEvent") then
		return pcall(function() re:FireServer(...) end)
	end
	return false
end

local function invokeRF(name, ...)
	local net = getNetFolder()
	if not net then return false, nil end
	local rf = net:FindFirstChild("RF/" .. name) or net:FindFirstChild(name)
	if rf and rf:IsA("RemoteFunction") then
		return pcall(function() return rf:InvokeServer(...) end)
	end
	return false, nil
end

local function getChar()
	local c = LocalPlayer.Character
	if not c then return nil, nil, nil end
	return c, c:FindFirstChildOfClass("Humanoid"), c:FindFirstChild("HumanoidRootPart")
end

local function stopWalk()
	State.moveOwner = nil
	local _, h, root = getChar()
	if h and root then
		pcall(function() h:MoveTo(root.Position) end)
	end
end

local function walkTo(pos, range, timeout, owner)
	range = range or 4
	timeout = timeout or 10
	owner = owner or "default"
	State.moveOwner = owner
	local _, hum, root = getChar()
	if not (hum and root and hum.Health > 0) then return false end
	local start = os.clock()
	local lastPos = root.Position
	local lastCheck = start
	pcall(function() hum:MoveTo(pos) end)
	while State.running and State.moveOwner == owner and (root.Position - pos).Magnitude > range do
		if os.clock() - start > timeout then
			return false
		end
		if os.clock() - lastCheck > 1.1 then
			if (root.Position - lastPos).Magnitude < 1.2 then
				pcall(function()
					hum.Jump = true
					task.wait(0.25)
					if State.running and State.moveOwner == owner then
						hum:MoveTo(pos)
					end
				end)
			end
			lastPos = root.Position
			lastCheck = os.clock()
		end
		task.wait(0.12)
	end
	return State.moveOwner == owner and (root.Position - pos).Magnitude <= range
end

local Cache = {}
local function cache(key, ttl, fn)
	local e = Cache[key]
	local now = os.clock()
	if e and now - e.t < ttl then return e.v end
	local v = fn()
	Cache[key] = {v = v, t = now}
	return v
end

local function getPlot()
	return cache("plot", 2, function()
		local f = Workspace:FindFirstChild("Functional")
		local s = f and f:FindFirstChild("Spawns")
		local plots = s and s:FindFirstChild("Plots")
		if not plots then return nil end
		for _, p in ipairs(plots:GetChildren()) do
			if p:GetAttribute("Owner") == LocalPlayer.UserId then return p end
		end
		return nil
	end)
end

local function getBenchPos()
	return cache("bench", 2, function()
		local plot = getPlot()
		if not plot then return nil end
		local f = Workspace:FindFirstChild("Functional")
		local markers = f and f:FindFirstChild("BaseItemsSpawnCFrames")
		local dig = plot.Name:match("%d+")
		local m = dig and markers and markers:FindFirstChild(dig)
		local bar = m and m:FindFirstChild("PullUpBarCFrame")
		return bar and bar:IsA("BasePart") and bar.Position or nil
	end)
end

local function getPad()
	return cache("pad", 1.5, function()
		local plot = getPlot()
		if plot then
			for _, d in ipairs(plot:GetDescendants()) do
				if d:IsA("BasePart") then
					local n = string.lower(d.Name)
					if n:find("throw") or n:find("pad") then return d end
				end
			end
		end
		return nil
	end)
end

local function getRollPos()
	return cache("roll", 2, function()
		local f = Workspace:FindFirstChild("Functional")
		if not f then return nil end
		for _, d in ipairs(f:GetDescendants()) do
			if d:IsA("BasePart") then
				local n = string.lower(d.Name)
				if n:find("roll") or n:find("foodroll") then return d.Position end
			end
		end
		return nil
	end)
end

local function findVendor()
	return cache("vendor", 1, function()
		for _, o in ipairs(Workspace:GetDescendants()) do
			local n = string.lower(o.Name)
			if (n:find("vendor") or n:find("nightmarket")) and (o:IsA("Model") or o:IsA("BasePart")) then
				local p = o:IsA("BasePart") and o or o.PrimaryPart or o:FindFirstChildWhichIsA("BasePart")
				if p then return p end
			end
		end
		return nil
	end)
end

local function pickBalut()
	local bestTool, bestR, bestRank = nil, nil, -1
	local function scan(cont)
		if not cont then return end
		for _, t in ipairs(cont:GetChildren()) do
			if t:IsA("Tool") then
				local isB = t:GetAttribute("SeedTool") or string.lower(t.Name):find("balut")
				if isB then
					local r = t:GetAttribute("Rarity") or t:GetAttribute("Tier") or "Common"
					local rk = rankOf(r)
					if isNight() and State.throwBestNight then
						if rk > bestRank then bestRank, bestR, bestTool = rk, r, t end
					else
						if rk >= rankOf(State.minDayRarity) and rk > bestRank then
							bestRank, bestR, bestTool = rk, r, t
						end
					end
				end
			end
		end
	end
	scan(LocalPlayer:FindFirstChildOfClass("Backpack"))
	scan(LocalPlayer.Character)
	return bestTool, bestR
end

local StatusLabel
local function updateStatus()
	State.statusTime = isNight() and "Night" or "Day"
	local act = "Idle"
	if State.fullAfk then act = "Full AFK"
	elseif State.autoThrow then act = "Throw"
	elseif State.autoRoll then act = "Roll"
	elseif State.autoBench then act = "Bench"
	end
	State.statusAction = act
	State.statusTarget = (isNight() and State.throwBestNight) and "Best" or State.minDayRarity
	if StatusLabel then
		pcall(function()
			StatusLabel:Set({
				Title = "Status",
				Content = string.format("Time: %s | Target: %s | Action: %s", State.statusTime, State.statusTarget, State.statusAction)
			})
		end)
	end
end

Tabs.Main:CreateSection("Status")
StatusLabel = Tabs.Main:CreateParagraph({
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
		State.autoThrow = v
		State.autoRoll = v
		State.autoBench = v
		State.autoBuy = v
		State.autoNightVendor = v
		State.antiAfk = true
		if v then
			notify("AFK", "Full AFK ON")
		else
			stopWalk()
		end
		updateStatus()
	end,
})
Tabs.Main:CreateToggle({
	Name = "Anti AFK",
	CurrentValue = true,
	Flag = "AntiAFK",
	Callback = function(v) State.antiAfk = v end,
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
				fireRE("EquipBestPets")
				invokeRF("EquipBestPets")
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
		if not v and State.moveOwner == "throw" then stopWalk() end
		updateStatus()
	end,
})
Tabs.Farm:CreateDropdown({
	Name = "Day Min Rarity",
	Options = RARITIES,
	CurrentOption = {"Common"},
	MultipleOptions = false,
	Flag = "MinDayRarity",
	Callback = function(o)
		local s = typeof(o) == "table" and o[1] or o
		if typeof(s) == "string" then State.minDayRarity = s end
		updateStatus()
	end,
})
Tabs.Farm:CreateToggle({
	Name = "Auto Go Back",
	CurrentValue = true,
	Flag = "AutoGoBack",
	Callback = function(v) State.autoGoBack = v end,
})
Tabs.Farm:CreateToggle({
	Name = "True Skip Animation",
	CurrentValue = false,
	Flag = "SkipAnim",
	Callback = function(v) State.skipAnim = v end,
})

Tabs.Farm:CreateSection("Roll & Bench")
Tabs.Farm:CreateToggle({
	Name = "Auto Roll",
	CurrentValue = false,
	Flag = "AutoRoll",
	Callback = function(v)
		State.autoRoll = v
		if not v and State.moveOwner == "roll" then stopWalk() end
		updateStatus()
	end,
})
Tabs.Farm:CreateToggle({
	Name = "Auto Bench",
	CurrentValue = false,
	Flag = "AutoBench",
	Callback = function(v)
		State.autoBench = v
		if not v and State.moveOwner == "bench" then stopWalk() end
		updateStatus()
	end,
})

Tabs.Shop:CreateSection("Balut Shop")
Tabs.Shop:CreateToggle({
	Name = "Auto Buy Baluts",
	CurrentValue = false,
	Flag = "AutoBuyBalut",
	Callback = function(v) State.autoBuy = v end,
})
Tabs.Shop:CreateDropdown({
	Name = "Buy Target",
	Options = {"Balut","Rare Balut","Epic Balut","Legendary Balut","Admin Balut"},
	CurrentOption = {"Balut"},
	MultipleOptions = false,
	Flag = "BuyTarget",
	Callback = function(o)
		local s = typeof(o) == "table" and o[1] or o
		if typeof(s) == "string" then State.buyTarget = s end
	end,
})

Tabs.Shop:CreateSection("Vendors")
Tabs.Shop:CreateToggle({
	Name = "Auto Vendors",
	CurrentValue = false,
	Flag = "AutoVendors",
	Callback = function(v) State.autoVendors = v end,
})
Tabs.Shop:CreateToggle({
	Name = "Auto Night Vendor",
	CurrentValue = false,
	Flag = "AutoNightVendor",
	Callback = function(v)
		State.autoNightVendor = v
		if v then State.vendorDone = false end
	end,
})

Tabs.Events:CreateSection("Christmas")
Tabs.Events:CreateToggle({
	Name = "Auto Santa Presents",
	CurrentValue = false,
	Flag = "AutoSantaPresents",
	Callback = function(v) State.autoSantaPresents = v end,
})
Tabs.Events:CreateToggle({
	Name = "Auto Santa Gifts",
	CurrentValue = false,
	Flag = "AutoSantaGifts",
	Callback = function(v) State.autoSantaGifts = v end,
})

Tabs.Events:CreateSection("Admin & Special")
Tabs.Events:CreateToggle({
	Name = "Auto Balut Rain",
	CurrentValue = false,
	Flag = "AutoBalutRain",
	Callback = function(v) State.autoBalutRain = v end,
})

Tabs.Settings:CreateSection("Player & UI")
Tabs.Settings:CreateSlider({
	Name = "Walk Speed",
	Range = {16, 80},
	Increment = 1,
	CurrentValue = 16,
	Flag = "WalkSpeed",
	Callback = function(v)
		State.walkSpeed = v
		local _, h = getChar()
		if h then h.WalkSpeed = v end
	end,
})
Tabs.Settings:CreateSlider({
	Name = "Jump Power",
	Range = {50, 120},
	Increment = 5,
	CurrentValue = 50,
	Flag = "JumpPower",
	Callback = function(v)
		State.jumpPower = v
		local _, h = getChar()
		if h then h.JumpPower = v h.UseJumpPower = true end
	end,
})
Tabs.Settings:CreateKeybind({
	Name = "Toggle UI",
	CurrentKeybind = "K",
	Flag = "ToggleUIKeybind",
	Callback = function()
		pcall(function() Rayfield:ToggleWindow() end)
	end,
})
Tabs.Settings:CreateButton({
	Name = "Destroy UI",
	Callback = function()
		State.running = false
		stopWalk()
		pcall(function() Rayfield:Destroy() end)
	end,
})

LocalPlayer.Idled:Connect(function()
	if State.antiAfk and State.running then
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new())
		end)
	end
end)

LocalPlayer.CharacterAdded:Connect(function(c)
	table.clear(Cache)
	task.wait(0.5)
	local h = c:FindFirstChildOfClass("Humanoid")
	if h then
		h.WalkSpeed = State.walkSpeed
		h.JumpPower = State.jumpPower
		h.UseJumpPower = true
	end
end)

local function needVendor()
	return (State.autoNightVendor or State.autoVendors or State.fullAfk) and isNight() and not State.vendorDone and findVendor() ~= nil
end

local function needThrow()
	return (State.autoThrow or State.fullAfk) and pickBalut() ~= nil and getPad() ~= nil
end

local function needRoll()
	return (State.autoRoll or State.fullAfk) and not needThrow() and getRollPos() ~= nil
end

task.spawn(function()
	while State.running do
		updateStatus()
		task.wait(1)
	end
end)

task.spawn(function()
	while State.running do
		if (State.autoBench or State.fullAfk) and not needVendor() and not needThrow() and not needRoll() then
			local _, hum, root = getChar()
			if hum and root and hum.Health > 0 then
				if isOnPullUpBar() then
					if not isPullUpBarX2() then
						fireRE("RequestPullUpBarX2Boost")
					end
				else
					local pos = getBenchPos()
					if pos then
						walkTo(pos, 3.5, 8, "bench")
					end
				end
			end
		end
		task.wait(0.4)
	end
end)

task.spawn(function()
	while State.running do
		if (State.autoRoll or State.fullAfk) and not needVendor() and not needThrow() then
			local pos = getRollPos()
			local _, hum, root = getChar()
			if pos and hum and root and hum.Health > 0 then
				if isOnPullUpBar() then
					fireRE("RequestPullUpBarStopTraining")
					task.wait(0.35)
				end
				if (root.Position - pos).Magnitude > 9 then
					walkTo(pos, 7, 9, "roll")
				else
					local ok, res = invokeRF("RollFood")
					if ok and typeof(res) == "table" and res.Results then
						if State.autoBuy or State.fullAfk then
							for i, slot in ipairs(res.Results) do
								if typeof(slot) == "table" and not slot.Owned and typeof(slot.Name) == "string" then
									if string.find(string.lower(slot.Name), string.lower(State.buyTarget)) or State.buyTarget == "Balut" then
										invokeRF("BuyRolledFood", i)
										task.wait(0.12)
									end
								end
							end
						end
					end
					task.wait(0.55)
				end
			end
		end
		task.wait(0.3)
	end
end)

task.spawn(function()
	while State.running do
		if (State.autoThrow or State.fullAfk) and not needVendor() then
			local char, hum, root = getChar()
			if hum and root and hum.Health > 0 then
				local tool = pickBalut()
				local pad = getPad()
				if tool and pad then
					if isOnPullUpBar() then
						fireRE("RequestPullUpBarStopTraining")
						task.wait(0.35)
					end
					if tool.Parent ~= char then
						pcall(function() hum:EquipTool(tool) end)
						task.wait(0.2)
					end
					if (root.Position - pad.Position).Magnitude > 2.8 then
						walkTo(pad.Position, 2.2, 7, "throw")
					else
						if State.skipAnim then
							for _, tr in ipairs(hum:GetPlayingAnimationTracks()) do
								local n = string.lower(tr.Name or "")
								if n:find("throw") or n:find("stance") or n:find("wind") then
									pcall(function() tr:Stop(0) end)
								end
							end
						end
						pcall(function()
							if tool.Parent == char then
								tool:Activate()
							end
						end)
						task.wait(0.55)
						if State.autoGoBack and not pickBalut() then
							local b = getBenchPos()
							if b then walkTo(b, 4, 5, "throw") end
						end
					end
				end
			end
		end
		task.wait(0.22)
	end
end)

task.spawn(function()
	while State.running do
		if (State.autoNightVendor or State.autoVendors or State.fullAfk) and isNight() and not State.vendorDone then
			local v = findVendor()
			local _, hum, root = getChar()
			if v and hum and root and hum.Health > 0 then
				if isOnPullUpBar() then
					fireRE("RequestPullUpBarStopTraining")
					task.wait(0.35)
				end
				if (root.Position - v.Position).Magnitude > 11 then
					walkTo(v.Position, 9, 11, "vendor")
				else
					local ok, info = invokeRF("VendorInfo")
					if ok and typeof(info) == "table" and info.Active and typeof(info.Items) == "table" then
						for _, e in ipairs(info.Items) do
							if typeof(e) == "table" and typeof(e.Name) == "string" then
								invokeRF("VendorBuy", e.Name)
								task.wait(0.15)
							end
						end
						State.vendorDone = true
					end
				end
			end
		end
		if not isNight() then State.vendorDone = false end
		task.wait(0.55)
	end
end)

task.spawn(function()
	while State.running do
		if State.autoSantaPresents or State.autoSantaGifts or State.fullAfk then
			for _, o in ipairs(Workspace:GetDescendants()) do
				if not State.running then break end
				if o:IsA("ProximityPrompt") and o.Enabled then
					local n = string.lower(o.Name .. (o.Parent and o.Parent.Name or ""))
					if n:find("present") or n:find("gift") or n:find("santa") or n:find("pasko") then
						local part = o.Parent and (o.Parent:IsA("BasePart") and o.Parent or o.Parent:FindFirstChildWhichIsA("BasePart"))
						if part then
							local _, _, root = getChar()
							if root and (root.Position - part.Position).Magnitude < 35 then
								walkTo(part.Position, 5, 5, "event")
								pcall(function()
									if typeof(fireproximityprompt) == "function" then
										fireproximityprompt(o)
									else
										o:InputHoldBegin()
										task.wait(o.HoldDuration > 0 and o.HoldDuration or 0.4)
										o:InputHoldEnd()
									end
								end)
								task.wait(0.25)
							end
						end
					end
				end
			end
		end
		task.wait(1.4)
	end
end)

task.spawn(function()
	while State.running do
		if State.autoBalutRain or State.fullAfk then
			local ae = ReplicatedStorage:FindFirstChild("ActiveEvents")
			if ae and ae:FindFirstChild("UlanNgBalut") then
				for _, o in ipairs(Workspace:GetDescendants()) do
					if not State.running then break end
					if o:IsA("BasePart") and string.lower(o.Name):find("balut") then
						local _, _, root = getChar()
						if root and (root.Position - o.Position).Magnitude < 45 then
							walkTo(o.Position, 3.5, 4, "event")
						end
					end
				end
			end
		end
		task.wait(0.7)
	end
end)

task.spawn(function()
	while State.running do
		if State.autoEquipPets then
			fireRE("EquipBestPets")
			invokeRF("EquipBestPets")
			task.wait(18)
		else
			task.wait(2)
		end
	end
end)

task.defer(function()
	restoreIdentity()
	pcall(function() Rayfield:LoadConfiguration() end)
	notify("Balut Hub", "Ready")
	updateStatus()
end)
