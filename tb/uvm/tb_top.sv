`timescale 1ns/1ps

module tb_top;

    import uvm_pkg::*;
    `include "uvm_macros.svh"
    import apb_pkg::*;
    import spi_pkg::*;
    import spi_env_pkg::*;
    `include "spi_tests.sv"

    // Clock and reset
    logic PCLK;
    logic PRESETn;

    initial begin
        PCLK = 1'b0;
        forever #5ns PCLK = ~PCLK; // 100 MHz
    end

    // Interfaces
    apb_if apb_vif (
        .PCLK    (PCLK),
        .PRESETn (PRESETn)
    );

    spi_if spi_vif (
        .PCLK    (PCLK),
        .PRESETn (PRESETn)
    );

    initial begin
        PRESETn = 1'b0;
        repeat (5) @(posedge PCLK);
        PRESETn = 1'b1;

        // Handle mid-transfer reset requests from tests (TC11 / TC09)
        forever begin
            @(posedge spi_vif.rst_req);
            PRESETn = 1'b0;
            repeat (5) @(posedge PCLK);
            PRESETn = 1'b1;
        end
    end

    // DUT instantiation
    spi_apb_top u_dut (
        .PCLK    (PCLK),
        .PRESETn (PRESETn),
        .PADDR   (apb_vif.PADDR),
        .PSEL    (apb_vif.PSEL),
        .PENABLE (apb_vif.PENABLE),
        .PWRITE  (apb_vif.PWRITE),
        .PWDATA  (apb_vif.PWDATA),
        .PRDATA  (apb_vif.PRDATA),
        .PREADY  (apb_vif.PREADY),
        .sck     (spi_vif.sck),
        .cs_n    (spi_vif.cs_n),
        .mosi    (spi_vif.mosi),
        .miso    (spi_vif.miso)
    );

    // APB protocol SVA checker
    apb_sva u_apb_sva (
        .PCLK    (PCLK),
        .PRESETn (PRESETn),
        .PADDR   (apb_vif.PADDR),
        .PSEL    (apb_vif.PSEL),
        .PENABLE (apb_vif.PENABLE),
        .PWRITE  (apb_vif.PWRITE),
        .PWDATA  (apb_vif.PWDATA),
        .PRDATA  (apb_vif.PRDATA),
        .PREADY  (apb_vif.PREADY)
    );

    // Register virtual interfaces and start UVM test
    initial begin
        uvm_config_db#(virtual apb_if)::set(null, "*", "vif", apb_vif);
        uvm_config_db#(virtual spi_if)::set(null, "*", "spi_vif", spi_vif);
        run_test();
    end

endmodule
