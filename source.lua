local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local VirtualUser = game:GetService("VirtualUser")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local ProximityPromptService = game:GetService("ProximityPromptService")

local LocalPlayer = Players.LocalPlayer

local function safeRequire(parent, childName)
	if not parent then
		return nil
	end
	local obj = parent:FindFirstChild(childName)
	if not obj or not obj:IsA("ModuleScript") then
		return nil
	end
	local ok, res = pcall(require, obj)
	if ok then
		return res
	end
	return nil
end

local Shared = ReplicatedStorage:WaitForChild("Shared", 15)
local ConfigsFolder = Shared and Shared:FindFirstChild("Configs")
local EventsConfigsFolder = ConfigsFolder and ConfigsFolder:FindFirstChild("Events")
local PackagesFolder = Shared and Shared:FindFirstChild("Packages")

local Net = safeRequire(PackagesFolder, "Net")
local RemoteConfig = safeRequire(ConfigsFolder, "RemoteConfig")
local FoodConfig = safeRequire(ConfigsFolder, "FoodConfig")
local FoodRollConfig = safeRequire(ConfigsFolder, "FoodRollConfig")
local ThrowConfig = safeRequire(ConfigsFolder, "ThrowConfig")
local PullUpBarConfig = safeRequire(ConfigsFolder, "PullUpBarConfig")
local PlotConfig = safeRequire(ConfigsFolder, "PlotConfig")
local NightMarketConfig = safeRequire(ConfigsFolder, "NightMarketConfig")
local AnimalsConfig = safeRequire(ConfigsFolder, "AnimalsConfig")
local EventsConfig = safeRequire(EventsConfigsFolder, "EventsConfig")
local SantaConfig = safeRequire(EventsConfigsFolder, "SantaConfig")
local PaskoConfig = safeRequire(EventsConfigsFolder, "PaskoConfig")
local SaluSaloConfig = safeRequire(EventsConfigsFolder, "SaluSaloConfig")
local UlanNgBalutConfig = safeRequire(EventsConfigsFolder, "UlanNgBalutConfig")

local FOOD_BY_NAME = {}
local FOOD_BY_LOWER = {}
local BALUT_RARITY_ORDER = {}
local BALUT_RARITY_RANK = {}

local function initBalutDatabase()
	local rarityMinOdds = {}
	local rarityFirstIndex = {}
	local foodsList = FoodConfig and FoodConfig.Foods

	if typeof(foodsList) == "table" then
		for idx, food in ipairs(foodsList) do
			if typeof(food) == "table" and typeof(food.Name) == "string" and food.Name ~= "" then
				FOOD_BY_NAME[food.Name] = food
				FOOD_BY_LOWER[string.lower(food.Name)] = food
				local r = food.Rarity
				if typeof(r) == "string" and r ~= "" then
					local odds = typeof(food.Odds) == "number" and food.Odds or idx
					if rarityMinOdds[r] == nil or odds < rarityMinOdds[r] then
						rarityMinOdds[r] = odds
					end
					if rarityFirstIndex[r] == nil then
						rarityFirstIndex[r] = idx
					end
				end
			end
		end
	end

	for r in pairs(rarityMinOdds) do
		table.insert(BALUT_RARITY_ORDER, r)
	end

	if #BALUT_RARITY_ORDER == 0 then
		BALUT_RARITY_ORDER = {
			"Common",
			"UnCommon",
			"Rare",
			"Epic",
			"Legendary",
			"Mythic",
			"Divine",
			"Cosmic",
			"Eternal",
			"Secret",
		}
	else
		table.sort(BALUT_RARITY_ORDER, function(a, b)
			local oa = rarityMinOdds[a] or 0
			local ob = rarityMinOdds[b] or 0
			if oa ~= ob then
				return oa < ob
			end
			return (rarityFirstIndex[a] or 0) < (rarityFirstIndex[b] or 0)
		end)
	end

	for idx, r in ipairs(BALUT_RARITY_ORDER) do
		BALUT_RARITY_RANK[r] = idx
		BALUT_RARITY_RANK[string.lower(r)] = idx
	end
end

initBalutDatabase()

local function getBalutRarityRank(rarity)
	if typeof(rarity) ~= "string" or rarity == "" then
		return 1
	end
	local direct = BALUT_RARITY_RANK[rarity] or BALUT_RARITY_RANK[string.lower(rarity)]
	if direct then
		return direct
	end
	table.insert(BALUT_RARITY_ORDER, rarity)
	local idx = #BALUT_RARITY_ORDER
	BALUT_RARITY_RANK[rarity] = idx
	BALUT_RARITY_RANK[string.lower(rarity)] = idx
	return idx
end

local function normalizeToolFoodName(rawName)
	if typeof(rawName) ~= "string" then
		return ""
	end
	local trimmed = rawName:match("^%s*(.-)%s*$") or rawName
	trimmed = trimmed:gsub("%s*%[x?%d+%]$", "")
	trimmed = trimmed:gsub("%s*%(x?%d+%)$", "")
	trimmed = trimmed:gsub("%s+x%d+$", "")
	return trimmed
end

local function getFoodInfo(foodName)
	if typeof(foodName) ~= "string" or foodName == "" then
		return nil
	end
	local direct = FOOD_BY_NAME[foodName] or FOOD_BY_LOWER[string.lower(foodName)]
	if direct then
		return direct
	end
	local clean = normalizeToolFoodName(foodName)
	direct = FOOD_BY_NAME[clean] or FOOD_BY_LOWER[string.lower(clean)]
	if direct then
		return direct
	end
	if FoodConfig and typeof(FoodConfig.Get) == "function" then
		local ok, res = pcall(FoodConfig.Get, clean)
		if ok and typeof(res) == "table" then
			FOOD_BY_NAME[clean] = res
			FOOD_BY_LOWER[string.lower(clean)] = res
			if typeof(res.Rarity) == "string" and res.Rarity ~= "" then
				getBalutRarityRank(res.Rarity)
			end
			return res
		end
	end
	return nil
end

local State = {
	antiAfk = true,
	masterAfk = false,
	masterBenchSeconds = 2.5,
	autoEquipPets = false,

	autoThrow = false,
	dayNightSmartRarity = true,
	dayMinRarity = BALUT_RARITY_ORDER[1] or "Common",
	autoGoBack = true,
	trueSkipAnim = true,
	autoBench = false,

	autoBuyBalut = false,
	buyMode = "All Affordable",
	buyMinRarity = BALUT_RARITY_ORDER[1] or "Common",

	autoNightVendor = false,
	vendorBuyMode = "All Affordable",
	vendorMinRarity = BALUT_RARITY_ORDER[1] or "Common",

	autoSantaEvents = false,
	autoPaskoGifts = false,
	autoBalutRain = false,
	autoAdminEvents = false,
	autoOtherEvents = false,

	currentAction = "Idle",
	lastStatusText = "",
	lastVendorStatus = "",
	lastRollAt = 0,
	lastThrowAt = 0,
	lastVendorCheck = 0,
	lastPetCheck = 0,
	lastSimbangCheck = 0,
	lastBenchRepAt = 0,
	benchActive = false,
}

local remoteEventCache = {}
local remoteFuncCache = {}

