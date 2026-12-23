--!nocheck
-- BeijingFX (ModuleScript): Beijing on YOUR screen
-- * kites dancing in the wind over Tiananmen Square and the Temple of Heaven (tag BjKite)
-- * the prayer wheels at the Lama Temple slowly turning (tag BjWheel)
-- * the Great Wall TOBOGGAN: whizz down the metal track (gravity does the work: brake or go faster)
-- * the DRAGON BOAT ride round Kunming Lake at the Summer Palace, with rowers and a drummer
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local CAS = game:GetService("ContextActionService")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB
local FONT = Enum.Font.GothamBold
local SPLASH = "rbxasset://sounds/impact_water.mp3"
local SWOOSH = "rbxasset://sounds/swoosh.wav"

local BJ = {}
local gui, Action = nil, nil
local riding = false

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

local function blob(parent, size, cf, color, mat)
	local p = part(parent, size, cf, color, mat)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	return p
end

local function sound(id, vol, speed)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol or 0.6
	s.PlaybackSpeed = speed or 1
	s.Parent = SoundService
	s:Play()
	game:GetService("Debris"):AddItem(s, 6)
end

local fxFolder = nil
local function fx()
	if not (fxFolder and fxFolder.Parent) then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "BeijingFX"
		fxFolder.Parent = workspace
	end
	return fxFolder
end

local function caption(text, col, secs)
	if not gui then
		return
	end
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Position = UDim2.new(0.5, 0, 0.16, 0)
	l.Size = UDim2.fromOffset(560, 64)
	l.BackgroundColor3 = C(70, 12, 10)
	l.BackgroundTransparency = 0.25
	l.TextColor3 = col or C(255, 230, 170)
	l.Font = FONT
	l.TextSize = 24
	l.TextWrapped = true
	l.Text = text
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 14)
	cr.Parent = l
	local st = Instance.new("UIStroke")
	st.Color = C(230, 180, 60)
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

-- the speed box on the right of the screen
local function speedUI()
	local fr = Instance.new("Frame")
	fr.AnchorPoint = Vector2.new(1, 0.5)
	fr.Position = UDim2.new(1, -14, 0.5, 0)
	fr.Size = UDim2.fromOffset(150, 112)
	fr.BackgroundColor3 = C(60, 14, 12)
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
		b.BackgroundColor3 = C(170, 40, 30)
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
	hint.TextColor3 = C(240, 210, 190)
	hint.Text = "Q / E · L1 / R1"
	hint.Parent = fr
	return fr, lab, minus, plus
end

------------------------------------------------------------------
-- the vehicles (built on your screen only)
------------------------------------------------------------------
-- a toboggan sled: a red plastic seat on runners, with a brake stick
local function makeSled(parent)
	local m = Instance.new("Model")
	m.Name = "Toboggan"
	part(m, V(2.2, 0.4, 3.6), CFrame.new(0, 0.3, 0), C(200, 30, 30))
	part(m, V(2.2, 1.2, 0.3), CFrame.new(0, 1, 1.7), C(200, 30, 30))
	part(m, V(2, 0.6, 0.8), CFrame.new(0, 0.6, -1.7) * CFrame.Angles(math.rad(-30), 0, 0), C(200, 30, 30))
	for _, sx in ipairs({ -1, 1 }) do
		part(m, V(0.2, 0.2, 3.8), CFrame.new(sx * 0.9, 0.05, 0), C(60, 60, 65), Enum.Material.Metal)
	end
	part(m, V(0.2, 1.6, 0.2), CFrame.new(0, 1.1, -0.9) * CFrame.Angles(math.rad(-25), 0, 0), C(40, 40, 45), Enum.Material.Metal) -- the brake stick
	part(m, V(0.9, 0.25, 0.25), CFrame.new(0, 1.85, -1.25), C(240, 200, 40))
	m.Parent = parent
	return m
end

-- a dragon boat: a long red hull with a golden dragon head and tail, rowers on both sides and a drummer
local function makeDragon(parent)
	local m = Instance.new("Model")
	m.Name = "DragonBoat"
	local red, gold, green = C(190, 30, 30), C(230, 175, 40), C(40, 140, 80)
	part(m, V(3.4, 1.1, 18), CFrame.new(0, 0, 0), red, Enum.Material.Wood)
	part(m, V(3.5, 0.3, 18.1), CFrame.new(0, 0.6, 0), gold, Enum.Material.Metal)
	for k = -8, 8, 2 do
		part(m, V(3.55, 0.5, 0.9), CFrame.new(0, 0.05, k), green, Enum.Material.Wood) -- painted scales
	end
	-- the dragon head (front, -Z) and tail (back)
	part(m, V(1.4, 2.8, 1.4), CFrame.new(0, 1.4, -9.2) * CFrame.Angles(math.rad(-25), 0, 0), gold, Enum.Material.Metal)
	blob(m, V(1.8, 1.6, 2.6), CFrame.new(0, 3, -10.2), gold, Enum.Material.Metal)
	part(m, V(1.2, 0.4, 1.4), CFrame.new(0, 2.4, -11.2), red, Enum.Material.Metal) -- open jaw
	for _, sx in ipairs({ -1, 1 }) do
		local e = part(m, V(0.4, 0.4, 0.4), CFrame.new(sx * 0.7, 3.4, -10.9), C(255, 255, 255), Enum.Material.Neon)
		e.Shape = Enum.PartType.Ball
		part(m, V(0.2, 1.2, 0.2), CFrame.new(sx * 0.5, 4, -9.8) * CFrame.Angles(math.rad(30), 0, sx * 0.3), red, Enum.Material.Metal) -- horns
		part(m, V(0.15, 0.15, 1.6), CFrame.new(sx * 0.5, 2.6, -11.8) * CFrame.Angles(0, sx * 0.4, 0), gold, Enum.Material.Metal) -- whiskers
	end
	part(m, V(1, 2.4, 0.6), CFrame.new(0, 1.4, 9.2) * CFrame.Angles(math.rad(35), 0, 0), gold, Enum.Material.Metal)
	part(m, V(2, 1.2, 0.2), CFrame.new(0, 2.6, 9.9) * CFrame.Angles(math.rad(35), 0, 0), red, Enum.Material.Fabric)
	-- the drum at the front
	local dr = part(m, V(1.2, 1.6, 1.6), CFrame.new(0, 1.4, -6.4) * CFrame.Angles(0, 0, math.rad(90)), C(170, 40, 30), Enum.Material.Wood)
	dr.Shape = Enum.PartType.Cylinder
	-- rowers (simple figures) with paddles that move
	local oars = {}
	local shirts = { C(240, 200, 40), C(40, 120, 220), C(240, 240, 240), C(60, 160, 90) }
	for i = 0, 3 do
		for _, sx in ipairs({ -1, 1 }) do
			local zz = -3.4 + i * 2.6
			part(m, V(0.9, 1.2, 0.6), CFrame.new(sx * 0.9, 1.4, zz), shirts[(i + (sx > 0 and 1 or 0)) % 4 + 1], Enum.Material.Fabric)
			local hd = part(m, V(0.7, 0.7, 0.7), CFrame.new(sx * 0.9, 2.4, zz), C(230, 190, 150))
			hd.Shape = Enum.PartType.Ball
			part(m, V(0.75, 0.25, 0.75), CFrame.new(sx * 0.9, 2.75, zz), C(200, 30, 30), Enum.Material.Fabric) -- headband
			local om = Instance.new("Model")
			part(om, V(0.15, 0.15, 3.4), CFrame.new(0, 0, 0), C(140, 100, 60), Enum.Material.Wood)
			part(om, V(0.12, 0.8, 0.9), CFrame.new(0, 0, 1.9), C(140, 100, 60), Enum.Material.WoodPlanks)
			om.Parent = m
			table.insert(oars, { m = om, sx = sx, z = zz, ph = i * 0.3 })
		end
	end
	m.Parent = parent
	return m, oars
