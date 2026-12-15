`timescale 1ns / 1ps

import fft_pkg::*;

module tb_fft_core;

	localparam int M             = 8;
	localparam int N             = 1 << M;
	localparam int DATA_WIDTH    = 32;
	localparam int PIPE_LATENCY  = 4;
	localparam int TOLERANCE_LSB = 2;
	localparam time CLK_PERIOD   = 20ns;

	localparam INPUT_FILE  = "tb/qam_input.hex";
	localparam GOLDEN_FILE = "tb/golden_fft.hex";
	localparam TW_FILE     = "tb/twiddle_rom.hex";

	logic                  clk;
	logic                  rst_n;
	logic                  start;
	logic                  load_en;
	complex_t              data_in;
	logic [M-1:0]          out_addr;
	complex_t              data_out;
	logic                  done;

	logic [DATA_WIDTH-1:0] stim_mem   [0:N-1];
	logic [DATA_WIDTH-1:0] golden_mem [0:N-1];

	int error_count;
	int max_err_re;
	int max_err_im;

	fft_core #(
		.M            (M),
		.DATA_WIDTH   (DATA_WIDTH),
		.PIPE_LATENCY (PIPE_LATENCY),
		.TW_FILE      (TW_FILE)
	) dut (
		.clk      (clk),
		.rst_n    (rst_n),
		.start    (start),
		.load_en  (load_en),
		.data_in  (data_in),
		.out_addr (out_addr),
		.data_out (data_out),
		.done     (done)
	);

	initial clk = 1'b0;
	always #(CLK_PERIOD / 2) clk = ~clk;

	function automatic int abs_diff(input logic signed [15:0] a, input logic signed [15:0] b);
		int diff;
		diff = int'(a) - int'(b);
		return (diff < 0) ? -diff : diff;
	endfunction

	task automatic apply_reset();
		rst_n       <= 1'b0;
		start       <= 1'b0;
		load_en     <= 1'b0;
		data_in     <= '0;
		out_addr    <= '0;
		error_count  = 0;
		max_err_re   = 0;
		max_err_im   = 0;
		repeat (4) @(posedge clk);
		rst_n <= 1'b1;
		@(posedge clk);
	endtask

	task automatic stream_inputs();
		for (int i = 0; i < N; i++) begin
			load_en <= 1'b1;
			data_in <= stim_mem[i];
			@(posedge clk);
		end
		load_en <= 1'b0;
		data_in <= '0;
		@(posedge clk);
	endtask

	task automatic verify_outputs();
		logic signed [15:0] dut_re;
		logic signed [15:0] dut_im;
		logic signed [15:0] exp_re;
		logic signed [15:0] exp_im;
		int err_re;
		int err_im;

		for (int k = 0; k < N; k++) begin
			out_addr <= M'(k);
			@(posedge clk);
			#1;

			dut_re = data_out[31:16];
			dut_im = data_out[15:0];
			exp_re = golden_mem[k][31:16];
			exp_im = golden_mem[k][15:0];

			err_re = abs_diff(dut_re, exp_re);
			err_im = abs_diff(dut_im, exp_im);

			if (err_re > max_err_re) max_err_re = err_re;
			if (err_im > max_err_im) max_err_im = err_im;

			if (err_re > TOLERANCE_LSB || err_im > TOLERANCE_LSB || (^data_out === 1'bx)) begin
				$error("Bin %0d mismatch: DUT=(%0d, %0d) [0x%08h], Golden=(%0d, %0d) [0x%08h], diff=(%0d, %0d)",
					k, dut_re, dut_im, data_out, exp_re, exp_im, golden_mem[k], err_re, err_im);
				error_count++;
			end
		end
	endtask

	initial begin
		$dumpfile("build/fft_core.vcd");
		$dumpvars(0, tb_fft_core);

		$readmemh(INPUT_FILE, stim_mem);
		$readmemh(GOLDEN_FILE, golden_mem);

		apply_reset();
		stream_inputs();

		start <= 1'b1;
		wait (done === 1'b1);
		@(posedge clk);
		#1;

		verify_outputs();

		start <= 1'b0;
		@(posedge clk);
		#1;

		if (done !== 1'b0) begin
			$error("done did not clear after start was deasserted");
			error_count++;
		end

		$display("");
		$display("Max LSB error: Re = %0d LSB, Im = %0d LSB (Tolerance = %0d LSB)",
			max_err_re, max_err_im, TOLERANCE_LSB);
		if (error_count == 0) begin
			$display("[PASS] All %0d FFT output bins matched Python golden reference", N);
		end else begin
			$display("[FAIL] %0d bin(s) exceeded tolerance", error_count);
		end
		$display("");

		$finish;
	end

endmodule
