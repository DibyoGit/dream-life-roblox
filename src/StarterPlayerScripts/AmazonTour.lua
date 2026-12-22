--!nocheck
-- AmazonTour (ModuleScript)
-- A wildlife-documentary boat trip down the Amazon:
--   • a boat (only on your screen) carries you along the river, slowing down at every animal
--   • cinema bars + title card, the guide narrates, "LOOK LEFT / RIGHT" tells you where to look
--   • thrilling moments: a caiman lunges, the anaconda rears up, the jaguar ROARS, a tropical storm, a sunset
-- It also brings the jungle animals to life (flying macaws, jumping dolphins, swimming anaconda, otters...).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local V = Vector3.new
local C = Color3.fromRGB
local M = Enum.Material

local Tour = {}
local gui, Action
local active = nil
local animals = {} -- animated wildlife (filled by the life loop)
local huntBusy = false -- a caiman / anaconda is chasing a swimmer
local stormOn, storm = false, nil -- inside the storm stretch of the river

local BASE_SPEED = 9 -- studs per second
local SLOW_SPEED = 4
-- boat speed the player can choose (⏸ stop, slow ... fast)
local SPEEDS = { 0, 0.5, 1, 1.5, 2, 3 }
local SPEED_NAMES = { "⏸ Stopped", "🐢 0.5x", "▶ 1x", "⏩ 1.5x", "⏩ 2x", "🚀 3x" }

local SND = {
	engine = "rbxassetid://9039691282",
	roar = "rbxassetid://9120031442",
	rain = "rbxassetid://78612209314364",
	thunder = "rbxassetid://88290426489497",
	splash = "rbxasset://sounds/impact_water.mp3",
}

local function sound(id, parent, vol, looped)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol or 0.6
	s.Looped = looped or false
	s.RollOffMinDistance = 30
	s.RollOffMaxDistance = 400
	s.Parent = parent
	return s
end
-- a one-shot sound at a position in the world
local function soundAt(id, pos, vol)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = true, false, false, false, 1
	p.Size = V(1, 1, 1)
	p.CFrame = CFrame.new(pos)
	p.Parent = workspace
	local s = sound(id, p, vol)
	s:Play()
	task.delay(8, function()
		p:Destroy()
	end)
	return s
end

------------------------------------------------------------------
-- camera shake (for scary moments)
------------------------------------------------------------------
local shakeAmp, shakeUntil = 0, 0
RunService:BindToRenderStep("JungleShake", Enum.RenderPriority.Camera.Value + 1, function()
	local now = os.clock()
	if now < shakeUntil then
		local cam = workspace.CurrentCamera
		local k = shakeAmp * (shakeUntil - now)
		cam.CFrame = cam.CFrame * CFrame.Angles((math.random() - 0.5) * 0.03 * k, (math.random() - 0.5) * 0.03 * k, 0)
	end
end)
local function shake(amp, dur)
	shakeAmp = amp / dur
	shakeUntil = os.clock() + dur
end

------------------------------------------------------------------
-- smooth path (Catmull-Rom through the river points)
------------------------------------------------------------------
local function catmull(p0, p1, p2, p3, t)
	local t2, t3 = t * t, t * t * t
	return 0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (3 * p1 - p0 - 3 * p2 + p3) * t3)
end
local function buildCurve(pts)
	local out = {}
	local n = #pts
	for i = 1, n - 1 do
		local p0, p1, p2, p3 = pts[math.max(1, i - 1)], pts[i], pts[i + 1], pts[math.min(n, i + 2)]
		local steps = math.max(4, math.floor((p2 - p1).Magnitude / 3))
		for k = 0, steps - 1 do
			table.insert(out, catmull(p0, p1, p2, p3, k / steps))
		end
	end
	table.insert(out, pts[n])
	local dist = { 0 }
	for i = 2, #out do
		dist[i] = dist[i - 1] + (out[i] - out[i - 1]).Magnitude
	end
	return out, dist
