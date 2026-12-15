import 'package:flutter_test/flutter_test.dart';
import 'package:samsung_tv_remote/models/remote_key.dart';
import 'package:samsung_tv_remote/services/samsung_tv_service.dart';

void main() {
  test('remote key codes are correct', () {
    expect(RemoteKey.power, 'KEY_POWER');
    expect(RemoteKey.volumeUp, 'KEY_VOLUP');
    expect(RemoteKey.enter, 'KEY_ENTER');
    expect(RemoteKey.back, 'KEY_RETURN');
  });

  test('service starts disconnected and sendKey is safe', () {
    final service = SamsungTvService();
    expect(service.state, TvConnectionState.disconnected);
    service.sendKey(RemoteKey.power); // must not throw while disconnected
  });
}
