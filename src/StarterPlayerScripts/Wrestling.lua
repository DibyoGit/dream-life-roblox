--!nocheck
-- Wrestling (ModuleScript)
-- MEGA SLAM LIVE in New York's arena, played on your own screen from a ringside seat:
-- lights out + fog + lightning for THE PHANTOM, fireworks for BLAZE THUNDER, then a match with
-- punches, a clothesline, a body slam, near-falls, a finisher and the 1-2-3. (Made-up wrestlers and show.)
-- Entrance music comes from music.txt: entrance_dark, entrance_hero (and "arena" while you're inside).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB
local Music = require(script.Parent:WaitForChild("Music"))

local W = {}
local running = false
local skip = false

local LOOKS = {
	phantom = { name = "THE PHANTOM", skin = C(222, 202, 186), shirt = C(22, 22, 26), pants = C(18, 18, 22), accent = C(130, 70, 220), scale = 1.35, finisher = "SHADOW SLAM" },
	blaze = { name = "BLAZE THUNDER", skin = C(212, 160, 118), shirt = C(255, 122, 20), pants = C(60, 95, 165), accent = C(40, 200, 90), scale = 1.25, finisher = "THUNDER DROP" },
	ref = { name = "REFEREE", skin = C(232, 194, 160), shirt = C(240, 240, 240), pants = C(25, 25, 28), scale = 1 },
}

------------------------------------------------------------------
-- bodies
------------------------------------------------------------------
local function part(parent, size, color, mat, shape)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Size, p.Color, p.Material = size, color, mat or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function makeWrestler(parent, kind)
	local L = LOOKS[kind]
	local s = L.scale
	local m = Instance.new("Model")
	m.Name = L.name
	m.Parent = parent
	local w = { kind = kind, s = s, look = L, extras = {} }
	w.torso = part(m, V(2, 2, 1) * s, L.shirt)
	w.head = part(m, V(1.25, 1.25, 1.25) * s, L.skin, nil, Enum.PartType.Ball)
	local face = Instance.new("Decal")
	face.Texture = "rbxasset://textures/face.png"
	face.Face = Enum.NormalId.Front
	face.Parent = w.head
	w.armL = part(m, V(1, 2, 1) * s, L.skin)
	w.armR = part(m, V(1, 2, 1) * s, L.skin)
	w.legL = part(m, V(1, 2, 1) * s, L.pants)
	w.legR = part(m, V(1, 2, 1) * s, L.pants)
	local function extra(on, size, off, color, mat, shape)
		local p = part(m, size * s, color, mat, shape)
		table.insert(w.extras, { p, on, off })
		return p
	end
	local function S(x, y, z)
		return CFrame.new(x * s, y * s, z * s)
	end
	if kind == "phantom" then
		-- wide-brimmed black hat, long black hair, long leather coat, purple gloves
		extra("head", V(0.15, 2.7, 2.7), S(0, 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)), C(15, 15, 18), Enum.Material.Fabric, Enum.PartType.Cylinder)
		extra("head", V(1, 1.35, 1.35), S(0, 0.95, 0) * CFrame.Angles(0, 0, math.rad(90)), C(15, 15, 18), Enum.Material.Fabric, Enum.PartType.Cylinder)
		extra("head", V(1.35, 1.8, 0.4), S(0, -0.4, 0.5), C(12, 12, 14), Enum.Material.Fabric)
		extra("torso", V(2.3, 3.6, 1.25), S(0, -0.75, 0.05), C(14, 14, 16), Enum.Material.Leather)
		extra("armL", V(1.1, 1.6, 1.1), S(0, 0.15, 0), C(14, 14, 16), Enum.Material.Leather)
		extra("armR", V(1.1, 1.6, 1.1), S(0, 0.15, 0), C(14, 14, 16), Enum.Material.Leather)
		extra("armL", V(1.06, 0.5, 1.06), S(0, -0.8, 0), L.accent, Enum.Material.Fabric)
		extra("armR", V(1.06, 0.5, 1.06), S(0, -0.8, 0), L.accent, Enum.Material.Fabric)
		extra("legL", V(1.06, 0.6, 1.2), S(0, -0.75, -0.1), C(10, 10, 10), Enum.Material.Leather)
		extra("legR", V(1.06, 0.6, 1.2), S(0, -0.75, -0.1), C(10, 10, 10), Enum.Material.Leather)
	elseif kind == "blaze" then
		-- orange cap, bright shirt with a lightning bolt, jean shorts, green wristbands, white trainers
		extra("head", V(1.32, 0.45, 1.32), S(0, 0.5, 0), L.shirt, Enum.Material.Fabric)
		extra("head", V(1.1, 0.15, 0.8), S(0, 0.32, -0.85), L.shirt, Enum.Material.Fabric)
		extra("armL", V(1.06, 0.35, 1.06), S(0, -0.55, 0), L.accent, Enum.Material.Fabric)
		extra("armR", V(1.06, 0.35, 1.06), S(0, -0.55, 0), L.accent, Enum.Material.Fabric)
		extra("armL", V(1.04, 0.7, 1.04), S(0, 0.65, 0), L.shirt, Enum.Material.Fabric)
		extra("armR", V(1.04, 0.7, 1.04), S(0, 0.65, 0), L.shirt, Enum.Material.Fabric)
		extra("legL", V(1.03, 0.9, 1.03), S(0, -0.5, 0), L.skin)
		extra("legR", V(1.03, 0.9, 1.03), S(0, -0.5, 0), L.skin)
		extra("legL", V(1.08, 0.4, 1.25), S(0, -0.85, -0.1), C(245, 245, 245), Enum.Material.Fabric)
		extra("legR", V(1.08, 0.4, 1.25), S(0, -0.85, -0.1), C(245, 245, 245), Enum.Material.Fabric)
		local bolt = Instance.new("SurfaceGui")
		bolt.Face = Enum.NormalId.Front
		bolt.CanvasSize = Vector2.new(100, 100)
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = "⚡"
		t.TextScaled = true
		t.Parent = bolt
		bolt.Parent = w.torso
	else
		for _, y in ipairs({ -0.6, -0.1, 0.4 }) do
			extra("torso", V(2.03, 0.25, 1.03), S(0, y, 0), C(20, 20, 22))
		end
	end
	return w
