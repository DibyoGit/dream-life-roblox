--!nocheck
-- JungleTrek (ModuleScript): the Amazon Jungle Trek on YOUR screen
-- * deep in the forest: tiny insects buzz round you, fireflies glow at night, the light turns green and shady
-- * things jump out at you along the trail: a jaguar leaps across the path, a snake drops from a branch,
--   howler monkeys roar in the trees, a branch comes crashing down, a cloud of blue butterflies
-- * the rope bridge sways when you're near it
-- * the LOG RAFT ride through the flooded forest (you choose the speed), with a caiman and an anaconda
-- * walk the whole loop to finish the trek (XP + a post)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB
local FONT = Enum.Font.GothamBold
local ROAR = "rbxassetid://9120031442"
local SPLASH = "rbxasset://sounds/impact_water.mp3"

local JT = {}
local gui, Action = nil, nil
local data = nil
local trail, events, raftPts = {}, {}, {}
local busy = false -- a scare is playing
local rafting = false

------------------------------------------------------------------
-- little helpers
------------------------------------------------------------------
local function part(parent, size, cf, color, mat, tr)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Size, p.CFrame, p.Color = size, cf, color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Transparency = tr or 0
	p.CastShadow = false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function sound(id, at, vol, speed)
	local host
	if typeof(at) == "Vector3" then
		host = part(workspace, V(1, 1, 1), CFrame.new(at), C(0, 0, 0), nil, 1)
		game:GetService("Debris"):AddItem(host, 8)
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol or 0.8
	s.PlaybackSpeed = speed or 1
	s.RollOffMinDistance = 20
	s.RollOffMaxDistance = 200
	s.Parent = host or SoundService
	s:Play()
	game:GetService("Debris"):AddItem(s, 8)
	return s
end

