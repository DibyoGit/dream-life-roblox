--!nocheck
-- MatchSim (ModuleScript)
-- Plays a live football match in each stadium on YOUR computer: 22 players, a referee and the ball.
-- Passing, dribbling, tackles, shots, keeper saves, goals, throw-ins and a live scoreboard.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local Match = {}

local RUN = "rbxassetid://507767714" -- Roblox default R15 run
local IDLE = "rbxassetid://507766388" -- Roblox default R15 idle
local FORMATION = { { 0, -0.95 }, { -0.6, -0.62 }, { -0.2, -0.68 }, { 0.2, -0.68 }, { 0.6, -0.62 }, { -0.65, -0.2 }, { -0.22, -0.25 }, { 0.22, -0.25 }, { 0.65, -0.2 }, { -0.22, 0.2 }, { 0.22, 0.2 } }
local V3 = Vector3.new

local matches = {}
local paused = false
local SEC = 2.5 -- real seconds per match minute (a half lasts about 2 minutes)
-- licensed crowd sounds (APM): chants / singing and a big goal cheer
local CHANTS = { "rbxassetid://1847279317", "rbxassetid://1847279315", "rbxassetid://1847279359", "rbxassetid://1839973460" }
local CHEER = "rbxassetid://1844574679"
local hud, hudText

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

local function flat(v)
	return V3(v.X, 0, v.Z)
end

local function homeSpot(m, p)
	local f = FORMATION[p.idx]
	local x, z = f[1] * m.hx, f[2] * m.hz
	if p.team == "B" then
		x, z = -x, -z
	end
	return V3(x, 0, z)
end

local function kickoff(m, team)
	m.owner = nil
	m.ball = V3(0, 0, 0)
	m.bvel = V3(0, 0, 0)
	m.by, m.bvy = 0, 0
	m.passTo = nil
	m.wait = 2.5
	for _, p in ipairs(m.players) do
		local h = homeSpot(m, p)
		-- everyone back in their own half
		if p.team == "A" then
			h = V3(h.X, 0, math.min(h.Z * 0.85, -2))
		else
			h = V3(h.X, 0, math.max(h.Z * 0.85, 2))
		end
		p.pos = h
	end
	-- kicker on the centre spot
	for _, p in ipairs(m.players) do
		if p.team == team and p.idx == 10 then
			p.pos = V3(0, 0, team == "A" and -1.5 or 1.5)
			m.kickoffBy = p
		end
	end
	m.kickTeam = team
end

local function setScreens(m, text)
	for _, s in ipairs(m.screens) do
		s.Text = text
	end
end

