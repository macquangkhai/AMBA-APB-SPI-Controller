`ifndef APB_DRIVER_SV
`define APB_DRIVER_SV

class apb_driver extends uvm_driver #(apb_seq_item);
  `uvm_component_utils(apb_driver)
  virtual apb_if vif;
  function new(string name = "apb_driver", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  // Receiving virtual interface from uvm_config_db
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual apb_if)::get(this, "", "vif", vif)) begin
      `uvm_fatal("NOVIF", "Failed to get virtual interface 'apb_if' for apb_driver")
    end
  endfunction

  //Main driver loop
  task run_phase(uvm_phase phase);
    reset_bus();
    @(posedge vif.PRESETn);

    forever begin
      seq_item_port.get_next_item(req);
      drive_transfer(req);
      seq_item_port.item_done();
    end
  endtask

  //Drive APB bus to IDLE state
  task reset_bus();
    vif.drv_cb.PSEL <= 1'b0;
    vif.drv_cb.PENABLE <= 1'b0;
    vif.drv_cb.PWRITE <= 1'b0;
    vif.drv_cb.PADDR <= 32'd0;
    vif.drv_cb.PWDATA <= 32'd0;
  endtask

  //Execute a single APB transfer (SETUP -> ACCESS -> IDLE)
  task drive_transfer(apb_seq_item tr);
    //SETUP PHASE
    @(vif.drv_cb);
    vif.drv_cb.PSEL <= 1'b1;
    vif.drv_cb.PENABLE <= 1'b0;
    vif.drv_cb.PWRITE <= tr.write;
    vif.drv_cb.PADDR <= tr.addr;
    vif.drv_cb.PWDATA <= tr.write ? tr.wdata : 32'd0;

    //ACCESS PHASE
    @(vif.drv_cb);
    vif.drv_cb.PENABLE <= 1'b1;

    // Wait until DUT asserts PREADY
    do begin
      @(vif.drv_cb);
    end while (vif.drv_cb.PREADY !== 1'b1);

    // Capture read data if read transaction
    if (!tr.write) begin
      tr.rdata = vif.drv_cb.PRDATA;
    end

    // RETURN TO IDLE
    vif.drv_cb.PSEL <= 1'b0;
    vif.drv_cb.PENABLE <= 1'b0;
  endtask
endclass
`endif
