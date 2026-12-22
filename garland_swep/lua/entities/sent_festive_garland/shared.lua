ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Festive Garland"
ENT.Spawnable = false
ENT.AdminOnly = false
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "StartEntity")
    self:NetworkVar("Entity", 1, "EndEntity")
    self:NetworkVar("Entity", 2, "OwnerPlayer")
    self:NetworkVar("Entity", 3, "FlightEntity")
    self:NetworkVar("Vector", 0, "StartOffset")
    self:NetworkVar("Vector", 1, "EndOffset")
    self:NetworkVar("Int", 0, "Mode")
end

function ENT:GetAnchorPosition(isStart)
    local anchor = isStart and self:GetStartEntity() or self:GetEndEntity()
    local offset = isStart and self:GetStartOffset() or self:GetEndOffset()

    if not IsValid(anchor) then
        return self:GetPos()
    end

    if anchor:IsWorld() then
        return offset
    end

    return anchor:LocalToWorld(offset)
end