#include "xparameters.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xil_exception.h"
#include "xuartlite_l.h"
#include "xgpio.h"
#include "xintc.h"
#include "elevator_ip.h"

#define ELEV_BASE   XPAR_ELEVATOR_IP_0_S00_AXI_BASEADDR
#define UART_BASE   XPAR_AXI_UARTLITE_0_BASEADDR
#define INTC_ID     XPAR_AXI_INTC_0_DEVICE_ID

/* 2 nguon ngat noi qua xlconcat_0 -> axi_intc_0 (In0=BTN board, In1=BTN ngoai JA) */
#define BTN_INTR_ID      XPAR_AXI_INTC_0_AXI_GPIO_BTN_IP2INTC_IRPT_INTR
#define EXT_BTN_INTR_ID  XPAR_AXI_INTC_0_AXI_GPIO_EXT_BTN_IP2INTC_IRPT_INTR

#define REG_CTRL       ELEVATOR_IP_S00_AXI_SLV_REG0_OFFSET   /* 0x00 */
#define REG_CMD        ELEVATOR_IP_S00_AXI_SLV_REG1_OFFSET   /* 0x04 */
#define REG_STATUS     ELEVATOR_IP_S00_AXI_SLV_REG2_OFFSET   /* 0x08 */
#define REG_QUEUE      ELEVATOR_IP_S00_AXI_SLV_REG3_OFFSET   /* 0x0C */
#define REG_TIMER_MOVE ELEVATOR_IP_S00_AXI_SLV_REG4_OFFSET   /* 0x10 */
#define REG_TIMER_DOOR ELEVATOR_IP_S00_AXI_SLV_REG5_OFFSET   /* 0x14 */

/* Thoi gian van hanh thang may (1 giay = 10 tick o nhip 10 Hz - sua tai day) */
#define ELEV_MOVE_TICKS         20U     /* 2.0 giay / tang */
#define DOOR_MOVE_TICKS         10U     /* 1.0 giay mo / dong cua */
#define DOOR_HOLD_TICKS         30U     /* 3.0 giay giu cua mo roi tu dong */

/* Tham so dinh thoi khong chan (non-blocking) theo so vong lap while(1) */
#define MATRIX_HOLD_LOOPS       40U     /* Giu moi hang ~0.4-0.8ms -> quet 8 hang >150Hz khong nhay */
#define BTN_DEBOUNCE_LOOPS      8000U   /* Chong doi phim ~20-30ms */
#define DOPEN_DEBOUNCE_LOOPS    1500U   /* Chong doi nut giu mo cua theo muc */

/* Bang mau 3-bit cho LED RGB Arty A7 (Bit2=R, Bit1=G, Bit0=B) */
#define RGB_OFF     0x0U
#define RGB_BLUE    0x1U
#define RGB_GREEN   0x2U
#define RGB_RED     0x4U
#define RGB_PURPLE  0x5U
#define RGB_YELLOW  0x6U
#define RGB_WHITE   0x7U

static XGpio GpioLed, GpioSw, GpioBtn, GpioRgb, GpioExtBtn, GpioMatrix;
static XIntc IntcInst;

/* Bien chia se voi ngat 4 nut tren board (Active-HIGH) */
static volatile u32 irq_btn_flag    = 0U;
static volatile u32 irq_btn_latched = 0U;
static volatile u32 btn_last_state  = 0U;

/* Bien chia se voi ngat 8 nut ngoai Pmod JA (Active-LOW -> da dao bit sang 1=nhan) */
static volatile u32 irq_ext_flag    = 0U;
static volatile u32 irq_ext_latched = 0U;
static volatile u32 ext_last_state  = 0U;

/* ============================================================================
 * FONT LED MA TRAN 8x8:
 *   Cot C0..C3 (bit 0..3): So tang '1', '2', '3', '4'
 *   Cot C4     (bit 4)   : Khe trong (0)
 *   Cot C5..C7 (bit 5..7): Mui ten len (^), xuong (v), dung yen (-)
 * ============================================================================ */
