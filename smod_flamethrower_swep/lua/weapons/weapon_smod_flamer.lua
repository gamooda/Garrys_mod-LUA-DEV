if SERVER then
	AddCSLuaFile()
	resource.AddWorkshop("2804974009")
else
	--SWEP.WepSelectIcon		= surface.GetTextureID("HUD/swepicons/weapon_smod_flamer/icon") 
	SWEP.DrawWeaponInfoBox	= false
	SWEP.BounceWeaponIcon	= false 

	--SWEP.WepSelectIcon = surface.GetTextureID("HUD/swepicons/weapon_smod_flamer/icon") 

	language.Add("weapon_smod_flamer", "Flamer")
	killicon.Add("weapon_smod_flamer", "effects/killicons/weapon_smod_flamer", color_white )
	language.Add("hydrogen_peroxide", "Hydrogen peroxide")
end

game.AddAmmoType({name = "hydrogen_peroxide", maxcarry = 300})

SWEP.PrintName = "Flamer"
SWEP.Category = "Other"
SWEP.Spawnable= true
SWEP.AdminSpawnable= true
SWEP.AdminOnly = false

SWEP.ViewModelFOV = 75
SWEP.ViewModel = "models/weapons/c_flamethr0wer.mdl"
SWEP.WorldModel = "models/weapons/w_flamethr0wer.mdl"
SWEP.ViewModelFlip = false
SWEP.BobScale = 1
SWEP.SwayScale = 1

SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.Weight = 0
SWEP.Slot = 2
SWEP.SlotPos = 10

SWEP.UseHands = false
SWEP.HoldType = "shotgun"
SWEP.FiresUnderwater = true
SWEP.DrawCrosshair = true
SWEP.DrawAmmo = true
SWEP.CSMuzzleFlashes = 1
SWEP.Base = "weapon_base"
SWEP.ShowViewModel = true
SWEP.ShowWorldModel = false

SWEP.Primary.Sound = Sound("Weapon_249M.Single")
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = 300
SWEP.Primary.Automatic = true
SWEP.Primary.Ammo = "hydrogen_peroxide"
SWEP.Primary.Damage = 45
SWEP.Primary.NumShots = 1
SWEP.Primary.Cone = 0.1
SWEP.Primary.Force = 7
SWEP.Primary.Delay = 0.09

SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = true
SWEP.Secondary.Ammo = "none"
SWEP.Secondary.Delay = 1

SWEP.ShootLife = 2
SWEP.ShootFeed = 0.5

if !game.SinglePlayer() then
	SWEP.ShootLife = 2.15
	SWEP.ShootFeed = 1
end

function SWEP:SetupDataTables()
	self:NetworkVar("Bool", 0, "Shooting")
end

function SWEP:Initialize()
	self:SetHoldType(self.HoldType)
	self:SetWeaponHoldType(self.HoldType)
	
	if SERVER then
		self.Hit = false
		self:SetShooting(false)
	end
end

function SWEP:GetShootPosition()
	local pos
	local ang

	if CLIENT then -- We're drawing the view model
		if LocalPlayer() == self:GetOwner() and GetViewEntity() == LocalPlayer() then

			local vm = LocalPlayer():GetViewModel()
			pos, ang = vm:GetBonePosition(0)
			pos = pos
				+ ang:Forward() * -6 -- Left
				+ ang:Right() * 3.5 -- Down
				+ ang:Up() * 20 -- Forward

		else -- We're drawing the world model

			local ply = self:GetOwner()
			
			if !self.hand then
				self.hand = ply:LookupAttachment("anim_attachment_rh")
			end

			local handData = ply:GetAttachment(self.hand)
			
			if !IsValid(handData) then return end

			ang = handData.Ang
			pos = handData.Pos
				+ ang:Forward() * 28
				+ ang:Right() * 0.3
				+ ang:Up() * 4.5

		end
	end

	if SERVER then
		pos = self:GetOwner():GetShootPos()
		ang = self:GetOwner():EyeAngles()
		pos = pos
			+ ang:Forward() * 1
			+ ang:Right() * 8
			+ ang:Up() * 5
	end

	return pos
