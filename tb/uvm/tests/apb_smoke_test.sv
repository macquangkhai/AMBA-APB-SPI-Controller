`ifndef APB_SMOKE_TEST_SV
`define APB_SMOKE_TEST_SV

class apb_smoke_test extends uvm_test;

    `uvm_component_utils(apb_smoke_test)

    apb_agent agent;

    // Register offsets
    localparam bit [31:0] ADDR_CTRL   = 32'h00;
    localparam bit [31:0] ADDR_STATUS = 32'h04;
    localparam bit [31:0] ADDR_TX     = 32'h08;
    localparam bit [31:0] ADDR_RX     = 32'h0C;
    localparam bit [31:0] ADDR_CFG    = 32'h10;

    function new(string name = "apb_smoke_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        agent = apb_agent::type_id::create("agent", this);
    endfunction

    task apb_wr(bit [31:0] addr, bit [31:0] data);
        apb_write_seq wr = apb_write_seq::type_id::create("wr");
        wr.addr = addr;
        wr.data = data;
        wr.start(agent.sqr);
    endtask

    task apb_rd(bit [31:0] addr, output bit [31:0] data);
        apb_read_seq rd = apb_read_seq::type_id::create("rd");
        rd.addr = addr;
        rd.start(agent.sqr);
        data = rd.rdata;
    endtask

    task run_phase(uvm_phase phase);
        bit [31:0] rdata;
        phase.raise_objection(this);

        // 1. Check reset values
        apb_rd(ADDR_STATUS, rdata);
        if (rdata !== 32'h1)
            `uvm_error("SMOKE", $sformatf("Expected STATUS=0x1, got 0x%08h", rdata))
        apb_rd(ADDR_CFG, rdata);
        if (rdata !== 32'h4)
            `uvm_error("SMOKE", $sformatf("Expected CFG=0x4, got 0x%08h", rdata))

        // 2. Basic write/readback on TX_REG and CFG_REG
        apb_wr(ADDR_TX, 32'hA5);
        apb_rd(ADDR_TX, rdata);
        if (rdata !== 32'hA5)
            `uvm_error("SMOKE", $sformatf("Expected TX=0xA5, got 0x%08h", rdata))

        apb_wr(ADDR_CFG, 32'h06);
        apb_rd(ADDR_CFG, rdata);
        if (rdata !== 32'h06)
            `uvm_error("SMOKE", $sformatf("Expected CFG=0x06, got 0x%08h", rdata))

        `uvm_info("SMOKE", "APB smoke test completed!", UVM_LOW)
        #100ns;
        phase.drop_objection(this);
    endtask

endclass

`endif
