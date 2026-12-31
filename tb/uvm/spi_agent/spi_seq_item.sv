`ifndef SPI_SEQ_ITEM_SV
`define SPI_SEQ_ITEM_SV

class spi_seq_item extends uvm_sequence_item;

    // Slave-to-Master response data driven onto MISO
    rand bit [7:0] miso_data;

    // Observed Master-to-Slave data sampled from MOSI
    bit [7:0] mosi_data;

    // Observed frame timing metadata (measured by spi_monitor)
    int unsigned sck_edges;
    int unsigned half_period_pclk;
    bit          aborted_by_reset;

    `uvm_object_utils_begin(spi_seq_item)
        `uvm_field_int(miso_data,        UVM_ALL_ON)
        `uvm_field_int(mosi_data,        UVM_ALL_ON)
        `uvm_field_int(sck_edges,        UVM_ALL_ON)
        `uvm_field_int(half_period_pclk, UVM_ALL_ON)
        `uvm_field_int(aborted_by_reset, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "spi_seq_item");
        super.new(name);
    endfunction

endclass

`endif