end
local function sampleAt(curve, dist, d, i)
	i = i or 1
	while i < #curve - 1 and dist[i + 1] < d do
		i += 1
	end
	local seg = dist[i + 1] - dist[i]
	local t = seg > 0 and math.clamp((d - dist[i]) / seg, 0, 1) or 0
	local pos = curve[i]:Lerp(curve[i + 1], t)
	local ahead = curve[math.min(#curve, i + 3)]
	local dir = ahead - pos
	dir = V(dir.X, 0, dir.Z)
	if dir.Magnitude < 0.01 then
		dir = V(0, 0, -1)
	end
	return pos, dir.Unit, i
end

------------------------------------------------------------------
-- the tour boat (built locally)
------------------------------------------------------------------
local function part(parent, size, cf, color, mat, shape)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end
local function makeBoat()
	local m = Instance.new("Model")
	m.Name = "AmazonTourBoat"
	local hullC, wood, roof = C(40, 85, 60), C(150, 112, 72), C(250, 200, 60)
	local hull = part(m, V(5.4, 1.8, 15), CFrame.new(0, 0.5, 1), hullC, M.Wood)
	local bow = Instance.new("WedgePart")
	bow.Anchored, bow.CanCollide, bow.CanQuery, bow.CanTouch = true, false, false, false
	bow.Size = V(5.4, 1.8, 4)
	bow.CFrame = CFrame.new(0, 0.5, -8.5) * CFrame.Angles(0, 0, math.pi) -- flat deck on top, hull slopes up to the bow
	bow.Color = hullC
	bow.Material = M.Wood
	bow.Parent = m
	part(m, V(5.5, 0.35, 15.2), CFrame.new(0, 1.45, 1), C(240, 240, 230), M.SmoothPlastic)
	part(m, V(4.6, 0.3, 14), CFrame.new(0, 1.3, 1.4), wood, M.WoodPlanks)
	for _, zz in ipairs({ -3, 2, 6 }) do
		part(m, V(4.4, 0.4, 1.4), CFrame.new(0, 2.3, zz), C(120, 85, 50), M.Wood)
		part(m, V(4.4, 1.2, 0.3), CFrame.new(0, 2.9, zz + 0.75), C(120, 85, 50), M.Wood)
	end
	for _, sx in ipairs({ -2.5, 2.5 }) do
		for _, zz in ipairs({ -5, 7.5 }) do
			part(m, V(0.25, 5.2, 0.25), CFrame.new(sx, 4, zz), C(90, 90, 90), M.Metal)
		end
	end
	part(m, V(5.8, 0.3, 14), CFrame.new(0, 6.7, 1.3), roof, M.Fabric)
	part(m, V(5.9, 0.5, 14.1), CFrame.new(0, 6.4, 1.3), C(40, 85, 60), M.Fabric)
	part(m, V(1.4, 2.4, 1.4), CFrame.new(0, 2, 9.2), C(30, 30, 32), M.Metal)
	part(m, V(0.5, 2.6, 0.5), CFrame.new(0, -0.2, 9.4), C(60, 60, 62), M.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, V(0.3, 1.4, 1.4), CFrame.new(sx * 2.85, 1.9, -2), C(250, 110, 30), M.SmoothPlastic, Enum.PartType.Cylinder)
	end
	-- the guide sitting at the front
	part(m, V(1.6, 1.8, 1), CFrame.new(0, 3.4, -5.2), C(110, 130, 70), M.Fabric)
	part(m, V(1.1, 1.1, 1.1), CFrame.new(0, 4.85, -5.2), C(198, 134, 66), M.SmoothPlastic)
	part(m, V(0.2, 2.6, 2.6), CFrame.new(0, 5.45, -5.2) * CFrame.Angles(0, 0, math.rad(90)), C(150, 130, 90), M.Fabric, Enum.PartType.Cylinder)
	-- foam wake + bow spray
	local wake = part(m, V(4, 0.2, 2), CFrame.new(0, 0, 10), C(255, 255, 255), M.SmoothPlastic)
	wake.Transparency = 1
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(C(235, 240, 230))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(1.5, 2.5)
	pe.Rate = 18
	pe.Speed = NumberRange.new(0.5, 1.5)
	pe.EmissionDirection = Enum.NormalId.Back
	pe.Parent = wake
	local engine = sound(SND.engine, hull, 0.06, true)
	engine.PlaybackSpeed = 0.9
	engine:Play()
	m.WorldPivot = CFrame.new()
	return m
end

------------------------------------------------------------------
-- tour UI: cinema bars, title card, guide captions, "look left/right", leave button
------------------------------------------------------------------
local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextColor3 = C(255, 255, 255)
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end
local function makeUI()
	local holder = Instance.new("Frame")
	holder.Name = "AmazonTourUI"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Parent = gui
	local bars = {}
	for i, y in ipairs({ 0, 1 }) do
		local b = Instance.new("Frame")
		b.AnchorPoint = Vector2.new(0, y)
		b.Position = UDim2.fromScale(0, y)
		b.Size = UDim2.fromScale(1, 0)
		b.BackgroundColor3 = C(0, 0, 0)
		b.BorderSizePixel = 0
		b.ZIndex = 5
		b.Parent = holder
		bars[i] = b
		TweenService:Create(b, TweenInfo.new(1.2, Enum.EasingStyle.Sine), { Size = UDim2.fromScale(1, 0.085) }):Play()
	end
	local title = label(holder, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.new(0.9, 0, 0, 90),
		Text = "AMAZON", TextSize = 84, Font = Enum.Font.Garamond, TextTransparency = 1, TextStrokeTransparency = 1, ZIndex = 6,
	})
	local sub = label(holder, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.53), Size = UDim2.new(0.9, 0, 0, 40),
		Text = "R I V E R   O F   G I A N T S\nA DreamLife wildlife expedition", TextSize = 24, Font = Enum.Font.Garamond,
		TextTransparency = 1, TextStrokeTransparency = 1, ZIndex = 6,
	})
	task.spawn(function()
		task.wait(1)
		for _, l in ipairs({ title, sub }) do
			TweenService:Create(l, TweenInfo.new(1.5), { TextTransparency = 0, TextStrokeTransparency = 0.6 }):Play()
		end
		task.wait(5)
		for _, l in ipairs({ title, sub }) do
			TweenService:Create(l, TweenInfo.new(1.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
	local cap = label(holder, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.915, -90), Size = UDim2.new(0.62, 0, 0, 74),
		BackgroundColor3 = C(15, 30, 18), BackgroundTransparency = 1, TextColor3 = C(255, 245, 210), TextSize = 22,
		TextWrapped = true, Text = "", TextTransparency = 1, ZIndex = 6,
	})
	local c1 = Instance.new("UICorner")
	c1.CornerRadius = UDim.new(0, 14)
	c1.Parent = cap
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = cap
	local look = label(holder, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.new(0.6, 0, 0, 70),
		TextSize = 54, Text = "", TextTransparency = 1, TextStrokeTransparency = 1, TextColor3 = C(255, 230, 90), ZIndex = 6,
	})
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0.085, 8)
	bar.Size = UDim2.new(0.3, 0, 0, 6)
	bar.BackgroundColor3 = C(30, 30, 30)
	bar.BackgroundTransparency = 0.3
	bar.ZIndex = 6
	bar.Parent = holder
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = C(120, 220, 90)
	fill.ZIndex = 6
	fill.Parent = bar
	for _, f in ipairs({ bar, fill }) do
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = f
	end
	local leave = Instance.new("TextButton")
	leave.AnchorPoint = Vector2.new(1, 1)
	leave.Position = UDim2.new(1, -24, 0.915, -10)
	leave.Size = UDim2.fromOffset(170, 46)
	leave.BackgroundColor3 = C(170, 50, 40)
	leave.TextColor3 = C(255, 255, 255)
	leave.Font = Enum.Font.FredokaOne
	leave.TextSize = 20
	leave.Text = "✖ Leave tour (B)"
	leave.ZIndex = 7
	leave.Parent = holder
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0, 14)
	c2.Parent = leave
	-- speed controls:  [🐢 slower]  1x  [faster 🐇]
	local function btn(text, x)
		local b = Instance.new("TextButton")
		b.AnchorPoint = Vector2.new(1, 1)
		b.Position = UDim2.new(1, x, 0.915, -10)
		b.Size = UDim2.fromOffset(54, 46)
		b.BackgroundColor3 = C(40, 90, 50)
		b.TextColor3 = C(255, 255, 255)
		b.Font = Enum.Font.FredokaOne
		b.TextSize = 24
		b.Text = text
		b.ZIndex = 7
		b.Parent = holder
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 12)
		c.Parent = b
		return b
	end
	local faster = btn("🐇", -204)
	local speedLbl = label(holder, {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -262, 0.915, -10), Size = UDim2.fromOffset(120, 46),
		Text = "▶ 1x", TextSize = 22, TextStrokeTransparency = 0.4, ZIndex = 7,
	})
	local slower = btn("🐢", -386)
	label(holder, {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -262, 0.915, -58), Size = UDim2.fromOffset(240, 20),
		Text = "Boat speed  (Q slower • R faster)", TextSize = 15, TextStrokeTransparency = 0.4, ZIndex = 7,
	})
	return holder, cap, fill, leave, look, bars, slower, faster, speedLbl
end

------------------------------------------------------------------
-- thrilling moments
------------------------------------------------------------------
local function nearestAnimal(event, pos)
	local best, bd = nil, math.huge
	for _, a in ipairs(animals) do
		if a.event == event and a.model.Parent then
			local d = ((a.lastCf or a.base).Position - pos).Magnitude
			if d < bd then
				best, bd = a, d
			end
		end
	end
	return best