end

function SWEP:Deploy()
	self:SendWeaponAnim(ACT_VM_DRAW);
	--self:EmitSound("sbible/Chamber_Decompressing-SoundBible.wav", 75, math.random(80, 120)) -- weapons/flamer/deploy2.wav
	self:EmitSound("weapons/smod_flamethrower/snd_jack_warmineprepare.wav", 65, math.random(80, 120))
	
	self:SetNextPrimaryFire( CurTime() + self:SequenceDuration())
	self:SetNextSecondaryFire( CurTime() + self:SequenceDuration())
	self:NextThink( CurTime() + self:SequenceDuration() )
	
	self.Hiss = CreateSound(self.Owner, Sound("weapons/smod_flamethrower/idle.wav"))
	
	return true
end

function SWEP:Reload()
	--[[if ( self:Clip1() < self.Primary.ClipSize && self.Owner:GetAmmoCount( self.Primary.Ammo ) > 0 ) then
		self:DefaultReload(ACT_VM_RELOAD)
	end]]
end

function SWEP:PrimaryAttack()
    self:SetNextPrimaryFire(CurTime() + self.Primary.Delay)
	self:SetNextSecondaryFire( CurTime() + self.Primary.Delay ) 
    
	if (self:Ammo1() <= 0) then
		self:SetShooting(false)
		return
	end

	if !self:CanPrimaryAttack() then return end

	if !self:GetShooting() then
		self:SetShooting(true)
		local effectdata = EffectData()
		effectdata:SetEntity(self)
		effectdata:SetNormal(self.Owner:GetAimVector())
		util.Effect("flamer_jet", effectdata)
	end
	
	local forward = self.Owner:GetAimVector()

	if SERVER then
		local forwardBoost = math.Rand(20, 40)
		local frac = self.Owner:GetEyeTrace().Fraction
		
		if frac < 0.001245 then
			forwardBoost = 1
		end
		
		local pos = self:GetShootPosition() + forward * forwardBoost
		local vel = forward * math.Rand(400, 480)
		
		local tracehull = {}
		tracehull.start = pos
		tracehull.endpos = pos+vel
		tracehull.filter = self.Owner
		--tracehull.ignoreworld = true
		tracehull.mins = Vector( -8, -8, -8 )
		tracehull.maxs = Vector( 8, 8, 8 )
		tracehull.mask = MASK_SHOT
		local trhull = util.TraceHull(tracehull)
		
		local dmginfo=DamageInfo()
		dmginfo:SetAttacker(self.Owner)
		dmginfo:SetInflictor(self)
		dmginfo:SetDamageForce(forward)
		dmginfo:SetDamagePosition(self.Owner:GetShootPos())
		
		if trhull.Hit then
			if IsValid(trhull.Entity) then
				local phys = trhull.Entity:GetPhysicsObject()
				if IsValid(phys) then
					phys:SetVelocity(vel/2)
				end
				
				dmginfo:SetDamage(trhull.Entity:Health()/500 + math.random(5, 15))
				
				local g = math.random( 1, 3 )
				if ( g == 1 ) then
					dmginfo:SetDamageType(DMG_SLOWBURN)
				elseif ( g == 2 ) then
					dmginfo:SetDamageType(DMG_BLAST)
				elseif ( g == 3 ) then
					dmginfo:SetDamageType(DMG_BURN)
					if !trhull.Entity:IsWeapon() then
						trhull.Entity:Ignite(3)
					end
				end
				trhull.Entity:TakeDamageInfo(dmginfo)
			else
				for k,v in pairs(ents.FindAlongRay(self.Owner:GetShootPos(),trhull.HitPos+self.Owner:GetAimVector()*16,Vector(-15,-15,-15),Vector(15,15,15))) do
					if !IsValid(v) then continue end
					if v:IsWeapon() and IsValid(v:GetOwner()) then continue end
					if v:GetClass() == "gmod_hands" then continue end
					if v:GetClass() == "predicted_viewmodel" then continue end
					if v == self.Owner then continue end

					dmginfo:SetDamage(v:Health()/100 + math.random(5, 15))
					local g = math.random( 1, 3 )
					if ( g == 1 ) then
						dmginfo:SetDamageType(DMG_SLOWBURN)
					elseif ( g == 2 ) then
						dmginfo:SetDamageType(DMG_BLAST)
					elseif ( g == 3 ) then
						dmginfo:SetDamageType(DMG_BURN)
						if math.random() < 0.5 then
							v:Ignite(3)
						end
					end
					--util.BlastDamageInfo(dmginfo,trhull.HitPos,16)
				end
			end
		end
		
		if (self.Owner:KeyPressed(IN_ATTACK) || !self.Sound) then
			self:SendWeaponAnim(ACT_VM_PRIMARYATTACK)

			self.Sound = CreateSound(self.Owner, Sound("weapons/smod_flamethrower/fireloop.wav"))
		end

		if self:Ammo1() > 0 then
			if self.Sound then
				self.Sound:PlayEx(0.5, math.random(80, 110))
			end
		end
	end
	self:TakePrimaryAmmo(1)
	
	self.Owner:ViewPunch(Angle(math.Rand(-1,1),math.Rand(-1,1),math.Rand(-1,1))/2)
	self.Owner:SetVelocity(forward*-40)

	self:ShootEffects()
	
	if SERVER and vFireInstalled then

		local life = math.Rand(4, 8) * self.ShootLife

		-- Determine how far forward we should spawn the fireball (we wish to extend it by default for animation purposes)
		local forwardBoost = math.Rand(20, 40)

		-- We're looking into an obstacle, spawn the fireball exactly on the barrel
		if frac < 0.001245 then
			forwardBoost = 1
		end

		pos = self:GetShootPosition() + forward * forwardBoost
		vel = forward * math.Rand(900, 1000)
		local feedCarry = math.Rand(3, 8) * self.ShootFeed
		CreateVFireBall(life, feedCarry, pos, vel, self.Owner)
	end
