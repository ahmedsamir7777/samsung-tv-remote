/// Samsung remote control key codes.
///
/// These are the string values passed in the `value` field of an
/// `ms.remote.control` → `Click` command over the WebSocket API.
class RemoteKey {
  const RemoteKey._();

  // Power
  static const String power = 'KEY_POWER';
  static const String powerOff = 'KEY_POWEROFF';

  // Volume
  static const String volumeUp = 'KEY_VOLUP';
  static const String volumeDown = 'KEY_VOLDOWN';
  static const String mute = 'KEY_MUTE';

  // Channel
  static const String channelUp = 'KEY_CHUP';
  static const String channelDown = 'KEY_CHDOWN';

  // D-pad
  static const String up = 'KEY_UP';
  static const String down = 'KEY_DOWN';
  static const String left = 'KEY_LEFT';
  static const String right = 'KEY_RIGHT';
  static const String enter = 'KEY_ENTER';

  // Navigation
  static const String back = 'KEY_RETURN';
  static const String home = 'KEY_HOME';
  static const String menu = 'KEY_MENU';
  static const String exit = 'KEY_EXIT';
  static const String source = 'KEY_SOURCE';

  // Number keys
  static const String num0 = 'KEY_0';
  static const String num1 = 'KEY_1';
  static const String num2 = 'KEY_2';
  static const String num3 = 'KEY_3';
  static const String num4 = 'KEY_4';
  static const String num5 = 'KEY_5';
  static const String num6 = 'KEY_6';
  static const String num7 = 'KEY_7';
  static const String num8 = 'KEY_8';
  static const String num9 = 'KEY_9';
}
