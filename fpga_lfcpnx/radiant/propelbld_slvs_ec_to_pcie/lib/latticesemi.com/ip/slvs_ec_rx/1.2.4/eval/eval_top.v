// =============================================================================
// >>>>>>>>>>>>>>>>>>>>>>>>> COPYRIGHT NOTICE <<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<
// -----------------------------------------------------------------------------
//   Copyright (c) 2020 by Lattice Semiconductor Corporation
//   ALL RIGHTS RESERVED
// -----------------------------------------------------------------------------
//
//   Permission:
//
//      Lattice SG Pte. Ltd. grants permission to use this code
//      pursuant to the terms of the Lattice Reference Design License Agreement.
//
//
//   Disclaimer:
//
//      This VHDL or Verilog source code is intended as a design reference
//      which illustrates how these types of functions can be implemented.
//      It is the user's responsibility to verify their design for
//      consistency and functionality through the use of formal
//      verification methods.  Lattice provides no warranty
//      regarding the use or functionality of this code.
//
// -----------------------------------------------------------------------------
//
//                  Lattice SG Pte. Ltd.
//                  101 Thomson Road, United Square #07-02
//                  Singapore 307591
//
//
//                  TEL: 1-800-Lattice (USA and Canada)
//                       +65-6631-2000 (Singapore)
//                       +1-503-268-8001 (other locations)
//
//                  web: http://www.latticesemi.com/
//                  email: techsupport@latticesemi.com
//
// -----------------------------------------------------------------------------
//
// =============================================================================
//                         FILE DETAILS
// Project               :
// File                  : eval_top.v
// Title                 :
// Description           : This is an RTL wrapper file that greatly reduced the
//                         SLVSEC_RX pins that goes to the FPGA fabric to allow
//                         running MAP and PaR check on generated SLVSEC_RX.
//                         This should NOT be used for verifying the IP functionality.
// =============================================================================
//                        REVISION HISTORY
// Version               : 1.0.0
// Author(s)             :
// Mod. Date             :
// Changes Made          : Initial release.
// =============================================================================

`include "lscc_simple_lfsr.v"
module eval_top (
  clk_i				,
  rst_i				,
  pixel_clk_i	    ,
  m_aclk_i          ,
  apb_pclk_i		,
  mpcs_clkin_i		,
  refclk_n_i		,
  refclk_p_i		,
  apb_preset_n_i	,
  mpcs_pwrdn_i		,
  lfsr_in_en_i      ,
  lfsr_out_en_i     ,
  lfsr_out_o
);

`include "dut_params.v"

localparam	AXI4S_DW		= 	PIX_WIDTH + 8	;
localparam	AXI4S_UW    	= 	59				;
localparam	APB_DW      	= 	32				;
localparam	APB_AW     		= 	32				;
localparam	APB_TOT_WID 	= 	APB_AW + APB_DW +3;
localparam	AXI4_TOT_WID 	= 	AXI4S_DW + AXI4S_UW +1;

input					pixel_clk_i			;
input					m_aclk_i			;
input					apb_pclk_i			;
input					mpcs_clkin_i		;
input					refclk_n_i			;
input					refclk_p_i			;
input					clk_i				;
input					rst_i				;
input					apb_preset_n_i		;
input	[1:0]			mpcs_pwrdn_i		;
// LFSR  
input                   lfsr_in_en_i      	;
input                   lfsr_out_en_i     	;
output reg              lfsr_out_o        	;

reg                     lfsr_in_en_r       	;
reg                     lfsr_out_en_r      	;

//Input Wires
wire [2:0]              lfsr_in_top_w		;
wire [5:0]				lfsr_out_data_w		;
wire					reset_n_i			;
wire	[LANE_WIDTH-1:0]	d_n_i			;
wire	[LANE_WIDTH-1:0]	d_p_i			;

wire					setup_i				;
wire					stdby_i				;
wire					tx_rdy_i			;
wire					m_tready_i			;
wire					apb_psel_i			;
wire	[APB_AW-1:0]	apb_paddr_i			;
wire	[APB_DW-1:0]	apb_pwdata_i		;
wire					apb_pwrite_i		;
wire					apb_penable_i		;

wire					clk_i				;
wire					rst_i				;

wire					mpcs_rx_clk_o		;
wire	[31:0]			pyld_crc_o			;
wire					pyld_crc_en_o		;

wire	[PIX_WIDTH-1:0]	pixel_data_o		;
wire					pixel_data_en_o		;
wire	[7:0]			pixel_vld_num_o		;

