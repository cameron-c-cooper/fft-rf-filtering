// Copyright (c) 2026 Cameron Cooper
// Use of this source code is governed by an MIT-style
// license that can be found in the LICENSE.txt file or at
// https://opensource.org/licenses/MIT.

import fft_pkg::complex_t;

module fft_core #(
	parameter int M = 8,
	parameter int DATA_WIDTH = 32,
	parameter int PIPE_LATENCY = 4,
	parameter TW_FILE = "tb/twiddle_rom.hex"
) (
	input logic clk,
	input logic rst_n,
	input logic start,
	input logic load_en,
	input complex_t data_in,
	input logic [M-1:0] out_addr,
	output complex_t data_out,
	output logic done
);
	// AGU interconnects
	logic [M-1:0] rd_addr_a;
	logic [M-1:0] rd_addr_b;
	logic [M-1:0] wr_addr_a;
	logic [M-1:0] wr_addr_b;
	logic [M-2:0] tw_addr;
	logic agu_rama_we;
	logic agu_ramb_we;
	logic bank_sel;
	logic bank_sel_d1;
	logic rd_valid;
	logic rd_valid_d1;

	// RAM A sigs
	logic rama_we_a;
	logic rama_we_b;
	logic [M-1:0] rama_addr_a;
	logic [M-1:0] rama_addr_b;
	complex_t rama_din_a;
	complex_t rama_din_b;
	complex_t rama_dout_a;
	complex_t rama_dout_b;

	// RAM B sigs
	logic ramb_we_a;
	logic ramb_we_b;
	logic [M-1:0] ramb_addr_a;
	logic [M-1:0] ramb_addr_b;
	complex_t ramb_din_a;
	complex_t ramb_din_b;
	complex_t ramb_dout_a;
	complex_t ramb_dout_b;

	complex_t bfu_x;
	complex_t bfu_y;
	complex_t bfu_w;
	complex_t bfu_g;
	complex_t bfu_h;

	// delay bank sel by a cycle to align with synch ram read output
	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			bank_sel_d1 <= 1'b0;
			rd_valid_d1 <= 1'b0;
		end else begin
			bank_sel_d1 <= bank_sel;
			rd_valid_d1 <= rd_valid;
		end
	end


	fft_agu #(
		.M (M),
		.PIPE_LATENCY (PIPE_LATENCY)
	) u_agu (
		.clk (clk),
		.rst_n (rst_n),
		.start (start),
		.load_en (load_en),
		.rd_addr_a (rd_addr_a),
		.rd_addr_b (rd_addr_b),
		.wr_addr_a (wr_addr_a),
		.wr_addr_b (wr_addr_b),
		.tw_addr (tw_addr),
		.rama_we (agu_rama_we),
		.ramb_we (agu_ramb_we),
		.bank_sel (bank_sel),
		.rd_valid (rd_valid),
		.done (done)
	);

	// ping pong ram MUX
	always_comb begin
		rama_we_a = 1'b0;
		rama_we_b = 1'b0;
		rama_addr_a = rd_addr_a;
		rama_addr_b = rd_addr_b;
		rama_din_a = bfu_g;
		rama_din_b = bfu_h;

		ramb_we_a = 1'b0;
		ramb_we_b = 1'b0;
		ramb_addr_a = rd_addr_a;
		ramb_addr_b = rd_addr_b;
		ramb_din_a = bfu_g;
		ramb_din_b = bfu_h;

		if (load_en) begin
			rama_we_a = agu_rama_we;
			rama_we_b = 1'b0;
			rama_addr_a = wr_addr_a;
			rama_din_a = data_in;
		end else if (done) begin
			// final spectrum bins go to out addfr
			if (M[0] == 1'b0) begin
				rama_addr_a = out_addr;
			end else begin
				ramb_addr_a = out_addr;
			end
		end else if (bank_sel == 1'b0) begin
			rama_addr_a = rd_addr_a;
			rama_addr_b = rd_addr_b;

			ramb_we_a = agu_ramb_we;
			ramb_we_b = agu_ramb_we;
			ramb_addr_a = wr_addr_a;
			ramb_addr_b = wr_addr_b;
			ramb_din_a = bfu_g;
			ramb_din_b = bfu_h;
		end else begin
			ramb_addr_a = rd_addr_a;
			ramb_addr_b = rd_addr_b;

			rama_we_a = agu_rama_we;
			rama_we_b = agu_rama_we;
			rama_addr_a = wr_addr_a;
			rama_addr_b = wr_addr_b;
			rama_din_a = bfu_g;
			rama_din_b = bfu_h;
		end
	end
	assign bfu_x = rd_valid_d1 ? (bank_sel_d1 ? ramb_dout_a : rama_dout_a) : '0;
	assign bfu_y = rd_valid_d1 ? (bank_sel_d1 ? ramb_dout_b : rama_dout_b) : '0;
	assign data_out = (M[0] == 1'b0) ? rama_dout_a : ramb_dout_a;

	sample_ram #(
		.DATA_WIDTH (DATA_WIDTH),
		.ADDR_WIDTH (M)
	) u_ram_a (
		.clk (clk),
		.we_a (rama_we_a),
		.addr_a (rama_addr_a),
		.din_a (rama_din_a),
		.we_b (rama_we_b),
		.addr_b (rama_addr_b),
		.din_b (rama_din_b),
		.dout_a (rama_dout_a),
		.dout_b (rama_dout_b)
	);
	sample_ram #(
		.DATA_WIDTH (DATA_WIDTH),
		.ADDR_WIDTH (M)
	) u_ram_b (
		.clk (clk),
		.we_a (ramb_we_a),
		.addr_a (ramb_addr_a),
		.din_a (ramb_din_a),
		.we_b (ramb_we_b),
		.addr_b (ramb_addr_b),
		.din_b (ramb_din_b),
		.dout_a (ramb_dout_a),
		.dout_b (ramb_dout_b)
	);

	twiddle_rom #(
		.DATA_WIDTH (DATA_WIDTH),
		.ADDR_WIDTH (M-1),
		.INIT_FILE (TW_FILE)
	) u_twiddle_rom (
		.clk (clk),
		.addr (tw_addr),
		.dout (bfu_w)
	);

	butterfly #(
		.ROUND_HALF_UP (1'b1)
	) u_butterfly (
		.clk (clk),
		.rst_n (rst_n),
		.valid_in (rd_valid_d1),
		.a (bfu_x),
		.b (bfu_y),
		.w (bfu_w),
		.out0 (bfu_g),
		.out1 (bfu_h),
		.valid_out ()
	);
endmodule

