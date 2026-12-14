local env = (getgenv and getgenv()) or _G
if env.BalutHub then pcall(env.BalutHub.unload) end

local setId = setthreadidentity or (syn and syn.set_thread_identity)
local function elevate()
	if setId then pcall(setId, 8) end
end
elevate()

local okR, Rayfield = pcall(function()
	return loadstring(game:HttpGet("https://sirius.menu/rayfield"))()
end)
if not okR or not Rayfield then
	return warn("[BalutHub] Rayfield failed to load")
end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Collection = game:GetService("CollectionService")
local CAS = game:GetService("ContextActionService")
local VirtualUser = game:GetService("VirtualUser")
local VIM = game:GetService("VirtualInputManager")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local PathfindingService = game:GetService("PathfindingService")
local Workspace = game:GetService("Workspace")

local LP = Players.LocalPlayer
local Shared = RS:WaitForChild("Shared")
local NetFolder = Shared:WaitForChild("Packages"):WaitForChild("Net")
local PD = LP:WaitForChild("PlayerData")
local OnBar = PD:WaitForChild("OnPullUpBar")
local X2Active = PD:WaitForChild("PullUpBarX2Active")
local CONFIG_FILE = "BalutHub_Config.json"

local M, Remote, Net = {}, {}, nil
do
	local done, err = false, nil
	task.spawn(function()
		local ok, e = pcall(function()
			local cfg = Shared:WaitForChild("Configs")
			local client = LP:WaitForChild("PlayerScripts"):WaitForChild("Client")
			local throw = client:WaitForChild("Throw")
			for _, n in { "RemoteConfig", "FoodConfig", "FoodRollConfig", "PullUpBarConfig", "RebirthConfig", "InventoryConfig", "ThrowConfig", "NightMarketConfig" } do
				M[n] = require(cfg:WaitForChild(n))
			end
			for _, n in { "AreasConfig", "LevelUpConfig", "AFKConfig", "PlaytimeRewardsConfig", "AnimalsConfig", "FuseConfig", "SellConfig", "Tags" } do
				pcall(function()
					M[n] = require(cfg:WaitForChild(n, 5))
				end)
			end
			pcall(function()
				M.SantaConfig = require(cfg.Events.SantaConfig)
			end)
			Net = require(Shared.Packages.Net)
			for _, n in { "ThrowInput", "ThrowTimingBar", "ThrowRevealChoices", "ThrowState" } do
				M[n] = require(throw:WaitForChild(n))
			end
			for _, n in { "ThrowWorld", "ThrowPowerChoice", "ThrowLuckCounter" } do
				pcall(function()
					M[n] = require(throw:WaitForChild(n, 5))
				end)
			end
			M.SkipSetting = require(client:WaitForChild("Settings"):WaitForChild("SkipSetting"))
			Remote.x2 = NetFolder:WaitForChild("RE/RequestPullUpBarX2Boost")
			Remote.stop = NetFolder:WaitForChild("RE/RequestPullUpBarStopTraining")
			Remote.upgrade = NetFolder:WaitForChild("RE/RequestPullUpBarUpgrade")
			Remote.roll = NetFolder:WaitForChild("RF/RollFood")
			Remote.buy = NetFolder:WaitForChild("RF/BuyRolledFood")
			Remote.rollUp = NetFolder:WaitForChild("RF/UpgradeFoodRoll")
		end)
		if not ok then err = e end
		done = true
	end)
	while not done do task.wait() end
	elevate()
	if err then
		return warn("[BalutHub] module load failed: " .. tostring(err))
	end
end

local alive, petBusy = true, false
local conns, cache = {}, {}

