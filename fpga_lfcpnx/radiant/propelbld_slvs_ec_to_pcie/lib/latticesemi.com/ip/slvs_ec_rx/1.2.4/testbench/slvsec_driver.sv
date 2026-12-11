module slvsec_driver #(
   parameter CH         = 0,
   parameter BAUD_GRADE = 1,
   parameter SKEW       = 1
) (
  input [39:0] datain, 
  input        refclk,
  input        resetn,
  input        ready_i,
  input        refclkp_i,
  input        refclkn_i,
  output       txp_o,
  output       txn_o,
  output       rx_clk_o,
  output       disparity,
  output[7:0]  drive_data_8b,
  output[9:0]  drive_data_10b
);
wire txp_w;
wire txn_w;
reg  txp_r, txp_r0;
reg  txn_r, txn_r0;
reg  int_clk;
integer  i, j, run_dis;
integer  int_clk_period;
reg[1:0]  drv_st, drv_st_r; // 0 : hiz, 1 : fixed_low; 2 : data

reg [39:0] datain_r;
reg [7:0]  input_data_8b;
reg [0:9]  serial_data_10b;
reg [0:9]  serial_data_10b_r;
reg        txp_s [$];
reg        txn_s [$];

assign txp_o = txp_r0;
assign txn_o = txn_r0;
assign rx_clk_o = refclkp_i;

assign drive_data_8b = input_data_8b;
assign drive_data_10b = serial_data_10b; 
assign disparity = (run_dis == -1) ? 0 : 1;

initial begin
  txp_r = 1'bz;
  txn_r = 1'bz;
  int_clk = 1'b1;
  serial_data_10b = 10'b0;
  serial_data_10b_r = 10'b0;
  run_dis = -1;
  drv_st = 0;

  drive_hi_z();

  #10000;

//  sample_and_drive();
end

initial begin
  fork
    begin lane_skew(); end
    begin drive_skew(); end
  join_any
end

task drive_skew();
    while (1) begin
    wait_clk();
    txp_r0 = txp_s[0];
    txn_r0 = txn_s[0];
    end
endtask

// start sample
initial begin
  wait_refclk();
  sample_data();
end

// start drive
initial begin
  wait_refclk();
  drive_data();
end

initial begin
  forever begin
     #1;
     wait_refclk();
     drv_st_r = drv_st;
  end
end

// generate internal clock
initial begin
  @ (posedge refclkp_i);

  get_clk_period(int_clk_period);

  @ (posedge refclkp_i);

  if (BAUD_GRADE == 3) begin
      forever begin 
         #int_clk_period int_clk = ~int_clk;
      end
  end else
  if (BAUD_GRADE == 2) begin
      forever begin 
         #(int_clk_period*2) int_clk = ~int_clk;
      end
  end else
  if (BAUD_GRADE == 1) begin
      forever begin 
         #(int_clk_period*4) int_clk = ~int_clk;
      end
  end
end

task lane_skew();
  repeat (SKEW+1) begin
     wait_clk(0);
     txp_s.push_back(txp_r);
     txn_s.push_back(txn_r);
  end

  while (1) begin
    wait_clk(0);
    void'(txp_s.pop_front());
    void'(txn_s.pop_front());
    txp_s.push_back(txp_r);
    txn_s.push_back(txn_r);
  end
endtask

task get_clk_period(output integer clk_period);
  time clk_edge;
begin
  @ (posedge refclkp_i);
  clk_edge = $time;
  @ (negedge refclkp_i);
  clk_period = $time - clk_edge;
  clk_period = clk_period/40; // getting fastest freq for baud 3
  $display("SLVS driver [%0d] Measured clk_period = %d", CH, clk_period);
end
endtask

task initialize();
begin
  wait_clk();
end  
endtask

task drive_fixed_low();
begin
  wait_clk();
  txp_r = 1'b0;
  txn_r = 1'b1;
end
endtask
  
task drive_hi_z();
begin
  wait_clk();
  txp_r = 1'bz;
  txn_r = 1'bz;
end
endtask

task wait_clk(bit clk_edge = 1);
begin
   if (clk_edge) begin
      @ (posedge int_clk);
   end else
   begin
      @ (negedge int_clk);
   end
end
endtask

task wait_refclk();
begin
   @ (posedge refclkp_i);
end
endtask