end

-- a Singapore bumboat: a wooden river boat with painted eyes on the bow and a red canopy
local function makeBumboat(parent)
	local m = Instance.new("Model")
	m.Name = "Bumboat"
	local wood, red, gold = C(120, 75, 45), C(180, 35, 35), C(230, 180, 50)
	part(m, V(4.2, 1.2, 14), CFrame.new(0, 0, 0), wood, Enum.Material.Wood)
	part(m, V(4.3, 0.3, 14.1), CFrame.new(0, 0.55, 0), red, Enum.Material.Wood)
	part(m, V(3.2, 1, 2.4), CFrame.new(0, 0.3, -7.6) * CFrame.Angles(math.rad(-18), 0, 0), wood, Enum.Material.Wood) -- the bow
	part(m, V(3.4, 0.9, 1.4), CFrame.new(0, 0.3, 7.4), wood, Enum.Material.Wood)
	for _, sx in ipairs({ -1, 1 }) do
		local e = part(m, V(0.2, 0.9, 0.9), CFrame.new(sx * 1.62, 0.55, -7.4), C(255, 255, 255))
		e.Shape = Enum.PartType.Cylinder
		local pu = part(m, V(0.22, 0.45, 0.45), CFrame.new(sx * 1.66, 0.55, -7.4), C(20, 20, 20))
		pu.Shape = Enum.PartType.Cylinder
		for k = -1, 1 do
			part(m, V(0.25, 3, 0.25), CFrame.new(sx * 1.8, 2.1, k * 4.5), C(60, 50, 40), Enum.Material.Metal) -- canopy posts
		end
		part(m, V(0.3, 0.6, 9), CFrame.new(sx * 1.5, 0.95, 0), C(90, 60, 40), Enum.Material.WoodPlanks) -- benches
	end
	part(m, V(4.4, 0.3, 10.6), CFrame.new(0, 3.65, 0), red, Enum.Material.Fabric)
	part(m, V(4.5, 0.4, 0.3), CFrame.new(0, 3.4, -5.3), gold, Enum.Material.Fabric)
	part(m, V(4.5, 0.4, 0.3), CFrame.new(0, 3.4, 5.3), gold, Enum.Material.Fabric)
	for k = -4, 4, 2.6 do
		local l = part(m, V(0.6, 0.8, 0.6), CFrame.new(0, 3.05, k), C(220, 40, 30), Enum.Material.Neon) -- little lanterns
		l.Shape = Enum.PartType.Ball
	end
	m.Parent = parent
	return m
end

-- a Han River cruise boat: white hull with a blue stripe, a glass cabin at the front, an open deck with benches and the Korean flag
local function makeCruiser(parent, flag)
	local m = Instance.new("Model")
	m.Name = "Cruiser"
	local white, blue, wood = C(245, 245, 248), C(30, 70, 150), C(160, 120, 80)
	if flag == "australia" then
		white, blue = C(236, 216, 150), C(18, 96, 58) -- a green-and-gold Sydney ferry
	end
	part(m, V(5.2, 1.4, 16), CFrame.new(0, 0, 0), white)
	part(m, V(5.3, 0.4, 16.1), CFrame.new(0, -0.3, 0), blue)
	part(m, V(3.6, 1.2, 2.4), CFrame.new(0, 0.1, -8.6) * CFrame.Angles(math.rad(-20), 0, 0), white)
	part(m, V(5, 0.3, 15), CFrame.new(0, 0.75, 0.3), wood, Enum.Material.WoodPlanks)
	part(m, V(4.6, 2.6, 5), CFrame.new(0, 2.2, -4.4), white)
	part(m, V(4.7, 1.2, 4.6), CFrame.new(0, 2.6, -4.4), C(60, 90, 120), Enum.Material.Glass)
	part(m, V(4.9, 0.3, 5.4), CFrame.new(0, 3.6, -4.4), blue)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, V(0.2, 1.2, 9), CFrame.new(sx * 2.5, 1.5, 3), C(200, 200, 205), Enum.Material.Metal)
		part(m, V(0.8, 0.6, 6), CFrame.new(sx * 1.7, 0.95, 3), C(90, 60, 40), Enum.Material.Wood)
	end
	part(m, V(5, 1.2, 0.2), CFrame.new(0, 1.5, 7.6), C(200, 200, 205), Enum.Material.Metal)
	part(m, V(2.2, 0.6, 3), CFrame.new(0, 0.95, 1.6), C(90, 60, 40), Enum.Material.Wood)
	part(m, V(0.15, 3, 0.15), CFrame.new(0, 2.4, 7.4), C(200, 200, 205), Enum.Material.Metal)
	part(m, V(0.05, 1.2, 1.8), CFrame.new(0, 3.3, 8.3), C(255, 255, 255), Enum.Material.Fabric)
	if flag == "japan" then
		part(m, V(0.07, 0.6, 0.6), CFrame.new(0, 3.3, 8.3), C(188, 0, 45), Enum.Material.Fabric)
	elseif flag == "australia" then
		part(m, V(0.07, 1.1, 1.7), CFrame.new(0, 3.3, 8.32), C(0, 36, 125), Enum.Material.Fabric)
		part(m, V(0.08, 0.3, 0.3), CFrame.new(0, 3.1, 8.3), C(255, 255, 255), Enum.Material.Fabric)
	else
		part(m, V(0.07, 0.25, 0.5), CFrame.new(0, 3.43, 8.3), C(205, 46, 58), Enum.Material.Fabric)
		part(m, V(0.07, 0.25, 0.5), CFrame.new(0, 3.18, 8.3), C(0, 71, 160), Enum.Material.Fabric)
	end
	m.Parent = parent
	return m
