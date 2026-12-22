AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

cleanup.Register("festive_garlands")

local pointSpacing = 8
local maximumPoints = 72
local maximumWraps = 10
local collisionRadius = 1.8
local gravity = Vector(0, 0, -600)
local simulationInterval = 1 / 30
local networkInterval = 0.05
local solverIterations = 7

local function getEndpointPosition(entity, bone, offset)
    if not IsValid(entity) then return end
    if entity:IsWorld() then return offset end

    local physics = entity:GetPhysicsObjectNum(bone)
    if not IsValid(physics) then return end

    return physics:LocalToWorld(offset)
end

local function getTraceFilter(owner, controller)
    local filter = {controller}

    if IsValid(owner) then
        filter[#filter + 1] = owner
    end

    return filter
end

local function traceCord(startPosition, endPosition, filter)
    return util.TraceHull({
        start = startPosition,
        endpos = endPosition,
        mins = Vector(-collisionRadius, -collisionRadius, -collisionRadius),
        maxs = Vector(collisionRadius, collisionRadius, collisionRadius),
        filter = filter,
        mask = MASK_SOLID
    })
end

local function findBend(startPosition, endPosition, filter)
    local trace = traceCord(startPosition, endPosition, filter)

    if trace.Hit and not trace.StartSolid and not trace.HitSky then
        local point = trace.HitPos + trace.HitNormal * (collisionRadius + 2.5)
        if point:Distance(startPosition) > 14 and point:Distance(endPosition) > 14 then
            return point
        end
    end

    trace = traceCord(endPosition, startPosition, filter)

    if trace.Hit and not trace.StartSolid and not trace.HitSky then
        local point = trace.HitPos + trace.HitNormal * (collisionRadius + 2.5)
        if point:Distance(startPosition) > 14 and point:Distance(endPosition) > 14 then
            return point
        end
    end
end

local function buildPath(startPosition, endPosition, filter)
    local path = {startPosition}
    local current = startPosition

    for index = 1, maximumWraps do
        local bend = findBend(current, endPosition, filter)
        if not bend then break end
        if bend:DistToSqr(current) < 196 then break end

        path[#path + 1] = bend
        current = bend
    end

    path[#path + 1] = endPosition
    return path
end

local function measurePath(path)
    local lengths = {}
    local total = 0

    for index = 1, #path - 1 do
        local length = path[index]:Distance(path[index + 1])
        lengths[index] = length
        total = total + length
    end

    return lengths, total
end

local function pointOnPath(path, lengths, distance)
    local remaining = distance

    for index = 1, #lengths do
        local length = lengths[index]
        if remaining <= length then
            local fraction = math.Clamp(remaining / math.max(length, 0.001), 0, 1)
            return LerpVector(fraction, path[index], path[index + 1])
        end
        remaining = remaining - length
    end

    return path[#path]
end

local function resolvePointCollision(startPosition, endPosition, previousPosition, filter)
    local trace = traceCord(startPosition, endPosition, filter)

    if trace.Hit and not trace.StartSolid then
        local position = trace.HitPos + trace.HitNormal * (collisionRadius + 0.25)
        local velocity = endPosition - previousPosition
        local tangent = velocity - trace.HitNormal * velocity:Dot(trace.HitNormal)
        return position, position - tangent * 0.48
    end

    if trace.StartSolid then
        local reverse = traceCord(endPosition, startPosition, filter)
        if reverse.Hit and not reverse.StartSolid then
            local position = reverse.HitPos + reverse.HitNormal * (collisionRadius + 0.25)
            return position, position
        end
        return startPosition, startPosition
    end

    return endPosition, startPosition
end

function ENT:Initialize()
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_NONE)
    self:DrawShadow(false)
    self.Points = {}
    self.PreviousPoints = {}
    self.OldPositions = {}
    self.LastSimulation = CurTime()
    self.NextNetworkUpdate = 0
    self.NextCenterUpdate = 0
end

function ENT:BuildRope(startEndpoint, endEndpoint, seed, owner)
    if not SERVER or not IsValid(owner) then return false end
    if not IsValid(startEndpoint.entity) or not IsValid(endEndpoint.entity) then return false end

    self:SetStartEntity(startEndpoint.entity)
    self:SetStartBone(startEndpoint.bone)
    self:SetStartOffset(startEndpoint.offset)
    self:SetEndEntity(endEndpoint.entity)
    self:SetEndBone(endEndpoint.bone)
    self:SetEndOffset(endEndpoint.offset)
    self:SetPatternSeed(seed)
    self:SetOwnerPlayer(owner)

    local startPosition = getEndpointPosition(startEndpoint.entity, startEndpoint.bone, startEndpoint.offset)
    local endPosition = getEndpointPosition(endEndpoint.entity, endEndpoint.bone, endEndpoint.offset)
    if not startPosition or not endPosition then return false end

    local filter = getTraceFilter(owner, self)
    local path = buildPath(startPosition, endPosition, filter)
    local pathLengths, pathLength = measurePath(path)

    if pathLength < 28 then return false end

    local slack = math.Clamp(pathLength * 0.12, 30, 110)
    local ropeLength = pathLength + slack
    local pointCount = math.Clamp(math.ceil(ropeLength / pointSpacing) + 1, 12, maximumPoints)
    local segmentLength = ropeLength / (pointCount - 1)
    local sag = math.min(slack * 0.72, 30)

    self.Points = {}
    self.PreviousPoints = {}
    self.OldPositions = {}
    self.TraceFilter = filter

    for index = 1, pointCount do
        local fraction = (index - 1) / (pointCount - 1)
        local pathPosition = pointOnPath(path, pathLengths, fraction * pathLength)
        local targetPosition = pathPosition - Vector(0, 0, math.sin(fraction * math.pi) * sag)
        local position = targetPosition

        if index > 1 and index < pointCount then
            local trace = traceCord(pathPosition, targetPosition, filter)
            if trace.Hit and not trace.StartSolid then
                position = trace.HitPos + trace.HitNormal * (collisionRadius + 0.25)
            end
        end

        self.Points[index] = position
        self.PreviousPoints[index] = position
        self:SetNW2Vector("RopePoint" .. index, position)
    end

    self:SetPointCount(pointCount)
    self:SetSegmentLength(segmentLength)
    self:SetPos((startPosition + endPosition) * 0.5)
    self.LastSimulation = CurTime()
    self.NextNetworkUpdate = CurTime() + networkInterval
    return true
end

function ENT:GetAnchorPositions()
    local startPosition = getEndpointPosition(
        self:GetStartEntity(),
        self:GetStartBone(),
        self:GetStartOffset()
    )

    local endPosition = getEndpointPosition(
        self:GetEndEntity(),
        self:GetEndBone(),
        self:GetEndOffset()
    )

    return startPosition, endPosition
end

function ENT:SimulateStep(deltaTime, startPosition, endPosition)
    local points = self.Points
    local previous = self.PreviousPoints
    local oldPositions = self.OldPositions
    local count = #points
    local segmentLength = self:GetSegmentLength()
    local filter = self.TraceFilter

    points[1] = startPosition
    points[count] = endPosition

    for index = 2, count - 1 do
        local current = points[index]
        local velocity = (current - previous[index]) * 0.992
        oldPositions[index] = current
        previous[index] = current
        points[index] = current + velocity + gravity * (deltaTime * deltaTime)
    end

    for iteration = 1, solverIterations do
        points[1] = startPosition
        points[count] = endPosition

        for index = 1, count - 1 do
            local first = points[index]
            local second = points[index + 1]
            local difference = second - first
            local length = difference:Length()

            if length > 0.001 then
                local correction = difference * ((length - segmentLength) / length)

                if index == 1 then
                    points[index + 1] = second - correction
                elseif index == count - 1 then
                    points[index] = first + correction
                else
                    points[index] = first + correction * 0.5
                    points[index + 1] = second - correction * 0.5
                end
            end
        end
    end

    points[1] = startPosition
    points[count] = endPosition

    for index = 2, count - 1 do
        local oldPosition = oldPositions[index]
        local resolved, newPrevious = resolvePointCollision(
            oldPosition,
            points[index],
            oldPosition,
            filter
        )

        points[index] = resolved
        previous[index] = newPrevious
    end

    points[1] = startPosition
    points[count] = endPosition
    previous[1] = startPosition
    previous[count] = endPosition
end

function ENT:NetworkPoints()
    for index, position in ipairs(self.Points) do
        self:SetNW2Vector("RopePoint" .. index, position)
    end
end

function ENT:Think()
    local startPosition, endPosition = self:GetAnchorPositions()

    if not startPosition or not endPosition then
        self:Remove()
        return
    end

    local now = CurTime()
    local elapsed = math.Clamp(now - (self.LastSimulation or now), 0, 0.06)
    self.LastSimulation = now

    local steps = math.Clamp(math.ceil(elapsed / simulationInterval), 1, 4)
    local stepTime = elapsed / steps

    for index = 1, steps do
        self:SimulateStep(stepTime, startPosition, endPosition)
    end

    if now >= self.NextNetworkUpdate then
        self:NetworkPoints()
        self.NextNetworkUpdate = now + networkInterval
    end

    if now >= self.NextCenterUpdate then
        local minimum = Vector(math.huge, math.huge, math.huge)
        local maximum = Vector(-math.huge, -math.huge, -math.huge)

        for _, position in ipairs(self.Points) do
            minimum.x = math.min(minimum.x, position.x)
            minimum.y = math.min(minimum.y, position.y)
            minimum.z = math.min(minimum.z, position.z)
            maximum.x = math.max(maximum.x, position.x)
            maximum.y = math.max(maximum.y, position.y)
            maximum.z = math.max(maximum.z, position.z)
        end

        local center = (minimum + maximum) * 0.5
        if self:GetPos():DistToSqr(center) > 16 then
            self:SetPos(center)
        end

        self.NextCenterUpdate = now + 0.15
    end

    self:NextThink(now + simulationInterval)
    return true
end

function ENT:OnRemove()
    self.Points = nil
    self.PreviousPoints = nil
    self.OldPositions = nil
end