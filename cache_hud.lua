local cache={}
local classes,ui,records,outer_limit,scan_clock,draw_clock,counts,last_log,last_error
local scan_interval,draw_interval=0.9,0.08
local labels={
  [1]={'异色奇波','Color Kibo'}, [2]={'闪光奇波','Shiny Kibo'}, [3]={'闪光异色奇波','Shiny Color Kibo'},
  [4]={'星彩奇波','Star Kibo'}, [5]={'闪光星彩奇波','Shiny Star Kibo'}
}

local function xyz(g,vector)
  return g.get(vector,'x'),g.get(vector,'y'),g.get(vector,'z')
end

local function vec2(g,x,y)
  return g.new(classes.Vector2,{'System.Single','System.Single'},x,y)
end

local function color(g,r,green,b,a)
  return g.new(classes.Color,{'System.Single','System.Single','System.Single','System.Single'},r,green,b,a)
end

local function active(g,game_object,value)
  g.invoke(game_object,'SetActive',{'System.Boolean'},value)
end

local function destroy(g,object)
  g.invoke(classes.Object,'Destroy',{'UnityEngine.Object'},object)
end

local function hide_overlay(g)
  if ui and ui.visible then
    active(g,ui.root,false)
    ui.visible=false
  end
end

local function discard_overlay(g)
  if not ui then return end
  local old=ui
  ui=nil
  if old.root then destroy(g,old.root) end
  if old.owns_font then destroy(g,old.font) end
end

local function load_classes(g)
  local result={world=g.find('Lens.Gameplay.Modules.Azur','AzurWorld')}
  local types={
    GameObject='UnityEngine', Object='UnityEngine', Camera='UnityEngine',
    Canvas='UnityEngine', RectTransform='UnityEngine', Font='UnityEngine', Screen='UnityEngine',
    Vector2='UnityEngine', Color='UnityEngine', Resources='UnityEngine', Text='UnityEngine.UI',
    Outline='UnityEngine.UI'
  }
  assert(result.world,'AzurWorld unavailable')
  for name,namespace in pairs(types) do
    result[name]=assert(g.find(namespace,name),namespace..'.'..name..' unavailable')
  end
  result.Vector3=assert(g.find('UnityEngine','Vector3'),'position type unavailable')
  result.store_manager=assert(g.find('Lens.Gameplay.UI','StoreManager'),'store manager unavailable')
  result.map_store=assert(g.find('Lens.Gameplay.UI','MapStore'),'map store unavailable')
  result.map_store_type=g.reflection_type(result.map_store)
  return result
end

local function create_overlay(g)
  local root=g.new(classes.GameObject,{'System.String'},'AzurLua_SpecialKiboCacheHUD')
  ui={root=root,markers={},visible=false}
  active(g,root,false)
  local canvas=g.invoke(root,'AddComponent',{'System.Type'},g.reflection_type(classes.Canvas))
  g.invoke(canvas,'set_renderMode',{'UnityEngine.RenderMode'},0)
  g.invoke(canvas,'set_sortingOrder',{'System.Int32'},29790)
  g.invoke(classes.Object,'DontDestroyOnLoad',{'UnityEngine.Object'},root)
  ui.transform=g.invoke(root,'get_transform',{})
  local ok,font=pcall(g.invoke,classes.Font,'CreateDynamicFontFromOSFont',{'System.String','System.Int32'},'Microsoft YaHei',22)
  if ok and font then
    ui.font=font
    ui.owns_font=true
    ui.chinese=true
  else
    ui.font=assert(g.invoke(classes.Resources,'GetBuiltinResource',{'System.Type','System.String'},g.reflection_type(classes.Font),'LegacyRuntime.ttf'),'UI font unavailable')
  end
  ui.text_type=g.reflection_type(classes.Text)
  ui.rect_type=g.reflection_type(classes.RectTransform)
  ui.outline_type=g.reflection_type(classes.Outline)
  ui.center=vec2(g,0.5,0.5)
  ui.text_color=color(g,0.62,0.91,1,1)
  ui.outline_color=color(g,0.03,0.07,0.11,0.95)
  ui.outline_distance=vec2(g,1.5,-1.5)
  ui.ready=true
end

