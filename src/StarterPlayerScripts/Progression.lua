--!nocheck
-- Progression (ModuleScript)
-- Level / XP bar, level-up popup, daily reward calendar and the street race HUD.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local player = Players.LocalPlayer
local Prog = {}

local FONT = Enum.Font.FredokaOne
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 210, 60)
local DAILY = { 500, 1000, 1500, 2500, 4000, 6000, 10000 }

local gui, overlay, Action, notify, fmt
local state = {}

local function new(class, props, children)
	local o = Instance.new(class)
	local parent
	for k, v in pairs(props or {}) do
		if k == "Parent" then
			parent = v
		else
			o[k] = v
		end
	end
	for _, c in ipairs(children or {}) do
		c.Parent = o
	end
	if parent then
		o.Parent = parent
	end
	return o
end
local function corner(r)
	return new("UICorner", { CornerRadius = UDim.new(0, r or 12) })
end
local function usingPad()
	local t = UIS:GetLastInputType()
	return t == Enum.UserInputType.Gamepad1 or t == Enum.UserInputType.Gamepad2
end
local function scaleFor(frame, w, h)
	local sc = new("UIScale", { Parent = frame })
	local function upd()
		local vp = workspace.CurrentCamera.ViewportSize
		sc.Scale = math.clamp(math.min((vp.X - 20) / w, (vp.Y - 60) / h), 0.45, 1)
	end
	upd()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(upd)
end

------------------------------------------------------------------
-- Level bar (under the money HUD)
------------------------------------------------------------------
local levelBar, levelText, xpFill, xpText

local function buildLevelBar()
	levelBar = new("Frame", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 50), Size = UDim2.fromOffset(360, 32),
		BackgroundColor3 = Color3.fromRGB(20, 20, 30), BackgroundTransparency = 0.2, Parent = gui,
	}, { corner(12) })
	scaleFor(levelBar, 640, 300)
	levelText = new("TextLabel", {
		Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0, 170, 1, 0), BackgroundTransparency = 1,
		Font = FONT, TextSize = 16, TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left, Text = "Lv 1 🌱 Newbie", Parent = levelBar,
	})
	local track = new("Frame", {
		Position = UDim2.new(0, 185, 0.5, -7), Size = UDim2.new(1, -195, 0, 14), BackgroundColor3 = Color3.fromRGB(50, 50, 65), Parent = levelBar,
	}, { corner(7) })
	xpFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(110, 200, 255), Parent = track }, { corner(7) })
	xpText = new("TextLabel", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = FONT, TextSize = 12, TextColor3 = WHITE,
		TextStrokeTransparency = 0.4, Text = "0 / 100 XP", ZIndex = 3, Parent = track,
	})
end

local function floatXP(n, why)
	if not levelBar then
		return
	end
	local t = new("TextLabel", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 1, 4), Size = UDim2.fromOffset(240, 22),
		BackgroundTransparency = 1, Font = FONT, TextSize = 18, TextColor3 = Color3.fromRGB(140, 220, 255),
		TextStrokeTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Right,
		Text = "+" .. n .. " XP" .. (why and ("  " .. why) or ""), Parent = levelBar,
	})
	TweenService:Create(t, TweenInfo.new(1.6), { Position = UDim2.new(1, -10, 1, 34), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.7, function()
		t:Destroy()
	end)
end

local function levelUp(level, title, bonus)
	local f = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.35), Size = UDim2.fromOffset(420, 150),
		BackgroundColor3 = Color3.fromRGB(30, 25, 60), Parent = overlay,
	}, { corner(20), new("UIStroke", { Color = GOLD, Thickness = 4 }) })
	scaleFor(f, 460, 300)
	new("TextLabel", { Size = UDim2.new(1, 0, 0, 56), Position = UDim2.fromOffset(0, 10), BackgroundTransparency = 1, Font = FONT, TextSize = 44, TextColor3 = GOLD, Text = "⬆ LEVEL " .. level .. "!", Parent = f })
	new("TextLabel", { Size = UDim2.new(1, 0, 0, 32), Position = UDim2.fromOffset(0, 66), BackgroundTransparency = 1, Font = FONT, TextSize = 26, TextColor3 = WHITE, Text = title, Parent = f })
	new("TextLabel", { Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 104), BackgroundTransparency = 1, Font = FONT, TextSize = 20, TextColor3 = Color3.fromRGB(120, 255, 140), Text = "Level bonus: +$" .. fmt(bonus), Parent = f })
	local sc = f:FindFirstChildOfClass("UIScale")
	local base = sc.Scale
	sc.Scale = base * 0.3
	TweenService:Create(sc, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = base }):Play()
	task.delay(3.2, function()
		TweenService:Create(sc, TweenInfo.new(0.25), { Scale = 0.01 }):Play()
		task.wait(0.3)
		f:Destroy()
	end)