wire					xvs_o				;
wire					xhs_o				;
wire					refclk_o			;
wire					ready_o				;
wire					stdby_det_o			;
wire					pyld_err_flag_o		;
wire					mpcs_ready_o		;

wire					hdr_vld_o			;
wire					fv_o				;
wire					lv_o				;
wire					fs_o				;
wire					fe_o				;
wire					ebd_en_o			;
wire	[12:0]			line_num_o			;
wire	[3:0]			data_id_o			;
wire	[2:0]			hdr_type_o			;
wire	[15:0]			line_length_o		;
wire	[15:0]			hdr_crc_o			;

wire					m_tvalid_o			;
wire	[AXI4S_DW-1:0]	m_tdata_o			;
wire	[AXI4S_UW-1:0]	m_tuser_o			;
wire					apb_pready_o		;
wire	[APB_DW-1:0]	apb_prdata_o		;

wire					int_o				;

assign	reset_n_i	=	rst_i				;

always @(posedge clk_i or negedge rst_i) begin
  if (!rst_i) begin
    lfsr_out_o    <= 1'b0;
	lfsr_in_en_r  <= 1'b0;
	lfsr_out_en_r <= 1'b0;
  end
  else begin
    lfsr_out_o    <= ^lfsr_out_data_w;
	lfsr_in_en_r  <= lfsr_in_en_i;
	lfsr_out_en_r <= lfsr_out_en_i;
  end
end
// =============================================================================
// LFSR for Inputs
// =============================================================================

