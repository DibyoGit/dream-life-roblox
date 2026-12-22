--!nocheck
-- Scenery (ModuleScript)
-- Living seas: ships sail slowly back and forth far out at sea (with a foghorn now and then),
-- and foam lines roll up the beaches. Everything runs only on your own screen, only in your city.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local Scenery = {}

local HORN = "rbxassetid://9040286658"

function Scenery.init()
	local ships, surfs = {}, {}
	local known = {}
	local function scan()
		local world = workspace:FindFirstChild("World")
		if not world then
			return
		end
		-- (the server tags these folders: much faster than searching every part of the world)
		local CS = game:GetService("CollectionService")
		local all = CS:GetTagged("Scan_SeaShips")
		for _, d in ipairs(CS:GetTagged("Scan_Surf")) do
			table.insert(all, d)
		end
		for _, f in ipairs(all) do
			if f:IsA("Folder") and not known[f] then
				if f.Name == "SeaShips" then
					known[f] = true
					for _, m in ipairs(f:GetChildren()) do
						local a, b = m:GetAttribute("A"), m:GetAttribute("B")
						if m:IsA("Model") and a and b then
							local horn = Instance.new("Sound")
							horn.SoundId = HORN
							horn.Volume = 0.7
							horn.RollOffMinDistance = 80
							horn.RollOffMaxDistance = 900
							horn.Parent = m:FindFirstChildWhichIsA("BasePart")
							table.insert(ships, {
								model = m, a = a, b = b, len = (b - a).Magnitude, speed = m:GetAttribute("Speed") or 5,
								offset = m:GetAttribute("Offset") or 0, zone = m:GetAttribute("Zone"), horn = horn,
								nextHorn = os.clock() + math.random(20, 90), phase = math.random() * 6,
								big = m.Name == "CargoShip" or m.Name == "CruiseShip",
							})
						end
					end
				elseif f.Name == "Surf" then
					known[f] = true
					local list = { zone = f:GetAttribute("Zone"), parts = {}, base = {}, dir = {}, phase = {} }
					for _, p in ipairs(f:GetChildren()) do
						if p:IsA("BasePart") and p:GetAttribute("Base") then
							table.insert(list.parts, p)
							table.insert(list.base, p:GetAttribute("Base"))
							table.insert(list.dir, p:GetAttribute("Dir") or Vector3.new(-1, 0, 0))
							table.insert(list.phase, p:GetAttribute("Phase") or 0)
						end
					end
					table.insert(surfs, list)
				end
			end
		end
	end
	-- the world is built by the server while you join: keep looking for new ships / beaches for a few minutes
	task.spawn(function()
		for _ = 1, 20 do
			task.wait(15)
			scan()
		end
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 1 / 30 then
			return
		end
		acc = 0
		local zone = player:GetAttribute("Zone")
		local t = os.clock()
		local cam = workspace.CurrentCamera
		local camPos = cam and cam.CFrame.Position or Vector3.zero
		for _, s in ipairs(ships) do
			if s.zone == zone and s.model.Parent then
				local d = (t * s.speed + s.offset) % (2 * s.len)
				local forward = d < s.len
				local u = forward and d or (2 * s.len - d)
				local pos = s.a + (s.b - s.a) * (u / s.len)
				local look = forward and (s.b - s.a) or (s.a - s.b)
				local bob = math.sin(t * 0.7 + s.phase) * (s.big and 0.15 or 0.35)
				local roll = math.sin(t * 0.55 + s.phase) * (s.big and 0.008 or 0.05)
				local pitch = math.sin(t * 0.8 + s.phase * 2) * (s.big and 0.004 or 0.03)
				s.model:PivotTo(CFrame.lookAt(pos, pos + look) * CFrame.new(0, bob, 0) * CFrame.Angles(pitch, 0, roll))
				if t > s.nextHorn and s.big then
					s.nextHorn = t + math.random(60, 150)
					if (pos - camPos).Magnitude < 900 and s.horn.Parent then
						s.horn:Play()
					end
				end
			end
		end
		for _, l in ipairs(surfs) do
			if l.zone == zone and #l.parts > 0 and (l.base[1].Position - camPos).Magnitude < 1400 then
				local cfs = table.create(#l.parts)
				for i, p in ipairs(l.parts) do
					-- each foam line rolls up the sand, slows down and fades away, then starts again
					local u = ((t + l.phase[i]) % 7) / 7
					local push = math.sin(u * math.pi * 0.5) * 9
					cfs[i] = l.base[i] + l.dir[i] * push
					p.Transparency = 0.25 + 0.75 * u ^ 1.5
				end
				workspace:BulkMoveTo(l.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end
	end)
end

return Scenery
