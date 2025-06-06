-- Copyright (c) 2025 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--         http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.

local class = require 'mc.class'
local log = require 'mc.logging'
local singleton = require 'mc.singleton'

local debug_hander = class()

function debug_hander:ctor()
    -- do nothing
    log:notice('debug handler is generated.')
end

function debug_hander:send_test_boardcast(channel)
    if not channel or type(channel) ~= 'number' then
        return
    end
    log:notice('prepare to send test boardcast to channel [%d]', channel)
end

function debug_hander:print_metrics(channel)
    local chan = channel
    if not channel then
        chan = 0xFF
    end
    log:notice('prepare to print metrics for channel [%d]', chan)
end

return singleton(debug_hander)