end

function SWEP:SecondaryAttack()
	self:SetNextPrimaryFire(CurTime() + self.Primary.Delay)
	self:SetNextSecondaryFire( CurTime() + self.Secondary.Delay ) 
    
	if self:Ammo1() <= 9 or self:GetShooting() then
		return
	end

	if !self:CanPrimaryAttack() then return end
	
	if SERVER then
		self:TakePrimaryAmmo( 10 )

		local pushforce = 5000
		local rad = 256
		
		local tracehull = {}
		tracehull.start = self.Owner:GetShootPos()
		tracehull.endpos = self.Owner:GetShootPos() + self.Owner:GetAimVector()*140
		tracehull.filter = self.Owner
		--tracehull.ignoreworld = true
		tracehull.mins = Vector( -8, -8, -8 )
		tracehull.maxs = Vector( 8, 8, 8 )
		tracehull.mask = MASK_SHOT
		local trhull = util.TraceHull(tracehull)
		
		if trhull.Hit then
			rad = 128
		end
		
		for _, v in pairs( ents.FindInSphere( trhull.HitPos, rad ) ) do
			if !IsValid(v) then continue end
			if v:IsWeapon() and IsValid(v:GetOwner()) then continue end
			if v:GetClass():find("viewmodel") then continue end
			if v == self.Owner then continue end
			
			local physobj = v:GetPhysicsObject()
			if (v:IsPlayer() and v ~= self.Owner) or v:IsNPC() or v.Type == "nextbot" then
				if v.Type == "nextbot" then
					v.loco:SetVelocity(-v.loco:GetVelocity() + self.Owner:GetAimVector()*700)
				elseif v:IsPlayer() then
					v:SetVelocity(-v:GetVelocity() + self.Owner:GetAimVector()*500)
				else
					v:SetVelocity(-v:GetVelocity() + self.Owner:GetAimVector()*5000)
				end
			elseif v:GetClass() == "apc_missile" or v:GetClass() == "rpg_missile" or
			v:GetClass() == "grenade_ar2" or v:GetClass() == "prop_combine_ball" or v:GetClass() == "crossbow_bolt" then
				v:SetAngles(self.Owner:EyeAngles())
				v:SetOwner(self.Owner)
				v:SetLocalVelocity(self.Owner:GetAimVector()* v:GetVelocity():Length()*1.2)
				if IsValid( physobj ) then
					physobj:SetVelocity(self.Owner:GetAimVector() * 2000)
				end
			end
			
			if IsValid( physobj ) then
				physobj:ApplyForceOffset( self.Owner:GetAimVector() * pushforce, self.Owner:GetShootPos() )
			end
			
			if v:IsOnFire() then v:Extinguish() end

			local class = v:GetClass()
			if ( string.find(class, "ent_minecraft_torch") and v:GetWorking()) then
				v:SetWorking( false )
			elseif ( string.find(class, "env_fire") or string.find(class, "vfire") or string.find(class, "entityflame")) then -- Gas Can support. Should work in ravenholm too.
				if v:GetClass() == "env_fire" then
					v:Fire("kill","",0.1)
					v:Fire("Extinguish")
				else
					v:Remove()
				end
				sound.Play( "ambient/levels/canals/toxic_slime_sizzle3.wav", v:GetPos(), 70, 100 )
			elseif string.find(class, "gmod_sent_vehicle_fphysics_base") then
				v:SetOnFire(false)
				v:SetOnSmoke(false)
			end
		end
		self.Owner:EmitSound("weapons/flame_thrower_airblast.wav",75,100,0.8)
	end
	
	self:SendWeaponAnim(ACT_VM_SECONDARYATTACK)
	
	if CLIENT then
		local effect = EffectData()
		effect:SetEntity(self)
		effect:SetOrigin(self.Owner:GetShootPos() + Vector(0,5,-4))
		effect:SetNormal(self.Owner:GetAimVector())
		util.Effect("puncheffect", effect)	
	end	
