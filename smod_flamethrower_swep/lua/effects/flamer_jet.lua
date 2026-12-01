--Main function
function EFFECT:Init(data)
	
	self.Position = data:GetStart()
	self.Forward 		= data:GetNormal()
	self.WeaponEnt = data:GetEntity()
	self.Attachment = data:GetAttachment()
	
	-- Keep the start and end pos - we're going to interpolate between them
	self.StartPos = self:GetTracerShootPos( self.Position, self.WeaponEnt, self.Attachment )
	self.EndPos = data:GetOrigin()
	
	self:SetRenderBoundsWS( self.StartPos, self.EndPos )
	
	if !IsValid(self.WeaponEnt) then return end
	if !IsValid(self.WeaponEnt:GetOwner()) then return end
	self.owner = self.WeaponEnt:GetOwner()

	-- Used in the think hook to avoid early dismissals
	self.startTime = CurTime()
	
	
	local emitter = ParticleEmitter(self.Position)
	local particle = emitter:Add("effects/redflare", self.Position)
	
	if (particle) then
		particle:SetVelocity(Vector(math.random(-11,11),math.random(-11,11),math.random(-11,11)))
		particle:SetLifeTime(0.1) 
		particle:SetDieTime(0.35) 
		particle:SetStartAlpha(255)
		particle:SetEndAlpha(0)
		particle:SetStartSize(40) 
		particle:SetEndSize(0)
		particle:SetAngles( Angle(0,0,0) )
		particle:SetAngleVelocity( Angle(0,0,0) ) 
		particle:SetRoll(math.Rand( 0, 360 ))
		particle:SetColor(255,0,0,255)
		particle:SetGravity( Vector(1,0,0) ) 
		particle:SetAirResistance(100 )  
		particle:SetCollide(true)
		particle:SetBounce(6.9)
	end
		
	--tracer

	local particle = emitter:Add("effects/redflare", self.Position + 8 * self.Forward)

	particle:SetVelocity(25000 * self.Forward + 1.1 * self.WeaponEnt:GetOwner():GetVelocity())
	particle:SetAirResistance(0)

	particle:SetDieTime(math.Rand(1, 2))

	particle:SetStartAlpha(255)
	particle:SetEndAlpha(0)

	particle:SetStartSize(20)
	particle:SetEndSize(0)
	particle:SetCollide( true );
	particle:SetBounce( 0.02 ); 
	particle:SetRoll(math.Rand(180, 480))
	particle:SetRollDelta(math.Rand(-1, 1))

	particle:SetColor(255, 0, 0)	
	particle:SetCollideCallback( function( part, hitpos ) --This is an in-line function

	end )
	
	emitter:Finish()
end

local beamMat = Material("effects/combinemuzzle2_dark")
function EFFECT:Render()
	if !IsValid(self.owner) then return end
	local eyeAngs = self.owner:EyeAngles()
	
	local pos
	if GetViewEntity() == self.owner then
		pos = self.WeaponEnt:GetShootPosition()
	else
		pos = self.owner:GetShootPos()
	end

	local vel = eyeAngs:Forward() * math.Rand(2300, 2700)

	-- Draw a beam
	render.SetMaterial(beamMat)
	render.DrawBeam(pos, pos + vel * 0.035, math.Rand(6, 10), math.Rand(0, 1), 1, Color(255, 255, 255, 255))

	-- Draw following particles
	local pe = ParticleEmitter(pos, false)
	local p = pe:Add("effects/combinemuzzle2_dark", pos + vel * 0.003)
		p:SetDieTime(0.2)
		p:SetVelocity(vel)
		p:SetGravity(Vector(1750*math.Rand(-1,1), 1750*math.Rand(-1,1), 1750*math.Rand(-1,1)))
		p:SetAirResistance(math.Rand(600, 1000))
		p:SetStartAlpha(math.Rand(100, 200))
		p:SetEndAlpha(0)
		p:SetStartSize(math.Rand(3, 8))
		p:SetEndSize(math.Rand(8, 38))
		p:SetRoll(math.Rand(0, math.pi))
		p:SetRollDelta(math.Rand(-40, 40))
	pe:Finish()

	-- Draw a light
	local dLight = DynamicLight(self.WeaponEnt:EntIndex())
	if dLight then
		dLight.Pos = pos
		dLight.r = 255
		dLight.g = 100
		dLight.b = 80
		dLight.Brightness = 2
		dLight.Decay = 30000
		dLight.Size = 250
		dLight.DieTime = CurTime() + 0.2
	end
end

--Kill effect
function EFFECT:Think()
	if IsValid(self.owner) then
		self:SetRenderOrigin(self.owner:GetPos())
		local mins, maxs = self.owner:GetRenderBounds()
		self:SetRenderBounds(mins, maxs, Vector(500, 500, 500))
	end

	if !IsValid(self.WeaponEnt) then return false end
	if CurTime() < self.startTime + 0.1 then return true end
	return self.WeaponEnt:GetShooting()
end