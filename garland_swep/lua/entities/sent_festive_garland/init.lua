AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

cleanup.Register("festive_garlands")

local maximumFlightDistance = 460
local maximumFlightTime = 1.05
local maximumWrapSize = 156
local wrapSegments = 12
local collisionRadius = 1.8
local gravity = Vector(0, 0, -600)
local simulationInterval = 1 / 30
local networkInterval = 0.05
local cordWidth = 2.15
local cordMaterial = "cable/cable2"
local cordColor = Color(42, 52, 42, 255)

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

local function getWrapData(entity, hitPosition)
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

    for index = 0, wrapSegments - 1 do
        local angle = startAngle + math.pi * 2 * index / wrapSegments
        points[#points + 1] = makeLocalPoint(
            center,
            largestAxis,
            axisPosition,
            axisA,
            centerA + math.cos(angle) * radiusA,
            axisB,
            centerB + math.sin(angle) * radiusB
        )
    end

    return points, largestAxis, axisPosition, localHit
end

local function getPhysicsLocalPosition(entity, bone, worldPosition)
    if not IsValid(entity) then return worldPosition end

    local physicsObject = entity:GetPhysicsObjectNum(bone or 0)
    if IsValid(physicsObject) then
        return physicsObject:WorldToLocal(worldPosition)
    end

    if entity:IsWorld() then return worldPosition end
    return entity:WorldToLocal(worldPosition)
end

