-- Restaurant (ModuleScript): sit-down restaurants
-- * sit on a restaurant seat and the menu pops up: tap a dish to order it (it's served on your table and you eat it)
-- * the people already sitting at the tables eat their food (their arm moves on your screen)
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local C = Color3.fromRGB
local FONT = Enum.Font.GothamBold

local R = {}
local gui, Action
local panel, list, title
local openSeat = nil

local function menuFor(id)
	local raw = workspace:GetAttribute("Menu_" .. tostring(id))
	if type(raw) ~= "string" then
		return nil
	end
	local ok, t = pcall(HttpService.JSONDecode, HttpService, raw)
	return ok and t or nil
end

local function close()
	openSeat = nil
	if panel then
		panel.Visible = false
	end
	if GuiService.SelectedObject and panel and GuiService.SelectedObject:IsDescendantOf(panel) then
		GuiService.SelectedObject = nil
	end
end

local function build()
	panel = Instance.new("Frame")
	panel.Name = "RestaurantMenu"
	panel.AnchorPoint = Vector2.new(1, 0.5)
	panel.Position = UDim2.new(1, -16, 0.5, 0)
	panel.Size = UDim2.fromOffset(300, 430)
	panel.BackgroundColor3 = C(40, 24, 18)
	panel.BackgroundTransparency = 0.08
	panel.Visible = false
	panel.ZIndex = 20
	panel.Parent = gui
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 16)
	cr.Parent = panel
	local st = Instance.new("UIStroke")
	st.Color = C(212, 175, 55)
	st.Thickness = 2
	st.Parent = panel
	title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -20, 0, 52)
	title.Position = UDim2.fromOffset(10, 6)
	title.BackgroundTransparency = 1
	title.Font = FONT
	title.TextScaled = true
	title.TextColor3 = C(255, 220, 140)
	title.ZIndex = 21
	title.Parent = panel
	list = Instance.new("ScrollingFrame")
	list.Size = UDim2.new(1, -16, 1, -116)
	list.Position = UDim2.fromOffset(8, 62)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.ZIndex = 21
	list.Parent = panel
	local lay = Instance.new("UIListLayout")
	lay.Padding = UDim.new(0, 6)
	lay.Parent = list
	local up = Instance.new("TextButton")
	up.Name = "StandUp"
	up.Size = UDim2.new(1, -16, 0, 42)
	up.Position = UDim2.new(0, 8, 1, -50)
	up.BackgroundColor3 = C(120, 40, 35)
	up.Font = FONT
	up.TextSize = 18
	up.TextColor3 = Color3.new(1, 1, 1)
	up.Text = "🚶 Stand up"
	up.ZIndex = 21
	up.Parent = panel
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0, 10)
	c2.Parent = up
	up.Activated:Connect(function()
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		close()
		if hum then
			hum.Sit = false
			hum.Jump = true
		end
	end)
end

local function open(seat)
	local items = menuFor(seat:GetAttribute("Dine"))
	if not items then
		return
	end
	openSeat = seat
	title.Text = "🍽️ " .. tostring(seat:GetAttribute("DineName") or "Restaurant") .. "\nTap a dish to order"
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("TextButton") then
			c:Destroy()
		end
	end
	local first
	for i, it in ipairs(items) do
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -8, 0, 44)
		b.BackgroundColor3 = (i % 2 == 0) and C(95, 55, 35) or C(110, 65, 40)
		b.Font = FONT
		b.TextSize = 16
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = "  " .. tostring(it[2]) .. "  " .. tostring(it[1]) .. "   $" .. tostring(it[3])
		b.TextWrapped = true
		b.LayoutOrder = i
		b.ZIndex = 22
		b.Parent = list
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 10)
		c.Parent = b
		b.Activated:Connect(function()
			Action:FireServer("orderDish", i)
			local old = b.BackgroundColor3
			b.BackgroundColor3 = C(212, 175, 55)
			task.delay(0.4, function()
				if b.Parent then
					b.BackgroundColor3 = old
				end
			end)
		end)
		first = first or b
	end
	panel.Visible = true
	if GuiService:IsTenFootInterface() or game:GetService("UserInputService").GamepadEnabled then
		GuiService.SelectedObject = first
	end
end

local function watchCharacter(char)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	hum:GetPropertyChangedSignal("SeatPart"):Connect(function()
		local seat = hum.SeatPart
		if seat and seat:GetAttribute("Dine") then
			open(seat)
		elseif openSeat then
			close()
		end
	end)
end

-- diners: lift the food to the mouth every few seconds (only when you're nearby)
local function dinerLoop()
	local state = {}
	while true do
		task.wait(0.5)
		local cam = workspace.CurrentCamera
		local cp = cam and cam.CFrame.Position
		for _, m in ipairs(CollectionService:GetTagged("Diner")) do
			local hrp = m:FindFirstChild("HumanoidRootPart")
			if hrp and cp and (hrp.Position - cp).Magnitude < 140 then
				local st = state[m]
				if not st then
					local arm = m:FindFirstChild("RightUpperArm")
					local sh = arm and arm:FindFirstChild("RightShoulder")
					local lo = m:FindFirstChild("RightLowerArm")
					local el = lo and lo:FindFirstChild("RightElbow")
					st = { sh = sh, el = el, s0 = sh and sh.C0, e0 = el and el.C0, nextT = os.clock() + math.random() * 4 }
					state[m] = st
				end
				if st.sh and os.clock() > st.nextT then
					st.nextT = os.clock() + 3 + math.random() * 4
					local ti = TweenInfo.new(0.45, Enum.EasingStyle.Quad)
					TweenService:Create(st.sh, ti, { C0 = st.s0 * CFrame.Angles(math.rad(75), 0, math.rad(-15)) }):Play()
					if st.el then
						TweenService:Create(st.el, ti, { C0 = st.e0 * CFrame.Angles(math.rad(85), 0, 0) }):Play()
					end
					task.delay(1.1, function()
						if st.sh.Parent then
							TweenService:Create(st.sh, ti, { C0 = st.s0 }):Play()
						end
						if st.el and st.el.Parent then
							TweenService:Create(st.el, ti, { C0 = st.e0 }):Play()
						end
					end)
				end
			end
		end
		for m in pairs(state) do
			if not m.Parent then
				state[m] = nil
			end
		end
	end
end

function R.init(g, act)
	gui, Action = g, act
	build()
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
	player.CharacterAdded:Connect(function(char)
		close()
		watchCharacter(char)
	end)
	task.spawn(dinerLoop)
end

return R