end

local SLOTS = { torso = "torso", head = "head", armL = "armL", armR = "armR", legL = "legL", legR = "legR" }
-- place a wrestler: cf = feet, facing -Z; p = joint angles in radians
local function pose(w, cf, p)
	p = p or {}
	local s = w.s
	local hip = cf * CFrame.new(0, 2 * s, 0)
	local torso = hip * CFrame.Angles(p.lean or 0, 0, p.tilt or 0) * CFrame.new(0, 1 * s, 0)
	w.torso.CFrame = torso
	w.head.CFrame = torso * CFrame.new(0, 1.62 * s, 0)
	for _, side in ipairs({ -1, 1 }) do
		local arm = side < 0 and w.armL or w.armR
		local a = (side < 0 and p.armL or p.armR) or 0
		local out = (side < 0 and p.outL or p.outR) or 0.08
		arm.CFrame = torso * CFrame.new(side * 1.5 * s, 0.75 * s, 0) * CFrame.Angles(a, 0, side * out) * CFrame.new(0, -0.75 * s, 0)
		local leg = side < 0 and w.legL or w.legR
		local la = (side < 0 and p.legL or p.legR) or 0
		leg.CFrame = hip * CFrame.new(side * 0.5 * s, 0, 0) * CFrame.Angles(la, 0, side * (p.spread or 0)) * CFrame.new(0, -1 * s, 0)
	end
	for _, e in ipairs(w.extras) do
		e[1].CFrame = w[SLOTS[e[2]]].CFrame * e[3]
	end
	w.cf = cf
end
-- lying on the back (head toward the cf's -Z)
local function lieCf(pos, yaw, s, faceDown)
	return CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0.5 * s, 0) * CFrame.Angles(faceDown and -math.pi / 2 or math.pi / 2, 0, 0) * CFrame.new(0, -2 * s, 0)
end

------------------------------------------------------------------
-- timing helpers (everything is skippable)
------------------------------------------------------------------
local function run(dur, fn)
	if skip then
		fn(1)
		return
	end
	local t0 = os.clock()
	while true do
		local t = math.min(1, (os.clock() - t0) / dur)
		fn(t)
		if t >= 1 or skip then
			break
		end
		RunService.RenderStepped:Wait()
	end
end
local function hold(d)
	run(d, function() end)
end
local function ease(t)
	return t * t * (3 - 2 * t)
end