local function caption(text, col, secs)
	if not gui then
		return
	end
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Position = UDim2.new(0.5, 0, 0.16, 0)
	l.Size = UDim2.fromOffset(560, 64)
	l.BackgroundColor3 = C(10, 22, 12)
	l.BackgroundTransparency = 0.25
	l.TextColor3 = col or C(255, 240, 200)
	l.Font = FONT
	l.TextSize = 24
	l.TextWrapped = true
	l.Text = text
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 14)
	cr.Parent = l
	local st = Instance.new("UIStroke")
	st.Color = C(120, 200, 110)
	st.Thickness = 2
	st.Parent = l
	l.Parent = gui
	task.delay(secs or 3.5, function()
		TweenService:Create(l, TweenInfo.new(0.6), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		TweenService:Create(st, TweenInfo.new(0.6), { Transparency = 1 }):Play()
		task.wait(0.7)
		l:Destroy()
	end)
end

-- camera shake for the scary moments
local shakeUntil, shakeAmp = 0, 0
RunService:BindToRenderStep("JungleShake", Enum.RenderPriority.Camera.Value + 2, function()
	local now = os.clock()
	if now < shakeUntil then
		local cam = workspace.CurrentCamera
		local k = (shakeUntil - now) * shakeAmp
		cam.CFrame = cam.CFrame * CFrame.Angles(math.rad((math.random() - 0.5) * k), math.rad((math.random() - 0.5) * k), 0)
	end
end)
local function shake(secs, amp)
	shakeUntil = os.clock() + secs
	shakeAmp = amp
end

local function root()
	local ch = player.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

local function flat(v)
	return V(v.X, 0, v.Z)
end

local function segDist(p, a, b)
	local ab = flat(b - a)
	local ap = flat(p - a)
	local t = math.clamp(ap:Dot(ab) / math.max(ab:Dot(ab), 0.01), 0, 1)
	return (ap - ab * t).Magnitude
end

local function trailDist(p)
	local best = math.huge
	for i = 1, #trail - 1 do
		best = math.min(best, segDist(p, trail[i], trail[i + 1]))
	end
	return best
end

local function load()
	local raw = workspace:GetAttribute("JungleTrek")
	if type(raw) ~= "string" then
		return false
	end
	local ok, d = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not ok or type(d) ~= "table" then
		return false
	end
	data = d
	for i, p in ipairs(d.trail or {}) do
		trail[i] = V(p[1], p[2], p[3])
	end
	for i, e in ipairs(d.events or {}) do
		events[i] = { kind = e.kind, p = V(e.p[1], e.p[2], e.p[3]), d = V(e.d[1], 0, e.d[3]).Unit, last = -999 }
	end
	for i, p in ipairs(d.raft or {}) do
		raftPts[i] = V(p[1], p[2], p[3])
	end
	return #trail > 1
end

------------------------------------------------------------------
-- the scares
------------------------------------------------------------------
local fxFolder = nil
local function fx()
	if not (fxFolder and fxFolder.Parent) then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "JungleFX"
		fxFolder.Parent = workspace
	end
	return fxFolder
end

-- falling leaves from the canopy above a spot
local function leafFall(at, secs)
	local src = part(fx(), V(16, 1, 16), CFrame.new(at + V(0, 18, 0)), C(0, 0, 0), nil, 1)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(C(70, 130, 50), C(120, 150, 60))
	pe.Size = NumberSequence.new(0.5)
	pe.Lifetime = NumberRange.new(3, 4)
	pe.Rate = 40
	pe.Speed = NumberRange.new(1, 3)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Acceleration = V(0, -4, 0)
	pe.Drag = 1
	pe.RotSpeed = NumberRange.new(-180, 180)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.Parent = src
	task.delay(secs or 3, function()
		pe.Enabled = false
	end)
	game:GetService("Debris"):AddItem(src, (secs or 3) + 5)
end

local function butterflies(e, hrp)
	caption("🦋 A cloud of blue morpho butterflies flutters round you!", C(150, 210, 255))
	local list = {}
	for i = 1, 18 do
		local m = Instance.new("Model")
		local body = part(m, V(0.12, 0.12, 0.6), CFrame.new(), C(30, 30, 30))
		local wl = part(m, V(0.9, 0.05, 0.8), CFrame.new(-0.45, 0, 0), C(40, 120, 255), Enum.Material.Neon)
		local wr = part(m, V(0.9, 0.05, 0.8), CFrame.new(0.45, 0, 0), C(40, 120, 255), Enum.Material.Neon)
		m.PrimaryPart = body
		m.Parent = fx()
		list[i] = { m = m, wl = wl, wr = wr, ph = math.random() * 6, r = 3 + math.random() * 4, h = math.random() * 4 }
	end
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		local c = hrp.Parent and hrp.Position or e.p
		for _, b in ipairs(list) do
			local a = b.ph + t * 1.3
			local up = math.max(0, t - 6) * 6
			local pos = c + V(math.cos(a) * b.r, 1 + b.h + math.sin(t * 2 + b.ph) + up, math.sin(a) * b.r)
			local look = CFrame.lookAt(pos, pos + V(-math.sin(a), 0, math.cos(a)))
			local flap = math.sin(t * 18 + b.ph) * 0.9
			b.m.PrimaryPart.CFrame = look
			b.wl.CFrame = look * CFrame.Angles(0, 0, flap) * CFrame.new(-0.45, 0, 0)
			b.wr.CFrame = look * CFrame.Angles(0, 0, -flap) * CFrame.new(0.45, 0, 0)
		end
		if t > 9 then
			conn:Disconnect()
			for _, b in ipairs(list) do
				b.m:Destroy()
			end
		end
	end)
	task.wait(4)
end

