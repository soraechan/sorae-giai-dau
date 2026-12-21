const MAX_SOURCE_PHOTO = 20 * 1024 * 1024;
const MAX_COMPRESSED_PHOTO = 900 * 1024;
const MAX_PHOTO_EDGE = 1600;

// Decode on the device and re-encode JPEG, discarding EXIF metadata.
// This is uploaded through Discourse's existing storage (R2 when configured).
export async function compressPhoto(file, { transparent = false, maxBytes = MAX_COMPRESSED_PHOTO } = {}) {
  if (!file || !file.size) { throw new Error("Chưa chọn ảnh."); }
  if (file.size > MAX_SOURCE_PHOTO) { throw new Error("Ảnh gốc tối đa 20 MB."); }
  if (file.type && !file.type.startsWith("image/")) { throw new Error("Chỉ chấp nhận tệp ảnh."); }
  let image;
  let objectUrl;
  try {
    if (typeof createImageBitmap === "function") {
      try { image = await createImageBitmap(file); } catch { /* fallback for browsers that cannot decode via bitmap */ }
    }
    if (!image) {
      objectUrl = URL.createObjectURL(file);
      image = await new Promise((resolve, reject) => {
        const img = new Image();
        img.onload = () => resolve(img);
        img.onerror = () => reject(new Error("Điện thoại/trình duyệt chưa đọc được ảnh này. Hãy dùng JPEG, PNG hoặc WebP."));
        img.src = objectUrl;
      });
    }
    const iw = image.naturalWidth || image.width;
    const ih = image.naturalHeight || image.height;
    if (!iw || !ih) { throw new Error("Ảnh không hợp lệ."); }
    const canvas = document.createElement("canvas");
    const ctx = canvas.getContext("2d");
    if (!ctx) { throw new Error("Thiết bị không hỗ trợ nén ảnh."); }
    let scale = Math.min(1, (transparent ? 1024 : MAX_PHOTO_EDGE) / Math.max(iw, ih));
    let data = "";
    for (let pass = 0; pass < 5; pass++) {
      canvas.width = Math.max(1, Math.round(iw * scale));
      canvas.height = Math.max(1, Math.round(ih * scale));
      if (!transparent) {
        ctx.fillStyle = "#ffffff";
        ctx.fillRect(0, 0, canvas.width, canvas.height);
      }
      ctx.drawImage(image, 0, 0, canvas.width, canvas.height);
      if (transparent) {
        data = canvas.toDataURL("image/png");
        const bytes = Math.ceil(data.split(",")[1].length * 3 / 4);
        if (data.startsWith("data:image/png;base64,") && bytes <= maxBytes) {
          return { data, bytes, width: canvas.width, height: canvas.height };
        }
      } else for (const quality of [0.87, 0.78, 0.68, 0.58]) {
        data = canvas.toDataURL("image/jpeg", quality);
        const bytes = Math.ceil(data.split(",")[1].length * 3 / 4);
        if (data.startsWith("data:image/jpeg;base64,") && bytes <= maxBytes) {
          return { data, bytes, width: canvas.width, height: canvas.height };
        }
      }
      scale *= 0.8;
    }
    throw new Error("Không thể nén ảnh xuống dung lượng yêu cầu.");
  } finally {
    if (objectUrl) { URL.revokeObjectURL(objectUrl); }
    image?.close?.();
  }
}

