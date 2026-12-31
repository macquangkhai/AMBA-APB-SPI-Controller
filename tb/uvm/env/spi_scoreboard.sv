`ifndef SPI_SCOREBOARD_SV
`define SPI_SCOREBOARD_SV

// Self-checking Scoreboard for APB Register Model & SPI Mode 0 Full-Duplex
class spi_scoreboard extends uvm_scoreboard;

    `uvm_component_utils(spi_scoreboard)

    uvm_analysis_imp_apb #(apb_seq_item, spi_scoreboard) apb_imp;
    uvm_analysis_imp_spi #(spi_seq_item, spi_scoreboard) spi_imp;

    // Register offsets
    localparam bit [4:0] ADDR_CTRL   = 5'h00;
    localparam bit [4:0] ADDR_STATUS = 5'h04;
    localparam bit [4:0] ADDR_TX     = 5'h08;
    localparam bit [4:0] ADDR_RX     = 5'h0C;
    localparam bit [4:0] ADDR_CFG    = 5'h10;

    // Reference model state
    bit [7:0] model_tx;
    bit [7:0] model_cfg;
    bit [7:0] exp_mosi_q[$];
    bit [7:0] exp_rx_q[$];
    bit       check_period_en;

    // Statistics
    int unsigned apb_checks;
    int unsigned spi_checks;
    int unsigned errors;

    function new(string name = "spi_scoreboard", uvm_component parent = null);
        super.new(name, parent);
        apb_imp = new("apb_imp", this);
        spi_imp = new("spi_imp", this);
        reset_model();
        check_period_en = 1'b1;
    endfunction

    function void reset_model();
        model_tx  = 8'h00;
        model_cfg = 8'h04;
        exp_mosi_q.delete();
        exp_rx_q.delete();
    endfunction

    function void write_apb(apb_seq_item tr);
        bit [4:0] offset = tr.addr[4:0];

        if (tr.write) begin
            case (offset)
                ADDR_TX:  model_tx  = tr.wdata[7:0];
                ADDR_CFG: model_cfg = tr.wdata[7:0];
                ADDR_CTRL: begin
                    if (tr.wdata[0] == 1'b1) begin
                        // Enqueue expected MOSI byte when a new transfer is requested
                        exp_mosi_q.push_back(model_tx);
                    end
                end
                default: ; // RO or invalid address: model unchanged
            endcase
        end else begin
            // Check APB readback against reference model
            case (offset)
                ADDR_TX: begin
                    apb_checks++;
                    if (tr.rdata !== {24'd0, model_tx}) begin
                        errors++;
                        `uvm_error("SCB_APB", $sformatf("TX_REG mismatch: exp=0x%02h got=0x%08h", model_tx, tr.rdata))
                    end
                end
                ADDR_CFG: begin
                    apb_checks++;
                    if (tr.rdata !== {24'd0, model_cfg}) begin
                        errors++;
                        `uvm_error("SCB_APB", $sformatf("CFG_REG mismatch: exp=0x%02h got=0x%08h", model_cfg, tr.rdata))
                    end
                end
                ADDR_RX: begin
                    if (exp_rx_q.size() > 0) begin
                        bit [7:0] exp_rx = exp_rx_q.pop_front();
                        apb_checks++;
                        if (tr.rdata !== {24'd0, exp_rx}) begin
                            errors++;
                            `uvm_error("SCB_RX", $sformatf("RX_REG mismatch: exp=0x%02h got=0x%08h", exp_rx, tr.rdata))
                        end
                    end
                end
                ADDR_STATUS, ADDR_CTRL: ; // Dynamic hardware state checked by directed tests / SVA
                default: begin
                    apb_checks++;
                    if (tr.rdata !== 32'd0) begin
                        errors++;
                        `uvm_error("SCB_INV", $sformatf("Invalid addr 0x%08h returned non-zero 0x%08h", tr.addr, tr.rdata))
                    end
                end
            endcase
        end
    endfunction

    function void write_spi(spi_seq_item tr);
        if (tr.aborted_by_reset) begin
            `uvm_info("SCB_SPI", "Frame aborted by mid-transfer reset; clearing expected queues", UVM_LOW)
            reset_model();
            return;
        end

        if (tr.sck_edges != 8) begin
            errors++;
            `uvm_error("SCB_SPI", $sformatf("Expected 8 SCK edges, observed %0d", tr.sck_edges))
            return;
        end

        // 1. Check MOSI matches TX_REG
        if (exp_mosi_q.size() > 0) begin
            bit [7:0] exp_mosi = exp_mosi_q.pop_front();
            // Clear any duplicate start=1 requests queued while busy (ignored by RTL)
            exp_mosi_q.delete();

            spi_checks++;
            if (tr.mosi_data !== exp_mosi) begin
                errors++;
                `uvm_error("SCB_MOSI", $sformatf("MOSI mismatch: exp=0x%02h got=0x%02h", exp_mosi, tr.mosi_data))
            end
        end

        // 2. Store observed MISO byte to compare against subsequent RX_REG read
        exp_rx_q.push_back(tr.miso_data);

        // 3. Check SCK half-period against clk_div (when valid clk_div >= 2)
        if (check_period_en && model_cfg >= 8'd2 && tr.half_period_pclk != 0) begin
            int unsigned exp_half = model_cfg / 2;
            spi_checks++;
            if (tr.half_period_pclk !== exp_half) begin
                errors++;
                `uvm_error("SCB_DIV",
                           $sformatf("SCK half-period mismatch for clk_div=%0d: exp=%0d PCLK, got=%0d PCLK",
                                     model_cfg, exp_half, tr.half_period_pclk))
            end
        end
    endfunction

    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("SCB",
                  $sformatf("Scoreboard Summary: APB checks=%0d, SPI checks=%0d, errors=%0d",
                            apb_checks, spi_checks, errors),
                  UVM_LOW)
    endfunction

endclass

`endif
