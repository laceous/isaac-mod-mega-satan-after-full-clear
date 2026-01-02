local mod = RegisterMod('Mega Satan After Full Clear', 1)
local json = require('json')
local sfx = SFXManager()
local game = Game()

mod.onGameStartHasRun = false

mod.state = {}
mod.state.requireNoDamage = false
mod.state.requireSecret = true
mod.state.requireSuperSecret = true
mod.state.requireUltraSecret = false
mod.state.spawnCrystalKey = false

function mod:onGameStart()
  if mod:HasData() then
    local _, state = pcall(json.decode, mod:LoadData())
    
    if type(state) == 'table' then
      for _, v in ipairs({ 'requireNoDamage', 'requireSecret', 'requireSuperSecret', 'requireUltraSecret', 'spawnCrystalKey' }) do
        if type(state[v]) == 'boolean' then
          mod.state[v] = state[v]
        end
      end
    end
  end
  
  mod.onGameStartHasRun = true
  mod:onNewRoom()
end

function mod:onGameExit()
  mod:save()
  mod.onGameStartHasRun = false
end

function mod:save()
  mod:SaveData(json.encode(mod.state))
end

function mod:onNewRoom()
  if not mod.onGameStartHasRun then
    return
  end
  
  if game:IsGreedMode() then
    return
  end
  
  local level = game:GetLevel()
  local room = level:GetCurrentRoom()
  local roomDesc = level:GetCurrentRoomDesc()
  
  if level:GetStage() == LevelStage.STAGE6 and mod:getCurrentDimension() == 0 and roomDesc.GridIndex == level:GetStartingRoomIndex() then
    if room:IsFirstVisit() and mod.state.spawnCrystalKey then -- hasUnopenedMegaSatanDoor doesn't work here, the door variant hasn't changed yet
      Isaac.Spawn(EntityType.ENTITY_PICKUP, PickupVariant.PICKUP_TRINKET, TrinketType.TRINKET_CRYSTAL_KEY + TrinketType.TRINKET_GOLDEN_FLAG, Isaac.GetFreeNearPosition(Isaac.GetRandomPosition(), 3), Vector.Zero, nil)
    elseif mod:isFullClear() and mod:hasUnopenedMegaSatanDoor() and
           (not mod.state.requireNoDamage or (mod.state.requireNoDamage and not level:GetStateFlag(LevelStateFlag.STATE_DAMAGED))) -- STATE_REDHEART_DAMAGED
    then
      local hud = game:GetHUD()
      hud:ShowItemText('Full cleared!', 'Mega Satan awaits...', false)
      sfx:Play(SoundEffect.SOUND_SATAN_APPEAR) -- SOUND_SATAN_GROW / SOUND_MOM_VOX_ISAAC, Options.SFXVolume
      
      local player = game:GetPlayer(0)
      if not mod:hasCollectible(CollectibleType.COLLECTIBLE_KEY_PIECE_1) then
        player:AddCollectible(CollectibleType.COLLECTIBLE_KEY_PIECE_1, 0, true, nil, 0)
      end
      if not mod:hasCollectible(CollectibleType.COLLECTIBLE_KEY_PIECE_2) then
        player:AddCollectible(CollectibleType.COLLECTIBLE_KEY_PIECE_2, 0, true, nil, 0)
      end
    end
  end
end

function mod:isFullClear()
  local level = game:GetLevel()
  local rooms = level:GetRooms() -- all the rooms on the map
  
  for i = 0, #rooms - 1 do
    local roomDesc = rooms:Get(i)
    
    if mod:getDimension(roomDesc) == 0 and not roomDesc.Clear then
      if (mod.state.requireSecret      or (not mod.state.requireSecret      and roomDesc.Data.Type ~= RoomType.ROOM_SECRET)) and
         (mod.state.requireSuperSecret or (not mod.state.requireSuperSecret and roomDesc.Data.Type ~= RoomType.ROOM_SUPERSECRET)) and
         (mod.state.requireUltraSecret or (not mod.state.requireUltraSecret and roomDesc.Data.Type ~= RoomType.ROOM_ULTRASECRET))
      then
        return false
      end
    end
  end
  
  return true
