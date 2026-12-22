--!nocheck
-- SingaporeFX (ModuleScript): Singapore's night shows on YOUR screen
-- * the Supertree light show in Gardens by the Bay: rainbow sweeps, pulses, chasing lights and twinkles
--   (tag SgShow: the canopy rims and lamps of each tree, with attributes Tree and K)
-- * the light-and-water show in Marina Bay: fountains that dance and change colour (tag SgFountain)
-- Both only run at night (and only when you are in Singapore and near enough to see them).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local C = Color3.fromRGB
local DAY_COL = C(120, 85, 70)

local SG = {}

function SG.init()
	local parts, fountains = {}, {}
	local center = nil
	local lastScan, lastStep = -100, 0
	local lit = false
	local function scan()
		parts, fountains = {}, {}
		local sum, n = Vector3.zero, 0
		for _, p in ipairs(CollectionService:GetTagged("SgShow")) do
			if p:IsA("BasePart") then
				table.insert(parts, { p = p, tree = p:GetAttribute("Tree") or 0, k = p:GetAttribute("K") or 0, ball = p.Shape == Enum.PartType.Ball })
				sum += p.Position
				n += 1
			end
		end
		for _, fp in ipairs(CollectionService:GetTagged("SgFountain")) do
			local pe = fp:FindFirstChildOfClass("ParticleEmitter")
			local l = fp:FindFirstChildOfClass("PointLight")
			if pe then
				table.insert(fountains, { pe = pe, l = l, i = fp:GetAttribute("Idx") or 0, pos = fp.Position })
			end
		end
		center = n > 0 and sum / n or nil
	end
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - lastStep < 0.08 then
			return
		end
		lastStep = now
		if player:GetAttribute("Zone") ~= "singapore" then
			return
		end
		if now - lastScan > 12 then
			lastScan = now
			scan()
		end
		local cam = workspace.CurrentCamera
		if not (cam and center) then
			return
		end
		local ct = Lighting.ClockTime
		local night = ct < 6.6 or ct > 17.8
		local near = (cam.CFrame.Position - center).Magnitude < 1100
		local t = workspace:GetServerTimeNow()
		if night and near then
			lit = true
			-- a new pattern every 12 seconds (everyone sees the same show at the same moment)
			local pat = math.floor(t / 12) % 4
			for _, q in ipairs(parts) do
				local h, sat, v
				if pat == 0 then -- a rainbow sweeping across the grove
					h, sat, v = (t * 0.08 + q.tree * 0.06 + q.k * 0.015) % 1, 0.75, 1
				elseif pat == 1 then -- the whole grove breathing one colour
					h, sat, v = (t * 0.03) % 1, 0.7, 0.55 + 0.45 * math.sin(t * 3)
				elseif pat == 2 then -- lights chasing round each canopy
					local on = (q.k - math.floor(t * 8) + q.tree) % 8 < 3
					h, sat, v = (0.78 + q.tree * 0.02) % 1, 0.6, on and 1 or 0.25
				else -- gold and white twinkles
					local tw = math.sin(t * 7 + q.tree * 3.1 + q.k * 1.7)
					h, sat, v = 0.12, tw > 0.4 and 0.1 or 0.7, 0.6 + 0.4 * tw
				end
				q.p.Material = Enum.Material.Neon
				q.p.Color = Color3.fromHSV(h, sat, math.clamp(v, 0.15, 1))
			end
		elseif lit then
			lit = false
			for _, q in ipairs(parts) do
				q.p.Material = Enum.Material.Metal
				q.p.Color = DAY_COL
			end
		end
		-- the bay's dancing fountains
		for _, fq in ipairs(fountains) do
			local on = night and (cam.CFrame.Position - fq.pos).Magnitude < 1100
			fq.pe.Enabled = on
			if fq.l then
				fq.l.Enabled = on
			end
			if on then
				local col = Color3.fromHSV((t * 0.05 + fq.i * 0.09) % 1, 0.55, 1)
				fq.pe.Color = ColorSequence.new(col)
				fq.pe.Rate = 30 + 50 * (0.5 + 0.5 * math.sin(t * 2.2 + fq.i * 0.8))
				fq.pe.Speed = NumberRange.new(26 + 14 * (0.5 + 0.5 * math.sin(t * 1.3 + fq.i)), 40)
				if fq.l then
					fq.l.Color = col
				end
			end
		end
	end)
end

return SG
