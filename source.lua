local CURRENT_VERSION = "3.0.0"
local REPO_URL = "https://raw.githubusercontent.com/choimintang/BalutHub/main/source.lua"

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()

local State = {
    AutoUpdate = true,
    AutoRoll = false,
    AutoUpgradeRoll = false,
    MinRarity = "Mythic",
    RarityMode = "Hierarchy",
    SelectedRarities = {
        Common = false,
        UnCommon = false,
        Rare = false,
        Epic = false,
        Legendary = false,
        Mythic = true,
        Divine = true,
        Cosmic = true,
        Eternal = true,
        Secret = true,
        Limited = true
    },
    AutoPullUp = false,
    AutoPullUpX2 = true,
    AutoPullUpUpgrade = false,
    AutoThrow = false,
    SkipThrowAnim = true,
    AutoGoBack = true,
    AutoBalutRain = false,
    AutoSantaPresents = false,
    AutoSantaGifts = false,
    AutoNightMarket = false,
    AutoEquipBest = false,
    AutoFuse = false,
    AutoAnimalIndex = false,
    AutoRebirth = false,
    AutoBaseUpgrade = false,
    AutoClaimRewards = false,
    AntiAFK = true,
    TeleportFallback = false,
    WalkSpeed = 24,
    JumpPower = 50
}

local RARITY_ORDER = {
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
    "Limited"
}

local RARITY_RANK = {}
for i, rarity in ipairs(RARITY_ORDER) do
    RARITY_RANK[rarity] = i
end

local FOOD_RARITY = {
    ["Penoy"] = "Common",
    ["Walang-Hanggang Balut"] = "Eternal",
    ["Bulong"] = "Secret",
    ["Tala"] = "Secret",
    ["Puso"] = "Secret",
    ["Lalim"] = "Secret",
    ["Eklipse"] = "Secret",
    ["Parol"] = "Limited",
    ["Bibingka"] = "Limited",
    ["Puto Bumbong"] = "Limited",
    ["Noche Buena"] = "Limited",
    ["Santa"] = "Limited",
    ["Pista"] = "Limited",
    ["Balete"] = "Limited",
    ["Bawang"] = "Limited",
    ["Bagyo"] = "Limited",
    ["Bakunawa"] = "Limited"
}

local function loadGameConfigs()
    for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
        if desc:IsA("ModuleScript") then
            local lower = desc.Name:lower()
            if lower:find("food") or lower:find("balut") then
                local ok, data = pcall(require, desc)
                if ok and type(data) == "table" then
                    local list = data.Foods or data.Items or data
                    if type(list) == "table" then
                        for k, v in pairs(list) do
                            if type(v) == "table" then
                                local name = v.Name or v.Id or (type(k) == "string" and k or nil)
                                local rarity = v.Rarity or v.Tier
                                if name and rarity and RARITY_RANK[rarity] then
                                    FOOD_RARITY[name] = rarity
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

loadGameConfigs()

local RemoteCache = {}
for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
    if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
        RemoteCache[desc.Name] = desc
    end
end

ReplicatedStorage.DescendantAdded:Connect(function(desc)
    if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
        RemoteCache[desc.Name] = desc
    end
end)

