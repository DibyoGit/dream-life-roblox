--!nocheck
-- WaterSports (ModuleScript)
-- Dubai water sports 🪂🌊
--   • PARASAILING: a speedboat tows you up to 50 m above the sea, out past the Palm island and back.
--     Let the rope out / reel it in to fly through 8 golden rings, switch camera angles, hide the HUD
--     and just enjoy the view: the light turns golden and the haze clears while you fly.
--   • brings the beach to life for everyone in Dubai: parasails flying over the sea, jet skiers
--     carving figure-eights, and dolphins jumping out at sea.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local RS = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local V = Vector3.new
local C = Color3.fromRGB

local WS = {}
local gui, Action
local active = nil -- the parasail ride in progress
local savedLight = nil

local BOAT_SPEED = 26 -- studs per second
local ROPE_MIN, ROPE_MAX, ROPE_START = 70, 250, 150
local SHOW_SPEED = 24
local RING_R = 11
local RING_FRACS = { 0.11, 0.21, 0.31, 0.42, 0.53, 0.63, 0.73, 0.83 }
local RING_HEIGHTS = { 80, 125, 170, 195, 140, 90, 175, 120 }
local STUD_M = 0.28 -- metres per stud (for the altitude read-out)

local SND = {
	wind = "rbxasset://sounds/action_falling.mp3",
	splash = "rbxasset://sounds/impact_water.mp3",
	ring = "rbxasset://sounds/electronicpingshort.wav",
}

local function padDown(...)
	for _, k in ipairs({ ... }) do
		local ok, down = pcall(function()
			return UIS:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, k)
		end)
		if ok and down then
			return true
		end
	end
	return false
end

local function sound(id, parent, vol, looped)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol or 0.5
	s.Looped = looped or false
	s.Parent = parent or SoundService
	return s
end

local function part(parent, size, cf, color, mat, shape)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end
-- an ellipsoid (a part with a sphere mesh stretched to its size)
local function blob(parent, size, cf, color)
	local p = part(parent, size, cf, color)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

