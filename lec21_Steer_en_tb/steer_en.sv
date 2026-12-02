module steer_en #(
    parameter logic fast_sim = 1
) (
    input logic clk, // 50 MHz clock
    input logic rst_n,
    input logic [11:0] lft_ld,
    input logic [11:0] rght_ld,
    output logic en_steer,
    output logic rider_off
);

localparam logic [12:0] MIN_RIDER_WEIGHT = 13'h0200;
localparam logic [12:0] WT_HYSTERESIS = 13'h0040;

// main datapath logic
logic [12:0] sum;
logic [11:0] abs;
assign sum = lft_ld + rght_ld;
assign abs = (lft_ld > rght_ld) ? (lft_ld - rght_ld) : (rght_ld - lft_ld);

logic sum_lt_min;
logic sum_gt_min;
assign sum_lt_min = sum < (MIN_RIDER_WEIGHT - WT_HYSTERESIS);
assign sum_gt_min = sum > (MIN_RIDER_WEIGHT + WT_HYSTERESIS);

logic [10:0] sum_scale_1_4;
logic [12:0] sum_scale_15_16;
assign sum_scale_1_4 = sum[12:2];
assign sum_scale_15_16 = sum - sum[12:4];

logic diff_gt_1_4;
logic diff_gt_15_16;
assign diff_gt_1_4 = abs > sum_scale_1_4;
assign diff_gt_15_16 = abs > sum_scale_15_16;

// timer logic
logic tmr_full;
logic clr_tmr;
// 1.34 second timer
// 50M * 1.34 = 67000001 = 0x3FE 56C1 (26 bits)
localparam logic [25:0] TIMER_END = 26'h3FE56C0; // subtract 1 (timer starts at 0)
logic [25:0] timer;
logic [25:0] next_timer;
// fast sim setting
generate
    if (fast_sim == 0) begin : gen_normal_sim
        always_comb begin
            if (clr_tmr) begin
                next_timer = 0;
                tmr_full = 0;
            end
            else if (timer >= TIMER_END) begin
                next_timer = 0;
                tmr_full = 1;
            end
            else begin
                next_timer = timer + 1;
                tmr_full = 0;
            end
        end
    end
    else begin : gen_fast_sim
        always_comb begin
            if (clr_tmr) begin
                next_timer = 0;
                tmr_full = 0;
            end
            else if (&timer[14:0]) begin
                next_timer = 0;
                tmr_full = 1;
            end
            else begin
                next_timer = timer + 1;
                tmr_full = 0;
            end
        end
    end
endgenerate
// timer DFF
always_ff @(posedge clk, negedge rst_n) begin
    if (!rst_n) begin
        timer <= 0;
    end
    else begin
        timer <= next_timer;
    end
end

steer_en_SM fsm(
    .clk(clk),
    .rst_n(rst_n),
    .tmr_full(tmr_full),
    .sum_gt_min(sum_gt_min),
    .sum_lt_min(sum_lt_min),
    .diff_gt_1_4(diff_gt_1_4),
    .diff_gt_15_16(diff_gt_15_16),
    .clr_tmr(clr_tmr),
    .en_steer(en_steer),
    .rider_off(rider_off)
);

endmodule