end

------------------------------------------------------------------
-- Daily reward calendar
------------------------------------------------------------------
local dailyOpen = false
local dailyShownThisSession = false

local function showDaily()
	if dailyOpen then
		return
	end
	dailyOpen = true
	dailyShownThisSession = true
	local day = state.dailyDay or 1
	local f = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(620, 300),
		BackgroundColor3 = Color3.fromRGB(24, 26, 40), Parent = overlay,
	}, { corner(22), new("UIStroke", { Color = GOLD, Thickness = 3 }) })
	scaleFor(f, 660, 340)
	new("TextLabel", { Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 12), BackgroundTransparency = 1, Font = FONT, TextSize = 32, TextColor3 = GOLD, Text = "🎁 DAILY REWARD", Parent = f })
	new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 54), BackgroundTransparency = 1, Font = FONT, TextSize = 17, TextColor3 = WHITE,
		Text = "Come back every day! Miss a day and your streak starts again. 🔥 Streak: " .. (state.streak or 0), Parent = f,
	})
	local row = new("Frame", { Position = UDim2.fromOffset(20, 92), Size = UDim2.new(1, -40, 0, 110), BackgroundTransparency = 1, Parent = f }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})
	for i = 1, 7 do
		local done = i < day
		local today = i == day
		local cell = new("Frame", {
			Size = UDim2.fromOffset(76, 110),
			BackgroundColor3 = today and Color3.fromRGB(70, 60, 20) or done and Color3.fromRGB(30, 70, 40) or Color3.fromRGB(40, 42, 58),
			Parent = row,
		}, { corner(12), today and new("UIStroke", { Color = GOLD, Thickness = 3 }) or nil })
		new("TextLabel", { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 6), BackgroundTransparency = 1, Font = FONT, TextSize = 16, TextColor3 = WHITE, Text = "Day " .. i, Parent = cell })
		new("TextLabel", { Size = UDim2.new(1, 0, 0, 36), Position = UDim2.fromOffset(0, 32), BackgroundTransparency = 1, Font = FONT, TextSize = 30, Text = done and "✅" or (i == 7 and "👑" or "💵"), Parent = cell })
		new("TextLabel", {
			Size = UDim2.new(1, -4, 0, 34), Position = UDim2.fromOffset(2, 72), BackgroundTransparency = 1, Font = FONT, TextSize = 14, TextWrapped = true,
			TextColor3 = Color3.fromRGB(140, 255, 160), Text = "$" .. fmt(DAILY[i]) .. (i == 7 and "\n+ Crown" or ""), Parent = cell,
		})
	end
	local claim = new("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 220), Size = UDim2.fromOffset(240, 56),
		BackgroundColor3 = Color3.fromRGB(60, 190, 90), Font = FONT, TextSize = 26, TextColor3 = WHITE, Text = "CLAIM DAY " .. day .. "!", Parent = f,
	}, { corner(16) })
	claim.Activated:Connect(function()
		Action:FireServer("claimDaily")
		if GuiService.SelectedObject == claim then
			GuiService.SelectedObject = nil
		end
		f:Destroy()
		dailyOpen = false
	end)
	if usingPad() then
		GuiService.SelectedObject = claim
	end
end

------------------------------------------------------------------
-- Street race HUD
------------------------------------------------------------------
local race = nil

local function clearRace()
	if not race then
		return
	end
	for _, c in ipairs(race.conns) do
		c:Disconnect()
	end
	for _, p in ipairs(race.parts) do
		p:Destroy()
	end
	if race.ui then
		race.ui:Destroy()
	end
	race = nil
end

local function marker(pos, final)
	local col = final and Color3.fromRGB(255, 255, 255) or GOLD
	local ring = new("Part", {
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 30, 30), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
		Material = Enum.Material.Neon, Color = col, Transparency = 0.5,
		-- glowing circle lying on the road
		CFrame = CFrame.new(pos - Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
	})
	-- a glowing column of light you can see from far away
	local beam = new("Part", {
		Size = Vector3.new(3, 120, 3), Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false,
		Material = Enum.Material.Neon, Color = col, Transparency = 0.55, CFrame = CFrame.new(pos + Vector3.new(0, 60, 0)), Parent = workspace,
	})
	ring.Parent = workspace
	return ring, beam
end

