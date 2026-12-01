if CLIENT then
	game.AddParticles("particles/hl2mmod_explosions.pcf")
	game.AddParticles("particles/grenade_fx.pcf")
end

if SERVER then
	game.AddParticles("particles/hl2mmod_explosions.pcf")
	game.AddParticles("particles/grenade_fx.pcf")
end

PrecacheParticleSystem("hl2mmod_explosion_rpg")
PrecacheParticleSystem("hl2mmod_explosion_grenade")