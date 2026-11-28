/*
 * Rotating wireframe "Pringle" (hyperbolic paraboloid) for Tiny VGA PMOD
 * Based on the Tiny Tapeout VGA example by Uri Shaked
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

/* verilator lint_off DECLFILENAME */
/* verilator lint_off WIDTH */
/* verilator lint_off UNUSED */
/* verilator lint_off BLKSEQ */

module tt_um_vga_example(
  input  wire [7:0] ui_in,
  output wire [7:0] uo_out,
  input  wire [7:0] uio_in,
  output wire [7:0] uio_out,
  output wire [7:0] uio_oe,
  input  wire       ena,
  input  wire       clk,
  input  wire       rst_n
);

  wire hsync, vsync;
  wire [1:0] R, G, B;
  wire video_active;
  wire [9:0] pix_x;
  wire [9:0] pix_y;

  assign uo_out = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};
  assign uio_out = 0;
  assign uio_oe  = 0;
  wire _unused_ok = &{ena, ui_in, uio_in};

  hvsync_generator hvsync_gen(
    .clk(clk), .reset(~rst_n), .hsync(hsync), .vsync(vsync),
    .display_on(video_active), .hpos(pix_x), .vpos(pix_y)
  );

  // hit[0] = interior mesh pixel, hit[1] = rim pixel
  wire [1:0] hit;

  chip_renderer chip (
    .clk(clk), .reset(~rst_n), .pix_x(pix_x), .pix_y(pix_y), .hit(hit)
  );

  // rim = yellow, mesh = orange
  assign R = video_active && (hit != 0) ? 2'b11 : 2'b00;
  assign G = video_active && hit[1] ? 2'b11 : (video_active && hit[0] ? 2'b01 : 2'b00);
  assign B = 2'b00;

endmodule


/*
 * Wireframe renderer (no framebuffer), same scheme as the cube:
 *   per frame (vblank)  : project both ends of each edge, order top->bottom,
 *                         serial-divide for the slope dx/dy (8.8 fixed point)
 *   per line  (hblank)  : pipeline computes each edge's pixel span on the next line
 *   per pixel           : compare x against all edge spans
 *
 * Shape: height = H*(u^2 - v^2) over an elliptical footprint (x = A*u, depth = B*v),
 * stored with the chip's axis along model Y, so it spins like a top about Y,
 * sampled as 2 rings x 8 points plus spokes = 32 edges.
 * The vertex positions are a constant ROM (pixel units); rotation is
 *   X = (x*ca + z*sa) / 64
 *   Y = (y*cb + x*p1 - z*p2) / 64       p1 = sa*sb/64, p2 = ca*sb/64
 * i.e. spin about Y by angle a, tilt about X by angle b, orthographic.
 */