static const u8 FONT_FLOOR[4][8] = {
    /* Tang 1 */
    { 0x04, 0x06, 0x04, 0x04, 0x04, 0x04, 0x0E, 0x00 },
    /* Tang 2 */
    { 0x06, 0x09, 0x08, 0x04, 0x02, 0x01, 0x0F, 0x00 },
    /* Tang 3 */
    { 0x07, 0x08, 0x08, 0x06, 0x08, 0x08, 0x07, 0x00 },
    /* Tang 4 */
    { 0x04, 0x06, 0x05, 0x05, 0x0F, 0x04, 0x04, 0x00 }
};

static const u8 FONT_DIR[3][8] = {
    /* 0 = IDLE (-) */
    { 0x00, 0x00, 0x00, 0xE0, 0x00, 0x00, 0x00, 0x00 },
    /* 1 = UP (^) */
    { 0x40, 0xE0, 0x40, 0x40, 0x40, 0x40, 0x40, 0x00 },
    /* 2 = DOWN (v) */
    { 0x40, 0x40, 0x40, 0x40, 0x40, 0xE0, 0x40, 0x00 }
};

/* Cap nhat buffer 8 hang cho LED ma tran (tu dong xoay/anh xa theo chan han Pmod JB/JC) */
static void matrix_build_frame(u8 frame[8], u32 floor_idx, u32 dir_idx) {
    u8 vis[8];
    if (floor_idx > 3U) floor_idx = 0U;
    if (dir_idx   > 2U) dir_idx   = 0U;

    for (u32 r = 0U; r < 8U; r++) {
        vis[r] = FONT_FLOOR[floor_idx][r] | FONT_DIR[dir_idx][r];
    }

    for (u32 jb = 0U; jb < 8U; jb++) {
        u32 c_vis = (jb + 4U) & 7U;
        u8  col_bits = 0U;
        for (u32 r_vis = 0U; r_vis < 8U; r_vis++) {
            if ((vis[r_vis] >> c_vis) & 1U) {
                col_bits |= (u8)(1U << (r_vis ^ 3U));
            }
        }
        frame[jb] = col_bits;
    }
}


static void matrix_drive_row(u32 row, u8 pattern) {

    XGpio_DiscreteWrite(&GpioMatrix, 1, 0x00U);                   /* Tat hang cu */
    XGpio_DiscreteWrite(&GpioMatrix, 2, (~(u32)pattern) & 0xFFU); /* Xuat du lieu cot */
    XGpio_DiscreteWrite(&GpioMatrix, 1, (1U << row) & 0xFFU);     /* Bat hang moi */

}


static void BtnIsr(void *CallbackRef) {
    XGpio *GpioPtr = (XGpio *)CallbackRef;
    u32 cur = XGpio_DiscreteRead(GpioPtr, 1) & 0xFU;

    irq_btn_latched |= (cur & ~btn_last_state);
    irq_btn_flag     = 1U;

    XGpio_InterruptDisable(GpioPtr, XGPIO_IR_CH1_MASK);
    XGpio_InterruptClear(GpioPtr, XGPIO_IR_CH1_MASK);
}

/* Doc 8 nut ngoai Pmod JA va chuan hoa thu tu bit theo cap cam thuc te:
 *   - 2 hang Pmod JA1..4 <-> JA7..10 bi dao cum 4-bit
 *   - 2 nut vang: raw bit 3 (0x08) = Mo/giu cua -> bit 6; raw bit 2 (0x04) = Dong nhanh -> bit 7
 */
static u32 ext_read_pressed(XGpio *GpioPtr) {
    u32 raw = (~XGpio_DiscreteRead(GpioPtr, 1)) & 0xFFU;
    u32 swp = ((raw >> 4) & 0x0FU) | ((raw & 0x0FU) << 4);
    return (swp & 0x3FU) | ((swp & 0x80U) >> 1) | ((swp & 0x40U) << 1);
}

static void ExtBtnIsr(void *CallbackRef) {
    XGpio *GpioPtr = (XGpio *)CallbackRef;
    u32 pressed = ext_read_pressed(GpioPtr);

    irq_ext_latched |= (pressed & ~ext_last_state);
    irq_ext_flag     = 1U;

    XGpio_InterruptDisable(GpioPtr, XGPIO_IR_CH1_MASK);
    XGpio_InterruptClear(GpioPtr, XGPIO_IR_CH1_MASK);
}