local function setup(mf)
	local center = mf:GetAttribute("Center")
	if not center then
		return nil
	end
	local m = {
		folder = mf, center = center, hx = mf:GetAttribute("HX") or 44, hz = mf:GetAttribute("HZ") or 69,
		zone = mf:GetAttribute("Zone"), nameA = mf:GetAttribute("NameA") or "HOME", nameB = mf:GetAttribute("NameB") or "AWAY",
		players = {}, screens = {}, scoreA = 0, scoreB = 0, t0 = os.clock(), spin = 0, screenT = 0,
		ballPart = mf:FindFirstChild("MatchBall"),
	}
	for _, d in ipairs(mf:GetDescendants()) do
		if d:IsA("TextLabel") and d.Name == "MatchScreen" then
			table.insert(m.screens, d)
		end
	end
	for _, c in ipairs(mf:GetChildren()) do
		local team = c:IsA("Model") and c:GetAttribute("Team")
		if team and c.PrimaryPart then
			local p = { model = c, team = team, idx = c:GetAttribute("Index") or 0, yoff = c:GetAttribute("YOff") or 3, vel = 0, yaw = 0 }
			p.run = loadTrack(c, RUN)
			p.idle = loadTrack(c, IDLE)
			if p.idle then p.idle:Play() end
			if team == "R" then
				m.ref = p
				p.pos = V3(-10, 0, -8)
			else
				table.insert(m.players, p)
			end
		end
	end
	if #m.players < 22 then
		return nil
	end
	m.clock, m.half, m.phase, m.phaseT = 0, 1, "play", 0
	-- crowd parts (for waves, bouncing on goals and gentle movement)
	local crowd = mf.Parent and mf.Parent:FindFirstChild("Crowd")
	m.crowd = {}
	if crowd then
		for _, part in ipairs(crowd:GetDescendants()) do
			if part:IsA("BasePart") then
				local lp = part.Position - m.center
				table.insert(m.crowd, { part = part, base = part.CFrame, ang = math.atan2(lp.Z, lp.X), ph = (part.Position.X * 0.37 + part.Position.Z * 0.61) % 6.28 })
			end
		end
	end
	m.crowdParts, m.crowdCF = {}, {}
	for i, c in ipairs(m.crowd) do
		m.crowdParts[i] = c.part
		m.crowdCF[i] = c.base
	end
	m.waveT, m.nextWave, m.cheerT, m.crowdTick = -99, 25, -99, 0
	-- sound source in the middle of the pitch
	local src = Instance.new("Part")
	src.Name = "CrowdSound"
	src.Anchored, src.CanCollide, src.CanQuery, src.CanTouch, src.Transparency = true, false, false, false, 1
	src.Size = V3(1, 1, 1)
	src.CFrame = CFrame.new(m.center + V3(0, 20, 0))
	src.Parent = workspace
	local function snd(id, vol)
		local sd = Instance.new("Sound")
		sd.SoundId = id
		sd.Volume = vol
		sd.RollOffMode = Enum.RollOffMode.InverseTapered
		sd.RollOffMinDistance = 90
		sd.RollOffMaxDistance = 420
		sd.Parent = src
		return sd
	end
	m.chant = snd(CHANTS[math.random(#CHANTS)], 1.1)
	m.chant.Ended:Connect(function()
		if m.soundOn then
			m.chant.SoundId = CHANTS[math.random(#CHANTS)]
			m.chant:Play()
		end
	end)
	m.cheer = snd(CHEER, 1.6)
	kickoff(m, "A")
	return m
end

local function nearest(m, pos, team, exclude)
	local best, bd = nil, math.huge
	for _, p in ipairs(m.players) do
		if (not team or p.team == team) and p ~= exclude and p.idx ~= 1 then
			local d = (p.pos - pos).Magnitude
			if d < bd then
				best, bd = p, d
			end
		end
	end
	return best, bd
end

local function goalZ(team, m)
	return team == "A" and m.hz or -m.hz
end

local function kick(m, from, target, speed, lift)
	m.owner = nil
	m.lastTouch = from.team
	m.kicker = from
	m.kickT = 0.35
	local dir = flat(target - m.ball)
	if dir.Magnitude < 0.1 then
		dir = V3(0, 0, from.team == "A" and 1 or -1)
	end
	m.bvel = dir.Unit * speed
	m.by, m.bvy = 0, lift or 0
end

local function minuteText(m)
	if m.phase == "ht" then
		return "HALF TIME"
	elseif m.phase == "ft" then
		return "FULL TIME"
	end
	return tostring(math.min(90, math.floor(m.clock / SEC) + 1)) .. "'"
end

local function step(m, dt)
	local t = os.clock()
	-- MATCH CLOCK: kick-off, 45 minutes, half time, 45 minutes, full time, then a new match
	m.phaseT += dt
	if m.phase == "play" then
		m.clock += dt
		if m.half == 1 and m.clock >= 45 * SEC then
			m.phase, m.phaseT = "ht", 0
			kickoff(m, "B")
			m.wait = 999
			m.flash = "⏱️ HALF TIME"
		elseif m.clock >= 90 * SEC then
			m.phase, m.phaseT = "ft", 0
			kickoff(m, "A")
			m.wait = 999
			m.flash = "🏁 FULL TIME  " .. m.nameA .. " " .. m.scoreA .. " - " .. m.scoreB .. " " .. m.nameB
		end
	elseif m.phaseT > (m.phase == "ht" and 14 or 18) then
		if m.phase == "ft" then
			m.scoreA, m.scoreB, m.clock, m.half = 0, 0, 0, 1
			kickoff(m, "A")
			m.flash = "⚽ KICK-OFF! New match"
		else
			m.half, m.clock = 2, 45 * SEC
			m.flash = "⚽ SECOND HALF"
		end
		m.phase, m.phaseT = "play", 0
		m.wait = 2.5
	end
	if m.wait and m.wait > 0 then
		m.wait -= dt
		if m.wait <= 0 and m.kickoffBy then
			m.owner = m.kickoffBy
			m.kickoffBy = nil
			m.decide = 0.6
		end
	end

	-- BALL
	if m.owner then
		local o = m.owner
		local gz = goalZ(o.team, m)
		local fwd = gz > 0 and 1 or -1
		local weave = math.sin(t * 1.7 + o.idx) * 0.35
		o.target = V3(math.clamp(o.pos.X * 0.85 + weave * 10, -m.hx + 3, m.hx - 3), 0, o.pos.Z + fwd * 12)
		local face = flat(o.target - o.pos)
		face = face.Magnitude > 0.1 and face.Unit or V3(0, 0, fwd)
		m.ball = o.pos + face * 1.7
		m.by = 0
		m.decide = (m.decide or 1) - dt
		-- defenders try to win the ball
		for _, p in ipairs(m.players) do
			if p.team ~= o.team and (p.pos - o.pos).Magnitude < 2.4 and math.random() < dt * 1.1 then
				m.owner = p
				m.lastTouch = p.team
				m.decide = 0.8
				break
			end
		end
		o = m.owner
		if m.decide <= 0 then
			gz = goalZ(o.team, m)
			local distGoal = math.abs(gz - o.pos.Z)
			if distGoal < 32 and math.random() < 0.65 then
				-- SHOT
				kick(m, o, V3(math.random(-13, 13), 0, gz + (gz > 0 and 4 or -4)), 72, math.random(4, 16))
				m.shot = true
			else
				-- PASS: prefer teammates further up the pitch
				local best, bestScore = nil, -math.huge
				for _, p in ipairs(m.players) do
					if p.team == o.team and p ~= o and p.idx ~= 1 then
						local ahead = (p.pos.Z - o.pos.Z) * (gz > 0 and 1 or -1)
						local d = (p.pos - o.pos).Magnitude
						local score = ahead * 0.6 - math.abs(d - 18) * 0.5 + math.random() * 10
						local opp = nearest(m, p.pos, o.team == "A" and "B" or "A")
						if opp and (opp.pos - p.pos).Magnitude < 4 then
							score -= 8
						end
						if score > bestScore then
							best, bestScore = p, score
						end
					end
				end
				if best then
					kick(m, o, best.pos + flat(best.pos - o.pos).Unit * 2, 48, (best.pos - o.pos).Magnitude > 30 and 10 or 0)
					m.passTo = best
					m.shot = false
				end
			end
			m.decide = math.random(10, 25) / 10
		end
	elseif not (m.wait and m.wait > 0) then
		m.ball += m.bvel * dt
		m.bvel *= math.max(0, 1 - 0.75 * dt)
		m.by += m.bvy * dt
		m.bvy -= 70 * dt
		if m.by <= 0 then
			m.by = 0
			m.bvy = math.abs(m.bvy) > 6 and -m.bvy * 0.35 or 0
		end
		m.kickT = (m.kickT or 0) - dt
		-- someone controls the ball
		for _, p in ipairs(m.players) do
			if (p ~= m.kicker or m.kickT <= 0) and m.by < 3 and (p.pos - m.ball).Magnitude < (p.idx == 1 and 3.5 or 2.3) then
				m.owner = p
				m.lastTouch = p.team
				m.passTo = nil
				m.decide = p.idx == 1 and 1.5 or math.random(6, 16) / 10
				if p.idx == 1 and m.shot then
					setScreens(m, "🧤 GREAT SAVE!")
					m.screenT = 2
				end
				m.shot = false
				break
			end
		end
		-- out of play
		if not m.owner then
			if math.abs(m.ball.X) > m.hx + 1 then
				local team = m.lastTouch == "A" and "B" or "A"
				local taker = nearest(m, m.ball, team)
				m.ball = V3(math.sign(m.ball.X) * m.hx, 0, m.ball.Z)
				if taker then
					taker.pos = m.ball
					m.owner = taker
					m.decide = 0.8
				end
				m.bvel = V3(0, 0, 0)
			elseif math.abs(m.ball.Z) > m.hz + 1 then
				local end_ = m.ball.Z > 0 and 1 or -1
				if math.abs(m.ball.X) < 11.5 and m.by < 7.5 then
					-- GOAL!
					local scorer = end_ > 0 and "A" or "B"
					if scorer == "A" then m.scoreA += 1 else m.scoreB += 1 end
					setScreens(m, "⚽ GOOOAL!  " .. (scorer == "A" and m.nameA or m.nameB) .. "!")
					m.screenT = 3.5
					m.cheerT = 0
					m.flash = "⚽ GOAL! " .. (scorer == "A" and m.nameA or m.nameB)
					if m.soundOn and m.cheer then
						m.cheer.TimePosition = 0
						m.cheer.Volume = 1.6
						m.cheer:Play()
						task.delay(7, function()
							if m.cheer then
								m.cheer:Stop()
							end
						end)
					end
					kickoff(m, scorer == "A" and "B" or "A")
					m.wait = 4
				else
					-- goal kick for the defending team
					local defend = end_ > 0 and "B" or "A"
					for _, p in ipairs(m.players) do
						if p.team == defend and p.idx == 1 then
							m.ball = V3(0, 0, end_ * (m.hz - 6))
							p.pos = m.ball
							m.owner = p
							m.decide = 1.5
						end
					end
					m.bvel = V3(0, 0, 0)
				end
			end
		end
	end

	-- PLAYERS
	local chaser = {}
	if not m.owner then
		chaser.A = nearest(m, m.ball, "A")
		chaser.B = nearest(m, m.ball, "B")
	else
		local other = m.owner.team == "A" and "B" or "A"
		chaser[other] = nearest(m, m.owner.pos, other)
	end
	for _, p in ipairs(m.players) do
		local target, speed
		if m.wait and m.wait > 0 and not m.owner then
			target, speed = p.pos, 0
		elseif p == m.owner then
			target, speed = p.target, 13
		elseif p.idx == 1 then
			local gz = p.team == "A" and -m.hz + 2 or m.hz - 2
			target, speed = V3(math.clamp(m.ball.X * 0.35, -7, 7), 0, gz), 10
			if not m.owner and (m.ball - V3(0, 0, gz)).Magnitude < 16 then
				target, speed = m.ball, 18
			end
		elseif p == chaser[p.team] or p == m.passTo then
			target, speed = (m.owner and m.owner.pos or m.ball), 16
		else
			local h = homeSpot(m, p)
			local bx, bz = m.ball.X, m.ball.Z
			target = V3(math.clamp(h.X + bx * 0.25, -m.hx + 2, m.hx - 2), 0, math.clamp(h.Z + bz * 0.55, -m.hz + 3, m.hz - 3))
			speed = 9
		end
		local d = target - p.pos
		local dist = d.Magnitude
		local move = math.min(dist, speed * dt)
		if dist > 0.05 then
			p.pos += d.Unit * move
		end
		p.vel = move / math.max(dt, 1e-3)
		local look = p.vel > 1 and d or flat(m.ball - p.pos)
		if look.Magnitude > 0.1 then
			local want = math.atan2(-look.X, -look.Z)
			local diff = (want - p.yaw + math.pi) % (2 * math.pi) - math.pi
			p.yaw += diff * math.min(1, dt * 8)
		end
	end
	if m.ref then
		local r = m.ref
		local target = V3(math.clamp(m.ball.X - 12, -m.hx + 2, m.hx - 2), 0, math.clamp(m.ball.Z - 8, -m.hz, m.hz))
		local d = target - r.pos
		local move = math.min(d.Magnitude, 11 * dt)
		if d.Magnitude > 0.05 then
			r.pos += d.Unit * move
		end
		r.vel = move / math.max(dt, 1e-3)
		local look = flat(m.ball - r.pos)
		if look.Magnitude > 0.1 then
			r.yaw = math.atan2(-look.X, -look.Z)
		end
	end

	-- DRAW
	local all = table.clone(m.players)
	if m.ref then
		table.insert(all, m.ref)
	end
	for _, p in ipairs(all) do
		p.model:PivotTo(CFrame.new(m.center + V3(p.pos.X, p.yoff, p.pos.Z)) * CFrame.Angles(0, p.yaw, 0))
		if p.run then
			if p.vel > 1.5 then
				if not p.run.IsPlaying then
					p.run:Play(0.15)
				end
				p.run:AdjustSpeed(math.clamp(p.vel / 15, 0.5, 1.4))
			elseif p.run.IsPlaying then
				p.run:Stop(0.2)
			end
		end
	end
	if m.ballPart then
		m.spin += (m.owner and 13 or m.bvel.Magnitude) * dt * 0.8
		m.ballPart.CFrame = CFrame.new(m.center + V3(m.ball.X, 0.7 + m.by, m.ball.Z)) * CFrame.Angles(m.spin, 0, 0)
	end
	-- scoreboard
	m.screenT -= dt
	if m.screenT <= 0 then
		m.screenT = 0.5
		setScreens(m, m.nameA .. "  " .. m.scoreA .. " - " .. m.scoreB .. "  " .. m.nameB .. "\n⏱️ " .. minuteText(m))
	end
end

-- crowd: gentle movement, a Mexican wave now and then, everyone jumps when a goal goes in
local function crowdStep(m, dt)
	if #m.crowdParts == 0 then
		return
	end
	m.crowdTick -= dt
	m.waveT += dt
	m.cheerT += dt
	m.nextWave -= dt
	if m.nextWave <= 0 then
		m.nextWave = math.random(35, 60)
		m.waveT = 0
	end
	if m.crowdTick > 0 then
		return
	end
	m.crowdTick = 1 / 12
	local t = os.clock()
	local waveOn = m.waveT < 9
	local waveAng = m.waveT * 1.5
	local cheer = m.cheerT < 7
	for i, c in ipairs(m.crowd) do
		local y = math.sin(t * 2.2 + c.ph) * 0.06
		if waveOn then
			local d = math.cos(c.ang - waveAng)
			if d > 0.9 then
				y += (d - 0.9) * 14
			end
		end
		if cheer then
			y += math.abs(math.sin(t * 9 + c.ph)) * 0.7
		end
		m.crowdCF[i] = c.base + V3(0, y, 0)
	end
	workspace:BulkMoveTo(m.crowdParts, m.crowdCF, Enum.BulkMoveMode.FireCFrameChanged)
end

local function setSound(m, on)
	if m.soundOn == on then
		return
	end
	m.soundOn = on
	if on then
		m.chant:Play()
	else
		m.chant:Stop()
		m.cheer:Stop()
	end
end

local function hideAll(m)
	for _, p in ipairs(m.players) do
		p.model:PivotTo(CFrame.new(m.center + V3(0, -80, 0)))
	end
	if m.ref then
		m.ref.model:PivotTo(CFrame.new(m.center + V3(0, -80, 0)))
	end
	if m.ballPart then
		m.ballPart.CFrame = CFrame.new(m.center + V3(0, -80, 0))
	end
end

function Match.setPaused(v)
	paused = v
	for _, m in pairs(matches) do
		if m then
			if v then
				hideAll(m)
			else
				kickoff(m, "A")
			end
		end
	end
end

function Match.init()
	task.spawn(function()
		while true do
			-- find stadium match folders (players are added a little after the world loads)
			for _, mf in ipairs(game:GetService("CollectionService"):GetTagged("Scan_Match")) do
				if mf:IsA("Folder") and mf.Name == "Match" and mf:GetAttribute("Center") and matches[mf] == nil then
					local count = 0
					for _, c in ipairs(mf:GetChildren()) do
						if c:IsA("Model") then
							count += 1
						end
					end
					if count >= 23 then
						matches[mf] = setup(mf) or false
					end
				end
			end
			task.wait(5)
		end
	end)
	-- live scoreboard on your screen while you are at a stadium
	hud = Instance.new("ScreenGui")
	hud.Name = "MatchHUD"
	hud.ResetOnSpawn = false
	hud.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, 238)
	frame.Size = UDim2.fromOffset(420, 64)
	frame.BackgroundColor3 = Color3.fromRGB(12, 14, 22)
	frame.BackgroundTransparency = 0.15
	frame.Visible = false
	frame.Parent = hud
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = frame
	hudText = Instance.new("TextLabel")
	hudText.Size = UDim2.new(1, -16, 0.6, 0)
	hudText.Position = UDim2.fromOffset(8, 2)
	hudText.BackgroundTransparency = 1
	hudText.Font = Enum.Font.FredokaOne
	hudText.TextScaled = true
	hudText.TextColor3 = Color3.new(1, 1, 1)
	hudText.Parent = frame
	local subText = hudText:Clone()
	subText.Size = UDim2.new(1, -16, 0.36, 0)
	subText.Position = UDim2.new(0, 8, 0.62, 0)
	subText.TextColor3 = Color3.fromRGB(255, 215, 90)
	subText.Parent = frame

	RunService.Heartbeat:Connect(function(dt)
		dt = math.min(dt, 0.1)
		local zone = player:GetAttribute("Zone")
		local cam = workspace.CurrentCamera
		local shown = nil
		for _, m in pairs(matches) do
			if m then
				local dist = cam and (cam.CFrame.Position - m.center).Magnitude or 1e9
				local active = m.zone == zone and dist < 600
				if active and not paused then
					local ok, err = pcall(step, m, dt)
					if not ok then
						warn("[MatchSim] " .. tostring(err))
						m.zone = "__broken"
					end
				end
				if active and dist < 350 then
					pcall(crowdStep, m, dt)
				end
				setSound(m, active and dist < 420)
				if active and dist < 230 then
					shown = m
				end
			end
		end
		frame.Visible = shown ~= nil
		if shown then
			hudText.Text = shown.nameA .. "  " .. shown.scoreA .. " - " .. shown.scoreB .. "  " .. shown.nameB .. "   ⏱️ " .. minuteText(shown)
			if shown.flash then
				shown.flashT = (shown.flashT or 0) + dt
				subText.Text = shown.flash
				if shown.flashT > 5 then
					shown.flash, shown.flashT = nil, 0
				end
			else
				subText.Text = shown.half == 2 and "2nd half" or "1st half"
			end
		end
	end)
end

return Match
