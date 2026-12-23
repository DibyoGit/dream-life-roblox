-- DubaiFX (ModuleScript): things that move on YOUR screen in Dubai
-- * the Dancing Fountain on Burj Lake (a show every few minutes)
-- * fish and sharks swimming in the Grand Aquarium
-- * the big wheel at World Village turning
-- * the Tanoura dancer's spinning skirt at the desert camp
-- * the 4x4 dune bashing ride over the dunes
-- * (New York) the giant Times Square screens flipping through their adverts
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB
local FONT = Enum.Font.GothamBold
local DX = {}
local gui, Action

local function inDubai()
	return player:GetAttribute("Zone") == "dubai"
end
local function camPos()
	local cam = workspace.CurrentCamera
	return cam and cam.CFrame.Position
end
local function toast(text, secs)
	if not gui then
		return
	end
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Size = UDim2.fromOffset(520, 46)
	l.Position = UDim2.new(0.5, 0, 0, 120)
	l.BackgroundColor3 = C(30, 24, 18)
	l.BackgroundTransparency = 0.2
	l.TextColor3 = Color3.new(1, 1, 1)
	l.Font = FONT
	l.TextSize = 18
	l.TextWrapped = true
	l.Text = text
	l.Parent = gui
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 12)
	cr.Parent = l
	task.delay(secs or 5, function()
		l:Destroy()
	end)
end

------------------------------------------------------------------
-- THE DANCING FOUNTAIN
------------------------------------------------------------------
local SHOW_EVERY, SHOW_LEN = 150, 48
local spray
-- each jet gets a crown of falling spray at the top and a cloud of mist at its foot (made on your screen only)
local WATER_TEX = "rbxasset://textures/particles/smoke_main.dds"
local jetFx = setmetatable({}, { __mode = "k" })
local function nseq(pts)
	local k = {}
	for _, p in ipairs(pts) do
		table.insert(k, NumberSequenceKeypoint.new(p[1], p[2]))
	end
	return NumberSequence.new(k)
end
local function jetFxOf(j)
	local fx = jetFx[j]
	if fx then
		return fx
	end
	local top = Instance.new("Attachment")
	top.Name = "SprayTop"
	top.Parent = j
	local foot = Instance.new("Attachment")
	foot.Name = "SprayFoot"
	foot.Parent = j
	local crown = Instance.new("ParticleEmitter")
	crown.Texture = WATER_TEX
	crown.Color = ColorSequence.new(C(236, 246, 255))
	crown.LightEmission, crown.LightInfluence = 0.15, 1
	crown.Size = nseq({ { 0, 1.1 }, { 1, 3.4 } })
	crown.Transparency = nseq({ { 0, 0.3 }, { 0.6, 0.55 }, { 1, 1 } })
	crown.Speed = NumberRange.new(4, 9)
	crown.SpreadAngle = Vector2.new(65, 65)
	crown.Acceleration = V(0, -40, 0)
	crown.Lifetime = NumberRange.new(1, 1.7)
	crown.Rate = 0
	crown.EmissionDirection = Enum.NormalId.Right -- the jet's long axis points up
	crown.Parent = top
	local mist = Instance.new("ParticleEmitter")
	mist.Texture = WATER_TEX
	mist.Color = ColorSequence.new(C(240, 248, 255))
	mist.LightEmission, mist.LightInfluence = 0.1, 1
	mist.Size = nseq({ { 0, 2.5 }, { 1, 7 } })
	mist.Transparency = nseq({ { 0, 0.6 }, { 1, 1 } })
	mist.Speed = NumberRange.new(1, 3)
	mist.SpreadAngle = Vector2.new(90, 90)
	mist.Lifetime = NumberRange.new(1.5, 2.5)
	mist.Rate = 0
	mist.EmissionDirection = Enum.NormalId.Right
	mist.Parent = foot
	fx = { top = top, foot = foot, crown = crown, mist = mist, on = false }
	jetFx[j] = fx
	return fx
