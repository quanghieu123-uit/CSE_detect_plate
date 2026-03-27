`timescale 1ns / 1ps

module argmax_layer (
    input clk, rst_n, start,
    output reg done,
    
    output reg [5:0] fc_addr,
    input signed [31:0] fc_data,
    
    output reg [5:0] best_class
);

    reg [1:0] state;
    reg [5:0] i;
    reg signed [31:0] max_score;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= 0; done <= 0; i <= 0; best_class <= 0;
        end else begin
            case (state)
                0: begin
                    done <= 0;
                    if (start) begin i <= 0; state <= 1; end
                end
                1: begin
                    fc_addr <= i;
                    state <= 2;
                end
                2: begin
                    if (i == 0) begin
                        max_score <= fc_data; // Khởi tạo mốc với class 0
                        best_class <= 0;
                    end else if (fc_data > max_score) begin
                        max_score <= fc_data;
                        best_class <= i;
                    end
                    
                    if (i == 35) state <= 3;
                    else begin i <= i + 1; state <= 1; end
                end
                3: begin done <= 1; if (!start) state <= 0; end
            endcase
        end
    end
endmodule
