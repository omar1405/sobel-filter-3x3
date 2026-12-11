// SPDX-License-Identifier: MIT
// -----------------------------------------------------------------------------
// sobel3x3_core
//   Sobel gradient magnitude of a 3x3 window.
//        Gx = [-1 0 1; -2 0 2; -1 0 1]     Gy = [-1 -2 -1; 0 0 0; 1 2 1]
//        |G| ~= |Gx| + |Gy|  (L1 norm), saturated to 2^DW-1.
//   THRESH > 0 turns the output into a binary edge map: 2^DW-1 if |G| >= THRESH,
//   else 0.
//
//   The weights are 1 and 2, so the datapath is adders and shifts only.
//   Pipeline: (1) column/row differences  (2) Gx, Gy  (3) |Gx|+|Gy|, clip.
//   Latency: 3 cycles. Throughput: one window per cycle.
//
//   Author : Omar Elsayed. First version 2023 (BEng FYP, UTM); revised 2026.
// -----------------------------------------------------------------------------
`timescale 1ns / 1ps
`default_nettype none

module sobel3x3_core #(
    parameter integer DW     = 8,
    parameter integer THRESH = 0
) (
    input  wire            clk,
    input  wire            rst_n,
    input  wire            in_valid,
    input  wire            in_sof,
    input  wire            in_eof,
    input  wire [9*DW-1:0] in_window,
    output reg             out_valid,
    output reg             out_sof,
    output reg             out_eof,
    output reg  [DW-1:0]   out_pixel
);
    localparam integer SW   = DW + 4;  // signed width of Gx/Gy: |G*| <= 4*(2^DW-1)
    localparam integer MAXV = (1 << DW) - 1;
    localparam integer TH   = (THRESH > 0) ? THRESH : 1;

    function signed [SW-1:0] sx;       // zero-extend pixel k to signed
        input [9*DW-1:0] w;
        input integer    k;
        sx = $signed({{(SW-DW){1'b0}}, w[k*DW +: DW]});
    endfunction

    // Stage 1: right-minus-left per row, bottom-minus-top per column.
    reg signed [SW-1:0] dx0, dx1, dx2, dy0, dy1, dy2;
    // Stage 2: gradients.
    reg signed [SW-1:0] gx, gy;
    reg [1:0] v, s, e;                  // valid/sof/eof of stages 1 and 2

    wire [SW-1:0] ax  = gx[SW-1] ? -gx : gx;
    wire [SW-1:0] ay  = gy[SW-1] ? -gy : gy;
    wire [SW:0]   mag = ax + ay;
    wire [DW-1:0] sat = (mag > MAXV[SW:0]) ? {DW{1'b1}} : mag[DW-1:0];

    always @(posedge clk) begin
        dx0 <= sx(in_window, 2) - sx(in_window, 0);
        dx1 <= sx(in_window, 5) - sx(in_window, 3);
        dx2 <= sx(in_window, 8) - sx(in_window, 6);
        dy0 <= sx(in_window, 6) - sx(in_window, 0);
        dy1 <= sx(in_window, 7) - sx(in_window, 1);
        dy2 <= sx(in_window, 8) - sx(in_window, 2);
        gx  <= dx0 + (dx1 <<< 1) + dx2;
        gy  <= dy0 + (dy1 <<< 1) + dy2;
        if (THRESH > 0)
            out_pixel <= (mag >= TH[SW:0]) ? {DW{1'b1}} : {DW{1'b0}};
        else
            out_pixel <= sat;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            {v, s, e} <= 6'd0;
            {out_valid, out_sof, out_eof} <= 3'b000;
        end else begin
            v <= {v[0], in_valid};
            s <= {s[0], in_sof};
            e <= {e[0], in_eof};
            {out_valid, out_sof, out_eof} <= {v[1], s[1], e[1]};
        end
    end
endmodule

`default_nettype wire