local function getRemoteEvent(name)
	if typeof(name) ~= "string" or name == "" then
		return nil
	end
	local cached = remoteEventCache[name]
	if cached and cached.Parent then
		return cached
	end
	if Net and typeof(Net.RemoteEvent) == "function" then
		local ok, ev = pcall(function()
			return Net:RemoteEvent(name)
		end)
		if ok and ev and ev:IsA("RemoteEvent") then
			remoteEventCache[name] = ev
			return ev
		end
	end
	local found = ReplicatedStorage:FindFirstChild(name, true)
	if found and found:IsA("RemoteEvent") then
		remoteEventCache[name] = found
		return found
	end
	return nil
end

local function getRemoteFunction(name)
	if typeof(name) ~= "string" or name == "" then
		return nil
	end
	local cached = remoteFuncCache[name]
	if cached and cached.Parent then
		return cached
	end
	if Net and typeof(Net.RemoteFunction) == "function" then
		local ok, rf = pcall(function()
			return Net:RemoteFunction(name)
		end)
		if ok and rf and rf:IsA("RemoteFunction") then
			remoteFuncCache[name] = rf
			return rf
		end
	end
	local found = ReplicatedStorage:FindFirstChild(name, true)
	if found and found:IsA("RemoteFunction") then
		remoteFuncCache[name] = found
		return found
	end
	return nil
end

local function fireRemote(name, ...)
	local ev = getRemoteEvent(name)
	if ev then
		return pcall(ev.FireServer, ev, ...)
	end
	return false
end

local function invokeRemote(name, ...)
	local rf = getRemoteFunction(name)
	if rf then
		return pcall(rf.InvokeServer, rf, ...)
	end
	if Net and typeof(Net.Invoke) == "function" then
		local args = { ... }
		return pcall(function()
			return Net:Invoke(name, table.unpack(args))
		end)
	end
	return false, nil
end

local function collectConfigRemoteNames(tbl, out)
	if typeof(tbl) ~= "table" then
		return
	end
	for k, v in pairs(tbl) do
		if typeof(v) == "table" then
			if typeof(v.Name) == "string" and v.Name ~= "" then
				table.insert(out, v.Name)
			else
				collectConfigRemoteNames(v, out)
			end
		elseif typeof(v) == "string" and (k == "Name" or k:find("Remote") or k:find("Event")) then
			table.insert(out, v)
		end
	end
end

local function getRig()
	local char = LocalPlayer.Character
	if not char then
		return nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or hum.Health <= 0 then
		return nil, nil, nil
	end
	return char, hum, hrp
end

local function isNightTime()
	if Workspace:GetAttribute("IsNight") == true then
		return true
	end
	local ct = Lighting.ClockTime
	return ct < 6 or ct >= 18
end

local function getPlayerCash()
	local pData = LocalPlayer:FindFirstChild("PlayerData")
	if pData then
		local cash = pData:FindFirstChild("Cash") or pData:FindFirstChild("Money")
		if cash and typeof(cash.Value) == "number" then
			return cash.Value
		end
	end
	local ls = LocalPlayer:FindFirstChild("leaderstats")
	if ls then
		local cash = ls:FindFirstChild("Cash") or ls:FindFirstChild("Money")
		if cash and typeof(cash.Value) == "number" then
			return cash.Value
		end
	end
	local attrCash = LocalPlayer:GetAttribute("Cash") or LocalPlayer:GetAttribute("Money")
	if typeof(attrCash) == "number" then
		return attrCash
	end
	return 0
end

local function getPlayerPower()
	local pData = LocalPlayer:FindFirstChild("PlayerData")
	if pData then
		local pwr = pData:FindFirstChild("Power") or pData:FindFirstChild("Strength")
		if pwr and typeof(pwr.Value) == "number" then
			return pwr.Value
		end
	end
	local ls = LocalPlayer:FindFirstChild("leaderstats")
	if ls then
		local pwr = ls:FindFirstChild("Power") or ls:FindFirstChild("Strength")
		if pwr and typeof(pwr.Value) == "number" then
			return pwr.Value
		end
	end
	local attrPwr = LocalPlayer:GetAttribute("Power") or LocalPlayer:GetAttribute("Strength")
	if typeof(attrPwr) == "number" then
		return attrPwr
	end
	return 100
end

local cachedPlot = nil
local cachedRollMarker = nil
local cachedThrowPad = nil
local cachedBenchBar = nil

local function getPlayerPlot()
	if cachedPlot and cachedPlot.Parent then
		return cachedPlot
	end
	cachedPlot = nil
	local myName = LocalPlayer.Name
	local myId = LocalPlayer.UserId
	local myPlotAttr = LocalPlayer:GetAttribute("Plot") or LocalPlayer:GetAttribute("PlotId") or LocalPlayer:GetAttribute("Base")

	local containers = {
		Workspace:FindFirstChild("Plots"),
		Workspace:FindFirstChild("Bases"),
		Workspace,
	}

	for _, container in ipairs(containers) do
		if container then
			for _, child in ipairs(container:GetChildren()) do
				if child:IsA("Model") or child:IsA("Folder") then
					local ownerAttr = child:GetAttribute("Owner") or child:GetAttribute("OwnerUserId") or child:GetAttribute("UserId")
					if ownerAttr == myName or ownerAttr == myId or (myPlotAttr ~= nil and (child.Name == tostring(myPlotAttr) or child.Name:match("%d+") == tostring(myPlotAttr))) then
						cachedPlot = child
						return child
					end
					local ownerObj = child:FindFirstChild("Owner") or child:FindFirstChild("OwnerId") or child:FindFirstChild("UserId")
					if ownerObj and ownerObj:IsA("ValueBase") then
						if ownerObj.Value == myName or ownerObj.Value == myId or ownerObj.Value == LocalPlayer then
							cachedPlot = child
							return child
						end
					end
				end
			end
		end
	end
	return nil
end

local function getPlotNumber()
	local plot = getPlayerPlot()
	if plot then
		local num = plot.Name:match("%d+")
		if num then
			return num
		end
	end
	local attr = LocalPlayer:GetAttribute("Plot") or LocalPlayer:GetAttribute("PlotId")
	if attr ~= nil then
		return tostring(attr):match("%d+")
	end
	return nil
end

local function getRollMarker()
	if cachedRollMarker and cachedRollMarker.Parent then
		return cachedRollMarker
	end
	cachedRollMarker = nil
	local markerName = (FoodRollConfig and FoodRollConfig.MARKER_NAME) or "FoodRollCFrame"
	local plotNum = getPlotNumber()
	local funcFolder = Workspace:FindFirstChild("Functional")
	local spawnFolder = funcFolder and funcFolder:FindFirstChild("BaseItemsSpawnCFrames")
	if spawnFolder and plotNum then
		local slotFolder = spawnFolder:FindFirstChild(plotNum)
		local marker = slotFolder and slotFolder:FindFirstChild(markerName)
		if marker and marker:IsA("BasePart") then
			cachedRollMarker = marker
			return marker
		end
	end
	local plot = getPlayerPlot()
	if plot then
		local m = plot:FindFirstChild(markerName, true) or plot:FindFirstChild("LeverKnob", true) or plot:FindFirstChild("RollPanel", true)
		if m and m:IsA("BasePart") then
			cachedRollMarker = m
			return m
		elseif m and m:IsA("Model") and m.PrimaryPart then
			cachedRollMarker = m.PrimaryPart
			return m.PrimaryPart
		end
	end
	return nil