module chip_renderer #(
  parameter [15:0] A_SPEED = 16'd300,    // spin speed (angle units per frame)
  parameter [15:0] B_SPEED = 16'd0,      // tilt drift speed (0 = fixed tilt)
  parameter [7:0]  TILT    = 8'd30       // initial tilt, 256 = full turn
)(
  input  wire       clk,
  input  wire       reset,
  input  wire [9:0] pix_x,
  input  wire [9:0] pix_y,
  output reg  [1:0] hit
);

  localparam NE = 32;

  // ---------------------------------------------------------------- sine ---
  function signed [7:0] sin64(input [7:0] a);
    reg [6:0] idx;
    reg [6:0] t;
    begin
      idx = a[6] ? (7'd64 - {1'b0, a[5:0]}) : {1'b0, a[5:0]};
      case (idx)
        7'd0: t = 7'd0;
        7'd1: t = 7'd2;
        7'd2: t = 7'd3;
        7'd3: t = 7'd5;
        7'd4: t = 7'd6;
        7'd5: t = 7'd8;
        7'd6: t = 7'd9;
        7'd7: t = 7'd11;
        7'd8: t = 7'd12;
        7'd9: t = 7'd14;
        7'd10: t = 7'd16;
        7'd11: t = 7'd17;
        7'd12: t = 7'd19;
        7'd13: t = 7'd20;
        7'd14: t = 7'd22;
        7'd15: t = 7'd23;
        7'd16: t = 7'd24;
        7'd17: t = 7'd26;
        7'd18: t = 7'd27;
        7'd19: t = 7'd29;
        7'd20: t = 7'd30;
        7'd21: t = 7'd32;
        7'd22: t = 7'd33;
        7'd23: t = 7'd34;
        7'd24: t = 7'd36;
        7'd25: t = 7'd37;
        7'd26: t = 7'd38;
        7'd27: t = 7'd39;
        7'd28: t = 7'd41;
        7'd29: t = 7'd42;
        7'd30: t = 7'd43;
        7'd31: t = 7'd44;
        7'd32: t = 7'd45;
        7'd33: t = 7'd46;
        7'd34: t = 7'd47;
        7'd35: t = 7'd48;
        7'd36: t = 7'd49;
        7'd37: t = 7'd50;
        7'd38: t = 7'd51;
        7'd39: t = 7'd52;
        7'd40: t = 7'd53;
        7'd41: t = 7'd54;
        7'd42: t = 7'd55;
        7'd43: t = 7'd56;
        7'd44: t = 7'd56;
        7'd45: t = 7'd57;
        7'd46: t = 7'd58;
        7'd47: t = 7'd59;
        7'd48: t = 7'd59;
        7'd49: t = 7'd60;
        7'd50: t = 7'd60;
        7'd51: t = 7'd61;
        7'd52: t = 7'd61;
        7'd53: t = 7'd62;
        7'd54: t = 7'd62;
        7'd55: t = 7'd62;
        7'd56: t = 7'd63;
        7'd57: t = 7'd63;
        7'd58: t = 7'd63;
        7'd59: t = 7'd64;
        7'd60: t = 7'd64;
        7'd61: t = 7'd64;
        7'd62: t = 7'd64;
        7'd63: t = 7'd64;
        7'd64: t = 7'd64;
        default: t = 7'd0;
      endcase
      sin64 = a[7] ? -$signed({1'b0, t}) : $signed({1'b0, t});
    end
  endfunction

  // ---------------------------------------------------------------- ROMs ---
  function [23:0] vert_rom(input [5:0] v);      // {x,y,z} signed bytes
    case (v)
      6'd0: vert_rom = 24'h000000;
      6'd1: vert_rom = 24'h32f500;
      6'd2: vert_rom = 24'h230019;
      6'd3: vert_rom = 24'h000b23;
      6'd4: vert_rom = 24'hdd0019;
      6'd5: vert_rom = 24'hcef500;
      6'd6: vert_rom = 24'hdd00e7;
      6'd7: vert_rom = 24'h000bdd;
      6'd8: vert_rom = 24'h2300e7;
      6'd9: vert_rom = 24'h64d300;
      6'd10: vert_rom = 24'h470031;
      6'd11: vert_rom = 24'h002d46;
      6'd12: vert_rom = 24'hb90031;
      6'd13: vert_rom = 24'h9cd300;
      6'd14: vert_rom = 24'hb900cf;
      6'd15: vert_rom = 24'h002dba;
      6'd16: vert_rom = 24'h4700cf;
      default: vert_rom = 24'h000000;
    endcase
  endfunction

  function [11:0] edge_rom(input [5:0] e);      // {vertex b, vertex a}
    case (e)
      6'd0: edge_rom = {6'd2, 6'd1};
      6'd1: edge_rom = {6'd3, 6'd2};
      6'd2: edge_rom = {6'd4, 6'd3};
      6'd3: edge_rom = {6'd5, 6'd4};
      6'd4: edge_rom = {6'd6, 6'd5};
      6'd5: edge_rom = {6'd7, 6'd6};
      6'd6: edge_rom = {6'd8, 6'd7};
      6'd7: edge_rom = {6'd1, 6'd8};
      6'd8: edge_rom = {6'd10, 6'd9};
      6'd9: edge_rom = {6'd11, 6'd10};
      6'd10: edge_rom = {6'd12, 6'd11};
      6'd11: edge_rom = {6'd13, 6'd12};
      6'd12: edge_rom = {6'd14, 6'd13};
      6'd13: edge_rom = {6'd15, 6'd14};
      6'd14: edge_rom = {6'd16, 6'd15};
      6'd15: edge_rom = {6'd9, 6'd16};
      6'd16: edge_rom = {6'd1, 6'd0};
      6'd17: edge_rom = {6'd9, 6'd1};
      6'd18: edge_rom = {6'd2, 6'd0};
      6'd19: edge_rom = {6'd10, 6'd2};
      6'd20: edge_rom = {6'd3, 6'd0};
      6'd21: edge_rom = {6'd11, 6'd3};
      6'd22: edge_rom = {6'd4, 6'd0};
      6'd23: edge_rom = {6'd12, 6'd4};
      6'd24: edge_rom = {6'd5, 6'd0};
      6'd25: edge_rom = {6'd13, 6'd5};
      6'd26: edge_rom = {6'd6, 6'd0};
      6'd27: edge_rom = {6'd14, 6'd6};
      6'd28: edge_rom = {6'd7, 6'd0};
      6'd29: edge_rom = {6'd15, 6'd7};
      6'd30: edge_rom = {6'd8, 6'd0};
      6'd31: edge_rom = {6'd16, 6'd8};
      default: edge_rom = 12'h000;
    endcase
  endfunction

  // ------------------------------------------------------ rotation state ---
  reg  [15:0] ang_a, ang_b;
  reg  signed [7:0] sa, ca, sb, cb, p1, p2;
  wire signed [15:0] m_p1 = sa * sb;
  wire signed [15:0] m_p2 = ca * sb;

  wire tick = (pix_y == 10'd480) && (pix_x == 10'd0);

  always @(posedge clk) begin
    if (reset) begin
      ang_a <= 0;  ang_b <= {TILT, 8'd0};
      sa <= 0;  ca <= 8'sd64;  sb <= 0;  cb <= 8'sd64;
    end else if (tick) begin
      ang_a <= ang_a + A_SPEED;
      ang_b <= ang_b + B_SPEED;
      sa <= sin64(ang_a[15:8]);
      ca <= sin64(ang_a[15:8] + 8'd64);
      sb <= sin64(ang_b[15:8]);
      cb <= sin64(ang_b[15:8] + 8'd64);
    end
    p1 <= m_p1[13:6];
    p2 <= m_p2[13:6];
  end

  // ----------------------------------------------------- vertex projector ---
  reg [5:0] vsel;
  wire [23:0] vrom = vert_rom(vsel);
  wire signed [7:0] vxx = vrom[23:16];
  wire signed [7:0] vyy = vrom[15:8];
  wire signed [7:0] vzz = vrom[7:0];
  wire signed [17:0] px = (vxx * ca + vzz * sa) >>> 6;
  wire signed [17:0] py = (vyy * cb + vxx * p1 - vzz * p2) >>> 6;
  wire signed [10:0] vox = 11'sd320 + px;
  wire signed [10:0] voy = 11'sd240 + py;

  // ------------------------------------------------ per-frame edge setup ---
  reg [9:0] e_x0 [0:NE-1];
  reg [9:0] e_y0 [0:NE-1];
  reg [9:0] e_y1 [0:NE-1];
  reg signed [18:0] e_sl [0:NE-1];

  localparam S_IDLE=3'd0, S_FA=3'd1, S_FB=3'd2, S_LOAD=3'd3, S_DIV=3'd4, S_NEXT=3'd5;
  reg [2:0]  st;
  reg [5:0]  s_e;
  reg [4:0]  s_cnt;
  reg [17:0] d_n, d_q;
  reg [9:0]  d_d;
  reg [10:0] d_r;
  reg        d_neg;
  reg signed [10:0] xa, ya, xb, yb;

  wire [11:0] erom = edge_rom(s_e);

  wire swap = (ya > yb);
  wire signed [10:0] sx0 = swap ? xb : xa;
  wire signed [10:0] sx1 = swap ? xa : xb;
  wire signed [10:0] sy0 = swap ? yb : ya;
  wire signed [10:0] sy1 = swap ? ya : yb;
  wire signed [10:0] sdx = sx1 - sx0;
  wire [9:0]  sdy = sy1[9:0] - sy0[9:0];
  wire [10:0] adx = sdx[10] ? -sdx : sdx;

  wire [10:0] r_next = {d_r[9:0], d_n[17]};
  wire        ge     = (r_next >= {1'b0, d_d});
  wire [17:0] q_fin  = {d_q[16:0], ge};

  always @* vsel = (st == S_FB) ? erom[11:6] : erom[5:0];

  always @(posedge clk) begin
    if (reset) begin
      st <= S_IDLE;  s_e <= 0;
    end else begin
      case (st)
        S_IDLE: if (pix_y == 10'd480 && pix_x == 10'd16) begin
                  s_e <= 0;  st <= S_FA;
                end
        S_FA: begin xa <= vox; ya <= voy; st <= S_FB; end   // endpoint a
        S_FB: begin xb <= vox; yb <= voy; st <= S_LOAD; end  // endpoint b
        S_LOAD: begin
                  e_x0[s_e] <= sx0[9:0];
                  e_y0[s_e] <= sy0[9:0];
                  e_y1[s_e] <= sy1[9:0];
                  d_neg     <= sdx[10];
                  if (sdy == 0) begin
                    e_sl[s_e] <= {{8{sdx[10]}}, sdx};                // horizontal: plain dx
                    st <= S_NEXT;
                  end else begin
                    d_n <= {adx[9:0], 8'b0};
                    d_d <= sdy;
                    d_q <= 0;  d_r <= 0;  s_cnt <= 0;
                    st <= S_DIV;
                  end
                end
        S_DIV: begin
                  d_r   <= ge ? (r_next - {1'b0, d_d}) : r_next;
                  d_q   <= {d_q[16:0], ge};
                  d_n   <= d_n << 1;
                  s_cnt <= s_cnt + 1;
                  if (s_cnt == 5'd17) begin
                    e_sl[s_e] <= d_neg ? -$signed({1'b0, q_fin}) : $signed({1'b0, q_fin});
                    st <= S_NEXT;
                  end
                end
        S_NEXT: begin
                  if (s_e == NE-1) st <= S_IDLE;
                  else begin s_e <= s_e + 1; st <= S_FA; end
                end
        default: st <= S_IDLE;
      endcase
    end
  end

  // -------------------------------------- per-scanline span computation ---
  reg [9:0]  e_lo [0:NE-1];
  reg [9:0]  e_hi [0:NE-1];
  reg [NE-1:0] e_v;

  wire [9:0] yn  = (pix_y == 10'd524) ? 10'd0 : pix_y + 10'd1;
  wire       ld  = (pix_x >= 10'd640) && (pix_x < 10'd640 + NE);
  wire [5:0] li  = pix_x[5:0];              // 640 is a multiple of 64

  reg        s1_v;
  reg [5:0]  s1_i;
  reg [9:0]  s1_x0, s1_y0, s1_y1;
  reg signed [18:0] s1_sl;

  always @(posedge clk) begin
    s1_v  <= ld;
    s1_i  <= li;
    s1_x0 <= e_x0[li];
    s1_y0 <= e_y0[li];
    s1_y1 <= e_y1[li];
    s1_sl <= e_sl[li];
  end

  wire [9:0] dy0  = yn - s1_y0;
  wire [9:0] yn1  = yn + 10'd1;
  wire [9:0] ymid = (yn1 <= s1_y1) ? yn1 : s1_y1;
  wire [9:0] dy1  = ymid - s1_y0;
  wire       inr  = (yn >= s1_y0) && (yn <= s1_y1);
  wire signed [10:0] t0 = {1'b0, dy0};
  wire signed [10:0] t1 = {1'b0, dy1};
  wire signed [29:0] m0 = t0 * s1_sl;
  wire signed [29:0] m1 = t1 * s1_sl;

  reg        s2_v, s2_ok, s2_h;
  reg [5:0]  s2_i;
  reg [9:0]  s2_x0;
  reg signed [18:0] s2_sl;
  reg signed [29:0] s2_m0, s2_m1;

  always @(posedge clk) begin
    s2_v  <= s1_v;
    s2_i  <= s1_i;
    s2_ok <= inr;
    s2_h  <= (s1_y0 == s1_y1);
    s2_x0 <= s1_x0;
    s2_sl <= s1_sl;
    s2_m0 <= m0;
    s2_m1 <= m1;
  end

  wire signed [11:0] x0e = $signed({2'b00, s2_x0});
  wire signed [29:0] x0w = {{18{x0e[11]}}, x0e};
  wire signed [29:0] slw = {{11{s2_sl[18]}}, s2_sl};
  wire signed [29:0] xsa_w = x0w + (s2_m0 >>> 8);
  wire signed [29:0] xsb_w = s2_h ? (x0w + slw) : (x0w + (s2_m1 >>> 8));
  wire signed [11:0] xsa = xsa_w[11:0];
  wire signed [11:0] xsb = xsb_w[11:0];
  wire signed [11:0] lo  = (xsa < xsb) ? xsa : xsb;
  wire signed [11:0] hi  = (xsa < xsb) ? xsb : xsa;

  always @(posedge clk) begin
    if (reset) begin
      e_v <= 0;
    end else if (s2_v) begin
      e_lo[s2_i] <= lo[9:0];
      e_hi[s2_i] <= hi[9:0] + 10'd1;        // 2 pixel thick lines
      e_v[s2_i]  <= s2_ok;
    end
  end

  // ------------------------------------------------- per-pixel hit test ---
  integer k;
  reg [NE-1:0] eh;
  always @* begin
    for (k = 0; k < NE; k = k + 1)
      eh[k] = e_v[k] && (pix_x >= e_lo[k]) && (pix_x <= e_hi[k]);
    // edges 8..15 form the outer rim
    hit[1] = |eh[15:8];
    hit[0] = (|eh[7:0]) | (|eh[NE-1:16]);
  end

endmodule


`ifndef HVSYNC_GENERATOR_H
`define HVSYNC_GENERATOR_H

module hvsync_generator(clk, reset, hsync, vsync, display_on, hpos, vpos);

  input clk;
  input reset;
  output reg hsync, vsync;
  output display_on;
  output reg [9:0] hpos;
  output reg [9:0] vpos;

  parameter H_DISPLAY       = 640;
  parameter H_BACK          =  48;
  parameter H_FRONT         =  16;
  parameter H_SYNC          =  96;
  parameter V_DISPLAY       = 480;
  parameter V_TOP           =  33;
  parameter V_BOTTOM        =  10;
  parameter V_SYNC          =   2;
  parameter H_SYNC_START    = H_DISPLAY + H_FRONT;
  parameter H_SYNC_END      = H_DISPLAY + H_FRONT + H_SYNC - 1;
  parameter H_MAX           = H_DISPLAY + H_BACK + H_FRONT + H_SYNC - 1;
  parameter V_SYNC_START    = V_DISPLAY + V_BOTTOM;
  parameter V_SYNC_END      = V_DISPLAY + V_BOTTOM + V_SYNC - 1;
  parameter V_MAX           = V_DISPLAY + V_TOP + V_BOTTOM + V_SYNC - 1;

  wire hmaxxed = (hpos == H_MAX) || reset;
  wire vmaxxed = (vpos == V_MAX) || reset;

  always @(posedge clk)
  begin
    hsync <= ~(hpos>=H_SYNC_START && hpos<=H_SYNC_END);
    if(hmaxxed)
      hpos <= 0;
    else
      hpos <= hpos + 1;
  end

  always @(posedge clk)
  begin
    vsync <= ~(vpos>=V_SYNC_START && vpos<=V_SYNC_END);
    if(hmaxxed)
      if (vmaxxed)
        vpos <= 0;
      else
        vpos <= vpos + 1;
  end

  assign display_on = (hpos<H_DISPLAY) && (vpos<V_DISPLAY);

endmodule

`endif
