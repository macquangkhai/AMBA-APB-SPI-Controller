`ifndef SPI_VIRTUAL_SEQUENCER_SV
`define SPI_VIRTUAL_SEQUENCER_SV

class spi_virtual_sequencer extends uvm_sequencer;

    `uvm_component_utils(spi_virtual_sequencer)

    apb_sequencer apb_sqr;
    spi_sequencer spi_sqr;

    function new(string name = "spi_virtual_sequencer", uvm_component parent = null);
        super.new(name, parent);
    endfunction

endclass

`endif
