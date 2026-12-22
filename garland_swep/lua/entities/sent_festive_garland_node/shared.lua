ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Festive Garland Rope Link"
ENT.Spawnable = false
ENT.AdminOnly = false

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "Garland")
    self:NetworkVar("Entity", 1, "OwnerPlayer")
    self:NetworkVar("Int", 0, "NodeIndex")
end