end

local function getThrowPad()
	if cachedThrowPad and cachedThrowPad.Parent then
		return cachedThrowPad
	end
	cachedThrowPad = nil
	local plot = getPlayerPlot()
	local searchRoots = {}
	if plot then
		table.insert(searchRoots, plot)
	end
	local plotNum = getPlotNumber()
	local funcFolder = Workspace:FindFirstChild("Functional")
	if funcFolder and plotNum then
		local pFunc = funcFolder:FindFirstChild(plotNum, true)
		if pFunc then
			table.insert(searchRoots, pFunc)
		end
	end
	if #searchRoots == 0 then
		table.insert(searchRoots, Workspace)
	end

	local targetNames = { "ThrowPad", "ThrowZone", "StartPad", "ThrowArea", "ThrowCFrame" }
	for _, root in ipairs(searchRoots) do
		for _, name in ipairs(targetNames) do
			local found = root:FindFirstChild(name, true)
			if found then
				if found:IsA("BasePart") then
					cachedThrowPad = found
					return found
				elseif found:IsA("Model") then
					local bp = found.PrimaryPart or found:FindFirstChildWhichIsA("BasePart", true)
					if bp then
						cachedThrowPad = bp
						return bp
					end
				end
			end
		end
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("ProximityPrompt") and string.find(string.lower(desc.Name .. desc.ActionText), "throw") then
				local p = desc.Parent
				if p and p:IsA("BasePart") then
					cachedThrowPad = p
					return p
				end
			end
		end
	end
	return nil
end

local function getBenchBar()
	if cachedBenchBar and cachedBenchBar.Parent then
		return cachedBenchBar
	end
	cachedBenchBar = nil
	local plot = getPlayerPlot()
	local roots = {}
	if plot then
		table.insert(roots, plot)
	end
	table.insert(roots, Workspace)

	local names = { "BenchPress", "PullUpBar", "Bench", "Barbell", "WorkoutBar", "GymBar" }
	for _, root in ipairs(roots) do
		for _, n in ipairs(names) do
			local found = root:FindFirstChild(n, true)
			if found then
				if found:IsA("BasePart") then
					cachedBenchBar = found
					return found
				elseif found:IsA("Model") then
					local bp = found.PrimaryPart or found:FindFirstChildWhichIsA("BasePart", true)
					if bp then
						cachedBenchBar = bp
						return bp
					end
				end
			end
		end
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("ProximityPrompt") then
				local combined = string.lower(desc.Name .. " " .. desc.ActionText .. " " .. desc.ObjectText)
				if string.find(combined, "bench") or string.find(combined, "pull") or string.find(combined, "lift") or string.find(combined, "train") then
					if desc.Parent and desc.Parent:IsA("BasePart") then
						cachedBenchBar = desc.Parent
						return desc.Parent
					end
				end
			end
		end
	end
	return nil
end

local function walkTo(targetPos, arrivalDist, timeoutSec, cancelFn)
	local _, hum, hrp = getRig()
	if not hum or not hrp then
		return false
	end
	arrivalDist = arrivalDist or 6
	timeoutSec = timeoutSec or 10

	local flatDelta = Vector3.new(targetPos.X - hrp.Position.X, 0, targetPos.Z - hrp.Position.Z)
	if flatDelta.Magnitude <= arrivalDist then
		return true
	end

	local startAt = os.clock()
	local lastMoveToAt = 0
	local lastCheckAt = startAt
	local lastCheckPos = hrp.Position

	while os.clock() - startAt < timeoutSec do
		if cancelFn and cancelFn() then
			return false
		end
		_, hum, hrp = getRig()
		if not hum or not hrp then
			return false
		end

		flatDelta = Vector3.new(targetPos.X - hrp.Position.X, 0, targetPos.Z - hrp.Position.Z)
		if flatDelta.Magnitude <= arrivalDist then
			return true
		end

		local now = os.clock()
		if now - lastMoveToAt >= 0.35 then
			hum:MoveTo(targetPos)
			lastMoveToAt = now
		end

		if now - lastCheckAt >= 0.22 then
			local moved = (hrp.Position - lastCheckPos).Magnitude
			if moved < 0.6 then
				hum.Jump = true
				hum:MoveTo(targetPos)
				lastMoveToAt = now
			end
			lastCheckAt = now
			lastCheckPos = hrp.Position
		end

		task.wait(0.03)
	end

	_, hum, hrp = getRig()
	if hrp then
		local finalDist = Vector3.new(targetPos.X - hrp.Position.X, 0, targetPos.Z - hrp.Position.Z).Magnitude
		return finalDist <= arrivalDist + 2
	end
	return false
end

local function triggerPrompt(prompt)
	if not prompt or not prompt:IsA("ProximityPrompt") then
		return false
	end
	if typeof(fireproximityprompt) == "function" then
		local ok = pcall(fireproximityprompt, prompt)
		if ok then
			return true
		end
	end
	pcall(function()
		prompt:InputHoldBegin()
		task.wait(math.min(prompt.HoldDuration or 0.05, 0.15))
		prompt:InputHoldEnd()
	end)
	return true
end

local function triggerTouch(part)
	local _, _, hrp = getRig()
	if not hrp or not part or not part:IsA("BasePart") then
		return false
	end
	if typeof(firetouchinterest) == "function" then
		pcall(function()
			firetouchinterest(hrp, part, 0)
			firetouchinterest(hrp, part, 1)
		end)
		return true
	end
	return false
end

local function clickGuiButton(btn)
	if not btn or not btn:IsA("GuiButton") or not btn.Visible then
		return false
	end
	if typeof(firesignal) == "function" then
		local ok = pcall(function()
			firesignal(btn.Activated)
		end)
		if ok then
			return true
		end
	end
	local ok = pcall(function()
		GuiService.SelectedObject = btn
		VirtualUser:SendKeyEvent(true, Enum.KeyCode.Return, false, game)
		task.wait(0.02)
		VirtualUser:SendKeyEvent(false, Enum.KeyCode.Return, false, game)
		GuiService.SelectedObject = nil
	end)
	return ok
end

local function restoreControlsAndGui()
	local _, hum = getRig()
	if hum then
		hum.WalkSpeed = 16
	end
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if playerGui then
		local throwGui = playerGui:FindFirstChild("ThrowGui", true)
		if throwGui then
			local choices = throwGui:FindFirstChild("Choices", true)
			if choices and choices:IsA("GuiObject") then
				choices.Visible = false
			end
		end
	end
end

local function handleThrowUiCleanup()
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then
		return
	end
	local throwGui = playerGui:FindFirstChild("ThrowGui", true)
	if not throwGui then
		return
	end
	if State.trueSkipAnim then
		local skipBtn = throwGui:FindFirstChild("Skip", true)
		if skipBtn and skipBtn:IsA("GuiButton") and skipBtn.Visible then
			clickGuiButton(skipBtn)
		end
	end
	if State.autoGoBack then
		local choices = throwGui:FindFirstChild("Choices", true)
		if choices and choices:IsA("GuiObject") and choices.Visible then
			local goBack = choices:FindFirstChild("GoBack")
			local goBackBtn = goBack and goBack:FindFirstChild("Button")
			if goBackBtn and goBackBtn:IsA("GuiButton") then
				clickGuiButton(goBackBtn)
			end
			local finishName = (RemoteConfig and RemoteConfig.Throw and RemoteConfig.Throw.Finish and RemoteConfig.Throw.Finish.Name) or "FinishThrow"
			fireRemote(finishName, nil)
			choices.Visible = false
		end
	end