------------------------------------------------------------------
-- smooth routes (Catmull-Rom through the route points)
------------------------------------------------------------------
local function catmull(p0, p1, p2, p3, t)
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (3 * p1 - p0 - 3 * p2 + p3) * t3)
end
local function buildCurve(pts, closed)
	local n = #pts
	local function P(i)
		if closed then
			return pts[(i - 1) % n + 1]
		end
		return pts[math.clamp(i, 1, n)]
	end
	local out = {}
	for i = 1, closed and n or n - 1 do
		local p0, p1, p2, p3 = P(i - 1), P(i), P(i + 1), P(i + 2)
		local steps = math.max(4, math.floor((p2 - p1).Magnitude / 4))
		for k = 0, steps - 1 do
			table.insert(out, catmull(p0, p1, p2, p3, k / steps))
		end
	end
	table.insert(out, closed and pts[1] or pts[n])
	local dist = { 0 }
	for i = 2, #out do
		dist[i] = dist[i - 1] + (out[i] - out[i - 1]).Magnitude
	end
	return { pts = out, dist = dist, total = dist[#dist], closed = closed }
end
local function posAt(cv, d)
	local dist, pts = cv.dist, cv.pts
	if cv.closed then
		d = d % cv.total
	elseif d < 0 then
		-- before the start: carry straight on backwards from the first point
		local dir0 = (pts[2] - pts[1]).Unit
		return pts[1] + dir0 * d
	else
		d = math.min(d, cv.total)
	end
	local lo, hi = 1, #pts
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if dist[mid] <= d then
			lo = mid
		else
			hi = mid
		end
	end
	local seg = dist[hi] - dist[lo]
	return pts[lo]:Lerp(pts[hi], seg > 0 and (d - dist[lo]) / seg or 0)
end
local function dirAt(cv, d)
	local a, b = posAt(cv, d - 5), posAt(cv, d + 5)
	local dir = V(b.X - a.X, 0, b.Z - a.Z)
	return dir.Magnitude > 0.01 and dir.Unit or V(1, 0, 0)
end
local function flat(v, fallback)
	v = V(v.X, 0, v.Z)
	return v.Magnitude > 0.05 and v.Unit or fallback
end

local waterParams = RaycastParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Include
waterParams.FilterDescendantsInstances = { workspace.Terrain }
waterParams.IgnoreWater = false
local function waterLevel(p)
	local hit = workspace:Raycast(p + V(0, 40, 0), V(0, -80, 0), waterParams)
	if hit and hit.Material == Enum.Material.Water then
		return hit.Position.Y
	end
	return nil
end
local function readPath(folder)
	local list = {}
	for _, v in ipairs(folder:GetChildren()) do
		if v:IsA("Vector3Value") then
			table.insert(list, v)
		end
	end
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	local pts = {}
	for i, v in ipairs(list) do
		pts[i] = v.Value
	end
	return pts
end
-- a route on the sea surface
local function seaCurve(folder, closed)
	local pts = readPath(folder)
	if #pts < 3 then
		return nil
	end
	local wy = waterLevel(pts[2]) or pts[2].Y
	for i, p in ipairs(pts) do
		pts[i] = V(p.X, wy, p.Z)
	end
	local cv = buildCurve(pts, closed)
	cv.wy = wy
	return cv
end

-- where the flyer hangs: the rope of length L trails back along the boat's track and up.
-- (L = 0: sitting on the back deck of the boat, ready to take off / just landed)
local function flyerPos(cv, s, L)
	return posAt(cv, s - (L * 0.6 + 6)) + V(0, L * 0.8 + 3, 0)
end

------------------------------------------------------------------
-- lighting: while you fly, the haze clears and the light turns golden
------------------------------------------------------------------
local function scenicLight(on)
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	local terr = workspace.Terrain
	local ti = TweenInfo.new(4, Enum.EasingStyle.Sine)
	local function tw(obj, props)
		if obj then
			TweenService:Create(obj, ti, props):Play()
		end
	end
	if on then
		if savedLight then
			return
		end
		savedLight = {
			clock = Lighting.ClockTime,
			atmo = atmo and { Density = atmo.Density, Haze = atmo.Haze, Glare = atmo.Glare },
			clouds = clouds and { Cover = clouds.Cover },
			cc = cc and { Saturation = cc.Saturation, Contrast = cc.Contrast },
			rays = rays and { Intensity = rays.Intensity },
			water = { WaterWaveSize = terr.WaterWaveSize, WaterReflectance = terr.WaterReflectance },
		}
		tw(Lighting, { ClockTime = 16.7 })
		tw(atmo, { Density = 0.22, Haze = 0.6, Glare = 0.35 })
		tw(clouds, { Cover = 0.34 })
		tw(cc, { Saturation = 0.18, Contrast = 0.08 })
		tw(rays, { Intensity = 0.12 })
		pcall(function()
			terr.WaterWaveSize = 0.28 -- little waves glittering in the sun, seen from above
			terr.WaterReflectance = 0.38
		end)
	elseif savedLight then
		local s = savedLight
		savedLight = nil
		tw(Lighting, { ClockTime = s.clock })
		tw(atmo, s.atmo)
		tw(clouds, s.clouds)
		tw(cc, s.cc)
		tw(rays, s.rays)
		pcall(function()
			terr.WaterWaveSize = s.water.WaterWaveSize
			terr.WaterReflectance = s.water.WaterReflectance
		end)
	end
end
function WS.lightingBusy()
	return savedLight ~= nil
end

------------------------------------------------------------------
-- golden rings, seagulls, dolphins
------------------------------------------------------------------
local function makeRing(center, dir)
	local m = Instance.new("Model")
	m.Name = "GoldRing"
	local cf = CFrame.lookAt(center, center + dir)
	local segs = 20
	local segLen = 2 * math.pi * RING_R / segs * 1.1
	for k = 0, segs - 1 do
		part(m, V(segLen, 1.1, 1.1), cf * CFrame.Angles(0, 0, k / segs * math.pi * 2) * CFrame.new(0, RING_R, 0), C(255, 205, 40), Enum.Material.Neon)
	end
	local core = part(m, V(1, 1, 1), cf, C(255, 255, 255))
	core.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = C(255, 210, 90)
	light.Range = 26
	light.Brightness = 2
	light.Parent = core
	local sp = Instance.new("ParticleEmitter")
	sp.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sp.Color = ColorSequence.new(C(255, 225, 120))
	sp.LightEmission = 1
	sp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	sp.Lifetime = NumberRange.new(0.8, 1.6)
	sp.Speed = NumberRange.new(8, 22)
	sp.SpreadAngle = Vector2.new(180, 180)
	sp.Rate = 4
	sp.Parent = core
	m.Parent = workspace
	return m, core, sp
end

local function makeGull(parent)
	local body = blob(parent, V(0.8, 0.7, 2.2), CFrame.new(), C(250, 250, 250))
	local wl = part(parent, V(2.6, 0.12, 0.9), CFrame.new(), C(215, 220, 228))
	local wr = part(parent, V(2.6, 0.12, 0.9), CFrame.new(), C(215, 220, 228))
	local beak = part(parent, V(0.2, 0.2, 0.5), CFrame.new(), C(250, 190, 40))
	return { body = body, wl = wl, wr = wr, beak = beak }
end
local function poseGull(g, pos, fwd, t)
	local cf = CFrame.lookAt(pos, pos + fwd)
	local flap = math.sin(t * 9) * 0.55
	g.body.CFrame = cf
	g.beak.CFrame = cf * CFrame.new(0, 0.05, -1.3)
	g.wl.CFrame = cf * CFrame.new(-0.3, 0.2, 0) * CFrame.Angles(0, 0, -flap) * CFrame.new(-1.3, 0, 0)
	g.wr.CFrame = cf * CFrame.new(0.3, 0.2, 0) * CFrame.Angles(0, 0, flap) * CFrame.new(1.3, 0, 0)
end

local function makeDolphin(parent)
	local grey, belly = C(112, 124, 138), C(205, 210, 215)
	local m = Instance.new("Model")
	m.Name = "Dolphin"
	local body = blob(m, V(2.2, 2.1, 8), CFrame.new(), grey)
	blob(m, V(1.6, 1.0, 5.4), CFrame.new(0, -0.6, -0.4), belly)
	blob(m, V(0.7, 0.6, 2), CFrame.new(0, -0.25, -4.4), grey) -- beak
	local fin = Instance.new("WedgePart")
	fin.Anchored, fin.CanCollide, fin.CanQuery, fin.CanTouch = true, false, false, false
	fin.Size = V(0.3, 1.5, 1.8)
	fin.CFrame = CFrame.new(0, 1.5, 0.4)
	fin.Color = grey
	fin.Parent = m
	part(m, V(3.2, 0.2, 1.1), CFrame.new(0, 0, 4.6), grey) -- tail flukes
	m.PrimaryPart = body
	m.Parent = parent
	local splashP = part(parent, V(1, 1, 1), CFrame.new(), grey) -- (outside the model: it stays where the dolphin hit the water)
	splashP.Transparency = 1
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(C(255, 255, 255))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.6, 1.1)
	pe.Speed = NumberRange.new(6, 12)
	pe.SpreadAngle = Vector2.new(40, 40)
	pe.Acceleration = V(0, -30, 0)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Rate = 0
	pe.Parent = splashP
	return { model = m, splash = splashP, pe = pe, wasUp = false }
end

------------------------------------------------------------------
-- the ride HUD
------------------------------------------------------------------
local FONT = Enum.Font.FredokaOne
local function lbl(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.TextColor3 = C(255, 255, 255)
	l.TextStrokeTransparency = 0.4
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end
local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 14)
	c.Parent = obj
end
local function button(parent, text, pos, size, color)
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 1)
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = color
	b.BackgroundTransparency = 0.1
	b.TextColor3 = C(255, 255, 255)
	b.Font = FONT
	b.TextSize = 20
	b.Text = text
	b.ZIndex = 7
	b.AutoButtonColor = true
	b.Parent = parent
	corner(b)
	return b
