-- NairobiFX: the safari photo passport and giraffe feeding, on the player's screen.
--   📷 In Nairobi a camera button appears (keyboard Z, controller L3). A photo "sees" every park animal
--      in the middle of your screen within range; the server checks you were really near them.
--   📔 The passport button shows which of the 11 animals you have photographed so far.
--   🦒 Feeding a giraffe: a food pellet flies to its mouth and out comes a long purple tongue!
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local CAS = game:GetService("ContextActionService")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB
local FONT = Enum.Font.GothamBold

local NFX = {}
local gui, Action = nil, nil
local camBtn, passBtn, panel, flash, toast = nil, nil, nil, nil, nil
local seen, ALL = {}, { "lion", "elephant", "giraffe", "zebra", "rhino", "buffalo", "hippo", "ostrich", "gazelle", "wildebeest", "crocodile" }
local NAMES = {
	lion = "🦁 Lion", elephant = "🐘 Elephant", giraffe = "🦒 Giraffe", zebra = "🦓 Zebra", rhino = "🦏 Rhino", buffalo = "🐃 Buffalo",
	hippo = "🦛 Hippo", ostrich = "🦤 Ostrich", gazelle = "🦌 Gazelle", wildebeest = "🐂 Wildebeest", crocodile = "🐊 Crocodile",
}
local SPECIES_OF = { lioness = "lion" }
local lastSnap = 0
local bound = false

local function corner(p, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 12)
	c.Parent = p
end

local function showToast(text)
	if not toast then
		return
	end
	toast.Text = text
	toast.Visible = true
	local my = os.clock()
	toast:SetAttribute("T", my)
	task.delay(3.2, function()
		if toast and toast:GetAttribute("T") == my then
			toast.Visible = false
		end
	end)
end

local function refreshPanel()
	if not panel then
		return
	end
	local list = panel:FindFirstChild("List")
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local got = 0
	for i, sp in ipairs(ALL) do
		local ok = seen[sp] == true
		if ok then
			got += 1
		end
		local t = Instance.new("TextLabel")
		t.LayoutOrder = i
		t.Size = UDim2.fromOffset(150, 34)
		t.BackgroundColor3 = ok and C(70, 120, 60) or C(70, 60, 50)
		t.BackgroundTransparency = 0.1
		t.Text = (ok and "✅ " or "❔ ") .. (ok and NAMES[sp] or "???")
		t.Font = FONT
		t.TextScaled = true
		t.TextColor3 = C(255, 245, 220)
		corner(t, 8)
		t.Parent = list
	end
	panel.Title.Text = "📔 SAFARI PASSPORT  " .. got .. "/" .. #ALL
end

local function build()
	camBtn = Instance.new("TextButton")
	camBtn.Name = "SafariCam"
	camBtn.AnchorPoint = Vector2.new(1, 0.5)
	camBtn.Position = UDim2.new(1, -14, 0.5, 40)
	camBtn.Size = UDim2.fromOffset(72, 72)
	camBtn.BackgroundColor3 = C(60, 45, 30)
	camBtn.BackgroundTransparency = 0.1
	camBtn.Text = "📷"
	camBtn.TextScaled = true
	camBtn.Font = FONT
	camBtn.Visible = false
	corner(camBtn, 36)
	camBtn.Parent = gui
	passBtn = camBtn:Clone()
	passBtn.Name = "SafariPassport"
	passBtn.Position = UDim2.new(1, -14, 0.5, 122)
	passBtn.Size = UDim2.fromOffset(60, 60)
	passBtn.Text = "📔"
	passBtn.Parent = gui
	flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = C(255, 255, 255)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = 50
	flash.Parent = gui
	toast = Instance.new("TextLabel")
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 160)
	toast.Size = UDim2.fromOffset(560, 40)
	toast.BackgroundColor3 = C(40, 30, 20)
	toast.BackgroundTransparency = 0.15
	toast.Font = FONT
	toast.TextScaled = true
	toast.TextColor3 = C(255, 235, 180)
	toast.Visible = false
	corner(toast, 10)
	toast.Parent = gui
	panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(500, 330)
	panel.BackgroundColor3 = C(214, 196, 150)
	panel.Visible = false
	corner(panel, 16)
	panel.Parent = gui
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(16, 10)
	title.Size = UDim2.new(1, -80, 0, 36)
	title.Font = FONT
	title.TextScaled = true
	title.TextColor3 = C(60, 40, 20)
	title.Parent = panel
	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -10, 0, 10)
	close.Size = UDim2.fromOffset(40, 40)
	close.BackgroundColor3 = C(150, 60, 40)
	close.Text = "✖"
	close.TextScaled = true
	close.Font = FONT
	close.TextColor3 = C(255, 255, 255)
	corner(close, 10)
	close.Parent = panel
	local list = Instance.new("Frame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(16, 56)
	list.Size = UDim2.new(1, -32, 1, -100)
	list.Parent = panel
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(150, 34)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = list
	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.Position = UDim2.new(0, 16, 1, -38)
	hint.Size = UDim2.new(1, -32, 0, 28)
	hint.Font = FONT
	hint.TextScaled = true
	hint.TextColor3 = C(90, 60, 30)
	hint.Text = "Drive or ride round the park and press 📷 (Z / L3) when animals are on screen"
	hint.Parent = panel
	close.Activated:Connect(function()
		panel.Visible = false
	end)
	passBtn.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			refreshPanel()
			Action:FireServer("passportGet")
		end
	end)
	camBtn.Activated:Connect(function()
		NFX.snap()
	end)
end

