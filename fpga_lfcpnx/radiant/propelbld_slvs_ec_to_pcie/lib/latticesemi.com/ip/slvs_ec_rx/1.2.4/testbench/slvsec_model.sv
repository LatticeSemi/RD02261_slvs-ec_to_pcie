module slvsec_model #(
  parameter LANE_WIDTH = 8,
  parameter BAUD_GRADE = 3,
  parameter integer SKEW [7:0] = {7, 6, 5, 4, 3, 2, 1, 0}
)(
  //Reference Clock
  input                                  refclkp_i,
  input                                  refclkn_i,       
  input                                  reset_n_i,
  
  //Serial Input Data
  output                                 sd0txp_o, 
  output                                 sd0txn_o, 
  output                                 sd1txp_o, 
  output                                 sd1txn_o, 
  output                                 sd2txp_o, 
  output                                 sd2txn_o, 
  output                                 sd3txp_o, 
  output                                 sd3txn_o, 
  output                                 sd4txp_o, 
  output                                 sd4txn_o, 
  output                                 sd5txp_o, 
  output                                 sd5txn_o, 
  output                                 sd6txp_o, 
  output                                 sd6txn_o, 
  output                                 sd7txp_o, 
  output                                 sd7txn_o, 
  // Input Clock and Reset
  //input                                  mpcs_tx_usr_clk_i,
  output                                 mpcs_tx_out_clk_o,
  
  // MPCS Rx Output Data
  input [79:0]                           mpcs_tx_ch_din_i_7, 
  input [79:0]                           mpcs_tx_ch_din_i_6, 
  input [79:0]                           mpcs_tx_ch_din_i_5, 
  input [79:0]                           mpcs_tx_ch_din_i_4, 
  input [79:0]                           mpcs_tx_ch_din_i_3, 
  input [79:0]                           mpcs_tx_ch_din_i_2, 
  input [79:0]                           mpcs_tx_ch_din_i_1, 
  input [79:0]                           mpcs_tx_ch_din_i_0, 

// MPCS ready
  output                                 mpcs_ready_o_7, 
  output                                 mpcs_ready_o_6, 
  output                                 mpcs_ready_o_5, 
  output                                 mpcs_ready_o_4, 
  output                                 mpcs_ready_o_3, 
  output                                 mpcs_ready_o_2, 
  output                                 mpcs_ready_o_1, 
  output                                 mpcs_ready_o_0,

// Drive ready
  input                                  drv_rdy
 );

//==============================================================================
//WIRE AND REG DECLARATIONS
//==============================================================================
reg int_clk;
time int_clk_period;

//==============================================================================
//SIGNAL ASSIGNMENT
//==============================================================================
assign sd0txp_o = slvsec_bus[0].slvsec_lane.txp_o;
assign sd1txp_o = slvsec_bus[1].slvsec_lane.txp_o;
assign sd2txp_o = slvsec_bus[2].slvsec_lane.txp_o;
assign sd3txp_o = slvsec_bus[3].slvsec_lane.txp_o;
assign sd4txp_o = slvsec_bus[4].slvsec_lane.txp_o;
assign sd5txp_o = slvsec_bus[5].slvsec_lane.txp_o;
assign sd6txp_o = slvsec_bus[6].slvsec_lane.txp_o;
assign sd7txp_o = slvsec_bus[7].slvsec_lane.txp_o;
assign sd0txn_o = slvsec_bus[0].slvsec_lane.txn_o;
assign sd1txn_o = slvsec_bus[1].slvsec_lane.txn_o;
assign sd2txn_o = slvsec_bus[2].slvsec_lane.txn_o;
assign sd3txn_o = slvsec_bus[3].slvsec_lane.txn_o;
assign sd4txn_o = slvsec_bus[4].slvsec_lane.txn_o;
assign sd5txn_o = slvsec_bus[5].slvsec_lane.txn_o;
assign sd6txn_o = slvsec_bus[6].slvsec_lane.txn_o;
assign sd7txn_o = slvsec_bus[7].slvsec_lane.txn_o;

assign slvsec_bus[7].slvsec_lane.datain = mpcs_tx_ch_din_i_7;
assign slvsec_bus[6].slvsec_lane.datain = mpcs_tx_ch_din_i_6;
assign slvsec_bus[5].slvsec_lane.datain = mpcs_tx_ch_din_i_5;
assign slvsec_bus[4].slvsec_lane.datain = mpcs_tx_ch_din_i_4;
assign slvsec_bus[3].slvsec_lane.datain = mpcs_tx_ch_din_i_3;
assign slvsec_bus[2].slvsec_lane.datain = mpcs_tx_ch_din_i_2;
assign slvsec_bus[1].slvsec_lane.datain = mpcs_tx_ch_din_i_1;
assign slvsec_bus[0].slvsec_lane.datain = mpcs_tx_ch_din_i_0;



//==============================================================================
//MODULE INSTANTIATION
//==============================================================================

for(genvar ii=0; ii<8; ii=ii+1) begin : slvsec_bus
  slvsec_driver #(.CH(ii),.BAUD_GRADE(BAUD_GRADE), .SKEW(SKEW[ii])) slvsec_lane (.refclkp_i(refclkp_i));
end

task initialize();
   lane_mode(0);
endtask

task lane_mode (input reg[1:0] mode); // 0 : hi-z; 1 : fixed low; 2 : data
   //@ (posedge refclkp_i);
   case (LANE_WIDTH)
      1 : begin 
             slvsec_bus[0].slvsec_lane.drv_st = mode;
          end
      2 : begin
             slvsec_bus[0].slvsec_lane.drv_st = mode;
             slvsec_bus[1].slvsec_lane.drv_st = mode;
          end
      4 : begin
             slvsec_bus[0].slvsec_lane.drv_st = mode;
             slvsec_bus[1].slvsec_lane.drv_st = mode;
             slvsec_bus[2].slvsec_lane.drv_st = mode;
             slvsec_bus[3].slvsec_lane.drv_st = mode;
          end
      6 : begin
             slvsec_bus[0].slvsec_lane.drv_st = mode;
             slvsec_bus[1].slvsec_lane.drv_st = mode;
             slvsec_bus[2].slvsec_lane.drv_st = mode;
             slvsec_bus[3].slvsec_lane.drv_st = mode;
             slvsec_bus[4].slvsec_lane.drv_st = mode;
             slvsec_bus[5].slvsec_lane.drv_st = mode;
          end
      8 : begin
             slvsec_bus[0].slvsec_lane.drv_st = mode;
             slvsec_bus[1].slvsec_lane.drv_st = mode;
             slvsec_bus[2].slvsec_lane.drv_st = mode;
             slvsec_bus[3].slvsec_lane.drv_st = mode;
             slvsec_bus[4].slvsec_lane.drv_st = mode;
             slvsec_bus[5].slvsec_lane.drv_st = mode;
             slvsec_bus[6].slvsec_lane.drv_st = mode;
             slvsec_bus[7].slvsec_lane.drv_st = mode;
          end
   endcase
endtask


endmodule