end
local jetList, jetListAt = {}, -10
local function fountainStep(t, active, center, maxH, rainbow)
	if os.clock() - jetListAt > 2 then
		jetListAt = os.clock()
		jetList = CollectionService:GetTagged("FountainJet")
	end
	local ct = Lighting.ClockTime
	local night = ct < 6.4 or ct > 18
	for _, j in ipairs(jetList) do
		local base = j:GetAttribute("Base")
		if typeof(base) == "Vector3" and (base - center).Magnitude < 300 then
			local h = 0.6
			if active then
				local row, idx = j:GetAttribute("Row") or 1, j:GetAttribute("Idx") or 0
				local phase = math.floor(t / 8) % 4
				local w
				if phase == 0 then -- a wave running along the rows
					w = 0.5 + 0.5 * math.sin(t * 3 - idx * 0.6 + row)
				elseif phase == 1 then -- the rows take turns
					w = (math.floor(t * 1.5) % 3 + 1 == row) and 1 or 0.15
				elseif phase == 2 then -- a V shape that breathes
					w = (0.4 + 0.6 * math.abs(idx - 7) / 7) * (0.6 + 0.4 * math.sin(t * 2))
				else -- everything shoots up together
					w = 0.5 + 0.5 * math.abs(math.sin(t * 1.4))
				end
				local fade = math.min(1, t / 2, (SHOW_LEN - t) / 2)
				h = math.max(0.6, w * maxH * fade)
			end
			local fx = jetFxOf(j)
			if rainbow then
				-- the Magic Fountain: every jet glows and the colours roll round the rings
				local row, idx = j:GetAttribute("Row") or 1, j:GetAttribute("Idx") or 0
				j.Material = Enum.Material.Neon
				j.Color = Color3.fromHSV((t * 0.07 + idx / 15 + row * 0.18) % 1, 0.55, 1)
				if active then
					fx.crown.Color = ColorSequence.new(j.Color:Lerp(Color3.new(1, 1, 1), 0.35))
				end
			else
				-- a column of white water: clear in the daytime, lit up from below at night
				j.Material = night and Enum.Material.Neon or Enum.Material.Glass
				j.Color = night and C(200, 224, 255) or C(228, 242, 255)
				j.Transparency = night and 0.35 or 0.3
			end
			j.Size = V(h, 1.2, 1.2)
			j.CFrame = CFrame.new(base + V(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
			fx.top.Position = V(h / 2, 0, 0)
			fx.foot.Position = V(-h / 2 + 0.3, 0, 0)
			local on = h > 2
			if on or fx.on then
				fx.on = on
				fx.crown.Rate = on and math.min(26, 8 + h * 0.35) or 0
				fx.mist.Rate = on and 4 or 0
			end
		end
	end
end

local function fountainLoop()
	local was = false
	local lastIdle = 0
	while true do
		local dt = RunService.Heartbeat:Wait()
		local _ = dt
		local cp = camPos()
		local zone = player:GetAttribute("Zone")
		local fold
		for _, ff in ipairs(CollectionService:GetTagged("DancingFountain")) do
			if (ff:GetAttribute("Zone") or "dubai") == zone then
				fold = ff
			end
		end
		local center = fold and fold:GetAttribute("Center")
		local maxH = fold and fold:GetAttribute("MaxH") or 55
		local near = cp and typeof(center) == "Vector3" and (cp - center).Magnitude < 900
		if near then
			local t = workspace:GetServerTimeNow() % SHOW_EVERY
			local active = t < SHOW_LEN
			if active then
				fountainStep(t, true, center, maxH, fold:GetAttribute("Rainbow") == true)
				if not was then
					was = true
					toast(fold:GetAttribute("Msg") or "⛲ The Dancing Fountain show is starting on Burj Lake!", 5)
					if not spray then
						spray = Instance.new("Sound")
						spray.SoundId = "rbxassetid://78612209314364"
						spray.Looped = true
						spray.Parent = SoundService
					end
					spray.Volume = math.clamp(1 - (cp - center).Magnitude / 500, 0.05, 0.6)
					spray:Play()
				end
			elseif was or os.clock() - lastIdle > 5 then
				was = false
				lastIdle = os.clock()
				fountainStep(0, false, center, maxH)
				if spray then
					spray:Stop()
				end
			end
		else
			if was and spray then
				spray:Stop()
			end
			was = false
			task.wait(1)
		end
	end
end

------------------------------------------------------------------
-- AQUARIUM FISH
------------------------------------------------------------------
local function fishLoop()
	local st = {}
	while true do
		local dt = task.wait(1 / 20)
		local cp = camPos()
		if inDubai() and cp then
			for _, m in ipairs(CollectionService:GetTagged("AquaFish")) do
				local mn, mx = m:GetAttribute("Min"), m:GetAttribute("Max")
				if typeof(mn) == "Vector3" and m.PrimaryPart and (m.PrimaryPart.Position - cp).Magnitude < 200 then
					local s = st[m]
					if not s then
						s = { pos = m.PrimaryPart.Position, target = nil }
						st[m] = s
					end
					if not s.target or (s.target - s.pos).Magnitude < 1 then
						s.target = V(mn.X + math.random() * (mx.X - mn.X), mn.Y + math.random() * (mx.Y - mn.Y), mn.Z + math.random() * (mx.Z - mn.Z))
					end
					local dir = (s.target - s.pos).Unit
					s.pos += dir * (m:GetAttribute("Speed") or 5) * dt
					m:PivotTo(CFrame.lookAt(s.pos, s.pos + dir))
				end
			end
		end
	end
end

------------------------------------------------------------------
-- BIG WHEELS
------------------------------------------------------------------
local wheels = nil
local function setupWheels()
	local list = {}
	for _, f in ipairs(CollectionService:GetTagged("FunWheel")) do
		local hub, rp = f:GetAttribute("Hub"), f:GetAttribute("PodR")
		local wm = f:FindFirstChild("Wheel")
		if typeof(hub) == "Vector3" and wm then
			local w = { hub = hub, rp = rp, all = {}, rels = {}, pods = {}, cfs = {} }
			local hubCF = CFrame.new(hub)
			for _, p in ipairs(wm:GetDescendants()) do
				if p:IsA("BasePart") then
					table.insert(w.all, p)
					table.insert(w.rels, { wheel = true, cf = hubCF:ToObjectSpace(p.CFrame) })
				end
			end
			for _, pod in ipairs(f:GetChildren()) do
				local a, c0 = pod:GetAttribute("Angle"), pod:GetAttribute("Center")
				if pod:IsA("Model") and a and typeof(c0) == "Vector3" then
					for _, p in ipairs(pod:GetDescendants()) do
						if p:IsA("BasePart") then
							table.insert(w.all, p)
							table.insert(w.rels, { phi = a, cf = CFrame.new(c0):ToObjectSpace(p.CFrame) })
						end
					end
				end
			end
			table.insert(list, w)
		end
	end
	return list
end

local function wheelLoop()
	local angle = 0
	while true do
		local dt = task.wait(1 / 15)
		local cp = camPos()
		if cp then
			if not wheels or #wheels < #CollectionService:GetTagged("FunWheel") then
				wheels = setupWheels()
			end
			angle += dt * (2 * math.pi / 90)
			for _, w in ipairs(wheels) do
				if (cp - w.hub).Magnitude < 700 then
					local rot = CFrame.new(w.hub) * CFrame.Angles(0, 0, angle)
					for i, r in ipairs(w.rels) do
						if r.wheel then
							w.cfs[i] = rot * r.cf
						else
							local a = angle + r.phi
							w.cfs[i] = CFrame.new(w.hub + V(math.cos(a) * w.rp, math.sin(a) * w.rp, 0)) * r.cf
						end
					end
					workspace:BulkMoveTo(w.all, w.cfs, Enum.BulkMoveMode.FireCFrameChanged)
				end
			end
		else
			task.wait(1)
		end
	end
end

------------------------------------------------------------------
-- TANOURA DANCER (the skirt spins)
------------------------------------------------------------------
local function tanouraLoop()
	local t0 = os.clock()
	while true do
		task.wait(1 / 20)
		local cp = camPos()
		if inDubai() and cp then
			for _, m in ipairs(CollectionService:GetTagged("Tanoura")) do
				local c = m:GetAttribute("Center")
				if typeof(c) == "Vector3" and (cp - c).Magnitude < 160 then
					local t = os.clock() - t0
					local k = 0
					for _, ring in ipairs(m:GetChildren()) do
						if ring:IsA("BasePart") then
							k += 1
							local y0 = c.Y + 1.2 - (k - 1) * 0.7
							local tilt = math.rad(8 + 4 * math.sin(t * 2 + k))
							ring.CFrame = CFrame.new(c.X, y0, c.Z) * CFrame.Angles(0, t * 6 + k, 0) * CFrame.Angles(tilt, 0, 0) * CFrame.Angles(0, 0, math.rad(90))
						end
					end
				end
			end
		end
	end
end

------------------------------------------------------------------
-- DUNE BASHING RIDE
------------------------------------------------------------------
local riding = false
local terrainOnly = RaycastParams.new()
terrainOnly.FilterType = Enum.RaycastFilterType.Include
terrainOnly.FilterDescendantsInstances = { workspace.Terrain }

local function groundAt(x, z, fallback)
	local hit = workspace:Raycast(V(x, (fallback or 0) + 200, z), V(0, -400, 0), terrainOnly)
	return hit and hit.Position.Y or fallback or 0
end

local function buildJeep()
	local m = Instance.new("Model")
	m.Name = "SafariJeep"
	local function P(size, cf, col, mat, extra)
		local p = Instance.new("Part")
		p.Size, p.CFrame, p.Color, p.Material = size, cf, col, mat or Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		if extra then
			for k, v in pairs(extra) do
				p[k] = v
			end
		end
		p.Parent = m
		return p
	end
	local root = P(V(1, 1, 1), CFrame.new(), C(0, 0, 0), nil, { Transparency = 1 })
	P(V(5.4, 2.6, 10), CFrame.new(0, 2.6, 0), C(245, 245, 245))
	P(V(5, 2.2, 5.6), CFrame.new(0, 4.9, 1), C(40, 50, 60), Enum.Material.Glass, { Transparency = 0.6 })
	P(V(5, 0.3, 5.6), CFrame.new(0, 6.1, 1), C(245, 245, 245))
	P(V(4.6, 0.4, 4), CFrame.new(0, 6.5, 1), C(40, 40, 40), Enum.Material.Metal)
	for _, q in ipairs({ { -2.8, -3.2 }, { 2.8, -3.2 }, { -2.8, 3.2 }, { 2.8, 3.2 } }) do
		local w = P(V(1, 2.6, 2.6), CFrame.new(q[1], 1.3, q[2]), C(25, 25, 25))
		w.Shape = Enum.PartType.Cylinder
	end
	m.PrimaryPart = root
	m.Parent = workspace
	return m
end

function DX.duneRide(info)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if riding or not (hrp and hum) or typeof(info) ~= "table" or type(info.path) ~= "table" or #info.path < 2 then
		if Action then
			Action:FireServer("duneDone")
		end
		return
	end
	riding = true
	local path = info.path
	-- total length
	local segs, total = {}, 0
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		local L = (V(b.X, 0, b.Z) - V(a.X, 0, a.Z)).Magnitude
		table.insert(segs, { a = a, b = b, L = L })
		total += L
	end
	local jeep = buildJeep()
	local speed = 34
	local d = 0
	local y0 = path[1].Y
	hum.Sit = true
	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.Position = UDim2.new(0.5, 0, 0, 70)
	hint.Size = UDim2.fromOffset(380, 40)
	hint.BackgroundColor3 = C(60, 40, 20)
	hint.BackgroundTransparency = 0.2
	hint.TextColor3 = C(255, 225, 150)
	hint.Font = FONT
	hint.TextSize = 20
	hint.Text = "🚙 DUNE BASHING! Hold on tight! 🏜️"
	hint.Parent = gui
	local function pointAt(dist)
		for _, s in ipairs(segs) do
			if dist <= s.L then
				local t = dist / math.max(s.L, 0.01)
				return s.a:Lerp(s.b, t), (V(s.b.X, 0, s.b.Z) - V(s.a.X, 0, s.a.Z)).Unit
			end
			dist -= s.L
		end
		local last = segs[#segs]
		return last.b, (V(last.b.X, 0, last.b.Z) - V(last.a.X, 0, last.a.Z)).Unit
	end
	local yaw = nil
	local bounce = 0
	while d < total and hrp.Parent and riding do
		local dt = RunService.RenderStepped:Wait()
		d += speed * dt
		local p, dir = pointAt(d)
		yaw = yaw and yaw:Lerp(dir, math.min(1, dt * 2.5)).Unit or dir
		local front = p + yaw * 4
		local back = p - yaw * 4
		local yf = groundAt(front.X, front.Z, y0)
		local yb = groundAt(back.X, back.Z, y0)
		bounce = bounce + dt
		local wob = math.sin(bounce * 13) * 0.25 + math.sin(bounce * 7.3) * 0.15
		local mid = V(p.X, (yf + yb) / 2 + 0.2 + wob, p.Z)
		local fwd = (V(front.X, yf, front.Z) - V(back.X, yb, back.Z)).Unit
		local cf = CFrame.lookAt(mid, mid + fwd) * CFrame.Angles(0, 0, math.sin(bounce * 5) * 0.06)
		jeep:PivotTo(cf)
		hrp.CFrame = cf * CFrame.new(-1.3, 4.2, 0.6)
		hrp.AssemblyLinearVelocity = Vector3.zero
		if math.abs(yf - yb) > 3 and math.random() < 0.02 then
			hint.Text = ({ "🏜️ WHOOAA! Up the dune!", "😆 Down we go!", "🚙 Bump bump bump!" })[math.random(1, 3)]
		end
	end
	jeep:Destroy()
	hint:Destroy()
	hum.Sit = false
	if hrp.Parent and typeof(info.arrive) == "CFrame" then
		char:PivotTo(info.arrive)
	end
	riding = false
	Action:FireServer("duneDone")
end

------------------------------------------------------------------
-- TIMES SQUARE SCREENS (each one flips to its next advert every few seconds)
------------------------------------------------------------------
local function adLoop()
	local HttpService = game:GetService("HttpService")
	local cache = {}
	local tick = 0
	while true do
		task.wait(1)
		tick += 1
		local cp = camPos()
		if cp then
			for _, p in ipairs(CollectionService:GetTagged("AdScreen")) do
				local list = cache[p]
				if list == nil then
					local ok, v = pcall(HttpService.JSONDecode, HttpService, p:GetAttribute("Ads") or "[]")
					list = ok and v or {}
					cache[p] = list
				end
				local n = #list
				if n > 1 and (tick + #p.Name + math.floor(p.Position.Y)) % 6 == 0 and (cp - p.Position).Magnitude < 600 then
					local sg = p:FindFirstChildOfClass("SurfaceGui")
					local t = sg and sg:FindFirstChildOfClass("TextLabel")
					if t then
						local i = (p:GetAttribute("AdI") or 1) % n + 1
						p:SetAttribute("AdI", i)
						local ad = list[i]
						t.Text = ad[1]
						p.Color = Color3.new(ad[2][1], ad[2][2], ad[2][3])
						t.TextColor3 = Color3.new(ad[3][1], ad[3][2], ad[3][3])
					end
				end
			end
		end
	end
end

------------------------------------------------------------------
-- THE DINOSAUR in the mall: its long neck and tail slowly sway (only while you are close)
------------------------------------------------------------------
local function animatronicLoop()
	local rest = {}
	local list, listAt = {}, -10
	while true do
		task.wait(1 / 30)
		local cp = camPos()
		if inDubai() and cp then
			local t = os.clock()
			if t - listAt > 3 then
				listAt = t
				list = CollectionService:GetTagged("Animatronic")
			end
			for _, m in ipairs(list) do
				local piv, side = m:GetAttribute("Pivot"), m:GetAttribute("Side")
				if typeof(piv) == "Vector3" and typeof(side) == "Vector3" and m:IsDescendantOf(workspace) and (piv - cp).Magnitude < 260 then
					local r = rest[m]
					if not r then
						r = m:GetPivot()
						rest[m] = r
					end
					local yaw, pitch
					if m:GetAttribute("Kind") == "tail" then
						yaw = math.sin(t * 0.8) * 0.1 + math.sin(t * 2.1) * 0.015
						pitch = math.sin(t * 0.45) * 0.02
					else
						-- looks slowly around, now and then lifting its head higher
						yaw = math.sin(t * 0.3) * 0.17 + math.sin(t * 0.85) * 0.03
						pitch = math.sin(t * 0.23 + 1) * 0.06
					end
					local rot = CFrame.fromAxisAngle(V(0, 1, 0), yaw) * CFrame.fromAxisAngle(side.Unit, pitch)
					m:PivotTo(CFrame.new(piv) * rot * CFrame.new(-piv) * r)
				end
			end
		else
			task.wait(1)
		end
	end
end

function DX.init(g, act)
	gui, Action = g, act
	task.spawn(fountainLoop)
	task.spawn(fishLoop)
	task.spawn(animatronicLoop)
	task.spawn(wheelLoop)
	task.spawn(tanouraLoop)
	task.spawn(adLoop)
end

return DX