end

local benchRemoteNames = nil
local benchStopRemoteNames = nil

local function resolveBenchRemotes()
	if benchRemoteNames then
		return
	end
	benchRemoteNames = {}
	benchStopRemoteNames = {}
	local candidates = {}
	if RemoteConfig then
		collectConfigRemoteNames(RemoteConfig.PullUpBar, candidates)
		collectConfigRemoteNames(RemoteConfig.Bench, candidates)
		collectConfigRemoteNames(RemoteConfig.Workout, candidates)
		collectConfigRemoteNames(RemoteConfig.Train, candidates)
	end
	for _, rName in ipairs(candidates) do
		local low = string.lower(rName)
		if string.find(low, "stop") or string.find(low, "exit") or string.find(low, "leave") or string.find(low, "end") then
			table.insert(benchStopRemoteNames, rName)
		else
			table.insert(benchRemoteNames, rName)
		end
	end
	if #benchRemoteNames == 0 then
		benchRemoteNames = { "StartPullUp", "PullUpRep", "BenchRep", "TrainPower", "LiftWeight" }
	end
	if #benchStopRemoteNames == 0 then
		benchStopRemoteNames = { "StopPullUp", "StopBench" }
	end
end

local function stopBarTraining()
	if not State.benchActive then
		return
	end
	State.benchActive = false
	resolveBenchRemotes()
	for _, rName in ipairs(benchStopRemoteNames) do
		fireRemote(rName)
	end
end

local function stepAutoBench()
	resolveBenchRemotes()
	local bar = getBenchBar()
	local _, _, hrp = getRig()
	if bar and hrp then
		local maxDist = (PullUpBarConfig and PullUpBarConfig.MAX_DISTANCE) or 14
		if (hrp.Position - bar.Position).Magnitude > maxDist - 3 then
			State.currentAction = "Walking to Bench"
			walkTo(bar.Position, 6, 8, function()
				return not State.autoBench and not State.masterAfk
			end)
		end
		if not State.benchActive then
			local prompt = bar:FindFirstChildWhichIsA("ProximityPrompt", true)
			if prompt and prompt.Enabled then
				triggerPrompt(prompt)
			end
		end
	end

	State.benchActive = true
	State.currentAction = "Benching"
	for _, rName in ipairs(benchRemoteNames) do
		fireRemote(rName)
	end
	pcall(function()
		VirtualUser:ClickButton1(Vector2.zero)
	end)
	State.lastBenchRepAt = os.clock()
	return true
end

local function getBalutTools()
	local results = {}
	local seen = {}
	local containers = { LocalPlayer.Character, LocalPlayer:FindFirstChildOfClass("Backpack") }
	for _, container in ipairs(containers) do
		if container then
			for _, item in ipairs(container:GetChildren()) do
				if item:IsA("Tool") and not seen[item] then
					seen[item] = true
					local attrName = item:GetAttribute("Food") or item:GetAttribute("FoodName") or item:GetAttribute("Balut")
					local lookupName = typeof(attrName) == "string" and attrName or item.Name
					local info = getFoodInfo(lookupName)
					if info then
						local r = info.Rarity or "Common"
						table.insert(results, {
							tool = item,
							name = info.Name or normalizeToolFoodName(lookupName),
							rarity = r,
							rank = getBalutRarityRank(r),
							power = info.AttractionPower or info.Odds or 0,
						})
					end
				end
			end
		end
	end
	return results
end

local function selectBestBalutForCurrentTime()
	local tools = getBalutTools()
	if #tools == 0 then
		return nil
	end
	local night = isNightTime()
	if State.dayNightSmartRarity and night then
		table.sort(tools, function(a, b)
			if a.rank ~= b.rank then
				return a.rank > b.rank
			end
			return a.power > b.power
		end)
		return tools[1]
	end

	local minRank = getBalutRarityRank(State.dayMinRarity)
	local atOrAbove = {}
	local below = {}
	for _, item in ipairs(tools) do
		if item.rank >= minRank then
			table.insert(atOrAbove, item)
		else
			table.insert(below, item)
		end
	end

	if #atOrAbove > 0 then
		table.sort(atOrAbove, function(a, b)
			if a.rank ~= b.rank then
				return a.rank < b.rank
			end
			return a.power < b.power
		end)
		return atOrAbove[1]
	end

	if #below > 0 then
		table.sort(below, function(a, b)
			if a.rank ~= b.rank then
				return a.rank > b.rank
			end
			return a.power > b.power
		end)
		return below[1]
	end

	return nil
end

