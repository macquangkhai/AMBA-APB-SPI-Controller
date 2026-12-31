# AMBA APB-to-SPI Controller IP Core (UVM 1.2 & Sky130)

<p align="center">
  <img src="docs/gds_layout.png" alt="Final Chip Layout (GDSII) after Signoff" width="60%" /><br><i>Final Chip Layout (GDSII) after Routing on 5 Metal Layers</i>
</p>

This project is a complete hardware implementation and verification flow—from Verilog RTL design and **from-scratch UVM 1.2 verification (Vivado 2026.1 `xsim`)** to final **Sky130 RTL-to-GDSII signoff (OpenLane)**—for an **AMBA APB-compliant SPI Controller IP Core**. The core features a 32-bit zero-wait-state APB slave interface, dynamic clock-scaling prescaler, and Mode 0 full-duplex SPI master engine.

---

## 1. Architecture (RTL Design)

The core is designed in Verilog HDL and strictly separates the APB bus interface (`rtl/SPI_apb_bridge.v`) from the SPI protocol engine (`rtl/SPI_Master.v`), integrated under `rtl/SPI_apb_top.v`.

### Block Diagram & FSM
<p align="center">
  <img src="docs/block_diagram.png" alt="Hardware Architecture Block Diagram" width="65%" /><br><i>Hardware Architecture Block Diagram</i><br><br>
  <img src="docs/fsm.png" alt="FSM State Transition Diagram" width="65%" /><br><i>FSM State Transition Diagram</i>
</p>

- **AMBA APB Compliance:** 32-bit zero-wait-state (`PREADY = 1'b1`) APB slave handling Setup Phase (`PSEL=1, PENABLE=0`) and Access Phase (`PSEL=1, PENABLE=1`).
- **Memory-Mapped Register File:**

  | Offset | Name | Access | Reset | Description |
  |---|---|---|---|---|
  | `0x00` | `CTRL_REG` | R/W | `0x0` | Bit `[0]`: `start` (self-clears after 1 `PCLK`) |
  | `0x04` | `STATUS_REG` | RO | `0x1` | Bit `[0]`: `ready` (`1` = idle, `0` = busy) |
  | `0x08` | `TX_REG` | R/W | `0x00` | `[7:0]`: MOSI transmit data |
  | `0x0C` | `RX_REG` | RO | `0x00` | `[7:0]`: MISO received data |
  | `0x10` | `CFG_REG` | R/W | `0x04` | `[7:0]`: `clk_div` |

- **CDC (Clock Domain Crossing) Handling:** Uses a **single-clock-domain synchronous strobe** approach instead of a physical divided clock. Dynamic clock scaling is achieved via synchronous `sck_rise` and `sck_fall` strobes on the `PCLK` domain.

---

## 2. Verification (UVM 1.2 on Vivado 2026.1 `xsim`)

A self-contained **UVM 1.2** testbench was built from scratch in SystemVerilog (no external VIPs) under `tb/uvm/`. See the full verification plan in [`docs/testplan.md`](docs/testplan.md).

### Testbench Architecture
- **APB Master Agent** (`tb/uvm/apb_agent/`): `apb_if`, `apb_seq_item`, `apb_sequencer`, `apb_driver`, `apb_monitor`, `apb_base_seq`, `apb_agent`.
- **SPI Mode 0 Slave Agent** (`tb/uvm/spi_agent/`): `spi_if`, `spi_seq_item`, `spi_sequencer`, `spi_driver`, `spi_monitor`, `spi_agent`.
- **Environment & Checkers** (`tb/uvm/env/`):
  - `spi_virtual_sequencer` coordinating APB and SPI sequences.
  - `spi_scoreboard` performing self-checking verification on APB registers and full-duplex SPI frames (including mid-transfer reset abort handling).
  - `spi_coverage` collecting functional coverage across `cg_apb` (`cp_addr`, `cp_dir`, `cp_clk_div`, `cx_addr_dir`, `cx_busy_start`) and `cg_spi` (`cp_mosi`, `cp_miso`).
  - `apb_sva` with **5 protocol assertions**:
    1. `a_penable_implies_psel` — `PENABLE` asserted only when `PSEL` is high.
    2. `a_setup_to_access` — `SETUP` phase followed by `ACCESS` phase on next cycle.
    3. `a_stable_during_access` — `PADDR`, `PWRITE`, and `PWDATA` (on writes) remain stable from `SETUP` to `ACCESS`.
    4. `a_pready_always_high` — zero-wait-state `PREADY == 1'b1`.
    5. `a_no_unknown_ctrl` — no `X/Z` on `{PSEL, PENABLE, PWRITE, PREADY}` out of reset.

### Test Suite (`TC01–TC11`)
| Test Class | Coverage Scope |
|---|---|
| `spi_reg_test` | TC01–TC05: reset values, R/W registers (`TX_REG`, `CFG_REG`), RO protection (`STATUS_REG`, `RX_REG`), `CTRL_REG.start` self-clear, invalid APB addresses |
| `spi_transfer_test` | TC06–TC08: Mode 0 full-duplex MOSI/MISO frames, back-to-back transfers, dynamic `clk_div` (`2–255`) |
| `spi_corner_test` | TC10–TC11: duplicate `start=1` while busy, mid-transfer active-low reset recovery |
| `spi_clk_div_bug_test` | TC09: reproduces known RTL underflow bug for `clk_div <= 1` (`0` and `1`) |
| `spi_full_regress_test` | Cumulative single-session TC01–TC11 regression for functional coverage collection |

