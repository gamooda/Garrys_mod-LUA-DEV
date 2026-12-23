ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Festive Garland"
ENT.Spawnable = false
ENT.AdminOnly = false
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "OwnerPlayer")
    self:NetworkVar("Entity", 1, "TargetEntity")
    self:NetworkVar("Int", 0, "PatternSeed")
    self:NetworkVar("Int", 1, "AnimationMode")
    self:NetworkVar("Int", 2, "TargetBone")
    self:NetworkVar("Int", 3, "WrapAxis")
    self:NetworkVar("Bool", 0, "IsFlying")
    self:NetworkVar("Bool", 1, "Wrapped")
    self:NetworkVar("Bool", 2, "TargetIsWorld")
    self:NetworkVar("Float", 0, "AnimationSpeed")
    self:NetworkVar("Float", 1, "AnimationPhase")
    self:NetworkVar("Float", 2, "WrapAxisPosition")
    self:NetworkVar("Vector", 0, "StartPosition")
    self:NetworkVar("Vector", 1, "TargetLocalPosition")
    self:NetworkVar("Vector", 2, "WrapLocalHit")
end
