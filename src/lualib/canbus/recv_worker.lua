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
local log = require 'mc.logging'
local canbus_driver = require 'libsoc_adapter.canfd'

skynet.register_protocol({
    name = 'CAN-FD',
    id = 251,
    pack = skynet.pack,
    unpack = skynet.unpack
})

return function (worker)
    local channel = worker:recv()
    log:notice('canbus [%s] recv worker is started ...', channel)

    local driver = canbus_driver.new(channel)
    while worker:is_running() do
        local ok, msg = pcall(driver.read_canfd, driver, 100)
        if not ok then
            log:info('canbus [%s] read from canbus failed, error: %s', channel, msg)
            skynet.sleep(100)
        else
            skynet.send('.bmc_datasync', 'CAN-FD', 'recv', msg)
        end
    end
end