// Differential Serial Input
lscc_simple_lfsr #(
    .LFSR_WIDTH (2*LANE_WIDTH                    ),
    .POLYNOMIAL ({8'hC6,{((2*LANE_WIDTH)-8){1'b0}}}),
    .LFSR_INIT  ({{((2*LANE_WIDTH)-1){1'b0}},1'b1} ),
    .O_PARALLEL (1                         ))
  diff_srl_in (
    .clk_i      (clk_i           ), 
    .rst_i      (rst_i           ),
    .enb_i      (lfsr_in_top_w[0]),	
    .add_i      (1'b0            ), // unused 
    .din_i      ({(2*LANE_WIDTH){1'b0}} ), // unused      
    .dout_o     ({d_n_i, d_p_i}   ));
	
// Control and Status with AXI4 inputs
lscc_simple_lfsr #(
    .LFSR_WIDTH (4               ),
    .POLYNOMIAL ({4{1'b0}}		 ),
    .LFSR_INIT  ({{3{1'b0}},1'b1}),
    .O_PARALLEL (1               ))
  ctrl_stat_in (
    .clk_i      (clk_i           ), 
    .rst_i      (rst_i           ),
    .enb_i      (lfsr_in_top_w[1]),	
    .add_i      (1'b0            ), // unused 
    .din_i      ({4{1'b0}} 		 ), // unused      
    .dout_o     ({setup_i, stdby_i, tx_rdy_i, m_tready_i}  ));	
	
// APB Interface
lscc_simple_lfsr #(
    .LFSR_WIDTH (APB_TOT_WID                    ),
    .POLYNOMIAL ({8'hC6,{(APB_TOT_WID-8){1'b0}}}),
    .LFSR_INIT  ({{(APB_TOT_WID-1){1'b0}},1'b1} ),
    .O_PARALLEL (1                         ))
  apb_int_in (
    .clk_i      (clk_i           ), 
    .rst_i      (rst_i           ),
    .enb_i      (lfsr_in_top_w[2]),	
    .add_i      (1'b0            ), // unused 
    .din_i      ({APB_TOT_WID{1'b0}} ), // unused      
    .dout_o     ({apb_psel_i, apb_paddr_i, apb_pwdata_i, apb_pwrite_i, apb_penable_i}));
	
// Input Enable for LFSR
lscc_simple_lfsr #(
    .LFSR_WIDTH (3    ),
    .POLYNOMIAL (3'b101),
    .LFSR_INIT  (3'b001 ),
    .O_PARALLEL (1   ))
  top_lfsr_gen (
    .clk_i      (clk_i        ), 
    .rst_i      (rst_i        ),
    .enb_i      (lfsr_in_en_r ),	
    .add_i      (1'b0         ), // unused 
    .din_i      (3'h0         ), // unused      
    .dout_o     (lfsr_in_top_w));	
	
// =============================================================================
//LFSR for Outputs
// =============================================================================

// Miscellaneous Signals
lscc_simple_lfsr #(
    .LFSR_WIDTH (34                 ),
    .POLYNOMIAL ({8'hC6,{26{1'b0}}}	),
    .LFSR_INIT  ({{33{1'b0}},1'b1} 	),
    .O_PARALLEL (0                 ))
  misc_sig_out (
    .clk_i      (clk_i            	), 
    .rst_i      (rst_i            	), 
    .add_i      (lfsr_out_en_r 	  	),
    .enb_i      (1'b0     		  	), 
    .din_i      ({mpcs_rx_clk_o, pyld_crc_o, pyld_crc_en_o}),
    .dout_o     (lfsr_out_data_w[0]));
	
// Native Interface
lscc_simple_lfsr #(
    .LFSR_WIDTH (PIX_WIDTH+9       ),
    .POLYNOMIAL ({8'hC6,{(PIX_WIDTH+1){1'b0}}}),
    .LFSR_INIT  ({{(PIX_WIDTH+8){1'b0}},1'b1} ),
    .O_PARALLEL (0                       ))
  native_int_out (
    .clk_i      (clk_i            	), 
    .rst_i      (rst_i             	), 
    .add_i      (lfsr_out_en_r 		),
    .enb_i      (1'b0     			), 
    .din_i      ({pixel_data_o, pixel_data_en_o, pixel_vld_num_o}),
    .dout_o     (lfsr_out_data_w[1]));

// Frame Sync, Control and Status Signals
lscc_simple_lfsr #(
    .LFSR_WIDTH (7       			),
    .POLYNOMIAL (7'hC				),
    .LFSR_INIT  ({{6{1'b0}},1'b1} 	),
    .O_PARALLEL (0                 ))
  frame_ctrlstat_out (
    .clk_i      (clk_i            	), 
    .rst_i      (rst_i             	), 
    .add_i      (lfsr_out_en_r 		),
    .enb_i      (1'b0     			), 
    .din_i      ({xvs_o, xhs_o, refclk_o, ready_o, stdby_det_o, pyld_err_flag_o, mpcs_ready_o}),
    .dout_o     (lfsr_out_data_w[2]));
	
// Packet Header Info
lscc_simple_lfsr #(
    .LFSR_WIDTH (58       			),
    .POLYNOMIAL ({8'hC6,{50{1'b0}}}	),
    .LFSR_INIT  ({{57{1'b0}},1'b1} 	),
    .O_PARALLEL (0                 ))
  pkt_header_out (
    .clk_i      (clk_i            	), 
    .rst_i      (rst_i             	), 
    .add_i      (lfsr_out_en_r 		),
    .enb_i      (1'b0     			), 
    .din_i      ({hdr_vld_o, fv_o, lv_o, fs_o, fe_o, ebd_en_o, line_num_o, data_id_o, hdr_type_o, line_length_o, hdr_crc_o}),
    .dout_o     (lfsr_out_data_w[3]));

// AXI4 Stream Interface
lscc_simple_lfsr #(
    .LFSR_WIDTH (AXI4_TOT_WID       ),
    .POLYNOMIAL ({8'hC6,{(AXI4_TOT_WID-8){1'b0}}}	),
    .LFSR_INIT  ({{(AXI4_TOT_WID-1){1'b0}},1'b1} 	),
    .O_PARALLEL (0                 ))
  axi4_stream_out (
    .clk_i      (clk_i            	), 
    .rst_i      (rst_i             	), 
    .add_i      (lfsr_out_en_r 		),
    .enb_i      (1'b0     			), 
    .din_i      ({m_tvalid_o, m_tdata_o, m_tuser_o}),
    .dout_o     (lfsr_out_data_w[4]));

// APB Interface and LINTR
lscc_simple_lfsr #(
    .LFSR_WIDTH (APB_DW + 2       ),
    .POLYNOMIAL ({8'hC6,{(AXI4_TOT_WID-6){1'b0}}}	),
    .LFSR_INIT  ({{(AXI4_TOT_WID+1){1'b0}},1'b1} 		),
    .O_PARALLEL (0                 ))
  apb_int_lintr_out (
    .clk_i      (clk_i            	), 
    .rst_i      (rst_i             	), 
    .add_i      (lfsr_out_en_r 		),
    .enb_i      (1'b0     			), 
    .din_i      ({apb_pready_o, apb_prdata_o, int_o}),
    .dout_o     (lfsr_out_data_w[5]));

	
`include "dut_inst.v"

endmodule