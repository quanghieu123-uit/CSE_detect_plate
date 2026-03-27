import os
import cv2
import numpy as np
from ultralytics import YOLO

# ==============================
# CONFIG
# ==============================

PLATE_IMAGE = "plate_crop.png"
MODEL_PATH  = "runs/detect/train7/weights/best.pt"

OUTPUT_DIR = "fpga_images"
DEBUG_DIR  = "debug_chars"

os.makedirs(OUTPUT_DIR, exist_ok=True)
os.makedirs(DEBUG_DIR, exist_ok=True)

chars = [
    '0','1','2','3','4','5','6','7','8','9',
    'A','B','C','D','E','F','G','H','I','J',
    'K','L','M','N','O','P','Q','R','S','T',
    'U','V','W','X','Y','Z'
]

# ==============================
# LOAD MODEL
# ==============================

print("Loading YOLO model...")
model = YOLO(MODEL_PATH)

img = cv2.imread(PLATE_IMAGE)

if img is None:
    print("❌ Không tìm thấy ảnh")
    exit()

H, W = img.shape[:2]

# ==============================
# DETECT CHARACTERS
# ==============================

results = model(img, conf=0.4)

detections = []

for r in results:
    boxes = r.boxes.xyxy
    classes = r.boxes.cls

    for box, cls in zip(boxes, classes):
        x1, y1, x2, y2 = map(int, box)

        cx = (x1 + x2) / 2
        cy = (y1 + y2) / 2

        char = chars[int(cls)]

        detections.append((cx, cy, char, x1, y1, x2, y2))

if len(detections) == 0:
    print("❌ No characters detected")
    exit()

# ==============================
# SORT 2 ROW
# ==============================

y_vals = [d[1] for d in detections]
y_mean = sum(y_vals) / len(y_vals)

top = []
bottom = []

for d in detections:
    if d[1] < y_mean:
        top.append(d)
    else:
        bottom.append(d)

top = sorted(top, key=lambda x: x[0])
bottom = sorted(bottom, key=lambda x: x[0])

ordered = top + bottom

print("Detected order:")
for d in ordered:
    print(d[2], end=" ")
print("\n")

# ==============================
# PREPROCESS MATCHING TRAINING
# ==============================
def preprocess_char(char_img):
    # 1. Chuyển sang Grayscale
    gray = cv2.cvtColor(char_img, cv2.COLOR_BGR2GRAY)

    # 2. Ngưỡng động (Otsu) kết hợp ĐẢO MÀU luôn (THRESH_BINARY_INV)
    # Vì biển số là chữ Đen nền Trắng, INV sẽ biến thành chữ Trắng nền Đen
    _, bw = cv2.threshold(gray, 0, 255, cv2.THRESH_BINARY_INV + cv2.THRESH_OTSU)

    # 3. Tìm vùng chứa chữ (loại bỏ khoảng đen thừa xung quanh)
    coords = cv2.findNonZero(bw)
    if coords is not None:
        x_in, y_in, w_in, h_in = cv2.boundingRect(coords)
        # Cắt lấy vùng ảnh xám (đã đảo màu) tương ứng với bounding box, KHÔNG dùng ảnh nhị phân để resize
        # Để lấy ảnh xám đảo màu, ta lấy 255 - gray
        inv_gray = 255 - gray
        roi = inv_gray[y_in:y_in+h_in, x_in:x_in+w_in]
    else:
        print("⚠️ WARNING: empty char")
        return np.zeros((28,28), dtype=np.uint8)

    # 4. Resize giữ tỷ lệ khung 20x20
    h_roi, w_roi = roi.shape
    scale = 20.0 / max(h_roi, w_roi)
    new_w = max(1, int(w_roi * scale))
    new_h = max(1, int(h_roi * scale))
    resized = cv2.resize(roi, (new_w, new_h), interpolation=cv2.INTER_AREA)

    # 5. Đặt vào giữa khung 28x28 nền đen
    canvas = np.zeros((28, 28), dtype=np.uint8)
    start_x = (28 - new_w) // 2
    start_y = (28 - new_h) // 2
    canvas[start_y:start_y+new_h, start_x:start_x+new_w] = resized

    return canvas

# ==============================
# EXPORT FUNCTION
# ==============================
def export_mem(img28_quantized, path):
    with open(path, "w") as f:
        count = 0
        # Đảm bảo xuất đúng từ trái qua phải, từ trên xuống dưới
        for r in range(28):
            for c in range(28):
                # Giá trị đã được ép về int8 (0 đến 127)
                val = int(img28_quantized[r, c]) & 0xFF
                f.write(f"{val:02X}\n")
                count += 1

# ==============================
# PROCESS
# ==============================

plate = ""

for i, d in enumerate(ordered):
    cx, cy, char, x1, y1, x2, y2 = d
    plate += char
    print(f"\n===== CHAR {i}: {char} =====")

    # Pad thêm một chút để không cắt phạm vào rìa chữ
    pad = 2
    x1 = max(0, x1 - pad)
    y1 = max(0, y1 - pad)
    x2 = min(W, x2 + pad)
    y2 = min(H, y2 + pad)

    char_img = img[y1:y2, x1:x2]

    # Tiền xử lý (Đúng chuẩn Training)
    img28 = preprocess_char(char_img)

    # Lưu ảnh debug để bạn kiểm tra bằng mắt (Phải là chữ trắng tinh trên nền đen)
    cv2.imwrite(f"{DEBUG_DIR}/char_{i}_debug.png", img28)

    # ==============================
    # QUANTIZE Q7 (CHUẨN VERILOG)
    # ==============================
    # Ép giá trị pixel từ 0-255 xuống 0-127
    img28_q7 = np.floor((img28.astype(np.float32) / 255.0) * 127.0).astype(np.int8)

    # Export ra file .mem
    mem_path = f"{OUTPUT_DIR}/image_{i}.mem"
    export_mem(img28_q7, mem_path)
    print("Exported:", mem_path)

# ==============================
# NUM CHAR
# ==============================
with open("num_char.txt", "w") as f:
    f.write(f"{len(ordered):02X}\n")

# ==============================
# RESULT
# ==============================
print("\n==============================")
print("YOLO DETECTED:", plate)
print("NUM CHAR:", len(ordered))
print("==============================")