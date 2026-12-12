`timescale 1ns / 1ps

import fft_package::complex_t;

module tb_butterfly;
	localparam int W             = 16;
	localparam int FRAC          = 15;
	localparam bit ROUND_HALF_UP = 1'b0;
	localparam bit SCALE_BY_2    = 1'b1;

	logic     clk;
	logic     rst_n;
	logic     valid_in;
	complex_t a;
	complex_t b;
	complex_t w;
	complex_t out0;
	complex_t out1;
	logic     valid_out;

	butterfly #(
		.W            (W),
		.FRAC_BITS    (FRAC),
		.ROUND_HALF_UP(ROUND_HALF_UP),
		.SCALE_BY_2   (SCALE_BY_2)
	) dut (
		.clk      (clk),
		.rst_n    (rst_n),
		.valid_in (valid_in),
		.a        (a),
		.b        (b),
		.w        (w),
		.valid_out(valid_out),
		.out0     (out0),
		.out1     (out1)
	);

	initial clk = 1'b0;
	always #10 clk = ~clk;

	logic signed [W-1:0] exp_y0_re_q[$];
	logic signed [W-1:0] exp_y0_im_q[$];
	logic signed [W-1:0] exp_y1_re_q[$];
	logic signed [W-1:0] exp_y1_im_q[$];

	int test_count  = 0;
	int error_count = 0;

	function automatic complex_t make_complex(
		input logic signed[W-1:0] re_val,
		input logic signed[W-1:0] im_val
	);
		complex_t res;
		res.re = re_val;
		res.im = im_val;
		return res;
	endfunction

	// Task instead of function so Icarus Verilog allows output arguments
	task automatic calc_expected(
		input  complex_t fa,
		input  complex_t fb,
		input  complex_t fw,
		output complex_t y0,
		output complex_t y1
	);
		logic signed [2*W:0] bw_r, bw_i, bias;
		logic signed [W-1:0] bw_r_q, bw_i_q;
		logic signed [W:0]   s_r, s_i, d_r, d_i;

		bias = ROUND_HALF_UP ? ((2*W+1)'(1) <<< (FRAC - 1)) : '0;
		bw_r = (fb.re * fw.re) - (fb.im * fw.im) + bias;
		bw_i = (fb.re * fw.im) + (fb.im * fw.re) + bias;

		bw_r_q = signed'(bw_r[W + FRAC - 1 : FRAC]);
		bw_i_q = signed'(bw_i[W + FRAC - 1 : FRAC]);

		s_r = $signed({fa.re[W-1], fa.re}) + $signed({bw_r_q[W-1], bw_r_q});
		s_i = $signed({fa.im[W-1], fa.im}) + $signed({bw_i_q[W-1], bw_i_q});
		d_r = $signed({fa.re[W-1], fa.re}) - $signed({bw_r_q[W-1], bw_r_q});
		d_i = $signed({fa.im[W-1], fa.im}) - $signed({bw_i_q[W-1], bw_i_q});

		if (SCALE_BY_2) begin
			y0.re = signed'(s_r[W:1]);
			y0.im = signed'(s_i[W:1]);
			y1.re = signed'(d_r[W:1]);
			y1.im = signed'(d_i[W:1]);
		end else begin
			y0.re = signed'(s_r[W-1:0]);
			y0.im = signed'(s_i[W-1:0]);
			y1.re = signed'(d_r[W-1:0]);
			y1.im = signed'(d_i[W-1:0]);
		end
	endtask

	task automatic drive_sample(
		input complex_t da,
		input complex_t db,
		input complex_t dw
	);
		complex_t ey0, ey1;
		@(negedge clk);
		valid_in = 1'b1;
		a        = da;
		b        = db;
		w        = dw;

		calc_expected(da, db, dw, ey0, ey1);
		exp_y0_re_q.push_back(ey0.re);
		exp_y0_im_q.push_back(ey0.im);
		exp_y1_re_q.push_back(ey1.re);
		exp_y1_im_q.push_back(ey1.im);
	endtask

	always @(posedge clk) begin
		if (rst_n && valid_out) begin
			complex_t gy0, gy1;
			if (exp_y0_re_q.size() == 0) begin
				$error("Unexpected valid_out asserted with empty scoreboard");
				error_count++;
			end else begin
				gy0.re = exp_y0_re_q.pop_front();
				gy0.im = exp_y0_im_q.pop_front();
				gy1.re = exp_y1_re_q.pop_front();
				gy1.im = exp_y1_im_q.pop_front();

				test_count++;
				if (out0.re !== gy0.re || out0.im !== gy0.im || out1.re !== gy1.re || out1.im !== gy1.im) begin
				    $error("Mismatch #%0d: got Y0=(%0d,%0d) Y1=(%0d,%0d), exp Y0=(%0d,%0d) Y1=(%0d,%0d)",
					test_count, out0.re, out0.im, out1.re, out1.im, gy0.re, gy0.im, gy1.re, gy1.im);
				    error_count++;
				end
			end
		end
	end

	initial begin
		$dumpfile("build/butterfly.vcd");
		$dumpvars(0, tb_butterfly);

		rst_n    = 1'b0;
		valid_in = 1'b0;
		a        = make_complex('0, '0);
		b        = make_complex('0, '0);
		w        = make_complex('0, '0);

		repeat (3) @(negedge clk);
		rst_n = 1'b1;

		// Q1.15 directed tests (1.0 ~ 32767, -1.0 = -32768, 0.7071 = 23170, 0.5 = 16384)
		drive_sample(make_complex(16'sd16384, 16'sd0), make_complex(16'sd16384, 16'sd0),make_complex(16'sd32767, 16'sd0));      // w ~ +1
		drive_sample(make_complex(16'sd16384,16'sd8192),  make_complex(16'sd8192,16'sd8192), make_complex(16'sd0,16'sd32768)); // w = -j
		drive_sample(make_complex(16'sd32768,16'sd32767), make_complex(16'sd32767,16'sd32768),make_complex(16'sd23170,16'sd23170)); // w = e^(-j*pi/4)
		drive_sample(make_complex(16'sd24000,16'sd24000),make_complex(16'sd24000,16'sd24000),make_complex(16'sd23170,16'sd23170)); // negative

		// 200 randomized full-range Q1.15 samples (6 scalar values packed into 3 complex_t structs)
		for (int i = 0; i < 200; i++) begin
			drive_sample(
				make_complex(16'($urandom_range(0, 65535) - 32768),16'($urandom_range(0, 65535) - 32768)),
				make_complex(16'($urandom_range(0, 65535) - 32768),16'($urandom_range(0, 65535) - 32768)),
				make_complex(16'($urandom_range(0, 65535) - 32768),16'($urandom_range(0, 65535) - 32768))
			);
		end

		@(negedge clk);
		valid_in = 1'b0;
		repeat (5) @(negedge clk);
		if (error_count == 0 && test_count == 204 && exp_y0_re_q.size() == 0)
			$display("[PASS] %0d Q1.15 butterfly vectors matched", test_count);
		else
			$fatal(1, "[FAIL] %0d errors across %0d tests (remaining queue=%0d)",
			error_count, test_count, exp_y0_re_q.size());
		$finish;
	end
endmodule
