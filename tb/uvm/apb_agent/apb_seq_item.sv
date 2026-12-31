`ifndef APB_SEQ_ITEM_SV
`define APB_SEQ_ITEM_SV

class apb_seq_item extends uvm_sequence_item;

  //1. transaction data (master request)
  rand bit [31:0] addr;
  rand bit write;
  rand bit [31:0] wdata;

  //2. DUT result
  bit [31:0] rdata;

  //3. Constraint
  constraint c_addr_align {
    addr[1:0] == 2'b00;
  }

  //4. UVM factory enroll
  `uvm_object_utils_begin(apb_seq_item)
    `uvm_field_int(addr, UVM_ALL_ON)
    `uvm_field_int(write, UVM_ALL_ON)    
    `uvm_field_int(wdata, UVM_ALL_ON)
    `uvm_field_int(rdata, UVM_ALL_ON)
  `uvm_object_utils_end

  //5. Constuctor
  function new(string name = "apb_seq_item");
    super.new(name);
  endfunction
endclass

`endif
