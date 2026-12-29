import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../core/store.dart';

/// Phone browsers open their own camera app, so the window below is only for laptops.
final bool webcamAvailable = defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS;

@JS('document.createElement')
external JSObject _createElement(JSString tag);

@JS('document.head.appendChild')
external JSAny? _addToPage(JSObject element);

@JS('haqdarCamera')
external JSPromise<JSString> _openCamera();

bool _ready = false;

/// Opens the laptop camera. Returns the photo, or null when the user closes the window.
Future<Uint8List?> takeWebcamPhoto() async {
  if (!_ready) {
    final script = _createElement('script'.toJS);
    script.setProperty('textContent'.toJS, _cameraWindow.toJS);
    _addToPage(script);
    _ready = true;
  }
  final result = (await _openCamera().toDart).toDart;
  if (result.isEmpty) return null;
  if (result.startsWith('error:')) throw AppException(result.substring(6));
  return base64Decode(result.substring(result.indexOf(',') + 1));
}

/// Camera window: live picture, then "Take photo", then "Use photo" or "Retake".
const String _cameraWindow = r'''
window.haqdarCamera = function () {
  return new Promise(function (resolve) {
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      resolve('error:The camera works only on localhost or a secure (https) page. Please use Choose image.');
      return;
    }
    var stream = null, photo = '', closed = false;
    function make(tag, css, text) {
      var e = document.createElement(tag);
      e.style.cssText = css;
      if (text) e.textContent = text;
      return e;
    }
    function button(text, main) {
      var b = make('button', 'font:600 16px sans-serif;padding:13px 26px;border-radius:12px;cursor:pointer;border:2px solid #176B4A;' +
        (main ? 'background:#176B4A;color:#fff' : 'background:#fff;color:#176B4A'), text);
      b.type = 'button';
      return b;
    }
    var back = make('div', 'position:fixed;inset:0;z-index:2147483647;background:rgba(0,0,0,.65);display:flex;align-items:center;justify-content:center;pointer-events:auto');
    var box = make('div', 'background:#fff;border-radius:20px;padding:20px;width:min(92vw,760px);box-sizing:border-box;text-align:center');
    var info = make('p', 'font:500 16px sans-serif;color:#1F2E27;margin:0 0 14px', 'Opening the camera. If the browser asks, press Allow.');
    var video = make('video', 'width:100%;max-height:62vh;background:#111;border-radius:12px;display:block');
    var still = make('img', 'width:100%;max-height:62vh;object-fit:contain;background:#111;border-radius:12px;display:none');
    var row = make('div', 'display:flex;gap:12px;justify-content:center;flex-wrap:wrap;margin-top:16px');
    var cancel = button('Cancel', false), again = button('Retake', false), take = button('Take photo', true), use = button('Use photo', true);
    video.autoplay = true;
    video.muted = true;
    video.playsInline = true;
    take.disabled = true;
    take.style.opacity = '.5';
    function show(taken) {
      video.style.display = taken ? 'none' : 'block';
      still.style.display = taken ? 'block' : 'none';
      take.style.display = taken ? 'none' : '';
      again.style.display = use.style.display = taken ? '' : 'none';
    }
    function finish(value) {
      if (closed) return;
      closed = true;
      if (stream) stream.getTracks().forEach(function (t) { t.stop(); });
      back.remove();
      resolve(value);
    }
    take.onclick = function () {
      var scale = Math.min(1, 1600 / video.videoWidth);
      var canvas = document.createElement('canvas');
      canvas.width = Math.round(video.videoWidth * scale);
      canvas.height = Math.round(video.videoHeight * scale);
      canvas.getContext('2d').drawImage(video, 0, 0, canvas.width, canvas.height);
      photo = canvas.toDataURL('image/jpeg', 0.88);
      still.src = photo;
      info.textContent = 'Is the photo clear?';
      show(true);
    };
    again.onclick = function () {
      info.textContent = 'Hold the receipt in front of the camera.';
      show(false);
    };
    use.onclick = function () { finish(photo); };
    cancel.onclick = function () { finish(''); };
    [cancel, again, take, use].forEach(function (b) { row.appendChild(b); });
    [info, video, still, row].forEach(function (e) { box.appendChild(e); });
    back.appendChild(box);
    document.body.appendChild(back);
    show(false);
    navigator.mediaDevices.getUserMedia({ video: { width: { ideal: 1920 }, height: { ideal: 1080 } }, audio: false }).then(function (s) {
      stream = s;
      if (closed) { s.getTracks().forEach(function (t) { t.stop(); }); return; }
      video.onloadedmetadata = function () {
        video.play();
        take.disabled = false;
        take.style.opacity = '1';
        info.textContent = 'Hold the receipt in front of the camera.';
      };
      video.srcObject = s;
    }).catch(function (e) {
      var text = e.name === 'NotAllowedError' ? 'The camera is blocked. Press the camera icon in the address bar, choose Allow and try again.'
        : e.name === 'NotFoundError' ? 'No camera was found on this computer. Please use Choose image.'
        : e.name === 'NotReadableError' ? 'Another program is using the camera. Close it and try again.'
        : 'The camera could not be opened. Please use Choose image.';
      finish('error:' + text);
    });
  });
};
''';
