`ifndef APB_IF_SV
`define APB_IF_SV

interface apb_if(
  input logic PCLK,
  input logic PRESETn
);
  //1. signal spi_apb_top
  logic [31:0] PADDR;
  logic PSEL;
  logic PENABLE;
  logic PWRITE;
  logic [31:0] PWDATA;
  logic [31:0] PRDATA;
  logic PREADY;

  //2. Driver Clocking Block
  clocking drv_cb @(posedge PCLK);
    default input #1step output #1ns;
    output PADDR, PSEL, PENABLE, PWRITE, PWDATA;
    input PRDATA, PREADY;
  endclocking

  //3. Moniter Clocking Block
  clocking mon_cb @(posedge PCLK);
    default input #1step;
    input PADDR, PSEL, PENABLE, PWRITE, PWDATA, PRDATA, PREADY;
  endclocking

endinterface

`endif