local function on(sig, fn)
	local c = sig:Connect(fn)
	conns[#conns + 1] = c
	return c
end

local function memo(key, ttl, build)
	local h, t = cache[key], os.clock()
	if h and t - h.at < ttl then return h.v end
	local v = build()
	cache[key] = { v = v, at = t }
	return v
end

local function notify(title, text)
	elevate()
	pcall(function()
		Rayfield:Notify({ Title = title, Content = text, Duration = 3 })
	end)
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function char()
	local c = LP.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return c, h, r end
end

local function bodyOf(i)
	return i:IsA("BasePart") and i or i:FindFirstChildWhichIsA("BasePart", true)
end

local function partOf(i)
	if not i then return nil end
	if i:IsA("BasePart") then return i end
	local p = i.Parent
	if p and p:IsA("BasePart") then return p end
	if p and p:IsA("Model") then return p.PrimaryPart or p:FindFirstChildWhichIsA("BasePart") end
end

local function press(prompt)
	if not prompt or not prompt.Parent then return end
	local hold = math.max(0.4, (prompt.HoldDuration or 0.4) + 0.05)
	if fireproximityprompt then
		pcall(fireproximityprompt, prompt, hold)
		return
	end
	pcall(function() prompt:InputHoldBegin() end)
	task.wait(hold)
	pcall(function() prompt:InputHoldEnd() end)
end

local SIGNALS = { "Activated", "MouseButton1Click", "MouseButton1Down", "MouseButton1Up" }

local function click(obj)
	local btn, p = obj, obj.Parent
	while p and p:IsA("GuiObject") do
		if p:IsA("GuiButton") then btn = p break end
		p = p.Parent
	end
	if not btn:IsA("GuiButton") then
		for _, d in obj:GetDescendants() do
			if d:IsA("GuiButton") and d.Visible then btn = d break end
		end
	end
	if btn:IsA("GuiButton") then
		for _, n in SIGNALS do
			if firesignal then pcall(firesignal, btn[n]) end
			if getconnections then
				for _, cn in getconnections(btn[n]) do
					if cn.Function then task.spawn(cn.Function) end
				end
			end
		end
	end
	local pos, size = btn.AbsolutePosition, btn.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		local inset = GuiService:GetGuiInset()
		local x, y = pos.X + size.X / 2 + inset.X, pos.Y + size.Y / 2 + inset.Y
		pcall(function()
			VIM:SendMouseButtonEvent(x, y, 0, true, game, 1)
			task.wait(0.03)
			VIM:SendMouseButtonEvent(x, y, 0, false, game, 1)
		end)
	end
end

local SUFFIX = {
	{ "Dd", 1e39 }, { "Ud", 1e36 }, { "Dc", 1e33 }, { "No", 1e30 }, { "Oc", 1e27 }, { "Sp", 1e24 }, { "Sx", 1e21 },
	{ "Qi", 1e18 }, { "Qa", 1e15 }, { "T", 1e12 }, { "B", 1e9 }, { "M", 1e6 }, { "K", 1e3 },
}
local suffixMap = {}
for _, p in SUFFIX do suffixMap[p[1]:lower()] = p[2] end

local function parseNum(s)
	s = tostring(s or ""):gsub("[,%$%s]", "")
	if s == "" then return nil end
	local n = tonumber(s)
	if n then return n >= 0 and n or nil end
	local num, suf = s:match("^(%d*%.?%d+)(%a+)$")
	local m = suf and suffixMap[suf:lower()]
	return num and m and tonumber(num) * m or nil
end

local function short(v)
	if v < 1000 then return tostring(math.floor(v)) end
	for _, p in SUFFIX do
		if v >= p[2] then
			return (string.format("%.2f", v / p[2]):gsub("%.?0+$", "")) .. p[1]
		end
	end
	return string.format("%.2e", v)
end

local function invoke(name, ...)
	local a = table.pack(...)
	return pcall(function()
		return Net:Invoke(name, table.unpack(a, 1, a.n))
	end)
end

local function fire(name, ...)
	local a = table.pack(...)
	return pcall(function()
		Net:RemoteEvent(name):FireServer(table.unpack(a, 1, a.n))
	end)
end

local function rname(group, key, default)
	local g = M.RemoteConfig[group]
	local d = g and g[key]
	return type(d) == "table" and d.Name or default
end

local function stopTraining()
	Remote.stop:FireServer()
end

local rarities = table.clone((M.AreasConfig and M.AreasConfig.RARITIES) or { "Common", "UnCommon", "Rare", "Epic", "Legendary", "Mythic", "Divine", "Cosmic", "Eternal", "Secret" })
do
	local seen, at = {}, 0
	for _, f in ipairs(M.FoodConfig.Foods) do
		local r = f.Rarity
		if r and not seen[r] then
			seen[r] = true
			local i = table.find(rarities, r)
			if i then
				at = i
			else
				at += 1
				table.insert(rarities, at, r)
			end
		end
	end
end
local rankMap = {}
for i, r in rarities do rankMap[r] = i end
local function rankOf(r)
	return rankMap[r] or 1
end

local foodScore, foodRarity, buyable, vendorNames = {}, {}, {}, {}
for _, f in ipairs(M.FoodConfig.Foods) do
	foodScore[f.Name] = (f.AttractionPower or 0) * 1e7 + (f.Odds or 0)
	foodRarity[f.Name] = f.Rarity or "Common"
	if not (f.RobuxOnly or f.EventOnly or f.CreatorOnly or f.Hidden) then buyable[#buyable + 1] = f.Name end
end
for _, it in ipairs(M.NightMarketConfig.Items or {}) do
	if not it.RobuxOnly and not it.Hidden and (it.Price or 0) > 0 then vendorNames[#vendorNames + 1] = it.Name end
end
if #vendorNames == 0 then vendorNames = table.clone(buyable) end

local areaPower, areaOpts = {}, { "Max Power" }
for k, v in pairs(M.ThrowConfig.AREA_POWER or {}) do
	if type(k) == "string" and type(v) == "number" then areaPower[k] = v end
end
if M.AreasConfig and type(M.AreasConfig.AreaOrder) == "table" then
	for _, a in ipairs(M.AreasConfig.AreaOrder) do areaOpts[#areaOpts + 1] = a end
else
	local list = {}
	for k, v in pairs(areaPower) do list[#list + 1] = { k, v } end
	table.sort(list, function(a, b) return a[2] < b[2] end)
	for _, p in list do areaOpts[#areaOpts + 1] = p[1] end
end

local X2 = M.PullUpBarConfig.X2Boost or {}
local PERFECT = (type(M.ThrowConfig.TIMING_SECTIONS) == "table" and #M.ThrowConfig.TIMING_SECTIONS) or 7
local FUSE_N = (M.FuseConfig and M.FuseConfig.PETS_REQUIRED) or 3
local FUSE_NAME = (M.FuseConfig and M.FuseConfig.STATION_NAME) or "Fuse"
local FUSE_RANGE = math.max(8, ((M.FuseConfig and M.FuseConfig.STATION_SLACK) or 15) - 2)
local SELL_DIST = (M.SellConfig and M.SellConfig.MAX_SELL_DISTANCE) or 30
local SELL_RANGE = math.min(8, math.max(6, SELL_DIST - 4))
local SELL_BATCH = math.min(100, (M.SellConfig and M.SellConfig.MAX_ITEMS_PER_SELL) or 100)
local PET_SECONDS = math.max(1, (M.SellConfig and M.SellConfig.PET_SECONDS_OF_INCOME) or 60)
local ROLL_RANGE = math.max(10, (M.FoodRollConfig.LEVER_PROMPT_DISTANCE or 11) - 1)
local NONE_THROW, NONE_SELL = "None (Throw All)", "None (Sell All Below $)"

local DEFAULT = {
	afk = false, afkBench = 60, afkRoll = 20, afkThrow = 30,
	claimAfk = false, liveEvents = false, santa = false, ulan = false, freeGifts = false, simbang = false,
	group = false, lucky = false, index = false, daily = false, offline = false, rebirth = false,
	noShake = true, antiAfk = true, teleport = false, autoLoad = false,
	bench = false, benchUpgrade = false, unlockShift = true, officialRoll = false,
	roll = false, rollUpgrade = false, rollMode = "Minimum Rarity", rollMin = "Rare", rollTarget = buyable[1] or "",
	vendor = false, vendorMode = "All Affordable", vendorMin = "Rare", vendorTarget = vendorNames[1] or "",
	throw = false, throwNight = false, skip = false, reserve = NONE_THROW, bestAtNight = true, dayMax = "Common",
	areaPower = true, area = "Max Power", fallbackBench = true,
	equipBest = false, equipEvery = 25, fuse = false, fuseMax = "Legendary",
	sell = false, sellText = "5000", protectMut = true, keepRarity = "Mythic",
}
local S = table.clone(DEFAULT)

local R = {
	phase = "Bench", mode = nil, left = 0, vendorDone = false, fallback = false, rearm = false, ar = false, dirty = true,
	upgradeAt = 0, upgradeWalk = 0, x2At = 0, rollUpAt = 0, vendorAt = 0, fuseAt = 0, sellAt = 0, equipAt = 0,
	onPad = 0, noBalut = 0, afkPing = 0, afkCheck = 0, revealAt = 0, eventScan = 0, eventPos = nil,
	luck = nil, record = false, label = {}, jobAt = {},
}
local C = { clicks = 0, throws = 0, rolls = 0, bought = 0, vendor = 0, rebirths = 0, sold = 0, fused = 0, claims = 0 }
local V = { key = "", bought = {}, initial = {}, out = {} }

local function resetVendor(key)
	V = { key = key or "", bought = {}, initial = {}, out = {} }
	R.vendorDone = false
end

local saved = {}
local function patch(tbl, keys, enable)
	if type(tbl) ~= "table" then return end
	local s = saved[tbl]
	if not s then
		s = {}
		saved[tbl] = s
	end
	for _, k in keys do
		if s[k] == nil then
			if tbl[k] == nil then continue end
			s[k] = tbl[k]
		end
		if enable then
			tbl[k] = type(s[k]) == "string" and "" or 0
		else
			tbl[k] = s[k]
		end
	end
end

local LVL_KEYS = { "FOV_PUNCH", "SHAKE", "BANNER_SPARKS", "BAR_SPARKS" }
local SHAKE_KEYS = { "PRESS_FOV_PUNCH", "PRESS_SHAKE", "SPEED_FOV_WIDEN", "SLOWMO_FOV_ZOOM", "LAND_SHAKE", "FOOTSTEP_SHAKE", "REVEAL_FOV_PUNCH", "REVEAL_SHAKE" }
local SKIP_KEYS = { "LANDED_PAUSE", "REVEAL_EAT_TIME", "REVEAL_HOP_CROUCH_TIME", "REVEAL_HOP_TIME", "REVEAL_HOP_SETTLE_TIME", "REVEAL_DETAIL_STAGGER", "REVEAL_INCOME_COUNT_TIME" }
local HOLD_KEYS = { "STANCE_TRANSITION", "ATTRACT_TRANSITION", "REVEAL_TRANSITION" }

local function applyEffects()
	patch(M.LevelUpConfig, LVL_KEYS, S.noShake)
	patch(M.ThrowConfig, SHAKE_KEYS, S.noShake)
end

local skipApplied, skipSaved = false, nil
local function syncSkip()
	local want = S.skip == true
	if want == skipApplied then return end
	if want then
		pcall(function() skipSaved = M.SkipSetting.IsEnabled() end)
	end
	skipApplied = want
	patch(M.ThrowConfig, SKIP_KEYS, want)
	for _, k in HOLD_KEYS do patch(M.ThrowConfig[k], { "Hold" }, want) end
	pcall(function() M.SkipSetting.SetEnabled(want or skipSaved == true) end)
end

local function applyPower()
	local P = M.ThrowPowerChoice
	if not (P and P.Set) then return end
	local need = areaPower[S.area]
	if not S.areaPower or S.area == "Max Power" or not need then
		pcall(P.Set, nil)
		return
	end
	local max = 0
	pcall(function() max = P.GetMax() or 0 end)
	if max > 0 and max < need then
		pcall(P.Set, nil)
		return
	end
	pcall(P.Set, max > 0 and math.min(need, max) or need)
end

local function cash()
	local m, e = LP:GetAttribute("CashMantissa"), LP:GetAttribute("CashExponent")
	return (type(m) == "number" and type(e) == "number") and m * 10 ^ e or 0
end

local function pdv(name, default)
	local v = PD:FindFirstChild(name)
	return v and v.Value or default
end

local function isNight()
	return Workspace:GetAttribute("IsNight") == true
end

local function liveEvent()
	return memo("ev", 0.4, function()
		for _, o in { Workspace, RS } do
			local e = o:GetAttribute("ActiveEvent") or o:GetAttribute("CurrentEvent")
			if type(e) == "string" and e ~= "" and e:lower() ~= "none" then return e end
			for _, a in { "UFOEventActive", "IsUFOEvent", "UFOActive" } do
				if o:GetAttribute(a) == true then return "UFO" end
			end
			for _, a in { "DiscoPartyActive", "IsDiscoParty", "DiscoActive" } do
				if o:GetAttribute(a) == true then return "DiscoParty" end
			end
		end
		local f = Workspace:FindFirstChild("Functional")
		local ae = f and f:FindFirstChild("ActiveEvents")
		local first = ae and ae:GetChildren()[1]
		if first then return first.Name end
		local ea = f and f:FindFirstChild("EventAreas")
		if ea then
			for _, a in ea:GetChildren() do
				if a:GetAttribute("Active") == true or #a:GetChildren() > 0 then return a.Name end
			end
		end
		for _, ch in Workspace:GetChildren() do
			local n = ch.Name:lower()
			if n == "ufoevent" or n == "ufo" or n == "discoparty" or n == "discopartyevent" then return ch.Name end
		end
	end)
end

local function plot()
	return memo("plot", 1, function()
		local f = Workspace:FindFirstChild("Functional")
		local sp = f and f:FindFirstChild("Spawns")
		local pl = sp and sp:FindFirstChild("Plots")
		if pl then
			for _, p in pl:GetChildren() do
				if p:GetAttribute("Owner") == LP.UserId then return p end
			end
		end
	end)
end

local function marker(name)
	return memo("mk:" .. name, 1, function()
		local f = Workspace:FindFirstChild("Functional")
		local mk = f and f:FindFirstChild("BaseItemsSpawnCFrames")
		local pl = plot()
		local d = pl and pl.Name:match("%d+")
		local g = d and mk and mk:FindFirstChild(d)
		local p = g and g:FindFirstChild(name)
		return p and p:IsA("BasePart") and p or nil
	end)
end

local function benchTarget()
	local mk = marker("PullUpBarCFrame")
	if mk then
		return mk.Position + Vector3.new(0, M.PullUpBarConfig.RANGE_RING_HEIGHT_OFFSET or -5.17, 0)
	end
	local pl = plot()
	local bars = pl and pl:FindFirstChild("ClientPullUpBar")
	if bars then
		for _, m in bars:GetChildren() do
			if m:IsA("Model") then
				local mat = m:FindFirstChild("Mat")
				if mat and mat:IsA("BasePart") then return mat.Position end
				if m.PrimaryPart then return m.PrimaryPart.Position end
			end
		end
	end
end

local function upgradeTarget()
	local pl = plot()
	local setup = pl and pl:FindFirstChild("ClientPullUpBarSetup")
	local pad = setup and setup:FindFirstChild("UpgradeBarPad")
	local btn = pad and pad:FindFirstChild("Button")
	if btn and btn:IsA("BasePart") then return btn.Position end
	local mk = marker("PullUpBarCFrame")
	if mk then
		return (mk.CFrame * CFrame.new(M.PullUpBarConfig.UPGRADE_PAD_OFFSET or Vector3.new(0, -5.208, 11))).Position
	end
end

local function rollStation()
	local mk = marker(M.FoodRollConfig.MARKER_NAME or "FoodRollCFrame")
	return mk and mk.Position
end

local Nav = { owner = nil, prio = 0, lease = 0, goal = nil, range = 4, wps = {}, idx = 1, busy = false, gen = 0, lastMove = 0, lastTarget = nil, prog = nil, progAt = 0, jumpAt = 0, pathAt = 0 }

local function navStop(owner)
	if owner and Nav.owner ~= owner then return end
	Nav.gen += 1
	Nav.owner, Nav.prio, Nav.goal, Nav.wps, Nav.idx, Nav.busy, Nav.lastTarget = nil, 0, nil, {}, 1, false, nil
end

local function requestPath(from, to)
	if Nav.busy then return end
	Nav.busy = true
	local gen = Nav.gen
	task.spawn(function()
		local wps
		local ok, path = pcall(function()
			local p = PathfindingService:CreatePath({ AgentRadius = 2.4, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = true, WaypointSpacing = 7 })
			p:ComputeAsync(from, to)
			return p
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			local w = path:GetWaypoints()
			if #w > 0 then wps = w end
		end
		if gen ~= Nav.gen then return end
		Nav.busy = false
		Nav.pathAt = os.clock()
		Nav.wps = wps or {}
		Nav.idx = (wps and #wps > 1 and flat(wps[1].Position - from).Magnitude <= 4) and 2 or 1
		Nav.lastTarget = nil
	end)
end

local function clearLOS(c, from, to)
	local delta = flat(to - from)
	if delta.Magnitude <= 2.5 then return true end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { c }
	params.IgnoreWater = true
	local hit = Workspace:Raycast(from + Vector3.new(0, 1.5, 0), delta, params)
	return hit == nil or not hit.Instance.CanCollide
end

local function walk(pos, range, owner, prio)
	local c, h, r = char()
	if not c then return false end
	range, owner, prio = range or 4, owner or "default", prio or 50
	local t = os.clock()
	if (r.Position - pos).Magnitude <= range then
		if Nav.owner == owner then navStop() end
		return true
	end
	if Nav.goal and t <= Nav.lease and Nav.owner ~= owner and Nav.prio > prio then return false end
	local shifted = not Nav.goal or Nav.owner ~= owner or (Nav.goal - pos).Magnitude > 4.5
	Nav.owner, Nav.prio, Nav.range, Nav.lease = owner, prio, range, t + 1.25
	if shifted then
		Nav.gen += 1
		Nav.goal, Nav.wps, Nav.idx, Nav.busy, Nav.lastTarget, Nav.lastMove = pos, {}, 1, false, nil, 0
		Nav.prog, Nav.progAt = r.Position, t
		if (r.Position - pos).Magnitude > 9.5 or not clearLOS(c, r.Position, pos) then requestPath(r.Position, pos) end
	end
	return false
end

local function walkBlocking(pos, range, maxSec, cancel)
	local deadline = os.clock() + maxSec
	while alive and os.clock() < deadline do
		if cancel and cancel() then
			navStop("block")
			return false
		end
		local c, _, r = char()
		if c then
			if (r.Position - pos).Magnitude <= range then
				navStop("block")
				return true
			end
			walk(pos, range, "block", 100)
		end
		task.wait(0.1)
	end
	navStop("block")
	local _, _, r = char()
	return r ~= nil and (r.Position - pos).Magnitude <= range
end

task.spawn(function()
	elevate()
	while alive do
		if Nav.goal then
			local t = os.clock()
			local c, h, r = char()
			if t > Nav.lease then
				navStop()
			elseif c then
				local goal = Nav.goal
				local dist = (r.Position - goal).Magnitude
				if dist <= Nav.range then
					navStop()
				else
					if not Nav.prog or flat(r.Position - Nav.prog).Magnitude >= 1.25 then
						Nav.prog, Nav.progAt = r.Position, t
					else
						local stalled = t - Nav.progAt
						if stalled >= 0.9 and t - Nav.jumpAt >= 0.9 then
							Nav.jumpAt = t
							h.Jump = true
						end
						if stalled >= 1.45 and not Nav.busy and t - Nav.pathAt >= 1.2 then
							Nav.progAt = t
							requestPath(r.Position, goal)
						end
					end
					local target
					if dist <= 9.5 and clearLOS(c, r.Position, goal) then
						target = goal
					elseif #Nav.wps > 0 and Nav.idx <= #Nav.wps then
						while Nav.idx < #Nav.wps do
							local w = Nav.wps[Nav.idx]
							if flat(r.Position - w.Position).Magnitude <= 4.5 and math.abs(r.Position.Y - w.Position.Y) <= 6.5 then
								Nav.idx += 1
							else
								break
							end
						end
						local w = Nav.wps[Nav.idx]
						if w.Action == Enum.PathWaypointAction.Jump and t - Nav.jumpAt >= 0.75 then
							Nav.jumpAt = t
							h.Jump = true
						end
						target = w.Position
					elseif not Nav.busy then
						target = goal
						if t - Nav.pathAt >= 1.5 and dist > 9.5 then requestPath(r.Position, goal) end
					end
					if target and (not Nav.lastTarget or (Nav.lastTarget - target).Magnitude > 0.75 or t - Nav.lastMove >= 2) then
						Nav.lastTarget, Nav.lastMove = target, t
						h:MoveTo(target)
					end
				end
			end
		end
		task.wait(0.05)
	end
end)

local vcache = { at = 0 }
local function vendorPart()
	local t = os.clock()
	if vcache.part and vcache.part.Parent and t - vcache.at < 15 then return vcache.part end
	if t - vcache.at < 2 then return nil end
	vcache = { at = t }
	local pn = M.NightMarketConfig.PROMPT_NAME or "VendorPrompt"
	for _, o in Workspace:GetDescendants() do
		if o.Name == pn and o:IsA("ProximityPrompt") then
			vcache.part = partOf(o)
			if vcache.part then return vcache.part end
		end
	end
end

local function base()
	if S.liveEvents and liveEvent() then return "event" end
	if isNight() then
		if S.vendor and not R.vendorDone then
			if vendorPart() then return "vendor" end
			return S.throwNight and "throw" or "wait"
		end
		if S.throwNight then return "throw" end
	end
	if S.afk then return R.phase:lower() end
	if S.throw then return "throw" end
	if S.roll then return "roll" end
	if S.bench then return "bench" end
end

local function current()
	return petBusy and "pets" or base()
end

local function throwOn()
	return alive and base() == "throw"
end

local function pickBalut()
	local capRank = (not isNight() or not S.bestAtNight) and rankOf(S.dayMax) or nil
	local resRank = S.reserve ~= NONE_THROW and rankOf(S.reserve) or nil
	local best, bestScore, bestRank
	for _, box in { LP.Character, LP:FindFirstChildOfClass("Backpack") } do
		if box then
			for _, t in box:GetChildren() do
				local n = t:IsA("Tool") and t:GetAttribute("SeedTool") and t:GetAttribute("FoodName")
				if type(n) == "string" then
					local rk = rankOf(foodRarity[n])
					if (not capRank or rk <= capRank) and (not resRank or rk < resRank) then
						local sc = foodScore[n] or rk * 1e7
						if not best or sc > bestScore or (sc == bestScore and rk > bestRank) then
							best, bestScore, bestRank = t, sc, rk
						end
					end
				end
			end
		end
	end
	return best
end

local H = {}
local function hook(tbl, key, fn)
	if type(tbl) ~= "table" or type(tbl[key]) ~= "function" then return end
	local orig = tbl[key]
	H[#H + 1] = { tbl, key, orig }
	tbl[key] = function(...)
		if alive then return fn(orig, ...) end
		return orig(...)
	end
end

hook(M.ThrowInput, "WaitForPress", function(orig, ...)
	local ph = M.ThrowState.Phase
	if throwOn() and ph == "Aiming" then
		task.wait(S.skip and (0.03 + math.random() * 0.04) or 0.12)
		C.throws += 1
		R.label.throw = "Perfect throw"
		return true
	end
	if S.skip and (ph == "Reveal" or ph == "Landing") then
		task.wait(0.03 + math.random() * 0.03)
		R.label.throw = "Skipped reveal"
		return true
	end
	return orig(...)
end)
hook(M.SkipSetting, "Pressed", function(orig, ...)
	if S.skip then return true end
	return orig(...)
end)
hook(M.SkipSetting, "Scale", function(orig, ...)
	if S.skip then return 100 end
	return orig(...)
end)
hook(M.ThrowTimingBar, "SectionAt", function(orig, p)
	if throwOn() then return PERFECT end
	return orig(p)
end)
hook(M.ThrowRevealChoices, "Wait", function(orig, can)
	if throwOn() then
		task.wait(S.skip and 0.03 or 0.25)
		if pickBalut() then
			R.label.throw = "Throwing again"
			return "again"
		end
		R.label.throw = "Out of balut"
		return "back"
	end
	return orig(can)
end)
hook(M.ThrowRevealChoices, "NextFood", function(orig, cur)
	if throwOn() then
		local tool = pickBalut()
		local n = tool and tool:GetAttribute("FoodName")
		if type(n) == "string" then return n end
	end
	return orig(cur)
end)
hook(M.ThrowLuckCounter, "Land", function(orig, luck, rec, ...)
	if type(luck) == "number" then
		R.luck, R.record = luck, rec == true
	end
	return orig(luck, rec, ...)
end)

local function throwPad()
	local TW = M.ThrowWorld
	if TW and TW.GetPad then
		local ok, p = pcall(TW.GetPad)
		if ok and typeof(p) == "Instance" and p:IsA("BasePart") then return p end
	end
	local f = Workspace:FindFirstChild("Functional")
	local p = f and f:FindFirstChild(M.ThrowConfig.PAD_NAME or "ThrowPad")
	return p and p:IsA("BasePart") and p or nil
end

local function rearmPoint(pad)
	local dir = pad.CFrame.LookVector
	local TW = M.ThrowWorld
	if TW and TW.LineDirection then
		local ok, d = pcall(TW.LineDirection, pad)
		if ok and typeof(d) == "Vector3" then dir = d end
	end
	return pad.Position - dir * (pad.Size.Z * 0.5 + 3.5)
end

local function onPad(pad, pos)
	local TW = M.ThrowWorld
	if TW and TW.IsOnPad then
		local ok, v = pcall(TW.IsOnPad, pad, pos)
		if ok and type(v) == "boolean" then return v end
	end
	local rel = pad.CFrame:PointToObjectSpace(pos)
	return math.abs(rel.X) <= pad.Size.X / 2 and math.abs(rel.Z) <= pad.Size.Z / 2 and rel.Y >= 0 and rel.Y <= pad.Size.Y / 2 + 10
end

local function wants(food, mode, minR, target, isRoll)
	if not food or food.RobuxOnly or food.EventOnly or food.CreatorOnly or food.Hidden or (food.Price or 0) <= 0 then return false end
	if mode == "Specific Balut" then return food.Name == target end
	if isRoll and food.Name == M.FoodConfig.STARTER_FOOD then return false end
	if mode == "All Affordable" then return true end
	return rankOf(food.Rarity) >= rankOf(minR)
end

local function benchStep()
	if char() and not OnBar.Value and M.ThrowState.Phase == "Idle" then
		local t = benchTarget()
		if t then
			R.label.bench = "Walking to ring"
			walk(t, 3.5, "bench", 50)
			return 0.15
		end
	end
	R.label.bench = OnBar.Value and "Training" or "Waiting"
	return 0.35
end

local function upgradeStep()
	local cfg = M.PullUpBarConfig
	local lvl = pdv("PullUpBarLevel", 0)
	if lvl <= 0 or lvl >= cfg.MAX_LEVEL then return false end
	local nxt = cfg.Levels[lvl + 1]
	if not nxt or cash() < nxt.UpgradeCost or os.clock() - R.upgradeAt < 2.5 then return false end
	local pos = upgradeTarget()
	if not (pos and char()) then return false end
	if os.clock() > R.upgradeWalk then
		R.label.upgrade = "Remote check"
		Remote.upgrade:FireServer()
		task.wait(0.45)
		if pdv("PullUpBarLevel", 0) > lvl then
			R.upgradeAt = os.clock()
			R.label.upgrade = nil
			navStop("upgrade")
			return true
		end
		R.upgradeWalk = os.clock() + 12
	end
	if OnBar.Value then
		R.label.upgrade = "Leaving bench"
		stopTraining()
		task.wait(0.45)
	end
	local _, _, r = char()
	if not r then return true end
	if (r.Position - pos).Magnitude > 6 then
		R.label.upgrade = "Walking to pad"
		walk(pos, 6, "upgrade", 60)
		return true
	end
	navStop("upgrade")
	R.upgradeWalk, R.upgradeAt, R.label.upgrade = 0, os.clock(), "Buying upgrade"
	Remote.upgrade:FireServer()
	task.wait(0.6)
	return true
end

local function x2Button()
	local g = LP:FindFirstChild("PlayerGui")
	local m = g and g:FindFirstChild("Main")
	local f = m and m:FindFirstChild("Frames")
	local b = f and f:FindFirstChild("X2PullUp")
	return b and b:IsA("GuiObject") and b or nil
end

local function tryX2()
	if not (S.bench or R.mode == "bench" or R.fallback) then return end
	if not OnBar.Value or X2Active.Value then return end
	local b = x2Button()
	if not (b and b.Visible) then return end
	local t = os.clock()
	if t - R.x2At < math.max(0.22, (X2.RETRY_DELAY or 1) - (X2.SERVER_COOLDOWN_TOLERANCE or 0.25) - 0.15) then return end
	R.x2At = t
	C.clicks += 1
	Remote.x2:FireServer()
end

local x2Hooked
local function hookX2()
	local b = x2Button()
	if b and b ~= x2Hooked then
		x2Hooked = b
		on(b:GetPropertyChangedSignal("Visible"), function()
			if b.Visible then tryX2() end
		end)
	end
end

local function rollStep()
	local c, _, r = char()
	local pos = rollStation()
	if not (c and pos) then
		R.label.roll = "Waiting for roll station"
		return 0.35
	end
	if (r.Position - pos).Magnitude > ROLL_RANGE then
		R.label.roll = "Walking to station"
		walk(pos, ROLL_RANGE, "roll", 50)
		return 0.15
	end
	navStop("roll")
	if S.officialRoll and not R.ar then
		R.ar = true
		invoke(rname("Food", "AutoRollStart", "AutoRollStart"))
	end
	local ok, res = pcall(function() return Remote.roll:InvokeServer() end)
	if ok and type(res) == "table" and type(res.Results) == "table" then
		C.rolls += 1
		local got = false
		for i, slot in ipairs(res.Results) do
			if not (alive and current() == "roll") then break end
			if type(slot) == "table" and not slot.Owned and type(slot.Name) == "string" then
				local food = M.FoodConfig.Get(slot.Name)
				if wants(food, S.rollMode, S.rollMin, S.rollTarget, true) then
					local price = M.FoodRollConfig.GetPrice(food.Price or 0, pdv("FoodRollDiscount", 1))
					if cash() >= price then
						R.label.roll = "Buying " .. food.Name
						local okb, done = pcall(function() return Remote.buy:InvokeServer(i) end)
						if okb and done then
							C.bought += 1
							got = true
						end
						task.wait(0.1)
					else
						R.label.roll = "Need $" .. short(price) .. " for " .. food.Name
					end
				end
			end
		end
		if got then R.label.roll = "Bought!" elseif not R.label.roll:find("^Need") then R.label.roll = "Rolled (no match)" end
		return math.max(0.25, (M.FoodRollConfig.AUTO_ROLL_PAUSE or 0.8) * 0.45)
	end
	R.label.roll = "Roll cooldown / busy"
	return 0.5
end

local function rollUpgradeStep()
	if os.clock() - R.rollUpAt < 1.5 then return end
	local pos = rollStation()
	local _, _, r = char()
	if not (pos and r and (r.Position - pos).Magnitude <= ROLL_RANGE) then return end
	local bestKey, bestCost
	for _, key in ipairs(M.FoodRollConfig.UpgradeOrder) do
		local def = M.FoodRollConfig.Upgrades[key]
		local nxt = def and def.Levels[pdv(def.DataKey, 1) + 1]
		if nxt and type(nxt.Cost) == "number" and (not bestCost or nxt.Cost < bestCost) then
			bestKey, bestCost = key, nxt.Cost
		end
	end
	if bestKey and cash() >= bestCost then
		R.rollUpAt = os.clock()
		pcall(function() Remote.rollUp:InvokeServer(bestKey) end)
	end
end

local function stockOf(e)
	if e.Purchased == true or e.Bought == true or e.Owned == true or e.SoldOut == true then return 0 end
	local s = tonumber(e.Remaining) or tonumber(e.Stock) or 0
	if type(e.Purchased) == "number" and tonumber(e.Stock) then s = math.max(0, tonumber(e.Stock) - e.Purchased) end
	return s
end

local function buyFailed(ok, res)
	if not ok or res == false or res == nil then return true end
	return type(res) == "table" and (res.Success == false or res.success == false or res.Bought == false or res.Purchased == false or res.Error ~= nil or res.SoldOut == true or res.OutOfStock == true)
end

local function vendorStep()
	local part = vendorPart()
	local c, _, r = char()
	if not (part and c) then
		R.label.vendor = "Waiting for Night Vendor"
		return 0.35
	end
	local buyDist = (M.NightMarketConfig.BUY_DISTANCE or 45) - 6
	if (r.Position - part.Position).Magnitude > buyDist then
		R.label.vendor = "Walking to Night Vendor"
		walk(part.Position, buyDist, "vendor", 80)
		return 0.15
	end
	navStop("vendor")
	if os.clock() - R.vendorAt < 1.5 then return 0.35 end
	R.vendorAt = os.clock()
	local ok, info = invoke("VendorInfo")
	if not (ok and type(info) == "table" and info.Active and type(info.Items) == "table") then
		R.label.vendor = "Waiting for stock"
		return 0.35
	end
	local tag = info.EndTime or info.RefreshTime or info.DespawnTime or info.SpawnTime or info.Seed
	if tag ~= nil then
		local key = "cycle_" .. tostring(tag)
		if V.key ~= "" and V.key ~= key then resetVendor(key) elseif V.key == "" then V.key = key end
	end
	local pending, boughtAny = 0, false
	for _, e in ipairs(info.Items) do
		if not (alive and S.vendor and isNight()) then break end
		local name = type(e) == "table" and e.Name
		if type(name) == "string" and not V.out[name] then
			local raw = stockOf(e)
			if raw <= 0 then
				V.out[name] = true
			else
				V.initial[name] = V.initial[name] or raw
				local bought = V.bought[name] or 0
				local left = raw < V.initial[name] and raw or math.max(0, raw - bought)
				if left <= 0 then
					V.out[name] = true
				else
					local food = M.FoodConfig.Get(name)
					local price = tonumber(e.Price) or (food and tonumber(food.Price)) or 0
					if food and price > 0 and wants(food, S.vendorMode, S.vendorMin, S.vendorTarget, false) then
						while left > 0 and cash() >= price and alive and S.vendor and isNight() do
							R.label.vendor = string.format("Buying %s ($%s)", name, short(price))
							local okb, res = invoke(rname("Vendor", "Buy", "VendorBuy"), name)
							if buyFailed(okb, res) then
								V.out[name], left = true, 0
								break
							end
							C.vendor += 1
							boughtAny = true
							bought += 1
							V.bought[name] = bought
							left -= 1
							if type(res) == "table" and type(res.Items) == "table" then
								for _, u in ipairs(res.Items) do
									if u.Name == name and stockOf(u) <= 0 then left = 0 end
								end
							end
							task.wait(0.15)
						end
						if left <= 0 then V.out[name] = true end
						if not V.out[name] then pending += 1 end
					end
				end
			end
		end
	end
	if pending == 0 then
		R.vendorDone = true
		R.label.vendor = boughtAny and "Bought all stock (done tonight)" or "No stock to buy (done tonight)"
	else
		R.label.vendor = "Need more cash for remaining stock"
	end
	return 0.35
end

local function throwStep()
	local c, h, r = char()
	if not c then return 0.3 end
	R.fallback = false
	if M.ThrowState.Phase ~= "Idle" then
		R.onPad, R.noBalut, R.rearm = 0, 0, false
		navStop("throw")
		R.label.throw = R.label.throw or ("Phase: " .. tostring(M.ThrowState.Phase))
		return 0.25
	end
	R.label.throw = nil
	applyPower()
	local tool = pickBalut()
	if not tool then
		R.onPad, R.rearm = 0, false
		if R.noBalut == 0 then R.noBalut = os.clock() end
		if os.clock() - R.noBalut >= 0.65 then
			local held = c:FindFirstChildWhichIsA("Tool")
			if held and held:GetAttribute("SeedTool") then h:UnequipTools() end
			if S.fallbackBench then
				R.fallback = true
				R.label.throw = "No balut -> bench fallback"
				return benchStep()
			end
			R.label.throw = "No balut found"
		end
		return 0.25
	end
	R.noBalut = 0
	if OnBar.Value then
		R.onPad = 0
		R.label.throw = "Leaving bench"
		stopTraining()
		task.wait(0.45)
		return 0.1
	end
	local pad = throwPad()
	if not pad then
		R.onPad = 0
		R.label.throw = "Waiting for throw pad"
		return 0.45
	end
	if tool.Parent ~= c then
		R.onPad = 0
		R.label.throw = "Equipping " .. tool.Name
		h:EquipTool(tool)
		if onPad(pad, r.Position) then
			walk(rearmPoint(pad), 1.5, "throw", 75)
			return 0.12
		end
		return 0.25
	end
	if not onPad(pad, r.Position) then
		R.onPad, R.rearm = 0, false
		R.label.throw = "Walking to throw pad"
		walk(pad.Position, 2.5, "throw", 70)
		return 0.12
	end
	if R.onPad == 0 then R.onPad = os.clock() end
	if os.clock() - R.onPad >= 1.25 or R.rearm then
		R.rearm = true
		R.label.throw = "Re-arming throw pad"
		walk(rearmPoint(pad), 1.5, "throw", 75)
		return 0.12
	end
	R.label.throw = "Entering throw stance"
	return 0.25
end

local function scanEvent(r)
	local bestPos, bestD = nil, math.huge
	for _, o in Workspace:GetDescendants() do
		local l = o.Name:lower()
		if l:find("ufo") or l:find("disco") or l:find("event") then
			if o:IsA("ProximityPrompt") then
				local p = o.Enabled and partOf(o)
				if p then
					local d = (r.Position - p.Position).Magnitude
					if d <= (o.MaxActivationDistance or 12) and fireproximityprompt then
						pcall(fireproximityprompt, o)
					elseif d < bestD then
						bestD, bestPos = d, p.Position
					end
				end
			elseif o:IsA("BasePart") and (l:find("pad") or l:find("floor") or l:find("beam") or l:find("zone") or l:find("orb")) then
				local d = (r.Position - o.Position).Magnitude
				if d < bestD then bestD, bestPos = d, o.Position end
			end
		end
	end
	return bestPos
end

local function eventStep()
	local c, _, r = char()
	if not c then return 0.3 end
	R.label.event = "Event: " .. tostring(liveEvent())
	if os.clock() - R.eventScan >= 1.5 then
		R.eventScan = os.clock()
		R.eventPos = scanEvent(r)
	end
	if R.eventPos and (r.Position - R.eventPos).Magnitude > 4 then
		walk(R.eventPos, 4, "event", 95)
		return 0.15
	end
	navStop("event")
	return 0.3
end

local function revealUi()
	if os.clock() - R.revealAt < 0.35 then return end
	local g = LP:FindFirstChild("PlayerGui")
	if not g then return end
	local tg = g:FindFirstChild("ThrowGui")
	local ch = tg and tg:FindFirstChild("Choices")
	local visible = ch and ch:IsA("GuiObject") and ch.Visible
	local ph = M.ThrowState.Phase
	if not visible and ph ~= "Reveal" and ph ~= "Landing" then return end
	local again = pickBalut() ~= nil
	if visible then
		local node = ch:FindFirstChild(again and "ThrowAgain" or "GoBack") or ch:FindFirstChild("GoBack")
		if node and node:IsA("GuiObject") and node.Visible then
			R.revealAt = os.clock()
			click(node)
		end
		return
	end
	local want = again and "THROW AGAIN" or "GO BACK"
	for _, sg in g:GetChildren() do
		if sg:IsA("ScreenGui") and sg.Enabled and sg.Name ~= "Rayfield" then
			for _, d in sg:GetDescendants() do
				if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Visible then
					local u = string.upper(d.Text or "")
					if u == want or u == "GO BACK" then
						local shown, p = true, d.Parent
						while p and p ~= sg do
							if p:IsA("GuiObject") and not p.Visible then shown = false break end
							p = p.Parent
						end
						if shown then
							R.revealAt = os.clock()
							click(d)
							return
						end
					end
				end
			end
		end
	end
end

local function eggContinue()
	local g = LP:FindFirstChild("PlayerGui")
	local egg = g and g:FindFirstChild("EggHatch")
	if egg and egg:IsA("ScreenGui") and egg.Enabled then
		local p = egg:FindFirstChild("Press")
		if p and p:IsA("GuiObject") then click(p) end
	end
end

local function plotPetIds()
	return memo("plotPets", 2, function()
		local set, pl = {}, plot()
		if pl then
			for _, ch in pl:GetChildren() do
				local l = ch.Name:lower()
				if l:find("animal") or l:find("pet") or l:find("spawn") or l:find("placed") then
					local id = ch:GetAttribute("AnimalId")
					if type(id) == "string" and id ~= "" then set[id] = true end
					for _, d in ch:GetChildren() do
						local id2 = d:GetAttribute("AnimalId")
						if type(id2) == "string" and id2 ~= "" then set[id2] = true end
					end
				end
			end
		end
		return set
	end)
end

local function collectPets()
	local out, onPlot = {}, plotPetIds()
	local catAttr, petCat = M.InventoryConfig.CATEGORY_ATTRIBUTE, M.InventoryConfig.Categories and M.InventoryConfig.Categories.Pets
	local pets = M.AnimalsConfig and M.AnimalsConfig.Pets
	for _, pair in { { LP:FindFirstChildOfClass("Backpack"), false }, { LP.Character, true } } do
		local box, held = pair[1], pair[2]
		if box then
			for _, t in box:GetChildren() do
				local id, name = t:IsA("Tool") and t:GetAttribute("AnimalId"), t:GetAttribute("AnimalName")
				if type(id) == "string" and id ~= "" and type(name) == "string" and name ~= "" then
					local cat = (type(catAttr) == "string" and petCat ~= nil) and t:GetAttribute(catAttr) or nil
					if cat == nil or cat == petCat then
						local entry = pets and pets[name]
						local sv = t:GetAttribute("SellValue")
						out[#out + 1] = {
							id = id,
							name = name,
							rank = rankOf(entry and entry.Rarity),
							mut = entry and entry.Mutation,
							income = (type(sv) == "number" and sv or (type(sv) == "string" and parseNum(sv)) or 0) / PET_SECONDS,
							fav = t:GetAttribute("Favorite") == true,
							equipped = held or onPlot[id] == true,
						}
					end
				end
			end
		end
	end
	return out
end

local function eligible(p)
	return not p.equipped and not p.fav and not (S.protectMut and p.mut)
end

local function stationPart(kind)
	return memo("st:" .. kind, 4, function()
		local _, _, r = char()
		local rp = r and r.Position or Vector3.zero
		local f = Workspace:FindFirstChild("Functional")
		local frames = f and f:FindFirstChild("OpenFrames")
		if kind == "fuse" then
			local x = frames and frames:FindFirstChild(FUSE_NAME)
			return x and bodyOf(x)
		end
		local best, bd = nil, math.huge
		for _, tag in { (M.Tags and M.Tags.SellAnimalsHitbox) or "SellAnimalsHitbox", (M.Tags and M.Tags.SellAnimalsPrompt) or "SellAnimalsPrompt" } do
			for _, i in Collection:GetTagged(tag) do
				local p = partOf(i)
				if p and (p.Position - rp).Magnitude < bd then best, bd = p, (p.Position - rp).Magnitude end
			end
		end
		if best then return best end
		if frames then
			for _, ch in frames:GetChildren() do
				if ch.Name:lower():find("sell") then return bodyOf(ch) end
			end
		end
	end)
end

local function approach(kind)
	local part = stationPart(kind)
	if not part then return false end
	local range = kind == "fuse" and FUSE_RANGE or SELL_RANGE
	local send = kind == "sell" and math.max(range, SELL_DIST - 3) or range
	local function dist()
		local _, _, r = char()
		return r and (r.Position - part.Position).Magnitude
	end
	local d = dist()
	if d and d <= range then return true end
	local b = base()
	if b == "throw" or b == "event" or b == "vendor" then return false end
	petBusy = true
	R.label.pets = "Walking to " .. (kind == "fuse" and "fuse station" or "sell booth")
	if OnBar.Value then
		stopTraining()
		task.wait(0.45)
	end
	walkBlocking(part.Position, range, math.clamp((d or 160) / 10 + 12, 16, 45), function()
		local m = base()
		return m == "throw" or m == "event"
	end)
	d = dist()
	local _, _, r = char()
	if d and d > send and r and S.teleport then
		pcall(function() r.CFrame = CFrame.new(part.Position + Vector3.new(0, 3, 4)) end)
		task.wait(0.7)
		d = dist()
	end
	petBusy = false
	return d ~= nil and d <= send
end

local function equipBest()
	if not R.dirty then return end
	if fire(rname("Animals", "EquipBestAnimals", "EquipBestAnimals")) then R.dirty = false end
end

local function fusePets()
	local groups, ready, bestN, elig = {}, false, 0, 0
	local maxRank = rankOf(S.fuseMax)
	for _, p in collectPets() do
		if eligible(p) and p.rank <= maxRank then
			elig += 1
			local g = groups[p.name] or {}
			groups[p.name] = g
			g[#g + 1] = p.id
			bestN = math.max(bestN, #g)
			if #g >= FUSE_N then ready = true end
		end
	end
	if not ready then
		R.label.pets = string.format("Fuse: best set %d/%d (%d eligible)", bestN, FUSE_N, elig)
		return
	end
	if not approach("fuse") then
		R.label.pets = "Fuse: waiting to reach station"
		return
	end
	local name = rname("Fuse", "FusePets", "FusePets")
	for pet, ids in groups do
		while #ids >= FUSE_N and alive and S.fuse do
			local batch = {}
			for _ = 1, FUSE_N do batch[#batch + 1] = table.remove(ids) end
			local ok, res = invoke(name, batch)
			if not (ok and res) then
				R.label.pets = "Fuse failed"
				return
			end
			C.fused += FUSE_N
			R.dirty = true
			R.label.pets = "Fused " .. pet
			task.wait(0.25)
		end
	end
	if S.equipBest then equipBest() end
end

local function sellRule()
	local pct = tonumber(tostring(S.sellText):match("^%s*(%d+%.?%d*)%s*%%%s*$"))
	if pct then return math.clamp(pct, 0.01, 100), nil end
	return nil, parseNum(S.sellText) or 0
end

local function sellPets()
	local pets = collectPets()
	if #pets == 0 then
		R.label.pets = "Sell: 0 pets in bag"
		return
	end
	local keep = S.keepRarity ~= NONE_SELL and rankOf(S.keepRarity) or nil
	local reserved = {}
	if S.fuse then
		local maxRank, g = rankOf(S.fuseMax), {}
		for _, p in pets do
			if eligible(p) and p.rank <= maxRank then
				g[p.name] = g[p.name] or {}
				table.insert(g[p.name], p.id)
			end
		end
		for _, ids in g do
			for i = 1, math.floor(#ids / FUSE_N) * FUSE_N do reserved[ids[i]] = true end
		end
	end
	local pct, abs = sellRule()
	local limit = abs
	if pct then
		local best = 0
		for _, p in pets do best = math.max(best, p.income) end
		limit = best * pct / 100
	end
	local ids = {}
	for _, p in pets do
		if eligible(p) and not reserved[p.id] and not (keep and p.rank >= keep) and p.income <= limit then
			ids[#ids + 1] = p.id
		end
	end
	if #ids == 0 then
		R.label.pets = string.format("Sell: 0/%d match (<= $%s/s)", #pets, short(limit))
		return
	end
	if not approach("sell") then
		R.label.pets = "Sell: waiting to reach booth"
		return
	end
	local name = rname("Inventory", "SellSelected", "SellSelected")
	for i = 1, #ids, SELL_BATCH do
		if not (alive and S.sell) then break end
		local batch = table.move(ids, i, math.min(i + SELL_BATCH - 1, #ids), 1, {})
		local ok, res = invoke(name, batch)
		if not (ok and res) then
			R.label.pets = "Sell failed - check booth / threshold"
			break
		end
		C.sold += #batch
		R.dirty = true
		R.label.pets = string.format("Sold %d pet(s)", #batch)
		task.wait(0.2)
	end
end

local function afkRewards()
	local t = os.clock()
	if t - R.afkPing >= ((M.AFKConfig and M.AFKConfig.PING_INTERVAL_SECONDS) or 10) then
		R.afkPing = t
		local n = rname("AFK", "Active", nil)
		if n then fire(n) end
	end
	if t - R.afkCheck < 6 then return end
	R.afkCheck = t
	local ok, st = invoke("GetPlaytimeRewardsStatus")
	if not ok or type(st) ~= "table" or type(st.StartedAt) ~= "number" then return end
	local claimed = {}
	if type(st.ClaimedTiers) == "table" then
		for _, i in ipairs(st.ClaimedTiers) do claimed[i] = true end
	end
	local elapsed = type(st.ElapsedSeconds) == "number" and st.ElapsedSeconds or math.max(0, Workspace:GetServerTimeNow() - st.StartedAt)
	local tiers = (M.PlaytimeRewardsConfig and M.PlaytimeRewardsConfig.Tiers) or {}
	for i, def in ipairs(tiers) do
		if not (alive and S.claimAfk) then break end
		if not claimed[i] and type(def) == "table" and type(def.Minutes) == "number" and elapsed >= def.Minutes * 60 then
			local ok2, res = invoke("ClaimPlaytimeReward", i)
			if ok2 and res ~= false then
				C.claims += 1
				task.wait(0.35)
			end
		end
	end
end

local function claimFreeGifts()
	local ok, st = invoke(rname("FreeGifts", "GetStatus", "FreeGiftsGetStatus"))
	if not ok or type(st) ~= "table" then return end
	local tiers = st.Tiers or st
	if type(tiers) ~= "table" then return end
	local spin = rname("FreeGifts", "Spin", "FreeGiftsSpin")
	for k, info in pairs(tiers) do
		if not (alive and S.freeGifts) then break end
		local rem = type(info) == "table" and (info.RemainingSeconds or info.Remaining) or (type(info) == "number" and info) or 0
		local idx = tonumber(k)
		if idx and type(rem) == "number" and rem <= 0 and invoke(spin, idx) then task.wait(0.4) end
	end
end

local function claimDaily()
	local ok, st = invoke("GetDailyRewardsStatus")
	if not ok or type(st) ~= "table" then return end
	local can = st.CanClaim == true or st.Ready == true or st.Claimable == true or st.Available == true
		or (st.ClaimedToday == false and st.Claimed ~= true)
		or (type(st.RemainingSeconds) == "number" and st.RemainingSeconds <= 0)
	if can then invoke("ClaimDailyReward") end
end

local function claimOffline()
	local ok, st = invoke("GetOfflineEarningsStatus")
	if not ok or type(st) ~= "table" or st.CanClaim == false then return end
	local amount = st.Amount or st.Cash or st.Earnings or st.Value
	if type(amount) == "number" and amount <= 0 then return end
	invoke("ClaimOfflineEarnings")
end

local function claimSimbang()
	local ok, st = invoke("SimbangGabiStatus")
	if ok and type(st) == "table" and (st.CanClaim == false or st.Ready == false) then return end
	invoke("SimbangGabiClaim")
end

local function claimIndex()
	local n = 0
	local ok, res = invoke("ClaimAllAnimalRewards")
	if ok and res ~= false then n += 1 end
	local ok2, st = invoke("GetIndexStatus")
	if ok2 and type(st) == "table" then
		local list = st.Claimable or st.Ready or st.Animals or st.Rewards or st
		if type(list) == "table" then
			for key, e in pairs(list) do
				if not (alive and S.index) then break end
				local can, id = false, key
				if type(e) == "boolean" then
					can = e
				elseif type(e) == "table" then
					can = e.CanClaim == true or e.Ready == true or e.Claimable == true or e.Completed == true
					id = e.Id or e.Name or e.Animal or key
				end
				if can and invoke("ClaimAnimalReward", id) then
					n += 1
					task.wait(0.15)
				end
			end
		end
	end
	if n > 0 then notify("Index", "Claimed index rewards x" .. n) end
end

local function claimGroup()
	invoke(rname("GroupRewards", "GetStatus", "GetStatus"))
	invoke(rname("GroupRewards", "ClaimReward", "ClaimReward"))
end

local function rebirthStep()
	local nxt = M.RebirthConfig.GetNext(pdv("Rebirths", 0))
	if nxt and pdv("Level", 1) >= nxt.LevelRequired then
		if OnBar.Value then
			stopTraining()
			task.wait(0.4)
		end
		local ok, res = invoke(rname("Rebirth", "RequestRebirth", "RequestRebirth"))
		if ok and res ~= false then
			C.rebirths += 1
			task.wait(1.5)
		end
	end
end

local function santaStep()
	local name = (M.SantaConfig and M.SantaConfig.FOLDER) or "SantaGifts"
	local folder = Workspace:FindFirstChild(name) or Workspace:FindFirstChild(name, true)
	local _, _, r = char()
	if not (folder and r) then return end
	local list, n = {}, 0
	for _, g in folder:GetChildren() do
		local body = bodyOf(g)
		list[#list + 1] = { g = g, body = body, d = body and (r.Position - body.Position).Magnitude or math.huge }
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	for _, e in list do
		if not (alive and S.santa) then break end
		local id = e.g:GetAttribute("GiftId")
		if id == nil or LP:GetAttribute("SantaGiftOpened_" .. tostring(id)) == nil then
			if e.body and e.d > 8.5 then
				walkBlocking(e.body.Position, 8, math.clamp(e.d / 10 + 8, 10, 32), function() return not S.santa end)
			end
			local prompt = e.g:FindFirstChildWhichIsA("ProximityPrompt", true)
			if prompt and prompt.Enabled then
				press(prompt)
				n += 1
				task.wait(0.35)
			end
		end
	end
	if n > 0 then notify("Santa", "Opened " .. n .. " present(s)") end
end

local function ulanStep()
	local def = M.RemoteConfig.UlanNgBalut
	local catch = (type(def) == "table" and type(def.Catch) == "table" and def.Catch.Name) or "UlanCatch"
	local getDrops = (type(def) == "table" and type(def.GetDrops) == "table" and def.GetDrops.Name) or "UlanGetDrops"
	local _, _, r = char()
	if not r then return end
	local ok, drops = invoke(getDrops)
	if not (ok and type(drops) == "table") then return end
	local caught, nearest, nd = 0, nil, math.huge
	for _, drop in pairs(drops) do
		if not (alive and S.ulan) then break end
		local id, pos = drop, nil
		if type(drop) == "table" then
			id = drop.Id or drop.id or drop.DropId
			pos = drop.Position or drop.Pos or drop.Land or drop.LandPos
		end
		if id ~= nil then
			local d = typeof(pos) == "Vector3" and (r.Position - pos).Magnitude or 0
			if d > 16 then
				if d < nd then nd, nearest = d, pos end
			else
				fire(catch, id)
				caught += 1
				task.wait(0.05)
			end
		end
	end
	local m = current()
	if caught == 0 and nearest and (m == nil or m == "bench") then
		if OnBar.Value then stopTraining() else walk(nearest, 11, "ulan", 20) end
	end
end

local jobs = {
	{ "freeGifts", 5, claimFreeGifts },
	{ "daily", 30, claimDaily },
	{ "offline", 20, claimOffline },
	{ "simbang", 15, claimSimbang },
	{ "index", 20, claimIndex },
	{ "group", 45, claimGroup },
}

local P = {}
local ctl, isDrop = {}, {}
local statusText = {}

local Window = Rayfield:CreateWindow({
	Name = "Balut Hub  |  v3.0",
	LoadingTitle = "Balut Hub",
	LoadingSubtitle = "v3.0",
	Theme = "Ocean",
	ConfigurationSaving = { Enabled = false },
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

local function para(tab, title)
	local p = tab:CreateParagraph({ Title = title, Content = "..." })
	local last
	return function(text)
		if text == last then return end
		last = text
		elevate()
		pcall(function() p:Set({ Title = title, Content = text }) end)
	end
end

local function toggle(tab, key, name, cb)
	ctl[key] = tab:CreateToggle({
		Name = name, CurrentValue = S[key], Flag = key,
		Callback = function(v)
			S[key] = v
			if cb then cb(v) end
		end,
	})
end

local function slider(tab, key, name, lo, hi, step, suffix)
	ctl[key] = tab:CreateSlider({
		Name = name, Range = { lo, hi }, Increment = step, Suffix = suffix or "", CurrentValue = S[key], Flag = key,
		Callback = function(v) S[key] = v end,
	})
end

local function dropdown(tab, key, name, options, cb)
	isDrop[key] = true
	ctl[key] = tab:CreateDropdown({
		Name = name, Options = options, CurrentOption = { S[key] }, MultipleOptions = false, Flag = key,
		Callback = function(o)
			local v = type(o) == "table" and o[1] or o
			if type(v) == "string" then
				S[key] = v
				if cb then cb(v) end
			end
		end,
	})
end

local function input(tab, key, name, placeholder)
	ctl[key] = tab:CreateInput({
		Name = name, CurrentValue = S[key], PlaceholderText = placeholder, RemoveTextAfterFocusLost = false, Flag = key,
		Callback = function(v) S[key] = v end,
	})
end

local function unlockShift(c)
	if not S.unlockShift then return end
	local a = c:GetAttribute("BenchPress")
	if a ~= nil and a ~= false then
		pcall(function() CAS:UnbindAction("BenchBlockShift") end)
		local h = c:FindFirstChildOfClass("Humanoid")
		if h then h.AutoRotate = true end
	end
end

local function bindChar(c)
	on(c:GetAttributeChangedSignal("BenchPress"), function() task.defer(unlockShift, c) end)
	task.defer(unlockShift, c)
end

local function hookBackpack()
	local bp = LP:FindFirstChildOfClass("Backpack")
	if bp then
		on(bp.ChildAdded, function(t)
			if t:IsA("Tool") and not t:GetAttribute("SeedTool") then R.dirty = true end
		end)
	end
end

local function setStatus(text)
	if P.config then P.config(text) end
end

local function saveConfig()
	if not writefile then return setStatus("writefile not supported") end
	local data = {}
	for k in DEFAULT do data[k] = S[k] end
	local ok = pcall(function() writefile(CONFIG_FILE, HttpService:JSONEncode(data)) end)
	setStatus(ok and ("Saved to " .. CONFIG_FILE) or "Save failed")
end

local function applyConfig(cfg)
	elevate()
	for k, d in pairs(DEFAULT) do
		local v = cfg[k]
		if type(v) == type(d) then
			S[k] = v
			local c = ctl[k]
			if c then
				pcall(function() c:Set(isDrop[k] and { v } or v) end)
			end
		end
	end
	if S.afk then R.phase = "Bench" end
	applyEffects()
	syncSkip()
end

local function readConfig()
	if not (readfile and isfile) then return nil, "readfile not supported" end
	local okE, exists = pcall(isfile, CONFIG_FILE)
	if not (okE and exists) then return nil, "No saved config found" end
	local okR2, raw = pcall(readfile, CONFIG_FILE)
	if not okR2 or type(raw) ~= "string" or raw == "" then return nil, "Read failed" end
	local okD, dec = pcall(function() return HttpService:JSONDecode(raw) end)
	if not okD or type(dec) ~= "table" then return nil, "Invalid config JSON" end
	return dec
end

local function unload()
	if not alive then return end
	alive = false
	petBusy = false
	navStop()
	for i = #H, 1, -1 do
		local h = H[i]
		h[1][h[2]] = h[3]
	end
	for tbl, keys in pairs(saved) do
		for k, v in pairs(keys) do tbl[k] = v end
	end
	if M.ThrowPowerChoice and M.ThrowPowerChoice.Set then pcall(M.ThrowPowerChoice.Set, nil) end
	if skipApplied then pcall(function() M.SkipSetting.SetEnabled(skipSaved == true) end) end
	for _, c in conns do
		if c.Connected then c:Disconnect() end
	end
	table.clear(conns)
	pcall(function() Rayfield:Destroy() end)
	env.BalutHub = nil
end
env.BalutHub = { unload = unload }

P.overview = para(Tabs.afk, "Overview")
toggle(Tabs.afk, "afk", "Full AFK Loop (Bench > Roll > Throw)", function(v)
	R.phase = "Bench"
end)
slider(Tabs.afk, "afkBench", "Bench Phase Duration", 10, 600, 5, "s")
slider(Tabs.afk, "afkRoll", "Roll Phase Duration", 5, 300, 5, "s")
slider(Tabs.afk, "afkThrow", "Throw Phase Duration", 5, 300, 5, "s")
toggle(Tabs.afk, "claimAfk", "Auto Claim AFK / Playtime Rewards")

P.bench = para(Tabs.bench, "Bench")
toggle(Tabs.bench, "bench", "Auto Bench Press + Auto 2x", function(v)
	if v then
		hookX2()
		tryX2()
	end
end)
toggle(Tabs.bench, "benchUpgrade", "Auto Upgrade Bench")
toggle(Tabs.bench, "unlockShift", "Unlock Shift-Lock on Bench", function(v)
	local c = LP.Character
	if v and c then unlockShift(c) end
end)

P.roll = para(Tabs.roll, "Roll & Night Vendor")
Tabs.roll:CreateSection("Roll Station")
dropdown(Tabs.roll, "rollMode", "Buy Filter Mode", { "Minimum Rarity", "Specific Balut", "All Affordable" })
dropdown(Tabs.roll, "rollMin", "Minimum Rarity to Buy", rarities)
dropdown(Tabs.roll, "rollTarget", "Specific Balut to Buy", buyable)
toggle(Tabs.roll, "roll", "Auto Roll & Buy Balut", function(v)
	if not v and R.ar then
		R.ar = false
		invoke(rname("Food", "AutoRollStop", "AutoRollStop"))
	end
end)
toggle(Tabs.roll, "officialRoll", "Official AutoRoll (gamepass only)", function(v)
	if not v and R.ar then
		R.ar = false
		invoke(rname("Food", "AutoRollStop", "AutoRollStop"))
	end
end)
toggle(Tabs.roll, "rollUpgrade", "Auto Upgrade Roll Stats")
Tabs.roll:CreateSection("Night Vendor")
dropdown(Tabs.roll, "vendorMode", "Vendor Buy Mode", { "Minimum Rarity", "Specific Balut", "All Affordable" })
dropdown(Tabs.roll, "vendorMin", "Minimum Vendor Rarity", rarities)
dropdown(Tabs.roll, "vendorTarget", "Specific Vendor Balut", vendorNames)
toggle(Tabs.roll, "vendor", "Auto Buy Night Vendor", function(v)
	resetVendor("toggle_" .. tostring(math.floor(os.clock())))
	R.label.vendor = nil
end)

P.throw = para(Tabs.throw, "Throw")
Tabs.throw:CreateSection("Throw Automation")
toggle(Tabs.throw, "throw", "Auto Throw")
toggle(Tabs.throw, "skip", "Skip Throw Animations", syncSkip)
toggle(Tabs.throw, "throwNight", "Auto Throw at Night")
Tabs.throw:CreateSection("Day / Night Rules")
toggle(Tabs.throw, "bestAtNight", "Throw Best Balut at Night")
dropdown(Tabs.throw, "dayMax", "Max Rarity to Throw (Day)", rarities)
Tabs.throw:CreateSection("Safeguards")
local reserveOpts = { NONE_THROW }
for _, r in rarities do reserveOpts[#reserveOpts + 1] = r end
dropdown(Tabs.throw, "reserve", "Keep Baluts At/Above Rarity", reserveOpts)
toggle(Tabs.throw, "fallbackBench", "Bench When Out of Balut")
Tabs.throw:CreateSection("Area Power")
toggle(Tabs.throw, "areaPower", "Auto Set Power for Target Area", applyPower)
dropdown(Tabs.throw, "area", "Target Area", areaOpts, function(v)
	applyPower()
	local need = areaPower[v]
	if v == "Max Power" then
		notify("Area Power", "Using maximum throw power")
	elseif need then
		notify("Area Power", v .. " needs ~" .. short(need) .. " power")
	end
end)

P.pets = para(Tabs.pets, "Pets")
Tabs.pets:CreateSection("Auto Equip")
toggle(Tabs.pets, "equipBest", "Auto Equip Best Pets", function() R.dirty = true end)
slider(Tabs.pets, "equipEvery", "Equip Check Interval", 5, 120, 5, "s")
Tabs.pets:CreateSection("Auto Fuse (" .. FUSE_N .. " same pets)")
dropdown(Tabs.pets, "fuseMax", "Max Rarity to Fuse", rarities)
toggle(Tabs.pets, "fuse", "Auto Fuse Pets")
Tabs.pets:CreateSection("Auto Sell")
input(Tabs.pets, "sellText", "Max $/s to Sell (5K / 10M / 25%)", "e.g. 5K, 10M, 500Sp or 25%")
toggle(Tabs.pets, "protectMut", "Protect Mutated Pets")
local keepOpts = { NONE_SELL }
for _, r in rarities do keepOpts[#keepOpts + 1] = r end
dropdown(Tabs.pets, "keepRarity", "Never Sell At/Above Rarity", keepOpts)
toggle(Tabs.pets, "sell", "Auto Sell Pets")
Tabs.pets:CreateButton({
	Name = "Run Fuse & Sell Now",
	Callback = function()
		task.spawn(function()
			elevate()
			if S.fuse then pcall(fusePets) end
			if S.sell then pcall(sellPets) end
			if not S.fuse and not S.sell then R.label.pets = "Enable Fuse or Sell first" end
		end)
	end,
})

Tabs.extra:CreateSection("Events")
toggle(Tabs.extra, "santa", "Auto Collect Santa Presents")
toggle(Tabs.extra, "ulan", "Auto Catch Balut Rain (Ulan)")
toggle(Tabs.extra, "liveEvents", "Auto Farm Live Events (UFO & Disco)")
Tabs.extra:CreateSection("Rewards")
toggle(Tabs.extra, "freeGifts", "Auto Spin Free Gifts")
toggle(Tabs.extra, "daily", "Auto Claim Daily Rewards")
toggle(Tabs.extra, "offline", "Auto Claim Offline Earnings")
toggle(Tabs.extra, "simbang", "Auto Claim Simbang Gabi")
toggle(Tabs.extra, "index", "Auto Claim Animal Index")
toggle(Tabs.extra, "group", "Auto Claim Group Rewards")
toggle(Tabs.extra, "lucky", "Keep Lucky Throw ON")
toggle(Tabs.extra, "rebirth", "Auto Rebirth")
Tabs.extra:CreateSection("Codes")
Tabs.extra:CreateInput({
	Name = "Redeem Code",
	PlaceholderText = "ENTER CODE",
	RemoveTextAfterFocusLost = false,
	Callback = function(text)
		local code = string.gsub(text or "", "^%s*(.-)%s*$", "%1")
		if code == "" then return end
		local ok, res = invoke("RedeemCode", code)
		notify("Code", (ok and res ~= false) and ("Redeemed: " .. code) or ("Failed: " .. code))
	end,
})
Tabs.extra:CreateSection("QoL")
toggle(Tabs.extra, "noShake", "Disable Level-Up & Throw Shake", applyEffects)
toggle(Tabs.extra, "antiAfk", "Anti-AFK")
toggle(Tabs.extra, "teleport", "Teleport Fallback if Stuck at Station")
Tabs.extra:CreateButton({ Name = "Unload Balut Hub", Callback = unload })

P.config = para(Tabs.config, "Config")
Tabs.config:CreateButton({ Name = "Save Config", Callback = saveConfig })
Tabs.config:CreateButton({
	Name = "Load Config",
	Callback = function()
		local cfg, err = readConfig()
		if cfg then
			applyConfig(cfg)
			setStatus("Loaded " .. CONFIG_FILE)
		else
			setStatus(err)
		end
	end,
})
Tabs.config:CreateButton({
	Name = "Delete Saved Config",
	Callback = function()
		if delfile and isfile and isfile(CONFIG_FILE) then
			setStatus(pcall(delfile, CONFIG_FILE) and "Deleted config" or "Delete failed")
		else
			setStatus("No config to delete")
		end
	end,
})
toggle(Tabs.config, "autoLoad", "Auto Load Config on Start")
Tabs.config:CreateButton({
	Name = "Reset All Settings",
	Callback = function()
		applyConfig(DEFAULT)
		setStatus("Reset to defaults")
	end,
})

on(LP.Idled, function()
	if alive and S.antiAfk then
		pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new())
		end)
	end
end)
on(OnBar.Changed, tryX2)
on(X2Active.Changed, tryX2)
on(Workspace:GetAttributeChangedSignal("IsNight"), function()
	resetVendor("night_" .. tostring(math.floor(os.clock())))
	navStop("vendor")
end)
on(LP.CharacterAdded, function(c)
	table.clear(cache)
	vcache = { at = 0 }
	navStop()
	bindChar(c)
	task.wait(0.5)
	hookBackpack()
	R.dirty = true
	R.onPad, R.noBalut = 0, 0
end)
if LP.Character then bindChar(LP.Character) end
hookBackpack()
hookX2()
applyEffects()

task.spawn(function()
	elevate()
	local last
	while alive do
		local m = current()
		if m ~= last then
			if Nav.owner ~= "block" then navStop() end
			if last == "roll" and R.ar then
				R.ar = false
				invoke(rname("Food", "AutoRollStop", "AutoRollStop"))
			end
			last = m
		end
		R.mode = m
		local delay = 0.3
		if OnBar.Value and (m == "roll" or m == "vendor" or m == "event") then
			stopTraining()
			task.wait(0.45)
		else
			local idle = m == nil and not S.afk
			local busy = false
			if S.benchUpgrade and (m == "bench" or idle) then
				local ok, res = pcall(upgradeStep)
				busy = ok and res
				if busy then delay = 0.15 end
			end
			if not busy then
				if S.rollUpgrade and (m == "roll" or idle) then pcall(rollUpgradeStep) end
				if m == "throw" then
					pcall(revealUi)
				end
				local step = m == "bench" and benchStep or m == "roll" and rollStep or m == "vendor" and vendorStep or m == "throw" and throwStep or m == "event" and eventStep
				if step then
					local ok, res = pcall(step)
					delay = ok and tonumber(res) or 0.3
				end
			end
		end
		task.wait(delay)
	end
end)

task.spawn(function()
	elevate()
	local seq, i = { "Bench", "Roll", "Throw" }, 1
	while alive do
		if S.afk and not (S.liveEvents and liveEvent()) and not (isNight() and (S.throwNight or (S.vendor and not R.vendorDone))) then
			local phase = seq[i]
			R.phase = phase
			local dur = phase == "Bench" and S.afkBench or (phase == "Roll" and S.afkRoll or S.afkThrow)
			local finish = os.clock() + dur
			local function stillOn()
				return alive and S.afk and not (S.liveEvents and liveEvent()) and not (isNight() and (S.throwNight or (S.vendor and not R.vendorDone)))
			end
			while stillOn() and os.clock() < finish do
				R.left = math.ceil(finish - os.clock())
				task.wait(0.5)
			end
			if stillOn() then
				if phase == "Throw" then
					local limit = os.clock() + 4
					while alive and S.afk and M.ThrowState.Phase ~= "Idle" and os.clock() < limit do task.wait(0.2) end
				end
				i = i % #seq + 1
			end
		else
			task.wait(0.5)
		end
	end
end)

task.spawn(function()
	elevate()
	while alive do
		local t = os.clock()
		if S.fuse and t - R.fuseAt >= 1.8 then
			R.fuseAt = t
			pcall(fusePets)
			petBusy = false
		end
		if S.sell and t - R.sellAt >= 2.2 then
			R.sellAt = t
			pcall(sellPets)
			petBusy = false
		end
		if S.equipBest and t - R.equipAt >= S.equipEvery then
			R.equipAt = t
			equipBest()
		end
		task.wait(0.35)
	end
end)

task.spawn(function()
	elevate()
	while alive do
		if S.claimAfk then pcall(afkRewards) end
		if S.rebirth and os.clock() - (R.jobAt.rebirth or 0) >= 2 then
			R.jobAt.rebirth = os.clock()
			pcall(rebirthStep)
		end
		for _, j in jobs do
			if S[j[1]] and os.clock() - (R.jobAt[j[1]] or 0) >= j[2] then
				R.jobAt[j[1]] = os.clock()
				pcall(j[3])
			end
		end
		if S.santa then pcall(santaStep) end
		if S.ulan then pcall(ulanStep) end
		if S.lucky and LP:GetAttribute("LuckyThrowOn") ~= true then fire("SetLuckyThrow", true) end
		task.wait(0.55)
	end
end)

task.spawn(function()
	elevate()
	while alive do
		if S.bench or R.mode == "bench" or R.fallback then
			hookX2()
			tryX2()
		end
		task.wait(0.35)
	end
end)

task.spawn(function()
	elevate()
	while alive do
		if S.skip then
			pcall(eggContinue)
			task.wait(0.15)
		else
			task.wait(0.5)
		end
	end
end)

local function prediction()
	local TC, PC = M.ThrowConfig, M.ThrowPowerChoice
	local power = 0
	if PC and PC.Get then
		local ok, v = pcall(PC.Get)
		if ok and type(v) == "number" then power = v end
	end
	if power <= 0 and PC and PC.GetMax then
		local ok, v = pcall(PC.GetMax)
		if ok and type(v) == "number" then power = v end
	end
	if power <= 0 then return end
	local okA, area = pcall(TC.GetReachedArea, power)
	local okD, dist = pcall(TC.GetLandingDistance, power, PERFECT)
	local okL, luck = pcall(TC.GetLuck, okD and dist or 0)
	if okA and type(area) == "string" then
		return area, (okL and type(luck) == "number") and luck or nil
	end
end

task.spawn(function()
	elevate()
	while alive do
		pcall(function()
			syncSkip()
			local m = current()
			local ev = liveEvent()
			P.overview(string.format(
				"Mode: %s | Cash $%s | Lv %d | Rebirths %d | %s%s%s | AFK claims %d",
				m or "idle", short(cash()), pdv("Level", 1), pdv("Rebirths", 0),
				isNight() and "Night" or "Day", ev and (" (" .. ev .. ")") or "",
				S.afk and (" | Phase " .. R.phase .. " " .. R.left .. "s") or "", C.claims
			))
			local lvl = pdv("PullUpBarLevel", 0)
			local lv = M.PullUpBarConfig.Levels[lvl]
			local xp = ((lv and lv.XpPerSecond) or 0) * (X2Active.Value and (X2.MULTIPLIER or 2) or 1)
			local x2 = "idle"
			if OnBar.Value then
				local b = x2Button()
				x2 = X2Active.Value and "ACTIVE" or ((b and b.Visible) and "READY" or "waiting")
			end
			P.bench(string.format("%s | %s XP/s | 2x %s | Clicks %d | Upgrade %s", R.label.bench or (OnBar.Value and "Training" or "Idle"), short(xp), x2, C.clicks, S.benchUpgrade and (R.label.upgrade or ("Lv " .. lvl)) or "OFF"))
			P.roll(string.format("Roll: %s | Rolls %d | Bought %d\nVendor: %s | Bought %d%s", R.label.roll or "Idle", C.rolls, C.bought, R.label.vendor or (S.vendor and "Waiting" or "Disabled"), C.vendor, R.vendorDone and " (done)" or ""))
			local area, luck = prediction()
			local th = m == "throw" and (R.label.throw or ("Phase: " .. tostring(M.ThrowState.Phase))) or "Idle"
			P.throw(string.format("%s%s | Throws %d%s%s", th, S.skip and " (Skip)" or "", C.throws,
				area and (" | Target " .. area .. (luck and string.format(" %.1fx", luck) or "")) or "",
				R.luck and string.format(" | Last %.2fx%s", R.luck, R.record and " [NEW]" or "") or ""))
			P.pets(string.format("%s | Sold %d | Fused %d | Equip %s | Fuse %s | Sell %s", R.label.pets or "Idle", C.sold, C.fused, S.equipBest and "ON" or "OFF", S.fuse and "ON" or "OFF", S.sell and "ON" or "OFF"))
		end)
		task.wait(0.6)
	end
end)

task.defer(function()
	elevate()
	local cfg = readConfig()
	if cfg and cfg.autoLoad == true and alive then
		applyConfig(cfg)
		setStatus("Auto-loaded " .. CONFIG_FILE)
	end
	notify("Balut Hub", "Ready")
end)
