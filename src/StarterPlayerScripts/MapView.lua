--!nocheck
-- MapView (ModuleScript): 🗺️ the MAP
--   • a round minimap in the corner: the city around you, seen from above, with you (arrow) and other players
--   • tap / click the circle (or press G, or R3 on a controller) for the BIG MAP: a 3D miniature of the whole city —
--     every building, tree, ship and statue in small — that you can move around, zoom, turn and tilt.
--     Tap a 📍 place on it to take a taxi there.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local CAS = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")

local player = Players.LocalPlayer
local V = Vector3.new
local C = Color3.fromRGB
local FONT = Enum.Font.FredokaOne
local WHITE = C(255, 255, 255)

local MV = {}
local gui, Action, getCatalog
local vp, cam, mini
local miniHolder, miniFrame, bigFrame, bigHolder, statusL, miniArrow, bigArrow, crosshair
local labelsFolder, dotsMini, dotsBig
local builtZone, buildToken = nil, nil
local isOpen = false
local showBtn = nil -- small 🗺️ button shown when the minimap is switched off
local function miniOff()
	return player:GetAttribute("MapHidden") == true
end
local function refreshMini()
	if not miniHolder then
		return
	end
	miniHolder.Visible = not isOpen and not miniOff()
	showBtn.Visible = not isOpen and miniOff()
end
local MAX_PARTS = 5000
local MINI_RADIUS = 170 -- studs from the centre to the edge of the minimap
local FOV = 30
-- big map camera
local focus, yaw, pitch, dist = V(0, 0, 0), 0, math.rad(58), 900
local groundY = 0

local terrainParams = RaycastParams.new()
terrainParams.FilterType = Enum.RaycastFilterType.Include
terrainParams.FilterDescendantsInstances = { workspace.Terrain }
terrainParams.IgnoreWater = false

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(p, r)
	make("UICorner", { CornerRadius = r or UDim.new(0, 12) }, p)
end
local function myRoot()
	local ch = player.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end
local function headingOf(cf)
	local l = cf.LookVector
	return math.atan2(-l.X, -l.Z) -- 0 = north (-Z)
end

------------------------------------------------------------------
-- building the miniature
------------------------------------------------------------------
local SHAPED_MESHES = {
	[Enum.MeshType.Sphere] = true, [Enum.MeshType.Cylinder] = true, [Enum.MeshType.Brick] = true, [Enum.MeshType.Wedge] = true,
}
local function copyPart(p)
	local c
	if p:IsA("MeshPart") then
		local ok, r = pcall(function()
			return p:Clone()
		end)
		if not (ok and r) then
			return nil
		end
		c = r
		c:ClearAllChildren()
	elseif p:IsA("WedgePart") or p:IsA("CornerWedgePart") then
		c = Instance.new(p.ClassName)
	elseif p:IsA("Part") then
		c = Instance.new("Part")
		c.Shape = p.Shape
		local sm = p:FindFirstChildOfClass("SpecialMesh")
		if sm and SHAPED_MESHES[sm.MeshType] then
			make("SpecialMesh", { MeshType = sm.MeshType, Scale = sm.Scale, Offset = sm.Offset }, c)
		end
	else
		return nil
	end
	c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow = true, false, false, false, false
	c.Size = p.Size
	c.CFrame = p.CFrame
	c.Color = p.Color
	c.Material = p.Material
	c.Transparency = p.Transparency
	c.Reflectance = 0
	return c
end

local function terrainColor(mat)
	if mat == Enum.Material.Water then
		return C(55, 130, 205)
	end
	local ok, col = pcall(function()
		return workspace.Terrain:GetMaterialColor(mat)
	end)
	return ok and col or C(110, 140, 80)
end

