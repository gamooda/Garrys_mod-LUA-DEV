ENT.Type 			= "anim"
ENT.Base 			= "base_anim"
ENT.PrintName		= "Hydrogen Peroxide"
ENT.Category		= "Other"

ENT.Spawnable		= true
ENT.AdminOnly = false
ENT.DoNotDuplicate = false

if SERVER then

AddCSLuaFile()

function ENT:SpawnFunction(ply, tr)

	if (!tr.Hit) then return end
		
	local SpawnPos = tr.HitPos + tr.HitNormal * 2
	
	local ent = ents.Create("item_smod_hp")
	
	ent:SetPos(SpawnPos)
	ent:Spawn()
	ent:Activate()
	
	return ent
end

function ENT:Initialize()
	
	self:SetModel("models/props_questionableethics/qe_gas_cylinder.mdl")
	
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	self:DrawShadow(false)
	
	self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
	
	self:SetMaterial("models/props_questionableethics/qe_gas_cylinder8")
	self:SetSubMaterial(0,"models/props_questionableethics/qe_gas_cylinder8")
	
	local phys = self:GetPhysicsObject()
	if (phys:IsValid()) then
		phys:Wake()
	end

	self:SetUseType(SIMPLE_USE)
end

function ENT:PhysicsCollide(data, phys)
	if data.DeltaTime > 0.2 then
		if data.Speed > 250 then
			self:EmitSound("physics/metal/metal_box_impact_hard" .. math.random(1, 3) .. ".wav", 75, math.random(90,110), 0.5)
		else
			self:EmitSound("physics/metal/metal_box_impact_soft" .. math.random(1, 3) .. ".wav", 75, math.random(90,110), 0.2)
		end
	end
end

function ENT:OnTakeDamage( damage )
	self:TakePhysicsDamage(damage)
end

function ENT:Use(activator, caller)
	if activator:IsPlayer()then
		activator:GiveAmmo(100, "hydrogen_peroxide")
		self:Remove()
	end
end
end

if CLIENT then

function ENT:Draw()
	
	self:DrawModel()
	
	local ledcolor = Color(230, 45, 45, 255)

  	local TargetPos = self:GetPos() + self:GetUp() * 20 + self:GetRight() * -2.2 + self:GetForward() * -4.9

	local FixAngles = self:GetAngles()
	local FixRotation = Vector(20, -90, 0)
	
	FixAngles:RotateAroundAxis(FixAngles:Right(), FixRotation.x)
	FixAngles:RotateAroundAxis(FixAngles:Up(), FixRotation.y)
	FixAngles:RotateAroundAxis(FixAngles:Forward(), FixRotation.z)
	
	cam.Start3D2D(TargetPos, FixAngles, .07)
		draw.SimpleText("Hydrogen", "DermaLarge", 31, -30, ledcolor, 1, 1)
		draw.SimpleText("Peroxide", "DermaLarge", 31, 0, ledcolor, 1, 1)
	cam.End3D2D()
end
end