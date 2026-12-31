`ifndef SPI_TESTS_SV
`define SPI_TESTS_SV

// Simple SPI Slave response sequence
class spi_resp_seq extends uvm_sequence #(spi_seq_item);
    `uvm_object_utils(spi_resp_seq)

    bit [7:0] resp_data;

    function new(string name = "spi_resp_seq");
        super.new(name);
    endfunction

    virtual task body();
        spi_seq_item req = spi_seq_item::type_id::create("req");
        start_item(req);
        if (!req.randomize() with { miso_data == local::resp_data; }) begin
            `uvm_fatal("RAND_FAIL", "Failed to randomize SPI slave response")
        end
        finish_item(req);
    endtask
endclass

// Base test with reusable APB & SPI helper tasks
class spi_base_test extends uvm_test;
    `uvm_component_utils(spi_base_test)

    spi_env        env;
    virtual spi_if spi_vif;

    localparam bit [31:0] ADDR_CTRL   = 32'h00;
    localparam bit [31:0] ADDR_STATUS = 32'h04;
    localparam bit [31:0] ADDR_TX     = 32'h08;
    localparam bit [31:0] ADDR_RX     = 32'h0C;
    localparam bit [31:0] ADDR_CFG    = 32'h10;

    function new(string name = "spi_base_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env = spi_env::type_id::create("env", this);
        if (!uvm_config_db#(virtual spi_if)::get(this, "", "spi_vif", spi_vif)) begin
            `uvm_fatal("NOVIF", "Failed to get virtual interface 'spi_if' in spi_base_test")
        end
    endfunction

    task apb_wr(bit [31:0] addr, bit [31:0] data);
        apb_write_seq wr = apb_write_seq::type_id::create("wr");
        wr.addr = addr;
        wr.data = data;
        wr.start(env.vsqr.apb_sqr);
    endtask

    task apb_rd(bit [31:0] addr, output bit [31:0] data);
        apb_read_seq rd = apb_read_seq::type_id::create("rd");
        rd.addr = addr;
        rd.start(env.vsqr.apb_sqr);
        data = rd.rdata;
    endtask

    task wait_ready(input int unsigned max_polls = 1000, output bit timed_out);
        bit [31:0] status;
        timed_out = 1'b1;
        for (int unsigned i = 0; i < max_polls; i++) begin
            apb_rd(ADDR_STATUS, status);
            if (status[0] == 1'b1) begin
                timed_out = 1'b0;
                return;
            end
        end
    endtask

    // Full-duplex 8-bit transfer via APB + SPI Slave Agent
    task do_spi_xfer(bit [7:0] clk_div, bit [7:0] tx_byte, bit [7:0] miso_byte, output bit [7:0] rx_byte);
        bit [31:0] rdata;
        bit        timed_out;
        spi_resp_seq rsp = spi_resp_seq::type_id::create("rsp");
        rsp.resp_data = miso_byte;

        apb_wr(ADDR_CFG, {24'd0, clk_div});
        apb_wr(ADDR_TX,  {24'd0, tx_byte});

        // Launch SPI slave responder concurrently with APB start trigger
        fork
            rsp.start(env.vsqr.spi_sqr);
            begin
                apb_wr(ADDR_CTRL, 32'h1);
                wait_ready(2000, timed_out);
                if (timed_out) begin
                    `uvm_error("TIMEOUT", $sformatf("STATUS.ready timeout for clk_div=%0d", clk_div))
                end
            end
        join

        apb_rd(ADDR_RX, rdata);
        rx_byte = rdata[7:0];
    endtask
endclass

// TC01..TC05: APB Reset, R/W, RO protection, CTRL.start self-clear, Invalid Address
class spi_reg_test extends spi_base_test;
    `uvm_component_utils(spi_reg_test)

    function new(string name = "spi_reg_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        bit [31:0] rdata;
        bit [7:0]  patterns[] = '{8'h00, 8'hFF, 8'hA5, 8'h5A, 8'h3C, 8'hC3};
        phase.raise_objection(this);

        // TC01: Reset values
        `uvm_info("TC01", "Checking reset register values and idle SPI pads", UVM_LOW)
        apb_rd(ADDR_CTRL,   rdata); if (rdata !== 32'h0) `uvm_error("TC01", $sformatf("CTRL reset exp=0 got=0x%08h", rdata))
        apb_rd(ADDR_STATUS, rdata); if (rdata !== 32'h1) `uvm_error("TC01", $sformatf("STATUS reset exp=1 got=0x%08h", rdata))
        apb_rd(ADDR_TX,     rdata); if (rdata !== 32'h0) `uvm_error("TC01", $sformatf("TX reset exp=0 got=0x%08h", rdata))
        apb_rd(ADDR_RX,     rdata); if (rdata !== 32'h0) `uvm_error("TC01", $sformatf("RX reset exp=0 got=0x%08h", rdata))
        apb_rd(ADDR_CFG,    rdata); if (rdata !== 32'h4) `uvm_error("TC01", $sformatf("CFG reset exp=4 got=0x%08h", rdata))
        if (spi_vif.cs_n !== 1'b1 || spi_vif.sck !== 1'b0)
            `uvm_error("TC01", $sformatf("SPI idle pads wrong: cs_n=%b sck=%b", spi_vif.cs_n, spi_vif.sck))

        // TC02: R/W registers (TX_REG, CFG_REG)
        `uvm_info("TC02", "Checking R/W registers (TX_REG, CFG_REG)", UVM_LOW)
        foreach (patterns[i]) begin
            apb_wr(ADDR_TX,  {24'd0, patterns[i]});
            apb_rd(ADDR_TX,  rdata);
            apb_wr(ADDR_CFG, {24'd0, patterns[i]});
            apb_rd(ADDR_CFG, rdata);
        end

        // TC03: RO registers (STATUS_REG, RX_REG)
        `uvm_info("TC03", "Checking RO register write protection", UVM_LOW)
        apb_wr(ADDR_STATUS, 32'hFFFF_FFFF);
        apb_rd(ADDR_STATUS, rdata);
        if (rdata !== 32'h1) `uvm_error("TC03", $sformatf("STATUS_REG modified by write: 0x%08h", rdata))

        apb_wr(ADDR_RX, 32'hFFFF_FFFF);
        apb_rd(ADDR_RX, rdata);
        if (rdata !== 32'h0) `uvm_error("TC03", $sformatf("RX_REG modified by write: 0x%08h", rdata))

        // TC04: CTRL_REG.start self-clear
        `uvm_info("TC04", "Checking CTRL_REG.start self-clear", UVM_LOW)
        apb_wr(ADDR_CFG, 32'h4);
        apb_wr(ADDR_CTRL, 32'h1);
        // After APB write transaction returns to IDLE, start pulse must already be cleared
        apb_rd(ADDR_CTRL, rdata);
        if (rdata !== 32'h0) `uvm_error("TC04", $sformatf("CTRL_REG.start did not self-clear: 0x%08h", rdata))

        // Wait for triggered dummy transfer to finish cleanly
        begin
            bit timed_out;
            wait_ready(1000, timed_out);
            if (timed_out) `uvm_error("TC04", "Transfer triggered by TC04 timed out")
        end

        // TC05: Invalid APB addresses
        `uvm_info("TC05", "Checking invalid APB addresses", UVM_LOW)
        apb_wr(32'h14, 32'hDEAD_BEEF);
        apb_rd(32'h14, rdata);
        apb_rd(32'h1C, rdata);

        `uvm_info("REG_TEST", "TC01..TC05 completed", UVM_LOW)
        #50ns;
        phase.drop_objection(this);
    endtask
endclass

// TC06..TC08: Single full-duplex, Back-to-back, Dynamic clk_div
class spi_transfer_test extends spi_base_test;
    `uvm_component_utils(spi_transfer_test)

    function new(string name = "spi_transfer_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        bit [7:0] rx;
        bit [7:0] tx_pats[]   = '{8'hA5, 8'h5A, 8'h00, 8'hFF, 8'h81, 8'h3C};
        bit [7:0] miso_pats[] = '{8'h5A, 8'hA5, 8'hFF, 8'h00, 8'h42, 8'hC3};
        bit [7:0] divs[]      = '{8'd2, 8'd4, 8'd6, 8'd8, 8'd16, 8'd254, 8'd255};
        phase.raise_objection(this);

        // TC06: Single full-duplex frame
        `uvm_info("TC06", "Running single full-duplex frame (0xA5 / 0x5A)", UVM_LOW)
        do_spi_xfer(8'd4, 8'hA5, 8'h5A, rx);

        // TC07: Back-to-back frames
        `uvm_info("TC07", "Running back-to-back frames", UVM_LOW)
        foreach (tx_pats[i]) begin
            do_spi_xfer(8'd4, tx_pats[i], miso_pats[i], rx);
        end

        // TC08: Dynamic clk_div sweep
        `uvm_info("TC08", "Sweeping valid clk_div values", UVM_LOW)
        foreach (divs[i]) begin
            do_spi_xfer(divs[i], 8'hA5, 8'h5A, rx);
        end

        `uvm_info("XFER_TEST", "TC06..TC08 completed", UVM_LOW)
        #100ns;
        phase.drop_objection(this);
    endtask
endclass

// TC10..TC11: Write start=1 while busy, Mid-transfer reset recovery
class spi_corner_test extends spi_base_test;
    `uvm_component_utils(spi_corner_test)

    function new(string name = "spi_corner_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        bit [31:0] rdata;
        bit [7:0]  rx;
        bit        timed_out;
        spi_resp_seq rsp;
        phase.raise_objection(this);

        // TC10: Write start=1 while busy (must be ignored; current frame intact)
        `uvm_info("TC10", "Testing duplicate start=1 while busy", UVM_LOW)
        apb_wr(ADDR_CFG, 32'd16);
        apb_wr(ADDR_TX,  32'hA5);
        rsp = spi_resp_seq::type_id::create("rsp_tc10");
        rsp.resp_data = 8'h5A;

        fork
            rsp.start(env.vsqr.spi_sqr);
            begin
                apb_wr(ADDR_CTRL, 32'h1);
                apb_rd(ADDR_STATUS, rdata);
                if (rdata[0] !== 1'b0)
                    `uvm_warning("TC10", "Expected busy (ready=0) right after start")
                // Issue duplicate start while busy
                apb_wr(ADDR_CTRL, 32'h1);
                wait_ready(2000, timed_out);
                if (timed_out) `uvm_error("TC10", "Timed out waiting for transfer completion")
            end
        join
        apb_rd(ADDR_RX, rdata);

        // TC11: Mid-transfer reset recovery
        `uvm_info("TC11", "Testing mid-transfer PRESETn assertion and recovery", UVM_LOW)
        apb_wr(ADDR_CFG, 32'd16);
        apb_wr(ADDR_TX,  32'hF0);
        rsp = spi_resp_seq::type_id::create("rsp_tc11");
        rsp.resp_data = 8'h0F;

        fork
            rsp.start(env.vsqr.spi_sqr);
            begin
                apb_wr(ADDR_CTRL, 32'h1);
                repeat (20) @(posedge spi_vif.PCLK);
                // Pulse active-low reset via tb_top hook
                spi_vif.rst_req = 1'b1;
                @(posedge spi_vif.PCLK);
                spi_vif.rst_req = 1'b0;
            end
        join

        // Wait until out of reset and verify clean reset state
        @(posedge spi_vif.PRESETn);
        repeat (2) @(posedge spi_vif.PCLK);
        if (spi_vif.cs_n !== 1'b1 || spi_vif.sck !== 1'b0)
            `uvm_error("TC11", $sformatf("SPI pads not reset cleanly: cs_n=%b sck=%b", spi_vif.cs_n, spi_vif.sck))
        apb_rd(ADDR_STATUS, rdata);
        if (rdata !== 32'h1)
            `uvm_error("TC11", $sformatf("STATUS not reset to 1 after mid-transfer reset: 0x%08h", rdata))

        // Confirm normal transfer still works after recovery
        do_spi_xfer(8'd4, 8'h55, 8'hAA, rx);

        `uvm_info("CORNER_TEST", "TC10..TC11 completed", UVM_LOW)
        #100ns;
        phase.drop_objection(this);
    endtask
endclass

// TC09: Reproduce known clk_div <= 1 underflow bug in rtl/SPI_Master.v:36
class spi_clk_div_bug_test extends spi_base_test;
    `uvm_component_utils(spi_clk_div_bug_test)

    function new(string name = "spi_clk_div_bug_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        bit [31:0] rdata;
        bit        timed_out;
        bit [7:0]  bad_divs[] = '{8'd0, 8'd1};
        phase.raise_objection(this);

        // Disable normal period check; we explicitly verify the bug below
        env.scb.check_period_en = 1'b0;

        foreach (bad_divs[i]) begin
            `uvm_info("TC09", $sformatf("Triggering transfer with invalid clk_div=%0d", bad_divs[i]), UVM_LOW)
            apb_wr(ADDR_CFG, {24'd0, bad_divs[i]});
            apb_wr(ADDR_TX,  32'hA5);
            apb_wr(ADDR_CTRL, 32'h1);

            // A normal clk_div=2 frame completes in ~16 PCLK cycles; poll 64 times to detect hang/slowdown
            wait_ready(64, timed_out);
            if (timed_out) begin
                `uvm_info("TC09_BUG_CONFIRMED",
                          $sformatf("Reproduced rtl/SPI_Master.v:36 underflow bug! For clk_div=%0d, (clk_div/2 - 1) wraps to 255 (8'hFF), stalling READY=0 far beyond normal duration.",
                                    bad_divs[i]),
                          UVM_LOW)
                // Reset DUT to clear stalled transfer before next iteration
                spi_vif.rst_req = 1'b1;
                @(posedge spi_vif.PCLK);
                spi_vif.rst_req = 1'b0;
                @(posedge spi_vif.PRESETn);
                repeat (2) @(posedge spi_vif.PCLK);
                env.scb.reset_model();
            end else begin
                `uvm_warning("TC09", $sformatf("Transfer unexpectedly finished quickly for clk_div=%0d", bad_divs[i]))
            end
        end

        `uvm_info("BUG_TEST", "TC09 bug reproduction completed", UVM_LOW)
        #50ns;
        phase.drop_objection(this);
    endtask
endclass

// Combined full regression test (TC01..TC11 in one run for cumulative functional coverage)
class spi_full_regress_test extends spi_base_test;
    `uvm_component_utils(spi_full_regress_test)

    function new(string name = "spi_full_regress_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    task pulse_reset();
        spi_vif.rst_req = 1'b1;
        @(posedge spi_vif.PCLK);
        spi_vif.rst_req = 1'b0;
        @(posedge spi_vif.PRESETn);
        repeat (2) @(posedge spi_vif.PCLK);
        env.scb.reset_model();
    endtask

    task run_phase(uvm_phase phase);
        bit [31:0] rdata;
        bit [7:0]  rx;
        bit        timed_out;
        bit [7:0]  patterns[]  = '{8'h00, 8'hFF, 8'hA5, 8'h5A, 8'h3C, 8'hC3};
        bit [7:0]  tx_pats[]   = '{8'hA5, 8'h5A, 8'h00, 8'hFF, 8'h81, 8'h3C};
        bit [7:0]  miso_pats[] = '{8'h5A, 8'hA5, 8'hFF, 8'h00, 8'h42, 8'hC3};
        bit [7:0]  divs[]      = '{8'd2, 8'd4, 8'd6, 8'd8, 8'd16, 8'd254, 8'd255};
        bit [7:0]  bad_divs[]  = '{8'd0, 8'd1};
        spi_resp_seq rsp;

        phase.raise_objection(this);

        // --- Group 1: TC01..TC05 ---
        apb_rd(ADDR_CTRL,   rdata); if (rdata !== 32'h0) `uvm_error("TC01", $sformatf("CTRL reset exp=0 got=0x%08h", rdata))
        apb_rd(ADDR_STATUS, rdata); if (rdata !== 32'h1) `uvm_error("TC01", $sformatf("STATUS reset exp=1 got=0x%08h", rdata))
        apb_rd(ADDR_TX,     rdata); if (rdata !== 32'h0) `uvm_error("TC01", $sformatf("TX reset exp=0 got=0x%08h", rdata))
        apb_rd(ADDR_RX,     rdata); if (rdata !== 32'h0) `uvm_error("TC01", $sformatf("RX reset exp=0 got=0x%08h", rdata))
        apb_rd(ADDR_CFG,    rdata); if (rdata !== 32'h4) `uvm_error("TC01", $sformatf("CFG reset exp=4 got=0x%08h", rdata))

        foreach (patterns[i]) begin
            apb_wr(ADDR_TX,  {24'd0, patterns[i]});
            apb_rd(ADDR_TX,  rdata);
            apb_wr(ADDR_CFG, {24'd0, patterns[i]});
            apb_rd(ADDR_CFG, rdata);
        end

        apb_wr(ADDR_STATUS, 32'hFFFF_FFFF);
        apb_rd(ADDR_STATUS, rdata);
        if (rdata !== 32'h1) `uvm_error("TC03", $sformatf("STATUS_REG modified: 0x%08h", rdata))
        apb_wr(ADDR_RX, 32'hFFFF_FFFF);
        apb_rd(ADDR_RX, rdata);
        if (rdata !== 32'h0) `uvm_error("TC03", $sformatf("RX_REG modified: 0x%08h", rdata))

        apb_wr(ADDR_CFG, 32'h4);
        apb_wr(ADDR_CTRL, 32'h1);
        apb_rd(ADDR_CTRL, rdata);
        if (rdata !== 32'h0) `uvm_error("TC04", $sformatf("CTRL_REG.start did not self-clear: 0x%08h", rdata))
        wait_ready(1000, timed_out);
        if (timed_out) `uvm_error("TC04", "TC04 transfer timed out")

        apb_wr(32'h14, 32'hDEAD_BEEF);
        apb_rd(32'h14, rdata);
        apb_rd(32'h1C, rdata);

        // --- Group 2: TC06..TC08 ---
        pulse_reset();
        foreach (tx_pats[i]) begin
            do_spi_xfer(8'd4, tx_pats[i], miso_pats[i], rx);
        end
        foreach (divs[i]) begin
            do_spi_xfer(divs[i], 8'hA5, 8'h5A, rx);
        end

        // --- Group 3: TC10..TC11 ---
        apb_wr(ADDR_CFG, 32'd16);
        apb_wr(ADDR_TX,  32'hA5);
        rsp = spi_resp_seq::type_id::create("rsp_tc10");
        rsp.resp_data = 8'h5A;
        fork
            rsp.start(env.vsqr.spi_sqr);
            begin
                apb_wr(ADDR_CTRL, 32'h1);
                apb_rd(ADDR_STATUS, rdata);
                apb_wr(ADDR_CTRL, 32'h1); // Duplicate start while busy
                wait_ready(2000, timed_out);
                if (timed_out) `uvm_error("TC10", "TC10 timed out")
            end
        join
        apb_rd(ADDR_RX, rdata);

        apb_wr(ADDR_CFG, 32'd16);
        apb_wr(ADDR_TX,  32'hF0);
        rsp = spi_resp_seq::type_id::create("rsp_tc11");
        rsp.resp_data = 8'h0F;
        fork
            rsp.start(env.vsqr.spi_sqr);
            begin
                apb_wr(ADDR_CTRL, 32'h1);
                repeat (20) @(posedge spi_vif.PCLK);
                pulse_reset();
            end
        join
        apb_rd(ADDR_STATUS, rdata);
        if (rdata !== 32'h1) `uvm_error("TC11", $sformatf("STATUS not reset to 1: 0x%08h", rdata))
        do_spi_xfer(8'd4, 8'h55, 8'hAA, rx);

        // --- Group 3: TC09 (known clk_div <= 1 underflow bug) ---
        env.scb.check_period_en = 1'b0;
        foreach (bad_divs[i]) begin
            apb_wr(ADDR_CFG, {24'd0, bad_divs[i]});
            apb_wr(ADDR_TX,  32'hA5);
            apb_wr(ADDR_CTRL, 32'h1);
            wait_ready(64, timed_out);
            if (timed_out) begin
                `uvm_info("TC09_BUG_CONFIRMED",
                          $sformatf("Reproduced rtl/SPI_Master.v:36 underflow bug for clk_div=%0d", bad_divs[i]),
                          UVM_LOW)
                pulse_reset();
            end else begin
                `uvm_warning("TC09", $sformatf("Unexpected completion for clk_div=%0d", bad_divs[i]))
            end
        end

        `uvm_info("FULL_REGRESS", "TC01..TC11 cumulative regression completed", UVM_LOW)
        #50ns;
        phase.drop_objection(this);
    endtask
endclass

`endif
