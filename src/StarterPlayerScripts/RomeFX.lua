-- RomeFX: the Roman treasure hunt and the Trevi Fountain coin toss, on the player's screen.
--   📜 In Rome a scroll button shows 7 riddles; each leads to a golden Roman coin hidden at a landmark.
--   🪙 The coins spin and sparkle; the ones you have already found disappear (for you only).
--   ⛲ Throwing a coin in the Trevi Fountain: it flies over your shoulder and splashes into the pool.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB
local FONT = Enum.Font.GothamBold

local RFX = {}
local gui, Action = nil, nil
local btn, panel, toast = nil, nil, nil
local found = {}
local asked = false
local CLUES = {
	{ "colosseum", "🏟️ Where gladiators fought while 50,000 Romans cheered — go down into the tunnels under the arena" },
	{ "arch", "🏛️ A giant arch for the emperor Constantine, right next to the Colosseum — walk through the middle" },
	{ "forum", "🏺 Eight columns still stand in front of the Temple of Saturn in the old Forum" },
	{ "pantheon", "☀️ Stand under the only window of the great dome — it's open to the sky!" },
	{ "trevi", "⛲ Where people throw coins over their shoulder — look along the edge of the water" },
	{ "steps", "🪜 Climb the famous steps to the church with two bell towers — look by the obelisk at the top" },
	{ "navona", "🌊 Four giant river gods guard an obelisk in a long square — check the edge of their pool" },
}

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
	task.delay(3.6, function()
		if toast and toast:GetAttribute("T") == my then
			toast.Visible = false
		end
	end)
end

local function refresh()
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
	for i, cl in ipairs(CLUES) do
		local ok = found[cl[1]] == true
		if ok then
			got += 1
		end
		local t = Instance.new("TextLabel")
		t.LayoutOrder = i
		t.Size = UDim2.new(1, 0, 0, 30)
		t.BackgroundColor3 = ok and C(80, 120, 60) or C(120, 90, 55)
		t.BackgroundTransparency = 0.1
		t.Text = (ok and "✅ " or "🔍 ") .. cl[2]
		t.Font = FONT
		t.TextScaled = true
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.TextColor3 = C(255, 245, 220)
		corner(t, 8)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.Parent = t
		t.Parent = list
	end
	panel.Title.Text = "📜 ROMAN TREASURE HUNT  " .. got .. "/" .. #CLUES
	-- hide the coins this player has already picked up
	for _, c in ipairs(CollectionService:GetTagged("RomeCoin")) do
		if c:IsA("BasePart") then
			local gone = found[c:GetAttribute("Id")] == true
			c.LocalTransparencyModifier = gone and 1 or 0
			for _, d in ipairs(c:GetChildren()) do
				if d:IsA("ProximityPrompt") then
					d.Enabled = not gone
				elseif d:IsA("Sparkles") then
					d.Enabled = not gone
				end
			end
		end
	end
end

local function build()
	btn = Instance.new("TextButton")
	btn.Name = "RomeHunt"
	btn.AnchorPoint = Vector2.new(1, 0.5)
	btn.Position = UDim2.new(1, -14, 0.5, 40)
	btn.Size = UDim2.fromOffset(66, 66)
	btn.BackgroundColor3 = C(110, 70, 35)
	btn.BackgroundTransparency = 0.1
	btn.Text = "📜"
	btn.TextScaled = true
	btn.Font = FONT
	btn.Visible = false
	corner(btn, 33)
	btn.Parent = gui
	toast = Instance.new("TextLabel")
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 160)
	toast.Size = UDim2.fromOffset(580, 40)
	toast.BackgroundColor3 = C(60, 40, 20)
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
	panel.Size = UDim2.fromOffset(620, 340)
	panel.BackgroundColor3 = C(232, 214, 170)
	panel.Visible = false
	corner(panel, 16)
	panel.Parent = gui
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(16, 10)
	title.Size = UDim2.new(1, -80, 0, 34)
	title.Font = FONT
	title.TextScaled = true
	title.TextColor3 = C(90, 50, 20)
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
	list.Position = UDim2.fromOffset(16, 54)
	list.Size = UDim2.new(1, -32, 1, -96)
	list.Parent = panel
	local lay = Instance.new("UIListLayout")
	lay.Padding = UDim.new(0, 6)
	lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.Parent = list
	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.Position = UDim2.new(0, 16, 1, -36)
	hint.Size = UDim2.new(1, -32, 0, 26)
	hint.Font = FONT
	hint.TextScaled = true
	hint.TextColor3 = C(110, 70, 30)
	hint.Text = "Each coin is worth $50 — find all 7 for a $500 treasure! (taxis go to every landmark)"
	hint.Parent = panel
	close.Activated:Connect(function()
		panel.Visible = false
	end)
	btn.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			refresh()
			Action:FireServer("romeHuntGet")
		end
	end)
