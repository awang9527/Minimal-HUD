-- Minimal Tactical HUD — Bilingual (ZH / EN) Helper
local M = {
    lang = 1, -- 1 = Chinese, 2 = English
}

function M.t(zh, en)
    if M.lang == 2 then return en or zh end
    return zh or en
end

function M.choices(zh_list, en_list)
    if M.lang == 2 and type(en_list) == 'table' then return en_list end
    return zh_list
end

function M.spec_str(v)
    if type(v) ~= 'table' then return v end
    if M.lang == 2 then return v.en or v.zh or '' end
    return v.zh or v.en or ''
end

function M.flatten_spec(spec)
    if type(spec) ~= 'table' then return spec end
    local out = {}
    for k, v in pairs(spec) do
        if k == 'choices' and type(v) == 'table' then
            local cl = {}
            for i = 1, #v do cl[i] = M.spec_str(v[i]) end
            out[k] = cl
        elseif k == 'label' or k == 'description' or k == 'mod' then
            out[k] = M.spec_str(v)
        else
            out[k] = v
        end
    end
    return out
end

return M