end
local function faceToward(from, to)
	local d = V(to.X - from.X, 0, to.Z - from.Z)
	if d.Magnitude < 0.01 then
		d = V(0, 0, -1)
	end
	return CFrame.lookAt(from, from + d.Unit)
end

local saved = nil -- lighting before storm / sunset
local function saveLighting()
	if saved then
		return
	end
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	saved = {
		clock = Lighting.ClockTime, bright = Lighting.Brightness,
		atmo = atmo and { atmo.Density, atmo.Color, atmo.Haze } or nil,
		cc = cc and { cc.Brightness, cc.Saturation, cc.TintColor } or nil,
	}
end
local function restoreLighting()
	if not saved then
		return
	end
	local s = saved
	saved = nil
	local ti = TweenInfo.new(2)
	TweenService:Create(Lighting, ti, { ClockTime = s.clock, Brightness = s.bright }):Play()
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo and s.atmo then
		TweenService:Create(atmo, ti, { Density = s.atmo[1], Color = s.atmo[2], Haze = s.atmo[3] }):Play()
	end
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc and s.cc then
		TweenService:Create(cc, ti, { Brightness = s.cc[1], Saturation = s.cc[2], TintColor = s.cc[3] }):Play()
	end
end

local EVENTS = {}
EVENTS.caiman = function(t, boatPos)
	local a = nearestAnimal("caiman", boatPos)
	if not a then
		return
	end
	task.delay(1.2, function()
		local start = os.clock()
		local p0 = (a.lastCf or a.base).Position
		local cf0 = faceToward(p0, boatPos)
		a.overrideUntil = start + 3.2
		a.override = function(now)
			local k = now - start
			local fwd, up, pitch
			if k < 0.45 then
				local u = k / 0.45
				fwd, up, pitch = u * 6, math.sin(u * math.pi * 0.5) * 1.6, u * 0.35
			else
				local u = math.clamp((k - 0.45) / 2.4, 0, 1)
				fwd, up, pitch = 6 * (1 - u), 1.6 * (1 - u) - math.sin(u * math.pi) * 0.6, 0.35 * (1 - u)
			end
			return cf0 * CFrame.new(0, up, -fwd) * CFrame.Angles(pitch, 0, 0)
		end
		soundAt(SND.splash, p0, 1)
		task.delay(0.35, function()
			soundAt(SND.splash, p0 + (boatPos - p0).Unit * 6, 1)
		end)
		shake(0.8, 0.7)
		if active then
			active.flash("😱 SNAP! The caiman lunged at the boat!")
		end
	end)
end
EVENTS.anaconda = function(t, boatPos)
	local a = nearestAnimal("anaconda", boatPos)
	if not a then
		return
	end
	task.delay(1.5, function()
		local start = os.clock()
		local cfA = a.lastCf or a.base
		local cfB = faceToward(cfA.Position, boatPos)
		a.overrideUntil = start + 30 -- stays where it sank until the boat is long gone
		a.override = function(now)
			local k = now - start
			local u = k < 1 and k or (k < 3.6 and 1 or math.max(0, 1 - (k - 3.6) / 1.4))
			local e = math.sin(math.clamp(u, 0, 1) * math.pi * 0.5)
			return cfA:Lerp(cfB, e) * CFrame.new(0, e * 2.2, 0) * CFrame.Angles(e * 0.32, 0, 0)
		end
		soundAt(SND.splash, cfA.Position, 1)
		shake(1, 0.9)
		if active then
			active.flash("🐍 WHOA!! The anaconda rose out of the water right next to us!")
		end
	end)
end
EVENTS.jaguar = function(t, boatPos)
	local a = nearestAnimal("jaguar", boatPos)
	if not a then
		return
	end
	task.delay(1.6, function()
		local start = os.clock()
		local cfA = a.lastCf or a.base
		local cfB = faceToward(cfA.Position, boatPos)
		a.overrideUntil = start + 30
		a.override = function(now)
			local k = now - start
			local e = math.clamp(k / 0.8, 0, 1)
			local head = (k > 0.8 and k < 3) and math.sin((k - 0.8) * 9) * 0.02 or 0
			return cfA:Lerp(cfB, e) * CFrame.Angles(-0.12 * e + head, 0, 0)
		end
		task.delay(0.6, function()
			soundAt(SND.roar, cfA.Position, 1)
			shake(0.6, 1.4)
			if active then
				active.flash("🐆 ROOOAR!! The jaguar is telling us this is HIS river!")
			end
		end)
	end)
end
EVENTS.storm = function()
	-- the storm stretch does the rain / dark / lightning; on the boat, a bolt strikes right next to you
	if storm then
		storm.strikeNow = true
	end
end

EVENTS.sunset = function()
	-- wait until we're out of the storm (and its lighting has faded back)
	local t0 = os.clock()
	while stormOn and os.clock() - t0 < 30 do
		task.wait(0.25)
	end
	if not active then
		return
	end
	saveLighting()
	local ti = TweenInfo.new(10, Enum.EasingStyle.Sine)
	TweenService:Create(Lighting, ti, { ClockTime = 17.75 }):Play()
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		TweenService:Create(atmo, ti, { Color = C(240, 190, 140), Density = 0.4 }):Play()
	end
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc then
		TweenService:Create(cc, ti, { TintColor = C(255, 225, 195), Saturation = 0.25 }):Play()
	end
end

------------------------------------------------------------------
-- start / stop the tour
------------------------------------------------------------------
local function stop(finished)
	local t = active
	if not t then
		return
	end
	active = nil
	RunService:UnbindFromRenderStep("AmazonTour")
	for _, c in ipairs(t.conns) do
		c:Disconnect()
	end
	if t.boat then
		t.boat:Destroy()
	end
	if t.rain then
		t.rain:Destroy()
	end
	if t.ui then
		for _, b in ipairs(t.bars or {}) do
			TweenService:Create(b, TweenInfo.new(0.8), { Size = UDim2.fromScale(1, 0) }):Play()
		end
		local ui = t.ui
		task.delay(0.9, function()
			ui:Destroy()
		end)
	end
	restoreLighting()
	local hum = t.hum
	if hum and hum.Parent then
		hum.JumpPower, hum.JumpHeight, hum.WalkSpeed = t.jp, t.jh, t.ws
		hum.Sit = false
	end
	if t.hrp and t.hrp.Parent then
		t.hrp.AssemblyLinearVelocity = Vector3.zero
	end
	Action:FireServer("amazonDone", finished == true)
end

function Tour.lightingBusy()
	return saved ~= nil
end

