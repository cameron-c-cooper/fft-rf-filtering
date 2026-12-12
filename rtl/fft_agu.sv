// Copyright (c) 2026 Cameron Cooper
// Use of this source code is governed by an MIT-style
// license that can be found in the LICENSE.txt file or at
// https://opensource.org/licenses/MIT.

import package fft_pkg::complex_t;

module fft_agu(
	parameter int WLEN = 32,
	parameter int M = 8, // log2(256)
) (
	input logic clk,
	input logic wren,
	input logic bank0_wren,
	input logic bank1_wren,
	input complex_t data_in,
	input logic rw_addr_en, // this signal to the address MUXs switches between the read and write addr inputs
	input logic bank_read_s, // s line that controls data read source to BFU
	input [5:0] load_data_addr,
	input [5:0] read_addr,
	input [5:0] write_addr,
	input complex_t x, // a block
	input complex_t y, // b block
	output complex_t g, // a block
	output complex_t h // b block
);

	logic [2:0] stage_counter;
	logic [6:0] butterfly_counter;

endmodule
