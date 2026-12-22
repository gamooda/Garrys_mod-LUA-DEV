include("shared.lua")

local wireMaterial = Material("cable/cable2")
local glowMaterial = Material("sprites/light_glow02_add")
local coreMaterial = Material("sprites/glow04_noz")

local bulbPalette = {
    Color(255, 45, 55),
    Color(75, 255, 100),
    Color(70, 150, 255),
    Color(255, 220, 65),
    Color(220, 75, 255),
    Color(65, 235, 255),
    Color(255, 135, 45)
}

local nodeCount = 28

function ENT:UpdateRope()
    local startEntity = self:GetStartEntity()
    local endEntity = self:GetEndEntity()

    if not IsValid(startEntity) or not IsValid(endEntity) then return end

    local startPos = self:GetAnchorPosition(true)
    local endPos = self:GetAnchorPosition(false)
    local distance = startPos:Distance(endPos)

    if not self.Points then
        self.Points = {}
        self.PreviousPoints = {}

        for i = 1, nodeCount + 1 do
            local fraction = (i - 1) / nodeCount
            local sag = math.sin(fraction * math.pi) * math.min(distance * 0.08, 90)
            local point = LerpVector(fraction, startPos, endPos) - Vector(0, 0, sag)
            self.Points[i] = point
            self.PreviousPoints[i] = point
        end
    end

    local restLength = self:GetNWFloat("RestLength", 0)
    if restLength <= 0 then
        restLength = distance + math.max(8, distance * 0.02)
    else
        restLength = math.max(restLength, distance + 5)
    end

    local segmentLength = restLength / nodeCount
    local deltaTime = math.min(FrameTime(), 0.025)
    local gravity = Vector(0, 0, -570)

    for i = 2, nodeCount do
        local current = self.Points[i]
        local velocity = (current - self.PreviousPoints[i]) * 0.986
        self.PreviousPoints[i] = current
        self.Points[i] = current + velocity + gravity * (deltaTime * deltaTime)
    end

    self.Points[1] = startPos
    self.Points[nodeCount + 1] = endPos

    self.CollisionFrame = (self.CollisionFrame or 0) + 1
    if self.CollisionFrame % 2 == 0 then
        local filter = {self, startEntity, endEntity}
        for i = 2, nodeCount do
            local previous = self.PreviousPoints[i]
            local current = self.Points[i]
            local trace = util.TraceHull({
                start = previous,
                endpos = current,
                mins = Vector(-2, -2, -2),
                maxs = Vector(2, 2, 2),
                filter = filter,
                mask = MASK_SOLID
            })

            if trace.Hit then
                local corrected = trace.HitPos + trace.HitNormal * 2
                self.Points[i] = corrected
                self.PreviousPoints[i] = corrected
            end
        end
    end

    for iteration = 1, 6 do
        self.Points[1] = startPos
        self.Points[nodeCount + 1] = endPos

        for i = 1, nodeCount do
            local first = self.Points[i]
            local second = self.Points[i + 1]
            local difference = second - first
            local currentLength = difference:Length()

            if currentLength > 0 then
                local correction = difference * ((currentLength - segmentLength) / currentLength)

                if i == 1 then
                    self.Points[i + 1] = second - correction
                elseif i == nodeCount then
                    self.Points[i] = first + correction
                else
                    self.Points[i] = first + correction * 0.5
                    self.Points[i + 1] = second - correction * 0.5
                end
            end
        end
    end

    self.Points[1] = startPos
    self.Points[nodeCount + 1] = endPos
    self.CurrentRopeLength = restLength
end

function ENT:GetRopePoint(fraction)
    if not self.Points then return self:GetPos() end

    local scaled = math.Clamp(fraction, 0, 1) * nodeCount
    local index = math.floor(scaled) + 1
    if index >= nodeCount + 1 then
        return self.Points[nodeCount + 1]
    end

    return LerpVector(scaled - index + 1, self.Points[index], self.Points[index + 1])
end

local function getBulbColor(index, count, mode, time)
    local base = bulbPalette[(index - 1) % #bulbPalette + 1]
    local intensity = 1

    if mode == 2 then
        base = HSVToColor((time * 48 + index * 17) % 360, 0.92, 1)
    elseif mode == 3 then
        local runner = math.floor(time * 8) % count + 1
        local difference = math.abs(index - runner)
        difference = math.min(difference, count - difference)
        intensity = difference == 0 and 1 or difference == 1 and 0.52 or 0.12
    elseif mode == 4 then
        intensity = 0.28 + 0.72 * (0.5 + 0.5 * math.sin(time * 7 + index * 2.3))
    end

    return Color(
        math.floor(base.r * intensity),
        math.floor(base.g * intensity),
        math.floor(base.b * intensity),
        255
    ), intensity
end

function ENT:Draw()
    self:UpdateRope()
    if not self.Points then return end

    render.SetMaterial(wireMaterial)
    for i = 1, nodeCount do
        render.DrawBeam(self.Points[i], self.Points[i + 1], 2.7, 0, 1, Color(35, 29, 24, 255))
    end

    local mode = math.Clamp(self:GetMode(), 1, 4)
    local time = CurTime()
    local length = self.CurrentRopeLength or self:GetNWFloat("RestLength", 300)
    local bulbCount = math.Clamp(math.floor(length / 42), 8, 36)
    local bulbPositions = {}

    render.SetMaterial(glowMaterial)

    for i = 1, bulbCount do
        local fraction = (i - 1) / math.max(1, bulbCount - 1)
        local position = self:GetRopePoint(fraction)
        local color, intensity = getBulbColor(i, bulbCount, mode, time)
        bulbPositions[i] = {position, color, intensity}
        render.DrawSprite(position, 19, 19, Color(color.r, color.g, color.b, 90))
        render.DrawSprite(position, 10, 10, color)

        render.SetMaterial(coreMaterial)
        render.DrawSprite(position, 4.5, 4.5, Color(255, 255, 245, math.floor(210 * intensity)))
        render.SetMaterial(glowMaterial)
    end

    local lightCount = 4
    for i = 1, lightCount do
        local bulbIndex = math.Clamp(math.floor((i - 0.5) * bulbCount / lightCount) + 1, 1, bulbCount)
        local bulb = bulbPositions[bulbIndex]

        if bulb then
            local position = bulb[1]
            local color = bulb[2]
            local intensity = bulb[3]
            local light = DynamicLight(self:EntIndex() * 8 + i)

            if light then
                light.pos = position
                light.r = color.r
                light.g = color.g
                light.b = color.b
                light.brightness = 1.15 * intensity
                light.decay = 520
                light.size = 175 * math.max(0.3, intensity)
                light.dietime = CurTime() + 0.12
            end
        end
    end
end

function ENT:DrawTranslucent()
    self:Draw()
end