local function performThrowBatch()
	local first = selectBestBalutForCurrentTime()
	if not first then
		return false
	end

	local char, hum, hrp = getRig()
	if not char or not hum or not hrp then
		return false
	end

	local pad = getThrowPad()
	if not pad then
		return false
	end

	stopBarTraining()
	local padTop = pad.Position + Vector3.new(0, pad.Size.Y * 0.5 + 2, 0)
	local padRadius = math.max(5, math.min(pad.Size.X, pad.Size.Z) * 0.5)
	if Vector3.new(padTop.X - hrp.Position.X, 0, padTop.Z - hrp.Position.Z).Magnitude > padRadius then
		State.currentAction = "Walking to Pad"
		local reached = walkTo(padTop, padRadius, 10, function()
			return not State.autoThrow and not State.masterAfk
		end)
		if not reached then
			return false
		end
	end

	local enterName = (RemoteConfig and RemoteConfig.Throw and RemoteConfig.Throw.Enter and RemoteConfig.Throw.Enter.Name) or "EnterThrow"
	local reqName = (RemoteConfig and RemoteConfig.Throw and RemoteConfig.Throw.Request and RemoteConfig.Throw.Request.Name) or "RequestThrow"
	local finishName = (RemoteConfig and RemoteConfig.Throw and RemoteConfig.Throw.Finish and RemoteConfig.Throw.Finish.Name) or "FinishThrow"
	local maxSection = (ThrowConfig and typeof(ThrowConfig.TIMING_SECTIONS) == "table" and #ThrowConfig.TIMING_SECTIONS > 0) and #ThrowConfig.TIMING_SECTIONS or 5

	local threwAny = false
	local maxBatch = 30
	for _ = 1, maxBatch do
		if not State.autoThrow and not State.masterAfk then
			break
		end
		local selected = selectBestBalutForCurrentTime()
		if not selected then
			break
		end
		char, hum, hrp = getRig()
		if not char or not hum or not hrp then
			break
		end
		if selected.tool and selected.tool.Parent == LocalPlayer:FindFirstChildOfClass("Backpack") then
			pcall(function()
				hum:EquipTool(selected.tool)
			end)
			task.wait(0.02)
		end

		State.currentAction = "Throwing " .. selected.name
		local maxPower = getPlayerPower()
		fireRemote(enterName, hrp.CFrame, selected.name)
		task.wait(0.02)
		local okReq = invokeRemote(reqName, maxSection, maxPower)
		if State.trueSkipAnim then
			fireRemote(finishName, nil)
		end
		task.defer(handleThrowUiCleanup)
		State.lastThrowAt = os.clock()
		threwAny = threwAny or okReq
		task.wait(0.03)
	end

	if threwAny then
		task.defer(function()
			handleThrowUiCleanup()
			if State.trueSkipAnim then
				restoreControlsAndGui()
			end
		end)
	end

	return threwAny
end

local function shouldBuyBalut(foodName)
	local info = getFoodInfo(foodName)
	if not info then
		return false
	end
	if (info.Price or 0) <= 0 or info.Hidden or info.RobuxOnly or info.EventOnly or info.CreatorOnly then
		return false
	end
	local starterFood = (FoodConfig and FoodConfig.STARTER_FOOD) or "Penoy"
	if info.Name == starterFood then
		return false
	end
	if State.buyMode == "All Affordable" then
		return true
	end
	local minRank = getBalutRarityRank(State.buyMinRarity)
	return getBalutRarityRank(info.Rarity) >= minRank
end

local function stepAutoBuyBalut()
	if os.clock() - State.lastRollAt < 0.05 then
		return false
	end
	local rollMarker = getRollMarker()
	local _, _, hrp = getRig()
	if rollMarker and hrp then
		local maxDist = (FoodRollConfig and FoodRollConfig.MAX_DISTANCE) or 45
		if (hrp.Position - rollMarker.Position).Magnitude > maxDist - 4 then
			State.currentAction = "Walking to Roll"
			walkTo(rollMarker.Position, 8, 10, function()
				return not State.autoBuyBalut and not State.masterAfk
			end)
		end
	end

	State.lastRollAt = os.clock()
	State.currentAction = "Rolling Balut"
	local rollName = (RemoteConfig and RemoteConfig.Food and RemoteConfig.Food.Roll and RemoteConfig.Food.Roll.Name) or "RollFood"
	local buyName = (RemoteConfig and RemoteConfig.Food and RemoteConfig.Food.Buy and RemoteConfig.Food.Buy.Name) or "BuyRolledFood"

	local ok, rawRes = invokeRemote(rollName)
	if not ok or typeof(rawRes) ~= "table" then
		return false
	end

	local slots = typeof(rawRes.Results) == "table" and rawRes.Results or rawRes
	local pData = LocalPlayer:FindFirstChild("PlayerData")
	local discVal = pData and (pData:FindFirstChild("Discount") or pData:FindFirstChild("FoodRollDiscount"))
	local discLevel = (discVal and typeof(discVal.Value) == "number") and discVal.Value or 1

	local availableCash = getPlayerCash()
	local toBuy = {}

	for idx, slotData in pairs(slots) do
		if typeof(idx) == "number" and typeof(slotData) == "table" and not slotData.Owned then
			local fName = slotData.Name or slotData.Food
			if typeof(fName) == "string" and shouldBuyBalut(fName) then
				local info = getFoodInfo(fName)
				local rawPrice = slotData.Price or (info and info.Price) or 0
				local finalPrice = (FoodRollConfig and typeof(FoodRollConfig.GetPrice) == "function") and FoodRollConfig.GetPrice(rawPrice, discLevel) or rawPrice
				if availableCash >= finalPrice then
					availableCash = availableCash - finalPrice
					table.insert(toBuy, { idx = idx, name = fName })
				end
			end
		end
	end

	if #toBuy == 0 then
		return false
	end

	local pending = #toBuy
	local boughtAny = false
	for _, entry in ipairs(toBuy) do
		State.currentAction = "Buying " .. entry.name
		task.spawn(function()
			local bOk = invokeRemote(buyName, entry.idx)
			if bOk then
				boughtAny = true
			end
			pending = pending - 1
		end)
	end

	local waitStart = os.clock()
	while pending > 0 and os.clock() - waitStart < 1.5 do
		task.wait(0.01)
	end

	return boughtAny
end

local function shouldBuyVendorFood(foodName)
	local info = getFoodInfo(foodName)
	if not info then
		return false
	end
	if (info.Price or 0) <= 0 or info.Hidden or info.RobuxOnly or info.EventOnly or info.CreatorOnly then
		return false
	end
	if State.vendorBuyMode == "All Affordable" then
		return true
	end
	local minRank = getBalutRarityRank(State.vendorMinRarity)
	return getBalutRarityRank(info.Rarity) >= minRank
end

local function stepNightVendor(forceNow)
	if not forceNow and os.clock() - State.lastVendorCheck < 0.5 then
		return false
	end
	State.lastVendorCheck = os.clock()

	local rem = Workspace:GetAttribute("VendorRemainingSeconds")
	local promptName = (NightMarketConfig and NightMarketConfig.PROMPT_NAME) or "VendorPrompt"
	local vendorPrompt = Workspace:FindFirstChild(promptName, true)
	if (typeof(rem) ~= "number" or rem <= 0) and not vendorPrompt then
		State.lastVendorStatus = "Inactive"
		return false
	end

	local okInfo, info = invokeRemote("VendorInfo")
	if not okInfo or typeof(info) ~= "table" or not info.Active or typeof(info.Items) ~= "table" then
		State.lastVendorStatus = "Inactive"
		return false
	end

	local stockedCount = 0
	local eligibleItems = {}
	for _, entry in ipairs(info.Items) do
		if typeof(entry) == "table" and (entry.Stock or 0) > 0 and typeof(entry.Name) == "string" then
			stockedCount = stockedCount + 1
			if shouldBuyVendorFood(entry.Name) and getPlayerCash() >= (entry.Price or 0) then
				table.insert(eligibleItems, entry)
			end
		end
	end

	local remStr = typeof(rem) == "number" and string.format("%ds left", math.max(0, math.floor(rem))) or "Active"
	State.lastVendorStatus = string.format("%s | Stocked: %d", remStr, stockedCount)

	if #eligibleItems == 0 then
		return false
	end

	local buyDist = (NightMarketConfig and NightMarketConfig.BUY_DISTANCE) or 45
	local bought = false

	for _, entry in ipairs(eligibleItems) do
		vendorPrompt = Workspace:FindFirstChild(promptName, true)
		if vendorPrompt and vendorPrompt.Parent and vendorPrompt.Parent:IsA("BasePart") then
			local _, _, hrp = getRig()
			if hrp and (hrp.Position - vendorPrompt.Parent.Position).Magnitude > buyDist - 8 then
				State.currentAction = "Walking to Vendor"
				walkTo(vendorPrompt.Parent.Position, 10, 10, function()
					return not State.autoNightVendor and not forceNow
				end)
			end
		end

		if getPlayerCash() >= (entry.Price or 0) then
			State.currentAction = "Vendor Buy: " .. entry.Name
			local bOk = invokeRemote("VendorBuy", entry.Name)
			if bOk then
				bought = true
			end
			task.wait(0.04)
		end
	end

	return bought
end

local activeRainBaluts = {}
local activeSantaObjects = {}
local activeOtherEventObjects = {}

local function isInsideAnyPlayerPlotOrCharacter(inst)
	local plots = Workspace:FindFirstChild("Plots") or Workspace:FindFirstChild("Bases")
	if plots and inst:IsDescendantOf(plots) then
		return true
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and inst:IsDescendantOf(plr.Character) then
			return true
		end
	end
	return false
end

local function classifyWorkspaceDescendant(desc)
	if not desc or not desc.Parent then
		return
	end
	if isInsideAnyPlayerPlotOrCharacter(desc) then
		return
	end

	local fullLow = string.lower(desc:GetFullName())
	local nameLow = string.lower(desc.Name)
	local rainEventId = (UlanNgBalutConfig and UlanNgBalutConfig.EVENT_ID) and string.lower(tostring(UlanNgBalutConfig.EVENT_ID)) or "ulanngbalut"
	local santaEventId = (SantaConfig and SantaConfig.EVENT_ID) and string.lower(tostring(SantaConfig.EVENT_ID)) or "santa"
	local paskoEventId = (PaskoConfig and PaskoConfig.EVENT_ID) and string.lower(tostring(PaskoConfig.EVENT_ID)) or "pasko"

	local isSanta = string.find(fullLow, santaEventId, 1, true)
		or string.find(fullLow, paskoEventId, 1, true)
		or string.find(nameLow, "santa", 1, true)
		or string.find(nameLow, "present", 1, true)
		or string.find(nameLow, "gift", 1, true)
		or string.find(nameLow, "aguinaldo", 1, true)
		or string.find(nameLow, "carol", 1, true)
		or string.find(nameLow, "nochebuena", 1, true)
		or string.find(nameLow, "simbang", 1, true)

	if isSanta then
		if desc:IsA("BasePart") or desc:IsA("Model") or desc:IsA("ProximityPrompt") then
			activeSantaObjects[desc] = true
		end
		return
	end

	local isRain = string.find(fullLow, rainEventId, 1, true)
		or string.find(fullLow, "balutrain", 1, true)
		or string.find(fullLow, "rainbalut", 1, true)
		or desc:GetAttribute("IsRainBalut") == true
		or desc:GetAttribute("RainBalut") == true
		or (string.find(fullLow, "event", 1, true) and getFoodInfo(desc.Name) ~= nil)

	if isRain then
		if desc:IsA("BasePart") or desc:IsA("Model") or desc:IsA("ProximityPrompt") then
			activeRainBaluts[desc] = true
		end
		return
	end

	if string.find(fullLow, "event", 1, true) or string.find(fullLow, "salusalo", 1, true) or string.find(fullLow, "budots", 1, true) then
		if desc:IsA("ProximityPrompt") or desc:IsA("TouchTransmitter") then
			activeOtherEventObjects[desc] = true
		end
	end
end

local function getTargetPart(obj)
	if not obj or not obj.Parent then
		return nil
	end
	if obj:IsA("BasePart") then
		return obj
	end
	if obj:IsA("Model") then
		return obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
	end
	if obj:IsA("ProximityPrompt") or obj:IsA("TouchTransmitter") then
		local p = obj.Parent
		if p and p:IsA("BasePart") then
			return p
		elseif p and p:IsA("Model") then
			return p.PrimaryPart or p:FindFirstChildWhichIsA("BasePart", true)
		end
	end
	return nil
end

local function stepSantaAndPaskoEvents()
	local acted = false

	if State.autoPaskoGifts and os.clock() - State.lastSimbangCheck >= 2 then
		State.lastSimbangCheck = os.clock()
		local statusName = (RemoteConfig and RemoteConfig.Pasko and RemoteConfig.Pasko.SimbangStatus and RemoteConfig.Pasko.SimbangStatus.Name) or "SimbangStatus"
		local okStatus, status = invokeRemote(statusName)
		if okStatus and typeof(status) == "table" and status.CanClaim then
			local paskoRemotes = {}
			if RemoteConfig and RemoteConfig.Pasko then
				collectConfigRemoteNames(RemoteConfig.Pasko, paskoRemotes)
			end
			for _, rName in ipairs(paskoRemotes) do
				if rName ~= statusName then
					invokeRemote(rName)
					fireRemote(rName)
					acted = true
				end
			end
		end
	end

	local santaRemotes = {}
	if RemoteConfig then
		collectConfigRemoteNames(RemoteConfig.Santa, santaRemotes)
		if State.autoPaskoGifts then
			collectConfigRemoteNames(RemoteConfig.Pasko, santaRemotes)
		end
	end

	local closestObj = nil
	local closestPart = nil
	local closestDist = math.huge
	local _, _, hrp = getRig()

	for obj in pairs(activeSantaObjects) do
		if not obj or not obj.Parent then
			activeSantaObjects[obj] = nil
		else
			local part = getTargetPart(obj)
			if part and hrp then
				local d = (part.Position - hrp.Position).Magnitude
				if d < closestDist then
					closestDist = d
					closestObj = obj
					closestPart = part
				end
			end
		end
	end

	if closestObj and closestPart then
		State.currentAction = "Santa Event: " .. closestObj.Name
		if closestDist > 8 then
			walkTo(closestPart.Position, 7, 8, function()
				return not State.autoSantaEvents and not State.autoPaskoGifts
			end)
		end

		triggerTouch(closestPart)
		if closestObj:IsA("ProximityPrompt") then
			triggerPrompt(closestObj)
		else
			for _, p in ipairs(closestPart:GetDescendants()) do
				if p:IsA("ProximityPrompt") then
					triggerPrompt(p)
				end
			end
			if closestPart.Parent and closestPart.Parent:IsA("Model") then
				for _, p in ipairs(closestPart.Parent:GetDescendants()) do
					if p:IsA("ProximityPrompt") then
						triggerPrompt(p)
					end
				end
			end
		end

		local objId = closestObj:GetAttribute("Id") or closestObj:GetAttribute("PresentId") or closestObj.Name
		for _, rName in ipairs(santaRemotes) do
			local low = string.lower(rName)
			if string.find(low, "claim") or string.find(low, "collect") or string.find(low, "open") or string.find(low, "gift") or string.find(low, "present") then
				fireRemote(rName, objId)
				invokeRemote(rName, objId)
			end
		end

		acted = true
	end

	return acted
end

local function stepAutoBalutRain()
	local rainRemotes = {}
	if RemoteConfig then
		collectConfigRemoteNames(RemoteConfig.UlanNgBalut, rainRemotes)
		collectConfigRemoteNames(RemoteConfig.BalutRain, rainRemotes)
	end

	local _, _, hrp = getRig()
	if not hrp then
		return false
	end

	local closestObj = nil
	local closestPart = nil
	local closestDist = math.huge

	for obj in pairs(activeRainBaluts) do
		if not obj or not obj.Parent then
			activeRainBaluts[obj] = nil
		else
			local part = getTargetPart(obj)
			if part then
				triggerTouch(part)
				local d = (part.Position - hrp.Position).Magnitude
				if d < closestDist then
					closestDist = d
					closestObj = obj
					closestPart = part
				end
			end
		end
	end

	if not closestObj or not closestPart then
		return false
	end

	State.currentAction = "Balut Rain: " .. closestObj.Name
	if closestDist > 5 then
		walkTo(closestPart.Position, 4, 5, function()
			return not State.autoBalutRain
		end)
	end

	triggerTouch(closestPart)
	if closestObj:IsA("ProximityPrompt") then
		triggerPrompt(closestObj)
	else
		local prompt = closestPart:FindFirstChildWhichIsA("ProximityPrompt", true)
			or (closestPart.Parent and closestPart.Parent:FindFirstChildWhichIsA("ProximityPrompt", true))
		if prompt then
			triggerPrompt(prompt)
		end
	end

	local dropId = closestObj:GetAttribute("Id") or closestObj:GetAttribute("DropId") or closestObj.Name
	for _, rName in ipairs(rainRemotes) do
		fireRemote(rName, dropId)
		invokeRemote(rName, dropId)
	end

	return true
end

local function stepAdminAndOtherEvents()
	local acted = false
	local _, _, hrp = getRig()

	if State.autoAdminEvents then
		local eventModels = Shared and Shared:FindFirstChild("Assets") and Shared.Assets:FindFirstChild("EventModels")
		if eventModels then
			for _, folder in ipairs(eventModels:GetChildren()) do
				if folder:FindFirstChild("Garlic") then
					local evId = folder.Name
					local evRemotes = {}
					if RemoteConfig and RemoteConfig[evId] then
						collectConfigRemoteNames(RemoteConfig[evId], evRemotes)
					end
					for _, rName in ipairs(evRemotes) do
						local low = string.lower(rName)
						if string.find(low, "throw") or string.find(low, "garlic") or string.find(low, "salt") then
							fireRemote(rName)
							acted = true
						end
					end
				end
			end
		end
	end

	if State.autoOtherEvents and hrp then
		for obj in pairs(activeOtherEventObjects) do
			if not obj or not obj.Parent then
				activeOtherEventObjects[obj] = nil
			else
				local part = getTargetPart(obj)
				if part then
					local d = (part.Position - hrp.Position).Magnitude
					if d > 8 then
						State.currentAction = "World Event: " .. part.Name
						walkTo(part.Position, 7, 6, function()
							return not State.autoOtherEvents
						end)
					end
					triggerTouch(part)
					if obj:IsA("ProximityPrompt") then
						triggerPrompt(obj)
					end
					acted = true
					break
				end
			end
		end
	end

	return acted
end

local function stepAutoEquipPets()
	if os.clock() - State.lastPetCheck < 3 then
		return
	end
	State.lastPetCheck = os.clock()
	if not RemoteConfig then
		return
	end
	local petRemotes = {}
	collectConfigRemoteNames(RemoteConfig.Pets, petRemotes)
	collectConfigRemoteNames(RemoteConfig.Animals, petRemotes)
	for _, rName in ipairs(petRemotes) do
		local low = string.lower(rName)
		if string.find(low, "equipbest") or string.find(low, "equip_best") then
			fireRemote(rName)
			invokeRemote(rName)
			return
		end
	end
end

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()

local Window = Rayfield:CreateWindow({
	Name = "Balut Hub",
	LoadingTitle = "Balut Hub",
	LoadingSubtitle = "Fast Auto Farm",
	ConfigurationSaving = {
		Enabled = false,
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
	Flag = "AntiAFK",
	Callback = function(val)
		State.antiAfk = val
	end,
})

local AutoThrowToggle = nil
local AutoBenchToggle = nil
local AutoBuyToggle = nil

local MasterAfkToggle = MainTab:CreateToggle({
	Name = "Master AFK Farm (Bench -> Roll & Buy -> Throw)",
	CurrentValue = false,
	Flag = "MasterAFK",
	Callback = function(val)
		State.masterAfk = val
		State.autoBench = val
		State.autoBuyBalut = val
		State.autoThrow = val
		if AutoBenchToggle and AutoBenchToggle.Set then
			pcall(function()
				AutoBenchToggle:Set(val)
			end)
		end
		if AutoBuyToggle and AutoBuyToggle.Set then
			pcall(function()
				AutoBuyToggle:Set(val)
			end)
		end
		if AutoThrowToggle and AutoThrowToggle.Set then
			pcall(function()
				AutoThrowToggle:Set(val)
			end)
		end
		if not val then
			stopBarTraining()
			restoreControlsAndGui()
			State.currentAction = "Idle"
		end
	end,
})

MainTab:CreateSlider({
	Name = "Master AFK Bench Duration (Seconds)",
	Range = { 0.5, 15 },
	Increment = 0.5,
	Suffix = "s",
	CurrentValue = 2.5,
	Flag = "MasterBenchSeconds",
	Callback = function(val)
		State.masterBenchSeconds = val
	end,
})

MainTab:CreateSection("Pets")
MainTab:CreateToggle({
	Name = "Auto Equip Best Pets",
	CurrentValue = false,
	Flag = "AutoEquipPets",
	Callback = function(val)
		State.autoEquipPets = val
	end,
})

local ThrowTab = Window:CreateTab("Throw & Bench", 4483362458)
ThrowTab:CreateSection("Auto Throw")
AutoThrowToggle = ThrowTab:CreateToggle({
	Name = "Auto Throw",
	CurrentValue = false,
	Flag = "AutoThrow",
	Callback = function(val)
		State.autoThrow = val
		if not val then
			restoreControlsAndGui()
		end
	end,
})

ThrowTab:CreateToggle({
	Name = "Day/Night Smart Rarity",
	CurrentValue = true,
	Flag = "DayNightSmartRarity",
	Callback = function(val)
		State.dayNightSmartRarity = val
	end,
})

ThrowTab:CreateDropdown({
	Name = "Day Minimum Rarity (Falls Back Below)",
	Options = BALUT_RARITY_ORDER,
	CurrentOption = { BALUT_RARITY_ORDER[1] or "Common" },
	MultipleOptions = false,
	Flag = "DayMinRarity",
	Callback = function(opt)
		local selected = typeof(opt) == "table" and opt[1] or opt
		if typeof(selected) == "string" then
			State.dayMinRarity = selected
		end
	end,
})

ThrowTab:CreateToggle({
	Name = "Auto Go Back",
	CurrentValue = true,
	Flag = "AutoGoBack",
	Callback = function(val)
		State.autoGoBack = val
	end,
})

ThrowTab:CreateToggle({
	Name = "True Skip Animation",
	CurrentValue = true,
	Flag = "TrueSkipAnim",
	Callback = function(val)
		State.trueSkipAnim = val
	end,
})

ThrowTab:CreateSection("Auto Bench")
AutoBenchToggle = ThrowTab:CreateToggle({
	Name = "Auto Bench Press",
	CurrentValue = false,
	Flag = "AutoBench",
	Callback = function(val)
		State.autoBench = val
		if not val then
			stopBarTraining()
		end
	end,
})

local BuyTab = Window:CreateTab("Buy", 4483362458)
BuyTab:CreateSection("Balut Shop")
AutoBuyToggle = BuyTab:CreateToggle({
	Name = "Auto Buy Baluts",
	CurrentValue = false,
	Flag = "AutoBuyBalut",
	Callback = function(val)
		State.autoBuyBalut = val
	end,
})

BuyTab:CreateDropdown({
	Name = "Buy Mode",
	Options = { "All Affordable", "Minimum Rarity" },
	CurrentOption = { "All Affordable" },
	MultipleOptions = false,
	Flag = "BuyMode",
	Callback = function(opt)
		local selected = typeof(opt) == "table" and opt[1] or opt
		if typeof(selected) == "string" then
			State.buyMode = selected
		end
	end,
})

BuyTab:CreateDropdown({
	Name = "Minimum Rarity",
	Options = BALUT_RARITY_ORDER,
	CurrentOption = { BALUT_RARITY_ORDER[1] or "Common" },
	MultipleOptions = false,
	Flag = "BuyMinRarity",
	Callback = function(opt)
		local selected = typeof(opt) == "table" and opt[1] or opt
		if typeof(selected) == "string" then
			State.buyMinRarity = selected
		end
	end,
})

local VendorTab = Window:CreateTab("Night Vendor", 4483362458)
VendorTab:CreateSection("Vendor Status")
local VendorStatusParagraph = VendorTab:CreateParagraph({
	Title = "Night Vendor",
	Content = "Checking...",
})

VendorTab:CreateSection("Auto Buy")
VendorTab:CreateToggle({
	Name = "Auto Night Vendor",
	CurrentValue = false,
	Flag = "AutoNightVendor",
	Callback = function(val)
		State.autoNightVendor = val
	end,
})

VendorTab:CreateDropdown({
	Name = "Vendor Buy Mode",
	Options = { "All Affordable", "Minimum Rarity" },
	CurrentOption = { "All Affordable" },
	MultipleOptions = false,
	Flag = "VendorBuyMode",
	Callback = function(opt)
		local selected = typeof(opt) == "table" and opt[1] or opt
		if typeof(selected) == "string" then
			State.vendorBuyMode = selected
		end
	end,
})

VendorTab:CreateDropdown({
	Name = "Vendor Minimum Rarity",
	Options = BALUT_RARITY_ORDER,
	CurrentOption = { BALUT_RARITY_ORDER[1] or "Common" },
	MultipleOptions = false,
	Flag = "VendorMinRarity",
	Callback = function(opt)
		local selected = typeof(opt) == "table" and opt[1] or opt
		if typeof(selected) == "string" then
			State.vendorMinRarity = selected
		end
	end,
})

VendorTab:CreateButton({
	Name = "Buy Vendor Stock Now",
	Callback = function()
		task.spawn(function()
			stepNightVendor(true)
		end)
	end,
})

local EventsTab = Window:CreateTab("Events", 4483362458)
EventsTab:CreateSection("Christmas Events")
EventsTab:CreateToggle({
	Name = "Auto Santa Presents & Carolers",
	CurrentValue = false,
	Flag = "AutoSantaEvents",
	Callback = function(val)
		State.autoSantaEvents = val
	end,
})

EventsTab:CreateToggle({
	Name = "Auto Simbang Gabi & Pasko Gifts",
	CurrentValue = false,
	Flag = "AutoPaskoGifts",
	Callback = function(val)
		State.autoPaskoGifts = val
	end,
})

EventsTab:CreateSection("Admin Abuse Events")
EventsTab:CreateToggle({
	Name = "Auto Balut Rain Pickup",
	CurrentValue = false,
	Flag = "AutoBalutRain",
	Callback = function(val)
		State.autoBalutRain = val
	end,
})

EventsTab:CreateToggle({
	Name = "Auto Admin Events (Budots / Aswang)",
	CurrentValue = false,
	Flag = "AutoAdminEvents",
	Callback = function(val)
		State.autoAdminEvents = val
	end,
})

EventsTab:CreateSection("Other Events")
EventsTab:CreateToggle({
	Name = "Auto Active World Events",
	CurrentValue = false,
	Flag = "AutoOtherEvents",
	Callback = function(val)
		State.autoOtherEvents = val
	end,
})

LocalPlayer.Idled:Connect(function()
	if State.antiAfk then
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.zero)
		end)
	end
end)

