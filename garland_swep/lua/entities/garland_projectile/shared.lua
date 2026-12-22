ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Garland Anchor"
ENT.Spawnable = false
ENT.AdminOnly = false

function ENT:SetupDataTables()
    self:NetworkVar("Entity", 0, "Thrower")
    self:NetworkVar("Entity", 1, "Cable")
end