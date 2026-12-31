`ifndef SPI_ENV_PKG_SV
`define SPI_ENV_PKG_SV

package spi_env_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    import apb_pkg::*;
    import spi_pkg::*;

    // Analysis implementation port suffixes for dual-stream subscribers
    `uvm_analysis_imp_decl(_apb)
    `uvm_analysis_imp_decl(_spi)

    `include "spi_scoreboard.sv"
    `include "spi_coverage.sv"
    `include "spi_virtual_sequencer.sv"
    `include "spi_env.sv"
endpackage

`endif
