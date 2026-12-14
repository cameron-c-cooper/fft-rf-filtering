// Copyright (c) 2026 Cameron Cooper
// Use of this source code is governed by an MIT-style
// license that can be found in the LICENSE.txt file or at
// https://opensource.org/licenses/MIT.

import fft_pkg::complex_t;


module fft_agu #(
	parameter int WLEN = 32,
	parameter int M = 8, // log2(256)
	parameter int PIPE_LATENCY = 4 // TODO: Test this value
) (
	input logic clk,
	input logic rst_n,
	input logic start,
	input logic load_en,
	input complex_t data_in,
	input logic rw_addr_en, // this signal to the address MUXs switches between the read and write addr inputs
	input logic bank_read_s, // s line that controls data read source to BFU
	input logic [M-1:0] load_data_addr,
	input logic [M-1:0] read_addr,
	input logic [M-1:0] write_addr,
	input complex_t x, // a block
	input complex_t y, // b block
	output logic [M-1:0] rd_addr_a,
	output logic [M-1:0] rd_addr_b,
	output logic [M-1:0] wr_addr_a,
	output logic [M-1:0] wr_addr_b,
	output logic [M-2:0] tw_addr,
	output logic rama_we,
	output logic ramb_we,
	output complex_t g, // a block
	output complex_t h, // b block
	output logic bank_sel,
	output logic done
);

	typedef enum logic [2:0] {
		IDLE = 	3'b000,
		LOAD =  3'b001,
		RUN = 	3'b010,
		DRAIN = 3'b011,
		DONE = 	3'b100
	} state_t;

	state_t current_state;

	logic rd_valid;
	logic [$clog2(PIPE_LATENCY+1)-1:0] drain_counter ;
	logic [M-1:0] load_counter;

	logic [2:0] stage_counter;
	logic [6:0] butterfly_counter;

	always_comb begin
		for (int i = 0; i < M; i++) begin
			load_addr_rev[i] = load_counter[M-1-i];
		end
	end

	always_comb begin
		is_loading = ((current_state == IDLE) || (current_state == LOAD)) && load_en;
		rama_we = is_loading || (pipe_wr_valid && (pipe_wr_bank_sel == 1'b1));
		wr_addr_a = is_loading ? load_addr_rev : pipe_wr_addr_a;
	end

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			stage_counter <= 3'b000;
			butterfly_counter <= 'b0;
			drain_counter <= '0;
			load_counter <= '0;
			bank_sel <= 1'b0;
			rd_valid <= 1'b0;
			done <= 1'b0;
			current_state <= IDLE;
		end else begin
			case (current_state)
				IDLE: begin
					stage_counter <= 0;
					butterfly_counter <= 0;
					drain_counter <= 0;
					bank_sel <= 0;
					rd_valid <= 0;
					done <= 0;
					if (start) begin
						load_counter <= 0;
						current_state <= RUN;
						rd_valid <= 1'b1;
					end else if (load_en) begin
						load_counter <= {{(M-1){1'B0}}, 1'b1};
						current_state <= LOAD;
					end else begin
						load_counter <= '0;
					end
				end
				LOAD: begin
					if (load_en) begin
						if (load_counter == (1 << M) - 1) begin
							load_counter <= '0;
							current_state <= IDLE;
						end else begin
							load_counter <= load_counter + 1'b1;
						end
					end
				end
				RUN: begin
					if (butterfly_counter == (1 << (M-1)) - 1) begin
						rd_valid <= 1'b0;
						butterfly_counter <= 'b0;
						drain_counter <= 1'b0;
						current_state <= DRAIN;
					end else begin
						butterfly_counter <=  butterfly_counter + 1'b1;
					end
				end
				DRAIN: begin
					rd_valid <= 1'b0;
					if (drain_counter == (PIPE_LATENCY - 1)) begin
						if (stage_counter == M-1) begin
							current_state <= DONE;
							done <= 1'b1;
						end else begin
							drain_counter <= 'b0;
							stage_counter <= stage_counter + 1'b1;
							bank_sel <= ~bank_sel;
							rd_valid <= 1'b1;
							current_state <= RUN;
						end
					end else begin
						drain_counter  <= drain_counter + 1'b1;
					end
				end
				DONE: begin
					done <= 1'b1;
					if (!start) begin
						current_state <= IDLE;
					end
				end
				default: current_state <= IDLE;
			endcase
		end
	end
endmodule