local function build(zone)
	local token = {}
	buildToken = token
	builtZone = zone
	mini:ClearAllChildren()
	local world = workspace:FindFirstChild("World")
	local zf = world and world:FindFirstChild(zone)
	local root = myRoot()
	if not (zf and root) then
		builtZone = nil
		return
	end
	statusL.Text = "🗺️ Drawing the map…"
	statusL.Visible = true
	-- 1) everything big enough to see from above, biggest first
	local list = {}
	for i, d in ipairs(zf:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.85 then
			local s = d.Size
			if math.max(s.X, s.Y, s.Z) >= 2.5 then
				list[#list + 1] = { d, s.X * s.Z + s.Y * math.max(s.X, s.Z) * 0.5 }
			end
		end
		if i % 4000 == 0 then
			task.wait()
			if buildToken ~= token then
				return
			end
		end
	end
	table.sort(list, function(a, b)
		return a[2] > b[2]
	end)
	-- 2) the ground: terrain sampled on a grid (grass, sand, water, rock… in their real colours)
	local c0 = root.Position
	local minX, maxX, minZ, maxZ = c0.X - 300, c0.X + 300, c0.Z - 300, c0.Z + 300
	for i = 1, math.min(#list, 3000) do
		local p = list[i][1].Position
		minX, maxX, minZ, maxZ = math.min(minX, p.X), math.max(maxX, p.X), math.min(minZ, p.Z), math.max(maxZ, p.Z)
	end
	minX, maxX = math.max(minX - 150, c0.X - 1700), math.min(maxX + 150, c0.X + 1700)
	minZ, maxZ = math.max(minZ - 150, c0.Z - 1700), math.min(maxZ + 150, c0.Z + 1700)
	local cell = math.max(16, math.max(maxX - minX, maxZ - minZ) / 110)
	local rays = 0
	local sumY, nY = 0, 0
	for z = minZ, maxZ, cell do
		local runStart, runMat, runY = nil, nil, nil
		local function flush(xEnd)
			if runStart and runMat then
				local len = xEnd - runStart
				make("Part", {
					Anchored = true, CanCollide = false, CastShadow = false, Material = Enum.Material.SmoothPlastic,
					Size = V(len, 2, cell), CFrame = CFrame.new((runStart + xEnd) / 2, runY - 1, z),
					Color = terrainColor(runMat), Transparency = runMat == Enum.Material.Water and 0.1 or 0,
				}, mini)
			end
		end
		for x = minX, maxX, cell do
			local hit = workspace:Raycast(V(x, c0.Y + 500, z), V(0, -1200, 0), terrainParams)
			local mat, y = hit and hit.Material, hit and math.floor(hit.Position.Y / 2 + 0.5) * 2
			if hit then
				sumY += hit.Position.Y
				nY += 1
			end
			if mat ~= runMat or y ~= runY then
				flush(x - cell / 2)
				runStart, runMat, runY = x - cell / 2, mat, y
			end
			rays += 1
			if rays % 600 == 0 then
				task.wait()
				if buildToken ~= token then
					return
				end
			end
		end
		flush(maxX + cell / 2)
	end
	groundY = nY > 0 and sumY / nY or c0.Y
	-- 3) the buildings and everything else, in small
	for i = 1, math.min(#list, MAX_PARTS) do
		local c = copyPart(list[i][1])
		if c then
			c.Parent = mini
		end
		if i % 400 == 0 then
			task.wait()
			if buildToken ~= token then
				return
			end
		end
	end
	statusL.Visible = false
end

------------------------------------------------------------------
-- camera + projecting world points onto the map
------------------------------------------------------------------
local function camCF(f, yw, pt, d)
	local rot = CFrame.Angles(0, yw, 0) * CFrame.Angles(-pt, 0, 0)
	return CFrame.new(f + rot:VectorToWorldSpace(V(0, 0, d))) * rot
end

-- world point -> pixel position inside the frame showing the viewport (nil if behind the camera)
local function project(worldPos, frame)
	local p = cam.CFrame:PointToObjectSpace(worldPos)
	if p.Z >= -0.1 then
		return nil
	end
	local size = frame.AbsoluteSize
	if size.Y < 1 then
		return nil
	end
	local t = math.tan(math.rad(cam.FieldOfView / 2))
	local aspect = size.X / size.Y
	local nx = p.X / (-p.Z * t * aspect)
	local ny = p.Y / (-p.Z * t)
	return Vector2.new((nx + 1) / 2 * size.X, (1 - ny) / 2 * size.Y)
end

------------------------------------------------------------------
-- UI
------------------------------------------------------------------
local function buildUI()
	-- the minimap (top right, under the money bar)
	miniHolder = make("Frame", {
		Name = "MiniMap", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(176, 176),
		BackgroundColor3 = C(20, 22, 30), BackgroundTransparency = 0.1,
	}, gui)
	corner(miniHolder, UDim.new(0.5, 0))
	make("UIStroke", { Color = C(255, 255, 255), Thickness = 3, Transparency = 0.15 }, miniHolder)
	miniFrame = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ClipsDescendants = false }, miniHolder)
	vp = make("ViewportFrame", {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = C(70, 105, 70), BackgroundTransparency = 0,
		Ambient = C(170, 170, 175), LightColor = C(255, 250, 235), LightDirection = V(-0.4, -1, -0.3),
	}, miniFrame)
	corner(vp, UDim.new(0.5, 0))
	cam = make("Camera", { FieldOfView = FOV }, vp)
	vp.CurrentCamera = cam
	mini = make("Folder", { Name = "Miniature" }, vp)
	dotsMini = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3 }, miniHolder)
	miniArrow = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(26, 26),
		BackgroundTransparency = 1, Text = "▲", TextSize = 24, Font = Enum.Font.GothamBlack, TextColor3 = C(255, 220, 40),
		TextStrokeTransparency = 0, ZIndex = 5,
	}, miniHolder)
	make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(20, 18),
		BackgroundTransparency = 1, Text = "N", TextSize = 16, Font = Enum.Font.GothamBlack, TextColor3 = C(255, 90, 80),
		TextStrokeTransparency = 0.2, ZIndex = 5,
	}, miniHolder)
	make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 4), Size = UDim2.fromOffset(170, 18),
		BackgroundTransparency = 1, Text = "🗺️ Tap for big map (G)", TextSize = 13, Font = FONT, TextColor3 = WHITE,
		TextStrokeTransparency = 0.3,
	}, miniHolder)
	statusL = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.75), Size = UDim2.fromOffset(160, 20),
		BackgroundTransparency = 1, Text = "", TextSize = 13, Font = FONT, TextColor3 = WHITE, TextStrokeTransparency = 0.2, ZIndex = 6, Visible = false,
	}, miniHolder)
	local tap = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 10 }, miniHolder)
	tap.Activated:Connect(function()
		MV.toggle()
	end)
	-- ✕ switches the minimap off (remembered); the little 🗺️ button brings it back
	local hideBtn = make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 22, 0, 22), Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = C(200, 50, 50), Text = "✕", TextSize = 18, Font = Enum.Font.GothamBlack, TextColor3 = WHITE, ZIndex = 12,
	}, miniHolder)
	corner(hideBtn, UDim.new(0.5, 0))
	hideBtn.Activated:Connect(function()
		player:SetAttribute("MapHidden", true) -- instantly on your screen
		Action:FireServer("setMapHidden", true) -- and saved for next time
		refreshMini()
	end)
	showBtn = make("TextButton", {
		Name = "MapButton", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(54, 54),
		BackgroundColor3 = C(20, 22, 30), BackgroundTransparency = 0.1, Text = "🗺️", TextSize = 30, Font = FONT, TextColor3 = WHITE, Visible = false,
	}, gui)
	corner(showBtn, UDim.new(0.5, 0))
	make("UIStroke", { Color = C(255, 255, 255), Thickness = 2, Transparency = 0.2 }, showBtn)
	showBtn.Activated:Connect(function()
		player:SetAttribute("MapHidden", false)
		Action:FireServer("setMapHidden", false)
		refreshMini()
	end)

	-- the big map (full screen)
	bigFrame = make("Frame", {
		Name = "BigMap", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C(15, 18, 28), BackgroundTransparency = 0.05, Visible = false, ZIndex = 20,
	}, gui)
	bigHolder = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 18), Size = UDim2.new(1, -40, 1, -110),
		BackgroundTransparency = 1, ZIndex = 21,
	}, bigFrame)
	dotsBig = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 24 }, bigHolder)
	labelsFolder = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 25 }, bigHolder)
	bigArrow = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1, Text = "▲", TextSize = 30,
		Font = Enum.Font.GothamBlack, TextColor3 = C(255, 220, 40), TextStrokeTransparency = 0, ZIndex = 27,
	}, bigHolder)
	crosshair = make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 1,
		Text = "+", TextSize = 30, Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextTransparency = 0.3, ZIndex = 26, Visible = false,
	}, bigHolder)
	make("TextLabel", {
		Position = UDim2.fromOffset(20, 10), Size = UDim2.new(1, -40, 0, 34), BackgroundTransparency = 1, ZIndex = 30, Name = "Title",
		Text = "🗺️ MAP", TextSize = 28, Font = FONT, TextColor3 = C(255, 225, 120), TextXAlignment = Enum.TextXAlignment.Left,
	}, bigFrame)
	make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -40, 0, 22), BackgroundTransparency = 1, ZIndex = 30, Name = "Help",
		Text = "Drag to move • scroll / pinch to zoom • right-drag or ⟲ ⟳ to turn • tap a 📍 place to take a taxi there",
		TextSize = 15, Font = FONT, TextColor3 = C(210, 215, 230),
	}, bigFrame)
	local function btn(text, x, fn, w)
		local b = make("TextButton", {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, x, 0, 8), Size = UDim2.fromOffset(w or 44, 40),
			BackgroundColor3 = C(45, 50, 70), Text = text, TextSize = 20, Font = FONT, TextColor3 = WHITE, ZIndex = 31,
		}, bigFrame)
		corner(b)
		b.Activated:Connect(fn)
		return b
	end
	local close = btn("✕", -14, function()
		MV.close()
	end)
	close.BackgroundColor3 = C(170, 50, 50)
	btn("➕", -64, function()
		dist = math.clamp(dist * 0.75, 120, 3200)
	end)
	btn("➖", -114, function()
		dist = math.clamp(dist / 0.75, 120, 3200)
	end)
	btn("⟲", -164, function()
		yaw += math.rad(30)
	end)
	btn("⟳", -214, function()
		yaw -= math.rad(30)
	end)
	btn("⬆", -264, function()
		pitch = math.clamp(pitch + math.rad(10), math.rad(20), math.rad(89))
	end)
	btn("⬇", -314, function()
		pitch = math.clamp(pitch - math.rad(10), math.rad(20), math.rad(89))
	end)
	btn("📍 Me", -364, function()
		local r = myRoot()
		if r then
			focus = V(r.Position.X, groundY, r.Position.Z)
		end
	end, 80)

	-- mouse / touch: drag to pan, right-drag to turn, wheel / pinch to zoom
	local dragging, turning, last = false, false, nil
	bigHolder.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging, last = true, input.Position
		elseif t == Enum.UserInputType.MouseButton2 then
			turning, last = true, input.Position
		end
	end)
	UIS.InputEnded:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging = false
		elseif t == Enum.UserInputType.MouseButton2 then
			turning = false
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if not isOpen then
			return
		end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseWheel then
			dist = math.clamp(dist * (input.Position.Z > 0 and 0.85 or 1 / 0.85), 120, 3200)
		elseif (t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch) and last and (dragging or turning) then
			local d = input.Position - last
			last = input.Position
			if turning then
				yaw -= d.X * 0.006
				pitch = math.clamp(pitch + d.Y * 0.004, math.rad(20), math.rad(89))
			else
				local h = bigHolder.AbsoluteSize.Y
				local perPx = 2 * dist * math.tan(math.rad(FOV / 2)) / math.max(h, 1)
				local right = V(math.cos(yaw), 0, -math.sin(yaw))
				local fwd = V(-math.sin(yaw), 0, -math.cos(yaw))
				focus = focus - right * d.X * perPx + fwd * d.Y * perPx / math.max(math.sin(pitch), 0.4)
			end
		end
	end)
	UIS.TouchPinch:Connect(function(_touches, scale, _velocity, state)
		if isOpen and state == Enum.UserInputState.Change and scale > 0 then
			dist = math.clamp(dist / (1 + (scale - 1) * 0.08), 120, 3200)
		end
	end)