### Latest Regression & Coverage Results (`spi_full_regress_test`)
Run on **AMD/Xilinx Vivado 2026.1 (`xsim`)**:
- **Scoreboard:** `APB checks = 31`, `SPI checks = 32`, `errors = 0`
- **UVM Report Summary:** `UVM_WARNING = 0`, `UVM_ERROR = 0`, `UVM_FATAL = 0`
- **Functional Coverage (`spi_coverage.sv`):**
  - `cg_apb`: **100.0%** (`cp_addr=100.0%`, `cp_dir=100.0%`, `cp_clk_div=100.0%`, `cx_addr_dir=100.0%`, `cx_busy_start=100.0%`)
  - `cg_spi`: **100.0%** (`cp_mosi=100.0%`, `cp_miso=100.0%`)
  - **Overall:** **100.0%**
  > *Note:* Because the Vivado BASIC license disables `xcrg` coverage merging across separate runs, merged functional coverage is collected via the cumulative single-session test `spi_full_regress_test` (`make cov`). Code coverage is not yet measured in this flow.
- **Known RTL Bug Reproduced (TC09):** In `rtl/SPI_Master.v:36`, configuring `clk_div <= 1` (`0` or `1`) causes `clk_div/2 - 1` to underflow to `8'hFF`, stalling `READY=0`. Confirmed for both `clk_div=0` and `clk_div=1` (`[TC09_BUG_CONFIRMED]`).

### Reference Waveform (Basic APB-SPI Flow)
<p align="center">
  <img src="docs/apb_spi_transaction_waveform.png" alt="APB SPI Transaction Waveform" width="80%" /><br><i>Simulation Waveform: APB Transactions and SPI Full-Duplex Transfer</i>
</p>

---

## 3. Physical Design Flow (OpenLane / Sky130)

The IP core was taken through the **OpenLane RTL-to-GDSII** flow targeting the open-source **Skywater 130nm (`sky130A`)** PDK.

### Step 1: Synthesis & Floorplan
The RTL was synthesized into standard cells. A die area of `0.011 mm²` was defined, and a Power Distribution Network (PDN) was generated.
<p align="center">
  <img src="docs/floorplan.png" alt="Floorplan and PDN" width="65%" /><br><i>Floorplan: Die Area and PDN Generation</i>
</p>

### Step 2: Placement & Clock Tree Synthesis (CTS)
Global and detailed placement of standard cells was executed, followed by Clock Tree Synthesis using an H-Tree topology to minimize clock skew.
<p align="center">
  <img src="docs/placement.png" alt="Standard Cell Placement" width="65%" /><br><i>Global and Detailed Placement</i><br><br>
  <img src="docs/cts_htree.png" alt="Clock Tree Synthesis - H-Tree Topology" width="65%" /><br><i>Clock Tree Synthesis (CTS) - H-Tree Topology (Skew optimized to 0.02 ns)</i>
</p>

### Step 3: Power Estimation & Signoff Verification
Global and detailed routing was completed on 5 metal layers with 0 overflow (16.41% congestion). Static Timing Analysis (STA) achieved **WNS = 0.0 ns and TNS = 0.0 ns** at 50 MHz, with zero DRC, LVS, and Antenna violations.
<p align="center">
  <img src="docs/power_report.png" alt="Power Report" width="65%" /><br><i>Power Report: Total Power Dissipation is 201 µW at Typical Corner</i><br><br>
  <img src="docs/signoff.png" alt="Signoff: Clean DRC and LVS" width="65%" /><br><i>Physical Signoff: Zero DRC and LVS Violations (Netgen & Magic)</i>
</p>

**Final Implementation Statistics:**
- **Die Area:** 0.011 mm²
- **Total Physical Cells:** 1,062 (366 standard logic cells + 696 Tap/Decap/Fill cells)
- **Total Power:** 201 µW
- **Target Frequency:** 50 MHz

---

## Directory Structure

```text
AMBA-APB-SPI-Controller/
├── docs/
│   ├── testplan.md           # UVM 1.2 verification testplan (TC01–TC11)
│   └── *.png / *.jpg         # Architecture, waveform, and PD flow images
├── pd_reports/
│   ├── metrics.csv           # OpenLane/Sky130 metrics
│   └── spi_apb_top.gds       # Final routed GDSII layout
├── rtl/
│   ├── SPI_apb_bridge.v      # AMBA APB slave bridge & register file
│   ├── SPI_Master.v          # SPI Mode 0 master engine
│   ├── SPI_apb_top.v         # Top-level wrapper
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

## How to Run (Vivado 2026.1 `xsim`)

```bash
git clone https://github.com/hairui-chin/AMBA-APB-SPI-Controller.git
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

> **Note:** Also maintained under personal GitHub profile [`macquangkhai`](https://github.com/macquangkhai).
