-- Copyright (c) 2025 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--         http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.

local skynet = require 'skynet'
require 'skynet.manager'
local log = require 'mc.logging'
local datasync_service = require 'datasync_service'

local CMD = {}
local app = nil

function CMD.exit()
    app:exit()
    log:info('bmc_datasync service exit')
end

skynet.start(function()
    skynet.uniqueservice('sd_bus')
    skynet.register('.bmc_datasync')
    local ok, err = pcall(function()
        app = datasync_service.new()
    end)
    if not ok then
        log:error('bmc_datasync app start failed, err:%s', err)
    end

    skynet.dispatch('lua', function(_, _, cmd, ...)
        local f = assert(CMD[cmd])
        skynet.ret(skynet.pack(f(...)))
    end)
end)