for _, desc in ipairs(Workspace:GetDescendants()) do
	classifyWorkspaceDescendant(desc)
end

Workspace.DescendantAdded:Connect(classifyWorkspaceDescendant)
Workspace.DescendantRemoving:Connect(function(desc)
	activeRainBaluts[desc] = nil
	activeSantaObjects[desc] = nil
	activeOtherEventObjects[desc] = nil
end)

RunService.Heartbeat:Connect(function()
	if State.autoThrow or State.masterAfk then
		handleThrowUiCleanup()
	end

	local timeLabel = isNightTime() and "Night" or "Day"
	local targetLabel = (State.dayNightSmartRarity and isNightTime()) and "Best (Night 2x)" or State.dayMinRarity
	local statusText = string.format("Time: %s | Target: %s | Action: %s", timeLabel, targetLabel, State.currentAction)
	if statusText ~= State.lastStatusText then
		State.lastStatusText = statusText
		pcall(function()
			StatusParagraph:Set({
				Title = "Live Status",
				Content = statusText,
			})
		end)
	end

	if State.lastVendorStatus ~= "" then
		local vText = State.lastVendorStatus
		pcall(function()
			VendorStatusParagraph:Set({
				Title = "Night Vendor",
				Content = vText,
			})
		end)
		State.lastVendorStatus = ""
	end
end)

