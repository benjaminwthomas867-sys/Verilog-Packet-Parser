`timescale 1ns/1ps

module parser_tb;
  reg         clk      = 1'b0;
  reg         valid_in = 1'b0;
  reg  [63:0] data     = 64'h0;
  wire [63:0] msg_data0;
  wire [63:0] msg_data1;
  wire [63:0] seq_num;
  wire        valid0;

  parser dut (
    .clk      (clk),
    .valid_in (valid_in),
    .data     (data),
    .msg_data0(msg_data0),
    .msg_data1(msg_data1),
    .seq_num  (seq_num),
    .valid0   (valid0)
  );

  localparam CLK_PERIOD = 10;
  always #(CLK_PERIOD/2) clk = ~clk;

  reg [8*256-1:0] hex_file;
  reg [8*1024-1:0] line;
  integer fd, log_fd, r, gap, i;
  integer words_sent = 0;
  integer line_no    = 0;
  integer cycle      = 0;
  reg [63:0] word;
  reg [7:0]  c0, c1;

  task first_chars;
    input  [8*1024-1:0] s;
    input  integer      len;
    output [7:0] a;
    output [7:0] b;
    integer k;
    reg found;
    begin
      a = 8'h00; b = 8'h00; found = 1'b0;
      for (k = len - 1; k >= 0 && !found; k = k - 1) begin
        if (!found && s[8*k +: 8] != 8'h00 && s[8*k +: 8] != " " &&
            s[8*k +: 8] != 8'h09 && s[8*k +: 8] != 8'h0A && s[8*k +: 8] != 8'h0D) begin
          a = s[8*k +: 8];
          b = (k > 0) ? s[8*(k-1) +: 8] : 8'h00;
          found = 1'b1;
        end
      end
    end
  endtask

  reg [63:0] wbuf  = 64'h0;
  integer    nbytes = 0;

  task send_word;
    input [63:0] w;
    begin

      @(negedge clk);
      data       = w;
      valid_in   = 1'b1;
      words_sent = words_sent + 1;
    end
  endtask

  task push_byte;
    input [7:0] b;
    begin
      wbuf   = {wbuf[55:0], b};
      nbytes = nbytes + 1;
      if (nbytes == 8) begin
        send_word(wbuf);
        wbuf   = 64'h0;
        nbytes = 0;
      end
    end
  endtask

  task flush_word;
    begin
      if (nbytes > 0) begin
        send_word(wbuf << (8 * (8 - nbytes)));  
        wbuf   = 64'h0;
        nbytes = 0;
      end
    end
  endtask

  task parse_line;
    input [8*1024-1:0] s;
    input integer      len;
    integer k, ndig;
    reg [63:0] val;
    reg [7:0]  ch;
    reg [3:0]  nib;
    reg        is_hex;
    begin
      ndig = 0; val = 64'h0;
      for (k = len - 1; k >= -1; k = k - 1) begin
        ch = (k >= 0) ? s[8*k +: 8] : " ";   
        is_hex = 1'b1;
        if      (ch >= "0" && ch <= "9") nib = ch - "0";
        else if (ch >= "a" && ch <= "f") nib = ch - "a" + 10;
        else if (ch >= "A" && ch <= "F") nib = ch - "A" + 10;
        else    is_hex = 1'b0;

        if (is_hex) begin
          val  = {val[59:0], nib};
          ndig = ndig + 1;
        end else if (ch != 8'h00 && ndig > 0) begin
          if (ndig <= 2) push_byte(val[7:0]);
          else begin flush_word; send_word(val); end
          ndig = 0; val = 64'h0;
        end
      end
    end
  endtask

  initial begin
    if (!$value$plusargs("HEX=%s", hex_file)) hex_file = "Itch_small.hex";
    if (!$value$plusargs("GAP=%d", gap))      gap      = 5;

    if (!$test$plusargs("NOVCD")) begin
      $dumpfile("parser_tb.vcd");
      $dumpvars(0, parser_tb);
    end

    log_fd = $fopen("parser_tb.log", "w");

    fd = $fopen(hex_file, "r");
    if (fd == 0) begin
      $display("ERROR: could not open input file '%0s'", hex_file);
      $finish;
    end
    $display("Reading packets from '%0s'", hex_file);

    repeat (2) @(negedge clk);

    while (!$feof(fd)) begin
      line = 0;
      r = $fgets(line, fd);
      line_no = line_no + 1;
      if (r != 0) begin
        first_chars(line, r, c0, c1);
        if (c0 == "/" && c1 == "/") begin
          flush_word;
        end else if (c0 == 8'h00 || c0 == "#" || c0 == "@") begin
          // blank, comment or address line: skip
        end else begin
          parse_line(line, r);
        end
      end
    end
    flush_word;   
    $fclose(fd);

    @(negedge clk);
    valid_in = 1'b0;
    data     = 64'h0;
    repeat (gap) @(negedge clk);

    $display("--------------------------------------------------------------");
    $display("Done: %0d words sent from '%0s'", words_sent, hex_file);
    $fdisplay(log_fd, "Done: %0d words sent", words_sent);
    $fclose(log_fd);
    $finish;
  end

  initial begin
    #1;
    $display("%6s | %1s | %16s | %16s | %16s | %16s | %2s | %s",
             "cycle", "v", "data_in", "msg_data0", "msg_data1", "seq_num", "v0", "state");
    $fdisplay(log_fd, "%6s | %1s | %16s | %16s | %16s | %16s | %2s | %s",
             "cycle", "v", "data_in", "msg_data0", "msg_data1", "seq_num", "v0", "state");
  end

  reg        v_q;
  reg [63:0] d_q;
  always @(posedge clk) begin
    v_q <= valid_in;   
    d_q <= data;
    cycle <= cycle + 1;
  end

  always @(posedge clk) begin
    #1;
    if (v_q) begin
      $display("%6d | %1b | %h | %h | %h | %h | %2b | cc=%0d len=%0d cnt=%0d",
               cycle, v_q, d_q, msg_data0, msg_data1, seq_num, valid0,
               dut.clock_count, dut.msg_length, dut.msg_count);
      $fdisplay(log_fd, "%6d | %1b | %h | %h | %h | %h | %2b | cc=%0d len=%0d cnt=%0d",
               cycle, v_q, d_q, msg_data0, msg_data1, seq_num, valid0,
               dut.clock_count, dut.msg_length, dut.msg_count);
    end
  end

  integer pkt_no = 0;
  always @(posedge clk) begin
    if (valid_in && dut.clock_count == 2) begin
      pkt_no = pkt_no + 1;
      $display("        >> packet %0d header (cycle %0d): seq=%0d msg_count=%0d first_msg_len=%0d%s",
               pkt_no, cycle, {dut.seq_num[63:16], data[63:48]}, data[47:32], data[31:16],
               (data[47:32] == 16'd0) ? "  [count 0: no messages, skipping packet]" : "");
      $fdisplay(log_fd, "        >> packet %0d header (cycle %0d): seq=%0d msg_count=%0d first_msg_len=%0d%s",
               pkt_no, cycle, {dut.seq_num[63:16], data[63:48]}, data[47:32], data[31:16],
               (data[47:32] == 16'd0) ? "  [count 0: no messages, skipping packet]" : "");
    end
  end

  initial begin
    #(CLK_PERIOD * 10_000_000);
    $display("ERROR: simulation timeout");
    $finish;
  end

endmodule
