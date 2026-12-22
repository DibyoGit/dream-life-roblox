-- LondonFX (ModuleScript): things that happen only on YOUR screen in London
-- * London weather: grey skies that change by themselves — drizzle, proper rain, or a sunny spell
-- * Big Ben's hands show the real time in London
-- * the street juggler in Covent Garden
-- * the Thames Wheel turns slowly, and you can ride one of its glass pods all the way round
-- * a live cricket match at the Thames Cricket Ground with a scoreboard
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB
local FONT = Enum.Font.GothamBold

local LFX = {}
local gui, Action = nil, nil

local RAIN_SND = "rbxassetid://78612209314364"
local CHEER = "rbxassetid://1844574679"
local RUN = "rbxassetid://507767714"
local IDLE = "rbxassetid://507766388"

local function inLondon()
	return player:GetAttribute("Zone") == "london"
end

local function toast(text, secs)
	if not gui then
		return
	end
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Size = UDim2.fromOffset(520, 46)
	l.Position = UDim2.new(0.5, 0, 0, 120)
	l.BackgroundColor3 = C(20, 26, 40)
	l.BackgroundTransparency = 0.2
	l.TextColor3 = Color3.new(1, 1, 1)
	l.Font = FONT
	l.TextSize = 18
	l.TextWrapped = true
	l.Text = text
	l.ZIndex = 12
	l.Parent = gui
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 12)
	cr.Parent = l
	task.delay(secs or 5, function()
		TweenService:Create(l, TweenInfo.new(0.6), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		task.wait(0.7)
		l:Destroy()
	end)
end

------------------------------------------------------------------
-- WEATHER
------------------------------------------------------------------
local WEATHER = {
	overcast = { bright = 3, cover = 0.9, cdens = 0.7, adens = 0.42, haze = 2.3, rain = 0, vol = 0 },
	drizzle = { bright = 2.2, cover = 0.96, cdens = 0.8, adens = 0.48, haze = 2.6, rain = 450, vol = 0.35, msg = "🌦️ A bit of drizzle — very London!" },
	rain = { bright = 1.6, cover = 1, cdens = 0.95, adens = 0.56, haze = 3, rain = 1800, vol = 0.85, msg = "🌧️ It's raining properly now! Find a roof (or an umbrella) ☔" },
	sunny = { bright = 3.3, cover = 0.55, cdens = 0.5, adens = 0.33, haze = 1.6, rain = 0, vol = 0, msg = "🌤️ Sunny spell! The clouds are breaking up" },
}
local weather = "overcast"
local rainPart, rainPE, rainSound
local covered = false
local upParams = RaycastParams.new()
upParams.FilterType = Enum.RaycastFilterType.Exclude

local function ensureRain()
	if rainPart then
		return
	end
	rainPart = Instance.new("Part")
	rainPart.Name = "LondonRain"
	rainPart.Size = V(140, 1, 140)
	rainPart.Transparency = 1
	rainPart.Anchored, rainPart.CanCollide, rainPart.CanQuery, rainPart.CanTouch = true, false, false, false
	rainPart.Parent = workspace
	rainPE = Instance.new("ParticleEmitter")
	rainPE.Color = ColorSequence.new(C(200, 212, 225))
	rainPE.Size = NumberSequence.new(0.12)
	rainPE.Squash = NumberSequence.new(-3.2)
	rainPE.Transparency = NumberSequence.new(0.35)
	rainPE.Lifetime = NumberRange.new(0.55, 0.7)
	rainPE.Rate = 0
	rainPE.Speed = NumberRange.new(80, 95)
	rainPE.EmissionDirection = Enum.NormalId.Bottom
	rainPE.Orientation = Enum.ParticleOrientation.VelocityParallel
	rainPE.Shape = Enum.ParticleEmitterShape.Box
	rainPE.Acceleration = V(4, 0, 2)
	rainPE.Parent = rainPart
	rainSound = Instance.new("Sound")
	rainSound.SoundId = RAIN_SND
	rainSound.Looped = true
	rainSound.Volume = 0
	rainSound.Parent = SoundService
	rainSound:Play()
end

local lastApply = 0
local function applyWeather(instant)
	lastApply = os.clock()
	local w = WEATHER[weather]
	local here = inLondon()
	ensureRain()
	local ti = TweenInfo.new(instant and 0.01 or 6)
	if here then
		local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
		local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
		TweenService:Create(Lighting, ti, { Brightness = w.bright }):Play()
		if atmo then
			TweenService:Create(atmo, ti, { Density = w.adens, Haze = w.haze }):Play()
		end
		if clouds then
			TweenService:Create(clouds, ti, { Cover = w.cover, Density = w.cdens }):Play()
		end
	end
	local rate = (here and not covered) and w.rain or 0
	TweenService:Create(rainPE, TweenInfo.new(instant and 0.01 or 4), { Rate = rate }):Play()
	TweenService:Create(rainSound, TweenInfo.new(instant and 0.01 or 4), { Volume = here and (covered and w.vol * 0.35 or w.vol) or 0 }):Play()
end

local function weatherLoop()
	local nextChange = os.clock() + math.random(50, 90)
	local wasHere = false
	local lastCheck = 0
	while true do
		task.wait(0.5)
		local here = inLondon()
		if here ~= wasHere then
			wasHere = here
			if here then
				task.wait(1.7) -- let the city's own sky settle first
				applyWeather(true)
			else
				applyWeather(true)
			end
		end
		if here then
			-- under a roof? (no rain falling on you inside the market, a museum, a bridge...)
			local cam = workspace.CurrentCamera
			if cam and os.clock() - lastCheck > 0.8 then
				lastCheck = os.clock()
				local char = player.Character
				upParams.FilterDescendantsInstances = { char, rainPart }
				local hit = workspace:Raycast(cam.CFrame.Position, V(0, 80, 0), upParams)
				local now = hit ~= nil
				if now ~= covered then
					covered = now
					applyWeather(false)
				end
				-- the city's sky code may have reset the light (day/night button): put the weather back
				local w = WEATHER[weather]
				if os.clock() - lastApply > 9 and math.abs(Lighting.Brightness - w.bright) > 0.4 then
					local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
					if atmo and math.abs(atmo.Density - w.adens) > 0.05 then
						applyWeather(false)
					end
				end
			end
			if os.clock() > nextChange then
				local r = math.random()
				local pickW = (r < 0.4 and "overcast") or (r < 0.7 and "drizzle") or (r < 0.85 and "rain") or "sunny"
				nextChange = os.clock() + math.random(60, 140)
				if pickW ~= weather then
					weather = pickW
					applyWeather(false)
					if WEATHER[weather].msg then
						toast(WEATHER[weather].msg, 5)
					else
						toast("☁️ Grey and cloudy again — classic London weather", 4)
					end
				end
			end
		end
	end
end

------------------------------------------------------------------
-- BIG BEN: London time (GMT in winter, BST in summer)
------------------------------------------------------------------
local function londonTime()
	local t = os.time()
	local u = os.date("!*t", t)
	local function lastSunday(month)
		for d = 31, 22, -1 do
			local ok, ts = pcall(os.time, { year = u.year, month = month, day = d, hour = 12 })
			if ok and ts then
				local dd = os.date("!*t", ts)
				if dd.month == month and dd.wday == 1 then
					return d
				end
			end
		end
		return 25
	end
	local bst = (u.month > 3 and u.month < 10) or (u.month == 3 and u.day >= lastSunday(3)) or (u.month == 10 and u.day < lastSunday(10))
	local l = os.date("!*t", t + (bst and 3600 or 0))
	return l.hour, l.min, l.sec
end

local function updateBigBen()
	local h, m, s = londonTime()
	local minA = (m + s / 60) / 60 * 2 * math.pi
	local hourA = ((h % 12) + m / 60) / 12 * 2 * math.pi
	for _, hand in ipairs(CollectionService:GetTagged("BigBenHand")) do
		local face, len = hand:GetAttribute("Face"), hand:GetAttribute("Len")
		if typeof(face) == "CFrame" and len then
			local a = hand:GetAttribute("Hand") == "h" and hourA or minA
			hand.CFrame = face * CFrame.Angles(0, 0, a) * CFrame.new(0, len / 2 - 0.4, -0.45)
		end
	end
end

------------------------------------------------------------------
-- THAMES WHEEL
------------------------------------------------------------------
local wheel = nil -- { hub, rp, parts = {}, rels = {}, pods = { {phi, parts, rels} } }
local wheelAngle = 0
local wheelRiding = false

local function setupWheel()
	local f = CollectionService:GetTagged("ThamesWheel")[1]
	if not f then
		return nil
	end
	local hub, rp = f:GetAttribute("Hub"), f:GetAttribute("PodR")
	local wm = f:FindFirstChild("Wheel")
	if typeof(hub) ~= "Vector3" or not wm then
		return nil
	end
	local w = { hub = hub, rp = rp, parts = {}, rels = {}, pods = {}, all = {}, cfs = {} }
	local hubCF = CFrame.new(hub)
	for _, p in ipairs(wm:GetDescendants()) do
		if p:IsA("BasePart") then
			table.insert(w.parts, p)
			table.insert(w.rels, hubCF:ToObjectSpace(p.CFrame))
		end
	end
	for _, pod in ipairs(f:GetChildren()) do
		if pod:IsA("Model") and pod:GetAttribute("Angle") then
			local c0 = pod:GetAttribute("Center")
			local entry = { phi = pod:GetAttribute("Angle"), parts = {}, rels = {}, name = pod.Name }
			for _, p in ipairs(pod:GetDescendants()) do
				if p:IsA("BasePart") then
					table.insert(entry.parts, p)
					table.insert(entry.rels, CFrame.new(c0):ToObjectSpace(p.CFrame))
				end
			end
			table.insert(w.pods, entry)
		end
	end
	table.sort(w.pods, function(a, b)
		return a.phi < b.phi
	end)
	for _, p in ipairs(w.parts) do
		table.insert(w.all, p)
	end
	for _, pod in ipairs(w.pods) do
		for _, p in ipairs(pod.parts) do
			table.insert(w.all, p)
		end
	end
	return w
end

local function podCenter(w, pod, angle)
	local a = angle + pod.phi
	return w.hub + V(math.cos(a) * w.rp, math.sin(a) * w.rp, 0)
end

local function placeWheel(w, angle)
	local cfs = w.cfs
	local n = 0
	local rot = CFrame.new(w.hub) * CFrame.Angles(0, 0, angle)
	for i = 1, #w.parts do
		n += 1
		cfs[n] = rot * w.rels[i]
	end
	for _, pod in ipairs(w.pods) do
		local base = CFrame.new(podCenter(w, pod, angle))
		for i = 1, #pod.parts do
			n += 1
			cfs[n] = base * pod.rels[i]
		end
	end
	workspace:BulkMoveTo(w.all, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

function LFX.wheelRide(info)
	if wheelRiding or not wheel then
		if Action then
			Action:FireServer("wheelDone")
		end
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (hrp and hum) then
		Action:FireServer("wheelDone")
		return
	end
	wheelRiding = true
	local w = wheel
	local pod = w.pods[1]
	local stand = (hum.RigType == Enum.HumanoidRigType.R15) and (hum.HipHeight + hrp.Size.Y / 2 + 0.05) or 3
	local start = -math.pi / 2 - pod.phi
	wheelAngle = start
	placeWheel(w, wheelAngle)
	local function podCF(angle)
		return CFrame.new(podCenter(w, pod, angle) + V(0, -2.4, 0))
	end
	char:PivotTo(podCF(wheelAngle) * CFrame.new(0, stand, -2) * CFrame.Angles(0, math.pi, 0))
	-- HUD
	local hud = Instance.new("Frame")
	hud.AnchorPoint = Vector2.new(0.5, 0)
	hud.Position = UDim2.new(0.5, 0, 0, 70)
	hud.Size = UDim2.fromOffset(360, 96)
	hud.BackgroundColor3 = C(14, 20, 34)
	hud.BackgroundTransparency = 0.25
	hud.Parent = gui
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 14)
	cr.Parent = hud
	local top = Instance.new("TextLabel")
	top.Size = UDim2.new(1, -16, 0, 40)
	top.Position = UDim2.fromOffset(8, 4)
	top.BackgroundTransparency = 1
	top.Font = FONT
	top.TextSize = 28
	top.TextColor3 = C(150, 210, 255)
	top.Text = "🎡 0 m"
	top.Parent = hud
	local tip = top:Clone()
	tip.Position = UDim2.fromOffset(8, 46)
	tip.Size = UDim2.new(1, -16, 0, 44)
	tip.TextSize = 15
	tip.TextWrapped = true
	tip.TextColor3 = Color3.new(1, 1, 1)
	tip.Text = "👀 Turn the camera and enjoy the view!"
	tip.Parent = hud
	local TIPS = {
		"🕰️ Look across the river: Big Ben and the Houses of Parliament!",
		"🌉 Downriver (east) you can see Tower Bridge and the Tower of London",
		"🔺 The pointy glass tower is the Shard — the tallest in London",
		"⛪ Spot the big dome of St Paul's Cathedral",
		"👑 Look west for Buckingham Palace and the royal parks",
		"🚤 Watch the river boats go under the bridges",
	}
	local DUR = 60
	local t0 = os.clock()
	local prev = podCF(wheelAngle)
	local groundY = w.hub.Y - w.rp - 7
	local tipIdx = 0
	while true do
		local t = math.min((os.clock() - t0) / DUR, 1)
		local k = t * t * (3 - 2 * t) * 0.15 + t * 0.85
		wheelAngle = start + k * 2 * math.pi
		placeWheel(w, wheelAngle)
		local cf = podCF(wheelAngle)
		if hrp.Parent then
			local rel = prev:ToObjectSpace(hrp.CFrame)
			local x = math.clamp(rel.Position.X, -2.2, 2.2)
			local zz = math.clamp(rel.Position.Z, -4, 4)
			local _, yaw = rel:ToEulerAnglesYXZ()
			hrp.CFrame = cf * CFrame.new(x, stand, zz) * CFrame.Angles(0, yaw, 0)
			hrp.AssemblyLinearVelocity = Vector3.zero
		end
		prev = cf
		local h = math.max(0, cf.Y - groundY)
		top.Text = "🎡 " .. math.floor(h * 135 / (2 * w.rp + 4) + 0.5) .. " m up"
		local ti = math.floor(t * #TIPS) + 1
		if ti ~= tipIdx and ti <= #TIPS then
			tipIdx = ti
			tip.Text = TIPS[ti]
		end
		if t >= 1 then
			break
		end
		RunService.RenderStepped:Wait()
	end
	if hrp.Parent and typeof(info) == "table" and typeof(info.arrive) == "CFrame" then
		hrp.AssemblyLinearVelocity = Vector3.zero
		char:PivotTo(info.arrive)
	end
	Action:FireServer("wheelDone")
	hud:Destroy()
	wheelRiding = false
end

------------------------------------------------------------------
-- CRICKET
------------------------------------------------------------------
local cricket = nil

local function loadTrack(model, id)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		return nil
	end
	local ok, tr = pcall(function()
		local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
		local a = Instance.new("Animation")
		a.AnimationId = id
		local t = animator:LoadAnimation(a)
		t.Looped = true
		return t
	end)
	return ok and tr or nil
end

local FIELD = {
	F1 = V(-0.8, 0, -40), F2 = V(0, 0, 17), F3 = V(-3, 0, 18.5), F4 = V(-14, 0, 12), F5 = V(-38, 0, 6),
	F6 = V(-40, 0, -25), F7 = V(-15, 0, -52), F8 = V(15, 0, -52), F9 = V(40, 0, -18), F10 = V(42, 0, 14), F11 = V(22, 0, 72),
}

local function setupCricket(mf)
	local c = mf:GetAttribute("Center")
	if typeof(c) ~= "Vector3" then
		return nil
	end
	local m = { folder = mf, c = c, p = {}, score = { runs = 0, wk = 0, balls = 0 }, teams = { "THAMES", "RIVERSIDE" }, last = "" }
	for _, model in ipairs(mf:GetChildren()) do
		if model:IsA("Model") then
			local e = { model = model, yoff = model:GetAttribute("YOff") or 3, pos = V(0, 0, 0), look = V(0, 0, -1) }
			e.run = loadTrack(model, RUN)
			e.idle = loadTrack(model, IDLE)
			if e.idle then
				e.idle:Play()
			end
			local bat = model:FindFirstChild("Bat")
			e.batWeld = bat and bat:FindFirstChild("BatWeld")
			e.batC0 = e.batWeld and e.batWeld.C0
			m.p[model.Name] = e
		end
	end
	local ball = Instance.new("Part")
	ball.Name = "CricketBall"
	ball.Shape = Enum.PartType.Ball
	ball.Size = V(0.7, 0.7, 0.7)
	ball.Color = C(170, 20, 25)
	ball.Material = Enum.Material.SmoothPlastic
	ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch = true, false, false, false
	ball.CFrame = CFrame.new(c + V(0, -50, 0))
	ball.Parent = workspace
	m.ball = ball
	m.bails = CollectionService:GetTagged("CricketBail")
	m.bailCF = {}
	for _, b in ipairs(m.bails) do
		m.bailCF[b] = b.CFrame
	end
	return m
end

local function put(m, name, pos, lookAt)
	local e = m.p[name]
	if not e then
		return
	end
	e.pos = pos
	local look = lookAt and (lookAt - pos) or e.look
	look = V(look.X, 0, look.Z)
	if look.Magnitude > 0.01 then
		e.look = look.Unit
	end
	e.model:PivotTo(CFrame.lookAt(m.c + pos + V(0, e.yoff, 0), m.c + pos + e.look + V(0, e.yoff, 0)))
end

local function running(m, name, on, speed)
	local e = m.p[name]
	if not e then
		return
	end
	if on then
		if e.run and not e.run.IsPlaying then
			e.run:Play(0.15)
		end
		if e.run then
			e.run:AdjustSpeed(speed or 1)
		end
	elseif e.run and e.run.IsPlaying then
		e.run:Stop(0.2)
	end
end

-- move several players at once over `dur` seconds (each: {name, toPos, lookAt?})
local function moveAll(m, list, dur, runSpeed)
	local from = {}
	for _, it in ipairs(list) do
		local e = m.p[it[1]]
		if e then
			from[it[1]] = e.pos
			running(m, it[1], true, runSpeed)
		end
	end
	local t0 = os.clock()
	while true do
		local t = math.min((os.clock() - t0) / dur, 1)
		for _, it in ipairs(list) do
			local a = from[it[1]]
			if a then
				local p = a:Lerp(it[2], t)
				put(m, it[1], p, it[3] or (p + (it[2] - a)))
			end
		end
		if t >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
	for _, it in ipairs(list) do
		running(m, it[1], false)
		if it[4] then
			put(m, it[1], it[2], it[4])
		end
	end
end

local function flyBall(m, a, b, dur, arc)
	local t0 = os.clock()
	while true do
		local t = math.min((os.clock() - t0) / dur, 1)
		local p = a:Lerp(b, t) + V(0, (arc or 0) * 4 * t * (1 - t), 0)
		m.ball.CFrame = CFrame.new(m.c + p)
		if t >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
end

local function swing(m, name)
	local e = m.p[name]
	if not (e and e.batWeld and e.batC0) then
		return
	end
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 0.45 do
			local t = (os.clock() - t0) / 0.45
			local a = -2.2 * math.sin(t * math.pi)
			e.batWeld.C0 = CFrame.Angles(a, 0, 0) * e.batC0
			RunService.Heartbeat:Wait()
		end
		e.batWeld.C0 = e.batC0
	end)
end

local function cheer(m, vol)
	local cam = workspace.CurrentCamera
	if cam and (cam.CFrame.Position - m.c).Magnitude < 260 then
		local s = Instance.new("Sound")
		s.SoundId = CHEER
		s.Volume = vol or 0.5
		s.Parent = SoundService
		s:Play()
		task.delay(8, function()
			s:Destroy()
		end)
	end
end

local hudFrame, hudText, hudSub
local function scoreText(m)
	local s = m.score
	return string.format("%s %d/%d  ·  %d.%d overs", m.teams[1], s.runs, s.wk, math.floor(s.balls / 6), s.balls % 6)
end
local function updateBoard(m)
	for _, b in ipairs(CollectionService:GetTagged("CricketBoard")) do
		local l = b:FindFirstChild("Score", true)
		if l and l:IsA("TextLabel") then
			l.Text = m.teams[1] .. " vs " .. m.teams[2] .. "\n" .. m.score.runs .. "/" .. m.score.wk .. "  ·  " .. math.floor(m.score.balls / 6) .. "." .. (m.score.balls % 6) .. " overs" .. (m.last ~= "" and ("\nlast ball: " .. m.last) or "")
		end
	end
	if hudText then
		hudText.Text = "🏏 " .. scoreText(m)
		hudSub.Text = m.last ~= "" and ("Last ball: " .. m.last) or ("Batting: " .. m.teams[1] .. " · Bowling: " .. m.teams[2])
	end
end

local striker, other = "B1", "B2"
local function resetField(m)
	for name, pos in pairs(FIELD) do
		put(m, name, pos, V(0, 0, 0))
	end
	put(m, striker, V(0.6, 0, 10.4), V(0.6, 0, 0))
	put(m, other, V(-1.6, 0, -11.6), V(-1.6, 0, 0))
	put(m, "U1", V(0, 0, -15), V(0, 0, 0))
	put(m, "U2", V(32, 0, 11), V(0, 0, 11))
	put(m, "F1", V(-0.8, 0, -40), V(0, 0, 0))
	m.ball.CFrame = CFrame.new(m.c + V(-0.8, 6, -40))
	for b, cf in pairs(m.bailCF) do
		b.CFrame = cf
	end
end

local function nearestFielder(m, spot)
	local best, bd = nil, math.huge
	for name in pairs(FIELD) do
		if name ~= "F1" and name ~= "F2" then
			local e = m.p[name]
			if e then
				local d = (e.pos - spot).Magnitude
				if d < bd then
					best, bd = name, d
				end
			end
		end
	end
	return best, bd
end

local function playBall(m)
	resetField(m)
	task.wait(1.2)
	-- run-up
	moveAll(m, { { "F1", V(-0.8, 0, -12.5), V(0, 0, 10) } }, 2.1, 1.3)
	-- delivery: release, bounce, to the bat
	local r = math.random()
	local outcome = (r < 0.3 and "dot") or (r < 0.5 and "one") or (r < 0.6 and "two") or (r < 0.76 and "four") or (r < 0.84 and "six") or (r < 0.92 and "out") or "dot"
	local rel, bounce, bat = V(-0.8, 7.2, -12), V(0, 0.4, 4), V(0.4, 2, 9.6)
	flyBall(m, rel, bounce, 0.32, 0)
	if outcome ~= "dot" and outcome ~= "out" then
		swing(m, striker)
	elseif outcome == "out" and math.random() < 0.5 then
		outcome = "caught"
		swing(m, striker)
	end
	if outcome == "out" then
		-- BOWLED! the ball hits the stumps and the bails fly
		flyBall(m, bounce, V(0, 1.6, 11), 0.22, 0)
		for b, cf in pairs(m.bailCF) do
			if b:GetAttribute("End") == 1 then
				task.spawn(function()
					local t0 = os.clock()
					local dir = V(math.random() - 0.5, 0, 1).Unit
					while os.clock() - t0 < 0.8 do
						local t = os.clock() - t0
						b.CFrame = cf + dir * t * 6 + V(0, 5 * t - 8 * t * t, 0)
						RunService.Heartbeat:Wait()
					end
				end)
			end
		end
	else
		flyBall(m, bounce, bat, 0.22, 0)
	end
	local s = m.score
	s.balls += 1
	if outcome == "dot" then
		flyBall(m, bat, V(0, 3, 17), 0.3, 0)
		m.last = "no run"
	elseif outcome == "one" or outcome == "two" then
		local a = math.random() * math.pi * 2
		local dist = math.random(26, 50)
		local spot = V(math.sin(a) * dist, 0.4, math.cos(a) * dist)
		local fname = nearestFielder(m, spot)
		local n = outcome == "one" and 1 or 2
		task.spawn(flyBall, m, bat, spot, 1.4, 1.5)
		if fname then
			task.spawn(moveAll, m, { { fname, spot - (spot - m.p[fname].pos).Unit * 1.2 } }, 1.5, 1.2)
		end
		for _ = 1, n do
			local sPos, oPos = m.p[striker].pos, m.p[other].pos
			moveAll(m, { { striker, V(sPos.X, 0, sPos.Z > 0 and -10.8 or 10.8) }, { other, V(oPos.X, 0, oPos.Z > 0 and -10.8 or 10.8) } }, 2.2, 1.2)
		end
		if fname then
			flyBall(m, m.p[fname].pos + V(0, 3, 0), V(0, 3, 17), 0.8, 4)
		end
		s.runs += n
		if n % 2 == 1 then
			striker, other = other, striker
		end
		m.last = n == 1 and "1 run" or "2 runs"
	elseif outcome == "four" then
		local a = math.rad(math.random(-150, 150))
		local spot = V(math.sin(a) * 90, 0.4, math.cos(a) * 90 * (math.random() < 0.5 and 1 or -1))
		local fname = nearestFielder(m, spot)
		if fname then
			task.spawn(moveAll, m, { { fname, m.p[fname].pos:Lerp(spot, 0.6) } }, 2.2, 1.3)
		end
		flyBall(m, bat, spot, 2.2, 0.6)
		s.runs += 4
		m.last = "FOUR! 🏏"
		cheer(m, 0.5)
		toast("🏏 FOUR! Smashed to the boundary!", 3)
	elseif outcome == "six" then
		local a = math.rad(math.random(-160, 160))
		local spot = V(math.sin(a) * 108, 8, -math.cos(a) * 108)
		flyBall(m, bat, spot, 2.8, 48)
		s.runs += 6
		m.last = "SIX! 🚀"
		cheer(m, 0.8)
		toast("🚀 SIX! Right into the crowd!", 3)
	elseif outcome == "caught" then
		local fname = nearestFielder(m, V(-10, 0, -30))
		local spot = fname and m.p[fname].pos or V(-10, 0, -30)
		flyBall(m, bat, spot + V(0, 3.5, 0), 2.2, 26)
		s.wk += 1
		m.last = "OUT — caught! ☝️"
		cheer(m, 0.4)
		toast("☝️ OUT! Caught in the field!", 3)
	else
		s.wk += 1
		m.last = "OUT — bowled! ☝️"
		cheer(m, 0.4)
		toast("☝️ OUT! Bowled — the bails went flying!", 3)
	end
	if s.wk >= 10 or s.balls >= 120 then
		toast("🏏 End of the innings! " .. m.teams[1] .. " scored " .. s.runs .. ". Now " .. m.teams[2] .. " bat.", 5)
		m.teams = { m.teams[2], m.teams[1] }
		m.score = { runs = 0, wk = 0, balls = 0 }
		m.last = ""
	end
	updateBoard(m)
	task.wait(2.2)
end

local function buildCricketHud()
	hudFrame = Instance.new("Frame")
	hudFrame.AnchorPoint = Vector2.new(0.5, 0)
	hudFrame.Position = UDim2.new(0.5, 0, 0, 238)
	hudFrame.Size = UDim2.fromOffset(420, 60)
	hudFrame.BackgroundColor3 = C(14, 30, 22)
	hudFrame.BackgroundTransparency = 0.15
	hudFrame.Visible = false
	hudFrame.Parent = gui
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 14)
	cr.Parent = hudFrame
	hudText = Instance.new("TextLabel")
	hudText.Size = UDim2.new(1, -16, 0.58, 0)
	hudText.Position = UDim2.fromOffset(8, 2)
	hudText.BackgroundTransparency = 1
	hudText.Font = FONT
	hudText.TextScaled = true
	hudText.TextColor3 = Color3.new(1, 1, 1)
	hudText.Parent = hudFrame
	hudSub = hudText:Clone()
	hudSub.Size = UDim2.new(1, -16, 0.36, 0)
	hudSub.Position = UDim2.new(0, 8, 0.6, 0)
	hudSub.TextColor3 = C(255, 215, 90)
	hudSub.Parent = hudFrame