end

------------------------------------------------------------------
-- 📍 places on the big map (tap = taxi)
------------------------------------------------------------------
local placeButtons = {}
local function refreshPlaces()
	for _, b in ipairs(placeButtons) do
		b.btn:Destroy()
	end
	placeButtons = {}
	local cat = getCatalog and getCatalog()
	local zone = player:GetAttribute("Zone")
	local list = cat and cat.taxi and cat.taxi[zone]
	if not list then
		return
	end
	for i, p in ipairs(list) do
		if typeof(p.pos) == "Vector3" then
			local b = make("TextButton", {
				AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X,
				BackgroundColor3 = C(215, 150, 10), BackgroundTransparency = 0.05, Text = "📍 " .. p.name, TextSize = 14,
				Font = FONT, TextColor3 = WHITE, ZIndex = 28,
			}, labelsFolder)
			corner(b, UDim.new(0, 8))
			make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, b)
			b.Activated:Connect(function()
				MV.close()
				Action:FireServer("taxi", i)
			end)
			table.insert(placeButtons, { btn = b, pos = p.pos, idx = i })
		end
	end
end

------------------------------------------------------------------
-- player dots
------------------------------------------------------------------
local dotPool = { mini = {}, big = {} }
local function dots(which, frame, showNames)
	local pool = dotPool[which]
	local used = 0
	local zone = player:GetAttribute("Zone")
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player and plr:GetAttribute("Zone") == zone then
			local hrp = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
			local px = hrp and project(hrp.Position, frame)
			if px then
				used += 1
				local d = pool[used]
				if not d then
					d = make("TextLabel", {
						AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = C(80, 200, 255),
						Text = "", TextSize = 13, Font = FONT, TextColor3 = WHITE, TextStrokeTransparency = 0.2, ZIndex = 26,
					}, which == "mini" and dotsMini or dotsBig)
					corner(d, UDim.new(0.5, 0))
					make("UIStroke", { Color = WHITE, Thickness = 1.5 }, d)
					pool[used] = d
				end
				d.Visible = true
				d.Position = UDim2.fromOffset(px.X, px.Y)
				d.Text = showNames and ("       " .. plr.DisplayName) or ""
				d.TextXAlignment = Enum.TextXAlignment.Left
				if which == "mini" then
					local c = frame.AbsoluteSize / 2
					d.Visible = (px - c).Magnitude < c.X - 4
				end
			end
		end
	end
	for k = used + 1, #pool do
		pool[k].Visible = false
	end
