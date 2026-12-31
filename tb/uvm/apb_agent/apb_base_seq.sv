`ifndef APB_BASE_SEQ_SV
`define APB_BASE_SEQ_SV

//Reusable single APB write sequence
class apb_write_seq extends uvm_sequence #(apb_seq_item);
  `uvm_object_utils(apb_write_seq)
  bit [31:0] addr;
  bit [31:0] data;

  function new(string name = "apb_write_seq");
    super.new(name);
  endfunction

  virtual task body();
    apb_seq_item req = apb_seq_item::type_id::create("req");
    start_item(req);
    if (!req.randomize() with {
      addr == local::addr;
      write == 1'b1;
      wdata == local::data;
      }) begin
        `uvm_fatal("RAND_FAIL", "Failed to randomize APB write transaction")
    end
    finish_item(req);
  endtask
endclass

//Reusable single APB read sequence
class apb_read_seq extends uvm_sequence #(apb_seq_item);
  `uvm_object_utils(apb_read_seq)
  bit [31:0] addr;
  bit [31:0] rdata;

  function new(string name = "apb_read_seq");
    super.new(name);
  endfunction

  virtual task body();
    apb_seq_item req = apb_seq_item::type_id::create("req");
    start_item(req);
    if(!req.randomize() with {
      addr == local::addr;
      write == 1'b0;
    }) begin
      `uvm_fatal("RAND_FAIL", "Failed to randomize APB read transaction")
    end
    finish_item(req);
    rdata = req.rdata;
  endtask
endclass

`endif