local function create_marker(g)
  local object=g.new(classes.GameObject,{'System.String'},'SpecialKiboCacheMarker')
  local ok,marker=pcall(function()
    local text=g.invoke(object,'AddComponent',{'System.Type'},ui.text_type)
    local rect=g.invoke(object,'GetComponent',{'System.Type'},ui.rect_type)
    g.invoke(rect,'SetParent',{'UnityEngine.Transform','System.Boolean'},ui.transform,false)
    g.invoke(rect,'set_anchorMin',{'UnityEngine.Vector2'},ui.center)
    g.invoke(rect,'set_anchorMax',{'UnityEngine.Vector2'},ui.center)
    g.invoke(text,'set_font',{'UnityEngine.Font'},ui.font)
    g.invoke(text,'set_alignment',{'UnityEngine.TextAnchor'},4)
    g.invoke(text,'set_horizontalOverflow',{'UnityEngine.HorizontalWrapMode'},1)
    g.invoke(text,'set_raycastTarget',{'System.Boolean'},false)
    g.invoke(text,'set_color',{'UnityEngine.Color'},ui.text_color)
    local outline=g.invoke(object,'AddComponent',{'System.Type'},ui.outline_type)
    g.invoke(outline,'set_effectColor',{'UnityEngine.Color'},ui.outline_color)
    g.invoke(outline,'set_effectDistance',{'UnityEngine.Vector2'},ui.outline_distance)
    return {object=object,text=text,rect=rect,visible=true}
  end)
  if not ok then
    destroy(g,object)
    error(marker)
  end
  return marker
end

local function native_markers(g)
  local displayed={}
  local manager=g.invoke(classes.world,'get_SpecialMonsterHudManager',{})
  if not manager then return displayed end
  local targets=g.get(manager,'m_MainScreenTipsTargets')
  if not targets then return displayed end
  local values=g.invoke(targets,'get_Values',{})
  local iterator=g.invoke(values,'GetEnumerator',{})
  while g.invoke(iterator,'MoveNext',{}) do
    local target=g.invoke(iterator,'get_Current',{})
    local state=g.get(target,'State')
    -- The game enum uses 1 for ScreenUI and 2 for HeadHud.
    if state==1 or state==2 then displayed[g.get(target,'WorldMapId')]=true end
  end
  return displayed
end

local function map_store(g)
  local manager=g.get(classes.store_manager,'p_instance')
  if not manager then return end
  local stores=g.get(manager,'m_typeDict')
  if stores and g.invoke(stores,'ContainsKey',{'System.Type'},classes.map_store_type) then
    return g.invoke(stores,'get_Item',{'System.Type'},classes.map_store_type)
  end
end

