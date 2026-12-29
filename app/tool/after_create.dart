// Run by the start scripts. Sets the app name and icons, and removes the sample test. Safe to run again.
import 'dart:io';

void replaceIn(String path, Map<Pattern, String> changes) {
  final file = File(path);
  if (!file.existsSync()) return;
  var text = file.readAsStringSync();
  changes.forEach((from, to) {
    text = text.replaceAll(from, to);
  });
  file.writeAsStringSync(text);
}

void main() {
  replaceIn('android/app/src/main/AndroidManifest.xml', {RegExp('android:label="[^"]*"'): 'android:label="HaqDar"'});
  replaceIn('web/index.html', {RegExp('<title>.*</title>'): '<title>HaqDar</title>'});
  replaceIn('web/manifest.json', {RegExp('"name": "[^"]*"'): '"name": "HaqDar"', RegExp('"short_name": "[^"]*"'): '"short_name": "HaqDar"'});
  const icons = {
    'favicon.png': 'web/favicon.png',
    'web_192.png': 'web/icons/Icon-192.png',
    'web_512.png': 'web/icons/Icon-512.png',
    'maskable_192.png': 'web/icons/Icon-maskable-192.png',
    'maskable_512.png': 'web/icons/Icon-maskable-512.png',
    'launcher_48.png': 'android/app/src/main/res/mipmap-mdpi/ic_launcher.png',
    'launcher_72.png': 'android/app/src/main/res/mipmap-hdpi/ic_launcher.png',
    'launcher_96.png': 'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png',
    'launcher_144.png': 'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png',
    'launcher_192.png': 'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
  };
  icons.forEach((from, to) {
    if (File(to).parent.existsSync()) File('tool/icons/$from').copySync(to);
  });
  // The local Firebase emulator adds a red line at the bottom of the page. It covers the menu, so it is hidden.
  final page = File('web/index.html');
  if (page.existsSync() && !page.readAsStringSync().contains('firebase-emulator-warning')) {
    replaceIn('web/index.html', {'</head>': '  <style>.firebase-emulator-warning { display: none !important; }</style>\n</head>'});
  }
  final sample = File('test/widget_test.dart');
  if (sample.existsSync() && sample.readAsStringSync().contains('MyApp')) sample.deleteSync();
  stdout.writeln('Project files are ready.');
}
