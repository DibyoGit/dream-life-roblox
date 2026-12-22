-- 🔴 MARS: dust devils wandering over the dunes and big dust storms (see the bottom of this file).
-- 🪐 JUPITER: lightning in the clouds, thunder, the spinning Great Red Spot, glowing auroras,
-- spooky things happening on the floating station, and the STORM DIVE capsule ride.
-- Everything here runs only on your own screen.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB

local JFX = {}
local gui = nil
local diving = false
local pulsing = false

local THUNDER = "rbxasset://sounds/collide.wav"
local BOOM = "rbxasset://sounds/action_jump_land.mp3"
local WIND = "rbxasset://sounds/action_falling.mp3"
local PING = "rbxasset://sounds/electronicpingshort.wav"

local function onJupiter()
	return player:GetAttribute("Zone") == "space" and player:GetAttribute("Planet") == "jupiter"
end

local function jfolder()
	local w = workspace:FindFirstChild("World")
	local sp = w and w:FindFirstChild("space")
	local pl = sp and sp:FindFirstChild("Planets")
	return pl and pl:FindFirstChild("Jupiter")
end

local function sfx(id, vol, speed, looped)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol
	s.PlaybackSpeed = speed or 1
	s.Looped = looped or false
	s.Parent = SoundService
	s:Play()
	if not looped then
		task.delay(12, function()
			s:Destroy()
		end)
	end
	return s
end

