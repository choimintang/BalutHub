local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local PathfindingService = game:GetService("PathfindingService")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local Rayfield = loadstring(game:HttpGet("https://sirius.menu/rayfield"))()

local GameConfig = {
    PerfectMultiplier = 1.05,
    ThrowInterval = 3,
    PullUpMaxLevel = 19,
    PullUpX2Interval = 6,
    PetsRequired = 3,
    VendorPromptName = "VendorPrompt",
    NightMarketPositions = {},
    DiscoveredCodes = {},
    LastSync = 0
}

local State = {
    AutoSyncGame = true,
    AutoRoll = false,
    AutoUpgradeRoll = false,
    MinRarity = "Mythic",
    RarityMode = "Hierarchy",
    SelectedRarities = {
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
    AutoRedeemCodes = false,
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
local FOOD_RARITY = {}
local FOOD_DATA = {}
local PET_DATA = {}
local RemoteMap = {}
local RemoteCache = {}
local StationCache = {}
local RedeemedCodes = {}

local MinRarityDropdown = nil
local SpecificRaritiesDropdown = nil

local function rebuildRarityRanks()
    RARITY_RANK = {}
    for i, r in ipairs(RARITY_ORDER) do
        RARITY_RANK[r] = i
    end
end

rebuildRarityRanks()

local function isConfigModule(inst)
    if not inst:IsA("ModuleScript") then
        return false
    end
    if inst:FindFirstAncestor("Configs") or inst:FindFirstAncestor("Shared") or inst:FindFirstAncestor("Data") then
        return true
    end
    local n = inst.Name:lower()
    local keywords = {
        "config", "shared", "data", "food", "balut", "throw",
        "pullup", "pull_up", "fuse", "night", "market", "code",
        "redeem", "remote", "animal", "pet", "pasko", "santa",
        "ulan", "rain", "rarity", "area", "update", "reward",
        "boost", "rebirth", "base"
    }
    for _, kw in ipairs(keywords) do
        if n:find(kw, 1, true) then
            return true
        end
    end
    return false
end

local function extractRemoteMap(tbl)
    for k, v in pairs(tbl) do
        if type(k) == "string" and type(v) == "string" then
            RemoteMap[k] = v
        elseif type(v) == "table" then
            extractRemoteMap(v)
        end
    end
end

local function extractRarities(tbl)
    local candidates = {}
    local isArray = (#tbl > 0)
    if isArray then
        local allStrings = true
        for _, v in ipairs(tbl) do
            if type(v) ~= "string" then
                allStrings = false
                break
            end
        end
        if allStrings and #tbl >= 4 then
            RARITY_ORDER = {}
            for _, v in ipairs(tbl) do
                table.insert(RARITY_ORDER, v)
            end
            rebuildRarityRanks()
            return
        end
    end

    for k, v in pairs(tbl) do
        if type(v) == "table" then
            local name = v.Name or v.Id or (type(k) == "string" and k or nil)
            local weight = v.Order or v.Rank or v.Index or v.Odds or v.Weight or v.Chance or v.Multiplier
            if name and type(weight) == "number" then
                table.insert(candidates, { name = name, weight = weight })
            end
        elseif type(k) == "string" and type(v) == "number" then
            table.insert(candidates, { name = k, weight = v })
        end
    end

    if #candidates >= 4 then
        table.sort(candidates, function(a, b)
            return a.weight < b.weight
        end)
        RARITY_ORDER = {}
        for _, entry in ipairs(candidates) do
            table.insert(RARITY_ORDER, entry.name)
        end
        rebuildRarityRanks()
    end
end

local function extractFoodEntries(tbl)
    for k, v in pairs(tbl) do
        if type(v) == "table" then
            local name = v.Name or v.FoodName or v.Id or (type(k) == "string" and k or nil)
            local rarity = v.Rarity or v.Tier or v.RarityName
            if name and type(rarity) == "string" then
                FOOD_RARITY[name] = rarity
                FOOD_DATA[name] = v
                if not RARITY_RANK[rarity] then
                    table.insert(RARITY_ORDER, rarity)
                    rebuildRarityRanks()
                end
            else
                extractFoodEntries(v)
            end
        end
    end
end

local function extractPetEntries(tbl)
    for k, v in pairs(tbl) do
        if type(v) == "table" then
            local name = v.Name or v.AnimalName or v.PetName or v.Id or (type(k) == "string" and k or nil)
            local rarity = v.Rarity or v.Tier
            if name and type(rarity) == "string" then
                PET_DATA[name] = v
            else
                extractPetEntries(v)
            end
        end
    end
end

local function extractCodes(tbl, parentKey)
    local ignoreKeys = {
        reward = true, amount = true, type = true, expired = true,
        active = true, enabled = true, description = true, desc = true,
        title = true, id = true, name = true, code = true,
        rarity = true, currency = true, value = true
    }
    for k, v in pairs(tbl) do
        if type(v) == "table" then
            if v.Expired == true or v.Active == false or v.Enabled == false then
            elseif type(v.Code) == "string" and #v.Code >= 3 then
                GameConfig.DiscoveredCodes[v.Code] = true
            elseif type(k) == "string" and #k >= 3 and not ignoreKeys[k:lower()] then
                if v.Reward or v.Amount or v.Currency or v.Type or v.Value or v.Gems or v.Coins or v.Cash then
                    GameConfig.DiscoveredCodes[k] = true
                else
                    extractCodes(v, k)
                end
            else
                extractCodes(v, type(k) == "string" and k or parentKey)
            end
        elseif type(v) == "string" and #v >= 3 then
            local lk = type(k) == "string" and k:lower() or ""
            local lp = parentKey and parentKey:lower() or ""
            if type(k) == "number" or lp:find("code") or lk:find("code") then
                if not ignoreKeys[v:lower()] and not v:find("%s") then
                    GameConfig.DiscoveredCodes[v] = true
                end
            end
        elseif type(k) == "string" and #k >= 3 and not ignoreKeys[k:lower()] and not k:find("%s") then
            if type(v) == "number" or type(v) == "boolean" then
                if v ~= false then
                    GameConfig.DiscoveredCodes[k] = true
                end
            end
        end
    end
end

local function parseConfigTable(modName, data)
    if type(data) ~= "table" then
        return
    end
    local lower = modName:lower()

    if lower:find("remote") then
        extractRemoteMap(data)
    end

    if lower:find("rarity") then
        extractRarities(data)
    end
    if type(data.Rarities) == "table" then
        extractRarities(data.Rarities)
    end
    if type(data.RarityOrder) == "table" then
        extractRarities(data.RarityOrder)
    end

    if lower:find("food") or lower:find("balut") or lower:find("roll") or lower:find("night") then
        extractFoodEntries(data)
    end

    if lower:find("animal") or lower:find("pet") then
        extractPetEntries(data)
    end

    if lower:find("throw") then
        if type(data.MIN_THROW_INTERVAL) == "number" then
            GameConfig.ThrowInterval = data.MIN_THROW_INTERVAL
        elseif type(data.MinThrowInterval) == "number" then
            GameConfig.ThrowInterval = data.MinThrowInterval
        elseif type(data.ThrowInterval) == "number" then
            GameConfig.ThrowInterval = data.ThrowInterval
        end

        local sections = data.Sections or data.TimingSections or data.Zones or data
        if type(sections) == "table" then
            local bestMult = GameConfig.PerfectMultiplier
            for _, sec in pairs(sections) do
                if type(sec) == "table" then
                    local mult = sec.Multiplier or sec.Mult or sec.Power or sec.Value
                    local label = tostring(sec.Label or sec.Name or sec.Text or ""):upper()
                    if type(mult) == "number" then
                        if label:find("PERFECT") or mult > bestMult then
                            bestMult = mult
                        end
                    end
                elseif type(sec) == "number" and sec > 0.5 and sec <= 5 and sec > bestMult then
                    bestMult = sec
                end
            end
            GameConfig.PerfectMultiplier = bestMult
        end
    end

    if lower:find("pullup") or lower:find("pull_up") then
        if type(data.MAX_LEVEL) == "number" then
            GameConfig.PullUpMaxLevel = data.MAX_LEVEL
        elseif type(data.MaxLevel) == "number" then
            GameConfig.PullUpMaxLevel = data.MaxLevel
        end
        if type(data.X2_INTERVAL) == "number" then
            GameConfig.PullUpX2Interval = data.X2_INTERVAL
        elseif type(data.OrbInterval) == "number" then
            GameConfig.PullUpX2Interval = data.OrbInterval
        elseif type(data.BoostInterval) == "number" then
            GameConfig.PullUpX2Interval = data.BoostInterval
        end
    end

    if lower:find("fuse") then
        if type(data.PETS_REQUIRED) == "number" then
            GameConfig.PetsRequired = data.PETS_REQUIRED
        elseif type(data.PetsRequired) == "number" then
            GameConfig.PetsRequired = data.PetsRequired
        elseif type(data.RequiredPets) == "number" then
            GameConfig.PetsRequired = data.RequiredPets
        end
    end

    if lower:find("night") then
        if type(data.VendorPrompt) == "string" then
            GameConfig.VendorPromptName = data.VendorPrompt
        elseif type(data.PromptName) == "string" then
            GameConfig.VendorPromptName = data.PromptName
        end
        GameConfig.NightMarketPositions = {}
        for _, v in pairs(data) do
            if typeof(v) == "Vector3" then
                table.insert(GameConfig.NightMarketPositions, v)
            end
        end
    end

    if lower:find("code") or lower:find("redeem") then
        extractCodes(data, modName)
    elseif type(data.Codes) == "table" then
        extractCodes(data.Codes, "Codes")
    elseif type(data.PromoCodes) == "table" then
        extractCodes(data.PromoCodes, "PromoCodes")
    elseif type(data.ValidCodes) == "table" then
        extractCodes(data.ValidCodes, "ValidCodes")
    end
end

local function scanStringValuesForCodes(root)
    for _, desc in ipairs(root:GetDescendants()) do
        if desc:IsA("StringValue") then
            local pName = desc.Parent and desc.Parent.Name:lower() or ""
            local dName = desc.Name:lower()
            if pName:find("code") or dName:find("code") then
                local val = desc.Value
                if val and #val >= 3 and not val:find("%s") then
                    GameConfig.DiscoveredCodes[val] = true
                end
            end
        end
    end
end

local function syncGameData()
    StationCache = {}
    for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
        if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
            RemoteCache[desc.Name] = desc
        elseif isConfigModule(desc) then
            local ok, data = pcall(require, desc)
            if ok and type(data) == "table" then
                parseConfigTable(desc.Name, data)
            end
        end
    end
    scanStringValuesForCodes(ReplicatedStorage)
    GameConfig.LastSync = os.clock()

    if MinRarityDropdown then
        pcall(function()
            MinRarityDropdown:Refresh(RARITY_ORDER)
        end)
    end
    if SpecificRaritiesDropdown then
        pcall(function()
            SpecificRaritiesDropdown:Refresh(RARITY_ORDER)
        end)
    end
end

syncGameData()

ReplicatedStorage.DescendantAdded:Connect(function(desc)
    if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
        RemoteCache[desc.Name] = desc
    elseif State.AutoSyncGame and isConfigModule(desc) then
        task.defer(function()
            local ok, data = pcall(require, desc)
            if ok and type(data) == "table" then
                parseConfigTable(desc.Name, data)
            end
        end)
    end
end)

local function getRemote(logicalName)
    local targetName = RemoteMap[logicalName] or logicalName
    local cached = RemoteCache[targetName]
    if cached and cached.Parent then
        return cached
    end
    for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
        if desc.Name == targetName and (desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction")) then
            RemoteCache[targetName] = desc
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

local function redeemDiscoveredCodes()
    syncGameData()
    local count = 0
    for code, _ in pairs(GameConfig.DiscoveredCodes) do
        if not RedeemedCodes[code] then
            RedeemedCodes[code] = true
            invokeRemote("RedeemCode", code)
            fireRemote("RedeemCode", code)
            count = count + 1
            task.wait(0.15)
        end
    end
    return count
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
        local explicit = item.Rarity or item.Tier or item.RarityName
        if explicit and RARITY_RANK[explicit] then
            return explicit
        end
        local name = item.Name or item.Food or item.FoodName or item.Id or item.Item
        if name then
            return resolveRarity(name)
        end
    end
    return RARITY_ORDER[1] or "Common"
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
                local n = gui.Name:
