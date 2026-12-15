// Copyright (c) 2026 Cameron Cooper
// Use of this source code is governed by an MIT-style
// license that can be found in the LICENSE.txt file or at
// https://opensource.org/licenses/MIT.
//
module sample_ram #(
	parameter int DATA_WIDTH = 32,
	parameter int ADDR_WIDTH = 8,
	parameter string INIT_FILE = ""
) (
	input logic clk,
	input logic we_a,
	input logic [ADDR_WIDTH-1:0] addr_a,
	input logic [DATA_WIDTH-1:0] din_a,
	input logic we_b,
	input logic [ADDR_WIDTH-1:0] addr_b,
	input logic [DATA_WIDTH-1:0] din_b,
	output logic [DATA_WIDTH-1:0] dout_a,
	output logic [DATA_WIDTH-1:0] dout_b
);
	(* ramstyle = "M9K" *)
	logic [DATA_WIDTH-1:0] mem[0:(1<<ADDR_WIDTH)-1];

	initial begin
		if (INIT_FILE != "") begin
			$readmemh(INIT_FILE, mem);
		end else begin
			for (int i = 0; i < (1 << ADDR_WIDTH); i++) begin
				mem[i] = '0;
			end
			dout_a = '0;
			dout_b = '0;
		end
	end

	always_ff @(posedge clk) begin
		if (we_a) begin
			mem[addr_a] <= din_a;
		end
		dout_a <= mem[addr_a];
	end

	always_ff @(posedge clk) begin
		if (we_b) begin
			mem[addr_b] <= din_b;
		end
		dout_b <= mem[addr_b];
	end
endmodule
