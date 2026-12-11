module slvsecrx_test #(
parameter                              OFFSET             = 0,
parameter                              LANE_WIDTH         = 8,
parameter                              BAUD_GRADE         = 3,
parameter                              BUS_WIDTH          = 10,  // used to calculate line length
parameter                              LINE_LENGTH        = 4096,
parameter                              PIX_WIDTH          = 320,
parameter                              V_BACK_PORCH       = 2,
parameter                              V_FRONT_PORCH      = 2,
parameter                              NUM_LINES          = 2, // active lines
parameter                              NUM_FRAMES         = 2,
parameter                              PAD_EN             = 1,
parameter                              PAD_RAND           = 0, // randomize pad settings below
parameter                              PAD_S_EN           = 1, // insert pad before payload
parameter                              PAD_E_EN           = 1, // insert pad after payload
parameter                              PAD_S_B2B          = 3,
parameter                              PAD_M_B2B          = 2,
parameter                              PAD_E_B2B          = 1,
parameter                              PAD_M_CNT          = 3,
parameter                              PAD_IDX_SIZE       = 2,
parameter integer		       PAD_IDX [PAD_IDX_SIZE-1:0]      = {20, 50},
parameter integer                      SKEW [7:0]         = {0, 0, 0, 0, 0, 0, 0, 0}
) 
//==============================================================================
// PORT DECLARATIONS
//==============================================================================
(
input                 refclkp_i,
input                 refclkn_i,
input                 drv_rdy_i,
input                 pixel_clk_i,
input [PIX_WIDTH-1:0] pixel_data_i,
input [7:0]           pixel_vld_num_i,
input                 pixel_data_en_i,

// dut output signals
input [3:0]           data_id_i,
input                 ebd_en_i,
input                 fe_i,
input                 fs_i,
input                 fv_i,
input [15:0]          hdr_crc_i,
input [2:0]           hdr_type_i,
input                 hdr_vld_i,
input [15:0]          line_length_i,
input [12:0]          line_num_i,
input                 lv_i,

output [7:0]          sdtxp_o,
output [7:0]          sdtxn_o,
output                mpcs_tx_clk_o
);

reg [79:0]              datain [7:0];
reg [9:0]               data_h   [$];
reg [7:0]               data8_h  [$];
reg [9:0]               data10_h [$];
reg [11:0]              data12_h [$];
reg [13:0]              data14_h [$];
reg [15:0]              data16_h [$];
reg [3:0] [7:0]         idle_code ;
reg [3:0] [7:0]         sync_code ;
reg [3:0] [7:0]         deskew_code ;
reg [3:0] [7:0]         start_code ;
reg [3:0] [7:0]         end_code ;
reg [3:0] [7:0]         pad_code ;

reg  [7:0]              pkt_header [7:0];
reg                     frame_start;
reg                     frame_end;
reg                     line_valid;
reg  [12:0]             line_number;
reg                     ebd_line;
reg  [3:0]              data_id;
reg  [2:0]              hdr_info_type;
reg  [15:0]             line_length;
reg  [15:0]             hdr_crc;
reg                     frame_valid;

reg [BUS_WIDTH-1:0]     exp_data [$];
reg [BUS_WIDTH-1:0]     act_data [$];

integer                 byte_in_hdr; // data included while transmitting header
                                     // due to data grouping depending on baud
                                     // grade
integer                 byte_len;    // considering pixel to byte conversion
integer                 footer_len;
  
integer                 pyld_stuff_len;
integer                 lane_stuff_len;
integer                 pyld_len;
integer                 pyld_len_t; // total payload including payload stuff

integer                 v_back_porch;
integer                 v_front_porch;
integer                 actv_lines;
integer                 num_frames;
integer                 total_lines; // per frame

integer                 i, j, k;

integer                 err_cnt;

reg  [255:0]            drv_status, drv_status_r;

reg [15:0] cur_crc, pkt_hdr_crc, crc;
reg [31:0] pkt_crc;

reg                     crc_en;

// pad settings
reg pad_en;
integer pad_num;
reg pad_b2b;
reg pad_pkt_start;
reg pad_pkt_end;
integer pad_code_idx [$];
integer in_pad_code_idx [$];
integer pad_cnt;
integer pad_s_b2b;
integer pad_e_b2b;
integer pad_m_b2b;
integer pad_m_cnt;

// checker flags
reg check_fs_done ;
reg check_fe_done ;
reg check_fv_done ;
reg check_hdr_crc_done ;
reg check_hdr_type_done ;
reg check_line_length_done ;
reg check_line_num_done ;
reg check_data_id_done ;
reg check_ebd_en_done ;


slvsec_model #(
.LANE_WIDTH            (LANE_WIDTH                ),
.BAUD_GRADE            (BAUD_GRADE                ),
.SKEW                  (SKEW                      )
)
slvsec_model(
.refclkp_i (refclkp_i),
.refclkn_i (refclkn_i),
.drv_rdy               (drv_rdy_i),
.mpcs_tx_ch_din_i_7    (datain[7]),
.mpcs_tx_ch_din_i_6    (datain[6]),
.mpcs_tx_ch_din_i_5    (datain[5]),
.mpcs_tx_ch_din_i_4    (datain[4]),
.mpcs_tx_ch_din_i_3    (datain[3]),
.mpcs_tx_ch_din_i_2    (datain[2]),
.mpcs_tx_ch_din_i_1    (datain[1]),
.mpcs_tx_ch_din_i_0    (datain[0]),
.sd0txp_o              (sdtxp_o[0]), 
.sd0txn_o              (sdtxn_o[0]), 
.sd1txp_o              (sdtxp_o[1]), 
.sd1txn_o              (sdtxn_o[1]), 
.sd2txp_o              (sdtxp_o[2]), 
.sd2txn_o              (sdtxn_o[2]), 
.sd3txp_o              (sdtxp_o[3]), 
.sd3txn_o              (sdtxn_o[3]), 
.sd4txp_o              (sdtxp_o[4]), 
.sd4txn_o              (sdtxn_o[4]), 
.sd5txp_o              (sdtxp_o[5]), 
.sd5txn_o              (sdtxn_o[5]), 
.sd6txp_o              (sdtxp_o[6]), 
.sd6txn_o              (sdtxn_o[6]), 
.sd7txp_o              (sdtxp_o[7]), 
.sd7txn_o              (sdtxn_o[7]), 
.mpcs_tx_out_clk_o     ()
);

// notes
// IDLE   = 00, 00, 00, 00
// SYNC   = BC, AA, AA, AA
// DESKEW = BC, 60, 60, 60
// END    = BD, FD, FE, FD

initial begin
   for (i = 0; i < 8; i = i+1) begin
      datain[i] = 0;
   end
   idle_code[0] = 8'h00;
   idle_code[1] = 8'h00;
   idle_code[2] = 8'h00;
   idle_code[3] = 8'h00;
   sync_code[0] = 8'hBC;
   sync_code[1] = 8'hAA;
   sync_code[2] = 8'hAA;
   sync_code[3] = 8'hAA;
   deskew_code[0] = 8'hBC;
   deskew_code[1] = 8'h60;
   deskew_code[2] = 8'h60;
   deskew_code[3] = 8'h60;
   start_code[0] = 8'hBC;
   start_code[1] = 8'hFB;
   start_code[2] = 8'h5C;
   start_code[3] = 8'hFB;
   end_code[0] = 8'hBC;
   end_code[1] = 8'hFD;
   end_code[2] = 8'hFE;
   end_code[3] = 8'hFD;
   pad_code[0] = 8'hF7;
   pad_code[1] = 8'h9C;
   pad_code[2] = 8'hDC;
   pad_code[3] = 8'h7C;

   v_back_porch  = V_BACK_PORCH;
   v_front_porch = V_FRONT_PORCH;
   actv_lines    = NUM_LINES;
   num_frames    = NUM_FRAMES;

   total_lines = v_back_porch + actv_lines + v_front_porch;

   line_number = 0;
   line_valid = 0;
   line_length = LINE_LENGTH;
   ebd_line = 0;
   data_id = 0;
   hdr_info_type = 3'b001;

   frame_valid = 0;

   pad_en  = PAD_EN;
   pad_cnt = 0;

   pad_s_b2b = 3;
   pad_e_b2b = 3;
   pad_m_b2b = 3;


   check_fs_done = 1;
   check_fe_done = 1;
   check_fv_done = 1;
   check_hdr_crc_done = 1;
   check_hdr_type_done = 1;
   check_line_length_done = 1;
   check_line_num_done = 1;
   check_data_id_done = 1;
   check_ebd_en_done = 1;

   // byte len
   case (BUS_WIDTH) 
      8  : begin byte_len = line_length;       end
      10 : begin byte_len = line_length * 5/4; end
      12 : begin byte_len = line_length * 3/2; end
      14 : begin byte_len = line_length * 7/4; end
      16 : begin byte_len = line_length * 2;   end
   endcase

   drv_status = "STANDBY";
   crc = 16'h00;
   cur_crc = 16'h00;

   pkt_crc = 32'h00;

   crc_en = 1'b1;
   footer_len = 0;

   byte_in_hdr = 0;

   err_cnt = 0;

   start_test();
end

initial begin
   forever begin
      #1;
      wait_delay();
      drv_status_r = drv_status;
   end
end

task start_test();
begin
   @ (posedge drv_rdy_i);
   slvsec_init();
   repeat (num_frames * total_lines) begin
      slvsec_drive_data();
   end
   if (err_cnt !=0) begin
   $display("\n===========================================");
   $display("SIMULATION FAILED");
   $display("===========================================");
   end else
   begin
   $display("\n===========================================");
   $display("SIMULATION PASSED");
   $display("===========================================");
   end
   $finish();
end
endtask

task slvsec_init();
begin
   wait_delay();
   drive_fixed_low(256); // set txlanes = fixed low
   drive_sync(1024);
   drive_deskew(32,1); // 32 iteration, 1 interval
   drive_idle(1000);
end
endtask

task slvsec_drive_data();
begin
  drive_start();
  gen_pkt_header();
  if (pad_en) begin
     gen_pad_settings();
  end
  drive_pkt_header(); 
  pack_data();
  drive_packed_data();
  drive_idle(1000);
end
endtask