end

------------------------------------------------------------------
-- open / close
------------------------------------------------------------------
local function sink()
	return Enum.ContextActionResult.Sink
end
local held = {}
local stick1, stick2 = Vector2.zero, Vector2.zero
local function padAction(name, state, input)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		stick1 = Vector2.new(input.Position.X, input.Position.Y)
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stick2 = Vector2.new(input.Position.X, input.Position.Y)
	else
		held[input.KeyCode] = state == Enum.UserInputState.Begin or state == Enum.UserInputState.Change
		if state == Enum.UserInputState.Begin then
			if input.KeyCode == Enum.KeyCode.ButtonB then
				MV.close()
			elseif input.KeyCode == Enum.KeyCode.ButtonA then
				-- take a taxi to the place nearest the middle of the screen
				local mid = bigHolder.AbsoluteSize / 2
				local best, bestD = nil, 90
				for _, pb in ipairs(placeButtons) do
					if pb.btn.Visible then
						local d = (Vector2.new(pb.btn.Position.X.Offset, pb.btn.Position.Y.Offset) - mid).Magnitude
						if d < bestD then
							best, bestD = pb, d
						end
					end
				end
				if best then
					MV.close()
					Action:FireServer("taxi", best.idx)
				end
			end
		end
	end
	return Enum.ContextActionResult.Sink