end

function SWEP:PlayCloseSound()
	self:EmitSound("weapons/smod_flamethrower/off.wav", 75, math.random(90, 110)) -- weapons/flamer/close2.wav
	if SERVER then	
		self.Owner:EmitSound("weapons/smod_flamethrower/close.wav", 75, math.random(90, 110))
	end
end

function SWEP:Think()

	if !self:CanPrimaryAttack() then return end
	
	if SERVER then
		if self:Ammo1() > 0 then
			if self.Hiss then
				self.Hiss:PlayEx(0.5, math.random(80, 110))
			end
		end
	end
	
	if (self.Hiss && self.Hiss:IsPlaying() && self:Ammo1() < 1) then
		self.Hiss:Stop()
	end

	if (self.Sound && self.Sound:IsPlaying() && self:Ammo1() < 1) then
		self.Sound:Stop()
		self:SetShooting(false)
		self:PlayCloseSound()
	end

	if (self.Owner:KeyReleased(IN_ATTACK) || (!self.Owner:KeyDown(IN_ATTACK) && self.Sound)) then
		self:SendWeaponAnim(ACT_VM_PRIMARYATTACK)

		if self.Sound then
			self.Sound:Stop()
			self.Sound = nil
			if self:Ammo1() > 0 then
				self:PlayCloseSound()
				if (!game.SinglePlayer()) then
					self:CallOnClient("PlayCloseSound", "")
				end
			end
		end

		self:SetShooting(false)

		self:SetNextPrimaryFire(CurTime() + self:SequenceDuration())
		self:SetNextSecondaryFire(CurTime() + self:SequenceDuration())
	end
end