end

-- one open safari-tram car; the front car has the driver's cab
local function makeTramCar(parent, front)
	local m = Instance.new("Model")
	m.Name = "TramCar"
	local green, cream, dark = C(40, 95, 60), C(230, 220, 190), C(35, 35, 38)
	part(m, V(5, 0.4, 9), CFrame.new(0, 1, 0), green, Enum.Material.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		for _, zz in ipairs({ -3, 3 }) do
			local w = part(m, V(0.6, 1.4, 1.4), CFrame.new(sx * 2.1, 0.7, zz), dark, Enum.Material.Rubber)
			w.Shape = Enum.PartType.Cylinder
		end
		part(m, V(0.3, 1, 9), CFrame.new(sx * 2.4, 1.7, 0), green, Enum.Material.Metal)
		for zz = -4.2, 4.2, 2.8 do
			part(m, V(0.2, 3.4, 0.2), CFrame.new(sx * 2.4, 3.4, zz), cream, Enum.Material.Metal)
		end
	end
	for zz = -2.4, 3, 2.7 do
		part(m, V(4.2, 0.5, 1.2), CFrame.new(0, 1.75, zz), C(120, 80, 50), Enum.Material.WoodPlanks)
		part(m, V(4.2, 1.1, 0.25), CFrame.new(0, 2.4, zz + 0.6), C(120, 80, 50), Enum.Material.WoodPlanks)
	end
	part(m, V(5.2, 0.3, 9.4), CFrame.new(0, 5.2, 0), cream, Enum.Material.Fabric)
	if front then
		part(m, V(4.6, 2.6, 0.3), CFrame.new(0, 2.6, -4.4), green, Enum.Material.Metal)
		part(m, V(4, 1.2, 0.15), CFrame.new(0, 4.3, -4.4), C(170, 210, 230), Enum.Material.Glass, 0.5)
		for _, sx in ipairs({ -1, 1 }) do
			local hl = part(m, V(0.5, 0.5, 0.2), CFrame.new(sx * 1.6, 1.6, -4.6), C(255, 240, 200), Enum.Material.Neon)
			hl.Shape = Enum.PartType.Ball
			local l = Instance.new("SpotLight")
			l.Face = Enum.NormalId.Front
			l.Range, l.Brightness, l.Angle, l.Color = 40, 2, 50, C(255, 230, 190)
			l.Parent = hl
		end
	else
		part(m, V(0.4, 0.4, 1.6), CFrame.new(0, 1, -5.2), dark, Enum.Material.Metal) -- the coupling
	end
	m.Parent = parent
	return m
end

-- a Kolkata tram car: red sides with painted adverts, a yellow line under the roof, a blue-and-white
-- driver's end with white chevrons, open windows and a see-through roof so you can watch the city go by
-- (the same outer size as the safari tram car, so it sits on the track the same way)
local KL_ADS = { "🍬 মিষ্টিমুখ রসগোল্লা", "📚 বইপাড়ার বইমেলা", "🍵 সোনার চা", "🎬 চলো সিনেমা দেখি" }
local function makeKolkataTram(parent, front)
	local m = Instance.new("Model")
	m.Name = "KolkataTram"
	local red, yellow, blue, white, dark = C(196, 32, 36), C(232, 196, 84), C(40, 96, 176), C(242, 240, 232), C(34, 34, 38)
	part(m, V(5, 0.4, 9.4), CFrame.new(0, 1, 0), C(120, 90, 60), Enum.Material.WoodPlanks)
	for i, sx in ipairs({ -1, 1 }) do
		part(m, V(0.3, 2.2, 9.4), CFrame.new(sx * 2.45, 2.2, 0), red, Enum.Material.Metal)
		local ad = part(m, V(0.05, 1.3, 6), CFrame.new(sx * 2.62, 2.2, 0.6), red, Enum.Material.Metal)
		local sg = Instance.new("SurfaceGui")
		sg.Face = sx > 0 and Enum.NormalId.Right or Enum.NormalId.Left
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 30
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = KL_ADS[(front and 0 or 2) + i]
		t.TextScaled = true
		t.Font = Enum.Font.GothamBlack
		t.TextColor3 = C(255, 240, 200)
		t.Parent = sg
		sg.Parent = ad
		part(m, V(0.35, 0.35, 9.4), CFrame.new(sx * 2.45, 3.45, 0), red, Enum.Material.Metal)
		for zz = -4.5, 4.5, 2.25 do
			part(m, V(0.3, 1.6, 0.3), CFrame.new(sx * 2.45, 4.3, zz), red, Enum.Material.Metal)
		end
		part(m, V(0.4, 0.3, 9.4), CFrame.new(sx * 2.45, 5.05, 0), yellow, Enum.Material.Metal)
		for _, zz in ipairs({ -3, 3 }) do
			local w = part(m, V(0.6, 1.4, 1.4), CFrame.new(sx * 2.1, 0.7, zz), dark, Enum.Material.Metal)
			w.Shape = Enum.PartType.Cylinder
		end
	end
	for zz = -2.4, 3, 2.7 do
		part(m, V(4.2, 0.5, 1.2), CFrame.new(0, 1.75, zz), C(110, 76, 48), Enum.Material.Wood)
		part(m, V(4.2, 1.1, 0.25), CFrame.new(0, 2.4, zz + 0.6), C(110, 76, 48), Enum.Material.Wood)
	end
	part(m, V(5.2, 0.3, 9.4), CFrame.new(0, 5.2, 0), C(206, 196, 170), Enum.Material.Metal, 0.55)
	part(m, V(1.6, 0.5, 2), CFrame.new(0, 5.1, 2.6), C(200, 200, 204), Enum.Material.Metal) -- the roof AC box
	part(m, V(0.15, 0.15, 4), CFrame.new(0, 5.27, -0.5), dark, Enum.Material.Metal) -- the trolley pole, folded down
	if front then
		part(m, V(4.9, 2.2, 0.3), CFrame.new(0, 2.2, -4.55), blue, Enum.Material.Metal)
		for _, sx in ipairs({ -1, 1 }) do
			part(m, V(2.4, 0.3, 0.1), CFrame.new(sx * 1.05, 2.3, -4.75) * CFrame.Angles(0, 0, sx * math.rad(28)), white, Enum.Material.Metal)
		end
		part(m, V(4.9, 0.5, 0.3), CFrame.new(0, 3.5, -4.55), white, Enum.Material.Metal)
		part(m, V(3, 0.6, 0.12), CFrame.new(0, 4.7, -4.6), C(20, 20, 20), Enum.Material.SmoothPlastic)
		local hl = part(m, V(0.5, 0.5, 0.2), CFrame.new(0, 1.45, -4.6), C(255, 240, 200), Enum.Material.Neon)
		hl.Shape = Enum.PartType.Ball
	else
		part(m, V(0.4, 0.4, 1.6), CFrame.new(0, 1, -5.2), dark, Enum.Material.Metal) -- the coupling
	end
	m.Parent = parent
	return m
end

-- 🚡 a ropeway gondola (Science City, Kolkata): a little red cabin with big windows, hanging from the cable
local function makeGondola(parent)
	local m = Instance.new("Model")
	m.Name = "Gondola"
	local red, white = C(210, 60, 50), C(242, 242, 245)
	part(m, V(4.8, 0.3, 9.4), CFrame.new(0, -2, 0), C(90, 90, 96), Enum.Material.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, V(0.2, 1.4, 9.4), CFrame.new(sx * 2.4, -1.2, 0), red, Enum.Material.Metal)
		part(m, V(0.15, 2.6, 9.2), CFrame.new(sx * 2.4, 0.9, 0), C(180, 220, 240), Enum.Material.Glass, 0.65)
	end
	for _, zz in ipairs({ -4.7, 4.7 }) do
		part(m, V(4.8, 1.4, 0.2), CFrame.new(0, -1.2, zz), red, Enum.Material.Metal)
		part(m, V(4.6, 2.6, 0.15), CFrame.new(0, 0.9, zz), C(180, 220, 240), Enum.Material.Glass, 0.65)
		for _, sx in ipairs({ -1, 1 }) do
			part(m, V(0.3, 4.4, 0.3), CFrame.new(sx * 2.4, 0, zz), white, Enum.Material.Metal)
		end
	end
	part(m, V(5, 0.5, 9.8), CFrame.new(0, 2.4, 0), white, Enum.Material.Metal)
	part(m, V(2, 0.5, 3), CFrame.new(0, -1.6, 2.6), C(60, 60, 70), Enum.Material.Fabric) -- the bench
	part(m, V(0.4, 3, 0.4), CFrame.new(0, 4, 0), C(60, 60, 66), Enum.Material.Metal) -- the hanger
	part(m, V(1.2, 0.8, 2), CFrame.new(0, 5.6, 0), C(60, 60, 66), Enum.Material.Metal) -- the grip on the cable
	m.Parent = parent
	return m
end

-- a Thai long-tail boat: a long narrow hull, a bow wrapped in bright ribbons and flowers,
-- a little canopy, and a car engine on a long pole at the back
local function makeLongtail(parent)
	local m = Instance.new("Model")
	m.Name = "Longtail"
	local wood, dark = C(120, 78, 45), C(80, 52, 30)
	part(m, V(3.4, 1.2, 20), CFrame.new(0, 0, 0), wood, Enum.Material.Wood)
	part(m, V(3.5, 0.3, 20.1), CFrame.new(0, 0.6, 0), C(40, 110, 170), Enum.Material.Wood)
	part(m, V(2.4, 1, 3), CFrame.new(0, 0.9, -11) * CFrame.Angles(math.rad(25), 0, 0), wood, Enum.Material.Wood)
	part(m, V(1.2, 1, 2), CFrame.new(0, 1.9, -12.3) * CFrame.Angles(math.rad(45), 0, 0), dark, Enum.Material.Wood)
	for k, col in ipairs({ C(230, 40, 60), C(250, 200, 40), C(60, 170, 80) }) do
		part(m, V(1.3, 0.25, 1.8), CFrame.new(0, 1.5 + k * 0.3, -12 + k * 0.3) * CFrame.Angles(math.rad(45), 0, 0), col, Enum.Material.Fabric) -- ribbons
	end
	local g = part(m, V(0.9, 0.9, 0.9), CFrame.new(0, 2.6, -12.9), C(255, 170, 40), Enum.Material.Fabric) -- the flower garland
	g.Shape = Enum.PartType.Ball
	for z = -5, 5, 3.4 do
		part(m, V(3, 0.4, 1.2), CFrame.new(0, 0.85, z), C(160, 120, 75), Enum.Material.WoodPlanks) -- benches
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -6, 6 }) do
			part(m, V(0.2, 3.2, 0.2), CFrame.new(sx * 1.55, 2.2, z), C(90, 90, 95), Enum.Material.Metal)
		end
	end
	part(m, V(3.6, 0.2, 13), CFrame.new(0, 3.85, 0), C(40, 110, 170), Enum.Material.Fabric) -- canopy
	-- the engine on its pole, the long shaft trailing into the water
	part(m, V(1.6, 1.3, 2), CFrame.new(0, 1.6, 9.4), C(70, 70, 75), Enum.Material.Metal)
	part(m, V(1.7, 0.4, 2.1), CFrame.new(0, 2.3, 9.4), C(200, 40, 40), Enum.Material.Metal)
	part(m, V(0.3, 0.3, 9), CFrame.new(0, 0.2, 14.2) * CFrame.Angles(math.rad(14), 0, 0), C(170, 170, 175), Enum.Material.Metal)
	part(m, V(0.15, 1.2, 1.2), CFrame.new(0, -0.9, 18.5), C(200, 200, 205), Enum.Material.Metal) -- propeller
	m.Parent = parent
	return m
