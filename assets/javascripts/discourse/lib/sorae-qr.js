import QRCode from "./sorae-qr-vendor/index";
import QRErrorCorrectLevel from "./sorae-qr-vendor/QRErrorCorrectLevel";

export function createTournamentQR(url) {
  const bytes = new TextEncoder().encode(url);
  if (bytes.length > 1000) { throw new Error("Đường dẫn quá dài."); }
  const qr = new QRCode(-1, QRErrorCorrectLevel.M);
  qr.addData(Array.from(bytes, (byte) => String.fromCharCode(byte)).join(""));
  qr.make();
  const size = qr.getModuleCount();
  const cells = [];
  let path = "";
  for (let row = 0; row < size; row++) {
    for (let col = 0; col < size; col++) {
      if (qr.isDark(row, col)) {
        cells.push([col + 4, row + 4]);
        path += `M${col + 4} ${row + 4}h1v1h-1z`;
      }
    }
  }
  return {size:size + 8, path, cells};
}
