`ifndef SPI_IF_SV
`define SPI_IF_SV

interface spi_if (
    input logic PCLK,
    input logic PRESETn
);
    logic sck;
    logic cs_n;
    logic mosi;
    logic miso;

    // Testbench-controlled mid-transfer reset trigger (used by TC11)
    logic rst_req;
endinterface

`endif