local function scan(ctx,g)
  if not ctx.world_ready() then
    records,counts,last_log={},nil,nil
    hide_overlay(g)
    return
  end
  if not classes then classes=load_classes(g) end
  outer_limit=math.max(50,math.min(50000,math.floor(ctx.setting('range_m',5000))))
  local store=map_store(g)
  if not store then
    records,counts={},nil
    hide_overlay(g)
    if last_log~='map_store_unavailable' then ctx.log('kibo_cache map_store_unavailable') end
    last_log='map_store_unavailable'
    return
  end
  local list=g.invoke(store,'get_specialMonsters',{})
  local total=list and g.invoke(list,'get_Count',{}) or 0
  local native=total>0 and native_markers(g) or {}
  local world=g.invoke(classes.world,'get_Instance',{})
  local scene=g.invoke(world,'get_CurWorldId',{})
  local found,seen,covered,remaining={},{},0,0
  for i=0,total-1 do
    local record=g.invoke(list,'get_Item',{'System.Int32'},i)
    local kind=g.invoke(record,'get_specialType',{})
    if labels[kind] and g.invoke(record,'get_mapId',{})==scene and
        not g.invoke(classes.map_store,'IsSpecialMonsterExpired',{'Protocal.Cs.WorldSpecialMonster'},record) then
      local id=g.invoke(record,'get_objId',{})
      if id>0 and not seen[id] then
        if native[id] then
          covered=covered+1
          seen[id]=true
        else
          local proto=g.invoke(record,'get_pos',{})
          if proto then
            -- The game's Position codec stores one hundred units per world meter.
            local x=g.invoke(proto,'get_x',{})/100
            local y=g.invoke(proto,'get_y',{})/100
            local z=g.invoke(proto,'get_z',{})/100
            if x~=0 or y~=0 or z~=0 then
              local point=g.new(classes.Vector3,{'System.Single','System.Single','System.Single'},x,y,z)
              found[#found+1]={position=point,x=x,y=y,z=z,kind=kind}
              seen[id]=true
            else
              remaining=remaining+1
            end
          else
            remaining=remaining+1
          end
        end
      end
    end
  end
  records=found
  counts=('records=%d native=%d fallback=%d no_position=%d range_m=%d'):format(total,covered,#records,remaining,outer_limit)
end

local function marker_position(g,camera,position,width,height,scale)
  local projected=g.invoke(camera,'WorldToViewportPoint',{'UnityEngine.Vector3'},position)
  local x,y,z=xyz(g,projected)
  x,y=(x-0.5)*width,(y-0.5)*height
  if x~=x or y~=y or math.abs(x)==math.huge or math.abs(y)==math.huge then return end
  local max_x=math.max(1,width/2-180*scale)
  local max_y=math.max(1,height/2-48*scale)
  if z>0 and math.abs(x)<=max_x and math.abs(y)<=max_y then return x,math.min(y+22*scale,max_y),'' end
  if z<=0 then x,y=-x,-y end
  if math.abs(x)+math.abs(y)<0.001 then y=-1 end
  local shrink=math.max(math.abs(x)/max_x,math.abs(y)/max_y)
  local arrow
  if math.abs(x)/max_x>=math.abs(y)/max_y then arrow=x<0 and '← ' or '→ '
  else arrow=y<0 and '↓ ' or '↑ ' end
  return x/shrink,y/shrink,arrow
end

local function separate_labels(placed,x,y,height,scale)
  local limit=math.max(1,height/2-48*scale)
  local gap=27*scale
  for _,offset in ipairs({0,1,-1,2,-2,3,-3,4,-4}) do
    local candidate=math.max(-limit,math.min(limit,y+offset*gap))
    local clear=true
    for _,point in ipairs(placed) do
      if math.abs(point.x-x)<160*scale and math.abs(point.y-candidate)<gap-0.1 then
        clear=false
        break
      end
    end
    if clear then y=candidate; break end
  end
  placed[#placed+1]={x=x,y=y}
  return y
end

local function draw_marker(g,marker,x,y,scale,label)
  if not marker.visible then
    active(g,marker.object,true)
    marker.visible=true
  end
  if marker.scale~=scale then
    g.invoke(marker.rect,'set_sizeDelta',{'UnityEngine.Vector2'},vec2(g,188*scale,40*scale))
    g.invoke(marker.text,'set_fontSize',{'System.Int32'},math.floor(21*scale+0.5))
    marker.scale=scale
  end
  if marker.label~=label then
    g.invoke(marker.text,'set_text',{'System.String'},label)
    marker.label=label
  end
  x,y=math.floor(x+0.5),math.floor(y+0.5)
  if marker.x~=x or marker.y~=y then
    g.invoke(marker.rect,'set_anchoredPosition',{'UnityEngine.Vector2'},vec2(g,x,y))
    marker.x,marker.y=x,y
  end
end

local function draw(ctx,g)
  local shown=0
  if #records>0 then
    local camera=assert(g.invoke(classes.Camera,'get_main',{}),'main camera unavailable')
    local manager=g.invoke(classes.world,'get_playerMgr',{})
    local player=g.invoke(manager,'get_myPlayerData',{})
    local px,py,pz=xyz(g,g.invoke(player,'get_mainControlPosition',{}))
    local width=g.invoke(classes.Screen,'get_width',{})
    local height=g.invoke(classes.Screen,'get_height',{})
    local scale=math.max(0.75,math.min(1.75,height/1080))
    local placed={}
    for _,record in ipairs(records) do
      local dx,dy,dz=record.x-px,record.y-py,record.z-pz
      local distance_sq=dx*dx+dy*dy+dz*dz
      if distance_sq<=outer_limit*outer_limit then
        local x,y,arrow=marker_position(g,camera,record.position,width,height,scale)
        if x then
          if not ui then create_overlay(g) end
          shown=shown+1
          local marker=ui.markers[shown]
          if not marker then
            marker=create_marker(g)
            ui.markers[shown]=marker
          end
          local meters=math.floor(math.sqrt(distance_sq)+0.5)
          local label=labels[record.kind][ui.chinese and 1 or 2]
          y=separate_labels(placed,x,y,height,scale)
          draw_marker(g,marker,x,y,scale,arrow..label..' '..meters..(ui.chinese and ' 米' or ' m'))
        end
      end
    end
  end
  if ui then
    for i=shown+1,#ui.markers do
      local marker=ui.markers[i]
      if marker.visible then
        active(g,marker.object,false)
        marker.visible=false
      end
    end
    if shown>0 and not ui.visible then
      active(g,ui.root,true)
      ui.visible=true
    elseif shown==0 then
      hide_overlay(g)
    end
  end
  local summary=counts..' shown='..shown
  if summary~=last_log then
    last_log=summary
    ctx.log('kibo_cache '..summary)
  end
end

function cache.on_start()
  classes,ui,records,outer_limit=nil,nil,{},nil
  scan_clock,draw_clock=scan_interval,0
  counts,last_log,last_error=nil,nil,nil
end

function cache.on_tick(ctx,dt)
  scan_clock=scan_clock+math.min(dt,scan_interval)
  draw_clock=draw_clock+math.min(dt,draw_interval)
  if draw_clock<draw_interval then return end
  draw_clock=0
  local g=ctx.game
  local ok,err=pcall(function()
    if scan_clock>=scan_interval then
      scan_clock=0
      scan(ctx,g)
    end
    if counts then draw(ctx,g) end
  end)
  if not ok then
    if err~=last_error then ctx.log('kibo_cache failed: '..tostring(err)) end
    last_error=err
    records,counts,last_log={},nil,nil
    if ui and not ui.ready then pcall(discard_overlay,g) else pcall(hide_overlay,g) end
  elseif counts then
    last_error=nil
  end
end

function cache.on_stop(ctx)
  local ok,err=pcall(discard_overlay,ctx.game)
  if not ok then ctx.log('kibo_cache stop_failed: '..tostring(err)) end
  records,counts={},nil
end

return cache

