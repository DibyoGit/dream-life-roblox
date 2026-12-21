--!nocheck
-- DubaiGames (ModuleScript)
--   • GOLD SOUK 🪙: the Gold Exchange window — live gold price with a chart, buy / sell buttons,
--     and how much profit (or loss) your gold would make if you sold it now.
--   • PARACHUTE CATCH 🪂🎁: gifts float down on little parachutes over the beach; run under them
--     and catch as many as you can in 60 seconds (gold boxes = 3 points, star boxes = 5).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local V = Vector3.new
local C = Color3.fromRGB
local FONT = Enum.Font.FredokaOne
local WHITE = C(255, 255, 255)
local GOLDC = C(255, 205, 60)

local DG = {}
local gui, Action

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(p, r)
	make("UICorner", { CornerRadius = UDim.new(0, r or 12) }, p)
end
local function ping(speed)
	local s = make("Sound", { SoundId = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.6, PlaybackSpeed = speed or 1 }, SoundService)
	s:Play()
	task.delay(2, function()
		s:Destroy()
	end)
end
local function money(n)
	n = math.floor(n + 0.5)
	local s = tostring(math.abs(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return (n < 0 and "-" or "") .. "$" .. out
end

------------------------------------------------------------------
-- 🪙 GOLD EXCHANGE window
------------------------------------------------------------------
local goldUI = nil
local function closeGold(tell)
	if goldUI then
		goldUI.frame:Destroy()
		goldUI = nil
		GuiService.SelectedObject = nil
		if tell then
			Action:FireServer("goldClose")
		end
	end
end

local function buildGold()
	local frame = make("Frame", {
		Name = "GoldExchange", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(560, 470), BackgroundColor3 = C(30, 24, 18),
	}, gui)
	corner(frame, 18)
	make("UIStroke", { Color = GOLDC, Thickness = 3 }, frame)
	make("TextLabel", {
		Size = UDim2.new(1, -60, 0, 36), Position = UDim2.fromOffset(14, 8), BackgroundTransparency = 1,
		Text = "🪙 GOLD EXCHANGE", Font = FONT, TextSize = 30, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = GOLDC,
	}, frame)
	local x = make("TextButton", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(36, 36),
		BackgroundColor3 = C(150, 50, 50), Text = "✕", Font = FONT, TextSize = 20, TextColor3 = WHITE,
	}, frame)
	corner(x, 18)
	x.Activated:Connect(function()
		closeGold(true)
	end)
	local ui = { frame = frame }
	ui.price = make("TextLabel", {
		Size = UDim2.new(0.5, 0, 0, 44), Position = UDim2.fromOffset(14, 50), BackgroundTransparency = 1,
		Text = "", Font = FONT, TextSize = 34, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = WHITE,
	}, frame)
	ui.change = make("TextLabel", {
		Size = UDim2.new(0.5, -28, 0, 24), Position = UDim2.new(0.5, 0, 0, 52), BackgroundTransparency = 1,
		Text = "", Font = FONT, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = WHITE,
	}, frame)
	ui.sell = make("TextLabel", {
		Size = UDim2.new(0.5, -28, 0, 20), Position = UDim2.new(0.5, 0, 0, 76), BackgroundTransparency = 1,
		Text = "", Font = FONT, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = C(210, 200, 180),
	}, frame)
	-- the price chart (last 6 minutes)
	local chart = make("Frame", {
		Size = UDim2.new(1, -28, 0, 96), Position = UDim2.fromOffset(14, 102), BackgroundColor3 = C(18, 14, 10),
	}, frame)
	corner(chart, 10)
	ui.chart = chart
	ui.bars = {}
	for i = 1, 24 do
		local b = make("Frame", {
			AnchorPoint = Vector2.new(0, 1), BorderSizePixel = 0, BackgroundColor3 = GOLDC,
			Position = UDim2.new((i - 1) / 24, 3, 1, -6), Size = UDim2.new(1 / 24, -4, 0, 10),
		}, chart)
		corner(b, 3)
		ui.bars[i] = b
	end
	ui.own = make("TextLabel", {
		Size = UDim2.new(1, -28, 0, 46), Position = UDim2.fromOffset(14, 204), BackgroundTransparency = 1,
		Text = "", Font = FONT, TextSize = 19, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = WHITE,
	}, frame)
	local function row(y, color)
		local r = make("Frame", { Size = UDim2.new(1, -28, 0, 52), Position = UDim2.fromOffset(14, y), BackgroundTransparency = 1 }, frame)
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8) }, r)
		return r
	end
	local buyRow, sellRow = row(256), row(316)
	ui.buyBtns, ui.sellBtns = {}, {}
	for _, g in ipairs({ 1, 5, 10, 50 }) do
		local b = make("TextButton", {
			Size = UDim2.new(0.25, -6, 1, 0), BackgroundColor3 = C(200, 150, 30), Text = "", Font = FONT, TextSize = 18, TextColor3 = C(30, 20, 10),
		}, buyRow)
		corner(b)
		b.Activated:Connect(function()
			Action:FireServer("goldTrade", "buy", g)
		end)
		ui.buyBtns[g] = b
	end
	for _, g in ipairs({ 1, 5, 10, "all" }) do
		local b = make("TextButton", {
			Size = UDim2.new(0.25, -6, 1, 0), BackgroundColor3 = C(60, 120, 70), Text = "", Font = FONT, TextSize = 18, TextColor3 = WHITE,
		}, sellRow)
		corner(b)
		b.Activated:Connect(function()
			Action:FireServer("goldTrade", "sell", g)
		end)
		ui.sellBtns[g] = b
	end
	ui.msg = make("TextLabel", {
		Size = UDim2.new(1, -28, 0, 40), Position = UDim2.fromOffset(14, 374), BackgroundTransparency = 1,
		Text = "", Font = FONT, TextSize = 18, TextWrapped = true, TextColor3 = GOLDC,
	}, frame)
	make("TextLabel", {
		Size = UDim2.new(1, -28, 0, 40), Position = UDim2.fromOffset(14, 418), BackgroundTransparency = 1,
		Text = "💡 The price changes every 15 seconds. Buy when it's LOW, sell when it's HIGH!\nThe shop buys gold back a little cheaper than it sells it.",
		Font = FONT, TextSize = 14, TextWrapped = true, TextColor3 = C(200, 190, 170),
	}, frame)
	if UIS.GamepadEnabled then
		GuiService.SelectedObject = ui.buyBtns[1]
	end
	return ui
