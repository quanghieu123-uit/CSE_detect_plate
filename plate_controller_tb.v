`timescale 1ns / 1ps

module plate_controller_tb;

    reg clk;
    reg rst_n;
    reg start;
    
    wire done;
    wire [3:0] total_chars;
    wire [7:0] char_out [0:9]; // Array of 10 characters max

    // Instantiate Controller
    plate_controller uut (
        .clk(clk), .rst_n(rst_n), .start(start), .done(done), .total_chars(total_chars),
        .char_0(char_out[0]), .char_1(char_out[1]), .char_2(char_out[2]), .char_3(char_out[3]), .char_4(char_out[4]),
        .char_5(char_out[5]), .char_6(char_out[6]), .char_7(char_out[7]), .char_8(char_out[8]), .char_9(char_out[9])
    );

    // ==========================================
    // CLOCK GENERATION (ĐÃ SỬA LỖI RACE CONDITION)
    // ==========================================
    initial begin
        clk = 0;
        forever #5 clk = ~clk; // Xung nhịp chạy liên tục và an toàn
    end

    integer k;

    // ==========================================
    // MAIN TEST SEQUENCE
    // ==========================================
    initial begin
        rst_n = 0; start = 0;
        
        $display("\n=============================================");
        $display("[SYSTEM] Bat dau khoi dong phan cung CNN...");
        $display("[SYSTEM] Dang nap cac file trong so vao he thong...");
        $display("=============================================\n");

        // Reset toàn hệ thống
        #20 rst_n = 1;
        
        // Phát lệnh Start (Tạo xung Pulse)
        #20 start = 1; 
        #10 start = 0; // Bắt buộc phải cho Start về 0 sau khi kích hoạt
        
        $display(">> Dang quet cac ky tu bien so xe...");

        // Đợi đến khi mạch xử lý xong toàn bộ ảnh
        wait(done == 1);

        // In kết quả cuối cùng
        $display("\n=============================================");
        $display(" KET QUA NHAN DIEN BIEN SO TU MODELSIM ");
        $display("=============================================");
        $display("- So luong ky tu phat hien: %0d", total_chars);
        $write("- Bien so nhan dien duoc  : ");
        
        for (k = 0; k < total_chars; k = k + 1) begin
            $write("%c", char_out[k]); // %c dùng để in mã ASCII thành ký tự
        end
        
        $display("\n\n=============================================\n");
        $display("[SYSTEM] Mo phong hoan tat. Chuc mung do an thanh cong!");
        
        // Thêm delay nhỏ trước khi kết thúc để Waveform hiển thị đẹp
        #100;
        $finish;
    end

endmodule