static int SetupInterrupt(void) {
    int status = XIntc_Initialize(&IntcInst, INTC_ID);
    if (status != XST_SUCCESS) return XST_FAILURE;

    /* 1. Dang ky ngat cho 4 nut tren board (xlconcat In0 -> ID 0) */
    status = XIntc_Connect(&IntcInst, BTN_INTR_ID, (XInterruptHandler)BtnIsr, &GpioBtn);
    if (status != XST_SUCCESS) return XST_FAILURE;

    /* 2. Dang ky ngat cho 8 nut ngoai Pmod JA (xlconcat In1 -> ID 1) */
    status = XIntc_Connect(&IntcInst, EXT_BTN_INTR_ID, (XInterruptHandler)ExtBtnIsr, &GpioExtBtn);
    if (status != XST_SUCCESS) return XST_FAILURE;

    XIntc_Start(&IntcInst, XIN_REAL_MODE);
    XIntc_Enable(&IntcInst, BTN_INTR_ID);
    XIntc_Enable(&IntcInst, EXT_BTN_INTR_ID);

    XGpio_InterruptClear(&GpioBtn, XGPIO_IR_CH1_MASK);
    XGpio_InterruptEnable(&GpioBtn, XGPIO_IR_CH1_MASK);
    XGpio_InterruptGlobalEnable(&GpioBtn);

    XGpio_InterruptClear(&GpioExtBtn, XGPIO_IR_CH1_MASK);
    XGpio_InterruptEnable(&GpioExtBtn, XGPIO_IR_CH1_MASK);
    XGpio_InterruptGlobalEnable(&GpioExtBtn);

    Xil_ExceptionInit();
    Xil_ExceptionRegisterHandler(XIL_EXCEPTION_ID_INT,
                                 (Xil_ExceptionHandler)XIntc_InterruptHandler,
                                 &IntcInst);
    Xil_ExceptionEnable();
    return XST_SUCCESS;
}


static const char* dir_str(u32 d) {
    return (d == 1U) ? " LEN " : (d == 2U) ? "XUONG" : " --- ";
}
static const char* door_str(u32 s) {
    return (s == 1U) ? "MO... " : (s == 2U) ? "MO    " : (s == 3U) ? "DONG.." : "DONG  ";
}
static const char* fsm_str(u32 f) {
    return (f == 1U) ? "CHAY_L" : (f == 2U) ? "CHAY_X" : (f == 3U) ? "CUA   " : (f == 4U) ? "KHAN  " : "CHO   ";
}

static void print_mask(u32 m) {
    xil_printf("%c%c%c%c", (m&1U)?'1':'.', (m&2U)?'2':'.', (m&4U)?'3':'.', (m&8U)?'4':'.');
}

static void print_banner(u32 ip_id, int irq_ok) {
    xil_printf("\r\n=========== ELEVATOR IP 0x%04X (IRQ:%s) ===========\r\n",
               ip_id, (irq_ok == XST_SUCCESS) ? "OK" : "ERR");
    xil_printf("Tang | Huong | Cua    | TT     | CAB  | UP   | DN\r\n");
    xil_printf("-----+-------+--------+--------+------+------+------\r\n");
}

static void print_state(u32 st, u32 q, u32 ctrl) {
    u32 floor = (st & 0x3U) + 1U;
    xil_printf(" T%d  | %s | %s | %s | ",
               floor, dir_str((st>>2)&3U), door_str((st>>4)&3U), fsm_str((st>>6)&7U));
    print_mask(q & 0xFU);
    xil_printf(" | "); print_mask((q >> 4) & 0xFU);
    xil_printf(" | "); print_mask((q >> 8) & 0xFU);
    if (ctrl & 0x10U)    xil_printf(" !KHAN");
    if (ctrl & 0x08U)    xil_printf(" !QUATAI");
    if ((st >> 10) & 1U) xil_printf(" !VATCAN");
    if (ctrl & 0x02U)    xil_printf(" *GIU_MO");
    xil_printf("\r\n");
}


