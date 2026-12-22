ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Festive Garland"
ENT.Spawnable = false
ENT.AdminOnly = false
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "OwnerPlayer")
    self:NetworkVar("Int", 0, "Mode")
end