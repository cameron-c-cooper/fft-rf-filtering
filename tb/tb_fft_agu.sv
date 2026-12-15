`timescale 1ns / 1ps

module tb_fft_agu;
	localparam int M            = 3;
	localparam int N            = 1 << M;
	localparam int PIPE_LATENCY = 4;
	localparam int HALF_N       = 1 << (M - 1);
	localparam time CLK_PERIOD  = 20ns;

	logic clk;
	logic rst_n;
	logic start;
	logic load_en;
	logic [M-1:0] rd_addr_a;
	logic [M-1:0] rd_addr_b;
	logic [M-1:0] wr_addr_a;
	logic [M-1:0] wr_addr_b;
	logic [M-2:0] tw_addr;
	logic rama_we;
	logic ramb_we;
	logic bank_sel;
	logic done;

	int error_count = 0;
	int exp_stage = 0;
	int exp_k = 0;

	logic [N-1:0] seen_mask;

	logic [M-1:0] sb_addr_a [PIPE_LATENCY];
	logic [M-1:0] sb_addr_b [PIPE_LATENCY];
	logic         sb_bank   [PIPE_LATENCY];
	logic         sb_valid  [PIPE_LATENCY];

	fft_agu #(
		.M            (M),
		.PIPE_LATENCY (PIPE_LATENCY)
	) dut (
		.clk       (clk),
		.rst_n     (rst_n),
		.start     (start),
		.load_en   (load_en),
		.rd_addr_a (rd_addr_a),
		.rd_addr_b (rd_addr_b),
		.wr_addr_a (wr_addr_a),
		.wr_addr_b (wr_addr_b),
		.tw_addr   (tw_addr),
		.rama_we   (rama_we),
		.ramb_we   (ramb_we),
		.bank_sel  (bank_sel),
		.done      (done)
	);

	initial clk = 1'b0;
	always #(CLK_PERIOD / 2) clk = ~clk;

	function automatic logic [M-1:0] bit_reverse(input logic [M-1:0] val);
		logic [M-1:0] rev;
		for (int i = 0; i < M; i++) begin
			rev[i] = val[M - 1 - i];
		end
		return rev;
	endfunction

	task automatic calc_expected(
		input  int s,
		input  int k,
		output logic [M-1:0] exp_a,
		output logic [M-1:0] exp_b,
		output logic [M-2:0] exp_tw
	);
		logic [M-1:0] mask;
		logic [M-1:0] k_ext;
		mask   = (M'(1) << s) - M'(1);
		k_ext  = M'(k);
		exp_a  = ((k_ext >> s) << (s + 1)) | (k_ext & mask);
		exp_b  = exp_a | (M'(1) << s);
		exp_tw = (k_ext[M-2:0] & ~mask[M-2:0]) << (M - 1 - s);
	endtask

	task automatic apply_reset();
		rst_n       <= 1'b0;
		start       <= 1'b0;
		load_en     <= 1'b0;
		error_count  = 0;
		exp_stage    = 0;
		exp_k        = 0;
		seen_mask    = '0;
		repeat (3) @(posedge clk);
		rst_n <= 1'b1;
		@(posedge clk);
	endtask

	task automatic verify_load();
		logic [M-1:0] expected_rev;
		load_en <= 1'b1;
		for (int i = 0; i < N; i++) begin
			#1;
			expected_rev = bit_reverse(M'(i));
			if (rama_we !== 1'b1 || ramb_we !== 1'b0) begin
				$error("LOAD cycle %0d: expected rama_we=1, ramb_we=0, got rama_we=%b, ramb_we=%b",
					i, rama_we, ramb_we);
				error_count++;
			end
			if (wr_addr_a !== expected_rev) begin
				$error("LOAD cycle %0d: expected bit reversed addr %0b, got %0b",
					i, expected_rev, wr_addr_a);
				error_count++;
			end
			@(posedge clk);
		end
		load_en <= 1'b0;
		#1;
		if (rama_we !== 1'b0) begin
			$error("Post-LOAD: rama_we is still enabled");
			error_count++;
		end
	endtask

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			for (int i = 0; i < PIPE_LATENCY; i++) begin
				sb_addr_a[i] <= '0;
				sb_addr_b[i] <= '0;
				sb_bank[i]   <= 1'b0;
				sb_valid[i]  <= 1'b0;
			end
		end else begin
			sb_addr_a[0] <= rd_addr_a;
			sb_addr_b[0] <= rd_addr_b;
			sb_bank[0]   <= bank_sel;
			sb_valid[0]  <= (dut.current_state == dut.RUN);
			for (int i = 1; i < PIPE_LATENCY; i++) begin
				sb_addr_a[i] <= sb_addr_a[i - 1];
				sb_addr_b[i] <= sb_addr_b[i - 1];
				sb_bank[i]   <= sb_bank[i - 1];
				sb_valid[i]  <= sb_valid[i - 1];
			end
		end
	end

	always @(posedge clk) begin
		logic [M-1:0] exp_a;
		logic [M-1:0] exp_b;
		logic [M-2:0] exp_tw;
		logic         exp_bank;

		if (rst_n && !load_en) begin
			#1;
			if (dut.current_state == dut.RUN) begin
				calc_expected(exp_stage, exp_k, exp_a, exp_b, exp_tw);
				exp_bank = exp_stage[0];
				if (bank_sel !== exp_bank) begin
					$error("Stage %0d, k=%0d: expected bank_sel=%b, got %b",
						exp_stage, exp_k, exp_bank, bank_sel);
					error_count++;
				end
				if (rd_addr_a !== exp_a || rd_addr_b !== exp_b) begin
					$error("Stage %0d, k=%0d: expected rd=(%0d, %0d), got (%0d, %0d)",
						exp_stage, exp_k, exp_a, exp_b, rd_addr_a, rd_addr_b);
					error_count++;
				end
				if (tw_addr !== exp_tw) begin
					$error("Stage %0d, k=%0d: expected tw_addr=%0d, got %0d",
						exp_stage, exp_k, exp_tw, tw_addr);
					error_count++;
				end
				if (seen_mask[rd_addr_a] || seen_mask[rd_addr_b] || (rd_addr_a == rd_addr_b)) begin
					$error("Stage %0d, k=%0d: address collision on (%0d, %0d)",
						exp_stage, exp_k, rd_addr_a, rd_addr_b);
					error_count++;
				end
				seen_mask[rd_addr_a] = 1'b1;
				seen_mask[rd_addr_b] = 1'b1;
				if (exp_k == HALF_N - 1) begin
					if (seen_mask !== {N{1'b1}}) begin
						$error("Stage %0d ended without visiting all addrs: mask=%0b",
							exp_stage, seen_mask);
						error_count++;
					end
					seen_mask = '0;
					exp_k = 0;
					exp_stage++;
				end else begin
					exp_k++;
				end
			end

			if (sb_valid[PIPE_LATENCY - 1]) begin
				if (wr_addr_a !== sb_addr_a[PIPE_LATENCY - 1] || wr_addr_b !== sb_addr_b[PIPE_LATENCY - 1]) begin
					$error("Writeback mismatch: expected (%0d, %0d), got (%0d, %0d)",
						sb_addr_a[PIPE_LATENCY - 1], sb_addr_b[PIPE_LATENCY - 1], wr_addr_a, wr_addr_b);
					error_count++;
				end
				if (sb_bank[PIPE_LATENCY - 1] == 1'b0 && (ramb_we !== 1'b1 || rama_we !== 1'b0)) begin
					$error("Writeback bank=0 expected ramb_we=1, rama_we=0");
					error_count++;
				end
				if (sb_bank[PIPE_LATENCY - 1] == 1'b1 && (rama_we !== 1'b1 || ramb_we !== 1'b0)) begin
					$error("Writeback bank=1 expected rama_we=1, ramb_we=0");
					error_count++;
				end
				if (done === 1'b1) begin
					$error("Premature done asserted while writeback still active");
					error_count++;
				end
			end
		end
	end

	initial begin
		$dumpfile("agu.vcd");
		$dumpvars(0, tb_fft_agu);
		apply_reset();
		verify_load();
		start <= 1'b1;
		wait (done === 1'b1);
		@(posedge clk);
		#1;

		if (rama_we !== 1'b0 || ramb_we !== 1'b0) begin
			$error("Write enables still active after done");
			error_count++;
		end

		start <= 1'b0;
		@(posedge clk);
		#1;
		if (done !== 1'b0) begin
			$error("done failed to clear after start deasserted");
			error_count++;
		end
		if (error_count == 0) begin
			$display("[PASS] All AGU checks succeeded for M=%0d (N=%0d)", M, N);
		end else begin
			$display("[FAIL] %0d error(s) detected", error_count);
		end
		$finish;
	end
endmodule
