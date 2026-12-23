--!nocheck
-- Camels (ModuleScript)
-- Riding a camel 🐪: you sit high up in the saddle and walk the camel with your normal controls
-- (WASD / left stick / touch stick). Hold Shift or R2 to trot, jump to get off.
-- Every screen animates the legs of every ridden camel with a real camel gait: camels "pace",
-- moving both legs on the same side together, and their long neck bobs with each step.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local player = Players.LocalPlayer
local Camels = {}
local gui, Action
local riding = nil

local WALK, TROT = 11, 21
local SIT_R15 = "rbxassetid://2506281703" -- Roblox default R15 sit
local SIT_R6 = "rbxassetid://178130996" -- Roblox default R6 sit

------------------------------------------------------------------
-- walking legs (for every ridden camel on the server)
------------------------------------------------------------------
local gait = {} -- [model] = { last position, smoothed speed, phase, motors }
local function motorsOf(m)
	local mo = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("Motor6D") then
			mo[d.Name] = d
		end
	end
	return mo
end

-- ⚡ the ridden camels are remembered (not searched for every frame)
local ridden = {}
for _, m in ipairs(CollectionService:GetTagged("RidingCamel")) do
	ridden[m] = true
end
CollectionService:GetInstanceAddedSignal("RidingCamel"):Connect(function(m)
	ridden[m] = true
end)
local LEGS = { { "FL", 0 }, { "HL", 0 }, { "FR", math.pi }, { "HR", math.pi } }
RunService.Stepped:Connect(function(_, dt)
	if dt <= 0 or next(ridden) == nil then
		return
	end
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position
	for m in pairs(ridden) do
		local root = m.PrimaryPart
		if root and m:IsDescendantOf(workspace) and camPos and (root.Position - camPos).Magnitude > 400 then
			-- too far away to see the legs: just keep track of where it is
			local g = gait[m]
			if g then
				g.last = root.Position
			end
		elseif root and m:IsDescendantOf(workspace) then
			local g = gait[m]
			if not g then
				g = { last = root.Position, speed = 0, phase = 0, idle = math.random() * 10, mo = motorsOf(m) }
				gait[m] = g
			end
			local p = root.Position
			local moved = Vector3.new(p.X - g.last.X, 0, p.Z - g.last.Z).Magnitude
			g.last = p
			local sp = math.min(moved / dt, 40)
			g.speed += (sp - g.speed) * math.min(1, dt * 6)
			local spd = g.speed < 0.6 and 0 or g.speed
			-- stride: a camel's step is long, so the legs swing slower than you might think
			g.phase += dt * spd / 7 * math.pi * 2
			g.idle += dt
			local amp = math.clamp(spd / WALK, 0, 1.4) * 0.42
			local mo = g.mo
			-- pacing gait: left legs together, right legs together, half a step apart
			for _, leg in ipairs(LEGS) do
				local ph = g.phase + leg[2]
				local up, low = mo[leg[1] .. "up"], mo[leg[1] .. "low"]
				if up then
					up.Transform = CFrame.Angles(math.sin(ph) * amp, 0, 0)
				end
				if low then
					-- the knee folds while the leg swings forward, then straightens to take the weight
					low.Transform = CFrame.Angles(-math.max(0, math.cos(ph)) * amp * 1.7, 0, 0)
				end
			end
			if mo.neck then
				-- the head nods with every step; standing still, it slowly looks around and chews
				local nod = math.sin(g.phase * 2) * 0.06 * math.min(1, amp * 3)
				local look = math.sin(g.idle * 0.4) * 0.12 * (1 - math.min(1, amp * 3))
				mo.neck.Transform = CFrame.Angles(nod + math.sin(g.idle * 1.3) * 0.015, look, 0)
			end
		else
			gait[m] = nil
		end
	end
end)
CollectionService:GetInstanceRemovedSignal("RidingCamel"):Connect(function(m)
	gait[m] = nil
	ridden[m] = nil
end)