end

function RFX.hunt(info)
	if typeof(info) ~= "table" then
		return
	end
	if type(info.found) == "table" then
		found = info.found
	end
	refresh()
	if type(info.new) == "string" then
		local got = 0
		for _, cl in ipairs(CLUES) do
			if found[cl[1]] then
				got += 1
			end
		end
		showToast(got >= #CLUES and "🏆 You found ALL the Roman treasure!" or ("🪙 A golden Roman coin! " .. got .. "/" .. #CLUES .. " — press 📜 for the next riddle"))
	end
end

-- ⛲ the coin flies over your shoulder in an arc and splashes into the pool
function RFX.trevi(info)
	if typeof(info) ~= "table" or typeof(info.to) ~= "Vector3" then
		return
	end
	local ch = player.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local from = hrp.Position + V(0, 2.5, 0) + hrp.CFrame.LookVector * 0.6
	local to = info.to + V(math.random(-60, 60) / 10, 0, math.random(-40, 40) / 10)
	local coin = Instance.new("Part")
	coin.Shape = Enum.PartType.Cylinder
	coin.Size = V(0.15, 0.7, 0.7)
	coin.Color = C(240, 195, 70)
	coin.Material = Enum.Material.Metal
	coin.Reflectance = 0.3
	coin.Anchored, coin.CanCollide, coin.CanQuery, coin.CanTouch = true, false, false, false
	coin.CFrame = CFrame.new(from)
	coin.Parent = workspace
	local t0 = os.clock()
	local DUR = 1.1
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local u = math.min(1, (os.clock() - t0) / DUR)
		local p = from:Lerp(to, u) + V(0, 9 * 4 * u * (1 - u), 0)
		coin.CFrame = CFrame.new(p) * CFrame.Angles(u * 25, u * 9, 0)
		if u >= 1 then
			conn:Disconnect()
			coin:Destroy()
			-- the splash: rings spreading out on the water, and a few drops
			for k = 0, 1 do
				local ring = Instance.new("Part")
				ring.Shape = Enum.PartType.Cylinder
				ring.Size = V(0.1, 0.6, 0.6)
				ring.CFrame = CFrame.new(to + V(0, 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90))
				ring.Color = C(235, 250, 255)
				ring.Material = Enum.Material.SmoothPlastic
				ring.Transparency = 0.3
				ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch = true, false, false, false
				ring.Parent = workspace
				task.delay(k * 0.25, function()
					TweenService:Create(ring, TweenInfo.new(1.2), { Size = V(0.1, 7, 7), Transparency = 1 }):Play()
				end)
				game:GetService("Debris"):AddItem(ring, 1.8)
			end
			for _ = 1, 6 do
				local d = Instance.new("Part")
				d.Shape = Enum.PartType.Ball
				d.Size = V(0.35, 0.35, 0.35)
				d.Color = C(200, 240, 250)
				d.Transparency = 0.2
				d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false
				d.Position = to
				d.Parent = workspace
				local dir = V(math.random(-10, 10) / 10, 0, math.random(-10, 10) / 10)
				TweenService:Create(d, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = to + dir * 1.6 + V(0, 2.2, 0), Transparency = 1 }):Play()
				game:GetService("Debris"):AddItem(d, 0.6)
			end
			local snd = Instance.new("Sound")
			snd.SoundId = "rbxasset://sounds/electronicpingshort.wav"
			snd.Volume = 0.35
			snd.PlaybackSpeed = 1.4
			snd.Parent = gui
			snd:Play()
			game:GetService("Debris"):AddItem(snd, 2)
		end
	end)
	showToast("⛲ Splash! The legend says that now you'll come back to Rome one day")
end

function RFX.init(g, action)
	gui, Action = g, action
	build()
	local acc = 0
	local base = setmetatable({}, { __mode = "k" })
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		local here = player:GetAttribute("Zone") == "italy"
		-- spin the coins near the camera
		if here then
			local cam = workspace.CurrentCamera
			local cp = cam and cam.CFrame.Position
			local t = os.clock()
			for _, c in ipairs(CollectionService:GetTagged("RomeCoin")) do
				if c:IsA("BasePart") and cp then
					local b = base[c]
					if not b then
						b = c.Position
						base[c] = b
					end
					if (cp - b).Magnitude < 220 then
						c.CFrame = CFrame.new(b + V(0, math.sin(t * 2) * 0.2, 0)) * CFrame.Angles(0, t * 2.2, 0)
					end
				end
			end
		end
		if acc < 0.5 then
			return
		end
		acc = 0
		btn.Visible = here
		if not here and panel.Visible then
			panel.Visible = false
		end
		if here and not asked then
			asked = true
			Action:FireServer("romeHuntGet")
		end
	end)
end

return RFX
