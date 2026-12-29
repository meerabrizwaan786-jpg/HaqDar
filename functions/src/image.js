'use strict';
const sharp = require('sharp');

/** 256-bit difference hash. Similar photos give similar hashes. Differences up to 3 are only camera or JPEG noise. */
async function imageHash(bytes) {
  const px = await sharp(bytes).rotate().greyscale().resize(17, 16, { fit: 'fill' }).raw().toBuffer();
  let bits = '';
  for (let y = 0; y < 16; y++) for (let x = 0; x < 16; x++) bits += px[y * 17 + x] > px[y * 17 + x + 1] + 3 ? '1' : '0';
  return BigInt('0b' + bits).toString(16).padStart(64, '0');
}
module.exports = { imageHash };
