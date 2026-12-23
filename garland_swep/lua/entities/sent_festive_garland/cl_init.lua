include("shared.lua")

local cordMaterial = Material("cable/rope")
local glowMaterial = Material("sprites/light_glow02_add")
local cordWidth = 2.15
local wrapSegments = 12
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

local function component(vector, axis)
    if axis == 1 then return vector.x end
    if axis == 2 then return vector.y end
    return vector.z
end

local function makeLocalPoint(center, axis, axisValue, axisA, valueA, axisB, valueB)
    local point = Vector(center.x, center.y, center.z)

    if axis == 1 then
        point.x = axisValue
    elseif axis == 2 then
        point.y = axisValue
    else
        point.z = axisValue
    end

    if axisA == 1 then
        point.x = valueA
    elseif axisA == 2 then
        point.y = valueA
    else
        point.z = valueA
    end

    if axisB == 1 then
        point.x = valueB
    elseif axisB == 2 then
        point.y = valueB
    else
        point.z = valueB
    end

    return point
end

local function getWrapPoints(entity, localHit, largestAxis, axisPosition)
    if not IsValid(entity) or largestAxis < 1 or largestAxis > 3 then return end

    local minimum = entity:OBBMins()
    local maximum = entity:OBBMaxs()
    local size = maximum - minimum
    local dimensions = {math.abs(size.x), math.abs(size.y), math.abs(size.z)}
    local otherAxes = {}

    for axis = 1, 3 do
        if axis ~= largestAxis then
            otherAxes[#otherAxes + 1] = axis
        end
    end

    local axisA = otherAxes[1]
    local axisB = otherAxes[2]
    local center = (minimum + maximum) * 0.5
    local centerA = component(center, axisA)
    local centerB = component(center, axisB)
    local offsetA = component(localHit, axisA) - centerA
    local offsetB = component(localHit, axisB) - centerB
    local startAngle = math.atan2(offsetB, offsetA)
    local radiusA = dimensions[axisA] * 0.5 + 3.5
    local radiusB = dimensions[axisB] * 0.5 + 3.5
    local points = {}

    for index = 0, wrapSegments - 1 do
        local angle = startAngle + math.pi * 2 * index / wrapSegments
        local localPoint = makeLocalPoint(
            center,
            largestAxis,
            axisPosition,
            axisA,
            centerA + math.cos(angle) * radiusA,
            axisB,
            centerB + math.sin(angle) * radiusB
        )
        points[#points + 1] = entity:LocalToWorld(localPoint)
    end

    return points
end

local function buildBulbPositions(points)
    local result = {}
    if #points < 2 then return result end

    local distanceToNext = bulbSpacing * 0.5

    for index = 1, #points - 1 do
        local first = points[index]
        local second = points[index + 1]
        local difference = second - first
        local segmentLength = difference:Length()

        if segmentLength > 0.001 then
            while distanceToNext <= segmentLength do
                local fraction = distanceToNext / segmentLength
                result[#result + 1] = first + difference * fraction
                distanceToNext = distanceToNext + bulbSpacing
            end

            distanceToNext = distanceToNext - segmentLength
        end
    end

    return result
end

local function makeTetherPath(startPosition, endPosition)
    local distance = startPosition:Distance(endPosition)
    local count = math.Clamp(math.ceil(distance / 30), 6, 16)
    local sag = math.Clamp(distance * 0.055, 3, 34)
    local points = {}

    for index = 0, count do
        local fraction = index / count
        local position = LerpVector(fraction, startPosition, endPosition)
        position = position - Vector(0, 0, math.sin(fraction * math.pi) * sag)
        points[#points + 1] = position
    end

    return points
end

local function getNetworkStartPosition(entity)
    local position = entity:GetStartPosition()
    if position == vector_origin then
        position = entity:GetNW2Vector("RopePoint1", entity:GetPos())
    end
    return position
end

local function getFinalPath(entity)
    local startPosition = getNetworkStartPosition(entity)
    local fallbackEnd = entity:GetNW2Vector("RopePoint2", startPosition)
    local target = entity:GetTargetEntity()

    if entity:GetTargetIsWorld() then
        target = game.GetWorld()
    end

    if not IsValid(target) then
        return makeTetherPath(startPosition, fallbackEnd)
    end

    local localEnd = entity:GetTargetLocalPosition()
    local endPosition = target:IsWorld() and localEnd or target:LocalToWorld(localEnd)

    if localEnd == vector_origin and fallbackEnd ~= vector_origin then
        endPosition = fallbackEnd
    end

    local points = makeTetherPath(startPosition, endPosition)

    if entity:GetWrapped() then
        local wrapPoints = getWrapPoints(
            target,
            entity:GetWrapLocalHit(),
            entity:GetWrapAxis(),
            entity:GetWrapAxisPosition()
        )

        if wrapPoints and #wrapPoints > 1 then
            for index = 2, #wrapPoints do
                points[#points + 1] = wrapPoints[index]
            end
            points[#points + 1] = wrapPoints[1]
        end
    end

    return points
end

local function makeFlightPath(entity)
    local startPosition = getNetworkStartPosition(entity)
    local endPosition = entity:GetNW2Vector("RopePoint2", startPosition)
    local distance = startPosition:Distance(endPosition)
    local count = math.Clamp(math.ceil(distance / 20), 6, 24)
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
    if not points or #points < 2 then return end

    render.SetMaterial(cordMaterial)
    render.StartBeam(#points)

    local textureCoordinate = 0
    local previousPosition
    local cordColor = Color(132, 148, 112, 255)

    for _, position in ipairs(points) do
        if previousPosition then
            textureCoordinate = textureCoordinate + previousPosition:Distance(position) / 18
        end

        render.AddBeam(position, cordWidth, textureCoordinate, cordColor)
        previousPosition = position
    end

    render.EndBeam()
end

local function drawFlightCord(points)
    drawCord(points)
end

local function getBulbIntensity(mode, speed, phase, index)
    local time = CurTime() * speed + phase

    if mode == 1 then
        return 0.18 + 0.82 * (0.5 + 0.5 * math.sin(time * 2.1))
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

local function drawBulbs(positions, seed, mode, speed, phase)
    if not positions or #positions == 0 then return end

    local palette = palettes[(seed % #palettes) + 1]
    render.SetMaterial(glowMaterial)

    for index, position in ipairs(positions) do
        local paletteIndex = ((seed + index * 3 + math.floor(index / 3)) % #palette) + 1
        local color = palette[paletteIndex]
        local intensity = getBulbIntensity(mode, speed, phase, index)
        local alpha = math.Clamp(118 + intensity * 137, 0, 255)
        local haloSize = 10 + intensity * 7
        local bulbSize = 4 + intensity * 2.2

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
    end
end

function ENT:Initialize()
    self:DrawShadow(false)
    self:SetRenderBounds(Vector(-1024, -1024, -1024), Vector(1024, 1024, 1024))
    self:SetNextClientThink(CurTime())
    self.BulbPositions = {}
    self.DisplayPoints = {}
end

function ENT:Think()
    if self:GetIsFlying() then
        self.BulbPositions = nil
        self.DisplayPoints = nil
    else
        local points = getFinalPath(self)
        self.DisplayPoints = points
        self.BulbPositions = buildBulbPositions(points)

        if #points > 1 then
            local startPosition = points[1]
            local endPosition = points[#points]
            local center = (startPosition + endPosition) * 0.5

            if self:GetPos():DistToSqr(center) > 16 then
                self:SetPos(center)
            end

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

            local padding = Vector(48, 48, 48)
            self:SetRenderBounds(minimum - padding, maximum + padding)
        else
            self.BulbPositions = buildBulbPositions(makeTetherPath(
                getNetworkStartPosition(self),
                self:GetNW2Vector("RopePoint2", getNetworkStartPosition(self))
            ))
        end
    end

    self:SetNextClientThink(CurTime() + 0.05)
    return true
end

function ENT:DrawTranslucent()
    local seed = self:GetPatternSeed()
    local mode = self:GetAnimationMode()
    local speed = self:GetAnimationSpeed()
    local phase = self:GetAnimationPhase()

    if self:GetIsFlying() then
        local points = makeFlightPath(self)
        drawCord(points)
        drawBulbs(buildBulbPositions(points), seed, mode, speed, phase)
        return
    end

    local points = self.DisplayPoints
    if not points or #points < 2 then
        points = getFinalPath(self)
    end

    drawCord(points)

    local positions = self.BulbPositions
    if not positions or #positions == 0 then
        positions = buildBulbPositions(points)
    end

    drawBulbs(positions, seed, mode, speed, phase)
end
