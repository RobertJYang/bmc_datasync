# Copyright (c) 2024 Huawei Technologies Co., Ltd.
# openUBMC is licensed under Mulan PSL v2.
# You can use this software according to the terms and conditions of the Mulan PSL v2.
# You may obtain a copy of Mulan PSL v2 at:
#         http://license.coscl.org.cn/MulanPSL2
# THIS SOFTWARE IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
import os
from conanbase import ConanBase


class AppConan(ConanBase):
    def check_path_is_existed(self, path):
        if os.path.exists(path):
            return True
        return False
     
    def build(self):
        if self.options.qemu:
            self.__sed_payload_app_lua()
        super().build()


    def package(self):
        super().package()
        self.copy("permissions.ini", src="dist/")

    def package_info(self):
        pass
