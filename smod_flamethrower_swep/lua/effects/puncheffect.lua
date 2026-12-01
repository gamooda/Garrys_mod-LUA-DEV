function EFFECT:Init(data)
	
	self.WeaponEnt 		= data:GetEntity()
	self.Attachment 	= data:GetAttachment()
	
	self.Position 		= self:GetTracerShootPos(data:GetOrigin(), self.WeaponEnt, self.Attachment)
	self.Forward 		= data:GetNormal()
	self.Angle 			= self.Forward:Angle()
	self.Right 			= self.Angle:Right()
	self.Up 			= self.Angle:Up()
	
	local emitter 		= ParticleEmitter(self.Position)
	local particle = emitter:Add("effects/strider_bulge_dudv", self.Position + 8 * self.Forward)
	particle:SetVelocity(350 * self.Forward + 1.1 * self.WeaponEnt:GetOwner():GetVelocity())
	particle:SetAirResistance(160)
	particle:SetDieTime(0.01)
	particle:SetStartAlpha(255)
	particle:SetEndAlpha(255)
	particle:SetStartSize(5)
	particle:SetEndSize(50)
	particle:SetRoll(math.Rand(180, 480))
	particle:SetRollDelta(math.Rand(-1, 1))
	particle:SetColor(255, 255, 255)
			
	local particle = emitter:Add("effects/strider_bulge_dudv", self.Position + 8 * self.Forward)
	particle:SetVelocity(350 * self.Forward + 1.1 * self.WeaponEnt:GetOwner():GetVelocity())
	particle:SetAirResistance(160)
	particle:SetDieTime(0.25)
	particle:SetStartAlpha(255)
	particle:SetEndAlpha(255)
	particle:SetStartSize(150)
	particle:SetEndSize(100)
	particle:SetRoll(math.Rand(180, 480))
	particle:SetRollDelta(math.Rand(-1, 1))
	particle:SetColor(255, 255, 255)
			
	local particle = emitter:Add("effects/strider_bulge_dudv", self.Position)
	particle:SetVelocity(100 * self.Forward + 8 * VectorRand()) -- + AddVel)
	particle:SetAirResistance(400)
	particle:SetGravity(Vector(0, 0, math.Rand(25, 100)))
	particle:SetDieTime(0.25)
	particle:SetStartAlpha(255)
	particle:SetEndAlpha(255)
	particle:SetStartSize(math.Rand(100, 100))
	particle:SetEndSize(0)
	particle:SetRoll(math.Rand(-25, 25))
	particle:SetRollDelta(math.Rand(-0.05, 0.05))
	particle:SetColor(255, 255, 255)

	emitter:Finish()
end

function EFFECT:Think()
	return false
end

function EFFECT:Render()
end