end

-- a tuk-tuk: three wheels, a bench in the back and a bright canopy
local function makeTukTuk(parent)
	local m = Instance.new("Model")
	m.Name = "TukTuk"
	local col, dark, chrome = C(40, 120, 200), C(30, 30, 34), C(210, 210, 215)
	for _, q in ipairs({ { 0, -3 }, { -1.9, 2 }, { 1.9, 2 } }) do
		local w = part(m, V(0.7, 1.6, 1.6), CFrame.new(q[1], 0.8, q[2]), dark, Enum.Material.Rubber)
		w.Shape = Enum.PartType.Cylinder
	end
	part(m, V(1.4, 1.4, 2.8), CFrame.new(0, 1.6, -2.6), col)
	part(m, V(4.4, 0.6, 5.6), CFrame.new(0, 1.7, 1), col)
	part(m, V(1.6, 0.5, 1.4), CFrame.new(0, 2.4, -1.4), dark, Enum.Material.Fabric)
	part(m, V(3.8, 0.7, 1.8), CFrame.new(0, 2.4, 2.2), C(200, 40, 40), Enum.Material.Fabric)
	part(m, V(3.8, 1.6, 0.4), CFrame.new(0, 3.2, 3.2), C(200, 40, 40), Enum.Material.Fabric)
	part(m, V(1.8, 0.15, 0.6), CFrame.new(0, 3.6, -2.6), chrome, Enum.Material.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, V(0.25, 4.6, 0.25), CFrame.new(sx * 2.05, 4.1, -2.2), chrome, Enum.Material.Metal)
		part(m, V(0.25, 4.6, 0.25), CFrame.new(sx * 2.05, 4.1, 3.3), chrome, Enum.Material.Metal)
	end
	part(m, V(4.8, 0.4, 7), CFrame.new(0, 6.5, 0.5), col)
	part(m, V(5, 0.3, 7.2), CFrame.new(0, 6.25, 0.5), C(250, 210, 40))
	-- the driver
	part(m, V(1.6, 1.8, 0.9), CFrame.new(0, 3.5, -1.4), C(240, 160, 40), Enum.Material.Fabric)
	local hd = part(m, V(1.1, 1.1, 1.1), CFrame.new(0, 4.9, -1.4), C(200, 150, 110))
	hd.Shape = Enum.PartType.Ball
	part(m, V(1.2, 0.4, 1.2), CFrame.new(0, 5.4, -1.4), C(30, 30, 30), Enum.Material.Fabric)
	local hl = part(m, V(0.7, 0.7, 0.3), CFrame.new(0, 2, -4.05), C(255, 240, 200), Enum.Material.Neon)
	hl.Shape = Enum.PartType.Ball
	m.Parent = parent
	return m