end

local function makeUI()
	local ui = {}
	local holder = Instance.new("Frame")
	holder.Name = "ParasailUI"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Parent = gui
	ui.holder = holder
	-- everything that "Hide HUD" hides lives in hud
	local hud = Instance.new("Frame")
	hud.Size = UDim2.fromScale(1, 1)
	hud.BackgroundTransparency = 1
	hud.Parent = holder
	ui.hud = hud
	local title = lbl(holder, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.new(0.9, 0, 0, 90),
		Text = "PARASAIL DUBAI", TextSize = 78, Font = Enum.Font.Garamond, TextTransparency = 1, TextStrokeTransparency = 1, ZIndex = 6,
	})
	local sub = lbl(holder, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.new(0.9, 0, 0, 40),
		Text = "5 0   M E T R E S   A B O V E   T H E   S E A", TextSize = 24, Font = Enum.Font.Garamond,
		TextTransparency = 1, TextStrokeTransparency = 1, ZIndex = 6,
	})
	task.spawn(function()
		task.wait(0.8)
		for _, l in ipairs({ title, sub }) do
			TweenService:Create(l, TweenInfo.new(1.5), { TextTransparency = 0, TextStrokeTransparency = 0.5 }):Play()
		end
		task.wait(4.5)
		for _, l in ipairs({ title, sub }) do
			TweenService:Create(l, TweenInfo.new(1.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
	-- progress bar + ring counter (top)
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 14)
	bar.Size = UDim2.new(0.3, 0, 0, 6)
	bar.BackgroundColor3 = C(20, 30, 40)
	bar.BackgroundTransparency = 0.3
	bar.Parent = hud
	corner(bar, 3)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = C(60, 190, 240)
	fill.Parent = bar
	corner(fill, 3)
	ui.fill = fill
	ui.rings = lbl(hud, {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 26), Size = UDim2.fromOffset(320, 34),
		Text = "🟡 0 / 8 golden rings", TextSize = 26, TextColor3 = C(255, 225, 110),
	})
	ui.hint = lbl(hud, {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 62), Size = UDim2.fromOffset(520, 30),
		Text = "", TextSize = 22,
	})
	-- captain's captions (bottom)
	local cap = lbl(hud, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -110), Size = UDim2.new(0.56, 0, 0, 70),
		BackgroundColor3 = C(10, 30, 50), BackgroundTransparency = 1, TextColor3 = C(255, 250, 235), TextSize = 21,
		TextWrapped = true, Text = "", TextTransparency = 1, TextStrokeTransparency = 1, ZIndex = 6,
	})
	corner(cap)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = cap
	ui.cap = cap
	-- altitude (right side) and the rope buttons
	ui.alt = lbl(hud, {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -24, 0.42, 0), Size = UDim2.fromOffset(170, 40),
		Text = "⬆ 0 m", TextSize = 30, TextXAlignment = Enum.TextXAlignment.Right,
	})
	ui.up = button(hud, "⬆ Higher", UDim2.new(1, -24, 0.42, 96), UDim2.fromOffset(150, 52), C(40, 140, 220))
	ui.down = button(hud, "⬇ Lower", UDim2.new(1, -24, 0.42, 156), UDim2.fromOffset(150, 52), C(40, 140, 220))
	lbl(hud, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -24, 0.42, 160), Size = UDim2.fromOffset(220, 20),
		Text = "W / S  •  R1 / L1", TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right,
	})
	ui.dip = button(hud, "💦 Splash dip (F / R2)", UDim2.new(1, -24, 0.42, 240), UDim2.fromOffset(200, 52), C(20, 170, 190))
	-- a blue flash over the whole screen when your face hits the water
	ui.flash = Instance.new("Frame")
	ui.flash.Size = UDim2.fromScale(1, 1)
	ui.flash.BackgroundColor3 = C(60, 170, 220)
	ui.flash.BackgroundTransparency = 1
	ui.flash.BorderSizePixel = 0
	ui.flash.ZIndex = 9
	ui.flash.Parent = holder
	-- bottom-right: camera, hide HUD, land
	ui.cam = button(hud, "🎥 Free look (C)", UDim2.new(1, -24, 1, -18), UDim2.fromOffset(200, 46), C(60, 60, 80))
	ui.leave = button(hud, "✖ Land now (B)", UDim2.new(1, -236, 1, -18), UDim2.fromOffset(170, 46), C(170, 50, 40))
	-- hide/show HUD stays visible on its own
	ui.hide = button(holder, "🙈 Hide HUD (H)", UDim2.new(0, 230, 1, -18), UDim2.fromOffset(200, 46), C(60, 60, 80))
	ui.hide.AnchorPoint = Vector2.new(1, 1)
	return ui
