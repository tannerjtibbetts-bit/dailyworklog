import 'package:dailyworklog/import/scan_reader.dart';
import 'package:dailyworklog/ui/platform.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDesktop = null);

  test('tests run as the phone app unless told otherwise', () {
    expect(isDesktop, isFalse);
    expect(deviceWord, 'phone');
  });

  test('the computer version says "computer" and explains phone-only photo reading', () async {
    debugDesktop = true;
    expect(deviceWord, 'computer');
    final r = await ScanReader.read('no-such-photo.jpg');
    expect(r.error, phoneOnlyOcr);
  });
}