end

function DG.gold(info)
	if not info then
		return
	end
	if not goldUI then
		if not info.open then
			return -- a price update for a window you already closed
		end
		goldUI = buildGold()
	end
	local ui = goldUI
	local h = info.history or { info.price }
	local prev = h[#h - 1] or info.price
	local diff = info.price - prev
	ui.price.Text = string.format("$%.2f / gram", info.price)
	ui.change.Text = diff > 0.005 and string.format("▲ +$%.2f  going UP", diff) or (diff < -0.005 and string.format("▼ −$%.2f  going DOWN", -diff) or "• steady")
	ui.change.TextColor3 = diff > 0.005 and C(110, 230, 120) or (diff < -0.005 and C(255, 110, 100) or WHITE)
	ui.sell.Text = string.format("We buy your gold at $%.2f / gram", info.sell)
	local lo, hi = math.huge, -math.huge
	for _, p in ipairs(h) do
		lo, hi = math.min(lo, p), math.max(hi, p)
	end
	if hi - lo < 2 then
		lo, hi = lo - 1, hi + 1
	end
	for i, b in ipairs(ui.bars) do
		local p = h[#h - 24 + i]
		b.Visible = p ~= nil
		if p then
			local k = (p - lo) / (hi - lo)
			b.Size = UDim2.new(1 / 24, -4, 0.15 + k * 0.75, 0)
			b.BackgroundColor3 = i == 24 and C(255, 240, 150) or GOLDC
		end
	end
	local grams, cost = info.grams or 0, info.cost or 0
	if grams > 0 then
		local worth = grams * info.sell
		local pl = worth - cost
		ui.own.Text = string.format("You own %d g of gold  •  worth %s now  •  you paid %s\n", grams, money(worth), money(cost))
			.. (pl >= 0 and ("📈 If you sell now: PROFIT " .. money(pl)) or ("📉 If you sell now: LOSS " .. money(-pl) .. " — maybe wait?"))
		ui.own.TextColor3 = pl >= 0 and C(150, 240, 150) or C(255, 160, 150)
	else
		ui.own.Text = "You don't own any gold yet. Cash: " .. money(info.cash or 0) .. "\nBuy some when the price looks low!"
		ui.own.TextColor3 = WHITE
	end
	for g, b in pairs(ui.buyBtns) do
		b.Text = "Buy " .. g .. " g\n" .. money(math.ceil(info.price * g))
	end
	for g, b in pairs(ui.sellBtns) do
		local n = g == "all" and grams or g
		b.Text = (g == "all" and "Sell ALL" or ("Sell " .. g .. " g")) .. "\n" .. money(math.floor(info.sell * n))
		b.AutoButtonColor = n <= grams and n > 0
		b.BackgroundTransparency = (n <= grams and n > 0) and 0 or 0.6
	end
	if info.msg then
		ui.msg.Text = info.msg
	end
end

------------------------------------------------------------------
-- 🪂🎁 PARACHUTE CATCH
------------------------------------------------------------------
local catching = nil
local GIFT_COLORS = { C(230, 50, 60), C(60, 140, 230), C(60, 190, 110), C(170, 90, 220), C(255, 140, 40) }
local CANOPY_COLORS = { C(255, 205, 40), C(240, 90, 150), C(60, 200, 230), C(250, 250, 250), C(120, 220, 90) }

local function part(parent, size, cf, color, mat, shape)
	local p = make("Part", {
		Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
		Size = size, CFrame = cf, Color = color, Material = mat or Enum.Material.SmoothPlastic,
	}, parent)
	if shape == "ball" then
		p.Shape = Enum.PartType.Ball
	elseif shape == "dome" then
		make("SpecialMesh", { MeshType = Enum.MeshType.Sphere }, p)
	end
	return p
end

-- one gift on its parachute. kind: 1 = gift (1 pt), 2 = gold box (3 pts), 3 = star box (5 pts)
local function makeDrop(parent, kind)
	local m = make("Model", { Name = "Drop" }, parent)
	local boxC = kind == 2 and C(255, 200, 40) or (kind == 3 and C(150, 70, 230) or GIFT_COLORS[math.random(#GIFT_COLORS)])
	local gift = part(m, V(2, 2, 2), CFrame.new(), boxC, kind == 1 and Enum.Material.SmoothPlastic or Enum.Material.Neon)
	part(m, V(2.05, 2.05, 0.35), CFrame.new(), WHITE)
	part(m, V(0.35, 2.05, 2.05), CFrame.new(), WHITE)
	part(m, V(0.7, 0.7, 0.7), CFrame.new(-0.35, 1.25, 0), WHITE, nil, "ball")
	part(m, V(0.7, 0.7, 0.7), CFrame.new(0.35, 1.25, 0), WHITE, nil, "ball")
	if kind == 3 then
		make("Sparkles", { SparkleColor = C(255, 240, 120) }, gift)
	end
	local canC = kind == 2 and C(255, 220, 90) or CANOPY_COLORS[math.random(#CANOPY_COLORS)]
	local canopy = part(m, V(7, 3, 7), CFrame.new(0, 6.5, 0), canC, Enum.Material.Fabric, "dome")
	part(m, V(7.05, 1.2, 2.2), CFrame.new(0, 7.3, 0), WHITE, Enum.Material.Fabric, "dome") -- a white stripe
	for _, p in ipairs({ V(-3, 5.8, -3), V(3, 5.8, -3), V(-3, 5.8, 3), V(3, 5.8, 3) }) do
		local a0 = make("Attachment", { Position = p - V(0, 6.5, 0) }, canopy)
		local a1 = make("Attachment", { Position = V(p.X > 0 and 0.8 or -0.8, 1, p.Z > 0 and 0.8 or -0.8) }, gift)
		make("Beam", { Attachment0 = a0, Attachment1 = a1, Width0 = 0.08, Width1 = 0.08, Color = ColorSequence.new(C(80, 80, 80)), FaceCamera = true, Segments = 1 }, gift)
	end
	m.PrimaryPart = gift
	return m
end

local function popText(pos, text, color)
	local p = part(workspace, V(0.2, 0.2, 0.2), CFrame.new(pos), WHITE)
	p.Transparency = 1
	local bb = make("BillboardGui", { Size = UDim2.fromOffset(160, 50), AlwaysOnTop = true, StudsOffset = V(0, 2, 0) }, p)
	local l = make("TextLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = text, Font = FONT, TextScaled = true,
		TextColor3 = color, TextStrokeTransparency = 0.2,
	}, bb)
	TweenService:Create(bb, TweenInfo.new(1), { StudsOffset = V(0, 6, 0) }):Play()
	TweenService:Create(l, TweenInfo.new(1), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.1, function()
		p:Destroy()
	end)
end

local function stopCatch(send)
	local c = catching
	if not c then
		return
	end
	catching = nil
	for _, conn in ipairs(c.conns) do
		conn:Disconnect()
	end
	c.folder:Destroy()
	if c.hum and c.hum.Parent then
		c.hum.WalkSpeed = c.ws
	end
	if send then
		Action:FireServer("catchDone", c.score)
		-- results card
		c.title.Text = "⏱ TIME'S UP!"
		c.score_l.Text = "🎁 " .. c.score .. " points  •  " .. c.caught .. " caught" .. (c.score > (c.best or 0) and (c.best or 0) > 0 and "\n🏆 NEW BEST!" or "")
		task.delay(3.5, function()
			c.ui:Destroy()
		end)
	else
		Action:FireServer("catchDone", -1)
		c.ui:Destroy()
	end
end

function DG.catchStart(info)
	if catching or not (info and info.center) then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and hrp) then
		return
	end
	local folder = make("Folder", { Name = "ParachuteCatch" }, workspace)
	local ui = make("Frame", { Name = "CatchUI", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, gui)
	local card = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.fromOffset(420, 86),
		BackgroundColor3 = C(240, 90, 150), BackgroundTransparency = 0.1,
	}, ui)
	corner(card, 16)
	local title = make("TextLabel", {
		Size = UDim2.new(1, 0, 0, 34), Position = UDim2.fromOffset(0, 4), BackgroundTransparency = 1,
		Text = "🪂 PARACHUTE CATCH", Font = FONT, TextSize = 28, TextColor3 = WHITE,
	}, card)
	local scoreL = make("TextLabel", {
		Size = UDim2.new(1, -16, 0, 40), Position = UDim2.fromOffset(8, 40), BackgroundTransparency = 1,
		Text = "", Font = FONT, TextSize = 22, TextColor3 = WHITE, TextWrapped = true,
	}, card)
	make("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 104), Size = UDim2.fromOffset(520, 24), BackgroundTransparency = 1,
		Text = "Run under the falling gifts! 🎁 = 1  •  🟨 gold = 3  •  🟪 star = 5   (follow the circles on the sand)",
		Font = FONT, TextSize = 16, TextColor3 = WHITE, TextStrokeTransparency = 0.3,
	}, ui)
	local quit = make("TextButton", {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -70), Size = UDim2.fromOffset(150, 46),
		BackgroundColor3 = C(170, 50, 40), Text = "✖ Stop game", Font = FONT, TextSize = 20, TextColor3 = WHITE,
	}, ui)
	corner(quit, 14)
	local c = {
		folder = folder, ui = ui, title = title, score_l = scoreL, hum = hum, ws = hum.WalkSpeed, conns = {},
		score = 0, caught = 0, drops = {}, t0 = os.clock(), nextDrop = 0, best = info.best,
	}
	catching = c
	hum.WalkSpeed = math.max(hum.WalkSpeed, 22) -- a little speed boost for running after gifts
	table.insert(c.conns, quit.Activated:Connect(function()
		stopCatch(false)
	end))
	table.insert(c.conns, hum.Died:Connect(function()
		stopCatch(false)
	end))
	table.insert(c.conns, player:GetAttributeChangedSignal("Zone"):Connect(function()
		stopCatch(false)
	end))
	local center, size, dur = info.center, info.size, info.duration or 60
	local groundY = center.Y
	table.insert(c.conns, RunService.Heartbeat:Connect(function(dt)
		if catching ~= c then
			return
		end
		if not hrp.Parent then
			stopCatch(false)
			return
		end
		local now = os.clock()
		local left = dur - (now - c.t0)
		scoreL.Text = string.format("🎁 %d points     ⏱ %d s", c.score, math.max(0, math.ceil(left)))
		if left <= 0 then
			stopCatch(true)
			return
		end
		-- drop a new gift every ~0.8 s, near you (but always over the beach)
		if now >= c.nextDrop then
			c.nextDrop = now + (left > 20 and 0.85 or 0.6)
			local r = math.random()
			local kind = r < 0.07 and 3 or (r < 0.25 and 2 or 1)
			local px = math.clamp(hrp.Position.X + math.random(-22, 22), center.X - size.X / 2, center.X + size.X / 2)
			local pz = math.clamp(hrp.Position.Z + math.random(-34, 34), center.Z - size.Z / 2, center.Z + size.Z / 2)
			local m = makeDrop(folder, kind)
			local marker = part(folder, V(0.2, 5, 5), CFrame.new(px, groundY + 0.15, pz) * CFrame.Angles(0, 0, math.rad(90)),
				kind == 2 and C(255, 200, 40) or (kind == 3 and C(170, 90, 230) or C(255, 255, 255)), Enum.Material.Neon)
			marker.Shape = Enum.PartType.Cylinder
			marker.Transparency = 0.85
			table.insert(c.drops, {
				m = m, marker = marker, kind = kind, x = px, z = pz, y = groundY + 60 + math.random(0, 15),
				speed = kind == 1 and math.random(60, 85) / 10 or 10, phase = math.random() * 6,
			})
		end
		-- move the gifts down; catch or land
		local me = hrp.Position
		for i = #c.drops, 1, -1 do
			local d = c.drops[i]
			d.y -= d.speed * dt
			local sway = math.sin(now * 1.3 + d.phase) * 1.2
			local pos = V(d.x + sway, d.y, d.z)
			d.m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, now * 0.4 + d.phase, math.sin(now * 1.3 + d.phase) * 0.12))
			d.marker.Transparency = 0.85 - math.clamp(1 - (d.y - groundY) / 60, 0, 1) * 0.55
			local flat = V(pos.X - me.X, 0, pos.Z - me.Z).Magnitude
			local dy = pos.Y - me.Y
			if flat < 5 and dy < 7 and dy > -4 then
				local pts = d.kind == 3 and 5 or (d.kind == 2 and 3 or 1)
				c.score += pts
				c.caught += 1
				ping(1 + math.min(c.caught, 20) * 0.03)
				popText(pos, d.kind == 3 and "+5 ⭐ STAR!" or (d.kind == 2 and "+3 GOLD!" or "+1"), d.kind == 3 and C(220, 160, 255) or (d.kind == 2 and GOLDC or WHITE))
				d.m:Destroy()
				d.marker:Destroy()
				table.remove(c.drops, i)
			elseif d.y < groundY + 1 then
				-- landed: the parachute flops over and the gift fades away
				local m, mk = d.m, d.marker
				table.remove(c.drops, i)
				mk:Destroy()
				for _, p in ipairs(m:GetDescendants()) do
					if p:IsA("BasePart") then
						TweenService:Create(p, TweenInfo.new(0.8), { Transparency = 1 }):Play()
					end
				end
				task.delay(0.9, function()
					m:Destroy()
				end)
			end
		end
	end))
end

function DG.init(screenGui, actionRemote)
	gui = screenGui
	Action = actionRemote
	player.CharacterRemoving:Connect(function()
		stopCatch(false)
		closeGold(true)
	end)
	-- walking away from the shop closes the gold window
	task.spawn(function()
		while true do
			task.wait(1)
			if goldUI then
				local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if not hrp or player:GetAttribute("Zone") ~= "dubai" then
					closeGold(true)
				end
			end
		end
	end)
end

return DG
