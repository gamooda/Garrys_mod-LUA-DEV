if CLIENT then
    game.AddParticles("particles/hl2mmod_envfire.pcf")
    game.AddParticles("particles/hl2mmod_burning_fx.pcf")
end

if SERVER then
    game.AddParticles("particles/hl2mmod_envfire.pcf")
    game.AddParticles("particles/hl2mmod_burning_fx.pcf")
end

PrecacheParticleSystem("env_fire_large")
PrecacheParticleSystem("env_fire_medium")
PrecacheParticleSystem("env_fire_small")
PrecacheParticleSystem("env_fire_tiny")
PrecacheParticleSystem("burning_character")