end

-- a Delhi cycle rickshaw: the rider pedalling in front, a padded bench under a folding hood (same seat place as the tuk-tuk)
local function makeRickshaw(parent)
	local m = Instance.new("Model")
	m.Name = "CycleRickshaw"
	local col, dark, steel = C(30, 110, 160), C(30, 30, 34), C(150, 150, 156)
	for _, q in ipairs({ { 0, -4.6 }, { -1.9, 2.2 }, { 1.9, 2.2 } }) do
		local w = part(m, V(0.3, 2.6, 2.6), CFrame.new(q[1], 1.3, q[2]), dark, Enum.Material.Rubber)
		w.Shape = Enum.PartType.Cylinder
	end
	part(m, V(0.25, 0.25, 6.2), CFrame.new(0, 2.1, -1.6), dark, Enum.Material.Metal)
	part(m, V(0.25, 2.4, 0.25), CFrame.new(0, 3.1, -4.4) * CFrame.Angles(math.rad(-15), 0, 0), dark, Enum.Material.Metal)
	part(m, V(1.9, 0.15, 0.15), CFrame.new(0, 4.3, -4.1), steel, Enum.Material.Metal)
	part(m, V(0.8, 0.3, 1.1), CFrame.new(0, 3.6, -2.3), C(40, 30, 26), Enum.Material.Fabric)
	part(m, V(4.0, 0.3, 2.8), CFrame.new(0, 1.6, 2.2), col)
	part(m, V(3.2, 0.2, 1.1), CFrame.new(0, 1.4, 0.2), C(120, 90, 60), Enum.Material.Wood)
	part(m, V(3.6, 0.7, 1.8), CFrame.new(0, 2.4, 2.2), C(170, 30, 60), Enum.Material.Fabric)
	part(m, V(3.6, 1.8, 0.4), CFrame.new(0, 3.5, 3.2), C(170, 30, 60), Enum.Material.Fabric)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, V(0.2, 1.1, 2.6), CFrame.new(sx * 2, 2.3, 2.2), C(90, 160, 200))
		part(m, V(0.15, 3.3, 0.15), CFrame.new(sx * 1.95, 4.9, 3.3), dark, Enum.Material.Metal)
	end
	part(m, V(4.2, 0.2, 2.8), CFrame.new(0, 6.5, 2.4), C(30, 40, 90), Enum.Material.Fabric)
	part(m, V(4.2, 2.6, 0.2), CFrame.new(0, 5.3, 3.75), C(30, 40, 90), Enum.Material.Fabric)
	part(m, V(4.2, 0.6, 0.2), CFrame.new(0, 6.2, 1.0), C(250, 200, 40), Enum.Material.Fabric)
	-- the rider
	part(m, V(1.4, 1.8, 0.8), CFrame.new(0, 4.7, -2.4) * CFrame.Angles(math.rad(-12), 0, 0), C(240, 236, 226), Enum.Material.Fabric)
	local hd = part(m, V(1, 1, 1), CFrame.new(0, 6.0, -2.6), C(150, 100, 70))
	hd.Shape = Enum.PartType.Ball
	part(m, V(1.1, 0.3, 1.1), CFrame.new(0, 6.45, -2.6), C(200, 60, 40), Enum.Material.Fabric)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, V(0.4, 2.2, 0.4), CFrame.new(sx * 0.4, 2.8, -2.9) * CFrame.Angles(math.rad(-20 + sx * 25), 0, 0), C(90, 90, 110), Enum.Material.Fabric)
		part(m, V(0.3, 1.7, 0.3), CFrame.new(sx * 0.75, 4.8, -3.3) * CFrame.Angles(math.rad(60), 0, 0), C(150, 100, 70))
	end
	m.Parent = parent
	return m
end

-- an open-top safari jeep with a ranger at the wheel and a pop-up roof
local function makeJeep(parent)
	local m = Instance.new("Model")
	m.Name = "SafariJeep"
	local khaki, dark, canvas = C(196, 172, 118), C(40, 40, 38), C(214, 200, 160)
	for _, sx in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -4.2, 4.4 }) do
			local w = part(m, V(0.9, 2.6, 2.6), CFrame.new(sx * 3, 1.3, z), dark, Enum.Material.Rubber)
			w.Shape = Enum.PartType.Cylinder
		end
		part(m, V(0.3, 3.6, 0.3), CFrame.new(sx * 3.1, 5.2, -1.6), dark, Enum.Material.Metal)
		part(m, V(0.3, 3.6, 0.3), CFrame.new(sx * 3.1, 5.2, 5.6), dark, Enum.Material.Metal)
	end
	part(m, V(6.4, 2.2, 14), CFrame.new(0, 2.4, 0), khaki)
	part(m, V(6.2, 1.4, 4), CFrame.new(0, 3.6, -5), khaki) -- bonnet
	part(m, V(6, 2, 0.3), CFrame.new(0, 4.8, -2.9), C(160, 190, 200), Enum.Material.Glass, 0.5)
	part(m, V(6.6, 0.3, 7.8), CFrame.new(0, 7.1, 2), canvas, Enum.Material.Fabric)
	for z = -1, 5, 3 do
		part(m, V(5.4, 0.8, 1.8), CFrame.new(0, 3.9, z), C(110, 80, 50), Enum.Material.Fabric) -- seats
		part(m, V(5.4, 1.6, 0.4), CFrame.new(0, 4.6, z + 1), C(110, 80, 50), Enum.Material.Fabric)
	end
	local sp = part(m, V(0.9, 2.6, 2.6), CFrame.new(0, 2.8, 7.3) * CFrame.Angles(0, math.rad(90), 0), dark, Enum.Material.Rubber)
	sp.Shape = Enum.PartType.Cylinder
	part(m, V(6.6, 0.5, 0.5), CFrame.new(0, 1.8, -7.2), dark, Enum.Material.Metal)
	-- the ranger
	part(m, V(1.6, 1.8, 0.9), CFrame.new(-1.4, 5.1, -1.2), C(90, 110, 60), Enum.Material.Fabric)
	local hd = part(m, V(1.1, 1.1, 1.1), CFrame.new(-1.4, 6.5, -1.2), C(110, 75, 50))
	hd.Shape = Enum.PartType.Ball
	part(m, V(1.8, 0.2, 1.8), CFrame.new(-1.4, 7.05, -1.2), C(150, 120, 70), Enum.Material.Fabric) -- hat brim
	part(m, V(1.1, 0.5, 1.1), CFrame.new(-1.4, 7.3, -1.2), C(150, 120, 70), Enum.Material.Fabric)
	m.Parent = parent
	return m
