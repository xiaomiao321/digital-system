# MP3-TF-16P FPGA 音乐播放控制器

基于 EGO1 开发板 (XC7A35T-1CSG324C) 控制 MP3-TF-16P 模块播放 TF 卡中的音乐。

## 硬件接线

### FPGA 与 MP3-TF-16P 模块

| EGO1 引脚 | FPGA 端口 | MP3-TF-16P 模块 | 说明 |
|-----------|-----------|-----------------|------|
| N5 | `tx` | RX | UART 串口发送 (FPGA -> MP3) |
| GND | — | GND | 共地 |

> 仅需 **2 根线**: UART TX + GND。MP3-TF-16P 模块由独立 5V 供电。

### FPGA 与板载外设

| EGO1 引脚 | FPGA 端口 | 板载资源 | 功能 |
|-----------|-----------|----------|------|
| P17 | `clk` | 100MHz 晶振 | 系统时钟 |
| P15 | `rst_n` | RST 按钮 (S5) | 低电平复位 |
| R11 | `btn_play` | S0 | 播放/暂停 |
| R17 | `btn_next` | S1 | 下一曲 |
| R15 | `btn_prev` | S2 | 上一曲 |
| V1 | `btn_vol_up` | S3 | 音量+ |
| U4 | `btn_vol_down` | S4 | 音量- |
| F6 | `led` | LED0 (D0) | 工作状态指示 |

## 实现功能

1. **自动初始化**：上电后等待 2 秒让 MP3 模块就绪，然后自动执行初始化序列：
   - 选择存储设备为 TF 卡
   - 设置音量为 15 (范围 0~30)
   - 播放 TF 卡中的第 1 首曲目
2. **播放控制**：5 个按键实现音乐播放控制：
   - S0: 播放/暂停
   - S1: 下一曲
   - S2: 上一曲
   - S3: 音量增加 (每次 +1，上限 30)
   - S4: 音量减少 (每次 -1，下限 0)
3. **状态指示**：LED0 在控制器空闲（可响应按键）时亮起

## YX5200 串口协议

- 波特率: 9600, 8N1
- 命令帧: 10 字节，含起始符 0x7E、结束符 0xEF
- 校验和: 负载字节和的双字节补码

## 工程结构

```
final_proj/
├── src/
│   ├── baud_gen.v      # 波特率发生器 (9600Hz)
│   ├── uart_tx.v       # UART 发送器 (8N1)
│   ├── debounce.v      # 按键消抖 (20ms)
│   ├── edge_detect.v   # 上升沿检测
│   ├── mp3_ctrl.v      # MP3 控制器核心 (状态机+组帧)
│   └── mp3_top.v       # 顶层模块
├── constrs_1/
│   └── mp3_top.xdc     # 引脚约束文件
└── final_proj.xpr      # Vivado 工程文件
```

## 验证步骤

1. **准备 TF 卡**: 将 mp3 格式的音乐文件放入 TF 卡根目录，文件名以数字开头方便排序
2. **连接硬件**:
   - 将 EGO1 的 **N5 引脚**连接到 MP3-TF-16P 模块的 **RX 引脚**
   - 将 **GND** 连接到模块的 **GND**
   - MP3-TF-16P 模块插入 TF 卡，连接 **5V 电源**和 **音箱/耳机**
3. **Vivado 操作**:
   - 打开 Vivado 工程 `final_proj.xpr`
   - 添加源文件: `src/baud_gen.v`, `src/uart_tx.v`, `src/debounce.v`, `src/edge_detect.v`, `src/mp3_ctrl.v`, `src/mp3_top.v`
   - 添加约束文件: `constrs_1/mp3_top.xdc`
   - 设置 `mp3_top` 为顶层模块
   - 运行 Synthesis
   - 运行 Implementation
   - 生成 Bitstream
4. **下载程序**: 连接 EGO1 USB 下载线，通过 Vivado Hardware Manager 将 bitstream 写入 FPGA
5. **功能测试**:
   - 上电后约 2 秒，MP3 模块应自动开始播放第 1 首曲目
   - LED0 亮起表示控制器进入空闲就绪状态
   - 按下 S1 (Next) / S2 (Prev): 切换曲目
   - 按下 S0 (Play): 播放/暂停
   - 按下 S3 (Vol+): 音量增加
   - 按下 S4 (Vol-): 音量减少
   - 按下 S5 (RST): 复位 FPGA，重新执行初始化流程