local function toast(text, color, secs)
	if not gui then
		return
	end
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(0, 560, 0, 64)
	l.Position = UDim2.new(0.5, -280, 0, 118)
	l.BackgroundColor3 = C(20, 12, 8)
	l.BackgroundTransparency = 0.2
	l.TextColor3 = color or C(255, 210, 160)
	l.Font = Enum.Font.FredokaOne
	l.TextSize = 21
	l.TextWrapped = true
	l.Text = text
	l.ZIndex = 20
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 12)
	cr.Parent = l
	l.Parent = gui
	task.delay(secs or 6, function()
		TweenService:Create(l, TweenInfo.new(0.6), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		task.wait(0.7)
		l:Destroy()
	end)
end

-- the parts we animate, found once per Jupiter folder
local cache = nil
local function parts()
	local f = jfolder()
	if not f then
		return nil
	end
	if cache and cache.folder == f then
		return cache
	end
	local c = { folder = f, swirl = {}, flames = {}, aurora = {}, alarms = {}, cells = {}, blink = {} }
	c.pc = f:GetAttribute("SphereCenter")
	c.rv = f:GetAttribute("SphereR")
	for _, d in ipairs(f:GetDescendants()) do
		if d:IsA("BasePart") then
			if d.Parent.Name == "Swirl" then
				table.insert(c.swirl, d)
			elseif d.Name == "Flame" then
				table.insert(c.flames, d)
			elseif d.Parent.Name == "Aurora" then
				table.insert(c.aurora, d)
			elseif d.Name == "AlarmLight" then
				table.insert(c.alarms, d)
			elseif d.Name == "Cell" then
				table.insert(c.cells, d)
			elseif d.Name == "ProbeLight" or d.Name == "CapLight" then
				table.insert(c.blink, d)
			end
		end
	end
	cache = c
	return c
end

-- the same curved cloud-top maths the server used to build the clouds
local function onDeck(c, x, zz, lift)
	local up = V(x, c.rv, zz).Unit
	return c.pc + up * (c.rv + lift), up
end

------------------------------------------------------------------
-- ⚡ LIGHTNING
------------------------------------------------------------------
local function fx(size, pos, color, mat, transp, shape)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size = size
	p.CFrame = typeof(pos) == "CFrame" and pos or CFrame.new(pos)
	p.Color = color
	p.Material = mat or Enum.Material.Neon
	p.Transparency = transp or 0
	if shape then
		p.Shape = shape
	end
	p.Parent = workspace
	return p
end

local function strikeAt(pos, size)
	local glow = fx(V(size, size * 0.6, size), pos, C(200, 215, 255), Enum.Material.Neon, 0.25)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = glow
	-- a jagged bolt
	local bolt = {}
	local a = pos + V(0, size * 0.4, 0)
	for _ = 1, 6 do
		local b = a + V(math.random(-30, 30), -math.random(25, 55), math.random(-30, 30)) * (size / 160)
		local len = (b - a).Magnitude
		table.insert(bolt, fx(V(2.2, 2.2, len), CFrame.lookAt((a + b) / 2, b), C(235, 240, 255)))
		a = b
	end
	task.spawn(function()
		for _, t in ipairs({ 0.75, 0.2, 0.9, 0.45 }) do
			task.wait(0.06)
			glow.Transparency = t
		end
		for _, b in ipairs(bolt) do
			b:Destroy()
		end
		task.wait(0.12)
		glow:Destroy()
	end)
	local cam = workspace.CurrentCamera
	local d = (cam.CFrame.Position - pos).Magnitude
	if d < 900 and not pulsing then
		pulsing = true
		local base = Lighting.ExposureCompensation
		Lighting.ExposureCompensation = base + 0.9 * (1 - d / 900)
		task.delay(0.09, function()
			Lighting.ExposureCompensation = base
			pulsing = false
		end)
	end
	-- the rumble arrives later the further away the flash was (sound is slower than light!)
	task.delay(math.min(d / 1100, 3.5), function()
		local vol = math.clamp(1.3 - d / 2200, 0.25, 1.2)
		sfx(THUNDER, vol, 0.2 + math.random() * 0.08)
		sfx(BOOM, vol * 0.8, 0.28 + math.random() * 0.06)
	end)
end

local function randomStrike()
	local c = parts()
	if not c or #c.cells == 0 then
		return
	end
	local cell = c.cells[math.random(1, #c.cells)]
	strikeAt(cell.Position + V(math.random(-90, 90), math.random(-70, 10), math.random(-90, 90)), math.random(110, 220))
end

------------------------------------------------------------------
-- 😨 SPOOKY STATION EVENTS
------------------------------------------------------------------
local function shake(secs, power)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local t0 = os.clock()
	while os.clock() - t0 < secs do
		local k = power * (1 - (os.clock() - t0) / secs)
		hum.CameraOffset = V(math.random(-10, 10), math.random(-10, 10), math.random(-10, 10)) / 10 * k
		task.wait(0.03)
	end
	hum.CameraOffset = V()
end

local EVENTS = {
	function(c)
		toast("☢️ RADIATION STORM! Jupiter's radiation belts are the strongest of any planet. Stay inside the dome!", C(255, 120, 110), 7)
		for _ = 1, 8 do
			for _, a in ipairs(c.alarms) do
				a.Material, a.Color = Enum.Material.Neon, C(255, 30, 30)
			end
			sfx(PING, 0.5, 0.45)
			task.wait(0.4)
			for _, a in ipairs(c.alarms) do
				a.Material, a.Color = Enum.Material.SmoothPlastic, C(90, 20, 20)
			end
			task.wait(0.35)
		end
	end,
	function()
		toast("📻 kzzzt… a ghostly whistling on the radio… It's real: Jupiter's lightning makes radio 'whistlers'!", C(170, 220, 255), 7)
		local s = sfx(PING, 0.35, 2.4, true)
		TweenService:Create(s, TweenInfo.new(3.5, Enum.EasingStyle.Sine), { PlaybackSpeed = 0.35 }):Play()
		task.wait(3.6)
		s:Destroy()
	end,
	function()
		toast("😨 The whole station shudders in a 600 km/h gust…", C(255, 200, 150), 5)
		sfx(BOOM, 1, 0.3)
		sfx(THUNDER, 0.6, 0.16)
		shake(1.8, 1.2)
	end,
	function()
		toast("📡 …beep… …beep… LOST PROBE WH-9 just sent a signal after years of silence. Then nothing.", C(255, 150, 150), 8)
		for _ = 1, 3 do
			sfx(PING, 0.4, 0.8)
			task.wait(0.9)
		end
	end,
}

------------------------------------------------------------------
-- 🌀 THE STORM DIVE
------------------------------------------------------------------
function JFX.dive()
	local c = parts()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if diving or not (c and hrp and hum and c.pc) or not onJupiter() then
		return
	end
	diving = true
	local f = c.folder
	local orig = f:FindFirstChild("DiveCapsule")
	local top = f:GetAttribute("CapsulePos") or (hrp.Position + V(0, -6, -20))
	local deckY = c.pc.Y + c.rv
	local bottom = deckY - 700
	local cap = orig and orig:Clone() or nil
	local capParts = {}
	if cap then
		for _, d in ipairs(cap:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(capParts, { d, d.CFrame })
				d.CanCollide, d.CanQuery = false, false
			end
		end
		cap.Parent = workspace
		for _, d in ipairs(orig:GetDescendants()) do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 1
			end
		end
	end
	local function placeCap(pos)
		local off = CFrame.new(pos - top)
		for _, e in ipairs(capParts) do
			e[1].CFrame = off * e[2]
		end
	end
	-- save the look so we can put it back afterwards
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	local saved = {
		bright = Lighting.Brightness,
		amb = Lighting.OutdoorAmbient,
		dens = atmo and atmo.Density, col = atmo and atmo.Color, dec = atmo and atmo.Decay, haze = atmo and atmo.Haze,
		tint = cc and cc.TintColor,
	}
	hrp.Anchored = true
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	-- the dashboard
	local hud = Instance.new("Frame")
	hud.Size = UDim2.new(0, 330, 0, 150)
	hud.Position = UDim2.new(0, 20, 0.5, -75)
	hud.BackgroundColor3 = C(15, 10, 8)
	hud.BackgroundTransparency = 0.25
	hud.ZIndex = 30
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 12)
	cr.Parent = hud
	local readout = Instance.new("TextLabel")
	readout.Size = UDim2.new(1, -20, 1, -16)
	readout.Position = UDim2.new(0, 10, 0, 8)
	readout.BackgroundTransparency = 1
	readout.Font = Enum.Font.Code
	readout.TextSize = 20
	readout.TextXAlignment = Enum.TextXAlignment.Left
	readout.TextYAlignment = Enum.TextYAlignment.Top
	readout.TextColor3 = C(255, 200, 120)
	readout.ZIndex = 31
	readout.Parent = hud
	local skipHint = Instance.new("TextLabel")
	skipHint.Size = UDim2.new(0, 330, 0, 24)
	skipHint.Position = UDim2.new(0, 20, 0.5, 80)
	skipHint.BackgroundTransparency = 1
	skipHint.Font = Enum.Font.GothamBold
	skipHint.TextSize = 15
	skipHint.TextColor3 = C(220, 200, 180)
	skipHint.Text = "Press B / Backspace to abort and fly back up"
	skipHint.ZIndex = 31
	hud.Parent = gui
	skipHint.Parent = gui
	local glass = Instance.new("Frame")
	glass.Size = UDim2.fromScale(1, 1)
	glass.BackgroundColor3 = C(255, 140, 60)
	glass.BackgroundTransparency = 0.93
	glass.BorderSizePixel = 0
	glass.ZIndex = 1
	glass.Parent = gui
	-- mist rushing past the window
	local mist = {}
	for _ = 1, 16 do
		local p = fx(V(1, 1, 1), top, C(230, 215, 190), Enum.Material.SmoothPlastic, 1, Enum.PartType.Ball)
		p.Size = Vector3.one * math.random(50, 110)
		table.insert(mist, { p = p, off = V(math.random(-180, 180), math.random(-220, 220), math.random(-180, 180)) })
	end
	local abort = false
	local conn = UIS.InputBegan:Connect(function(input, gp)
		if input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.ButtonB or (input.KeyCode == Enum.KeyCode.B and not gp) then
			abort = true
		end
	end)
	local wind = sfx(WIND, 0.2, 0.5, true)
	sfx(PING, 0.5, 1)
	toast("🌀 STORM DIVE: capsule released… dropping into Jupiter!", C(255, 190, 120), 4)
	local said = {}
	local function say(key, text, col)
		if not said[key] then
			said[key] = true
			toast(text, col, 5)
		end
	end
	local T_DROP, T_DIVE, T_UP = 4, 26, 6
	local t, phase, upFrom, upT = 0, "drop", nil, 0
	local yaw, nextFlash = math.rad(225), 1
	local y = top.Y
	while true do
		local dt = RunService.RenderStepped:Wait()
		t = t + dt
		if not onJupiter() or not hrp.Parent then
			break
		end
		local depth = 0 -- 0 at the cloud tops, 1 at the deepest point
		if phase == "drop" then
			local k = math.min(t / T_DROP, 1)
			y = top.Y - 40 * k * k
			if t >= T_DROP then
				phase = "dive"
			end
		elseif phase == "dive" then
			local k = math.min((t - T_DROP) / T_DIVE, 1)
			y = (top.Y - 40) + (bottom - (top.Y - 40)) * (k ^ 1.4)
			if k > 0.13 then say("a", "☁️ Into the top clouds: ammonia ice, −145 °C ❄️", C(200, 230, 255)) end
			if k > 0.38 then say("b", "⚡ Water clouds: lightning all around you!", C(220, 220, 255)) end
			if k > 0.6 then say("c", "⚠️ PRESSURE RISING — the air down here is as thick as soup", C(255, 190, 110)) end
			if k > 0.8 then say("d", "🚨 HULL CREAKING! The gas keeps getting thicker… there's no bottom!", C(255, 110, 100)) end
			if k >= 1 or abort then
				say("e", "🚨 EMERGENCY ASCENT! Rockets firing!", C(255, 90, 90))
				sfx(BOOM, 1, 0.5)
				phase, upFrom, upT = "up", y, 0
			end
		else
			upT = upT + dt
			local k = math.min(upT / T_UP, 1)
			local e = 1 - (1 - k) ^ 3
			y = upFrom + (top.Y - upFrom) * e
			if k >= 1 then
				break
			end
		end
		local pos = V(top.X, y, top.Z)
		placeCap(pos)
		depth = math.clamp((deckY + 40 - y) / (deckY + 40 - bottom), 0, 1)
		-- readout: real-ish numbers for Jupiter's atmosphere
		local bar = 0.3 * (300 ^ depth)
		local temp = -145 + 420 * depth
		local km = math.floor(depth * 250)
		local hull = math.floor(100 - 72 * depth)
		readout.Text = string.format("DEPTH   %d km\nPRESSURE %.1f bar\nTEMP    %d °C\nHULL    %d %%\nSPEED   %s", km, bar, temp, hull, phase == "up" and "▲ ASCENT" or "▼ FALLING")
		readout.TextColor3 = hull < 45 and ((t % 0.5 < 0.25) and C(255, 70, 60) or C(255, 200, 120)) or C(255, 200, 120)
		-- darker, thicker and redder the deeper you go
		if atmo then
			atmo.Density = math.min((saved.dens or 0.3) + depth * 0.55, 0.9)
			atmo.Color = (saved.col or C(190, 125, 75)):Lerp(C(70, 36, 20), depth)
			atmo.Decay = (saved.dec or C(90, 45, 25)):Lerp(C(30, 10, 6), depth)
		end
		Lighting.Brightness = saved.bright + (0.25 - saved.bright) * depth
		Lighting.OutdoorAmbient = saved.amb:Lerp(C(60, 30, 20), depth)
		if cc then
			cc.TintColor = saved.tint:Lerp(C(255, 170, 120), depth)
		end
		wind.Volume = 0.2 + depth * 0.7
		wind.PlaybackSpeed = 0.5 + depth * 0.35 + (phase == "up" and 0.3 or 0)
		-- mist puffs only inside the clouds
		local inCloud = y < deckY + 30
		local mcol = C(236, 222, 196):Lerp(C(110, 62, 38), depth)
		for _, m in ipairs(mist) do
			local mp = pos + m.off
			if mp.Y > pos.Y + 230 then
				m.off = V(math.random(-180, 180), -220, math.random(-180, 180))
			elseif mp.Y < pos.Y - 230 then
				m.off = V(math.random(-180, 180), 220, math.random(-180, 180))
			end
			m.p.Position = pos + m.off
			m.p.Color = mcol
			m.p.Transparency = inCloud and 0.55 or 1
		end
		-- lightning, more of it the deeper you are
		nextFlash = nextFlash - dt
		if nextFlash <= 0 then
			nextFlash = (2.2 - depth * 1.7) * (0.5 + math.random())
			local dir = V(math.random() - 0.5, (math.random() - 0.6) * 0.6, math.random() - 0.5).Unit
			strikeAt(pos + dir * math.random(90, 260), math.random(90, 180))
		end
		-- the camera: watch the capsule fall, then look out of its window
		yaw = yaw + dt * (0.18 + depth * 0.25)
		local look = V(math.cos(yaw), phase == "up" and 0.35 or -0.45, math.sin(yaw)).Unit
		local amp = (0.004 + depth * 0.03) * (phase == "up" and 1.6 or 1)
		local jig = CFrame.Angles((math.random() - 0.5) * amp, (math.random() - 0.5) * amp, (math.random() - 0.5) * amp)
		if phase == "drop" then
			cam.CFrame = CFrame.lookAt(pos + V(34, 26, 34), pos)
		else
			local eye = pos + V(0, 1.5, 0) + V(look.X, 0, look.Z).Unit * 6
			cam.CFrame = CFrame.lookAt(eye, eye + look) * jig
		end
	end
	-- back on the station
	conn:Disconnect()
	wind:Destroy()
	for _, m in ipairs(mist) do
		m.p:Destroy()
	end
	if cap then
		cap:Destroy()
	end
	if orig then
		for _, d in ipairs(orig:GetDescendants()) do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 0
			end
		end
	end
	if atmo and saved.dens then
		atmo.Density, atmo.Color, atmo.Decay, atmo.Haze = saved.dens, saved.col, saved.dec, saved.haze
	end
	Lighting.Brightness, Lighting.OutdoorAmbient = saved.bright, saved.amb
	if cc and saved.tint then
		cc.TintColor = saved.tint
	end
	hud:Destroy()
	skipHint:Destroy()
	glass:Destroy()
	if hrp.Parent then
		hrp.Anchored = false
	end
	cam.CameraType = Enum.CameraType.Custom
	cam.CameraSubject = hum
	diving = false
	if onJupiter() then
		toast("😮‍💨 Safe! True story: in 1995 a real probe dived into Jupiter and lasted about an hour before the heat and pressure crushed it.", C(200, 240, 200), 9)
	end
end

------------------------------------------------------------------
-- 🔴 MARS: dust devils and dust storms (both really happen on Mars)
------------------------------------------------------------------
local function onMars()
	return player:GetAttribute("Zone") == "space" and player:GetAttribute("Planet") == "mars"
end
local DUST = "rbxasset://textures/particles/smoke_main.dds"
local devils = {}
local storming = false

local function dustEmitter(parent, rate)
	local e = Instance.new("ParticleEmitter")
	e.Texture = DUST
	e.Color = ColorSequence.new(C(200, 124, 82), C(150, 84, 54))
	e.LightEmission = 0
	e.Rate = rate
	e.Parent = parent
	return e
end

local function makeDevil(at)
	local p = fx(V(7, 2, 7), at, C(255, 255, 255), Enum.Material.SmoothPlastic, 1)
	local e = dustEmitter(p, 45)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 13) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.7, 0.6), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(3, 4.5)
	e.Speed = NumberRange.new(10, 16)
	e.SpreadAngle = Vector2.new(10, 10)
	e.Acceleration = V(0, 3, 0)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(150, 300)
	e.EmissionDirection = Enum.NormalId.Top
	return { part = p, pos = at, target = at }
end

local function marsStep(dt)
	local c = workspace:GetAttribute("MarsCenter")
	if not onMars() or typeof(c) ~= "Vector3" then
		for _, d in ipairs(devils) do
			d.part:Destroy()
		end
		table.clear(devils)
		return
	end
	local function spot()
		local a, r = math.random() * math.pi * 2, 90 + math.random() * 330
		return c + V(math.cos(a) * r, 1, math.sin(a) * r)
	end
	while #devils < 3 do
		table.insert(devils, makeDevil(spot()))
	end
	for _, d in ipairs(devils) do
		local to = d.target - d.pos
		if to.Magnitude < 4 then
			d.target = spot()
		else
			d.pos = d.pos + to.Unit * math.min(to.Magnitude, 9 * dt) + V(math.random() - 0.5, 0, math.random() - 0.5) * dt * 6
			d.part.Position = d.pos
		end
	end
end

local function dustStorm()
	if storming then
		return
	end
	storming = true
	toast("🌪️ A MARTIAN DUST STORM is rolling in! On Mars some dust storms cover the whole planet for weeks.", C(255, 170, 120), 8)
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	local cam = workspace.CurrentCamera
	local cloud = fx(V(160, 50, 160), cam.CFrame.Position, C(255, 255, 255), Enum.Material.SmoothPlastic, 1)
	local e = dustEmitter(cloud, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 6), NumberSequenceKeypoint.new(1, 18) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(1.5, 2.5)
	e.Speed = NumberRange.new(45, 70)
	e.EmissionDirection = Enum.NormalId.Left
	e.SpreadAngle = Vector2.new(8, 8)
	e.Rotation = NumberRange.new(0, 360)
	local wind = sfx(WIND, 0.05, 0.45, true)
	local tweens = {}
	local function go(t, dens, haze, col)
		for _, tw in ipairs(tweens) do
			tw:Cancel()
		end
		table.clear(tweens)
		if atmo then
			local tw = TweenService:Create(atmo, TweenInfo.new(t), { Density = dens, Haze = haze, Color = col })
			tw:Play()
			table.insert(tweens, tw)
		end
		local tw2 = TweenService:Create(wind, TweenInfo.new(t), { Volume = dens > 0.5 and 0.6 or 0.05 })
		tw2:Play()
		table.insert(tweens, tw2)
	end
	local saved = atmo and { atmo.Density, atmo.Haze, atmo.Color }
	go(5, 0.78, 3.6, C(176, 100, 62))
	local t0 = os.clock()
	while os.clock() - t0 < 32 and onMars() do
		local k = os.clock() - t0
		e.Rate = (k < 26) and math.min(k * 30, 160) or math.max(0, 160 - (k - 26) * 40)
		cloud.Position = workspace.CurrentCamera.CFrame.Position + V(60, 0, 0)
		if k > 24 and saved and not e:GetAttribute("Clearing") then
			e:SetAttribute("Clearing", true)
			go(6, saved[1], saved[2], saved[3])
		end
		task.wait(0.05)
	end
	for _, tw in ipairs(tweens) do
		tw:Cancel() -- (if you flew away mid-storm, the new place's sky is set by ClientMain)
	end
	if onMars() and atmo and saved then
		atmo.Density, atmo.Haze, atmo.Color = saved[1], saved[2], saved[3]
		toast("🌤️ The dust storm has passed.", C(255, 210, 170), 4)
	end
	wind:Destroy()
	cloud:Destroy()
	storming = false
end

------------------------------------------------------------------
-- ambience while you're at Jupiter (and Mars)
------------------------------------------------------------------
function JFX.init(screenGui)
	gui = screenGui
	RunService.Heartbeat:Connect(function(dt)
		pcall(marsStep, math.min(dt, 0.1))
	end)
	task.spawn(function()
		while true do
			task.wait(80 + math.random() * 70)
			if onMars() then
				pcall(dustStorm)
			end
		end
	end)
	player:GetAttributeChangedSignal("Planet"):Connect(function()
		task.delay(2.5, function()
			if onMars() then
				toast("🔴 You're on MARS! Low gravity, rusty red dust and dust devils swirling over the dunes. Fly the 🚁 Mars Copter from the landing pad!", C(255, 190, 150), 9)
			end
		end)
	end)
	local windLoop = nil
	local function arrive()
		if onJupiter() then
			if not windLoop then
				windLoop = sfx(WIND, 0.12, 0.3, true)
			end
			task.delay(2.5, function()
				if onJupiter() then
					toast("🪐 You're floating above Jupiter's clouds. There's no ground below… only storms, all the way down. (You feel heavy: gravity is 2.5× Earth's!)", C(255, 215, 170), 9)
					sfx(THUNDER, 0.9, 0.18)
				end
			end)
		elseif windLoop then
			windLoop:Destroy()
			windLoop = nil
		end
	end
	player:GetAttributeChangedSignal("Planet"):Connect(arrive)
	player:GetAttributeChangedSignal("Zone"):Connect(arrive)
	task.defer(arrive)
	-- moving things: the Red Spot spins, thrusters flicker, auroras ripple, lost probe blinks
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc = acc + dt
		if acc < 1 / 30 or not onJupiter() then
			return
		end
		acc = 0
		local c = parts()
		if not (c and c.pc) then
			return
		end
		local t = os.clock()
		for _, st in ipairs(c.swirl) do
			local th = st:GetAttribute("T0") + st:GetAttribute("Spd") * t
			local A, B = st:GetAttribute("A"), st:GetAttribute("B")
			local cx, cz, lift = st:GetAttribute("CX"), st:GetAttribute("CZ"), st:GetAttribute("Lift")
			local p1, up = onDeck(c, cx + A * math.cos(th), cz + B * math.sin(th), lift)
			local p2 = onDeck(c, cx + A * math.cos(th + 0.02), cz + B * math.sin(th + 0.02), lift)
			st.CFrame = CFrame.lookAt(p1, p2, up)
		end
		for _, fl in ipairs(c.flames) do
			fl.Size = V(7, 13 + math.random() * 6, 7)
			fl.Transparency = 0.15 + math.random() * 0.25
		end
		for i, a in ipairs(c.aurora) do
			a.Transparency = 0.62 + 0.22 * math.sin(t * 0.6 + i * 0.9)
		end
		for _, b in ipairs(c.blink) do
			b.Transparency = ((t + b.Position.X % 1) % 2.4 < 0.3) and 0 or 0.9
		end
	end)
	-- lightning flickers in the storm clouds
	task.spawn(function()
		while true do
			task.wait(1.5 + math.random() * 4)
			if onJupiter() and not diving then
				pcall(randomStrike)
			end
		end
	end)
	-- now and then something spooky happens… plus the crackle of the radiation counter
	task.spawn(function()
		while true do
			task.wait(45 + math.random() * 50)
			local c = parts()
			if onJupiter() and not diving and c then
				pcall(EVENTS[math.random(1, #EVENTS)], c)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(6 + math.random() * 10)
			if onJupiter() and not diving then
				for _ = 1, math.random(3, 9) do
					sfx(THUNDER, 0.06, 3.5 + math.random())
					task.wait(0.05 + math.random() * 0.25)
				end
			end
		end
	end)
end

return JFX