local function startRace(info)
	clearRace()
	race = { cps = info.checkpoints, idx = 1, conns = {}, parts = {}, t0 = nil, best = info.best or 0 }
	local ui = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 92), Size = UDim2.fromOffset(300, 92),
		BackgroundColor3 = Color3.fromRGB(20, 20, 30), BackgroundTransparency = 0.15, Parent = gui,
	}, { corner(14) })
	scaleFor(ui, 640, 400)
	race.ui = ui
	local timeL = new("TextLabel", { Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, Font = FONT, TextSize = 38, TextColor3 = WHITE, Text = "0.00", Parent = ui })
	local cpL = new("TextLabel", {
		Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Font = FONT, TextSize = 16, TextColor3 = GOLD,
		Text = "Checkpoint 1/" .. #race.cps .. (race.best > 0 and string.format("   ·   Best %.2fs", race.best) or ""), Parent = ui,
	})
	local quit = new("TextButton", {
		Position = UDim2.new(0.5, -50, 0, 66), Size = UDim2.fromOffset(100, 22), BackgroundColor3 = Color3.fromRGB(170, 50, 60),
		Font = FONT, TextSize = 14, TextColor3 = WHITE, Text = "Quit race", Parent = ui,
	}, { corner(8) })
	quit.Activated:Connect(function()
		Action:FireServer("raceQuit")
	end)
	local big = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromOffset(400, 160),
		BackgroundTransparency = 1, Font = FONT, TextSize = 120, TextColor3 = GOLD, TextStrokeTransparency = 0.2, Text = "", Parent = overlay,
	})
	table.insert(race.parts, big)

	local function showMarker()
		for i = #race.parts, 1, -1 do
			local p = race.parts[i]
			if p:IsA("BasePart") then
				p:Destroy()
				table.remove(race.parts, i)
			end
		end
		local pos = race.cps[race.idx]
		if pos then
			local a, b = marker(pos, race.idx == #race.cps)
			table.insert(race.parts, a)
			table.insert(race.parts, b)
		end
	end
	showMarker()

	local myRace = race
	task.spawn(function()
		for n = info.countdown or 3, 1, -1 do
			if race ~= myRace then
				return
			end
			big.Text = tostring(n)
			task.wait(1)
		end
		if race ~= myRace then
			return
		end
		big.Text = "GO!"
		big.TextColor3 = Color3.fromRGB(120, 255, 140)
		race.t0 = os.clock()
		task.wait(0.8)
		if big.Parent then
			big.Text = ""
		end
	end)

	table.insert(race.conns, RunService.Heartbeat:Connect(function()
		if not race then
			return
		end
		if race.t0 then
			timeL.Text = string.format("%.2f", os.clock() - race.t0)
		end
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local pos = race.cps[race.idx]
		if not (hrp and pos and race.t0) then
			return
		end
		local d = hrp.Position - pos
		if Vector3.new(d.X, 0, d.Z).Magnitude < 22 and math.abs(d.Y) < 30 then
			Action:FireServer("raceCP", race.idx)
			race.idx += 1
			if race.idx <= #race.cps then
				cpL.Text = "Checkpoint " .. race.idx .. "/" .. #race.cps .. (race.best > 0 and string.format("   ·   Best %.2fs", race.best) or "")
				showMarker()
			else
				cpL.Text = "FINISH! 🏁"
				showMarker()
			end
		end
	end))
end

local function endRace(info)
	clearRace()
	if not info or info.quit then
		return
	end
	local f = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromOffset(420, 190),
		BackgroundColor3 = Color3.fromRGB(24, 26, 40), Parent = overlay,
	}, { corner(20), new("UIStroke", { Color = info.newBest and GOLD or Color3.fromRGB(90, 90, 110), Thickness = 4 }) })
	scaleFor(f, 460, 300)
	new("TextLabel", { Size = UDim2.new(1, 0, 0, 50), Position = UDim2.fromOffset(0, 10), BackgroundTransparency = 1, Font = FONT, TextSize = 38, TextColor3 = GOLD, Text = info.newBest and "🏆 NEW RECORD!" or "🏁 FINISHED!", Parent = f })
	new("TextLabel", { Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 62), BackgroundTransparency = 1, Font = FONT, TextSize = 34, TextColor3 = WHITE, Text = string.format("%.2f seconds", info.time), Parent = f })
	new("TextLabel", { Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 106), BackgroundTransparency = 1, Font = FONT, TextSize = 18, TextColor3 = Color3.fromRGB(190, 190, 210), Text = string.format("Your best: %.2fs", info.best), Parent = f })
	new("TextLabel", { Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 140), BackgroundTransparency = 1, Font = FONT, TextSize = 24, TextColor3 = Color3.fromRGB(120, 255, 140), Text = "+$" .. fmt(info.cash), Parent = f })
	task.delay(4.5, function()
		f:Destroy()
	end)
end