end

-- a hot-air balloon: the basket floor at y 0, a striped envelope above, a burner with a flickering flame
local function makeBalloon(parent)
	local m = Instance.new("Model")
	m.Name = "Balloon"
	local c1, c2 = C(230, 50, 60), C(250, 200, 40)
	local wicker = C(150, 110, 60)
	part(m, V(5, 0.3, 5), CFrame.new(0, 0.15, 0), C(110, 80, 50), Enum.Material.WoodPlanks)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, V(5, 3.4, 0.3), CFrame.new(0, 1.7, sx * 2.5), wicker, Enum.Material.WoodPlanks)
		part(m, V(0.3, 3.4, 5), CFrame.new(sx * 2.5, 1.7, 0), wicker, Enum.Material.WoodPlanks)
		part(m, V(5.4, 0.4, 0.5), CFrame.new(0, 3.5, sx * 2.5), C(110, 70, 40), Enum.Material.Fabric)
		part(m, V(0.5, 0.4, 5.4), CFrame.new(sx * 2.5, 3.5, 0), C(110, 70, 40), Enum.Material.Fabric)
	end
	for _, q in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
		local a, b = V(q[1] * 2.4, 3.6, q[2] * 2.4), V(q[1] * 2.6, 9.4, q[2] * 2.6)
		part(m, V(0.12, 0.12, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), C(60, 50, 40), Enum.Material.Fabric)
	end
	part(m, V(1.4, 1.2, 1.4), CFrame.new(0, 7.2, 0), C(90, 90, 95), Enum.Material.Metal)
	local flame = part(m, V(0.9, 2, 0.9), CFrame.new(0, 8.8, 0), C(255, 150, 40), Enum.Material.Neon, 0.2)
	flame.Name = "Flame"
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = C(255, 170, 80), 16, 1.6
	light.Parent = flame
	for k = 0, 4 do
		local d = 5 + k * 4.4
		local b = part(m, V(2.7, d, d), CFrame.new(0, 9.4 + k * 2.6, 0) * CFrame.Angles(0, 0, math.rad(90)), k % 2 == 0 and c1 or c2, Enum.Material.Fabric)
		b.Shape = Enum.PartType.Cylinder
	end
	blob(m, V(26, 26, 26), CFrame.new(0, 26, 0), c1, Enum.Material.Fabric)
	blob(m, V(26.3, 26.3, 7), CFrame.new(0, 26, 0), c2, Enum.Material.Fabric)
	blob(m, V(7, 26.3, 26.3), CFrame.new(0, 26, 0), c2, Enum.Material.Fabric)
	m.Parent = parent
	return m
end

-- a Flyer capsule: a glass tube along its own Z axis with a floor and a rail
local function makeCapsule(parent)
	local m = Instance.new("Model")
	m.Name = "Capsule"
	local g = part(m, V(10, 5, 5), CFrame.Angles(0, math.rad(90), 0), C(190, 225, 240), Enum.Material.Glass, 0.6)
	g.Shape = Enum.PartType.Cylinder
	part(m, V(3.6, 0.3, 9.4), CFrame.new(0, -2, 0), C(200, 200, 205), Enum.Material.Metal)
	part(m, V(2, 0.5, 3), CFrame.new(0, -1.6, 0), C(60, 60, 70), Enum.Material.Fabric) -- the bench
	for _, zz in ipairs({ -5, 5 }) do
		local r = part(m, V(0.4, 5.3, 5.3), CFrame.new(0, 0, zz) * CFrame.Angles(0, math.rad(90), 0), C(240, 240, 245), Enum.Material.Metal)
		r.Shape = Enum.PartType.Cylinder
	end
	part(m, V(0.6, 3.6, 0.6), CFrame.new(0, 4, 0), C(240, 240, 245), Enum.Material.Metal) -- the hanger
	m.Parent = parent
	return m
end