end

local function cricketLoop()
	while true do
		task.wait(1)
		if not cricket then
			for _, mf in ipairs(CollectionService:GetTagged("Scan_Cricket")) do
				local n = 0
				for _, c in ipairs(mf:GetChildren()) do
					if c:IsA("Model") then
						n += 1
					end
				end
				if n >= 15 then
					cricket = setupCricket(mf)
					if cricket then
						updateBoard(cricket)
					end
				end
			end
		end
		local m = cricket
		if m then
			local cam = workspace.CurrentCamera
			local near = inLondon() and cam and (cam.CFrame.Position - m.c).Magnitude < 420
			if hudFrame then
				hudFrame.Visible = near and (cam.CFrame.Position - m.c).Magnitude < 170 or false
			end
			if near then
				local ok, err = pcall(playBall, m)
				if not ok then
					warn("[LondonFX] cricket: " .. tostring(err))
					task.wait(3)
				end
			else
				m.ball.CFrame = CFrame.new(m.c + V(0, -50, 0))
			end
		end
	end
end

------------------------------------------------------------------
-- init
------------------------------------------------------------------
function LFX.init(g, act)
	gui, Action = g, act
	buildCricketHud()
	task.spawn(weatherLoop)
	task.spawn(cricketLoop)
	-- Big Ben, the juggler and the turning wheel
	task.spawn(function()
		local lastBen = 0
		local wheelAcc = 0
		local t0 = os.clock()
		while true do
			local dt = RunService.Heartbeat:Wait()
			if inLondon() then
				local now = os.clock()
				if now - lastBen > 5 then
					lastBen = now
					pcall(updateBigBen)
				end
				local cam = workspace.CurrentCamera
				local cp = cam and cam.CFrame.Position
				-- juggling balls (only when you're close)
				for _, b in ipairs(CollectionService:GetTagged("JuggleBall")) do
					local base = b:GetAttribute("Base")
					if typeof(base) == "Vector3" and cp and (cp - base).Magnitude < 160 then
						local ph = (now - t0) * 1.1 + (b:GetAttribute("Phase") or 0)
						local s = math.sin(ph * 2 * math.pi)
						b.CFrame = CFrame.new(base + V(math.cos(ph * 2 * math.pi) * 1.3, math.abs(s) * 3.2, 0))
					end
				end
				-- the wheel turns slowly (one turn every 4 minutes) unless you're riding it
				if not wheel then
					wheel = setupWheel()
				end
				wheelAcc += dt
				if wheel and not wheelRiding and wheelAcc > 1 / 15 and cp and (cp - wheel.hub).Magnitude < 1100 then
					wheelAngle += wheelAcc * (2 * math.pi / 240)
					wheelAcc = 0
					placeWheel(wheel, wheelAngle)
				end
			end
		end
	end)
end

return LFX