------------------------------------------------------------------
-- your own ride
------------------------------------------------------------------
local function hint(text)
	local l = Instance.new("TextLabel")
	l.Name = "CamelHint"
	l.AnchorPoint = Vector2.new(0.5, 1)
	l.Position = UDim2.new(0.5, 0, 1, -24)
	l.Size = UDim2.fromOffset(560, 34)
	l.BackgroundColor3 = Color3.fromRGB(60, 40, 20)
	l.BackgroundTransparency = 0.25
	l.Font = Enum.Font.FredokaOne
	l.TextSize = 18
	l.TextColor3 = Color3.fromRGB(255, 240, 210)
	l.Text = text
	l.Parent = gui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = l
	return l
end

local function finish(tellServer)
	local r = riding
	if not r then
		return
	end
	riding = nil
	for _, c in ipairs(r.conns) do
		c:Disconnect()
	end
	if r.track then
		r.track:Stop(0.2)
	end
	if r.ui then
		r.ui:Destroy()
	end
	if r.btn then
		r.btn:Destroy()
	end
	ProximityPromptService.Enabled = true
	local hum = r.hum
	if hum and hum.Parent then
		hum.HipHeight, hum.WalkSpeed, hum.JumpPower, hum.JumpHeight = r.hip, r.ws, r.jp, r.jh
	end
	if tellServer then
		Action:FireServer("camelOff")
	end
end

function Camels.start(info)
	if riding then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and hrp and info and info.h) then
		Action:FireServer("camelOff")
		return
	end
	local r = { hum = hum, conns = {}, hip = hum.HipHeight, ws = hum.WalkSpeed, jp = hum.JumpPower, jh = hum.JumpHeight }
	riding = r
	-- sit high up in the saddle: the humanoid "stands" on the camel's legs
	local r6 = hum.RigType == Enum.HumanoidRigType.R6
	hum.HipHeight = r6 and (info.h - 3) or (info.h - hrp.Size.Y / 2)
	hum.WalkSpeed = WALK
	hum.JumpPower, hum.JumpHeight = 0, 0
	pcall(function()
		local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
		local a = Instance.new("Animation")
		a.AnimationId = r6 and SIT_R6 or SIT_R15
		r.track = animator:LoadAnimation(a)
		r.track.Priority = Enum.AnimationPriority.Action
		r.track.Looped = true
		r.track:Play(0.2)
	end)
	-- no other prompts while you're up on the camel (jump off first)
	ProximityPromptService.Enabled = false
	r.ui = hint("🐪 Walk: WASD / stick  •  Trot: hold Shift / R2  •  Get off: Jump (Space / ✖)")
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 1)
	b.Position = UDim2.new(1, -24, 1, -70)
	b.Size = UDim2.fromOffset(170, 46)
	b.BackgroundColor3 = Color3.fromRGB(150, 90, 40)
	b.TextColor3 = Color3.fromRGB(255, 255, 255)
	b.Font = Enum.Font.FredokaOne
	b.TextSize = 20
	b.Text = "🐪 Get off"
	b.Parent = gui
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 14)
	bc.Parent = b
	r.btn = b
	table.insert(r.conns, b.Activated:Connect(function()
		finish(true)
	end))
	local mounted = os.clock()
	table.insert(r.conns, UIS.JumpRequest:Connect(function()
		if os.clock() - mounted > 0.6 then
			finish(true)
		end
	end))
	table.insert(r.conns, RunService.Heartbeat:Connect(function()
		if not hum.Parent then
			finish(false)
			return
		end
		local trot = UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift)
		if not trot then
			local ok, down = pcall(function()
				return UIS:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonR2)
			end)
			trot = ok and down
		end
		hum.WalkSpeed = trot and TROT or WALK
		if hum.Sit then
			hum.Sit = false
		end
	end))
	table.insert(r.conns, hum.Died:Connect(function()
		finish(true)
	end))
end

-- the server took the camel back (you left the city, travelled, or it was reset)
function Camels.stop()
	finish(false)
end

function Camels.init(screenGui, actionRemote)
	gui = screenGui
	Action = actionRemote
	player.CharacterRemoving:Connect(function()
		finish(false)
	end)
end

return Camels
