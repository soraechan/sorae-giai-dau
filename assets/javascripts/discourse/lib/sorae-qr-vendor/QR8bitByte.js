// QRCode by Kazuhiko Arase (2009), MIT; adapted from qrcode-terminal 0.12.0.
// Modified for browser ES modules. See licenses/QRCode-MIT.txt and qrcode-terminal-LICENSE.txt.
import QRMode from "./QRMode";

function QR8bitByte(data) {
	this.mode = QRMode.MODE_8BIT_BYTE;
	this.data = data;
}

QR8bitByte.prototype = {

	getLength : function() {
		return this.data.length;
	},
	
	write : function(buffer) {
		for (var i = 0; i < this.data.length; i++) {
			// not JIS ...
			buffer.put(this.data.charCodeAt(i), 8);
		}
	}
};

export default QR8bitByte;