function NFX.snap()
	if os.clock() - lastSnap < 1.3 or player:GetAttribute("Zone") ~= "kenya" then
		return
	end
	lastSnap = os.clock()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local vs = cam.ViewportSize
	local found, names = {}, {}
	for _, pf in ipairs(CollectionService:GetTagged("Scan_AnimalPen")) do
		if pf:GetAttribute("Zone") == "kenya" then
			for _, a in ipairs(pf:GetChildren()) do
				if a:IsA("Model") then
					local sp = SPECIES_OF[a.Name] or a.Name
					if NAMES[sp] and not found[sp] then
						local pos = a:GetPivot().Position + V(0, 3, 0)
						local dist = (cam.CFrame.Position - pos).Magnitude
						local vp, on = cam:WorldToViewportPoint(pos)
						if on and dist < 180 and vp.X > vs.X * 0.08 and vp.X < vs.X * 0.92 and vp.Y > vs.Y * 0.08 and vp.Y < vs.Y * 0.92 then
							found[sp] = true
							table.insert(names, sp)
						end
					end
				end
			end
		end
	end
	flash.BackgroundTransparency = 0.1
	TweenService:Create(flash, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
	local snd = Instance.new("Sound")
	snd.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	snd.Volume = 0.5
	snd.Parent = gui
	snd:Play()
	game:GetService("Debris"):AddItem(snd, 2)
	if #names == 0 then
		showToast("📸 No animals in that photo — get closer and point the camera at them!")
		return
	end
	local pretty = {}
	for _, sp in ipairs(names) do
		table.insert(pretty, NAMES[sp])
	end
	showToast("📸 Snap! " .. table.concat(pretty, "  "))
	Action:FireServer("safariPhoto", names)
end

function NFX.passport(info)
	if typeof(info) ~= "table" then
		return
	end
	if type(info.seen) == "table" then
		seen = info.seen
	end
	if type(info.all) == "table" then
		ALL = info.all
	end
	refreshPanel()
	if type(info.new) == "table" and #info.new > 0 then
		local pretty = {}
		for _, sp in ipairs(info.new) do
			table.insert(pretty, NAMES[sp] or sp)
		end
		showToast("📔 New in your passport: " .. table.concat(pretty, "  "))
	end
end

-- 🦒 a pellet flies up to the giraffe; out comes its long dark-purple tongue to grab it
function NFX.feed(info)
	if typeof(info) ~= "table" or typeof(info.head) ~= "Vector3" then
		return
	end
	local ch = player.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	local from = hrp and (hrp.Position + V(0, 1.5, 0)) or info.from
	local pellet = Instance.new("Part")
	pellet.Shape = Enum.PartType.Ball
	pellet.Size = V(0.6, 0.6, 0.6)
	pellet.Color = C(150, 120, 70)
	pellet.Anchored, pellet.CanCollide, pellet.CanQuery = true, false, false
	pellet.Position = from
	pellet.Parent = workspace
	TweenService:Create(pellet, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { Position = info.head }):Play()
	task.delay(0.55, function()
		pellet:Destroy()
		local dir = (from - info.head)
		dir = V(dir.X, 0, dir.Z).Magnitude > 0.1 and V(dir.X, 0, dir.Z).Unit or V(1, 0, 0)
		local tongue = Instance.new("Part")
		tongue.Size = V(0.35, 0.2, 0.1)
		tongue.Color = C(70, 40, 90)
		tongue.Material = Enum.Material.SmoothPlastic
		tongue.Anchored, tongue.CanCollide, tongue.CanQuery = true, false, false
		local base = CFrame.lookAt(info.head, info.head + dir)
		tongue.CFrame = base
		tongue.Parent = workspace
		local outCf = base * CFrame.new(0, -0.1, -1.4)
		TweenService:Create(tongue, TweenInfo.new(0.35), { Size = V(0.35, 0.2, 2.8), CFrame = outCf }):Play()
		task.delay(0.7, function()
			TweenService:Create(tongue, TweenInfo.new(0.3), { Size = V(0.35, 0.2, 0.1), CFrame = base }):Play()
			task.delay(0.35, function()
				tongue:Destroy()
			end)
		end)
		local heart = Instance.new("Part")
		heart.Transparency = 1
		heart.Anchored, heart.CanCollide, heart.CanQuery = true, false, false
		heart.Size = V(1, 1, 1)
		heart.Position = info.head + V(0, 2, 0)
		heart.Parent = workspace
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(60, 60)
		bb.AlwaysOnTop = true
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = "💜"
		t.TextScaled = true
		t.Parent = bb
		bb.Parent = heart
		TweenService:Create(heart, TweenInfo.new(1.4), { Position = info.head + V(0, 7, 0) }):Play()
		game:GetService("Debris"):AddItem(heart, 1.5)
	end)
	showToast("🦒 Slurp! A giraffe's tongue is dark purple and as long as your arm!")
end

function NFX.init(g, action)
	gui, Action = g, action
	build()
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.5 then
			return
		end
		acc = 0
		local here = player:GetAttribute("Zone") == "kenya"
		camBtn.Visible = here
		passBtn.Visible = here
		if not here and panel.Visible then
			panel.Visible = false
		end
		if here and not bound then
			bound = true
			CAS:BindAction("SafariPhoto", function(_, state)
				if state == Enum.UserInputState.Begin then
					NFX.snap()
				end
				return Enum.ContextActionResult.Pass
			end, false, Enum.KeyCode.Z, Enum.KeyCode.ButtonL3)
		elseif not here and bound then
			bound = false
			CAS:UnbindAction("SafariPhoto")
		end
	end)
end

return NFX
