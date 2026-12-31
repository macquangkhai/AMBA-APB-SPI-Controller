`ifndef SPI_ENV_SV
`define SPI_ENV_SV

class spi_env extends uvm_env;

    `uvm_component_utils(spi_env)

    apb_agent             apb_agt;
    spi_agent             spi_agt;
    spi_scoreboard        scb;
    spi_coverage          cov;
    spi_virtual_sequencer vsqr;

    function new(string name = "spi_env", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        apb_agt = apb_agent::type_id::create("apb_agt", this);
        spi_agt = spi_agent::type_id::create("spi_agt", this);
        scb     = spi_scoreboard::type_id::create("scb", this);
        cov     = spi_coverage::type_id::create("cov", this);
        vsqr    = spi_virtual_sequencer::type_id::create("vsqr", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);

        // Connect monitors to scoreboard and coverage collector
        apb_agt.ap.connect(scb.apb_imp);
        spi_agt.ap.connect(scb.spi_imp);
        apb_agt.ap.connect(cov.apb_imp);
        spi_agt.ap.connect(cov.spi_imp);

        // Hook up virtual sequencer handles
        vsqr.apb_sqr = apb_agt.sqr;
        vsqr.spi_sqr = spi_agt.sqr;
    endfunction

endclass

`endif
