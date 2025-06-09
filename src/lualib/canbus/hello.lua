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
local common = require 'canbus.common'

local hello = {}
hello.__index = hello

local pattern = bs.new([[<<cmd, reserved, identifier, channel, magic:32/little>>]])

function hello.send(can_channel, can_id, msg)
    local data = pattern:pack({
        cmd = 0x5A,
        reserved = 0,
        identifier = can_channel.identifier,
        channel = can_channel.channel,
        magic = can_channel.magic
    })
    if not data then
        log:error('pack hello message payload failed.')
        return false
    end

    -- hello message can-fd frame
    local hello_frame = common.canfd_frame_pattern:pack({
        can_id = can_id,
        len = #data,
        flags = 0,
        reserved = 0,
        payload = data
    })
    if not hello_frame then
        log:error('pack hello message frame failed.')
        return false
    end

    -- hello message timeout is fixed at 100 milliseconds
    local ok, err = pcall(can_channel.driver.write_canfd, can_channel.driver, hello_frame, #hello_frame, 100, 0)
    if not ok then
        log:error('send hello message failed, error: %s', err)
        return false
    end

    return true
end

return hello