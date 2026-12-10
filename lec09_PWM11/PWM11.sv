module PWM11 (
    input clk,
    input rst_n,
    input [10:0] duty,
    output logic PWM1,
    output logic PWM2,
    output PWM_synch,
    output ovr_I_blank
);

    localparam logic [10:0] NONOVERLAP = 11'h040;   // Dead time

    logic [10:0] cnt;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            cnt <= '0;
        else
            cnt <= cnt + 11'd1;
    end

    logic [11:0] duty_plus_nonoverlap;
    assign duty_plus_nonoverlap = duty + NONOVERLAP;

    // PWM1: set when cnt >= NONOVERLAP, reset when cnt >= duty (reset wins)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            PWM1 <= 1'b0;
        else if (cnt >= duty)
            PWM1 <= 1'b0;
        else if (cnt >= NONOVERLAP)
            PWM1 <= 1'b1;
    end

    // PWM2: set when cnt >= duty + NONOVERLAP, reset when cnt == 2047 (reset wins)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            PWM2 <= 1'b0;
        else if (&cnt)
            PWM2 <= 1'b0;
        else if (cnt >= duty_plus_nonoverlap)
            PWM2 <= 1'b1;
    end

    // Synchronization point
    assign PWM_synch = ~(|cnt);

    assign ovr_I_blank =
        ((cnt > NONOVERLAP) && (cnt < NONOVERLAP + 11'd128)) ||
        ((cnt > duty_plus_nonoverlap) &&
         (cnt < duty_plus_nonoverlap + 12'd128));

endmodule