static u32 build_rgb12(u32 st, u32 q, u32 blink_on) {
    u32 door  = (st >> 4)  & 0x3U;
    u32 fsm   = (st >> 6)  & 0x7U;
    u32 blk   = (st >> 10) & 0x1U;
    u32 any_q = (q >> 12)  & 0xFU;

    u32 c0 = RGB_OFF;
    u32 c1 = blk ? RGB_RED :
             (door == 1U) ? RGB_YELLOW :
             (door == 2U) ? RGB_GREEN  :
             (door == 3U) ? RGB_BLUE   : RGB_OFF;
    u32 c2 = (fsm == 4U) ? (blink_on ? RGB_RED : RGB_OFF) : RGB_GREEN;
    u32 c3 = (any_q != 0U) ? RGB_YELLOW : RGB_OFF;

    return c0 | (c1 << 3) | (c2 << 6) | (c3 << 9);
}


/* Khoi tao 6 ngoai vi GPIO, ngat kep va thong so dinh thoi elevator_ip */
static int init_peripherals(void) {
    XGpio_Initialize(&GpioLed, XPAR_AXI_GPIO_LED_DEVICE_ID);
    XGpio_SetDataDirection(&GpioLed, 1, 0x0U);

    XGpio_Initialize(&GpioSw, XPAR_AXI_GPIO_SW_DEVICE_ID);
    XGpio_SetDataDirection(&GpioSw, 1, 0xFU);

    XGpio_Initialize(&GpioBtn, XPAR_AXI_GPIO_BTN_DEVICE_ID);
    XGpio_SetDataDirection(&GpioBtn, 1, 0xFU);

    XGpio_Initialize(&GpioRgb, XPAR_AXI_GPIO_RGB_DEVICE_ID);
    XGpio_SetDataDirection(&GpioRgb, 1, 0x0U);

    XGpio_Initialize(&GpioExtBtn, XPAR_AXI_GPIO_EXT_BTN_DEVICE_ID);
    XGpio_SetDataDirection(&GpioExtBtn, 1, 0xFFU);

    XGpio_Initialize(&GpioMatrix, XPAR_AXI_GPIO_MATRIX_DEVICE_ID);
    XGpio_SetDataDirection(&GpioMatrix, 1, 0x00U);  /* Ch1 = mat_row (Pmod JB) */
    XGpio_SetDataDirection(&GpioMatrix, 2, 0x00U);  /* Ch2 = mat_col (Pmod JC) */

    btn_last_state = XGpio_DiscreteRead(&GpioBtn, 1) & 0xFU;
    ext_last_state = ext_read_pressed(&GpioExtBtn);

    int irq_ok = SetupInterrupt();

    ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_TIMER_MOVE, ELEV_MOVE_TICKS);
    ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_TIMER_DOOR, (DOOR_HOLD_TICKS << 16) | DOOR_MOVE_TICKS);
    return irq_ok;
}

/* Xu ly ngat 4 nut BTN0..3 tren board (Cabin Tang 1..4) co chong doi */
static void process_board_buttons(void) {
    static u32 btn_deb_cnt = 0U;

    if (!irq_btn_flag) {
        btn_last_state = XGpio_DiscreteRead(&GpioBtn, 1) & 0xFU;
        return;
    }
    if (btn_deb_cnt < BTN_DEBOUNCE_LOOPS) {
        btn_deb_cnt++;
        return;
    }

    u32 cur_btn  = XGpio_DiscreteRead(&GpioBtn, 1) & 0xFU;
    u32 btn_rise = irq_btn_latched | (cur_btn & ~btn_last_state);

    btn_last_state  = cur_btn;
    irq_btn_latched = 0U;
    irq_btn_flag    = 0U;
    btn_deb_cnt     = 0U;

    if (btn_rise != 0U) {
        ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, btn_rise & 0xFU);
    }

    XGpio_InterruptClear(&GpioBtn, XGPIO_IR_CH1_MASK);
    XGpio_InterruptEnable(&GpioBtn, XGPIO_IR_CH1_MASK);
}

