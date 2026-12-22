include("shared.lua")

local materialCache = {}
local cordWidth = 2.0

local function makeRandom(seed)
    local state = math.max(seed % 2147483647, 1)

    return function(limit)
        state = (state * 48271) % 2147483647
        return (state % limit) + 1
    end
end

local function getCordMaterial(seed)
    seed = math.max(seed or 1, 1)
    local slot = (seed % 128) + 1

    if materialCache[slot] then
        return materialCache[slot]
    end

    local random = makeRandom(slot * 9973)
    local styles = {
        {Color(24, 36, 27), Color(202, 47, 48), Color(215, 174, 91), Color(72, 111, 69)},
        {Color(25, 31, 43), Color(223, 205, 151), Color(177, 48, 51), Color(78, 113, 139)},
        {Color(43, 34, 26), Color(206, 174, 113), Color(83, 119, 73), Color(174, 59, 45)},
        {Color(27, 34, 35), Color(190, 195, 180), Color(67, 120, 106), Color(191, 90, 55)},
        {Color(38, 29, 43), Color(193, 157, 208), Color(213, 180, 112), Color(79, 112, 135)},
        {Color(30, 34, 24), Color(205, 190, 131), Color(115, 139, 78), Color(170, 65, 52)}
    }

    local style = styles[(slot % #styles) + 1]
    local stripeWidth = 5 + random(5)
    local stripeSlant = 12 + random(12)
    local stripeOffset = random(28)
    local rtName = "FestiveCordRT_" .. slot
    local materialName = "FestiveCordMaterial_" .. slot
    local texture = GetRenderTarget(rtName, 128, 32, false)

    render.PushRenderTarget(texture)
    render.Clear(style[1].r, style[1].g, style[1].b, 255, true, true)
    cam.Start2D()
    draw.NoTexture()

    surface.SetDrawColor(style[4].r, style[4].g, style[4].b, 255)
    surface.DrawRect(0, 0, 128, 2)
    surface.DrawRect(0, 30, 128, 2)

    for index = -2, 7 do
        local x = index * 32 + stripeOffset
        local color = index % 2 == 0 and style[2] or style[3]

        surface.SetDrawColor(color.r, color.g, color.b, 255)
        surface.DrawPoly({
            {x = x, y = 0},
            {x = x + stripeWidth, y = 0},
            {x = x + stripeWidth + stripeSlant, y = 32},
            {x = x + stripeSlant, y = 32}
        })

        surface.SetDrawColor(style[4].r, style[4].g, style[4].b, 255)
        surface.DrawPoly({
            {x = x + 11, y = 0},
            {x = x + 13, y = 0},
            {x = x + 13 + stripeSlant, y = 32},
            {x = x + 11 + stripeSlant, y = 32}
        })
    end

    cam.End2D()
    render.PopRenderTarget()

    local material = CreateMaterial(materialName, "UnlitGeneric", {
        ["$basetexture"] = texture:GetName(),
        ["$vertexcolor"] = "1",
        ["$vertexalpha"] = "1",
        ["$nolod"] = "1"
    })

    materialCache[slot] = material
    return material
end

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

local function drawCord(points, material, width)
    if #points < 2 then return end

    local smoothed = smoothPoints(points, 3)
    if #smoothed < 2 then return end

    render.SetMaterial(material)
    render.StartBeam(#smoothed)

    local textureCoordinate = 0
    local previousPosition

    for _, position in ipairs(smoothed) do
        if previousPosition then
            textureCoordinate = textureCoordinate + previousPosition:Distance(position) / 22
        end

        render.AddBeam(position, width or cordWidth, textureCoordinate, color_white)
        previousPosition = position
    end

    render.EndBeam()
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

        local padding = Vector(12, 12, 12)
        self:SetRenderBounds(minimum - padding, maximum + padding)
    end

    self:SetNextClientThink(CurTime() + 0.01)
    return true
end

function ENT:Draw()
    local points = self:GetDisplayPoints()
    if #points < 2 then return end

    drawCord(points, getCordMaterial(self:GetPatternSeed()), cordWidth)
end

function ENT:DrawTranslucent()
    self:Draw()
end

local function getWorldAnchor(entity, bone, offset)
    if not IsValid(entity) then return end
    if entity:IsWorld() then return offset end

    local physics = entity:GetPhysicsObjectNum(bone)
    if not IsValid(physics) then return end

    return physics:LocalToWorld(offset)
end

local function getPreviewEndpoint(trace, owner)
    if not trace.Hit or trace.HitSky or not IsValid(trace.Entity) or trace.Entity:IsPlayer() then
        return owner:GetShootPos() + owner:GetAimVector() * 768, nil
    end

    local normal = trace.HitNormal
    if normal:LengthSqr() < 0.001 then
        normal = Vector(0, 0, 1)
    else
        normal = normal:GetNormalized()
    end

    return trace.HitPos + normal * 2.4, trace.Entity
end

local function getPreviewPath(startPosition, endPosition, owner, weapon, startEntity, endEntity)
    local path = {startPosition}
    local filter = {owner, weapon}

    local current = startPosition

    for index = 1, 10 do
        local trace = util.TraceHull({
            start = current,
            endpos = endPosition,
            mins = Vector(-1.8, -1.8, -1.8),
            maxs = Vector(1.8, 1.8, 1.8),
            filter = filter,
            mask = MASK_SOLID
        })

        if not trace.Hit or trace.StartSolid or trace.HitSky then break end

        local bend = trace.HitPos + trace.HitNormal * 4.3
        if bend:Distance(current) < 14 or bend:Distance(endPosition) < 14 then break end

        path[#path + 1] = bend
        current = bend
    end

    path[#path + 1] = endPosition
    return path
end

local function samplePreviewPath(path, distance)
    local lengths = {}
    local totalLength = 0

    for index = 1, #path - 1 do
        local length = path[index]:Distance(path[index + 1])
        lengths[index] = length
        totalLength = totalLength + length
    end

    local count = math.Clamp(math.ceil(totalLength / 18) + 1, 12, 48)
    local points = {}
    local sag = math.min(totalLength * 0.045, 28)

    for index = 1, count do
        local fraction = (index - 1) / (count - 1)
        local remaining = fraction * totalLength
        local point = path[#path]

        for segment = 1, #lengths do
            if remaining <= lengths[segment] then
                point = LerpVector(
                    math.Clamp(remaining / math.max(lengths[segment], 0.001), 0, 1),
                    path[segment],
                    path[segment + 1]
                )
                break
            end
            remaining = remaining - lengths[segment]
        end

        local sagged = point - Vector(0, 0, math.sin(fraction * math.pi) * sag)
        local trace = util.TraceHull({
            start = point,
            endpos = sagged,
            mins = Vector(-1.5, -1.5, -1.5),
            maxs = Vector(1.5, 1.5, 1.5),
            filter = {LocalPlayer()},
            mask = MASK_SOLID
        })

        if trace.Hit and not trace.StartSolid then
            sagged = trace.HitPos + trace.HitNormal * 1.8
        end

        points[index] = sagged
    end

    return points
end

hook.Add("PostDrawTranslucentRenderables", "FestiveGarlandPlacementPreview", function(depth, skybox)
    if skybox then return end

    local owner = LocalPlayer()
    if not IsValid(owner) then return end

    local weapon = owner:GetActiveWeapon()
    if not IsValid(weapon) or weapon:GetClass() ~= "weapon_festive_garland" then return end
    if not weapon:GetPendingRopeStart() then return end

    local startEntity = weapon:GetPendingEntity()
    if not IsValid(startEntity) then return end

    local startPosition = getWorldAnchor(
        startEntity,
        weapon:GetPendingBone(),
        weapon:GetPendingOffset()
    )

    if not startPosition then return end

    local trace = owner:GetEyeTrace()
    local endPosition, endEntity = getPreviewEndpoint(trace, owner)
    if not endPosition or startPosition:Distance(endPosition) < 8 then return end

    local path = getPreviewPath(
        startPosition,
        endPosition,
        owner,
        weapon,
        startEntity,
        endEntity
    )

    local points = samplePreviewPath(path, startPosition:Distance(endPosition))
    drawCord(points, getCordMaterial(weapon:GetPendingPatternSeed()), 2.2)
end)