local function addRopePart(controller, entity, hideVisual)
    if not IsValid(entity) then return end
    if hideVisual then
        entity:SetNoDraw(true)
    end
    controller.RopeParts = controller.RopeParts or {}
    controller.RopeParts[#controller.RopeParts + 1] = entity
end

local function createKeyframeRope(controller, entity1, position1, bone1, entity2, position2, bone2, slack, rigid)
    local keyValues = {
        Slack = math.floor(slack or 0),
        Subdiv = rigid and 1 or 2,
        Type = rigid and 2 or 0,
        Collide = 0,
        UseWind = 0,
        TextureScale = 1,
        Width = cordWidth
    }

    local rope = constraint.CreateKeyframeRope(
        (position1 + position2) * 0.5,
        cordWidth,
        cordMaterial,
        controller,
        entity1,
        getPhysicsLocalPosition(entity1, bone1, position1),
        bone1 or 0,
        entity2,
        getPhysicsLocalPosition(entity2, bone2, position2),
        bone2 or 0,
        keyValues
    )

    if not IsValid(rope) then return false end
    addRopePart(controller, rope, true)
    return true
end

local function createNativeTether(controller, target, targetBone, endPosition)
    local world = game.GetWorld()
    local startPosition = controller.ThrowStart
    local startLocal = getPhysicsLocalPosition(world, 0, startPosition)
    local endLocal = getPhysicsLocalPosition(target, targetBone, endPosition)
    local distance = startPosition:Distance(endPosition)
    local slack = math.Clamp(distance * 0.075, 6, 36)

    local constraintEntity, ropeEntity = constraint.Rope(
        world,
        target,
        0,
        targetBone or 0,
        startLocal,
        endLocal,
        distance,
        slack,
        0,
        cordWidth,
        cordMaterial,
        false,
        cordColor
    )

    if IsValid(constraintEntity) then
        addRopePart(controller, constraintEntity)
    end

    if IsValid(ropeEntity) then
        addRopePart(controller, ropeEntity, true)
    end

    if IsValid(constraintEntity) or IsValid(ropeEntity) then
        return true
    end

    return createKeyframeRope(
        controller,
        world,
        startPosition,
        0,
        target,
        endPosition,
        targetBone or 0,
        slack,
        false
    )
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
    self.RopeParts = {}
    self.LastSimulation = CurTime()
    self.NextNetworkUpdate = 0
    self.NextPositionUpdate = 0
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
    self:SetStartPosition(origin)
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
        self:FinalizeThrow(trace.HitPos, trace.Entity, trace.PhysicsBone or 0)
        return
    end

    self.ProjectilePosition = newPosition
    self.FlightDistance = self.FlightDistance + oldPosition:Distance(newPosition)
    self.FlightTime = self.FlightTime + deltaTime
end

function ENT:FinalizeThrow(hitPosition, hitEntity, hitBone)
    if not SERVER or not self:GetIsFlying() then return end

    local target = IsValid(hitEntity) and hitEntity or game.GetWorld()
    local targetBone = math.max(tonumber(hitBone) or 0, 0)

    if target:IsPlayer() or target:IsNPC() then
        target = game.GetWorld()
        targetBone = 0
    end

    if target:IsWorld() then
        targetBone = 0
    end

    local wrapPoints, wrapAxis, wrapAxisPosition, wrapLocalHit = getWrapData(target, hitPosition)
    local wrapped = wrapPoints ~= nil
    local endPosition = wrapped and target:LocalToWorld(wrapPoints[1]) or hitPosition

    self:SetTargetEntity(target)
    self:SetTargetIsWorld(target:IsWorld())
    self:SetTargetBone(targetBone)
    self:SetTargetLocalPosition(target:IsWorld() and endPosition or target:WorldToLocal(endPosition))
    self:SetWrapAxis(wrapAxis or 0)
    self:SetWrapAxisPosition(wrapAxisPosition or 0)
    self:SetWrapLocalHit(wrapLocalHit or vector_origin)
    self:SetWrapped(wrapped)
    self:SetIsFlying(false)

    createNativeTether(self, target, targetBone, endPosition)

    if wrapped then
        for index = 1, #wrapPoints do
            local nextIndex = index % #wrapPoints + 1
            local firstPosition = target:LocalToWorld(wrapPoints[index])
            local secondPosition = target:LocalToWorld(wrapPoints[nextIndex])
            createKeyframeRope(
                self,
                target,
                firstPosition,
                targetBone,
                target,
                secondPosition,
                targetBone,
                0,
                true
            )
        end
    end

    self:SetNW2Vector("RopePoint1", self.ThrowStart)
    self:SetNW2Vector("RopePoint2", endPosition)
    self:SetPos((self.ThrowStart + endPosition) * 0.5)
    self.NextPositionUpdate = CurTime() + 0.2

    if wrapped then
        self:EmitSound("physics/metal/metal_box_impact_soft2.wav", 48, math.random(106, 118))
    else
        self:EmitSound("physics/cardboard/cardboard_box_impact_soft2.wav", 44, math.random(96, 108))
    end
end

function ENT:GetTargetWorldPosition()
    local localPosition = self:GetTargetLocalPosition()
    if self:GetTargetIsWorld() then return localPosition end

    local target = self:GetTargetEntity()
    if not IsValid(target) then return end
    return target:LocalToWorld(localPosition)
end

function ENT:Think()
    local now = CurTime()

    if self:GetIsFlying() then
        local elapsed = math.Clamp(now - (self.LastSimulation or now), 0, 0.06)
        self.LastSimulation = now
        local steps = math.Clamp(math.ceil(elapsed / simulationInterval), 1, 2)
        local stepTime = elapsed / steps

        for index = 1, steps do
            self:AdvanceProjectile(stepTime)
            if not self:GetIsFlying() then
                self:NextThink(now + 0.2)
                return true
            end
        end

        if self.FlightDistance >= maximumFlightDistance or self.FlightTime >= maximumFlightTime then
            local floorTrace = util.TraceLine({
                start = self.ProjectilePosition,
                endpos = self.ProjectilePosition - Vector(0, 0, 320),
                filter = self.TraceFilter,
                mask = MASK_SOLID
            })

            if floorTrace.Hit then
                self:FinalizeThrow(floorTrace.HitPos, floorTrace.Entity, floorTrace.PhysicsBone or 0)
            else
                self:FinalizeThrow(self.ProjectilePosition, game.GetWorld(), 0)
            end

            self:NextThink(now + 0.2)
            return true
        end

        if now >= self.NextNetworkUpdate then
            self:SetNW2Vector("RopePoint1", self.ThrowStart)
            self:SetNW2Vector("RopePoint2", self.ProjectilePosition)
            self:SetPos(self.ProjectilePosition)
            self.NextNetworkUpdate = now + networkInterval
        end

        self:NextThink(now + simulationInterval)
        return true
    end

    local targetPosition = self:GetTargetWorldPosition()
    if not targetPosition then
        self:Remove()
        return
    end

    if now >= self.NextPositionUpdate then
        local center = (self:GetStartPosition() + targetPosition) * 0.5
        if self:GetPos():DistToSqr(center) > 16 then
            self:SetPos(center)
        end
        local previousNetworkPosition = self.LastNetworkTargetPosition
        if not previousNetworkPosition or previousNetworkPosition:DistToSqr(targetPosition) > 1 then
            self:SetNW2Vector("RopePoint2", targetPosition)
            self.LastNetworkTargetPosition = targetPosition
        end

        self.NextPositionUpdate = now + 0.2
    end

    self:NextThink(now + 0.2)
    return true
end

function ENT:OnRemove()
    for _, part in ipairs(self.RopeParts or {}) do
        if IsValid(part) then
            part:Remove()
        end
    end

    self.RopeParts = nil
end