function SWEP:CanPrimaryAttack()
	if self.Hit == true then return false end
	if ( self:Clip1() <= 0 ) and self.Primary.ClipSize > -1 then
		self:SetNextPrimaryFire(CurTime() + 0.5)
		self:EmitSound("Weapons/smod_flamethrower/empty.wav")
		self:Reload()
		return false
	end
	return true
end

function SWEP:OnDrop()
	self:Holster()
end

function SWEP:OnRemove()
	self:Holster()
end

function SWEP:Holster()
	if self.Hit == true then return false end
	
	self:SetShooting(false)
	if self.Sound then
		self.Sound:Stop()
		self.Sound = nil
	end
	
	if self.Hiss then
		self.Hiss:Stop()
		self.Hiss = nil
	end
	
	if IsValid(self) then
		self:EmitSound("weapons/smod_flamethrower/undeploy.wav", 60, math.random(90, 110))
	end
	return true
end

function SWEP:DoBoom(attacker, time)
	if self.Hit ~= true then
		self.Hit = true
		self:Ignite(time + 1)
		self.Owner:EmitSound("weapons/smod_flamethrower/FS_MAGNETIC_NORMAL"..math.random(1,3)..".wav")
		self.Owner:EmitSound("physics/metal/metal_sheet_impact_bullet1.wav",75,math.random(95,105))
		self.Owner:EmitSound("ambient/fire/ignite.wav")
		self.Owner:EmitSound("ambient/fire/mtov_flame2.wav")
		self.Owner:Ignite(time + 1)
		
		if self.Sound then
			self.Sound:Stop()
			self.Sound = nil
		end

		if self.Hiss then
			self.Hiss:Stop()
			self.Hiss = nil
		end
	end
	local gun = self
	
	timer.Simple(time, function() if IsValid(gun) then
		local blastpos = self.Owner:GetPos() + Vector(0,0,32)
		
		local dmginfo2 = DamageInfo()
		if !IsValid(attacker) then
			dmginfo2:SetAttacker(gun)
		else
			dmginfo2:SetAttacker(attacker)
		end
		dmginfo2:SetInflictor(gun)
		dmginfo2:SetDamage(1500)
		dmginfo2:SetDamageType(DMG_BLAST)
		util.BlastDamageInfo( dmginfo2, blastpos, 256)
		
		local exp = ents.Create( "env_explosion" )
		exp:SetPos( gun.Owner:GetPos() )
		exp:SetKeyValue( "iMagnitude", "0" )
		exp:Spawn()
		exp:Activate()
		exp:Fire("Explode", 0, 0)
		exp:Fire("Remove", 0, 0.2)
		
		for i = 0, 2 do
			local sparks = ents.Create( "spark_shower" )
			sparks:SetPos(gun.Owner:GetPos())
			sparks:SetAngles( Angle(0,math.random(0,10)*36,0) )
			sparks:Spawn()
			sparks:Activate()
		end
	
		self:Remove()
	end
	end)
end

hook.Add( "DoPlayerDeath", "SMOD_Flamer_SoundSTFU", function( v, a, dmg )
	if IsValid(v) then
		if IsValid(v:GetActiveWeapon()) then
			local gun = v:GetActiveWeapon()
			if gun:GetClass() == "weapon_smod_flamer" then
				if gun.Sound then
					gun.Sound:Stop()
					gun.Sound = nil
				end
				
				if gun.Hiss then
					gun.Hiss:Stop()
					gun.Hiss = nil
				end
			end
		end
	end
end )

function SWEP:DrawRotatingCrosshair(x,y,time,length,gap)
    surface.DrawLine(
        x + (math.sin(math.rad(time)) * length),
        y + (math.cos(math.rad(time)) * length),
        x + (math.sin(math.rad(time)) * gap),
        y + (math.cos(math.rad(time)) * gap)
    )
end