function Tour.start(info)
	if active then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and hrp and info and info.path and #info.path >= 2) then
		Action:FireServer("amazonDone", false) -- tell the server, so you are never stuck "on tour"
		return
	end
	-- find the real water surface and sail exactly on it
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	params.IgnoreWater = false
	local probe = info.path[math.min(3, #info.path)]
	local hit = workspace:Raycast(probe + V(0, 30, 0), V(0, -60, 0), params)
	if hit and hit.Material == Enum.Material.Water then
		local dy = hit.Position.Y - probe.Y
		for i, p in ipairs(info.path) do
			info.path[i] = p + V(0, dy, 0)
		end
	end
	local curve, dist = buildCurve(info.path)
	local total = dist[#dist]
	local boat = makeBoat()
	boat.Parent = workspace
	local ui, cap, fill, leave, look, bars, slower, faster, speedLbl = makeUI()
	local t = {
		boat = boat, ui = ui, bars = bars, hum = hum, hrp = hrp, conns = {}, d = 0, speed = 0, idx = 1, t0 = os.clock(),
		jp = hum.JumpPower, jh = hum.JumpHeight, ws = hum.WalkSpeed, seen = {}, capUntil = os.clock() + 9,
		level = 3,
	}
	local function setLevel(n)
		t.level = math.clamp(n, 1, #SPEEDS)
		speedLbl.Text = SPEED_NAMES[t.level]
	end
	table.insert(t.conns, slower.Activated:Connect(function()
		setLevel(t.level - 1)
	end))
	table.insert(t.conns, faster.Activated:Connect(function()
		setLevel(t.level + 1)
	end))
	local function say(text, secs)
		cap.Text = text
		t.capUntil = os.clock() + (secs or 9)
		cap.TextTransparency = 0
		cap.BackgroundTransparency = 0.2
	end
	t.flash = function(text)
		say("🧭 Guide Bia: " .. text, 6)
	end
	active = t
	task.delay(7.5, function()
		if active == t then
			say("🧭 Guide Bia: Welcome aboard, explorers! Keep your eyes on the riverbanks… and your hands INSIDE the boat. 🌿")
		end
	end)
	hum.JumpPower, hum.JumpHeight, hum.WalkSpeed = 0, 0, 0
	hum.Sit = true
	table.insert(t.conns, leave.Activated:Connect(function()
		stop(false)
	end))
	table.insert(t.conns, UIS.InputBegan:Connect(function(input, gp)
		local k = input.KeyCode
		if k == Enum.KeyCode.ButtonB or (k == Enum.KeyCode.B and not gp) then
			stop(false)
		elseif (k == Enum.KeyCode.Q and not gp) or k == Enum.KeyCode.ButtonL1 or k == Enum.KeyCode.DPadLeft then
			setLevel(t.level - 1)
		elseif (k == Enum.KeyCode.R and not gp) or k == Enum.KeyCode.ButtonR1 or k == Enum.KeyCode.DPadRight then
			setLevel(t.level + 1)
		end
	end))
	table.insert(t.conns, player:GetAttributeChangedSignal("Zone"):Connect(function()
		stop(false)
	end))
	table.insert(t.conns, hum.Died:Connect(function()
		stop(false)
	end))
	local pois = info.pois or {}
	local lookUntil = 0
	RunService:BindToRenderStep("AmazonTour", Enum.RenderPriority.Camera.Value - 1, function(dt)
		if active ~= t then
			return
		end
		if not (hrp.Parent and hum.Parent) then
			stop(false)
			return
		end
		dt = math.min(dt, 0.1)
		local pos, dir
		pos, dir, t.idx = sampleAt(curve, dist, t.d, t.idx)
		local right = dir:Cross(V(0, 1, 0))
		-- slow down near animals, narrate, point the way, trigger the thrills
		local near = false
		for i, p in ipairs(pois) do
			local dx, dz = p.pos.X - pos.X, p.pos.Z - pos.Z
			local dd = math.sqrt(dx * dx + dz * dz)
			if dd < 70 then
				near = true
				if not t.seen[i] and dd < 62 then
					t.seen[i] = true
					say("🧭 Guide Bia: " .. p.text)
					local side = V(dx, 0, dz):Dot(right)
					if math.abs(side) > 12 and p.event ~= "storm" and p.event ~= "sunset" then
						look.Text = side < 0 and "⬅ LOOK LEFT 👀" or "👀 LOOK RIGHT ➡"
						look.TextTransparency = 0
						look.TextStrokeTransparency = 0.4
						lookUntil = os.clock() + 3
					end
					local ev = p.event and EVENTS[p.event]
					if ev then
						task.spawn(ev, t, pos)
					end
				end
			end
		end
		local now = os.clock()
		if now > t.capUntil and cap.TextTransparency == 0 then
			TweenService:Create(cap, TweenInfo.new(0.6), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		end
		if now > lookUntil and look.TextTransparency == 0 then
			TweenService:Create(look, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		elseif now <= lookUntil then
			look.Rotation = math.sin(now * 8) * 3
		end
		local want = (near and SLOW_SPEED or BASE_SPEED) * SPEEDS[t.level]
		if t.d < 15 then
			want = math.min(want, 2 + t.d * 0.5)
		end
		t.speed += (want - t.speed) * math.min(1, dt * 1.2)
		t.d += t.speed * dt
		fill.Size = UDim2.fromScale(math.clamp(t.d / total, 0, 1), 1)
		local tt = now - t.t0
		local rk = stormOn and 4 or 1 -- the boat rocks hard in the storm
		local cf = CFrame.lookAt(pos, pos + dir) * CFrame.new(0, 0.35 + math.sin(tt * 1.4) * 0.12 * rk, 0) * CFrame.Angles(math.sin(tt * 1.1) * 0.012 * rk, 0, math.sin(tt * 0.9) * 0.025 * rk)
		boat:PivotTo(cf)
		if t.rain then
			t.rain.CFrame = CFrame.new(pos + V(0, 40, 0))
		end
		hrp.CFrame = cf * CFrame.new(0, 2.5 + hum.HipHeight * 0.6, 2.4)
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		if not hum.Sit then
			hum.Sit = true
		end
		if t.d >= total then
			stop(true)
		end
	end)
end

------------------------------------------------------------------
-- wildlife animation
------------------------------------------------------------------
local function lifeLoop()
	local life
	local function scan()
		if not (life and life.Parent) then
			-- only look inside Brazil (searching the whole world every 30 s made the game stutter)
			local world = workspace:FindFirstChild("World")
			local stash = game:GetService("ReplicatedStorage"):FindFirstChild("HiddenPlaces")
			local br = (world and world:FindFirstChild("brazil")) or (stash and stash:FindFirstChild("brazil"))
			life = br and br:FindFirstChild("AmazonLife", true) or nil
		end
		if not life then
			return
		end
		local list = {}
		for _, m in ipairs(life:GetChildren()) do
			if m:IsA("Model") and m:GetAttribute("Anim") then
				local splash = nil
				if m:GetAttribute("Anim") == "dolphin" then
					local host = m:FindFirstChildWhichIsA("BasePart")
					splash = host and host:FindFirstChild("Splash")
					if host and not splash then
						splash = sound(SND.splash, host, 0.8)
						splash.Name = "Splash"
					end
				end
				table.insert(list, {
					model = m, kind = m:GetAttribute("Anim"), base = m:GetAttribute("Base") or m:GetPivot(), event = m:GetAttribute("Event"),
					center = m:GetAttribute("Center"), r = m:GetAttribute("R") or 20, speed = m:GetAttribute("Speed") or 1,
					phase = m:GetAttribute("Phase") or math.random() * 6, amp = m:GetAttribute("Amp") or 0.1, dist = m:GetAttribute("Dist") or 20,
					splash = splash, wasUnder = true,
				})
			end
		end
		animals = list
	end
	task.wait(10)
	scan()
	local lastScan = os.clock()
	RunService.Heartbeat:Connect(function()
		if os.clock() - lastScan > 30 and not active and not huntBusy then
			lastScan = os.clock()
			scan()
		end
		local center = workspace:GetAttribute("AmazonCenter")
		local cam = workspace.CurrentCamera
		if not cam or typeof(center) ~= "Vector3" or player:GetAttribute("Zone") ~= "brazil" or (cam.CFrame.Position - center).Magnitude > 1000 then
			return
		end
		local camPos = cam.CFrame.Position
		local t = os.clock()
		for _, a in ipairs(animals) do
			local m = a.model
			if m.Parent then
				local cf
				-- back and forth along the animal's own forward line (turning round at the ends)
				local function pingPong(extraY, wig)
					local s = (t * a.speed + a.phase) % (2 * a.dist)
					if s < a.dist then
						return a.base * CFrame.new(0, extraY, -s) * CFrame.Angles(0, wig, 0)
					end
					return a.base * CFrame.new(0, extraY, -(2 * a.dist - s)) * CFrame.Angles(0, math.pi + wig, 0)
				end
				if a.overrideUntil and t < a.overrideUntil and a.override then
					cf = a.override(t)
				elseif a.kind == "fly" and a.center then
					local ang = a.phase + t * a.speed
					local pos = a.center + V(math.cos(ang) * a.r, math.sin(t * 0.7 + a.phase) * 3, math.sin(ang) * a.r)
					local tan = V(-math.sin(ang), 0, math.cos(ang))
					cf = CFrame.lookAt(pos, pos + tan) * CFrame.Angles(0, 0, 0.35 + math.sin(t * 9 + a.phase) * 0.08)
				elseif a.kind == "dolphin" then
					local u = ((t + a.phase) % 7) / 1.7
					if u < 1 then
						local fwd = (u - 0.5) * 14
						local h = math.sin(u * math.pi) * 4.5 - 1.6
						cf = a.base * CFrame.new(0, h, -fwd) * CFrame.Angles((0.5 - u) * 2.2, 0, 0)
						if a.wasUnder and a.splash and (a.base.Position - camPos).Magnitude < 140 then
							a.splash:Play()
						end
						a.wasUnder = false
					else
						cf = a.base * CFrame.new(0, -6, 0)
						a.wasUnder = true
					end
				elseif a.kind == "swim" then
					cf = pingPong(math.sin(t * 2) * 0.05, math.sin(t * 1.6) * 0.07)
				elseif a.kind == "prowl" then
					cf = pingPong(math.abs(math.sin(t * 3.2)) * 0.12, math.sin(t * 0.8) * 0.05)
				elseif a.kind == "drift" then
					cf = pingPong(math.sin(t * 0.9 + a.phase) * 0.12, math.sin(t * 0.3 + a.phase) * 0.15)
				elseif a.kind == "otter" then
					local dive = math.clamp((math.sin(t * 1.3 + a.phase) - 0.6) / 0.4, 0, 1)
					cf = pingPong(-1.6 * dive, math.sin(t * 2.4 + a.phase) * 0.12) * CFrame.Angles(-0.4 * dive, 0, 0)
				elseif a.kind == "bob" then
					cf = a.base * CFrame.new(0, math.sin(t * 0.8 + a.phase) * 0.15, 0) * CFrame.Angles(0, math.sin(t * 0.15 + a.phase) * 0.25, 0)
				elseif a.kind == "sway" then
					cf = a.base * CFrame.Angles(0, 0, math.sin(t * a.speed + a.phase) * a.amp)
				elseif a.kind == "hop" then
					local h = math.max(0, math.sin(t * 2.2 + a.phase)) ^ 6 * 1.4
					cf = a.base * CFrame.new(0, h, 0) * CFrame.Angles(0, math.sin(t * 0.5 + a.phase) * 0.7, 0)
				elseif a.kind == "flutter" and a.center then
					local function at(x)
						return a.center + V(math.sin(x * 0.7 + a.phase) * 4 + math.sin(x * 1.9 + a.phase * 2), math.sin(x * 3 + a.phase) * 0.6 + math.sin(x * 0.5) * 1, math.cos(x * 0.6 + a.phase) * 4)
					end
					local p1, p2 = at(t), at(t + 0.1)
					cf = CFrame.lookAt(p1, p2 + V(0.001, 0, 0)) * CFrame.Angles(0, 0, math.sin(t * 16 + a.phase) * 0.5)
				end
				if cf then
					a.lastCf = cf
					m:PivotTo(cf)
				end
			end
		end
	end)
end

------------------------------------------------------------------
-- SWIMMING IN THE AMAZON: caimans and anacondas come after swimmers.
-- Kid-friendly: a scare, a splash and a push (caiman) or a quick fade back to the lodge dock (anaconda).
-- No health is lost. Animals near the lodge dock never attack.
------------------------------------------------------------------
local HUNTERS = { -- chance = how often it actually comes after you when it notices you
	caiman = { speed = 20, reach = 4.5, notice = 22, name = "caiman", chance = 0.6 },
	anaconda = { speed = 16, reach = 5, notice = 18, name = "anaconda", chance = 0.3 },
}
local alertL, greenOverlay = nil, nil
local function alert(text, col)
	if not alertL then
		return
	end
	alertL.Text = text
	alertL.TextColor3 = col or C(255, 255, 255)
	alertL.Visible = true
	alertL:SetAttribute("Until", os.clock() + 3)
	task.delay(3.05, function()
		if alertL and (alertL:GetAttribute("Until") or 0) <= os.clock() then
			alertL.Visible = false
		end
	end)
end
local function huntLoop()
	alertL = Instance.new("TextLabel")
	alertL.Name = "JungleAlert"
	alertL.AnchorPoint = Vector2.new(0.5, 0)
	alertL.Position = UDim2.new(0.5, 0, 0.2, 0)
	alertL.Size = UDim2.new(0.7, 0, 0, 56)
	alertL.BackgroundTransparency = 1
	alertL.Font = Enum.Font.FredokaOne
	alertL.TextScaled = true
	alertL.TextStrokeTransparency = 0.2
	alertL.Visible = false
	alertL.ZIndex = 50
	alertL.Parent = gui
	greenOverlay = Instance.new("Frame")
	greenOverlay.Size = UDim2.fromScale(1, 1)
	greenOverlay.BackgroundColor3 = C(16, 40, 14)
	greenOverlay.BackgroundTransparency = 1
	greenOverlay.BorderSizePixel = 0
	greenOverlay.ZIndex = 49
	greenOverlay.Parent = gui

	-- "Back to lodge" button whenever you're out in the Amazon (not on the tour)
	local lodgeBtn = Instance.new("TextButton")
	lodgeBtn.Name = "BackToLodge"
	lodgeBtn.AnchorPoint = Vector2.new(1, 0.5)
	lodgeBtn.Position = UDim2.new(1, -16, 0.62, 0)
	lodgeBtn.Size = UDim2.fromOffset(190, 50)
	lodgeBtn.BackgroundColor3 = C(40, 90, 50)
	lodgeBtn.TextColor3 = C(255, 255, 255)
	lodgeBtn.Font = Enum.Font.FredokaOne
	lodgeBtn.TextSize = 20
	lodgeBtn.Text = "🛖 Back to lodge"
	lodgeBtn.Visible = false
	lodgeBtn.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = lodgeBtn
	lodgeBtn.Activated:Connect(function()
		if Action then
			Action:FireServer("amazonLodge")
		end
	end)
	RunService.Heartbeat:Connect(function()
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local c = workspace:GetAttribute("AmazonCenter")
		local l = workspace:GetAttribute("AmazonLodge")
		lodgeBtn.Visible = not active and hrp ~= nil and player:GetAttribute("Zone") == "brazil" and typeof(c) == "Vector3"
			and typeof(l) == "CFrame" and (hrp.Position - c).Magnitude < 800 and (hrp.Position - l.Position).Magnitude > 60
	end)

	local hunt = nil -- { a = animal, info, phase, t0, pos, last }
	local nextHunt = 0
	local function release(a, from)
		-- swim back home slowly
		local start = os.clock()
		local target = a.base
		a.overrideUntil = start + 3
		a.override = function(now)
			local u = math.clamp((now - start) / 3, 0, 1)
			return from:Lerp(target, u * u * (3 - 2 * u))
		end
	end
	local function finish(result)
		local h = hunt
		hunt = nil
		huntBusy = false
		nextHunt = os.clock() + (result == "caught" and 30 or 6) -- after a catch you get a long safe break
		h.a.cooldown = os.clock() + 15
		release(h.a, h.cf)
		if result == "escaped" then
			alert("🏊 You escaped the " .. h.info.name .. "!  +XP", C(150, 255, 150))
			if Action then
				Action:FireServer("amazonEscape", h.info.name)
			end
		end
	end
	RunService.Heartbeat:Connect(function(dt)
		if active then
			return -- on the boat tour nobody gets attacked
		end
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not (hum and hrp) or player:GetAttribute("Zone") ~= "brazil" then
			if hunt then
				finish("gone")
			end
			return
		end
		local now = os.clock()
		local swimming = hum:GetState() == Enum.HumanoidStateType.Swimming
		local lodge = workspace:GetAttribute("AmazonLodge")
		local safe = typeof(lodge) == "CFrame" and (V(hrp.Position.X, 0, hrp.Position.Z) - V(lodge.Position.X, 0, lodge.Position.Z)).Magnitude < 90
		if not hunt then
			if not swimming or safe or now < nextHunt or hum.Health <= 0 then
				return
			end
			for _, a in ipairs(animals) do
				local info = HUNTERS[a.model.Name]
				if info and a.model.Parent and (a.cooldown or 0) < now and not (a.overrideUntil and now < a.overrideUntil) then
					local p = (a.lastCf or a.base).Position
					if (p - hrp.Position).Magnitude < info.notice * (stormOn and 2 or 1) and math.random() > info.chance * (stormOn and 1.25 or 1) then
						a.cooldown = now + 25 -- not hungry right now: it lets you swim past
					elseif (p - hrp.Position).Magnitude < info.notice * (stormOn and 2 or 1) then
						hunt = { a = a, info = info, phase = "stalk", t0 = now, cf = a.lastCf or a.base, waterY = p.Y, lastSeen = now }
						huntBusy = true
						a.overrideUntil = now + 60
						a.override = function()
							return hunt and hunt.a == a and hunt.cf or a.base
						end
						alert("⚠️ Something is moving in the water…", C(255, 220, 120))
						soundAt(SND.splash, p, 0.5)
						break
					end
				end
			end
			return
		end
		-- a hunt is going on
		local h = hunt
		local here = h.cf.Position
		local target = V(hrp.Position.X, h.waterY, hrp.Position.Z)
		local toP = target - here
		local dist = toP.Magnitude
		if swimming then
			h.lastSeen = now
		end
		-- got away: out of the water for a moment, far enough, or into the safe zone near the lodge
		if dist > 42 or safe or now - h.lastSeen > 1.2 then
			finish("escaped")
			return
		end
		if now - h.t0 > 9 then
			finish("tired")
			return
		end
		local look = dist > 0.1 and toP.Unit or h.cf.LookVector
		if h.phase == "stalk" then
			-- turns to face you and creeps closer for a moment
			h.cf = CFrame.lookAt(here, here + V(look.X, 0, look.Z)):Lerp(h.cf, 0.85) + look * 2 * dt
			if now - h.t0 > 1.4 then
				h.phase = "charge"
				h.chargeT = now
				alert(h.info.name == "caiman" and "🐊 THE CAIMAN IS COMING!! SWIM!" or "🐍 THE ANACONDA IS COMING!! SWIM!", C(255, 120, 100))
				soundAt(SND.splash, here, 1)
				shake(0.3, 0.5)
			end
			return
		end
		-- charge (anacondas rear their head up a little)
		local step = math.min(dist, h.info.speed * (stormOn and 1.5 or 1) * dt)
		local pos = here + look * step
		local rear = h.info.name == "anaconda" and math.min(0.35, (now - h.chargeT) * 0.4) or 0
		h.cf = CFrame.lookAt(pos, pos + V(look.X, 0, look.Z)) * CFrame.Angles(rear, 0, 0)
		if dist <= h.info.reach then
			-- CAUGHT!
			soundAt(SND.splash, pos, 1)
			task.delay(0.15, function()
				soundAt(SND.splash, pos, 1)
			end)
			shake(1.2, 0.9)
			if h.info.name == "caiman" then
				alert("😱 CHOMP! The caiman threw you out! Swim to a 🏮 lantern ramp or press 🛖 Back to lodge", C(255, 90, 80))
				local away = V(hrp.Position.X - pos.X, 0, hrp.Position.Z - pos.Z)
				away = away.Magnitude > 0.1 and away.Unit or -look
				hrp.AssemblyLinearVelocity = away * 70 + V(0, 55, 0)
			elseif math.random() < 0.5 then
				-- half the time you wriggle free and can keep swimming
				alert("💪 The anaconda grabbed you… but you WRIGGLED FREE! Swim!", C(170, 255, 120))
				local away = V(hrp.Position.X - pos.X, 0, hrp.Position.Z - pos.Z)
				away = away.Magnitude > 0.1 and away.Unit or -look
				hrp.AssemblyLinearVelocity = away * 45 + V(0, 25, 0)
			else
				alert("🐍 The anaconda wrapped around you!", C(170, 255, 120))
				TweenService:Create(greenOverlay, TweenInfo.new(0.6), { BackgroundTransparency = 0 }):Play()
				task.delay(1.4, function()
					local c = player.Character
					local l = workspace:GetAttribute("AmazonLodge")
					if c and typeof(l) == "CFrame" then
						c:PivotTo(l)
					end
					task.wait(0.3)
					TweenService:Create(greenOverlay, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()
					alert("😮‍💨 Phew… you woke up safe on the lodge dock.", C(255, 255, 255))
				end)
			end
			finish("caught")
		end
	end)
end

------------------------------------------------------------------
-- THE STORM STRETCH ⛈️: one part of the river where it always pours.
-- Anyone who goes in (on the tour boat or swimming) gets darkness, heavy rain, lightning bolts
-- striking close by, glowing eyes in the water and much angrier caimans.
------------------------------------------------------------------
local function focusPos()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hrp then
		return hrp.Position
	end
	return workspace.CurrentCamera.CFrame.Position
end
local waterOnly = RaycastParams.new()
waterOnly.FilterType = Enum.RaycastFilterType.Include
waterOnly.FilterDescendantsInstances = { workspace.Terrain }
waterOnly.IgnoreWater = false
local function surfaceAt(p)
	local hit = workspace:Raycast(p + V(0, 80, 0), V(0, -160, 0), waterOnly)
	return hit and hit.Position or p, hit and hit.Material
end

local function lightningBolt(stormT, at)
	local top = at + V(math.random(-20, 20), 140, math.random(-20, 20))
	local bolt = Instance.new("Model")
	bolt.Name = "Lightning"
	local prev = top
	local n = 9
	for i = 1, n do
		local u = i / n
		local nxt = top:Lerp(at, u) + (i < n and V(math.random(-9, 9), 0, math.random(-9, 9)) or V())
		local len = (nxt - prev).Magnitude
		local seg = part(bolt, V(0.6, 0.6, len), CFrame.lookAt((prev + nxt) / 2, nxt), C(225, 235, 255), M.Neon)
		seg.CanCollide, seg.CanQuery, seg.CanTouch, seg.CastShadow = false, false, false, false
		if i == 4 then -- a side fork
			local fe = nxt + V(math.random(-25, 25), -30, math.random(-25, 25))
			local f2 = part(bolt, V(0.35, 0.35, (fe - nxt).Magnitude), CFrame.lookAt((nxt + fe) / 2, fe), C(225, 235, 255), M.Neon)
			f2.CanCollide, f2.CanQuery, f2.CanTouch, f2.CastShadow = false, false, false, false
		end
		prev = nxt
	end
	local glow = part(bolt, V(1, 1, 1), CFrame.new(at + V(0, 6, 0)), C(255, 255, 255), M.Neon)
	glow.Transparency = 1
	glow.CanCollide, glow.CanQuery, glow.CanTouch = false, false, false
	local light = Instance.new("PointLight")
	light.Brightness = 12
	light.Range = 60
	light.Color = C(200, 215, 255)
	light.Parent = glow
	bolt.Parent = workspace
	soundAt(SND.thunder, at, 1)
	soundAt(SND.splash, at, 1)
	-- sky flash
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	local b = Lighting.Brightness
	Lighting.Brightness = 8
	if cc then
		cc.Brightness = 0.4
	end
	task.delay(0.08, function()
		Lighting.Brightness = b
		if cc and storm == stormT then
			cc.Brightness = -0.24
		end
	end)
	task.delay(0.16, function()
		Lighting.Brightness = 6
	end)
	task.delay(0.22, function()
		Lighting.Brightness = b
		bolt:Destroy()
	end)
	local d = (focusPos() - at).Magnitude
	shake(d < 40 and 1.4 or 0.6, d < 40 and 1.2 or 0.8)
	return d
end

local function glowingEyes(stormT)
	local f = focusPos()
	local ang = math.random() * math.pi * 2
	local r = math.random(16, 40)
	local spot, mat = surfaceAt(f + V(math.cos(ang) * r, 0, math.sin(ang) * r))
	if mat ~= Enum.Material.Water then
		return
	end
	local m = Instance.new("Model")
	m.Name = "Eyes"
	local face = CFrame.lookAt(spot + V(0, 0.3, 0), V(f.X, spot.Y + 0.3, f.Z))
	local eyes = {}
	for _, x in ipairs({ -0.55, 0.55 }) do
		local e = part(m, V(0.45, 0.35, 0.45), face * CFrame.new(x, 0, 0), C(255, 160, 30), M.Neon, Enum.PartType.Ball)
		e.Transparency = 1
		e.CanCollide, e.CanQuery, e.CanTouch, e.CastShadow = false, false, false, false
		table.insert(eyes, e)
	end
	m.Parent = workspace
	for _, e in ipairs(eyes) do
		TweenService:Create(e, TweenInfo.new(1.2), { Transparency = 0 }):Play()
	end
	task.spawn(function()
		local t0 = os.clock()
		local life = math.random(4, 7)
		while os.clock() - t0 < life and storm == stormT do
			-- creep closer, and blink now and then
			local step = face.LookVector * 0.06
			face = face + step
			for k, e in ipairs(eyes) do
				e.CFrame = face * CFrame.new(k == 1 and -0.55 or 0.55, math.sin(os.clock() * 2) * 0.04, 0)
				if math.random() < 0.01 then
					e.Transparency = 1
					task.delay(0.12, function()
						if e.Parent then
							e.Transparency = 0
						end
					end)
				end
			end
			task.wait(1 / 30)
		end
		for _, e in ipairs(eyes) do
			TweenService:Create(e, TweenInfo.new(0.8), { Transparency = 1 }):Play()
		end
		task.wait(0.9)
		m:Destroy()
	end)
end

local function startStorm()
	if storm then
		return
	end
	local st = { t0 = os.clock() }
	storm = st
	stormOn = true
	saveLighting()
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	local ti = TweenInfo.new(3)
	if atmo then
		TweenService:Create(atmo, ti, { Density = 0.8, Color = C(70, 82, 84), Haze = 4 }):Play()
	end
	if cc then
		TweenService:Create(cc, ti, { Brightness = -0.24, Saturation = -0.55, TintColor = C(170, 190, 205) }):Play()
	end
	TweenService:Create(Lighting, ti, { Brightness = 1.2 }):Play()
	-- heavy rain around you
	local rainPart = part(workspace, V(130, 1, 130), CFrame.new(focusPos() + V(0, 45, 0)), C(255, 255, 255))
	rainPart.Transparency = 1
	rainPart.CanCollide, rainPart.CanQuery, rainPart.CanTouch = false, false, false
	rainPart.Name = "StormRain"
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(C(200, 215, 225))
	pe.Size = NumberSequence.new(0.14)
	pe.Squash = NumberSequence.new(-3.5)
	pe.Transparency = NumberSequence.new(0.3)
	pe.Lifetime = NumberRange.new(0.5, 0.65)
	pe.Rate = 0
	pe.Speed = NumberRange.new(90, 110)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.Orientation = Enum.ParticleOrientation.VelocityParallel
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.Acceleration = V(6, 0, 3) -- slanting, wind-driven rain
	pe.Parent = rainPart
	TweenService:Create(pe, TweenInfo.new(3), { Rate = 2600 }):Play()
	local rain = sound(SND.rain, rainPart, 0, true)
	rain:Play()
	TweenService:Create(rain, TweenInfo.new(3), { Volume = 1 }):Play()
	local rumble = sound(SND.thunder, rainPart, 0, true) -- slow, deep, endless rumble
	rumble.PlaybackSpeed = 0.45
	rumble:Play()
	TweenService:Create(rumble, TweenInfo.new(4), { Volume = 0.9 }):Play()
	st.rainPart, st.pe, st.rain, st.rumble = rainPart, pe, rain, rumble
	st.conn = RunService.Heartbeat:Connect(function()
		rainPart.CFrame = CFrame.new(focusPos() + V(0, 45, 0))
	end)
	-- lightning
	task.spawn(function()
		task.wait(2)
		while storm == st do
			local f = focusPos()
			local close = st.strikeNow or math.random() < 0.35
			st.strikeNow = false
			local ang = math.random() * math.pi * 2
			local r = close and math.random(10, 22) or math.random(30, 80)
			local spot = surfaceAt(f + V(math.cos(ang) * r, 0, math.sin(ang) * r))
			local d = lightningBolt(st, spot)
			-- a swimmer hit by the blast is thrown out of the water (no damage, just a big scare)
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if not active and hum and hrp and d < 22 and hum:GetState() == Enum.HumanoidStateType.Swimming then
				local away = V(hrp.Position.X - spot.X, 0, hrp.Position.Z - spot.Z)
				away = away.Magnitude > 0.1 and away.Unit or V(1, 0, 0)
				hrp.AssemblyLinearVelocity = away * 60 + V(0, 60, 0)
				alert("⚡ LIGHTNING HIT THE WATER!! Get out of the river!", C(255, 240, 120))
			end
			local w = 0
			local wait = math.random(25, 55) / 10
			while w < wait and storm == st and not st.strikeNow do
				w += task.wait(0.1)
			end
		end
	end)
	-- glowing eyes in the dark water
	task.spawn(function()
		task.wait(3)
		while storm == st do
			glowingEyes(st)
			task.wait(math.random(10, 25) / 10)
		end
	end)
	if not active then
		alert("⛈️ You entered the STORM… stay out of the water!", C(200, 220, 255))
	end
end

local function stopStorm()
	local st = storm
	if not st then
		return
	end
	storm = nil
	if st.conn then
		st.conn:Disconnect()
	end
	st.pe.Rate = 0
	TweenService:Create(st.rain, TweenInfo.new(2.5), { Volume = 0 }):Play()
	TweenService:Create(st.rumble, TweenInfo.new(2.5), { Volume = 0 }):Play()
	restoreLighting()
	task.delay(2.6, function()
		st.rainPart:Destroy()
		if storm == nil then
			stormOn = false
		end
	end)
end

local function stormLoop()
	local inside = false
	RunService.Heartbeat:Connect(function()
		local c = workspace:GetAttribute("AmazonStorm")
		local r = workspace:GetAttribute("AmazonStormR") or 90
		local f = focusPos()
		local here = typeof(c) == "Vector3" and player:GetAttribute("Zone") == "brazil"
			and (V(f.X, 0, f.Z) - V(c.X, 0, c.Z)).Magnitude < (inside and r + 15 or r)
		if here and not inside then
			inside = true
			startStorm()
		elseif not here and inside then
			inside = false
			stopStorm()
		end
	end)
end

------------------------------------------------------------------
-- MURKY WATER: under the Amazon's surface it's brown and silty, you only see a few metres
------------------------------------------------------------------
local function murkLoop()
	local overlay = Instance.new("Frame")
	overlay.Name = "Murk"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = C(74, 56, 30)
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 0
	overlay.Parent = gui
	local blur = Instance.new("BlurEffect")
	blur.Name = "MurkBlur"
	blur.Size = 0
	blur.Parent = Lighting
	local silt = part(workspace, V(24, 14, 24), CFrame.new(0, -500, 0), C(255, 255, 255))
	silt.Transparency = 1
	silt.Name = "RiverSilt"
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(C(150, 120, 70))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.08), NumberSequenceKeypoint.new(1, 0.15) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.3), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(3, 5)
	pe.Speed = NumberRange.new(0.2, 0.6)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.Rate = 0
	pe.Parent = silt
	local under = false
	RunService.RenderStepped:Connect(function()
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		local p = cam.CFrame.Position
		local c = workspace:GetAttribute("AmazonCenter")
		local now = false
		if typeof(c) == "Vector3" and player:GetAttribute("Zone") == "brazil" and (p - c).Magnitude < 900 then
			local ok, mats = pcall(function()
				local r = Region3.new(p - V(0.5, 0.5, 0.5), p + V(0.5, 0.5, 0.5)):ExpandToGrid(4)
				return workspace.Terrain:ReadVoxels(r, 4)
			end)
			now = ok and mats and mats[1] and mats[1][1] and mats[1][1][1] == Enum.Material.Water or false
		end
		if now ~= under then
			under = now
			TweenService:Create(overlay, TweenInfo.new(0.25), { BackgroundTransparency = now and 0.42 or 1 }):Play()
			TweenService:Create(blur, TweenInfo.new(0.25), { Size = now and 7 or 0 }):Play()
			pe.Rate = now and 90 or 0
		end
		if under then
			silt.CFrame = CFrame.new(p)
		end
	end)
end

function Tour.init(screenGui, actionRemote)
	gui = screenGui
	Action = actionRemote
	task.spawn(lifeLoop)
	task.spawn(huntLoop)
	task.spawn(stormLoop)
	task.spawn(murkLoop)
	player.CharacterRemoving:Connect(function()
		if active then
			stop(false)
		end
	end)
end

return Tour