------------------------------------------------------------------
-- 🛷 the toboggan and 🐉 the dragon boat
------------------------------------------------------------------
function BJ.ride(info)
	local function finish()
		local ch = player.Character
		if ch and typeof(info) == "table" and typeof(info.arrive) == "CFrame" then
			local hrp = ch:FindFirstChild("HumanoidRootPart")
			if hrp then
				hrp.AssemblyLinearVelocity = Vector3.zero
			end
			ch:PivotTo(info.arrive)
		end
		if Action then
			Action:FireServer("bjRideDone")
		end
	end
	if riding or typeof(info) ~= "table" or type(info.pts) ~= "table" or #info.pts < 3 then
		finish()
		return
	end
	local ch = player.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not (hrp and hum) then
		finish()
		return
	end
	riding = true
	local kind = info.kind
	local sled = kind == "toboggan"
	local isTram = kind == "tram" or kind == "kltram"
	local isTuk = kind == "tuktuk" or kind == "rickshaw"
	local isJeep = kind == "jeep"
	local isLand = isTram or isTuk or isJeep
	local isCap = kind == "capsule" or kind == "ropeway"
	local isBal = kind == "balloon"
	local isBoat = not (sled or isLand or isCap or isBal)
	local longtail = kind == "longtail"
	local dragon = kind == "boat"
	-- the path, measured
	local pts = {}
	for i, p in ipairs(info.pts) do
		if typeof(p) == "Vector3" then
			table.insert(pts, p)
		end
	end
	local cum = { 0 }
	for i = 2, #pts do
		cum[i] = cum[i - 1] + (pts[i] - pts[i - 1]).Magnitude
	end
	local total = cum[#pts]
	local seg = 2
	local function at(s)
		s = math.clamp(s, 0, total)
		while seg > 2 and cum[seg - 1] > s do
			seg -= 1
		end
		while seg < #pts and cum[seg] < s do
			seg += 1
		end
		local a, b = pts[seg - 1], pts[seg]
		local u = (s - cum[seg - 1]) / math.max(cum[seg] - cum[seg - 1], 0.01)
		return a:Lerp(b, u), (b - a).Unit
	end
	local veh, oars
	local cars = {}
	if sled then
		veh = makeSled(fx())
	elseif kind == "kltram" then
		veh = makeKolkataTram(fx(), true)
		cars = { makeKolkataTram(fx(), false) }
	elseif isTram then
		veh = makeTramCar(fx(), true)
		cars = { makeTramCar(fx(), false), makeTramCar(fx(), false) }
	elseif isCap then
		veh = kind == "ropeway" and makeGondola(fx()) or makeCapsule(fx())
	elseif isBal then
		veh = makeBalloon(fx())
	elseif isTuk then
		veh = kind == "rickshaw" and makeRickshaw(fx()) or makeTukTuk(fx())
	elseif isJeep then
		veh = makeJeep(fx())
	elseif longtail then
		veh = makeLongtail(fx())
	elseif dragon then
		veh, oars = makeDragon(fx())
	elseif kind == "cruise" or kind == "waterbus" or kind == "sydferry" then
		veh = makeCruiser(fx(), kind == "waterbus" and "japan" or kind == "sydferry" and "australia" or nil)
	else
		veh = makeBumboat(fx())
	end
	oars = oars or {}
	local flame = isBal and veh:FindFirstChild("Flame")
	-- speed: the toboggan has 3 modes (brake / normal / fast), the boat 4 rowing speeds
	local MODES = sled and { 0.45, 1, 1.5 } or (isCap or isBal) and { 0.5, 1, 2, 3 } or (isTuk or isJeep) and { 0.75, 1, 1.5, 2 } or { 0.5, 1, 1.6, 2.4 }
	local BASE = isCap and 4 or isBal and 9 or isTram and 6 or isJeep and 22 or kind == "rickshaw" and 8 or (isTuk or longtail) and 15 or (kind == "cruise" or kind == "waterbus" or kind == "sydferry") and 14 or (kind == "bumboat") and 7 or 6
	local ICON = kind == "ropeway" and "🚡 Speed " or isCap and "🎡 Speed " or isBal and "🎈 Speed " or isTram and "🚋 Speed " or kind == "rickshaw" and "🚲 Speed " or isTuk and "🛺 Speed " or isJeep and "🚙 Speed " or longtail and "🚤 Speed " or dragon and "🐉 Rowing " or (kind == "cruise" or kind == "waterbus" or kind == "sydferry") and "⛴️ Speed " or "🛶 Speed "
	if info.bn then
		ICON = string.gsub(ICON, "Speed ", "গতি ")
	end
	local NAMES = sled and { "🐢 Brake", "🛷 Normal", "🚀 Fast" } or nil
	local si = 2
	local fr, lab, minus, plus = speedUI()
	local function show()
		lab.Text = sled and NAMES[si] or (ICON .. tostring(MODES[si]) .. "×")
	end
	show()
	minus.Activated:Connect(function()
		si = math.max(1, si - 1)
		show()
	end)
	plus.Activated:Connect(function()
		si = math.min(#MODES, si + 1)
		show()
	end)
	CAS:BindActionAtPriority("BjRideCtl", function(_, state, input)
		if state == Enum.UserInputState.Begin then
			local k = input.KeyCode
			if k == Enum.KeyCode.Q or k == Enum.KeyCode.ButtonL1 then
				si = math.max(1, si - 1)
			else
				si = math.min(#MODES, si + 1)
			end
			show()
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1)
	local r15 = hum.RigType == Enum.HumanoidRigType.R15
	local seatUp = r15 and (hum.HipHeight * 0.5 + hrp.Size.Y / 2 + 0.2) or 1.5
	local SEAT
	if isCap then
		-- you stand in the capsule to enjoy the view
		SEAT = CFrame.new(0, -1.85 + (r15 and (hum.HipHeight + hrp.Size.Y / 2) or 3), -2.5)
	elseif isBal then
		-- you stand in the basket, holding the rim
		SEAT = CFrame.new(0, 0.3 + (r15 and (hum.HipHeight + hrp.Size.Y / 2) or 3), 0.9)
	else
		hum.Sit = true
		SEAT = sled and CFrame.new(0, 0.5 + seatUp, 0.4) or isTram and CFrame.new(0, 2 + seatUp, 0.3)
			or isTuk and CFrame.new(0, 2.75 + seatUp, 2.2) or isJeep and CFrame.new(1.4, 4.3 + seatUp, 2) or longtail and CFrame.new(0, 1.05 + seatUp, 1.6)
			or dragon and CFrame.new(0, 1 + seatUp, 6.6) or CFrame.new(0, 1.25 + seatUp, 1.5)
	end
	local FACE = (typeof(info.face) == "Vector3" and info.face.Magnitude > 0.01) and info.face.Unit or nil
	local TIPS = (type(info.tips) == "table" and #info.tips > 0) and info.tips or sled and {
		{ 0.03, "🛷 Hold on tight! Q / L1 to brake, E / R1 to go faster" },
		{ 0.35, "🧱 Look back: the Great Wall runs along the mountain tops!" },
		{ 0.65, "🌲 Whoosh through the trees..." },
		{ 0.9, "🏁 Nearly at the bottom!" },
	} or {
		{ 0.04, "🐉 Row! Row! The drummer keeps the beat — change speed with Q / E" },
		{ 0.3, "🌉 The Seventeen-Arch Bridge — count its arches!" },
		{ 0.55, "🏯 Up on Longevity Hill: the Tower of Buddhist Incense" },
		{ 0.8, "⛵ The Marble Boat: a boat made of stone that can never sail!" },
	}
	local tipI = 1
	local TRAIL = 10.5
	local s, v = isTram and TRAIL * 2 or 0, sled and 4 or 0
	local t0 = os.clock()
	local done = false
	local roll = 0
	local conn = RunService.RenderStepped:Connect(function(dt)
		dt = math.min(dt, 0.1)
		if not hrp.Parent then
			done = true
			return
		end
		local p, d = at(s)
		if sled then
			-- gravity pulls you down the slope; the track rubs a little; the speed mode sets the top speed
			local vmax = 26 * MODES[si]
			local acc = -d.Y * 60 - 1.5
			v = v + acc * dt
			if v > vmax then
				v = math.max(vmax, v - 30 * dt)
			end
			v = math.clamp(v, 5, 40)
			if s > total - 12 then
				v = math.min(v, math.max(3, (total - s) * 0.8))
			end
		else
			local target = BASE * MODES[si]
			v = v + math.clamp(target - v, -4 * dt, 2.5 * dt)
			if s > total - 10 then
				v = math.min(v, math.max(1, (total - s) * 0.5))
			end
		end
		s = s + v * dt
		p, d = at(s)
		-- lean into the bends
		local _, dAhead = at(s + 6)
		local turn = V(d.X, 0, d.Z):Cross(V(dAhead.X, 0, dAhead.Z)).Y
		roll = roll + (math.clamp(-turn * (sled and 1.6 or 0.4), -0.5, 0.5) - roll) * math.min(1, dt * 4)
		local t = os.clock()
		local cf
		if sled then
			cf = CFrame.lookAt(p, p + d) * CFrame.Angles(0, 0, roll)
		elseif isBal then
			-- the balloon drifts, turning slowly, while the burner flickers
			cf = CFrame.new(p) * CFrame.Angles(0, t * 0.05, 0) * CFrame.new(0, math.sin(t * 0.7) * 0.12, 0)
			if flame then
				flame.Transparency = 0.1 + math.random() * 0.4
				flame.Size = V(0.9, 1.4 + math.random() * 1.4, 0.9)
			end
		elseif isCap then
			-- the capsule always hangs level and looks out across the bay
			local look = FACE or V(0, 0, 1)
			cf = CFrame.lookAt(p, p + look) * CFrame.new(0, math.sin(t * 0.9) * 0.04, 0)
		elseif isLand then
			local flatD = V(d.X, 0, d.Z).Unit
			cf = CFrame.lookAt(p, p + flatD) * CFrame.new(0, math.sin(t * (isTuk and 11 or 7)) * (isTuk and 0.05 or 0.03), 0) * CFrame.Angles(0, 0, isTuk and roll * 0.5 or 0)
			for k, car in ipairs(cars) do
				local pk, dk = at(s - TRAIL * k)
				local fk = V(dk.X, 0, dk.Z).Unit
				car:PivotTo(CFrame.lookAt(pk, pk + fk))
			end
			at(s)
		else
			local flatD = V(d.X, 0, d.Z).Unit
			cf = CFrame.lookAt(p, p + flatD) * CFrame.new(0, math.sin(t * 1.6) * 0.1, 0) * CFrame.Angles(math.sin(t * 1.1) * 0.02, 0, roll + math.sin(t * 1.3) * 0.03)
			-- the rowers pull together, faster when you row faster
			local ph = t * 2.6 * MODES[si]
			for _, o in ipairs(oars) do
				local a = ph + o.ph
				o.m:PivotTo(cf * CFrame.new(o.sx * 1.9, 1.3, o.z) * CFrame.Angles(math.sin(a) * 0.7, 0, o.sx * 0.7) * CFrame.new(0, 0, 0.8))
			end
		end
		veh:PivotTo(cf)
		hrp.CFrame = cf * SEAT
		hrp.AssemblyLinearVelocity = Vector3.zero
		local frac = s / total
		if TIPS[tipI] and frac >= TIPS[tipI][1] then
			caption(TIPS[tipI][2], nil, 3.2)
			if sled and tipI == 1 then
				sound(SWOOSH, 0.6)
			end
			tipI += 1
		end
		if isBoat and math.random() < dt * 0.5 then
			sound(SPLASH, 0.15, 1.3)
		end
		if s >= total - 0.05 then
			done = true
		end
	end)
	while not done and os.clock() - t0 < 200 do
		task.wait()
	end
	conn:Disconnect()
	CAS:UnbindAction("BjRideCtl")
	fr:Destroy()
	veh:Destroy()
	for _, car in ipairs(cars) do
		car:Destroy()
	end
	hum.Sit = false
	riding = false
	finish()
end

------------------------------------------------------------------
-- kites and prayer wheels
------------------------------------------------------------------
function BJ.init(g, action)
	gui, Action = g, action
	local kiteRec = setmetatable({}, { __mode = "k" })
	local wheelRel = setmetatable({}, { __mode = "k" })
	local strings = Instance.new("Folder")
	strings.Name = "KiteStrings"
	RunService.Heartbeat:Connect(function()
		local cam = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
		if not cam or player:GetAttribute("Zone") ~= "china" then
			strings.Parent = nil
			return
		end
		strings.Parent = workspace
		local t = os.clock()
		for _, m in ipairs(CollectionService:GetTagged("BjKite")) do
			local body = m:FindFirstChild("Body")
			local hand = m:GetAttribute("Hand")
			if body and typeof(hand) == "Vector3" and (cam - body.Position).Magnitude < 420 then
				local rec = kiteRec[m]
				if not rec then
					rec = { rest = body.CFrame, parts = {}, rel = {}, tail = {}, cfs = {} }
					for _, p in ipairs(m:GetChildren()) do
						if p:IsA("BasePart") then
							table.insert(rec.parts, p)
							table.insert(rec.rel, body.CFrame:ToObjectSpace(p.CFrame))
							table.insert(rec.tail, tonumber(string.match(p.Name, "^Tail(%d+)$")) or 0)
						end
					end
					rec.string = part(strings, V(0.08, 0.08, 1), CFrame.new(), C(240, 240, 240))
					kiteRec[m] = rec
				end
				local ph = m:GetAttribute("Phase") or 0
				local off = V(math.sin(t * 0.7 + ph) * 4, math.sin(t * 1.3 + ph) * 2.5, math.cos(t * 0.5 + ph) * 3)
				local bcf = CFrame.new(rec.rest.Position + off) * (rec.rest - rec.rest.Position) * CFrame.Angles(math.sin(t * 1.1 + ph) * 0.25, 0, math.sin(t * 1.7 + ph) * 0.3)
				for i, p in ipairs(rec.parts) do
					local k = rec.tail[i]
					local cf = bcf * rec.rel[i]
					if k > 0 then
						cf = cf + bcf.RightVector * math.sin(t * 4 - k * 0.8 + ph) * 0.35 * k
					end
					rec.cfs[i] = cf
				end
				workspace:BulkMoveTo(rec.parts, rec.cfs, Enum.BulkMoveMode.FireCFrameChanged)
				local top = bcf.Position - bcf.UpVector * 1.2
				rec.string.Size = V(0.08, 0.08, (top - hand).Magnitude)
				rec.string.CFrame = CFrame.lookAt((top + hand) / 2, top)
			end
		end
		for _, m in ipairs(CollectionService:GetTagged("BjWheel")) do
			local c = m:GetAttribute("Center")
			if typeof(c) == "Vector3" and (cam - c).Magnitude < 160 then
				local rel = wheelRel[m]
				if not rel then
					rel = CFrame.new(c):ToObjectSpace(m:GetPivot())
					wheelRel[m] = rel
				end
				m:PivotTo(CFrame.new(c) * CFrame.Angles(0, t * 1.4 + c.Z * 0.3, 0) * rel)
			end
		end
	end)
end

return BJ
