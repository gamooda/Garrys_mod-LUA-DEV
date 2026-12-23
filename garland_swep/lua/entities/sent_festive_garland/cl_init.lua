include("shared.lua")

local cordMaterial = Material("cable/cable2")
local glowMaterial = Material("sprites/light_glow02_add")
local cordWidth = 2.15
local bulbSpacing = 18
local palettes = {
    {
        Color(239, 67, 58),
        Color(86, 204, 104),
        Color(255, 215, 142),
        Color(239, 67, 58)
    },
    {
        Color(75, 151, 255),
        Color(255, 239, 194),
        Color(75, 151, 255),
        Color(255, 239, 194)
    },
    {
        Color(255, 177, 67),
        Color(236, 76, 73),
        Color(255, 222, 139),
        Color(236, 76, 73)
    },
    {
        Color(174, 105, 255),
        Color(83, 219, 190),
        Color(255, 235, 194),
        Color(83, 219, 190)
    },
    {
        Color(255, 231, 168),
        Color(255, 231, 168),
        Color(92, 201, 120),
        Color(255, 231, 168)
    }
}

local function catmullRom(p0, p1, p2, p3, fraction)
    local t2 = fraction * fraction
    local t3 = t2 * fraction
    return (p1 * 2 + (p2 - p0) * fraction + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t2 + (-p0 + p1 * 3 - p2 * 3 + p3) * t3) * 0.5
end

local function smoothPoints(points, samplesPerSegment)
    if #points < 2 then return points end

    local result = {points[1]}

    for index = 1, #points - 1 do
        local p0 = points[math.max(1, index - 1)]
        local p1 = points[index]
        local p2 = points[index + 1]
        local p3 = points[math.min(#points, index + 2)]

        for sample = 1, samplesPerSegment do
            result[#result + 1] = catmullRom(p0, p1, p2, p3, sample / samplesPerSegment)
        end
    end

    return result
end

local function makeFlightCurve(startPosition, endPosition)
    local distance = startPosition:Distance(endPosition)
    local count = math.Clamp(math.ceil(distance / 12), 8, 48)
    local sag = math.min(distance * 0.055, 32)
    local points = {}

    for index = 0, count do
        local fraction = index / count
        local position = LerpVector(fraction, startPosition, endPosition)
        position = position - Vector(0, 0, math.sin(fraction * math.pi) * sag)
        position = position + Vector(0, 0, math.sin(CurTime() * 9 + fraction * 17) * 1.8)
        points[#points + 1] = position
    end

    return points
end

local function drawCord(points)
    if #points < 2 then return end

    local smoothed = smoothPoints(points, 3)
    if #smoothed < 2 then return end

    render.SetMaterial(cordMaterial)
    render.StartBeam(#smoothed)

    local textureCoordinate = 0
    local previousPosition

    for _, position in ipairs(smoothed) do
        if previousPosition then
            textureCoordinate = textureCoordinate + previousPosition:Distance(position) / 18
        end

        render.AddBeam(position, cordWidth, textureCoordinate, Color(36, 48, 37, 255))
        previousPosition = position
    end

    render.EndBeam()
end

local function samplePath(points, distance)
    local remaining = distance

    for index = 1, #points - 1 do
        local first = points[index]
        local second = points[index + 1]
        local segmentLength = first:Distance(second)

        if remaining <= segmentLength then
            return LerpVector(
                math.Clamp(remaining / math.max(segmentLength, 0.001), 0, 1),
                first,
                second
            )
        end

        remaining = remaining - segmentLength
    end

    return points[#points]
end

local function getBulbIntensity(mode, speed, phase, index)
    local time = CurTime() * speed + phase

    if mode == 1 then
        return 0.18 + (0.82 * (0.5 + 0.5 * math.sin(time * 2.1)))
    end

    if mode == 2 then
        local state = math.floor(time * 2.7 + index * 0.5)
        return state % 2 == 0 and 1 or 0.12
    end

    if mode == 3 then
        local wave = math.max(0, math.sin(time * 2.3 - index * 0.58))
        return 0.12 + wave * wave * 0.88
    end

    local flicker = math.sin(time * 1.7 + index * 17.31) * math.sin(time * 0.83 + index * 4.71)
    return 0.16 + math.max(0, flicker) * 0.84
end

local function drawBulbs(points, seed, mode, speed, phase)
    if #points < 2 then return end

    local totalLength = 0
    for index = 1, #points - 1 do
        totalLength = totalLength + points[index]:Distance(points[index + 1])
    end

    if totalLength < 8 then return end

    local palette = palettes[(seed % #palettes) + 1]
    render.SetMaterial(glowMaterial)

    local index = 0
    local distance = 8

    while distance < totalLength do
        local position = samplePath(points, distance)
        local color = palette[((seed + index * 3 + math.floor(index / 3)) % #palette) + 1]
        local intensity = getBulbIntensity(mode, speed, phase, index)
        local alpha = math.Clamp(48 + intensity * 207, 0, 255)
        local haloSize = 8 + intensity * 7
        local bulbSize = 3.1 + intensity * 1.8

        render.DrawSprite(
            position,
            haloSize,
            haloSize,
            Color(color.r, color.g, color.b, alpha * 0.72)
        )

        render.DrawSprite(
            position,
            bulbSize,
            bulbSize * 1.35,
            Color(
                math.min(255, color.r + 48),
                math.min(255, color.g + 48),
                math.min(255, color.b + 48),
                alpha
            )
        )

        distance = distance + bulbSpacing
        index = index + 1
    end
end

function ENT:Initialize()
    self:DrawShadow(false)
    self:SetNextClientThink(CurTime())
    self.DisplayPoints = {}
end

function ENT:GetDisplayPoints()
    local count = self:GetPointCount()
    if count < 2 then return {} end

    local points = self.DisplayPoints

    if #points ~= count then
        points = {}
        self.DisplayPoints = points
    end

    local blend = math.Clamp(FrameTime() * 24, 0, 1)

    for index = 1, count do
        local target = self:GetNW2Vector("RopePoint" .. index, self:GetPos())

        if points[index] then
            points[index] = LerpVector(blend, points[index], target)
        else
            points[index] = target
        end
    end

    if self:GetIsFlying() then
        return makeFlightCurve(points[1], points[2])
    end

    return points
end

function ENT:Think()
    local points = self:GetDisplayPoints()

    if #points > 1 then
        local minimum = Vector(math.huge, math.huge, math.huge)
        local maximum = Vector(-math.huge, -math.huge, -math.huge)

        for _, point in ipairs(points) do
            local localPoint = self:WorldToLocal(point)
            minimum.x = math.min(minimum.x, localPoint.x)
            minimum.y = math.min(minimum.y, localPoint.y)
            minimum.z = math.min(minimum.z, localPoint.z)
            maximum.x = math.max(maximum.x, localPoint.x)
            maximum.y = math.max(maximum.y, localPoint.y)
            maximum.z = math.max(maximum.z, localPoint.z)
        end

        local padding = Vector(18, 18, 18)
        self:SetRenderBounds(minimum - padding, maximum + padding)
    end

    self:SetNextClientThink(CurTime() + 0.01)
    return true
end

function ENT:Draw()
    local points = self:GetDisplayPoints()
    if #points < 2 then return end

    drawCord(points)
    drawBulbs(
        points,
        self:GetPatternSeed(),
        self:GetAnimationMode(),
        self:GetAnimationSpeed(),
        self:GetAnimationPhase()
    )
end

function ENT:DrawTranslucent()
    self:Draw()
end