task.spawn(function()
	while true do
		if State.autoEquipPets then
			pcall(stepAutoEquipPets)
		end

		if State.autoNightVendor then
			pcall(stepNightVendor, false)
		end

		if State.autoBalutRain then
			pcall(stepAutoBalutRain)
		end

		if State.autoSantaEvents or State.autoPaskoGifts then
			pcall(stepSantaAndPaskoEvents)
		end

		if State.autoAdminEvents or State.autoOtherEvents then
			pcall(stepAdminAndOtherEvents)
		end

		if State.masterAfk then
			local benchEnd = os.clock() + State.masterBenchSeconds
			while State.masterAfk and os.clock() < benchEnd do
				pcall(stepAutoBench)
				task.wait(0.03)
			end
			stopBarTraining()

			if State.masterAfk then
				local rollsDone = 0
				while State.masterAfk and rollsDone < 25 do
					local bought = false
					local ok, res = pcall(stepAutoBuyBalut)
					if ok and res then
						bought = true
					end
					rollsDone = rollsDone + 1
					if not bought then
						break
					end
					task.wait(0.02)
				end
			end

			if State.masterAfk then
				pcall(performThrowBatch)
			end
		else
			local didAction = false

			if State.autoBuyBalut then
				local ok, bought = pcall(stepAutoBuyBalut)
				if ok and bought then
					didAction = true
				end
			end

			if State.autoThrow then
				local ok, threw = pcall(performThrowBatch)
				if ok and threw then
					didAction = true
				end
			end

			if State.autoBench and not didAction then
				pcall(stepAutoBench)
			elseif not State.autoBench then
				stopBarTraining()
			end
		end

		if not State.masterAfk and not State.autoThrow and not State.autoBench and not State.autoBuyBalut and not State.autoNightVendor and not State.autoSantaEvents and not State.autoPaskoGifts and not State.autoBalutRain and not State.autoAdminEvents and not State.autoOtherEvents then
			State.currentAction = "Idle"
			task.wait(0.15)
		else
			task.wait(0.02)
		end
	end
end)