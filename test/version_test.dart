import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:suprsend_flutter_sdk/src/version.dart';

// The version is written by hand in three places; the native SDKs report
// kSuprSendSdkVersion to SuprSend, so all three must match.
void main() {
  String match(String path, RegExp pattern) {
    final found = pattern.firstMatch(File(path).readAsStringSync());
    expect(found, isNotNull, reason: 'no version found in $path');
    return found!.group(1)!;
  }

  test('pubspec.yaml version matches kSuprSendSdkVersion', () {
    expect(match('pubspec.yaml', RegExp(r'^version:\s*(\S+)', multiLine: true)),
        kSuprSendSdkVersion);
  });

  test('podspec version matches kSuprSendSdkVersion', () {
    expect(
        match('ios/suprsend_flutter_sdk.podspec',
            RegExp(r"s\.version\s*=\s*'([^']+)'")),
        kSuprSendSdkVersion);
  });
}
