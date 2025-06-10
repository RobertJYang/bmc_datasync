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

local common = {}

-- frame_id: the frame identifier of canbus frame
-- trans_id: the transmission id of specific canbus message
-- dest_id : the destination of canbus message to
-- src_id  : the source of canbus message from
-- eff_flag: error message frame flag(0 = data, 1 = error message)[from can.h -- linux]
-- rtr_flag: remote transmission request flag(1 = rtr frame)[from can.h -- linux]
-- extend  : frame format flag(0 = standard 11 bit, 1 = extended 29 bit)[from can.h -- linux]
common.canfd_id_pattern = bs.new([[<<
    frame_id:11,
    trans_id:6,
    dest_id:6,
    src_id:6,
    eff_flag:1,
    rtr_flag:1,
    extend:1
>>]])

common.canfd_cmds = {
    HELLO = {SEND = 0x5A, RECV = 0xA5}
}

common.canfd_options = {
    RECV_PROTOCOL_ID = 252,
    SEND_TIMEOUT_MS = 100
}

return common