# bmc_datasync

当前组件主要负责不同的BMC设备实体之间的数据同步功能。

当前组件支持的不同的BMC设备实体之间数据同步通信的方式有：

- 基于 **TCP-IP** 的设备内部以太网络通信同步
- 基于 **CAN-FD** 的设备内部总线通信同步

# 1 基于 TCP-IP 方式同步

# 2 基于 CAN-FD 方式同步
## 2.1 CAN-FD 总线介绍
在不同的设备之间有一条 CAN-FD 总线，每个BMC设备相当于挂接在这个总线上的设备，可以从总线获取或者向总线发布数据。如下图：

```plantuml
@startuml

title CAN-FD总线通信示意图

package "Bus" {
    [CAN-FD] <<Bus>>
}

package "Devices" {
    [device A] <<Device>>
    [device B] <<Device>>
    [device C] <<Device>>
}

' device connect to bus
[CAN-FD] -[#ff0000]-> [device A]: mount and dataflow
[CAN-FD] -[#ff0000]-> [device B]: mount and dataflow
[CAN-FD] -[#ff0000]-> [device C]: mount and dataflow

' device upload data to bus
[device A] -[#ff9f43]-> [CAN-FD]: publish the message from device A
[device B] -[#ff9f43]-> [CAN-FD]: publish the message from device B
[device C] -[#ff9f43]-> [CAN-FD]: publish the message from device C

' device download data from bus
[CAN-FD] -[#59a14f]-> [device A]: subscribe the message from bus
[CAN-FD] -[#59a14f]-> [device B]: subscribe the message from bus
[CAN-FD] -[#59a14f]-> [device C]: subscribe the message from bus

legend right
    color labels:
    <color:#ff0000>- mount related device to bus
    <color:#ff9f43>- publish dataflow from device to bus
    <color:#59a14f>- subscribe dataflow from bus to device
end legend
@enduml
```

## 2.2 CAN-FD 总线应用框架

当前 CAN-FD 总线总体上使用场景受限，因此当前基于 CAN-FD 总线的消息收发应用框架实现在 bmc_datasync/canbus 中。具体的应用框架代码说明如下：

```shell
mds
  |-- model.json  ########## 实现整体的 CAN-FD 功能的使能，以及通用配置模型定义
src
  |-- debug
    |-- lualib
      |-- canbus_test
        |-- init.lua  ###### 实现基于 CAN-FD 总线的测试广播消息的发送，以及 CAN-FD 总线的数据统计信息
  |-- lualib
    |-- canbus
      |-- collection.lua  ## 实现 CANBUS 总线集合类处理，采用单例模式提供对外的总线初始化，批量发送，统计信息等功能接口
      |-- definition.lua  ## 实现 CANBUS 的全局常量定义
      |-- instance.lua  #### 实现单个 CANBUS 的总线类处理，提供对外的单个总线实例的初始化，发送，接收等功能接口
      |-- hello.lua  ####### 实现 CANBUS 的心跳报文处理
      |-- receiver.lua  #### 实现 CANBUS 消息异步接收类处理
  |-- service
    |-- main.lua  ########## bmc_datasync 组件的服务启用入口
```