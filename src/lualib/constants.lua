-- Copyright (c) 2025 Huawei Technologies Co., Ltd.
-- openUBMC is licensed under Mulan PSL v2.
-- You can use this software according to the terms and conditions of the Mulan PSL v2.
-- You may obtain a copy of Mulan PSL v2 at:
--         http://license.coscl.org.cn/MulanPSL2
-- THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
-- EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
-- MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
-- See the Mulan PSL v2 for more details.

local const = {}
const.__index = const

const.SKYNET_ONE_SECOND = 100  -- 通过skynet延时的时间单位（100/秒）

const.SYNC_MODE_REALTIME = 0  -- 0：实时同步
const.SYNC_MODE_PERIOD = 1  -- 1：周期性同步
const.COMMUNICATION_TYPE_CAN = 0  -- 0：CAN通道通信
const.COMMUNICATION_TYPE_TCP = 1  -- 1：TCP通信

const.DATASYNC_ROLE_RECEIVER = 0  -- 0表示当前节点是接收者
const.DATASYNC_ROLE_SENDER = 1  -- 1表示当前节点是发送者

return const