function SWEP:DrawHUD()
    local x,y = ScrW(),ScrH()
    local w,h = x/2,y/2
    
    surface.SetDrawColor(Color(0,0,0,200))
    surface.DrawRect(w - 1, h - 3, 3, 7)
    surface.DrawRect(w - 3, h - 1, 7, 3)

    surface.SetDrawColor(Color(100,100,100,200))
    surface.DrawLine(w, h - 5, w, h + 5)
    surface.DrawLine(w - 5, h, w + 5, h)

    local time = 45       
    local scale = 20 * 0.02 -- self.Cone
    local gap = 30 * scale
    local length = gap + 30 * scale

    surface.SetDrawColor(200,200,200,200)

	self:DrawRotatingCrosshair(w,h,time,      length+15,gap+10)
	self:DrawRotatingCrosshair(w,h,time + 90, length+15,gap+10)
	self:DrawRotatingCrosshair(w,h,time + 180,length+15,gap+10)
	self:DrawRotatingCrosshair(w,h,time + 270,length+15,gap+10)
    
end

if SERVER then
	hook.Add( "EntityTakeDamage", "SMOD_Flamer_DMGHook", function( target, dmg )
		if target:IsPlayer() then
			if IsValid(target:GetActiveWeapon()) and target:GetActiveWeapon():GetClass() == "weapon_smod_flamer" then
				if IsValid(dmg:GetAttacker()) and dmg:GetAttacker() ~= target then
					local wep = target:GetActiveWeapon()
					local TrueVec=(target:GetPos()-dmg:GetAttacker():GetPos()):GetNormalized()
					local LookVec=target:GetAimVector()
					local DotProduct=LookVec:DotProduct(TrueVec)
					local ApproachAngle=(math.deg(math.asin(DotProduct))+10)
						
					if ApproachAngle > 50 and math.random() < 0.5 then
						if wep.Hit ~= true and wep:Ammo1() > 19 then
							wep:DoBoom(dmg:GetAttacker(),2)
							target:PrintMessage( HUD_PRINTTALK, "Your tank was hit!" )
						end
					end
				end
			end
		end
	end)

