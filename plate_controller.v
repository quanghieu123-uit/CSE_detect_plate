`timescale 1ns / 1ps

module plate_controller (
    input clk,
    input rst_n,
    input start,
    
    output reg done,
    output reg [3:0] total_chars, // Trả về số lượng ký tự trên biển số
    
    // Xuất chuỗi kết quả (Mỗi ký tự 8-bit ASCII)
    output reg [7:0] char_0, output reg [7:0] char_1, output reg [7:0] char_2, output reg [7:0] char_3,
    output reg [7:0] char_4, output reg [7:0] char_5, output reg [7:0] char_6, output reg [7:0] char_7,
    output reg [7:0] char_8, output reg [7:0] char_9
);

    // ==========================================
    // KHAI BÁO BIẾN & KẾT NỐI VỚI CNN_TOP
    // ==========================================
    reg cnn_start;
    wire cnn_done;
    wire [5:0] best_class;
    
    // Các biến mô phỏng file (Chỉ dùng cho ModelSim)
    integer char_mem [0:0]; // Đọc num_char.mem
    integer i, num_chars;
    reg [8*30:1] img_filename; 

    // Giao tiếp ghi ảnh vào cnn_top
    reg [9:0] ext_img_addr;
    reg signed [7:0] ext_img_data;
    reg ext_img_we;
    
    // Mảng lưu tạm ảnh trước khi đẩy vào CNN
    reg signed [7:0] temp_img_ram [0:783];

    cnn_top u_cnn (
        .clk(clk), .rst_n(rst_n), .start(cnn_start),
        .ext_img_addr(ext_img_addr), .ext_img_data(ext_img_data), .ext_img_we(ext_img_we),
        .done(cnn_done), .best_class(best_class)
    );

    // Hàm chuyển Index sang ASCII
    function [7:0] get_ascii;
        input [5:0] idx;
        begin
            if (idx <= 9) get_ascii = idx + 8'h30;      // '0'-'9'
            else get_ascii = (idx - 10) + 8'h41;        // 'A'-'Z'
        end
    endfunction

    // ==========================================
    // FSM ĐIỀU KHIỂN CHÍNH
    // ==========================================
    parameter INIT=0, READ_FILE=1, LOAD_RAM=2, WAIT_CNN=3, SAVE_CHAR=4, FINISH=5;
    reg [2:0] state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= INIT; done <= 0; cnn_start <= 0; ext_img_we <= 0; i <= 0;
            char_0 <= 0; char_1 <= 0; char_2 <= 0; char_3 <= 0; char_4 <= 0;
            char_5 <= 0; char_6 <= 0; char_7 <= 0; char_8 <= 0; char_9 <= 0;
        end else begin
            case (state)
                INIT: begin
                    done <= 0;
                    if (start) begin
                        // Đọc số lượng ký tự
                        $readmemh("num_char.txt", char_mem);
                        num_chars = char_mem[0];
                        total_chars <= num_chars[3:0];
                        i <= 0;
                        state <= READ_FILE;
                    end
                end
                
                READ_FILE: begin
                    if (i < num_chars) begin
                        // Định dạng chuỗi tên file và load vào RAM tạm
                        $sformat(img_filename, "fpga_images/image_%0d.mem", i);
                        $readmemh(img_filename, temp_img_ram);
                        ext_img_addr <= 0;
                        state <= LOAD_RAM;
                    end else begin
                        state <= FINISH; // Đã xử lý xong tất cả ký tự
                    end
                end
                
                LOAD_RAM: begin
                    // Ghi từ RAM tạm vào RAM thật của cnn_top (Mô phỏng DMA)
                    ext_img_data <= temp_img_ram[ext_img_addr];
                    ext_img_we <= 1;
                    
                    if (ext_img_addr == 783) begin
                        ext_img_addr <= 0; // Prepare for next step
                        state <= WAIT_CNN; // Delay 1 clock to finish write
                    end else begin
                        ext_img_addr <= ext_img_addr + 1;
                    end
                end
                
                WAIT_CNN: begin
                    ext_img_we <= 0;
                    if (!cnn_start && !cnn_done) cnn_start <= 1;
                    else if (cnn_done) begin
                        cnn_start <= 0;
                        state <= SAVE_CHAR;
                    end
                end
                
                SAVE_CHAR: begin
                    // Lưu kết quả vào biến tương ứng
                    case(i)
                        0: char_0 <= get_ascii(best_class);
                        1: char_1 <= get_ascii(best_class);
                        2: char_2 <= get_ascii(best_class);
                        3: char_3 <= get_ascii(best_class);
                        4: char_4 <= get_ascii(best_class);
                        5: char_5 <= get_ascii(best_class);
                        6: char_6 <= get_ascii(best_class);
                        7: char_7 <= get_ascii(best_class);
                        8: char_8 <= get_ascii(best_class);
                        9: char_9 <= get_ascii(best_class);
                    endcase
                    
                    // Reset cnn_start và chờ cnn_top về IDLE
                    if (!cnn_done) begin
                        i <= i + 1;
                        state <= READ_FILE;
                    end
                end
                
                FINISH: begin
                    done <= 1;
                    if (!start) state <= INIT;
                end
            endcase
        end
    end
endmodule