end

------------------------------------------------------------------
-- the parasail ride
------------------------------------------------------------------
-- a big white splash on the sea surface (the dip, and when you land)
local function seaSplash(pos, size)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = true, false, false, false, 1
	p.Size = V(1, 1, 1)
	p.CFrame = CFrame.new(pos)
	p.Parent = workspace
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(C(235, 248, 255))
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2 * size), NumberSequenceKeypoint.new(1, 3.5 * size) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.6, 1.2)
	e.Speed = NumberRange.new(12 * size, 26 * size)
	e.SpreadAngle = Vector2.new(55, 55)
	e.Acceleration = V(0, -45, 0)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rate = 0
	e.Parent = p
	e:Emit(math.floor(50 * size))
	local snd = sound(SND.splash, p, 0.9)
	snd:Play()
	task.delay(3, function()
		p:Destroy()
	end)
end
local CAPTAIN = "🧑‍✈️ Captain Zaid: "
local SCRIPT = {
	{ 0.0, "Welcome to Marina Blue! Sit back in your harness — the boat will lift you up into the sky. 🪂" },
	{ 0.06, "Up, up and away! Press ⬆ / ⬇ to let the rope out or reel it in. Fly through all 8 golden rings! 🟡" },
	{ 0.17, "Look back over your shoulder: that's all of Dubai — and the Burj Sky Tower, the tallest tower in the world! 🏙️" },
	{ 0.29, "On your RIGHT: the Palm island! People built it in the sea, in the shape of a palm tree. 🌴" },
	{ 0.41, "See the giant hotel at the tip of the Palm? And that huge cruise ship out at sea! 🚢" },
	{ 0.53, "Look DOWN! Dolphins love racing the boat. 🐬" },
	{ 0.66, "Turning for home… Straight ahead: the whole Dubai skyline. What a view! ✨" },
	{ 0.86, "Nearly back! I'm reeling you in — get ready to land on the boat. 🙌" },
}