local function sound(id, parent, vol, speed)
	if skip then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol or 0.8
	s.PlaybackSpeed = speed or 1
	s.Parent = parent or workspace
	s:Play()
	task.delay(4, function()
		s:Destroy()
	end)
	return s
end
local THUD = "rbxasset://sounds/action_jump_land.mp3"
local CRUNCH = "rbxasset://sounds/collide.wav"
local BELL = "rbxasset://sounds/electronicpingshort.wav"

------------------------------------------------------------------
-- the show
------------------------------------------------------------------
function W.play(info)
	if running or not (info and info.cf and info.folder) then
		return
	end
	running, skip = true, false
	local A = info.cf
	local folder = info.folder
	local cam = workspace.CurrentCamera
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local oldWalk, oldJump = hum and hum.WalkSpeed, hum and hum.JumpPower
	if hum then
		hum.WalkSpeed, hum.JumpPower = 0, 0
	end
	local stage = Instance.new("Folder")
	stage.Name = "WrestlingShow"
	stage.Parent = workspace

	-- screen overlay: captions, names, the count, a skip button
	local gui = Instance.new("ScreenGui")
	gui.Name = "WrestlingShowGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 40
	gui.Parent = player:WaitForChild("PlayerGui")
	local function label(props)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.FredokaOne
		t.TextColor3 = C(255, 255, 255)
		t.TextStrokeTransparency = 0.2
		t.TextScaled = true
		for k, v in pairs(props) do
			t[k] = v
		end
		t.Parent = gui
		return t
	end
	for _, y in ipairs({ 0, 0.9 }) do
		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = C(0, 0, 0)
		bar.BorderSizePixel = 0
		bar.Size = UDim2.new(1, 0, 0.1, 0)
		bar.Position = UDim2.fromScale(0, y)
		bar.Parent = gui
	end
	local caption = label({ AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.905), Size = UDim2.new(0.8, 0, 0.065, 0), Text = "" })
	local big = label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.new(0.7, 0, 0.18, 0), Text = "", TextColor3 = C(255, 215, 60) })
	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = C(255, 255, 255)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = 5
	flash.Parent = gui
	local skipBtn = Instance.new("TextButton")
	skipBtn.AnchorPoint = Vector2.new(1, 0)
	skipBtn.Position = UDim2.new(1, -16, 0.015, 0)
	skipBtn.Size = UDim2.fromOffset(190, 44)
	skipBtn.BackgroundColor3 = C(30, 30, 40)
	skipBtn.TextColor3 = C(255, 255, 255)
	skipBtn.Font = Enum.Font.FredokaOne
	skipBtn.TextSize = 20
	skipBtn.Text = "Leave show ⏭ (B)"
	skipBtn.Parent = gui
	Instance.new("UICorner", skipBtn).CornerRadius = UDim.new(0, 12)
	skipBtn.Activated:Connect(function()
		skip = true
	end)
	local inputConn = UIS.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.Backspace then
			skip = true
		end
	end)
	local function say(text)
		caption.Text = text
	end
	local function shout(text, color)
		big.Text = text
		big.TextColor3 = color or C(255, 215, 60)
		big.TextTransparency = 0
		big.TextStrokeTransparency = 0.2
	end
	local function doFlash(strength)
		if skip then
			return
		end
		flash.BackgroundTransparency = 1 - (strength or 0.8)
		TweenService:Create(flash, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
	end

	-- the arena's lights, screen and pyro (changed on this screen only)
	local arenaLights, stageLights, pyros = {}, {}, {}
	local screenText
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("SpotLight") and d.Parent then
			if d.Parent.Name == "ArenaLight" then
				table.insert(arenaLights, d)
			elseif d.Parent.Name == "StageLight" then
				table.insert(stageLights, d)
			end
		elseif d:IsA("BasePart") and d.Name == "Pyro" then
			table.insert(pyros, d)
		elseif d:IsA("TextLabel") and d.Name == "Text" and d:FindFirstAncestor("MegaScreen") then
			screenText = d
		end
	end
	local oldScreen = screenText and screenText.Text
	local function arenaLightsOn(on)
		for _, l in ipairs(arenaLights) do
			l.Enabled = on
		end
	end
	local function stageColor(col, bright)
		for _, l in ipairs(stageLights) do
			l.Color, l.Brightness = col, bright or 4
		end
	end
	local function screen(text, color)
		if screenText then
			screenText.Text = text
			screenText.TextColor3 = color or C(255, 220, 80)
		end
	end
	local emitters = {}
	local function emitter(parentPart, props)
		local e = Instance.new("ParticleEmitter")
		for k, v in pairs(props) do
			e[k] = v
		end
		e.Parent = parentPart
		table.insert(emitters, e)
		return e
	end
	local function pyroBurst(col)
		if skip then
			return
		end
		for _, p in ipairs(pyros) do
			local e = emitter(p, {
				Color = ColorSequence.new(col, C(255, 255, 255)),
				LightEmission = 1, Size = NumberSequence.new(1.2, 0.2), Speed = NumberRange.new(30, 45), SpreadAngle = Vector2.new(12, 12),
				Lifetime = NumberRange.new(0.8, 1.3), Acceleration = V(0, -15, 0), Rate = 0, EmissionDirection = Enum.NormalId.Top,
			})
			e:Emit(45)
		end
		sound(THUD, pyros[1], 1, 0.6)
	end
	local function fog(on)
		for _, p in ipairs(pyros) do
			if on then
				emitter(p, {
					Name = "Fog", Color = ColorSequence.new(C(150, 120, 220)), Size = NumberSequence.new(6, 14), Transparency = NumberSequence.new(0.55, 1),
					Speed = NumberRange.new(2, 5), SpreadAngle = Vector2.new(80, 20), Lifetime = NumberRange.new(4, 6), Rate = 12, EmissionDirection = Enum.NormalId.Front,
					LightInfluence = 0.3,
				})
			else
				for _, e in ipairs(p:GetChildren()) do
					if e.Name == "Fog" then
						e.Enabled = false
					end
				end
			end
		end
	end

	-- positions (A = the arena floor; the ring's canvas is 4 studs up at local z = -8)
	local function L(x, y, z)
		return (A * CFrame.new(x, y, z)).Position
	end
	local RC = L(0, 4.3, -8)
	local function R(x, z)
		return L(x, 4.3, -8 + z)
	end
	local function facing(from, to)
		return CFrame.lookAt(from, V(to.X, from.Y, to.Z))
	end

	-- camera: a function that returns where it wants to be; smoothed every frame
	local camFn
	cam.CameraType = Enum.CameraType.Scriptable
	local camConn = RunService.RenderStepped:Connect(function()
		if camFn then
			local ok, want = pcall(camFn)
			if ok and want then
				cam.CFrame = cam.CFrame:Lerp(want, 0.12)
			end
		end
	end)
	local shakeT = 0
	local function shake()
		shakeT = os.clock()
	end
	local function withShake(cf)
		local k = math.max(0, 0.35 - (os.clock() - shakeT))
		if k > 0 then
			return cf * CFrame.new(math.random() * k * 2 - k, math.random() * k * 2 - k, 0)
		end
		return cf
	end

	local ph = makeWrestler(stage, "phantom")
	local bl = makeWrestler(stage, "blaze")
	local ref = makeWrestler(stage, "ref")
	local hidden = CFrame.new(L(0, -50, 60))
	pose(ph, hidden)
	pose(bl, hidden)
	pose(ref, facing(R(8, -6), RC))

	-- walking: legs and arms swing, moving from a to b
	local function walk(w, a, b, speed, extra)
		local dist = (b - a).Magnitude
		run(math.max(0.2, dist / speed), function(t)
			local p = a:Lerp(b, t)
			local sw = math.sin(os.clock() * speed * 1.3) * math.min(0.8, speed / 12)
			local pp = { legL = sw, legR = -sw, armL = -sw * 0.8, armR = sw * 0.8 }
			if extra then
				extra(pp, t)
			end
			local flat = (b - a) * V(1, 0, 1)
			pose(w, flat.Magnitude > 0.01 and CFrame.lookAt(p, p + flat) or w.cf.Rotation + p, pp)
		end)
	end
	local function hopIn(w)
		local a, b = L(0, 1, 5), R(0, 8)
		run(0.7, function(t)
			local p = a:Lerp(b, t) + V(0, math.sin(t * math.pi) * 3, 0)
			pose(w, CFrame.lookAt(p, p + (b - a) * V(1, 0, 1)), { legL = -0.8 * math.sin(t * math.pi), legR = 0.6, armL = 1.2, armR = 1.2 })
		end)
	end
	local function entranceCam(w, ahead)
		camFn = function()
			local cf = w.cf
			return withShake(CFrame.lookAt(cf.Position + cf.LookVector * (ahead or 16) + V(0, 4, 0), cf.Position + V(0, 4.5 * w.s, 0)))
		end
	end
	local function ringCam(radius, height, speedK)
		camFn = function()
			local a = os.clock() * (speedK or 0.12)
			local mid = (ph.cf.Position + bl.cf.Position) / 2
			return withShake(CFrame.lookAt(RC + V(math.cos(a) * radius, height, math.sin(a) * radius), mid + V(0, 3, 0)))
		end
	end

	local ok, err = pcall(function()
		---------------- intro ----------------
		camFn = function()
			return CFrame.lookAt(L(0, 22, -40), L(0, 14, 50))
		end
		cam.CFrame = camFn()
		screen("MEGA SLAM LIVE", C(255, 220, 80))
		say("🎤 Ladies and gentlemen... welcome to MEGA SLAM LIVE!")
		hold(3)

		---------------- THE PHANTOM: lights out, fog, lightning ----------------
		arenaLightsOn(false)
		stageColor(C(110, 60, 230), 0.6)
		say("🌑 The lights go out... the whole arena goes silent...")
		Music.override("entrance_dark", 40)
		fog(true)
		screen("🌑", C(170, 120, 255))
		hold(2)
		for _ = 1, 3 do
			doFlash(0.9)
			sound(CRUNCH, nil, 0.6, 0.4)
			hold(0.5)
		end
		stageColor(C(110, 60, 230), 4)
		screen("THE PHANTOM", C(190, 150, 255))
		local s0, s1 = L(0, 6, 60), L(0, 6, 44)
		pose(ph, CFrame.lookAt(s0, s1))
		entranceCam(ph, 18)
		say("🎤 Making his way to the ring... THE PHANTOM!")
		walk(ph, s0, s1, 3.5)
		walk(ph, s1, L(0, 1, 14), 4)
		walk(ph, L(0, 1, 14), L(0, 1, 5), 4)
		hopIn(ph)
		walk(ph, R(0, 8), R(-5, 0), 4)
		-- raises his arms: the lights come back on
		camFn = function()
			return CFrame.lookAt(RC + V(10, 6, -14), ph.cf.Position + V(0, 5, 0))
		end
		run(2, function(t)
			local k = ease(t)
			pose(ph, facing(R(-5, 0), R(5, 0)), { outL = 0.1 + k * 2.3, outR = 0.1 + k * 2.3 })
		end)
		arenaLightsOn(true)
		doFlash(0.6)
		fog(false)
		say("😱 The crowd can't believe it!")
		hold(1.5)

		---------------- BLAZE THUNDER: fireworks and a sprint ----------------
		Music.override("entrance_hero", 40)
		stageColor(C(255, 140, 30), 5)
		screen("⚡ BLAZE THUNDER ⚡", C(255, 160, 40))
		pose(bl, CFrame.lookAt(s0, s1))
		entranceCam(bl, 20)
		say("🎤 And his opponent... BLAZE THUNDER!")
		pyroBurst(C(255, 150, 30))
		hold(0.4)
		pyroBurst(C(60, 220, 100))
		walk(bl, s0, s1, 10)
		-- salute to the fans on the stage
		run(1.2, function(t)
			pose(bl, CFrame.lookAt(s1, s1 - (s0 - s1)), { armR = 2.7 * math.min(1, t * 3), outR = 0.5 })
		end)
		pyroBurst(C(255, 200, 40))
		walk(bl, s1, L(0, 1, 14), 16)
		walk(bl, L(0, 1, 14), L(0, 1, 5), 16)
		-- slides in under the bottom rope
		run(0.6, function(t)
			local p = L(0, 1, 5):Lerp(R(0, 7), t)
			pose(bl, lieCf(p, math.pi, bl.s, true), { armL = 2.8, armR = 2.8 })
		end)
		walk(bl, R(0, 7), R(5, 0), 8)
		run(1.2, function(t)
			pose(bl, facing(R(5, 0), R(-5, 0)), { armR = 2.7 * math.min(1, t * 3), outR = 0.4, outL = 0.3 })
		end)
		say("🔥 The fans are on their feet!")
		hold(1)

		---------------- the match ----------------
		Music.clearOverride()
		stageColor(C(40, 120, 255), 2)
		screen("THE PHANTOM  vs  BLAZE THUNDER", C(255, 255, 255))
		ringCam(28, 13)
		for _ = 1, 3 do
			sound(BELL, nil, 1, 0.55)
			hold(0.35)
		end
		say("🔔 DING DING DING! The match is ON!")
		hold(1.5)

		local winner = info.winner == "phantom" and ph or bl
		local loser = winner == ph and bl or ph
		local function stand(w, pos, target, p)
			pose(w, facing(pos, target), p)
		end
		-- circling
		run(2.5, function(t)
			local a = t * math.pi * 0.6
			local pa = RC + V(math.cos(a) * 5, 0, math.sin(a) * 5)
			local pb = RC - V(math.cos(a) * 5, 0, math.sin(a) * 5)
			local sw = math.sin(os.clock() * 6) * 0.3
			stand(ph, pa, pb, { armL = 0.9, armR = 0.9, legL = sw, legR = -sw })
			stand(bl, pb, pa, { armL = 0.9, armR = 0.9, legL = -sw, legR = sw })
		end)
		local pPos, bPos = ph.cf.Position, bl.cf.Position
		-- lock-up in the middle
		say("💪 Collar-and-elbow tie-up in the middle of the ring!")
		run(0.8, function(t)
			stand(ph, pPos:Lerp(RC + (pPos - RC).Unit * 1.6, t), bPos, { armL = 1.5, armR = 1.5, lean = -0.2 })
			stand(bl, bPos:Lerp(RC + (bPos - RC).Unit * 1.6, t), pPos, { armL = 1.5, armR = 1.5, lean = -0.2 })
		end)
		pPos, bPos = ph.cf.Position, bl.cf.Position
		run(1.6, function(t)
			local push = math.sin(t * math.pi * 3) * 0.8
			local dir = (bPos - pPos).Unit
			stand(ph, pPos + dir * push, bPos, { armL = 1.5, armR = 1.5, lean = -0.3 })
			stand(bl, bPos + dir * push, pPos, { armL = 1.5, armR = 1.5, lean = -0.3 })
		end)

		-- punches: the loser lands three, then the winner fires back
		local function punches(att, def, n, word)
			local ap, dp = att.cf.Position, def.cf.Position
			for i = 1, n do
				run(0.32, function(t)
					local k = math.sin(t * math.pi)
					stand(att, ap, dp, { armR = i % 2 == 1 and 1.6 * k or 0.5, armL = i % 2 == 0 and 1.6 * k or 0.5, lean = -0.25 * k })
					stand(def, dp, ap, { lean = 0.35 * k, armL = 0.4, armR = 0.4 })
				end)
				sound(CRUNCH, nil, 0.5, 1.4)
				say(word .. string.rep("!", i))
				if i == n then
					shake()
				end
			end
		end
		punches(loser, winner, 3, "👊 " .. loser.look.name .. " with right hands")
		punches(winner, loser, 3, "👊 " .. winner.look.name .. " fires back")

		-- Irish whip into the ropes and a big clothesline
		say("🌀 Whipped into the ropes...")
		local wp = winner.cf.Position
		local lp = loser.cf.Position
		local ropeDir = (lp - wp) * V(1, 0, 1)
		ropeDir = ropeDir.Magnitude > 0.1 and ropeDir.Unit or V(1, 0, 0)
		local ropePt = RC + ropeDir * 9.6
		walk(loser, lp, ropePt, 14)
		walk(loser, ropePt, wp + ropeDir * 1.5, 14)
		run(0.25, function(t)
			stand(winner, wp, ropePt, { outR = 0.1 + t * 1.5, armR = 0.2 })
		end)
		sound(THUD, nil, 1, 0.8)
		shake()
		say("💥 CLOTHESLINE!! " .. loser.look.name .. " is flattened!")
		local down = wp + ropeDir * 3
		run(0.4, function(t)
			pose(loser, lieCf(down, math.atan2(ropeDir.X, ropeDir.Z), loser.s), { armL = 0.4, armR = 0.4 })
		end)
		ringCam(18, 8, 0.2)
		hold(1.4)
		-- he gets up, and slams the winner!
		stand(loser, down, wp, {})
		say("😮 He's back up — and he lifts " .. winner.look.name .. " up high!")
		local up = (wp + down) / 2
		run(0.9, function(t)
			stand(loser, down, wp, { armL = 2.9 * t, armR = 2.9 * t })
			local h = math.sin(t * math.pi / 2) * 6.5 * loser.s
			pose(winner, CFrame.lookAt(up + V(0, h, 0), up + V(0, h, 0) + (wp - down)) * CFrame.Angles(math.pi / 2 * t, 0, 0), { armL = 0.4, armR = 0.4 })
		end)
		hold(0.5)
		run(0.25, function(t)
			local h = (1 - t) * 6.5 * loser.s
			pose(winner, CFrame.lookAt(up + V(0, h, 0), up + V(0, h, 0) + (wp - down)) * CFrame.Angles(math.pi / 2, 0, 0))
		end)
		pose(winner, lieCf(up, math.atan2(ropeDir.X, ropeDir.Z), winner.s))
		sound(THUD, nil, 1, 0.6)
		shake()
		say("💥 BODY SLAM!!")
		hold(0.8)

		-- cover: 1... 2... KICK OUT!
		local function count(n, final)
			ref.cf = ref.cf or CFrame.new(RC)
			local rp = up + V(3, 0, 2)
			for i = 1, n do
				run(0.45, function(t)
					local k = math.sin(t * math.pi)
					pose(ref, lieCf(rp, 0, 1, true) * CFrame.new(0, 0, 0), { armR = 3 - k * 1.6 })
				end)
				sound(THUD, nil, 0.6, 1.3)
				shout(tostring(i), i == 3 and C(255, 60, 60) or C(255, 215, 60))
				hold(0.35)
			end
			if not final then
				shout("KICK OUT!", C(120, 220, 255))
			end
		end
		say("🖐️ The cover...")
		pose(loser, lieCf(up + V(0, 0.9 * loser.s, 0), math.atan2(ropeDir.X, ropeDir.Z) + math.pi / 2, loser.s, true))
		ringCam(14, 7, 0.25)
		count(2, false)
		-- winner kicks out: the loser rolls off
		pose(loser, lieCf(up + V(2.5, 0, 0), 0, loser.s))
		say("😱 KICKED OUT AT TWO!!")
		hold(1.2)
		big.Text = ""
		stand(ref, up + V(5, 0, 3), up, {})

		-- the comeback and the finisher
		stand(winner, up, up + V(0, 0, -3), {})
		stand(loser, up + V(3, 0, 0), up, {})
		say("⚡ " .. winner.look.name .. " is fired up!")
		run(1.2, function(t)
			stand(winner, up, up + V(3, 0, 0), { outL = 1.6, outR = 1.6, lean = math.sin(t * math.pi * 4) * 0.1 })
		end)
		local fA, fB = up, up + V(3, 0, 0)
		ringCam(16, 7, 0.08)
		if winner == ph then
			-- SHADOW SLAM: by the throat, up high... and DOWN
			say("🌑 He grabs him by the throat...")
			run(0.6, function(t)
				stand(ph, fA, fB, { armR = 1.6 + t * 0.4 })
			end)
			run(1, function(t)
				local h = ease(t) * 4.5
				stand(ph, fA, fB, { armR = 2 + t * 0.9 })
				pose(bl, facing(fB + V(0, h, 0), fA), { legL = 0.3 * math.sin(os.clock() * 20), legR = -0.3 * math.sin(os.clock() * 20), armL = 1.2, armR = 1.2 })
			end)
			hold(0.3)
			run(0.22, function(t)
				pose(bl, lieCf(fB + V(0, (1 - t) * 5, 0), math.atan2((fB - fA).X, (fB - fA).Z), bl.s))
			end)
		else
			-- THUNDER DROP: up across the shoulders, a spin, and a slam
			say("⚡ Up on the shoulders...")
			run(1, function(t)
				stand(bl, fA, fB, { armL = 2.8, armR = 2.8 })
				local p = fA + V(0, ease(t) * 5.6 * bl.s, 0)
				pose(ph, CFrame.lookAt(p, p + V(1, 0, 0)) * CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.pi / 2) * CFrame.new(0, -2 * ph.s, 0))
			end)
			run(1.2, function(t)
				local yaw = t * math.pi * 2
				local cf = CFrame.new(fA) * CFrame.Angles(0, yaw, 0)
				pose(bl, cf, { armL = 2.8, armR = 2.8 })
				local p = fA + V(0, 5.6 * bl.s, 0)
				pose(ph, CFrame.new(p) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, math.pi / 2) * CFrame.new(0, -2 * ph.s, 0))
			end)
			run(0.25, function(t)
				pose(ph, lieCf(fB + V(0, (1 - t) * 5, 0), 0, ph.s))
			end)
		end
		sound(THUD, nil, 1, 0.5)
		sound(CRUNCH, nil, 0.8, 0.7)
		shake()
		doFlash(0.5)
		shout(winner.look.finisher .. "!!!", winner.look.accent)
		say("💥💥 " .. winner.look.finisher .. "!!! WHAT A MOVE!")
		hold(1.4)
		big.Text = ""
		-- the pin: 1, 2, 3!
		say("🖐️ The cover... this could be it...")
		local lpos = fB
		pose(winner, lieCf(lpos + V(0, 0.9 * winner.s, 0), math.pi / 2, winner.s, true))
		up = lpos
		ringCam(13, 6, 0.3)
		count(3, true)
		for _ = 1, 3 do
			sound(BELL, nil, 1, 0.55)
			hold(0.3)
		end

		---------------- the winner celebrates ----------------
		Music.override(winner == ph and "entrance_dark" or "entrance_hero", 25)
		shout("🏆 WINNER: " .. winner.look.name, winner.look.accent)
		screen("🏆 " .. winner.look.name, winner.look.accent)
		say("🎤 Here is your winner... " .. winner.look.name .. "!!!")
		local corner = RC + (A.RightVector * 10 + A.LookVector * -10) * V(1, 0, 1)
		walk(winner, lpos, RC + (corner - RC) * 0.8, 6)
		run(0.6, function(t)
			local p = (RC + (corner - RC) * 0.8):Lerp(corner + V(0, 3.2, 0), t)
			pose(winner, facing(p, RC + (corner - RC) * 3), { legL = 0.5 * math.sin(t * math.pi) })
		end)
		camFn = function()
			return CFrame.lookAt(corner + (corner - RC).Unit * 16 + V(0, 4, 0), corner + V(0, 7, 0))
		end
		stageColor(winner.look.accent, 5)
		for i = 1, 3 do
			pyroBurst(i % 2 == 0 and C(255, 255, 255) or winner.look.accent)
			run(0.9, function(t)
				local k = math.sin(t * math.pi)
				pose(winner, facing(corner + V(0, 3.2, 0), RC + (corner - RC) * 3), { outL = 1.5 + k, outR = 1.5 + k, armR = winner == bl and 0.6 * k or 0 })
			end)
		end
		-- confetti from the roof
		local roofP = Instance.new("Part")
		roofP.Anchored, roofP.CanCollide, roofP.Transparency = true, false, 1
		roofP.Size = V(30, 1, 30)
		roofP.CFrame = CFrame.new(RC + V(0, 30, 0))
		roofP.Parent = stage
		local conf = emitter(roofP, {
			Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C(255, 60, 60)), ColorSequenceKeypoint.new(0.5, C(255, 220, 40)), ColorSequenceKeypoint.new(1, C(60, 140, 255)) }),
			Size = NumberSequence.new(0.35), Speed = NumberRange.new(2, 4), Lifetime = NumberRange.new(5, 7), Rate = 140,
			EmissionDirection = Enum.NormalId.Bottom, Acceleration = V(0, -4, 0), RotSpeed = NumberRange.new(-200, 200), SpreadAngle = Vector2.new(60, 60),
		})
		say("🎉 What a night at MEGA SLAM LIVE!")
		hold(4)
		conf.Enabled = false
	end)
	if not ok then
		warn("[Wrestling] show stopped: " .. tostring(err))
	end

	-- tidy up: lights, screen, music, camera, controls
	running = false
	inputConn:Disconnect()
	camConn:Disconnect()
	camFn = nil
	arenaLightsOn(true)
	stageColor(C(130, 90, 255), 3)
	screen(oldScreen or "MEGA SLAM LIVE")
	fog(false)
	for _, e in ipairs(emitters) do
		if e.Parent then
			e:Destroy()
		end
	end
	Music.clearOverride()
	stage:Destroy()
	gui:Destroy()
	cam.CameraType = Enum.CameraType.Custom
	if hum and hum.Parent then
		hum.WalkSpeed, hum.JumpPower = oldWalk or 16, oldJump or 50
	end
end

return W