------------------------------------------------------------------
-- Lift ride (Burj Sky Tower)
------------------------------------------------------------------
local function liftRide(info)
	local up = info and info.up
	-- defaults are the Burj Sky Tower (floors 1..148); other towers send from / to / unit / text
	local from = info and info.from or (up and 1 or 148)
	local to = info and info.to or (up and 148 or 0)
	local unit = info and info.unit or ""
	local f = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = overlay })
	local left = new("Frame", { Size = UDim2.fromScale(0.5, 1), Position = UDim2.fromScale(-0.5, 0), BackgroundColor3 = Color3.fromRGB(190, 160, 70), BorderSizePixel = 0, Parent = f })
	local right = new("Frame", { Size = UDim2.fromScale(0.5, 1), Position = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.fromRGB(175, 145, 60), BorderSizePixel = 0, Parent = f })
	local panel = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(300, 170),
		BackgroundColor3 = Color3.fromRGB(15, 15, 18), BackgroundTransparency = 1, Parent = f, ZIndex = 5,
	}, { corner(16) })
	local floorL = new("TextLabel", { Size = UDim2.new(1, 0, 0, 90), BackgroundTransparency = 1, Font = FONT, TextSize = 80, TextColor3 = Color3.fromRGB(255, 90, 60), TextTransparency = 1, Text = tostring(from) .. unit, ZIndex = 6, Parent = panel })
	local infoL = new("TextLabel", {
		Position = UDim2.fromOffset(0, 96), Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1, Font = FONT, TextSize = 20, TextColor3 = WHITE, TextTransparency = 1, TextWrapped = true,
		Text = info and info.text or up and "🛗 ▲ Going up to the SKY DECK\none of the fastest lifts in the world!" or "🛗 ▼ Going down to the lobby", ZIndex = 6, Parent = panel,
	})
	local ti = TweenInfo.new(0.6, Enum.EasingStyle.Quad)
	TweenService:Create(left, ti, { Position = UDim2.fromScale(0, 0) }):Play()
	TweenService:Create(right, ti, { Position = UDim2.fromScale(0.5, 0) }):Play()
	task.wait(0.6)
	TweenService:Create(panel, TweenInfo.new(0.3), { BackgroundTransparency = 0.1 }):Play()
	TweenService:Create(floorL, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()
	TweenService:Create(infoL, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()
	local t0 = os.clock()
	while os.clock() - t0 < 3.6 do
		local k = math.clamp((os.clock() - t0) / 3.6, 0, 1)
		k = k * k * (3 - 2 * k)
		floorL.Text = tostring(math.floor(from + (to - from) * k)) .. unit
		task.wait()
	end
	floorL.Text = (to == 0 and unit == "") and "G" or (tostring(to) .. unit)
	task.wait(0.6)
	TweenService:Create(panel, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(floorL, TweenInfo.new(0.2), { TextTransparency = 1 }):Play()
	TweenService:Create(infoL, TweenInfo.new(0.2), { TextTransparency = 1 }):Play()
	TweenService:Create(left, ti, { Position = UDim2.fromScale(-0.5, 0) }):Play()
	TweenService:Create(right, ti, { Position = UDim2.fromScale(1, 0) }):Play()
	task.wait(0.7)
	f:Destroy()
end

------------------------------------------------------------------
-- API used by ClientMain
------------------------------------------------------------------
function Prog.init(deps)
	gui, overlay, Action, notify, fmt = deps.gui, deps.overlay, deps.Action, deps.notify, deps.fmt
	buildLevelBar()
end

function Prog.onState(s)
	state = s
	if levelText and s.level then
		levelText.Text = "Lv " .. s.level .. " " .. (s.title or "")
		local need = math.max(1, s.xpNeed or 100)
		xpText.Text = fmt(s.xpInto or 0) .. " / " .. fmt(need) .. " XP"
		TweenService:Create(xpFill, TweenInfo.new(0.4), { Size = UDim2.fromScale(math.clamp((s.xpInto or 0) / need, 0, 1), 1) }):Play()
	end
	if s.dailyReady and not dailyShownThisSession then
		task.delay(2, function()
			if state.dailyReady then
				showDaily()
			end
		end)
		dailyShownThisSession = true
	end
end

-- returns true if the message was for us
function Prog.onEvent(kind, a, b, c)
	if kind == "xp" then
		floatXP(a, b)
	elseif kind == "levelUp" then
		levelUp(a, b, c)
	elseif kind == "raceStart" then
		startRace(a)
	elseif kind == "raceEnd" then
		endRace(a)
	elseif kind == "lift" then
		task.spawn(liftRide, a)
	else
		return false
	end
	return true
end

function Prog.openDaily()
	if state.dailyReady then
		showDaily()
	end
end

return Prog