/* Xu ly nut vang Mo/giu cua (level-hold co chong doi) */
static u32 process_door_open_hold(u32 ext_now, u32 st) {
    static u32 prev_dopen_hold = 0U;
    static u32 dopen_cnt       = 0U;

    u32 raw_dopen = (ext_now >> 6) & 1U;
    if (raw_dopen != prev_dopen_hold) {
        if (++dopen_cnt >= DOPEN_DEBOUNCE_LOOPS) {
            dopen_cnt = 0U;
            prev_dopen_hold = raw_dopen;
            if (prev_dopen_hold) {
                xil_printf(" >> [MO CUA] Giu mo\r\n");
                if (((st >> 6) & 0x7U) == 0U) {
                    ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, (1U << (st & 0x3U)));
                }
            } else {
                xil_printf(" >> [MO CUA] Nha (%ds dong)\r\n", (int)(DOOR_HOLD_TICKS / 10U));
            }
        }
    } else {
        dopen_cnt = 0U;
    }
    return prev_dopen_hold;
}

/* Xu ly ngat 6 nut goi sanh + nut vang Dong nhanh tren Pmod JA */
static void process_ext_buttons(u32 ext_now, u32 st, u32 prev_ctrl) {
    static u32 ext_deb_cnt = 0U;

    if (!irq_ext_flag) {
        ext_last_state = ext_now;
        return;
    }
    if (ext_deb_cnt < BTN_DEBOUNCE_LOOPS) {
        ext_deb_cnt++;
        return;
    }

    u32 ext_rise = irq_ext_latched | (ext_now & ~ext_last_state);

    ext_last_state  = ext_now;
    irq_ext_latched = 0U;
    irq_ext_flag    = 0U;
    ext_deb_cnt     = 0U;

    u32 cmd = ((ext_rise & 0x07U) << 4)
            | (((ext_rise >> 3) & 0x07U) << 9)
            | (((ext_rise >> 7) & 0x01U) << 12);

    if (ext_rise & 0x80U) {
        if (((st >> 10) & 1U) || (prev_ctrl & 0x0EU)) {
            xil_printf(" >> [DONG CUA] Bi khoa!\r\n");
        } else {
            xil_printf(" >> [DONG CUA] Dong nhanh\r\n");
        }
    }

    if (cmd != 0U) {
        ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, cmd);
    }

    XGpio_InterruptClear(&GpioExtBtn, XGPIO_IR_CH1_MASK);
    XGpio_InterruptEnable(&GpioExtBtn, XGPIO_IR_CH1_MASK);
}

/* Doc phim dieu khien tu PC qua UART (song song voi nut bam vat ly) */
static void process_uart_input(u32 *uart_ctrl, u32 *prev_st) {
    if (XUartLite_IsReceiveEmpty(UART_BASE)) return;

    char ch = (char)XUartLite_RecvByte(UART_BASE);
    switch (ch) {
        case '1': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x0001U); break;
        case '2': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x0002U); break;
        case '3': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x0004U); break;
        case '4': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x0008U); break;
        case 'q': case 'Q': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x0010U); break;
        case 'w': case 'W': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x0020U); break;
        case 'e': case 'E': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x0040U); break;
        case 'a': case 'A': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x0200U); break;
        case 's': case 'S': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x0400U); break;
        case 'd': case 'D': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x0800U); break;
        case 'c': case 'C': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x1000U); break;
        case 'r': case 'R': ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x2000U); break;
        case 't': case 'T':
            xil_printf(">> Gui kich ban SCAN: Cab F1 + Sanh T2^ + Sanh T4v\r\n");
            ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CMD, 0x0821U);
            break;
        case 'o': case 'O': *uart_ctrl ^= 0x02U; break;
        case 'x': case 'X': *uart_ctrl ^= 0x04U; break;
        case 'v': case 'V': *uart_ctrl ^= 0x08U; break;
        case 'z': case 'Z': *uart_ctrl ^= 0x10U; break;
        case 'p': case 'P': *prev_st = 0xFFFFFFFFU; break;
        default: break;
    }
}

