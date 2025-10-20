local module = {}

local receiver = require 'mc.cnc.server'

module.__index = module

function module.new(...)
    return module
end

function module:call_remote_class_method(_, _, _, method, _, _, datas)
    receiver.callback(_, _, _, method, _, _, datas)
end

return module