end

function MV.open()
	if isOpen then
		return
	end
	isOpen = true
	local r = myRoot()
	if r then
		focus = V(r.Position.X, groundY, r.Position.Z)
	end
	yaw, pitch, dist = 0, math.rad(58), 900
	vp.Parent = bigHolder
	for _, c in ipairs(vp:GetChildren()) do
		if c:IsA("UICorner") then
			c.CornerRadius = UDim.new(0, 14)
		end
	end
	vp.ZIndex = 22
	bigFrame.Visible = true
	miniHolder.Visible = false
	showBtn.Visible = false
	local cat = getCatalog and getCatalog()
	local zone = player:GetAttribute("Zone")
	local title = bigFrame:FindFirstChild("Title")
	for _, z in ipairs(cat and cat.zones or {}) do
		if z.id == zone and title then
			title.Text = "🗺️ " .. z.emoji .. " " .. z.name
		end
	end
	refreshPlaces()
	crosshair.Visible = UIS.GamepadEnabled
	held, stick1, stick2 = {}, Vector2.zero, Vector2.zero
	CAS:BindActionAtPriority("BigMapPad", padAction, false, 3000,
		Enum.KeyCode.Thumbstick1, Enum.KeyCode.Thumbstick2, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonL2,
		Enum.KeyCode.ButtonA, Enum.KeyCode.ButtonB, Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
		Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.Space)
	CAS:BindActionAtPriority("BigMapSink", sink, false, 2999, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonY)
	if builtZone ~= zone then
		task.spawn(build, zone)
	end
end

function MV.close()
	if not isOpen then
		return
	end
	isOpen = false
	CAS:UnbindAction("BigMapPad")
	CAS:UnbindAction("BigMapSink")
	bigFrame.Visible = false
	refreshMini()
	vp.Parent = miniFrame
	for _, c in ipairs(vp:GetChildren()) do
		if c:IsA("UICorner") then
			c.CornerRadius = UDim.new(0.5, 0)
		end
	end
	vp.ZIndex = 1
	GuiService.SelectedObject = nil
end

function MV.toggle()
	if isOpen then
		MV.close()
	else
		MV.open()
	end
