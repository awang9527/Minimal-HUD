local requested, rejected, subscribed = 0, {}, {}
Gui.canvas=function(spec)
    requested=requested+1
    if requested>16 then
        rejected[#rejected+1]=spec.layer
        return nil
    end
    return canvas(spec)
end
HD2Data.on=function(name, callback, options)
    local key=options.owner..':'..options.id
    subscribed[name]=subscribed[name] or {}
    subscribed[name][key]=callback
    return {unsubscribe=function() subscribed[name][key]=nil end,active=function() return true end}
end
local pos={x=1,y=26,z=0}
local kind='1A7FCDFF98C664B0'
local marks={{entity=1,type=kind,enemy=true,position=pos,health=2400}}
HD2Data.marks=function() return marks end
aim.forward={x=0,y=1,z=0}
require('mods/minimal_hud/main')
frames(1)
set('tgt_on',true);set('tgt_t3',true);set('tgt_t4',true);set('tgt_t1',false);set('tgt_t2',false)
set('tgt_marks',true);set('tgt_direct',true);set('tgt_zones',true)
local panel=assert(layers[24])
local labels={}
function panel:text(text) labels[text]=true end
frames(62)
local marked=panel.rects==10 and labels['2400/2400']~=nil
marks={};frames(2);labels={}
for _,damage in pairs(subscribed.entity_damaged or {}) do
    damage({entity_id=1,entity={position=function() return pos end},enemy=true,local_attacker=true,type=kind,health=1960,max_health=2400,damage=440})
end
frames(2)
local hit=panel.rects==10 and labels['1960/2400']~=nil
local report=string.format('MDL3 cap=16 requested=%d rejected=[%s] Q=%s hit=%s',requested,table.concat(rejected,','),tostring(marked),tostring(hit))
assert(original or (requested==16 and #rejected==0 and marked and hit and layers[93] and layers[25] and layers[63]),report)
assert(original or layers[26].triangles == 66, 'bars_sh count '..layers[26].triangles)
shutdown()
return report
