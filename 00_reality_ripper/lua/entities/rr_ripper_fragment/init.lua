AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
    self:SetModel("models/props_debris/concrete_chunk05g.mdl")

    local size = math.Clamp(self:GetNW2Float("RRSize", 28), 16, 36)
    local half = size * 0.5
    local initialized = false

    if istable(self.RRChunkPoints) and #self.RRChunkPoints >= 4 then
        local ok = pcall(function()
            self:PhysicsInitConvex(self.RRChunkPoints)
        end)

        initialized = ok and IsValid(self:GetPhysicsObject())
    end

    if not initialized then
        self:PhysicsInitBox(Vector(-half, -half, -half), Vector(half, half, half))
    end

    self:SetMoveType(MOVETYPE_VPHYSICS)
    self:SetSolid(SOLID_VPHYSICS)
    self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
    self:DrawShadow(true)

    local physics = self:GetPhysicsObject()

    if IsValid(physics) then
        physics:EnableMotion(true)
        physics:SetMass(12)
        physics:Wake()
    else
        ErrorNoHalt("[Reality Ripper] Fragment has no VPhysics object.\\n")
    end
end