end

function mod:hasUnopenedMegaSatanDoor()
  local room = game:GetRoom()
  
  for i = 0, DoorSlot.NUM_DOOR_SLOTS - 1 do
    local door = room:GetDoor(i)
    -- IsOpen doesn't work from onNewRoom
    -- check the variant instead, it goes from DOOR_LOCKED_KEYFAMILIAR to DOOR_UNLOCKED
    if door and door:GetVariant() == DoorVariant.DOOR_LOCKED_KEYFAMILIAR and door.TargetRoomIndex == GridRooms.ROOM_MEGA_SATAN_IDX then
      return true
    end
  end
  
  return false
end

function mod:hasCollectible(collectible)
  for i = 0, game:GetNumPlayers() - 1 do
    local player = game:GetPlayer(i)
    if player:HasCollectible(collectible, false) then
      return true
    end
  end
  
  return false
end

function mod:getCurrentDimension()
  local level = game:GetLevel()
  return mod:getDimension(level:GetCurrentRoomDesc())
end

function mod:getDimension(roomDesc)
  local level = game:GetLevel()
  local ptrHash = GetPtrHash(roomDesc)
  
  -- 0: main dimension
  -- 1: secondary dimension, used by downpour mirror dimension and mines escape sequence
  -- 2: death certificate dimension
  for i = 0, 2 do
    if ptrHash == GetPtrHash(level:GetRoomByIdx(roomDesc.SafeGridIndex, i)) then
      return i
    end
  end
  
  return -1
end

-- start ModConfigMenu --
function mod:setupModConfigMenu()
  local category = 'MegaSatanFullClear'
  for _, v in ipairs({ 'Settings' }) do
    ModConfigMenu.RemoveSubcategory(category, v)
  end
  for _, v in ipairs({
                      { field = 'requireNoDamage'   , prefix = 'Require no damage'        , info = { 'In addition to full clearing the level, should you also have to do it without taking any damage?' } },
                      { field = 'requireSecret'     , prefix = 'Require secret room'      , info = { 'Should the secret room be required for a full clear?' } },
                      { field = 'requireSuperSecret', prefix = 'Require super secret room', info = { 'Should the super secret room be required for a full clear?' } },
                      { field = 'requireUltraSecret', prefix = 'Require ultra secret room', info = { 'Should the ultra secret room be required for a full clear?' } },
                      { field = 'spawnCrystalKey'   , prefix = 'Spawn crystal key'        , info = { 'To help you find the ultra secret room, should we spawn a golden crystal key in the starting room of the chest or dark room?' } },
                    })
  do
    ModConfigMenu.AddSetting(
      category,
      'Settings',
      {
        Type = ModConfigMenu.OptionType.BOOLEAN,
        CurrentSetting = function()
          return mod.state[v.field]
        end,
        Display = function()
          return v.prefix .. ': ' .. (mod.state[v.field] and 'yes' or 'no')
        end,
        OnChange = function(b)
          mod.state[v.field] = b
          mod:save()
        end,
        Info = v.info
      }
    )
  end
  ModConfigMenu.AddSpace(category, 'Settings')
  ModConfigMenu.AddText(category, 'Settings', function()
    return 'Full cleared: ' .. (mod:isFullClear() and 'yes' or 'no')
  end)
  ModConfigMenu.AddText(category, 'Settings', function()
    local level = game:GetLevel()
    return 'Taken damage: ' .. (level:GetStateFlag(LevelStateFlag.STATE_DAMAGED) and 'yes' or 'no')
  end)
end
-- end ModConfigMenu --

mod:AddCallback(ModCallbacks.MC_POST_GAME_STARTED, mod.onGameStart)
mod:AddCallback(ModCallbacks.MC_PRE_GAME_EXIT, mod.onGameExit)
mod:AddCallback(ModCallbacks.MC_POST_NEW_ROOM, mod.onNewRoom)

if ModConfigMenu then
  mod:setupModConfigMenu()
end