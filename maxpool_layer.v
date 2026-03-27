`timescale 1ns / 1ps

module maxpool_layer (
    input clk, rst_n, start,
    output reg done,
    
    output reg [12:0] relu_addr,
    input signed [7:0] relu_data,
    
    output reg [10:0] pool_addr,     // 0 - 1351 (8*13*13)
    output reg signed [7:0] pool_data,
    output reg pool_we
);

    reg [2:0] state;
    integer oc, r, c;
    reg signed [7:0] max_val;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= 0; done <= 0; pool_we <= 0;
            oc <= 0; r <= 0; c <= 0;
        end else begin
            case (state)
                0: begin
                    done <= 0; pool_we <= 0;
                    if (start) begin
                        oc <= 0; r <= 0; c <= 0;
                        state <= 1;
                    end
                end
                
                // Đọc val0: (2*r, 2*c)
                1: begin relu_addr <= oc * 676 + (2*r)*26 + (2*c); state <= 2; end
                2: begin max_val <= relu_data; relu_addr <= oc * 676 + (2*r)*26 + (2*c+1); state <= 3; end // val1
                
                // Đọc val1 và so sánh val0, gọi val2
                3: begin 
                    if (relu_data > max_val) max_val <= relu_data;
                    relu_addr <= oc * 676 + (2*r+1)*26 + (2*c); // val2
                    state <= 4; 
                end
                
                // Đọc val2 và so sánh, gọi val3
                4: begin 
                    if (relu_data > max_val) max_val <= relu_data;
                    relu_addr <= oc * 676 + (2*r+1)*26 + (2*c+1); // val3
                    state <= 5; 
                end
                
                // Đọc val3 và ghi kết quả Max
                5: begin 
                    pool_data <= (relu_data > max_val) ? relu_data : max_val;
                    pool_addr <= oc * 169 + r * 13 + c;
                    pool_we <= 1;
                    state <= 6;
                end
                
                6: begin
                    pool_we <= 0;
                    if (c == 12) begin
                        c <= 0;
                        if (r == 12) begin
                            r <= 0;
                            if (oc == 7) state <= 7;
                            else begin oc <= oc + 1; state <= 1; end
                        end else begin r <= r + 1; state <= 1; end
                    end else begin c <= c + 1; state <= 1; end
                end
                
                7: begin done <= 1; if (!start) state <= 0; end
            endcase
        end
    end
endmodule
