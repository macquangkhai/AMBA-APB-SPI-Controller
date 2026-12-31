`ifndef SPI_DRIVER_SV
`define SPI_DRIVER_SV

// SPI Mode 0 (CPOL=0, CPHA=0) Slave BFM Driver
// Pre-drives MSB when CS_N falls, shifts remaining bits on SCK falling edge
class spi_driver extends uvm_driver #(spi_seq_item);

    `uvm_component_utils(spi_driver)

    virtual spi_if vif;

    function new(string name = "spi_driver", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual spi_if)::get(this, "", "spi_vif", vif)) begin
            `uvm_fatal("NOVIF", "Failed to get virtual interface 'spi_if' for spi_driver")
        end
    endfunction

    task run_phase(uvm_phase phase);
        vif.miso = 1'b0;

        forever begin
            seq_item_port.get_next_item(req);
            drive_slave_response(req);
            seq_item_port.item_done();
        end
    endtask

    task drive_slave_response(spi_seq_item tr);
        int idx;
        // Wait for chip select assertion (active-low) or already asserted
        if (vif.cs_n !== 1'b0) begin
            @(negedge vif.cs_n);
        end

        // Mode 0: drive MSB before first rising edge of SCK
        vif.miso = tr.miso_data[7];

        fork
            begin : shift_loop
                for (idx = 6; idx >= 0; idx--) begin
                    @(negedge vif.sck);
                    vif.miso = tr.miso_data[idx];
                end
                // Wait for end of frame
                @(posedge vif.cs_n);
            end
            begin : abort_watch
                @(posedge vif.cs_n or negedge vif.PRESETn);
            end
        join_any
        disable fork;

        vif.miso = 1'b0;
    endtask

endclass

`endif
