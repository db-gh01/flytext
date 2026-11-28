-- Native command events hand us a plain string, without string:args().
-- Keep quoted font family names (and their spaces) as one argument.
local M = {}
function M.parse(line)
    local args, word, quote, started = {}, {}, nil, false
    for i = 1, #line do
        local ch = line:sub(i, i)
        if quote then
            if ch == quote then quote = nil else word[#word + 1] = ch end
        elseif ch == '"' or ch == "'" then
            quote, started = ch, true
        elseif ch:match('%s') then
            if started then args[#args + 1] = table.concat(word); word, started = {}, false end
        else word[#word + 1], started = ch, true end
    end
    if started then args[#args + 1] = table.concat(word) end
    return args
end
return M
