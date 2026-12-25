local Dora = require('Dora')
local Rules = require('Rules')
local Front = require('Front')
local sounds = {}

local function sound(name)
  local source = sounds[name]
  if source == nil then
    source = Dora.AudioSource('Audio/'..name..'.wav', false) or false
    sounds[name] = source
    if source then source.volume = name == 'pick' and 0.14 or 0.34 end
  end
  if source then
    if source.playing then source:stop() end
    source:playBackground()
  end
end

return Front(Rules, sound)
