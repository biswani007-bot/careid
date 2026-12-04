import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class RecordedMethodCall {
  final String channel;
  final String method;
  final dynamic arguments;

  RecordedMethodCall({
    required this.channel,
    required this.method,
    required this.arguments,
  });
}

class E2eMethodChannelSpy {
  static const String dialerChannel = 'com.careid.doctor/dialer';
  static const String navigationChannel = 'com.careid.doctor/navigation';
  static const String permissionsChannel = 'com.careid.doctor/permissions';
  static const String filePickerChannel = 'com.careid.doctor/file_picker';
  static const String urlLauncherChannel = 'plugins.flutter.io/url_launcher';

  final List<RecordedMethodCall> calls = [];

  List<RecordedMethodCall> get dialerCalls =>
      calls.where((c) => c.channel == dialerChannel || c.channel == urlLauncherChannel).toList();

  void install() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final chName in [
      dialerChannel,
      navigationChannel,
      permissionsChannel,
      filePickerChannel,
      urlLauncherChannel,
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(chName), (MethodCall call) async {
        calls.add(
          RecordedMethodCall(
            channel: chName,
            method: call.method,
            arguments: call.arguments,
          ),
        );
        if (call.method == 'dial' || call.method == 'launch' || call.method == 'launchUrl') {
          return true;
        }
        return null;
      });
    }
  }

  void dispose() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final chName in [
      dialerChannel,
      navigationChannel,
      permissionsChannel,
      filePickerChannel,
      urlLauncherChannel,
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(chName), null);
    }
  }
}
