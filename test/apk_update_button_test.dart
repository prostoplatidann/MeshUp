import 'package:flutter_test/flutter_test.dart';
import 'package:meshup_app/ui/screens/apk_update_button.dart';

void main() {
  test('Only pinned GitHub assets and their CDN redirects are accepted', () {
    const url =
        'https://github.com/prostoplatidann/MeshUp/releases/download/v1/test.apk';
    expect(validApkUrl(Uri.parse(url)), isTrue);
    for (final bad in [
      url.replaceFirst('https', 'http'),
      url.replaceFirst('github.com', 'github.com.evil'),
      url.replaceFirst('MeshUp', 'Other'),
      url.replaceFirst('test.apk', 'test.html')
    ]) {
      expect(validApkUrl(Uri.parse(bad), redirect: true), isFalse);
    }
    final cdn = Uri.parse('https://release-assets.githubusercontent.com/file');
    expect(validApkUrl(cdn), isFalse);
    expect(validApkUrl(cdn, redirect: true), isTrue);
  });
}
