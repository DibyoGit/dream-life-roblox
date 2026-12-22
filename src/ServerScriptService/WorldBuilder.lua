--!nocheck
-- WorldBuilder (ModuleScript)
-- Builds every city, shop, stadium and vehicle when the server starts.
-- Cities are generated: real street grids, sidewalks, traffic, and buildings in each city's own style.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local WB = {}
WB.lifts = {} -- named lifts (tower decks, museums below ground...): filled in as each city is built

local WORLD = Instance.new("Folder")
WORLD.Name = "World"
WORLD.Parent = workspace

local Terrain = workspace.Terrain
local V = Vector3.new
local M = Enum.Material
local SMOOTH = M.SmoothPlastic
local rng = Random.new(2027)
local TrafficFolder = nil
local CAT = nil -- the game catalog (prices, snacks...) given to WB.build

local function C(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local function pick(t)
	return t[rng:NextInteger(1, #t)]
end

------------------------------------------------------------------
-- Basic shape helpers
------------------------------------------------------------------
local function box(parent, size, cf, color, mat, extra)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color or Color3.new(1, 1, 1)
	p.Material = mat or SMOOTH
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if extra then
		for k, v in pairs(extra) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

local function ball(parent, d, pos, color, mat, extra)
	local p = box(parent, V(d, d, d), CFrame.new(pos), color, mat, extra)
	p.Shape = Enum.PartType.Ball
	p.Size = V(d, d, d)
	return p
end

-- vertical cylinder (height along Y)
local function vcyl(parent, height, diameter, pos, color, mat, extra)
	local p = box(parent, V(height, diameter, diameter), CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), color, mat, extra)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function wedge(parent, size, cf, color, mat)
	local p = Instance.new("WedgePart")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or SMOOTH
	p.Parent = parent
	return p
end

local function folder(name, parent)
	local f = Instance.new("Folder")
	f.Name = name
	-- tag the folders the players' computers look for, so they can find them without searching the whole world
	if name == "Match" or name == "AnimalPen" or name == "SeaShips" or name == "Surf" then
		CollectionService:AddTag(f, "Scan_" .. name)
	end
	f.Parent = parent or WORLD
	return f
end

-- floating text label above a part
local function label(adornee, text, studsUp, color, width, height)
	local bg = Instance.new("BillboardGui")
	bg.Size = UDim2.new(width or 14, 0, height or 3, 0)
	bg.StudsOffset = V(0, studsUp or 4, 0)
	bg.MaxDistance = 150
	bg.AlwaysOnTop = false
	bg.Adornee = adornee
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.4
	t.Parent = bg
	bg.Parent = adornee
	return t
end
WB.label = label

-- sign: a part with text on its front face (front = -Z of cf)
local function sign(parent, text, cf, size, bg, fg)
	local p = box(parent, size, cf, bg or C(30, 30, 40), M.Metal)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 25
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = fg or Color3.new(1, 1, 1)
	t.Parent = sg
	sg.Parent = p
	return p, t
end
WB.sign = sign

local function prompt(parent, actionText, objectText, action, arg, hold, key)
	local pp = Instance.new("ProximityPrompt")
	pp.ActionText = actionText
	pp.ObjectText = objectText or ""
	pp.HoldDuration = hold or 0
	if key then
		pp.KeyboardKeyCode = key
	end
	pp.MaxActivationDistance = 12
	pp.RequiresLineOfSight = false
	pp:SetAttribute("Action", action)
	if arg ~= nil then
		pp:SetAttribute("Arg", arg)
	end
	pp.Parent = parent
	CollectionService:AddTag(pp, "ActionPrompt")
	return pp
end
WB.prompt = prompt

------------------------------------------------------------------
-- Terrain helpers (coordinates are relative to the zone origin)
------------------------------------------------------------------
local function fillRect(z, x1, z1, x2, z2, mat, depth)
	depth = depth or 8
	Terrain:FillBlock(CFrame.new(z.origin + V((x1 + x2) / 2, -depth / 2, (z1 + z2) / 2)), V(math.abs(x2 - x1), depth, math.abs(z2 - z1)), mat)
end

-- Smooth terrain draws its surface a little above the exact fill height.
-- We measure it once and lift roads / markings / traffic so they sit ON the ground.
local LIFT = 0.2
local measured = false
local function measureGround(z)
	if measured then
		return
	end
	measured = true
	pcall(function()
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { Terrain }
		task.wait()
		local best = nil
		for _, off in ipairs({ V(7, 0, 7), V(-150, 0, -150), V(150, 0, -260), V(-260, 0, 40) }) do
			local hit = workspace:Raycast(z.origin + off + V(0, 40, 0), V(0, -80, 0), params)
			if hit and (not best or hit.Position.Y > best) then
				best = hit.Position.Y
			end
		end
		if best then
			LIFT = math.clamp(best - z.origin.Y, 0, 3) + 0.2
		end
	end)
	workspace:SetAttribute("RoadTop", 0.05 + LIFT)
	print(string.format("[WorldBuilder] ground surface offset %.2f studs", LIFT - 0.2))
end

-- deep water with a sandy sea floor; "shores" lists the sides that touch land ("x1", "x2", "z1", "z2"):
-- there the sand shelves up in steps, so the water turns light turquoise near the beach and deep blue further out
local function waterRect(z, x1, z1, x2, z2, shores)
	x1, x2 = math.min(x1, x2), math.max(x1, x2)
	z1, z2 = math.min(z1, z2), math.max(z1, z2)
	local D = 36
	-- Roblox terrain lets water share space with solid ground, so pouring water over the city ground
	-- would leave the ground in place (a walkable "stone" sea). Empty the whole basin to air first.
	fillRect(z, x1, z1, x2, z2, M.Air, D + 2)
	fillRect(z, x1, z1, x2, z2, M.Water, D)
	Terrain:FillBlock(CFrame.new(z.origin + V((x1 + x2) / 2, -D - 2, (z1 + z2) / 2)), V(x2 - x1, 4, z2 - z1), M.Sand)
	for _, side in ipairs(shores or {}) do
		local span = (side == "x1" or side == "x2") and (x2 - x1) or (z2 - z1)
		for _, st in ipairs({ { 80, 20 }, { 45, 11 }, { 18, 4 } }) do
			local w = math.min(st[1], span * 0.4)
			local h = D - st[2]
			local rx1, rz1, rx2, rz2 = x1, z1, x2, z2
			if side == "x1" then
				rx2 = x1 + w
			elseif side == "x2" then
				rx1 = x2 - w
			elseif side == "z1" then
				rz2 = z1 + w
			else
				rz1 = z2 - w
			end
			Terrain:FillBlock(CFrame.new(z.origin + V((rx1 + rx2) / 2, -st[2] - h / 2, (rz1 + rz2) / 2)), V(rx2 - rx1, h, rz2 - rz1), M.Sand)
		end
	end
end

------------------------------------------------------------------
-- Decorations
------------------------------------------------------------------
local function tree(parent, pos, leafColor, height)
	height = height or 12
	local base = leafColor or C(72, 104, 52)
	vcyl(parent, height * 0.75, math.max(0.8, height * 0.09), pos + V(0, height * 0.375, 0), C(95, 75, 55), M.Wood)
	ball(parent, height * 0.6, pos + V(0, height * 0.85, 0), base, M.LeafyGrass, { CanCollide = false })
	ball(parent, height * 0.45, pos + V(height * 0.22, height * 0.72, height * 0.08), base:Lerp(C(0, 0, 0), 0.15), M.LeafyGrass, { CanCollide = false })
	ball(parent, height * 0.42, pos + V(-height * 0.2, height * 0.78, -height * 0.12), base:Lerp(C(150, 170, 80), 0.2), M.LeafyGrass, { CanCollide = false })
end

local function palm(parent, pos)
	-- a gently curved, ringed trunk
	local lean = rng:NextNumber(0, math.pi * 2)
	local dir = V(math.cos(lean), 0, math.sin(lean))
	local h = rng:NextNumber(15, 19)
	local n = 7
	local function at(t)
		return pos + dir * (t * t * 3.2) + V(0, t * h, 0)
	end
	for i = 0, n - 1 do
		local a, b = at(i / n), at((i + 1) / n)
		local d = 1.6 - 0.6 * i / n
		local seg = box(parent, V((b - a).Magnitude + 0.25, d, d), CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), i % 2 == 0 and C(128, 98, 66) or C(112, 86, 58), M.Wood)
		seg.Shape = Enum.PartType.Cylinder
	end
	local top = at(1)
	for k = 0, 2 do
		local a = math.rad(k * 120)
		ball(parent, 0.95, top + V(math.cos(a) * 0.7, -0.7, math.sin(a) * 0.7), C(105, 80, 40), SMOOTH, { CanCollide = false })
	end
	-- fronds: each one rises a little, then arches down
	local nc = { CanCollide = false, CastShadow = true }
	local fronds = rng:NextInteger(8, 10)
	for i = 0, fronds - 1 do
		local a = math.rad(i * 360 / fronds + rng:NextNumber(-12, 12))
		local col = rng:NextNumber() < 0.5 and C(68, 128, 48) or C(84, 144, 56)
		local cf0 = CFrame.new(top) * CFrame.Angles(0, a, 0) * CFrame.Angles(math.rad(rng:NextNumber(8, 22)), 0, 0)
		box(parent, V(2.3, 0.15, 5), cf0 * CFrame.new(0, 0, -2.5), col, M.LeafyGrass, nc)
		local cf1 = cf0 * CFrame.new(0, 0, -5) * CFrame.Angles(math.rad(-rng:NextNumber(38, 55)), 0, 0)
		box(parent, V(1.7, 0.12, 5), cf1 * CFrame.new(0, 0, -2.4), col:Lerp(C(150, 160, 70), 0.15), M.LeafyGrass, nc)
	end
end

local function streetLamp(parent, pos, outward)
	local dark = C(45, 47, 50)
	vcyl(parent, 14, 0.5, pos + V(0, 7, 0), dark, M.Metal)
	local tip = pos + outward * 3 + V(0, 14, 0)
	box(parent, V(0.3, 0.3, 3.2), CFrame.lookAt(pos + outward * 1.5 + V(0, 14, 0), tip), dark, M.Metal)
	box(parent, V(1.2, 0.35, 2), CFrame.lookAt(tip - V(0, 0.2, 0), tip - V(0, 0.2, 0) + outward), C(255, 245, 225), M.Neon)
end

local function cone(parent, pos, baseD, height, steps, color, topColor)
	for i = 0, steps - 1 do
		local t = i / steps
		local d = baseD * (1 - t)
		local col = (topColor and t > 0.75) and topColor or color
		vcyl(parent, height / steps, math.max(d, 2), pos + V(0, (i + 0.5) * height / steps, 0), col, M.Rock)
	end
end

-- simple airliner (decor)
local function airplane(parent, cf, color, scale, tail, stripe)
	local s = scale or 1
	local m = Instance.new("Model")
	m.Name = "Airplane"
	local col = color or C(245, 245, 248)
	tail = tail or C(30, 70, 150)
	stripe = stripe or tail
	local grey, dark, glassC = C(175, 178, 185), C(35, 37, 42), C(25, 35, 50)
	local function at(x, y, z, rot)
		return cf * CFrame.new(x * s, y * s, z * s) * (rot or CFrame.new())
	end
	local function P(size, x, y, z, c, mat, rot)
		return box(m, size * s, at(x, y, z, rot), c, mat or M.Metal)
	end
	local function oval(size, x, y, z, c, rot)
		local p = P(size, x, y, z, c, M.Metal, rot)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return p
	end
	-- fuselage, rounded nose and a tapering tail cone
	local body = P(V(30, 5, 5), 0, 4, 0, col, M.Metal, CFrame.Angles(0, math.rad(90), 0))
	body.Shape = Enum.PartType.Cylinder
	oval(V(5, 5, 8), 0, 4, -15, col)
	oval(V(4.4, 4.2, 11), 0, 4.4, 15.5, col)
	P(V(5.06, 0.5, 29), 0, 3.3, 0.5, stripe, SMOOTH) -- cheatline along the sides
	P(V(5.06, 0.25, 29), 0, 2.9, 0.5, tail, SMOOTH)
	-- cockpit windows and a row of passenger windows on each side
	P(V(3.6, 0.8, 1.2), 0, 5.4, -16.6, glassC, M.Glass, CFrame.Angles(math.rad(-35), 0, 0))
	for _, sx in ipairs({ -1, 1 }) do
		P(V(0.5, 0.7, 1.2), sx * 1.75, 5.25, -16.1, glassC, M.Glass, CFrame.Angles(0, math.rad(sx * 25), 0))
		for zz = -11.5, 12, 1.5 do
			P(V(0.08, 0.6, 0.6), sx * 2.5, 4.7, zz, glassC, M.Glass)
		end
		P(V(0.1, 2.4, 1.3), sx * 2.5, 4.1, -12.5, col:Lerp(C(0, 0, 0), 0.12), M.Metal) -- front door
	end
	-- swept wings with winglets, engines under them
	for _, sx in ipairs({ -1, 1 }) do
		local sweep = CFrame.Angles(0, math.rad(-sx * 24), 0)
		P(V(15.5, 0.6, 5), sx * 9.2, 2.9, 1.2, col, M.Metal, sweep)
		P(V(15.5, 0.62, 1.1), sx * 9.2, 2.92, 3.4, grey, M.Metal, sweep) -- flaps
		P(V(0.35, 2.6, 1.6), sx * 16.4, 4.0, 4.6, tail, M.Metal, CFrame.Angles(0, 0, math.rad(sx * 12)))
		local eng = P(V(5, 2.5, 2.5), sx * 6.2, 1.75, -1.4, grey, M.Metal, CFrame.Angles(0, math.rad(90), 0))
		eng.Shape = Enum.PartType.Cylinder
		local intake = P(V(0.2, 2.1, 2.1), sx * 6.2, 1.75, -3.95, dark, M.Metal, CFrame.Angles(0, math.rad(90), 0))
		intake.Shape = Enum.PartType.Cylinder
		P(V(0.5, 1.2, 2.2), sx * 6.2, 2.9, -0.8, grey, M.Metal) -- pylon
		-- tailplanes
		P(V(6, 0.4, 2.8), sx * 3.6, 5.0, 16.2, col, M.Metal, CFrame.Angles(0, math.rad(-sx * 22), 0))
	end
	-- the tail fin in the airline colour
	wedge(m, V(0.6, 7, 7) * s, at(0, 9.6, 15.6), tail, M.Metal)
	-- landing gear
	P(V(0.35, 1.6, 0.35), 0, 1.3, -11.5, grey)
	local nw = P(V(0.6, 1.1, 1.1), 0, 0.55, -11.5, dark, M.Fabric)
	nw.Shape = Enum.PartType.Cylinder
	for _, sx in ipairs({ -1, 1 }) do
		P(V(0.45, 2, 0.45), sx * 2.6, 1.4, 1.5, grey)
		for _, dz in ipairs({ 0.9, 2.1 }) do
			local w = P(V(0.8, 1.3, 1.3), sx * 2.6, 0.65, dz, dark, M.Fabric)
			w.Shape = Enum.PartType.Cylinder
		end
	end
	-- navigation lights
	box(m, V(0.4, 0.4, 0.4) * s, at(-16.6, 4.2, 5), C(255, 40, 40), M.Neon)
	box(m, V(0.4, 0.4, 0.4) * s, at(16.6, 4.2, 5), C(40, 255, 80), M.Neon)
	m.Parent = parent
	return m
end
WB.airplane = airplane

------------------------------------------------------------------
-- Buildings
------------------------------------------------------------------
local FLOOR = 10 -- studs per storey

-- Stone/brick building with recessed windows, shopfronts, balconies and roof details.
-- cf = centre of the footprint on the ground, front of the building = -Z
local function masonry(parent, cf, w, d, floors, p)
	local m = Instance.new("Model")
	m.Name = "Building"
	local H = floors * FLOOR
	local wall, mat = p.wall, p.mat or M.Concrete
	local trim = p.trim or wall:Lerp(Color3.new(1, 1, 1), 0.25)
	local glassC = p.glass or C(45, 55, 65)
	box(m, V(w, H, d), cf * CFrame.new(0, H / 2, 0), wall, mat)
	local first = p.upper and 0 or 1
	if not p.upper then
		if p.shop then
			box(m, V(w - 2, 7, d + 0.2), cf * CFrame.new(0, 4, 0), glassC, M.Glass, { Reflectance = 0.2 })
			box(m, V(w + 0.2, 7, d - 2), cf * CFrame.new(0, 4, 0), glassC, M.Glass, { Reflectance = 0.2 })
			if p.awning then
				box(m, V(w * 0.85, 0.3, 3), cf * CFrame.new(0, 8.2, -d / 2 - 1.5), p.awning, M.Fabric)
			end
		end
		box(m, V(w + 0.6, 0.8, d + 0.6), cf * CFrame.new(0, FLOOR, 0), trim, mat)
	end
	for i = first, floors - 1 do
		local y = i * FLOOR + 5
		box(m, V(w - 2, 5.5, d + 0.2), cf * CFrame.new(0, y, 0), glassC, M.Glass, { Reflectance = 0.15 })
		box(m, V(w + 0.2, 5.5, d - 2), cf * CFrame.new(0, y, 0), glassC, M.Glass, { Reflectance = 0.15 })
		if p.balcony and i >= 1 then
			box(m, V(w * 0.75, 0.4, 2.2), cf * CFrame.new(0, i * FLOOR + 1.6, -d / 2 - 1.1), trim, mat)
			box(m, V(w * 0.75, 1.8, 0.2), cf * CFrame.new(0, i * FLOOR + 2.7, -d / 2 - 2.1), C(30, 30, 32), M.Metal)
		end
	end
	-- piers between the windows (they make the windows look recessed)
	local py = first * FLOOR
	local ph = H - py
	if ph > 0 then
		local n = math.max(2, math.floor(w / 6))
		for k = 1, n - 1 do
			box(m, V(1.4, ph, d + 0.4), cf * CFrame.new(-w / 2 + k * w / n, py + ph / 2, 0), wall, mat)
		end
		local nd = math.max(2, math.floor(d / 6))
		for k = 1, nd - 1 do
			box(m, V(w + 0.4, ph, 1.4), cf * CFrame.new(0, py + ph / 2, -d / 2 + k * d / nd), wall, mat)
		end
	end
	-- roof
	box(m, V(w + 1.2, 1.2, d + 1.2), cf * CFrame.new(0, H + 0.6, 0), trim, mat)
	if p.mansard then
		box(m, V(w - 2, 7, d - 2), cf * CFrame.new(0, H + 4.7, 0), C(85, 95, 110), M.Slate)
		for k = -1, 1 do
			box(m, V(3, 3.5, 2), cf * CFrame.new(k * w / 4, H + 4.5, -d / 2 + 1), wall, mat)
		end
		box(m, V(2, 4, 4), cf * CFrame.new(w / 3, H + 9, 0), C(160, 90, 70), M.Brick)
	else
		local ac = rng:NextInteger(0, 2)
		for _ = 1, ac do
			box(m, V(4, 2.5, 3), cf * CFrame.new(rng:NextNumber(-w / 3, w / 3), H + 2.4, rng:NextNumber(-d / 3, d / 3)), C(175, 178, 182), M.Metal)
		end
		if p.waterTower then
			local wp = (cf * CFrame.new(w * 0.2, 0, d * 0.15)).Position
			for _, o in ipairs({ V(-2, 0, -2), V(2, 0, -2), V(-2, 0, 2), V(2, 0, 2) }) do
				box(m, V(0.4, 5, 0.4), CFrame.new(wp + o + V(0, H + 3.7, 0)), C(60, 50, 45), M.Metal)
			end
			vcyl(m, 8, 7, wp + V(0, H + 10, 0), C(115, 85, 60), M.WoodPlanks)
			cone(m, wp + V(0, H + 14, 0), 7.5, 3, 2, C(70, 60, 55))
		end
		if p.dish then
			local dsh = box(m, V(0.3, 3, 3), cf * CFrame.new(w / 4, H + 2.8, -d / 4) * CFrame.Angles(0, 0, math.rad(60)), C(230, 230, 230), M.Metal)
			dsh.Shape = Enum.PartType.Cylinder
		end
		if p.chimney then
			box(m, V(2.5, 5, 6), cf * CFrame.new(-w / 3, H + 3.5, 0), C(130, 70, 55), M.Brick)
		end
	end
	if p.neon then
		local col = Color3.fromHSV(rng:NextNumber(), 0.85, 1)
		box(m, V(1.2, math.min(H * 0.5, 28), 5), cf * CFrame.new(-w / 2 - 0.8, H * 0.55, -d / 2 + 4), col, M.Neon)
		box(m, V(w * 0.6, 4, 0.5), cf * CFrame.new(0, FLOOR + 3, -d / 2 - 0.5), Color3.fromHSV(rng:NextNumber(), 0.8, 1), M.Neon)
	end
	if p.billboard then
		box(m, V(w * 0.7, 12, 0.6), cf * CFrame.new(0, math.min(H - 8, 40), -d / 2 - 0.6), Color3.fromHSV(rng:NextNumber(), 0.7, 1), M.Neon)
	end
	m.Parent = parent
	return m
end

-- Modern glass tower with floor lines, fins, crown and optional setback
local function glassTower(parent, cf, w, d, H, p)
	local m = p.model or Instance.new("Model")
	m.Name = "Tower"
	local gc, fc = p.glass, p.frame or C(195, 200, 205)
	if H > 140 and not p.noSetback and rng:NextNumber() < 0.5 then
		local H1 = math.floor(H * 0.55)
		glassTower(parent, cf, w, d, H1, { glass = gc, frame = fc, model = m, noSetback = true, noCrown = true })
		glassTower(parent, cf * CFrame.new(0, H1, 0), w * 0.72, d * 0.72, H - H1, { glass = gc, frame = fc, model = m, noSetback = true, noBase = true })
		m.Parent = parent
		return m
	end
	box(m, V(w, H, d), cf * CFrame.new(0, H / 2, 0), gc, M.Glass, { Reflectance = 0.3 })
	local step = H > 200 and 20 or 10
	for y = step, H - 2, step do
		box(m, V(w + 0.3, 0.6, d + 0.3), cf * CFrame.new(0, y, 0), fc, M.Metal)
	end
	local n = math.max(2, math.floor(w / 9))
	for k = 1, n - 1 do
		box(m, V(0.6, H, d + 0.3), cf * CFrame.new(-w / 2 + k * w / n, H / 2, 0), fc, M.Metal)
	end
	local nd = math.max(2, math.floor(d / 9))
	for k = 1, nd - 1 do
		box(m, V(w + 0.3, H, 0.6), cf * CFrame.new(0, H / 2, -d / 2 + k * d / nd), fc, M.Metal)
	end
	if not p.noBase then
		box(m, V(w + 0.4, 1, d + 0.4), cf * CFrame.new(0, 9, 0), fc, M.Metal)
		box(m, V(10, 0.6, 4), cf * CFrame.new(0, 8, -d / 2 - 2), fc, M.Metal)
	end
	if not p.noCrown then
		box(m, V(w + 0.6, 2, d + 0.6), cf * CFrame.new(0, H + 1, 0), fc, M.Metal)
		box(m, V(w * 0.55, 6, d * 0.55), cf * CFrame.new(0, H + 5, 0), C(150, 155, 160), M.Metal)
		if H > 160 and rng:NextNumber() < 0.5 then
			vcyl(m, 30, 1, (cf * CFrame.new(0, H + 23, 0)).Position, C(200, 200, 205), M.Metal)
		end
	end
	m.Parent = parent
	return m
end

-- cheap background building for the skyline around the city
local function simpleBlock(parent, cf, w, d, H, color, mat, glassC)
	box(parent, V(w, H, d), cf * CFrame.new(0, H / 2, 0), color, mat)
	local strips = 0
	for y = 12, H - 6, 20 do
		strips += 1
		if strips > 6 then
			break
		end
		box(parent, V(w - 2, 6, d + 0.2), cf * CFrame.new(0, y, 0), glassC, M.Glass)
		box(parent, V(w + 0.2, 6, d - 2), cf * CFrame.new(0, y, 0), glassC, M.Glass)
	end
	box(parent, V(w + 0.8, 1, d + 0.8), cf * CFrame.new(0, H + 0.5, 0), color:Lerp(Color3.new(0, 0, 0), 0.2), mat)
end

------------------------------------------------------------------
-- City styles
------------------------------------------------------------------
local SUPER_COLORS = { C(255, 200, 0), C(120, 220, 30), C(255, 110, 0), C(20, 20, 22), C(245, 245, 245), C(200, 20, 30), C(30, 90, 200), C(212, 175, 55) }
local STYLES = {
	-- Sunny City: luxury Gulf-style city (glass towers, palms, supercars)
	luxury = {
		floors = { 8, 30 }, glass = 0.75, big = 0.55, palms = true,
		walls = { { C(232, 222, 200), M.Limestone }, { C(240, 238, 232), M.Concrete }, { C(215, 195, 160), M.Sandstone } },
		glassColors = { C(70, 120, 150), C(150, 170, 180), C(170, 145, 90), C(90, 140, 160), C(40, 60, 80) },
		windowGlass = C(60, 90, 110), frame = C(225, 225, 230),
		awnings = { C(212, 175, 55), C(30, 30, 30) },
		traffic = { "car", "car", "car", "taxi" }, taxiColor = C(240, 240, 240),
		superChance = 0.55, carColors = SUPER_COLORS,
	},
	modern = {
		floors = { 3, 14 }, glass = 0.45, big = 0.3, trees = true,
		walls = { { C(200, 196, 186), M.Concrete }, { C(150, 150, 155), M.Concrete }, { C(125, 80, 62), M.Brick }, { C(220, 214, 200), M.Limestone } },
		glassColors = { C(70, 95, 115), C(95, 120, 135), C(45, 60, 75) }, windowGlass = C(50, 60, 70), frame = C(190, 195, 200),
		awnings = { C(30, 70, 120), C(120, 30, 30), C(40, 90, 50) }, traffic = { "car", "car", "car", "taxi" },
	},
	nyc = {
		floors = { 6, 30 }, glass = 0.35, big = 0.55, trees = false, waterTower = 0.5, billboard = 0.15, lineColor = C(230, 190, 40),
		walls = { { C(140, 75, 55), M.Brick }, { C(110, 60, 45), M.Brick }, { C(190, 180, 165), M.Limestone }, { C(160, 150, 135), M.Concrete } },
		glassColors = { C(60, 80, 100), C(90, 105, 120), C(40, 45, 55) }, windowGlass = C(40, 48, 55), frame = C(160, 165, 170),
		awnings = { C(20, 60, 40), C(110, 20, 30), C(30, 30, 35) }, traffic = { "taxi", "taxi", "car", "car" },
	},
	barcelona = {
		floors = { 5, 7 }, glass = 0.05, big = 0.08, trees = true, balcony = 0.9,
		walls = { { C(225, 205, 170), M.Limestone }, { C(210, 180, 140), M.Sandstone }, { C(235, 222, 200), M.Limestone }, { C(200, 160, 120), M.Sandstone } },
		glassColors = { C(70, 95, 115) }, windowGlass = C(55, 50, 45), awnings = { C(170, 60, 40), C(40, 80, 60), C(200, 160, 60) },
		traffic = { "car", "car", "taxi" }, taxiColor = C(25, 25, 25),
	},
	paris = {
		floors = { 5, 7 }, glass = 0, big = 0, trees = true, balcony = 0.8, mansard = true,
		walls = { { C(226, 214, 188), M.Limestone }, { C(214, 204, 180), M.Limestone }, { C(232, 224, 205), M.Limestone } },
		glassColors = { C(70, 95, 115) }, windowGlass = C(45, 50, 55), awnings = { C(140, 30, 40), C(30, 60, 40), C(30, 40, 80) },
		traffic = { "car" }, lineColor = C(240, 240, 240),
	},
	tokyo = {
		floors = { 4, 18 }, glass = 0.3, big = 0.25, trees = false, neon = 0.6, leftHand = true,
		walls = { { C(205, 205, 205), M.Concrete }, { C(170, 170, 172), M.Concrete }, { C(225, 220, 210), M.Concrete }, { C(120, 120, 125), M.Granite } },
		glassColors = { C(60, 75, 90), C(90, 110, 125) }, windowGlass = C(50, 58, 66),
		traffic = { "car", "car", "taxi" }, taxiColor = C(30, 70, 40),
	},
	dubai = {
		floors = { 8, 30 }, glass = 0.8, big = 0.6, trees = false,
		walls = { { C(226, 196, 150), M.Sandstone }, { C(238, 216, 180), M.Limestone }, { C(214, 176, 128), M.Sandstone }, { C(240, 228, 206), M.Concrete } },
		glassColors = { C(190, 150, 90), C(170, 130, 80), C(200, 170, 120), C(110, 140, 150), C(160, 140, 90) }, windowGlass = C(90, 85, 70), frame = C(225, 210, 180),
		traffic = { "car", "car", "car" }, palms = true, superChance = 0.5, carColors = SUPER_COLORS,
	},
	madrid = {
		floors = { 5, 9 }, glass = 0.08, big = 0.15, trees = true, balcony = 0.95, mansard = true,
		walls = { { C(236, 226, 205), M.Limestone }, { C(220, 190, 150), M.Sandstone }, { C(190, 110, 80), M.Brick }, { C(242, 236, 222), M.Limestone } },
		glassColors = { C(70, 95, 115) }, windowGlass = C(45, 45, 50), awnings = { C(30, 80, 50), C(150, 30, 40), C(95, 40, 125) },
		traffic = { "taxi", "car", "car", "bus" }, taxiColor = C(245, 245, 245),
	},
	london = {
		floors = { 3, 7 }, glass = 0.12, big = 0.1, trees = true, chimney = true, leftHand = true,
		walls = { { C(130, 70, 50), M.Brick }, { C(150, 95, 70), M.Brick }, { C(215, 210, 195), M.Limestone }, { C(95, 55, 45), M.Brick } },
		glassColors = { C(70, 90, 105) }, windowGlass = C(40, 45, 50), awnings = { C(25, 50, 35), C(90, 20, 30) },
		traffic = { "bus", "cab", "car", "car" },
	},
	rio = {
		floors = { 4, 14 }, glass = 0.15, big = 0.2, trees = true, balcony = 0.7, treeColor = C(60, 120, 45),
		walls = { { C(240, 240, 235), M.Concrete }, { C(235, 200, 150), M.Concrete }, { C(150, 200, 190), M.Concrete }, { C(240, 170, 150), M.Concrete } },
		glassColors = { C(80, 110, 130) }, windowGlass = C(50, 60, 70), traffic = { "car", "car", "taxi" },
	},
	cairo = {
		floors = { 4, 10 }, glass = 0, big = 0.1, trees = false, dish = true,
		walls = { { C(200, 170, 125), M.Sandstone }, { C(185, 155, 115), M.Sandstone }, { C(210, 190, 160), M.Concrete } },
		glassColors = { C(80, 100, 110) }, windowGlass = C(45, 45, 45), awnings = { C(160, 120, 60), C(60, 90, 120) },
		traffic = { "car", "car", "taxi" }, taxiColor = C(245, 245, 245),
	},
	agra = {
		floors = { 2, 5 }, glass = 0, big = 0, trees = true, balcony = 0.6, leftHand = true,
		walls = { { C(230, 150, 140), M.Concrete }, { C(240, 210, 120), M.Concrete }, { C(150, 200, 170), M.Concrete }, { C(220, 190, 160), M.Sandstone } },
		glassColors = { C(80, 100, 110) }, windowGlass = C(50, 50, 55), awnings = { C(230, 120, 30), C(180, 40, 90), C(40, 120, 160) },
		traffic = { "tuktuk", "tuktuk", "car" },
	},
	beijing = {
		floors = { 6, 20 }, glass = 0.4, big = 0.3, trees = true,
		walls = { { C(200, 195, 185), M.Concrete }, { C(180, 120, 100), M.Brick }, { C(225, 215, 195), M.Concrete }, { C(150, 150, 150), M.Concrete } },
		glassColors = { C(70, 110, 130), C(130, 150, 160), C(60, 90, 80) }, windowGlass = C(50, 60, 70), frame = C(200, 200, 205),
		awnings = { C(172, 34, 28), C(226, 172, 40), C(40, 110, 90) }, neon = 0.25,
		traffic = { "car", "car", "taxi", "bus" }, taxiColor = C(240, 200, 40),
	},
	sydney = {
		floors = { 6, 26 }, glass = 0.5, big = 0.3, trees = true, palms = true, leftHand = true,
		walls = { { C(214, 190, 150), M.Sandstone }, { C(235, 232, 225), M.Concrete }, { C(170, 110, 80), M.Brick } },
		glassColors = { C(70, 120, 150), C(120, 160, 180), C(40, 80, 110) }, windowGlass = C(55, 75, 90), frame = C(210, 210, 215),
		awnings = { C(0, 110, 60), C(255, 205, 0), C(30, 60, 120) },
		traffic = { "car", "car", "bus", "taxi" }, taxiColor = C(245, 245, 245),
	},
	riyadh = {
		floors = { 4, 22 }, glass = 0.45, big = 0.35, palms = true,
		walls = { { C(214, 190, 150), M.Sandstone }, { C(232, 220, 195), M.Limestone }, { C(196, 160, 115), M.Sandstone }, { C(240, 236, 226), M.Concrete } },
		glassColors = { C(70, 110, 130), C(150, 160, 165), C(40, 70, 90), C(170, 150, 100) }, windowGlass = C(55, 70, 80), frame = C(210, 210, 212),
		awnings = { C(0, 108, 53), C(160, 120, 60), C(30, 30, 30) },
		traffic = { "car", "car", "car", "taxi" }, taxiColor = C(245, 245, 245),
		superChance = 0.35, carColors = { C(245, 245, 245), C(20, 20, 22), C(190, 190, 195), C(212, 175, 55), C(245, 245, 245), C(120, 100, 80) },
	},
}

local function makeBuilding(parent, cf, w, d, st, big)
	local floors = rng:NextInteger(st.floors[1], st.floors[2])
	if big then
		floors = math.floor(floors * 1.3)
	end
	if rng:NextNumber() < st.glass then
		return glassTower(parent, cf, w, d, floors * FLOOR, { glass = pick(st.glassColors), frame = st.frame })
	end
	local wall = pick(st.walls)
	return masonry(parent, cf, w, d, floors, {
		wall = wall[1], mat = wall[2], glass = st.windowGlass, shop = true,
		awning = st.awnings and pick(st.awnings),
		balcony = st.balcony and rng:NextNumber() < st.balcony,
		mansard = st.mansard,
		waterTower = st.waterTower and rng:NextNumber() < st.waterTower,
		neon = st.neon and rng:NextNumber() < st.neon,
		billboard = st.billboard and rng:NextNumber() < st.billboard,
		dish = st.dish, chimney = st.chimney,
	})
end

------------------------------------------------------------------
-- Vehicles
------------------------------------------------------------------
-- Optional: real car models from the Toolbox.
-- Put Models in ServerStorage > CarModels named after a car id (hatch, toro, veleno)
-- or starting with "traffic" (traffic1, traffic2, ...) and they are used instead of the built-in cars.
-- All scripts inside them are deleted for safety.
local function customCar(def, cf, display)
	local lib = game:GetService("ServerStorage"):FindFirstChild("CarModels")
	if not lib then
		return nil
	end
	local src
	if def.name == "Traffic" then
		local list = {}
		for _, c in ipairs(lib:GetChildren()) do
			if c:IsA("Model") and string.sub(string.lower(c.Name), 1, 7) == "traffic" then
				table.insert(list, c)
			end
		end
		src = #list > 0 and list[rng:NextInteger(1, #list)] or nil
	else
		src = def.id and lib:FindFirstChild(def.id)
	end
	if not src or not src:IsA("Model") then
		return nil
	end
	local ok, result = pcall(function()
		local m = src:Clone()
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("LuaSourceContainer") or d:IsA("JointInstance") or d:IsA("Constraint") or d:IsA("WeldConstraint")
				or d:IsA("NoCollisionConstraint") or d:IsA("BodyMover") or d:IsA("Seat") or d:IsA("VehicleSeat")
				or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") or d:IsA("Sound") or d:IsA("Humanoid") then
				d:Destroy()
			end
		end
		local parts = 0
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				parts += 1
				d.Anchored = true
				d.CanCollide = false
			end
		end
		if parts == 0 then
			m:Destroy()
			return nil
		end
		m.PrimaryPart = nil
		m.WorldPivot = CFrame.new(m:GetPivot().Position)
		local _, size = m:GetBoundingBox()
		local alongX = size.X > size.Z
		local length = alongX and size.X or size.Z
		local want = (def.style == "super") and 13.4 or 12.8
		if length > 0 then
			m:ScaleTo(m:GetScale() * want / length)
		end
		local bcf, sz = m:GetBoundingBox()
		m.WorldPivot = CFrame.new(bcf.Position - V(0, sz.Y / 2, 0))
		local yaw = (alongX and 90 or 0) + (src:GetAttribute("Flip") and 180 or 0)
		m:PivotTo(cf * CFrame.Angles(0, math.rad(yaw), 0))
		local width = alongX and sz.Z or sz.X
		local root = box(m, V(math.clamp(width * 0.9, 4, 8), 1.2, want - 0.5), cf * CFrame.new(0, 0.6, 0), def.color, SMOOTH, {
			Name = "Root",
			Transparency = 1,
			CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 100, 1),
		})
		m.PrimaryPart = root
		local seat = Instance.new("VehicleSeat")
		seat.Name = "DriverSeat"
		seat.Size = V(2, 0.6, 2)
		seat.CFrame = cf * CFrame.new(0, math.max(1.5, sz.Y * 0.3), 1)
		seat.Anchored = true
		seat.Transparency = 1
		seat.HeadsUpDisplay = false
		seat.Disabled = display and true or false
		seat.Parent = m
		m.Name = def.name
		return m
	end)
	if ok then
		return result
	end
	warn("[WorldBuilder] custom car model failed: " .. tostring(result))
	return nil
end

local function carWheel(m, cf, x, z, dia, width, rimColor)
	local tire = box(m, V(width, dia, dia), cf * CFrame.new(x, dia / 2, z), C(38, 38, 42), M.Fabric)
	tire.Shape = Enum.PartType.Cylinder
	local rim = box(m, V(width + 0.04, dia * 0.66, dia * 0.66), cf * CFrame.new(x, dia / 2, z), rimColor, M.Metal, { Reflectance = 0.3 })
	-- spokes so the wheels read as wheels from a distance
	for k = 0, 2 do
		box(m, V(width + 0.07, dia * 0.6, dia * 0.1), cf * CFrame.new(x, dia / 2, z) * CFrame.Angles(math.rad(k * 60), 0, 0), rimColor:Lerp(C(255, 255, 255), 0.2), M.Metal)
	end
	rim.Shape = Enum.PartType.Cylinder
	local hub = box(m, V(width + 0.08, dia * 0.22, dia * 0.22), cf * CFrame.new(x, dia / 2, z), C(40, 40, 45), M.Metal)
	hub.Shape = Enum.PartType.Cylinder
	-- brake disc / caliper peeking through the rim
	box(m, V(width + 0.06, dia * 0.18, dia * 0.12), cf * CFrame.new(x, dia / 2 + dia * 0.2, z + dia * 0.12), C(200, 30, 30), SMOOTH)
end

-- cf = position on the ground, facing the direction the car should face (front is -Z)
function WB.buildCar(def, cf, display)
	local custom = customCar(def, cf, display)
	if custom then
		return custom
	end
	local m = Instance.new("Model")
	m.Name = def.name
	local root = box(m, V(6, 1.2, 12.5), cf * CFrame.new(0, 0.6, 0), def.color, SMOOTH, {
		Name = "Root",
		Transparency = 1,
		CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 100, 1),
	})
	m.PrimaryPart = root
	local col = def.color
	local paint = { Reflectance = 0.15 }
	local darker = col:Lerp(C(0, 0, 0), 0.25)
	local dark = C(22, 22, 26)
	local glass = C(20, 28, 38)
	local chrome = C(200, 200, 208)
	local glassX = { Reflectance = 0.25, Transparency = 0.1 }
	local R180 = CFrame.Angles(0, math.pi, 0)
	local seatY

	if def.style == "super" then
		-- low, wide supercar
		local W, L = 6.6, 13.4
		box(m, V(W - 1, 0.6, L - 1.5), cf * CFrame.new(0, 0.55, 0), dark)
		box(m, V(W, 1.1, L), cf * CFrame.new(0, 1.25, 0), col, SMOOTH, paint)
		for _, zz in ipairs({ -4.3, 4.3 }) do
			box(m, V(W + 0.02, 0.95, 3.1), cf * CFrame.new(0, 1.45, zz), dark) -- wheel arches
		end
		wedge(m, V(W, 0.6, 3.8), cf * CFrame.new(0, 2.1, -4.8), col, SMOOTH) -- sloped nose
		box(m, V(W, 0.6, 9.6), cf * CFrame.new(0, 2.1, 1.9), col, SMOOTH, paint) -- deck
		wedge(m, V(W - 1.2, 1.3, 2.8), cf * CFrame.new(0, 3.05, -1.6), glass, M.Glass) -- windscreen
		local cab = box(m, V(W - 1.3, 1.3, 2.2), cf * CFrame.new(0, 3.05, 0.9), glass, M.Glass)
		for k, v in pairs(glassX) do cab[k] = v end
		box(m, V(W - 1.2, 0.18, 2.3), cf * CFrame.new(0, 3.78, 0.9), col, SMOOTH, paint) -- roof
		wedge(m, V(W - 1.2, 1.3, 3.2), cf * CFrame.new(0, 3.05, 3.6) * R180, darker, SMOOTH) -- engine cover
		for i = 0, 3 do
			box(m, V(W - 2, 0.08, 0.25), cf * CFrame.new(0, 2.95 - i * 0.25, 3.0 + i * 0.6), dark) -- louvres
		end
		box(m, V(W + 0.04, 0.6, 2.2), cf * CFrame.new(0, 1.55, 1.9), dark) -- side intakes
		box(m, V(W + 0.3, 0.18, 1.3), cf * CFrame.new(0, 3.55, 6.1), dark) -- wing
		for _, x in ipairs({ -2.2, 2.2 }) do
			box(m, V(0.25, 1.0, 0.5), cf * CFrame.new(x, 2.95, 6.1), dark)
		end
		box(m, V(W - 0.6, 0.5, 0.4), cf * CFrame.new(0, 0.85, L / 2 + 0.1), dark) -- diffuser
		for _, x in ipairs({ -0.7, 0.7 }) do
			local ex = box(m, V(0.4, 0.5, 0.5), cf * CFrame.new(x, 1.0, L / 2 + 0.2) * CFrame.Angles(0, math.rad(90), 0), chrome, M.Metal)
			ex.Shape = Enum.PartType.Cylinder
		end
		box(m, V(W - 1.4, 0.18, 0.12), cf * CFrame.new(0, 2.15, L / 2 + 0.03), C(230, 20, 20), M.Neon) -- light bar
		for _, x in ipairs({ -2.3, 2.3 }) do
			box(m, V(1.6, 0.18, 0.5), cf * CFrame.new(x, 2.0, -L / 2 + 0.55), C(240, 248, 255), M.Neon) -- slim headlights
			box(m, V(1.6, 0.4, 0.3), cf * CFrame.new(x, 1.05, -L / 2 - 0.05), dark) -- front intakes
			box(m, V(0.5, 0.3, 0.6), cf * CFrame.new(x * 1.33, 2.9, -1.2), col, SMOOTH) -- mirrors
		end
		box(m, V(W - 0.4, 0.15, 0.8), cf * CFrame.new(0, 0.75, -L / 2 - 0.2), dark) -- splitter
		local rimC = (col.R + col.G + col.B > 2.2) and C(30, 30, 34) or C(212, 175, 55)
		for _, x in ipairs({ -3.2, 3.2 }) do
			carWheel(m, cf, x, -4.3, 2.5, 1.2, rimC)
			carWheel(m, cf, x, 4.3, 2.6, 1.3, rimC)
		end
		seatY = 2.2
	elseif def.style == "suv" then
		-- tall family SUV: boxy cabin, roof rails, chunky wheels
		local W, L = 6.6, 13.4
		box(m, V(W - 0.8, 0.8, L - 1.2), cf * CFrame.new(0, 0.9, 0), dark) -- underbody
		box(m, V(W, 2.0, L), cf * CFrame.new(0, 2.1, 0), col, SMOOTH, paint) -- body
		for _, zz in ipairs({ -4.4, 4.4 }) do
			box(m, V(W + 0.1, 1.4, 3.4), cf * CFrame.new(0, 1.6, zz), dark) -- wheel arches (plastic cladding)
		end
		box(m, V(W + 0.08, 0.45, L - 7.4), cf * CFrame.new(0, 1.15, 0), dark) -- side skirts
		box(m, V(W, 0.35, 3.4), cf * CFrame.new(0, 3.2, -5.0), col, SMOOTH, paint) -- bonnet
		wedge(m, V(W - 0.4, 2.2, 1.8), cf * CFrame.new(0, 4.2, -2.7), glass, M.Glass) -- windscreen
		local cab = box(m, V(W - 0.4, 2.2, 7.6), cf * CFrame.new(0, 4.2, 1.9), glass, M.Glass)
		for k, v in pairs(glassX) do cab[k] = v end
		box(m, V(W - 0.2, 0.3, 9.4), cf * CFrame.new(0, 5.45, 1.1), col, SMOOTH, paint) -- roof
		for _, zz in ipairs({ 0.5, 3.6, 5.6 }) do
			box(m, V(W - 0.3, 2.2, 0.45), cf * CFrame.new(0, 4.2, zz), col, SMOOTH) -- pillars
		end
		for _, x in ipairs({ -2.6, 2.6 }) do
			box(m, V(0.25, 0.25, 8), cf * CFrame.new(x, 5.75, 1.2), chrome, M.Metal) -- roof rails
			box(m, V(0.4, 0.4, 0.6), cf * CFrame.new(x * 1.33, 4.0, -1.6), col, SMOOTH) -- mirrors
			box(m, V(1.5, 0.45, 0.15), cf * CFrame.new(x * 0.85, 2.75, -L / 2 - 0.03), C(240, 248, 255), M.Neon) -- headlights
			box(m, V(1.5, 0.12, 0.16), cf * CFrame.new(x * 0.85, 2.4, -L / 2 - 0.03), C(255, 255, 255), M.Neon) -- daytime strip
			box(m, V(0.6, 1.1, 0.15), cf * CFrame.new(x * 1.12, 3.0, L / 2 + 0.03), C(200, 20, 20), M.Neon) -- tall tail lights
		end
		box(m, V(3.2, 0.8, 0.1), cf * CFrame.new(0, 2.6, -L / 2 - 0.04), C(15, 15, 18)) -- grille
		box(m, V(3.3, 0.1, 0.12), cf * CFrame.new(0, 3.05, -L / 2 - 0.05), chrome, M.Metal)
		box(m, V(W + 0.1, 0.8, 0.5), cf * CFrame.new(0, 1.4, -L / 2 - 0.1), dark) -- bumpers
		box(m, V(W + 0.1, 0.8, 0.5), cf * CFrame.new(0, 1.4, L / 2 + 0.1), dark)
		box(m, V(W - 1.4, 0.2, 0.55), cf * CFrame.new(0, 1.05, -L / 2 - 0.15), chrome, M.Metal) -- skid plate
		local spare = box(m, V(0.9, 2.6, 2.6), cf * CFrame.new(0, 3.0, L / 2 + 0.6) * CFrame.Angles(0, math.rad(90), 0), C(38, 38, 42), M.Fabric)
		spare.Shape = Enum.PartType.Cylinder
		for _, zz in ipairs({ -L / 2 - 0.37, L / 2 + 0.37 }) do
			box(m, V(1.5, 0.45, 0.06), cf * CFrame.new(0, 1.6, zz), C(245, 245, 245)) -- number plates
		end
		for _, x in ipairs({ -3.25, 3.25 }) do
			for _, zz in ipairs({ -4.4, 4.4 }) do
				carWheel(m, cf, x, zz, 2.9, 1.3, C(60, 62, 68))
			end
		end
		seatY = 3.0
	else
		-- everyday sedan
		local W, L = 6.2, 12.8
		box(m, V(W - 0.8, 0.7, L - 1), cf * CFrame.new(0, 0.65, 0), dark) -- underbody
		box(m, V(W, 1.5, L), cf * CFrame.new(0, 1.65, 0), col, SMOOTH, paint) -- body
		for _, zz in ipairs({ -4.1, 4.1 }) do
			box(m, V(W + 0.02, 1.05, 3.0), cf * CFrame.new(0, 1.45, zz), dark) -- wheel arches
		end
		wedge(m, V(W - 0.1, 0.3, 3.4), cf * CFrame.new(0, 2.55, -4.7), col, SMOOTH) -- hood slope
		local cab = box(m, V(W - 0.6, 1.6, 5.4), cf * CFrame.new(0, 3.2, 0.9), glass, M.Glass)
		for k, v in pairs(glassX) do cab[k] = v end
		wedge(m, V(W - 0.6, 1.6, 1.9), cf * CFrame.new(0, 3.2, -2.75), glass, M.Glass) -- windscreen
		wedge(m, V(W - 0.6, 1.6, 1.5), cf * CFrame.new(0, 3.2, 4.35) * R180, glass, M.Glass) -- rear window
		box(m, V(W - 0.5, 0.22, 5.2), cf * CFrame.new(0, 4.1, 0.9), col, SMOOTH, paint) -- roof
		box(m, V(W - 0.55, 1.6, 0.4), cf * CFrame.new(0, 3.2, 0.7), col, SMOOTH) -- B-pillar
		box(m, V(W + 0.04, 1.1, 0.07), cf * CFrame.new(0, 1.75, 0.6), darker) -- door line
		for _, x in ipairs({ -W / 2 - 0.03, W / 2 + 0.03 }) do
			box(m, V(0.08, 0.15, 0.6), cf * CFrame.new(x, 2.2, -0.4), chrome, M.Metal) -- handles
			box(m, V(0.08, 0.15, 0.6), cf * CFrame.new(x, 2.2, 2.2), chrome, M.Metal)
			box(m, V(0.4, 0.35, 0.55), cf * CFrame.new(x * 1.08, 2.75, -1.6), col, SMOOTH) -- mirrors
		end
		box(m, V(W + 0.1, 0.6, 0.5), cf * CFrame.new(0, 1.15, -L / 2 - 0.1), dark) -- bumpers
		box(m, V(W + 0.1, 0.6, 0.5), cf * CFrame.new(0, 1.15, L / 2 + 0.1), dark)
		box(m, V(2.8, 0.55, 0.1), cf * CFrame.new(0, 1.95, -L / 2 - 0.03), C(15, 15, 18)) -- grille
		box(m, V(2.9, 0.08, 0.12), cf * CFrame.new(0, 2.25, -L / 2 - 0.04), chrome, M.Metal)
		for _, zz in ipairs({ -L / 2 - 0.37, L / 2 + 0.37 }) do
			box(m, V(1.5, 0.45, 0.06), cf * CFrame.new(0, 1.15, zz), C(245, 245, 245)) -- number plates
		end
		for _, x in ipairs({ -2.2, 2.2 }) do
			box(m, V(1.3, 0.35, 0.12), cf * CFrame.new(x, 2.05, -L / 2 - 0.03), C(240, 248, 255), M.Neon)
			box(m, V(1.3, 0.35, 0.12), cf * CFrame.new(x, 2.05, L / 2 + 0.03), C(200, 20, 20), M.Neon)
		end
		if def.taxi then
			box(m, V(1.8, 0.5, 0.7), cf * CFrame.new(0, 4.45, 0.9), C(255, 230, 120), M.Neon)
		end
		-- extra detail: side skirts, chrome window line, headlight glass and daytime strips,
		-- fog lights, a lip spoiler, twin exhausts and a little fin antenna
		box(m, V(W + 0.06, 0.3, L - 6.8), cf * CFrame.new(0, 0.95, 0), dark)
		box(m, V(W - 0.5, 0.08, 5.4), cf * CFrame.new(0, 2.42, 0.9), chrome, M.Metal)
		for _, x in ipairs({ -2.2, 2.2 }) do
			box(m, V(1.45, 0.5, 0.1), cf * CFrame.new(x, 2.05, -L / 2 - 0.08), C(200, 215, 230), M.Glass, { Transparency = 0.4, Reflectance = 0.4 })
			box(m, V(1.3, 0.08, 0.14), cf * CFrame.new(x, 1.8, -L / 2 - 0.05), C(255, 255, 255), M.Neon)
			box(m, V(0.5, 0.25, 0.12), cf * CFrame.new(x * 1.05, 0.95, -L / 2 - 0.37), C(255, 245, 210), M.Neon)
			local ex = box(m, V(0.35, 0.4, 0.4), cf * CFrame.new(x * 0.55, 0.8, L / 2 + 0.35) * CFrame.Angles(0, math.rad(90), 0), chrome, M.Metal)
			ex.Shape = Enum.PartType.Cylinder
		end
		box(m, V(W - 0.8, 0.12, 0.5), cf * CFrame.new(0, 2.5, L / 2 - 0.2), col:Lerp(C(0, 0, 0), 0.35), SMOOTH) -- lip spoiler
		wedge(m, V(0.3, 0.35, 0.9), cf * CFrame.new(0, 4.38, 3.0), dark, SMOOTH) -- fin antenna
		for _, x in ipairs({ -3.0, 3.0 }) do
			for _, zz in ipairs({ -4.1, 4.1 }) do
				carWheel(m, cf, x, zz, 2.5, 1.2, C(200, 203, 210))
			end
		end
		seatY = 2.5
	end
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = V(2, 0.6, 2)
	seat.CFrame = cf * CFrame.new(0, seatY, 1)
	seat.Anchored = true
	seat.Transparency = 1
	seat.HeadsUpDisplay = false
	seat.Parent = m
	if display then
		seat.Disabled = true
	end
	return m
end

local function buildBus(cf)
	local m = Instance.new("Model")
	m.Name = "Bus"
	local root = box(m, V(7, 1.2, 22), cf * CFrame.new(0, 0.6, 0), C(200, 20, 30), SMOOTH, { Name = "Root", Transparency = 1 })
	m.PrimaryPart = root
	local red = C(190, 20, 30)
	box(m, V(7, 12, 22), cf * CFrame.new(0, 6.9, 0), red, SMOOTH, { Reflectance = 0.1 })
	for _, y in ipairs({ 4.9, 9.9 }) do
		box(m, V(7.2, 2.4, 20), cf * CFrame.new(0, y, 0.3), C(30, 35, 45), M.Glass)
	end
	box(m, V(6.4, 2.6, 0.2), cf * CFrame.new(0, 5.0, -11.05), C(30, 35, 45), M.Glass)
	for _, x in ipairs({ -3.4, 3.4 }) do
		for _, zz in ipairs({ -7, 7 }) do
			local w = box(m, V(1, 2.6, 2.6), cf * CFrame.new(x, 1.3, zz), C(20, 20, 20))
			w.Shape = Enum.PartType.Cylinder
		end
	end
	return m
end

-- Indian auto-rickshaw: 3 wheels, open sides, curved canvas roof (front is -Z)
local function buildTukTuk(cf)
	local m = Instance.new("Model")
	m.Name = "Auto Rickshaw"
	local scheme = rng:NextNumber() < 0.6 and { C(35, 125, 60), C(245, 200, 30) } or { C(30, 30, 32), C(245, 200, 30) }
	local body, roofC = scheme[1], scheme[2]
	local dark = C(25, 25, 28)
	local chrome = C(200, 200, 208)
	local root = box(m, V(4, 1.2, 8), cf * CFrame.new(0, 0.6, 0), body, SMOOTH, { Name = "Root", Transparency = 1 })
	m.PrimaryPart = root
	box(m, V(4.0, 0.5, 6.4), cf * CFrame.new(0, 1.2, 1.1), dark) -- floor pan
	box(m, V(0.25, 1.4, 0.25), cf * CFrame.new(0, 1.6, -3.55) * CFrame.Angles(math.rad(-15), 0, 0), chrome, M.Metal) -- front fork
	-- front fairing + nose
	box(m, V(2.6, 1.4, 1.1), cf * CFrame.new(0, 2.6, -3.9), body, SMOOTH, { Reflectance = 0.1 })
	wedge(m, V(2.6, 1.7, 1.8), cf * CFrame.new(0, 3.85, -3.55), body, SMOOTH)
	local hl = box(m, V(0.3, 0.75, 0.75), cf * CFrame.new(0, 2.7, -4.5) * CFrame.Angles(0, math.rad(90), 0), C(255, 250, 225), M.Neon)
	hl.Shape = Enum.PartType.Cylinder
	box(m, V(0.9, 0.3, 2.1), cf * CFrame.new(0, 2.05, -3.4), body, SMOOTH) -- front mudguard
	-- windscreen, handlebar, driver seat
	box(m, V(3.8, 2.4, 0.15), cf * CFrame.new(0, 4.9, -2.55) * CFrame.Angles(math.rad(-8), 0, 0), C(170, 200, 215), M.Glass, { Transparency = 0.55 })
	box(m, V(2.8, 0.2, 0.2), cf * CFrame.new(0, 3.6, -2.0), chrome, M.Metal)
	box(m, V(1.8, 0.5, 1.4), cf * CFrame.new(0, 2.6, -0.7), dark, M.Fabric)
	box(m, V(1.8, 1.2, 0.3), cf * CFrame.new(0, 3.3, 0.1), dark, M.Fabric)
	-- passenger compartment: low sides, back panel, bench
	for _, sx in ipairs({ -1, 1 }) do
		box(m, V(0.2, 1.6, 4.4), cf * CFrame.new(sx * 2.2, 2.0, 2.1), body, SMOOTH, { Reflectance = 0.1 })
		box(m, V(0.18, 3.9, 0.18), cf * CFrame.new(sx * 2.25, 4.35, -2.4), dark, M.Metal) -- roof pillars
		box(m, V(0.18, 3.9, 0.18), cf * CFrame.new(sx * 2.25, 4.35, 4.25), dark, M.Metal)
		box(m, V(0.15, 0.9, 7.2), cf * CFrame.new(sx * 2.38, 5.85, 0.9), roofC, M.Fabric) -- canvas edge
	end
	box(m, V(4.5, 3.4, 0.25), cf * CFrame.new(0, 2.9, 4.35), body, SMOOTH, { Reflectance = 0.1 })
	box(m, V(4.0, 0.6, 1.6), cf * CFrame.new(0, 2.55, 3.2), C(90, 30, 30), M.Fabric) -- bench
	box(m, V(4.0, 1.9, 0.4), cf * CFrame.new(0, 3.75, 3.95), C(90, 30, 30), M.Fabric)
	-- curved canvas roof
	box(m, V(4.8, 0.25, 6.6), cf * CFrame.new(0, 6.35, 1.0), roofC, M.Fabric)
	local front = box(m, V(4.8, 1.1, 1.1), cf * CFrame.new(0, 5.95, -2.3), roofC, M.Fabric)
	front.Shape = Enum.PartType.Cylinder
	local back = box(m, V(4.8, 1.1, 1.1), cf * CFrame.new(0, 5.95, 4.3), roofC, M.Fabric)
	back.Shape = Enum.PartType.Cylinder
	-- rear lights + yellow number plate
	for _, sx in ipairs({ -1.6, 1.6 }) do
		box(m, V(0.5, 0.3, 0.1), cf * CFrame.new(sx, 2.2, 4.5), C(220, 30, 30), M.Neon)
	end
	box(m, V(1.6, 0.5, 0.08), cf * CFrame.new(0, 1.6, 4.5), C(250, 215, 40))
	-- three wheels
	carWheel(m, cf, 0, -3.4, 1.9, 0.55, chrome)
	carWheel(m, cf, -2.2, 3.0, 1.9, 0.6, chrome)
	carWheel(m, cf, 2.2, 3.0, 1.9, 0.6, chrome)
	return m
end

local CAR_COLORS = { C(240, 240, 240), C(25, 25, 28), C(160, 165, 170), C(30, 50, 90), C(140, 20, 25), C(90, 95, 100), C(215, 215, 210) }
local function trafficVehicle(st)
	local kind = pick(st.traffic or { "car" })
	if kind == "bus" then
		return buildBus(CFrame.new())
	elseif kind == "tuktuk" then
		return buildTukTuk(CFrame.new())
	end
	local color = pick(st.carColors or CAR_COLORS)
	if kind == "taxi" then
		color = st.taxiColor or C(250, 200, 20)
	elseif kind == "cab" then
		color = C(20, 20, 22)
	end
	local super = kind ~= "taxi" and kind ~= "cab" and rng:NextNumber() < (st.superChance or 0.12)
	local suv = not super and kind == "car" and rng:NextNumber() < 0.3
	return WB.buildCar({ name = "Traffic", color = color, taxi = kind == "taxi", style = super and "super" or (suv and "suv" or "hatch") }, CFrame.new(), true)
end

function WB.buildJet(cf, display)
	local m = Instance.new("Model")
	m.Name = "Private Jet"
	local white = C(245, 245, 250)
	local gold = C(212, 175, 55)
	local root = box(m, V(7, 2, 28), cf * CFrame.new(0, 1, 0), white, SMOOTH, {
		Name = "Root",
		Transparency = 1,
		CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 100, 1),
	})
	m.PrimaryPart = root
	local body = box(m, V(30, 6, 6), cf * CFrame.new(0, 5, 0) * CFrame.Angles(0, math.rad(90), 0), white, M.Metal)
	body.Shape = Enum.PartType.Cylinder
	local nose = ball(m, 6, (cf * CFrame.new(0, 5, -15)).Position, white, M.Metal)
	box(m, V(30, 0.7, 6), cf * CFrame.new(0, 4, 1), white, M.Metal)
	box(m, V(30.2, 0.3, 1), cf * CFrame.new(0, 4.4, -1.4), gold, M.Metal)
	box(m, V(10, 0.5, 3), cf * CFrame.new(0, 7, 13), white, M.Metal)
	box(m, V(0.6, 7, 4), cf * CFrame.new(0, 10, 13), gold, M.Metal)
	box(m, V(6.2, 0.6, 20), cf * CFrame.new(0, 6.5, 0), gold, M.Metal)
	for zz = -9, 9, 3 do
		box(m, V(6.2, 1, 1.2), cf * CFrame.new(0, 5.6, zz), C(30, 40, 60), M.Glass)
	end
	for _, x in ipairs({ -4.2, 4.2 }) do
		local e = box(m, V(6, 2.4, 2.4), cf * CFrame.new(x, 6.8, 9) * CFrame.Angles(0, math.rad(90), 0), C(90, 90, 100), M.Metal)
		e.Shape = Enum.PartType.Cylinder
	end
	for _, p in ipairs({ V(0, 1, -11), V(-3, 1, 3), V(3, 1, 3) }) do
		box(m, V(0.5, 2, 0.5), cf * CFrame.new(p + V(0, 0.5, 0)), C(60, 60, 60))
		local w = box(m, V(0.8, 1.6, 1.6), cf * CFrame.new(p), C(20, 20, 20))
		w.Shape = Enum.PartType.Cylinder
	end
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = V(2, 0.6, 2)
	seat.CFrame = cf * CFrame.new(0, 8.4, -9)
	seat.Anchored = true
	seat.Color = C(140, 90, 50)
	seat.HeadsUpDisplay = false
	seat.Parent = m
	if display then
		seat.Disabled = true
	end
	label(nose, "PRIVATE JET", 5, gold, 12, 2)
	return m
end

local function rocket(parent, pos, scale)
	scale = scale or 1
	local m = Instance.new("Model")
	m.Name = "Rocket"
	vcyl(m, 50 * scale, 10 * scale, pos + V(0, 25 * scale + 2, 0), C(240, 240, 245), M.Metal)
	cone(m, pos + V(0, 52 * scale, 0), 10 * scale, 14 * scale, 6, C(220, 220, 225))
	vcyl(m, 2 * scale, 10.4 * scale, pos + V(0, 40 * scale, 0), C(30, 60, 160), M.Metal)
	for i = 0, 3 do
		local a = math.rad(i * 90)
		wedge(m, V(1, 10 * scale, 7 * scale), CFrame.new(pos + V(0, 7 * scale, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 7 * scale) * CFrame.Angles(0, math.rad(180), 0), C(60, 60, 70), M.Metal)
	end
	m.Parent = parent
	return m
end

-- 🛸 spaceship boarding stand: a little made-up "Star Hopper" shuttle hovering over a console
-- (opens 📱 Phone → Space, where you pick the Moon, Mars, Jupiter or Earth)
local function shipKiosk(parent, pos)
	local f = Instance.new("Model")
	f.Name = "SpaceshipBoarding"
	local k = box(f, V(7, 4, 3), CFrame.new(pos + V(0, 2, 0)), C(30, 30, 50), M.Metal)
	box(f, V(6, 1, 0.3), CFrame.new(pos + V(0, 3.6, -1.6)), C(120, 220, 255), M.Neon)
	vcyl(f, 0.4, 5, pos + V(0, 4.2, 0), C(120, 220, 255), M.Neon)
	local nc = { CanCollide = false, CastShadow = false }
	local c = pos + V(0, 8, 0)
	local body = ball(f, 1, c, C(235, 235, 240), M.Metal, nc)
	body.Size = V(3, 2.2, 7)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = body
	local glass = ball(f, 1, c + V(0, 0.7, -1.6), C(80, 170, 255), M.Glass, { CanCollide = false, CastShadow = false, Transparency = 0.25 })
	glass.Size = V(1.8, 1.4, 2.6)
	local gm = Instance.new("SpecialMesh")
	gm.MeshType = Enum.MeshType.Sphere
	gm.Parent = glass
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(3, 0.2, 2.4), CFrame.new(c + V(sx * 2.6, -0.2, 0.8)) * CFrame.Angles(0, 0, math.rad(sx * -12)), C(60, 60, 140), M.Metal, nc)
		box(f, V(0.4, 0.4, 0.3), CFrame.new(c + V(sx * 0.8, 0, 3.6)), C(255, 140, 40), M.Neon, nc)
	end
	label(k, "🛸 SPACESHIP\nMoon • Mars • Jupiter • Earth", 9, C(150, 230, 255), 16, 3.5)
	prompt(k, "Board Spaceship 🛸", "Astronauts only 👨‍🚀", "boardShip", nil, 0.3)
	f.Parent = parent
	return f
end

------------------------------------------------------------------
-- City generator: street grid, sidewalks, furniture, buildings, skyline, traffic
------------------------------------------------------------------
local ROAD_W = 24
local ASPHALT = C(52, 54, 58)

local function blockedBy(list, r, pad)
	pad = pad or 0
	for _, q in ipairs(list) do
		if r[1] < q[3] + pad and r[3] > q[1] - pad and r[2] < q[4] + pad and r[4] > q[2] - pad then
			return true
		end
	end
	return false
end

local function zebra(f, o, cx, cz, alongZ)
	for k = -2, 2 do
		if alongZ then
			box(f, V(1.8, 0.4, 5), CFrame.new(o + V(cx + k * 4, -0.12 + LIFT, cz)), C(235, 235, 235), SMOOTH, { CanCollide = false })
		else
			box(f, V(5, 0.4, 1.8), CFrame.new(o + V(cx, -0.12 + LIFT, cz + k * 4)), C(235, 235, 235), SMOOTH, { CanCollide = false })
		end
	end
end

local function trafficLight(f, pos, toward)
	local dark = C(40, 42, 45)
	vcyl(f, 13, 0.6, pos + V(0, 6.5, 0), dark, M.Metal)
	local armEnd = pos + toward * 7 + V(0, 13, 0)
	box(f, V(0.4, 0.4, 7), CFrame.lookAt(pos + toward * 3.5 + V(0, 13, 0), armEnd), dark, M.Metal)
	box(f, V(1.2, 3.4, 1.2), CFrame.new(armEnd - V(0, 1.6, 0)), C(25, 25, 28), M.Metal)
	ball(f, 0.7, armEnd - V(0, 0.6, 0), C(255, 40, 40), M.Neon, { CanCollide = false })
	ball(f, 0.7, armEnd - V(0, 2.6, 0), C(40, 255, 90), M.Neon, { CanCollide = false })
end

local function fillLots(f, o, r, st, res)
	local lot = { r[1] + 7, r[2] + 7, r[3] - 7, r[4] - 7 }
	local mx, mz = (lot[1] + lot[3]) / 2, (lot[2] + lot[4]) / 2
	local quarters = {
		{ lot[1], lot[2], mx, mz }, { mx, lot[2], lot[3], mz },
		{ lot[1], mz, mx, lot[4] }, { mx, mz, lot[3], lot[4] },
	}
	local free = {}
	for _, q in ipairs(quarters) do
		if not blockedBy(res, q, 2) then
			table.insert(free, q)
		end
	end
	if #free == 4 and rng:NextNumber() < st.big then
		local s = rng:NextNumber(0.62, 0.95)
		local w, d = (lot[3] - lot[1]) * s, (lot[4] - lot[2]) * s
		makeBuilding(f, CFrame.new(o + V(mx, 0, mz)) * CFrame.Angles(0, math.rad(90 * rng:NextInteger(0, 3)), 0), w, d, st, true)
		return
	end
	-- sometimes merge two quarters into one long building
	for _, q in ipairs(free) do
		local cx, cz = (q[1] + q[3]) / 2, (q[2] + q[4]) / 2
		local facing = (cz < mz) and 0 or 180
		local w, d = (q[3] - q[1]) - 3, (q[4] - q[2]) - 3
		makeBuilding(f, CFrame.new(o + V(cx, 0, cz)) * CFrame.Angles(0, math.rad(facing), 0), w, d, st, false)
	end
end

------------------------------------------------------------------
-- PEOPLE: pedestrians and tourists (real Roblox avatars that walk around)
------------------------------------------------------------------
local PEOPLE = {}
local function addPerson(spec)
	table.insert(PEOPLE, spec)
end
local SKINS = { C(255, 224, 189), C(241, 194, 125), C(224, 172, 105), C(198, 134, 66), C(141, 85, 36), C(92, 58, 32) }
local SHIRTS = { C(240, 240, 240), C(30, 30, 35), C(200, 40, 50), C(40, 90, 180), C(250, 200, 60), C(60, 150, 90), C(240, 130, 160), C(120, 80, 170), C(250, 140, 40), C(90, 190, 220), C(170, 150, 120) }
local PANTS = { C(40, 50, 80), C(30, 30, 35), C(200, 190, 160), C(90, 90, 95), C(60, 80, 120), C(120, 95, 70) }
local HAIRC = { C(30, 25, 20), C(70, 45, 30), C(140, 100, 60), C(210, 180, 120), C(130, 130, 130), C(160, 60, 30) }
local ANIM_WALK = "rbxassetid://507777826" -- Roblox default R15 walk
local ANIM_IDLE = "rbxassetid://507766388" -- Roblox default R15 idle
local ANIM_WAVE = "rbxassetid://507770239" -- Roblox default wave emote

local function loadAnim(hum, id)
	local ok, track = pcall(function()
		local animator = hum:FindFirstChildOfClass("Animator")
		if not animator then
			animator = Instance.new("Animator")
			animator.Parent = hum
		end
		local a = Instance.new("Animation")
		a.AnimationId = id
		return animator:LoadAnimation(a)
	end)
	return ok and track or nil
end

local function attach(model, partName, size, offset, color, mat, shape)
	local target = model:FindFirstChild(partName)
	if not target then
		return
	end
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = mat or SMOOTH
	p.CanCollide = false
	p.CanQuery = false
	p.Massless = true
	if shape then
		p.Shape = shape
	end
	p.CFrame = target.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = target
	w.Part1 = p
	w.Parent = p
	p.Parent = model
	return p
end

local function makePerson()
	local skin, shirt, pants = pick(SKINS), pick(SHIRTS), pick(PANTS)
	local ok, model = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor = skin
		desc.LeftArmColor = skin
		desc.RightArmColor = skin
		desc.TorsoColor = shirt
		desc.LeftLegColor = pants
		desc.RightLegColor = pants
		desc.HeightScale = rng:NextNumber(0.92, 1.06)
		desc.WidthScale = rng:NextNumber(0.9, 1.05)
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		return nil
	end
	model.Name = "Tourist"
	for _, n in ipairs({ "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm" }) do
		local p = model:FindFirstChild(n)
		if p then p.Color = shirt end
	end
	for _, n in ipairs({ "LeftFoot", "RightFoot" }) do
		local p = model:FindFirstChild(n)
		if p then p.Color = pick({ C(240, 240, 240), C(30, 30, 30), C(110, 70, 45) }) end
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	pcall(function()
		local styles = { "Buzz Cut", "Fade", "Afro", "Spiky", "Long Hair", "Long Hair", "Fade" }
		WB.applyHair(model, pick(styles), pick(HAIRC))
	end)
	local r = rng:NextNumber()
	if r < 0.22 then -- sun hat
		attach(model, "Head", V(0.15, 2.6, 2.6), CFrame.new(0, 0.55, 0) * CFrame.Angles(0, 0, math.rad(90)), C(235, 220, 180), M.Fabric, Enum.PartType.Cylinder)
		attach(model, "Head", V(0.7, 1.25, 1.25), CFrame.new(0, 0.85, 0) * CFrame.Angles(0, 0, math.rad(90)), C(235, 220, 180), M.Fabric, Enum.PartType.Cylinder)
	elseif r < 0.4 then -- cap
		local capC = pick(SHIRTS)
		attach(model, "Head", V(1.3, 0.45, 1.25), CFrame.new(0, 0.55, 0), capC, M.Fabric)
		attach(model, "Head", V(1.1, 0.12, 0.6), CFrame.new(0, 0.38, -0.8), capC, M.Fabric)
	end
	if rng:NextNumber() < 0.35 then -- backpack
		attach(model, "UpperTorso", V(1.3, 1.5, 0.6), CFrame.new(0, 0, 0.75), pick({ C(40, 60, 100), C(30, 30, 30), C(150, 40, 40), C(70, 90, 60) }), M.Fabric)
	end
	if rng:NextNumber() < 0.3 then -- camera on a strap
		attach(model, "UpperTorso", V(0.55, 0.4, 0.3), CFrame.new(0, -0.3, -0.65), C(25, 25, 25), M.Metal)
	end
	if rng:NextNumber() < 0.35 then -- sunglasses
		attach(model, "Head", V(0.9, 0.18, 0.1), CFrame.new(0, 0.12, -0.62), C(15, 15, 15), M.Glass)
	end
	return model, hum
end

local function zoneHasPlayers(id)
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr:GetAttribute("Zone") == id then
			return true
		end
	end
	return false
end

local function walkLoop(model, hum, spec)
	local hrp = model:FindFirstChild("HumanoidRootPart")
	local walk = loadAnim(hum, ANIM_WALK)
	local idle = loadAnim(hum, ANIM_IDLE)
	if idle then
		idle.Looped = true
		idle:Play()
	end
	local i = 2
	while model.Parent and hum.Health > 0 do
		if zoneHasPlayers(spec.zone) then
			if hrp and hrp.Anchored then
				hrp.Anchored = false
			end
			if hrp and spec.minY and hrp.Position.Y < spec.minY then
				model:PivotTo(CFrame.new(spec.path[1] + V(0, 5, 0)))
			end
			local target = spec.path[i]
			hum:MoveTo(target)
			if walk and not walk.IsPlaying then
				walk.Looped = true
				walk:Play(0.25)
				walk:AdjustSpeed(hum.WalkSpeed / 12)
			end
			local done = false
			local conn = hum.MoveToFinished:Connect(function()
				done = true
			end)
			local t = 0
			while not done and t < 14 do
				t += task.wait(0.25)
			end
			conn:Disconnect()
			i = i % #spec.path + 1
			if rng:NextNumber() < 0.2 then
				if walk then walk:Stop(0.3) end
				task.wait(rng:NextNumber(1.5, 4))
			end
		else
			if walk and walk.IsPlaying then
				walk:Stop(0.3)
			end
			-- nobody in this city: freeze the walker so the server doesn't have to simulate it
			if hrp and not hrp.Anchored then
				hrp.Anchored = true
			end
			task.wait(3)
		end
	end
end

local function idleLoop(model, hum, spec)
	local idle = loadAnim(hum, ANIM_IDLE)
	if idle then
		idle.Looped = true
		idle:Play()
	end
	if spec.wave then
		local wave = loadAnim(hum, ANIM_WAVE)
		while wave and model.Parent do
			task.wait(rng:NextNumber(6, 14))
			if zoneHasPlayers(spec.zone) then
				wave:Play()
			end
		end
	end
end

-- traditional Saudi clothes: white thobe with red shemagh + black agal, or a black abaya
local function saudiDress(model)
	local r = rng:NextNumber()
	if r > 0.88 then
		return -- a visitor in normal clothes
	end
	for _, c in ipairs(model:GetChildren()) do
		if c.Name == "CustomHair" or (c:IsA("BasePart") and c.Name == "Part") or c:IsA("Accessory") then
			c:Destroy()
		end
	end
	local abaya = r < 0.32
	local robe = abaya and C(18, 18, 20) or C(246, 246, 242)
	for _, n in ipairs({ "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg" }) do
		local p = model:FindFirstChild(n)
		if p then
			p.Color = robe
		end
	end
	for _, n in ipairs({ "LeftFoot", "RightFoot" }) do
		local p = model:FindFirstChild(n)
		if p then
			p.Color = abaya and C(20, 20, 20) or C(110, 75, 45)
		end
	end
	-- long robe down to the ankles
	attach(model, "LowerTorso", V(2.05, 2.7, 1.15), CFrame.new(0, -1.45, 0), robe, M.Fabric)
	if abaya then
		attach(model, "Head", V(1.32, 1.3, 1.0), CFrame.new(0, 0.12, 0.22), robe, M.Fabric)
		attach(model, "Head", V(1.36, 0.35, 1.36), CFrame.new(0, 0.62, 0), robe, M.Fabric)
	else
		local red = rng:NextNumber() < 0.7 and C(200, 38, 45) or C(250, 250, 250)
		attach(model, "Head", V(1.38, 0.5, 1.38), CFrame.new(0, 0.58, 0.02), red, M.Fabric)
		attach(model, "Head", V(1.36, 1.5, 0.3), CFrame.new(0, -0.05, 0.62), red, M.Fabric)
		for _, sx in ipairs({ -1, 1 }) do
			attach(model, "Head", V(0.2, 1.3, 1.1), CFrame.new(sx * 0.68, 0.05, 0.12), red, M.Fabric)
		end
		attach(model, "Head", V(1.44, 0.18, 1.44), CFrame.new(0, 0.78, 0.02), C(15, 15, 15), M.Fabric)
	end
end

-- people in the world never bump into players (you walk straight past them, e.g. out of the airport)
pcall(function()
	local PS = game:GetService("PhysicsService")
	for _, g in ipairs({ "NPC", "Players" }) do
		if not PS:IsCollisionGroupRegistered(g) then
			PS:RegisterCollisionGroup(g)
		end
	end
	PS:CollisionGroupSetCollidable("NPC", "Players", false)
end)
function WB.spawnPeople()
	local pf = folder("People", WORLD)
	for n, spec in ipairs(PEOPLE) do
		local model, hum = makePerson()
		if model and spec.zone == "saudi" then
			pcall(saudiDress, model)
		elseif model and spec.zone == "dubai" and rng:NextNumber() < 0.45 then
			pcall(saudiDress, model) -- Emirati kandura + ghutra, or an abaya
		elseif model and spec.zone == "india" and WB.sareeDress and rng:NextNumber() < 0.45 then
			pcall(WB.sareeDress, model)
		elseif model and spec.zone == "london" and WB.londonDress then
			-- London: guards, Beefeaters, gold statues, and umbrellas for about a third of the walkers
			if spec.path and not (spec.kingsGuard or spec.beefeater) and spec.umbrella == nil and rng:NextNumber() < 0.3 then
				spec.umbrella = true
			end
			pcall(WB.londonDress, model, spec)
		end
		if model then
			local hrp = model:FindFirstChild("HumanoidRootPart")
			local yOff = hum.HipHeight + hrp.Size.Y / 2
			model.PrimaryPart = hrp
			local function npcGroup(d)
				if d:IsA("BasePart") then
					d.CollisionGroup = "NPC"
				end
			end
			for _, d in ipairs(model:GetDescendants()) do
				npcGroup(d)
			end
			model.DescendantAdded:Connect(npcGroup)
			if spec.path then
				hum.WalkSpeed = rng:NextNumber(5, 8)
				model:PivotTo(CFrame.new(spec.path[1] + V(0, yOff + 0.5, 0)))
				model.Parent = pf:FindFirstChild("People_" .. tostring(spec.zone)) or (function()
					local zf = folder("People_" .. tostring(spec.zone), pf)
					zf:SetAttribute("Zone", spec.zone)
					return zf
				end)()
				pcall(function()
					hrp:SetNetworkOwner(nil)
				end)
				task.spawn(walkLoop, model, hum, spec)
			else
				if spec.steward then
					attach(model, "UpperTorso", V(2.1, 1.7, 1.1), CFrame.new(), C(215, 255, 40), M.Fabric)
				end
				if spec.guard then
					-- airport security: navy uniform, cap, and SECURITY on the back of the vest
					local navy = C(25, 35, 62)
					local vest = attach(model, "UpperTorso", V(2.15, 1.9, 1.15), CFrame.new(), navy, M.Fabric)
					attach(model, "UpperTorso", V(2.18, 0.3, 1.18), CFrame.new(0, -0.35, 0), C(230, 200, 40), M.Fabric)
					attach(model, "Head", V(1.4, 0.45, 1.4), CFrame.new(0, 0.66, 0), navy, M.Fabric)
					attach(model, "Head", V(1.2, 0.15, 0.7), CFrame.new(0, 0.48, -0.9), C(15, 15, 20), M.Fabric)
					for _, leg in ipairs({ "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg" }) do
						local lp = model:FindFirstChild(leg)
						if lp then
							attach(model, leg, lp.Size + V(0.05, 0, 0.05), CFrame.new(), C(20, 22, 30), M.Fabric)
						end
					end
					if vest then
						local sg = Instance.new("SurfaceGui")
						sg.Face = Enum.NormalId.Back
						sg.CanvasSize = Vector2.new(200, 100)
						local t = Instance.new("TextLabel")
						t.Size = UDim2.fromScale(1, 0.5)
						t.Position = UDim2.fromScale(0, 0.12)
						t.BackgroundTransparency = 1
						t.Text = "SECURITY"
						t.TextScaled = true
						t.Font = Enum.Font.GothamBlack
						t.TextColor3 = C(240, 210, 60)
						t.Parent = sg
						sg.Parent = vest
					end
				end
				if spec.photographer then
					local dark = C(25, 25, 28)
					attach(model, "Head", V(0.9, 0.75, 0.8), CFrame.new(0, 0, -1.05), dark, M.Metal)
					attach(model, "Head", V(0.9, 0.5, 0.5), CFrame.new(0, 0, -1.9) * CFrame.Angles(0, math.rad(90), 0), dark, M.Metal, Enum.PartType.Cylinder)
					attach(model, "UpperTorso", V(2.1, 1.7, 1.1), CFrame.new(), C(255, 140, 20), M.Fabric)
				end
				-- only the root is anchored, so the idle / wave animations can move the body
				for _, p in ipairs(model:GetDescendants()) do
					if p:IsA("BasePart") then
						p.Anchored = p == hrp
					end
				end
				if spec.diner then
					-- sitting at a table: thighs forward, lower legs down (the eating arm moves on each player's screen)
					for _, j in ipairs({ { "RightUpperLeg", "RightHip", 90 }, { "LeftUpperLeg", "LeftHip", 90 }, { "RightLowerLeg", "RightKnee", -90 }, { "LeftLowerLeg", "LeftKnee", -90 } }) do
						local part = model:FindFirstChild(j[1])
						local m6 = part and part:FindFirstChild(j[2])
						if m6 then
							m6.C0 = m6.C0 * CFrame.Angles(math.rad(j[3]), 0, 0)
						end
					end
					CollectionService:AddTag(model, "Diner")
					model:PivotTo(spec.cf * CFrame.new(0, 1.5, 0))
				else
					model:PivotTo(spec.cf * CFrame.new(0, yOff, 0))
				end
				model.Parent = pf:FindFirstChild("People_" .. tostring(spec.zone)) or (function()
					local zf = folder("People_" .. tostring(spec.zone), pf)
					zf:SetAttribute("Zone", spec.zone)
					return zf
				end)()
				task.spawn(idleLoop, model, hum, spec)
			end
		end
		if n % 3 == 0 then
			task.wait()
		end
	end
	print("[WorldBuilder] " .. #PEOPLE .. " people are walking around")
end

-- Signature street objects so every city is easy to recognise
local PROPS = {}
PROPS.phonebox = function(f, cf)
	local red = C(200, 20, 25)
	box(f, V(3.2, 8, 3.2), cf * CFrame.new(0, 4, 0), red, SMOOTH)
	for _, r in ipairs({ 0, 90, 180, 270 }) do
		local side = cf * CFrame.Angles(0, math.rad(r), 0)
		box(f, V(2.2, 4.2, 0.1), side * CFrame.new(0, 4.4, -1.62), C(220, 230, 235), M.Glass, { Transparency = 0.3 })
		box(f, V(2.2, 0.5, 0.1), side * CFrame.new(0, 7.2, -1.63), C(245, 245, 245), M.Neon)
	end
	box(f, V(3.5, 0.5, 3.5), cf * CFrame.new(0, 8.25, 0), red, SMOOTH)
	box(f, V(2.6, 0.6, 2.6), cf * CFrame.new(0, 8.75, 0), red, SMOOTH)
end
PROPS.postbox = function(f, cf)
	vcyl(f, 4, 1.7, (cf * CFrame.new(0, 2, 0)).Position, C(200, 20, 25), SMOOTH)
	vcyl(f, 0.5, 1.95, (cf * CFrame.new(0, 4.1, 0)).Position, C(200, 20, 25), SMOOTH)
	box(f, V(0.9, 0.15, 0.1), cf * CFrame.new(0, 3.2, -0.86), C(20, 20, 20))
end
PROPS.hydrant = function(f, cf)
	vcyl(f, 2.2, 0.9, (cf * CFrame.new(0, 1.1, 0)).Position, C(200, 30, 30), SMOOTH)
	ball(f, 0.95, (cf * CFrame.new(0, 2.25, 0)).Position, C(200, 30, 30), SMOOTH)
	box(f, V(1.6, 0.35, 0.35), cf * CFrame.new(0, 1.5, 0), C(200, 30, 30), SMOOTH)
end
PROPS.hotdog = function(f, cf)
	box(f, V(5, 3, 2.6), cf * CFrame.new(0, 2.2, 0), C(200, 205, 210), M.Metal, { Reflectance = 0.2 })
	for _, x in ipairs({ -1.8, 1.8 }) do
		local w = box(f, V(0.3, 1.2, 1.2), cf * CFrame.new(x, 0.6, -1.3), C(30, 30, 30))
		w.Shape = Enum.PartType.Cylinder
	end
	vcyl(f, 6, 0.2, (cf * CFrame.new(0, 6, 0)).Position, C(80, 80, 80), M.Metal)
	vcyl(f, 0.5, 7, (cf * CFrame.new(0, 8.6, 0)).Position, C(250, 200, 30), M.Fabric)
	vcyl(f, 0.6, 5, (cf * CFrame.new(0, 8.9, 0)).Position, C(30, 90, 190), M.Fabric)
end
PROPS.cafe = function(f, cf)
	for _, x in ipairs({ -2.5, 2.5 }) do
		local t = cf * CFrame.new(x, 0, 0)
		vcyl(f, 2.6, 0.3, (t * CFrame.new(0, 1.3, 0)).Position, C(40, 40, 40), M.Metal)
		vcyl(f, 0.2, 2.2, (t * CFrame.new(0, 2.65, 0)).Position, C(235, 235, 230), M.Marble)
		for _, zz in ipairs({ -1.6, 1.6 }) do
			box(f, V(1.2, 0.2, 1.2), t * CFrame.new(0, 1.6, zz), C(140, 30, 40), M.Wood)
			box(f, V(1.2, 1.4, 0.15), t * CFrame.new(0, 2.3, zz + (zz > 0 and 0.55 or -0.55)), C(140, 30, 40), M.Wood)
		end
	end
	vcyl(f, 7, 0.2, (cf * CFrame.new(0, 3.5, 0)).Position, C(80, 80, 80), M.Metal)
	vcyl(f, 0.4, 9, (cf * CFrame.new(0, 7, 0)).Position, C(150, 25, 35), M.Fabric)
end
PROPS.morris = function(f, cf)
	vcyl(f, 7, 3, (cf * CFrame.new(0, 3.5, 0)).Position, C(30, 80, 55), SMOOTH)
	vcyl(f, 5, 3.15, (cf * CFrame.new(0, 3.8, 0)).Position, C(235, 220, 180), M.Fabric)
	ball(f, 3.3, (cf * CFrame.new(0, 7.3, 0)).Position, C(30, 80, 55), SMOOTH)
end
PROPS.vending = function(f, cf)
	for k, x in ipairs({ -1.6, 1.6 }) do
		local col = k == 1 and C(230, 50, 60) or C(40, 120, 220)
		box(f, V(3, 6, 2.2), cf * CFrame.new(x, 3, 0), col, SMOOTH)
		box(f, V(2.6, 3, 0.1), cf * CFrame.new(x, 4, -1.12), C(255, 255, 245), M.Neon)
		box(f, V(2.6, 0.6, 0.1), cf * CFrame.new(x, 1.2, -1.12), C(20, 20, 20))
	end
end
PROPS.lanterns = function(f, cf)
	box(f, V(5, 0.3, 0.3), cf * CFrame.new(0, 7, 0), C(60, 40, 30), M.Wood)
	for _, x in ipairs({ -2.4, 2.4 }) do
		box(f, V(0.3, 7, 0.3), cf * CFrame.new(x, 3.5, 0), C(60, 40, 30), M.Wood)
	end
	for _, x in ipairs({ -1.2, 0, 1.2 }) do
		ball(f, 1.1, (cf * CFrame.new(x, 6.1, 0)).Position, C(230, 40, 30), M.Neon)
	end
end
PROPS.mosaicbench = function(f, cf)
	local tiles = { C(40, 120, 200), C(240, 200, 40), C(220, 60, 50), C(60, 170, 90), C(245, 245, 240), C(240, 130, 40) }
	for i = 0, 5 do
		box(f, V(1, 1.6, 1.6), cf * CFrame.new(-2.5 + i, 0.8, 0), tiles[i + 1], M.Slate)
		box(f, V(1, 1.4, 0.4), cf * CFrame.new(-2.5 + i, 2.2, 0.6), tiles[(i + 2) % 6 + 1], M.Slate)
	end
end
PROPS.orangetree = function(f, cf)
	box(f, V(3, 1.2, 3), cf * CFrame.new(0, 0.6, 0), C(150, 110, 80), M.Brick)
	vcyl(f, 5, 0.6, (cf * CFrame.new(0, 3, 0)).Position, C(95, 70, 50), M.Wood)
	ball(f, 5, (cf * CFrame.new(0, 6.2, 0)).Position, C(50, 110, 45), M.LeafyGrass, { CanCollide = false })
	for i = 0, 5 do
		local a = math.rad(i * 60)
		ball(f, 0.6, (cf * CFrame.new(math.cos(a) * 2.3, 6 + (i % 2), math.sin(a) * 2.3)).Position, C(250, 140, 20), SMOOTH, { CanCollide = false })
	end
end
PROPS.coconut = function(f, cf)
	box(f, V(4.5, 2.6, 2.4), cf * CFrame.new(0, 1.8, 0), C(240, 240, 235), SMOOTH)
	for i = 0, 7 do
		ball(f, 0.9, (cf * CFrame.new(-1.6 + (i % 4) * 1.05, 3.6, -0.5 + math.floor(i / 4) * 1)).Position, C(90, 150, 50), SMOOTH)
	end
	vcyl(f, 6, 0.2, (cf * CFrame.new(1.8, 3, 0)).Position, C(80, 80, 80), M.Metal)
	vcyl(f, 0.4, 7, (cf * CFrame.new(1.8, 6.1, 0)).Position, C(250, 210, 40), M.Fabric)
end
PROPS.spicestall = function(f, cf)
	box(f, V(6, 2.4, 2.6), cf * CFrame.new(0, 1.2, 0), C(130, 90, 55), M.Wood)
	local spice = { C(200, 60, 30), C(230, 170, 30), C(120, 70, 40), C(90, 120, 40), C(200, 120, 40) }
	for i = 0, 4 do
		local sp = cf * CFrame.new(-2.4 + i * 1.2, 2.6, -0.4)
		box(f, V(1.1, 0.8, 1.1), sp, C(210, 190, 150), M.Fabric)
		ball(f, 1, (sp * CFrame.new(0, 0.5, 0)).Position, spice[i + 1], M.Sand)
	end
	for _, x in ipairs({ -2.8, 2.8 }) do
		box(f, V(0.25, 6, 0.25), cf * CFrame.new(x, 3, 1.1), C(90, 60, 30), M.Wood)
	end
	wedge(f, V(6.6, 1.2, 3.6), cf * CFrame.new(0, 6.6, 0) * CFrame.Angles(0, math.pi, 0), pick({ C(200, 50, 50), C(40, 100, 170), C(230, 170, 40) }), M.Fabric)
end
PROPS.chai = function(f, cf)
	box(f, V(4, 2.6, 2.2), cf * CFrame.new(0, 1.3, 0), C(60, 110, 170), M.Wood)
	vcyl(f, 1, 1.2, (cf * CFrame.new(-0.8, 3.1, 0)).Position, C(190, 190, 195), M.Metal)
	vcyl(f, 0.8, 1, (cf * CFrame.new(0.8, 3, 0)).Position, C(150, 90, 50), M.Metal)
	for i = 0, 3 do
		vcyl(f, 0.5, 0.35, (cf * CFrame.new(-1.4 + i * 0.5, 2.85, -0.8)).Position, C(250, 250, 245), SMOOTH)
	end
	box(f, V(4.4, 0.2, 2.8), cf * CFrame.new(0, 5.4, 0), C(240, 120, 30), M.Fabric)
	for _, x in ipairs({ -1.9, 1.9 }) do
		box(f, V(0.2, 2.6, 0.2), cf * CFrame.new(x, 4.1, -1.1), C(90, 60, 30), M.Wood)
	end
end
PROPS.cow = function(f, cf)
	local white = C(235, 230, 220)
	local c = cf * CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(90), 0)
	box(f, V(2.2, 2.2, 4.2), c * CFrame.new(0, 2.6, 0), white, M.Fabric)
	box(f, V(1.3, 1.4, 1.8), c * CFrame.new(0, 3.3, -2.7), white, M.Fabric)
	box(f, V(1, 0.7, 0.5), c * CFrame.new(0, 2.9, -3.65), C(200, 160, 150), M.Fabric)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.2, 0.8, 0.2), c * CFrame.new(sx * 0.5, 4.3, -2.5) * CFrame.Angles(0, 0, sx * math.rad(25)), C(220, 200, 170), SMOOTH)
		for _, zz in ipairs({ -1.5, 1.5 }) do
			box(f, V(0.5, 1.5, 0.5), c * CFrame.new(sx * 0.75, 0.75, zz), white, M.Fabric)
		end
	end
	box(f, V(0.2, 1.6, 0.2), c * CFrame.new(0, 2.4, 2.2), white, M.Fabric)
	box(f, V(2.25, 0.5, 4.25), c * CFrame.new(0, 3.3, 0.5), C(220, 120, 40), M.Fabric) -- garland/blanket
end

PROPS.coffeecart = function(f, cf)
	local brass = C(200, 160, 70)
	box(f, V(4.6, 2.8, 2.4), cf * CFrame.new(0, 1.7, 0), C(120, 80, 45), M.Wood)
	box(f, V(4.8, 0.25, 2.6), cf * CFrame.new(0, 3.2, 0), C(230, 225, 210), M.Marble)
	for _, x in ipairs({ -1.7, 1.7 }) do
		local w = box(f, V(0.3, 1.2, 1.2), cf * CFrame.new(x, 0.6, -1.3), C(30, 30, 30))
		w.Shape = Enum.PartType.Cylinder
	end
	for i, x in ipairs({ -1.2, 0.2, 1.4 }) do
		local q = (cf * CFrame.new(x, 3.3, 0)).Position
		vcyl(f, 0.6, 0.9, q + V(0, 0.3, 0), brass, M.Metal)
		ball(f, 0.9 - i * 0.05, q + V(0, 0.9, 0), brass, M.Metal)
		vcyl(f, 0.35, 0.5, q + V(0, 1.45, 0), brass, M.Metal)
	end
	vcyl(f, 6, 0.2, (cf * CFrame.new(0, 3.5, 0.9)).Position, C(80, 80, 80), M.Metal)
	vcyl(f, 0.4, 7, (cf * CFrame.new(0, 6.6, 0.9)).Position, C(0, 108, 53), M.Fabric)
end
PROPS.majlis = function(f, cf)
	box(f, V(7, 0.9, 2.4), cf * CFrame.new(0, 0.45, 0), C(150, 40, 45), M.Fabric)
	box(f, V(7, 1.5, 0.6), cf * CFrame.new(0, 1.2, 0.95), C(170, 130, 70), M.Fabric)
	for x = -2.6, 2.6, 1.3 do
		box(f, V(1.1, 0.4, 0.9), cf * CFrame.new(x, 1.1, 0.3), pick({ C(200, 160, 60), C(40, 80, 140), C(160, 40, 50) }), M.Fabric)
	end
	for _, x in ipairs({ -3.6, 3.6 }) do
		box(f, V(0.25, 6.5, 0.25), cf * CFrame.new(x, 3.25, 1.4), C(90, 90, 95), M.Metal)
	end
	box(f, V(8, 0.15, 4), cf * CFrame.new(0, 6.3, 0) * CFrame.Angles(math.rad(-12), 0, 0), C(240, 235, 220), M.Fabric)
end

local CITY_PROPS = {
	london = { "phonebox", "postbox" }, nyc = { "hydrant", "hotdog" }, paris = { "cafe", "morris" },
	tokyo = { "vending", "lanterns" }, barcelona = { "mosaicbench", "orangetree" }, rio = { "coconut", "hydrant" },
	cairo = { "spicestall", "spicestall" }, agra = { "chai", "cow" }, madrid = { "cafe", "orangetree" },
	riyadh = { "coffeecart", "majlis" }, beijing = { "lanterns", "vending" }, sydney = { "cafe", "hydrant" },
}

local function cityGrid(z, opts)
	local o = z.origin
	local st = STYLES[opts.style]
	local f = folder("City", z.folder)
	local xs = opts.xLines or { -330, -220, -110, 0, 110, 220, 330 }
	local zs = opts.zLines or { -330, -220, -110, 0, 110 }
	local res = opts.reserved or {}
	local W = ROAD_W
	local outer = opts.outer or 560
	local pave = opts.pave or { -outer, -outer, outer, 124 }

	-- ground
	fillRect(z, pave[1], pave[2], pave[3], pave[4], M.Pavement)
	for _, q in ipairs(res) do
		if q.ground then
			fillRect(z, q[1], q[2], q[3], q[4], q.ground)
		end
	end
	for _, w in ipairs(opts.water or {}) do
		waterRect(z, w[1], w[2], w[3], w[4], w[5])
	end

	-- roads
	local function asphalt(cx, cz, sx, sz)
		box(f, V(sx, 0.4, sz), CFrame.new(o + V(cx, -0.15 + LIFT, cz)), ASPHALT, M.Asphalt, { CanCollide = false })
	end
	local lineCol = st.lineColor or C(235, 235, 235)
	local segH, segV = {}, {}
	for j, zz in ipairs(zs) do
		segH[j] = {}
		for i = 1, #xs - 1 do
			local x1, x2 = xs[i] + W / 2, xs[i + 1] - W / 2
			if not blockedBy(res, { x1, zz - W / 2, x2, zz + W / 2 }) then
				segH[j][i] = true
				asphalt((x1 + x2) / 2, zz, x2 - x1, W)
				box(f, V(x2 - x1 - 12, 0.4, 0.45), CFrame.new(o + V((x1 + x2) / 2, -0.13 + LIFT, zz)), lineCol, SMOOTH, { CanCollide = false })
			end
		end
	end
	for i, xx in ipairs(xs) do
		segV[i] = {}
		for j = 1, #zs - 1 do
			local z1, z2 = zs[j] + W / 2, zs[j + 1] - W / 2
			if not blockedBy(res, { xx - W / 2, z1, xx + W / 2, z2 }) then
				segV[i][j] = true
				asphalt(xx, (z1 + z2) / 2, W, z2 - z1)
				box(f, V(0.45, 0.4, z2 - z1 - 12), CFrame.new(o + V(xx, -0.13 + LIFT, (z1 + z2) / 2)), lineCol, SMOOTH, { CanCollide = false })
			end
		end
	end
	for i, xx in ipairs(xs) do
		for j, zz in ipairs(zs) do
			local e, w_, s, n = segH[j][i], segH[j][i - 1], segV[i][j], segV[i][j - 1]
			if e or w_ or s or n then
				asphalt(xx, zz, W, W)
				if xx == 0 or zz == 0 then
					if n then zebra(f, o, xx, zz - W / 2 - 3.5, true) end
					if s then zebra(f, o, xx, zz + W / 2 + 3.5, true) end
					if w_ then zebra(f, o, xx - W / 2 - 3.5, zz, false) end
					if e then zebra(f, o, xx + W / 2 + 3.5, zz, false) end
					if (e or s) and not blockedBy(res, { xx + W / 2, zz + W / 2, xx + W / 2 + 3, zz + W / 2 + 3 }) then
						trafficLight(f, o + V(xx + W / 2 + 1.5, 0, zz + W / 2 + 1.5), V(-1, 0, 0))
					end
					if (w_ or n) and not blockedBy(res, { xx - W / 2 - 3, zz - W / 2 - 3, xx - W / 2, zz - W / 2 }) then
						trafficLight(f, o + V(xx - W / 2 - 1.5, 0, zz - W / 2 - 1.5), V(1, 0, 0))
					end
				end
			end
		end
	end

	-- blocks: street furniture + buildings
	for i = 1, #xs - 1 do
		for j = 1, #zs - 1 do
			local r = { xs[i] + W / 2, zs[j] + W / 2, xs[i + 1] - W / 2, zs[j + 1] - W / 2 }
			if not blockedBy(res, r) then
				local cx, cz = (r[1] + r[3]) / 2, (r[2] + r[4]) / 2
				for _, c in ipairs({ { r[1] + 3, r[2] + 3 }, { r[3] - 3, r[2] + 3 }, { r[1] + 3, r[4] - 3 }, { r[3] - 3, r[4] - 3 } }) do
					local out = V(c[1] - cx, 0, c[2] - cz).Unit
					streetLamp(f, o + V(c[1], 0, c[2]), out)
				end
				local cp = CITY_PROPS[opts.style]
				if cp then
					local p1 = o + V(cx - 30, 0, r[2] + 2.5)
					local p2 = o + V(cx + 30, 0, r[4] - 2.5)
					pcall(PROPS[cp[1]], f, CFrame.lookAt(p1, p1 + V(0, 0, -1)))
					pcall(PROPS[cp[2]], f, CFrame.lookAt(p2, p2 + V(0, 0, 1)))
				end
				if st.palms then
					for _, p in ipairs({ { cx - 25, r[2] + 3 }, { cx + 25, r[2] + 3 }, { cx - 25, r[4] - 3 }, { cx + 25, r[4] - 3 },
						{ r[1] + 3, cz }, { r[3] - 3, cz } }) do
						palm(f, o + V(p[1], 0, p[2]))
					end
				elseif st.trees then
					for _, p in ipairs({ { cx - 18, r[2] + 3 }, { cx + 18, r[4] - 3 }, { r[1] + 3, cz + 18 }, { r[3] - 3, cz - 18 } }) do
						tree(f, o + V(p[1], 0, p[2]), st.treeColor, 11)
					end
				end
			end
			fillLots(f, o, r, st, res)
		end
		task.wait()
	end

	-- pedestrians walking around city blocks on the sidewalks
	do
		local free = {}
		for i = 1, #xs - 1 do
			for j = 1, #zs - 1 do
				local r = { xs[i] + W / 2, zs[j] + W / 2, xs[i + 1] - W / 2, zs[j + 1] - W / 2 }
				if not blockedBy(res, r) then
					table.insert(free, r)
				end
			end
		end
		for _ = 1, math.min(#free, opts.walkers or 10) do
			local r = table.remove(free, rng:NextInteger(1, #free))
			local e = 5
			local pts = {
				o + V(r[1] + e, 0, r[2] + e), o + V(r[3] - e, 0, r[2] + e),
				o + V(r[3] - e, 0, r[4] - e), o + V(r[1] + e, 0, r[4] - e),
			}
			if rng:NextNumber() < 0.5 then
				pts = { pts[4], pts[3], pts[2], pts[1] }
			end
			local start = rng:NextInteger(0, 3)
			local path = {}
			for k = 1, 4 do
				table.insert(path, pts[(k + start - 1) % 4 + 1])
			end
			addPerson({ zone = z.id, path = path, minY = o.Y - 20 })
		end
	end

	-- skyline ring around the city so it feels like a big city
	if opts.skyline ~= false then
		local sf = folder("Skyline", z.folder)
		local inner = xs[#xs] + W
		local cell = 55
		for gx = -outer, outer - cell, cell do
			for gz = -outer, 120 - cell, cell do
				local x1, z1, x2, z2 = gx, gz, gx + cell, gz + cell
				local inCity = x2 > -inner and x1 < inner and z2 > zs[1] - W
				if not inCity and rng:NextNumber() < (opts.skylineDensity or 0.5) and not blockedBy(res, { x1, z1, x2, z2 }) and not blockedBy(opts.noSkyline or {}, { x1, z1, x2, z2 }) then
					local w, d = rng:NextNumber(26, 46), rng:NextNumber(26, 46)
					local floors = rng:NextInteger(st.floors[1], math.max(st.floors[1], math.min(st.floors[2], 16)))
					local wall = pick(st.walls)
					local glassy = rng:NextNumber() < st.glass
					simpleBlock(sf, CFrame.new(o + V(gx + cell / 2, 0, gz + cell / 2)), w, d, floors * FLOOR,
						glassy and pick(st.glassColors) or wall[1], glassy and M.Glass or wall[2], st.windowGlass or C(50, 60, 70))
				end
			end
		end
	end

	-- moving traffic (animated on each player's computer)
	if TrafficFolder and opts.traffic ~= false then
		local lines = {}
		for j, zz in ipairs(zs) do
			local s, bs, be = nil, nil, nil
			for i = 1, #xs do
				if segH[j][i] then
					s = s or i
					if not bs or (i - s) > (be - bs) then
						bs, be = s, i
					end
				else
					s = nil
				end
			end
			if bs and be - bs >= 1 then
				table.insert(lines, { V(xs[bs], 0, zz), V(xs[be + 1], 0, zz) })
			end
		end
		for i, xx in ipairs(xs) do
			local s, bs, be = nil, nil, nil
			for j = 1, #zs do
				if segV[i][j] then
					s = s or j
					if not bs or (j - s) > (be - bs) then
						bs, be = s, j
					end
				else
					s = nil
				end
			end
			if bs and be - bs >= 1 then
				table.insert(lines, { V(xx, 0, zs[bs]), V(xx, 0, zs[be + 1]) })
			end
		end
		for n = #lines, 2, -1 do
			local k = rng:NextInteger(1, n)
			lines[n], lines[k] = lines[k], lines[n]
		end
		for n = 1, math.min(#lines, opts.trafficLines or 6) do
			for dirSign = 1, 2 do
				local A, B = lines[n][1], lines[n][2]
				if dirSign == 2 then
					A, B = B, A
				end
				local len = (B - A).Magnitude
				local dir = (B - A).Unit
				local right = dir:Cross(V(0, 1, 0))
				local off = right * (st.leftHand and -6 or 6)
				for _ = 1, 2 do
					local m = trafficVehicle(st)
					for _, p in ipairs(m:GetDescendants()) do
						if p:IsA("BasePart") then
							p.CanCollide = false
							p.CanQuery = false
							p.CanTouch = false
						end
					end
					m:SetAttribute("A", o + A + off)
					m:SetAttribute("B", o + B + off)
					m:SetAttribute("Speed", rng:NextNumber(28, 42))
					m:SetAttribute("Offset", rng:NextNumber(0, len))
					m:SetAttribute("Zone", z.id)
					m:PivotTo(CFrame.lookAt(o + A + off + V(0, 0.65 + LIFT, 0), o + B + off + V(0, 0.65 + LIFT, 0)))
					m.Parent = TrafficFolder
				end
			end
		end
	end
end

------------------------------------------------------------------
-- NPCs
------------------------------------------------------------------
local function blockNpc(name, colors)
	local m = Instance.new("Model")
	m.Name = name
	local hrp = box(m, V(2, 2, 1), CFrame.new(0, 3, 0), colors.shirt, SMOOTH, { Transparency = 1, Name = "HumanoidRootPart" })
	box(m, V(2, 2, 1), CFrame.new(0, 3, 0), colors.shirt, SMOOTH, { Name = "Torso" })
	box(m, V(1.2, 1.2, 1.2), CFrame.new(0, 4.6, 0), colors.skin, SMOOTH, { Name = "Head" })
	box(m, V(1, 2, 1), CFrame.new(-1.5, 3, 0), colors.skin, SMOOTH)
	box(m, V(1, 2, 1), CFrame.new(1.5, 3, 0), colors.skin, SMOOTH)
	box(m, V(1, 2, 1), CFrame.new(-0.5, 1, 0), colors.pants, SMOOTH)
	box(m, V(1, 2, 1), CFrame.new(0.5, 1, 0), colors.pants, SMOOTH)
	local h = Instance.new("Humanoid")
	h.Parent = m
	m.PrimaryPart = hrp
	return m, 3
end

function WB.npc(parent, name, cf, colors)
	colors = colors or {}
	colors.skin = colors.skin or C(234, 184, 146)
	colors.shirt = colors.shirt or C(60, 120, 200)
	colors.pants = colors.pants or C(40, 40, 60)
	local ok, model = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor = colors.skin
		desc.LeftArmColor = colors.skin
		desc.RightArmColor = colors.skin
		desc.TorsoColor = colors.shirt
		desc.LeftLegColor = colors.pants
		desc.RightLegColor = colors.pants
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	local yOff
	if ok and model then
		model.Name = name
		local hum = model:FindFirstChildOfClass("Humanoid")
		local hrp = model:FindFirstChild("HumanoidRootPart")
		yOff = hum.HipHeight + hrp.Size.Y / 2
		for _, n in ipairs({ "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm" }) do
			local p = model:FindFirstChild(n)
			if p then
				p.Color = colors.shirt
			end
		end
	else
		model, yOff = blockNpc(name, colors)
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	hum.DisplayName = name
	hum.NameDisplayDistance = 60
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	model.PrimaryPart = model:FindFirstChild("HumanoidRootPart")
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
		end
	end
	model:PivotTo(cf * CFrame.new(0, yOff, 0))
	model.Parent = parent
	return model
end

function WB.say(model, text)
	local head = model:FindFirstChild("Head")
	if not head then
		return
	end
	local old = head:FindFirstChild("Speech")
	if old then
		old:Destroy()
	end
	local bg = Instance.new("BillboardGui")
	bg.Name = "Speech"
	bg.Size = UDim2.new(10, 0, 2.5, 0)
	bg.StudsOffset = V(0, 3.5, 0)
	bg.MaxDistance = 80
	local f = Instance.new("TextLabel")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.TextColor3 = C(20, 20, 30)
	f.Font = Enum.Font.GothamBold
	f.TextScaled = true
	f.Text = text
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.3, 0)
	c.Parent = f
	f.Parent = bg
	bg.Parent = head
	task.delay(4, function()
		if bg.Parent then
			bg:Destroy()
		end
	end)
end

------------------------------------------------------------------
-- Hair (made from parts, welded to the head)
------------------------------------------------------------------
WB.HAIRSTYLES = { "Buzz Cut", "Fade", "Mohawk", "Afro", "Spiky", "Long Hair", "Bald" }

function WB.applyHair(character, style, color)
	local head = character:FindFirstChild("Head")
	if not head then
		return
	end
	local old = character:FindFirstChild("CustomHair")
	if old then
		old:Destroy()
	end
	for _, acc in ipairs(character:GetChildren()) do
		if acc:IsA("Accessory") then
			local handle = acc:FindFirstChild("Handle")
			local isHair = acc.AccessoryType == Enum.AccessoryType.Hair or (handle and handle:FindFirstChild("HairAttachment"))
			if isHair and handle then
				handle.Transparency = (style == "Default") and 0 or 1
			end
		end
	end
	if style == "Default" or style == "Bald" then
		return
	end
	local m = Instance.new("Model")
	m.Name = "CustomHair"
	local s = head.Size
	local hx, hy, hz = s.X, s.Y, s.Z
	local function piece(size, offset, shape)
		local p = Instance.new("Part")
		p.Size = size
		if shape then
			p.Shape = shape
			p.Size = size
		end
		p.Color = color
		p.Material = M.Fabric
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.Anchored = false
		p.CFrame = head.CFrame * offset
		local w = Instance.new("WeldConstraint")
		w.Part0 = head
		w.Part1 = p
		w.Parent = p
		p.Parent = m
		return p
	end
	if style == "Buzz Cut" then
		piece(V(hx * 1.04, hy * 0.18, hz * 1.04), CFrame.new(0, hy * 0.43, 0))
	elseif style == "Fade" then
		piece(V(hx * 1.05, hy * 0.32, hz * 1.05), CFrame.new(0, hy * 0.48, 0))
		piece(V(hx * 1.03, hy * 0.35, hz * 0.12), CFrame.new(0, hy * 0.2, hz * 0.48))
	elseif style == "Mohawk" then
		piece(V(hx * 1.03, hy * 0.1, hz * 1.03), CFrame.new(0, hy * 0.42, 0))
		for i = -2, 2 do
			local tall = hy * (0.55 - math.abs(i) * 0.08)
			piece(V(hx * 0.2, tall, hz * 0.2), CFrame.new(0, hy * 0.45 + tall / 2, i * hz * 0.2))
		end
	elseif style == "Afro" then
		piece(V(hx * 1.75, hx * 1.75, hx * 1.75), CFrame.new(0, hy * 0.45, hz * 0.08), Enum.PartType.Ball)
	elseif style == "Spiky" then
		piece(V(hx * 1.05, hy * 0.25, hz * 1.05), CFrame.new(0, hy * 0.45, 0))
		local spots = { { 0, 0 }, { -0.3, -0.3 }, { 0.3, -0.3 }, { -0.3, 0.3 }, { 0.3, 0.3 }, { 0, -0.4 }, { 0, 0.4 } }
		for _, sp in ipairs(spots) do
			local tilt = CFrame.Angles(math.rad(sp[2] * 60), 0, math.rad(-sp[1] * 60))
			piece(V(hx * 0.22, hy * 0.55, hz * 0.22), CFrame.new(sp[1] * hx, hy * 0.7, sp[2] * hz) * tilt * CFrame.Angles(0, math.rad(45), 0))
		end
	elseif style == "Long Hair" then
		piece(V(hx * 1.08, hy * 0.3, hz * 1.08), CFrame.new(0, hy * 0.47, 0))
		piece(V(hx * 1.08, hy * 1.5, hz * 0.2), CFrame.new(0, -hy * 0.15, hz * 0.52))
		piece(V(hx * 0.15, hy * 1.1, hz * 0.9), CFrame.new(-hx * 0.55, 0, hz * 0.05))
		piece(V(hx * 0.15, hy * 1.1, hz * 0.9), CFrame.new(hx * 0.55, 0, hz * 0.05))
	end
	m.Parent = character
end

------------------------------------------------------------------
-- Shops & airport
------------------------------------------------------------------
-- Shop with a real interior on the ground floor and offices above. Front faces local -Z.
local function shop(parent, cf, w, d, h, wallColor, title, titleColor)
	local f = Instance.new("Model")
	f.Name = title
	box(f, V(w, 1, d), cf * CFrame.new(0, 0.5, 0), C(225, 220, 210), M.Marble)
	box(f, V(w, h, 1), cf * CFrame.new(0, h / 2, d / 2), wallColor, M.Brick)
	box(f, V(1, h, d), cf * CFrame.new(-w / 2, h / 2, 0), wallColor, M.Brick)
	box(f, V(1, h, d), cf * CFrame.new(w / 2, h / 2, 0), wallColor, M.Brick)
	local side = (w - 10) / 2
	box(f, V(side, h - 4, 0.6), cf * CFrame.new(-w / 2 + side / 2, (h - 4) / 2 + 1, -d / 2), C(150, 180, 200), M.Glass, { Transparency = 0.55, Reflectance = 0.2 })
	box(f, V(side, h - 4, 0.6), cf * CFrame.new(w / 2 - side / 2, (h - 4) / 2 + 1, -d / 2), C(150, 180, 200), M.Glass, { Transparency = 0.55, Reflectance = 0.2 })
	box(f, V(w, 3, 1), cf * CFrame.new(0, h - 1.5, -d / 2), wallColor, M.Brick)
	box(f, V(10, h - 12, 1), cf * CFrame.new(0, 9 + (h - 12) / 2, -d / 2), wallColor, M.Brick)
	box(f, V(w + 2, 1, d + 2), cf * CFrame.new(0, h + 0.5, 0), C(70, 70, 75), M.Concrete)
	sign(f, title, cf * CFrame.new(0, h - 1.5, -d / 2 - 0.8), V(w * 0.6, 2.6, 0.4), C(25, 25, 30), titleColor)
	-- two floors of offices on top
	masonry(f, cf * CFrame.new(0, h + 1, 0), w + 2, d + 2, 2, { wall = wallColor, mat = M.Brick, trim = C(215, 210, 200), glass = C(45, 55, 65), upper = true })
	local light = Instance.new("PointLight")
	light.Range = 28
	light.Brightness = 0.8
	light.Parent = box(f, V(2, 0.3, 2), cf * CFrame.new(0, h - 0.3, 0), C(255, 250, 235), M.Neon)
	f.Parent = parent
	return f
end

------------------------------------------------------------------
-- FOOD: little food models (on snack counters and in your hand)
------------------------------------------------------------------
function WB.food(shape, color, anchored)
	local m = Instance.new("Model")
	m.Name = "Snack"
	local nc = { CanCollide = false, CanQuery = false, CanTouch = false, Anchored = anchored and true or false, Massless = true }
	local o = CFrame.new()
	local main
	if shape == "cone" then -- ice cream
		main = box(m, V(0.9, 0.5, 0.5), o * CFrame.Angles(0, 0, math.rad(90)), C(205, 150, 85), M.Sand, nc)
		main.Shape = Enum.PartType.Cylinder
		ball(m, 0.65, V(0, 0.45, 0), color, SMOOTH, nc)
	elseif shape == "cup" then -- drinks
		main = box(m, V(1, 0.55, 0.55), o * CFrame.Angles(0, 0, math.rad(90)), color, SMOOTH, nc)
		main.Shape = Enum.PartType.Cylinder
		local lid = box(m, V(0.1, 0.6, 0.6), CFrame.new(0, 0.52, 0) * CFrame.Angles(0, 0, math.rad(90)), C(245, 245, 245), SMOOTH, nc)
		lid.Shape = Enum.PartType.Cylinder
		box(m, V(0.08, 0.6, 0.08), CFrame.new(0.1, 0.85, 0), C(230, 60, 60), SMOOTH, nc)
	elseif shape == "burger" then
		main = box(m, V(0.35, 0.9, 0.9), o * CFrame.Angles(0, 0, math.rad(90)), C(200, 140, 70), SMOOTH, nc)
		main.Shape = Enum.PartType.Cylinder
		local p2 = box(m, V(0.2, 0.95, 0.95), CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.rad(90)), color, SMOOTH, nc)
		p2.Shape = Enum.PartType.Cylinder
		local p3 = box(m, V(0.08, 1, 1), CFrame.new(0, 0.38, 0) * CFrame.Angles(0, 0, math.rad(90)), C(90, 170, 60), SMOOTH, nc)
		p3.Shape = Enum.PartType.Cylinder
		ball(m, 0.95, V(0, 0.48, 0), C(210, 150, 75), SMOOTH, nc).Size = V(0.95, 0.4, 0.95)
	elseif shape == "hotdog" then
		main = box(m, V(0.5, 0.3, 1.2), o, C(215, 160, 85), SMOOTH, nc)
		box(m, V(0.3, 0.3, 1.4), CFrame.new(0, 0.18, 0), color, SMOOTH, nc)
		box(m, V(0.08, 0.05, 1.1), CFrame.new(0, 0.34, 0), C(250, 210, 40), SMOOTH, nc)
	elseif shape == "bowl" then -- ramen, paella, koshari, açaí
		main = box(m, V(0.4, 1.1, 1.1), o * CFrame.Angles(0, 0, math.rad(90)), C(245, 245, 240), SMOOTH, nc)
		main.Shape = Enum.PartType.Cylinder
		local top = box(m, V(0.06, 1, 1), CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)), color, SMOOTH, nc)
		top.Shape = Enum.PartType.Cylinder
		box(m, V(0.05, 0.05, 1.3), CFrame.new(0.2, 0.35, 0) * CFrame.Angles(math.rad(-20), 0, 0), C(200, 170, 120), SMOOTH, nc)
	elseif shape == "box" then -- fries, falafel, fish & chips
		main = box(m, V(0.8, 0.6, 0.5), o, color, SMOOTH, nc)
		for i = -2, 2 do
			box(m, V(0.1, 0.5, 0.1), CFrame.new(i * 0.14, 0.45, (i % 2) * 0.1 - 0.05), C(245, 205, 90), SMOOTH, nc)
		end
	elseif shape == "stick" then -- churros, skewers
		main = box(m, V(0.25, 1.3, 0.25), o * CFrame.Angles(0, 0, math.rad(10)), color, M.Sand, nc)
		box(m, V(0.4, 0.4, 0.3), CFrame.new(0, -0.6, 0), C(250, 250, 250), SMOOTH, nc)
	elseif shape == "slice" then -- pizza, pie
		main = Instance.new("WedgePart")
		main.Size = V(0.15, 0.9, 1.1)
		main.CFrame = CFrame.Angles(0, 0, math.rad(90))
		main.Color = color
		main.Material = SMOOTH
		for k, v in pairs(nc) do
			main[k] = v
		end
		main.Parent = m
	else -- "round": croissant, samosa, dates, macarons
		main = ball(m, 0.75, V(0, 0, 0), color, SMOOTH, nc)
		ball(m, 0.6, V(0.35, 0.05, 0), color:Lerp(C(255, 255, 255), 0.15), SMOOTH, nc)
	end
	main.Name = "Handle"
	m.PrimaryPart = main
	if not anchored then
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") and p ~= main then
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = main, p
				w.Parent = p
			end
		end
	end
	return m
end

local SNACK_LOOK = {
	home = { C(230, 60, 50), C(255, 255, 255), "SUNNY SNACKS" }, spain = { C(200, 30, 40), C(255, 200, 0), "CHURRERÍA" },
	madrid = { C(120, 40, 120), C(255, 255, 255), "BOCADILLOS" }, usa = { C(30, 60, 140), C(230, 40, 40), "NY STREET EATS" },
	japan = { C(200, 30, 40), C(255, 255, 255), "屋台 STREET FOOD" }, france = { C(25, 50, 120), C(255, 255, 255), "CRÊPERIE" },
	dubai = { C(20, 20, 24), C(212, 175, 55), "DESERT DELIGHTS" }, brazil = { C(20, 140, 60), C(255, 220, 0), "LANCHONETE" },
	london = { C(25, 60, 40), C(240, 240, 230), "FISH & CHIPS" }, egypt = { C(30, 90, 150), C(235, 200, 120), "CAIRO KITCHEN" },
	india = { C(240, 130, 30), C(255, 255, 255), "CHAAT & CHAI" }, space = { C(40, 45, 60), C(120, 200, 255), "SPACE FOOD" },
	zoo = { C(60, 120, 50), C(255, 230, 120), "ZOO CAFÉ" },
	china = { C(172, 34, 28), C(255, 215, 80), "饺子 DUMPLING HOUSE" }, australia = { C(0, 110, 60), C(255, 205, 0), "AUSSIE PIE SHOP" },
	saudi = { C(0, 108, 53), C(255, 255, 255), "QAHWA & KABSA" }, amazon = { C(40, 90, 40), C(250, 200, 60), "JUNGLE LODGE CAFÉ" },
}

-- snack counter: walk along it, each food has its own buy button
local function snackStand(parent, pos, facePos, menuId)
	local list = CAT and CAT.SNACKS and CAT.SNACKS[menuId]
	if not list then
		return
	end
	local look = SNACK_LOOK[menuId] or SNACK_LOOK.home
	local cf = CFrame.lookAt(pos, V(facePos.X, pos.Y, facePos.Z)) -- -Z faces customers
	local m = Instance.new("Model")
	m.Name = "Snack Counter"
	local W = 15
	box(m, V(W, 3.4, 3), cf * CFrame.new(0, 1.7, 0), look[1], M.Wood)
	box(m, V(W + 0.4, 0.3, 3.4), cf * CFrame.new(0, 3.55, -0.1), C(235, 235, 235), M.Marble)
	box(m, V(W, 9, 0.5), cf * CFrame.new(0, 4.5, 4.5), C(70, 55, 45), M.Wood)
	box(m, V(W, 0.3, 6), cf * CFrame.new(0, 0.15, 2.5), C(120, 110, 100), M.Concrete)
	for _, sx in ipairs({ -1, 1 }) do
		box(m, V(0.4, 9, 0.4), cf * CFrame.new(sx * (W / 2 - 0.2), 4.5, -1.3), C(80, 80, 85), M.Metal)
	end
	-- striped awning
	local n = 8
	for i = 0, n - 1 do
		local col = (i % 2 == 0) and look[1] or look[2]
		box(m, V(W / n, 0.3, 7), cf * CFrame.new(-W / 2 + (i + 0.5) * W / n, 9.2, 1) * CFrame.Angles(math.rad(-12), 0, 0), col, M.Fabric)
	end
	sign(m, look[3], cf * CFrame.new(0, 10.8, -1.9), V(W - 2, 2.2, 0.4), look[1], look[2])
	-- menu board
	local lines = {}
	for _, s in ipairs(list) do
		table.insert(lines, s.emoji .. " " .. s.name .. "  $" .. s.price)
	end
	local mb, mt = sign(m, table.concat(lines, "\n"), cf * CFrame.new(0, 6.6, 4.2), V(9, 4.2, 0.3), C(25, 25, 28), C(255, 240, 200))
	mt.Font = Enum.Font.Gotham
	-- the cook behind the counter
	pcall(function()
		local cook = WB.npc(m, "Snack Seller", cf * CFrame.new(-3, 0.3, 2.2) * CFrame.Angles(0, math.rad(180), 0), { shirt = C(250, 250, 250), pants = C(40, 40, 45), skin = pick(SKINS) })
		cook.Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		attach(cook, "Head", V(1.3, 0.9, 1.3), V(0, 0.75, 0), C(250, 250, 250), SMOOTH)
	end)
	-- food on display with a buy prompt each
	for i, s in ipairs(list) do
		local x = (i - (#list + 1) / 2) * 4.6
		local food = WB.food(s.shape, s.color, true)
		food:PivotTo(cf * CFrame.new(x, 4.25, -0.4))
		food.Parent = m
		local spot = box(m, V(3, 1, 1), cf * CFrame.new(x, 4.2, -1.9), C(255, 255, 255), SMOOTH, { Transparency = 1, CanCollide = false })
		local pp = prompt(spot, "Buy " .. s.name .. " " .. s.emoji, "$" .. s.price, "buySnack", menuId .. ":" .. i)
		pp.MaxActivationDistance = 5.5
	end
	local light = Instance.new("PointLight")
	light.Range = 16
	light.Brightness = 0.7
	light.Color = C(255, 230, 190)
	light.Parent = box(m, V(1, 0.2, 1), cf * CFrame.new(0, 8.6, 1.5), C(255, 245, 220), M.Neon)
	m.Parent = parent
	return m
end
WB.snackStand = snackStand

-- AIRPORT ✈️: a big glass terminal (check-in, departures and arrivals halls, shops, flight boards) with a curb and
-- drop-off road on the city side, and an apron with airliners at the gates on the other side.
-- When you fly in, you walk down the stairs of the plane at gate A1, into the arrivals hall and out of the terminal.
-- Agra has a small regional airport.
-- "KNOW ABOUT ..." history boards outside each airport
local HISTORY = {
	home = { "SUNNY CITY", "🏙️ Our home town by the sea (a made-up city, just for this game!)", "🏠 Buy a house, a car, a jet — or even a spaceship", "🚀 The Space Center flies you all the way to the Moon", "🦁 Visit the zoo, the beach and the big Ferris wheel" },
	spain = { "BARCELONA, SPAIN", "🏛️ The Romans founded it over 2,000 years ago, calling it Barcino", "⛪ Its famous giant basilica was started in 1882 — and is still being built!", "🏅 Barcelona hosted the Summer Olympic Games in 1992", "🗣️ People here speak Catalan as well as Spanish" },
	usa = { "NEW YORK, USA", "🇳🇱 It began as a Dutch town called New Amsterdam, renamed New York in 1664", "🗽 The Statue of Liberty was a gift from France, opened in 1886", "🚢 About 12 million new arrivals came through Ellis Island (1892–1954)", "🌳 Central Park opened in 1858, right in the middle of the city" },
	japan = { "TOKYO, JAPAN", "🎣 Tokyo was once a small fishing village called Edo", "👑 In 1868 it became the capital and got its name: 'Eastern Capital'", "🗼 Tokyo Tower (333 m) was finished in 1958", "🏅 Tokyo hosted the Olympic Games in 1964 and in 2021" },
	france = { "PARIS, FRANCE", "🏝️ It began over 2,000 years ago on a small island in the River Seine", "⛪ Work on Notre-Dame cathedral started in 1163", "🗼 The Eiffel Tower was built for the World's Fair of 1889", "🖼️ The Louvre was a royal palace before it became a museum in 1793" },
	dubai = { "DUBAI, UAE", "🦪 Dubai was once a small town of pearl divers and fishermen", "🛢️ Oil was found here in 1966 — and the city began to grow fast", "🇦🇪 The United Arab Emirates became one country in 1971", "🏙️ Today Dubai has the tallest building in the world: 828 m, opened in 2010" },
	brazil = { "RIO DE JANEIRO, BRAZIL", "⛵ Portuguese settlers founded the city in 1565", "🏛️ Rio was the capital of Brazil until 1960", "🚡 The cable car up the big rock in the bay opened in 1912", "🗿 The giant statue with open arms on the mountain was finished in 1931" },
	london = { "LONDON, ENGLAND", "🏛️ The Romans founded it almost 2,000 years ago, calling it Londinium", "🔥 The Great Fire of London burned much of the city in 1666", "🏰 The Tower of London was started in the 1070s", "🚇 London built the world's first underground railway in 1863" },
	egypt = { "CAIRO, EGYPT", "🔺 The Great Pyramid is about 4,500 years old", "📏 For over 3,800 years it was the tallest building on Earth", "🦁 The Sphinx — a lion with a human head — guards the pyramids", "🌊 The Nile, flowing through Cairo, is the longest river in Africa" },
	india = { "AGRA, INDIA", "🕌 The Taj Mahal was built of white marble between 1632 and 1653", "💛 An emperor built it in memory of his beloved wife", "🏰 Agra Fort is a huge red-stone fortress by the Yamuna river", "🌍 The Taj Mahal is a UNESCO World Heritage Site since 1983" },
	madrid = { "MADRID, SPAIN", "👑 Madrid became the capital of Spain in 1561", "🏰 Its Royal Palace is one of the biggest palaces in Europe", "🖼️ The Prado art museum opened in 1819", "⛰️ At about 650 m high, it is one of the highest capitals in Europe" },
	china = { "BEIJING, CHINA", "🧱 The Great Wall is over 21,000 km long and was built over 2,000 years", "🏯 The Forbidden City palace has almost 9,000 rooms", "🌊 The Yellow River is named after the yellow mud it carries", "🧭 Paper, the compass and fireworks were invented in China" },
	australia = { "SYDNEY, AUSTRALIA", "🪃 Aboriginal people have lived in Australia for more than 60,000 years", "🎭 The Opera House opened in 1973 — its roof looks like sails", "🌉 The Harbour Bridge (1932) is nicknamed 'the Coathanger'", "🦘 Kangaroos and koalas live in the wild only in Australia" },
	saudi = { "RIYADH, SAUDI ARABIA", "🌴 'Riyadh' means 'the gardens' — it grew around a desert oasis", "🏰 Masmak Fortress, made of mud bricks, was built around 1865", "🇸🇦 The Kingdom of Saudi Arabia was founded in 1932", "🏙️ From a small town it has grown into a city of over 7 million people" },
}
local function historyBoard(f, cf, info)
	local wood, frame = C(110, 80, 50), C(60, 45, 30)
	for _, sx in ipairs({ -10, 10 }) do
		box(f, V(0.8, 17, 0.8), cf * CFrame.new(sx, 8.5, 0.6), frame, M.Wood)
	end
	local back = box(f, V(22, 13, 0.5), cf * CFrame.new(0, 11, 0.4), frame, M.Wood)
	local panel = box(f, V(21, 12, 0.3), cf * CFrame.new(0, 11, 0), C(245, 235, 210), M.SmoothPlastic)
	box(f, V(23, 1.2, 2), cf * CFrame.new(0, 17.9, 0.4), wood, M.Wood) -- little roof
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 30
	sg.Parent = panel
	local function L(text, y, h, size, color, font)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Position = UDim2.new(0.04, 0, y, 0)
		t.Size = UDim2.new(0.92, 0, h, 0)
		t.Text = text
		t.TextScaled = true
		t.TextWrapped = true
		t.Font = font or Enum.Font.GothamMedium
		t.TextColor3 = color or C(50, 40, 30)
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.Parent = sg
		local lim = Instance.new("UITextSizeConstraint")
		lim.MaxTextSize = size
		lim.Parent = t
		return t
	end
	local title = L("📜 KNOW ABOUT " .. info[1], 0.03, 0.15, 60, C(140, 40, 30), Enum.Font.GothamBlack)
	title.TextXAlignment = Enum.TextXAlignment.Center
	for i = 2, #info do
		L(info[i], 0.2 + (i - 2) * 0.195, 0.18, 34)
	end
	return back
end

-- text on the BACK of a board or sign (so it says something from both sides)
local function backText(part, lines, bg, fg)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Back
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 25
	local fr = Instance.new("Frame")
	fr.Size = UDim2.fromScale(1, 1)
	fr.BackgroundColor3 = bg or C(25, 30, 45)
	fr.BorderSizePixel = 0
	fr.Parent = sg
	local list = Instance.new("UIListLayout")
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Parent = fr
	for i, line in ipairs(lines) do
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.new(0.94, 0, i == 1 and 0.2 or (0.78 / math.max(1, #lines - 1)), 0)
		t.Text = line
		t.TextScaled = true
		t.Font = i == 1 and Enum.Font.GothamBlack or Enum.Font.GothamMedium
		t.TextColor3 = i == 1 and C(255, 210, 80) or (fg or C(240, 240, 245))
		t.LayoutOrder = i
		t.Parent = fr
		local lim = Instance.new("UITextSizeConstraint")
		lim.MaxTextSize = i == 1 and 70 or 40
		lim.Parent = t
	end
	sg.Parent = part
	return sg
end

local function airportArea(z)
	local o = z.origin
	local f = folder("Airport", z.folder)
	local small = z.id == "india"
	local TW = small and 60 or 150 -- half width of the terminal
	local PS = small and 1.4 or 2 -- size of the airliners at the gates
	local Z1, Z2, H = 150, 200, small and 16 or 24 -- terminal: city-side wall, apron-side wall, height
	local exitX = small and -30 or -60 -- arrivals exit (city side)
	local white, glassC, steel = C(240, 240, 244), C(150, 185, 205), C(200, 204, 210)
	local nc = { CanCollide = false }
	fillRect(z, -320, 124, 320, 262, M.Concrete)
	-- drop-off road and curb in front
	box(f, V(TW * 2 + 40, 0.4, 12), CFrame.new(o + V(0, 0.05 + LIFT, 131)), C(50, 50, 55), M.Asphalt, { CanCollide = false })
	box(f, V(TW * 2 + 40, 0.42, 0.4), CFrame.new(o + V(0, 0.06 + LIFT, 131)), C(250, 200, 40), SMOOTH, { CanCollide = false })
	box(f, V(TW * 2 + 40, 0.8, 1), CFrame.new(o + V(0, 0.4, 137.5)), C(200, 200, 200), M.Concrete) -- curb
	-- terminal floor (inside) and the plaza under the roof
	box(f, V(TW * 2, 0.3, Z2 - Z1), CFrame.new(o + V(0, 0.15 + LIFT, (Z1 + Z2) / 2)), C(225, 222, 215), M.Marble)
	box(f, V(TW * 2 + 20, 0.25, Z1 - 138), CFrame.new(o + V(0, 0.12 + LIFT, (Z1 + 138) / 2)), C(205, 200, 192), M.Pavement)
	-- the arrival plane's position (gate A1) decides where the arrivals door is
	local arrPX = small and -25 or -100
	local arrPZ = small and 233 or 245
	local doorX, doorZ, doorY = arrPX - 2.5 * PS, arrPZ - 12.5 * PS, 2.9 * PS
	local rampL = doorY * 2
	local arrX = doorX - 3 - rampL - 2
	-- glass walls with real openings (so you can walk in and out)
	local function wallAlongX(zz, gaps, h)
		table.sort(gaps, function(a, b)
			return a[1] < b[1]
		end)
		local segs = {}
		local cur = -TW
		for _, g in ipairs(gaps) do
			table.insert(segs, { cur, g[1] - g[2] })
			cur = g[1] + g[2]
		end
		table.insert(segs, { cur, TW })
		for _, sg in ipairs(segs) do
			local len = sg[2] - sg[1]
			if len > 0.5 then
				box(f, V(len, h, 0.5), CFrame.new(o + V((sg[1] + sg[2]) / 2, h / 2, zz)), glassC, M.Glass, { Transparency = 0.35, Reflectance = 0.25 })
			end
		end
		for x = -TW, TW, 8 do
			local inGap = false
			for _, g in ipairs(gaps) do
				if math.abs(x - g[1]) < g[2] + 0.5 then
					inGap = true
				end
			end
			if not inGap then
				box(f, V(0.5, h, 0.9), CFrame.new(o + V(x, h / 2, zz)), steel, M.Metal)
			end
		end
		box(f, V(TW * 2, 0.6, 1.0), CFrame.new(o + V(0, 10.5, zz)), steel, M.Metal) -- transom
		for _, g in ipairs(gaps) do
			box(f, V(g[2] * 2, h - 10.5, 0.5), CFrame.new(o + V(g[1], 10.5 + (h - 10.5) / 2, zz)), glassC, M.Glass, { Transparency = 0.35 })
			box(f, V(g[2] * 2 + 1, 0.5, 2.2), CFrame.new(o + V(g[1], 10.6, zz)), C(40, 40, 45), M.Metal) -- door frame
			-- sliding doors standing open
			for _, sx in ipairs({ -1, 1 }) do
				box(f, V(g[2] * 0.9, 10, 0.2), CFrame.new(o + V(g[1] + sx * (g[2] + g[2] * 0.45), 5.2, zz + (zz == Z1 and 0.5 or -0.5))), C(190, 220, 235), M.Glass, { Transparency = 0.5, CanCollide = false })
			end
		end
	end
	wallAlongX(Z1, { { exitX, 6 }, { 0, 7 } }, H)
	wallAlongX(Z2, { { arrX, 5 } }, H)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(1.2, H, Z2 - Z1), CFrame.new(o + V(sx * TW, H / 2, (Z1 + Z2) / 2)), C(215, 215, 220), M.Concrete)
	end
	-- big floating roof with an overhang over the curb, and slim columns
	-- the roof doesn't cast a shadow, so the halls are bright like a real terminal full of daylight
	local noShadow = { CastShadow = false }
	box(f, V(TW * 2 + 24, 1.6, Z2 - Z1 + 30), CFrame.new(o + V(0, H + 0.8, (Z1 + Z2) / 2 - 7)), white, M.Metal, noShadow)
	box(f, V(TW * 2 + 24, 0.3, Z2 - Z1 + 30), CFrame.new(o + V(0, H - 0.2, (Z1 + Z2) / 2 - 7)), C(235, 220, 195), M.Wood, noShadow)
	for i = -3, 3 do
		box(f, V(TW * 2 + 24, 0.8, 2.5), CFrame.new(o + V(0, H + 1.8, (Z1 + Z2) / 2 - 7 + i * 6)), C(210, 215, 222), M.Metal, noShadow) -- roof ribs
	end
	-- rows of bright ceiling lights over the halls
	for x = -TW + 15, TW - 15, 30 do
		for _, zz in ipairs({ Z1 + 12, Z1 + 30 }) do
			local lp = box(f, V(16, 0.3, 3), CFrame.new(o + V(x, H - 0.5, zz)), C(255, 250, 235), M.Neon, { CanCollide = false, CastShadow = false })
			local sl = Instance.new("SurfaceLight")
			sl.Face = Enum.NormalId.Bottom
			sl.Range = H + 6
			sl.Angle = 120
			sl.Brightness = 1.6
			sl.Color = C(255, 245, 225)
			sl.Parent = lp
		end
	end
	for x = -TW + 10, TW - 10, 30 do
		if math.abs(x - exitX) > 9 and math.abs(x) > 9 then
			vcyl(f, H, 1.2, o + V(x, H / 2, 141), steel, M.Metal)
		end
	end
	sign(f, "✈ " .. string.upper(z.short) .. (small and " AIRPORT" or " INTERNATIONAL AIRPORT"), CFrame.new(o + V(0, H + 4, 135)), V(small and 34 or 64, small and 4 or 6, 0.6), C(20, 45, 90), white)
	-- inside: signs, flight boards, check-in, seats, shops, baggage belt
	local function hangSign(text, x, zz, w, bg, fg, rot)
		local cf = CFrame.new(o + V(x, H - 6, zz)) * (rot or CFrame.new())
		box(f, V(0.2, 4, 0.2), cf * CFrame.new(-w / 2 + 1, 3.5, 0), C(60, 60, 65), M.Metal, nc)
		box(f, V(0.2, 4, 0.2), cf * CFrame.new(w / 2 - 1, 3.5, 0), C(60, 60, 65), M.Metal, nc)
		local p, t = sign(f, text, cf, V(w, 2.4, 0.3), bg, fg)
		p.CanCollide = false
		return p, t
	end
	hangSign("🛫 DEPARTURES • CHECK-IN", 0, Z1 + 6, 22, C(250, 200, 40), C(20, 20, 25))
	hangSign("🛬 ARRIVALS • EXIT ➜ TAXI", exitX, Z1 + 6, 22, C(20, 45, 90), white)
	hangSign("🛬 ARRIVALS — BAGGAGE CLAIM", arrX + 10, Z2 - 6, 24, C(20, 45, 90), white, CFrame.Angles(0, math.pi, 0))
	local cities = { "SUNNY CITY", "NEW YORK", "TOKYO", "PARIS", "LONDON", "DUBAI", "RIO", "CAIRO", "MADRID", "BARCELONA", "RIYADH", "AGRA" }
	local lines = { "FLIGHT   TO              TIME   GATE  STATUS" }
	for i = 1, 6 do
		local dest = cities[(i * 5 + #z.id) % #cities + 1]
		local status = ({ "BOARDING", "ON TIME", "ON TIME", "DELAYED", "GATE OPEN", "ON TIME" })[i]
		table.insert(lines, string.format("WH %03d   %-14s  %02d:%02d   A%d    %s", 100 + i * 7 + #z.id, dest, 8 + i, (i * 17) % 60, (i % 3) + 1, status))
	end
	for _, bx in ipairs(small and { 20 } or { 30, 90 }) do
		local bp, bt = sign(f, table.concat(lines, "\n"), CFrame.new(o + V(bx, 9, Z1 + 3)) * CFrame.Angles(0, math.pi, 0), V(small and 22 or 26, 8, 0.4), C(15, 15, 22), C(255, 200, 60))
		bt.Font = Enum.Font.Code
		bp.CanCollide = false
		box(f, V(0.6, 5, 0.6), CFrame.new(o + V(bx, 2.5, Z1 + 3)), C(60, 60, 65), M.Metal, nc)
	end
	-- check-in counters
	for x = 20, TW - 20, small and 12 or 10 do
		box(f, V(8, 3.4, 2.4), CFrame.new(o + V(x, 1.9, Z2 - 18)), C(70, 75, 85), M.Metal, nc)
		box(f, V(8.2, 0.3, 2.8), CFrame.new(o + V(x, 3.7, Z2 - 18)), C(235, 235, 235), M.Marble, nc)
		box(f, V(7, 5, 0.4), CFrame.new(o + V(x, 7, Z2 - 15)), C(30, 70, 140), M.Metal, nc)
		box(f, V(3, 0.5, 2.2), CFrame.new(o + V(x + 3, 1.6, Z2 - 20.6)), C(40, 40, 45), M.Rubber, nc) -- bag scale/belt
	end
	if not small then
		-- security lanes
		for x = 30, 100, 14 do
			for _, sx in ipairs({ -2.2, 2.2 }) do
				box(f, V(0.8, 7, 1.4), CFrame.new(o + V(x + sx, 3.6, Z2 - 6)), C(120, 125, 130), M.Metal, nc)
			end
			box(f, V(5.2, 0.8, 1.4), CFrame.new(o + V(x, 7.4, Z2 - 6)), C(120, 125, 130), M.Metal, nc)
		end
		sign(f, "🛂 SECURITY — GATES A1–A3", CFrame.new(o + V(65, 11, Z2 - 6)) * CFrame.Angles(0, math.pi, 0), V(30, 2.4, 0.3), C(250, 200, 40), C(20, 20, 25)).CanCollide = false
	end
	-- waiting seats (rows of blue chairs)
	for _, rz in ipairs({ Z1 + 12, Z1 + 16 }) do
		for x = 15, (small and 50 or 120), 3 do
			box(f, V(2.6, 0.5, 2.2), CFrame.new(o + V(x, 1.8, rz)), C(30, 90, 170), SMOOTH, nc)
			box(f, V(2.6, 2.2, 0.4), CFrame.new(o + V(x, 3, rz + 1.1)), C(30, 90, 170), SMOOTH, nc)
		end
	end
	-- baggage carousel in the arrivals hall
	local cx = small and -10 or -95
	box(f, V(small and 14 or 22, 1.4, 6), CFrame.new(o + V(cx, 0.9, Z1 + 10)), C(70, 70, 75), M.Metal, nc)
	box(f, V(small and 13 or 21, 0.2, 5), CFrame.new(o + V(cx, 1.7, Z1 + 10)), C(30, 30, 32), M.Rubber, nc)
	local bagC = { C(200, 40, 50), C(40, 90, 180), C(30, 30, 30), C(240, 160, 30), C(60, 140, 80) }
	for i = 1, small and 4 or 7 do
		box(f, V(1.6, 1.1, 2.2), CFrame.new(o + V(cx - (small and 6 or 10) + i * 2.6, 2.4, Z1 + 10 + (i % 2 - 0.5) * 1.6)), bagC[i % #bagC + 1], M.Fabric, nc)
	end
	-- shops: duty free and a café (+ the city's own snack counter)
	if not small then
		sign(f, "🛍️ DUTY FREE", CFrame.new(o + V(-TW + 14, 9, Z2 - 10)) * CFrame.Angles(0, math.rad(-90), 0), V(16, 2.6, 0.3), C(110, 30, 90), white).CanCollide = false
		for k = 0, 3 do
			box(f, V(1.5, 6, 8), CFrame.new(o + V(-TW + 4, 3, Z2 - 30 + k * 9)), C(240, 240, 240), SMOOTH, nc)
			for y = 1.5, 5, 1.5 do
				for j = -2, 2 do
					box(f, V(0.8, 1.1, 0.8), CFrame.new(o + V(-TW + 5, y + 0.6, Z2 - 30 + k * 9 + j * 1.5)), bagC[(j + k + 3) % #bagC + 1], SMOOTH, nc)
				end
			end
		end
	end
	if z.id ~= "home" then
		snackStand(f, o + V(small and 45 or 120, 0, Z2 - 5), o + V(small and 45 or 120, 0, Z1 + 20), z.id)
	end
	for _, p in ipairs(small and { V(-50, 0, Z1 + 4), V(50, 0, Z1 + 4) } or { V(-140, 0, Z1 + 4), V(140, 0, Z1 + 4), V(-30, 0, Z1 + 4), V(30, 0, Z1 + 4) }) do
		box(f, V(4, 2, 4), CFrame.new(o + p + V(0, 1, 0)), C(150, 150, 150), M.Concrete, nc)
		tree(f, o + p + V(0, 2, 0), C(80, 140, 60), 7)
	end
	-- ENTRY / EXIT signs over the two front doors, and security guards beside them
	local white2 = C(255, 255, 255)
	local en = sign(f, "➜ ENTRY • DEPARTURES 🛫", CFrame.new(o + V(0, 12.5, Z1 - 0.9)), V(17, 2.6, 0.3), C(20, 140, 60), white2)
	en.CanCollide = false
	backText(en, { "🛫 DEPARTURES", "Check-in, flights and the pilot job are inside" }, C(20, 140, 60))
	local ex = sign(f, "⛔ EXIT ONLY • ARRIVALS 🛬", CFrame.new(o + V(exitX, 12.5, Z1 - 0.9)), V(17, 2.6, 0.3), C(190, 35, 35), white2)
	ex.CanCollide = false
	backText(ex, { "🚪 EXIT ➜ CITY", "Taxis and the city are outside" }, C(190, 35, 35))
	for _, gx in ipairs({ -9, 9, exitX - 8, exitX + 8 }) do
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(gx, 0.4, Z1 - 4), o + V(gx, 0.4, Z1 - 20)), guard = true })
	end
	-- FUN FLIGHT: hop in a small plane and fly it yourself, for free
	local fun = box(f, V(6, 4, 3), CFrame.new(o + V(30, 2, Z1 + 22)), C(230, 120, 20), M.Metal)
	box(f, V(5, 1, 0.3), CFrame.new(o + V(30, 4.8, Z1 + 20.4)), C(120, 220, 255), M.Neon)
	label(fun, "✈ FLY A PLANE — FREE!\nTake the controls for a fun flight", 6, C(255, 220, 150), 15, 3.5)
	prompt(fun, "Fun Flight ✈", "Fly a plane yourself", "funFlight", nil, 0.3)

	-- flight booking (check-in desk) and the pilot job desk
	local kiosk = box(f, V(8, 4, 3), CFrame.new(o + V(12, 2, Z1 + 22)), C(30, 90, 190), M.Metal)
	box(f, V(7, 3, 0.3), CFrame.new(o + V(12, 6, Z1 + 23.5)), C(10, 10, 20), M.Neon)
	label(kiosk, "✈ FLIGHTS — travel the world", 6, C(150, 210, 255), 14, 2.5)
	prompt(kiosk, "Book a Flight ✈", "Airport", "openTravel", "airport")
	local pilot = box(f, V(6, 4, 3), CFrame.new(o + V(-14, 2, Z1 + 22)), C(20, 40, 90), M.Metal)
	box(f, V(5, 1, 0.3), CFrame.new(o + V(-14, 4.8, Z1 + 20.4)), C(255, 200, 60), M.Neon)
	label(pilot, "👨‍✈️ PILOT JOB\nFly passengers, earn $$$", 6, C(255, 220, 120), 14, 3.5)
	prompt(pilot, "Pilot Job ✈", "Earn money + free trip", "pilotJob")

	-- APRON with the airliners at the gates
	box(f, V(TW * 2 + 40, 0.3, 62), CFrame.new(o + V(0, 0.12 + LIFT, Z2 + 31)), C(170, 170, 172), M.Concrete, { CanCollide = false })
	local looks = { { C(245, 245, 248), C(30, 70, 150) }, { C(245, 245, 248), C(200, 30, 45) }, { C(235, 238, 245), C(0, 120, 90) } }
	local gates = small and { arrPX } or { arrPX, 0, 100 }
	for i, px in ipairs(gates) do
		local pz = arrPZ
		local lk = looks[(i + #z.id) % #looks + 1]
		airplane(f, CFrame.new(o + V(px, 0, pz)), lk[1], PS, lk[2], lk[2])
		box(f, V(0.5, 0.34, 60), CFrame.new(o + V(px, 0.15 + LIFT, pz + 4)), C(250, 200, 40), SMOOTH, { CanCollide = false }) -- lead-in line
		sign(f, "A" .. i, CFrame.new(o + V(px + 9, H - 3, Z2 + 0.4)) * CFrame.Angles(0, math.pi, 0), V(5, 3, 0.3), C(250, 200, 40), C(20, 20, 25))
		if i > 1 then
			-- jet bridge from the terminal to the front door
			local dx, dz, dy = px - 2.5 * PS, pz - 12.5 * PS, 2.9 * PS
			local len = dz - Z2 - 2
			box(f, V(4.4, 5, len), CFrame.new(o + V(dx - 2.4, dy + 2.5, Z2 + len / 2)), C(195, 198, 204), M.Metal)
			box(f, V(5.2, 5.6, 3), CFrame.new(o + V(dx - 2.4, dy + 2.6, dz - 1.6)), C(70, 72, 78), M.Metal)
			box(f, V(1, dy, 1), CFrame.new(o + V(dx - 2.4, dy / 2, Z2 + len * 0.7)), C(90, 90, 95), M.Metal)
			for _, wx in ipairs({ -1.2, 1.2 }) do
				local w = box(f, V(0.8, 1.4, 1.4), CFrame.new(o + V(dx - 2.4 + wx, 0.7, Z2 + len * 0.7)), C(25, 25, 25), M.Rubber)
				w.Shape = Enum.PartType.Cylinder
			end
		end
		-- ground crew vehicles: baggage tug + carts, cones
		box(f, V(3, 2, 4.4), CFrame.new(o + V(px + 12, 1.2, pz - 22)), C(250, 200, 40), M.Metal)
		for k = 1, 2 do
			box(f, V(3.2, 1.6, 5), CFrame.new(o + V(px + 12, 1.4, pz - 22 + k * 6)), C(90, 95, 100), M.Metal)
		end
		for _, cp in ipairs({ V(px - 4, 0, pz - 40 * PS / 2), V(px + 4, 0, pz - 40 * PS / 2) }) do
			wedge(f, V(0.8, 1.4, 0.8), CFrame.new(o + cp + V(0, 0.7, 0)), C(255, 110, 20), SMOOTH)
		end
	end
	-- the AIRSTAIRS at gate A1: a real slope you walk down, on a little stairs truck
	local rampMid = V(doorX - 3 - rampL / 2, doorY / 2, doorZ)
	local ramp = wedge(f, V(3.4, doorY, rampL), CFrame.lookAt(o + rampMid, o + rampMid - V(1, 0, 0)), C(200, 200, 205), M.DiamondPlate)
	ramp.Name = "AirStairs"
	box(f, V(3.2, 0.4, 3.4), CFrame.new(o + V(doorX - 1.5, doorY - 0.2, doorZ)), C(200, 200, 205), M.DiamondPlate) -- top platform
	for k = 0, math.floor(rampL) - 1 do
		local t = (k + 0.5) / rampL
		box(f, V(0.9, 0.15, 3.3), CFrame.new(o + V(doorX - 3 - t * rampL, doorY * (1 - t) + 0.05, doorZ)), C(150, 150, 155), M.Metal, nc) -- steps
	end
	for _, sz in ipairs({ -1.75, 1.75 }) do
		local a = o + V(doorX, doorY + 3, doorZ + sz)
		local b = o + V(doorX - 3 - rampL, 3, doorZ + sz)
		box(f, V(0.2, 0.2, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), C(230, 230, 235), M.Metal, nc) -- handrails
		box(f, V(0.2, 0.2, 3), CFrame.new(o + V(doorX - 1.5, doorY + 3, doorZ + sz)) * CFrame.Angles(0, math.rad(90), 0), C(230, 230, 235), M.Metal, nc)
		for k = 0, 3 do
			local p = a:Lerp(b, k / 3)
			box(f, V(0.15, 3, 0.15), CFrame.new(p - V(0, 1.5, 0)), C(230, 230, 235), M.Metal, nc)
		end
	end
	box(f, V(5, 2.4, rampL * 0.8), CFrame.new(o + V(doorX - 3 - rampL / 2, 1.2, doorZ + 3.5)) * CFrame.Angles(0, math.rad(90), 0), C(250, 200, 40), M.Metal, nc) -- stairs truck
	z.arrival = {
		start = CFrame.lookAt(o + V(doorX - 1.5, doorY + 3.2, doorZ), o + V(doorX - 10, doorY + 3.2, doorZ)),
		path = {
			o + V(doorX - 3 - rampL - 2, 0, doorZ), o + V(arrX, 0, Z2 + 4), o + V(arrX, 0, Z2 - 6),
			o + V(exitX, 0, Z1 + 12), o + V(exitX, 0, Z1 - 4), o + V(exitX, 0, 140),
		},
	}
	-- other passengers getting off too
	addPerson({ zone = z.id, path = { o + V(-6, 0, 140), o + V(4, 0, Z1 + 14), o + V(60, 0, Z2 - 24), o + V(4, 0, Z1 + 14) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(30, 0, Z2 - 22), o + V(30, 0, Z2 - 18)) })

	local WELCOME = {
		spain = { C(170, 20, 30), C(255, 200, 0) }, usa = { C(20, 40, 100), C(255, 255, 255) }, japan = { C(255, 255, 255), C(200, 20, 40) },
		france = { C(20, 50, 140), C(255, 255, 255) }, dubai = { C(20, 20, 24), C(212, 175, 55) }, brazil = { C(20, 140, 60), C(255, 220, 0) },
		london = { C(170, 20, 30), C(255, 255, 255) }, egypt = { C(30, 30, 30), C(235, 200, 120) }, india = { C(255, 140, 30), C(20, 100, 40) },
		madrid = { C(245, 245, 245), C(95, 40, 125) }, saudi = { C(0, 108, 53), C(255, 255, 255) },
		china = { C(190, 20, 30), C(255, 215, 0) }, australia = { C(0, 110, 60), C(255, 205, 0) },
	}
	local wc = WELCOME[z.id]
	if wc then
		-- a low sign off to the left as you walk out (not in front of you, so the view of the city stays open)
		local wp = o + V(exitX - 30, 0, 144)
		local wcf = CFrame.lookAt(wp + V(0, 4.5, 0), o + V(exitX, 4.5, 128))
		local ws = sign(f, "WELCOME TO " .. string.upper(z.short) .. " " .. (z.emoji or ""), wcf, V(22, 4, 0.8), wc[1], wc[2])
		backText(ws, { "✈ " .. string.upper(z.short) .. " AIRPORT", "Flying home? DEPARTURES door ➜ check-in inside", "Thank you for visiting! " .. (z.emoji or "") }, wc[1], wc[2])
		for _, sx in ipairs({ -10, 10 }) do
			box(f, V(1, 4.5, 1), wcf * CFrame.new(sx, -2.25, 0), C(70, 70, 75), M.Metal)
		end
	end
	if HISTORY[z.id] then
		-- just outside the arrivals door, turned towards you as you come out
		local bp = o + V(exitX + 40, 0, 144) -- off to the right, turned towards the path so it doesn't block the view
		z.boardBack = historyBoard(f, CFrame.lookAt(bp, o + V(exitX, 0, 128)), HISTORY[z.id])
	end
	z.airport = kiosk.Position
	z.spawn = CFrame.lookAt(o + V(exitX, 4, 138), o + V(exitX, 4, 120))
	return f
end

------------------------------------------------------------------
-- ZONES
------------------------------------------------------------------
WB.ZONE_LIST = {
	{ id = "home", name = "Sunny City (Home)", short = "Sunny City", emoji = "🏙️", origin = V(0, 0, 0) },
	{ id = "spain", name = "Barcelona, Spain", short = "Barcelona", emoji = "⚽", origin = V(3000, 0, 0) },
	{ id = "usa", name = "New York, USA", short = "New York", emoji = "🗽", origin = V(-3000, 0, 0) },
	{ id = "japan", name = "Tokyo, Japan", short = "Tokyo", emoji = "🗼", origin = V(0, 0, 3000) },
	{ id = "france", name = "Paris, France", short = "Paris", emoji = "🥐", origin = V(0, 0, -3000) },
	{ id = "dubai", name = "Dubai, UAE", short = "Dubai", emoji = "🏜️", origin = V(3000, 0, 3000) },
	{ id = "brazil", name = "Rio de Janeiro, Brazil", short = "Rio", emoji = "🏖️", origin = V(-3000, 0, 3000) },
	{ id = "london", name = "London, England", short = "London", emoji = "💂", origin = V(3000, 0, -3000) },
	{ id = "egypt", name = "Cairo, Egypt", short = "Cairo", emoji = "🐫", origin = V(-3000, 0, -3000) },
	{ id = "india", name = "Agra, India", short = "Agra", emoji = "🛺", origin = V(6000, 0, 0) },
	{ id = "madrid", name = "Madrid, Spain", short = "Madrid", emoji = "👑", origin = V(6000, 0, 3000) },
	{ id = "saudi", name = "Riyadh, Saudi Arabia", short = "Riyadh", emoji = "🦅", origin = V(6000, 0, -3000) },
	{ id = "china", name = "Beijing, China", short = "Beijing", emoji = "🐉", origin = V(-6000, 0, 0) },
	{ id = "australia", name = "Sydney, Australia", short = "Sydney", emoji = "🦘", origin = V(-6000, 0, 3000) },
	{ id = "space", name = "The Moon", short = "Moon Base", emoji = "🌙", origin = V(0, 2500, -14000) },
}
WB.zones = {}
WB.plots = {}
WB.customers = {}
WB.stars = {}

local function baseZone(z, groundMat, size)
	z.folder = folder(z.id)
	size = size or 2900
	fillRect(z, -size / 2, -size / 2, size / 2, size / 2, groundMat or M.Grass)
	if z.id ~= "space" then
		measureGround(z)
	end
	if z.id ~= "space" then
		airportArea(z)
	end
end

local function road(parent, from, to, width)
	local mid = (from + to) / 2
	local len = (to - from).Magnitude
	local cf = CFrame.lookAt(mid, to)
	box(parent, V(width, 0.4, len), cf * CFrame.new(0, -0.15 + LIFT, 0), ASPHALT, M.Asphalt, { CanCollide = false })
	box(parent, V(0.45, 0.4, len - 10), cf * CFrame.new(0, -0.13 + LIFT, 0), C(235, 235, 235), SMOOTH, { CanCollide = false })
end

-- reserved rectangle helper: {x1, z1, x2, z2, ground = material}
local function R(x1, z1, x2, z2, ground)
	return { x1, z1, x2, z2, ground = ground }
end

------------------------------------------------------------------
-- Triangles (two wedges) for sails, ship bows, star shapes...
------------------------------------------------------------------
local function tri(parent, a, b, c, th, color, mat, extra)
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	local w1 = wedge(parent, V(th, height, math.abs(ab:Dot(back))), CFrame.fromMatrix((a + b) / 2, right, up, back), color, mat)
	local w2 = wedge(parent, V(th, height, math.abs(ac:Dot(back))), CFrame.fromMatrix((a + c) / 2, -right, up, -back), color, mat)
	if extra then
		for k, v in pairs(extra) do
			w1[k] = v
			w2[k] = v
		end
	end
	return w1, w2
end
WB.tri = tri

------------------------------------------------------------------
-- SHIPS far out at sea (they sail slowly back and forth on every player's screen)
-- all ships face -Z, origin = centre at the waterline
------------------------------------------------------------------
local function hullShape(m, cf, B, L, H, upper, lower, bowLen)
	box(m, V(B, H, L), cf * CFrame.new(0, H / 2 - 2, 0), upper, M.Metal)
	box(m, V(B + 0.15, 2.2, L + 0.15), cf * CFrame.new(0, -1, 0), lower, M.Metal)
	-- pointed bow (seen from above)
	local y1 = H / 2 - 2
	tri(m, (cf * CFrame.new(-B / 2, y1, -L / 2)).Position, (cf * CFrame.new(B / 2, y1, -L / 2)).Position, (cf * CFrame.new(0, y1, -L / 2 - bowLen)).Position, H, upper, M.Metal)
	-- rounded stern
	local st = box(m, V(H, B, B), cf * CFrame.new(0, H / 2 - 2, L / 2) * CFrame.Angles(0, 0, math.rad(90)), upper, M.Metal)
	st.Shape = Enum.PartType.Cylinder
end

local function cargoShip(cf)
	local m = Instance.new("Model")
	m.Name = "CargoShip"
	local L, B = 120, 22
	hullShape(m, cf, B, L, 11, pick({ C(28, 34, 48), C(40, 70, 110), C(120, 30, 30) }), C(150, 40, 35), 20)
	box(m, V(B - 1, 0.4, L - 2), cf * CFrame.new(0, 9.2, 0), C(120, 120, 115), M.Metal)
	local cols = { C(200, 60, 40), C(40, 90, 160), C(230, 160, 40), C(60, 130, 70), C(240, 240, 235), C(130, 60, 120), C(50, 50, 55), C(200, 110, 40) }
	for zz = -46, 28, 9.5 do
		for xi = -1.5, 1.5 do
			local tiers = rng:NextInteger(1, 3)
			for t = 0, tiers - 1 do
				box(m, V(4.8, 2.6, 8.8), cf * CFrame.new(xi * 5, 10.7 + t * 2.7, zz), pick(cols), M.CorrodedMetal)
			end
		end
	end
	-- bridge & accommodation at the stern
	local white = C(240, 240, 238)
	box(m, V(18, 16, 11), cf * CFrame.new(0, 17, 44), white, M.Metal)
	for y = 12, 22, 3.4 do
		box(m, V(18.2, 1.2, 11.2), cf * CFrame.new(0, y, 44), C(40, 55, 70), M.Glass)
	end
	box(m, V(24, 1.2, 5), cf * CFrame.new(0, 25.6, 41), white, M.Metal)
	box(m, V(5, 9, 6), cf * CFrame.new(0, 29, 50), C(40, 40, 45), M.Metal)
	box(m, V(5.1, 2, 6.1), cf * CFrame.new(0, 31, 50), C(200, 40, 40), M.Metal)
	vcyl(m, 10, 0.5, (cf * CFrame.new(0, 31, 41)).Position, C(220, 220, 220), M.Metal)
	vcyl(m, 8, 0.5, (cf * CFrame.new(0, 13, -60)).Position, C(220, 220, 220), M.Metal)
	return m
end

local function cruiseShip(cf)
	local m = Instance.new("Model")
	m.Name = "CruiseShip"
	local L, B = 140, 22
	local white, navy, glass = C(246, 246, 248), C(25, 40, 90), C(40, 70, 100)
	hullShape(m, cf, B, L, 12, white, navy, 24)
	box(m, V(B + 0.2, 1.2, L + 0.2), cf * CFrame.new(0, 1.2, 0), navy, M.Metal)
	for d = 0, 5 do
		local len = L - 16 - d * 12
		local y = 10 + d * 3.4
		local zc = 6 + d * 2
		box(m, V(B - 1 - d * 0.6, 3.4, len), cf * CFrame.new(0, y + 1.7, zc), white, M.Metal)
		for _, sx in ipairs({ -1, 1 }) do
			box(m, V(0.2, 1.3, len - 4), cf * CFrame.new(sx * (B - 1 - d * 0.6) / 2, y + 1.9, zc), glass, M.Glass)
		end
	end
	-- lifeboats
	for zz = -40, 40, 10 do
		for _, sx in ipairs({ -1, 1 }) do
			box(m, V(2, 1.8, 7), cf * CFrame.new(sx * (B / 2 - 0.4), 11.8, zz), C(250, 130, 20), SMOOTH)
		end
	end
	-- pool deck, funnel
	box(m, V(10, 0.3, 14), cf * CFrame.new(0, 30.6, 10), C(60, 170, 220), M.Glass, { Transparency = 0.2 })
	box(m, V(7, 10, 12), cf * CFrame.new(0, 34, 36), white, M.Metal)
	box(m, V(7.1, 3, 12.1), cf * CFrame.new(0, 38, 36), C(30, 90, 190), M.Metal)
	box(m, V(10, 3, 4), cf * CFrame.new(0, 32, -40), glass, M.Glass)
	return m
end

local function sailboat(cf, opts)
	opts = opts or {}
	local m = Instance.new("Model")
	m.Name = "Sailboat"
	local hullC = opts.hull or C(245, 245, 245)
	local sailC = opts.sail or C(250, 250, 245)
	local L = opts.len or 14
	box(m, V(3.4, 2.2, L), cf * CFrame.new(0, 0.5, 0), hullC, opts.wood and M.Wood or SMOOTH)
	tri(m, (cf * CFrame.new(-1.7, 0.5, -L / 2)).Position, (cf * CFrame.new(1.7, 0.5, -L / 2)).Position, (cf * CFrame.new(0, 0.5, -L / 2 - 4)).Position, 2.2, hullC, opts.wood and M.Wood or SMOOTH)
	box(m, V(3.2, 0.2, L - 1), cf * CFrame.new(0, 1.65, 0), C(170, 130, 90), M.WoodPlanks)
	local mh = opts.mast or 20
	vcyl(m, mh, 0.4, (cf * CFrame.new(0, 1.6 + mh / 2, -1.5)).Position, C(200, 200, 200), M.Metal)
	if opts.lateen then
		-- felucca / dhow: one huge triangular sail on a slanted yard
		local a = (cf * CFrame.new(0, 3, -L / 2 - 2)).Position
		local b = (cf * CFrame.new(0, mh + 6, L / 2 - 1)).Position
		local c = (cf * CFrame.new(0, 3.5, L / 2 - 1)).Position
		tri(m, a, b, c, 0.2, sailC, M.Fabric)
		box(m, V(0.4, 0.4, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), C(110, 80, 50), M.Wood)
	else
		local base = (cf * CFrame.new(0, 3, -1.3)).Position
		tri(m, base, (cf * CFrame.new(0, mh, -1.3)).Position, (cf * CFrame.new(0, 3, L / 2 - 1)).Position, 0.15, sailC, M.Fabric)
		tri(m, (cf * CFrame.new(0, 2.2, -L / 2 - 3)).Position, (cf * CFrame.new(0, mh * 0.85, -1.7)).Position, (cf * CFrame.new(0, 3, -2)).Position, 0.15, sailC, M.Fabric)
	end
	return m
end

local function ferry(cf, name, col)
	local m = Instance.new("Model")
	m.Name = "Ferry"
	col = col or C(240, 120, 30)
	hullShape(m, cf, 12, 40, 5, col, C(40, 40, 45), 6)
	box(m, V(11, 4, 32), cf * CFrame.new(0, 5, 0), col, M.Metal)
	box(m, V(11.2, 1.6, 30), cf * CFrame.new(0, 5.4, 0), C(40, 60, 80), M.Glass)
	box(m, V(10, 3.6, 24), cf * CFrame.new(0, 8.8, 0), C(245, 245, 245), M.Metal)
	box(m, V(10.2, 1.4, 22), cf * CFrame.new(0, 9, 0), C(40, 60, 80), M.Glass)
	box(m, V(5, 3, 6), cf * CFrame.new(0, 12.1, -6), C(245, 245, 245), M.Metal)
	if name then
		sign(m, name, cf * CFrame.new(5.75, 5, 0) * CFrame.Angles(0, math.rad(-90), 0), V(18, 2, 0.2), col, C(255, 255, 255))
	end
	return m
end

local function riverCruiser(cf)
	local m = Instance.new("Model")
	m.Name = "RiverBoat"
	hullShape(m, cf, 8, 34, 3.5, C(245, 245, 245), C(30, 50, 90), 5)
	box(m, V(7, 3.2, 26), cf * CFrame.new(0, 3.2, 1), C(150, 190, 210), M.Glass, { Transparency = 0.25 })
	box(m, V(7.2, 0.3, 26.2), cf * CFrame.new(0, 4.9, 1), C(245, 245, 245), M.Metal)
	return m
end

-- put ships in a zone: list = { {kind, fromRel, toRel, speed, opts}, ... }
local function seaTraffic(z, list)
	local sf = folder("SeaShips", z.folder)
	local o = z.origin
	for _, s in ipairs(list) do
		local a, b = o + s[2], o + s[3]
		local cf = CFrame.lookAt(a, b)
		local m
		if s[1] == "cargo" then
			m = cargoShip(cf)
		elseif s[1] == "cruise" then
			m = cruiseShip(cf)
		elseif s[1] == "ferry" then
			m = ferry(cf, s[5] and s[5].name, s[5] and s[5].color)
		elseif s[1] == "river" then
			m = riverCruiser(cf)
		else
			m = sailboat(cf, s[5])
		end
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") then
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
			end
		end
		m.WorldPivot = cf
		m:SetAttribute("A", a)
		m:SetAttribute("B", b)
		m:SetAttribute("Speed", s[4] or 6)
		m:SetAttribute("Zone", z.id)
		m:SetAttribute("Offset", rng:NextNumber(0, 2000))
		m.Parent = sf
	end
end

------------------------------------------------------------------
-- BEACH SURF: foam lines that roll up the sand (animated on each screen) + wave sounds
-- shoreline along x = sx (zone-relative) from z1 to z2; sea = +1 (sea at bigger x) or -1
------------------------------------------------------------------
local WAVES_SOUND = "rbxassetid://137826155053556"
-- soft white foam that forms and fades on the water (flat particles lying on the surface)
local function waterFoam(part, rate)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(C(250, 252, 255))
	pe.LightEmission = 0.05
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 7) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.45), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(3.5, 5.5)
	pe.Rate = rate or 5
	pe.Speed = NumberRange.new(0.3)
	pe.Acceleration = V(0, -0.12, 0)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-8, 8)
	pe.Parent = part
	return pe
end
local function surf(z, sx, z1, z2, sea)
	local o = z.origin
	local sf = folder("Surf", z.folder)
	sf:SetAttribute("Zone", z.id)
	for zz = z1, z2 - 30, 30 do
		local fp = box(sf, V(8, 0.2, 30), CFrame.new(o + V(sx + sea * 4, LIFT + 0.25, zz + 15)), C(255, 255, 255), SMOOTH, { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
		fp.Name = "Foam"
		waterFoam(fp, 5)
	end
	for zz = z1 + 60, z2 - 60, 260 do
		local sp = box(sf, V(1, 1, 1), CFrame.new(o + V(sx + sea * 6, 2, zz)), C(255, 255, 255), SMOOTH, { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
		sp.Name = "WaveSound"
		local snd = Instance.new("Sound")
		snd.SoundId = WAVES_SOUND
		snd.Looped = true
		snd.Volume = 0.55
		snd.RollOffMinDistance = 18
		snd.RollOffMaxDistance = 140
		snd.Playing = true
		snd.Parent = sp
	end
end

------------------------------------------------------------------
-- DESERT DUNES: real wind-shaped dunes (long gentle side, steep slip face, curved horns)
------------------------------------------------------------------
local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { Terrain }
local function groundY(pos)
	local hit = workspace:Raycast(pos + V(0, 300, 0), V(0, -600, 0), terrainOnly)
	return hit and hit.Position.Y or pos.Y, hit and hit.Material
end

local function dune(c, yaw, L, H, mat)
	local base = CFrame.new(c) * CFrame.Angles(0, yaw, 0)
	local n = 7
	for k = 0, n - 1 do
		local u = (k + 0.5) / n * 2 - 1
		local f = math.cos(u * math.pi / 2) ^ 0.8
		local h = H * f
		if h > 2.5 then
			local Lw, Ll = h * 3.4, h * 1.4
			local sl = base * CFrame.new(u * L / 2, 0, u * u * L * 0.22)
			Terrain:FillWedge(sl * CFrame.new(0, h / 2 - 2, -Lw / 2), V(L / n + 8, h, Lw), mat)
			Terrain:FillWedge(sl * CFrame.new(0, h / 2 - 2, Ll / 2) * CFrame.Angles(0, math.pi, 0), V(L / n + 8, h, Ll), mat)
		end
	end
end

-- n dunes inside the zone-relative box, ok(x, z) says where they are allowed
local function dunefield(z, x1, z1, x2, z2, n, mat, ok, wind)
	local o = z.origin
	wind = wind or 0.4
	local made = 0
	for _ = 1, n * 4 do
		if made >= n then
			break
		end
		local x, zz = rng:NextNumber(x1, x2), rng:NextNumber(z1, z2)
		if not ok or ok(x, zz) then
			made += 1
			dune(o + V(x, 0, zz), wind + rng:NextNumber(-0.35, 0.35), rng:NextNumber(70, 190), rng:NextNumber(10, 32), mat)
			if made % 8 == 0 then
				task.wait()
			end
		end
	end
end

-- dry shrubs, rocks and the odd desert tree on top of the sand
local function desertScatter(z, x1, z1, x2, z2, n, ok, f)
	local o = z.origin
	f = f or folder("DesertLife", z.folder)
	for _ = 1, n do
		local x, zz = rng:NextNumber(x1, x2), rng:NextNumber(z1, z2)
		if not ok or ok(x, zz) then
			local gy, mat = groundY(o + V(x, 0, zz))
			if mat == M.Sand or mat == M.Sandstone then
				local p = V(o.X + x, gy, o.Z + zz)
				local r = rng:NextNumber()
				if r < 0.55 then
					ball(f, rng:NextNumber(2, 4), p + V(0, 0.6, 0), pick({ C(120, 115, 70), C(140, 125, 80), C(100, 95, 60) }), M.Grass, { CanCollide = false })
					ball(f, rng:NextNumber(1.5, 3), p + V(rng:NextNumber(-1.5, 1.5), 0.4, rng:NextNumber(-1.5, 1.5)), C(130, 110, 70), M.Grass, { CanCollide = false })
				elseif r < 0.85 then
					local rs = rng:NextNumber(2, 6)
					box(f, V(rs * 1.4, rs * 0.7, rs), CFrame.new(p + V(0, rs * 0.2, 0)) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6.28), rng:NextNumber(-0.3, 0.3)), pick({ C(150, 120, 90), C(120, 100, 80), C(170, 140, 105) }), M.Rock)
				else
					-- ghaf / acacia tree
					local h = rng:NextNumber(8, 13)
					vcyl(f, h, 0.8, p + V(0, h / 2, 0), C(100, 80, 60), M.Wood)
					local top = box(f, V(2.5, h * 1.3, h * 1.3), CFrame.new(p + V(0, h + 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), C(110, 125, 60), M.LeafyGrass, { CanCollide = false })
					top.Shape = Enum.PartType.Cylinder
				end
			end
		end
	end
end

------------------------------------------------------------------
-- SPEEDBOATS 🚤 you can drive yourself (front = -Z, cf = water surface)
------------------------------------------------------------------
local BOAT_COLORS = { C(200, 30, 40), C(20, 90, 180), C(240, 150, 20), C(20, 150, 120), C(30, 30, 40), C(220, 200, 40) }
function WB.buildSpeedboat(cf, color)
	color = color or pick(BOAT_COLORS)
	local m = Instance.new("Model")
	m.Name = "Speedboat"
	local white, dark = C(245, 245, 242), C(25, 28, 36)
	local root = box(m, V(6.6, 2, 18), cf * CFrame.new(0, 0.2, -1), white, SMOOTH, {
		Name = "Root",
		Transparency = 1,
		CustomPhysicalProperties = PhysicalProperties.new(0.5, 0, 0, 100, 1),
	})
	m.PrimaryPart = root
	-- hull: white topsides, coloured stripe, dark antifouling at the waterline, pointed bow
	box(m, V(6.6, 1.5, 12), cf * CFrame.new(0, 0.15, 1.5), white, SMOOTH, { Reflectance = 0.1 })
	box(m, V(6.7, 0.35, 12.05), cf * CFrame.new(0, 0.55, 1.5), color, SMOOTH)
	box(m, V(6.1, 0.6, 11.8), cf * CFrame.new(0, -0.75, 1.5), dark, SMOOTH)
	tri(m, (cf * CFrame.new(-3.3, 0.15, -4.5)).Position, (cf * CFrame.new(3.3, 0.15, -4.5)).Position, (cf * CFrame.new(0, 0.15, -10.5)).Position, 1.5, white, SMOOTH)
	tri(m, (cf * CFrame.new(-3.35, 0.55, -4.5)).Position, (cf * CFrame.new(3.35, 0.55, -4.5)).Position, (cf * CFrame.new(0, 0.55, -10.6)).Position, 0.36, color, SMOOTH)
	tri(m, (cf * CFrame.new(-3.0, -0.75, -4.5)).Position, (cf * CFrame.new(3.0, -0.75, -4.5)).Position, (cf * CFrame.new(0, -0.75, -9.8)).Position, 0.6, dark, SMOOTH)
	-- deck (teak) and the bow deck
	box(m, V(6.2, 0.12, 11.6), cf * CFrame.new(0, 0.95, 1.5), C(186, 140, 95), M.WoodPlanks)
	tri(m, (cf * CFrame.new(-3.1, 0.95, -4.4)).Position, (cf * CFrame.new(3.1, 0.95, -4.4)).Position, (cf * CFrame.new(0, 0.95, -10.1)).Position, 0.12, white, SMOOTH)
	box(m, V(0.4, 0.2, 2.2), cf * CFrame.new(0, 1.1, -7.2), C(200, 200, 208), M.Metal) -- cleat rail
	-- chrome grab rails
	for _, x in ipairs({ -3.15, 3.15 }) do
		box(m, V(0.15, 0.15, 7), cf * CFrame.new(x, 1.55, -1), C(210, 210, 218), M.Metal, { Reflectance = 0.3 })
	end
	-- console, windscreen, steering wheel, throttle
	box(m, V(2.4, 1.3, 1.4), cf * CFrame.new(0, 1.65, -1.4), white, SMOOTH)
	box(m, V(2.2, 0.08, 1.0), cf * CFrame.new(0, 2.33, -1.4), dark, SMOOTH)
	local ws = wedge(m, V(5.6, 1.5, 1.4), cf * CFrame.new(0, 1.75, -3.0), C(30, 50, 70), M.Glass)
	ws.Transparency = 0.35
	ws.Reflectance = 0.2
	local wheel = box(m, V(0.15, 1.0, 1.0), cf * CFrame.new(-0.5, 2.5, -0.6) * CFrame.Angles(math.rad(-30), math.rad(90), 0), dark, SMOOTH)
	wheel.Shape = Enum.PartType.Cylinder
	box(m, V(0.2, 0.6, 0.2), cf * CFrame.new(0.7, 2.6, -0.7), C(200, 30, 30), SMOOTH)
	-- seats: driver bench and the rear sun bench
	box(m, V(4.8, 0.5, 1.8), cf * CFrame.new(0, 1.3, 1.6), C(240, 236, 225), M.Fabric)
	box(m, V(4.8, 1.3, 0.4), cf * CFrame.new(0, 1.9, 2.6), C(240, 236, 225), M.Fabric)
	box(m, V(6.0, 0.6, 2.4), cf * CFrame.new(0, 1.3, 5.6), C(240, 236, 225), M.Fabric)
	box(m, V(6.0, 0.15, 0.6), cf * CFrame.new(0, 1.65, 4.6), color, SMOOTH)
	-- outboard engines
	for _, x in ipairs({ -1.2, 1.2 }) do
		box(m, V(1.3, 1.5, 1.5), cf * CFrame.new(x, 1.6, 8.1), dark, SMOOTH, { Reflectance = 0.15 })
		box(m, V(1.35, 0.25, 1.55), cf * CFrame.new(x, 1.9, 8.1), color, SMOOTH)
		box(m, V(0.5, 2.2, 0.6), cf * CFrame.new(x, -0.1, 8.5), dark, SMOOTH)
		box(m, V(0.1, 1.1, 1.1), cf * CFrame.new(x, -1.0, 8.9), C(180, 180, 185), M.Metal)
	end
	-- name on the bow
	local plate = box(m, V(0.05, 0.6, 3), cf * CFrame.new(-3.38, 0.1, -3), white, SMOOTH)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Left
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = "SEA DREAM"
	t.TextScaled = true
	t.Font = Enum.Font.GothamBlack
	t.TextColor3 = color
	t.Parent = sg
	sg.Parent = plate
	-- wake + spray (the client turns them up with speed)
	local wakeP = box(m, V(5, 0.2, 1), cf * CFrame.new(0, -0.4, 9.4), white, SMOOTH, { Name = "WakeEmitter", Transparency = 1, CanCollide = false, CanQuery = false })
	local wake = Instance.new("ParticleEmitter")
	wake.Name = "Wake"
	wake.Texture = "rbxasset://textures/particles/smoke_main.dds"
	wake.Color = ColorSequence.new(C(255, 255, 255))
	wake.LightEmission = 0.3
	wake.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 6) })
	wake.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	wake.Lifetime = NumberRange.new(1.2, 2.2)
	wake.Speed = NumberRange.new(2, 5)
	wake.SpreadAngle = Vector2.new(35, 10)
	wake.Acceleration = V(0, -6, 0)
	wake.EmissionDirection = Enum.NormalId.Back
	wake.Rate = 0
	wake.Parent = wakeP
	for _, x in ipairs({ -3.2, 3.2 }) do
		local sp = box(m, V(0.4, 0.4, 2), cf * CFrame.new(x, -0.2, -4.5), white, SMOOTH, { Name = "SprayEmitter", Transparency = 1, CanCollide = false, CanQuery = false })
		local spray = wake:Clone()
		spray.Name = "Spray"
		spray.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 3) })
		spray.Speed = NumberRange.new(6, 10)
		spray.Lifetime = NumberRange.new(0.5, 0.9)
		spray.Acceleration = V(0, -30, 0)
		spray.EmissionDirection = x < 0 and Enum.NormalId.Left or Enum.NormalId.Right
		spray.Parent = sp
	end
	local engine = Instance.new("Sound")
	engine.Name = "Engine"
	engine.SoundId = "rbxassetid://9039691282"
	engine.Looped = true
	engine.Volume = 0.35
	engine.RollOffMaxDistance = 250
	engine.Parent = root
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = V(2, 0.4, 1.6)
	seat.CFrame = cf * CFrame.new(-1.1, 1.6, 1.6)
	seat.Anchored = true
	seat.Transparency = 1
	seat.HeadsUpDisplay = false
	seat.Parent = m
	return m
end

-- a wooden boat pier sticking out into the sea, with a free speedboat rental.
-- shore = point on the shoreline (relative to the zone), dir = direction of the open sea
WB.boatDocks = {}
local function boatDock(z, shore, dir)
	local o = z.origin
	local f = folder("BoatDock", z.folder)
	local base = o + shore
	local cf = CFrame.lookAt(base, base + dir) -- -Z points out to sea
	local wood, post = C(150, 115, 80), C(95, 75, 55)
	-- land ramp and the pier deck (top at 1.1)
	wedge(f, V(9, 1.1, 4), cf * CFrame.new(0, 0.55, 2) * CFrame.Angles(0, math.pi, 0), wood, M.WoodPlanks)
	box(f, V(9, 0.6, 56), cf * CFrame.new(0, 0.8, -28), wood, M.WoodPlanks)
	box(f, V(18, 0.6, 9), cf * CFrame.new(0, 0.8, -51), wood, M.WoodPlanks) -- T-head
	for k = 0, 5 do
		for _, x in ipairs({ -4.2, 4.2 }) do
			vcyl(f, 14, 1, (cf * CFrame.new(x, -5.5, -4 - k * 10)).Position, post, M.Wood)
		end
	end
	for _, x in ipairs({ -8.5, 8.5 }) do
		vcyl(f, 14, 1, (cf * CFrame.new(x, -5.5, -51)).Position, post, M.Wood)
		vcyl(f, 3, 0.6, (cf * CFrame.new(x, 2.4, -55)).Position, C(240, 240, 240), SMOOTH)
	end
	-- life ring and lamp
	local ring = box(f, V(0.4, 2.2, 2.2), cf * CFrame.new(4.4, 2.6, -20) * CFrame.Angles(0, math.rad(90), 0), C(240, 90, 30), SMOOTH)
	ring.Shape = Enum.PartType.Cylinder
	vcyl(f, 3, 0.5, (cf * CFrame.new(4.3, 2.4, -20)).Position, post, M.Wood)
	streetLamp(f, (cf * CFrame.new(-4, 1.1, -45)).Position, -(cf.RightVector))
	-- rental booth at the start of the pier with the prompt
	local booth = box(f, V(3, 3.6, 2.4), cf * CFrame.new(-2.6, 2.9, -5), C(240, 240, 235), SMOOTH)
	box(f, V(3.6, 0.3, 3), cf * CFrame.new(-2.6, 4.85, -5), C(20, 120, 200), SMOOTH)
	sign(f, "🚤 SPEEDBOATS — FREE!", cf * CFrame.new(0, 7.5, 0.5) * CFrame.Angles(0, math.pi, 0), V(14, 2.6, 0.4), C(20, 120, 200), C(255, 255, 255))
	vcyl(f, 8, 0.5, (cf * CFrame.new(-6.5, 4, 0.5)).Position, post, M.Wood)
	vcyl(f, 8, 0.5, (cf * CFrame.new(6.5, 4, 0.5)).Position, post, M.Wood)
	local pp = prompt(booth, "Take a speedboat 🚤", "Drive out to the big ships!", "speedboat", z.id, 0)
	pp.MaxActivationDistance = 14
	-- a parked boat for show
	local show = WB.buildSpeedboat(cf * CFrame.new(9.5, 0, -30))
	for _, d in ipairs(show:GetDescendants()) do
		if d:IsA("VehicleSeat") then
			d:Destroy()
		elseif d:IsA("Sound") then
			d:Destroy()
		end
	end
	show.Parent = f
	WB.boatDocks[z.id] = {
		spawn = cf * CFrame.new(-10.5, 0, -32), -- in the water beside the pier, bow to the sea
		land = shore - dir * 6,
	}
end

------------------------------------------------------------------
-- DUBAI WATER SPORTS 🪂🏍️🏝️: jet skis, parasailing and a floating aqua park
------------------------------------------------------------------
local JETSKI_COLORS = { C(250, 200, 20), C(230, 40, 50), C(30, 140, 230), C(40, 200, 120), C(250, 120, 20) }
-- a jet ski you can drive (same controls as the speedboat). front = -Z, cf = water surface
function WB.buildJetSki(cf, color)
	color = color or pick(JETSKI_COLORS)
	local m = Instance.new("Model")
	m.Name = "Jet Ski"
	local white, dark = C(248, 248, 248), C(28, 30, 36)
	local root = box(m, V(3.6, 1.6, 10), cf * CFrame.new(0, 0.1, 0), white, SMOOTH, {
		Name = "Root",
		Transparency = 1,
		CustomPhysicalProperties = PhysicalProperties.new(0.5, 0, 0, 100, 1),
	})
	m.PrimaryPart = root
	-- hull: white lower hull with a dark waterline, pointed nose
	box(m, V(3.4, 1.1, 6.5), cf * CFrame.new(0, -0.05, 1.2), white, SMOOTH, { Reflectance = 0.1 })
	tri(m, (cf * CFrame.new(-1.7, -0.05, -2.05)).Position, (cf * CFrame.new(1.7, -0.05, -2.05)).Position, (cf * CFrame.new(0, -0.05, -5)).Position, 1.1, white, SMOOTH)
	box(m, V(3.45, 0.3, 6.55), cf * CFrame.new(0, -0.55, 1.2), dark, SMOOTH)
	-- glossy coloured upper deck and nose
	box(m, V(3.0, 0.5, 5.6), cf * CFrame.new(0, 0.7, 1.4), color, SMOOTH, { Reflectance = 0.15 })
	tri(m, (cf * CFrame.new(-1.5, 0.7, -1.4)).Position, (cf * CFrame.new(1.5, 0.7, -1.4)).Position, (cf * CFrame.new(0, 0.7, -4.4)).Position, 0.5, color, SMOOTH)
	wedge(m, V(2.4, 1.0, 2.2), cf * CFrame.new(0, 1.4, -1.3), color, SMOOTH)
	box(m, V(1.1, 0.6, 0.15), cf * CFrame.new(0, 2.05, -0.95) * CFrame.Angles(math.rad(-30), 0, 0), C(30, 50, 70), M.Glass, { Transparency = 0.3 })
	-- handlebars
	box(m, V(0.4, 0.8, 0.3), cf * CFrame.new(0, 1.85, -0.35), dark, SMOOTH)
	box(m, V(2.6, 0.25, 0.25), cf * CFrame.new(0, 2.2, -0.2), dark, SMOOTH)
	for _, x in ipairs({ -1.3, 1.3 }) do
		box(m, V(0.35, 0.35, 0.55), cf * CFrame.new(x, 2.2, -0.2), C(70, 70, 75), SMOOTH)
	end
	-- saddle, grip mats, rear deck
	box(m, V(1.5, 0.5, 4.2), cf * CFrame.new(0, 1.2, 2.2), dark, M.Fabric)
	box(m, V(1.55, 0.15, 4.25), cf * CFrame.new(0, 1.0, 2.2), color, SMOOTH)
	for _, x in ipairs({ -1.1, 1.1 }) do
		box(m, V(0.8, 0.1, 4), cf * CFrame.new(x, 0.97, 2.2), C(45, 45, 50), SMOOTH)
	end
	box(m, V(3.0, 0.3, 1.0), cf * CFrame.new(0, 0.85, 4.5), color, SMOOTH)
	-- wake behind + the "rooster tail" of water thrown up by the jet nozzle
	local wakeP = box(m, V(2.6, 0.2, 0.6), cf * CFrame.new(0, -0.5, 4.9), white, SMOOTH, { Name = "WakeEmitter", Transparency = 1, CanCollide = false, CanQuery = false })
	local wake = Instance.new("ParticleEmitter")
	wake.Name = "Wake"
	wake.Texture = "rbxasset://textures/particles/smoke_main.dds"
	wake.Color = ColorSequence.new(C(255, 255, 255))
	wake.LightEmission = 0.3
	wake.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 4.5) })
	wake.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
	wake.Lifetime = NumberRange.new(1, 1.8)
	wake.Speed = NumberRange.new(2, 4)
	wake.SpreadAngle = Vector2.new(30, 10)
	wake.Acceleration = V(0, -6, 0)
	wake.EmissionDirection = Enum.NormalId.Back
	wake.Rate = 0
	wake.Parent = wakeP
	local jetP = box(m, V(0.6, 0.6, 0.6), cf * CFrame.new(0, -0.1, 5) * CFrame.Angles(math.rad(-28), 0, 0), white, SMOOTH, { Name = "SprayEmitter", Transparency = 1, CanCollide = false, CanQuery = false })
	local spray = wake:Clone()
	spray.Name = "Spray"
	spray.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 3.5) })
	spray.Speed = NumberRange.new(16, 24)
	spray.Lifetime = NumberRange.new(0.6, 1)
	spray.SpreadAngle = Vector2.new(8, 8)
	spray.Acceleration = V(0, -45, 0)
	spray.Parent = jetP
	local engine = Instance.new("Sound")
	engine.Name = "Engine"
	engine.SoundId = "rbxassetid://9039691282"
	engine.Looped = true
	engine.Volume = 0.35
	engine.RollOffMaxDistance = 220
	engine.Parent = root
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = V(1.4, 0.4, 1.6)
	seat.CFrame = cf * CFrame.new(0, 1.55, 2.1)
	seat.Anchored = true
	seat.Transparency = 1
	seat.HeadsUpDisplay = false
	seat.Parent = m
	return m
end

-- a simple person made of parts, sitting (hips at cf, facing -Z): parasail riders, boat captains, jet skiers.
-- arms = "up" (holding the parasail straps) or "forward" (on a steering wheel / handlebars)
local function riderDummy(parent, cf, arms, shirt, vest)
	local skin, pants = pick(SKINS), pick(PANTS)
	local function P(size, ocf, col, mat, shape)
		local p = box(parent, size, cf * ocf, col, mat or SMOOTH, { CanCollide = false, CanQuery = false, CanTouch = false })
		if shape then
			p.Shape = shape
		end
		return p
	end
	P(V(2, 2, 1), CFrame.new(0, 1.5, 0), shirt or pick(SHIRTS))
	if vest ~= false then
		P(V(2.2, 1.5, 1.2), CFrame.new(0, 1.65, 0), vest or C(250, 110, 20), M.Fabric) -- life jacket
	end
	P(V(1.3, 1.3, 1.3), CFrame.new(0, 3.15, 0), skin, nil, Enum.PartType.Ball)
	P(V(1.36, 1.36, 1.36), CFrame.new(0, 3.32, 0.12), pick(HAIRC), nil, Enum.PartType.Ball)
	for _, x in ipairs({ -1, 1 }) do
		if arms == "up" then
			P(V(0.7, 2, 0.7), CFrame.new(x * 1.3, 3.0, 0), skin)
		else
			P(V(0.7, 0.7, 1.9), CFrame.new(x * 1.2, 2.1, -0.8), skin)
		end
		P(V(0.85, 0.85, 1.9), CFrame.new(x * 0.5, 0.25, -0.75), pants)
		P(V(0.85, 1.9, 0.85), CFrame.new(x * 0.5, -0.5, -1.65), skin)
	end
end

local function attachAt(part, pos, name)
	local a = Instance.new("Attachment")
	a.Name = name or "A"
	a.Position = pos
	a.Parent = part
	return a
end
local function ropeBeam(a0, a1, width, color)
	local b = Instance.new("Beam")
	b.Attachment0, b.Attachment1 = a0, a1
	b.Width0, b.Width1 = width, width
	b.Color = ColorSequence.new(color)
	b.FaceCamera = true
	b.Segments = 1
	b.LightInfluence = 1
	b.Parent = a0.Parent
	return b
end

-- the parasail: a round dome of coloured panels with lines down to a harness bar.
-- cf = the harness bar (the rider hangs below it, facing -Z). PrimaryPart = "Harness" (has a "Tow" attachment for the rope)
local PARA_PALETTES = {
	{ C(230, 40, 45), C(255, 205, 25) }, -- red / yellow
	{ C(30, 100, 210), C(250, 250, 250), C(230, 40, 45) }, -- blue / white / red
	{ C(250, 120, 20), C(255, 220, 40), C(60, 190, 90), C(40, 150, 230), C(150, 70, 200), C(230, 50, 90) }, -- rainbow
	{ C(20, 170, 170), C(250, 250, 250) }, -- turquoise / white
}
WB.PARA_PALETTES = PARA_PALETTES
function WB.buildParasailChute(cf, palette)
	palette = palette or PARA_PALETTES[1]
	local m = Instance.new("Model")
	m.Name = "Parasail"
	local nc = { CanCollide = false, CanQuery = false, CanTouch = false }
	local harness = box(m, V(3.6, 0.3, 0.3), cf, C(45, 45, 50), M.Metal, { Name = "Harness", CanCollide = false, CanQuery = false, CanTouch = false })
	for _, x in ipairs({ -1.6, 1.6 }) do
		box(m, V(0.22, 3.0, 0.22), cf * CFrame.new(x, -1.5, 0), C(250, 120, 20), M.Fabric, nc) -- harness straps
	end
	-- the canopy leans back: the wind fills it from the front (the boat side)
	local R = 12
	local ccf = cf * CFrame.new(0, 13, 1.5) * CFrame.Angles(math.rad(22), 0, 0)
	local bands = { { 4, 28 }, { 28, 54 }, { 54, 80 } }
	for j = 0, 11 do
		local a = math.rad(j * 30)
		local col = palette[j % #palette + 1]
		local t = V(-math.sin(a), 0, math.cos(a))
		for _, b in ipairs(bands) do
			local th = math.rad((b[1] + b[2]) / 2)
			local n = V(math.sin(th) * math.cos(a), math.cos(th), math.sin(th) * math.sin(a))
			local w = 2 * R * math.sin(th) * math.sin(math.rad(15)) * 1.1
			local h = R * math.rad(b[2] - b[1]) * 1.05
			box(m, V(w, h, 0.25), ccf * CFrame.fromMatrix(n * R, t, n:Cross(t)), col, SMOOTH, nc)
		end
	end
	local cap = box(m, V(0.3, 2.6, 2.6), ccf * CFrame.new(0, R - 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)), C(250, 250, 250), SMOOTH, nc)
	cap.Shape = Enum.PartType.Cylinder
	-- suspension lines from the rim of the canopy to both ends of the harness bar
	local croot = box(m, V(0.5, 0.5, 0.5), ccf, C(255, 255, 255), SMOOTH, { Name = "CanopyRoot", Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
	local la, ra = attachAt(harness, V(-1.8, 0, 0), "L"), attachAt(harness, V(1.8, 0, 0), "R")
	attachAt(harness, V(0, 0, -0.2), "Tow")
	for j = 0, 11 do
		local a = math.rad(j * 30 + 15)
		local th = math.rad(80)
		local p = V(math.sin(th) * math.cos(a), math.cos(th), math.sin(th) * math.sin(a)) * R
		ropeBeam(p.X < 0 and la or ra, attachAt(croot, p, "Rim"), 0.07, C(60, 60, 65))
	end
	m.PrimaryPart = harness
	return m
end

-- the parasail tow boat: a speedboat with a tow post, and a captain at the wheel
local function towBoat(cf, color)
	local m = WB.buildSpeedboat(cf, color)
	m.Name = "TowBoat"
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("VehicleSeat") then
			d:Destroy()
		end
	end
	local post = vcyl(m, 4.2, 0.45, (cf * CFrame.new(0, 3.2, 6.6)).Position, C(200, 200, 208), M.Metal, { Name = "TowPost" })
	attachAt(post, V(2.1, 0, 0), "Tow") -- the top of the post (a cylinder's length runs along its X axis)
	ball(m, 0.8, (cf * CFrame.new(0, 5.3, 6.6)).Position, C(250, 200, 30), SMOOTH)
	riderDummy(m, cf * CFrame.new(-1.1, 2.0, 1.7), "forward", C(250, 250, 250), C(20, 90, 180))
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	m.PrimaryPart = nil
	m.WorldPivot = cf
	return m
end

-- the route of the parasail boat (Dubai, zone-relative): out past the Palm island, round, and back to the platform
local PARA_ROUTE = {
	V(395, 0, -452), V(520, 0, -445), V(720, 0, -430), V(940, 0, -410), V(1140, 0, -385), V(1270, 0, -405),
	V(1310, 0, -520), V(1270, 0, -660), V(1150, 0, -770), V(930, 0, -820), V(700, 0, -800), V(520, 0, -720),
	V(430, 0, -600), V(400, 0, -510), V(396, 0, -462),
}

local function trussAt(parent, height, cf)
	local t = Instance.new("TrussPart")
	t.Anchored = true
	t.Size = V(2, height, 2)
	t.CFrame = cf
	t.Color = C(210, 210, 215)
	t.Material = M.Metal
	t.Parent = parent
	return t
end

-- a blown-up PVC float: a flat mat with fat round tubes all the way round
local function inflatable(parent, size, cf, col, trim)
	local mat = box(parent, size, cf, col, SMOOTH, { Reflectance = 0.12 })
	local d = size.Y
	for _, s in ipairs({ -1, 1 }) do
		local a = box(parent, V(size.X, d, d), cf * CFrame.new(0, 0, s * size.Z / 2), trim, SMOOTH, { Reflectance = 0.12 })
		a.Shape = Enum.PartType.Cylinder
		local b = box(parent, V(size.Z, d, d), cf * CFrame.new(s * size.X / 2, 0, 0) * CFrame.Angles(0, math.rad(90), 0), trim, SMOOTH, { Reflectance = 0.12 })
		b.Shape = Enum.PartType.Cylinder
		for _, s2 in ipairs({ -1, 1 }) do
			ball(parent, d, (cf * CFrame.new(s * size.X / 2, 0, s2 * size.Z / 2)).Position, trim, SMOOTH, { Reflectance = 0.12 })
		end
	end
	return mat
end

local function buildWaterSports(z)
	local o = z.origin
	local f = folder("WaterSports", z.folder)
	local zid = z.id
	local function at(x, zz)
		return o + V(x, 0, zz)
	end
	local function onSand(x, zz)
		local y = groundY(at(x, zz) + V(0, 20, 0))
		return V(o.X + x, y, o.Z + zz)
	end
	local wood, post = C(170, 130, 90), C(95, 75, 55)
	local BLUE, YELLOW, ORANGE, GREEN, PINK = C(30, 140, 230), C(255, 210, 30), C(250, 130, 30), C(60, 200, 110), C(240, 90, 150)
	local DECK = 1.1 -- pier deck height (the sea surface is at 0)
	-- wooden pier from the sand straight out to sea (+X)
	local function pier(x1, x2, zz, w)
		box(f, V(x2 - x1, 0.6, w), CFrame.new(at((x1 + x2) / 2, zz) + V(0, DECK - 0.3, 0)), wood, M.WoodPlanks)
		wedge(f, V(w, DECK, 4), CFrame.new(at(x1 - 2, zz) + V(0, DECK / 2, 0)) * CFrame.Angles(0, math.rad(90), 0), wood, M.WoodPlanks)
		for x = x1 + 6, x2 - 2, 10 do
			for _, s in ipairs({ -1, 1 }) do
				vcyl(f, 14, 0.9, at(x, zz + s * (w / 2 - 0.4)) + V(0, -5.5, 0), post, M.Wood)
			end
		end
	end

	-- 🌊 MARINA BLUE beach club (on the sand)
	local cb = onSand(280, -400)
	box(f, V(24, 0.6, 32), CFrame.new(cb + V(0, 0.3, 0)), C(205, 170, 125), M.WoodPlanks)
	for _, p in ipairs({ V(-11, 0, -15), V(11, 0, -15), V(-11, 0, 15), V(11, 0, 15) }) do
		vcyl(f, 11, 0.8, cb + p + V(0, 5.5, 0), C(250, 250, 250), SMOOTH)
	end
	box(f, V(26, 0.8, 34), CFrame.new(cb + V(0, 11.4, 0)), C(250, 250, 250), M.Fabric)
	box(f, V(26.4, 0.5, 34.4), CFrame.new(cb + V(0, 10.9, 0)), BLUE, SMOOTH)
	sign(f, "🌊 MARINA BLUE WATER SPORTS", CFrame.lookAt(cb + V(-13.3, 13.4, 0), cb + V(-30, 13.4, 0)), V(26, 3.2, 0.4), BLUE, C(255, 255, 255))
	sign(f, "🪂 PARASAILING  •  🏍️ JET SKIS  •  🏝️ AQUA PARK", CFrame.lookAt(cb + V(13.3, 13.4, 0), cb + V(30, 13.4, 0)), V(30, 3.2, 0.4), BLUE, C(255, 255, 255))
	-- the counter: one side books parasailing, the other rents jet skis
	local cP = box(f, V(3, 3.6, 7), CFrame.new(cb + V(5, 2.4, -4)), C(250, 250, 250), SMOOTH)
	local cJ = box(f, V(3, 3.6, 7), CFrame.new(cb + V(5, 2.4, 4)), C(250, 250, 250), SMOOTH)
	box(f, V(3.4, 0.3, 15), CFrame.new(cb + V(5, 4.35, 0)), BLUE, SMOOTH)
	label(cP, "🪂 PARASAILING\nFly high over the sea!", 4, C(255, 230, 120), 12, 3)
	label(cJ, "🏍️ JET SKIS\nFree rental", 4, C(255, 230, 120), 10, 2.6)
	prompt(cP, "Go parasailing 🪂", "Fly 50 m above the sea!", "parasail").MaxActivationDistance = 14
	prompt(cJ, "Rent a jet ski 🏍️", "Free — ride the waves!", "jetski").MaxActivationDistance = 14
	addPerson({ zone = zid, cf = CFrame.lookAt(cb + V(2, 0.6, -4), cb + V(10, 0.6, -4)) })
	addPerson({ zone = zid, cf = CFrame.lookAt(cb + V(2, 0.6, 4), cb + V(10, 0.6, 4)), wave = true })
	-- price board, life jackets, paddleboards and kayaks
	sign(f, "TODAY'S FUN\n🪂 Parasail flight — FREE\n🏍️ Jet ski — FREE\n🏝️ Splash Island — FREE\n🦺 Life jackets for everyone!", CFrame.lookAt(cb + V(-10.6, 5.5, 10), cb + V(-30, 5.5, 10)), V(8, 6, 0.3), C(250, 250, 245), C(20, 60, 120))
	box(f, V(0.3, 0.3, 10), CFrame.new(cb + V(-10.8, 7.5, -8)), C(200, 200, 205), M.Metal)
	for i = 0, 5 do
		box(f, V(0.6, 1.6, 1.3), CFrame.new(cb + V(-10.8, 6.6, -12 + i * 1.6)), i % 2 == 0 and C(250, 110, 20) or C(250, 200, 30), M.Fabric)
	end
	for i = 0, 4 do
		local col = ({ BLUE, YELLOW, ORANGE, GREEN, PINK })[i + 1]
		box(f, V(0.3, 9, 2.2), CFrame.new(cb + V(-13.6, 4.6, -6 + i * 2.6)) * CFrame.Angles(0, 0, math.rad(-12)), col, SMOOTH)
	end
	for i = 0, 2 do
		local kp = onSand(292, -424 - i * 5)
		local kc = CFrame.new(kp + V(0, 0.5, 0)) * CFrame.Angles(0, math.rad(80), 0)
		box(f, V(2.2, 1, 11), kc, ({ ORANGE, YELLOW, GREEN })[i + 1], SMOOTH)
		box(f, V(1.4, 0.3, 2), kc * CFrame.new(0, 0.6, 0), C(30, 30, 35), SMOOTH)
		box(f, V(0.2, 0.2, 6), kc * CFrame.new(0.9, 0.9, -1) * CFrame.Angles(math.rad(10), 0, 0), C(40, 40, 45), M.Metal) -- paddle
	end
	-- sunbeds and umbrellas along the beach
	for i, zz in ipairs({ -350, -362, -388, -414, -446, -460 }) do
		local p = onSand(272 + (i % 2) * 6, zz)
		local col = ({ BLUE, ORANGE, C(250, 250, 250) })[i % 3 + 1]
		vcyl(f, 7, 0.3, p + V(0, 3.5, 0), C(240, 240, 240), M.Metal)
		vcyl(f, 0.5, 8, p + V(0, 7, 0), col, M.Fabric)
		vcyl(f, 0.6, 5, p + V(0, 7.3, 0), C(250, 250, 250), M.Fabric)
		for _, dz in ipairs({ -2, 2 }) do
			box(f, V(5.5, 0.5, 2), CFrame.new(p + V(2, 0.8, dz)), C(250, 250, 250), SMOOTH)
			wedge(f, V(2, 1.6, 1.6), CFrame.new(p + V(-0.9, 1.6, dz)) * CFrame.Angles(0, math.rad(-90), 0), C(250, 250, 250), SMOOTH)
		end
		if i % 2 == 0 then
			addPerson({ zone = zid, cf = CFrame.lookAt(p + V(5, 0.2, 0), p + V(20, 0.2, 0)) })
		end
	end
	-- lifeguard tower
	local lg = onSand(290, -340)
	for _, p in ipairs({ V(-2, 0, -2), V(2, 0, -2), V(-2, 0, 2), V(2, 0, 2) }) do
		vcyl(f, 8, 0.5, lg + p + V(0, 4, 0), C(250, 250, 250), M.Wood)
	end
	box(f, V(6, 0.5, 6), CFrame.new(lg + V(0, 8.2, 0)), C(250, 250, 250), M.WoodPlanks)
	box(f, V(5, 4, 5), CFrame.new(lg + V(-0.5, 10.5, 0)), C(220, 40, 40), SMOOTH)
	box(f, V(5.6, 0.4, 5.6), CFrame.new(lg + V(-0.5, 12.7, 0)), C(250, 250, 250), SMOOTH)
	box(f, V(0.2, 6, 1.4), CFrame.new(lg + V(1, 14, 2.4)), C(240, 240, 240), M.Metal)
	box(f, V(0.1, 1.6, 2.4), CFrame.new(lg + V(1, 16.2, 3.6)), C(250, 200, 30), M.Fabric)
	addPerson({ zone = zid, cf = CFrame.lookAt(lg + V(1.8, 8.45, 0), lg + V(30, 8.45, 0)) })

	-- 🏍️ JET SKI PIER with a floating dock and a row of jet skis
	pier(296, 350, -372, 8)
	box(f, V(14, 0.8, 18), CFrame.new(at(357, -372) + V(0, 0.5, 0)), C(70, 75, 85), SMOOTH)
	sign(f, "🏍️ JET SKIS", CFrame.lookAt(at(297, -372) + V(0, 7.5, 0), at(280, -372) + V(0, 7.5, 0)), V(10, 2.4, 0.4), C(250, 200, 30), C(20, 30, 50))
	for _, dz in ipairs({ -5.5, 5.5 }) do
		vcyl(f, 7, 0.5, at(297, -372 + dz) + V(0, 4, 0), post, M.Wood)
	end
	local booth = box(f, V(2.6, 3.4, 2.4), CFrame.new(at(302, -377) + V(0, DECK + 1.7, 0)), C(250, 250, 250), SMOOTH)
	box(f, V(3.2, 0.3, 3), CFrame.new(at(302, -377) + V(0, DECK + 3.55, 0)), C(250, 200, 30), SMOOTH)
	prompt(booth, "Rent a jet ski 🏍️", "Free — ride the waves!", "jetski").MaxActivationDistance = 14
	for i, x in ipairs({ 308, 320, 332, 344 }) do
		for _, side in ipairs({ -1, 1 }) do
			if not (side == 1 and i > 2) then
				local js = WB.buildJetSki(CFrame.lookAt(at(x, -372 + side * 7.5), at(x + 10, -372 + side * 7.5)), JETSKI_COLORS[(i + side) % #JETSKI_COLORS + 1])
				for _, d in ipairs(js:GetDescendants()) do
					if d:IsA("VehicleSeat") or d:IsA("Sound") or d:IsA("ParticleEmitter") then
						d:Destroy()
					end
				end
				js.Parent = f
			end
		end
	end

	-- 🪂 PARASAIL LAUNCH PLATFORM at the end of a long pier
	pier(296, 384, -430, 8)
	local pl = at(396, -430)
	box(f, V(24, 0.8, 24), CFrame.new(pl + V(0, DECK - 0.4, 0)), C(235, 235, 230), M.WoodPlanks)
	for _, p in ipairs({ V(-11, 0, -11), V(11, 0, -11), V(-11, 0, 11), V(11, 0, 11) }) do
		vcyl(f, 14, 1.1, pl + p + V(0, -5.5, 0), post, M.Wood)
	end
	-- railings on the north and east sides (the boat comes alongside the south side)
	box(f, V(24, 0.3, 0.3), CFrame.new(pl + V(0, DECK + 3, 12)), C(250, 250, 250), M.Metal)
	box(f, V(0.3, 0.3, 24), CFrame.new(pl + V(12, DECK + 3, 0)), C(250, 250, 250), M.Metal)
	for _, s in ipairs({ -1, 1 }) do
		vcyl(f, 3, 0.3, pl + V(s * 11.8, DECK + 1.5, 12), C(250, 250, 250), M.Metal)
		vcyl(f, 3, 0.3, pl + V(12, DECK + 1.5, s * 11.8), C(250, 250, 250), M.Metal)
	end
	local kiosk = box(f, V(3, 3.6, 3), CFrame.new(pl + V(-6, DECK + 1.8, 7)), C(250, 250, 250), SMOOTH)
	box(f, V(3.6, 0.3, 3.6), CFrame.new(pl + V(-6, DECK + 3.75, 7)), C(230, 40, 45), SMOOTH)
	prompt(kiosk, "Go parasailing 🪂", "Fly 50 m above the sea!", "parasail").MaxActivationDistance = 14
	vcyl(f, 12, 0.4, pl + V(-10, DECK + 6, 10), C(200, 200, 205), M.Metal)
	sign(f, "🪂 PARASAIL LAUNCH", CFrame.lookAt(pl + V(-10, DECK + 10.5, 9.7), pl + V(-10, DECK + 10.5, -20)), V(12, 2.6, 0.4), C(230, 40, 45), C(255, 255, 255))
	-- the spare canopy folded on deck, and flags
	for i = 0, 3 do
		box(f, V(5 - i * 0.6, 0.5, 3.5 - i * 0.4), CFrame.new(pl + V(4, DECK + 0.25 + i * 0.5, 6)) * CFrame.Angles(0, math.rad(i * 9), 0), PARA_PALETTES[3][i + 1], M.Fabric)
	end
	for i, x in ipairs({ -8, 0, 8 }) do
		vcyl(f, 10, 0.25, pl + V(x, DECK + 5, 11.5), C(240, 240, 240), M.Metal)
		box(f, V(3, 1.8, 0.1), CFrame.new(pl + V(x + 1.6, DECK + 9, 11.5)), ({ BLUE, YELLOW, C(230, 40, 45) })[i], M.Fabric)
	end
	addPerson({ zone = zid, cf = CFrame.lookAt(pl + V(-3, DECK, 4), pl + V(-3, DECK, -10)), wave = true })
	-- a tow boat waiting at the north side, with a parasail laid out on its back deck
	towBoat(CFrame.lookAt(at(396, -404), at(430, -404)), C(230, 40, 45)).Parent = f
	WB.waterSports = {
		zone = zid,
		launch = pl + V(0, DECK, 0),
		land = CFrame.lookAt(pl + V(-4, DECK + 3, -2), pl + V(30, DECK + 3, -2)),
		jetSpawn = CFrame.lookAt(at(372, -372), at(420, -372)),
		club = cb + V(-16, 0, 0),
	}

	-- 🏝️ SPLASH ISLAND floating aqua park
	local A = at(334, -308)
	pier(296, 334, -308, 6)
	inflatable(f, V(16, 2.2, 16), CFrame.new(A + V(8, 0.2, 0)), BLUE, YELLOW) -- entry platform
	for _, s in ipairs({ -1, 1 }) do
		vcyl(f, 11, 2, A + V(2, 6.7, s * 7), YELLOW, SMOOTH)
	end
	box(f, V(2.4, 2.4, 16), CFrame.new(A + V(2, 12.6, 0)), BLUE, SMOOTH)
	sign(f, "🏝️ SPLASH ISLAND", CFrame.lookAt(A + V(0.7, 12.6, 0), A + V(-20, 12.6, 0)), V(15, 2.2, 0.3), BLUE, C(255, 255, 255))
	-- lifeguard chair on the entry platform
	for _, p in ipairs({ V(12, 0, 4), V(14, 0, 4), V(12, 0, 6), V(14, 0, 6) }) do
		vcyl(f, 6, 0.3, A + p + V(0, 4.3, 0), C(250, 250, 250), M.Metal)
	end
	box(f, V(3, 0.4, 3), CFrame.new(A + V(13, 7.4, 5)), C(220, 40, 40), SMOOTH)
	addPerson({ zone = zid, cf = CFrame.lookAt(A + V(13, 7.6, 5), A + V(60, 7.6, 5)) })
	-- two wobbly balance tubes to the trampoline island
	for i, dz in ipairs({ -3, 3 }) do
		local tb = box(f, V(24, 2.2, 2.2), CFrame.new(A + V(28, 0.2, dz)), i == 1 and YELLOW or C(230, 50, 50), SMOOTH, { Reflectance = 0.12 })
		tb.Shape = Enum.PartType.Cylinder
	end
	-- trampoline island + an "iceberg" to climb and jump off
	inflatable(f, V(20, 2.2, 20), CFrame.new(A + V(50, 0.2, 0)), GREEN, BLUE)
	local tramp = vcyl(f, 0.4, 12, A + V(50, 1.5, 0), C(30, 30, 35), M.Fabric)
	tramp:SetAttribute("Bounce", 95)
	for k = 0, 11 do -- a ring of padded bumpers round the mat
		local a = math.rad(k * 30)
		ball(f, 1.3, A + V(50 + math.cos(a) * 6.6, 1.6, math.sin(a) * 6.6), YELLOW, SMOOTH)
	end
	wedge(f, V(14, 12, 12), CFrame.new(A + V(50, 7.3, 16)), C(235, 245, 255), SMOOTH)
	for k = 0, 9 do
		ball(f, 0.9, A + V(44 + (k % 4) * 4, 3 + k, 11 + k), ({ ORANGE, PINK, YELLOW })[k % 3 + 1], SMOOTH)
	end
	-- stepping stones (jump from pad to pad)
	for i, x in ipairs({ 66, 73, 80, 87 }) do
		vcyl(f, 1.6, 6, A + V(x, 0.5, (i % 2 == 0) and 2 or -2), ({ ORANGE, PINK, C(150, 80, 220), YELLOW })[i], SMOOTH, { Reflectance = 0.12 })
	end
	-- slide island: climbing tower, a big yellow slide, and a diving board over the BLOB
	inflatable(f, V(24, 2.2, 24), CFrame.new(A + V(104, 0.2, 0)), ORANGE, YELLOW)
	box(f, V(10, 14, 10), CFrame.new(A + V(100, 8.3, 4)), BLUE, SMOOTH, { Reflectance = 0.12 })
	for _, p in ipairs({ V(95, 0, -1), V(105, 0, -1), V(95, 0, 9), V(105, 0, 9) }) do
		vcyl(f, 14, 1.4, A + p + V(0, 8.3, 0), YELLOW, SMOOTH)
	end
	trussAt(f, 14, CFrame.new(A + V(94, 8.3, 4)))
	wedge(f, V(8, 15, 30), CFrame.new(A + V(120, 7.8, 4)) * CFrame.Angles(0, math.rad(-90), 0), YELLOW, SMOOTH)
	for _, s in ipairs({ -1, 1 }) do
		local rail = box(f, V(33.6, 1.2, 1.2), CFrame.new(A + V(120, 8.6, 4 + s * 4.3)) * CFrame.Angles(0, 0, -math.atan2(15, 30)), C(230, 50, 50), SMOOTH, { Reflectance = 0.12 })
		rail.Shape = Enum.PartType.Cylinder
	end
	box(f, V(3, 0.6, 14), CFrame.new(A + V(100, 15, -8)), C(250, 250, 250), SMOOTH)
	local blob = box(f, V(14, 3, 10), CFrame.new(A + V(100, 0.8, -20)), BLUE, SMOOTH, { Reflectance = 0.15 })
	blob:SetAttribute("Bounce", 120)
	for _, s in ipairs({ -1, 1 }) do
		local end_ = box(f, V(3, 3, 10), CFrame.new(A + V(100 + s * 7, 0.8, -20)) * CFrame.Angles(0, math.rad(90), 0), BLUE, SMOOTH, { Reflectance = 0.15 })
		end_.Shape = Enum.PartType.Cylinder
		end_:SetAttribute("Bounce", 120)
	end
	sign(f, "JUMP ON THE BLOB! 💥", CFrame.lookAt(A + V(94.9, 13, -1.2), A + V(94.9, 13, -20)), V(7, 1.6, 0.2), YELLOW, C(20, 30, 50))
	-- ladders to climb out of the water
	for _, cf in ipairs({
		CFrame.new(A + V(8, -0.7, -9)), CFrame.new(A + V(50, -0.7, -11)), CFrame.new(A + V(117, -0.7, 0)),
		CFrame.new(A + V(104, -0.7, 13)), CFrame.new(A + V(8, -0.7, 9)),
	}) do
		trussAt(f, 4, cf)
	end
	-- floating donuts and the yellow buoy line round the park
	for i, p in ipairs({ V(30, 0, -14), V(62, 0, 14), V(80, 0, -14), V(128, 0, -16), V(132, 0, 16), V(36, 0, 18) }) do
		vcyl(f, 1.2, 5, A + p + V(0, 0.2, 0), ({ PINK, YELLOW, ORANGE, GREEN, BLUE, C(250, 250, 250) })[i], SMOOTH, { Reflectance = 0.12 })
		vcyl(f, 1.3, 2.2, A + p + V(0, 0.2, 0), C(25, 120, 140), SMOOTH)
	end
	for x = -2, 142, 12 do
		for _, zz in ipairs({ -30, 26 }) do
			ball(f, 1.6, A + V(x, 0.3, zz), YELLOW, SMOOTH)
		end
	end
	for zz = -18, 14, 12 do
		ball(f, 1.6, A + V(142, 0.3, zz), YELLOW, SMOOTH)
	end
	addPerson({ zone = zid, cf = CFrame.lookAt(A + V(46, 1.3, -6), A + V(50, 1.3, 0)), wave = true })
	addPerson({ zone = zid, cf = CFrame.lookAt(A + V(108, 1.3, -6), A + V(100, 1.3, -20)) })
	addPerson({ zone = zid, cf = CFrame.lookAt(A + V(100, 15.3, 2), A + V(100, 15.3, -20)) })
	addPerson({ zone = zid, cf = CFrame.lookAt(A + V(12, 1.3, -3), A + V(30, 1.3, -3)) })

	-- show-offs for the view: parasails flying over the sea, jet skiers carving figure-eights
	local north = {}
	for i, p in ipairs(PARA_ROUTE) do
		north[i] = V(p.X, 0, -p.Z)
	end
	for i, rig in ipairs({ { "NorthLoop", 0, 170 }, { "NorthLoop", 0.5, 130 }, { "RidePath", 0.5, 150 } }) do
		local m = Instance.new("Model")
		m.Name = "ParasailShow"
		m:SetAttribute("Loop", rig[1])
		m:SetAttribute("Phase", rig[2])
		m:SetAttribute("Rope", rig[3])
		local p0 = rig[1] == "NorthLoop" and north[1] or PARA_ROUTE[1]
		local bcf = CFrame.lookAt(o + p0, o + p0 + V(1, 0, 0))
		local boat = towBoat(bcf, ({ C(20, 90, 180), C(30, 30, 40), C(240, 150, 20) })[i])
		boat.Name = "Boat"
		boat.Parent = m
		local fcf = bcf * CFrame.new(0, rig[3] * 0.8 + 3, rig[3] * 0.6 + 6)
		local flyer = WB.buildParasailChute(fcf * CFrame.new(0, 4.4, 0), PARA_PALETTES[i % #PARA_PALETTES + 1])
		flyer.Name = "Flyer"
		riderDummy(flyer, fcf, "up", nil, C(250, 200, 30))
		flyer.Parent = m
		ropeBeam(boat.TowPost.Tow, flyer.Harness.Tow, 0.15, C(250, 250, 250))
		m.Parent = f
	end
	for i, js in ipairs({ { V(560, 0, -300), 42, 20 }, { V(520, 0, -190), 30, 17 }, { V(660, 0, -350), 50, 23 } }) do
		local cf = CFrame.lookAt(o + js[1], o + js[1] + V(0, 0, -1))
		local m = WB.buildJetSki(cf, JETSKI_COLORS[i])
		m.Name = "JetSkiShow"
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("VehicleSeat") then
				d:Destroy()
			elseif d:IsA("BasePart") then
				d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
			elseif d:IsA("Sound") then
				d.Volume = 0.22
				d.RollOffMaxDistance = 160
				d.Playing = true
			end
		end
		riderDummy(m, cf * CFrame.new(0, 2.0, 2.0), "forward", nil, ({ C(250, 110, 20), C(250, 200, 30), C(30, 140, 230) })[i])
		m.PrimaryPart = nil
		m.WorldPivot = cf
		m:SetAttribute("Center", o + js[1])
		m:SetAttribute("Radius", js[2])
		m:SetAttribute("Speed", js[3])
		m:SetAttribute("Phase", i * 2.1)
		m.Parent = f
	end

	-- 🚤 JUMP RAMPS floating out at sea: drive a speedboat or jet ski over one fast and you fly!
	-- (the ramp itself doesn't block the boat; ClientMain launches the boat when it drives onto it)
	for i, r in ipairs({ { V(450, 0, -230), V(1, 0, 0) }, { V(620, 0, -180), V(1, 0, 0) }, { V(720, 0, -280), V(0, 0, -1) } }) do
		local pos = o + r[1]
		local rcf = CFrame.lookAt(pos, pos - r[2]) -- the high end points the way you drive
		local ramp = wedge(f, V(12, 3.2, 16), rcf * CFrame.new(0, 1.0, 0), i % 2 == 1 and ORANGE or YELLOW, SMOOTH)
		ramp.Name = "BoatRamp"
		ramp.CanCollide, ramp.CanQuery, ramp.CanTouch = false, false, false
		ramp.Reflectance = 0.12
		CollectionService:AddTag(ramp, "BoatRamp")
		for _, s in ipairs({ -1, 1 }) do
			local tube = box(f, V(16, 1.4, 1.4), rcf * CFrame.new(s * 6.4, 0.2, 0) * CFrame.Angles(0, math.rad(90), 0), BLUE, SMOOTH, { CanCollide = false, CanQuery = false })
			tube.Shape = Enum.PartType.Cylinder
			-- marker buoys with flags so you can find the ramps from far away
			ball(f, 2, (rcf * CFrame.new(s * 10, 0.4, 10)).Position, YELLOW, SMOOTH)
			vcyl(f, 7, 0.3, (rcf * CFrame.new(s * 10, 4, 10)).Position, C(240, 240, 240), M.Metal)
			box(f, V(0.1, 1.6, 2.6), rcf * CFrame.new(s * 10, 6.6, 8.6), C(230, 40, 45), M.Fabric)
		end
		sign(f, "🚤 JUMP!", rcf * CFrame.new(0, 3.6, 12) * CFrame.Angles(0, math.pi, 0), V(7, 1.6, 0.3), C(230, 40, 45), C(255, 255, 255))
	end

	-- 🪂 PARACHUTE CATCH on the beach: gifts float down on little parachutes — catch them before they land!
	local cc = onSand(282, -552)
	local cbooth = box(f, V(6, 3.4, 3), CFrame.new(cc + V(0, 1.7, 0)), C(250, 250, 250), SMOOTH)
	box(f, V(7, 0.4, 4), CFrame.new(cc + V(0, 3.6, 0)), C(240, 90, 150), SMOOTH)
	for _, dz in ipairs({ -3.2, 3.2 }) do
		vcyl(f, 9, 0.4, cc + V(-1, 4.5, dz), C(240, 240, 240), M.Metal)
	end
	sign(f, "🪂 PARACHUTE CATCH\nCatch the gifts before they land!", CFrame.lookAt(cc + V(-1, 8, 0), cc + V(-30, 8, 0)), V(12, 3.4, 0.3), C(240, 90, 150), C(255, 255, 255))
	prompt(cbooth, "Play Parachute Catch 🪂", "60 seconds — how many can you catch?", "catchGame").MaxActivationDistance = 14
	addPerson({ zone = zid, cf = CFrame.lookAt(cc + V(2.5, 0, 0), cc + V(-10, 0, 0)), wave = true })
	-- a couple of gifts that already landed, for show
	for i, dz in ipairs({ -30, -70, -110 }) do
		local gp = onSand(278 + i * 4, -552 + dz)
		box(f, V(1.8, 1.8, 1.8), CFrame.new(gp + V(0, 0.9, 0)), ({ C(230, 50, 60), C(60, 140, 230), C(255, 200, 40) })[i], SMOOTH)
		box(f, V(1.85, 1.85, 0.3), CFrame.new(gp + V(0, 0.9, 0)), C(255, 255, 255), SMOOTH)
		box(f, V(5, 0.2, 4), CFrame.new(gp + V(2.6, 0.15, 0)) * CFrame.Angles(0, math.rad(20), math.rad(4)), ({ C(255, 200, 40), C(230, 50, 60), C(60, 190, 110) })[i], M.Fabric)
	end
	local cy = onSand(282, -630).Y
	WB.catchGame = { zone = zid, booth = cc, center = V(o.X + 282, cy, o.Z - 630), size = V(32, 0, 130) }

	-- the kit every player's screen uses for the parasail ride (see WaterSports.lua)
	local RS = game:GetService("ReplicatedStorage")
	local kit = Instance.new("Folder")
	kit.Name = "WaterSportsKit"
	local function pathFolder(name, pts)
		local pf = Instance.new("Folder")
		pf.Name = name
		for i, p in ipairs(pts) do
			local v = Instance.new("Vector3Value")
			v.Name = string.format("%02d", i)
			v.Value = o + p
			v.Parent = pf
		end
		pf.Parent = kit
	end
	pathFolder("RidePath", PARA_ROUTE)
	pathFolder("NorthLoop", north)
	pathFolder("DolphinPods", { V(1120, 0, -690), V(700, 0, -600), V(900, 0, 560) })
	local tmpl = towBoat(CFrame.new(o), C(230, 40, 45))
	tmpl.Name = "TowBoat"
	tmpl.Parent = kit
	kit.Parent = RS
end

---------------- HOME: Sunny City ----------------
local function yacht(parent, cf, len)
	local white, dark = C(248, 248, 250), C(30, 35, 45)
	box(parent, V(len * 0.28, 4, len), cf * CFrame.new(0, 1, 0), white, SMOOTH)
	wedge(parent, V(len * 0.28, 4, len * 0.25), cf * CFrame.new(0, 1, -len * 0.625), white, SMOOTH)
	box(parent, V(len * 0.28 + 0.2, 0.8, len), cf * CFrame.new(0, -0.6, 0), C(20, 40, 90), SMOOTH)
	box(parent, V(len * 0.22, 3.5, len * 0.55), cf * CFrame.new(0, 4.75, len * 0.08), white, SMOOTH)
	box(parent, V(len * 0.225, 1.4, len * 0.5), cf * CFrame.new(0, 4.9, len * 0.08), dark, M.Glass)
	box(parent, V(len * 0.16, 2.5, len * 0.3), cf * CFrame.new(0, 7.75, len * 0.12), white, SMOOTH)
	box(parent, V(len * 0.165, 1, len * 0.26), cf * CFrame.new(0, 7.9, len * 0.12), dark, M.Glass)
end

-- supertall spire tower (the city's landmark)
local function megaTower(parent, pos)
	local m = Instance.new("Model")
	m.Name = "Sky Spire"
	local y = 0
	for i = 0, 13 do
		local w = 60 - i * 3.6
		local h = 52 - i * 1.6
		local seg = CFrame.new(pos + V(0, y, 0)) * CFrame.Angles(0, math.rad(i * 9), 0)
		box(m, V(w, h, w * 0.7), seg * CFrame.new(0, h / 2, 0), C(150, 180, 200), M.Glass, { Reflectance = 0.35 })
		box(m, V(w * 0.7, h, w), seg * CFrame.new(0, h / 2, 0), C(140, 170, 190), M.Glass, { Reflectance = 0.35 })
		box(m, V(w + 0.6, 1, w * 0.7 + 0.6), seg * CFrame.new(0, h, 0), C(225, 225, 230), M.Metal)
		box(m, V(w * 0.7 + 0.6, 1, w + 0.6), seg * CFrame.new(0, h, 0), C(225, 225, 230), M.Metal)
		y += h
	end
	vcyl(m, 120, 2.5, pos + V(0, y + 60, 0), C(215, 215, 220), M.Metal)
	box(m, V(1.5, 1.5, 1.5), CFrame.new(pos + V(0, y + 121, 0)), C(255, 60, 60), M.Neon)
	-- fountain lake in front
	box(m, V(90, 0.6, 40), CFrame.new(pos + V(0, 0.2, 70)), C(40, 110, 140), M.Glass, { Transparency = 0.25, CanCollide = false })
	for x = -36, 36, 12 do
		vcyl(m, 8, 1.2, pos + V(x, 4, 70), C(220, 240, 255), M.ForceField, { CanCollide = false })
	end
	m.Parent = parent
	return m
end

------------------------------------------------------------------
-- ZOO ANIMALS (smooth rounded shapes; they face -Z, origin = the ground under them)
-- Parts tagged with attributes let the client animate them: "Leg" (+1/-1 = which pair swings together, "Hip" = joint),
-- "Head" (turns around the model's "NeckPivot"), "Tail" (swishes around "TailPivot").
------------------------------------------------------------------
function WB.animal(kind, s)
	s = s or 1
	local m = Instance.new("Model")
	m.Name = kind
	local nc = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = true }
	local deg = math.rad
	local function tag(p, t)
		if t == "head" then
			p:SetAttribute("Head", true)
		elseif t == "tail" then
			p:SetAttribute("Tail", true)
		elseif type(t) == "table" then
			p:SetAttribute("Leg", t[1])
			p:SetAttribute("Hip", t[2] * s)
		end
		return p
	end
	-- ellipsoid
	local function O(size, pos, color, mat, rot, t)
		local p = box(m, size * s, CFrame.new(pos * s) * (rot or CFrame.new()), color, mat or SMOOTH, nc)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return tag(p, t)
	end
	-- block
	local function P(size, pos, color, mat, rot, t)
		return tag(box(m, size * s, CFrame.new(pos * s) * (rot or CFrame.new()), color, mat or SMOOTH, nc), t)
	end
	-- cylinder along the line a -> b
	local function Cyl(a, b, d, color, mat, t)
		local mid, len = (a + b) / 2, (b - a).Magnitude
		local p = box(m, V(len, d, d) * s, CFrame.lookAt(mid * s, b * s) * CFrame.Angles(0, math.rad(90), 0), color, mat or SMOOTH, nc)
		p.Shape = Enum.PartType.Cylinder
		return tag(p, t)
	end
	-- a chain of ellipsoids through a list of points (necks, trunks, tails)
	local function chain(pts, d0, d1, color, mat, t, stretch)
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local k = (i - 1) / math.max(1, #pts - 2)
			local d = d0 + (d1 - d0) * k
			local len = (b - a).Magnitude * (stretch or 1.5)
			O(V(d, d, len), (a + b) / 2, color, mat, CFrame.lookAt(V(), b - a), t)
		end
	end
	local function eye(pos, d, iris)
		O(V(d, d, d * 0.6), pos, iris or C(20, 16, 12), SMOOTH, nil, "head")
		O(V(d * 0.3, d * 0.3, d * 0.2), pos + V(pos.X > 0 and -d * 0.12 or d * 0.12, d * 0.18, -d * 0.28), C(255, 255, 255), M.Neon, nil, "head")
	end
	-- a leg: thigh + shin + foot. gait = +1 / -1, style = "hoof" | "paw" | "pad"
	local function leg(x, z, hipY, thick, color, footC, gait, style, lowerC)
		local hip = V(x, hipY, z)
		local t = { gait, hip }
		local knee = hipY * 0.45
		O(V(thick * 1.05, hipY - knee + thick * 0.6, thick * 1.25), V(x, (hipY + knee) / 2 + thick * 0.15, z), color, nil, nil, t)
		O(V(thick * 0.62, knee + thick * 0.3, thick * 0.68), V(x, knee / 2 + 0.15, z), lowerC or color, nil, nil, t)
		if style == "hoof" then
			P(V(thick * 0.66, 0.38, thick * 0.78), V(x, 0.19, z - 0.04), footC, SMOOTH, nil, t)
		elseif style == "pad" then
			local f = Cyl(V(x, 0.25, z), V(x, 0.26 + 0.01, z), thick * 1.2, footC, M.Slate, t)
			f.CFrame = CFrame.new(V(x, 0.22, z) * s) * CFrame.Angles(0, 0, math.rad(90))
			f.Size = V(0.44, thick * 1.18, thick * 1.18) * s
			for k = -1, 1 do
				O(V(0.3, 0.26, 0.2), V(x + k * thick * 0.3, 0.16, z - thick * 0.55), C(225, 215, 195), SMOOTH, nil, t) -- toenails
			end
		else
			O(V(thick * 0.95, 0.55, thick * 1.25), V(x, 0.27, z - thick * 0.25), footC, nil, nil, t)
		end
	end
	local function tail(pts, d0, d1, color, tuftC, tuftD)
		m:SetAttribute("TailPivot", pts[1] * s)
		chain(pts, d0, d1, color, M.Fabric, "tail", 1.4)
		if tuftC then
			O(V(tuftD, tuftD * 1.4, tuftD), pts[#pts], tuftC, M.Fabric, nil, "tail")
		end
	end

	if kind == "lion" or kind == "lioness" then
		local male = kind == "lion"
		local fur = male and C(196, 148, 84) or C(206, 164, 104)
		local light, mane, dark = C(232, 205, 160), C(110, 64, 30), C(60, 38, 25)
		-- body: chest, belly and haunches
		O(V(3.0, 3.0, 6.6), V(0, 4.2, 0.3), fur, M.Fabric)
		O(V(3.1, 3.3, 3.2), V(0, 4.4, -2.1), fur, M.Fabric)
		O(V(2.9, 3.0, 3.1), V(0, 4.3, 2.6), fur, M.Fabric)
		O(V(2.2, 1.2, 4.8), V(0, 3.1, 0.4), light, M.Fabric)
		leg(-0.95, -2.3, 4.1, 1.1, fur, light, 1, "paw")
		leg(0.95, -2.3, 4.1, 1.1, fur, light, -1, "paw")
		leg(-1.0, 2.7, 4.3, 1.25, fur, light, -1, "paw")
		leg(1.0, 2.7, 4.3, 1.25, fur, light, 1, "paw")
		m:SetAttribute("NeckPivot", V(0, 5.0, -3.0) * s)
		if male then
			-- big shaggy mane, darker at the back
			O(V(4.4, 4.6, 3.4), V(0, 5.6, -3.5), mane, M.Fabric, nil, "head")
			O(V(3.4, 3.2, 2.6), V(0, 4.2, -3.2), mane, M.Fabric, nil, "head")
			for i = 0, 9 do
				local a = i / 10 * math.pi * 2
				O(V(1.3, 1.3, 1.6), V(math.cos(a) * 1.9, 5.7 + math.sin(a) * 1.95, -4.35), i % 2 == 0 and mane or C(140, 85, 40), M.Fabric, nil, "head")
			end
		end
		local hy, hz = male and 5.7 or 5.3, male and -4.9 or -4.4
		O(V(2.0, 2.0, 2.3), V(0, hy, hz), fur, M.Fabric, nil, "head")
		O(V(1.35, 1.0, 1.4), V(0, hy - 0.5, hz - 1.1), light, M.Fabric, nil, "head") -- muzzle
		O(V(0.9, 0.5, 0.9), V(0, hy - 1.0, hz - 0.9), light, M.Fabric, nil, "head") -- chin
		P(V(0.6, 0.38, 0.35), V(0, hy - 0.12, hz - 1.72), C(70, 40, 35), SMOOTH, CFrame.Angles(deg(-20), 0, 0), "head") -- nose
		P(V(0.08, 0.5, 0.1), V(0, hy - 0.55, hz - 1.78), dark, SMOOTH, nil, "head")
		for _, sx in ipairs({ -1, 1 }) do
			eye(V(sx * 0.5, hy + 0.35, hz - 0.95), 0.32, C(190, 140, 40))
			O(V(0.16, 0.22, 0.12), V(sx * 0.5, hy + 0.35, hz - 1.08), C(15, 12, 10), SMOOTH, nil, "head")
			O(V(0.6, 0.55, 0.25), V(sx * 0.8, hy + 1.0, hz + 0.3), fur, M.Fabric, nil, "head") -- ears
			O(V(0.35, 0.3, 0.1), V(sx * 0.8, hy + 1.0, hz + 0.18), dark, M.Fabric, nil, "head")
			for w = -1, 1 do
				P(V(1.1, 0.03, 0.03), V(sx * 0.95, hy - 0.45 + w * 0.12, hz - 1.4), C(240, 240, 235), SMOOTH, CFrame.Angles(0, deg(sx * 15), deg(sx * w * 8)), "head") -- whiskers
			end
		end
		tail({ V(0, 4.8, 4.0), V(0, 4.0, 5.2), V(0, 2.6, 5.9), V(0, 1.6, 6.3) }, 0.4, 0.3, fur, dark, 0.55)
	elseif kind == "elephant" then
		local skin, dark, tusk = C(132, 128, 124), C(105, 100, 98), C(242, 236, 220)
		O(V(6.2, 6.0, 9.6), V(0, 8.0, 0.3), skin, M.Slate)
		O(V(5.4, 3.0, 7.2), V(0, 6.2, 0.4), skin, M.Slate)
		O(V(5.6, 5.4, 4.4), V(0, 8.6, -2.6), skin, M.Slate) -- shoulders
		for _, q in ipairs({ { -1.7, -2.9, 1 }, { 1.7, -2.9, -1 }, { -1.75, 3.2, -1 }, { 1.75, 3.2, 1 } }) do
			leg(q[1], q[2], 7.0, 2.1, skin, C(200, 195, 185), q[3], "pad")
		end
		m:SetAttribute("NeckPivot", V(0, 9.5, -4.0) * s)
		O(V(4.2, 4.4, 3.8), V(0, 10.0, -5.1), skin, M.Slate, nil, "head")
		O(V(3.4, 2.3, 2.8), V(0, 11.7, -5.0), skin, M.Slate, nil, "head") -- forehead dome
		for _, sx in ipairs({ -1, 1 }) do
			O(V(0.4, 5.0, 4.2), V(sx * 2.5, 9.6, -3.9), skin, M.Slate, CFrame.Angles(0, deg(sx * 28), 0), "head") -- big ears
			O(V(0.3, 3.8, 3.0), V(sx * 2.42, 9.5, -3.75), C(170, 140, 140), M.Slate, CFrame.Angles(0, deg(sx * 28), 0), "head")
			eye(V(sx * 1.55, 10.6, -6.4), 0.4)
			-- curved tusks
			chain({ V(sx * 0.9, 8.4, -6.6), V(sx * 0.95, 7.3, -7.5), V(sx * 0.8, 6.9, -8.6) }, 0.5, 0.35, tusk, SMOOTH, "head", 1.25)
		end
		-- the trunk, curling at the tip
		chain({ V(0, 9.4, -6.6), V(0, 8.2, -7.6), V(0, 6.6, -8.0), V(0, 5.0, -8.1), V(0, 3.6, -7.9), V(0, 2.6, -7.4), V(0, 2.4, -6.8) }, 1.6, 0.6, skin, M.Slate, "head", 1.35)
		for k = 1, 5 do
			P(V(1.4 - k * 0.12, 0.06, 0.08), V(0, 8.6 - k * 1.1, -7.75 - math.min(k, 3) * 0.12), dark, SMOOTH, nil, "head") -- trunk wrinkles
		end
		tail({ V(0, 8.0, 5.0), V(0, 6.5, 5.6), V(0, 5.0, 5.8) }, 0.4, 0.3, skin, C(40, 35, 30), 0.45)
	elseif kind == "giraffe" then
		local base, spot, dark = C(228, 186, 112), C(140, 80, 38), C(55, 42, 35)
		O(V(3.0, 3.0, 5.8), V(0, 10.0, 0), base, M.Fabric)
		O(V(3.0, 3.3, 3.0), V(0, 10.5, -2.0), base, M.Fabric)
		O(V(2.6, 2.6, 2.6), V(0, 9.6, 2.3), base, M.Fabric)
		O(V(2.1, 1.0, 4.0), V(0, 8.8, 0.3), C(240, 220, 180), M.Fabric)
		for _, q in ipairs({ { -0.85, -2.1, 1 }, { 0.85, -2.1, -1 }, { -0.85, 2.4, -1 }, { 0.85, 2.4, 1 } }) do
			leg(q[1], q[2], 9.4, 0.85, base, dark, q[3], "hoof", C(240, 225, 195))
		end
		-- the long neck with its short dark mane
		m:SetAttribute("NeckPivot", V(0, 11.0, -2.4) * s)
		local neck = { V(0, 11.0, -2.6), V(0, 12.8, -3.3), V(0, 14.6, -3.9), V(0, 16.3, -4.4), V(0, 17.9, -4.8) }
		chain(neck, 1.9, 1.05, base, M.Fabric, "head", 1.4)
		for i = 1, #neck - 1 do
			local a, b = neck[i], neck[i + 1]
			O(V(0.3, 0.5, (b - a).Magnitude * 1.2), (a + b) / 2 + V(0, 0.2, 0.75 - i * 0.08), dark, M.Fabric, CFrame.lookAt(V(), b - a), "head")
			for _, sx in ipairs({ -1, 1 }) do
				local mid = (a + b) / 2
				local r = (1.9 + (1.05 - 1.9) * (i - 1) / 3) / 2
				O(V(0.1, 0.65, 0.75), mid + V(sx * (r - 0.05), 0, 0), spot, M.Fabric, CFrame.lookAt(V(), b - a), "head")
			end
		end
		-- head, muzzle, horns (ossicones), ears
		O(V(1.05, 1.1, 2.4), V(0, 18.6, -5.5), base, M.Fabric, CFrame.Angles(deg(-15), 0, 0), "head")
		O(V(0.9, 0.85, 1.2), V(0, 18.25, -6.6), C(200, 160, 110), M.Fabric, nil, "head")
		P(V(0.5, 0.12, 0.2), V(0, 18.0, -7.15), dark, SMOOTH, nil, "head")
		for _, sx in ipairs({ -1, 1 }) do
			Cyl(V(sx * 0.3, 19.0, -5.0), V(sx * 0.35, 20.0, -4.9), 0.24, base, M.Fabric, "head")
			O(V(0.38, 0.38, 0.38), V(sx * 0.35, 20.1, -4.9), dark, M.Fabric, nil, "head")
			O(V(0.25, 0.4, 0.8), V(sx * 0.75, 19.0, -4.8), base, M.Fabric, CFrame.Angles(0, deg(sx * 50), deg(sx * 20)), "head")
			eye(V(sx * 0.5, 18.95, -5.9), 0.3)
		end
		-- patchy coat on the body sides
		for _, sx in ipairs({ -1, 1 }) do
			for zz = -2.6, 2.6, 0.95 do
				for y = 9.0, 11.3, 0.9 do
					local off = (math.floor(y * 2) % 2) * 0.45
					local zp = zz + off
					local k = 1 - (zp / 3.0) ^ 2
					if k > 0.15 then
						local r = 1.5 * math.sqrt(k) * math.sqrt(math.max(0, 1 - ((y - 10) / 1.7) ^ 2))
						if r > 0.4 then
							O(V(0.1, 0.65, 0.7), V(sx * r, y, zp), spot, M.Fabric)
						end
					end
				end
			end
		end
		tail({ V(0, 10.6, 3.4), V(0, 9.0, 3.9), V(0, 7.2, 4.0) }, 0.25, 0.2, base, dark, 0.45)
	elseif kind == "zebra" then
		local white, black = C(242, 242, 240), C(22, 22, 26)
		O(V(2.4, 2.6, 5.0), V(0, 4.6, 0), white, M.Fabric)
		O(V(2.4, 2.8, 2.4), V(0, 4.8, -1.8), white, M.Fabric)
		O(V(2.5, 2.6, 2.6), V(0, 4.7, 2.0), white, M.Fabric)
		-- stripes wrapping round the body
		for zz = -2.2, 2.3, 0.5 do
			local k = math.max(0, 1 - (zz / 3.0) ^ 2)
			local w, h = 2.5 * math.sqrt(k) + 0.06, 2.75 * math.sqrt(k) + 0.06
			if w > 0.8 then
				O(V(w, h, 0.2), V(0, 4.7, zz), black, M.Fabric, CFrame.Angles(deg(zz > 1 and -25 or 8), 0, 0))
			end
		end
		for _, q in ipairs({ { -0.7, -1.9, 1 }, { 0.7, -1.9, -1 }, { -0.72, 2.1, -1 }, { 0.72, 2.1, 1 } }) do
			leg(q[1], q[2], 4.0, 0.7, white, black, q[3], "hoof")
			for y = 0.7, 2.7, 0.5 do
				O(V(0.66, 0.14, 0.72), V(q[1], y, q[2]), black, M.Fabric, nil, { q[3], V(q[1], 4.0, q[2]) })
			end
		end
		m:SetAttribute("NeckPivot", V(0, 5.6, -2.4) * s)
		local neck = { V(0, 5.6, -2.5), V(0, 6.4, -3.3), V(0, 7.1, -3.9) }
		chain(neck, 1.3, 1.0, white, M.Fabric, "head", 1.5)
		for i = 0, 3 do
			O(V(1.25, 0.18, 0.9), V(0, 5.9 + i * 0.4, -2.8 - i * 0.35), black, M.Fabric, CFrame.Angles(deg(-40), 0, 0), "head")
		end
		P(V(0.22, 0.6, 2.4), V(0, 7.35, -3.2), black, M.Fabric, CFrame.Angles(deg(-50), 0, 0), "head") -- upright mane
		O(V(0.95, 1.0, 2.4), V(0, 6.9, -4.6), white, M.Fabric, CFrame.Angles(deg(30), 0, 0), "head")
		O(V(0.85, 0.75, 0.85), V(0, 6.25, -5.5), C(45, 40, 40), M.Fabric, nil, "head") -- dark muzzle
		for i = 0, 2 do
			O(V(1.0, 0.12, 0.5), V(0, 7.25 - i * 0.3, -4.4 - i * 0.35), black, M.Fabric, CFrame.Angles(deg(30), 0, 0), "head")
		end
		for _, sx in ipairs({ -1, 1 }) do
			O(V(0.3, 0.85, 0.28), V(sx * 0.35, 7.9, -4.0), white, M.Fabric, CFrame.Angles(0, 0, deg(sx * 15)), "head")
			eye(V(sx * 0.45, 7.1, -4.6), 0.25)
		end
		tail({ V(0, 5.0, 2.9), V(0, 4.0, 3.3), V(0, 3.0, 3.4) }, 0.25, 0.2, white, black, 0.4)
	elseif kind == "penguin" or kind == "penguinChick" then
		local chick = kind == "penguinChick"
		local black, white, gold = C(25, 28, 36), C(246, 246, 246), C(255, 185, 40)
		if chick then
			black, white = C(110, 110, 115), C(200, 200, 205)
		end
		O(V(1.6, 2.5, 1.5), V(0, 1.35, 0), black)
		O(V(1.3, 2.2, 1.0), V(0, 1.3, -0.32), white)
		O(V(1.05, 1.0, 1.05), V(0, 2.7, -0.05), chick and C(40, 40, 45) or black, nil, nil, "head")
		m:SetAttribute("NeckPivot", V(0, 2.4, 0) * s)
		if not chick then
			for _, sx in ipairs({ -1, 1 }) do
				O(V(0.12, 0.5, 0.4), V(sx * 0.48, 2.55, -0.12), gold, nil, nil, "head")
			end
			O(V(0.18, 0.18, 0.75), V(0, 2.6, -0.75), black, nil, CFrame.Angles(deg(10), 0, 0), "head")
			O(V(0.1, 0.1, 0.4), V(0, 2.53, -0.85), C(255, 140, 60), nil, nil, "head")
		else
			O(V(0.9, 0.5, 0.4), V(0, 2.6, -0.42), white, nil, nil, "head") -- white face mask
			O(V(0.14, 0.14, 0.35), V(0, 2.62, -0.72), black, nil, nil, "head")
		end
		for _, sx in ipairs({ -1, 1 }) do
			eye(V(sx * 0.28, 2.85, -0.45), 0.14)
			O(V(0.14, 1.35, 0.5), V(sx * 0.82, 1.5, 0.05), black, nil, CFrame.Angles(0, 0, deg(sx * 14)), { sx, V(sx * 0.75, 2.1, 0) })
			O(V(0.35, 0.12, 0.55), V(sx * 0.3, 0.06, -0.22), C(60, 55, 50), nil, nil, { -sx, V(sx * 0.3, 0.4, 0) })
		end
	elseif kind == "flamingo" then
		local pink, deep, black, legC = C(250, 140, 165), C(235, 95, 130), C(30, 30, 30), C(225, 120, 140)
		O(V(1.25, 1.15, 2.1), V(0, 4.0, 0.2), pink, M.Fabric)
		O(V(1.0, 0.7, 1.0), V(0, 4.15, 1.2), deep, M.Fabric)
		O(V(1.3, 0.35, 0.7), V(0, 4.25, 1.0), black, M.Fabric) -- dark flight feathers
		m:SetAttribute("NeckPivot", V(0, 4.4, -0.6) * s)
		chain({ V(0, 4.3, -0.65), V(0, 4.9, -1.0), V(0, 5.5, -0.95), V(0, 6.0, -0.65), V(0, 6.45, -0.55), V(0, 6.75, -0.75) }, 0.38, 0.28, pink, M.Fabric, "head", 1.5)
		O(V(0.48, 0.48, 0.6), V(0, 6.85, -0.85), pink, M.Fabric, nil, "head")
		O(V(0.22, 0.22, 0.45), V(0, 6.75, -1.25), C(250, 220, 210), SMOOTH, CFrame.Angles(deg(20), 0, 0), "head")
		O(V(0.2, 0.2, 0.4), V(0, 6.55, -1.4), black, SMOOTH, CFrame.Angles(deg(60), 0, 0), "head")
		for _, sx in ipairs({ -1, 1 }) do
			eye(V(sx * 0.2, 6.95, -0.95), 0.1, C(240, 200, 40))
		end
		local oneLeg = rng:NextNumber() < 0.35
		for _, sx in ipairs({ -1, 1 }) do
			local t = { sx, V(sx * 0.25, 3.6, 0.2) }
			if oneLeg and sx == 1 then
				Cyl(V(sx * 0.25, 3.5, 0.2), V(sx * 0.25, 2.6, -0.3), 0.15, legC, SMOOTH)
				Cyl(V(sx * 0.25, 2.6, -0.3), V(sx * 0.25, 3.3, 0.4), 0.14, legC, SMOOTH) -- folded up
			else
				Cyl(V(sx * 0.25, 3.6, 0.2), V(sx * 0.25, 2.1, 0.35), 0.17, legC, SMOOTH, t)
				O(V(0.28, 0.28, 0.28), V(sx * 0.25, 2.1, 0.35), legC, SMOOTH, nil, t) -- "knee" (really the ankle!)
				Cyl(V(sx * 0.25, 2.1, 0.35), V(sx * 0.25, 0.15, 0.25), 0.15, legC, SMOOTH, t)
				P(V(0.5, 0.08, 0.55), V(sx * 0.25, 0.06, -0.05), legC, SMOOTH, nil, t)
			end
		end
	elseif kind == "panda" then
		local white, black = C(246, 246, 240), C(28, 28, 30)
		O(V(3.2, 3.0, 4.6), V(0, 3.1, 0.3), white, M.Fabric)
		O(V(3.3, 1.9, 2.0), V(0, 3.4, -1.2), black, M.Fabric) -- black shoulder band
		O(V(2.8, 2.6, 2.6), V(0, 3.0, 1.6), white, M.Fabric)
		for _, q in ipairs({ { -1.0, -1.5, 1 }, { 1.0, -1.5, -1 }, { -1.0, 1.8, -1 }, { 1.0, 1.8, 1 } }) do
			leg(q[1], q[2], 2.9, 1.2, black, black, q[3], "paw")
		end
		m:SetAttribute("NeckPivot", V(0, 3.6, -2.0) * s)
		O(V(2.5, 2.2, 2.2), V(0, 4.1, -2.6), white, M.Fabric, nil, "head")
		O(V(1.1, 0.8, 0.9), V(0, 3.75, -3.6), white, M.Fabric, nil, "head") -- muzzle
		O(V(0.42, 0.28, 0.22), V(0, 3.95, -4.05), black, SMOOTH, nil, "head") -- nose
		for _, sx in ipairs({ -1, 1 }) do
			O(V(0.85, 0.85, 0.45), V(sx * 0.95, 5.05, -2.3), black, M.Fabric, nil, "head") -- ears
			O(V(0.62, 0.78, 0.3), V(sx * 0.5, 4.3, -3.55), black, M.Fabric, CFrame.Angles(0, 0, deg(sx * -35)), "head") -- eye patches
			eye(V(sx * 0.5, 4.35, -3.66), 0.18)
		end
		-- a bit of bamboo in its mouth
		Cyl(V(-1.2, 3.65, -3.7), V(1.4, 3.9, -3.5), 0.22, C(120, 170, 60), M.Wood, "head")
		for k = 0, 2 do
			O(V(0.15, 0.1, 0.9), V(1.1 + k * 0.1, 3.95 + k * 0.1, -3.5 - k * 0.3), C(90, 160, 60), SMOOTH, CFrame.Angles(0, deg(30 * k), 0), "head")
		end
		tail({ V(0, 3.6, 2.9), V(0, 3.3, 3.2) }, 0.6, 0.5, white, nil)
	elseif kind == "crocodile" then
		local skin, belly, dark = C(72, 90, 50), C(170, 165, 115), C(48, 60, 34)
		O(V(2.6, 1.2, 6.0), V(0, 0.95, -0.2), skin, M.Slate)
		O(V(2.2, 0.5, 5.4), V(0, 0.5, -0.2), belly, M.Slate)
		-- head: wide jaws, teeth sticking out, eyes and nostrils on top
		m:SetAttribute("NeckPivot", V(0, 1.0, -3.0) * s)
		O(V(1.8, 0.9, 2.0), V(0, 1.1, -3.6), skin, M.Slate, nil, "head")
		O(V(1.25, 0.45, 3.4), V(0, 1.05, -5.7), skin, M.Slate, nil, "head")
		O(V(1.2, 0.4, 3.2), V(0, 0.68, -5.6), belly, M.Slate, nil, "head")
		for zz = -7.0, -4.4, 0.4 do
			for _, sx in ipairs({ -1, 1 }) do
				P(V(0.08, 0.28, 0.1), V(sx * 0.55, 0.85, zz), C(245, 240, 215), SMOOTH, nil, "head")
			end
		end
		for _, sx in ipairs({ -1, 1 }) do
			O(V(0.5, 0.5, 0.6), V(sx * 0.45, 1.55, -4.0), skin, M.Slate, nil, "head")
			O(V(0.28, 0.24, 0.2), V(sx * 0.48, 1.62, -4.25), C(210, 190, 50), M.Neon, nil, "head")
			O(V(0.06, 0.2, 0.05), V(sx * 0.48, 1.62, -4.36), C(10, 10, 10), SMOOTH, nil, "head")
			O(V(0.22, 0.18, 0.22), V(sx * 0.2, 1.3, -7.25), dark, SMOOTH, nil, "head")
			-- splayed legs
			for _, zz in ipairs({ -2.0, 2.0 }) do
				local g = (sx * (zz < 0 and 1 or -1))
				local t = { g, V(sx * 1.1, 0.9, zz) }
				O(V(1.4, 0.55, 0.75), V(sx * 1.6, 0.65, zz), skin, M.Slate, CFrame.Angles(0, 0, deg(sx * -25)), t)
				O(V(0.9, 0.25, 1.0), V(sx * 2.25, 0.15, zz - 0.2), dark, M.Slate, nil, t)
			end
		end
		-- armoured back and the long tail with a double crest
		for zz = -2.4, 2.6, 0.7 do
			for _, sx in ipairs({ -1, -0.35, 0.35, 1 }) do
				P(V(0.32, 0.22, 0.5), V(sx * 0.6, 1.5, zz), dark, M.Slate)
			end
		end
		m:SetAttribute("TailPivot", V(0, 0.9, 2.6) * s)
		local tpts = { V(0, 0.9, 2.6), V(0, 0.8, 4.4), V(0, 0.7, 6.2), V(0, 0.6, 7.8), V(0, 0.5, 9.2) }
		chain(tpts, 1.9, 0.5, skin, M.Slate, "tail", 1.35)
		for i = 1, #tpts - 1 do
			local mid = (tpts[i] + tpts[i + 1]) / 2
			P(V(0.15, 0.4, 1.2), mid + V(0, 0.55 - i * 0.08, 0), dark, M.Slate, nil, "tail")
		end
	end
	m.WorldPivot = CFrame.new()
	return m
end

local ZOO_PENS = {
	{ kind = "lion", title = "🦁 LIONS", fact = "A lion's roar can be heard 8 km away!", ground = M.Sand, n = 1, extra = "lioness", extraN = 2, speed = 3.5, baby = "lioness", babyN = 2, babyScale = 0.45 },
	{ kind = "elephant", title = "🐘 ELEPHANTS", fact = "Elephants are the largest land animals.", ground = M.Ground, n = 2, speed = 2.5, scale = 0.9, baby = "elephant", babyN = 1, babyScale = 0.48 },
	{ kind = "giraffe", title = "🦒 GIRAFFES", fact = "A giraffe's neck has only 7 bones — like yours!", ground = M.Grass, n = 3, speed = 3, baby = "giraffe", babyN = 1, babyScale = 0.55 },
	{ kind = "zebra", title = "🦓 ZEBRAS", fact = "Every zebra has its own stripe pattern.", ground = M.Grass, n = 4, speed = 5, baby = "zebra", babyN = 2, babyScale = 0.6 },
	{ kind = "penguin", title = "🐧 PENGUINS", fact = "Penguins can't fly, but they swim super fast!", ground = M.Snow, n = 7, speed = 1.6, baby = "penguinChick", babyN = 4, babyScale = 0.65 },
	{ kind = "flamingo", title = "🦩 FLAMINGOS", fact = "Flamingos are pink because of the shrimp they eat.", ground = M.Mud, n = 7, speed = 1.3 },
	{ kind = "panda", title = "🐼 PANDAS", fact = "Pandas eat bamboo for about 12 hours a day!", ground = M.LeafyGrass, n = 2, speed = 1, baby = "panda", babyN = 1, babyScale = 0.5 },
	{ kind = "crocodile", title = "🐊 CROCODILES", fact = "Crocodiles have been around since the dinosaurs.", ground = M.Mud, n = 3, speed = 1.2 },
}

local function acacia(f, p)
	vcyl(f, 9, 1, p + V(0, 4.5, 0), C(110, 85, 60), M.Wood)
	box(f, V(1, 6, 1), CFrame.new(p + V(1.5, 9, 0)) * CFrame.Angles(0, 0, math.rad(-30)), C(110, 85, 60), M.Wood)
	local top = box(f, V(2, 16, 16), CFrame.new(p + V(2.5, 12.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), C(95, 125, 50), M.LeafyGrass, { CanCollide = false })
	top.Shape = Enum.PartType.Cylinder
end

-- Sunny City Zoo: 8 big enclosures around a central path, x -510..-170, z -650..-352 (zone-relative)
local function buildZoo(z, catalog)
	local o = z.origin
	local f = folder("Zoo", z.folder)
	fillRect(z, -510, -650, -170, -352, M.Grass)
	local pathC = C(205, 192, 168)
	-- paths: main north-south path and the plaza in the middle
	box(f, V(16, 0.4, 290), CFrame.new(o + V(-330, 0.05 + LIFT, -500)), pathC, M.Pavement, { CanCollide = false })
	box(f, V(330, 0.4, 56), CFrame.new(o + V(-340, 0.05 + LIFT, -500)), pathC, M.Pavement, { CanCollide = false })
	-- entrance gate
	for _, x in ipairs({ -342, -318 }) do
		box(f, V(4, 18, 4), CFrame.new(o + V(x, 9, -360)), C(120, 90, 60), M.Wood)
		ball(f, 5, o + V(x, 19, -360), C(90, 140, 60), M.LeafyGrass)
	end
	box(f, V(30, 3, 3), CFrame.new(o + V(-330, 16.5, -360)), C(120, 90, 60), M.Wood)
	sign(f, "🦁 SUNNY CITY ZOO 🦒", CFrame.new(o + V(-330, 16.5, -358.3)) * CFrame.Angles(0, math.rad(180), 0), V(28, 4, 0.5), C(40, 90, 40), C(255, 230, 120))
	box(f, V(168, 6, 1), CFrame.new(o + V(-426, 3, -354)), C(110, 85, 60), M.WoodPlanks)
	box(f, V(148, 6, 1), CFrame.new(o + V(-244, 3, -354)), C(110, 85, 60), M.WoodPlanks)
	local keeper = WB.npc(f, "Zookeeper Sam", CFrame.lookAt(o + V(-322, 0, -372), o + V(-322, 0, -340)), { shirt = C(90, 110, 60), pants = C(120, 100, 70) })
	label(keeper.PrimaryPart, "🦓 Welcome to the zoo! Visit all 8 animals!", 6, C(220, 255, 180), 16, 2)

	-- enclosures: 4 west of the path, 4 east; front (glass) side faces the plaza
	local spots = {
		{ -455, -424, -1 }, { -380, -424, -1 }, { -280, -424, -1 }, { -205, -424, -1 },
		{ -455, -576, 1 }, { -380, -576, 1 }, { -280, -576, 1 }, { -205, -576, 1 },
	}
	local HW, HD = 33, 32
	for i, pen in ipairs(ZOO_PENS) do
		local sp = spots[i]
		local ec = o + V(sp[1], 0, sp[2])
		local front = sp[3] -- which way the glass front faces (towards the plaza)
		local frontZ = front * HD
		fillRect(z, sp[1] - HW, sp[2] - HD, sp[1] + HW, sp[2] + HD, pen.ground)
		-- walls: stone base + glass (front), stone base + tall wooden fence (sides/back)
		local function wall(cx, cz, len, alongX, glass)
			local size = alongX and V(len, 1.6, 1.2) or V(1.2, 1.6, len)
			box(f, size, CFrame.new(ec + V(cx, 0.8, cz)), C(150, 140, 125), M.Cobblestone)
			if glass then
				box(f, alongX and V(len, 6.4, 0.3) or V(0.3, 6.4, len), CFrame.new(ec + V(cx, 4.8, cz)), C(200, 230, 240), M.Glass, { Transparency = 0.7 })
				box(f, alongX and V(len, 0.3, 0.6) or V(0.6, 0.3, len), CFrame.new(ec + V(cx, 8.1, cz)), C(60, 60, 60), M.Metal)
			else
				box(f, alongX and V(len, 8, 0.6) or V(0.6, 8, len), CFrame.new(ec + V(cx, 5.6, cz)), C(115, 85, 55), M.WoodPlanks)
			end
		end
		wall(0, frontZ, HW * 2, true, true)
		wall(0, -frontZ, HW * 2, true, false)
		wall(-HW, 0, HD * 2, false, false)
		wall(HW, 0, HD * 2, false, false)
		-- info sign at the glass
		local sgn, st = sign(f, pen.title .. "\n" .. pen.fact, CFrame.lookAt(ec + V(0, 3.2, frontZ + front * 2.2), ec + V(0, 3.2, frontZ + front * 10)), V(12, 4.2, 0.4), C(40, 80, 40), C(255, 255, 230))
		st.Font = Enum.Font.GothamBold
		box(f, V(0.5, 2, 0.5), CFrame.new(ec + V(0, 0.5, frontZ + front * 2.2)), C(80, 60, 40), M.Wood)
		-- habitat props
		if pen.kind == "lion" then
			for k = 1, 4 do
				local r = ball(f, rng:NextNumber(6, 10), ec + V(rng:NextNumber(-20, 20), 0, rng:NextNumber(-20, 0) * front), C(170, 140, 100), M.Sandstone)
				r.Shape = Enum.PartType.Block
				r.Size = V(r.Size.X, r.Size.X * 0.6, r.Size.X * 0.8)
			end
			acacia(f, ec + V(18, 0, 12 * front))
		elseif pen.kind == "elephant" then
			local pool = box(f, V(22, 0.5, 14), CFrame.new(ec + V(-12, 0.2 + LIFT, 14 * front)), C(80, 110, 90), M.Glass, { Transparency = 0.2, CanCollide = false })
			acacia(f, ec + V(20, 0, 16 * front))
		elseif pen.kind == "giraffe" then
			acacia(f, ec + V(-16, 0, 14 * front))
			acacia(f, ec + V(18, 0, -8 * front))
			box(f, V(1, 16, 1), CFrame.new(ec + V(0, 8, 22 * front)), C(110, 85, 60), M.Wood)
			box(f, V(5, 3, 5), CFrame.new(ec + V(0, 16, 22 * front)), C(160, 180, 80), M.Grass) -- hay feeder
		elseif pen.kind == "zebra" then
			for k = 1, 10 do
				ball(f, rng:NextNumber(1.5, 3), ec + V(rng:NextNumber(-28, 28), 0.3, rng:NextNumber(-28, 28)), C(150, 170, 80), M.Grass, { CanCollide = false })
			end
			acacia(f, ec + V(22, 0, 18 * front))
		elseif pen.kind == "penguin" then
			box(f, V(30, 0.6, 18), CFrame.new(ec + V(8, 0.15 + LIFT, -6 * front)), C(60, 150, 200), M.Glass, { Transparency = 0.25, CanCollide = false })
			for k = 1, 5 do
				box(f, V(rng:NextNumber(6, 12), rng:NextNumber(2, 6), rng:NextNumber(6, 10)), CFrame.new(ec + V(rng:NextNumber(-25, -8), 1.5, rng:NextNumber(-20, 20))) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), C(235, 245, 255), M.Ice)
			end
		elseif pen.kind == "flamingo" then
			box(f, V(36, 0.4, 26), CFrame.new(ec + V(0, 0.15 + LIFT, 0)), C(90, 140, 130), M.Glass, { Transparency = 0.2, CanCollide = false })
			for k = 1, 8 do
				vcyl(f, rng:NextNumber(3, 6), 0.3, ec + V(rng:NextNumber(-28, 28), 2, rng:NextNumber(18, 28) * -front), C(120, 150, 70), M.Grass)
			end
		elseif pen.kind == "panda" then
			for k = 1, 9 do
				local bp = ec + V(rng:NextNumber(-28, 28), 0, rng:NextNumber(-28, 28))
				for j = 1, 4 do
					vcyl(f, rng:NextNumber(10, 16), 0.5, bp + V(j * 0.7, 6, (j % 2) * 0.6), C(110, 160, 60), M.Wood)
				end
			end
			box(f, V(10, 4, 8), CFrame.new(ec + V(14, 2, 14 * -front)), C(110, 85, 60), M.WoodPlanks)
		elseif pen.kind == "crocodile" then
			box(f, V(44, 0.4, 30), CFrame.new(ec + V(0, 0.15 + LIFT, 2 * front)), C(70, 90, 60), M.Glass, { Transparency = 0.15, CanCollide = false })
			for k = 1, 3 do
				local lg = box(f, V(1.6, 1.6, 10), CFrame.new(ec + V(rng:NextNumber(-20, 20), 0.6, rng:NextNumber(-22, 22))) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), C(90, 70, 50), M.Wood)
			end
		end
		-- the animals (the client makes them walk around)
		local penF = folder("AnimalPen", f)
		penF:SetAttribute("Center", ec + V(0, LIFT, 0))
		penF:SetAttribute("HX", HW - 6)
		penF:SetAttribute("HZ", HD - 6)
		penF:SetAttribute("Speed", pen.speed)
		local function addAnimal(kind, sc)
			local a = WB.animal(kind, sc or pen.scale or 1)
			a:PivotTo(CFrame.new(ec + V(rng:NextNumber(-HW + 8, HW - 8), LIFT, rng:NextNumber(-HD + 8, HD - 8))) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
			a.Parent = penF
		end
		for _ = 1, pen.n do
			addAnimal(pen.kind)
		end
		for _ = 1, pen.extraN or 0 do
			addAnimal(pen.extra)
		end
		for _ = 1, pen.babyN or 0 do
			addAnimal(pen.baby, pen.babyScale) -- babies 🍼
		end
		task.wait()
	end
	-- plaza: trees, benches, zoo café
	for x = -490, -190, 50 do
		tree(f, o + V(x, 0, -478), C(80, 130, 55), 11)
		tree(f, o + V(x + 25, 0, -522), C(80, 130, 55), 11)
	end
	for x = -470, -200, 60 do
		box(f, V(6, 1, 2), CFrame.new(o + V(x, 1.4, -490)), C(130, 90, 55), M.Wood)
		box(f, V(6, 1.6, 0.4), CFrame.new(o + V(x, 2.6, -489)), C(130, 90, 55), M.Wood)
	end
	snackStand(f, o + V(-290, 0, -520), o + V(-290, 0, -500), "zoo")
	for k = 1, 6 do
		addPerson({ zone = z.id, path = { o + V(-330, 0, -372), o + V(-330, 0, -500), o + V(-480 + k * 10, 0, -500), o + V(-330, 0, -500), o + V(-200 - k * 8, 0, -500), o + V(-330, 0, -500) }, minY = o.Y - 20 })
	end
	for k = 1, 4 do
		local fp = o + V(-455 + (k - 1) * 75 + (k > 2 and 25 or 0), 0.4, -461)
		addPerson({ zone = z.id, cf = CFrame.lookAt(fp, fp + V(0, 0, 10)), wave = k == 2 })
	end
end

local function buildHome(z, catalog)
	baseZone(z, M.Sand)
	local o = z.origin
	local f = z.folder

	local spawn = Instance.new("SpawnLocation")
	spawn.Size = V(12, 1, 12)
	spawn.CFrame = CFrame.new(o + V(0, 0.5, 132))
	spawn.Anchored = true
	spawn.Color = C(200, 200, 205)
	spawn.Material = M.Concrete
	spawn.Duration = 0
	spawn.Neutral = true
	spawn.Parent = f

	-- BARBER SHOP (west side, front faces the avenue / +X)
	local barberCf = CFrame.new(o + V(-50, 0, 40)) * CFrame.Angles(0, math.rad(-90), 0)
	shop(f, barberCf, 40, 28, 14, C(150, 70, 55), "✂ FRESH CUTS BARBER", C(255, 220, 230))
	vcyl(f, 6, 1.2, (barberCf * CFrame.new(8, 3, -15)).Position, C(240, 240, 240), SMOOTH)
	box(f, V(1.3, 0.5, 1.3), barberCf * CFrame.new(8, 2, -15), C(220, 30, 30), M.Neon)
	box(f, V(1.3, 0.5, 1.3), barberCf * CFrame.new(8, 4, -15), C(30, 60, 220), M.Neon)
	local customerNames = { "Customer Sam", "Customer Mia", "Customer Jay" }
	local shirtColors = { C(240, 180, 40), C(120, 200, 120), C(200, 120, 220) }
	for i, x in ipairs({ -12, 0, 12 }) do
		box(f, V(7, 7, 0.3), barberCf * CFrame.new(x, 7, 13.2), C(210, 230, 240), M.Glass, { Reflectance = 0.6 })
		box(f, V(3, 1, 3), barberCf * CFrame.new(x, 1.5, 9), C(30, 30, 30), M.Fabric)
		box(f, V(3, 3, 0.6), barberCf * CFrame.new(x, 3.5, 10.4), C(30, 30, 30), SMOOTH)
		if i <= 2 then
			local npc = WB.npc(f, customerNames[i], barberCf * CFrame.new(x, 1, 7) * CFrame.Angles(0, math.rad(180), 0), { shirt = shirtColors[i] })
			local id = "c" .. i
			WB.customers[id] = npc
			prompt(npc.PrimaryPart, "Cut Hair (Job) ✂", "Earn money", "haircutJob", id)
			WB.applyHair(npc, WB.HAIRSTYLES[rng:NextInteger(1, 6)], C(70, 45, 30))
		else
			local chair = box(f, V(3, 1, 3), barberCf * CFrame.new(x, 2.1, 9), C(160, 35, 35), SMOOTH)
			label(chair, "💈 Get YOUR haircut", 5, C(255, 220, 230), 12, 2.5)
			prompt(chair, "Get a Haircut 💈", "Style your hair", "getHaircut")
		end
	end
	WB.npc(f, "Barber Boss Tony", barberCf * CFrame.new(-16, 1, -4), { shirt = C(30, 30, 30) })

	-- TECH STORE
	local techCf = CFrame.new(o + V(-50, 0, -60)) * CFrame.Angles(0, math.rad(-90), 0)
	shop(f, techCf, 34, 26, 14, C(70, 75, 85), "🎮 TECH WORLD", C(120, 200, 255))
	local table1 = box(f, V(8, 3, 4), techCf * CFrame.new(0, 2.5, 4), C(240, 240, 240), M.Marble)
	box(f, V(1.4, 3.2, 3), techCf * CFrame.new(-1, 5.6, 4), C(245, 245, 250))
	box(f, V(0.4, 3.4, 3.2), techCf * CFrame.new(-1, 5.6, 4), C(20, 20, 25))
	box(f, V(10, 6, 0.4), techCf * CFrame.new(0, 8, 12.4), C(20, 20, 30), M.Neon)
	label(table1, "GameStation 5 — $" .. catalog.GS_PRICE, 6, C(120, 200, 255), 14, 2.5)
	prompt(table1, "Buy GameStation 5", "$" .. catalog.GS_PRICE, "buyGS")

	-- PET SHOP
	local petCf = CFrame.new(o + V(-50, 0, -150)) * CFrame.Angles(0, math.rad(-90), 0)
	shop(f, petCf, 46, 30, 14, C(190, 140, 90), "🐶 PAWS PET SHOP", C(255, 240, 200))
	for i, pet in ipairs(catalog.PETS) do
		local x = (i - 3) * 8.5
		local ped = box(f, V(5, 2, 5), petCf * CFrame.new(x, 2, 8), C(255, 255, 255), M.Marble)
		local pm = WB.buildPet(pet)
		pm:PivotTo(petCf * CFrame.new(x, pet.float and 4.5 or 3, 8))
		pm.Parent = f
		label(ped, pet.name .. "\n$" .. catalog.fmt(pet.price), 6, C(255, 230, 150), 8, 2.5)
		prompt(ped, "Buy " .. pet.name .. " 🐾", "$" .. catalog.fmt(pet.price), "buyPet", pet.id, 0.5)
	end

	-- CLOTHES SHOP
	local clothCf = CFrame.new(o + V(-50, 0, -240)) * CFrame.Angles(0, math.rad(-90), 0)
	shop(f, clothCf, 46, 30, 14, C(110, 100, 120), "👕 DRIP FASHION", C(255, 220, 255))
	local k = 0
	for _, outfit in ipairs(catalog.OUTFITS) do
		if outfit.shirt and k < 6 then
			k += 1
			local x = -18 + (k - 1) * 7.2
			box(f, V(4, 1, 4), clothCf * CFrame.new(x, 1.5, 9), C(240, 240, 240), M.Marble)
			WB.npc(f, outfit.name .. " $" .. catalog.fmt(outfit.price), clothCf * CFrame.new(x, 2, 9), { shirt = outfit.shirt, pants = outfit.pants, skin = C(230, 230, 230) })
		end
	end
	local counter = box(f, V(8, 3, 3), clothCf * CFrame.new(14, 2.5, -4), C(240, 235, 230), M.Marble)
	label(counter, "🛍 Browse clothes & bling", 4, C(255, 200, 255), 12, 2.5)
	prompt(counter, "Browse Clothes 👕", "Drip Fashion", "openCloset")

	-- SUPERCAR DEALERSHIP (east side, front faces the avenue)
	local dealerCf = CFrame.new(o + V(70, 0, 50)) * CFrame.Angles(0, math.rad(90), 0)
	local dw, dd = 70, 40
	box(f, V(dw, 1, dd), dealerCf * CFrame.new(0, 0.5, 0), C(240, 240, 245), M.Marble)
	box(f, V(dw, 18, 1), dealerCf * CFrame.new(0, 9, dd / 2), C(40, 40, 45), M.Metal)
	box(f, V(dw + 2, 1, dd + 2), dealerCf * CFrame.new(0, 18.5, 0), C(40, 40, 45), M.Metal)
	for _, x in ipairs({ -dw / 2, dw / 2 }) do
		box(f, V(1.5, 18, 1.5), dealerCf * CFrame.new(x, 9, -dd / 2), C(40, 40, 45), M.Metal)
		box(f, V(1, 18, dd), dealerCf * CFrame.new(x, 9, 0), C(150, 180, 200), M.Glass, { Transparency = 0.55 })
	end
	sign(f, "SUPERCAR DEALER", dealerCf * CFrame.new(0, 21, -dd / 2), V(44, 4, 1), C(20, 20, 20), C(255, 200, 0))
	for i, car in ipairs(catalog.CARS) do
		local x = (i - 2) * 22
		vcyl(f, 1, 16, (dealerCf * CFrame.new(x, 1.5, 2)).Position, C(60, 60, 70), M.Metal)
		local model = WB.buildCar(car, dealerCf * CFrame.new(x, 2, 2) * CFrame.Angles(0, math.rad(200), 0), true)
		model.Parent = f
		label(model.PrimaryPart, car.name .. "\n$" .. catalog.fmt(car.price), 6, C(255, 220, 80), 14, 4)
		prompt(model.PrimaryPart, "Buy " .. car.name, "$" .. catalog.fmt(car.price), "buyCar", car.id, 0.5)
	end

	-- PRIVATE JET SALES (next to the airport)
	local jetCf = CFrame.new(o + V(-215, 0, 160)) * CFrame.Angles(0, math.rad(90), 0)
	box(f, V(50, 1, 50), jetCf * CFrame.new(0, 0.5, 0), C(90, 90, 95), M.Concrete)
	local jet = WB.buildJet(jetCf * CFrame.new(0, 1, 0), true)
	jet.Parent = f
	sign(f, "LUXURY JET SALES", CFrame.new(o + V(-215, 10, 132)), V(28, 4, 1), C(20, 20, 20), C(212, 175, 55))
	local jetKiosk = box(f, V(6, 4, 2), CFrame.new(o + V(-215, 2, 135)), C(212, 175, 55), M.Metal)
	label(jetKiosk, "Private Jet — $" .. catalog.fmt(catalog.JET.price) .. "\nFly anywhere for FREE!", 5, C(255, 230, 140), 16, 4)
	prompt(jetKiosk, "Buy Private Jet 🛩", "$" .. catalog.fmt(catalog.JET.price), "buyJet", nil, 0.5)

	-- ROCKET LAUNCH PAD
	local padPos = o + V(-220, 0, -170)
	vcyl(f, 2, 60, padPos + V(0, 1, 0), C(110, 110, 115), M.Concrete)
	rocket(f, padPos + V(0, 2, 0), 1)
	box(f, V(4, 70, 4), CFrame.new(padPos + V(14, 35, 0)), C(170, 60, 40), M.Metal)
	local rocketKiosk = box(f, V(8, 5, 3), CFrame.new(padPos + V(0, 2.5, 34)), C(40, 40, 60), M.Metal)
	label(rocketKiosk, "🚀 SPACE CENTER\nTrip to the Moon $" .. catalog.fmt(catalog.MOON_PRICE), 6, C(180, 200, 255), 16, 4)
	prompt(rocketKiosk, "Fly to the Moon 🚀", "$" .. catalog.fmt(catalog.MOON_PRICE), "openTravel", "rocket")
	local buyShipK = box(f, V(6, 4, 2), CFrame.new(padPos + V(16, 2, 34)), C(120, 60, 200), M.Metal)
	label(buyShipK, "Personal Spaceship $" .. catalog.fmt(catalog.SHIP_PRICE) .. "\nFree Moon trips forever!", 5, C(220, 180, 255), 16, 4)
	prompt(buyShipK, "Buy Spaceship 🛸", "$" .. catalog.fmt(catalog.SHIP_PRICE), "buyShip", nil, 0.5)
	shipKiosk(f, padPos + V(-16, 0, 34))
	WB.rocketPad = rocketKiosk.Position

	-- HOUSE PLOTS (suburban neighbourhood on the east side)
	road(f, o + V(130, 0, -12), o + V(130, 0, -340), 24)
	local plotSpots = {
		V(80, 0, -110), V(80, 0, -220), V(80, 0, -310),
		V(180, 0, -110), V(180, 0, -220), V(180, 0, -310),
	}
	for i, p in ipairs(plotSpots) do
		local facing = p.X < 130 and math.rad(-90) or math.rad(90)
		local cf = CFrame.new(o + p) * CFrame.Angles(0, facing, 0)
		box(f, V(70, 0.2, 70), cf * CFrame.new(0, LIFT - 0.05, 0), C(90, 125, 65), M.Grass, { CanCollide = false })
		local post = box(f, V(6, 4, 0.5), cf * CFrame.new(0, 3, -30), C(255, 255, 255))
		local txt = label(post, "🏠 FOR SALE — $" .. catalog.fmt(catalog.HOUSE_PRICE), 4, C(120, 255, 140), 14, 2.5)
		local pp = prompt(post, "Buy House 🏠", "$" .. catalog.fmt(catalog.HOUSE_PRICE), "buyHouse", i, 0.5)
		WB.plots[i] = { cf = cf, label = txt, prompt = pp, owner = nil, model = nil }
		tree(f, (cf * CFrame.new(-28, 0, -28)).Position, nil, 14)
		tree(f, (cf * CFrame.new(28, 0, -28)).Position, nil, 13)
	end

	-- CHIRP digital billboard
	local board = box(f, V(36, 20, 1), CFrame.new(o + V(40, 18, -40)) * CFrame.Angles(0, math.rad(-90), 0), C(15, 20, 35), M.Metal)
	vcyl(f, 8, 1.5, o + V(40, 4, -40), C(80, 80, 85), M.Metal)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 20
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.TextYAlignment = Enum.TextYAlignment.Top
	t.Text = "🐦 CHIRP — latest posts will appear here!"
	t.Parent = sg
	sg.Parent = board
	WB.chirpBoard = t

	-- LEADERBOARDS (big screens at the airport, facing the city)
	WB.leaderBoards = {}
	for i, key in ipairs({ "cash", "followers", "race" }) do
		local x = 40 + (i - 1) * 30
		local scr = box(f, V(26, 18, 1), CFrame.new(o + V(x, 13, 142)), C(12, 14, 24), M.Metal)
		box(f, V(27, 19, 0.8), CFrame.new(o + V(x, 13, 142.2)), C(212, 175, 55), M.Metal)
		vcyl(f, 4, 1.4, o + V(x - 9, 2, 142), C(60, 60, 65), M.Metal)
		vcyl(f, 4, 1.4, o + V(x + 9, 2, 142), C(60, 60, 65), M.Metal)
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Front
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 22
		sg.LightInfluence = 0
		local t = Instance.new("TextLabel")
		t.Size = UDim2.new(1, -30, 1, -20)
		t.Position = UDim2.fromOffset(15, 10)
		t.BackgroundTransparency = 1
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextYAlignment = Enum.TextYAlignment.Top
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.Text = "Loading leaderboard..."
		t.Parent = sg
		sg.Parent = scr
		WB.leaderBoards[key] = t
	end

	-- STREET RACE: start/finish arch on the main road + checkpoints around the city
	local archX = -50
	for _, zz in ipairs({ 95, 125 }) do
		box(f, V(2.5, 18, 2.5), CFrame.new(o + V(archX, 9, zz)), C(30, 30, 30), M.Metal)
	end
	local banner = box(f, V(2, 4, 32.5), CFrame.new(o + V(archX, 19, 110)), C(20, 20, 20), M.Metal)
	for k = 0, 7 do
		box(f, V(2.1, 1, 2), CFrame.new(o + V(archX, 17.5 + (k % 2), 96 + k * 4)), (k % 2 == 0) and C(255, 255, 255) or C(10, 10, 10), SMOOTH)
	end
	local sgb = Instance.new("SurfaceGui")
	sgb.Face = Enum.NormalId.Right
	sgb.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sgb.PixelsPerStud = 20
	sgb.LightInfluence = 0
	local bt = Instance.new("TextLabel")
	bt.Size = UDim2.fromScale(1, 1)
	bt.BackgroundTransparency = 1
	bt.Font = Enum.Font.FredokaOne
	bt.TextScaled = true
	bt.TextColor3 = C(255, 210, 60)
	bt.Text = "🏁 SUNNY CITY STREET RACE 🏁"
	bt.Parent = sgb
	sgb.Parent = banner
	local sgb2 = sgb:Clone()
	sgb2.Face = Enum.NormalId.Left
	sgb2.Parent = banner
	local raceKiosk = box(f, V(6, 4, 3), CFrame.new(o + V(-30, 2, 130)), C(230, 60, 40), M.Metal)
	box(f, V(5, 1, 0.3), CFrame.new(o + V(-30, 4.8, 128.4)), C(255, 255, 255), M.Neon)
	label(raceKiosk, "🏁 STREET RACE\nWin cash + get on the leaderboard!", 6, C(255, 200, 120), 16, 3.5)
	prompt(raceKiosk, "Start Race 🏁", "Street Race", "startRace", nil, 0.3)
	local cp = {
		{ -220, 110 }, { -330, 110 }, { -330, 0 }, { -330, -110 }, { -330, -220 }, { -330, -330 },
		{ -220, -330 }, { -110, -330 }, { 0, -330 }, { 0, -220 }, { 0, -110 }, { 0, 0 }, { 0, 110 }, { archX, 110 },
	}
	WB.race = {
		start = CFrame.lookAt(o + V(-30, LIFT + 0.1, 104), o + V(-31, LIFT + 0.1, 104)),
		checkpoints = {},
		minTime = 9,
	}
	for _, c in ipairs(cp) do
		table.insert(WB.race.checkpoints, o + V(c[1], 3, c[2]))
	end

	-- tourists around the airport plaza
	addPerson({ zone = z.id, path = { o + V(-90, 0, 144), o + V(20, 0, 144) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, path = { o + V(15, 0, 144), o + V(-80, 0, 144) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(62, 0, 133), o + V(62, 0, 160)) })
	addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(66, 0, 132), o + V(66, 0, 160)) })
	addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(-6, 0, 146), o + V(0, 0, 150)), wave = true })

	-- SKY SPIRE landmark north of downtown
	megaTower(f, o + V(0, 0, -470))
	sign(f, "SKY SPIRE", CFrame.new(o + V(0, 6, -420)), V(26, 4, 1), C(20, 20, 20), C(212, 175, 55))

	-- MARINA: beach, sea and yachts on the east side
	for zz = -330, 110, 40 do
		palm(f, o + V(372, 0, zz))
	end
	for i, zz in ipairs({ -260, -150, -40, 70 }) do
		yacht(f, CFrame.new(o + V(470 + (i % 2) * 40, 0, zz)) * CFrame.Angles(0, math.rad(i % 2 == 0 and 0 or 180), 0), 44 + i * 4)
	end
	box(f, V(60, 1, 10), CFrame.new(o + V(445, 0.6, -95)), C(150, 115, 80), M.WoodPlanks)

	cityGrid(z, {
		style = "luxury",
		trafficLines = 8,
		reserved = {
			R(-72, 12, -28, 68), R(-72, -84, -28, -36), R(-74, -180, -26, -120), R(-74, -270, -26, -210),
			R(42, 8, 98, 92), R(28, -64, 52, -16), R(38, -352, 222, -68, M.Grass), R(-262, -212, -178, -122),
			R(-60, -560, 60, -370), R(356, -900, 900, 124, M.Sand), R(-515, -655, -165, -349),
		},
		water = { { 420, -1450, 1450, 1450, { "x1" } } },
	})
	surf(z, 420, -860, 120, 1)
	boatDock(z, V(420, 0, -420), V(1, 0, 0))
	seaTraffic(z, {
		{ "cruise", V(1150, 0, -1250), V(1150, 0, 1250), 5 },
		{ "cargo", V(1380, 0, 1300), V(1380, 0, -1300), 6 },
		{ "sail", V(700, 0, -650), V(820, 0, 150), 4 },
		{ "sail", V(660, 0, 450), V(950, 0, 950), 5, { sail = C(250, 230, 120) } },
	})
	local ok, err = pcall(buildZoo, z, catalog)
	if not ok then
		warn("[WorldBuilder] zoo failed: " .. tostring(err))
	else
		print("[WorldBuilder] 🦁 Sunny City Zoo built (south-west of the city)")
	end
	-- signpost at the arrival area pointing to the sights
	local sp = z.origin + V(-16, 0, 126)
	box(z.folder, V(0.8, 14, 0.8), CFrame.new(sp + V(0, 7, 0)), C(60, 60, 65), M.Metal)
	for i, t in ipairs({ { "🦁 ZOO  ↙", C(60, 120, 50) }, { "🗼 SKY SPIRE  ↓", C(40, 90, 160) }, { "🏁 STREET RACE  ←", C(180, 40, 40) }, { "📍 Press P for all places", C(30, 30, 40) } }) do
		local cf = CFrame.lookAt(sp + V(0, 13.2 - i * 2.3, 0.6), sp + V(0, 13.2 - i * 2.3, 10))
		sign(z.folder, t[1], cf, V(11, 2, 0.3), t[2], C(255, 255, 255))
	end
	snackStand(z.folder, z.origin + V(-185, 0, 142), z.origin + V(-185, 0, 120), "home")
end

------------------------------------------------------------------
-- STADIUM (used by Barcelona and Madrid): pitch, bowl, roof, crowd and a live match
------------------------------------------------------------------
local MATCHES = {}
-- plain clothes for the fans not in team shirts (no bright random colours: a real crowd looks calm from afar)
local CROWD_PLAIN = { C(240, 240, 240), C(35, 35, 40), C(70, 75, 90), C(130, 135, 145), C(60, 80, 120), C(200, 200, 205) }
local function stadium(z, c, opts)
	local f = folder(opts.name, z.folder)
	local PW, PL = 90, 140
	local white = Color3.new(1, 1, 1)
	local mf = folder("Match", f)
	-- mowing pattern in two directions (a checkerboard of light and dark grass, like a real pitch)
	local cols = 6
	local cw = (PW + 16) / cols
	for i = 0, 19 do
		for j = 0, cols - 1 do
			local col = (i + j) % 2 == 0 and C(80, 152, 60) or C(58, 126, 47)
			box(f, V(cw, 0.4, PL / 20), CFrame.new(c + V(-(PW + 16) / 2 + cw / 2 + j * cw, 0.2, -PL / 2 + PL / 40 + i * PL / 20)), col, M.Grass)
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(5, 0.42, PL + 30), CFrame.new(c + V(sx * 50.5, 0.21, 0)), C(130, 70, 62), M.Concrete) -- touchline track
	end
	box(f, V(PW + 16, 0.4, 16), CFrame.new(c + V(0, 0.2, -PL / 2 - 8)), C(58, 130, 52), M.Grass)
	box(f, V(PW + 16, 0.4, 16), CFrame.new(c + V(0, 0.2, PL / 2 + 8)), C(58, 130, 52), M.Grass)
	local function line(size, pos)
		box(f, size, CFrame.new(c + pos), white, SMOOTH, { CanCollide = false })
	end
	line(V(PW, 0.45, 0.6), V(0, 0.2, 0))
	line(V(0.6, 0.45, PL), V(-PW / 2, 0.2, 0))
	line(V(0.6, 0.45, PL), V(PW / 2, 0.2, 0))
	line(V(PW, 0.45, 0.6), V(0, 0.2, -PL / 2))
	line(V(PW, 0.45, 0.6), V(0, 0.2, PL / 2))
	for i = 0, 23 do
		local a = math.rad(i * 15)
		box(f, V(0.6, 0.45, 4.2), CFrame.new(c + V(math.cos(a) * 16, 0.2, math.sin(a) * 16)) * CFrame.Angles(0, -a, 0), white, SMOOTH, { CanCollide = false })
	end
	for _, s in ipairs({ -1, 1 }) do
		line(V(44, 0.45, 0.6), V(0, 0.2, s * (PL / 2 - 22)))
		line(V(0.6, 0.45, 22), V(-22, 0.2, s * (PL / 2 - 11)))
		line(V(0.6, 0.45, 22), V(22, 0.2, s * (PL / 2 - 11)))
		local gz = s * (PL / 2 + 1)
		box(f, V(0.8, 8, 0.8), CFrame.new(c + V(-12, 4, gz)), white, M.Metal)
		box(f, V(0.8, 8, 0.8), CFrame.new(c + V(12, 4, gz)), white, M.Metal)
		box(f, V(24.8, 0.8, 0.8), CFrame.new(c + V(0, 8, gz)), white, M.Metal)
		box(f, V(24, 8, 0.2), CFrame.new(c + V(0, 4, gz + s * 5)), white, M.Fabric, { Transparency = 0.6 })
		box(f, V(24, 0.2, 5), CFrame.new(c + V(0, 8, gz + s * 2.5)), white, M.Fabric, { Transparency = 0.6, CanCollide = false })
		for _, nx in ipairs({ -12, 12 }) do
			box(f, V(0.2, 8, 5), CFrame.new(c + V(nx, 4, gz + s * 2.5)), white, M.Fabric, { Transparency = 0.6 })
		end
	end
	-- STADIUM BOWL: rounded-rectangle stands, 3 tiers, stepped seat rows
	local hx, hz, r0 = 52, 78, 22
	local ROWS, RD = 21, 2.2
	local gap = 9 -- half width of the south entrance tunnel
	local sl, el = 2 * (hz - r0), 2 * (hx - r0)
	local function rowH(k)
		return 1.4 + k * 1.15 + (k >= 8 and 3 or 0) + (k >= 15 and 3 or 0)
	end
	local function seatCol(k)
		local base = opts.seats[(k < 8) and 1 or (k < 15) and 2 or 3]
		if k % 2 == 1 then
			base = base:Lerp(C(0, 0, 0), 0.2)
		end
		return base
	end
	-- runs a function over the rounded-rectangle ring at distance d from the pitch box
	-- piece(size(len, thick), cframe) where local X runs along the ring
	local function ring(d, thick, fn, southGap)
		for _, sx in ipairs({ -1, 1 }) do
			fn(sl, CFrame.new(c + V(sx * (hx + d), 0, 0)) * CFrame.Angles(0, math.rad(90), 0))
		end
		fn(el, CFrame.new(c + V(0, 0, -(hz + d))))
		local half = el / 2 - (southGap or 0)
		if southGap then
			for _, sx in ipairs({ -1, 1 }) do
				fn(half, CFrame.new(c + V(sx * (southGap + half / 2), 0, hz + d)))
			end
		else
			fn(el, CFrame.new(c + V(0, 0, hz + d)))
		end
		local R = r0 + d
		for _, cxs in ipairs({ -1, 1 }) do
			for _, czs in ipairs({ -1, 1 }) do
				for j = 0, 5 do
					local an = math.rad(j * 15 + 7.5)
					local radial = V(cxs * math.sin(an), 0, czs * math.cos(an))
					local pos = c + V(cxs * (hx - r0), 0, czs * (hz - r0)) + radial * R
					fn((R + thick) * math.rad(15) + 0.4, CFrame.lookAt(pos, pos + radial))
				end
			end
		end
	end
	-- stairway aisles cut through the rows every ~24 studs (grey concrete steps, no fans)
	local AISLE = 24
	local function isAisle(len, x)
		return len > 30 and math.abs(((x + len / 2) % AISLE) - AISLE / 2) < 1.4
	end
	for k = 0, ROWS - 1 do
		local h = rowH(k)
		local col = seatCol(k)
		ring(k * RD + RD / 2, RD / 2, function(len, cf)
			box(f, V(len, h, RD), cf * CFrame.new(0, h / 2, 0), col, SMOOTH)
			if len > 30 then
				for x = -len / 2 + AISLE / 2, len / 2, AISLE do
					box(f, V(2.6, h + 0.06, RD + 0.04), cf * CFrame.new(x, h / 2 + 0.03, 0), C(150, 150, 152), M.Concrete)
				end
			end
		end, gap)
	end
	-- tier fronts (white balcony edge) + pitch-side LED boards
	local ADS = { "DREAMLIFE ⚽ PLAY FAIR", "WORLD HOPPER AIRWAYS ✈", "SUNNY COLA 🥤", opts.sign, "GOLDEN BOOTS 👟", "RESPECT • ⚽ • FRIENDSHIP" }
	local adN = 0
	for _, k in ipairs({ 8, 15 }) do
		local h = rowH(k)
		ring(k * RD - 0.2, 0.2, function(len, cf)
			local band = box(f, V(len, 2.2, 0.6), cf * CFrame.new(0, h - 1.4, 0), C(14, 24, 60), M.SmoothPlastic)
			box(f, V(len, 0.3, 0.7), cf * CFrame.new(0, h - 0.15, 0), C(235, 235, 235), M.Metal)
			if len > 14 then
				adN += 1
				for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
					local sg = Instance.new("SurfaceGui")
					sg.Face = face
					sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
					sg.PixelsPerStud = 14
					local t = Instance.new("TextLabel")
					t.Size = UDim2.fromScale(1, 1)
					t.BackgroundTransparency = 1
					t.Text = string.rep(ADS[(adN % #ADS) + 1] .. "     ", math.max(1, math.floor(len / 40)))
					t.TextScaled = true
					t.Font = Enum.Font.GothamBold
					t.TextColor3 = C(240, 240, 250)
					t.Parent = sg
					sg.Parent = band
				end
			end
		end, gap)
	end
	ring(-1, 0.3, function(len, cf)
		box(f, V(len, 2.4, 0.5), cf * CFrame.new(0, 1.6, 0), opts.led, M.Neon)
	end, gap)
	-- facade: concrete wall with glass bands and white fins
	local FD, FH = ROWS * RD + 1.5, 44
	ring(FD, 1, function(len, cf)
		if opts.ribbons then
			-- modern skin of stainless-steel ribbons with a 360° LED band
			box(f, V(len, FH, 1), cf * CFrame.new(0, FH / 2, 0), C(70, 72, 78), M.Metal)
			for y = 3, FH - 4, 3.4 do
				box(f, V(len + 0.3, 1.7, 0.6), cf * CFrame.new(0, y, 0.75), C(215, 218, 222), M.Metal, { Reflectance = 0.35 })
			end
			box(f, V(len + 0.4, 4, 0.5), cf * CFrame.new(0, FH - 7, 1.15), opts.led, M.Neon)
		else
			box(f, V(len, FH, 1), cf * CFrame.new(0, FH / 2, 0), opts.facade, M.Concrete)
			box(f, V(len, 5, 1.2), cf * CFrame.new(0, 14, 0.2), C(60, 80, 100), M.Glass, { Reflectance = 0.25 })
			box(f, V(len, 5, 1.2), cf * CFrame.new(0, 30, 0.2), C(60, 80, 100), M.Glass, { Reflectance = 0.25 })
		end
		box(f, V(len, 1, 1.6), cf * CFrame.new(0, FH - 0.5, 0), C(240, 240, 240), M.Metal)
	end, gap)
	for _, sx in ipairs({ -1, 1 }) do
		for zz = -hz + r0, hz - r0, 14 do
			box(f, V(1.6, FH, 1.2), CFrame.new(c + V(sx * (hx + FD + 0.8), FH / 2, zz)), opts.ribbons and C(200, 203, 208) or C(245, 245, 245), opts.ribbons and M.Metal or M.Concrete)
		end
	end
	-- entrance lintel over the south tunnel
	box(f, V(gap * 2 + 1, FH - 13, 2), CFrame.new(c + V(0, 13 + (FH - 13) / 2, hz + FD)), C(214, 210, 200), M.Concrete)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(1.5, 13, 3), CFrame.new(c + V(sx * (gap + 0.5), 6.5, hz + FD)), C(240, 240, 240), M.Metal)
	end
	sign(f, opts.sign, CFrame.new(c + V(0, 24, hz + FD + 1.6)) * CFrame.Angles(0, math.rad(180), 0), V(70, 7, 1), opts.signBg, opts.signFg)
	-- roof canopy over the upper tier with a light strip on its inner edge
	local roofIn = 24
	ring((roofIn + FD) / 2, (FD - roofIn) / 2, function(len, cf)
		box(f, V(len, 1.2, FD - roofIn + 1), cf * CFrame.new(0, FH + 0.6, 0), opts.roof, M.Metal)
		box(f, V(len, 0.3, FD - roofIn + 1), cf * CFrame.new(0, FH - 0.1, 0), C(70, 74, 82), M.Metal) -- dark underside
		for x = -len / 2 + 4, len / 2 - 2, 9 do
			box(f, V(0.7, 2.6, FD - roofIn), cf * CFrame.new(x, FH - 1.4, 0), C(55, 58, 66), M.Metal, { CastShadow = false }) -- trusses
		end
	end)
	ring(roofIn, 0.3, function(len, cf)
		box(f, V(len, 0.8, 0.8), cf * CFrame.new(0, FH - 0.2, 0), C(255, 255, 235), M.Neon)
		-- a row of bright floodlights along the roof edge (they sparkle in the sun like a real stadium)
		local nL = math.max(1, math.floor(len / 5))
		for i = 0, nL - 1 do
			box(f, V(1.6, 1.2, 1.6), cf * CFrame.new(-len / 2 + (i + 0.5) * len / nL, FH - 1.2, 0.6), C(255, 255, 250), M.Neon, { CanCollide = false, CastShadow = false })
		end
	end)
	for _, sx in ipairs({ -1, 1 }) do
		for _, zz in ipairs({ -40, 0, 40 }) do
			local lp = box(f, V(2, 1, 2), CFrame.new(c + V(sx * (hx + roofIn), FH - 1, zz)), C(255, 255, 235), M.Neon)
			local sl2 = Instance.new("SpotLight")
			sl2.Range = 110
			sl2.Angle = 80
			sl2.Brightness = 2
			sl2.Face = Enum.NormalId.Bottom
			sl2.Parent = lp
		end
	end
	-- giant screens at both ends
	for _, sz in ipairs({ -1, 1 }) do
		local scr, txt = sign(mf, opts.teamA.name .. "  0 - 0  " .. opts.teamB.name, CFrame.new(c + V(0, FH - 8, sz * (hz + roofIn + 4))) * CFrame.Angles(0, sz < 0 and math.rad(180) or 0, 0), V(34, 12, 1), C(8, 10, 16), C(255, 255, 255))
		scr.Material = M.Neon
		scr.Color = C(8, 10, 16)
		txt.Name = "MatchScreen"
	end
	-- benches (dugouts) by the halfway line
	for _, zz in ipairs({ -14, 14 }) do
		box(f, V(4, 1, 10), CFrame.new(c + V(hx - 3, 1, zz)), C(30, 30, 35), M.Metal)
		box(f, V(4, 4, 10), CFrame.new(c + V(hx - 2.5, 3, zz)), C(160, 190, 210), M.Glass, { Transparency = 0.5 })
	end

	-- CROWD in the stands (simple seated fans, cheap enough for thousands)
	local crowd = folder("Crowd", f)
	for k = 0, ROWS - 1 do
		local h = rowH(k)
		ring(k * RD + RD / 2, RD / 2, function(len, cf)
			local n = math.max(1, math.floor(len / 2.3))
			for i = 0, n - 1 do
				local base = cf * CFrame.new(-len / 2 + (i + 0.5) * len / n, h, 0)
				local lp = base.Position - c
				local vip = lp.X < -hx and math.abs(lp.Z) < 24 and k >= 2 and k <= 4
				local aisle = isAisle(len, -len / 2 + (i + 0.5) * len / n)
				if not vip and not aisle and rng:NextNumber() < 0.82 then
					local skin = pick(SKINS)
					local shirt = rng:NextNumber() < 0.75 and pick(opts.fans) or pick(CROWD_PLAIN)
					local nc = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
					local r = rng:NextNumber()
					local tall = rng:NextNumber(0.9, 1.1)
					box(crowd, V(1.25, 1.5 * tall, 0.8), base * CFrame.new(0, 0.95, 0), shirt, M.Fabric, nc)
					ball(crowd, 0.95, (base * CFrame.new(0, 1.75 + 0.75 * tall, 0)).Position, skin, SMOOTH, nc)
					if rng:NextNumber() < 0.2 then -- hair / cap
						box(crowd, V(0.9, 0.3, 0.9), base * CFrame.new(0, 2.1 + 0.75 * tall, 0.05), rng:NextNumber() < 0.3 and pick(opts.fans) or pick(HAIRC), SMOOTH, nc)
					end
					if r < 0.22 then -- arms up, cheering
						for _, sx in ipairs({ -1, 1 }) do
							box(crowd, V(0.35, 1.5, 0.35), base * CFrame.new(sx * 0.75, 2.4, 0) * CFrame.Angles(0, 0, math.rad(-sx * 15)), skin, SMOOTH, nc)
						end
					elseif r < 0.36 then -- scarf held up above the head
						box(crowd, V(2.6, 0.45, 0.12), base * CFrame.new(0, 3.2, -0.1), pick(opts.fans), M.Fabric, nc)
						for _, sx in ipairs({ -1, 1 }) do
							box(crowd, V(0.3, 1.2, 0.3), base * CFrame.new(sx * 0.7, 2.5, 0), skin, SMOOTH, nc)
						end
					end
				end
			end
		end, gap)
		if k % 4 == 3 then
			task.wait()
		end
	end

	-- fan banners on the tier fronts behind both goals, and big flags in the ends
	for _, sz in ipairs({ -1, 1 }) do
		local by = rowH(8) - 2.6
		local bcf = CFrame.new(c + V(0, by, sz * (hz + 8 * RD - 0.6))) * CFrame.Angles(0, sz < 0 and math.rad(180) or 0, 0)
		local bn, bt = sign(f, "💪 " .. opts.teamA.name .. " ALWAYS WITH YOU 💪", bcf, V(40, 3.6, 0.3), opts.seats[2], C(255, 255, 255))
		bn.Material = M.Fabric
		for k = 0, 5 do
			local fx = -36 + k * 14.4
			local rowN = rng:NextInteger(3, 12)
			local fz = sz * (hz + rowN * RD + RD / 2)
			local fy = rowH(rowN)
			local fp = c + V(fx, fy, fz)
			box(f, V(0.25, 9, 0.25), CFrame.new(fp + V(0, 4.5, 0)), C(220, 220, 220), M.Metal)
			box(f, V(6, 3.6, 0.15), CFrame.new(fp + V(3, 7.2, 0)), pick(opts.fans), M.Fabric, { CanCollide = false })
		end
	end
	-- corner flags
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local fp = c + V(sx * PW / 2, 0.4, sz * PL / 2)
			box(f, V(0.15, 5, 0.15), CFrame.new(fp + V(0, 2.5, 0)), C(250, 250, 250), M.Metal, { CanCollide = false })
			box(f, V(0.05, 1.2, 1.6), CFrame.new(fp + V(0, 4.3, 0.8)), opts.seats[2], M.Fabric, { CanCollide = false })
		end
	end
	-- invisible barrier round the playing area: you watch from the touchline / stands, the match is not disturbed
	local bar = { Transparency = 1, CanQuery = false, CanTouch = false, Name = "PitchBarrier" }
	box(f, V(0.6, 14, PL + 3), CFrame.new(c + V(-PW / 2 - 1.5, 7, 0)), white, SMOOTH, bar)
	box(f, V(0.6, 14, PL + 3), CFrame.new(c + V(PW / 2 + 1.5, 7, 0)), white, SMOOTH, bar)
	box(f, V(PW + 3, 14, 0.6), CFrame.new(c + V(0, 7, -PL / 2 - 1.5)), white, SMOOTH, bar)
	box(f, V(PW + 3, 14, 0.6), CFrame.new(c + V(0, 7, PL / 2 + 1.5)), white, SMOOTH, bar)
	-- stewards in hi-vis vests along the touchlines, watching the crowd
	for _, sx in ipairs({ -1, 1 }) do
		for _, zz in ipairs({ -60, -38, 38, 60 }) do
			local pp = c + V(sx * 49, 0.4, zz)
			addPerson({ zone = z.id, cf = CFrame.lookAt(pp, pp + V(sx, 0, 0)), steward = true })
		end
	end
	-- press photographers behind the goals
	for _, sz in ipairs({ -1, 1 }) do
		for _, x in ipairs({ -30, -24, -18, 18, 24, 30 }) do
			local pp = c + V(x, 0.4, sz * (PL / 2 + 4))
			addPerson({ zone = z.id, cf = CFrame.lookAt(pp, c + V(x * 0.5, 0.4, 0)), photographer = true })
		end
	end
	-- VIP seats in the lower west stand: sit down and watch the match
	WB.vipSeats = WB.vipSeats or {}
	WB.vipSeats[z.id] = {}
	for k = 2, 4 do
		local h = rowH(k)
		local x = -(hx + k * RD + RD / 2)
		for zz = -20, 20, 3.3 do
			local seat = Instance.new("Seat")
			seat.Name = "VIPSeat"
			seat.Anchored = true
			seat.Size = V(2, 0.8, 2)
			seat.Color = C(200, 30, 40)
			seat.Material = M.Fabric
			seat.CFrame = CFrame.lookAt(c + V(x, h + 0.4, zz), c + V(0, h + 0.4, zz))
			seat.Parent = f
			box(f, V(2, 2, 0.4), seat.CFrame * CFrame.new(0, 1.2, 1), C(180, 25, 35), M.Fabric)
			table.insert(WB.vipSeats[z.id], seat)
		end
	end
	local vk = box(f, V(6, 4, 2), CFrame.new(c + V(-14, 2, hz + FD + 2.5)), C(200, 30, 40), M.Metal)
	label(vk, "🎟️ WATCH THE MATCH\nfree VIP seats!", 5, C(255, 220, 150), 14, 3)
	prompt(vk, "Watch the match 🎟️", "VIP seat", "watchMatch", z.id)

	-- LIVE MATCH: ball + 22 players + referee (players are made after the world is built)
	local mball = ball(mf, 1.4, c + V(0, 1.1, 0), white, M.Fabric, { Name = "MatchBall", CanCollide = false, CanQuery = false })
	for _, d in ipairs({ V(0.5, 0.3, 0), V(-0.3, 0.4, 0.3), V(0, -0.2, -0.6) }) do
		local patch = ball(mf, 0.45, mball.Position + d, C(20, 20, 20), SMOOTH, { CanCollide = false, CanQuery = false })
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = mball, patch
		w.Parent = patch
		patch.Anchored = false
		patch.Massless = true
	end
	mf:SetAttribute("Center", c + V(0, 0.4, 0))
	mf:SetAttribute("HX", PW / 2 - 1)
	mf:SetAttribute("HZ", PL / 2 - 1)
	mf:SetAttribute("Zone", z.id)
	mf:SetAttribute("NameA", opts.teamA.name)
	mf:SetAttribute("NameB", opts.teamB.name)
	table.insert(MATCHES, { folder = mf, c = c, teamA = opts.teamA, teamB = opts.teamB })
	workspace:SetAttribute("Stadium_" .. z.id, c)
	-- snack bars either side of the main entrance
	for _, sx in ipairs({ -1, 1 }) do
		local sp = c + V(sx * 30, 0, hz + FD + 3)
		snackStand(f, sp, sp + V(0, 0, 10), opts.snack or z.id)
	end
	return f
end

-- footballers: real R15 avatars in full kit with a number on the back
local SURNAMES = { "Ruiz", "Costa", "Silva", "Moreno", "Navarro", "Ortega", "Blanco", "Vidal", "Romero", "Castillo", "Herrera", "Molina", "Pardo", "Ferrer", "Lozano", "Rivas", "Santos", "Cruz", "Gil", "Marin", "Duarte", "Vega" }
local function makeFootballer(kit, number, role)
	local skin = pick(SKINS)
	local isGK, isRef = role == "GK", role == "REF"
	local shirt = isRef and C(25, 25, 28) or (isGK and kit.gk or kit.shirt)
	local sleeves = isRef and C(25, 25, 28) or (isGK and kit.gk or kit.sleeves)
	local shorts = isRef and C(25, 25, 28) or (isGK and C(30, 30, 30) or kit.shorts)
	local socks = isRef and C(25, 25, 28) or (isGK and kit.gk or kit.socks)
	local ok, model = pcall(function()
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor = skin
		desc.LeftArmColor = skin
		desc.RightArmColor = skin
		desc.TorsoColor = shirt
		desc.LeftLegColor = skin
		desc.RightLegColor = skin
		desc.HeightScale = rng:NextNumber(0.98, 1.08)
		desc.WidthScale = rng:NextNumber(0.92, 1)
		desc.BodyTypeScale = 0.3
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if not ok or not model then
		return nil
	end
	local function col(names, color, mat)
		for _, n in ipairs(names) do
			local part = model:FindFirstChild(n)
			if part then
				part.Color = color
				if mat then part.Material = mat end
			end
		end
	end
	col({ "UpperTorso" }, shirt, M.Fabric)
	col({ "LeftUpperArm", "RightUpperArm" }, sleeves, M.Fabric)
	col({ "LowerTorso", "LeftUpperLeg", "RightUpperLeg" }, shorts, M.Fabric)
	col({ "LeftLowerLeg", "RightLowerLeg" }, socks, M.Fabric)
	col({ "LeftFoot", "RightFoot" }, isRef and C(20, 20, 20) or pick({ C(20, 20, 20), C(245, 245, 245), C(255, 120, 30), C(40, 200, 230) }), SMOOTH)
	if isGK then
		col({ "LeftHand", "RightHand" }, C(240, 240, 240), M.Fabric) -- gloves
	end
	if isRef then
		col({ "LeftUpperArm", "RightUpperArm" }, C(250, 220, 40), M.Fabric)
	end
	-- shirt number (and name) on the back
	local torso = model:FindFirstChild("UpperTorso")
	if torso and not isRef then
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Back
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 60
		local nm = Instance.new("TextLabel")
		nm.Size = UDim2.fromScale(1, 0.25)
		nm.BackgroundTransparency = 1
		nm.Font = Enum.Font.GothamBold
		nm.TextScaled = true
		nm.Text = string.upper(pick(SURNAMES))
		local light = shirt.R + shirt.G + shirt.B > 1.8
		nm.TextColor3 = light and C(20, 20, 20) or C(255, 255, 255)
		nm.Parent = sg
		local num = nm:Clone()
		num.Position = UDim2.fromScale(0.15, 0.25)
		num.Size = UDim2.fromScale(0.7, 0.7)
		num.Font = Enum.Font.GothamBlack
		num.Text = tostring(number)
		num.Parent = sg
		sg.Parent = torso
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	if not hum:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = hum
	end
	pcall(function()
		WB.applyHair(model, pick({ "Buzz Cut", "Fade", "Fade", "Spiky", "Afro", "Long Hair", "Bald" }), pick(HAIRC))
	end)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			-- only the root is anchored so the run / idle animations can move the limbs
			d.Anchored = d.Name == "HumanoidRootPart"
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	local hrp = model:FindFirstChild("HumanoidRootPart")
	hrp.Transparency = 1
	model.PrimaryPart = hrp
	model:SetAttribute("YOff", hum.HipHeight + hrp.Size.Y / 2)
	return model
end

-- giant star poster: a 3D footballer in full kit (inside a ViewportFrame) with name, number and slogan
function WB.starPoster(parent, cf, w, h, kit, star, slogan, club)
	local board = box(parent, V(w, h, 0.6), cf, C(20, 20, 25), M.Metal)
	box(parent, V(w + 1, 0.6, 1), cf * CFrame.new(0, h / 2 + 0.3, 0), C(60, 60, 65), M.Metal)
	box(parent, V(w + 1, 0.6, 1), cf * CFrame.new(0, -h / 2 - 0.3, 0), C(60, 60, 65), M.Metal)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 22
	sg.LightInfluence = 0.3
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BorderSizePixel = 0
	bg.BackgroundColor3 = Color3.new(1, 1, 1)
	bg.Parent = sg
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(kit.shirt, kit.sleeves:Lerp(C(10, 10, 20), 0.35))
	grad.Rotation = 90
	grad.Parent = bg
	local big = Instance.new("TextLabel")
	big.BackgroundTransparency = 1
	big.Size = UDim2.fromScale(1, 0.55)
	big.Position = UDim2.fromScale(0, 0.08)
	big.Font = Enum.Font.GothamBlack
	big.TextScaled = true
	big.Text = tostring(star.number)
	big.TextColor3 = Color3.new(1, 1, 1)
	big.TextTransparency = 0.78
	big.Parent = bg
	local vf = Instance.new("ViewportFrame")
	vf.BackgroundTransparency = 1
	vf.Size = UDim2.fromScale(1, 0.8)
	vf.Ambient = C(170, 170, 170)
	vf.LightColor = C(255, 245, 230)
	vf.LightDirection = V(-0.4, -1, -0.6)
	vf.Parent = bg
	local model = makeFootballer(kit, star.number, "")
	if model then
		local hrp = model.PrimaryPart
		model:PivotTo(CFrame.new(0, 3, 0))
		-- celebration pose: right fist up in the air
		local torso = model:FindFirstChild("UpperTorso")
		local arm = model:FindFirstChild("RightUpperArm")
		if torso and arm then
			local pivot = arm.CFrame * CFrame.new(0, arm.Size.Y / 2, 0)
			local rot = CFrame.new(pivot.Position) * torso.CFrame.Rotation * CFrame.Angles(0, 0, math.rad(150)) * torso.CFrame.Rotation:Inverse() * CFrame.new(-pivot.Position)
			for _, n in ipairs({ "RightUpperArm", "RightLowerArm", "RightHand" }) do
				local part = model:FindFirstChild(n)
				if part then
					part.CFrame = rot * part.CFrame
				end
			end
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		model.Parent = vf
		local cam = Instance.new("Camera")
		cam.FieldOfView = 34
		local look = hrp.CFrame.LookVector
		cam.CFrame = CFrame.lookAt(hrp.Position + look * 9 + V(0, 1.4, 0), hrp.Position + V(0, 1.1, 0))
		cam.Parent = vf
		vf.CurrentCamera = cam
	end
	local nameL = Instance.new("TextLabel")
	nameL.BackgroundColor3 = C(10, 10, 15)
	nameL.BackgroundTransparency = 0.25
	nameL.BorderSizePixel = 0
	nameL.Size = UDim2.fromScale(1, 0.12)
	nameL.Position = UDim2.fromScale(0, 0.78)
	nameL.Font = Enum.Font.GothamBlack
	nameL.TextScaled = true
	nameL.Text = string.upper(star.name) .. "  #" .. star.number
	nameL.TextColor3 = C(255, 255, 255)
	nameL.Parent = bg
	local sl = nameL:Clone()
	sl.BackgroundTransparency = 1
	sl.Size = UDim2.fromScale(0.96, 0.08)
	sl.Position = UDim2.fromScale(0.02, 0.905)
	sl.Font = Enum.Font.GothamBold
	sl.Text = slogan .. "  •  " .. club
	sl.TextColor3 = C(255, 220, 90)
	sl.Parent = bg
	sg.Parent = board
	return board
end

-- street billboard on two posts (front faces -Z of cf)
local function posterBillboard(parent, pos, facing, kit, star, slogan, club)
	local cf = CFrame.lookAt(pos + V(0, 17, 0), pos + V(0, 17, 0) + facing)
	for _, sx in ipairs({ -1, 1 }) do
		box(parent, V(1.2, 12, 1.2), cf * CFrame.new(sx * 6, -10, 1), C(70, 70, 75), M.Metal)
	end
	box(parent, V(16, 0.4, 3), cf * CFrame.new(0, -9.6, -0.5), C(70, 70, 75), M.Metal)
	WB.starPoster(parent, cf, 14, 18, kit, star, slogan, club)
	for _, sx in ipairs({ -1, 1 }) do
		local l = box(parent, V(0.6, 0.6, 2.4), cf * CFrame.new(sx * 4, 9.6, -1.4), C(255, 250, 230), M.Neon)
		local sl = Instance.new("SpotLight")
		sl.Face = Enum.NormalId.Bottom
		sl.Range = 22
		sl.Brightness = 1.4
		sl.Parent = l
	end
end

-- three posters on the outer wall of a stadium (east side) plus billboards at the airport
local function stadiumPosters(z, c, kit, stars, club)
	local f = z.folder
	local slogans = { "THE FUTURE IS NOW", "BORN TO SCORE", "LEGENDS PLAY HERE" }
	for i, star in ipairs(stars) do
		local zz = -40 + (i - 1) * 40
		local pos = c + V(52 + 21 * 2.2 + 1.5 + 2.2, 22, zz)
		WB.starPoster(f, CFrame.lookAt(pos, pos + V(1, 0, 0)), 24, 32, kit, star, slogans[(i - 1) % 3 + 1], club)
	end
	local o = z.origin
	for i, x in ipairs({ -150, 150 }) do
		local star = stars[i] or stars[1]
		posterBillboard(f, o + V(x, 0, 128), V(0, 0, 1), kit, star, slogans[i], club)
	end
end

local FORMATION = { { 0, -0.95 }, { -0.6, -0.62 }, { -0.2, -0.68 }, { 0.2, -0.68 }, { 0.6, -0.62 }, { -0.65, -0.2 }, { -0.22, -0.25 }, { 0.22, -0.25 }, { 0.65, -0.2 }, { -0.22, 0.2 }, { 0.22, 0.2 } }
local NUMBERS = { 1, 2, 4, 5, 3, 7, 8, 6, 11, 9, 10 }
function WB.spawnMatches()
	for _, m in ipairs(MATCHES) do
		local mf = m.folder
		local hx, hz = mf:GetAttribute("HX"), mf:GetAttribute("HZ")
		local center = mf:GetAttribute("Center")
		for _, team in ipairs({ "A", "B" }) do
			local kit = team == "A" and m.teamA or m.teamB
			for i = 1, 11 do
				local model = makeFootballer(kit, NUMBERS[i], i == 1 and "GK" or "")
				if model then
					model.Name = team .. i
					model:SetAttribute("Team", team)
					model:SetAttribute("Index", i)
					local fx, fz = FORMATION[i][1] * hx, FORMATION[i][2] * hz
					if team == "B" then
						fx, fz = -fx, -fz
					end
					model:PivotTo(CFrame.new(center + V(fx, model:GetAttribute("YOff"), fz)))
					model.Parent = mf
				end
				if i % 3 == 0 then
					task.wait()
				end
			end
		end
		local ref = makeFootballer(m.teamA, 0, "REF")
		if ref then
			ref.Name = "Referee"
			ref:SetAttribute("Team", "R")
			ref:PivotTo(CFrame.new(center + V(-10, ref:GetAttribute("YOff"), -8)))
			ref.Parent = mf
		end
	end
	print("[WorldBuilder] ⚽ live matches ready")
	if WB.spawnCricket then
		local ok, err = pcall(WB.spawnCricket)
		if not ok then
			warn("[WorldBuilder] cricket players failed: " .. tostring(err))
		end
	end
end

---------------- SPAIN: Barcelona ----------------
local function buildSpain(z, catalog)
	baseZone(z, M.Grass)
	local o = z.origin
	local f = z.folder
	local c = o + V(0, 0, -150)
	local blue = C(0, 77, 152)
	local garnet = C(165, 0, 68)
	local PW, PL = 90, 140
	local white = Color3.new(1, 1, 1)
	stadium(z, c, {
		name = "Barcelona Grand Stadium", sign = "BARCELONA GRAND STADIUM", signBg = blue, signFg = C(255, 220, 60),
		seats = { blue, garnet, blue }, facade = C(214, 210, 200), roof = C(245, 245, 248), led = C(10, 30, 80),
		fans = { blue, garnet, C(255, 220, 60) },
		teamA = { name = "BARCELONA", shirt = garnet, sleeves = blue, shorts = blue, socks = garnet, gk = C(240, 200, 40) },
		teamB = { name = "SEVILLA", shirt = C(245, 245, 245), sleeves = C(245, 245, 245), shorts = C(245, 245, 245), socks = C(200, 30, 40), gk = C(60, 190, 90) },
	})

	-- SUPERSTARS (the Barcelona ones; Madrid has its own)
	local barca = {}
	for _, star in ipairs(catalog.STARS) do
		if star.club == nil then
			table.insert(barca, star)
		end
	end
	stadiumPosters(z, c, { shirt = garnet, sleeves = blue, shorts = blue, socks = garnet, gk = C(240, 200, 40) }, barca, "BARCELONA")
	for i, star in ipairs(barca) do
		local pos = c + V(-48, 0.4, -24 + i * 9)
		local npc = WB.npc(f, "⭐ " .. star.name .. " #" .. star.number, CFrame.new(pos) * CFrame.Angles(0, math.rad(-90), 0), {
			shirt = (i % 2 == 0) and garnet or blue, pants = blue, skin = star.skin,
		})
		WB.stars[star.name] = npc
		label(npc.PrimaryPart, star.role, 5.5, C(255, 220, 80), 10, 1.5)
		prompt(npc.PrimaryPart, "Meet & Selfie 📸", star.name, "meetStar", star.name)
		local head = npc:FindFirstChild("Head") or npc.PrimaryPart
		prompt(head, "Penalty Shootout ⚽", star.name .. " in goal", "penalty", star.name, 0, Enum.KeyCode.F)
	end
	-- fans taking photos of the stars, and visitors outside the entrance
	for k = 1, 4 do
		local fp = c + V(-49, 0.4, 24 + k * 3.2)
		addPerson({ zone = z.id, cf = CFrame.lookAt(fp, c + V(-48, 0.4, 0)), wave = k == 2 })
	end
	addPerson({ zone = z.id, path = { o + V(-70, 0, -15), o + V(70, 0, -15) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, path = { o + V(60, 0, -14.5), o + V(-60, 0, -14.5) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, path = { c + V(0, 0.4, 135), c + V(0, 0.4, 84), c + V(-47, 0.4, 70), c + V(0, 0.4, 84) }, minY = o.Y - 20 })

	local coach = WB.npc(f, "Coach Marco", CFrame.new(c + V(-48, 0.4, -36)) * CFrame.Angles(0, math.rad(-90), 0), { shirt = C(30, 30, 30) })
	label(coach.PrimaryPart, "⚽ FOOTBALLER JOB — train with me!", 5.5, C(150, 255, 150), 14, 2)
	prompt(coach.PrimaryPart, "Football Training (Job) ⚽", "Earn money + followers", "trainJob")

	local spot = c + V(0, 0.4, -PL / 2 + 16)
	box(f, V(1.2, 0.46, 1.2), CFrame.new(spot), white, SMOOTH, { CanCollide = false })
	local pball = ball(f, 2, spot + V(0, 1, 0), white, SMOOTH, { Transparency = 1, CanCollide = false })
	WB.penalty = {
		spot = spot,
		shooterCf = CFrame.new(c + V(0, 4, -PL / 2 + 24)),
		keeperGround = c + V(0, 0.4, -PL / 2 + 1.5),
		groundY = c.Y + 0.4,
		exitCf = CFrame.lookAt(c + V(-49, 4, 16), c + V(0, 4, 16)),
		goalLine = c + V(0, 0.4, -PL / 2 - 1),
		ball = pball,
	}

	-- Gaudí-style basilica
	local bp = o + V(230, 0, -60)
	box(f, V(50, 24, 30), CFrame.new(bp + V(0, 12, 0)), C(200, 180, 140), M.Sandstone)
	for i, x in ipairs({ -18, -6, 6, 18 }) do
		local h = 60 + (i % 2) * 18
		for s = 0, 3 do
			vcyl(f, h / 4, 7 - s * 1.3, bp + V(x, s * h / 4 + h / 8, -10), C(195, 175, 135), M.Sandstone)
		end
		ball(f, 3.5, bp + V(x, h + 1.5, -10), C(210, 120, 60), M.Sandstone)
	end
	-- beach promenade with palms
	for zz = -330, 100, 36 do
		palm(f, o + V(-285, 0, zz))
	end

	cityGrid(z, {
		style = "barcelona",
		reserved = { R(-102, -275, 102, -26), R(198, -84, 262, -36), R(-900, -900, -262, 124, M.Sand) },
		water = { { -1450, -1450, -340, 1450, { "x2" } } },
	})
	surf(z, -340, -860, 120, -1)
	boatDock(z, V(-340, 0, -300), V(-1, 0, 0))
	seaTraffic(z, {
		{ "cruise", V(-1000, 0, 1250), V(-1000, 0, -1250), 5 },
		{ "cargo", V(-1360, 0, -1300), V(-1360, 0, 1300), 6 },
		{ "sail", V(-560, 0, -500), V(-700, 0, 300), 4 },
		{ "sail", V(-620, 0, 600), V(-800, 0, 1100), 5, { sail = C(240, 90, 70) } },
	})
end

---------------- MADRID ----------------
-- royal palace: long white stone facade, columns, balustrade with statues, big parade square
local function royalPalace(f, p)
	local stone, trim, granite = C(238, 233, 220), C(250, 248, 242), C(175, 170, 160)
	local W, D, H = 104, 70, 38
	box(f, V(W + 10, 6, D + 10), CFrame.new(p + V(0, 3, 0)), granite, M.Granite) -- rusticated base
	WB.lonHall(f, CFrame.lookAt(p + V(0, 6, 0), p + V(0, 6, 1)), W, D, H, stone, M.Limestone, 6, 9, { floor = C(200, 180, 150) })
	box(f, V(W + 3, 2, D + 3), CFrame.new(p + V(0, 6 + H + 1, 0)), trim, M.Limestone) -- cornice
	box(f, V(W + 1, 3, D + 1), CFrame.new(p + V(0, 6 + H + 3.5, 0)), stone, M.Limestone) -- balustrade
	box(f, V(W - 20, 1.6, D - 20), CFrame.new(p + V(0, 6 + H + 1.2, 0)), C(90, 100, 115), M.Slate)
	local fz = D / 2
	-- windows with frames and little balconies on 3 floors, pilasters between them
	for _, y in ipairs({ 14, 26, 37 }) do
		for x = -W / 2 + 6, W / 2 - 6, 8 do
			if math.abs(x) > 17 then
				box(f, V(3.4, y == 37 and 4 or 6.5, 0.4), CFrame.new(p + V(x, y, fz + 0.1)), C(50, 60, 70), M.Glass, { Reflectance = 0.2 })
				box(f, V(4.4, 0.6, 0.8), CFrame.new(p + V(x, y + (y == 37 and 2.4 or 3.6), fz + 0.3)), trim, M.Limestone)
				if y == 26 then
					box(f, V(4.6, 0.4, 1.6), CFrame.new(p + V(x, y - 3.4, fz + 0.8)), trim, M.Limestone)
					box(f, V(4.6, 1.2, 0.2), CFrame.new(p + V(x, y - 2.7, fz + 1.55)), C(40, 40, 45), M.Metal)
				end
			end
		end
	end
	for x = -W / 2 + 2, W / 2 - 2, 8 do
		if math.abs(x) > 17 then
			box(f, V(1.4, H - 8, 0.9), CFrame.new(p + V(x, 6 + 8 + (H - 8) / 2, fz + 0.3)), trim, M.Limestone)
		end
	end
	-- central portico: 6 columns, pediment with the royal crest
	for _, sx in ipairs({ -1, 1 }) do -- the portico, open at the middle door
		box(f, V(14, H + 6, 4), CFrame.new(p + V(sx * 10, 6 + (H + 6) / 2, fz + 2)), stone, M.Limestone)
	end
	box(f, V(6, H - 3, 4), CFrame.new(p + V(0, 6 + 9 + (H - 3) / 2, fz + 2)), stone, M.Limestone)
	for _, x in ipairs({ -13, -8.75, -4.5, 4.5, 8.75, 13 }) do
		vcyl(f, 26, 2.2, p + V(x, 6 + 8 + 13, fz + 5), trim, M.Limestone)
		box(f, V(3, 1.2, 3), CFrame.new(p + V(x, 6 + 8 + 26.6, fz + 5)), trim, M.Limestone)
		box(f, V(3, 8, 3), CFrame.new(p + V(x, 6 + 4, fz + 5)), granite, M.Granite)
	end
	box(f, V(32, 2.5, 4), CFrame.new(p + V(0, 6 + 8 + 28.3, fz + 5)), trim, M.Limestone)
	box(f, V(12, 6, 1), CFrame.new(p + V(0, 6 + H + 6, fz + 3)), stone, M.Limestone)
	ball(f, 4, p + V(0, 6 + H + 6, fz + 4), C(212, 175, 55), M.Metal) -- crest
	box(f, V(5, 7, 0.4), CFrame.new(p + V(0, 6 + 8 + 3.5, fz + 4.1)), C(60, 40, 30), M.Wood) -- main door
	-- statues on the roof line
	for x = -W / 2 + 2, W / 2 - 2, 8 do
		box(f, V(1.6, 1, 1.6), CFrame.new(p + V(x, 6 + H + 5.5, fz)), trim, M.Limestone)
		box(f, V(1, 2.6, 1), CFrame.new(p + V(x, 6 + H + 7.3, fz)), C(225, 220, 210), M.Limestone)
		ball(f, 0.9, p + V(x, 6 + H + 9, fz), C(225, 220, 210), M.Limestone)
	end
	-- steps and the big parade square with lamps and royal guards
	for s = 0, 4 do
		box(f, V(40, 1.2, 2), CFrame.new(p + V(0, 0.6 + s * 1.2, fz + 16 - s * 2)), granite, M.Granite)
	end
	box(f, V(W + 10, 0.4, 60), CFrame.new(p + V(0, 0.2 + LIFT, fz + 38)), C(205, 195, 175), M.Pavement)
	for x = -48, 48, 24 do
		for _, zz in ipairs({ fz + 18, fz + 64 }) do
			box(f, V(0.6, 9, 0.6), CFrame.new(p + V(x, 4.5, zz)), C(30, 30, 30), M.Metal)
			local l = box(f, V(1.4, 1.6, 1.4), CFrame.new(p + V(x, 9.6, zz)), C(255, 230, 170), M.Neon)
			local pl = Instance.new("PointLight")
			pl.Range = 16
			pl.Parent = l
		end
	end
	for _, x in ipairs({ -6, 6 }) do
		local g = WB.npc(f, "Royal Guard", CFrame.new(p + V(x, 6, fz + 13)), { shirt = C(30, 50, 120), pants = C(240, 240, 240) })
		g.Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		attach(g, "Head", V(1.1, 1.4, 1.1), V(0, 1, 0), C(20, 20, 20), M.Fabric)
	end
	sign(f, "👑 ROYAL PALACE OF MADRID", CFrame.new(p + V(0, 3, fz + 70)) * CFrame.Angles(0, math.rad(180), 0), V(26, 3.4, 0.6), C(30, 50, 120), C(255, 215, 90))
end

-- monumental granite city gate with five openings (centre of a roundabout)
local function cityGate(f, p)
	local granite, stone = C(200, 195, 185), C(232, 226, 212)
	box(f, V(46, 1, 14), CFrame.new(p + V(0, 0.5, 0)), C(150, 150, 150), M.Granite)
	local piers = { -23, -15, -6, 6, 15, 23 }
	local spans = { { -19, 8, 15 }, { -10.5, 9, 22 }, { 0, 12, 24 }, { 10.5, 9, 22 }, { 19, 8, 15 } }
	for _, x in ipairs(piers) do
		box(f, V(3, 28, 10), CFrame.new(p + V(x, 14, 0)), stone, M.Limestone)
		box(f, V(1.4, 22, 0.6), CFrame.new(p + V(x, 15, 5.3)), granite, M.Granite)
		box(f, V(1.4, 22, 0.6), CFrame.new(p + V(x, 15, -5.3)), granite, M.Granite)
	end
	for _, s in ipairs(spans) do
		local x, w, h = s[1], s[2], s[3]
		box(f, V(w, 28 - h, 10), CFrame.new(p + V(x, h + (28 - h) / 2, 0)), stone, M.Limestone)
		if h >= 22 then -- round arch top
			local arch = box(f, V(10, w, w), CFrame.new(p + V(x, h, 0)) * CFrame.Angles(0, math.rad(90), 0), stone, M.Limestone)
			arch.Shape = Enum.PartType.Cylinder
			arch.Size = V(9.8, w * 0.98, w * 0.98)
			arch.CFrame = CFrame.new(p + V(x, h, 0)) * CFrame.Angles(0, math.rad(90), 0)
			box(f, V(w, w / 2, 10.2), CFrame.new(p + V(x, h - w / 4, 0)), C(0, 0, 0), SMOOTH, { Transparency = 1, CanCollide = false })
		end
	end
	box(f, V(48, 2, 11), CFrame.new(p + V(0, 29, 0)), granite, M.Granite)
	box(f, V(20, 6, 9), CFrame.new(p + V(0, 33, 0)), stone, M.Limestone) -- attic
	box(f, V(16, 2.4, 0.4), CFrame.new(p + V(0, 33, 4.7)), C(212, 175, 55), M.Metal)
	for _, x in ipairs({ -8, 8 }) do
		ball(f, 3, p + V(x, 37.5, 0), C(212, 175, 55), M.Metal)
	end
	box(f, V(4, 5, 3), CFrame.new(p + V(0, 38.5, 0)), C(200, 195, 185), M.Limestone)
	-- flower bed roundabout
	local bed = box(f, V(0.6, 70, 70), CFrame.new(p + V(0, 0.25 + LIFT, 0)) * CFrame.Angles(0, 0, math.rad(90)), C(80, 140, 60), M.Grass)
	bed.Shape = Enum.PartType.Cylinder
	for a = 0, 330, 30 do
		local r = math.rad(a)
		ball(f, 1.6, p + V(math.cos(r) * 32, 0.8, math.sin(r) * 32), pick({ C(220, 40, 60), C(250, 200, 40), C(240, 240, 240) }), M.Grass)
	end
end

-- MUSEO NACIONAL THYSSEN-BORNEMISZA: a salmon-pink palace by the Paseo, with galleries of old masters to modern art
WB.madThyssen = function(z)
	local o = z.origin
	local f = folder("Museo Thyssen-Bornemisza", z.folder)
	local nc = { CanCollide = false }
	local c = o + V(-165, 0, 55)
	local salmon, trim = C(214, 140, 112), C(240, 232, 215)
	local cf = CFrame.lookAt(c + V(0, 0.3, 0), c + V(0, 0.3, 1))
	WB.lonHall(f, cf, 76, 56, 18, salmon, M.Brick, 8, 10, { floor = C(200, 190, 175), roof = C(120, 100, 90) })
	-- the front: stone trim, tall windows, a porch and the name
	local fz = 28
	for x = -34, 34, 6 do
		if math.abs(x) > 6 then
			for _, y in ipairs({ 6, 13 }) do
				box(f, V(2.6, 4.6, 0.3), CFrame.new(c + V(x, y, fz + 0.1)), C(50, 60, 70), M.Glass, nc)
				box(f, V(3.4, 0.5, 0.6), CFrame.new(c + V(x, y + 2.6, fz + 0.2)), trim, M.Limestone, nc)
			end
		end
	end
	box(f, V(77, 1, 57), CFrame.new(c + V(0, 18.8, 0)), trim, M.Limestone)
	box(f, V(16, 1, 6), CFrame.new(c + V(0, 11, fz + 3)), trim, M.Limestone)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(1.2, 10.6, 1.2), CFrame.new(c + V(sx * 7.4, 5.6, fz + 5.4)), trim, M.Limestone)
	end
	local ns, nt = sign(f, "MUSEO NACIONAL THYSSEN-BORNEMISZA", CFrame.lookAt(c + V(0, 15.5, fz + 0.3), c + V(0, 15.5, fz + 10)), V(34, 2.2, 0.3), C(120, 50, 50), C(255, 240, 220))
	ns.CanCollide = false
	nt.Parent.LightInfluence = 0
	-- the garden in front
	box(f, V(76, 0.3, 10), CFrame.new(c + V(0, LIFT + 0.15, 37)), C(90, 140, 60), M.Grass, nc)
	for x = -32, 32, 16 do
		if math.abs(x) > 8 then
			tree(f, c + V(x, 0, 38), C(80, 130, 60), 10)
		end
	end
	-- inside: two dividing walls make three rooms, the walls are hung with paintings
	for _, x in ipairs({ -13, 13 }) do
		box(f, V(1, 14, 36), CFrame.new(c + V(x, 7.3, -6)), C(200, 120, 100), M.Concrete)
	end
	local art = {
		{ "Young Knight in a Landscape · Carpaccio, 1510", { C(60, 80, 60), C(120, 100, 70), C(180, 170, 140) } },
		{ "Portrait of Giovanna Tornabuoni · Ghirlandaio, 1488", { C(40, 30, 25), C(150, 110, 70), C(200, 170, 140) } },
		{ "Old Masters · Italian Renaissance", { C(90, 60, 40), C(160, 120, 70), C(60, 70, 90) } },
		{ "Les Vessenots in Auvers · Van Gogh, 1890", { C(70, 130, 200), C(220, 200, 80), C(80, 140, 60) } },
		{ "Swaying Dancer · Degas, 1877", { C(200, 170, 120), C(230, 220, 200), C(90, 120, 80) } },
		{ "Impressionism · light and colour", { C(150, 190, 220), C(240, 220, 150), C(120, 170, 110) } },
		{ "Expressionism · bold shapes and feelings", { C(200, 60, 40), C(40, 80, 160), C(240, 200, 40) } },
		{ "Pop Art · bright and fun", { C(240, 60, 120), C(40, 200, 220), C(250, 230, 40) } },
		{ "Modern Art · shapes and lines", { C(30, 30, 30), C(230, 230, 230), C(200, 40, 40) } },
	}
	local spots = {}
	for _, x in ipairs({ -26, 0, 26 }) do
		table.insert(spots, CFrame.lookAt(c + V(x - 6, 8, -26.4), c + V(x - 6, 8, 0)))
		table.insert(spots, CFrame.lookAt(c + V(x + 6, 8, -26.4), c + V(x + 6, 8, 0)))
	end
	table.insert(spots, CFrame.lookAt(c + V(-36.4, 8, -6), c + V(0, 8, -6)))
	table.insert(spots, CFrame.lookAt(c + V(36.4, 8, -6), c + V(0, 8, -6)))
	table.insert(spots, CFrame.lookAt(c + V(-12.4, 8, -6), c + V(0, 8, -6)))
	for i, a in ipairs(art) do
		if spots[i] then
			WB.lonPainting(f, spots[i], 7, 5, a[2], a[1])
		end
	end
	for _, x in ipairs({ -26, 0, 26 }) do
		box(f, V(6, 1.2, 2), CFrame.new(c + V(x, 1.2, -8)), C(80, 60, 45), M.Leather)
	end
	addPerson({ zone = z.id, path = { c + V(-26, 0.6, -14), c + V(26, 0.6, -14), c + V(26, 0.6, 14), c + V(-26, 0.6, 14) } })
	addPerson({ zone = z.id, cf = CFrame.lookAt(c + V(-6, 0.6, -20), c + V(-6, 0.6, -30)) })
	addPerson({ zone = z.id, cf = CFrame.lookAt(c + V(20, 0.6, -20), c + V(20, 0.6, -30)) })
end

-- THE THRONE ROOM inside the Royal Palace: red velvet walls, gold lions, mirrors, chandeliers and a painted ceiling
WB.madThrone = function(z, p, W, D, H)
	local f = folder("Throne Room", z.folder)
	local nc = { CanCollide = false }
	local y0 = 6.3
	local red, gold = C(150, 20, 30), C(212, 175, 55)
	local bz = -D / 2 + 1.7
	box(f, V(W - 12, 18, 0.2), CFrame.new(p + V(0, y0 + 11, bz)), red, M.Fabric, nc)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.2, 18, D - 12), CFrame.new(p + V(sx * (W / 2 - 1.7), y0 + 11, 0)), red, M.Fabric, nc)
		for zz = -D / 2 + 12, D / 2 - 12, 12 do
			box(f, V(0.3, 9, 4.6), CFrame.new(p + V(sx * (W / 2 - 1.9), y0 + 9, zz)), gold, M.Metal, nc)
			box(f, V(0.2, 8, 3.8), CFrame.new(p + V(sx * (W / 2 - 2.05), y0 + 9, zz)), C(210, 225, 235), M.Glass, { Reflectance = 0.5, CanCollide = false })
		end
	end
	box(f, V(W - 8, 0.2, D - 8), CFrame.new(p + V(0, 6 + H - 0.2, 0)), C(140, 180, 220), SMOOTH, nc)
	for k = 1, 6 do
		box(f, V(rng:NextNumber(8, 16), 0.1, rng:NextNumber(5, 9)), CFrame.new(p + V(rng:NextNumber(-35, 35), 6 + H - 0.35, rng:NextNumber(-20, 20))), C(250, 248, 240), SMOOTH, nc)
	end
	box(f, V(6, 0.15, D - 14), CFrame.new(p + V(0, y0 + 0.08, 4)), red, M.Fabric, nc)
	-- the dais with two thrones and four golden lions
	for s = 0, 2 do
		box(f, V(20 - s * 4, 1, 10 - s * 2), CFrame.new(p + V(0, y0 + 0.5 + s, bz + 6 - s)), red, M.Fabric)
	end
	for _, sx in ipairs({ -1, 1 }) do
		local tp = p + V(sx * 2.2, y0 + 3, bz + 4)
		box(f, V(2.6, 1, 2.4), CFrame.new(tp + V(0, 0.5, 0)), red, M.Fabric)
		box(f, V(2.8, 4.4, 0.5), CFrame.new(tp + V(0, 2.4, -1.2)), gold, M.Metal)
		ball(f, 0.8, tp + V(0, 4.8, -1.2), gold, M.Metal)
		for _, lz in ipairs({ 2, 7 }) do
			local lp = p + V(sx * 8, y0, bz + 6 + lz)
			box(f, V(1.6, 1, 3), CFrame.new(lp + V(0, 1.5, 0)), C(70, 60, 50), M.Marble)
			box(f, V(1.2, 1.6, 2.4), CFrame.new(lp + V(0, 2.8, 0)), gold, M.Metal)
			ball(f, 1.4, lp + V(0, 3.9, 1.1), gold, M.Metal)
		end
	end
	-- crystal chandeliers
	for _, x in ipairs({ -26, 0, 26 }) do
		local cp = p + V(x, 6 + H - 8, 0)
		box(f, V(0.15, 7, 0.15), CFrame.new(cp + V(0, 4, 0)), gold, M.Metal, nc)
		ball(f, 3.4, cp, C(240, 240, 255), M.Glass, { Transparency = 0.3, CanCollide = false })
		local nb = ball(f, 1.6, cp, C(255, 240, 200), M.Neon, nc)
		local l = Instance.new("PointLight")
		l.Range, l.Brightness, l.Color = 40, 1.2, C(255, 235, 200)
		l.Parent = nb
		for k = 0, 7 do
			local a = k * math.pi / 4
			ball(f, 0.6, cp + V(math.cos(a) * 2.4, -1, math.sin(a) * 2.4), C(255, 240, 210), M.Neon, nc)
		end
	end
	local s = box(f, V(1, 1, 1), CFrame.new(p + V(0, y0 + 4, D / 2 - 8)), C(0, 0, 0), M.Wood, { Transparency = 1, CanCollide = false })
	label(s, "👑 THE THRONE ROOM · red velvet, gold lions and crystal chandeliers", 2, C(255, 225, 150), 18, 2.2)
	for k = 1, 3 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(p + V(-6 + k * 3, y0, 6), p + V(0, y0 + 4, bz)), wave = k == 2 })
	end
end

local function buildMadrid(z, catalog)
	baseZone(z, M.Grass)
	local o = z.origin
	local f = z.folder
	local c = o + V(0, 0, -150)
	local white, purple, gold = C(245, 245, 245), C(95, 40, 125), C(212, 175, 55)
	stadium(z, c, {
		name = "Madrid Royal Arena", sign = "👑 MADRID ROYAL ARENA", signBg = C(20, 20, 30), signFg = gold,
		seats = { white, purple, white }, facade = C(200, 203, 208), roof = C(235, 237, 240), led = C(40, 20, 90),
		fans = { white, white, purple, gold }, ribbons = true, snack = "madrid",
		teamA = { name = "MADRID", shirt = white, sleeves = white, shorts = white, socks = white, gk = C(255, 150, 30) },
		teamB = { name = "BILBAO", shirt = C(205, 30, 40), sleeves = C(205, 30, 40), shorts = C(20, 20, 25), socks = C(20, 20, 25), gk = C(40, 190, 90) },
	})
	-- the Madrid superstars meet fans on the touchline
	local madStars = {}
	for _, star in ipairs(catalog.STARS) do
		if star.club == "madrid" then
			table.insert(madStars, star)
		end
	end
	stadiumPosters(z, c, { shirt = white, sleeves = white, shorts = white, socks = white, gk = C(255, 150, 30) }, madStars, "MADRID")
	local i = 0
	for _, star in ipairs(catalog.STARS) do
		if star.club == "madrid" then
			i += 1
			local npc = WB.npc(f, "⭐ " .. star.name .. " #" .. star.number, CFrame.new(c + V(-48, 0.4, -24 + i * 9)) * CFrame.Angles(0, math.rad(-90), 0), {
				shirt = white, pants = white, skin = star.skin,
			})
			WB.stars[star.name] = npc
			label(npc.PrimaryPart, star.role, 5.5, gold, 10, 1.5)
			prompt(npc.PrimaryPart, "Meet & Selfie 📸", star.name, "meetStar", star.name)
		end
	end
	for k = 1, 4 do
		local fp = c + V(-49, 0.4, 20 + k * 3.2)
		addPerson({ zone = z.id, cf = CFrame.lookAt(fp, c + V(-48, 0.4, 0)), wave = k == 3 })
	end
	addPerson({ zone = z.id, path = { o + V(-70, 0, -15), o + V(70, 0, -15) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, path = { o + V(60, 0, -14.5), o + V(-60, 0, -14.5) }, minY = o.Y - 20 })

	royalPalace(f, o + V(235, 0, -250))
	pcall(WB.madThrone, z, o + V(235, 0, -250), 104, 70, 38)
	cityGate(f, o + V(-230, 0, -60))
	for k = 1, 3 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(-215 + k * 4, 0.4, -24), o + V(-230, 10, -60)) })
	end
	-- tree-lined boulevard (Paseo) along the west edge
	for zz = -330, 100, 22 do
		tree(f, o + V(-292, 0, zz), C(70, 120, 50), 16)
		tree(f, o + V(-268, 0, zz + 11), C(80, 130, 55), 14)
	end

	cityGrid(z, {
		style = "madrid",
		reserved = { R(-102, -275, 102, -26), R(170, -292, 300, -138), R(-262, -96, -198, -24), R(-208, 12, -122, 98) },
		walkers = 8,
	})
	local okT, errT = pcall(WB.madThyssen, z)
	if not okT then
		warn("[WorldBuilder] madThyssen failed: " .. tostring(errT))
	end
end

---------------- SAUDI ARABIA: Riyadh ----------------
-- Riyadh skyline tower: glass tower whose top opens into a huge parabolic arch with a skybridge across it
local function skyArchTower(f, p)
	local m = Instance.new("Model")
	m.Name = "Kingdom Centre"
	local glass, frame, glow = C(95, 120, 140), C(200, 205, 212), C(120, 90, 255)
	-- shopping podium
	box(m, V(120, 20, 70), CFrame.new(p + V(0, 10, 0)), C(80, 100, 120), M.Glass, { Reflectance = 0.3 })
	box(m, V(122, 1.2, 72), CFrame.new(p + V(0, 20.6, 0)), frame, M.Metal)
	for x = -55, 55, 10 do
		box(m, V(0.6, 20, 70.6), CFrame.new(p + V(x, 10, 0)), frame, M.Metal)
	end
	sign(m, "KINGDOM CENTRE MALL", CFrame.new(p + V(0, 16, 35.6)) * CFrame.Angles(0, math.rad(180), 0), V(30, 3.5, 0.4), C(20, 25, 35), C(255, 215, 120))
	local function Wout(y)
		if y <= 200 then
			return 30 - y * 0.012
		end
		return 27.6 * math.sqrt(math.max(0, (310 - y) / 110))
	end
	local function Win(y)
		if y < 205 then
			return 0
		end
		return 24 * math.sqrt(math.max(0, (290 - y) / 85))
	end
	local function D(y)
		return 32 * (1 - y / 420)
	end
	local base = p + V(0, 20, 0)
	local step = 6
	for y = 0, 306, step do
		local wo, wi, d = Wout(y), Win(y), D(y)
		if wo < 0.6 then
			break
		end
		local cy = base.Y + y + step / 2
		if wi <= 0.4 then
			box(m, V(wo * 2, step, d), CFrame.new(V(p.X, cy, p.Z)), glass, M.Glass, { Reflectance = 0.35 })
			box(m, V(wo * 2 + 0.3, 0.4, d + 0.3), CFrame.new(V(p.X, cy + step / 2 - 0.2, p.Z)), frame, M.Metal)
		else
			for _, sx in ipairs({ -1, 1 }) do
				local w = wo - wi
				local cx = sx * (wi + w / 2)
				box(m, V(w, step, d), CFrame.new(V(p.X + cx, cy, p.Z)), glass, M.Glass, { Reflectance = 0.35 })
				box(m, V(w + 0.3, 0.4, d + 0.3), CFrame.new(V(p.X + cx, cy + step / 2 - 0.2, p.Z)), frame, M.Metal)
				-- glowing light strip along the edge of the arch opening
				box(m, V(0.4, step, d + 0.2), CFrame.new(V(p.X + sx * wi, cy, p.Z)), glow, M.Neon)
			end
		end
	end
	-- the SKYBRIDGE across the arch (walkable, glass-walled)
	local by = base.Y + 255
	local bl = Win(255) * 2 + 2
	box(m, V(bl, 0.8, 8), CFrame.new(V(p.X, by, p.Z)), C(70, 70, 78), M.Metal)
	box(m, V(bl, 0.6, 8.6), CFrame.new(V(p.X, by + 5.4, p.Z)), frame, M.Metal)
	for _, sz in ipairs({ -1, 1 }) do
		box(m, V(bl, 5, 0.3), CFrame.new(V(p.X, by + 2.9, p.Z + sz * 4.15)), C(170, 210, 235), M.Glass, { Transparency = 0.6 })
		box(m, V(bl, 0.3, 0.4), CFrame.new(V(p.X, by + 1.6, p.Z + sz * 3.9)), frame, M.Metal)
	end
	for x = -bl / 2 + 2, bl / 2 - 2, 4 do
		box(m, V(0.4, 5, 8.4), CFrame.new(V(p.X + x, by + 2.9, p.Z)), frame, M.Metal, { CanCollide = false })
	end
	box(m, V(bl - 2, 0.5, 0.5), CFrame.new(V(p.X, by - 0.6, p.Z - 4.2)), glow, M.Neon)
	box(m, V(bl - 2, 0.5, 0.5), CFrame.new(V(p.X, by - 0.6, p.Z + 4.2)), glow, M.Neon)
	m.Parent = f
	return {
		heights = { [0] = 0, [1] = 300 },
		spots = {
			[0] = CFrame.lookAt(p + V(0, 4, 44), p + V(0, 4, 90)),
			[1] = CFrame.lookAt(V(p.X - 4, by + 3.5, p.Z), V(p.X - 4, by + 3.5, p.Z + 50)),
		},
		y = { [0] = 0.4, [1] = by + 0.4 },
		p = p,
	}
end

-- old mud-brick fort (Najdi style): thick adobe walls, triangle battlements, round tapering towers, palm-wood beams
local function mudFort(f, p)
	local mud, mudDark, wood = C(184, 134, 88), C(160, 112, 72), C(95, 70, 45)
	local W, D, H = 64, 54, 15
	local function crenels(cf, len)
		for x = -len / 2 + 1.2, len / 2 - 1.2, 2.4 do
			local w1 = wedge(f, V(0.9, 1.6, 1.1), cf * CFrame.new(x - 0.55, 0.8, 0) * CFrame.Angles(0, math.rad(90), 0), mud, M.Sandstone)
			local w2 = wedge(f, V(0.9, 1.6, 1.1), cf * CFrame.new(x + 0.55, 0.8, 0) * CFrame.Angles(0, math.rad(-90), 0), mud, M.Sandstone)
		end
	end
	for side = 0, 3 do
		local rot = CFrame.Angles(0, side * math.pi / 2, 0)
		local len = (side % 2 == 0) and W or D
		local dist = (side % 2 == 0) and D / 2 or W / 2
		local cf = CFrame.new(p + rot:VectorToWorldSpace(V(0, 0, dist))) * rot
		if side == 0 then -- the front: leave the gateway open
			local sw = (len - 7) / 2
			for _, sx in ipairs({ -1, 1 }) do
				box(f, V(sw, H, 2.4), cf * CFrame.new(sx * (3.5 + sw / 2), H / 2, 0), mud, M.Sandstone)
				box(f, V(sw, 1.2, 2.6), cf * CFrame.new(sx * (3.5 + sw / 2), 1.2, 0), mudDark, M.Sandstone)
			end
			box(f, V(7, H - 9, 2.4), cf * CFrame.new(0, 9 + (H - 9) / 2, 0), mud, M.Sandstone)
		else
			box(f, V(len, H, 2.4), cf * CFrame.new(0, H / 2, 0), mud, M.Sandstone)
			box(f, V(len, 1.2, 2.6), cf * CFrame.new(0, 1.2, 0), mudDark, M.Sandstone)
		end
		crenels(cf * CFrame.new(0, H, 0), len)
		-- palm-trunk beam ends sticking out under the top, and small square windows
		for x = -len / 2 + 4, len / 2 - 4, 5 do
			box(f, V(0.5, 0.5, 1.4), cf * CFrame.new(x, H - 2.2, 1.6), wood, M.Wood)
			box(f, V(1.4, 1.6, 0.2), cf * CFrame.new(x + 2.5, H - 5.5, 1.25), C(40, 30, 25), SMOOTH)
		end
	end
	-- the main gate (front side faces +Z)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(3, 13, 3.4), CFrame.new(p + V(sx * 5, 6.5, D / 2 + 0.4)), mudDark, M.Sandstone)
		-- the heavy palm-wood door leaves, swung open, with iron studs
		box(f, V(0.6, 9, 3.4), CFrame.new(p + V(sx * 3.2, 4.5, D / 2 - 2.9)), wood, M.WoodPlanks)
		for y = 1.5, 8, 2 do
			ball(f, 0.25, p + V(sx * 2.85, y, D / 2 - 2.9), C(60, 55, 50), M.Metal)
		end
	end
	box(f, V(13, 4, 3.4), CFrame.new(p + V(0, 11, D / 2 + 0.4)), mudDark, M.Sandstone)
	-- the spearhead from 1902, still stuck in the door frame
	local tip = box(f, V(0.25, 0.5, 1.4), CFrame.new(p + V(3.6, 6, D / 2 + 2.3)) * CFrame.Angles(math.rad(-20), math.rad(15), 0), C(70, 70, 75), M.Metal)
	label(tip, "🗡️ A spearhead from 1902 is still stuck in this door frame!", 2, C(255, 230, 180), 14, 2)
	-- round tapering corner towers
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local tp = p + V(sx * W / 2, 0, sz * D / 2)
			for i = 0, 4 do
				vcyl(f, 5, 11 - i * 0.7, tp + V(0, 2.5 + i * 5, 0), (i % 2 == 0) and mud or mud:Lerp(mudDark, 0.4), M.Sandstone)
			end
			for a = 0, 330, 30 do
				local r = math.rad(a)
				wedge(f, V(0.8, 1.8, 1.2), CFrame.new(tp + V(math.cos(r) * 3.6, 26, math.sin(r) * 3.6)) * CFrame.Angles(0, -r, 0), mud, M.Sandstone)
			end
			for i = 1, 3 do
				box(f, V(0.6, 1.8, 0.2), CFrame.new(tp + V(0, 6 + i * 5, sz * 5.3)), C(40, 30, 25), SMOOTH)
			end
		end
	end
	-- tall square watchtower inside
	box(f, V(12, 30, 12), CFrame.new(p + V(-14, 15, -10)), mud, M.Sandstone)
	crenels(CFrame.new(p + V(-14, 30, -4)), 12)
	crenels(CFrame.new(p + V(-14, 30, -16)), 12)
	for y = 8, 26, 6 do
		box(f, V(1.4, 2, 0.2), CFrame.new(p + V(-14, y, -3.9)), C(40, 30, 25), SMOOTH)
	end
	-- courtyard: sand floor, palms, a well
	box(f, V(W - 3, 0.3, D - 3), CFrame.new(p + V(0, 0.15 + LIFT, 0)), C(205, 170, 120), M.Sand, { CanCollide = false })
	vcyl(f, 2, 5, p + V(12, 1, 6), mudDark, M.Sandstone)
	palm(f, p + V(18, 0, -12))
	palm(f, p + V(-20, 0, 14))
	sign(f, "🏰 AL MASMAK FORTRESS", CFrame.new(p + V(0, 15, D / 2 + 2)) * CFrame.Angles(0, math.rad(180), 0), V(14, 2.4, 0.4), C(95, 70, 45), C(255, 230, 170))
end

-- mosque: prayer hall, big dome, two slender minarets (decorative, part of the skyline)
local function mosque(f, p)
	local white, dome, trim = C(244, 242, 236), C(225, 225, 220), C(190, 165, 110)
	box(f, V(44, 13, 30), CFrame.new(p + V(0, 6.5, 0)), white, M.Marble)
	box(f, V(46, 1, 32), CFrame.new(p + V(0, 13.5, 0)), trim, M.Marble)
	for x = -18, 18, 6 do
		box(f, V(3, 6, 0.3), CFrame.new(p + V(x, 6, 15.1)), C(60, 90, 100), M.Glass)
		local a = box(f, V(0.3, 3, 3), CFrame.new(p + V(x, 9, 15.1)) * CFrame.Angles(0, math.rad(90), 0), C(60, 90, 100), M.Glass)
		a.Shape = Enum.PartType.Cylinder
	end
	vcyl(f, 5, 18, p + V(0, 16, 0), white, M.Marble)
	ball(f, 18, p + V(0, 18.5, 0), dome, M.Marble)
	vcyl(f, 3, 0.4, p + V(0, 29, 0), trim, M.Metal)
	ball(f, 0.9, p + V(0, 30.8, 0), trim, M.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		local mp = p + V(sx * 26, 0, 12)
		vcyl(f, 40, 4, mp + V(0, 20, 0), white, M.Marble)
		vcyl(f, 1, 5.6, mp + V(0, 30, 0), trim, M.Marble)
		vcyl(f, 6, 3.2, mp + V(0, 43, 0), white, M.Marble)
		ball(f, 3.4, mp + V(0, 46.4, 0), dome, M.Marble)
		vcyl(f, 2.4, 0.3, mp + V(0, 48.8, 0), trim, M.Metal)
	end
	-- courtyard with palms
	box(f, V(50, 0.3, 22), CFrame.new(p + V(0, 0.15 + LIFT, 27)), C(235, 230, 220), M.Marble, { CanCollide = false })
	for _, x in ipairs({ -20, 20 }) do
		palm(f, p + V(x, 0, 34))
	end
end

-- Arabic coffee pot (dallah)
local function dallah(f, p, s)
	s = s or 1
	local brass = C(200, 160, 70)
	vcyl(f, 0.9 * s, 1.3 * s, p + V(0, 0.45 * s, 0), brass, M.Metal)
	ball(f, 1.2 * s, p + V(0, 1.2 * s, 0), brass, M.Metal)
	vcyl(f, 0.7 * s, 0.6 * s, p + V(0, 1.9 * s, 0), brass, M.Metal)
	box(f, V(0.18, 0.18, 1) * s, CFrame.new(p + V(0, 1.4 * s, -0.8 * s)) * CFrame.Angles(math.rad(-35), 0, 0), brass, M.Metal)
	box(f, V(0.12, 0.9, 0.12) * s, CFrame.new(p + V(0, 1.4 * s, 0.7 * s)), brass, M.Metal)
end

------------------------------------------------------------------
-- CAMELS 🐪: a one-humped Arabian camel (dromedary) with a real face, and a saddle you can ride.
-- cf = the ground under the hump, head towards -Z.
-- rig = true builds it for riding: the legs (hip + knee) and the neck hang on Motor6D joints,
-- so every player's screen can make it walk (see Camels.lua).
------------------------------------------------------------------
local CAMEL_S = 0.78 -- overall size (the model is drawn in "camel units" and scaled by this)
local CAMEL_SEAT = 11.12 -- top of the saddle, in camel units
local SADDLE_COLORS = {
	{ C(170, 30, 40), C(230, 185, 60) }, { C(30, 70, 140), C(235, 190, 70) },
	{ C(120, 30, 90), C(240, 200, 90) }, { C(20, 110, 90), C(235, 120, 40) },
}
function WB.buildCamel(cf, opts)
	opts = opts or {}
	local S = CAMEL_S
	local m = Instance.new("Model")
	m.Name = "Camel"
	local fur, furDark, furLight = C(196, 154, 102), C(158, 116, 70), C(214, 182, 138)
	local dark, lip = C(38, 28, 22), C(168, 128, 90)
	local groups = {} -- group name -> parts (each group turns on one joint)
	local function P(size, lcf, color, group, shape)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = opts.rig ~= true
		p.CanTouch = false
		p.Size = size * S
		p.CFrame = cf * CFrame.new(lcf.Position * S) * lcf.Rotation
		p.Color = color
		p.Material = M.SmoothPlastic
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if shape == "box" then
			-- plain block
		elseif shape == "ball" then
			p.Shape = Enum.PartType.Ball
		else
			local mesh = Instance.new("SpecialMesh") -- smooth ellipsoid: fur, muscles, lips
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		p.Parent = m
		group = group or "body"
		groups[group] = groups[group] or {}
		table.insert(groups[group], p)
		return p
	end
	local function at(x, y, z, rx)
		return CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx or 0), 0, 0)
	end

	-- BODY: deep chest, barrel, slim rump, one big hump
	local body = P(V(3.5, 3.4, 7.2), at(0, 7.0, 0.1), fur)
	P(V(3.0, 3.3, 3.0), at(0, 6.6, -2.7), fur)
	P(V(3.0, 3.1, 3.0), at(0, 7.1, 2.9), fur)
	P(V(2.8, 3.2, 3.6), at(0, 8.8, 0), fur) -- the hump
	P(V(2.0, 1.2, 2.7), at(0, 10.0, 0), furDark) -- shaggy darker fur on top of the hump
	P(V(1.2, 0.5, 1.4), at(0, 4.95, -2.4), dark) -- the chest pad camels kneel on
	P(V(0.25, 2.4, 0.25), at(0, 6.2, 4.35, 10), fur, "body", "box") -- tail
	P(V(0.45, 0.9, 0.4), at(0, 4.9, 4.55), dark) -- tail tuft

	-- NECK: dips forward and down from the chest, then curves up (the S-shape of a real camel)
	P(V(1.6, 1.8, 3.0), at(0, 7.2, -4.4, -25), fur, "neck")
	P(V(0.9, 1.0, 2.4), at(0, 6.3, -4.6, -25), furDark, "neck") -- shaggy throat fur
	P(V(1.3, 1.4, 2.6), at(0, 7.0, -6.3, 20), fur, "neck")
	P(V(1.15, 1.2, 2.6), at(0, 8.2, -7.5, 65), fur, "neck")
	P(V(1.05, 1.1, 1.6), at(0, 9.3, -8.0, 80), fur, "neck")

	-- HEAD (slightly nose-down): long face, soft muzzle, split upper lip, heavy-lidded eyes
	local H = CFrame.new(0, 10.0, -8.7) * CFrame.Angles(math.rad(-10), 0, 0)
	local function head(size, x, y, z, color, rx, ry, rz, shape)
		return P(size, H * CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0)), color, "neck", shape)
	end
	head(V(1.5, 1.45, 2.2), 0, 0, 0, fur) -- skull
	head(V(1.2, 1.1, 2.2), 0, -0.35, -1.55, furLight) -- long muzzle
	head(V(0.95, 0.6, 1.5), 0, -0.85, -1.2, furLight) -- chin and jaw
	for _, s in ipairs({ -1, 1 }) do
		head(V(0.55, 0.55, 0.75), s * 0.29, -0.72, -2.55, lip) -- the split upper lip
		head(V(0.09, 0.42, 0.16), s * 0.33, -0.12, -2.55, dark, 0, 0, s * 25, "box") -- slit nostrils
		head(V(0.44, 0.44, 0.44), s * 0.7, 0.22, -0.4, C(28, 18, 12), 0, 0, 0, "ball") -- big dark eyes
		head(V(0.12, 0.12, 0.12), s * 0.88, 0.3, -0.52, C(240, 240, 240), 0, 0, 0, "ball") -- a glint
		head(V(0.55, 0.32, 0.85), s * 0.7, 0.5, -0.38, furDark) -- heavy brow / eyelid
		head(V(0.04, 0.1, 0.6), s * 0.86, 0.36, -0.42, dark, 0, 0, 0, "box") -- long eyelashes
		head(V(0.32, 0.65, 0.42), s * 0.55, 0.8, 0.55, fur, -35, 0, s * 20) -- small round ears
		head(V(0.15, 0.3, 0.2), s * 0.58, 0.82, 0.48, dark, -35, 0, s * 20) -- inside of the ear
	end
	head(V(0.85, 0.45, 1.2), 0, -1.08, -2.05, lip, 8) -- droopy lower lip
	head(V(0.95, 0.4, 1.0), 0, 0.75, 0.15, furDark) -- tuft on top of the head

	-- LEGS: thick upper leg, knobbly knee with a callus, thin lower leg, wide padded foot
	local legs = {
		{ "FL", -1.0, 6.2, -2.6, false }, { "FR", 1.0, 6.2, -2.6, false },
		{ "HL", -1.05, 6.4, 2.8, true }, { "HR", 1.05, 6.4, 2.8, true },
	}
	local joints = {}
	for _, L in ipairs(legs) do
		local name, x, hy, z, hind = L[1], L[2], L[3], L[4], L[5]
		local ky = hy - 3.0
		if hind then
			P(V(1.5, 3.8, 2.0), at(x, hy - 1.2, z + 0.1), fur, name .. "up")
		else
			P(V(1.15, 3.6, 1.35), at(x, hy - 1.4, z), fur, name .. "up")
		end
		P(V(0.8, 0.8, 0.8), at(x, ky, z), furDark, name .. "low", "ball") -- knee callus
		local lowLen = ky - 0.4
		P(V(0.6, lowLen, 0.62), at(x, ky - lowLen / 2, z), fur, name .. "low")
		P(V(0.6, 0.6, 0.6), at(x, 0.55, z), furDark, name .. "low", "ball")
		P(V(1.3, 0.5, 1.6), at(x, 0.25, z - 0.2), furLight, name .. "low") -- soft foot pad
		P(V(0.06, 0.3, 0.7), at(x, 0.3, z - 0.75), dark, name .. "low", "box") -- the split between the two toes
		joints[name .. "up"] = { parent = "body", pivot = CFrame.new(x, hy, z) }
		joints[name .. "low"] = { parent = name .. "up", pivot = CFrame.new(x, ky, z) }
	end
	joints.neck = { parent = "body", pivot = CFrame.new(0, 7.4, -3.2) }

	-- SADDLE: a colourful blanket over the hump, a leather seat with front and back posts, tassels,
	-- and a matching halter with a rope rein
	local seatAt
	if opts.saddle ~= false then
		local sc = SADDLE_COLORS[opts.style or rng:NextInteger(1, #SADDLE_COLORS)]
		P(V(3.3, 2.6, 4.2), at(0, 9.6, 0), sc[1])
		P(V(3.35, 0.35, 4.25), at(0, 8.75, 0), sc[2]) -- gold trim along the edge
		for i = -2, 2 do
			for _, s in ipairs({ -1, 1 }) do
				P(V(0.35, 0.6, 0.35), at(s * 1.72, 8.25, i * 0.8), ({ C(230, 50, 50), sc[2], C(40, 120, 200) })[(i + 3) % 3 + 1]) -- tassels
			end
		end
		P(V(1.8, 0.35, 2.0), at(0, 10.95, 0), C(110, 65, 35), "body", "box") -- leather seat
		for _, zz in ipairs({ -1.05, 1.05 }) do
			P(V(0.3, 1.0, 0.3), at(0, 11.6, zz), C(120, 80, 45), "body", "box")
			P(V(0.45, 0.45, 0.45), at(0, 12.15, zz), sc[2], "body", "ball")
		end
		seatAt = at(0, CAMEL_SEAT, 0)
		-- halter on the face
		head(V(1.25, 0.16, 0.3), 0, 0.2, -1.45, sc[1], 0, 0, 0, "box")
		for _, s in ipairs({ -1, 1 }) do
			head(V(0.1, 0.95, 0.3), s * 0.62, -0.3, -1.45, sc[1], 0, 0, 0, "box")
			head(V(0.1, 1.3, 0.25), s * 0.72, 0.1, -0.2, sc[1], 0, 0, 0, "box")
		end
		head(V(0.22, 0.22, 0.22), 0.66, -0.75, -1.45, sc[2], 0, 0, 0, "ball")
	end
	m:SetAttribute("RiderHeight", CAMEL_SEAT * S + 1.4)

	-- pivot at the ground under the hump
	local root = Instance.new("Part")
	root.Name = "CamelRoot"
	root.Anchored = true
	root.CanCollide, root.CanQuery, root.CanTouch = false, false, false
	root.Transparency = 1
	root.Size = V(1, 1, 1)
	root.CFrame = cf
	root.Parent = m
	m.PrimaryPart = root
	body.Name = "Body"

	-- the rein: a rope from the halter to the front saddle post
	if seatAt then
		local a0 = Instance.new("Attachment")
		a0.Parent = groups.neck[#groups.neck]
		local a1 = Instance.new("Attachment")
		a1.Parent = body
		a0.WorldPosition = (cf * CFrame.new((H * CFrame.new(0.66, -0.75, -1.45)).Position * S)).Position
		a1.WorldPosition = (cf * CFrame.new(V(0, 11.8, -1.05) * S)).Position
		local rein = Instance.new("Beam")
		rein.Attachment0, rein.Attachment1 = a0, a1
		rein.Width0, rein.Width1 = 0.12, 0.12
		rein.Color = ColorSequence.new(C(120, 85, 50))
		rein.FaceCamera = true
		rein.CurveSize0, rein.CurveSize1 = -1.2, 0.8
		rein.Parent = body
	end

	if opts.rig then
		-- every group hangs on its own invisible joint part; body parts weld to the root
		local jparts = { body = root }
		local order = { "neck", "FLup", "FRup", "HLup", "HRup", "FLlow", "FRlow", "HLlow", "HRlow" }
		for _, g in ipairs(order) do
			local j = Instance.new("Part")
			j.Name = "J_" .. g
			j.Anchored = true
			j.CanCollide, j.CanQuery, j.CanTouch = false, false, false
			j.Transparency = 1
			j.Size = V(0.2, 0.2, 0.2)
			j.CFrame = cf * CFrame.new(joints[g].pivot.Position * S)
			j.Parent = m
			jparts[g] = j
		end
		for g, list in pairs(groups) do
			local base = jparts[g] or root
			for _, p in ipairs(list) do
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = base, p
				w.Parent = p
			end
		end
		for _, g in ipairs(order) do
			local mo = Instance.new("Motor6D")
			mo.Name = g
			mo.Part0 = jparts[joints[g].parent]
			mo.Part1 = jparts[g]
			mo.C0 = mo.Part0.CFrame:ToObjectSpace(jparts[g].CFrame)
			mo.C1 = CFrame.new()
			mo.Parent = jparts[g]
		end
	end
	return m
end

-- a camel standing in the world; saddled ones can be ridden (prompt on the body)
WB.camels = {}
local function camel(f, cf, saddle)
	local y = groundY(cf.Position)
	cf = CFrame.new(cf.Position.X, y, cf.Position.Z) * cf.Rotation
	local m = WB.buildCamel(cf, { saddle = saddle })
	m.Parent = f
	if saddle then
		local id = f.Name .. "_" .. (#WB.camels + 1)
		table.insert(WB.camels, { id = id, zone = f.Name, model = m, folder = f })
		local pp = prompt(m.Body, "Ride the camel 🐪", "Hop on and walk through the desert", "rideCamel", id)
		pp.MaxActivationDistance = 14
		pp.UIOffset = Vector2.new(0, 40)
	end
	return m
end

-- Bedouin tent camp in the red dunes
local function desertCamp(f, p)
	local black, rug = C(35, 30, 28), C(160, 35, 40)
	for _, x in ipairs({ -8, 0, 8 }) do
		for _, zz in ipairs({ -5, 5 }) do
			vcyl(f, x == 0 and 7 or 5, 0.4, p + V(x, (x == 0 and 3.5 or 2.5), zz), C(110, 85, 60), M.Wood)
		end
	end
	wedge(f, V(18, 2.5, 5.4), CFrame.new(p + V(0, 6.2, -2.7)), black, M.Fabric)
	wedge(f, V(18, 2.5, 5.4), CFrame.new(p + V(0, 6.2, 2.7)) * CFrame.Angles(0, math.rad(180), 0), black, M.Fabric)
	box(f, V(18, 4.6, 0.3), CFrame.new(p + V(0, 2.4, -5.2)), black, M.Fabric)
	box(f, V(16, 0.15, 9), CFrame.new(p + V(0, 0.4, 0)), rug, M.Fabric, { CanCollide = false })
	for x = -6, 6, 3 do
		box(f, V(2.4, 0.8, 1.4), CFrame.new(p + V(x, 0.8, -3.8)), pick({ C(200, 60, 50), C(60, 80, 140), C(220, 180, 70) }), M.Fabric)
		box(f, V(2.2, 1.8, 0.6), CFrame.new(p + V(x, 1.6, -4.5)), pick({ C(200, 60, 50), C(60, 80, 140), C(220, 180, 70) }), M.Fabric)
	end
	-- fire pit with coffee pots
	local fp = p + V(0, 0, 9)
	for a = 0, 330, 30 do
		local r = math.rad(a)
		ball(f, 0.9, fp + V(math.cos(r) * 2, 0.4, math.sin(r) * 2), C(90, 85, 80), M.Slate)
	end
	local fire = box(f, V(1.4, 1.4, 1.4), CFrame.new(fp + V(0, 0.8, 0)) * CFrame.Angles(0, 0.7, 0), C(255, 140, 40), M.Neon)
	local fl = Instance.new("Fire")
	fl.Size = 3
	fl.Heat = 4
	fl.Parent = fire
	local pl = Instance.new("PointLight")
	pl.Color = C(255, 160, 80)
	pl.Range = 18
	pl.Parent = fire
	dallah(f, fp + V(2.6, 0, 1), 1)
	dallah(f, fp + V(-2.4, 0, 1.4), 0.8)
	camel(f, CFrame.new(p + V(16, 0, 4)) * CFrame.Angles(0, math.rad(70), 0), true)
	camel(f, CFrame.new(p + V(20, 0, -6)) * CFrame.Angles(0, math.rad(100), 0), true)
	addPerson({ zone = "saudi", cf = CFrame.lookAt(fp + V(-3, 0.4, -2), fp) })
	addPerson({ zone = "saudi", cf = CFrame.lookAt(fp + V(3, 0.4, -2.5), fp), wave = true })
end

-- covered souq street: stalls with spices, dates, perfume and carpets under lantern strings
local function souq(f, p)
	local roof = C(200, 170, 120)
	box(f, V(18, 0.4, 60), CFrame.new(p + V(0, 0.1 + LIFT, 0)), C(210, 190, 150), M.Pavement, { CanCollide = false })
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(6, 10, 60), CFrame.new(p + V(sx * 12, 5, 0)), C(205, 175, 130), M.Sandstone)
		for zz = -24, 24, 8 do
			local stall = p + V(sx * 7.5, 0, zz)
			box(f, V(3, 2.6, 6), CFrame.new(stall + V(0, 1.3, 0)), C(120, 85, 55), M.Wood)
			box(f, V(4, 0.3, 7), CFrame.new(stall + V(sx * 0.2, 7, 0)) * CFrame.Angles(0, 0, math.rad(sx * 12)), pick({ C(180, 40, 40), C(40, 90, 140), C(200, 150, 40), C(40, 110, 70) }), M.Fabric)
			local kind = rng:NextInteger(1, 4)
			for k = -2, 2 do
				local gp = stall + V(0, 2.9, k * 1.1)
				if kind == 1 then -- spice cones
					cone(f, gp, 1, 1.2, 3, pick({ C(200, 90, 30), C(230, 180, 40), C(150, 40, 30), C(90, 110, 40) }))
				elseif kind == 2 then -- dates
					ball(f, 0.9, gp + V(0, 0.2, 0), C(100, 55, 25), M.Fabric)
				elseif kind == 3 then -- perfume bottles
					vcyl(f, 0.9, 0.4, gp + V(0, 0.45, 0), pick({ C(200, 160, 60), C(150, 40, 120), C(40, 120, 160) }), M.Glass)
				else -- rolled carpets
					local rc = box(f, V(2.6, 0.6, 0.6), CFrame.new(gp + V(0, 0.3, 0)) * CFrame.Angles(0, math.rad(90), 0), pick({ C(150, 30, 40), C(40, 60, 120), C(180, 120, 50) }), M.Fabric)
					rc.Shape = Enum.PartType.Cylinder
				end
			end
			addPerson({ zone = "saudi", cf = CFrame.lookAt(stall + V(sx * 2.4, 0.4, 0), stall + V(-sx * 5, 0.4, 0)) })
		end
	end
	-- arched roof beams and hanging lanterns
	for zz = -28, 28, 7 do
		box(f, V(19, 1, 1), CFrame.new(p + V(0, 10.5, zz)), roof, M.Sandstone)
		local lan = box(f, V(0.8, 1.2, 0.8), CFrame.new(p + V(0, 8.6, zz)), C(255, 190, 90), M.Neon)
		box(f, V(0.08, 1.3, 0.08), CFrame.new(p + V(0, 9.8, zz)), C(40, 40, 40), M.Metal)
		local l = Instance.new("PointLight")
		l.Range = 12
		l.Color = C(255, 190, 110)
		l.Parent = lan
	end
	for zz = -26, 26, 3.4 do
		box(f, V(17, 0.2, 2.6), CFrame.new(p + V(0, 11.2, zz)), C(190, 160, 110), M.Fabric, { Transparency = 0.15 })
	end
	sign(f, "🏺 SOUQ AL-TAMR", CFrame.new(p + V(0, 12.6, 30.4)) * CFrame.Angles(0, math.rad(180), 0), V(16, 2.6, 0.4), C(95, 70, 45), C(255, 220, 140))
	addPerson({ zone = "saudi", path = { p + V(-2, 0, 30), p + V(-2, 0, -30), p + V(2, 0, -30), p + V(2, 0, 30) }, minY = p.Y - 20 })
	addPerson({ zone = "saudi", path = { p + V(2, 0, -30), p + V(2, 0, 30), p + V(-2, 0, 30) }, minY = p.Y - 20 })
end

local function buildSaudi(z, catalog)
	baseZone(z, M.Sand)
	local o, f = z.origin, z.folder
	pcall(function()
		Terrain:SetMaterialColor(M.Sandstone, C(206, 128, 72)) -- Arabian red sand (only used out here)
	end)
	local c = o + V(0, 0, -150)
	local gold, navy = C(250, 200, 40), C(20, 40, 110)
	stadium(z, c, {
		name = "Riyadh Falcons Arena", sign = "🦅 RIYADH FALCONS ARENA", signBg = navy, signFg = gold,
		seats = { gold, navy, gold }, facade = C(210, 200, 185), roof = C(245, 245, 248), led = C(255, 190, 30),
		fans = { gold, gold, navy, C(255, 255, 255) }, ribbons = true, snack = "saudi",
		teamA = { name = "RIYADH", shirt = gold, sleeves = gold, shorts = navy, socks = gold, gk = C(40, 190, 90) },
		teamB = { name = "JEDDAH", shirt = C(30, 140, 90), sleeves = C(255, 255, 255), shorts = C(255, 255, 255), socks = C(30, 140, 90), gk = C(240, 120, 30) },
	})
	local riyStars = {}
	for _, star in ipairs(catalog.STARS) do
		if star.club == "riyadh" then
			table.insert(riyStars, star)
		end
	end
	stadiumPosters(z, c, { shirt = gold, sleeves = gold, shorts = navy, socks = gold, gk = C(40, 190, 90) }, riyStars, "RIYADH")
	for i, star in ipairs(riyStars) do
		local npc = WB.npc(f, "⭐ " .. star.name .. " #" .. star.number, CFrame.new(c + V(-48, 0.4, -24 + i * 9)) * CFrame.Angles(0, math.rad(-90), 0), {
			shirt = gold, pants = navy, skin = star.skin,
		})
		WB.stars[star.name] = npc
		label(npc.PrimaryPart, star.role, 5.5, gold, 10, 1.5)
		prompt(npc.PrimaryPart, "Meet & Selfie 📸", star.name, "meetStar", star.name)
	end
	for k = 1, 4 do
		local fp = c + V(-49, 0.4, 20 + k * 3.2)
		addPerson({ zone = z.id, cf = CFrame.lookAt(fp, c + V(-48, 0.4, 0)), wave = k == 1 })
	end

	-- skyline landmark, fort, mosque, souq
	local T = skyArchTower(f, o + V(230, 0, -235))
	WB.lifts = WB.lifts or {}
	WB.lifts.skyarch = { zone = "saudi", heights = T.heights, spots = T.spots, names = { [0] = "the ground", [1] = "the KINGDOM CENTRE SKY BRIDGE" } }
	local tp = T.p
	local lb = box(f, V(5, 7, 2.5), CFrame.new(tp + V(-8, 3.5, 37)), C(60, 60, 70), M.Metal)
	label(lb, "🛗 Lift to the Kingdom Centre SKY BRIDGE (300 m)", 5, C(200, 180, 255), 14, 2)
	local pp = prompt(lb, "🛗 Lift to the SKY BRIDGE", "Kingdom Centre", "towerLift", "skyarch:0:1")
	local db = box(f, V(2.5, 4, 1.2), CFrame.new(V(tp.X + 6, T.y[1] + 2, tp.Z - 2.5)), C(60, 60, 70), M.Metal)
	prompt(db, "🛗 Down to the ground", "Kingdom Centre", "towerLift", "skyarch:1:0")
	addPerson({ zone = z.id, cf = CFrame.lookAt(V(tp.X + 2, T.y[1] + 0.4, tp.Z + 2.5), V(tp.X + 2, T.y[1], tp.Z + 60)) })
	addPerson({ zone = z.id, cf = CFrame.lookAt(V(tp.X - 10, T.y[1] + 0.4, tp.Z - 2.5), V(tp.X - 10, T.y[1], tp.Z - 60)), wave = true })

	mudFort(f, o + V(-230, 0, -235))
	mosque(f, o + V(-230, 0, -75))
	souq(f, o + V(150, 0, -50))
	-- falconer with his falcon on a glove, and coffee sellers near the airport road
	local fal = o + V(-205, 0, -190)
	addPerson({ zone = z.id, cf = CFrame.lookAt(fal + V(0, 0.4, 0), fal + V(0, 0.4, 20)) })
	box(f, V(0.4, 4, 0.4), CFrame.new(fal + V(3, 2, 2)), C(110, 85, 60), M.Wood)
	box(f, V(1.6, 0.3, 0.3), CFrame.new(fal + V(3, 4.1, 2)), C(110, 85, 60), M.Wood)
	ball(f, 1, fal + V(3, 4.9, 2), C(150, 120, 90), M.Fabric)
	ball(f, 0.6, fal + V(3, 5.6, 1.8), C(120, 95, 70), M.Fabric)
	box(f, V(0.4, 0.35, 0.3), CFrame.new(fal + V(3, 6, 1.4)), C(150, 40, 40), M.Leather)
	for i, x in ipairs({ -115, 115 }) do
		dallah(f, o + V(x, 0, 135), 1.4)
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(x + 3, 0.4, 135), o + V(x + 3, 0.4, 160)), wave = i == 1 })
	end

	cityGrid(z, {
		style = "riyadh",
		walkers = 12,
		trafficLines = 8,
		reserved = { R(-102, -275, 102, -26), R(168, -300, 292, -168), R(-292, -292, -168, -176), R(-262, -112, -198, -24), R(130, -84, 170, -16), R(400, -900, 900, 124),
			R(-208, 12, -122, 98), R(232, -98, 318, -12), R(12, 12, 208, 98, M.Grass) },
	})
	-- RED DUNES east of the city with a Bedouin camp and a camel caravan (after the city ground is laid)
	fillRect(z, 420, -1450, 1450, 1450, M.Sandstone)
	local function redOk(x, zz)
		return x > 540 and (V(x, 0, zz) - V(500, 0, -20)).Magnitude > 130 and (V(x, 0, zz) - V(545, 0, 50)).Magnitude > 70
	end
	dunefield(z, 455, -1450, 1450, 1450, 65, M.Sandstone, redOk, -0.6)
	desertScatter(z, 455, -1450, 1450, 1450, 100, redOk)
	desertCamp(f, o + V(470, 0, -60))
	for i = 0, 4 do
		camel(f, CFrame.new(o + V(520 + i * 12, 0, 60 - i * 3)) * CFrame.Angles(0, math.rad(-80), 0), true)
	end
	-- Diriyah, museums, towers, parks, the waterfall and the boulevards
	for _, nb in ipairs({ "riyDiriyah", "riyMuseum", "riyMasmak", "riyFaisaliah", "riyPark", "riyNamar", "riyBoulevard" }) do
		local okR, errR = pcall(WB[nb], z)
		if not okR then
			warn("[WorldBuilder] " .. nb .. " failed: " .. tostring(errR))
		end
	end
end

---------------- RIYADH: Diriyah, museums, towers, parks and the boulevards ----------------
-- Najdi mud-brick building: a solid block with triangle battlements, white trim, palm-beam ends and
-- triangle windows. cf = ground centre, LookVector = the front.
WB.najdiBlock = function(f, cf, w, d, h, col, opts)
	opts = opts or {}
	local nc = { CanCollide = false }
	local trim = opts.trim or C(236, 226, 205)
	box(f, V(w, h, d), cf * CFrame.new(0, h / 2, 0), col, M.Sandstone)
	box(f, V(w + 0.3, 0.6, d + 0.3), cf * CFrame.new(0, h - 0.8, 0), trim, M.Concrete, nc)
	local step = opts.crenStep or 3.2
	for _, side in ipairs({ { w, d / 2, 0 }, { w, -d / 2, 0 }, { d, w / 2, 1 }, { d, -w / 2, 1 } }) do
		local len, off, rot = side[1], side[2], side[3]
		for x = -len / 2 + step / 2, len / 2 - step / 2 + 0.01, step do
			local pcf = (rot == 0) and CFrame.new(x, h, off) or CFrame.new(off, h, x) * CFrame.Angles(0, math.pi / 2, 0)
			box(f, V(1.5, 1.5, 0.9), cf * pcf * CFrame.Angles(0, 0, math.pi / 4), col, M.Sandstone, nc)
		end
	end
	if not opts.plain then
		for x = -w / 2 + 3, w / 2 - 3, 4.5 do
			box(f, V(0.45, 0.45, 1.2), cf * CFrame.new(x, h - 2.2, -d / 2 - 0.4), C(95, 70, 45), M.Wood, nc)
			if h > 8 then
				box(f, V(0.9, 0.9, 0.2), cf * CFrame.new(x + 2.2, h - 4.6, -d / 2 - 0.05) * CFrame.Angles(0, 0, math.pi / 4), C(45, 32, 24), SMOOTH, nc)
			end
		end
		box(f, V(math.min(4, w * 0.3), 6, 0.3), cf * CFrame.new(0, 3, -d / 2 - 0.1), C(95, 70, 45), M.WoodPlanks, nc)
	end
end
-- a tapering Najdi watchtower
WB.najdiTower = function(f, pos, b, h, col)
	local nc = { CanCollide = false }
	local n = 4
	for i = 0, n - 1 do
		local w = b * (1 - i * 0.09)
		box(f, V(w, h / n, w), CFrame.new(pos + V(0, (i + 0.5) * h / n, 0)), col, M.Sandstone)
	end
	local tw = b * (1 - (n - 1) * 0.09)
	for _, sz in ipairs({ -1, 1 }) do
		for x = -tw / 2 + 1, tw / 2 - 1 + 0.01, 2.2 do
			box(f, V(1.3, 1.3, 0.8), CFrame.new(pos + V(x, h, sz * tw / 2)) * CFrame.Angles(0, 0, math.pi / 4), col, M.Sandstone, nc)
			box(f, V(0.8, 1.3, 1.3), CFrame.new(pos + V(sz * tw / 2, h, x)) * CFrame.Angles(math.pi / 4, 0, 0), col, M.Sandstone, nc)
		end
	end
	for k = 1, n - 1 do
		box(f, V(0.7, 0.7, 0.2), CFrame.new(pos + V(0, k * h / n + 1.5, -b * (1 - k * 0.09) / 2 - 0.05)) * CFrame.Angles(0, 0, math.pi / 4), C(45, 32, 24), SMOOTH, nc)
	end
end

WB.NAJDI_DISHES = {
	{ "bowl", C(220, 150, 60) }, -- kabsa
	{ "bowl", C(245, 240, 225) }, -- saleeg
	{ "slice", C(220, 170, 90) }, -- mutabbaq
	{ "cup", C(200, 170, 90) }, -- saudi coffee
	{ "round", C(100, 55, 25) }, -- dates
}

-- DIRIYAH: the green valley of Wadi Hanifah, the mud-brick old town of AT-TURAIF on the west bank
-- and BUJAIRI TERRACE (restaurants and cafés) with AL BUJAIRI HERITAGE PARK on the east bank
WB.riyDiriyah = function(z)
	local o = z.origin
	local f = folder("Diriyah", z.folder)
	local nc = { CanCollide = false }
	local mud, mud2, mud3 = C(184, 134, 88), C(196, 150, 104), C(170, 122, 80)
	local X1, X2, ZA, ZB = -818, -762, -620, -60
	-- WADI HANIFAH: a valley with a stream, palm groves and paths
	fillRect(z, X1, ZA, X2, ZB, M.Air, 10)
	Terrain:FillBlock(CFrame.new(o + V((X1 + X2) / 2, -14, (ZA + ZB) / 2)), V(X2 - X1, 8, ZB - ZA), M.Ground)
	Terrain:FillBlock(CFrame.new(o + V((X1 + X2) / 2, -11, (ZA + ZB) / 2)), V(X2 - X1, 2, ZB - ZA), M.Grass)
	for _, ex in ipairs({ X1 - 2, X2 + 2 }) do
		Terrain:FillBlock(CFrame.new(o + V(ex, -5, (ZA + ZB) / 2)), V(4, 10, ZB - ZA), M.Rock)
	end
	Terrain:FillBlock(CFrame.new(o + V(-790, -12, (ZA + ZB) / 2)), V(12, 4, ZB - ZA), M.Air)
	Terrain:FillBlock(CFrame.new(o + V(-790, -12.4, (ZA + ZB) / 2)), V(12, 3.2, ZB - ZA), M.Water)
	for zz = ZA + 14, ZB - 14, 26 do
		palm(f, o + V(-810, -10, zz))
		palm(f, o + V(-770, -10, zz + 13))
	end
	for zz = ZA + 30, ZB - 30, 60 do
		box(f, V(4, 0.3, 40), CFrame.new(o + V(-776, -9.8, zz)), C(200, 170, 120), M.Pavement, nc)
	end
	-- stairs down into the valley and the footbridge across
	for _, zs in ipairs({ -470, -250 }) do
		wedge(f, V(6, 10, 20), CFrame.new(o + V(X2 - 10, -5, zs)) * CFrame.Angles(0, math.pi / 2, 0), mud3, M.Sandstone)
		wedge(f, V(6, 10, 20), CFrame.new(o + V(X1 + 10, -5, zs)) * CFrame.Angles(0, -math.pi / 2, 0), mud3, M.Sandstone)
	end
	box(f, V(X2 - X1 + 8, 0.8, 7), CFrame.new(o + V((X1 + X2) / 2, 0.2, -360)), C(150, 110, 70), M.WoodPlanks)
	for _, sz in ipairs({ -3.3, 3.3 }) do
		box(f, V(X2 - X1 + 8, 2.6, 0.5), CFrame.new(o + V((X1 + X2) / 2, 1.9, -360 + sz)), mud2, M.Sandstone)
	end
	for _, x in ipairs({ -805, -790, -775 }) do
		box(f, V(3, 10, 3), CFrame.new(o + V(x, -5, -360)), mud3, M.Sandstone)
	end
	local ws = box(f, V(1, 1, 1), CFrame.new(o + V(-790, 3, -360)), C(0, 0, 0), M.Wood, { Transparency = 1, CanCollide = false })
	label(ws, "🌴 WADI HANIFAH · the green valley of Diriyah", 3, C(210, 255, 200), 16, 2.2)

	-- AT-TURAIF (west bank): Salwa Palace, the old mosque and lanes of mud-brick houses
	local pc = o + V(-960, 0, -380)
	local face = CFrame.lookAt(pc, pc + V(1, 0, 0)) -- looking over the wadi
	WB.najdiBlock(f, face, 56, 70, 14, mud, { plain = true })
	WB.najdiBlock(f, face * CFrame.new(0, 14, 4), 40, 50, 10, mud2, { plain = true })
	WB.najdiBlock(f, face * CFrame.new(0, 24, 8), 22, 26, 8, mud, {})
	for _, q in ipairs({ { -28, -35 }, { 28, -35 }, { -28, 35 }, { 28, 35 } }) do
		WB.najdiTower(f, (face * CFrame.new(q[1], 0, q[2])).Position, 9, 30, mud3)
	end
	for x = -24, 24, 6 do -- windows and beams on the palace front
		for _, y in ipairs({ 5, 10 }) do
			box(f, V(1, 1, 0.2), face * CFrame.new(x, y, -35.1) * CFrame.Angles(0, 0, math.pi / 4), C(45, 32, 24), SMOOTH, nc)
		end
		box(f, V(0.5, 0.5, 1.4), face * CFrame.new(x + 3, 12, -35.4), C(95, 70, 45), M.Wood, nc)
	end
	box(f, V(8, 9, 1), face * CFrame.new(0, 4.5, -35.2), C(95, 70, 45), M.WoodPlanks)
	local sp = sign(f, "🏰 SALWA PALACE · home of the first Saudi state", face * CFrame.new(0, 11, -35.6), V(26, 2.2, 0.3), C(95, 70, 45), C(255, 235, 190))
	sp.CanCollide = false
	-- the old mosque: an open courtyard and a short square minaret
	local mq = o + V(-880, 0, -490)
	for _, w in ipairs({ { V(30, 8, 1.6), V(0, 4, -12) }, { V(1.6, 8, 24), V(-15, 4, 0) }, { V(1.6, 8, 24), V(15, 4, 0) }, { V(12, 8, 1.6), V(-9, 4, 12) }, { V(12, 8, 1.6), V(9, 4, 12) } }) do
		box(f, w[1], CFrame.new(mq + w[2]), mud2, M.Sandstone)
	end
	box(f, V(28, 0.3, 22), CFrame.new(mq + V(0, LIFT + 0.15, 0)), C(215, 190, 150), M.Sand, nc)
	for x = -10, 10, 5 do
		box(f, V(1.2, 6, 1.2), CFrame.new(mq + V(x, 3, -6)), mud, M.Sandstone)
	end
	box(f, V(30, 0.8, 8), CFrame.new(mq + V(0, 6.4, -8)), mud3, M.Sandstone)
	WB.najdiTower(f, mq + V(13, 0, -10), 5, 20, mud2)
	-- the lanes of houses
	local function free(x, zz)
		return not (x > -1000 and x < -918 and zz > -430 and zz < -330) and (V(x, 0, zz) - V(-880, 0, -490)).Magnitude > 42
	end
	for x = -1060, -850, 34 do
		for zz = -540, -200, 34 do
			if free(x, zz) and math.abs(zz + 300) > 10 then
				local w, d = rng:NextNumber(16, 26), rng:NextNumber(14, 24)
				local h = rng:NextInteger(8, 15)
				local ccf = CFrame.lookAt(o + V(x, 0, zz), o + V(x, 0, zz + (zz < -300 and 1 or -1)))
				WB.najdiBlock(f, ccf, w, d, h, pick({ mud, mud2, mud3 }), {})
				if rng:NextNumber() < 0.3 then
					WB.najdiTower(f, (ccf * CFrame.new(w / 2 - 3, 0, d / 2 - 3)).Position, 6, h + 7, mud3)
				end
			end
		end
	end
	-- the visitor walkway through the old town
	box(f, V(240, 0.4, 6), CFrame.new(o + V(-946, LIFT + 0.2, -300)), C(150, 112, 75), M.WoodPlanks, nc)
	for x = -1050, -840, 30 do
		streetLamp(f, o + V(x, 0, -296), V(0, 0, -1))
	end
	local tb = box(f, V(10, 6, 0.6), CFrame.lookAt(o + V(-834, 3, -308), o + V(-800, 3, -308)), C(95, 70, 45), M.Wood)
	local _, tt = sign(f, "AT-TURAIF · UNESCO World Heritage Site\nthe first capital of the Saudi state (1744)", CFrame.lookAt(o + V(-833.6, 3.4, -308), o + V(-800, 3.4, -308)), V(9.4, 4.6, 0.2), C(240, 225, 195), C(80, 50, 30))
	tt.TextWrapped = true
	label(tb, "🏰 AT-TURAIF · old Diriyah", 6, C(255, 230, 180), 14, 2.2)
	for k = 1, 4 do
		local a, b = o + V(-840 - k * 6, 0, -300), o + V(-1060, 0, -300)
		addPerson({ zone = z.id, path = (k % 2 == 0) and { a, b } or { b, a }, minY = o.Y - 30 })
	end

	-- BUJAIRI TERRACE (east bank): restaurants and cafés looking across the wadi to At-Turaif
	local MENU, NAME = "najdi", "Bujairi Terrace · Najdi Kitchen"
	box(f, V(116, 0.4, 260), CFrame.new(o + V(-698, LIFT + 0.2, -350)), C(214, 190, 150), M.Pavement, nc)
	for i, zz in ipairs({ -450, -390, -310, -250 }) do
		local rcf = CFrame.lookAt(o + V(-668, 0, zz), o + V(-760, 0, zz))
		WB.najdiBlock(f, rcf, 34, 26, 11, (i % 2 == 0) and mud2 or C(205, 170, 125), {})
		local names = { "🍛 NAJD HOUSE", "☕ DATE PALM CAFÉ", "🍢 WADI GRILL", "🍰 SAFFRON SWEETS" }
		local s = sign(f, names[i], rcf * CFrame.new(0, 8.5, -13.4), V(18, 2.2, 0.3), C(70, 50, 35), C(255, 225, 160))
		s.CanCollide = false
		-- an arcade in front
		for x = -15, 15, 6 do
			box(f, V(1.2, 7, 1.2), rcf * CFrame.new(x, 3.5, -18), C(236, 226, 205), M.Concrete)
		end
		box(f, V(34, 1, 6), rcf * CFrame.new(0, 7.5, -16), C(236, 226, 205), M.Concrete)
	end
	-- terrace tables by the edge of the valley
	local ti = 0
	for zz = -470, -235, 15 do
		if math.abs(zz + 360) > 8 then
			for _, tx in ipairs({ -748, -730 }) do
				ti += 1
				local tp = o + V(tx, 0.4, zz)
				vcyl(f, 2.6, 0.4, tp + V(0, 1.3, 0), C(60, 50, 40), M.Wood)
				vcyl(f, 0.2, 3, tp + V(0, 2.7, 0), C(236, 226, 205), M.Concrete)
				for k, a in ipairs({ math.pi / 2, -math.pi / 2 }) do
					local cp = tp + V(math.sin(a) * 2.2, 0, math.cos(a) * 2.2)
					local cf = CFrame.lookAt(cp + V(0, 0.75, 0), tp + V(0, 0.75, 0))
					if (ti + k) % 4 == 0 then
						box(f, V(1.4, 1.5, 1.4), cf, C(150, 100, 60), M.Wood)
						WB.diner(z.id, f, cf * CFrame.new(0, 0.75, 0), tp.Y + 2.8, 1.6, WB.NAJDI_DISHES[ti % #WB.NAJDI_DISHES + 1])
					else
						WB.dineSeat(f, cf, V(1.4, 1.5, 1.4), C(150, 100, 60), M.Fabric, MENU, NAME, 2.05, 1.6)
					end
					box(f, V(1.4, 2, 0.25), cf * CFrame.new(0, 1.7, 0.6), C(120, 80, 50), M.Wood)
				end
				if ti % 3 == 0 then -- shade umbrella
					vcyl(f, 7, 0.3, tp + V(0, 3.5, 0), C(240, 240, 235), M.Metal, nc)
					vcyl(f, 0.5, 8, tp + V(0, 7, 0), C(236, 226, 205), M.Fabric, nc)
				end
			end
		end
	end
	for zz = -470, -230, 20 do
		local lan = ball(f, 1, o + V(-739, 7, zz), C(255, 190, 90), M.Neon, nc)
		vcyl(f, 6.6, 0.3, o + V(-739, 3.3, zz), C(60, 50, 40), M.Metal, nc)
		if zz % 40 == 0 then
			local l = Instance.new("PointLight")
			l.Range, l.Color = 18, C(255, 190, 110)
			l.Parent = lan
		end
	end
	for _, seg in ipairs({ { -476, -474 }, { -466, -364 }, { -356, -254 }, { -246, -224 } }) do -- low wall at the edge (gaps at the stairs and the bridge)
		if seg[2] - seg[1] > 3 then
			box(f, V(1, 3, seg[2] - seg[1]), CFrame.new(o + V(-756.5, 1.5, (seg[1] + seg[2]) / 2)), C(205, 170, 125), M.Sandstone)
		end
	end
	local bs, bt = sign(f, "✨ BUJAIRI TERRACE", CFrame.lookAt(o + V(-698, 14, -219), o + V(-698, 14, -190)), V(30, 4, 0.5), C(70, 50, 35), C(255, 220, 140))
	bt.Parent.LightInfluence = 0
	box(f, V(1, 14, 1), CFrame.new(o + V(-714, 7, -219)), C(70, 50, 35), M.Wood)
	box(f, V(1, 14, 1), CFrame.new(o + V(-682, 7, -219)), C(70, 50, 35), M.Wood)
	local hint = box(f, V(1, 1, 1), CFrame.new(o + V(-739, 4, -340)), C(0, 0, 0), M.Wood, { Transparency = 1, CanCollide = false })
	label(hint, "🍛 Sit at a table to order kabsa, jareesh, mutabbaq, Saudi coffee...", 3, C(255, 225, 150), 18, 2.2)
	snackStand(f, o + V(-700, 0, -215), o + V(-700, 0, -190), "saudi")
	addPerson({ zone = z.id, path = { o + V(-722, 0, -470), o + V(-722, 0, -230) } })
	addPerson({ zone = z.id, path = { o + V(-722, 0, -240), o + V(-722, 0, -460) } })
	-- AL BUJAIRI HERITAGE PARK: lawns, palms and a water channel
	fillRect(z, -756, -600, -640, -484, M.Grass, 2)
	box(f, V(3, 0.5, 110), CFrame.new(o + V(-698, LIFT, -542)), C(60, 130, 150), M.Glass, { Transparency = 0.2, CanCollide = false })
	box(f, V(4, 0.6, 112), CFrame.new(o + V(-698, LIFT - 0.2, -542)), C(205, 170, 125), M.Sandstone, nc)
	for zz = -592, -492, 20 do
		palm(f, o + V(-720, 0, zz))
		palm(f, o + V(-676, 0, zz + 10))
	end
	local pk = sign(f, "🌴 AL BUJAIRI HERITAGE PARK", CFrame.lookAt(o + V(-698, 5, -486), o + V(-698, 5, -470)), V(16, 2, 0.3), C(40, 90, 50), C(255, 255, 230))
	box(f, V(0.6, 5, 0.6), CFrame.new(o + V(-698, 2.5, -486.5)), C(70, 50, 35), M.Wood)
	pk.CanCollide = false
	box(f, V(120, 0.4, 6), CFrame.new(o + V(-620, LIFT + 0.2, -360)), C(200, 180, 140), M.Pavement, nc) -- path from the city
end

-- THE NATIONAL MUSEUM (Al Murabba): a long stone building behind a curving "sand dune" wall
WB.riyMuseum = function(z)
	local o = z.origin
	local f = folder("National Museum", z.folder)
	local nc = { CanCollide = false }
	local c = o + V(-165, 0, 55)
	local stone = C(214, 196, 160)
	local cf = CFrame.lookAt(c + V(0, 0.3, 0), c + V(0, 0.3, 1))
	WB.lonHall(f, cf, 80, 64, 20, stone, M.Limestone, 10, 12, { floor = C(225, 215, 195) })
	-- the curving dune wall in front
	for x = -40, 38, 3 do
		if math.abs(x + 1.5) > 9 then
			local u = (x + 40) / 78
			local h = 6 + 16 * math.sin(u * math.pi) ^ 0.7
			local zz = 37 + 4 * math.sin(u * math.pi * 1.3)
			box(f, V(3.1, h, 2), CFrame.new(c + V(x + 1.5, h / 2, zz)), C(196, 168, 120), M.Sandstone)
		end
	end
	local ns, nt = sign(f, "THE NATIONAL MUSEUM · المتحف الوطني", CFrame.lookAt(c + V(0, 17, 33), c + V(0, 17, 60)), V(36, 3, 0.4), C(110, 80, 50), C(255, 240, 200))
	ns.CanCollide = false
	nt.Parent.LightInfluence = 0
	-- inside: the gallery of the universe (planets), the Wabar meteorite, a Nabataean tomb front,
	-- rock art, the incense caravan and the Unification hall
	local planets = { { 8, C(255, 200, 60), M.Neon }, { 1.4, C(160, 150, 140) }, { 2.2, C(230, 190, 120) }, { 2.4, C(60, 120, 200) }, { 1.8, C(200, 90, 50) }, { 5, C(210, 170, 120) }, { 4.2, C(230, 210, 150) } }
	for i, pl in ipairs(planets) do
		ball(f, pl[1], c + V(-34 + i * 7, 14, -14), pl[2], pl[3] or SMOOTH, nc)
		box(f, V(0.08, 5, 0.08), CFrame.new(c + V(-34 + i * 7, 17.5, -14)), C(30, 30, 30), M.Metal, nc)
	end
	local met = c + V(-24, 0, 6)
	box(f, V(8, 2, 8), CFrame.new(met + V(0, 1.6, 0)), C(60, 55, 52), M.Slate)
	ball(f, 5, met + V(0, 4.8, 0), C(70, 60, 55), M.CorrodedMetal)
	ball(f, 3.4, met + V(1.8, 5.8, 1), C(80, 66, 58), M.CorrodedMetal)
	ball(f, 2.6, met + V(-1.6, 6, -1.2), C(60, 52, 48), M.CorrodedMetal)
	local ms = sign(f, "☄️ THE WABAR METEORITE · a 2-ton lump of iron that fell from space", CFrame.lookAt(met + V(0, 1.6, 4.1), met + V(0, 1.6, 10)), V(7.6, 1.4, 0.1), C(30, 30, 34), C(240, 230, 200))
	ms.CanCollide = false
	-- a carved Nabataean tomb front (like the ones at Hegra)
	local tb = c + V(18, 0, -30.2)
	box(f, V(20, 16, 1.6), CFrame.new(tb + V(0, 8.6, 0)), C(205, 140, 95), M.Sandstone)
	box(f, V(6, 8, 0.4), CFrame.new(tb + V(0, 4.6, 1)), C(80, 50, 35), SMOOTH)
	box(f, V(9, 1, 0.6), CFrame.new(tb + V(0, 9.4, 1)), C(185, 120, 80), M.Sandstone)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(1.4, 15, 0.6), CFrame.new(tb + V(sx * 8.6, 8, 1)), C(185, 120, 80), M.Sandstone)
		for k = 0, 2 do -- the stepped "crow" tops
			box(f, V(3 - k * 0.8, 1.2, 0.6), CFrame.new(tb + V(sx * (5.5 - k * 0.8), 17.2 + k * 1.2, 0.6)), C(205, 140, 95), M.Sandstone)
		end
	end
	local ts = sign(f, "🏺 ANCIENT ARABIAN KINGDOMS · Nabataean tomb front, 2,000 years old", CFrame.lookAt(tb + V(0, 2, 1.4), tb + V(0, 2, 10)), V(14, 1.2, 0.1), C(30, 30, 34), C(240, 230, 200))
	ts.CanCollide = false
	-- rock art slab
	local ra = CFrame.lookAt(c + V(-36.6, 0.6, -14), c + V(0, 0.6, -14))
	box(f, V(14, 9, 1), ra * CFrame.new(0, 5, 0), C(120, 80, 60), M.Rock)
	for k = 0, 2 do
		local cx = -4 + k * 4
		box(f, V(2.4, 1, 0.1), ra * CFrame.new(cx, 5, -0.55), C(230, 200, 160), SMOOTH, nc)
		box(f, V(0.3, 1.5, 0.1), ra * CFrame.new(cx + 1.2, 6, -0.55), C(230, 200, 160), SMOOTH, nc)
		box(f, V(0.3, 1.2, 0.1), ra * CFrame.new(cx - 0.8, 4, -0.55), C(230, 200, 160), SMOOTH, nc)
		box(f, V(0.3, 1.2, 0.1), ra * CFrame.new(cx + 0.8, 4, -0.55), C(230, 200, 160), SMOOTH, nc)
		box(f, V(0.6, 0.6, 0.1), ra * CFrame.new(cx - 1.4, 5.8, -0.55), C(230, 200, 160), SMOOTH, nc)
	end
	sign(f, "🐪 ROCK ART · camels and hunters carved 10,000 years ago", ra * CFrame.new(0, 1.2, -0.6), V(12, 1, 0.1), C(30, 30, 34), C(240, 230, 200)).CanCollide = false
	-- the incense caravan
	camel(f, CFrame.lookAt(c + V(-4, 0, 14), c + V(-20, 0, 14)), false)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(1.4, 1.6, 2), CFrame.new(c + V(-4, 6, 14 + sx * 1.6)), C(150, 100, 60), M.Fabric, nc)
	end
	sign(f, "🌿 THE INCENSE ROAD · camel caravans carried frankincense across Arabia", CFrame.lookAt(c + V(-4, 1, 18.6), c + V(-4, 1, 30)), V(12, 1.2, 0.1), C(30, 30, 34), C(240, 230, 200)).CanCollide = false
	-- the Unification hall: an old car and a big map
	local uh = c + V(26, 0, 10)
	box(f, V(5, 1.6, 9), CFrame.new(uh + V(0, 2.2, 0)), C(40, 50, 40), M.Metal)
	box(f, V(4.6, 1.6, 4.4), CFrame.new(uh + V(0, 3.8, 0.6)), C(30, 30, 32), M.Fabric)
	for _, q in ipairs({ { -2.6, -3 }, { 2.6, -3 }, { -2.6, 3.2 }, { 2.6, 3.2 } }) do
		local w = box(f, V(0.8, 2.4, 2.4), CFrame.new(uh + V(q[1], 1.6, q[2])), C(25, 25, 25), M.SmoothPlastic)
		w.Shape = Enum.PartType.Cylinder
	end
	WB.lonPainting(f, CFrame.lookAt(c + V(38.2, 9, 8), c + V(0, 9, 8)), 16, 10, { C(214, 190, 140), C(200, 175, 125), C(0, 108, 53) }, "🇸🇦 UNIFICATION · the Kingdom of Saudi Arabia, 1932")
	for i, cap in ipairs({ "🦅 FALCONRY · the hunters of the desert", "⛺ LIFE IN THE DESERT · black goat-hair tents", "🕰️ OLD RIYADH · a walled town of mud brick" }) do
		WB.lonPainting(f, CFrame.lookAt(c + V(-38.2, 9, 6 + i * 6), c + V(0, 9, 6 + i * 6)), 4.6, 4, { C(180, 140, 90), C(120, 90, 60), C(210, 180, 130) }, cap)
	end
	addPerson({ zone = z.id, path = { c + V(-20, 0.6, 20), c + V(20, 0.6, 20), c + V(20, 0.6, -20), c + V(-20, 0.6, -20) } })
	addPerson({ zone = z.id, cf = CFrame.lookAt(met + V(0, 0.6, 7), met + V(0, 0.6, 0)) })
end

-- AL FAISALIAH TOWER: the pointed tower with a golden glass globe near the top
WB.riyFaisaliah = function(z)
	local o = z.origin
	local f = folder("Al Faisaliah Tower", z.folder)
	local nc = { CanCollide = false }
	local c = o + V(275, 0, -55)
	local glass, frame = C(140, 150, 140), C(200, 200, 205)
	-- the podium (mall and hotel)
	box(f, V(80, 12, 62), CFrame.new(c + V(0, 6, 0)), C(90, 110, 115), M.Glass, { Reflectance = 0.25 })
	box(f, V(82, 1, 64), CFrame.new(c + V(0, 12.5, 0)), frame, M.Metal)
	local ps = sign(f, "AL FAISALIAH TOWER", CFrame.lookAt(c + V(0, 9, 31.2), c + V(0, 9, 40)), V(30, 2.6, 0.3), C(30, 35, 40), C(240, 210, 130))
	ps.CanCollide = false
	-- the tapering tower
	local B, Y0, TIP = 36, 13, 172
	local function W(y)
		return B * math.max(0, (TIP - y) / (TIP - Y0))
	end
	for y = Y0, 148, 8 do
		local w = W(y + 4)
		box(f, V(w, 8, w), CFrame.new(c + V(0, y + 4, 0)), glass, M.Glass, { Reflectance = 0.35 })
		box(f, V(w + 0.6, 0.5, w + 0.6), CFrame.new(c + V(0, y + 8, 0)), frame, M.Metal, nc)
	end
	-- the four big corner legs meeting at the top
	local apex = c + V(0, TIP, 0)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local a = c + V(sx * B / 2, Y0, sz * B / 2)
			box(f, V(3, 3, (apex - a).Magnitude), CFrame.lookAt((a + apex) / 2, apex), C(215, 210, 200), M.Concrete)
		end
	end
	-- the globe (you can stand inside: the Sky Globe café)
	local GY = Y0 + 122
	local gc = c + V(0, GY, 0)
	ball(f, 20, gc, C(230, 180, 70), M.Glass, { Transparency = 0.35, Reflectance = 0.3, CanCollide = false })
	vcyl(f, 0.6, 18, gc + V(0, -3.3, 0), C(60, 50, 40), M.WoodPlanks)
	for k = 0, 19 do
		local a = k * math.pi / 10
		box(f, V(0.15, 2.4, 0.15), CFrame.new(gc + V(math.cos(a) * 8.8, -1.8, math.sin(a) * 8.8)), C(212, 175, 55), M.Metal, nc)
	end
	for _, sx in ipairs({ -1, 1 }) do
		local sp = gc + V(sx * 5.8, -2.25, 0)
		WB.dineSeat(f, CFrame.lookAt(sp, gc + V(sx * 9, -2.25, 0)), V(1.4, 1.5, 1.4), C(120, 30, 40), M.Fabric, "najdi", "Sky Globe Café · Al Faisaliah", 2.05, 1.6)
		vcyl(f, 2.6, 0.3, gc + V(sx * 7.5, -1.7, 0), C(60, 60, 64), M.Metal, nc)
		vcyl(f, 0.2, 2, gc + V(sx * 7.5, -0.4, 0), C(240, 240, 235), M.Marble, nc)
	end
	vcyl(f, 22, 0.8, apex + V(0, 9, 0), C(220, 220, 225), M.Metal)
	ball(f, 1, apex + V(0, 20.5, 0), C(255, 40, 40), M.Neon, nc)
	local door = box(f, V(6, 8, 0.4), CFrame.new(c + V(0, 4, 31.2)), C(40, 45, 50), M.Glass)
	prompt(door, "Lift to the Globe 🟡", "Al Faisaliah Tower · 200 m", "towerLift", "faisaliah:0:1")
	label(door, "🟡 Up to the golden Globe", 7, C(255, 230, 160), 12, 2)
	local down = box(f, V(3, 5, 0.4), CFrame.new(gc + V(0, -0.8, -5)), C(60, 50, 40), M.Wood, { CanCollide = false })
	prompt(down, "Lift down 🛗", "Back to the street", "towerLift", "faisaliah:1:0")
	WB.lifts.faisaliah = {
		zone = z.id, heights = { [0] = 0, [1] = 200 },
		names = { [0] = "the street", [1] = "the golden Globe of AL FAISALIAH TOWER" },
		spots = {
			[0] = CFrame.lookAt(c + V(0, 3.5, 36), c + V(0, 3.5, 60)),
			[1] = CFrame.lookAt(gc + V(0, 0.5, 5.5), gc + V(0, 0.5, 40)),
		},
		icon = "🟡",
		msg = { [1] = "🟡 Inside the golden Globe! Sit at a table for Saudi coffee and dates" },
		xp = "Al Faisaliah Globe", post = "Sitting inside the golden Globe of Al Faisaliah Tower 🟡🌆",
	}
end

-- KING ABDULLAH PARK (Al Malaz): lawns, walkways, a playground, palms and a musical fountain show
WB.riyPark = function(z)
	local o = z.origin
	local f = folder("King Abdullah Park", z.folder)
	local nc = { CanCollide = false }
	local path = C(215, 195, 160)
	-- walkways round the park
	for _, r in ipairs({ { 110, 18, 192, 4 }, { 110, 92, 192, 4 }, { 18, 55, 4, 74 }, { 202, 55, 4, 74 }, { 57, 55, 86, 4 } }) do
		box(f, V(r[3], 0.3, r[4]), CFrame.new(o + V(r[1], LIFT + 0.15, r[2])), path, M.Pavement, nc)
	end
	-- the fountain lake
	local lc = o + V(140, 0, 55)
	box(f, V(74, 1.2, 50), CFrame.new(lc + V(0, 0.4, 0)), C(220, 210, 190), M.Limestone)
	box(f, V(70, 0.3, 46), CFrame.new(lc + V(0, 1.05, 0)), C(40, 120, 160), M.Glass, { Transparency = 0.15, Reflectance = 0.2, CanCollide = false })
	local row = 0
	for _, rz in ipairs({ -13, 0, 13 }) do
		row += 1
		for k = 0, 14 do
			local base = lc + V(-31 + k * 4.4, 1, rz + math.sin(k / 14 * math.pi * 2 + row) * 3)
			local jet = vcyl(f, 0.6, 1.2, base + V(0, 0.3, 0), C(235, 245, 255), M.SmoothPlastic, { Transparency = 0.25, CanCollide = false, CanQuery = false, CanTouch = false })
			jet.Name = "Jet"
			jet:SetAttribute("Base", base)
			jet:SetAttribute("Row", row)
			jet:SetAttribute("Idx", k)
			CollectionService:AddTag(jet, "FountainJet")
		end
	end
	local ff = folder("Park Fountain", f)
	ff:SetAttribute("Center", lc)
	ff:SetAttribute("Zone", "saudi")
	ff:SetAttribute("MaxH", 30)
	ff:SetAttribute("Msg", "⛲ The fountain show is starting at King Abdullah Park!")
	CollectionService:AddTag(ff, "DancingFountain")
	-- playground
	local pg = o + V(50, 0, 55)
	box(f, V(46, 0.3, 40), CFrame.new(pg + V(0, LIFT + 0.18, 0)), C(220, 90, 60), SMOOTH, nc)
	box(f, V(6, 0.6, 6), CFrame.new(pg + V(-12, 7, -8)), C(250, 200, 40), SMOOTH)
	for _, q in ipairs({ { -2.6, -2.6 }, { 2.6, -2.6 }, { -2.6, 2.6 }, { 2.6, 2.6 } }) do
		box(f, V(0.6, 7, 0.6), CFrame.new(pg + V(-12 + q[1], 3.5, -8 + q[2])), C(40, 120, 200), M.Metal)
	end
	wedge(f, V(3, 7, 12), CFrame.new(pg + V(-12, 3.5, -17)), C(40, 170, 90), SMOOTH)
	box(f, V(3, 0.4, 8), CFrame.new(pg + V(-12, 4, -2)) * CFrame.Angles(math.rad(-60), 0, 0), C(200, 60, 60), M.Metal) -- ladder
	-- swings
	local sw = pg + V(10, 0, -6)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.6, 10, 0.6), CFrame.new(sw + V(sx * 8, 5, -2)) * CFrame.Angles(math.rad(12), 0, 0), C(40, 120, 200), M.Metal)
		box(f, V(0.6, 10, 0.6), CFrame.new(sw + V(sx * 8, 5, 2)) * CFrame.Angles(math.rad(-12), 0, 0), C(40, 120, 200), M.Metal)
	end
	box(f, V(17, 0.6, 0.6), CFrame.new(sw + V(0, 9.8, 0)), C(40, 120, 200), M.Metal)
	for x = -4, 4, 4 do
		box(f, V(0.1, 7, 0.1), CFrame.new(sw + V(x - 0.8, 6.2, 0)), C(80, 80, 85), M.Metal, nc)
		box(f, V(0.1, 7, 0.1), CFrame.new(sw + V(x + 0.8, 6.2, 0)), C(80, 80, 85), M.Metal, nc)
		local s = Instance.new("Seat")
		s.Anchored, s.Size, s.Color = true, V(2, 0.3, 1.2), C(250, 200, 40)
		s.CFrame = CFrame.new(sw + V(x, 2.6, 0))
		s.Parent = f
	end
	-- seesaw and a climbing dome
	box(f, V(1, 1.2, 1), CFrame.new(pg + V(10, 0.6, 10)), C(80, 80, 85), M.Metal)
	box(f, V(1.2, 0.4, 12), CFrame.new(pg + V(10, 1.5, 10)) * CFrame.Angles(math.rad(10), 0, 0), C(250, 120, 40), SMOOTH)
	ball(f, 9, pg + V(-12, 0, 10), C(40, 170, 220), M.ForceField, nc)
	-- palms, picnic carpets, lamps and the name
	for x = 24, 196, 22 do
		palm(f, o + V(x, 0, 24))
		palm(f, o + V(x + 11, 0, 86))
	end
	for _, p in ipairs({ { 80, 30 }, { 186, 36 }, { 186, 74 }, { 84, 80 } }) do
		box(f, V(6, 0.15, 4), CFrame.new(o + V(p[1], LIFT + 0.2, p[2])), pick({ C(170, 40, 50), C(40, 70, 130), C(200, 150, 50) }), M.Fabric, nc)
	end
	for _, x in ipairs({ 30, 62, 94 }) do
		streetLamp(f, o + V(x, 0, 51), V(0, 0, 1))
	end
	local ks, kt = sign(f, "🌳 KING ABDULLAH PARK", CFrame.lookAt(o + V(110, 7, 96), o + V(110, 7, 120)), V(24, 3, 0.5), C(30, 90, 50), C(255, 255, 220))
	kt.Parent.LightInfluence = 0
	box(f, V(1, 7, 1), CFrame.new(o + V(97, 3.5, 96)), C(60, 50, 40), M.Wood)
	box(f, V(1, 7, 1), CFrame.new(o + V(123, 3.5, 96)), C(60, 50, 40), M.Wood)
	local fl = box(f, V(1, 1, 1), CFrame.new(lc + V(0, 4, 26)), C(0, 0, 0), M.Wood, { Transparency = 1, CanCollide = false })
	label(fl, "⛲ Fountain show every few minutes!", 3, C(200, 240, 255), 14, 2)
	snackStand(f, o + V(110, 0, 88), o + V(110, 0, 70), "saudi")
	for k = 1, 4 do
		addPerson({ zone = z.id, path = { o + V(18, 0, 18), o + V(202, 0, 18), o + V(202, 0, 92), o + V(18, 0, 92) }, minY = o.Y - 20 })
	end
	for k = 1, 3 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(120 + k * 8, 0.4, 84), lc), wave = k == 2 })
	end
end

-- WADI NAMAR: a lake under tall rock cliffs with a stepped waterfall, a lakeside corniche and a cliff-top lookout
WB.riyNamar = function(z)
	local o = z.origin
	local f = folder("Wadi Namar", z.folder)
	local nc = { CanCollide = false }
	waterRect(z, -260, -880, 60, -720, { "x1", "x2", "z2" })
	-- the cliffs
	for x = -300, 60, 40 do
		local h = 46
		Terrain:FillBlock(CFrame.new(o + V(x + 20, h / 2 - 4, -925)), V(40, h + 8, 90), M.Rock)
		Terrain:FillBlock(CFrame.new(o + V(x + 20, 18, -884)), V(40, 6, 8), M.Sandstone)
		local hb = 10 + rng:NextInteger(0, 4) * 4
		Terrain:FillBlock(CFrame.new(o + V(x + 20, h + hb / 2 - 2, -955)), V(36, hb + 4, 26), M.Rock)
	end
	-- the waterfall: water pouring down stepped rock into the lake
	local wx, top = -100, 46
	for k = 0, 5 do
		local y = top - k * 8
		box(f, V(30, 8, 3 + k * 3), CFrame.new(o + V(wx, y - 4, -881.5 + (3 + k * 3) / 2 - 1.5)), C(150, 120, 95), M.Rock)
		box(f, V(28, 8.2, 0.4), CFrame.new(o + V(wx, y - 4, -880 + k * 3 + 0.4)), C(200, 230, 245), M.Glass, { Transparency = 0.35, CanCollide = false })
		box(f, V(28, 0.3, 3), CFrame.new(o + V(wx, y + 0.1, -881.5 + k * 3)), C(170, 215, 235), M.Glass, { Transparency = 0.3, CanCollide = false })
	end
	local em = box(f, V(28, 0.5, 1), CFrame.new(o + V(wx, top + 0.5, -881)), C(200, 230, 245), M.Glass, { Transparency = 1, CanCollide = false })
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(C(230, 245, 255))
	pe.LightEmission = 0.3
	pe.Transparency = NumberSequence.new(0.3, 1)
	pe.Size = NumberSequence.new(1.2, 2.6)
	pe.Lifetime = NumberRange.new(2, 2.6)
	pe.Rate = 40
	pe.Speed = NumberRange.new(2, 4)
	pe.Acceleration = V(0, -18, 2)
	pe.EmissionDirection = Enum.NormalId.Back
	pe.Parent = em
	local mist = box(f, V(30, 1, 4), CFrame.new(o + V(wx, 0.5, -864)), C(255, 255, 255), M.Glass, { Transparency = 1, CanCollide = false })
	local pm = Instance.new("ParticleEmitter")
	pm.Color = ColorSequence.new(C(240, 250, 255))
	pm.Transparency = NumberSequence.new(0.5, 1)
	pm.Size = NumberSequence.new(3, 7)
	pm.Lifetime = NumberRange.new(2, 3)
	pm.Rate = 12
	pm.Speed = NumberRange.new(1, 3)
	pm.EmissionDirection = Enum.NormalId.Top
	pm.Parent = mist
	-- the ramp up to the cliff top and the lookout
	wedge(f, V(8, 46, 130), CFrame.new(o + V(82, 23, -815)) * CFrame.Angles(0, math.pi, 0), C(170, 135, 100), M.Sandstone)
	local lk = o + V(-100, 46, -900)
	box(f, V(40, 0.6, 14), CFrame.new(lk + V(0, 0.3, 0)), C(150, 112, 75), M.WoodPlanks)
	box(f, V(40, 3, 0.3), CFrame.new(lk + V(0, 2, 7)), C(60, 60, 64), M.Metal, { Transparency = 0.3 })
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.6, 6, 0.6), CFrame.new(lk + V(sx * 18, 3, -6)), C(110, 80, 50), M.Wood)
	end
	box(f, V(40, 0.6, 14), CFrame.new(lk + V(0, 6.3, 0)), C(110, 80, 50), M.Wood)
	box(f, V(4, 0.4, 192), CFrame.new(o + V(-14, 46.2, -896)) * CFrame.Angles(0, math.pi / 2, 0), C(200, 170, 120), M.Pavement, nc)
	-- the corniche: a paved lakeside walk with railings, lamps, benches, palms and picnic lawns
	box(f, V(330, 0.4, 14), CFrame.new(o + V(-100, LIFT + 0.2, -710)), C(220, 200, 165), M.Pavement, nc)
	fillRect(z, -270, -700, 70, -650, M.Grass, 2)
	for x = -255, 55, 10 do
		box(f, V(10.2, 0.3, 0.3), CFrame.new(o + V(x + 5, 3.4, -717)), C(60, 60, 64), M.Metal, nc)
		box(f, V(0.3, 3.4, 0.3), CFrame.new(o + V(x, 1.7, -717)), C(60, 60, 64), M.Metal, nc)
	end
	for x = -250, 50, 40 do
		streetLamp(f, o + V(x, 0, -712), V(0, 0, -1))
		palm(f, o + V(x + 20, 0, -696))
		box(f, V(5, 0.4, 1.6), CFrame.new(o + V(x + 8, 1.6, -706)), C(120, 90, 60), M.Wood)
		box(f, V(5, 1.6, 0.3), CFrame.new(o + V(x + 8, 2.4, -705.2)), C(120, 90, 60), M.Wood)
	end
	for _, p in ipairs({ { -220, -680 }, { -150, -672 }, { -40, -684 }, { 30, -670 } }) do
		box(f, V(6, 0.15, 4), CFrame.new(o + V(p[1], LIFT + 0.2, p[2])), pick({ C(170, 40, 50), C(40, 70, 130), C(200, 150, 50) }), M.Fabric, nc)
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(p[1] + 2, 0.4, p[2]), o + V(p[1] + 2, 0.4, -880)) })
	end
	local ns, nt = sign(f, "💧 WADI NAMAR · waterfall & lake", CFrame.lookAt(o + V(-100, 6, -654), o + V(-100, 6, -630)), V(22, 3, 0.4), C(40, 90, 110), C(255, 255, 230))
	nt.Parent.LightInfluence = 0
	box(f, V(0.6, 6, 0.6), CFrame.new(o + V(-111, 3, -654)), C(60, 50, 40), M.Wood)
	box(f, V(0.6, 6, 0.6), CFrame.new(o + V(-89, 3, -654)), C(60, 50, 40), M.Wood)
	box(f, V(6, 0.3, 96), CFrame.new(o + V(-100, LIFT + 0.15, -604)), C(210, 190, 150), M.Pavement, nc) -- path from the city
	for k = 1, 3 do
		addPerson({ zone = z.id, path = { o + V(-250 + k * 10, 0, -710), o + V(50, 0, -710) }, minY = o.Y - 20 })
	end
end

-- NEON BOULEVARD (night-time promenade: lights, screens, fountains, cafés) and
-- NATIONS BOULEVARD (themed lands round a lake), north-west of the city
WB.riyBoulevard = function(z)
	local o = z.origin
	local f = folder("Neon Boulevard", z.folder)
	local nc = { CanCollide = false }
	local BX, Z1, Z2 = -700, 170, 610
	box(f, V(44, 0.3, Z2 - Z1), CFrame.new(o + V(BX, LIFT + 0.15, (Z1 + Z2) / 2)), C(60, 58, 66), M.Pavement, nc)
	-- the long fountain pool in the middle
	box(f, V(8, 1, Z2 - Z1 - 60), CFrame.new(o + V(BX, 0.5, (Z1 + Z2) / 2)), C(220, 220, 225), M.Marble)
	box(f, V(7, 0.2, Z2 - Z1 - 62), CFrame.new(o + V(BX, 1.05, (Z1 + Z2) / 2)), C(60, 160, 220), M.Glass, { Transparency = 0.2, CanCollide = false })
	for zz = Z1 + 40, Z2 - 40, 12 do
		vcyl(f, 5, 0.6, o + V(BX, 3.5, zz), C(220, 245, 255), M.ForceField, nc)
	end
	-- arches of light every 40 studs
	local k = 0
	for zz = Z1 + 20, Z2 - 20, 40 do
		k += 1
		local col = Color3.fromHSV((k * 0.13) % 1, 0.8, 1)
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(1.2, 16, 1.2), CFrame.new(o + V(BX + sx * 20, 8, zz)), C(30, 30, 36), M.Metal)
			box(f, V(0.4, 15, 0.4), CFrame.new(o + V(BX + sx * 20, 8, zz + 0.7)), col, M.Neon, nc)
			palm(f, o + V(BX + sx * 14, 0, zz + 20))
			ball(f, 1.2, o + V(BX + sx * 14, 12, zz + 20), col, M.Neon, nc)
		end
		box(f, V(41.2, 1.2, 1.2), CFrame.new(o + V(BX, 16.6, zz)), C(30, 30, 36), M.Metal)
		box(f, V(40, 0.5, 0.4), CFrame.new(o + V(BX, 16, zz + 0.7)), col, M.Neon, nc)
		for x = -18, 18, 4 do
			ball(f, 0.7, o + V(BX + x, 15.4, zz), Color3.fromHSV(((x + 18) / 36 + k * 0.1) % 1, 0.7, 1), M.Neon, nc)
		end
	end
	-- cafés and fun places on both sides
	local shops = { "🍣 SUSHI WAVE", "🍕 FORNO ROSSO", "🍦 GELATO MOON", "🌮 TACO SUNSET", "☕ QAHWA LOUNGE", "🎮 ARCADE ZONE",
		"🎳 STRIKE ALLEY", "🍫 CHOCO DUNE", "🧁 CUPCAKE CORNER", "🍜 NOODLE NIGHTS", "🎬 STAR CINEMA", "🥞 PANCAKE PALACE",
		"🍔 DESERT BURGER", "🧋 BOBA BAR", "🍿 POPCORN PLANET", "🎤 KARAOKE BOX", "🍩 DONUT DREAM", "🥙 SHAWARMA STREET" }
	local si = 0
	for _, sx in ipairs({ -1, 1 }) do
		for zz = Z1 + 22, Z2 - 22, 44 do
			si += 1
			local bc = o + V(BX + sx * 40, 0, zz)
			local H = 14 + (si % 3) * 4
			box(f, V(34, H, 40), CFrame.new(bc + V(0, H / 2, 0)), pick({ C(40, 40, 48), C(70, 60, 80), C(30, 50, 70), C(90, 70, 60) }), M.Concrete)
			box(f, V(0.4, 9, 30), CFrame.new(bc + V(-sx * 17.1, 4.5, 0)), C(60, 80, 100), M.Glass, { Transparency = 0.3 })
			local sp = bc + V(-sx * 17.4, H - 4, 0)
			local s, t = sign(f, shops[(si - 1) % #shops + 1], CFrame.lookAt(sp, sp + V(-sx, 0, 0)), V(26, 4, 0.3), C(15, 15, 20), Color3.fromHSV((si * 0.17) % 1, 0.7, 1))
			t.Parent.LightInfluence = 0
			s.CanCollide = false
			box(f, V(0.3, 0.4, 32), CFrame.new(bc + V(-sx * 17.3, H - 1.4, 0)), Color3.fromHSV((si * 0.17) % 1, 0.7, 1), M.Neon, nc)
		end
	end
	-- the giant entrance gate with an LED screen
	local gp = o + V(BX, 0, Z1)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(6, 30, 6), CFrame.new(gp + V(sx * 25, 15, 0)), C(25, 25, 30), M.Metal)
		box(f, V(0.4, 28, 6.2), CFrame.new(gp + V(sx * 22, 15, 0)), C(255, 180, 60), M.Neon, nc)
	end
	box(f, V(56, 10, 4), CFrame.new(gp + V(0, 30, 0)), C(25, 25, 30), M.Metal)
	local gs = WB.nycAd(f, CFrame.lookAt(gp + V(0, 30, -2.4), gp + V(0, 30, -20)), 50, 8, {
		{ "✨ NEON BOULEVARD ✨", C(20, 10, 40), C(255, 210, 80) },
		{ "🎆 FIREWORKS EVERY NIGHT", C(80, 10, 60), C(255, 255, 255) },
		{ "🎡 NATIONS BOULEVARD ➜ this way", C(10, 40, 80), C(120, 230, 255) },
	})
	gs.Name = "GateScreen"
	local big = o + V(BX - 22, 34, 390)
	box(f, V(1.5, 26, 1.5), CFrame.new(o + V(BX - 24, 13, 390)), C(30, 30, 36), M.Metal)
	WB.nycAd(f, CFrame.lookAt(big, big + V(1, 0, 0)), 30, 16, {
		{ "🦅 RIYADH FALCONS · match night!", C(20, 40, 110), C(250, 200, 40) },
		{ "🍦 GELATO MOON · 2 scoops 1 smile", C(250, 150, 200), C(80, 20, 60) },
		{ "🎤 KARAOKE BOX · sing with friends", C(110, 30, 170), C(255, 255, 255) },
		{ "✨ NEON BOULEVARD · open till late", C(15, 15, 20), C(255, 210, 80) },
	})
	snackStand(f, o + V(BX - 12, 0, Z1 + 40), o + V(BX, 0, Z1 + 40), "worldvillage")
	snackStand(f, o + V(BX + 12, 0, Z1 + 120), o + V(BX, 0, Z1 + 120), "saudi")
	for k2 = 1, 6 do
		local x = BX + ((k2 % 2 == 0) and -9 or 9)
		local a, b = o + V(x, 0, Z1 + 10), o + V(x, 0, Z2 - 10)
		addPerson({ zone = z.id, path = (k2 % 3 == 0) and { b, a } or { a, b }, minY = o.Y - 20 })
	end
	box(f, V(6, 0.3, 50), CFrame.new(o + V(BX, LIFT + 0.15, Z1 - 25)), C(200, 180, 140), M.Pavement, nc)

	-- NATIONS BOULEVARD: lands from around the world round a lake, with a big wheel
	local nf = folder("Nations Boulevard", z.folder)
	local c = o + V(-960, 0, 400)
	box(nf, V(400, 0.3, 440), CFrame.new(c + V(0, LIFT + 0.1, 0)), C(205, 190, 165), M.Pavement, nc)
	waterRect(z, -1020, 330, -900, 470)
	for _, e in ipairs({ { V(124, 1.2, 2), V(0, 0.6, -71) }, { V(124, 1.2, 2), V(0, 0.6, 71) }, { V(2, 1.2, 140), V(-61, 0.6, 0) }, { V(2, 1.2, 140), V(61, 0.6, 0) } }) do
		box(nf, e[1], CFrame.new(c + e[2]), C(220, 210, 190), M.Limestone)
	end
	-- little boats on the lake
	for k3 = 0, 3 do
		local bp = c + V(-30 + k3 * 20, 0.3, -20 + (k3 % 2) * 40)
		box(nf, V(3, 1, 8), CFrame.new(bp), Color3.fromHSV(k3 * 0.25, 0.6, 0.95), SMOOTH)
		box(nf, V(3.4, 0.4, 8.4), CFrame.new(bp + V(0, 0.6, 0)), C(245, 245, 245), SMOOTH)
	end
	local lands = {
		{ "🇯🇵 JAPAN", V(-120, 0, -150), function(cf)
			box(nf, V(26, 10, 14), cf * CFrame.new(0, 5, 0), C(240, 236, 228), SMOOTH)
			for k4 = 0, 2 do
				box(nf, V(30 - k4 * 8, 1, 18 - k4 * 4), cf * CFrame.new(0, 10.5 + k4 * 4, 0), C(50, 50, 55), M.Slate)
				box(nf, V(18 - k4 * 6, 3, 10 - k4 * 2), cf * CFrame.new(0, 12.5 + k4 * 4, 0), C(190, 40, 30), SMOOTH)
			end
			for _, sx in ipairs({ -1, 1 }) do
				box(nf, V(1.4, 14, 1.4), cf * CFrame.new(sx * 7, 7, -14), C(200, 40, 30), SMOOTH)
			end
			box(nf, V(20, 1.4, 2), cf * CFrame.new(0, 14, -14), C(30, 30, 30), SMOOTH)
			box(nf, V(17, 1, 1.6), cf * CFrame.new(0, 11.6, -14), C(200, 40, 30), SMOOTH)
		end },
		{ "🇮🇹 ITALY", V(0, 0, -160), function(cf)
			box(nf, V(30, 12, 14), cf * CFrame.new(0, 6, 0), C(225, 180, 140), M.Brick)
			for x = -12, 12, 6 do
				box(nf, V(1.6, 10, 1.6), cf * CFrame.new(x, 5, -8), C(240, 235, 225), M.Marble)
			end
			box(nf, V(30, 1.6, 3), cf * CFrame.new(0, 10.8, -8), C(240, 235, 225), M.Marble)
			box(nf, V(7, 34, 7), cf * CFrame.new(13, 17, 4), C(200, 150, 110), M.Brick)
			wedge(nf, V(7, 5, 3.5), cf * CFrame.new(13, 36.5, 5.75), C(160, 70, 50), M.Slate)
			wedge(nf, V(7, 5, 3.5), cf * CFrame.new(13, 36.5, 2.25) * CFrame.Angles(0, math.pi, 0), C(160, 70, 50), M.Slate)
		end },
		{ "🇲🇦 MOROCCO", V(120, 0, -150), function(cf)
			box(nf, V(30, 12, 14), cf * CFrame.new(0, 6, 0), C(220, 120, 80), M.Concrete)
			box(nf, V(10, 10, 1), cf * CFrame.new(0, 5, -7.2), C(30, 110, 90), SMOOTH)
			ball(nf, 8, (cf * CFrame.new(0, 9, -7.4)).Position, C(30, 110, 90), SMOOTH, nc)
			box(nf, V(32, 1.4, 16), cf * CFrame.new(0, 12.7, 0), C(30, 120, 90), M.Slate)
			box(nf, V(5, 22, 5), cf * CFrame.new(-13, 11, 3), C(230, 200, 160), M.Sandstone)
		end },
		{ "🇲🇽 MEXICO", V(160, 0, 0), function(cf)
			for k4 = 0, 4 do
				box(nf, V(30 - k4 * 5, 3, 24 - k4 * 4), cf * CFrame.new(0, 1.5 + k4 * 3, 0), C(170, 160, 140), M.Rock)
			end
			box(nf, V(8, 5, 6), cf * CFrame.new(0, 17.5, 0), C(160, 60, 40), M.Rock)
			box(nf, V(5, 15, 4), cf * CFrame.new(0, 7.5, -12), C(150, 140, 120), M.Rock)
		end },
		{ "🇨🇳 CHINA", V(120, 0, 150), function(cf)
			box(nf, V(30, 12, 14), cf * CFrame.new(0, 6, 0), C(190, 30, 30), SMOOTH)
			for k4 = 0, 2 do
				box(nf, V(34 - k4 * 8, 1, 18 - k4 * 4), cf * CFrame.new(0, 12.5 + k4 * 3.4, 0), C(212, 175, 55), M.Metal)
				box(nf, V(28 - k4 * 8, 2.4, 14 - k4 * 4), cf * CFrame.new(0, 14.2 + k4 * 3.4, 0), C(190, 30, 30), SMOOTH)
			end
			for x = -12, 12, 8 do
				ball(nf, 1.6, (cf * CFrame.new(x, 10, -8)).Position, C(255, 60, 40), M.Neon, nc)
			end
		end },
		{ "🇬🇷 GREECE", V(0, 0, 160), function(cf)
			box(nf, V(30, 12, 14), cf * CFrame.new(0, 6, 0), C(250, 250, 250), M.Concrete)
			ball(nf, 9, (cf * CFrame.new(-8, 12, 2)).Position, C(30, 90, 190), SMOOTH)
			ball(nf, 6, (cf * CFrame.new(8, 12, 2)).Position, C(30, 90, 190), SMOOTH)
			for x = -12, 12, 4 do
				vcyl(nf, 11, 1.4, (cf * CFrame.new(x, 5.5, -9)).Position, C(245, 240, 230), M.Marble)
			end
			box(nf, V(30, 1.4, 4), cf * CFrame.new(0, 11.7, -9), C(245, 240, 230), M.Marble)
		end },
		{ "🇮🇳 INDIA", V(-120, 0, 150), function(cf)
			box(nf, V(30, 14, 14), cf * CFrame.new(0, 7, 0), C(245, 240, 230), M.Marble)
			ball(nf, 12, (cf * CFrame.new(0, 16, 0)).Position, C(245, 240, 230), M.Marble)
			for _, sx in ipairs({ -1, 1 }) do
				ball(nf, 5, (cf * CFrame.new(sx * 11, 15.5, 0)).Position, C(255, 150, 40), M.Marble)
				vcyl(nf, 20, 1.6, (cf * CFrame.new(sx * 17, 10, -6)).Position, C(245, 240, 230), M.Marble)
			end
		end },
		{ "🇫🇷 FRANCE", V(-160, 0, 0), function(cf)
			box(nf, V(30, 12, 14), cf * CFrame.new(0, 6, 0), C(225, 215, 190), M.Limestone)
			box(nf, V(30, 4, 14), cf * CFrame.new(0, 14, 0), C(70, 80, 95), M.Slate)
			for x = -12, 12, 6 do
				box(nf, V(3, 6, 0.3), cf * CFrame.new(x, 6, -7.1), C(60, 80, 100), M.Glass)
			end
			for x = -12, 12, 6 do
				box(nf, V(5, 0.3, 3), cf * CFrame.new(x, 2.6, -11), Color3.fromHSV(x / 40 + 0.5, 0.5, 0.9), M.Fabric) -- café tables
				vcyl(nf, 2.6, 0.3, (cf * CFrame.new(x, 1.3, -11)).Position, C(40, 40, 45), M.Metal)
			end
		end },
	}
	for _, l in ipairs(lands) do
		local p = c + l[2]
		local cf = CFrame.lookAt(p, c)
		pcall(l[3], cf)
		local s, t = sign(nf, l[1], cf * CFrame.new(0, 3, -18), V(12, 2.2, 0.3), C(20, 20, 30), C(255, 230, 140))
		t.Parent.LightInfluence = 0
		s.CanCollide = false
		box(nf, V(0.4, 3, 0.4), cf * CFrame.new(0, 1.2, -17.6), C(40, 40, 45), M.Metal)
		addPerson({ zone = z.id, cf = cf * CFrame.new(4, 0.4, -20) * CFrame.Angles(0, math.pi, 0) })
	end
	WB.funWheel(nf, c + V(-150, 40, -190), 32, 16, 18, { C(255, 70, 120), C(80, 200, 255), C(255, 210, 60), C(120, 255, 140) }, c.Y)
	local gate = c + V(0, 0, -220)
	for _, sx in ipairs({ -1, 1 }) do
		box(nf, V(6, 22, 6), CFrame.new(gate + V(sx * 18, 11, 0)), C(20, 60, 110), SMOOTH)
		ball(nf, 7, gate + V(sx * 18, 24, 0), C(212, 175, 55), M.Metal)
	end
	box(nf, V(42, 5, 5), CFrame.new(gate + V(0, 20, 0)), C(20, 60, 110), SMOOTH)
	local gs2, gt2 = sign(nf, "🌍 NATIONS BOULEVARD", CFrame.lookAt(gate + V(0, 20, -2.7), gate + V(0, 20, -30)), V(32, 3.6, 0.3), C(20, 60, 110), C(255, 220, 120))
	gt2.Parent.LightInfluence = 0
	snackStand(nf, c + V(-60, 0, -100), c + V(-60, 0, -80), "worldvillage")
	snackStand(nf, c + V(60, 0, 100), c + V(60, 0, 80), "worldvillage")
	for k5 = 1, 6 do
		local r = 90
		local pts = {}
		for j = 0, 5 do
			local a = (j + k5) * math.pi / 3 * ((k5 % 2 == 0) and 1 or -1)
			table.insert(pts, c + V(math.cos(a) * r, 0, math.sin(a) * r))
		end
		addPerson({ zone = z.id, path = pts, minY = o.Y - 20 })
	end
end

-- AL MASMAK FORTRESS museum: glass cases, old photos and a majlis inside the courtyard
WB.riyMasmak = function(z)
	local o = z.origin
	local f = folder("Al Masmak Museum", z.folder)
	local nc = { CanCollide = false }
	local p = o + V(-230, 0, -235)
	for i, x in ipairs({ 4, 11, 18, 25 }) do
		local cp = p + V(x, 0, -22)
		box(f, V(5, 3, 3), CFrame.new(cp + V(0, 1.5, 0)), C(95, 70, 45), M.Wood)
		box(f, V(5, 2.4, 3), CFrame.new(cp + V(0, 4.2, 0)), C(200, 225, 235), M.Glass, { Transparency = 0.6 })
		if i % 2 == 1 then
			box(f, V(4, 0.3, 0.3), CFrame.new(cp + V(0, 3.4, 0)) * CFrame.Angles(0, 0, 0.15), C(80, 60, 40), M.Wood, nc) -- old rifle
			box(f, V(1.4, 0.3, 0.3), CFrame.new(cp + V(1.6, 3.4, 0.2)), C(60, 60, 64), M.Metal, nc)
		else
			box(f, V(3.6, 0.2, 0.5), CFrame.new(cp + V(0, 3.4, 0)) * CFrame.Angles(0, 0, -0.2), C(200, 200, 205), M.Metal, nc) -- sword
			box(f, V(0.8, 0.4, 0.4), CFrame.new(cp + V(-1.9, 3.8, 0)), C(212, 175, 55), M.Metal, nc)
		end
	end
	for i, cap in ipairs({ "📜 1902 · the night the fort was taken", "🏰 Built around 1865 from mud brick", "🐪 Old Riyadh, a walled desert town" }) do
		WB.lonPainting(f, CFrame.lookAt(p + V(29.6, 7, -14 + i * 7), p + V(0, 7, -14 + i * 7)), 5, 4, { C(170, 150, 120), C(120, 100, 80), C(200, 180, 150) }, cap)
	end
	-- the majlis (guest room) with cushions and a coffee pot
	box(f, V(14, 0.2, 8), CFrame.new(p + V(-14, LIFT + 0.3, 14)), C(160, 35, 40), M.Fabric, nc)
	for x = -19, -9, 3 do
		box(f, V(2.4, 0.8, 1.4), CFrame.new(p + V(x, 0.8, 18)), C(200, 60, 50), M.Fabric)
		box(f, V(2.2, 1.8, 0.6), CFrame.new(p + V(x, 1.6, 18.8)), C(60, 80, 140), M.Fabric)
	end
	dallah(f, p + V(-14, 0.4, 13), 1)
	local s = box(f, V(1, 1, 1), CFrame.new(p + V(0, 4, 20)), C(0, 0, 0), M.Wood, { Transparency = 1, CanCollide = false })
	label(s, "🏰 AL MASMAK FORTRESS · museum of the 1902 recapture of Riyadh", 2, C(255, 230, 180), 18, 2.2)
	addPerson({ zone = z.id, path = { p + V(0, 0, 18), p + V(20, 0, -18), p + V(-2, 0, -18) } })
end

---------------- AMAZON RAINFOREST (part of the Brazil zone) ----------------
-- Wild animals for the river tour. Models face -Z, pivot = ground point under them.
local function jungleAnimal(kind, s)
	s = s or 1
	local m = Instance.new("Model")
	m.Name = kind
	local nc = { CanCollide = false, CanQuery = false, CanTouch = false }
	local deg = math.rad
	local function P(size, pos, color, mat, rot)
		return box(m, size * s, CFrame.new(pos * s) * (rot or CFrame.new()), color, mat or SMOOTH, nc)
	end
	local function B(d, pos, color, mat)
		return ball(m, d * s, pos * s, color, mat or SMOOTH, nc)
	end
	local function Cyl(len, d, pos, color, mat, rot)
		local p = box(m, V(len, d, d) * s, CFrame.new(pos * s) * (rot or CFrame.new()) * CFrame.Angles(0, deg(90), 0), color, mat or SMOOTH, nc)
		p.Shape = Enum.PartType.Cylinder -- along Z (forward)
		return p
	end
	local function eyes(y, z, x, d, col)
		for _, sx in ipairs({ -1, 1 }) do
			B(d or 0.25, V(sx * x, y, z), col or C(15, 12, 10))
		end
	end
	-- smooth tube along a list of points (snakes): cylinders between points + balls at the joints
	local function tube(pts, diam, color, mat)
		for i = 1, #pts do
			local d = diam(i)
			B(d, pts[i], color, mat)
			if i < #pts then
				local a, b = pts[i], pts[i + 1]
				local dist = (b - a).Magnitude
				if dist > 0.01 then
					local p = box(m, V(dist + 0.05, d, d) * s, CFrame.lookAt(((a + b) / 2) * s, b * s) * CFrame.Angles(0, deg(90), 0), color, mat or SMOOTH, nc)
					p.Shape = Enum.PartType.Cylinder
				end
			end
		end
	end
	-- flat round patch lying on top of a body (skin spots)
	local function disc(dia, pos, color, tilt)
		local p = box(m, V(0.08, dia, dia * 1.4) * s, CFrame.new(pos * s) * (tilt or CFrame.new()) * CFrame.Angles(0, 0, deg(90)), color, SMOOTH, nc)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	local function snakeHead(at, look, skin, belly)
		-- head at point `at`, pointing along `look` (flat), slightly raised
		local cf = CFrame.lookAt(at * s, (at + look) * s)
		local function H(size, pos, color, mat, rot)
			return box(m, size * s, cf * CFrame.new(pos * s) * (rot or CFrame.new()), color, mat or SMOOTH, nc)
		end
		H(V(1.15, 0.62, 1.7), V(0, 0.08, -0.7), skin, M.Slate) -- skull
		H(V(0.9, 0.48, 1.0), V(0, 0.02, -1.85), skin, M.Slate) -- snout
		H(V(0.95, 0.22, 2.4), V(0, -0.26, -1.1), belly, M.Slate) -- yellow chin
		H(V(0.75, 0.2, 0.5), V(0, 0.3, -2.25), skin, M.Slate, CFrame.Angles(deg(-14), 0, 0))
		for _, sx in ipairs({ -1, 1 }) do
			H(V(0.06, 0.16, 1.6), V(sx * 0.58, 0.2, -0.25), C(15, 14, 10)) -- dark stripe behind the eye
			H(V(0.06, 0.1, 1.5), V(sx * 0.58, 0.06, -0.2), C(205, 120, 45)) -- orange stripe
			local e = box(m, V(0.3, 0.3, 0.3) * s, cf * CFrame.new(V(sx * 0.42, 0.42, -1.3) * s), C(190, 140, 40), SMOOTH, nc)
			e.Shape = Enum.PartType.Ball
			e.Reflectance = 0.25
			H(V(0.05, 0.2, 0.06), V(sx * 0.5, 0.44, -1.32), C(10, 8, 6)) -- slit pupil
			H(V(0.12, 0.08, 0.12), V(sx * 0.18, 0.28, -2.3), C(10, 8, 6)) -- nostrils on top of the snout
		end
		H(V(0.05, 0.03, 0.7), V(0.06, -0.08, -2.7), C(170, 25, 35), SMOOTH, CFrame.Angles(0, deg(8), 0)) -- forked tongue
		H(V(0.05, 0.03, 0.7), V(-0.06, -0.08, -2.7), C(170, 25, 35), SMOOTH, CFrame.Angles(0, deg(-8), 0))
	end
	if kind == "anaconda" then
		-- GREEN ANACONDA swimming: olive body in an S-curve, half under the surface, black oval blotches
		local skin, spot, belly = C(74, 88, 38), C(18, 18, 12), C(196, 172, 78)
		local n = 34
		local pts = {}
		for i = 0, n - 1 do
			table.insert(pts, V(math.sin(i * 0.38) * 1.5 * math.min(1, i / 6), 0, 0.2 + i * 0.85))
		end
		local function diam(i)
			local t = (i - 1) / (n - 1)
			return 0.55 + 1.25 * math.sin(math.pi * math.min(1, 0.1 + t * 0.95))
		end
		tube(pts, diam, skin, M.Slate)
		for i = 3, n - 2, 2 do
			local d = diam(i)
			local side = (i % 4 == 1) and 1 or -1
			disc(d * 0.5, pts[i] + V(side * d * 0.18, d * 0.47, 0), spot)
		end
		snakeHead(V(0, 0.25, 0.3), V(0, 0, -1), skin, belly)
	elseif kind == "anacondaCoil" then
		-- big anaconda coiled up, head raised, resting on a log
		local skin, spot, belly = C(74, 88, 38), C(18, 18, 12), C(196, 172, 78)
		local pts = {}
		local n = 44
		for i = 0, n - 1 do
			local a = i * 0.36
			local r = 3.1 - i * 0.045
			table.insert(pts, V(math.cos(a) * r, 0.7 + i * 0.03, math.sin(a) * r))
		end
		local function diam(i)
			local t = (i - 1) / (n - 1)
			return 0.5 + 1.1 * math.sin(math.pi * (0.3 + 0.7 * t))
		end
		tube(pts, diam, skin, M.Slate)
		for i = 3, n - 2, 3 do
			local d = diam(i)
			disc(d * 0.5, pts[i] + V(0, d * 0.47, 0), spot)
		end
		-- neck rising out of the coil to the head
		local neck = { pts[1], V(pts[1].X - 0.6, 1.6, pts[1].Z - 1.2), V(pts[1].X - 0.9, 2.5, pts[1].Z - 2.3) }
		tube(neck, function() return 1.2 end, skin, M.Slate)
		snakeHead(neck[3] + V(0, 0.2, -0.3), V(-0.3, 0, -1).Unit, skin, belly)
	elseif kind == "caiman" or kind == "caimanBask" then
		-- BLACK CAIMAN: near-black armoured back, pale bands on the flanks, bony eye ridges.
		-- y = 0 is the water surface (floating) or the ground (basking with the mouth open to cool down)
		local bask = kind == "caimanBask"
		local skin, dark, band, jaw = C(30, 32, 28), C(18, 19, 16), C(120, 116, 86), C(150, 142, 108)
		local y0 = bask and 0.7 or -0.15
		P(V(2.5, 1.05, 5.6), V(0, y0, 0), skin, M.Slate) -- body
		P(V(2.2, 0.5, 5.2), V(0, y0 - 0.55, 0), jaw, M.Slate) -- belly
		for zz = -2.4, 2.4, 0.68 do -- armour scutes in four rows
			for _, x in ipairs({ -0.8, -0.32, 0.32, 0.8 }) do
				P(V(0.3, 0.24, 0.48), V(x, y0 + 0.6, zz), dark, M.Slate)
			end
		end
		for _, zz in ipairs({ -1.8, -0.4, 1.0, 2.2 }) do -- pale flank bands
			for _, sx in ipairs({ -1, 1 }) do
				P(V(0.06, 0.55, 0.32), V(sx * 1.26, y0 - 0.15, zz), band, M.Slate)
			end
		end
		P(V(1.9, 0.9, 1.5), V(0, y0 - 0.05, -3.4), skin, M.Slate) -- neck
		for _, x in ipairs({ -0.5, 0.5 }) do
			P(V(0.35, 0.3, 0.45), V(x, y0 + 0.45, -3.3), dark, M.Slate) -- nuchal scutes
		end
		-- head on a hinge so the basking caiman can open its jaws
		local hinge = CFrame.new(V(0, y0 - 0.1, -4.1) * s) * CFrame.Angles(bask and deg(30) or 0, 0, 0)
		local base = CFrame.new(V(0, y0 - 0.1, -4.1) * s)
		local function Hd(size, pos, color, mat, top)
			return box(m, size * s, (top and hinge or base) * CFrame.new(pos * s), color, mat or SMOOTH, nc)
		end
		Hd(V(1.6, 0.6, 1.6), V(0, 0.25, -0.8), skin, M.Slate, true) -- skull
		Hd(V(1.2, 0.42, 2.7), V(0, 0.15, -2.9), skin, M.Slate, true) -- snout
		Hd(V(0.95, 0.4, 0.6), V(0, 0.15, -4.4), skin, M.Slate, true)
		Hd(V(0.9, 0.12, 0.25), V(0, 0.6, -1.5), dark, M.Slate, true) -- bony ridge
		for _, sx in ipairs({ -1, 1 }) do
			local eb = box(m, V(0.6, 0.6, 0.6) * s, hinge * CFrame.new(V(sx * 0.48, 0.55, -0.9) * s), skin, M.Slate, nc)
			eb.Shape = Enum.PartType.Ball
			local e = box(m, V(0.3, 0.3, 0.3) * s, hinge * CFrame.new(V(sx * 0.5, 0.72, -1.08) * s), C(214, 160, 40), SMOOTH, nc)
			e.Shape = Enum.PartType.Ball
			e.Reflectance = 0.3
			Hd(V(0.04, 0.2, 0.05), V(sx * 0.53, 0.74, -1.21), C(8, 8, 6), SMOOTH, true) -- slit pupil
			local nb = box(m, V(0.28, 0.28, 0.28) * s, hinge * CFrame.new(V(sx * 0.15, 0.36, -4.45) * s), dark, M.Slate, nc)
			nb.Shape = Enum.PartType.Ball
			for zz = -1.4, -4.2, -0.36 do -- upper teeth
				Hd(V(0.07, 0.18, 0.07), V(sx * 0.52, -0.12, zz), C(236, 230, 205), SMOOTH, true)
			end
		end
		-- lower jaw (stays put) with a pale pink mouth when open
		Hd(V(1.15, 0.34, 3.8), V(0, -0.25, -2.4), jaw, M.Slate)
		if bask then
			Hd(V(0.95, 0.05, 3.4), V(0, -0.06, -2.4), C(225, 190, 160), SMOOTH)
			Hd(V(0.85, 0.05, 2.8), V(0, -0.08, -2.6), C(225, 190, 160), SMOOTH, true)
		end
		for _, sx in ipairs({ -1, 1 }) do
			for zz = -1.2, -4.0, -0.4 do -- lower teeth
				Hd(V(0.07, 0.16, 0.07), V(sx * 0.48, 0.0, zz), C(236, 230, 205))
			end
		end
		-- splayed legs with webbed feet
		for _, sx in ipairs({ -1, 1 }) do
			for _, zz in ipairs({ -2.1, 2.0 }) do
				P(V(1.3, 0.45, 0.7), V(sx * 1.6, y0 - 0.25, zz), skin, M.Slate, CFrame.Angles(0, deg(sx * (zz < 0 and -25 or 25)), deg(sx * -18)))
				P(V(0.9, 0.18, 0.9), V(sx * 2.25, y0 - 0.55, zz + (zz < 0 and -0.3 or 0.3)), dark, M.Slate)
			end
		end
		-- long tail with a double crest that joins into one
		for i = 1, 9 do
			local t = i / 9
			local w, h = 2.1 * (1 - t) + 0.3, 0.95 * (1 - t * 0.8)
			local zz = 2.9 + i * 1.0
			local x = (bask and math.sin(i * 0.5) * 0.5) or 0
			P(V(w, h, 1.1), V(x, y0 - 0.1, zz), skin, M.Slate)
			if i <= 5 then
				for _, sx in ipairs({ -1, 1 }) do
					P(V(0.14, 0.32, 0.6), V(x + sx * w * 0.3, y0 - 0.1 + h / 2 + 0.14, zz), dark, M.Slate)
				end
			else
				P(V(0.14, 0.34, 0.7), V(x, y0 - 0.1 + h / 2 + 0.15, zz), dark, M.Slate)
			end
		end
	elseif kind == "piranhaSchool" then
		-- a shoal of red-bellied piranhas (front = -Z)
		local silver, red = C(120, 128, 130), C(205, 60, 40)
		for k = 1, 11 do
			local o = V((math.random() - 0.5) * 6, (math.random() - 0.5) * 2.4, (math.random() - 0.5) * 7)
			local function F(size, pos, color, rot)
				return box(m, size * s, CFrame.new((o + pos) * s) * (rot or CFrame.new()), color, SMOOTH, nc)
			end
			F(V(0.45, 0.95, 1.3), V(0, 0, 0), silver)
			F(V(0.42, 0.42, 1.0), V(0, -0.32, -0.05), red)
			F(V(0.08, 0.7, 0.6), V(0, 0, 0.9), silver:Lerp(C(0, 0, 0), 0.3))
			F(V(0.06, 0.4, 0.4), V(0, 0.5, 0.1), silver:Lerp(C(0, 0, 0), 0.3))
			for _, sx in ipairs({ -1, 1 }) do
				F(V(0.06, 0.14, 0.14), V(sx * 0.23, 0.12, -0.45), C(10, 10, 10))
			end
			F(V(0.3, 0.08, 0.2), V(0, -0.2, -0.66), C(245, 245, 235)) -- teeth
		end
	elseif kind == "arapaima" then
		-- ARAPAIMA: one of the biggest river fish in the world, olive front and red-scaled tail
		local olive, red, dark = C(88, 96, 80), C(160, 50, 40), C(45, 48, 42)
		P(V(1.6, 1.5, 3), V(0, 0, -2.2), olive)
		P(V(1.5, 1.45, 3), V(0, 0, 0.6), olive:Lerp(red, 0.4))
		P(V(1.3, 1.3, 2.4), V(0, 0, 3.2), red)
		P(V(0.9, 1.0, 1.4), V(0, 0, 5), red)
		P(V(0.2, 1.8, 1.4), V(0, 0, 6.2), red:Lerp(dark, 0.3)) -- tail fan
		P(V(1.3, 1.0, 1.3), V(0, 0.1, -4.3), dark) -- flat bony head
		P(V(1.1, 0.4, 0.6), V(0, -0.25, -5.1), dark)
		P(V(0.15, 0.7, 2.6), V(0, 0.95, 3.4), red:Lerp(dark, 0.4)) -- dorsal fin
		P(V(0.15, 0.6, 2.4), V(0, -0.9, 3.4), red:Lerp(dark, 0.4))
		for _, sx in ipairs({ -1, 1 }) do
			B(0.3, V(sx * 0.6, 0.3, -4.6), C(220, 190, 60))
			P(V(0.1, 0.5, 0.8), V(sx * 0.8, -0.4, -2.8), olive, nil, CFrame.Angles(0, 0, deg(sx * 30)))
			for zz = 0, 3, 1 do -- red scale edges
				P(V(0.05, 0.9, 0.12), V(sx * 0.74, 0, zz), C(200, 70, 50))
			end
		end
	elseif kind == "eel" then
		-- ELECTRIC EEL: long dark body with an orange belly line, tiny sparks
		local skin, belly = C(52, 50, 44), C(210, 120, 50)
		local pts = {}
		for i = 0, 15 do
			table.insert(pts, V(math.sin(i * 0.55) * 0.9, 0, i * 0.6))
		end
		tube(pts, function(i)
			return 0.55 + 0.25 * math.sin(math.pi * math.min(1, (i - 1) / 15 + 0.1))
		end, skin, M.Slate)
		for i = 2, 14, 3 do
			B(0.25, pts[i] + V(0, -0.28, 0), belly)
			local sp = ball(m, 0.18 * s, (pts[i] + V(0, 0.35, 0)) * s, C(120, 220, 255), M.Neon, nc)
			sp.Name = "Spark"
		end
		eyes(0.12, -0.2, 0.2, 0.12, C(20, 20, 20))
	elseif kind == "stingray" then
		-- freshwater stingray lying on the river bed: round brown disc with orange eye-spots
		local skin = C(110, 86, 58)
		local d = box(m, V(0.35, 4.2, 4.2) * s, CFrame.new(V(0, 0.18, 0) * s) * CFrame.Angles(0, 0, deg(90)), skin, M.Sand, nc)
		d.Shape = Enum.PartType.Cylinder
		for k = 0, 9 do
			local a = k * 0.63
			local r = 0.9 + (k % 3) * 0.45
			local spot = box(m, V(0.05, 0.5, 0.5) * s, CFrame.new(V(math.cos(a) * r, 0.37, math.sin(a) * r) * s) * CFrame.Angles(0, 0, deg(90)), C(225, 140, 50), SMOOTH, nc)
			spot.Shape = Enum.PartType.Cylinder
		end
		P(V(0.15, 0.12, 3.6), V(0, 0.18, 3.6), skin) -- tail
		P(V(0.06, 0.25, 0.4), V(0, 0.3, 4.6), C(60, 50, 40)) -- spine
		eyes(0.45, -0.9, 0.35, 0.22, C(30, 25, 20))
	elseif kind == "turtle" or kind == "turtleBask" then
		-- yellow-spotted river turtle
		local shell, skin = C(58, 66, 46), C(75, 82, 60)
		local d = box(m, V(0.9, 3, 3) * s, CFrame.new(V(0, 0.45, 0) * s) * CFrame.Angles(0, 0, deg(90)), shell, M.Slate, nc)
		d.Shape = Enum.PartType.Cylinder
		local d2 = box(m, V(0.5, 2.2, 2.2) * s, CFrame.new(V(0, 1.0, 0) * s) * CFrame.Angles(0, 0, deg(90)), shell:Lerp(C(0, 0, 0), 0.2), M.Slate, nc)
		d2.Shape = Enum.PartType.Cylinder
		B(0.9, V(0, 0.4, -1.9), skin)
		for _, sx in ipairs({ -1, 1 }) do
			B(0.22, V(sx * 0.28, 0.6, -2.05), C(240, 200, 40)) -- yellow head spots
			P(V(1.2, 0.2, 0.6), V(sx * 1.5, 0.3, -0.8), skin, nil, CFrame.Angles(0, deg(sx * -25), 0))
			P(V(0.9, 0.2, 0.5), V(sx * 1.3, 0.3, 1.0), skin, nil, CFrame.Angles(0, deg(sx * 25), 0))
		end
	elseif kind == "catfish" then
		-- big whiskered catfish on the bottom
		local grey = C(95, 92, 84)
		P(V(1.3, 0.9, 2.6), V(0, 0, -0.6), grey)
		P(V(1.0, 0.75, 2.4), V(0, 0, 1.8), grey:Lerp(C(150, 140, 110), 0.2))
		P(V(0.15, 1.1, 1), V(0, 0, 3.4), grey)
		P(V(1.4, 0.6, 0.8), V(0, -0.05, -2.2), grey:Lerp(C(0, 0, 0), 0.2))
		for _, sx in ipairs({ -1, 1 }) do
			for _, a in ipairs({ 20, 45 }) do
				P(V(0.06, 0.06, 1.6), V(sx * 0.7, -0.1, -2.9), C(60, 58, 50), nil, CFrame.Angles(0, deg(sx * a), 0))
			end
			B(0.18, V(sx * 0.6, 0.2, -2.3), C(15, 15, 15))
		end
	elseif kind == "beetles" then
		-- diving beetles: shiny black with a golden rim, swimming in a little group
		for k = 1, 6 do
			local o = V((math.random() - 0.5) * 3, (math.random() - 0.5) * 1, (math.random() - 0.5) * 3)
			box(m, V(0.5, 0.25, 0.75) * s, CFrame.new(o * s), C(20, 24, 18), SMOOTH, { CanCollide = false, CanQuery = false, CanTouch = false, Reflectance = 0.35 })
			box(m, V(0.56, 0.1, 0.8) * s, CFrame.new((o - V(0, 0.08, 0)) * s), C(190, 160, 60), SMOOTH, nc)
			for _, sx in ipairs({ -1, 1 }) do
				box(m, V(0.5, 0.05, 0.08) * s, CFrame.new((o + V(sx * 0.4, -0.05, 0.2)) * s) * CFrame.Angles(0, deg(sx * 25), 0), C(30, 30, 25), SMOOTH, nc)
			end
		end
	elseif kind == "striders" then
		-- water striders skating on the surface (y = 0 is the surface)
		for k = 1, 5 do
			local o = V((math.random() - 0.5) * 8, 0.08, (math.random() - 0.5) * 8)
			local yaw = CFrame.Angles(0, math.random() * 6.28, 0)
			local base = CFrame.new(o * s) * yaw
			box(m, V(0.12, 0.1, 0.7) * s, base, C(40, 35, 28), SMOOTH, nc)
			for _, sx in ipairs({ -1, 1 }) do
				for _, zz in ipairs({ -0.3, 0, 0.35 }) do
					box(m, V(1.1, 0.03, 0.03) * s, base * CFrame.new(V(sx * 0.55, -0.04, zz) * s) * CFrame.Angles(0, deg(zz * 60 * sx), 0), C(40, 35, 28), SMOOTH, nc)
				end
			end
		end
	elseif kind == "dragonfly" then
		local body = math.random() < 0.5 and C(40, 120, 220) or C(200, 50, 40)
		P(V(0.14, 0.14, 1.6), V(0, 0, 0.3), body)
		B(0.3, V(0, 0, -0.6), body)
		for _, sx in ipairs({ -1, 1 }) do
			for _, zz in ipairs({ -0.3, 0.05 }) do
				local w = box(m, V(1.2, 0.02, 0.28) * s, CFrame.new(V(sx * 0.65, 0.08, zz) * s), C(230, 240, 255), M.Glass, nc)
				w.Transparency = 0.5
			end
		end
	elseif kind == "jaguar" then
		local fur, light, spot, eye = C(212, 158, 64), C(242, 226, 186), C(28, 20, 14), C(225, 195, 60)
		P(V(2.5, 2.3, 5.4), V(0, 3.3, 0), fur, M.Fabric)
		B(2.8, V(0, 3.4, -2.3), fur, M.Fabric)
		B(2.7, V(0, 3.35, 2.3), fur, M.Fabric)
		P(V(2.1, 0.6, 4.8), V(0, 2.2, 0), light, M.Fabric)
		for _, x in ipairs({ -0.85, 0.85 }) do
			for _, zz in ipairs({ -2.3, 2.3 }) do
				P(V(0.95, 1.7, 1.15), V(x, 2.2, zz), fur, M.Fabric)
				P(V(0.8, 1.4, 0.85), V(x, 0.85, zz + 0.1), fur, M.Fabric)
				P(V(0.95, 0.4, 1.2), V(x, 0.2, zz - 0.15), light, M.Fabric)
			end
		end
		-- neck and head lowered to drink
		P(V(1.7, 1.7, 1.8), V(0, 3.1, -3.5), fur, M.Fabric, CFrame.Angles(deg(30), 0, 0))
		B(2.1, V(0, 2.6, -4.6), fur, M.Fabric)
		P(V(1.3, 0.95, 1.1), V(0, 2.15, -5.35), light, M.Fabric)
		P(V(0.5, 0.32, 0.25), V(0, 2.45, -5.92), C(60, 35, 30))
		P(V(0.9, 0.1, 0.5), V(0, 1.72, -5.6), C(40, 25, 20))
		eyes(2.95, -5.4, 0.42, 0.26, eye)
		for _, x in ipairs({ -0.68, 0.68 }) do
			B(0.65, V(x, 3.55, -4.4), fur, M.Fabric)
			B(0.35, V(x, 3.55, -4.62), C(40, 30, 25), M.Fabric)
			for k = -1, 1 do
				P(V(1.3, 0.05, 0.05), V(x * 1.3, 2.15 + k * 0.12, -5.45), C(240, 240, 235))
			end
		end
		-- rosettes (little rings of dark spots) on the back and both flanks
		for i = 1, 24 do
			local zz = -2.5 + (i % 8) * 0.7
			local side = (i <= 8) and 1 or ((i <= 16) and -1 or 0)
			local cx, cy = side * 1.22, 3.1 + (i % 3) * 0.5
			if side == 0 then
				cx, cy = ((i % 2) - 0.5) * 0.9, 4.42
			end
			for k = 0, 2 do
				local a = k * 2.1 + i
				local ox, oy = math.cos(a) * 0.24, math.sin(a) * 0.24
				if side == 0 then
					B(0.3, V(cx + ox, cy, zz + oy), spot, M.Fabric)
				else
					B(0.3, V(cx, cy + oy, zz + ox), spot, M.Fabric)
				end
			end
		end
		-- long tail with dark rings
		for k = 0, 7 do
			B(0.64 - k * 0.03, V(0, 3.3 - k * 0.3 + math.max(0, k - 5) * 0.45, 3.5 + k * 0.72), (k % 2 == 0 and k > 3) and spot or fur, M.Fabric)
		end
	elseif kind == "otter" then
		-- giant river otter: long sleek dark-brown body, cream throat, flat paddle tail
		local fur, throat = C(70, 50, 35), C(225, 210, 180)
		Cyl(4.4, 1.5, V(0, 0.6, 0), fur, M.Fabric)
		B(1.5, V(0, 0.6, -2.2), fur, M.Fabric)
		B(1.2, V(0, 0.85, -3.1), fur, M.Fabric)
		P(V(0.9, 0.5, 0.6), V(0, 0.55, -3.3), throat, M.Fabric)
		P(V(0.35, 0.25, 0.2), V(0, 0.95, -3.72), C(20, 15, 12))
		eyes(1.15, -3.55, 0.32, 0.18)
		P(V(0.9, 0.2, 2.6), V(0, 0.5, 3.4), fur, M.Fabric)
	elseif kind == "harpy" then
		-- harpy eagle: grey head with a split crest, black chest band, white belly, huge talons
		local grey, black, white = C(150, 150, 155), C(30, 30, 32), C(240, 238, 232)
		P(V(1.8, 2.6, 1.6), V(0, 2.4, 0), white, M.Fabric, CFrame.Angles(deg(-10), 0, 0))
		P(V(1.85, 0.8, 1.65), V(0, 3.5, -0.1), black, M.Fabric)
		for _, sx in ipairs({ -1, 1 }) do
			P(V(0.4, 2.8, 2), V(sx * 1.05, 2.5, 0.3), C(45, 45, 48), M.Fabric, CFrame.Angles(deg(-10), 0, 0))
			P(V(0.3, 0.9, 0.3), V(sx * 0.5, 0.75, -0.3), C(230, 190, 60))
			P(V(0.2, 0.15, 0.7), V(sx * 0.5, 0.25, -0.55), C(30, 30, 30))
			P(V(0.2, 1, 0.5), V(sx * 0.35, 5.2, 0.3), grey, M.Fabric, CFrame.Angles(deg(-25), 0, deg(sx * 15)))
		end
		B(1.6, V(0, 4.4, -0.2), grey, M.Fabric)
		P(V(0.45, 0.6, 0.7), V(0, 4.2, -1.05), C(40, 40, 40), SMOOTH, CFrame.Angles(deg(20), 0, 0))
		eyes(4.6, -0.85, 0.4, 0.22, C(60, 40, 20))
		P(V(1.2, 2.2, 0.3), V(0, 1.4, 1.1), C(80, 80, 85), M.Fabric, CFrame.Angles(deg(15), 0, 0))
	elseif kind == "capybara" then
		local fur, dark = C(135, 98, 62), C(90, 62, 40)
		P(V(2.2, 2.1, 3.8), V(0, 1.85, 0), fur, M.Fabric)
		B(2.3, V(0, 1.9, 1.5), fur, M.Fabric)
		B(2.1, V(0, 2, -1.2), fur, M.Fabric)
		P(V(1.3, 1.5, 1.8), V(0, 2.3, -2.6), fur, M.Fabric)
		P(V(1.1, 1.1, 0.5), V(0, 2.05, -3.55), dark, M.Fabric)
		eyes(2.75, -3.1, 0.6, 0.22)
		for _, x in ipairs({ -0.45, 0.45 }) do
			B(0.45, V(x, 3.15, -2.2), dark, M.Fabric)
		end
		for _, x in ipairs({ -0.7, 0.7 }) do
			for _, zz in ipairs({ -1.3, 1.3 }) do
				P(V(0.6, 0.9, 0.6), V(x, 0.45, zz), dark, M.Fabric)
			end
		end
	elseif kind == "dolphin" then
		-- Amazon pink river dolphin (boto): pink body, long thin beak, round forehead, low ridge
		local pink, belly = C(236, 158, 170), C(248, 205, 210)
		Cyl(6, 2.1, V(0, 1.1, 0), pink, M.SmoothPlastic)
		B(2.1, V(0, 1.1, -3), pink)
		B(1.9, V(0, 1.35, -3.5), pink) -- melon
		Cyl(2.2, 0.5, V(0, 0.95, -5.1), pink)
		Cyl(4, 1.6, V(0, 0.9, 0.4), belly)
		Cyl(2.6, 1.2, V(0, 1.15, 3.9), pink)
		P(V(3.4, 0.25, 1.1), V(0, 1.15, 5.5), pink)
		P(V(0.25, 0.5, 2.2), V(0, 2.25, 0.8), pink)
		for _, sx in ipairs({ -1, 1 }) do
			P(V(1.6, 0.2, 0.9), V(sx * 1.3, 0.5, -1.6), pink, SMOOTH, CFrame.Angles(0, sx * deg(30), sx * deg(-20)))
		end
		eyes(1.35, -3.9, 0.75, 0.16)
	elseif kind == "macaw" or kind == "macawFly" then
		-- scarlet macaw
		local red, yellow, blue = C(220, 30, 35), C(250, 200, 30), C(30, 80, 200)
		local fly = kind == "macawFly"
		P(V(0.8, 0.85, 1.8), V(0, 1.6, 0), red, M.Fabric, (not fly) and CFrame.Angles(deg(-55), 0, 0) or nil)
		B(0.85, V(0, fly and 1.8 or 2.45, fly and -1.1 or -0.4), red, M.Fabric)
		P(V(0.35, 0.45, 0.35), V(0, fly and 1.65 or 2.3, fly and -1.6 or -0.9), C(235, 230, 215))
		P(V(0.25, 0.3, 0.3), V(0, fly and 1.5 or 2.15, fly and -1.75 or -1.05), C(30, 30, 30))
		B(0.25, V(0.3, fly and 1.95 or 2.6, fly and -1.2 or -0.55), C(250, 250, 250))
		B(0.25, V(-0.3, fly and 1.95 or 2.6, fly and -1.2 or -0.55), C(250, 250, 250))
		if fly then
			for _, sx in ipairs({ -1, 1 }) do
				P(V(2.2, 0.15, 1.1), V(sx * 1.4, 1.75, 0), red, M.Fabric, CFrame.Angles(0, 0, sx * deg(12)))
				P(V(1.2, 0.14, 1), V(sx * 2.9, 1.95, 0.2), yellow, M.Fabric, CFrame.Angles(0, 0, sx * deg(12)))
				P(V(1.4, 0.13, 0.9), V(sx * 4.1, 2.2, 0.35), blue, M.Fabric, CFrame.Angles(0, 0, sx * deg(12)))
			end
			P(V(0.35, 0.1, 3.2), V(0, 1.55, 2.4), red, M.Fabric)
			P(V(0.3, 0.08, 1.4), V(0, 1.52, 3.9), blue, M.Fabric)
		else
			for _, sx in ipairs({ -1, 1 }) do
				P(V(0.2, 0.7, 1.5), V(sx * 0.45, 1.55, 0.2), yellow, M.Fabric, CFrame.Angles(deg(-55), 0, 0))
				P(V(0.2, 0.6, 1.2), V(sx * 0.45, 1.05, 0.75), blue, M.Fabric, CFrame.Angles(deg(-55), 0, 0))
			end
			P(V(0.3, 2.6, 0.12), V(0, 0.2, 0.9), red, M.Fabric, CFrame.Angles(deg(-12), 0, 0))
			P(V(0.25, 1.2, 0.1), V(0, -1.3, 1.2), blue, M.Fabric, CFrame.Angles(deg(-12), 0, 0))
		end
	elseif kind == "toucan" then
		local black, white, beak = C(20, 20, 22), C(250, 245, 230), C(250, 140, 20)
		P(V(0.9, 1.6, 0.9), V(0, 1.4, 0), black, M.Fabric, CFrame.Angles(deg(-15), 0, 0))
		P(V(0.92, 0.6, 0.3), V(0, 1.9, -0.4), white, M.Fabric)
		B(0.9, V(0, 2.35, -0.1), black, M.Fabric)
		P(V(0.45, 0.6, 1.8), V(0, 2.3, -1.3), beak, SMOOTH)
		P(V(0.47, 0.25, 0.4), V(0, 2.55, -2.05), C(20, 20, 20))
		B(0.3, V(0.33, 2.5, -0.3), C(100, 200, 255))
		B(0.3, V(-0.33, 2.5, -0.3), C(100, 200, 255))
		P(V(0.5, 1.2, 0.15), V(0, 0.5, 0.45), black, M.Fabric, CFrame.Angles(deg(-15), 0, 0))
	elseif kind == "sloth" then
		-- hangs UNDER a branch: pivot is the branch line
		local fur, face = C(140, 120, 95), C(215, 195, 165)
		P(V(1.8, 1.5, 3), V(0, -1.4, 0), fur, M.Fabric)
		B(1.6, V(0, -1.2, -1.8), fur, M.Fabric)
		B(1.1, V(0, -1.1, -2.2), face, M.Fabric)
		P(V(0.8, 0.22, 0.12), V(0, -0.95, -2.75), C(60, 45, 35)) -- dark eye stripe
		B(0.2, V(0.27, -0.95, -2.78), C(10, 10, 10))
		B(0.2, V(-0.27, -0.95, -2.78), C(10, 10, 10))
		B(0.2, V(0, -1.3, -2.8), C(40, 30, 25))
		for _, sx in ipairs({ -1, 1 }) do
			for _, zz in ipairs({ -1.1, 1.1 }) do
				P(V(0.45, 1.6, 0.45), V(sx * 0.7, -0.55, zz), fur, M.Fabric)
				P(V(0.2, 0.35, 0.5), V(sx * 0.7, 0.2, zz), C(60, 50, 40)) -- claws
			end
		end
	elseif kind == "monkey" then
		-- capuchin-like monkey sitting on a branch
		local fur, face = C(90, 65, 40), C(230, 200, 160)
		P(V(1, 1.4, 0.8), V(0, 1.1, 0), fur, M.Fabric)
		B(1, V(0, 2.1, -0.1), fur, M.Fabric)
		P(V(0.65, 0.6, 0.2), V(0, 2.05, -0.55), face, M.Fabric)
		B(0.15, V(0.17, 2.15, -0.66), C(10, 10, 10))
		B(0.15, V(-0.17, 2.15, -0.66), C(10, 10, 10))
		B(0.35, V(0.5, 2.15, -0.05), face, M.Fabric)
		B(0.35, V(-0.5, 2.15, -0.05), face, M.Fabric)
		for _, sx in ipairs({ -1, 1 }) do
			P(V(0.3, 1.2, 0.3), V(sx * 0.6, 1.0, -0.2), fur, M.Fabric, CFrame.Angles(deg(30), 0, 0))
			P(V(0.35, 0.35, 1), V(sx * 0.35, 0.3, -0.5), fur, M.Fabric)
		end
		for i = 0, 6 do
			local a = deg(i * 22)
			P(V(0.25, 0.25, 0.6), V(0, 0.5 - math.sin(a) * 1.4, 0.4 + i * 0.05 + math.cos(a) * 0.3), fur, M.Fabric)
		end
	elseif kind == "butterfly" then
		-- blue morpho
		local blue, edge = C(30, 140, 255), C(15, 20, 40)
		P(V(0.12, 0.12, 0.7), V(0, 0, 0), edge)
		for _, sx in ipairs({ -1, 1 }) do
			P(V(0.85, 0.06, 0.8), V(sx * 0.48, 0.12, -0.1), blue, M.Neon, CFrame.Angles(0, 0, sx * deg(25)))
			P(V(0.6, 0.05, 0.55), V(sx * 0.4, 0.1, 0.35), blue:Lerp(edge, 0.3), M.Neon, CFrame.Angles(0, 0, sx * deg(25)))
		end
	elseif kind == "frog" then
		-- poison dart frog
		local col = pick({ C(30, 110, 230), C(240, 70, 30), C(250, 210, 30) })
		P(V(0.7, 0.4, 0.9), V(0, 0.25, 0), col)
		B(0.55, V(0, 0.35, -0.35), col)
		B(0.22, V(0.2, 0.55, -0.45), C(10, 10, 10))
		B(0.22, V(-0.2, 0.55, -0.45), C(10, 10, 10))
		B(0.22, V(0.1, 0.45, 0.2), C(10, 10, 10))
		B(0.18, V(-0.15, 0.42, 0), C(10, 10, 10))
	end
	m.WorldPivot = CFrame.new()
	return m
end

-- jungle plants
local LEAF = { C(40, 92, 38), C(52, 105, 40), C(32, 78, 34), C(66, 118, 46), C(45, 85, 30) }
local BARK = C(118, 108, 92)
-- layered foliage: several tilted leaf "plates" instead of one round blob
local LEAF_NC = { CanCollide = false, CanQuery = false, CanTouch = false }
local function leafCluster(f, c, size, n)
	local col = pick(LEAF)
	for _ = 1, n or 6 do
		local off = V(rng:NextNumber(-0.5, 0.5) * size, rng:NextNumber(-0.22, 0.3) * size, rng:NextNumber(-0.5, 0.5) * size)
		local d = size * rng:NextNumber(0.55, 0.85)
		local p = box(f, V(size * rng:NextNumber(0.14, 0.24), d, d), CFrame.new(c + off) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), rng:NextNumber(0, 6.28), math.rad(90) + rng:NextNumber(-0.25, 0.25)), col:Lerp(pick(LEAF), 0.5), M.LeafyGrass, LEAF_NC)
		p.Shape = Enum.PartType.Cylinder
	end
end
-- elephant-ear / monstera: big flat leaves on stalks
local function bigLeaf(f, p)
	for _ = 1, 5 do
		local a = rng:NextNumber(0, 6.28)
		local h = rng:NextNumber(2.5, 5.5)
		local top = p + V(math.cos(a) * 1.3, h, math.sin(a) * 1.3)
		box(f, V(0.25, h, 0.25), CFrame.lookAt((p + top) / 2, top) * CFrame.Angles(math.rad(90), 0, 0), C(80, 130, 50), M.Grass, LEAF_NC)
		local d = rng:NextNumber(3.5, 5.5)
		local leaf = box(f, V(0.15, d, d * 0.8), CFrame.new(top) * CFrame.Angles(0, -a, 0) * CFrame.new(d * 0.42, 0, 0) * CFrame.Angles(0, 0, math.rad(90) - rng:NextNumber(0.4, 0.8)), pick({ C(50, 120, 40), C(60, 135, 45), C(40, 100, 35) }), M.Grass, LEAF_NC)
		leaf.Shape = Enum.PartType.Cylinder
	end
end
-- moss-covered fallen log
local function mossLog(f, p, yaw)
	local len = rng:NextNumber(10, 18)
	local log = box(f, V(len, 2.4, 2.4), CFrame.new(p + V(0, 1, 0)) * CFrame.Angles(0, yaw, rng:NextNumber(-0.08, 0.08)), C(90, 72, 55), M.Wood)
	log.Shape = Enum.PartType.Cylinder
	for k = 1, 3 do
		ball(f, rng:NextNumber(1.4, 2.4), (log.CFrame * CFrame.new(rng:NextNumber(-len / 2, len / 2), 1, 0)).Position, C(70, 110, 45), M.Grass, LEAF_NC)
	end
end
local function kapok(f, p, h)
	h = h or rng:NextNumber(58, 78)
	vcyl(f, h, 5, p + V(0, h / 2, 0), BARK, M.Wood)
	vcyl(f, h * 0.3, 7, p + V(0, h * 0.15, 0), BARK, M.Wood)
	for i = 0, 5 do -- buttress roots
		local a = i * 60 + rng:NextNumber(-10, 10)
		wedge(f, V(1, 11, 7), CFrame.new(p) * CFrame.Angles(0, math.rad(a), 0) * CFrame.new(0, 5.5, -5.5), BARK, M.Wood)
	end
	local top = p + V(0, h, 0)
	for i = 0, 4 do
		local a = math.rad(i * 72 + rng:NextNumber(-15, 15))
		local len = rng:NextNumber(14, 20)
		local dir = V(math.cos(a), 0.45, math.sin(a)).Unit
		box(f, V(1.6, 1.6, len), CFrame.lookAt(top - V(0, 6, 0) + dir * len / 2, top - V(0, 6, 0) + dir * len), BARK, M.Wood)
		leafCluster(f, top - V(0, 6, 0) + dir * len + V(0, 3, 0), rng:NextNumber(20, 28), 6)
		-- hanging lianas
		local vp = top - V(0, 6, 0) + dir * len * 0.7
		local vl = rng:NextNumber(14, h * 0.6)
		box(f, V(0.35, vl, 0.35), CFrame.new(vp - V(0, vl / 2, 0)), C(60, 85, 40), M.Grass, { CanCollide = false })
		if rng:NextNumber() < 0.5 then -- bromeliad on the branch
			ball(f, 2.2, top - V(0, 5, 0) + dir * len * 0.4, pick({ C(200, 40, 50), C(230, 120, 30), C(60, 140, 60) }), M.LeafyGrass, { CanCollide = false })
		end
	end
	leafCluster(f, top + V(0, 6, 0), 30, 7)
end
local function understory(f, p)
	local h = rng:NextNumber(14, 26)
	local lean = CFrame.Angles(rng:NextNumber(-0.12, 0.12), 0, rng:NextNumber(-0.12, 0.12))
	local cf = CFrame.new(p) * lean
	local trunk = box(f, V(1.1, h, 1.1), cf * CFrame.new(0, h / 2, 0), C(95, 85, 70), M.Wood)
	trunk.Shape = Enum.PartType.Block
	local top = (cf * CFrame.new(0, h, 0)).Position
	leafCluster(f, top, h * 0.7, 4)
	leafCluster(f, top + V(h * 0.25, -h * 0.15, 0), h * 0.5, 3)
	if rng:NextNumber() < 0.4 then
		box(f, V(0.3, h * 0.5, 0.3), CFrame.new(top + V(h * 0.2, -h * 0.3, 0)), C(60, 85, 40), M.Grass, LEAF_NC)
	end
end
local function acai(f, p)
	local h = rng:NextNumber(22, 32)
	local lean = V(rng:NextNumber(-2, 2), 0, rng:NextNumber(-2, 2))
	local top = p + V(0, h, 0) + lean
	box(f, V(0.7, h, 0.7), CFrame.lookAt((p + top) / 2, top) * CFrame.Angles(math.rad(90), 0, 0), C(120, 110, 90), M.Wood)
	for i = 0, 7 do
		local a = math.rad(i * 45 + rng:NextNumber(-10, 10))
		box(f, V(1.2, 0.15, 8), CFrame.new(top) * CFrame.Angles(0, a, 0) * CFrame.new(0, -1.2, -3.8) * CFrame.Angles(math.rad(-30), 0, 0), C(70, 120, 45), M.LeafyGrass, { CanCollide = false })
	end
	ball(f, 1.2, top - V(0, 1.6, 0), C(70, 30, 70), M.Fabric, { CanCollide = false }) -- berry bunch
end
local function banana(f, p)
	vcyl(f, 5, 1, p + V(0, 2.5, 0), C(110, 140, 60), M.Wood)
	for i = 0, 5 do
		local a = math.rad(i * 60 + rng:NextNumber(-12, 12))
		box(f, V(2, 0.12, 7), CFrame.new(p + V(0, 5, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0.8, -3.2) * CFrame.Angles(math.rad(25), 0, 0), C(80, 150, 50), M.Grass, { CanCollide = false })
	end
end
local function fern(f, p)
	for i = 0, 6 do
		local a = math.rad(i * 51)
		box(f, V(1.1, 0.12, 4.2), CFrame.new(p) * CFrame.Angles(0, a, 0) * CFrame.new(0, 1, -1.8) * CFrame.Angles(math.rad(30), 0, 0), C(55, 115, 45), M.Grass, { CanCollide = false })
	end
end
local function heliconia(f, p)
	for i = 0, 2 do
		local q = p + V(rng:NextNumber(-1.5, 1.5), 0, rng:NextNumber(-1.5, 1.5))
		local h = rng:NextNumber(4, 7)
		box(f, V(0.3, h, 0.3), CFrame.new(q + V(0, h / 2, 0)), C(60, 110, 40), M.Grass, { CanCollide = false })
		box(f, V(1.4, 0.1, 4), CFrame.new(q + V(0.6, h * 0.6, 0)) * CFrame.Angles(math.rad(30), math.rad(rng:NextNumber(0, 180)), 0), C(70, 140, 50), M.Grass, { CanCollide = false })
		for k = 0, 3 do
			wedge(f, V(0.4, 0.6, 1.2), CFrame.new(q + V(0, h - k * 0.7, 0)) * CFrame.Angles(0, math.rad(k * 180), 0) * CFrame.new(0, 0, -0.6), k % 2 == 0 and C(230, 40, 40) or C(250, 200, 30), SMOOTH)
		end
	end
end
local function lilyPad(f, p, d)
	-- giant Amazon water lily: huge flat pad with a turned-up rim
	vcyl(f, 0.25, d, p + V(0, 0.1, 0), C(70, 120, 45), M.Grass)
	vcyl(f, 0.6, d + 0.5, p + V(0, 0.2, 0), C(150, 50, 60), M.Grass, { Transparency = 0 })
	vcyl(f, 0.3, d - 0.6, p + V(0, 0.35, 0), C(80, 135, 50), M.Grass)
	if rng:NextNumber() < 0.35 then
		ball(f, 1.6, p + V(d * 0.2, 1, 0), C(250, 235, 240), M.Fabric)
		ball(f, 0.9, p + V(d * 0.2, 1.6, 0), C(240, 150, 190), M.Fabric)
	end
end

local function stiltHouse(f, cf)
	local wood, plank, roof = C(120, 90, 60), C(150, 115, 80), C(170, 140, 80)
	for _, x in ipairs({ -5, 5 }) do
		for _, zz in ipairs({ -4, 4 }) do
			box(f, V(0.8, 10, 0.8), cf * CFrame.new(x, 1, zz), wood, M.Wood)
		end
	end
	box(f, V(12, 0.6, 10), cf * CFrame.new(0, 5, 0), plank, M.WoodPlanks)
	box(f, V(11, 6, 8), cf * CFrame.new(0, 8.3, 1), pick({ C(80, 150, 170), C(200, 120, 90), C(240, 220, 160), C(120, 170, 110) }), M.WoodPlanks)
	box(f, V(2, 4, 0.2), cf * CFrame.new(0, 7.3, -3.05), C(60, 45, 30), M.Wood)
	wedge(f, V(13, 3, 5.5), cf * CFrame.new(0, 12.8, -1.75), roof, M.Grass)
	wedge(f, V(13, 3, 5.5), cf * CFrame.new(0, 12.8, 3.75) * CFrame.Angles(0, math.rad(180), 0), roof, M.Grass)
	-- canoe tied below
	local canoe = box(f, V(2, 1, 9), cf * CFrame.new(0, -1.9, -8), C(110, 75, 45), M.Wood)
	box(f, V(1.6, 0.4, 8.4), cf * CFrame.new(0, -1.5, -8), C(70, 50, 30), M.Wood)
	return canoe
end

local function seaplane(f, cf)
	local white, red = C(245, 245, 248), C(200, 40, 40)
	local body = box(f, V(3.6, 3.6, 16), cf * CFrame.new(0, 6, 0), white, M.Metal)
	box(f, V(3.7, 0.8, 16.1), cf * CFrame.new(0, 5.2, 0), red, M.Metal)
	box(f, V(3.2, 1.6, 3), cf * CFrame.new(0, 8.2, -3), C(70, 110, 140), M.Glass)
	box(f, V(26, 0.4, 4), cf * CFrame.new(0, 8.4, -2), white, M.Metal)
	box(f, V(8, 0.3, 2.4), cf * CFrame.new(0, 6.6, 7.5), white, M.Metal)
	box(f, V(0.3, 3.4, 2.6), cf * CFrame.new(0, 8.4, 7.4), red, M.Metal)
	box(f, V(0.5, 4, 0.4), cf * CFrame.new(0, 6, -8.2), C(40, 40, 40), M.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(1.6, 1.2, 13), cf * CFrame.new(sx * 4, 0.6, -0.5), C(230, 230, 230), M.Metal)
		box(f, V(0.3, 4.2, 0.3), cf * CFrame.new(sx * 3, 2.9, -3), C(80, 80, 85), M.Metal)
		box(f, V(0.3, 4.2, 0.3), cf * CFrame.new(sx * 3, 2.9, 3), C(80, 80, 85), M.Metal)
	end
	return body
end

-- local AMAZON frame: everything is placed relative to A (far west of Rio, its own world region)
local AMAZON_RIVER = {
	V(430, 0, -12), V(400, 0, -10), V(320, 0, 0), V(240, 0, 40), V(150, 0, -20), V(60, 0, -90), V(-30, 0, -60), V(-110, 0, 20),
	V(-200, 0, 60), V(-280, 0, 10), V(-340, 0, -70), V(-420, 0, -90), V(-500, 0, -30), V(-560, 0, 50), V(-700, 0, 110),
}
local function buildAmazon(z)
	local A = z.origin + V(-1950, 0, 0)
	local f = folder("Amazon", z.folder)
	local life = folder("AmazonLife", f)
	local WY = -4 -- water surface (relative) — on a 4-stud terrain cell boundary so the surface is exactly here
	local RIV = AMAZON_RIVER
	local function segDist(p)
		local best = math.huge
		for i = 1, #RIV - 1 do
			local a, b = RIV[i], RIV[i + 1]
			local ab = b - a
			local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
			local d = (V(p.X, 0, p.Z) - (a + ab * t)).Magnitude
			if d < best then
				best = d
			end
		end
		return best
	end
	-- 1) land: rainforest floor, muddy banks, the brown river
	Terrain:FillBlock(CFrame.new(A + V(-130, -8, 0)), V(1300, 16, 700), M.LeafyGrass)
	for i = 1, #RIV - 1 do
		local a, b = A + RIV[i], A + RIV[i + 1]
		local len = (b - a).Magnitude
		local mid = (a + b) / 2
		local cf = CFrame.lookAt(mid, b)
		Terrain:FillBlock(cf * CFrame.new(0, -3, 0), V(80, 6, len + 30), M.Mud)
	end
	-- water only fills EMPTY space in Roblox terrain, so first dig the whole river bed out to air
	-- (all segments), then pour the water, then lay the mud bottom
	local function seg(i)
		local a, b = A + RIV[i], A + RIV[i + 1]
		return CFrame.lookAt((a + b) / 2, b), (b - a).Magnitude
	end
	for i = 1, #RIV - 1 do
		local cf, len = seg(i)
		Terrain:FillBlock(cf * CFrame.new(0, -6, 0), V(64, 32, len + 24), M.Air) -- y -22 .. +10
	end
	for i = 1, #RIV - 1 do
		local cf, len = seg(i)
		Terrain:FillBlock(cf * CFrame.new(0, WY - 8, 0), V(64, 16, len + 18), M.Water) -- y -20 .. -4, right up to the banks
	end
	for i = 1, #RIV - 1 do
		local cf, len = seg(i)
		Terrain:FillBlock(cf * CFrame.new(0, WY - 18, 0), V(66, 4, len + 24), M.Mud)
	end
	task.wait()
	-- rolling forested hills behind the banks, and a far ridge all around
	for _ = 1, 70 do
		local p = V(rng:NextNumber(-680, 520), 0, rng:NextNumber(-340, 340))
		if segDist(p) > 140 then
			local r = rng:NextNumber(30, 60)
			Terrain:FillBall(A + p + V(0, -r * 0.45, 0), r, M.LeafyGrass)
		end
	end
	for x = -760, 600, 70 do
		for _, zz in ipairs({ -380, 380 }) do
			local r = rng:NextNumber(70, 110)
			Terrain:FillBall(A + V(x, -r * 0.3, zz + rng:NextNumber(-30, 30)), r, M.LeafyGrass)
		end
	end
	for zz = -380, 380, 70 do
		local r = rng:NextNumber(70, 110)
		Terrain:FillBall(A + V(-800, -r * 0.3, zz), r, M.LeafyGrass)
		Terrain:FillBall(A + V(640, -r * 0.3, zz), r * 0.8, M.LeafyGrass)
	end
	task.wait()

	-- 2) rainforest along both banks
	local jf = folder("Jungle", f)
	local done = 0
	for i = 2, #RIV - 1 do
		local a, b = RIV[i], RIV[i + 1]
		local dir = (b - a).Unit
		local right = dir:Cross(V(0, 1, 0))
		local len = (b - a).Magnitude
		for t = 0, len, 9 do
			for _, side in ipairs({ -1, 1 }) do
				local base = a + dir * t
				-- bank plants right at the water
				local d1 = rng:NextNumber(36, 46)
				local p1 = base + right * side * d1 + dir * rng:NextNumber(-4, 4)
				if segDist(p1) > 34 then
					local r = rng:NextNumber()
					if r < 0.22 then
						fern(jf, A + p1)
					elseif r < 0.38 then
						heliconia(jf, A + p1)
					elseif r < 0.58 then
						bigLeaf(jf, A + p1)
					elseif r < 0.74 then
						banana(jf, A + p1)
					elseif r < 0.8 then
						mossLog(jf, A + p1, rng:NextNumber(0, 3.14))
					else
						acai(jf, A + p1)
					end
					if rng:NextNumber() < 0.5 then
						fern(jf, A + p1 + dir * 4 + right * side * rng:NextNumber(2, 6))
					end
				end
				-- trees further back
				local d2 = rng:NextNumber(48, 125)
				local p2 = base + right * side * d2 + dir * rng:NextNumber(-5, 5)
				if segDist(p2) > 44 then
					local r = rng:NextNumber()
					if r < 0.11 and d2 > 60 then
						kapok(jf, A + p2)
					elseif r < 0.62 then
						understory(jf, A + p2)
					else
						acai(jf, A + p2)
					end
				end
				-- dense canopy wall behind it all
				if rng:NextNumber() < 0.5 then
					local d3 = rng:NextNumber(125, 175)
					local p3 = base + right * side * d3
					if segDist(p3) > 110 then
						leafCluster(jf, A + p3 + V(0, rng:NextNumber(22, 38), 0), rng:NextNumber(36, 52), 3)
					end
				end
				done += 1
				if done % 25 == 0 then
					task.wait()
				end
			end
		end
	end
	-- giant water lilies in the calm bends
	for _, q in ipairs({ { 6, 1, 0.5 }, { 9, -1, 0.4 }, { 9, 1, 0.7 }, { 12, -1, 0.3 }, { 4, 1, 0.8 } }) do
		local a, b = RIV[q[1]], RIV[q[1] + 1]
		local dir = (b - a).Unit
		local right = dir:Cross(V(0, 1, 0))
		local c = a + (b - a) * q[3] + right * q[2] * 21
		for k = 1, 7 do
			lilyPad(jf, A + c + V(rng:NextNumber(-10, 10), WY, rng:NextNumber(-10, 10)), rng:NextNumber(5, 9))
		end
	end

	-- morning mist drifting low over the river, floating water hyacinths, drifting logs
	for i = 2, #RIV - 1 do
		local mp = box(jf, V(46, 2, 46), CFrame.new(A + (RIV[i] + RIV[i + 1]) / 2 + V(0, WY + 2, 0)), C(255, 255, 255), SMOOTH, { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
		pe.Color = ColorSequence.new(C(235, 242, 235))
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 14), NumberSequenceKeypoint.new(1, 32) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.8), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(12, 18)
		pe.Rate = 1.4
		pe.Speed = NumberRange.new(0.4, 1.2)
		pe.SpreadAngle = Vector2.new(180, 10)
		pe.Shape = Enum.ParticleEmitterShape.Box
		pe.Parent = mp
		local a, b = RIV[i], RIV[i + 1]
		local dir = (b - a).Unit
		local right = dir:Cross(V(0, 1, 0))
		-- natural river edge: lumpy mud slopes, tree roots dipping into the water
		local segLen = (b - a).Magnitude
		for side = -1, 1, 2 do
			for k = 0, math.floor(segLen / 12) do
				local q = A + a + dir * (k * 12 + rng:NextNumber(-4, 4)) + right * side * rng:NextNumber(30, 34)
				Terrain:FillBall(q + V(0, WY + rng:NextNumber(0, 1.5), 0), rng:NextNumber(3, 5.5), M.Mud)
			end
			for k = 1, 2 do
				local q = A + a + (b - a) * rng:NextNumber(0.1, 0.9) + right * side * 33
				for r = 1, 4 do
					local top = q + V(rng:NextNumber(-2, 2), rng:NextNumber(0.5, 2.5), rng:NextNumber(-2, 2))
					local tip = q - right * side * rng:NextNumber(4, 8) + V(rng:NextNumber(-3, 3), WY - 1.5, rng:NextNumber(-3, 3))
					local rp = box(jf, V((tip - top).Magnitude, 0.7, 0.7), CFrame.lookAt((top + tip) / 2, tip) * CFrame.Angles(0, math.rad(90), 0), BARK:Lerp(C(0, 0, 0), 0.2), M.Wood, LEAF_NC)
					rp.Shape = Enum.PartType.Cylinder
				end
			end
		end
		-- climb-out ramps so swimmers can always get back on land: mud slope, plank walkway and a lantern
		for side = -1, 1, 2 do
			local q = A + a + (b - a) * 0.25 + right * side * 30
			local inward = -right * side
			Terrain:FillWedge(CFrame.lookAt(q + V(0, -3, 0), q + V(0, -3, 0) + inward), V(10, 6, 14), M.Mud)
			local pl, pw = q - inward * 7 + V(0, 0.15, 0), q + inward * 7 + V(0, WY - 2 + 0.15, 0)
			box(jf, V(5, 0.3, (pw - pl).Magnitude), CFrame.lookAt((pl + pw) / 2, pw), C(150, 112, 72), M.WoodPlanks)
			local post = pl - inward * 1 + dir * 3.4
			vcyl(jf, 6, 0.45, post + V(0, 3, 0), C(95, 75, 55), M.Wood)
			local lamp = ball(jf, 1.1, post + V(0, 6.4, 0), C(255, 170, 60), M.Neon, LEAF_NC)
			local pl2 = Instance.new("PointLight")
			pl2.Color = C(255, 170, 80)
			pl2.Range = 22
			pl2.Brightness = 1.4
			pl2.Parent = lamp
		end
		-- fallen leaves and twigs floating on the brown water
		for k = 1, 9 do
			local q = A + a + (b - a) * rng:NextNumber(0, 1) + right * rng:NextNumber(-28, 28) + V(0, WY + 0.06, 0)
			local leafC = pick({ C(120, 90, 40), C(90, 110, 40), C(140, 110, 60), C(70, 85, 35) })
			box(jf, V(rng:NextNumber(0.8, 1.6), 0.05, rng:NextNumber(1.2, 2.2)), CFrame.new(q) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), leafC, SMOOTH, LEAF_NC)
			if k <= 2 then
				box(jf, V(0.25, 0.25, rng:NextNumber(3, 6)), CFrame.new(q + V(2, 0, 1)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), BARK, M.Wood, LEAF_NC)
			end
		end
		for side = -1, 1, 2 do
			local c = A + a + (b - a) * rng:NextNumber(0.2, 0.8) + right * side * rng:NextNumber(20, 26) + V(0, WY, 0)
			for k = 1, 4 do
				local q = c + V(rng:NextNumber(-3, 3), 0.3, rng:NextNumber(-3, 3))
				ball(jf, rng:NextNumber(1.6, 2.6), q, C(70, 130, 50), M.Grass, LEAF_NC)
				if k == 1 then
					ball(jf, 0.8, q + V(0, 1, 0), C(170, 130, 220), SMOOTH, LEAF_NC)
				end
			end
		end
	end
	-- 3) the jungle lodge on stilts with the dock
	local L = A + V(452, 0, -10)
	local lf = folder("Lodge", f)
	local wood, plank, thatch = C(110, 80, 52), C(150, 112, 72), C(176, 146, 86)
	for x = -18, 18, 6 do
		for zz = -14, 14, 7 do
			box(lf, V(1, 12, 1), CFrame.new(L + V(x, 0, zz)), wood, M.Wood)
		end
	end
	box(lf, V(40, 1, 32), CFrame.new(L + V(0, 5.5, 0)), plank, M.WoodPlanks)
	box(lf, V(26, 8, 16), CFrame.new(L + V(4, 10, 6)), C(140, 100, 60), M.WoodPlanks)
	box(lf, V(5, 6, 0.3), CFrame.new(L + V(4, 9, -2.1)), C(60, 45, 30), M.Wood)
	wedge(lf, V(30, 6, 11), CFrame.new(L + V(4, 17, 0.5)), thatch, M.Grass)
	wedge(lf, V(30, 6, 11), CFrame.new(L + V(4, 17, 11.5)) * CFrame.Angles(0, math.rad(180), 0), thatch, M.Grass)
	-- railings
	for _, e in ipairs({ { V(0, 7, 16), V(40, 0.4, 0.3) }, { V(20, 7, 0), V(0.3, 0.4, 32) } }) do
		box(lf, e[2], CFrame.new(L + e[1]), wood, M.Wood)
	end
	for zz = -16, 16, 4 do
		box(lf, V(0.3, 1.6, 0.3), CFrame.new(L + V(20, 6.8, zz)), wood, M.Wood)
	end
	-- dock out into the river (west)
	box(lf, V(34, 0.6, 9), CFrame.new(L + V(-36, 5.3, 0)), plank, M.WoodPlanks)
	for x = -50, -22, 7 do
		for _, zz in ipairs({ -4, 4 }) do
			box(lf, V(0.8, 12, 0.8), CFrame.new(L + V(x, 0, zz)), wood, M.Wood)
		end
	end
	box(lf, V(1.4, 1.6, 9), CFrame.new(L + V(-53, 5.6, 0)), wood, M.Wood)
	-- docked tour boat (decor)
	local boatCf = CFrame.lookAt(L + V(-40, WY, 8.5), L + V(-60, WY, 8.5))
	local hull = box(lf, V(5.4, 1.8, 17), boatCf * CFrame.new(0, 0.5, 0), C(40, 85, 60), M.Wood)
	box(lf, V(4.6, 0.3, 16), boatCf * CFrame.new(0, 1.3, 0), C(150, 112, 72), M.WoodPlanks)
	box(lf, V(5.6, 0.3, 12), boatCf * CFrame.new(0, 6.6, 1), C(250, 200, 60), M.Fabric)
	for _, sx in ipairs({ -2.5, 2.5 }) do
		for _, zz in ipairs({ -5, 6.5 }) do
			box(lf, V(0.25, 5.2, 0.25), boatCf * CFrame.new(sx, 4, zz), C(90, 90, 90), M.Metal)
		end
	end
	sign(lf, "🌿 AMAZON RIVER EXPEDITION 🛶", CFrame.new(L + V(-19.4, 14, 0)) * CFrame.Angles(0, math.rad(90), 0), V(26, 4, 0.5), C(30, 70, 35), C(255, 225, 120))
	box(lf, V(0.8, 9, 0.8), CFrame.new(L + V(-19.4, 9.5, -11)), wood, M.Wood)
	box(lf, V(0.8, 9, 0.8), CFrame.new(L + V(-19.4, 9.5, 11)), wood, M.Wood)
	-- fact board
	sign(lf, "🐍 Green anacondas can grow 6 m long!\n🐬 Pink river dolphins live only in rivers\n🐆 Jaguars are great swimmers\n🦥 Sloths sleep up to 15 hours a day\n🌳 The Amazon makes lots of the world's oxygen",
		CFrame.new(L + V(-8, 9, 15.5)) * CFrame.Angles(0, math.rad(180), 0), V(15, 7, 0.4), C(40, 60, 35), C(255, 245, 210))
	-- the guide and the tour start
	local guide = WB.npc(lf, "🧭 Guide Bia", CFrame.new(L + V(-24, 6, -2.5)) * CFrame.Angles(0, math.rad(-90), 0), { shirt = C(110, 130, 70), pants = C(170, 150, 110) })
	pcall(function()
		attach(guide, "Head", V(0.15, 2.8, 2.8), CFrame.new(0, 0.55, 0) * CFrame.Angles(0, 0, math.rad(90)), C(150, 130, 90), M.Fabric, Enum.PartType.Cylinder)
	end)
	label(guide.PrimaryPart, "🛶 AMAZON BOAT TOUR — jaguars, anacondas, pink dolphins!", 5.5, C(180, 255, 150), 18, 2.4)
	prompt(guide.PrimaryPart, "Start River Tour 🛶", "Guide Bia", "amazonTour", nil, 0.5)
	local tb = box(lf, V(3, 3, 1.5), CFrame.new(L + V(-44, 7.1, -3.4)), C(40, 85, 60), M.Wood)
	label(tb, "🛶 Board the tour boat", 3, C(255, 230, 140), 10, 1.4)
	prompt(tb, "Start River Tour 🛶", "Amazon", "amazonTour", nil, 0.5)
	-- seaplane back to Rio
	local plane = seaplane(lf, CFrame.lookAt(L + V(-30, WY - 0.2, -24), L + V(-60, WY - 0.2, -24)))
	label(plane, "✈ Seaplane (tours only)", 6, C(200, 230, 255), 10, 1.4)
	-- the jungle taxi back to Rio waits at the lodge
	local tx = box(lf, V(3, 3, 1.5), CFrame.new(L + V(-34, 7.1, -3.4)), C(250, 200, 30), M.Metal)
	label(tx, "🚕 Jungle taxi to Rio", 3, C(255, 230, 120), 10, 1.4)
	prompt(tx, "Taxi back to Rio 🚕", "Jungle taxi", "amazonBack", nil, 0.5)
	-- hammocks and lanterns on the deck
	for k, x in ipairs({ -12, -4 }) do
		box(lf, V(0.5, 0.5, 6), CFrame.new(L + V(x, 8.2, 11)), pick({ C(220, 60, 50), C(40, 120, 180) }), M.Fabric)
		box(lf, V(0.6, 5, 0.6), CFrame.new(L + V(x, 8.5, 7.5)), wood, M.Wood)
		box(lf, V(0.6, 5, 0.6), CFrame.new(L + V(x, 8.5, 14.5)), wood, M.Wood)
		addPerson({ zone = z.id, cf = CFrame.lookAt(L + V(x + 3, 6.4, 4 - k), L + V(-30, 6.4, 0)), wave = k == 1 })
	end
	for _, q in ipairs({ V(-18, 12, -15), V(18, 12, -15), V(-18, 12, 15) }) do
		local lan = box(lf, V(0.8, 1.2, 0.8), CFrame.new(L + q), C(255, 190, 90), M.Neon)
		local l = Instance.new("PointLight")
		l.Range = 16
		l.Color = C(255, 190, 110)
		l.Parent = lan
	end
	pcall(snackStand, lf, L + V(11, 6, -10), L + V(11, 6, -30), "amazon")
	addPerson({ zone = z.id, path = { L + V(-40, 6, -1.5), L + V(-24, 6, -1.5), L + V(-10, 6, -8), L + V(-24, 6, -1.5) }, minY = L.Y - 20 })
	local lodgeCf = CFrame.lookAt(L + V(-14, 9.5, 0), L + V(-60, 9.5, 0))

	-- 4) wildlife along the river (points of interest for the tour)
	local function bank(i, t, side, d)
		local a, b = RIV[i], RIV[i + 1]
		local dir = (b - a).Unit
		return a + (b - a) * t + dir:Cross(V(0, 1, 0)) * side * d, dir
	end
	local function put(kind, s, cf, anim, attrs)
		local m = jungleAnimal(kind, s)
		m:PivotTo(cf)
		if anim then
			m:SetAttribute("Anim", anim)
			m:SetAttribute("Base", cf)
			for k, v in pairs(attrs or {}) do
				m:SetAttribute(k, v)
			end
		end
		m.Parent = life
		return m
	end
	local pois = {}
	local function poi(p, text)
		table.insert(pois, { pos = A + p, text = text })
	end
	-- capybara family on the mud bank (they wander slowly)
	do
		local p, dir = bank(2, 0.6, 1, 41)
		local pen = folder("AnimalPen", life)
		pen:SetAttribute("Center", A + p)
		pen:SetAttribute("HX", 5)
		pen:SetAttribute("HZ", 5)
		pen:SetAttribute("Speed", 1.2)
		pen:SetAttribute("Zone", "brazil")
		for k = 1, 5 do
			local m = jungleAnimal("capybara", k > 3 and 0.6 or 1)
			m:PivotTo(CFrame.new(A + p + V(rng:NextNumber(-6, 6), 0.2, rng:NextNumber(-6, 6))) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
			m.Parent = pen
		end
		poi(p, "🦫 Capybaras! The world's biggest rodents love the muddy riverbanks.")
	end
	-- BLACK CAIMANS: floating with only eyes and armoured backs above the water,
	-- and some basking on the mud banks with their jaws wide open
	local function floatCaiman(i, t, side, d, face, sc, event)
		local p, dir = bank(i, t, side, d)
		local pos = A + p + V(0, WY, 0)
		local cf = CFrame.lookAt(pos, pos + dir * face) * CFrame.Angles(0, rng:NextNumber(-0.6, 0.6), 0)
		local m = put("caiman", sc or 1.1, cf, "bob")
		if event then
			m:SetAttribute("Event", "caiman")
		end
		return m
	end
	local function baskCaiman(i, t, side, sc)
		local p, dir = bank(i, t, side, 37)
		local right = dir:Cross(V(0, 1, 0))
		local gy = groundY(A + p)
		local pos = V(A.X + p.X, gy, A.Z + p.Z)
		-- head towards the water, body a little across the bank
		local cf = CFrame.lookAt(pos, pos - right * side + dir * rng:NextNumber(-0.5, 0.5))
		put("caimanBask", sc or 1.15, cf)
	end
	do
		floatCaiman(3, 0.35, -1, 20, 1, 1.15, true)
		floatCaiman(3, 0.55, 1, 22, -1, 1.05, true)
		floatCaiman(3, 0.72, -1, 12, 1, 0.8, true)
		baskCaiman(3, 0.5, 1, 1.2)
		baskCaiman(3, 0.8, 1, 0.9)
		-- more caimans further along the river
		floatCaiman(6, 0.3, 1, 18, 1, 1.1)
		floatCaiman(9, 0.6, -1, 20, -1, 1.2)
		floatCaiman(11, 0.4, 1, 16, 1, 1.0)
		floatCaiman(12, 0.7, -1, 22, -1, 0.9)
		baskCaiman(9, 0.35, -1, 1.25)
		baskCaiman(12, 0.4, 1, 1.0)
		poi(bank(3, 0.55, 1, 0), "🐊 Black caimans! See the eyes just above the water? Keep your hands inside the boat!")
		pois[#pois].event = "caiman"
	end
	-- pink river dolphins jumping in the wide bend
	do
		for k = 1, 3 do
			local p, dir = bank(4, 0.25 + k * 0.2, (k % 2 == 0) and 1 or -1, 8)
			local cf = CFrame.lookAt(A + p + V(0, WY, 0), A + p + V(0, WY, 0) + dir)
			put("dolphin", 1, cf, "dolphin", { Phase = k * 2.1 })
		end
		poi(bank(4, 0.5, 1, 0), "🐬 PINK RIVER DOLPHINS! The boto only lives in South American rivers.")
	end
	-- giant kapok tree full of macaws and toucans
	do
		local p, dir = bank(5, 0.5, -1, 62)
		kapok(jf, A + p, 86)
		for k = 1, 4 do
			put("macawFly", 1.1, CFrame.new(A + p + V(0, 70, 0)), "fly", { Center = A + p + V(0, 60 + k * 4, 0), R = 22 + k * 7, Speed = 0.35 + k * 0.05, Phase = k * 1.6 })
		end
		for k, q in ipairs({ V(10, 0, 3), V(-12, 0, -5), V(4, 0, 14) }) do
			put(k == 2 and "toucan" or "macaw", 1.3, CFrame.new(A + p + q + V(0, 52 + k * 3, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), "sway", { Amp = 0.12 })
			box(jf, V(10, 1, 1), CFrame.new(A + p + q + V(0, 51.5 + k * 3, 0)), BARK, M.Wood)
		end
		box(jf, V(14, 1.4, 1.4), CFrame.new(A + p + V(0, 66, 0) - dir * 7) * CFrame.Angles(0, math.atan2(-dir.X, -dir.Z), 0), BARK, M.Wood)
		put("harpy", 1.5, CFrame.lookAt(A + p + V(0, 66.7, 0) - dir * 12, A + p + V(0, 66.7, 0) - dir * 12 + V(-dir.Z, 0, dir.X)), "sway", { Amp = 0.06, Speed = 0.7 })
		poi(bank(5, 0.5, -1, 20), "🦜 Look up! Scarlet macaws, a toucan — and a HARPY EAGLE, one of the strongest eagles in the world!")
	end
	-- sloth and monkeys in the trees over the water
	do
		local p, dir = bank(6, 0.5, 1, 46)
		kapok(jf, A + p, 64)
		local trunkTop = A + p + V(0, 34, 0)
		local br = trunkTop - dir:Cross(V(0, 1, 0)) * 24
		box(jf, V(2, 2, 26), CFrame.lookAt(trunkTop, br) * CFrame.new(0, 0, -13), BARK, M.Wood)
		local sp = trunkTop:Lerp(br, 0.9)
		put("sloth", 1.4, CFrame.lookAt(sp, sp + dir) * CFrame.new(0, -1, 0), "sway", { Amp = 0.22, Speed = 0.6 })
		for k = 1, 3 do
			local q = trunkTop:Lerp(br, 0.2 + k * 0.18) + V(0, 1, 0)
			put("monkey", 1.2, CFrame.lookAt(q, q + dir) , "hop", { Phase = k })
		end
		poi(p, "🦥 A sloth hanging upside down… and cheeky capuchin monkeys on the branch!")
	end
	-- ANACONDA: one swimming across the river, one coiled on a log
	do
		local a, b = RIV[7], RIV[8]
		local mid = (a + b) / 2
		local dir = (b - a).Unit
		local right = dir:Cross(V(0, 1, 0))
		local cf = CFrame.lookAt(A + mid + V(0, WY - 0.45, 0) - right * 14, A + mid + V(0, WY - 0.45, 0) + right * 14)
		local ana = put("anaconda", 1.5, cf, "swim", { Dist = 26, Speed = 2.2 })
		ana:SetAttribute("Event", "anaconda")
		local lp = mid + right * 36
		local log = box(jf, V(18, 2.6, 2.6), CFrame.lookAt(A + lp + V(0, 1, 0), A + lp + V(0, 1, 0) + dir) * CFrame.Angles(0, math.rad(90), 0), C(80, 65, 50), M.Wood)
		log.Shape = Enum.PartType.Cylinder
		put("anacondaCoil", 1.4, CFrame.new(A + lp + V(0, 2, 0)) * CFrame.Angles(0, math.rad(40), 0), "sway", { Amp = 0.05, Speed = 0.4 })
		-- a second anaconda gliding along the bank, and one resting on the mud further on
		do
			local p, d2 = bank(10, 0.3, 1, 19)
			local c2 = CFrame.lookAt(A + p + V(0, WY - 0.45, 0), A + p + V(0, WY - 0.45, 0) + d2)
			put("anaconda", 1.3, c2, "swim", { Dist = 34, Speed = 1.6 })
			local p3 = bank(12, 0.6, -1, 38)
			local gy = groundY(A + p3)
			put("anacondaCoil", 1.3, CFrame.new(V(A.X + p3.X, gy - 0.2, A.Z + p3.Z)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), "sway", { Amp = 0.04, Speed = 0.35 })
		end
		poi(mid, "🐍 ANACONDA!! The heaviest snake on Earth — one is swimming right across the river!")
		pois[#pois].event = "anaconda"
	end
	-- UNDER THE WATER: piranha shoals, giant arapaima, electric eels, stingrays and catfish on the bottom,
	-- river turtles, diving beetles; water striders skating on top and dragonflies above
	do
		local function swimAt(kind, sc, i, t, side, d, depth, dist, speed)
			local p, dir = bank(i, t, side, d)
			local pos = A + p + V(0, WY - depth, 0)
			local look = dir * (rng:NextNumber() < 0.5 and 1 or -1)
			return put(kind, sc, CFrame.lookAt(pos, pos + look), "swim", { Dist = dist, Speed = speed })
		end
		for _, q in ipairs({ { 2, 0.5, 1, 10 }, { 3, 0.2, 1, 8 }, { 4, 0.3, -1, 12 }, { 5, 0.7, 1, 8 }, { 7, 0.2, -1, 14 }, { 9, 0.3, 1, 10 }, { 12, 0.5, -1, 12 } }) do
			swimAt("piranhaSchool", 1, q[1], q[2], q[3], q[4], rng:NextNumber(2.5, 5), 24, 3.2)
		end
		for _, q in ipairs({ { 4, 0.6, 1, 6 }, { 8, 0.5, -1, 8 }, { 11, 0.6, 1, 6 } }) do
			swimAt("arapaima", 1.3, q[1], q[2], q[3], q[4], 6, 34, 1.6)
		end
		for _, q in ipairs({ { 6, 0.6, -1, 16 }, { 10, 0.5, 1, 12 } }) do
			swimAt("eel", 1.2, q[1], q[2], q[3], q[4], 11, 18, 1.4)
		end
		for _, q in ipairs({ { 3, 0.5, -1, 4 }, { 7, 0.6, 1, 10 }, { 11, 0.3, -1, 8 } }) do
			swimAt("catfish", 1.2, q[1], q[2], q[3], q[4], 14.5, 10, 0.7)
		end
		for _, q in ipairs({ { 2, 0.7, -1, 18 }, { 5, 0.3, 1, 20 }, { 8, 0.8, 1, 18 }, { 12, 0.2, -1, 16 } }) do
			swimAt("turtle", 1, q[1], q[2], q[3], q[4], 1.6, 16, 1.2)
		end
		for _, q in ipairs({ { 2, 0.2, 1, 22 }, { 4, 0.8, -1, 22 }, { 6, 0.2, 1, 24 }, { 8, 0.2, -1, 22 }, { 11, 0.8, 1, 22 }, { 13, 0.4, -1, 20 } }) do
			swimAt("beetles", 1, q[1], q[2], q[3], q[4], 1.4, 8, 1.6)
		end
		for _, q in ipairs({ { 2, 0.4, 1, 6 }, { 3, 0.6, -1, 4 }, { 4, 0.2, 1, 6 }, { 6, 0.8, 1, 4 }, { 7, 0.5, -1, 8 }, { 9, 0.5, -1, 4 }, { 11, 0.2, -1, 4 }, { 12, 0.8, 1, 6 } }) do
			local p, dir = bank(q[1], q[2], q[3], q[4])
			put("striders", 1, CFrame.lookAt(A + p + V(0, WY, 0), A + p + V(0, WY, 0) + dir), "drift", { Dist = 6, Speed = 0.6 })
		end
		for _, q in ipairs({ { 2, 0.3, -1, 8 }, { 4, 0.5, 1, 14 }, { 6, 0.4, 1, 4 }, { 9, 0.7, -1, 10 }, { 12, 0.3, 1, 6 } }) do
			local p, dir = bank(q[1], q[2], q[3], q[4])
			local pos = A + p + V(0, WY - 15.7, 0)
			put("stingray", 1.2, CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), "bob")
		end
		for _, q in ipairs({ { 3, 0.65, 1 }, { 7, 0.4, -1 }, { 12, 0.55, 1 } }) do
			local p, dir = bank(q[1], q[2], q[3], 36)
			local right = dir:Cross(V(0, 1, 0))
			local gy = groundY(A + p)
			local pos = V(A.X + p.X, gy, A.Z + p.Z)
			put("turtleBask", 1, CFrame.lookAt(pos, pos - right * q[3]))
		end
		for k, q in ipairs({ { 2, 0.6, 1, 16 }, { 3, 0.3, -1, 14 }, { 5, 0.5, 1, 18 }, { 6, 0.3, -1, 12 }, { 8, 0.6, 1, 16 }, { 9, 0.2, -1, 18 }, { 11, 0.4, 1, 14 }, { 13, 0.5, -1, 12 } }) do
			local p = bank(q[1], q[2], q[3], q[4])
			local c = A + p + V(0, WY + 2.5, 0)
			put("dragonfly", 1.2, CFrame.new(c), "flutter", { Center = c, Phase = k * 1.3 })
		end
	end
	-- jaguar prowling along the water's edge (it ROARS when the boat comes close)
	do
		local p, dir = bank(8, 0.35, -1, 40)
		local jag = put("jaguar", 1.2, CFrame.lookAt(A + p + V(0, 0.2, 0), A + p + V(0, 0.2, 0) + dir), "prowl", { Dist = 22, Speed = 2.2 })
		jag:SetAttribute("Event", "jaguar")
		poi(bank(8, 0.5, -1, 40), "🐆 A JAGUAR! The biggest cat of the Americas hunts right here on the riverbank…")
		pois[#pois].event = "jaguar"
	end
	-- drifting logs and giant river otters
	for k, q in ipairs({ { 3, 0.5, 12 }, { 7, 0.3, -12 }, { 11, 0.6, 10 } }) do
		local p, dir = bank(q[1], q[2], 1, q[3])
		local log = Instance.new("Model")
		log.Name = "DriftLog"
		local lp = box(log, V(14, 2, 2), CFrame.new(A + p + V(0, WY - 0.3, 0)) * CFrame.Angles(0, math.atan2(-dir.X, -dir.Z) + math.rad(90), 0), C(85, 68, 52), M.Wood, LEAF_NC)
		lp.Shape = Enum.PartType.Cylinder
		ball(log, 1.6, A + p + V(2, WY + 0.6, 0), C(70, 110, 45), M.Grass, LEAF_NC)
		local cf = CFrame.lookAt(A + p + V(0, WY - 0.3, 0), A + p + V(0, WY - 0.3, 0) + dir)
		log.WorldPivot = cf
		log:SetAttribute("Anim", "drift")
		log:SetAttribute("Base", cf)
		log:SetAttribute("Dist", 30)
		log:SetAttribute("Speed", 0.8)
		log:SetAttribute("Phase", k * 13)
		log.Parent = life
	end
	do
		for k = 1, 3 do
			local p, dir = bank(11, 0.1 + k * 0.12, -1, 14 + k * 2)
			put("otter", 1.3, CFrame.lookAt(A + p + V(0, WY - 0.45, 0), A + p + V(0, WY - 0.45, 0) + dir), "otter", { Dist = 18, Speed = 3, Phase = k * 2 })
		end
		poi(bank(11, 0.25, -1, 15), "🦦 Giant river otters! They are as long as a grown-up and hunt fish together as a family.")
	end
	-- lilies, frogs and blue morpho butterflies
	do
		local p = bank(9, 0.5, 1, 21)
		for k = 1, 5 do
			local q = A + p + V(rng:NextNumber(-9, 9), WY, rng:NextNumber(-9, 9))
			lilyPad(jf, q, rng:NextNumber(6, 9))
			if k <= 4 then
				put("frog", 1.3, CFrame.new(q + V(0, 0.55, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
			end
		end
		for k = 1, 8 do
			put("butterfly", 1.6, CFrame.new(A + p + V(0, 4, 0)), "flutter", { Center = A + p + V(rng:NextNumber(-14, 14), 3 + rng:NextNumber(0, 4), rng:NextNumber(-14, 14)), Phase = k * 0.8 })
		end
		poi(p, "🪷 Giant water lilies — the leaves can hold a small child! Watch the blue morpho butterflies.")
	end
	-- waterfall tumbling down a rocky cliff into the river
	do
		local p, dir = bank(10, 0.5, -1, 70)
		local right = dir:Cross(V(0, 1, 0))
		Terrain:FillBlock(CFrame.lookAt(A + p + V(0, 16, 0), A + p + V(0, 16, 0) + right), V(70, 40, 30), M.Rock)
		Terrain:FillBall(A + p + V(0, 30, -10), 22, M.LeafyGrass)
		local top = A + p + right * 14 + V(0, 34, 0)
		local wf = folder("Waterfall", jf)
		local fall = (A + p + right * 44 + V(0, WY, 0))
		local water = box(wf, V(14, (top - fall).Magnitude, 1.2), CFrame.lookAt((top + fall) / 2, fall) * CFrame.Angles(math.rad(90), 0, 0), C(215, 235, 240), M.Glass, { Transparency = 0.25, CanCollide = false })
		box(wf, V(10, (top - fall).Magnitude, 1.4), water.CFrame * CFrame.new(0, 0, -0.3), C(240, 250, 255), M.Foil, { Transparency = 0.4, CanCollide = false })
		local splash = box(wf, V(16, 1, 6), CFrame.new(fall + V(0, 0.3, 0)), C(240, 248, 255), SMOOTH, { Transparency = 1, CanCollide = false })
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
		pe.Color = ColorSequence.new(C(240, 250, 255))
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 12) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(2, 3.5)
		pe.Rate = 14
		pe.Speed = NumberRange.new(3, 7)
		pe.SpreadAngle = Vector2.new(60, 60)
		pe.Parent = splash
		poi(bank(9, 0.45, -1, 0), "⛈️ Oh no… we're heading into the STORM. Everyone stay in the boat — and DON'T touch the water!")
		poi(bank(10, 0.25, 1, 0), "👀 Are those… EYES in the water?! The caimans hunt in the dark. Keep very still…")
		pois[#pois].event = "storm"
		-- caimans waiting in the storm stretch
		floatCaiman(10, 0.15, 1, 18, -1, 1.2)
		floatCaiman(10, 0.4, -1, 14, 1, 1.1)
		floatCaiman(10, 0.55, 1, 22, -1, 1.3)
		floatCaiman(10, 0.75, -1, 20, 1, 1.0)
		floatCaiman(9, 0.85, 1, 16, 1, 1.15)
		-- the storm stretch: the client makes it pour, flash and rumble for anyone who goes in
		workspace:SetAttribute("AmazonStorm", A + RIV[10] + (RIV[11] - RIV[10]) * 0.25)
		workspace:SetAttribute("AmazonStormR", 90)
		poi(bank(10, 0.8, -1, 24), "💦 A hidden jungle waterfall, roaring with all that rain!")
		local ws = Instance.new("Sound")
		ws.SoundId = "rbxassetid://137086424700822"
		ws.Looped = true
		ws.Volume = 0.35
		ws.RollOffMinDistance = 10
		ws.RollOffMaxDistance = 90
		ws.Playing = true
		ws.Parent = splash
	end
	-- riverside stilt village with canoes
	do
		for k = 1, 3 do
			local p, dir = bank(11, 0.2 + k * 0.28, 1, 25)
			stiltHouse(jf, CFrame.lookAt(A + p + V(0, 0, 0), A + p - dir:Cross(V(0, 1, 0))))
			addPerson({ zone = z.id, cf = CFrame.lookAt(A + p + V(0, 5.7, 0) - dir:Cross(V(0, 1, 0)) * 3, A + p - dir:Cross(V(0, 1, 0)) * 30 + V(0, 5.7, 0)), wave = k == 2 })
		end
		poi(bank(11, 0.5, 1, 0), "🏡 The storm has passed. A riverside village on stilts — in the rainy season the river rises by 10 metres!")
	end
	-- the river opens up: the great wide Amazon
	do
		for k = 1, 5 do
			put("macawFly", 1, CFrame.new(A + RIV[13] + V(0, 40, 0)), "fly", { Center = A + RIV[13] + V(20, 34 + k * 3, 0), R = 30 + k * 6, Speed = 0.3 + k * 0.06, Phase = k * 1.2 })
		end
		poi(RIV[12], "🌅 The sun sinks over the river and the jungle comes alive with sounds…")
		pois[#pois].event = "sunset"
		for k = 1, 2 do
			local p, dir = bank(12, 0.3 + k * 0.3, k == 1 and 1 or -1, 9)
			put("dolphin", 0.9, CFrame.lookAt(A + p + V(0, WY, 0), A + p + V(0, WY, 0) + dir), "dolphin", { Phase = 1 + k * 3 })
		end
		poi(RIV[13], "🌎 The mighty Amazon! It carries more water than the next 7 biggest rivers together. End of the tour — obrigado! 🇧🇷")
	end

	-- the tour route (boat path) from the dock to the wide river
	local path = { A + V(392, WY, -2) }
	for i = 3, 13 do
		table.insert(path, A + RIV[i] + V(0, WY, 0))
	end
	table.insert(path, A + V(-620, WY, 80))
	WB.amazon = { lodgeCf = lodgeCf, path = path, pois = pois, center = A + V(-130, 0, 0) }
	workspace:SetAttribute("AmazonCenter", A + V(-130, 0, 0))
	workspace:SetAttribute("AmazonLodge", lodgeCf) -- swimmers are safe near here; anaconda "catches" end here
	print("🌿 Amazon rainforest built")
end

---------------- USA: New York ----------------
-- The Statue of Liberty on its island: star-shaped fort, granite pedestal and the copper statue
-- (green patina), raised torch with a gold flame, crown with 7 rays, tablet in the left arm.
local function libertyStatue(f, I)
	local m = Instance.new("Model")
	m.Name = "Statue of Liberty"
	local granite, graniteD, stone = C(176, 166, 150), C(150, 140, 126), C(160, 152, 138)
	-- 1) FORT: 11-pointed star
	local Ro, Ri, FH = 46, 30, 12
	vcyl(m, FH, Ri * 2 + 4, I + V(0, FH / 2, 0), stone, M.Granite)
	for i = 0, 10 do
		local a0 = (i - 0.5) / 11 * math.pi * 2
		local a1 = i / 11 * math.pi * 2
		local a2 = (i + 0.5) / 11 * math.pi * 2
		local p0 = I + V(math.cos(a0) * Ri, FH / 2, math.sin(a0) * Ri)
		local p1 = I + V(math.cos(a1) * Ro, FH / 2, math.sin(a1) * Ro)
		local p2 = I + V(math.cos(a2) * Ri, FH / 2, math.sin(a2) * Ri)
		tri(m, p0, p1, p2, FH, stone, M.Granite)
		-- top edge trim
		for _, e in ipairs({ { p0, p1 }, { p1, p2 } }) do
			local a, b = e[1] + V(0, FH / 2 + 0.4, 0), e[2] + V(0, FH / 2 + 0.4, 0)
			box(m, V(1.4, 0.8, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), C(190, 182, 168), M.Granite)
		end
	end
	-- fort entrance (front = +Z, towards the city)
	box(m, V(8, 7, 4), CFrame.new(I + V(0, 3.5, Ri + 1.5)), C(60, 55, 50), M.Granite)
	box(m, V(14, 1, 10), CFrame.new(I + V(0, 0.5, Ri + 6)), granite, M.Granite)

	-- 2) PEDESTAL
	local y = FH
	local function slab(w, h, col, mat)
		local p = box(m, V(w, h, w), CFrame.new(I + V(0, y + h / 2, 0)), col, mat or M.Granite)
		y += h
		return p
	end
	slab(36, 6, graniteD)
	slab(33, 3, granite)
	local shaftBase = y
	slab(28, 30, granite)
	for gy = shaftBase + 2, shaftBase + 15, 3.2 do -- rusticated bands
		box(m, V(28.4, 0.5, 28.4), CFrame.new(I + V(0, gy, 0)), graniteD, M.Granite)
	end
	for side = 0, 3 do
		local rot = CFrame.new(I) * CFrame.Angles(0, side * math.pi / 2, 0)
		-- recessed panel, loggia with columns, round shield
		box(m, V(16, 12, 0.6), rot * CFrame.new(0, shaftBase + 9, -14.1), graniteD, M.Granite)
		for k = -1, 1 do
			box(m, V(3.4, 8, 0.6), rot * CFrame.new(k * 6, shaftBase + 24, -14.1), C(55, 52, 48), M.Granite)
			ball(m, 3.4, (rot * CFrame.new(k * 6, shaftBase + 28, -14.1)).Position, C(55, 52, 48), M.Granite)
		end
		for k = -1.5, 1.5 do
			vcyl(m, 9, 1.5, (rot * CFrame.new(k * 6, shaftBase + 24.5, -14.6)).Position, C(196, 188, 172), M.Granite)
		end
		box(m, V(26, 1, 2), rot * CFrame.new(0, shaftBase + 19.5, -14.6), C(196, 188, 172), M.Granite) -- balcony
	end
	box(m, V(31, 2.5, 31), CFrame.new(I + V(0, y + 1.25, 0)), C(190, 182, 168), M.Granite)
	box(m, V(29.6, 1, 29.6), CFrame.new(I + V(0, y - 0.5, 0)), graniteD, M.Granite)
	y += 2.5
	slab(26, 8, granite)
	for side = 0, 3 do
		local rot = CFrame.new(I) * CFrame.Angles(0, side * math.pi / 2, 0)
		for k = -1, 1 do
			local sh = box(m, V(0.6, 3, 3), rot * CFrame.new(k * 7, y - 4, -13.1) * CFrame.Angles(0, math.rad(90), 0), graniteD, M.Granite)
			sh.Shape = Enum.PartType.Cylinder
		end
	end
	box(m, V(29, 1.6, 29), CFrame.new(I + V(0, y + 0.8, 0)), C(190, 182, 168), M.Granite)
	y += 1.6
	local top = y
	for side = 0, 3 do -- parapet around the observation deck
		local rot = CFrame.new(I) * CFrame.Angles(0, side * math.pi / 2, 0)
		box(m, V(29, 3, 1), rot * CFrame.new(0, top + 1.5, -14), granite, M.Granite)
	end

	-- 3) THE STATUE (local frame S: -Z = her front, which faces the city at +Z)
	local S = CFrame.new(I + V(0, top, 0)) * CFrame.Angles(0, math.pi, 0)
	local cu, cd = C(118, 178, 156), C(92, 148, 128) -- copper patina, shadow
	local function at(x, yy, zz)
		return (S * CFrame.new(x, yy, zz)).Position
	end
	local function limb(a, b, d, col)
		local len = (b - a).Magnitude
		local p = box(m, V(len + d * 0.5, d, d), CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), col, M.Metal)
		p.Shape = Enum.PartType.Cylinder
		ball(m, d, a, col, M.Metal)
		return p
	end
	box(m, V(16, 2.4, 16), S * CFrame.new(0, 1.2, 0), cd, M.Metal)
	-- robe: tapering slices + deep vertical folds
	for i = 0, 9 do
		vcyl(m, 4.3, 21 - i * 0.75, at(0, 2.4 + i * 4 + 2, 0.3), (i % 2 == 0) and cu or cu:Lerp(cd, 0.25), M.Metal)
	end
	for i = 0, 19 do
		local a = i / 20 * math.pi * 2
		local len = 38 - (i % 3) * 3
		box(m, V(1.4, len, 1.8), S * CFrame.Angles(0, a, 0) * CFrame.new(0, 2.4 + len / 2, -8.9) * CFrame.Angles(math.rad(5), 0, 0), (i % 2 == 0) and cd or cu, M.Metal)
	end
	-- feet (right heel lifted, stepping forward) and broken chains
	box(m, V(3.2, 2, 6), S * CFrame.new(4, 3.2, -10.4) * CFrame.Angles(math.rad(12), 0, 0), cu, M.Metal)
	box(m, V(3.2, 1.8, 5.6), S * CFrame.new(-4, 3.2, -10.6), cu, M.Metal)
	for k = 0, 4 do
		local ring = box(m, V(0.6, 1.4, 1.4), S * CFrame.new(-6 + k * 1.3, 2.8, -11.5) * CFrame.Angles(0, k % 2 * math.rad(90), 0), cd, M.Metal)
		ring.Shape = Enum.PartType.Cylinder
	end
	-- torso, mantle across the chest, shoulders
	box(m, V(14, 14, 10), S * CFrame.new(0, 47, 0.4), cu, M.Metal)
	box(m, V(18, 4, 11.4), S * CFrame.new(-1, 41, 0.3) * CFrame.Angles(0, 0, math.rad(26)), cd, M.Metal)
	box(m, V(4, 18, 11), S * CFrame.new(-5.6, 44, 0.3) * CFrame.Angles(0, 0, math.rad(-10)), cd, M.Metal)
	ball(m, 7.4, at(6.6, 52.6, 0.3), cu, M.Metal)
	ball(m, 7.4, at(-6.6, 52.6, 0.3), cu, M.Metal)
	-- neck, head, face, hair
	vcyl(m, 4, 5, at(0, 56, 0.2), cu, M.Metal)
	ball(m, 8.4, at(0, 61, 0), cu, M.Metal)
	ball(m, 8.2, at(0, 61.6, 0.9), cd, M.Metal)
	box(m, V(1.2, 2.2, 1.4), S * CFrame.new(0, 60.6, -4.1) * CFrame.Angles(math.rad(-12), 0, 0), cu, M.Metal)
	box(m, V(4.8, 0.5, 1), S * CFrame.new(0, 62.2, -3.7), cd, M.Metal)
	box(m, V(2.6, 0.35, 0.6), S * CFrame.new(0, 58.6, -3.9), cd, M.Metal)
	-- crown with windows and seven rays
	vcyl(m, 2.6, 9.4, at(0, 64.6, 0), cu, M.Metal)
	for k = -3, 3 do
		local a = math.rad(k * 22)
		box(m, V(1, 1, 0.4), S * CFrame.Angles(0, -a, 0) * CFrame.new(0, 64.6, -4.65), C(30, 40, 40), M.Glass)
	end
	for k = 0, 6 do
		local th = math.rad(-90 + k * 30)
		local el = math.rad(20 + math.abs(k - 3) * 2)
		local dir = V(math.sin(th) * math.cos(el), math.sin(el), -math.cos(th) * math.cos(el))
		local b0 = V(math.sin(th) * 4.2, 65.6, -math.cos(th) * 4.2)
		local b1 = b0 + dir * 7
		local b2 = b0 + dir * 12.5
		local p1, p2, p3 = at(b0.X, b0.Y, b0.Z), at(b1.X, b1.Y, b1.Z), at(b2.X, b2.Y, b2.Z)
		box(m, V(1.5, 1.5, 7), CFrame.lookAt((p1 + p2) / 2, p2), cu, M.Metal)
		box(m, V(0.8, 0.8, 5.6), CFrame.lookAt((p2 + p3) / 2, p3), cu, M.Metal)
	end
	-- right arm raised with the torch
	local shR, elR, haR = at(7.4, 53, 0.4), at(9.4, 66, -0.8), at(10.4, 79, -1.8)
	limb(shR, elR, 4.4, cu)
	limb(elR, haR, 3.8, cu)
	box(m, V(3.6, 4, 9), CFrame.lookAt((shR + elR) / 2 + V(0, -1, 0), elR) * CFrame.Angles(0, 0, 0), cd, M.Metal) -- sleeve
	ball(m, 4, haR, cu, M.Metal)
	local t0 = haR + V(0, -3, 0)
	vcyl(m, 9, 2.4, t0 + V(0, 4.5, 0), C(150, 140, 90), M.Metal)
	vcyl(m, 1.4, 7.2, t0 + V(0, 9.4, 0), cu, M.Metal)
	vcyl(m, 1.2, 8, t0 + V(0, 10.6, 0), cd, M.Metal, { Transparency = 0.15 })
	local gold = C(255, 196, 80)
	local fl = ball(m, 4.2, t0 + V(0, 12.8, 0), gold, M.Neon)
	ball(m, 3.4, t0 + V(0.2, 14.8, 0), gold, M.Neon)
	box(m, V(1.8, 3.2, 1.8), CFrame.new(t0 + V(0.4, 16.8, 0)) * CFrame.Angles(math.rad(45), math.rad(45), 0), gold, M.Neon)
	local light = Instance.new("PointLight")
	light.Color = C(255, 200, 110)
	light.Range = 40
	light.Brightness = 1.5
	light.Parent = fl
	-- left arm holding the tablet
	local shL, elL, haL = at(-7.4, 52, 0.4), at(-9.6, 42, -1.5), at(-7.2, 45.5, -5.6)
	limb(shL, elL, 4.2, cu)
	limb(elL, haL, 3.6, cu)
	local tab = box(m, V(9, 15, 1.8), S * CFrame.new(-9.8, 46, -5.3) * CFrame.Angles(math.rad(-8), math.rad(-25), math.rad(-14)), cu, M.Metal)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 20
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Text = "JULY IV\nMDCCLXXVI"
	tl.TextColor3 = C(70, 120, 100)
	tl.Font = Enum.Font.Garamond
	tl.TextScaled = true
	tl.Parent = sg
	sg.Parent = tab
	-- floodlights for the night
	for k = 0, 3 do
		local a = math.rad(45 + k * 90)
		local lp = I + V(math.cos(a) * 24, FH + 1, math.sin(a) * 24)
		local lamp = box(m, V(1.5, 1.5, 2), CFrame.lookAt(lp, I + V(0, top + 40, 0)), C(60, 60, 60), M.Metal)
		local sl = Instance.new("SpotLight")
		sl.Face = Enum.NormalId.Front
		sl.Angle = 35
		sl.Range = 85
		sl.Brightness = 2.5
		sl.Color = C(255, 245, 225)
		sl.Parent = lamp
	end
	m.Parent = f
	return top
end

---------------- NEW YORK: Times Square, the Empire State Building and the Brooklyn Bridge ----------------
-- a big LED billboard: cf faces out (LookVector = the side people see). ads = { {text, bg, fg}, ... }
-- every player's computer flips through the ads (tag "AdScreen")
WB.nycAd = function(parent, cf, w, h, ads)
	local nc = { CanCollide = false }
	box(parent, V(w + 1, h + 1, 0.6), cf * CFrame.new(0, 0, 0.35), C(25, 25, 28), M.Metal, nc)
	local a = ads[1]
	local p, t = sign(parent, a[1], cf, V(w, h, 0.3), a[2], a[3])
	p.Material = M.Neon
	p.CanCollide = false
	local sg = t.Parent
	sg.LightInfluence = 0
	sg.Brightness = 1.6
	sg.PixelsPerStud = math.clamp(math.floor(900 / math.max(w, h)), 8, 25)
	t.TextStrokeTransparency = 0.6
	if #ads > 1 then
		local list = {}
		for _, ad in ipairs(ads) do
			table.insert(list, { ad[1], { ad[2].R, ad[2].G, ad[2].B }, { ad[3].R, ad[3].G, ad[3].B } })
		end
		p:SetAttribute("Ads", game:GetService("HttpService"):JSONEncode(list))
		CollectionService:AddTag(p, "AdScreen")
	end
	return p
end

-- made-up adverts (no real brands)
WB.NYC_ADS = {
	{ "SKYFIZZ 🥤 the bubbliest soda in the city", C(200, 20, 40), C(255, 255, 255) },
	{ "NOVA PHONE 9 📱 thinner than a pancake", C(15, 15, 20), C(120, 220, 255) },
	{ "✈️ WH AIRLINES · fly to 20 cities", C(20, 60, 150), C(255, 220, 80) },
	{ "🍔 BURGER ROCKET · out of this world", C(250, 170, 20), C(90, 20, 10) },
	{ "👟 GALAXY KICKS · run faster", C(110, 30, 170), C(255, 255, 255) },
	{ "🎮 PIXEL PLAY · new games every week", C(20, 160, 90), C(255, 255, 255) },
	{ "🍫 CHOCO CLOUD · melts in your mouth", C(90, 50, 30), C(255, 225, 160) },
	{ "🚕 TURBO TAXI · tap and go", C(255, 205, 0), C(20, 20, 20) },
	{ "🤼 MEGA SLAM ARENA · title match tonight!", C(180, 20, 20), C(255, 230, 0) },
	{ "🍦 FROSTY TWIST · 3 scoops 3 smiles", C(250, 150, 200), C(80, 20, 60) },
	{ "📺 CHANNEL 7 NEWS · live from Times Square", C(30, 30, 40), C(255, 255, 255) },
	{ "🌟 DREAMLIFE · live your dream", C(255, 120, 40), C(255, 255, 255) },
	{ "🧃 SUNNY JUICE · fresh every morning", C(255, 140, 0), C(255, 255, 220) },
	{ "🎭 DRAGON DREAMS · now on Broadway", C(120, 10, 30), C(255, 210, 120) },
}
WB.nycAds = function(k, n)
	local out = {}
	for i = 0, (n or 3) - 1 do
		table.insert(out, WB.NYC_ADS[(k + i * 5 - 1) % #WB.NYC_ADS + 1])
	end
	return out
end

-- TIMES SQUARE: right in front of you when you walk out of the airport (block x -98..-12, z 12..98)
WB.nycTimesSquare = function(z)
	local o = z.origin
	local f = folder("Times Square", z.folder)
	local nc = { CanCollide = false }
	local adN = 0
	local function nextAds(n)
		adN += 1
		return WB.nycAds(adN, n)
	end
	-- the pedestrian plaza
	box(f, V(86, 0.3, 86), CFrame.new(o + V(-55, LIFT + 0.15, 55)), C(72, 72, 78), M.Pavement, nc)
	for x = -92, -18, 12 do
		for zz = 18, 92, 12 do
			box(f, V(1.4, 0.32, 1.4), CFrame.new(o + V(x, LIFT + 0.17, zz)), C(170, 170, 180), M.Metal, nc)
		end
	end
	-- towers on both sides, covered in screens facing the plaza
	local walls = { C(60, 62, 70), C(45, 50, 60), C(80, 76, 72) }
	local towers = {
		{ -89, 25, 18, 26, 92, 1 }, { -89, 54, 18, 28, 132, 1 }, { -89, 84, 18, 28, 84, 1 },
		{ -21, 25, 18, 26, 112, -1 }, { -21, 54, 18, 28, 74, -1 }, { -21, 84, 18, 28, 102, -1 },
	}
	for i, t in ipairs(towers) do
		local cx, cz, w, d, H, side = t[1], t[2], t[3], t[4], t[5], t[6]
		simpleBlock(f, CFrame.new(o + V(cx, 0, cz)), w, d, H, walls[(i - 1) % 3 + 1], M.Concrete, C(40, 50, 65))
		local fx = cx + side * (w / 2 + 0.7)
		local y = 14
		local k = 0
		while y + 10 < H - 4 do
			k += 1
			local bh = (k % 2 == 1) and 18 or 13
			local bw = (k % 3 == 0) and d - 10 or d - 3
			local bp = o + V(fx, y + bh / 2, cz)
			WB.nycAd(f, CFrame.lookAt(bp, bp + V(side, 0, 0)), bw, bh, nextAds(3))
			y += bh + 3
		end
		-- the north towers also show ads towards the airport, the first thing you see
		if cz > 80 then
			local np = o + V(cx, 30, cz + d / 2 + 0.7)
			WB.nycAd(f, CFrame.lookAt(np, np + V(0, 0, 1)), w - 2, 24, nextAds(3))
			local np2 = o + V(cx, 58, cz + d / 2 + 0.7)
			WB.nycAd(f, CFrame.lookAt(np2, np2 + V(0, 0, 1)), w - 2, 16, nextAds(2))
		end
		-- a scrolling news ticker band on the corner towers
		if k > 0 and (i == 1 or i == 4) then
			local tp = o + V(fx + side * 0.2, 11, cz)
			WB.nycAd(f, CFrame.lookAt(tp, tp + V(side, 0, 0)), d - 1, 2.4, {
				{ "★ DREAMLIFE NEWS ★ new flights to Cairo and Dubai ★ fireworks on Saturday ★", C(10, 10, 14), C(255, 60, 60) },
				{ "★ WEATHER ★ sunny, 24°C ★ Statue of Liberty ferries every 5 minutes ★", C(10, 10, 14), C(80, 220, 255) },
			})
		end
	end
	-- Broadway theatre marquee with blinking bulbs (west side, ground floor)
	do
		local mp = o + V(-79.2, 8, 54)
		local mcf = CFrame.lookAt(mp, mp + V(1, 0, 0))
		box(f, V(24, 5, 4), mcf * CFrame.new(0, 0, -2), C(120, 20, 30), M.Metal, nc)
		local _, mt = sign(f, "🎭 BROADWAY · DRAGON DREAMS — a new musical", mcf * CFrame.new(0, 0, -4.1), V(22, 3.4, 0.3), C(250, 245, 230), C(120, 10, 30))
		mt.Parent.LightInfluence = 0
		for x = -11, 11, 2 do
			for _, yy in ipairs({ -2.3, 2.3 }) do
				ball(f, 0.5, (mcf * CFrame.new(x, yy, -4.2)).Position, C(255, 220, 120), M.Neon, nc)
			end
		end
		local dp = o + V(-79.4, 3.5, 54)
		box(f, V(0.4, 7, 10), CFrame.new(dp), C(150, 110, 40), M.Metal)
	end
	-- ONE TIMES SQUARE: the narrow tower at the south end, all screens, with the New Year's ball on top
	do
		local c = o + V(-55, 0, 24)
		box(f, V(22, 120, 18), CFrame.new(c + V(0, 60, 0)), C(150, 150, 155), M.Concrete)
		local y = 14
		local k = 0
		while y < 104 do
			k += 1
			local bh = (k == 1) and 22 or 16
			local bp = c + V(0, y + bh / 2, 9.7)
			WB.nycAd(f, CFrame.lookAt(bp, bp + V(0, 0, 1)), 21, bh, nextAds(3))
			y += bh + 2
		end
		for _, sx in ipairs({ -1, 1 }) do
			local sp = c + V(sx * 11.7, 60, 0)
			WB.nycAd(f, CFrame.lookAt(sp, sp + V(sx, 0, 0)), 16, 40, nextAds(2))
		end
		local s2 = sign(f, "🗽 NY GIFTS & SOUVENIRS", CFrame.lookAt(c + V(0, 6, 9.4), c + V(0, 6, 20)), V(18, 3, 0.3), C(20, 40, 100), C(255, 255, 255))
		s2.CanCollide = false
		box(f, V(10, 8, 0.4), CFrame.new(c + V(0, 4, 9.2)), C(30, 40, 50), M.Glass, { Transparency = 0.3 })
		-- the ball drop
		vcyl(f, 22, 1.2, c + V(0, 131, 0), C(200, 200, 205), M.Metal)
		local bc = c + V(0, 141, 0)
		ball(f, 7, bc, C(200, 230, 255), M.Glass, { Transparency = 0.25 })
		ball(f, 5.5, bc, C(255, 255, 255), M.Neon, nc)
		for k2 = 0, 7 do
			local a = k2 * math.pi / 4
			box(f, V(7.2, 0.2, 0.2), CFrame.new(bc) * CFrame.Angles(0, a, 0), C(255, 200, 120), M.Neon, nc)
		end
	end
	-- THE RED STEPS: a glowing red staircase you can sit on, looking down the square
	do
		local x0, z0 = -55, 56
		for k = 0, 11 do
			local zf = z0 + k * 2.3
			local d = 84 - zf
			local y = (k + 1) * 1
			box(f, V(30, 1, d), CFrame.new(o + V(x0, y - 0.5, zf + d / 2)), C(200, 20, 30), M.Glass, { Transparency = 0.12 })
			box(f, V(30, 0.15, 0.25), CFrame.new(o + V(x0, y - 0.15, zf + 0.15)), C(255, 60, 60), M.Neon, nc)
		end
		box(f, V(30, 12, 0.6), CFrame.new(o + V(x0, 6, 84.2)), C(120, 15, 20), M.Glass)
		box(f, V(30.4, 1.2, 0.3), CFrame.new(o + V(x0, 12.6, 84)), C(200, 200, 205), M.Metal)
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(0.3, 1.2, 28), CFrame.new(o + V(x0 + sx * 15.1, 7.2, 70)) * CFrame.Angles(-math.atan2(12, 27.6), 0, 0), C(200, 200, 205), M.Metal, nc)
		end
		local tk = sign(f, "🎟️ ½ PRICE SHOW TICKETS · TODAY", CFrame.lookAt(o + V(x0, 6, 84.6), o + V(x0, 6, 95)), V(22, 3, 0.3), C(200, 20, 30), C(255, 255, 255))
		tk.CanCollide = false
		box(f, V(6, 3, 0.4), CFrame.new(o + V(x0 - 8, 2, 84.5)), C(30, 40, 50), M.Glass, { Transparency = 0.3 })
		box(f, V(6, 3, 0.4), CFrame.new(o + V(x0 + 8, 2, 84.5)), C(30, 40, 50), M.Glass, { Transparency = 0.3 })
		-- seats on the steps (facing down the square towards the ball tower)
		for _, k in ipairs({ 2, 5, 8 }) do
			for x = -9, 9, 6 do
				local s = Instance.new("Seat")
				s.Anchored = true
				s.Size = V(2, 0.3, 2)
				s.Transparency = 1
				s.CanCollide = false
				local sp = o + V(x0 + x, (k + 1) + 0.2, z0 + k * 2.3 + 1.2)
				s.CFrame = CFrame.lookAt(sp, sp + V(0, 0, -1))
				s.Parent = f
			end
		end
	end
	-- the big sign over the street right outside the airport
	do
		local sp = o + V(-55, 22, 96)
		local s, t = sign(f, "★ TIMES SQUARE ★", CFrame.lookAt(sp, sp + V(0, 0, 1)), V(44, 6, 1), C(15, 15, 20), C(255, 210, 40))
		t.Parent.LightInfluence = 0
		s.Material = M.Neon
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(1.2, 22, 1.2), CFrame.new(o + V(-55 + sx * 23, 11, 96)), C(40, 40, 45), M.Metal)
		end
		local b1 = sign(f, "BROADWAY", CFrame.lookAt(o + V(-14, 11, 98), o + V(-14, 11, 110)), V(8, 1.4, 0.2), C(20, 110, 60), C(255, 255, 255))
		b1.CanCollide = false
		local b2 = sign(f, "7th AVE", CFrame.lookAt(o + V(-96, 11, 98), o + V(-96, 11, 110)), V(7, 1.4, 0.2), C(20, 110, 60), C(255, 255, 255))
		b2.CanCollide = false
		box(f, V(0.5, 11, 0.5), CFrame.new(o + V(-14, 5.5, 97.6)), C(40, 40, 45), M.Metal)
		box(f, V(0.5, 11, 0.5), CFrame.new(o + V(-96, 5.5, 97.6)), C(40, 40, 45), M.Metal)
	end
	-- plaza tables, red chairs, planters and lamps
	for _, p in ipairs({ { -72, 28 }, { -72, 38 }, { -38, 28 }, { -38, 38 } }) do
		local c = o + V(p[1], 0, p[2])
		vcyl(f, 2.6, 2.4, c + V(0, 1.3, 0), C(40, 40, 45), M.Metal)
		vcyl(f, 0.2, 3.4, c + V(0, 2.7, 0), C(200, 200, 205), M.Metal)
		for k = 0, 2 do
			local a = k * math.pi * 2 / 3
			local q = c + V(math.cos(a) * 2.6, 0, math.sin(a) * 2.6)
			box(f, V(1.6, 0.25, 1.6), CFrame.new(q + V(0, 1.6, 0)), C(210, 30, 40), M.Metal)
			box(f, V(1.6, 1.6, 0.2), CFrame.lookAt(q + V(0, 2.4, 0), c + V(0, 2.4, 0)) * CFrame.new(0, 0, 0.8), C(210, 30, 40), M.Metal)
		end
	end
	for _, p in ipairs({ { -75, 18 }, { -35, 18 }, { -76, 64 }, { -34, 64 }, { -76, 94 }, { -34, 94 } }) do
		box(f, V(4, 2, 4), CFrame.new(o + V(p[1], 1, p[2])), C(90, 90, 95), M.Concrete)
		tree(f, o + V(p[1], 2, p[2]), C(70, 120, 60), 8)
	end
	for zz = 30, 78, 24 do
		streetLamp(f, o + V(-77, 0, zz), V(1, 0, 0))
		streetLamp(f, o + V(-33, 0, zz), V(-1, 0, 0))
	end
	-- crowds
	local pts = { o + V(-74, 0, 90), o + V(-74, 0, 48), o + V(-36, 0, 48), o + V(-36, 0, 90) }
	for k = 1, 8 do
		local s = k % 4
		local path = { pts[s + 1], pts[(s + 1) % 4 + 1], pts[(s + 2) % 4 + 1], pts[(s + 3) % 4 + 1] }
		if k > 4 then
			path = { path[4], path[3], path[2], path[1] }
		end
		addPerson({ zone = z.id, path = path, minY = o.Y - 20 })
	end
	for k = 1, 4 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(-62 + k * 3, 0, 46), o + V(-62 + k * 3, 30, 24)), wave = k % 2 == 0 })
	end
end

-- EMPIRE STATE BUILDING: Art Deco setbacks, the mast and a lift to the 86th-floor open-air deck
WB.nycEmpire = function(z)
	local o = z.origin
	local f = folder("Empire State Building", z.folder)
	local nc = { CanCollide = false }
	local c = o + V(165, 0, -55)
	local stone, metal, win = C(214, 206, 186), C(185, 185, 190), C(48, 56, 66)
	-- the lobby (you can walk in): door on the north side, towards the street
	local lcf = CFrame.lookAt(c + V(0, 0.3, 0), c + V(0, 0.3, 1))
	WB.lonHall(f, lcf, 70, 50, 18, stone, M.Limestone, 10, 12, { floor = C(200, 170, 120), roof = stone })
	local function strips(yb, H, W, D, step)
		for _, sz in ipairs({ -1, 1 }) do
			for x = -W / 2 + step / 2, W / 2 - step / 2 + 0.01, step do
				box(f, V(step * 0.42, H - 2, 0.3), CFrame.new(c + V(x, yb + H / 2, sz * (D / 2 + 0.1))), win, M.Glass, nc)
				box(f, V(0.4, H, 0.5), CFrame.new(c + V(x + step / 2, yb + H / 2, sz * (D / 2 + 0.1))), metal, M.Metal, nc)
			end
		end
		for _, sx in ipairs({ -1, 1 }) do
			for zz = -D / 2 + step / 2, D / 2 - step / 2 + 0.01, step do
				box(f, V(0.3, H - 2, step * 0.42), CFrame.new(c + V(sx * (W / 2 + 0.1), yb + H / 2, zz)), win, M.Glass, nc)
				box(f, V(0.5, H, 0.4), CFrame.new(c + V(sx * (W / 2 + 0.1), yb + H / 2, zz + step / 2)), metal, M.Metal, nc)
			end
		end
	end
	-- the tower: { bottom, top, width, depth }
	local tiers = { { 19.5, 34, 62, 44 }, { 34, 150, 48, 32 }, { 150, 172, 38, 26 }, { 172, 186, 30, 20 } }
	for _, t in ipairs(tiers) do
		local H = t[2] - t[1]
		box(f, V(t[3], H, t[4]), CFrame.new(c + V(0, t[1] + H / 2, 0)), stone, M.Limestone)
		strips(t[1], H, t[3], t[4], 4)
		box(f, V(t[3] + 1, 0.8, t[4] + 1), CFrame.new(c + V(0, t[2] - 0.4, 0)), C(196, 188, 168), M.Limestone)
	end
	-- the 86th-floor observation deck: parapet, safety fence and the core with the lift
	local DY = 186
	for _, sz in ipairs({ -1, 1 }) do
		box(f, V(30, 1.6, 0.6), CFrame.new(c + V(0, DY + 0.8, sz * 9.7)), stone, M.Limestone)
		box(f, V(0.6, 1.6, 20), CFrame.new(c + V(sz * 14.7, DY + 0.8, 0)), stone, M.Limestone)
		for x = -14, 14, 2 do
			box(f, V(0.12, 4.4, 0.12), CFrame.new(c + V(x, DY + 3.6, sz * 9.6)), C(60, 60, 64), M.Metal, nc)
		end
		for zz = -9, 9, 2 do
			box(f, V(0.12, 4.4, 0.12), CFrame.new(c + V(sz * 14.6, DY + 3.6, zz)), C(60, 60, 64), M.Metal, nc)
		end
		box(f, V(29.4, 0.15, 0.15), CFrame.new(c + V(0, DY + 5.8, sz * 9.6)), C(60, 60, 64), M.Metal, nc)
		box(f, V(0.15, 0.15, 19.4), CFrame.new(c + V(sz * 14.6, DY + 5.8, 0)), C(60, 60, 64), M.Metal, nc)
	end
	box(f, V(20, 14, 12), CFrame.new(c + V(0, DY + 7, 0)), stone, M.Limestone)
	strips(DY, 14, 20, 12, 4)
	-- the crown: lit up at night in red, white and blue
	box(f, V(16, 8, 10), CFrame.new(c + V(0, DY + 18, 0)), stone, M.Limestone)
	local lc = { C(230, 40, 50), C(255, 255, 255), C(40, 90, 220) }
	for k = 0, 2 do
		for _, sz in ipairs({ -1, 1 }) do
			box(f, V(16.4 - k * 2, 0.6, 0.2), CFrame.new(c + V(0, DY + 15 + k * 2.5, sz * (5.1))), lc[k + 1], M.Neon, nc)
		end
	end
	-- the mast and the antenna
	local my = DY + 22
	for k, d in ipairs({ 10, 8.5, 7, 5.8, 4.6 }) do
		vcyl(f, 7, d, c + V(0, my + (k - 0.5) * 7, 0), (k % 2 == 0) and metal or stone, (k % 2 == 0) and M.Metal or M.Limestone)
		for j = 0, 7 do
			local a = j * math.pi / 4
			box(f, V(0.4, 6.4, 0.6), CFrame.new(c + V(0, my + (k - 0.5) * 7, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -d / 2 - 0.1), C(140, 140, 150), M.Metal, nc)
		end
	end
	ball(f, 4.2, c + V(0, my + 36, 0), metal, M.Metal)
	vcyl(f, 24, 1.4, c + V(0, my + 48, 0), C(200, 200, 205), M.Metal)
	vcyl(f, 18, 0.7, c + V(0, my + 69, 0), C(200, 200, 205), M.Metal)
	ball(f, 1.4, c + V(0, my + 78.5, 0), C(255, 40, 40), M.Neon, nc)
	-- outside: the entrance, the name and flags
	local ent = c + V(0, 0, 25)
	box(f, V(16, 1, 4), CFrame.new(ent + V(0, 13, 2)), C(60, 50, 40), M.Metal)
	local es, et = sign(f, "EMPIRE STATE BUILDING", CFrame.lookAt(ent + V(0, 15.5, 0.9), ent + V(0, 15.5, 10)), V(30, 2.6, 0.3), C(30, 26, 22), C(230, 190, 90))
	es.CanCollide = false
	et.Parent.LightInfluence = 0
	for _, sx in ipairs({ -1, 1 }) do
		vcyl(f, 10, 0.25, ent + V(sx * 7, 18.5, 3), C(230, 230, 230), M.Metal)
		box(f, V(0.1, 2.2, 3.6), CFrame.new(ent + V(sx * 7, 22, 4.9)), C(30, 60, 140), M.Fabric, nc)
	end
	-- inside the lobby: marble walls, the golden Art Deco mural and the lifts
	local back = c + V(0, 0, -23.4)
	box(f, V(24, 14, 0.3), CFrame.new(back + V(0, 8, 0)), C(130, 90, 40), M.Marble)
	box(f, V(4, 10, 0.3), CFrame.new(back + V(0, 7, 0.3)), C(230, 190, 90), M.Metal) -- the tower picture in gold
	box(f, V(1, 4, 0.3), CFrame.new(back + V(0, 14, 0.3)), C(230, 190, 90), M.Metal)
	for k = -5, 5 do
		local a = k * 0.16
		box(f, V(0.25, 8, 0.2), CFrame.new(back + V(0, 13, 0.4)) * CFrame.Angles(0, 0, a) * CFrame.new(0, 3, 0), C(255, 210, 110), M.Neon, nc)
	end
	-- the Art Deco lobby: rose marble walls with gold bands, a gold-leaf ceiling, a dark marble runner
	local gold, bronze, rose = C(220, 180, 85), C(150, 105, 55), C(150, 100, 82)
	box(f, V(10, 0.05, 46), CFrame.new(c + V(0, 0.63, 0)), C(60, 45, 40), M.Marble, nc)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.3, 0.06, 46), CFrame.new(c + V(sx * 5.2, 0.64, 0)), gold, M.Metal, nc)
		box(f, V(0.2, 12, 46), CFrame.new(c + V(sx * 33.4, 6.6, 0)), rose, M.Marble, nc)
		box(f, V(0.25, 0.6, 46), CFrame.new(c + V(sx * 33.3, 12.9, 0)), gold, M.Metal, nc)
		box(f, V(28, 12, 0.2), CFrame.new(c + V(sx * 19, 6.6, 23.4)), rose, M.Marble, nc)
	end
	box(f, V(66, 12, 0.2), CFrame.new(c + V(0, 6.6, -23.6)), rose, M.Marble, nc)
	box(f, V(66, 0.6, 0.25), CFrame.new(c + V(0, 12.9, -23.5)), gold, M.Metal, nc)
	box(f, V(66, 0.15, 46), CFrame.new(c + V(0, 18.2, 0)), C(200, 160, 70), M.Metal, nc)
	for x = -24, 24, 12 do
		box(f, V(0.4, 0.1, 44), CFrame.new(c + V(x, 18.05, 0)), C(255, 220, 140), M.Neon, nc)
	end
	for _, zz in ipairs({ -14, 0, 14 }) do
		vcyl(f, 0.1, 7, c + V(0, 18.05, zz), gold, M.Metal, nc)
		vcyl(f, 0.12, 4, c + V(0, 18.0, zz), C(255, 225, 150), M.Neon, nc)
	end
	-- the two banks of bronze lifts (every door takes you up to the 86th-floor deck)
	for _, sx in ipairs({ -1, 1 }) do
		for _, zz in ipairs({ -15, -5, 5, 15 }) do
			local door = box(f, V(0.4, 9, 5), CFrame.new(c + V(sx * 33.1, 5.1, zz)), bronze, M.Metal)
			box(f, V(0.1, 9, 0.15), CFrame.new(c + V(sx * 32.88, 5.1, zz)), C(90, 60, 30), M.Metal, nc)
			local fan = box(f, V(0.3, 4.6, 4.6), CFrame.new(c + V(sx * 33.05, 10.6, zz)), gold, M.Metal, nc)
			fan.Shape = Enum.PartType.Cylinder
			box(f, V(0.2, 0.5, 2.4), CFrame.new(c + V(sx * 32.9, 10.8, zz)), C(255, 170, 60), M.Neon, nc)
			box(f, V(0.2, 0.9, 0.6), CFrame.new(c + V(sx * 33.05, 4.6, zz + 3.3)), C(40, 40, 44), M.Metal, nc)
			ball(f, 0.3, c + V(sx * 32.9, 4.8, zz + 3.3), C(255, 230, 150), M.Neon, nc)
			local pp = prompt(door, "Lift to the 86th floor 🛗", "Empire State Building · 320 m", "towerLift", "empirestate:0:1")
			pp.MaxActivationDistance = 14
		end
		local bl = box(f, V(1, 1, 1), CFrame.new(c + V(sx * 31, 10, 0)), C(0, 0, 0), M.Wood, { Transparency = 1, CanCollide = false })
		label(bl, "🛗 LIFTS TO THE 86th FLOOR", 2, C(255, 230, 160), 12, 1.8)
	end
	local ob = sign(f, "🏙️ 86th FLOOR OBSERVATORY ➜ LIFTS ⇆", CFrame.lookAt(c + V(0, 15, 10), c + V(0, 15, 30)), V(24, 2.2, 0.3), C(30, 26, 22), gold)
	ob.CanCollide = false
	-- the ticket desk, the queue ropes and the staff
	box(f, V(12, 3, 3), CFrame.new(c + V(0, 2.1, 2)), C(70, 45, 30), M.Wood)
	box(f, V(12.4, 0.3, 3.4), CFrame.new(c + V(0, 3.75, 2)), C(40, 30, 25), M.Marble)
	local tk = sign(f, "🎟️ OBSERVATORY TICKETS", CFrame.lookAt(c + V(0, 2.4, 3.55), c + V(0, 2.4, 10)), V(10, 1.2, 0.1), C(30, 26, 22), gold)
	tk.CanCollide = false
	addPerson({ zone = z.id, cf = CFrame.lookAt(c + V(-3, 0.6, -0.5), c + V(-3, 0.6, 10)) })
	addPerson({ zone = z.id, cf = CFrame.lookAt(c + V(3, 0.6, -0.5), c + V(3, 0.6, 10)) })
	for _, x in ipairs({ -4, 4 }) do
		for zz = 7, 19, 4 do
			vcyl(f, 3, 0.3, c + V(x, 2.1, zz), C(210, 210, 215), M.Metal)
			ball(f, 0.5, c + V(x, 3.7, zz), C(210, 210, 215), M.Metal)
		end
		box(f, V(0.15, 0.25, 12), CFrame.new(c + V(x, 3.2, 13)), C(150, 20, 30), M.Fabric, nc)
	end
	-- a model of the tower in a glass case, and the "built in 410 days" steel beam
	local mc = c + V(-20, 0.6, -12)
	box(f, V(5, 3, 5), CFrame.new(mc + V(0, 1.5, 0)), C(40, 30, 25), M.Marble)
	for k, d in ipairs({ { 3.4, 1.2 }, { 2.6, 4.2 }, { 1.8, 1.2 }, { 1.2, 0.8 } }) do
		local y = 3
		for j = 1, k - 1 do
			y += ({ 1.2, 4.2, 1.2 })[j]
		end
		box(f, V(d[1], d[2], d[1] * 0.7), CFrame.new(mc + V(0, y + d[2] / 2, 0)), C(220, 210, 190), M.Limestone, nc)
	end
	vcyl(f, 2.4, 0.2, mc + V(0, 11.6, 0), C(210, 210, 215), M.Metal, nc)
	box(f, V(4.6, 9.4, 4.6), CFrame.new(mc + V(0, 7.7, 0)), C(220, 235, 245), M.Glass, { Transparency = 0.75 })
	local ms = sign(f, "🏙️ THE TOWER · 102 floors, 443 m to the tip", CFrame.lookAt(mc + V(0, 1.5, 2.6), mc + V(0, 1.5, 10)), V(4.6, 1, 0.1), C(30, 26, 22), gold)
	ms.CanCollide = false
	local bm = c + V(20, 0.6, -12)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(1, 3, 1), CFrame.new(bm + V(sx * 6, 1.5, 0)), C(60, 60, 64), M.Metal)
	end
	box(f, V(16, 0.4, 1.4), CFrame.new(bm + V(0, 3.2, 0)), C(150, 70, 45), M.CorrodedMetal)
	box(f, V(16, 1.4, 0.3), CFrame.new(bm + V(0, 3.9, 0)), C(150, 70, 45), M.CorrodedMetal)
	box(f, V(16, 0.4, 1.4), CFrame.new(bm + V(0, 4.6, 0)), C(150, 70, 45), M.CorrodedMetal)
	local bs = sign(f, "🏗️ BUILT IN JUST 410 DAYS · 1930–1931", CFrame.lookAt(bm + V(0, 1.4, 0.8), bm + V(0, 1.4, 10)), V(9, 1.2, 0.1), C(30, 26, 22), gold)
	bs.CanCollide = false
	for _, x in ipairs({ -22, 22 }) do
		WB.lonPainting(f, CFrame.lookAt(c + V(x, 8, -23.3), c + V(x, 8, 0)), 9, 6, { C(70, 70, 72), C(140, 140, 140), C(200, 200, 200) }, x < 0 and "Steelworkers high above the city, 1930" or "Opening day, 1 May 1931")
	end
	-- the gift shop corner
	local gs = c + V(-23, 0.6, 17)
	for k = 0, 1 do
		box(f, V(10, 5, 1.6), CFrame.new(gs + V(0, 2.5, k * 4 - 2)), C(90, 60, 40), M.Wood)
		for x = -4, 4, 1.6 do
			box(f, V(0.6, 1.6, 0.6), CFrame.new(gs + V(x, 5.8, k * 4 - 2)), (math.floor(x) % 2 == 0) and gold or C(200, 200, 205), M.Metal, nc)
		end
	end
	local gsS = sign(f, "🎁 GIFT SHOP", CFrame.lookAt(gs + V(0, 9, 4), gs + V(0, 9, 10)), V(8, 1.4, 0.2), C(150, 20, 30), C(255, 255, 255))
	gsS.CanCollide = false
	-- Art Deco wall lights
	for _, x in ipairs({ -30, -15.5, 15.5, 30 }) do
		local wl = box(f, V(1.6, 2.4, 0.3), CFrame.new(c + V(x, 10, -23.3)), C(255, 220, 150), M.Neon, nc)
		if math.abs(x) < 20 then
			local l = Instance.new("PointLight")
			l.Range, l.Brightness, l.Color = 26, 0.8, C(255, 220, 160)
			l.Parent = wl
		end
	end
	addPerson({ zone = z.id, path = { c + V(-10, 0.6, 18), c + V(-26, 0.6, 0), c + V(-10, 0.6, -18), c + V(10, 0.6, -18), c + V(26, 0.6, 0), c + V(10, 0.6, 18) } })
	addPerson({ zone = z.id, cf = CFrame.lookAt(c + V(0, 0.6, 14), c + V(0, 0.6, 2)) })
	addPerson({ zone = z.id, cf = CFrame.lookAt(c + V(-20, 0.6, -6), mc) })
	local down = box(f, V(5, 7, 0.4), CFrame.new(c + V(0, DY + 3.5, 6.2)), C(190, 150, 80), M.Metal)
	prompt(down, "Lift down 🛗", "Back to the lobby", "towerLift", "empirestate:1:0")
	WB.lifts.empirestate = {
		zone = z.id, heights = { [0] = 0, [1] = 320 },
		names = { [0] = "the lobby", [1] = "the 86th-floor deck of the EMPIRE STATE BUILDING" },
		spots = {
			[0] = CFrame.lookAt(c + V(0, 3.5, 12), c + V(0, 3.5, 30)),
			[1] = CFrame.lookAt(c + V(0, DY + 3.5, 8), c + V(0, DY + 3.5, 60)),
		},
		icon = "🏙️",
		msg = { [1] = "🏙️ 86th floor! Look north to see the lights of Times Square" },
		xp = "Empire State Building", post = "On the 86th floor of the Empire State Building, the whole city below 🏙️🗽",
	}
	for k = 1, 3 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(c + V(-10 + k * 5, DY + 0.5, 8.6), c + V(-10 + k * 5, DY + 0.5, 60)), wave = k == 2 })
	end
end

-- THE BROOKLYN BRIDGE: stone towers with pointed Gothic arches, steel cables in a web,
-- a wooden walkway in the middle, from the city across the harbour to Brooklyn
WB.nycBrooklyn = function(z)
	local o = z.origin
	local f = folder("Brooklyn Bridge", z.folder)
	local nc = { CanCollide = false }
	local X, DECK, BW = -450, 24, 30
	local Z1, Z2 = -344, -760 -- the water
	local T1, T2 = -420, -684 -- the towers
	local stone, stoneD, steel = C(178, 158, 128), C(150, 132, 106), C(120, 112, 100)
	local function beam(a, b, t, col, extra)
		local d = b - a
		if d.Magnitude < 0.05 then
			return
		end
		local up = math.abs(d.Unit.Y) > 0.99 and V(1, 0, 0) or V(0, 1, 0)
		return box(f, V(t, t, d.Magnitude + t * 0.5), CFrame.lookAt((a + b) / 2, b, up), col or steel, M.Metal, extra)
	end
	local function P(x, y, zz)
		return o + V(X + x, y, zz)
	end
	-- BROOKLYN: new land across the water
	fillRect(z, -720, -960, -180, -760, M.Pavement, 40)
	fillRect(z, -724, -964, -176, -756, M.Sand, 1)
	fillRect(z, -720, -800, -180, -760, M.Grass, 2)
	-- approach ramps (stone embankments)
	wedge(f, V(BW, DECK, 164), CFrame.new(P(0, DECK / 2, -262)) * CFrame.Angles(0, math.pi, 0), stoneD, M.Granite)
	wedge(f, V(BW, DECK, 140), CFrame.new(P(0, DECK / 2, -830)), stoneD, M.Granite)
	for _, r in ipairs({ { P(0, 0, -180), P(0, DECK, Z1) }, { P(0, DECK, Z2), P(0, 0, -900) } }) do
		local a, b = r[1], r[2]
		local cf = CFrame.lookAt((a + b) / 2, b)
		box(f, V(BW - 10, 0.3, (b - a).Magnitude), cf * CFrame.new(0, 0.2, 0), C(70, 70, 75), M.Asphalt, nc)
		box(f, V(8, 0.35, (b - a).Magnitude), cf * CFrame.new(0, 0.25, 0), C(150, 112, 75), M.WoodPlanks, nc)
	end
	-- the deck
	local len = Z1 - Z2
	local mid = (Z1 + Z2) / 2
	box(f, V(BW, 2, len), CFrame.new(P(0, DECK - 1, mid)), C(70, 70, 75), M.Asphalt)
	box(f, V(8, 0.3, len), CFrame.new(P(0, DECK + 0.15, mid)), C(150, 112, 75), M.WoodPlanks, nc)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.3, 0.15, len - 10), CFrame.new(P(sx * 9.5, DECK + 0.08, mid)), C(255, 255, 255), SMOOTH, nc)
		box(f, V(1.5, 5, len), CFrame.new(P(sx * 15.2, DECK - 2.5, mid)), steel, M.Metal) -- side girders
		box(f, V(0.3, 1.2, len), CFrame.new(P(sx * 15.4, DECK + 1.4, mid)), C(90, 80, 70), M.Metal) -- railing
		for zz = Z2 + 8, Z1 - 8, 16 do
			beam(P(sx * 15.3, DECK - 5, zz - 8), P(sx * 15.3, DECK, zz + 8), 0.35, steel, nc)
			beam(P(sx * 15.3, DECK, zz - 8), P(sx * 15.3, DECK - 5, zz + 8), 0.35, steel, nc)
		end
	end
	-- the two towers
	for _, tz in ipairs({ T1, T2 }) do
		box(f, V(46, 62, 20), CFrame.new(P(0, DECK - 31, tz)), stoneD, M.Granite)
		for _, col in ipairs({ { -18, 8 }, { 0, 10 }, { 18, 8 } }) do
			box(f, V(col[2], 28, 16), CFrame.new(P(col[1], DECK + 14, tz)), stone, M.Limestone)
		end
		box(f, V(44, 36, 16), CFrame.new(P(0, DECK + 46, tz)), stone, M.Limestone)
		box(f, V(46, 2, 18), CFrame.new(P(0, DECK + 65, tz)), stoneD, M.Limestone)
		-- the pointed Gothic tops of the two arches
		for _, ox in ipairs({ -9.5, 9.5 }) do
			wedge(f, V(16, 8, 4.5), CFrame.new(P(ox - 2.25, DECK + 24, tz)) * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(0, 0, math.pi), stone, M.Limestone)
			wedge(f, V(16, 8, 4.5), CFrame.new(P(ox + 2.25, DECK + 24, tz)) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, math.pi), stone, M.Limestone)
		end
		-- tall pointed panels on the faces above the arches
		for _, sz in ipairs({ -1, 1 }) do
			for _, ox in ipairs({ -9.5, 9.5 }) do
				box(f, V(5, 18, 0.4), CFrame.new(P(ox, DECK + 44, tz + sz * 8.1)), stoneD, M.Limestone, nc)
			end
		end
		-- lamps on the towers
		for _, ox in ipairs({ -9.5, 9.5 }) do
			ball(f, 1.2, P(ox, DECK + 29, tz + 8.4), C(255, 230, 170), M.Neon, nc)
			ball(f, 1.2, P(ox, DECK + 29, tz - 8.4), C(255, 230, 170), M.Neon, nc)
		end
	end
	-- the main cables, the vertical hangers and the famous diagonal stays
	local TOP = DECK + 64
	local cableX = { -14.5, -4.5, 4.5, 14.5 }
	local function cableY(zz)
		if zz <= T1 and zz >= T2 then
			local t = (T1 - zz) / (T1 - T2)
			return TOP - (TOP - DECK - 5) * 4 * t * (1 - t)
		end
		local zA, zEnd = (zz > T1) and T1 or T2, (zz > T1) and (Z1 - 6) or (Z2 + 6)
		local t = (zz - zA) / (zEnd - zA)
		return TOP + (DECK + 3 - TOP) * t - 6 * 4 * t * (1 - t)
	end
	for _, cx in ipairs(cableX) do
		local pts = {}
		for k = 0, 6 do
			local zz = (Z1 - 6) + (T1 - (Z1 - 6)) * k / 6
			table.insert(pts, zz)
		end
		for k = 1, 22 do
			table.insert(pts, T1 + (T2 - T1) * k / 22)
		end
		for k = 1, 6 do
			table.insert(pts, T2 + ((Z2 + 6) - T2) * k / 6)
		end
		for k = 1, #pts - 1 do
			beam(P(cx, cableY(pts[k]), pts[k]), P(cx, cableY(pts[k + 1]), pts[k + 1]), 1, steel)
		end
		for zz = Z1 - 14, Z2 + 14, -10 do
			local cy = cableY(zz)
			if cy - DECK > 2 and math.abs(zz - T1) > 10 and math.abs(zz - T2) > 10 then
				box(f, V(0.2, cy - DECK, 0.2), CFrame.new(P(cx, (cy + DECK) / 2, zz)), steel, M.Metal, nc)
			end
		end
		for _, tz in ipairs({ T1, T2 }) do
			for _, dir in ipairs({ -1, 1 }) do
				for d = 16, 72, 14 do
					local zz = tz + dir * d
					if zz < Z1 - 6 and zz > Z2 + 6 then
						beam(P(cx, TOP - 4, tz + dir * 8), P(cx, DECK + 1, zz), 0.25, steel, nc)
					end
				end
			end
		end
		-- stone anchor posts where the cables end
		box(f, V(3, 5, 3), CFrame.new(P(cx, DECK + 2.5, Z1 - 6)), stoneD, M.Granite)
		box(f, V(3, 5, 3), CFrame.new(P(cx, DECK + 2.5, Z2 + 6)), stoneD, M.Granite)
	end
	-- lamps along the walkway
	for zz = Z1 - 30, Z2 + 30, -46 do
		if math.abs(zz - T1) > 14 and math.abs(zz - T2) > 14 then
			streetLamp(f, P(-4.6, DECK, zz), V(1, 0, 0))
			streetLamp(f, P(4.6, DECK, zz + 23), V(-1, 0, 0))
		end
	end
	local s1 = sign(f, "BROOKLYN BRIDGE 🌉 · walk across to Brooklyn", CFrame.lookAt(P(0, 6, -176), P(0, 6, -160)), V(26, 3, 0.4), C(20, 70, 50), C(255, 255, 255))
	box(f, V(0.6, 6, 0.6), CFrame.new(P(-12, 3, -176)), C(40, 40, 45), M.Metal)
	box(f, V(0.6, 6, 0.6), CFrame.new(P(12, 3, -176)), C(40, 40, 45), M.Metal)
	s1.CanCollide = true
	local s2 = sign(f, "WELCOME TO BROOKLYN ✨", CFrame.lookAt(P(0, DECK + 8, Z2 + 2), P(0, DECK + 8, Z2 + 20)), V(20, 2.6, 0.4), C(20, 50, 110), C(255, 255, 255))
	s2.CanCollide = false
	box(f, V(0.5, 8, 0.5), CFrame.new(P(-10.5, DECK + 4, Z2 + 2)), C(40, 40, 45), M.Metal)
	box(f, V(0.5, 8, 0.5), CFrame.new(P(10.5, DECK + 4, Z2 + 2)), C(40, 40, 45), M.Metal)
	local s3 = sign(f, "➜ BROOKLYN BRIDGE", CFrame.lookAt(o + V(-345, 6, -176), o + V(-330, 6, -176)), V(12, 2.2, 0.3), C(20, 70, 50), C(255, 255, 255))
	s3.CanCollide = false
	box(f, V(0.5, 6, 0.5), CFrame.new(o + V(-345.5, 3, -176)), C(40, 40, 45), M.Metal)
	-- people walking over the bridge
	for k = 1, 4 do
		local a, b = P(-2, 0, -190), P(2, 0, -890)
		local path = { a, P(0, DECK, mid), b, P(0, DECK, mid) }
		if k % 2 == 0 then
			path = { b, P(0, DECK, mid), a, P(0, DECK, mid) }
		end
		addPerson({ zone = z.id, path = path, minY = o.Y - 20 })
	end

	-- BROOKLYN: Bridge Park on the waterfront, a glass carousel house and brownstone streets
	local bf = folder("Brooklyn", z.folder)
	for x = -712, -190, 8 do
		box(bf, V(8.2, 0.3, 0.3), CFrame.new(o + V(x + 4, 3.4, -762)), C(40, 50, 45), M.Metal, nc)
		box(bf, V(0.3, 3.4, 0.3), CFrame.new(o + V(x, 1.7, -762)), C(40, 50, 45), M.Metal, nc)
	end
	box(bf, V(540, 0.3, 6), CFrame.new(o + V(-450, LIFT + 0.15, -766)), C(150, 112, 75), M.WoodPlanks, nc)
	for x = -700, -200, 30 do
		if math.abs(x - X) > 22 and math.abs(x + 560) > 24 then
			tree(bf, o + V(x, 0, -786), C(70, 120, 55), 11)
			box(bf, V(5, 0.4, 1.6), CFrame.new(o + V(x + 12, 1.6, -772)), C(120, 90, 60), M.Wood)
			box(bf, V(5, 1.6, 0.3), CFrame.new(o + V(x + 12, 2.4, -772.8)), C(120, 90, 60), M.Wood)
			streetLamp(bf, o + V(x + 20, 0, -770), V(0, 0, 1))
		end
	end
	do -- the glass carousel house
		local cc = o + V(-560, 0, -780)
		local cbase = box(bf, V(30, 0.6, 30), CFrame.new(cc + V(0, 0.3, 0)), C(200, 200, 200), M.Concrete)
		for _, sx in ipairs({ -1, 1 }) do
			box(bf, V(0.4, 12, 30), CFrame.new(cc + V(sx * 15, 6.6, 0)), C(200, 230, 240), M.Glass, { Transparency = 0.6 })
			box(bf, V(30, 12, 0.4), CFrame.new(cc + V(0, 6.6, sx * 15)), C(200, 230, 240), M.Glass, { Transparency = 0.6 })
		end
		box(bf, V(31, 0.8, 31), CFrame.new(cc + V(0, 13, 0)), C(230, 230, 230), M.Concrete)
		vcyl(bf, 1, 20, cc + V(0, 1.1, 0), C(200, 160, 90), M.WoodPlanks)
		vcyl(bf, 2, 21, cc + V(0, 10, 0), C(240, 200, 120), M.Wood)
		vcyl(bf, 9, 2, cc + V(0, 5.5, 0), C(212, 175, 55), M.Metal)
		local cols = { C(250, 250, 250), C(200, 140, 80), C(230, 200, 120), C(150, 100, 70) }
		for k = 0, 7 do
			local a = k * math.pi / 4
			local q = cc + V(math.cos(a) * 7, 0, math.sin(a) * 7)
			vcyl(bf, 8, 0.25, q + V(0, 5.5, 0), C(212, 175, 55), M.Metal, nc)
			local hcf = CFrame.lookAt(q + V(0, 4, 0), q + V(-math.sin(a), 4, math.cos(a)))
			box(bf, V(1.2, 1.6, 3.4), hcf, cols[k % 4 + 1], M.SmoothPlastic, nc)
			box(bf, V(1, 1.6, 1), hcf * CFrame.new(0, 1.2, -1.8) * CFrame.Angles(math.rad(-25), 0, 0), cols[k % 4 + 1], M.SmoothPlastic, nc)
			for _, lx in ipairs({ -0.4, 0.4 }) do
				box(bf, V(0.3, 2.4, 0.3), hcf * CFrame.new(lx, -1.6, -1.2), cols[k % 4 + 1], M.SmoothPlastic, nc)
				box(bf, V(0.3, 2.4, 0.3), hcf * CFrame.new(lx, -1.6, 1.2), cols[k % 4 + 1], M.SmoothPlastic, nc)
			end
		end
		label(cbase, "🎠 BROOKLYN CAROUSEL", 16, C(255, 240, 200), 14, 2.4)
	end
	-- a street along the park and rows of brownstones
	box(bf, V(234, 0.4, 20), CFrame.new(o + V(-583, LIFT - 0.15, -830)), ASPHALT, M.Asphalt, nc)
	box(bf, V(234, 0.4, 20), CFrame.new(o + V(-317, LIFT - 0.15, -830)), ASPHALT, M.Asphalt, nc)
	local browns = { C(112, 72, 56), C(96, 62, 50), C(130, 84, 62), C(150, 70, 55) }
	for _, row in ipairs({ { -700, -480 }, { -420, -200 } }) do
		for x = row[1], row[2] - 10, 11 do
			local hc = o + V(x + 5.5, 0, -856)
			local H = 18 + rng:NextInteger(0, 1) * 4
			local col = pick(browns)
			box(bf, V(11, H, 14), CFrame.new(hc + V(0, H / 2, -7)), col, M.Sandstone)
			box(bf, V(11.4, 1.2, 14.6), CFrame.new(hc + V(0, H + 0.4, -7)), C(60, 45, 40), M.Wood)
			for _, y in ipairs({ 8, 12.5, 17 }) do
				if y < H - 1 then
					box(bf, V(7.6, 2.6, 0.3), CFrame.new(hc + V(0.6, y, 0.05)), C(40, 45, 55), M.Glass, nc)
				end
			end
			wedge(bf, V(3, 4, 5), CFrame.new(hc + V(-3, 2, 2.5)) * CFrame.Angles(0, math.pi, 0), C(90, 60, 48), M.Sandstone)
			box(bf, V(2.2, 3.6, 0.3), CFrame.new(hc + V(-3, 5.8, 0.05)), C(50, 30, 22), M.Wood)
		end
	end
	for k = 1, 4 do
		local x1 = -690 + k * 90
		addPerson({ zone = z.id, path = { o + V(x1, 0, -776), o + V(x1 + 80, 0, -776), o + V(x1 + 80, 0, -842), o + V(x1, 0, -842) }, minY = o.Y - 20 })
	end
end

local function buildUSA(z)
	baseZone(z, M.Concrete)
	local o = z.origin
	local f = z.folder
	cityGrid(z, {
		style = "nyc",
		reserved = { R(-900, -900, 900, -344), R(-98, 12, -12, 98), R(122, -98, 208, -12) },
		noSkyline = { R(-472, -344, -428, -168) },
		water = { { -1450, -1450, 1450, -344, { "z2" } } },
		trafficLines = 7,
	})
	boatDock(z, V(-250, 0, -344), V(0, 0, -1))
	for _, nb in ipairs({ "nycTimesSquare", "nycEmpire", "nycBrooklyn" }) do
		local okN, errN = pcall(WB[nb], z)
		if not okN then
			warn("[WorldBuilder] " .. nb .. " failed: " .. tostring(errN))
		end
	end
	local okA, errA = pcall(WB.atlanticCoast, z, folder("AtlanticCoast", f))
	if not okA then
		warn("[WorldBuilder] Atlantic coast failed: " .. tostring(errA))
	end
	-- Liberty Island out in the harbour
	local I = o + V(60, 0, -520)
	Terrain:FillCylinder(CFrame.new(I + V(0, -14, 0)), 20, 100, M.Sand)
	Terrain:FillCylinder(CFrame.new(I + V(0, -12, 0)), 24, 76, M.Rock)
	Terrain:FillCylinder(CFrame.new(I + V(0, -2, 0)), 4, 72, M.Grass)
	local lf = folder("Liberty Island", f)
	for i = 0, 39 do -- granite sea wall and the promenade
		local a = i / 40 * math.pi * 2
		local p = I + V(math.cos(a) * 73, 0, math.sin(a) * 73)
		box(lf, V(2.2, 5, 12.2), CFrame.lookAt(p + V(0, -0.5, 0), I + V(0, -0.5, 0)) * CFrame.Angles(0, math.rad(90), 0), C(150, 145, 135), M.Granite)
		local q = I + V(math.cos(a) * 66, LIFT + 0.05, math.sin(a) * 66)
		box(lf, V(9, 0.3, 11), CFrame.lookAt(q, I + V(0, q.Y - I.Y, 0)) * CFrame.Angles(0, math.rad(90), 0), C(185, 180, 170), M.Pavement, { CanCollide = false })
		if i % 2 == 0 then
			tree(lf, I + V(math.cos(a + 0.08) * 56, 0, math.sin(a + 0.08) * 56), C(70, 110, 55), 12)
		elseif i % 4 == 1 then
			streetLamp(lf, I + V(math.cos(a) * 70, 0, math.sin(a) * 70), V(-math.cos(a), 0, -math.sin(a)))
		end
	end
	local top = libertyStatue(lf, I)
	WB.liberty = {
		island = I + V(0, 0, 64),
		deck = CFrame.lookAt(I + V(-10, top + 3.5, 12), I + V(-10, top + 3.5, 80)),
	}
	-- ferry pier facing the city
	box(lf, V(10, 1, 26), CFrame.new(I + V(-20, 1, 84)), C(140, 110, 80), M.WoodPlanks)
	for zz = 74, 96, 7 do
		for _, x in ipairs({ -24, -16 }) do
			vcyl(lf, 14, 1, I + V(x, -5, zz), C(90, 75, 60), M.Wood)
		end
	end
	addPerson({ zone = z.id, path = { I + V(0, 0, 64), I + V(45, 0, 45), I + V(64, 0, 0), I + V(45, 0, -45), I + V(0, 0, -64), I + V(-45, 0, -45), I + V(-64, 0, 0), I + V(-45, 0, 45) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, path = { I + V(-45, 0, -45), I + V(0, 0, -64), I + V(45, 0, -45), I + V(64, 0, 0), I + V(45, 0, 45), I + V(0, 0, 64) }, minY = o.Y - 20 })
	for k = 1, 3 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(I + V(-8 + k * 5, 0.4, 62), I + V(-8 + k * 5, 30, 0)), wave = k == 2 })
	end
	-- harbour traffic: island ferry, a cargo ship and sailboats
	seaTraffic(z, {
		{ "ferry", V(26, 0, -372), V(26, 0, -424), 4, { name = "HARBOR FERRY", color = C(240, 120, 30) } },
		{ "cargo", V(-1300, 0, -1000), V(1300, 0, -1000), 6 },
		{ "sail", V(-120, 0, -640), V(300, 0, -820), 5 },
		{ "sail", V(400, 0, -820), V(800, 0, -650), 4 },
		{ "cruise", V(1200, 0, -1250), V(-1200, 0, -1250), 5 },
	})
end

---------------- JAPAN: Tokyo ----------------
local function buildJapan(z)
	baseZone(z, M.Grass)
	local o = z.origin
	local f = z.folder
	local red = C(190, 40, 30)
	for i = 0, 5 do
		local p = o + V(0, 0, 60 - i * 30)
		vcyl(f, 18, 2, p + V(-9, 9, 0), red, M.Wood)
		vcyl(f, 18, 2, p + V(9, 9, 0), red, M.Wood)
		box(f, V(26, 2, 3), CFrame.new(p + V(0, 18, 0)), C(30, 30, 30), M.Wood)
		box(f, V(22, 1.2, 2), CFrame.new(p + V(0, 15, 0)), red, M.Wood)
	end
	local pp = o + V(0, 0, -160)
	for lvl = 0, 4 do
		local w = 34 - lvl * 5
		box(f, V(w - 6, 8, w - 6), CFrame.new(pp + V(0, 4 + lvl * 10, 0)), C(150, 40, 30), M.Wood)
		box(f, V(w + 4, 1.5, w + 4), CFrame.new(pp + V(0, 9 + lvl * 10, 0)), C(50, 50, 55), M.Slate)
	end
	vcyl(f, 14, 1, pp + V(0, 57, 0), C(212, 175, 55), M.Metal)
	for zz = -195, 55, 25 do
		for _, x in ipairs({ -32, 32 }) do
			tree(f, o + V(x, 0, zz), C(245, 175, 200), 10)
		end
	end
	-- Mt. Fuji on the horizon
	cone(f, o + V(-320, 0, -650), 380, 270, 14, C(95, 100, 120), C(245, 245, 250))
	-- red/white tower
	local tp = o + V(-140, 0, -60)
	for lvl = 0, 9 do
		local w = 20 - lvl * 1.8
		local col = (lvl % 2 == 0) and C(230, 80, 40) or Color3.new(1, 1, 1)
		for _, cx in ipairs({ -1, 1 }) do
			for _, cz in ipairs({ -1, 1 }) do
				box(f, V(1.5, 12, 1.5), CFrame.new(tp + V(cx * w / 2, 6 + lvl * 12, cz * w / 2)), col, M.Metal)
			end
		end
		box(f, V(w + 1, 1, w + 1), CFrame.new(tp + V(0, 12 + lvl * 12, 0)), col, M.Metal)
	end
	cityGrid(z, {
		style = "tokyo",
		reserved = { R(-50, -205, 50, 75, M.Grass), R(-7, -182, 7, 75, M.Cobblestone), R(-164, -84, -116, -36) },
		noSkyline = { R(-520, -900, -120, -440) },
	})
end

---------------- FRANCE: Paris ----------------
-- The iron lattice tower, built at close to real proportions (0.85 stud per metre):
-- four curved lattice legs, the big decorative arches, three platforms at the real heights
-- (57 m, 115 m, 276 m), the lantern and antennas on top, and lifts between the levels.
local TOWER_S = 0.85
local function latticeTower(f, tp)
	local s = TOWER_S
	local iron = C(108, 92, 74) -- "tower brown"
	local ironDark = C(84, 70, 56)
	local m = Instance.new("Model")
	m.Name = "Iron Lattice Tower"
	local thinX = { CastShadow = false, CanCollide = false } -- bracing: looks solid, but you can walk past it

	local function beam(a, b, t, col, extra)
		local d = b - a
		local len = d.Magnitude
		if len < 0.05 then
			return
		end
		local up = math.abs(d.Unit.Y) > 0.99 and V(1, 0, 0) or V(0, 1, 0)
		return box(m, V(t, t, len + t * 0.6), CFrame.lookAt((a + b) / 2, b, up), col or iron, M.Metal, extra)
	end
	-- outer half-width of the tower at height y (metres), from the real profile
	local PROF = { { 0, 62.5 }, { 57, 35 }, { 115, 20.5 }, { 200, 12.5 }, { 276, 8.5 }, { 300, 5 }, { 312, 3 } }
	local function H(y)
		for i = 1, #PROF - 1 do
			local a, b = PROF[i], PROF[i + 1]
			if y <= b[1] then
				local k = (y - a[1]) / (b[1] - a[1])
				return a[2] * (b[2] / a[2]) ^ k
			end
		end
		return PROF[#PROF][2]
	end
	local MERGE = 118 -- the four legs join into one shaft just above the 2nd floor
	local function I(y) -- inner edge of each leg
		return 37.5 * math.max(0, 1 - y / MERGE) ^ 0.85
	end
	local function P(x, y, zz)
		return tp + V(x * s, y * s, zz * s)
	end

	-- LEGS: each is a square lattice column: 4 corner girders, X-bracing on every face, ties
	local NL = 17
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local prev
			for k = 0, NL do
				local y = MERGE * k / NL
				local hi, lo = H(y), I(y)
				local c = { P(sx * lo, y, sz * lo), P(sx * hi, y, sz * lo), P(sx * hi, y, sz * hi), P(sx * lo, y, sz * hi) }
				if prev then
					for j = 1, 4 do
						local j2 = j % 4 + 1
						beam(prev[j], c[j], 1.35, iron)
						beam(prev[j], c[j2], 0.42, iron, thinX)
						beam(prev[j2], c[j], 0.42, iron, thinX)
						beam(c[j], c[j2], 0.55, ironDark, thinX)
					end
				end
				prev = c
			end
			task.wait()
		end
	end
	-- SHAFT above the merge: one tapering square lattice up to the top
	do
		local ys = {}
		for k = 0, 18 do
			table.insert(ys, MERGE + (276 - MERGE) * k / 18)
		end
		table.insert(ys, 288)
		table.insert(ys, 300)
		local prev
		for _, y in ipairs(ys) do
			local h = H(y)
			local c = { P(-h, y, -h), P(h, y, -h), P(h, y, h), P(-h, y, h) }
			if prev then
				for j = 1, 4 do
					local j2 = j % 4 + 1
					beam(prev[j], c[j], y < 200 and 1.2 or 0.9, iron)
					beam(prev[j], c[j2], 0.36, iron, thinX)
					beam(prev[j2], c[j], 0.36, iron, thinX)
					beam(c[j], c[j2], 0.45, ironDark, thinX)
				end
				-- inner cross-ties so the shaft reads as solid ironwork from far away
				beam(c[1], c[3], 0.3, ironDark, thinX)
				beam(c[2], c[4], 0.3, ironDark, thinX)
			end
			prev = c
		end
	end
	task.wait()

	-- THE FOUR ARCHES between the legs under the 1st floor, with open spandrel posts
	for side = 0, 3 do
		local ang = side * math.pi / 2
		local rot = CFrame.Angles(0, ang, 0)
		local yb, apex = 9, 50
		local A = I(yb) + 2
		local zPlane = (I(30) + H(30)) / 2
		local function arcPt(t, shrink)
			local x = A * math.cos(t)
			local y = yb + (apex - shrink - yb) * math.sin(t)
			local lp = rot:VectorToWorldSpace(V(x * s, y * s, zPlane * s))
			return tp + lp
		end
		local N = 22
		local p1, p2
		for k = 0, N do
			local t = math.pi * k / N
			local a, b = arcPt(t, 0), arcPt(t, 4.5)
			if p1 then
				beam(p1, a, 1.1, iron)
				beam(p2, b, 0.9, iron)
				beam(p1, b, 0.3, ironDark, thinX)
			end
			beam(a, b, 0.4, ironDark, thinX)
			if k % 2 == 0 and k > 1 and k < N - 1 then
				local top = tp + rot:VectorToWorldSpace(V(A * math.cos(t) * s, 57 * s, zPlane * s))
				beam(a, top, 0.32, iron, thinX)
			end
			p1, p2 = a, b
		end
	end
	task.wait()

	-- PLATFORMS
	local function railing(y, half, gapFront)
		for side = 0, 3 do
			local rot = CFrame.Angles(0, side * math.pi / 2, 0)
			local cf = CFrame.new(tp + rot:VectorToWorldSpace(V(0, y + 2.1, half - 0.3))) * rot
			box(m, V(half * 2, 4.2, 0.25), cf, C(190, 210, 220), M.Glass, { Transparency = 0.75 })
			box(m, V(half * 2, 0.3, 0.5), cf * CFrame.new(0, 2.2, 0), iron, M.Metal)
			-- tall safety mesh above the rail (thin bars)
			for x = -half + 1, half - 1, 2.5 do
				box(m, V(0.12, 2.2, 0.12), cf * CFrame.new(x, 3.3, 0), ironDark, M.Metal, thinX)
			end
			box(m, V(half * 2, 0.15, 0.15), cf * CFrame.new(0, 4.4, 0), ironDark, M.Metal, thinX)
		end
	end
	-- 1st floor (57 m): deck ring, glass floor in the middle, decorated frieze band, glass pavilions
	local y1 = 57 * s
	local h1 = H(57) * s + 1.5
	local hole = I(57) * s - 2
	local ring = h1 - hole
	for side = 0, 3 do
		local rot = CFrame.Angles(0, side * math.pi / 2, 0)
		box(m, V(h1 * 2, 1.4, ring), CFrame.new(tp + rot:VectorToWorldSpace(V(0, y1 - 0.7, hole + ring / 2))) * rot, C(150, 135, 115), M.WoodPlanks)
		-- the frieze: a tall girder band with a row of small arches
		local band = CFrame.new(tp + rot:VectorToWorldSpace(V(0, y1 - 4.2, h1 + 0.2))) * rot
		box(m, V(h1 * 2 + 1, 6, 0.8), band, iron, M.Metal)
		box(m, V(h1 * 2 + 1.4, 0.6, 1.2), band * CFrame.new(0, 3.1, 0), ironDark, M.Metal)
		box(m, V(h1 * 2 + 1.4, 0.6, 1.2), band * CFrame.new(0, -3.1, 0), ironDark, M.Metal)
		for x = -h1 + 2, h1 - 2, 3.2 do
			local arch = box(m, V(0.3, 2.4, 2.4), band * CFrame.new(x, 0.2, 0.45) * CFrame.Angles(0, math.rad(90), 0), ironDark, M.Metal, thinX)
			arch.Shape = Enum.PartType.Cylinder
			box(m, V(2.4, 1.6, 0.3), band * CFrame.new(x, -1.2, 0.45), ironDark, M.Metal, thinX)
		end
	end
	box(m, V(hole * 2, 0.4, hole * 2), CFrame.new(tp + V(0, y1 - 0.2, 0)), C(200, 230, 240), M.Glass, { Transparency = 0.6, Name = "GlassFloor" })
	for _, sx in ipairs({ -1, 1 }) do
		box(m, V(5, 4.5, h1 * 1.1), CFrame.new(tp + V(sx * (h1 - 4.5), y1 + 2.25, 0)), C(150, 180, 195), M.Glass, { Transparency = 0.35, Reflectance = 0.2 })
		box(m, V(5.4, 0.4, h1 * 1.1 + 0.4), CFrame.new(tp + V(sx * (h1 - 4.5), y1 + 4.7, 0)), iron, M.Metal)
	end
	railing(y1, h1, false)
	-- 2nd floor (115 m)
	local y2 = 115 * s
	local h2 = H(115) * s + 1.5
	box(m, V(h2 * 2, 1.4, h2 * 2), CFrame.new(tp + V(0, y2 - 0.7, 0)), C(150, 135, 115), M.WoodPlanks)
	for side = 0, 3 do
		local rot = CFrame.Angles(0, side * math.pi / 2, 0)
		local band = CFrame.new(tp + rot:VectorToWorldSpace(V(0, y2 - 2.6, h2 + 0.2))) * rot
		box(m, V(h2 * 2 + 1, 3.2, 0.7), band, iron, M.Metal)
		for x = -h2 + 2, h2 - 2, 3 do
			box(m, V(1.8, 1.6, 0.3), band * CFrame.new(x, 0, 0.4), ironDark, M.Metal, thinX)
		end
	end
	railing(y2, h2, false)
	-- upper half-deck of the 2nd floor and the central lift that runs to the top
	box(m, V(h2 * 1.2, 0.8, h2 * 0.7), CFrame.new(tp + V(0, y2 + 8, -h2 * 0.5)), C(150, 135, 115), M.WoodPlanks)
	local y3 = 276 * s
	for _, x in ipairs({ -1.6, 1.6 }) do
		box(m, V(0.35, y3 - y2, 0.35), CFrame.new(tp + V(x, (y2 + y3) / 2, 0)), ironDark, M.Metal)
	end
	box(m, V(3, 3.6, 3), CFrame.new(tp + V(0, y2 + 38, 0)), C(160, 190, 200), M.Glass, { Transparency = 0.3 })
	box(m, V(3.2, 0.4, 3.2), CFrame.new(tp + V(0, y2 + 40, 0)), ironDark, M.Metal)
	-- 3rd floor (276 m): enclosed glass cabin + open top deck behind safety mesh
	local h3 = H(276) * s + 1.2
	box(m, V(h3 * 2, 1, h3 * 2), CFrame.new(tp + V(0, y3 - 0.5, 0)), C(150, 135, 115), M.WoodPlanks)
	for side = 0, 3 do
		local rot = CFrame.Angles(0, side * math.pi / 2, 0)
		local cf = CFrame.new(tp + rot:VectorToWorldSpace(V(0, y3 + 2, h3 - 0.3))) * rot
		box(m, V(h3 * 2, 4, 0.3), cf, C(170, 200, 215), M.Glass, { Transparency = 0.55, Reflectance = 0.15 })
		for x = -h3 + 1, h3 - 1, 2.4 do
			box(m, V(0.3, 4, 0.4), cf * CFrame.new(x, 0, 0), iron, M.Metal, thinX)
		end
	end
	box(m, V(h3 * 2 + 1, 0.8, h3 * 2 + 1), CFrame.new(tp + V(0, y3 + 4.4, 0)), iron, M.Metal)
	railing(y3 + 4.8, h3, false)
	-- lantern, lighthouse beacon and antennas (to about 330 m)
	local yL = y3 + 4.8
	box(m, V(4.2, 6, 4.2), CFrame.new(tp + V(0, yL + 3, 0)), iron, M.Metal)
	for side = 0, 3 do
		local rot = CFrame.Angles(0, side * math.pi / 2, 0)
		box(m, V(2.6, 3, 0.2), CFrame.new(tp + rot:VectorToWorldSpace(V(0, yL + 3, 2.15))) * rot, C(255, 220, 140), M.Glass, { Transparency = 0.3 })
	end
	box(m, V(5, 0.6, 5), CFrame.new(tp + V(0, yL + 6.3, 0)), ironDark, M.Metal)
	local beacon = box(m, V(2.4, 2, 2.4), CFrame.new(tp + V(0, yL + 7.6, 0)), C(255, 235, 180), M.Neon)
	local bl = Instance.new("PointLight")
	bl.Range = 60
	bl.Brightness = 2
	bl.Color = C(255, 230, 170)
	bl.Parent = beacon
	vcyl(m, 6, 1.6, tp + V(0, yL + 11.6, 0), C(240, 240, 240), M.Metal)
	vcyl(m, 8, 0.9, tp + V(0, yL + 18.6, 0), C(220, 40, 40), M.Metal)
	vcyl(m, 6, 0.5, tp + V(0, yL + 25.6, 0), C(240, 240, 240), M.Metal)
	ball(m, 0.9, tp + V(0, yL + 28.8, 0), C(255, 40, 40), M.Neon)
	for _, a in ipairs({ 0, 90, 180, 270 }) do
		local r = math.rad(a)
		box(m, V(0.2, 4, 0.2), CFrame.new(tp + V(math.cos(r) * 1.4, yL + 16, math.sin(r) * 1.4)), C(200, 200, 200), M.Metal)
	end
	-- warm floodlights at the foot of each leg light the ironwork from below
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local lp = box(m, V(1.6, 0.8, 1.6), CFrame.new(tp + V(sx * 32 * s, 0.6, sz * 32 * s)), C(255, 225, 160), M.Neon)
			local sl = Instance.new("SpotLight")
			sl.Face = Enum.NormalId.Top
			sl.Angle = 50
			sl.Range = 60
			sl.Brightness = 3
			sl.Color = C(255, 205, 130)
			sl.Parent = lp
		end
	end
	m.Parent = f

	-- the spots the lifts take you to (0 = ground, 1, 2 = floors, 3 = summit)
	return {
		heights = { [0] = 0, [1] = 57, [2] = 115, [3] = 276 },
		spots = {
			[0] = CFrame.lookAt(tp + V(0, 4, 20), tp + V(0, 4, 60)),
			[1] = CFrame.lookAt(tp + V(0, y1 + 4, hole + 6), tp + V(0, y1 + 4, 80)),
			[2] = CFrame.lookAt(tp + V(4, y2 + 4, 11), tp + V(4, y2 + 4, 80)),
			[3] = CFrame.lookAt(tp + V(0, yL + 4, 5), tp + V(0, yL + 4, 80)),
		},
		y = { [0] = 0, [1] = y1, [2] = y2, [3] = yL },
		H = H, I = I, s = s,
	}
end

-- lift booth with a prompt; arg = "from:to"
local function liftBooth(f, cf, text, from, to)
	local b = box(f, V(4, 6, 2.5), cf * CFrame.new(0, 3, 0), C(84, 70, 56), M.Metal)
	box(f, V(2.6, 4.6, 0.2), cf * CFrame.new(0, 2.5, -1.3), C(200, 170, 80), M.Metal) -- doors
	box(f, V(0.1, 4.6, 0.25), cf * CFrame.new(0, 2.5, -1.35), C(60, 50, 40), M.Metal)
	box(f, V(3, 0.8, 0.2), cf * CFrame.new(0, 5.4, -1.3), C(255, 210, 120), M.Neon)
	label(b, text, 4.5, C(255, 225, 150), 12, 2)
	local pp = prompt(b, text, "Tower lift", "towerLift", from .. ":" .. to)
	pp.MaxActivationDistance = 9
	return b
end

-- Parisian clipped tree (trunk + neat box-shaped crown, like the rows on the Champ de Mars)
local function clippedTree(f, p)
	vcyl(f, 7, 0.8, p + V(0, 3.5, 0), C(90, 75, 60), M.Wood)
	box(f, V(7, 6, 7), CFrame.new(p + V(0, 9.5, 0)), C(70, 110, 50), M.LeafyGrass, { CanCollide = false })
end

local function parisLamp(f, p)
	local green = C(35, 60, 45)
	vcyl(f, 1, 1.3, p + V(0, 0.5, 0), green, M.Metal)
	vcyl(f, 9, 0.4, p + V(0, 5, 0), green, M.Metal)
	local lamp = box(f, V(1.2, 1.6, 1.2), CFrame.new(p + V(0, 10.2, 0)), C(255, 235, 190), M.Neon)
	box(f, V(1.6, 0.3, 1.6), CFrame.new(p + V(0, 11.1, 0)), green, M.Metal)
	local pl = Instance.new("PointLight")
	pl.Range = 18
	pl.Brightness = 0.9
	pl.Color = C(255, 225, 170)
	pl.Parent = lamp
end

local function carousel(f, p)
	local m = Instance.new("Model")
	m.Name = "Carousel"
	local base = box(m, V(1, 18, 18), CFrame.new(p + V(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), C(170, 30, 40), SMOOTH)
	base.Shape = Enum.PartType.Cylinder
	vcyl(m, 10, 2, p + V(0, 5, 0), C(240, 220, 160), M.Metal)
	-- striped canopy
	for i = 0, 15 do
		local a = math.rad(i * 22.5)
		local col = (i % 2 == 0) and C(250, 245, 235) or C(190, 30, 45)
		box(m, V(3.6, 0.3, 9.5), CFrame.new(p + V(math.cos(a) * 4.5, 11.2, math.sin(a) * 4.5)) * CFrame.Angles(0, -a + math.rad(90), 0) * CFrame.Angles(math.rad(14), 0, 0), col, M.Fabric)
	end
	ball(m, 2, p + V(0, 13, 0), C(212, 175, 55), M.Metal)
	-- poles with horses
	for i = 0, 7 do
		local a = math.rad(i * 45)
		local hp = p + V(math.cos(a) * 6.5, 0, math.sin(a) * 6.5)
		vcyl(m, 10, 0.25, hp + V(0, 6, 0), C(212, 175, 55), M.Metal)
		local cf = CFrame.new(hp + V(0, 3.8 + (i % 2) * 0.8, 0)) * CFrame.Angles(0, -a, 0)
		local horse = pick({ C(250, 250, 245), C(240, 210, 160), C(90, 60, 40) })
		box(m, V(0.9, 1.1, 2.6), cf, horse, SMOOTH)
		box(m, V(0.6, 1.4, 0.6), cf * CFrame.new(0, 0.9, -1.3) * CFrame.Angles(math.rad(-25), 0, 0), horse, SMOOTH)
		box(m, V(0.55, 0.55, 1), cf * CFrame.new(0, 1.6, -1.8), horse, SMOOTH)
		for _, lz in ipairs({ -0.9, 0.9 }) do
			box(m, V(0.25, 1.3, 0.25), cf * CFrame.new(0, -0.9, lz) * CFrame.Angles(math.rad(lz * 20), 0, 0), horse, SMOOTH)
		end
		box(m, V(1, 0.3, 1), cf * CFrame.new(0, 0.65, 0.2), C(190, 30, 45), M.Fabric)
	end
	local pl = Instance.new("PointLight")
	pl.Range = 20
	pl.Color = C(255, 220, 150)
	pl.Parent = box(m, V(1, 0.3, 1), CFrame.new(p + V(0, 10.6, 0)), C(255, 240, 200), M.Neon)
	m.Parent = f
end

---------------- PARIS: the Seine, Notre-Dame on its island, and the Louvre ----------------
-- THE SEINE: stone quays, bridges and moored river boats; the Île de la Cité in the middle
WB.parSeine = function(z)
	local o = z.origin
	local f = folder("The Seine", z.folder)
	local nc = { CanCollide = false }
	local quay, quayTop = C(190, 180, 160), C(215, 205, 185)
	waterRect(z, -1450, -500, 1450, -400)
	waterRect(z, 260, -620, 640, -500)
	-- the island
	fillRect(z, 300, -560, 600, -460, M.Pavement, 40)
	fillRect(z, 330, -555, 600, -465, M.Grass, 2)
	-- quay walls (stone) with a low parapet on top, gaps at the bridges
	local function quayWall(x1, z1, x2, z2, gaps)
		local alongX = math.abs(x2 - x1) > math.abs(z2 - z1)
		local a, b = alongX and math.min(x1, x2) or math.min(z1, z2), alongX and math.max(x1, x2) or math.max(z1, z2)
		local fixed = alongX and z1 or x1
		local cuts = { a }
		for _, g in ipairs(gaps or {}) do
			if g > a and g < b then
				table.insert(cuts, g - 12)
				table.insert(cuts, g + 12)
			end
		end
		table.insert(cuts, b)
		for i = 1, #cuts - 1, 2 do
			local s, e = cuts[i], cuts[i + 1]
			if e - s > 1 then
				local mid = (s + e) / 2
				local pos = alongX and V(mid, 0, fixed) or V(fixed, 0, mid)
				local size = alongX and V(e - s, 1, 1.4) or V(1.4, 1, e - s)
				box(f, size, CFrame.new(o + pos + V(0, 0.5, 0)), quayTop, M.Limestone)
			end
		end
		local mid = (a + b) / 2
		local pos = alongX and V(mid, -3.5, fixed) or V(fixed, -3.5, mid)
		box(f, alongX and V(b - a, 7, 1) or V(1, 7, b - a), CFrame.new(o + pos), quay, M.Limestone)
	end
	quayWall(-1440, -399.5, 1440, -399.5, { 0, 120, 360 })
	quayWall(-1440, -500.5, 260, -500.5, { 0, 120 })
	quayWall(640, -500.5, 1440, -500.5, {})
	quayWall(260, -620.5, 640, -620.5, { 540 })
	quayWall(300, -460, 600, -460, { 360 })
	quayWall(300, -560, 600, -560, { 540 })
	quayWall(300, -560, 300, -460, {})
	quayWall(600, -560, 600, -460, {})
	quayWall(260, -620, 260, -500, {})
	quayWall(640, -620, 640, -500, {})
	-- bridges: stone road bridge by the tower, the iron footbridge, and two to the island
	local function bridge(x, z1, z2, w, kind)
		local len = math.abs(z2 - z1)
		local mid = (z1 + z2) / 2
		local deckY = 4
		local deckC = kind == "arts" and C(150, 112, 75) or C(200, 192, 175)
		box(f, V(w, 1, len - 24), CFrame.new(o + V(x, deckY - 0.5, mid)), deckC, kind == "arts" and M.WoodPlanks or M.Limestone)
		for _, e in ipairs({ { z2 < z1 and z1 or z2, 1 }, { z2 < z1 and z2 or z1, -1 } }) do
			local ez = e[1]
			-- ramp from the quay up to the deck
			wedge(f, V(w, deckY, 12), CFrame.new(o + V(x, deckY / 2, ez + ((mid > ez) and 6 or -6))) * ((mid > ez) and CFrame.Angles(0, 0, 0) or CFrame.Angles(0, math.pi, 0)), deckC, kind == "arts" and M.WoodPlanks or M.Limestone)
		end
		for _, sx in ipairs({ -1, 1 }) do
			if kind == "arts" then
				box(f, V(0.3, 1.2, len - 24), CFrame.new(o + V(x + sx * (w / 2 - 0.2), deckY + 0.6, mid)), C(40, 50, 55), M.Metal)
				for zz = math.min(z1, z2) + 20, math.max(z1, z2) - 20, 16 do
					local a = box(f, V(0.6, 12, 12), CFrame.new(o + V(x + sx * (w / 2 - 0.3), deckY - 2.5, zz)), C(40, 50, 55), M.Metal, nc)
					a.Shape = Enum.PartType.Cylinder
				end
			else
				box(f, V(1, 1.6, len - 24), CFrame.new(o + V(x + sx * (w / 2 - 0.5), deckY + 0.8, mid)), C(215, 205, 185), M.Limestone)
				for zz = math.min(z1, z2) + 24, math.max(z1, z2) - 24, 24 do
					parisLamp(f, o + V(x + sx * (w / 2 - 1.5), deckY, zz))
				end
			end
		end
		if kind ~= "arts" then
			for zz = math.min(z1, z2) + 30, math.max(z1, z2) - 30, 28 do
				box(f, V(w - 2, deckY + 6, 4), CFrame.new(o + V(x, (deckY - 6) / 2 - 0.5, zz)), C(190, 180, 160), M.Limestone)
			end
		end
	end
	bridge(0, -388, -512, 22, "stone")
	bridge(120, -388, -512, 10, "arts")
	bridge(360, -388, -472, 14, "stone")
	bridge(540, -548, -632, 14, "stone")
	local s1 = sign(f, "🌉 PONT DES ARTS", CFrame.lookAt(o + V(120, 8, -386), o + V(120, 8, -370)), V(10, 1.6, 0.3), C(30, 50, 80), C(255, 255, 255))
	s1.CanCollide = false
	box(f, V(0.4, 8, 0.4), CFrame.new(o + V(114.6, 4, -386.4)), C(40, 50, 55), M.Metal)
	-- river boats moored along the quay
	for _, bx in ipairs({ -180, -90, 230 }) do
		local bp = o + V(bx, 0, -412)
		box(f, V(40, 3, 8), CFrame.new(bp + V(0, 0.3, 0)), C(240, 240, 235), SMOOTH)
		box(f, V(38, 0.4, 8.2), CFrame.new(bp + V(0, 1.6, 0)), C(30, 60, 110), SMOOTH)
		box(f, V(30, 3.2, 6.6), CFrame.new(bp + V(-2, 3.4, 0)), C(160, 200, 220), M.Glass, { Transparency = 0.3 })
		box(f, V(31, 0.3, 7.2), CFrame.new(bp + V(-2, 5.1, 0)), C(240, 240, 235), SMOOTH)
		local s = sign(f, "BATEAU PARIS ⛴️", CFrame.lookAt(bp + V(-2, 2.6, 4.2), bp + V(-2, 2.6, 12)), V(10, 1, 0.2), C(30, 60, 110), C(255, 255, 255))
		s.CanCollide = false
	end
	-- trees and lamps along the quays
	for x = -500, 700, 40 do
		if math.abs(x) > 14 and math.abs(x - 120) > 10 and math.abs(x - 360) > 12 then
			clippedTree(f, o + V(x, 0, -392))
		end
		if x < 240 or x > 660 then
			clippedTree(f, o + V(x + 20, 0, -508))
		end
	end
	local sn = box(f, V(1, 1, 1), CFrame.new(o + V(-40, 4, -394)), C(0, 0, 0), M.Wood, { Transparency = 1, CanCollide = false })
	label(sn, "🌊 THE SEINE", 2, C(200, 230, 255), 10, 2)
	for k = 1, 3 do
		local a, b = o + V(-400 + k * 30, 0, -394), o + V(300, 0, -394)
		addPerson({ zone = z.id, path = (k % 2 == 0) and { a, b } or { b, a }, minY = o.Y - 20 })
	end
end

-- NOTRE-DAME DE PARIS on the island: twin towers, the big rose window, flying buttresses, the spire,
-- and a nave you can walk into (pillars, stained glass, candles and the altar)
WB.parNotreDame = function(z)
	local o = z.origin
	local f = folder("Notre-Dame", z.folder)
	local nc = { CanCollide = false }
	local stone, stoneD, lead = C(214, 204, 182), C(190, 180, 158), C(90, 100, 110)
	local c = o + V(462, 0, -510)
	local cf = CFrame.lookAt(c, c + V(-1, 0, 0)) -- the front faces west, over the square
	local W, D, H = 24, 70, 26
	WB.lonHall(f, cf * CFrame.new(0, 0.3, 0), W, D, H, stone, M.Limestone, 6, 11, { floor = C(200, 190, 170), roof = stoneD })
	local function P(size, x, y, zz, col, mat, extra)
		return box(f, size, cf * CFrame.new(x, y, zz), col or stone, mat or M.Limestone, extra)
	end
	-- the steep lead roof
	for _, sx in ipairs({ -1, 1 }) do
		wedge(f, V(D, 10, W / 2 + 1), cf * CFrame.new(sx * (W / 4 + 0.25), H + 6.5, 0) * CFrame.Angles(0, sx > 0 and -math.pi / 2 or math.pi / 2, 0), lead, M.Slate)
	end
	-- the WEST FRONT with its three doorways, gallery of kings, rose window and the two towers
	local fz = -D / 2 - 3
	for _, sx in ipairs({ -1, 1 }) do
		P(V(12, 30, 6), sx * 9, 15, fz)
		-- side doorways (pointed, dark)
		P(V(5, 8, 0.3), sx * 10, 4, fz - 3.05, C(70, 55, 45), M.Wood)
		wedge(f, V(0.3, 3, 2.5), cf * CFrame.new(sx * 10 - 1.25, 9.5, fz - 3.1) * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(0, 0, 0), stoneD, M.Limestone)
		-- the towers
		P(V(10, 16, 10), sx * 10, 38, fz + 1)
		for _, ox in ipairs({ -2, 2 }) do
			P(V(1.4, 10, 0.3), sx * 10 + ox, 39, fz - 4.05, C(40, 36, 34), SMOOTH)
		end
		P(V(10.8, 1, 10.8), sx * 10, 46.5, fz + 1, stoneD)
		for _, q in ipairs({ { -4.6, -4.6 }, { 4.6, -4.6 }, { -4.6, 4.6 }, { 4.6, 4.6 } }) do
			P(V(1, 2, 1), sx * 10 + q[1], 48, fz + 1 + q[2], stoneD)
		end
	end
	P(V(6, 19, 6), 0, 20.5, fz) -- above the central door
	for _, sx in ipairs({ -1, 1 }) do
		wedge(f, V(1.2, 4, 3.2), cf * CFrame.new(sx * 1.6, 13, fz - 3.2) * CFrame.Angles(0, sx > 0 and -math.pi / 2 or math.pi / 2, 0) * CFrame.Angles(0, 0, math.pi), stoneD, M.Limestone)
	end
	-- gallery of kings: a row of statues in niches
	P(V(30, 3.4, 0.4), 0, 14, fz - 3.1, stoneD)
	for x = -13.5, 13.5, 1.8 do
		P(V(0.8, 2.4, 0.6), x, 14, fz - 3.4, C(230, 222, 205))
	end
	-- the rose window
	local rose = box(f, V(0.4, 10, 10), cf * CFrame.new(0, 22, fz - 3.15) * CFrame.Angles(0, math.pi / 2, 0), C(70, 90, 200), M.Neon)
	rose.Shape = Enum.PartType.Cylinder
	local rring = box(f, V(0.5, 11, 11), cf * CFrame.new(0, 22, fz - 3.05) * CFrame.Angles(0, math.pi / 2, 0), stoneD, M.Limestone)
	rring.Shape = Enum.PartType.Cylinder
	for k = 0, 5 do
		P(V(0.3, 10, 0.3), 0, 22, fz - 3.4, C(60, 50, 45), M.Metal, nc).CFrame = cf * CFrame.new(0, 22, fz - 3.4) * CFrame.Angles(0, 0, k * math.pi / 6)
	end
	P(V(30, 1.2, 1.4), 0, 29.5, fz - 2.6, stoneD) -- the open gallery between the towers
	for x = -5, 5, 1.6 do
		P(V(0.5, 3, 0.5), x, 31.5, fz - 2.6, stoneD)
	end
	-- the transept ends (with rose windows) and the rounded east end
	for _, sx in ipairs({ -1, 1 }) do
		P(V(10, H, 14), sx * (W / 2 + 5), H / 2, 6)
		wedge(f, V(14, 8, 5), cf * CFrame.new(sx * (W / 2 + 7.5), H + 4, 6) * CFrame.Angles(0, sx > 0 and math.pi / 2 or -math.pi / 2, 0), lead, M.Slate)
		local tr = box(f, V(0.4, 8, 8), cf * CFrame.new(sx * (W / 2 + 10.25), 17, 6), C(180, 60, 120), M.Neon)
		tr.Shape = Enum.PartType.Cylinder
	end
	P(V(W, H, 12.5), 0, H / 2, D / 2 + 6.25)
	local apse = box(f, V(H, W, W), cf * CFrame.new(0, H / 2, D / 2 + 12.5) * CFrame.Angles(0, 0, math.pi / 2), stone, M.Limestone)
	apse.Shape = Enum.PartType.Cylinder
	local dome = ball(f, W, (cf * CFrame.new(0, H, D / 2 + 12.5)).Position, lead, M.Slate)
	dome.Size = V(W, W, W)
	-- the flying buttresses and pinnacles along both sides
	for _, sx in ipairs({ -1, 1 }) do
		for zz = -D / 2 + 6, D / 2 - 4, 9 do
			if math.abs(zz - 6) > 9 then
				local px = sx * (W / 2 + 9)
				P(V(2.4, 18, 2.4), px, 9, zz, stoneD)
				P(V(1.2, 4, 1.2), px, 20, zz, stoneD)
				local a = (cf * CFrame.new(px, 17, zz)).Position
				local b = (cf * CFrame.new(sx * (W / 2 + 0.5), 23, zz)).Position
				box(f, V(1, 1.4, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), stoneD, M.Limestone)
			end
		end
	end
	-- the slender spire over the crossing
	for k = 0, 7 do
		local w = 3.6 - k * 0.42
		P(V(w, 4, w), 0, H + 12 + k * 4, 6, lead, M.Slate)
	end
	P(V(0.3, 4, 0.3), 0, H + 46, 6, C(212, 175, 55), M.Metal)
	P(V(1.6, 0.3, 0.3), 0, H + 47, 6, C(212, 175, 55), M.Metal)
	-- INSIDE: rows of pillars, stained glass, chairs, candles and the altar
	for _, sx in ipairs({ -1, 1 }) do
		for zz = -D / 2 + 8, D / 2 - 8, 8 do
			vcyl(f, H - 1, 1.6, (cf * CFrame.new(sx * 6.5, H / 2, zz)).Position, C(225, 216, 196), M.Limestone)
		end
		for zz = -D / 2 + 6, D / 2 - 6, 8 do
			local col = ({ C(40, 70, 200), C(200, 40, 50), C(220, 170, 40), C(60, 160, 90) })[(math.floor(zz) // 8) % 4 + 1]
			P(V(0.2, 9, 2.4), sx * (W / 2 - 1.6), 15, zz, col, M.Neon, nc)
			P(V(0.2, 9, 2.4), sx * (W / 2 + 0.1), 15, zz, col, M.Neon, nc)
		end
	end
	local inner = box(f, V(0.4, 9, 9), cf * CFrame.new(0, 22, -D / 2 + 1.6) * CFrame.Angles(0, math.pi / 2, 0), C(90, 110, 220), M.Neon, nc)
	inner.Shape = Enum.PartType.Cylinder
	for zz = -D / 2 + 10, D / 2 - 18, 3.2 do
		for _, sx in ipairs({ -1, 1 }) do
			P(V(4.6, 0.4, 1.2), sx * 3.2, 1.6, zz, C(110, 75, 45), M.Wood)
			P(V(4.6, 1.6, 0.2), sx * 3.2, 2.3, zz + 0.6, C(100, 65, 40), M.Wood)
		end
	end
	P(V(8, 1.2, 4), 0, 1.2, D / 2 - 10, C(200, 190, 170), M.Marble) -- altar step
	P(V(5, 2.4, 2), 0, 3, D / 2 - 10, C(240, 236, 228), M.Marble)
	P(V(0.4, 4, 0.4), 0, 6.4, D / 2 - 10, C(212, 175, 55), M.Metal)
	P(V(2, 0.4, 0.4), 0, 7.4, D / 2 - 10, C(212, 175, 55), M.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		for k = 0, 2 do
			local cp = (cf * CFrame.new(sx * 4, 0.6, D / 2 - 16 + k * 2)).Position
			vcyl(f, 3, 0.25, cp + V(0, 1.5, 0), C(212, 175, 55), M.Metal, nc)
			local fl = ball(f, 0.35, cp + V(0, 3.3, 0), C(255, 200, 90), M.Neon, nc)
			if k == 1 then
				local l = Instance.new("PointLight")
				l.Range, l.Brightness, l.Color = 14, 1, C(255, 190, 110)
				l.Parent = fl
			end
		end
	end
	-- the organ pipes above the entrance
	for x = -8, 8, 1.2 do
		P(V(0.7, 6 + (8 - math.abs(x)) * 0.5, 0.7), x, 17 + (8 - math.abs(x)) * 0.25, -D / 2 + 2.4, C(200, 190, 160), M.Metal, nc)
	end
	-- the square in front: Point Zéro, trees and visitors
	box(f, V(60, 0.3, 90), CFrame.new(o + V(356, LIFT + 0.15, -510)), C(200, 190, 165), M.Pavement, nc)
	local pz = vcyl(f, 0.1, 3, o + V(370, LIFT + 0.35, -510), C(180, 140, 70), M.Metal, nc)
	label(pz, "⭐ POINT ZÉRO · all roads in France are measured from here", 2, C(255, 230, 160), 16, 2)
	for zz = -550, -470, 20 do
		clippedTree(f, o + V(332, 0, zz))
	end
	local ns = sign(f, "⛪ NOTRE-DAME DE PARIS", CFrame.lookAt(o + V(386, 5, -474), o + V(360, 5, -474)), V(18, 2.4, 0.4), C(40, 50, 80), C(255, 235, 190))
	ns.CanCollide = false
	box(f, V(0.5, 5, 0.5), CFrame.new(o + V(386.3, 2.5, -483)), C(40, 40, 45), M.Metal)
	box(f, V(0.5, 5, 0.5), CFrame.new(o + V(386.3, 2.5, -465)), C(40, 40, 45), M.Metal)
	for k = 1, 4 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(360 + k * 3, 0.4, -520 + k * 5), o + V(420, 30, -510)), wave = k == 2 })
	end
	addPerson({ zone = z.id, path = { o + V(410, 0.6, -510), o + V(490, 0.6, -510) } })
	addPerson({ zone = z.id, path = { o + V(340, 0, -470), o + V(340, 0, -550), o + V(380, 0, -550), o + V(380, 0, -470) }, minY = o.Y - 20 })
end

-- THE LOUVRE: the old royal palace wings round the courtyard, the glass pyramid, and the museum underneath
-- (the Mona Lisa, the Winged Victory, the Venus de Milo, the Great Sphinx and the big paintings)
WB.parLouvre = function(z)
	local o = z.origin
	local f = folder("The Louvre", z.folder)
	local nc = { CanCollide = false }
	local stone, roof = C(222, 212, 188), C(80, 90, 105)
	-- the courtyard
	box(f, V(140, 0.3, 120), CFrame.new(o + V(60, LIFT + 0.15, -680)), C(205, 195, 170), M.Pavement, nc)
	box(f, V(6, 0.3, 120), CFrame.new(o + V(60, LIFT + 0.15, -560)), C(200, 190, 165), M.Pavement, nc)
	-- the wings: { centre x, centre z, size x, size z, windows face }
	local wings = { { 60, -745, 200, 30, V(0, 0, 1) }, { -25, -675, 30, 110, V(1, 0, 0) }, { 145, -675, 30, 110, V(-1, 0, 0) } }
	for _, w in ipairs(wings) do
		local cx, cz, sx, sz, fc = w[1], w[2], w[3], w[4], w[5]
		local wc = o + V(cx, 0, cz)
		box(f, V(sx, 22, sz), CFrame.new(wc + V(0, 11, 0)), stone, M.Limestone)
		box(f, V(sx + 1, 1.4, sz + 1), CFrame.new(wc + V(0, 22.2, 0)), C(235, 228, 210), M.Limestone)
		-- mansard roof
		local long = sx > sz and sx or sz
		local short = sx > sz and sz or sx
		for _, sd in ipairs({ -1, 1 }) do
			local rot = sx > sz and CFrame.Angles(0, sd > 0 and math.pi or 0, 0) or CFrame.Angles(0, sd > 0 and -math.pi / 2 or math.pi / 2, 0)
			local off = sx > sz and V(0, 26.9, sd * short / 4) or V(sd * short / 4, 26.9, 0)
			wedge(f, V(long, 8, short / 2), CFrame.new(wc + off) * rot, roof, M.Slate)
		end
		-- tall windows and pilasters on the courtyard side (two floors)
		local inner = wc + fc * (short / 2 + 0.15)
		local along = sx > sz and V(1, 0, 0) or V(0, 0, 1)
		for t = -long / 2 + 5, long / 2 - 5, 6 do
			local p = inner + along * t
			for _, y in ipairs({ 7, 16 }) do
				box(f, V(sx > sz and 2.6 or 0.3, 5.5, sx > sz and 0.3 or 2.6), CFrame.new(p + V(0, y, 0)), C(55, 65, 75), M.Glass, nc)
				box(f, V(sx > sz and 3.4 or 0.5, 0.5, sx > sz and 0.5 or 3.4), CFrame.new(p + V(0, y + 3.2, 0) + fc * 0.1), C(240, 234, 220), M.Limestone, nc)
			end
			box(f, V(sx > sz and 0.8 or 0.6, 20, sx > sz and 0.6 or 0.8), CFrame.new(p + along * 3 + V(0, 11, 0) + fc * 0.15), C(235, 228, 210), M.Limestone, nc)
		end
	end
	-- the corner and centre pavilions (taller, with square domed roofs)
	for _, pv in ipairs({ { -25, -745 }, { 145, -745 }, { 60, -745 }, { -25, -628 }, { 145, -628 } }) do
		local pp = o + V(pv[1], 0, pv[2])
		local big = pv[1] == 60
		local s = big and 36 or 32
		box(f, V(s, 28, s), CFrame.new(pp + V(0, 14, 0)), stone, M.Limestone)
		box(f, V(s + 1, 1.4, s + 1), CFrame.new(pp + V(0, 28.4, 0)), C(235, 228, 210), M.Limestone)
		for k = 0, 3 do
			local w2 = s - 4 - k * (big and 6 or 6)
			box(f, V(w2, 4, w2), CFrame.new(pp + V(0, 31 + k * 4, 0)), roof, M.Slate)
		end
		if big then
			box(f, V(8, 6, 1), CFrame.new(pp + V(0, 22, s / 2 + 0.2)), C(240, 234, 220), M.Limestone)
			vcyl(f, 0.3, 4.4, pp + V(0, 22, s / 2 + 0.9), C(212, 175, 55), M.Metal).CFrame = CFrame.new(pp + V(0, 22, s / 2 + 0.9)) * CFrame.Angles(0, math.pi / 2, 0)
			for _, sx in ipairs({ -1, 1 }) do
				for _, y in ipairs({ 6, 15 }) do
					box(f, V(1.6, 9, 1.6), CFrame.new(pp + V(sx * 9, y + 1, s / 2 + 0.6)), C(240, 234, 220), M.Limestone)
				end
			end
		end
	end
	-- THE GLASS PYRAMID, three little pyramids and the fountain pools
	local pc = o + V(60, 0, -680)
	local function pyramid(c0, b, h, th)
		local a = c0 + V(0, h, 0)
		local q = { c0 + V(-b / 2, 0, -b / 2), c0 + V(b / 2, 0, -b / 2), c0 + V(b / 2, 0, b / 2), c0 + V(-b / 2, 0, b / 2) }
		for i = 1, 4 do
			local p1, p2 = q[i], q[i % 4 + 1]
			pcall(tri, f, p1, p2, a, th, C(190, 220, 235), M.Glass, { Transparency = 0.45, Reflectance = 0.2 })
			box(f, V(0.4, 0.4, (a - p1).Magnitude), CFrame.lookAt((a + p1) / 2, a), C(60, 65, 70), M.Metal, nc)
			box(f, V(0.4, 0.4, (p2 - p1).Magnitude), CFrame.lookAt((p1 + p2) / 2, p2), C(60, 65, 70), M.Metal, nc)
			for k = 1, 3 do
				local t = k / 4
				local u, v = p1:Lerp(a, t), p2:Lerp(a, t)
				box(f, V(0.2, 0.2, (v - u).Magnitude), CFrame.lookAt((u + v) / 2, v), C(70, 75, 80), M.Metal, nc)
			end
		end
	end
	pyramid(pc, 30, 19, 0.3)
	for _, d in ipairs({ V(-30, 0, 0), V(30, 0, 0), V(0, 0, -30) }) do
		pyramid(pc + d, 8, 5, 0.2)
	end
	for _, d in ipairs({ V(-30, 0, 26), V(30, 0, 26), V(-40, 0, -28), V(40, 0, -28) }) do
		box(f, V(22, 0.8, 12), CFrame.new(pc + d + V(0, 0.4, 0)), C(200, 195, 185), M.Granite)
		box(f, V(21, 0.3, 11), CFrame.new(pc + d + V(0, 0.75, 0)), C(40, 70, 90), M.Glass, { Transparency = 0.1, Reflectance = 0.4, CanCollide = false })
		for k = -1, 1 do
			vcyl(f, 3, 0.4, pc + d + V(k * 6, 2.2, 0), C(220, 240, 255), M.ForceField, nc)
		end
	end
	local door = box(f, V(5, 6, 0.4), CFrame.new(pc + V(0, 3, 13.2)), C(40, 50, 60), M.Glass)
	prompt(door, "Enter the museum 🖼️", "The Louvre", "towerLift", "louvre:0:1")
	label(door, "🖼️ THE LOUVRE · go down into the museum", 6, C(255, 235, 190), 14, 2.2)
	local ls, lt = sign(f, "MUSÉE DU LOUVRE", CFrame.lookAt(o + V(60, 4, -556), o + V(60, 4, -540)), V(16, 2.2, 0.4), C(20, 20, 26), C(240, 220, 160))
	ls.CanCollide = false
	box(f, V(0.5, 4, 0.5), CFrame.new(o + V(52.5, 2, -556.4)), C(40, 40, 45), M.Metal)
	box(f, V(0.5, 4, 0.5), CFrame.new(o + V(67.5, 2, -556.4)), C(40, 40, 45), M.Metal)
	for k = 1, 5 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(pc + V(-12 + k * 4, 0.4, 24), pc + V(0, 10, 0)), wave = k == 3 })
	end
	addPerson({ zone = z.id, path = { pc + V(-45, 0, 40), pc + V(45, 0, 40), pc + V(45, 0, -45), pc + V(-45, 0, -45) }, minY = o.Y - 20 })

	-- UNDERNEATH: the museum hall and its galleries
	local B = o + V(60, -60, -680)
	local HW, HD, HH = 120, 90, 18
	box(f, V(HW, 1, HD), CFrame.new(B + V(0, -0.5, 0)), C(220, 212, 195), M.Limestone)
	box(f, V(HW, 1, HD), CFrame.new(B + V(0, HH + 0.5, 0)), C(235, 230, 220), M.Limestone)
	for _, e in ipairs({ { V(HW, HH, 1), V(0, HH / 2, -HD / 2) }, { V(HW, HH, 1), V(0, HH / 2, HD / 2) }, { V(1, HH, HD), V(-HW / 2, HH / 2, 0) }, { V(1, HH, HD), V(HW / 2, HH / 2, 0) } }) do
		box(f, e[1], CFrame.new(B + e[2]), C(232, 224, 205), M.Limestone)
	end
	for _, x in ipairs({ -40, 0, 40 }) do
		for _, zz in ipairs({ -25, 25 }) do
			local lp = box(f, V(10, 0.3, 4), CFrame.new(B + V(x, HH - 0.3, zz)), C(255, 246, 228), M.Neon, nc)
			local l = Instance.new("PointLight")
			l.Range, l.Brightness, l.Color = 40, 1, C(255, 244, 225)
			l.Parent = lp
		end
	end
	-- the upside-down glass pyramid hanging from the ceiling, with a little stone pyramid under its tip
	local ip = B + V(0, HH, 0)
	local q = { ip + V(-8, 0, -8), ip + V(8, 0, -8), ip + V(8, 0, 8), ip + V(-8, 0, 8) }
	for i = 1, 4 do
		pcall(tri, f, q[i], q[i % 4 + 1], ip + V(0, -9, 0), 0.2, C(200, 225, 240), M.Glass, { Transparency = 0.4, CanCollide = false })
	end
	pyramid(B, 2.4, 1.6, 0.2)
	-- the MONA LISA behind glass, with a rope and a crowd
	local ml = CFrame.lookAt(B + V(0, 7, -HD / 2 + 0.8), B + V(0, 7, 0))
	box(f, V(24, 14, 0.4), ml * CFrame.new(0, 0, 0.2), C(150, 40, 40), M.Fabric)
	WB.lonPainting(f, ml * CFrame.new(0, 0, -0.1), 3.4, 5, { C(40, 50, 40), C(90, 70, 45), C(200, 160, 110), C(60, 70, 55) }, "MONA LISA · Leonardo da Vinci, about 1503")
	box(f, V(5.4, 7, 0.2), ml * CFrame.new(0, 0, -0.9), C(220, 235, 245), M.Glass, { Transparency = 0.7, CanCollide = false })
	for x = -6, 6, 3 do
		vcyl(f, 3, 0.3, B + V(x, 1.5, -HD / 2 + 8), C(212, 175, 55), M.Metal)
	end
	box(f, V(12, 0.3, 0.3), CFrame.new(B + V(0, 2.6, -HD / 2 + 8)), C(150, 20, 30), M.Fabric, nc)
	for k = 1, 6 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(B + V(-9 + k * 2.8, 0.2, -HD / 2 + 12 + (k % 2) * 2), B + V(0, 4, -HD / 2)) })
	end
	-- the WINGED VICTORY on her stone ship at the top of a staircase
	local wv = B + V(-42, 0, 0)
	for s = 0, 3 do
		box(f, V(14, 1, 16 - s * 3), CFrame.new(wv + V(0, 0.5 + s, 6 - s * 1.5 + 1.5)), C(210, 200, 185), M.Limestone)
	end
	box(f, V(6, 7, 8), CFrame.new(wv + V(0, 3.5, -4)), C(190, 185, 175), M.Marble)
	local marble = C(240, 238, 232)
	box(f, V(2.6, 3, 2.2), CFrame.new(wv + V(0, 8.5, -4)), marble, M.Marble)
	box(f, V(2, 5, 1.6), CFrame.new(wv + V(0, 11.5, -4)), marble, M.Marble)
	for _, sx in ipairs({ -1, 1 }) do
		wedge(f, V(0.5, 5, 4), CFrame.new(wv + V(sx * 1.4, 13, -5.8)) * CFrame.Angles(0, 0, sx * 0.25), marble, M.Marble)
	end
	sign(f, "WINGED VICTORY OF SAMOTHRACE · about 190 BC", CFrame.lookAt(wv + V(0, 1.6, 16), wv + V(0, 1.6, 30)), V(10, 1, 0.1), C(30, 30, 34), C(240, 230, 200)).CanCollide = false
	-- the VENUS DE MILO
	local vm = B + V(40, 0, -14)
	box(f, V(3, 3, 3), CFrame.new(vm + V(0, 1.5, 0)), C(120, 115, 110), M.Marble)
	box(f, V(1.6, 3, 1.2), CFrame.new(vm + V(0, 4.5, 0)), marble, M.Marble) -- drapery
	box(f, V(1.5, 2.4, 1), CFrame.new(vm + V(0, 7.2, 0)), marble, M.Marble)
	ball(f, 1, vm + V(0, 9, 0), marble, M.Marble)
	sign(f, "VENUS DE MILO · about 150 BC", CFrame.lookAt(vm + V(0, 1.2, 1.6), vm + V(0, 1.2, 10)), V(3, 0.8, 0.1), C(30, 30, 34), C(240, 230, 200)).CanCollide = false
	-- the GREAT SPHINX OF TANIS (pink granite)
	local gs = B + V(40, 0, 20)
	local pink = C(190, 120, 110)
	box(f, V(4, 1, 12), CFrame.new(gs + V(0, 0.5, 0)), C(120, 115, 110), M.Granite)
	box(f, V(3.4, 3, 9), CFrame.new(gs + V(0, 2.5, 1)), pink, M.Granite)
	box(f, V(2.4, 2.6, 2.2), CFrame.new(gs + V(0, 4.5, -3.6)), pink, M.Granite)
	box(f, V(3.2, 2.4, 1), CFrame.new(gs + V(0, 4.6, -3.2)), C(170, 105, 95), M.Granite)
	sign(f, "THE GREAT SPHINX OF TANIS · from ancient Egypt", CFrame.lookAt(gs + V(-2.2, 1.6, 0), gs + V(-10, 1.6, 0)), V(6, 0.8, 0.1), C(30, 30, 34), C(240, 230, 200)).CanCollide = false
	-- the GRAND GALLERY of big paintings along the east wall
	local paintings = {
		{ "Liberty Leading the People · Delacroix, 1830", { C(60, 50, 40), C(150, 120, 90), C(40, 60, 140), C(200, 40, 40), C(220, 200, 170) } },
		{ "The Raft of the Medusa · Géricault, 1819", { C(40, 40, 35), C(110, 90, 60), C(170, 140, 90), C(80, 90, 90) } },
		{ "The Coronation of Napoleon · David, 1807", { C(60, 40, 30), C(150, 30, 40), C(212, 175, 55), C(230, 220, 200) } },
	}
	for i, pt in ipairs(paintings) do
		WB.lonPainting(f, CFrame.lookAt(B + V(HW / 2 - 0.8, 8, -30 + i * 18), B + V(0, 8, -30 + i * 18)), 12, 8, pt[2], pt[1])
	end
	local ups = box(f, V(6, 8, 0.4), CFrame.new(B + V(0, 4, HD / 2 - 0.8)), C(40, 50, 60), M.Glass)
	prompt(ups, "Back up to the Pyramid 🛗", "The Louvre", "towerLift", "louvre:1:0")
	WB.lifts.louvre = {
		zone = z.id, heights = { [0] = 0, [1] = -12 }, icon = "🖼️",
		names = { [0] = "the Glass Pyramid", [1] = "the LOUVRE MUSEUM" },
		spots = {
			[0] = CFrame.lookAt(pc + V(0, 3, 20), pc + V(0, 3, 60)),
			[1] = CFrame.lookAt(B + V(0, 3, HD / 2 - 6), B + V(0, 3, 0)),
		},
		msg = { [1] = "🖼️ Welcome to the Louvre! Find the Mona Lisa, the Winged Victory and the Venus de Milo" },
		xp = "The Louvre", post = "I saw the Mona Lisa at the Louvre in Paris 🖼️✨",
	}
end

local function buildFrance(z)
	baseZone(z, M.Grass)
	local o = z.origin
	local f = z.folder
	local tp = o + V(0, 0, -228)
	local gravel = C(206, 192, 160)

	-- esplanade under the tower: light gravel, the four stone piers the legs stand on
	box(f, V(124, 0.4, 124), CFrame.new(tp + V(0, 0.05 + LIFT, 0)), gravel, M.Pavement, { CanCollide = false })
	local T = latticeTower(f, tp)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local c = (T.I(0) + T.H(0)) / 2 * T.s
			local w = (T.H(0) - T.I(0)) * T.s + 4
			box(f, V(w, 2.4, w), CFrame.new(tp + V(sx * c, 1.2, sz * c)), C(200, 192, 175), M.Limestone)
			box(f, V(w + 1, 0.6, w + 1), CFrame.new(tp + V(sx * c, 2.5, sz * c)), C(215, 208, 192), M.Limestone)
		end
	end
	-- glass security wall round the esplanade, with entrances facing the park and the river side
	for side = 0, 3 do
		local rot = CFrame.Angles(0, side * math.pi / 2, 0)
		local gap = (side == 0 or side == 2) and 10 or 0
		local half = 62
		for _, sg in ipairs(gap > 0 and { -1, 1 } or { 0 }) do
			local len = gap > 0 and (half - gap) or half * 2
			local cx = gap > 0 and sg * (gap + len / 2) or 0
			local cf = CFrame.new(tp + rot:VectorToWorldSpace(V(cx, 0, half))) * rot
			box(f, V(len, 0.8, 1), cf * CFrame.new(0, 0.4, 0), C(190, 185, 175), M.Concrete)
			box(f, V(len, 5.5, 0.3), cf * CFrame.new(0, 3.5, 0), C(200, 225, 235), M.Glass, { Transparency = 0.65 })
		end
		if gap > 0 then
			-- security / ticket pavilions at the entrances
			for _, sg in ipairs({ -1, 1 }) do
				local pc = CFrame.new(tp + rot:VectorToWorldSpace(V(sg * 16, 0, half + 6))) * rot
				box(f, V(10, 4.5, 6), pc * CFrame.new(0, 2.25, 0), C(170, 200, 210), M.Glass, { Transparency = 0.3 })
				box(f, V(11, 0.5, 7), pc * CFrame.new(0, 4.75, 0), C(84, 70, 56), M.Metal)
			end
			sign(f, "🗼 ENTRANCE • LIFTS TO THE TOP", CFrame.new(tp + rot:VectorToWorldSpace(V(0, 6.5, half + 1))) * rot * CFrame.Angles(0, math.rad(180), 0), V(18, 2, 0.3), C(30, 40, 60), C(255, 230, 160))
		end
	end
	-- LIFTS between the floors
	WB.eiffel = T
	local sp = T.spots
	liftBooth(f, CFrame.lookAt(tp + V(-22, 0.4, 24), tp + V(-22, 0.4, 40)), "🛗 Lift to 1st floor (57 m)", 0, 1)
	liftBooth(f, CFrame.lookAt(tp + V(22, 0.4, 24), tp + V(22, 0.4, 40)), "🛗 Lift to 2nd floor (115 m)", 0, 2)
	liftBooth(f, CFrame.lookAt(tp + V(-11, T.y[1], 24), tp + V(-11, T.y[1], 40)), "🛗 Down to the ground", 1, 0)
	liftBooth(f, CFrame.lookAt(tp + V(11, T.y[1], 24), tp + V(11, T.y[1], 40)), "🛗 Up to 2nd floor", 1, 2)
	liftBooth(f, CFrame.lookAt(tp + V(5, T.y[2], -8), tp + V(5, T.y[2], 10)), "🛗 Lift to the TOP (276 m)", 2, 3)
	liftBooth(f, CFrame.lookAt(tp + V(-10, T.y[2], 4), tp + V(-10, T.y[2], 20)), "🛗 Down to the ground", 2, 0)
	liftBooth(f, CFrame.lookAt(tp + V(-4.5, T.y[3], -4.5), tp + V(-4.5, T.y[3], 10)), "🛗 Down to 2nd floor", 3, 2)
	-- tourists up on the floors and under the tower
	addPerson({ zone = z.id, cf = CFrame.lookAt(tp + V(8, T.y[1] + 0.2, T.H(57) * T.s - 2), tp + V(8, T.y[1], 200)) })
	addPerson({ zone = z.id, cf = CFrame.lookAt(tp + V(-12, T.y[1] + 0.2, T.H(57) * T.s - 2), tp + V(-12, T.y[1], 200)), wave = true })
	addPerson({ zone = z.id, cf = CFrame.lookAt(tp + V(-6, T.y[2] + 0.2, T.H(115) * T.s - 1.5), tp + V(-6, T.y[2], 200)) })
	addPerson({ zone = z.id, cf = CFrame.lookAt(tp + V(3, T.y[3] + 0.2, 5.5), tp + V(3, T.y[3], 200)) })
	for k = 1, 6 do
		local a = math.rad(k * 60)
		local p = tp + V(math.cos(a) * 14, 0.4, math.sin(a) * 14)
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, tp + V(0, 120, 0)) })
	end

	-- CHAMP DE MARS: long lawns with gravel walks, clipped tree rows, benches and lamps
	local parkZ1, parkZ2 = -165, -40
	local mid = (parkZ1 + parkZ2) / 2
	local len = parkZ2 - parkZ1
	box(f, V(16, 0.4, len), CFrame.new(o + V(0, 0.05 + LIFT, mid)), gravel, M.Pavement, { CanCollide = false })
	for _, sx in ipairs({ -1, 1 }) do
		-- lawn with a low clipped hedge border
		box(f, V(54, 0.5, len - 8), CFrame.new(o + V(sx * 37, 0.1 + LIFT, mid)), C(95, 150, 60), M.Grass, { CanCollide = false })
		for _, ex in ipairs({ 10.5, 63.5 }) do
			box(f, V(1, 1, len - 8), CFrame.new(o + V(sx * ex, 0.6, mid)), C(60, 100, 45), M.LeafyGrass)
		end
		box(f, V(16, 0.4, len), CFrame.new(o + V(sx * 75, 0.05 + LIFT, mid)), gravel, M.Pavement, { CanCollide = false })
		for zz = parkZ1 + 6, parkZ2 - 4, 12 do
			clippedTree(f, o + V(sx * 69, 0, zz))
			clippedTree(f, o + V(sx * 83, 0, zz + 6))
		end
		for zz = parkZ1 + 12, parkZ2 - 8, 24 do
			local bp = o + V(sx * 9.5, 0, zz)
			box(f, V(1.6, 0.4, 5), CFrame.new(bp + V(0, 1.4, 0)), C(35, 60, 45), M.Metal)
			box(f, V(0.3, 1.6, 5), CFrame.new(bp + V(sx * 0.8, 2.3, 0)), C(35, 60, 45), M.Metal)
			parisLamp(f, o + V(sx * 9.5, 0, zz + 12))
		end
	end
	-- picnics and tourists on the lawns, walkers on the paths
	for k = 1, 8 do
		local sx = k % 2 == 0 and 1 or -1
		local p = o + V(sx * rng:NextNumber(18, 56), 0.4, rng:NextNumber(parkZ1 + 10, parkZ2 - 10))
		box(f, V(5, 0.1, 4), CFrame.new(p + V(0, 0.15, 0)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), pick({ C(200, 50, 50), C(60, 120, 200), C(240, 200, 60) }), M.Fabric, { CanCollide = false })
		addPerson({ zone = z.id, cf = CFrame.lookAt(p + V(2, 0, 2), tp + V(0, 100, 0)), wave = k == 3 })
	end
	addPerson({ zone = z.id, path = { o + V(-3, 0, parkZ2), o + V(-3, 0, parkZ1 - 10), o + V(-3, 0, parkZ2) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, path = { o + V(3, 0, parkZ1 - 5), o + V(3, 0, parkZ2 + 5), o + V(3, 0, parkZ1 - 5) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, path = { o + V(75, 0, parkZ2), o + V(75, 0, parkZ1), o + V(75, 0, parkZ2) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, path = { o + V(-75, 0, parkZ1), o + V(-75, 0, parkZ2), o + V(-75, 0, parkZ1) }, minY = o.Y - 20 })
	-- souvenir sellers with mini towers on a blanket
	for k, p in ipairs({ V(-14, 0, -150), V(14, 0, -120), V(-14, 0, -80) }) do
		local bp = o + p
		box(f, V(4, 0.1, 3), CFrame.new(bp + V(0, 0.15, 0)), C(240, 240, 235), M.Fabric, { CanCollide = false })
		for i = -1, 1 do
			for j = 0, 1 do
				local mp = bp + V(i * 1.1, 0.2, j * 1 - 0.5)
				wedge(f, V(0.5, 1.2, 0.25), CFrame.new(mp + V(0, 0.6, 0.12)), pick({ C(212, 175, 55), C(150, 150, 155), C(110, 92, 74) }), M.Metal)
			end
		end
		addPerson({ zone = z.id, cf = CFrame.lookAt(bp + V(0, 0.4, (p.X < 0 and -2.5) or 2.5), bp) })
	end
	carousel(f, o + V(-42, 0, -150))
	snackStand(f, o + V(42, 0, -152), o + V(42, 0, -130), "france")

	-- triumphal arch
	local ap = o + V(160, 0, -40)
	local lime = C(225, 215, 190)
	box(f, V(12, 40, 16), CFrame.new(ap + V(-14, 20, 0)), lime, M.Limestone)
	box(f, V(12, 40, 16), CFrame.new(ap + V(14, 20, 0)), lime, M.Limestone)
	box(f, V(40, 12, 16), CFrame.new(ap + V(0, 46, 0)), lime, M.Limestone)
	-- café terrace
	for i = 1, 6 do
		local p = o + V(-128 + (i % 3) * 14, 0, -20 - math.floor(i / 3) * 30)
		vcyl(f, 3, 4, p + V(0, 1.5, 0), C(240, 240, 240), M.Metal)
		vcyl(f, 8, 0.4, p + V(0, 4, 0), C(60, 60, 60), M.Metal)
		vcyl(f, 0.6, 9, p + V(0, 8, 0), i % 2 == 0 and C(150, 30, 40) or C(30, 50, 110), M.Fabric)
	end
	cityGrid(z, {
		style = "paris",
		reserved = { R(-92, -300, 92, -30, M.Grass), R(128, -64, 192, -16), R(-134, -94, -96, -6) },
		noSkyline = { R(-1450, -660, 1450, -380) },
	})
	for _, nb in ipairs({ "parSeine", "parNotreDame", "parLouvre" }) do
		local okP, errP = pcall(WB[nb], z)
		if not okP then
			warn("[WorldBuilder] " .. nb .. " failed: " .. tostring(errP))
		end
	end
end

---------------- DUBAI ----------------
-- Burj-style supertall: Y-shaped plan (3 wings round a core) with spiralling setbacks,
-- a ground-floor lobby with a lift and an open-air Sky Deck high up.
local function megaBurj(parent, base)
	local m = Instance.new("Model")
	m.Name = "Burj Tower"
	local glassC = C(168, 184, 198)
	local finC = C(218, 221, 226)
	local bandC = C(80, 92, 104)
	local N, TH = 28, 22
	local DECK_TIER = 20
	local dirs = {}
	for k = 0, 2 do
		local a = math.rad(k * 120)
		dirs[k] = a
	end
	local deckY = DECK_TIER * TH
	for i = 0, N - 1 do
		local y = i * TH
		local t = i / (N - 1)
		local coreD = 34 - 20 * t
		vcyl(m, TH, coreD, base + V(0, y + TH / 2, 0), glassC, M.Glass, { Reflectance = 0.35 })
		local w = 24 - i * 0.36
		for k = 0, 2 do
			local count = (i >= k) and math.floor((i - k) / 3) + 1 or 0
			local L = 62 - 6.4 * count
			if L > 3 then
				local rot = CFrame.new(base + V(0, y + TH / 2, 0)) * CFrame.Angles(0, dirs[k], 0)
				box(m, V(w, TH, L), rot * CFrame.new(0, 0, L / 2), glassC, M.Glass, { Reflectance = 0.35 })
				vcyl(m, TH, w, (rot * CFrame.new(0, 0, L)).Position, glassC, M.Glass, { Reflectance = 0.35 })
				-- vertical aluminium fins on both faces of the wing
				for _, sx in ipairs({ -1, 1 }) do
					for _, f in ipairs({ 0.3, 0.65 }) do
						box(m, V(0.5, TH, 0.7), rot * CFrame.new(sx * (w / 2 + 0.15), 0, L * f), finC, M.Metal)
					end
				end
				box(m, V(0.6, TH, 0.6), rot * CFrame.new(0, 0, L + w / 2 + 0.1), finC, M.Metal)
				-- darker mechanical floor every 4 tiers
				if i % 4 == 3 then
					box(m, V(w + 0.3, 2.5, L), rot * CFrame.new(0, TH / 2 - 1.25, L / 2), bandC, M.Glass)
				end
			end
		end
	end
	-- spire
	local y = N * TH
	for k = 0, 8 do
		local d = 12 - k * 1.2
		vcyl(m, 22, d, base + V(0, y + 11, 0), C(205, 210, 215), M.Metal, { Reflectance = 0.25 })
		y += 22
	end
	ball(m, 2, base + V(0, y + 1, 0), C(255, 40, 40), M.Neon)

	-- SKY DECK: open-air ring around the tower with glass railing
	local deck = folder("Sky Deck", parent)
	vcyl(deck, 1.6, 120, base + V(0, deckY + 0.8, 0), C(225, 225, 228), M.Marble)
	vcyl(deck, 0.3, 121, base + V(0, deckY + 1.75, 0), C(70, 70, 75), M.Metal, { CanCollide = false })
	for i = 0, 35 do
		local a = math.rad(i * 10)
		local cf = CFrame.new(base + V(math.sin(a) * 59, deckY + 6, math.cos(a) * 59)) * CFrame.Angles(0, a, 0)
		if i ~= 30 then -- (gap at 300 degrees for the glass Sky Capsule gangway)
			box(deck, V(10.6, 9, 0.4), cf, C(190, 220, 235), M.Glass, { Transparency = 0.6 })
			box(deck, V(10.6, 0.4, 0.8), cf * CFrame.new(0, 4.6, 0), C(212, 175, 55), M.Metal)
		end
		box(deck, V(0.5, 9, 0.6), cf * CFrame.new(5.3, 0, 0), C(200, 200, 205), M.Metal)
	end
	-- coin binoculars + benches facing out
	for i = 0, 5 do
		local a = math.rad(i * 60 + 30)
		local p = base + V(math.sin(a) * 54, deckY + 1.6, math.cos(a) * 54)
		vcyl(deck, 3.4, 0.5, p + V(0, 1.7, 0), C(60, 60, 65), M.Metal)
		box(deck, V(1.2, 0.9, 2), CFrame.new(p + V(0, 3.6, 0)) * CFrame.Angles(0, a, 0), C(212, 175, 55), M.Metal)
		local bp = base + V(math.sin(a + 0.35) * 46, deckY + 1.6, math.cos(a + 0.35) * 46)
		box(deck, V(6, 1, 2), CFrame.new(bp + V(0, 1, 0)) * CFrame.Angles(0, a + 0.35, 0), C(120, 85, 55), M.Wood)
	end
	-- lift door on the deck (faces the city side, +Z)
	local deckDoor = box(deck, V(8, 10, 0.6), CFrame.new(base + V(0, deckY + 6.6, 30)), C(212, 175, 55), M.Metal, { Reflectance = 0.3 })
	box(deck, V(0.3, 10, 0.7), CFrame.new(base + V(0, deckY + 6.6, 30)), C(120, 95, 30), M.Metal)
	box(deck, V(10, 2, 1), CFrame.new(base + V(0, deckY + 12.6, 30)), C(20, 20, 24), M.Metal)
	sign(deck, "SKY DECK · LEVEL 148", CFrame.new(base + V(0, deckY + 16, 30.6)) * CFrame.Angles(0, math.rad(180), 0), V(26, 3, 0.6), C(20, 20, 24), C(212, 175, 55))
	prompt(deckDoor, "Take lift down 🛗", "Sky Capsule · pick a floor", "skyCapsule", 7)

	-- LOBBY at the foot of the front wing
	local lobby = folder("Lobby", parent)
	local lz1, lz2, lw, lh = 66, 98, 44, 16
	local function L(size, pos, col, mat, extra)
		return box(lobby, size, CFrame.new(base + pos), col, mat, extra)
	end
	L(V(lw, 1, lz2 - lz1), V(0, 0.5, (lz1 + lz2) / 2), C(235, 232, 225), M.Marble)
	L(V(lw + 2, 1.2, lz2 - lz1 + 2), V(0, lh + 0.6, (lz1 + lz2) / 2), C(235, 235, 238), M.Metal)
	L(V(lw + 2.2, 0.6, lz2 - lz1 + 2.2), V(0, lh + 1.4, (lz1 + lz2) / 2), C(212, 175, 55), M.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		L(V(0.6, lh, lz2 - lz1), V(sx * lw / 2, lh / 2 + 1, (lz1 + lz2) / 2), C(160, 190, 205), M.Glass, { Transparency = 0.45 })
		L(V(15, lh, 0.6), V(sx * (lw / 2 - 7.5), lh / 2 + 1, lz2), C(160, 190, 205), M.Glass, { Transparency = 0.45 })
		L(V(1, lh, 1), V(sx * 7, lh / 2 + 1, lz2), C(212, 175, 55), M.Metal)
	end
	L(V(14, lh - 11, 0.6), V(0, lh - 1.5, lz2), C(160, 190, 205), M.Glass, { Transparency = 0.45 })
	sign(lobby, "BURJ SKY TOWER", CFrame.new(base + V(0, lh + 5, lz2 + 0.5)) * CFrame.Angles(0, math.rad(180), 0), V(36, 5, 1), C(20, 20, 24), C(212, 175, 55))
	-- reception desk + plants
	L(V(14, 3.5, 3), V(-10, 2.75, 86), C(30, 30, 34), M.Marble)
	L(V(14.2, 0.3, 3.2), V(-10, 4.6, 86), C(212, 175, 55), M.Metal)
	for _, x in ipairs({ -18, 18 }) do
		vcyl(lobby, 3, 3, base + V(x, 2.5, 94), C(240, 240, 240), M.Marble)
		ball(lobby, 4, base + V(x, 5.5, 94), C(60, 120, 60), M.LeafyGrass, { CanCollide = false })
	end
	-- lift doors at the back of the lobby
	local liftDoor = L(V(9, 11, 0.6), V(8, 6.5, 74.5), C(212, 175, 55), M.Metal, { Reflectance = 0.3 })
	L(V(0.3, 11, 0.7), V(8, 6.5, 74.5), C(120, 95, 30), M.Metal)
	L(V(11, 2, 1), V(8, 13, 74.5), C(20, 20, 24), M.Metal)
	label(liftDoor, "🚡 SKY CAPSULE\nGlass lift up the outside of the tower!", 7, C(255, 220, 120), 16, 3.5)
	prompt(liftDoor, "Ride the Sky Capsule 🚡", "Pick a floor", "skyCapsule", 1)

	-- tourists enjoying the view
	local zid = parent.Name
	local dy = deckY + 1.6
	for i = 0, 8 do
		local a = math.rad(i * 40 + 15)
		local p = base + V(math.sin(a) * 55, dy, math.cos(a) * 55)
		addPerson({ zone = zid, cf = CFrame.lookAt(p, p + V(math.sin(a), 0, math.cos(a))), wave = i % 4 == 0 })
	end
	for k = 0, 1 do
		local path = {}
		for i = 0, 11 do
			local a = math.rad(i * 30) * (k == 0 and 1 or -1)
			table.insert(path, base + V(math.sin(a) * 49, dy, math.cos(a) * 49))
		end
		addPerson({ zone = zid, path = path, minY = base.Y + deckY - 20 })
	end
	addPerson({ zone = zid, cf = CFrame.lookAt(base + V(-6, 1, 90), base + V(-10, 1, 86)) })
	addPerson({ zone = zid, cf = CFrame.lookAt(base + V(12, 1, 88), base + V(8, 1, 76)) })
	addPerson({ zone = zid, path = { base + V(-90, 0, 92), base + V(-30, 0, 95), base + V(-60, 0, 66) }, minY = base.Y - 20 })

	m.Parent = parent
	return {
		lobby = CFrame.lookAt(base + V(0, 4, 82), base + V(0, 4, 100)),
		deck = CFrame.lookAt(base + V(0, deckY + 5, 38), base + V(0, deckY + 5, 80)),
		deckY = deckY,
	}
end

-- SKY CAPSULE: a round glass lift that runs up the OUTSIDE of the Burj Sky Tower, so you can
-- watch the city drop away. It stops at glass "sky rooms" built onto the tower: the hotel,
-- the residences, the sky pool, the restaurant, the two Sky Decks and the lounge near the top.
-- (Names are made up for the game; the floor numbers follow the real tower.)
-- The capsule itself is moved on each player's own screen (see SkyCapsule.lua).
WB.skyCapsule = function(parent, base, deckY)
	local f = folder("Sky Capsule", parent)
	local zid = parent.Name
	local A = math.rad(300) -- between two wings, on the side away from the fountain lake
	local dir = V(math.sin(A), 0, math.cos(A))
	local R_CAP, R_POD = 66, 42.5
	local function capCF(y)
		return CFrame.lookAt(base + dir * R_CAP + V(0, y, 0), base + V(0, y, 0))
	end
	local function podCF(y)
		return CFrame.lookAt(base + dir * R_POD + V(0, y, 0), base + V(0, y, 0))
	end
	local gold, white, steel = C(212, 175, 55), C(240, 240, 242), C(170, 176, 184)
	local glassC = C(175, 210, 228)
	local deckTop = deckY + 1.6
	local stops = {
		{ name = "Ground · Capsule Station", short = "G", floor = 0, m = 0, y = 1, info = "Back down to the street" },
		{ name = "Sky Tower Hotel", short = "5", floor = 5, m = 20, y = 30, info = "Hotel · floors 1–8 & 38–39" },
		{ name = "Sky Tower Residences", short = "12", floor = 12, m = 45, y = 70, info = "Private homes · floors 9–16" },
		{ name = "Sky Pool", short = "76", floor = 76, m = 280, y = 220, info = "Apartments · floors 19–108" },
		{ name = "Cloud 122 Restaurant", short = "122", floor = 122, m = 442, y = 340, info = "Dinner 442 m up" },
		{ name = "Sky Deck · Level 125", short = "125", floor = 125, m = 452, y = 375, info = "Observation deck · 124–125" },
		{ name = "Sky Deck · Level 148", short = "148", floor = 148, m = 555, y = deckTop, info = "Open-air deck · 555 m" },
		{ name = "Sky Lounge 154", short = "154", floor = 154, m = 585, y = 480, info = "The highest lounge · 152–154" },
	}
	local TOP = 496

	-- the shaft: two steel guide rails up the tower, tied back to the core
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.9, TOP, 0.9), capCF(TOP / 2) * CFrame.new(sx * 5.7, 0, 0), steel, M.Metal)
	end
	for y = 22, TOP - 6, 44 do
		local clear = true
		for _, st in ipairs(stops) do
			if y >= st.y - 3 and y <= st.y + 16 then
				clear = false
			end
		end
		if clear then
			local coreR = (34 - 20 * math.clamp(y / 22 / 27, 0, 1)) / 2
			local len = R_CAP - coreR + 1
			for _, sx in ipairs({ -1, 1 }) do
				box(f, V(0.7, 0.7, len), capCF(y) * CFrame.new(sx * 5.7, 0, -len / 2), steel, M.Metal)
			end
			box(f, V(12.1, 0.5, 0.5), capCF(y), steel, M.Metal)
		end
	end
	box(f, V(13, 2, 3), capCF(TOP + 1), steel, M.Metal)
	ball(f, 1.6, (capCF(TOP + 2.8)).Position, C(255, 40, 40), M.Neon)

	-- the capsule: marble floor, a glass cylinder all round, gold rings and a cabin light
	local cap = Instance.new("Model")
	cap.Name = "Capsule"
	local c0 = capCF(stops[1].y)
	local root = box(cap, V(1, 1, 1), c0, white, M.SmoothPlastic, { Transparency = 1, CanCollide = false })
	root.Name = "Root"
	local function K(size, off, col, mat, extra)
		return box(cap, size, c0 * off, col, mat, extra)
	end
	local function KC(h, d, y, col, mat, extra)
		return vcyl(cap, h, d, (c0 * CFrame.new(0, y, 0)).Position, col, mat, extra)
	end
	KC(1, 10, -0.5, white, M.Marble)
	KC(0.06, 6, 0.03, gold, M.Neon, { CanCollide = false })
	-- the glass wall is 16 thin panels with gold frames (a solid glass cylinder can't be seen from inside it)
	for k = 0, 15 do
		local a = k * math.pi / 8
		K(V(2.02, 9.4, 0.12), CFrame.Angles(0, a, 0) * CFrame.new(0, 5, -4.95), C(165, 205, 228), M.Glass, { Transparency = 0.5, Reflectance = 0.2, CanCollide = false })
		K(V(0.16, 9.4, 0.2), CFrame.Angles(0, a + math.pi / 16, 0) * CFrame.new(0, 5, -4.98), gold, M.Metal, { CanCollide = false })
		K(V(2.02, 0.25, 0.3), CFrame.Angles(0, a, 0) * CFrame.new(0, 3.4, -4.6), gold, M.Metal, { CanCollide = false }) -- handrail
		K(V(2.02, 0.6, 0.16), CFrame.Angles(0, a, 0) * CFrame.new(0, 9.4, -4.9), C(40, 45, 55), M.Glass, { Transparency = 0.2, CanCollide = false }) -- tinted top band
	end
	KC(0.1, 9.8, 9.98, C(250, 248, 240), M.SmoothPlastic, { CanCollide = false }) -- ceiling
	KC(0.5, 10.5, 0.25, gold, M.Metal, { CanCollide = false })
	KC(0.5, 10.5, 9.75, gold, M.Metal, { CanCollide = false })
	KC(1, 10.6, 10.5, white, M.Metal)
	KC(1.4, 6, 11.7, C(200, 205, 212), M.Metal)
	KC(1.4, 8, -1.7, C(200, 205, 212), M.Metal)
	KC(1.2, 5, -3, gold, M.Metal)
	ball(cap, 1, (c0 * CFrame.new(0, 12.7, 0)).Position, C(255, 60, 60), M.Neon)
	for k = 0, 7 do
		local a = k * math.pi / 4 + math.pi / 8
		if math.abs(math.cos(a)) < 0.9 or math.cos(a) > 0 then -- leave the door side (tower side) open
			K(V(0.25, 3.4, 0.25), CFrame.new(math.sin(a) * 4.5, 1.7, math.cos(a) * 4.5), gold, M.Metal, { CanCollide = false })
		end
	end
	for _, sx in ipairs({ -0.12, 0.12 }) do
		K(V(0.1, 10, 0.1), CFrame.new(sx, 5, -5.05), gold, M.Metal, { CanCollide = false })
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, yy in ipairs({ 0.5, 9.5 }) do
			K(V(1.2, 1.4, 1.4), CFrame.new(sx * 5.4, yy, 0), C(60, 62, 68), M.Metal)
		end
	end
	local lamp = K(V(4, 0.2, 4), CFrame.new(0, 9.9, 0), C(255, 245, 225), M.Neon, { CanCollide = false })
	local pl = Instance.new("PointLight")
	pl.Range, pl.Brightness, pl.Color = 14, 0.8, C(255, 235, 200)
	pl.Parent = lamp
	cap.PrimaryPart = root
	local ys = {}
	for i, st in ipairs(stops) do
		ys[i] = tostring(st.y)
	end
	cap:SetAttribute("StopYs", table.concat(ys, ","))
	cap:SetAttribute("Y0", base.Y)
	cap.Parent = f
	CollectionService:AddTag(cap, "SkyCapsule")

	-- a glass landing door with the call button (the prompt)
	local function landing(i, cf)
		local st = stops[i]
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(0.8, 11, 0.8), cf * CFrame.new(sx * 5.2, 5.5, 0), gold, M.Metal)
		end
		box(f, V(11.2, 1.6, 0.8), cf * CFrame.new(0, 11.8, 0), gold, M.Metal)
		local door = box(f, V(9.6, 11, 0.3), cf * CFrame.new(0, 5.5, 0), C(200, 225, 235), M.Glass, { Transparency = 0.55 })
		box(f, V(0.15, 11, 0.4), cf * CFrame.new(0, 5.5, 0), gold, M.Metal, { CanCollide = false })
		prompt(door, "Ride the Sky Capsule 🚡", st.name, "skyCapsule", i)
		return door
	end
	local function landingCF(y)
		-- door plane just inside the capsule (r = 60.8), same facing as the capsule (-Z = toward the tower)
		return CFrame.lookAt(base + dir * 60.8 + V(0, y, 0), base + V(0, y, 0))
	end

	-- GROUND: capsule station next to the lobby, with a paved path from the entrance
	vcyl(f, 1, 30, base + dir * 58 + V(0, 0.5, 0), C(235, 232, 225), M.Marble)
	local sc = CFrame.lookAt(base + dir * 55.25 + V(0, 13, 0), base + V(0, 13, 0))
	box(f, V(16, 0.8, 10.5), sc, white, M.Metal)
	box(f, V(16.4, 0.4, 10.9), sc * CFrame.new(0, 0.5, 0), gold, M.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.8, 12.6, 0.8), sc * CFrame.new(sx * 7, -6.3, -4.4), gold, M.Metal)
	end
	local gdoor = landing(1, landingCF(1))
	label(gdoor, "🚡 SKY CAPSULE\nGlass lift up the OUTSIDE of the tower!", 8, C(255, 220, 120), 18, 3.5)
	local pa, pb = base + V(-26, 0.45, 104), base + dir * 46 + V(0, 0.45, 0)
	box(f, V(8, 0.3, (pb - pa).Magnitude), CFrame.lookAt((pa + pb) / 2, pb), C(225, 215, 195), M.Limestone, { CanCollide = false })
	stops[1].arrive = CFrame.lookAt(base + dir * 53 + V(0, 4, 0), base + V(0, 4, 0))

	-- SKY DECK 148: a short gangway through a gap in the deck railing
	local gw = CFrame.lookAt(base + dir * 59.6 + V(0, deckY + 0.8, 0), base + V(0, deckY + 0.8, 0))
	box(f, V(10, 1.6, 3), gw, C(225, 225, 228), M.Marble)
	landing(7, landingCF(deckTop))
	stops[7].arrive = CFrame.lookAt(base + dir * 52 + V(0, deckTop + 3, 0), base + V(0, deckTop + 3, 0))

	-- the glass sky rooms (local frame: -Z points at the tower, the door is at +Z)
	local function npc(pc, x, z, faceOut, wave)
		local p = (pc * CFrame.new(x, 0, z)).Position
		local look = faceOut and -pc.LookVector or pc.LookVector
		addPerson({ zone = zid, cf = CFrame.lookAt(p, p + look), wave = wave })
	end
	local function pod(i, floorC, floorM, wallC, signText, lightC)
		local st = stops[i]
		local pc = podCF(st.y)
		local function P(size, x, yy, z, col, mat, extra)
			return box(f, size, pc * CFrame.new(x, yy, z), col, mat, extra)
		end
		P(V(24, 1, 37), 0, -0.5, 0, floorC, floorM)
		P(V(24.6, 1, 37.6), 0, 13.5, 0, white, M.SmoothPlastic)
		P(V(24.8, 0.4, 37.8), 0, -1.1, 0, gold, M.Metal)
		local gx = { Transparency = 0.62, Reflectance = 0.15 }
		for _, sx in ipairs({ -1, 1 }) do
			P(V(0.5, 13, 37), sx * 12, 6.5, 0, glassC, M.Glass, gx)
			P(V(6.6, 13, 0.5), sx * 8.7, 6.5, 18.5, glassC, M.Glass, gx)
			P(V(0.6, 13, 0.6), sx * 12, 6.5, 18.5, gold, M.Metal)
			P(V(0.6, 13, 0.6), sx * 12, 6.5, -18.2, gold, M.Metal)
			P(V(0.3, 1.2, 37), sx * 11.6, 3.6, 0, gold, M.Metal, { CanCollide = false }) -- handrail
		end
		P(V(24, 13, 0.8), 0, 6.5, -18.5, wallC, M.SmoothPlastic)
		P(V(10, 12, 16), 0, 6, -26.5, C(150, 165, 180), M.Glass, { Reflectance = 0.3 }) -- ties the room into the tower
		sign(f, signText, pc * CFrame.new(0, 9.6, -18.0) * CFrame.Angles(0, math.pi, 0), V(18, 2.6, 0.3), C(20, 20, 24), gold)
		local lampP = P(V(8, 0.3, 8), 0, 12.85, 0, lightC or C(255, 245, 220), M.Neon, { CanCollide = false })
		local l = Instance.new("PointLight")
		l.Range, l.Brightness, l.Color = 26, 1, lightC or C(255, 238, 210)
		l.Parent = lampP
		landing(i, pc * CFrame.new(0, 0, 18.3))
		st.arrive = pc * CFrame.new(0, 3.5, 11)
		return pc, P
	end
	local function plant(pc, x, z)
		vcyl(f, 2.4, 2.4, (pc * CFrame.new(x, 1.2, z)).Position, C(240, 240, 240), M.Marble)
		ball(f, 3.4, (pc * CFrame.new(x, 3.6, z)).Position, C(60, 120, 60), M.LeafyGrass, { CanCollide = false })
	end

	-- 2 · HOTEL
	do
		local pc, P = pod(2, C(236, 228, 212), M.Marble, C(70, 50, 35), "SKY TOWER HOTEL · FLOORS 1–8")
		P(V(12, 0.1, 14), 0, 0.05, 0, C(150, 30, 40), M.Fabric, { CanCollide = false })
		P(V(12, 3.5, 3), 0, 1.75, -13, C(30, 30, 34), M.Marble)
		P(V(12.2, 0.3, 3.2), 0, 3.6, -13, gold, M.Metal)
		for _, sx in ipairs({ -1, 1 }) do
			P(V(3, 1.6, 9), sx * 9, 0.8, 0, C(235, 225, 205), M.Fabric)
			P(V(1, 2.6, 9), sx * 10.6, 1.3, 0, C(235, 225, 205), M.Fabric)
			P(V(3, 1.2, 3), sx * 5, 0.6, 0, C(40, 30, 25), M.Wood)
			plant(pc, sx * 10, 14)
		end
		ball(f, 2.6, (pc * CFrame.new(0, 11, 0)).Position, C(255, 225, 150), M.Neon, { CanCollide = false })
		npc(pc, 0, -15.5, true)
		npc(pc, 3, 5, false, true)
	end
	-- 3 · RESIDENCES
	do
		local pc, P = pod(3, C(95, 70, 50), M.WoodPlanks, C(40, 38, 36), "SKY TOWER RESIDENCES · FLOORS 9–16")
		P(V(10, 1.6, 3), -4, 0.8, -7, C(230, 220, 200), M.Fabric)
		P(V(10, 2.6, 1), -4, 1.3, -8.6, C(230, 220, 200), M.Fabric)
		P(V(3, 1.6, 6), -10, 0.8, -4, C(230, 220, 200), M.Fabric)
		P(V(5, 1.2, 3), -4, 0.6, -3, C(25, 25, 28), M.Marble)
		P(V(12, 0.1, 10), -4, 0.05, -4, C(200, 190, 170), M.Fabric, { CanCollide = false })
		-- grand piano
		P(V(5, 1.2, 6), 7, 2.8, -8, C(15, 15, 18), M.SmoothPlastic, { Reflectance = 0.2 })
		P(V(5, 0.3, 1), 7, 2.4, -4.6, white, M.SmoothPlastic)
		for _, q in ipairs({ { 5, -10 }, { 9, -10 }, { 7, -5.5 } }) do
			vcyl(f, 2.2, 0.5, (pc * CFrame.new(q[1], 1.1, q[2])).Position, C(15, 15, 18), M.SmoothPlastic)
		end
		P(V(3, 1.4, 1.2), 7, 0.7, -2.8, C(15, 15, 18), M.SmoothPlastic)
		-- art on the wall
		P(V(5, 4, 0.2), -8, 5, -18, C(200, 120, 60), M.SmoothPlastic)
		P(V(5, 4, 0.2), 8, 5, -18, C(60, 110, 160), M.SmoothPlastic)
		plant(pc, -10, 14)
		plant(pc, 10, 14)
		npc(pc, 6, 8, true, true)
	end
	-- 4 · SKY POOL (apartments)
	do
		local pc, P = pod(4, C(245, 245, 245), M.Marble, C(200, 215, 225), "SKY POOL · APARTMENTS FLOORS 19–108")
		P(V(14, 1.2, 20), 0, 0.6, -4, white, M.Marble)
		P(V(13, 0.2, 19), 0, 1.25, -4, C(40, 170, 210), M.Glass, { Transparency = 0.25, CanCollide = false })
		for _, sx in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -10, -2 }) do
				P(V(2.4, 0.8, 5), sx * 9.8, 0.6, z, white, M.SmoothPlastic)
				box(f, V(2.4, 0.4, 2.4), pc * CFrame.new(sx * 9.8, 1.6, z - 3) * CFrame.Angles(math.rad(-50), 0, 0), white, M.SmoothPlastic)
				P(V(2.2, 0.1, 4), sx * 9.8, 1.05, z, sx > 0 and C(240, 120, 60) or C(60, 160, 220), M.Fabric, { CanCollide = false })
			end
		end
		plant(pc, -10, 14)
		plant(pc, 10, 14)
		npc(pc, -4, 9, true)
		npc(pc, 4, 9, false, true)
	end
	-- 5 · CLOUD 122 RESTAURANT
	do
		local pc, P = pod(5, C(70, 45, 50), M.Fabric, C(30, 25, 22), "CLOUD 122 · SKY RESTAURANT", C(255, 220, 170))
		P(V(16, 3.4, 2.5), 0, 1.7, -15.5, C(45, 32, 26), M.Wood)
		P(V(16.2, 0.3, 2.7), 0, 3.55, -15.5, gold, M.Metal)
		for _, q in ipairs({ { -6.5, -8 }, { 6.5, -8 }, { -6.5, 0 }, { 6.5, 0 }, { -6.5, 8 }, { 6.5, 8 } }) do
			local tp = pc * CFrame.new(q[1], 0, q[2])
			vcyl(f, 0.3, 4, (tp * CFrame.new(0, 3, 0)).Position, white, M.Fabric)
			vcyl(f, 2.9, 0.5, (tp * CFrame.new(0, 1.45, 0)).Position, C(30, 30, 30), M.Metal)
			ball(f, 0.5, (tp * CFrame.new(0, 3.4, 0)).Position, C(255, 200, 120), M.Neon, { CanCollide = false })
			for _, sx in ipairs({ -1, 1 }) do
				local cpos = (tp * CFrame.new(sx * 2.8, 0.8, 0)).Position
				local ccf = CFrame.lookAt(cpos, (tp * CFrame.new(0, 0.8, 0)).Position)
				if sx == 1 and (q[2] == 0 or (q[1] < 0 and q[2] == -8)) then
					box(f, V(1.6, 1.6, 1.6), ccf, C(130, 30, 45), M.Fabric)
					WB.diner(zid, f, ccf * CFrame.new(0, 0.8, 0), (tp * CFrame.new(0, 3.15, 0)).Y, 2.2, ({ { "bowl", C(235, 170, 60) }, { "stick", C(150, 75, 40) }, { "slice", C(235, 140, 40) } })[(math.floor(q[1]) + q[2]) % 3 + 1])
				else
					WB.dineSeat(f, ccf, V(1.6, 1.6, 1.6), C(130, 30, 45), M.Fabric, "dubaidine", "Cloud 122 · Sky Restaurant", 2.35, 2.1)
				end
				box(f, V(0.4, 2.6, 1.6), tp * CFrame.new(sx * 3.5, 1.9, 0), C(130, 30, 45), M.Fabric)
			end
		end
		npc(pc, 0, -13, true)
		npc(pc, -9.5, 12, false)
		npc(pc, 9.5, 12, false, true)
		local pth = {}
		for _, q in ipairs({ { 0, -10 }, { 0, 10 }, { -3, 4 }, { 3, -4 } }) do
			table.insert(pth, (pc * CFrame.new(q[1], 0, q[2])).Position)
		end
		addPerson({ zone = zid, path = pth, minY = pc.Position.Y - 20 })
	end
	-- 6 · SKY DECK LEVEL 125
	do
		local pc, P = pod(6, C(225, 225, 228), M.Marble, C(25, 25, 30), "SKY DECK · LEVEL 125")
		sign(f, "📍 452 m up · on a clear day you can see about 80 km!", pc * CFrame.new(0, 6.2, -18.0) * CFrame.Angles(0, math.pi, 0), V(18, 1.4, 0.3), C(20, 40, 70), white)
		for _, sx in ipairs({ -1, 1 }) do
			local tp = pc * CFrame.new(sx * 9.5, 0, 13)
			vcyl(f, 3.4, 0.5, (tp * CFrame.new(0, 1.7, 0)).Position, C(60, 60, 65), M.Metal)
			box(f, V(1.2, 0.9, 2), tp * CFrame.new(0, 3.6, 0), gold, M.Metal)
			P(V(2, 1, 8), sx * 6, 1, -2, C(120, 85, 55), M.Wood)
		end
		npc(pc, -7, 15, false)
		npc(pc, 7, 15, false)
		npc(pc, 2, 4, true, true)
	end
	-- 8 · SKY LOUNGE 154
	do
		local pc, P = pod(8, C(30, 28, 34), M.Marble, C(25, 20, 30), "SKY LOUNGE 154 · 585 m", C(220, 190, 255))
		P(V(14, 3.4, 2.5), 0, 1.7, -15.5, C(20, 20, 24), M.Marble)
		P(V(14, 0.2, 0.2), 0, 0.4, -14.2, C(180, 120, 255), M.Neon, { CanCollide = false })
		P(V(14.2, 0.3, 2.7), 0, 3.55, -15.5, gold, M.Metal)
		for _, q in ipairs({ { -6, -6 }, { 6, -6 }, { -6, 4 }, { 6, 4 } }) do
			local tp = pc * CFrame.new(q[1], 0, q[2])
			vcyl(f, 1.2, 3, (tp * CFrame.new(0, 0.6, 0)).Position, gold, M.Metal)
			box(f, V(5, 1.4, 2), tp * CFrame.new(0, 0.7, -2.8), C(90, 40, 110), M.Fabric)
			box(f, V(5, 2.6, 0.8), tp * CFrame.new(0, 1.3, -3.9), C(90, 40, 110), M.Fabric)
		end
		npc(pc, 0, -13, true)
		npc(pc, -8, 12, false, true)
		npc(pc, 8, 12, false)
	end

	return { stops = stops, model = cap }
end

-- DOWNTOWN: extra tall glass towers in the empty plots around the Burj, so the view from the top
-- looks like the real downtown (a forest of skyscrapers), not a small town.
WB.downtown = function(z, tp)
	local f = folder("Downtown", z.folder)
	local o = z.origin
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { Terrain, TrafficFolder }
	params.MaxParts = 1
	local spots = {}
	for gx = -680, 220, 56 do
		for gz = -720, 120, 56 do
			local p = o + V(gx, 0, gz)
			local dist = (V(p.X, 0, p.Z) - V(tp.X, 0, tp.Z)).Magnitude
			if dist > 150 and dist < 560 then
				table.insert(spots, p)
			end
		end
	end
	-- nearest first, with a little shuffle
	table.sort(spots, function(a, b)
		return (a - tp).Magnitude < (b - tp).Magnitude
	end)
	local built = 0
	for _, p in ipairs(spots) do
		if built >= 16 then
			break
		end
		local w, d = rng:NextNumber(26, 34), rng:NextNumber(26, 34)
		local free = #workspace:GetPartBoundsInBox(CFrame.new(p + V(0, 160, 0)), V(w + 14, 324, d + 14), params) == 0
		if free then
			for _, c in ipairs({ V(0, 0, 0), V(w / 2, 0, d / 2), V(-w / 2, 0, d / 2), V(w / 2, 0, -d / 2), V(-w / 2, 0, -d / 2) }) do
				local _, mat = groundY(p + c)
				if mat == nil or mat == M.Water then
					free = false
				end
			end
		end
		if free then
			local H = rng:NextInteger(16, 32) * FLOOR
			glassTower(f, CFrame.new(p) * CFrame.Angles(0, math.rad(rng:NextInteger(0, 3) * 90), 0), w, d, H, { glass = pick(STYLES.dubai.glassColors), frame = C(220, 220, 225) })
			built += 1
		end
	end
	print("[WorldBuilder] Dubai downtown towers:", built)
end

-- 🍽️ a real seat you can sit on to order food (the menu pops up on your screen when you sit down)
-- cf: seat centre, facing the table; tableTop / tableDist: where the plate goes (relative to the seat)
WB.dineSeat = function(parent, cf, size, color, mat, menu, name, tableTop, tableDist)
	local s = Instance.new("Seat")
	s.Anchored = true
	s.Size = size
	s.CFrame = cf
	s.Color = color
	s.Material = mat or M.Fabric
	s.TopSurface = Enum.SurfaceType.Smooth
	s:SetAttribute("Dine", menu)
	s:SetAttribute("DineName", name)
	s:SetAttribute("TableTop", tableTop or 2.45)
	s:SetAttribute("TableDist", tableDist or 2.1)
	s.Parent = parent
	return s
end

-- a diner already sitting at a table, eating (the arm moves on each player's screen); with a plate in front
WB.diner = function(zid, parent, seatTopCF, tableTopY, dist, dish)
	addPerson({ zone = zid, cf = seatTopCF, diner = true })
	local pp = (seatTopCF * CFrame.new(0, 0, -(dist or 2))).Position
	local plate = vcyl(parent, 0.15, 2.2, V(pp.X, tableTopY + 0.08, pp.Z), C(248, 248, 245), SMOOTH, { CanCollide = false })
	plate.Name = "Plate"
	local food = WB.food(dish and dish[1] or "bowl", dish and dish[2] or C(235, 170, 60), true)
	food:PivotTo(CFrame.new(pp.X, tableTopY + 0.5, pp.Z))
	food.Parent = parent
end

WB.DUBAI_DISHES = {
	{ "bowl", C(235, 170, 60) }, -- biryani
	{ "hotdog", C(190, 130, 70) }, -- shawarma
	{ "stick", C(150, 75, 40) }, -- kebabs
	{ "bowl", C(230, 205, 150) }, -- hummus
	{ "round", C(215, 150, 50) }, -- luqaimat
	{ "cup", C(200, 150, 100) }, -- karak chai
}

-- DESERT ROSE · ARABIAN KITCHEN: a wooden restaurant on stilts over the beach, with Arabian arches,
-- lanterns, a shawarma spit, a big biryani pot, tables with real seats, a floor-cushion majlis and a sea view.
-- Sit down at any table and the menu pops up: shawarma, biryani, machboos, kebabs, luqaimat, karak chai...
WB.dubaiRestaurant = function(z)
	local o = z.origin
	local f = folder("Desert Rose Restaurant", z.folder)
	local MENU, NAME = "dubaidine", "Desert Rose · Arabian Kitchen"
	-- local frame: -Z = the city side (entrance), +Z = the sea, origin = deck top in the middle
	local rc = CFrame.lookAt(o + V(298, 3, -210), o + V(200, 3, -210))
	local function P(size, x, y, zz, col, mat, extra)
		return box(f, size, rc * CFrame.new(x, y, zz), col, mat, extra)
	end
	local function W(x, y, zz)
		return (rc * CFrame.new(x, y, zz)).Position
	end
	local wood, woodD, sand = C(150, 100, 60), C(105, 70, 42), C(226, 196, 150)
	local gold, cream = C(212, 175, 55), C(245, 235, 215)
	local nc = { CanCollide = false }
	-- deck on stilts
	P(V(44, 1, 60), 0, -0.5, 0, wood, M.WoodPlanks)
	for x = -20, 20, 10 do
		for zz = -28, 28, 14 do
			vcyl(f, 11, 1.2, W(x, -6, zz), woodD, M.Wood)
		end
	end
	-- steps up from the beach
	local st = wedge(f, V(12, 3, 9), rc * CFrame.new(0, -1.5, -34.5), wood, M.WoodPlanks)
	st.Name = "Steps"
	-- railings round the deck (gap at the entrance)
	for _, sx in ipairs({ -1, 1 }) do
		P(V(0.4, 3, 60), sx * 21.8, 1.5, 0, woodD, M.Wood, { Transparency = 0 })
		P(V(0.6, 0.3, 60), sx * 21.8, 3.1, 0, gold, M.Metal, nc)
		P(V(16, 3, 0.4), sx * 14, 1.5, -29.8, woodD, M.Wood)
	end
	P(V(44, 1.4, 0.4), 0, 0.7, 29.8, woodD, M.Wood)
	P(V(44, 0.3, 0.6), 0, 3.1, 29.8, gold, M.Metal, nc)
	for x = -21, 21, 3 do
		P(V(0.2, 1.7, 0.2), x, 2.2, 29.8, gold, M.Metal, nc)
	end
	-- sandstone pillars with arches all round + a carved band with stepped battlements on top (Arabian style)
	local H = 11
	for _, x in ipairs({ -21, -10.5, 0, 10.5, 21 }) do
		for _, zz in ipairs(x == 0 and { 29.4 } or { -29.4, 29.4 }) do
			P(V(1.6, H, 1.6), x, H / 2, zz, sand, M.Sandstone)
			P(V(2.2, 0.6, 2.2), x, 0.3, zz, cream, M.Limestone)
			P(V(2.2, 0.6, 2.2), x, H - 0.3, zz, cream, M.Limestone)
		end
	end
	for zz = -18, 18, 12 do
		for _, sx in ipairs({ -1, 1 }) do
			P(V(1.6, H, 1.6), sx * 21.2, H / 2, zz, sand, M.Sandstone)
		end
	end
	for _, zz in ipairs({ -29.4, 29.4 }) do
		P(V(44, 2.4, 1.8), 0, H + 1.2, zz, sand, M.Sandstone)
		P(V(44.2, 0.4, 2), 0, H + 0.1, zz, gold, M.Metal, nc)
		-- pointed arches between the pillars (two sloping halves meeting in the middle)
		for _, bx in ipairs({ -15.75, -5.25, 5.25, 15.75 }) do
			for _, s in ipairs({ -1, 1 }) do
				local w = wedge(f, V(1.2, 2.6, 4.4), rc * CFrame.new(bx + s * 2.6, H - 1.3, zz) * CFrame.Angles(0, s * math.pi / 2, 0) * CFrame.Angles(0, 0, math.pi), sand, M.Sandstone)
				w.CanCollide = false
			end
		end
		for x = -21, 21, 2.1 do
			P(V(1.1, 1, 1.4), x, H + 2.9, zz, cream, M.Limestone)
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		P(V(1.8, 2.4, 60), sx * 21.2, H + 1.2, 0, sand, M.Sandstone)
	end
	-- roof: wooden pergola slats with coloured sun-shades
	for zz = -27, 27, 3 do
		P(V(43, 0.5, 0.6), 0, H + 2.2, zz, woodD, M.Wood)
	end
	local shades = { C(190, 60, 45), C(225, 180, 80), C(40, 110, 120), C(245, 235, 215) }
	for k = 0, 3 do
		P(V(43, 0.15, 13), 0, H + 2.6, -21 + k * 14, shades[k + 1], M.Fabric, nc)
	end
	-- sign over the entrance and a hint label
	sign(f, "🌹 DESERT ROSE · ARABIAN KITCHEN", rc * CFrame.new(0, H + 1.4, -30.5), V(30, 2.2, 0.3), C(70, 25, 20), gold)
	local hint = P(V(1, 1, 1), 0, 4, -31, wood, M.Wood, { Transparency = 1, CanCollide = false })
	label(hint, "🍽️ Sit at any table to order — shawarma, biryani & more!", 4, C(255, 225, 150), 18, 2.4)

	-- THE KITCHEN (on the +X side): counter, shawarma spit, biryani pot, grill, clay oven, bread
	local kx = 17
	P(V(3, 3.4, 32), kx - 1, 1.7, -6, C(120, 70, 45), M.Wood)
	P(V(3.4, 0.3, 32.4), kx - 1, 3.55, -6, C(30, 30, 32), M.Marble)
	P(V(0.6, H, 34), 21, H / 2, -6, C(230, 215, 185), M.Plaster) -- back wall of the kitchen
	-- shawarma spit: a stack of meat getting thinner towards the top, on a steel pole
	local sp = W(kx + 1.5, 3.7, -16)
	vcyl(f, 6, 0.25, sp + V(0, 3, 0), C(200, 200, 205), M.Metal)
	for k = 0, 5 do
		vcyl(f, 0.8, 2.4 - k * 0.25, sp + V(0, 0.6 + k * 0.8, 0), C(160 + k * 6, 95 + k * 4, 50), M.Sand)
	end
	P(V(0.4, 4.5, 3), kx + 3.2, 5.9, -16, C(200, 80, 30), M.Neon, nc) -- the hot grill behind it
	-- the big copper biryani pot (with a lid of bread dough round the edge)
	local bp = W(kx + 1.5, 3.7, -9)
	vcyl(f, 2.2, 3.6, bp + V(0, 1.1, 0), C(184, 115, 51), M.Metal)
	vcyl(f, 0.4, 3.8, bp + V(0, 2.3, 0), C(230, 200, 140), M.Sand)
	ball(f, 0.6, bp + V(0, 2.7, 0), C(184, 115, 51), M.Metal)
	-- grill with kebab skewers
	P(V(2.6, 0.8, 4), kx + 1.5, 4.1, -3, C(40, 40, 42), M.Metal)
	for k = -1, 1 do
		P(V(2.8, 0.25, 0.25), kx + 1.5, 4.65, -3 + k * 1.2, C(150, 75, 40), M.Sand, nc)
	end
	-- clay oven and a stack of flat bread
	vcyl(f, 3, 2.6, W(kx + 1.6, 5.2, 3), C(190, 120, 80), M.Slate)
	for k = 0, 4 do
		vcyl(f, 0.12, 1.6, W(kx - 1, 3.8 + k * 0.14, 6), C(230, 200, 140), M.Sand, nc)
	end
	-- the menu board above the counter (facing the diners)
	local mb = CFrame.lookAt(W(20.6, 8.2, -6), W(0, 8.2, -6))
	sign(f, "MENU 📋\n🌯 Shawarma · 🍛 Lamb Biryani · 🍗 Machboos\n🍢 Mixed Grill · 🫓 Hummus · 🧆 Falafel\n🍯 Luqaimat · 🧀 Kunafa · ☕ Karak Chai", mb, V(22, 5, 0.3), C(30, 22, 18), C(255, 225, 150))
	-- the chef behind the counter and a waiter walking between the tables
	addPerson({ zone = z.id, cf = CFrame.lookAt(W(kx + 1.5, 0, -12), W(0, 0, -12)) })
	addPerson({ zone = z.id, cf = CFrame.lookAt(W(kx + 1.5, 0, 0), W(0, 0, 0)), wave = true })
	local wp = {}
	for _, q in ipairs({ { 0.8, -24 }, { 0.8, 9 }, { -9, 9 }, { -9, -24 } }) do
		table.insert(wp, W(q[1], 0, q[2]))
	end
	addPerson({ zone = z.id, path = wp, minY = o.Y - 5 })

	-- DINING TABLES: round tables with white cloths; 4 chairs each (some already taken by diners)
	local lamps = 0
	local dinerAt = { [2] = { 1, 3 }, [4] = { 2 }, [5] = { 4 }, [7] = { 1, 2 }, [9] = { 3 } }
	local ti = 0
	for _, tx in ipairs({ -14, -4, 6 }) do
		for _, tz in ipairs({ -20, -9, 2 }) do
			ti += 1
			local tcf = rc * CFrame.new(tx, 0, tz)
			local tpos = tcf.Position
			vcyl(f, 3, 0.6, tpos + V(0, 1.5, 0), C(40, 30, 25), M.Wood)
			vcyl(f, 0.3, 4.2, tpos + V(0, 3.05, 0), C(250, 248, 240), M.Fabric)
			ball(f, 0.6, tpos + V(0, 3.5, 0), C(255, 190, 90), M.Neon, nc)
			-- a hanging lantern over the table
			local lp = tpos + V(0, 8.6, 0)
			vcyl(f, 1.6, 1.2, lp, C(60, 45, 30), M.Metal, nc)
			local glow = ball(f, 1, lp, C(255, 170, 70), M.Neon, nc)
			box(f, V(0.1, H + 2 - 9.4, 0.1), CFrame.new(lp + V(0, (H + 2 - 9.4) / 2 + 0.8, 0)), C(40, 40, 40), M.Metal, nc)
			if lamps < 4 and (ti % 2 == 1) then
				lamps += 1
				local l = Instance.new("PointLight")
				l.Range, l.Brightness, l.Color = 18, 0.8, C(255, 200, 130)
				l.Parent = glow
			end
			local taken = {}
			for _, k in ipairs(dinerAt[ti] or {}) do
				taken[k] = true
			end
			for k = 1, 4 do
				local a = (k - 1) * math.pi / 2
				local cp = tpos + V(math.sin(a) * 2.9, 0, math.cos(a) * 2.9)
				local cf = CFrame.lookAt(cp + V(0, 0.8, 0), tpos + V(0, 0.8, 0))
				local cushion = (k % 2 == 0) and C(150, 40, 45) or C(40, 100, 110)
				if taken[k] then
					box(f, V(1.8, 1.6, 1.8), cf, cushion, M.Fabric)
					box(f, V(1.8, 2.6, 0.3), cf * CFrame.new(0, 2.1, 0.85), C(60, 40, 28), M.Wood)
					WB.diner(z.id, f, cf * CFrame.new(0, 0.8, 0), tpos.Y + 3.2, 2.2, WB.DUBAI_DISHES[(ti + k) % #WB.DUBAI_DISHES + 1])
				else
					WB.dineSeat(f, cf, V(1.8, 1.6, 1.8), cushion, M.Fabric, MENU, NAME, 2.45, 2.2)
					box(f, V(1.8, 2.6, 0.3), cf * CFrame.new(0, 2.1, 0.85), C(60, 40, 28), M.Wood)
				end
			end
		end
	end

	-- MAJLIS by the sea: a carpet, a low round table with dates and an Arabic coffee pot, floor cushions all round
	local mc = rc * CFrame.new(-6, 0, 20)
	box(f, V(20, 0.1, 12), mc * CFrame.new(0, 0.05, 0), C(150, 35, 40), M.Fabric, nc)
	box(f, V(19, 0.12, 11), mc * CFrame.new(0, 0.07, 0), C(200, 150, 60), M.Fabric, nc)
	box(f, V(17, 0.14, 9), mc * CFrame.new(0, 0.09, 0), C(120, 25, 35), M.Fabric, nc)
	for _, mx in ipairs({ -4.5, 4.5 }) do
		local mt = (mc * CFrame.new(mx, 0, 0)).Position
		vcyl(f, 1.2, 3.6, mt + V(0, 0.6, 0), C(120, 75, 40), M.Wood)
		ball(f, 1.2, mt + V(0.6, 1.6, 0), C(110, 60, 30), M.Wood) -- bowl of dates
		vcyl(f, 1, 0.6, mt + V(-0.8, 1.7, 0.3), gold, M.Metal) -- dallah (coffee pot)
		ball(f, 0.5, mt + V(-0.8, 2.3, 0.3), gold, M.Metal)
		for k = 0, 3 do
			local a = k * math.pi / 2 + math.pi / 4
			local cp = mt + V(math.sin(a) * 2.6, 0, math.cos(a) * 2.6)
			local cf = CFrame.lookAt(cp + V(0, 0.35, 0), mt + V(0, 0.35, 0))
			local seat = WB.dineSeat(f, cf, V(2, 0.7, 2), (k % 2 == 0) and C(180, 50, 45) or C(220, 170, 70), M.Fabric, MENU, NAME, 0.9, 1.6)
			seat.Name = "FloorCushion"
			box(f, V(2, 1.6, 0.6), cf * CFrame.new(0, 0.9, 1.1), C(140, 40, 40), M.Fabric) -- back cushion
		end
	end
	-- plants in big clay pots
	for _, q in ipairs({ { -19, -26 }, { 8, -26 }, { -19, 26 }, { 14, 26 } }) do
		local pp = W(q[1], 0, q[2])
		vcyl(f, 2.2, 2.2, pp + V(0, 1.1, 0), C(170, 95, 55), M.Slate)
		ball(f, 3, pp + V(0, 3.2, 0), C(70, 130, 60), M.LeafyGrass, nc)
	end
end

-- ================= DUBAI ATTRACTIONS =================
-- DUBAI GRAND MALL (made-up name) on Burj Lake: a giant indoor mall with a three-storey aquarium full of fish
-- and sharks, a waterfall wall with silver divers, an ice rink, a dinosaur skeleton, shops and a food court.
-- In front of it, the Dancing Fountain on Burj Lake (the show runs on each player's screen, see DubaiFX).
WB.dubaiMall = function(z)
	local o = z.origin
	local f = folder("Dubai Grand Mall", z.folder)
	local nc = { CanCollide = false }
	local sandC, cream, gold = C(222, 200, 160), C(245, 236, 215), C(212, 175, 55)
	-- the hall: local X = along the lake (world z), local -Z = the doors (east, facing the lake)
	local mc = CFrame.lookAt(o + V(-292, 0.6, -300), o + V(0, 0.6, -300))
	WB.lonHall(f, mc, 200, 96, 30, sandC, M.Limestone, 18, 16, { floor = C(236, 230, 220), roof = C(200, 195, 185) })
	local function P(size, x, y, zz, col, mat, extra)
		return box(f, size, mc * CFrame.new(x, y, zz), col, mat, extra)
	end
	local function W(x, y, zz)
		return (mc * CFrame.new(x, y, zz)).Position
	end
	-- more lights inside
	for _, q in ipairs({ { -70, 0 }, { 70, 0 }, { -30, -20 }, { 30, 20 } }) do
		local lp = P(V(10, 0.3, 4), q[1], 29.4, q[2], C(255, 248, 230), M.Neon, nc)
		local l = Instance.new("PointLight")
		l.Range, l.Brightness, l.Color = 45, 0.9, C(255, 244, 225)
		l.Parent = lp
	end
	-- glass skylight on the roof and an Arabian lattice on the front
	P(V(150, 0.4, 14), 0, 31.7, 0, C(170, 210, 230), M.Glass, { Transparency = 0.3 })
	for x = -96, 96, 6 do
		if math.abs(x) > 14 then
			P(V(0.8, 22, 0.8), x, 13, -48.6, cream, M.Limestone)
		end
	end
	for y = 6, 26, 5 do
		for _, sx in ipairs({ -1, 1 }) do
			P(V(86, 0.8, 0.8), sx * 57, y, -48.6, cream, M.Limestone, nc)
		end
	end
	-- the grand entrance: tall arch with gold trim
	for _, sx in ipairs({ -1, 1 }) do
		P(V(3, 24, 3), sx * 11, 12, -49.5, cream, M.Marble)
		wedge(f, V(3, 6, 9), mc * CFrame.new(sx * 5.5, 21, -49.5) * CFrame.Angles(0, sx > 0 and math.pi / 2 or -math.pi / 2, 0) * CFrame.Angles(0, 0, math.pi), cream, M.Marble)
	end
	P(V(25, 3, 3), 0, 25.5, -49.5, cream, M.Marble)
	P(V(25.4, 0.5, 3.4), 0, 24, -49.5, gold, M.Metal)
	sign(f, "🛍️ DUBAI GRAND MALL", mc * CFrame.new(0, 33.5, -49), V(56, 5, 0.4), C(40, 30, 22), gold)
	-- the promenade along the lake, with palms and benches
	box(f, V(14, 0.3, 200), CFrame.new(o + V(-237, LIFT + 0.15, -300)), C(225, 215, 195), M.Limestone, nc)
	for zz = -390, -210, 30 do
		palm(f, o + V(-240, 0, zz))
		box(f, V(1.6, 1.4, 5), CFrame.new(o + V(-233, 0.7, zz + 15)), C(120, 80, 50), M.Wood)
	end
	box(f, V(0.4, 3, 172), CFrame.new(o + V(-230.6, 1.5, -236)), C(200, 200, 205), M.Metal, { Transparency = 0.4 })

	-- THE AQUARIUM: a huge tank on the back wall
	P(V(62, 27, 0.5), -60, 14.2, 30, C(170, 215, 235), M.Glass, { Transparency = 0.55, Reflectance = 0.1 })
	P(V(62, 27, 16.6), -60, 14.2, 38.6, C(25, 110, 160), M.SmoothPlastic, { Transparency = 0.6, CanCollide = false })
	P(V(62, 2, 17), -60, 1, 38.6, C(220, 200, 150), M.Sand)
	P(V(64, 1.4, 1.4), -60, 28.2, 30, gold, M.Metal)
	for k = 0, 8 do
		local cp = W(-88 + k * 7, 2.4, 36 + (k % 3) * 3)
		ball(f, 2 + (k % 3), cp, ({ C(230, 90, 80), C(240, 160, 60), C(180, 80, 160), C(240, 220, 200) })[k % 4 + 1], M.Slate, nc)
	end
	sign(f, "🐠 GRAND AQUARIUM · 33,000 sea animals!", mc * CFrame.new(-60, 29.5, 29.6) * CFrame.Angles(0, math.pi, 0), V(40, 2.4, 0.2), C(10, 40, 70), C(160, 230, 255))
	local lo, hi = W(-90, 3, 32), W(-30, 26, 46)
	local amin = V(math.min(lo.X, hi.X), math.min(lo.Y, hi.Y), math.min(lo.Z, hi.Z))
	local amax = V(math.max(lo.X, hi.X), math.max(lo.Y, hi.Y), math.max(lo.Z, hi.Z))
	for i = 1, 30 do
		local big = i <= 3
		local m = Instance.new("Model")
		m.Name = big and "Shark" or "Fish"
		local col = big and C(120, 130, 140) or ({ C(255, 140, 30), C(250, 220, 40), C(60, 150, 240), C(240, 80, 120), C(240, 240, 240) })[i % 5 + 1]
		local len = big and 5 or rng:NextNumber(0.8, 1.6)
		local body = box(m, V(len * 0.35, len * 0.4, len), CFrame.new(), col, SMOOTH, { CanCollide = false, CanQuery = false, CanTouch = false })
		local tail = wedge(m, V(0.1, len * 0.45, len * 0.35), CFrame.new(0, 0, len * 0.62), col, SMOOTH)
		tail.CanCollide = false
		if big then
			wedge(m, V(0.2, 1.2, 1.4), CFrame.new(0, 1.4, 0.3), col, SMOOTH).CanCollide = false
		end
		m.PrimaryPart = body
		local start = amin:Lerp(amax, 0.5) + V(rng:NextNumber(-20, 20), rng:NextNumber(-8, 8), rng:NextNumber(-4, 4))
		m:PivotTo(CFrame.new(start))
		m:SetAttribute("Min", amin + V(1, 1, 1))
		m:SetAttribute("Max", amax - V(1, 1, 1))
		m:SetAttribute("Speed", big and 4 or rng:NextNumber(4, 8))
		m.Parent = f
		CollectionService:AddTag(m, "AquaFish")
	end

	-- THE WATERFALL: a tall wall of falling water with silver divers diving down it
	P(V(28, 28, 0.3), 55, 14.6, 46.6, C(150, 200, 230), M.Glass, { Transparency = 0.45 })
	P(V(30, 1.2, 6), 55, 1.2, 43.5, C(60, 140, 190), M.Glass, { Transparency = 0.25 })
	local top = P(V(28, 0.4, 1), 55, 28.6, 46, C(200, 200, 205), M.Metal)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(C(230, 245, 255))
	pe.Size = NumberSequence.new(0.3)
	pe.Transparency = NumberSequence.new(0.3)
	pe.Lifetime = NumberRange.new(1.2, 1.4)
	pe.Rate = 60
	pe.Speed = NumberRange.new(22)
	pe.EmissionDirection = Enum.NormalId.Bottom
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.Parent = top
	for k = 0, 7 do
		local dp = mc * CFrame.new(44 + (k % 4) * 7, 6 + math.floor(k / 4) * 11 + (k % 2) * 3, 45.6) * CFrame.Angles(0, 0, math.rad(180 + (k % 3 - 1) * 10))
		local silver = C(225, 228, 232)
		box(f, V(1, 2.2, 0.6), dp, silver, M.Metal, nc)
		ball(f, 0.9, (dp * CFrame.new(0, 1.6, 0)).Position, silver, M.Metal, nc)
		box(f, V(0.3, 1.6, 0.3), dp * CFrame.new(0.4, 2.6, 0), silver, M.Metal, nc)
		box(f, V(0.3, 1.6, 0.3), dp * CFrame.new(-0.4, 2.6, 0), silver, M.Metal, nc)
		box(f, V(0.35, 2.2, 0.35), dp * CFrame.new(0.3, -2.1, 0), silver, M.Metal, nc)
		box(f, V(0.35, 2.2, 0.35), dp * CFrame.new(-0.3, -2.1, 0), silver, M.Metal, nc)
	end

	-- THE ICE RINK
	P(V(42, 0.2, 34), 72, 1, -27, C(225, 240, 250), M.Ice)
	for _, s in ipairs({ { V(42, 1.4, 0.4), 72, -44 }, { V(42, 1.4, 0.4), 72, -10 }, { V(0.4, 1.4, 34), 92.8, -27 } }) do
		P(s[1], s[2], 1.6, s[3], C(245, 245, 250), M.SmoothPlastic)
	end
	P(V(0.4, 1.4, 26), 51.2, 1.6, -31, C(245, 245, 250), M.SmoothPlastic)
	local rl = P(V(1, 1, 1), 72, 4, -27, C(0, 0, 0), M.Ice, { Transparency = 1, CanCollide = false })
	label(rl, "⛸️ ICE RINK", 3, C(200, 240, 255), 8, 2)
	for k = 0, 2 do
		addPerson({ zone = z.id, path = { W(58 + k * 4, 1.1, -40), W(88, 1.1, -40 + k * 3), W(88 - k * 3, 1.1, -14), W(56, 1.1, -14 - k * 2) } })
	end

	-- A DINOSAUR SKELETON in the middle of the mall
	local dp = mc * CFrame.new(-8, 0.9, 6)
	local bone = C(225, 215, 190)
	P(V(16, 1, 10), -8, 1.4, 6, C(60, 60, 64), M.Granite)
	for k = 0, 9 do
		box(f, V(1, 1, 2.6), dp * CFrame.new(0, 11 - math.abs(k - 4) * 0.35, -9 + k * 2.4), bone, M.Limestone, nc)
		if k >= 2 and k <= 6 then
			for _, sx in ipairs({ -1, 1 }) do
				box(f, V(0.3, 4, 0.4), dp * CFrame.new(sx * 1.4, 9.2, -9 + k * 2.4) * CFrame.Angles(0, 0, sx * 0.35), bone, M.Limestone, nc)
			end
		end
	end
	for k = 0, 5 do
		box(f, V(0.6, 0.6, 2.4), dp * CFrame.new(0, 9.6 - k * 1.2, 15 + k * 2.2) * CFrame.Angles(math.rad(-25), 0, 0), bone, M.Limestone, nc)
	end
	box(f, V(2.4, 2.8, 4.6), dp * CFrame.new(0, 12, -12.5), bone, M.Limestone, nc)
	box(f, V(2.2, 0.6, 3.4), dp * CFrame.new(0, 10.4, -13), bone, M.Limestone, nc)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.9, 6, 0.9), dp * CFrame.new(sx * 1.6, 6.6, 4) * CFrame.Angles(math.rad(15), 0, 0), bone, M.Limestone, nc)
		box(f, V(0.8, 5, 0.8), dp * CFrame.new(sx * 1.6, 2.5, 2.6) * CFrame.Angles(math.rad(-20), 0, 0), bone, M.Limestone, nc)
		box(f, V(0.5, 2.6, 0.5), dp * CFrame.new(sx * 1.4, 8.6, -7) * CFrame.Angles(math.rad(50), 0, 0), bone, M.Limestone, nc)
	end
	local dl = P(V(1, 1, 1), -8, 3, 0, bone, M.Limestone, { Transparency = 1, CanCollide = false })
	label(dl, "🦕 A real-size dinosaur skeleton (155 million years old!)", 13, C(255, 240, 200), 16, 2.2)

	-- SHOPS (made-up names)
	local names = { "STARLIGHT FASHION", "GOLDEN SOUK JEWELS", "TOY PLANET", "GADGET GALAXY", "SWEET DATES CO.", "SPORTY STEPS", "BOOK OASIS", "PERFUME PALACE", "PIXEL GAMES", "CANDY DUNES", "SUNNY SHADES" }
	local spots = {
		{ -99, -30, -90 }, { -99, 2, -90 }, { 99, -30, 90 }, { 99, 2, 90 },
		{ -15, 46.2, 0 }, { 12, 46.2, 0 }, { 85, 46.2, 0 },
		{ -75, -46.2, 180 }, { -48, -46.2, 180 }, { -24, -46.2, 180 }, { 24, -46.2, 180 },
	}
	for i, sp in ipairs(spots) do
		local cf = mc * CFrame.new(sp[1], 6.4, sp[2]) * CFrame.Angles(0, math.rad(sp[3]), 0)
		local col = Color3.fromHSV((i * 0.11) % 1, 0.45, 0.85)
		box(f, V(22, 11, 0.6), cf, col, SMOOTH)
		box(f, V(7, 8, 0.4), cf * CFrame.new(-6, -1.5, -0.4), C(30, 30, 34), SMOOTH, nc)
		box(f, V(11, 6.5, 0.3), cf * CFrame.new(4.5, -1.2, -0.4), C(170, 200, 215), M.Glass, { Transparency = 0.3 })
		for k = 0, 2 do
			box(f, V(1.6, 1.6 + k * 0.6, 0.8), cf * CFrame.new(1.5 + k * 3, -3.6 + k * 0.3, -1.1), Color3.fromHSV((i * 0.11 + k * 0.2) % 1, 0.6, 0.9), SMOOTH, nc)
		end
		sign(f, names[i], cf * CFrame.new(0, 4.3, -0.4), V(19, 1.8, 0.2), C(30, 30, 34), col:Lerp(C(255, 255, 255), 0.5))
	end

	-- FOOD COURT: tables with real seats (same menu as the Arabian restaurants) and a snack counter
	local tables = 0
	for _, tx in ipairs({ -82, -68, -54 }) do
		for _, tz in ipairs({ -34, -20 }) do
			tables += 1
			local tp = W(tx, 0.9, tz)
			vcyl(f, 3, 0.5, tp + V(0, 1.5, 0), C(60, 60, 64), M.Metal)
			vcyl(f, 0.3, 4, tp + V(0, 3.05, 0), C(240, 240, 240), M.Marble)
			for k = 1, 4 do
				local a = (k - 1) * math.pi / 2
				local cp = tp + V(math.sin(a) * 2.9, 0, math.cos(a) * 2.9)
				local cf = CFrame.lookAt(cp + V(0, 0.8, 0), tp + V(0, 0.8, 0))
				if (tables + k) % 5 == 0 then
					box(f, V(1.6, 1.6, 1.6), cf, C(212, 175, 55), M.Fabric)
					WB.diner(z.id, f, cf * CFrame.new(0, 0.8, 0), tp.Y + 3.2, 2.2, WB.DUBAI_DISHES[(tables + k) % #WB.DUBAI_DISHES + 1])
				else
					WB.dineSeat(f, cf, V(1.6, 1.6, 1.6), C(212, 175, 55), M.Fabric, "dubaidine", "Food Court · Dubai Grand Mall", 2.45, 2.2)
				end
			end
		end
	end
	local fl = P(V(1, 1, 1), -68, 6, -27, C(0, 0, 0), M.Wood, { Transparency = 1, CanCollide = false })
	label(fl, "🍽️ FOOD COURT · sit down to order", 2, C(255, 225, 150), 12, 2)
	pcall(snackStand, f, W(-92, 0.9, -8), W(-60, 0.9, -8), "dubai")
	-- shoppers
	for k = 0, 4 do
		addPerson({ zone = z.id, path = { W(-90 + k * 8, 0.9, -2), W(40, 0.9, -2 + k), W(40, 0.9, 22), W(-90 + k * 8, 0.9, 22) } })
	end
	for k = 0, 3 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(W(-80 + k * 12, 0.9, 24), W(-80 + k * 12, 0.9, 40)), wave = k == 1, photographer = k == 2 })
	end
end

-- BURJ LAKE and the DANCING FOUNTAIN: rows of water jets that leap up in a show every few minutes
WB.dubaiFountain = function(z)
	local o = z.origin
	local f = folder("Dancing Fountain", z.folder)
	waterRect(z, -230, -320, -112, -150)
	local row = 0
	for _, rz in ipairs({ -275, -235, -195 }) do
		row += 1
		for k = 0, 14 do
			local x = -218 + k * 6.6
			local zz = rz + math.sin(k / 14 * math.pi * 2 + row) * 8
			local base = o + V(x, -0.4, zz)
			local jet = vcyl(f, 0.6, 1.4, base + V(0, 0.3, 0), C(235, 245, 255), M.SmoothPlastic, { Transparency = 0.25, CanCollide = false, CanQuery = false, CanTouch = false })
			jet.Name = "Jet"
			jet:SetAttribute("Base", base)
			jet:SetAttribute("Row", row)
			jet:SetAttribute("Idx", k)
			CollectionService:AddTag(jet, "FountainJet")
		end
	end
	f:SetAttribute("Center", o + V(-171, 0, -235))
	CollectionService:AddTag(f, "DancingFountain")
	local lbl = box(f, V(1, 1, 1), CFrame.new(o + V(-236, 4, -150)), C(0, 0, 0), M.Metal, { Transparency = 1, CanCollide = false })
	label(lbl, "⛲ THE DANCING FOUNTAIN · a show every few minutes!", 3, C(200, 240, 255), 16, 2.4)
end

-- MUSEUM OF THE FUTURE: the silver ring-shaped building covered in Arabic writing (the writing is the windows),
-- on a green hill, with a hall of future things inside: a space station, a seed library, robots and a flying taxi.
WB.dubaiMOTF = function(z)
	local o = z.origin
	local f = folder("Museum of the Future", z.folder)
	local nc = { CanCollide = false }
	local c = o + V(190, 0, -292)
	local silver, ink = C(206, 210, 216), C(30, 40, 52)
	-- the green hill
	box(f, V(110, 8, 40), CFrame.new(c + V(0, 4, 0)), C(90, 150, 70), M.Grass)
	for _, sx in ipairs({ -1, 1 }) do
		wedge(f, V(40, 8, 14), CFrame.new(c + V(sx * 62, 4, 0)) * CFrame.Angles(0, sx > 0 and -math.pi / 2 or math.pi / 2, 0), C(90, 150, 70), M.Grass)
	end
	-- the ring (an oval torus), made of curved segments
	local A, B, D = 36, 26, 24
	local cy = 38.5
	local N = 40
	local function pt(t)
		return c + V(A * math.cos(t), cy + B * math.sin(t), 0)
	end
	for i = 0, N - 1 do
		local t0, t1 = i / N * math.pi * 2, (i + 1) / N * math.pi * 2
		local tm = (t0 + t1) / 2
		local p0, p1 = pt(t0), pt(t1)
		local mid = pt(tm)
		local T = (p1 - p0).Unit
		local Nrm = V(B * math.cos(tm), A * math.sin(tm), 0).Unit
		local L = (p1 - p0).Magnitude + 1.2
		local th = 13 + 5 * math.max(0, -math.sin(tm)) -- thicker at the bottom
		local cf = CFrame.fromMatrix(mid, T, Nrm)
		box(f, V(L, th, D * 0.7), cf, silver, M.Metal, { Reflectance = 0.25 })
		for _, s in ipairs({ -1, 1 }) do
			box(f, V(L, th * 0.74, D * 0.12), cf * CFrame.new(0, 0, s * D * 0.41), silver, M.Metal, { Reflectance = 0.25 })
			box(f, V(L, th * 0.42, D * 0.06), cf * CFrame.new(0, 0, s * D * 0.5), silver, M.Metal, { Reflectance = 0.25 })
			-- the Arabic writing: dark flowing strokes (they are the windows)
			for k = 1, 2 do
				local u = rng:NextNumber(-L * 0.35, L * 0.35)
				local v = rng:NextNumber(-th * 0.17, th * 0.17)
				box(f, V(rng:NextNumber(2, 4.5), 0.45, 0.2), cf * CFrame.new(u, v, s * (D * 0.53 + 0.06)) * CFrame.Angles(0, 0, rng:NextNumber(-0.9, 0.9)), ink, M.Glass, nc)
			end
			box(f, V(0.5, rng:NextNumber(1.2, 2.2), 0.2), cf * CFrame.new(rng:NextNumber(-L * 0.3, L * 0.3), 0, s * (D * 0.53 + 0.07)), ink, M.Glass, nc)
		end
		box(f, V(rng:NextNumber(2, 4), 0.4, D * 0.5), cf * CFrame.new(rng:NextNumber(-L * 0.3, L * 0.3), th / 2 + 0.05, 0), ink, M.Glass, nc)
	end
	-- the entrance hall of future things (in front of the hill)
	local hc = CFrame.lookAt(c + V(0, 0.6, 40), c + V(0, 0.6, 100)) -- doors face the road (+Z)
	WB.lonHall(f, hc, 80, 36, 12, C(230, 232, 236), M.SmoothPlastic, 12, 9, { floor = C(30, 32, 40), roof = C(210, 214, 220) })
	sign(f, "MUSEUM OF THE FUTURE", hc * CFrame.new(0, 14.5, -18.4), V(40, 3, 0.4), C(25, 28, 36), C(200, 230, 255))
	local function H(size, x, y, zz, col, mat, extra)
		return box(f, size, hc * CFrame.new(x, y, zz), col, mat, extra)
	end
	-- SPACE STATION window: Earth seen from orbit
	H(V(18, 10, 0.6), -28, 5.6, 17.2, C(15, 15, 25), M.SmoothPlastic)
	local earthPos = (hc * CFrame.new(-28, 5.6, 19)).Position
	ball(f, 8, earthPos, C(40, 90, 180), M.SmoothPlastic, nc)
	ball(f, 8.1, earthPos + V(0.4, 0.6, 0), C(240, 240, 240), M.SmoothPlastic, { CanCollide = false, Transparency = 0.6 })
	for k = 0, 10 do
		ball(f, 0.25, (hc * CFrame.new(-36 + k * 1.6, 2 + (k * 37 % 9), 16.8)).Position, C(255, 255, 255), M.Neon, nc)
	end
	sign(f, "🚀 SPACE STATION · YEAR 2071", hc * CFrame.new(-28, 11.4, 16.8) * CFrame.Angles(0, math.pi, 0), V(14, 1.2, 0.2), C(15, 15, 25), C(160, 220, 255))
	-- THE SEED LIBRARY: glowing glass columns full of seeds from every plant and animal
	for k = 0, 9 do
		local x = -8 + (k % 5) * 5
		local zz = (k < 5) and -4 or 6
		local colp = (hc * CFrame.new(x, 4.8, zz)).Position
		vcyl(f, 8, 1.6, colp, C(170, 220, 255), M.Glass, { Transparency = 0.4 })
		for j = 0, 3 do
			ball(f, 0.45, colp + V(0, -3 + j * 2, 0), Color3.fromHSV((k * 0.1 + j * 0.25) % 1, 0.6, 1), M.Neon, nc)
		end
	end
	sign(f, "🌱 THE SEED LIBRARY · saving every living thing", hc * CFrame.new(2, 10.6, 13.2) * CFrame.Angles(0, math.pi, 0), V(18, 1.2, 0.2), C(15, 30, 25), C(160, 255, 200))
	-- a friendly robot and a flying taxi
	local rp = hc * CFrame.new(26, 0.3, 6)
	box(f, V(3, 3.4, 2), rp * CFrame.new(0, 4.6, 0), C(240, 240, 245), SMOOTH)
	box(f, V(2.2, 1.8, 1.8), rp * CFrame.new(0, 7.3, 0), C(240, 240, 245), SMOOTH)
	for _, sx in ipairs({ -0.5, 0.5 }) do
		ball(f, 0.5, (rp * CFrame.new(sx, 7.4, -0.95)).Position, C(80, 200, 255), M.Neon, nc)
		box(f, V(0.7, 2.8, 0.7), rp * CFrame.new(sx * 4.2, 4.4, 0), C(200, 205, 215), M.Metal)
		box(f, V(0.9, 2.8, 0.9), rp * CFrame.new(sx * 1.6, 1.4, 0), C(200, 205, 215), M.Metal)
	end
	local tp = hc * CFrame.new(30, 0.3, -8)
	box(f, V(6, 2.6, 9), tp * CFrame.new(0, 3.2, 0), C(250, 250, 252), SMOOTH)
	box(f, V(5.4, 1.6, 4), tp * CFrame.new(0, 5, -1), C(40, 60, 90), M.Glass, { Transparency = 0.2 })
	for _, q in ipairs({ { -4.6, -4.6 }, { 4.6, -4.6 }, { -4.6, 4.6 }, { 4.6, 4.6 } }) do
		vcyl(f, 0.3, 4, (tp * CFrame.new(q[1], 4.8, q[2])).Position, C(60, 60, 64), M.Metal)
		box(f, V(1.6, 0.4, 0.4), tp * CFrame.new(q[1] * 0.75, 4.5, q[2] * 0.75), C(200, 200, 205), M.Metal)
	end
	box(f, V(8, 1, 11), tp * CFrame.new(0, 0.5, 0), C(60, 200, 255), M.Neon)
	local tl = box(f, V(1, 1, 1), tp * CFrame.new(0, 8, 0), C(0, 0, 0), SMOOTH, { Transparency = 1, CanCollide = false })
	label(tl, "🚁 Flying taxi · Tomorrow, today!", 1, C(200, 240, 255), 10, 1.8)
	for k = 0, 2 do
		addPerson({ zone = z.id, cf = CFrame.lookAt((hc * CFrame.new(-26 + k * 4, 0.3, 10)).Position, earthPos), wave = k == 1, photographer = k == 0 })
	end
	addPerson({ zone = z.id, path = { (hc * CFrame.new(-30, 0.3, -12)).Position, (hc * CFrame.new(30, 0.3, -12)).Position } })
	-- palms on the green hill
	for _, x in ipairs({ -52, -46, 46, 52 }) do
		palm(f, c + V(x, 8, (x > 0) and 14 or -14))
	end
end

-- a big wheel whose rim turns on each player's screen (tag "FunWheel"; DubaiFX spins it)
WB.funWheel = function(parent, hub, R, n, legSpread, colors, groundY0)
	local f = folder("Big Wheel", parent)
	local steel = C(235, 235, 240)
	local wm = Instance.new("Model")
	wm.Name = "Wheel"
	for k = 0, 35 do
		local a = k * math.pi / 18
		local p0 = hub + V(math.cos(a) * R, math.sin(a) * R, 0)
		local p1 = hub + V(math.cos(a + math.pi / 18) * R, math.sin(a + math.pi / 18) * R, 0)
		box(wm, V(0.9, 0.9, (p1 - p0).Magnitude + 0.3), CFrame.lookAt((p0 + p1) / 2, p1), steel, M.Metal)
		if k % 3 == 0 then
			box(wm, V(0.35, 0.35, R), CFrame.lookAt(hub + (p0 - hub) / 2, p0), steel, M.Metal)
			ball(wm, 0.8, p0, colors[(k / 3) % #colors + 1], M.Neon, { CanCollide = false })
		end
	end
	local hubDisc = vcyl(wm, 3, 4, hub, C(200, 40, 60), M.Metal)
	hubDisc.CFrame = CFrame.new(hub) * CFrame.Angles(0, math.rad(90), 0)
	wm.Parent = f
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local foot = V(hub.X + sx * legSpread, groundY0, hub.Z + sz * 4)
			local p = hub + V(0, 0, sz * 4)
			box(f, V(1.2, 1.2, (p - foot).Magnitude), CFrame.lookAt((p + foot) / 2, p), C(200, 200, 210), M.Metal)
		end
	end
	for i = 1, n do
		local a = (i - 1) / n * math.pi * 2
		local cen = hub + V(math.cos(a) * (R + 2.2), math.sin(a) * (R + 2.2), 0)
		local pod = Instance.new("Model")
		pod.Name = "Pod" .. i
		local col = colors[i % #colors + 1]
		box(pod, V(3.4, 3, 3.4), CFrame.new(cen + V(0, -0.6, 0)), col, SMOOTH)
		box(pod, V(3.6, 0.4, 3.6), CFrame.new(cen + V(0, 1.1, 0)), C(245, 245, 245), SMOOTH)
		box(pod, V(0.3, 1.6, 0.3), CFrame.new(cen + V(0, 2, 0)), C(200, 200, 210), M.Metal)
		pod:SetAttribute("Angle", a)
		pod:SetAttribute("Center", cen)
		pod.Parent = f
	end
	f:SetAttribute("Hub", hub)
	f:SetAttribute("PodR", R + 2.2)
	CollectionService:AddTag(f, "FunWheel")
	return f
end

-- WORLD VILLAGE (made-up name): a big outdoor fair with a pavilion for each part of the world, food stalls,
-- a lake, a giant wheel, a carousel and lights everywhere.
WB.dubaiVillage = function(z)
	local o = z.origin
	local f = folder("World Village", z.folder)
	local nc = { CanCollide = false }
	local c = o + V(-380, 0, 645)
	box(f, V(360, 0.3, 290), CFrame.new(c + V(0, LIFT + 0.15, 0)), C(205, 190, 165), M.Pavement, nc)
	-- the entrance gate (south)
	local gp = c + V(0, 0, -145)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(8, 26, 8), CFrame.new(gp + V(sx * 16, 13, 0)), C(150, 60, 120), M.SmoothPlastic)
		ball(f, 9, gp + V(sx * 16, 28, 0), C(212, 175, 55), M.Metal)
	end
	box(f, V(40, 6, 6), CFrame.new(gp + V(0, 23, 0)), C(60, 30, 100), M.SmoothPlastic)
	sign(f, "🌍 WORLD VILLAGE", CFrame.lookAt(gp + V(0, 23, -3.2), gp + V(0, 23, -40)), V(30, 4, 0.3), C(60, 30, 100), C(255, 220, 120))
	for x = -18, 18, 3 do
		ball(f, 0.8, gp + V(x, 26.6, -3), Color3.fromHSV((x + 18) / 36, 0.7, 1), M.Neon, nc)
	end
	-- the lake in the middle
	box(f, V(90, 0.4, 70), CFrame.new(c + V(0, LIFT + 0.35, 10)), C(40, 120, 160), M.Glass, { Transparency = 0.15, Reflectance = 0.2, CanCollide = false })
	box(f, V(94, 1, 74), CFrame.new(c + V(0, LIFT, 10)), C(220, 210, 190), M.Limestone)
	for k = 0, 5 do
		vcyl(f, 8, 1, c + V(-30 + k * 12, 4, 10), C(220, 240, 255), M.ForceField, nc)
	end
	-- the pavilions round the lake: each one in the style of its land
	local pav = {
		{ "INDIA", V(-130, 0, -70), function(p, cf)
			box(f, V(30, 14, 14), cf * CFrame.new(0, 7, 0), C(245, 240, 230), M.Marble)
			ball(f, 12, (cf * CFrame.new(0, 16, 0)).Position, C(245, 240, 230), M.Marble)
			for _, sx in ipairs({ -1, 1 }) do
				ball(f, 5, (cf * CFrame.new(sx * 11, 15.5, 0)).Position, C(255, 150, 40), M.Marble)
			end
		end },
		{ "CHINA", V(-130, 0, 0), function(p, cf)
			box(f, V(30, 12, 14), cf * CFrame.new(0, 6, 0), C(190, 30, 30), SMOOTH)
			for k = 0, 2 do
				box(f, V(34 - k * 8, 1, 18 - k * 4), cf * CFrame.new(0, 12.5 + k * 3.4, 0), C(212, 175, 55), M.Metal)
				box(f, V(28 - k * 8, 2.4, 14 - k * 4), cf * CFrame.new(0, 14.2 + k * 3.4, 0), C(190, 30, 30), SMOOTH)
			end
		end },
		{ "EGYPT", V(-130, 0, 70), function(p, cf)
			box(f, V(30, 12, 14), cf * CFrame.new(0, 6, 0), C(214, 186, 130), M.Sandstone)
			for k = 0, 4 do
				box(f, V(14 - k * 3, 2.4, 10 - k * 2), cf * CFrame.new(0, 13.2 + k * 2.4, 0), C(214, 186, 130), M.Sandstone)
			end
			for _, sx in ipairs({ -1, 1 }) do
				box(f, V(2, 18, 2), cf * CFrame.new(sx * 17, 9, -4), C(200, 170, 120), M.Sandstone)
			end
		end },
		{ "TURKEY", V(130, 0, -70), function(p, cf)
			box(f, V(30, 12, 14), cf * CFrame.new(0, 6, 0), C(235, 235, 240), M.Marble)
			ball(f, 13, (cf * CFrame.new(0, 13, 0)).Position, C(70, 110, 170), M.Slate)
			vcyl(f, 26, 2, (cf * CFrame.new(16, 13, 0)).Position, C(235, 235, 240), M.Marble)
			vcyl(f, 4, 1.2, (cf * CFrame.new(16, 28, 0)).Position, C(70, 110, 170), M.Slate)
		end },
		{ "JAPAN", V(130, 0, 0), function(p, cf)
			box(f, V(30, 10, 14), cf * CFrame.new(0, 5, 0), C(240, 236, 228), SMOOTH)
			wedge(f, V(34, 5, 9), cf * CFrame.new(0, 12.5, -4.5) * CFrame.Angles(0, math.pi, 0), C(50, 50, 55), M.Slate)
			wedge(f, V(34, 5, 9), cf * CFrame.new(0, 12.5, 4.5), C(50, 50, 55), M.Slate)
			for _, sx in ipairs({ -1, 1 }) do
				box(f, V(1.4, 14, 1.4), cf * CFrame.new(sx * 8, 7, -10), C(200, 40, 30), SMOOTH)
			end
			box(f, V(22, 1.4, 1.6), cf * CFrame.new(0, 14, -10), C(200, 40, 30), SMOOTH)
			box(f, V(19, 1, 1.4), cf * CFrame.new(0, 11.6, -10), C(200, 40, 30), SMOOTH)
		end },
		{ "MOROCCO", V(130, 0, 70), function(p, cf)
			box(f, V(30, 13, 14), cf * CFrame.new(0, 6.5, 0), C(230, 140, 90), M.Sandstone)
			box(f, V(10, 10, 0.6), cf * CFrame.new(0, 5, -7.2), C(30, 120, 110), M.Glass)
			for x = -14, 14, 2 do
				box(f, V(1.4, 1.4, 14.2), cf * CFrame.new(x, 13.7, 0), C(230, 140, 90), M.Sandstone)
			end
		end },
		{ "THAILAND", V(-60, 0, 105), function(p, cf)
			box(f, V(30, 10, 14), cf * CFrame.new(0, 5, 0), C(170, 30, 40), SMOOTH)
			for k = 0, 2 do
				wedge(f, V(28 - k * 7, 4, 6), cf * CFrame.new(0, 12 + k * 3.6, -3), C(212, 175, 55), M.Metal)
				wedge(f, V(28 - k * 7, 4, 6), cf * CFrame.new(0, 12 + k * 3.6, 3) * CFrame.Angles(0, math.pi, 0), C(212, 175, 55), M.Metal)
			end
		end },
		{ "AFRICA", V(60, 0, 105), function(p, cf)
			box(f, V(30, 9, 14), cf * CFrame.new(0, 4.5, 0), C(180, 110, 60), M.Ground)
			for _, sx in ipairs({ -10, 0, 10 }) do
				for k = 0, 3 do
					vcyl(f, 1.4, 8 - k * 2, (cf * CFrame.new(sx, 9.7 + k * 1.4, 0)).Position, C(200, 170, 90), M.Grass)
				end
			end
		end },
	}
	for i, pv in ipairs(pav) do
		local p = c + pv[2]
		local cf = CFrame.lookAt(p, V(c.X, p.Y, c.Z + 10))
		pv[3](p, cf)
		sign(f, pv[1], cf * CFrame.new(0, 3.5, -7.3), V(14, 2.4, 0.3), C(30, 30, 40), C(255, 230, 150))
		-- two stalls in front of each pavilion
		for _, sx in ipairs({ -8, 8 }) do
			local sp = cf * CFrame.new(sx, 0, -13)
			box(f, V(6, 3, 2.4), sp * CFrame.new(0, 1.5, 0), C(120, 80, 50), M.Wood)
			box(f, V(7, 0.3, 4), sp * CFrame.new(0, 6, 0.4), Color3.fromHSV((i * 0.13 + sx * 0.01) % 1, 0.6, 0.9), M.Fabric, nc)
			for _, q in ipairs({ -3, 3 }) do
				box(f, V(0.3, 6, 0.3), sp * CFrame.new(q, 3, 1.4), C(90, 90, 95), M.Metal, nc)
			end
			for k = 0, 3 do
				ball(f, 0.8, (sp * CFrame.new(-2.2 + k * 1.5, 3.4, 0)).Position, Color3.fromHSV((i * 0.17 + k * 0.23) % 1, 0.6, 0.9), SMOOTH, nc)
			end
		end
		addPerson({ zone = z.id, cf = cf * CFrame.new(-8, 0, -11), wave = i % 2 == 0 })
	end
	-- food from all over the world (snack stalls)
	pcall(snackStand, f, c + V(-40, 0, -95), c + V(-40, 0, -60), "worldvillage")
	pcall(snackStand, f, c + V(40, 0, -95), c + V(40, 0, -60), "worldvillage")
	-- the fair: a giant wheel, a carousel and strings of lights
	WB.funWheel(f, c + V(150, 40, 120), 32, 16, 18, { C(255, 70, 120), C(80, 200, 255), C(255, 210, 60), C(120, 255, 140) }, c.Y)
	local cp = c + V(-150, 0, 120)
	vcyl(f, 1.2, 22, cp + V(0, 0.6, 0), C(240, 230, 220), M.Marble)
	vcyl(f, 12, 2, cp + V(0, 7, 0), C(212, 175, 55), M.Metal)
	for k = 0, 7 do
		local h = k * math.pi / 4
		box(f, V(2.6, 0.5, 2.6), CFrame.new(cp + V(0, 13.4, 0)) * CFrame.Angles(0, h, 0) * CFrame.new(0, 0, -10) * CFrame.Angles(math.rad(-12), 0, 0), Color3.fromHSV(k / 8, 0.6, 1), M.Fabric)
		local hp = cp + V(math.sin(h) * 8, 0, math.cos(h) * 8)
		box(f, V(0.2, 11, 0.2), CFrame.new(hp + V(0, 6.5, 0)), C(212, 175, 55), M.Metal, nc)
		box(f, V(1.2, 2.2, 3), CFrame.lookAt(hp + V(0, 3.2, 0), hp + V(math.cos(h), 3.2, -math.sin(h))), C(250, 250, 250), SMOOTH)
		ball(f, 1, hp + V(0, 4.4, 0) + V(math.cos(h), 0, -math.sin(h)) * 1.4, C(250, 250, 250), SMOOTH)
	end
	vcyl(f, 1, 22, cp + V(0, 13, 0), C(200, 40, 60), M.Fabric)
	local cl = box(f, V(1, 1, 1), CFrame.new(cp + V(0, 16, 0)), C(0, 0, 0), M.Metal, { Transparency = 1, CanCollide = false })
	label(cl, "🎠 Carousel", 2, C(255, 230, 150), 8, 1.8)
	for x = -170, 170, 34 do
		for _, zz in ipairs({ -120, 140 }) do
			for k = 0, 5 do
				ball(f, 0.7, c + V(x + k * 5.6, 9 - math.sin(k / 5 * math.pi) * 1.5, zz), Color3.fromHSV(((x + k * 6) / 340 + 0.5) % 1, 0.7, 1), M.Neon, nc)
			end
			vcyl(f, 10, 0.5, c + V(x, 5, zz), C(80, 80, 90), M.Metal)
		end
	end
	for k = 0, 5 do
		local a = k / 6 * math.pi * 2
		local r = 70
		addPerson({ zone = z.id, path = { c + V(math.cos(a) * r, 0, 10 + math.sin(a) * r * 0.75), c + V(math.cos(a + 1.2) * r, 0, 10 + math.sin(a + 1.2) * r * 0.75), c + V(math.cos(a + 2.4) * r, 0, 10 + math.sin(a + 2.4) * r * 0.75) } })
	end
end

-- DUBAI BLOSSOM GARDEN (made-up name): millions of flowers: heart-shaped arches, a flower castle, a flower
-- jumbo jet, an umbrella tunnel, a flower clock and long stripes of flower beds.
WB.dubaiGarden = function(z)
	local o = z.origin
	local f = folder("Blossom Garden", z.folder)
	local nc = { CanCollide = false }
	local c = o + V(-10, 0, 645)
	local FL = { C(240, 60, 110), C(255, 140, 180), C(250, 210, 40), C(255, 120, 40), C(180, 80, 200), C(250, 250, 250), C(230, 40, 50) }
	box(f, V(300, 0.3, 290), CFrame.new(c + V(0, LIFT + 0.15, 0)), C(110, 160, 70), M.Grass, nc)
	-- flower bed stripes
	for i = 0, 13 do
		local x = -140 + i * 20
		for j, zz in ipairs(x == 0 and { 110 } or { -110, 110 }) do
			box(f, V(14, 1, 40), CFrame.new(c + V(x, 0.6, zz)), FL[(i + j) % #FL + 1], M.LeafyGrass)
			box(f, V(4, 1.2, 40), CFrame.new(c + V(x, 0.7, zz)), FL[(i + j + 3) % #FL + 1], M.LeafyGrass)
		end
	end
	-- gate
	local gp = c + V(0, 0, -145)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(6, 16, 6), CFrame.new(gp + V(sx * 12, 8, 0)), FL[1], M.LeafyGrass)
		ball(f, 7, gp + V(sx * 12, 17, 0), FL[3], M.LeafyGrass)
	end
	box(f, V(30, 4, 5), CFrame.new(gp + V(0, 15, 0)), FL[2], M.LeafyGrass)
	sign(f, "🌸 DUBAI BLOSSOM GARDEN", CFrame.lookAt(gp + V(0, 15, -2.7), gp + V(0, 15, -40)), V(26, 3, 0.3), C(140, 30, 80), C(255, 240, 250))
	-- HEART ARCHES you walk through (a tunnel of hearts covered in flowers)
	for a = 0, 5 do
		local hz = -112 + a * 9
		local col = FL[a % 2 + 1]
		local pts = {}
		for k = 0, 20 do
			local t = k / 20 * math.pi * 2
			local hx = 16 * math.sin(t) ^ 3
			local hy = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
			pts[k] = c + V(hx * 0.55, 9.5 + hy * 0.55, hz)
		end
		for k = 0, 19 do
			local p0, p1 = pts[k], pts[k + 1]
			if (p0.Y > 1 or p1.Y > 1) and not (math.abs(p0.X - c.X) < 3 and p0.Y < 4) then
				box(f, V(1.8, 1.8, (p1 - p0).Magnitude + 0.6), CFrame.lookAt((p0 + p1) / 2, p1), col, M.LeafyGrass, nc)
			end
		end
	end
	-- THE FLOWER CASTLE
	local cp = c + V(-90, 0, 20)
	box(f, V(44, 16, 26), CFrame.new(cp + V(0, 8, 0)), FL[2], M.LeafyGrass)
	for k = 0, 5 do
		box(f, V(44.2, 1.6, 26.2), CFrame.new(cp + V(0, 2 + k * 2.6, 0)), FL[(k % 3) + 1], M.LeafyGrass)
	end
	for _, q in ipairs({ { -22, -13 }, { 22, -13 }, { -22, 13 }, { 22, 13 } }) do
		vcyl(f, 26, 8, cp + V(q[1], 13, q[2]), FL[6], M.LeafyGrass)
		for k = 0, 3 do
			vcyl(f, 2.4, 9 - k * 2.2, cp + V(q[1], 27.2 + k * 2.4, q[2]), FL[1], M.LeafyGrass)
		end
	end
	box(f, V(8, 10, 1), CFrame.new(cp + V(0, 5, -13.2)), C(90, 60, 40), M.Wood)
	-- THE FLOWER JUMBO JET (our own WH airline)
	local jet = airplane(f, CFrame.new(c + V(80, 4, 20)) * CFrame.Angles(0, math.rad(200), 0), C(250, 250, 250), 2.6, FL[7], FL[2])
	if jet then
		for _, p in ipairs(jet:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Material = M.LeafyGrass
			end
		end
		jet.Parent = f
	end
	local jl = box(f, V(1, 1, 1), CFrame.new(c + V(80, 24, 20)), C(0, 0, 0), M.Metal, { Transparency = 1, CanCollide = false })
	label(jl, "✈️ A jumbo jet covered in flowers!", 2, C(255, 240, 250), 12, 2)
	-- THE UMBRELLA TUNNEL
	for k = 0, 23 do
		local up = c + V(-4 + (k % 2) * 8, 11 + (k % 3) * 0.6, -60 + math.floor(k / 2) * 6)
		local u = vcyl(f, 0.3, 5, up, FL[k % #FL + 1], M.Fabric, nc)
		u.CFrame = CFrame.new(up) * CFrame.Angles(math.rad((k % 2) * 8 - 4), 0, math.rad(90 + (k % 3 - 1) * 8))
	end
	for _, sx in ipairs({ -9, 9 }) do
		box(f, V(0.4, 12, 0.4), CFrame.new(c + V(sx, 6, -60)), C(90, 90, 95), M.Metal)
		box(f, V(0.4, 12, 0.4), CFrame.new(c + V(sx, 6, 6)), C(90, 90, 95), M.Metal)
		box(f, V(0.2, 0.2, 66), CFrame.new(c + V(sx, 12, -27)), C(90, 90, 95), M.Metal, nc)
	end
	-- THE FLOWER CLOCK
	local fc = c + V(0, 0, 70)
	vcyl(f, 1.2, 30, fc + V(0, 0.6, 0), FL[3], M.LeafyGrass)
	for k = 0, 11 do
		local a = k * math.pi / 6
		ball(f, 2.4, fc + V(math.sin(a) * 12.5, 1.6, math.cos(a) * 12.5), FL[1], M.LeafyGrass, nc)
	end
	vcyl(f, 1.4, 8, fc + V(0, 1.4, 0), FL[6], M.LeafyGrass)
	box(f, V(1.2, 0.6, 10), CFrame.new(fc + V(0, 1.6, 5)), C(40, 120, 50), M.LeafyGrass, nc)
	box(f, V(7, 0.6, 1.2), CFrame.new(fc + V(3.5, 1.6, 0)), C(40, 120, 50), M.LeafyGrass, nc)
	-- flower butterflies on poles and a few fountains
	for k = 0, 3 do
		local bp = c + V(-60 + k * 40, 0, 120)
		vcyl(f, 8, 0.4, bp + V(0, 4, 0), C(60, 120, 60), M.Wood)
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(5, 4, 0.6), CFrame.new(bp + V(sx * 2.8, 9, 0)) * CFrame.Angles(0, 0, sx * 0.3), FL[(k + 2) % #FL + 1], M.LeafyGrass, nc)
			box(f, V(3.4, 2.6, 0.6), CFrame.new(bp + V(sx * 2.4, 6.4, 0)) * CFrame.Angles(0, 0, -sx * 0.4), FL[(k + 4) % #FL + 1], M.LeafyGrass, nc)
		end
	end
	for k = 0, 5 do
		addPerson({ zone = z.id, path = { c + V(-120 + k * 40, 0, -130), c + V(-120 + k * 40, 0, 130) } })
	end
	for k = 0, 3 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(c + V(-20 + k * 10, 0, -125), c + V(-20 + k * 10, 0, -100)), photographer = k == 1, wave = k == 2 })
	end
end

-- DESERT SAFARI: a Bedouin camp out in the dunes: tents and carpets, a campfire, camels to ride, a falcon,
-- a henna tent, a stage with a twirling Tanoura dancer, a barbecue dinner (sit down to order) and 4x4
-- jeeps for DUNE BASHING (a bumpy ride over the real dunes on your screen).
WB.dubaiSafari = function(z)
	local o = z.origin
	local f = folder("Desert Safari", z.folder)
	local nc = { CanCollide = false }
	local c = o + V(-1080, 0, 300)
	local tentC, rug = C(70, 50, 35), { C(150, 30, 40), C(180, 110, 40), C(40, 60, 110) }
	box(f, V(150, 0.3, 120), CFrame.new(c + V(0, LIFT + 0.12, 0)), C(214, 180, 128), M.Sand, nc)
	-- low wall of palm fronds around the camp
	for k = 0, 31 do
		local a = k / 32 * math.pi * 2
		if math.abs(math.sin(a)) > 0.2 or math.cos(a) < 0 then
			local p = c + V(math.cos(a) * 72, 1.6, math.sin(a) * 58)
			box(f, V(14, 3.2, 1), CFrame.lookAt(p, c + V(0, 1.6, 0)) * CFrame.Angles(0, math.pi / 2, 0), C(150, 120, 70), M.Wood)
		end
	end
	-- tents round the edge (black goat-hair Bedouin tents)
	for k = 0, 5 do
		local a = (k + 0.5) / 6 * math.pi * 2
		local tp = c + V(math.cos(a) * 52, 0, math.sin(a) * 40)
		local cf = CFrame.lookAt(tp, V(c.X, tp.Y, c.Z))
		for _, sx in ipairs({ -1, 1 }) do
			wedge(f, V(14, 5, 5), cf * CFrame.new(0, 5.5, sx * 2.5) * CFrame.Angles(0, sx > 0 and math.pi or 0, 0), tentC, M.Fabric)
		end
		box(f, V(14, 3, 0.4), cf * CFrame.new(0, 1.5, 5), tentC, M.Fabric)
		for _, sx in ipairs({ -6.8, 6.8 }) do
			box(f, V(0.4, 3, 10), cf * CFrame.new(sx, 1.5, 0), tentC, M.Fabric)
		end
		box(f, V(13, 0.2, 9), cf * CFrame.new(0, 0.3, 0), rug[k % 3 + 1], M.Fabric, nc)
	end
	-- the barbecue dinner: low tables on carpets with floor cushions (real seats) round the stage
	local tables = 0
	for k = 0, 7 do
		local a = k / 8 * math.pi * 2
		local tp = c + V(math.cos(a) * 26, 0, math.sin(a) * 22)
		box(f, V(10, 0.2, 7), CFrame.new(tp + V(0, 0.35, 0)), rug[k % 3 + 1], M.Fabric, nc)
		vcyl(f, 1.1, 3.4, tp + V(0, 0.6, 0), C(120, 80, 45), M.Wood)
		tables += 1
		for j = 0, 3 do
			local b = j * math.pi / 2 + math.pi / 4
			local cp = tp + V(math.sin(b) * 2.6, 0, math.cos(b) * 2.6)
			local cf = CFrame.lookAt(cp + V(0, 0.35, 0), tp + V(0, 0.35, 0))
			if (tables + j) % 4 == 0 then
				box(f, V(1.9, 0.7, 1.9), cf, C(180, 60, 50), M.Fabric)
				WB.diner(z.id, f, cf * CFrame.new(0, 0.35, 0), tp.Y + 1.15, 1.6, WB.DUBAI_DISHES[(k + j) % #WB.DUBAI_DISHES + 1])
			else
				WB.dineSeat(f, cf, V(1.9, 0.7, 1.9), C(180, 60, 50), M.Fabric, "safari", "Desert Safari · BBQ dinner", 0.8, 1.6)
			end
		end
	end
	-- the stage with the Tanoura dancer (the colourful skirt spins on your screen)
	vcyl(f, 1.2, 16, c + V(0, 0.6, 0), C(120, 80, 45), M.WoodPlanks)
	local dancerCF = CFrame.lookAt(c + V(0, 1.2, 0), c + V(0, 1.2, 30))
	addPerson({ zone = z.id, cf = dancerCF })
	local skirt = Instance.new("Model")
	skirt.Name = "TanouraSkirt"
	for k = 0, 3 do
		local d = vcyl(skirt, 0.5, 3 + k * 1.3, c + V(0, 4.2 - k * 0.7, 0), Color3.fromHSV(k / 4, 0.75, 0.95), M.Fabric, nc)
		d.Name = "Ring"
	end
	skirt.Parent = f
	skirt:SetAttribute("Center", c + V(0, 3, 0))
	CollectionService:AddTag(skirt, "Tanoura")
	local sl = box(f, V(1, 1, 1), CFrame.new(c + V(0, 9, 0)), C(0, 0, 0), M.Metal, { Transparency = 1, CanCollide = false })
	label(sl, "💃 Tanoura dance show · sit down for the BBQ dinner!", 2, C(255, 225, 150), 16, 2.2)
	-- campfire
	local fp = c + V(40, 0, 0)
	for k = 0, 5 do
		box(f, V(0.6, 0.6, 3), CFrame.new(fp + V(0, 0.5, 0)) * CFrame.Angles(0, k * math.pi / 3, 0.2), C(80, 50, 30), M.Wood)
	end
	local fire = Instance.new("Fire")
	fire.Size, fire.Heat = 6, 8
	local fb = box(f, V(1, 1, 1), CFrame.new(fp + V(0, 1, 0)), C(255, 120, 30), M.Neon, nc)
	fire.Parent = fb
	local fl = Instance.new("PointLight")
	fl.Range, fl.Brightness, fl.Color = 26, 1.2, C(255, 160, 80)
	fl.Parent = fb
	-- camels to ride, a falconer with a falcon, the henna tent, sand boards
	for k = 0, 3 do
		camel(f, CFrame.new(c + V(90 + k * 7, 0, -10 - k * 8)) * CFrame.Angles(0, math.rad(-90 + k * 10), 0), true)
	end
	local fk = c + V(-30, 0, -40)
	addPerson({ zone = z.id, cf = CFrame.lookAt(fk, fk + V(0, 0, 10)), wave = true })
	box(f, V(1.2, 0.9, 1.6), CFrame.new(fk + V(1.6, 5.4, -0.2)), C(120, 85, 50), SMOOTH, nc)
	ball(f, 0.7, fk + V(1.6, 6.1, -0.8), C(140, 100, 60), SMOOTH, nc)
	box(f, V(0.3, 0.2, 0.4), CFrame.new(fk + V(1.6, 6, -1.3)), C(240, 200, 60), SMOOTH, nc)
	local flb = box(f, V(1, 1, 1), CFrame.new(fk + V(0, 8, 0)), C(0, 0, 0), M.Metal, { Transparency = 1, CanCollide = false })
	label(flb, "🦅 Meet the falcon", 1, C(255, 225, 150), 8, 1.6)
	local hp = c + V(30, 0, 40)
	box(f, V(10, 0.3, 8), CFrame.new(hp + V(0, 0.3, 0)), C(150, 30, 40), M.Fabric, nc)
	box(f, V(10, 0.3, 8), CFrame.new(hp + V(0, 7, 0)), C(240, 220, 180), M.Fabric)
	for _, q in ipairs({ { -4.6, -3.6 }, { 4.6, -3.6 }, { -4.6, 3.6 }, { 4.6, 3.6 } }) do
		box(f, V(0.3, 7, 0.3), CFrame.new(hp + V(q[1], 3.5, q[2])), C(120, 80, 45), M.Wood)
	end
	local hl = box(f, V(1, 1, 1), CFrame.new(hp + V(0, 4, 0)), C(0, 0, 0), M.Metal, { Transparency = 1, CanCollide = false })
	label(hl, "✋ Henna painting", 2, C(255, 225, 150), 8, 1.6)
	addPerson({ zone = z.id, cf = CFrame.lookAt(hp, hp + V(0, 0, -5)) })
	for k = 0, 2 do
		box(f, V(1.4, 0.2, 4.4), CFrame.new(c + V(-58, 1.6, -10 + k * 2)) * CFrame.Angles(0, 0, math.rad(70)), Color3.fromHSV(k / 3, 0.7, 0.9), SMOOTH)
	end
	-- the 4x4 jeeps and the dune bashing ride
	for k = 0, 2 do
		local jp = CFrame.lookAt(c + V(-85, 0, 10 + k * 10), c + V(-120, 0, 10 + k * 10))
		local col = ({ C(245, 245, 245), C(200, 60, 40), C(40, 40, 45) })[k + 1]
		box(f, V(5.4, 2.6, 10), jp * CFrame.new(0, 2.6, 0), col, SMOOTH)
		box(f, V(5, 2.2, 5.6), jp * CFrame.new(0, 4.9, 1), C(40, 50, 60), M.Glass, { Transparency = 0.2 })
		box(f, V(5, 0.3, 5.6), jp * CFrame.new(0, 6.1, 1), col, SMOOTH)
		box(f, V(4.6, 0.4, 4), jp * CFrame.new(0, 6.5, 1), C(40, 40, 40), M.Metal)
		for _, q in ipairs({ { -2.8, -3.2 }, { 2.8, -3.2 }, { -2.8, 3.2 }, { 2.8, 3.2 } }) do
			local w = vcyl(f, 1, 2.6, (jp * CFrame.new(q[1], 1.3, q[2])).Position, C(25, 25, 25), SMOOTH)
			w.CFrame = jp * CFrame.new(q[1], 1.3, q[2])
		end
		if k == 1 then
			local pp = box(f, V(1, 3, 1), jp * CFrame.new(3.4, 2.4, -2), col, SMOOTH, { Transparency = 1, CanCollide = false })
			prompt(pp, "Dune bashing ride! 🚙", "Desert Safari 4x4", "duneRide")
			label(pp, "🚙 DUNE BASHING · hold on tight!", 4, C(255, 225, 150), 12, 2)
		end
	end
	-- the ride's route over the dunes (zone-relative points; the jeep follows the sand up and down)
	local route = { V(-1165, 0, 320), V(-1300, 0, 360), V(-1400, 0, 220), V(-1420, 0, 20), V(-1330, 0, -160), V(-1180, 0, -240), V(-1020, 0, -150), V(-960, 0, 20), V(-1010, 0, 160), V(-1180, 0, 220), V(-1165, 0, 320) }
	local path = {}
	for i, p in ipairs(route) do
		path[i] = o + p
	end
	WB.duneRide = { path = path, arrive = CFrame.lookAt(c + V(-80, 3, 0), c + V(0, 3, 0)) }
	for k = 0, 3 do
		addPerson({ zone = z.id, path = { c + V(-40 + k * 20, 0, -30), c + V(-40 + k * 20, 0, 30) } })
	end
end

local function buildDubai(z)
	baseZone(z, M.Sand)
	local o = z.origin
	local f = z.folder
	local tp = o + V(0, 0, -222)
	WB.burj = megaBurj(f, tp)
	WB.skyCap = WB.skyCapsule(f, tp, WB.burj.deckY)
	-- plaza, gardens and a fountain lake around the tower
	box(f, V(64, 0.3, 62), CFrame.new(tp + V(64, 0.35, 50)), C(40, 120, 150), M.Glass, { Transparency = 0.2, Reflectance = 0.3, CanCollide = false })
	box(f, V(66, 1.2, 64), CFrame.new(tp + V(64, -0.2, 50)), C(220, 215, 200), M.Limestone)
	for x = 40, 88, 12 do
		vcyl(f, 10, 1, tp + V(x, 5, 50), C(220, 240, 255), M.ForceField, { CanCollide = false })
	end
	for _, p in ipairs({ V(-40, 0, 90), V(-70, 0, 60), V(-85, 0, 20), V(40, 0, 95), V(95, 0, 10) }) do
		palm(f, tp + p)
	end
	-- DESERT all around (seen from the Sky Deck): flat sand + rolling dunes
	fillRect(z, -1500, -1500, -800, 1500, M.Sand)
	fillRect(z, -800, -1500, 330, -800, M.Sand)
	fillRect(z, -800, 800, 330, 1500, M.Sand)
	local hwy = CFrame.new(V(-560, 0, -1050)) * CFrame.Angles(0, math.rad(-35), 0)
	local function desertOk(x, zz)
		if x > 150 or math.max(math.abs(x), math.abs(zz)) < 830 then
			return false
		end
		if x > -1260 and x < -880 and zz > 150 and zz < 460 then
			return false -- the desert safari camp
		end
		local lp = hwy:PointToObjectSpace(V(x, 0, zz))
		return not (math.abs(lp.X) < 110 and math.abs(lp.Z) < 500)
	end
	dunefield(z, -1450, -1450, 250, 1450, 75, M.Sand, desertOk, 0.5)
	-- desert highway leading out of the city, with towers along it
	box(f, V(36, 0.4, 900), CFrame.new(o + V(-560, LIFT - 0.15, -1050)) * CFrame.Angles(0, math.rad(-35), 0), C(48, 48, 52), M.Asphalt, { CanCollide = false })
	for k = 1, 9 do
		local hcf = CFrame.new(o + V(-560, 0, -1050)) * CFrame.Angles(0, math.rad(-35), 0) * CFrame.new(((k % 2) * 2 - 1) * 48, 0, -380 + k * 80)
		glassTower(f, hcf, rng:NextNumber(26, 38), rng:NextNumber(26, 38), rng:NextInteger(14, 32) * FLOOR, { glass = pick(STYLES.dubai.glassColors), frame = C(220, 220, 225) })
	end

	local hp = o + V(220, 0, -80)
	wedge(f, V(16, 120, 60), CFrame.new(hp + V(0, 60, 0)), C(245, 245, 250), M.Fabric)
	box(f, V(4, 124, 4), CFrame.new(hp + V(0, 62, 32)), C(200, 200, 210), M.Metal)
	for zz = -330, 100, 36 do
		if zz < -240 or zz > -180 then
			palm(f, o + V(282, 0, zz))
		end
	end
	cityGrid(z, {
		style = "dubai",
		reserved = { R(-104, -330, 104, -123, M.Grass), R(196, -120, 244, -40), R(262, -900, 900, 124, M.Sand),
			R(-345, -455, -104, -123), R(112, -318, 262, -232, M.Grass) }, -- the Grand Mall + Burj Lake, the Museum of the Future
		noSkyline = { R(-140, -420, 140, -100) },
		trafficLines = 7,
		outer = 700,
		skylineDensity = 0.7,
		walkers = 9,
	})
	-- the sea (after the city ground, so pavement/sand can't cover it), then the palm island on top
	waterRect(z, 330, 124, 1500, 1500, { "x1" })
	waterRect(z, 900, -1500, 1500, 124)
	waterRect(z, 300, -1500, 900, -900, { "x1" })
	waterRect(z, 300, -900, 900, 124, { "x1" })
	for _, b in ipairs({ "dubaiRestaurant", "dubaiFountain", "dubaiMall", "dubaiMOTF", "dubaiVillage", "dubaiGarden", "dubaiSafari" }) do
		local ok, err = pcall(WB[b], z)
		if not ok then
			warn("[WorldBuilder] Dubai " .. b .. ": " .. tostring(err))
		end
	end
	WB.downtown(z, tp)
	-- PALM ISLAND in the sea: trunk, fronds, crescent and a big resort hotel
	local pc = o + V(900, 0, 0)
	local function sandStrip(cf, w, l)
		pcall(function()
			Terrain:FillBlock(cf * CFrame.new(0, -2.5, 0), V(w, 6, l), M.Sand)
		end)
	end
	sandStrip(CFrame.new(o + V(525, 0, 0)) * CFrame.Angles(0, math.rad(90), 0), 34, 450) -- trunk from the beach
	sandStrip(CFrame.new(pc) * CFrame.Angles(0, math.rad(90), 0), 46, 300) -- spine
	for k = -7, 7 do
		if k ~= 0 then
			local side = k > 0 and 1 or -1
			local fx = pc.X - 120 + math.abs(k) * 30
			local len = 150 - math.abs(k) * 6
			local mid = CFrame.new(V(fx + 20, pc.Y, pc.Z + side * (len / 2 + 15)))
			sandStrip(mid * CFrame.Angles(0, math.rad(side * 18), 0), 14, len)
			-- villas + palms along each frond
			for v = 1, 3 do
				local vp = mid * CFrame.Angles(0, math.rad(side * 18), 0) * CFrame.new(0, 0, (v - 2) * len / 3.2)
				box(f, V(8, 5, 8), vp * CFrame.new(0, 3, 0), C(245, 240, 230), M.Concrete)
				box(f, V(5, 0.4, 4), vp * CFrame.new(-6, 0.6, 0), C(60, 170, 200), M.Glass)
			end
			palm(f, (mid * CFrame.new(0, 0, side * len * 0.45)).Position)
		end
	end
	-- crescent breakwater around the palm
	for i = 0, 22 do
		local a = math.rad(-100 + i * (200 / 22))
		local p = pc + V(math.cos(a) * 330, 0, math.sin(a) * 330)
		sandStrip(CFrame.lookAt(p, p + V(-math.sin(a), 0, math.cos(a))), 20, 52)
	end
	local hotel = pc + V(330, 0, 0)
	box(f, V(40, 80, 30), CFrame.new(hotel + V(0, 40, -40)), C(235, 200, 175), M.Concrete)
	box(f, V(40, 80, 30), CFrame.new(hotel + V(0, 40, 40)), C(235, 200, 175), M.Concrete)
	box(f, V(36, 20, 52), CFrame.new(hotel + V(0, 74, 0)), C(235, 200, 175), M.Concrete)
	box(f, V(41, 3, 120), CFrame.new(hotel + V(0, 85.5, 0)), C(212, 175, 55), M.Metal)

	desertScatter(z, -1450, -1450, 250, 1450, 170, desertOk)
	surf(z, 300, -860, 120, 1)
	boatDock(z, V(300, 0, -500), V(1, 0, 0))
	seaTraffic(z, {
		{ "cruise", V(1390, 0, -1300), V(1390, 0, 1300), 5 },
		{ "sail", V(480, 0, -1350), V(760, 0, -960), 3, { lateen = true, wood = true, hull = C(130, 90, 55), sail = C(240, 230, 210) } },
		{ "sail", V(520, 0, 1350), V(760, 0, 900), 3, { lateen = true, wood = true, hull = C(130, 90, 55), sail = C(240, 230, 210) } },
		{ "sail", V(700, 0, -1050), V(1150, 0, -1150), 5 }, -- (kept clear of the parasail route near the beach)
	})
end

---------------- BRAZIL: Rio ----------------
-- a steep jungle mountain made of real terrain (rock cliffs + rainforest), with the statue on a lookout at the top
local function rioMountain(f, mp)
	local H, Rb, step = 140, 100, 6
	for y0 = 0, H - step, step do
		local t = (y0 + step / 2) / H
		local r = math.max(Rb * (1 - t) ^ 0.9, 13)
		Terrain:FillCylinder(CFrame.new(mp + V(0, y0 + step / 2, 0)), step, r, M.LeafyGrass)
		for _ = 1, 2 do
			local a = rng:NextNumber(0, math.pi * 2)
			Terrain:FillBall(mp + V(math.cos(a) * r * 0.9, y0 + step / 2, math.sin(a) * r * 0.9), r * 0.18 + 3, M.Rock)
		end
	end
	-- rainforest on the slopes
	for _ = 1, 55 do
		local y = rng:NextNumber(4, H - 25)
		local r = math.max(Rb * (1 - y / H) ^ 0.9, 13) * 0.93
		local a = rng:NextNumber(0, math.pi * 2)
		tree(f, mp + V(math.cos(a) * r, y - 1, math.sin(a) * r), pick({ C(60, 110, 45), C(75, 125, 50), C(50, 95, 40) }), rng:NextNumber(8, 13))
	end
	-- the lookout: round deck with a white balustrade
	local top = mp + V(0, H, 0)
	local stone, white = C(226, 222, 212), C(240, 238, 232)
	vcyl(f, 3, 34, top + V(0, -0.5, 0), C(200, 195, 185), M.Concrete)
	for i = 0, 23 do
		local a = math.rad(i * 15)
		local p = top + V(math.cos(a) * 16.4, 0, math.sin(a) * 16.4)
		box(f, V(0.6, 3, 0.6), CFrame.new(p + V(0, 2.5, 0)), white, M.Marble)
		box(f, V(0.7, 0.5, 4.5), CFrame.lookAt(p + V(0, 4.1, 0), top + V(0, 4.1, 0)) * CFrame.Angles(0, math.rad(90), 0), white, M.Marble)
	end
	-- the statue (faces the bay, +X), arms wide open
	local b = top + V(0, 1, 0)
	local function S(sz, x, y, zz, col)
		return box(f, sz, CFrame.new(b + V(x, y, zz)), col or stone, M.Limestone)
	end
	S(V(9, 10, 9), 0, 5, 0, C(210, 205, 195)) -- pedestal
	S(V(10.5, 1, 10.5), 0, 10.5, 0, C(215, 210, 200))
	S(V(7.5, 2, 7.5), 0, 12, 0)
	S(V(5.4, 4, 6.6), 0, 15, 0) -- robe hem
	S(V(5, 14, 6), 0, 24, 0) -- robe
	for _, zz in ipairs({ -1.8, 0, 1.8 }) do
		S(V(0.4, 13, 0.6), 2.6, 23.5, zz, C(212, 208, 198)) -- folds
	end
	S(V(4.6, 9, 6.6), 0, 35.5, 0) -- chest
	S(V(3.6, 3, 30), 0, 39, 0) -- arms
	for _, sz in ipairs({ -1, 1 }) do
		S(V(3.2, 5, 9), 0, 36, sz * 8) -- hanging sleeves
		S(V(1.6, 2, 1.4), 0, 38.8, sz * 15.6, C(232, 228, 218)) -- hands
	end
	ball(f, 4.2, b + V(0, 42.4, 0), stone, M.Limestone) -- head
	S(V(2.4, 3.4, 3.8), -1, 42.2, 0) -- hair
end

-- the bay: two huge rounded rock domes standing in the sea (with a cable car between them) and green slopes at their feet
local function rioBay(z, f)
	local o = z.origin
	local tops = {}
	for _, d in ipairs({ { 470, -560, 46, 150 }, { 392, -470, 30, 72 } }) do
		local c = o + V(d[1], 0, d[2])
		local Rb, H = d[3], d[4]
		for y0 = -30, H - 4, 4 do
			local t = math.max(y0 + 2, 0) / H
			local r = Rb * math.sqrt(math.max(1 - t ^ 2.4, 0.02))
			Terrain:FillCylinder(CFrame.new(c + V(0, y0 + 2, 0)), 4, math.max(r, 3), M.Rock)
		end
		-- jungle round the lower slopes on the land side
		for _ = 1, 14 do
			local a = math.rad(rng:NextNumber(110, 250))
			local y = rng:NextNumber(0, H * 0.35)
			local r = Rb * math.sqrt(math.max(1 - (y / H) ^ 2.4, 0.02))
			Terrain:FillBall(c + V(math.cos(a) * r, y, math.sin(a) * r), rng:NextNumber(7, 12), M.LeafyGrass)
		end
		table.insert(tops, c + V(0, H, 0))
		vcyl(f, 4, 12, c + V(0, H + 1, 0), C(200, 200, 200), M.Concrete) -- cable car station
		box(f, V(10, 5, 8), CFrame.new(c + V(0, H + 5.5, 0)), C(235, 235, 235), M.Concrete)
	end
	local a, b = tops[1] + V(0, 8, 0), tops[2] + V(0, 8, 0)
	for _, sz in ipairs({ -1.2, 1.2 }) do
		local off = V(0, 0, sz)
		box(f, V(0.25, 0.25, (b - a).Magnitude), CFrame.lookAt((a + b) / 2 + off, b + off), C(40, 40, 45), M.Metal, { CanCollide = false })
	end
	local g = a:Lerp(b, 0.4) - V(0, 3.2, 0)
	box(f, V(4, 3.4, 5), CFrame.lookAt(g, g + (b - a) * V(1, 0, 1)), C(200, 40, 40), M.Metal, { CanCollide = false })
	box(f, V(4.2, 1.2, 5.2), CFrame.lookAt(g + V(0, 0.4, 0), g + V(0, 0.4, 0) + (b - a) * V(1, 0, 1)), C(120, 200, 230), M.Glass, { CanCollide = false, Transparency = 0.3 })
end

local function buildBrazil(z)
	baseZone(z, M.Grass)
	local o = z.origin
	local f = z.folder
	local mp = o + V(0, 0, -300)
	-- beach football court + palms
	local cp = o + V(284, 0, -40)
	for _, s in ipairs({ -1, 1 }) do
		box(f, V(0.6, 6, 0.6), CFrame.new(cp + V(-6, 3, s * 30)), Color3.new(1, 1, 1), M.Metal)
		box(f, V(0.6, 6, 0.6), CFrame.new(cp + V(6, 3, s * 30)), Color3.new(1, 1, 1), M.Metal)
		box(f, V(12.6, 0.6, 0.6), CFrame.new(cp + V(0, 6, s * 30)), Color3.new(1, 1, 1), M.Metal)
	end
	ball(f, 2, cp + V(0, 2, 0), C(255, 230, 0), SMOOTH, { Anchored = false })
	for zz = -330, 100, 36 do
		palm(f, o + V(272, 0, zz))
	end
	cityGrid(z, {
		style = "rio",
		reserved = { R(-125, -900, 125, -188, M.Grass), R(262, -900, 900, 124, M.Sand) },
		water = { { 306, -1450, 1450, 1450, { "x1" } } },
	})
	-- after the sea is filled, so the rocks stand in it
	local ok1, e1 = pcall(rioMountain, f, mp)
	local ok2, e2 = pcall(rioBay, z, f)
	if not (ok1 and ok2) then
		warn("[WorldBuilder] Rio scenery: " .. tostring(e1) .. " / " .. tostring(e2))
	end
	surf(z, 306, -860, 120, 1)
	boatDock(z, V(306, 0, -300), V(1, 0, 0))
	seaTraffic(z, {
		{ "cruise", V(1000, 0, 1250), V(1000, 0, -1250), 5 },
		{ "cargo", V(1360, 0, -1300), V(1360, 0, 1300), 6 },
		{ "sail", V(600, 0, -700), V(700, 0, 100), 4, { sail = C(250, 220, 60) } },
		{ "sail", V(560, 0, 500), V(800, 0, 1000), 5 },
	})
	-- Amazon jungle tour desk at the airport
	-- (outside the terminal, by the taxi rank on the curb)
	local ak = box(f, V(7, 4, 3), CFrame.new(o + V(-22, 2, 143)), C(40, 110, 50), M.Wood)
	box(f, V(6, 3, 0.3), CFrame.new(o + V(-22, 6, 143)), C(120, 220, 90), M.Neon)
	label(ak, "🛶 AMAZON JUNGLE TOUR\n🚕 Taxi ride into the rainforest — jaguars, anacondas, pink dolphins!", 6, C(170, 255, 140), 18, 3.5)
	prompt(ak, "Taxi to the Amazon 🚕", "Jungle Tour", "amazonTrip", nil, 0.3)
	local ok, err = pcall(buildAmazon, z)
	if not ok then
		warn("[WorldBuilder] Amazon failed: " .. tostring(err))
	end
end

---------------- LONDON ----------------
-- The Thames runs east-west (along X) at z -273..-187. North bank (z > -187) = Westminster, the City,
-- the West End and the museums. South bank (z < -273) = the big wheel, the gallery, the market and the Shard.
-- West of the city: Buckingham Palace, the royal parks, Kensington, the Natural History Museum, Windsor Castle
-- and a movie studio tour. East of the city: a football stadium and a cricket ground.

-- small helpers for the London builders
-- gable roof with the ridge along local X (cf = centre of the roof base)
WB.lonGable = function(parent, cf, w, h, d, color, mat)
	wedge(parent, V(w, h, d / 2), cf * CFrame.new(0, h / 2, -d / 4), color, mat or M.Slate)
	wedge(parent, V(w, h, d / 2), cf * CFrame.new(0, h / 2, d / 4) * CFrame.Angles(0, math.pi, 0), color, mat or M.Slate)
end
-- triangular pediment in the local X-Y plane (cf = centre of its base)
WB.lonPed = function(parent, cf, w, h, t, color, mat)
	wedge(parent, V(t, h, w / 2), cf * CFrame.new(-w / 4, h / 2, 0) * CFrame.Angles(0, math.pi / 2, 0), color, mat or M.Limestone)
	wedge(parent, V(t, h, w / 2), cf * CFrame.new(w / 4, h / 2, 0) * CFrame.Angles(0, -math.pi / 2, 0), color, mat or M.Limestone)
end
-- square spire made of shrinking blocks, with a little finial
WB.lonSpire = function(parent, pos, base, height, steps, color, tipColor, mat)
	for i = 0, steps - 1 do
		local w = math.max(base * (1 - i / steps), 0.6)
		box(parent, V(w, height / steps, w), CFrame.new(pos + V(0, (i + 0.5) * height / steps, 0)), color, mat or M.Slate)
	end
	if tipColor then
		ball(parent, math.max(base * 0.12, 0.8), pos + V(0, height + 0.4, 0), tipColor, M.Metal)
	end
end
-- a gothic pinnacle (thin shaft + pointed top)
WB.lonPin = function(parent, pos, w, h, color)
	box(parent, V(w, h * 0.6, w), CFrame.new(pos + V(0, h * 0.3, 0)), color, M.Sandstone)
	WB.lonSpire(parent, pos + V(0, h * 0.6, 0), w, h * 0.4, 3, color, nil, M.Sandstone)
end
-- hollow building you can walk into. cf = floor centre, LookVector = the door side.
WB.lonHall = function(parent, cf, W, D, H, wallC, mat, doorW, doorH, opts)
	opts = opts or {}
	local t = 1.5
	box(parent, V(W, 0.6, D), cf * CFrame.new(0, 0, 0), opts.floor or C(220, 214, 200), opts.floorMat or M.Marble)
	if not opts.noRoof then
		box(parent, V(W + 1, 1.5, D + 1), cf * CFrame.new(0, H + 0.75, 0), opts.roof or wallC, mat)
	end
	box(parent, V(W, H, t), cf * CFrame.new(0, H / 2, D / 2 - t / 2), wallC, mat)
	for _, sx in ipairs({ -1, 1 }) do
		box(parent, V(t, H, D), cf * CFrame.new(sx * (W / 2 - t / 2), H / 2, 0), wallC, mat)
		local sw = (W - doorW) / 2
		box(parent, V(sw, H, t), cf * CFrame.new(sx * (doorW / 2 + sw / 2), H / 2, -D / 2 + t / 2), wallC, mat)
	end
	if H > doorH then
		box(parent, V(doorW, H - doorH, t), cf * CFrame.new(0, doorH + (H - doorH) / 2, -D / 2 + t / 2), wallC, mat)
	end
	-- warm lights inside
	for _, zz in ipairs({ -D / 4, D / 4 }) do
		local lp = box(parent, V(math.min(W * 0.5, 16), 0.3, 3), cf * CFrame.new(0, H - 0.3, zz), C(255, 246, 228), M.Neon, { CanCollide = false })
		local l = Instance.new("PointLight")
		l.Range, l.Brightness, l.Color = math.min(40, math.max(W, D) * 0.7), 0.9, C(255, 240, 215)
		l.Parent = lp
	end
end
-- a framed "painting" on a wall: cf faces out of the wall (LookVector = into the room)
WB.lonPainting = function(parent, cf, w, h, colors, caption)
	box(parent, V(w + 0.8, h + 0.8, 0.3), cf, C(180, 140, 60), M.Metal)
	local n = #colors
	for i, col in ipairs(colors) do
		box(parent, V(w, h / n, 0.2), cf * CFrame.new(0, -h / 2 + (i - 0.5) * h / n, -0.2), col, SMOOTH)
	end
	if caption then
		sign(parent, caption, cf * CFrame.new(0, -h / 2 - 1.4, -0.1), V(math.max(w, 6), 0.9, 0.15), C(30, 30, 34), C(240, 230, 200))
	end
end

-- London people: King's Guards, Yeoman Warders ("Beefeaters"), gold living statues and lots of umbrellas
WB.londonDress = function(model, spec)
	local function paint(names, color, mat)
		for _, n in ipairs(names) do
			local p = model:FindFirstChild(n)
			if p then
				p.Color = color
				if mat then
					p.Material = mat
				end
			end
		end
	end
	local LEGS = { "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg" }
	local ARMS = { "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm" }
	if spec.kingsGuard then
		local red, black = C(190, 22, 32), C(18, 18, 22)
		paint({ "UpperTorso", "LowerTorso" }, red, M.Fabric)
		paint(ARMS, red, M.Fabric)
		paint(LEGS, black, M.Fabric)
		paint({ "LeftFoot", "RightFoot" }, black, M.SmoothPlastic)
		paint({ "LeftHand", "RightHand" }, C(245, 245, 245), M.Fabric)
		attach(model, "UpperTorso", V(2.12, 0.3, 1.14), CFrame.new(0, -0.55, 0), C(245, 245, 245), M.Fabric) -- white belt
		attach(model, "UpperTorso", V(0.3, 1.6, 1.16), CFrame.new(0, 0.05, 0), C(212, 175, 55), M.Metal) -- gold buttons
		attach(model, "Head", V(1.75, 2.7, 1.75), CFrame.new(0, 1.45, 0.05), black, M.Fabric) -- tall bearskin hat
		attach(model, "Head", V(0.12, 0.9, 0.12), CFrame.new(0.55, -0.2, -0.75), C(240, 240, 240), M.Fabric) -- chin strap
	elseif spec.beefeater then
		local navy, red = C(26, 26, 60), C(200, 30, 35)
		paint({ "UpperTorso", "LowerTorso" }, navy, M.Fabric)
		paint(ARMS, navy, M.Fabric)
		paint(LEGS, navy, M.Fabric)
		paint({ "LeftFoot", "RightFoot" }, C(18, 18, 20), M.SmoothPlastic)
		attach(model, "UpperTorso", V(2.14, 0.22, 1.16), CFrame.new(0, 0.5, 0), red, M.Fabric)
		attach(model, "UpperTorso", V(2.14, 0.22, 1.16), CFrame.new(0, -0.5, 0), red, M.Fabric)
		attach(model, "UpperTorso", V(0.5, 0.6, 1.17), CFrame.new(0, 0, 0), red, M.Fabric) -- crown badge
		attach(model, "Head", V(0.35, 1.9, 1.9), CFrame.new(0, 0.78, 0) * CFrame.Angles(0, 0, math.rad(90)), C(20, 20, 40), M.Fabric, Enum.PartType.Cylinder)
	elseif spec.goldStatue then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
				d.Color = C(205, 165, 60)
				d.Material = M.Metal
			end
		end
	elseif spec.umbrella then
		local col = pick({ C(20, 20, 24), C(20, 20, 24), C(170, 25, 35), C(30, 60, 140), C(240, 200, 40) })
		attach(model, "RightHand", V(0.12, 3.4, 0.12), CFrame.new(0, 1.6, 0), C(30, 30, 30), M.Metal)
		attach(model, "RightHand", V(0.5, 4.6, 4.6), CFrame.new(0, 3.3, 0) * CFrame.Angles(0, 0, math.rad(90)), col, M.Fabric, Enum.PartType.Cylinder)
	end
end

-- THAMES: granite embankment walls, Victorian lamps, plane trees, benches and promenades on both banks
WB.lonRiver = function(z)
	local o = z.origin
	local f = folder("Thames Embankment", z.folder)
	local granite, lampC = C(150, 148, 140), C(28, 48, 40)
	local bridgesX = { -110, -40, 110, 220 }
	local function nearBridge(x, d)
		for _, bx in ipairs(bridgesX) do
			if math.abs(x - bx) < d then
				return true
			end
		end
		return false
	end
	for _, side in ipairs({ { -187, 1 }, { -273, -1 } }) do
		local zz, s = side[1], side[2]
		for _, hx in ipairs({ -725, 725 }) do
			box(f, V(1450, 9, 1.2), CFrame.new(o + V(hx, -3.5, zz + s * 0.6)), granite, M.Granite)
			box(f, V(1450, 1.5, 1.4), CFrame.new(o + V(hx, 0.75, zz + s * 0.7)), granite:Lerp(C(255, 255, 255), 0.1), M.Granite)
			box(f, V(1450, 0.3, 9), CFrame.new(o + V(hx, 0.1 + LIFT, zz + s * 5.8)), C(190, 182, 168), M.Pavement, { CanCollide = false })
		end
		-- Victorian lamps on the river wall (a few really glow)
		local k = 0
		for x = -1100, 1100, 36 do
			if not nearBridge(x, 16) then
				k += 1
				local p = o + V(x, 1.5, zz + s * 0.7)
				box(f, V(1.4, 1.2, 1.4), CFrame.new(p + V(0, 0.6, 0)), lampC, M.Metal)
				vcyl(f, 7, 0.45, p + V(0, 4.6, 0), lampC, M.Metal)
				local lant = box(f, V(1.1, 1.5, 1.1), CFrame.new(p + V(0, 8.7, 0)), C(255, 236, 190), M.Neon, { CanCollide = false })
				box(f, V(1.5, 0.3, 1.5), CFrame.new(p + V(0, 9.6, 0)), lampC, M.Metal, { CanCollide = false })
				if k % 4 == 0 then
					local l = Instance.new("PointLight")
					l.Range, l.Brightness, l.Color = 16, 0.6, C(255, 225, 170)
					l.Parent = lant
				end
			end
		end
		-- plane trees and benches along the promenade (kept clear of the landmarks)
		for x = -1080, 1080, 30 do
			local skip = nearBridge(x, 22)
			if s == -1 and ((x > -262 and x < -118) or (x > 124 and x < 206)) then
				skip = true -- big wheel, market
			end
			if not skip then
				tree(f, o + V(x, 0, zz + s * (s == 1 and 9 or 13)), C(78, 112, 56), rng:NextNumber(11, 14))
				if x % 60 == 0 then
					local bp = o + V(x + 12, 0, zz + s * 5)
					box(f, V(5, 0.4, 1.6), CFrame.new(bp + V(0, 1.4, 0)), C(110, 80, 50), M.Wood)
					box(f, V(5, 1.6, 0.3), CFrame.new(bp + V(0, 2.2, s * 0.8)), C(110, 80, 50), M.Wood)
					box(f, V(5.2, 1.2, 1.4), CFrame.new(bp + V(0, 0.6, 0)), lampC, M.Metal)
				end
			end
		end
	end
	-- river bus pier on the north bank
	boatDock(z, V(40, 0, -187), V(0, 0, -1))
	-- a few people strolling along both banks
	for _, zz in ipairs({ -181, -279 }) do
		for k = 0, 2 do
			local x0 = -700 + k * 560
			addPerson({ zone = z.id, path = { o + V(x0, 0.4, zz), o + V(x0 + 160, 0.4, zz), o + V(x0 + 60, 0.4, zz) }, minY = o.Y - 20 })
		end
	end
end

-- a road bridge over the Thames: deck 10 studs up (river boats pass under), ramps down onto both banks.
-- piers = list of z positions in the river; style = "westminster" | "london" | "millennium" | "tower"
WB.lonBridge = function(z, f, x, W, deckY, piers, style)
	local o = z.origin
	local zN, zS = -187, -273
	local rampL = style == "millennium" and 22 or 37
	local deckC = style == "millennium" and C(190, 195, 200) or C(62, 62, 66)
	local sideC = (style == "westminster" and C(55, 105, 78)) or (style == "millennium" and C(200, 205, 210)) or (style == "tower" and C(95, 150, 205)) or C(170, 172, 175)
	local mat = style == "millennium" and M.Metal or M.Asphalt
	-- main deck over the water
	box(f, V(W, 1.6, zN - zS), CFrame.new(o + V(x, deckY - 0.8, (zN + zS) / 2)), deckC, mat)
	-- ramps down to the banks
	for _, r in ipairs({ { zN, 1 }, { zS, -1 } }) do
		local top = o + V(x, deckY, r[1])
		local bot = o + V(x, 0.3, r[1] + r[2] * rampL)
		local mid = (top + bot) / 2
		local len = (top - bot).Magnitude
		local cf = CFrame.lookAt(mid, top)
		box(f, V(W, 1.2, len + 0.6), cf * CFrame.new(0, -0.6, 0), deckC, mat)
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(0.6, 3, len), cf * CFrame.new(sx * (W / 2 - 0.3), 1.5, 0), sideC, M.Metal)
		end
		-- solid fill under the ramp so it doesn't float
		box(f, V(W - 1, deckY / 2, rampL * 0.5), CFrame.new(o + V(x, deckY / 4 - 0.5, r[1] + r[2] * rampL * 0.25)), C(150, 146, 136), M.Granite)
	end
	-- deck sides, parapet / railings
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(1, 3.2, zN - zS), CFrame.new(o + V(x + sx * (W / 2 - 0.5), deckY + 1.6, (zN + zS) / 2)), sideC, style == "westminster" and M.Metal or M.Concrete)
		box(f, V(1.4, 3, zN - zS), CFrame.new(o + V(x + sx * (W / 2 + 0.2), deckY - 2.5, (zN + zS) / 2)), sideC, M.Metal) -- fascia
	end
	-- piers down into the river
	for _, pz in ipairs(piers) do
		if style == "millennium" then
			vcyl(f, deckY + 10, 3, o + V(x, deckY / 2 - 5.5, pz), C(200, 205, 210), M.Metal)
			for _, sx in ipairs({ -1, 1 }) do
				box(f, V(0.8, 0.8, 9), CFrame.lookAt(o + V(x + sx * 2.4, deckY - 2, pz), o + V(x + sx * 5, deckY - 1, pz)) * CFrame.Angles(0, math.rad(90), 0), C(200, 205, 210), M.Metal)
			end
		else
			box(f, V(W + 2, deckY + 12, 4), CFrame.new(o + V(x, deckY / 2 - 6.5, pz)), C(150, 146, 136), M.Granite)
		end
	end
	-- arches under the deck between the supports
	if style == "westminster" then
		local sup = { zN }
		for _, pz in ipairs(piers) do
			table.insert(sup, pz)
		end
		table.insert(sup, zS)
		table.sort(sup)
		for i = 1, #sup - 1 do
			local a, b = sup[i] + 2, sup[i + 1] - 2
			local n = 8
			for k = 0, n - 1 do
				local t0, t1 = k / n, (k + 1) / n
				local p0 = o + V(x, 1.5 + (deckY - 3.5) * math.sin(math.pi * t0), a + (b - a) * t0)
				local p1 = o + V(x, 1.5 + (deckY - 3.5) * math.sin(math.pi * t1), a + (b - a) * t1)
				for _, sx in ipairs({ -1, 1 }) do
					box(f, V(1.2, 1, (p1 - p0).Magnitude + 0.3), CFrame.lookAt((p0 + p1) / 2 + V(sx * (W / 2 - 0.4), 0, 0), p1 + V(sx * (W / 2 - 0.4), 0, 0)), sideC, M.Metal)
				end
			end
		end
	end
	-- lamps along the bridge
	if style ~= "millennium" then
		for zz = zN - 10, zS + 10, -18 do
			for _, sx in ipairs({ -1, 1 }) do
				local p = o + V(x + sx * (W / 2 - 0.5), deckY + 3.2, zz)
				vcyl(f, 7, 0.4, p + V(0, 3.5, 0), C(30, 50, 40), M.Metal)
				box(f, V(1, 1.3, 1), CFrame.new(p + V(0, 7.4, 0)), C(255, 236, 190), M.Neon, { CanCollide = false })
			end
		end
	else
		-- the low "blade of light" suspension cables
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(0.4, 0.4, zN - zS + 40), CFrame.new(o + V(x + sx * (W / 2 + 0.8), deckY + 1, (zN + zS) / 2)), C(225, 228, 232), M.Metal)
			box(f, V(0.2, 1.3, zN - zS), CFrame.new(o + V(x + sx * (W / 2 - 0.1), deckY + 0.65, (zN + zS) / 2)), C(200, 220, 230), M.Glass, { Transparency = 0.4 })
		end
	end
	-- flat road from the end of each ramp to the city street
	if style ~= "millennium" then
		box(f, V(W, 0.4, 28), CFrame.new(o + V(x, 0.05 + LIFT, zN + rampL + 14)), ASPHALT, M.Asphalt, { CanCollide = false })
		box(f, V(W, 0.4, 10), CFrame.new(o + V(x, 0.05 + LIFT, zS - rampL - 5)), ASPHALT, M.Asphalt, { CanCollide = false })
	end
end

-- TOWER BRIDGE: two stone towers in the river, blue suspension spans, and the high walkways with a glass floor
WB.lonTowerBridge = function(z)
	local o = z.origin
	local f = folder("Tower Bridge", z.folder)
	local X, deckY = 220, 10
	WB.lonBridge(z, f, X, 20, deckY, {}, "tower")
	local stone, slate, blue, white = C(208, 196, 170), C(70, 82, 92), C(95, 150, 205), C(240, 242, 245)
	local walkY = 55
	for _, tz in ipairs({ -205, -255 }) do
		local p = o + V(X, 0, tz)
		-- pier in the water
		box(f, V(30, 14, 22), CFrame.new(p + V(0, -4, 0)), C(150, 146, 136), M.Granite)
		-- legs either side of the roadway arch
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(6, 70, 16), CFrame.new(p + V(sx * 13, 35, 0)), stone, M.Sandstone)
			-- corner turrets
			for _, sz in ipairs({ -1, 1 }) do
				local tp = p + V(sx * 13.5, 70, sz * 7)
				vcyl(f, 12, 4.2, tp + V(0, 6, 0), stone, M.Sandstone)
				WB.lonSpire(f, tp + V(0, 12, 0), 4.6, 10, 5, slate, C(212, 175, 55))
			end
		end
		-- the body above the roadway arch
		box(f, V(32, 48, 16), CFrame.new(p + V(0, 46, 0)), stone, M.Sandstone)
		box(f, V(18, 3, 16.4), CFrame.new(p + V(0, 20.5, 0)), stone:Lerp(C(0, 0, 0), 0.1), M.Sandstone) -- arch head
		-- tall gothic windows on the river faces
		for _, sz in ipairs({ -1, 1 }) do
			for _, wx in ipairs({ -7, 0, 7 }) do
				box(f, V(2.2, 9, 0.3), CFrame.new(p + V(wx, 40, sz * 8.1)), C(40, 50, 60), M.Glass)
				box(f, V(2.2, 6, 0.3), CFrame.new(p + V(wx, 58, sz * 8.1)), C(40, 50, 60), M.Glass)
			end
		end
		-- pointed roof and central spire
		WB.lonGable(f, CFrame.new(p + V(0, 70, 0)), 30, 9, 16, slate)
		WB.lonSpire(f, p + V(0, 78, 0), 5, 14, 5, slate, C(212, 175, 55))
		-- side spans: blue chains from the tower top down to the bank
		local bank = tz > -230 and -183 or -277
		for _, sx in ipairs({ -1, 1 }) do
			local a = p + V(sx * 9.5, 52, (tz > -230) and 8 or -8)
			local b = o + V(X + sx * 9.5, deckY + 4, bank + ((tz > -230) and 14 or -14))
			local mid = (a + b) / 2 + V(0, -3, 0)
			for _, seg in ipairs({ { a, mid }, { mid, b } }) do
				box(f, V(1.6, 2.2, (seg[2] - seg[1]).Magnitude + 1), CFrame.lookAt((seg[1] + seg[2]) / 2, seg[2]), blue, M.Metal)
			end
			for t = 0.25, 0.75, 0.25 do
				local q = a:Lerp(b, t) + V(0, -3 * math.sin(math.pi * t), 0)
				box(f, V(0.4, q.Y - (o.Y + deckY), 0.4), CFrame.new(V(q.X, (q.Y + o.Y + deckY) / 2, q.Z)), blue, M.Metal)
			end
		end
	end
	-- the high-level walkway between the towers (blue lattice, glass sides and a glass floor in the middle)
	local z1, z2 = -213, -247
	local wc = o + V(X, walkY, (z1 + z2) / 2)
	local L = z1 - z2
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(3.2, 1, L), CFrame.new(wc + V(sx * 3.4, -0.5, 0)), C(120, 110, 100), M.WoodPlanks)
		box(f, V(0.6, 8, L), CFrame.new(wc + V(sx * 5.3, 4, 0)), C(170, 205, 225), M.Glass, { Transparency = 0.55 })
		for zz = z2 + 2, z1 - 2, 4 do
			box(f, V(0.8, 8.6, 0.8), CFrame.new(o + V(X + sx * 5.6, walkY + 4, zz)), blue, M.Metal)
		end
		box(f, V(1.2, 1.8, L), CFrame.new(wc + V(sx * 5.6, -1.4, 0)), blue, M.Metal) -- truss chords
		box(f, V(1.2, 1.8, L), CFrame.new(wc + V(sx * 5.6, 8.6, 0)), blue, M.Metal)
	end
	local glassFloor = box(f, V(3.6, 0.6, L), CFrame.new(wc + V(0, -0.3, 0)), C(190, 225, 240), M.Glass, { Transparency = 0.45, Reflectance = 0.1 })
	glassFloor.Name = "GlassFloor"
	box(f, V(11.6, 0.8, L), CFrame.new(wc + V(0, 9.2, 0)), blue, M.Metal) -- roof
	label(glassFloor, "😱 GLASS FLOOR — look down at the road 45 m below!", 3, C(200, 235, 255), 18, 2)
	-- lift doors: on the deck by the north tower, and on the walkway
	box(f, V(4.4, 0.6, 3.4), CFrame.new(o + V(X + 6.5, deckY + 7.3, -191)), C(95, 150, 205), M.Metal)
	local d0 = box(f, V(4, 7, 3), CFrame.new(o + V(X + 6.5, deckY + 3.5, -191)), C(80, 60, 40), M.Wood)
	label(d0, "🛗 HIGH WALKWAYS\nglass floor, 42 m up", 5, C(200, 230, 255), 12, 2.5)
	prompt(d0, "Lift to the walkways 🛗", "Tower Bridge", "towerLift", "towerbridge:0:1")
	local d1 = box(f, V(4, 7, 0.4), CFrame.new(o + V(X, walkY + 3.5, -213.2)), C(80, 60, 40), M.Wood)
	prompt(d1, "Lift down 🛗", "Back to the bridge deck", "towerLift", "towerbridge:1:0")
	WB.lifts = WB.lifts or {}
	WB.lifts.towerbridge = {
		zone = "london", heights = { [0] = 9, [1] = 42 },
		names = { [0] = "the bridge deck", [1] = "the HIGH WALKWAYS (glass floor!)" },
		spots = {
			[0] = CFrame.lookAt(o + V(X - 4, deckY + 3, -190), o + V(X - 4, deckY + 3, -170)),
			[1] = CFrame.lookAt(o + V(X, walkY + 3, -222), o + V(X + 40, walkY + 3, -222)),
		},
		xp = "Tower Bridge walkway", post = "Standing on the GLASS FLOOR of Tower Bridge, 42 m above the Thames! 😱🌉",
	}
	-- people on the deck
	addPerson({ zone = z.id, path = { o + V(X - 6, deckY + 0.4, -190), o + V(X - 6, deckY + 0.4, -268) }, minY = o.Y - 10 })
	addPerson({ zone = z.id, path = { o + V(X + 6, deckY + 0.4, -268), o + V(X + 6, deckY + 0.4, -190) }, minY = o.Y - 10 })
	addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(X - 2, walkY, -230), o + V(X - 30, walkY, -230)) })
end

-- PALACE OF WESTMINSTER with BIG BEN (Elizabeth Tower), the Victoria Tower and the central spire
WB.lonWestminster = function(z)
	local o = z.origin
	local f = folder("Palace of Westminster", z.folder)
	local stone = C(214, 194, 146)
	local dark = C(48, 52, 58)
	local slate = C(70, 84, 88)
	local x1, x2, z1, z2, H = -306, -160, -170, -128, 30
	local cx, cz = (x1 + x2) / 2, (z1 + z2) / 2
	box(f, V(x2 - x1, H, z2 - z1), CFrame.new(o + V(cx, H / 2, cz)), stone, M.Sandstone)
	WB.lonGable(f, CFrame.new(o + V(cx, H, cz)), x2 - x1 - 4, 9, z2 - z1 - 6, slate)
	-- the river front and the street front: rows of tall windows between buttresses topped with pinnacles
	for _, side in ipairs({ { z1, -1 }, { z2, 1 } }) do
		local fz = side[1] + side[2] * 0.25
		for _, wy in ipairs({ 7, 15.5, 24 }) do
			box(f, V(x2 - x1 - 2, 4.6, 0.3), CFrame.new(o + V(cx, wy, fz)), dark, M.Glass)
		end
		for x = x1 + 2, x2 - 2, 6 do
			box(f, V(1.3, H + 2, 1.3), CFrame.new(o + V(x, (H + 2) / 2, side[1] + side[2] * 0.4)), stone:Lerp(C(255, 255, 255), 0.08), M.Sandstone)
			WB.lonPin(f, o + V(x, H + 2, side[1] + side[2] * 0.4), 1.3, 6, stone)
		end
		box(f, V(x2 - x1, 1.6, 1), CFrame.new(o + V(cx, H + 0.4, side[1] + side[2] * 0.3)), stone:Lerp(C(0, 0, 0), 0.08), M.Sandstone)
	end
	-- river terrace in front (the MPs' terrace with green awnings)
	box(f, V(x2 - x1, 1, 8), CFrame.new(o + V(cx, 0.5, z1 - 4)), C(190, 180, 160), M.Limestone)
	for x = x1 + 20, x2 - 20, 30 do
		box(f, V(14, 0.4, 7), CFrame.new(o + V(x, 7, z1 - 4)) * CFrame.Angles(math.rad(-12), 0, 0), C(40, 100, 60), M.Fabric, { CanCollide = false })
	end
	-- central spire (octagonal lantern over the Central Lobby)
	local cp = o + V(-236, H, cz)
	vcyl(f, 22, 15, cp + V(0, 11, 0), stone, M.Sandstone)
	for k = 0, 7 do
		local a = k * math.pi / 4
		WB.lonPin(f, cp + V(math.cos(a) * 7.2, 22, math.sin(a) * 7.2), 1.2, 7, stone)
	end
	WB.lonSpire(f, cp + V(0, 22, 0), 12, 32, 8, stone, C(212, 175, 55), M.Sandstone)
	-- VICTORIA TOWER at the west end (with the flag on top)
	local vt = o + V(-318, 0, -150)
	box(f, V(24, 98, 24), CFrame.new(vt + V(0, 49, 0)), stone, M.Sandstone)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			box(f, V(3.2, 104, 3.2), CFrame.new(vt + V(sx * 11.4, 52, sz * 11.4)), stone:Lerp(C(255, 255, 255), 0.08), M.Sandstone)
			WB.lonPin(f, vt + V(sx * 11.4, 104, sz * 11.4), 3, 14, stone)
		end
	end
	for _, face in ipairs({ V(0, 0, -12.2), V(0, 0, 12.2), V(-12.2, 0, 0), V(12.2, 0, 0) }) do
		local wide = face.X == 0
		for _, wy in ipairs({ 40, 58, 76 }) do
			box(f, wide and V(14, 12, 0.3) or V(0.3, 12, 14), CFrame.new(vt + face + V(0, wy, 0)), dark, M.Glass)
		end
	end
	box(f, V(11, 18, 0.4), CFrame.new(vt + V(0, 9, -12.2)), C(30, 26, 22), M.Wood) -- the royal entrance arch
	vcyl(f, 14, 0.5, vt + V(0, 105, 0), C(240, 240, 240), M.Metal)
	box(f, V(0.2, 4, 7), CFrame.new(vt + V(0, 109.5, 3.6)), C(30, 50, 140), M.Fabric)
	box(f, V(0.22, 1, 7), CFrame.new(vt + V(0, 109.5, 3.6)), C(205, 30, 40), M.Fabric)
	box(f, V(0.22, 4, 1), CFrame.new(vt + V(0, 109.5, 3.6)), C(205, 30, 40), M.Fabric)

	-- BIG BEN: the clock tower at the east end, by Westminster Bridge
	local bb = o + V(-152, 0, -152)
	local bw = 14
	box(f, V(bw, 64, bw), CFrame.new(bb + V(0, 32, 0)), stone, M.Sandstone)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			box(f, V(1.6, 64, 1.6), CFrame.new(bb + V(sx * 6.8, 32, sz * 6.8)), stone:Lerp(C(255, 255, 255), 0.1), M.Sandstone)
		end
	end
	-- long recessed window panels up the shaft
	for _, face in ipairs({ V(0, 0, -7.05), V(0, 0, 7.05), V(-7.05, 0, 0), V(7.05, 0, 0) }) do
		for _, off in ipairs({ -2.6, 2.6 }) do
			local pos = bb + face + (face.X == 0 and V(off, 0, 0) or V(0, 0, off))
			box(f, face.X == 0 and V(1.6, 44, 0.3) or V(0.3, 44, 1.6), CFrame.new(pos + V(0, 34, 0)), dark, M.Glass)
		end
	end
	-- clock stage: four big clock faces with gold rims; the hands show London time (moved on each screen)
	box(f, V(bw + 3, 16, bw + 3), CFrame.new(bb + V(0, 72, 0)), stone, M.Sandstone)
	for i = 0, 3 do
		local yaw = i * math.pi / 2
		local out = V(math.sin(yaw), 0, math.cos(yaw))
		local c = bb + V(0, 72, 0) + out * 8.6
		local fc = CFrame.lookAt(c, c + out)
		local rim = box(f, V(0.4, 13.6, 13.6), fc * CFrame.Angles(0, math.rad(90), 0), C(200, 165, 70), M.Metal)
		rim.Shape = Enum.PartType.Cylinder
		local disc = box(f, V(0.4, 12, 12), fc * CFrame.new(0, 0, -0.15) * CFrame.Angles(0, math.rad(90), 0), C(250, 246, 225), SMOOTH)
		disc.Shape = Enum.PartType.Cylinder
		for h = 0, 11 do
			local a = h * math.pi / 6
			box(f, V(0.35, 1.3, 0.2), fc * CFrame.Angles(0, 0, a) * CFrame.new(0, 5, -0.4), C(25, 25, 30), SMOOTH, { CanCollide = false })
		end
		for _, hand in ipairs({ { "h", 3.6, 0.55 }, { "m", 5.2, 0.35 } }) do
			local hp = box(f, V(hand[3], hand[2], 0.15), fc * CFrame.new(0, hand[2] / 2, -0.45), C(20, 20, 24), M.Metal, { CanCollide = false })
			hp.Name = "BigBenHand"
			hp:SetAttribute("Hand", hand[1])
			hp:SetAttribute("Face", fc)
			hp:SetAttribute("Len", hand[2])
			CollectionService:AddTag(hp, "BigBenHand")
		end
	end
	-- belfry with arched openings, then the steep gold-and-slate spire
	box(f, V(bw, 12, bw), CFrame.new(bb + V(0, 86, 0)), stone, M.Sandstone)
	for _, face in ipairs({ V(0, 0, -7.05), V(0, 0, 7.05), V(-7.05, 0, 0), V(7.05, 0, 0) }) do
		for _, off in ipairs({ -3.2, 0, 3.2 }) do
			local pos = bb + face + (face.X == 0 and V(off, 0, 0) or V(0, 0, off))
			box(f, face.X == 0 and V(2, 7, 0.3) or V(0.3, 7, 2), CFrame.new(pos + V(0, 86, 0)), C(25, 25, 30), M.Slate)
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			WB.lonPin(f, bb + V(sx * 6.4, 92, sz * 6.4), 1.6, 9, C(212, 175, 55))
		end
	end
	WB.lonSpire(f, bb + V(0, 92, 0), 12, 22, 9, slate, C(212, 175, 55))
	vcyl(f, 5, 0.4, bb + V(0, 116, 0), C(212, 175, 55), M.Metal)
	sign(f, "BIG BEN · ELIZABETH TOWER", CFrame.new(bb + V(0, 4, 7.3)) * CFrame.Angles(0, math.pi, 0), V(12, 1.4, 0.3), C(25, 30, 40), C(240, 220, 150))
	-- people looking up at it, and a red phone box + post box on the corner
	for k = 0, 3 do
		local p = o + V(-140 + k * 3, 0.4, -118)
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, bb + V(0, 0.4, 0)), wave = k == 1 })
	end
	local pb = o + V(-132, 0, -125)
	box(f, V(3.2, 8, 3.2), CFrame.new(pb + V(0, 4, 0)), C(200, 25, 30), M.Metal)
	box(f, V(2.6, 5, 3.3), CFrame.new(pb + V(0, 4.3, 0)), C(150, 190, 210), M.Glass, { Transparency = 0.4 })
	box(f, V(3.3, 0.8, 3.3), CFrame.new(pb + V(0, 8.2, 0)), C(200, 25, 30), M.Metal)
	vcyl(f, 3.4, 1.4, o + V(-127, 1.7, -125), C(200, 25, 30), M.Metal)

	-- WESTMINSTER ABBEY (behind the palace): west towers, long nave with flying buttresses, transepts with a rose window
	local ab = folder("Westminster Abbey", z.folder)
	local ac, acDark = C(206, 196, 176), C(170, 160, 140)
	local nz = -55
	box(ab, V(56, 32, 24), CFrame.new(o + V(-276, 16, nz)), ac, M.Limestone) -- nave
	WB.lonGable(ab, CFrame.new(o + V(-276, 32, nz)), 56, 8, 24, slate)
	box(ab, V(18, 32, 62), CFrame.new(o + V(-262, 16, nz)), ac, M.Limestone) -- transepts
	WB.lonGable(ab, CFrame.new(o + V(-262, 32, nz)) * CFrame.Angles(0, math.rad(90), 0), 62, 8, 18, slate)
	box(ab, V(16, 26, 20), CFrame.new(o + V(-240, 13, nz)), ac, M.Limestone) -- choir & east end
	WB.lonGable(ab, CFrame.new(o + V(-240, 26, nz)), 16, 6, 20, slate)
	-- the two west towers and the great west door
	for _, sz in ipairs({ -1, 1 }) do
		local tp = o + V(-309, 0, nz + sz * 8)
		box(ab, V(10, 62, 10), CFrame.new(tp + V(0, 31, 0)), ac, M.Limestone)
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz2 in ipairs({ -1, 1 }) do
				WB.lonPin(ab, tp + V(sx * 4.4, 62, sz2 * 4.4), 1.4, 9, ac)
			end
		end
		box(ab, V(0.3, 12, 4), CFrame.new(tp + V(-5.1, 44, 0)), C(35, 35, 40), M.Glass)
		box(ab, V(0.3, 2.6, 2.6), CFrame.new(tp + V(-5.1, 54, 0)), C(70, 90, 160), M.Neon) -- clock faces
	end
	box(ab, V(4, 34, 6), CFrame.new(o + V(-306, 17, nz)), ac, M.Limestone)
	box(ab, V(0.4, 13, 6), CFrame.new(o + V(-308.2, 6.5, nz)), C(45, 30, 22), M.Wood)
	box(ab, V(0.3, 14, 6), CFrame.new(o + V(-308.2, 22, nz)), C(60, 70, 130), M.Glass) -- great west window
	-- flying buttresses down both sides of the nave
	for x = -300, -254, 8 do
		for _, sz in ipairs({ -1, 1 }) do
			box(ab, V(2, 20, 2), CFrame.new(o + V(x, 10, nz + sz * 17)), acDark, M.Limestone)
			WB.lonPin(ab, o + V(x, 20, nz + sz * 17), 2, 6, ac)
			box(ab, V(1.2, 1.2, 7), CFrame.new(o + V(x, 25, nz + sz * 14.5)) * CFrame.Angles(math.rad(sz * 30), 0, 0), acDark, M.Limestone)
			box(ab, V(3, 12, 0.3), CFrame.new(o + V(x + 4, 18, nz + sz * 12.1)), C(70, 80, 130), M.Glass)
		end
	end
	-- the rose window on the north transept
	local rw = box(ab, V(0.4, 11, 11), CFrame.new(o + V(-262, 22, nz + 31.2)) * CFrame.Angles(0, math.rad(90), 0), C(150, 60, 120), M.Glass)
	rw.Shape = Enum.PartType.Cylinder
	box(ab, V(5, 12, 0.4), CFrame.new(o + V(-262, 6, nz + 31.2)), C(45, 30, 22), M.Wood)
	for k = 0, 3 do
		local p = o + V(-322, 0.4, nz - 10 + k * 6)
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, o + V(-309, 0.4, nz)), wave = k == 2 })
	end
end

-- TRAFALGAR SQUARE (the tall column, four lions, fountains) and the NATIONAL GALLERY (walk in and see the paintings)
WB.lonTrafalgar = function(z)
	local o = z.origin
	local f = folder("Trafalgar Square", z.folder)
	local cx = -165
	local paving = C(200, 192, 176)
	box(f, V(84, 0.4, 58), CFrame.new(o + V(cx, 0.2, -68)), paving, M.Limestone)
	-- the column
	local nc = o + V(cx, 0, -72)
	box(f, V(12, 3, 12), CFrame.new(nc + V(0, 1.5, 0)), C(185, 180, 170), M.Granite)
	box(f, V(9, 9, 9), CFrame.new(nc + V(0, 7.5, 0)), C(200, 195, 185), M.Granite)
	vcyl(f, 52, 4.4, nc + V(0, 38, 0), C(214, 208, 196), M.Granite)
	box(f, V(6.4, 2.4, 6.4), CFrame.new(nc + V(0, 65.2, 0)), C(120, 110, 80), M.Metal)
	vcyl(f, 3, 3, nc + V(0, 67.9, 0), C(90, 90, 92), M.Granite)
	box(f, V(1.6, 3, 1.2), CFrame.new(nc + V(0, 70.9, 0)), C(80, 82, 84), M.Granite) -- the admiral's statue
	ball(f, 1.1, nc + V(0, 73, 0), C(80, 82, 84), M.Granite)
	box(f, V(1.3, 0.5, 0.9), CFrame.new(nc + V(0, 73.6, 0)), C(70, 72, 74), M.Granite)
	-- four bronze lions
	for _, q in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		local lp = nc + V(q[1] * 9.5, 0, q[2] * 9.5)
		box(f, V(5, 3, 8), CFrame.new(lp + V(0, 1.5, 0)), C(185, 180, 170), M.Granite)
		local face = CFrame.lookAt(lp + V(0, 4.2, 0), lp + V(q[1] * 2, 4.2, q[2] * 2))
		local bronze = C(62, 55, 42)
		box(f, V(2.6, 2, 5), face * CFrame.new(0, 0, 0.6), bronze, M.Metal)
		ball(f, 2.8, (face * CFrame.new(0, 0.9, -2.2)).Position, C(70, 60, 44), M.Metal)
		box(f, V(1.4, 1.2, 1.4), face * CFrame.new(0, 0.6, -3.4), bronze, M.Metal)
		for _, sx in ipairs({ -0.8, 0.8 }) do
			box(f, V(0.7, 0.6, 2.4), face * CFrame.new(sx, -0.7, -2.8), bronze, M.Metal)
		end
	end
	-- two fountains with water jets
	for _, fx in ipairs({ -18, 18 }) do
		local fp = o + V(cx + fx, 0, -58)
		vcyl(f, 1.6, 16, fp + V(0, 0.8, 0), C(190, 182, 168), M.Limestone)
		vcyl(f, 0.3, 14.6, fp + V(0, 1.5, 0), C(60, 130, 170), M.Glass, { Transparency = 0.25, CanCollide = false })
		vcyl(f, 5, 2, fp + V(0, 3, 0), C(190, 182, 168), M.Limestone)
		local jet = vcyl(f, 0.5, 2.6, fp + V(0, 5.6, 0), C(190, 182, 168), M.Limestone)
		local pe = Instance.new("ParticleEmitter")
		pe.Color = ColorSequence.new(C(215, 235, 255))
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.2) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(1, 1.4)
		pe.Rate = 45
		pe.Speed = NumberRange.new(16, 20)
		pe.SpreadAngle = Vector2.new(8, 8)
		pe.Acceleration = V(0, -30, 0)
		pe.EmissionDirection = Enum.NormalId.Top
		pe.Parent = jet
	end
	-- red bus-stop style info board
	local ib = box(f, V(6, 4, 0.5), CFrame.new(o + V(cx - 30, 3, -95)), C(200, 25, 30), M.Metal)
	label(ib, "🦁 TRAFALGAR SQUARE\nThe tall column is 52 m high", 4, C(255, 230, 200), 14, 3)
	-- tourists, pigeons-feeders and a painter
	for k = 0, 5 do
		local p = o + V(cx - 30 + k * 12, 0.4, -84 + (k % 2) * 30)
		addPerson({ zone = z.id, path = { p, p + V(10, 0, -8), p + V(-6, 0, 12) }, minY = o.Y - 20 })
	end

	-- NATIONAL GALLERY: columned portico and a small dome; inside, a long gallery of paintings
	local g = folder("National Gallery", z.folder)
	local gs = C(222, 210, 186)
	local gc = CFrame.lookAt(o + V(cx, 3, -26), o + V(cx, 3, -60)) -- floor centre, door faces the square
	box(g, V(84, 3, 32), CFrame.new(o + V(cx, 1.5, -29)), C(200, 190, 170), M.Limestone) -- raised terrace
	WB.lonHall(g, gc, 70, 22, 18, gs, M.Limestone, 8, 11, { floor = C(150, 120, 90), floorMat = M.WoodPlanks })
	for _, sx in ipairs({ -1, 1 }) do
		box(g, V(7, 18, 22), gc * CFrame.new(sx * 38.5, 9, 0), gs, M.Limestone) -- end pavilions
	end
	-- portico: 8 columns, pediment
	for k = 0, 7 do
		local x = -14 + k * 4
		vcyl(g, 16, 1.8, (gc * CFrame.new(x, 8, -14.5)).Position, C(235, 228, 210), M.Limestone)
	end
	box(g, V(32, 2, 5), gc * CFrame.new(0, 17, -14.5), gs, M.Limestone)
	WB.lonPed(g, gc * CFrame.new(0, 18, -14.5), 32, 6, 4, gs)
	for k = 0, 3 do
		box(g, V(30, 0.8, 1.2), gc * CFrame.new(0, -2.6 + k * 0.8, -20 + k * 1.2), C(200, 190, 170), M.Limestone) -- steps
	end
	-- the little dome
	vcyl(g, 5, 10, (gc * CFrame.new(0, 21.5, 2)).Position, gs, M.Limestone)
	ball(g, 10, (gc * CFrame.new(0, 24, 2)).Position, C(110, 130, 120), M.Slate)
	sign(g, "NATIONAL GALLERY · FREE ENTRY", gc * CFrame.new(0, 13.2, -12.1), V(20, 1.6, 0.3), C(40, 30, 25), C(240, 220, 160))
	-- paintings inside (colour studies; captions describe famous old works)
	local paintings = {
		{ { C(240, 190, 40), C(220, 160, 30), C(90, 120, 60) }, "🌻 Sunflowers in a vase (1888)" },
		{ { C(250, 170, 90), C(180, 120, 90), C(60, 70, 90) }, "⛵ Old warship towed at sunset (1839)" },
		{ { C(110, 150, 190), C(200, 210, 190), C(70, 110, 70) }, "🌳 Hay wagon by a stream (1821)" },
		{ { C(120, 160, 150), C(170, 190, 160), C(90, 130, 110) }, "🪷 Water-lily pond (1916)" },
		{ { C(70, 50, 40), C(180, 140, 100), C(40, 30, 30) }, "🧑‍🎨 Self-portrait (1669)" },
		{ { C(60, 90, 160), C(230, 200, 160), C(120, 40, 40) }, "👑 Two ambassadors (1533)" },
	}
	local spots = { { -27, 1 }, { -9, 1 }, { 9, 1 }, { 27, 1 }, { -20, -1 }, { 20, -1 } }
	for i, pt in ipairs(paintings) do
		local x, sx = spots[i][1], spots[i][2]
		local wallCF = gc * CFrame.new(x, 8, sx > 0 and 9.3 or -9.3) * CFrame.Angles(0, sx > 0 and 0 or math.pi, 0)
		WB.lonPainting(g, wallCF, 8, 6, pt[1], pt[2])
	end
	for _, x in ipairs({ -12, 12 }) do
		box(g, V(8, 1.4, 2.4), gc * CFrame.new(x, 0.7, 0), C(110, 30, 40), M.Fabric) -- benches
	end
	for k = 0, 3 do
		local p = (gc * CFrame.new(-20 + k * 13, 0, 4)).Position
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, p - gc.LookVector) })
	end
end

-- COVENT GARDEN: the old market hall with an iron-and-glass roof, cobbled piazza, street performers and theatres
WB.lonCovent = function(z)
	local o = z.origin
	local f = folder("Covent Garden", z.folder)
	box(f, V(86, 0.4, 86), CFrame.new(o + V(-55, 0.2, -55)), C(140, 132, 122), M.Cobblestone)
	local mc = o + V(-55, 0, -62)
	local W, D, H = 50, 28, 11
	local stone, iron = C(226, 218, 200), C(40, 60, 50)
	-- columns all round and the glass roof
	for x = -W / 2, W / 2, 5 do
		for _, sz in ipairs({ -1, 1 }) do
			vcyl(f, H, 1.6, mc + V(x, H / 2 + 0.4, sz * D / 2), stone, M.Limestone)
		end
	end
	for zz = -D / 2 + 4.6, D / 2 - 4.6, 4.6 do
		for _, sx in ipairs({ -1, 1 }) do
			vcyl(f, H, 1.6, mc + V(sx * W / 2, H / 2 + 0.4, zz), stone, M.Limestone)
		end
	end
	box(f, V(W + 2, 1.6, D + 2), CFrame.new(mc + V(0, H + 1.2, 0)), stone, M.Limestone)
	for _, sz in ipairs({ -1, 1 }) do
		local rcf = CFrame.new(mc + V(0, H + 5.6, sz * D / 4)) * CFrame.Angles(math.rad(sz * 32), 0, 0)
		box(f, V(W, 0.4, D / 2 + 2.6), rcf, C(190, 215, 225), M.Glass, { Transparency = 0.45 })
		for x = -W / 2, W / 2, 5 do
			box(f, V(0.4, 0.6, D / 2 + 2.6), CFrame.new(mc + V(x, 0, 0)) * (CFrame.new(-mc) * rcf) * CFrame.new(0, 0.3, 0), iron, M.Metal)
		end
	end
	sign(f, "COVENT GARDEN · MARKET", CFrame.new(mc + V(0, H + 3, -D / 2 - 1.2)), V(22, 2, 0.4), iron, C(240, 220, 150))
	-- market stalls inside the hall
	local stalls = { { "🍬 Sweets", C(240, 120, 170) }, { "🫖 Tea", C(60, 130, 90) }, { "🎨 Crafts", C(80, 110, 200) }, { "🧸 Toys", C(240, 180, 40) }, { "🧁 Cakes", C(200, 90, 120) }, { "🕶️ Gifts", C(120, 80, 160) } }
	for i, st in ipairs(stalls) do
		local sx = (i <= 3) and -1 or 1
		local x = -16 + ((i - 1) % 3) * 16
		local sp = mc + V(x, 0, sx * 6)
		box(f, V(8, 3, 3), CFrame.new(sp + V(0, 1.9, 0)), C(120, 85, 55), M.Wood)
		box(f, V(8.6, 0.4, 4), CFrame.new(sp + V(0, 7, sx * 0.4)) * CFrame.Angles(math.rad(sx * -14), 0, 0), st[2], M.Fabric)
		for k = -1, 1 do
			box(f, V(0.3, 3.6, 0.3), CFrame.new(sp + V(k * 4, 5, sx * 1.6)), C(60, 60, 60), M.Metal)
		end
		sign(f, st[1], CFrame.new(sp + V(0, 4.2, -sx * 1.6)) * CFrame.Angles(0, sx < 0 and math.pi or 0, 0), V(6, 1.2, 0.2), C(250, 246, 235), C(40, 40, 50))
		for k = -1, 1 do
			ball(f, 0.9, sp + V(k * 2.4, 3.9, 0), st[2]:Lerp(C(255, 255, 255), 0.3), M.SmoothPlastic)
		end
		addPerson({ zone = z.id, cf = CFrame.lookAt(sp + V(0, 0.4, sx * 2.6), sp + V(0, 0.4, -sx * 6)) })
	end
	-- STREET PERFORMERS on the piazza: a juggler (balls move on your screen), a gold living statue, a crowd watching
	local jp = o + V(-55, 0.4, -88)
	addPerson({ zone = z.id, cf = CFrame.lookAt(jp, jp + V(0, 0, 10)), wave = true })
	for k = 0, 2 do
		local b = ball(f, 0.9, jp + V(0, 7, 0), ({ C(255, 60, 60), C(255, 220, 40), C(60, 160, 255) })[k + 1], M.Neon, { CanCollide = false, CanQuery = false })
		b:SetAttribute("Base", jp + V(0, 5.5, -1.2))
		b:SetAttribute("Phase", k / 3)
		CollectionService:AddTag(b, "JuggleBall")
	end
	local jl = box(f, V(1, 0.2, 1), CFrame.new(jp + V(0, 0.1, 0)), C(140, 132, 122), M.Cobblestone, { CanCollide = false })
	label(jl, "🤹 STREET PERFORMER — juggling show!", 9, C(255, 230, 120), 14, 2)
	for k = 0, 6 do
		local a = math.rad(-60 + k * 20)
		local p = jp + V(math.sin(a) * 9, 0, math.cos(a) * 9)
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, jp), wave = k % 3 == 0 })
	end
	local gp = o + V(-22, 0.4, -80)
	vcyl(f, 1.2, 4, gp + V(0, 0.2, 0), C(60, 60, 64), M.Metal)
	addPerson({ zone = z.id, cf = CFrame.lookAt(gp + V(0, 0.8, 0), gp + V(-10, 0.8, 0)), goldStatue = true })
	local gl = box(f, V(1, 0.2, 1), CFrame.new(gp), C(60, 60, 64), M.Metal, { CanCollide = false })
	label(gl, "✨ Living gold statue (it moves when you wave!)", 9, C(255, 220, 120), 14, 2)
	-- a little church portico on the west side of the piazza
	local cp = o + V(-92, 0, -55)
	for k = 0, 3 do
		vcyl(f, 14, 2, cp + V(0, 7.4, -9 + k * 6), C(200, 170, 130), M.Brick)
	end
	box(f, V(6, 2, 24), CFrame.new(cp + V(0, 15.4, 0)), C(200, 170, 130), M.Brick)
	WB.lonPed(f, CFrame.new(cp + V(0, 16.4, 0)) * CFrame.Angles(0, math.rad(90), 0), 24, 6, 5, C(180, 150, 115), M.Brick)
	-- WEST END THEATRES on the north side (made-up shows)
	for i, show in ipairs({ { "✨ STARLIGHT STREET\nTHE MUSICAL", C(120, 20, 40) }, { "🎩 THE MAGIC CLOCK\nTONIGHT 7:30", C(20, 40, 110) } }) do
		local tp = o + V(-76 + (i - 1) * 42, 0, -20)
		box(f, V(30, 22, 6), CFrame.new(tp + V(0, 11, 0)), C(230, 220, 205), M.Limestone)
		box(f, V(26, 3.4, 4), CFrame.new(tp + V(0, 9, -4.6)), show[2], M.SmoothPlastic)
		sign(f, show[1], CFrame.new(tp + V(0, 9, -6.7)), V(24, 3, 0.2), show[2], C(255, 230, 140))
		for k = -5, 5 do
			ball(f, 0.5, tp + V(k * 2.4, 10.9, -6.6), C(255, 240, 170), M.Neon, { CanCollide = false })
		end
		box(f, V(8, 7, 0.4), CFrame.new(tp + V(0, 3.5, -3.1)), C(60, 30, 25), M.Wood)
	end
end

-- BRITISH MUSEUM: Greek-temple front, then the Great Court with its glass roof and the round Reading Room;
-- treasures on show (the Rosetta Stone, a pharaoh's head, mummies, an Easter Island stone figure, Greek statues)
WB.lonMuseum = function(z)
	local o = z.origin
	local f = folder("British Museum", z.folder)
	local stone = C(222, 214, 196)
	local mc = CFrame.lookAt(o + V(-55, 1.6, 60), o + V(-55, 1.6, 0)) -- door faces the street (-Z)
	box(f, V(84, 1.6, 74), CFrame.new(o + V(-55, 0.8, 60)), C(200, 194, 180), M.Limestone)
	WB.lonHall(f, mc, 76, 64, 22, stone, M.Limestone, 10, 14, { noRoof = true, floor = C(235, 230, 220) })
	-- the Great Court roof: glass lattice
	box(f, V(76, 0.5, 64), mc * CFrame.new(0, 22.3, 0), C(200, 225, 235), M.Glass, { Transparency = 0.5 })
	for x = -36, 36, 6 do
		box(f, V(0.4, 0.8, 64), mc * CFrame.new(x, 22.6, 0), C(240, 240, 240), M.Metal)
	end
	for zz = -30, 30, 6 do
		box(f, V(76, 0.8, 0.4), mc * CFrame.new(0, 22.6, zz), C(240, 240, 240), M.Metal)
	end
	-- the round Reading Room in the middle
	vcyl(f, 18, 26, (mc * CFrame.new(0, 9, 6)).Position, C(236, 228, 210), M.Limestone)
	ball(f, 22, (mc * CFrame.new(0, 17, 6)).Position, C(200, 210, 215), M.Slate)
	-- portico: 12 columns + pediment over the middle
	for k = 0, 11 do
		vcyl(f, 18, 2.2, (mc * CFrame.new(-33 + k * 6, 9, -35)).Position, C(236, 230, 214), M.Limestone)
	end
	box(f, V(74, 2.4, 6), mc * CFrame.new(0, 19.2, -35), stone, M.Limestone)
	WB.lonPed(f, mc * CFrame.new(0, 20.4, -35), 40, 7, 5, stone)
	for k = 0, 3 do
		box(f, V(74, 0.6, 1.4), mc * CFrame.new(0, -1.3 + k * 0.4, -41 + k * 1.4), C(205, 198, 182), M.Limestone)
	end
	sign(f, "BRITISH MUSEUM · FREE ENTRY", mc * CFrame.new(0, 16, -32.3), V(24, 1.8, 0.3), C(40, 35, 30), C(240, 220, 160))
	-- exhibits round the court (each with a label)
	local function case(x, zz, h)
		local p = mc * CFrame.new(x, 0, zz)
		box(f, V(5, 3, 4), p * CFrame.new(0, 1.5, 0), C(40, 40, 46), M.Marble)
		box(f, V(5.2, h, 4.2), p * CFrame.new(0, 3 + h / 2, 0), C(210, 230, 240), M.Glass, { Transparency = 0.75 })
		return p * CFrame.new(0, 3, 0)
	end
	local rs = case(-22, -14, 6)
	local stoneP = box(f, V(2.6, 4, 0.9), rs * CFrame.new(0, 2, 0) * CFrame.Angles(math.rad(-6), 0, 0), C(45, 45, 50), M.Slate)
	for k = 0, 5 do
		box(f, V(2.2, 0.08, 0.95), rs * CFrame.new(0, 0.8 + k * 0.5, 0) * CFrame.Angles(math.rad(-6), 0, 0), C(80, 80, 86), M.Slate, { CanCollide = false })
	end
	label(stoneP, "🪨 THE ROSETTA STONE (196 BC)\nThe same words in 3 scripts — the key to reading hieroglyphs!", 5, C(255, 235, 170), 20, 3.5)
	-- a giant pharaoh head
	local ph = mc * CFrame.new(22, 0, -14)
	box(f, V(6, 3, 6), ph * CFrame.new(0, 1.5, 0), C(60, 50, 45), M.Granite)
	box(f, V(4.4, 5, 4), ph * CFrame.new(0, 5.5, 0), C(150, 110, 80), M.Granite)
	box(f, V(5.8, 4, 2.2), ph * CFrame.new(0, 5.2, 1.6), C(140, 100, 70), M.Granite) -- head-cloth
	local phl = box(f, V(1.2, 1, 1), ph * CFrame.new(0, 8.6, 0), C(150, 110, 80), M.Granite)
	label(phl, "🗿 Statue head of an Egyptian king (1250 BC)", 3, C(255, 235, 170), 16, 2)
	-- mummy cases
	for k = 0, 1 do
		local mp = case(-22 + k * 7, 14, 3)
		local mm = box(f, V(1.8, 1.2, 4.6), mp * CFrame.new(0, 0.6, 0), C(200, 160, 60), M.Metal)
		box(f, V(1.4, 0.3, 1.2), mp * CFrame.new(0, 1.3, -1.6), C(230, 190, 140), SMOOTH)
		if k == 0 then
			label(mm, "⚱️ Egyptian mummy cases", 3, C(255, 235, 170), 12, 1.6)
		end
	end
	-- Easter Island stone figure
	local ep = mc * CFrame.new(22, 0, 16)
	box(f, V(5, 1.6, 5), ep * CFrame.new(0, 0.8, 0), C(70, 70, 74), M.Granite)
	box(f, V(3.4, 7, 2.6), ep * CFrame.new(0, 5.1, 0), C(90, 80, 75), M.Basalt)
	box(f, V(3.6, 1.2, 3.2), ep * CFrame.new(0, 7.6, -0.4), C(80, 70, 65), M.Basalt) -- brow
	box(f, V(1, 2.4, 1.2), ep * CFrame.new(0, 6.4, -1.6), C(85, 75, 70), M.Basalt) -- nose
	local el = box(f, V(1, 1, 1), ep * CFrame.new(0, 9, 0), C(90, 80, 75), M.Basalt)
	label(el, "🗿 Stone figure from Easter Island", 2, C(255, 235, 170), 12, 1.6)
	-- Greek marble statues along the back
	for k = 0, 2 do
		local sp = mc * CFrame.new(-12 + k * 12, 0, 28)
		box(f, V(3, 3, 3), sp * CFrame.new(0, 1.5, 0), C(230, 226, 218), M.Marble)
		box(f, V(1.8, 4.2, 1.2), sp * CFrame.new(0, 5.1, 0), C(240, 238, 232), M.Marble)
		ball(f, 1.3, (sp * CFrame.new(0, 7.9, 0)).Position, C(240, 238, 232), M.Marble)
		box(f, V(2.6, 1.6, 1), sp * CFrame.new(0, 2.4 + 2.2, 0.1), C(236, 232, 225), M.Marble)
	end
	for k = 0, 5 do
		local p = (mc * CFrame.new(-26 + k * 10, 0, (k % 2 == 0) and -6 or 22)).Position
		addPerson({ zone = z.id, path = { p, p + V(8, 0, 4), p + V(-4, 0, -6) }, minY = o.Y - 20 })
	end
end

-- ST PAUL'S CATHEDRAL: west front with two towers, the nave, and the famous dome with a gallery you can stand on
WB.lonStPauls = function(z)
	local o = z.origin
	local f = folder("St Paul's Cathedral", z.folder)
	local stone = C(228, 224, 214)
	local lead = C(120, 128, 136)
	local cz = -143
	box(f, V(84, 28, 26), CFrame.new(o + V(-44, 14, cz)), stone, M.Limestone) -- nave and choir
	WB.lonGable(f, CFrame.new(o + V(-44, 28, cz)), 84, 5, 26, lead)
	box(f, V(22, 28, 40), CFrame.new(o + V(-40, 14, cz)), stone, M.Limestone) -- transepts
	-- the apse at the east end
	vcyl(f, 26, 22, o + V(-2, 13, cz), stone, M.Limestone)
	-- pilasters and windows along the sides
	for x = -82, -8, 7 do
		for _, sz in ipairs({ -1, 1 }) do
			box(f, V(1.4, 28, 0.8), CFrame.new(o + V(x, 14, cz + sz * 13.2)), stone:Lerp(C(255, 255, 255), 0.2), M.Limestone)
			box(f, V(3, 6, 0.3), CFrame.new(o + V(x + 3.5, 10, cz + sz * 13.1)), C(55, 60, 70), M.Glass)
			box(f, V(3, 4, 0.3), CFrame.new(o + V(x + 3.5, 21, cz + sz * 13.1)), C(55, 60, 70), M.Glass)
		end
	end
	-- WEST FRONT: two-storey portico, pediment and two bell towers
	local wx = -86
	for k = 0, 5 do
		vcyl(f, 12, 1.8, o + V(wx - 3, 6.5, cz - 10 + k * 4), C(236, 232, 224), M.Limestone)
		vcyl(f, 10, 1.6, o + V(wx - 3, 18.5, cz - 10 + k * 4), C(236, 232, 224), M.Limestone)
	end
	box(f, V(6, 1.4, 26), CFrame.new(o + V(wx - 3, 13.1, cz)), stone, M.Limestone)
	box(f, V(6, 1.4, 26), CFrame.new(o + V(wx - 3, 24.2, cz)), stone, M.Limestone)
	WB.lonPed(f, CFrame.new(o + V(wx - 3, 24.9, cz)) * CFrame.Angles(0, math.rad(90), 0), 26, 6, 5, stone)
	box(f, V(0.4, 10, 5), CFrame.new(o + V(wx - 0.8, 5.4, cz)), C(45, 30, 22), M.Wood)
	box(f, V(8, 0.6, 30), CFrame.new(o + V(wx - 4, 0.3, cz)), C(210, 205, 196), M.Limestone)
	for _, sz in ipairs({ -1, 1 }) do
		local tp = o + V(wx + 4, 0, cz + sz * 17)
		box(f, V(10, 40, 10), CFrame.new(tp + V(0, 20, 0)), stone, M.Limestone)
		vcyl(f, 10, 8, tp + V(0, 45, 0), stone, M.Limestone)
		for k = 0, 7 do
			local a = k * math.pi / 4
			vcyl(f, 8, 0.7, tp + V(math.cos(a) * 4.6, 45, math.sin(a) * 4.6), C(240, 238, 232), M.Limestone)
		end
		ball(f, 7, tp + V(0, 51, 0), lead, M.Slate)
		vcyl(f, 6, 1.6, tp + V(0, 56, 0), stone, M.Limestone)
		ball(f, 1.4, tp + V(0, 59.6, 0), C(212, 175, 55), M.Metal)
		box(f, V(0.3, 3, 3), CFrame.new(tp + V(-5.1, 32, 0)), C(30, 30, 34), SMOOTH) -- clock
	end
	-- THE DOME over the crossing
	local dc = o + V(-40, 0, cz)
	vcyl(f, 20, 36, dc + V(0, 38, 0), stone, M.Limestone) -- drum
	for k = 0, 23 do
		local a = k * math.pi / 12
		vcyl(f, 16, 1.2, dc + V(math.cos(a) * 19, 37, math.sin(a) * 19), C(240, 238, 232), M.Limestone)
	end
	box(f, V(1, 1, 1), CFrame.new(dc + V(0, 28, 0)), stone, M.Limestone)
	vcyl(f, 6, 30, dc + V(0, 51, 0), stone, M.Limestone) -- upper drum (Stone Gallery level)
	ball(f, 32, dc + V(0, 54, 0), lead, M.Slate) -- the dome
	for k = 0, 15 do
		local a = k * math.pi / 8
		box(f, V(0.4, 14, 0.6), CFrame.lookAt(dc + V(math.cos(a) * 13.5, 63, math.sin(a) * 13.5), dc + V(0, 75, 0)) * CFrame.Angles(math.rad(-90), 0, 0), lead:Lerp(C(255, 255, 255), 0.15), M.Metal, { CanCollide = false })
	end
	-- lantern, golden ball and cross
	vcyl(f, 10, 6, dc + V(0, 75, 0), stone, M.Limestone)
	for k = 0, 7 do
		local a = k * math.pi / 4
		vcyl(f, 8, 0.6, dc + V(math.cos(a) * 3.3, 75, math.sin(a) * 3.3), C(240, 238, 232), M.Limestone)
	end
	ball(f, 4, dc + V(0, 81.5, 0), lead, M.Slate)
	ball(f, 2.4, dc + V(0, 84.4, 0), C(212, 175, 55), M.Metal)
	box(f, V(0.6, 4, 0.6), CFrame.new(dc + V(0, 87.2, 0)), C(212, 175, 55), M.Metal)
	box(f, V(2.4, 0.6, 0.6), CFrame.new(dc + V(0, 88, 0)), C(212, 175, 55), M.Metal)
	-- STONE GALLERY: a walkway with a balustrade around the base of the dome (lift up from the west door)
	local gy = 54
	for k = 0, 23 do
		local a = k * math.pi / 12
		local cf = CFrame.new(dc + V(0, gy, 0)) * CFrame.Angles(0, -a, 0)
		box(f, V(6.2, 1, 5.2), cf * CFrame.new(0, -0.5, -18.6), C(215, 210, 200), M.Limestone)
		box(f, V(5.2, 3.2, 0.6), cf * CFrame.new(0, 1.6, -21), C(236, 232, 224), M.Limestone)
	end
	local up = box(f, V(4, 7, 3), CFrame.new(o + V(wx - 10, 3.5, cz + 9)), C(70, 55, 40), M.Wood)
	label(up, "🛗 Up to the STONE GALLERY\naround the dome, 53 m up", 5, C(255, 230, 170), 14, 2.5)
	prompt(up, "Go up the dome 🛗", "St Paul's Stone Gallery", "towerLift", "stpauls:0:1")
	local downDoor = box(f, V(3, 5, 0.6), CFrame.new(dc + V(0, gy + 2.5, -16.4)), C(70, 55, 40), M.Wood)
	prompt(downDoor, "Go back down 🛗", "Cathedral floor", "towerLift", "stpauls:1:0")
	WB.lifts = WB.lifts or {}
	WB.lifts.stpauls = {
		zone = "london", heights = { [0] = 0, [1] = 53 },
		names = { [0] = "the cathedral steps", [1] = "the STONE GALLERY around the dome" },
		spots = {
			[0] = CFrame.lookAt(o + V(wx - 12, 3, cz + 4), o + V(wx - 30, 3, cz + 4)),
			[1] = CFrame.lookAt(dc + V(0, gy + 3, -19), dc + V(0, gy + 3, -40)),
		},
		xp = "St Paul's dome", post = "Walking round the dome of St Paul's Cathedral, high over the Thames ⛪🌆",
	}
	for k = 0, 3 do
		local p = o + V(wx - 14, 0.4, cz - 8 + k * 5)
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, o + V(wx, 0.4, cz)), wave = k == 0 })
	end
	addPerson({ zone = z.id, cf = CFrame.lookAt(dc + V(5, gy, -19), dc + V(5, gy, -40)) })
end

-- TOWER OF LONDON: walls with round towers, the White Tower (1078), Traitors' Gate, ravens, Beefeaters
-- and the JEWEL HOUSE with the Crown Jewels inside
WB.lonTower = function(z)
	local o = z.origin
	local f = folder("Tower of London", z.folder)
	local wallC, white, lead = C(176, 168, 150), C(232, 226, 210), C(110, 116, 120)
	local x1, x2, z1, z2 = 126, 204, -170, -126
	local Hw, t = 10, 2.5
	box(f, V(x2 - x1 - 4, 0.3, z2 - z1 - 4), CFrame.new(o + V((x1 + x2) / 2, 0.15 + LIFT, (z1 + z2) / 2)), C(86, 130, 66), M.Grass, { CanCollide = false })
	-- curtain walls (gap in the west wall for the gate)
	local function wall(a, b)
		local mid, len = (a + b) / 2, (b - a).Magnitude
		local cf = CFrame.lookAt(o + mid + V(0, Hw / 2, 0), o + b + V(0, Hw / 2, 0))
		box(f, V(t, Hw, len), cf, wallC, M.Cobblestone)
		for d = -len / 2 + 1.5, len / 2 - 1.5, 3 do
			box(f, V(t, 1.6, 1.4), cf * CFrame.new(0, Hw / 2 + 0.8, d), wallC, M.Cobblestone)
		end
	end
	wall(V(x1, 0, z1), V(x2, 0, z1))
	wall(V(x1, 0, z2), V(x2, 0, z2))
	wall(V(x2, 0, z1), V(x2, 0, z2))
	wall(V(x1, 0, z1), V(x1, 0, -153))
	wall(V(x1, 0, -143), V(x1, 0, z2))
	-- round towers at the corners and along the walls
	for _, p in ipairs({ V(x1, 0, z1), V(x2, 0, z1), V(x1, 0, z2), V(x2, 0, z2), V(165, 0, z2), V(x2, 0, -148), V(x1, 0, -156), V(x1, 0, -140) }) do
		vcyl(f, 15, 9, o + p + V(0, 7.5, 0), wallC, M.Cobblestone)
		for k = 0, 7 do
			local a = k * math.pi / 4
			box(f, V(1.4, 1.6, 1.4), CFrame.new(o + p + V(math.cos(a) * 4, 15.8, math.sin(a) * 4)), wallC, M.Cobblestone)
		end
	end
	-- TRAITORS' GATE: the water gate in the river wall
	box(f, V(12, 9, 3), CFrame.new(o + V(178, 4.5, z1 - 0.4)), C(35, 40, 42), M.Slate)
	for k = -2, 2 do
		box(f, V(0.4, 8, 0.4), CFrame.new(o + V(178 + k * 2.4, 4.4, z1 - 2)), C(30, 30, 30), M.Metal)
	end
	box(f, V(22, 16, 8), CFrame.new(o + V(178, 8, z1 + 4)), wallC, M.Cobblestone) -- St Thomas's Tower
	WB.lonGable(f, CFrame.new(o + V(178, 16, z1 + 4)), 22, 4, 8, lead)
	local tg = box(f, V(1, 1, 1), CFrame.new(o + V(178, 10, z1 - 1)), wallC, M.Cobblestone, { Transparency = 1, CanCollide = false })
	label(tg, "⚓ TRAITORS' GATE", 2, C(255, 220, 180), 10, 1.4)
	-- THE WHITE TOWER
	local wt = o + V(152, 0, -152)
	box(f, V(24, 28, 20), CFrame.new(wt + V(0, 14, 0)), white, M.Limestone)
	for _, q in ipairs({ { -1, -1, false }, { 1, -1, false }, { -1, 1, false }, { 1, 1, true } }) do
		local tp = wt + V(q[1] * 12, 0, q[2] * 10)
		if q[3] then
			vcyl(f, 36, 7, tp + V(0, 18, 0), white, M.Limestone)
		else
			box(f, V(5.4, 36, 5.4), CFrame.new(tp + V(0, 18, 0)), white, M.Limestone)
		end
		ball(f, 6, tp + V(0, 37.5, 0), lead, M.Slate) -- lead cupola
		WB.lonSpire(f, tp + V(0, 39.5, 0), 1.6, 4, 3, lead, C(212, 175, 55))
	end
	for _, face in ipairs({ { V(0, 0, -10.1), true }, { V(0, 0, 10.1), true }, { V(-12.1, 0, 0), false }, { V(12.1, 0, 0), false } }) do
		for _, wy in ipairs({ 9, 17, 24 }) do
			for k = -2, 2 do
				local off = face[2] and V(k * 4.2, wy, 0) or V(0, wy, k * 3.4)
				box(f, face[2] and V(1.3, 2.6, 0.3) or V(0.3, 2.6, 1.3), CFrame.new(wt + face[1] + off), C(40, 40, 44), M.Slate)
			end
		end
	end
	for x = -11, 11, 2.2 do
		for _, sz in ipairs({ -1, 1 }) do
			box(f, V(1.1, 1.4, 1.2), CFrame.new(wt + V(x, 28.7, sz * 9.4)), white, M.Limestone)
		end
	end
	box(f, V(5, 0.8, 12), CFrame.new(wt + V(-6, 4, -15)) * CFrame.Angles(math.rad(-20), 0, 0), C(120, 85, 55), M.WoodPlanks) -- wooden entrance stair
	vcyl(f, 12, 0.4, wt + V(0, 34, 0), C(240, 240, 240), M.Metal)
	box(f, V(0.2, 3.4, 6), CFrame.new(wt + V(0, 38, 3.1)), C(30, 50, 140), M.Fabric)
	box(f, V(0.22, 0.9, 6), CFrame.new(wt + V(0, 38, 3.1)), C(205, 30, 40), M.Fabric)
	box(f, V(0.22, 3.4, 0.9), CFrame.new(wt + V(0, 38, 3.1)), C(205, 30, 40), M.Fabric)
	-- ravens on the lawn (the legend says the kingdom falls if they ever leave!)
	for k = 0, 4 do
		local rp = o + V(140 + k * 9, 0.6, -132 - (k % 2) * 4)
		local rcf = CFrame.lookAt(rp, rp + V(math.cos(k * 1.7), 0, math.sin(k * 1.7)))
		box(f, V(0.7, 0.7, 1.4), rcf * CFrame.new(0, 0.35, 0), C(15, 15, 18), SMOOTH)
		ball(f, 0.6, (rcf * CFrame.new(0, 0.85, -0.7)).Position, C(15, 15, 18), SMOOTH)
		box(f, V(0.15, 0.15, 0.5), rcf * CFrame.new(0, 0.8, -1.15), C(40, 40, 40), SMOOTH)
		if k == 0 then
			local rl = box(f, V(0.2, 0.2, 0.2), rcf * CFrame.new(0, 2, 0), C(15, 15, 18), SMOOTH, { Transparency = 1, CanCollide = false })
			label(rl, "🐦‍⬛ The Tower ravens", 1, C(220, 220, 230), 8, 1.2)
		end
	end
	-- JEWEL HOUSE: walk in and see the crowns, orb and sceptre
	local jc = CFrame.lookAt(o + V(184, 0.3, -135), o + V(184, 0.3, -200))
	WB.lonHall(f, jc, 30, 12, 9, C(150, 120, 95), M.Brick, 5, 7, { floor = C(90, 20, 30), floorMat = M.Fabric, roof = lead })
	sign(f, "👑 JEWEL HOUSE · THE CROWN JEWELS", jc * CFrame.new(0, 8, -6.9), V(14, 1.4, 0.3), C(90, 20, 30), C(240, 210, 120))
	local function crown(cf, capC)
		local gold = C(225, 185, 60)
		vcyl(f, 0.6, 2, (cf * CFrame.new(0, 0.3, 0)).Position, gold, M.Metal)
		ball(f, 1.6, (cf * CFrame.new(0, 0.9, 0)).Position, capC, M.Fabric)
		for k = 0, 1 do
			box(f, V(0.18, 1.4, 1.9), cf * CFrame.new(0, 1.1, 0) * CFrame.Angles(0, k * math.pi / 2, 0), gold, M.Metal)
		end
		box(f, V(0.18, 0.6, 0.18), cf * CFrame.new(0, 2.1, 0), gold, M.Metal)
		box(f, V(0.5, 0.18, 0.18), cf * CFrame.new(0, 2.15, 0), gold, M.Metal)
		for k = 0, 5 do
			local a = k * math.pi / 3
			ball(f, 0.32, (cf * CFrame.new(math.cos(a) * 1, 0.3, math.sin(a) * 1)).Position, ({ C(220, 30, 40), C(40, 80, 220), C(40, 180, 90) })[k % 3 + 1], M.Neon, { CanCollide = false })
		end
	end
	for i, item in ipairs({ { -9, "👑 The coronation crown" }, { 0, "👑 The state crown (over 2,800 diamonds!)" }, { 9, "🔮 Royal orb & sceptre" } }) do
		local pc = jc * CFrame.new(item[1], 0, 3)
		box(f, V(4, 3.2, 3), pc * CFrame.new(0, 1.6, 0), C(30, 20, 40), M.Fabric)
		box(f, V(2.4, 0.5, 2.4), pc * CFrame.new(0, 3.45, 0), C(90, 30, 110), M.Fabric) -- cushion
		local caseP = box(f, V(4.2, 3.6, 3.2), pc * CFrame.new(0, 5.2, 0), C(220, 235, 245), M.Glass, { Transparency = 0.8 })
		if i < 3 then
			crown(pc * CFrame.new(0, 3.7, 0), i == 1 and C(90, 30, 110) or C(150, 20, 40))
		else
			ball(f, 1.3, (pc * CFrame.new(-0.6, 4.4, 0)).Position, C(225, 185, 60), M.Metal)
			box(f, V(0.2, 0.7, 0.2), pc * CFrame.new(-0.6, 5.3, 0), C(225, 185, 60), M.Metal)
			box(f, V(0.2, 0.2, 2.6), pc * CFrame.new(0.8, 3.85, 0), C(225, 185, 60), M.Metal)
			ball(f, 0.5, (pc * CFrame.new(0.8, 3.85, -1.4)).Position, C(230, 240, 255), M.Neon)
		end
		label(caseP, item[2], 3, C(255, 225, 140), 12, 1.6)
		local l = Instance.new("SpotLight")
		l.Face, l.Angle, l.Range, l.Brightness = Enum.NormalId.Bottom, 50, 10, 2
		l.Parent = caseP
	end
	for k = -1, 1, 2 do
		box(f, V(24, 0.2, 0.2), jc * CFrame.new(0, 2.6, k * 0.5 - 0.5), C(170, 20, 30), M.Fabric) -- rope barrier
	end
	sign(f, "TOWER OF LONDON · SINCE 1078", CFrame.new(o + V(x1 - 1.4, 12, -148)) * CFrame.Angles(0, math.rad(90), 0), V(16, 1.6, 0.3), C(30, 30, 34), C(240, 220, 160))
	-- Beefeaters (Yeoman Warders) at the gate, the Jewel House and walking the green
	addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(x1 + 3, 0.4, -148), o + V(x1 - 20, 0.4, -148)), beefeater = true })
	addPerson({ zone = z.id, cf = CFrame.lookAt((jc * CFrame.new(-4, 0, -8)).Position + V(0, 0.1, 0), (jc * CFrame.new(-4, 0, -20)).Position + V(0, 0.1, 0)), beefeater = true })
	addPerson({ zone = z.id, path = { o + V(134, 0.4, -164), o + V(196, 0.4, -164), o + V(196, 0.4, -146), o + V(134, 0.4, -146) }, minY = o.Y - 20, beefeater = true })
	for k = 0, 3 do
		local p = o + V(136 + k * 7, 0.4, -138)
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, wt + V(0, 0.4, 0)), wave = k == 3 })
	end
end

-- THE THAMES WHEEL (a giant observation wheel). The wheel and its 24 glass pods turn on each player's
-- screen (see LondonFX.lua); you can ride one all the way round.
WB.lonWheel = function(z)
	local o = z.origin
	local f = folder("Thames Wheel", z.folder)
	local hub = o + V(-190, 76, -292)
	local R, RP, NP = 64, 69, 24
	local white, steel = C(240, 242, 245), C(205, 210, 216)
	-- the A-frame leg and back-stay cables (do not move)
	for _, sx in ipairs({ -1, 1 }) do
		local foot = o + V(-190 + sx * 30, 0, -334)
		box(f, V(3.4, 3.4, (hub - foot).Magnitude), CFrame.lookAt((hub + foot) / 2, hub), white, M.Metal)
		box(f, V(8, 3, 8), CFrame.new(foot + V(0, 1.5, 0)), C(150, 150, 150), M.Concrete)
		local anchor = o + V(-190 + sx * 12, 0, -372)
		box(f, V(0.4, 0.4, (hub - anchor).Magnitude), CFrame.lookAt((hub + anchor) / 2, hub), C(60, 60, 64), M.Metal)
	end
	local spindle = box(f, V(10, 5, 5), CFrame.new(hub) * CFrame.Angles(0, math.rad(90), 0), steel, M.Metal)
	spindle.Shape = Enum.PartType.Cylinder
	-- the turning wheel
	local wheel = Instance.new("Model")
	wheel.Name = "Wheel"
	local N = 40
	local seg = 2 * math.pi * R / N + 0.4
	for i = 0, N - 1 do
		local a = i * 2 * math.pi / N
		for _, dz in ipairs({ -2.2, 2.2 }) do
			box(wheel, V(1.4, seg, 1.4), CFrame.new(hub) * CFrame.Angles(0, 0, a) * CFrame.new(R, 0, dz), white, M.Metal)
		end
		if i % 2 == 0 then
			box(wheel, V(0.6, 0.6, 4.4), CFrame.new(hub) * CFrame.Angles(0, 0, a) * CFrame.new(R, 0, 0), white, M.Metal)
			box(wheel, V(R - 3, 0.22, 0.22), CFrame.new(hub) * CFrame.Angles(0, 0, a) * CFrame.new(R / 2 + 1.5, 0, (i % 4 == 0) and -2 or 2), C(170, 175, 182), M.Metal)
		end
	end
	for i = 0, NP - 1 do
		local a = i * 2 * math.pi / NP
		box(wheel, V(5.4, 0.8, 0.8), CFrame.new(hub) * CFrame.Angles(0, 0, a) * CFrame.new(R + 2.6, 0, 0), steel, M.Metal) -- pod mount arm
	end
	local hubDisc = box(wheel, V(5.4, 9, 9), CFrame.new(hub) * CFrame.Angles(0, math.rad(90), 0), steel, M.Metal)
	hubDisc.Shape = Enum.PartType.Cylinder
	wheel.Parent = f
	-- the pods (kept level as the wheel turns)
	for i = 0, NP - 1 do
		local a = i * 2 * math.pi / NP
		local pc = hub + V(math.cos(a) * RP, math.sin(a) * RP, 0)
		local pod = Instance.new("Model")
		pod.Name = "Pod" .. (i + 1)
		local g = box(pod, V(10, 8, 8), CFrame.new(pc) * CFrame.Angles(0, math.rad(90), 0), C(195, 225, 240), M.Glass, { Transparency = 0.62, CanCollide = false, Reflectance = 0.1 })
		g.Shape = Enum.PartType.Cylinder
		for _, dz in ipairs({ -5, 5 }) do
			ball(pod, 8, pc + V(0, 0, dz), C(195, 225, 240), M.Glass, { Transparency = 0.62, CanCollide = false })
		end
		box(pod, V(6.4, 0.4, 11), CFrame.new(pc + V(0, -2.6, 0)), C(90, 95, 100), M.Metal)
		box(pod, V(1.6, 1.1, 5), CFrame.new(pc + V(0, -1.9, 0)), C(70, 70, 76), M.Wood)
		box(pod, V(2.2, 1, 3), CFrame.new(pc + V(0, 4.2, 0)), white, M.Metal)
		pod:SetAttribute("Angle", a)
		pod:SetAttribute("Center", pc)
		pod.Parent = f
	end
	f:SetAttribute("Hub", hub)
	f:SetAttribute("PodR", RP)
	CollectionService:AddTag(f, "ThamesWheel")
	-- boarding platform, steps and the ticket kiosk
	local plat = o + V(-190, 0, -306)
	box(f, V(22, 4.6, 12), CFrame.new(plat + V(0, 2.3, 0)), C(205, 205, 210), M.Concrete)
	box(f, V(22, 0.3, 12), CFrame.new(plat + V(0, 4.75, 0)), C(140, 145, 150), M.Metal)
	for k = 0, 5 do
		box(f, V(8, 0.8, 1.6), CFrame.new(plat + V(0, 0.4 + k * 0.76, -6 - 9.6 + k * 1.6)), C(180, 180, 185), M.Concrete)
	end
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.4, 3, 12), CFrame.new(plat + V(sx * 11, 6.4, 0)), C(150, 190, 210), M.Glass, { Transparency = 0.5 })
	end
	local kiosk = box(f, V(5, 7, 3), CFrame.new(plat + V(-7, 8.4, -3)), C(30, 90, 160), M.Metal)
	box(f, V(5.4, 0.6, 3.4), CFrame.new(plat + V(-7, 12.2, -3)), white, M.Metal)
	label(kiosk, "🎡 THE THAMES WHEEL\nride a glass pod 135 m high!", 6, C(200, 230, 255), 16, 3)
	prompt(kiosk, "Ride the Thames Wheel 🎡", "Glass pod · free", "thamesWheel")
	WB.thamesWheel = { model = f, arrive = CFrame.lookAt(plat + V(4, 7.8, -2), plat + V(4, 7.8, 10)) }
	for k = 0, 3 do
		local p = o + V(-206 + k * 4, 0.4, -322)
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, p + V(0, 0, 10)) })
	end
end

-- BANKSIDE GALLERY: a modern-art gallery inside an old brick power station (tall chimney, giant Turbine Hall,
-- and a top-floor terrace with river views)
WB.lonBankside = function(z)
	local o = z.origin
	local f = folder("Bankside Gallery", z.folder)
	local brick = C(125, 72, 52)
	local hc = CFrame.lookAt(o + V(-40, 0.3, -385), o + V(-140, 0.3, -385)) -- door at the west end
	WB.lonHall(f, hc, 50, 120, 36, brick, M.Brick, 14, 14, { floor = C(110, 110, 112), floorMat = M.Concrete })
	-- tall slot windows on the river side and the glass light-box on the roof
	for x = -96, 16, 8 do
		if math.abs(x + 40) > 9 then
			box(f, V(2, 20, 0.3), CFrame.new(o + V(x, 16, -359.8)), C(40, 50, 60), M.Glass)
		end
	end
	box(f, V(118, 6, 20), CFrame.new(o + V(-40, 40, -385)), C(220, 232, 240), M.Glass, { Transparency = 0.25 })
	-- the chimney
	local ch = o + V(-40, 0, -352)
	box(f, V(12, 99, 12), CFrame.new(ch + V(0, 49.5, 0)), brick, M.Brick)
	for y = 20, 90, 14 do
		box(f, V(1.4, 10, 0.3), CFrame.new(ch + V(0, y, 6.05)), C(40, 50, 60), M.Glass)
	end
	box(f, V(12.6, 4, 12.6), CFrame.new(ch + V(0, 97, 0)), C(200, 225, 255), M.Neon, { Transparency = 0.2 })
	sign(f, "BANKSIDE GALLERY · MODERN ART · FREE", CFrame.new(o + V(-40, 26, -345.6)) * CFrame.Angles(0, math.pi, 0), V(30, 2.2, 0.3), C(20, 20, 22), C(255, 255, 255))
	-- inside: a giant glowing sun at the far end, colourful sculptures, paintings along the walls
	local sun = box(f, V(0.6, 28, 28), hc * CFrame.new(0, 18, 58) * CFrame.Angles(0, math.rad(90), 0), C(255, 150, 50), M.Neon)
	sun.Shape = Enum.PartType.Cylinder
	local sl = Instance.new("PointLight")
	sl.Range, sl.Brightness, sl.Color = 50, 1.5, C(255, 170, 90)
	sl.Parent = sun
	local cols = { C(230, 40, 50), C(40, 120, 230), C(250, 210, 40), C(40, 180, 110), C(240, 240, 240) }
	for k = 0, 5 do
		local b = hc * CFrame.new(((k % 2) * 2 - 1) * 12, 0, -34 + k * 13)
		box(f, V(4, 4, 4), b * CFrame.new(0, 2, 0), cols[k % 5 + 1], SMOOTH)
		box(f, V(3, 3, 3), b * CFrame.new(0, 5.5, 0) * CFrame.Angles(0, math.rad(30), math.rad(20)), cols[(k + 2) % 5 + 1], SMOOTH)
		ball(f, 2.4, (b * CFrame.new(0, 8.4, 0)).Position, cols[(k + 3) % 5 + 1], SMOOTH)
	end
	for k = 0, 9 do
		local sp = CFrame.new((hc * CFrame.new(0, 0.5 + k * 1.1, 30)).Position) * CFrame.Angles(0, k * 0.55, 0)
		box(f, V(7, 0.8, 2), sp * CFrame.new(3.5, 0, 0), C(200, 30, 40), SMOOTH) -- spiral sculpture
	end
	local arts = {
		{ { C(230, 40, 40), C(250, 220, 40), C(30, 60, 160) }, "🟥 Colour blocks (1930)" },
		{ { C(20, 20, 20), C(240, 240, 240), C(20, 20, 20) }, "⬛ Black & white (1915)" },
		{ { C(255, 120, 160), C(255, 220, 80), C(80, 200, 220) }, "🎨 Pop-art soup (1962)" },
		{ { C(70, 40, 120), C(220, 80, 50), C(30, 20, 40) }, "🌌 Red on dark (1958)" },
	}
	for i, a in ipairs(arts) do
		local sx = i <= 2 and 1 or -1
		local zz = (i % 2 == 0) and -20 or 10
		WB.lonPainting(f, hc * CFrame.new(sx * 23.4, 10, zz) * CFrame.Angles(0, sx > 0 and math.pi / 2 or -math.pi / 2, 0), 12, 9, a[1], a[2])
	end
	-- top-floor river terrace (lift from inside the hall)
	local ty = 30
	box(f, V(36, 1, 7), CFrame.new(o + V(-72, ty - 0.5, -356.5)), C(150, 150, 155), M.Concrete)
	box(f, V(36, 3.4, 0.4), CFrame.new(o + V(-72, ty + 1.7, -353.2)), C(190, 220, 235), M.Glass, { Transparency = 0.5 })
	local lu = box(f, V(4, 7, 3), hc * CFrame.new(-18, 3.5, -50), C(30, 30, 34), M.Metal)
	label(lu, "🛗 Lift to the river terrace", 5, C(220, 220, 220), 12, 1.6)
	prompt(lu, "Lift to the terrace 🛗", "River views", "towerLift", "bankside:0:1")
	local ld = box(f, V(4, 6, 0.6), CFrame.new(o + V(-88, ty + 3, -359.6)), C(30, 30, 34), M.Metal)
	prompt(ld, "Lift down 🛗", "Turbine Hall", "towerLift", "bankside:1:0")
	WB.lifts = WB.lifts or {}
	WB.lifts.bankside = {
		zone = "london", heights = { [0] = 0, [1] = 30 },
		names = { [0] = "the Turbine Hall", [1] = "the top-floor RIVER TERRACE" },
		spots = {
			[0] = (hc * CFrame.new(-12, 3, -44)) * CFrame.Angles(0, math.pi, 0),
			[1] = CFrame.lookAt(o + V(-72, ty + 3, -356), o + V(-72, ty + 3, -250)),
		},
		xp = "Gallery terrace", post = "Art and river views at the Bankside Gallery 🎨🌉",
	}
	for k = 0, 5 do
		local p = (hc * CFrame.new(-14 + (k % 3) * 14, 0.3, -20 + k * 10)).Position
		addPerson({ zone = z.id, path = { p, p + V(6, 0, 6), p + V(-6, 0, 3) }, minY = o.Y - 20 })
	end
end

-- BOROUGH MARKET: a food market under a green iron-and-glass roof by London Bridge
WB.lonMarket = function(z)
	local o = z.origin
	local f = folder("Borough Market", z.folder)
	local green, cream = C(40, 90, 60), C(236, 228, 205)
	local x1, x2, z1, z2 = 130, 200, -314, -284
	local cz = (z1 + z2) / 2
	box(f, V(x2 - x1, 0.3, z2 - z1), CFrame.new(o + V((x1 + x2) / 2, 0.15 + LIFT, cz)), C(150, 140, 125), M.Cobblestone, { CanCollide = false })
	for x = x1, x2, 10 do
		for _, zz in ipairs({ z1, z2 }) do
			vcyl(f, 12, 1, o + V(x, 6, zz), green, M.Metal)
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		local rcf = CFrame.new(o + V((x1 + x2) / 2, 15, cz + s * 8)) * CFrame.Angles(math.rad(s * 22), 0, 0)
		box(f, V(x2 - x1 + 4, 0.4, 17.5), rcf, C(200, 225, 215), M.Glass, { Transparency = 0.4 })
		for x = x1, x2, 5 do
			box(f, V(0.4, 0.5, 17.5), CFrame.new(V(x - (x1 + x2) / 2, 0, 0)) * rcf * CFrame.new(0, 0.3, 0), green, M.Metal)
		end
	end
	box(f, V(x2 - x1 + 4, 0.8, 0.8), CFrame.new(o + V((x1 + x2) / 2, 12, z1)), green, M.Metal)
	box(f, V(x2 - x1 + 4, 0.8, 0.8), CFrame.new(o + V((x1 + x2) / 2, 12, z2)), green, M.Metal)
	-- entrance arch at the west end (from London Bridge)
	box(f, V(1.4, 16, 1.4), CFrame.new(o + V(x1 - 2, 8, cz - 7)), green, M.Metal)
	box(f, V(1.4, 16, 1.4), CFrame.new(o + V(x1 - 2, 8, cz + 7)), green, M.Metal)
	sign(f, "BOROUGH MARKET", CFrame.new(o + V(x1 - 2, 15, cz)) * CFrame.Angles(0, math.rad(90), 0), V(15, 2.4, 0.6), green, cream)
	-- stalls on both sides of the aisle
	local foods = {
		{ "🧀 Cheese", C(250, 210, 90) }, { "🥧 Pies", C(190, 130, 70) }, { "🍓 Strawberries", C(220, 40, 50) },
		{ "🥐 Bakery", C(220, 170, 100) }, { "🍫 Chocolate", C(90, 50, 30) }, { "🍯 Honey", C(240, 180, 40) },
		{ "🫒 Olives", C(90, 110, 40) }, { "🍩 Doughnuts", C(240, 130, 170) },
	}
	for i, fd in ipairs(foods) do
		local row = i <= 4 and -1 or 1
		local x = x1 + 8 + ((i - 1) % 4) * 14
		local sp = o + V(x, 0, cz + row * 9)
		local face = CFrame.lookAt(sp, sp + V(0, 0, -row))
		box(f, V(10, 3.2, 3), face * CFrame.new(0, 1.6, 0), C(120, 85, 55), M.Wood)
		box(f, V(10.6, 0.3, 4.2), face * CFrame.new(0, 7, 0.4) * CFrame.Angles(math.rad(12), 0, 0), i % 2 == 0 and C(30, 90, 60) or C(150, 30, 40), M.Fabric)
		for k = -1, 1, 2 do
			box(f, V(0.3, 4, 0.3), face * CFrame.new(k * 5, 5, -1.4), C(50, 50, 50), M.Metal)
		end
		sign(f, fd[1], face * CFrame.new(0, 4.8, -1.4), V(7, 1.3, 0.2), cream, C(40, 40, 40))
		for k = -2, 2 do
			ball(f, 1, (face * CFrame.new(k * 1.8, 3.7, -0.4)).Position, fd[2], SMOOTH)
		end
		addPerson({ zone = z.id, cf = face * CFrame.new(0, 0.4, 2.6) * CFrame.Angles(0, 0, 0) })
	end
	-- two working food counters (fish & chips)
	snackStand(f, o + V(x2 - 5, 0, cz - 9), o + V(x2 - 5, 0, cz), "london")
	-- shoppers
	for k = 0, 4 do
		local p = o + V(x1 + 6 + k * 13, 0.4, cz + ((k % 2) * 2 - 1) * 2)
		addPerson({ zone = z.id, path = { p, p + V(20, 0, 0), p + V(-8, 0, 0) }, minY = o.Y - 20, umbrella = k == 2 })
	end
end

-- THE SHARD: glass pyramid tower, the tallest in London, with the viewing deck 244 m up
WB.lonShard = function(z)
	local o = z.origin
	local f = folder("The Shard", z.folder)
	local c = o + V(145, 0, -392)
	local H, B = 350, 56
	local glassC = C(172, 196, 214)
	local deck0, deck1 = 240, 260
	local function w(y)
		return B * (1 - 0.86 * y / H)
	end
	for y0 = 0, H - 30, 10 do
		local ww = w(y0 + 5)
		if y0 >= deck0 and y0 < deck1 then
			-- the viewing deck: hollow, with glass walls all round
			for _, q in ipairs({ { V(ww, 10, 0.5), V(0, 0, ww / 2) }, { V(ww, 10, 0.5), V(0, 0, -ww / 2) }, { V(0.5, 10, ww), V(ww / 2, 0, 0) }, { V(0.5, 10, ww), V(-ww / 2, 0, 0) } }) do
				box(f, q[1], CFrame.new(c + q[2] + V(0, y0 + 5, 0)), C(200, 220, 235), M.Glass, { Transparency = 0.55, Reflectance = 0.15 })
			end
		else
			box(f, V(ww, 10, ww), CFrame.new(c + V(0, y0 + 5, 0)), glassC, M.Glass, { Reflectance = 0.4 })
			if y0 % 40 == 0 then
				box(f, V(ww + 0.3, 0.5, ww + 0.3), CFrame.new(c + V(0, y0 + 0.25, 0)), C(220, 225, 230), M.Metal)
			end
		end
	end
	box(f, V(w(deck0), 1, w(deck0)), CFrame.new(c + V(0, deck0 + 0.5, 0)), C(60, 60, 66), M.Marble)
	box(f, V(w(deck1), 1, w(deck1)), CFrame.new(c + V(0, deck1 - 0.5, 0)), C(230, 230, 232), M.SmoothPlastic)
	-- the broken "shards" at the very top
	local tw = w(H - 30)
	for _, q in ipairs({ { V(1, 0, 0), 90 }, { V(-1, 0, 0), 90 }, { V(0, 0, 1), 0 }, { V(0, 0, -1), 0 } }) do
		local p = c + q[1] * (tw / 2 - 1) + V(0, H - 30 + 22, 0)
		box(f, V(tw * 0.8, 44, 0.6), CFrame.new(p) * CFrame.Angles(0, math.rad(q[2]), 0), glassC, M.Glass, { Transparency = 0.2, Reflectance = 0.4 })
	end
	-- base entrance and the lifts
	local door = box(f, V(8, 9, 0.6), CFrame.new(c + V(0, 4.5, B / 2 + 0.2)), C(40, 45, 50), M.Glass)
	label(door, "🔺 THE SHARD\nViewing deck · 244 m · London's highest view", 6, C(210, 230, 255), 18, 3)
	prompt(door, "Lift to the viewing deck 🛗", "The Shard · 244 m", "towerLift", "shard:0:1")
	local wd = w(deck0)
	box(f, V(5, 9, 5), CFrame.new(c + V(0, deck0 + 5.5, 0)), C(40, 40, 46), M.Metal) -- lift core
	local dd = box(f, V(3.6, 7, 0.4), CFrame.new(c + V(0, deck0 + 4.5, 2.7)), C(200, 200, 205), M.Metal)
	prompt(dd, "Lift down 🛗", "Ground floor", "towerLift", "shard:1:0")
	for _, q in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		local bp = c + V(q[1] * (wd / 2 - 3), deck0 + 1, q[2] * (wd / 2 - 3))
		box(f, V(3, 1, 1.2), CFrame.new(bp + V(0, 0.5, 0)), C(120, 90, 60), M.Wood)
	end
	WB.lifts = WB.lifts or {}
	WB.lifts.shard = {
		zone = "london", heights = { [0] = 0, [1] = 244 },
		names = { [0] = "the ground floor", [1] = "the VIEWING DECK" },
		spots = {
			[0] = CFrame.lookAt(c + V(0, 3, B / 2 + 6), c + V(0, 3, B / 2 + 30)),
			[1] = CFrame.lookAt(c + V(0, deck0 + 4, 6.5), o + V(220, deck0 + 4, -230)),
		},
		xp = "The Shard", post = "On the viewing deck of the SHARD — 244 m above London! I can see Tower Bridge 🔺🌉",
	}
	addPerson({ zone = z.id, cf = CFrame.lookAt(c + V(-6, deck0 + 1, 6), c + V(-30, deck0 + 1, 30)), wave = true })
	addPerson({ zone = z.id, cf = CFrame.lookAt(c + V(6, deck0 + 1, -6), c + V(30, deck0 + 1, -30)) })
end

-- SKY DOME GARDEN: the top-heavy tower with a free glass garden on the 35th floor
WB.lonSkyGarden = function(z)
	local o = z.origin
	local f = folder("Sky Dome Garden", z.folder)
	local c = o + V(165, 0, -55)
	local H = 150
	for k = 0, 14 do
		local t = (k + 0.5) / 15
		local ww, dd = 34 + 12 * t ^ 1.5, 28 + 10 * t ^ 1.5
		box(f, V(ww, 10, dd), CFrame.new(c + V(0, k * 10 + 5, 0)), C(150, 172, 184), M.Glass, { Reflectance = 0.35 })
		box(f, V(ww + 0.2, 0.6, dd + 0.2), CFrame.new(c + V(0, k * 10 + 0.3, 0)), C(215, 220, 225), M.Metal)
	end
	local W, D = 46, 38
	box(f, V(W, 1, D), CFrame.new(c + V(0, H + 0.5, 0)), C(205, 200, 190), M.Limestone)
	-- glass walls and the sloping glass roof (high at the front, facing the river)
	local gl = { Transparency = 0.6, Reflectance = 0.1 }
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V((W - 6) / 2, 26, 0.5), CFrame.new(c + V(sx * (W + 6) / 4, H + 13, -D / 2)), C(200, 225, 235), M.Glass, gl)
	end
	box(f, V(6, 17, 0.5), CFrame.new(c + V(0, H + 17.5, -D / 2)), C(200, 225, 235), M.Glass, gl)
	box(f, V(W, 16, 0.5), CFrame.new(c + V(0, H + 8, D / 2)), C(200, 225, 235), M.Glass, gl)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.5, 26, D), CFrame.new(c + V(sx * W / 2, H + 13, 0)), C(200, 225, 235), M.Glass, gl)
	end
	local roof = CFrame.lookAt(c + V(0, H + 21, 0), c + V(0, H + 21 + (26 - 16), -D))
	box(f, V(W + 1, 0.5, math.sqrt(D * D + 100) + 1), roof, C(210, 230, 240), M.Glass, { Transparency = 0.5 })
	for x = -W / 2, W / 2, 4.6 do
		box(f, V(0.3, 0.6, math.sqrt(D * D + 100) + 1), roof * CFrame.new(x, 0.3, 0), C(240, 240, 240), M.Metal)
	end
	-- terraced gardens up both sides, trees, a café bar, benches at the front window
	for _, sx in ipairs({ -1, 1 }) do
		for k = 0, 2 do
			box(f, V(8, 2 * (k + 1), 20 - k * 6), CFrame.new(c + V(sx * (W / 2 - 5), H + 1 + (k + 1), 4 + k * 3)), C(90, 120, 60), M.LeafyGrass)
		end
		tree(f, c + V(sx * (W / 2 - 5), H + 7, 10), C(70, 120, 60), 9)
		palm(f, c + V(sx * (W / 2 - 4), H + 3, -4))
	end
	box(f, V(14, 3.4, 3), CFrame.new(c + V(0, H + 2.7, 14)), C(40, 40, 44), M.Marble)
	sign(f, "☕ SKY CAFÉ", CFrame.new(c + V(0, H + 7, 18.5)) * CFrame.Angles(0, math.pi, 0), V(8, 1.4, 0.3), C(40, 40, 44), C(255, 230, 160))
	for x = -12, 12, 8 do
		box(f, V(5, 1, 1.6), CFrame.new(c + V(x, H + 1.5, -D / 2 + 4)), C(120, 85, 55), M.Wood)
	end
	-- outdoor balcony on the river side
	box(f, V(30, 1, 6), CFrame.new(c + V(0, H + 0.5, -D / 2 - 3)), C(190, 185, 175), M.Limestone)
	box(f, V(30, 3.4, 0.4), CFrame.new(c + V(0, H + 2.7, -D / 2 - 5.8)), C(190, 220, 235), M.Glass, { Transparency = 0.5 })
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.4, 3.4, 6), CFrame.new(c + V(sx * 15, H + 2.7, -D / 2 - 3)), C(190, 220, 235), M.Glass, { Transparency = 0.5 })
	end
	local doorP = box(f, V(6, 8, 0.6), CFrame.new(c + V(0, 5, -14.4)), C(40, 45, 50), M.Glass)
	label(doorP, "🌿 SKY DOME GARDEN\nfree garden on the 35th floor", 6, C(190, 255, 190), 16, 3)
	prompt(doorP, "Lift to the garden 🛗", "Sky Dome Garden · 35th floor", "towerLift", "skygarden:0:1")
	local dd = box(f, V(4, 7, 3), CFrame.new(c + V(0, H + 4.5, 8)), C(60, 60, 66), M.Metal)
	prompt(dd, "Lift down 🛗", "Street level", "towerLift", "skygarden:1:0")
	WB.lifts = WB.lifts or {}
	WB.lifts.skygarden = {
		zone = "london", heights = { [0] = 0, [1] = 155 },
		names = { [0] = "the street", [1] = "the SKY DOME GARDEN" },
		spots = {
			[0] = CFrame.lookAt(c + V(0, 3, -20), c + V(0, 3, -40)),
			[1] = CFrame.lookAt(c + V(0, H + 4, 2), c + V(0, H + 4, -60)),
		},
		xp = "Sky Dome Garden", post = "A garden in the clouds! Sky Dome Garden on the 35th floor 🌿🏙️",
	}
	for k = 0, 3 do
		local p = c + V(-10 + k * 7, H + 1, -D / 2 + 7)
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, p + V(0, 0, -20)), wave = k == 1 })
	end
	-- THE "GHERKIN" next door: a bullet-shaped glass tower with spiral bands
	local g = o + V(275, 0, -55)
	local GH = 180
	for k = 0, 19 do
		local t = (k + 0.5) / 20
		local d = (24 + 14 * math.sin(math.pi * (0.15 + 0.7 * t))) * (1 - 0.75 * t ^ 3)
		vcyl(f, 9.2, d, g + V(0, k * 9 + 4.5, 0), C(90, 140, 160), M.Glass, { Reflectance = 0.35 })
		for s = 0, 1 do
			local a = k * 0.35 + s * math.pi
			box(f, V(d * 0.35, 9.2, 0.5), CFrame.new(g + V(math.cos(a) * (d / 2 + 0.05), k * 9 + 4.5, math.sin(a) * (d / 2 + 0.05))) * CFrame.Angles(0, -a + math.pi / 2, 0), C(30, 50, 70), M.Glass)
		end
	end
	ball(f, 8, g + V(0, GH, 0), C(40, 60, 80), M.Glass)
end

-- a Union-flag style flag on a pole (simplified)
WB.lonFlag = function(parent, pos, h, along)
	vcyl(parent, h, 0.4, pos + V(0, h / 2, 0), C(240, 240, 240), M.Metal)
	local fc = CFrame.new(pos + V(0, h - 1.6, 0)) * CFrame.Angles(0, along and math.rad(90) or 0, 0) * CFrame.new(2.6, 0, 0)
	box(parent, V(5, 3, 0.15), fc, C(25, 45, 130), M.Fabric, { CanCollide = false })
	box(parent, V(5, 0.9, 0.18), fc, C(245, 245, 245), M.Fabric, { CanCollide = false })
	box(parent, V(0.9, 3, 0.18), fc, C(245, 245, 245), M.Fabric, { CanCollide = false })
	box(parent, V(5, 0.45, 0.2), fc, C(200, 25, 35), M.Fabric, { CanCollide = false })
	box(parent, V(0.45, 3, 0.2), fc, C(200, 25, 35), M.Fabric, { CanCollide = false })
end

-- BUCKINGHAM PALACE, the King's Guard, the golden memorial, The Mall, St James's Park and Green Park
WB.lonRoyal = function(z)
	local o = z.origin
	local f = folder("Buckingham Palace", z.folder)
	local stone = C(226, 220, 204)
	local cz = -20
	local fx = -472 -- the front of the palace (faces east, +X)
	box(f, V(40, 28, 124), CFrame.new(o + V(fx - 20, 14, cz)), stone, M.Limestone)
	box(f, V(41, 1.6, 125), CFrame.new(o + V(fx - 20, 28.8, cz)), stone:Lerp(C(255, 255, 255), 0.2), M.Limestone)
	for _, wy in ipairs({ 6, 13.5, 21 }) do
		box(f, V(0.3, 3.6, 120), CFrame.new(o + V(fx + 0.15, wy, cz)), C(45, 50, 58), M.Glass)
	end
	for zz = cz - 60, cz + 60, 6 do
		box(f, V(1, 25, 1.4), CFrame.new(o + V(fx + 0.5, 13.5, zz)), stone:Lerp(C(255, 255, 255), 0.25), M.Limestone)
	end
	-- centre: columns, pediment, the famous balcony with its red drape
	for k = 0, 5 do
		vcyl(f, 17, 2, o + V(fx + 2.4, 15.5, cz - 10 + k * 4), C(236, 232, 222), M.Limestone)
	end
	box(f, V(5, 1.6, 26), CFrame.new(o + V(fx + 2.4, 24.6, cz)), stone, M.Limestone)
	WB.lonPed(f, CFrame.new(o + V(fx + 2.4, 25.4, cz)) * CFrame.Angles(0, math.rad(90), 0), 26, 5, 4, stone)
	box(f, V(3.4, 0.6, 22), CFrame.new(o + V(fx + 2, 12, cz)), stone, M.Limestone)
	box(f, V(0.3, 1.4, 22), CFrame.new(o + V(fx + 3.6, 13, cz)), stone, M.Limestone)
	box(f, V(0.2, 2.4, 18), CFrame.new(o + V(fx + 3.8, 11, cz)), C(170, 20, 30), M.Fabric, { CanCollide = false })
	box(f, V(0.4, 8, 5), CFrame.new(o + V(fx + 0.2, 4, cz)), C(30, 26, 24), M.Wood)
	-- the Royal Standard on the roof
	local fp = o + V(fx - 20, 29.6, cz)
	vcyl(f, 12, 0.4, fp + V(0, 6, 0), C(240, 240, 240), M.Metal)
	for i, col in ipairs({ C(200, 25, 35), C(240, 200, 40), C(30, 60, 160), C(200, 25, 35) }) do
		local qx, qy = ((i - 1) % 2) * 3, math.floor((i - 1) / 2) * -2
		box(f, V(0.15, 2, 3), CFrame.new(fp + V(0, 11 + qy, 1.6 + qx)), col, M.Fabric, { CanCollide = false })
	end
	-- forecourt (gravel), black-and-gold railings and gates
	box(f, V(32, 0.3, 124), CFrame.new(o + V(fx + 16, 0.15 + LIFT, cz)), C(215, 205, 185), M.Pebble, { CanCollide = false })
	local rx = fx + 32
	local gates = { cz - 35, cz, cz + 35 }
	local function nearGate(zz)
		for _, g in ipairs(gates) do
			if math.abs(zz - g) < 5 then
				return g
			end
		end
	end
	box(f, V(1.2, 1.2, 124), CFrame.new(o + V(rx, 0.6, cz)), C(30, 30, 32), M.Metal)
	box(f, V(0.5, 0.4, 124), CFrame.new(o + V(rx, 6.6, cz)), C(212, 175, 55), M.Metal)
	for zz = cz - 61, cz + 61, 2.5 do
		if not nearGate(zz) then
			box(f, V(0.3, 6, 0.3), CFrame.new(o + V(rx, 3.6, zz)), C(25, 25, 28), M.Metal)
		end
	end
	for _, g in ipairs(gates) do
		for _, sz in ipairs({ -1, 1 }) do
			box(f, V(3, 9, 3), CFrame.new(o + V(rx, 4.5, g + sz * 5.5)), stone, M.Limestone)
			ball(f, 1.6, o + V(rx, 9.8, g + sz * 5.5), C(212, 175, 55), M.Metal)
		end
		box(f, V(0.4, 7, 8), CFrame.new(o + V(rx, 3.5, g)), C(25, 25, 28), M.Metal)
		ball(f, 2, o + V(rx + 0.3, 5.6, g), C(212, 175, 55), M.Metal) -- gold crest
	end
	for _, sz in ipairs({ -1, 1 }) do
		box(f, V(32, 6, 0.5), CFrame.new(o + V(fx + 16, 3, cz + sz * 62)), C(25, 25, 28), M.Metal, { Transparency = 0.3 })
	end
	-- sentry boxes with guards, and a patrol marching up and down
	for _, zz in ipairs({ cz - 16, cz + 16 }) do
		local sp = o + V(fx + 7, 0, zz)
		box(f, V(4, 9, 4), CFrame.new(sp + V(0, 4.5, 0)), C(55, 60, 66), M.Wood)
		box(f, V(4.6, 1, 4.6), CFrame.new(sp + V(0, 9.5, 0)), C(55, 60, 66), M.Wood)
		addPerson({ zone = z.id, cf = CFrame.lookAt(sp + V(3.5, 0.4, 0), sp + V(20, 0.4, 0)), kingsGuard = true })
	end
	for k = 0, 3 do
		local x = fx + 14 + (k % 2) * 3
		addPerson({ zone = z.id, path = { o + V(x, 0.4, cz - 50 + k * 2), o + V(x, 0.4, cz + 50), o + V(x, 0.4, cz - 50) }, minY = o.Y - 20, kingsGuard = true })
	end
	local info = box(f, V(6, 4, 0.5), CFrame.new(o + V(rx + 8, 2.5, cz + 44)) * CFrame.Angles(0, math.rad(-90), 0), C(30, 40, 80), M.Metal)
	label(info, "👑 BUCKINGHAM PALACE\n💂 Watch the King's Guard!", 4, C(255, 225, 150), 16, 3)
	-- tourists at the railings
	for k = 0, 7 do
		local p = o + V(rx + 3, 0.4, cz - 50 + k * 13)
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, p + V(-10, 0, 0)), wave = k % 3 == 0 })
	end
	-- THE MEMORIAL: white marble with a golden winged figure on top
	local m = o + V(-405, 0, cz)
	vcyl(f, 1.2, 44, m + V(0, 0.6, 0), C(225, 222, 215), M.Marble)
	vcyl(f, 0.3, 40, m + V(0, 1.3, 0), C(60, 130, 170), M.Glass, { Transparency = 0.3, CanCollide = false })
	box(f, V(14, 4, 14), CFrame.new(m + V(0, 3, 0)), C(236, 234, 228), M.Marble)
	box(f, V(9, 10, 9), CFrame.new(m + V(0, 10, 0)), C(240, 238, 232), M.Marble)
	box(f, V(6, 4, 6), CFrame.new(m + V(0, 17, 0)), C(236, 234, 228), M.Marble)
	for _, s in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
		local sp = m + V(s[1] * 6, 5, s[2] * 6)
		box(f, V(2.4, 3.4, 2.4), CFrame.new(sp + V(0, 1.7, 0)), C(244, 242, 236), M.Marble)
		ball(f, 1.4, sp + V(0, 4, 0), C(244, 242, 236), M.Marble)
	end
	local gold = C(220, 180, 60)
	box(f, V(1.6, 3.4, 1.2), CFrame.new(m + V(0, 20.7, 0)), gold, M.Metal, { Reflectance = 0.3 })
	ball(f, 1.1, m + V(0, 23, 0), gold, M.Metal, { Reflectance = 0.3 })
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(3.6, 2.2, 0.3), CFrame.new(m + V(sx * 2, 22, 0.5)) * CFrame.Angles(0, 0, math.rad(sx * -30)), gold, M.Metal, { Reflectance = 0.3 })
	end
	-- THE MALL (red road) with trees and flags
	box(f, V(40, 0.4, 20), CFrame.new(o + V(-362, 0.05 + LIFT, cz)), C(165, 72, 58), M.Asphalt, { CanCollide = false })
	for x = -380, -346, 11 do
		for _, sz in ipairs({ -1, 1 }) do
			tree(f, o + V(x, 0, cz + sz * 15), C(80, 115, 58), 13)
			WB.lonFlag(f, o + V(x + 5, 0, cz + sz * 11), 9, true)
		end
	end
	-- ST JAMES'S PARK with its lake, a blue footbridge and pelicans
	waterRect(z, -425, -150, -360, -118)
	box(f, V(4, 0.8, 36), CFrame.new(o + V(-392, 1.2, -134)), C(60, 90, 140), M.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.3, 1.6, 36), CFrame.new(o + V(-392 + sx * 1.9, 2.4, -134)), C(60, 90, 140), M.Metal)
	end
	for k = 0, 2 do
		local pp = o + V(-415 + k * 6, 0.6, -116)
		ball(f, 1.6, pp + V(0, 0.8, 0), C(245, 245, 245), SMOOTH)
		ball(f, 0.8, pp + V(0.9, 2.1, 0), C(245, 245, 245), SMOOTH)
		box(f, V(1.6, 0.3, 0.4), CFrame.new(pp + V(1.9, 2, 0)), C(240, 170, 60), SMOOTH)
	end
	local pl = box(f, V(0.4, 0.4, 0.4), CFrame.new(o + V(-409, 3, -116)), C(245, 245, 245), SMOOTH, { Transparency = 1, CanCollide = false })
	label(pl, "🦢 The park's famous pelicans", 1, C(255, 255, 255), 10, 1.4)
	for k = 0, 15 do
		local a = k / 16 * math.pi * 2
		tree(f, o + V(-392 + math.cos(a) * 44, 0, -134 + math.sin(a) * 26), C(70, 110, 55), rng:NextNumber(10, 15))
	end
	-- GREEN PARK: trees and striped deckchairs
	for k = 0, 11 do
		tree(f, o + V(-420 + (k % 4) * 22, 0, 30 + math.floor(k / 4) * 28), C(75, 112, 55), rng:NextNumber(11, 15))
	end
	for k = 0, 7 do
		local dp = o + V(-410 + k * 6, 0, 52 + (k % 2) * 3)
		local dc = CFrame.new(dp) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0)
		box(f, V(2, 0.3, 2.4), dc * CFrame.new(0, 1, 0), C(40, 130, 70), M.Fabric)
		box(f, V(2, 0.3, 2.6), dc * CFrame.new(0, 2, 1.4) * CFrame.Angles(math.rad(60), 0, 0), C(240, 240, 240), M.Fabric)
	end
	for k = 0, 3 do
		local p = o + V(-425 + k * 20, 0.4, 70)
		addPerson({ zone = z.id, path = { p, p + V(20, 0, 25), p + V(-10, 0, -40) }, minY = o.Y - 20, umbrella = k % 2 == 0 })
	end
end

-- HYDE PARK & KENSINGTON GARDENS: the Serpentine lake with pedal boats, the Round Pond with toy boats,
-- and KENSINGTON PALACE (red brick, golden gates)
WB.lonParks = function(z)
	local o = z.origin
	local f = folder("Hyde Park", z.folder)
	-- the Serpentine (a long bending lake)
	waterRect(z, -780, -150, -720, -120)
	waterRect(z, -730, -136, -670, -104)
	waterRect(z, -680, -118, -610, -88)
	for k = 0, 3 do
		local bp = o + V(-712 + k * 9, 0.3, -118)
		box(f, V(3, 1.2, 5), CFrame.new(bp), C(40, 120, 200), M.Plastic, { CanCollide = false })
		box(f, V(2.4, 1, 1.4), CFrame.new(bp + V(0, 1, 0.6)), C(245, 245, 245), M.Plastic, { CanCollide = false })
	end
	local bh = o + V(-700, 0, -95)
	box(f, V(18, 7, 8), CFrame.new(bh + V(0, 3.5, 0)), C(235, 230, 220), M.Wood)
	WB.lonGable(f, CFrame.new(bh + V(0, 7, 0)), 18, 3, 8, C(60, 90, 70))
	sign(f, "🚣 PEDAL BOATS", CFrame.new(bh + V(0, 5, -4.2)), V(10, 1.4, 0.3), C(240, 240, 235), C(30, 80, 140))
	-- paths and lots of trees
	box(f, V(400, 0.3, 6), CFrame.new(o + V(-800, 0.15 + LIFT, -60)), C(205, 195, 170), M.Pavement, { CanCollide = false })
	box(f, V(6, 0.3, 260), CFrame.new(o + V(-780, 0.15 + LIFT, -40)), C(205, 195, 170), M.Pavement, { CanCollide = false })
	for _ = 1, 46 do
		local x, zz = rng:NextNumber(-990, -600), rng:NextNumber(-175, 115)
		local inLake = (x > -790 and x < -600 and zz > -158 and zz < -80)
		local nearPalace = (x < -895 and zz > -70 and zz < 30) or (math.abs(x + 860) < 32 and math.abs(zz + 20) < 32)
		local onPath = math.abs(zz + 60) < 8 or math.abs(x + 780) < 8
		if not (inLake or nearPalace or onPath) then
			tree(f, o + V(x, 0, zz), C(70 + rng:NextInteger(0, 20), 110, 55), rng:NextNumber(11, 17))
		end
	end
	-- the Round Pond with toy sailing boats and swans
	local rp = o + V(-860, 0, -20)
	pcall(function()
		Terrain:FillCylinder(CFrame.new(rp + V(0, -3, 0)), 6, 22, M.Air)
		Terrain:FillCylinder(CFrame.new(rp + V(0, -2.5, 0)), 5, 22, M.Water)
	end)
	for k = 0, 23 do
		local a = k * math.pi / 12
		box(f, V(1.2, 0.6, 6), CFrame.new(rp + V(math.cos(a) * 22.4, 0.2, math.sin(a) * 22.4)) * CFrame.Angles(0, -a, 0), C(190, 185, 170), M.Limestone)
	end
	for k = 0, 2 do
		local bp = rp + V(-8 + k * 8, 0.3, -4 + k * 4)
		box(f, V(0.8, 0.5, 2), CFrame.new(bp), C(160, 60, 40), M.Wood, { CanCollide = false })
		wedge(f, V(0.1, 2.2, 1.4), CFrame.new(bp + V(0, 1.4, 0)), C(250, 250, 250), M.Fabric)
	end
	for k = 0, 1 do
		local sp = rp + V(6 - k * 12, 0.5, 8)
		ball(f, 1.4, sp, C(250, 250, 250), SMOOTH)
		box(f, V(0.3, 1.6, 0.3), CFrame.new(sp + V(0.5, 1.2, 0)), C(250, 250, 250), SMOOTH)
		box(f, V(0.3, 0.3, 0.6), CFrame.new(sp + V(0.5, 2, -0.3)), C(240, 140, 40), SMOOTH)
	end
	-- KENSINGTON PALACE
	local kp = o + V(-930, 0, -20)
	local brick, white = C(150, 70, 55), C(240, 236, 226)
	box(f, V(30, 22, 70), CFrame.new(kp + V(-15, 11, 0)), brick, M.Brick)
	WB.lonGable(f, CFrame.new(kp + V(-15, 22, 0)) * CFrame.Angles(0, math.rad(90), 0), 70, 6, 30, C(70, 75, 80))
	for _, wy in ipairs({ 5, 11.5, 18 }) do
		for zz = -32, 32, 5 do
			box(f, V(0.3, 3.6, 2.2), CFrame.new(kp + V(0.15, wy, zz)), C(40, 45, 55), M.Glass)
			box(f, V(0.4, 4.2, 2.8), CFrame.new(kp + V(0.05, wy, zz)), white, M.Limestone)
		end
	end
	for _, zz in ipairs({ -35, 35 }) do
		box(f, V(1, 22, 1.6), CFrame.new(kp + V(0.4, 11, zz)), white, M.Limestone)
	end
	box(f, V(2, 4, 18), CFrame.new(kp + V(1, 22, 0)), brick, M.Brick)
	WB.lonPed(f, CFrame.new(kp + V(1, 24, 0)) * CFrame.Angles(0, math.rad(90), 0), 18, 4, 2, white)
	box(f, V(0.4, 7, 4), CFrame.new(kp + V(0.3, 3.5, 0)), C(30, 26, 24), M.Wood)
	-- golden gates and flower beds in front
	local gx = kp.X - o.X + 26
	for _, sz in ipairs({ -1, 1 }) do
		box(f, V(2.4, 8, 2.4), CFrame.new(o + V(gx, 4, -20 + sz * 7)), brick, M.Brick)
		ball(f, 1.6, o + V(gx, 8.8, -20 + sz * 7), C(220, 180, 60), M.Metal)
		box(f, V(0.6, 1, 40), CFrame.new(o + V(gx, 0.5, -20 + sz * 27)), C(25, 25, 28), M.Metal)
		for zz = -20 + sz * 9, -20 + sz * 46, sz * 2.4 do
			box(f, V(0.25, 5, 0.25), CFrame.new(o + V(gx, 2.5, zz)), C(25, 25, 28), M.Metal)
		end
	end
	box(f, V(0.4, 7, 11.6), CFrame.new(o + V(gx, 3.5, -20)), C(210, 170, 60), M.Metal, { Transparency = 0.15 })
	for k = 0, 5 do
		local bed = o + V(gx - 18 + (k % 3) * 0, 0.4, -50 + k * 12)
		box(f, V(8, 0.6, 6), CFrame.new(bed), ({ C(220, 50, 80), C(250, 200, 50), C(150, 80, 200) })[k % 3 + 1], M.Grass)
	end
	-- a white marble statue of a queen in front of the palace
	local sp = kp + V(12, 0, 0)
	box(f, V(4, 4, 4), CFrame.new(sp + V(0, 2, 0)), C(230, 228, 222), M.Marble)
	box(f, V(1.8, 4.6, 1.6), CFrame.new(sp + V(0, 6.3, 0)), C(244, 242, 236), M.Marble)
	ball(f, 1.3, sp + V(0, 9.2, 0), C(244, 242, 236), M.Marble)
	local kl = box(f, V(6, 4, 0.5), CFrame.new(o + V(gx + 4, 2.5, -4)) * CFrame.Angles(0, math.rad(-90), 0), C(30, 40, 80), M.Metal)
	label(kl, "🏰 KENSINGTON PALACE\na royal home in Kensington Gardens", 4, C(255, 225, 150), 16, 3)
	-- people out for a walk (some with umbrellas, it's London!)
	for k = 0, 7 do
		local p = o + V(-890 + k * 34, 0.4, -60 + ((k % 2) * 2 - 1) * 2)
		addPerson({ zone = z.id, path = { p, p + V(40, 0, 0), p + V(-20, 0, 0) }, minY = o.Y - 20, umbrella = k % 3 == 0 })
	end
end

-- NATURAL HISTORY MUSEUM: a cathedral of nature in terracotta stripes; inside the great hall,
-- a blue whale skeleton dives from the ceiling and a long-necked dinosaur skeleton stands on the floor
WB.lonNHM = function(z)
	local o = z.origin
	local f = folder("Natural History Museum", z.folder)
	local terra, band, slate = C(214, 190, 158), C(112, 124, 142), C(70, 80, 92)
	local zf = 200 -- front (faces the park, -Z)
	for _, wing in ipairs({ { -814, 52 }, { -706, 52 } }) do
		box(f, V(wing[2], 24, 60), CFrame.new(o + V(wing[1], 12, zf + 30)), terra, M.Brick)
		WB.lonGable(f, CFrame.new(o + V(wing[1], 24, zf + 30)), wing[2], 6, 60, slate)
		for _, wy in ipairs({ 7, 16 }) do
			for x = wing[1] - wing[2] / 2 + 4, wing[1] + wing[2] / 2 - 4, 6 do
				box(f, V(2.4, 4.4, 0.3), CFrame.new(o + V(x, wy, zf - 0.15)), C(40, 45, 55), M.Glass)
			end
		end
	end
	for _, by in ipairs({ 3, 11.5, 20 }) do
		box(f, V(160, 1, 0.3), CFrame.new(o + V(-760, by, zf - 0.2)), band, M.Brick)
	end
	-- end pavilions
	for _, x in ipairs({ -836, -684 }) do
		box(f, V(14, 32, 14), CFrame.new(o + V(x, 16, zf + 6)), terra, M.Brick)
		WB.lonSpire(f, o + V(x, 32, zf + 6), 14, 10, 5, slate)
	end
	-- the great hall (walk-in) with its two tall towers and the round-arched entrance
	local hc = CFrame.lookAt(o + V(-760, 0.3, zf + 30), o + V(-760, 0.3, zf - 30))
	WB.lonHall(f, hc, 56, 60, 34, terra, M.Brick, 12, 16, { floor = C(200, 195, 185), floorMat = M.Limestone, roof = slate })
	for _, by in ipairs({ 3, 11.5, 20, 28.5 }) do
		box(f, V(56, 1, 0.3), CFrame.new(o + V(-760, by, zf - 0.2)), band, M.Brick)
	end
	local arch = box(f, V(0.6, 12, 12), CFrame.new(o + V(-760, 16, zf - 0.3)) * CFrame.Angles(0, math.rad(90), 0), C(170, 150, 120), M.Brick)
	arch.Shape = Enum.PartType.Cylinder
	box(f, V(12, 6, 0.5), CFrame.new(o + V(-760, 19, zf - 0.35)), C(40, 45, 55), M.Glass)
	for _, x in ipairs({ -776, -744 }) do
		box(f, V(10, 58, 10), CFrame.new(o + V(x, 29, zf + 2)), terra, M.Brick)
		for _, by in ipairs({ 3, 11.5, 20, 28.5, 37, 45.5 }) do
			box(f, V(10.3, 1, 10.3), CFrame.new(o + V(x, by, zf + 2)), band, M.Brick)
		end
		box(f, V(2, 8, 0.3), CFrame.new(o + V(x, 44, zf - 3.1)), C(40, 45, 55), M.Glass)
		WB.lonSpire(f, o + V(x, 58, zf + 2), 10, 14, 6, slate, C(212, 175, 55))
	end
	for k = 0, 3 do
		box(f, V(30, 0.6, 1.6), CFrame.new(o + V(-760, 0.3 - 0.0, zf - 2 - k * 1.6)), C(190, 185, 175), M.Limestone)
	end
	sign(f, "NATURAL HISTORY MUSEUM · FREE ENTRY", CFrame.new(o + V(-760, 26, zf - 0.4)), V(26, 2, 0.3), C(60, 50, 40), C(245, 230, 190))
	-- grand staircase at the back of the hall
	for k = 0, 9 do
		box(f, V(16, 0.8 * (10 - k), 2), hc * CFrame.new(0, 0.4 * (10 - k), 27.5 - k * 2), C(205, 200, 190), M.Limestone)
	end
	-- BLUE WHALE skeleton hanging from the ceiling, diving towards the door
	local bone = C(236, 230, 214)
	local function bonePt(t)
		return hc * CFrame.new(math.sin(t * math.pi * 1.2) * 3, 22 + 3 * math.sin(t * math.pi), -22 + t * 44)
	end
	box(f, V(5, 2.6, 8), bonePt(0) * CFrame.new(0, -0.6, -2), bone, SMOOTH, { CanCollide = false }) -- skull
	box(f, V(0.8, 0.8, 9), bonePt(0) * CFrame.new(-2.2, -1.8, -3), bone, SMOOTH, { CanCollide = false }) -- jaws
	box(f, V(0.8, 0.8, 9), bonePt(0) * CFrame.new(2.2, -1.8, -3), bone, SMOOTH, { CanCollide = false })
	for k = 1, 26 do
		local t = k / 26
		local s = 1.7 * (1 - t * 0.7)
		local p = bonePt(t)
		box(f, V(s, s, 1.2), p, bone, SMOOTH, { CanCollide = false })
		if k >= 2 and k <= 11 then
			for _, sx in ipairs({ -1, 1 }) do
				box(f, V(0.35, 5, 0.35), p * CFrame.new(sx * 1.8, -2, 0) * CFrame.Angles(0, 0, math.rad(sx * 22)), bone, SMOOTH, { CanCollide = false })
			end
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.6, 0.6, 6), bonePt(0.18) * CFrame.new(sx * 4, -2.5, 0) * CFrame.Angles(0, math.rad(sx * 40), 0), bone, SMOOTH, { CanCollide = false })
	end
	for _, cy in ipairs({ -12, 12 }) do
		box(f, V(0.1, 34 - 24, 0.1), hc * CFrame.new(0, 29, cy), C(60, 60, 60), M.Metal, { CanCollide = false }) -- hanging wires
	end
	local wl = box(f, V(1, 1, 1), hc * CFrame.new(10, 4, -10), bone, SMOOTH, { Transparency = 1, CanCollide = false })
	label(wl, "🐋 BLUE WHALE SKELETON\nthe biggest animal that ever lived — 25 m long!", 0, C(200, 230, 255), 18, 3)
	-- DINOSAUR skeleton (long neck, long tail) on a plinth
	local dp = hc * CFrame.new(-12, 0, -8)
	box(f, V(26, 1, 8), dp * CFrame.new(0, 0.5, 0), C(60, 60, 66), M.Marble)
	for _, q in ipairs({ { -4, -2 }, { -4, 2 }, { 4, -2 }, { 4, 2 } }) do
		vcyl(f, 7, 0.9, (dp * CFrame.new(q[1], 4.5, q[2])).Position, bone, SMOOTH)
	end
	for k = -4, 4 do
		box(f, V(1.3, 1.3, 1.3), dp * CFrame.new(k * 1.2, 8.6, 0), bone, SMOOTH)
		if math.abs(k) <= 3 then
			for _, sz in ipairs({ -1, 1 }) do
				box(f, V(0.3, 3, 0.3), dp * CFrame.new(k * 1.2, 7.2, sz * 1) * CFrame.Angles(math.rad(sz * -20), 0, 0), bone, SMOOTH)
			end
		end
	end
	for k = 1, 10 do
		box(f, V(1, 1, 1) * (1.2 - k * 0.06), dp * CFrame.new(5 + k * 1.1, 8.6 + k * 0.9, 0), bone, SMOOTH)
	end
	box(f, V(2, 1, 1), dp * CFrame.new(17.5, 18.2, 0), bone, SMOOTH)
	for k = 1, 14 do
		box(f, V(1, 1, 1) * (1.1 - k * 0.06), dp * CFrame.new(-5 - k * 1.1, 8.6 - k * 0.35, 0), bone, SMOOTH)
	end
	local dl = box(f, V(1, 1, 1), dp * CFrame.new(0, 1.5, 4.5), bone, SMOOTH, { Transparency = 1, CanCollide = false })
	label(dl, "🦕 LONG-NECKED DINOSAUR skeleton", 2, C(255, 235, 170), 14, 1.8)
	for k = 0, 5 do
		local p = (hc * CFrame.new(-18 + k * 7, 0.3, -18 + (k % 3) * 10)).Position
		addPerson({ zone = z.id, path = { p, p + V(6, 0, 8), p + V(-5, 0, 3) }, minY = o.Y - 20, wave = k == 2 })
	end
end

-- WINDSOR CASTLE (a royal day trip by the Thames): the Round Tower on its mound, walls and towers,
-- St George's Chapel, the State Apartments and the Long Walk
WB.lonWindsor = function(z)
	local o = z.origin
	local f = folder("Windsor Castle", z.folder)
	local stone, dark = C(186, 180, 166), C(150, 144, 132)
	local x1, x2, z1, z2 = -1235, -1025, -172, -40
	local Hw = 14
	local function wall(a, b)
		local mid, len = (a + b) / 2, (b - a).Magnitude
		local cf = CFrame.lookAt(o + mid + V(0, Hw / 2, 0), o + b + V(0, Hw / 2, 0))
		box(f, V(3, Hw, len), cf, stone, M.Cobblestone)
		for d = -len / 2 + 2, len / 2 - 2, 5 do
			box(f, V(3, 2, 2.2), cf * CFrame.new(0, Hw / 2 + 1, d), stone, M.Cobblestone)
		end
	end
	wall(V(x1, 0, z1), V(x2, 0, z1))
	wall(V(x2, 0, z1), V(x2, 0, z2))
	wall(V(x1, 0, z1), V(x1, 0, z2))
	wall(V(x1, 0, z2), V(-1137, 0, z2))
	wall(V(-1123, 0, z2), V(x2, 0, z2))
	for _, p in ipairs({ V(x1, 0, z1), V(x2, 0, z1), V(x1, 0, z2), V(x2, 0, z2), V(-1130, 0, z1), V(x1, 0, -106), V(x2, 0, -106), V(-1180, 0, z2), V(-1075, 0, z2) }) do
		box(f, V(12, 22, 12), CFrame.new(o + p + V(0, 11, 0)), stone, M.Cobblestone)
		for _, q in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 }, { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } }) do
			box(f, V(2.2, 2.2, 2.2), CFrame.new(o + p + V(q[1] * 5, 23.1, q[2] * 5)), stone, M.Cobblestone)
		end
	end
	-- the north gate with its two towers and the guards
	for _, sx in ipairs({ -1, 1 }) do
		vcyl(f, 24, 10, o + V(-1130 + sx * 10, 12, z2), stone, M.Cobblestone)
	end
	box(f, V(12, 6, 4), CFrame.new(o + V(-1130, 17, z2)), stone, M.Cobblestone)
	for _, sx in ipairs({ -1, 1 }) do
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(-1130 + sx * 4, 0.4, z2 + 4), o + V(-1130 + sx * 4, 0.4, z2 + 30)), kingsGuard = true })
	end
	-- grass inside, and the mound with the ROUND TOWER
	box(f, V(x2 - x1 - 4, 0.3, z2 - z1 - 4), CFrame.new(o + V((x1 + x2) / 2, 0.15 + LIFT, (z1 + z2) / 2)), C(90, 135, 68), M.Grass, { CanCollide = false })
	local rt = o + V(-1130, 0, -106)
	pcall(function()
		Terrain:FillCylinder(CFrame.new(rt + V(0, 7, 0)), 14, 26, M.Grass)
		Terrain:FillCylinder(CFrame.new(rt + V(0, 3, 0)), 6, 32, M.Grass)
	end)
	vcyl(f, 28, 30, rt + V(0, 26, 0), stone, M.Cobblestone)
	for k = 0, 17 do
		local a = k * math.pi / 9
		box(f, V(2.6, 2.4, 2.6), CFrame.new(rt + V(math.cos(a) * 14, 41.2, math.sin(a) * 14)), stone, M.Cobblestone)
	end
	for _, wy in ipairs({ 22, 32 }) do
		for k = 0, 5 do
			local a = k * math.pi / 3
			box(f, V(1.6, 3, 0.4), CFrame.lookAt(rt + V(math.cos(a) * 15.1, wy, math.sin(a) * 15.1), rt + V(math.cos(a) * 30, wy, math.sin(a) * 30)), C(40, 40, 46), M.Slate)
		end
	end
	vcyl(f, 8, 4, rt + V(7, 44, 0), stone, M.Cobblestone)
	vcyl(f, 14, 0.4, rt + V(0, 47, 0), C(240, 240, 240), M.Metal)
	for i, col in ipairs({ C(200, 25, 35), C(240, 200, 40), C(30, 60, 160), C(200, 25, 35) }) do
		local qx, qy = ((i - 1) % 2) * 3, math.floor((i - 1) / 2) * -2
		box(f, V(0.15, 2, 3), CFrame.new(rt + V(0, 53 + qy, 1.6 + qx)), col, M.Fabric, { CanCollide = false })
	end
	-- STATE APARTMENTS round the Upper Ward (east)
	box(f, V(26, 22, 120), CFrame.new(o + V(-1042, 11, -106)), stone, M.Cobblestone)
	box(f, V(70, 22, 22), CFrame.new(o + V(-1076, 11, -57)), stone, M.Cobblestone)
	for zz = -160, -52, 6 do
		box(f, V(0.3, 4, 2.4), CFrame.new(o + V(-1055.2, 12, zz)), C(45, 50, 60), M.Glass)
	end
	for x = -1106, -1046, 6 do
		box(f, V(2.4, 4, 0.3), CFrame.new(o + V(x, 12, -68.2)), C(45, 50, 60), M.Glass)
	end
	-- ST GEORGE'S CHAPEL in the Lower Ward (west)
	local cc = o + V(-1192, 0, -118)
	box(f, V(48, 24, 18), CFrame.new(cc + V(0, 12, 0)), C(205, 196, 178), M.Limestone)
	WB.lonGable(f, CFrame.new(cc + V(0, 24, 0)), 48, 6, 18, C(110, 116, 120))
	for x = -22, 22, 6 do
		for _, sz in ipairs({ -1, 1 }) do
			box(f, V(1.6, 26, 1.6), CFrame.new(cc + V(x, 13, sz * 9.4)), C(205, 196, 178), M.Limestone)
			WB.lonPin(f, cc + V(x, 26, sz * 9.4), 1.6, 6, C(205, 196, 178))
			ball(f, 0.9, cc + V(x, 32.6, sz * 9.4), C(220, 180, 60), M.Metal) -- the little "King's Beasts"
			if x < 22 then
				box(f, V(3.4, 14, 0.3), CFrame.new(cc + V(x + 3, 13, sz * 9.15)), C(70, 80, 130), M.Glass)
			end
		end
	end
	box(f, V(0.3, 16, 12), CFrame.new(cc + V(-24.2, 13, 0)), C(70, 80, 130), M.Glass) -- great west window
	box(f, V(0.4, 8, 4), CFrame.new(cc + V(-24.3, 4, 0)), C(45, 30, 22), M.Wood)
	sign(f, "WINDSOR CASTLE · the oldest lived-in castle in the world", CFrame.new(o + V(-1130, 26, z2 + 5.4)) * CFrame.Angles(0, math.pi, 0), V(30, 2, 0.3), C(30, 30, 40), C(240, 220, 160))
	-- THE LONG WALK: a straight avenue of trees heading away from the castle
	box(f, V(10, 0.3, 340), CFrame.new(o + V(-1130, 0.15 + LIFT, 135)), C(205, 195, 170), M.Pavement, { CanCollide = false })
	for zz = -20, 300, 25 do
		for _, sx in ipairs({ -1, 1 }) do
			tree(f, o + V(-1130 + sx * 12, 0, zz), C(75, 112, 55), 15)
		end
	end
	for k = 0, 5 do
		local p = o + V(-1134 + (k % 2) * 8, 0.4, 0 + k * 40)
		addPerson({ zone = z.id, path = { p, p + V(0, 0, 60), p + V(0, 0, -30) }, minY = o.Y - 20, umbrella = k % 3 == 1 })
	end
	for k = 0, 4 do
		local p = o + V(-1200 + k * 18, 0.4, -88)
		addPerson({ zone = z.id, path = { p, p + V(14, 0, -10), p + V(-8, 0, 6) }, minY = o.Y - 20 })
	end
end

-- MOVIE STUDIO TOUR: sound stages, a fake-front backlot street, a giant model castle, a steam train set,
-- a dragon prop, cameras and a green screen (all made-up, just like a real film studio)
WB.lonStudio = function(z)
	local o = z.origin
	local f = folder("Movie Studio Tour", z.folder)
	local grey = C(150, 152, 156)
	-- entrance with a giant clapperboard
	local ep = o + V(-1325, 0, 186)
	box(f, V(44, 14, 10), CFrame.new(ep + V(0, 7, 0)), C(30, 30, 36), M.Concrete)
	sign(f, "🎬 MOVIE STUDIO TOUR", CFrame.new(ep + V(0, 11, -5.2)), V(36, 4, 0.4), C(20, 20, 24), C(255, 210, 60))
	box(f, V(10, 14, 0.4), CFrame.new(ep + V(0, 7, -5.2)), C(60, 40, 30), M.Wood, { CanCollide = false })
	local cb = ep + V(-30, 0, -6)
	box(f, V(12, 9, 1.2), CFrame.new(cb + V(0, 5.5, 0)), C(20, 20, 22), M.SmoothPlastic)
	for k = 0, 4 do
		box(f, V(2.4, 1.8, 1.3), CFrame.new(cb + V(-4.8 + k * 2.4, 11.8, 0)) * CFrame.Angles(0, 0, math.rad(12)), k % 2 == 0 and C(245, 245, 245) or C(20, 20, 22), M.SmoothPlastic)
	end
	-- two sound stages (big hangars)
	for i, sz in ipairs({ 236, 306 }) do
		local sp = o + V(-1390, 0, sz)
		box(f, V(52, 20, 56), CFrame.new(sp + V(0, 10, 0)), grey, M.Metal)
		local roof = box(f, V(56, 52, 52), CFrame.new(sp + V(0, 20, 0)) * CFrame.Angles(0, math.rad(90), 0), grey, M.Metal)
		roof.Shape = Enum.PartType.Cylinder
		box(f, V(0.4, 16, 20), CFrame.new(sp + V(26.2, 8, 0)), C(90, 92, 96), M.Metal)
		sign(f, "STAGE " .. i, CFrame.new(sp + V(26.4, 18, 0)) * CFrame.Angles(0, math.rad(-90), 0), V(12, 3, 0.3), C(250, 200, 40), C(20, 20, 20))
	end
	-- BACKLOT: shop fronts that are only fronts (look behind them!)
	for i = 0, 5 do
		local side = i < 3 and -1 or 1
		local sp = o + V(-1300 + side * 14, 0, 232 + (i % 3) * 22)
		local face = CFrame.lookAt(sp, sp + V(-side, 0, 0))
		local col = ({ C(170, 60, 50), C(60, 90, 140), C(210, 180, 120), C(80, 120, 80), C(140, 90, 150), C(200, 140, 70) })[i + 1]
		box(f, V(20, 16, 0.8), face * CFrame.new(0, 8, 0), col, M.Wood)
		box(f, V(7, 7, 0.3), face * CFrame.new(-4, 4, -0.5), C(50, 60, 70), M.Glass)
		box(f, V(3.4, 7, 0.3), face * CFrame.new(5, 3.5, -0.5), C(60, 40, 30), M.Wood)
		box(f, V(16, 2, 0.3), face * CFrame.new(0, 11.5, -0.5), C(240, 235, 220), M.Wood)
		for k = -1, 1 do
			box(f, V(0.4, 16, 0.4), face * CFrame.new(k * 8, 8, 3), C(120, 120, 120), M.Metal) -- scaffold behind
			box(f, V(0.4, 0.4, 6), face * CFrame.new(k * 8, 10, 1.5) * CFrame.Angles(math.rad(45), 0, 0), C(120, 120, 120), M.Metal)
		end
	end
	local bl = box(f, V(1, 1, 1), CFrame.new(o + V(-1300, 9, 230)), C(0, 0, 0), SMOOTH, { Transparency = 1, CanCollide = false })
	label(bl, "🎞️ BACKLOT STREET — walk behind the shops: they're just fronts!", 0, C(255, 230, 140), 18, 2.4)
	-- cameras, lights and director's chairs on the street
	local cam = o + V(-1300, 0, 270)
	box(f, V(3, 0.6, 5), CFrame.new(cam + V(0, 1, 0)), C(40, 40, 44), M.Metal)
	vcyl(f, 3, 0.5, cam + V(0, 2.8, 0), C(40, 40, 44), M.Metal)
	box(f, V(1.6, 1.6, 3), CFrame.new(cam + V(0, 4.8, 0)), C(25, 25, 28), M.Metal)
	box(f, V(0.8, 0.8, 1), CFrame.new(cam + V(0, 4.8, -2)), C(50, 70, 90), M.Glass)
	for _, sx in ipairs({ -1, 1 }) do
		local lp = cam + V(sx * 8, 0, 4)
		vcyl(f, 9, 0.3, lp + V(0, 4.5, 0), C(40, 40, 44), M.Metal)
		local lt = box(f, V(2.4, 2, 1.4), CFrame.lookAt(lp + V(0, 9.4, 0), cam + V(0, 4, -12)), C(250, 250, 240), M.Neon)
		local sl = Instance.new("SpotLight")
		sl.Range, sl.Brightness, sl.Angle = 30, 2, 50
		sl.Parent = lt
		local ch = lp + V(sx * 4, 0, 4)
		box(f, V(2, 0.3, 2), CFrame.new(ch + V(0, 2.4, 0)), C(20, 20, 22), M.Fabric)
		box(f, V(2, 1.6, 0.2), CFrame.new(ch + V(0, 3.6, 1)), C(20, 20, 22), M.Fabric)
	end
	-- GIANT MODEL CASTLE in a dark hall
	local hc = CFrame.lookAt(o + V(-1265, 0.3, 360), o + V(-1265, 0.3, 300))
	WB.lonHall(f, hc, 44, 36, 20, C(35, 35, 40), M.Concrete, 10, 12, { floor = C(30, 30, 34), floorMat = M.Concrete })
	local mb = hc * CFrame.new(0, 0, 4)
	box(f, V(26, 3, 18), mb * CFrame.new(0, 1.5, 0), C(70, 90, 60), M.Grass)
	for k = 0, 10 do
		local a = k * 0.6
		local r = 3 + (k % 4) * 2
		local tp = (mb * CFrame.new(math.cos(a) * r, 3, math.sin(a) * r * 0.7)).Position
		local h = 3 + (k % 3) * 2.5
		vcyl(f, h, 1.6, tp + V(0, h / 2, 0), C(175, 170, 160), M.Cobblestone)
		WB.lonSpire(f, tp + V(0, h, 0), 1.8, 2.6, 3, C(60, 70, 90))
	end
	box(f, V(10, 3, 5), mb * CFrame.new(0, 4.5, -2), C(175, 170, 160), M.Cobblestone)
	WB.lonGable(f, mb * CFrame.new(0, 6, -2), 10, 2, 5, C(60, 70, 90))
	local ml = box(f, V(1, 1, 1), mb * CFrame.new(0, 12, 0), C(0, 0, 0), SMOOTH, { Transparency = 1, CanCollide = false })
	label(ml, "🏰 GIANT MODEL CASTLE\nfilmed up close to look full-size on screen", 0, C(255, 230, 160), 18, 2.6)
	for _, sx in ipairs({ -1, 1 }) do
		local sl = Instance.new("SpotLight")
		sl.Face, sl.Range, sl.Brightness, sl.Angle = Enum.NormalId.Bottom, 30, 3, 70
		sl.Color = sx < 0 and C(180, 200, 255) or C(255, 210, 160)
		sl.Parent = box(f, V(1, 1, 1), mb * CFrame.new(sx * 10, 17, 0), C(30, 30, 34), M.Metal)
	end
	-- STEAM TRAIN SET on a platform
	local tp = o + V(-1380, 0, 385)
	box(f, V(90, 2.4, 8), CFrame.new(tp + V(10, 1.2, 6)), C(160, 155, 145), M.Concrete)
	sign(f, "PLATFORM 1 · FILM SET", CFrame.new(tp + V(10, 8, 9.5)) * CFrame.Angles(0, math.pi, 0), V(14, 1.6, 0.3), C(30, 60, 40), C(240, 240, 230))
	vcyl(f, 6, 0.4, tp + V(10, 3, 9.5), C(40, 40, 44), M.Metal)
	box(f, V(110, 0.4, 5), CFrame.new(tp + V(10, 0.3, -2)), C(90, 80, 70), M.Wood, { CanCollide = false })
	local red, blk = C(160, 25, 30), C(25, 25, 28)
	local boiler = box(f, V(16, 5, 5), CFrame.new(tp + V(-26, 5, -2)), red, M.Metal)
	boiler.Shape = Enum.PartType.Cylinder
	box(f, V(6, 8, 6), CFrame.new(tp + V(-15, 6, -2)), red, M.Metal)
	box(f, V(6.6, 0.8, 6.6), CFrame.new(tp + V(-15, 10.4, -2)), blk, M.Metal)
	vcyl(f, 3, 1.4, tp + V(-31, 9, -2), blk, M.Metal)
	box(f, V(22, 1.4, 5.6), CFrame.new(tp + V(-22, 2.2, -2)), blk, M.Metal)
	for k = 0, 3 do
		for _, sz in ipairs({ -1, 1 }) do
			local wh = box(f, V(0.6, 3.6, 3.6), CFrame.new(tp + V(-30 + k * 4.4, 1.8, -2 + sz * 2.9)) * CFrame.Angles(0, math.rad(90), 0), red, M.Metal)
			wh.Shape = Enum.PartType.Cylinder
		end
	end
	local smoke = Instance.new("ParticleEmitter")
	smoke.Color = ColorSequence.new(C(230, 230, 230))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 6) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(2, 3)
	smoke.Rate = 8
	smoke.Speed = NumberRange.new(5, 8)
	smoke.Parent = box(f, V(1, 0.2, 1), CFrame.new(tp + V(-31, 10.6, -2)), blk, M.Metal)
	for c = 0, 1 do
		local cp = tp + V(-2 + c * 22, 0, -2)
		box(f, V(20, 7, 5.4), CFrame.new(cp + V(0, 5.6, 0)), C(110, 25, 35), M.Metal)
		box(f, V(20.4, 0.8, 5.8), CFrame.new(cp + V(0, 9.4, 0)), C(40, 40, 44), M.Metal)
		for k = -3, 3 do
			box(f, V(2, 2, 5.5), CFrame.new(cp + V(k * 2.6, 6.6, 0)), C(240, 220, 160), M.Glass)
		end
	end
	-- DRAGON PROP on a rock
	local dg = o + V(-1340, 0, 335)
	box(f, V(14, 5, 10), CFrame.new(dg + V(0, 2.5, 0)), C(90, 85, 80), M.Rock)
	local green = C(50, 110, 60)
	ball(f, 7, dg + V(0, 8, 0), green, M.Fabric)
	for k = 1, 5 do
		ball(f, 3 - k * 0.3, dg + V(-2 - k * 1.6, 9 + k * 1.4, 0), green, M.Fabric)
	end
	box(f, V(3.6, 2, 2.4), CFrame.new(dg + V(-11.5, 17, 0)), green, M.Fabric)
	box(f, V(2, 0.8, 2), CFrame.new(dg + V(-13.2, 16.4, 0)), C(40, 90, 50), M.Fabric)
	for _, sz in ipairs({ -1, 1 }) do
		box(f, V(7, 0.4, 9), CFrame.new(dg + V(1, 12, sz * 6)) * CFrame.Angles(math.rad(sz * 35), 0, 0), C(60, 120, 70), M.Fabric)
		ball(f, 0.6, dg + V(-12.6, 17.7, sz * 0.8), C(255, 200, 40), M.Neon)
	end
	for k = 1, 6 do
		ball(f, 2.6 - k * 0.3, dg + V(3 + k * 1.6, 7 - k * 0.5, 0), green, M.Fabric)
	end
	local dl = box(f, V(1, 1, 1), CFrame.new(dg + V(0, 16, 0)), green, SMOOTH, { Transparency = 1, CanCollide = false })
	label(dl, "🐉 DRAGON PROP (it's made of foam!)", 2, C(190, 255, 190), 14, 1.8)
	-- GREEN SCREEN with a flying carpet
	local gs = o + V(-1260, 0, 230)
	box(f, V(30, 16, 1), CFrame.new(gs + V(0, 8, 10)), C(40, 220, 60), M.SmoothPlastic)
	box(f, V(30, 1, 20), CFrame.new(gs + V(0, 0.5, 0)), C(40, 220, 60), M.SmoothPlastic)
	vcyl(f, 3, 1, gs + V(0, 2.5, 0), C(40, 40, 44), M.Metal)
	box(f, V(6, 0.4, 9), CFrame.new(gs + V(0, 4.2, 0)), C(170, 30, 50), M.Fabric)
	box(f, V(6.4, 0.42, 0.6), CFrame.new(gs + V(0, 4.2, 4.6)), C(220, 180, 60), M.Fabric)
	local gl = box(f, V(1, 1, 1), CFrame.new(gs + V(0, 12, 0)), C(0, 0, 0), SMOOTH, { Transparency = 1, CanCollide = false })
	label(gl, "🟩 GREEN SCREEN — stand on the flying carpet for your movie scene!", 0, C(200, 255, 200), 18, 2.2)
	-- tour guides and visitors
	addPerson({ zone = z.id, cf = CFrame.lookAt(ep + V(6, 0.4, -9), ep + V(6, 0.4, -30)), wave = true })
	for k = 0, 7 do
		local p = o + V(-1340 + (k % 4) * 22, 0.4, 210 + math.floor(k / 4) * 70)
		addPerson({ zone = z.id, path = { p, p + V(14, 0, 18), p + V(-10, 0, 8) }, minY = o.Y - 20 })
	end
end

-- SPORT: Thames Park football stadium (live match) and Lord's, the Home of Cricket (live cricket on your screen)
-- LORD'S: the things that make the Home of Cricket easy to recognise: the two dressing rooms with the famous
-- balconies on the Pavilion (you can go up and stand on them), the cream terracotta trim, Old Father Time
-- (the weathervane of an old man with a scythe taking the bails off the stumps), the white tented roof of
-- the Mound Stand and the main gates.
WB.lordsExtras = function(z, f, cc, pv)
	local cream, brick, iron, gold = C(238, 226, 200), C(150, 65, 50), C(25, 28, 26), C(212, 175, 55)
	local nc = { CanCollide = false }
	-- cream cornice and a central parapet behind the name board
	box(f, V(61, 1.2, 19), CFrame.new(pv + V(0, 20.6, -4)), cream, M.Limestone)
	box(f, V(20, 4.4, 1), CFrame.new(pv + V(0, 23.4, 4.4)), cream, M.Limestone)
	for x = -28, 28, 4 do
		if math.abs(x) < 10 or math.abs(x) > 24 then
			box(f, V(1.4, 0.8, 1.2), CFrame.new(pv + V(x, 21.6, 4.6)), cream, M.Limestone)
		end
	end
	-- THE DRESSING ROOMS + BALCONIES (home on the right, away on the left as you look from the field)
	for _, side in ipairs({ { 1, "lords", "HOME DRESSING ROOM" }, { -1, "lordsaway", "AWAY DRESSING ROOM" } }) do
		local sx, liftName, title = side[1], side[2], side[3]
		local bx = sx * 17
		box(f, V(13, 8, 10), CFrame.new(pv + V(bx, 25.2, -4)), brick, M.Brick)
		box(f, V(13.6, 0.8, 10.6), CFrame.new(pv + V(bx, 29.6, -4)), cream, M.Limestone)
		for _, wx in ipairs({ -4.5, 4.5 }) do
			box(f, V(2.6, 4.4, 0.2), CFrame.new(pv + V(bx + wx, 24.6, 1.05)), C(40, 50, 60), M.Glass, { Transparency = 0.15 })
			box(f, V(3.2, 0.5, 0.3), CFrame.new(pv + V(bx + wx, 27.1, 1.1)), cream, M.Limestone)
		end
		sign(f, title, CFrame.new(pv + V(bx, 28.4, 1.15)) * CFrame.Angles(0, math.pi, 0), V(10, 1, 0.2), C(25, 60, 40), C(240, 225, 170))
		-- the balcony: floor, wrought-iron railing with gold tips, a little roof
		box(f, V(12, 0.6, 4.6), CFrame.new(pv + V(bx, 21.5, 3.3)), cream, M.Limestone)
		box(f, V(12, 0.25, 0.25), CFrame.new(pv + V(bx, 24.8, 5.45)), iron, M.Metal)
		box(f, V(12, 0.2, 0.2), CFrame.new(pv + V(bx, 22.4, 5.45)), iron, M.Metal)
		for _, ex in ipairs({ -1, 1 }) do
			box(f, V(0.25, 0.25, 4.4), CFrame.new(pv + V(bx + ex * 5.9, 24.8, 3.3)), iron, M.Metal)
			box(f, V(0.2, 3, 0.2), CFrame.new(pv + V(bx + ex * 5.9, 23.3, 3.3)), iron, M.Metal)
		end
		for x = -5.6, 5.6, 0.7 do
			box(f, V(0.1, 2.9, 0.1), CFrame.new(pv + V(bx + x, 23.3, 5.45)), iron, M.Metal, nc)
			ball(f, 0.22, pv + V(bx + x, 24.95, 5.45), gold, M.Metal, nc)
		end
		box(f, V(13, 0.4, 5.4), CFrame.new(pv + V(bx, 28.9, 3.4)) * CFrame.Angles(math.rad(-8), 0, 0), C(40, 70, 50), M.Metal)
		-- go up from a door at the back of the Pavilion, come down through the balcony door
		local up = box(f, V(5, 7, 0.4), CFrame.new(pv + V(bx, 3.5, -13.2)), C(30, 60, 40), M.Wood)
		prompt(up, "Go up to the balcony 🏏", "Lord's · " .. title, "towerLift", liftName .. ":0:1")
		if sx == 1 then
			label(up, "🏏 The famous Lord's balconies & the Long Room", 5, C(240, 225, 170), 14, 2.4)
		end
		local down = box(f, V(3, 5.2, 0.3), CFrame.new(pv + V(bx, 24.4, 1.2)), C(60, 40, 28), M.Wood)
		prompt(down, "Back down 🏏", "Leave the balcony", "towerLift", liftName .. ":1:0")
		WB.lifts[liftName] = {
			zone = z.id, heights = { [0] = 0, [1] = 9 }, icon = "🏏",
			names = { [0] = "the back of the Pavilion", [1] = "the " .. title:lower() .. " BALCONY" },
			spots = {
				[0] = CFrame.lookAt(pv + V(bx, 3, -17), pv + V(bx, 3, -40)),
				[1] = CFrame.lookAt(pv + V(bx + 2, 25, 3), pv + V(bx + 2, 25, 60)),
			},
			msg = { [1] = "🏏 You're on the famous Lord's balcony, where the players watch the match! Wave to the crowd 👋" },
			xp = "Lord's balcony", post = "Waving from the famous Pavilion balcony at Lord's, the Home of Cricket 🏏👋",
		}
	end
	-- OLD FATHER TIME on a little clock tower behind the stands
	local ft = cc + V(-90, 0, -98)
	box(f, V(8, 30, 8), CFrame.new(ft + V(0, 15, 0)), brick, M.Brick)
	box(f, V(9, 1, 9), CFrame.new(ft + V(0, 30.5, 0)), cream, M.Limestone)
	for k = 0, 3 do
		local a = k * math.pi / 2
		local d = V(math.sin(a), 0, math.cos(a))
		local face = vcyl(f, 0.3, 5, ft + V(0, 25, 0) + d * 4.1, C(245, 245, 240), SMOOTH)
		face.CFrame = CFrame.lookAt(face.Position, face.Position + d) * CFrame.Angles(0, math.rad(90), 0)
		box(f, V(0.2, 1.8, 0.1), CFrame.lookAt(face.Position + d * 0.2, face.Position + d * 2) * CFrame.new(0, 0.7, 0), iron, M.Metal, nc)
		box(f, V(0.2, 1.3, 0.1), CFrame.lookAt(face.Position + d * 0.2, face.Position + d * 2) * CFrame.Angles(0, 0, math.rad(-60)) * CFrame.new(0, 0.5, 0), iron, M.Metal, nc)
	end
	vcyl(f, 3, 6, ft + V(0, 32.5, 0), C(80, 120, 100), M.Metal)
	ball(f, 4, ft + V(0, 34.4, 0), C(80, 120, 100), M.Metal)
	vcyl(f, 5, 0.3, ft + V(0, 38, 0), iron, M.Metal)
	for k = 0, 3 do
		local a = k * math.pi / 2
		box(f, V(0.15, 0.15, 3), CFrame.new(ft + V(0, 37, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -1.5), iron, M.Metal, nc)
	end
	-- the figure: bent old man with a long scythe, reaching for the bails on a set of stumps
	local fc = CFrame.new(ft + V(0, 40.6, 0))
	box(f, V(4.6, 0.2, 0.3), fc * CFrame.new(0, -0.1, 0), iron, M.Metal, nc) -- the arrow he stands on
	box(f, V(0.6, 1.8, 0.6), fc * CFrame.new(-0.6, 1.1, 0) * CFrame.Angles(0, 0, math.rad(-25)), iron, M.Metal, nc)
	ball(f, 0.6, (fc * CFrame.new(-0.1, 2.2, 0)).Position, iron, M.Metal, nc)
	box(f, V(0.2, 0.2, 1.2), fc * CFrame.new(0.2, 1.6, 0), iron, M.Metal, nc)
	box(f, V(0.12, 3.4, 0.12), fc * CFrame.new(-1.4, 1.6, 0) * CFrame.Angles(0, 0, math.rad(15)), iron, M.Metal, nc) -- scythe handle
	box(f, V(1.8, 0.12, 0.12), fc * CFrame.new(-1.4, 3.2, 0) * CFrame.Angles(0, 0, math.rad(-10)), iron, M.Metal, nc) -- blade
	for k = -1, 1 do
		box(f, V(0.1, 1.2, 0.1), fc * CFrame.new(1.4 + k * 0.25, 0.6, 0), iron, M.Metal, nc) -- stumps
	end
	local ftLbl = box(f, V(1, 1, 1), CFrame.new(ft + V(0, 31, 0)), iron, M.Metal, { Transparency = 1, CanCollide = false })
	label(ftLbl, "🕰️ OLD FATHER TIME · the famous Lord's weathervane", 12, C(240, 225, 170), 18, 2.4)
	-- the MOUND STAND's white tented roof
	for i = 0, 5 do
		local a = -math.pi / 2 + (i - 2.5) * 0.2
		local tp = cc + V(math.sin(a) * 110, 0, math.cos(a) * 110)
		for j, d in ipairs({ 13, 9.5, 6, 3 }) do
			vcyl(f, 1.6, d, tp + V(0, 15.6 + j * 1.5, 0), C(250, 250, 248), M.Fabric)
		end
		vcyl(f, 12, 0.35, tp + V(0, 21, 0), C(220, 220, 225), M.Metal)
		box(f, V(0.1, 1, 1.6), CFrame.new(tp + V(0, 26.3, 0.8)), (i % 2 == 0) and C(200, 30, 40) or C(230, 190, 40), M.Fabric, nc)
	end
	-- the main gates: stone pillars with gold urns and a black-and-gold iron arch
	for _, sx in ipairs({ -1, 1 }) do
		local gp = cc + V(sx * 44, 0, -100)
		for _, ex in ipairs({ -4.6, 4.6 }) do
			box(f, V(1.8, 9, 1.8), CFrame.new(gp + V(ex, 4.5, 0)), cream, M.Limestone)
			ball(f, 1.4, gp + V(ex, 9.8, 0), gold, M.Metal)
		end
		box(f, V(7.6, 0.6, 0.4), CFrame.new(gp + V(0, 8.4, 0)), iron, M.Metal)
		for x = -3.4, 3.4, 0.85 do
			box(f, V(0.12, 1.6, 0.12), CFrame.new(gp + V(x, 9.4, 0)), iron, M.Metal, nc)
			ball(f, 0.3, gp + V(x, 10.3, 0), gold, M.Metal, nc)
		end
		sign(f, "LORD'S", CFrame.lookAt(gp + V(0, 7.4, 0.3), gp + V(0, 7.4, 10)), V(5, 1.2, 0.2), iron, gold)
		sign(f, "LORD'S", CFrame.lookAt(gp + V(0, 7.4, -0.3), gp + V(0, 7.4, -10)), V(5, 1.2, 0.2), iron, gold)
	end
end

WB.lonSport = function(z)
	local o = z.origin
	local green, white = C(20, 120, 70), C(245, 245, 245)
	stadium(z, o + V(760, 0, -40), {
		name = "Thames Park Stadium", sign = "⚽ THAMES PARK STADIUM", signBg = C(20, 40, 30), signFg = C(240, 240, 240),
		seats = { green, white, green }, facade = C(200, 203, 208), roof = C(235, 237, 240), led = C(20, 60, 40),
		fans = { green, white, green, C(240, 140, 30) }, snack = "london",
		teamA = { name = "THAMES", shirt = green, sleeves = white, shorts = white, socks = green, gk = C(250, 200, 40) },
		teamB = { name = "CAMDEN", shirt = C(240, 130, 30), sleeves = C(240, 130, 30), shorts = C(20, 20, 24), socks = C(240, 130, 30), gk = C(80, 160, 230) },
	})
	-- a road out to the stadiums from the city
	box(z.folder, V(200, 0.4, 20), CFrame.new(o + V(660, 0.05 + LIFT, 130)), ASPHALT, M.Asphalt, { CanCollide = false })

	-- CRICKET GROUND
	local f = folder("Lord's Cricket Ground", z.folder)
	local cc = o + V(760, 0, 320)
	local grass, grassD = C(88, 156, 64), C(72, 138, 54)
	vcyl(f, 0.4, 190, cc + V(0, 0.2, 0), grass, M.Grass)
	for k = -2, 2 do
		box(f, V(20, 0.42, 140), CFrame.new(cc + V(k * 20, 0.21, 0)), (k % 2 == 0) and grassD or grass, M.Grass)
	end
	box(f, V(7, 0.44, 26), CFrame.new(cc + V(0, 0.22, 0)), C(205, 190, 145), M.Ground)
	for _, sz in ipairs({ -1, 1 }) do
		box(f, V(7, 0.46, 0.25), CFrame.new(cc + V(0, 0.23, sz * 9.6)), white, SMOOTH, { CanCollide = false })
		box(f, V(7, 0.46, 0.25), CFrame.new(cc + V(0, 0.23, sz * 11)), white, SMOOTH, { CanCollide = false })
		for _, sx in ipairs({ -0.45, 0, 0.45 }) do
			vcyl(f, 2.6, 0.32, cc + V(sx, 1.7, sz * 11), C(240, 230, 200), M.Wood, { CanCollide = false })
		end
		for _, sx in ipairs({ -0.22, 0.22 }) do
			local bail = box(f, V(0.45, 0.15, 0.15), CFrame.new(cc + V(sx, 3.07, sz * 11)), C(240, 230, 200), M.Wood, { CanCollide = false })
			bail:SetAttribute("End", sz)
			CollectionService:AddTag(bail, "CricketBail")
		end
	end
	-- boundary rope and boards
	for k = 0, 47 do
		local a = k * math.pi / 24
		box(f, V(0.6, 0.6, 2 * math.pi * 88 / 48 + 0.2), CFrame.new(cc + V(math.sin(a) * 88, 0.5, math.cos(a) * 88)) * CFrame.Angles(0, a + math.pi / 2, 0), white, M.Fabric, { CanCollide = false })
	end
	-- stands round the ground (gaps for the pavilion, the entrances and the media centre)
	local function inGap(a)
		local d = math.abs(((a - math.pi + math.pi) % (2 * math.pi)) - math.pi) -- distance from the pavilion end
		return d < 0.5 or math.abs(((a + math.pi) % (2 * math.pi)) - math.pi) < 0.28
	end
	local NA = 40
	for i = 0, NA - 1 do
		local a = (i + 0.5) * 2 * math.pi / NA
		if not inGap(a) then
			for k = 0, 7 do
				local r = 100 + k * 2.4
				local seg = 2 * math.pi * r / NA + 0.3
				local h = 1 + k * 1.2
				box(f, V(seg, h, 2.4), CFrame.new(cc + V(math.sin(a) * r, h / 2, math.cos(a) * r)) * CFrame.Angles(0, a, 0), (k % 2 == 0) and C(235, 235, 235) or C(40, 110, 70), M.Concrete)
			end
			local rr = 100 + 8 * 2.4
			box(f, V(2 * math.pi * rr / NA + 0.4, 14, 1), CFrame.new(cc + V(math.sin(a) * (rr + 0.5), 7, math.cos(a) * (rr + 0.5))) * CFrame.Angles(0, a, 0), C(200, 200, 205), M.Concrete)
			box(f, V(2 * math.pi * rr / NA + 0.6, 0.6, 12), CFrame.new(cc + V(math.sin(a) * (rr - 5), 15, math.cos(a) * (rr - 5))) * CFrame.Angles(math.rad(-8), a, 0), C(245, 245, 245), M.Metal)
			-- a few spectators
			if i % 2 == 0 then
				for k = 1, 6, 2 do
					local r = 100 + k * 2.4
					local h = 1 + k * 1.2
					box(f, V(1.2, 2.6, 1), CFrame.new(cc + V(math.sin(a) * r, h + 1.3, math.cos(a) * r)) * CFrame.Angles(0, a, 0), pick({ C(200, 40, 50), C(40, 90, 170), C(240, 240, 240), C(60, 60, 64), C(240, 200, 50) }), M.Fabric)
				end
			end
		end
	end
	-- THE PAVILION (red brick, balconies, two towers)
	local pv = cc + V(0, 0, -112)
	local brick = C(150, 65, 50)
	box(f, V(60, 20, 18), CFrame.new(pv + V(0, 10, -4)), brick, M.Brick)
	for k = 0, 2 do
		box(f, V(56, 1, 6), CFrame.new(pv + V(0, 0.5 + k * 6.4, 7 + (2 - k) * 0)), C(230, 225, 215), M.Wood)
		box(f, V(56, 2.4, 0.3), CFrame.new(pv + V(0, 1.9 + k * 6.4, 9.8)), white, M.Wood, { Transparency = 0.2 })
		box(f, V(56, 3.6, 0.3), CFrame.new(pv + V(0, 3 + k * 6.4, 4.9)), C(40, 45, 55), M.Glass)
	end
	for _, sx in ipairs({ -1, 1 }) do
		local tp = pv + V(sx * 26, 0, -4)
		box(f, V(9, 26, 9), CFrame.new(tp + V(0, 13, 0)), brick, M.Brick)
		WB.lonSpire(f, tp + V(0, 26, 0), 9, 8, 4, C(90, 140, 120), C(212, 175, 55))
	end
	box(f, V(4, 4, 0.4), CFrame.new(pv + V(0, 17, 5.1)), C(240, 236, 220), SMOOTH)
	sign(f, "LORD'S · THE PAVILION", CFrame.new(pv + V(0, 23.4, 5.1)) * CFrame.Angles(0, math.pi, 0), V(19, 2, 0.3), C(30, 30, 34), C(240, 220, 160))
	WB.lordsExtras(z, f, cc, pv)
	for k = 0, 5 do
		local p = pv + V(-20 + k * 8, 7.4, 8)
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, p + V(0, 0, 10)), wave = k == 2 })
	end
	-- MEDIA CENTRE (the white pod on legs at the far end)
	local mc = cc + V(0, 0, 114)
	local pod = box(f, V(46, 15, 15), CFrame.new(mc + V(0, 19, 0)), C(245, 245, 245), M.SmoothPlastic)
	pod.Shape = Enum.PartType.Cylinder
	box(f, V(40, 3, 0.4), CFrame.new(mc + V(0, 19, -7.3)), C(40, 50, 60), M.Glass)
	for _, sx in ipairs({ -12, 12 }) do
		vcyl(f, 12, 3, mc + V(sx, 6, 0), C(235, 235, 235), M.Concrete)
	end
	-- SCOREBOARD (the live score is written on each screen)
	local sbp = cc + V(126, 0, 0)
	for _, sz in ipairs({ -10, 10 }) do
		vcyl(f, 8, 1.2, sbp + V(0, 4, sz), C(60, 60, 64), M.Metal)
	end
	local board, txt = sign(f, "THAMES vs RIVERSIDE\n0/0  ·  0.0 overs", CFrame.lookAt(sbp + V(0, 14, 0), sbp + V(-10, 14, 0)), V(28, 12, 0.6), C(15, 25, 20), C(240, 230, 160))
	board.Name = "CricketBoard"
	txt.Name = "Score"
	CollectionService:AddTag(board, "CricketBoard")
	-- match folder (the players are added after the world is built, see WB.spawnCricket)
	local mf = Instance.new("Folder")
	mf.Name = "CricketMatch"
	mf:SetAttribute("Center", cc + V(0, 0.4, 0))
	mf:SetAttribute("Zone", z.id)
	mf.Parent = f
	CollectionService:AddTag(mf, "Scan_Cricket")
	WB.cricketMatch = mf
	-- entrance signs beside the pavilion
	for _, sx in ipairs({ -1, 1 }) do
		local gp = cc + V(sx * 44, 0, -100)
		local g = box(f, V(1, 6, 1), CFrame.new(gp + V(0, 3, 0)), C(40, 110, 70), M.Metal)
		label(g, "🏏 LORD'S · the Home of Cricket", 5, C(220, 255, 220), 12, 2)
	end
end

-- cricket players: 11 fielders, 2 batters (helmets, pads, a bat that swings) and 2 umpires
function WB.spawnCricket()
	local mf = WB.cricketMatch
	if not mf then
		return
	end
	local center = mf:GetAttribute("Center")
	local whites = { shirt = C(245, 245, 240), sleeves = C(245, 245, 240), shorts = C(240, 240, 232), socks = C(240, 240, 232), gk = C(245, 245, 240) }
	local function place(model, name, role, pos)
		model.Name = name
		model:SetAttribute("Role", role)
		model:PivotTo(CFrame.new(center + pos + V(0, model:GetAttribute("YOff"), 0)))
		model.Parent = mf
	end
	for i = 1, 11 do
		local m = makeFootballer(whites, i, "")
		if m then
			attach(m, "Head", V(1.3, 0.35, 1.5), CFrame.new(0, 0.55, -0.15), C(30, 40, 90), M.Fabric) -- cap
			if i == 2 then
				attach(m, "LeftHand", V(0.9, 0.9, 0.9), CFrame.new(), C(240, 240, 240), M.Fabric) -- keeper gloves
				attach(m, "RightHand", V(0.9, 0.9, 0.9), CFrame.new(), C(240, 240, 240), M.Fabric)
			end
			place(m, "F" .. i, i == 1 and "bowler" or (i == 2 and "keeper" or "fielder"), V((i - 6) * 6, 0, 30))
		end
		if i % 3 == 0 then
			task.wait()
		end
	end
	for i = 1, 2 do
		local m = makeFootballer(whites, i, "")
		if m then
			attach(m, "Head", V(1.45, 1.35, 1.55), CFrame.new(0, 0.3, 0.05), C(25, 35, 80), M.SmoothPlastic) -- helmet
			attach(m, "Head", V(1.2, 0.9, 0.15), CFrame.new(0, -0.1, -0.8), C(120, 120, 120), M.Metal) -- grille
			for _, leg in ipairs({ "LeftLowerLeg", "RightLowerLeg" }) do
				local lp = m:FindFirstChild(leg)
				if lp then
					attach(m, leg, lp.Size + V(0.35, 0.1, 0.45), CFrame.new(0, 0, -0.15), C(250, 250, 250), M.Fabric) -- pads
				end
			end
			local hand = m:FindFirstChild("RightHand")
			if hand then
				local bat = Instance.new("Part")
				bat.Name = "Bat"
				bat.Size = V(0.4, 3.4, 1)
				bat.Color = C(226, 200, 150)
				bat.Material = M.Wood
				bat.CanCollide, bat.CanQuery, bat.CanTouch, bat.Massless = false, false, false, true
				bat.CFrame = hand.CFrame * CFrame.new(0, -1.8, -0.3)
				local w = Instance.new("Weld")
				w.Name = "BatWeld"
				w.Part0, w.Part1 = hand, bat
				w.C0 = CFrame.new(0, -1.8, -0.3)
				w.Parent = bat
				bat.Parent = m
			end
			place(m, "B" .. i, "batter", V(i * 4, 0, -2))
		end
	end
	for i = 1, 2 do
		local m = makeFootballer(whites, 0, "REF")
		if m then
			for _, n in ipairs({ "UpperTorso", "LeftUpperArm", "RightUpperArm" }) do
				local p = m:FindFirstChild(n)
				if p then
					p.Color = C(245, 245, 240)
				end
			end
			attach(m, "Head", V(2.2, 0.25, 2.2), CFrame.new(0, 0.55, 0), C(245, 245, 240), M.Fabric) -- wide hat
			attach(m, "Head", V(1.25, 0.6, 1.25), CFrame.new(0, 0.8, 0), C(245, 245, 240), M.Fabric)
			place(m, "U" .. i, "umpire", V(-10 - i * 4, 0, 0))
		end
	end
	print("[WorldBuilder] 🏏 cricket match ready")
end

local function buildLondon(z)
	baseZone(z, M.Grass)
	local o = z.origin
	cityGrid(z, {
		style = "london",
		reserved = {
			R(-1450, -273, 1450, -187), -- the Thames
			R(-560, -186, 560, -122), -- north bank: Westminster, St Paul's, the Tower
			R(-560, -318, 560, -274), -- south bank promenade
			R(-318, -98, -232, -12, M.Grass), -- Westminster Abbey
			R(-208, -98, -122, -12), -- Trafalgar Square & National Gallery
			R(-98, -98, -12, -12), -- Covent Garden
			R(-98, 12, -12, 98), -- British Museum
			R(122, -98, 208, -12), -- Sky Dome Garden
			R(232, -98, 318, -12), -- the "Gherkin"
			R(-560, -186, -342, 124, M.Grass), -- Buckingham Palace & the royal parks
			R(-270, -392, -110, -342), -- the wheel's legs
			R(-110, -430, 30, -342), -- Bankside Gallery
			R(100, -440, 190, -342), -- The Shard
		},
		water = { { -1450, -273, 1450, -187 } },
	})
	local function try(name, fn)
		local ok, err = pcall(fn, z)
		if not ok then
			warn("[WorldBuilder] London " .. name .. " failed: " .. tostring(err))
		end
	end
	try("river", WB.lonRiver)
	try("bridges", function()
		local bf = folder("Bridges", z.folder)
		WB.lonBridge(z, bf, -110, 26, 10, { -200, -231, -262 }, "westminster")
		WB.lonBridge(z, bf, 110, 24, 10, { -205, -255 }, "london")
		WB.lonBridge(z, bf, -40, 8, 7, { -205, -255 }, "millennium")
		local lb = box(bf, V(1, 1, 1), CFrame.new(o + V(110, 16, -200)), C(0, 0, 0), SMOOTH, { Transparency = 1, CanCollide = false })
		label(lb, "LONDON BRIDGE", 0, C(255, 255, 255), 10, 1.4)
		local wb = box(bf, V(1, 1, 1), CFrame.new(o + V(-110, 16, -200)), C(0, 0, 0), SMOOTH, { Transparency = 1, CanCollide = false })
		label(wb, "WESTMINSTER BRIDGE", 0, C(255, 255, 255), 12, 1.4)
	end)
	try("Tower Bridge", WB.lonTowerBridge)
	try("Westminster", WB.lonWestminster)
	try("Trafalgar", WB.lonTrafalgar)
	try("Covent Garden", WB.lonCovent)
	try("British Museum", WB.lonMuseum)
	try("St Paul's", WB.lonStPauls)
	try("Tower of London", WB.lonTower)
	try("wheel", WB.lonWheel)
	try("Bankside", WB.lonBankside)
	try("market", WB.lonMarket)
	try("Shard", WB.lonShard)
	try("Sky Dome Garden", WB.lonSkyGarden)
	try("royal", WB.lonRoyal)
	try("parks", WB.lonParks)
	try("museum", WB.lonNHM)
	try("Windsor", WB.lonWindsor)
	try("studio", WB.lonStudio)
	try("sport", WB.lonSport)
	seaTraffic(z, {
		{ "river", V(-1300, 0, -240), V(1300, 0, -240), 5 },
		{ "river", V(1300, 0, -222), V(-1300, 0, -222), 4 },
		{ "river", V(-1300, 0, -240), V(1300, 0, -240), 6 },
		{ "ferry", V(1300, 0, -222), V(-1300, 0, -222), 7, { name = "RIVER BUS", color = C(30, 60, 120) } },
	})
end

---------------- EGYPT ----------------
local function pyramid(parent, pos, base, color, casing)
	-- stepped courses of stone, each a slightly different shade, and (on some) the smooth white casing left at the top
	local courses = math.max(8, math.floor(base / 5.5))
	local lh = base * 0.64 / courses
	for i = 0, courses - 1 do
		local w = base * (1 - i / courses)
		local col = color:Lerp(C(160, 125, 82), rng:NextNumber(0, 0.22))
		local mat = M.Sandstone
		if casing and i >= courses * 0.8 then
			col, mat = C(226, 208, 168), M.Limestone
		end
		box(parent, V(w, lh, w), CFrame.new(pos + V(0, i * lh + lh / 2, 0)), col, mat)
	end
	if base > 60 then
		-- the entrance on the north face, and fallen blocks round the base
		box(parent, V(base * 0.05, base * 0.06, 2), CFrame.new(pos + V(0, base * 0.1, base * 0.5 * (1 - 0.1 / 0.64) + 0.6)), C(60, 45, 30), M.Slate)
		for _ = 1, math.floor(base / 12) do
			local a = rng:NextNumber(0, math.pi * 2)
			local rr = base * 0.5 + rng:NextNumber(2, 9)
			local sz = rng:NextNumber(2, 4.5)
			box(parent, V(sz * 1.4, sz, sz), CFrame.new(pos + V(math.cos(a) * rr, sz / 2 - 0.3, math.sin(a) * rr)) * CFrame.Angles(0, rng:NextNumber(0, 3), rng:NextNumber(-0.2, 0.2)), color:Lerp(C(150, 120, 80), 0.3), M.Sandstone)
		end
	end
end

-- the great Sphinx: lion body lying down, paws stretched out, a king's head with the striped head-cloth (faces +Z)
local function sphinx(f, sp)
	local s1, s2, s3 = C(214, 178, 120), C(194, 158, 104), C(226, 194, 140)
	local function B(sz, x, y, zz, col)
		return box(f, sz, CFrame.new(sp + V(x, y, zz)), col or s1, M.Sandstone)
	end
	B(V(26, 1.6, 64), 0, 0.8, 0, C(190, 160, 115)) -- bedrock
	-- back: body, rounded haunches, tucked legs, tail
	B(V(13, 10, 22), 0, 6.6, -16)
	for _, sx in ipairs({ -1, 1 }) do
		ball(f, 12, sp + V(sx * 3.3, 7, -22.5), s1, M.Sandstone)
		B(V(3.5, 4, 14), sx * 7, 3.6, -17, s2)
		B(V(4, 2.4, 4.5), sx * 7, 2.8, -8.5, s3)
	end
	B(V(1.2, 1.2, 13), 6.9, 2.4, -18, s2) -- tail curled along the side
	-- middle and chest
	B(V(12.5, 9.5, 18), 0, 6.35, 2)
	B(V(12, 14, 9), 0, 8.6, 13, s3)
	-- front legs and big paws
	for _, sx in ipairs({ -1, 1 }) do
		B(V(4, 4.2, 19), sx * 4.6, 3.7, 22)
		B(V(4.6, 3.2, 4), sx * 4.6, 3.2, 31.5, s3)
		for t = -1, 1, 2 do
			B(V(0.25, 2.4, 0.4), sx * 4.6 + t * 1.1, 3.4, 33.4, C(150, 118, 78))
		end
	end
	-- neck, head and face
	B(V(8, 6, 6), 0, 17, 14)
	B(V(7.5, 8, 7), 0, 22, 15.5, s3)
	B(V(1.4, 2.4, 1.4), 0, 21.2, 19.4, s1) -- nose
	for _, sx in ipairs({ -1, 1 }) do
		B(V(1.6, 0.6, 0.4), sx * 1.8, 23.1, 19.1, C(110, 85, 55)) -- eyes
		B(V(2.2, 0.5, 0.7), sx * 1.8, 24, 19.2, s2) -- brows
		B(V(0.8, 2.2, 1.4), sx * 4.0, 22.3, 15.6, s1) -- ears
	end
	B(V(2.6, 0.4, 0.3), 0, 19.4, 19.1, C(150, 115, 75)) -- mouth
	B(V(2.6, 1.8, 1.4), 0, 17.6, 18.4, s2) -- chin
	-- the striped royal head-cloth
	B(V(9, 2.4, 8.5), 0, 27, 15, s2)
	B(V(8.2, 1, 0.6), 0, 25.7, 19.1, s2)
	B(V(3.2, 3.4, 4), 0, 24, 10.5, s2)
	for _, sx in ipairs({ -1, 1 }) do
		B(V(2.2, 8, 6), sx * 4.9, 21.5, 14.6, s2)
		B(V(3, 6, 6.5), sx * 5.6, 15.5, 13.5, s2)
		for y = 17, 25, 2 do
			B(V(0.2, 0.6, 6.1), sx * 6.05, y, 14.6, C(165, 130, 85))
		end
	end
	-- weathered blocks lying around
	for _ = 1, 8 do
		local sz = rng:NextNumber(1.5, 3.5)
		box(f, V(sz * 1.3, sz, sz), CFrame.new(sp + V(rng:NextNumber(-16, 16), sz / 2 + 1.4, rng:NextNumber(-30, 30))) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), s2, M.Sandstone)
	end
end

-- palms, green bushes, clay pots and old stone blocks round the pyramids, like an oasis on the edge of the desert
local function egyptOasis(z, f)
	local o = z.origin
	local blocked = {
		{ -52, -95, -8, -14 }, -- sphinx
		{ 55, -205, 135, -140 }, -- camels
		{ -80, -360, 80, -200 }, { -240, -290, -120, -170 }, { 122, -378, 218, -282 }, -- pyramids
		{ 85, -240, 145, -210 }, -- small pyramids
		{ 12, -200, 28, -122 }, -- the path
	}
	local function free(x, zz)
		for _, b in ipairs(blocked) do
			if x > b[1] and x < b[3] and zz > b[2] and zz < b[4] then
				return false
			end
		end
		return true
	end
	local nc = { CanCollide = false }
	local function spot()
		for _ = 1, 20 do
			local x, zz = rng:NextNumber(-250, 250), rng:NextNumber(-400, -126)
			if free(x, zz) then
				local gy = groundY(o + V(x, 0, zz))
				return V(o.X + x, gy, o.Z + zz)
			end
		end
	end
	for _ = 1, 22 do
		local p = spot()
		if p then
			palm(f, p)
			if rng:NextNumber() < 0.6 then
				palm(f, p + V(rng:NextNumber(-6, 6), 0, rng:NextNumber(-6, 6)))
			end
		end
	end
	for _ = 1, 45 do
		local p = spot()
		if p then
			local g = pick({ C(90, 135, 55), C(110, 150, 60), C(75, 120, 50) })
			ball(f, rng:NextNumber(2.5, 4.5), p + V(0, 0.8, 0), g, M.LeafyGrass, nc)
			ball(f, rng:NextNumber(2, 3.5), p + V(rng:NextNumber(-2, 2), 0.6, rng:NextNumber(-2, 2)), g:Lerp(C(160, 170, 80), 0.3), M.LeafyGrass, nc)
		end
	end
	for _ = 1, 14 do
		local p = spot()
		if p then
			for k = 1, rng:NextInteger(2, 4) do
				local q = p + V(k * 2.4 - 4, 0, rng:NextNumber(-1, 1))
				local d = rng:NextNumber(1.8, 2.6)
				local col = pick({ C(170, 95, 55), C(150, 85, 50), C(120, 110, 100), C(185, 120, 70) })
				ball(f, d, q + V(0, d / 2, 0), col, M.Slate)
				vcyl(f, 0.7, d * 0.5, q + V(0, d + 0.2, 0), col:Lerp(C(0, 0, 0), 0.15), M.Slate)
			end
		end
	end
	for _ = 1, 12 do
		local p = spot()
		if p then
			for k = 1, rng:NextInteger(2, 4) do
				local sz = V(rng:NextNumber(3, 5), rng:NextNumber(2, 3), rng:NextNumber(3, 4))
				box(f, sz, CFrame.new(p + V(rng:NextNumber(-3, 3), sz.Y / 2 + (k > 2 and 2.5 or 0), rng:NextNumber(-3, 3))) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), pick({ C(205, 170, 115), C(190, 150, 100) }), M.Sandstone)
			end
		end
	end
	-- a stone path from the town to the pyramids
	box(f, V(12, 0.3, 80), CFrame.new(o + V(20, 0.15 + LIFT, -162)), C(196, 168, 120), M.Sandstone, { CanCollide = false })
end

-- ================= CAIRO: the Nile, the corniche, bridges, the Cairo Tower, feluccas and the green Nile valley ======
-- Layout (zone-relative): Giza pyramids + Sphinx in the west, the Nile from x 330 to 470 (Gezira island in the
-- middle), and old Cairo on the east bank: Khan el-Khalili, the museum and the Saladin Citadel on its hill.
WB.egyLion = function(f, cf)
	-- one of the four bronze lions of Qasr al-Nil bridge, lying on a stone plinth (faces cf.LookVector)
	local stone, bronze = C(214, 200, 170), C(78, 68, 50)
	box(f, V(5, 5, 10), cf * CFrame.new(0, 2.5, 0), stone, M.Limestone)
	box(f, V(5.6, 0.6, 10.6), cf * CFrame.new(0, 5.2, 0), stone, M.Limestone)
	local function B(size, x, y, zz, rot)
		return box(f, size, cf * CFrame.new(x, y, zz) * (rot or CFrame.new()), bronze, M.Metal)
	end
	B(V(3, 2.6, 6.4), 0, 6.8, 0.6)
	ball(f, 3.4, (cf * CFrame.new(0, 7.2, 3.4)).Position, bronze, M.Metal) -- haunch
	ball(f, 3.8, (cf * CFrame.new(0, 8.6, -2.4)).Position, bronze, M.Metal) -- mane
	B(V(2.2, 2, 2.4), 0, 8.6, -3.9) -- face
	B(V(1.4, 0.8, 1), 0, 8.1, -5.2) -- muzzle
	for _, sx in ipairs({ -0.8, 0.8 }) do
		B(V(1, 1, 4), sx, 6, -4.2) -- front paws
		ball(f, 0.4, (cf * CFrame.new(sx * 0.6, 9.2, -5.1)).Position, C(40, 34, 24), M.Metal, { CanCollide = false })
	end
	B(V(0.4, 0.4, 4), 1.5, 5.8, 3.6, CFrame.Angles(0, 0.3, 0)) -- tail
end

WB.egyCruise = function(f, cf, name)
	-- a Nile cruise boat tied up at the corniche: white decks, a long row of windows and a sun deck
	local white, blue = C(245, 245, 242), C(30, 70, 120)
	box(f, V(14, 4, 66), cf * CFrame.new(0, 0.5, 0), white, SMOOTH)
	box(f, V(14.1, 0.8, 66.1), cf * CFrame.new(0, 1.2, 0), blue, SMOOTH)
	wedge(f, V(14, 4, 8), cf * CFrame.new(0, 0.5, -37) * CFrame.Angles(0, math.pi, 0), white, SMOOTH)
	for k = 0, 1 do
		local y = 4 + k * 3
		box(f, V(13 - k, 3, 60 - k * 6), cf * CFrame.new(0, y, 2), white, SMOOTH)
		box(f, V(13.1 - k, 1, 58 - k * 6), cf * CFrame.new(0, y + 0.2, 2), C(40, 55, 70), M.Glass, { Transparency = 0.1 })
	end
	box(f, V(12, 0.4, 50), cf * CFrame.new(0, 8.7, 4), C(200, 160, 110), M.WoodPlanks)
	box(f, V(6, 0.6, 9), cf * CFrame.new(0, 9.1, 14), C(40, 170, 210), M.Glass, { Transparency = 0.2 })
	box(f, V(12, 0.3, 16), cf * CFrame.new(0, 12.6, -8), C(235, 225, 200), M.Fabric)
	for _, sx in ipairs({ -1, 1 }) do
		for zz = -15, -1, 7 do
			box(f, V(0.3, 3.5, 0.3), cf * CFrame.new(sx * 5.6, 10.8, zz), C(200, 200, 205), M.Metal)
		end
		box(f, V(0.2, 1.2, 50), cf * CFrame.new(sx * 5.9, 9.5, 4), C(200, 200, 205), M.Metal, { CanCollide = false })
		sign(f, name, cf * CFrame.new(sx * 7.06, 2.6, 6) * CFrame.Angles(0, sx * math.pi / 2, 0), V(18, 1.6, 0.1), white, blue)
	end
	for k = 0, 3 do
		box(f, V(2, 0.5, 4.2), cf * CFrame.new(-3 + k * 2, 9.2, 22), C(240, 140, 60), M.Fabric)
	end
	vcyl(f, 5, 1.6, (cf * CFrame.new(0, 11.5, 26)).Position, C(30, 70, 120), M.Metal)
end

WB.egyNile = function(z)
	local o = z.origin
	local f = folder("The Nile", z.folder)
	local nc = { CanCollide = false }
	local green, stone = C(40, 90, 60), C(214, 200, 170)
	-- GEZIRA ISLAND in the middle of the river (gardens, palms and the Cairo Tower)
	fillRect(z, 378, 90, 432, 380, M.Grass, 40)
	fillRect(z, 376, 86, 434, 384, M.Sand, 1)
	fillRect(z, 380, 92, 430, 378, M.Grass, 2)
	for zz = 110, 360, 30 do
		palm(f, o + V(384, 0, zz))
		palm(f, o + V(426, 0, zz + 15))
	end
	box(f, V(6, 0.3, 270), CFrame.new(o + V(405, LIFT + 0.15, 235)), C(200, 180, 140), M.Pavement, nc)
	local sgn = box(f, V(1, 5, 1), CFrame.new(o + V(400, 2.5, 100)), green, M.Metal)
	label(sgn, "🌴 GEZIRA ISLAND · gardens & the Cairo Tower", 4, C(220, 255, 220), 14, 2.4)
	-- footbridge from the east bank to the island
	box(f, V(42, 0.8, 6), CFrame.new(o + V(452, 2.6, 235)), C(150, 110, 70), M.WoodPlanks)
	for _, sz in ipairs({ -2.8, 2.8 }) do
		box(f, V(42, 0.3, 0.3), CFrame.new(o + V(452, 4.4, 235 + sz)), C(40, 80, 60), M.Metal, nc)
	end
	for x = 436, 468, 8 do
		vcyl(f, 6, 0.8, o + V(x, -1, 235), C(120, 110, 100), M.Concrete)
	end
	wedge(f, V(6, 3, 4), CFrame.new(o + V(475, 1.5, 235)) * CFrame.Angles(0, -math.pi / 2, 0), C(150, 110, 70), M.WoodPlanks)
	wedge(f, V(6, 3, 4), CFrame.new(o + V(429, 1.5, 235)) * CFrame.Angles(0, math.pi / 2, 0), C(150, 110, 70), M.WoodPlanks)

	-- THE CAIRO TOWER: a tall lattice tower shaped like a lotus plant, with a viewing deck at the top
	local tc = o + V(405, 0, 235)
	local tcol = C(206, 182, 148)
	vcyl(f, 6, 18, tc + V(0, 3, 0), stone, M.Limestone)
	vcyl(f, 116, 11, tc + V(0, 62, 0), tcol, M.Concrete)
	for band = 0, 6 do
		for k = 0, 7 do
			local a = k * math.pi / 4 + (band % 2) * math.pi / 8
			for _, tilt in ipairs({ 0.55, -0.55 }) do
				box(f, V(0.5, 16, 0.5), CFrame.new(tc + V(0, 14 + band * 15, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -5.7) * CFrame.Angles(0, 0, tilt), C(176, 150, 115), M.Concrete, nc)
			end
		end
	end
	vcyl(f, 6, 15, tc + V(0, 113, 0), C(50, 70, 80), M.Glass, { Transparency = 0.2 }) -- revolving restaurant
	vcyl(f, 1, 21, tc + V(0, 119.5, 0), stone, M.Concrete) -- viewing deck
	for k = 0, 11 do -- lotus petals
		local a = k * math.pi / 6
		wedge(f, V(4, 9, 3), CFrame.new(tc + V(0, 124.5, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -10.6) * CFrame.Angles(math.rad(-14), 0, 0), tcol, M.Concrete)
	end
	for k = 0, 23 do
		local a = k * math.pi / 12
		box(f, V(2.8, 0.3, 0.3), CFrame.new(tc + V(0, 123.2, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -9.6), C(60, 60, 64), M.Metal)
		box(f, V(0.2, 3, 0.2), CFrame.new(tc + V(0, 121.6, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -9.6), C(60, 60, 64), M.Metal, nc)
	end
	vcyl(f, 9, 5, tc + V(0, 124.5, 0), tcol, M.Concrete) -- lift housing
	vcyl(f, 1, 7, tc + V(0, 129.5, 0), tcol, M.Concrete)
	vcyl(f, 18, 0.8, tc + V(0, 139, 0), C(220, 220, 225), M.Metal)
	ball(f, 1.2, tc + V(0, 148.5, 0), C(255, 40, 40), M.Neon)
	local door = box(f, V(5, 7, 0.6), CFrame.new(tc + V(0, 3.5, -9.2)), C(60, 45, 30), M.Wood)
	prompt(door, "Lift to the top 🛗", "Cairo Tower · 187 m", "towerLift", "cairotower:0:1")
	label(door, "🗼 CAIRO TOWER · see all of Cairo, the Nile and the Pyramids", 5, C(255, 230, 160), 16, 2.4)
	local down = box(f, V(3, 6, 0.4), CFrame.new(tc + V(0, 123.5, -2.6)), C(60, 45, 30), M.Wood)
	prompt(down, "Lift down 🛗", "Back to Gezira Island", "towerLift", "cairotower:1:0")
	WB.lifts.cairotower = {
		zone = z.id, heights = { [0] = 0, [1] = 187 },
		names = { [0] = "Gezira Island", [1] = "the top of the CAIRO TOWER" },
		spots = {
			[0] = CFrame.lookAt(tc + V(0, 3, -15), tc + V(0, 3, -40)),
			[1] = CFrame.lookAt(tc + V(-5.5, 123.5, -5.5), tc + V(-40, 123.5, -40)),
		},
		xp = "Cairo Tower", post = "On top of the Cairo Tower: the Nile below and the Pyramids far away 🗼🌊🔺",
	}

	-- QASR AL-NIL BRIDGE across the river (with its four famous bronze lions)
	local deckY, BW = 9, 24
	box(f, V(208, 1.2, BW), CFrame.new(o + V(404, deckY - 0.6, 0)), C(70, 70, 75), M.Asphalt)
	for _, sz in ipairs({ -1, 1 }) do
		box(f, V(208, 0.5, 4), CFrame.new(o + V(404, deckY + 0.25, sz * (BW / 2 - 2))), C(190, 180, 160), M.Pavement)
		box(f, V(208, 1.6, 0.4), CFrame.new(o + V(404, deckY + 1.3, sz * (BW / 2 - 0.2))), C(35, 70, 60), M.Metal)
		box(f, V(208, 2.4, 0.6), CFrame.new(o + V(404, deckY - 2, sz * (BW / 2 - 0.3))), C(35, 70, 60), M.Metal)
		for x = 304, 504, 20 do
			vcyl(f, 8, 0.5, o + V(x, deckY + 4, sz * (BW / 2 - 0.4)), C(35, 70, 60), M.Metal)
			ball(f, 1.2, o + V(x, deckY + 8.4, sz * (BW / 2 - 0.4)), C(255, 240, 200), M.Neon, nc)
		end
		-- the steel arches under the deck between the piers
		for _, span in ipairs({ { 300, 360 }, { 360, 410 }, { 410, 460 }, { 460, 508 } }) do
			local a, b = span[1], span[2]
			for k = 0, 7 do
				local t0, t1 = k / 8, (k + 1) / 8
				local function ay(t)
					return deckY - 1.5 - 4 * (2 * t - 1) ^ 2 -- a shallow arch: highest in the middle of each span
				end
				local p0 = o + V(a + (b - a) * t0, ay(t0), sz * (BW / 2 - 1))
				local p1 = o + V(a + (b - a) * t1, ay(t1), sz * (BW / 2 - 1))
				box(f, V(0.8, 0.8, (p1 - p0).Magnitude + 0.3), CFrame.lookAt((p0 + p1) / 2, p1), C(35, 70, 60), M.Metal)
			end
		end
	end
	for _, x in ipairs({ 360, 410, 460 }) do
		box(f, V(5, deckY + 30, BW - 4), CFrame.new(o + V(x, deckY - 1.2 - (deckY + 30) / 2, 0)), stone, M.Limestone)
	end
	-- ramps down to the banks
	wedge(f, V(BW, deckY, 38), CFrame.new(o + V(281, deckY / 2 - 0.05, 0)) * CFrame.Angles(0, math.rad(90), 0), C(70, 70, 75), M.Asphalt)
	wedge(f, V(BW, deckY, 38), CFrame.new(o + V(527, deckY / 2 - 0.05, 0)) * CFrame.Angles(0, math.rad(-90), 0), C(70, 70, 75), M.Asphalt)
	for _, end_ in ipairs({ { 262, 1 }, { 546, -1 } }) do
		for _, sz in ipairs({ -1, 1 }) do
			WB.egyLion(f, CFrame.lookAt(o + V(end_[1] - end_[2] * 2, 0, sz * (BW / 2 + 4)), o + V(end_[1] - end_[2] * 40, 0, sz * (BW / 2 + 4))))
		end
	end
	local bl = box(f, V(1, 1, 1), CFrame.new(o + V(404, deckY + 6, 0)), stone, M.Metal, { Transparency = 1, CanCollide = false })
	label(bl, "🦁 QASR AL-NIL BRIDGE", 3, C(255, 230, 160), 12, 2)

	-- THE CORNICHE on both banks: a riverside walk with green lamps, palms and benches
	local function corniche(x1, x2, z1, z2, railX)
		box(f, V(x2 - x1, 0.3, z2 - z1), CFrame.new(o + V((x1 + x2) / 2, LIFT + 0.15, (z1 + z2) / 2)), C(205, 190, 160), M.Pavement, nc)
		box(f, V(0.6, 1.2, z2 - z1), CFrame.new(o + V(railX, 0.6, (z1 + z2) / 2)), stone, M.Limestone)
		box(f, V(0.3, 0.3, z2 - z1), CFrame.new(o + V(railX, 3.2, (z1 + z2) / 2)), C(30, 60, 50), M.Metal, nc)
		for zz = z1 + 10, z2 - 10, 40 do
			if math.abs(zz) > 16 then
				box(f, V(0.3, 2, 0.3), CFrame.new(o + V(railX, 2.2, zz)), C(30, 60, 50), M.Metal, nc)
				vcyl(f, 8, 0.5, o + V((x1 + x2) / 2, 4, zz), C(30, 60, 50), M.Metal)
				ball(f, 1.3, o + V((x1 + x2) / 2, 8.6, zz), C(255, 236, 190), M.Neon, nc)
				palm(f, o + V((x1 + x2) / 2 + (railX < x1 + 1 and 8 or -8), 0, zz + 20))
				box(f, V(1.6, 1.4, 5), CFrame.new(o + V((x1 + x2) / 2 + (railX < x1 + 1 and -4 or 4), 0.7, zz + 10)), C(120, 80, 50), M.Wood)
			end
		end
	end
	corniche(300, 329, -140, 120, 329.4)
	corniche(471, 500, -470, 700, 470.6)
	box(f, V(20, 0.4, 1170), CFrame.new(o + V(512, LIFT - 0.15, 115)), C(50, 50, 55), M.Asphalt, nc)
	box(f, V(0.4, 0.42, 1170), CFrame.new(o + V(512, LIFT - 0.14, 115)), C(235, 235, 235), SMOOTH, nc)
	-- walkers along the corniches
	for _, w in ipairs({ { 314, -130, 110 }, { 486, -440, 680 }, { 488, 680, -440 } }) do
		addPerson({ zone = z.id, path = { o + V(w[1], 0, w[2]), o + V(w[1], 0, w[3]) } })
	end
	-- moored Nile cruise boats (made-up names) and a felucca dock
	WB.egyCruise(f, CFrame.lookAt(o + V(462, 0, -200), o + V(462, 0, -300)), "NILE LOTUS")
	WB.egyCruise(f, CFrame.lookAt(o + V(462, 0, -330), o + V(462, 0, -430)), "PHARAOH STAR")
	for _, zz in ipairs({ -200, -330 }) do
		box(f, V(8, 0.5, 3), CFrame.new(o + V(470, 1.6, zz)), C(150, 110, 70), M.WoodPlanks)
	end
	pcall(boatDock, z, V(330, 0, -80), V(1, 0, 0))

	-- THE GREEN NILE VALLEY: fields and date palms right next to the desert (south of the city)
	local function fields(x1, z1, x2, z2)
		fillRect(z, x1, z1, x2, z2, M.Grass, 2)
		local greens = { C(80, 140, 50), C(110, 160, 60), C(60, 120, 45), C(150, 170, 70), C(95, 150, 55) }
		local k = 0
		for zz = z1, z2 - 40, 44 do
			for xx = x1, x2 - 28, 32 do
				k += 1
				local col = greens[k % #greens + 1]
				for r = 0, 3 do
					box(f, V(28, 0.5, 9.4), CFrame.new(o + V(xx + 14, LIFT + 0.25, zz + 5 + r * 10.4)), (r % 2 == 0) and col or col:Lerp(C(120, 95, 60), 0.35), M.LeafyGrass, nc)
				end
			end
		end
		-- an irrigation canal and a mud-brick farmhouse
		box(f, V(2.6, 0.3, z2 - z1), CFrame.new(o + V(x1 + 1.3, LIFT + 0.2, (z1 + z2) / 2)), C(70, 110, 100), M.Glass, { Transparency = 0.2, CanCollide = false })
		local fh = o + V(x1 + 16, 0, z1 + 30)
		box(f, V(12, 8, 10), CFrame.new(fh + V(0, 4, 0)), C(165, 125, 85), M.Ground)
		box(f, V(12.6, 0.6, 10.6), CFrame.new(fh + V(0, 8.2, 0)), C(130, 100, 70), M.Wood)
		box(f, V(2.4, 4, 0.3), CFrame.new(fh + V(0, 2, -5.1)), C(60, 90, 120), M.Wood)
		ball(f, 4, fh + V(3, 9, 2), C(190, 150, 100), M.Ground) -- pigeon tower dome
	end
	fields(236, -700, 326, -150)
	fields(474, -1100, 760, -560)
	for zz = -680, -170, 34 do
		palm(f, o + V(rng:NextNumber(240, 322), 0, zz))
	end
	addPerson({ zone = z.id, path = { o + V(250, 0, -620), o + V(250, 0, -180) } })
	-- reeds, papyrus and water hyacinth along the quiet banks, and white egrets
	local function reeds(x, z1, z2, dir)
		for zz = z1, z2, 60 do
			local base = o + V(x + rng:NextNumber(-2, 2), 0, zz + rng:NextNumber(-10, 10))
			for k = 1, 4 do
				local h = rng:NextNumber(4, 7)
				local p = base + V(rng:NextNumber(-2, 2) * dir, 0, rng:NextNumber(-3, 3))
				vcyl(f, h, 0.25, p + V(0, h / 2 - 0.5, 0), C(90, 130, 60), M.Grass, nc)
				if k <= 2 then
					ball(f, 1.4, p + V(0, h - 0.4, 0), C(120, 150, 70), M.LeafyGrass, nc)
				end
			end
			if rng:NextNumber() < 0.6 then
				local hp = o + V(x + dir * rng:NextNumber(6, 16), 0.05, zz + rng:NextNumber(-8, 8))
				vcyl(f, 0.15, rng:NextNumber(3, 6), hp, C(60, 120, 60), M.LeafyGrass, nc)
				ball(f, 0.5, hp + V(0.6, 0.25, 0), C(190, 160, 230), SMOOTH, nc)
			end
		end
	end
	reeds(332, -1400, -160, 1)
	reeds(468, -1400, -490, -1)
	reeds(332, 470, 1400, 1)
	reeds(468, 710, 1400, -1)
	for i = 1, 8 do
		local ep = o + V(i % 2 == 0 and 326 or 474, 0, -300 - i * 110)
		box(f, V(0.6, 0.6, 1.3), CFrame.new(ep + V(0, 2.4, 0)), C(250, 250, 250), SMOOTH, nc)
		box(f, V(0.2, 1, 0.2), CFrame.new(ep + V(0, 3.1, -0.6)), C(250, 250, 250), SMOOTH, nc)
		box(f, V(0.25, 0.25, 0.6), CFrame.new(ep + V(0, 3.6, -0.9)), C(240, 200, 60), SMOOTH, nc)
		for _, sx in ipairs({ -0.15, 0.15 }) do
			box(f, V(0.1, 2.2, 0.1), CFrame.new(ep + V(sx, 1.1, 0)), C(40, 40, 40), SMOOTH, nc)
		end
	end
end

-- THE GREAT PYRAMID: climb the wooden steps to the entrance and go inside: the Grand Gallery leads
-- up to the King's Chamber with its granite sarcophagus. (Built deep under the pyramid, so it's a separate room.)
WB.egyPyramidInside = function(z)
	local o = z.origin
	local f = folder("Inside the Great Pyramid", z.folder)
	local lime, granite = C(205, 180, 135), C(150, 80, 70)
	-- the steps up to the entrance on the north face
	wedge(f, V(6, 15, 22), CFrame.new(o + V(0, 7.5, -205)) * CFrame.Angles(0, math.pi, 0), C(140, 100, 60), M.WoodPlanks)
	for _, sx in ipairs({ -3.1, 3.1 }) do
		box(f, V(0.3, 0.3, 23), CFrame.new(o + V(sx, 10.5, -205)) * CFrame.Angles(math.rad(34), 0, 0), C(90, 60, 35), M.Wood)
	end
	box(f, V(6, 0.6, 3), CFrame.new(o + V(0, 14.8, -216.8)), C(140, 100, 60), M.WoodPlanks)
	local door = box(f, V(4.4, 5, 0.4), CFrame.new(o + V(0, 17.6, -216.6)), C(40, 30, 20), M.Slate, { Transparency = 0.3 })
	prompt(door, "Go inside the pyramid 🔦", "The Great Pyramid", "towerLift", "pyramid:0:1")
	label(door, "🔺 Go INSIDE the Great Pyramid!", 4, C(255, 225, 150), 12, 2)
	-- inside
	local B = o + V(0, -90, 0)
	box(f, V(12, 1, 10), CFrame.new(B + V(0, -0.5, -235)), lime, M.Limestone)
	wedge(f, V(7, 12, 52), CFrame.new(B + V(0, 6, -266)) * CFrame.Angles(0, math.pi, 0), lime, M.Limestone)
	-- the Grand Gallery's tall walls, each course of stone sticking out a little more (corbelled)
	for _, sx in ipairs({ -1, 1 }) do
		for k = 0, 7 do
			box(f, V(1.4, 4.6, 60), CFrame.new(B + V(sx * (4.2 - k * 0.42), 1.3 + k * 4.5, -260)), lime:Lerp(C(150, 120, 80), k * 0.05), M.Limestone)
		end
	end
	box(f, V(4, 1, 60), CFrame.new(B + V(0, 35.6, -260)), lime, M.Limestone)
	box(f, V(12, 15, 1), CFrame.new(B + V(0, 31, -290.5)), lime, M.Limestone)
	box(f, V(12, 40, 1), CFrame.new(B + V(0, 18, -230)), lime, M.Limestone)
	local exitA = box(f, V(4, 6, 0.4), CFrame.new(B + V(0, 3, -230.6)), C(40, 30, 20), M.Slate)
	prompt(exitA, "Go back outside ☀️", "Pyramid entrance", "towerLift", "pyramid:1:0")
	-- THE KING'S CHAMBER (red granite)
	local kc = B + V(0, 12, -296)
	box(f, V(22, 1, 12), CFrame.new(kc + V(0, -0.5, 0)), granite, M.Granite)
	box(f, V(22, 1, 12), CFrame.new(kc + V(0, 12, 0)), granite, M.Granite)
	box(f, V(22, 12, 1), CFrame.new(kc + V(0, 6, -6)), granite, M.Granite)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(1, 12, 12), CFrame.new(kc + V(sx * 10.5, 6, 0)), granite, M.Granite)
		box(f, V(8.5, 12, 1), CFrame.new(kc + V(sx * 6.75, 6, 6)), granite, M.Granite)
	end
	box(f, V(5, 6, 1), CFrame.new(kc + V(0, 9, 6)), granite, M.Granite)
	-- the empty stone coffin
	box(f, V(3.4, 3.4, 7.6), CFrame.new(kc + V(6, 1.7, -1.5)), C(120, 70, 60), M.Granite)
	box(f, V(2.4, 0.4, 6.6), CFrame.new(kc + V(6, 3.25, -1.5)), C(30, 20, 18), M.Slate)
	sign(f, "👑 THE KING'S CHAMBER\nThe pyramid was built about 4,500 years ago,\nwith over 2 million stone blocks!", CFrame.lookAt(kc + V(-6, 5, -5.4), kc + V(-6, 5, 10)), V(8, 3.4, 0.2), C(40, 25, 20), C(255, 220, 150))
	local exitB = box(f, V(3, 5, 0.4), CFrame.new(kc + V(-9.8, 2.5, 2)) * CFrame.Angles(0, math.pi / 2, 0), C(40, 30, 20), M.Slate)
	prompt(exitB, "Go back outside ☀️", "Pyramid entrance", "towerLift", "pyramid:1:0")
	-- torches (warm lights)
	for _, p in ipairs({ B + V(3, 4, -240), B + V(-3, 10, -262), B + V(3, 15, -285), kc + V(0, 9, 0) }) do
		local t = ball(f, 0.6, p, C(255, 170, 70), M.Neon, { CanCollide = false })
		local l = Instance.new("PointLight")
		l.Range, l.Brightness, l.Color = 24, 1.4, C(255, 190, 110)
		l.Parent = t
	end
	WB.lifts.pyramid = {
		zone = z.id, heights = { [0] = 17, [1] = 43 }, icon = "🔦",
		names = { [0] = "the pyramid entrance", [1] = "the GRAND GALLERY inside the Great Pyramid" },
		spots = {
			[0] = CFrame.lookAt(o + V(0, 3, -190), o + V(0, 3, -150)),
			[1] = CFrame.lookAt(B + V(0, 3, -234), B + V(0, 3, -260)),
		},
		msg = { [1] = "🔺 You're INSIDE the Great Pyramid! Walk up the Grand Gallery to the King's Chamber 👑" },
		xp = "Inside the Great Pyramid", post = "I went INSIDE the Great Pyramid of Giza and found the King's Chamber 🔺👑",
	}
end

-- a minaret (tall, slim, two balconies, pointed top) and a mosque dome, for the "city of a thousand minarets"
WB.egyMinaret = function(f, p, h, col, top)
	col = col or C(214, 196, 160)
	box(f, V(5, h * 0.3, 5), CFrame.new(p + V(0, h * 0.15, 0)), col, M.Sandstone)
	vcyl(f, h * 0.7, 3.6, p + V(0, h * 0.3 + h * 0.35, 0), col, M.Sandstone)
	for _, t in ipairs({ 0.55, 0.82 }) do
		vcyl(f, 0.8, 5.2, p + V(0, h * t, 0), col:Lerp(C(255, 255, 255), 0.2), M.Limestone)
	end
	for k = 0, 3 do
		vcyl(f, 2, 3.2 - k * 0.8, p + V(0, h + 1 + k * 2, 0), top or C(120, 125, 130), M.Slate)
	end
	vcyl(f, 2, 0.2, p + V(0, h + 9.5, 0), C(212, 175, 55), M.Metal)
	ball(f, 0.6, p + V(0, h + 10.4, 0), C(212, 175, 55), M.Metal)
end

-- KHAN EL-KHALILI: the old covered bazaar. Narrow lanes, shops packed with spices, lanterns, brass, carpets
-- and perfume bottles, carved wooden window screens above, strings of lanterns across the lanes, a stone gate.
WB.egyKhan = function(z)
	local o = z.origin
	local f = folder("Khan el-Khalili", z.folder)
	local nc = { CanCollide = false }
	local X1, X2, Z1, Z2 = 590, 790, 30, 190
	box(f, V(X2 - X1, 0.3, Z2 - Z1), CFrame.new(o + V((X1 + X2) / 2, LIFT + 0.15, (Z1 + Z2) / 2)), C(170, 150, 120), M.Cobblestone, nc)
	local walls = { C(196, 160, 110), C(180, 140, 95), C(210, 180, 135), C(160, 120, 80) }
	local wood = C(95, 60, 35)
	local goods = {
		function(p) -- spices piled in cones
			for k = 0, 3 do
				local col = ({ C(200, 60, 30), C(230, 170, 30), C(150, 100, 40), C(110, 140, 50) })[k + 1]
				local q = p + V(-1.8 + k * 1.2, 0, 0)
				vcyl(f, 0.4, 1.2, q + V(0, 2.6, 0), C(160, 120, 70), M.Wood, nc)
				for j = 0, 2 do
					vcyl(f, 0.35, 0.95 - j * 0.3, q + V(0, 2.95 + j * 0.3, 0), col, M.Sand, nc)
				end
			end
		end,
		function(p) -- lanterns (coloured glass)
			for k = 0, 4 do
				local q = p + V(-2 + k, 4.6 + (k % 2) * 0.6, 0)
				local col = ({ C(230, 60, 60), C(60, 130, 230), C(240, 190, 50), C(60, 200, 120), C(200, 80, 220) })[k + 1]
				ball(f, 0.8, q, col, M.Neon, nc)
				box(f, V(0.1, 1, 0.1), CFrame.new(q + V(0, 0.8, 0)), C(60, 50, 30), M.Metal, nc)
			end
		end,
		function(p) -- brass and copper plates
			for k = 0, 3 do
				local d = vcyl(f, 0.15, 1.6, p + V(-1.8 + k * 1.2, 3.6 + (k % 2) * 1.2, 0.6), (k % 2 == 0) and C(212, 175, 55) or C(184, 115, 51), M.Metal, nc)
				d.CFrame = CFrame.new(d.Position) * CFrame.Angles(0, math.rad(90), 0)
			end
		end,
		function(p) -- carpets hanging up
			for k = 0, 2 do
				local col = ({ C(150, 30, 40), C(40, 60, 120), C(170, 110, 40) })[k + 1]
				box(f, V(1.6, 4, 0.15), CFrame.new(p + V(-1.8 + k * 1.8, 3.2, 0.7)), col, M.Fabric, nc)
				box(f, V(1, 3, 0.16), CFrame.new(p + V(-1.8 + k * 1.8, 3.2, 0.71)), col:Lerp(C(240, 220, 170), 0.4), M.Fabric, nc)
			end
		end,
		function(p) -- perfume bottles
			for k = 0, 5 do
				local col = ({ C(230, 80, 150), C(80, 180, 230), C(240, 200, 60), C(120, 230, 160) })[k % 4 + 1]
				ball(f, 0.5, p + V(-1.8 + k * 0.7, 2.75, 0), col, M.Glass, { CanCollide = false, Transparency = 0.2 })
				box(f, V(0.12, 0.4, 0.12), CFrame.new(p + V(-1.8 + k * 0.7, 3.15, 0)), C(212, 175, 55), M.Metal, nc)
			end
		end,
		function(p) -- papyrus pictures and scarves
			box(f, V(1.4, 1.8, 0.1), CFrame.new(p + V(-1.2, 3.8, 0.7)), C(225, 205, 160), M.Fabric, nc)
			box(f, V(1, 1.2, 0.11), CFrame.new(p + V(-1.2, 3.8, 0.71)), C(50, 110, 150), M.Fabric, nc)
			for k = 0, 2 do
				box(f, V(0.6, 3, 0.1), CFrame.new(p + V(0.6 + k * 0.7, 3.6, 0.7)), Color3.fromHSV(k / 3 + 0.05, 0.7, 0.85), M.Fabric, nc)
			end
		end,
	}
	-- shop rows: blocks between the lanes; shops face the lanes
	local blocks = { { 594, 636, 34, 105 }, { 645, 735, 34, 105 }, { 744, 786, 34, 105 }, { 594, 636, 115, 186 }, { 645, 735, 115, 186 }, { 744, 786, 115, 186 } }
	local gi = 0
	for bi, b in ipairs(blocks) do
		local x1, x2, z1, z2 = b[1], b[2], b[3], b[4]
		local h = 13 + (bi % 3) * 2
		local col = walls[bi % #walls + 1]
		box(f, V(x2 - x1, h, z2 - z1), CFrame.new(o + V((x1 + x2) / 2, h / 2, (z1 + z2) / 2)), col, M.Sandstone)
		box(f, V(x2 - x1 + 0.6, 0.8, z2 - z1 + 0.6), CFrame.new(o + V((x1 + x2) / 2, h + 0.4, (z1 + z2) / 2)), col:Lerp(C(255, 255, 255), 0.15), M.Sandstone)
		-- the side facing the main lane (z = 110)
		local faceZ = (z2 < 110) and z2 or z1
		local out = (z2 < 110) and 1 or -1
		for x = x1 + 3.5, x2 - 3.5, 7 do
			gi += 1
			local fp = o + V(x, 0, faceZ + out * 0.6)
			box(f, V(5.6, 5.4, 0.6), CFrame.new(fp + V(0, 2.7, -out * 0.4)), C(40, 28, 20), M.Wood, nc) -- dark shop opening
			box(f, V(6.4, 0.3, 2.6), CFrame.new(fp + V(0, 6.1, out * 1.1)) * CFrame.Angles(math.rad(-out * 14), 0, 0), Color3.fromHSV((gi * 0.13) % 1, 0.55, 0.8), M.Fabric, nc)
			box(f, V(5, 2.2, 1.2), CFrame.new(fp + V(0, 1.1, out * 0.6)), wood, M.Wood) -- display counter
			local goodsAt = fp + V(0, 0, out * 0.6)
			goods[gi % #goods + 1](goodsAt)
			-- carved wooden screen (mashrabiya) on the floor above
			if gi % 2 == 0 then
				local mp = o + V(x, 9, faceZ + out * 1)
				box(f, V(4.6, 4, 2), CFrame.new(mp), C(90, 55, 30), M.Wood)
				for k = -1, 1 do
					box(f, V(4.7, 0.2, 2.1), CFrame.new(mp + V(0, k * 1.2, 0)), C(60, 35, 20), M.Wood, nc)
					box(f, V(0.2, 4.1, 2.1), CFrame.new(mp + V(k * 1.4, 0, 0)), C(60, 35, 20), M.Wood, nc)
				end
			end
		end
	end
	-- lanterns strung across the main lane, and a cloth roof over parts of it
	for x = 600, 780, 12 do
		box(f, V(0.1, 0.1, 10), CFrame.new(o + V(x, 10, 110)), C(50, 40, 30), M.Metal, nc)
		for k = -1, 1 do
			local lp = o + V(x, 8.8, 110 + k * 3)
			ball(f, 0.9, lp, Color3.fromHSV(((x / 12) + k * 0.3) % 1, 0.6, 1), M.Neon, nc)
			box(f, V(0.08, 1.1, 0.08), CFrame.new(lp + V(0, 0.65, 0)), C(50, 40, 30), M.Metal, nc)
		end
	end
	for x = 610, 770, 40 do
		box(f, V(20, 0.15, 10.4), CFrame.new(o + V(x, 12.6, 110)), C(230, 215, 180), M.Fabric, { CanCollide = false, Transparency = 0.15 })
	end
	local glow = ball(f, 1, o + V(690, 9, 110), C(255, 200, 120), M.Neon, nc)
	local gl = Instance.new("PointLight")
	gl.Range, gl.Brightness, gl.Color = 40, 0.8, C(255, 200, 130)
	gl.Parent = glow
	-- THE GATE at the west end of the main lane: striped stone (red and cream bands) with a pointed arch
	local gp = o + V(588, 0, 110)
	for _, sz in ipairs({ -1, 1 }) do
		for k = 0, 9 do
			box(f, V(5, 1.8, 5), CFrame.new(gp + V(0, 0.9 + k * 1.8, sz * 7.5)), (k % 2 == 0) and C(220, 200, 165) or C(170, 70, 50), M.Sandstone)
		end
		wedge(f, V(5, 4, 5), CFrame.new(gp + V(0, 12, sz * 2.5)) * CFrame.Angles(0, sz > 0 and 0 or math.pi, 0) * CFrame.Angles(0, 0, math.pi), C(220, 200, 165), M.Sandstone)
	end
	box(f, V(5, 4, 20), CFrame.new(gp + V(0, 16, 0)), C(220, 200, 165), M.Sandstone)
	for k = -4, 4 do
		box(f, V(5.2, 1.4, 1.2), CFrame.new(gp + V(0, 18.6, k * 2.2)), C(200, 180, 140), M.Sandstone)
	end
	sign(f, "KHAN EL-KHALILI · BAZAAR", CFrame.lookAt(gp + V(-2.6, 15.6, 0), gp + V(-30, 15.6, 0)), V(16, 1.8, 0.2), C(40, 70, 60), C(255, 220, 140))
	local gl2 = box(f, V(1, 1, 1), CFrame.new(gp + V(-3, 4, 0)), C(0, 0, 0), M.Wood, { Transparency = 1, CanCollide = false })
	label(gl2, "🛍️ KHAN EL-KHALILI · spices, lanterns, brass & carpets", 3, C(255, 225, 150), 16, 2.4)
	-- a mosque with a dome and two minarets just north of the bazaar
	local mq = o + V(690, 0, 214)
	box(f, V(40, 14, 22), CFrame.new(mq + V(0, 7, 0)), C(220, 200, 160), M.Sandstone)
	vcyl(f, 4, 16, mq + V(0, 16, 0), C(220, 200, 160), M.Sandstone)
	ball(f, 16, mq + V(0, 18, 0), C(150, 140, 120), M.Slate)
	vcyl(f, 3, 0.3, mq + V(0, 27.5, 0), C(212, 175, 55), M.Metal)
	WB.egyMinaret(f, mq + V(-22, 0, 4), 34)
	WB.egyMinaret(f, mq + V(22, 0, 4), 34)
	-- shopkeepers and shoppers
	for k = 0, 7 do
		local x = 600 + k * 24
		local zz = (k % 2 == 0) and 103 or 117
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(x, 0, zz), o + V(x, 0, 110)), wave = k % 3 == 0 })
	end
	addPerson({ zone = z.id, path = { o + V(594, 0, 109), o + V(786, 0, 111) } })
	addPerson({ zone = z.id, path = { o + V(786, 0, 109), o + V(594, 0, 111) } })
	addPerson({ zone = z.id, path = { o + V(640, 0, 36), o + V(640, 0, 184) } })
	addPerson({ zone = z.id, path = { o + V(740, 0, 184), o + V(740, 0, 36) } })
	pcall(snackStand, f, o + V(572, 0, 92), o + V(560, 0, 92), "egypt")
end

-- MIRROR CAFÉ: an old-style Cairo coffee house next to the bazaar: mirrors, brass lamps, little tables.
-- Sit down to order mint tea, koshari, ful, falafel and more (Egyptian menu).
WB.egyCafe = function(z)
	local o = z.origin
	local f = folder("Mirror Cafe", z.folder)
	local nc = { CanCollide = false }
	local cc = CFrame.lookAt(o + V(565, 0, 150), o + V(565, 0, 120)) -- front opens to the south (-Z local)
	local function P(size, x, y, zz, col, mat, extra)
		return box(f, size, cc * CFrame.new(x, y, zz), col, mat, extra)
	end
	P(V(40, 0.4, 30), 0, 0.2, 0, C(160, 120, 80), M.WoodPlanks)
	P(V(40, 10, 1), 0, 5, 15, C(110, 60, 40), M.Wood) -- back wall
	for _, sx in ipairs({ -1, 1 }) do
		P(V(1, 10, 30), sx * 19.5, 5, 0, C(110, 60, 40), M.Wood)
	end
	-- the mirrors in carved wooden frames
	for x = -15, 15, 6 do
		P(V(4.6, 6, 0.3), x, 5.5, 14.4, C(170, 120, 50), M.Wood)
		P(V(3.8, 5.2, 0.2), x, 5.5, 14.2, C(200, 215, 225), M.Glass, { Reflectance = 0.5 })
	end
	P(V(41, 1, 31), 0, 10.5, 0, C(90, 50, 30), M.Wood) -- roof
	sign(f, "☕ MIRROR CAFÉ · since the old days", cc * CFrame.new(0, 11.8, -15.3), V(20, 1.6, 0.3), C(60, 30, 20), C(255, 220, 140))
	for k = -2, 2 do
		local lp = (cc * CFrame.new(k * 7, 8.6, 0)).Position
		local bulb = ball(f, 1, lp, C(255, 190, 90), M.Neon, nc)
		vcyl(f, 1.4, 1.3, lp + V(0, 0.3, 0), C(212, 175, 55), M.Metal, nc)
		if k == 0 then
			local l = Instance.new("PointLight")
			l.Range, l.Brightness, l.Color = 30, 0.9, C(255, 200, 130)
			l.Parent = bulb
		end
	end
	local ti = 0
	for _, tx in ipairs({ -13, -4.5, 4.5, 13 }) do
		for _, tz in ipairs({ -6, 5 }) do
			ti += 1
			local tp = (cc * CFrame.new(tx, 0.4, tz)).Position
			vcyl(f, 2.6, 0.4, tp + V(0, 1.3, 0), C(60, 60, 64), M.Metal)
			vcyl(f, 0.2, 2.8, tp + V(0, 2.7, 0), C(200, 200, 195), M.Marble)
			for k, a in ipairs({ math.pi / 2, -math.pi / 2 }) do
				local cp = tp + V(math.sin(a) * 2.2, 0, math.cos(a) * 2.2)
				local cf = CFrame.lookAt(cp + V(0, 0.75, 0), tp + V(0, 0.75, 0))
				if (ti + k) % 4 == 0 then
					box(f, V(1.4, 1.5, 1.4), cf, C(120, 70, 40), M.Wood)
					WB.diner(z.id, f, cf * CFrame.new(0, 0.75, 0), tp.Y + 2.8, 1.6, ({ { "cup", C(120, 170, 90) }, { "bowl", C(190, 90, 50) }, { "box", C(110, 140, 60) } })[ti % 3 + 1])
				else
					WB.dineSeat(f, cf, V(1.4, 1.5, 1.4), C(120, 70, 40), M.Wood, "cairocafe", "Mirror Café · Cairo", 2.05, 1.6)
				end
				box(f, V(1.4, 2, 0.25), cf * CFrame.new(0, 1.7, 0.6), C(100, 55, 30), M.Wood)
			end
		end
	end
	local hint = P(V(1, 1, 1), 0, 4, -16, C(0, 0, 0), M.Wood, { Transparency = 1, CanCollide = false })
	label(hint, "☕ Sit down to order: mint tea, koshari, ful, falafel...", 3, C(255, 225, 150), 16, 2.2)
	addPerson({ zone = z.id, path = { (cc * CFrame.new(-16, 0.4, 0)).Position, (cc * CFrame.new(16, 0.4, 0)).Position } })
end

-- NATIONAL MUSEUM OF EGYPTIAN CIVILIZATION: a big modern museum by the lake, with the story of Egypt from the
-- first farmers to today, a giant pharaoh statue, gold treasures, and the dark, quiet ROYAL MUMMIES HALL.
WB.egyMuseum = function(z)
	local o = z.origin
	local f = folder("Museum of Egyptian Civilization", z.folder)
	local nc = { CanCollide = false }
	local stone, dark = C(200, 186, 160), C(60, 55, 50)
	-- the hall: 90 wide (along z), 120 deep (along x), door facing the Nile (west)
	local mc = CFrame.lookAt(o + V(690, 0.6, -330), o + V(500, 0.6, -330))
	WB.lonHall(f, mc, 90, 120, 26, stone, M.Concrete, 14, 13, { floor = C(215, 205, 185) })
	-- the tall front screen with vertical stone fins, and the name
	local front = mc * CFrame.new(0, 0, -61.5)
	for x = -44, 44, 3 do
		if math.abs(x) > 9 then
			box(f, V(1.2, 34, 2), front * CFrame.new(x, 17, -1), (x % 6 == 0) and C(170, 150, 120) or stone, M.Concrete)
		end
	end
	box(f, V(92, 6, 3), front * CFrame.new(0, 31, -1.2), C(170, 150, 120), M.Concrete)
	box(f, V(20, 4, 2), front * CFrame.new(0, 15, -1), C(170, 150, 120), M.Concrete)
	sign(f, "NATIONAL MUSEUM OF EGYPTIAN CIVILIZATION", front * CFrame.new(0, 31, -2.8), V(70, 3.2, 0.3), C(170, 150, 120), C(40, 35, 30))
	-- the stepped "pyramid" lantern on the roof
	for k = 0, 3 do
		box(f, V(40 - k * 9, 4, 40 - k * 9), mc * CFrame.new(0, 28.5 + k * 4, 10), k == 3 and C(212, 175, 55) or C(180, 165, 135), M.Concrete)
	end
	-- inside: the story of Egypt along the walls
	local eras = {
		{ "FIRST FARMERS ON THE NILE", { C(90, 140, 60), C(200, 170, 110), C(70, 120, 150) } },
		{ "THE PHARAOHS & THE PYRAMIDS", { C(225, 190, 120), C(200, 160, 60), C(60, 100, 160) } },
		{ "GREEKS & ROMANS IN EGYPT", { C(240, 235, 220), C(150, 60, 50), C(90, 90, 120) } },
		{ "COPTIC EGYPT", { C(200, 150, 90), C(120, 70, 50), C(240, 220, 170) } },
		{ "ISLAMIC CAIRO", { C(40, 110, 120), C(220, 200, 150), C(160, 50, 50) } },
		{ "MODERN EGYPT", { C(200, 30, 40), C(245, 245, 245), C(30, 30, 30) } },
	}
	for i, e in ipairs(eras) do
		local side = (i <= 3) and -1 or 1
		local zz = -42 + ((i - 1) % 3) * 22
		WB.lonPainting(f, mc * CFrame.new(side * 43.2, 9, zz) * CFrame.Angles(0, side * math.pi / 2, 0), 12, 7, e[2], e[1])
	end
	-- a giant seated pharaoh statue (made of granite)
	local sp = mc * CFrame.new(0, 0, -8)
	local gr = C(110, 95, 90)
	box(f, V(10, 3, 12), sp * CFrame.new(0, 1.5, 0), C(140, 125, 115), M.Granite)
	box(f, V(8, 7, 7), sp * CFrame.new(0, 6.5, 1.5), gr, M.Granite) -- seat & lap
	box(f, V(6.5, 8, 4), sp * CFrame.new(0, 14, 2.5), gr, M.Granite) -- body
	box(f, V(3.4, 3.8, 3.4), sp * CFrame.new(0, 20, 2.3), gr, M.Granite) -- head
	box(f, V(5, 4, 2.6), sp * CFrame.new(0, 19.6, 3.3), C(100, 85, 80), M.Granite) -- head-cloth
	box(f, V(1, 2, 0.8), sp * CFrame.new(0, 17.4, 0.4), gr, M.Granite) -- beard
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(2, 4.5, 2.2), sp * CFrame.new(sx * 2.2, 5.2, -2.6), gr, M.Granite) -- shins
		box(f, V(1.6, 1.4, 5.5), sp * CFrame.new(sx * 2.4, 10.7, -0.6), gr, M.Granite) -- forearms on the knees
	end
	-- glass cases: a gold mask, canopic jars, a papyrus, jewellery, a golden chariot
	local function case(x, zz, fill)
		local cp = mc * CFrame.new(x, 0, zz)
		box(f, V(5, 3, 5), cp * CFrame.new(0, 1.5, 0), C(40, 40, 44), M.SmoothPlastic)
		box(f, V(5, 4, 5), cp * CFrame.new(0, 5, 0), C(210, 230, 240), M.Glass, { Transparency = 0.75 })
		fill(cp * CFrame.new(0, 3, 0))
	end
	case(-20, -30, function(cp) -- golden funerary mask
		box(f, V(1.6, 2, 1.4), cp * CFrame.new(0, 1.2, 0), C(220, 180, 60), M.Metal)
		for k = 0, 3 do
			box(f, V(2.6, 0.2, 1.5), cp * CFrame.new(0, 0.4 + k * 0.45, 0.3), (k % 2 == 0) and C(220, 180, 60) or C(30, 50, 140), M.Metal)
		end
	end)
	case(20, -30, function(cp) -- canopic jars
		for k = 0, 3 do
			local p = (cp * CFrame.new(-1.5 + k, 0.6, 0)).Position
			vcyl(f, 1.2, 0.8, p, C(225, 215, 190), M.Marble)
			ball(f, 0.7, p + V(0, 0.9, 0), C(200, 180, 140), M.Marble)
		end
	end)
	case(-20, 4, function(cp) -- papyrus scroll with pictures
		box(f, V(3.6, 0.1, 1.8), cp * CFrame.new(0, 0.1, 0), C(225, 205, 160), M.Fabric)
		for k = 0, 3 do
			box(f, V(0.4, 0.12, 0.8), cp * CFrame.new(-1.2 + k * 0.8, 0.14, 0), C(60, 50, 40), M.Fabric)
		end
	end)
	case(20, 4, function(cp) -- jewellery
		for k = 0, 5 do
			ball(f, 0.35, (cp * CFrame.new(math.cos(k) * 0.9, 0.3, math.sin(k) * 0.9)).Position, (k % 2 == 0) and C(212, 175, 55) or C(40, 120, 200), M.Metal)
		end
	end)
	-- a long papyrus boat model
	local bp = mc * CFrame.new(-30, 0, -10)
	box(f, V(3, 1.4, 16), bp * CFrame.new(0, 2.2, 0), C(190, 170, 100), M.Grass)
	for _, s in ipairs({ -1, 1 }) do
		box(f, V(2.4, 1.2, 3), bp * CFrame.new(0, 3, s * 9) * CFrame.Angles(s * math.rad(30), 0, 0), C(190, 170, 100), M.Grass)
	end
	box(f, V(4, 1.5, 4), bp * CFrame.new(0, 0.75, 0), C(40, 40, 44), M.SmoothPlastic)
	-- THE ROYAL MUMMIES HALL: a dark room at the back, with its own low ceiling and soft blue lights
	local rm = mc * CFrame.new(0, 0, 40)
	box(f, V(87, 1, 39), rm * CFrame.new(0, 14.5, 0.5), C(15, 15, 22), M.SmoothPlastic)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(37, 14, 1.2), rm * CFrame.new(sx * 25, 7, -19), C(20, 20, 26), M.SmoothPlastic)
	end
	box(f, V(13, 4, 1.2), rm * CFrame.new(0, 12, -19), C(20, 20, 26), M.SmoothPlastic)
	sign(f, "👑 ROYAL MUMMIES HALL · please be quiet 🤫", rm * CFrame.new(0, 12, -19.7), V(12, 1.6, 0.2), C(20, 20, 26), C(230, 210, 150))
	box(f, V(86, 0.2, 36), rm * CFrame.new(0, 0.42, 0), C(30, 28, 34), M.Fabric, nc)
	local cases = 0
	for _, x in ipairs({ -30, -18, -6, 6, 18, 30 }) do
		for _, zz in ipairs({ -6, 8 }) do
			cases += 1
			local cp = rm * CFrame.new(x, 0, zz)
			box(f, V(4, 2.6, 8), cp * CFrame.new(0, 1.3, 0), C(25, 25, 30), M.SmoothPlastic)
			box(f, V(4, 2, 8), cp * CFrame.new(0, 3.6, 0), C(170, 200, 220), M.Glass, { Transparency = 0.7 })
			-- the wrapped mummy lying inside
			box(f, V(1.6, 0.9, 5.6), cp * CFrame.new(0, 3.05, 0.2), C(200, 180, 140), M.Fabric)
			ball(f, 1.2, (cp * CFrame.new(0, 3.2, -2.9)).Position, C(185, 160, 120), M.Fabric)
			for k = -2, 2 do
				box(f, V(1.65, 0.12, 0.3), cp * CFrame.new(0, 3.3, k * 1.1), C(160, 130, 90), M.Fabric, nc)
			end
			sign(f, "ROYAL MUMMY · a king or queen\nof ancient Egypt", cp * CFrame.new(0, 2.2, -4.05), V(3.6, 0.9, 0.1), C(20, 20, 26), C(220, 200, 140))
		end
	end
	for _, x in ipairs({ -20, 20 }) do
		local lp = box(f, V(6, 0.2, 2), rm * CFrame.new(x, 14, 0), C(120, 160, 230), M.Neon, nc)
		local l = Instance.new("PointLight")
		l.Range, l.Brightness, l.Color = 26, 0.6, C(150, 180, 255)
		l.Parent = lp
	end
	-- the lake and garden in front (with fountains), palms and the Egyptian flag
	box(f, V(60, 0.3, 46), CFrame.new(o + V(575, LIFT + 0.4, -368)), C(50, 110, 120), M.Glass, { Transparency = 0.15, Reflectance = 0.25, CanCollide = false })
	box(f, V(62, 0.6, 48), CFrame.new(o + V(575, LIFT + 0.1, -368)), C(200, 190, 170), M.Limestone)
	for x = 552, 598, 12 do
		vcyl(f, 7, 0.8, o + V(x, 3.8, -368), C(220, 240, 255), M.ForceField, nc)
	end
	box(f, V(110, 0.3, 14), CFrame.new(o + V(575, LIFT + 0.15, -330)), C(215, 205, 185), M.Pavement, nc)
	for x = 540, 620, 20 do
		palm(f, o + V(x, 0, -314))
	end
	local fp = o + V(612, 0, -346)
	vcyl(f, 22, 0.5, fp + V(0, 11, 0), C(220, 220, 225), M.Metal)
	for k, col in ipairs({ C(200, 20, 30), C(245, 245, 245), C(20, 20, 20) }) do
		box(f, V(0.1, 1.4, 6), CFrame.new(fp + V(0, 21.2 - (k - 1) * 1.4, 3.2)), col, M.Fabric, nc)
	end
	ball(f, 0.7, fp + V(0, 20.2 - 0.6, 3.2), C(212, 175, 55), M.Metal, nc)
	for k = 0, 3 do
		addPerson({ zone = z.id, cf = CFrame.lookAt((mc * CFrame.new(-12 + k * 8, 0, -20)).Position, (mc * CFrame.new(0, 0, -8)).Position), wave = k == 1 })
	end
	addPerson({ zone = z.id, path = { (mc * CFrame.new(-30, 0, -40)).Position, (mc * CFrame.new(30, 0, -40)).Position, (mc * CFrame.new(30, 0, 10)).Position, (mc * CFrame.new(-30, 0, 10)).Position } })
end

-- SALADIN CITADEL on its rocky hill: stone walls and round towers, the gate at the top of a long ramp,
-- and the great ALABASTER MOSQUE (white stone, a big grey dome with smaller half-domes, two very tall thin
-- minarets, a courtyard with arches, a fountain and a clock tower). From the terrace you can see the Nile,
-- the city and the Pyramids far away.
WB.egyCitadel = function(z)
	local o = z.origin
	local f = folder("Saladin Citadel", z.folder)
	local nc = { CanCollide = false }
	local TOP = 31
	local stone, alab, lead, gold = C(196, 170, 125), C(236, 230, 218), C(132, 136, 145), C(212, 175, 55)
	-- the hill
	pcall(function()
		Terrain:FillBlock(CFrame.new(o + V(1020, 14, -190)), V(240, 32, 220), M.Sandstone)
		Terrain:FillWedge(CFrame.new(o + V(880, 14, -190)) * CFrame.Angles(0, math.rad(90), 0), V(220, 32, 40), M.Sandstone)
		Terrain:FillWedge(CFrame.new(o + V(1160, 14, -190)) * CFrame.Angles(0, math.rad(-90), 0), V(220, 32, 40), M.Sandstone)
		Terrain:FillWedge(CFrame.new(o + V(1020, 14, -320)), V(240, 32, 40), M.Sandstone)
		Terrain:FillWedge(CFrame.new(o + V(1020, 14, -60)) * CFrame.Angles(0, math.pi, 0), V(240, 32, 40), M.Sandstone)
	end)
	box(f, V(240, 1, 220), CFrame.new(o + V(1020, TOP - 0.5, -190)), C(210, 192, 158), M.Limestone)
	-- the ramp up to the gate
	wedge(f, V(16, TOP, 100), CFrame.new(o + V(1008, TOP / 2, -30)) * CFrame.Angles(0, math.pi, 0), C(200, 180, 140), M.Cobblestone)
	for _, sx in ipairs({ -1, 1 }) do
		for k = 0, 9 do
			local zz = 15 - k * 10
			local y = TOP * (20 - zz) / 100
			box(f, V(1, 2.4, 1), CFrame.new(o + V(1008 + sx * 7.6, y + 1.2, zz)), stone, M.Sandstone)
		end
	end
	local rl = box(f, V(1, 1, 1), CFrame.new(o + V(1008, 3, 22)), stone, M.Sandstone, { Transparency = 1, CanCollide = false })
	label(rl, "🏰 SALADIN CITADEL · walk up the ramp!", 4, C(255, 225, 150), 14, 2.4)
	-- walls with battlements and round towers
	local function wall(x1, z1, x2, z2, h)
		local len = math.max(math.abs(x2 - x1), math.abs(z2 - z1))
		local alongX = math.abs(x2 - x1) > math.abs(z2 - z1)
		local mid = o + V((x1 + x2) / 2, TOP + h / 2, (z1 + z2) / 2)
		box(f, alongX and V(len, h, 4) or V(4, h, len), CFrame.new(mid), stone, M.Sandstone)
		for t = 2, len - 2, 4 do
			local p = alongX and o + V(math.min(x1, x2) + t, TOP + h + 1, z1) or o + V(x1, TOP + h + 1, math.min(z1, z2) + t)
			box(f, V(2, 2, 2), CFrame.new(p), stone, M.Sandstone)
		end
	end
	local function tower(x, zz, h)
		vcyl(f, h, 13, o + V(x, TOP + h / 2, zz), stone:Lerp(C(150, 120, 80), 0.15), M.Sandstone)
		for k = 0, 9 do
			local a = k * math.pi / 5
			box(f, V(2, 2, 2), CFrame.new(o + V(x + math.sin(a) * 5.6, TOP + h + 1, zz + math.cos(a) * 5.6)), stone, M.Sandstone)
		end
	end
	wall(900, -80, 996, -80, 12)
	wall(1020, -80, 1140, -80, 12)
	wall(900, -300, 1140, -300, 12)
	wall(1140, -300, 1140, -80, 12)
	for _, t in ipairs({ { 900, -80 }, { 1140, -80 }, { 1140, -300 }, { 900, -300 }, { 990, -80 }, { 1026, -80 } }) do
		tower(t[1], t[2], 20)
	end
	box(f, V(26, 6, 6), CFrame.new(o + V(1008, TOP + 12, -80)), stone, M.Sandstone)
	sign(f, "SALADIN CITADEL", CFrame.lookAt(o + V(1008, TOP + 12, -76.8), o + V(1008, TOP + 12, 0)), V(18, 2.2, 0.3), C(60, 45, 30), C(255, 220, 140))
	-- the west side is a viewing terrace with a low stone balustrade
	box(f, V(1.2, 3, 220), CFrame.new(o + V(901, TOP + 1.5, -190)), alab, M.Limestone)
	for zz = -296, -84, 6 do
		box(f, V(1.6, 3.6, 1.6), CFrame.new(o + V(901, TOP + 1.8, zz)), stone, M.Sandstone)
	end
	for _, zz in ipairs({ -150, -230 }) do
		local bp = o + V(904, TOP, zz)
		vcyl(f, 3.4, 0.5, bp + V(0, 1.7, 0), C(60, 60, 64), M.Metal)
		box(f, V(1.2, 0.9, 2), CFrame.lookAt(bp + V(0, 3.7, 0), bp + V(-10, 4.3, 0)), C(40, 60, 90), M.Metal)
	end
	sign(f, "🔭 Look west: the Nile, Gezira Island, Cairo — and the Pyramids of Giza far away!", CFrame.lookAt(o + V(903, TOP + 5, -190), o + V(950, TOP + 5, -190)), V(22, 2.4, 0.3), C(60, 45, 30), C(255, 220, 140))
	for _, zz in ipairs({ -120, -260 }) do
		-- old cannons
		local cp = o + V(912, TOP, zz)
		local barrel = vcyl(f, 6, 1.2, cp + V(0, 2.2, 0), C(40, 42, 40), M.Metal)
		barrel.CFrame = CFrame.lookAt(cp + V(0, 2.4, 0), cp + V(-10, 3.4, 0)) * CFrame.Angles(0, math.rad(90), 0)
		for _, sz in ipairs({ -1, 1 }) do
			local w = vcyl(f, 0.5, 2.8, cp + V(1, 1.4, sz * 1.1), C(90, 60, 35), M.Wood)
			w.CFrame = CFrame.new(cp + V(1, 1.4, sz * 1.1)) * CFrame.Angles(0, math.rad(90), 0)
		end
	end
	for _, q in ipairs({ { 930, -100 }, { 930, -280 }, { 960, -110 }, { 960, -270 } }) do
		palm(f, o + V(q[1], TOP, q[2]))
	end
	for k = 0, 3 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(906, TOP, -170 - k * 12), o + V(800, TOP, -170 - k * 12)), wave = k == 2 })
	end

	-- THE ALABASTER MOSQUE: prayer hall (with the dome) and the courtyard in front of it (west)
	local mcf = CFrame.lookAt(o + V(1070, TOP + 0.3, -200), o + V(900, TOP + 0.3, -200))
	WB.lonHall(f, mcf, 50, 50, 22, alab, M.Marble, 8, 12, { noRoof = true, floor = C(150, 30, 35), floorMat = M.Fabric })
	box(f, V(51, 1, 51), mcf * CFrame.new(0, 22.5, 0), alab, M.Marble)
	-- the big dome on a tall drum with windows
	local dc = (mcf * CFrame.new(0, 0, 0)).Position
	vcyl(f, 16, 30, dc + V(0, 31, 0), alab, M.Marble)
	for k = 0, 11 do
		local a = k * math.pi / 6
		box(f, V(2.2, 6, 0.4), CFrame.new(dc + V(0, 31, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -15), C(50, 60, 70), M.Glass)
	end
	ball(f, 32, dc + V(0, 39, 0), lead, M.Slate)
	vcyl(f, 4, 0.5, dc + V(0, 56.5, 0), gold, M.Metal)
	ball(f, 1, dc + V(0, 58.8, 0), gold, M.Metal)
	box(f, V(0.4, 2.4, 1.6), CFrame.new(dc + V(0, 60.4, 0)), gold, M.Metal) -- crescent
	-- half-domes on the four sides and little domes on the corners (stacked rings)
	local function domeStack(p, d)
		for k = 0, 3 do
			vcyl(f, d * 0.12, d * (1 - k * 0.24), p + V(0, k * d * 0.12 + d * 0.06, 0), lead, M.Slate)
		end
		vcyl(f, d * 0.2, 0.3, p + V(0, d * 0.58, 0), gold, M.Metal)
	end
	for k = 0, 3 do
		local a = k * math.pi / 2
		domeStack(dc + V(math.sin(a) * 17, 23, math.cos(a) * 17), 18)
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			domeStack(dc + V(sx * 21, 23, sz * 21), 8)
		end
	end
	-- the two pencil-thin minarets at the front corners
	for _, sz in ipairs({ -1, 1 }) do
		WB.egyMinaret(f, o + V(1043, TOP, -200 + sz * 27), 76, alab, lead)
	end
	-- inside: the great round chandelier, hanging lamps, the prayer niche and the pulpit
	local cl = dc + V(0, 12, 0)
	for k = 0, 23 do
		local a = k * math.pi / 12
		ball(f, 0.6, cl + V(math.sin(a) * 9, 0, math.cos(a) * 9), C(255, 225, 160), M.Neon, nc)
	end
	for k = 0, 11 do
		local a = k * math.pi / 6
		ball(f, 0.6, cl + V(math.sin(a) * 5, -1, math.cos(a) * 5), C(255, 225, 160), M.Neon, nc)
	end
	local cb = ball(f, 2, cl + V(0, -1.5, 0), C(255, 215, 140), M.Neon, nc)
	local cll = Instance.new("PointLight")
	cll.Range, cll.Brightness, cll.Color = 40, 1, C(255, 220, 160)
	cll.Parent = cb
	for k = 0, 3 do
		local a = k * math.pi / 2 + math.pi / 4
		box(f, V(0.12, 10.5, 0.12), CFrame.new(cl + V(math.sin(a) * 9, 5.3, math.cos(a) * 9)), gold, M.Metal, nc)
	end
	for k = 0, 11 do
		local a = k * math.pi / 6
		local lp = dc + V(math.sin(a) * 19, 9, math.cos(a) * 19)
		ball(f, 0.7, lp, C(120, 200, 160), M.Neon, nc)
		box(f, V(0.08, 13, 0.08), CFrame.new(lp + V(0, 6.8, 0)), gold, M.Metal, nc)
	end
	box(f, V(6, 9, 0.6), mcf * CFrame.new(0, 4.8, 23.3), C(210, 200, 180), M.Marble) -- prayer niche (mihrab)
	box(f, V(4, 7, 0.7), mcf * CFrame.new(0, 4.2, 23.1), C(60, 90, 80), M.Marble)
	box(f, V(6.6, 0.4, 0.8), mcf * CFrame.new(0, 9.4, 23.1), gold, M.Metal)
	wedge(f, V(2.4, 7, 9), mcf * CFrame.new(9, 3.8, 18), C(120, 80, 45), M.Wood) -- pulpit stairs
	box(f, V(2.6, 0.4, 2.6), mcf * CFrame.new(9, 7.5, 21.6), gold, M.Metal)
	sign(f, "🕌 Please be respectful inside the mosque", mcf * CFrame.new(-15, 5, -23.3) * CFrame.Angles(0, math.pi, 0), V(10, 1.2, 0.2), C(40, 60, 50), C(240, 230, 200))
	addPerson({ zone = z.id, cf = CFrame.lookAt((mcf * CFrame.new(-8, 0, 6)).Position, (mcf * CFrame.new(0, 0, 0)).Position) })
	addPerson({ zone = z.id, cf = CFrame.lookAt((mcf * CFrame.new(10, 0, -8)).Position, (mcf * CFrame.new(0, 12, 0)).Position) })
	-- the courtyard with arcades all round, little domes, the fountain and the clock tower
	box(f, V(55, 0.4, 50), CFrame.new(o + V(1017.5, TOP + 0.2, -200)), C(240, 236, 228), M.Marble)
	local function arcade(x1, z1, x2, z2)
		local alongX = math.abs(x2 - x1) > math.abs(z2 - z1)
		local len = alongX and math.abs(x2 - x1) or math.abs(z2 - z1)
		local n = math.floor(len / 5.5)
		for k = 0, n do
			local t = k / n
			local p = o + V(x1 + (x2 - x1) * t, TOP, z1 + (z2 - z1) * t)
			vcyl(f, 8, 1.2, p + V(0, 4, 0), alab, M.Marble)
			if k < n then
				local q = o + V(x1 + (x2 - x1) * (t + 0.5 / n), TOP, z1 + (z2 - z1) * (t + 0.5 / n))
				ball(f, 4.6, q + V(0, 10.4, 0), lead, M.Slate)
			end
		end
		local mid = o + V((x1 + x2) / 2, TOP + 8.5, (z1 + z2) / 2)
		box(f, alongX and V(len + 1, 1, 5) or V(5, 1, len + 1), CFrame.new(mid), alab, M.Marble)
	end
	arcade(992, -223, 1043, -223)
	arcade(992, -177, 1043, -177)
	arcade(992, -223, 992, -177)
	local fk = o + V(1017, TOP, -200)
	vcyl(f, 1.6, 10, fk + V(0, 0.8, 0), alab, M.Marble)
	vcyl(f, 0.3, 8, fk + V(0, 1.7, 0), C(60, 140, 170), M.Glass, { Transparency = 0.2 })
	for k = 0, 7 do
		local a = k * math.pi / 4
		vcyl(f, 7, 0.8, fk + V(math.sin(a) * 6, 4.6, math.cos(a) * 6), alab, M.Marble)
	end
	vcyl(f, 0.6, 15, fk + V(0, 8.3, 0), C(60, 90, 80), M.Wood)
	domeStack(fk + V(0, 8.6, 0), 9)
	local ct = o + V(992, TOP + 9, -200)
	box(f, V(6, 12, 6), CFrame.new(ct + V(0, 6, 0)), alab, M.Marble)
	local face = vcyl(f, 0.3, 4.4, ct + V(3.1, 8, 0), C(250, 250, 245), SMOOTH)
	face.CFrame = CFrame.new(ct + V(3.1, 8, 0))
	box(f, V(0.4, 1.8, 0.2), CFrame.new(ct + V(3.3, 8.7, 0)), C(20, 20, 20), M.Metal, nc)
	box(f, V(0.4, 0.2, 1.4), CFrame.new(ct + V(3.3, 8, 0.6)), C(20, 20, 20), M.Metal, nc)
	for k = 0, 3 do
		vcyl(f, 1.5, 6 - k * 1.5, ct + V(0, 12.7 + k * 1.5, 0), C(60, 110, 90), M.Metal)
	end
	local cl2 = box(f, V(1, 1, 1), CFrame.new(fk + V(0, 4, 0)), alab, M.Marble, { Transparency = 1, CanCollide = false })
	label(cl2, "🕌 THE ALABASTER MOSQUE · Saladin Citadel", 9, C(255, 240, 200), 16, 2.4)
	addPerson({ zone = z.id, path = { o + V(1000, TOP, -190), o + V(1036, TOP, -190), o + V(1036, TOP, -210), o + V(1000, TOP, -210) } })
end

-- old and new Cairo on the east bank: blocks of flats in desert colours, water tanks and satellite dishes on
-- the roofs, and minarets and domes all over the skyline
WB.egySkyline = function(z)
	local o = z.origin
	local f = folder("East Cairo", z.folder)
	local st = STYLES.cairo
	local keep = {
		{ 525, -500, 815, -250 }, { 520, 10, 830, 250 }, { 840, -370, 1210, 45 }, { 520, -25, 1010, 25 },
		{ 470, -1120, 790, -540 }, { 460, -1450, 1450, -1120 },
	}
	local function free(x1, z1, x2, z2)
		for _, r in ipairs(keep) do
			if x2 > r[1] and x1 < r[3] and z2 > r[2] and z1 < r[4] then
				return false
			end
		end
		return true
	end
	local built, n = 0, 0
	for gx = 548, 1380, 62 do
		for gz = -1080, 560, 62 do
			if free(gx - 4, gz - 4, gx + 62, gz + 62) and rng:NextNumber() < 0.55 then
				n += 1
				local w, d = rng:NextNumber(24, 36), rng:NextNumber(24, 36)
				local cx, cz = gx + 31, gz + 31
				local wall = pick(st.walls)
				local floors = rng:NextInteger(st.floors[1], st.floors[2])
				local h = floors * FLOOR
				simpleBlock(f, CFrame.new(o + V(cx, 0, cz)), w, d, h, wall[1], wall[2], st.windowGlass or C(45, 45, 45))
				vcyl(f, 3, 3, o + V(cx + w / 4, h + 1.5, cz - d / 4), C(225, 225, 220), M.Metal)
				local dish = vcyl(f, 0.3, 2.4, o + V(cx - w / 4, h + 1.6, cz + d / 4), C(240, 240, 240), M.Metal)
				dish.CFrame = CFrame.new(dish.Position) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 360)), math.rad(50))
				if n % 9 == 0 then
					WB.egyMinaret(f, o + V(cx + w / 2 + 5, 0, cz), rng:NextInteger(34, 46))
					ball(f, 14, o + V(cx, h + 2, cz), C(170, 160, 140), M.Slate)
				end
				built += 1
			end
		end
	end
	print("[WorldBuilder] East Cairo blocks:", built)
end

local function buildEgypt(z)
	baseZone(z, M.Sand)
	local o, f = z.origin, z.folder
	-- the desert goes on to the horizon
	fillRect(z, -1450, -1450, 1450, -800, M.Sand)
	fillRect(z, -1450, -800, -800, 1450, M.Sand)
	fillRect(z, 800, -800, 1450, 1450, M.Sand)
	fillRect(z, -800, 800, 800, 1450, M.Sand)
	local sand = C(214, 180, 124)
	pyramid(f, o + V(0, 0, -280), 150, sand)
	pyramid(f, o + V(-180, 0, -230), 110, C(206, 170, 116), true)
	pyramid(f, o + V(170, 0, -330), 85, C(218, 184, 132))
	for _, x in ipairs({ 100, 128 }) do
		pyramid(f, o + V(x, 0, -225), 22, C(200, 166, 112)) -- the little queens' pyramids
	end
	sphinx(f, o + V(-30, 0, -60))
	pcall(egyptOasis, z, folder("Oasis", f))
	for zz = -330, 100, 36 do
		palm(f, o + V(272, 0, zz))
	end
	-- camels waiting near the pyramids (hop on and ride!)
	for i = 1, 4 do
		camel(f, CFrame.new(o + V(60 + i * 14, 0, -150 - i * 9)) * CFrame.Angles(0, math.rad(-20 + i * 12), 0), true)
	end
	for i = 1, 5 do
		local mp = o + V(-120 - (i % 3) * 20, 0, 20 - math.floor(i / 3) * 25)
		for _, x in ipairs({ -4, 4 }) do
			for _, zz in ipairs({ -4, 4 }) do
				box(f, V(0.5, 7, 0.5), CFrame.new(mp + V(x, 3.5, zz)), C(110, 80, 50), M.Wood)
			end
		end
		box(f, V(10, 0.5, 10), CFrame.new(mp + V(0, 7.2, 0)), Color3.fromHSV(i / 6, 0.6, 0.85), M.Fabric)
		box(f, V(6, 2.5, 3), CFrame.new(mp + V(0, 1.25, 0)), C(150, 100, 60), M.Wood)
	end
	cityGrid(z, {
		style = "cairo",
		zLines = { -110, 0, 110 },
		pave = { -560, -122, 560, 124 },
		reserved = { R(-50, -92, -10, -14, M.Sand), R(-180, -44, -100, 40), R(262, -900, 900, 124, M.Sand) },
		water = { { 330, -1450, 470, 1450, { "x1", "x2" } } }, -- the Nile
		noSkyline = { R(-900, -900, 900, -122) },
	})
	local function egyptOk(x, zz)
		if x > 100 and x < 560 then
			return false
		end
		if x > 460 and zz > -1250 and zz < 640 then
			return false -- the east bank: old Cairo, the museum and the Citadel
		end
		return not (math.abs(x) < 650 and zz > -480)
	end
	dunefield(z, -1450, -1450, 1450, 1450, 80, M.Sand, egyptOk, 0.9)
	desertScatter(z, -1450, -1450, 1450, 1450, 160, egyptOk)
	-- feluccas (white lateen sails) and a Nile cruiser; none of them pass under Qasr al-Nil bridge (z = 0)
	local fel = { lateen = true, wood = true, hull = C(235, 230, 220), sail = C(250, 250, 245), len = 13, mast = 13 }
	seaTraffic(z, {
		{ "sail", V(345, 0, -1300), V(345, 0, -40), 3, fel },
		{ "sail", V(425, 0, -60), V(425, 0, -1250), 3, fel },
		{ "sail", V(392, 0, -900), V(372, 0, -150), 2.5, fel },
		{ "sail", V(352, 0, 60), V(352, 0, 1300), 3, fel },
		{ "sail", V(452, 0, 420), V(452, 0, 1300), 2.5, fel },
		{ "river", V(400, 0, -1350), V(400, 0, -130), 4 },
	})
	for _, b in ipairs({ "egyNile", "egyPyramidInside", "egyKhan", "egyCafe", "egyMuseum", "egyCitadel", "egySkyline" }) do
		local ok, err = pcall(WB[b], z)
		if not ok then
			warn("[WorldBuilder] Cairo " .. b .. ": " .. tostring(err))
		end
	end
	-- the road from the bridge to the Citadel
	box(f, V(444, 0.4, 20), CFrame.new(o + V(768, LIFT - 0.15, 0)), C(50, 50, 55), M.Asphalt, { CanCollide = false })
	box(f, V(444, 0.42, 0.4), CFrame.new(o + V(768, LIFT - 0.14, 0)), C(235, 235, 235), SMOOTH, { CanCollide = false })
end

-- China, Australia and the Taj Mahal live in one table (this file is near Luau's 200-locals limit)
local Lands = {}

---------------- INDIA ----------------
local function buildIndia(z)
	baseZone(z, M.Ground)
	local o, f = z.origin, z.folder
	for i = 1, 8 do
		local mp = o + V(130 + (i % 4) * 16, 0, -40 - math.floor(i / 4) * 20)
		box(f, V(8, 3, 4), CFrame.new(mp + V(0, 1.5, 0)), C(150, 90, 50), M.Wood)
		wedge(f, V(10, 2, 6), CFrame.new(mp + V(0, 7, 0)), Color3.fromHSV(i / 8, 0.75, 0.95), M.Fabric)
		box(f, V(0.4, 6, 0.4), CFrame.new(mp + V(-4.5, 3, -2.5)), C(90, 60, 30), M.Wood)
		box(f, V(0.4, 6, 0.4), CFrame.new(mp + V(4.5, 3, -2.5)), C(90, 60, 30), M.Wood)
	end
	local cg = o + V(-170, 0, -60)
	box(f, V(6, 0.4, 44), CFrame.new(cg + V(0, LIFT - 0.05, 0)), C(200, 175, 120), M.Ground, { CanCollide = false })
	for _, zz in ipairs({ -20, 20 }) do
		for _, x in ipairs({ -0.6, 0, 0.6 }) do
			box(f, V(0.25, 2.6, 0.25), CFrame.new(cg + V(x, 1.3, zz)), C(240, 220, 180), M.Wood)
		end
	end
	cityGrid(z, {
		style = "agra",
		reserved = { R(-97, -350, 97, -14, M.Grass), R(110, -104, 200, -16), R(-242, -132, -98, 12, M.Grass), R(-1450, -1450, 1450, -343) },
		water = { { -1450, -480, 1450, -352, { "z1", "z2" } } },
	})
	local ok, err = pcall(Lands.tajMahal, z, folder("TajMahal", f))
	if not ok then
		warn("[WorldBuilder] Taj Mahal failed: " .. tostring(err))
	end
	ok, err = pcall(Lands.yamuna, z, folder("Yamuna", f))
	if not ok then
		warn("[WorldBuilder] Yamuna failed: " .. tostring(err))
	end
end

---------------- shared: a stretched sphere (animals, lanterns) ----------------
function Lands.blob(parent, size, cf, color, mat, extra)
	local p = box(parent, size, cf, color, mat or M.Fabric, extra)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	return p
end

---------------- CHINA: Beijing, the Great Wall and the Yellow River ----------------
Lands.RED, Lands.GOLD = C(172, 34, 28), C(226, 172, 40)

-- Chinese roof: two tiled slopes, a ridge with little end horns, and upturned corners
function Lands.cnRoof(f, cf, w, d, rise, color)
	local ang = math.atan2(rise, d / 2)
	local slant = math.sqrt(rise * rise + d * d / 4) + 3
	local darker = color:Lerp(C(0, 0, 0), 0.25)
	for _, sz in ipairs({ -1, 1 }) do
		box(f, V(w + 5, 0.8, slant), cf * CFrame.new(0, rise / 2, sz * d / 4) * CFrame.Angles(sz * ang, 0, 0), color, M.Slate)
	end
	box(f, V(w, rise * 0.5, d * 0.4), cf * CFrame.new(0, rise * 0.25, 0), darker, SMOOTH)
	box(f, V(w + 4, 1.2, 1.4), cf * CFrame.new(0, rise + 0.2, 0), darker, M.Slate)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(0.8, 2.4, 0.8), cf * CFrame.new(sx * (w / 2 + 1.5), rise + 1.4, 0) * CFrame.Angles(0, 0, math.rad(sx * -20)), color, M.Slate)
		for _, sz in ipairs({ -1, 1 }) do
			local base = (cf * CFrame.new(sx * (w / 2 + 2), -0.2, sz * (d / 2 + 1.2))).Position
			local out = cf:VectorToWorldSpace(V(sx, 0.9, sz))
			box(f, V(0.9, 0.6, 3.6), CFrame.lookAt(base, base + out), color, M.Slate)
		end
	end
end

-- palace hall: white marble terrace, red walls and columns, painted beam, one or two golden roofs
function Lands.cnHall(f, cf, w, d, h, roofCol, tiers)
	box(f, V(w + 12, 3, d + 12), cf * CFrame.new(0, 1.5, 0), C(236, 233, 226), M.Marble)
	for k = 1, 3 do
		box(f, V(14, 1, 1.4), cf * CFrame.new(0, 3 - k + 0.5, -d / 2 - 6 - k * 1.4), C(236, 233, 226), M.Marble) -- front steps
	end
	box(f, V(w, h, d), cf * CFrame.new(0, 3 + h / 2, 0), Lands.RED, M.Wood)
	for x = -w / 2 + 2, w / 2 - 2, 6 do
		vcyl(f, h, 1.4, (cf * CFrame.new(x, 3 + h / 2, -d / 2 - 1.2)).Position, C(190, 28, 28), M.Wood)
	end
	box(f, V(w - 1, 2, 0.5), cf * CFrame.new(0, 3 + h - 1.2, -d / 2 - 1.4), C(30, 95, 115), M.Wood) -- painted beam
	box(f, V(w - 1, 0.5, 0.6), cf * CFrame.new(0, 3 + h - 2.4, -d / 2 - 1.45), Lands.GOLD, M.Metal)
	box(f, V(6, h * 0.7, 0.3), cf * CFrame.new(0, 3 + h * 0.35, -d / 2 - 0.2), C(120, 20, 20), M.Wood) -- door
	for _, x in ipairs({ -1.6, 0, 1.6 }) do
		for y = 0.2, 0.6, 0.2 do
			ball(f, 0.4, (cf * CFrame.new(x, 3 + h * y, -d / 2 - 0.45)).Position, Lands.GOLD, M.Metal) -- door studs
		end
	end
	local y = 3 + h
	local rise = math.max(6, d * 0.3)
	Lands.cnRoof(f, cf * CFrame.new(0, y, 0), w + 2, d + 4, rise, roofCol)
	if (tiers or 1) > 1 then
		local bh = d * 0.25 + 4
		box(f, V(w * 0.7, bh, d * 0.7), cf * CFrame.new(0, y + bh / 2, 0), Lands.RED, M.Wood)
		Lands.cnRoof(f, cf * CFrame.new(0, y + bh, 0), w * 0.75, d * 0.75, math.max(5, d * 0.24), roofCol)
	end
end

function Lands.cnPagoda(f, pos, levels, roofCol)
	box(f, V(26, 3, 26), CFrame.new(pos + V(0, 1.5, 0)), C(232, 229, 220), M.Marble)
	local y = 3
	for i = 0, levels - 1 do
		local w = 18 - i * 2
		box(f, V(w, 8, w), CFrame.new(pos + V(0, y + 4, 0)), Lands.RED, M.Wood)
		box(f, V(w + 0.2, 1, w + 0.2), CFrame.new(pos + V(0, y + 7, 0)), C(30, 95, 115), M.Wood)
		Lands.cnRoof(f, CFrame.new(pos + V(0, y + 8, 0)), w + 2, w + 2, 3, roofCol)
		y += 11
	end
	vcyl(f, 8, 0.8, pos + V(0, y + 2, 0), Lands.GOLD, M.Metal)
	for k = 0, 2 do
		ball(f, 1.6 - k * 0.3, pos + V(0, y + 1 + k * 2, 0), Lands.GOLD, M.Metal)
	end
end

function Lands.cnLantern(f, pos)
	Lands.blob(f, V(2, 2.4, 2), CFrame.new(pos), C(220, 30, 30), M.Neon, { CanCollide = false, Transparency = 0.1 })
	box(f, V(1.2, 0.3, 1.2), CFrame.new(pos + V(0, 1.3, 0)), Lands.GOLD, M.Metal, { CanCollide = false })
	box(f, V(0.15, 1, 0.15), CFrame.new(pos + V(0, -1.6, 0)), Lands.GOLD, M.Fabric, { CanCollide = false }) -- tassel
end

-- 🐼 giant panda: black legs, shoulders, ears and eye patches
function Lands.panda(f, cf)
	local w, k = C(245, 245, 240), C(25, 25, 28)
	local m = Instance.new("Model")
	m.Name = "Panda"
	Lands.blob(m, V(3.6, 3.4, 4.2), cf * CFrame.new(0, 2.2, 0), w)
	Lands.blob(m, V(3.7, 1.6, 1.8), cf * CFrame.new(0, 2.6, -0.6), k)
	Lands.blob(m, V(2.6, 2.4, 2.4), cf * CFrame.new(0, 4.2, -1.8), w)
	for _, sx in ipairs({ -1, 1 }) do
		Lands.blob(m, V(0.9, 0.9, 0.5), cf * CFrame.new(sx * 1, 5.3, -1.6), k)
		Lands.blob(m, V(0.7, 0.9, 0.3), cf * CFrame.new(sx * 0.55, 4.4, -2.95) * CFrame.Angles(0, 0, math.rad(sx * -25)), k)
		Lands.blob(m, V(1.2, 1.6, 1.2), cf * CFrame.new(sx * 1.2, 0.8, -1.4), k)
		Lands.blob(m, V(1.3, 1.4, 1.4), cf * CFrame.new(sx * 1.2, 0.7, 1.4), k)
	end
	Lands.blob(m, V(0.6, 0.45, 0.4), cf * CFrame.new(0, 3.9, -3.0), k)
	m.Parent = f
	return m
end

function Lands.bamboo(f, pos, h)
	for y = 0, h - 3, 3 do
		vcyl(f, 2.8, 0.5, pos + V(0, y + 1.5, 0), C(110, 165, 60), M.Wood)
		vcyl(f, 0.25, 0.6, pos + V(0, y + 3, 0), C(80, 130, 45), M.Wood)
	end
	for _ = 1, 3 do
		local a = rng:NextNumber(0, math.pi * 2)
		Lands.blob(f, V(0.3, 0.6, 2.6), CFrame.new(pos + V(0, h - rng:NextNumber(0, 4), 0)) * CFrame.Angles(0, a, math.rad(30)) * CFrame.new(0, 0, -1.2), C(95, 160, 60), M.LeafyGrass, { CanCollide = false })
	end
end

-- 🧱 THE GREAT WALL: a walkable wall winding over green mountain ridges, with watchtowers
function Lands.greatWall(z, f)
	local o = z.origin
	local brick, top, dark = C(158, 148, 126), C(134, 126, 110), C(110, 102, 88)
	local WALL_H, W = 8, 9
	-- {x, z, height of the ground under the wall}; both arms start at the gate in the valley
	local west = { { 0, -640, 0 }, { -60, -662, 14 }, { -120, -700, 38 }, { -180, -722, 64 }, { -240, -706, 88 }, { -300, -742, 104 }, { -370, -780, 96 }, { -440, -762, 78 }, { -510, -800, 92 }, { -580, -842, 120 }, { -650, -826, 136 }, { -720, -866, 124 } }
	local east = { { 0, -640, 0 }, { 60, -660, 12 }, { 120, -690, 34 }, { 180, -728, 58 }, { 250, -720, 82 }, { 320, -758, 102 }, { 390, -800, 94 }, { 455, -782, 82 }, { 520, -818, 104 } }

	-- the mountains: terrain ridges under the wall
	local function hill(p, h)
		if h < 4 then
			return
		end
		local lx = p.X - o.X
		local maxR = lx > 0 and math.max(12, 600 - lx) or 1e9 -- keep the mountains out of the Yellow River
		for y0 = -6, h - 8, 8 do
			local r = math.min(10 + (h - y0 - 4) * 1.1, maxR)
			Terrain:FillCylinder(CFrame.new(p + V(0, y0 + 4, 0)), 8, r, (y0 > h * 0.5) and M.Grass or M.LeafyGrass)
		end
		if rng:NextNumber() < 0.5 then
			local a = rng:NextNumber(0, math.pi * 2)
			Terrain:FillBall(p + V(math.cos(a) * 34, h * 0.6, math.sin(a) * 34), 5 + h * 0.06, M.Rock)
		end
	end
	local samples = {}
	for _, arm in ipairs({ west, east }) do
		for i = 1, #arm - 1 do
			local a, b = arm[i], arm[i + 1]
			local len = V(b[1] - a[1], 0, b[2] - a[2]).Magnitude
			local n = math.max(1, math.ceil(len / 28))
			for k = 0, n - 1 do
				local t = k / n
				local s = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
				table.insert(samples, s)
			end
		end
		table.insert(samples, arm[#arm])
	end
	for i, s in ipairs(samples) do
		hill(o + V(s[1], 0, s[2]), s[3])
		if i % 6 == 0 then
			task.wait()
		end
	end
	-- the wall ends at the ridge tops: a last hill a little further on, so it doesn't stop in mid-air
	hill(o + V(-780, 0, -880), 110)
	hill(o + V(575, 0, -836), 90)

	local tops = {}
	local function at(p)
		return o + V(p[1], p[3] + WALL_H, p[2])
	end
	local function tower(p, big)
		local T = at(p)
		local s = big and 20 or 16
		box(f, V(s, 18, s), CFrame.new(T + V(0, -9, 0)), brick, M.Brick)
		box(f, V(s, 0.8, s), CFrame.new(T + V(0, -0.4, 0)), top, M.Cobblestone)
		for _, cx in ipairs({ -1, 1 }) do
			for _, cz in ipairs({ -1, 1 }) do
				box(f, V(3.4, 9, 3.4), CFrame.new(T + V(cx * (s / 2 - 1.7), 4.5, cz * (s / 2 - 1.7))), brick, M.Brick)
			end
		end
		for _, k in ipairs({ { V(s, 2, 1.2), V(0, 8, s / 2 - 0.6) }, { V(s, 2, 1.2), V(0, 8, -s / 2 + 0.6) }, { V(1.2, 2, s), V(s / 2 - 0.6, 8, 0) }, { V(1.2, 2, s), V(-s / 2 + 0.6, 8, 0) } }) do
			box(f, k[1], CFrame.new(T + k[2]), brick, M.Brick)
		end
		box(f, V(s + 1, 1, s + 1), CFrame.new(T + V(0, 9.5, 0)), dark, M.Brick)
		for i = -2, 2 do
			for _, sd in ipairs({ -1, 1 }) do
				box(f, V(1.6, 1.6, 0.9), CFrame.new(T + V(i * s / 5, 10.8, sd * s / 2)), brick, M.Brick)
				box(f, V(0.9, 1.6, 1.6), CFrame.new(T + V(sd * s / 2, 10.8, i * s / 5)), brick, M.Brick)
			end
		end
		if big then
			Lands.cnRoof(f, CFrame.new(T + V(0, 10, 0)), s - 4, s - 4, 5, C(70, 75, 80))
		end
		table.insert(tops, T)
		return s / 2
	end
	local function joint(p)
		local T = at(p)
		box(f, V(W + 0.6, 18, W + 0.6), CFrame.new(T + V(0, -9, 0)), brick, M.Brick)
		box(f, V(W + 0.6, 0.8, W + 0.6), CFrame.new(T + V(0, -0.4, 0)), top, M.Cobblestone)
		return 0
	end
	local function seg(a, b, trimA, trimB)
		local A, B = at(a), at(b)
		local mid, len = (A + B) / 2, (B - A).Magnitude
		local cf = CFrame.lookAt(mid, B)
		box(f, V(W, 0.8, len + 1), cf * CFrame.new(0, -0.4, 0), top, M.Cobblestone)
		box(f, V(W - 0.4, 16, len), cf * CFrame.new(0, -8.8, 0), brick, M.Brick)
		local pl = len - trimA - trimB
		if pl > 1 then
			local cz = (trimB - trimA) / 2
			for _, sx in ipairs({ -1, 1 }) do
				box(f, V(0.9, 2.2, pl), cf * CFrame.new(sx * (W / 2 - 0.45), 1.1, cz), brick, M.Brick)
			end
			-- battlements along one side
			local n = math.floor(pl / 3.4)
			for k = 0, n - 1 do
				local t = (k + 0.5) / n - 0.5
				box(f, V(0.9, 1.4, 1.6), cf * CFrame.new(-(W / 2 - 0.45), 2.9, cz + t * pl), brick, M.Brick)
			end
		end
	end
	local gateHalf = tower(west[1], true)
	for _, arm in ipairs({ west, east }) do
		local trims = { gateHalf }
		for i = 2, #arm do
			trims[i] = (i % 2 == 1 or i == #arm) and tower(arm[i], false) or joint(arm[i])
		end
		for i = 1, #arm - 1 do
			seg(arm[i], arm[i + 1], trims[i], trims[i + 1])
		end
		task.wait()
	end

	-- stairs up to the gate tower from the city side
	for k = 1, 16 do
		local h = WALL_H - (k - 1) * 0.5
		box(f, V(7, h, 1.2), CFrame.new(o + V(0, h / 2, -630 + 0.6 + (k - 1) * 1.2)), top, M.Cobblestone)
	end
	box(f, V(10, 0.3, 50), CFrame.new(o + V(0, LIFT + 0.05, -585)), C(170, 160, 140), M.Cobblestone, { CanCollide = false }) -- path from the city
	local sg = box(f, V(16, 4, 1), CFrame.new(o + V(14, 6, -606)) * CFrame.Angles(0, math.pi, 0), C(150, 25, 25), M.Wood)
	box(f, V(0.8, 6, 0.8), CFrame.new(o + V(8, 3, -606)), C(90, 60, 40), M.Wood)
	box(f, V(0.8, 6, 0.8), CFrame.new(o + V(20, 3, -606)), C(90, 60, 40), M.Wood)
	label(sg, "🧱 THE GREAT WALL\nClimb the stairs and walk along the top!", 4, C(255, 220, 120), 18, 3.5)

	-- trees on the mountain slopes
	local placed = 0
	for _ = 1, 400 do
		if placed >= 70 then
			break
		end
		local s = samples[rng:NextInteger(1, #samples)]
		if s[3] > 10 then
			local off = rng:NextNumber(22, 95) * (rng:NextNumber() < 0.5 and -1 or 1)
			local p = o + V(s[1] + rng:NextNumber(-12, 12), 0, s[2] + off)
			local y, mat = groundY(p)
			if mat and mat ~= M.Water and mat ~= M.Rock and y > o.Y + 3 then
				tree(f, V(p.X, y - 0.5, p.Z), pick({ C(55, 100, 50), C(70, 115, 55), C(90, 125, 60) }), rng:NextNumber(9, 14))
				placed += 1
			end
		end
	end
	-- far mountains on the horizon
	for _, m in ipairs({ { -1050, -1250, 420, 300 }, { -500, -1350, 520, 360 }, { 150, -1300, 460, 320 }, { 750, -1250, 420, 280 }, { 1200, -1100, 380, 240 }, { -1300, -900, 360, 220 } }) do
		cone(f, o + V(m[1], -2, m[2]), m[3], m[4], 12, C(88, 108, 92), C(120, 132, 112))
	end
	-- tourists strolling on the flat part by the gate
	addPerson({ zone = z.id, path = { at(west[1]) + V(0, 0, 0), at(west[2]) }, minY = o.Y + 3 })
	addPerson({ zone = z.id, path = { at(east[1]), at(east[2]) }, minY = o.Y + 3 })
	WB.greatWall = { top = CFrame.lookAt(tops[2] + V(0, 3, 0), tops[1] + V(0, 3, 0)), gate = o + V(0, 0, -604) }
end

-- 🌊 the Yellow River: a stone promenade with willows, a stone arch bridge and boats
function Lands.yellowRiver(z, f)
	local o = z.origin
	local stone = C(196, 188, 170)
	box(f, V(14, 0.4, 700), CFrame.new(o + V(586, LIFT + 0.05, -250)), stone, M.Cobblestone, { CanCollide = false })
	for zz = -590, 90, 10 do
		box(f, V(0.6, 2.4, 0.6), CFrame.new(o + V(593.5, 1.2, zz)), stone, M.Limestone)
		box(f, V(0.4, 0.4, 10), CFrame.new(o + V(593.5, 2.4, zz + 5)), stone, M.Limestone)
	end
	local li = 0
	for zz = -580, 80, 34 do
		tree(f, o + V(576, 0, zz), C(130, 172, 80), 12)
		li += 1
		if li % 2 == 0 then
			vcyl(f, 7, 0.4, o + V(580, 3.5, zz + 17), C(60, 40, 30), M.Wood)
			Lands.cnLantern(f, o + V(580, 7.6, zz + 17))
		end
	end
	-- stone arch bridge over the river (walkable)
	local N = 14
	local pts = {}
	for i = 0, N do
		local t = i / N
		pts[i] = o + V(578 + t * 184, 1 + math.sin(t * math.pi) * 13, -200)
	end
	for i = 0, N - 1 do
		local A, B = pts[i], pts[i + 1]
		local cf = CFrame.lookAt((A + B) / 2, B)
		local len = (B - A).Magnitude + 0.3
		box(f, V(len, 1, 11), cf * CFrame.Angles(0, math.rad(90), 0), stone, M.Cobblestone)
		box(f, V(len, 4, 9), cf * CFrame.Angles(0, math.rad(90), 0) * CFrame.new(0, -2.5, 0), C(170, 162, 145), M.Limestone)
		for _, sz in ipairs({ -1, 1 }) do
			box(f, V(len, 1.8, 0.6), cf * CFrame.Angles(0, math.rad(90), 0) * CFrame.new(0, 1.4, sz * 5.2), stone, M.Limestone)
		end
		if i % 2 == 0 then
			for _, sz in ipairs({ -1, 1 }) do
				ball(f, 1.1, A + V(0, 2.8, sz * 5.2), stone, M.Limestone) -- little stone lions' balls on the posts
			end
		end
	end
	for _, t in ipairs({ 0.3, 0.5, 0.7 }) do
		local p = o + V(578 + t * 184, 0, -200)
		box(f, V(6, 40, 10), CFrame.new(p + V(0, -20 + math.sin(t * math.pi) * 13 - 3, 0)), C(150, 142, 126), M.Limestone)
	end
	sign(f, "黄河  THE YELLOW RIVER", CFrame.new(o + V(586, 7, -150)) * CFrame.Angles(0, math.rad(-90), 0), V(30, 4, 1), C(150, 25, 25), C(255, 215, 90))
	seaTraffic(z, {
		{ "sail", V(640, 0, -1300), V(640, 0, 1300), 4, { sail = C(180, 60, 35), lateen = true, len = 14, mast = 12 } },
		{ "sail", V(700, 0, 1200), V(700, 0, -1200), 3, { sail = C(200, 150, 70), lateen = true, len = 12, mast = 10 } },
		{ "river", V(670, 0, 1300), V(670, 0, -1300), 3 },
	})
end

function Lands.buildChina(z)
	baseZone(z, M.Grass)
	local o, f = z.origin, z.folder
	-- Imperial Palace: red walls, golden roofs, a big courtyard
	local pf = folder("ImperialPalace", f)
	local P1, P2 = V(-94, 0, -314), V(94, 0, -28)
	local cx, cz = (P1.X + P2.X) / 2, (P1.Z + P2.Z) / 2
	local pw, pd = P2.X - P1.X, P2.Z - P1.Z
	box(pf, V(pw, 0.4, pd), CFrame.new(o + V(cx, LIFT, cz)), C(205, 195, 178), M.Cobblestone, { CanCollide = false })
	for _, wd in ipairs({
		{ V(pw, 14, 3), V(cx, 7, P1.Z) }, { V(3, 14, pd), V(P1.X, 7, cz) }, { V(3, 14, pd), V(P2.X, 7, cz) },
		{ V(pw / 2 - 10, 14, 3), V(P1.X + (pw / 2 - 10) / 2, 7, P2.Z) }, { V(pw / 2 - 10, 14, 3), V(P2.X - (pw / 2 - 10) / 2, 7, P2.Z) },
	}) do
		local w = box(pf, wd[1], CFrame.new(o + wd[2]), Lands.RED, M.Plaster)
		box(pf, wd[1] + V(1.5, -13.2, 1.5), CFrame.new(o + wd[2] + V(0, 7.4, 0)), Lands.GOLD, M.Slate)
		w.Name = "PalaceWall"
	end
	-- the south gate with its own roof
	box(pf, V(24, 20, 6), CFrame.new(o + V(cx - 16, 10, P2.Z)), Lands.RED, M.Plaster)
	box(pf, V(24, 20, 6), CFrame.new(o + V(cx + 16, 10, P2.Z)), Lands.RED, M.Plaster)
	box(pf, V(56, 6, 6), CFrame.new(o + V(cx, 17, P2.Z)), Lands.RED, M.Plaster)
	Lands.cnRoof(pf, CFrame.new(o + V(cx, 20, P2.Z)), 54, 10, 6, Lands.GOLD)
	Lands.cnHall(pf, CFrame.new(o + V(cx, 0, -110)), 44, 20, 12, Lands.GOLD, 1)
	Lands.cnHall(pf, CFrame.new(o + V(cx, 0, -210)), 70, 32, 16, Lands.GOLD, 2)
	Lands.cnHall(pf, CFrame.new(o + V(cx, 0, -282)), 40, 18, 11, Lands.GOLD, 1)
	-- bronze lions and incense burners in the courtyard
	for _, sx in ipairs({ -1, 1 }) do
		local lp = o + V(cx + sx * 14, 0, -60)
		box(pf, V(4, 3, 5), CFrame.new(lp + V(0, 1.5, 0)), C(120, 110, 100), M.Marble)
		Lands.blob(pf, V(3, 3.6, 4), CFrame.new(lp + V(0, 4.6, 0)), C(110, 85, 45), M.Metal)
		Lands.blob(pf, V(2.6, 2.6, 2.4), CFrame.new(lp + V(0, 7, -1.2)), C(110, 85, 45), M.Metal)
		vcyl(pf, 4, 3, o + V(cx + sx * 10, 2, -150), C(100, 80, 50), M.Metal)
		cone(pf, o + V(cx + sx * 10, 4, -150), 4, 3, 3, C(100, 80, 50))
	end
	for _, sx in ipairs({ -1, 1 }) do
		for zz = -290, -60, 46 do
			tree(pf, o + V(cx + sx * 74, 0, zz), C(60, 110, 60), 12)
		end
	end
	-- a pagoda in the park
	local pg = folder("Pagoda", f)
	Lands.cnPagoda(pg, o + V(165, 0, -165), 5, C(50, 110, 95))
	for _, a in ipairs({ 0, 90, 180, 270 }) do
		local r = math.rad(a)
		tree(pg, o + V(165 + math.cos(r) * 30, 0, -165 + math.sin(r) * 30), C(240, 170, 190), 10)
	end
	-- 🐼 Panda Garden: pandas munching in a bamboo grove
	local pz = folder("PandaGarden", f)
	local pc = o + V(165, 0, -55)
	box(pz, V(80, 0.4, 80), CFrame.new(pc + V(0, LIFT, 0)), C(100, 150, 70), M.Grass, { CanCollide = false })
	for i = 0, 35 do
		local a = i / 36 * math.pi * 2
		box(pz, V(0.5, 3, 7.2), CFrame.new(pc + V(math.cos(a) * 38, 1.5, math.sin(a) * 38)) * CFrame.Angles(0, -a, 0), C(120, 90, 60), M.Wood)
	end
	for _ = 1, 22 do
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(18, 34)
		Lands.bamboo(pz, pc + V(math.cos(a) * r, 0, math.sin(a) * r), rng:NextInteger(12, 20))
	end
	Lands.panda(pz, CFrame.new(pc + V(-6, 0, 4)) * CFrame.Angles(0, math.rad(30), 0))
	Lands.panda(pz, CFrame.new(pc + V(8, 0, -6)) * CFrame.Angles(0, math.rad(-120), 0))
	local baby = Lands.panda(pz, CFrame.new(pc + V(2, 0, 10)) * CFrame.Angles(0, math.rad(200), 0))
	baby:ScaleTo(0.55)
	local ps = box(pz, V(10, 3, 1), CFrame.new(pc + V(0, 4, 40)), C(30, 90, 50), M.Wood)
	label(ps, "🐼 PANDA GARDEN\nGiant pandas eat bamboo for up to 14 hours a day!", 3, C(220, 255, 200), 18, 3.5)
	-- 🏮 lantern market
	local mk = folder("LanternMarket", f)
	local mc = o + V(-165, 0, -55)
	for i = 0, 7 do
		local sp = mc + V(-30 + (i % 4) * 20, 0, i < 4 and -18 or 18)
		box(mk, V(10, 3, 5), CFrame.new(sp + V(0, 1.5, 0)), C(130, 70, 40), M.Wood)
		Lands.cnRoof(mk, CFrame.new(sp + V(0, 6, 0)), 9, 6, 2, i % 2 == 0 and Lands.RED or C(40, 100, 80))
		for _, x in ipairs({ -4.5, 4.5 }) do
			box(mk, V(0.4, 6, 0.4), CFrame.new(sp + V(x, 3, -2.8)), C(90, 50, 30), M.Wood)
		end
	end
	for x = -34, 34, 8.5 do
		Lands.cnLantern(mk, mc + V(x, 11, 0))
	end
	box(mk, V(72, 0.2, 0.2), CFrame.new(mc + V(0, 12.4, 0)), C(60, 40, 30), M.Fabric, { CanCollide = false })
	for _, x in ipairs({ -36, 36 }) do
		vcyl(mk, 13, 0.8, mc + V(x, 6.5, 0), Lands.RED, M.Wood)
	end

	cityGrid(z, {
		style = "beijing",
		reserved = { R(-96, -316, 96, -26), R(124, -206, 206, -124), R(124, -96, 206, -14), R(-206, -96, -124, -14) },
		water = { { 610, -1450, 730, 1450, { "x1", "x2" } } },
	})
	-- after the city's ground is laid: the mountains, the wall, and the river bank
	local ok1, e1 = pcall(Lands.greatWall, z, folder("GreatWall", f))
	local ok2, e2 = pcall(Lands.yellowRiver, z, folder("YellowRiver", f))
	if not (ok1 and ok2) then
		warn("[WorldBuilder] China scenery: " .. tostring(e1) .. " / " .. tostring(e2))
	end
end

---------------- AUSTRALIA: Sydney harbour, the Opera House, the bridge and Wildlife Island ----------------
-- 🦘 kangaroo standing on its big back feet, leaning on its tail
function Lands.kangaroo(f, cf, s)
	s = s or 1
	local fur, belly = C(176, 112, 70), C(214, 170, 130)
	local m = Instance.new("Model")
	m.Name = "Kangaroo"
	Lands.blob(m, V(2.6, 3.6, 3.6) * s, cf * CFrame.new(0, 3.2 * s, 0.4 * s) * CFrame.Angles(math.rad(-25), 0, 0), fur)
	Lands.blob(m, V(2, 2.4, 1.4) * s, cf * CFrame.new(0, 3 * s, -0.9 * s), belly)
	Lands.blob(m, V(1.5, 1.6, 2.2) * s, cf * CFrame.new(0, 5.6 * s, -0.6 * s), fur)
	Lands.blob(m, V(0.7, 0.7, 1) * s, cf * CFrame.new(0, 5.4 * s, -1.7 * s), C(60, 40, 30))
	for _, sx in ipairs({ -1, 1 }) do
		Lands.blob(m, V(0.4, 1.4, 0.7) * s, cf * CFrame.new(sx * 0.5 * s, 6.8 * s, -0.3 * s) * CFrame.Angles(0, 0, math.rad(sx * -15)), fur)
		Lands.blob(m, V(0.9, 1, 3) * s, cf * CFrame.new(sx * 0.9 * s, 0.5 * s, -0.2 * s), fur)
		Lands.blob(m, V(1, 2, 1.8) * s, cf * CFrame.new(sx * 1 * s, 1.6 * s, 0.9 * s), fur)
		Lands.blob(m, V(0.4, 1.2, 0.4) * s, cf * CFrame.new(sx * 0.6 * s, 3.4 * s, -1.6 * s), fur)
		ball(m, 0.3 * s, (cf * CFrame.new(sx * 0.4 * s, 5.9 * s, -1.5 * s)).Position, C(20, 20, 20), SMOOTH)
	end
	Lands.blob(m, V(0.9, 0.9, 4.5) * s, cf * CFrame.new(0, 1.2 * s, 3.2 * s) * CFrame.Angles(math.rad(15), 0, 0), fur)
	m.Parent = f
	return m
end

-- 🐨 koala hugging a branch
function Lands.koala(f, cf)
	local g = C(150, 150, 155)
	local m = Instance.new("Model")
	m.Name = "Koala"
	Lands.blob(m, V(2, 2.4, 1.8), cf * CFrame.new(0, 1.2, 0), g)
	Lands.blob(m, V(1.8, 1.6, 1.6), cf * CFrame.new(0, 2.9, -0.2), g)
	for _, sx in ipairs({ -1, 1 }) do
		Lands.blob(m, V(1, 1, 0.5), cf * CFrame.new(sx * 0.95, 3.5, -0.1), C(205, 205, 210))
		ball(m, 0.25, (cf * CFrame.new(sx * 0.4, 3.1, -0.95)).Position, C(20, 20, 20), SMOOTH)
	end
	Lands.blob(m, V(0.6, 0.8, 0.5), cf * CFrame.new(0, 2.7, -1), C(40, 40, 45))
	m.Parent = f
	return m
end

-- the Opera House: white sail-shaped shells on a granite podium out on the harbour point
function Lands.operaHouse(z, f)
	local o = z.origin
	-- the point sticks out into the harbour
	fillRect(z, 300, -280, 440, -120, M.Concrete, 44)
	local base = o + V(372, 0, -200)
	box(f, V(118, 6, 120), CFrame.new(base + V(0, 3, 0)), C(196, 170, 140), M.Granite)
	for k = 1, 6 do
		box(f, V(4, 6 - (k - 1), 40), CFrame.new(base + V(-59 - k * 2 + 1, (6 - (k - 1)) / 2, 0)), C(205, 180, 150), M.Granite) -- the grand steps
	end
	local white = C(246, 243, 233)
	local function shell(x0, zc, h, len, wid, back)
		local y0 = 6
		local s = back and -1 or 1
		local BL = base + V(x0, y0, zc - wid / 2)
		local BR = base + V(x0, y0, zc + wid / 2)
		local A = base + V(x0 + s * len * 0.2, y0 + h, zc)
		local Bk = base + V(x0 + s * len, y0, zc)
		tri(f, BL, A, Bk, 1.4, white, M.Marble)
		tri(f, BR, A, Bk, 1.4, white, M.Marble)
		tri(f, BL, BR, A, 0.6, C(150, 110, 70), M.Glass, { Transparency = 0.25 }) -- bronze glass front
	end
	-- two rows of overlapping shells (big concert hall and smaller theatre)
	for i, sh in ipairs({ { -40, 38, 34 }, { -20, 34, 30 }, { 0, 28, 26 }, { 18, 18, 20 } }) do
		shell(sh[1], -22, sh[2], sh[3], 30 - i * 2, false)
		shell(sh[1] + 4, 24, sh[2] * 0.85, sh[3] * 0.9, 26 - i * 2, false)
	end
	shell(44, -22, 14, 16, 18, true)
	-- harbour railing around the point
	for zz = -270, -130, 10 do
		box(f, V(0.4, 3, 10), CFrame.new(o + V(436, 2, zz + 5)), C(200, 200, 205), M.Metal)
	end
	addPerson({ zone = z.id, path = { base + V(-40, 6, -55), base + V(50, 6, -55), base + V(50, 6, 55), base + V(-40, 6, 55) }, minY = o.Y + 2 })
	addPerson({ zone = z.id, cf = CFrame.lookAt(base + V(-50, 6.4, 40), base + V(0, 30, 0)), wave = true })
end

-- Harbour Bridge: a steel arch from the city to Wildlife Island (made of parts — "the coat hanger")
function Lands.harbourBridge(z, f)
	local o = z.origin
	local Z, DECK = -420, 18
	local steel, granite = C(120, 125, 130), C(196, 180, 150)
	-- Wildlife Island
	fillRect(z, 640, -540, 860, -300, M.Grass, 44)
	-- approach ramp from the city, the deck, and a ramp down onto the island
	local function slab(a, b, w)
		local len = (b - a).Magnitude
		local cf = CFrame.lookAt((a + b) / 2, b)
		box(f, V(w, 1.2, len + 0.4), cf, C(70, 72, 78), M.Asphalt)
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(0.4, 3, len), cf * CFrame.new(sx * (w / 2 - 0.2), 2, 0), steel, M.Metal)
		end
	end
	slab(o + V(170, 0.6, Z), o + V(306, DECK, Z), 22)
	slab(o + V(306, DECK, Z), o + V(650, DECK, Z), 22)
	slab(o + V(650, DECK, Z), o + V(770, 0.6, Z), 22)
	for x = 190, 290, 25 do
		box(f, V(4, (x - 170) / 136 * DECK, 18), CFrame.new(o + V(x, (x - 170) / 136 * DECK / 2, Z)), granite, M.Granite)
	end
	for x = 670, 750, 25 do
		local h = (770 - x) / 120 * DECK
		box(f, V(4, h, 18), CFrame.new(o + V(x, h / 2, Z)), granite, M.Granite)
	end
	-- granite pylons at both ends
	for _, x in ipairs({ 316, 640 }) do
		for _, sz in ipairs({ -1, 1 }) do
			box(f, V(14, DECK + 40, 10), CFrame.new(o + V(x, (DECK + 40) / 2 - 20, Z + sz * 15)), granite, M.Granite)
			box(f, V(15, 2, 11), CFrame.new(o + V(x, DECK + 21, Z + sz * 15)), C(176, 160, 130), M.Granite)
		end
	end
	-- the arch: two steel trusses, hangers down to the deck
	local x1, x2, H = 330, 626, 58
	local N = 24
	for _, sz in ipairs({ -1, 1 }) do
		local prevT, prevB
		for i = 0, N do
			local t = i / N
			local x = x1 + (x2 - x1) * t
			local yT = DECK - 4 + math.sin(t * math.pi) * H
			local yB = DECK - 10 + math.sin(t * math.pi) * (H - 12)
			local T, B = o + V(x, yT, Z + sz * 10), o + V(x, yB, Z + sz * 10)
			if prevT then
				local function beam(a, b, th)
					local len = (b - a).Magnitude
					box(f, V(th, th, len + 0.6), CFrame.lookAt((a + b) / 2, b), steel, M.Metal)
				end
				beam(prevT, T, 2)
				beam(prevB, B, 2)
				beam(prevT, B, 0.8)
			end
			if i % 2 == 0 and i > 0 and i < N and yB > DECK + 2 then
				box(f, V(0.6, yB - DECK, 0.6), CFrame.new(o + V(x, (yB + DECK) / 2, Z + sz * 10)), steel, M.Metal)
			end
			prevT, prevB = T, B
		end
	end
	for i = 2, N - 2, 2 do
		local t = i / N
		local x = x1 + (x2 - x1) * t
		local yT = DECK - 4 + math.sin(t * math.pi) * H
		if yT > DECK + 12 then
			box(f, V(1, 1, 20), CFrame.new(o + V(x, yT, Z)), steel, M.Metal) -- cross bracing between the trusses
		end
	end
	-- flags on top (made-up harbour flags)
	local mid = o + V((x1 + x2) / 2, DECK - 4 + H, Z)
	for _, sz in ipairs({ -1, 1 }) do
		box(f, V(0.3, 8, 0.3), CFrame.new(mid + V(0, 5, sz * 10)), C(230, 230, 230), M.Metal)
		box(f, V(0.2, 2.4, 4), CFrame.new(mid + V(0, 7.6, sz * 10 + 2)), sz < 0 and C(0, 110, 60) or C(255, 205, 0), M.Fabric)
	end
	-- 🦘🐨 WILDLIFE ISLAND
	local I = o + V(750, 0, -420)
	for _ = 1, 16 do
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(40, 95)
		local p = I + V(math.cos(a) * r, 0, math.sin(a) * r)
		if math.abs(p.Z - (o.Z + Z)) > 18 then
			tree(f, p, pick({ C(120, 150, 120), C(140, 165, 130), C(105, 135, 110) }), rng:NextNumber(14, 19)) -- gum trees
		end
	end
	for i, kp in ipairs({ V(-30, 0, -40), V(-18, 0, -52), V(10, 0, -46), V(28, 0, -34), V(-40, 0, 38), V(20, 0, 44) }) do
		local k = Lands.kangaroo(f, CFrame.new(I + kp) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), i == 3 and 0.6 or 1)
		k.Name = "Kangaroo"
	end
	for _, kp in ipairs({ V(-55, 0, 44), V(58, 0, 34), V(0, 0, 72) }) do
		local tp = I + kp
		vcyl(f, 16, 1.6, tp + V(0, 8, 0), C(215, 205, 190), M.Wood)
		ball(f, 9, tp + V(0, 17, 0), C(130, 160, 125), M.LeafyGrass, { CanCollide = false })
		box(f, V(5, 0.6, 0.6), CFrame.new(tp + V(2, 10, 0)), C(200, 190, 175), M.Wood)
		Lands.koala(f, CFrame.new(tp + V(1.4, 8.4, -0.9)))
	end
	local ws = box(f, V(14, 4, 1), CFrame.new(I + V(-60, 4, 40)) * CFrame.Angles(0, math.rad(90), 0), C(0, 100, 55), M.Wood)
	label(ws, "🦘🐨 WILDLIFE ISLAND\nKangaroos hop up to 9 m in one jump!", 3, C(255, 230, 120), 18, 3.5)
	addPerson({ zone = z.id, path = { I + V(-50, 0, 30), I + V(-20, 0, 40), I + V(30, 0, 34), I + V(-10, 0, 60) }, minY = o.Y - 10 })
	WB.harbour = { island = I + V(30, 0, 30), deck = CFrame.lookAt(o + V(478, DECK + 3, Z + 5), o + V(478, DECK + 3, Z + 60)) }
end

function Lands.buildAustralia(z)
	baseZone(z, M.Grass)
	local o, f = z.origin, z.folder
	for zz = -100, 110, 30 do
		palm(f, o + V(272, 0, zz))
	end
	-- Royal botanic-style park by the harbour with a surf club
	cityGrid(z, {
		style = "sydney",
		reserved = { R(262, -900, 900, 124, M.Sand), R(150, -440, 306, -400) },
		water = { { 306, -1450, 1450, 1450, { "x1" } } },
		noSkyline = { R(150, -470, 306, -370) },
	})
	local ok1, e1 = pcall(Lands.operaHouse, z, folder("OperaHouse", f))
	local ok2, e2 = pcall(Lands.harbourBridge, z, folder("HarbourBridge", f))
	if not (ok1 and ok2) then
		warn("[WorldBuilder] Sydney scenery: " .. tostring(e1) .. " / " .. tostring(e2))
	end
	surf(z, 306, -80, 120, 1)
	boatDock(z, V(306, 0, -40), V(1, 0, 0))
	seaTraffic(z, {
		{ "ferry", V(470, 0, -100), V(1100, 0, -100), 4, { name = "HARBOUR FERRY", color = C(0, 110, 60) } },
		{ "cruise", V(1150, 0, 1250), V(1150, 0, -1250), 5 },
		{ "sail", V(500, 0, 200), V(900, 0, 700), 5 },
		{ "sail", V(900, 0, -700), V(1000, 0, -150), 4, { sail = C(255, 205, 0) } },
	})
	-- a surf shack on the beach
	local sc = o + V(282, 0, 70)
	box(f, V(10, 6, 8), CFrame.new(sc + V(0, 3, 0)), C(250, 250, 245), M.WoodPlanks)
	box(f, V(12, 0.6, 10), CFrame.new(sc + V(0, 6.3, 0)), C(230, 40, 40), M.Metal)
	for i = 0, 3 do
		local b = box(f, V(1.6, 7, 0.4), CFrame.new(sc + V(-3 + i * 2, 3.5, -4.4)) * CFrame.Angles(math.rad(-8), 0, 0), Color3.fromHSV(i / 4, 0.7, 0.95), SMOOTH)
		local mm = Instance.new("SpecialMesh")
		mm.MeshType = Enum.MeshType.Sphere
		mm.Parent = b
	end
	local ss = box(f, V(8, 2, 0.4), CFrame.new(sc + V(0, 8, -4)), C(230, 40, 40), SMOOTH)
	label(ss, "🏄 SURF CLUB", 2, C(255, 255, 255), 10, 2)
end

---------------- 🕌 THE TAJ MAHAL (Agra) ----------------
-- white marble mausoleum you can walk inside: pointed-arch iwans, an onion dome, four minarets,
-- the red sandstone great gate, mosque and guest house, and the long garden pools lined with cypress trees
function Lands.tajMahal(z, f)
	local o = z.origin
	local WHITE, SHADE, BLACK = C(246, 243, 236), C(230, 222, 208), C(30, 28, 32)
	local RED_INLAY, GREEN_INLAY, GOLD = C(165, 30, 38), C(28, 120, 72), C(222, 178, 64)
	local SAND, SAND_DARK = C(176, 84, 56), C(120, 52, 36)
	local MARBLE = M.Marble
	local shine = { Reflectance = 0.03 }
	local gold = { Reflectance = 0.35 }
	local nc = { CanCollide = false }
	local function mb(size, cf, color, extra)
		return box(f, size, cf, color or WHITE, MARBLE, extra or shine)
	end

	-- pointed (Mughal) arch outline: two posts and two slanted strips meeting at the apex
	-- cf: on a wall's surface, at the arch's foot, looking out of the wall
	local function archRim(cf, w, spring, apex, th, color, zOff)
		zOff = zOff or -0.3
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(th, spring, 0.5), cf * CFrame.new(sx * w / 2, spring / 2, zOff), color, MARBLE, nc)
			local dy = apex - spring
			local len = math.sqrt((w / 2) ^ 2 + dy * dy)
			box(f, V(th, len + th * 0.5, 0.5), cf * CFrame.new(sx * w / 4, (spring + apex) / 2, zOff) * CFrame.Angles(0, 0, math.atan2(sx * w / 2, dy)), color, MARBLE, nc)
		end
	end
	-- an arched niche: shaded panel (from y0 up) with a pointed top and a rim
	local function archNiche(cf, w, spring, apex, fill, fillMat, rimColor, rimTh, y0)
		y0 = y0 or 0
		local function P(x, y)
			return (cf * CFrame.new(x, y, -0.15)).Position
		end
		if spring - y0 > 0.1 then
			box(f, V(w - 0.4, spring - y0, 0.3), cf * CFrame.new(0, (y0 + spring) / 2, -0.15), fill, fillMat, nc)
		end
		tri(f, P(-w / 2 + 0.2, spring), P(w / 2 - 0.2, spring), P(0, apex - 0.4), 0.3, fill, fillMat, nc)
		archRim(cf, w, spring, apex, rimTh, rimColor)
	end
	-- small domed kiosk (chhatri) on eight slim columns
	local function chhatri(p, s)
		vcyl(f, 1.5 * s, 10 * s, p + V(0, 0.75 * s, 0), WHITE, MARBLE)
		for k = 0, 7 do
			local a = k * math.pi / 4
			vcyl(f, 7 * s, 0.8 * s, p + V(math.sin(a) * 4 * s, 5 * s, math.cos(a) * 4 * s), WHITE, MARBLE)
		end
		vcyl(f, 1.2 * s, 11 * s, p + V(0, 9.1 * s, 0), SHADE, MARBLE)
		ball(f, 9 * s, p + V(0, 12.4 * s, 0), WHITE, MARBLE, shine)
		vcyl(f, 2 * s, 4 * s, p + V(0, 16.6 * s, 0), WHITE, MARBLE)
		vcyl(f, 1.5 * s, 1.6 * s, p + V(0, 18 * s, 0), WHITE, MARBLE)
		ball(f, 0.9 * s, p + V(0, 19.2 * s, 0), GOLD, M.Metal, gold)
		vcyl(f, 3 * s, 0.4 * s, p + V(0, 20.2 * s, 0), GOLD, M.Metal, gold)
	end

	---------------- the terrace and the great marble plinth ----------------
	local Mc = o + V(0, 7.5, -247) -- floor of the tomb (top of the plinth)
	box(f, V(194, 1.5, 130), CFrame.new(o + V(0, 0.75, -247)), SAND, M.Sandstone)
	mb(V(120, 6, 120), CFrame.new(o + V(0, 4.5, -247)))
	for k = 0, 3 do
		local a = k * math.pi / 2
		local dir = V(math.sin(a), 0, math.cos(a))
		local c0 = o + V(0, 0, -247)
		local fcf = CFrame.lookAt(c0 + dir * 60, c0 + dir * 61)
		for i = 0, 9 do
			local x = -54 + i * 12
			if not (k == 0 and math.abs(x) < 12) then
				archNiche(fcf * CFrame.new(x, 2.4, 0), 8, 2.8, 4.6, SHADE, MARBLE, BLACK, 0.3)
			end
		end
		box(f, V(120.4, 0.6, 0.6), fcf * CFrame.new(0, 7.2, -0.2), SHADE, MARBLE, nc)
		box(f, V(120.4, 0.4, 0.5), fcf * CFrame.new(0, 2, -0.2), BLACK, MARBLE, nc)
	end
	-- the grand staircase at the front
	for k = 1, 12 do
		local h = 7.5 - (k - 1) * 0.5
		mb(V(18, h, 1.2), CFrame.new(o + V(0, h / 2, -186.4 + (k - 1) * 1.2)))
	end
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(1.2, 2, 15.4), CFrame.new(o + V(sx * 9.6, 5.8, -179.8)) * CFrame.Angles(math.atan2(6, 14.4), 0, 0), WHITE, MARBLE)
	end

	---------------- the tomb: an octagon with four great arches ----------------
	local H, T = 44, 4
	local a, cch = 28, 12
	local DW, DH = 12, 20
	local function wallFace(cf, w, main)
		local function slab(x1, x2, y1, y2)
			mb(V(x2 - x1, y2 - y1, T), cf * CFrame.new((x1 + x2) / 2, (y1 + y2) / 2, T / 2))
		end
		if main then
			slab(-w / 2, -DW / 2, 0, H)
			slab(DW / 2, w / 2, 0, H)
			slab(-DW / 2, DW / 2, DH, H)
			-- pointed top of the doorway
			for _, sx in ipairs({ -1, 1 }) do
				tri(f, (cf * CFrame.new(sx * DW / 2, DH - 6, T / 2)).Position, (cf * CFrame.new(sx * DW / 2, DH, T / 2)).Position, (cf * CFrame.new(0, DH, T / 2)).Position, T, WHITE, MARBLE)
			end
		else
			slab(-w / 2, w / 2, 0, H)
		end
		mb(V(w, 1.4, 1.2), cf * CFrame.new(0, H - 0.7, -0.4), SHADE)
		mb(V(w, 2.2, 0.8), cf * CFrame.new(0, H + 4.1, 0.4)) -- parapet on the roof edge
		for _, side in ipairs({ 1, -1 }) do
			local fc = side == 1 and cf or cf * CFrame.new(0, 0, T) * CFrame.Angles(0, math.pi, 0)
			if main then
				-- the great arch (pishtaq), framed by black marble calligraphy bands
				local fw, fh = 26, 40
				for _, sx in ipairs({ -1, 1 }) do
					box(f, V(0.5, fh, 0.4), fc * CFrame.new(sx * fw / 2, fh / 2, -0.2), BLACK, MARBLE, nc)
					box(f, V(0.5, fh - 2.6, 0.4), fc * CFrame.new(sx * (fw / 2 - 1.3), fh / 2 - 1.3, -0.2), BLACK, MARBLE, nc)
					for y = 3, fh - 4, 2.4 do -- "letters" inside the band
						box(f, V(0.35, rng:NextNumber(0.6, 1.5), 0.3), fc * CFrame.new(sx * (fw / 2 - 0.65) + rng:NextNumber(-0.2, 0.2), y, -0.15), BLACK, MARBLE, nc)
					end
				end
				box(f, V(fw + 0.5, 0.5, 0.4), fc * CFrame.new(0, fh, -0.2), BLACK, MARBLE, nc)
				box(f, V(fw - 2.1, 0.5, 0.4), fc * CFrame.new(0, fh - 1.3, -0.2), BLACK, MARBLE, nc)
				for x = -fw / 2 + 2.5, fw / 2 - 2.5, 2.2 do
					box(f, V(rng:NextNumber(0.6, 1.4), 0.35, 0.3), fc * CFrame.new(x, fh - 0.65, -0.15), BLACK, MARBLE, nc)
				end
				-- the deep arch: shaded above and beside the door, jali window, white rim with a black line
				local aw, spring, apex = 20, 24, 35
				archNiche(fc, aw, spring, apex, SHADE, MARBLE, WHITE, 0.9, DH)
				archRim(fc, aw - 1.6, spring, apex - 1.1, 0.25, BLACK, -0.35)
				for _, sx in ipairs({ -1, 1 }) do
					box(f, V((aw - DW) / 2 - 0.5, DH, 0.3), fc * CFrame.new(sx * (DW / 2 + ((aw - DW) / 2 - 0.5) / 2), DH / 2, -0.15), SHADE, MARBLE, nc)
				end
				box(f, V(6, 6, 0.3), fc * CFrame.new(0, 28, -0.3), C(150, 140, 128), MARBLE, nc)
				for _, x in ipairs({ -1.5, 0, 1.5 }) do
					box(f, V(0.25, 6, 0.35), fc * CFrame.new(x, 28, -0.35), WHITE, MARBLE, nc)
				end
				for _, y in ipairs({ 26.5, 28, 29.5 }) do
					box(f, V(6, 0.25, 0.35), fc * CFrame.new(0, y, -0.35), WHITE, MARBLE, nc)
				end
				archRim(fc, DW + 1, 14, 21, 0.6, BLACK, -0.3) -- outline of the doorway
				-- pietra dura: inlaid flowers of red and green stone in the corners above the arch
				for _, sx in ipairs({ -1, 1 }) do
					local fp = fc * CFrame.new(sx * 9.6, 36.6, -0.25)
					ball(f, 1, fp.Position, RED_INLAY, MARBLE, nc)
					for _, d in ipairs({ { -0.9, -0.5 }, { 0.9, -0.5 }, { 0, -1.2 } }) do
						Lands.blob(f, V(0.5, 0.9, 0.2), fp * CFrame.new(d[1], d[2], 0) * CFrame.Angles(0, 0, math.rad(d[1] * 40)), GREEN_INLAY, MARBLE, nc)
					end
				end
				-- two levels of small niches beside the great arch
				for _, sx in ipairs({ -1, 1 }) do
					for _, y0 in ipairs({ 3, 23 }) do
						archNiche(fc * CFrame.new(sx * 15, y0, 0), 3, 9, 13, SHADE, MARBLE, BLACK, 0.3)
					end
				end
			else
				-- chamfered corner: two stacked arched niches
				for _, y0 in ipairs({ 3, 24 }) do
					archNiche(fc * CFrame.new(0, y0, 0), w - 6, 12, 17, SHADE, MARBLE, WHITE, 0.7)
					archRim(fc * CFrame.new(0, y0, 0), w - 7.4, 12, 16.2, 0.25, BLACK, -0.35)
				end
			end
		end
	end
	for i = 0, 3 do
		local ang = i * math.pi / 2
		local out = V(math.sin(ang), 0, math.cos(ang))
		local p = Mc + out * a
		wallFace(CFrame.lookAt(p, p + out), 2 * (a - cch), true)
		local ang2 = ang + math.pi / 4
		local out2 = V(math.sin(ang2), 0, math.cos(ang2))
		local p2 = Mc + out2 * ((2 * a - cch) / math.sqrt(2))
		wallFace(CFrame.lookAt(p2, p2 + out2), cch * math.sqrt(2), false)
	end
	-- slender pinnacles on every corner of the octagon
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			for _, p in ipairs({ V(sx * (a - cch), 0, sz * a), V(sx * a, 0, sz * (a - cch)) }) do
				local b = Mc + p
				vcyl(f, H + 8, 3.6, b + V(0, (H + 8) / 2, 0), WHITE, MARBLE, shine)
				for y = 8, H, 9 do
					vcyl(f, 0.5, 3.8, b + V(0, y, 0), BLACK, MARBLE)
				end
				ball(f, 3, b + V(0, H + 9, 0), WHITE, MARBLE)
				vcyl(f, 2.5, 0.5, b + V(0, H + 11.5, 0), GOLD, M.Metal, gold)
			end
		end
	end
	-- the roof (an octagon made of two crossed slabs and four corner pieces)
	local RY = H + 1.5
	mb(V(2 * a, 3, 2 * (a - cch)), CFrame.new(Mc + V(0, RY, 0)))
	mb(V(2 * (a - cch), 3, 2 * a), CFrame.new(Mc + V(0, RY, 0)))
	for k = 0, 3 do
		local ang = math.pi / 4 + k * math.pi / 2
		local dir = V(math.sin(ang), 0, math.cos(ang))
		local cdist = (2 * a - cch) / math.sqrt(2)
		mb(V(cch * math.sqrt(2), 3, 10), CFrame.lookAt(Mc + dir * (cdist - 5) + V(0, RY, 0), Mc + dir * (cdist + 5) + V(0, RY, 0)))
		chhatri(Mc + V(math.sin(ang) * 27, H + 3, math.cos(ang) * 27), 1)
	end

	---------------- the drum, the great onion dome and its golden finial ----------------
	local DB = Mc + V(0, H + 3, 0)
	vcyl(f, 12, 34, DB + V(0, 6, 0), WHITE, MARBLE, shine)
	vcyl(f, 1, 35, DB + V(0, 11.5, 0), SHADE, MARBLE)
	vcyl(f, 0.5, 34.3, DB + V(0, 3, 0), BLACK, MARBLE)
	for k = 0, 15 do
		local ang = k * math.pi / 8
		local dir = V(math.sin(ang), 0, math.cos(ang))
		box(f, V(2.4, 5, 0.4), CFrame.lookAt(DB + dir * 17 + V(0, 7, 0), DB + dir * 18 + V(0, 7, 0)), SHADE, MARBLE, nc)
	end
	local D0 = DB + V(0, 12, 0)
	local Hd = 46
	ball(f, 42, D0 + V(0, 13.2, 0), WHITE, MARBLE, shine)
	local prof = { { 0.55, 17.8 }, { 0.6, 16.5 }, { 0.66, 14.5 }, { 0.72, 12 }, { 0.78, 9.5 }, { 0.84, 7 }, { 0.9, 4.2 }, { 0.95, 2.2 }, { 1, 1 } }
	for i = 1, #prof - 1 do
		local t1, r1, t2, r2 = prof[i][1], prof[i][2], prof[i + 1][1], prof[i + 1][2]
		for s2 = 0, 2 do
			local u = (s2 + 0.5) / 3
			vcyl(f, (t2 - t1) * Hd / 3 + 0.05, (r1 + (r2 - r1) * u) * 2, D0 + V(0, (t1 + (t2 - t1) * u) * Hd, 0), WHITE, MARBLE, shine)
		end
	end
	for k = 0, 15 do -- lotus petals round the top of the dome
		local ang = k * math.pi / 8
		local dir = V(math.sin(ang), 0, math.cos(ang))
		local pp = D0 + V(0, 0.86 * Hd, 0) + dir * 5.4
		Lands.blob(f, V(2, 0.35, 3.6), CFrame.lookAt(pp, pp + dir + V(0, -1.2, 0)), SHADE, MARBLE, nc)
	end
	local top = D0 + V(0, Hd, 0)
	vcyl(f, 1.5, 2.6, top + V(0, 0.6, 0), GOLD, M.Metal, gold)
	ball(f, 2.8, top + V(0, 2.6, 0), GOLD, M.Metal, gold)
	ball(f, 2, top + V(0, 4.6, 0), GOLD, M.Metal, gold)
	ball(f, 1.4, top + V(0, 6.2, 0), GOLD, M.Metal, gold)
	vcyl(f, 6, 0.5, top + V(0, 9.5, 0), GOLD, M.Metal, gold)
	box(f, V(0.3, 2.4, 1.6), CFrame.new(top + V(0, 13.2, 0)), GOLD, M.Metal, gold) -- crescent tip
	box(f, V(0.3, 0.6, 1.6), CFrame.new(top + V(0, 12, -0.5)) * CFrame.Angles(math.rad(30), 0, 0), GOLD, M.Metal, gold)

	---------------- INSIDE: the octagonal hall, marble screen, the two tombs and a hanging lamp ----------------
	for ix = -4, 3 do
		for iz = -4, 3 do
			local x, zz = (ix + 0.5) * 6, (iz + 0.5) * 6
			if math.abs(x) + math.abs(zz) <= 36 then
				box(f, V(5.9, 0.2, 5.9), CFrame.new(Mc + V(x, 0.1, zz)), (ix + iz) % 2 == 0 and WHITE or C(226, 218, 204), MARBLE, { CanCollide = false, Reflectance = 0 })
				box(f, V(1.2, 0.22, 1.2), CFrame.new(Mc + V(x, 0.11, zz)) * CFrame.Angles(0, math.rad(45), 0), (ix + iz) % 2 == 0 and C(200, 170, 110) or BLACK, MARBLE, nc)
			end
		end
	end
	local R = 11
	local pw = 2 * R * math.tan(math.pi / 8)
	for k = 0, 7 do
		local ang = k * math.pi / 4
		local dir = V(math.sin(ang), 0, math.cos(ang))
		local pcf = CFrame.lookAt(Mc + dir * R, Mc + dir * (R + 1))
		box(f, V(0.7, 7.6, 0.7), pcf * CFrame.new(pw / 2, 3.8, 0), WHITE, MARBLE)
		ball(f, 1, (pcf * CFrame.new(pw / 2, 8, 0)).Position, GOLD, M.Metal, gold)
		if k ~= 0 then -- the front panel is the way in
			box(f, V(pw, 0.6, 0.6), pcf * CFrame.new(0, 0.3, 0), WHITE, MARBLE)
			box(f, V(pw, 0.6, 0.6), pcf * CFrame.new(0, 7, 0), WHITE, MARBLE)
			box(f, V(pw - 0.6, 6.2, 0.2), pcf * CFrame.new(0, 3.7, 0), C(246, 240, 228), MARBLE, { Transparency = 0.45 })
			for _, x in ipairs({ -pw / 4, 0, pw / 4 }) do
				box(f, V(0.2, 6.2, 0.35), pcf * CFrame.new(x, 3.7, 0), WHITE, MARBLE, nc)
			end
			for _, y in ipairs({ 2, 3.7, 5.4 }) do
				box(f, V(pw - 0.6, 0.2, 0.35), pcf * CFrame.new(0, y, 0), WHITE, MARBLE, nc)
			end
		end
	end
	local function cenotaph(p, s)
		mb(V(4.6 * s, 1, 9 * s), CFrame.new(p + V(0, 0.5, 0)))
		mb(V(3.4 * s, 1.6, 7.6 * s), CFrame.new(p + V(0, 1.8, 0)))
		mb(V(2.2 * s, 1.2, 6.6 * s), CFrame.new(p + V(0, 3.2, 0)))
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(0.1, 0.4, 7 * s), CFrame.new(p + V(sx * 1.72 * s, 1.5, 0)), GREEN_INLAY, MARBLE, nc)
			for zz = -3, 3, 1.5 do
				ball(f, 0.5, p + V(sx * 1.72 * s, 2.1, zz * s), RED_INLAY, MARBLE, nc)
			end
		end
	end
	cenotaph(Mc + V(0, 0, -1), 1)
	cenotaph(Mc + V(-5.3, 0, -1), 1.1)
	-- the painted ceiling and a big brass lamp on a long chain
	vcyl(f, 0.4, 30, Mc + V(0, H - 0.2, 0), SHADE, MARBLE)
	vcyl(f, 0.3, 31, Mc + V(0, H - 0.45, 0), GOLD, M.Metal, gold)
	vcyl(f, 0.4, 12, Mc + V(0, H - 0.6, 0), C(200, 170, 110), MARBLE)
	for k = 0, 7 do
		box(f, V(0.3, 0.3, 14), CFrame.new(Mc + V(0, H - 0.75, 0)) * CFrame.Angles(0, k * math.pi / 8, 0), BLACK, MARBLE, nc)
	end
	vcyl(f, H - 17, 0.3, Mc + V(0, (H + 17) / 2, 0), GOLD, M.Metal, nc)
	-- soft, warm light inside (not too bright, so the white marble doesn't glare)
	local lamp = Lands.blob(f, V(3, 4, 3), CFrame.new(Mc + V(0, 15, 0)), GOLD, M.Metal, { CanCollide = false, Reflectance = 0.1 })
	Lands.blob(f, V(2.2, 2.6, 2.2), CFrame.new(Mc + V(0, 14.6, 0)), C(240, 175, 100), M.Neon, { CanCollide = false, Transparency = 0.55 })
	local L = Instance.new("PointLight")
	L.Color, L.Brightness, L.Range, L.Shadows = C(255, 205, 150), 0.7, 30, false
	L.Parent = lamp
	for k = 0, 3 do
		local ang = math.pi / 4 + k * math.pi / 2
		local lp = box(f, V(1, 1, 1), CFrame.new(Mc + V(math.sin(ang) * 18, 30, math.cos(ang) * 18)), WHITE, SMOOTH, { Transparency = 1, CanCollide = false, CanQuery = false })
		local pl = Instance.new("PointLight")
		pl.Color, pl.Brightness, pl.Range, pl.Shadows = C(255, 228, 195), 0.3, 26, false
		pl.Parent = lp
	end
	local plaque = box(f, V(5, 3.4, 0.6), CFrame.new(Mc + V(12, 1.7, 20)) * CFrame.Angles(0, math.rad(-35), 0), SHADE, MARBLE)
	label(plaque, "🕌 INSIDE THE TAJ MAHAL\nAbout 20,000 workers built it from 1632 to 1653.\nThe marble is inlaid with precious stones!", 3, C(255, 235, 180), 22, 4)

	---------------- four minarets on the corners of the plinth ----------------
	local function minaret(p)
		mb(V(11, 2, 11), CFrame.new(p + V(0, 1, 0)))
		for _, tr in ipairs({ { 0, 28, 7.4 }, { 28, 52, 6.6 }, { 52, 72, 5.8 } }) do
			vcyl(f, tr[2] - tr[1], tr[3], p + V(0, 2 + (tr[1] + tr[2]) / 2, 0), WHITE, MARBLE, shine)
			for y = tr[1] + 4, tr[2] - 2, 5 do
				vcyl(f, 0.3, tr[3] + 0.08, p + V(0, 2 + y, 0), BLACK, MARBLE)
			end
			local by = 2 + tr[2]
			vcyl(f, 1, tr[3] + 1.8, p + V(0, by - 1.2, 0), SHADE, MARBLE)
			vcyl(f, 1, tr[3] + 3.6, p + V(0, by - 0.3, 0), WHITE, MARBLE)
			for k = 0, 11 do
				local ang = k * math.pi / 6
				vcyl(f, 1.6, 0.35, p + V(math.sin(ang) * (tr[3] / 2 + 1.5), by + 1, math.cos(ang) * (tr[3] / 2 + 1.5)), WHITE, MARBLE)
			end
			vcyl(f, 0.3, tr[3] + 3.6, p + V(0, by + 1.9, 0), WHITE, MARBLE)
		end
		chhatri(p + V(0, 74.2, 0), 0.75)
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			minaret(Mc + V(sx * 53, 0, sz * 53))
		end
	end

	---------------- the red sandstone mosque (west) and its twin guest house (east) ----------------
	local function redHall(cx, facing)
		local base = o + V(cx, 1.5, -247)
		box(f, V(24, 18, 62), CFrame.new(base + V(0, 9, 0)), SAND, M.Sandstone)
		local fcf = CFrame.lookAt(base + V(facing * 12, 0, 0), base + V(facing * 13, 0, 0))
		for i = -1, 1 do
			local w = i == 0 and 12 or 9
			archNiche(fcf * CFrame.new(i * 18, 0, 0), w, i == 0 and 9 or 7, i == 0 and 15 or 11.5, SAND_DARK, M.Sandstone, WHITE, 0.6)
		end
		box(f, V(62, 0.6, 0.4), fcf * CFrame.new(0, 17, -0.2), WHITE, MARBLE, nc)
		box(f, V(62, 0.4, 0.4), fcf * CFrame.new(0, 1.2, -0.2), WHITE, MARBLE, nc)
		for i = -1, 1 do
			local dp = base + V(0, 18, i * 18)
			local d = i == 0 and 13 or 10
			vcyl(f, 3, d * 0.9, dp + V(0, 1.5, 0), WHITE, MARBLE)
			ball(f, d, dp + V(0, 3 + d * 0.35, 0), WHITE, MARBLE, shine)
			vcyl(f, 2, d * 0.3, dp + V(0, 3 + d * 0.85, 0), WHITE, MARBLE)
			vcyl(f, 3, 0.4, dp + V(0, 3 + d * 0.85 + 2, 0), GOLD, M.Metal, gold)
		end
		for _, sz in ipairs({ -1, 1 }) do
			for _, sx in ipairs({ -1, 1 }) do
				local tp = base + V(sx * 11, 0, sz * 30)
				vcyl(f, 24, 4, tp + V(0, 12, 0), SAND, M.Sandstone)
				chhatri(tp + V(0, 24, 0), 0.4)
			end
		end
	end
	redHall(-82, 1)
	redHall(82, -1)

	---------------- the Great Gate (Darwaza) ----------------
	local G = o + V(0, 0, -32)
	local GW, GD, GH, PW, PH = 64, 16, 30, 12, 20
	box(f, V((GW - PW) / 2, GH, GD), CFrame.new(G + V(-(GW + PW) / 4, GH / 2, 0)), SAND, M.Sandstone)
	box(f, V((GW - PW) / 2, GH, GD), CFrame.new(G + V((GW + PW) / 4, GH / 2, 0)), SAND, M.Sandstone)
	box(f, V(PW, GH - PH, GD), CFrame.new(G + V(0, PH + (GH - PH) / 2, 0)), SAND, M.Sandstone)
	for _, sx in ipairs({ -1, 1 }) do
		tri(f, G + V(sx * PW / 2, PH - 5, 0), G + V(sx * PW / 2, PH, 0), G + V(0, PH, 0), GD, SAND, M.Sandstone)
	end
	for _, s in ipairs({ 1, -1 }) do
		local fcf = CFrame.lookAt(G + V(0, 0, s * GD / 2), G + V(0, 0, s * (GD / 2 + 1)))
		for _, sx in ipairs({ -1, 1 }) do
			box(f, V(1, 28, 0.4), fcf * CFrame.new(sx * 15, 14, -0.2), WHITE, MARBLE, nc)
			box(f, V(0.4, 26, 0.4), fcf * CFrame.new(sx * 13.8, 13, -0.25), BLACK, MARBLE, nc)
			for _, y0 in ipairs({ 2, 16 }) do
				archNiche(fcf * CFrame.new(sx * 23, y0, 0), 8, 8, 12, SAND_DARK, M.Sandstone, WHITE, 0.5)
			end
		end
		box(f, V(31, 1, 0.4), fcf * CFrame.new(0, 28, -0.2), WHITE, MARBLE, nc)
		box(f, V(28, 0.4, 0.4), fcf * CFrame.new(0, 26.8, -0.25), BLACK, MARBLE, nc)
		archNiche(fcf, 18, PH, 27, SAND_DARK, M.Sandstone, WHITE, 0.8, PH)
		archRim(fcf, PW + 1, PH - 5, PH + 0.6, 0.5, WHITE)
		for i = -5, 5 do
			local cp = (fcf * CFrame.new(i * 5.6, GH, 2)).Position
			vcyl(f, 1, 2.8, cp + V(0, 0.5, 0), WHITE, MARBLE)
			ball(f, 3, cp + V(0, 2, 0), WHITE, MARBLE, shine)
			vcyl(f, 1.4, 0.3, cp + V(0, 4, 0), GOLD, M.Metal, gold)
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local tp = G + V(sx * GW / 2, 0, sz * GD / 2)
			vcyl(f, GH + 6, 6, tp + V(0, (GH + 6) / 2, 0), SAND, M.Sandstone)
			for y = 6, GH, 8 do
				vcyl(f, 0.5, 6.1, tp + V(0, y, 0), WHITE, MARBLE)
			end
			chhatri(tp + V(0, GH + 6, 0), 0.5)
		end
	end
	local gs = box(f, V(12, 5, 1), CFrame.new(o + V(-26, 4, -12)), SAND, M.Sandstone)
	box(f, V(0.8, 4, 0.8), CFrame.new(o + V(-26, 2, -12)), SAND_DARK, M.Sandstone)
	label(gs, "🕌 TAJ MAHAL\nOne of the New Seven Wonders of the World — walk through the great gate!", 4, C(255, 225, 150), 22, 4)

	---------------- the garden: long pools, fountains, cypress trees and flower beds ----------------
	local gz1, gz2 = -44, -172
	local glen, gmid = gz1 - gz2, (gz1 + gz2) / 2
	for _, x in ipairs({ -11, 11 }) do
		box(f, V(7, 0.3, glen), CFrame.new(o + V(x, LIFT + 0.05, gmid)), SAND, M.Sandstone, nc)
	end
	box(f, V(190, 0.3, 7), CFrame.new(o + V(0, LIFT + 0.05, -90)), SAND, M.Sandstone, nc)
	box(f, V(190, 0.3, 7), CFrame.new(o + V(0, LIFT + 0.05, -130)), SAND, M.Sandstone, nc)
	-- low marble-edged pools (low enough to step over), so the water mirrors the sky
	local water = { Reflectance = 0.5, Transparency = 0.05, CanCollide = false }
	mb(V(9, 0.5, glen), CFrame.new(o + V(0, 0.25, gmid)))
	box(f, V(6.6, 0.2, glen - 1), CFrame.new(o + V(0, 0.52, gmid)), C(60, 130, 155), M.Glass, water)
	for _, sx in ipairs({ -1, 1 }) do
		mb(V(78, 0.5, 9), CFrame.new(o + V(sx * 54, 0.25, -110)))
		box(f, V(77, 0.2, 6.6), CFrame.new(o + V(sx * 54, 0.52, -110)), C(60, 130, 155), M.Glass, water)
	end
	for _, zz in ipairs({ -90, -130 }) do
		mb(V(10, 0.8, 6), CFrame.new(o + V(0, 0.4, zz))) -- little footbridges over the long pool
	end
	mb(V(26, 0.8, 26), CFrame.new(o + V(0, 0.4, -110)))
	box(f, V(18, 0.2, 18), CFrame.new(o + V(0, 0.82, -110)), C(60, 130, 155), M.Glass, water)
	vcyl(f, 2, 3, o + V(0, 1.8, -110), WHITE, MARBLE)
	local fountain = Lands.blob(f, V(3.4, 1.4, 3.4), CFrame.new(o + V(0, 3.0, -110)), WHITE, MARBLE, nc)
	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(C(220, 240, 255))
	pe.Size = NumberSequence.new(0.5, 0.1)
	pe.Transparency = NumberSequence.new(0.2, 1)
	pe.Speed = NumberRange.new(12, 15)
	pe.SpreadAngle = Vector2.new(8, 8)
	pe.Acceleration = V(0, -30, 0)
	pe.Lifetime = NumberRange.new(0.9, 1.1)
	pe.Rate = 60
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Parent = fountain
	for zz = gz2 + 6, gz1 - 6, 8 do
		if math.abs(zz + 110) > 14 then
			vcyl(f, 2.6, 0.35, o + V(0, 1.8, zz), C(225, 242, 255), M.Glass, { Transparency = 0.45, CanCollide = false })
			ball(f, 0.7, o + V(0, 3.2, zz), C(235, 248, 255), M.Glass, { Transparency = 0.4, CanCollide = false })
		end
	end
	local function cypress(p)
		vcyl(f, 2, 0.8, p + V(0, 1, 0), C(90, 70, 50), M.Wood)
		Lands.blob(f, V(3.6, 14, 3.6), CFrame.new(p + V(0, 8.5, 0)), C(34, 84, 44), M.LeafyGrass, nc)
		Lands.blob(f, V(2.4, 6, 2.4), CFrame.new(p + V(0, 15, 0)), C(44, 96, 50), M.LeafyGrass, nc)
	end
	for zz = gz2 + 4, gz1 - 4, 10 do
		if math.abs(zz + 110) > 12 then
			for _, x in ipairs({ -17, 17 }) do
				cypress(o + V(x, 0, zz))
			end
		end
	end
	local flowers = { C(230, 40, 60), C(255, 150, 20), C(255, 215, 40), C(240, 90, 170), C(150, 60, 200) }
	for _, x in ipairs({ -45, -75, 45, 75 }) do
		for _, zz in ipairs({ -62, -152 }) do
			box(f, V(5, 0.5, 30), CFrame.new(o + V(x, LIFT + 0.25, zz)), C(80, 120, 50), M.Grass, nc)
			for k = -3, 3 do
				Lands.blob(f, V(1.6, 1, 1.6), CFrame.new(o + V(x + rng:NextNumber(-1.2, 1.2), LIFT + 0.8, zz + k * 4.4)), pick(flowers), M.Fabric, nc)
			end
		end
	end
	for _, x in ipairs({ -90, 90 }) do
		for zz = -55, -165, -22 do
			local bloom = (zz / 22) % 2 == 0
			tree(f, o + V(x, 0, zz), bloom and C(220, 105, 160) or C(60, 120, 55), 14)
		end
	end
	---------------- red sandstone walls round the whole garden (you come in through the Great Gate) ----------------
	local WALL_H = 9
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(2, WALL_H, 318), CFrame.new(o + V(sx * 96, WALL_H / 2, -191)), SAND, M.Sandstone)
		box(f, V(2.4, 0.6, 318), CFrame.new(o + V(sx * 96, WALL_H - 1.4, -191)), WHITE, MARBLE, nc)
		box(f, V(63, WALL_H, 2), CFrame.new(o + V(sx * 65.5, WALL_H / 2, -32)), SAND, M.Sandstone)
		for zz = -36, -346, -6 do
			box(f, V(2, 1.4, 2.6), CFrame.new(o + V(sx * 96, WALL_H + 0.7, zz)), SAND, M.Sandstone)
		end
		for x = 38, 92, 6 do
			box(f, V(2.6, 1.4, 2), CFrame.new(o + V(sx * x, WALL_H + 0.7, -32)), SAND, M.Sandstone)
		end
		-- octagonal corner tower by the gate
		local tp = o + V(sx * 96, 0, -32)
		vcyl(f, WALL_H + 6, 8, tp + V(0, (WALL_H + 6) / 2, 0), SAND, M.Sandstone)
		chhatri(tp + V(0, WALL_H + 6, 0), 0.45)
		-- a row of arched niches on the inside of the side walls
		local wcf = CFrame.lookAt(o + V(sx * 95, 0, -191), o + V(0, 0, -191))
		for k = -12, 12 do
			archNiche(wcf * CFrame.new(k * 12, 1, 0), 6, 4, 6.5, SAND_DARK, M.Sandstone, WHITE, 0.3)
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, zz in ipairs({ -96, -124 }) do
			mb(V(2, 1.2, 6), CFrame.new(o + V(sx * 6.5, 0.6, zz)))
		end
	end

	---------------- tourists everywhere ----------------
	local function P(x, y, zz)
		return o + V(x, y, zz)
	end
	local loops = {
		{ P(-11, 0, -48), P(-11, 0, -168), P(11, 0, -168), P(11, 0, -48) },
		{ P(11, 0, -168), P(11, 0, -48), P(-11, 0, -48), P(-11, 0, -168) },
		{ P(-11, 0, -100), P(-11, 0, -48), P(11, 0, -48), P(11, 0, -160) },
		{ P(11, 0, -120), P(11, 0, -168), P(-11, 0, -168), P(-11, 0, -60) },
		{ P(-85, 0, -90), P(85, 0, -90) },
		{ P(85, 0, -130), P(-85, 0, -130) },
		{ P(-30, 0, -47), P(-11, 0, -52), P(-11, 0, -150), P(-30, 0, -165) },
	}
	for _, path in ipairs(loops) do
		addPerson({ zone = z.id, path = path, minY = o.Y - 5 })
	end
	-- on the plinth, round the tomb
	local ring = { Mc + V(0, 0, 40), Mc + V(40, 0, 40), Mc + V(40, 0, -40), Mc + V(-40, 0, -40), Mc + V(-40, 0, 40) }
	for k = 1, 4 do
		local path = {}
		for i = 1, #ring do
			path[i] = ring[(i + k - 2) % #ring + 1]
		end
		addPerson({ zone = z.id, path = path, minY = o.Y + 4 })
	end
	-- up the stairs, into the tomb, round the screen and out again
	addPerson({ zone = z.id, path = { P(-7, 0, -165), P(-6, 0, -173), P(-5, 7.5, -190), Mc + V(0, 0, 36), Mc + V(0, 0, 18), Mc + V(16, 0, 8), Mc + V(16, 0, -12), Mc + V(-16, 0, -12), Mc + V(-16, 0, 8), Mc + V(0, 0, 18), Mc + V(0, 0, 36), P(5, 7.5, -190), P(7, 0, -173) }, minY = o.Y - 5 })
	local inside = { Mc + V(0, 0, 17), Mc + V(15, 0, 9), Mc + V(15, 0, -11), Mc + V(0, 0, -17), Mc + V(-15, 0, -11), Mc + V(-15, 0, 9) }
	for k = 1, 3 do
		local path = {}
		for i = 1, #inside do
			path[i] = inside[(i + k * 2 - 2) % #inside + 1]
		end
		addPerson({ zone = z.id, path = path, minY = o.Y + 4 })
	end
	-- people taking photos of the Taj from the fountain platform, by the gate and inside
	for i, x in ipairs({ -8, -3, 3, 8 }) do
		addPerson({ zone = z.id, cf = CFrame.lookAt(P(x, 1.2, -99), Mc + V(0, 20, 0)), wave = i == 2, photographer = i == 3 })
	end
	for i, x in ipairs({ -20, -12, 12 }) do
		addPerson({ zone = z.id, cf = CFrame.lookAt(P(x, 0.4, -50), Mc + V(0, 30, 0)), wave = i == 1 })
	end
	for k = 1, 3 do
		local ang = k * 2.1
		local p = Mc + V(math.sin(ang) * 13.5, 0.4, math.cos(ang) * 13.5)
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, Mc + V(0, 0.4, 0)) })
	end
	for i, x in ipairs({ -30, 30 }) do
		addPerson({ zone = z.id, cf = CFrame.lookAt(Mc + V(x, 0.4, 34), Mc + V(x * 0.5, 20, 0)), wave = i == 1 })
	end

	WB.taj = {
		inside = CFrame.lookAt(Mc + V(0, 3, 20), Mc + V(0, 3, 0)),
		photo = P(0, 0, -96),
		gate = P(0, 0, -8),
	}
end

---------------- 🌊 THE YAMUNA: the river that flows right behind the Taj Mahal ----------------
-- (water from z -352 to -480 across all of Agra; ghats with steps, boats, sandbars with egrets, and the
-- Moonlight Garden on the far bank, where people go to see the Taj across the water)
function Lands.yamuna(z, f)
	local o = z.origin
	local SAND, SAND_DARK, WHITE, GOLD = C(176, 84, 56), C(120, 52, 36), C(246, 243, 236), C(222, 178, 64)
	local stone = C(196, 170, 140)
	local nc = { CanCollide = false }
	-- the far bank: green fields and gardens instead of grey pavement
	fillRect(z, -1450, -1450, 1450, -480, M.Grass)
	-- the Taj's riverside terrace and its red sandstone wall dropping into the water
	box(f, V(194, 1.5, 40), CFrame.new(o + V(0, 0.75, -332)), SAND, M.Sandstone)
	box(f, V(198, 12, 3), CFrame.new(o + V(0, -4.5, -353.5)), SAND, M.Sandstone)
	box(f, V(198, 1.4, 1.2), CFrame.new(o + V(0, 2.2, -352.6)), WHITE, M.Marble)
	for x = -96, 96, 6 do
		box(f, V(2.4, 1.2, 1.2), CFrame.new(o + V(x, 3.5, -352.6)), SAND, M.Sandstone)
	end
	-- octagonal towers on both corners of the river wall
	for _, sx in ipairs({ -1, 1 }) do
		local tp = o + V(sx * 95, 0, -354)
		vcyl(f, 22, 11, tp + V(0, 2, 0), SAND, M.Sandstone)
		for y = 4, 12, 4 do
			vcyl(f, 0.5, 11.2, tp + V(0, y, 0), WHITE, M.Marble)
		end
		for k = 0, 5 do
			local a = k * math.pi / 3
			vcyl(f, 4, 0.7, tp + V(math.sin(a) * 4.4, 15, math.cos(a) * 4.4), WHITE, M.Marble)
		end
		vcyl(f, 0.8, 11.5, tp + V(0, 17.4, 0), WHITE, M.Marble)
		ball(f, 8, tp + V(0, 18.8, 0), WHITE, M.Marble, { Reflectance = 0.04 })
		vcyl(f, 2.4, 0.4, tp + V(0, 24, 0), GOLD, M.Metal, { Reflectance = 0.3 })
	end
	local riv = sign(f, "यमुना  THE YAMUNA RIVER", CFrame.lookAt(o + V(-30, 5.5, -350.5), o + V(-30, 5.5, -340)), V(26, 3.4, 0.4), C(120, 30, 30), C(255, 220, 130))
	riv.CanCollide = false
	local info = box(f, V(5, 3.4, 0.6), CFrame.new(o + V(30, 3.4, -348)), SAND, M.Sandstone)
	label(info, "🌊 THE YAMUNA\nThe Taj Mahal was built right on its bank, so it could be seen from the river.\nAcross the water is the Moonlight Garden.", 3.2, C(255, 235, 180), 24, 4)
	-- riverside walk on both sides of the Taj, with railings and lamps
	for _, sx in ipairs({ -1, 1 }) do
		local cx = sx * 330
		box(f, V(440, 0.3, 9), CFrame.new(o + V(cx, LIFT + 0.05, -347)), stone, M.Sandstone, nc)
		-- (open where the ghat steps go down to the water)
		for x = cx - 215, cx + 203, 12 do
			if math.abs(math.abs(x) - 300) > 22 and math.abs(math.abs(x + 12) - 300) > 22 and math.abs(x + 160) > 8 and math.abs(x + 172) > 8 then
				box(f, V(0.6, 3, 0.6), CFrame.new(o + V(x, 1.5, -351.2)), SAND, M.Sandstone)
				box(f, V(12, 0.5, 0.7), CFrame.new(o + V(x + 6, 3, -351.2)), SAND, M.Sandstone)
			end
		end
		for x = cx - 200, cx + 200, 50 do
			streetLamp(f, o + V(x, 0, -344), V(0, 0, -1))
		end
	end
	-- GHATS: wide stone steps down into the river, with little domed pavilions and oil lamps
	for _, gx in ipairs({ -300, 300, -820, 820 }) do
		for k = 0, 7 do
			local y = -0.4 - k * 0.55
			box(f, V(40, 1, 3), CFrame.new(o + V(gx, y, -352.5 - k * 3)), stone:Lerp(C(150, 130, 110), k / 10), M.Limestone)
		end
		for _, sx in ipairs({ -1, 1 }) do
			local pp = o + V(gx + sx * 22, 0, -349)
			for _, d in ipairs({ { -2.5, -2.5 }, { 2.5, -2.5 }, { -2.5, 2.5 }, { 2.5, 2.5 } }) do
				vcyl(f, 7, 0.8, pp + V(d[1], 3.5, d[2]), SAND, M.Sandstone)
			end
			box(f, V(7, 0.8, 7), CFrame.new(pp + V(0, 7.4, 0)), SAND, M.Sandstone)
			ball(f, 5.4, pp + V(0, 8.6, 0), WHITE, M.Marble)
			vcyl(f, 1.6, 0.3, pp + V(0, 11.6, 0), GOLD, M.Metal)
		end
		for k = -4, 4 do -- diyas (little oil lamps) on the steps
			local d = ball(f, 0.5, o + V(gx + k * 4, 0.35, -352.5), C(255, 170, 60), M.Neon, nc)
			d.CastShadow = false
		end
		-- wooden rowing boats tied up at the bottom
		for _, bx in ipairs({ -12, 10 }) do
			local bcf = CFrame.new(o + V(gx + bx, -0.1, -381)) * CFrame.Angles(0, math.rad(bx * 3), 0)
			box(f, V(4.2, 1.4, 13), bcf, C(110, 70, 40), M.WoodPlanks)
			box(f, V(3.4, 0.3, 12), bcf * CFrame.new(0, 0.6, 0), C(70, 45, 28), M.Wood, nc)
			box(f, V(4.2, 0.3, 0.8), bcf * CFrame.new(0, 0.8, -2), C(150, 100, 60), M.Wood, nc)
			box(f, V(4.2, 0.3, 0.8), bcf * CFrame.new(0, 0.8, 3), C(150, 100, 60), M.Wood, nc)
			box(f, V(0.6, 1.6, 2), bcf * CFrame.new(0, 0.3, -7), C(110, 70, 40), M.WoodPlanks)
		end
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(gx - 6, 0.5, -352.5), o + V(gx - 6, 0.5, -420)) })
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(gx + 8, -0.05, -355.5), o + V(gx, -0.05, -420)), wave = true })
	end
	-- sandbars in the river, with white egrets standing on them
	for _, sb in ipairs({ { -620, -436, 30 }, { 540, -428, 24 }, { 1150, -440, 34 } }) do
		Terrain:FillCylinder(CFrame.new(o + V(sb[1], -2, sb[2])), 4.6, sb[3], M.Sand)
		for k = 1, 3 do
			local ep = o + V(sb[1] + rng:NextNumber(-sb[3] * 0.5, sb[3] * 0.5), 0.6, sb[2] + rng:NextNumber(-6, 6))
			Lands.blob(f, V(0.9, 0.9, 1.8), CFrame.new(ep + V(0, 1.6, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), C(250, 250, 248), SMOOTH, nc)
			box(f, V(0.2, 1.4, 0.2), CFrame.new(ep + V(0, 2.4, 0)), C(250, 250, 248), SMOOTH, nc)
			box(f, V(0.15, 0.15, 0.7), CFrame.new(ep + V(0, 3.1, -0.3)), C(230, 180, 40), SMOOTH, nc)
			box(f, V(0.12, 1.3, 0.12), CFrame.new(ep + V(0, 0.7, 0)), C(40, 40, 40), SMOOTH, nc)
		end
	end
	-- THE FAR BANK: a riverside wall, the Moonlight Garden right opposite the Taj, fields and trees
	box(f, V(260, 3, 2), CFrame.new(o + V(0, 0.5, -481)), SAND, M.Sandstone)
	local mb = o + V(0, 0, -560)
	fillRect(z, -120, -620, 120, -490, M.LeafyGrass)
	box(f, V(8, 0.3, 120), CFrame.new(mb + V(0, LIFT + 0.05, 0)), SAND, M.Sandstone, nc)
	box(f, V(200, 0.3, 8), CFrame.new(mb + V(0, LIFT + 0.05, 0)), SAND, M.Sandstone, nc)
	vcyl(f, 1, 22, mb + V(0, 0.5, 0), WHITE, M.Marble)
	vcyl(f, 0.3, 18, mb + V(0, 1.05, 0), C(60, 120, 140), M.Glass, { Reflectance = 0.4 })
	local flowers = { C(230, 40, 60), C(255, 150, 20), C(255, 215, 40), C(240, 90, 170) }
	for _, q in ipairs({ { -55, -30 }, { 55, -30 }, { -55, 30 }, { 55, 30 } }) do
		box(f, V(70, 0.5, 40), CFrame.new(mb + V(q[1], LIFT + 0.25, q[2])), C(80, 130, 55), M.Grass, nc)
		for k = 1, 8 do
			Lands.blob(f, V(2.4, 1.4, 2.4), CFrame.new(mb + V(q[1] + rng:NextNumber(-30, 30), LIFT + 1, q[2] + rng:NextNumber(-16, 16))), pick(flowers), M.Fabric, nc)
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		local tp = o + V(sx * 118, 0, -486)
		vcyl(f, 14, 9, tp + V(0, 7, 0), SAND, M.Sandstone)
		ball(f, 7, tp + V(0, 15, 0), C(230, 225, 215), M.Marble)
	end
	local mbs = sign(f, "🌙 MEHTAB BAGH — the Moonlight Garden", CFrame.lookAt(o + V(0, 6, -484), o + V(0, 6, -300)), V(30, 3.4, 0.4), C(30, 60, 40), C(255, 235, 170))
	mbs.CanCollide = false
	for x = -1400, 1400, 70 do
		if math.abs(x) > 130 and math.abs(x + 160) > 40 then
			local zz = -500 - rng:NextNumber(0, 40)
			if rng:NextNumber() < 0.35 then
				palm(f, o + V(x + rng:NextNumber(-15, 15), 0, zz))
			else
				tree(f, o + V(x + rng:NextNumber(-15, 15), 0, zz), C(60, 115, 50):Lerp(C(110, 150, 60), rng:NextNumber()), rng:NextNumber(14, 22))
			end
		end
	end
	-- yellow mustard fields and green crops further back, and a little village
	for _ = 1, 14 do
		local x, zz = rng:NextNumber(-1300, 1300), rng:NextNumber(-1100, -620)
		if math.abs(x) > 150 then
			local col = rng:NextNumber() < 0.5 and C(225, 200, 40) or C(110, 160, 60)
			box(f, V(rng:NextNumber(90, 180), 0.6, rng:NextNumber(60, 120)), CFrame.new(o + V(x, LIFT + 0.3, zz)) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), col, M.Grass, nc)
		end
	end
	for k = 1, 9 do
		local hx, hz = -760 + (k % 3) * 22 + rng:NextNumber(-4, 4), -560 - math.floor(k / 3) * 20
		box(f, V(10, 6, 8), CFrame.new(o + V(hx, 3, hz)), C(200, 160, 120), M.Brick)
		wedge(f, V(11, 3, 5), CFrame.new(o + V(hx, 7.5, hz - 2)) * CFrame.Angles(0, math.pi, 0), C(150, 100, 60), M.Wood)
		wedge(f, V(11, 3, 5), CFrame.new(o + V(hx, 7.5, hz + 2)), C(150, 100, 60), M.Wood)
	end
	-- 🌉 A FOOTBRIDGE over the Yamuna (just west of the Taj) to the Moonlight Garden
	do
		local BX, Z0, Z1, RISE, N = -160, -342, -496, 20, 20
		local deckC, railC = C(190, 110, 80), C(160, 80, 56)
		local pts = {}
		for i = 0, N do
			local t = i / N
			pts[i] = o + V(BX, 0.4 + math.sin(t * math.pi) * RISE, Z0 + (Z1 - Z0) * t)
		end
		for i = 0, N - 1 do
			local A, B = pts[i], pts[i + 1]
			local cf = CFrame.lookAt((A + B) / 2, B)
			local len = (B - A).Magnitude + 0.3
			box(f, V(10, 1, len), cf, deckC, M.Sandstone)
			box(f, V(8, 3, len), cf * CFrame.new(0, -2, 0), SAND_DARK, M.Sandstone, nc)
			for _, sx in ipairs({ -1, 1 }) do
				box(f, V(0.6, 2.2, len), cf * CFrame.new(sx * 4.9, 1.6, 0), railC, M.Sandstone)
				box(f, V(0.9, 0.4, len), cf * CFrame.new(sx * 4.9, 2.8, 0), WHITE, M.Marble, nc)
			end
			if i % 3 == 0 and i > 0 then
				for _, sx in ipairs({ -1, 1 }) do
					vcyl(f, 3.4, 1, A + V(sx * 4.9, 2.2, 0), railC, M.Sandstone)
					ball(f, 1.3, A + V(sx * 4.9, 4.2, 0), WHITE, M.Marble, nc)
				end
			end
		end
		-- stone piers standing in the river (the boats sail through the big middle arch)
		for _, t in ipairs({ 0.2, 0.8 }) do
			local p = o + V(BX, 0, Z0 + (Z1 - Z0) * t)
			local top = 0.4 + math.sin(t * math.pi) * RISE - 1.5
			box(f, V(7, top + 40, 9), CFrame.new(p + V(0, (top - 40) / 2, 0)), SAND_DARK, M.Sandstone)
		end
		-- gateway posts with lanterns at both ends
		for _, e in ipairs({ { Z0 + 3, 1 }, { Z1 - 3, -1 } }) do
			for _, sx in ipairs({ -1, 1 }) do
				local gp = o + V(BX + sx * 6.5, 0, e[1])
				vcyl(f, 9, 2.2, gp + V(0, 4.5, 0), SAND, M.Sandstone)
				ball(f, 2.4, gp + V(0, 9.8, 0), WHITE, M.Marble)
				local lan = ball(f, 1.2, gp + V(0, 11.4, 0), C(255, 190, 90), M.Neon, nc)
				local pl = Instance.new("PointLight")
				pl.Color, pl.Range, pl.Brightness = C(255, 200, 130), 18, 0.8
				pl.Parent = lan
			end
		end
		local bs = sign(f, "🌉 To MEHTAB BAGH — the Moonlight Garden", CFrame.lookAt(o + V(BX, 13, Z0 + 3), o + V(BX, 13, Z0 + 20)), V(13, 2.2, 0.4), C(120, 30, 30), C(255, 225, 150))
		bs.CanCollide = false
		box(f, V(13, 0.6, 0.6), CFrame.new(o + V(BX, 11.6, Z0 + 3)), SAND, M.Sandstone)
		-- path from the far end of the bridge into the garden
		box(f, V(166, 0.3, 7), CFrame.new(o + V(BX / 2 - 3, LIFT + 0.05, -500)), SAND, M.Sandstone, nc)
		addPerson({ zone = z.id, path = { o + V(BX - 2, 0, -336), o + V(BX - 2, 0, -502), o + V(-10, 0, -502), o + V(-10, 0, -560) }, minY = o.Y - 5 })
		addPerson({ zone = z.id, path = { o + V(10, 0, -560), o + V(10, 0, -498), o + V(BX + 2, 0, -498), o + V(BX + 2, 0, -336) }, minY = o.Y - 5 })
	end
	-- boats on the river
	seaTraffic(z, {
		{ "river", V(-1400, 0, -418), V(1400, 0, -418), 3 },
		{ "sail", V(1350, 0, -400), V(-1350, 0, -400), 3, { sail = C(240, 228, 205), lateen = true, len = 12, mast = 10 } },
		{ "sail", V(-1300, 0, -440), V(1300, 0, -440), 2, { sail = C(220, 120, 60), lateen = true, len = 11, mast = 9 } },
	})
	-- people strolling along the river
	addPerson({ zone = z.id, path = { o + V(-540, 0, -347), o + V(-120, 0, -347) }, minY = o.Y - 5 })
	addPerson({ zone = z.id, path = { o + V(120, 0, -347), o + V(540, 0, -347) }, minY = o.Y - 5 })
	addPerson({ zone = z.id, path = { o + V(-85, 1.5, -340), o + V(85, 1.5, -340) }, minY = o.Y - 5 })
	for i, x in ipairs({ -12, 6 }) do
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(x, 1.9, -349), o + V(x, 1.9, -480)), photographer = i == 2 })
	end
end

---------------- 🌊 THE ATLANTIC OCEAN: New York's east side opens onto the ocean ----------------
-- sandy beach with a wooden boardwalk, lifeguard towers, umbrellas and a lighthouse
function WB.atlanticCoast(z, f)
	local o = z.origin
	local nc = { CanCollide = false }
	waterRect(z, 700, -344, 1450, 1450, { "x1" })
	fillRect(z, 600, -344, 700, 1450, M.Sand)
	local wood, woodDark = C(150, 115, 80), C(110, 82, 58)
	-- the boardwalk
	for zz = -330, 1270, 200 do
		box(f, V(16, 1, 200), CFrame.new(o + V(626, 0.6, zz + 100)), wood, M.WoodPlanks)
	end
	for zz = -330, 1470, 20 do
		box(f, V(0.6, 3, 0.6), CFrame.new(o + V(634.5, 2.6, zz)), woodDark, M.Wood)
	end
	for zz = -330, 1270, 200 do
		box(f, V(0.5, 0.5, 200), CFrame.new(o + V(634.5, 3.9, zz + 100)), woodDark, M.Wood)
	end
	for zz = -300, 1400, 80 do
		streetLamp(f, o + V(619, 1.1, zz), V(1, 0, 0))
	end
	-- beach umbrellas, towels and lifeguard towers
	local cols = { C(230, 60, 60), C(250, 200, 40), C(40, 140, 220), C(40, 170, 110), C(240, 120, 180), C(255, 140, 30) }
	for _ = 1, 30 do
		local p = o + V(rng:NextNumber(648, 692), 0, rng:NextNumber(-300, 1350))
		local col = pick(cols)
		vcyl(f, 7, 0.3, p + V(0, 3.5, 0), C(235, 235, 235), M.Metal)
		vcyl(f, 0.6, 8, p + V(0, 7, 0), col, M.Fabric, nc)
		ball(f, 0.8, p + V(0, 7.4, 0), C(255, 255, 255), SMOOTH, nc)
		box(f, V(3, 0.15, 6), CFrame.new(p + V(2.6, 0.5, 1)) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0), pick(cols), M.Fabric, nc)
	end
	for _, zz in ipairs({ 0, 500, 1000 }) do
		local p = o + V(688, 0, zz)
		for _, d in ipairs({ { -2, -2 }, { 2, -2 }, { -2, 2 }, { 2, 2 } }) do
			box(f, V(0.6, 8, 0.6), CFrame.new(p + V(d[1], 4, d[2])), C(240, 240, 240), M.Wood)
		end
		box(f, V(6, 0.6, 6), CFrame.new(p + V(0, 8.3, 0)), C(240, 240, 240), M.Wood)
		box(f, V(5, 4, 5), CFrame.new(p + V(0, 10.6, 0)), C(220, 40, 40), M.Wood)
		box(f, V(6.4, 0.5, 6.4), CFrame.new(p + V(0, 12.8, 0)), C(240, 240, 240), M.Wood)
		box(f, V(0.2, 5, 0.2), CFrame.new(p + V(2.8, 15.5, 2.8)), C(80, 80, 80), M.Metal)
		box(f, V(0.1, 1.4, 2.2), CFrame.new(p + V(2.8, 17.2, 3.9)), C(230, 40, 40), M.Fabric, nc)
		box(f, V(0.6, 9, 3), CFrame.new(p + V(-4, 4, -2)) * CFrame.Angles(0, 0, math.rad(-35)), C(240, 240, 240), M.Wood) -- ladder
	end
	-- a lighthouse on a rock where the harbour meets the open ocean
	local L = o + V(770, 0, -430)
	Terrain:FillCylinder(CFrame.new(L + V(0, -12, 0)), 28, 26, M.Rock)
	local bands = 8
	for i = 0, bands - 1 do
		local d = 13 - i * 0.5
		vcyl(f, 6, d, L + V(0, 2 + i * 6 + 3, 0), i % 2 == 0 and C(240, 240, 240) or C(200, 35, 35), M.Concrete)
	end
	local top = L + V(0, 2 + bands * 6, 0)
	vcyl(f, 1, 14, top + V(0, 0.5, 0), C(40, 40, 45), M.Metal)
	for k = 0, 11 do
		local a = k * math.pi / 6
		box(f, V(0.3, 2.4, 0.3), CFrame.new(top + V(math.sin(a) * 6.6, 2.2, math.cos(a) * 6.6)), C(40, 40, 45), M.Metal, nc)
	end
	vcyl(f, 6, 7.6, top + V(0, 4, 0), C(200, 230, 255), M.Glass, { Transparency = 0.5 })
	local lamp = ball(f, 4, top + V(0, 4, 0), C(255, 240, 170), M.Neon, nc)
	local pl = Instance.new("PointLight")
	pl.Color, pl.Range, pl.Brightness = C(255, 240, 190), 50, 2
	pl.Parent = lamp
	ball(f, 8, top + V(0, 7.6, 0), C(40, 40, 45), M.Metal)
	vcyl(f, 3, 0.5, top + V(0, 12.5, 0), C(40, 40, 45), M.Metal)
	local s1 = sign(f, "🌊 THE ATLANTIC OCEAN\nNext stop that way: Europe — about 5,500 km!", CFrame.lookAt(o + V(612, 6, -200), o + V(500, 6, -200)), V(22, 6, 0.5), C(20, 50, 90), C(255, 255, 255))
	s1.CanCollide = false
	box(f, V(0.6, 6, 0.6), CFrame.new(o + V(612, 3, -205)), C(80, 80, 80), M.Metal)
	box(f, V(0.6, 6, 0.6), CFrame.new(o + V(612, 3, -195)), C(80, 80, 80), M.Metal)
	-- ships out on the open ocean
	seaTraffic(z, {
		{ "cargo", V(1220, 0, 1350), V(1220, 0, -1300), 6 },
		{ "sail", V(860, 0, 900), V(980, 0, -150), 4 },
		{ "sail", V(1000, 0, -100), V(880, 0, 1100), 3 },
		{ "cruise", V(1330, 0, -1300), V(1330, 0, 1350), 5 },
	})
	-- beach people
	addPerson({ zone = z.id, path = { o + V(624, 1.1, -320), o + V(624, 1.1, 1250) }, minY = o.Y - 5 })
	addPerson({ zone = z.id, path = { o + V(628, 1.1, 1250), o + V(628, 1.1, -320) }, minY = o.Y - 5 })
	addPerson({ zone = z.id, path = { o + V(672, 0, 100), o + V(672, 0, 700), o + V(690, 0, 700), o + V(690, 0, 100) }, minY = o.Y - 5 })
	for i = 1, 5 do
		addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(694, 0.4, -100 + i * 120), o + V(900, 0.4, -100 + i * 120)), wave = i % 2 == 0 })
	end
end

-- colourful saris for some of the visitors in Agra
function WB.sareeDress(model)
	local cols = { C(220, 30, 80), C(255, 140, 0), C(250, 200, 30), C(30, 150, 120), C(120, 40, 170), C(230, 60, 40), C(40, 90, 200) }
	local main = cols[rng:NextInteger(1, #cols)]
	local border = C(225, 180, 60)
	attach(model, "LowerTorso", V(2.1, 2.8, 1.2), CFrame.new(0, -1.5, 0), main, M.Fabric)
	attach(model, "LowerTorso", V(2.12, 0.3, 1.22), CFrame.new(0, -2.75, 0), border, M.Fabric)
	attach(model, "UpperTorso", V(2.05, 2.05, 1.1), CFrame.new(0, 0, 0), main:Lerp(C(255, 255, 255), 0.15), M.Fabric)
	attach(model, "UpperTorso", V(0.7, 2.6, 1.15), CFrame.new(0.3, 0, 0) * CFrame.Angles(0, 0, math.rad(30)), main, M.Fabric) -- the pallu over the shoulder
end

---------------- 🤼 MEGA SLAM ARENA (New York): an indoor wrestling arena with a ring, entrance stage, giant screen and a packed crowd ----------------
-- (made-up show and wrestlers; the show itself plays on each visitor's screen — see Wrestling.lua)
function Lands.wrestleArena(z, cf)
	local af = folder("MegaSlamArena", z.folder)
	local B = cf * CFrame.new(0, 0.5, 0) -- floor level
	local function at(x, y, zz)
		return B * CFrame.new(x, y, zz)
	end
	local function P(x, y, zz)
		return (B * CFrame.new(x, y, zz)).Position
	end
	local nc = { CanCollide = false }
	local dark, steel = C(24, 24, 30), C(70, 72, 80)
	local HW, HD, HH = 75, 65, 46
	local RZ = -8 -- ring centre (local z)

	-- the building
	box(af, V(HW * 2, 1, HD * 2), at(0, -0.5, 0), C(26, 26, 32), M.Concrete)
	for _, sx in ipairs({ -1, 1 }) do
		box(af, V(2, HH, HD * 2), at(sx * HW, HH / 2, 0), dark, M.Metal)
		box(af, V(HW - 7, HH, 2), at(sx * (7 + (HW - 7) / 2), HH / 2, -HD), dark, M.Metal)
	end
	box(af, V(HW * 2, HH, 2), at(0, HH / 2, HD), dark, M.Metal)
	box(af, V(14, HH - 16, 2), at(0, 16 + (HH - 16) / 2, -HD), dark, M.Metal)
	box(af, V(HW * 2 + 2, 2, HD * 2 + 2), at(0, HH + 1, 0), C(35, 35, 42), M.Metal)
	-- outside: glowing LED bands, the big sign, marquee and posters
	for _, b in ipairs({ { V(HW * 2 + 2.4, 1.6, 0.3), V(0, HH - 4, -HD - 1.15) }, { V(HW * 2 + 2.4, 1.6, 0.3), V(0, HH - 4, HD + 1.15) }, { V(0.3, 1.6, HD * 2 + 2.4), V(HW + 1.15, HH - 4, 0) }, { V(0.3, 1.6, HD * 2 + 2.4), V(-HW - 1.15, HH - 4, 0) } }) do
		box(af, b[1], at(b[2].X, b[2].Y, b[2].Z), C(40, 130, 255), M.Neon, nc)
		box(af, b[1], at(b[2].X, 6, b[2].Z), C(230, 40, 60), M.Neon, nc)
	end
	sign(af, "MEGA SLAM ARENA", at(0, 30, -HD - 1.4), V(76, 11, 1), C(10, 10, 14), C(255, 200, 40))
	sign(af, "LIVE TONIGHT: THE PHANTOM vs BLAZE THUNDER", at(0, 21.5, -HD - 1.4), V(64, 3.6, 0.6), C(200, 30, 30), C(255, 255, 255))
	sign(af, "🌑 THE PHANTOM", at(-44, 13, -HD - 1.4), V(22, 16, 0.5), C(50, 20, 90), C(220, 200, 255))
	sign(af, "⚡ BLAZE THUNDER", at(44, 13, -HD - 1.4), V(22, 16, 0.5), C(220, 100, 20), C(255, 255, 255))
	box(af, V(22, 1, 10), at(0, 17, -HD - 5), C(30, 30, 36), M.Metal) -- canopy over the doors
	for _, sx in ipairs({ -1, 1 }) do
		box(af, V(0.8, 17, 0.8), at(sx * 10.5, 8.5, -HD - 9.5), steel, M.Metal)
	end
	local booth = box(af, V(6, 4, 3), at(-16, 2, -HD - 8), C(200, 30, 30), M.Metal)
	box(af, V(5, 1, 0.3), at(-16, 4.8, -HD - 9.6), C(255, 210, 60), M.Neon)
	label(booth, "🎟️ MEGA SLAM LIVE\nWatch the big match from a ringside seat!", 6, C(255, 220, 120), 18, 3.5)
	prompt(booth, "Watch MEGA SLAM LIVE 🤼", "Ringside seat — free", "wrestleShow", nil, 0.3)

	-- THE RING: apron with the show's name, canvas, posts with padded turnbuckles, red/white/blue ropes
	local base = box(af, V(24, 4, 24), at(0, 2, RZ), C(18, 18, 22), M.Fabric)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }) do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.CanvasSize = Vector2.new(480, 80)
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = "MEGA SLAM"
		t.TextScaled = true
		t.Font = Enum.Font.GothamBlack
		t.TextColor3 = C(255, 200, 40)
		t.Parent = sg
		sg.Parent = base
	end
	local mat = box(af, V(23, 0.3, 23), at(0, 4.15, RZ), C(236, 236, 240), M.Fabric)
	local msg = Instance.new("SurfaceGui")
	msg.Face = Enum.NormalId.Top
	msg.CanvasSize = Vector2.new(400, 400)
	local logo = Instance.new("TextLabel")
	logo.Size = UDim2.fromScale(0.8, 0.3)
	logo.Position = UDim2.fromScale(0.1, 0.35)
	logo.BackgroundTransparency = 1
	logo.Text = "MEGA SLAM"
	logo.TextScaled = true
	logo.Font = Enum.Font.GothamBlack
	logo.TextColor3 = C(200, 40, 50)
	logo.TextTransparency = 0.45
	logo.Parent = msg
	msg.Parent = mat
	local pads = { C(220, 30, 40), C(30, 70, 200), C(220, 30, 40), C(30, 70, 200) }
	local k = 0
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			k += 1
			vcyl(af, 9, 0.7, P(sx * 11.3, 8.5, RZ + sz * 11.3), steel, M.Metal)
			for _, y in ipairs({ 5.6, 7.1, 8.6 }) do
				box(af, V(1.1, 1.2, 1.1), at(sx * 11, y, RZ + sz * 11), pads[k], M.Fabric)
			end
		end
	end
	for i, y in ipairs({ 5.6, 7.1, 8.6 }) do
		local col = ({ C(220, 30, 40), C(245, 245, 245), C(30, 70, 200) })[i]
		for _, sd in ipairs({ -1, 1 }) do
			box(af, V(22, 0.28, 0.28), at(0, y, RZ + sd * 11), col, SMOOTH)
			box(af, V(0.28, 0.28, 22), at(sd * 11, y, RZ), col, SMOOTH)
		end
	end
	for i = 0, 2 do -- steel steps on the ramp side
		box(af, V(4, 1.3 * (i + 1), 1.4), at(-8, 0.65 * (i + 1), RZ + 14.2 - i * 1.4), steel, M.DiamondPlate)
	end
	-- ringside barricade with an LED top, and the commentary table
	for _, b in ipairs({ { V(44, 3, 0.6), V(0, 1.5, -30) }, { V(0.6, 3, 44), V(-22, 1.5, -8) }, { V(0.6, 3, 44), V(22, 1.5, -8) } }) do
		box(af, b[1], at(b[2].X, b[2].Y, b[2].Z), C(20, 20, 26), M.Metal)
		box(af, b[1] * V(1, 0, 1) + V(0.1, 0.3, 0.1), at(b[2].X, 3.1, b[2].Z), C(40, 140, 255), M.Neon, nc)
	end
	box(af, V(10, 3, 3), at(-12, 1.5, -26), C(30, 30, 36), M.Metal)
	for x = -15, -9, 3 do
		box(af, V(2, 1.3, 0.2), at(x, 3.7, -26.3), C(20, 30, 50), M.Glass)
	end

	-- entrance ramp and stage with the giant screen
	box(af, V(10, 1, 11), at(0, 0.5, 9.5), C(30, 30, 36), M.Metal)
	local rampAng = math.atan2(5, 30)
	box(af, V(10, 0.8, 30.5), at(0, 3.3, 29) * CFrame.Angles(-rampAng, 0, 0), C(30, 30, 36), M.Metal)
	for _, zz in ipairs({ 20, 28, 36 }) do
		local h = 1 + (zz - 14) / 30 * 5
		box(af, V(9.6, h, 1), at(0, h / 2, zz), C(22, 22, 26), M.Metal)
	end
	for _, sx in ipairs({ -1, 1 }) do
		box(af, V(0.3, 0.4, 30.5), at(sx * 5, 3.75, 29) * CFrame.Angles(-rampAng, 0, 0), C(255, 200, 40), M.Neon, nc)
	end
	box(af, V(60, 6, 20), at(0, 3, 54), C(22, 22, 28), M.Metal)
	box(af, V(60, 0.5, 0.3), at(0, 5.8, 44), C(40, 140, 255), M.Neon, nc)
	local screen = box(af, V(56, 26, 1), at(0, 24, 63.4), C(5, 5, 8), M.SmoothPlastic)
	screen.Name = "MegaScreen"
	local ssg = Instance.new("SurfaceGui")
	ssg.Face = Enum.NormalId.Front
	ssg.CanvasSize = Vector2.new(560, 260)
	ssg.LightInfluence = 0
	local sbg = Instance.new("Frame")
	sbg.Size = UDim2.fromScale(1, 1)
	sbg.BackgroundColor3 = C(15, 10, 40)
	sbg.Parent = ssg
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(C(60, 20, 120), C(200, 30, 60))
	grad.Rotation = 30
	grad.Parent = sbg
	local st = Instance.new("TextLabel")
	st.Name = "Text"
	st.Size = UDim2.fromScale(0.9, 0.6)
	st.Position = UDim2.fromScale(0.05, 0.2)
	st.BackgroundTransparency = 1
	st.Text = "MEGA SLAM LIVE"
	st.TextScaled = true
	st.Font = Enum.Font.GothamBlack
	st.TextColor3 = C(255, 220, 80)
	st.Parent = sbg
	ssg.Parent = screen
	for _, sx in ipairs({ -1, 1 }) do
		box(af, V(10, 22, 0.6), at(sx * 36, 22, 63), C(60, 20, 120), M.Neon, nc)
		box(af, V(1.2, 40, 1.2), at(sx * 31, 26, 48), steel, M.Metal)
	end
	box(af, V(64, 1.2, 1.2), at(0, 40, 48), steel, M.Metal)
	-- pyro cannons on the stage edge
	for _, x in ipairs({ -24, -8, 8, 24 }) do
		local py = box(af, V(2, 1, 2), at(x, 6.5, 45.5), C(40, 40, 46), M.Metal)
		py.Name = "Pyro"
	end
	-- stage lights (aimed at the ramp) and the lighting rig over the ring
	local function lamp(name, pos, aim, color, bright, angle, range)
		local lp = box(af, V(1.4, 1.4, 1.8), CFrame.lookAt(pos, aim), C(30, 30, 34), M.Metal)
		lp.Name = name
		local sl = Instance.new("SpotLight")
		sl.Face = Enum.NormalId.Front
		sl.Color, sl.Brightness, sl.Angle, sl.Range, sl.Shadows = color, bright, angle, range, false
		sl.Parent = lp
		box(af, V(1.1, 1.1, 0.2), CFrame.lookAt(pos, aim) * CFrame.new(0, 0, -0.95), C(255, 250, 230), M.Neon, nc)
		return lp
	end
	for x = -25, 25, 10 do
		lamp("StageLight", P(x, 39, 48), P(x * 0.3, 2, 20), C(130, 90, 255), 3, 45, 60)
	end
	for _, sd in ipairs({ -1, 1 }) do
		box(af, V(36, 1, 1), at(0, 34, RZ + sd * 18), steel, M.Metal)
		box(af, V(1, 1, 36), at(sd * 18, 34, RZ), steel, M.Metal)
		for _, t in ipairs({ -12, 0, 12 }) do
			lamp("ArenaLight", P(t, 33, RZ + sd * 18), P(t * 0.3, 4, RZ), C(255, 246, 225), 4, 60, 60)
			lamp("ArenaLight", P(sd * 18, 33, RZ + t), P(0, 4, RZ + t * 0.3), C(255, 246, 225), 4, 60, 60)
		end
	end
	-- soft blue glow up in the roof so the crowd isn't pitch black
	for _, x in ipairs({ -45, 45 }) do
		for _, zz in ipairs({ -35, 25 }) do
			local g = box(af, V(1, 1, 1), at(x, 38, zz), C(0, 0, 0), SMOOTH, { Transparency = 1, CanCollide = false, CanQuery = false })
			local pl = Instance.new("PointLight")
			pl.Color, pl.Brightness, pl.Range = C(90, 120, 255), 1.2, 60
			pl.Parent = g
		end
	end

	-- seating bowl packed with fans (made-up signs), LED ribbon boards
	local fans = { C(230, 40, 40), C(40, 90, 220), C(250, 250, 250), C(20, 20, 24), C(250, 200, 30), C(120, 60, 200), C(40, 170, 80), C(255, 120, 20), C(20, 20, 24) }
	local skins = { C(255, 224, 189), C(241, 194, 125), C(224, 172, 105), C(198, 134, 66), C(141, 85, 36) }
	local cheers = { "LET'S GO!", "⚡ BLAZE!", "🌑 PHANTOM", "WOW!!", "10/10", "MEGA SLAM!", "I ❤️ NYC" }
	local function fan(pos, look, row)
		local col = fans[rng:NextInteger(1, #fans)]
		box(af, V(1.5, 2.2, 1), CFrame.lookAt(pos + V(0, 1.1, 0), look + V(0, 1.1, 0)), col, M.Fabric, nc)
		if row < 5 then
			ball(af, 1.15, pos + V(0, 2.75, 0), skins[rng:NextInteger(1, #skins)], SMOOTH, nc)
			if rng:NextNumber() < 0.06 then
				local sp = box(af, V(2.6, 1.6, 0.15), CFrame.lookAt(pos + V(0, 4.4, 0), look + V(0, 4.4, 0)), C(250, 250, 250), SMOOTH, nc)
				local g = Instance.new("SurfaceGui")
				g.Face = Enum.NormalId.Front
				g.CanvasSize = Vector2.new(160, 100)
				local t = Instance.new("TextLabel")
				t.Size = UDim2.fromScale(1, 1)
				t.BackgroundTransparency = 1
				t.Text = cheers[rng:NextInteger(1, #cheers)]
				t.TextScaled = true
				t.Font = Enum.Font.GothamBlack
				t.TextColor3 = C(200, 30, 40)
				t.Parent = g
				g.Parent = sp
			end
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		for i = 0, 13 do
			local x, h = sx * (28 + i * 3), 1.2 * (i + 1)
			box(af, V(3, h, 100), at(x, h / 2, -5), C(40, 40, 48), M.Concrete)
			for zz = -52, 42, 2.6 do
				if rng:NextNumber() < 0.68 then
					fan(P(x, h, zz), P(0, h, zz), i)
				end
			end
		end
		box(af, V(0.4, 1.4, 100), at(sx * 26.3, 0.9, -5), C(40, 140, 255), M.Neon, nc)
	end
	for i = 0, 8 do
		local zz, h = -(36 + i * 3), 1.2 * (i + 1)
		for _, sx in ipairs({ -1, 1 }) do
			box(af, V(22, h, 3), at(sx * 17, h / 2, zz), C(40, 40, 48), M.Concrete)
			for x = 7, 27, 2.6 do
				if not (i == 0 and sx == 1 and x < 13) and rng:NextNumber() < 0.68 then -- keep the VIP seat free
					fan(P(sx * x, h, zz), P(sx * x * 0.6, h, RZ), i)
				end
			end
		end
	end
	local vipSeat = B * CFrame.new(10, 1.2 + 3, -36)
	local inside = box(af, V(3, 3, 2), at(0, 1.5, -50), C(200, 30, 30), M.Metal)
	label(inside, "🎟️ Start the show", 3, C(255, 220, 120), 10, 2)
	prompt(inside, "Watch MEGA SLAM LIVE 🤼", "Ringside seat", "wrestleShow", nil, 0.3)

	WB.arena = {
		cf = B,
		folder = af,
		seat = CFrame.lookAt(vipSeat.Position, P(0, vipSeat.Position.Y - B.Position.Y, RZ)),
		entrance = P(0, 0, -HD - 14),
	}
	workspace:SetAttribute("ArenaCenter", P(0, 0, RZ))
end

---------------- SPACE: Moon ----------------
-- realistic Earth hanging in the black sky: oceans, continents, clouds, ice caps and a thin blue glow
-- EARTH seen from the Moon: deep blue oceans, recognisable continents (the Atlantic side faces you),
-- polar ice, swirling clouds, a thin glowing atmosphere and a dark night side
local function earth(parent, pos, d, viewer)
	local r = d / 2
	local nc = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
	local basis = CFrame.lookAt(pos, viewer or (pos + V(0, 0, 1)))
	local function dirAt(lat, lon)
		local la, lo = math.rad(lat), math.rad(lon)
		return basis:VectorToWorldSpace(V(math.cos(la) * math.sin(lo), math.sin(la), -math.cos(la) * math.cos(lo)))
	end
	-- a flat oval patch lying on the surface (w, h in degrees)
	local function patch(lat, lon, w, h, color, mat, lift, trans)
		local dir = dirAt(lat, lon)
		local up = dirAt(lat + 1, lon) - dir
		local sz = V(r * math.rad(w), r * math.rad(h), d * 0.02)
		local cf = CFrame.lookAt(pos + dir * (r + (lift or 0)), pos + dir * (r + 10), up)
		local p = box(parent, sz, cf, color, mat or SMOOTH, nc)
		if trans then
			p.Transparency = trans
		end
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
		return p
	end
	ball(parent, d, pos, C(18, 62, 150), SMOOTH, nc)
	ball(parent, d * 0.995, pos, C(10, 40, 110), SMOOTH, nc)
	local green, green2, dry, sandC, ice = C(62, 112, 48), C(84, 128, 58), C(140, 125, 70), C(196, 165, 112), C(240, 245, 255)
	-- longitude is counted from the middle of the Atlantic (real longitude + 25)
	local L = {
		-- Africa
		{ 22, 18, 52, 24, sandC }, { 8, 22, 40, 24, green2 }, { -6, 42, 28, 26, green }, { -22, 50, 22, 20, dry }, { 30, 25, 40, 10, sandC },
		-- Arabia
		{ 23, 70, 20, 14, sandC },
		-- Europe
		{ 48, 35, 34, 14, green2 }, { 60, 45, 20, 14, green }, { 40, 20, 14, 8, green2 }, { 54, 22, 6, 8, green }, -- the islands
		-- South America
		{ -6, -35, 34, 30, green }, { -22, -30, 24, 22, green2 }, { -38, -40, 12, 18, dry }, { -50, -45, 6, 10, dry }, { 6, -45, 18, 12, green },
		-- North America
		{ 40, -70, 34, 22, green2 }, { 52, -75, 44, 18, green }, { 30, -78, 14, 10, dry }, { 20, -72, 10, 10, green }, { 62, -95, 36, 14, C(120, 135, 100) },
		-- Greenland, the poles
		{ 72, -15, 22, 12, ice },
	}
	for _, l in ipairs(L) do
		patch(l[1], l[2], l[3], l[4], l[5], M.SmoothPlastic, d * 0.002)
	end
	ball(parent, d * 0.42, pos + basis.UpVector * (r - d * 0.16), ice, SMOOTH, nc)
	ball(parent, d * 0.5, pos - basis.UpVector * (r - d * 0.2), ice, SMOOTH, nc)
	-- clouds: long swirls and storm spirals
	for i = 1, 22 do
		local lat = rng:NextNumber(-60, 60)
		local lon = rng:NextNumber(-75, 75)
		local p = patch(lat, lon, rng:NextNumber(14, 40), rng:NextNumber(3, 7), C(255, 255, 255), SMOOTH, d * 0.012, rng:NextNumber(0.15, 0.4))
		p.CFrame = p.CFrame * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-25, 25)))
		if i % 6 == 0 then
			patch(lat + 4, lon + 3, 10, 10, C(250, 250, 255), SMOOTH, d * 0.014, 0.3)
		end
	end
	-- the atmosphere: a thin blue glow round the edge
	ball(parent, d * 1.025, pos, C(120, 180, 255), M.Glass, { CanCollide = false, CanQuery = false, CastShadow = false, Transparency = 0.8 })
	ball(parent, d * 1.07, pos, C(110, 170, 255), M.ForceField, { CanCollide = false, CanQuery = false, CastShadow = false, Transparency = 0.55 })
	-- night side: a dark shell pushed to one side (the part sticking out disappears against black space)
	ball(parent, d * 1.03, pos - basis.RightVector * d * 0.42, C(0, 0, 4), SMOOTH, { CanCollide = false, CanQuery = false, CastShadow = false, Transparency = 0.12 })
	-- city lights on the night side's edge
	for _ = 1, 14 do
		local p = patch(rng:NextNumber(20, 55), rng:NextNumber(-80, -60), 1.4, 1.4, C(255, 210, 120), M.Neon, d * 0.03)
		p.Transparency = 0.2
	end
end

------------------------------------------------------------------
-- PLANETS 🔴🪐: Mars Base and the Jupiter Orbit Station (inside the space zone, reached by rocket from the Moon)
------------------------------------------------------------------
WB.planets = {}
local function planetKiosk(f, pos, text, sub, arg, color)
	local k = box(f, V(7, 5, 3), CFrame.new(pos), C(40, 40, 60), M.Metal)
	box(f, V(6, 1.2, 0.3), CFrame.new(pos + V(0, 2.2, -1.6)), color, M.Neon)
	label(k, text, 6, color, 16, 3)
	prompt(k, text, sub, "planetTrip", arg, 0.3)
	return k
end

-- rust-red Mars: dunes, rocks, craters, a giant volcano, a base with domes, solar panels and a rover
local function buildMars(z, f, M0)
	local rust, rust2, dark = C(178, 92, 56), C(160, 80, 48), C(110, 55, 38)
	local nc = { CanCollide = false }
	-- a ROUND piece of Mars (not a square slab): the edge curves down in steps like the side of a little planet
	vcyl(f, 8, 1000, M0 + V(0, -4, 0), rust, M.Sand)
	vcyl(f, 8, 1030, M0 + V(0, -9, 0), rust2, M.Sand)
	vcyl(f, 10, 1060, M0 + V(0, -16, 0), C(140, 70, 44), M.Sand)
	vcyl(f, 14, 1080, M0 + V(0, -27, 0), dark, M.Basalt)
	for k = 0, 47 do -- an invisible round fence so nobody walks off the edge
		local a = k / 48 * math.pi * 2
		local p = M0 + V(math.cos(a) * 497, 40, math.sin(a) * 497)
		box(f, V(68, 80, 2), CFrame.lookAt(p, M0 + V(0, 40, 0)), rust, SMOOTH, { Transparency = 1, Name = "MarsEdge" })
	end
	local function clear(x, zz)
		return (math.abs(x) > 70 or math.abs(zz) > 90) and (x * x + zz * zz) < 465 * 465
	end
	-- dunes (soft, you can walk through them)
	for _ = 1, 45 do
		local x, zz = rng:NextNumber(-470, 470), rng:NextNumber(-470, 470)
		if clear(x, zz) then
			local p = box(f, V(rng:NextNumber(40, 90), rng:NextNumber(6, 14), rng:NextNumber(20, 40)), CFrame.new(M0 + V(x, 0, zz)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), rust:Lerp(C(200, 120, 80), rng:NextNumber(0, 0.4)), M.Sand, nc)
			local m = Instance.new("SpecialMesh")
			m.MeshType = Enum.MeshType.Sphere
			m.Parent = p
		end
	end
	-- rocks
	for _ = 1, 160 do
		local x, zz = rng:NextNumber(-480, 480), rng:NextNumber(-480, 480)
		if clear(x, zz) then
			local sz = rng:NextNumber(0.8, 6)
			box(f, V(sz * 1.3, sz * 0.8, sz), CFrame.new(M0 + V(x, sz * 0.25, zz)) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 3), rng:NextNumber(-0.4, 0.4)), pick({ dark, C(130, 65, 42), C(95, 50, 35) }), M.Basalt)
		end
	end
	-- craters: raised rims of red rock around a darker floor
	for _, cr in ipairs({ { -260, -180, 40 }, { 300, 260, 28 }, { -320, 280, 22 }, { -120, -330, 18 } }) do
		local c, r = M0 + V(cr[1], 0, cr[2]), cr[3]
		vcyl(f, 0.3, r * 2, c + V(0, 0.1, 0), rust2:Lerp(C(0, 0, 0), 0.25), M.Sand, nc)
		for k = 0, 19 do
			local a = k / 20 * math.pi * 2
			box(f, V(r * 0.36, r * 0.18, r * 0.2), CFrame.new(c + V(math.cos(a) * r, r * 0.05, math.sin(a) * r)) * CFrame.Angles(0, -a, math.rad(-12)), rust2, M.Sand)
		end
	end
	-- a giant volcano on the horizon
	cone(f, M0 + V(180, 0, -250), 300, 150, 14, C(150, 76, 48), C(120, 60, 40))
	vcyl(f, 2, 40, M0 + V(180, 150, -250), C(70, 35, 25), M.Basalt)
	-- MARS BASE: habitat domes, tunnels, solar panels, antenna, rover, rocket
	local white, metal = C(235, 235, 235), C(170, 172, 178)
	local domes = { V(-36, 0, -10), V(0, 0, -30), V(36, 0, -10) }
	for _, dp in ipairs(domes) do
		local c = M0 + dp
		ball(f, 26, c, white, SMOOTH)
		vcyl(f, 2, 27, c + V(0, 1, 0), metal, M.Metal)
		for k = 0, 5 do
			local a = math.rad(k * 60)
			box(f, V(3, 2, 0.4), CFrame.lookAt(c + V(math.cos(a) * 12.6, 6, math.sin(a) * 12.6), c + V(0, 6, 0)), C(40, 70, 110), M.Glass, nc)
		end
	end
	for i = 1, #domes - 1 do
		local a, b = M0 + domes[i] + V(0, 4, 0), M0 + domes[i + 1] + V(0, 4, 0)
		local tube = box(f, V(6, 6, (b - a).Magnitude - 20), CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), C(220, 220, 220), M.Metal)
		tube.Shape = Enum.PartType.Cylinder
	end
	sign(f, "🔴 MARS BASE RED ROCK", CFrame.new(M0 + V(0, 18, -16)) * CFrame.Angles(0, math.pi, 0), V(30, 4, 0.6), C(30, 30, 40), C(255, 140, 90))
	for k = 0, 5 do
		local p = M0 + V(-90 + k * 14, 0, 30)
		box(f, V(0.6, 4, 0.6), CFrame.new(p + V(0, 2, 0)), metal, M.Metal)
		box(f, V(12, 0.3, 7), CFrame.new(p + V(0, 4.2, 0)) * CFrame.Angles(math.rad(25), 0, 0), C(25, 40, 90), M.Glass)
	end
	vcyl(f, 26, 0.6, M0 + V(70, 13, -30), metal, M.Metal)
	local dish = ball(f, 9, M0 + V(70, 26, -30), white, M.Metal)
	dish.Shape = Enum.PartType.Cylinder
	dish.Size = V(1, 9, 9)
	dish.CFrame = CFrame.new(dish.Position) * CFrame.Angles(0, 0, math.rad(60))
	-- the rover (six wheels, camera mast)
	local rp = M0 + V(34, 0, 24)
	box(f, V(7, 2.4, 10), CFrame.new(rp + V(0, 3.4, 0)), white, M.Metal)
	box(f, V(7.4, 0.4, 10.4), CFrame.new(rp + V(0, 4.8, 0)), C(25, 40, 90), M.Glass)
	for _, sx in ipairs({ -1, 1 }) do
		for _, zz in ipairs({ -4, 0, 4 }) do
			local w = box(f, V(1.2, 2.6, 2.6), CFrame.new(rp + V(sx * 4.2, 1.3, zz)), C(40, 40, 42), M.Metal)
			w.Shape = Enum.PartType.Cylinder
		end
	end
	vcyl(f, 4, 0.4, rp + V(2, 7, -3.5), metal, M.Metal)
	box(f, V(1.6, 1, 1.2), CFrame.new(rp + V(2, 9.3, -3.5)), white, M.Metal)
	rocket(f, M0 + V(0, 0, 92), 0.8)
	box(f, V(30, 0.3, 30), CFrame.new(M0 + V(0, 0.15, 92)), C(90, 90, 95), M.DiamondPlate)
	-- the two little moons of Mars in the sky
	ball(f, 30, M0 + V(-400, 500, -900), C(120, 100, 85), M.Basalt, nc)
	ball(f, 16, M0 + V(600, 650, -700), C(140, 120, 100), M.Basalt, nc)
	-- low-gravity jump pads
	for _, jp in ipairs({ V(-20, 0, 60), V(30, 0, 70) }) do
		local pad = vcyl(f, 0.6, 8, M0 + jp + V(0, 0.3, 0), C(255, 150, 80), M.Neon)
		pad.Name = "JumpPad"
		pad:SetAttribute("Boost", 110)
	end
	planetKiosk(f, M0 + V(-14, 2.5, 62), "Fly back to the Moon 🌙", "Rocket", "moon", C(190, 200, 255))
	planetKiosk(f, M0 + V(14, 2.5, 62), "Fly to Jupiter 🪐", "Cloud station", "jupiter", C(255, 200, 140))
	shipKiosk(f, M0 + V(0, 0, 66))
	-- 🚁 MARS COPTER: only on Mars, a little helicopter to fly over the dunes and the volcano
	local ck = box(f, V(6, 5, 3), CFrame.new(M0 + V(50, 2.5, 52)), C(60, 40, 35), M.Metal)
	box(f, V(5, 1.2, 0.3), CFrame.new(M0 + V(50, 4.7, 50.4)), C(255, 150, 60), M.Neon)
	label(ck, "🚁 MARS COPTER — fly over Mars!", 5, C(255, 190, 140), 16, 2.5)
	prompt(ck, "Fly the Mars Copter 🚁", "Free", "marsCopter", nil, 0.3)
	box(f, V(18, 0.3, 18), CFrame.new(M0 + V(74, 0.15, 74)), C(90, 90, 95), M.DiamondPlate)
	box(f, V(12, 0.32, 1.2), CFrame.new(M0 + V(74, 0.2, 74)), C(255, 255, 255), SMOOTH, { CanCollide = false })
	box(f, V(1.2, 0.32, 12), CFrame.new(M0 + V(74, 0.2, 74)), C(255, 255, 255), SMOOTH, { CanCollide = false })
	WB.copterSpot = CFrame.lookAt(M0 + V(74, 0.5, 74), M0 + V(74, 0.5, 0))
	local guide = WB.npc(f, "Astronaut Kai", CFrame.new(M0 + V(-26, 0, 50)) * CFrame.Angles(0, math.rad(180), 0), {
		shirt = Color3.new(1, 1, 1), pants = Color3.new(1, 1, 1), skin = Color3.new(1, 1, 1),
	})
	label(guide.PrimaryPart, "🔴 Welcome to MARS!\nGravity is only 38% of Earth's: jump high!\nWatch the dust devils — and fly the Mars Copter 🚁", 6.5, C(255, 190, 150), 24, 4.5)
	WB.planets.mars = { spawn = CFrame.lookAt(M0 + V(0, 5, 48), M0 + V(0, 5, 0)), center = M0, name = "Mars", emoji = "🔴" }
end

-- Jupiter, the giant: banded clouds and the Great Red Spot, seen from a station in orbit
local function buildJupiter(z, f, J)
	-- You are not looking at Jupiter from far away any more: the station FLOATS just above its cloud tops.
	-- The clouds below are built on a giant curved sphere so they bend away to a misty horizon in every direction.
	local jr = Random.new(5150)
	local nc = { CanCollide = false, CanQuery = false, CastShadow = false }
	local H, RV = 260, 20000 -- the cloud tops are 260 studs below the deck; the (game) planet is 20,000 studs round
	local PC = J - V(0, RV + H, 0)
	f:SetAttribute("SphereCenter", PC)
	f:SetAttribute("SphereR", RV)
	-- a CFrame lying on the cloud tops at (x, zz) from the station, lifted by `lift`, long side along the bands (X)
	local function onDeck(x, zz, lift)
		local up = V(x, RV, zz).Unit
		local pos = PC + up * (RV + (lift or 0))
		local fwd = (V(1, 0, 0) - up * up.X).Unit
		return CFrame.lookAt(pos, pos + fwd, up)
	end
	local function oval(parent, size, cf, color, mat, extra)
		local p = box(parent, size, cf, color, mat or SMOOTH, extra or nc)
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
		return p
	end
	-- THE CLOUD BANDS: pale "zones" and rusty-brown "belts", running east-west like the real planet
	local clouds = folder("Clouds", f)
	local zoneCols = { C(236, 224, 200), C(228, 212, 182), C(242, 232, 214), C(222, 200, 166) }
	local beltCols = { C(176, 116, 74), C(160, 100, 64), C(190, 132, 88), C(146, 92, 60), C(200, 146, 100) }
	local rows = {}
	local zz, i = -4700, 0
	while zz < 4700 do
		local w = jr:NextNumber(150, 360)
		local belt = (i % 2 == 1)
		local col = belt and beltCols[jr:NextInteger(1, #beltCols)] or zoneCols[jr:NextInteger(1, #zoneCols)]
		if math.abs(zz + w / 2) > 3600 then
			col = col:Lerp(C(150, 140, 132), 0.45) -- greyer towards the poles
		end
		table.insert(rows, { z = zz + w / 2, w = w, col = col })
		for _, x in ipairs({ -3072, -1024, 1024, 3072 }) do
			box(clouds, V(w + 6, 60, 2048), onDeck(x, zz + w / 2, -30), col, SMOOTH, nc)
		end
		zz = zz + w
		i = i + 1
	end
	-- wavy edges between the bands: the winds there blow at hundreds of km/h the opposite way
	for r = 2, #rows do
		local a, b = rows[r - 1], rows[r]
		local edge = a.z + a.w / 2
		if math.abs(edge) < 2600 then
			for x = -3000, 3000, jr:NextNumber(320, 460) do
				local from = jr:NextNumber() < 0.5 and a or b
				oval(clouds, V(jr:NextNumber(60, 140), 8, jr:NextNumber(180, 380)), onDeck(x + jr:NextNumber(-80, 80), edge + jr:NextNumber(-30, 30), 1), from.col:Lerp(C(255, 255, 255), 0.06))
			end
		end
	end
	-- white oval storms and dark blue-grey "hot spots" (holes where you see deeper down)
	for _ = 1, 26 do
		local x, y = jr:NextNumber(-3000, 3000), jr:NextNumber(-2600, 2600)
		if math.abs(x) > 300 or math.abs(y) > 300 then
			if jr:NextNumber() < 0.6 then
				local s = jr:NextNumber(60, 160)
				oval(clouds, V(s, 10, s * 1.7), onDeck(x, y, 2), C(246, 242, 232))
				oval(clouds, V(s * 0.6, 12, s), onDeck(x, y, 3), C(226, 214, 196))
			else
				oval(clouds, V(jr:NextNumber(70, 140), 9, jr:NextNumber(200, 420)), onDeck(x, y, 1.5), C(84, 92, 110))
			end
		end
	end
	-- puffy cloud heaps right below and around the station
	for _ = 1, 150 do
		local ang, dist = jr:NextNumber(0, math.pi * 2), jr:NextNumber(120, 1500)
		local x, y = math.cos(ang) * dist, math.sin(ang) * dist
		local s = jr:NextNumber(40, 120)
		local base = C(238, 226, 204):Lerp(C(196, 150, 108), jr:NextNumber(0, 0.6))
		oval(clouds, V(s, jr:NextNumber(14, 40), s * jr:NextNumber(1, 1.8)), onDeck(x, y, jr:NextNumber(0, 10)), base)
	end
	-- STORM CELLS: towering thunderheads where the lightning flashes come from
	local cells = folder("StormCells", f)
	for _, sc in ipairs({ { -520, -760 }, { 760, -420 }, { -1100, 380 }, { 420, 980 }, { 1350, -1250 }, { -1500, -1500 } }) do
		local x, y = sc[1], sc[2]
		local s = jr:NextNumber(110, 170)
		for k = 0, 4 do
			local d = s * (1 - k * 0.15)
			local cf = onDeck(x + jr:NextNumber(-20, 20), y + jr:NextNumber(-20, 20), k * d * 0.42)
			ball(cells, d, cf.Position, C(240, 232, 216):Lerp(C(150, 130, 112), k * 0.05 + jr:NextNumber(0, 0.15)), SMOOTH, nc)
		end
		-- flat anvil top
		oval(cells, V(s * 2.2, 14, s * 2.8), onDeck(x, y, s * 1.9), C(236, 228, 214))
		box(cells, V(2, 2, 2), onDeck(x, y, s * 0.7), C(255, 255, 255), SMOOTH, { Name = "Cell", Transparency = 1, CanCollide = false, CanQuery = false })
	end
	-- THE GREAT RED SPOT: a storm wider than the whole Earth that has been spinning for hundreds of years
	local gx, gz = 260, -1700
	local grs = folder("RedSpot", f)
	oval(grs, V(1080, 4, 2000), onDeck(gx, gz, 1), C(240, 226, 204)) -- the pale "hollow" around it
	oval(grs, V(900, 6, 1720), onDeck(gx, gz, 3), C(214, 138, 98))
	oval(grs, V(760, 9, 1460), onDeck(gx, gz, 5), C(192, 84, 54))
	oval(grs, V(540, 12, 1040), onDeck(gx, gz, 7), C(172, 62, 42))
	oval(grs, V(300, 15, 560), onDeck(gx, gz, 9), C(206, 120, 80))
	oval(grs, V(120, 18, 220), onDeck(gx, gz, 11), C(150, 52, 38))
	box(grs, V(2, 2, 2), onDeck(gx, gz, 40), C(255, 255, 255), SMOOTH, { Name = "Cell", Transparency = 1, CanCollide = false, CanQuery = false })
	-- swirl streaks (your computer spins them slowly round the storm)
	local swirl = folder("Swirl", grs)
	for k = 1, 54 do
		local ring = (k % 3) + 1
		local A = ({ 930, 690, 450 })[ring] / 2 -- half-length along the bands (X)
		local B = ({ 500, 370, 240 })[ring] / 2
		local t0 = jr:NextNumber(0, math.pi * 2)
		local cf = onDeck(gx + A * math.cos(t0), gz + B * math.sin(t0), 12 + ring)
		local col = ({ C(232, 170, 128), C(160, 56, 40), C(236, 214, 190) })[ring]
		local st = box(swirl, V(5, 3, jr:NextNumber(70, 150)), cf, col, SMOOTH, nc)
		st:SetAttribute("A", A)
		st:SetAttribute("B", B)
		st:SetAttribute("T0", t0)
		st:SetAttribute("Spd", ({ 0.05, 0.08, 0.12 })[ring])
		st:SetAttribute("Lift", 12 + ring)
		st:SetAttribute("CX", gx)
		st:SetAttribute("CZ", gz)
	end
	-- some of its 90+ moons, hanging in the dark sky
	ball(f, 120, J + V(-760, 820, -980), C(226, 196, 86), SMOOTH, nc) -- Io, covered in volcanoes
	ball(f, 26, J + V(-730, 840, -920), C(210, 120, 50), SMOOTH, nc) -- a volcano patch on Io
	ball(f, 90, J + V(900, 600, -1150), C(228, 220, 204), SMOOTH, nc) -- Europa, an ice moon with an ocean under it
	ball(f, 150, J + V(380, 1150, 900), C(150, 138, 124), SMOOTH, nc) -- Ganymede, the biggest moon in the solar system
	-- JUPITER'S AURORAS: huge glowing curtains far away towards the north pole
	local aur = folder("Aurora", f)
	for k = -7, 7 do
		local x = k * 150 + jr:NextNumber(-40, 40)
		local p = onDeck(x, 2100 + math.abs(k) * 40, 250).Position
		box(aur, V(160, jr:NextNumber(380, 620), 2), CFrame.lookAt(p, J), (k % 2 == 0) and C(150, 90, 255) or C(90, 220, 255), M.Neon, { Transparency = 0.62, CanCollide = false, CanQuery = false, CastShadow = false })
	end
	-- THE STATION: round deck with glass walls, held up by roaring thrusters
	local metal, white = C(170, 175, 182), C(235, 236, 240)
	vcyl(f, 4, 130, J + V(0, -2, 0), C(90, 95, 102), M.DiamondPlate)
	vcyl(f, 1, 120, J + V(0, 0.4, 0), C(60, 64, 70), M.Metal, nc)
	for k = 0, 35 do
		local a = math.rad(k * 10)
		local p = J + V(math.cos(a) * 64, 7, math.sin(a) * 64)
		box(f, V(0.6, 14, 11.6), CFrame.lookAt(p, J + V(0, 7, 0)) * CFrame.Angles(0, math.rad(90), 0), C(170, 210, 240), M.Glass, { Transparency = 0.75 })
		box(f, V(0.8, 0.6, 11.6), CFrame.lookAt(p + V(0, 7, 0), J + V(0, 14, 0)) * CFrame.Angles(0, math.rad(90), 0), metal, M.Metal)
	end
	-- red warning lights on the rim (they flash during a radiation storm)
	for k = 0, 5 do
		local a = math.rad(k * 60 + 30)
		ball(f, 2.2, J + V(math.cos(a) * 64, 15, math.sin(a) * 64), C(90, 20, 20), SMOOTH, { Name = "AlarmLight", CanCollide = false })
	end
	vcyl(f, 20, 40, J + V(0, -14, 0), metal, M.Metal)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(90, 1, 26), CFrame.new(J + V(sx * 115, -10, 0)), C(25, 40, 90), M.Glass)
		box(f, V(52, 2, 2), CFrame.new(J + V(sx * 80, -10, 0)), metal, M.Metal)
	end
	for k = 0, 3 do
		local a = math.rad(k * 90 + 45)
		local p = J + V(math.cos(a) * 42, -12, math.sin(a) * 42)
		vcyl(f, 12, 10, p, C(80, 84, 92), M.Metal)
		local fl = box(f, V(7, 16, 7), CFrame.new(p + V(0, -10, 0)), C(120, 190, 255), M.Neon, { Name = "Flame", CanCollide = false, CanQuery = false, CastShadow = false, Transparency = 0.3 })
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = fl
	end
	-- the big telescope pointed at the Great Red Spot
	local tp = J + V(0, 0, -40)
	vcyl(f, 6, 3, tp + V(0, 3, 0), metal, M.Metal)
	local tube = box(f, V(16, 4, 4), CFrame.lookAt(tp + V(0, 8, 0), onDeck(gx, gz, 0).Position) * CFrame.Angles(0, math.rad(90), 0), white, M.Metal)
	tube.Shape = Enum.PartType.Cylinder
	for k = -2, 2 do
		local bp = J + V(k * 12, 0, -20)
		box(f, V(8, 1, 3), CFrame.new(bp + V(0, 2, 0)), C(60, 90, 140), M.Fabric)
		box(f, V(8, 3, 0.6), CFrame.new(bp + V(0, 3.5, 1.5)), C(60, 90, 140), M.Fabric)
	end
	local info, t = sign(f, "🪐 JUPITER — the biggest planet\n• There is NO ground: just thicker and thicker gas, forever down\n• 11 Earths fit across it; gravity is 2.5× Earth's — you feel heavy!\n• Winds blow faster than 500 km/h and its lightning is giant\n• The Great Red Spot is a storm bigger than Earth\n• A day lasts only about 10 hours, and it has 90+ moons", CFrame.new(J + V(30, 6, -10)) * CFrame.Angles(0, math.rad(200), 0), V(24, 12, 0.5), C(20, 22, 35), C(255, 225, 170))
	t.TextXAlignment = Enum.TextXAlignment.Left
	info.CanCollide = false
	-- THE STORM DIVE: a capsule on a crane arm outside the glass
	local dv = J + V(-40, 0, -40)
	local con = box(f, V(5, 4, 3), CFrame.lookAt(dv + V(0, 2, 0), J + V(0, 2, 0)), C(50, 30, 30), M.Metal)
	box(f, V(4.4, 1, 0.3), con.CFrame * CFrame.new(0, 1.6, -1.6), C(255, 90, 40), M.Neon)
	label(con, "🌀 STORM DIVE\nRide a capsule down into Jupiter's storms… if you dare!", 5.5, C(255, 170, 120), 18, 4)
	prompt(con, "Storm Dive 🌀", "Dive into the clouds", "stormDive", nil, 0.6)
	local cap = Instance.new("Model")
	cap.Name = "DiveCapsule"
	local cp = J + V(-60, -6, -60)
	local body = vcyl(cap, 10, 9, cp, C(235, 120, 40), M.Metal)
	ball(cap, 9, cp + V(0, 5, 0), C(235, 120, 40), M.Metal)
	ball(cap, 6, cp + V(0, -5, 0), C(60, 60, 66), M.Metal)
	box(cap, V(4, 3, 0.4), CFrame.lookAt(cp + V(0, 1.5, 0), J + V(0, 1.5, 0)) * CFrame.new(0, 0, -4.4), C(30, 50, 70), M.Glass, { Transparency = 0.3 })
	ball(cap, 1.2, cp + V(0, 10, 0), C(255, 40, 40), M.Neon, { Name = "CapLight" })
	cap.PrimaryPart = body
	cap.Parent = f
	box(f, V(1.2, 1.2, 36), CFrame.lookAt(J + V(-46, 15, -46), cp + V(0, 15, 0)) * CFrame.new(0, 0, -10), metal, M.Metal, nc)
	box(f, V(0.4, 10, 0.4), CFrame.new(cp + V(0, 14, 0)), C(40, 40, 44), M.Metal, nc)
	f:SetAttribute("CapsulePos", cp)
	-- LOST PROBE WH-9: a made-up broken space probe drifting outside. It went silent years ago…
	local pr = J + V(-250, -40, -170)
	local pm = Instance.new("Model")
	pm.Name = "LostProbe"
	box(pm, V(8, 8, 8), CFrame.new(pr) * CFrame.Angles(0.4, 0.7, 0.2), C(180, 170, 150), M.Foil)
	box(pm, V(26, 0.5, 8), CFrame.new(pr + V(14, 2, 0)) * CFrame.Angles(0.3, 0.7, 0.5), C(25, 40, 90), M.Glass)
	box(pm, V(12, 0.5, 8), CFrame.new(pr + V(-12, -3, 2)) * CFrame.Angles(-0.6, 0.7, -0.3), C(25, 40, 90), M.Glass) -- snapped panel
	ball(pm, 7, pr + V(0, 6, 0), C(200, 200, 205), M.Metal)
	ball(pm, 1.4, pr + V(0, 4.5, 4.2), C(255, 30, 30), M.Neon, { Name = "ProbeLight" })
	pm.Parent = f
	planetKiosk(f, J + V(-14, 2.5, 30), "Fly back to the Moon 🌙", "Rocket", "moon", C(190, 200, 255))
	planetKiosk(f, J + V(14, 2.5, 30), "Fly to Mars 🔴", "Mars Base", "mars", C(255, 150, 110))
	shipKiosk(f, J + V(0, 0, 34))
	local guide = WB.npc(f, "Astronaut Mira", CFrame.new(J + V(-24, 0, 14)) * CFrame.Angles(0, math.rad(180), 0), {
		shirt = Color3.new(1, 1, 1), pants = Color3.new(1, 1, 1), skin = Color3.new(1, 1, 1),
	})
	label(guide.PrimaryPart, "🪐 JUPITER CLOUD STATION\nThere's no ground down there — only storms, forever.\nTry the Storm Dive… if you dare!", 6.5, C(255, 220, 170), 24, 4.5)
	WB.planets.jupiter = { spawn = CFrame.lookAt(J + V(0, 5, 22), J + V(0, 5, -30)), center = J, name = "Jupiter Cloud Station", emoji = "🪐" }
end

local function buildPlanets(z)
	local o = z.origin
	local f = folder("Planets", z.folder)
	WB.planets.moon = { spawn = z.spawn, center = o, name = "the Moon", emoji = "🌙" }
	buildMars(z, folder("Mars", f), o + V(9000, 0, 0))
	buildJupiter(z, folder("Jupiter", f), o + V(-9000, 200, 0))
	workspace:SetAttribute("MarsCenter", o + V(9000, 0, 0))
	workspace:SetAttribute("JupiterCenter", o + V(-9000, 200, 0))
	-- rockets to the planets, next to the Earth rocket on the Moon
	planetKiosk(f, o + V(-14, 2.5, 66), "Fly to Mars 🔴", "Mars Base", "mars", C(255, 150, 110))
	planetKiosk(f, o + V(14, 2.5, 66), "Fly to Jupiter 🪐", "Cloud station", "jupiter", C(255, 200, 140))
	shipKiosk(f, o + V(0, 0, 70))
end

-- lunar lander (made-up design): gold-foil descent stage on four legs, angular crew cabin on top
local function lander(parent, p)
	local gold, grey, white = C(210, 165, 50), C(175, 175, 178), C(235, 235, 235)
	local m = Instance.new("Model")
	m.Name = "Lunar Lander"
	box(m, V(10, 5, 10), CFrame.new(p + V(0, 7, 0)), gold, M.Foil)
	box(m, V(10.6, 0.6, 10.6), CFrame.new(p + V(0, 9.7, 0)), C(60, 60, 60), M.Metal)
	for i = 0, 3 do
		local a = math.rad(45 + i * 90)
		local dir = V(math.cos(a), 0, math.sin(a))
		local top = p + V(0, 7, 0) + dir * 5
		local foot = p + dir * 11 + V(0, 0.5, 0)
		local mid, len = (top + foot) / 2, (top - foot).Magnitude
		box(m, V(0.6, 0.6, len), CFrame.lookAt(mid, foot), white, M.Metal)
		vcyl(m, 0.4, 3, foot + V(0, -0.2, 0), grey, M.Metal)
	end
	-- crew cabin
	box(m, V(8, 6, 7), CFrame.new(p + V(0, 13, 0)), grey, M.Metal)
	wedge(m, V(8, 3, 3), CFrame.new(p + V(0, 17.5, -2)), grey, M.Metal)
	box(m, V(2.4, 2, 0.3), CFrame.new(p + V(-1.6, 14, -3.6)) * CFrame.Angles(0, 0, math.rad(10)), C(20, 25, 35), M.Glass)
	box(m, V(2.4, 2, 0.3), CFrame.new(p + V(1.6, 14, -3.6)) * CFrame.Angles(0, 0, math.rad(-10)), C(20, 25, 35), M.Glass)
	box(m, V(3, 3.2, 0.3), CFrame.new(p + V(0, 11.6, 3.6)), C(90, 90, 95), M.Metal) -- hatch
	vcyl(m, 1.2, 3.4, p + V(0, 16.6, 1), C(60, 60, 65), M.Metal)
	box(m, V(0.3, 4, 0.3), CFrame.new(p + V(-2.5, 18.5, 1)), white, M.Metal)
	ball(m, 2.6, p + V(-2.5, 20.6, 1), white, M.Metal).Size = V(2.6, 2.6, 2.6)
	-- ladder down a leg
	for y = 1, 8, 1.2 do
		box(m, V(2, 0.2, 0.2), CFrame.new(p + V(0, y, 6.6 - y * 0.15)), white, M.Metal)
	end
	m.Parent = parent
	return m
end

-- Mars Copter (made-up design): small open cockpit pod on four legs, two big stacked rotors on a mast
function WB.buildCopter(cf)
	local m = Instance.new("Model")
	m.Name = "Mars Copter"
	local root = box(m, V(6, 1, 6), cf * CFrame.new(0, 1.2, 0), C(180, 180, 185), SMOOTH, { Name = "Root", Transparency = 1, CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 100, 1) })
	m.PrimaryPart = root
	local grey, gold, dark = C(170, 172, 178), C(210, 165, 50), C(40, 40, 45)
	box(m, V(6, 0.6, 7), cf * CFrame.new(0, 1.6, 0), grey, M.Metal)
	box(m, V(6.2, 2.4, 0.4), cf * CFrame.new(0, 3, -3.4), gold, M.Foil)
	box(m, V(0.4, 2.4, 7), cf * CFrame.new(-3, 3, 0), gold, M.Foil)
	box(m, V(0.4, 2.4, 7), cf * CFrame.new(3, 3, 0), gold, M.Foil)
	box(m, V(5.4, 2.6, 0.3), cf * CFrame.new(0, 5.4, -3.2) * CFrame.Angles(math.rad(-20), 0, 0), C(160, 200, 230), M.Glass, { Transparency = 0.4 })
	for _, d in ipairs({ { -2.6, -2.6 }, { 2.6, -2.6 }, { -2.6, 2.6 }, { 2.6, 2.6 } }) do
		box(m, V(0.4, 3, 0.4), cf * CFrame.new(d[1] * 1.15, 0.9, d[2] * 1.15) * CFrame.Angles(math.rad(d[2] * 6), 0, math.rad(-d[1] * 6)), dark, M.Metal)
		box(m, V(1.4, 0.3, 1.4), cf * CFrame.new(d[1] * 1.3, 0.15, d[2] * 1.3), dark, M.Metal)
	end
	local mast = box(m, V(9, 0.6, 0.6), cf * CFrame.new(2.6, 7, 2.6) * CFrame.Angles(0, 0, math.rad(90)), grey, M.Metal)
	mast.Shape = Enum.PartType.Cylinder
	for k, y in ipairs({ 10, 11.4 }) do
		local disc = box(m, V(0.2, 17, 17), cf * CFrame.new(2.6, y, 2.6) * CFrame.Angles(0, 0, math.rad(90)), dark, SMOOTH, { Transparency = 0.6, Name = "Rotor" .. k })
		disc.Shape = Enum.PartType.Cylinder
		for _, r in ipairs({ 0, 90 }) do
			box(m, V(16, 0.25, 0.9), cf * CFrame.new(2.6, y + 0.15, 2.6) * CFrame.Angles(0, math.rad(r + k * 45), 0), C(220, 220, 225), M.Metal)
		end
	end
	box(m, V(3, 0.2, 2), cf * CFrame.new(2.6, 12.4, 2.6), C(25, 40, 90), M.Glass) -- solar panel on top
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = V(2, 0.6, 2)
	seat.CFrame = cf * CFrame.new(-0.8, 2.2, 0.8)
	seat.Anchored = true
	seat.Transparency = 1
	seat.HeadsUpDisplay = false
	seat.Parent = m
	return m
end

-- moon buggy: open frame, two seats, big mesh wheels, antenna dish
function WB.buildBuggy(cf)
	local m = Instance.new("Model")
	m.Name = "Moon Buggy"
	local root = box(m, V(6, 1, 10), cf * CFrame.new(0, 1.6, 0), C(180, 180, 185), SMOOTH, { Name = "Root", Transparency = 1, CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 100, 1) })
	m.PrimaryPart = root
	local metal, foil = C(190, 190, 195), C(210, 165, 50)
	box(m, V(5.4, 0.4, 9.4), cf * CFrame.new(0, 2.2, 0), metal, M.Metal)
	box(m, V(5.6, 0.3, 2.2), cf * CFrame.new(0, 2.6, -4.2), foil, M.Foil)
	box(m, V(5.6, 0.3, 2.2), cf * CFrame.new(0, 2.6, 4.2), foil, M.Foil)
	for _, x in ipairs({ -1.2, 1.2 }) do
		box(m, V(1.8, 0.4, 1.8), cf * CFrame.new(x, 2.8, 0.6), C(60, 60, 70), M.Fabric)
		box(m, V(1.8, 1.8, 0.3), cf * CFrame.new(x, 3.7, 1.5), C(60, 60, 70), M.Fabric)
	end
	box(m, V(0.25, 2.4, 0.25), cf * CFrame.new(0, 3.6, -1.4), C(40, 40, 45), M.Metal)
	box(m, V(1.6, 0.6, 0.3), cf * CFrame.new(0, 4.8, -1.4), C(30, 30, 35), M.Metal)
	box(m, V(0.2, 3.6, 0.2), cf * CFrame.new(2.2, 4.4, -3.6), C(220, 220, 220), M.Metal)
	local dish = ball(m, 2, (cf * CFrame.new(2.2, 6.4, -3.6)).Position, C(235, 235, 235), M.Metal)
	dish.Size = V(2, 2, 2)
	for _, x in ipairs({ -3.1, 3.1 }) do
		for _, zz in ipairs({ -3.3, 3.3 }) do
			local t = box(m, V(1, 2.8, 2.8), cf * CFrame.new(x, 1.4, zz), C(150, 150, 150), M.DiamondPlate)
			t.Shape = Enum.PartType.Cylinder
			local hub = box(m, V(1.05, 1, 1), cf * CFrame.new(x, 1.4, zz), C(210, 165, 50), M.Metal)
			hub.Shape = Enum.PartType.Cylinder
			box(m, V(0.9, 0.3, 3.4), cf * CFrame.new(x, 3, zz), C(200, 120, 40), M.Metal) -- fender
		end
	end
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriverSeat"
	seat.Size = V(2, 0.6, 2)
	seat.CFrame = cf * CFrame.new(-1.2, 2.9, 0.6)
	seat.Anchored = true
	seat.Transparency = 1
	seat.HeadsUpDisplay = false
	seat.Parent = m
	return m
end

local function buildMoon(z)
	baseZone(z, M.Slate, 2)
	local o = z.origin
	local f = z.folder
	-- a ROUND piece of the Moon (not a square): grey rock whose edge curves down in steps
	Terrain:FillCylinder(CFrame.new(o + V(0, -15, 0)), 30, 450, M.Slate)
	Terrain:FillCylinder(CFrame.new(o + V(0, -26, 0)), 14, 472, M.Slate)
	Terrain:FillCylinder(CFrame.new(o + V(0, -38, 0)), 14, 488, M.Basalt)
	for k = 0, 47 do -- an invisible round fence at the edge
		local a = k / 48 * math.pi * 2
		local p = o + V(math.cos(a) * 455, 40, math.sin(a) * 455)
		box(f, V(62, 80, 2), CFrame.lookAt(p, o + V(0, 40, 0)), C(150, 149, 146), SMOOTH, { Transparency = 1, Name = "MoonEdge" })
	end
	pcall(function()
		Terrain:SetMaterialColor(M.Slate, C(150, 149, 146))
		Terrain:SetMaterialColor(M.Basalt, C(118, 117, 114))
	end)
	-- CRATERS: bowl-shaped holes with raised rims (none near the base)
	local craters = { { -210, -250, 42 }, { 260, -200, 30 }, { -300, 120, 26 }, { 300, 220, 34 } }
	for _ = 1, 26 do
		local x, zz = rng:NextNumber(-400, 400), rng:NextNumber(-400, 400)
		local r = rng:NextNumber(6, 22)
		if (math.abs(x) > 150 or math.abs(zz) > 190) and math.sqrt(x * x + zz * zz) + r * 1.8 < 430 then
			table.insert(craters, { x, zz, r })
		end
	end
	for i, cr in ipairs(craters) do
		local cx, cz, r = cr[1], cr[2], cr[3]
		for k = 0, 17 do
			local a = k / 18 * math.pi * 2
			Terrain:FillBall(o + V(cx + math.cos(a) * r, -r * 0.1, cz + math.sin(a) * r), r * 0.24, M.Basalt)
		end
		Terrain:FillBall(o + V(cx, r * 0.55, cz), r, M.Air)
		-- boulders thrown out of the crater
		for _ = 1, math.floor(r / 6) do
			local a = rng:NextNumber(0, math.pi * 2)
			local dd = r * rng:NextNumber(1.2, 1.7)
			local b = ball(f, rng:NextNumber(1, 3.5), o + V(cx + math.cos(a) * dd, 0.3, cz + math.sin(a) * dd), C(120, 118, 115), M.Basalt)
			b.Shape = Enum.PartType.Block
			b.CFrame = b.CFrame * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), 0)
		end
		if i % 6 == 0 then
			task.wait()
		end
	end
	-- small rocks everywhere
	for _ = 1, 140 do
		local p = o + V(rng:NextNumber(-420, 420), 0.1, rng:NextNumber(-420, 420))
		if (math.abs(p.X - o.X) > 30 or math.abs(p.Z - o.Z) > 100) and (p - o).Magnitude < 435 then
			local s = rng:NextNumber(0.4, 1.6)
			box(f, V(s, s * 0.6, s * 1.2), CFrame.new(p) * CFrame.Angles(0, rng:NextNumber(0, 6), rng:NextNumber(-0.3, 0.3)), C(130, 128, 124), M.Basalt)
		end
	end

	-- EARTH far away in the black sky
	earth(f, o + V(300, 330, -700), 190, o + V(0, 6, 48))

	-- MOON BASE: white habitat modules joined by tunnels, solar arrays and a dish
	local white, panel = C(238, 238, 240), C(25, 40, 90)
	local function module(pos, len, rotY)
		local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(rotY or 0), 0)
		local hull = box(f, V(len, 12, 12), cf * CFrame.new(0, 7, 0), white, SMOOTH)
		hull.Shape = Enum.PartType.Cylinder
		for _, s in ipairs({ -1, 1 }) do
			local cap = ball(f, 12, (cf * CFrame.new(s * len / 2, 7, 0)).Position, white, SMOOTH)
			cap.Size = V(12, 12, 12)
		end
		for x = -len / 2 + 5, len / 2 - 5, 6 do
			box(f, V(2.4, 1.8, 0.4), cf * CFrame.new(x, 8.5, 5.9), C(30, 60, 90), M.Glass, { Reflectance = 0.3 })
			box(f, V(2.4, 1.8, 0.4), cf * CFrame.new(x, 8.5, -5.9), C(30, 60, 90), M.Glass, { Reflectance = 0.3 })
		end
		box(f, V(len, 0.6, 1), cf * CFrame.new(0, 4.6, 6), C(200, 60, 40), M.Metal)
		for x = -len / 2 + 4, len / 2 - 4, 8 do
			box(f, V(1, 2, 10), cf * CFrame.new(x, 1, 0), C(120, 120, 125), M.Metal)
		end
	end
	module(o + V(-60, 0, -70), 40, 0)
	module(o + V(30, 0, -100), 34, 90)
	module(o + V(-10, 0, -150), 46, 0)
	box(f, V(6, 6, 34), CFrame.new(o + V(-20, 6, -105)), C(220, 220, 222), SMOOTH)
	box(f, V(26, 6, 6), CFrame.new(o + V(10, 6, -150)), C(220, 220, 222), SMOOTH)
	-- glass greenhouse dome with plants
	ball(f, 36, o + V(70, 0, -40), C(200, 230, 255), M.Glass, { Transparency = 0.55 })
	for i = 1, 8 do
		tree(f, o + V(70 + rng:NextNumber(-8, 8), 0, -40 + rng:NextNumber(-8, 8)), C(70, 160, 70), rng:NextNumber(4, 7))
	end
	-- solar panel farm
	for gx = 0, 3 do
		for gz = 0, 2 do
			local p = o + V(-150 + gx * 16, 0, -60 - gz * 18)
			box(f, V(0.6, 5, 0.6), CFrame.new(p + V(0, 2.5, 0)), C(160, 160, 165), M.Metal)
			box(f, V(12, 0.4, 8), CFrame.new(p + V(0, 5.4, 0)) * CFrame.Angles(math.rad(25), 0, 0), panel, M.Glass, { Reflectance = 0.35 })
		end
	end
	-- radio dish
	box(f, V(2, 14, 2), CFrame.new(o + V(-110, 7, -150)), C(200, 200, 205), M.Metal)
	local dish = ball(f, 20, o + V(-110, 18, -150), C(240, 240, 240), M.Metal)
	dish.Shape = Enum.PartType.Cylinder
	dish.Size = V(1.2, 20, 20)
	dish.CFrame = CFrame.new(o + V(-110, 18, -150)) * CFrame.Angles(0, 0, math.rad(60))

	-- landing site: lander, footprints and a flag
	lander(f, o + V(120, 0, -20))
	for i = 1, 14 do
		box(f, V(0.9, 0.12, 1.6), CFrame.new(o + V(110 - i * 2.2, 0.15, -8 + (i % 2) * 1.4)) * CFrame.Angles(0, math.rad(90), 0), C(105, 104, 100), M.Basalt, { CanCollide = false })
	end
	vcyl(f, 14, 0.4, o + V(108, 7, -32), C(200, 200, 200), M.Metal)
	box(f, V(0.2, 0.2, 7), CFrame.new(o + V(108, 13.6, -28.5)), C(200, 200, 200), M.Metal)
	box(f, V(0.2, 4.6, 7), CFrame.new(o + V(108, 11.2, -28.5)), C(30, 90, 190), M.Fabric)

	-- arrival area: rocket, return kiosk, astronaut
	rocket(f, o + V(0, 0, 90), 0.8)
	local kiosk = box(f, V(8, 5, 3), CFrame.new(o + V(0, 2.5, 60)), C(40, 40, 60), M.Metal)
	label(kiosk, "🚀 Return to Earth (FREE)", 6, C(180, 200, 255), 16, 3)
	prompt(kiosk, "Fly back to Earth 🌍", "Rocket", "openTravel", "rocket")
	z.airport = kiosk.Position
	z.spawn = CFrame.new(o + V(0, 4, 48))
	local nova = WB.npc(f, "Astronaut Nova", CFrame.new(o + V(14, 0, 50)) * CFrame.Angles(0, math.rad(180), 0), {
		shirt = Color3.new(1, 1, 1), pants = Color3.new(1, 1, 1), skin = Color3.new(1, 1, 1),
	})
	label(nova.PrimaryPart, "🌙 Welcome to the Moon!\nCollect moon rocks 🪨, drive the buggy 🛻,\nplant your flag 🚩, try the jump pads!", 6.5, C(200, 220, 255), 22, 4.5)

	-- FUN 1: Moon Buggy rental
	local bk = box(f, V(7, 4, 3), CFrame.new(o + V(-32, 2, 46)), C(200, 120, 40), M.Metal)
	box(f, V(6, 1, 0.3), CFrame.new(o + V(-32, 4.6, 44.4)), C(255, 220, 120), M.Neon)
	label(bk, "🛻 MOON BUGGY — free ride!", 5, C(255, 210, 140), 14, 2.5)
	prompt(bk, "Get a Moon Buggy 🛻", "Free", "moonBuggy")
	WB.buggySpot = CFrame.lookAt(o + V(-46, 0.5, 30), o + V(-46, 0.5, 0))
	box(f, V(14, 0.3, 16), CFrame.new(o + V(-46, 0.15, 30)), C(90, 90, 95), M.DiamondPlate)

	-- FUN 2: flag station (plant a flag with your name)
	local fk = box(f, V(5, 4, 3), CFrame.new(o + V(28, 2, 40)), C(30, 90, 190), M.Metal)
	label(fk, "🚩 PLANT YOUR FLAG", 5, C(150, 200, 255), 12, 2)
	prompt(fk, "Plant your flag 🚩", "Leave your mark on the Moon", "moonFlag")

	-- FUN 3: moon rocks to collect (glowing crystals in the rocks)
	WB.moonRocks = {}
	local rockSpots = { V(-90, 0, 20), V(160, 0, 60), V(-170, 0, -200), V(200, 0, -120), V(60, 0, -230), V(-250, 0, 0), V(240, 0, 140), V(-60, 0, 170), V(110, 0, 200), V(-200, 0, 230), V(30, 0, -300), V(-320, 0, -120) }
	for i, sp in ipairs(rockSpots) do
		local p = o + sp
		local rock = box(f, V(3, 2, 2.6), CFrame.new(p + V(0, 1, 0)) * CFrame.Angles(0.3, i, 0.2), C(110, 108, 105), M.Basalt)
		local gem = box(f, V(1, 1.6, 1), CFrame.new(p + V(0.6, 2.2, 0)) * CFrame.Angles(0.4, i, 0.3), C(120, 220, 255), M.Neon)
		local pl = Instance.new("PointLight")
		pl.Color = C(120, 220, 255)
		pl.Range = 10
		pl.Parent = gem
		prompt(rock, "Collect Moon Rock 🪨", "+$150", "moonRock", i)
		WB.moonRocks[i] = rock
	end

	-- FUN 4: jump pads (low gravity super jumps)
	for _, jp in ipairs({ V(-14, 0, 22), V(40, 0, 10), V(-90, 0, -20), V(90, 0, 90) }) do
		local pad = vcyl(f, 0.6, 8, o + jp + V(0, 0.3, 0), C(80, 255, 180), M.Neon)
		pad.Name = "JumpPad"
		pad:SetAttribute("Boost", 130)
		vcyl(f, 0.4, 9.5, o + jp + V(0, 0.15, 0), C(60, 60, 65), M.Metal)
	end

	-- snack counter
	snackStand(f, o + V(44, 0, 62), o + V(20, 0, 48), "space")
	-- Mars and Jupiter
	local ok, err = pcall(buildPlanets, z)
	if not ok then
		warn("[WorldBuilder] planets failed: " .. tostring(err))
	end
end

------------------------------------------------------------------
-- Pets (anchored models; every client makes them follow their owner)
------------------------------------------------------------------
function WB.buildPet(def)
	local m = Instance.new("Model")
	m.Name = def.name
	local root = box(m, V(1, 0.2, 1), CFrame.new(0, 0.1, 0), Color3.new(1, 1, 1), SMOOTH, { Transparency = 1, Name = "Root", CanCollide = false, CanQuery = false })
	m.PrimaryPart = root
	local function p(size, pos, color, mat, rot, shape)
		local part = box(m, size, CFrame.new(pos) * (rot or CFrame.new()), color, mat or M.Fabric, { CanCollide = false, CanQuery = false, CanTouch = false })
		if shape then
			part.Shape = shape
			part.Size = size
		end
		return part
	end
	local black = C(20, 20, 20)
	local function eyes(y, zz, spread)
		p(V(0.22, 0.22, 0.1), V(-spread, y, zz), black, M.Glass)
		p(V(0.22, 0.22, 0.1), V(spread, y, zz), black, M.Glass)
	end
	local col = def.color
	local id = def.id
	if id == "dog" or id == "cat" or id == "bunny" then
		local s = id == "cat" and 0.85 or 1
		p(V(1.6, 1.2, 2.2) * s, V(0, 1.1, 0) * s, col)
		for _, x in ipairs({ -0.5, 0.5 }) do
			for _, zz in ipairs({ -0.7, 0.7 }) do
				p(V(0.4, 0.6, 0.4) * s, V(x, 0.3, zz) * s, col)
			end
		end
		p(V(1.2, 1.1, 1.1) * s, V(0, 2.0, -1.2) * s, col)
		eyes(2.15 * s, -1.76 * s, 0.28 * s)
		p(V(0.5, 0.35, 0.4) * s, V(0, 1.75, -1.85) * s, id == "dog" and C(60, 40, 30) or C(255, 170, 190))
		if id == "dog" then
			local ear = col:Lerp(black, 0.4)
			p(V(0.3, 0.8, 0.5), V(-0.68, 2.0, -1.2), ear)
			p(V(0.3, 0.8, 0.5), V(0.68, 2.0, -1.2), ear)
			p(V(0.25, 0.25, 0.9), V(0, 1.6, 1.4), col, nil, CFrame.Angles(math.rad(35), 0, 0))
		elseif id == "cat" then
			p(V(0.35, 0.45, 0.2) * s, V(-0.35, 2.75, -1.2) * s, col, nil, CFrame.Angles(0, 0, math.rad(15)))
			p(V(0.35, 0.45, 0.2) * s, V(0.35, 2.75, -1.2) * s, col, nil, CFrame.Angles(0, 0, math.rad(-15)))
			p(V(0.22, 1.4, 0.22) * s, V(0, 1.9, 1.2) * s, col, nil, CFrame.Angles(math.rad(-20), 0, 0))
		else
			p(V(0.28, 1.3, 0.25), V(-0.3, 3.1, -1.1), col)
			p(V(0.28, 1.3, 0.25), V(0.3, 3.1, -1.1), col)
			p(V(0.12, 0.9, 0.05), V(-0.3, 3.1, -1.24), C(255, 170, 200))
			p(V(0.12, 0.9, 0.05), V(0.3, 3.1, -1.24), C(255, 170, 200))
			p(V(0.6, 0.6, 0.6), V(0, 1.2, 1.2), Color3.new(1, 1, 1), nil, nil, Enum.PartType.Ball)
		end
	elseif id == "dragon" then
		p(V(1.6, 1.4, 2.4), V(0, 1.4, 0), col, SMOOTH)
		p(V(1.2, 0.9, 2), V(0, 1.15, -0.1), C(240, 220, 120), SMOOTH)
		p(V(1.2, 1.1, 1.6), V(0, 2.4, -1.4), col, SMOOTH)
		p(V(0.8, 0.5, 0.8), V(0, 2.2, -2.4), col, SMOOTH)
		eyes(2.65, -2.21, 0.35)
		p(V(0.2, 0.7, 0.2), V(-0.35, 3.2, -1.1), C(255, 230, 150), SMOOTH, CFrame.Angles(math.rad(20), 0, 0))
		p(V(0.2, 0.7, 0.2), V(0.35, 3.2, -1.1), C(255, 230, 150), SMOOTH, CFrame.Angles(math.rad(20), 0, 0))
		p(V(2.4, 0.15, 1.6), V(-1.9, 2.2, 0), C(255, 120, 60), SMOOTH, CFrame.Angles(0, 0, math.rad(-25)))
		p(V(2.4, 0.15, 1.6), V(1.9, 2.2, 0), C(255, 120, 60), SMOOTH, CFrame.Angles(0, 0, math.rad(25)))
		p(V(0.6, 0.6, 2), V(0, 1.2, 2), col, SMOOTH, CFrame.Angles(math.rad(-15), 0, 0))
		p(V(0.5, 0.5, 0.5), V(0, 1.5, 3), C(255, 120, 60), M.Neon)
		for _, x in ipairs({ -0.5, 0.5 }) do
			for _, zz in ipairs({ -0.7, 0.7 }) do
				p(V(0.4, 0.7, 0.4), V(x, 0.35, zz), col, SMOOTH)
			end
		end
	elseif id == "unicorn" then
		p(V(1.4, 1.4, 2.6), V(0, 1.9, 0), col, SMOOTH)
		for _, x in ipairs({ -0.45, 0.45 }) do
			for _, zz in ipairs({ -0.9, 0.9 }) do
				p(V(0.4, 1.2, 0.4), V(x, 0.6, zz), col, SMOOTH)
			end
		end
		p(V(0.8, 1.4, 0.8), V(0, 2.9, -1.2), col, SMOOTH, CFrame.Angles(math.rad(-25), 0, 0))
		p(V(0.8, 0.8, 1.3), V(0, 3.6, -1.8), col, SMOOTH)
		p(V(0.18, 1.0, 0.18), V(0, 4.4, -2.0), C(255, 210, 60), M.Neon, CFrame.Angles(math.rad(-25), 0, 0))
		eyes(3.75, -2.46, 0.3)
		local rainbow = { C(255, 60, 60), C(255, 160, 40), C(255, 230, 60), C(70, 220, 90), C(60, 140, 255), C(170, 80, 255) }
		for i, c in ipairs(rainbow) do
			p(V(0.3, 0.5, 0.35), V(0, 4.0 - i * 0.22, -1.6 + i * 0.25), c, M.Neon)
			p(V(0.25, 0.25, 0.5), V(0, 2.2 - i * 0.2, 1.4 + i * 0.12), c, M.Neon)
		end
	end
	label(root, def.name, 4.5, C(255, 240, 180), 5, 1)
	return m
end

------------------------------------------------------------------
-- Accessories made from parts (cap, sunglasses, chain, crown)
------------------------------------------------------------------
function WB.applyAccessories(character, list)
	local old = character:FindFirstChild("CustomAccs")
	if old then
		old:Destroy()
	end
	local head = character:FindFirstChild("Head")
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if not head or not list or #list == 0 then
		return
	end
	local m = Instance.new("Model")
	m.Name = "CustomAccs"
	local function piece(base, size, offset, color, mat)
		local p = Instance.new("Part")
		p.Size = size
		p.Color = color
		p.Material = mat or SMOOTH
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CFrame = base.CFrame * offset
		local w = Instance.new("WeldConstraint")
		w.Part0 = base
		w.Part1 = p
		w.Parent = p
		p.Parent = m
		return p
	end
	local hs = head.Size
	local hx, hy, hz = hs.X, hs.Y, hs.Z
	local gold = C(255, 200, 40)
	for _, id in ipairs(list) do
		if id == "cap" then
			local red = C(200, 30, 40)
			piece(head, V(hx * 1.1, hy * 0.32, hz * 1.1), CFrame.new(0, hy * 0.55, 0), red, M.Fabric)
			piece(head, V(hx * 0.95, hy * 0.06, hz * 0.6), CFrame.new(0, hy * 0.42, -hz * 0.78), red, M.Fabric)
		elseif id == "shades" then
			piece(head, V(hx * 1.04, hy * 0.2, hz * 0.08), CFrame.new(0, hy * 0.1, -hz * 0.53), C(15, 15, 20), M.Glass)
		elseif id == "chain" and torso then
			local ts = torso.Size
			for i = -3, 3 do
				piece(torso, V(0.22, 0.22, 0.12), CFrame.new(i * ts.X * 0.07, ts.Y * 0.4 - (3 - math.abs(i)) * 0.1, -ts.Z * 0.52), gold, M.Metal)
			end
			piece(torso, V(0.45, 0.45, 0.12), CFrame.new(0, ts.Y * 0.4 - 0.55, -ts.Z * 0.53), gold, M.Metal)
		elseif id == "crown" then
			piece(head, V(hx * 0.95, hy * 0.15, hz * 0.95), CFrame.new(0, hy * 0.58, 0), gold, M.Metal)
			for i = 0, 7 do
				local a = math.rad(i * 45)
				piece(head, V(0.25, 0.45, 0.25), CFrame.new(math.cos(a) * hx * 0.42, hy * 0.82, math.sin(a) * hz * 0.42), gold, M.Metal)
			end
			piece(head, V(0.25, 0.25, 0.1), CFrame.new(0, hy * 0.6, -hz * 0.49), C(255, 30, 60), M.Neon)
		end
	end
	m.Parent = character
end

------------------------------------------------------------------
-- Houses
------------------------------------------------------------------
function WB.buildHouse(plot, ownerName)
	local cf = plot.cf
	local m = Instance.new("Model")
	m.Name = ownerName .. "'s House"
	local wall = C(240, 236, 228)
	local W, D, H = 44, 34, 14
	box(m, V(W, 1, D), cf * CFrame.new(0, 0.9, 0), C(150, 110, 75), M.WoodPlanks)
	box(m, V(W, H, 1), cf * CFrame.new(0, H / 2, D / 2), wall, M.Concrete)
	box(m, V(1, H, D), cf * CFrame.new(-W / 2, H / 2, 0), wall, M.Concrete)
	box(m, V(1, H, D), cf * CFrame.new(W / 2, H / 2, 0), wall, M.Concrete)
	local side = (W - 8) / 2
	box(m, V(side, H, 0.6), cf * CFrame.new(-W / 2 + side / 2, H / 2, -D / 2), C(150, 180, 200), M.Glass, { Transparency = 0.5, Reflectance = 0.2 })
	box(m, V(side, H, 0.6), cf * CFrame.new(W / 2 - side / 2, H / 2, -D / 2), C(150, 180, 200), M.Glass, { Transparency = 0.5, Reflectance = 0.2 })
	box(m, V(8, H - 9, 1), cf * CFrame.new(0, 9 + (H - 9) / 2, -D / 2), wall, M.Concrete)
	box(m, V(W + 4, 1.5, D + 4), cf * CFrame.new(0, H + 0.75, 0), C(60, 60, 65), M.Concrete)
	box(m, V(W * 0.6, 10, D * 0.7), cf * CFrame.new(-W * 0.18, H + 6.5, D * 0.1), wall, M.Concrete)
	box(m, V(W * 0.6 - 2, 5, D * 0.7 + 0.2), cf * CFrame.new(-W * 0.18, H + 7, D * 0.1), C(150, 180, 200), M.Glass, { Reflectance = 0.2 })
	local sofaCol = C(90, 85, 95)
	box(m, V(12, 2, 4), cf * CFrame.new(-6, 2.4, 4), sofaCol, M.Fabric)
	box(m, V(12, 3, 1.2), cf * CFrame.new(-6, 3.9, 5.6), sofaCol, M.Fabric)
	box(m, V(12, 6.5, 0.5), cf * CFrame.new(-6, 6, -7.8), C(15, 15, 20), M.Glass)
	box(m, V(10, 2, 3), cf * CFrame.new(-6, 2.4, -6), C(60, 40, 30), M.Wood)
	local console = box(m, V(1.2, 2.5, 2.5), cf * CFrame.new(-2, 4.6, -6), C(245, 245, 250))
	label(console, "🎮 GameStation", 3, C(120, 200, 255), 8, 1.5)
	prompt(console, "Play Football 27 ⚽", "GameStation 5", "playGS")
	box(m, V(8, 2, 11), cf * CFrame.new(15, 2.4, 9), C(240, 240, 250), M.Fabric)
	box(m, V(8, 4, 1), cf * CFrame.new(15, 3.5, 15), C(120, 80, 50), M.Wood)
	box(m, V(24, 0.6, 12), cf * CFrame.new(-8, 0.4, -26), C(240, 240, 240), M.Marble)
	box(m, V(20, 0.7, 9), cf * CFrame.new(-8, 0.45, -26), C(40, 150, 200), M.Glass, { Transparency = 0.2 })
	box(m, V(14, 0.5, 18), cf * CFrame.new(18, 0.3, -26), C(80, 80, 85), M.Concrete)
	local nameSign = box(m, V(1, 1, 1), cf * CFrame.new(0, H + 14, -D / 2), wall, SMOOTH, { Transparency = 1, CanCollide = false })
	label(nameSign, "🏠 " .. ownerName .. "'s House", 2, C(255, 230, 120), 20, 3)
	m.Parent = WORLD
	return m, cf * CFrame.new(0, 4, -10)
end

------------------------------------------------------------------
-- Lighting: modern, realistic look
------------------------------------------------------------------
local function setupLighting()
	pcall(function()
		-- ShadowMap: sun shadows like Future, but much lighter for phones and consoles
		Lighting.Technology = Enum.Technology.ShadowMap
	end)
	Lighting.ClockTime = 14.5
	Lighting.GeographicLatitude = 35
	Lighting.Brightness = 3
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 0.6
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.15
	Lighting.Ambient = C(40, 40, 45)
	Lighting.OutdoorAmbient = C(125, 128, 138)
	Lighting.ExposureCompensation = 0.1
	for _, c in ipairs(Lighting:GetChildren()) do
		if c:IsA("PostEffect") or c:IsA("Atmosphere") then
			c:Destroy()
		end
	end
	local atm = Instance.new("Atmosphere")
	atm.Density = 0.32
	atm.Offset = 0.2
	atm.Color = C(200, 210, 225)
	atm.Decay = C(110, 125, 150)
	atm.Glare = 0.25
	atm.Haze = 1.4
	atm.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.5
	bloom.Size = 28
	bloom.Threshold = 1.4
	bloom.Parent = Lighting
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Brightness = 0.02
	cc.Contrast = 0.12
	cc.Saturation = 0.08
	cc.TintColor = C(255, 251, 246)
	cc.Parent = Lighting
	local rays = Instance.new("SunRaysEffect")
	rays.Intensity = 0.05
	rays.Spread = 0.6
	rays.Parent = Lighting
	pcall(function()
		local clouds = Instance.new("Clouds")
		clouds.Cover = 0.5
		clouds.Density = 0.5
		clouds.Parent = Terrain
	end)
	pcall(function()
		Terrain:SetMaterialColor(M.Grass, C(88, 118, 62))
		Terrain:SetMaterialColor(M.Pavement, C(168, 165, 158))
		Terrain:SetMaterialColor(M.Sand, C(222, 203, 163))
		Terrain:SetMaterialColor(M.Concrete, C(150, 150, 150))
		Terrain:SetMaterialColor(M.Ground, C(125, 105, 80))
		Terrain:SetMaterialColor(M.Slate, C(140, 140, 145))
		Terrain:SetMaterialColor(M.Cobblestone, C(135, 128, 120))
	end)
	pcall(function()
		Terrain.WaterColor = C(22, 88, 112)
		Terrain.WaterTransparency = 0.42
		Terrain.WaterReflectance = 0.3
		Terrain.WaterWaveSize = 0.18
		Terrain.WaterWaveSpeed = 8
	end)
end

------------------------------------------------------------------
-- INTERNATIONAL SCHOOLS 🏫 (one per city, on open ground outside the centre)
-- campus: 240 x 200 studs, front gate at -Z facing the city.
-- main building, classroom (join a class = quiz), swimming pool, playground,
-- football pitch + running track, basketball court, café, school bus, students
------------------------------------------------------------------
local SCHOOLS = {
	home = { name = "Sunny City International School", roof = "flat", wall = C(245, 245, 240), accent = C(40, 150, 220), trim = C(255, 200, 40), mat = SMOOTH, trees = "tree",
		lesson = "Today: SCIENCE 🔬\nPlants make oxygen from sunlight!\nHomework: water a plant 🌱" },
	spain = { name = "Escuela Internacional Sol y Mar", roof = "tile", wall = C(238, 218, 175), accent = C(200, 90, 50), trim = C(255, 255, 255), mat = SMOOTH, trees = "palm",
		lesson = "Today: SPANISH\nHola = Hello\nGracias = Thank you\n¡Vamos a jugar! = Let's play!" },
	madrid = { name = "Colegio Internacional Plaza Real", roof = "tile", wall = C(240, 226, 200), accent = C(150, 60, 50), trim = C(255, 255, 255), mat = SMOOTH, trees = "tree",
		lesson = "Today: SPANISH\nBuenos días = Good morning\nAmigo = Friend\nEscuela = School" },
	usa = { name = "Hudson Star International School", roof = "gable", wall = C(150, 72, 55), accent = C(240, 240, 235), trim = C(240, 240, 235), mat = M.Brick, trees = "tree",
		lesson = "Today: ENGLISH & MATHS\n12 x 12 = 144\nThe Statue of Liberty is 93 m tall!" },
	japan = { name = "Sakura Sky International School", roof = "pagoda", wall = C(246, 242, 235), accent = C(200, 40, 60), trim = C(60, 60, 65), mat = SMOOTH, trees = "cherry",
		lesson = "Today: JAPANESE\nKonnichiwa = Hello\nArigatou = Thank you\nTomodachi = Friend" },
	france = { name = "École Internationale Lumière", roof = "mansard", wall = C(232, 222, 200), accent = C(80, 95, 115), trim = C(250, 246, 236), mat = M.Limestone, trees = "tree",
		lesson = "Today: FRENCH\nBonjour = Hello\nMerci = Thank you\nAmi = Friend" },
	dubai = { name = "Golden Dune International School", roof = "flat", fins = true, wall = C(250, 248, 242), accent = C(212, 175, 55), trim = C(212, 175, 55), mat = SMOOTH, trees = "palm",
		lesson = "Today: ARABIC\nMarhaba = Hello\nShukran = Thank you\nThe tallest tower here is over 800 m!" },
	brazil = { name = "Escola Internacional Beija-Flor", roof = "tile", wall = C(255, 214, 120), accent = C(30, 150, 90), trim = C(255, 255, 255), mat = SMOOTH, trees = "palm",
		lesson = "Today: PORTUGUESE\nOlá = Hello\nObrigado = Thank you\nThe Amazon is the biggest rainforest!" },
	london = { name = "Thames Bridge International School", roof = "gable", clock = true, wall = C(130, 62, 46), accent = C(240, 240, 235), trim = C(240, 240, 235), mat = M.Brick, trees = "tree",
		lesson = "Today: HISTORY\nBig Ben's bell weighs 13.7 tonnes!\nCheerio = Goodbye" },
	egypt = { name = "Nile Lotus International School", roof = "dome", arches = true, wall = C(226, 200, 150), accent = C(40, 110, 140), trim = C(250, 240, 220), mat = M.Sandstone, trees = "palm",
		lesson = "Today: HISTORY\nThe pyramids are 4,500 years old!\nAhlan = Hello" },
	india = { name = "Peacock Garden International School", roof = "chhatri", arches = true, wall = C(190, 92, 62), accent = C(245, 240, 230), trim = C(245, 240, 230), mat = M.Sandstone, trees = "tree",
		lesson = "Today: HINDI\nNamaste = Hello\nDhanyavaad = Thank you\nDost = Friend" },
	saudi = { name = "Oasis Gardens International School", roof = "dome", arches = true, wall = C(214, 190, 150), accent = C(0, 110, 80), trim = C(250, 244, 230), mat = M.Sandstone, trees = "palm",
		lesson = "Today: ARABIC\nAhlan wa sahlan = Welcome\nShukran = Thank you\nDates grow on palm trees!" },
}
WB.schools = {}

-- look for a flat, empty, dry spot in the city's outskirts (checked after every city is built)
local function findSchoolSite(z)
	local o = z.origin
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { Terrain, TrafficFolder }
	params.MaxParts = 1
	local best, bestScore
	for _, r in ipairs({ 700, 820, 940, 1060, 1180 }) do
		for k = 0, 15 do
			local a = k * math.pi / 8
			local c = o + V(math.floor(math.cos(a) * r / 4 + 0.5) * 4, 0, math.floor(math.sin(a) * r / 4 + 0.5) * 4)
			-- the gate (-Z) faces the city, in 90 degree steps
			local to = o - c
			local yaw
			if math.abs(to.X) > math.abs(to.Z) then
				yaw = to.X > 0 and -math.pi / 2 or math.pi / 2
			else
				yaw = to.Z > 0 and math.pi or 0
			end
			local cf = CFrame.new(c) * CFrame.Angles(0, yaw, 0)
			local ok = #workspace:GetPartBoundsInBox(cf * CFrame.new(0, 45, 0), V(276, 110, 236), params) == 0
			local lo, hi = math.huge, -math.huge
			if ok then
				for i = -2, 2 do
					for j = -2, 2 do
						local y, mat = groundY((cf * CFrame.new(i * 62, 0, j * 52)).Position)
						if mat == nil or mat == M.Water then
							ok = false
						end
						lo, hi = math.min(lo, y), math.max(hi, y)
					end
				end
			end
			if ok and lo > o.Y - 3 and hi < o.Y + 16 then
				local score = (hi - lo) + r / 150
				if not bestScore or score < bestScore then
					best, bestScore = cf, score
				end
			end
		end
	end
	return best
end

local function buildSchool(z, cf, st)
	local f = folder("School", z.folder)
	local function at(x, y, zz)
		return cf * CFrame.new(x, y, zz)
	end
	local function P(size, x, y, zz, color, mat, extra)
		return box(f, size, at(x, y, zz), color, mat or SMOOTH, extra)
	end
	local function flat(sx, sz, x, zz, color, mat)
		return P(V(sx, 0.3, sz), x, 0.3, zz, color, mat)
	end
	local glassC = C(45, 70, 95)
	local metal = C(60, 62, 68)
	local NC = { CanCollide = false }

	-- level the ground
	local _, gmat = groundY(cf.Position)
	local okMat = { [M.Grass] = true, [M.Sand] = true, [M.Sandstone] = true, [M.Ground] = true, [M.LeafyGrass] = true, [M.Concrete] = true, [M.Pavement] = true }
	-- a green, watered lawn on every campus (even in the desert cities) instead of bare sand
	local ground = (gmat == M.LeafyGrass) and gmat or M.Grass
	local _ = okMat
	Terrain:FillBlock(cf * CFrame.new(0, 40, 0), V(272, 80, 232), M.Air)
	Terrain:FillBlock(cf * CFrame.new(0, -4, 0), V(272, 8, 232), ground)

	-- fence with the gate at the front
	local function fence(x1, z1, x2, z2)
		local a, b = at(x1, 0, z1).Position, at(x2, 0, z2).Position
		local len = (b - a).Magnitude
		local c = CFrame.lookAt((a + b) / 2, b)
		box(f, V(1.2, 2.4, len), c * CFrame.new(0, 1.2, 0), st.wall, st.mat)
		box(f, V(0.4, 0.4, len), c * CFrame.new(0, 5.6, 0), metal, M.Metal)
		for d = 0, len, 8 do
			box(f, V(0.3, 3.4, 0.3), c * CFrame.new(0, 4, -len / 2 + d), metal, M.Metal)
		end
	end
	fence(-120, -100, -14, -100)
	fence(14, -100, 120, -100)
	fence(120, -100, 120, 100)
	fence(120, 100, -120, 100)
	fence(-120, 100, -120, -100)
	for _, x in ipairs({ -14, 14 }) do
		P(V(4, 13, 4), x, 6.5, -100, st.accent, st.mat)
		ball(f, 2.4, at(x, 13.6, -100).Position, st.trim, SMOOTH)
	end
	P(V(32, 3.4, 2.4), 0, 14.3, -100, st.accent, st.mat)
	sign(f, "🏫 " .. string.upper(st.name), at(0, 14.3, -101.3), V(30, 2.8, 0.3), st.accent, C(255, 255, 255))
	sign(f, "Welcome, students! 👋", at(0, 14.3, -98.7) * CFrame.Angles(0, math.pi, 0), V(24, 2.6, 0.3), st.accent, C(255, 255, 255))

	-- front plaza, walkways, flagpole, direction sign
	flat(28, 62, 0, -70, C(205, 200, 190), M.Pavement)
	flat(232, 8, 0, -32, C(205, 200, 190), M.Pavement)
	flat(8, 70, 0, 4, C(205, 200, 190), M.Pavement)
	vcyl(f, 26, 0.6, at(22, 13, -88).Position, C(220, 220, 225), M.Metal)
	P(V(0.2, 4, 6.5), 22, 23.5, -84.8, st.accent, SMOOTH, NC)
	P(V(0.22, 1.2, 6.5), 22, 23.5, -84.8, st.trim, SMOOTH, NC)
	sign(f, "📚 Classroom   🏊 Pool   🛝 Playground\n⚽ Sports   🏀 Court   🍔 Café", at(-8, 4.5, -56), V(14, 4.4, 0.3), C(30, 40, 60), C(255, 255, 255))
	vcyl(f, 4, 0.4, at(-8, 1.5, -55.7).Position, metal, M.Metal)

	-- MAIN BUILDING (3 floors)
	local W, D, FH, NF = 100, 28, 11, 3
	local bx, bz = -62, -64
	local H = FH * NF
	P(V(W, H, D), bx, H / 2, bz, st.wall, st.mat)
	for fl = 1, NF do
		local y = (fl - 1) * FH + FH * 0.55
		for _, side in ipairs({ -1, 1 }) do
			local zf = bz + side * (D / 2 + 0.15)
			if st.arches then
				for x = bx - W / 2 + 6, bx + W / 2 - 6, 8 do
					P(V(4, 5, 0.3), x, y - 0.5, zf, glassC, M.Glass)
					local cap = box(f, V(0.3, 4, 4), at(x, y + 2, zf) * CFrame.Angles(0, math.pi / 2, 0), glassC, M.Glass)
					cap.Shape = Enum.PartType.Cylinder
					P(V(5, 0.5, 0.6), x, y - 3.2, zf, st.trim, SMOOTH)
				end
			else
				P(V(W - 4, 5, 0.3), bx, y, zf, glassC, M.Glass, { Reflectance = 0.2 })
				if not st.fins then
					for x = bx - W / 2 + 2, bx + W / 2 - 2, 6 do
						P(V(0.5, 5.2, 0.5), x, y, zf, st.trim, SMOOTH)
					end
				end
			end
		end
		if fl < NF then
			P(V(W + 0.8, 0.8, D + 0.8), bx, fl * FH, bz, st.accent, SMOOTH)
		end
	end
	if st.fins then -- Dubai: tall golden fins
		for x = bx - W / 2 + 2, bx + W / 2 - 2, 5 do
			P(V(0.6, H, 1.6), x, H / 2, bz - D / 2 - 0.8, st.accent, M.Metal, { Reflectance = 0.25 })
		end
	end
	-- entrance with canopy
	P(V(10, 8, 0.4), bx, 4, bz - D / 2 - 0.35, C(30, 40, 50), M.Glass)
	P(V(18, 0.8, 8), bx, 9, bz - D / 2 - 4, st.accent, SMOOTH)
	for _, x in ipairs({ -8, 8 }) do
		vcyl(f, 9, 0.8, at(bx + x, 4.5, bz - D / 2 - 7.5).Position, st.trim, SMOOTH)
	end
	sign(f, st.name, at(bx, H - 3.5, bz - D / 2 - 0.45), V(64, 4.2, 0.3), st.wall, st.accent)
	-- roof
	local roofC = st.accent
	if st.roof == "flat" then
		P(V(W + 0.6, 1.6, D + 0.6), bx, H + 0.8, bz, st.accent, SMOOTH)
		for x = bx - 40, bx + 40, 10 do
			box(f, V(8, 0.3, 5), at(x, H + 2.2, bz + 4) * CFrame.Angles(math.rad(20), 0, 0), C(30, 50, 90), M.Glass)
		end
	elseif st.roof == "gable" or st.roof == "tile" then
		local rc = st.roof == "tile" and C(175, 85, 55) or C(70, 70, 78)
		local rh = st.roof == "tile" and 7 or 9
		wedge(f, V(W + 2, rh, D / 2 + 1), at(bx, H + rh / 2, bz - D / 4 - 0.5), rc, M.Slate)
		wedge(f, V(W + 2, rh, D / 2 + 1), at(bx, H + rh / 2, bz + D / 4 + 0.5) * CFrame.Angles(0, math.pi, 0), rc, M.Slate)
		for _, x in ipairs({ bx - 30, bx + 30 }) do
			P(V(3, 6, 3), x, H + rh, bz + 3, st.wall, st.mat)
		end
		if st.clock then -- London: a little clock tower
			P(V(10, 22, 10), bx, H + 11, bz, st.wall, st.mat)
			P(V(11, 1, 11), bx, H + 22, bz, st.accent, SMOOTH)
			wedge(f, V(11, 7, 5.5), at(bx, H + 26, bz - 2.75), C(70, 70, 78), M.Slate)
			wedge(f, V(11, 7, 5.5), at(bx, H + 26, bz + 2.75) * CFrame.Angles(0, math.pi, 0), C(70, 70, 78), M.Slate)
			local face = box(f, V(0.4, 7, 7), at(bx, H + 16, bz - 5.2) * CFrame.Angles(0, math.pi / 2, 0), C(245, 240, 220), SMOOTH)
			face.Shape = Enum.PartType.Cylinder
			P(V(0.4, 3, 0.3), bx, H + 17.2, bz - 5.45, C(20, 20, 20))
			P(V(2.4, 0.4, 0.3), bx + 1, H + 16, bz - 5.45, C(20, 20, 20))
		end
	elseif st.roof == "mansard" then
		local zinc = C(95, 110, 125)
		wedge(f, V(W + 1, 7, 5), at(bx, H + 3.5, bz - D / 2 + 2), zinc, M.Slate)
		wedge(f, V(W + 1, 7, 5), at(bx, H + 3.5, bz + D / 2 - 2) * CFrame.Angles(0, math.pi, 0), zinc, M.Slate)
		P(V(W, 7, D - 9.8), bx, H + 3.5, bz, zinc, M.Slate)
		P(V(W - 1, 0.6, D - 9), bx, H + 7.2, bz, C(70, 80, 92), M.Slate)
		for x = bx - W / 2 + 8, bx + W / 2 - 8, 12 do
			P(V(3.4, 3.6, 2.4), x, H + 3.6, bz - D / 2 + 2.4, st.trim, st.mat)
			P(V(2.2, 2.4, 0.2), x, H + 3.4, bz - D / 2 + 1.15, glassC, M.Glass)
		end
		for _, x in ipairs({ bx - 34, bx - 12, bx + 12, bx + 34 }) do
			P(V(2.5, 4, 2), x, H + 9, bz + 2, C(200, 120, 90), M.Brick)
		end
	elseif st.roof == "dome" then
		P(V(W + 0.6, 1.6, D + 0.6), bx, H + 0.8, bz, st.accent, SMOOTH)
		for x = bx - W / 2 + 1, bx + W / 2 - 1, 4 do -- crenellations
			P(V(1.8, 1.4, 0.8), x, H + 2.2, bz - D / 2, st.wall, st.mat)
		end
		vcyl(f, 4, 16, at(bx, H + 3, bz).Position, st.wall, st.mat)
		ball(f, 18, at(bx, H + 5, bz).Position, st.accent, SMOOTH)
		vcyl(f, 3, 0.5, at(bx, H + 15.5, bz).Position, C(212, 175, 55), M.Metal)
		for _, x in ipairs({ bx - 36, bx + 36 }) do
			ball(f, 8, at(x, H + 1.6, bz).Position, st.accent, SMOOTH)
		end
	elseif st.roof == "chhatri" then
		P(V(W + 0.6, 1.6, D + 0.6), bx, H + 0.8, bz, st.accent, st.mat)
		local function chhatri(x, zz, s)
			P(V(s + 1, 0.6, s + 1), x, H + 1.9, zz, st.accent, SMOOTH)
			for _, dx in ipairs({ -s / 2, s / 2 }) do
				for _, dz in ipairs({ -s / 2, s / 2 }) do
					P(V(0.6, s * 0.9, 0.6), x + dx, H + 2.2 + s * 0.45, zz + dz, st.accent, SMOOTH)
				end
			end
			P(V(s + 1.6, 0.6, s + 1.6), x, H + 2.4 + s * 0.9, zz, st.accent, SMOOTH)
			ball(f, s * 1.05, at(x, H + 2.7 + s * 0.9, zz).Position, st.accent, SMOOTH)
			vcyl(f, s * 0.4, 0.3, at(x, H + 3 + s * 1.5, zz).Position, C(212, 175, 55), M.Metal)
		end
		for _, x in ipairs({ bx - W / 2 + 5, bx + W / 2 - 5 }) do
			for _, zz in ipairs({ bz - D / 2 + 5, bz + D / 2 - 5 }) do
				chhatri(x, zz, 5)
			end
		end
		vcyl(f, 5, 14, at(bx, H + 3.5, bz).Position, st.accent, SMOOTH)
		ball(f, 15, at(bx, H + 6.5, bz).Position, st.accent, SMOOTH)
		vcyl(f, 3, 0.5, at(bx, H + 15, bz).Position, C(212, 175, 55), M.Metal)
	elseif st.roof == "pagoda" then
		local dark = C(55, 58, 66)
		P(V(W + 8, 1, D + 8), bx, H + 0.5, bz, dark, M.Slate)
		P(V(W - 20, 5, D - 8), bx, H + 3.5, bz, st.wall, st.mat)
		P(V(W - 12, 1, D), bx, H + 6.5, bz, dark, M.Slate)
		for _, x in ipairs({ -1, 1 }) do
			for _, zz in ipairs({ -1, 1 }) do
				P(V(3, 0.8, 3), bx + x * (W / 2 + 4), H + 1.1, bz + zz * (D / 2 + 4), dark, M.Slate)
			end
		end
	end

	-- CLASSROOM pavilion (you can walk in, sit at a desk, and join the class)
	local cx, cz, CW, CD, CH = 40, -67, 56, 34, 12
	local floorC = C(196, 170, 135)
	P(V(CW, 0.4, CD), cx, 0.3, cz, floorC, M.WoodPlanks)
	P(V(CW, CH, 1), cx, CH / 2, cz + CD / 2 - 0.5, st.wall, st.mat) -- back wall (whiteboard)
	for _, x in ipairs({ cx - CW / 2 + 0.5, cx + CW / 2 - 0.5 }) do
		P(V(1, CH, CD), x, CH / 2, cz, st.wall, st.mat)
		P(V(1.2, 4, CD - 8), x, 7, cz, glassC, M.Glass) -- side windows
	end
	local fz = cz - CD / 2 + 0.3
	P(V(CW / 2 - 4, 3, 0.6), cx - CW / 4 - 2, 1.5, fz, st.wall, st.mat)
	P(V(CW / 2 - 4, 3, 0.6), cx + CW / 4 + 2, 1.5, fz, st.wall, st.mat)
	P(V(CW / 2 - 4, CH - 3, 0.5), cx - CW / 4 - 2, 3 + (CH - 3) / 2, fz, C(150, 190, 215), M.Glass, { Transparency = 0.45 })
	P(V(CW / 2 - 4, CH - 3, 0.5), cx + CW / 4 + 2, 3 + (CH - 3) / 2, fz, C(150, 190, 215), M.Glass, { Transparency = 0.45 })
	P(V(8, 3, 0.6), cx, CH - 1.5, fz, st.wall, st.mat) -- over the door
	P(V(CW + 2, 1, CD + 2), cx, CH + 0.5, cz, st.accent, SMOOTH) -- roof
	sign(f, "📚 CLASSROOM — walk in & join the class!", at(cx, CH + 2.4, fz - 0.4), V(26, 2.4, 0.3), st.accent, C(255, 255, 255))
	-- whiteboard with today's lesson (in the city's language)
	sign(f, st.lesson, at(cx, 6.5, cz + CD / 2 - 1.15), V(24, 7, 0.3), C(30, 62, 44), C(255, 255, 255))
	P(V(25, 0.4, 0.8), cx, 2.8, cz + CD / 2 - 1.4, C(160, 160, 165), M.Metal)
	sign(f, "🌍 DreamLife World Map\nSunny City • Barcelona • Madrid • New York • Tokyo • Paris\nDubai • Rio • London • Cairo • Agra • Riyadh",
		at(cx - CW / 2 + 1.15, 7, cz) * CFrame.Angles(0, -math.pi / 2, 0), V(20, 5, 0.3), C(30, 90, 160), C(255, 255, 255))
	-- teacher's desk with the class prompt, and the teacher
	local desk = P(V(8, 3, 3), cx + 6, 1.8, cz + CD / 2 - 6, C(120, 80, 50), M.Wood)
	ball(f, 1.6, at(cx + 8.5, 4.2, cz + CD / 2 - 6).Position, C(60, 120, 200), SMOOTH)
	local pp = prompt(desk, "Join class 📚", st.name, "schoolClass", z.id)
	pp.MaxActivationDistance = 16
	local tp = at(cx - 2, 0.45, cz + CD / 2 - 5).Position
	addPerson({ zone = z.id, cf = CFrame.lookAt(tp, tp + cf.LookVector), wave = true })
	-- 16 student desks facing the board (+Z); chairs are real seats
	for _, x in ipairs({ cx - 20, cx - 11, cx + 11, cx + 20 }) do
		for _, zz in ipairs({ cz - 11, cz - 5, cz + 1, cz + 7 }) do
			P(V(5, 0.3, 2.6), x, 3, zz, C(225, 200, 160), M.Wood)
			P(V(4.6, 2.6, 0.3), x, 1.7, zz + 1.1, C(90, 90, 95), M.Metal)
			local seat = Instance.new("Seat")
			seat.Anchored = true
			seat.Size = V(2.2, 0.4, 2)
			seat.CFrame = at(x, 1.7, zz - 2.4) * CFrame.Angles(0, math.pi, 0)
			seat.Color = st.accent
			seat.Material = SMOOTH
			seat.Parent = f
			P(V(2.2, 2.2, 0.3), x, 3, zz - 3.5, st.accent, SMOOTH)
		end
	end
	for _, x in ipairs({ cx - 14, cx + 14 }) do
		P(V(10, 0.2, 2), x, CH - 0.3, cz, C(255, 255, 245), M.Neon, NC)
	end

	-- SWIMMING POOL (real water, tiled, diving board, lane ropes, loungers, lifeguard chair)
	local px, pz, PW, PD = -72, 8, 48, 24
	local tile, edge = C(70, 170, 215), C(245, 245, 240)
	local deckC = C(232, 226, 214)
	Terrain:FillBlock(at(px, -4, pz), V(PW, 8, PD), M.Air)
	Terrain:FillBlock(at(px, -4, pz), V(PW, 8, PD), M.Water)
	P(V(PW, 0.4, PD), px, -7.8, pz, tile, SMOOTH)
	P(V(PW, 8.6, 0.4), px, -3.7, pz - PD / 2, tile, SMOOTH)
	P(V(PW, 8.6, 0.4), px, -3.7, pz + PD / 2, tile, SMOOTH)
	P(V(0.4, 8.6, PD), px - PW / 2, -3.7, pz, tile, SMOOTH)
	P(V(0.4, 8.6, PD), px + PW / 2, -3.7, pz, tile, SMOOTH)
	for k = -1, 1 do -- lane lines on the floor
		P(V(PW - 6, 0.05, 0.6), px, -7.55, pz + k * 6, C(20, 50, 120), SMOOTH)
	end
	flat(12, 44, px - PW / 2 - 6, pz, deckC, M.Pavement)
	flat(12, 44, px + PW / 2 + 6, pz, deckC, M.Pavement)
	flat(PW, 10, px, pz - PD / 2 - 5, deckC, M.Pavement)
	flat(PW, 10, px, pz + PD / 2 + 5, deckC, M.Pavement)
	P(V(PW + 2, 0.35, 1), px, 0.35, pz - PD / 2 - 0.5, edge, SMOOTH)
	P(V(PW + 2, 0.35, 1), px, 0.35, pz + PD / 2 + 0.5, edge, SMOOTH)
	P(V(1, 0.35, PD), px - PW / 2 - 0.5, 0.35, pz, edge, SMOOTH)
	P(V(1, 0.35, PD), px + PW / 2 + 0.5, 0.35, pz, edge, SMOOTH)
	for _, k in ipairs({ -6, 0, 6 }) do -- floating lane ropes
		for x = px - PW / 2 + 2, px + PW / 2 - 2, 3 do
			local b = ball(f, 0.7, at(x, 0.1, pz + k).Position, (math.floor(x) % 2 == 0) and C(220, 40, 40) or C(250, 250, 250), SMOOTH, { CanCollide = false })
			b.Name = "LaneFloat"
		end
	end
	-- diving board (bouncy!)
	P(V(3, 3, 3), px - PW / 2 - 4, 1.8, pz, C(200, 200, 205), M.Metal)
	local board = P(V(10, 0.4, 2.6), px - PW / 2 + 1.5, 3.4, pz, C(40, 120, 200), SMOOTH)
	board:SetAttribute("Bounce", 70)
	-- ladders
	for _, zz in ipairs({ pz - 6, pz + 6 }) do
		for _, dz in ipairs({ -0.8, 0.8 }) do
			vcyl(f, 6, 0.25, at(px + PW / 2 - 0.6, -1.5, zz + dz).Position, C(210, 210, 215), M.Metal)
		end
	end
	-- lifeguard chair
	for _, dx in ipairs({ -1.2, 1.2 }) do
		P(V(0.4, 6, 0.4), px + 6 + dx, 3.4, pz + PD / 2 + 6, C(240, 240, 240), SMOOTH)
	end
	local lg = Instance.new("Seat")
	lg.Anchored = true
	lg.Size = V(3, 0.4, 2)
	lg.CFrame = at(px + 6, 6.5, pz + PD / 2 + 6)
	lg.Color = C(220, 40, 40)
	lg.Parent = f
	P(V(3, 2.4, 0.3), px + 6, 7.8, pz + PD / 2 + 7, C(220, 40, 40), SMOOTH)
	-- loungers and umbrellas on the side deck
	for k, zz in ipairs({ pz - 15, pz - 5, pz + 5, pz + 15 }) do
		local lx = px + PW / 2 + 6
		P(V(2.4, 0.6, 5), lx, 1.1, zz, C(250, 250, 250), SMOOTH)
		wedge(f, V(2.4, 1.6, 1.6), at(lx, 2.2, zz + 2.6) * CFrame.Angles(0, math.pi, 0), C(250, 250, 250), SMOOTH)
		P(V(2.2, 0.15, 4.6), lx, 1.45, zz, k % 2 == 0 and st.accent or C(250, 200, 60), M.Fabric)
		if k % 2 == 1 then
			vcyl(f, 8, 0.3, at(lx + 3.4, 4.3, zz + 5).Position, C(230, 230, 230), M.Metal)
			local um = box(f, V(0.4, 7, 7), at(lx + 3.4, 8.2, zz + 5) * CFrame.Angles(0, 0, math.pi / 2), st.accent, M.Fabric)
			um.Shape = Enum.PartType.Cylinder
		end
	end
	sign(f, "🏊 SWIMMING POOL", at(px, 6, pz - PD / 2 - 9.5), V(16, 2.4, 0.3), C(20, 110, 180), C(255, 255, 255))
	vcyl(f, 5, 0.4, at(px, 2.5, pz - PD / 2 - 9.2).Position, metal, M.Metal)

	-- PLAYGROUND (soft floor, tower with slide + climbing truss, swings, trampoline, seesaw, spring riders, sandpit)
	local gx, gz = 0, 30
	P(V(54, 0.3, 50), gx, 0.3, gz, C(80, 160, 90), M.Fabric)
	P(V(56, 0.25, 52), gx, 0.22, gz, C(240, 140, 40), M.Fabric)
	local colours = { C(230, 60, 60), C(250, 200, 40), C(60, 140, 230), C(70, 190, 100) }
	-- tower with a slide
	local tx, tz = gx - 14, gz - 8
	for _, dx in ipairs({ -3.5, 3.5 }) do
		for _, dz in ipairs({ -3.5, 3.5 }) do
			P(V(0.8, 14, 0.8), tx + dx, 7, tz + dz, colours[1], SMOOTH)
		end
	end
	P(V(8, 0.6, 8), tx, 8, tz, colours[2], SMOOTH)
	wedge(f, V(9, 3, 4.5), at(tx, 15.5, tz - 2.25), colours[3], SMOOTH)
	wedge(f, V(9, 3, 4.5), at(tx, 15.5, tz + 2.25) * CFrame.Angles(0, math.pi, 0), colours[3], SMOOTH)
	for _, dz in ipairs({ -3.8, 3.8 }) do
		P(V(8, 2.4, 0.3), tx, 9.6, tz + dz, colours[4], SMOOTH)
	end
	local truss = Instance.new("TrussPart")
	truss.Anchored = true
	truss.Size = V(2, 8, 2)
	truss.CFrame = at(tx - 5, 4.15, tz)
	truss.Color = colours[1]
	truss.Parent = f
	local top, bot = at(tx + 4, 8.3, tz).Position, at(tx + 18, 0.8, tz).Position
	local len = (bot - top).Magnitude
	local sl = CFrame.lookAt((top + bot) / 2, bot)
	box(f, V(3.2, 0.4, len), sl, colours[2], SMOOTH)
	box(f, V(0.4, 1.2, len), sl * CFrame.new(-1.6, 0.6, 0), colours[1], SMOOTH)
	box(f, V(0.4, 1.2, len), sl * CFrame.new(1.6, 0.6, 0), colours[1], SMOOTH)
	-- swings (sit on them!)
	local sx, sz = gx + 12, gz + 14
	P(V(14, 0.6, 0.6), sx, 10, sz, colours[3], M.Metal)
	for _, dx in ipairs({ -7, 7 }) do
		for _, dz in ipairs({ -2, 2 }) do
			local a, b = at(sx + dx, 10, sz).Position, at(sx + dx, 0.4, sz + dz).Position
			box(f, V(0.5, 0.5, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), colours[3], M.Metal)
		end
	end
	for k, dx in ipairs({ -3.5, 0, 3.5 }) do
		for _, ox in ipairs({ -0.9, 0.9 }) do
			P(V(0.12, 7.4, 0.12), sx + dx + ox, 6.2, sz, C(160, 160, 165), M.Metal, NC)
		end
		local sw = Instance.new("Seat")
		sw.Anchored = true
		sw.Size = V(2.2, 0.3, 1.4)
		sw.CFrame = at(sx + dx, 2.4, sz)
		sw.Color = colours[k]
		sw.Parent = f
	end
	-- trampoline
	local tr = box(f, V(0.6, 10, 10), at(gx + 14, 1.2, gz - 10) * CFrame.Angles(0, 0, math.pi / 2), C(30, 30, 35), M.Fabric)
	tr.Shape = Enum.PartType.Cylinder
	tr:SetAttribute("Bounce", 85)
	local trim = box(f, V(0.5, 11, 11), at(gx + 14, 1.0, gz - 10) * CFrame.Angles(0, 0, math.pi / 2), colours[3], SMOOTH)
	trim.Shape = Enum.PartType.Cylinder
	sign(f, "🤸 TRAMPOLINE — jump on!", at(gx + 14, 5, gz - 16), V(10, 1.6, 0.3), colours[3], C(255, 255, 255))
	vcyl(f, 4, 0.3, at(gx + 14, 2, gz - 15.8).Position, metal, M.Metal)
	-- seesaw
	P(V(1, 1.6, 1), gx - 2, 1.1, gz + 16, colours[4], SMOOTH)
	box(f, V(1.2, 0.4, 12), at(gx - 2, 2.1, gz + 16) * CFrame.Angles(math.rad(10), 0, 0), colours[2], SMOOTH)
	for _, dz in ipairs({ -5, 5 }) do
		local ss = Instance.new("Seat")
		ss.Anchored = true
		ss.Size = V(1.4, 0.3, 1.4)
		ss.CFrame = at(gx - 2, dz < 0 and 3.3 or 1.6, gz + 16 + dz) * CFrame.Angles(math.rad(10), 0, 0)
		ss.Color = colours[1]
		ss.Parent = f
	end
	-- spring riders
	for k, dx in ipairs({ -22, -16 }) do
		vcyl(f, 1.6, 0.8, at(gx + dx, 1.2, gz + 18).Position, C(150, 150, 155), M.Metal)
		ball(f, 2.4, at(gx + dx, 2.8, gz + 18).Position, colours[k + 1], SMOOTH)
		local rs = Instance.new("Seat")
		rs.Anchored = true
		rs.Size = V(1.4, 0.3, 1.6)
		rs.CFrame = at(gx + dx, 3.9, gz + 18)
		rs.Color = colours[k + 1]
		rs.Transparency = 0.2
		rs.Parent = f
	end
	-- sandpit
	P(V(10, 0.25, 10), gx - 18, 0.5, gz + 8, C(235, 215, 160), M.Sand)
	P(V(1.2, 1.2, 1.2), gx - 16, 1.2, gz + 9, colours[1], SMOOTH)
	sign(f, "🛝 PLAYGROUND", at(gx, 6, gz - 26.5), V(14, 2.4, 0.3), colours[1], C(255, 255, 255))
	vcyl(f, 5, 0.4, at(gx, 2.5, gz - 26.2).Position, metal, M.Metal)

	-- SPORTS: football pitch inside a running track
	local fx, fzz = 82, 38
	P(V(70, 0.25, 116), fx, 0.25, fzz, C(185, 75, 60), M.Fabric) -- track
	for k = 1, 3 do -- lane lines
		P(V(70 - k * 3, 0.26, 0.25), fx, 0.27, fzz - 58 + k * 1.5, C(255, 255, 255), SMOOTH)
	end
	for s = 0, 7 do -- striped grass
		P(V(56, 0.3, 12.5), fx, 0.3, fzz - 43.75 + s * 12.5, s % 2 == 0 and C(70, 150, 60) or C(60, 135, 52), M.Grass)
	end
	local lineC = C(250, 250, 250)
	P(V(56, 0.32, 0.4), fx, 0.33, fzz, lineC, SMOOTH)
	P(V(0.4, 0.32, 100), fx - 28, 0.33, fzz, lineC, SMOOTH)
	P(V(0.4, 0.32, 100), fx + 28, 0.33, fzz, lineC, SMOOTH)
	P(V(56, 0.32, 0.4), fx, 0.33, fzz - 50, lineC, SMOOTH)
	P(V(56, 0.32, 0.4), fx, 0.33, fzz + 50, lineC, SMOOTH)
	for k = 0, 15 do
		local a = k * math.pi / 8
		P(V(0.4, 0.32, 3.2), fx + math.cos(a) * 8, 0.33, fzz + math.sin(a) * 8, lineC, SMOOTH)
	end
	for _, side in ipairs({ -1, 1 }) do
		local gzz = fzz + side * 50
		for _, dx in ipairs({ -6, 6 }) do
			P(V(0.6, 6, 0.6), fx + dx, 3, gzz, lineC, SMOOTH)
		end
		P(V(12.6, 0.6, 0.6), fx, 6, gzz, lineC, SMOOTH)
		P(V(12, 6, 0.1), fx, 3, gzz + side * 3, C(240, 240, 240), SMOOTH, { Transparency = 0.6, CanCollide = false })
		P(V(12, 0.1, 3), fx, 6, gzz + side * 1.5, C(240, 240, 240), SMOOTH, { Transparency = 0.6, CanCollide = false })
	end
	sign(f, "⚽ SPORTS FIELD & RUNNING TRACK", at(fx, 6, fzz - 60.5), V(22, 2.4, 0.3), C(30, 120, 60), C(255, 255, 255))

	-- BASKETBALL court
	local kx, kz = -72, 72
	P(V(30, 0.3, 48), kx, 0.3, kz, st.accent:Lerp(C(40, 60, 120), 0.5), SMOOTH)
	P(V(26, 0.31, 0.3), kx, 0.32, kz, lineC, SMOOTH)
	for _, side in ipairs({ -1, 1 }) do
		local hz = kz + side * 22
		vcyl(f, 10, 0.5, at(kx, 5, hz + side * 1.5).Position, metal, M.Metal)
		P(V(6, 4, 0.3), kx, 10.5, hz, C(250, 250, 250), SMOOTH)
		for k = 0, 7 do
			local a = k * math.pi / 4
			P(V(0.3, 0.2, 0.7), kx + math.cos(a) * 1.1, 9, hz - side * 1.4 + math.sin(a) * 1.1, C(230, 90, 30), SMOOTH)
		end
		P(V(10, 0.31, 0.3), kx, 0.32, hz - side * 8, lineC, SMOOTH)
	end
	ball(f, 1.2, at(kx + 4, 0.9, kz - 6).Position, C(220, 110, 40), SMOOTH)

	-- CAFÉ with snacks and picnic tables
	local ex, ez = -14, 74
	P(V(48, 0.3, 40), ex, 0.3, ez, C(215, 205, 190), M.Pavement)
	snackStand(f, at(ex, 0.45, ez + 16).Position, at(ex, 0.45, ez).Position, z.id)
	for _, tx2 in ipairs({ ex - 14, ex + 14 }) do
		for _, tz2 in ipairs({ ez - 12, ez - 2 }) do
			P(V(8, 0.4, 3), tx2, 2.8, tz2, C(250, 250, 250), SMOOTH)
			P(V(1, 2.4, 1), tx2, 1.6, tz2, metal, M.Metal)
			for _, dz in ipairs({ -2.4, 2.4 }) do
				P(V(8, 0.4, 1.2), tx2, 1.6, tz2 + dz, st.accent, SMOOTH)
			end
			vcyl(f, 8, 0.25, at(tx2, 4.8, tz2).Position, C(230, 230, 230), M.Metal)
			local um = box(f, V(0.4, 9, 9), at(tx2, 8.8, tz2) * CFrame.Angles(0, 0, math.pi / 2), st.accent, M.Fabric)
			um.Shape = Enum.PartType.Cylinder
		end
	end
	sign(f, "🍔 SCHOOL CAFÉ", at(ex, 6, ez - 20.5), V(12, 2.4, 0.3), st.accent, C(255, 255, 255))

	-- yellow SCHOOL BUS parked by the gate
	local bus = at(-62, 0, -90) * CFrame.Angles(0, math.pi / 2, 0)
	local yellow = C(250, 190, 20)
	box(f, V(7.5, 6.5, 24), bus * CFrame.new(0, 5.2, 1), yellow, SMOOTH)
	box(f, V(7.6, 0.5, 24.1), bus * CFrame.new(0, 3.4, 1), C(25, 25, 25), SMOOTH)
	box(f, V(7.7, 2.4, 20), bus * CFrame.new(0, 6.6, 2), C(30, 40, 50), M.Glass)
	box(f, V(6.8, 2.8, 0.3), bus * CFrame.new(0, 6.4, -11.05), C(30, 40, 50), M.Glass)
	box(f, V(7, 3, 4), bus * CFrame.new(0, 3.4, -13), yellow, SMOOTH)
	box(f, V(7.2, 1.4, 24), bus * CFrame.new(0, 1.9, 0), C(40, 40, 40), SMOOTH)
	for _, x in ipairs({ -3.6, 3.6 }) do
		for _, zz in ipairs({ -10, 8 }) do
			local wh = box(f, V(1, 3, 3), bus * CFrame.new(x, 1.5, zz), C(20, 20, 20), SMOOTH)
			wh.Shape = Enum.PartType.Cylinder
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		sign(f, "SCHOOL BUS", bus * CFrame.new(s * 3.82, 8.4, 1) * CFrame.Angles(0, -s * math.pi / 2, 0), V(12, 1.3, 0.2), yellow, C(20, 20, 20))
	end

	-- trees along the fence
	local function plant(x, zz)
		local p = at(x, 0, zz).Position
		if st.trees == "palm" then
			palm(f, p)
		elseif st.trees == "cherry" then
			tree(f, p, C(240, 170, 200), 13)
		else
			tree(f, p, C(70, 120, 55), 14)
		end
	end
	for _, x in ipairs({ -108, 18, 32 }) do
		plant(x, 94)
	end
	for _, zz in ipairs({ -92, -40, -16, 8, 32, 60, 84 }) do
		plant(-114, zz)
	end
	for _, x in ipairs({ -40, -30, 32, 42 }) do
		plant(x, -92)
	end

	-- GREENERY: hedges, flower beds, a school garden with a greenhouse, shady trees and benches
	local hedgeC, soil = C(52, 110, 48), C(96, 66, 42)
	local FLOWERS = { C(240, 70, 90), C(255, 205, 40), C(250, 250, 250), C(170, 90, 220), C(255, 140, 40), C(240, 120, 170) }
	local function hedge(x1, z1, x2, z2)
		local a, b = at(x1, 0, z1).Position, at(x2, 0, z2).Position
		local len = (b - a).Magnitude
		box(f, V(2.2, 2.6, len), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, 1.3, 0), hedgeC, M.LeafyGrass)
	end
	local function flowerBed(x, zz, w, d)
		P(V(w + 0.8, 0.8, d + 0.8), x, 0.2, zz, C(205, 200, 190), M.Brick) -- low brick edge
		P(V(w, 0.7, d), x, 0.3, zz, soil, M.Ground)
		P(V(w - 0.4, 0.5, d - 0.4), x, 0.8, zz, C(60, 130, 55), M.LeafyGrass, NC)
		local i = 0
		for fx2 = x - w / 2 + 1, x + w / 2 - 1, 2 do
			for fz2 = zz - d / 2 + 1, zz + d / 2 - 1, 2 do
				i += 1
				ball(f, 0.9, at(fx2, 1.25, fz2).Position, FLOWERS[i % #FLOWERS + 1], SMOOTH, { CanCollide = false })
			end
		end
	end
	local function bench(x, zz, yaw)
		local bcf = at(x, 0, zz) * CFrame.Angles(0, math.rad(yaw or 0), 0)
		box(f, V(6, 0.4, 1.8), bcf * CFrame.new(0, 1.7, 0), C(150, 105, 65), M.Wood)
		box(f, V(6, 1.4, 0.3), bcf * CFrame.new(0, 2.6, 0.8), C(150, 105, 65), M.Wood)
		for _, bx2 in ipairs({ -2.6, 2.6 }) do
			box(f, V(0.3, 1.5, 1.6), bcf * CFrame.new(bx2, 0.8, 0), metal, M.Metal)
		end
	end
	local function shadeTree(x, zz)
		if st.trees == "cherry" then
			tree(f, at(x, 0, zz).Position, C(240, 170, 200), 13)
		else
			tree(f, at(x, 0, zz).Position, C(70, 125, 55), 15) -- a broad shady tree (also in the palm cities)
		end
	end
	-- hedges just inside the front fence, either side of the gate and the bus bay
	hedge(-117, -97.5, -78, -97.5)
	hedge(-46, -97.5, -18, -97.5)
	hedge(18, -97.5, 117, -97.5)
	hedge(117.5, -95, 117.5, -24)
	-- flower beds in front of the buildings and behind the main block
	flowerBed(-96, -85, 24, 4)
	flowerBed(-32, -85, 22, 4)
	flowerBed(40, -89, 40, 3)
	flowerBed(-88, -45, 36, 5)
	flowerBed(-36, -45, 36, 5)
	flowerBed(22, 76, 4, 24)
	-- a shady lawn between the pool and the basketball court, and a row of trees by the playground
	for _, q in ipairs({ { -100, 39 }, { -50, 39 }, { 37, 6 }, { 37, 26 }, { 37, 46 } }) do
		shadeTree(q[1], q[2])
	end
	bench(-86, 38, 0)
	bench(-64, 38, 0)
	bench(30, 66, 90)
	bench(30, 84, 90)
	-- 🌱 SCHOOL GARDEN: vegetable beds, a greenhouse and fruit trees
	local gx2, gz2 = 94, -60
	sign(f, "🌱 SCHOOL GARDEN", at(gx2, 4, gz2 - 33) * CFrame.Angles(0, math.pi, 0), V(14, 2.2, 0.3), C(60, 130, 55), C(255, 255, 255))
	vcyl(f, 4, 0.3, at(gx2, 1.5, gz2 - 32.8).Position, metal, M.Metal)
	for k = 0, 3 do
		local bz2 = gz2 - 24 + k * 9
		P(V(20, 1.2, 5), gx2 - 8, 0.6, bz2, C(130, 90, 55), M.WoodPlanks)
		P(V(19.2, 0.3, 4.2), gx2 - 8, 1.25, bz2, soil, M.Ground)
		local crop = ({ C(255, 130, 30), C(220, 40, 40), C(70, 160, 60), C(240, 220, 60) })[k + 1]
		for xx = gx2 - 16, gx2, 2.6 do
			ball(f, 1.1, at(xx, 1.75, bz2 - 1).Position, C(70, 150, 60), SMOOTH, { CanCollide = false })
			ball(f, 0.6, at(xx, 1.75, bz2 + 1).Position, crop, SMOOTH, { CanCollide = false })
		end
	end
	-- greenhouse
	local ghx, ghz = gx2 + 14, gz2 - 10
	P(V(12, 0.3, 18), ghx, 0.35, ghz, C(200, 195, 185), M.Pavement)
	for _, sx in ipairs({ -1, 1 }) do
		P(V(0.3, 6, 18), ghx + sx * 6, 3.2, ghz, C(200, 230, 220), M.Glass, { Transparency = 0.55 })
		box(f, V(0.3, 4.4, 18), at(ghx + sx * 3.2, 7.4, ghz) * CFrame.Angles(0, 0, math.rad(-sx * 50)), C(200, 230, 220), M.Glass, { Transparency = 0.55 })
	end
	P(V(12, 6, 0.3), ghx, 3.2, ghz + 9, C(200, 230, 220), M.Glass, { Transparency = 0.55 })
	for _, zz2 in ipairs({ -9, -3, 3, 9 }) do
		P(V(12.2, 0.3, 0.3), ghx, 6.2, ghz + zz2, C(240, 240, 240), M.Metal)
	end
	for _, zz2 in ipairs({ -5, 0, 5 }) do
		P(V(3, 1.2, 4), ghx - 3, 1.1, ghz + zz2, C(130, 90, 55), M.WoodPlanks)
		ball(f, 1.6, at(ghx - 3, 2.3, ghz + zz2).Position, C(60, 150, 60), M.LeafyGrass, { CanCollide = false })
	end
	for _, q in ipairs({ { gx2 - 12, gz2 + 22 }, { gx2 + 8, gz2 + 22 } }) do
		tree(f, at(q[1], 0, q[2]).Position, C(80, 140, 60), 11)
		for k = 0, 4 do
			ball(f, 0.8, at(q[1] + math.cos(k * 1.3) * 3, 9, q[2] + math.sin(k * 1.3) * 3).Position, C(240, 140, 30), SMOOTH, { CanCollide = false })
		end
	end
	addPerson({ zone = z.id, cf = CFrame.lookAt(at(gx2 - 2, 0, gz2 - 19.5).Position, at(gx2 - 2, 0, gz2 - 24).Position) })

	-- students
	local function pts(list)
		local out = {}
		for _, q in ipairs(list) do
			table.insert(out, at(q[1], 0, q[2]).Position)
		end
		return out
	end
	addPerson({ zone = z.id, path = pts({ { 0, -96 }, { 0, -40 }, { -30, -32 }, { 30, -32 }, { 0, -40 } }) })
	addPerson({ zone = z.id, path = pts({ { -30, -24 }, { 30, -24 }, { 30, 58 }, { -30, 58 } }) })
	addPerson({ zone = z.id, path = pts({ { -104, -10 }, { -104, 26 }, { -40, 26 }, { -40, -10 } }) })
	addPerson({ zone = z.id, path = pts({ { 50, -18 }, { 114, -18 }, { 114, 94 }, { 50, 94 } }) })
	addPerson({ zone = z.id, path = pts({ { 114, 94 }, { 50, 94 }, { 50, -18 }, { 114, -18 } }) })
	addPerson({ zone = z.id, path = pts({ { -40, 60 }, { 10, 60 }, { 10, 88 }, { -40, 88 } }) })
	for _, q in ipairs({ { 10, 20 }, { -6, 40 }, { -84, 60 }, { 70, -24 } }) do
		local p = at(q[1], 0, q[2]).Position
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, at(0, 0, 0).Position), wave = true })
	end

	WB.schools[z.id] = { name = st.name, gate = at(0, 0, -112).Position }
end

------------------------------------------------------------------
-- LA GRANJA FOOTBALL ACADEMY ⚽ (Barcelona) — a youth academy around an old stone farmhouse.
-- (fictional stand-in: Roblox doesn't allow real clubs or their academies)
-- 260 x 220 campus: farmhouse, training centre, main pitch with floodlights and a stand,
-- 7-a-side pitch for shooting practice, dribbling slalom course, drills with cones/ladders/mannequins.
------------------------------------------------------------------
local function findOpenSite(z, W, D, radii)
	local o = z.origin
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { Terrain, TrafficFolder }
	params.MaxParts = 1
	local best, bestScore
	for _, r in ipairs(radii) do
		for k = 0, 23 do
			local a = k * math.pi / 12
			local c = o + V(math.floor(math.cos(a) * r / 4 + 0.5) * 4, 0, math.floor(math.sin(a) * r / 4 + 0.5) * 4)
			local to = o - c
			local yaw
			if math.abs(to.X) > math.abs(to.Z) then
				yaw = to.X > 0 and -math.pi / 2 or math.pi / 2
			else
				yaw = to.Z > 0 and math.pi or 0
			end
			local cf = CFrame.new(c) * CFrame.Angles(0, yaw, 0)
			local ok = #workspace:GetPartBoundsInBox(cf * CFrame.new(0, 45, 0), V(W + 16, 110, D + 16), params) == 0
			local lo, hi = math.huge, -math.huge
			if ok then
				for i = -2, 2 do
					for j = -2, 2 do
						local y, mat = groundY((cf * CFrame.new(i * W / 4.2, 0, j * D / 4.2)).Position)
						if mat == nil or mat == M.Water then
							ok = false
						end
						lo, hi = math.min(lo, y), math.max(hi, y)
					end
				end
			end
			if ok and lo > o.Y - 3 and hi < o.Y + 16 then
				local score = (hi - lo) + r / 150
				if not bestScore or score < bestScore then
					best, bestScore = cf, score
				end
			end
		end
	end
	return best
end

------------------------------------------------------------------
-- BIG AIRPORT ✈️ (added after the city is built, behind the old terminal, only where the ground is free):
-- a long runway with lights and markings, taxiways, a gates concourse with jet bridges and airliners,
-- a control tower, a hangar, and the PRIVATE JET HIRE where everyone can take a jet (it comes back after you're done).
-- The client animates planes landing and taking off on the runway.
------------------------------------------------------------------
WB.jetHire = {}
local AIRLINE_LOOKS = {
	{ C(245, 245, 248), C(30, 70, 150), C(30, 70, 150) }, -- blue
	{ C(245, 245, 248), C(200, 30, 45), C(200, 30, 45) }, -- red
	{ C(245, 245, 248), C(0, 120, 90), C(212, 175, 55) }, -- green & gold
	{ C(235, 238, 245), C(250, 140, 20), C(250, 140, 20) }, -- orange
	{ C(245, 245, 248), C(110, 40, 140), C(110, 40, 140) }, -- purple
}

local function airportFree(z, W)
	local o = z.origin
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { Terrain, TrafficFolder, z.folder:FindFirstChild("Airport") }
	params.MaxParts = 1
	local cf = CFrame.new(o + V(0, 40, 360))
	if #workspace:GetPartBoundsInBox(cf, V(W * 2 + 10, 76, 200), params) > 0 then
		return false
	end
	for x = -W, W, W / 4 do
		for zz = 265, 455, 38 do
			local y, mat = groundY(o + V(x, 0, zz))
			if mat == nil or mat == M.Water or y < o.Y - 3 or y > o.Y + 6 then
				return false
			end
		end
	end
	return true
end

local function airportExtras(z)
	local o = z.origin
	local W = nil
	for _, w in ipairs({ 320, 290 }) do
		if airportFree(z, w) then
			W = w
			break
		end
	end
	if not W then
		return false
	end
	local f = folder("BigAirport", z.folder)
	local asphalt, white, yellow = C(48, 48, 52), C(240, 240, 240), C(250, 200, 40)
	fillRect(z, -W - 5, 262, W + 5, 460, M.Grass)
	-- RUNWAY along X at z = 400
	local RZ = 400
	z.runwayCf = CFrame.lookAt(o + V(-W + 70, 1.3, RZ), o + V(W, 1.3, RZ)) -- where a fun-flight plane lines up
	box(f, V(W * 2, 1, 50), CFrame.new(o + V(0, 0.5, RZ)), asphalt, M.Asphalt)
	for x = -W + 60, W - 60, 34 do
		box(f, V(16, 1.04, 1.2), CFrame.new(o + V(x, 0.5, RZ)), white, SMOOTH) -- centre line
	end
	for _, sx in ipairs({ -1, 1 }) do
		for k = -3, 3 do
			box(f, V(22, 1.04, 2.2), CFrame.new(o + V(sx * (W - 18), 0.5, RZ + k * 5.6)), white, SMOOTH) -- threshold "piano keys"
		end
		for _, dz in ipairs({ -12, 12 }) do
			box(f, V(30, 1.04, 4), CFrame.new(o + V(sx * (W - 70), 0.5, RZ + dz)), white, SMOOTH) -- touchdown zones
		end
		box(f, V(1.5, 1.04, 50), CFrame.new(o + V(sx * (W - 4), 0.5, RZ)), C(60, 220, 90), M.Neon) -- green end lights
	end
	for _, dz in ipairs({ -24.2, 24.2 }) do
		box(f, V(W * 2 - 4, 1.03, 0.6), CFrame.new(o + V(0, 0.5, RZ + dz)), white, SMOOTH) -- edge lines
		for x = -W + 10, W - 10, 30 do
			box(f, V(0.7, 0.7, 0.7), CFrame.new(o + V(x, 1.2, RZ + dz + (dz > 0 and 2 or -2))), C(255, 250, 220), M.Neon) -- edge lights
		end
	end
	-- TAXIWAYS: one parallel to the runway, and links down to the old apron
	local function taxi(a, b, w)
		local mid, len = (a + b) / 2, (b - a).Magnitude
		local cf = CFrame.lookAt(o + mid + V(0, 0.45, 0), o + b + V(0, 0.45, 0))
		box(f, V(w, 0.9, len + w), cf, C(58, 58, 62), M.Asphalt)
		box(f, V(0.6, 0.94, len), cf, yellow, SMOOTH)
	end
	taxi(V(-W + 40, 0, 350), V(W - 40, 0, 350), 18)
	for _, sx in ipairs({ -1, 1 }) do
		taxi(V(sx * (W - 40), 0, 350), V(sx * (W - 40), 0, 376), 18)
		taxi(V(sx * 170, 0, 232), V(sx * 170, 0, 350), 16)
	end
	-- REMOTE STANDS: more airliners parked behind the terminal gates
	box(f, V(340, 0.3, 83), CFrame.new(o + V(0, 0.12 + LIFT, 303.5)), C(160, 160, 164), M.Concrete, { CanCollide = false }) -- apron
	for i, x in ipairs({ -120, -60, 0, 60, 120 }) do
		local look = AIRLINE_LOOKS[(i + #(z.id)) % #AIRLINE_LOOKS + 1]
		airplane(f, CFrame.new(o + V(x, 0.3, 318)), look[1], 1, look[2], look[3])
		-- baggage cart and a little tug
		box(f, V(3, 1.6, 5), CFrame.new(o + V(x + 8, 1.8, 312)), C(90, 95, 100), M.Metal)
		box(f, V(2.6, 1.8, 3.2), CFrame.new(o + V(x + 8, 1.9, 306)), C(250, 200, 40), M.Metal)
	end
	-- fuel truck by gate A3
	box(f, V(4, 3, 6), CFrame.new(o + V(28, 2.3, 322)), C(240, 240, 240), M.Metal)
	local tank = box(f, V(12, 4, 4), CFrame.new(o + V(28, 3, 331)) * CFrame.Angles(0, math.rad(90), 0), C(220, 220, 225), M.Metal)
	tank.Shape = Enum.PartType.Cylinder
	-- CONTROL TOWER south of the runway
	local tp = o + V(-W + 45, 0, 448)
	vcyl(f, 56, 9, tp + V(0, 28, 0), C(225, 225, 228), M.Concrete)
	vcyl(f, 2, 20, tp + V(0, 57, 0), C(235, 235, 240), M.Metal)
	vcyl(f, 8, 18, tp + V(0, 62, 0), C(60, 110, 140), M.Glass, { Transparency = 0.3, Reflectance = 0.4 })
	vcyl(f, 1.5, 21, tp + V(0, 66.6, 0), C(235, 235, 240), M.Metal)
	vcyl(f, 8, 0.6, tp + V(0, 71, 0), C(60, 60, 65), M.Metal)
	box(f, V(1, 1, 1), CFrame.new(tp + V(0, 75.3, 0)), C(255, 40, 40), M.Neon)
	local dish = ball(f, 5, tp + V(5, 69, 0), C(240, 240, 240), M.Metal)
	dish.Shape = Enum.PartType.Cylinder
	dish.Size = V(0.6, 5, 5)
	sign(f, "CONTROL TOWER", CFrame.new(tp + V(0, 12, -4.8)), V(14, 2.4, 0.4), C(20, 45, 90), white)
	-- HANGAR with a business jet inside
	local hc = CFrame.new(o + V(W - 42, 0, 296)) -- open side faces -Z (the apron)
	box(f, V(72, 1, 56), hc * CFrame.new(0, 0.5, 0), C(170, 170, 175), M.Concrete)
	box(f, V(72, 22, 1.5), hc * CFrame.new(0, 11, 28), C(200, 205, 210), M.CorrodedMetal)
	for _, sx in ipairs({ -1, 1 }) do
		box(f, V(1.5, 22, 56), hc * CFrame.new(sx * 36, 11, 0), C(200, 205, 210), M.CorrodedMetal)
		box(f, V(37, 1.2, 58), hc * CFrame.new(sx * 17.5, 26, 0) * CFrame.Angles(0, 0, math.rad(-sx * 14)), C(150, 155, 160), M.CorrodedMetal)
	end
	box(f, V(72, 3, 1.5), hc * CFrame.new(0, 21.5, -28), C(200, 205, 210), M.CorrodedMetal)
	sign(f, "HANGAR 1", hc * CFrame.new(0, 21.5, -28.9), V(20, 2.6, 0.2), C(200, 205, 210), C(30, 30, 35))
	local hj = WB.buildJet(hc * CFrame.new(0, 1, 2), true)
	hj.Parent = f
	-- PRIVATE JET HIRE: 4 jets on the apron; take one, and a new one is parked there after you're done
	local kioskPos = o + V(-W + 52, 0, 268)
	local kiosk = box(f, V(10, 4, 3), CFrame.new(kioskPos + V(0, 2, 0)), C(20, 20, 24), M.Metal)
	box(f, V(9, 1.2, 0.3), CFrame.new(kioskPos + V(0, 4.8, -1.4)), C(212, 175, 55), M.Neon)
	sign(f, "🛩 PRIVATE JET HIRE — FREE", CFrame.new(kioskPos + V(0, 9, 1.6)) * CFrame.Angles(0, math.pi, 0), V(26, 3.4, 0.4), C(20, 20, 24), C(212, 175, 55))
	label(kiosk, "🛩 Take a private jet and fly around!\nFree for everyone", 5, C(255, 230, 140), 16, 3)
	prompt(kiosk, "Hire a Private Jet 🛩", "Free — fly around " .. z.short, "hireJet", z.id).MaxActivationDistance = 14
	local hire = { zone = z.id, kiosk = kioskPos, slots = {} }
	for i, p in ipairs({ V(-W + 30, 0, 300), V(-W + 80, 0, 300), V(-W + 30, 0, 338), V(-W + 80, 0, 338) }) do
		local pos = o + p
		box(f, V(36, 0.4, 34), CFrame.new(pos + V(0, 0.2, 0)), C(70, 70, 75), M.Concrete)
		box(f, V(34, 0.44, 0.6), CFrame.new(pos + V(0, 0.2, -16.4)), yellow, SMOOTH)
		local slot = { cf = CFrame.lookAt(pos + V(0, 0.4, 0), pos + V(1, 0.4, 0)), folder = f }
		hire.slots[i] = slot
	end
	function hire.park(slot)
		if slot.display and slot.display.Parent then
			return
		end
		local jet = WB.buildJet(slot.cf, true)
		jet.Name = "Hire Jet"
		jet.Parent = slot.folder
		slot.display = jet
	end
	for _, slot in ipairs(hire.slots) do
		hire.park(slot)
	end
	WB.jetHire[z.id] = hire
	-- people: travellers walking along the concourse, pilots by the jets
	addPerson({ zone = z.id, path = { o + V(-140, 0, 293), o + V(140, 0, 293) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, path = { o + V(120, 0, 294), o + V(-130, 0, 294) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, path = { o + V(-40, 0, 292), o + V(60, 0, 292) }, minY = o.Y - 20 })
	addPerson({ zone = z.id, cf = CFrame.lookAt(kioskPos + V(4, 0, -4), kioskPos + V(4, 0, -20)), wave = true })
	addPerson({ zone = z.id, cf = CFrame.lookAt(o + V(-W + 55, 0, 318), o + V(-W + 30, 0, 318)) })
	-- runway info for the client (planes landing and taking off)
	local rw = Instance.new("Folder")
	rw.Name = "Runway"
	rw:SetAttribute("A", o + V(-W + 25, 1, RZ))
	rw:SetAttribute("B", o + V(W - 25, 1, RZ))
	rw.Parent = f
	z.bigAirport = true
	return true
end

-- templates the clients clone: airliners for the flights, police car + fire truck for road accidents
local function buildVehicleKits()
	local RS = game:GetService("ReplicatedStorage")
	local function lock(m)
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("Seat") or p:IsA("VehicleSeat") or p:IsA("ProximityPrompt") or p:IsA("BillboardGui") then
				p:Destroy()
			elseif p:IsA("BasePart") then
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
			end
		end
	end
	local kit = Instance.new("Folder")
	kit.Name = "AirportKit"
	for i, look in ipairs(AIRLINE_LOOKS) do
		local m = airplane(nil, CFrame.new(), look[1], 1, look[2], look[3])
		m.Name = "Airliner" .. i
		m.WorldPivot = CFrame.new()
		lock(m)
		m.Parent = kit
	end
	kit.Parent = RS

	local ek = Instance.new("Folder")
	ek.Name = "EmergencyKit"
	-- POLICE car: white with blue stripes and a red/blue light bar
	local pc = WB.buildCar({ name = "Police", color = C(245, 245, 248), style = "hatch" }, CFrame.new(), true)
	local blue, dark = C(25, 60, 170), C(22, 22, 26)
	box(pc, V(6.28, 0.55, 11.6), CFrame.new(0, 1.85, 0), blue, SMOOTH)
	box(pc, V(4.4, 0.3, 1.1), CFrame.new(0, 4.35, 0.9), dark, M.Metal)
	box(pc, V(1.9, 0.45, 0.95), CFrame.new(-1.05, 4.7, 0.9), C(255, 30, 30), M.Neon, { Name = "LightRed" })
	box(pc, V(1.9, 0.45, 0.95), CFrame.new(1.05, 4.7, 0.9), C(30, 80, 255), M.Neon, { Name = "LightBlue" })
	for _, sx in ipairs({ -1, 1 }) do
		local sp, st = sign(pc, "POLICE", CFrame.new(sx * 3.16, 1.85, 1) * CFrame.Angles(0, math.rad(sx * 90), 0), V(5, 0.55, 0.02), blue, C(255, 255, 255))
		st.Font = Enum.Font.GothamBlack
	end
	box(pc, V(6.0, 0.9, 0.4), CFrame.new(0, 1.3, -6.75), dark) -- push bar
	pc.WorldPivot = CFrame.new()
	lock(pc)
	pc.Parent = ek
	-- FIRE TRUCK (front = -Z)
	local ft = Instance.new("Model")
	ft.Name = "FireTruck"
	local red, chrome = C(200, 25, 25), C(200, 200, 208)
	box(ft, V(7, 1.4, 25), CFrame.new(0, 2.0, 0), dark)
	box(ft, V(7.6, 6, 7), CFrame.new(0, 5.4, -9), red, SMOOTH, { Reflectance = 0.1 })
	box(ft, V(7.0, 2.4, 0.3), CFrame.new(0, 6.8, -12.55), C(25, 35, 45), M.Glass)
	for _, sx in ipairs({ -1, 1 }) do
		box(ft, V(0.3, 2.2, 4.2), CFrame.new(sx * 3.82, 6.8, -9.6), C(25, 35, 45), M.Glass)
	end
	box(ft, V(7.6, 6.6, 17), CFrame.new(0, 5.7, 3.4), red, SMOOTH, { Reflectance = 0.1 })
	for _, sx in ipairs({ -1, 1 }) do
		box(ft, V(0.2, 3.8, 15), CFrame.new(sx * 3.85, 5.1, 3.4), C(170, 172, 178), M.DiamondPlate) -- equipment lockers
		local sp, st = sign(ft, "FIRE RESCUE", CFrame.new(sx * 3.92, 7.8, 3.4) * CFrame.Angles(0, math.rad(sx * 90), 0), V(12, 1.2, 0.02), red, C(255, 255, 255))
		st.Font = Enum.Font.GothamBlack
	end
	box(ft, V(7.7, 0.5, 24.6), CFrame.new(0, 3.0, 0), C(245, 245, 245), SMOOTH)
	box(ft, V(7.6, 0.9, 0.5), CFrame.new(0, 2.6, -12.7), chrome, M.Metal) -- bumper
	box(ft, V(4, 1.4, 0.2), CFrame.new(0, 4.4, -12.6), chrome, M.Metal) -- grille
	for _, sx in ipairs({ -1, 1 }) do
		box(ft, V(1.2, 0.6, 0.2), CFrame.new(sx * 2.8, 4.2, -12.6), C(240, 248, 255), M.Neon)
		box(ft, V(0.3, 9.8, 0.3), CFrame.new(sx * 1.3, 9.3, 3.4) * CFrame.Angles(math.rad(90), 0, 0), chrome, M.Metal) -- ladder rails
	end
	for zz = -1, 8, 1.4 do
		box(ft, V(2.6, 0.2, 0.2), CFrame.new(0, 9.3, zz), chrome, M.Metal)
	end
	box(ft, V(5, 0.3, 1.1), CFrame.new(0, 8.55, -8.6), dark, M.Metal)
	box(ft, V(2.2, 0.5, 1), CFrame.new(-1.3, 8.9, -8.6), C(255, 30, 30), M.Neon, { Name = "LightRed" })
	box(ft, V(2.2, 0.5, 1), CFrame.new(1.3, 8.9, -8.6), C(30, 80, 255), M.Neon, { Name = "LightBlue" })
	box(ft, V(0.7, 0.7, 2.4), CFrame.new(0, 9.4, -3.6), chrome, M.Metal, { Name = "Nozzle" }) -- water cannon
	for _, zz in ipairs({ -8.4, 4.6, 8.6 }) do
		for _, x in ipairs({ -3.4, 3.4 }) do
			carWheel(ft, CFrame.new(), x, zz, 3.2, 1.4, chrome)
		end
	end
	ft.WorldPivot = CFrame.new()
	lock(ft)
	ft.Parent = ek
	ek.Parent = RS
end

------------------------------------------------------------------
-- DUBAI GOLD SOUK 🪙: a covered market street of jewellery shops with glittering windows,
-- a giant golden ring, and the Gold Exchange where you buy and sell gold at the live price.
-- (shop names are made up)
------------------------------------------------------------------
WB.goldBoards = {}
local function buildGoldSouk(z, cf)
	local f = folder("GoldSouk", z.folder)
	local function at(x, y, zz)
		return cf * CFrame.new(x, y, zz)
	end
	local function P(size, x, y, zz, color, mat, extra)
		return box(f, size, at(x, y, zz), color, mat or SMOOTH, extra)
	end
	local GOLD = C(255, 200, 55)
	local function goldPart(size, lcf, shape)
		local p = box(f, size, lcf, GOLD, M.Metal, { Reflectance = 0.45, CanCollide = false })
		if shape then
			p.Shape = shape
		end
		return p
	end
	local wall, trim, wood = C(232, 214, 180), C(140, 95, 55), C(110, 72, 40)
	local SHOPS = { "Golden Falcon Jewellers", "Desert Rose Gold", "24 Karat House", "Pearl & Gold", "Al Majd Gold", "Shams Jewellers", "Noor Gold Traders", "Royal Dune Jewels" }
	-- the street: polished stone floor, lattice wood roof on arches
	Terrain:FillBlock(cf * CFrame.new(0, 30, 0), V(80, 60, 52), M.Air)
	Terrain:FillBlock(cf * CFrame.new(0, -4, 0), V(80, 8, 52), M.Sandstone)
	P(V(72, 0.4, 32), 0, 0.2, 0, C(225, 215, 195), M.Marble)
	P(V(64, 0.42, 3), 0, 0.22, 0, C(190, 160, 110), M.Marble)
	for _, x in ipairs({ -30, -18, -6, 6, 18, 30 }) do -- arches stand on the walls between the shops
		for _, s in ipairs({ -1, 1 }) do
			P(V(1.2, 13, 1.2), x, 6.5, s * 5.2, wood, M.Wood)
		end
		P(V(1, 1.4, 11.6), x, 13.4, 0, wood, M.Wood)
	end
	for zz = -5, 5, 1.25 do
		P(V(66, 0.25, 0.5), 0, 14.3, zz, C(150, 105, 60), M.Wood)
	end
	-- warm hanging lanterns down the street
	for _, x in ipairs({ -24, -12, 0, 12, 24 }) do
		local lan = P(V(1.2, 1.6, 1.2), x, 11, 0, C(255, 190, 90), M.Neon, { CanCollide = false })
		P(V(0.1, 2.4, 0.1), x, 13, 0, C(40, 40, 40), M.Metal, { CanCollide = false })
		local pl = Instance.new("PointLight")
		pl.Color = C(255, 200, 120)
		pl.Range = 16
		pl.Brightness = 1.2
		pl.Parent = lan
	end
	-- entrance arches at both ends, with the live gold price
	for _, ex in ipairs({ -36, 36 }) do
		for _, s in ipairs({ -1, 1 }) do
			P(V(3, 16, 3), ex, 8, s * 7, wall, M.Sandstone)
			P(V(3.4, 1, 3.4), ex, 16.3, s * 7, GOLD, M.Metal)
		end
		P(V(3, 3, 17), ex, 15, 0, wall, M.Sandstone)
		local outward = ex < 0 and -1 or 1
		sign(f, "🪙 GOLD SOUK", at(ex + outward * 1.6, 15, 0) * CFrame.Angles(0, outward * -math.pi / 2, 0), V(15, 2.6, 0.3), C(120, 30, 30), GOLD)
		local _, live = sign(f, "GOLD TODAY", at(ex + outward * 1.6, 11.6, 0) * CFrame.Angles(0, outward * -math.pi / 2, 0), V(10, 2.6, 0.3), C(20, 20, 24), C(255, 230, 120))
		table.insert(WB.goldBoards, live)
	end
	-- the city-side wall of the market, with a big sign
	sign(f, "🪙 GOLD SOUK • JEWELLERY • GOLD EXCHANGE", at(0, 13.5, -15.4) * CFrame.Angles(0, math.pi, 0), V(40, 3, 0.3), C(120, 30, 30), GOLD)

	-- the shops: four along each side; the middle of each side is special
	local slots = { -24, -12, 12, 24 }
	local n = 0
	for _, s in ipairs({ -1, 1 }) do
		local face = s == 1 and CFrame.new() or CFrame.Angles(0, math.pi, 0) -- shop fronts face the street
		for _, x in ipairs(slots) do
			n += 1
			P(V(11.6, 13, 0.6), x, 6.5, s * 15, wall, M.Sandstone)
			P(V(0.6, 13, 10), x - 5.8, 6.5, s * 10, wall, M.Sandstone)
			P(V(0.6, 13, 10), x + 5.8, 6.5, s * 10, wall, M.Sandstone)
			P(V(11.6, 0.6, 10), x, 12.7, s * 10, wall, M.Sandstone)
			P(V(11, 0.3, 9.6), x, 0.45, s * 10, C(245, 238, 225), M.Marble)
			-- glittering shop windows either side of the door
			for _, wx in ipairs({ -3.8, 3.8 }) do
				P(V(3.6, 6.6, 0.25), x + wx, 4.3, s * 5.1, C(220, 235, 240), M.Glass, { Transparency = 0.65 })
				P(V(3.8, 0.5, 1.2), x + wx, 0.9, s * 5.6, trim, M.Wood)
				P(V(3.2, 5, 0.25), x + wx, 4.3, s * 6.2, C(110, 20, 30), M.Fabric) -- red velvet board
				-- necklaces hanging in U-shapes
				for k = -1, 1 do
					for b = 0, 6 do
						local u = b / 6 * 2 - 1
						goldPart(V(0.28, 0.28, 0.28), at(x + wx + k * 1 + u * 0.42, 5.6 - (1 - u * u) * 1.1, s * 6.05), Enum.PartType.Ball)
					end
					goldPart(V(0.4, 0.5, 0.15), at(x + wx + k * 1, 4.35, s * 6.05)) -- pendant
				end
				-- bangles stacked on stands, and gold bars
				for b = 0, 3 do
					goldPart(V(0.25, 1.3, 1.3), at(x + wx - 1, 1.3 + b * 0.27, s * 5.7) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
				end
				for b = 0, 2 do
					goldPart(V(1, 0.35, 0.5), at(x + wx + 1, 1.35 + b * 0.36, s * 5.7) * CFrame.Angles(0, math.rad(b * 15), 0))
				end
				local glow = P(V(3, 0.2, 0.2), x + wx, 7.4, s * 5.6, C(255, 240, 200), M.Neon, { CanCollide = false })
				local spot = Instance.new("SpotLight")
				spot.Face = Enum.NormalId.Bottom
				spot.Range = 9
				spot.Brightness = 2.5
				spot.Color = C(255, 235, 190)
				spot.Parent = glow
			end
			sign(f, SHOPS[n], at(x, 9.4, s * 4.9) * face, V(11, 1.8, 0.3), C(30, 25, 20), GOLD)
			-- counter with a glass top, the shopkeeper, and the prompt
			local counter = P(V(7, 3, 1.6), x, 1.5, s * 11.5, C(60, 35, 25), M.Wood)
			P(V(7.2, 0.2, 1.8), x, 3.1, s * 11.5, C(220, 235, 240), M.Glass, { Transparency = 0.4 })
			for k = -2, 2 do
				goldPart(V(0.2, 0.7, 0.7), at(x + k * 1.2, 2.6, s * 11.5) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
			end
			prompt(counter, "Buy & sell gold 🪙", SHOPS[n], "goldShop").MaxActivationDistance = 14
			addPerson({ zone = z.id, cf = CFrame.lookAt(at(x, 0.6, s * 13.3).Position, at(x, 0.6, 0).Position) })
		end
	end
	-- south middle: the GOLD EXCHANGE with the big live price board
	local ex0 = P(V(10, 3.4, 2), 0, 1.7, -11, C(40, 30, 25), M.Wood)
	P(V(11.6, 13, 0.6), 0, 6.5, -15, wall, M.Sandstone)
	P(V(10.2, 0.3, 2.2), 0, 3.5, -11, GOLD, M.Metal, { Reflectance = 0.4 })
	local _, bigBoard = sign(f, "GOLD TODAY", at(0, 8, -14.6) * CFrame.Angles(0, math.pi, 0), V(10, 5, 0.3), C(15, 15, 20), C(255, 230, 120))
	table.insert(WB.goldBoards, bigBoard)
	sign(f, "🪙 GOLD EXCHANGE — BUY • SELL", at(0, 12, -5.3) * CFrame.Angles(0, math.pi, 0), V(11, 1.8, 0.3), C(120, 30, 30), GOLD)
	prompt(ex0, "Buy & sell gold 🪙", "Gold Exchange — live price", "goldShop").MaxActivationDistance = 16
	addPerson({ zone = z.id, cf = CFrame.lookAt(at(0, 0.6, -13).Position, at(0, 0.6, 0).Position), wave = true })
	-- north middle: THE GIANT GOLDEN RING in a glass case
	vcyl(f, 1.6, 7, at(0, 0.8, 10).Position, C(60, 20, 25), M.Marble)
	for k = 0, 27 do
		local a = k / 28 * math.pi * 2
		goldPart(V(1.05, 1.1, 1.1), at(0, 7, 10) * CFrame.Angles(0, 0, a) * CFrame.new(0, 3.6, 0))
	end
	ball(f, 1.6, at(0, 10.9, 10).Position, C(200, 240, 255), M.Glass, { Reflectance = 0.5, CanCollide = false })
	P(V(9, 11, 7), 0, 6.6, 10, C(220, 235, 240), M.Glass, { Transparency = 0.8 })
	sign(f, "THE GIANT GOLDEN RING ✨\n64 kg of gold!", at(0, 1.6, 6.3), V(6, 1.4, 0.2), C(30, 25, 20), GOLD)
	-- shoppers strolling through
	for k = 0, 3 do
		local zz = k % 2 == 0 and -2 or 2
		addPerson({ zone = z.id, path = { at(-34, 0.4, zz).Position, at(34, 0.4, zz).Position, at(34, 0.4, -zz).Position, at(-34, 0.4, -zz).Position } })
	end
	WB.goldSouk = { zone = z.id, center = cf.Position, entrance = at(-40, 0, 0).Position }
end

local function buildAcademy(z, cf)
	local f = folder("FootballAcademy", z.folder)
	local function at(x, y, zz)
		return cf * CFrame.new(x, y, zz)
	end
	local function P(size, x, y, zz, color, mat, extra)
		return box(f, size, at(x, y, zz), color, mat or SMOOTH, extra)
	end
	local NC = { CanCollide = false }
	local white = C(250, 250, 250)
	local stone, stoneDark = C(196, 178, 148), C(160, 142, 112)
	local terracotta = C(176, 86, 52)
	local claret, navy = C(150, 30, 60), C(20, 50, 120) -- academy colours
	local metal = C(60, 62, 68)

	-- level the ground (grass)
	Terrain:FillBlock(cf * CFrame.new(0, 40, 0), V(268, 80, 228), M.Air)
	Terrain:FillBlock(cf * CFrame.new(0, -4, 0), V(268, 8, 228), M.Grass)

	-- fence + gate
	local function fence(x1, z1, x2, z2)
		local a, b = at(x1, 0, z1).Position, at(x2, 0, z2).Position
		local len = (b - a).Magnitude
		local c = CFrame.lookAt((a + b) / 2, b)
		box(f, V(1, 2, len), c * CFrame.new(0, 1, 0), stone, M.Cobblestone)
		box(f, V(0.2, 5, len), c * CFrame.new(0, 4.5, 0), C(30, 80, 40), M.Fabric, { Transparency = 0.35 }) -- green mesh
		for d = 0, len, 10 do
			box(f, V(0.35, 7, 0.35), c * CFrame.new(0, 3.5, -len / 2 + d), metal, M.Metal)
		end
	end
	fence(-130, -110, -16, -110)
	fence(16, -110, 130, -110)
	fence(130, -110, 130, 110)
	fence(130, 110, -130, 110)
	fence(-130, 110, -130, -110)
	for _, x in ipairs({ -16, 16 }) do
		P(V(5, 12, 5), x, 6, -110, stone, M.Cobblestone)
		P(V(6, 1, 6), x, 12.5, -110, terracotta, M.Slate)
	end
	P(V(36, 4, 2), 0, 14, -110, claret, SMOOTH)
	P(V(36, 0.6, 2.2), 0, 12.2, -110, navy, SMOOTH)
	sign(f, "⚽ LA GRANJA FOOTBALL ACADEMY", at(0, 14, -111.1), V(34, 3.2, 0.3), claret, C(255, 220, 90))
	sign(f, "Where young players learn the beautiful game", at(0, 14, -108.9) * CFrame.Angles(0, math.pi, 0), V(30, 2.4, 0.3), claret, C(255, 255, 255))
	-- entrance path
	P(V(14, 0.3, 64), 0, 0.3, -80, C(200, 190, 170), M.Pavement)
	P(V(230, 0.3, 8), 0, 0.3, -44, C(200, 190, 170), M.Pavement)

	-- THE FARMHOUSE (masia): stone walls, terracotta roof, green shutters, arched door, little tower
	local hx, hz, HW, HD, HH = -68, -76, 40, 22, 17
	P(V(HW, HH, HD), hx, HH / 2, hz, stone, M.Cobblestone)
	for _, x in ipairs({ hx - HW / 2, hx + HW / 2 }) do
		for _, zz in ipairs({ hz - HD / 2, hz + HD / 2 }) do
			P(V(1.6, HH, 1.6), x, HH / 2, zz, stoneDark, M.Cobblestone) -- corner quoins
		end
	end
	wedge(f, V(HW + 3, 7, HD / 2 + 1.5), at(hx, HH + 3.5, hz - HD / 4 - 0.75), terracotta, M.Slate)
	wedge(f, V(HW + 3, 7, HD / 2 + 1.5), at(hx, HH + 3.5, hz + HD / 4 + 0.75) * CFrame.Angles(0, math.pi, 0), terracotta, M.Slate)
	for _, y in ipairs({ 5, 12 }) do
		for x = hx - 14, hx + 14, 7 do
			if not (y == 5 and math.abs(x - hx) < 3) then
				local zf = hz - HD / 2 - 0.15
				P(V(2.6, 3.6, 0.3), x, y, zf, C(40, 45, 50), M.Glass)
				P(V(3.4, 0.5, 0.8), x, y - 2, zf - 0.2, stoneDark, M.Cobblestone)
				for _, sx in ipairs({ -1, 1 }) do
					P(V(1.3, 3.6, 0.25), x + sx * 2.1, y, zf - 0.2, C(40, 100, 60), M.Wood) -- green shutters
				end
			end
		end
	end
	-- arched wooden door
	P(V(5, 6, 0.4), hx, 3, hz - HD / 2 - 0.25, C(100, 65, 40), M.Wood)
	local arch = box(f, V(0.6, 5, 5), at(hx, 6, hz - HD / 2 - 0.2) * CFrame.Angles(0, math.pi / 2, 0), C(100, 65, 40), M.Wood)
	arch.Shape = Enum.PartType.Cylinder
	local archStone = box(f, V(0.5, 6.4, 6.4), at(hx, 6, hz - HD / 2 - 0.1) * CFrame.Angles(0, math.pi / 2, 0), stoneDark, M.Cobblestone)
	archStone.Shape = Enum.PartType.Cylinder
	-- the little tower on the side
	local tx = hx + HW / 2 + 4
	P(V(8, HH + 8, 8), tx, (HH + 8) / 2, hz + 4, stone, M.Cobblestone)
	wedge(f, V(9, 4, 4.5), at(tx, HH + 10, hz + 1.75), terracotta, M.Slate)
	wedge(f, V(9, 4, 4.5), at(tx, HH + 10, hz + 6.25) * CFrame.Angles(0, math.pi, 0), terracotta, M.Slate)
	P(V(2.2, 3, 0.3), tx, HH + 3, hz - 0.15, C(40, 45, 50), M.Glass)
	-- sundial-style plaque and crest
	sign(f, "LA GRANJA\nest. 1979", at(hx, 10, hz - HD / 2 - 0.3), V(8, 2.6, 0.25), C(235, 225, 200), claret)
	local crest = box(f, V(0.4, 4, 4), at(hx, HH - 2, hz - HD / 2 - 0.25) * CFrame.Angles(0, math.pi / 2, 0), claret, SMOOTH)
	crest.Shape = Enum.PartType.Cylinder
	local crest2 = box(f, V(0.45, 2.6, 2.6), at(hx, HH - 2, hz - HD / 2 - 0.3) * CFrame.Angles(0, math.pi / 2, 0), navy, SMOOTH)
	crest2.Shape = Enum.PartType.Cylinder
	-- olive trees and a bench in front of the farmhouse
	for _, x in ipairs({ hx - 24, hx + 30 }) do
		tree(f, at(x, 0, hz - 18).Position, C(120, 140, 90), 11)
	end
	P(V(8, 0.5, 2), hx - 10, 1.6, hz - 16, C(130, 95, 60), M.Wood)
	P(V(8, 1.6, 0.4), hx - 10, 2.6, hz - 15.2, C(130, 95, 60), M.Wood)

	-- MODERN TRAINING CENTRE (gym, residence)
	local cx2, cz2 = 66, -80
	P(V(58, 16, 20), cx2, 8, cz2, C(245, 245, 245), SMOOTH)
	P(V(54, 5, 0.3), cx2, 4.5, cz2 - 10.15, C(40, 60, 80), M.Glass, { Reflectance = 0.2 })
	P(V(54, 4, 0.3), cx2, 12, cz2 - 10.15, C(40, 60, 80), M.Glass, { Reflectance = 0.2 })
	P(V(59, 1, 21), cx2, 16.5, cz2, claret, SMOOTH)
	P(V(59, 0.8, 21), cx2, 8.2, cz2, navy, SMOOTH)
	sign(f, "TRAINING CENTRE • RESIDENCE", at(cx2, 14.5, cz2 - 10.4), V(30, 2.2, 0.3), C(245, 245, 245), claret)

	-- MAIN PITCH with floodlights and a small stand
	local px, pz, PW, PL = -58, 36, 64, 100
	for s2 = 0, 9 do
		P(V(PW + 6, 0.3, (PL + 6) / 10), px, 0.3, pz - (PL + 6) / 2 + (s2 + 0.5) * (PL + 6) / 10, s2 % 2 == 0 and C(68, 150, 62) or C(58, 136, 54), M.Grass)
	end
	local function line(sx, sz, x, zz)
		P(V(sx, 0.32, sz), x, 0.33, zz, white, SMOOTH)
	end
	line(PW, 0.4, px, pz)
	line(0.4, PL, px - PW / 2, pz)
	line(0.4, PL, px + PW / 2, pz)
	line(PW, 0.4, px, pz - PL / 2)
	line(PW, 0.4, px, pz + PL / 2)
	for k = 0, 15 do
		local a = k * math.pi / 8
		line(0.4, 3.4, px + math.cos(a) * 8.5, pz + math.sin(a) * 8.5)
	end
	for _, side in ipairs({ -1, 1 }) do
		local gz = pz + side * PL / 2
		line(32, 0.4, px, gz - side * 16)
		line(0.4, 16, px - 16, gz - side * 8)
		line(0.4, 16, px + 16, gz - side * 8)
		for _, dx in ipairs({ -7, 7 }) do
			P(V(0.6, 8, 0.6), px + dx, 4, gz, white, SMOOTH)
		end
		P(V(14.6, 0.6, 0.6), px, 8, gz, white, SMOOTH)
		P(V(14, 8, 0.1), px, 4, gz + side * 3.5, C(240, 240, 240), SMOOTH, { Transparency = 0.6, CanCollide = false })
		P(V(14, 0.1, 3.5), px, 8, gz + side * 1.75, C(240, 240, 240), SMOOTH, { Transparency = 0.6, CanCollide = false })
	end
	for _, x in ipairs({ px - PW / 2 - 6, px + PW / 2 + 6 }) do
		for _, zz in ipairs({ pz - PL / 2 - 4, pz + PL / 2 + 4 }) do
			P(V(1.2, 40, 1.2), x, 20, zz, C(200, 200, 205), M.Metal)
			local lamp = P(V(6, 3, 1), x, 40, zz, C(255, 250, 230), M.Neon)
			local sl = Instance.new("SpotLight")
			sl.Face = Enum.NormalId.Bottom
			sl.Range = 60
			sl.Angle = 80
			sl.Brightness = 1.2
			sl.Parent = lamp
		end
	end
	-- stand along the west touchline (you can sit)
	for row = 0, 3 do
		P(V(4, 1 + row * 1.6, 50), px - PW / 2 - 12 - row * 4, (1 + row * 1.6) / 2, pz, C(200, 200, 200), M.Concrete)
		for zz = pz - 22, pz + 22, 4 do
			local seat = Instance.new("Seat")
			seat.Anchored = true
			seat.Size = V(2, 0.6, 2)
			seat.CFrame = at(px - PW / 2 - 12 - row * 4, 1.3 + row * 1.6, zz) * CFrame.Angles(0, -math.pi / 2, 0)
			seat.Color = (row + math.floor(zz / 4)) % 2 == 0 and claret or navy
			seat.Parent = f
		end
	end
	-- free-kick mannequins on the main pitch
	for k = -2, 1 do
		local mx, mz = px + k * 2.2 + 1.1, pz + PL / 2 - 26
		P(V(1.6, 5, 0.6), mx, 3.2, mz, navy, SMOOTH)
		ball(f, 1.2, at(mx, 6.3, mz).Position, claret, SMOOTH)
		P(V(0.4, 0.8, 0.4), mx, 0.6, mz, metal, M.Metal)
	end

	-- 7-A-SIDE PITCH (shooting practice at the north goal)
	local qx, qz, QW, QL = 20, 40, 40, 64
	P(V(QW + 4, 0.3, QL + 4), qx, 0.3, qz, C(64, 146, 60), M.Grass)
	line(QW, 0.4, qx, qz)
	line(0.4, QL, qx - QW / 2, qz)
	line(0.4, QL, qx + QW / 2, qz)
	line(QW, 0.4, qx, qz - QL / 2)
	line(QW, 0.4, qx, qz + QL / 2)
	local goalZ = qz + QL / 2
	for _, side in ipairs({ -1, 1 }) do
		local gz = qz + side * QL / 2
		for _, dx in ipairs({ -6, 6 }) do
			P(V(0.5, 6.5, 0.5), qx + dx, 3.25, gz, white, SMOOTH)
		end
		P(V(12.5, 0.5, 0.5), qx, 6.5, gz, white, SMOOTH)
		P(V(12, 6.5, 0.1), qx, 3.25, gz + side * 3, C(240, 240, 240), SMOOTH, { Transparency = 0.6, CanCollide = false })
		P(V(12, 0.1, 3), qx, 6.5, gz + side * 1.5, C(240, 240, 240), SMOOTH, { Transparency = 0.6, CanCollide = false })
	end
	local shootSpot = at(qx, 0, goalZ - 16)
	P(V(0.8, 0.33, 0.8), qx, 0.34, goalZ - 16, white, SMOOTH)
	local shootBoard = P(V(4, 3, 0.4), qx + 8, 2, goalZ - 20, navy, SMOOTH)
	sign(f, "🥅 SHOOTING PRACTICE", at(qx + 8, 4.6, goalZ - 20.3), V(10, 1.6, 0.25), navy, C(255, 255, 255))
	prompt(shootBoard, "Shooting practice 🥅", "La Granja Football Academy", "academyDrill", "shoot")

	-- DRIBBLING SLALOM course with cone gates, agility ladders, rebound boards
	local gates = {}
	local function cone(x, zz)
		local c = at(x, 0, zz).Position
		vcyl(f, 0.3, 1.6, c + V(0, 0.45, 0), C(245, 110, 30), SMOOTH)
		vcyl(f, 0.8, 1.0, c + V(0, 1.0, 0), C(245, 110, 30), SMOOTH)
		vcyl(f, 0.5, 0.5, c + V(0, 1.6, 0), C(255, 255, 255), SMOOTH)
	end
	local k = 0
	for zz = -30, 96, 18 do
		k += 1
		local x = (k % 2 == 1) and 78 or 106
		cone(x - 4, zz)
		cone(x + 4, zz)
		table.insert(gates, at(x, 0, zz).Position)
	end
	P(V(46, 0.28, 138), 92, 0.28, 34, C(64, 146, 60), M.Grass)
	local drillBoard = P(V(4, 3, 0.4), 70, 2, -40, navy, SMOOTH)
	sign(f, "⚽ DRIBBLING DRILL — slalom the cones!", at(70, 4.8, -40.3), V(14, 1.6, 0.25), navy, C(255, 255, 255))
	prompt(drillBoard, "Dribbling drill ⚽", "La Granja Football Academy", "academyDrill", "dribble")
	for _, x in ipairs({ 120, 124 }) do -- agility ladders
		for zz = -20, 20, 2.5 do
			P(V(2.8, 0.34, 0.25), x, 0.32, zz, C(250, 220, 40), SMOOTH, NC)
		end
	end
	for zz = 40, 80, 20 do -- rebound boards for passing
		P(V(0.6, 2.4, 8), 124, 1.5, zz, navy, SMOOTH)
	end
	for _, q in ipairs({ { 92, -36 }, { 30, 6 }, { -40, 70 }, { 110, 100 }, { 0, -30 } }) do -- loose balls
		ball(f, 1.4, at(q[1], 0.9, q[2]).Position, white, SMOOTH)
	end

	-- young players and coaches
	local function pts(list)
		local out = {}
		for _, q in ipairs(list) do
			table.insert(out, at(q[1], 0, q[2]).Position)
		end
		return out
	end
	addPerson({ zone = z.id, path = pts({ { px - 34, pz - 52 }, { px + 34, pz - 52 }, { px + 34, pz + 52 }, { px - 34, pz + 52 } }) })
	addPerson({ zone = z.id, path = pts({ { px + 34, pz + 52 }, { px - 34, pz + 52 }, { px - 34, pz - 52 }, { px + 34, pz - 52 } }) })
	addPerson({ zone = z.id, path = pts({ { px - 30, pz - 50 }, { px + 30, pz - 50 }, { px + 30, pz + 50 }, { px - 30, pz + 50 } }) })
	addPerson({ zone = z.id, path = pts({ { 78, -30 }, { 106, -12 }, { 78, 6 }, { 106, 24 }, { 78, 42 }, { 106, 60 }, { 78, 78 }, { 106, 96 } }) })
	addPerson({ zone = z.id, path = pts({ { 120, -20 }, { 120, 20 } }) })
	addPerson({ zone = z.id, path = pts({ { qx - 12, qz - 10 }, { qx + 12, qz + 10 }, { qx - 12, qz + 10 }, { qx + 12, qz - 10 } }) })
	-- pairs passing to each other
	for _, q in ipairs({ { px - 10, pz - 20 }, { px + 10, pz - 20 }, { qx - 8, qz - 20 }, { qx + 8, qz - 20 } }) do
		local p = at(q[1], 0, q[2]).Position
		local other = at(q[1] < px + 1 and q[1] + 20 or q[1] - 20, 0, q[2]).Position
		if q[1] > qx - 10 and q[1] < qx + 10 then
			other = at(q[1] < qx and q[1] + 16 or q[1] - 16, 0, q[2]).Position
		end
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, V(other.X, p.Y, other.Z)) })
	end
	for _, q in ipairs({ { 66, -38 }, { qx + 11, goalZ - 18 }, { px, pz - 8 }, { 0, -60 } }) do -- coaches
		local p = at(q[1], 0, q[2]).Position
		addPerson({ zone = z.id, cf = CFrame.lookAt(p, at(q[1], 0, q[2] + 10).Position), wave = true })
	end

	WB.academy = {
		zone = z.id,
		gate = at(0, 0, -122).Position,
		gates = gates,
		drillStart = at(70, 0, -46),
		shootCf = CFrame.lookAt(shootSpot.Position + V(0, 3, 0) - (at(qx, 0, goalZ).Position - shootSpot.Position).Unit * 3, at(qx, 3, goalZ).Position),
		ball = shootSpot.Position,
		goal = at(qx, 0, goalZ).Position,
		goalRight = cf.RightVector,
	}
end

------------------------------------------------------------------
-- Build everything
------------------------------------------------------------------
function WB.build(catalog)
	CAT = catalog
	setupLighting()
	TrafficFolder = Instance.new("Folder")
	TrafficFolder.Name = "Traffic"
	TrafficFolder.Parent = workspace

	for _, z in ipairs(WB.ZONE_LIST) do
		WB.zones[z.id] = z
	end
	local builders = {
		home = buildHome, spain = buildSpain, usa = buildUSA, japan = buildJapan,
		france = buildFrance, dubai = buildDubai, brazil = buildBrazil, space = buildMoon,
		london = buildLondon, egypt = buildEgypt, india = buildIndia, madrid = buildMadrid,
		saudi = buildSaudi, china = Lands.buildChina, australia = Lands.buildAustralia,
	}
	for _, z in ipairs(WB.ZONE_LIST) do
		local ok, err = pcall(builders[z.id], z, catalog)
		if not ok then
			warn("[WorldBuilder] failed building " .. z.id .. ": " .. tostring(err))
			z.folder = z.folder or folder(z.id)
			z.spawn = z.spawn or CFrame.new(z.origin + V(0, 5, 0))
			z.airport = z.airport or z.origin
		else
			print("[WorldBuilder] built " .. z.name)
		end
		task.wait()
	end
	-- international schools, placed on open ground once every city is built
	for _, z in ipairs(WB.ZONE_LIST) do
		local st = SCHOOLS[z.id]
		if st and z.folder then
			local ok, err = pcall(function()
				local cf = findSchoolSite(z)
				if cf then
					buildSchool(z, cf, st)
					print("[WorldBuilder] 🏫 built " .. st.name)
				else
					warn("[WorldBuilder] no free space found for a school in " .. z.id)
				end
			end)
			if not ok then
				warn("[WorldBuilder] school in " .. z.id .. " failed: " .. tostring(err))
			end
			task.wait()
		end
	end
	-- La Granja Football Academy in Barcelona (after the school, so it finds its own free spot)
	if WB.zones.spain and WB.zones.spain.folder then
		local ok, err = pcall(function()
			local cf = findOpenSite(WB.zones.spain, 260, 220, { 650, 760, 880, 1000, 1120, 1240 })
			if cf then
				buildAcademy(WB.zones.spain, cf)
				print("[WorldBuilder] ⚽ built La Granja Football Academy")
			else
				warn("[WorldBuilder] no free space found for the football academy")
			end
		end)
		if not ok then
			warn("[WorldBuilder] football academy failed: " .. tostring(err))
		end
	end
	-- Dubai water sports: parasailing, jet skis and the Splash Island aqua park on the beach
	if WB.zones.dubai and WB.zones.dubai.folder then
		local ok, err = pcall(buildWaterSports, WB.zones.dubai)
		if ok then
			print("[WorldBuilder] 🪂 built Dubai water sports")
		else
			warn("[WorldBuilder] Dubai water sports failed: " .. tostring(err))
		end
	end
	-- Dubai Gold Souk: a free spot in the city (after the school and water sports)
	if WB.zones.dubai and WB.zones.dubai.folder then
		local ok, err = pcall(function()
			local cf = findOpenSite(WB.zones.dubai, 80, 52, { 260, 340, 420, 500, 580, 660, 760, 860 })
			if cf then
				buildGoldSouk(WB.zones.dubai, cf)
				print("[WorldBuilder] 🪙 built the Gold Souk")
			else
				warn("[WorldBuilder] no free space found for the Gold Souk")
			end
		end)
		if not ok then
			warn("[WorldBuilder] Gold Souk failed: " .. tostring(err))
		end
	end
	-- BIG AIRPORTS: runway, gates, tower, hangar and private jet hire behind every city's terminal (where there is room)
	for _, z in ipairs(WB.ZONE_LIST) do
		if z.id ~= "space" and z.id ~= "india" and z.folder then
			local ok, res = pcall(airportExtras, z)
			if not ok then
				warn("[WorldBuilder] big airport in " .. z.id .. " failed: " .. tostring(res))
			elseif res then
				print("[WorldBuilder] ✈️ built the big airport in " .. z.short)
			else
				warn("[WorldBuilder] no room for the big airport in " .. z.id)
			end
			task.wait()
		end
	end
	-- 🤼 the Mega Slam wrestling arena on open ground in New York
	if WB.zones.usa and WB.zones.usa.folder then
		local ok, err = pcall(function()
			local cf = findOpenSite(WB.zones.usa, 150, 130, { 560, 640, 720, 800, 880, 960, 1060, 1160 })
			if cf then
				Lands.wrestleArena(WB.zones.usa, cf)
				print("[WorldBuilder] 🤼 built the Mega Slam Arena")
			else
				warn("[WorldBuilder] no free space found for the wrestling arena")
			end
		end)
		if not ok then
			warn("[WorldBuilder] wrestling arena failed: " .. tostring(err))
		end
	end
	local okKit, errKit = pcall(buildVehicleKits)
	if not okKit then
		warn("[WorldBuilder] vehicle kits failed: " .. tostring(errKit))
	end
	-- WATER CHECK: prints what terrain is really at a few spots that must be water (see the Output window in Studio)
	task.delay(3, function()
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { workspace.Terrain }
		params.IgnoreWater = false
		local function probe(name, pos)
			local hit = workspace:Raycast(pos + V(0, 60, 0), V(0, -120, 0), params)
			print(string.format("[WaterCheck] %-28s %s at height %.1f", name,
				hit and hit.Material.Name or "NOTHING", hit and hit.Position.Y or 0))
		end
		local usa, home = WB.zones.usa, WB.zones.home
		if usa then
			probe("New York harbour", usa.origin + V(0, 0, -900))
			probe("next to Liberty Island", usa.origin + V(60, 0, -680))
		end
		if home then
			probe("Sunny City sea", home.origin + V(900, 0, 0))
		end
		local a = WB.amazon
		if a and a.path then
			for i = 2, math.min(#a.path, 8), 3 do
				probe("Amazon river point " .. i, a.path[i])
			end
		end
	end)
	-- PLACES to visit in every city (Places / Taxi app). pos = sidewalk or open square; the server finds the ground.
	local PLACES = {
		home = {
			{ "🗼 Sky Spire", V(17, 0, -313), "The city's giant twisting skyscraper and fountain lake" },
			{ "🦁 Sunny City Zoo", V(-330, 0, -372), "Lions, elephants, giraffes, penguins and more!" },
			{ "🏁 Street Race", V(-30, 0, 122), "Race through the city against the clock" },
			{ "🏎️ Car Dealer", V(17, 0, 50), "Buy supercars" },
		},
		spain = {
			{ "🏟️ Grand Stadium", V(0, 0, -17), "Live match, superstars, penalties and VIP seats" },
			{ "⛪ Basilica", V(230, 0, -17), "The famous towers of the old church" },
			{ "🏖️ Beach", V(-295, 0, -50), "Sun, sand and palm trees" },
		},
		madrid = {
			{ "👑 Royal Arena", V(0, 0, -17), "Steel-ribbon stadium with a live match" },
			{ "👑 Royal Palace of Madrid", V(235, 0, -150), "Walk in to the Throne Room: red velvet, gold lions, chandeliers" },
			{ "🖼️ Museo Thyssen-Bornemisza", V(-165, 0, 102), "Salmon-pink palace full of paintings, old masters to pop art" },
			{ "🏛️ City Gate", V(-230, 0, -17), "Granite gate on a flower roundabout" },
		},
		usa = { { "🗽 Harbour & Statue view", V(0, 0, -313), "Look out over the water to the statue" }, { "🏖️ Atlantic beach & lighthouse", V(626, 2, 120), "Boardwalk, sandy beach and the open Atlantic Ocean" },
			{ "🌃 Times Square", V(-55, 0, 92), "Giant glowing screens, the red steps and Broadway shows" },
			{ "🏙️ Empire State Building", V(165, 0, -18), "Art Deco lobby and a lift to the 86th-floor deck" },
			{ "🌉 Brooklyn Bridge", V(-450, 0, -170), "Walk over the stone towers and cables to Brooklyn" },
			{ "🎠 Brooklyn Bridge Park", V(-520, 0, -790), "Waterfront park, the carousel and brownstone streets" } },
		japan = { { "⛩️ Temple", V(0, 0, -120), "Red gates and the old temple" } },
		france = {
			{ "🗼 Iron Tower (ground)", V(0, 0, -150), "Walk under the giant iron tower" },
			{ "🎠 Carousel & park", V(-25, 0, -130), "Lawns, carousel, crêpes and souvenirs" },
			{ "🌊 The Seine & Pont des Arts", V(120, 0, -380), "Stone quays, river boats and the bridges" },
			{ "⛪ Notre-Dame", V(350, 0, -510), "The cathedral on its island: towers, rose window, walk inside" },
			{ "🖼️ The Louvre", V(60, 0, -600), "The glass pyramid — go down to see the Mona Lisa" },
		},
		dubai = { { "🍽️ Desert Rose Restaurant", V(262, 0, -210), "Sit down and order shawarma, biryani & more" },
			{ "🛍️ Dubai Grand Mall", V(-237, 0, -300), "Aquarium, ice rink, waterfall, dinosaur, shops & food court" },
			{ "⛲ Dancing Fountain", V(-237, 0, -180), "Burj Lake: watch the fountain show with the Burj behind" },
			{ "🔮 Museum of the Future", V(190, 0, -228), "The silver ring covered in Arabic writing" },
			{ "🌍 World Village", V(-380, 0, 490), "Pavilions from around the world, food, big wheel" },
			{ "🌸 Blossom Garden", V(-10, 0, 490), "Heart arches, a flower castle and a flower jumbo jet" },
			{ "🐪 Desert Safari", V(-985, 0, 300), "Bedouin camp, camels, BBQ dinner and dune bashing" }, { "🏜️ Desert dunes", V(-900, 0, 120), "Golden sand dunes outside the city" }, { "🏖️ Beach", V(285, 0, -60), "Beach with waves and ships out at sea" } },
		brazil = { { "⛰️ Mountain & statue", V(0, 0, -180), "The big mountain over the bay" }, { "🏖️ Beach", V(285, 0, 0), "Famous beach with palms" } },
		london = {
			{ "🕰️ Big Ben & Parliament", V(-150, 0, -116), "The famous clock tower by the Thames" },
			{ "🌉 Tower Bridge", V(220, 0, -138), "Walk across, then ride up to the glass-floor walkways" },
			{ "🏰 Tower of London & Crown Jewels", V(116, 0, -138), "Castle from 1078, Beefeaters, ravens and the crowns" },
			{ "👑 Buckingham Palace", V(-405, 0, 8), "The King's Guard, the golden memorial and The Mall" },
			{ "⛪ Westminster Abbey", V(-322, 0, -40), "Royal church with two tall west towers" },
			{ "⛪ St Paul's Cathedral", V(-104, 0, -136), "The great dome — go up to the Stone Gallery" },
			{ "🎡 Thames Wheel", V(-190, 0, -326), "Ride a glass pod high over the river" },
			{ "🔺 The Shard", V(145, 0, -330), "London's highest view, 244 m up" },
			{ "🌿 Sky Dome Garden", V(165, 0, -100), "Free garden on the 35th floor" },
			{ "🎨 Trafalgar Sq & National Gallery", V(-165, 0, -104), "Lions, fountains and famous paintings (free)" },
			{ "🏛️ British Museum", V(-55, 0, 6), "The Rosetta Stone, mummies and more (free)" },
			{ "🎭 Covent Garden", V(-55, 0, -104), "Market hall, street performers and theatres" },
			{ "🧺 Borough Market", V(150, 0, -320), "Food market by London Bridge" },
			{ "🖼️ Bankside Gallery", V(-40, 0, -330), "Modern art in an old power station" },
			{ "🌳 Hyde Park & Kensington Palace", V(-880, 0, -64), "Lake, pedal boats, Round Pond and the palace" },
			{ "🦕 Natural History Museum", V(-760, 0, 186), "Dinosaur and blue whale skeletons (free)" },
			{ "🏟️ Thames Park Stadium", V(760, 0, 112), "Live football match and VIP seats" },
			{ "🏏 Lord's Cricket Ground", V(760, 0, 182), "The Home of Cricket: live match, the Pavilion balcony & Old Father Time" },
			{ "🏰 Windsor Castle", V(-1130, 0, -10), "Royal day trip: Round Tower and the Long Walk" },
			{ "🎬 Movie Studio Tour", V(-1325, 0, 172), "Sets, props, a dragon and a steam train" },
		},
		egypt = {
			{ "🐫 Sphinx", V(-30, 0, -20), "The great lion statue" }, { "🔺 Pyramids & camels", V(90, 0, -140), "Ride past the pyramids" },
			{ "🔦 Inside the Great Pyramid", V(0, 0, -186), "Climb the steps and go inside to the King's Chamber" },
			{ "🌊 Nile Corniche", V(486, 0, -120), "Riverside walk, feluccas and cruise boats" },
			{ "🦁 Qasr al-Nil Bridge", V(556, 0, 24), "The bridge with the four bronze lions" },
			{ "🗼 Cairo Tower", V(405, 0, 212), "Lift to the top: the whole city and the Pyramids" },
			{ "🛍️ Khan el-Khalili", V(578, 0, 110), "The old bazaar: spices, lanterns, brass & carpets" },
			{ "☕ Mirror Café", V(565, 0, 128), "Sit down for mint tea, koshari and falafel" },
			{ "🏛️ Museum of Egyptian Civilization", V(560, 0, -322), "Giant pharaoh, gold treasures and the Royal Mummies" },
			{ "🏰 Saladin Citadel", V(1008, 0, 28), "Walk up to the Alabaster Mosque and the view" },
			{ "🌾 Nile fields", V(300, 0, -400), "Green fields and date palms by the river" },
		},
		india = {
			{ "🕌 Taj Mahal (Great Gate)", V(0, 0, -8), "Walk through the red gate to the garden and the Taj" },
			{ "📸 Taj photo spot", V(0, 0, -96), "The fountain in the middle of the garden — best view!" },
			{ "🌊 Yamuna riverbank", V(0, 2, -338), "Behind the Taj: the river, ghats and boats" },
			{ "🌙 Mehtab Bagh (across the bridge)", V(0, 0, -540), "Moonlight Garden: the best view of the Taj across the river" },
		},
		china = {
			{ "🧱 The Great Wall", V(0, 0, -604), "Climb the stairs at the gate and walk the wall over the mountains" },
			{ "🏯 Imperial Palace", V(0, 0, -12), "Red walls, golden roofs and the giant throne hall" },
			{ "🌊 Yellow River", V(586, 0, -230), "Riverside walk, stone bridge and boats" },
			{ "🐼 Panda Garden", V(165, 0, -8), "Giant pandas in a bamboo grove" },
			{ "🏮 Lantern Market", V(-165, 0, -8), "Red lanterns and food stalls" },
			{ "🗼 The Pagoda", V(165, 0, -116), "Five-storey pagoda in a cherry-blossom park" },
		},
		australia = {
			{ "🎭 Opera House", V(300, 0, -200), "White sail roofs out on the harbour" },
			{ "🌉 Harbour Bridge", V(165, 0, -420), "Walk over the big steel arch to Wildlife Island" },
			{ "🏄 Surf Beach", V(282, 0, 40), "Waves, surfboards and the surf club" },
		},
		saudi = {
			{ "🏟️ Riyadh Falcons Arena", V(0, 0, -17), "Live match, superstar posters and VIP seats" },
			{ "🌉 Kingdom Centre & Sky Bridge", V(222, 0, -186), "The arch tower with a mall — take the lift to the SKY BRIDGE" },
			{ "🏺 Souq Al-Tamr", V(150, 0, -14), "Spices, dates, perfume and carpets" },
			{ "🏰 Al Masmak Fortress", V(-230, 0, -196), "The mud-brick fort of 1902, now a museum" },
			{ "🕌 The Grand Mosque view", V(-230, 0, -16), "White domes and tall minarets" },
			{ "🐪 Desert camp", V(455, 0, -32), "Red dunes, camels and a Bedouin tent" },
			{ "🏰 At-Turaif (Diriyah)", V(-836, 0, -300), "UNESCO mud-brick old town above Wadi Hanifah" },
			{ "✨ Bujairi Terrace", V(-700, 0, -222), "Restaurants and cafés looking over the wadi" },
			{ "🏛️ The National Museum", V(-165, 0, 102), "Meteorite, ancient kingdoms and the story of Saudi Arabia" },
			{ "🟡 Al Faisaliah Tower", V(275, 0, -18), "Pointed tower with a golden globe you can sit inside" },
			{ "🌳 King Abdullah Park", V(110, 0, 100), "Lawns, a playground and a fountain show" },
			{ "💧 Wadi Namar Waterfall", V(-100, 0, -660), "Lake, cliffs, waterfall and a sunset corniche" },
			{ "✨ Neon Boulevard", V(-700, 0, 150), "Lights, screens, cafés and fountains (best at night)" },
			{ "🌍 Nations Boulevard", V(-960, 0, 168), "Lands from around the world round a lake" },
		},
	}
	for id, list in pairs(PLACES) do
		local z = WB.zones[id]
		if z then
			-- the airport stop: right outside the terminal doors, facing the airport (never on the roof)
			local ap = z.spawn and z.spawn.Position or (z.origin + V(-20, 4, 138))
			z.taxi = { { name = "✈️ Airport", cf = CFrame.lookAt(ap, ap + V(0, 0, 20)), pos = ap, desc = "Fly to another city" } }
			for _, t in ipairs(list) do
				table.insert(z.taxi, { name = t[1], pos = z.origin + t[2], desc = t[3] })
			end
		end
	end
	-- exact spots high up (no ground search)
	if WB.burj and WB.zones.dubai.taxi then
		table.insert(WB.zones.dubai.taxi, 2, { name = "🏙️ Burj Sky Tower", pos = WB.burj.lobby.Position + V(0, -4, 0), desc = "Lobby of the tallest tower — take the lift up!" })
		table.insert(WB.zones.dubai.taxi, 3, { name = "🌆 Burj Sky Deck", cf = WB.burj.deck, desc = "Straight to the view at the very top" })
	end
	if WB.waterSports and WB.zones.dubai.taxi then
		table.insert(WB.zones.dubai.taxi, 2, { name = "🪂 Water Sports & Aqua Park", pos = WB.waterSports.club, desc = "Parasailing, jet skis and the Splash Island floating park" })
	end
	if WB.catchGame and WB.zones.dubai.taxi then
		table.insert(WB.zones.dubai.taxi, 3, { name = "🎁 Parachute Catch (beach)", pos = WB.catchGame.booth + V(-6, 0, 0), desc = "Catch the gifts floating down before they land!" })
	end
	if WB.goldSouk and WB.zones.dubai.taxi then
		table.insert(WB.zones.dubai.taxi, 2, { name = "🪙 Gold Souk", pos = WB.goldSouk.entrance, desc = "Jewellery shops — buy and sell gold at the live price" })
	end
	if WB.eiffel and WB.zones.france.taxi then
		table.insert(WB.zones.france.taxi, 3, { name = "🗼 Tower 2nd floor", cf = WB.eiffel.spots[2], desc = "115 m up, great view of Paris" })
		table.insert(WB.zones.france.taxi, 4, { name = "🗼 Tower summit", cf = WB.eiffel.spots[3], desc = "276 m — the very top!" })
	end
	if WB.lifts and WB.lifts.skyarch and WB.zones.saudi and WB.zones.saudi.taxi then
		table.insert(WB.zones.saudi.taxi, 3, { name = "🌉 Kingdom Centre Sky Bridge", cf = WB.lifts.skyarch.spots[1], desc = "300 m up, walk across the arch!" })
	end
	if WB.taj and WB.zones.india and WB.zones.india.taxi then
		table.insert(WB.zones.india.taxi, 3, { name = "🕌 Inside the Taj Mahal", cf = WB.taj.inside, desc = "The marble hall, the tombs and the jewelled screen" })
	end
	if WB.greatWall and WB.zones.china and WB.zones.china.taxi then
		table.insert(WB.zones.china.taxi, 3, { name = "🏯 On top of the Great Wall", cf = WB.greatWall.top, desc = "Straight up to a watchtower high on the wall" })
	end
	if WB.harbour and WB.zones.australia and WB.zones.australia.taxi then
		table.insert(WB.zones.australia.taxi, 3, { name = "🦘 Wildlife Island", pos = WB.harbour.island, desc = "Kangaroos and koalas in the gum trees" })
		table.insert(WB.zones.australia.taxi, 4, { name = "🌉 On the bridge", cf = WB.harbour.deck, desc = "Halfway across, under the big arch" })
	end
	if WB.arena and WB.zones.usa and WB.zones.usa.taxi then
		table.insert(WB.zones.usa.taxi, 2, { name = "🤼 Mega Slam Arena", pos = WB.arena.entrance, desc = "Live wrestling show — big entrances, pyro and a title match!" })
	end
	if WB.amazon and WB.zones.brazil.taxi then
		table.insert(WB.zones.brazil.taxi, 2, { name = "🛶 Amazon Jungle Tour", cf = WB.amazon.lodgeCf, desc = "Taxi ride into the jungle to the rainforest lodge — then take the boat tour!" })
	end
	if WB.liberty and WB.zones.usa.taxi then
		table.insert(WB.zones.usa.taxi, { name = "⛴️ Liberty Island", pos = WB.liberty.island, desc = "Ferry to the island and walk around the statue" })
		table.insert(WB.zones.usa.taxi, { name = "🗽 Statue pedestal (top)", cf = WB.liberty.deck, desc = "Stand right at the statue's feet, high above the harbour" })
	end
	for id, sc in pairs(WB.schools) do
		local zz = WB.zones[id]
		if zz and zz.taxi then
			table.insert(zz.taxi, { name = "🏫 International School", pos = sc.gate, desc = sc.name .. " — classes, pool, playground & sports" })
		end
	end
	if WB.academy and WB.zones.spain.taxi then
		table.insert(WB.zones.spain.taxi, 2, { name = "⚽ La Granja Football Academy", pos = WB.academy.gate, desc = "Youth football academy — dribbling & shooting drills" })
	end
	for id, dock in pairs(WB.boatDocks) do
		local zz = WB.zones[id]
		if zz and zz.taxi then
			table.insert(zz.taxi, { name = "🚤 Speedboats", pos = zz.origin + dock.land, desc = "Free speedboat — drive out to the big ships!" })
		end
	end
	if WB.rocketPad and WB.zones.home.taxi then
		table.insert(WB.zones.home.taxi, { name = "🚀 Space Center", pos = WB.rocketPad + V(0, 0, 8), desc = "Launch to the Moon" })
	end
	if WB.zones.space then
		WB.zones.space.taxi = {
			{ name = "🚀 Landing site", cf = WB.zones.space.spawn, desc = "The rocket and the way home" },
			{ name = "🛰️ Moon base", pos = WB.zones.space.origin + V(-10, 0, -120), desc = "Habitat modules and solar panels" },
			{ name = "🧑‍🚀 Lunar lander", pos = WB.zones.space.origin + V(120, 0, 10), desc = "The old landing craft and flag" },
		}
	end
	-- the back of each airport history board: the city's top sights (you see it walking away from the airport)
	for _, z in ipairs(WB.ZONE_LIST) do
		if z.boardBack and z.taxi then
			local lines = { "🗺️ TOP THINGS TO SEE IN " .. string.upper(z.short) }
			for i = 2, math.min(#z.taxi, 6) do
				table.insert(lines, z.taxi[i].name)
			end
			table.insert(lines, "📱 Phone → Places: a taxi takes you there")
			pcall(backText, z.boardBack, lines, C(45, 32, 22), C(250, 238, 210))
		end
	end
	print("[WorldBuilder] ✅ World ready!")
	task.spawn(function()
		WB.spawnPeople()
		WB.spawnMatches()
	end)
end

return WB
