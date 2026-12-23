--!nocheck
-- BarcelonaFX (ModuleScript): things that happen only on YOUR screen in Barcelona
-- * the CABLE CARS: red cabins glide along the cables — the Telefèric de Montjuïc runs round a loop
--   (cabins slow right down in the stations and speed up on the line), and the two big cabins of the
--   Port Cable Car shuttle across the harbour to a timetable everyone shares.
-- * the RIDE: you stand inside a cabin; it sways when it speeds up or slows down and gives a little
--   jolt as it runs over each tower. A panel shows the height, the speed and what you can see.
-- * the night floodlights (Sagrada Família, Palau Nacional...) switch on after sunset
-- * Casa Batlló's glowing room slowly changes colour, and the Tibidabo rides go round
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local CollectionService = game:GetService("CollectionService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local V, C = Vector3.new, Color3.fromRGB
local FONT = Enum.Font.GothamBold
local PING = "rbxasset://sounds/electronicpingshort.wav"

local BFX = {}
local gui, Action = nil, nil
local lines = nil
local cabFolder = nil
local riding = nil

local function inBcn()
	return player:GetAttribute("Zone") == "spain"
end

local function ping()
	local s = Instance.new("Sound")
	s.SoundId = PING
	s.Volume = 0.4
	s.Parent = SoundService
	s:Play()
	game:GetService("Debris"):AddItem(s, 2)
end

------------------------------------------------------------------
-- paths
------------------------------------------------------------------
local function makePath(pts, closed)
	local P = { pts = pts, cum = { 0 }, closed = closed }
	local n = #pts
	for i = 2, n do
		P.cum[i] = P.cum[i - 1] + (pts[i] - pts[i - 1]).Magnitude
	end
	P.len = P.cum[n] + (closed and (pts[1] - pts[n]).Magnitude or 0)
	return P
end

local function at(P, s)
	local n = #P.pts
	if P.closed then
		s = s % P.len
	else
		s = math.clamp(s, 0, P.len)
	end
	if s >= P.cum[n] then
		if P.closed then
			local a, b = P.pts[n], P.pts[1]
			local L = P.len - P.cum[n]
			return a:Lerp(b, L > 0 and (s - P.cum[n]) / L or 0), b - a
		end
		return P.pts[n], P.pts[n] - P.pts[n - 1]
	end
	local lo, hi = 1, n
	while hi - lo > 1 do
		local mid = math.floor((lo + hi) / 2)
		if P.cum[mid] <= s then
			lo = mid
		else
			hi = mid
		end
	end
	local a, b = P.pts[lo], P.pts[lo + 1]
	local L = P.cum[lo + 1] - P.cum[lo]
	return a:Lerp(b, L > 0 and (s - P.cum[lo]) / L or 0), b - a
end

local function vec(list)
	local out = {}
	for i, p in ipairs(list or {}) do
		out[i] = V(p[1], p[2], p[3])
	end
	return out
end

-- a trip that speeds up, cruises and slows down: distance and speed after t seconds, and the total time
local function prof(t, Ld, vmax, acc)
	local ta = vmax / acc
	local da = 0.5 * acc * ta * ta
	if 2 * da > Ld then
		ta = math.sqrt(Ld / acc)
		vmax = acc * ta
		da = Ld / 2
	end
	local tc = (Ld - 2 * da) / vmax
	local T = 2 * ta + tc
	t = math.clamp(t, 0, T)
	if t < ta then
		return 0.5 * acc * t * t, acc * t, T
	elseif t < ta + tc then
		return da + vmax * (t - ta), vmax, T
	end
	local r = T - t
	return Ld - 0.5 * acc * r * r, acc * r, T
end

------------------------------------------------------------------
-- cabins (built on your own screen)
------------------------------------------------------------------
local function newCabin(cab, icon)
	local m = Instance.new("Model")
	m.Name = "CableCabin"
	local col = C(cab.color[1], cab.color[2], cab.color[3])
	local roofC = C(cab.roof[1], cab.roof[2], cab.roof[3])
	local dark = C(35, 35, 38)
	local w, l, h, arm = cab.w, cab.l, cab.h, cab.arm
	local function part(size, cf, color, mat, tr, name)
		local p = Instance.new("Part")
		p.Name = name or "Frame"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Size, p.CFrame, p.Color = size, cf, color
		p.Material = mat or Enum.Material.SmoothPlastic
		p.Transparency = tr or 0
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = m
		return p
	end
	local Met = Enum.Material.Metal
	part(V(1, 1, 2.6), CFrame.new(0, 0, 0), dark, Met) -- the grip on the cable
	part(V(0.7, 0.7, 0.7), CFrame.new(0, 0.55, 0.9), C(90, 90, 95), Met)
	part(V(0.7, 0.7, 0.7), CFrame.new(0, 0.55, -0.9), C(90, 90, 95), Met)
	part(V(0.4, arm, 0.4), CFrame.new(0, -arm / 2, 0), dark, Met) -- hanger
	part(V(w * 0.7, 0.4, 0.4), CFrame.new(0, -arm + 0.2, 0), dark, Met)
	for _, sx in ipairs({ -1, 1 }) do
		part(V(0.3, 0.9, 0.3), CFrame.new(sx * w * 0.33, -arm - 0.2, 0), dark, Met)
	end
	local cy = -(arm + h / 2)
	local c = CFrame.new(0, cy, 0)
	part(V(w, 0.4, l), c * CFrame.new(0, -h / 2 + 0.2, 0), C(70, 70, 75), Met, 0, "Floor")
	local roof = part(V(w + 0.3, 0.6, l + 0.3), c * CFrame.new(0, h / 2 - 0.3, 0), roofC, Met, 0, "Roof")
	part(V(w * 0.6, 0.4, l * 0.6), c * CFrame.new(0, h / 2 + 0.1, 0), roofC, Met, 0, "Roof")
	local low = h * 0.38
	local wh = h - low - 0.6
	for _, sd in ipairs({
		{ V(w, 1, 0.2), CFrame.new(0, 0, l / 2 - 0.1) },
		{ V(w, 1, 0.2), CFrame.new(0, 0, -l / 2 + 0.1) },
		{ V(0.2, 1, l), CFrame.new(w / 2 - 0.1, 0, 0) },
		{ V(0.2, 1, l), CFrame.new(-w / 2 + 0.1, 0, 0) },
	}) do
		local sz = sd[1]
		part(V(sz.X, low, sz.Z), c * CFrame.new(0, -h / 2 + low / 2, 0) * sd[2], col, Met, 0, "Wall")
		part(V(sz.X + 0.04, 0.3, sz.Z + 0.04), c * CFrame.new(0, -h / 2 + low + 0.05, 0) * sd[2], C(245, 245, 245), Met, 0, "Wall")
		part(V(sz.X, wh, sz.Z * 0.5 + 0.02), c * CFrame.new(0, -h / 2 + low + wh / 2 + 0.2, 0) * sd[2], C(170, 210, 230), Enum.Material.Glass, 0.6, "Glass")
	end
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			part(V(0.3, h, 0.3), c * CFrame.new(sx * (w / 2 - 0.12), 0, sz * (l / 2 - 0.12)), col, Met, 0, "Post")
		end
	end
	part(V(w - 0.6, 0.5, 0.9), c * CFrame.new(0, -h / 2 + 1.1, l / 2 - 0.6), C(120, 120, 125), Met, 0, "Wall")
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(34, 34)
	bb.StudsOffset = V(0, 2.5, 0)
	bb.MaxDistance = 700
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = icon or "🚡"
	t.TextScaled = true
	t.Parent = bb
	bb.Adornee = roof
	bb.Parent = roof
	m.WorldPivot = CFrame.new()
	m.Parent = cabFolder
	return m, cy, h
end

local function setView(model, mode)
	for _, p in ipairs(model:GetChildren()) do
		if p:IsA("BasePart") then
			if p.Name == "Glass" then
				p.Transparency = mode == 0 and 0.6 or 1
			elseif p.Name == "Wall" or p.Name == "Post" then
				p.Transparency = mode == 2 and 0.85 or 0
			elseif p.Name == "Roof" then
				p.Transparency = mode == 2 and 1 or 0
			end
		end
	end
end

local function newState(model, cy, h)
	return { model = model, cy = cy, h = h, s = 0, v = 0, pitch = 0, pv = 0, phase = math.random() * 6, lastPyl = 0 }
end

local function sway(L, cs, p, accel, dt)
	local target = math.clamp(-accel * 0.05, -0.22, 0.22)
	local w = 1.6
	local a = -w * w * (cs.pitch - target) - 2 * 0.16 * w * cs.pv
	cs.pv += a * dt
	-- a little jolt over each tower
	for i, q in ipairs(L.pyl) do
		if V(p.X - q.X, 0, p.Z - q.Z).Magnitude < 2.2 and cs.lastPyl ~= i then
			cs.lastPyl = i
			cs.pv += (cs.v >= 0 and 1 or -1) * 0.16
		end
	end
	cs.pitch = math.clamp(cs.pitch + cs.pv * dt, -0.35, 0.35)
end

local function place(cs, p, tangent)
	local d = V(tangent.X, 0, tangent.Z)
	d = d.Magnitude > 1e-3 and d.Unit or V(0, 0, -1)
	local roll = math.sin(os.clock() * 0.8 + cs.phase) * 0.012
	cs.cf = CFrame.lookAt(p, p + d) * CFrame.Angles(cs.pitch, 0, roll)
	cs.model:PivotTo(cs.cf)
end

local function speedAt(L, p)
	local dmin = math.huge
	for _, s in ipairs(L.st) do
		dmin = math.min(dmin, V(p.X - s.X, 0, p.Z - s.Z).Magnitude)
	end
	return L.vmin + (L.vmax - L.vmin) * math.clamp((dmin - 12) / 14, 0, 1)
end

-- your cabin slows down over special places (like the stadium during a match)
local function slowAt(L, p)
	local k = 1
	for _, z in ipairs(L.slow or {}) do
		local d = V(p.X - z[1], 0, p.Z - z[2]).Magnitude
		k = math.min(k, z[4] + (1 - z[4]) * math.clamp((d - z[3] * 0.6) / (z[3] * 0.4), 0, 1))
	end
	return k
end

local function setup()
	local raw = workspace:GetAttribute("BcnLines")
	if type(raw) ~= "string" then
		return false
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if not ok or type(data) ~= "table" then
		return false
	end
	cabFolder = Instance.new("Folder")
	cabFolder.Name = "CableCars"
	lines = {}
	for id, d in pairs(data) do
		local L = { id = id, zone = d.zone or "spain", kind = d.kind, name = d.name, vmax = d.vmax or 8, vmin = d.vmin or 1.5, acc = d.acc or 0.5, dwell = d.dwell or 10, tips = d.tips or {}, cab = d.cab, slow = d.slow, spots = d.spots }
		L.st = vec(d.st)
		L.pyl = vec(d.pyl)
		L.cabs = {}
		if d.kind == "gondola" then
			L.path = makePath(vec(d.loop), true)
			L.sB1, L.sE1 = 0, L.path.cum[d.e1]
			L.sB2, L.sE2 = L.path.cum[d.i2], L.path.cum[d.e2]
			for k = 1, d.count or 8 do
				local m, cy, h = newCabin(d.cab, "🚡")
				local cs = newState(m, cy, h)
				cs.s = (k - 1) * L.path.len / (d.count or 8)
				table.insert(L.cabs, cs)
			end
			L.center = L.path.pts[math.floor(#L.path.pts / 4)]
		else
			L.t1, L.t2 = makePath(vec(d.t1), false), makePath(vec(d.t2), false)
			for k = 1, 2 do
				local m, cy, h = newCabin(d.cab, "🚡")
				table.insert(L.cabs, newState(m, cy, h))
			end
			L.center = L.t1.pts[math.floor(#L.t1.pts / 2)]
		end
		lines[id] = L
	end
	return true
end

-- where a shuttle cabin is on the shared timetable: distance along its track and its speed
local function shuttleAt(L, Ld)
	local _, _, Tt = prof(0, Ld, L.vmax, L.acc)
	local cycle = 2 * (Tt + L.dwell)
	local ph = workspace:GetServerTimeNow() % cycle
	if ph < L.dwell then
		return 0, 0
	elseif ph < L.dwell + Tt then
		local u, v = prof(ph - L.dwell, Ld, L.vmax, L.acc)
		return u, v
	elseif ph < 2 * L.dwell + Tt then
		return Ld, 0
	end
	local u, v = prof(ph - 2 * L.dwell - Tt, Ld, L.vmax, L.acc)
	return Ld - u, -v
end

local function stepLine(L, dt)
	if L.kind == "gondola" then
		local mineCs = riding and riding.L == L and riding.cs or nil
		for _, cs in ipairs(L.cabs) do
			local p = at(L.path, cs.s)
			local v = speedAt(L, p)
			if cs == mineCs then
				-- your own cabin: your speed setting, and slower over the special places
				local tv = v * riding.mult * slowAt(L, p)
				local maxA = 1.5 + 2 * riding.mult
				v = cs.v + math.clamp(tv - cs.v, -maxA * 2 * dt, maxA * dt)
			end
			local accel = (v - cs.v) / math.max(dt, 1e-3)
			cs.v = v
			cs.s += v * dt
			local np, tan = at(L.path, cs.s)
			sway(L, cs, np, accel, dt)
			place(cs, np, tan)
		end
		-- (your cabin can go faster or slower than the others: hide any cabin that would overlap it)
		if mineCs then
			local len = L.path.len
			for _, cs in ipairs(L.cabs) do
				if cs ~= mineCs then
					local gap = (cs.s - mineCs.s) % len
					local near = gap < 9 or gap > len - 9
					cs.model.Parent = (not near) and cabFolder or nil
				end
			end
		end
	else
		for k, cs in ipairs(L.cabs) do
			local track = k == 1 and L.t1 or L.t2
			local u, v
			if riding and riding.cs == cs then
				u, v = riding.u, riding.v
			else
				u, v = shuttleAt(L, L.t1.len)
				u *= track.len / L.t1.len
			end
			local accel = (v - cs.v) / math.max(dt, 1e-3)
			cs.v = v
			cs.s = u
			local p, tan = at(track, u)
			sway(L, cs, p, accel, dt)
			place(cs, p, tan)
		end
	end
end

------------------------------------------------------------------
-- the ride
------------------------------------------------------------------
local SPEEDS = { 0.25, 0.5, 1, 2, 3, 4 }

local function hud(L)
	-- a slim panel at the top: what you can see, how high and how fast
	local fr = Instance.new("Frame")
	fr.AnchorPoint = Vector2.new(0.5, 0)
	fr.Position = UDim2.new(0.5, 0, 0, 58)
	fr.Size = UDim2.fromOffset(440, 58)
	fr.BackgroundColor3 = C(16, 20, 34)
	fr.BackgroundTransparency = 0.4
	fr.Parent = gui
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 12)
	cr.Parent = fr
	local function lab(parent, y, h, size, col)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromOffset(8, y)
		t.Size = UDim2.new(1, -16, 0, h)
		t.Font = FONT
		t.TextSize = size
		t.TextColor3 = col
		t.TextWrapped = true
		t.Parent = parent
		return t
	end
	local stat = lab(fr, 3, 22, 16, C(160, 215, 255))
	local tip = lab(fr, 26, 30, 14, Color3.new(1, 1, 1))
	tip.Text = "👀 Turn the camera and enjoy the view!"
	-- the speed box on the right: slower / faster and the view button
	local sp = Instance.new("Frame")
	sp.AnchorPoint = Vector2.new(1, 0.5)
	sp.Position = UDim2.new(1, -14, 0.5, 0)
	sp.Size = UDim2.fromOffset(150, 150)
	sp.BackgroundColor3 = C(16, 20, 34)
	sp.BackgroundTransparency = 0.35
	sp.Parent = gui
	local cr2 = Instance.new("UICorner")
	cr2.CornerRadius = UDim.new(0, 12)
	cr2.Parent = sp
	local title = lab(sp, 4, 20, 14, C(255, 200, 120))
	title.Text = "🚡 SPEED"
	local val = lab(sp, 24, 30, 26, Color3.new(1, 1, 1))
	local function btn(text, x, y, w)
		local b = Instance.new("TextButton")
		b.Position = UDim2.fromOffset(x, y)
		b.Size = UDim2.fromOffset(w, 34)
		b.BackgroundColor3 = C(40, 90, 160)
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = FONT
		b.TextSize = 18
		b.Text = text
		b.Parent = sp
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 8)
		c.Parent = b
		return b
	end
	local minus = btn("🐢 −", 8, 58, 64)
	local plus = btn("+ 🐇", 78, 58, 64)
	local view = btn("👁 View", 8, 96, 134)
	view.BackgroundColor3 = C(60, 60, 80)
	view.TextSize = 15
	local hint = lab(sp, 132, 16, 11, C(190, 190, 200))
	hint.Text = "Q / E · L1 / R1 · V / Y"
	return { fr = fr, sp = sp, stat = stat, tip = tip, val = val, minus = minus, plus = plus, view = view }
end

local groundRay = RaycastParams.new()
groundRay.FilterType = Enum.RaycastFilterType.Include
groundRay.FilterDescendantsInstances = { workspace.Terrain }

function BFX.ride(info)
	local function finish()
		local char = player.Character
		if char and typeof(info) == "table" and typeof(info.arrive) == "CFrame" then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp then
				hrp.AssemblyLinearVelocity = Vector3.zero
			end
			char:PivotTo(info.arrive)
		end
		if Action then
			Action:FireServer("cableDone")
		end
	end
	if riding or typeof(info) ~= "table" then
		finish()
		return
	end
	if not lines then
		setup()
	end
	local L = lines and lines[info.line]
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (L and hrp and hum) then
		finish()
		return
	end
	if cabFolder and not cabFolder.Parent then
		cabFolder.Parent = workspace
	end
	local dir = info.dir == 2 and 2 or 1
	local cs, sEnd
	local r = { L = L, dir = dir, u = 0, v = 0, t0 = os.clock(), si = 3, mult = 1, view = 1 }
	if L.kind == "gondola" then
		local sB = dir == 1 and L.sB1 or L.sB2
		sEnd = dir == 1 and L.sE1 or L.sE2
		-- take the cabin that is closest to arriving at the platform
		local best, bd = nil, math.huge
		for _, c in ipairs(L.cabs) do
			local d = (sB - (c.s % L.path.len)) % L.path.len
			if d < bd then
				best, bd = c, d
			end
		end
		cs = best
		cs.s = sB
		cs.v = L.vmin
		cs.pitch, cs.pv = 0, 0
	else
		cs = L.cabs[dir]
		r.track = dir == 1 and L.t1 or L.t2
		r.Ld = r.track.len
	end
	r.cs = cs
	riding = r
	stepLine(L, 1 / 60)
	local stand = (hum.RigType == Enum.HumanoidRigType.R15) and (hum.HipHeight + hrp.Size.Y / 2 + 0.05) or 3
	local floorY = cs.cy - cs.h / 2 + 0.4
	char:PivotTo(cs.cf * CFrame.new(0, floorY + stand, 0))
	local H = hud(L)
	local stat, tip = H.stat, H.tip
	setView(cs.model, r.view)
	local function showSpeed()
		r.mult = SPEEDS[r.si]
		H.val.Text = (r.mult < 1 and (r.mult == 0.25 and "¼" or "½") or tostring(r.mult)) .. "×  " .. (r.mult < 1 and "🐢" or r.mult > 1 and "🐇" or "")
	end
	local function change(d)
		r.si = math.clamp(r.si + d, 1, #SPEEDS)
		showSpeed()
	end
	local VIEWS = { [0] = "👁 View: windows", [1] = "👁 View: clear glass", [2] = "👁 View: open air" }
	local function cycleView()
		r.view = (r.view + 1) % 3
		setView(cs.model, r.view)
		H.view.Text = VIEWS[r.view]
		H.fr.Visible = r.view ~= 2 -- open air hides the info panel too, for the clearest view
	end
	showSpeed()
	H.view.Text = VIEWS[r.view]
	H.minus.Activated:Connect(function()
		change(-1)
	end)
	H.plus.Activated:Connect(function()
		change(1)
	end)
	H.view.Activated:Connect(cycleView)
	local CAS = game:GetService("ContextActionService")
	CAS:BindActionAtPriority("CableRideCtl", function(_, state, input)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Sink
		end
		local k = input.KeyCode
		if k == Enum.KeyCode.Q or k == Enum.KeyCode.ButtonL1 or k == Enum.KeyCode.DPadDown then
			change(-1)
		elseif k == Enum.KeyCode.E or k == Enum.KeyCode.ButtonR1 or k == Enum.KeyCode.DPadUp then
			change(1)
		else
			cycleView()
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1, Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown, Enum.KeyCode.V, Enum.KeyCode.ButtonY)
	ping()
	local prevCF = cs.cf
	local tipIdx = 0
	local lastRay, height = 0, 0
	local conn
	local done = false
	conn = RunService.RenderStepped:Connect(function(dt)
		dt = math.min(dt, 0.1)
		if not hrp.Parent or player:GetAttribute("Zone") ~= L.zone then
			done = true
			return
		end
		local frac
		if L.kind == "gondola" then
			frac = math.clamp((cs.s - (dir == 1 and L.sB1 or L.sB2)) / math.max(1, sEnd - (dir == 1 and L.sB1 or L.sB2)), 0, 1)
			if cs.s >= sEnd then
				done = true
			end
		else
			-- the shuttle cabin: wait 2 s, then speed up to your chosen speed and brake smoothly into the station
			if os.clock() - r.t0 > 2 then
				local rem = math.max(r.Ld - r.u, 0)
				local ab = L.acc * math.max(1, r.mult * 0.75)
				local vt = math.min(L.vmax * r.mult, math.sqrt(2 * ab * rem) + 0.3)
				r.v = r.v + math.clamp(vt - r.v, -2 * ab * dt, ab * dt)
				r.u = math.min(r.Ld, r.u + r.v * dt)
				if r.u >= r.Ld - 0.05 then
					r.v = 0
					r.arrived = r.arrived or os.clock()
					if os.clock() - r.arrived > 1.5 then
						done = true
					end
				end
			end
			frac = r.u / r.Ld
		end
		-- keep you standing inside the cabin (you can walk around a little)
		local cf = cs.cf
		if cf then
			local rel = prevCF:ToObjectSpace(hrp.CFrame)
			local x = math.clamp(rel.Position.X, -L.cab.w / 2 + 0.9, L.cab.w / 2 - 0.9)
			local zz = math.clamp(rel.Position.Z, -L.cab.l / 2 + 0.9, L.cab.l / 2 - 1.4)
			local _, yaw = rel:ToEulerAnglesYXZ()
			hrp.CFrame = cf * CFrame.new(x, floorY + stand, zz) * CFrame.Angles(0, yaw, 0)
			hrp.AssemblyLinearVelocity = Vector3.zero
			prevCF = cf
			if os.clock() - lastRay > 0.25 then
				lastRay = os.clock()
				local bottom = (cf * CFrame.new(0, cs.cy - cs.h / 2, 0)).Position
				local hit = workspace:Raycast(bottom, V(0, -400, 0), groundRay)
				height = hit and (bottom.Y - hit.Position.Y) or 0
			end
		end
		local left = math.max(0, (1 - frac)) * (L.kind == "gondola" and (sEnd - (dir == 1 and L.sB1 or L.sB2)) or r.Ld)
		stat.Text = string.format("🚡 %s  ·  ⬆ %d m  ·  %d km/h  ·  %d m to go", L.name or "", math.floor(height + 0.5), math.floor(math.abs(cs.v) * 3.6 + 0.5), math.floor(left + 0.5))
		-- a special place nearby? (like the stadium) — otherwise the tips in order
		local spotText = nil
		if cf then
			local q = cf.Position
			for _, sp in ipairs(L.spots or {}) do
				if V(q.X - sp[1], 0, q.Z - sp[2]).Magnitude < sp[3] then
					spotText = sp[4]
				end
			end
		end
		if spotText then
			if tipIdx ~= spotText then
				tipIdx = spotText
				tip.Text = spotText
			end
		else
			local ti = math.min(#L.tips, math.floor(frac * #L.tips) + 1)
			if ti ~= tipIdx and L.tips[ti] then
				tipIdx = ti
				tip.Text = L.tips[ti]
			end
		end
	end)
	local t0 = os.clock()
	while not done and os.clock() - t0 < 400 do
		task.wait()
	end
	conn:Disconnect()
	CAS:UnbindAction("CableRideCtl")
	riding = nil
	setView(cs.model, 0)
	for _, c in ipairs(L.cabs) do
		c.model.Parent = cabFolder
	end
	ping()
	H.fr:Destroy()
	H.sp:Destroy()
	finish()
end

------------------------------------------------------------------
-- main loop: cabins, spinning rides, colour-changing room, night lights
------------------------------------------------------------------
local spinRel = setmetatable({}, { __mode = "k" })

function BFX.init(g, action)
	gui, Action = g, action
	task.spawn(function()
		while not setup() do
			task.wait(2)
		end
	end)
	-- more cable lines were added after we set up (another city finished building): start again
	workspace:GetAttributeChangedSignal("BcnLines"):Connect(function()
		if not lines then
			return -- (still waiting for the first set-up above: it will read the new lines)
		end
		task.spawn(function()
			while riding do
				task.wait(1)
			end
			if cabFolder then
				cabFolder:Destroy()
			end
			lines, cabFolder = nil, nil
			setup()
		end)
	end)
	RunService.RenderStepped:Connect(function(dt)
		dt = math.min(dt, 0.1)
		-- cable cars run in whichever city you are in (Barcelona, Beijing...); the others are put away
		if lines and cabFolder then
			if not cabFolder.Parent then
				cabFolder.Parent = workspace
			end
			local zoneNow = player:GetAttribute("Zone")
			local cam = workspace.CurrentCamera.CFrame.Position
			for _, L in pairs(lines) do
				local mine = riding and riding.L == L
				local here = mine or L.zone == zoneNow
				if here ~= L.shown then
					L.shown = here
					for _, c in ipairs(L.cabs) do
						c.model.Parent = here and cabFolder or nil
					end
				end
				if here and (mine or (cam - L.center).Magnitude < 1500) then
					stepLine(L, dt)
				end
			end
		end
		if not inBcn() then
			return
		end
		local now = workspace:GetServerTimeNow()
		for _, m in ipairs(CollectionService:GetTagged("BcnSpin")) do
			local c = m:GetAttribute("Center")
			if typeof(c) == "Vector3" and m:IsA("Model") then
				local rel = spinRel[m]
				if not rel then
					rel = CFrame.new(c):ToObjectSpace(m:GetPivot())
					spinRel[m] = rel
				end
				m:PivotTo(CFrame.new(c) * CFrame.Angles(0, now * (m:GetAttribute("Speed") or 0.5), 0) * rel)
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.12)
			if inBcn() then
				local t = os.clock() * 0.06
				for _, p in ipairs(CollectionService:GetTagged("BcnShift")) do
					p.Color = Color3.fromHSV((t + (p:GetAttribute("Phase") or 0)) % 1, 0.6, 1)
				end
			end
		end
	end)
	-- places far out of town (Tibidabo, Montserrat): only drawn when your camera is near them
	task.spawn(function()
		local list = {}
		while true do
			for _, f in ipairs(CollectionService:GetTagged("NearOnly")) do
				if not list[f] then
					list[f] = f.Parent
				end
			end
			local cam = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
			for f, home in pairs(list) do
				local c, r = f:GetAttribute("NearCenter"), f:GetAttribute("NearRadius") or 700
				if cam and typeof(c) == "Vector3" and home then
					local near = V(cam.X - c.X, 0, cam.Z - c.Z).Magnitude < r
					if near and f.Parent ~= home then
						f.Parent = home
					elseif not near and f.Parent == home then
						f.Parent = nil
					end
				end
			end
			task.wait(1)
		end
	end)
	-- 🇪🇸 flags waving in the breeze (only the ones near you)
	local flagRest = setmetatable({}, { __mode = "k" })
	-- ⚡ the flag list is looked up every 2 seconds, not every frame
	local flags, flagsAt = {}, -10
	RunService.Heartbeat:Connect(function()
		local cam = workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position
		if not cam then
			return
		end
		local t = os.clock()
		if t - flagsAt > 2 then
			flagsAt = t
			flags = CollectionService:GetTagged("WaveFlag")
		end
		for _, m in ipairs(flags) do
			local c = m:GetAttribute("Center")
			if typeof(c) == "Vector3" and (cam - c).Magnitude < 450 then
				local rec = flagRest[m]
				if not rec then
					rec = { parts = {}, rest = {}, u = {}, cfs = {} }
					for _, p in ipairs(m:GetChildren()) do
						if p:IsA("BasePart") then
							table.insert(rec.parts, p)
							table.insert(rec.rest, p.CFrame)
							table.insert(rec.u, p:GetAttribute("U") or 0)
						end
					end
					flagRest[m] = rec
				end
				for i, rest in ipairs(rec.rest) do
					local u = rec.u[i]
					local ph = t * 3.4 - u * 6.5
					rec.cfs[i] = rest * CFrame.new(0, -u * u * 0.35, math.sin(ph) * u * 0.9) * CFrame.Angles(0, math.cos(ph) * 0.45 * u, 0)
				end
				workspace:BulkMoveTo(rec.parts, rec.cfs, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end
	end)
	task.spawn(function()
		-- ⚡ only switch the lights when day turns to night (or new lamps appear), not all the time
		local was, fresh = nil, false
		for _, tag in ipairs({ "BcnNight", "NightGlow" }) do
			CollectionService:GetInstanceAddedSignal(tag):Connect(function()
				fresh = true
			end)
		end
		while true do
			local ct = Lighting.ClockTime
			local night = ct < 6.6 or ct > 17.8
			if night ~= was or fresh then
				was, fresh = night, false
				for _, l in ipairs(CollectionService:GetTagged("BcnNight")) do
					l.Enabled = night
				end
				-- statues that glow white at night (Christ the Redeemer in Rio)
				for _, p in ipairs(CollectionService:GetTagged("NightGlow")) do
					if p:GetAttribute("DayColor") == nil then
						p:SetAttribute("DayColor", p.Color)
						p:SetAttribute("DayMat", p.Material.Name)
					end
					if night then
						p.Material = Enum.Material.Neon
						p.Color = p:GetAttribute("NightColor") or C(205, 220, 255)
					else
						p.Material = Enum.Material[p:GetAttribute("DayMat")] or Enum.Material.Limestone
						p.Color = p:GetAttribute("DayColor")
					end
				end
			end
			task.wait(3)
		end
	end)
end

return BFX
