AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

cleanup.Register("festive_garlands")

local pointSpacing = 8
local maximumPoints = 96
local maximumFlightDistance = 460
local maximumFlightTime = 1.05
local maximumWrapSize = 156
local wrapSegments = 24
local collisionRadius = 1.8
local gravity = Vector(0, 0, -600)
local simulationInterval = 1 / 30
local networkInterval = 0.05
local solverIterations = 7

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

local function getWrapLoop(entity, hitPosition)
    if not IsValid(entity) or entity:IsWorld() or entity:IsPlayer() or entity:IsNPC() then return end

    local minimum = entity:OBBMins()
    local maximum = entity:OBBMaxs()
    local size = maximum - minimum
    local dimensions = {math.abs(size.x), math.abs(size.y), math.abs(size.z)}
    local largestAxis = 1

    if dimensions[2] > dimensions[largestAxis] then largestAxis = 2 end
    if dimensions[3] > dimensions[largestAxis] then largestAxis = 3 end

    if dimensions[largestAxis] > maximumWrapSize then return end

    local otherAxes = {}
    for axis = 1, 3 do
        if axis ~= largestAxis then
            otherAxes[#otherAxes + 1] = axis
        end
    end

    local axisA = otherAxes[1]
    local axisB = otherAxes[2]
    local dimensionA = dimensions[axisA]
    local dimensionB = dimensions[axisB]

    if dimensionA < 12 or dimensionB < 12 then return end

    local center = (minimum + maximum) * 0.5
    local localHit = entity:WorldToLocal(hitPosition)
    local axisPosition = math.Clamp(
        component(localHit, largestAxis),
        component(minimum, largestAxis) + 2,
        component(maximum, largestAxis) - 2
    )
    local centerA = component(center, axisA)
    local centerB = component(center, axisB)
    local offsetA = component(localHit, axisA) - centerA
    local offsetB = component(localHit, axisB) - centerB
    local startAngle = math.atan2(offsetB, offsetA)
    local radiusA = dimensionA * 0.5 + 3.5
    local radiusB = dimensionB * 0.5 + 3.5
    local points = {}

    for index = 0, wrapSegments do
        local angle = startAngle + math.pi * 2 * index / wrapSegments
        local valueA = centerA + math.cos(angle) * radiusA
        local valueB = centerB + math.sin(angle) * radiusB
        local localPoint = makeLocalPoint(
            center,
            largestAxis,
            axisPosition,
            axisA,
            valueA,
            axisB,
            valueB
        )

        points[#points + 1] = entity:LocalToWorld(localPoint)
    end

    return points
end

local function makeAnchor(entity, position)
    if IsValid(entity) and not entity:IsWorld() then
        return {
            entity = entity,
            offset = entity:WorldToLocal(position)
        }
    end

    return {
        world = true,
        position = position
    }
end

local function getAnchorPosition(anchor)
    if anchor.world then return anchor.position end
    if not IsValid(anchor.entity) then return end
    return anchor.entity:LocalToWorld(anchor.offset)
end

local function getTraceFilter(owner, entity)
    local filter = {entity}
    if IsValid(owner) then
        filter[#filter + 1] = owner
    end
    return filter
end

local function traceGarland(startPosition, endPosition, filter)
    return util.TraceHull({
        start = startPosition,
        endpos = endPosition,
        mins = Vector(-collisionRadius, -collisionRadius, -collisionRadius),
        maxs = Vector(collisionRadius, collisionRadius, collisionRadius),
        filter = filter,
        mask = MASK_SOLID
    })
end

function ENT:Initialize()
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_NONE)
    self:DrawShadow(false)
    self.Points = {}
    self.PreviousPoints = {}
    self.OldPositions = {}
    self.SegmentLengths = {}
    self.Anchors = {}
    self.LastSimulation = CurTime()
    self.NextNetworkUpdate = 0
    self.ProjectilePosition = vector_origin
    self.ProjectileVelocity = vector_origin
    self.ThrowStart = vector_origin
    self.FlightTime = 0
    self.FlightDistance = 0
end

function ENT:StartThrow(origin, direction, ownerVelocity, owner)
    if not SERVER or not IsValid(owner) then return false end

    self:SetOwnerPlayer(owner)
    self:SetPatternSeed(math.random(1, 2147483000))
    self:SetAnimationMode(math.random(1, 4))
    self:SetAnimationSpeed(math.Rand(0.72, 1.58))
    self:SetAnimationPhase(math.Rand(0, 8))
    self:SetWrapped(false)
    self:SetIsFlying(true)

    self.ThrowStart = origin
    self.ProjectilePosition = origin
    self.ProjectileVelocity = direction * 720 + ownerVelocity * 0.28 + Vector(0, 0, 105)
    self.FlightTime = 0
    self.FlightDistance = 0
    self.TraceFilter = getTraceFilter(owner, self)
    self.LastSimulation = CurTime()
    self.NextNetworkUpdate = 0
    self:SetPos(origin)
    self:SetPointCount(2)
    self:SetNW2Vector("RopePoint1", origin)
    self:SetNW2Vector("RopePoint2", origin + direction * 8)
    return true
end

function ENT:AdvanceProjectile(deltaTime)
    local oldPosition = self.ProjectilePosition
    local newPosition = oldPosition + self.ProjectileVelocity * deltaTime + gravity * (0.5 * deltaTime * deltaTime)
    self.ProjectileVelocity = self.ProjectileVelocity + gravity * deltaTime

    local trace = traceGarland(oldPosition, newPosition, self.TraceFilter)

    if trace.Hit then
        self:FinalizeThrow(trace.HitPos, trace.Entity)
        return
    end

    self.ProjectilePosition = newPosition
    self.FlightDistance = self.FlightDistance + oldPosition:Distance(newPosition)
    self.FlightTime = self.FlightTime + deltaTime
end

function ENT:FinalizeThrow(hitPosition, hitEntity)
    if not SERVER or not self:GetIsFlying() then return end

    local target = IsValid(hitEntity) and hitEntity or game.GetWorld()
    if target:IsPlayer() or target:IsNPC() then
        target = game.GetWorld()
    end

    local wrapPoints = getWrapLoop(target, hitPosition)
    local wrapped = wrapPoints ~= nil

    if not wrapPoints then
        wrapPoints = {hitPosition}
    end

    local firstPosition = wrapPoints[1]
    local distance = self.ThrowStart:Distance(firstPosition)
    local sampleCount = math.Clamp(math.ceil(distance / pointSpacing), 5, 58)
    local points = {}
    local previous = {}
    local anchors = {}
    local segmentLengths = {}

    for index = 0, sampleCount do
        local fraction = index / sampleCount
        local sag = math.sin(fraction * math.pi) * math.min(distance * 0.055, 28)
        local position = LerpVector(fraction, self.ThrowStart, firstPosition) - Vector(0, 0, sag)
        points[#points + 1] = position
        previous[#previous + 1] = position
    end

    local firstAnchorIndex = #points
    anchors[firstAnchorIndex] = makeAnchor(target, firstPosition)

    for index = 2, #wrapPoints do
        local position = wrapPoints[index]
        points[#points + 1] = position
        previous[#previous + 1] = position
        anchors[#points] = makeAnchor(target, position)
    end

    if #points > maximumPoints then return end

    for index = 1, #points - 1 do
        local length = points[index]:Distance(points[index + 1])
        if index <= sampleCount then
            length = length * 1.13
        end
        segmentLengths[index] = math.max(length, 0.5)
    end

    self.Points = points
    self.PreviousPoints = previous
    self.OldPositions = {}
    self.SegmentLengths = segmentLengths
    self.Anchors = anchors
    self.TraceFilter = getTraceFilter(self:GetOwnerPlayer(), self)
    self:SetWrapped(wrapped)
    self:SetIsFlying(false)
    self:SetPointCount(#points)
    self:SetPos((self.ThrowStart + firstPosition) * 0.5)
    self.LastSimulation = CurTime()
    self.NextNetworkUpdate = 0
    self:NetworkPoints()

    if wrapped then
        self:EmitSound("physics/metal/metal_box_impact_soft2.wav", 48, math.random(106, 118))
    else
        self:EmitSound("physics/cardboard/cardboard_box_impact_soft2.wav", 44, math.random(96, 108))
    end
end

function ENT:UpdateAnchors()
    for index, anchor in pairs(self.Anchors) do
        local position = getAnchorPosition(anchor)

        if not position then
            self:Remove()
            return false
        end

        self.Points[index] = position
        self.PreviousPoints[index] = position
    end

    return true
end

function ENT:SimulateStep(deltaTime)
    local points = self.Points
    local previous = self.PreviousPoints
    local oldPositions = self.OldPositions
    local anchors = self.Anchors
    local count = #points

    if not self:UpdateAnchors() then return end

    for index = 1, count do
        if not anchors[index] then
            local current = points[index]
            local velocity = (current - previous[index]) * 0.992
            oldPositions[index] = current
            previous[index] = current
            points[index] = current + velocity + gravity * (deltaTime * deltaTime)
        end
    end

    for iteration = 1, solverIterations do
        for index = 1, count - 1 do
            local first = points[index]
            local second = points[index + 1]
            local difference = second - first
            local length = difference:Length()
            local restLength = self.SegmentLengths[index]

            if length > 0.001 and restLength then
                local correction = difference * ((length - restLength) / length)
                local firstAnchored = anchors[index] ~= nil
                local secondAnchored = anchors[index + 1] ~= nil

                if firstAnchored and not secondAnchored then
                    points[index + 1] = second - correction
                elseif secondAnchored and not firstAnchored then
                    points[index] = first + correction
                elseif not firstAnchored and not secondAnchored then
                    points[index] = first + correction * 0.5
                    points[index + 1] = second - correction * 0.5
                end
            end
        end
    end

    for index = 1, count do
        if not anchors[index] then
            local previousPosition = oldPositions[index] or points[index]
            local trace = traceGarland(previousPosition, points[index], self.TraceFilter)

            if trace.Hit and not trace.StartSolid then
                local position = trace.HitPos + trace.HitNormal * (collisionRadius + 0.4)
                points[index] = position
                previous[index] = position
            end
        end
    end

    self:UpdateAnchors()
end

function ENT:NetworkPoints()
    for index, position in ipairs(self.Points) do
        self:SetNW2Vector("RopePoint" .. index, position)
    end
end

function ENT:Think()
    local now = CurTime()
    local elapsed = math.Clamp(now - (self.LastSimulation or now), 0, 0.06)
    self.LastSimulation = now

    if self:GetIsFlying() then
        self.FlightTime = self.FlightTime + elapsed
        local steps = math.Clamp(math.ceil(elapsed / simulationInterval), 1, 2)
        local stepTime = elapsed / steps

        for index = 1, steps do
            self:AdvanceProjectile(stepTime)
            if not self:GetIsFlying() then return end
        end

        if self.FlightDistance >= maximumFlightDistance or self.FlightTime >= maximumFlightTime then
            local floorTrace = util.TraceLine({
                start = self.ProjectilePosition,
                endpos = self.ProjectilePosition - Vector(0, 0, 320),
                filter = self.TraceFilter,
                mask = MASK_SOLID
            })

            if floorTrace.Hit then
                self:FinalizeThrow(floorTrace.HitPos, floorTrace.Entity)
                return
            end

            self:FinalizeThrow(self.ProjectilePosition, game.GetWorld())
            return
        end

        if now >= self.NextNetworkUpdate then
            self:SetNW2Vector("RopePoint1", self.ThrowStart)
            self:SetNW2Vector("RopePoint2", self.ProjectilePosition)
            self:SetPos(self.ProjectilePosition)
            self.NextNetworkUpdate = now + networkInterval
        end
    else
        local steps = math.Clamp(math.ceil(elapsed / simulationInterval), 1, 4)
        local stepTime = elapsed / steps

        for index = 1, steps do
            self:SimulateStep(stepTime)
        end

        if now >= self.NextNetworkUpdate then
            self:NetworkPoints()
            self.NextNetworkUpdate = now + networkInterval
        end

        if now >= (self.NextCenterUpdate or 0) then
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
    end

    self:NextThink(now + simulationInterval)
    return true
end

function ENT:OnRemove()
    self.Points = nil
    self.PreviousPoints = nil
    self.OldPositions = nil
    self.SegmentLengths = nil
    self.Anchors = nil
end