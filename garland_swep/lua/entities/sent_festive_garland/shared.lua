ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Festive Garland"
ENT.Spawnable = false
ENT.AdminOnly = false
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "OwnerPlayer")
    self:NetworkVar("Int", 0, "PointCount")
    self:NetworkVar("Int", 1, "PatternSeed")
    self:NetworkVar("Int", 2, "AnimationMode")
    self:NetworkVar("Bool", 0, "IsFlying")
    self:NetworkVar("Bool", 1, "Wrapped")
    self:NetworkVar("Float", 0, "AnimationSpeed")
    self:NetworkVar("Float", 1, "AnimationPhase")
end