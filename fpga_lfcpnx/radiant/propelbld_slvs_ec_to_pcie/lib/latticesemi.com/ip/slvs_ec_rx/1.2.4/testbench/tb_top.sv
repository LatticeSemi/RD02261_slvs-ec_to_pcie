`timescale 	1ps / 1ps

`include "slvsec_driver.sv"
`include "slvsec_model.sv"
`include "slvsecrx_test.sv"

`ifndef tb_top
`define tb_top

module tb_top();
// -----------------------------------------------------------------------------
// Local Parameters
// 
// -----------------------------------------------------------------------------
// Parameters from GUI
`include "dut_params.v"
// Internal parameters for TB
localparam integer pixel_clk          = (1000000/PIX_CLK); // in ps, clock period of pixel clock
localparam         AXI4S_DW           = PIX_WIDTH + 8; //pixel_data_o + pixel_vld_num_o
localparam         AXI4S_UW           = 59;            //packet header info + fv_o + pyld_err_flag_o
localparam         APB_DW             = 32;
localparam         APB_AW             = 32;

// Parameters that can be modified by user
localparam         num_frames         = 2;
localparam         num_lines          = 2;
// Paramaters for pad settings
localparam         PAD_EN             = 0; // enable pad code insertion
localparam         PAD_RAND           = 0; // randomize pad settings below if set to 1
localparam         PAD_S_EN           = 0; // insert pad before payload
localparam         PAD_E_EN           = 1; // insert pad after payload
localparam         PAD_S_B2B          = 1; // number of consecutive pad codes before payload
localparam         PAD_M_B2B          = 1; // number of consecutive pad codes in payload
localparam         PAD_E_B2B          = 1; // number of consecutive pad codes after payload
localparam         PAD_M_CNT          = 5; // number of locations in payload where pad codes will be inserted

localparam         PAD_IDX_SIZE       = 1; // number of pads in payload in addition to generated pads above
localparam integer PAD_IDX [PAD_IDX_SIZE-1:0] = {0}; // pad locations in payload (will be lane aligned)
                                                    // need to consider pad code inserted right after header specially cases
                                                    // where data is generated with header; see xx_baudx_lanex tasks

localparam         OFFSET             = 0; // byte offset

localparam integer SKEW [7:0]         = {0, 0, 0, 0, 0, 0, 0, 0}; // skew (in terms of bit witdh) for lane 7 down to 0

reg        rstn;
reg        clk_bit, clk_125t, clkn_125t;
reg        pix_clk;

// Wire declarations
//System Reset and Reference Clock
wire                                  reset_n_i;
wire                                  refclk_n_i;
wire                                  refclk_p_i;
wire                                  mpcs_clkin_i;    // May use 125 MHz
wire [1:0]                            mpcs_pwrdn_i; 
                                       
//Differential Serial Input            
wire [LANE_WIDTH-1:0]                 d_n_i;           
wire [LANE_WIDTH-1:0]                 d_p_i;
                                       
//Native Interface                     
wire                                 pixel_clk_i;
wire [PIX_WIDTH-1:0]                 pixel_data_o;    // maximum number of output pixels= 32
wire                                 pixel_data_en_o; //newly added
wire [7:0]                           pixel_vld_num_o; //newly added, bitwidth temporary, considering higher pix per clock 

//Packet Header Info 
wire                                 hdr_vld_o;       //temp, should this be for dummy signals, as opposed to lv?
wire                                 fv_o;
wire                                 lv_o;                  
wire                                 fs_o;
wire                                 fe_o;
wire [12:0]                          line_num_o;
wire [3:0]                           data_id_o;
wire [2:0]                           hdr_type_o;
wire [15:0]                          line_length_o;
wire [15:0]                          hdr_crc_o;
wire                                 ebd_en_o;

//Frame Synchronization Signals
wire                                 xvs_o;
wire                                 xhs_o;
wire                                 refclk_o;

//Control and Status Signals                               
wire                                 setup_i;       //standard
wire                                 stdby_i;       //standard
wire                                 ready_o;       //standard
wire                                 stdby_det_o;   //standard
wire                                 tx_rdy_i;      //handshake
wire                                 pyld_err_flag_o;
wire                                 mpcs_ready_o;

//Miscellaneous Signals
wire                                 mpcs_rx_clk_o;
wire [31:0]                          pyld_crc_o;    //packet footer
wire                                 pyld_crc_en_o; //packet footer

//AXI4-Stream Interface                
wire                                 m_aclk_i;
wire                                 m_tready_i;
wire                                 m_tvalid_o;
wire [AXI4S_DW-1:0]                  m_tdata_o;
wire [AXI4S_UW-1:0]                  m_tuser_o;
                                       
//APB Interface                        
wire                                 apb_pclk_i;       //use 125 MHz
wire                                 apb_preset_n_i;
wire                                 apb_psel_i ;
wire [APB_AW-1:0]                    apb_paddr_i;
wire [APB_DW-1:0]                    apb_pwdata_i ;
wire                                 apb_pwrite_i ;
wire                                 apb_penable_i ;
wire                                 apb_pready_o;
wire [APB_DW-1:0]                    apb_prdata_o;

//LINTR
wire                                 int_o;

//Simulation Fix (UCSIP-9720)
wire                                 hdr_vld_w;
wire                                 fv_w;
wire                                 lv_w;                  
wire                                 fs_w;
wire                                 fe_w;
wire [12:0]                          line_num_w;
wire [3:0]                           data_id_w;
wire [2:0]                           hdr_type_w;
wire [15:0]                          line_length_w;
wire [15:0]                          hdr_crc_w;
wire                                 ebd_en_w;
wire				     clk_w;
wire [PIX_WIDTH-1:0] 		     data_w;
wire [7:0]			     valid_w;
wire				     data_en_w;
wire [7:0]           		     m_vld_num  = m_tdata_o[AXI4S_DW-1 -: 8];
wire [PIX_WIDTH-1:0] 		     m_data     = m_tdata_o[PIX_WIDTH-1 : 0];

// -----------------------------------------------------------------------------
// Assign Statements
// -----------------------------------------------------------------------------
assign reset_n_i      = rstn; 
assign refclk_n_i     = clkn_125t;
assign refclk_p_i     = clk_125t;
assign mpcs_clkin_i   = clk_125t;
assign mpcs_pwrdn_i   = 2'b00;
assign d_n_i          = slvsecrx_test.sdtxn_o;
assign d_p_i          = slvsecrx_test.sdtxp_o;
assign pixel_clk_i    = pix_clk;
assign setup_i        = 1'b1;
assign stdby_i        = 1'b0;
assign apb_pclk_i     = clk_125t;
assign apb_preset_n_i = rstn;
assign apb_psel_i     = 0;
assign apb_paddr_i    = 0;
assign apb_pwdata_i   = 0;
assign apb_pwrite_i   = 0;
assign apb_penable_i  = 0;
assign m_aclk_i       = clk_125t;
assign m_tready_i     = 1'b1;

//Simulation Fix (UCSIP-9720)
assign clk_w	     = (AXI4_INTF == "ENABLED") ? m_aclk_i         : pixel_clk_i;
assign data_w	     = (AXI4_INTF == "ENABLED") ? m_data           : pixel_data_o;
assign data_en_w     = (AXI4_INTF == "ENABLED") ? m_tvalid_o       : pixel_data_en_o;
assign valid_w	     = (AXI4_INTF == "ENABLED") ? m_vld_num        : pixel_vld_num_o;
assign hdr_vld_w     = (AXI4_INTF == "ENABLED") ? m_tuser_o[1]     : hdr_vld_o;
assign fv_w          = (AXI4_INTF == "ENABLED") ? m_tuser_o[0]     : fv_o;
assign lv_w          = (AXI4_INTF == "ENABLED") ? m_tuser_o[4]     : lv_o;
assign fs_w          = (AXI4_INTF == "ENABLED") ? m_tuser_o[2]     : fs_o;
assign fe_w          = (AXI4_INTF == "ENABLED") ? m_tuser_o[3]     : fe_o;
assign line_num_w    = (AXI4_INTF == "ENABLED") ? m_tuser_o[18:6]  : line_num_o;
assign data_id_w     = (AXI4_INTF == "ENABLED") ? m_tuser_o[22:19] : data_id_o;
assign hdr_type_w    = (AXI4_INTF == "ENABLED") ? m_tuser_o[25:23] : hdr_type_o;
assign line_length_w = (AXI4_INTF == "ENABLED") ? m_tuser_o[41:26] : line_length_o;
assign hdr_crc_w     = (AXI4_INTF == "ENABLED") ? m_tuser_o[57:42] : hdr_crc_o;
assign ebd_en_w      = (AXI4_INTF == "ENABLED") ? m_tuser_o[5]     : ebd_en_o;

GSR GSR_INST (
     .GSR_N(rstn),
     .CLK(clk_125t)
);

//reset and clocks
initial begin
    rstn    = 1'b0;
    #20000   rstn    = 1'b0;
    #20000   rstn    = 1'b1;

end

initial begin
     clk_bit       = 1;
     #2000 clk_bit = 1;
     forever #100  clk_bit   = ~clk_bit;
end

initial begin
     clk_125t       = 1;
     #2000 clk_125t = 1;
     forever #4000 clk_125t = ~clk_125t;
end

initial begin
     clkn_125t = 0;
     #2000 clkn_125t = 0;
     forever #4000 clkn_125t = ~clkn_125t;
end

initial begin
     pix_clk = 1;
     #2000 pix_clk = 1;
     forever #(pixel_clk/2) pix_clk = ~pix_clk;
end

`include "dut_inst.v"