task automatic enc_input(input reg[9:0] data_10b);
   reg [1:0] k_code;
   reg [4:0] data_5b;
   reg [6:0] data_6b;
   reg [2:0] data_3b;
   reg [3:0] data_4b;
begin
   k_code = data_10b[9:8];
   data_3b = data_10b[7:5];
   data_5b = data_10b[4:0];

   input_data_8b = data_10b[7:0];
   //$display("%0t SLVS Driver [%0d] : Driving data = %0x", $realtime, CH, input_data_8b);
   enc_5b6b(data_5b, k_code, data_6b);
   serial_data_10b[0:5] = data_6b;
   enc_3b4b(data_3b, k_code, data_4b);
   serial_data_10b[6:9] = data_4b;
end
endtask

task automatic enc_5b6b(input reg[4:0] data_5b, input reg [1:0] k_code, output reg [5:0] data_6b);
begin
   case (data_5b) 
      5'b00000 : begin 
                    if (run_dis == -1) begin data_6b = 6'b100111; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b011000; run_dis = -1; end
                 end 
      5'b00001 : begin 
                    if (run_dis == -1) begin data_6b = 6'b011101; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b100010; run_dis = -1; end
                 end
      5'b00010 : begin
                    if (run_dis == -1) begin data_6b = 6'b101101; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b010010; run_dis = -1; end
                 end
      5'b00011 : begin data_6b = 6'b110001; end
      5'b00100 : begin
                    if (run_dis == -1) begin data_6b = 6'b110101; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b001010; run_dis = -1; end
                 end
      5'b00101 : begin data_6b = 6'b101001; end
      5'b00110 : begin data_6b = 6'b011001; end
      5'b00111 : begin
                    if (run_dis == -1) begin data_6b = 6'b111000; end else
                    if (run_dis == +1) begin data_6b = 6'b000111; end
                 end
      5'b01000 : begin
                    if (run_dis == -1) begin data_6b = 6'b111001; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b000110; run_dis = -1; end
                 end
      5'b01001 : begin data_6b = 6'b100101; end
      5'b01010 : begin data_6b = 6'b010101; end
      5'b01011 : begin data_6b = 6'b110100; end
      5'b01100 : begin data_6b = 6'b001101; end
      5'b01101 : begin data_6b = 6'b101100; end
      5'b01110 : begin data_6b = 6'b011100; end
      5'b01111 : begin
                    if (run_dis == -1) begin data_6b = 6'b010111; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b101000; run_dis = -1; end
                 end
      5'b10000 : begin
                    if (run_dis == -1) begin data_6b = 6'b011011; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b100100; run_dis = -1; end
                 end
      5'b10001 : begin data_6b = 6'b100011; end
      5'b10010 : begin data_6b = 6'b010011; end
      5'b10011 : begin data_6b = 6'b110010; end
      5'b10100 : begin data_6b = 6'b001011; end
      5'b10101 : begin data_6b = 6'b101010; end
      5'b10110 : begin data_6b = 6'b011010; end
      5'b10111 : begin 
                    if (run_dis == -1) begin data_6b = 6'b111010; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b000101; run_dis = -1; end
                 end
      5'b11000 : begin
                    if (run_dis == -1) begin data_6b = 6'b110011; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b001100; run_dis = -1; end
                 end
      5'b11001 : begin data_6b = 6'b100110; end
      5'b11010 : begin data_6b = 6'b010110; end
      5'b11011 : begin
                    if (run_dis == -1) begin data_6b = 6'b110110; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b001001; run_dis = -1; end
                 end
      5'b11100 : begin 
                    if (k_code == 2'b00) begin data_6b = 6'b001110; end else
                    if (k_code == 2'b01) begin 
                        if (run_dis == -1) begin data_6b = 6'b001111; run_dis = +1; end else
                        if (run_dis == +1) begin data_6b = 6'b110000; run_dis = -1; end
                    end
                 end   
      5'b11101 : begin
                    if (run_dis == -1) begin data_6b = 6'b101110; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b010001; run_dis = -1; end
                 end
      5'b11110 : begin
                    if (run_dis == -1) begin data_6b = 6'b011110; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b100001; run_dis = -1; end
                 end
      5'b11111 : begin
                    if (run_dis == -1) begin data_6b = 6'b101011; run_dis = +1; end else
                    if (run_dis == +1) begin data_6b = 6'b010100; run_dis = -1; end
                 end
   endcase

end
endtask

task automatic enc_3b4b(input reg[2:0] data_3b, input reg [1:0] k_code, output reg [3:0] data_4b);
begin
   case (data_3b)
      3'b000 : begin 
                  if (run_dis == -1) begin data_4b = 4'b1011; run_dis = +1; end else
                  if (run_dis == +1) begin data_4b = 4'b0100; run_dis = -1; end
               end
      3'b001 : begin
                  if (k_code == 2'b01) begin
                     if (run_dis == -1) begin data_4b = 4'b0110; end else
                     if (run_dis == +1) begin data_4b = 4'b1001; end
                  end else
                  begin
                     data_4b = 4'b1001;
                  end
               end
      3'b010 : begin 
                  if (k_code == 2'b01) begin
                     if (run_dis == -1) begin data_4b = 4'b1010; end else
                     if (run_dis == +1) begin data_4b = 4'b0101; end
                  end else
                  begin
                     data_4b = 4'b0101;
                  end
               end
      3'b011 : begin 
                  if (run_dis == -1) begin data_4b = 4'b1100; end else
                  if (run_dis == +1) begin data_4b = 4'b0011; end
               end
      3'b100 : begin 
                  if (run_dis == -1) begin data_4b = 4'b1101; run_dis = +1; end else
                  if (run_dis == +1) begin data_4b = 4'b0010; run_dis = -1; end
               end
      3'b101 : begin
                  if (k_code == 2'b01) begin
                     if (run_dis == -1) begin data_4b = 4'b0101; end else
                     if (run_dis == +1) begin data_4b = 4'b1010; end
                  end else
                  begin
                     data_4b = 4'b1010;
                  end
               end
      3'b110 : begin
                  if (k_code == 2'b01) begin
                     if (run_dis == -1) begin data_4b = 4'b1001; end else
                     if (run_dis == +1) begin data_4b = 4'b0110; end
                  end else
                  begin
                     data_4b = 4'b0110;
                  end
               end
      3'b111 : begin
                  if (k_code == 2'b01) begin
                     if (run_dis == -1) begin data_4b = 4'b0111; run_dis = +1; end else   
                     if (run_dis == +1) begin data_4b = 4'b1000; run_dis = -1; end 
                  end else
                  begin // data
                     if (serial_data_10b[4:5] == 2'b11 && run_dis == -1) begin // D.x.A7
                        data_4b = 4'b0111; run_dis = +1;
                     end else
                     if (serial_data_10b[4:5] == 2'b00 && run_dis == +1) begin // D.x.A7
                        data_4b = 4'b1000; run_dis = -1;
                     end else // D.x.P7
                     if (run_dis == -1) begin data_4b = 4'b1110; run_dis = +1; end else 
                     if (run_dis == +1) begin data_4b = 4'b0001; run_dis = -1; end
                  end
               end
   endcase
end
endtask

task sample_data();
begin
   wait_refclk();
   while (1) begin
     case (BAUD_GRADE)
         1 : begin
                repeat (4) begin
                   datain_r = datain;
                   enc_input(datain_r[9:0]);
                   repeat (10) begin wait_clk(); end
                end
             end
         2 : begin
                repeat (2) begin
                datain_r = datain;
                for (i = 0; i < 2; i=i+1) begin
                   enc_input(datain_r[(10*i)+:10]);
                   repeat (10) begin wait_clk(); end
                end
                end
             end
         3 : begin
                datain_r = datain;
                for (i = 0; i < 4; i=i+1) begin
                   enc_input(datain_r[(10*i)+:10]);
                   repeat (10) begin wait_clk(); end
                end
             end
      endcase
   end
end
endtask

task drive_data();
begin
   wait_refclk();
   while (1) begin
      case (drv_st_r)
         0 : begin drive_hi_z();      end
         1 : begin drive_fixed_low(); end
         2 : begin
               serial_data_10b_r = serial_data_10b;
               for (j = 0; j < 10; j=j+1) begin
                  wait_clk();
                  txp_r = serial_data_10b_r[j];
                  txn_r = ~serial_data_10b_r[j];
               end
             end
       endcase
   end
end
endtask

task set_drv_st(input integer drv);
begin
   wait_refclk();
   drv_st = drv;
end
endtask

endmodule
