`ifndef APB_MONITOR_SV
`define APB_MONITOR_SV

class apb_monitor extends uvm_monitor;
  `uvm_component_utils(apb_monitor)

  virtual apb_if vif;
  uvm_analysis_port #(apb_seq_item) ap;

  function new(string name = "apb_monitor", uvm_component parent = null);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  //Retrieve virtual interface from uvm_config_db
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual apb_if)::get(this, "", "vif", vif)) begin
      `uvm_fatal("NOVIF", "Failed to get virtual interface 'apb_if' for apb_monitor")
    end
  endfunction

  //Sample completed APB transfers and broadcast via analysis port
  task run_phase(uvm_phase phase);
    @(posedge vif.PRESETn);

    forever begin
      @(vif.mon_cb);
      if (vif.mon_cb.PSEL && vif.mon_cb.PENABLE && vif.mon_cb.PREADY) begin
        apb_seq_item tr = apb_seq_item::type_id::create("tr");
        tr.addr = vif.mon_cb.PADDR;
        tr.write = vif.mon_cb.PWRITE;
        tr.wdata = vif.mon_cb.PWDATA;
        tr.rdata = vif.mon_cb.PRDATA;
        
        `uvm_info("APB_MON", $sformatf("Observed %s: addr=0x%08h wdata=0x%08h rdata=0x%08h", tr.write ? "WR" : "RD", tr.addr, tr.wdata, tr.rdata), UVM_HIGH)
        ap.write(tr);
      end
    end
  endtask
endclass
`endif