local function stop(finished)
	local t = active
	if not t then
		return
	end
	active = nil
	RunService:UnbindFromRenderStep("ParasailRide")
	for _, c in ipairs(t.conns) do
		c:Disconnect()
	end
	for _, obj in ipairs(t.trash) do
		if obj then
			obj:Destroy()
		end
	end
	if t.ui then
		local ui = t.ui.holder
		TweenService:Create(t.ui.cap, TweenInfo.new(0.5), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		task.delay(0.6, function()
			ui:Destroy()
		end)
	end
	scenicLight(false)
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	if t.hum and t.hum.Parent then
		cam.CameraSubject = t.hum
		t.hum.JumpPower, t.hum.JumpHeight, t.hum.WalkSpeed = t.jp, t.jh, t.ws
		t.hum.Sit = false
	end
	if t.hrp and t.hrp.Parent then
		t.hrp.AssemblyLinearVelocity = Vector3.zero
		local sp = sound(SND.splash, nil, 0.6)
		sp:Play()
		task.delay(3, function()
			sp:Destroy()
		end)
	end
	Action:FireServer("parasailDone", finished == true, t.got or 0)
end

function WS.start(info)
	if active then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local kit = RS:FindFirstChild("WaterSportsKit")
	local chute = char and char:WaitForChild("Parasail", 5)
	local harness = chute and chute:WaitForChild("Harness", 3)
	local cv = kit and kit:FindFirstChild("RidePath") and seaCurve(kit.RidePath, false)
	if not (hum and hrp and harness and cv and kit:FindFirstChild("TowBoat")) then
		Action:FireServer("parasailDone", false, 0) -- never leave the server thinking you are still flying
		return
	end
	local total = cv.total
	local t = {
		hum = hum, hrp = hrp, conns = {}, trash = {}, got = 0,
		jp = hum.JumpPower, jh = hum.JumpHeight, ws = hum.WalkSpeed,
		s = 0, speed = 0, L = 0, target = ROPE_START, t0 = os.clock(), line = 0,
		camMode = 1, orbit = 0, hidden = false,
	}
	-- the tow boat (only on your screen) and the tow rope up to your harness
	local boat = kit.TowBoat:Clone()
	boat.Parent = workspace
	table.insert(t.trash, boat)
	local towPost = boat:FindFirstChild("TowPost", true)
	local rope = Instance.new("Beam")
	rope.Attachment0 = towPost and towPost:FindFirstChild("Tow")
	rope.Attachment1 = harness:FindFirstChild("Tow")
	rope.Width0, rope.Width1 = 0.2, 0.2
	rope.Color = ColorSequence.new(C(250, 250, 245))
	rope.FaceCamera = true
	rope.Segments = 1
	rope.Parent = boat
	local engine, wakes = nil, {}
	for _, d in ipairs(boat:GetDescendants()) do
		if d:IsA("Sound") and d.Name == "Engine" then
			engine = d
		elseif d:IsA("ParticleEmitter") then
			table.insert(wakes, d)
		end
	end
	if engine then
		engine.Volume = 0.45
		engine:Play()
	end
	local wind = sound(SND.wind, nil, 0, true)
	wind.PlaybackSpeed = 0.75
	wind:Play()
	table.insert(t.trash, wind)
	-- golden rings along the route, at different heights
	local rings = {}
	for i, f in ipairs(RING_FRACS) do
		local d = total * f
		local center = posAt(cv, d) + V(0, RING_HEIGHTS[i], 0)
		local m, core, sp = makeRing(center, dirAt(cv, d))
		table.insert(t.trash, m)
		rings[i] = { pos = center, d = d, h = RING_HEIGHTS[i], model = m, core = core, sp = sp }
	end
	-- seagulls that keep you company up there
	local gullFolder = Instance.new("Folder")
	gullFolder.Name = "Seagulls"
	gullFolder.Parent = workspace
	table.insert(t.trash, gullFolder)
	local gulls = {}
	for i = 1, 5 do
		gulls[i] = makeGull(gullFolder)
	end

	local ui = makeUI()
	t.ui = ui
	active = t
	scenicLight(true)
	hum.JumpPower, hum.JumpHeight, hum.WalkSpeed = 0, 0, 0
	hum.Sit = true
	-- start a little zoomed out, so you see the canopy above you and the sea below
	local oldMin = player.CameraMinZoomDistance
	player.CameraMinZoomDistance = math.max(oldMin, 30)
	task.delay(0.3, function()
		player.CameraMinZoomDistance = oldMin
	end)

	local function say(text, secs)
		ui.cap.Text = CAPTAIN .. text
		ui.cap.TextTransparency = 0
		ui.cap.BackgroundTransparency = 0.25
		t.capUntil = os.clock() + (secs or 8)
	end
	local CAM_NAMES = { "🎥 Free look (C)", "🌀 Orbit view (C)", "🚤 From the boat (C)" }
	local function setCam(n)
		t.camMode = (n - 1) % #CAM_NAMES + 1
		ui.cam.Text = CAM_NAMES[t.camMode]
		local cam = workspace.CurrentCamera
		if t.camMode == 1 then
			cam.CameraType = Enum.CameraType.Custom
			cam.CameraSubject = hum
		else
			cam.CameraType = Enum.CameraType.Scriptable
		end
	end
	local function setHidden(h)
		t.hidden = h
		ui.hud.Visible = not h
		ui.hide.Text = h and "👁 Show HUD (H)" or "🙈 Hide HUD (H)"
		ui.hide.BackgroundTransparency = h and 0.6 or 0.1
	end
	local holdUp, holdDown, stickY = false, false, 0
	local function hold(btn, setter)
		table.insert(t.conns, btn.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				setter(true)
			end
		end))
		table.insert(t.conns, btn.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				setter(false)
			end
		end))
	end
	hold(ui.up, function(v)
		holdUp = v
	end)
	hold(ui.down, function(v)
		holdDown = v
	end)
	table.insert(t.conns, ui.cam.Activated:Connect(function()
		setCam(t.camMode + 1)
	end))
	table.insert(t.conns, ui.hide.Activated:Connect(function()
		setHidden(not t.hidden)
	end))
	table.insert(t.conns, ui.leave.Activated:Connect(function()
		stop(false)
	end))
	table.insert(t.conns, UIS.InputBegan:Connect(function(input, gp)
		local k = input.KeyCode
		if k == Enum.KeyCode.ButtonB or (k == Enum.KeyCode.B and not gp) then
			stop(false)
		elseif k == Enum.KeyCode.ButtonY or (k == Enum.KeyCode.C and not gp) then
			setCam(t.camMode + 1)
		elseif k == Enum.KeyCode.ButtonX or (k == Enum.KeyCode.H and not gp) then
			setHidden(not t.hidden)
		elseif k == Enum.KeyCode.ButtonR2 or (k == Enum.KeyCode.F and not gp) then
			t.wantDip = true
		end
	end))
	table.insert(t.conns, ui.dip.Activated:Connect(function()
		t.wantDip = true
	end))
	table.insert(t.conns, UIS.InputChanged:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Thumbstick1 then
			stickY = input.Position.Y
		end
	end))
	table.insert(t.conns, player:GetAttributeChangedSignal("Zone"):Connect(function()
		stop(false)
	end))
	table.insert(t.conns, hum.Died:Connect(function()
		stop(false)
	end))

	local nextLine = 1
	RunService:BindToRenderStep("ParasailRide", Enum.RenderPriority.Camera.Value - 1, function(dt)
		if active ~= t then
			return
		end
		if not (hrp.Parent and hum.Parent and harness.Parent) then
			stop(false)
			return
		end
		dt = math.min(dt, 0.1)
		local now = os.clock()
		local tt = now - t.t0
		local remaining = total - t.s
		-- the boat: wait a moment, speed up, slow down for the landing
		local want = tt < 2.5 and 0 or BOAT_SPEED
		if remaining < 240 then
			want = math.max(6, BOAT_SPEED * remaining / 240)
		end
		if remaining <= 0 then
			want = 0
		end
		-- 💦 SPLASH DIP: the captain slows down, you sink until your feet and face splash into the sea, then up again
		local dipK = 0
		if t.wantDip then
			t.wantDip = false
			if t.dip then
				-- already dipping
			elseif remaining < 260 or t.L < 30 or tt < 6 then
				say("Not now — wait until we're properly flying! 😄", 3)
			elseif now - (t.lastDip or -99) < 10 then
				say("One more dip in a few seconds — catch your breath! 😄", 3)
			else
				t.dip = { t0 = now, splashed = false }
				say("Hold on… DIP TIME! 💦", 4)
			end
		end
		if t.dip then
			local e = now - t.dip.t0
			if e < 2.2 then
				dipK = (1 - math.cos(e / 2.2 * math.pi)) / 2
			elseif e < 3.2 then
				dipK = 1
			elseif e < 6 then
				dipK = (1 + math.cos((e - 3.2) / 2.8 * math.pi)) / 2
			else
				t.dip = nil
				t.lastDip = now
			end
			want *= 1 - 0.55 * dipK
		end
		t.speed += (want - t.speed) * math.min(1, dt * 0.9)
		t.s = math.min(total, t.s + t.speed * dt)
		-- the rope: lift-off, then you choose the height, then the crew reels you in
		local up = holdUp or UIS:IsKeyDown(Enum.KeyCode.W) or UIS:IsKeyDown(Enum.KeyCode.Up) or UIS:IsKeyDown(Enum.KeyCode.E)
			or padDown(Enum.KeyCode.ButtonR1, Enum.KeyCode.DPadUp) or stickY > 0.5
		local down = holdDown or UIS:IsKeyDown(Enum.KeyCode.S) or UIS:IsKeyDown(Enum.KeyCode.Down) or UIS:IsKeyDown(Enum.KeyCode.Q)
			or padDown(Enum.KeyCode.ButtonL1, Enum.KeyCode.DPadDown) or stickY < -0.5
		local landing = remaining < 240
		if not landing and t.s > 40 then
			if up then
				t.target = math.min(ROPE_MAX, t.target + 45 * dt)
			elseif down then
				t.target = math.max(ROPE_MIN, t.target - 45 * dt)
			end
		end
		local ropeWant = landing and 0 or (t.speed > 3 and t.target or 0)
		local rate = landing and 24 or (t.s > 40 and 50 or 16)
		t.L += math.clamp(ropeWant - t.L, -rate * dt, rate * dt)
		-- place the boat on the sea, gently bouncing over the waves
		local bp = posAt(cv, t.s)
		local bd = dirAt(cv, t.s)
		local bob = CFrame.new(0, math.sin(tt * 2.2) * 0.15, 0) * CFrame.Angles(math.sin(tt * 1.7) * 0.02 + math.min(t.speed, 30) * 0.002, 0, math.sin(tt * 1.3) * 0.02)
		boat:PivotTo(CFrame.lookAt(bp, bp + bd) * bob)
		local rate2 = math.abs(t.speed)
		for _, e in ipairs(wakes) do
			e.Rate = e.Name == "Wake" and (rate2 > 3 and rate2 * 1.2 or 0) or 0
		end
		if engine then
			engine.PlaybackSpeed = 0.8 + rate2 / 60
		end
		-- you, hanging under the canopy: swaying a little in the wind
		local k = math.clamp(t.L / 150, 0, 1.3)
		local right = bd:Cross(V(0, 1, 0))
		local fp = flyerPos(cv, t.s, t.L) + right * math.sin(tt * 0.7) * 2.5 * k + V(0, math.sin(tt * 0.9) * 1.2 * k, 0)
		local look = flat(bp - fp, bd)
		if dipK > 0 then
			-- down to the water: the HumanoidRootPart a little under the surface, so feet AND face get wet
			fp = fp:Lerp(V(fp.X, cv.wy - 0.6, fp.Z), dipK)
			if dipK > 0.97 and t.dip and not t.dip.splashed then
				t.dip.splashed = true
				seaSplash(V(fp.X, cv.wy, fp.Z), 1.3)
				ui.flash.BackgroundTransparency = 0.25
				TweenService:Create(ui.flash, TweenInfo.new(0.9), { BackgroundTransparency = 1 }):Play()
				t.dips = (t.dips or 0) + 1
				ui.hint.Text = t.dips == 1 and "💦 SPLASH! Your feet AND your face are wet!" or "💦 SPLASH #" .. t.dips .. "!"
				ui.hint.TextColor3 = C(140, 220, 255)
				t.hintUntil = now + 2.5
			end
			if t.dip and t.dip.splashed and dipK > 0.9 and math.random() < dt * 8 then
				seaSplash(V(fp.X, cv.wy, fp.Z) - look * 2, 0.4) -- spray while you're skimming
			end
		end
		local riderCf = CFrame.lookAt(fp, fp + look) * CFrame.Angles(math.rad(-6) * k, 0, math.sin(tt * 0.8) * 0.05 * k)
		hrp.CFrame = riderCf
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		if not hum.Sit then
			hum.Sit = true
		end
		local height = math.max(0, fp.Y - cv.wy)
		wind.Volume = 0.05 + math.clamp(t.L / ROPE_MAX, 0, 1) * 0.4
		-- golden rings
		local nextRing = nil
		for i, r in ipairs(rings) do
			if not r.done then
				if (fp - r.pos).Magnitude < RING_R + 2.5 then
					r.done = true
					t.got += 1
					ui.rings.Text = "🟡 " .. t.got .. " / 8 golden rings"
					r.sp.Rate = 0
					r.sp:Emit(60)
					local ping = sound(SND.ring, nil, 0.7)
					ping.PlaybackSpeed = 1 + t.got * 0.06
					ping:Play()
					task.delay(2, function()
						ping:Destroy()
					end)
					for _, p in ipairs(r.model:GetChildren()) do
						if p:IsA("BasePart") and p ~= r.core then
							TweenService:Create(p, TweenInfo.new(0.6), { Transparency = 1, Size = p.Size * 1.6 }):Play()
						end
					end
					ui.hint.Text = i == #rings and t.got == #rings and "🌟 ALL 8 RINGS! Amazing!" or "✨ Got it!"
					ui.hint.TextColor3 = C(255, 225, 110)
					t.hintUntil = now + 1.5
				elseif (t.s - (t.L * 0.6 + 6)) > r.d + 20 then
					r.done = true -- flew past it
					r.sp.Rate = 0
					for _, p in ipairs(r.model:GetChildren()) do
						if p:IsA("BasePart") and p ~= r.core then
							TweenService:Create(p, TweenInfo.new(1), { Transparency = 1 }):Play()
						end
					end
				elseif not nextRing then
					nextRing = r
				end
			end
		end
		if now > (t.hintUntil or 0) then
			local ahead = nextRing and nextRing.d - (t.s - (t.L * 0.6 + 6))
			if nextRing and ahead < 420 and not landing then
				local dh = nextRing.h - (height - 0)
				if math.abs(dh) < 10 then
					ui.hint.Text = "✅ Perfect height — keep it there!"
					ui.hint.TextColor3 = C(150, 255, 150)
				elseif dh > 0 then
					ui.hint.Text = "⬆ Next ring is HIGHER — let the rope out!"
					ui.hint.TextColor3 = C(255, 255, 255)
				else
					ui.hint.Text = "⬇ Next ring is LOWER — reel in!"
					ui.hint.TextColor3 = C(255, 255, 255)
				end
			else
				ui.hint.Text = ""
			end
		end
		ui.alt.Text = "⬆ " .. math.floor(height * STUD_M + 0.5) .. " m"
		ui.fill.Size = UDim2.fromScale(t.s / total, 1)
		-- the captain's commentary
		local line = SCRIPT[nextLine]
		if line and t.s / total >= line[1] and (nextLine > 1 or tt > 2) then
			say(line[2], 9)
			nextLine += 1
		end
		if t.capUntil and now > t.capUntil and ui.cap.TextTransparency == 0 then
			TweenService:Create(ui.cap, TweenInfo.new(0.6), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		end
		-- seagulls circle around you once you are up high
		for i, g in ipairs(gulls) do
			local a = tt * (0.35 + i * 0.06) + i * 1.3
			local r = 16 + i * 5
			local gp = fp + V(math.cos(a) * r, 4 + math.sin(tt * 0.6 + i) * 3, math.sin(a) * r)
			if t.L < 40 then
				gp += V(0, 400, 0) -- not yet: they live up high
			end
			poseGull(g, gp, V(-math.sin(a), 0, math.cos(a)), tt + i)
		end
		-- camera angles
		local cam = workspace.CurrentCamera
		if t.camMode == 2 then
			t.orbit += dt * 0.16
			local cp = fp + V(math.cos(t.orbit) * 46, 9 + math.sin(t.orbit * 0.5) * 7, math.sin(t.orbit) * 46)
			cam.CFrame = CFrame.lookAt(cp, fp + V(0, 5, 0))
		elseif t.camMode == 3 then
			local cp = bp + V(0, 6.5, 0) - bd * 2
			cam.CFrame = CFrame.lookAt(cp, fp + V(0, 6, 0))
		end
		-- landed back on the boat at the end of the route
		if remaining <= 0.5 and t.L < 2 then
			stop(true)
		end
	end)
end

------------------------------------------------------------------
-- the beach comes alive: show parasails, jet skiers, dolphins (only animated while you are in Dubai)
------------------------------------------------------------------
local function showLoop()
	local kit = RS:WaitForChild("WaterSportsKit", 300)
	if not kit then
		return
	end
	local curves, rigs, skis, pods = nil, nil, nil, nil
	local function setup()
		local world = workspace:FindFirstChild("World")
		local zf = world and world:FindFirstChild("dubai")
		local wsf = zf and zf:FindFirstChild("WaterSports")
		if not wsf then
			return false
		end
		curves = {}
		for _, name in ipairs({ "RidePath", "NorthLoop" }) do
			local f = kit:FindFirstChild(name)
			curves[name] = f and seaCurve(f, true)
		end
		rigs, skis = {}, {}
		for _, m in ipairs(wsf:GetChildren()) do
			if m.Name == "ParasailShow" and m:FindFirstChild("Boat") and m:FindFirstChild("Flyer") then
				table.insert(rigs, { boat = m.Boat, flyer = m.Flyer, loop = m:GetAttribute("Loop"), phase = m:GetAttribute("Phase") or 0, L = m:GetAttribute("Rope") or 150 })
			elseif m.Name == "JetSkiShow" then
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("ParticleEmitter") then
						d.Rate = d.Name == "Wake" and 30 or 18
					end
				end
				table.insert(skis, { model = m, c = m:GetAttribute("Center"), r = m:GetAttribute("Radius") or 40, speed = m:GetAttribute("Speed") or 20, phase = m:GetAttribute("Phase") or 0 })
			end
		end
		pods = {}
		local podF = kit:FindFirstChild("DolphinPods")
		local wy = curves.RidePath and curves.RidePath.wy or 0
		local dfolder = Instance.new("Folder")
		dfolder.Name = "Dolphins"
		dfolder.Parent = workspace
		for _, c in ipairs(podF and readPath(podF) or {}) do
			local pod = { c = V(c.X, wy, c.Z), list = {} }
			for k = 1, 4 do
				pod.list[k] = makeDolphin(dfolder)
			end
			table.insert(pods, pod)
		end
		return true
	end

	local hiddenSouth = false
	RunService.RenderStepped:Connect(function()
		if player:GetAttribute("Zone") ~= "dubai" then
			return
		end
		if not curves then
			if not setup() then
				return
			end
		end
		local now = os.clock()
		-- parasails flying over the sea
		for _, r in ipairs(rigs) do
			local cv = curves[r.loop]
			if cv then
				if r.loop == "RidePath" and active then
					-- your own ride uses this route: park the show boat out of the way until you land
					if not hiddenSouth then
						r.boat:PivotTo(CFrame.new(0, -500, 0))
						r.flyer:PivotTo(CFrame.new(0, -500, 0))
					end
				else
					local s = now * SHOW_SPEED + r.phase * cv.total
					local bp, bd = posAt(cv, s), dirAt(cv, s)
					r.boat:PivotTo(CFrame.lookAt(bp, bp + bd) * CFrame.new(0, math.sin(now * 2 + r.phase * 9) * 0.15, 0))
					local right = bd:Cross(V(0, 1, 0))
					local fp = posAt(cv, s - (r.L * 0.6 + 6)) + V(0, r.L * 0.8 + 3, 0) + right * math.sin(now * 0.7 + r.phase * 5) * 3
					local look = flat(bp - fp, bd)
					r.flyer:PivotTo(CFrame.lookAt(fp, fp + look) * CFrame.Angles(math.rad(-6), 0, math.sin(now * 0.8) * 0.05) * CFrame.new(0, 4.4, 0))
				end
			end
		end
		hiddenSouth = active ~= nil
		-- jet skiers carving figure-eights
		local wy = curves.RidePath and curves.RidePath.wy
		for _, j in ipairs(skis) do
			if j.c then
				local function at(a)
					return V(j.c.X + j.r * math.sin(a), wy or j.c.Y, j.c.Z + j.r * 1.2 * math.sin(a) * math.cos(a))
				end
				local a = j.phase + now * j.speed / j.r
				local p, p2, p3 = at(a), at(a + 0.04), at(a + 0.08)
				local d1, d2 = flat(p2 - p, V(1, 0, 0)), flat(p3 - p2, V(1, 0, 0))
				local lean = math.clamp(d1:Cross(d2).Y * 18, -0.45, 0.45)
				j.model:PivotTo(CFrame.lookAt(p, p + d1) * CFrame.new(0, math.sin(now * 5 + j.phase) * 0.12, 0) * CFrame.Angles(0, 0, lean))
			end
		end
		-- dolphins: swimming in circles, jumping clear of the water every few seconds
		for pi, pod in ipairs(pods) do
			for k, dph in ipairs(pod.list) do
				local a = now * 0.32 + k * 0.55 + pi * 2
				local r = 22 + k * 3
				local base = pod.c + V(math.cos(a) * r, 0, math.sin(a) * r)
				local fwd = V(-math.sin(a), 0, math.cos(a))
				local u = ((now + k * 0.7 + pi * 1.9) % 5.5) / 5.5
				local y, pitch
				if u < 0.32 then
					local v = u / 0.32
					y = math.sin(v * math.pi) * 8 - 1.5
					pitch = math.cos(v * math.pi) * 0.9
				else
					y = -3.5
					pitch = 0
				end
				local cf = CFrame.lookAt(base, base + fwd) * CFrame.new(0, y, 0) * CFrame.Angles(pitch, 0, 0)
				dph.model:PivotTo(cf)
				local isUp = y > 0
				if isUp ~= dph.wasUp then
					dph.wasUp = isUp
					dph.splash.CFrame = CFrame.new(base + V(0, 0.3, 0))
					dph.pe:Emit(14)
				end
			end
		end
	end)
end

function WS.init(screenGui, actionRemote)
	gui = screenGui
	Action = actionRemote
	task.spawn(showLoop)
	player.CharacterRemoving:Connect(function()
		if active then
			stop(false)
		end
	end)
end

return WS
