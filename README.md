# 4-Floor Elevator Controller Custom IP (`elevator_ip`) on Arty A7-35T MicroBlaze SoC

> Hệ thống điều khiển thang máy 4 tầng thiết kế dưới dạng **Custom IP chuẩn AMBA AXI4-Lite 32-bit** bằng Verilog HDL, tích hợp trên hệ thống **SoC MicroBlaze** chạy ở tần số `100 MHz` trên bo mạch **Digilent Arty A7-35T** (`XC7A35TICSG324-1L`), kết nối mạch mở rộng Pmod gồm 8 nút nhấn ngoài và LED ma trận 8×8.

---

## 1. Sơ đồ phần cứng & Đấu nối vật lý

### 1.1. Sơ đồ nguyên lý đấu nối Arty A7-35T và mạch mở rộng Pmod (JA, JB, JC)

![Sơ đồ nguyên lý đấu nối phần cứng Arty A7-35T và mạch mở rộng Pmod JA, JB, JC](docs/images/01_hardware_wiring.png)

### 1.2. Mô hình phần cứng chạy thực tế & Video Demo

![Mô hình phần cứng thực tế Digilent Arty A7-35T kết nối mạch mở rộng Pmod](docs/images/02_real_hardware.png)

#### 🎬 Video Demo vận hành thực tế trên YouTube
> **Bấm vào ảnh hoặc đường dẫn bên dưới để xem video demo trực tiếp trên YouTube:**
>
> [![Video Demo Hệ thống Thang máy 4 tầng trên Arty A7-35T](https://img.youtube.com/vi/SOqTzlb8sJo/hqdefault.jpg)](https://youtu.be/SOqTzlb8sJo)
>
> 🎬 **Video Demo Thực Tế (YouTube):** https://youtu.be/SOqTzlb8sJo  
> 📄 **Báo cáo chi tiết (PDF):** [Xem báo cáo `docs/Bao_Cao_Thiet_Ke_He_Thong_Nhung_Elevator_IP.pdf`](docs/Bao_Cao_Thiet_Ke_He_Thong_Nhung_Elevator_IP.pdf)

### 1.3. Bảng ánh xạ chân vật lý và linh kiện vào/ra

| Nhóm ngoại vi | Ký hiệu / Cổng | Chân FPGA (`XC7A35T`) | Mức tích cực / Ghi chú | Chức năng trong hệ thống |
|---|---|---|---|---|
| **4 Nút trên bo** | `BTN0` – `BTN3` | `D9`, `C9`, `B9`, `B8` | Active-HIGH (`IRQ 0`) | Gọi tầng **1 – 4 bên trong cabin** |
| **4 Công tắc gạt** | `SW0`, `SW1`, `SW2`, `SW3` | `A8`, `C11`, `C10`, `A10` | Active-HIGH (Thăm dò) | `SW0`: Quá tải · `SW1`: Dự phòng · `SW2`: Vật cản cửa · `SW3`: Dừng khẩn cấp |
| **4 LED đơn** | `LD4` – `LD7` | `H5`, `J5`, `T9`, `T10` | Active-HIGH (One-hot) | Hiển thị vị trí tầng hiện tại (nhấp nháy khi cabin đang di chuyển) |
| **4 LED RGB** | `LD0` – `LD3` | 12 chân RGB trên bo | Active-HIGH (PWM 12.5%) | `LD0`: Tắt · `LD1`: Trạng thái cửa · `LD2`: Trạng thái hệ thống/khẩn cấp · `LD3`: Hàng đợi |
| **Pmod JA (8 nút ngoài)** | `JA1` – `JA3` (`[2:0]`) | `G13`, `B11`, `A11` | Active-LOW (`PULLUP`, `IRQ 1`) | Gọi hành lang **đi lên** tại Tầng 1, Tầng 2, Tầng 3 |
| **Pmod JA (8 nút ngoài)** | `JA4`, `JA7`, `JA8` (`[5:3]`) | `D12`, `D13`, `B18` | Active-LOW (`PULLUP`, `IRQ 1`) | Gọi hành lang **đi xuống** tại Tầng 2, Tầng 3, Tầng 4 |
| **Pmod JA (2 nút cửa vàng)** | `JA9`, `JA10` (`[7:6]`) | `A18`, `K16` | Active-LOW (`PULLUP`, `IRQ 1`) | `JA9`: **Mở / giữ mở cửa** (theo mức) · `JA10`: **Đóng cửa nhanh** (cạnh lên) |
| **Pmod JB (LED Matrix)** | `JB1` – `JB10` (`mat_row[7:0]`) | `E15`, `E16`, `D15`, `C15`, `J17`, `J18`, `K15`, `J15` | Active-HIGH (Hàng Anode) | Quét 8 hàng LED ma trận 8×8 (`1088AS`), mắc nối tiếp **8 × điện trở `220–330 Ω`** |
| **Pmod JC (LED Matrix)** | `JC1` – `JC10` (`mat_col[7:0]`) | `U12`, `V12`, `V10`, `V11`, `U14`, `V14`, `T13`, `U13` | Active-LOW (Cột Cathode) | Xuất dữ liệu 8 cột điểm ảnh cho từng hàng quét (tần số quét `> 150 Hz`) |
| **Giao tiếp PC** | USB-UART | FT2232H (`COMx`, `115200 bps`) | `8-N-1` | Giám sát trạng thái thời gian thực và gửi phím tắt điều khiển từ máy tính |

> **Lưu ý phần cứng Pmod JA:** Toàn bộ 8 nút nhấn ngoài đấu nối trực tiếp về `GND` (lấy từ chân `GND` trên đầu cắm Pmod) và sử dụng điện trở kéo lên nội của FPGA (`PULLUP true` trong `hardware/constraints/pmod_ext_io.xdc`), không cần gắn điện trở kéo lên rời.

---

## 2. Kiến trúc hệ thống SoC & Lõi IP `elevator_ip`

### 2.1. Kiến trúc SoC MicroBlaze (`design_1`)

Hệ thống kết hợp vi xử lý mềm **MicroBlaze** (`64 KB` Local BRAM, `100 MHz`) với **9 ngoại vi AXI4-Lite Slave** qua bus `AXI Interconnect` và bộ gom ngắt kép `xlconcat_0` (`IRQ 0` cho 4 nút trên bo mạch, `IRQ 1` cho 8 nút ngoài Pmod JA):

![Kiến trúc tổng thể hệ thống SoC design_1](docs/images/03_soc_architecture.png)

![Sơ đồ khối Block Design trên Vivado IP Integrator](docs/images/04_vivado_block_design.png)

#### Bản đồ không gian địa chỉ AXI4-Lite (`32-bit`)

| Ngoại vi | Địa chỉ nền (`Base Address`) | Dải địa chỉ | Chức năng |
|---|---|---|---|
| `microblaze_0_local_memory` | `0x0000_0000` | `64 KB` | Bộ nhớ lệnh/dữ liệu BRAM cho MicroBlaze |
| `axi_gpio_led` | `0x4000_0000` | `64 KB` | Điều khiển 4 LED đơn `LD4..LD7` |
| `axi_gpio_sw` | `0x4001_0000` | `64 KB` | Đọc 4 công tắc gạt `SW0..SW3` |
| `axi_gpio_btn` | `0x4002_0000` | `64 KB` | Đọc & tạo ngắt `IRQ 0` cho 4 nút `BTN0..BTN3` |
| `axi_gpio_rgb` | `0x4003_0000` | `64 KB` | Điều khiển 12-bit màu cho 4 LED RGB `LD0..LD3` |
| `axi_gpio_ext_btn` | `0x4004_0000` | `64 KB` | Đọc & tạo ngắt `IRQ 1` cho 8 nút ngoài Pmod JA |
| `axi_gpio_matrix` | `0x4005_0000` | `64 KB` | Kênh 1 (`JB`): 8 hàng · Kênh 2 (`JC`): 8 cột LED ma trận 8×8 |
| `axi_uartlite_0` | `0x4060_0000` | `64 KB` | Giao tiếp USB-UART `115200 bps` |
| `axi_intc_0` | `0x4120_0000` | `64 KB` | Bộ quản lý ngắt vectơ ghép từ `xlconcat_0` |
| **`elevator_ip_0`** | **`0x44A0_0000`** | **`64 KB`** | **Custom IP lõi điều khiển thang máy 4 tầng** |

### 2.2. Kiến trúc nội lõi RTL (`elevator_core`) & Máy trạng thái 2 tầng

Lõi phần cứng được mô-đun hóa thành 4 khối chuyên biệt cùng bộ tạo xung cho phép đếm đồng bộ `tick_gen` (`10 Hz` ở chế độ thực tế, hỗ trợ `sim_fast` để mô phỏng nhanh):
- **`elev_queue.v`**: Quản lý 3 hàng đợi độc lập `cab_req_q[3:0]`, `hall_up_q[3:0]`, `hall_down_q[3:0]`; lọc lệnh biên bất hợp lệ (gọi lên Tầng 4, gọi xuống Tầng 1) và xóa chọn lọc theo chiều phục vụ.
- **`elev_scheduler.v`**: Khối tổ hợp thuần hiện thực **thuật toán lập lịch LOOK** — chỉ đi tới tầng xa nhất có yêu cầu rồi đảo chiều, tránh chạy thừa lên tầng biên và tránh bỏ đói yêu cầu.
- **`elev_door.v`**: Máy trạng thái con 4 pha (`DOOR_CLOSED` → `DOOR_OPENING` → `DOOR_OPEN` → `DOOR_CLOSING`) có khóa liên động vật cản (đảo chiều mở lại), quá tải (khóa cứng giữ mở) và giữ mở/đóng nhanh.
- **`elev_fsm.v`**: Máy trạng thái chính 5 trạng thái (`ST_IDLE`, `ST_MOVE_UP`, `ST_MOVE_DN`, `ST_DOOR`, `ST_EMERG`) bảo toàn nguyên vẹn hàng đợi khi dừng khẩn cấp.

![Kiến trúc phân cấp hai tầng bên trong elevator_core](docs/images/05_ip_internal.png)

![Sơ đồ chuyển trạng thái hai tầng giữa elev_fsm và elev_door](docs/images/06_fsm_state_diagram.png)

![Lưu đồ giải thuật lập lịch LOOK](docs/images/07_look_flowchart.png)

### 2.3. Bản đồ 6 thanh ghi AXI4-Lite của `elevator_ip` (`0x44A0_0000`)

| Offset | Tên thanh ghi | Quyền | Ý nghĩa các trường bit |
|---|---|---|---|
| `0x00` | `REG_CTRL` | R/W | `[0]` `sim_fast` · `[1]` `door_open_hold` · `[2]` `obstruction` · `[3]` `overload` · `[4]` `emergency_stop` |
| `0x04` | `REG_CMD` | W (Pulse) | `[3:0]` Cabin T1–T4 · `[6:4]` Sảnh Lên T1–T3 · `[11:9]` Sảnh Xuống T2–T4 · `[12]` Đóng nhanh · `[13]` Soft Reset |
| `0x08` | `REG_STATUS` | R | `[1:0]` `cur_floor` · `[3:2]` `direction` · `[5:4]` `door_state` · `[8:6]` `fsm_state` · `[9]` `moving` · `[10]` `door_blocked` · `[15:12]` One-hot tầng · `[31:16]` IP ID `0xE1E4` |
| `0x0C` | `REG_QUEUE` | R | `[3:0]` `cab_req_q` · `[7:4]` `hall_up_q` · `[11:8]` `hall_down_q` · `[15:12]` `any_q` |
| `0x10` | `REG_TIMER_MOVE` | R/W | Số nhịp `10 Hz` di chuyển qua mỗi tầng (mặc định `20` = `2.0 s/tầng`) |
| `0x14` | `REG_TIMER_DOOR` | R/W | `[15:0]` Thời gian mở/đóng cửa (`10` = `1.0 s`) · `[31:16]` Thời gian giữ mở tự đóng (`30` = `3.0 s`) |

---

## 3. Cấu trúc thư mục Repository

Repository được tổ chức tách bạch giữa **phần cứng FPGA**, **phần mềm nhúng C** và **tài liệu/hình ảnh**, loại bỏ toàn bộ thư mục tạm và tệp build dung lượng lớn của Vivado/Vitis (`.runs/`, `.cache/`, `.gen/`, `Debug/`):

```text
arty-a7-elevator-ip-soc/
├── README.md                              # Tài liệu kỹ thuật đầy đủ
├── .gitignore                             # Quy tắc loại trừ file build Vivado & Vitis
├── docs/
│   ├── Bao_Cao_Thiet_Ke_He_Thong_Nhung_Elevator_IP.pdf  # Báo cáo chi tiết đồ án (PDF biên dịch từ LaTeX)
│   └── images/                            # 11 hình ảnh minh họa (sơ đồ phần cứng, SoC, FSM, 2 ảnh waveform & ảnh mạch thật)
├── hardware/
│   ├── ip_repo/
│   │   └── elevator_ip_1_0/               # Gói Custom IP chuẩn IP-XACT sẵn sàng add vào Vivado IP Catalog
│   │       ├── component.xml              # Mô tả IP-XACT
│   │       ├── hdl/                       # 8 tệp Verilog RTL (elevator_core, elev_fsm/door/queue/scheduler, tick_gen, AXI Slave)
│   │       ├── drivers/                   # Driver C/H & Makefile đã vá lỗi tương thích Vitis Windows
│   │       ├── bd/                        # Script tích hợp Block Design
│   │       └── xgui/                      # Giao diện tham số hóa IP trên Vivado
│   ├── constraints/
│   │   └── pmod_ext_io.xdc                # Ràng buộc chân vật lý Pmod JA (PULLUP), JB, JC
│   └── sim/
│       ├── tb_elev_queue.v                # Testbench đơn vị khối hàng đợi (5/5 PASS)
│       ├── tb_elev_scheduler.v            # Testbench đơn vị bộ lập lịch LOOK (6/6 PASS)
│       ├── tb_elev_door.v                 # Testbench đơn vị khối cửa & an toàn (4/4 PASS)
│       ├── tb_elevator_core.v             # Testbench tích hợp cấp lõi RTL (6/6 PASS)
│       └── tb_elevator_ip.v               # Testbench kiểm chứng cấp giao diện AXI4-Lite
└── firmware/
    └── vitis_app/
        ├── main.c                         # Firmware điều khiển nhúng Vitis C (tách gọn 8 hàm con)
        └── lscript.ld                     # Linker script cấp phát bộ nhớ BRAM 64 KB
```

---

## 4. Phần mềm nhúng Vitis C (`firmware/vitis_app/main.c`)

Chương trình điều khiển được thiết kế theo vòng lặp siêu chu kỳ **không chặn (non-blocking)** kết hợp **ngắt cứng kép**, phân rã thành 8 hàm con `static` độc lập:
- `init_peripherals()`: Khởi tạo 6 khối `XGpio`, cấu hình `SetupInterrupt()` (`IRQ 0` & `IRQ 1`) và nạp thông số thời gian vào `elevator_ip`.
- `process_board_buttons()` / `process_ext_buttons()`: Xử lý ngắt kép có chống dội không chặn (`BTN_DEBOUNCE_LOOPS`) cho 4 nút cabin và 6 nút gọi sảnh + nút đóng nhanh.
- `process_door_open_hold()`: Xử lý nút vàng **Mở / giữ cửa** theo mức có chống dội, tự động kích mở cửa nếu thang đang ở trạng thái nghỉ `IDLE`.
- `process_uart_input()`: Hỗ trợ điều khiển song song qua bàn phím PC (`1–4`: Cabin, `q/w/e`: Sảnh lên, `a/s/d`: Sảnh xuống, `c`: Đóng nhanh, `r`: Soft Reset, `t`: Kịch bản test LOOK, `o/x/v/z`: Bật/tắt giữ mở, vật cản, quá tải, khẩn cấp).
- `update_ctrl_reg()` & `update_outputs()`: Hợp nhất tín hiệu phần cứng/UART ghi `REG_CTRL`, điều khiển LED đơn, LED RGB (PWM giảm chói 12.5%) và xuất bảng trạng thái gọn lên Serial Terminal.
- `matrix_build_frame()` & `matrix_scan_step()`: Ánh xạ góc xoay + chân hàn thực tế Pmod `JB`/`JC` và quét đa hợp 8 hàng chống bóng ma (`> 150 Hz`).

![Bố cục hiển thị số tầng và mũi tên trên LED ma trận 8x8](docs/images/08_led_matrix_layout.png)

---

## 5. Kết quả mô phỏng, tổng hợp & kiểm thử thực tế

### 5.1. Tổng hợp tài nguyên & định thời trên Vivado 2022.2 (`XC7A35TICSG324-1L`, `100 MHz`)

| Hạng mục | Kết quả sau Place & Route | Tỉ lệ chiếm dụng / Đánh giá |
|---|---|---|
| **Slice LUTs** | `2,223 / 20,800` | `10.69%` (riêng lõi `elevator_ip` rất gọn nhẹ) |
| **Slice Registers (FF)** | `2,226 / 41,600` | `5.35%` |
| **Block RAM (BRAM 36Kb)** | `16 / 50` | `32.00%` (`64 KB` MicroBlaze Local Memory) |
| **Latch phát sinh** | `0` | Đạt chuẩn thiết kế đồng bộ |
| **WNS / WHS (Timing)** | **`+1.949 ns`** / **`+0.053 ns`** | Đạt `100 MHz` với biên dự phòng rộng |
| **Tổng công suất tiêu thụ** | `0.189 W` | Hoạt động mát, ổn định lâu dài |
| **Lỗi DRC** | `0` | Sẵn sàng sinh bitstream nạp mạch |

### 5.2. Mô phỏng hành vi XSIM (`tb_elevator_core.v`) & Log vận hành thực tế (`COM10`)

Toàn bộ **6/6 kịch bản RTL** (di chuyển đơn, lập lịch LOOK đa yêu cầu, khóa liên động vật cản/quá tải, lọc lệnh biên, dừng khẩn cấp bảo toàn hàng đợi, Soft Reset) và **10/10 ca kiểm thử nghiệm thu phần cứng** đều đạt `PASS`.

![Dạng sóng mô phỏng hành vi lõi elevator_core — nửa trên (Test 1 và Test 2)](docs/images/09_xsim_waveform.png)

![Dạng sóng mô phỏng hành vi lõi elevator_core — nửa dưới (hàng đợi, err_cnt = 0 và stop_log)](docs/images/09b_xsim_waveform_lower.png)

![Kết quả giám sát vận hành thực tế trên Vitis Serial Terminal COM10](docs/images/10_uart_terminal.png)

---

## 6. Hướng dẫn tái tạo, Build & Nạp mạch

### Yêu cầu công cụ
- **Xilinx Vivado 2022.2** (kèm board files `digilentinc.com:arty-a7-35:part0:1.1`)
- **Xilinx Vitis IDE 2022.2**
- Bo mạch **Digilent Arty A7-35T** và mạch mở rộng Pmod đấu nối theo Mục 1

### Các bước thực hiện
1. **Tạo dự án Vivado & thêm Custom IP:**
   - Tạo dự án mới chọn bo mạch **Arty A7-35**.
   - Vào **Settings → IP → Repository**, trỏ đường dẫn tới thư mục `hardware/ip_repo/elevator_ip_1_0`.
2. **Xây dựng Block Design (`design_1`):**
   - Thêm `MicroBlaze` (`64 KB` BRAM, bật Interrupt Controller `axi_intc_0`), `axi_uartlite_0`, `elevator_ip_0`, 6 khối `axi_gpio` (4 ngoại vi trên bo + `axi_gpio_ext_btn` 8-bit bật ngắt + `axi_gpio_matrix` dual-channel 8-bit) và `xlconcat_0` (2 ngõ vào ngắt).
   - Chạy **Connection Automation**, đặt cổng ngoài `ext_btn`, `mat_row`, `mat_col` khớp với tên trong `hardware/constraints/pmod_ext_io.xdc`.
   - Thêm file ràng buộc `hardware/constraints/pmod_ext_io.xdc`, chạy **Generate Bitstream** và **Export Hardware (Include Bitstream)** ra tệp `.xsa`.
3. **Biên dịch & Nạp firmware trên Vitis IDE 2022.2:**
   - Tạo Platform Project từ tệp `.xsa`, sau đó tạo Application Project (Empty Application C).
   - Chép `firmware/vitis_app/main.c` vào thư mục `src/` của ứng dụng.
   - Nhấn **Build Project**, kết nối cáp USB-UART tới Arty A7-35T, mở **Vitis Serial Terminal** (`115200 bps, 8-N-1`) và chọn **Run As → Launch Hardware**.
