--!nocheck
-- CityLife (ModuleScript, runs on each player's computer)
--   • 🌍🌙 you only see the place you're in: the other cities and the Moon are hidden on your screen
--   • 🛬 after a flight you walk down the plane's stairs, through arrivals and out of the terminal
--   • 🦈🐠 sea life: sharks, fish shoals, sea turtles and jellyfish swim around you in the open sea
--   • ✈️ airliners land and take off on the big runway of the airport in your city
--   • 🚨 road accidents: the cars smoke and burn, then a fire truck and a police car race in and clear it up
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local RS = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local V = Vector3.new
local C = Color3.fromRGB
local CL = {}
local gui = nil
local skipSea = function()
	return false
end

local terrainParams = RaycastParams.new()
terrainParams.FilterType = Enum.RaycastFilterType.Include
terrainParams.FilterDescendantsInstances = { workspace.Terrain }
terrainParams.IgnoreWater = false
local bedParams = RaycastParams.new()
bedParams.FilterType = Enum.RaycastFilterType.Include
bedParams.FilterDescendantsInstances = { workspace.Terrain }
bedParams.IgnoreWater = true

local function myRoot()
	local ch = player.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

local function part(parent, size, cf, color, mat, extra)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	if extra then
		for k, v in pairs(extra) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end
local function oval(parent, size, cf, color, mat, extra)
	local p = part(parent, size, cf, color, mat, extra)
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	return p
end
local function wedgeP(parent, size, cf, color)
	local p = Instance.new("WedgePart")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end
local function fade(model, to, secs)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			if secs and secs > 0 then
				TweenService:Create(p, TweenInfo.new(secs), { LocalTransparencyModifier = to }):Play()
			else
				p.LocalTransparencyModifier = to
			end
		end
	end
end
local function sound(id, parent, vol, looped)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol or 0.5
	s.Looped = looped or false
	s.RollOffMaxDistance = 400
	s.Parent = parent
	return s
end

-- small message banner at the top of the screen
local function toast(text, color)
	if not gui then
		return
	end
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Position = UDim2.new(0.5, 0, 0, 150)
	l.Size = UDim2.fromOffset(560, 44)
	l.BackgroundColor3 = C(20, 20, 30)
	l.BackgroundTransparency = 0.25
	l.TextColor3 = color or C(255, 255, 255)
	l.Font = Enum.Font.FredokaOne
	l.TextSize = 22
	l.Text = text
	l.TextWrapped = true
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 12)
	cr.Parent = l
	l.Parent = gui
	task.delay(5, function()
		TweenService:Create(l, TweenInfo.new(0.6), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		task.wait(0.7)
		l:Destroy()
	end)
end

------------------------------------------------------------------
-- 🌍🌙 hide the places you are not in (the Moon from the cities, the cities from the Moon)
------------------------------------------------------------------
local stash = nil
local hidden = {}
-- every city is far apart, but you could still see the tall towers of the others across the sea: only show the one you're in
local ZONE_IDS = {
	home = true, spain = true, usa = true, japan = true, france = true, dubai = true, brazil = true,
	london = true, egypt = true, india = true, delhi = true, saudi = true, space = true, china = true, australia = true, singapore = true, thailand = true, kenya = true, mexico = true, italy = true, korea = true, kolkata = true,
}
-- where each city is (the Moon is far away up in the sky and is never "flown into")
local ZONE_AT = {
	home = { 0, 0 }, spain = { 3000, 0 }, usa = { -3000, 0 }, japan = { 0, 3000 }, france = { 0, -3000 }, dubai = { 3000, 3000 },
	brazil = { -3000, 3000 }, london = { 3000, -3000 }, egypt = { -3000, -3000 }, india = { 6000, 0 }, delhi = { 6000, 3000 },
	saudi = { 6000, -3000 }, china = { -6000, 0 }, australia = { -6000, 3000 }, singapore = { -6000, -3000 }, thailand = { 0, 6000 }, kenya = { 3000, 6000 }, mexico = { -3000, 6000 }, italy = { 6000, 6000 }, korea = { -6000, 6000 }, kolkata = { 6000, -6000 },
}
local viewZoneId = nil
local lastZoneSeen, zoneChangedAt = nil, 0
-- the city you can SEE: normally the one you are in, but when you fly a private jet over another city,
-- that city appears (and the one you left disappears) — so the view is always right
local function viewZone()
	local zone = player:GetAttribute("Zone")
	local cam = workspace.CurrentCamera
	local p = cam and cam.CFrame.Position
	if zone ~= lastZoneSeen then
		-- you just travelled: show the city you arrive in straight away (the camera may still be on its way)
		lastZoneSeen, zoneChangedAt, viewZoneId = zone, os.clock(), nil
	end
	-- only while flying (a private jet or another flying vehicle): on foot or by taxi you always see your own city
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local flying = seat and seat:GetAttribute("Flying") == true
	if not flying or zone == nil or zone == "space" or not ZONE_AT[zone] or not p or os.clock() - zoneChangedAt < 6 then
		viewZoneId = nil
		return zone
	end
	local function dist(id)
		-- (the Amazon rainforest belongs to Rio even though it lies far out west of the city)
		if id == "brazil" and p.X > -5800 and p.X < -4400 and p.Z > 2550 and p.Z < 3450 then
			return 0
		end
		local o = ZONE_AT[id]
		return math.max(math.abs(p.X - o[1]), math.abs(p.Z - o[2]))
	end
	-- stay with the city you are seeing until you are well inside another one (no flicker at the border)
	if viewZoneId and ZONE_AT[viewZoneId] and dist(viewZoneId) < 1560 then
		return viewZoneId
	end
	local best, bd = zone, dist(zone)
	if bd >= 1450 then
		for id in pairs(ZONE_AT) do
			local d = dist(id)
			if d < bd then
				best, bd = id, d
			end
		end
	end
	if bd < 1450 then
		viewZoneId = best
		return best
	end
	viewZoneId = nil
	return zone
end

local function cull()
	local world = workspace:FindFirstChild("World")
	local zone = viewZone()
	if not (world and zone) then
		return
	end
	if not stash then
		stash = Instance.new("Folder")
		stash.Name = "HiddenPlaces"
		stash.Parent = RS
	end
	-- first bring back the city you just arrived in (so the Moon / planet bits below can find their parent)
	for f in pairs(hidden) do
		local home = f:GetAttribute("HomeParent")
		if f.Parent == stash and f.Name == zone and (home == "world" or home == "workspace") then
			f.Parent = home == "workspace" and workspace or world
			hidden[f] = nil
		end
	end
	local inSpace = zone == "space"
	local planet = inSpace and (player:GetAttribute("Planet") or "moon") or nil
	-- everything that should be out of sight right now
	local want = {}
	for _, f in ipairs(world:GetChildren()) do
		if f:IsA("Folder") and ZONE_IDS[f.Name] and f.Name ~= zone then
			want[f] = true
		end
	end
	if inSpace then
		want[workspace:FindFirstChild("Traffic") or false] = true
		-- the Moon, Mars and Jupiter all live in the "space" folder: only show the one you are on
		local sp = world:FindFirstChild("space")
		if sp then
			local planets = sp:FindFirstChild("Planets")
			for _, c in ipairs(sp:GetChildren()) do
				if c ~= planets and planet ~= "moon" then
					want[c] = true -- the Moon base, its craters and its big Earth in the sky
				end
			end
			if planets then
				for _, c in ipairs(planets:GetChildren()) do
					if c:IsA("Folder") and (c.Name == "Mars" or c.Name == "Jupiter") then
						if string.lower(c.Name) ~= planet then
							want[c] = true
						end
					elseif planet ~= "moon" then
						want[c] = true -- the Moon's rocket kiosks
					end
				end
			end
		end
		if planet ~= "moon" then
			want[world:FindFirstChild("People") or false] = true
		end
	else
		-- traffic cars of the other cities (each car knows its city)
		local traffic = workspace:FindFirstChild("Traffic") or stash:FindFirstChild("Traffic") -- (still put away if you just came back from space)
		if traffic then
			for _, car in ipairs(traffic:GetChildren()) do
				local cz = car:GetAttribute("Zone")
				if cz and cz ~= zone then
					want[car] = true
				end
			end
		end
	end
	-- the people of the other cities: no need to draw and animate them
	-- (People may still be put away if you just came back from Mars or Jupiter: it comes back below)
	local people = world:FindFirstChild("People") or (not (inSpace and planet ~= "moon") and stash:FindFirstChild("People"))
	if people then
		for _, c in ipairs(people:GetChildren()) do
			local pz = c:GetAttribute("Zone")
			if pz and pz ~= zone then
				want[c] = true
			end
		end
	end
	-- things already put away stay put away while they should still be hidden
	-- (without this, everything hidden came back every 3 seconds and was hidden again: big lag!)
	for f in pairs(hidden) do
		local home = f:GetAttribute("HomeParent")
		local keep = false
		if home == "world" then
			if ZONE_IDS[f.Name] then
				keep = f.Name ~= zone
			elseif f.Name == "People" then
				keep = inSpace and planet ~= "moon"
			end
		elseif home == "workspace" then
			keep = f.Name == "Traffic" and inSpace
		elseif home == "space" then
			keep = not inSpace or planet ~= "moon"
		elseif home == "planets" then
			if f.Name == "Mars" or f.Name == "Jupiter" then
				keep = not inSpace or string.lower(f.Name) ~= planet
			else
				keep = not inSpace or planet ~= "moon"
			end
		elseif home == "people" or home == "traffic" then
			keep = f:GetAttribute("Zone") ~= zone
		end
		if keep then
			want[f] = true
		end
	end
	want[false] = nil
	-- bring back what should be seen again (twice: a folder may come back first, then what goes inside it)
	for _ = 1, 2 do
	for f in pairs(hidden) do
		if not want[f] then
			local home = f:GetAttribute("HomeParent")
			local parent = nil
			if home == "workspace" then
				parent = workspace
			elseif home == "space" then
				parent = world:FindFirstChild("space")
			elseif home == "planets" then
				local sp = world:FindFirstChild("space")
				parent = sp and sp:FindFirstChild("Planets")
			elseif home == "people" then
				parent = world:FindFirstChild("People")
			elseif home == "traffic" then
				parent = workspace:FindFirstChild("Traffic")
			else
				parent = world
			end
			if parent then
				f.Parent = parent
				hidden[f] = nil
			end
		end
	end
	end
	for f in pairs(want) do
		if f.Parent and f.Parent ~= stash then
			local home = "world"
			if f.Parent == workspace then
				home = "workspace"
			elseif f.Parent.Name == "space" and f.Parent.Parent == world then
				home = "space"
			elseif f.Parent.Name == "Planets" then
				home = "planets"
			elseif f.Parent.Name == "People" then -- (People may already be put away in this same pass)
				home = "people"
			elseif f.Parent.Name == "Traffic" then
				home = "traffic"
			end
			f:SetAttribute("HomeParent", home)
			f.Parent = stash
			hidden[f] = true
		end
	end
end

------------------------------------------------------------------
-- 🦈🐠 SEA LIFE
------------------------------------------------------------------
local seaFolder = nil
local creatures = {}
local MAX_CREATURES = 16
local sharkToldAt = -999

local function makeShark()
	local m = Instance.new("Model")
	m.Name = "Shark"
	local grey, belly, dark = C(105, 118, 130), C(225, 228, 232), C(70, 80, 90)
	local s = math.random(85, 125) / 100
	local function P(size, pos, rot, color, kind)
		local cf = CFrame.new(pos * s) * (rot or CFrame.new())
		if kind == "oval" then
			return oval(m, size * s, cf, color)
		elseif kind == "wedge" then
			return wedgeP(m, size * s, cf, color)
		end
		return part(m, size * s, cf, color)
	end
	P(V(2.5, 2.3, 11), V(0, 0, 0), nil, grey, "oval")
	P(V(2.1, 1.3, 8.6), V(0, -0.55, -0.6), nil, belly, "oval")
	P(V(1.4, 1.2, 3.2), V(0, -0.1, -4.6), nil, grey, "oval") -- snout
	P(V(0.25, 2.7, 2.4), V(0, 2.2, 0.4), nil, dark, "wedge") -- dorsal fin
	P(V(0.2, 2.8, 1.1), V(0, 1.0, 6.2), CFrame.Angles(math.rad(-38), 0, 0), dark) -- tail (upper)
	P(V(0.2, 1.8, 0.9), V(0, -0.7, 5.9), CFrame.Angles(math.rad(40), 0, 0), dark)
	for _, sx in ipairs({ -1, 1 }) do
		P(V(2.6, 0.15, 1.3), V(sx * 1.8, -0.75, -1.1), CFrame.Angles(0, math.rad(sx * 25), math.rad(-sx * 22)), grey)
		P(V(0.2, 0.25, 0.25), V(sx * 0.75, 0.25, -4.4), nil, C(10, 10, 12), "oval") -- eyes
		for g = 0, 2 do
			P(V(0.05, 0.9, 0.08), V(sx * 1.2, -0.1, -2.6 + g * 0.35), nil, dark) -- gills
		end
	end
	P(V(1.0, 0.12, 0.6), V(0, -0.75, -4.4), nil, C(60, 40, 45)) -- mouth
	return m, 7 + math.random() * 3
end

local FISH_COLORS = { C(255, 210, 40), C(40, 140, 255), C(255, 120, 30), C(200, 210, 220), C(240, 80, 150), C(60, 220, 200) }
local function makeShoal()
	local m = Instance.new("Model")
	m.Name = "FishShoal"
	local col = FISH_COLORS[math.random(#FISH_COLORS)]
	local stripe = math.random() < 0.5 and C(20, 30, 60) or C(255, 255, 255)
	for _ = 1, math.random(9, 14) do
		local o = V((math.random() - 0.5) * 6, (math.random() - 0.5) * 3, (math.random() - 0.5) * 7)
		local sz = math.random(80, 130) / 100
		oval(m, V(0.35, 0.8, 1.5) * sz, CFrame.new(o), col)
		part(m, V(0.37, 0.8, 0.12) * sz, CFrame.new(o + V(0, 0, -0.1 * sz)), stripe)
		wedgeP(m, V(0.08, 0.7, 0.5) * sz, CFrame.new(o + V(0, 0, 0.9 * sz)), col:Lerp(C(0, 0, 0), 0.2))
	end
	return m, 4 + math.random() * 2
end

local function makeTurtle()
	local m = Instance.new("Model")
	m.Name = "SeaTurtle"
	local shell, skin = C(95, 80, 45), C(120, 140, 90)
	oval(m, V(3.2, 1.2, 3.8), CFrame.new(0, 0.2, 0), shell)
	oval(m, V(2.8, 0.6, 3.4), CFrame.new(0, -0.25, 0), C(210, 195, 150))
	for i = 0, 4 do
		oval(m, V(0.9, 0.35, 0.9), CFrame.new((i % 2 - 0.5) * 1.0, 0.75, -1.2 + i * 0.6), shell:Lerp(C(0, 0, 0), 0.25))
	end
	oval(m, V(0.9, 0.8, 1.2), CFrame.new(0, 0.1, -2.4), skin)
	for _, sx in ipairs({ -1, 1 }) do
		part(m, V(2.2, 0.15, 0.8), CFrame.new(sx * 1.9, -0.1, -0.9) * CFrame.Angles(0, math.rad(sx * 30), 0), skin)
		part(m, V(1.0, 0.15, 0.6), CFrame.new(sx * 1.2, -0.1, 1.7) * CFrame.Angles(0, math.rad(-sx * 30), 0), skin)
		oval(m, V(0.15, 0.15, 0.15), CFrame.new(sx * 0.35, 0.3, -2.85), C(10, 10, 10))
	end
	return m, 2.5
end

local function makeJelly()
	local m = Instance.new("Model")
	m.Name = "Jellyfish"
	local col = math.random() < 0.5 and C(255, 150, 220) or C(170, 200, 255)
	oval(m, V(2.2, 1.6, 2.2), CFrame.new(0, 0, 0), col, Enum.Material.Neon, { Transparency = 0.45 })
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		part(m, V(0.08, 2.6, 0.08), CFrame.new(math.cos(a) * 0.6, -1.6, math.sin(a) * 0.6), col, Enum.Material.Neon, { Transparency = 0.5 })
	end
	return m, 0.8
end

-- how deep is the water here? returns surfaceY, bedY (or nil if it is not water)
local function waterColumn(x, z, nearY)
	local top = workspace:Raycast(V(x, nearY + 80, z), V(0, -200, 0), terrainParams)
	if not (top and top.Material == Enum.Material.Water) then
		return nil
	end
	local bed = workspace:Raycast(top.Position + V(0, -0.5, 0), V(0, -120, 0), bedParams)
	return top.Position.Y, bed and bed.Position.Y or (top.Position.Y - 60)
end

local function spawnCreature(root)
	local a = math.random() * math.pi * 2
	local d = math.random(45, 160)
	local x, z = root.Position.X + math.cos(a) * d, root.Position.Z + math.sin(a) * d
	local surf, bed = waterColumn(x, z, root.Position.Y)
	if not surf or surf - bed < 7 then
		return
	end
	-- only out in the open sea (not in pools or fountains): water all around
	for _, off in ipairs({ V(30, 0, 0), V(-30, 0, 0), V(0, 0, 30), V(0, 0, -30) }) do
		local s2, b2 = waterColumn(x + off.X, z + off.Z, root.Position.Y)
		if not s2 or s2 - b2 < 5 then
			return
		end
	end
	local depth = surf - bed
	local r = math.random()
	local kind
	local zoneId = player:GetAttribute("Zone")
	if zoneId == "india" or zoneId == "delhi" or zoneId == "kolkata" or zoneId == "china" or zoneId == "egypt" then
		-- rivers (Yamuna, Yellow River, Nile): fish and softshell river turtles, no sharks or jellyfish
		kind = r < 0.75 and "shoal" or "turtle"
	elseif zoneId == "london" then
		kind = "shoal" -- the Thames: just fish
	elseif r < 0.45 then
		kind = "shoal"
	elseif r < 0.72 and depth >= 12 then
		kind = "shark"
	elseif r < 0.85 then
		kind = "turtle"
	else
		kind = "jelly"
	end
	local m, speed
	if kind == "shark" then
		m, speed = makeShark()
	elseif kind == "shoal" then
		m, speed = makeShoal()
	elseif kind == "turtle" then
		m, speed = makeTurtle()
	else
		m, speed = makeJelly()
	end
	local y
	if kind == "shark" then
		y = surf - math.random(25, 55) / 10
	elseif kind == "jelly" then
		y = surf - math.random(15, 40) / 10
	else
		y = math.max(bed + 2.5, surf - math.random(25, math.max(26, math.floor(depth * 10 - 25))) / 10)
	end
	m.Parent = seaFolder
	local c = {
		model = m, kind = kind, pos = V(x, y, z), yaw = math.random() * math.pi * 2, speed = speed, turn = 0,
		surf = surf, bed = bed, probeT = 0, phase = math.random() * 6, fin = kind == "shark" and math.random() < 0.5,
	}
	fade(m, 1)
	fade(m, 0, 1.5)
	table.insert(creatures, c)
end

local function seaStep(dt)
	local zone = player:GetAttribute("Zone")
	local root = myRoot()
	local off = not root or zone == "space" or zone == nil or skipSea()
	local now = os.clock()
	for i = #creatures, 1, -1 do
		local c = creatures[i]
		if off or (c.pos - root.Position).Magnitude > 260 then
			c.model:Destroy()
			table.remove(creatures, i)
		end
	end
	if off then
		return
	end
	for _, c in ipairs(creatures) do
		local dir = V(math.sin(c.yaw), 0, math.cos(c.yaw)) * -1
		c.probeT -= dt
		if c.probeT <= 0 then
			c.probeT = 0.6
			local ahead = c.pos + dir * 14
			local s2, b2 = waterColumn(ahead.X, ahead.Z, c.surf)
			if not s2 or s2 - b2 < 4 then
				c.turn = (c.turn >= 0 and 1 or -1) * 1.6 -- land ahead: turn away
				c.turnFor = 1.8
			elseif not c.turnFor or c.turnFor <= 0 then
				c.turn = (math.random() - 0.5) * 0.5
			end
			if s2 then
				c.bed = math.min(c.bed, b2)
			end
			-- a shark sometimes comes up so its fin cuts through the surface
			if c.kind == "shark" and math.random() < 0.08 then
				c.fin = not c.fin
			end
		end
		if c.turnFor then
			c.turnFor -= dt
		end
		c.yaw += c.turn * dt
		dir = V(math.sin(c.yaw), 0, math.cos(c.yaw)) * -1
		local targetY = c.pos.Y
		if c.kind == "shark" then
			targetY = c.fin and (c.surf - 1.6) or (c.surf - 5)
		end
		targetY = math.clamp(targetY, c.bed + 2, c.surf - 1)
		local y = c.pos.Y + (targetY - c.pos.Y) * math.min(1, dt * 0.6)
		local sp = c.speed
		if c.kind == "jelly" then
			y = y + math.sin(now * 1.2 + c.phase) * 0.6 * dt
		end
		c.pos = V(c.pos.X, y, c.pos.Z) + dir * sp * dt
		local wig = math.sin(now * (c.kind == "shark" and 3.5 or 7) + c.phase) * (c.kind == "shark" and 0.1 or 0.15)
		local cf = CFrame.new(c.pos) * CFrame.Angles(0, c.yaw + wig, 0)
		if c.kind == "jelly" then
			cf = CFrame.new(c.pos) * CFrame.Angles(0, now * 0.3 + c.phase, 0)
		end
		c.model:PivotTo(cf)
		if c.kind == "shark" and now - sharkToldAt > 90 and (c.pos - root.Position).Magnitude < 45 then
			sharkToldAt = now
			toast("🦈 A shark is swimming near you! (Don't worry — it's not hungry.)", C(160, 220, 255))
		end
	end
end

------------------------------------------------------------------
-- ✈️ FLIGHTS on the big runway
------------------------------------------------------------------
local flight = nil
local nextFlight = os.clock() + 8
local landingNext = math.random() < 0.5
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }

local function myRunway()
	local world = workspace:FindFirstChild("World")
	local zone = player:GetAttribute("Zone")
	local zf = world and zone and world:FindFirstChild(zone)
	local big = zf and zf:FindFirstChild("BigAirport")
	local rw = big and big:FindFirstChild("Runway")
	if rw and rw:GetAttribute("A") and rw:GetAttribute("B") then
		return rw:GetAttribute("A"), rw:GetAttribute("B")
	end
	return nil
end

local function endFlight()
	if flight then
		local m = flight.model
		fade(m, 1, 1.2)
		task.delay(1.3, function()
			m:Destroy()
		end)
		flight = nil
	end
end

local function startFlight(A, B)
	local kit = RS:FindFirstChild("AirportKit")
	local list = kit and kit:GetChildren()
	if not list or #list == 0 then
		return
	end
	local m = list[math.random(#list)]:Clone()
	local from, to = A, B
	if math.random() < 0.5 then
		from, to = B, A
	end
	local d = (to - from).Unit
	local len = (to - from).Magnitude
	m.Parent = workspace
	local snd = sound("rbxassetid://9039691282", nil, 0.9, true)
	snd.PlaybackSpeed = 0.45
	snd.RollOffMaxDistance = 900
	snd.RollOffMinDistance = 60
	local holder = m:FindFirstChildWhichIsA("BasePart")
	snd.Parent = holder
	snd:Play()
	local f = { model = m, from = from, d = d, len = len, t = 0, landing = landingNext, sound = snd }
	if f.landing then
		-- coming in from far away on a gentle slope, touching down near the start of the runway
		f.pos = from - d * 1500 + V(0, 260, 0)
		f.v = 75
		f.phase = "approach"
	else
		f.pos = from
		f.v = 0
		f.phase = "roll"
		fade(m, 1)
		fade(m, 0, 1.2)
	end
	landingNext = not landingNext
	flight = f
end

local function flightStep(dt)
	local A, B = myRunway()
	local root = myRoot()
	if not (A and root) then
		endFlight()
		return
	end
	local near = (root.Position - (A + B) / 2).Magnitude < 2200
	if not flight then
		if near and os.clock() > nextFlight then
			startFlight(A, B)
		end
		return
	end
	if not near then
		endFlight()
		nextFlight = os.clock() + 5
		return
	end
	local f = flight
	f.t += dt
	local pitch = 0
	local up = V(0, 1, 0)
	if f.phase == "roll" then
		-- take-off run: speed up, lift the nose, climb away
		f.v = math.min(f.v + 11 * dt, 95)
		f.pos += f.d * f.v * dt
		local along = (f.pos - f.from):Dot(f.d)
		if along > f.len * 0.6 then
			f.phase = "climb"
		end
		f.sound.PlaybackSpeed = 0.45 + f.v / 160
	elseif f.phase == "climb" then
		f.v = math.min(f.v + 6 * dt, 110)
		f.climb = math.min((f.climb or 0) + dt * 0.25, 0.22)
		f.pos += (f.d + up * f.climb).Unit * f.v * dt
		pitch = f.climb * 0.9
		if (f.pos - f.from).Magnitude > 2000 then
			endFlight()
			nextFlight = os.clock() + math.random(15, 30)
			return
		end
	elseif f.phase == "approach" then
		local touch = f.from + f.d * 70
		local to = touch - f.pos
		f.v = math.max(55, f.v - 2 * dt)
		f.pos += to.Unit * math.min(f.v * dt, to.Magnitude)
		pitch = 0.05
		if to.Magnitude < 1 then
			f.phase = "rollout"
			f.pos = touch
			-- touchdown puff of tyre smoke
			local puff = part(workspace, V(1, 1, 1), CFrame.new(touch), C(255, 255, 255), nil, { Transparency = 1 })
			local e = Instance.new("ParticleEmitter")
			e.Texture = "rbxasset://textures/particles/smoke_main.dds"
			e.Color = ColorSequence.new(C(230, 230, 230))
			e.Size = NumberSequence.new(2, 6)
			e.Transparency = NumberSequence.new(0.3, 1)
			e.Lifetime = NumberRange.new(1, 2)
			e.Speed = NumberRange.new(2, 5)
			e.Rate = 0
			e.Parent = puff
			e:Emit(25)
			task.delay(3, function()
				puff:Destroy()
			end)
		end
	elseif f.phase == "rollout" then
		f.v = math.max(8, f.v - 9 * dt)
		f.pos += f.d * f.v * dt
		f.sound.PlaybackSpeed = 0.4 + f.v / 200
		if (f.pos - f.from):Dot(f.d) > f.len * 0.85 then
			endFlight()
			nextFlight = os.clock() + math.random(15, 30)
			return
		end
	end
	local cf = CFrame.lookAt(f.pos, f.pos + f.d) * CFrame.Angles(pitch, 0, 0)
	f.model:PivotTo(cf)
end

------------------------------------------------------------------
-- 🚨 ROAD ACCIDENTS: fire, smoke, then the fire truck and police arrive
------------------------------------------------------------------
local crash = nil
local emergencyPositions = {}

function CL.crashBusy()
	return crash ~= nil
end

-- traffic stops for the fire truck and the police car
function CL.obstacles()
	return emergencyPositions
end

local function fxPart(pos)
	return part(workspace, V(1, 1, 1), CFrame.new(pos), C(255, 255, 255), nil, { Transparency = 1 })
end

local function groundAt(p)
	local hit = workspace:Raycast(p + V(0, 8, 0), V(0, -20, 0), groundParams)
	return hit and hit.Position.Y or p.Y
end

local function driveVehicle(v, dt)
	-- v = { model, a, dir, s, stopAt, speed }
	local togo = v.stopAt - v.s
	local want = togo > 0.2 and math.min(v.max, math.max(4, togo * 1.4)) or 0
	v.speed += (want - v.speed) * math.min(1, dt * 2)
	v.s += math.min(v.speed * dt, math.max(togo, 0) + (v.leaving and 999 or 0))
	local p = v.a + v.dir * v.s
	v.gT = (v.gT or 0) - dt
	if v.gT <= 0 then
		v.gT = 0.3
		v.gy = groundAt(p)
	end
	p = V(p.X, (v.gy or p.Y) + 0.1, p.Z)
	v.model:PivotTo(CFrame.lookAt(p, p + v.dir))
	return p, togo <= 0.3
end

local function flashLights(model, t)
	local on = math.floor(t * 6) % 2 == 0
	for _, p in ipairs(model:GetDescendants()) do
		if p.Name == "LightRed" then
			p.Color = on and C(255, 30, 30) or C(80, 10, 10)
		elseif p.Name == "LightBlue" then
			p.Color = on and C(20, 20, 60) or C(30, 80, 255)
		end
	end
end

local function sirenSound(parent)
	local s = sound("rbxasset://sounds/electronicpingshort.wav", parent, 0.35, true)
	s.RollOffMaxDistance = 300
	s:Play()
	return s
end

-- info = { cars = { modelA, modelB }, at = impact point, dir = lane direction, road = { a = Vector3, dir = Vector3 } (the lane the rescue comes along), done = function }
function CL.startCrash(info)
	if crash then
		return false
	end
	local folder = Instance.new("Folder")
	folder.Name = "Accident"
	folder.Parent = workspace
	local c = { info = info, t = 0, folder = folder, fires = {}, smokes = {}, lights = {}, vehicles = {}, stage = "smoke" }
	crash = c
	-- the bang: sparks, broken glass, a crunch
	local bang = fxPart(info.at + V(0, 2, 0))
	bang.Parent = folder
	local sp = Instance.new("ParticleEmitter")
	sp.Color = ColorSequence.new(C(255, 200, 80))
	sp.LightEmission = 1
	sp.Size = NumberSequence.new(0.4, 0)
	sp.Lifetime = NumberRange.new(0.3, 0.8)
	sp.Speed = NumberRange.new(15, 30)
	sp.SpreadAngle = Vector2.new(180, 180)
	sp.Acceleration = V(0, -60, 0)
	sp.Rate = 0
	sp.Parent = bang
	sp:Emit(60)
	local glass = sp:Clone()
	glass.Color = ColorSequence.new(C(200, 230, 255))
	glass.Size = NumberSequence.new(0.25, 0.1)
	glass.Parent = bang
	glass:Emit(40)
	local crunch = sound("rbxasset://sounds/collide.wav", bang, 1)
	crunch.PlaybackSpeed = 0.55
	crunch:Play()
	local thud = sound("rbxasset://sounds/action_jump_land.mp3", bang, 1)
	thud.PlaybackSpeed = 0.5
	thud:Play()
	-- smoke from both cars straight away, fire a moment later
	local spots = {}
	for i, car in ipairs(info.cars) do
		local cf = car:GetPivot()
		local spot = i == 1 and cf * CFrame.new(0, 2.5, 4) or cf * CFrame.new(0, 2.5, -4) -- back of the front car, bonnet of the one behind
		table.insert(spots, spot.Position)
	end
	if info.extraSpot then
		table.insert(spots, info.extraSpot) -- where your own car hit it
	end
	for _, spotPos in ipairs(spots) do
		local p = fxPart(spotPos)
		p.Parent = folder
		local smoke = Instance.new("Smoke")
		smoke.Color = C(60, 60, 62)
		smoke.Opacity = 0.35
		smoke.RiseVelocity = 6
		smoke.Size = 4
		smoke.Parent = p
		table.insert(c.smokes, smoke)
		local fire = Instance.new("Fire")
		fire.Enabled = false
		fire.Size = 7
		fire.Heat = 14
		fire.Parent = p
		table.insert(c.fires, fire)
		local light = Instance.new("PointLight")
		light.Color = C(255, 140, 40)
		light.Range = 22
		light.Brightness = 0
		light.Parent = p
		table.insert(c.lights, light)
	end
	toast(info.byPlayer and "💥 CRASH! You hit a car — 🚒 fire truck and 🚓 police are on the way!" or "💥 CRASH! Two cars hit each other — 🚒 fire truck and 🚓 police are on the way!", C(255, 200, 120))
	return true
end

local function spawnRescue(kind, startS, stopS, road)
	local kit = RS:FindFirstChild("EmergencyKit")
	local tpl = kit and kit:FindFirstChild(kind)
	if not tpl then
		return nil
	end
	local m = tpl:Clone()
	m.Parent = crash.folder
	local v = { model = m, a = road.a, dir = road.dir, s = startS, stopAt = stopS, speed = 30, max = kind == "FireTruck" and 34 or 42 }
	fade(m, 1)
	fade(m, 0, 1)
	local root = m:FindFirstChildWhichIsA("BasePart")
	v.siren = sirenSound(root)
	v.sirenT = 0
	table.insert(crash.vehicles, v)
	return v
end

local function crashStep(dt)
	local c = crash
	if not c then
		emergencyPositions = {}
		return
	end
	local zone = player:GetAttribute("Zone")
	if zone ~= c.zone and c.zone ~= nil then
		-- you left the city: tidy everything away at once
		c.folder:Destroy()
		crash = nil
		emergencyPositions = {}
		pcall(c.info.done)
		return
	end
	c.zone = c.zone or zone
	c.t += dt
	local t = c.t
	-- flickering fire light
	for i, l in ipairs(c.lights) do
		if c.fires[i].Enabled then
			l.Brightness = 1.6 + math.sin(t * 17 + i) * 0.5 + math.random() * 0.4
		end
	end
	if c.stage == "smoke" and t > 2.5 then
		c.stage = "fire"
		for i, f in ipairs(c.fires) do
			f.Enabled = true
			c.smokes[i].Color = C(30, 30, 32)
			c.smokes[i].Opacity = 0.55
			c.smokes[i].Size = 7
		end
	end
	if c.stage == "fire" and t > 5 then
		c.stage = "dispatch"
		local road = c.info.road
		local sCrash = (c.info.at - road.a):Dot(road.dir)
		c.sCrash = sCrash
		local s0 = math.max(0, sCrash - 230)
		c.truck = spawnRescue("FireTruck", s0, sCrash + 3, road)
		c.police = spawnRescue("Police", s0 - 45, math.max(s0 - 45, sCrash - 24), road)
	end
	-- emergency vehicles drive in with lights flashing
	local positions = {}
	for _, v in ipairs(c.vehicles) do
		local p, arrived = driveVehicle(v, dt)
		v.arrived = arrived
		flashLights(v.model, t)
		v.sirenT += dt
		if v.siren then
			v.siren.PlaybackSpeed = (math.floor(v.sirenT * 2) % 2 == 0) and 0.9 or 1.25
			if v.arrived and not v.leaving then
				v.siren.Volume = math.max(0, v.siren.Volume - dt * 0.2)
			end
		end
		table.insert(positions, p)
		table.insert(positions, p - v.dir * 8)
		table.insert(positions, p + v.dir * 8)
	end
	emergencyPositions = positions
	if c.stage == "dispatch" and c.truck and c.truck.arrived then
		c.stage = "spray"
		c.sprayT = 0
		-- the water cannon
		local nozzle = c.truck.model:FindFirstChild("Nozzle")
		local from = nozzle and nozzle.Position or (c.truck.model:GetPivot().Position + V(0, 9, 0))
		local jet = part(c.folder, V(0.5, 0.5, 0.5), CFrame.lookAt(from, c.info.at + V(0, 2, 0)), C(255, 255, 255), nil, { Transparency = 1 })
		local w = Instance.new("ParticleEmitter")
		w.Texture = "rbxasset://textures/particles/smoke_main.dds"
		w.Color = ColorSequence.new(C(210, 235, 255))
		w.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 3) })
		w.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		w.Lifetime = NumberRange.new(0.5, 0.8)
		w.Speed = NumberRange.new(30, 36)
		w.SpreadAngle = Vector2.new(4, 4)
		w.Acceleration = V(0, -25, 0)
		w.EmissionDirection = Enum.NormalId.Front
		w.Rate = 120
		w.Parent = jet
		c.jet = w
		local hiss = sound("rbxasset://sounds/impact_water.mp3", jet, 0.6, true)
		hiss.PlaybackSpeed = 0.6
		hiss:Play()
		c.hiss = hiss
	elseif c.stage == "spray" then
		c.sprayT += dt
		local k = math.clamp(1 - c.sprayT / 7, 0, 1)
		for i, f in ipairs(c.fires) do
			f.Size = math.max(1, 7 * k)
			c.lights[i].Brightness *= k
			if k <= 0 then
				f.Enabled = false
				c.lights[i].Brightness = 0
				c.smokes[i].Color = C(150, 150, 150)
				c.smokes[i].Opacity = 0.25
				c.smokes[i].Size = 3
			end
		end
		if k <= 0 then
			c.stage = "cleanup"
			c.cleanT = 0
			c.jet.Enabled = false
			c.hiss:Stop()
			toast("🚒 Fire's out! 🚓 The police are clearing the road — nobody was hurt.", C(160, 255, 160))
		end
	elseif c.stage == "cleanup" then
		c.cleanT += dt
		if c.cleanT > 6 and not c.towed then
			-- the wrecks are towed away
			c.towed = true
			for _, s in ipairs(c.smokes) do
				s.Enabled = false
			end
			for _, car in ipairs(c.info.cars) do
				fade(car, 1, 1.5)
			end
			task.delay(1.7, function()
				for _, car in ipairs(c.info.cars) do
					fade(car, 0)
				end
				pcall(c.info.done)
			end)
		end
		if c.cleanT > 9 and not c.leaving then
			c.leaving = true
			for _, v in ipairs(c.vehicles) do
				v.leaving = true
				v.stopAt = v.s + 320
			end
		end
		if c.cleanT > 20 then
			for _, v in ipairs(c.vehicles) do
				fade(v.model, 1, 1)
			end
			local f = c.folder
			task.delay(1.1, function()
				f:Destroy()
			end)
			crash = nil
			emergencyPositions = {}
		end
	end
end

------------------------------------------------------------------
-- 🛬 ARRIVAL: down the airstairs, through the arrivals hall, out to the taxis
------------------------------------------------------------------
local arriving = false
function CL.arrival(info, Action)
	if arriving or type(info) ~= "table" or type(info.path) ~= "table" then
		Action:FireServer("arrivalDone")
		return
	end
	arriving = true
	local CAS = game:GetService("ContextActionService")
	local done = false
	local controls = nil
	pcall(function()
		controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")):GetControls()
		controls:Disable()
	end)
	local holder = Instance.new("Frame")
	holder.Name = "Arrival"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 40
	holder.Parent = gui
	local function bar(top)
		local b = Instance.new("Frame")
		b.BackgroundColor3 = Color3.new(0, 0, 0)
		b.BorderSizePixel = 0
		b.AnchorPoint = Vector2.new(0, top and 1 or 0)
		b.Position = UDim2.fromScale(0, top and 0 or 1)
		b.Size = UDim2.fromScale(1, 0.11)
		b.ZIndex = 40
		b.Parent = holder
		TweenService:Create(b, TweenInfo.new(0.6, Enum.EasingStyle.Quad), { AnchorPoint = Vector2.new(0, top and 0 or 1) }):Play()
		return b
	end
	bar(true)
	local bottom = bar(false)
	local cap = Instance.new("TextLabel")
	cap.BackgroundTransparency = 1
	cap.Size = UDim2.new(0.7, 0, 0.55, 0)
	cap.Position = UDim2.fromScale(0.04, 0.22)
	cap.Font = Enum.Font.FredokaOne
	cap.TextScaled = true
	cap.TextXAlignment = Enum.TextXAlignment.Left
	cap.TextColor3 = Color3.new(1, 1, 1)
	cap.Text = "🛬 Landed in " .. tostring(info.name or "") .. " " .. tostring(info.emoji or "") .. "  •  walking to arrivals…"
	cap.ZIndex = 41
	cap.Parent = bottom
	local skip = Instance.new("TextButton")
	skip.AnchorPoint = Vector2.new(1, 0.5)
	skip.Position = UDim2.new(1, -20, 0.5, 0)
	skip.Size = UDim2.new(0, 150, 0.6, 0)
	skip.BackgroundColor3 = C(250, 200, 40)
	skip.Font = Enum.Font.FredokaOne
	skip.TextScaled = true
	skip.TextColor3 = C(20, 20, 25)
	skip.Text = "Skip ⏭ (B)"
	skip.ZIndex = 42
	skip.Parent = bottom
	local cr = Instance.new("UICorner")
	cr.CornerRadius = UDim.new(0, 10)
	cr.Parent = skip
	local function finish(walked)
		if done then
			return
		end
		done = true
		CAS:UnbindAction("ArrivalSkip")
		if not walked then
			-- skipped: a quick fade while you're moved outside
			local fade = Instance.new("Frame")
			fade.Size = UDim2.fromScale(1, 1)
			fade.BackgroundColor3 = Color3.new(0, 0, 0)
			fade.BackgroundTransparency = 1
			fade.ZIndex = 45
			fade.Parent = holder
			TweenService:Create(fade, TweenInfo.new(0.5), { BackgroundTransparency = 0 }):Play()
			task.wait(0.55)
		end
		local ch = player.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if hum then
			hum:Move(Vector3.zero) -- stops the walk (cancels MoveTo)
		end
		Action:FireServer("arrivalDone", walked == true)
		task.wait(walked and 0.1 or 0.6)
		pcall(function()
			if controls then
				controls:Enable()
			end
		end)
		for _, d in ipairs(holder:GetDescendants()) do
			if d:IsA("Frame") then
				TweenService:Create(d, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
			elseif d:IsA("TextLabel") or d:IsA("TextButton") then
				TweenService:Create(d, TweenInfo.new(0.6), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			end
		end
		task.wait(0.7)
		holder:Destroy()
		arriving = false
	end
	skip.Activated:Connect(function()
		task.spawn(finish)
	end)
	CAS:BindActionAtPriority("ArrivalSkip", function(_, state)
		if state == Enum.UserInputState.Begin then
			task.spawn(finish)
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.ButtonB, Enum.KeyCode.Space)
	-- a little "ding-dong" like an airport announcement
	local ding = Instance.new("Sound")
	ding.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	ding.Volume = 0.6
	ding.Parent = holder
	ding:Play()
	task.spawn(function()
		task.wait(0.9)
		local steps = {
			"🛬 Walking down the stairs…",
			"🧳 Into the arrivals hall…",
			"🧳 Into the arrivals hall…",
			"🚕 Out to the taxis…",
			"🚕 Out to the taxis…",
			"🚕 Out to the taxis…",
		}
		for i, p in ipairs(info.path) do
			if done then
				return
			end
			local ch = player.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			local root = myRoot()
			if not (hum and root) or typeof(p) ~= "Vector3" then
				break
			end
			cap.Text = steps[i] or cap.Text
			local target = V(p.X, root.Position.Y, p.Z)
			local flat = V(root.Position.X, 0, root.Position.Z) - V(p.X, 0, p.Z)
			local limit = os.clock() + flat.Magnitude / math.max(hum.WalkSpeed, 8) + 2.5
			hum:MoveTo(target)
			while not done and os.clock() < limit do
				local r = myRoot()
				if not r or (V(r.Position.X, 0, r.Position.Z) - V(p.X, 0, p.Z)).Magnitude < 2.5 then
					break
				end
				hum:MoveTo(target)
				task.wait(0.25)
			end
		end
		finish(true)
	end)
end

------------------------------------------------------------------
function CL.init(screenGui, skipSeaFn)
	gui = screenGui
	skipSea = skipSeaFn or skipSea
	seaFolder = Instance.new("Folder")
	seaFolder.Name = "SeaLife"
	seaFolder.Parent = workspace
	player:GetAttributeChangedSignal("Zone"):Connect(function()
		task.defer(cull)
	end)
	player:GetAttributeChangedSignal("Planet"):Connect(function()
		task.defer(cull)
	end)
	task.spawn(function()
		workspace:WaitForChild("World", 120)
		while true do
			pcall(cull)
			task.wait(3)
		end
	end)
	local spawnT = 0
	RunService.Heartbeat:Connect(function(dt)
		dt = math.min(dt, 0.1)
		spawnT -= dt
		if spawnT <= 0 then
			spawnT = 0.5
			local root = myRoot()
			if root and #creatures < MAX_CREATURES and player:GetAttribute("Zone") ~= "space" and not skipSea() then
				pcall(spawnCreature, root)
			end
		end
		local ok, err = pcall(seaStep, dt)
		if not ok then
			warn("[CityLife] sea: " .. tostring(err))
		end
		ok, err = pcall(flightStep, dt)
		if not ok then
			warn("[CityLife] flights: " .. tostring(err))
			endFlight()
		end
		ok, err = pcall(crashStep, dt)
		if not ok then
			warn("[CityLife] accident: " .. tostring(err))
			if crash then
				local c = crash
				crash = nil
				emergencyPositions = {}
				c.folder:Destroy()
				pcall(c.info.done)
			end
		end
	end)
end

return CL
