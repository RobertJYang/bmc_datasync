-- Copyright (c) 2025 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--         http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.

local log = require 'mc.logging'
local bs = require 'mc.bitstring'
local definition = require 'canbus.definition'
local canbus_collection = require 'canbus.collection'

local debug_handler = {}

local function parse_target(target)
    local items = utils.split(target, ':')
    if not items or #items < 2 then
        log:error('target [%s] does not contains valid protocol', target)
        return false
    end
    local protocol = items[1]
    if protocol ~= 'TCP' and protocol ~= 'CAN' then
        log:error('target [%s] contains an unsupported protocol')
        return false
    end

    items = utils.split(items[2], '/')
    if not items or #items < 2 then
        log:error('target [%s] does not contains valid address', target)
        return false
    end
    local address = items[1]

    local channel = tonumber(items[2])
    if not channel or (protocol == 'TCP' and channel <= 0) or (protocol == 'CAN' and channel > 1) then
        log:error('target [%s] contains an unsupported channel', target)
        return false
    end

    return true, protocol, address, channel
end


function debug_handler.get_remote_properties(target, object, interface, properties)
    local ok, protocol, address, channel = parse_target(target)
    if not ok then
        return false
    end
    log:notice('get remote properties via [protocol: %s, addr: %s, chan: %s]', protocol, address, channel)

    -- NOTE: specific process is to be implemented
    return true
end

function debug_handler.call_remote_method(target, object, interface, method, signature, args)
    local ok, protocol, address, channel = parse_target(target)
    if not ok then
        return false
    end
    log:notice('call remote method via [protocol: %s, addr: %s, chan: %s]', protocol, address, channel)

    -- NOTE: specific process is to be implemented
    return result
end

return debug_handler