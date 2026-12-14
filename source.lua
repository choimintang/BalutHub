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

local UNSAFE_REQUIRE_MODULES = {
    AnimalsConfig = true,
    AreaEnds = true
}

local function rebuildRarityRanks()
    RARITY_RANK = {}
    for i, r in ipairs(RARITY_ORDER) do
        RARITY_RANK[r] = i
    end
end

rebuildRarityRanks()

local function isPlainTable(tbl)
    return type(tbl) == "table" and getmetatable(tbl) == nil
end

local function safeGet(tbl, key)
    if type(tbl) ~= "table" then
        return nil
    end
    return rawget(tbl, key)
end

local function isConfigModule(inst)
    if not inst:IsA("ModuleScript") then
        return false
    end
    if inst:FindFirstAncestor("Packages") or inst:FindFirstAncestor("topbarplus") then
        return false
    end
    if inst:FindFirstAncestor("ZZ_Cfg") or inst:FindFirstAncestor("Configs") or inst:FindFirstAncestor("Data") then
        return true
    end
    local n = inst.Name:lower()
    local keywords = {
        "config", "food", "balut", "throw",
        "pullup", "pull_up", "fuse", "night", "market", "code",
        "redeem", "remote", "animal", "pet", "pasko", "santa",
        "ulan", "rain", "rarity", "update", "reward",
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
    if not isPlainTable(tbl) then
        return
    end
    for k, v in pairs(tbl) do
        if type(k) == "string" and type(v) == "string" then
            RemoteMap[k] = v
        elseif isPlainTable(v) then
            extractRemoteMap(v)
        end
    end
end

local function extractRarities(tbl)
    if not isPlainTable(tbl) then
        return
    end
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
        if isPlainTable(v) then
            local name = safeGet(v, "Name") or safeGet(v, "Id") or (type(k) == "string" and k or nil)
            local weight = safeGet(v, "Order") or safeGet(v, "Rank") or safeGet(v, "Index")
                or safeGet(v, "Odds") or safeGet(v, "Weight") or safeGet(v, "Chance") or safeGet(v, "Multiplier")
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
    if not isPlainTable(tbl) then
        return
    end
    for k, v in pairs(tbl) do
        if isPlainTable(v) then
            local name = safeGet(v, "Name") or safeGet(v, "FoodName") or safeGet(v, "Id") or (type(k) == "string" and k or nil)
            local rarity = safeGet(v, "Rarity") or safeGet(v, "Tier") or safeGet(v, "RarityName")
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
    if not isPlainTable(tbl) then
        return
    end
    for k, v in pairs(tbl) do
        if isPlainTable(v) then
            local name = safeGet(v, "Name") or safeGet(v, "AnimalName") or safeGet(v, "PetName") or safeGet(v, "Id") or (type(k) == "string" and k or nil)
            local rarity = safeGet(v, "Rarity") or safeGet(v, "Tier")
            if name and type(rarity) == "string" then
                PET_DATA[name] = v
            else
                extractPetEntries(v)
            end
        end
    end
end

local function extractCodes(tbl, parentKey)
    if not isPlainTable(tbl) then
        return
    end
    local ignoreKeys = {
        reward = true, amount = true, type = true, expired = true,
        active = true, enabled = true, description = true, desc = true,
        title = true, id = true, name = true, code = true,
        rarity = true, currency = true, value = true
    }
    for k, v in pairs(tbl) do
        if isPlainTable(v) then
            if safeGet(v, "Expired") == true or safeGet(v, "Active") == false or safeGet(v, "Enabled") == false then
            elseif type(safeGet(v, "Code")) == "string" and #safeGet(v, "Code") >= 3 then
                GameConfig.DiscoveredCodes[safeGet(v, "Code")] = true
            elseif type(k) == "string" and #k >= 3 and not ignoreKeys[k:lower()] then
                if safeGet(v, "Reward") or safeGet(v, "Amount") or safeGet(v, "Currency")
                    or safeGet(v, "Type") or safeGet(v, "Value") or safeGet(v, "Gems")
                    or safeGet(v, "Coins") or safeGet(v, "Cash") then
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
    if not isPlainTable(data) then
        return
    end
    local lower = modName:lower()

    if lower:find("remote") then
        extractRemoteMap(data)
    end

    if lower:find("rarity") then
        extractRarities(data)
    end
    local raritiesTbl = safeGet(data, "Rarities")
    if isPlainTable(raritiesTbl) then
        extractRarities(raritiesTbl)
    end
    local rarityOrderTbl = safeGet(data, "RarityOrder")
    if isPlainTable(rarityOrderTbl) then
        extractRarities(rarityOrderTbl)
    end

    if lower:find("food") or lower:find("balut") or lower:find("roll") or lower:find("night") then
        extractFoodEntries(data)
    end

    if lower:find("animal") or lower:find("pet") then
        extractPetEntries(data)
    end

    if lower:find("throw") then
        local interval = safeGet(data, "MIN_THROW_INTERVAL") or safeGet(data, "MinThrowInterval") or safeGet(data, "ThrowInterval")
        if type(interval) == "number" then
            GameConfig.ThrowInterval = interval
        end

        local sections = safeGet(data, "Sections") or safeGet(data, "TimingSections") or safeGet(data, "Zones") or data
        if isPlainTable(sections) then
            local bestMult = GameConfig.PerfectMultiplier
            for _, sec in pairs(sections) do
                if isPlainTable(sec) then
                    local mult = safeGet(sec, "Multiplier") or safeGet(sec, "Mult") or safeGet(sec, "Power") or safeGet(sec, "Value")
                    local label = tostring(safeGet(sec, "Label") or safeGet(sec, "Name") or safeGet(sec, "Text") or ""):upper()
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
        local maxLvl = safeGet(data, "MAX_LEVEL") or safeGet(data, "MaxLevel")
        if type(maxLvl) == "number" then
            GameConfig.PullUpMaxLevel = maxLvl
        end
        local x2Int = safeGet(data, "X2_INTERVAL") or safeGet(data, "OrbInterval") or safeGet(data, "BoostInterval")
        if type(x2Int) == "number" then
            GameConfig.PullUpX2Interval = x2Int
        end
    end

    if lower:find("fuse") then
        local req = safeGet(data, "PETS_REQUIRED") or safeGet(data, "PetsRequired") or safeGet(data, "RequiredPets")
        if type(req) == "number" then
            GameConfig.PetsRequired = req
        end
    end

    if lower:find("night") then
        local promptName = safeGet(data, "VendorPrompt") or safeGet(data, "PromptName")
        if type(promptName) == "string" then
            GameConfig.VendorPromptName = promptName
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
    else
        local c1 = safeGet(data, "Codes")
        local c2 = safeGet(data, "PromoCodes")
        local c3 = safeGet(data, "ValidCodes")
        if isPlainTable(c1) then extractCodes(c1, "Codes") end
        if isPlainTable(c2) then extractCodes(c2, "PromoCodes") end
        if isPlainTable(c3) then extractCodes(c3, "ValidCodes") end
    end
end

local function parseDecompiledModule(mod)
    if not decompile then
        return
    end
    local ok, src = pcall(decompile, mod)
    if not ok or type(src) ~= "string" then
        return
    end
    for name, rarity in src:gmatch('Name%s*=%s*"([^"]+)".-Rarity%s*=%s*"([^"]+)"') do
        if mod.Name:lower():find("animal") or mod.Name:lower():find("pet") then
            PET_DATA[name] = { Name = name, Rarity = rarity }
        else
            FOOD_RARITY[name] = rarity
        end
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

local function processConfigModule(mod)
    if UNSAFE_REQUIRE_MODULES[mod.Name] then
        parseDecompiledModule(mod)
        return
    end
    local ok, data = pcall(require, mod)
    if ok and isPlainTable(data) then
        pcall(parseConfigTable, mod.Name, data)
    end
end

local function syncGameData()
    StationCache = {}
    for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
        if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
            RemoteCache[desc.Name] = desc
        elseif isConfigModule(desc) then
            processConfigModule(desc)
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
            processConfigModule(desc)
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
        local explicit = safeGet(item, "Rarity") or safeGet(item, "Tier") or safeGet(item, "RarityName")
        if explicit and RARITY_RANK[explicit] then
            return explicit
        end
        local name = safeGet(item, "Name") or safeGet(item, "Food") or safeGet(item, "FoodName") or safeGet(item, "Id") or safeGet(item, "Item")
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
                local x2Delay = (GameConfig.PullUpX2Interval or 6) + 0.1
                if State.AutoPullUpX2 and (now - lastX2 >= x2Delay) then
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
            local interval = (GameConfig.ThrowInterval or 3) + 0.15
            if now - lastThrowTime >= interval then
                local throwPos = findStationPosition("ThrowPad", {"throwpad", "throwstation", "throwzone", "arena"})
                local _, hrp = getCharacter()
                if throwPos and hrp and (hrp.Position - throwPos).Magnitude > 14 then
                    setWalkTarget(throwPos, 3, 8)
                else
                    lastThrowTime = now
                    fireRemote("EnterThrow")
                    task.wait(0.1)
                    invokeRemote("RequestThrow", GameConfig.PerfectMultiplier)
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
                local id = safeGet(data, "Id") or safeGet(data, "DropId") or safeGet(data, "id") or tostring(os.clock())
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
            local pos = safeGet(data, "Position") or safeGet(data, "Pos") or safeGet(data, "TargetPos")
            if typeof(pos) == "Vector3" then
                local d = (pos - hrp.Position).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestObj = safeGet(data, "Id") or safeGet(data, "DropId") or id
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
                        local key = (type(v) == "table" and (safeGet(v, "Id") or safeGet(v, "DropId"))) or k
                        ActiveUlanDrops[tostring(key)] = v
                    end
                end
            end

            for id, data in pairs(ActiveUlanDrops) do
                local dropArg = (type(data) == "table" and (safeGet(data, "Id") or safeGet(data, "DropId"))) or data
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

local function claimAllSantaGifts()
    invokeRemote("SimbangGabiStatus")
    task.wait(0.15)
    invokeRemote("SimbangGabiClaim")
    task.wait(0.15)
    invokeRemote("PaskoAguinaldo")
    task.wait(0.15)
    invokeRemote("PaskoCarolerAvatars")
    for name, remote in pairs(RemoteCache) do
        local ln = name:lower()
        if (ln:find("pasko") or ln:find("santa") or ln:find("simbang")) and not ln:find("status") then
            if remote:IsA("RemoteFunction") then
                pcall(remote.InvokeServer, remote)
            elseif remote:IsA("RemoteEvent") then
                pcall(remote.FireServer, remote)
            end
        end
    end
end

task.spawn(function()
    while true do
        task.wait(10)
        if State.AutoSantaGifts then
            claimAllSantaGifts()
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(2)
        if State.AutoNightMarket then
            local vendorPrompt = nil
            local targetPromptName = GameConfig.VendorPromptName or "VendorPrompt"
            for _, desc in ipairs(Workspace:GetDescendants()) do
                if desc:IsA("ProximityPrompt") and desc.Enabled and desc.Name == targetPromptName then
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
            elseif #GameConfig.NightMarketPositions > 0 then
                setWalkTarget(GameConfig.NightMarketPositions[1], 4, 6)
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
            local required = GameConfig.PetsRequired or 3
            local ok, owned = invokeRemote("GetOwnedFoods")
            if ok and type(owned) == "table" then
                local counts = {}
                for _, entry in ipairs(owned) do
                    if type(entry) == "table" and not safeGet(entry, "Equipped") then
                        local key = safeGet(entry, "Name") or safeGet(entry, "Id")
                        if key then
                            counts[key] = counts[key] or {}
                            table.insert(counts[key], safeGet(entry, "UniqueId") or safeGet(entry, "Id") or key)
                        end
                    end
                end
                for _, ids in pairs(counts) do
                    if #ids >= required then
                        local batch = {}
                        for i = 1, required do
                            table.insert(batch, ids[i])
                        end
                        invokeRemote("FusePets", batch)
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
        if State.AutoRedeemCodes then
            redeemDiscoveredCodes()
        end
    end
end)

task.spawn(function()
    while true do
        task.wait(30)
        if State.AutoSyncGame then
            syncGameData()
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
    Name = "BalutHub",
    LoadingTitle = "BalutHub",
    LoadingSubtitle = "Dynamic Game-Synced Edition",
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

MinRarityDropdown = FarmTab:CreateDropdown({
    Name = "Minimum Rarity (Hierarchy)",
    Options = RARITY_ORDER,
    CurrentOption = { "Mythic" },
    MultipleOptions = false,
    Flag = "MinRarity",
    Callback = function(opt)
        State.MinRarity = opt[1] or "Mythic"
    end
})

SpecificRaritiesDropdown = FarmTab:CreateDropdown({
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
    Name = "Auto Claim X2 Boost Orb",
    CurrentValue = true,
    Flag = "AutoPullUpX2",
    Callback = function(v)
        State.AutoPullUpX2 = v
    end
})

FarmTab:CreateToggle({
    Name = "Auto Upgrade Pull-Up Bar",
    CurrentValue = false,
    Flag = "AutoPullUpUpgrade",
    Callback = function(v)
        State.AutoPullUpUpgrade = v
    end
})

FarmTab:CreateToggle({
    Name = "Auto Perfect Throw",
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
        claimAllSantaGifts()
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
    Name = "Auto Fuse Pets",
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

MiscTab:CreateSection("Rewards, Live Game Sync & Codes")

MiscTab:CreateToggle({
    Name = "Auto Claim Daily / Playtime / Offline / OG",
    CurrentValue = false,
    Flag = "AutoClaimRewards",
    Callback = function(v)
        State.AutoClaimRewards = v
    end
})

MiscTab:CreateToggle({
    Name = "Auto Discover & Redeem Game Codes",
    CurrentValue = false,
    Flag = "AutoRedeemCodes",
    Callback = function(v)
        State.AutoRedeemCodes = v
        if v then
            redeemDiscoveredCodes()
        end
    end
})

MiscTab:CreateButton({
    Name = "Redeem All Discovered Game Codes Now",
    Callback = function()
        local redeemed = redeemDiscoveredCodes()
        Rayfield:Notify({
            Title = "Game Code Scanner",
            Content = "Redeemed " .. tostring(redeemed) .. " newly discovered codes.",
            Duration = 3
        })
    end
})

MiscTab:CreateToggle({
    Name = "Auto-Sync Configs & Remotes From Game",
    CurrentValue = true,
    Flag = "AutoSyncGame",
    Callback = function(v)
        State.AutoSyncGame = v
    end
})

MiscTab:CreateButton({
    Name = "Sync Game Configs & Remotes Now",
    Callback = function()
        syncGameData()
        local foodCount = 0
        for _ in pairs(FOOD_RARITY) do
            foodCount = foodCount + 1
        end
        local codeCount = 0
        for _ in pairs(GameConfig.DiscoveredCodes) do
            codeCount = codeCount + 1
        end
        Rayfield:Notify({
            Title = "Game Sync Complete",
            Content = "Foods: " .. foodCount .. " | Rarities: " .. #RARITY_ORDER .. " | Codes: " .. codeCount,
            Duration = 4
        })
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
