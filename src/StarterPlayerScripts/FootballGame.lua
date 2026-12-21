--!nocheck
-- FootballGame (ModuleScript)
-- "FOOTBALL 27" – a 2D top-down football match played on your GameStation 5.

local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Football = {}

local W, H = 640, 400 -- pitch size in pixels
local GOAL = 120 -- goal mouth height
local PR, BR = 14, 8 -- player radius, ball radius
local MATCH_TIME = 60
local FONT = Enum.Font.FredokaOne

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function circle(parent, r, color, text)
	local f = new("TextLabel", {
		Size = UDim2.fromOffset(r * 2, r * 2), BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = 5,
		Text = text or "", Font = FONT, TextSize = 12, TextColor3 = Color3.new(1, 1, 1),
	}, parent)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, f)
	new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1.5, Transparency = 0.4 }, f)
	return f
end

function Football.play(parentGui, onDone)
	local done = false
	local conns = {}

	local root = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, Active = true, ZIndex = 1 }, parentGui)
	local box = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W + 40, H + 150), BackgroundColor3 = Color3.fromRGB(18, 20, 40) }, root)
	new("UICorner", { CornerRadius = UDim.new(0, 20) }, box)
	new("UIStroke", { Color = Color3.fromRGB(80, 120, 255), Thickness = 3 }, box)
	local scale = new("UIScale", {}, box)
	local function upd()
		local vp = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(math.min((vp.X - 20) / (W + 40), (vp.Y - 60) / (H + 150)), 0.35, 1.2)
	end
	upd()
	table.insert(conns, workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(upd))

	new("TextLabel", { Position = UDim2.fromOffset(20, 8), Size = UDim2.fromOffset(300, 30), BackgroundTransparency = 1, Text = "⚽ FOOTBALL 27", Font = FONT, TextSize = 26, TextColor3 = Color3.fromRGB(120, 200, 255), TextXAlignment = Enum.TextXAlignment.Left }, box)
	local scoreL = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 40), Size = UDim2.fromOffset(300, 40), BackgroundTransparency = 1, Text = "YOU 0 - 0 CPU", Font = FONT, TextSize = 32, TextColor3 = Color3.new(1, 1, 1) }, box)
	local timeL = new("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -20, 0, 8), Size = UDim2.fromOffset(120, 30), BackgroundTransparency = 1, Text = "⏱ 60", Font = FONT, TextSize = 26, TextColor3 = Color3.fromRGB(255, 220, 100), TextXAlignment = Enum.TextXAlignment.Right }, box)

	local pitch = new("Frame", { Position = UDim2.fromOffset(20, 88), Size = UDim2.fromOffset(W, H), BackgroundColor3 = Color3.fromRGB(50, 150, 60), BorderSizePixel = 0, Active = true }, box)
	for i = 0, 7 do
		if i % 2 == 0 then
			new("Frame", { Position = UDim2.fromOffset(i * W / 8, 0), Size = UDim2.fromOffset(W / 8, H), BackgroundColor3 = Color3.fromRGB(60, 165, 70), BorderSizePixel = 0 }, pitch)
		end
	end
	local white = Color3.new(1, 1, 1)
	new("Frame", { Position = UDim2.fromOffset(W / 2 - 1, 0), Size = UDim2.fromOffset(2, H), BackgroundColor3 = white, BorderSizePixel = 0, ZIndex = 2 }, pitch)
	local cc = new("Frame", { Position = UDim2.fromOffset(W / 2 - 50, H / 2 - 50), Size = UDim2.fromOffset(100, 100), BackgroundTransparency = 1, ZIndex = 2 }, pitch)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, cc)
	new("UIStroke", { Color = white, Thickness = 2 }, cc)
	for _, x in ipairs({ 0, W - 80 }) do
		local pa = new("Frame", { Position = UDim2.fromOffset(x, H / 2 - 100), Size = UDim2.fromOffset(80, 200), BackgroundTransparency = 1, ZIndex = 2 }, pitch)
		new("UIStroke", { Color = white, Thickness = 2 }, pa)
	end
	local outline = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, pitch)
	new("UIStroke", { Color = white, Thickness = 3 }, outline)
	new("Frame", { Position = UDim2.fromOffset(-12, H / 2 - GOAL / 2), Size = UDim2.fromOffset(12, GOAL), BackgroundColor3 = Color3.fromRGB(230, 230, 230), BorderSizePixel = 0, ZIndex = 3 }, pitch)
	new("Frame", { Position = UDim2.fromOffset(W, H / 2 - GOAL / 2), Size = UDim2.fromOffset(12, GOAL), BackgroundColor3 = Color3.fromRGB(230, 230, 230), BorderSizePixel = 0, ZIndex = 3 }, pitch)

	local meF = circle(pitch, PR, Color3.fromRGB(40, 90, 255), "YOU")
	local mkF = circle(pitch, PR, Color3.fromRGB(20, 50, 160), "GK")
	local aiF = circle(pitch, PR, Color3.fromRGB(230, 50, 50), "CPU")
	local akF = circle(pitch, PR, Color3.fromRGB(150, 20, 20), "GK")
	local ballF = circle(pitch, BR, Color3.new(1, 1, 1))
	ballF.ZIndex = 6
	local bigText = new("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(500, 90), BackgroundTransparency = 1, Text = "", Font = FONT, TextSize = 64, TextColor3 = Color3.fromRGB(255, 230, 80), TextStrokeTransparency = 0, ZIndex = 10 }, pitch)

	new("TextLabel", { Position = UDim2.fromOffset(20, H + 96), Size = UDim2.fromOffset(W - 260, 40), BackgroundTransparency = 1, TextWrapped = true, Text = "WASD / arrows = run • SPACE = shoot\nMobile: tap the pitch to run, press SHOOT", Font = Enum.Font.Gotham, TextSize = 14, TextColor3 = Color3.fromRGB(200, 200, 220), TextXAlignment = Enum.TextXAlignment.Left }, box)
	local shootBtn = new("TextButton", { Position = UDim2.fromOffset(W - 230, H + 94), Size = UDim2.fromOffset(130, 46), BackgroundColor3 = Color3.fromRGB(40, 90, 255), Text = "⚽ SHOOT", Font = FONT, TextSize = 20, TextColor3 = white }, box)
	new("UICorner", { CornerRadius = UDim.new(0, 12) }, shootBtn)
	local quitBtn = new("TextButton", { Position = UDim2.fromOffset(W - 90, H + 94), Size = UDim2.fromOffset(110, 46), BackgroundColor3 = Color3.fromRGB(120, 40, 50), Text = "Quit", Font = FONT, TextSize = 20, TextColor3 = white }, box)
	new("UICorner", { CornerRadius = UDim.new(0, 12) }, quitBtn)

	-- game state
	local me, ai, mk, ak
	local ballP, ballV
	local myScore, aiScore, timeLeft = 0, 0, MATCH_TIME
	local shootT, target, pauseT, aiKickCd = 0, nil, 0, 0

	local function kickoff()
		me = Vector2.new(W * 0.35, H / 2)
		ai = Vector2.new(W * 0.65, H / 2)
		mk = Vector2.new(PR + 4, H / 2)
		ak = Vector2.new(W - PR - 4, H / 2)
		ballP = Vector2.new(W / 2, H / 2)
		ballV = Vector2.zero
		target = nil
	end
	kickoff()

	local function clampField(p)
		return Vector2.new(math.clamp(p.X, PR, W - PR), math.clamp(p.Y, PR, H - PR))
	end
	local function place(f, p, r)
		f.Position = UDim2.fromOffset(p.X - r, p.Y - r)
	end
	local function draw()
		place(meF, me, PR)
		place(aiF, ai, PR)
		place(mkF, mk, PR)
		place(akF, ak, PR)
		place(ballF, ballP, BR)
		scoreL.Text = "YOU " .. myScore .. " - " .. aiScore .. " CPU"
		timeL.Text = "⏱ " .. math.max(0, math.ceil(timeLeft))
	end

	local function cleanup()
		done = true
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
	end

	local function goal(mine)
		if mine then
			myScore += 1
			bigText.Text = "GOOOAL! ⚽"
		else
			aiScore += 1
			bigText.Text = "CPU scores 😬"
		end
		pauseT = 1.5
		kickoff()
	end

	local function finish()
		cleanup()
		draw()
		local result = myScore > aiScore and "YOU WIN! 🏆" or (myScore == aiScore and "DRAW 🤝" or "YOU LOSE 😢")
		bigText.Text = "FULL TIME — " .. result
		bigText.TextSize = 40
		task.wait(2.5)
		root:Destroy()
		onDone(myScore, aiScore)
	end

	-- input
	table.insert(conns, UIS.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA or input.KeyCode == Enum.KeyCode.ButtonR2 then
			shootT = 0.3
		end
	end))
	table.insert(conns, pitch.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local rel = (Vector2.new(input.Position.X, input.Position.Y) - pitch.AbsolutePosition) / scale.Scale
			target = clampField(rel)
		end
	end))
	table.insert(conns, shootBtn.Activated:Connect(function()
		shootT = 0.3
	end))
	table.insert(conns, quitBtn.Activated:Connect(function()
		cleanup()
		root:Destroy()
		onDone(nil)
	end))

	local function key(...)
		for _, k in ipairs({ ... }) do
			if UIS:IsKeyDown(k) then
				return true
			end
		end
		return false
	end

	local function kick(dirTo, power)
		local d = dirTo - ballP
		if d.Magnitude < 0.01 then
			d = Vector2.new(1, 0)
		end
		ballV = d.Unit * power
	end

	-- push the ball away from a player; returns true if touching
	local function touch(p, reach)
		local d = ballP - p
		local dist = d.Magnitude
		if dist < (reach or (PR + BR)) then
			local n = dist > 0.01 and d / dist or Vector2.new(1, 0)
			if dist < PR + BR then
				ballP = p + n * (PR + BR + 0.5)
			end
			return true, n
		end
		return false
	end

	table.insert(conns, RunService.RenderStepped:Connect(function(dt)
		if done then
			return
		end
		dt = math.min(dt, 1 / 20)
		timeLeft -= dt
		if timeLeft <= 0 then
			task.spawn(finish)
			return
		end
		if pauseT > 0 then
			pauseT -= dt
			if pauseT <= 0 then
				bigText.Text = ""
			end
			draw()
			return
		end
		shootT -= dt
		aiKickCd -= dt

		-- you
		local dir = Vector2.zero
		if key(Enum.KeyCode.W, Enum.KeyCode.Up) then dir += Vector2.new(0, -1) end
		if key(Enum.KeyCode.S, Enum.KeyCode.Down) then dir += Vector2.new(0, 1) end
		if key(Enum.KeyCode.A, Enum.KeyCode.Left) then dir += Vector2.new(-1, 0) end
		if key(Enum.KeyCode.D, Enum.KeyCode.Right) then dir += Vector2.new(1, 0) end
		-- controller left stick / d-pad
		local okPad, padState = pcall(function()
			return UIS:GetGamepadState(Enum.UserInputType.Gamepad1)
		end)
		if okPad and padState then
			for _, io in ipairs(padState) do
				if io.KeyCode == Enum.KeyCode.Thumbstick1 and io.Position.Magnitude > 0.25 then
					dir += Vector2.new(io.Position.X, -io.Position.Y)
				elseif io.UserInputState == Enum.UserInputState.Begin then
					if io.KeyCode == Enum.KeyCode.DPadUp then dir += Vector2.new(0, -1) end
					if io.KeyCode == Enum.KeyCode.DPadDown then dir += Vector2.new(0, 1) end
					if io.KeyCode == Enum.KeyCode.DPadLeft then dir += Vector2.new(-1, 0) end
					if io.KeyCode == Enum.KeyCode.DPadRight then dir += Vector2.new(1, 0) end
				end
			end
		end
		if dir.Magnitude > 0 then
			dir = dir.Unit
			target = nil
		elseif target then
			local d = target - me
			if d.Magnitude > 4 then
				dir = d.Unit
			else
				target = nil
			end
		end
		me = clampField(me + dir * 210 * dt)

		-- CPU striker: get behind the ball and push it towards your goal
		local myGoal = Vector2.new(0, H / 2)
		local away = ballP - myGoal
		local behind = ballP + (away.Magnitude > 0 and away.Unit or Vector2.new(1, 0)) * (PR + BR - 2)
		local toB = behind - ai
		if toB.Magnitude > 1 then
			ai = clampField(ai + toB.Unit * math.min(toB.Magnitude, 165 * dt))
		end

		-- goalkeepers follow the ball along their line
		local function keeper(k, x)
			local ty = math.clamp(ballP.Y, H / 2 - GOAL / 2 - 4, H / 2 + GOAL / 2 + 4)
			local ny = k.Y + math.clamp(ty - k.Y, -115 * dt, 115 * dt)
			return Vector2.new(x, ny)
		end
		mk = keeper(mk, PR + 4)
		ak = keeper(ak, W - PR - 4)

		-- ball movement
		ballP += ballV * dt
		ballV *= math.max(0, 1 - 1.1 * dt)
		local inMouth = math.abs(ballP.Y - H / 2) < GOAL / 2 - BR
		if ballP.Y < BR then
			ballP = Vector2.new(ballP.X, BR)
			ballV = Vector2.new(ballV.X, math.abs(ballV.Y) * 0.8)
		elseif ballP.Y > H - BR then
			ballP = Vector2.new(ballP.X, H - BR)
			ballV = Vector2.new(ballV.X, -math.abs(ballV.Y) * 0.8)
		end
		if ballP.X < BR and not inMouth then
			ballP = Vector2.new(BR, ballP.Y)
			ballV = Vector2.new(math.abs(ballV.X) * 0.8, ballV.Y)
		elseif ballP.X > W - BR and not inMouth then
			ballP = Vector2.new(W - BR, ballP.Y)
			ballV = Vector2.new(-math.abs(ballV.X) * 0.8, ballV.Y)
		end
		if ballP.X < -BR then
			goal(false)
			draw()
			return
		elseif ballP.X > W + BR then
			goal(true)
			draw()
			return
		end

		-- collisions
		local hit, n = touch(me, shootT > 0 and (PR + BR + 14) or nil)
		if hit then
			if shootT > 0 then
				local aimY = H / 2 + (math.random() - 0.5) * GOAL * 0.9
				if dir.Y ~= 0 then
					aimY = H / 2 + dir.Y * GOAL * 0.35
				end
				kick(Vector2.new(W + 20, aimY), 560)
				shootT = 0
			else
				ballV = n * math.max(ballV.Magnitude * 0.5, 230)
			end
		end
		hit, n = touch(ai)
		if hit then
			if aiKickCd <= 0 and ballP.X < W * 0.55 then
				kick(Vector2.new(-20, H / 2 + (math.random() - 0.5) * GOAL * 0.9), 430 + math.random() * 80)
				aiKickCd = 0.5
			else
				ballV = n * math.max(ballV.Magnitude * 0.5, 190)
			end
		end
		hit, n = touch(mk)
		if hit then
			kick(Vector2.new(W * 0.7, H / 2 + (math.random() - 0.5) * H * 0.8), 420)
		end
		hit, n = touch(ak)
		if hit then
			kick(Vector2.new(W * 0.3, H / 2 + (math.random() - 0.5) * H * 0.8), 420)
		end
		draw()
	end))

	draw()
	bigText.Text = "KICK OFF!"
	pauseT = 1.2
end

return Football
