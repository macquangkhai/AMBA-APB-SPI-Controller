`ifndef APB_SVA_SV
`define APB_SVA_SV

// Protocol Assertions for AMBA APB Slave Interface
module apb_sva (
    input logic        PCLK,
    input logic        PRESETn,
    input logic [31:0] PADDR,
    input logic        PSEL,
    input logic        PENABLE,
    input logic        PWRITE,
    input logic [31:0] PWDATA,
    input logic [31:0] PRDATA,
    input logic        PREADY
);

    // 1. PENABLE may only be asserted when PSEL is high
    property p_penable_implies_psel;
        @(posedge PCLK) disable iff (!PRESETn)
        PENABLE |-> PSEL;
    endproperty
    a_penable_implies_psel: assert property (p_penable_implies_psel)
        else $error("[APB_SVA] PENABLE asserted while PSEL is low");

    // 2. PSEL rising (SETUP phase) must be followed by PENABLE=1 on next cycle (ACCESS phase)
    property p_setup_to_access;
        @(posedge PCLK) disable iff (!PRESETn)
        (PSEL && !PENABLE) |=> (PSEL && PENABLE);
    endproperty
    a_setup_to_access: assert property (p_setup_to_access)
        else $error("[APB_SVA] SETUP phase not followed by ACCESS phase");

    // 3. Control and address signals remain stable between SETUP and ACCESS phases
    property p_stable_during_access;
        @(posedge PCLK) disable iff (!PRESETn)
        (PSEL && !PENABLE) |=> ($stable(PADDR) && $stable(PWRITE) && (!PWRITE || $stable(PWDATA)));
    endproperty
    a_stable_during_access: assert property (p_stable_during_access)
        else $error("[APB_SVA] APB control/address/write-data changed during ACCESS phase");

    // 4. DUT specific: PREADY is tied high (zero-wait-state APB slave)
    property p_pready_always_high;
        @(posedge PCLK) disable iff (!PRESETn)
        PREADY == 1'b1;
    endproperty
    a_pready_always_high: assert property (p_pready_always_high)
        else $error("[APB_SVA] Expected zero-wait-state PREADY==1");

    // 5. No X/Z on key control signals out of reset
    property p_no_unknown_ctrl;
        @(posedge PCLK) disable iff (!PRESETn)
        !$isunknown({PSEL, PENABLE, PWRITE, PREADY});
    endproperty
    a_no_unknown_ctrl: assert property (p_no_unknown_ctrl)
        else $error("[APB_SVA] Unknown (X/Z) detected on APB control signals");

endmodule

`endif
