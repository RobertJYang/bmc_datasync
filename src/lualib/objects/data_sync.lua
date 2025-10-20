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
local consts = require 'constants'
local singleton = require 'mc.singleton'

local module = class{}

function module:ctor()
    self.communication_type = nil
    self.tcp_enabled = false
    self.sync_role = nil
end

function module:register(mdb_object, signal, type, role)
    self.communication_type = type
    self.sync_role = role
    mdb_object.property_changed:on(function(name, value, sender)
        if name ~= 'Enabled' and name ~= 'DataSyncRole' then
            return
        end

        if name == 'Enabled' then
            self.tcp_enabled = value
            signal:emit(name, value)
        elseif name == 'DataSyncRole' then
            self.sync_role = value
            signal:emit(name)
        end
    end)
    self.tcp_enabled = mdb_object.Enabled
    self.sync_role = mdb_object.DataSyncRole
end


return singleton(module)