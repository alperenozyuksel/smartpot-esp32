import 'dart:convert';

import 'package:cryptography/cryptography.dart';

enum WifiResult {
  saved,
  rejected,
  failed,
  unavailable,
  error,
  invalid,
  timeout,
  cloud,
  storage,
}

class WifiSetup {
  static bool valid(String owner, String ssid, String password) {
    return RegExp(r'^SPW1\.[0-9a-f]{64}$').hasMatch(owner.trim()) &&
        validNetwork(ssid, password);
  }

  static bool validNetwork(String ssid, String password) {
    final n = utf8.encode(ssid).length, p = utf8.encode(password).length;
    return n > 0 &&
        n <= 32 &&
        p >= 8 &&
        p <= 63 &&
        !ssid.contains('\u0000') &&
        !password.contains('\u0000');
  }

  static Future<WifiResult> send(
    String owner,
    String ssid,
    String password, {
    required Future<List<int>> Function() read,
    required Future<void> Function(List<int>) write,
  }) async {
    if (!valid(owner, ssid, password)) return WifiResult.invalid;
    final first = await read();
    if (first.length != 14 || first[0] != 1 || first[1] == 5 || first[1] == 1) {
      return WifiResult.unavailable;
    }
    final nonce = first.sublist(2);
    if (nonce.every((n) => n == 0)) return WifiResult.unavailable;
    final hex = owner.trim().substring(5);
    final key = SecretKey([
      for (int i = 0; i < 64; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ]);
    final name = utf8.encode(ssid);
    final plain = [name.length, ...name, ...utf8.encode(password)];
    final box = await AesGcm.with256bits().encrypt(
      plain,
      secretKey: key,
      nonce: nonce,
    );
    plain.fillRange(0, plain.length, 0);
    final cipher = [...box.cipherText, ...box.mac.bytes];
    for (int offset = 0; offset < cipher.length; offset += 19) {
      final last = offset + 19 >= cipher.length;
      await write([
        offset ~/ 19 | (last ? 128 : 0),
        ...cipher.sublist(offset, last ? cipher.length : offset + 19),
      ]);
    }
    final deadline = DateTime.now().add(const Duration(seconds: 38));
    while (DateTime.now().isBefore(deadline)) {
      final response = await read();
      if (response.length != 14 || response[0] != 1) return WifiResult.error;
      switch (response[1]) {
        case 1:
          await Future<void>.delayed(const Duration(milliseconds: 700));
        case 2:
          return WifiResult.saved;
        case 3:
          return WifiResult.rejected;
        case 4:
          return WifiResult.failed;
        case 5:
          return WifiResult.unavailable;
        default:
          return WifiResult.error;
      }
    }
    return WifiResult.error;
  }
}