task get_pyld_info_len();
begin
   pyld_stuff_len = 16-(line_length*(BUS_WIDTH/8)%16);
   if (pyld_stuff_len == 16) begin pyld_stuff_len = 0; end

   pyld_len = (line_length*BUS_WIDTH)/8; // pyld_stuff_len not included;

   pyld_len_t = pyld_len + pyld_stuff_len;

   footer_len = (crc_en == 1'b1) ? 4 : 0;

   lane_stuff_len = LANE_WIDTH-(((pyld_len+footer_len))%LANE_WIDTH);
   if (lane_stuff_len == LANE_WIDTH) begin lane_stuff_len = 0; end

  $display("===========================================");
  $display("%0t Payload Information", $realtime);
  $display("===========================================");
  $display("Pixel Width = %0d", BUS_WIDTH);
  $display("Payload Stuff length = %0d", pyld_stuff_len);
  $display("Payload length = %0d", pyld_len);
  $display("Lane Stuff length = %0d", lane_stuff_len);
  $display("===========================================");
end
endtask

task pack_data(); // data + CRC + END + DESKEW
  reg [7:0] rand_data;
  integer   data_h_i;
  integer   crc_i;
  integer   bytes_per_cycle;
  integer   pyld_len_o;
begin
  get_pyld_info_len();

  pyld_len_o = pyld_len;
  pyld_len = pyld_len - byte_in_hdr; // removed data transmitted in baudx_lanex tasks

  // push data
  data_h_i = 0;

  gen_data(BUS_WIDTH, LINE_LENGTH-24); // generate remaining data

  // insert pad code in payload index
  if (pad_en) begin
     //insert_pad(pad_m_b2b,pad_m_cnt);  // pad inserted in middle of packet
     gen_mid_pad(pad_m_cnt);  // generate pad in the middle of the packet
     insert_pad_data_idx(); // insert pad from input parameter
     insert_mid_pad(pad_m_b2b); // insert pad
  end

  if (pad_en && pad_pkt_start && byte_in_hdr == 0) begin // add pad code
     insert_pad_start(pad_s_b2b);
  end
 

  // push pyld stuffing
  data_h_i = data_h_i + pyld_len;
  for (i = data_h_i; i < data_h_i+pyld_stuff_len; i=i+1) begin
     pkt_crc = newCRC32_D8(0,pkt_crc);
     //data_h[i] = 0;
     data_h.push_back(0);
  end

  // if payload + payload stuff length is not divisible by number of lanes
  // insert pad code before start before sending the last bytes of payload + CRC
  // add pad code
  if (pad_en && pad_pkt_end) begin
     insert_pad_end(pad_e_b2b);
  end

  // push crc
  data_h_i = data_h_i + pyld_stuff_len;
  if (crc_en) begin
     crc_i = 3;
     for (i = data_h_i; i < data_h_i+4; i=i+1) begin
        //data_h[i] = {2'b00,pkt_crc[8*crc_i+:8]};
        data_h.push_back({2'b00,pkt_crc[8*crc_i+:8]});
        crc_i = crc_i - 1;
     end
     data_h_i = data_h_i + 4;
  end

//  $display("DEBUG Footer CRC = %0x", pkt_crc);

  // push lane stuff
  for (i = data_h_i; i < data_h_i+lane_stuff_len; i=i+1) begin
     //data_h[i] = 0;
     data_h.push_back(0);
  end
/*
  // add pad code
  if (pad_en && pad_pkt_end) begin
     insert_pad_end(pad_e_b2b);
  end
*/
  // push end code
  data_h_i = data_h_i + lane_stuff_len;
  for (j = 0; j < 4; j=j+1) begin
     for (i = data_h_i; i < data_h_i + LANE_WIDTH; i=i+1) begin
         data_h.push_back({2'b01,end_code[j]});
     end
     data_h_i = data_h_i + LANE_WIDTH;
  end

  // push deskew code
  for (j = 0; j < 4; j=j+1) begin
     for (i = data_h_i; i < data_h_i + LANE_WIDTH; i=i+1) begin
         if (j==0) begin
            data_h.push_back({2'b01,deskew_code[j]});
         end else
         begin
            data_h.push_back({2'b00,deskew_code[j]});
         end
     end
     data_h_i = data_h_i + LANE_WIDTH;
  end

  case (BAUD_GRADE)
    1 : begin bytes_per_cycle = 1; end
    2 : begin bytes_per_cycle = 2; end
    3 : begin bytes_per_cycle = 4; end
  endcase

  // push idle code
  for (j = 0; j < 4; j=j+1) begin
     for (i = data_h_i; i < data_h_i + LANE_WIDTH; i=i+1) begin
         data_h.push_back({2'b00,idle_code[j]});
     end
     data_h_i = data_h_i + LANE_WIDTH;
  end

  // compensate
  for (i = 0; i < data_h_i%(LANE_WIDTH*bytes_per_cycle); i++) begin
      for (j = 0; j < LANE_WIDTH; j = j + 1) begin
        data_h.push_back({2'b00,idle_code[0]});
      end
      data_h_i = data_h_i + LANE_WIDTH;
  end
  //$display("[%0t] DEBUG data_h_i = %0d", $time, data_h_i);
end
endtask

task drive_packed_data();
  integer total_bytes;
  integer bytes_per_lane;
  integer bytes_per_cycle;
  integer data_h_i;
  integer pyld_cnt;
  integer insert_pad;
  integer total_pads;
  reg     pad_code_en;

begin
  pyld_cnt    = pyld_len + pyld_stuff_len + lane_stuff_len;
  pyld_cnt    = (crc_en == 1) ? (pyld_cnt + 4) : pyld_cnt;
//  pyld_cnt    = pyld_cnt - 4; // for inserting pad code before end code
  total_bytes = pyld_len + pyld_stuff_len + lane_stuff_len + (LANE_WIDTH*12); // pyld + END + DESKEW + IDLE codes
  total_bytes = (crc_en == 1) ? (total_bytes + 4) : total_bytes;

  // add pad codes
  total_bytes = total_bytes + LANE_WIDTH*4*pad_cnt; // pad_code_idx.size();

  bytes_per_lane = total_bytes/LANE_WIDTH;

  case (BAUD_GRADE)
    1 : begin bytes_per_cycle = 1; end
    2 : begin bytes_per_cycle = 2; end
    3 : begin bytes_per_cycle = 4; end
  endcase

  pyld_cnt = pyld_cnt - (LANE_WIDTH*bytes_per_cycle); // for inserting pad code before end code
  pyld_cnt = 0;

  data_h_i = 0; //clear data index
  data_h_i = data_h_i + byte_in_hdr;
  for (k = 0; k < total_bytes; k = k + (LANE_WIDTH*bytes_per_cycle)) begin
     for (j = 0; j < bytes_per_cycle; j=j+1) begin
        drv_status = "PACKET_DATA";
        for (i = 0; i < LANE_WIDTH; i=i+1) begin
             if (data_h[data_h_i][8:8] == 1) begin
                drv_status = "K_CODE";
             end else
             begin
                drv_status = "PACKET_DATA";
             end
             datain[i][10*j+:10] = data_h[data_h_i];
             pyld_cnt++;
             data_h_i = data_h_i + 1;
        end
     end
     wait_delay();
  end

  // clear pad_cnt
  pad_cnt = 0;
end  
endtask

task gen_data(input integer bus_width, input integer pix_len);
  integer byte_index;
  reg [7:0] temp_byte, temp_byte1, temp_byte2;
  byte_index = 0;

  case (bus_width)
     8 : begin
           for (i = 0; i < pix_len; i=i+1) begin
              if (line_valid) begin
              data8_h[i] = $random;
              end else begin
              data8_h[i] = 0;
              end
              exp_data.push_back(data8_h[i]);
           end           
           for (i = 0; i < pix_len; i=i+1) begin
              pkt_crc = newCRC32_D8(data8_h[i],pkt_crc);
              data_h.push_back({2'b00,data8_h[i]});
           end
         end
    10 : begin
           for (i = 0; i < pix_len; i=i+1) begin
              if (line_valid) begin
              data10_h[i] = $random;
              end else begin
              data10_h[i] = 0;
              end
              exp_data.push_back(data10_h[i]);
           end
           // convert raw10 to byte
           for (i = 0; i < pix_len; i=i+1) begin
              pkt_crc = newCRC32_D8(data10_h[i][9:2], pkt_crc);
              data_h.push_back({2'b00,data10_h[i][9:2]});
              if (i[1:0] == 0) begin temp_byte[7:6] = data10_h[i][1:0]; end else
              if (i[1:0] == 1) begin temp_byte[5:4] = data10_h[i][1:0]; end else
              if (i[1:0] == 2) begin temp_byte[3:2] = data10_h[i][1:0]; end else
              if (i[1:0] == 3) begin temp_byte[1:0] = data10_h[i][1:0]; 
                                  pkt_crc = newCRC32_D8(temp_byte, pkt_crc);
                                  data_h.push_back({2'b00,temp_byte});
                            end
           end
         end
    12 : begin 
           $display("[%0t] Generated RAW12 Data ", $time);
           for (i = 0; i < pix_len; i=i+1) begin
              if (line_valid) begin
              data12_h[i] = $random;
              end else begin
              data12_h[i] = 0;
              end
              exp_data.push_back(data12_h[i]);
           end
           // convert raw12 to byte
           for (i = 0; i < pix_len; i=i+1) begin
              pkt_crc = newCRC32_D8(data12_h[i][11:4], pkt_crc);
              data_h.push_back({2'b00,data12_h[i][11:4]});
              if (i[0:0] == 0) begin temp_byte[7:4] = data12_h[i][3:0];
                            end else
              if (i[0:0] == 1) begin temp_byte[3:0] = data12_h[i][3:0];
                                  pkt_crc = newCRC32_D8(temp_byte, pkt_crc);
                                  data_h.push_back({2'b00,temp_byte});
                            end
           end
         end
    14 : begin 
           for (i = 0; i < pix_len; i=i+1) begin
              if (line_valid) begin
              data14_h[i] = $random;
              end else begin
              data14_h[i] = 0;
              end
              exp_data.push_back(data14_h[i]);
           end
           // convert raw14 to byte
           for (i = 0; i < pix_len; i=i+1) begin
              pkt_crc = newCRC32_D8(data14_h[i][13:6], pkt_crc);
              data_h.push_back({2'b00,data14_h[i][13:6]});
              if (i[1:0] == 0) begin temp_byte[7:2]  = data14_h[i][5:0]; end else
              if (i[1:0] == 1) begin temp_byte[1:0]  = data14_h[i][5:4]; 
                                     temp_byte1[7:4] = data14_h[i][3:0]; end else
              if (i[1:0] == 2) begin temp_byte1[3:0] = data14_h[i][5:2];
                                     temp_byte2[7:6] = data14_h[i][1:0]; end else
              if (i[1:0] == 3) begin temp_byte2[5:0] = data14_h[i][5:0]; 
                                  pkt_crc = newCRC32_D8(temp_byte, pkt_crc);
                                  data_h.push_back({2'b00,temp_byte});
                                  pkt_crc = newCRC32_D8(temp_byte1, pkt_crc);
                                  data_h.push_back({2'b00,temp_byte1});
                                  pkt_crc = newCRC32_D8(temp_byte2, pkt_crc);
                                  data_h.push_back({2'b00,temp_byte2});
                                  end
              
            end
         end
    16 : begin 
           for (i = 0; i < pix_len; i=i+1) begin
              if (line_valid) begin
              data16_h[i] = $random;
              end else begin
              data16_h[i] = 0;
              end
              exp_data.push_back(data16_h[i]);
           end
           // convert raw16 to byte
           for (i = 0; i < pix_len; i=i+1) begin
              pkt_crc = newCRC32_D8(data16_h[i][15:8], pkt_crc);
              data_h.push_back({2'b00,data16_h[i][15:8]});
              pkt_crc = newCRC32_D8(data16_h[i][7:0], pkt_crc);
              data_h.push_back({2'b00,data16_h[i][7:0]});
           end
         end
    default :
         begin
            $error("Invalid data bus width");
         end
  endcase
endtask

//task insert_pad_code(input integer idx)
//   pad_code_idx.push_back(idx);
//endtask

task wait_delay();
begin
  @ (posedge refclkp_i);
end
endtask

task gen_pad_settings();
  // number of pad codes in packet
  // consecutive pad codes
  // after header
  // after packet
  integer gen_pad_b2b;

  if (PAD_RAND == 1) begin
     pad_s_b2b = $urandom_range(3,1);
     pad_m_b2b = $urandom_range(3,1);
     pad_e_b2b = $urandom_range(3,1);
     pad_m_cnt = $urandom_range(5,2);
   
     pad_pkt_start = $random;
     pad_pkt_end   = $random;
  end else
  begin
     pad_s_b2b = PAD_S_B2B;
     pad_m_b2b = PAD_M_B2B;
     pad_e_b2b = PAD_E_B2B;
     pad_m_cnt = PAD_M_CNT;

     pad_pkt_start = PAD_S_EN;
     pad_pkt_end   = PAD_E_EN;
  end

  $display("[%0t] Pad Settings", $time);
  $display("pad_mid       = %0d", pad_m_cnt);
  $display("pad_pkt_start = %0d", pad_pkt_start);
  $display("pad_pkt_end   = %0d", pad_pkt_end  );

endtask

task drive_fixed_low(input integer iter);
begin
   drv_status = "FIXED_LOW";
   slvsec_model.lane_mode(1); //drive fixed_low
   repeat (iter) begin
	 wait_delay();
   end
end
endtask

task drive_sync(input integer iter);
begin
   drv_status = "SYNC_PERIOD";
   slvsec_model.lane_mode(2); // switch to data mode

   repeat (iter) begin
      drive_code(sync_code, 4'b0001);
   end
end
endtask

task drive_deskew(input integer iter, input integer intrvl);
begin
   repeat (iter) begin
      drv_status = "IDLE_PERIOD";
   
      repeat (intrvl) begin
         drive_code(idle_code, 4'b0000);
      end
   
      drv_status = "DESKEW_PERIOD";
      drive_code(deskew_code, 4'b0001);
   end
end
endtask

task drive_idle(input integer iter);
begin
   drv_status = "IDLE_PERIOD";
   repeat (iter) begin
      drive_code(idle_code, 4'b0000);
   end
end
endtask

task drive_start();
begin
  drv_status = "START_CODE";
  case ({BAUD_GRADE,OFFSET})
   {32'd3,32'd1}, {32'd2,32'd1}: begin
        drive_code({start_code[2],start_code[1],start_code[0],8'h0}, 4'b1110);
   end
   {32'd3,32'd2}: begin
        drive_code({start_code[1],start_code[0],16'h0}, 4'b1100);
   end
   {32'd3,32'd3}: begin
        drive_code({start_code[0],24'h0}, 4'b1000);
   end
   default: begin
        drive_code(start_code, 4'b1111);
   end
  endcase
end
endtask

task drive_end();
begin
   drv_status = "END_CODE";
   drive_code(end_code,4'b1111);
end
endtask

task drive_pad();
begin
   drv_status = "PAD_CODE";
   drive_code(pad_code,4'b1111);
end
endtask

task drive_code(input reg [3:0] [7:0] code , input reg [3:0] k_code); 
begin
   case (BAUD_GRADE)
      1 : begin 
            for (j = 0; j < 4; j=j+1) begin               // code
               for (i = 0; i < LANE_WIDTH; i=i+1) begin   // lane
                  datain[i][9:0] = {k_code[j+:1], code[j]};
               end
               wait_delay();
            end
          end
      2 : begin
            for (i = 0; i < LANE_WIDTH; i=i+1) begin     // lane
               datain[i][9:0]   = {k_code[0:0], code[0]};
               datain[i][19:10] = {k_code[1:1], code[1]};
            end
            wait_delay();
            for (i = 0; i < LANE_WIDTH; i=i+1) begin     // lane
               datain[i][9:0]   = {k_code[2:2], code[2]};
               datain[i][19:10] = {k_code[3:3], code[3]};
							
            end
            wait_delay();
          end
      3 : begin
            for (j = 0; j < 4; j=j+1) begin
               for (i = 0; i < LANE_WIDTH; i=i+1) begin
                 datain[i][10*j+:10] = {k_code[j+:1], code[j]};
               end
            end
            wait_delay();
          end
   endcase
end
endtask


task gen_pkt_header();
begin
  if (line_number == (total_lines)) begin
     line_number = 1;
  end else
  begin
     line_number = line_number + 1;
  end

  if (line_number == 1) begin
     frame_start = 1;
     frame_valid = 1;
  end else
  begin
     frame_start = 0;
  end

  if (line_number == (total_lines)) begin
     frame_end = 1;
     frame_valid = 0;
  end else
  begin
     frame_end = 0;
  end

  if (line_number > v_back_porch && line_number <= (v_back_porch + actv_lines)) begin
     line_valid = 1;
  end else
  begin
     line_valid = 0;
  end

  pkt_header[7][7:7] = frame_start;
  pkt_header[7][6:6] = frame_end;
  pkt_header[7][5:5] = line_valid;
  pkt_header[7][4:0] = line_number[12:8];

  pkt_header[6] = line_number[7:0];

  data_id  = $random;
  pkt_header[5][7:7] = ebd_line;
  pkt_header[5][6:3] = data_id;
  pkt_header[5][2:0] = hdr_info_type;

  if (hdr_info_type == 3'b000) begin
       pkt_header[4] = 8'h00;
       pkt_header[3] = 8'h00;
       pkt_header[2] = 8'h00;
  end else
  if (hdr_info_type == 3'b001) begin
       pkt_header[4] = 8'h00;
       pkt_header[3] = line_length[15:8];
       pkt_header[2][7:2] = line_length[7:2];
       pkt_header[2][1:0] = 2'b00;
  end

  cur_crc = 16'h00;
  crc     = 16'h00;
  pkt_hdr_crc = 16'h00;
  for (i = 0; i < 6; i=i+1) begin
     pkt_hdr_crc = newCRC16_D8(pkt_header[7-i], pkt_hdr_crc);
  end

  pkt_header[1] = pkt_hdr_crc[15:8]; // CRC
  pkt_header[0] = pkt_hdr_crc[7:0];  // CRC

  $display("\n===========================================");
  $display("%0t Packet Header Information", $realtime);
  $display("===========================================");
  $display("Frame start = %0b", frame_start);
  $display("Frame end   = %0b", frame_end);
  $display("Line number = %0d", line_number);
  $display("Line valid  = %0b", line_valid);
  $display("EBD line    = %0b", ebd_line);
  $display("Data ID     = %4b", data_id);
  $display("Header Info Type = %3b", hdr_info_type);
  $display("Line length = %0d", line_length);
  $display("Header CRC  = %0x", pkt_hdr_crc);
  $display("===========================================\n");

//  if (line_number == (total_lines)) begin
     // reset line number for next frame
//     line_number = 0;
//  end

  // sample output data if line_valid
  if (line_valid) begin
//     $display("[%0t] DEBUG line_valid entering sample_actual_data", $time);
     fork
        begin sample_actual_data(); end
        begin                       end 
     join_any
//     $display("[%0t] DEBUG line_valid exiting fork for sample_actual_data", $time);
  end

  fork
     begin #1; check_fs()          ; end
     begin #1; check_fe()          ; end
     begin #1; check_fv()          ; end
     begin #1; check_hdr_crc()     ; end
     begin #1; check_hdr_type()    ; end
     begin #1; check_line_length() ; end
     begin #1; check_line_num()    ; end
     begin #1; check_data_id()     ; end
     begin #1; check_ebd_en()      ; end
     begin 
       if (check_fs_done == 0) begin
          $error("[%0t] Starting new fs check without completing previous check", $time);
          err_cnt++;
       end
       if (check_fe_done == 0) begin
          $error("[%0t] Starting new fe check without completing previous check", $time);
          err_cnt++;
       end
       if (check_fv_done == 0) begin
          $error("[%0t] Starting new fv check without completing previous check", $time);
          err_cnt++;
       end
       if (check_hdr_crc_done == 0) begin
          $error("[%0t] Starting new hdr_crc check without completing previous check", $time);
          err_cnt++;
       end
       if (check_hdr_type_done == 0) begin
          $error("[%0t] Starting new hdr_type check without completing previous check", $time);
          err_cnt++;
       end
       if (check_line_length_done == 0) begin
          $error("[%0t] Starting new line_length check without completing previous check", $time);
          err_cnt++;
       end
       if (check_line_num_done == 0) begin
          $error("[%0t] Starting new line_num check without completing previous check", $time);
          err_cnt++;
       end
       if (check_data_id_done == 0) begin
          $error("[%0t] Starting new data_id check without completing previous check", $time);
          err_cnt++;
       end
       if (check_ebd_en_done == 0) begin
          $error("[%0t] Starting new ebd_en check without completing previous check", $time);
          err_cnt++;
       end
     end
  join_any
  
end
endtask


task drive_pkt_header();
begin
  drv_status = "PACKET_HEADER";


  // reset pkt_header
  pkt_crc = 0;
  
  // generate few data for cases where data is driven together with packet
  // header
  data_h.delete();
  exp_data.delete();
  gen_data(BUS_WIDTH, 24); // 
  if (BAUD_GRADE == 1 && LANE_WIDTH == 1) begin drv_pkt_hdr_baud1_lane1(); end else
  if (BAUD_GRADE == 1 && LANE_WIDTH == 2) begin drv_pkt_hdr_baud1_lane2(); end else
  if (BAUD_GRADE == 1 && LANE_WIDTH == 4) begin drv_pkt_hdr_baud1_lane4(); end else
  if (BAUD_GRADE == 1 && LANE_WIDTH == 6) begin drv_pkt_hdr_baud1_lane6(); end else
  if (BAUD_GRADE == 1 && LANE_WIDTH == 8) begin drv_pkt_hdr_baud1_lane8(); end else
  if (BAUD_GRADE == 2 && LANE_WIDTH == 1) begin drv_pkt_hdr_baud2_lane1(); end else
  if (BAUD_GRADE == 2 && LANE_WIDTH == 2) begin drv_pkt_hdr_baud2_lane2(); end else
  if (BAUD_GRADE == 2 && LANE_WIDTH == 4) begin drv_pkt_hdr_baud2_lane4(); end else
  if (BAUD_GRADE == 2 && LANE_WIDTH == 6) begin drv_pkt_hdr_baud2_lane6(); end else
  if (BAUD_GRADE == 2 && LANE_WIDTH == 8) begin drv_pkt_hdr_baud2_lane8(); end else
  if (BAUD_GRADE == 3 && LANE_WIDTH == 1) begin drv_pkt_hdr_baud3_lane1(); end else
  if (BAUD_GRADE == 3 && LANE_WIDTH == 2) begin drv_pkt_hdr_baud3_lane2(); end else
  if (BAUD_GRADE == 3 && LANE_WIDTH == 4) begin drv_pkt_hdr_baud3_lane4(); end else
  if (BAUD_GRADE == 3 && LANE_WIDTH == 6) begin drv_pkt_hdr_baud3_lane6(); end else
  if (BAUD_GRADE == 3 && LANE_WIDTH == 8) begin drv_pkt_hdr_baud3_lane8(); end 
end
endtask

// header tasks start
task drv_pkt_hdr_baud1_lane1();
begin
   repeat (3) begin
      //@ (posedge refclkp_i);
      for (i = 0; i < 8; i=i+1) begin
         datain[0][9:0]   = {2'b00, pkt_header[7-i]};
         wait_delay();
      end
   end
end
endtask

task drv_pkt_hdr_baud1_lane2();
begin
   repeat (3) begin
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b00, pkt_header[6]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[5]};
      datain[1][9:0]   = {2'b00, pkt_header[4]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b00, pkt_header[2]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[1]};
      datain[1][9:0]   = {2'b00, pkt_header[0]};
      wait_delay();
   end
end
endtask

task drv_pkt_hdr_baud1_lane4();
begin
   repeat (3) begin
      for (i = 0; i < 4; i=i+1) begin
         datain[i][9:0]   = {2'b00, pkt_header[7-i]};
      end
      wait_delay();
      for (i = 0; i < 4; i=i+1) begin
         datain[i][9:0]   = {2'b00, pkt_header[3-i]};
      end
      wait_delay();
   end
end
endtask

task drv_pkt_hdr_baud1_lane6();
begin
   for (i = 0; i < 6; i=i+1) begin
      datain[i][9:0]   = {2'b00, pkt_header[7-i]};
   end
   wait_delay();
   datain[0][9:0]   = {2'b00, pkt_header[1]};
   datain[1][9:0]   = {2'b00, pkt_header[0]};
   for (i = 0; i < 4; i=i+1) begin
      datain[i+2][9:0]   = {2'b00, pkt_header[7-i]};
   end
   wait_delay();
   for (i = 0; i < 4; i=i+1) begin
      datain[i][9:0]   = {2'b00, pkt_header[3-i]};
   end
   datain[4][9:0]   = {2'b00, pkt_header[7]};
   datain[5][9:0]   = {2'b00, pkt_header[6]};
   wait_delay();
   for (i = 0; i < 6; i=i+1) begin
      datain[i][9:0]   = {2'b00, pkt_header[7-i]};
   end
   for (i = 0; i < 6; i=i+1) begin
      datain[i][9:0]   = {2'b00, pkt_header[5-i]};
   end
   wait_delay();
end
endtask

task drv_pkt_hdr_baud1_lane8();
begin
   repeat (3) begin
      for (i = 0; i < 8; i=i+1) begin
         datain[i][9:0]   = {2'b00, pkt_header[7-i]};
      end
      wait_delay();
   end
end
endtask

task drv_pkt_hdr_baud2_lane1();
begin
   if (OFFSET == 1) begin
      datain[0][9:0]   = {2'b01, start_code[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[6]};
      datain[0][19:10] = {2'b00, pkt_header[5]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[4]};
      datain[0][19:10] = {2'b00, pkt_header[3]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[2]};
      datain[0][19:10] = {2'b00, pkt_header[1]};
      wait_delay();

      repeat (2) begin
        datain[0][9:0]   = {2'b00, pkt_header[0]};
        datain[0][19:10] = {2'b00, pkt_header[7]};
        wait_delay();
        datain[0][9:0]   = {2'b00, pkt_header[6]};
        datain[0][19:10] = {2'b00, pkt_header[5]};
        wait_delay();
        datain[0][9:0]   = {2'b00, pkt_header[4]};
        datain[0][19:10] = {2'b00, pkt_header[3]};
        wait_delay();
        datain[0][9:0]   = {2'b00, pkt_header[2]};
        datain[0][19:10] = {2'b00, pkt_header[1]};
        wait_delay();
      end

     if (pad_en && pad_pkt_start) begin
        insert_pad_start(pad_s_b2b);
     end

     datain[0][9:0]   = {2'b00, pkt_header[0]};
     datain[0][19:10] = data_h[0];


     wait_delay();
     byte_in_hdr = 1;
   end else
   begin
   repeat (3) begin
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[0][19:10] = {2'b00, pkt_header[6]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[5]};
      datain[0][19:10] = {2'b00, pkt_header[4]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[0][19:10] = {2'b00, pkt_header[2]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[1]};
      datain[0][19:10] = {2'b00, pkt_header[0]};
      wait_delay();
   end
   end
end
endtask

task drv_pkt_hdr_baud2_lane2();
begin
   if (OFFSET == 1) begin
      datain[0][9:0]   = {2'b01, start_code[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b01, start_code[3]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[5]};
      datain[0][19:10] = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b00, pkt_header[4]};
      datain[1][19:10] = {2'b00, pkt_header[2]};
      wait_delay();
      
      repeat (2) begin
      datain[0][9:0]   = {2'b00, pkt_header[1]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b00, pkt_header[0]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[5]};
      datain[0][19:10] = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b00, pkt_header[4]};
      datain[1][19:10] = {2'b00, pkt_header[2]};
      wait_delay();
      end

      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end

      datain[0][9:0]   = {2'b00, pkt_header[1]};
      datain[0][19:10] = data_h[0];
      datain[1][9:0]   = {2'b00, pkt_header[0]};
      datain[1][19:10] = data_h[1];
      wait_delay();
      byte_in_hdr = 2;
      
   end else
   begin
   repeat (3) begin
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[0][19:10] = {2'b00, pkt_header[5]};
      datain[1][9:0]   = {2'b00, pkt_header[6]};
      datain[1][19:10] = {2'b00, pkt_header[4]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[0][19:10] = {2'b00, pkt_header[1]};
      datain[1][9:0]   = {2'b00, pkt_header[2]};
      datain[1][19:10] = {2'b00, pkt_header[0]};
      wait_delay();
   end
   end
end
endtask

task drv_pkt_hdr_baud2_lane4();
begin
    if (OFFSET == 1) begin
      datain[0][9:0]   = {2'b01, start_code[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b01, start_code[3]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b01, start_code[3]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b01, start_code[3]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      wait_delay();
      repeat (2) begin
      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b00, pkt_header[2]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b00, pkt_header[1]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b00, pkt_header[0]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      wait_delay();
      end

      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end

      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b00, pkt_header[2]};
      datain[2][9:0]   = {2'b00, pkt_header[1]};
      datain[3][9:0]   = {2'b00, pkt_header[0]};

      for (i = 0; i < 4; i=i+1) begin
         datain[i][19:10] = data_h[i];
      end
      
      wait_delay();
      byte_in_hdr = 4;

    end else
    begin
    repeat (3) begin
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[0][19:10] = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b00, pkt_header[6]};
      datain[1][19:10] = {2'b00, pkt_header[2]};
      datain[2][9:0]   = {2'b00, pkt_header[5]};
      datain[2][19:10] = {2'b00, pkt_header[1]};
      datain[3][9:0]   = {2'b00, pkt_header[4]};
      datain[3][19:10] = {2'b00, pkt_header[0]};
      wait_delay();
    end
    end
end
endtask

task drv_pkt_hdr_baud2_lane6();
begin
      if (OFFSET == 1) begin
      datain[0][9:0]   = {2'b01, start_code[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b01, start_code[3]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b01, start_code[3]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b01, start_code[3]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      datain[4][9:0]   = {2'b01, start_code[3]};
      datain[4][19:10] = {2'b00, pkt_header[3]};
      datain[5][9:0]   = {2'b01, start_code[3]};
      datain[5][19:10] = {2'b00, pkt_header[2]};
      wait_delay();
      
      datain[0][9:0]   = {2'b00, pkt_header[1]};
      datain[0][19:10] = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b00, pkt_header[0]};
      datain[1][19:10] = {2'b00, pkt_header[2]};
      datain[2][9:0]   = {2'b00, pkt_header[7]};
      datain[2][19:10] = {2'b00, pkt_header[1]};
      datain[3][9:0]   = {2'b00, pkt_header[6]};
      datain[3][19:10] = {2'b00, pkt_header[0]};
      datain[4][9:0]   = {2'b00, pkt_header[5]};
      datain[4][19:10] = {2'b00, pkt_header[7]};
      datain[5][9:0]   = {2'b00, pkt_header[4]};
      datain[5][19:10] = {2'b00, pkt_header[6]};
      wait_delay();

      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end

      datain[0][9:0]   = {2'b00, pkt_header[5]};
      datain[1][9:0]   = {2'b00, pkt_header[4]};
      datain[2][9:0]   = {2'b00, pkt_header[3]};
      datain[3][9:0]   = {2'b00, pkt_header[2]};
      datain[4][9:0]   = {2'b00, pkt_header[1]};
      datain[5][9:0]   = {2'b00, pkt_header[0]};

      for (i = 0; i < 6; i=i+1) begin
         datain[i][19:10] = data_h[i];
      end

      wait_delay();
      byte_in_hdr = 6;

      end else
      begin
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[0][19:10] = {2'b00, pkt_header[1]};
      datain[1][9:0]   = {2'b00, pkt_header[6]};
      datain[1][19:10] = {2'b00, pkt_header[0]};
      datain[2][9:0]   = {2'b00, pkt_header[5]};
      datain[2][19:10] = {2'b00, pkt_header[7]};
      datain[3][9:0]   = {2'b00, pkt_header[4]};
      datain[3][19:10] = {2'b00, pkt_header[6]};
      datain[4][9:0]   = {2'b00, pkt_header[3]};
      datain[4][19:10] = {2'b00, pkt_header[5]};
      datain[5][9:0]   = {2'b00, pkt_header[2]};
      datain[5][19:10] = {2'b00, pkt_header[4]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[0][19:10] = {2'b00, pkt_header[5]};
      datain[1][9:0]   = {2'b00, pkt_header[2]};
      datain[1][19:10] = {2'b00, pkt_header[4]};
      datain[2][9:0]   = {2'b00, pkt_header[1]};
      datain[2][19:10] = {2'b00, pkt_header[3]};
      datain[3][9:0]   = {2'b00, pkt_header[0]};
      datain[3][19:10] = {2'b00, pkt_header[2]};
      datain[4][9:0]   = {2'b00, pkt_header[7]};
      datain[4][19:10] = {2'b00, pkt_header[1]};
      datain[5][9:0]   = {2'b00, pkt_header[6]};
      datain[5][19:10] = {2'b00, pkt_header[0]};
      wait_delay();
      end
end
endtask

task drv_pkt_hdr_baud2_lane8();
      reg [9:0] rand_data;
begin
      if (OFFSET == 1) begin
      datain[0][9:0]   = {2'b01, start_code[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b01, start_code[3]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b01, start_code[3]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b01, start_code[3]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      datain[4][9:0]   = {2'b01, start_code[3]};
      datain[4][19:10] = {2'b00, pkt_header[3]};
      datain[5][9:0]   = {2'b01, start_code[3]};
      datain[5][19:10] = {2'b00, pkt_header[2]};
      datain[6][9:0]   = {2'b01, start_code[3]};
      datain[6][19:10] = {2'b00, pkt_header[1]};
      datain[7][9:0]   = {2'b01, start_code[3]};
      datain[7][19:10] = {2'b00, pkt_header[0]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b00, pkt_header[6]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b00, pkt_header[5]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b00, pkt_header[4]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      datain[4][9:0]   = {2'b00, pkt_header[3]};
      datain[4][19:10] = {2'b00, pkt_header[3]};
      datain[5][9:0]   = {2'b00, pkt_header[2]};
      datain[5][19:10] = {2'b00, pkt_header[2]};
      datain[6][9:0]   = {2'b00, pkt_header[1]};
      datain[6][19:10] = {2'b00, pkt_header[1]};
      datain[7][9:0]   = {2'b00, pkt_header[0]};
      datain[7][19:10] = {2'b00, pkt_header[0]};
      wait_delay();

      end else
      begin
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b00, pkt_header[6]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b00, pkt_header[5]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b00, pkt_header[4]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      datain[4][9:0]   = {2'b00, pkt_header[3]};
      datain[4][19:10] = {2'b00, pkt_header[3]};
      datain[5][9:0]   = {2'b00, pkt_header[2]};
      datain[5][19:10] = {2'b00, pkt_header[2]};
      datain[6][9:0]   = {2'b00, pkt_header[1]};
      datain[6][19:10] = {2'b00, pkt_header[1]};
      datain[7][9:0]   = {2'b00, pkt_header[0]};
      datain[7][19:10] = {2'b00, pkt_header[0]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b00, pkt_header[4]};
      datain[4][9:0]   = {2'b00, pkt_header[3]};
      datain[5][9:0]   = {2'b00, pkt_header[2]};
      datain[6][9:0]   = {2'b00, pkt_header[1]};
      datain[7][9:0]   = {2'b00, pkt_header[0]};

      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end
   
      for (i = 0; i < 8; i=i+1) begin
         datain[i][19:10] = data_h[i];
      end

      wait_delay();
      byte_in_hdr = 8;
      end
end
endtask

task drv_pkt_hdr_baud3_lane1();
begin
   if (OFFSET == 1) begin
      datain[0][9:0]   = {2'b01, start_code[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[0][29:20] = {2'b00, pkt_header[6]};
      datain[0][39:30] = {2'b00, pkt_header[5]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[4]};
      datain[0][19:10] = {2'b00, pkt_header[3]};
      datain[0][29:20] = {2'b00, pkt_header[2]};
      datain[0][39:30] = {2'b00, pkt_header[1]};
      wait_delay();
      repeat (2) begin
      datain[0][9:0]   = {2'b00, pkt_header[0]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[0][29:20] = {2'b00, pkt_header[6]};
      datain[0][39:30] = {2'b00, pkt_header[5]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[4]};
      datain[0][19:10] = {2'b00, pkt_header[3]};
      datain[0][29:20] = {2'b00, pkt_header[2]};
      datain[0][39:30] = {2'b00, pkt_header[1]};
      wait_delay();
      end

      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end

      datain[0][9:0]   = {2'b00, pkt_header[0]};
	  for (j = 0; j < 3; j=j+1) begin
         for (i = 0; i < 1; i=i+1) begin
           datain[i][10*(1+j)+:10] = data_h[i+(1*j)];
         end
      end
	/*
      for (i = 0; i < 3; i=i+1) begin
         datain[i][19:10] = data_h[i];
      end
	*/
      wait_delay();
      byte_in_hdr = 3;
   end else
   if (OFFSET == 2) begin
      datain[0][9:0]   = {2'b01, start_code[2]};
      datain[0][19:10] = {2'b01, start_code[3]};
      datain[0][29:20] = {2'b00, pkt_header[7]};
      datain[0][39:30] = {2'b00, pkt_header[6]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[5]};
      datain[0][19:10] = {2'b00, pkt_header[4]};
      datain[0][29:20] = {2'b00, pkt_header[3]};
      datain[0][39:30] = {2'b00, pkt_header[2]};
      wait_delay();

      repeat (2) begin
      datain[0][9:0]   = {2'b00, pkt_header[1]};
      datain[0][19:10] = {2'b00, pkt_header[0]};
      datain[0][29:20] = {2'b00, pkt_header[7]};
      datain[0][39:30] = {2'b00, pkt_header[6]};
      wait_delay(); 
      datain[0][9:0]   = {2'b00, pkt_header[5]};
      datain[0][19:10] = {2'b00, pkt_header[4]};
      datain[0][29:20] = {2'b00, pkt_header[3]};
      datain[0][39:30] = {2'b00, pkt_header[2]};
	  wait_delay();
      end
      
      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end

      datain[0][9:0]   = {2'b00, pkt_header[1]};
      datain[0][19:10] = {2'b00, pkt_header[0]};
	  for (j = 0; j < 2; j=j+1) begin
         for (i = 0; i < 1; i=i+1) begin
           datain[i][10*(2+j)+:10] = data_h[i+(1*j)];
         end
      end
	  /*
      datain[0][29:20] = data_h[0];
      datain[0][39:30] = data_h[1];
      */
	  
      wait_delay();
      byte_in_hdr = 2;
   end else
   if (OFFSET == 3) begin
      datain[0][9:0]   = {2'b01, start_code[1]};
      datain[0][19:10] = {2'b01, start_code[2]};
      datain[0][29:20] = {2'b01, start_code[3]};
      datain[0][39:30] = {2'b00, pkt_header[7]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[6]};
      datain[0][19:10] = {2'b00, pkt_header[5]};
      datain[0][29:20] = {2'b00, pkt_header[4]};
      datain[0][39:30] = {2'b00, pkt_header[3]};
      wait_delay();
      repeat (2) begin
      datain[0][9:0]   = {2'b00, pkt_header[2]};
      datain[0][19:10] = {2'b00, pkt_header[1]};
      datain[0][29:20] = {2'b00, pkt_header[0]};
      datain[0][39:30] = {2'b00, pkt_header[7]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[6]};
      datain[0][19:10] = {2'b00, pkt_header[5]};
      datain[0][29:20] = {2'b00, pkt_header[4]};
      datain[0][39:30] = {2'b00, pkt_header[3]};
      wait_delay();
      end

      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end

      datain[0][9:0]   = {2'b00, pkt_header[2]};
      datain[0][19:10] = {2'b00, pkt_header[1]};
      datain[0][29:20] = {2'b00, pkt_header[0]};
      datain[0][39:30] = data_h[0];

      wait_delay();
      byte_in_hdr = 1;
   end else
   begin
   repeat (3) begin
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[0][19:10] = {2'b00, pkt_header[6]};
      datain[0][29:20] = {2'b00, pkt_header[5]};
      datain[0][39:30] = {2'b00, pkt_header[4]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[0][19:10] = {2'b00, pkt_header[2]};
      datain[0][29:20] = {2'b00, pkt_header[1]};
      datain[0][39:30] = {2'b00, pkt_header[0]};
      wait_delay();
   end
   end
end
endtask

task drv_pkt_hdr_baud3_lane2();
begin
   if (OFFSET == 1) begin
      datain[0][9:0]   = {2'b01, start_code[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[0][29:20] = {2'b00, pkt_header[5]};
      datain[0][39:30] = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b01, start_code[3]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[1][29:20] = {2'b00, pkt_header[4]};
      datain[1][39:30] = {2'b00, pkt_header[2]};
      wait_delay();

      repeat (2) begin
      datain[0][9:0]   = {2'b00, pkt_header[1]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[0][29:20] = {2'b00, pkt_header[5]};
      datain[0][39:30] = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b00, pkt_header[0]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[1][29:20] = {2'b00, pkt_header[4]};
      datain[1][39:30] = {2'b00, pkt_header[2]};
      wait_delay();
	  end

      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end
      
      datain[0][9:0]   = {2'b00, pkt_header[1]};
      datain[0][19:10] = data_h[0];
      datain[0][29:20] = data_h[2];
      datain[0][39:30] = data_h[4];
      datain[1][9:0]   = {2'b00, pkt_header[0]};
      datain[1][19:10] = data_h[1];
      datain[1][29:20] = data_h[3];
      datain[1][39:30] = data_h[5];
      wait_delay(); 
	  
      byte_in_hdr = 6;
   end else
   if (OFFSET == 2) begin
      datain[0][9:0]   = {2'b01, start_code[2]};
      datain[0][19:10] = {2'b01, start_code[3]};
      datain[0][29:20] = {2'b00, pkt_header[7]};
      datain[0][39:30] = {2'b00, pkt_header[5]};
      datain[1][9:0]   = {2'b01, start_code[2]};
      datain[1][19:10] = {2'b01, start_code[3]};
      datain[1][29:20] = {2'b00, pkt_header[6]};
      datain[1][39:30] = {2'b00, pkt_header[4]};
      wait_delay();
      
      repeat (2) begin 
      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[0][19:10] = {2'b00, pkt_header[1]};
      datain[0][29:20] = {2'b00, pkt_header[7]};
      datain[0][39:30] = {2'b00, pkt_header[5]};
      datain[1][9:0]   = {2'b00, pkt_header[2]};
      datain[1][19:10] = {2'b00, pkt_header[0]};
      datain[1][29:20] = {2'b00, pkt_header[6]};
      datain[1][39:30] = {2'b00, pkt_header[4]};
      wait_delay(); 
      end
         
      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end
      
      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[0][19:10] = {2'b00, pkt_header[1]};
      datain[0][29:20] = data_h[0];
      datain[0][39:30] = data_h[2];
      datain[1][9:0]   = {2'b00, pkt_header[2]};
      datain[1][19:10] = {2'b00, pkt_header[0]};
      datain[1][29:20] = data_h[1];
      datain[1][39:30] = data_h[3];
      wait_delay();    

      byte_in_hdr = 4;
   end else
   if (OFFSET == 3) begin
      datain[0][9:0]   = {2'b01, start_code[1]};
      datain[0][19:10] = {2'b01, start_code[2]};
      datain[0][29:20] = {2'b01, start_code[3]};
      datain[0][39:30] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b01, start_code[1]};
      datain[1][19:10] = {2'b01, start_code[2]};
      datain[1][29:20] = {2'b01, start_code[3]};
      datain[1][39:30] = {2'b00, pkt_header[6]};
      wait_delay();
      
      repeat (2) begin 
      datain[0][9:0]   = {2'b00, pkt_header[5]};
      datain[0][19:10] = {2'b00, pkt_header[3]};
      datain[0][29:20] = {2'b00, pkt_header[1]};
      datain[0][39:30] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b00, pkt_header[4]};
      datain[1][19:10] = {2'b00, pkt_header[2]};
      datain[1][29:20] = {2'b00, pkt_header[0]};
      datain[1][39:30] = {2'b00, pkt_header[6]};
      wait_delay();
      end

      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end

      datain[0][9:0]   = {2'b00, pkt_header[5]};
      datain[0][19:10] = {2'b00, pkt_header[3]};
      datain[0][29:20] = {2'b00, pkt_header[1]};
      datain[0][39:30] = data_h[0];
      datain[1][9:0]   = {2'b00, pkt_header[4]};
      datain[1][19:10] = {2'b00, pkt_header[2]};
      datain[1][29:20] = {2'b00, pkt_header[0]};
      datain[1][39:30] = data_h[1];
      wait_delay();
	  
      byte_in_hdr = 2;
   end else
   begin
   repeat (3) begin
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[0][19:10] = {2'b00, pkt_header[5]};
      datain[0][29:20] = {2'b00, pkt_header[3]};
      datain[0][39:30] = {2'b00, pkt_header[1]};
      datain[1][9:0]   = {2'b00, pkt_header[6]};
      datain[1][19:10] = {2'b00, pkt_header[4]};
      datain[1][29:20] = {2'b00, pkt_header[2]};
      datain[1][39:30] = {2'b00, pkt_header[0]};
      wait_delay();
   end
   end
end
endtask

task drv_pkt_hdr_baud3_lane4();
   reg [9:0] rand_data;
begin
   if (OFFSET == 1) begin
      datain[0][9:0]   = {2'b01, start_code[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[0][29:20] = {2'b00, pkt_header[3]};
      datain[0][39:30] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b01, start_code[3]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[1][29:20] = {2'b00, pkt_header[2]};
      datain[1][39:30] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b01, start_code[3]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[2][29:20] = {2'b00, pkt_header[1]};
      datain[2][39:30] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b01, start_code[3]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      datain[3][29:20] = {2'b00, pkt_header[0]};
      datain[3][39:30] = {2'b00, pkt_header[4]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[0][29:20] = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b00, pkt_header[2]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[1][29:20] = {2'b00, pkt_header[2]};
      datain[2][9:0]   = {2'b00, pkt_header[1]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[2][29:20] = {2'b00, pkt_header[1]};
      datain[3][9:0]   = {2'b00, pkt_header[0]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      datain[3][29:20] = {2'b00, pkt_header[0]};

      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end

	  for (j = 0; j < 1; j=j+1) begin
         for (i = 0; i < 4; i=i+1) begin
           datain[i][10*(3+j)+:10] = data_h[i+(4*j)];
         end
      end
      wait_delay();
      byte_in_hdr = 4;
   end else
   if (OFFSET == 2) begin
      datain[0][9:0]   = {2'b01, start_code[2]};
      datain[0][19:10] = {2'b01, start_code[3]};
      datain[0][29:20] = {2'b00, pkt_header[7]};
      datain[0][39:30] = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b01, start_code[2]};
      datain[1][19:10] = {2'b01, start_code[3]};
      datain[1][29:20] = {2'b00, pkt_header[6]};
      datain[1][39:30] = {2'b00, pkt_header[2]};
      datain[2][9:0]   = {2'b01, start_code[2]};
      datain[2][19:10] = {2'b01, start_code[3]};
      datain[2][29:20] = {2'b00, pkt_header[5]};
      datain[2][39:30] = {2'b00, pkt_header[1]};
      datain[3][9:0]   = {2'b01, start_code[2]};
      datain[3][19:10] = {2'b01, start_code[3]};
      datain[3][29:20] = {2'b00, pkt_header[4]};
      datain[3][39:30] = {2'b00, pkt_header[0]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[0][19:10] = {2'b00, pkt_header[3]};
      datain[0][29:20] = {2'b00, pkt_header[7]};
      datain[0][39:30] = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b00, pkt_header[6]};
      datain[1][19:10] = {2'b00, pkt_header[2]};
      datain[1][29:20] = {2'b00, pkt_header[6]};
      datain[1][39:30] = {2'b00, pkt_header[2]};
      datain[2][9:0]   = {2'b00, pkt_header[5]};
      datain[2][19:10] = {2'b00, pkt_header[1]};
      datain[2][29:20] = {2'b00, pkt_header[5]};
      datain[2][39:30] = {2'b00, pkt_header[1]};
      datain[3][9:0]   = {2'b00, pkt_header[4]};
      datain[3][19:10] = {2'b00, pkt_header[0]};
      datain[3][29:20] = {2'b00, pkt_header[4]};
      datain[3][39:30] = {2'b00, pkt_header[0]};
      wait_delay();

   end else
   if (OFFSET == 3) begin
      datain[0][9:0]   = {2'b01, start_code[1]};
      datain[0][19:10] = {2'b01, start_code[2]};
      datain[0][29:20] = {2'b01, start_code[3]};
      datain[0][39:30] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b01, start_code[1]};
      datain[1][19:10] = {2'b01, start_code[2]};
      datain[1][29:20] = {2'b01, start_code[3]};
      datain[1][39:30] = {2'b00, pkt_header[7]};
      datain[2][9:0]   = {2'b01, start_code[1]};
      datain[2][19:10] = {2'b01, start_code[2]};
      datain[2][29:20] = {2'b01, start_code[3]};
      datain[2][39:30] = {2'b00, pkt_header[7]};
      datain[3][9:0]   = {2'b01, start_code[1]};
      datain[3][19:10] = {2'b01, start_code[2]};
      datain[3][29:20] = {2'b01, start_code[3]};
      datain[3][39:30] = {2'b00, pkt_header[7]};
      wait_delay();

      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[0][29:20] = {2'b00, pkt_header[3]};
      datain[0][39:30] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b00, pkt_header[2]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[1][29:20] = {2'b00, pkt_header[2]};
      datain[1][39:30] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b00, pkt_header[1]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[2][29:20] = {2'b00, pkt_header[1]};
      datain[2][39:30] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b00, pkt_header[0]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      datain[3][29:20] = {2'b00, pkt_header[0]};
      datain[3][39:30] = {2'b00, pkt_header[4]};
      wait_delay();

      datain[0][9:0]   = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b00, pkt_header[2]};
      datain[2][9:0]   = {2'b00, pkt_header[1]};
      datain[3][9:0]   = {2'b00, pkt_header[0]};

      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end
         
      for (j = 0; j < 3; j=j+1) begin
         for (i = 0; i < 4; i=i+1) begin
           datain[i][10*(1+j)+:10] = data_h[i+(4*j)];
         end
      end

      wait_delay();
      byte_in_hdr = 12;
   end else
   begin
   datain[0][9:0]   = {2'b00, pkt_header[7]}; 
   datain[0][19:10] = {2'b00, pkt_header[3]}; 
   datain[0][29:20] = {2'b00, pkt_header[7]}; 
   datain[0][39:30] = {2'b00, pkt_header[3]}; 
   datain[1][9:0]   = {2'b00, pkt_header[6]};
   datain[1][19:10] = {2'b00, pkt_header[2]};
   datain[1][29:20] = {2'b00, pkt_header[6]};
   datain[1][39:30] = {2'b00, pkt_header[2]};
   datain[2][9:0]   = {2'b00, pkt_header[5]};
   datain[2][19:10] = {2'b00, pkt_header[1]};
   datain[2][29:20] = {2'b00, pkt_header[5]};
   datain[2][39:30] = {2'b00, pkt_header[1]};
   datain[3][9:0]   = {2'b00, pkt_header[4]};
   datain[3][19:10] = {2'b00, pkt_header[0]};
   datain[3][29:20] = {2'b00, pkt_header[4]};
   datain[3][39:30] = {2'b00, pkt_header[0]};
   wait_delay();
   datain[0][9:0]   = {2'b00, pkt_header[7]};
   datain[0][19:10] = {2'b00, pkt_header[3]};
   datain[1][9:0]   = {2'b00, pkt_header[6]};
   datain[1][19:10] = {2'b00, pkt_header[2]};
   datain[2][9:0]   = {2'b00, pkt_header[5]};
   datain[2][19:10] = {2'b00, pkt_header[1]};
   datain[3][9:0]   = {2'b00, pkt_header[4]};
   datain[3][19:10] = {2'b00, pkt_header[0]};


   if (pad_en && pad_pkt_start) begin
      insert_pad_start(pad_s_b2b);
   end

   for (j = 0; j < 2; j=j+1) begin
      for (i = 0; i < 4; i=i+1) begin
        rand_data = data_h[i+(4*j)];
        datain[i][10*(2+j)+:10] = data_h[i+(4*j)];
      end
   end
   wait_delay();
   byte_in_hdr = 8;
   end
end
endtask

task drv_pkt_hdr_baud3_lane6();
begin
	if (OFFSET == 1) begin
	  datain[0][9:0]   = {2'b01, start_code[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[0][29:20] = {2'b00, pkt_header[1]};
      datain[0][39:30] = {2'b00, pkt_header[3]};
      datain[1][9:0]   = {2'b01, start_code[3]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[1][29:20] = {2'b00, pkt_header[0]};
      datain[1][39:30] = {2'b00, pkt_header[2]};
      datain[2][9:0]   = {2'b01, start_code[3]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[2][29:20] = {2'b00, pkt_header[7]};
      datain[2][39:30] = {2'b00, pkt_header[1]};
      datain[3][9:0]   = {2'b01, start_code[3]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      datain[3][29:20] = {2'b00, pkt_header[6]};
      datain[3][39:30] = {2'b00, pkt_header[0]};
      datain[4][9:0]   = {2'b01, start_code[3]};
      datain[4][19:10] = {2'b00, pkt_header[3]};
      datain[4][29:20] = {2'b00, pkt_header[5]};
      datain[4][39:30] = {2'b00, pkt_header[7]};
      datain[5][9:0]   = {2'b01, start_code[3]};
      datain[5][19:10] = {2'b00, pkt_header[2]};
      datain[5][29:20] = {2'b00, pkt_header[4]};
      datain[5][39:30] = {2'b00, pkt_header[6]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[5]};
	  datain[1][9:0]   = {2'b00, pkt_header[4]};
	  datain[2][9:0]   = {2'b00, pkt_header[3]};
	  datain[3][9:0]   = {2'b00, pkt_header[2]};
	  datain[4][9:0]   = {2'b00, pkt_header[1]};
	  datain[5][9:0]   = {2'b00, pkt_header[0]};
	if (pad_en && pad_pkt_start) begin
      insert_pad_start(pad_s_b2b);
	end

	for (j = 0; j < 3; j=j+1) begin
      for (i = 0; i < 6; i=i+1) begin
        datain[i][10*(1+j)+:10] = data_h[i+(6*j)];
      end
	end
	wait_delay();
	byte_in_hdr = 18;
	end else
	if (OFFSET == 2) begin
	  datain[0][9:0]   = {2'b01, start_code[2]};
      datain[0][19:10] = {2'b01, start_code[3]};
      datain[0][29:20] = {2'b00, pkt_header[7]};
      datain[0][39:30] = {2'b00, pkt_header[1]};
      datain[1][9:0]   = {2'b01, start_code[2]};
      datain[1][19:10] = {2'b01, start_code[3]};
      datain[1][29:20] = {2'b00, pkt_header[6]};
      datain[1][39:30] = {2'b00, pkt_header[0]};
      datain[2][9:0]   = {2'b01, start_code[2]};
      datain[2][19:10] = {2'b01, start_code[3]};
      datain[2][29:20] = {2'b00, pkt_header[5]};
      datain[2][39:30] = {2'b00, pkt_header[7]};
      datain[3][9:0]   = {2'b01, start_code[2]};
      datain[3][19:10] = {2'b01, start_code[3]};
      datain[3][29:20] = {2'b00, pkt_header[4]};
      datain[3][39:30] = {2'b00, pkt_header[6]};
      datain[4][9:0]   = {2'b01, start_code[2]};
      datain[4][19:10] = {2'b01, start_code[3]};
      datain[4][29:20] = {2'b00, pkt_header[3]};
      datain[4][39:30] = {2'b00, pkt_header[5]};
      datain[5][9:0]   = {2'b01, start_code[2]};
      datain[5][19:10] = {2'b01, start_code[3]};
      datain[5][29:20] = {2'b00, pkt_header[2]};
      datain[5][39:30] = {2'b00, pkt_header[4]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[3]};
	  datain[0][19:10] = {2'b00, pkt_header[5]};
	  datain[1][9:0]   = {2'b00, pkt_header[2]};
	  datain[1][19:10] = {2'b00, pkt_header[4]};
	  datain[2][9:0]   = {2'b00, pkt_header[1]};
	  datain[2][19:10] = {2'b00, pkt_header[3]};
	  datain[3][9:0]   = {2'b00, pkt_header[0]};
	  datain[3][19:10] = {2'b00, pkt_header[2]};
	  datain[4][9:0]   = {2'b00, pkt_header[7]};
	  datain[4][19:10] = {2'b00, pkt_header[1]};
	  datain[5][9:0]   = {2'b00, pkt_header[6]};
	  datain[5][19:10] = {2'b00, pkt_header[0]};
	if (pad_en && pad_pkt_start) begin
      insert_pad_start(pad_s_b2b);
	end

	for (j = 0; j < 2; j=j+1) begin
      for (i = 0; i < 6; i=i+1) begin
        datain[i][10*(2+j)+:10] = data_h[i+(6*j)];
      end
	end
	wait_delay();
	byte_in_hdr = 12;
	end else
	if (OFFSET == 3) begin
	  datain[0][9:0]   = {2'b01, start_code[1]};
      datain[0][19:10] = {2'b01, start_code[2]};
      datain[0][29:20] = {2'b01, start_code[3]};
      datain[0][39:30] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b01, start_code[1]};
      datain[1][19:10] = {2'b01, start_code[2]};
      datain[1][29:20] = {2'b01, start_code[3]};
      datain[1][39:30] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b01, start_code[1]};
      datain[2][19:10] = {2'b01, start_code[2]};
      datain[2][29:20] = {2'b01, start_code[3]};
      datain[2][39:30] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b01, start_code[1]};
      datain[3][19:10] = {2'b01, start_code[2]};
      datain[3][29:20] = {2'b01, start_code[3]};
      datain[3][39:30] = {2'b00, pkt_header[4]};
      datain[4][9:0]   = {2'b01, start_code[1]};
      datain[4][19:10] = {2'b01, start_code[2]};
      datain[4][29:20] = {2'b01, start_code[3]};
      datain[4][39:30] = {2'b00, pkt_header[3]};
      datain[5][9:0]   = {2'b01, start_code[1]};
      datain[5][19:10] = {2'b01, start_code[2]};
      datain[5][29:20] = {2'b01, start_code[3]};
      datain[5][39:30] = {2'b00, pkt_header[2]};
      wait_delay();
      datain[0][9:0]   = {2'b00, pkt_header[1]};
	  datain[0][19:10] = {2'b00, pkt_header[3]};
	  datain[0][29:20] = {2'b00, pkt_header[5]};
	  datain[1][9:0]   = {2'b00, pkt_header[0]};
	  datain[1][19:10] = {2'b00, pkt_header[2]};
	  datain[1][29:20] = {2'b00, pkt_header[4]};
	  datain[2][9:0]   = {2'b00, pkt_header[7]};
	  datain[2][19:10] = {2'b00, pkt_header[1]};
	  datain[2][29:20] = {2'b00, pkt_header[3]};
	  datain[3][9:0]   = {2'b00, pkt_header[6]};
	  datain[3][19:10] = {2'b00, pkt_header[0]};
	  datain[3][29:20] = {2'b00, pkt_header[2]};
	  datain[4][9:0]   = {2'b00, pkt_header[5]};
	  datain[4][19:10] = {2'b00, pkt_header[7]};
	  datain[4][29:20] = {2'b00, pkt_header[1]};
	  datain[5][9:0]   = {2'b00, pkt_header[4]};
	  datain[5][19:10] = {2'b00, pkt_header[6]};
	  datain[5][29:20] = {2'b00, pkt_header[0]};

	if (pad_en && pad_pkt_start) begin
		insert_pad_start(pad_s_b2b);
	end

	for (j = 0; j < 1; j=j+1) begin
      for (i = 0; i < 6; i=i+1) begin
        datain[i][10*(3+j)+:10] = data_h[i+(6*j)];
      end
	end
	wait_delay();
	byte_in_hdr = 6;
	end else
	begin
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[0][19:10] = {2'b00, pkt_header[1]};
      datain[0][29:20] = {2'b00, pkt_header[3]};
      datain[0][39:30] = {2'b00, pkt_header[5]};
      datain[1][9:0]   = {2'b00, pkt_header[6]};
      datain[1][19:10] = {2'b00, pkt_header[0]};
      datain[1][29:20] = {2'b00, pkt_header[2]};
      datain[1][39:30] = {2'b00, pkt_header[4]};
      datain[2][9:0]   = {2'b00, pkt_header[5]};
      datain[2][19:10] = {2'b00, pkt_header[7]};
      datain[2][29:20] = {2'b00, pkt_header[1]};
      datain[2][39:30] = {2'b00, pkt_header[3]};
      datain[3][9:0]   = {2'b00, pkt_header[4]};
      datain[3][19:10] = {2'b00, pkt_header[6]};
      datain[3][29:20] = {2'b00, pkt_header[0]};
      datain[3][39:30] = {2'b00, pkt_header[2]};
      datain[4][9:0]   = {2'b00, pkt_header[3]};
      datain[4][19:10] = {2'b00, pkt_header[5]};
      datain[4][29:20] = {2'b00, pkt_header[7]};
      datain[4][39:30] = {2'b00, pkt_header[1]};
      datain[5][9:0]   = {2'b00, pkt_header[2]};
      datain[5][19:10] = {2'b00, pkt_header[4]};
      datain[5][29:20] = {2'b00, pkt_header[6]};
      datain[5][39:30] = {2'b00, pkt_header[0]};
      wait_delay();
	end
end
endtask

task drv_pkt_hdr_baud3_lane8();
      reg [9:0] rand_data;
      
begin
	if (OFFSET == 1) begin
	  datain[0][9:0]   = {2'b01, start_code[3]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[0][29:20] = {2'b00, pkt_header[7]};
	  datain[0][39:30] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b01, start_code[3]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[1][29:20] = {2'b00, pkt_header[6]};
	  datain[1][39:30] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b01, start_code[3]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[2][29:20] = {2'b00, pkt_header[5]};
	  datain[2][39:30] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b01, start_code[3]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      datain[3][29:20] = {2'b00, pkt_header[4]};
	  datain[3][39:30] = {2'b00, pkt_header[4]};
      datain[4][9:0]   = {2'b01, start_code[3]};
      datain[4][19:10] = {2'b00, pkt_header[3]};
      datain[4][29:20] = {2'b00, pkt_header[3]};
	  datain[4][39:30] = {2'b00, pkt_header[3]};
      datain[5][9:0]   = {2'b01, start_code[3]};
      datain[5][19:10] = {2'b00, pkt_header[2]};
      datain[5][29:20] = {2'b00, pkt_header[2]};
	  datain[5][39:30] = {2'b00, pkt_header[2]};
      datain[6][9:0]   = {2'b01, start_code[3]};
      datain[6][19:10] = {2'b00, pkt_header[1]};
      datain[6][29:20] = {2'b00, pkt_header[1]};
	  datain[6][39:30] = {2'b00, pkt_header[1]};
      datain[7][9:0]   = {2'b01, start_code[3]};
      datain[7][19:10] = {2'b00, pkt_header[0]};
      datain[7][29:20] = {2'b00, pkt_header[0]};
	  datain[7][39:30] = {2'b00, pkt_header[0]};
	  wait_delay();
	end else
	if (OFFSET == 2) begin
	  datain[0][9:0]   = {2'b01, start_code[2]};
      datain[0][19:10] = {2'b01, start_code[3]};
      datain[0][29:20] = {2'b00, pkt_header[7]};
	  datain[0][39:30] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b01, start_code[2]};
      datain[1][19:10] = {2'b01, start_code[3]};
      datain[1][29:20] = {2'b00, pkt_header[6]};
	  datain[1][39:30] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b01, start_code[2]};
      datain[2][19:10] = {2'b01, start_code[3]};
      datain[2][29:20] = {2'b00, pkt_header[5]};
	  datain[2][39:30] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b01, start_code[2]};
      datain[3][19:10] = {2'b01, start_code[3]};
      datain[3][29:20] = {2'b00, pkt_header[4]};
	  datain[3][39:30] = {2'b00, pkt_header[4]};
      datain[4][9:0]   = {2'b01, start_code[2]};
      datain[4][19:10] = {2'b01, start_code[3]};
      datain[4][29:20] = {2'b00, pkt_header[3]};
	  datain[4][39:30] = {2'b00, pkt_header[3]};
      datain[5][9:0]   = {2'b01, start_code[2]};
      datain[5][19:10] = {2'b01, start_code[3]};
      datain[5][29:20] = {2'b00, pkt_header[2]};
	  datain[5][39:30] = {2'b00, pkt_header[2]};
      datain[6][9:0]   = {2'b01, start_code[2]};
      datain[6][19:10] = {2'b01, start_code[3]};
      datain[6][29:20] = {2'b00, pkt_header[1]};
	  datain[6][39:30] = {2'b00, pkt_header[1]};
      datain[7][9:0]   = {2'b01, start_code[2]};
      datain[7][19:10] = {2'b01, start_code[3]};
      datain[7][29:20] = {2'b00, pkt_header[0]};
	  datain[7][39:30] = {2'b00, pkt_header[0]};
	  wait_delay();
	  datain[0][9:0]   = {2'b00, pkt_header[7]};
	  datain[1][9:0]   = {2'b00, pkt_header[6]};
	  datain[2][9:0]   = {2'b00, pkt_header[5]};
	  datain[3][9:0]   = {2'b00, pkt_header[4]};
	  datain[4][9:0]   = {2'b00, pkt_header[3]};
	  datain[5][9:0]   = {2'b00, pkt_header[2]};
	  datain[6][9:0]   = {2'b00, pkt_header[1]};
	  datain[7][9:0]   = {2'b00, pkt_header[0]};
	  
	  if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end
	  
	  for (j = 0; j < 3; j=j+1) begin
        for (i = 0; i < 8; i=i+1) begin
          datain[i][10*(1+j)+:10] = data_h[i+(8*j)];
        end
	  end

      wait_delay();
      byte_in_hdr = 24;
	end else
	if (OFFSET == 3) begin
	  datain[0][9:0]   = {2'b01, start_code[1]};
      datain[0][19:10] = {2'b01, start_code[2]};
      datain[0][29:20] = {2'b01, start_code[3]};
	  datain[0][39:30] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b01, start_code[1]};
      datain[1][19:10] = {2'b01, start_code[2]};
      datain[1][29:20] = {2'b01, start_code[3]};
	  datain[1][39:30] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b01, start_code[1]};
      datain[2][19:10] = {2'b01, start_code[2]};
      datain[2][29:20] = {2'b01, start_code[3]};
	  datain[2][39:30] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b01, start_code[1]};
      datain[3][19:10] = {2'b01, start_code[2]};
      datain[3][29:20] = {2'b01, start_code[3]};
	  datain[3][39:30] = {2'b00, pkt_header[4]};
      datain[4][9:0]   = {2'b01, start_code[1]};
      datain[4][19:10] = {2'b01, start_code[2]};
      datain[4][29:20] = {2'b01, start_code[3]};
	  datain[4][39:30] = {2'b00, pkt_header[3]};
      datain[5][9:0]   = {2'b01, start_code[1]};
      datain[5][19:10] = {2'b01, start_code[2]};
      datain[5][29:20] = {2'b01, start_code[3]};
	  datain[5][39:30] = {2'b00, pkt_header[2]};
      datain[6][9:0]   = {2'b01, start_code[1]};
      datain[6][19:10] = {2'b01, start_code[2]};
      datain[6][29:20] = {2'b01, start_code[3]};
	  datain[6][39:30] = {2'b00, pkt_header[1]};
      datain[7][9:0]   = {2'b01, start_code[1]};
      datain[7][19:10] = {2'b01, start_code[2]};
      datain[7][29:20] = {2'b01, start_code[3]};
	  datain[7][39:30] = {2'b00, pkt_header[0]};
	  wait_delay();
	  datain[0][9:0]   = {2'b00, pkt_header[7]};
	  datain[0][19:10] = {2'b00, pkt_header[7]};
	  datain[1][9:0]   = {2'b00, pkt_header[6]};
	  datain[1][19:10] = {2'b00, pkt_header[6]};
	  datain[2][9:0]   = {2'b00, pkt_header[5]};
	  datain[2][19:10] = {2'b00, pkt_header[5]};
	  datain[3][9:0]   = {2'b00, pkt_header[4]};
	  datain[3][19:10] = {2'b00, pkt_header[4]};
	  datain[4][9:0]   = {2'b00, pkt_header[3]};
	  datain[4][19:10] = {2'b00, pkt_header[3]};
	  datain[5][9:0]   = {2'b00, pkt_header[2]};
	  datain[5][19:10] = {2'b00, pkt_header[2]};
	  datain[6][9:0]   = {2'b00, pkt_header[1]};
	  datain[6][19:10] = {2'b00, pkt_header[1]};
	  datain[7][9:0]   = {2'b00, pkt_header[0]};
	  datain[7][19:10] = {2'b00, pkt_header[0]};
	  
	  if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end
	  
	  for (j = 0; j < 2; j=j+1) begin
        for (i = 0; i < 8; i=i+1) begin
          datain[i][10*(2+j)+:10] = data_h[i+(8*j)];
        end
	  end

      wait_delay();
      byte_in_hdr = 16;
	end else
	begin
      datain[0][9:0]   = {2'b00, pkt_header[7]};
      datain[0][19:10] = {2'b00, pkt_header[7]};
      datain[0][29:20] = {2'b00, pkt_header[7]};
      datain[1][9:0]   = {2'b00, pkt_header[6]};
      datain[1][19:10] = {2'b00, pkt_header[6]};
      datain[1][29:20] = {2'b00, pkt_header[6]};
      datain[2][9:0]   = {2'b00, pkt_header[5]};
      datain[2][19:10] = {2'b00, pkt_header[5]};
      datain[2][29:20] = {2'b00, pkt_header[5]};
      datain[3][9:0]   = {2'b00, pkt_header[4]};
      datain[3][19:10] = {2'b00, pkt_header[4]};
      datain[3][29:20] = {2'b00, pkt_header[4]};
      datain[4][9:0]   = {2'b00, pkt_header[3]};
      datain[4][19:10] = {2'b00, pkt_header[3]};
      datain[4][29:20] = {2'b00, pkt_header[3]};
      datain[5][9:0]   = {2'b00, pkt_header[2]};
      datain[5][19:10] = {2'b00, pkt_header[2]};
      datain[5][29:20] = {2'b00, pkt_header[2]};
      datain[6][9:0]   = {2'b00, pkt_header[1]};
      datain[6][19:10] = {2'b00, pkt_header[1]};
      datain[6][29:20] = {2'b00, pkt_header[1]};
      datain[7][9:0]   = {2'b00, pkt_header[0]};
      datain[7][19:10] = {2'b00, pkt_header[0]};
      datain[7][29:20] = {2'b00, pkt_header[0]};

      if (pad_en && pad_pkt_start) begin
         insert_pad_start(pad_s_b2b);
      end
      for (i = 0; i < 8; i=i+1) begin
         rand_data = data_h[i];
         datain[i][39:30] = rand_data;
      end

      wait_delay();
      byte_in_hdr = 8;
	end
end
endtask

task insert_pad_start(input integer b2b);
   integer iter;

   repeat (b2b) begin
     for (j = 3; j >= 0; j=j-1) begin
        for (i = 0; i < LANE_WIDTH; i=i+1) begin
            data_h.push_front({2'b01,pad_code[j]});
        end
     end
     pad_cnt++;
   end
endtask

task gen_mid_pad(input integer pad_num);
   integer iter;
   integer idx_algn;
   integer idx;
   integer consec_cnt;
   bit consec_pad; // 1 if there are more than 3 consecutive pads

   idx_algn = idx - idx%LANE_WIDTH; // aligned

   consec_pad = 1;
   while (consec_pad) begin
   pad_code_idx.delete();

   for (i = 1; i <= pad_num; i++) begin
      idx_algn = $urandom_range(pyld_len-LANE_WIDTH, LANE_WIDTH); // generate within payload except start and end
      idx_algn = idx_algn - (idx_algn%LANE_WIDTH);

      if (pad_pkt_start && byte_in_hdr != 0) begin
            idx_algn = idx_algn + (4*LANE_WIDTH*pad_s_b2b);
      end else
      if (pad_pkt_start && byte_in_hdr == 0) begin
      end else
      if (!pad_pkt_start && byte_in_hdr != 0) begin
            idx_algn = idx_algn + byte_in_hdr;
      end else
      if (!pad_pkt_start && byte_in_hdr == 0) begin
      end
      pad_code_idx.push_front(idx_algn);
   end

   pad_code_idx.sort();

   // limit consecutive pad codes to 3
   consec_cnt = 0;
   consec_pad = 0;
   for (i = 1; i < pad_code_idx.size(); i++) begin
	   if ((pad_code_idx[i] - pad_code_idx[i-1]) <= (LANE_WIDTH*3)) begin 
	      consec_cnt++; 
	      if (consec_cnt > 3) begin 
		 consec_pad = 1;
              end
	   end else 
	   begin 
	      consec_cnt = 0; 
           end
   end

   end
endtask

task insert_pad_data_idx();
   integer idx_algn;
   integer idx_offset; // if pad code after header is enabled and byte_in_hdr != 0

   for (i = 0; i < PAD_IDX_SIZE; i = i + 1) begin
      idx_algn = PAD_IDX[i] - PAD_IDX[i]%LANE_WIDTH;
      if (pad_pkt_start && byte_in_hdr != 0) begin
	    idx_algn = idx_algn + (4*LANE_WIDTH*pad_s_b2b);
      end else
      if (pad_pkt_start && byte_in_hdr == 0) begin

      end else
      if (!pad_pkt_start && byte_in_hdr != 0) begin
            idx_algn = idx_algn + byte_in_hdr;
      end else
      if (!pad_pkt_start && byte_in_hdr == 0) begin

      end

      pad_code_idx.push_front(idx_algn);
   end
endtask

task insert_mid_pad(input integer b2b);
   pad_code_idx.rsort();
//   $display("pad_code_idx = %0p", pad_code_idx);

   for (k = 0; k < pad_code_idx.size(); k=k+1) begin
   repeat (b2b) begin
     for (j = 3; j >= 0; j=j-1) begin
        for (i = 0; i < LANE_WIDTH; i=i+1) begin
            data_h.insert(pad_code_idx[k], {2'b01,pad_code[j]});
        end
     end
     pad_cnt++;
   end
   end	
endtask

task insert_pad_end(input integer b2b);
   integer iter;
   integer idx_algn;
   integer pyld_mod; 
   integer pyld_end_idx;
   
   if (pyld_len_t%LANE_WIDTH == 0) begin
   repeat (b2b) begin
     for (j = 0; j < 4; j=j+1) begin
        for (i = 0; i < LANE_WIDTH; i=i+1) begin
            data_h.push_back({2'b01,pad_code[j]});
        end            
     end
     pad_cnt++;
   end
   end else
   begin
   pyld_end_idx = data_h.size() - (pyld_len_t%LANE_WIDTH);
   repeat (b2b) begin
     for (j = 3; j >= 0; j=j-1) begin
        for (i = 0; i < LANE_WIDTH; i=i+1) begin
            data_h.insert(pyld_end_idx, {2'b01,pad_code[j]});
        end
     end
     pad_cnt++;
   end
   end
endtask

task sample_actual_data();
   act_data.delete(); 

   @ (posedge pixel_data_en_i);

   while (pixel_data_en_i == 1) begin
     @ (posedge pixel_clk_i);
     for (i = 0; i < pixel_vld_num_i; i++) begin
        case (BUS_WIDTH)
           8  : begin act_data.push_back(pixel_data_i[(8*i)+:8]); end
           10 : begin act_data.push_back(pixel_data_i[(10*i)+:10]); end
           12 : begin act_data.push_back(pixel_data_i[(12*i)+:12]); end
           14 : begin act_data.push_back(pixel_data_i[(14*i)+:14]); end
           16 : begin act_data.push_back(pixel_data_i[(16*i)+:16]); end
        endcase
     end
   end

   if (exp_data.size() != act_data.size) begin
      $error("EXP and ACT data size does not match");
      err_cnt++;
   end else
   begin
      $display("Data size matched : %0d", exp_data.size());
   end

   for (int i = 0; i < exp_data.size(); i++) begin
      if (exp_data[i] != act_data[i]) begin
         $error("exp_data[%0d] = %0x vs act_data [%0d] = %0x",i, exp_data[i], i, act_data[i]);
         err_cnt++;
      end else
      begin
         $display("Data Matched: exp_data[%0d] = act_data[%0d] = %0x", i,i,exp_data[i]);
      end
   end 

endtask

// misc signals checker
task check_fs();
   check_fs_done = 0;
   @ (posedge hdr_vld_i);
   
   @ (posedge pixel_clk_i);

   if (frame_start != fs_i) begin
      $error("[%0t] Output signal error: Incorrect fs value, expected = %0b", $time, frame_start);
      err_cnt++;
   end else begin

   end
   check_fs_done = 1;
endtask

task check_fe();
   check_fe_done = 0;
   @ (posedge hdr_vld_i);
   
   @ (posedge pixel_clk_i);

   if (frame_end != fe_i) begin
      $error("[%0t] Output signal error: Incorrect fe value, expected = %0b", $time, frame_end);
      err_cnt++;
   end else begin

   end
   check_fe_done = 1;
endtask

task check_fv();
   check_fv_done = 0;
   @ (posedge hdr_vld_i);

   @ (posedge pixel_clk_i);

   if (frame_valid != fv_i) begin
      $error("[%0t] Output signal error: Incorrect fv value, expected = %0b", $time, frame_valid);
      err_cnt++;
   end else begin

   end

   check_fv_done = 1;

endtask

task check_hdr_crc();
   check_hdr_crc_done = 0;
   @ (posedge hdr_vld_i);
   
   @ (posedge pixel_clk_i);

   if (hdr_crc_i != pkt_hdr_crc) begin
      $error("[%0t] Output signal error: Incorrect hdr_crc value, expected = %0x", $time, pkt_hdr_crc);
      err_cnt++;
   end else begin

   end
   check_hdr_crc_done = 1;
endtask

task check_hdr_type();
   check_hdr_type_done = 0;
   @ (posedge hdr_vld_i);

   @ (posedge pixel_clk_i);

   if (hdr_type_i != hdr_info_type) begin
     $error("[%0t] Output signal error: Incorrect hdr_type value, expected = %0x", $time, hdr_info_type);
     err_cnt++;
   end else begin
   end

   check_hdr_type_done = 1;
endtask

task check_line_length();
   check_line_length_done = 0;
   @ (posedge hdr_vld_i);

   @ (posedge pixel_clk_i);

   if (line_length_i != line_length) begin
     $error("[%0t] Output signal error: Incorrect line_length value, expected = %0x", $time, line_length);
     err_cnt++;
   end else begin

   end
   check_line_length_done = 1;
endtask

task check_line_num();
   check_line_num_done = 0;
   @ (posedge hdr_vld_i);

   @ (posedge pixel_clk_i);

   if (line_num_i != line_number) begin
     $error("[%0t] Output signal error: Incorrect line_num value, expected = %0x", $time, line_number);
     err_cnt++;
   end else begin

   end
   check_line_num_done = 1;
endtask 

task check_data_id();
   check_data_id_done = 0;
   @ (posedge hdr_vld_i);

   @ (posedge pixel_clk_i);

   if (data_id_i != data_id) begin
     $error("[%0t] Output signal error: Incorrect data_id value, expected = %0x", $time, data_id);
     err_cnt++;
   end else begin

   end
   check_data_id_done = 1;
endtask

task check_ebd_en();
   check_ebd_en_done = 0;
   @ (posedge hdr_vld_i);

   @ (posedge pixel_clk_i);

   if (ebd_en_i != ebd_line) begin
     $error("[%0t] Output signal error: Incorrect ebd_en value, expected = %0b", $time, ebd_line);
     err_cnt++;
   end else begin

   end
   check_ebd_en_done = 1;
endtask

function [15:0] newCRC16_D8;
input [7:0] din;
input [15:0] crc;
reg [7:0] d;
reg [15:0] c;
reg [15:0] newcrc;
  begin
    d = din;
    c = crc;

    newcrc[0] = d[7] ^ d[6] ^ d[5] ^ d[4] ^ d[3] ^ d[2] ^ d[1] ^ d[0] ^
                c[8] ^ c[9] ^ c[10] ^ c[11] ^ c[12] ^ c[13] ^ c[14] ^ c[15];
    newcrc[1] = d[7] ^ d[6] ^ d[5] ^ d[4] ^ d[3] ^ d[2] ^ d[1] ^ 
                c[9] ^ c[10] ^ c[11] ^ c[12] ^ c[13] ^ c[14] ^ c[15];
    newcrc[2] = d[1] ^ d[0] ^ c[8] ^ c[9];
    newcrc[3] = d[2] ^ d[1] ^ c[9] ^ c[10];
    newcrc[4] = d[3] ^ d[2] ^ c[10] ^ c[11];
    newcrc[5] = d[4] ^ d[3] ^ c[11] ^ c[12];
    newcrc[6] = d[5] ^ d[4] ^ c[12] ^ c[13];
    newcrc[7] = d[6] ^ d[5] ^ c[13] ^ c[14];
    newcrc[8] = d[7] ^ d[6] ^ c[0] ^ c[14] ^ c[15];
    newcrc[9] = d[7] ^ c[1] ^ c[15];
    newcrc[10] = c[2];
    newcrc[11] = c[3];
    newcrc[12] = c[4];
    newcrc[13] = c[5];
    newcrc[14] = c[6];
    newcrc[15] = d[7] ^ d[6] ^ d[5] ^ d[4] ^ d[3] ^ d[2] ^ d[1] ^ d[0] ^ 
                 c[7] ^ c[8] ^ c[9] ^ c[10] ^ c[11] ^ c[12] ^ c[13] ^ c[14] ^ c[15];
    newCRC16_D8 = newcrc;
  end
endfunction

function [31:0] newCRC32_D8;
input [7:0]     din;
input [31:0]    crc;
reg [7:0]       d;
reg [31:0]      c;
reg [31:0]      newcrc;
  
  begin
    d           = din[0 *8+:8];
    c           = crc;
    newcrc[0]   = c[24]^ c[25]^ c[26]^ c[27]^ c[28]^ c[29]^ c[30]^ c[31]^
                  d[0] ^ d[1] ^ d[2] ^ d[3] ^ d[4] ^ d[5] ^ d[6] ^ d[7];
    newcrc[1]   = c[24]^ d[0];
    newcrc[2]   = c[25]^ d[1];
    newcrc[3]   = c[24]^ c[25]^ c[27]^ c[28]^ c[29]^ c[30]^ c[31]^ d[0] ^ 
                  d[1] ^ d[3] ^ d[4] ^ d[5] ^ d[6] ^ d[7];
    newcrc[4]   = c[24]^ c[27]^ d[0] ^ d[3];
    newcrc[5]   = c[25]^ c[28]^ d[1] ^ d[4];
    newcrc[6]   = c[26]^ c[29]^ d[2] ^ d[5];
    newcrc[7]   = c[27]^ c[30]^ d[3] ^ d[6];
    newcrc[8]   = c[0] ^ c[28]^ c[31]^ d[4] ^ d[7];
    newcrc[9]   = c[1] ^ c[29]^ d[5];
    newcrc[10]  = c[2] ^ c[30]^ d[6];
    newcrc[11]  = c[3] ^ c[31]^ d[7];
    newcrc[12]  = c[4];
    newcrc[13]  = c[5];
    newcrc[14]  = c[6];
    newcrc[15]  = c[7];
    newcrc[16]  = c[8];
    newcrc[17]  = c[9];
    newcrc[18]  = c[10];
    newcrc[19]  = c[11];
    newcrc[20]  = c[12];
    newcrc[21]  = c[13];
    newcrc[22]  = c[14];
    newcrc[23]  = c[15];
    newcrc[24]  = c[16];
    newcrc[25]  = c[17];
    newcrc[26]  = c[18];
    newcrc[27]  = c[19];
    newcrc[28]  = c[20];
    newcrc[29]  = c[21];
    newcrc[30]  = c[22];
    newcrc[31]  = c[23]^ c[24]^ c[25]^ c[26]^ c[27]^ c[28]^ c[29]^ c[30]^
                  c[31]^ d[0] ^ d[1] ^ d[2] ^ d[3] ^ d[4] ^ d[5] ^ d[6] ^ 
                  d[7];
    newCRC32_D8 = newcrc;
  end
endfunction

endmodule
