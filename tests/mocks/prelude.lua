-- ===== Roblox API mocks for standalone-luau UI smoke test =====
local spawnErrors = {}
local allInstances = {}

local function conn() return { Connected = true, Disconnect = function() end } end
local function signal()
	local s = { Connect = function(_, fn) return conn() end, Wait = function() return nil end, Fire = function() end }
	return setmetatable(s, { __index = function() return function() end end })
end

local instanceMethods = {
	WaitForChild = function(self) return self end,
	FindFirstChild = function() return nil end,
	FindFirstChildOfClass = function() return nil end,
	FindFirstChildWhichIsA = function() return nil end,
	GetChildren = function() return {} end,
	GetDescendants = function() return {} end,
	IsA = function() return false end,
	GetAttribute = function() return nil end,
	SetAttribute = function() end,
	GetPropertyChangedSignal = function() return signal() end,
	GetAttributeChangedSignal = function() return signal() end,
	Destroy = function() end,
	Clone = function(self) return self end,
	Play = function() end, Stop = function() end, Pause = function() end, Resume = function() end,
	LoadAnimation = function() return { Play = function() end, Stop = function() end, AdjustSpeed = function() end } end,
	Wait = function() return nil end,
	GenerateGUID = function() return "guid-mock" end,
	JSONEncode = function() return "{}" end,
	JSONDecode = function() return {} end,
	GetDataStore = function() return { GetAsync = function() return nil end, UpdateAsync = function(_, k, f) return f(nil) end, SetAsync = function() end, RemoveAsync = function() end, IncrementAsync = function() return 0 end } end,
}

local function newInstance(className, props)
	local store = {}
	local obj = { _isInstance = true, _class = className, _store = store }
	for k, v in pairs(props or {}) do store[k] = v end
	allInstances[#allInstances + 1] = obj
	return setmetatable(obj, {
		__index = function(t, k)
			local direct = rawget(t, k)
			if direct ~= nil then return direct end
			local v = store[k]
			if v ~= nil then return v end
			local m = instanceMethods[k]
			if m then return function(self, ...) return m(self, ...) end end
			local sigKey = "__sig_" .. tostring(k)
			if store[sigKey] == nil then store[sigKey] = signal() end
			return store[sigKey]
		end,
		__newindex = function(t, k, v) store[k] = v end,
	})
end
Instance = { new = function(className) return newInstance(className) end }

function typeof(v)
	if type(v) == "table" and rawget(v, "_isInstance") then return "Instance" end
	return type(v)
end

local function enumTree()
	local t = {}
	return setmetatable(t, { __index = function(tt, k)
		local v = enumTree()
		rawset(tt, k, v)
		return v
	end })
end
Enum = enumTree()

local function color(r, g, b)
	return setmetatable({ R = r, G = g, B = b }, { __index = {
		Lerp = function(self) return self end,
		ToHex = function() return "#000000" end,
	} })
end
Color3 = { fromRGB = function(r, g, b) return color(r / 255, g / 255, b / 255) end, new = function(r, g, b) return color(r or 1, g or 1, b or 1) end }

local vecMt = {
	__add = function() return vec("v3", 0, 0, 0) end,
	__sub = function() return vec("v3", 0, 0, 0) end,
	__mul = function() return vec("v3", 0, 0, 0) end,
	__div = function() return vec("v3", 0, 0, 0) end,
	__unm = function() return vec("v3", 0, 0, 0) end,
	__index = {
		Dot = function() return 0 end,
		Cross = function() return vec("v3", 0, 0, 0) end,
		Lerp = function() return vec("v3", 0, 0, 0) end,
	},
}
local function vec(t, x, y, z)
	return setmetatable({ X = x, Y = y, Z = z, Magnitude = 0, Unit = { X = 0, Y = 0, Z = 0 } }, vecMt)
end
Vector2 = { new = function(x, y) return setmetatable({ X = x or 0, Y = y or 0 }, { __index = { Dot = function() return 0 end } }) end, zero = { X = 0, Y = 0 } }
Vector3 = { new = function(x, y, z) return vec("v3", x, y, z) end, zero = vec("v3", 0, 0, 0) }

local cfMt = {
	__mul = function(a, b)
		if type(b) == "table" and b.X ~= nil then return vec("v3", 0, 0, 0) end
		return cfNew()
	end,
	__add = function() return cfNew() end,
	__sub = function() return cfNew() end,
	__index = {
		LookVector = Vector3.zero, Position = Vector3.zero,
		RightVector = Vector3.zero, UpVector = Vector3.zero,
	},
}
local function cfNew(...)
	return setmetatable({ _args = { ... } }, cfMt)
end
CFrame = { new = cfNew, lookAt = cfNew, Angles = cfNew, fromMatrix = cfNew }

UDim = { new = function(a, b) return { Scale = a, Offset = b } end }
UDim2 = { new = function(...) return {} end, fromScale = function(...) return {} end, fromOffset = function(...) return {} end }
NumberSequence = { new = function(...) return {} end }
NumberSequenceKeypoint = { new = function(...) return {} end }
ColorSequence = { new = function(...) return {} end }
ColorSequenceKeypoint = { new = function(...) return {} end }
NumberRange = { new = function(...) return {} end }
Rect = { new = function(...) return {} end }
Font = { new = function(...) return {} end }
PhysicalProperties = { new = function(...) return {} end }
TweenInfo = { new = function(...) return {} end }

task = {}
function task.spawn(f, ...)
	local co = coroutine.create(f)
	local ok, err = coroutine.resume(co, ...)
	if not ok then spawnErrors[#spawnErrors + 1] = tostring(err) end
	return co
end
task.delay = function() return conn() end
task.defer = function(f, ...) return task.spawn(f, ...) end
task.wait = function() return coroutine.yield() end
task.cancel = function() end

warn = warn or print
tick = tick or os.clock
wait = function() return task.wait(0.03) end
