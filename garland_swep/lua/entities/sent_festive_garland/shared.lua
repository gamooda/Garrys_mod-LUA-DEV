ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Festive Garland Rope"
ENT.Spawnable = false
ENT.AdminOnly = false
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "OwnerPlayer")
end