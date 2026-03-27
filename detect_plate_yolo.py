import cv2
from ultralytics import YOLO

# ==============================
# CONFIG
# ==============================

MODEL_PATH = "runs/detect/train6/weights/best.pt"
IMAGE_PATH = "D:/CE410/test17.png"

OUTPUT_RAW = "plate_crop_raw.png"
OUTPUT_OCR = "plate_crop.png"

# ==============================
# LOAD MODEL
# ==============================

print("Loading YOLO model...")
model = YOLO(MODEL_PATH)

# ==============================
# DETECT LICENSE PLATE
# ==============================

print("Running detection...")
results = model(IMAGE_PATH)

if len(results[0].boxes) == 0:
    print("No license plate detected!")
    exit()

# lấy bounding box đầu tiên
box = results[0].boxes.xyxy[0].cpu().numpy()
x1, y1, x2, y2 = map(int, box)

print("Bounding box:", x1, y1, x2, y2)

# ==============================
# LOAD IMAGE
# ==============================

img = cv2.imread(IMAGE_PATH)

if img is None:
    print("Cannot read image!")
    exit()

# ==============================
# CROP PLATE
# ==============================

plate = img[y1:y2, x1:x2]

h, w = plate.shape[:2]

print("Original plate size:", w, "x", h)

# lưu ảnh crop thật
cv2.imwrite(OUTPUT_RAW, plate)

# ==============================
# RESIZE FOR OCR
# ==============================

scale = 3

plate_big = cv2.resize(
    plate,
    (w * scale, h * scale),
    interpolation=cv2.INTER_CUBIC
)

print("Resized plate size:", w*scale, "x", h*scale)

cv2.imwrite(OUTPUT_OCR, plate_big)

print("Saved:")
print("Raw plate :", OUTPUT_RAW)
print("OCR plate :", OUTPUT_OCR)

# ==============================
# SHOW RESULT
# ==============================

cv2.imshow("Original Image", img)
cv2.imshow("Plate Raw", plate)
cv2.imshow("Plate For OCR", plate_big)

cv2.waitKey(0)
cv2.destroyAllWindows()