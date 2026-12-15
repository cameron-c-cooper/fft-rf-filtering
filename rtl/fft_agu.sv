// Copyright (c) 2026 Cameron Cooper
// Use of this source code is governed by an MIT-style
// license that can be found in the LICENSE.txt file or at
// https://opensource.org/licenses/MIT.

module fft_agu #(
	parameter int M = 8, // log2(256)
	parameter int PIPE_LATENCY = 4 // TODO: Test this value
) (
	input logic clk,
	input logic rst_n,
	input logic start,
	input logic load_en,
	output logic [M-1:0] rd_addr_a,
	output logic [M-1:0] rd_addr_b,
	output logic [M-1:0] wr_addr_a,
	output logic [M-1:0] wr_addr_b,
	output logic [M-2:0] tw_addr,
	output logic rama_we,
	output logic ramb_we,
	output logic bank_sel,
	output logic rd_valid,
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

	logic is_loading;
	logic pipe_wr_valid;
	logic pipe_wr_bank_sel;
	logic [M-1:0] pipe_wr_addr_a;
	logic [M-1:0] pipe_wr_addr_b;

	logic [$clog2(PIPE_LATENCY+1)-1:0] drain_counter;
	logic [M-1:0] load_counter;
	logic [M-1:0] load_addr_rev;

	logic [$clog2(M)-1:0] stage_counter;
	logic [M-2:0] butterfly_counter;

	logic [M-1:0] addr_mask;
	logic [M-1:0] k_ext;

	logic [M-1:0] pipe_addr_a_sr [PIPE_LATENCY];
	logic [M-1:0] pipe_addr_b_sr [PIPE_LATENCY];
	logic pipe_bank_sr [PIPE_LATENCY];
	logic pipe_valid_sr [PIPE_LATENCY];

	logic [M-1:0] tw_addr_full;

	// bit reverse
	genvar gi;
	generate
		for (gi = 0; gi < M; gi++) begin : gen_bitrev
			assign load_addr_rev[gi] = load_counter[M-1-gi];
		end
	endgenerate

	always_comb begin
		addr_mask = (M'(1) << stage_counter) - M'(1);
		k_ext = M'(butterfly_counter);
		rd_addr_a = ((k_ext >> stage_counter) << (stage_counter + 1)) | (k_ext & addr_mask);
		rd_addr_b = rd_addr_a | (M'(1) << stage_counter);
		// tw_addr   = (butterfly_counter & ~addr_mask[M-2:0]) << (M - 1 - stage_counter);
		tw_addr_full = (k_ext & addr_mask) << (M - 1 - stage_counter);
		tw_addr = tw_addr_full[M-2:0];
	end

	// pipeline delay shift
	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			for (int i = 0; i < PIPE_LATENCY; i++) begin
				pipe_addr_a_sr[i] <= '0;
				pipe_addr_b_sr[i] <= '0;
				pipe_bank_sr[i] <= 1'b0;
				pipe_valid_sr[i] <= 1'b0;
			end
		end else begin
			pipe_addr_a_sr[0] <= rd_addr_a;
			pipe_addr_b_sr[0] <= rd_addr_b;
			pipe_bank_sr[0] <= bank_sel;
			pipe_valid_sr[0] <= rd_valid;
			for (int i = 1; i < PIPE_LATENCY; i++) begin
				pipe_addr_a_sr[i] <= pipe_addr_a_sr[i-1];
				pipe_addr_b_sr[i] <= pipe_addr_b_sr[i-1];
				pipe_bank_sr[i] <= pipe_bank_sr[i-1];
				pipe_valid_sr[i] <= pipe_valid_sr[i-1];
			end
		end
	end

	assign pipe_wr_addr_a = pipe_addr_a_sr[PIPE_LATENCY-1];
	assign pipe_wr_addr_b = pipe_addr_b_sr[PIPE_LATENCY-1];
	assign pipe_wr_bank_sel = pipe_bank_sr[PIPE_LATENCY-1];
	assign pipe_wr_valid = pipe_valid_sr[PIPE_LATENCY-1];

	always_comb begin
		is_loading = ((current_state == IDLE) || (current_state == LOAD)) && load_en;
		rama_we = is_loading || (pipe_wr_valid && (pipe_wr_bank_sel == 1'b1));
		ramb_we = pipe_wr_valid && (pipe_wr_bank_sel == 1'b0);
		wr_addr_a = is_loading ? load_addr_rev : pipe_wr_addr_a;
		wr_addr_b = pipe_wr_addr_b;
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
						load_counter <= {{(M-1){1'b0}}, 1'b1};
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
					if (!start) begin
						done <= 1'b0;
						current_state <= IDLE;
					end else begin
						done <= 1'b1;
					end
				end
				default: current_state <= IDLE;
			endcase
		end
	end
endmodule
