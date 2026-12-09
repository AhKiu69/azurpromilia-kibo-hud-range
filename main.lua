local mod={manages_status=true}
local cache_hud=require('cache_hud')
local outer_field='m_MainScreenOuterDistanceSqr'
local hud_field='m_MainScreenHudDistanceSqr'
local world_type, manager_key, elapsed, records, last_log, last_status

local function log_change(ctx,topic,message)
  if last_log[topic]==message then return end
  last_log[topic]=message
  ctx.log(message)
end

local function report(ctx,state,message)
  if last_status==message then return end
  last_status=message
  ctx.report(state,message)
end

local function key_of(g,obj)
  local ok,hash=pcall(g.invoke,obj,'GetHashCode',{})
  if ok and type(hash)=='number' then return hash end
  return tostring(obj)
end

local function read_number(g,obj,field)
  local ok,value=pcall(g.get,obj,field)
  if not ok then return nil,tostring(value) end
  if type(value)~='number' then return nil,'expected number, got '..type(value) end
  return value
end

local function write_and_verify(g,obj,field,expected)
  local ok,result=pcall(g.set,obj,field,expected)
  if not ok or result==false then return nil,'write_failed: '..tostring(result) end
  local actual,err=read_number(g,obj,field)
  if err then return nil,'readback_failed: '..err end
  if actual~=expected then return actual,'readback_mismatch' end
  return actual
end

local function collection_count(g,obj,field)
  local ok,collection=pcall(g.get,obj,field)
  if not ok then return nil,'field_read_failed: '..tostring(collection) end
  if not collection then return nil,'collection_uninitialized' end
  local counted,count=pcall(g.invoke,collection,'get_Count',{})
  if not counted then return nil,'count_read_failed: '..tostring(count) end
  if type(count)~='number' or count<0 or count%1~=0 then return nil,'invalid_count' end
  return count
end

function mod.on_start(ctx)
  cache_hud.on_start()
  world_type=nil
  manager_key=nil
  elapsed=0
  records={}
  last_log={}
  last_status=nil
  report(ctx,'loading','等待大世界就绪')
  log_change(ctx,'world','waiting_for_world')
end

local function update_native(ctx,dt)
  elapsed=elapsed+math.min(dt,1)
  if elapsed<1 then return end
  elapsed=0
  if not ctx.world_ready() then
    report(ctx,'loading','等待大世界就绪')
    log_change(ctx,'world','waiting_for_world')
    manager_key=nil
    return
  end
  log_change(ctx,'world','world_ready')

  local g=ctx.game
  if not world_type then
    local ok,value=pcall(g.find,'Lens.Gameplay.Modules.Azur','AzurWorld')
    if ok then world_type=value end
    if not world_type then
      report(ctx,'loading','等待 HUD 管理器')
      log_change(ctx,'manager','world_type_unavailable detail='..tostring(value))
      return
    end
  end
  local ok,manager=pcall(g.invoke,world_type,'get_SpecialMonsterHudManager',{})
  if not ok or not manager then
    report(ctx,'loading','等待 HUD 管理器')
    log_change(ctx,'manager','hud_manager_unavailable detail='..tostring(manager))
    manager_key=nil
    return
  end
  local key=key_of(g,manager)
  if key~=manager_key then
    manager_key=key
    last_log.range=nil
    last_log.targets=nil
  end
  log_change(ctx,'manager','hud_manager_ready id='..tostring(key))

  local meters=ctx.setting('range_m',5000)
  if type(meters)~='number' or meters<50 then meters=5000 end
  -- The game stores this field as System.Single. Compare with the same rounded value.
  local expected=string.unpack('f',string.pack('f',meters*meters))
  local outer,outer_error=read_number(g,manager,outer_field)
  local hud,hud_error=read_number(g,manager,hud_field)
  local rec=records[key]
  if not rec then
    if outer_error or hud_error then
      ctx.log('original_range_read_failed outer='..tostring(outer_error)..' hud='..tostring(hud_error))
    end
    rec={obj=manager,outer=outer,hud=hud}
    if not outer or outer>1e10 then rec.outer=1225 end
    if not hud or hud>1e10 then rec.hud=100 end
    records[key]=rec
  end

  local actual,range_error=outer,outer_error
  if outer~=expected then
    actual,range_error=write_and_verify(g,manager,outer_field,expected)
  end
  local range_detail=('requested_m=%s expected_sqr=%.0f actual_sqr=%s'):format(
    meters,expected,actual and ('%.0f'):format(actual) or 'unknown')
  if range_error then
    report(ctx,'loading','特殊奇波提示范围尚未通过校验')
    log_change(ctx,'range','range_unverified '..range_detail..' error='..range_error)
  else
    report(ctx,'active','特殊奇波提示范围已确认设为 '..meters..' 米')
    log_change(ctx,'range','range_verified '..range_detail)
  end
  if hud and hud>1e10 then
    local _,err=write_and_verify(g,manager,hud_field,rec.hud)
    log_change(ctx,'head_hud',err and ('head_hud_restore_failed error='..err) or 'head_hud_restored')
  end

  local targets,target_error=collection_count(g,manager,'m_MainScreenTipsTargets')
  local in_range,range_count_error=collection_count(g,manager,'inRangeMonsterSet')
  local state='unknown'
  if targets then state=targets>0 and 'present' or 'empty' end
  local target_detail=('kibo_hud_data status=%s targets=%s in_range=%s'):format(
    state,targets or 'unknown',in_range or 'unknown')
  if target_error then target_detail=target_detail..' targets_error='..target_error end
  if range_count_error then target_detail=target_detail..' in_range_error='..range_count_error end
  log_change(ctx,'targets',target_detail)
end

function mod.on_tick(ctx,dt)
  update_native(ctx,dt)
  cache_hud.on_tick(ctx,dt)
end

function mod.on_stop(ctx)
  cache_hud.on_stop(ctx)
  local g=ctx.game
  local restored,failed=0,0
  for key,rec in pairs(records) do
    local _,outer_error=write_and_verify(g,rec.obj,outer_field,rec.outer)
    local _,hud_error=write_and_verify(g,rec.obj,hud_field,rec.hud)
    if outer_error or hud_error then
      failed=failed+1
      ctx.log('restore_failed manager='..tostring(key)..' outer='..tostring(outer_error)..' hud='..tostring(hud_error))
    else
      restored=restored+1
    end
  end
  ctx.log(('stopped restored_managers=%d failed_managers=%d'):format(restored,failed))
  records={}
  return true
end

return mod