local function getRemote(name)
    local cached = RemoteCache[name]
    if cached and cached.Parent then
        return cached
    end
    for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
        if desc.Name == name and (desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction")) then
            RemoteCache[name] = desc
            return desc
        end
    end
    return nil
end

local function fireRemote(name, ...)
    local remote = getRemote(name)
    if remote and remote:IsA("RemoteEvent") then
        return pcall(remote.FireServer, remote, ...)
    end
    return false
end

local function invokeRemote(name, ...)
    local remote = getRemote(name)
    if remote and remote:IsA("RemoteFunction") then
        return pcall(remote.InvokeServer, remote, ...)
    end
    return false, nil
end

local function checkForUpdate(manual)
    local ok, body = pcall(function()
        return game:HttpGet(REPO_URL)
    end)
    if not ok or type(body) ~= "string" or #body < 100 then
        if manual then
            Rayfield:Notify({
                Title = "BalutHub Updater",
                Content = "Failed to reach GitHub repository.",
                Duration = 3
            })
        end
        return
    end
    local remoteVersion = body:match('CURRENT_VERSION%s*=%s*"([^"]+)"')
    if remoteVersion and (remoteVersion ~= CURRENT_VERSION or manual) then
        if remoteVersion ~= CURRENT_VERSION then
            Rayfield:Notify({
                Title = "BalutHub Auto-Update",
                Content = "Updating " .. CURRENT_VERSION .. " -> " .. remoteVersion,
                Duration = 3
            })
            task.wait(1)
            pcall(function()
                Rayfield:Destroy()
            end)
            local fn = loadstring(body)
            if fn then
                fn()
            end
        elseif manual then
            Rayfield:Notify({
                Title = "BalutHub Updater",
                Content = "Already on latest version (" .. CURRENT_VERSION .. ").",
                Duration = 3
            })
        end
    end
end

local function resolveRarity(item)
    if type(item) == "string" then
        if RARITY_RANK[item] then
            return item
        end
        if FOOD_RARITY[item] then
            return FOOD_RARITY[item]
        end
        for foodName, rarity in pairs(FOOD_RARITY) do
            if item:find(foodName, 1, true) then
                return rarity
            end
        end
    elseif type(item) == "table" then
        if item.Rarity and RARITY_RANK[item.Rarity] then
            return item.Rarity
        end
        local name = item.Name or item.Food or item.Id or item.Item
        if name then
            return resolveRarity(name)
        end
    end
    return "Common"
end

local function passesRarityFilter(item)
    local rarity = resolveRarity(item)
    local rank = RARITY_RANK[rarity] or 1
    if State.RarityMode == "Hierarchy" then
        local minRank = RARITY_RANK[State.MinRarity] or 6
        return rank >= minRank
    else
        return State.SelectedRarities[rarity] == true
    end
end

local function getCharacter()
    local char = LocalPlayer.Character
    if not char then
        return nil, nil, nil
    end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    return char, hrp, hum
end

local WalkTask = {
    Target = nil,
    Priority = 0,
    ArrivalDist = 5,
    OnArrive = nil,
    Waypoints = {},
    WaypointIndex = 1,
    LastPathTime = 0,
    LastTargetPos = nil,
    StuckTimer = 0,
    LastPos = nil
}

local function setWalkTarget(pos, priority, arrivalDist, onArrive)
    if not pos then
        return
    end
    if WalkTask.Target and WalkTask.Priority > priority then
        return
    end
    WalkTask.Target = pos
    WalkTask.Priority = priority
    WalkTask.ArrivalDist = arrivalDist or 5
    WalkTask.OnArrive = onArrive
end

local function clearWalkTarget(priority)
    if not priority or WalkTask.Priority <= priority then
        WalkTask.Target = nil
        WalkTask.Priority = 0
        WalkTask.OnArrive = nil
        WalkTask.Waypoints = {}
        WalkTask.WaypointIndex = 1
        WalkTask.StuckTimer = 0
    end
end

local function computePath(startPos, goalPos)
    local path = PathfindingService:CreatePath({
        AgentRadius = 2,
        AgentHeight = 5,
        AgentCanJump = true,
        WaypointSpacing = 4
    })
    local ok = pcall(function()
        path:ComputeAsync(startPos, goalPos)
    end)
    if ok and path.Status == Enum.PathStatus.Success then
        return path:GetWaypoints()
    end
    return nil
end

task.spawn(function()
    while true do
        task.wait(0.05)
        local _, hrp, hum = getCharacter()
        if hrp and hum and hum.Health > 0 then
            hum.WalkSpeed = State.WalkSpeed
            if hum.UseJumpPower then
                hum.JumpPower = State.JumpPower
            end

            local target = WalkTask.Target
            if target then
                local flatDist = (Vector3.new(target.X, hrp.Position.Y, target.Z) - hrp.Position).Magnitude
                local fullDist = (target - hrp.Position).Magnitude

                if flatDist <= WalkTask.ArrivalDist or fullDist <= WalkTask.ArrivalDist + 1.5 then
                    local cb = WalkTask.OnArrive
                    clearWalkTarget(WalkTask.Priority)
                    if cb then
                        task.spawn(cb)
                    end
                else
                    local now = os.clock()
                    local needRecompute = (#WalkTask.Waypoints == 0)
                        or (now - WalkTask.LastPathTime >= 0.75)
                        or (WalkTask.LastTargetPos and (WalkTask.LastTargetPos - target).Magnitude > 4)

                    if needRecompute then
                        local wps = computePath(hrp.Position, target)
                        WalkTask.LastPathTime = now
                        WalkTask.LastTargetPos = target
                        if wps and #wps > 1 then
                            WalkTask.Waypoints = wps
                            WalkTask.WaypointIndex = 2
                        else
                            WalkTask.Waypoints = {}
                            WalkTask.WaypointIndex = 1
                        end
                    end

                    local moveDest = target
                    if #WalkTask.Waypoints > 0 then
                        local wp = WalkTask.Waypoints[WalkTask.WaypointIndex]
                        if wp then
                            local wpDist = (Vector3.new(wp.Position.X, hrp.Position.Y, wp.Position.Z) - hrp.Position).Magnitude
                            if wpDist < 3.2 and WalkTask.WaypointIndex < #WalkTask.Waypoints then
                                WalkTask.WaypointIndex = WalkTask.WaypointIndex + 1
                                wp = WalkTask.Waypoints[WalkTask.WaypointIndex]
                            end
                            if wp then
                                moveDest = wp.Position
                                if wp.Action == Enum.PathWaypointAction.Jump then
                                    hum.Jump = true
                                end
                            end
                        end
                    end

                    hum:MoveTo(moveDest)

                    if WalkTask.LastPos then
                        local moved = (hrp.Position - WalkTask.LastPos).Magnitude
                        if moved < 0.15 then
                            WalkTask.StuckTimer = WalkTask.StuckTimer + 0.05
                            if WalkTask.StuckTimer >= 0.45 and math.floor(WalkTask.StuckTimer * 20) % 8 == 0 then
                                hum.Jump = true
                                WalkTask.Waypoints = {}
                            end
                            if State.TeleportFallback and WalkTask.StuckTimer >= 6 then
                                hrp.CFrame = CFrame.new(target + Vector3.new(0, 3, 0))
                                WalkTask.StuckTimer = 0
                            end
                        else
                            WalkTask.StuckTimer = 0
                        end
                    end
                    WalkTask.LastPos = hrp.Position
                end
            else
                WalkTask.LastPos = nil
                WalkTask.StuckTimer = 0
            end
        end
    end
end)

local function triggerPrompt(prompt)
    if not prompt or not prompt:IsA("ProximityPrompt") then
        return
    end
    if fireproximityprompt then
        pcall(fireproximityprompt, prompt)
    else
        pcall(function()
            prompt:InputHoldBegin()
            task.wait((prompt.HoldDuration or 0) + 0.05)
            prompt:InputHoldEnd()
        end)
    end
end

local function triggerClick(detector)
    if not detector or not detector:IsA("ClickDetector") then
        return
    end
    if fireclickdetector then
        pcall(fireclickdetector, detector)
    end
end

local function triggerTouch(part)
    local _, hrp = getCharacter()
    if hrp and part and part:IsA("BasePart") and firetouchinterest then
        pcall(firetouchinterest, hrp, part, 0)
        task.wait(0.05)
        pcall(firetouchinterest, hrp, part, 1)
    end
end

local function interactWithObject(obj)
    if not obj or not obj.Parent then
        return
    end
    local prompt = obj:IsA("ProximityPrompt") and obj or obj:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt then
        triggerPrompt(prompt)
    end
    local click = obj:IsA("ClickDetector") and obj or obj:FindFirstChildWhichIsA("ClickDetector", true)
    if click then
        triggerClick(click)
    end
    if obj:IsA("BasePart") then
        if obj:FindFirstChildOfClass("TouchTransmitter") then
            triggerTouch(obj)
        end
    else
        for _, child in ipairs(obj:GetDescendants()) do
            if child:IsA("BasePart") and child:FindFirstChildOfClass("TouchTransmitter") then
                triggerTouch(child)
            end
        end
    end
end

local function getObjectPosition(obj)
    if not obj or not obj.Parent then
        return nil
    end
    if obj:IsA("BasePart") then
        return obj.Position
    elseif obj:IsA("Model") then
        if obj.PrimaryPart then
            return obj.PrimaryPart.Position
        end
        local part = obj:FindFirstChildWhichIsA("BasePart", true)
        if part then
            return part.Position
        end
    else
        local parent = obj.Parent
        if parent and parent:IsA("BasePart") then
            return parent.Position
        elseif parent and parent:IsA("Model") then
            return getObjectPosition(parent)
        end
    end
    return nil
end

local StationCache = {}

local function findStationPosition(key, patterns)
    if StationCache[key] then
        return StationCache[key]
    end
    for _, desc in ipairs(Workspace:GetDescendants()) do
        local nameLower = desc.Name:lower()
        for _, pat in ipairs(patterns) do
            if nameLower:find(pat, 1, true) then
                local pos = getObjectPosition(desc)
                if pos then
                    StationCache[key] = pos
                    return pos
                end
            end
        end
    end
    return nil
end

local function clickGuiButton(btn)
    if not btn or not btn:IsA("GuiButton") then
        return
    end
    if firesignal then
        pcall(firesignal, btn.MouseButton1Click)
        pcall(firesignal, btn.Activated)
    end
end

local function handlePostThrowCleanup()
    local cam = Workspace.CurrentCamera
    local _, hrp, hum = getCharacter()
    if cam and hum then
        cam.CameraType = Enum.CameraType.Custom
        cam.CameraSubject = hum
    end
    if hum then
        hum.PlatformStand = false
        for _, track in ipairs(hum:GetPlayingAnimationTracks()) do
            local animName = track.Name:lower()
            if animName:find("throw") or animName:find("windup") or animName:find("release") then
                pcall(track.Stop, track, 0)
            end
        end
    end
    if hrp then
        hrp.Anchored = false
    end
    if State.AutoGoBack then
        for _, gui in ipairs(PlayerGui:GetDescendants()) do
            if gui:IsA("GuiButton") and gui.Visible then
                local n = gui.Name:lower()
                local t = ""
                if gui:IsA("TextButton") then
                    t = gui.Text:lower()
                else
                    local lbl = gui:FindFirstChildWhichIsA("TextLabel", true)
                    if lbl then
                        t = lbl.Text:lower()
                    end
                end
                if n:find("back") or t:find("go back") or t == "back" or t:find("return") then
                    clickGuiButton(gui)
                end
            end
        end
    end
end

local function triggerSkipGui()
    for _, gui in ipairs(PlayerGui:GetDescendants()) do
        if gui:IsA("GuiButton") and gui.Visible then
            local n = gui.Name:lower()
            local t = gui:IsA("TextButton") and gui.Text:lower() or ""
            if n:find("skip") or t:find("skip") then
                clickGuiButton(gui)
            end
        end
    end
end

task.spawn(function()
    while true do
        task.wait(0.25)
        if State.AutoRoll then
            local stationPos = findStationPosition("RollStation", {"rollstation", "foodroll", "gacha", "rollpad", "balutroll"})
            local _, hrp = getCharacter()
            if stationPos and hrp and (hrp.Position - stationPos).Magnitude > 14 then
                setWalkTarget(stationPos, 2, 8)
            else
                local ok, rolled = invokeRemote("RollFood")
                if ok and rolled ~= nil then
                    if passesRarityFilter(rolled) then
                        invokeRemote("BuyRolledFood")
                    end
                end
                if State.AutoUpgradeRoll then
                    invokeRemote("UpgradeFoodRoll")
                end
            end
        end
    end
end)

task.spawn(function()
    local lastX2 = 0
    local lastUpgrade = 0
    local wasAutoPulling = false
    while true do
        task.wait(0.35)
        if State.AutoPullUp then
            wasAutoPulling = true
            local barPos = findStationPosition("PullUpBar", {"pullup", "pull_up", "gym", "barstation"})
            local _, hrp = getCharacter()
            if barPos and hrp and (hrp.Position - barPos).Magnitude > 12 then
                setWalkTarget(barPos, 2, 6, function()
                    local nearestBar = nil
                    local bestDist = 18
                    for _, desc in ipairs(Workspace:GetDescendants()) do
                        if desc:IsA("ProximityPrompt") then
                            local pos = getObjectPosition(desc)
                            if pos and (pos - barPos).Magnitude < bestDist then
                                bestDist = (pos - barPos).Magnitude
                                nearestBar = desc
                            end
                        end
                    end
                    if nearestBar then
                        triggerPrompt(nearestBar)
                    end
                end)
            else
                fireRemote("SetAutoClick", true)
                local now = os.clock()
                if State.AutoPullUpX2 and (now - lastX2 >= 6.1) then
                    lastX2 = now
                    invokeRemote("RequestPullUpBarX2Boost")
                end
                if State.AutoPullUpUpgrade and (now - lastUpgrade >= 5) then
                    lastUpgrade = now
                    invokeRemote("RequestPullUpBarUpgrade")
                end
            end
        elseif wasAutoPulling then
            wasAutoPulling = false
            fireRemote("SetAutoClick", false)
            fireRemote("RequestPullUpBarStopTraining")
        end
    end
end)

task.spawn(function()
    local lastThrowTime = 0
    while true do
        task.wait(0.25)
        if State.AutoThrow then
            local now = os.clock()
            if now - lastThrowTime >= 3.15 then
                local throwPos = findStationPosition("ThrowPad", {"throwpad", "throwstation", "throwzone", "arena"})
                local _, hrp = getCharacter()
                if throwPos and hrp and (hrp.Position - throwPos).Magnitude > 14 then
                    setWalkTarget(throwPos, 3, 8)
                else
                    lastThrowTime = now
                    fireRemote("EnterThrow")
                    task.wait(0.1)
                    invokeRemote("RequestThrow", 1.05)
                    if State.SkipThrowAnim then
                        task.wait(0.12)
                        fireRemote("FinishThrow")
                        triggerSkipGui()
                        task.wait(0.1)
                        fireRemote("FinishThrow")
                    end
                    task.wait(0.15)
                    handlePostThrowCleanup()
                end
            end
        end
    end
end)

local ActiveUlanDrops = {}

local function setupUlanListeners()
    local dropRemote = getRemote("UlanDrop")
    if dropRemote and dropRemote:IsA("RemoteEvent") then
        dropRemote.OnClientEvent:Connect(function(data)
            if type(data) == "table" then
                local id = data.Id or data.DropId or data.id or tostring(os.clock())
                ActiveUlanDrops[id] = data
            elseif data ~= nil then
                ActiveUlanDrops[tostring(data)] = data
            end
        end)
    end
    local caughtRemote = getRemote("UlanCaught")
    if caughtRemote and caughtRemote:IsA("RemoteEvent") then
        caughtRemote.OnClientEvent:Connect(function(id)
            if id ~= nil then
                ActiveUlanDrops[tostring(id)] = nil
            end
        end)
    end
end

setupUlanListeners()

local function findNearestUlanDrop()
    local _, hrp = getCharacter()
    if not hrp then
        return nil, nil
    end
    local bestObj = nil
    local bestPos = nil
    local bestDist = math.huge

    for _, desc in ipairs(Workspace:GetDescendants()) do
        local n = desc.Name:lower()
        if n:find("ulan") or n:find("balutdrop") or n:find("raindrop") or n:find("rainbalut") then
            local pos = getObjectPosition(desc)
            if pos then
                local d = (pos - hrp.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestObj = desc
                    bestPos = pos
                end
            end
        end
    end

    for id, data in pairs(ActiveUlanDrops) do
        if type(data) == "Instance" and data.Parent then
            local pos = getObjectPosition(data)
            if pos then
                local d = (pos - hrp.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestObj = data
                    bestPos = pos
                end
            end
        elseif type(data) == "table" then
            local pos = data.Position or data.Pos or data.TargetPos
            if typeof(pos) == "Vector3" then
                local d = (pos - hrp.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestObj = data.Id or data.DropId or id
                    bestPos = pos
                end
            end
        end
    end

    return bestObj, bestPos
end

task.spawn(function()
    local lastPoll = 0
    while true do
        task.wait(0.2)
        if State.AutoBalutRain then
            local now = os.clock()
            if now - lastPoll >= 2 then
                lastPoll = now
                local ok, drops = invokeRemote("UlanGetDrops")
                if ok and type(drops) == "table" then
                    for k, v in pairs(drops) do
                        local key = (type(v) == "table" and (v.Id or v.DropId)) or k
                        ActiveUlanDrops[tostring(key)] = v
                    end
                end
            end

            for id, data in pairs(ActiveUlanDrops) do
                local dropArg = (type(data) == "table" and (data.Id or data.DropId)) or data
                fireRemote("UlanCatch", dropArg)
                if tostring(dropArg) ~= id then
                    fireRemote("UlanCatch", id)
                end
            end

            local dropObj, dropPos = findNearestUlanDrop()
            if dropPos then
                setWalkTarget(dropPos, 5, 6, function()
                    if typeof(dropObj) == "Instance" then
                        interactWithObject(dropObj)
                        fireRemote("UlanCatch", dropObj.Name)
                        fireRemote("UlanCatch", dropObj)
                    elseif dropObj ~= nil then
                        fireRemote("UlanCatch", dropObj)
                    end
                end)
            end
        end
    end
end)

local ClaimedPresents = setmetatable({}, { __mode = "k" })

local function findNearestSantaPresent()
    local _, hrp = getCharacter()
    if not hrp then
        return nil, nil
    end
    local bestObj = nil
    local bestPos = nil
    local bestDist = math.huge

    for _, desc in ipairs(Workspace:GetDescendants()) do
        if not ClaimedPresents[desc] then
            local n = desc.Name:lower()
            if (n:find("present") or n:find("santagift") or n:find("paskogift") or (n:find("gift") and not n:find("gui"))) then
                if desc:IsA("Model") or desc:IsA("BasePart") then
                    local hasInteract = desc:FindFirstChildWhichIsA("ProximityPrompt", true)
                        or desc:FindFirstChildWhichIsA("ClickDetector", true)
                        or desc:FindFirstChildWhichIsA("TouchTransmitter", true)
                    if hasInteract then
                        local pos = getObjectPosition(desc)
                        if pos then
                            local d = (pos - hrp.Position).Magnitude
                            if d < bestDist then
                                bestDist = d
                                bestObj = desc
                                bestPos = pos
                            end
                        end
                    end
                end
            end
        end
    end
    return bestObj, bestPos
end

task.spawn(function()
    while true do
        task.wait(0.25)
        if State.AutoSantaPresents then
            local present, pos = findNearestSantaPresent()
            if present and pos then
                setWalkTarget(pos, 6, 5, function()
                    if present and present.Parent then
                        interactWithObject(present)
                        ClaimedPresents[present] = true
                    end
                end)
            end
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(10)
        if State.AutoSantaGifts then
            invokeRemote("SimbangGabiStatus")
            task.wait(0.2)
            invokeRemote("SimbangGabiClaim")
            task.wait(0.2)
            invokeRemote("PaskoAguinaldo")
            task.wait(0.2)
            invokeRemote("PaskoCarolerAvatars")
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(2)
        if State.AutoNightMarket then
            local vendorPrompt = nil
            for _, desc in ipairs(Workspace:GetDescendants()) do
                if desc:IsA("ProximityPrompt") and desc.Enabled and desc.Name == "VendorPrompt" then
                    vendorPrompt = desc
                    break
                end
            end
            if vendorPrompt then
                local vPos = getObjectPosition(vendorPrompt)
                if vPos then
                    setWalkTarget(vPos, 4, 6, function()
                        triggerPrompt(vendorPrompt)
                    end)
                end
            end
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(5)
        if State.AutoEquipBest then
            fireRemote("EquipBestAnimals")
            invokeRemote("EquipBestAnimals")
        end
        if State.AutoAnimalIndex then
            invokeRemote("ClaimAllAnimalRewards")
        end
        if State.AutoFuse then
            local ok, owned = invokeRemote("GetOwnedFoods")
            if ok and type(owned) == "table" then
                local counts = {}
                for _, entry in ipairs(owned) do
                    if type(entry) == "table" and not entry.Equipped then
                        local key = entry.Name or entry.Id
                        if key then
                            counts[key] = counts[key] or {}
                            table.insert(counts[key], entry.UniqueId or entry.Id or key)
                        end
                    end
                end
                for _, ids in pairs(counts) do
                    if #ids >= 3 then
                        invokeRemote("FusePets", { ids[1], ids[2], ids[3] })
                        task.wait(0.5)
                    end
                end
            end
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(4)
        if State.AutoRebirth then
            fireRemote("RequestRebirth")
            invokeRemote("RequestRebirth")
        end
        if State.AutoBaseUpgrade then
            fireRemote("RequestBaseUpgrade")
            invokeRemote("RequestBaseUpgrade")
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(15)
        if State.AutoClaimRewards then
            invokeRemote("ClaimDailyReward")
            task.wait(0.2)
            invokeRemote("ClaimPlaytimeReward")
            task.wait(0.2)
            invokeRemote("ClaimOfflineEarnings")
            task.wait(0.2)
            invokeRemote("OGClaim")
        end
    end
end)

LocalPlayer.Idled:Connect(function()
    if State.AntiAFK then
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end
end)

local Window = Rayfield:CreateWindow({
    Name = "BalutHub v" .. CURRENT_VERSION,
    LoadingTitle = "BalutHub",
    LoadingSubtitle = "Roll and Throw a Balut",
    ConfigurationSaving = {
        Enabled = true,
        FolderName = "BalutHub",
        FileName = "Config"
    }
})

local FarmTab = Window:CreateTab("Auto Farm", 4483362458)

FarmTab:CreateSection("Balut Rolling & Rarity Hierarchy")

FarmTab:CreateToggle({
    Name = "Auto Roll & Buy Balut",
    CurrentValue = false,
    Flag = "AutoRoll",
    Callback = function(v)
        State.AutoRoll = v
        if not v then
            fireRemote("AutoRollStop")
            clearWalkTarget(2)
        end
    end
})

FarmTab:CreateToggle({
    Name = "Auto Upgrade Food Roll",
    CurrentValue = false,
    Flag = "AutoUpgradeRoll",
    Callback = function(v)
        State.AutoUpgradeRoll = v
    end
})

FarmTab:CreateDropdown({
    Name = "Rarity Filter Mode",
    Options = { "Hierarchy", "Specific" },
    CurrentOption = { "Hierarchy" },
    MultipleOptions = false,
    Flag = "RarityMode",
    Callback = function(opt)
        State.RarityMode = opt[1] or "Hierarchy"
    end
})

FarmTab:CreateDropdown({
    Name = "Minimum Rarity (Hierarchy)",
    Options = RARITY_ORDER,
    CurrentOption = { "Mythic" },
    MultipleOptions = false,
    Flag = "MinRarity",
    Callback = function(opt)
        State.MinRarity = opt[1] or "Mythic"
    end
})

FarmTab:CreateDropdown({
    Name = "Specific Rarities (Specific Mode)",
    Options = RARITY_ORDER,
    CurrentOption = { "Mythic", "Divine", "Cosmic", "Eternal", "Secret", "Limited" },
    MultipleOptions = true,
    Flag = "SpecificRarities",
    Callback = function(opts)
        for _, r in ipairs(RARITY_ORDER) do
            State.SelectedRarities[r] = false
        end
        for _, r in ipairs(opts) do
            State.SelectedRarities[r] = true
        end
    end
})

FarmTab:CreateSection("Training & Throwing")

FarmTab:CreateToggle({
    Name = "Auto Pull-Up Bar Training",
    CurrentValue = false,
    Flag = "AutoPullUp",
    Callback = function(v)
        State.AutoPullUp = v
        if not v then
            clearWalkTarget(2)
        end
    end
})

FarmTab:CreateToggle({
    Name = "Auto Claim X2 Boost Orb (6s)",
    CurrentValue = true,
    Flag = "AutoPullUpX2",
    Callback = function(v)
        State.AutoPullUpX2 = v
    end
})

FarmTab:CreateToggle({
    Name = "Auto Upgrade Pull-Up Bar (Max 19)",
    CurrentValue = false,
    Flag = "AutoPullUpUpgrade",
    Callback = function(v)
        State.AutoPullUpUpgrade = v
    end
})

FarmTab:CreateToggle({
    Name = "Auto Perfect Throw (1.05x)",
    CurrentValue = false,
    Flag = "AutoThrow",
    Callback = function(v)
        State.AutoThrow = v
        if not v then
            clearWalkTarget(3)
        end
    end
})

FarmTab:CreateToggle({
    Name = "Actual Skip Throw Animation",
    CurrentValue = true,
    Flag = "SkipThrowAnim",
    Callback = function(v)
        State.SkipThrowAnim = v
    end
})

FarmTab:CreateToggle({
    Name = "Auto Click Go Back After Throw",
    CurrentValue = true,
    Flag = "AutoGoBack",
    Callback = function(v)
        State.AutoGoBack = v
    end
})

local EventTab = Window:CreateTab("Events & Market", 4483362458)

EventTab:CreateSection("Balut Rain & Pasko Events")

EventTab:CreateToggle({
    Name = "Auto Catch Balut Rain (Ulan ng Balut)",
    CurrentValue = false,
    Flag = "AutoBalutRain",
    Callback = function(v)
        State.AutoBalutRain = v
        if not v then
            clearWalkTarget(5)
        end
    end
})

EventTab:CreateToggle({
    Name = "Auto Collect Santa Presents (Walk)",
    CurrentValue = false,
    Flag = "AutoSantaPresents",
    Callback = function(v)
        State.AutoSantaPresents = v
        if not v then
            clearWalkTarget(6)
        end
    end
})

EventTab:CreateToggle({
    Name = "Auto Claim Santa Gifts (Simbang Gabi / Aguinaldo)",
    CurrentValue = false,
    Flag = "AutoSantaGifts",
    Callback = function(v)
        State.AutoSantaGifts = v
    end
})

EventTab:CreateButton({
    Name = "Claim Santa Gifts Now",
    Callback = function()
        invokeRemote("SimbangGabiStatus")
        invokeRemote("SimbangGabiClaim")
        invokeRemote("PaskoAguinaldo")
        invokeRemote("PaskoCarolerAvatars")
    end
})

EventTab:CreateSection("Night Market")

EventTab:CreateToggle({
    Name = "Auto Walk to Night Market Vendor",
    CurrentValue = false,
    Flag = "AutoNightMarket",
    Callback = function(v)
        State.AutoNightMarket = v
        if not v then
            clearWalkTarget(4)
        end
    end
})

local PetsTab = Window:CreateTab("Pets & Base", 4483362458)

PetsTab:CreateSection("Pet Automation")

PetsTab:CreateToggle({
    Name = "Auto Equip Best Animals",
    CurrentValue = false,
    Flag = "AutoEquipBest",
    Callback = function(v)
        State.AutoEquipBest = v
    end
})

PetsTab:CreateToggle({
    Name = "Auto Fuse Pets (3 Required)",
    CurrentValue = false,
    Flag = "AutoFuse",
    Callback = function(v)
        State.AutoFuse = v
    end
})

PetsTab:CreateToggle({
    Name = "Auto Claim Animal Index Rewards",
    CurrentValue = false,
    Flag = "AutoAnimalIndex",
    Callback = function(v)
        State.AutoAnimalIndex = v
    end
})

PetsTab:CreateSection("Progression")

PetsTab:CreateToggle({
    Name = "Auto Rebirth",
    CurrentValue = false,
    Flag = "AutoRebirth",
    Callback = function(v)
        State.AutoRebirth = v
    end
})

PetsTab:CreateToggle({
    Name = "Auto Base Upgrade",
    CurrentValue = false,
    Flag = "AutoBaseUpgrade",
    Callback = function(v)
        State.AutoBaseUpgrade = v
    end
})

local MiscTab = Window:CreateTab("Movement & Misc", 4483362458)

MiscTab:CreateSection("20Hz Pathfinder Movement")

MiscTab:CreateSlider({
    Name = "WalkSpeed",
    Range = { 16, 100 },
    Increment = 1,
    CurrentValue = 24,
    Flag = "WalkSpeed",
    Callback = function(v)
        State.WalkSpeed = v
    end
})

MiscTab:CreateSlider({
    Name = "JumpPower",
    Range = { 50, 150 },
    Increment = 5,
    CurrentValue = 50,
    Flag = "JumpPower",
    Callback = function(v)
        State.JumpPower = v
    end
})

MiscTab:CreateToggle({
    Name = "Teleport Fallback If Stuck > 6s",
    CurrentValue = false,
    Flag = "TeleportFallback",
    Callback = function(v)
        State.TeleportFallback = v
    end
})

MiscTab:CreateButton({
    Name = "Stop Current Walk / Unstick",
    Callback = function()
        clearWalkTarget(99)
        handlePostThrowCleanup()
    end
})

MiscTab:CreateSection("Rewards, Codes & Updates")

MiscTab:CreateToggle({
    Name = "Auto Claim Daily / Playtime / Offline / OG",
    CurrentValue = false,
    Flag = "AutoClaimRewards",
    Callback = function(v)
        State.AutoClaimRewards = v
    end
})

MiscTab:CreateButton({
    Name = "Redeem All Discovered Codes",
    Callback = function()
        for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
            if desc:IsA("ModuleScript") and desc.Name:lower():find("code") then
                local ok, data = pcall(require, desc)
                if ok and type(data) == "table" then
                    for k, v in pairs(data) do
                        local code = type(k) == "string" and k or (type(v) == "table" and (v.Code or v.Name)) or (type(v) == "string" and v)
                        if code and #code >= 3 then
                            invokeRemote("RedeemCode", code)
                            task.wait(0.15)
                        end
                    end
                end
            end
        end
    end
})

MiscTab:CreateToggle({
    Name = "Anti-AFK",
    CurrentValue = true,
    Flag = "AntiAFK",
    Callback = function(v)
        State.AntiAFK = v
    end
})

MiscTab:CreateToggle({
    Name = "Auto-Update From GitHub on Launch",
    CurrentValue = true,
    Flag = "AutoUpdate",
    Callback = function(v)
        State.AutoUpdate = v
    end
})

MiscTab:CreateButton({
    Name = "Check & Apply GitHub Update Now",
    Callback = function()
        checkForUpdate(true)
    end
})

task.spawn(function()
    task.wait(2)
    if State.AutoUpdate then
        checkForUpdate(false)
    end
end)
