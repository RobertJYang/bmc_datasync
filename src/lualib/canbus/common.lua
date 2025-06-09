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

common.canfd_id_pattern = bs.new([[<<
    frame_id:11,
    trans_id:6,
    dest_id:6,
    src_id:6,
    eff_flag:1,
    rtr_flag:1,
    extend:1
>>]])
common.canfd_frame_pattern = bs.new([[<<
    can_id:4/string,
    len:1/unit:8,
    flags:1/unit:8,
    reserved:2/unit:8,
    payload/string
>>]])

return common