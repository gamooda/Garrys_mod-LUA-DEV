AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local maxNodes = 48
local targetSpacing = 7
local collisionRadius = 2.8
local maxWraps = 10

cleanup.Register("festive_garlands")

local function makeTraceFilter(owner, controller, startEntity, endEntity)
    local filter = {owner, controller}

    if IsValid(startEntity) and not startEntity:IsWorld() then
        filter[#filter + 1] = startEntity
    end

    if IsValid(endEntity) and not endEntity:IsWorld() and endEntity ~= startEntity then
        filter[#filter + 1] = endEntity
    end

    return filter
end

local function traceRopeSegment(startPosition, endPosition, filter)
    return util.TraceHull({
        start = startPosition,
        endpos = endPosition,
        mins = Vector(-collisionRadius, -collisionRadius, -collisionRadius),
        maxs = Vector(collisionRadius, collisionRadius, collisionRadius),
        filter = filter,
        mask = MASK_SOLID
    })
end

local function getBendPoint(trace, first, second)
    if not trace.Hit or trace.HitSky or trace.StartSolid then return end

    local point = trace.HitPos + trace.HitNormal * (collisionRadius + 1.5)
    if point:Distance(first) < 14 or point:Distance(second) < 14 then return end

    return point
end

local function buildPath(startPosition, endPosition, owner, controller, startEntity, endEntity)
    local points = {startPosition}
    local filter = makeTraceFilter(owner, controller, startEntity, endEntity)
    local current = startPosition

    for index = 1, maxWraps do
        local trace = traceRopeSegment(current, endPosition, filter)
        local bend = getBendPoint(trace, current, endPosition)

        if not bend then
            trace = traceRopeSegment(endPosition, current, filter)
            bend = getBendPoint(trace, endPosition, current)
        end

        if not bend then break end
        if bend:DistToSqr(current) < 196 then break end

        points[#points + 1] = bend
        current = bend
    end

    points[#points + 1] = endPosition
    return points
end

local function measurePath(points)
    local lengths = {}
    local total = 0

    for index = 1, #points - 1 do
        local length = points[index]:Distance(points[index + 1])
        lengths[index] = length
        total = total + length
    end

    return lengths, total
end

local function pointOnPath(points, lengths, distance)
    local remaining = distance

    for index = 1, #lengths do
        local length = lengths[index]
        if remaining <= length then
            return LerpVector(math.Clamp(remaining / math.max(length, 0.001), 0, 1), points[index], points[index + 1])
        end
        remaining = remaining - length
    end

    return points[#points]
end

local function resolveEndpoint(endpoint)
    if not endpoint or not IsValid(endpoint.entity) then return end

    if endpoint.entity:IsWorld() then
        return endpoint.worldPosition, endpoint.worldHitPosition
    end

    local physics = endpoint.entity:GetPhysicsObjectNum(endpoint.bone)
    if not IsValid(physics) then return end

    return physics:LocalToWorld(endpoint.localPosition), physics:LocalToWorld(endpoint.localHitPosition)
end

local function attachEndpoint(target, bone, node, hitPosition)
    if not IsValid(target) or not IsValid(node) then return false end

    local localPosition = node:WorldToLocal(hitPosition)
    local joint = constraint.Ballsocket(target, node, bone, 0, localPosition, 0, 0, 1)

    return IsValid(joint)
end

function ENT:Initialize()
    self:SetModel("models/hunter/blocks/cube025x025.mdl")
    self:SetMoveType(MOVETYPE_NONE)
    self:SetSolid(SOLID_NONE)
    self:DrawShadow(false)
    self.Nodes = {}
end

function ENT:BuildChain(startEndpoint, endEndpoint, owner)
    if not SERVER or not IsValid(owner) then return false end

    local startPosition, startHit = resolveEndpoint(startEndpoint)
    local endPosition, endHit = resolveEndpoint(endEndpoint)

    if not startPosition or not endPosition then return false end

    local path = buildPath(
        startPosition,
        endPosition,
        owner,
        self,
        startEndpoint.entity,
        endEndpoint.entity
    )

    local pathLengths, pathLength = measurePath(path)
    if pathLength < 28 then return false end

    local sag = math.min(pathLength * 0.045, 28)
    local nodeCount = math.Clamp(math.ceil((pathLength + sag * 0.7) / targetSpacing) + 1, 8, maxNodes)
    local created = {}
    local previous

    for index = 1, nodeCount do
        local fraction = (index - 1) / (nodeCount - 1)
        local pathPosition = pointOnPath(path, pathLengths, fraction * pathLength)
        local saggedPosition = pathPosition - Vector(0, 0, math.sin(fraction * math.pi) * sag)
        local position = saggedPosition
        local positionTrace = traceRopeSegment(pathPosition, saggedPosition, makeTraceFilter(
            owner,
            self,
            startEndpoint.entity,
            endEndpoint.entity
        ))

        if positionTrace.Hit then
            position = positionTrace.HitPos + positionTrace.HitNormal * (collisionRadius + 0.5)
        end

        local node = ents.Create("sent_festive_garland_node")
        if not IsValid(node) then
            for _, item in ipairs(created) do
                if IsValid(item) then item:Remove() end
            end
            return false
        end

        node:SetPos(position)
        node:SetGarland(self)
        node:SetOwnerPlayer(owner)
        node:SetNodeIndex(index)
        node:Spawn()
        node:Activate()
        self:DeleteOnRemove(node)

        local physics = node:GetPhysicsObject()
        if not IsValid(physics) then
            node:Remove()
            for _, item in ipairs(created) do
                if IsValid(item) then item:Remove() end
            end
            return false
        end

        physics:SetMass(math.Clamp(8 / nodeCount, 0.16, 0.65))
        physics:SetDamping(0.35, 0.9)
        physics:SetMaterial("rubber")
        physics:EnableGravity(true)
        physics:Wake()

        if IsValid(previous) then
            local jointPosition = (previous:GetPos() + node:GetPos()) * 0.5
            local joint = constraint.Ballsocket(
                previous,
                node,
                0,
                0,
                node:WorldToLocal(jointPosition),
                0,
                0,
                1
            )

            if not IsValid(joint) then
                node:Remove()
                for _, item in ipairs(created) do
                    if IsValid(item) then item:Remove() end
                end
                return false
            end
        end

        created[#created + 1] = node
        previous = node
    end

    if not attachEndpoint(startEndpoint.entity, startEndpoint.bone, created[1], startHit) then
        for _, item in ipairs(created) do
            if IsValid(item) then item:Remove() end
        end
        return false
    end

    if not attachEndpoint(endEndpoint.entity, endEndpoint.bone, created[#created], endHit) then
        for _, item in ipairs(created) do
            if IsValid(item) then item:Remove() end
        end
        return false
    end

    self.Nodes = created
    return true
end

function ENT:Think()
    local minimum
    local maximum
    local validCount = 0

    for _, node in ipairs(self.Nodes or {}) do
        if IsValid(node) then
            local position = node:GetPos()

            if not minimum then
                minimum = Vector(position.x, position.y, position.z)
                maximum = Vector(position.x, position.y, position.z)
            else
                minimum.x = math.min(minimum.x, position.x)
                minimum.y = math.min(minimum.y, position.y)
                minimum.z = math.min(minimum.z, position.z)
                maximum.x = math.max(maximum.x, position.x)
                maximum.y = math.max(maximum.y, position.y)
                maximum.z = math.max(maximum.z, position.z)
            end

            validCount = validCount + 1
        end
    end

    if validCount < 2 then
        self:Remove()
        return
    end

    self:SetPos((minimum + maximum) * 0.5)
    self:NextThink(CurTime() + 0.15)
    return true
end

function ENT:OnRemove()
    for _, node in ipairs(self.Nodes or {}) do
        if IsValid(node) then
            node:Remove()
        end
    end
end