slvsecrx_test #(
.LANE_WIDTH            (LANE_WIDTH),
.BAUD_GRADE            (BAUD_GRADE),
.BUS_WIDTH             (BIT_PER_PIXEL),
.LINE_LENGTH           (LINE_LENGTH),
.PIX_WIDTH             (PIX_WIDTH),
.NUM_LINES             (num_lines),
.NUM_FRAMES            (num_frames),
.PAD_EN                (PAD_EN   ),
.PAD_RAND              (PAD_RAND ),
.PAD_S_EN              (PAD_S_EN ),
.PAD_E_EN              (PAD_E_EN ),
.PAD_S_B2B             (PAD_S_B2B),
.PAD_M_B2B             (PAD_M_B2B),
.PAD_E_B2B             (PAD_E_B2B),
.PAD_M_CNT             (PAD_M_CNT),
.PAD_IDX_SIZE          (PAD_IDX_SIZE),
.PAD_IDX               (PAD_IDX),
.OFFSET                (OFFSET),
.SKEW                  (SKEW)
)
slvsecrx_test (
.refclkp_i 	 (clk_125t	),
.refclkn_i 	 (~clk_125t	),
.pixel_clk_i 	 (clk_w		),
.pixel_data_i    (data_w	),
.pixel_vld_num_i (valid_w	),
.pixel_data_en_i (data_en_w 	),
.data_id_i       (data_id_w     ),
.ebd_en_i        (ebd_en_w      ),
.fe_i            (fe_w          ),
.fs_i            (fs_w          ),
.fv_i            (fv_w          ),
.hdr_crc_i       (hdr_crc_w     ),
.hdr_type_i      (hdr_type_w    ),
.hdr_vld_i       (hdr_vld_w     ),
.line_length_i   (line_length_w ),
.line_num_i      (line_num_w    ),
.lv_i            (lv_w          ),

.drv_rdy_i (mpcs_ready_o)
);
							

//initial begin
//  $shm_open("tb_top.shm");
//  $shm_probe(tb_top,("AC"));
//end

endmodule

`endif