local function monkeys(e, hrp)
	local right = V(-e.d.Z, 0, e.d.X)
	sound(ROAR, e.p + V(0, 20, 0) + right * 10, 0.6, 1.7)
	task.delay(0.6, function()
		sound(ROAR, e.p + V(0, 22, 0) - right * 12, 0.5, 1.9)
	end)
	caption("🐒 HOOO-HOOO! Howler monkeys are roaring in the trees right above you!", C(255, 220, 150))
	shake(1.2, 1.2)
	leafFall(e.p, 4)
	-- monkeys leaping from tree to tree over the path
	local list = {}
	for i = 1, 4 do
		local m = Instance.new("Model")
		local brown = C(110, 60, 30)
		local body = part(m, V(1.2, 1.4, 1), CFrame.new(), brown, Enum.Material.Fabric)
		part(m, V(0.9, 0.9, 0.9), CFrame.new(0, 1.1, -0.2), brown, Enum.Material.Fabric)
		part(m, V(0.25, 0.25, 2.4), CFrame.new(0, -0.2, 1.4) * CFrame.Angles(math.rad(-40), 0, 0), brown, Enum.Material.Fabric)
		for _, sx in ipairs({ -1, 1 }) do
			part(m, V(0.25, 1.6, 0.25), CFrame.new(sx * 0.7, 0.6, 0) * CFrame.Angles(0, 0, sx * 0.9), brown, Enum.Material.Fabric)
		end
		m.PrimaryPart = body
		m.Parent = fx()
		local side = (i % 2 == 0) and 1 or -1
		list[i] = { m = m, a = e.p + right * side * 12 + e.d * (i * 4 - 8) + V(0, 15, 0), b = e.p - right * side * 12 + e.d * (i * 4 - 6) + V(0, 17, 0), t0 = os.clock() + i * 0.5 }
	end
	local start = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for _, k in ipairs(list) do
			local u = math.clamp((now - k.t0) / 1.2, 0, 1)
			local pos = k.a:Lerp(k.b, u) + V(0, math.sin(u * math.pi) * 5, 0)
			k.m:PivotTo(CFrame.lookAt(pos, pos + (k.b - k.a) * V(1, 0, 1)) * CFrame.Angles(math.sin(now * 8) * 0.2, 0, 0))
		end
		if now - start > 5 then
			conn:Disconnect()
			for _, k in ipairs(list) do
				k.m:Destroy()
			end
		end
	end)
	task.wait(3)
end

local function branch(e, hrp)
	local at = (hrp.Position + e.d * 6) * V(1, 0, 1) + V(0, e.p.Y, 0)
	local right = V(-e.d.Z, 0, e.d.X)
	caption("💥 CRAAACK!", C(255, 200, 120), 1.4)
	leafFall(at, 2)
	local b = part(fx(), V(12, 1.6, 1.6), CFrame.new(at + V(0, 30, 0)) * CFrame.Angles(0, math.atan2(right.X, right.Z), 0.4), C(95, 75, 55), Enum.Material.Wood)
	b.Shape = Enum.PartType.Cylinder
	for k = -1, 1 do
		local leaf = part(fx(), V(3, 2, 3), b.CFrame * CFrame.new(k * 4, 1, 0), C(60, 120, 45), Enum.Material.LeafyGrass)
		leaf.Shape = Enum.PartType.Ball
		local wcf = b.CFrame:ToObjectSpace(leaf.CFrame)
		task.spawn(function()
			local t0 = os.clock()
			while os.clock() - t0 < 1.2 and leaf.Parent do
				leaf.CFrame = b.CFrame * wcf
				RunService.RenderStepped:Wait()
			end
			game:GetService("Debris"):AddItem(leaf, 8)
		end)
	end
	TweenService:Create(b, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = CFrame.new(at + V(0, 0.8, 0)) * CFrame.Angles(0, math.atan2(right.X, right.Z), 0) }):Play()
	task.wait(0.8)
	shake(0.8, 3)
	sound(SPLASH, at, 0.5, 0.5)
	caption("💥 A huge branch came crashing down — that was close!", C(255, 200, 120))
	game:GetService("Debris"):AddItem(b, 10)
	task.wait(2)
end

