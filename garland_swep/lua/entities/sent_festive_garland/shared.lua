ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Festive Garland Cord"
ENT.Spawnable = false
ENT.AdminOnly = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "OwnerPlayer")
    self:NetworkVar("Entity", 1, "StartEntity")
    self:NetworkVar("Entity", 2, "EndEntity")
    self:NetworkVar("Vector", 0, "StartOffset")
    self:NetworkVar("Vector", 1, "EndOffset")
    self:NetworkVar("Int", 0, "StartBone")
    self:NetworkVar("Int", 1, "EndBone")
    self:NetworkVar("Int", 2, "PointCount")
    self:NetworkVar("Int", 3, "PatternSeed")
    self:NetworkVar("Float", 0, "SegmentLength")
end