/* Gop tin hieu dieu khien phan cung (SW + Giu mo cua) voi UART -> ghi REG_CTRL */
static u32 update_ctrl_reg(u32 sw, u32 ext_dopen_hold, u32 uart_ctrl, u32 *prev_ctrl) {
    u32 hw_ctrl = (ext_dopen_hold << 1)
                | (((sw >> 2) & 1U) << 2)
                | ((sw & 1U) << 3)
                | (((sw >> 3) & 1U) << 4);
    u32 eff_ctrl = uart_ctrl | hw_ctrl;

    if (eff_ctrl != *prev_ctrl) {
        ELEVATOR_IP_mWriteReg(ELEV_BASE, REG_CTRL, eff_ctrl);
        *prev_ctrl = eff_ctrl;
        return 1U;
    }
    return 0U;
}

/* Cap nhat LED don, LED RGB, buffer LED ma tran va in bang trang thai UART */
static void update_outputs(u32 st, u32 q, u32 eff_ctrl, u32 ctrl_changed,
                           u32 loop_cnt, u32 *prev_st, u32 *prev_q, u8 mat_frame[8]) {
    static u32 prev_rgb_out = 0xFFFFFFFFU;

    u32 blink_on     = (loop_cnt & 0x20000U) ? 1U : 0U;
    u32 floor_onehot = (st >> 12) & 0xFU;
    u32 moving       = (st >> 9)  & 0x1U;
    XGpio_DiscreteWrite(&GpioLed, 1, (moving && blink_on) ? 0x0U : floor_onehot);

    u32 rgb12   = build_rgb12(st, q, blink_on);
    u32 rgb_out = ((loop_cnt & 0xFU) < 2U) ? rgb12 : 0x0U;
    if (rgb_out != prev_rgb_out) {
        XGpio_DiscreteWrite(&GpioRgb, 1, rgb_out);
        prev_rgb_out = rgb_out;
    }

    if (st != *prev_st || q != *prev_q || ctrl_changed) {
        matrix_build_frame(mat_frame, st & 0x3U, (st >> 2) & 0x3U);
        print_state(st, q, eff_ctrl);
        *prev_st = st;
        *prev_q  = q;
    }
}

/* Quet da hop hang tiep theo cua LED ma tran 8x8 (khong chan) */
static void matrix_scan_step(const u8 mat_frame[8]) {
    static u32 mat_hold_cnt = 0U;
    static u32 mat_row      = 0U;

    if (++mat_hold_cnt >= MATRIX_HOLD_LOOPS) {
        mat_hold_cnt = 0U;
        mat_row = (mat_row + 1U) & 0x7U;
        matrix_drive_row(mat_row, mat_frame[mat_row]);
    }
}

int main(void) {
    int irq_ok = init_peripherals();

    u32 st = ELEVATOR_IP_mReadReg(ELEV_BASE, REG_STATUS);
    print_banner((st >> 16) & 0xFFFFU, irq_ok);

    u32 uart_ctrl = 0U, prev_ctrl = 0xFFFFFFFFU;
    u32 prev_st   = 0xFFFFFFFFU, prev_q = 0xFFFFFFFFU;
    u32 loop_cnt  = 0U;

    u8 mat_frame[8];
    matrix_build_frame(mat_frame, st & 0x3U, (st >> 2) & 0x3U);
    matrix_drive_row(0U, mat_frame[0]);

    while (1) {
        u32 sw             = XGpio_DiscreteRead(&GpioSw, 1) & 0xFU;
        u32 ext_now        = ext_read_pressed(&GpioExtBtn);
        u32 ext_dopen_hold = process_door_open_hold(ext_now, st);

        process_board_buttons();
        process_ext_buttons(ext_now, st, prev_ctrl);
        process_uart_input(&uart_ctrl, &prev_st);

        u32 ctrl_changed = update_ctrl_reg(sw, ext_dopen_hold, uart_ctrl, &prev_ctrl);

        st = ELEVATOR_IP_mReadReg(ELEV_BASE, REG_STATUS);
        u32 q = ELEVATOR_IP_mReadReg(ELEV_BASE, REG_QUEUE);

        update_outputs(st, q, prev_ctrl, ctrl_changed, ++loop_cnt, &prev_st, &prev_q, mat_frame);
        matrix_scan_step(mat_frame);
    }
    return 0;
}