local function snake(e, hrp)
	local at = (hrp.Position + e.d * 3.5) * V(1, 0, 1) + V(0, e.p.Y, 0)
	-- a boa constrictor: a chain of patterned segments hanging from a branch
	local segs = {}
	local limb = part(fx(), V(10, 1.2, 1.2), CFrame.new(at + V(0, 15.5, 0)) * CFrame.Angles(0, math.atan2(e.d.X, e.d.Z), 0), C(95, 75, 55), Enum.Material.Wood)
	game:GetService("Debris"):AddItem(limb, 10)
	for i = 1, 16 do
		local s = part(fx(), V(0.75, 0.75, 0.75), CFrame.new(at + V(0, 15, 0)), i % 3 == 0 and C(60, 45, 30) or C(150, 130, 80), Enum.Material.SmoothPlastic)
		s.Shape = Enum.PartType.Ball
		segs[i] = s
	end
	local head = part(fx(), V(0.9, 0.7, 1.3), CFrame.new(at + V(0, 15, 0)), C(120, 105, 65))
	local eyes = {}
	for _, sx in ipairs({ -1, 1 }) do
		eyes[sx] = part(fx(), V(0.18, 0.18, 0.18), CFrame.new(), C(250, 220, 40), Enum.Material.Neon)
	end
	local tongue = part(fx(), V(0.08, 0.05, 0.7), CFrame.new(), C(220, 40, 60), Enum.Material.Neon)
	local t0 = os.clock()
	local dropped = false
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		-- hangs still, then DROPS to your head height, sways, then climbs back up
		local hang = t < 0.15 and 1 or (t < 0.45 and 1 + (t - 0.15) / 0.3 * 8 or (t < 6.5 and 9 or 9 - (t - 6.5) * 4))
		hang = math.max(hang, 0.5)
		local look = hrp.Parent and hrp.Position or at
		local prev = at + V(0, 15, 0)
		for i, s in ipairs(segs) do
			local u = i / #segs
			local sw = math.sin(t * 2.5 - u * 3) * u * 1.2
			local pos = at + V(sw, 15 - u * hang, math.cos(t * 2 - u * 2) * u * 0.6)
			s.CFrame = CFrame.new(pos)
			prev = pos
		end
		local hcf = CFrame.lookAt(prev - V(0, 0.4, 0), V(look.X, prev.Y - 0.2, look.Z))
		head.CFrame = hcf
		for sx, ey in pairs(eyes) do
			ey.CFrame = hcf * CFrame.new(sx * 0.35, 0.25, -0.4)
		end
		tongue.CFrame = hcf * CFrame.new(0, -0.1, -0.6 - (math.sin(t * 20) > 0 and 0.4 or 0))
		if t > 0.3 and not dropped then
			dropped = true
			shake(0.7, 2.5)
			caption("🐍 HISSSSS! A boa constrictor drops down from the branch!", C(200, 255, 140))
		end
		if t > 9 then
			conn:Disconnect()
			for _, s in ipairs(segs) do
				s:Destroy()
			end
			head:Destroy()
			tongue:Destroy()
			for _, ey in pairs(eyes) do
				ey:Destroy()
			end
		end
	end)
	task.wait(3)
end

