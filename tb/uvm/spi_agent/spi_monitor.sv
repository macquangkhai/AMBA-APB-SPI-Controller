`ifndef SPI_MONITOR_SV
`define SPI_MONITOR_SV

// SPI Mode 0 (CPOL=0, CPHA=0) Passive Monitor
// Samples MOSI and MISO on SCK rising edges while CS_N is low
class spi_monitor extends uvm_monitor;

    `uvm_component_utils(spi_monitor)

    virtual spi_if vif;
    uvm_analysis_port #(spi_seq_item) ap;

    function new(string name = "spi_monitor", uvm_component parent = null);
        super.new(name, parent);
        ap = new("ap", this);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual spi_if)::get(this, "", "spi_vif", vif)) begin
            `uvm_fatal("NOVIF", "Failed to get virtual interface 'spi_if' for spi_monitor")
        end
    endfunction

    task run_phase(uvm_phase phase);
        forever begin
            spi_seq_item tr;
            bit [7:0] mosi_shift;
            bit [7:0] miso_shift;
            int unsigned edge_cnt;
            int unsigned pclk_cnt;
            int unsigned first_half_pclk;
            bit measuring;
            bit aborted;

            // Wait for start of a frame (CS_N falling edge) while out of reset
            if (vif.PRESETn !== 1'b1) begin
                @(posedge vif.PRESETn);
            end
            @(negedge vif.cs_n);

            tr              = spi_seq_item::type_id::create("tr");
            mosi_shift      = 8'd0;
            miso_shift      = 8'd0;
            edge_cnt        = 0;
            pclk_cnt        = 0;
            first_half_pclk = 0;
            measuring       = 1'b0;
            aborted         = 1'b0;

            fork
                begin : sample_loop
                    forever begin
                        @(posedge vif.sck);
                        mosi_shift = {mosi_shift[6:0], vif.mosi};
                        miso_shift = {miso_shift[6:0], vif.miso};
                        edge_cnt++;
                        if (edge_cnt == 1) begin
                            measuring = 1'b1;
                            pclk_cnt  = 0;
                        end
                    end
                end
                begin : pclk_timer
                    forever begin
                        @(negedge vif.PCLK);
                        if (measuring && first_half_pclk == 0) begin
                            if (vif.sck == 1'b1) begin
                                pclk_cnt++;
                            end else if (pclk_cnt > 0) begin
                                first_half_pclk = pclk_cnt;
                                measuring       = 1'b0;
                            end
                        end
                    end
                end
                begin : frame_end
                    @(posedge vif.cs_n);
                end
                begin : reset_abort
                    @(negedge vif.PRESETn);
                    aborted = 1'b1;
                end
            join_any
            disable fork;

            tr.mosi_data        = mosi_shift;
            tr.miso_data        = miso_shift;
            tr.sck_edges        = edge_cnt;
            tr.half_period_pclk = first_half_pclk;
            tr.aborted_by_reset = aborted;

            `uvm_info("SPI_MON",
                      $sformatf("Frame: MOSI=0x%02h MISO=0x%02h edges=%0d half_pclk=%0d abort=%0b",
                                tr.mosi_data, tr.miso_data, tr.sck_edges, tr.half_period_pclk, tr.aborted_by_reset),
                      UVM_HIGH)
            ap.write(tr);
        end
    endtask

endclass

`endif
