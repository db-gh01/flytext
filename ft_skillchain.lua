-- Property messages follow MyDispAction and Windower action message resources.
-- Resolve from the result message, never the weapon skill that closed a chain.
local M = {}
local names = {
    [288]={'光','Light'}, [289]={'闇','Darkness'},
    [290]={'重力','Gravitation'}, [291]={'分解','Fragmentation'},
    [292]={'湾曲','Distortion'}, [293]={'核熱','Fusion'},
    [294]={'収縮','Compression'}, [295]={'溶解','Liquefaction'},
    [296]={'硬化','Induration'}, [297]={'振動','Reverberation'},
    [298]={'貫通','Transfixion'}, [299]={'切断','Scission'},
    [300]={'炸裂','Detonation'}, [301]={'衝撃','Impaction'},
    [767]={'極光','Radiance'}, [768]={'黒闇','Umbra'},
}
-- The same property can heal an absorbing target instead of dealing damage.
for id=385,398 do names[id] = names[id-97] end
names[769], names[770] = names[767], names[768]
-- Generic/exceptional messages identify a chain without a standard property.
local generic = {[196]=true,[223]=true,[302]=true,[732]=true}
function M.source(message)
    if names[message] or generic[message] then return {kind='skillchain',id=message} end
end
function M.name(message,language)
    local property = names[message]
    if property then return (language == 'ja' and '連携-'..property[1] or 'SC-'..property[2]) end
    if generic[message] then return language == 'ja' and '連携' or 'SC' end
    return ''
end
return M
