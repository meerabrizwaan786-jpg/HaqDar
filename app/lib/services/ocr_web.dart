import 'dart:js_interop';
import 'dart:js_interop_unsafe';

const bool ocrAvailable = true;

@JS('document.createElement')
external JSObject _createElement(JSString tag);

@JS('document.head.appendChild')
external JSAny? _addToPage(JSObject element);

@JS('haqdarReadReceipt')
external JSPromise<JSString> _read(JSString imageUrl);

bool _ready = false;

/// Reads the text of a receipt photo in the browser. The photo does not leave the computer for this.
Future<String> readReceiptText(String path) async {
  if (!_ready) {
    final script = _createElement('script'.toJS);
    script.setProperty('textContent'.toJS, _reader.toJS);
    _addToPage(script);
    _ready = true;
  }
  return (await _read(path.toJS).toDart).toDart;
}

const String _reader = r'''
window.haqdarReadReceipt = async function (imageUrl) {
  var folder = new URL('assets/assets/ocr/', document.baseURI).href;
  if (!window.haqdarOcr) {
    window.haqdarOcr = import(folder + 'tesseract.esm.min.js').then(function (m) {
      return m.default.createWorker('eng', 1, {
        workerPath: folder + 'worker.min.js',
        corePath: folder + 'tesseract-core-simd-lstm.wasm.js',
        langPath: folder.slice(0, -1),
        cacheMethod: 'none'
      });
    }).then(async function (worker) {
      await worker.setParameters({ tessedit_pageseg_mode: '6', preserve_interword_spaces: '1' });
      return worker;
    });
    window.haqdarOcr.catch(function () { window.haqdarOcr = null; });
  }
  var worker = await window.haqdarOcr;
  var picture = await createImageBitmap(await (await fetch(imageUrl)).blob());
  var scale = Math.min(2.5, 1600 / picture.width);
  var canvas = document.createElement('canvas');
  canvas.width = Math.round(picture.width * scale);
  canvas.height = Math.round(picture.height * scale);
  var pen = canvas.getContext('2d');
  pen.filter = 'grayscale(1)';
  pen.drawImage(picture, 0, 0, canvas.width, canvas.height);
  return (await worker.recognize(canvas)).data.text;
};
''';
