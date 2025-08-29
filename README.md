# bmc_datasync

当前组件主要负责不同的BMC设备实体之间的数据同步功能。

当前组件支持的不同的BMC设备实体之间数据同步通信的方式有：

- 基于 **TCP-IP** 的设备内部以太网络通信同步
- 基于 **CAN-FD** 的设备内部总线通信同步

# 1 基于 TCP-IP 方式同步

# 2 基于 CAN-FD 方式同步
## 2.1 CAN-FD 总线介绍
在不同的设备之间有一条 CAN-FD 总线，每个BMC设备相当于挂接在这个总线上的设备，可以从总线获取或者向总线发布数据。如下图：

```mermaid
flowchart TD
    %% define style of flowchart
    classDef busNode fill:#999, stroke:#333, stroke-width:4px
    classDef deviceNode fill:#999, stroke:#333, stroke-width:2px

    %% define nodes
    Bus[CAN-FD]:::busNode
    Device1[device A]:::deviceNode
    Device2[device B]:::deviceNode
    Device3[device C]:::deviceNode

    %% define connections and flows between devices and bus
    Bus -- 订阅消息 --> Device1
    Device1 -- 发布消息 --> Bus

    Bus -- 订阅消息 --> Device2
    Device2 -- 发布消息 --> Bus

    Bus -- 订阅消息 --> Device3
    Device3 -- 发布消息 --> Bus
```

## 2.2 CAN-FD 总线应用框架

### 2.2.1 CAN-FD 总线应用框架处理流程总览

```mermaid
flowchart LR
    A@{shape: stadium, label: "service start"}
    B@{shape: win-pane, label: "canbus definitions"}
    Comment@{shape: braces, label: "NOTE：当前 dispatcher 主要作用于对象的分发处理，后续住部分存在瓶颈，需要使用队列进行分流优化处理"}
    style Comment color:red
    subgraph MAIN
        direction TB
        direction TB
        A --> collection
        collection --> |channels supported|instanceA & instanceB
        instanceA --> |listen canbus|dispatcher
        instanceB --> |listen canbus|dispatcher
        A --> |register message handlers|dispatcher
        dispatcher --> |command heartbeat|heartbeat
        dispatcher --> |command 1|handler1
        dispatcher --> |command 2|handler2
        dispatcher --> |command ...|handler...
    end
    subgraph DEF
        direction TB
        B
    end
    subgraph ACTOR
        direction TB
        ActorA
        ActorB
    end
    DEF --> |definitions flow|MAIN
    ACTOR --> |get remote property|MAIN
    ACTOR --> |call remote method |MAIN
    Comment
```

### 2.2.2 CAN-FD 总线应用框架代码结构

当前 CAN-FD 总线总体上使用场景受限，因此当前基于 CAN-FD 总线的消息收发应用框架实现在 bmc_datasync/canbus 中。具体的应用框架代码说明如下：

```shell
mds
  |-- model.json  ############### 实现整体的 CAN-FD 功能的使能，以及通用配置模型定义
  |-- debug
    |-- model.json  ############# 实现整体的 CAN-FD 调测功能的配置模型定义
src
  |-- lualib
    |-- canbus
      |-- definition.lua  ####### 实现 CANBUS 的全局常量定义
      |-- collection.lua  ####### 实现 CANBUS 总线集合类处理，采用单例模式提供对外的总线初始化，批量发送，统计信息等功能接口
      |-- instance.lua  ######### 实现单个 CANBUS 的总线类处理，提供对外的单个总线实例的初始化，发送，接收等功能接口
      |-- receiver.lua  ######### 实现 CANBUS 消息异步接收类处理
      |-- dispatcher.lua  ####### 实现 CANBUS 消息的分发和监控处理
      |-- heartbeat.lua  ######## 实现 CANBUS 的心跳报文处理
      |-- remote_access.lua  #### 实现基于 CANBUS 的远程访问，包括远程属性访问和远程方法调用
    |-- debug
      |-- handler.lua  ########## 实现基于 CAN-FD 总线的调测命令
  |-- service
    |-- main.lua  ############### bmc_datasync 组件的服务启用入口
```