end

------------------------------------------------------------------
function MV.init(screenGui, actionRemote, catalogGetter)
	gui = screenGui
	Action = actionRemote
	getCatalog = catalogGetter
	buildUI()
	refreshMini()
	player:GetAttributeChangedSignal("MapHidden"):Connect(refreshMini)
	UIS.InputBegan:Connect(function(input, gp)
		if gp then
			return
		end
		if input.KeyCode == Enum.KeyCode.G or input.KeyCode == Enum.KeyCode.ButtonR3 then
			MV.toggle()
		end
	end)
	player:GetAttributeChangedSignal("Zone"):Connect(function()
		MV.close()
		task.delay(2, function()
			local z = player:GetAttribute("Zone")
			if z and z ~= builtZone then
				build(z)
			end
		end)
	end)
	task.spawn(function()
		workspace:WaitForChild("World", 120)
		task.wait(6)
		local z = player:GetAttribute("Zone")
		if z and z ~= builtZone then
			build(z)
		end
	end)
	local camT = 0
	local lastMiniPos = nil
	RunService.RenderStepped:Connect(function(dt)
		local r = myRoot()
		if not r then
			return
		end
		local hdg = headingOf(r.CFrame)
		if isOpen then
			-- controller / keyboard: move, turn, zoom
			local panX, panY = stick1.X, stick1.Y
			if held[Enum.KeyCode.A] then
				panX -= 1
			end
			if held[Enum.KeyCode.D] then
				panX += 1
			end
			if held[Enum.KeyCode.W] then
				panY += 1
			end
			if held[Enum.KeyCode.S] then
				panY -= 1
			end
			if math.abs(panX) > 0.15 or math.abs(panY) > 0.15 then
				local right = V(math.cos(yaw), 0, -math.sin(yaw))
				local fwd = V(-math.sin(yaw), 0, -math.cos(yaw))
				focus += (right * panX + fwd * panY) * dist * 0.9 * dt
			end
			if math.abs(stick2.X) > 0.15 then
				yaw -= stick2.X * 1.6 * dt
			end
			if held[Enum.KeyCode.Q] then
				yaw += 1.6 * dt
			end
			if held[Enum.KeyCode.E] then
				yaw -= 1.6 * dt
			end
			if math.abs(stick2.Y) > 0.15 then
				pitch = math.clamp(pitch + stick2.Y * 1.2 * dt, math.rad(20), math.rad(89))
			end
			if held[Enum.KeyCode.ButtonR2] or held[Enum.KeyCode.Space] then
				dist = math.clamp(dist * (1 - 1.2 * dt), 120, 3200)
			end
			if held[Enum.KeyCode.ButtonL2] then
				dist = math.clamp(dist * (1 + 1.2 * dt), 120, 3200)
			end
			cam.FieldOfView = FOV
			cam.CFrame = camCF(focus, yaw, pitch, dist)
			lastMiniPos = nil
			-- you
			local px = project(r.Position, bigHolder)
			bigArrow.Visible = px ~= nil
			if px then
				bigArrow.Position = UDim2.fromOffset(px.X, px.Y)
				bigArrow.Rotation = -math.deg(hdg - yaw)
			end
			-- places
			for _, pb in ipairs(placeButtons) do
				local q = project(pb.pos + V(0, 4, 0), bigHolder)
				local size = bigHolder.AbsoluteSize
				pb.btn.Visible = q ~= nil and q.X > 0 and q.Y > 20 and q.X < size.X and q.Y < size.Y
				if q then
					pb.btn.Position = UDim2.fromOffset(q.X, q.Y)
				end
			end
			dots("big", bigHolder, true)
		elseif miniHolder.Visible then
			camT -= dt
			if camT <= 0 then
				camT = 1 / 15
				-- minimap: straight down, north up, centred on you
				-- ⚡ the little map picture is only re-drawn when you have actually moved (standing still costs nothing)
				local rp = r.Position
				if not lastMiniPos or (rp - lastMiniPos).Magnitude > 1.5 or cam.FieldOfView ~= FOV then
					lastMiniPos = rp
					local h = MINI_RADIUS / math.tan(math.rad(FOV / 2))
					cam.FieldOfView = FOV
					cam.CFrame = camCF(V(rp.X, rp.Y, rp.Z), 0, math.rad(89.9), h)
				end
				dots("mini", miniFrame, false)
			end
			miniArrow.Rotation = -math.deg(hdg)
		end
	end)
end

return MV