local function jaguar(e, hrp)
	local jag = CollectionService:GetTagged("TrekJaguar")[1]
	local right = V(-e.d.Z, 0, e.d.X)
	local ahead = (hrp.Position + e.d * 9) * V(1, 0, 1) + V(0, e.p.Y, 0)
	local from = ahead + right * 9
	local to = ahead - right * 14
	-- glowing eyes in the bushes first...
	local eyes = {}
	for _, sx in ipairs({ -1, 1 }) do
		eyes[#eyes + 1] = part(fx(), V(0.35, 0.25, 0.2), CFrame.lookAt(from + V(0, 2.6, 0) + e.d * sx * 0.45, hrp.Position), C(255, 210, 60), Enum.Material.Neon)
	end
	caption("👀 Something is watching you from the bushes...", C(255, 230, 150), 2)
	sound(ROAR, from, 0.35, 0.6)
	task.wait(1.8)
	for _, ey in ipairs(eyes) do
		ey:Destroy()
	end
	-- ...then it LEAPS across the path right in front of you
	sound(ROAR, ahead, 1, 1)
	shake(1.2, 3.5)
	caption("🐆 A JAGUAR LEAPS ACROSS THE PATH!!", C(255, 190, 80), 3)
	if jag then
		local t0 = os.clock()
		while os.clock() - t0 < 1.1 do
			local u = (os.clock() - t0) / 1.1
			local pos = from:Lerp(to, u) + V(0, math.sin(u * math.pi) * 4.5, 0)
			jag:PivotTo(CFrame.lookAt(pos, pos + (to - from)) * CFrame.Angles(math.rad(20) * (1 - 2 * u), 0, 0))
			RunService.RenderStepped:Wait()
		end
		task.wait(0.6)
		jag:PivotTo(CFrame.new(V(e.p.X, e.p.Y - 80, e.p.Z)))
	end
	task.wait(1)
	caption("😮 Phew... jaguars hunt alone and are very shy — you were lucky to see one!", C(255, 235, 190))
end

local SCARES = { butterflies = butterflies, monkeys = monkeys, branch = branch, snake = snake, jaguar = jaguar }

------------------------------------------------------------------
-- the log raft
------------------------------------------------------------------
local function makeRaft(parent)
	local m = Instance.new("Model")
	m.Name = "LogRaft"
	local log = C(92, 70, 50)
	for k = -2, 2 do
		local l = part(m, V(10, 1.1, 1.1), CFrame.new(k * 1.1, 0, 0) * CFrame.Angles(0, math.rad(90), 0), log:Lerp(C(60, 45, 32), math.abs(k) * 0.15), Enum.Material.Wood)
		l.Shape = Enum.PartType.Cylinder
	end
	for _, zz in ipairs({ -2.6, 2 }) do
		part(m, V(5, 0.3, 1.4), CFrame.new(0, 1.3, zz), C(170, 120, 80), Enum.Material.WoodPlanks) -- bench seat
		part(m, V(5, 1.4, 0.25), CFrame.new(0, 2.1, zz + 0.7), C(170, 120, 80), Enum.Material.WoodPlanks) -- backrest
		for _, sx in ipairs({ -2, 2 }) do
			part(m, V(0.3, 0.8, 0.3), CFrame.new(sx, 0.8, zz), C(120, 85, 55), Enum.Material.Wood)
		end
	end
	local paddles = {}
	for _, sx in ipairs({ -1, 1 }) do
		local pm = Instance.new("Model")
		part(pm, V(0.15, 0.15, 4), CFrame.new(0, 0, 0), C(140, 100, 60), Enum.Material.Wood)
		part(pm, V(0.15, 0.9, 1.4), CFrame.new(0, 0, 2.4), C(220, 50, 40), Enum.Material.WoodPlanks)
		pm.Parent = m
		paddles[sx] = pm
	end
	m.Parent = parent
	return m, paddles
end

local function speedUI()
	local fr = Instance.new("Frame")
	fr.AnchorPoint = Vector2.new(1, 0.5)
	fr.Position = UDim2.new(1, -14, 0.5, 0)
	fr.Size = UDim2.fromOffset(150, 112)
	fr.BackgroundColor3 = C(14, 28, 16)
	fr.BackgroundTransparency = 0.3
	fr.Parent = gui
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 12)
	cr.Parent = fr
	local lab = Instance.new("TextLabel")
	lab.BackgroundTransparency = 1
	lab.Size = UDim2.new(1, 0, 0, 40)
	lab.Font = FONT
	lab.TextSize = 18
	lab.TextColor3 = Color3.new(1, 1, 1)
	lab.Parent = fr
	local function btn(text, x)
		local b = Instance.new("TextButton")
		b.Position = UDim2.fromOffset(x, 44)
		b.Size = UDim2.fromOffset(64, 36)
		b.BackgroundColor3 = C(40, 110, 50)
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = FONT
		b.TextSize = 17
		b.Text = text
		b.Parent = fr
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 8)
		c.Parent = b
		return b
	end
	local minus, plus = btn("🐢 −", 8), btn("+ 🐇", 78)
	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.Position = UDim2.fromOffset(0, 86)
	hint.Size = UDim2.new(1, 0, 0, 20)
	hint.Font = FONT
	hint.TextSize = 11
	hint.TextColor3 = C(190, 210, 190)
	hint.Text = "Q / E · L1 / R1"
	hint.Parent = fr
	return fr, lab, minus, plus
end

