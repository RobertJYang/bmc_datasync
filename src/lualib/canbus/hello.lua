-- Copyright (c) 2025 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--         http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.

local bs = require 'mc.bitstring'
local log = require 'mc.logging'

local hello = {}
hello.__index = hello

local pattern = bs.new([[<<cmd, reserved, identifer, channel, magic:32/little>>]])

function hello.send(can, msg)
    local data = pattern:pack({
        cmd = 0x5A,
        reserved = 0,
        identifer = can.identifer,
        channel = can.channel,
        magic = can.magic
    })
    if not data then
        log:error('pack send message failed')
        return false
    end

    -- hello message timeout is fixed at 100 milliseconds
    local ok, err = pcall(can.driver.write_canfd, can.driver, data, #data, 100, 0)
    if not ok then
        log:error('send hello message failed, error: %s', err)
        return false
    end

    return true
end

return hello