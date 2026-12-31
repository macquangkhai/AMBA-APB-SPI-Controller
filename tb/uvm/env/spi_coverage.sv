`ifndef SPI_COVERAGE_SV
`define SPI_COVERAGE_SV

// Functional Coverage Collector for APB Registers & SPI Transfers
class spi_coverage extends uvm_component;

    `uvm_component_utils(spi_coverage)

    uvm_analysis_imp_apb #(apb_seq_item, spi_coverage) apb_imp;
    uvm_analysis_imp_spi #(spi_seq_item, spi_coverage) spi_imp;

    // Sampled variables
    bit [4:0]  cov_addr;
    bit        cov_write;
    bit [7:0]  cov_clk_div;
    bit [7:0]  cov_tx_data;
    bit [7:0]  cov_rx_data;
    bit        cov_busy_on_start;
    bit        last_ready_status;

    covergroup cg_apb;
        option.per_instance = 1;

        cp_addr: coverpoint cov_addr {
            bins ctrl    = {5'h00};
            bins status  = {5'h04};
            bins tx      = {5'h08};
            bins rx      = {5'h0C};
            bins cfg     = {5'h10};
            bins invalid = {[5'h14:5'h1F]};
        }

        cp_dir: coverpoint cov_write {
            bins rd = {1'b0};
            bins wr = {1'b1};
        }

        cp_clk_div: coverpoint cov_clk_div {
            bins bug_low  = {8'd0, 8'd1};
            bins min_ok   = {8'd2};
            bins default4 = {8'd4};
            bins mid      = {[8'd6:8'd16]};
            bins high     = {[8'd254:8'd255]};
        }

        cx_addr_dir: cross cp_addr, cp_dir;
        cx_busy_start: coverpoint cov_busy_on_start {
            bins normal_start = {1'b0};
            bins busy_start   = {1'b1};
        }
    endgroup

    covergroup cg_spi;
        option.per_instance = 1;

        cp_mosi: coverpoint cov_tx_data {
            bins zeros  = {8'h00};
            bins ones   = {8'hFF};
            bins alt_a5 = {8'hA5};
            bins alt_5a = {8'h5A};
            bins others = default;
        }

        cp_miso: coverpoint cov_rx_data {
            bins zeros  = {8'h00};
            bins ones   = {8'hFF};
            bins alt_a5 = {8'hA5};
            bins alt_5a = {8'h5A};
            bins others = default;
        }
    endgroup

    function new(string name = "spi_coverage", uvm_component parent = null);
        super.new(name, parent);
        apb_imp = new("apb_imp", this);
        spi_imp = new("spi_imp", this);
        cg_apb  = new();
        cg_spi  = new();
        last_ready_status = 1'b1;
    endfunction

    function void write_apb(apb_seq_item tr);
        cov_addr  = tr.addr[4:0];
        cov_write = tr.write;

        if (tr.write && tr.addr[4:0] == 5'h10) begin
            cov_clk_div = tr.wdata[7:0];
        end

        if (!tr.write && tr.addr[4:0] == 5'h04) begin
            last_ready_status = tr.rdata[0];
        end

        if (tr.write && tr.addr[4:0] == 5'h00 && tr.wdata[0] == 1'b1) begin
            cov_busy_on_start = ~last_ready_status;
        end

        cg_apb.sample();
    endfunction

    function void write_spi(spi_seq_item tr);
        if (!tr.aborted_by_reset && tr.sck_edges == 8) begin
            cov_tx_data = tr.mosi_data;
            cov_rx_data = tr.miso_data;
            cg_spi.sample();
        end
    endfunction

    function void report_phase(uvm_phase phase);
        real apb_cov, spi_cov, total_cov;
        super.report_phase(phase);
        apb_cov   = cg_apb.get_inst_coverage();
        spi_cov   = cg_spi.get_inst_coverage();
        total_cov = (apb_cov + spi_cov) / 2.0;

        `uvm_info("COV", $sformatf("Functional Coverage Summary: APB=%.1f%%, SPI=%.1f%%, Overall=%.1f%%",
                                   apb_cov, spi_cov, total_cov), UVM_LOW)
        `uvm_info("COV_DETAIL",
                  $sformatf("cg_apb breakdown: cp_addr=%.1f%%, cp_dir=%.1f%%, cp_clk_div=%.1f%%, cx_addr_dir=%.1f%%, cx_busy_start=%.1f%%",
                            cg_apb.cp_addr.get_inst_coverage(),
                            cg_apb.cp_dir.get_inst_coverage(),
                            cg_apb.cp_clk_div.get_inst_coverage(),
                            cg_apb.cx_addr_dir.get_inst_coverage(),
                            cg_apb.cx_busy_start.get_inst_coverage()),
                  UVM_LOW)
        `uvm_info("COV_DETAIL",
                  $sformatf("cg_spi breakdown: cp_mosi=%.1f%%, cp_miso=%.1f%%",
                            cg_spi.cp_mosi.get_inst_coverage(),
                            cg_spi.cp_miso.get_inst_coverage()),
                  UVM_LOW)
    endfunction

endclass

`endif
