// Copyright (c) 2026 Cameron Cooper
// Use of this source code is governed by an MIT-style
// license that can be found in the LICENSE.txt file or at
// https://opensource.org/licenses/MIT.

import fft_package::complex_t;

module butterfly #(
	parameter int W = 16,
	parameter int FRAC_BITS = 15,
	parameter bit ROUND_HALF_UP = 1'b0,
	parameter bit SCALE_BY_2 = 1'b1
) (
	input logic clk,
	input logic rst_n,
	input logic valid_in,
	input complex_t a,
	input complex_t b,
	input complex_t w,
	output complex_t out0,
	output complex_t out1,
	output logic valid_out
);

	logic [2:0] valid_pipe;

	logic signed [W-1:0] a_re_d1, a_im_d1;
	logic signed [W-1:0] a_re_d2, a_im_d2;

	logic signed [2*W-1:0] p1, p2, p3, p4;

	logic signed [2*W:0] bw_re_full, bw_im_full;
	logic signed [2*W:0] bw_re_rnd, bw_im_rnd;
	complex_t bw;

	// guard bit
	logic signed [W:0] sum_re, sum_im;
	logic signed [W:0] diff_re, diff_im;

	localparam logic signed [2*W:0] ROUND_BIAS = ROUND_HALF_UP 
		? ((2*W+1)'(1) <<< (FRAC_BITS- 1)) : '0;

	// partial products + A path delay
	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			valid_pipe <= 3'b000;
			a_re_d1 <= '0;
			a_im_d1 <= '0;
			p1 <= '0;
			p2 <= '0;
			p3 <= '0;
			p4 <= '0;
		end else begin
			valid_pipe <= {valid_pipe[1:0], valid_in};
			a_re_d1 <= a.re;
			a_im_d1 <= a.im;
			p1 <= b.re * w.re;
			p2 <= b.im * w.im;
			p3 <= b.re * w.im;
			p4 <= b.im * w.re;
		end
	end

	always_comb begin
		bw_re_full = p1 - p2;
		bw_im_full = p3 + p4;
		bw_re_rnd = bw_re_full + ROUND_BIAS;
		bw_im_rnd = bw_im_full + ROUND_BIAS;
	end

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			a_re_d2 <= '0;
			a_im_d2 <= '0;
			bw.re <= '0;
			bw.im <= '0;
		end else begin
			a_re_d2 <= a_re_d1;
			a_im_d2 <= a_im_d1;
			/* verilator lint_off UNUSEDSIGNAL */
			bw.re <= signed'(bw_re_rnd[W + FRAC_BITS - 1 : FRAC_BITS]);
			bw.im <= signed'(bw_im_rnd[W + FRAC_BITS - 1 : FRAC_BITS]);
			/* verilator lint_on UNUSEDSIGNAL */
		end
	end

	always_comb begin
		sum_re  = $signed({a_re_d2[W-1], a_re_d2}) + $signed({bw.re[W-1], bw.re});
		sum_im  = $signed({a_im_d2[W-1], a_im_d2}) + $signed({bw.im[W-1], bw.im});
		diff_re = $signed({a_re_d2[W-1], a_re_d2}) - $signed({bw.re[W-1], bw.re});
		diff_im = $signed({a_im_d2[W-1], a_im_d2}) - $signed({bw.im[W-1], bw.im});
	end
	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			out0.re <= '0;
			out0.im <= '0;
			out1.re <= '0;
			out1.im <= '0;
		end else begin
			if (SCALE_BY_2) begin
				out0.re <= signed'(sum_re[W:1]);
				out0.im <= signed'(sum_im[W:1]);
				out1.re <= signed'(diff_re[W:1]);
				out1.im <= signed'(diff_im[W:1]);
			end else begin
				out0.re <= signed'(sum_re[W-1:0]);
				out0.im <= signed'(sum_im[W-1:0]);
				out1.re <= signed'(diff_re[W-1:0]);
				out1.im <= signed'(diff_im[W-1:0]);
			end
		end
	end
	assign valid_out = valid_pipe[2];
endmodule
