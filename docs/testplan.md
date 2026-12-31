# Verification Testplan — `spi_apb_top` (UVM 1.2)

## 1. DUT Summary
- **Top module**: `spi_apb_top` (`rtl/SPI_apb_top.v`)
  - Submodules: `spi_apb_bridge` (`rtl/SPI_apb_bridge.v`), `spi_master` (`rtl/SPI_Master.v`)
- **APB Slave Interface** (zero-wait-state, `PREADY = 1'b1`):
  - `PCLK`, `PRESETn` (active-low), `PADDR[31:0]`, `PSEL`, `PENABLE`, `PWRITE`, `PWDATA[31:0]`, `PRDATA[31:0]`, `PREADY`
- **Register Map**:
  | Offset | Name | Access | Reset | Description |
  |---|---|---|---|---|
  | `0x00` | `CTRL_REG` | R/W | `0x0` | Bit `[0]`: `start` (self-clears after 1 `PCLK`) |
  | `0x04` | `STATUS_REG` | RO | `0x1` | Bit `[0]`: `ready` (`1` = idle, `0` = busy) |
  | `0x08` | `TX_REG` | R/W | `0x00` | `[7:0]`: MOSI transmit data |
  | `0x0C` | `RX_REG` | RO | `0x00` | `[7:0]`: MISO received data |
  | `0x10` | `CFG_REG` | R/W | `0x04` | `[7:0]`: `clk_div` |
- **SPI Interface** (Mode 0, CPOL=0, CPHA=0, 8-bit MSB-first, full-duplex):
  - `sck`, `cs_n`, `mosi`, `miso`

## 2. Test Cases

### Group 1 — APB Interface & Registers
| ID | Scenario | Stimulus | Expected Result | Check / Coverage |
|---|---|---|---|---|
| **TC01** | Reset Values | Assert `PRESETn=0`, then release to `1`; read all 5 registers | `CTRL=0`, `STATUS=1`, `TX=0`, `RX=0`, `CFG=4`; `sck=0`, `cs_n=1` | Reset check |
| **TC02** | R/W Registers (`TX_REG`, `CFG_REG`) | Write patterns (`0x00`, `0xFF`, `0xA5`, `0x5A`, random) and read back | Read data matches written `[7:0]` | Register R/W + data bins |
| **TC03** | RO Registers (`STATUS_REG`, `RX_REG`) | Attempt APB write to `0x04` and `0x0C`, then read back | Values remain unchanged | RO protection check |
| **TC04** | `CTRL_REG.start` Self-Clear | Write `CTRL_REG = 1`, read back after 1 `PCLK` cycle | `start` pulses high for 1 `PCLK` and returns to `0` | SVA / readback check |
| **TC05** | Invalid APB Address | Read/write outside `0x00..0x10` (e.g. `0x14`, `0x1C`) | Read returns `32'd0`; valid registers unaffected | Default branch coverage |

### Group 2 — SPI Mode 0 Full-Duplex
| ID | Scenario | Stimulus | Expected Result | Check / Coverage |
|---|---|---|---|---|
| **TC06** | Single Full-Duplex Frame | Write `CFG`, `TX`, set `start=1`, poll `STATUS.ready` until `1`, read `RX` | During transfer: `cs_n=0`, `ready=0`; `mosi` matches `TX` (8-bit MSB-first); `RX` matches `miso`; idle afterwards: `cs_n=1`, `ready=1` | Scoreboard + Mode 0 timing |
| **TC07** | Back-to-Back Transfers | Send multiple consecutive frames, polling `ready=1` between frames | No lost bits; `cs_n` returns high cleanly between frames | Multi-frame stress |
| **TC08** | Valid Dynamic `clk_div` | Test `clk_div` values ≥ `2` (e.g. `2, 4, 6, 8, 16, 254, 255`) | `sck` period scales according to `clk_div` | `clk_div` coverage bins |

### Group 3 — Corner Cases
| ID | Scenario | Stimulus | Expected Result | Check / Coverage |
|---|---|---|---|---|
| **TC09** | `clk_div <= 1` (Known Bug) | Write `CFG_REG = 0` or `1`, then trigger `start=1` | Detects underflow bug (`clk_div/2 - 1 = 255`) in `rtl/SPI_Master.v:36` | Bug reproduction |
| **TC10** | Write `start=1` While Busy | While `STATUS.ready == 0`, write `CTRL_REG = 1` again | Extra `start` is ignored; current frame completes intact | Cross `BUSY x start=1` |
| **TC11** | Mid-Transfer Reset | Assert `PRESETn=0` while `cs_n=0` during active transfer | FSM resets cleanly to idle (`cs_n=1`, `sck=0`, `ready=1`, regs reset) | Reset recovery |

## 3. Verification Sign-Off Criteria
- All tests in Group 1, Group 2, and TC10–TC11 pass cleanly with zero UVM errors/fatals.
- TC09 successfully reproduces the known `clk_div <= 1` RTL bug (before RTL fix).
- APB SVA protocol assertions pass with zero failures.
- Functional coverage covers all 5 registers, read/write operations, `clk_div` bins, data patterns, and `BUSY x start=1`.