function JT.raft(info)
	local function finish()
		local ch = player.Character
		if ch and typeof(info) == "table" and typeof(info.arrive) == "CFrame" then
			ch:PivotTo(info.arrive)
		end
		if Action then
			Action:FireServer("raftDone")
		end
	end
	if rafting or typeof(info) ~= "table" then
		finish()
		return
	end
	if #raftPts < 3 then
		load()
	end
	local hrp = root()
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if #raftPts < 3 or not (hrp and hum) then
		finish()
		return
	end
	rafting = true
	-- the loop path (closed), measured
	local pts = raftPts
	local cum = { 0 }
	for i = 2, #pts do
		cum[i] = cum[i - 1] + (pts[i] - pts[i - 1]).Magnitude
	end
	local total = cum[#pts]
	local function at(s)
		s = math.clamp(s, 0, total)
		for i = 2, #pts do
			if cum[i] >= s then
				local u = (s - cum[i - 1]) / math.max(cum[i] - cum[i - 1], 0.01)
				return pts[i - 1]:Lerp(pts[i], u), (pts[i] - pts[i - 1]).Unit
			end
		end
		return pts[#pts], (pts[#pts] - pts[#pts - 1]).Unit
	end
	local raft, paddles = makeRaft(fx())
	local SPEEDS = { 0.5, 1, 1.6, 2.4 }
	local si, s, v = 2, 0, 0
	local fr, lab, minus, plus = speedUI()
	local function show()
		lab.Text = "🛶 Speed " .. tostring(SPEEDS[si]) .. "×"
	end
	show()
	minus.Activated:Connect(function()
		si = math.max(1, si - 1)
		show()
	end)
	plus.Activated:Connect(function()
		si = math.min(#SPEEDS, si + 1)
		show()
	end)
	local CAS = game:GetService("ContextActionService")
	CAS:BindActionAtPriority("RaftCtl", function(_, state, input)
		if state == Enum.UserInputState.Begin then
			local k = input.KeyCode
			if k == Enum.KeyCode.Q or k == Enum.KeyCode.ButtonL1 then
				si = math.max(1, si - 1)
			else
				si = math.min(#SPEEDS, si + 1)
			end
			show()
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1)
	caption("🛶 Paddling into the flooded forest... keep your hands inside the raft!", C(200, 255, 180))
	local stand = (hum.RigType == Enum.HumanoidRigType.R15) and (hum.HipHeight + hrp.Size.Y / 2 + 0.05) or 3
	-- what happens along the way
	local caimanDone, snakeDone, birdsDone = false, false, false
	local caimanParts = nil
	local t0 = os.clock()
	local done = false
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		dt = math.min(dt, 0.1)
		if not hrp.Parent then
			done = true
			return
		end
		local target = 3.2 * SPEEDS[si]
		v = v + math.clamp(target - v, -3 * dt, 2 * dt)
		if s > total - 6 then
			v = math.min(v, math.max(0.6, (total - s) * 0.6))
		end
		s = s + v * dt
		local p, d = at(s)
		local t = os.clock()
		local cf = CFrame.lookAt(p, p + d) * CFrame.new(0, 0.25 + math.sin(t * 1.6) * 0.12, 0) * CFrame.Angles(math.sin(t * 1.1) * 0.03, 0, math.sin(t * 1.4) * 0.04)
		raft:PivotTo(cf)
		for sx, pm in pairs(paddles) do
			local a = t * 2.4 * SPEEDS[si] + (sx > 0 and math.pi or 0)
			pm:PivotTo(cf * CFrame.new(sx * 3.2, 1.4, -1) * CFrame.Angles(math.sin(a) * 0.9, 0, sx * 0.5) * CFrame.new(0, 0, 1.2))
		end
		hrp.CFrame = cf * CFrame.new(0, 1.45 + stand, 0.2)
		hrp.AssemblyLinearVelocity = Vector3.zero
		local frac = s / total
		local right = cf.RightVector
		if frac > 0.22 and not caimanDone then
			caimanDone = true
			-- a caiman surfaces right beside the raft... and SNAPS
			local cp = p + right * 4 + d * 3
			caimanParts = {
				part(fx(), V(1.6, 0.4, 3.4), CFrame.lookAt(cp, cp - right) , C(40, 45, 30)),
				part(fx(), V(0.3, 0.3, 0.3), CFrame.lookAt(cp, cp - right) * CFrame.new(-0.45, 0.35, -0.6), C(255, 200, 40), Enum.Material.Neon),
				part(fx(), V(0.3, 0.3, 0.3), CFrame.lookAt(cp, cp - right) * CFrame.new(0.45, 0.35, -0.6), C(255, 200, 40), Enum.Material.Neon),
			}
			caption("👀 Two yellow eyes in the water...", C(255, 230, 150), 2)
			task.delay(1.6, function()
				if caimanParts then
					local jaw = part(fx(), V(1.4, 0.3, 2.6), caimanParts[1].CFrame * CFrame.new(0, 0.5, -0.6) * CFrame.Angles(math.rad(35), 0, 0), C(50, 55, 38))
					sound(SPLASH, cp, 1, 0.8)
					shake(0.8, 3)
					caption("🐊 SNAP! A black caiman lunges at the raft!", C(255, 200, 120))
					task.wait(1.2)
					jaw:Destroy()
					for _, q in ipairs(caimanParts) do
						q:Destroy()
					end
					caimanParts = nil
				end
			end)
		end
		if frac > 0.5 and not snakeDone then
			snakeDone = true
			-- an anaconda swims past in front of the raft
			local a0 = p + d * 9 + right * 10
			local a1 = p + d * 9 - right * 12
			local segs = {}
			for i = 1, 14 do
				local sp = part(fx(), V(1, 0.7, 1), CFrame.new(a0), i % 3 == 0 and C(30, 35, 20) or C(80, 90, 40))
				sp.Shape = Enum.PartType.Ball
				segs[i] = sp
			end
			caption("🐍 An ANACONDA is swimming past the raft — the biggest snake in the world!", C(200, 255, 140))
			task.spawn(function()
				local st = os.clock()
				while os.clock() - st < 6 do
					local u = (os.clock() - st) / 6
					for i, sp in ipairs(segs) do
						local k = math.clamp(u * 1.4 - i * 0.025, 0, 1)
						local q = a0:Lerp(a1, k)
						sp.CFrame = CFrame.new(q + d * math.sin(k * 14 + i * 0.6) * 0.9 + V(0, -0.15, 0))
					end
					RunService.RenderStepped:Wait()
				end
				for _, sp in ipairs(segs) do
					sp:Destroy()
				end
			end)
		end
		if frac > 0.76 and not birdsDone then
			birdsDone = true
			caption("🦜 Look up! Macaws fly over the flooded trees", C(255, 220, 120))
		end
		if s >= total - 0.05 then
			done = true
		end
	end)
	while not done and os.clock() - t0 < 220 do
		task.wait()
	end
	conn:Disconnect()
	CAS:UnbindAction("RaftCtl")
	fr:Destroy()
	raft:Destroy()
	rafting = false
	finish()
end

------------------------------------------------------------------
-- ambience: insects, fireflies, green shade, the swaying bridge, the scares and the finish
------------------------------------------------------------------
function JT.init(g, action)
	gui, Action = g, action
	task.spawn(function()
		while not load() do
			task.wait(3)
		end
	end)
	-- insects buzzing round you (they follow your camera)
	local bugHost = part(nil, V(10, 6, 10), CFrame.new(), C(0, 0, 0), nil, 1)
	local bugs = Instance.new("ParticleEmitter")
	bugs.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	bugs.Color = ColorSequence.new(C(25, 25, 18))
	bugs.LightEmission = 0
	bugs.Size = NumberSequence.new(0.09)
	bugs.Lifetime = NumberRange.new(2, 4)
	bugs.Rate = 18
	bugs.Speed = NumberRange.new(0.6, 2.4)
	bugs.SpreadAngle = Vector2.new(180, 180)
	bugs.RotSpeed = NumberRange.new(-300, 300)
	bugs.Drag = 0.5
	bugs.Enabled = false
	bugs.Parent = bugHost
	local motes = bugs:Clone()
	motes.Color = ColorSequence.new(C(255, 245, 190))
	motes.LightEmission = 0.6
	motes.Size = NumberSequence.new(0.06)
	motes.Rate = 8
	motes.Speed = NumberRange.new(0.1, 0.5)
	motes.Parent = bugHost
	-- fireflies at night
	local flies = {}
	for i = 1, 26 do
		local p = part(nil, V(0.22, 0.22, 0.22), CFrame.new(), C(200, 255, 120), Enum.Material.Neon)
		p.Shape = Enum.PartType.Ball
		flies[i] = { p = p, off = V((math.random() - 0.5) * 40, math.random() * 6 + 0.5, (math.random() - 0.5) * 40), ph = math.random() * 6 }
	end
	-- the deep forest shade
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "JungleShade"
	cc.TintColor = Color3.new(1, 1, 1)
	cc.Enabled = false
	cc.Parent = Lighting
	local shade = 0
	-- the rope bridge
	local bridgeRest = setmetatable({}, { __mode = "k" })
	-- trek progress
	local visited, toldStart, finished = {}, 0, false
	RunService.Heartbeat:Connect(function(dt)
		local hrp = root()
		local cam = workspace.CurrentCamera
		if not (hrp and cam and #trail > 1) then
			return
		end
		local inBrazil = player:GetAttribute("Zone") == "brazil"
		local d = inBrazil and trailDist(hrp.Position) or math.huge
		local inJungle = d < 55 and math.abs(hrp.Position.Y - trail[1].Y) < 60
		-- shade and bugs
		shade = shade + math.clamp((inJungle and 1 or 0) - shade, -dt * 0.6, dt * 0.6)
		cc.Enabled = shade > 0.01
		cc.TintColor = Color3.new(1, 1, 1):Lerp(C(205, 235, 195), shade)
		cc.Brightness = -0.06 * shade
		cc.Saturation = 0.15 * shade
		cc.Contrast = 0.06 * shade
		bugs.Enabled = inJungle
		motes.Enabled = inJungle
		if inJungle then
			bugHost.Parent = workspace
			bugHost.CFrame = CFrame.new(cam.CFrame.Position + cam.CFrame.LookVector * 7)
		elseif bugHost.Parent and not bugs.Enabled then
			bugHost.Parent = nil
		end
		local ct = Lighting.ClockTime
		local night = ct < 6.4 or ct > 18
		local t = os.clock()
		for _, fl in ipairs(flies) do
			if inJungle and night then
				local glow = (math.sin(t * 2.3 + fl.ph * 3) + 1) / 2
				fl.p.Parent = workspace
				fl.p.Transparency = 1 - glow * 0.95
				fl.p.CFrame = CFrame.new(hrp.Position * V(1, 0, 1) + V(0, hrp.Position.Y - 2.5, 0) + fl.off + V(math.sin(t * 0.4 + fl.ph) * 3, math.sin(t * 0.7 + fl.ph), math.cos(t * 0.3 + fl.ph) * 3))
			elseif fl.p.Parent then
				fl.p.Parent = nil
			end
		end
		if not inBrazil then
			return
		end
		-- the rope bridge sways
		for _, m in ipairs(CollectionService:GetTagged("SwayBridge")) do
			local c = m:GetAttribute("Center")
			if typeof(c) == "Vector3" and (cam.CFrame.Position - c).Magnitude < 90 then
				local rec = bridgeRest[m]
				if not rec then
					rec = { parts = {}, rest = {}, u = {}, cfs = {} }
					for _, p in ipairs(m:GetChildren()) do
						if p:IsA("BasePart") then
							table.insert(rec.parts, p)
							table.insert(rec.rest, p.CFrame)
							table.insert(rec.u, p:GetAttribute("U") or 0.5)
						end
					end
					bridgeRest[m] = rec
				end
				local onIt = (hrp.Position - c).Magnitude < 12
				local amp = onIt and 1 or 0.35
				for i, rest in ipairs(rec.rest) do
					local u = rec.u[i]
					local k = math.sin(u * math.pi)
					rec.cfs[i] = rest * CFrame.new(math.sin(t * 1.7) * 0.35 * k * amp, -math.abs(math.sin(t * 2.3)) * 0.25 * k * amp, 0) * CFrame.Angles(0, 0, math.sin(t * 1.7) * 0.05 * k * amp)
				end
				workspace:BulkMoveTo(rec.parts, rec.cfs, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end
		if rafting then
			return
		end
		-- the trailhead welcome
		if (hrp.Position - trail[1]).Magnitude < 14 and t - toldStart > 120 then
			toldStart = t
			caption("🌿 THE JUNGLE TREK — follow the muddy path into the rainforest... and stay alert! 🐆", C(200, 255, 170), 5)
		end
		-- checkpoints for finishing the loop
		for i, q in ipairs(trail) do
			if (flat(hrp.Position - q)).Magnitude < 16 then
				visited[i] = true
			end
		end
		if not finished then
			local n = 0
			for i = 1, #trail do
				if visited[i] then
					n += 1
				end
			end
			if n >= #trail - 1 and (flat(hrp.Position - trail[1])).Magnitude < 16 then
				finished = true
				caption("🏆 You finished the JUNGLE TREK! A true rainforest explorer!", C(255, 225, 120), 5)
				if Action then
					Action:FireServer("trekDone")
				end
			end
		end
		-- the scares (each one at most once a minute)
		if not busy then
			for _, e in ipairs(events) do
				if t - e.last > 60 and (flat(hrp.Position - e.p)).Magnitude < 13 then
					e.last = t
					busy = true
					task.spawn(function()
						local ok, err = pcall(SCARES[e.kind], e, hrp)
						if not ok then
							warn("[JungleTrek] " .. tostring(err))
						end
						busy = false
					end)
					break
				end
			end
		end
	end)
end

return JT
