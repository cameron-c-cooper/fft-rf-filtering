// Copyright (c) 2026 Cameron Cooper
// Use of this source code is governed by an MIT-style
// license that can be found in the LICENSE.txt file or at
// https://opensource.org/licenses/MIT.

import fft_pkg::complex_t;

// 256 pt radix 4 
module twiddle_rom #(
	parameter int N2 = 128,
	parameter int FRAC_BITS = 15,
	parameter int ADDR_WIDTH = 7,
	parameter int DATA_WIDTH = 32,
	parameter INIT_FILE = ""
) (
	input logic clk,
	input logic [ADDR_WIDTH-1:0] addr,
	output complex_t dout
);

	(* ramstyle = "M9K" *)
	logic [DATA_WIDTH-1:0] rom[0:(1<<ADDR_WIDTH)-1];

	initial begin
		if (INIT_FILE != "") begin
			$readmemh(INIT_FILE, rom);
		end
	end

	always_ff @(posedge clk) begin
		dout <= rom[addr]; // always have dout set to the addr
	end
endmodule