else -- client

	SWEP.WepSelectIcon = Material("entities/weapon_smod_flamer.png")

	function SWEP:DrawWeaponSelection(x, y, w, h, a)
		surface.SetDrawColor(255, 255, 255, a)
		surface.SetMaterial(self.WepSelectIcon)
		
		local size = math.min(w, h) - 32
		surface.DrawTexturedRect(x + w / 2 - size / 2, y + h * 0.05, size, size)
	end

	local function bezier(p0, p1, p2, p3, t)
		local e = p0 + t * (p1 - p0)
		local f = p1 + t * (p2 - p1)
		local g = p2 + t * (p3 - p2)

		local h = e + t * (f - e)
		local i = f + t * (g - f)

		local p = h + t * (i - h)

		return p
	end

	local cable = Material( "cable/egon_hose" )
	local WorldModel = ClientsideModel(SWEP.WorldModel)

	--WorldModel:SetSkin(1)
	WorldModel:SetNoDraw(true)

	function SWEP:DrawWorldModel()
		--self:Drawspiral()
		--self:DrawModel()
		local _Owner = self:GetOwner()
		local ownervalid = IsValid(_Owner)

		if ownervalid then
            -- Specify a good position
			local offsetVec = Vector(22, 0, 0)
			local offsetAng = Angle(180, 90, 0)
			
			local boneid = _Owner:LookupBone("ValveBiped.Bip01_R_Hand") -- Right Hand
			if !boneid then return end

			local matrix = _Owner:GetBoneMatrix(boneid)
			if !matrix then return end

			local newPos, newAng = LocalToWorld(offsetVec, offsetAng, matrix:GetTranslation(), matrix:GetAngles())

			WorldModel:SetPos(newPos)
			WorldModel:SetAngles(newAng)

            WorldModel:SetupBones()
		
			if LocalPlayer():GetPos():DistToSqr(self:GetPos()) < 35000 then
				local bonepos, boneang = _Owner:GetBonePosition( _Owner:LookupBone("ValveBiped.Bip01_Spine1") )
				local pos = self:LocalToWorld( Vector(00,0,45) )
				local ang = self:LocalToWorldAngles( Angle(0,90,90) )
				
				--local startPos = self:LocalToWorld( Vector(-8,-3.77,10.48) )
				local startPos = bonepos + boneang:Forward() * 4 + boneang:Right() * -1 + boneang:Up() * -9
				local p2 = self:LocalToWorld( Vector(-8,-17.77,-10) )
				local p3 = self:LocalToWorld( Vector(0,-20,20) )
				local endPos = self:LocalToWorld( Vector(0.06,-20.3,37) )
				
				local id = _Owner:LookupAttachment("anim_attachment_rh")
				local attachment = _Owner:GetAttachment( id )
					
				if !attachment then return end
					
				endPos = (attachment.Pos + attachment.Ang:Forward() * -6 + attachment.Ang:Right() * 1.7 + attachment.Ang:Up() * -3.5)
				p3 = endPos + attachment.Ang:Right() * 0 + attachment.Ang:Up() * 0
				
				for i = 1,10 do
					local de = ownervalid and 1 or 2
					
					if (!ownervalid and i > 1) or ownervalid then
						local sp = bezier(startPos, p2, p3, endPos, (i - de) / 10)
						local ep = bezier(startPos, p2, p3, endPos, i / 10)
						
						render.SetMaterial( cable )
						render.DrawBeam( sp, ep, 2, 1, 2, Color( 100, 100, 100, 255 ) ) 
					end
				end
			end
		else
			WorldModel:SetPos(self:GetPos())
			WorldModel:SetAngles(self:GetAngles())
		end
		WorldModel:DrawModel()
	end

	hook.Add( "PostPlayerDraw", "SMOD_Flamer_Pack_Draw", function( ply )
		local wep = ply:GetWeapon( "weapon_smod_flamer" )
		if ( !IsValid( wep ) or !wep == ply:GetActiveWeapon() ) then return end

		if ply:GetActiveWeapon():IsValid() then
			if ply:GetActiveWeapon():GetClass() == "weapon_smod_flamer" then

				if ( !IsValid( ply.EgonPackModel ) ) then
					ply.EgonPackModel = ClientsideModel( "models/weapons/w_fire_pack.mdl", RENDERGROUP_BOTH )
				end
				if ( !IsValid( ply.EgonPackModel ) ) then return end -- We are still invalid, bail

				ply.EgonPackModel:SetNoDraw( true )
				ply.EgonPackModel:SetModel( "models/weapons/w_fire_pack.mdl" )

				local pos, ang = ply:GetBonePosition( ply:LookupBone("ValveBiped.Bip01_Spine1") )
				ang:RotateAroundAxis( ang:Up(), 180 )
				ang:RotateAroundAxis( ang:Forward(), -120 )
				ang:RotateAroundAxis( ang:Right(), 90 )

				local len = ply:GetVelocity():Length()
				if ( ply:GetVelocity():Distance( ply:GetForward() * len ) < ply:GetVelocity():Distance( ply:GetForward() * -len ) ) then
					ang:RotateAroundAxis( ang:Right(), math.min( ply:GetVelocity():Length() / 8, 55 ) - 5 ) -- Forward
				else
					ang:RotateAroundAxis( ang:Right(), -math.min( ply:GetVelocity():Length() / 8, 55 ) + 5 )
				end

				if ( ply:GetVelocity():Distance( ply:GetRight() * len ) < ply:GetVelocity():Distance( ply:GetRight() * -len ) ) then
					--ang:RotateAroundAxis( ang:Right(), math.min( ply:GetVelocity():Length() / 8, 55 ) - 5 ) -- Right
				else
					ang:RotateAroundAxis( ang:Up(), -math.min( ply:GetVelocity():Length() / 16, 30 ) + 5 )
				end

				ply.EgonPackModel:SetModelScale(0.75)
				ply.EgonPackModel:SetPos( pos + Vector(0,0,3) )
				ply.EgonPackModel:SetAngles( ang )

				ply.EgonPackModel:DrawModel()
			end
		end
	end )
end