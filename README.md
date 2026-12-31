# AMBA APB-to-SPI Controller — UVM 1.2 Verification

A self-contained **UVM 1.2** verification environment built from scratch in SystemVerilog (no external VIPs) for an AMBA APB-to-SPI Controller IP core (`spi_apb_top`), simulated on **AMD/Xilinx Vivado 2026.1 (`xsim`)**.

> For the full RTL-to-GDSII (OpenLane / Sky130) documentation, see the [`main`](https://github.com/macquangkhai/AMBA-APB-SPI-Controller/tree/main) branch.

---

## 1. DUT Overview

- **Top module:** `spi_apb_top` (`rtl/SPI_apb_top.v`)
  - `spi_apb_bridge` (`rtl/SPI_apb_bridge.v`): 32-bit zero-wait-state (`PREADY = 1'b1`) AMBA APB slave bridge and register file.
  - `spi_master` (`rtl/SPI_Master.v`): SPI Mode 0 (`CPOL=0`, `CPHA=0`, 8-bit MSB-first, full-duplex) engine using single-clock-domain synchronous `sck_rise`/`sck_fall` strobes.

### Register Map
| Offset | Name | Access | Reset | Description |
|---|---|---|---|---|
| `0x00` | `CTRL_REG` | R/W | `0x0` | Bit `[0]`: `start` (self-clears after 1 `PCLK`) |
| `0x04` | `STATUS_REG` | RO | `0x1` | Bit `[0]`: `ready` (`1` = idle, `0` = busy) |
| `0x08` | `TX_REG` | R/W | `0x00` | `[7:0]`: MOSI transmit data |
| `0x0C` | `RX_REG` | RO | `0x00` | `[7:0]`: MISO received data |
| `0x10` | `CFG_REG` | R/W | `0x04` | `[7:0]`: `clk_div` |

---

## 2. UVM 1.2 Testbench Architecture

Full verification plan: [`docs/testplan.md`](docs/testplan.md).

- **APB Master Agent** (`tb/uvm/apb_agent/`): `apb_if`, `apb_seq_item`, `apb_sequencer`, `apb_driver`, `apb_monitor`, `apb_base_seq`, `apb_agent`.
- **SPI Mode 0 Slave Agent** (`tb/uvm/spi_agent/`): `spi_if`, `spi_seq_item`, `spi_sequencer`, `spi_driver`, `spi_monitor`, `spi_agent`.
- **Environment & Checkers** (`tb/uvm/env/`):
  - `spi_virtual_sequencer`: coordinates APB and SPI sequences.
  - `spi_scoreboard`: self-checking verification for APB registers and full-duplex SPI frames (including mid-transfer reset abort handling).
  - `spi_coverage`: functional coverage collector for `cg_apb` (`cp_addr`, `cp_dir`, `cp_clk_div`, `cx_addr_dir`, `cx_busy_start`) and `cg_spi` (`cp_mosi`, `cp_miso`).
  - `apb_sva`: **5 APB protocol assertions**:
    1. `a_penable_implies_psel` — `PENABLE` asserted only when `PSEL` is high.
    2. `a_setup_to_access` — `SETUP` phase followed by `ACCESS` phase on next cycle.
    3. `a_stable_during_access` — `PADDR`, `PWRITE`, and `PWDATA` (on writes) remain stable from `SETUP` to `ACCESS`.
    4. `a_pready_always_high` — zero-wait-state `PREADY == 1'b1`.
    5. `a_no_unknown_ctrl` — no `X/Z` on `{PSEL, PENABLE, PWRITE, PREADY}` out of reset.

---

## 3. Test Suite (`TC01–TC11`)

| Test Class | Scope |
|---|---|
| `spi_reg_test` | TC01–TC05: reset values, R/W registers (`TX_REG`, `CFG_REG`), RO protection (`STATUS_REG`, `RX_REG`), `CTRL_REG.start` self-clear, invalid APB addresses |
| `spi_transfer_test` | TC06–TC08: Mode 0 full-duplex MOSI/MISO frames, back-to-back transfers, dynamic `clk_div` (`2–255`) |
| `spi_corner_test` | TC10–TC11: duplicate `start=1` while busy, mid-transfer active-low reset recovery |
| `spi_clk_div_bug_test` | TC09: reproduces known RTL underflow bug for `clk_div <= 1` (`0` and `1`) |
| `spi_full_regress_test` | Cumulative single-session TC01–TC11 regression for functional coverage collection |

---

## 4. Regression & Coverage Results

Simulated on **AMD/Xilinx Vivado 2026.1 (`xsim`)** via `spi_full_regress_test` (`make cov`):

- **Scoreboard:** `APB checks = 31`, `SPI checks = 32`, `errors = 0`
- **UVM Report Summary:** `UVM_WARNING = 0`, `UVM_ERROR = 0`, `UVM_FATAL = 0`
- **Functional Coverage (`spi_coverage.sv`):**
  - `cg_apb`: **100.0%** (`cp_addr=100.0%`, `cp_dir=100.0%`, `cp_clk_div=100.0%`, `cx_addr_dir=100.0%`, `cx_busy_start=100.0%`)
  - `cg_spi`: **100.0%** (`cp_mosi=100.0%`, `cp_miso=100.0%`)
  - **Overall:** **100.0%**
  > *Note:* Because the Vivado BASIC license disables `xcrg` coverage merging across separate runs, merged functional coverage is collected via the cumulative single-session test `spi_full_regress_test` (`make cov`). Code coverage is not yet measured in this flow.
- **Known RTL Bug Reproduced (TC09):** In `rtl/SPI_Master.v:36`, configuring `clk_div <= 1` (`0` or `1`) causes `clk_div/2 - 1` to underflow to `8'hFF`, stalling `READY=0`. Confirmed for both `clk_div=0` and `clk_div=1` (`[TC09_BUG_CONFIRMED]`).

---

## 5. Verification Structure

```text
AMBA-APB-SPI-Controller/
├── docs/
│   └── testplan.md           # UVM 1.2 verification testplan (TC01–TC11)
├── rtl/
│   ├── SPI_apb_bridge.v      # AMBA APB slave bridge & register file
│   ├── SPI_Master.v          # SPI Mode 0 master engine
│   ├── SPI_apb_top.v         # Top-level DUT wrapper
│   └── SPI_Slave.v           # Reference SPI slave RTL
├── sim/
│   └── Makefile              # Vivado 2026.1 xsim compile/elab/regress/cov flow
├── tb/
│   └── uvm/
│       ├── apb_agent/        # APB Master UVM agent & interface
│       ├── spi_agent/        # SPI Mode 0 Slave UVM agent & interface
│       ├── env/              # Virtual sequencer, scoreboard, coverage, APB SVA
│       ├── tests/            # UVM test classes (TC01–TC11 & full regression)
│       └── tb_top.sv         # UVM top testbench & DUT hookup
└── README.md
```

---

## 6. How to Run (Vivado 2026.1 `xsim`)

```bash
git clone -b uvm-env https://github.com/macquangkhai/AMBA-APB-SPI-Controller.git
cd AMBA-APB-SPI-Controller/sim

# Run a single UVM test (default: spi_transfer_test)
make run TEST=spi_reg_test

# Run all UVM test suites sequentially
make regress

# Run cumulative TC01-TC11 regression with 100.0% functional coverage report
make cov

# Clean generated simulation artifacts
make clean
```
